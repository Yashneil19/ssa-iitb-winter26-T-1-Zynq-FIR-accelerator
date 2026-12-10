import argparse
import importlib.util
import os
import subprocess
import sys
import tempfile

HARNESS = r"""
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
@@DECL@@

static int rd(const char *path, int16_t *buf, int cnt) {
    FILE *f = fopen(path, "r");
    if (!f) return -1;
    for (int i = 0; i < cnt; i++) {
        unsigned v;
        if (fscanf(f, "%x", &v) != 1) { fclose(f); return -2; }
        buf[i] = (int16_t)(uint16_t)v;
    }
    fclose(f);
    return 0;
}

int main(int argc, char **argv) {
    if (argc != 5) return 2;
    const char *dir = argv[1], *name = argv[2];
    int blocks = atoi(argv[3]), n = atoi(argv[4]);
    char p[1024];
    int16_t *coef = malloc((size_t)blocks * 16 * sizeof(int16_t));
    int16_t *in   = malloc((size_t)blocks * n  * sizeof(int16_t));
    int16_t *out  = malloc((size_t)blocks * n  * sizeof(int16_t));
    snprintf(p, sizeof p, "%s/%s_coef.hex", dir, name);
    if (rd(p, coef, blocks * 16)) return 3;
    snprintf(p, sizeof p, "%s/%s_in.hex", dir, name);
    if (rd(p, in, blocks * n)) return 3;
    for (int b = 0; b < blocks; b++) {
        const int16_t *h = coef + b * 16;
        const int16_t *x = in + b * n;
        int16_t *y = out + b * n;
        @@CALL@@;
    }
    for (int i = 0; i < blocks * n; i++) printf("%04X\n", (unsigned)(uint16_t)out[i]);
    return 0;
}
"""


def s16(h):
    v = int(h, 16) & 0xFFFF
    return v - 0x10000 if v & 0x8000 else v


def read_hex(path):
    with open(path) as f:
        return [s16(l.strip()) for l in f if l.strip()]


def read_manifest(path):
    sets = []
    with open(path) as f:
        for line in f:
            if not line.strip() or line.startswith("#"):
                continue
            name, blocks, n = line.split()[:3]
            sets.append((name, int(blocks), int(n)))
    return sets


def load_py_model(path, func):
    d = os.path.dirname(os.path.abspath(path))
    sys.path.insert(0, d)
    spec = importlib.util.spec_from_file_location("golden_mod", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return getattr(mod, func)


def first_diff(a, b):
    if len(a) != len(b):
        return f"length differs ({len(a)} vs {len(b)})"
    for i, (u, v) in enumerate(zip(a, b)):
        if u != v:
            return f"index {i}: {u} vs {v}"
    return None


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--vectors", default="vectors")
    ap.add_argument("--golden", default="scripts/golden.py")
    ap.add_argument("--py-func", default="fir", help="function(x, h) -> list")
    ap.add_argument("--c-src", default="sw/fir_ref.c")
    ap.add_argument("--c-decl",
                    default="void fir_ref(const int16_t *x, const int16_t *h, int16_t *y, int n);",
                    help="prototype line; use '' if fir_ref.c needs no declaration")
    ap.add_argument("--c-call", default="fir_ref(x, h, y, n)",
                    help="call using the variables x, h, y, n")
    ap.add_argument("--cc", default="gcc")
    ap.add_argument("--log", default="results/crosscheck.log")
    a = ap.parse_args()

    sets = read_manifest(os.path.join(a.vectors, "manifest.txt"))
    fir_py = load_py_model(a.golden, a.py_func)

    tmp = tempfile.mkdtemp()
    src = os.path.join(tmp, "harness.c")
    exe = os.path.join(tmp, "harness")
    with open(src, "w") as f:
        f.write(HARNESS.replace("@@DECL@@", a.c_decl).replace("@@CALL@@", a.c_call))
    r = subprocess.run([a.cc, "-O2", "-std=c99", src, a.c_src, "-o", exe],
                       capture_output=True, text=True)
    if r.returncode != 0:
        print("C build failed:\n" + r.stderr)
        sys.exit(2)

    lines = []
    ok_all = True
    header = f"{'set':<18}{'values':>8}  {'PY==EXP':<9}{'C==EXP':<9}{'PY==C':<8}"
    lines.append(header)
    for name, blocks, n in sets:
        exp = read_hex(os.path.join(a.vectors, f"{name}_exp.hex"))
        coef = read_hex(os.path.join(a.vectors, f"{name}_coef.hex"))
        inp = read_hex(os.path.join(a.vectors, f"{name}_in.hex"))

        py = []
        for b in range(blocks):
            h = coef[b * 16:(b + 1) * 16]
            x = inp[b * n:(b + 1) * n]
            py += [int(v) for v in fir_py(x, h)]

        rc = subprocess.run([exe, a.vectors, name, str(blocks), str(n)],
                            capture_output=True, text=True)
        if rc.returncode != 0:
            lines.append(f"{name:<18}harness failed (code {rc.returncode})")
            ok_all = False
            continue
        c = [s16(l) for l in rc.stdout.split()]

        d1, d2, d3 = first_diff(py, exp), first_diff(c, exp), first_diff(py, c)
        ok = not (d1 or d2 or d3)
        ok_all &= ok
        flag = lambda d: "ok" if d is None else "FAIL"
        lines.append(f"{name:<18}{len(exp):>8}  {flag(d1):<9}{flag(d2):<9}{flag(d3):<8}")
        for label, d in (("PY vs EXP", d1), ("C vs EXP", d2), ("PY vs C", d3)):
            if d:
                lines.append(f"    {label}: first mismatch at {d}")

    lines.append("")
    lines.append("RESULT: ALL SETS BIT-EXACT" if ok_all else "RESULT: MISMATCH FOUND")
    text = "\n".join(lines)
    print(text)
    if a.log:
        os.makedirs(os.path.dirname(a.log) or ".", exist_ok=True)
        with open(a.log, "w") as f:
            f.write(text + "\n")
        print(f"\nlog written to {a.log}")
    sys.exit(0 if ok_all else 1)


if __name__ == "__main__":
    main()
