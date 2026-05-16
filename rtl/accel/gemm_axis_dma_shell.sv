`timescale 1ns/1ps



import soc_pkg::*;




// AXI-Stream wrapper for the GEMM tile
// Input stream: header word, full A buffer words, full B buffer words
// Output stream: 128 signed INT32 C word


module gemm_axis_dma_shell #(



  parameter int DATA_W = 32
)(
  input  logic                  aclk,
  input  logic                  aresetn,

  input  logic [DATA_W-1:0]     s_axis_tdata,
  input  logic                  s_axis_tvalid,
  output logic                  s_axis_tready,
  input  logic                  s_axis_tlast,

  output logic [DATA_W-1:0]     m_axis_tdata,
  output logic                  m_axis_tvalid,
  input  logic                  m_axis_tready,
  output logic                  m_axis_tlast,

  output logic                  busy_o,
  output logic                  done_o
);

  localparam int A_WORDS = GEMM_A_BYTES / 4;
  localparam int B_WORDS = GEMM_B_BYTES / 4;
  localparam int C_WORDS = GEMM_C_WORDS;

  typedef enum logic [2:0] {
    RX_HEADER,
    RX_A,
    RX_B,
    KICK_CORE,
    WAIT_CORE,
    TX_C,
    FLUSH_DONE
  } stream_state_e;

  stream_state_e state_q;

  logic [$clog2(A_WORDS+1)-1:0] a_count_q;
  logic [$clog2(B_WORDS+1)-1:0] b_count_q;
  logic [$clog2(C_WORDS+1)-1:0] c_count_q;

  logic [$clog2(GEMM_K_MAX+1)-1:0] k_dim_q;

  logic tile_start;
  logic tile_clear;
  logic tile_busy;
  logic tile_done;

  logic        buf_we;
  logic        buf_sel;
  logic [15:0] buf_byte_addr;
  logic [31:0] c_rd_data;
  logic [$clog2(GEMM_C_WORDS)-1:0] c_rd_addr;

  assign busy_o = (state_q != RX_HEADER);
  assign done_o = (state_q == FLUSH_DONE);

  assign s_axis_tready = (state_q == RX_HEADER) || (state_q == RX_A) || (state_q == RX_B);

  // One accepted input word drives one buffer write when in A/B receive states.
  always_comb begin
    buf_we        = 1'b0;
    buf_sel       = 1'b0;
    buf_byte_addr = 16'h0000;

    if (s_axis_tvalid && s_axis_tready) begin
      if (state_q == RX_A) begin
        buf_we        = 1'b1;
        buf_sel       = 1'b0;
        buf_byte_addr = (a_count_q << 2);
      end else if (state_q == RX_B) begin
        buf_we        = 1'b1;
        buf_sel       = 1'b1;
        buf_byte_addr = (b_count_q << 2);
      end
    end
  end

  assign c_rd_addr     = c_count_q[$bits(c_rd_addr)-1:0];
  assign m_axis_tdata  = c_rd_data;
  assign m_axis_tvalid = (state_q == TX_C);
  assign m_axis_tlast  = (state_q == TX_C) && (c_count_q == C_WORDS-1);

  gemm_int8_tile u_tile (
    .clk             (aclk),
    .rst_n           (aresetn),
    .start_i         (tile_start),
    .clear_i         (tile_clear),
    .k_dim_i         (k_dim_q),

    .buf_we_i        (buf_we),
    .buf_sel_i       (buf_sel),
    .buf_byte_addr_i (buf_byte_addr),
    .buf_wdata_i     (s_axis_tdata),
    .buf_wstrb_i     (4'hF),

    .c_rd_addr_i     (c_rd_addr),
    .c_rd_data_o     (c_rd_data),

    .busy_o          (tile_busy),
    .done_o          (tile_done)
  );

  always_ff @(posedge aclk) begin
    if (!aresetn) begin
      state_q    <= RX_HEADER;
      a_count_q  <= '0;
      b_count_q  <= '0;
      c_count_q  <= '0;
      k_dim_q    <= 8'd64;
      tile_start <= 1'b0;
      tile_clear <= 1'b0;
    end else begin
      tile_start <= 1'b0;
      tile_clear <= 1'b0;

      case (state_q)
        RX_HEADER: begin
          a_count_q <= '0;
          b_count_q <= '0;
          c_count_q <= '0;

          if (s_axis_tvalid && s_axis_tready) begin
            // Lower 16 bits carry K.  Clamp zero to one just to avoid a dead-looking run.
            if (s_axis_tdata[15:0] == 16'h0000)
              k_dim_q <= 1;
            else if (s_axis_tdata[15:0] > GEMM_K_MAX)
              k_dim_q <= GEMM_K_MAX;
            else
              k_dim_q <= s_axis_tdata[$bits(k_dim_q)-1:0];

            state_q <= RX_A;
          end
        end

        RX_A: begin
          if (s_axis_tvalid && s_axis_tready) begin
            if (a_count_q == A_WORDS-1) begin
              a_count_q <= '0;
              state_q   <= RX_B;
            end else begin
              a_count_q <= a_count_q + 1'b1;
            end
          end
        end

        RX_B: begin
          if (s_axis_tvalid && s_axis_tready) begin
            if (b_count_q == B_WORDS-1) begin
              b_count_q <= '0;
              state_q   <= KICK_CORE;
            end else begin
              b_count_q <= b_count_q + 1'b1;
            end
          end
        end

        KICK_CORE: begin
          tile_start <= 1'b1;
          state_q    <= WAIT_CORE;
        end

        WAIT_CORE: begin
          if (tile_done) begin
            c_count_q <= '0;
            state_q   <= TX_C;
          end
        end

        TX_C: begin
          if (m_axis_tvalid && m_axis_tready) begin
            if (c_count_q == C_WORDS-1) begin
              c_count_q <= '0;
              state_q   <= FLUSH_DONE;
            end else begin
              c_count_q <= c_count_q + 1'b1;
            end
          end
        end

        FLUSH_DONE: begin
          // One quiet cycle makes the LED/status pulse easy to catch in waveforms.
          state_q <= RX_HEADER;
        end

        default: begin
          state_q <= RX_HEADER;
        end
      endcase
    end
  end

endmodule
