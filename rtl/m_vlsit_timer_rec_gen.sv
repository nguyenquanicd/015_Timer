/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Codes of the capture and compare/update records (SM-03, REQ-SAFE-004). A code
 *                covers {sequence count, tag, 64-bit value}, 101 bits. The sequence count is
 *                not stored; it is counted here and again at the check, so a lost, repeated or
 *                exchanged record is found.
 */
`timescale 1ns/1ps

module m_vlsit_timer_rec_gen #(
  // Parameter Description: width of the timestamps and the timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  localparam logic [31:0] LPARA_CODE_W = 32'd101
) (
  // Timer clock and reset
  input  wire                           i_clk_timer,
  input  wire                           i_rst_n_timer,

  // Capture events: count value, edge, accepted FIFO write and flush of each channel FIFO
  input  wire  [PARA_COUNTER_WIDTH-1:0] i_count,
  input  wire  [7:0]                    i_cap_rising,
  input  wire  [7:0]                    i_ch_wr_en,
  input  wire                           i_cap_flush,
  input  wire  [7:0]                    i_cap_flush_busy,
  output logic [7:0][7:0]               o_ch_code,

  // Compare/update beats from the checked request flops of the bus, and the stage control
  input  wire                           i_beat_en,
  input  wire  [1:0]                    i_beat_idx,
  input  wire  [31:0]                   i_beat_data,
  input  wire  [1:0]                    i_stage_idx,
  input  wire                           i_commit,
  input  wire  [2:0]                    i_commit_count,
  input  wire                           i_clear,
  output logic [7:0]                    o_stage_code
);

  // Capture side
  logic [7:0] w_time_code;
  logic [7:0][4:0] reg_cap_seq;

  // Compare/update side
  logic [4:0] reg_cmp_base;
  logic [4:0] w_cmp_seq;
  logic w_beat_tag;
  logic w_beat_low;
  logic w_beat_high;
  logic [LPARA_CODE_W-1:0] w_beat_word;
  logic [7:0] w_beat_code;
  logic [7:0] w_part_sum;
  logic [7:0] reg_part_code;

  // All channels store the same count, so its part of the code is made once.
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (32'd64),
    .PARA_INV    (32'd0)
  ) u_time_code (
    .i_data (64'(i_count)),
    .o_code (w_time_code)
  );
  generate
    for (genvar gen_ch = 0; gen_ch < 8; gen_ch++) begin : gen_ch_code
      logic [7:0] w_tag_code;
      logic [2:0] w_ch_num;

      // The channel adds its number, its edge type and its sequence count.
      assign w_ch_num = gen_ch;
      m_vlsit_timer_crc8 #(
        .PARA_DATA_W (LPARA_CODE_W),
        .PARA_INV    (32'd1)
      ) u_tag_code (
        .i_data ({reg_cap_seq[gen_ch], 28'd0, ~i_cap_rising[gen_ch], w_ch_num, 64'd0}),
        .o_code (w_tag_code)
      );
      // The code is the sum of the parts for time and tag
      assign o_ch_code[gen_ch] = w_time_code ^ w_tag_code;

      // Count of the stored records of this channel since the last flush
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_seq
        if (!i_rst_n_timer)
          reg_cap_seq[gen_ch] <= '0;
        else if (i_cap_flush | i_cap_flush_busy[gen_ch])
          reg_cap_seq[gen_ch] <= '0;
        else if (i_ch_wr_en[gen_ch])
          reg_cap_seq[gen_ch] <= reg_cap_seq[gen_ch] + 1'b1;
      end
    end
  endgenerate

  // A compare/update record comes in two or three beats; each beat adds its part of the code. The
  // sequence count is the number of committed records plus the position in the burst.
  assign w_cmp_seq   = reg_cmp_base + {3'd0, i_stage_idx};
  assign w_beat_tag  = (i_beat_idx == 2'd0);
  assign w_beat_low  = (i_beat_idx == 2'd1);
  assign w_beat_high = (i_beat_idx == 2'd2);
  assign w_beat_word = {{5{w_beat_tag}} & w_cmp_seq, {32{w_beat_tag}} & i_beat_data,
                        {32{w_beat_high}} & i_beat_data, {32{w_beat_low}} & i_beat_data};
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (LPARA_CODE_W),
    .PARA_INV    (32'd0)
  ) u_beat_code (
    .i_data (w_beat_word),
    .o_code (w_beat_code)
  );
  // Sum over the beats; the tag beat starts it
  assign w_part_sum   = w_beat_code ^ (reg_part_code & {8{~w_beat_tag}});
  assign o_stage_code = ~w_part_sum;
  // Part of the beats received so far
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_part_code
    if (!i_rst_n_timer)
      reg_part_code <= '0;
    else if (i_beat_en)
      reg_part_code <= w_part_sum;
  end

  // Number of committed records since the last clear
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_base
    if (!i_rst_n_timer)
      reg_cmp_base <= '0;
    else if (i_clear)
      reg_cmp_base <= '0;
    else if (i_commit)
      reg_cmp_base <= reg_cmp_base + {2'd0, i_commit_count};
  end

endmodule
