`timescale 1ns/1ps

import soc_pkg::*;

// tiny AXI-Lite slave, accept one transaction at a time

module gemm_axil_slave #(
  parameter int AXI_ADDR_W = 16,
  parameter int AXI_DATA_W = 32
)(
  input  logic                    s_axi_aclk,
  input  logic                    s_axi_aresetn,

  input  logic [AXI_ADDR_W-1:0]   s_axi_awaddr,
  input  logic                    s_axi_awvalid,
  output logic                    s_axi_awready,

  input  logic [AXI_DATA_W-1:0]   s_axi_wdata,
  input  logic [(AXI_DATA_W/8)-1:0] s_axi_wstrb,
  input  logic                    s_axi_wvalid,
  output logic                    s_axi_wready,

  output logic [1:0]              s_axi_bresp,
  output logic                    s_axi_bvalid,
  input  logic                    s_axi_bready,

  input  logic [AXI_ADDR_W-1:0]   s_axi_araddr,
  input  logic                    s_axi_arvalid,
  output logic                    s_axi_arready,

  output logic [AXI_DATA_W-1:0]   s_axi_rdata,
  output logic [1:0]              s_axi_rresp,
  output logic                    s_axi_rvalid,
  input  logic                    s_axi_rready,

  output logic                    gemm_busy_o,
  output logic                    gemm_done_o
);

  logic        mmio_valid;
  logic        mmio_we;
  logic [15:0] mmio_addr;
  logic [31:0] mmio_wdata;
  logic [3:0]  mmio_wstrb;
  logic [31:0] mmio_rdata;
  logic        mmio_ready;

  gemm_mmio_simple u_mmio (
    .clk          (s_axi_aclk),
    .rst_n        (s_axi_aresetn),
    .bus_valid_i  (mmio_valid),
    .bus_we_i     (mmio_we),
    .bus_addr_i   (mmio_addr),
    .bus_wdata_i  (mmio_wdata),
    .bus_wstrb_i  (mmio_wstrb),
    .bus_rdata_o  (mmio_rdata),
    .bus_ready_o  (mmio_ready),
    .busy_o       (gemm_busy_o),
    .done_o       (gemm_done_o)
  );

  always_comb begin
    mmio_valid = 1'b0;
    mmio_we    = 1'b0;
    mmio_addr  = '0;
    mmio_wdata = '0;
    mmio_wstrb = '0;

    if (s_axi_awvalid && s_axi_wvalid && !s_axi_bvalid) begin
      mmio_valid = 1'b1;
      mmio_we    = 1'b1;
      mmio_addr  = s_axi_awaddr[15:0];
      mmio_wdata = s_axi_wdata;
      mmio_wstrb = s_axi_wstrb;
    end else if (s_axi_arvalid && !s_axi_rvalid) begin
      mmio_valid = 1'b1;
      mmio_we    = 1'b0;
      mmio_addr  = s_axi_araddr[15:0];
    end
  end

  always_ff @(posedge s_axi_aclk) begin
    if (!s_axi_aresetn) begin
      s_axi_awready <= 1'b0;
      s_axi_wready  <= 1'b0;
      s_axi_bvalid  <= 1'b0;
      s_axi_bresp   <= 2'b00;

      s_axi_arready <= 1'b0;
      s_axi_rvalid  <= 1'b0;
      s_axi_rdata   <= '0;
      s_axi_rresp   <= 2'b00;
    end else begin
      s_axi_awready <= 1'b0;
      s_axi_wready  <= 1'b0;
      s_axi_arready <= 1'b0;

      // write channel
      if (s_axi_awvalid && s_axi_wvalid && !s_axi_bvalid) begin
        s_axi_awready <= 1'b1;
        s_axi_wready  <= 1'b1;
        s_axi_bvalid  <= 1'b1;
        s_axi_bresp   <= 2'b00; // OKAY
      end else if (s_axi_bvalid && s_axi_bready) begin
        s_axi_bvalid <= 1'b0;
      end

      // read channel
      if (s_axi_arvalid && !s_axi_rvalid) begin
        s_axi_arready <= 1'b1;
        s_axi_rvalid  <= 1'b1;
        s_axi_rdata   <= mmio_rdata;
        s_axi_rresp   <= 2'b00;
      end else if (s_axi_rvalid && s_axi_rready) begin
        s_axi_rvalid <= 1'b0;
      end
    end
  end

endmodule
