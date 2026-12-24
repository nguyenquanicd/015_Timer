/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-25
 * Description  : Round-robin search over eight sources. It returns the first ready source at or
 *                after the start position, and continues from source 0 after source 7.
 */
`timescale 1ns/1ps

module m_vlsit_timer_rr_search (
  // Ready sources and the position where the search starts
  input  wire  [7:0] i_ready,
  input  wire  [2:0] i_start,

  // Result: o_sel is valid only when o_found is 1
  output logic       o_found,
  output logic [2:0] o_sel
);

  // Internal signal declarations
  logic [7:0] w_ready_upper;
  logic [2:0] w_sel_upper;
  logic [2:0] w_sel_all;

  // Two fixed-priority searches run in parallel: one over the sources from the start position
  // upward, one over all sources. The second one counts only when the first finds nothing.
  assign w_ready_upper = i_ready & (8'hff << i_start);
  assign o_found       = (|i_ready);
  assign o_sel         = (|w_ready_upper) ? w_sel_upper : w_sel_all;

  // A source is selected when it is ready and no lower source of the same search is ready. At most
  // one source is selected per search, so the OR of the numbers gives the selected number.
  always_comb begin : p_com_search
    w_sel_upper = '0;
    w_sel_all   = '0;
    for (int w_src = 0; w_src < 8; w_src = w_src + 1) begin
      if (w_ready_upper[w_src] & ((w_ready_upper & ~(8'hff << w_src)) == '0))
        w_sel_upper = w_sel_upper | w_src[2:0];
      if (i_ready[w_src] & ((i_ready & ~(8'hff << w_src)) == '0))
        w_sel_all = w_sel_all | w_src[2:0];
    end
  end

endmodule
