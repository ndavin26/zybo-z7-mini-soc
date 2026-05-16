`timescale 1ns/1ps

// PL wrapper with both control styles exposed:
// - AXI-Lite for register/MMIO access


// - AXI-Stream for AXI DMA packet movement





module zybo_z7_20_top (
  input  logic        axi_aclk,
  input  logic        axi_aresetn,



  input  logic [15:0] s_axi_awaddr,
  input  logic        s_axi_awvalid,
  output logic        s_axi_awready,


  input  logic [31:0] s_axi_wdata,
  input  logic [3:0]  s_axi_wstrb,
  input  logic        s_axi_wvalid,
  output logic        s_axi_wready,


  output logic [1:0]  s_axi_bresp,

  output logic        s_axi_bvalid,
  input  logic        s_axi_bready,


  input  logic [15:0] s_axi_araddr,
  input  logic        s_axi_arvalid,
  output logic        s_axi_arready,

  output logic [31:0] s_axi_rdata,
  output logic [1:0]  s_axi_rresp,
  output logic        s_axi_rvalid,
  input  logic        s_axi_rready,


  input  logic [31:0] s_axis_tdata,
  input  logic        s_axis_tvalid,
  output logic        s_axis_tready,
  input  logic        s_axis_tlast,

  output logic [31:0] m_axis_tdata,
  output logic        m_axis_tvalid,
  input  logic        m_axis_tready,
  output logic        m_axis_tlast,

  output logic [3:0]  led
);

  logic mmio_busy, mmio_done;
  logic dma_busy,  dma_done;

  gemm_axil_slave u_gemm_axil (
    .s_axi_aclk    (axi_aclk),
    .s_axi_aresetn (axi_aresetn),

    .s_axi_awaddr  (s_axi_awaddr),
    .s_axi_awvalid (s_axi_awvalid),
    .s_axi_awready (s_axi_awready),

    .s_axi_wdata   (s_axi_wdata),
    .s_axi_wstrb   (s_axi_wstrb),
    .s_axi_wvalid  (s_axi_wvalid),
    .s_axi_wready  (s_axi_wready),

    .s_axi_bresp   (s_axi_bresp),
    .s_axi_bvalid  (s_axi_bvalid),
    .s_axi_bready  (s_axi_bready),

    .s_axi_araddr  (s_axi_araddr),
    .s_axi_arvalid (s_axi_arvalid),
    .s_axi_arready (s_axi_arready),

    .s_axi_rdata   (s_axi_rdata),
    .s_axi_rresp   (s_axi_rresp),
    .s_axi_rvalid  (s_axi_rvalid),
    .s_axi_rready  (s_axi_rready),

    .gemm_busy_o   (mmio_busy),
    .gemm_done_o   (mmio_done)
  );

  gemm_axis_dma_shell u_gemm_axis (
    .aclk          (axi_aclk),
    .aresetn       (axi_aresetn),

    .s_axis_tdata  (s_axis_tdata),
    .s_axis_tvalid (s_axis_tvalid),
    .s_axis_tready (s_axis_tready),
    .s_axis_tlast  (s_axis_tlast),

    .m_axis_tdata  (m_axis_tdata),
    .m_axis_tvalid (m_axis_tvalid),
    .m_axis_tready (m_axis_tready),
    .m_axis_tlast  (m_axis_tlast),

    .busy_o        (dma_busy),
    .done_o        (dma_done)
  );

  assign led[0] = mmio_busy;
  assign led[1] = mmio_done;
  assign led[2] = dma_busy;
  assign led[3] = dma_done;

endmodule
