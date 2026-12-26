/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Delay of two clocks for the inputs of a lockstep copy, and for the outputs of
 *                the main logic before the comparison (SM-01, SM-04).
 */
`timescale 1ns/1ps

module m_vlsit_timer_delay2 #(
  // Parameter Description: number of delayed bits.
  // Parameter values: 1 or more; default is 1.
  // Parameter unit: bit
  parameter logic [31:0] PARA_DATA_W = 32'd1
) (
  // Timer clock and reset
  input  wire                    i_clk_timer,
  input  wire                    i_rst_n_timer,

  // Data and the data of two clocks before
  input  wire  [PARA_DATA_W-1:0] i_data,
  output logic [PARA_DATA_W-1:0] o_data
);

  logic [PARA_DATA_W-1:0] reg_data_d1;
  logic [PARA_DATA_W-1:0] reg_data_d2;
  // Two flops for each bit
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_delay
    if (!i_rst_n_timer) begin
      reg_data_d1 <= '0;
      reg_data_d2 <= '0;
    end else begin
      reg_data_d1 <= i_data;
      reg_data_d2 <= reg_data_d1;
    end
  end
  // Data of two clocks ago
  assign o_data = reg_data_d2;

endmodule
