#include <stdint.h>

#define GEMM_BASE       0x40000000u
#define REG32(off)      (*(volatile uint32_t *)(GEMM_BASE + (off)))

#define CONTROL         0x0000u
#define STATUS          0x0004u
#define KDIM            0x0008u
#define A_BASE          0x1000u
#define B_BASE          0x3000u
#define C_BASE          0x5000u

static void wr8(uint32_t off, int8_t v) {
    uint32_t word = off & ~3u;
    uint32_t sh = (off & 3u) * 8u;
    uint32_t old = REG32(word);
    REG32(word) = (old & ~(0xFFu << sh)) | ((uint32_t)(uint8_t)v << sh);
}

int main(void) {
    const int K = 8;

    REG32(KDIM) = K;
    REG32(CONTROL) = 2;

    for (int r = 0; r < 16; r++) {
        for (int k = 0; k < K; k++) {
            wr8(A_BASE + r*256 + k, (int8_t)(r + k - 8));
        }
    }

    for (int k = 0; k < K; k++) {
        for (int c = 0; c < 8; c++) {
            wr8(B_BASE + k*8 + c, (int8_t)(k - c));
        }
    }

    REG32(CONTROL) = 1;
    while (((REG32(STATUS) >> 1) & 1u) == 0) { }

    // Leave a visible value in RAM/registers when debugging.
    volatile int32_t first = (int32_t)REG32(C_BASE);
    (void)first;

    while (1) { }
    return 0;
}
