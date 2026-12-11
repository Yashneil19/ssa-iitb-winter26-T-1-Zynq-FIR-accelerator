# T-1 FIR Accelerator: Kernel Definition

| | |
|---|---|
| Document | `docs/kernel.md` |
| Version | 1.0 (Week 1 freeze) |
| Status | **Frozen when both members sign** (see the end of this file) |
| Companion documents | `docs/regmap.md`, `vectors/manifest.txt` |

This document defines the computation exactly, so that the Python model, the C reference and the RTL produce identical results bit for bit.

## 1. Data formats

| Item | Format | Notes |
|---|---|---|
| Input sample `x[n]` | 16-bit signed integer, two's complement | range -32768 to 32767 |
| Coefficient `h[k]`, k = 0..15 | 16-bit signed, Q1.15 | real value = integer / 32768 |
| Product `h[k] * x[n-k]` | 32-bit signed | the largest magnitude is 2^30, so it always fits |
| Accumulator | **32-bit signed, wraps** (see section 4) | |
| Output `y[n]` | 16-bit signed integer | saturated |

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
2. Sum the 16 products in a 32-bit signed accumulator (two's complement wraparound, section 4).
3. Add `0x4000`, again in 32 bits with wraparound.
4. Shift right arithmetically by 15. The result is a signed value in the range -65536 to 65535.
5. Saturate to -32768 to 32767. This is `y[n]`.

## 4. Accumulator rule (decision)

**The 32-bit accumulator wraps in two's complement.** There is no intermediate saturation and no wider accumulator. The same rule applies in the Python model, the C reference and the RTL.

Why this needs writing down: the sum of 16 products can reach 16 x 2^30 = 2^34, which does not fit in 32 bits. With full-range coefficients the sum can overflow, and the wrapped value is then shifted and saturated like any other. The spec says "the sum is held in 32 bits", and this is the literal reading.

Consequences you should know about:

- Using all 16 taps at maximum value with a maximum constant input does **not** produce a clean saturated output. The first outputs saturate, then the wrapped sum gives other values. The vector set `max_const_allmax` captures this, and `alt_allmax` does the same for alternating input. Both are labelled `wrap_sensitive`.
- The sets `sat_pos`, `sat_neg`, `sat_negneg` and `alt_maxmin` keep the sum inside 32 bits, so they give the same result under any accumulator rule.
- Typical filters have coefficients that sum to about 1.0 or less, so overflow does not happen in normal use.

> **Decision status:** wrap32 is implemented in both golden models and verified by `results/crosscheck.log`. Confirmed with mentor: ____ (date / initials).
> If the rule ever changes, regenerate the vectors with `gen_vectors.py --acc ...` and rerun `crosscheck.py`.

## 5. Tap order and state

- `h[0]` multiplies the **newest** sample `x[n]`. `h[15]` multiplies the oldest sample `x[n-15]`.
- The delay line is cleared at the start of **every** block. There is no state carried between blocks.
- Output `y[n]` exists for `n = 0 .. N-1` only. The filter tail is **not** flushed, so there are no extra output samples after the last input.

## 6. Block length

- Normal block length is `N = 256`.
- The IP accepts any length `N_SAMPLES` from 1 to 256. The computation uses exactly the first `N_SAMPLES` inputs and produces exactly `N_SAMPLES` outputs.
- Output locations at index `N_SAMPLES` and above are not modified by a run.

## 7. RTL implementation notes (non-normative)

- Declare the products and accumulator as `signed [31:0]`. Natural 32-bit truncation gives the wraparound.
- Add `32'sh0000_4000`, then use `>>> 15`.
- The shifted value has 17 significant bits. Saturate by testing it against 32767 and -32768.
- If you pipeline the adder tree, make sure every stage keeps the signed 32-bit width. Do not let the tool widen it.

## 8. Reference implementations

Python (`scripts/golden.py`) and C (`sw/fir_ref.c`) must give the same results. The C version accumulates in `uint32_t` to avoid signed-overflow undefined behaviour:

```c
uint32_t acc = 0;
for (int k = 0; k < 16; k++)
    if (i - k >= 0)
        acc += (uint32_t)((int32_t)h[k] * x[i - k]);
int32_t s = (int32_t)(acc + 0x4000u) >> 15;   /* arithmetic shift on the target compiler */
y[i] = (s > 32767) ? 32767 : (s < -32768) ? -32768 : (int16_t)s;
```

## 9. Worked examples (verified against the models)

**Impulse.** Take `x[0] = 32767`, all other `x = 0`, and `h = [1000, -2000, 3000, -4000, ...]`. Then `y[k]` equals `h[k]` exactly (`1000, -2000, 3000, -4000, 5000, -6000, ...`) while `|h[k]| < 16384`. This checks tap order and sign.

**Rounding (h[0] = 1, all other taps 0).** Here `y = (x + 16384) >> 15`:

| x | y |
|---|---|
| 16383 | 0 |
| 16384 | 1 |
| -16384 | 0 |
| -16385 | -1 |

**Saturation without overflow.** Take `h = [32767, 32767, 0, ...]` and `x = 32767` constant. Then `y = 32766, 32767, 32767, ...`. For `n = 0` the sum is `32767^2 = 1073676289`, giving 32766 (no saturation). For `n = 1` the sum is `2147352578` (still below 2^31), shifting gives 65532, and that saturates to 32767.

**Wraparound.** Take all 16 coefficients equal to 32767 and `x = 32767` constant. Then `y = 32766, 32767, -32768, -8, ...`. At `n = 2` the true sum `3221028867` exceeds 2^31, so it wraps to a negative number, and the result saturates to -32768.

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
| `max_const_allmax`, `alt_allmax` | literal spec cases, `wrap_sensitive` |
| `random_sim` | 100 random blocks (simulation) |
| `random_board` | 1000 random blocks (board) |

## 11. Sign-off

Both members confirm that this definition is final.

| Member | Name | Signature | Date |
|---|---|---|---|
| A (hardware) | | | |
| B (software) | | | |
