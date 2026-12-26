/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Pin flops of the timer outputs with the safe level selection (SM-08, REQ-
 *                SAFE-009). While the alarm is active, each pin gets its level of tmr_safe_lvl,
 *                with priority over force control. In normal operation the selection adds no
 *                clock of delay.
 */
`timescale 1ns/1ps

module m_vlsit_timer_safe_out #(
  // Parameter Description: number of timer outputs.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_OUTPUT_COUNT = 32'd4
) (
  // Timer clock and reset
  input  wire                          i_clk_timer,
  input  wire                          i_rst_n_timer,

  // Next pin levels, alarm state and safe levels
  input  wire  [PARA_OUTPUT_COUNT-1:0] i_timer_nxt,
  input  wire                          i_alarm,
  input  wire  [7:0]                   i_safe_lvl,

  // Timer pins
  output logic [PARA_OUTPUT_COUNT-1:0] o_timer_ch
);

  // The pins come from flops, so comparator switching cannot reach them.
  logic [PARA_OUTPUT_COUNT-1:0] reg_timer_ch;
  logic w_unused_safe_lvl;
  // Pin flops
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_timer_ch
    if (!i_rst_n_timer)
      reg_timer_ch <= '0;
    else
      reg_timer_ch <= i_alarm ? i_safe_lvl[PARA_OUTPUT_COUNT-1:0] : i_timer_nxt;
  end
  // Pins directly from the flops
  assign o_timer_ch        = reg_timer_ch;
  assign w_unused_safe_lvl = (|i_safe_lvl);

endmodule
