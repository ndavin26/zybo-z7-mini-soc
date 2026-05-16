`timescale 1ns/1ps

// dual-port RAM: one instruction read port and one data port.


module tiny_soc_ram #(
  parameter int WORDS = 4096,
  parameter string INIT_HEX = ""
)(
  input  logic        clk,

  input  logic [31:0] imem_addr_i,
  output logic [31:0] imem_rdata_o,

  input  logic [31:0] dmem_addr_i,
  input  logic [31:0] dmem_wdata_i,
  input  logic [3:0]  dmem_wstrb_i,
  output logic [31:0] dmem_rdata_o
);

  logic [31:0] mem [0:WORDS-1];

  initial begin
    if (INIT_HEX != "") begin
      $readmemh(INIT_HEX, mem);
    end
  end

  wire [$clog2(WORDS)-1:0] imem_word = imem_addr_i[2 +: $clog2(WORDS)];
  wire [$clog2(WORDS)-1:0] dmem_word = dmem_addr_i[2 +: $clog2(WORDS)];

  assign imem_rdata_o = mem[imem_word];
  assign dmem_rdata_o = mem[dmem_word];

  always_ff @(posedge clk) begin
    if (dmem_wstrb_i[0]) mem[dmem_word][7:0]   <= dmem_wdata_i[7:0];
    if (dmem_wstrb_i[1]) mem[dmem_word][15:8]  <= dmem_wdata_i[15:8];
    if (dmem_wstrb_i[2]) mem[dmem_word][23:16] <= dmem_wdata_i[23:16];
    if (dmem_wstrb_i[3]) mem[dmem_word][31:24] <= dmem_wdata_i[31:24];
  end

endmodule
