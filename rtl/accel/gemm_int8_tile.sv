`timescale 1ns/1ps



import soc_pkg::*;

// One 16x8 output tile. 



module gemm_int8_tile #(
  parameter int ROWS  = GEMM_ROWS,
  parameter int COLS  = GEMM_COLS,
  parameter int K_MAX = GEMM_K_MAX
)(
  input  logic                  clk,
  input  logic                  rst_n,

  input  logic                  start_i,
  input  logic                  clear_i,
  input  logic [$clog2(K_MAX+1)-1:0] k_dim_i,

  input  logic                  buf_we_i,
  input  logic                  buf_sel_i,       // 0 = A, 1 = B
  input  logic [15:0]           buf_byte_addr_i,
  input  logic [31:0]           buf_wdata_i,
  input  logic [3:0]            buf_wstrb_i,

  input  logic [$clog2(ROWS*COLS)-1:0] c_rd_addr_i,
  output logic signed [31:0]    c_rd_data_o,

  output logic                  busy_o,
  output logic                  done_o
);

  localparam int A_BYTES = ROWS * K_MAX;
  localparam int B_BYTES = K_MAX * COLS;
  localparam int C_WORDS = ROWS * COLS;

  logic signed [7:0]  a_mem [0:A_BYTES-1];
  logic signed [7:0]  b_mem [0:B_BYTES-1];
  logic signed [31:0] acc   [0:ROWS-1][0:COLS-1];

  gemm_state_e state_q;

  logic [$clog2(K_MAX+1)-1:0] k_q;
  logic [$clog2(C_WORDS+1)-1:0] zero_q;

  integer r;
  integer c;
  integer s;

  wire c_addr_ok = (c_rd_addr_i < C_WORDS);

  always_comb begin
    if (c_addr_ok) begin
      c_rd_data_o = acc[c_rd_addr_i / COLS][c_rd_addr_i % COLS];
    end else begin
      c_rd_data_o = '0;
    end
  end

  // Buffer writes are kept open when the core is idle. Software should not write
  // the tile while it is busy. I still guard it here because I have done that by accident.
  always_ff @(posedge clk) begin
    if (rst_n && buf_we_i && !busy_o) begin
      for (s = 0; s < 4; s = s + 1) begin
        if (buf_wstrb_i[s]) begin
          if (!buf_sel_i) begin
            if ((buf_byte_addr_i + s) < A_BYTES)
              a_mem[buf_byte_addr_i + s] <= buf_wdata_i[8*s +: 8];
          end else begin
            if ((buf_byte_addr_i + s) < B_BYTES)
              b_mem[buf_byte_addr_i + s] <= buf_wdata_i[8*s +: 8];
          end
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state_q <= GEMM_IDLE;
      k_q     <= '0;
      zero_q  <= '0;
      busy_o  <= 1'b0;
      done_o  <= 1'b0;

      for (r = 0; r < ROWS; r = r + 1) begin
        for (c = 0; c < COLS; c = c + 1) begin
          acc[r][c] <= '0;
        end
      end
    end else begin
      case (state_q)
        GEMM_IDLE: begin
          busy_o <= 1'b0;

          if (clear_i) begin
            done_o <= 1'b0;
            zero_q <= '0;
            state_q <= GEMM_ZERO;
          end else if (start_i) begin
            done_o <= 1'b0;
            busy_o <= 1'b1;
            k_q    <= '0;
            zero_q <= '0;
            state_q <= GEMM_ZERO;
          end
        end

        GEMM_ZERO: begin
          busy_o <= 1'b1;
          acc[zero_q / COLS][zero_q % COLS] <= '0;

          if (zero_q == C_WORDS-1) begin
            zero_q <= '0;
            k_q    <= '0;
            state_q <= (k_dim_i == 0) ? GEMM_DONE : GEMM_MAC;
          end else begin
            zero_q <= zero_q + 1'b1;
          end
        end

        GEMM_MAC: begin
          busy_o <= 1'b1;

          for (r = 0; r < ROWS; r = r + 1) begin
            for (c = 0; c < COLS; c = c + 1) begin
              acc[r][c] <= acc[r][c]
                         + ($signed(a_mem[r*K_MAX + k_q]) * $signed(b_mem[k_q*COLS + c]));
            end
          end

          if (k_q == k_dim_i - 1'b1) begin
            state_q <= GEMM_DONE;
          end else begin
            k_q <= k_q + 1'b1;
          end
        end

        GEMM_DONE: begin
          busy_o  <= 1'b0;
          done_o  <= 1'b1;
          state_q <= GEMM_IDLE;
        end

        default: begin
          state_q <= GEMM_IDLE;
        end
      endcase
    end
  end

endmodule
