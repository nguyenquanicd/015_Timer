/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-29
 * Description  : Source of the read code (SM-06, section 6.5): it selects the word with an
 *                address decode of its own and never uses the read data output. A configuration
 *                register uses its stored code (SM-02), a status word and a record word get
 *                their code here. The outputs are not inverted and hold the part of the read
 *                data only. The words of the queue head come from the head itself, in front of
 *                the gates of the software view, so a fault of a gate is found (REC-14).
 */
`timescale 1ns/1ps

module m_vlsit_timer_read_code #(
  // Parameter Description: width of the timing value of a record.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  localparam logic [31:0] LPARA_REC_W = PARA_COUNTER_WIDTH + 32'd32,
  localparam logic [31:0] LPARA_CFG_CNT = 32'd69,
  localparam logic [31:0] LPARA_STS_CNT = 32'd38,
  localparam logic [31:0] LPARA_IDX_CTAG = 32'd29  // tmr_cap_tag, then tmr_cap_dat and _dat_h
) (
  // Clock and reset
  input  wire                            i_clk_timer,
  input  wire                            i_rst_n_timer,

  // Address of the checked access; i_rd_en is active in the clock in which the CSR takes its data
  input  wire  [15:2]                    i_addr,
  input  wire                            i_rd_en,

  // Stored register codes and the words without a stored code
  input  wire  [LPARA_CFG_CNT-1:0][7:0]  i_cfg_code,
  input  wire  [LPARA_STS_CNT-1:0][31:0] i_sts,

  // Queue head {edge type, channel, timestamp} and its valid flag for software
  input  wire  [PARA_COUNTER_WIDTH+4:0]  i_queue_head,
  input  wire                            i_cpu_valid,

  // Reserved capture record and the beat of the stream read
  input  wire  [LPARA_REC_W-1:0]         i_burst_rec,
  input  wire  [1:0]                     i_burst_rd_beat,

  // Code of the register word, one clock after i_rd_en, and of the record word
  output logic [7:0]                     o_reg_code,
  output logic [7:0]                     o_rec_code
);

  logic [LPARA_CFG_CNT-1:0][6:0] w_cfg_ofs;
  logic [LPARA_CFG_CNT-1:0][7:0] w_addr_code;
  logic [LPARA_STS_CNT-1:0][6:0] w_sts_ofs;
  logic w_in_map;
  logic [7:0] w_cfg_code;
  logic [31:0] w_sts_word;
  logic [63:0] w_head_time;
  logic [2:0][31:0] w_head_word;
  logic [LPARA_STS_CNT-1:0][31:0] w_sts_src;
  logic [2:0][7:0] w_head_code;
  logic [2:0] w_head_sel;
  logic [7:0] w_head_out;
  logic w_unused_sts;
  logic [7:0] w_sts_code;
  logic [7:0] reg_code;
  logic [63:0] w_burst_time;
  logic [31:0] w_rec_word;

  // Constants: word address of each register with a stored code and of each other register
  assign w_cfg_ofs = {
    7'h68, 7'h67, 7'h66, 7'h5c, 7'h5b, 7'h5a, 7'h59, 7'h58, 7'h57, 7'h56, 7'h55, 7'h54, 7'h53,
    7'h52, 7'h51, 7'h50, 7'h4f, 7'h4e, 7'h4d, 7'h3b, 7'h3a, 7'h39, 7'h38, 7'h37, 7'h36, 7'h35,
    7'h34, 7'h33, 7'h32, 7'h31, 7'h30, 7'h2f, 7'h2e, 7'h2d, 7'h2c, 7'h2b, 7'h29, 7'h28, 7'h25,
    7'h24, 7'h1d, 7'h1c, 7'h1b, 7'h1a, 7'h19, 7'h18, 7'h17, 7'h16, 7'h15, 7'h14, 7'h13, 7'h12,
    7'h11, 7'h10, 7'h0f, 7'h0e, 7'h0d, 7'h0c, 7'h0b, 7'h0a, 7'h09, 7'h08, 7'h07, 7'h06, 7'h04,
    7'h03, 7'h02, 7'h01, 7'h00
  };
  // Word address of each other register
  assign w_sts_ofs = {
    7'h6b, 7'h6a, 7'h69, 7'h65, 7'h64, 7'h63, 7'h62, 7'h61, 7'h60, 7'h5f, 7'h5e, 7'h5d, 7'h4c,
    7'h4b, 7'h4a, 7'h49, 7'h48, 7'h47, 7'h46, 7'h45, 7'h44, 7'h43, 7'h42, 7'h41, 7'h40, 7'h3f,
    7'h3e, 7'h3d, 7'h3c, 7'h2a, 7'h27, 7'h26, 7'h23, 7'h22, 7'h21, 7'h20, 7'h1f, 7'h1e
  };

  // Constants: part of the word address in each stored code
  assign w_addr_code = {
    8'hb5, 8'h85, 8'he7, 8'h6c, 8'h45, 8'h27, 8'h81, 8'he3, 8'hd3, 8'hb1, 8'h17, 8'h75, 8'h5c,
    8'h3e, 8'h98, 8'hfa, 8'hf8, 8'h9a, 8'h3c, 8'he9, 8'h8b, 8'h2d, 8'h4f, 8'h7f, 8'h1d, 8'hbb,
    8'hd9, 8'hf0, 8'h92, 8'h34, 8'h56, 8'h54, 8'h36, 8'h90, 8'hf2, 8'hdb, 8'h1f, 8'h7d, 8'h89,
    8'heb, 8'hc6, 8'ha4, 8'h8d, 8'hef, 8'h49, 8'h2b, 8'h1b, 8'h79, 8'hdf, 8'hbd, 8'h94, 8'hf6,
    8'h50, 8'h32, 8'h30, 8'h52, 8'hf4, 8'h96, 8'hbf, 8'hdd, 8'h7b, 8'h19, 8'h29, 8'h4b, 8'h8f,
    8'ha6, 8'hc4, 8'h62, 8'h00
  };

  // Selection by address: the part of the address is taken out of a stored code. An address
  // without a register selects nothing and gives the code of 0.
  assign w_in_map = (i_addr[15:9] == '0);
  // Words of the queue head
  assign w_head_time = 64'(i_queue_head[PARA_COUNTER_WIDTH-1:0]);
  assign w_head_word = {w_head_time, 1'b1, 26'd0, i_queue_head[PARA_COUNTER_WIDTH +: 5]};
  // The software view of these words is the path that this code checks, so it is not used here.
  assign w_unused_sts = (|i_sts[LPARA_IDX_CTAG +: 3]);
  // Status words for the code. The queue head has codes of its own, so its words are 0 here.
  assign w_sts_src = {i_sts[LPARA_STS_CNT-1:LPARA_IDX_CTAG+3], 96'd0,
                      i_sts[LPARA_IDX_CTAG-1:0]};
  // Code of each word of the queue head, made in front of its valid gates. The valid flag is late,
  // so it selects the finished code and not the word.
  generate
    for (genvar gen_word = 0; gen_word < 3; gen_word++) begin : gen_head_code
      m_vlsit_timer_crc8 #(
        .PARA_DATA_W (32'd32),
        .PARA_INV    (32'd0)
      ) u_head_code (
        .i_data (w_head_word[gen_word]),
        .o_code (w_head_code[gen_word])
      );
      // The word counts only while the head is valid
      assign w_head_sel[gen_word] = w_in_map & i_cpu_valid &
                                    (i_addr[8:2] == w_sts_ofs[LPARA_IDX_CTAG+gen_word]);
    end
  endgenerate
  // Code of the selected head word, 0 without a record
  assign w_head_out = ({8{w_head_sel[0]}} & w_head_code[0]) |
                      ({8{w_head_sel[1]}} & w_head_code[1]) |
                      ({8{w_head_sel[2]}} & w_head_code[2]);
  // One-hot selection of the code or the word
  always_comb begin : p_com_select
    w_cfg_code = '0;
    w_sts_word = '0;
    for (int idx = 0; idx < LPARA_CFG_CNT; idx++)
      w_cfg_code = w_cfg_code | ({8{w_in_map & (i_addr[8:2] == w_cfg_ofs[idx])}} &
                                 ~(i_cfg_code[idx] ^ w_addr_code[idx]));
    for (int idx = 0; idx < LPARA_STS_CNT; idx++)
      w_sts_word = w_sts_word |
                   ({32{w_in_map & (i_addr[8:2] == w_sts_ofs[idx])}} & w_sts_src[idx]);
  end
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (32'd32),
    .PARA_INV    (32'd0)
  ) u_sts_code (
    .i_data (w_sts_word),
    .o_code (w_sts_code)
  );

  // The code is stored in the same clock as the read data of the register block.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_code
    if (!i_rst_n_timer)
      reg_code <= '0;
    else if (i_rd_en)
      reg_code <= w_cfg_code | w_sts_code | w_head_out;
  end
  // Code of the register word
  assign o_reg_code = reg_code;

  // Record word: tag, low value word, or the high value word of a 64-bit value
  assign w_burst_time = 64'(i_burst_rec[PARA_COUNTER_WIDTH-1:0]);
  assign w_rec_word   =
    ({32{i_burst_rd_beat == 2'd0}} & i_burst_rec[PARA_COUNTER_WIDTH +: 32]) |
    ({32{i_burst_rd_beat == 2'd1}} & w_burst_time[31:0]) |
    ({32{i_burst_rd_beat == 2'd2}} & w_burst_time[63:32]);
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (32'd32),
    .PARA_INV    (32'd0)
  ) u_rec_code (
    .i_data (w_rec_word),
    .o_code (o_rec_code)
  );

endmodule
