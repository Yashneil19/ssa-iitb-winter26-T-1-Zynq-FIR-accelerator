import argparse
import os
import random

TAPS = 16
N_FULL = 256
MAXV = 32767
MINV = -32768


# ----------------------------------------------------------------- model
def wrap32(a):
    return ((a + 2**31) & 0xFFFFFFFF) - 2**31


def sat16(a):
    return MAXV if a > MAXV else MINV if a < MINV else a


def fir_block(x, h, acc_mode="wrap32"):
    y = []
    for n in range(len(x)):
        acc = 0
        for k in range(TAPS):
            if n - k >= 0:
                acc += h[k] * x[n - k]
        if acc_mode == "wrap32":
            acc = wrap32(acc)
            acc = wrap32(acc + 0x4000)
        else:
            acc = acc + 0x4000
        y.append(sat16(acc >> 15))  # Python >> on ints is arithmetic
    return y


# ----------------------------------------------------------------- sets
def directed_sets():
    """Each set: (name, description, n, [(h, x), ...])"""
    sets = []

    distinct = [(k + 1) * 1000 * (1 if k % 2 == 0 else -1) for k in range(TAPS)]

    # 1. all zeros (non-zero coefficients, zero input -> zero output)
    sets.append(("zeros", "all-zero input, distinct coefficients", N_FULL,
                 [(distinct, [0] * N_FULL)]))

    # 2. impulse: x[0] = 0x7FFF. Output reproduces the coefficients
    #    (exactly, while |h| < 16384) -> checks tap ordering and sign.
    imp = [0] * N_FULL
    imp[0] = MAXV
    sets.append(("impulse", "impulse 0x7FFF, y[k] should equal h[k]", N_FULL,
                 [(distinct, imp)]))

    # 3. saturation, literal spec case: max constant input, max coefficients.
    #    NOTE: under wrap32 the full 16-tap sum overflows 32 bits, so the
    #    steady-state output is NOT a clean saturation. It exposes the
    #    accumulator rule: RTL, C and Python must agree.
    sets.append(("max_const_allmax",
                 "x=32767, all h=32767 (wrap_sensitive: sum overflows 32 bits)",
                 N_FULL, [([MAXV] * TAPS, [MAXV] * N_FULL)]))

    # 4. saturation that fits in 32 bits (valid in both acc modes)
    h2 = [MAXV, MAXV] + [0] * (TAPS - 2)
    sets.append(("sat_pos", "positive saturation, 2 max taps, x=32767", N_FULL,
                 [(h2, [MAXV] * N_FULL)]))
    sets.append(("sat_neg", "negative saturation, 2 max taps, x=-32768", N_FULL,
                 [(h2, [MINV] * N_FULL)]))
    h1 = [MINV] + [0] * (TAPS - 1)
    sets.append(("sat_negneg", "(-32768)*(-32768) -> positive saturation",
                 N_FULL, [(h1, [MINV] * N_FULL)]))

    # 5. alternating max/min input with alternating-sign coefficients:
    #    output alternates and saturates in BOTH directions, fits in 32 bits.
    halt = [4000 * (1 if k % 2 == 0 else -1) for k in range(TAPS)]
    xalt = [MAXV if n % 2 == 0 else MINV for n in range(N_FULL)]
    sets.append(("alt_maxmin",
                 "alternating +32767/-32768, alternating h: both saturations",
                 N_FULL, [(halt, xalt)]))
    sets.append(("alt_allmax",
                 "alternating +32767/-32768, all h=32767 (wrap_sensitive)",
                 N_FULL, [([MAXV] * TAPS, xalt)]))

    # 6. rounding boundary: h[0]=1 -> y = (x + 0x4000) >> 15
    pat = [16383, 16384, -16383, -16384, -16385, MAXV, MINV, 1]
    xr = [pat[n % len(pat)] for n in range(N_FULL)]
    sets.append(("rounding", "h[0]=1, values around the 0x4000 rounding edge",
                 N_FULL, [([1] + [0] * (TAPS - 1), xr)]))

    # 7. short blocks (N_SAMPLES < 256): state must still start cleared
    rng = random.Random(1234)
    hs = [rng.randint(-2048, 2047) for _ in range(TAPS)]
    for nn in (1, 100):
        xs = [rng.randint(MINV, MAXV) for _ in range(nn)]
        sets.append((f"short_n{nn}", f"short block, N_SAMPLES={nn}", nn,
                     [(hs, xs)]))

    return sets


def random_set(name, desc, blocks, seed):
    """Random blocks. Coefficient magnitude varies from 4 to 16 bits so that
    some blocks stay inside 32 bits and some overflow / saturate."""
    rng = random.Random(seed)
    out = []
    for _ in range(blocks):
        b = rng.randint(4, 16)
        lo, hi = -(1 << (b - 1)), (1 << (b - 1)) - 1
        h = [rng.randint(lo, hi) for _ in range(TAPS)]
        x = [rng.randint(MINV, MAXV) for _ in range(N_FULL)]
        out.append((h, x))
    return (name, desc, N_FULL, out)


# ----------------------------------------------------------------- output
def hx(v):
    return f"{v & 0xFFFF:04X}"


def write_set(outdir, name, n, blocks, acc_mode):
    coef, inp, exp = [], [], []
    stats = {"sat_hi": 0, "sat_lo": 0}
    for h, x in blocks:
        assert len(h) == TAPS and len(x) == n
        y = fir_block(x, h, acc_mode)
        coef += h
        inp += x
        exp += y
        stats["sat_hi"] += sum(1 for v in y if v == MAXV)
        stats["sat_lo"] += sum(1 for v in y if v == MINV)
    for suffix, data in (("coef", coef), ("in", inp), ("exp", exp)):
        with open(os.path.join(outdir, f"{name}_{suffix}.hex"), "w") as f:
            f.write("\n".join(hx(v) for v in data) + "\n")
    return coef, inp, exp, stats


def c_array(cname, data, per_line=16):
    lines = []
    for i in range(0, len(data), per_line):
        lines.append("    " + ", ".join(str(v) for v in data[i:i + per_line]) + ",")
    return f"static const int16_t {cname}[{len(data)}] = {{\n" + "\n".join(lines) + "\n};\n"


def write_header(path, all_sets, acc_mode):
    d = os.path.dirname(path)
    if d:
        os.makedirs(d, exist_ok=True)
    with open(path, "w") as f:
        f.write("/* AUTO-GENERATED by gen_vectors.py - do not edit. */\n")
        f.write(f"/* accumulator mode: {acc_mode} */\n")
        f.write("#ifndef FIR_VECTORS_H\n#define FIR_VECTORS_H\n#include <stdint.h>\n\n")
        f.write("#define FIR_TAPS 16\n\n")
        f.write("typedef struct {\n    const char *name;\n    int blocks;\n    int n;\n"
                "    const int16_t *coef;  /* blocks * 16 */\n"
                "    const int16_t *in;    /* blocks * n  */\n"
                "    const int16_t *exp;   /* blocks * n  */\n} fir_vecset_t;\n\n")
        for name, n, blocks, coef, inp, exp in all_sets:
            f.write(c_array(f"vec_{name}_coef", coef))
            f.write(c_array(f"vec_{name}_in", inp))
            f.write(c_array(f"vec_{name}_exp", exp))
            f.write("\n")
        f.write("static const fir_vecset_t fir_vecsets[] = {\n")
        for name, n, blocks, *_ in all_sets:
            f.write(f'    {{ "{name}", {blocks}, {n}, vec_{name}_coef, '
                    f"vec_{name}_in, vec_{name}_exp }},\n")
        f.write("};\n")
        f.write(f"#define FIR_NUM_VECSETS {len(all_sets)}\n\n#endif\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", default="vectors")
    ap.add_argument("--header", default=None, help="default: <out>/vectors.h")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--acc", choices=["wrap32", "wide"], default="wrap32")
    ap.add_argument("--sim-blocks", type=int, default=100)
    ap.add_argument("--board-blocks", type=int, default=1000)
    a = ap.parse_args()

    os.makedirs(a.out, exist_ok=True)
    header = a.header or os.path.join(a.out, "vectors.h")

    sets = directed_sets()
    sets.append(random_set("random_sim", f"{a.sim_blocks} random blocks (simulation)",
                           a.sim_blocks, a.seed))
    sets.append(random_set("random_board", f"{a.board_blocks} random blocks (board)",
                           a.board_blocks, a.seed + 1000))

    manifest, all_sets = [], []
    print(f"accumulator mode: {a.acc}, seed: {a.seed}")
    print(f"{'set':<18}{'blocks':>7}{'n':>5}{'sat+':>8}{'sat-':>8}")
    for name, desc, n, blocks in sets:
        coef, inp, exp, st = write_set(a.out, name, n, blocks, a.acc)
        manifest.append(f"{name} {len(blocks)} {n} {desc}")
        all_sets.append((name, n, len(blocks), coef, inp, exp))
        print(f"{name:<18}{len(blocks):>7}{n:>5}{st['sat_hi']:>8}{st['sat_lo']:>8}")

    # sanity checks on the model itself
    for name, desc, n, blocks in sets:
        if name == "impulse":
            h, x = blocks[0]
            y = fir_block(x, h, a.acc)
            assert y[:TAPS] == h, "impulse response must reproduce the coefficients"

    with open(os.path.join(a.out, "manifest.txt"), "w") as f:
        f.write(f"# accumulator: {a.acc}\n# name blocks n description\n")
        f.write("\n".join(manifest) + "\n")
    write_header(header, all_sets, a.acc)
    print(f"wrote {len(sets)} sets to {a.out}/ and {header}")


if __name__ == "__main__":
    main()
