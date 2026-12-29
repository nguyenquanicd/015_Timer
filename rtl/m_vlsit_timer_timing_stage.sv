/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-29
 * Description  : Tracks successful low/high CSR writes and activates complete timing values only
 *                at the selected shared-update, timeout-interval, or one-pulse-trigger boundary.
 *                PARA_ACTIVE_EN 0 leaves out the active value where the reader holds it (DEC-058).
 */
`timescale 1ns/1ps

module m_vlsit_timer_timing_stage #(
  // Parameter Description: width of the timing value assembled from APB words.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_VALUE_WIDTH = 32,
  // Parameter Description: 1 stores the active value here; 0 leaves it to the reader.
  // Parameter values: 0 or 1; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_ACTIVE_EN = 32'd1
) (
  // Timer clock and reset
  input  wire                         i_clk_timer,
  input  wire                         i_rst_n_timer,

  // CSR word-write events and the resulting stored value
  input  wire                         i_write_low,
  input  wire                         i_write_high,
  input  wire  [PARA_VALUE_WIDTH-1:0] i_value,

  // Value-activation event and value state
  input  wire                         i_activate,
  input  wire                         i_dma_update,
  input  wire  [PARA_VALUE_WIDTH-1:0] i_dma_value,
  output logic [PARA_VALUE_WIDTH-1:0] o_active_value,
  output logic [PARA_VALUE_WIDTH-1:0] o_pending_value,
  output logic                        o_pending_valid,

  // Flags stored next to the values: 1 when the value is zero
  output logic                        o_active_zero,
  output logic                        o_pending_zero
);

  // Word-pair bookkeeping and active/pending values
  logic reg_low_seen;
  logic reg_high_seen;
  logic reg_pending_valid;
  logic [PARA_VALUE_WIDTH-1:0] reg_pending_value;
  logic reg_pending_zero;
  logic w_pair_complete;
  logic w_pending_commit;

  // A 32-bit profile completes on its low word; a 64-bit profile requires both write events.
  assign w_pair_complete = (PARA_VALUE_WIDTH == 32) ? i_write_low :
                           ((reg_low_seen | i_write_low) & (reg_high_seen | i_write_high));
  // A complete value becomes active at the boundary
  assign w_pending_commit = i_activate & reg_pending_valid;
  assign o_pending_value = reg_pending_value;
  assign o_pending_valid = reg_pending_valid;
  assign o_pending_zero = reg_pending_zero;

  // Hold each half until both successful writes are observed, then activate the whole value only
  // at the configured boundary. A new complete value arriving on an activation edge stays pending.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_timing_stage
    if (!i_rst_n_timer) begin
      reg_low_seen <= 1'b0;
      reg_high_seen <= 1'b0;
      reg_pending_valid <= 1'b0;
      reg_pending_value <= '0;
      reg_pending_zero <= 1'b1;
    end else begin
      if (w_pair_complete)
        reg_low_seen <= 1'b0;
      else if (i_write_low)
        reg_low_seen <= 1'b1;

      if (w_pair_complete)
        reg_high_seen <= 1'b0;
      else if (i_write_high)
        reg_high_seen <= 1'b1;

      if (w_pair_complete) begin
        reg_pending_value <= i_value;
        reg_pending_zero <= (i_value == '0);
      end

      // A new value wins, so it stays pending when an older one is activated in the same clock.
      if (w_pair_complete)
        reg_pending_valid <= 1'b1;
      else if (w_pending_commit)
        reg_pending_valid <= 1'b0;
    end
  end

  generate
    if (PARA_ACTIVE_EN == 32'd1) begin : gen_active
      logic [PARA_VALUE_WIDTH-1:0] reg_active_value;
      logic reg_active_zero;

      // Active value: from the DMA, or the pending value at its boundary
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_active
        if (!i_rst_n_timer) begin
          reg_active_value <= '0;
          reg_active_zero  <= 1'b1;
        end else if (i_dma_update) begin
          reg_active_value <= i_dma_value;
          reg_active_zero  <= (i_dma_value == '0);
        end else if (w_pending_commit) begin
          reg_active_value <= reg_pending_value;
          reg_active_zero  <= reg_pending_zero;
        end
      end
      // Active value and its zero flag
      assign o_active_value = reg_active_value;
      assign o_active_zero  = reg_active_zero;
    end else begin : gen_no_active
      logic w_unused_dma;
      // The reader holds the active value; these outputs are constant.
      assign w_unused_dma   = (|{i_dma_update, i_dma_value});
      assign o_active_value = '0;
      assign o_active_zero  = 1'b1;
    end
  endgenerate

endmodule
