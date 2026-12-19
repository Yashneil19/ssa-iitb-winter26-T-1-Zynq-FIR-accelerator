#include <stdint.h>

void fir_ref(const int16_t *x, const int16_t *h, int16_t *y, int n) {
    for (int i = 0; i < n; i++) {
        int64_t acc = 0;
        for (int k = 0; k < 16; k++)
            if (i - k >= 0)
                acc += (int64_t)h[k] * (int64_t)x[i - k];
        int64_t s = (acc + 0x4000LL) >> 15;
        y[i] = (s > 32767) ? 32767 : (s < -32768) ? -32768 : (int16_t)s;
    }
}