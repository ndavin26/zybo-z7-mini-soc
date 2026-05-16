#include <stdint.h>
#include "gemm_driver.h"

#ifdef XILINX_VITIS
#include "xil_printf.h"
#include "xtime_l.h"
#define PRINTF xil_printf
#else
#include <stdio.h>
#define PRINTF printf
#endif

static int8_t a_val(int r, int k) {
    return (int8_t)(((r + k) % 7) - 3);
}

static int8_t b_val(int k, int c) {
    return (int8_t)(((2*k - c) % 9) - 4);
}

static int32_t golden(int r, int c, int kdim) {
    int32_t acc = 0;
    for (int k = 0; k < kdim; k++) {
        acc += (int32_t)a_val(r, k) * (int32_t)b_val(k, c);
    }
    return acc;
}

int main(void) {
    const int K = 64;
    int errors = 0;

    PRINTF("\r\nZybo GEMM accelerator smoke test\r\n");

    gemm_set_k(K);
    gemm_clear();

    for (int r = 0; r < GEMM_ROWS; r++) {
        for (int k = 0; k < K; k++) {
            gemm_write_a(r, k, a_val(r, k));
        }
    }

    for (int k = 0; k < K; k++) {
        for (int c = 0; c < GEMM_COLS; c++) {
            gemm_write_b(k, c, b_val(k, c));
        }
    }

#ifdef XILINX_VITIS
    XTime t0, t1;
    XTime_GetTime(&t0);
#endif

    gemm_start();
    gemm_wait_done();

#ifdef XILINX_VITIS
    XTime_GetTime(&t1);
    PRINTF("cycles-ish timer delta: %llu\r\n", (unsigned long long)(t1 - t0));
#endif

    for (int r = 0; r < GEMM_ROWS; r++) {
        for (int c = 0; c < GEMM_COLS; c++) {
            int32_t got = gemm_read_c(r, c);
            int32_t exp = golden(r, c, K);
            if (got != exp) {
                errors++;
                if (errors < 8) {
                    PRINTF("bad C[%d][%d] got=%ld exp=%ld\r\n", r, c, (long)got, (long)exp);
                }
            }
        }
    }

    if (errors == 0) {
        PRINTF("PASS\r\n");
    } else {
        PRINTF("FAIL errors=%d\r\n", errors);
    }

    while (1) { }
    return 0;
}
