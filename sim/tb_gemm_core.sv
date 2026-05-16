`timescale 1ns/1ps

import soc_pkg::*;

module tb_gemm_core;
  logic clk = 1'b0;
  logic rst_n = 1'b0;

  always #5 clk = ~clk;

  logic        valid;
  logic        we;
  logic [15:0] addr;
  logic [31:0] wdata;
  logic [3:0]  wstrb;
  logic [31:0] rdata;
  logic        ready;
  logic        busy, done;

  gemm_mmio_simple dut (
    .clk          (clk),
    .rst_n        (rst_n),
    .bus_valid_i  (valid),
    .bus_we_i     (we),
    .bus_addr_i   (addr),
    .bus_wdata_i  (wdata),
    .bus_wstrb_i  (wstrb),
    .bus_rdata_o  (rdata),
    .bus_ready_o  (ready),
    .busy_o       (busy),
    .done_o       (done)
  );

  task automatic mmio_write(input [15:0] a, input [31:0] d, input [3:0] s);
    begin
      @(posedge clk);
      valid <= 1'b1;
      we    <= 1'b1;
      addr  <= a;
      wdata <= d;
      wstrb <= s;
      @(posedge clk);
      valid <= 1'b0;
      we    <= 1'b0;
      addr  <= '0;
      wdata <= '0;
      wstrb <= '0;
    end
  endtask

  task automatic mmio_read(input [15:0] a, output [31:0] d);
    begin
      @(posedge clk);
      valid <= 1'b1;
      we    <= 1'b0;
      addr  <= a;
      wstrb <= '0;
      @(posedge clk);
      d = rdata;
      valid <= 1'b0;
      addr  <= '0;
    end
  endtask

  int A [0:GEMM_ROWS-1][0:15];
  int B [0:15][0:GEMM_COLS-1];
  int C [0:GEMM_ROWS-1][0:GEMM_COLS-1];

  initial begin
    valid = 0;
    we = 0;
    addr = 0;
    wdata = 0;
    wstrb = 0;

    repeat (5) @(posedge clk);
    rst_n = 1'b1;
    repeat (2) @(posedge clk);

    // small deterministic pattern. It is boring, but it catches addressing bugs.
    for (int r = 0; r < GEMM_ROWS; r++) begin
      for (int k = 0; k < 16; k++) begin
        A[r][k] = ((r + k) % 7) - 3;
      end
    end

    for (int k = 0; k < 16; k++) begin
      for (int c = 0; c < GEMM_COLS; c++) begin
        B[k][c] = ((2*k - c) % 9) - 4;
      end
    end

    for (int r = 0; r < GEMM_ROWS; r++) begin
      for (int c = 0; c < GEMM_COLS; c++) begin
        C[r][c] = 0;
        for (int k = 0; k < 16; k++) C[r][c] += A[r][k] * B[k][c];
      end
    end

    mmio_write(GEMM_REG_KDIM, 32'd16, 4'hF);

    for (int r = 0; r < GEMM_ROWS; r++) begin
      for (int k = 0; k < 16; k += 4) begin
        logic [31:0] pack;
        pack = {A[r][k+3][7:0], A[r][k+2][7:0], A[r][k+1][7:0], A[r][k][7:0]};
        mmio_write(GEMM_A_BASE + r*GEMM_K_MAX + k, pack, 4'hF);
      end
    end

    for (int k = 0; k < 16; k++) begin
      for (int c = 0; c < GEMM_COLS; c += 4) begin
        logic [31:0] pack;
        pack = {B[k][c+3][7:0], B[k][c+2][7:0], B[k][c+1][7:0], B[k][c][7:0]};
        mmio_write(GEMM_B_BASE + k*GEMM_COLS + c, pack, 4'hF);
      end
    end

    mmio_write(GEMM_REG_CONTROL, 32'h1, 4'hF);

    while (!done) @(posedge clk);
    repeat (2) @(posedge clk);

    for (int r = 0; r < GEMM_ROWS; r++) begin
      for (int c = 0; c < GEMM_COLS; c++) begin
        logic [31:0] got;
        mmio_read(GEMM_C_BASE + 4*(r*GEMM_COLS + c), got);
        if ($signed(got) !== C[r][c]) begin
          $display("MISMATCH C[%0d][%0d]: got=%0d expected=%0d", r, c, $signed(got), C[r][c]);
          $fatal;
        end
      end
    end

    $display("PASS: GEMM tile matched software golden model.");
    $finish;
  end

endmodule
