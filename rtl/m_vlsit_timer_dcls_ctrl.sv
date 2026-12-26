/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Lockstep copy of the control logic (SM-04, REQ-SAFE-002): APB decode, FIFO
 *                control, arbiter, DMA control and stream bridge. The copy gets its inputs and
 *                its reset release two clocks late; the main outputs are delayed by the same
 *                time and compared in four groups. The region has one clock and no
 *                synchronizer.
 */
`timescale 1ns/1ps

module m_vlsit_timer_dcls_ctrl #(
  // Parameter Description: number of implemented timer outputs.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_OUTPUT_COUNT = 32'd4,
  // Parameter Description: width of the shared counter and counter-derived timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  localparam logic [31:0] LPARA_REC_W = PARA_COUNTER_WIDTH + 32'd32,
  localparam logic [31:0] LPARA_IN_W = 32'd85,
  localparam logic [31:0] LPARA_APB_W = 32'd3,
  localparam logic [31:0] LPARA_FIFO_W = 32'd99,
  localparam logic [31:0] LPARA_DMA_W = 32'd48,
  localparam logic [31:0] LPARA_STRM_W = 32'd60
) (
  // Timer clock and reset
  input  wire             i_clk_timer,
  input  wire             i_rst_n_timer,

  // Inputs of the main control logic
  input  wire             i_psel,
  input  wire             i_penable,
  input  wire             i_pwrite,
  input  wire  [15:0]     i_paddr,
  input  wire  [31:0]     i_pwdata,
  input  wire  [3:0]      i_pstrb,
  input  wire             i_csr_pready,
  input  wire             i_csr_pslverr,
  input  wire  [7:0]      i_dma_cfg,
  input  wire             i_cap_pop,
  input  wire  [7:0]      i_cap_event,
  input  wire             i_commit_event,
  input  wire             i_dma_cap_ack,
  input  wire             i_dma_cmp_ack,
  input  wire  [3:0][1:0] i_stage_kind,

  // Outputs of the main control logic
  input  wire             i_main_pready,
  input  wire             i_main_pslverr,
  input  wire             i_main_csr_psel,
  input  wire             i_main_cap_clr_done,
  input  wire             i_main_cmp_clr_done,
  input  wire             i_main_dma_cap_req,
  input  wire             i_main_dma_cmp_req,
  input  wire  [7:0]      i_main_ch_wr_en,
  input  wire  [7:0][1:0] i_main_ch_wr_addr,
  input  wire  [7:0][1:0] i_main_ch_rd_addr,
  input  wire  [2:0]      i_main_ch_sel,
  input  wire             i_main_queue_wr_en,
  input  wire  [1:0]      i_main_queue_wr_addr,
  input  wire  [1:0]      i_main_queue_rd_addr,
  input  wire             i_main_cap_flush,
  input  wire  [7:0]      i_main_cap_flush_busy,
  input  wire             i_main_burst_wr_en,
  input  wire  [1:0]      i_main_burst_wr_idx,
  input  wire  [1:0]      i_main_burst_rd_idx,
  input  wire  [1:0]      i_main_burst_rd_beat,
  input  wire             i_main_burst_rd_en,
  input  wire             i_main_burst_open,
  input  wire             i_main_burst_rec_done,
  input  wire             i_main_cpu_valid,
  input  wire             i_main_cpu_pop,
  input  wire             i_main_stage_wr_en,
  input  wire  [1:0]      i_main_stage_idx,
  input  wire             i_main_stage_commit,
  input  wire  [2:0]      i_main_stage_count,
  input  wire             i_main_cmp_clear,
  input  wire             i_main_cmp_beat_en,
  input  wire  [1:0]      i_main_cmp_beat_idx,
  input  wire             i_main_upd_valid,
  input  wire  [2:0]      i_main_upd_count,
  input  wire             i_main_upd_period_sel,
  input  wire             i_main_upd_period_zero,
  input  wire             i_main_upd_psc_sel,
  input  wire             i_main_upd_psc_zero,
  input  wire  [7:0]      i_main_ovf_event,
  input  wire             i_main_cap_wait_event,
  input  wire             i_main_cmp_ovf_event,
  input  wire             i_main_dma_err_event,
  input  wire  [31:0]     i_main_cap_lvl,
  input  wire  [11:0]     i_main_dma_lvl,
  input  wire  [5:0]      i_main_dma_sts,
  input  wire  [53:0]     i_main_stream_beat,

  // Error injection for one clock in one output group
  input  wire             i_inj,
  input  wire  [6:0]      i_inj_idx,
  output logic            o_inj_done,

  // Alarm
  output logic            o_alarm
);

  // Delayed inputs of the copy
  logic [LPARA_IN_W-1:0] w_in;
  logic [LPARA_IN_W-1:0] w_in_dly;
  logic w_dly_psel;
  logic w_dly_penable;
  logic w_dly_pwrite;
  logic [15:0] w_dly_paddr;
  logic [31:0] w_dly_pwdata;
  logic [3:0] w_dly_pstrb;
  logic w_dly_csr_pready;
  logic w_dly_csr_pslverr;
  logic [7:0] w_dly_dma_cfg;
  logic w_dly_cap_pop;
  logic [7:0] w_dly_cap_event;
  logic w_dly_commit_event;
  logic w_dly_dma_cap_ack;
  logic w_dly_dma_cmp_ack;
  logic [3:0][1:0] w_dly_stage_kind;

  // Outputs of the copy
  logic w_cp_pready;
  logic w_cp_pslverr;
  logic w_cp_csr_psel;
  logic w_cp_cap_clr_done;
  logic w_cp_cmp_clr_done;
  logic w_cp_dma_cap_req;
  logic w_cp_dma_cmp_req;
  logic [7:0] w_cp_ch_wr_en;
  logic [7:0][1:0] w_cp_ch_wr_addr;
  logic [7:0][1:0] w_cp_ch_rd_addr;
  logic [2:0] w_cp_ch_sel;
  logic w_cp_queue_wr_en;
  logic [1:0] w_cp_queue_wr_addr;
  logic [1:0] w_cp_queue_rd_addr;
  logic w_cp_cap_flush;
  logic [7:0] w_cp_cap_flush_busy;
  logic w_cp_burst_wr_en;
  logic [1:0] w_cp_burst_wr_idx;
  logic [1:0] w_cp_burst_rd_idx;
  logic [1:0] w_cp_burst_rd_beat;
  logic w_cp_burst_rd_en;
  logic w_cp_burst_open;
  logic w_cp_burst_rec_done;
  logic w_cp_cpu_valid;
  logic w_cp_cpu_pop;
  logic w_cp_stage_wr_en;
  logic [1:0] w_cp_stage_idx;
  logic w_cp_stage_commit;
  logic [2:0] w_cp_stage_count;
  logic w_cp_cmp_clear;
  logic w_cp_cmp_beat_en;
  logic [1:0] w_cp_cmp_beat_idx;
  logic w_cp_upd_valid;
  logic [2:0] w_cp_upd_count;
  logic w_cp_upd_period_sel;
  logic w_cp_upd_period_zero;
  logic w_cp_upd_psc_sel;
  logic w_cp_upd_psc_zero;
  logic [7:0] w_cp_ovf_event;
  logic w_cp_cap_wait_event;
  logic w_cp_cmp_ovf_event;
  logic w_cp_dma_err_event;
  logic [31:0] w_cp_cap_lvl;
  logic [11:0] w_cp_dma_lvl;
  logic [5:0] w_cp_dma_sts;
  logic [53:0] w_cp_stream_beat;
  logic [31:0] w_unused_prdata;
  logic [LPARA_REC_W-1:0] w_unused_stage_data;

  // Comparator inputs and results
  logic [LPARA_APB_W-1:0] w_apb_main;
  logic [LPARA_APB_W-1:0] w_apb_dly;
  logic [LPARA_APB_W-1:0] w_apb_copy;
  logic [LPARA_FIFO_W-1:0] w_fifo_main;
  logic [LPARA_FIFO_W-1:0] w_fifo_dly;
  logic [LPARA_FIFO_W-1:0] w_fifo_copy;
  logic [LPARA_DMA_W-1:0] w_dma_main;
  logic [LPARA_DMA_W-1:0] w_dma_dly;
  logic [LPARA_DMA_W-1:0] w_dma_copy;
  logic [LPARA_STRM_W-1:0] w_strm_main;
  logic [LPARA_STRM_W-1:0] w_strm_dly;
  logic [LPARA_STRM_W-1:0] w_strm_copy;
  logic [3:0] w_mismatch;

  // The copy leaves reset two clocks after the main logic. The comparators start two clocks later,
  // when the delayed main outputs belong to the time after reset.
  logic reg_rst_n_first;
  logic reg_rst_n_copy;
  logic reg_cmp_en_first;
  logic reg_cmp_en;
  // The copy leaves reset two clocks after the main logic
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_rst_copy
    if (!i_rst_n_timer) begin
      reg_rst_n_first <= 1'b0;
      reg_rst_n_copy  <= 1'b0;
    end else begin
      reg_rst_n_first <= 1'b1;
      reg_rst_n_copy  <= reg_rst_n_first;
    end
  end
  // The compare starts when both have run
  always_ff @(posedge i_clk_timer, negedge reg_rst_n_copy) begin : p_ff_cmp_en
    if (!reg_rst_n_copy) begin
      reg_cmp_en_first <= 1'b0;
      reg_cmp_en       <= 1'b0;
    end else begin
      reg_cmp_en_first <= 1'b1;
      reg_cmp_en       <= reg_cmp_en_first;
    end
  end

  // Every input reaches the copy two clocks later.
  assign w_in = {i_psel, i_penable, i_pwrite, i_paddr, i_pwdata, i_pstrb, i_csr_pready,
                 i_csr_pslverr, i_dma_cfg, i_cap_pop, i_cap_event, i_commit_event,
                 i_dma_cap_ack, i_dma_cmp_ack, i_stage_kind};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_IN_W)
  ) u_dly_in (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_in),
    .o_data        (w_in_dly)
  );
  // Delayed inputs of the copy
  assign {w_dly_psel, w_dly_penable, w_dly_pwrite, w_dly_paddr, w_dly_pwdata, w_dly_pstrb,
          w_dly_csr_pready, w_dly_csr_pslverr, w_dly_dma_cfg, w_dly_cap_pop, w_dly_cap_event,
          w_dly_commit_event, w_dly_dma_cap_ack, w_dly_dma_cmp_ack, w_dly_stage_kind} = w_in_dly;

  // Copy of the control logic for one clock, so without the synchronizers of the stream bridge
  m_vlsit_timer_ctrl #(
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH),
    .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
    .PARA_ASYNC         (32'd0),
    .PARA_REC_CHECK     (32'd1)
  ) u_ctrl_copy (
    .i_clk_apb         (i_clk_timer),
    .i_rst_n_apb       (reg_rst_n_copy),
    .i_clk_timer       (i_clk_timer),
    .i_rst_n_timer     (reg_rst_n_copy),
    .i_psel            (w_dly_psel),
    .i_penable         (w_dly_penable),
    .i_pwrite          (w_dly_pwrite),
    .i_paddr           (w_dly_paddr),
    .i_pwdata          (w_dly_pwdata),
    .i_pstrb           (w_dly_pstrb),
    .o_pready          (w_cp_pready),
    .o_pslverr         (w_cp_pslverr),
    .o_prdata          (w_unused_prdata),
    .o_csr_psel        (w_cp_csr_psel),
    .i_csr_pready      (w_dly_csr_pready),
    .i_csr_pslverr     (w_dly_csr_pslverr),
    .i_csr_prdata      (32'd0),
    .i_dma_cfg         (w_dly_dma_cfg),
    .i_cap_pop         (w_dly_cap_pop),
    .o_cap_clr_done    (w_cp_cap_clr_done),
    .o_cmp_clr_done    (w_cp_cmp_clr_done),
    .i_cap_event       (w_dly_cap_event),
    .i_commit_event    (w_dly_commit_event),
    .o_dma_cap_req     (w_cp_dma_cap_req),
    .i_dma_cap_ack     (w_dly_dma_cap_ack),
    .o_dma_cmp_req     (w_cp_dma_cmp_req),
    .i_dma_cmp_ack     (w_dly_dma_cmp_ack),
    .o_ch_wr_en        (w_cp_ch_wr_en),
    .o_ch_wr_addr      (w_cp_ch_wr_addr),
    .o_ch_rd_addr      (w_cp_ch_rd_addr),
    .o_ch_sel          (w_cp_ch_sel),
    .o_queue_wr_en     (w_cp_queue_wr_en),
    .o_queue_wr_addr   (w_cp_queue_wr_addr),
    .o_queue_rd_addr   (w_cp_queue_rd_addr),
    .o_cap_flush       (w_cp_cap_flush),
    .o_cap_flush_busy  (w_cp_cap_flush_busy),
    .o_burst_wr_en     (w_cp_burst_wr_en),
    .o_burst_wr_idx    (w_cp_burst_wr_idx),
    .o_burst_rd_idx    (w_cp_burst_rd_idx),
    .o_burst_rd_beat   (w_cp_burst_rd_beat),
    .o_burst_rd_en     (w_cp_burst_rd_en),
    .o_burst_open      (w_cp_burst_open),
    .o_burst_rec_done  (w_cp_burst_rec_done),
    .i_stream_rdata    (32'd0),
    .o_cpu_valid       (w_cp_cpu_valid),
    .o_cpu_pop         (w_cp_cpu_pop),
    .o_stage_data      (w_unused_stage_data),
    .o_stage_wr_en     (w_cp_stage_wr_en),
    .o_stage_idx       (w_cp_stage_idx),
    .o_stage_commit    (w_cp_stage_commit),
    .o_stage_count     (w_cp_stage_count),
    .o_cmp_clear       (w_cp_cmp_clear),
    .o_cmp_beat_en     (w_cp_cmp_beat_en),
    .o_cmp_beat_idx    (w_cp_cmp_beat_idx),
    .i_stage_kind      (w_dly_stage_kind),
    .o_upd_valid       (w_cp_upd_valid),
    .o_upd_count       (w_cp_upd_count),
    .o_upd_period_sel  (w_cp_upd_period_sel),
    .o_upd_period_zero (w_cp_upd_period_zero),
    .o_upd_psc_sel     (w_cp_upd_psc_sel),
    .o_upd_psc_zero    (w_cp_upd_psc_zero),
    .o_ovf_event       (w_cp_ovf_event),
    .o_cap_wait_event  (w_cp_cap_wait_event),
    .o_cmp_ovf_event   (w_cp_cmp_ovf_event),
    .o_dma_err_event   (w_cp_dma_err_event),
    .o_cap_lvl         (w_cp_cap_lvl),
    .o_dma_lvl         (w_cp_dma_lvl),
    .o_dma_sts         (w_cp_dma_sts),
    .o_stream_beat     (w_cp_stream_beat)
  );

  // Group 0: APB decode and response; the read data has its own code (SM-06)
  assign w_apb_main = {i_main_csr_psel, i_main_pready, i_main_pslverr};
  assign w_apb_copy = {w_cp_csr_psel, w_cp_pready, w_cp_pslverr};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_APB_W)
  ) u_dly_apb (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_apb_main),
    .o_data        (w_apb_dly)
  );
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_APB_W)
  ) u_cmp_apb (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en),
    .i_inject      (i_inj & (i_inj_idx == 7'd0)),
    .i_main        (w_apb_dly),
    .i_copy        (w_apb_copy),
    .o_mismatch    (w_mismatch[0])
  );

  // Group 1: FIFO control and arbiter
  assign w_fifo_main = {i_main_ch_wr_en, i_main_ch_wr_addr, i_main_ch_rd_addr, i_main_ch_sel,
            i_main_queue_wr_en, i_main_queue_wr_addr, i_main_queue_rd_addr,
            i_main_cap_flush_busy, i_main_cpu_valid, i_main_cpu_pop, i_main_ovf_event,
            i_main_cap_wait_event, i_main_cap_lvl};
  // Group 1 of the copy: FIFO control and arbiter
  assign w_fifo_copy = {w_cp_ch_wr_en, w_cp_ch_wr_addr, w_cp_ch_rd_addr, w_cp_ch_sel, w_cp_queue_wr_en,
            w_cp_queue_wr_addr, w_cp_queue_rd_addr, w_cp_cap_flush_busy, w_cp_cpu_valid,
            w_cp_cpu_pop, w_cp_ovf_event, w_cp_cap_wait_event, w_cp_cap_lvl};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_FIFO_W)
  ) u_dly_fifo (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_fifo_main),
    .o_data        (w_fifo_dly)
  );
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_FIFO_W)
  ) u_cmp_fifo (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en),
    .i_inject      (i_inj & (i_inj_idx == 7'd1)),
    .i_main        (w_fifo_dly),
    .i_copy        (w_fifo_copy),
    .o_mismatch    (w_mismatch[1])
  );

  // Group 2: DMA control; the staged data has its own code (SM-03)
  assign w_dma_main = {i_main_cap_clr_done, i_main_cmp_clr_done, i_main_dma_cap_req, i_main_dma_cmp_req,
            i_main_cap_flush, i_main_burst_wr_en, i_main_burst_wr_idx, i_main_burst_rd_idx,
            i_main_burst_open, i_main_burst_rec_done, i_main_stage_wr_en, i_main_stage_idx,
            i_main_stage_commit, i_main_stage_count, i_main_cmp_clear, i_main_upd_valid,
            i_main_upd_count, i_main_upd_period_sel, i_main_upd_period_zero,
            i_main_upd_psc_sel, i_main_upd_psc_zero, i_main_cmp_ovf_event,
            i_main_dma_err_event, i_main_dma_lvl, i_main_dma_sts};
  // Group 2 of the copy: DMA control
  assign w_dma_copy = {w_cp_cap_clr_done, w_cp_cmp_clr_done, w_cp_dma_cap_req, w_cp_dma_cmp_req,
            w_cp_cap_flush, w_cp_burst_wr_en, w_cp_burst_wr_idx, w_cp_burst_rd_idx,
            w_cp_burst_open, w_cp_burst_rec_done, w_cp_stage_wr_en, w_cp_stage_idx,
            w_cp_stage_commit, w_cp_stage_count, w_cp_cmp_clear, w_cp_upd_valid,
            w_cp_upd_count, w_cp_upd_period_sel, w_cp_upd_period_zero, w_cp_upd_psc_sel,
            w_cp_upd_psc_zero, w_cp_cmp_ovf_event, w_cp_dma_err_event, w_cp_dma_lvl,
            w_cp_dma_sts};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_DMA_W)
  ) u_dly_dma (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_dma_main),
    .o_data        (w_dma_dly)
  );
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_DMA_W)
  ) u_cmp_dma (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en),
    .i_inject      (i_inj & (i_inj_idx == 7'd2)),
    .i_main        (w_dma_dly),
    .i_copy        (w_dma_copy),
    .o_mismatch    (w_mismatch[2])
  );

  // Group 3: stream bridge
  assign w_strm_main = {i_main_stream_beat, i_main_burst_rd_en, i_main_burst_rd_beat, i_main_cmp_beat_en,
            i_main_cmp_beat_idx};
  // Group 3 of the copy: stream bridge
  assign w_strm_copy = {w_cp_stream_beat, w_cp_burst_rd_en, w_cp_burst_rd_beat, w_cp_cmp_beat_en,
            w_cp_cmp_beat_idx};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_STRM_W)
  ) u_dly_strm (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_strm_main),
    .o_data        (w_strm_dly)
  );
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_STRM_W)
  ) u_cmp_strm (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en),
    .i_inject      (i_inj & (i_inj_idx == 7'd3)),
    .i_main        (w_strm_dly),
    .i_copy        (w_strm_copy),
    .o_mismatch    (w_mismatch[3])
  );

  // Result of all groups. An injected error acts for one clock.
  assign o_alarm    = (|w_mismatch);
  assign o_inj_done = i_inj;

endmodule
