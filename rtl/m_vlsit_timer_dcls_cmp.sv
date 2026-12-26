/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Comparator of one output group of a lockstep pair (SM-01, SM-04). The result
 *                comes from a flop. The error injection inverts one input bit of the
 *                comparator.
 */
`timescale 1ns/1ps

module m_vlsit_timer_dcls_cmp #(
  // Parameter Description: number of compared bits.
  // Parameter values: 1 or more; default is 1.
  // Parameter unit: bit
  parameter logic [31:0] PARA_DATA_W = 32'd1,
  localparam logic [31:0] LPARA_GRP_W = 32'd8,
  localparam logic [31:0] LPARA_GRP_CNT = (PARA_DATA_W + LPARA_GRP_W - 32'd1) / LPARA_GRP_W
) (
  // Timer clock and reset
  input  wire                    i_clk_timer,
  input  wire                    i_rst_n_timer,

  // Compared values, with the main one delayed to the time of the copy
  input  wire                    i_enable,
  input  wire                    i_inject,
  input  wire  [PARA_DATA_W-1:0] i_main,
  input  wire  [PARA_DATA_W-1:0] i_copy,

  // Difference
  output logic                   o_mismatch
);

  logic [LPARA_GRP_CNT*LPARA_GRP_W-1:0] w_diff;
  logic [LPARA_GRP_CNT-1:0] reg_grp_diff;
  logic reg_mismatch;

  // Difference of each bit, then one flop for each group of eight bits, then one for all groups
  assign w_diff = (LPARA_GRP_CNT*LPARA_GRP_W)'(i_main ^ i_copy ^ PARA_DATA_W'(i_inject));
  generate
    for (genvar gen_grp = 0; gen_grp < LPARA_GRP_CNT; gen_grp++) begin : gen_group
      // Result of eight bits
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_group
        if (!i_rst_n_timer)
          reg_grp_diff[gen_grp] <= 1'b0;
        else
          reg_grp_diff[gen_grp] <= i_enable & (|w_diff[gen_grp*LPARA_GRP_W +: LPARA_GRP_W]);
      end
    end
  endgenerate
  // One result for this group of signals
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_mismatch
    if (!i_rst_n_timer)
      reg_mismatch <= 1'b0;
    else
      reg_mismatch <= (|reg_grp_diff);
  end
  // Result output
  assign o_mismatch = reg_mismatch;

endmodule
