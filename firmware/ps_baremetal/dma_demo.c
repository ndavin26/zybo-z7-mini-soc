#include <stdint.h>
#include "gemm_driver.h"



#ifdef XILINX_VITIS
#include "xaxidma.h"


#include "xil_cache.h"
#include "xil_printf.h"

#include "xparameters.h"

#define PRINTF xil_printf

#else
#include <stdio.h>
#define PRINTF printf

#endif

#define A_WORDS       ((GEMM_ROWS * GEMM_K_MAX) / 4)
#define B_WORDS       ((GEMM_K_MAX * GEMM_COLS) / 4)
#define PACKET_WORDS  (1 + A_WORDS + B_WORDS)
#define OUT_WORDS     (GEMM_ROWS * GEMM_COLS)
#define TEST_K        64




static uint32_t tx_packet[PACKET_WORDS] __attribute__((aligned(64)));
static int32_t  rx_words[OUT_WORDS]     __attribute__((aligned(64)));

static int8_t a_val(int r, int k) {
    return (int8_t)(((r + k) % 7) - 3);
}

static int8_t b_val(int k, int c) {
    return (int8_t)(((2*k - c) % 9) - 4);
}

static int32_t golden(int r, int c) {
    int32_t acc = 0;
    for (int k = 0; k < TEST_K; k++) {
        acc += (int32_t)a_val(r, k) * (int32_t)b_val(k, c);
    }
    return acc;
}

static uint32_t pack4(int v0, int v1, int v2, int v3) {
    return (((uint32_t)(uint8_t)v0) << 0)
         | (((uint32_t)(uint8_t)v1) << 8)
         | (((uint32_t)(uint8_t)v2) << 16)
         | (((uint32_t)(uint8_t)v3) << 24);
}

static void build_packet(void) {
    unsigned idx = 0;

    tx_packet[idx++] = 0x47580000u | (uint32_t)TEST_K;

    for (int r = 0; r < GEMM_ROWS; r++) {
        for (int k = 0; k < GEMM_K_MAX; k += 4) {
            int v0 = (k + 0 < TEST_K) ? a_val(r, k + 0) : 0;
            int v1 = (k + 1 < TEST_K) ? a_val(r, k + 1) : 0;
            int v2 = (k + 2 < TEST_K) ? a_val(r, k + 2) : 0;
            int v3 = (k + 3 < TEST_K) ? a_val(r, k + 3) : 0;
            tx_packet[idx++] = pack4(v0, v1, v2, v3);
        }
    }

    

    for (int k = 0; k < GEMM_K_MAX; k++) {
        for (int c = 0; c < GEMM_COLS; c += 4) {
            int v0 = (k < TEST_K) ? b_val(k, c + 0) : 0;
            int v1 = (k < TEST_K) ? b_val(k, c + 1) : 0;
            int v2 = (k < TEST_K) ? b_val(k, c + 2) : 0;
            int v3 = (k < TEST_K) ? b_val(k, c + 3) : 0;
            tx_packet[idx++] = pack4(v0, v1, v2, v3);
        }
    }
}

int gemm_dma_demo_main(void) {
    int errors = 0;

    build_packet();
    for (int i = 0; i < OUT_WORDS; i++) rx_words[i] = 0;

#ifndef XILINX_VITIS
    PRINTF("DMA demo needs the Xilinx Vitis BSP to talk to AXI DMA.\n");
    return 0;
#else
    XAxiDma dma;
    XAxiDma_Config *cfg;

#if defined(XPAR_AXIDMA_0_DEVICE_ID)
    cfg = XAxiDma_LookupConfig(XPAR_AXIDMA_0_DEVICE_ID);
#elif defined(XPAR_AXI_DMA_0_DEVICE_ID)
    cfg = XAxiDma_LookupConfig(XPAR_AXI_DMA_0_DEVICE_ID);
#else
    cfg = 0;
#endif

    if (!cfg) {
        PRINTF("AXI DMA config not found\r\n");
        return 1;
    }

    if (XAxiDma_CfgInitialize(&dma, cfg) != XST_SUCCESS) {
        PRINTF("AXI DMA init failed\r\n");
        return 1;
    }

    if (XAxiDma_HasSg(&dma)) {
        PRINTF("This small demo expects simple DMA mode\r\n");
        return 1;
    }

    Xil_DCacheFlushRange((UINTPTR)tx_packet, sizeof(tx_packet));
    Xil_DCacheFlushRange((UINTPTR)rx_words, sizeof(rx_words));

    // Start receive first.  That avoids losing output if the accelerator returns quickly.
    if (XAxiDma_SimpleTransfer(&dma, (UINTPTR)rx_words, sizeof(rx_words), XAXIDMA_DEVICE_TO_DMA) != XST_SUCCESS) {
        PRINTF("S2MM transfer start failed\r\n");
        return 1;
    }

    if (XAxiDma_SimpleTransfer(&dma, (UINTPTR)tx_packet, sizeof(tx_packet), XAXIDMA_DMA_TO_DEVICE) != XST_SUCCESS) {
        PRINTF("MM2S transfer start failed\r\n");
        return 1;
    }

    while (XAxiDma_Busy(&dma, XAXIDMA_DMA_TO_DEVICE)) { }
    while (XAxiDma_Busy(&dma, XAXIDMA_DEVICE_TO_DMA)) { }

    Xil_DCacheInvalidateRange((UINTPTR)rx_words, sizeof(rx_words));

    for (int r = 0; r < GEMM_ROWS; r++) {
        for (int c = 0; c < GEMM_COLS; c++) {
            int idx = r * GEMM_COLS + c;
            int32_t exp = golden(r, c);
            if (rx_words[idx] != exp) {
                errors++;
                if (errors < 8) {
                    PRINTF("bad C[%d][%d] got=%ld exp=%ld\r\n", r, c,
                           (long)rx_words[idx], (long)exp);
                }
            }
        }
    }

    PRINTF(errors ? "DMA GEMM FAIL\r\n" : "DMA GEMM PASS\r\n");
    return errors ? 1 : 0;
#endif
}
