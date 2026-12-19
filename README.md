# T-1: Zynq FIR Accelerator with a Vitis Driver

A 16-tap fixed-point FIR filter accelerator targeting Zynq-7000 programmable logic, controlled by the ARM Cortex-A9 PS over AXI4-Lite (`fir_axil` v1.1, ID `0xF1A00101`).

**Team:**
- Garvit Meena (`24B3968`)
- Yashneil Rawat (`24B3907`)

## Architecture Summary

- **Inputs (`x[n]`):** 16-bit signed integers, up to `N = 256` samples per block (`N_SAMPLES` configurable from 1 to 256).
- **Coefficients (`h[k]`):** 16 taps, 16-bit signed Q1.15.
- **Accumulator:** 36-bit signed exact accumulator (handles the worst-case sum `16 * 2^30 = 2^34` plus rounding without overflow).
- **Output (`y[n]`):** Round half up (`+ 0x4000`), arithmetic right shift by 15, saturated to 16-bit signed at the output only.
- **Interface:** 4 KB AXI4-Lite slave with control/status registers, 16 coefficient registers, a hardware cycle counter (`CYCLES` at `0x050`), and 256-word input/output BRAM buffers.

## Repository Layout

```text
docs/
  kernel.md          Bit-exact kernel specification (v1.1, 36-bit exact accumulator)
  regmap.md          AXI4-Lite register map and driver API (v1.0, Week 2 cross-checked)
  day0_evidence.md   Day-0 toolchain and baseline evidence
  FIR_engine.png     Pipelined FIR engine block sketch
  Week 1_Report.pdf  Week 1 submission report
rtl/
  fir_engine.v       Pipelined 16-tap fixed-point FIR engine (36-bit exact accumulator)
  fir_axil.v         AXI4-Lite slave wrapper with register file and IN/OUT BRAM buffers
tb/
  tb_fir_axil.v      Self-checking AXI4-Lite testbench across register checks and all 12 sim sets
scripts/
  golden.py          Python golden reference model
  gen_vectors.py     Test vector and C header generator
  crosscheck.py      Bit-exact cross-check between Python, C, and expected vectors
  run_xsim.bat       One-command Vivado xsim runner (writes results/xsim.log)
sw/
  fir_ref.c          C99 golden reference implementation
  fir_driver.h       Register map macros and driver API declarations
  fir_driver.c       FIR accelerator driver (reused unmodified in simulation and on Zynq)
  test_driver.c      Simulation driver test suite across all 13 vector sets
  vectors.h          Auto-generated C header with all 13 test vector sets
vectors/
  manifest.txt       Vector set index (exact36 accumulator)
  *_coef.hex, *_in.hex, *_exp.hex   39 hex vector files across 13 sets
results/
  crosscheck.log     Golden model cross-check log (284,005 values)
  driver_test.log    Compiled C driver simulation test log (284,005 values)
```

## Running Verification

### 1. Golden Model Cross-Check (Python + C)
```bash
python3 scripts/gen_vectors.py --out vectors --header sw/vectors.h
python3 scripts/crosscheck.py
```

### 2. Driver Compilation and Simulation Tests (GCC)
```bash
gcc -O2 -std=c99 -Wall -Wextra -Werror -DFIR_SIM_IO sw/test_driver.c sw/fir_driver.c sw/fir_ref.c -o test_driver
./test_driver
```

### 3. RTL Simulation (Vivado `xsim`)
From a Vivado Tcl Shell or Command Prompt with Vivado `settings64.bat` loaded:
```cmd
scripts\run_xsim.bat
```
This compiles `rtl/fir_engine.v`, `rtl/fir_axil.v`, and `tb/tb_fir_axil.v`, runs all register/AXI handshake checks and all 12 simulation vector sets (28,005 samples), and saves the log to `results/xsim.log`.

## AI Use

AI assistance was used for:
- Structuring and editing repository documentation (`README.md`, `THIRD_PARTY.md`, `docs/day0_evidence.md`, and the v1.1 update to `docs/kernel.md`).
- Updating the Python/C golden models and vector generator scripts to the 36-bit exact accumulator rule, and drafting boilerplate for the Week 2 RTL, testbench, and C driver harness.
- Troubleshooting Vivado 2026.1 licensing and Git repository cleanup.

How we checked and verified the output:
- Ran `scripts/crosscheck.py` and `sw/test_driver.c` to verify bit-exact agreement (`PY == C == DRV == EXP`) across all 13 vector sets (284,005 outputs).
- Verified RTL register offsets, reset values, sign-extension, and all 12 simulation vector sets in Vivado `xsim` (`results/xsim.log`).
- Hand-checked the 36-bit accumulator worst-case bound ($16 \times 2^{30} = 2^{34}$), rounding edge cases, and pipeline latency (`N + 4` cycles).

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE). Third-party components and tool dependencies are tracked in [THIRD_PARTY.md](THIRD_PARTY.md).

## AI USE

AI assistance was used for:
- Structuring and editing repository documentation (`README.md`, `THIRD_PARTY.md`, `docs/day0_evidence.md`, and the v1.1 update to `docs/kernel.md`).
- Updating the Python/C golden models and vector generator scripts (`scripts/golden.py`, `sw/fir_ref.c`, `scripts/gen_vectors.py`) from the 32-bit wrapping rule to the 36-bit exact accumulator rule.
- Troubleshooting Vivado 2026.1 licensing and Git repository cleanup.

How we checked and verified the output:
- Regenerated all 13 vector sets and `sw/vectors.h`, then ran `scripts/crosscheck.py` to verify bit-exact agreement (`PY == C == EXP`) across all 284,005 output samples (`results/crosscheck.log`).
- Hand-checked the worst-case accumulator bound ($16 \times 2^{30} = 2^{34}$, requiring 36 signed bits with rounding), rounding edge cases (`+0x4000 >> 15`), and `max_const_allmax` outputs (`32766, 32767, ...`).
- Verified the Vivado toolchain and Zynq-7000 target part locally.
