#include "fir_driver.h"

#ifdef FIR_SIM_IO
static inline void reg_write32(uintptr_t addr, uint32_t val) {
    fir_sim_write32(addr, val);
}
static inline uint32_t reg_read32(uintptr_t addr) {
    return fir_sim_read32(addr);
}
#else
#include "xil_io.h"
static inline void reg_write32(uintptr_t addr, uint32_t val) {
    Xil_Out32((UINTPTR)addr, (u32)val);
}
static inline uint32_t reg_read32(uintptr_t addr) {
    return (uint32_t)Xil_In32((UINTPTR)addr);
}
#endif

static uintptr_t g_fir_base = 0;
static unsigned int g_cached_n = FIR_N_MAX;

int fir_init(uintptr_t base) {
    g_fir_base = base;
    reg_write32(base + FIR_REG_CTRL, FIR_CTRL_SOFT_RESET);
    g_cached_n = FIR_N_MAX;
    if (reg_read32(base + FIR_REG_ID) != FIR_ID_VALUE) {
        return FIR_ERR_ID;
    }
    return FIR_OK;
}

void fir_set_coefs(uintptr_t base, const int16_t coefs[FIR_N_TAPS]) {
    for (unsigned int k = 0; k < FIR_N_TAPS; k++) {
        reg_write32(base + FIR_REG_COEF(k), (uint32_t)(uint16_t)coefs[k]);
    }
}

int fir_load(uintptr_t base, const int16_t *samples, unsigned int n) {
    if (n == 0 || n > FIR_N_MAX) {
        return FIR_ERR_PARAM;
    }
    if (n != g_cached_n) {
        reg_write32(base + FIR_REG_N_SAMPLES, (uint32_t)n);
        g_cached_n = n;
    }
    for (unsigned int i = 0; i < n; i++) {
        reg_write32(base + FIR_REG_IN(i), (uint32_t)(uint16_t)samples[i]);
    }
    return FIR_OK;
}

void fir_start(uintptr_t base) {
    reg_write32(base + FIR_REG_CTRL, FIR_CTRL_START);
}

int fir_is_done(uintptr_t base) {
    return (reg_read32(base + FIR_REG_STATUS) & FIR_STATUS_DONE) != 0u;
}

void fir_read(uintptr_t base, int16_t *out, unsigned int n) {
    for (unsigned int i = 0; i < n; i++) {
        out[i] = (int16_t)(uint16_t)reg_read32(base + FIR_REG_OUT(i));
    }
}

int fir_run(uintptr_t base, const int16_t *in, int16_t *out, unsigned int n) {
    int rc = fir_load(base, in, n);
    if (rc != FIR_OK) {
        return rc;
    }
    fir_start(base);
    unsigned int polls = FIR_DEFAULT_TIMEOUT;
    while (!fir_is_done(base)) {
        if (--polls == 0u) {
            return FIR_ERR_TIMEOUT;
        }
    }
    if ((reg_read32(base + FIR_REG_STATUS) & FIR_STATUS_ERROR) != 0u) {
        return FIR_ERR_BUSY;
    }
    fir_read(base, out, n);
    return FIR_OK;
}

uint32_t fir_get_cycles(uintptr_t base) {
    return reg_read32(base + FIR_REG_CYCLES);
}

uint32_t fir_get_status(uintptr_t base) {
    return reg_read32(base + FIR_REG_STATUS);
}
