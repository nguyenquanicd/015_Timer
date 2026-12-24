/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-24
 * Description  : Tests i_value + 1 == i_target (modulo 2^width) without a carry chain, so a wide
 *                compare fits the clock target of the timer.
 */
`timescale 1ns/1ps

module m_vlsit_timer_inc_match #(
  // Parameter Description: width of both compared values.
  // Parameter values: 2 to 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_VALUE_WIDTH = 32
) (
  // Values to compare
  input  wire  [PARA_VALUE_WIDTH-1:0] i_value,
  input  wire  [PARA_VALUE_WIDTH-1:0] i_target,

  // Result: 1 when the incremented value equals the target
  output logic                        o_match
);

  // Internal signal declarations
  logic [PARA_VALUE_WIDTH-1:0] w_diff;
  logic [PARA_VALUE_WIDTH-1:0] w_carry_need;

  // When the increment gives the target, bit i of both values differs exactly when a carry enters
  // bit i, and that carry leaves bit i-1 only when the value bit is 1 and the target bit is 0.
  assign w_diff       = i_value ^ i_target;
  assign w_carry_need = {i_value[PARA_VALUE_WIDTH-2:0] & ~i_target[PARA_VALUE_WIDTH-2:0], 1'b1};
  assign o_match      = (w_diff == w_carry_need);

endmodule
