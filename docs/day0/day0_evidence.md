# Day-0 Bring-Up and Toolchain Evidence

This log records the Day-0 environment, toolchain, and board readiness checks for T-1 (Zynq FIR Accelerator).

## 1. Team and Repository Setup

| Item | Details |
|---|---|
| Project | T-1: Zynq FIR Accelerator with a Vitis Driver |
| Member A (Hardware) | `[Garvit Meena / https://github.com/mehargarv-max]` |
| Member B (Software) | `[Yashneil Rawat /https://github.com/Yashneil19]` |
| Repository | `ssa-iitb-winter26-T-1-Zynq-FIR-accelerator` |
| Target Board / Device | `[ PYNQ-Z2 — xc7z020clg400-1]` |

## 2. Toolchain Verification

Replace the placeholders below with actual command outputs or screenshots from your local machines before pushing.

- **Vivado version:** `[Vivado v2026.2 (64-bit)
SW Build 6713330 on Sat Nov 07 01:26:36 MST 2026
IP Build 6713107 on Fri Nov 06 12:30:50 MST 2026
Tool Version Limit: 2026.11]`
- **Vitis version:** `[Vitis Unified IDE v2026.2.0]`
- **Python & GCC:** `[Python 3.9.14 & gcc.exe (MinGW.org GCC-6.3.0-1) 6.3.0]`

## 3. Board / Baseline Sanity Check

- **JTAG / UART connection:** `[Confirm board detected in Vivado Hardware Manager / serial port name]`
- **Hello World / Blinky bring-up:** `[Attach screenshot or UART log in docs/day0/ and link it here]`

## 4. Evidence Checklist

- [ ] Vivado & Vitis installed and version output recorded above
- [ ] Target Zynq-7000 part and DSP48 slice count verified
- [ ] Baseline board connection / UART output screenshot saved
- [ ] Both team members verified Git `user.name` and `user.email` on their own accounts
