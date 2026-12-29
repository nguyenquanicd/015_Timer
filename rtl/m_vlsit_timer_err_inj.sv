/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-29
 * Description  : Control of the error injection (SM-08, REQ-SAFE-010, section 18.4). A write to
 *                tmr_err_inj with the key, exactly one selected mechanism and a legal index
 *                arms one error, only while the timer is stopped and no DMA transfer is open.
 *                The error acts once, after the write access has ended.
 */
`timescale 1ns/1ps

module m_vlsit_timer_err_inj #(
  // Parameter Description: number of capture inputs; the capture check has one index for each.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_CAPTURE_COUNT = 32'd4,
  // Parameter Description: safety mechanism set; target 1 has no dcls_ctrl and no capture check.
  // Parameter values: 1 (ASIL B set) or 2 (ASIL D set); default is 2.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASIL_TARGET = 32'd2,
  localparam logic [31:0] LPARA_KEY = 32'h0000_a55c,
  localparam logic [31:0] LPARA_ADDR_INJ = 32'h01a8
) (
  // Timer clock and reset
  input  wire         i_clk_timer,
  input  wire         i_rst_n_timer,

  // Checked register write and the fields of tmr_err_key and tmr_err_inj
  input  wire         i_reg_wr,
  input  wire  [15:0] i_addr,
  input  wire  [15:0] i_key,
  input  wire  [8:0]  i_sel,
  input  wire  [6:0]  i_idx,
  output logic        o_err_clr,
  output logic [1:0]  o_err_sts,

  // Conditions that refuse a request
  input  wire         i_timer_en,
  input  wire  [9:0]  i_dma_open,

  // Injection requests in the order of the bits of tmr_alm, with the index
  output logic [8:0]  o_inj,
  output logic [6:0]  o_inj_idx,

  // Requests with an own line for each index: DMA watchdogs and bus codes
  output logic [1:0]  o_inj_dma,
  output logic [2:0]  o_inj_bus,

  // Ends of the requests; the record checks take one clock and have none
  input  wire         i_core_done,
  input  wire         i_cfg_done,
  input  wire         i_ctrl_done,
  input  wire         i_apb_done,
  input  wire  [1:0]  i_dma_done,
  input  wire  [2:0]  i_bus_done,
  input  wire         i_cap_done
);

  // Constant: one bit for each word address that has a register with a stored code, and bit 106
  // (tmr_err_inj) for the check of the write event
  logic [127:0] w_cfg_words;
  // One bit for each word address
  assign w_cfg_words = 128'h000005c01fffe0000ffffb303fffffdf;

  // Request check
  logic reg_wr_inj;
  logic w_one_sel;
  logic w_idx_good;
  logic w_accept;
  logic w_cap_legal;

  // Armed error and the state of the last request
  logic [8:0] reg_inj;
  logic [6:0] reg_inj_idx;
  logic reg_refused;
  logic [8:0] w_done;
  logic [1:0] reg_inj_dma;
  logic [2:0] reg_inj_bus;

  // The write event is one clock before the register holds the new value.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_wr_inj
    if (!i_rst_n_timer)
      reg_wr_inj <= 1'b0;
    else
      reg_wr_inj <= i_reg_wr & (i_addr == LPARA_ADDR_INJ[15:0]);
  end

  // Exactly one mechanism, and an index that it has
  assign w_one_sel   = (i_sel != '0) & ((i_sel & (i_sel - 1'b1)) == '0);
  assign w_cap_legal = ({25'd0, i_idx} < PARA_CAPTURE_COUNT);
  assign w_idx_good  = (~i_sel[0] | (i_idx <= 7'd4)) &
                       (~i_sel[1] | w_cfg_words[i_idx]) &
                       (~(|i_sel[3:2]) | (i_idx == 7'd0)) &
                       (~i_sel[4] | ((PARA_ASIL_TARGET == 32'd2) & (i_idx <= 7'd3))) &
                       (~i_sel[5] | (i_idx == 7'd0)) &
                       (~i_sel[6] | (i_idx <= 7'd1)) &
                       (~i_sel[7] | (i_idx <= 7'd2)) &
                       (~i_sel[8] | ((PARA_ASIL_TARGET == 32'd2) & w_cap_legal));
  // A request needs the key, one mechanism, a legal index and an idle timer
  assign w_accept    = (i_key == LPARA_KEY[15:0]) & w_one_sel & w_idx_good & ~i_timer_en &
                       ~(|i_dma_open) & (reg_inj == '0);

  // Requests that have acted, in the order of tmr_alm
  assign w_done = {i_cap_done, (|i_bus_done), (|i_dma_done), i_apb_done, i_ctrl_done, reg_inj[3:2],
                   i_cfg_done, i_core_done};

  // An accepted request stays armed until its checker reports that the error has acted.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_inject
    if (!i_rst_n_timer) begin
      reg_inj     <= '0;
      reg_inj_idx <= '0;
      reg_refused <= 1'b0;
    end else begin
      reg_inj     <= (reg_wr_inj & w_accept) ? i_sel : (reg_inj & ~w_done);
      reg_inj_idx <= (reg_wr_inj & w_accept) ? i_idx : reg_inj_idx;
      reg_refused <= reg_wr_inj ? ~w_accept : reg_refused;
    end
  end

  // Every request uses up the key, so each error needs its own key write.
  assign o_err_clr = reg_wr_inj;
  assign o_err_sts = {reg_refused, (|reg_inj)};
  assign o_inj     = reg_inj;
  assign o_inj_idx = reg_inj_idx;

  // One flop for each index, so the checkers get no decoder in their path. The flop falls together
  // with the request.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_inj_line
    if (!i_rst_n_timer) begin
      reg_inj_dma <= '0;
      reg_inj_bus <= '0;
    end else begin
      reg_inj_dma <= {2{reg_inj[6] & ~w_done[6]}} & {reg_inj_idx == 7'd1, reg_inj_idx == 7'd0};
      reg_inj_bus <= {3{reg_inj[7] & ~w_done[7]}} &
                     {reg_inj_idx == 7'd2, reg_inj_idx == 7'd1, reg_inj_idx == 7'd0};
    end
  end
  // Request lines
  assign o_inj_dma = reg_inj_dma;
  assign o_inj_bus = reg_inj_bus;

endmodule
