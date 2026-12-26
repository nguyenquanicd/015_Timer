/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Alarm outputs of the safety builds (SM-08, REQ-SAFE-008). The sticky alarm
 *                bits of tmr_alm drive two rails with opposite levels from two flops, and a
 *                third flop that selects the safe pin levels. A new lockstep difference of the
 *                control logic ends the open access.
 */
`timescale 1ns/1ps

module m_vlsit_timer_fault (
  // Timer clock and reset
  input  wire        i_clk_timer,
  input  wire        i_rst_n_timer,

  // Sticky alarm bits of tmr_alm and the lockstep difference of the control logic
  input  wire  [8:0] i_alm,
  input  wire        i_ctrl_alarm,

  // Alarm rails and the selection of the safe pin levels
  output logic       o_safety_alarm_p,
  output logic       o_safety_alarm_n,
  output logic       o_safe_sel,

  // Ends the open access when the bit dcls_ctrl is latched
  output logic       o_ctrl_abort
);

  // The bit is latched once. Later accesses run, so that software can read tmr_alm.
  assign o_ctrl_abort = i_ctrl_alarm & ~i_alm[4];

  // Each output has its own flop, so one fault cannot change more than one of them.
  logic reg_alarm_p;
  logic reg_alarm_n;
  logic reg_safe_sel;
  // Alarm flops
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_alarm
    if (!i_rst_n_timer) begin
      reg_alarm_p  <= 1'b0;
      reg_alarm_n  <= 1'b1;
      reg_safe_sel <= 1'b0;
    end else begin
      reg_alarm_p  <= (|i_alm);
      reg_alarm_n  <= (&(~i_alm));
      reg_safe_sel <= (i_alm != '0);
    end
  end
  // Outputs directly from the flops
  assign o_safety_alarm_p = reg_alarm_p;
  assign o_safety_alarm_n = reg_alarm_n;
  assign o_safe_sel       = reg_safe_sel;

endmodule
