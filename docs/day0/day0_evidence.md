# Day-0 Bring-Up and Toolchain Evidence

This log records the Day-0 environment, toolchain, and board readiness checks for T-1 (Zynq FIR Accelerator).

## 1. Team and Repository Setup

| Item | Details |
|---|---|
| Project | T-1: Zynq FIR Accelerator with a Vitis Driver |
| Member A (Hardware) | `[Garvit Meena / https://github.com/mehargarv-max]` |
| Member B (Software) | `[Yashneil Rawat / GitHub handle]` |
| Repository | `ssa-iitb-winter26-T-1-Zynq-FIR-accelerator` |
| Target Board / Device | `[ PYNQ-Z2 — xc7z020clg400-1]` |

## 2. Toolchain Verification

Replace the placeholders below with actual command outputs or screenshots from your local machines before pushing.

- **Vivado version:** `[Paste output of: vivado -version]`
- **Vitis version:** `[Paste output of: vitis -version]`
- **Python & GCC:** `[Paste output of: python3 --version && gcc --version]`

## 3. Board / Baseline Sanity Check

- **JTAG / UART connection:** `[Confirm board detected in Vivado Hardware Manager / serial port name]`
- **Hello World / Blinky bring-up:** `[Attach screenshot or UART log in docs/day0/ and link it here]`

## 4. Evidence Checklist

- [ ] Vivado & Vitis installed and version output recorded above
- [ ] Target Zynq-7000 part and DSP48 slice count verified
- [ ] Baseline board connection / UART output screenshot saved
- [ ] Both team members verified Git `user.name` and `user.email` on their own accounts
