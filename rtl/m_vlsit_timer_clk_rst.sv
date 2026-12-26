/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Reset synchronizers of the two clock domains and the monitor outputs of the
 *                safety builds: the Timer clock divided by 64 and both internal resets, for a
 *                clock and reset monitor outside of the IP (REQ-SAFE-011).
 */
`timescale 1ns/1ps

module m_vlsit_timer_clk_rst #(
  // Parameter Description: selects same-clock or unrelated APB and Timer clocks.
  // Parameter values: 0 (same net) or 1 (asynchronous); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASYNC = 32'd0,
  // Parameter Description: safety mechanism set; the monitor outputs are 0 without one.
  // Parameter values: 0 (none), 1 (ASIL B set) or 2 (ASIL D set); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASIL_TARGET = 32'd0,
  localparam logic [31:0] LPARA_DIV_W = 32'd6
) (
  // Clocks and reset inputs
  input  wire  i_clk_apb,
  input  wire  i_clk_timer,
  input  wire  i_rst_n_apb,
  input  wire  i_rst_n_timer,

  // Synchronized resets
  output logic o_rst_n_apb,
  output logic o_rst_n_timer,

  // Monitor outputs
  output logic o_clk_timer_mon,
  output logic o_rst_n_apb_mon,
  output logic o_rst_n_timer_mon
);

  logic w_rst_n_apb_src;
  logic w_rst_n_timer_src;

  // With one clock, either reset input resets both parts, so no part runs against a reset partner.
  assign w_rst_n_apb_src   = i_rst_n_apb & ((PARA_ASYNC == 32'd1) | i_rst_n_timer);
  assign w_rst_n_timer_src = i_rst_n_timer & ((PARA_ASYNC == 32'd1) | i_rst_n_apb);

  // Reset assertion is asynchronous and the release is synchronous to its own clock.
  m_vlsit_rst_sync u_apb_rst_sync (
    .i_clk_dst   (i_clk_apb),
    .i_rst_n_src (w_rst_n_apb_src),
    .o_rst_n_dst (o_rst_n_apb)
  );
  m_vlsit_rst_sync u_timer_rst_sync (
    .i_clk_dst   (i_clk_timer),
    .i_rst_n_src (w_rst_n_timer_src),
    .o_rst_n_dst (o_rst_n_timer)
  );

  generate
    if (PARA_ASIL_TARGET != 32'd0) begin : gen_monitor
      // The clock monitor output is a flop that changes every 32 Timer clocks.
      logic [LPARA_DIV_W-1:0] reg_clk_div;
      // Divided clock for the clock monitor of the SoC
      always_ff @(posedge i_clk_timer, negedge o_rst_n_timer) begin : p_ff_clk_div
        if (!o_rst_n_timer)
          reg_clk_div <= '0;
        else
          reg_clk_div <= reg_clk_div + 1'b1;
      end
      // Observation outputs of the safety builds
      assign o_clk_timer_mon   = reg_clk_div[LPARA_DIV_W-1];
      assign o_rst_n_apb_mon   = o_rst_n_apb;
      assign o_rst_n_timer_mon = o_rst_n_timer;
    end else begin : gen_no_monitor
      // No observation outputs with target 0
      assign o_clk_timer_mon   = 1'b0;
      assign o_rst_n_apb_mon   = 1'b0;
      assign o_rst_n_timer_mon = 1'b0;
    end
  endgenerate

endmodule
