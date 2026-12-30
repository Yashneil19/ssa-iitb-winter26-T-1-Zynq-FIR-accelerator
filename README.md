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
  day0/day0_evidence.md  Day-0 toolchain and baseline evidence
  FIR_engine.png     Pipelined FIR engine block sketch
  Week 1_Report.pdf  Week 1 submission report
rtl/
  fir_engine.v       Pipelined 16-tap fixed-point FIR engine (36-bit exact accumulator)
  fir_axil.v         AXI4-Lite slave wrapper with register file and IN/OUT BRAM buffers
tb/
  tb_fir_axil.v      Self-checking AXI4-Lite testbench across register checks and all 13 vector sets
scripts/
  bd_sys.tcl         Block design (PS7 + SmartConnect + fir_axil) at 0x40000000
  build_hw.tcl       Project -> bitstream -> reports -> .xsa (run from repo root)
  golden.py          Python golden reference model
  gen_vectors.py     Test vector and C header generator
  crosscheck.py      Bit-exact cross-check between Python, C, and expected vectors
  run_xsim.bat       One-command Vivado xsim runner (writes results/xsim.log)
sw/
  fir_ref.c          C99 golden reference implementation
  fir_driver.h       Register map macros and driver API declarations
  fir_driver.c       FIR accelerator driver (reused unmodified in simulation and on Zynq)
  test_driver.c      Simulation driver test suite across all 13 vector sets (C model of the IP)
  board_app.c        Vitis bare-metal board test: same driver, all 13 sets, serial log
  vectors.h          Auto-generated C header with all 13 test vector sets
vectors/
  manifest.txt       Vector set index (exact36 accumulator)
  *_coef.hex, *_in.hex, *_exp.hex   39 hex vector files across 13 sets
results/
  xsim.log           RTL simulation log, 13 sets (1000 random_board blocks)
  timing_summary.rpt, check_timing.rpt, utilization.rpt, power.rpt   post-route reports (100 MHz)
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
This compiles `rtl/fir_engine.v`, `rtl/fir_axil.v`, and `tb/tb_fir_axil.v`, runs all register/AXI handshake checks and all 13 vector sets, including the 1000 random_board blocks (284,005 samples), and saves the log to `results/xsim.log`.

## Work Division

| # | Work | Done by |
|---|------|---------|
| 1 | Day-0 toolchain setup (Vivado, Vitis, device and DSP check) and evidence log | Yashneil |
| 2 | Kernel definition document, including the move to a 36-bit accumulator | Garvit |
| 3 | AXI4-Lite register map and driver API document | Garvit |
| 4 | FIR engine sketch | Yashneil |
| 5 | Python golden model and C reference filter | Yashneil |
| 6 | Test vector and C header generator, with the 13 vector sets | Yashneil |
| 7 | Cross-check of Python, C and expected outputs | Yashneil |
| 8 | FIR engine RTL (pipelined, 16 taps) | Garvit |
| 9 | AXI4-Lite slave, registers and input/output buffers (RTL) | Garvit |
| 10 | Self-checking testbench, xsim run script and simulation log | Garvit |
| 11 | C driver (header and source) | Yashneil |
| 12 | Driver test suite and test log | Yashneil |
| 13 | Repository documentation (README, third-party list, license, AI use statement) | Garvit |

## AI Use

AI assistance was used for:
- Updating the Python/C golden models and vector generator scripts to the 36-bit exact accumulator rule, and drafting boilerplate for the Week 2 RTL, testbench, and C driver harness.
- Troubleshooting Vivado 2026.2 licensing and Git repository cleanup.

How we checked and verified the output:
- Ran `scripts/crosscheck.py` and `sw/test_driver.c` to verify bit-exact agreement (`PY == C == DRV == EXP`) across all 13 vector sets (284,005 outputs).
- Verified RTL register offsets, reset values, sign-extension, and all 13 vector sets in Vivado `xsim` (`results/xsim.log`).
- Hand-checked the 36-bit accumulator worst-case bound ($16 \times 2^{30} = 2^{34}$), rounding edge cases, and pipeline latency (`N + 4` cycles).

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE). Third-party components and tool dependencies are tracked in [THIRD_PARTY.md](THIRD_PARTY.md).

## Week 3: integration, hardware build, board test

```text
vivado -mode batch -source scripts/build_hw.tcl      # project -> bitstream -> reports -> results/fir_system.xsa
```
Board test (Vitis): create a platform from `results/fir_system.xsa`, add `sw/board_app.c`, `sw/fir_driver.c`, `sw/fir_ref.c` (do **not** define `FIR_SIM_IO`), run, and save the serial output to `results/board_test.log`.
