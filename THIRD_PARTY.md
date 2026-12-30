# Third-Party Components and Tool Dependencies

No third-party source code is vendored in this repository at the current stage (Week 3).

## Host Tools and Standard Libraries Used

| Component | Usage | License / Terms |
|---|---|---|
| Python 3 Standard Library | `scripts/golden.py`, `scripts/gen_vectors.py`, `scripts/crosscheck.py` | PSF License |
| GCC / C99 Standard Library | Compiling and verifying `sw/fir_ref.c` | GPLv3 with GCC Runtime Library Exception |

## Target Platform Dependencies (Week 2+; used in Week 3 for the build and board test)

| Component | Planned Usage | License / Terms |
|---|---|---|
| AMD/Xilinx Vivado | RTL synthesis, implementation, bitstream generation | AMD/Xilinx End User License Agreement |
| AMD/Xilinx Vitis & Standalone BSP (`xil_io.h`, `xparameters.h`) | Bare-metal ARM driver and board testbench | MIT / AMD Xilinx Proprietary (per BSP header) |

Any external RTL IP, scripts, or libraries added in later weeks will be recorded here with their upstream source URL and license.
