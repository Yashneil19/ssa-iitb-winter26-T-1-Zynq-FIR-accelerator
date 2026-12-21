# T-1 FIR Accelerator: Kernel Definition

| | |
|---|---|
| Document | `docs/kernel.md` |
| Version | 1.1 (Updated for 36-bit exact accumulator) |
| Status | **Frozen when both members sign** (see the end of this file) |
| Companion documents | `docs/regmap.md`, `vectors/manifest.txt` |

This document defines the computation exactly, so that the Python model, the C reference and the RTL produce identical results bit for bit.

## 1. Data formats

| Item | Format | Notes |
|---|---|---|
| Input sample `x[n]` | 16-bit signed integer, two's complement | range -32768 to 32767 |
| Coefficient `h[k]`, k = 0..15 | 16-bit signed, Q1.15 | real value = integer / 32768 |
| Product `h[k] * x[n-k]` | 32-bit signed | largest magnitude is 2^30, always fits |
| Accumulator | **36-bit signed, exact** (see section 4) | range -2^35 to 2^35 - 1, no overflow |
| Output `y[n]` | 16-bit signed integer | saturated at output only |

## 2. Equation

```
y[n] = saturate16( ( sum_{k=0..15} h[k] * x[n-k]  +  0x4000 ) >> 15 )
```

- `x[m] = 0` for `m < 0`.
- `>>` is an **arithmetic** shift right (the sign bit is replicated).
- `0x4000` (16384) is the rounding constant: round half up.
- `saturate16(v)` clamps `v` to the range -32768 to 32767.

## 3. Order of operations

For each output sample `n`:

1. Form the 16 products `p[k] = h[k] * x[n-k]` as 32-bit signed values. Terms with `n-k < 0` are 0.
2. Sign-extend the products and sum all 16 terms in a 36-bit signed accumulator (exact, no intermediate saturation or wraparound, section 4).
3. Add `0x4000` in 36 bits (exact; the maximum value `2^34 + 16384` fits comfortably in 36-bit signed).
4. Shift right arithmetically by 15. The result is a signed value in the range -524272 to 524288 (21 significant bits).
5. Saturate to -32768 to 32767. This is `y[n]`.

## 4. Accumulator rule (decision)

**The accumulator is 36-bit signed and exact, with saturation applied only at the 16-bit output.** There is no intermediate saturation and no wraparound. The same rule applies in the Python model, the C reference and the RTL.

Why 36 bits: each product `h[k] * x[n-k]` can reach `(-32768) * (-32768) = +2^30`. Summing 16 such products gives a worst-case value of `16 * 2^30 = +2^34` (and `2^34 + 0x4000` after adding the rounding constant). A 35-bit signed integer tops out at `2^34 - 1`, so 36 bits signed (`-2^35` to `2^35 - 1`) is the minimum signed width that guarantees exact accumulation for every possible input and coefficient combination.

Revision note: v1.0 used a 32-bit wrapping accumulator based on a literal reading of the initial wording. Following mentor review, the specification was updated to a 36-bit exact accumulator with output-only saturation.

Consequences:

- Full-range inputs and coefficients (`max_const_allmax`) never wrap inside the accumulator; after the first sample, every output saturates cleanly to `32767`.
- `alt_allmax` also accumulates exactly without 32-bit wraparound.
- The sets `sat_pos`, `sat_neg`, `sat_negneg` and `alt_maxmin` stay within 32 bits as before and produce clean saturated outputs.

> **Decision status:** `exact36` is implemented in both golden models (`scripts/golden.py` and `sw/fir_ref.c`), all vectors are regenerated, and bit-exact agreement is verified in `results/crosscheck.log`.

## 5. Tap order and state

- `h[0]` multiplies the **newest** sample `x[n]`. `h[15]` multiplies the oldest sample `x[n-15]`.
- The delay line is cleared at the start of **every** block. There is no state carried between blocks.
- Output `y[n]` exists for `n = 0 .. N-1` only. The filter tail is **not** flushed, so there are no extra output samples after the last input.

## 6. Block length

- Normal block length is `N = 256`.
- The IP accepts any length `N_SAMPLES` from 1 to 256. The computation uses exactly the first `N_SAMPLES` inputs and produces exactly `N_SAMPLES` outputs.
- Output locations at index `N_SAMPLES` and above are not modified by a run.

## 7. RTL implementation notes (non-normative)

- Declare each product as `signed [31:0]` and sign-extend to `signed [35:0]` for the adder tree and accumulator.
- Add `36'sh00000_4000`, then use `>>> 15`.
- The shifted value has 21 significant bits (range -524272 to 524288). Saturate by comparing against `32767` and `-32768`.
- Keep the full 36-bit signed width across all adder tree stages (or use the 48-bit accumulator inside DSP48 slices, which provides ample headroom).

## 8. Reference implementations

Python (`scripts/golden.py`) and C (`sw/fir_ref.c`) must produce identical results. The C reference uses `int64_t` so the 36-bit signed sum is computed without overflow:

```c
int64_t acc = 0;
for (int k = 0; k < 16; k++)
    if (i - k >= 0)
        acc += (int64_t)h[k] * (int64_t)x[i - k];
int64_t s = (acc + 0x4000LL) >> 15;
y[i] = (s > 32767) ? 32767 : (s < -32768) ? -32768 : (int16_t)s;
```

## 9. Worked examples (verified against the models)

**Impulse.** Take `x[0] = 32767`, all other `x = 0`, and `h = [1000, -2000, 3000, -4000, ...]`. Then `y[k]` equals `h[k]` exactly (`1000, -2000, 3000, -4000, 5000, -6000, ...`) while `|h[k]| < 16384`. This checks tap order and sign.

**Rounding (`h[0] = 1`, all other taps 0).** Here `y = (x + 16384) >> 15`:

| x | y |
|---|---|
| 16383 | 0 |
| 16384 | 1 |
| -16384 | 0 |
| -16385 | -1 |

**Saturation within 32 bits.** Take `h = [32767, 32767, 0, ...]` and `x = 32767` constant. Then `y = 32766, 32767, 32767, ...`. For `n = 0` the sum is `32767^2 = 1073676289`, giving `32766` (no saturation). For `n = 1` the sum is `2147352578`, shifting gives `65532`, and output saturation clamps it to `32767`.

**Full-scale 16-tap saturation (36-bit exact).** Take all 16 coefficients equal to `32767` and `x = 32767` constant (`max_const_allmax`). Then `y = 32766, 32767, 32767, ...`. At `n = 2` the sum `3221028867` exceeds 32-bit signed, and at steady state (`n >= 15`) it reaches `17178820624` (`< 2^34`). The 36-bit accumulator holds every sum without wrapping, so all outputs for `n >= 1` saturate cleanly to `32767`.

## 10. Test vector sets

Generated by `scripts/gen_vectors.py`, listed in `vectors/manifest.txt`.

| Set | What it checks |
|---|---|
| `zeros` | zero input gives zero output |
| `impulse` | tap order and sign |
| `sat_pos`, `sat_neg`, `sat_negneg` | positive and negative saturation, `(-32768) x (-32768)` |
| `alt_maxmin` | alternating extremes, saturation in both directions |
| `rounding` | the `0x4000` rounding edge |
| `short_n1`, `short_n100` | `N_SAMPLES` below 256, cleared state |
| `max_const_allmax`, `alt_allmax` | full-scale 16-tap sums exceeding 32 bits (exact 36-bit accumulation) |
| `random_sim` | 100 random blocks (simulation) |
| `random_board` | 1000 random blocks (board) |

## 11. Sign-off

Both members confirm that this definition is final.

| Member | Name | Signature | Date |
|---|---|---|---|
| A (hardware) |Garvit Meena |Garvit Meena |19 Dec |
| B (software) |Yashneil Rawat |Yashneil Rawat |19 Dec |
