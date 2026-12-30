# T-1 FIR Accelerator: Register Map

| | |
|---|---|
| Document | `docs/regmap.md` |
| Version | 1.0 (Week 1 interface freeze) |
| IP name / version | `fir_axil` v1.1 (ID register `0xF1A00101`) |
| Status | **Frozen when both members sign** (see the end of this file) |
| Companion documents | `docs/kernel.md` |

The RTL, the driver (`sw/fir_driver.h`) and this document must match on every offset, field and reset value. Any change after the freeze needs both members to agree in writing and all three to be updated together.

## 1. Bus interface

| Property | Value |
|---|---|
| Protocol | AXI4-Lite slave |
| Data width | 32 bits |
| Address window | 4 KB (`0x000` to `0xFFF`, 12 address bits); the base address is set in the block design |
| Clock | `s_axi_aclk`, 100 MHz target |
| Reset | `s_axi_aresetn`, active low |
| Access size | Full 32-bit words only. `WSTRB` is **ignored** (treated as `0xF`); the driver always uses 32-bit accesses (`Xil_Out32` / `Xil_In32`) |
| Address alignment | Address bits [1:0] are ignored |
| Responses | Always `OKAY`, including for reserved or unmapped addresses (never `SLVERR` or `DECERR`, so the processor cannot fault) |
| Ordering | One write and one read transaction at a time; the write address and write data channels may arrive in either order |

Block RAM regions (`IN_BUF`, `OUT_BUF`) have a one-clock read latency. The slave must hold `RVALID` low until the data is valid, then hold `RVALID` and the data stable until `RREADY`.

## 2. Address map

| Offset | Name | Access | Reset value | Description |
|---|---|---|---|---|
| `0x000` | `CTRL` | W | reads `0x00000000` | bit 0 `START`, bit 1 `SOFT_RESET` |
| `0x004` | `STATUS` | R | `0x00000000` | bit 0 `BUSY`, bit 1 `DONE`, bit 2 `ERROR` |
| `0x008` | `N_SAMPLES` | R/W | `0x00000100` (256) | number of samples per run, 1 to 256 |
| `0x00C` | `ID` | R | `0xF1A00101` | constant identifying the IP and version |
| `0x010` to `0x04C` | `COEF[0..15]` | R/W | `0x00000000` each | one coefficient per word; address = `0x010 + 4*k` |
| `0x050` | `CYCLES` | R | `0x00000000` | clock cycles the last run was busy |
| `0x054` to `0x3FC` | reserved | | reads 0 | writes ignored |
| `0x400` to `0x7FC` | `IN_BUF[0..255]` | W | contents undefined | input sample `i` at `0x400 + 4*i` |
| `0x800` to `0xBFC` | `OUT_BUF[0..255]` | R | contents undefined | output sample `i` at `0x800 + 4*i` |
| `0xC00` to `0xFFF` | reserved | | reads 0 | writes ignored |

`CYCLES` at `0x050` is an addition to the reference map. It is the cycle counter that the measurement section requires.

## 3. Register details

### 3.1 `CTRL` (0x000, write only)

| Bits | Name | Behaviour |
|---|---|---|
| 0 | `START` | Writing 1 starts a run, if the IP is not busy. Self-clearing. If `BUSY` is set, the write is ignored and `STATUS.ERROR` is set. |
| 1 | `SOFT_RESET` | Writing 1 resets the IP (see section 4). Self-clearing. |
| 31:2 | | Reserved. Writes ignored. |

- Reads of `CTRL` return 0.
- If bits 0 and 1 are written together, `SOFT_RESET` wins and the start is ignored (no error).

### 3.2 `STATUS` (0x004, read only)

| Bit | Name | Meaning |
|---|---|---|
| 0 | `BUSY` | 1 while a run is in progress. |
| 1 | `DONE` | 1 when the last run finished and the outputs are valid. Cleared by the **next accepted start** (or soft reset). |
| 2 | `ERROR` | 1 if a start was written while `BUSY`. Sticky: cleared by the next accepted start or by soft reset. |
| 31:3 | | Always 0. |

`BUSY` and `DONE` are never both 1. `BUSY` falls and `DONE` rises in the same clock cycle. Writes to `STATUS` are ignored.

### 3.3 `N_SAMPLES` (0x008, read/write)

- Bits [8:0] hold the value; bits [31:9] read as 0.
- Valid values are 1 to 256. A write of 0 or of a value above 256 is **ignored**; the register keeps its previous value.
- Writes while `BUSY` are ignored.
- A run uses the first `N_SAMPLES` input words and writes `N_SAMPLES` output words. Output words above that index are unchanged.

### 3.4 `ID` (0x00C, read only)

`0xF1A00101`: upper half `F1A0` identifies the IP (FIR accelerator), then major version `01`, minor version `01`. Writes are ignored.

### 3.5 `COEF[k]` (0x010 + 4k, read/write)

- Bits [15:0] hold the coefficient (Q1.15, two's complement). Bits [31:16] are **ignored on write**.
- Reads return the stored value **sign-extended to 32 bits**.
- `COEF[0]` multiplies the newest sample `x[n]`, `COEF[15]` multiplies `x[n-15]` (see `docs/kernel.md`).
- Writes while `BUSY` are ignored.

### 3.6 `CYCLES` (0x050, read only)

- The number of clock cycles in which `STATUS.BUSY` was 1 during the most recent run.
- Cleared to 0 when a start is accepted. Increments every clock while `BUSY` is 1. Holds its value after `DONE`.
- Saturates at `0xFFFFFFFF` (cannot happen in practice).
- Software converts cycles to time using the PL clock frequency (100 MHz, so 10 ns per cycle). Read the actual clock from the platform, not from this document.

### 3.7 `IN_BUF[i]` (0x400 + 4i, write only)

- Bits [15:0] hold the sample (two's complement). Bits [31:16] are **ignored on write**.
- Reads return 0.
- Writes while `BUSY` are ignored.
- Contents are not cleared by reset and are undefined after power up.

### 3.8 `OUT_BUF[i]` (0x800 + 4i, read only)

- Reads return the output sample **sign-extended to 32 bits**.
- Valid when `STATUS.DONE` = 1. Reads while `BUSY` return 0.
- Writes are ignored. Contents are not cleared by reset.

## 4. Reset behaviour

| Event | Effect |
|---|---|
| Hardware reset (`s_axi_aresetn` low) | All registers take their reset value from the table in section 2, including `COEF` = 0 and `N_SAMPLES` = 256. The engine goes idle. |
| `CTRL.SOFT_RESET` | Same as hardware reset **except** that `COEF[0..15]` keep their values. `STATUS` = 0, `CYCLES` = 0, `N_SAMPLES` = 256, engine idle. A run in progress is aborted; its `OUT_BUF` contents are undefined and `DONE` is not set. Buffer contents are not touched. |

## 5. Programming sequence

1. Write `COEF[0..15]` (once, they persist between runs).
2. Optionally write `N_SAMPLES` (default 256).
3. Write `IN_BUF[0..N-1]`.
4. Write `CTRL = 1` (`START`).
5. Poll `STATUS` until `DONE` (bit 1) is 1. If `ERROR` (bit 2) is 1, a start was rejected.
6. Read `OUT_BUF[0..N-1]`. Optionally read `CYCLES`.

For another block, repeat steps 3 to 6. The filter state is cleared by hardware at every start.

## 6. Driver mapping

| Driver function | Registers used |
|---|---|
| `fir_init(base)` | writes `CTRL.SOFT_RESET`, reads `ID`, compares with `0xF1A00101` |
| `fir_set_coefs(base, coefs)` | writes `COEF[0..15]` |
| `fir_load(base, samples, n)` | writes `N_SAMPLES` (if `n` differs), writes `IN_BUF[0..n-1]` |
| `fir_start(base)` | writes `CTRL.START` |
| `fir_is_done(base)` | reads `STATUS`, returns bit 1 |
| `fir_read(base, out, n)` | reads `OUT_BUF[0..n-1]`, truncates each word to `int16_t` |
| `fir_run(base, in, out, n)` | `fir_load`, `fir_start`, poll `STATUS` with timeout, `fir_read` |
| (measurement) | reads `CYCLES` |

## 7. C definitions (`sw/fir_driver.h`)

```c
#define FIR_ID_VALUE        0xF1A00101u

#define FIR_REG_CTRL        0x000u
#define FIR_REG_STATUS      0x004u
#define FIR_REG_N_SAMPLES   0x008u
#define FIR_REG_ID          0x00Cu
#define FIR_REG_COEF(k)     (0x010u + 4u * (unsigned)(k))   /* k = 0..15  */
#define FIR_REG_CYCLES      0x050u
#define FIR_REG_IN(i)       (0x400u + 4u * (unsigned)(i))   /* i = 0..255 */
#define FIR_REG_OUT(i)      (0x800u + 4u * (unsigned)(i))   /* i = 0..255 */

#define FIR_CTRL_START      (1u << 0)
#define FIR_CTRL_SOFT_RESET (1u << 1)

#define FIR_STATUS_BUSY     (1u << 0)
#define FIR_STATUS_DONE     (1u << 1)
#define FIR_STATUS_ERROR    (1u << 2)

#define FIR_N_MAX           256u
#define FIR_N_TAPS          16u
```

## 8. Cross-check table

Fill this in at the end of Week 2 (RTL) and Week 3 (board). Every row must read "match".

| Item | Document | RTL (`rtl/`) | Driver (`sw/`) |
|---|---|---|---|
| `CTRL` offset and bits | 0x000, [0] START, [1] SOFT_RESET | match | match |
| `STATUS` offset and bits | 0x004, [0] BUSY, [1] DONE, [2] ERROR | match | match |
| `N_SAMPLES` offset, reset | 0x008, 256 | match | match |
| `ID` offset, value | 0x00C, 0xF1A00101 | match | match |
| `COEF` base, stride, reset | 0x010, 4, 0 | match | match |
| `CYCLES` offset | 0x050 | match | match |
| `IN_BUF` base | 0x400 | match | match |
| `OUT_BUF` base | 0x800 | match | match |
| Sign extension on `COEF`, `OUT_BUF` reads | yes | match | match |
| `START` while busy | ERROR set, start ignored | match | match |
| `DONE` cleared by | next accepted start | match | match |

Week 3 verification: every row above was re-checked against the RTL (`rtl/fir_axil.v`) and the driver (`sw/fir_driver.h`) on 30 Dec 2026. The RTL passes the register checks and all 13 vector sets in Vivado `xsim` (`results/xsim.log`), including 1000 random blocks. No register offset or reset value changed after the Week 1 freeze.

## 9. Sign-off (interface freeze)

Both members agree that this register map is final. Commit with the message `Freeze register map v1.0`.

| Member | Name | Signature | Date |
|---|---|---|---|
| A (hardware) |Garvit Meena | Garvit Meena  |19 Dec |
| B (software) |Yashneil Rawat |Yashneil Rawat | 19 Dec|
