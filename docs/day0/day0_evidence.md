# Day-0 Bring-Up and Toolchain Evidence

This log records the Day-0 environment, toolchain, and baseline readiness checks for T-1 (Zynq FIR Accelerator).

## 1. Team and Repository Setup

| Item | Details |
|---|---|
| Project | T-1: Zynq FIR Accelerator with a Vitis Driver |
| Member A (Hardware) | Garvit Meena (`mehargarv-max`) |
| Member B (Software) | Yashneil Rawat (`Yashneil19`) |
| Repository | `ssa-iitb-winter26-T-1-Zynq-FIR-accelerator` |
| Target Board / Device | PYNQ-Z2 — `xc7z020clg400-1` (220 DSP48E1 slices) |

## 2. Toolchain Verification

- **Vivado version:** `Vivado v2026.2 (64-bit)` (SW Build 6713330, IP Build 6713107)
- **Vitis version:** `Vitis Unified IDE v2026.2.0`
- **Python & GCC:** `Python 3.9.14` & `gcc.exe (MinGW.org GCC-6.3.0-1) 6.3.0`

[vivado_version.png]
[vitis_version.png]

## 3. Baseline Sanity Check

- **Physical board status:** No physical Zynq board has been issued yet; verification is run in simulation using Vivado `xsim`.
- **Simulation & golden model check:** Verified `scripts/crosscheck.py` (284,005 outputs), `sw/test_driver.c` (284,005 outputs), and Vivado `xsim` (`results/xsim.log`, all 12 simulation sets + AXI register checks) pass bit-exact under the 36-bit exact accumulator rule.

## 4. Evidence Checklist

- [x] Vivado & Vitis installed and version screenshots recorded above
- [x] Target Zynq-7000 part (`xc7z020clg400-1`) and DSP48 slice count verified
- [x] Baseline golden model and Vivado `xsim` simulation verified
- [x] Both team members configured Git `user.name` and `user.email` on their own accounts
