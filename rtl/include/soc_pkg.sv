package soc_pkg;
  parameter int GEMM_ROWS      = 16;
  parameter int GEMM_COLS      = 8;
  parameter int GEMM_K_MAX     = 256;

  parameter int GEMM_A_BYTES   = GEMM_ROWS * GEMM_K_MAX;
  parameter int GEMM_B_BYTES   = GEMM_K_MAX * GEMM_COLS;
  parameter int GEMM_C_WORDS   = GEMM_ROWS * GEMM_COLS;

  parameter int GEMM_ADDR_W    = 16;

  localparam logic [15:0] GEMM_REG_CONTROL = 16'h0000;
  localparam logic [15:0] GEMM_REG_STATUS  = 16'h0004;
  localparam logic [15:0] GEMM_REG_KDIM    = 16'h0008;

  localparam logic [15:0] GEMM_A_BASE      = 16'h1000;
  localparam logic [15:0] GEMM_B_BASE      = 16'h3000;
  localparam logic [15:0] GEMM_C_BASE      = 16'h5000;

  typedef enum logic [1:0] {
    GEMM_IDLE,
    GEMM_ZERO,
    GEMM_MAC,
    GEMM_DONE
  } gemm_state_e;

endpackage
