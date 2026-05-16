`timescale 1ns/1ps

// 5-stage RV32IM core


module rv32im_5stage_lite (
  input  logic        clk,
  input  logic        rst_n,

  output logic [31:0] imem_addr_o,
  input  logic [31:0] imem_rdata_i,

  output logic [31:0] dmem_addr_o,
  output logic [31:0] dmem_wdata_o,
  output logic [3:0]  dmem_wstrb_o,
  input  logic [31:0] dmem_rdata_i,

  

  output logic [63:0] cycle_count_o,
  output logic [63:0] instret_count_o
);

  localparam logic [6:0] OP_LUI    = 7'b0110111;
  localparam logic [6:0] OP_AUIPC  = 7'b0010111;
  localparam logic [6:0] OP_JAL    = 7'b1101111;
  localparam logic [6:0] OP_JALR   = 7'b1100111;
  localparam logic [6:0] OP_BRANCH = 7'b1100011;
  localparam logic [6:0] OP_LOAD   = 7'b0000011;
  localparam logic [6:0] OP_STORE  = 7'b0100011;
  localparam logic [6:0] OP_OPIMM  = 7'b0010011;
  localparam logic [6:0] OP_OP     = 7'b0110011;

  logic [31:0] regs [0:31];
  logic [31:0] pc_q;

  // IF/ID
  logic [31:0] if_id_pc_q, if_id_inst_q;
  logic        if_id_valid_q;

  // ID/EX
  logic [31:0] id_ex_pc_q, id_ex_rs1_q, id_ex_rs2_q, id_ex_imm_q;
  logic [4:0]  id_ex_rs1_idx_q, id_ex_rs2_idx_q, id_ex_rd_q;
  logic [6:0]  id_ex_opcode_q;
  logic [2:0]  id_ex_funct3_q;
  logic [6:0]  id_ex_funct7_q;
  logic        id_ex_valid_q;

  // EX/MEM
  logic [31:0] ex_mem_pc4_q, ex_mem_alu_q, ex_mem_rs2_q;
  logic [4:0]  ex_mem_rd_q;
  logic [2:0]  ex_mem_funct3_q;
  logic        ex_mem_reg_write_q, ex_mem_mem_read_q, ex_mem_mem_write_q;
  logic        ex_mem_valid_q;

  // MEM/WB
  logic [31:0] mem_wb_result_q;
  logic [4:0]  mem_wb_rd_q;
  logic        mem_wb_reg_write_q, mem_wb_valid_q;

  logic [31:0] wb_data;
  assign wb_data = mem_wb_result_q;

  function automatic [31:0] imm_i(input logic [31:0] inst);
    imm_i = {{20{inst[31]}}, inst[31:20]};
  endfunction

  function automatic [31:0] imm_s(input logic [31:0] inst);
    imm_s = {{20{inst[31]}}, inst[31:25], inst[11:7]};
  endfunction

  function automatic [31:0] imm_b(input logic [31:0] inst);
    imm_b = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
  endfunction

  function automatic [31:0] imm_u(input logic [31:0] inst);
    imm_u = {inst[31:12], 12'b0};
  endfunction

  function automatic [31:0] imm_j(input logic [31:0] inst);
    imm_j = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
  endfunction

  function automatic [31:0] load_extend(input logic [31:0] word, input logic [1:0] addr, input logic [2:0] funct3);
    logic [7:0] b;
    logic [15:0] h;
    begin
      b = word >> (8*addr);
      h = word >> (16*addr[1]);
      unique case (funct3)
        3'b000: load_extend = {{24{b[7]}}, b};
        3'b001: load_extend = {{16{h[15]}}, h};
        3'b010: load_extend = word;
        3'b100: load_extend = {24'b0, b};
        3'b101: load_extend = {16'b0, h};
        default: load_extend = word;
      endcase
    end
  endfunction

  function automatic [3:0] store_strobe(input logic [1:0] addr, input logic [2:0] funct3);
    unique case (funct3)
      3'b000: store_strobe = 4'b0001 << addr;
      3'b001: store_strobe = addr[1] ? 4'b1100 : 4'b0011;
      3'b010: store_strobe = 4'b1111;
      default: store_strobe = 4'b0000;
    endcase
  endfunction

  function automatic [31:0] store_shift(input logic [31:0] data, input logic [1:0] addr, input logic [2:0] funct3);
    unique case (funct3)
      3'b000: store_shift = {4{data[7:0]}} << (8*addr);
      3'b001: store_shift = {2{data[15:0]}} << (16*addr[1]);
      default: store_shift = data;
    endcase
  endfunction

  function automatic [31:0] alu_calc(
    input logic [31:0] a,
    input logic [31:0] b,
    input logic [2:0]  funct3,
    input logic [6:0]  funct7,
    input logic        is_imm
  );
    logic signed [31:0] as;
    logic signed [31:0] bs;
    logic signed [63:0] prod_s;
    logic [63:0]        prod_u;
    begin
      as = a;
      bs = b;
      prod_s = as * bs;
      prod_u = a * b;

      if (!is_imm && funct7 == 7'b0000001) begin
        unique case (funct3)
          3'b000: alu_calc = prod_s[31:0];                           // MUL
          3'b001: alu_calc = prod_s[63:32];                          // MULH
          3'b011: alu_calc = prod_u[63:32];                          // MULHU
          3'b100: alu_calc = (b == 0) ? 32'hFFFF_FFFF : as / bs;      // DIV
          3'b101: alu_calc = (b == 0) ? 32'hFFFF_FFFF : a / b;        // DIVU
          3'b110: alu_calc = (b == 0) ? a : as % bs;                 // REM
          3'b111: alu_calc = (b == 0) ? a : a % b;                   // REMU
          default: alu_calc = 32'h0;
        endcase
      end else begin
        unique case (funct3)
          3'b000: alu_calc = (!is_imm && funct7[5]) ? (a - b) : (a + b);
          3'b001: alu_calc = a << b[4:0];
          3'b010: alu_calc = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;
          3'b011: alu_calc = (a < b) ? 32'd1 : 32'd0;
          3'b100: alu_calc = a ^ b;
          3'b101: alu_calc = funct7[5] ? ($signed(a) >>> b[4:0]) : (a >> b[4:0]);
          3'b110: alu_calc = a | b;
          3'b111: alu_calc = a & b;
          default: alu_calc = 32'h0;
        endcase
      end
    end
  endfunction

  wire [6:0] id_opcode = if_id_inst_q[6:0];
  wire [4:0] id_rs1    = if_id_inst_q[19:15];
  wire [4:0] id_rs2    = if_id_inst_q[24:20];
  wire [4:0] id_rd     = if_id_inst_q[11:7];
  wire [2:0] id_funct3 = if_id_inst_q[14:12];
  wire [6:0] id_funct7 = if_id_inst_q[31:25];

  logic [31:0] id_imm;
  always_comb begin
    unique case (id_opcode)
      OP_LUI, OP_AUIPC: id_imm = imm_u(if_id_inst_q);
      OP_JAL:           id_imm = imm_j(if_id_inst_q);
      OP_BRANCH:        id_imm = imm_b(if_id_inst_q);
      OP_STORE:         id_imm = imm_s(if_id_inst_q);
      default:          id_imm = imm_i(if_id_inst_q);
    endcase
  end

  wire load_use_hazard = id_ex_valid_q &&
                         (id_ex_opcode_q == OP_LOAD) &&
                         (id_ex_rd_q != 0) &&
                         ((id_ex_rd_q == id_rs1) || (id_ex_rd_q == id_rs2));

  logic [31:0] ex_rs1, ex_rs2;
  always_comb begin
    ex_rs1 = id_ex_rs1_q;
    ex_rs2 = id_ex_rs2_q;

    if (ex_mem_reg_write_q && (ex_mem_rd_q != 0) && (ex_mem_rd_q == id_ex_rs1_idx_q) && !ex_mem_mem_read_q)
      ex_rs1 = ex_mem_alu_q;
    else if (mem_wb_reg_write_q && (mem_wb_rd_q != 0) && (mem_wb_rd_q == id_ex_rs1_idx_q))
      ex_rs1 = wb_data;

    if (ex_mem_reg_write_q && (ex_mem_rd_q != 0) && (ex_mem_rd_q == id_ex_rs2_idx_q) && !ex_mem_mem_read_q)
      ex_rs2 = ex_mem_alu_q;
    else if (mem_wb_reg_write_q && (mem_wb_rd_q != 0) && (mem_wb_rd_q == id_ex_rs2_idx_q))
      ex_rs2 = wb_data;
  end

  logic [31:0] ex_alu;
  logic        ex_branch_taken;
  logic [31:0] ex_branch_target;
  logic        ex_reg_write, ex_mem_read, ex_mem_write;
  logic [31:0] ex_result_before_mem;
  logic [31:0] ex_op_b;

  always_comb begin
    ex_alu = 32'h0;
    ex_branch_taken = 1'b0;
    ex_branch_target = pc_q + 32'd4;
    ex_reg_write = 1'b0;
    ex_mem_read = 1'b0;
    ex_mem_write = 1'b0;
    ex_result_before_mem = 32'h0;
    ex_op_b = ex_rs2;

    unique case (id_ex_opcode_q)
      OP_LUI: begin
        ex_reg_write = 1'b1;
        ex_result_before_mem = id_ex_imm_q;
      end

      OP_AUIPC: begin
        ex_reg_write = 1'b1;
        ex_result_before_mem = id_ex_pc_q + id_ex_imm_q;
      end

      OP_JAL: begin
        ex_reg_write = 1'b1;
        ex_branch_taken = 1'b1;
        ex_branch_target = id_ex_pc_q + id_ex_imm_q;
        ex_result_before_mem = id_ex_pc_q + 32'd4;
      end

      OP_JALR: begin
        ex_reg_write = 1'b1;
        ex_branch_taken = 1'b1;
        ex_branch_target = (ex_rs1 + id_ex_imm_q) & ~32'd1;
        ex_result_before_mem = id_ex_pc_q + 32'd4;
      end

      OP_BRANCH: begin
        unique case (id_ex_funct3_q)
          3'b000: ex_branch_taken = (ex_rs1 == ex_rs2);
          3'b001: ex_branch_taken = (ex_rs1 != ex_rs2);
          3'b100: ex_branch_taken = ($signed(ex_rs1) < $signed(ex_rs2));
          3'b101: ex_branch_taken = ($signed(ex_rs1) >= $signed(ex_rs2));
          3'b110: ex_branch_taken = (ex_rs1 < ex_rs2);
          3'b111: ex_branch_taken = (ex_rs1 >= ex_rs2);
          default: ex_branch_taken = 1'b0;
        endcase
        ex_branch_target = id_ex_pc_q + id_ex_imm_q;
      end

      OP_LOAD: begin
        ex_reg_write = 1'b1;
        ex_mem_read = 1'b1;
        ex_result_before_mem = ex_rs1 + id_ex_imm_q;
      end

      OP_STORE: begin
        ex_mem_write = 1'b1;
        ex_result_before_mem = ex_rs1 + id_ex_imm_q;
      end

      OP_OPIMM: begin
        ex_reg_write = 1'b1;
        ex_op_b = id_ex_imm_q;
        ex_result_before_mem = alu_calc(ex_rs1, ex_op_b, id_ex_funct3_q, id_ex_funct7_q, 1'b1);
      end

      OP_OP: begin
        ex_reg_write = 1'b1;
        ex_result_before_mem = alu_calc(ex_rs1, ex_rs2, id_ex_funct3_q, id_ex_funct7_q, 1'b0);
      end

      default: begin
        // NOP / unsupported instruction. It will just quietly do nothing.
      end
    endcase

    ex_alu = ex_result_before_mem;
  end

  assign imem_addr_o = pc_q;
  assign dmem_addr_o = ex_mem_alu_q;
  assign dmem_wdata_o = store_shift(ex_mem_rs2_q, ex_mem_alu_q[1:0], ex_mem_funct3_q);
  assign dmem_wstrb_o = (ex_mem_mem_write_q && ex_mem_valid_q) ? store_strobe(ex_mem_alu_q[1:0], ex_mem_funct3_q) : 4'b0000;

  integer i;
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      pc_q <= 32'h0000_0000;
      if_id_valid_q <= 1'b0;
      id_ex_valid_q <= 1'b0;
      ex_mem_valid_q <= 1'b0;
      mem_wb_valid_q <= 1'b0;
      cycle_count_o <= 64'd0;
      instret_count_o <= 64'd0;

      for (i = 0; i < 32; i = i + 1) regs[i] <= 32'h0;
    end else begin
      cycle_count_o <= cycle_count_o + 64'd1;

      // writeback
      if (mem_wb_valid_q && mem_wb_reg_write_q && (mem_wb_rd_q != 0)) begin
        regs[mem_wb_rd_q] <= wb_data;
      end
      regs[0] <= 32'h0;

      if (mem_wb_valid_q) instret_count_o <= instret_count_o + 64'd1;

      // MEM/WB
      mem_wb_valid_q <= ex_mem_valid_q;
      mem_wb_rd_q <= ex_mem_rd_q;
      mem_wb_reg_write_q <= ex_mem_reg_write_q;
      mem_wb_result_q <= ex_mem_mem_read_q ? load_extend(dmem_rdata_i, ex_mem_alu_q[1:0], ex_mem_funct3_q)
                                           : ex_mem_alu_q;

      // EX/MEM
      ex_mem_valid_q <= id_ex_valid_q;
      ex_mem_pc4_q <= id_ex_pc_q + 32'd4;
      ex_mem_alu_q <= ex_alu;
      ex_mem_rs2_q <= ex_rs2;
      ex_mem_rd_q <= id_ex_rd_q;
      ex_mem_funct3_q <= id_ex_funct3_q;
      ex_mem_reg_write_q <= ex_reg_write;
      ex_mem_mem_read_q <= ex_mem_read;
      ex_mem_mem_write_q <= ex_mem_write;

      // PC / flush / stall control
      if (ex_branch_taken && id_ex_valid_q) begin
        pc_q <= ex_branch_target;
        if_id_valid_q <= 1'b0;
        id_ex_valid_q <= 1'b0;
      end else if (load_use_hazard) begin
        pc_q <= pc_q;             // yeah, explicit hold makes waves easier
        if_id_valid_q <= if_id_valid_q;
        id_ex_valid_q <= 1'b0;    // bubble
      end else begin
        pc_q <= pc_q + 32'd4;

        if_id_pc_q <= pc_q;
        if_id_inst_q <= imem_rdata_i;
        if_id_valid_q <= 1'b1;

        id_ex_pc_q <= if_id_pc_q;
        id_ex_rs1_q <= (id_rs1 == 0) ? 32'h0 : regs[id_rs1];
        id_ex_rs2_q <= (id_rs2 == 0) ? 32'h0 : regs[id_rs2];
        id_ex_rs1_idx_q <= id_rs1;
        id_ex_rs2_idx_q <= id_rs2;
        id_ex_rd_q <= id_rd;
        id_ex_opcode_q <= id_opcode;
        id_ex_funct3_q <= id_funct3;
        id_ex_funct7_q <= id_funct7;
        id_ex_imm_q <= id_imm;
        id_ex_valid_q <= if_id_valid_q;
      end
    end
  end

endmodule
