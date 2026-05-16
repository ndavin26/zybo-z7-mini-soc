`timescale 1ns/1ps

import soc_pkg::*;

// Tiny integration top: RV32IM core + RAM + GEMM MMIO block.
// GEMM is mapped at 0x4000_0000




module mini_soc_sim_top #(
  parameter string RAM_HEX = ""
)(
  input  logic clk,
  input  logic rst_n,
  output logic gemm_done_o
);

  logic [31:0] imem_addr, imem_rdata;
  logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
  logic [3:0]  dmem_wstrb;
  logic [63:0] cycles, instret;

  logic [31:0] ram_rdata;
  logic [31:0] gemm_rdata;
  logic        gemm_busy, gemm_done;

  wire is_gemm = (dmem_addr[31:16] == 16'h4000);

  tiny_soc_ram #(
    .WORDS(8192),
    .INIT_HEX(RAM_HEX)
  ) u_ram (
    .clk          (clk),
    .imem_addr_i  (imem_addr),
    .imem_rdata_o (imem_rdata),
    .dmem_addr_i  (dmem_addr),
    .dmem_wdata_i (dmem_wdata),
    .dmem_wstrb_i (is_gemm ? 4'b0000 : dmem_wstrb),
    .dmem_rdata_o (ram_rdata)
  );

  gemm_mmio_simple u_gemm (
    .clk          (clk),
    .rst_n        (rst_n),
    .bus_valid_i  (is_gemm),
    .bus_we_i     (is_gemm && (dmem_wstrb != 4'b0000)),
    .bus_addr_i   (dmem_addr[15:0]),
    .bus_wdata_i  (dmem_wdata),
    .bus_wstrb_i  (dmem_wstrb),
    .bus_rdata_o  (gemm_rdata),
    .bus_ready_o  (),
    .busy_o       (gemm_busy),
    .done_o       (gemm_done)
  );

  assign dmem_rdata = is_gemm ? gemm_rdata : ram_rdata;
  assign gemm_done_o = gemm_done;

  rv32im_5stage_lite u_cpu (
    .clk              (clk),
    .rst_n            (rst_n),
    .imem_addr_o      (imem_addr),
    .imem_rdata_i     (imem_rdata),
    .dmem_addr_o      (dmem_addr),
    .dmem_wdata_o     (dmem_wdata),
    .dmem_wstrb_o     (dmem_wstrb),
    .dmem_rdata_i     (dmem_rdata),
    .cycle_count_o    (cycles),
    .instret_count_o  (instret)
  );

endmodule
