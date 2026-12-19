#include <stdio.h>
#include <stdint.h>
#include <string.h>

#include "fir_driver.h"
#include "vectors.h"

void fir_ref(const int16_t *x, const int16_t *h, int16_t *y, int n);

#define SIM_BASE ((uintptr_t)0x43C00000u)

static struct {
    uint32_t n_samples;
    uint32_t status;
    uint32_t cycles;
    int16_t  coef[FIR_N_TAPS];
    int16_t  in_buf[FIR_N_MAX];
    int16_t  out_buf[FIR_N_MAX];
    int      busy_polls_left;
} g_hw;

static void hw_reset(void) {
    memset(&g_hw, 0, sizeof(g_hw));
    g_hw.n_samples = FIR_N_MAX;
}

static void hw_compute(void) {
    for (unsigned int i = 0; i < g_hw.n_samples; i++) {
        int64_t acc = 0;
        for (unsigned int k = 0; k < FIR_N_TAPS; k++) {
            if (i >= k) {
                acc += (int64_t)g_hw.coef[k] * (int64_t)g_hw.in_buf[i - k];
            }
        }
        int64_t s = (acc + 0x4000LL) >> 15;
        g_hw.out_buf[i] = (s > 32767) ? 32767 : (s < -32768) ? -32768 : (int16_t)s;
    }
    g_hw.cycles = g_hw.n_samples + 4u;
}

void fir_sim_write32(uintptr_t addr, uint32_t val) {
    uint32_t off = (uint32_t)(addr - SIM_BASE) & 0xFFCu;
    int busy = (g_hw.status & FIR_STATUS_BUSY) != 0u;

    if (off == FIR_REG_CTRL) {
        if (val & FIR_CTRL_SOFT_RESET) {
            g_hw.status          = 0u;
            g_hw.cycles          = 0u;
            g_hw.n_samples       = FIR_N_MAX;
            g_hw.busy_polls_left = 0;
        } else if (val & FIR_CTRL_START) {
            if (busy) {
                g_hw.status |= FIR_STATUS_ERROR;
            } else {
                g_hw.status          = FIR_STATUS_BUSY;
                g_hw.cycles          = 0u;
                g_hw.busy_polls_left = 2;
                hw_compute();
            }
        }
        return;
    }

    if (busy) {
        return;
    }

    if (off == FIR_REG_N_SAMPLES) {
        if (val >= 1u && val <= FIR_N_MAX) {
            g_hw.n_samples = val;
        }
    } else if (off >= FIR_REG_COEF(0) && off <= FIR_REG_COEF(FIR_N_TAPS - 1)) {
        unsigned int k = (off - FIR_REG_COEF(0)) >> 2;
        g_hw.coef[k] = (int16_t)(uint16_t)val;
    } else if (off >= FIR_REG_IN(0) && off <= FIR_REG_IN(FIR_N_MAX - 1)) {
        unsigned int i = (off - FIR_REG_IN(0)) >> 2;
        g_hw.in_buf[i] = (int16_t)(uint16_t)val;
    }
}

uint32_t fir_sim_read32(uintptr_t addr) {
    uint32_t off = (uint32_t)(addr - SIM_BASE) & 0xFFCu;

    if (off == FIR_REG_STATUS) {
        if ((g_hw.status & FIR_STATUS_BUSY) != 0u) {
            if (g_hw.busy_polls_left > 0) {
                g_hw.busy_polls_left--;
            } else {
                g_hw.status = (g_hw.status & ~FIR_STATUS_BUSY) | FIR_STATUS_DONE;
            }
        }
        return g_hw.status;
    }
    if (off == FIR_REG_N_SAMPLES) {
        return g_hw.n_samples;
    }
    if (off == FIR_REG_ID) {
        return FIR_ID_VALUE;
    }
    if (off >= FIR_REG_COEF(0) && off <= FIR_REG_COEF(FIR_N_TAPS - 1)) {
        unsigned int k = (off - FIR_REG_COEF(0)) >> 2;
        return (uint32_t)(int32_t)g_hw.coef[k];
    }
    if (off == FIR_REG_CYCLES) {
        return g_hw.cycles;
    }
    if (off >= FIR_REG_OUT(0) && off <= FIR_REG_OUT(FIR_N_MAX - 1)) {
        if ((g_hw.status & FIR_STATUS_BUSY) != 0u) {
            return 0u;
        }
        unsigned int i = (off - FIR_REG_OUT(0)) >> 2;
        return (uint32_t)(int32_t)g_hw.out_buf[i];
    }
    return 0u;
}

int main(void) {
    int errors = 0;
    int16_t hw_out[FIR_N_MAX];
    int16_t sw_out[FIR_N_MAX];

    hw_reset();

    if (fir_init(SIM_BASE) != FIR_OK) {
        printf("FAIL: fir_init returned error\n");
        return 1;
    }
    if (fir_load(SIM_BASE, hw_out, 0) != FIR_ERR_PARAM ||
        fir_load(SIM_BASE, hw_out, 257) != FIR_ERR_PARAM) {
        printf("FAIL: invalid N_SAMPLES not rejected\n");
        return 1;
    }

    printf("%-18s %6s %4s  %-8s %-8s %s\n", "set", "blocks", "n", "DRV==EXP", "DRV==REF", "cycles");

    for (int s = 0; s < FIR_NUM_VECSETS; s++) {
        const fir_vecset_t *vs = &fir_vecsets[s];
        int mis_exp = 0;
        int mis_ref = 0;
        uint32_t last_cyc = 0;

        for (int b = 0; b < vs->blocks; b++) {
            const int16_t *h   = vs->coef + b * FIR_N_TAPS;
            const int16_t *x   = vs->in   + b * vs->n;
            const int16_t *exp = vs->exp  + b * vs->n;

            fir_set_coefs(SIM_BASE, h);
            int rc = fir_run(SIM_BASE, x, hw_out, (unsigned int)vs->n);
            if (rc != FIR_OK) {
                printf("FAIL: fir_run failed on %s block %d (rc=%d)\n", vs->name, b, rc);
                return 1;
            }
            last_cyc = fir_get_cycles(SIM_BASE);
            fir_ref(x, h, sw_out, vs->n);

            for (int i = 0; i < vs->n; i++) {
                if (hw_out[i] != exp[i]) mis_exp++;
                if (hw_out[i] != sw_out[i]) mis_ref++;
            }
        }

        printf("%-18s %6d %4d  %-8s %-8s %u\n",
               vs->name, vs->blocks, vs->n,
               mis_exp ? "FAIL" : "ok",
               mis_ref ? "FAIL" : "ok",
               last_cyc);
        errors += mis_exp + mis_ref;
    }

    if (errors == 0) {
        printf("\nRESULT: ALL DRIVER SIMULATION TESTS PASSED\n");
        return 0;
    }
    printf("\nRESULT: DRIVER TESTS FAILED (%d mismatches)\n", errors);
    return 1;
}
