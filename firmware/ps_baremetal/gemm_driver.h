#ifndef GEMM_DRIVER_H
#define GEMM_DRIVER_H

#include <stdint.h>

#define GEMM_BASE_ADDR      0x43C00000u

#define GEMM_REG_CONTROL    0x0000u
#define GEMM_REG_STATUS     0x0004u
#define GEMM_REG_KDIM       0x0008u

#define GEMM_A_BASE         0x1000u
#define GEMM_B_BASE         0x3000u
#define GEMM_C_BASE         0x5000u

#define GEMM_ROWS           16
#define GEMM_COLS           8
#define GEMM_K_MAX          256

void gemm_set_k(uint32_t k);
void gemm_clear(void);
void gemm_start(void);
int  gemm_is_busy(void);
int  gemm_is_done(void);
void gemm_wait_idle(void);
void gemm_wait_done(void);

void gemm_write_a(int row, int k, int8_t value);
void gemm_write_b(int k, int col, int8_t value);
int32_t gemm_read_c(int row, int col);

#endif
