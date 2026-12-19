#ifndef FIR_DRIVER_H
#define FIR_DRIVER_H

#include <stdint.h>

#define FIR_ID_VALUE        0xF1A00101u

#define FIR_REG_CTRL        0x000u
#define FIR_REG_STATUS      0x004u
#define FIR_REG_N_SAMPLES   0x008u
#define FIR_REG_ID          0x00Cu
#define FIR_REG_COEF(k)     (0x010u + 4u * (unsigned)(k))
#define FIR_REG_CYCLES      0x050u
#define FIR_REG_IN(i)       (0x400u + 4u * (unsigned)(i))
#define FIR_REG_OUT(i)      (0x800u + 4u * (unsigned)(i))

#define FIR_CTRL_START      (1u << 0)
#define FIR_CTRL_SOFT_RESET (1u << 1)

#define FIR_STATUS_BUSY     (1u << 0)
#define FIR_STATUS_DONE     (1u << 1)
#define FIR_STATUS_ERROR    (1u << 2)

#define FIR_N_MAX           256u
#define FIR_N_TAPS          16u

#define FIR_OK              0
#define FIR_ERR_ID          (-1)
#define FIR_ERR_PARAM       (-2)
#define FIR_ERR_TIMEOUT     (-3)
#define FIR_ERR_BUSY        (-4)

#define FIR_DEFAULT_TIMEOUT 1000000u

int      fir_init(uintptr_t base);
void     fir_set_coefs(uintptr_t base, const int16_t coefs[FIR_N_TAPS]);
int      fir_load(uintptr_t base, const int16_t *samples, unsigned int n);
void     fir_start(uintptr_t base);
int      fir_is_done(uintptr_t base);
void     fir_read(uintptr_t base, int16_t *out, unsigned int n);
int      fir_run(uintptr_t base, const int16_t *in, int16_t *out, unsigned int n);
uint32_t fir_get_cycles(uintptr_t base);
uint32_t fir_get_status(uintptr_t base);

#ifdef FIR_SIM_IO
void     fir_sim_write32(uintptr_t addr, uint32_t val);
uint32_t fir_sim_read32(uintptr_t addr);
#endif

#endif
