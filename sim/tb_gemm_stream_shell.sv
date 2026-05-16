`timescale 1ns/1ps

import soc_pkg::*;

module tb_gemm_stream_shell;
  localparam int K_TEST = 16;
  localparam int A_WORDS = GEMM_A_BYTES / 4;
  localparam int B_WORDS = GEMM_B_BYTES / 4;

  logic clk = 1'b0;
  logic rst_n = 1'b0;

  always #5 clk = ~clk;

  logic [31:0] s_data;
  logic        s_valid;
  logic        s_ready;
  logic        s_last;

  logic [31:0] m_data;
  logic        m_valid;
  logic        m_ready;
  logic        m_last;

  logic busy, done;

  gemm_axis_dma_shell dut (
    .aclk          (clk),
    .aresetn       (rst_n),

    .s_axis_tdata  (s_data),
    .s_axis_tvalid (s_valid),
    .s_axis_tready (s_ready),
    .s_axis_tlast  (s_last),

    .m_axis_tdata  (m_data),
    .m_axis_tvalid (m_valid),
    .m_axis_tready (m_ready),
    .m_axis_tlast  (m_last),

    .busy_o        (busy),
    .done_o        (done)
  );

  int A [0:GEMM_ROWS-1][0:K_TEST-1];
  int B [0:K_TEST-1][0:GEMM_COLS-1];
  int C [0:GEMM_ROWS-1][0:GEMM_COLS-1];

  function automatic logic [31:0] pack4(input int v0, input int v1, input int v2, input int v3);
    begin
      pack4 = ((v0 & 8'hff) << 0)
            | ((v1 & 8'hff) << 8)
            | ((v2 & 8'hff) << 16)
            | ((v3 & 8'hff) << 24);
    end
  endfunction

  function automatic int a_at(input int r, input int k);
    begin
      if (k < K_TEST) a_at = A[r][k];
      else            a_at = 0;
    end
  endfunction

  function automatic int b_at(input int k, input int c);
    begin
      if (k < K_TEST) b_at = B[k][c];
      else            b_at = 0;
    end
  endfunction

  task automatic send_word(input logic [31:0] w, input logic last);
    begin
      @(posedge clk);
      s_data  <= w;
      s_last  <= last;
      s_valid <= 1'b1;
      while (!s_ready) @(posedge clk);
      @(posedge clk);
      s_valid <= 1'b0;
      s_last  <= 1'b0;
      s_data  <= '0;
    end
  endtask

  initial begin
    s_data  = '0;
    s_valid = 1'b0;
    s_last  = 1'b0;
    m_ready = 1'b1;

    repeat (6) @(posedge clk);
    rst_n = 1'b1;
    repeat (3) @(posedge clk);

    for (int r = 0; r < GEMM_ROWS; r++) begin
      for (int k = 0; k < K_TEST; k++) begin
        A[r][k] = ((r + k) % 7) - 3;
      end
    end

    for (int k = 0; k < K_TEST; k++) begin
      for (int c = 0; c < GEMM_COLS; c++) begin
        B[k][c] = ((2*k - c) % 9) - 4;
      end
    end

    for (int r = 0; r < GEMM_ROWS; r++) begin
      for (int c = 0; c < GEMM_COLS; c++) begin
        C[r][c] = 0;
        for (int k = 0; k < K_TEST; k++) begin
          C[r][c] += A[r][k] * B[k][c];
        end
      end
    end

    send_word(32'h4758_0000 | K_TEST, 1'b0);

    for (int r = 0; r < GEMM_ROWS; r++) begin
      for (int k = 0; k < GEMM_K_MAX; k += 4) begin
        send_word(pack4(a_at(r,k), a_at(r,k+1), a_at(r,k+2), a_at(r,k+3)), 1'b0);
      end
    end

    for (int k = 0; k < GEMM_K_MAX; k++) begin
      for (int c = 0; c < GEMM_COLS; c += 4) begin
        logic is_last;
        is_last = (k == GEMM_K_MAX-1) && (c == GEMM_COLS-4);
        send_word(pack4(b_at(k,c), b_at(k,c+1), b_at(k,c+2), b_at(k,c+3)), is_last);
      end
    end

    for (int idx = 0; idx < GEMM_C_WORDS; idx++) begin
      int rr;
      int cc;
      rr = idx / GEMM_COLS;
      cc = idx % GEMM_COLS;

      while (!m_valid) @(posedge clk);
      if ($signed(m_data) !== C[rr][cc]) begin
        $display("MISMATCH stream C[%0d][%0d]: got=%0d expected=%0d", rr, cc, $signed(m_data), C[rr][cc]);
        $fatal;
      end
      if ((idx == GEMM_C_WORDS-1) && !m_last) begin
        $display("MISSING TLAST on final output word");
        $fatal;
      end
      @(posedge clk);
    end

    $display("PASS: stream shell matched software golden model.");
    $finish;
  end

endmodule
