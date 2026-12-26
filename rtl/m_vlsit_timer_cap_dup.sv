/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Second synchronizer of each capture input with a tolerant comparison (SM-07,
 *                REQ-SAFE-007). The two synchronizers can see an edge at different clocks, so
 *                only a difference of more than two clocks is an error.
 */
`timescale 1ns/1ps

module m_vlsit_timer_cap_dup #(
  // Parameter Description: number of implemented capture inputs.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_CAPTURE_COUNT = 32'd4
) (
  // Timer clock and reset
  input  wire                           i_clk_timer,
  input  wire                           i_rst_n_timer,

  // Capture pins and the levels of the main synchronizers
  input  wire  [PARA_CAPTURE_COUNT-1:0] i_capture_ch,
  input  wire  [PARA_CAPTURE_COUNT-1:0] i_capture_sync,

  // Error injection at the comparison of pin i_inj_idx
  input  wire                           i_inj,
  input  wire  [2:0]                    i_inj_idx,
  output logic                          o_inj_done,

  // Alarm
  output logic                          o_alarm
);

  logic [PARA_CAPTURE_COUNT-1:0] w_bad;
  logic reg_alarm;

  generate
    for (genvar gen_pin = 0; gen_pin < PARA_CAPTURE_COUNT; gen_pin++) begin : gen_pin_check
      logic w_dup_sync;
      logic w_diff;
      logic [1:0] reg_diff;

      // Second synchronizer of the same pin
      m_vlsit_afifo_cell_sync #(
        .PARA_AFIFO_CELL_RST_VAL (32'd0),
        .PARA_AFIFO_CELL_TYPE    (32'd1)
      ) u_dup_sync (
        .i_clk_dst   (i_clk_timer),
        .i_rst_n_dst (i_rst_n_timer),
        .i_d         (i_capture_ch[gen_pin]),
        .o_q         (w_dup_sync)
      );

      // A difference in three clocks in a row is an error.
      assign w_diff = i_capture_sync[gen_pin] ^ w_dup_sync ^ (i_inj & (i_inj_idx == gen_pin));
      // History of the difference between the two synchronizers
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_diff
        if (!i_rst_n_timer)
          reg_diff <= '0;
        else
          reg_diff <= {reg_diff[0], w_diff};
      end
      // A difference for longer than the synchronizers allow
      assign w_bad[gen_pin] = w_diff & (&reg_diff);
    end
  endgenerate

  // One alarm for all pins
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_alarm
    if (!i_rst_n_timer)
      reg_alarm <= 1'b0;
    else
      reg_alarm <= (|w_bad);
  end
  // Alarm and end of the injection
  assign o_alarm    = reg_alarm;
  assign o_inj_done = i_inj & reg_alarm;

endmodule
