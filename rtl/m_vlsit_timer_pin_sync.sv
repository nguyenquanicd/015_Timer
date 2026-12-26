/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Synchronizers of the asynchronous timer inputs: eight capture inputs and the
 *                debug halt. They are outside of the lockstep regions; the main logic and its
 *                copy use the same synchronized levels (REQ-SAFE-002).
 */
`timescale 1ns/1ps

module m_vlsit_timer_pin_sync (
  // Timer clock and reset
  input  wire        i_clk_timer,
  input  wire        i_rst_n_timer,

  // Asynchronous inputs
  input  wire  [7:0] i_capture_async,
  input  wire        i_dbg_halt_async,

  // Synchronized levels
  output logic [7:0] o_capture_sync,
  output logic       o_dbg_halt_sync
);

  // One two-stage synchronizer for each capture input
  generate
    for (genvar gen_pin = 0; gen_pin < 8; gen_pin++) begin : gen_capture_sync
      m_vlsit_afifo_cell_sync #(
        .PARA_AFIFO_CELL_RST_VAL (32'd0),
        .PARA_AFIFO_CELL_TYPE    (32'd1)
      ) u_capture_sync (
        .i_clk_dst   (i_clk_timer),
        .i_rst_n_dst (i_rst_n_timer),
        .i_d         (i_capture_async[gen_pin]),
        .o_q         (o_capture_sync[gen_pin])
      );
    end
  endgenerate

  // The debug halt has the same synchronizer; software enables its use.
  m_vlsit_afifo_cell_sync #(
    .PARA_AFIFO_CELL_RST_VAL (32'd0),
    .PARA_AFIFO_CELL_TYPE    (32'd1)
  ) u_dbg_halt_sync (
    .i_clk_dst   (i_clk_timer),
    .i_rst_n_dst (i_rst_n_timer),
    .i_d         (i_dbg_halt_async),
    .o_q         (o_dbg_halt_sync)
  );

endmodule
