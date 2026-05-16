`timescale 1ns/1ps

import soc_pkg::*;

// Simple one-cycle MMIO wrapper. AXI-Lite wrapper and tiny CPU top both reuse this.

module gemm_mmio_simple #(
  parameter int ADDR_W = GEMM_ADDR_W
)(
  input  logic              clk,
  input  logic              rst_n,

  input  logic              bus_valid_i,
  input  logic              bus_we_i,
  input  logic [ADDR_W-1:0] bus_addr_i,
  input  logic [31:0]       bus_wdata_i,
  input  logic [3:0]        bus_wstrb_i,
  output logic [31:0]       bus_rdata_o,
  output logic              bus_ready_o,

  output logic              busy_o,
  output logic              done_o
);

  logic start_pulse;
  logic clear_pulse;
  logic [$clog2(GEMM_K_MAX+1)-1:0] k_dim_q;

  logic buf_we;
  logic buf_sel;
  logic [15:0] buf_byte_addr;

  logic [$clog2(GEMM_C_WORDS)-1:0] c_rd_addr;
  logic signed [31:0] c_rd_data;

  assign bus_ready_o = 1'b1;

  gemm_int8_tile u_tile (
    .clk             (clk),
    .rst_n           (rst_n),
    .start_i         (start_pulse),
    .clear_i         (clear_pulse),
    .k_dim_i         (k_dim_q),

    .buf_we_i        (buf_we),
    .buf_sel_i       (buf_sel),
    .buf_byte_addr_i (buf_byte_addr),
    .buf_wdata_i     (bus_wdata_i),
    .buf_wstrb_i     (bus_wstrb_i),

    .c_rd_addr_i     (c_rd_addr),
    .c_rd_data_o     (c_rd_data),

    .busy_o          (busy_o),
    .done_o          (done_o)
  );

  always_comb begin
    buf_we        = 1'b0;
    buf_sel       = 1'b0;
    buf_byte_addr = '0;
    c_rd_addr     = '0;

    if (bus_valid_i && bus_we_i) begin
      if ((bus_addr_i >= GEMM_A_BASE) && (bus_addr_i < GEMM_A_BASE + GEMM_A_BYTES)) begin
        buf_we        = 1'b1;
        buf_sel       = 1'b0;
        buf_byte_addr = bus_addr_i - GEMM_A_BASE;
      end else if ((bus_addr_i >= GEMM_B_BASE) && (bus_addr_i < GEMM_B_BASE + GEMM_B_BYTES)) begin
        buf_we        = 1'b1;
        buf_sel       = 1'b1;
        buf_byte_addr = bus_addr_i - GEMM_B_BASE;
      end
    end

    if ((bus_addr_i >= GEMM_C_BASE) && (bus_addr_i < GEMM_C_BASE + 4*GEMM_C_WORDS)) begin
      c_rd_addr = (bus_addr_i - GEMM_C_BASE) >> 2;
    end
  end

  always_comb begin
    bus_rdata_o = 32'h0000_0000;

    unique case (bus_addr_i)
      GEMM_REG_CONTROL: bus_rdata_o = 32'h0000_0000;
      GEMM_REG_STATUS:  bus_rdata_o = {30'b0, done_o, busy_o};
      GEMM_REG_KDIM:    bus_rdata_o = {{(32-$bits(k_dim_q)){1'b0}}, k_dim_q};
      default: begin
        if ((bus_addr_i >= GEMM_C_BASE) && (bus_addr_i < GEMM_C_BASE + 4*GEMM_C_WORDS)) begin
          bus_rdata_o = c_rd_data;
        end else begin
          bus_rdata_o = 32'hCAFE_0000; // not an error, just easier to see in waves
        end
      end
    endcase
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      k_dim_q     <= 8'd64;
      start_pulse <= 1'b0;
      clear_pulse <= 1'b0;
    end else begin
      start_pulse <= 1'b0;
      clear_pulse <= 1'b0;

      if (bus_valid_i && bus_we_i) begin
        unique case (bus_addr_i)
          GEMM_REG_CONTROL: begin
            if (bus_wdata_i[0]) start_pulse <= 1'b1;
            if (bus_wdata_i[1]) clear_pulse <= 1'b1;
          end

          GEMM_REG_KDIM: begin
            if (bus_wstrb_i != 4'b0000) begin
              if (bus_wdata_i[15:0] <= GEMM_K_MAX)
                k_dim_q <= bus_wdata_i[$bits(k_dim_q)-1:0];
            end
          end

          default: begin
            // Buffer writes are handled combinationally above and sampled by the core.
          end
        endcase
      end
    end
  end

endmodule
