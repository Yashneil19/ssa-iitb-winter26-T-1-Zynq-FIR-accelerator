#include <stdint.h>

void fir_ref(const int16_t *x, const int16_t *h, int16_t *y, int n) {
    for (int i = 0; i < n; i++) {
        uint32_t acc = 0;                      // unsigned avoids signed-overflow
        for (int k = 0; k < 16; k++)
            if (i - k >= 0)
                acc += (uint32_t)((int32_t)h[k] * x[i - k]);
        int32_t s = (int32_t)(acc + 0x4000u) >> 15;
        y[i] = (s > 32767) ? 32767 : (s < -32768) ? -32768 : (int16_t)s;
    }
}