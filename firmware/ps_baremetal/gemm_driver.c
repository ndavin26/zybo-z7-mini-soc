#include "gemm_driver.h"

#ifdef XILINX_VITIS
#include "xil_io.h"


#define MMIO_WR(addr, value) Xil_Out32((addr), (value))
#define MMIO_RD(addr)        Xil_In32((addr))

#else
// Makes the file readable by normal C tools too. On hardware, define XILINX_VITIS.
#define MMIO_WR(addr, value) (*(volatile uint32_t *)(uintptr_t)(addr) = (uint32_t)(value))
#define MMIO_RD(addr)        (*(volatile uint32_t *)(uintptr_t)(addr))
#endif


#define A_WORDS ((GEMM_ROWS * GEMM_K_MAX) / 4)
#define B_WORDS ((GEMM_K_MAX * GEMM_COLS) / 4)


static uint32_t a_shadow[A_WORDS];
static uint32_t b_shadow[B_WORDS];


static inline uint32_t reg_addr(uint32_t off) {
    return GEMM_BASE_ADDR + off;
}

static void shadow_clear(void) {
    for (int i = 0; i < A_WORDS; i++) a_shadow[i] = 0;
    for (int i = 0; i < B_WORDS; i++) b_shadow[i] = 0;

}

void gemm_set_k(uint32_t k) {
    if (k > GEMM_K_MAX) k = GEMM_K_MAX;  // not fancy, just safe
    if (k == 0) k = 1;
    MMIO_WR(reg_addr(GEMM_REG_KDIM), k);
}

void gemm_clear(void) {
    shadow_clear();

    MMIO_WR(reg_addr(GEMM_REG_CONTROL), 0x2u);

    for (volatile int i = 0; i < 256; i++) { }
    gemm_wait_idle();
}

void gemm_start(void) {
    MMIO_WR(reg_addr(GEMM_REG_CONTROL), 0x1u);
}




int gemm_is_busy(void) {
    return MMIO_RD(reg_addr(GEMM_REG_STATUS)) & 1u;
}

int gemm_is_done(void) {
    return (MMIO_RD(reg_addr(GEMM_REG_STATUS)) >> 1) & 1u;
}




void gemm_wait_idle(void) {
    while (gemm_is_busy()) {
        // same small polling style as the done wait below
    }
}

void gemm_wait_done(void) {
    while (!gemm_is_done()) {
        // Tight polling keeps this smoke-test driver simple.
    }
}

static void write_shadowed_s8(uint32_t base, uint32_t byte_addr, int8_t value,
                              uint32_t *shadow, uint32_t shadow_words) {
    uint32_t word_index = byte_addr >> 2;
    uint32_t shift = (byte_addr & 3u) * 8u;

    if (word_index >= shadow_words) return;

    uint32_t mask = 0xFFu << shift;
    uint32_t next = (shadow[word_index] & ~mask) | (((uint32_t)(uint8_t)value) << shift);

    shadow[word_index] = next;
    MMIO_WR(reg_addr(base + 4u * word_index), next);
}

void gemm_write_a(int row, int k, int8_t value) {
    if (row < 0 || row >= GEMM_ROWS) return;
    if (k < 0 || k >= GEMM_K_MAX) return;

    uint32_t byte_addr = (uint32_t)row * GEMM_K_MAX + (uint32_t)k;
    write_shadowed_s8(GEMM_A_BASE, byte_addr, value, a_shadow, A_WORDS);
}

void gemm_write_b(int k, int col, int8_t value) {
    if (k < 0 || k >= GEMM_K_MAX) return;
    if (col < 0 || col >= GEMM_COLS) return;

    uint32_t byte_addr = (uint32_t)k * GEMM_COLS + (uint32_t)col;
    write_shadowed_s8(GEMM_B_BASE, byte_addr, value, b_shadow, B_WORDS);
}

int32_t gemm_read_c(int row, int col) {
    if (row < 0 || row >= GEMM_ROWS) return 0;
    if (col < 0 || col >= GEMM_COLS) return 0;

    uint32_t off = GEMM_C_BASE + 4u * ((uint32_t)row * GEMM_COLS + (uint32_t)col);
    return (int32_t)MMIO_RD(reg_addr(off));
}
