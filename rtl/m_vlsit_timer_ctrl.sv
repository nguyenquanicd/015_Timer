/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Control logic of the Timer IP: APB decode, channel FIFO and queue control,
 *                capture arbiter, stream bridge and DMA control. The ASIL D build runs a copy
 *                of this module in lockstep (SM-04, REQ-SAFE-002). Storage, registers and data
 *                selection are outside.
 */
`timescale 1ns/1ps

module m_vlsit_timer_ctrl #(
  // Parameter Description: width of the shared counter and counter-derived timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  // Parameter Description: number of output channels addressed by compare/update tags.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_OUTPUT_COUNT = 32'd4,
  // Parameter Description: selects same-clock or unrelated APB and Timer clocks.
  // Parameter values: 0 (same net) or 1 (asynchronous); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASYNC = 32'd0,
  // Parameter Description: 1 when the capture records are checked before they are read (SM-03).
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_REC_CHECK = 32'd0,
  localparam logic [31:0] LPARA_REC_W = PARA_COUNTER_WIDTH + 32'd32,
  localparam logic [31:0] LPARA_ADDR_CAPTURE_STREAM = 32'h0200,
  localparam logic [31:0] LPARA_ADDR_COMPARE_STREAM = 32'h0204
) (
  // Clocks and synchronized resets
  input  wire                    i_clk_apb,
  input  wire                    i_rst_n_apb,
  input  wire                    i_clk_timer,
  input  wire                    i_rst_n_timer,

  // APB access and its response
  input  wire                    i_psel,
  input  wire                    i_penable,
  input  wire                    i_pwrite,
  input  wire  [15:0]            i_paddr,
  input  wire  [31:0]            i_pwdata,
  input  wire  [3:0]             i_pstrb,
  output logic                   o_pready,
  output logic                   o_pslverr,
  output logic [31:0]            o_prdata,

  // Register block: select and response
  output logic                   o_csr_psel,
  input  wire                    i_csr_pready,
  input  wire                    i_csr_pslverr,
  input  wire  [31:0]            i_csr_prdata,

  // Fields of tmr_dma_cfg, software pop, and the clear acknowledges
  input  wire  [7:0]             i_dma_cfg,
  input  wire                    i_cap_pop,
  output logic                   o_cap_clr_done,
  output logic                   o_cmp_clr_done,

  // Capture events and the event that applies pending values
  input  wire  [7:0]             i_cap_event,
  input  wire                    i_commit_event,

  // DMA handshakes, 4-phase level
  output logic                   o_dma_cap_req,
  input  wire                    i_dma_cap_ack,
  output logic                   o_dma_cmp_req,
  input  wire                    i_dma_cmp_ack,

  // Control of the channel FIFO storage and of the shared queue storage
  output logic [7:0]             o_ch_wr_en,
  output logic [7:0][1:0]        o_ch_wr_addr,
  output logic [7:0][1:0]        o_ch_rd_addr,
  output logic [2:0]             o_ch_sel,
  output logic                   o_queue_wr_en,
  output logic [1:0]             o_queue_wr_addr,
  output logic [1:0]             o_queue_rd_addr,
  output logic                   o_cap_flush,
  output logic [7:0]             o_cap_flush_busy,

  // Reserved capture burst and stream read
  output logic                   o_burst_wr_en,
  output logic [1:0]             o_burst_wr_idx,
  output logic [1:0]             o_burst_rd_idx,
  output logic [1:0]             o_burst_rd_beat,
  output logic                   o_burst_rd_en,
  output logic                   o_burst_open,
  output logic                   o_burst_rec_done,
  input  wire  [31:0]            i_stream_rdata,

  // Software view of the queue head
  output logic                   o_cpu_valid,
  output logic                   o_cpu_pop,

  // Compare/update staging area and committed batch
  output logic [LPARA_REC_W-1:0] o_stage_data,
  output logic                   o_stage_wr_en,
  output logic [1:0]             o_stage_idx,
  output logic                   o_stage_commit,
  output logic [2:0]             o_stage_count,
  output logic                   o_cmp_clear,
  output logic                   o_cmp_beat_en,
  output logic [1:0]             o_cmp_beat_idx,
  input  wire  [3:0][1:0]        i_stage_kind,
  output logic                   o_upd_valid,
  output logic [2:0]             o_upd_count,
  output logic                   o_upd_period_sel,
  output logic                   o_upd_period_zero,
  output logic                   o_upd_psc_sel,
  output logic                   o_upd_psc_zero,

  // Events for the raw interrupt flags
  output logic [7:0]             o_ovf_event,
  output logic                   o_cap_wait_event,
  output logic                   o_cmp_ovf_event,
  output logic                   o_dma_err_event,

  // Status values: channel levels, tmr_dma_lvl, tmr_dma_sts, and the beat of the stream bridge
  output logic [31:0]            o_cap_lvl,
  output logic [11:0]            o_dma_lvl,
  output logic [5:0]             o_dma_sts,
  output logic [53:0]            o_stream_beat
);

  // Stream port decode and bridge
  logic w_stream_sel;
  logic w_stream_addr_hit;
  logic w_resp_stream;
  logic w_stream_pready;
  logic w_stream_pslverr;
  logic [31:0] w_stream_prdata;
  logic w_stream_req;
  logic w_stream_write;
  logic [15:0] w_stream_addr;
  logic w_stream_cap_sel;
  logic w_stream_cmp_sel;
  logic w_payload_load;
  logic [31:0] w_stream_wdata;
  logic [3:0] w_stream_wstrb;
  logic w_stream_ready;
  logic w_stream_error;

  // Channel FIFO and queue state
  logic [7:0] w_unused_ch_valid;
  logic [7:0] w_unused_ch_full;
  logic [7:0][2:0] w_ch_level;
  logic [7:0] w_ch_one;
  logic [7:0] w_ch_two;
  logic w_queue_valid;
  logic w_queue_full;
  logic [2:0] w_queue_level;
  logic w_queue_busy;
  logic w_unused_queue_ovf;
  logic w_flush_busy;
  logic w_burst_pop;

  // Arbiter
  logic [7:0] w_arb_ready_hold;
  logic [7:0] w_arb_ready_move;
  logic [2:0] w_arb_sel_hold;
  logic [2:0] w_arb_sel_move;
  logic w_arb_found_hold;
  logic w_arb_found_move;
  logic [2:0] w_arb_after_sel;
  logic w_arb_clear;
  logic w_arb_move;
  logic [7:0] w_arb_pop;
  logic reg_arb_valid;
  logic [2:0] reg_arb_sel;
  logic [2:0] reg_arb_rr_pointer;
  logic w_cap_wait;
  logic reg_cap_wait_prev;

  // APB decode: the two stream ports belong to the DMA, all other addresses to the register block.
  assign w_stream_addr_hit = (i_paddr == LPARA_ADDR_CAPTURE_STREAM[15:0]) |
                             (i_paddr == LPARA_ADDR_COMPARE_STREAM[15:0]);
  // Stream port selected by an open access
  assign w_stream_sel      = i_psel & w_stream_addr_hit;
  // Register accesses go to the register block
  assign o_csr_psel   = i_psel & ~w_stream_sel;
  // In a safety build the bus check uses the response only in an open access, so the selection
  // does not need PSEL; this keeps the code check out of the response path.
  assign w_resp_stream = w_stream_addr_hit & (i_psel | (PARA_REC_CHECK == 32'd1));
  // The payload flops can load a request that the code check refuses; it is never started.
  assign w_payload_load = w_resp_stream & ~i_penable;
  // Response of the selected target
  assign o_pready     = w_resp_stream ? w_stream_pready : i_csr_pready;
  assign o_pslverr    = w_resp_stream ? w_stream_pslverr : i_csr_pslverr;
  assign o_prdata     = w_resp_stream ? w_stream_prdata : i_csr_prdata;

  // One FIFO control for each channel keeps the four oldest timestamps. A new edge can come in the
  // clock after a read, so these FIFOs need the exact full flag.
  generate
    for (genvar gen_ch = 0; gen_ch < 8; gen_ch++) begin : gen_ch_fifo
      m_vlsit_timer_fifo_ctrl #(
        .PARA_FULL_EXACT (32'd1)
      ) u_ch_fifo_ctrl (
        .i_clk_timer      (i_clk_timer),
        .i_rst_n_timer    (i_rst_n_timer),
        .i_push           (i_cap_event[gen_ch]),
        .i_pop            (w_arb_pop[gen_ch]),
        .o_valid          (w_unused_ch_valid[gen_ch]),
        .o_full           (w_unused_ch_full[gen_ch]),
        .o_level          (w_ch_level[gen_ch]),
        .o_overflow_event (o_ovf_event[gen_ch]),
        .i_flush_clear    (o_cap_flush),
        .o_flush_busy     (o_cap_flush_busy[gen_ch]),
        .o_mem_wr_en      (o_ch_wr_en[gen_ch]),
        .o_mem_wr_addr    (o_ch_wr_addr[gen_ch]),
        .o_mem_rd_addr    (o_ch_rd_addr[gen_ch])
      );
      // FIFO levels, four bits for each channel
      assign o_cap_lvl[gen_ch*4 +: 4] = {1'b0, w_ch_level[gen_ch]};

      // One or more, and two or more, records are stored.
      assign w_ch_one[gen_ch] = (|w_ch_level[gen_ch]);
      assign w_ch_two[gen_ch] = (|w_ch_level[gen_ch][2:1]);
    end
  endgenerate

  // Round-robin arbitration in two steps: one clock chooses a source FIFO, the next moves its
  // head to the shared capture queue. The choice is made again in every clock, also while the
  // queue is full. It uses the FIFO level, which rises one clock before the FIFO output is valid,
  // so the choice step adds no latency. Two searches run in parallel: one for a clock that moves
  // no record, one for a clock that moves the chosen head, where that FIFO needs one more record.
  always_comb begin : p_com_arb_ready
    w_arb_ready_hold = '0;
    w_arb_ready_move = '0;
    for (int idx = 0; idx < 8; idx++) begin
      w_arb_ready_hold[idx] = w_ch_one[idx];
      w_arb_ready_move[idx] = (idx[2:0] == reg_arb_sel) ? w_ch_two[idx] : w_ch_one[idx];
    end
  end
  m_vlsit_timer_rr_search u_arb_search_hold (
    .i_ready (w_arb_ready_hold),
    .i_start (reg_arb_rr_pointer),
    .o_found (w_arb_found_hold),
    .o_sel   (w_arb_sel_hold)
  );
  m_vlsit_timer_rr_search u_arb_search_move (
    .i_ready (w_arb_ready_move),
    .i_start (w_arb_after_sel),
    .o_found (w_arb_found_move),
    .o_sel   (w_arb_sel_move)
  );

  // The chosen FIFO is read when the shared queue has room. A DMA clear empties the source FIFOs,
  // so an earlier choice is no longer valid.
  assign w_arb_after_sel = reg_arb_sel + 1'b1;
  assign w_flush_busy    = (|o_cap_flush_busy) | w_queue_busy;
  assign w_arb_clear     = o_cap_flush | w_flush_busy;
  assign w_arb_move      = reg_arb_valid & ~w_queue_full;
  assign w_arb_pop       = {7'd0, w_arb_move} << reg_arb_sel;
  assign o_ch_sel        = reg_arb_sel;

  // Registered choice and the start point of the next search. The queue state only selects between
  // the two finished searches.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_arbiter
    if (!i_rst_n_timer) begin
      reg_arb_valid      <= 1'b0;
      reg_arb_sel        <= '0;
      reg_arb_rr_pointer <= '0;
    end else begin
      reg_arb_valid      <= (w_arb_move ? w_arb_found_move : w_arb_found_hold) & ~w_arb_clear;
      reg_arb_sel        <= w_arb_move ? w_arb_sel_move : w_arb_sel_hold;
      reg_arb_rr_pointer <= w_arb_move ? w_arb_after_sel : reg_arb_rr_pointer;
    end
  end

  // Shared capture queue. A record that waits for room is not lost, so the later flag is enough.
  m_vlsit_timer_fifo_ctrl #(
    .PARA_FULL_EXACT (32'd0)
  ) u_queue_ctrl (
    .i_clk_timer      (i_clk_timer),
    .i_rst_n_timer    (i_rst_n_timer),
    .i_push           (w_arb_move),
    .i_pop            (w_burst_pop | o_cpu_pop),
    .o_valid          (w_queue_valid),
    .o_full           (w_queue_full),
    .o_level          (w_queue_level),
    .o_overflow_event (w_unused_queue_ovf),
    .i_flush_clear    (o_cap_flush),
    .o_flush_busy     (w_queue_busy),
    .o_mem_wr_en      (o_queue_wr_en),
    .o_mem_wr_addr    (o_queue_wr_addr),
    .o_mem_rd_addr    (o_queue_rd_addr)
  );

  // Software reads the oldest record while capture DMA is off and no DMA burst holds records.
  assign o_cpu_valid = w_queue_valid & ~i_dma_cfg[6] & ~o_dma_sts[1];
  assign o_cpu_pop   = i_cap_pop & o_cpu_valid;

  // The wait event reports that a record starts to wait in its channel FIFO because the shared
  // queue is full. No timestamp is lost at this point.
  assign w_cap_wait       = reg_arb_valid & w_queue_full & ~w_queue_busy;
  assign o_cap_wait_event = w_cap_wait & ~reg_cap_wait_prev;
  // Previous state of the waiting records, for one event at the start
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_wait
    if (!i_rst_n_timer)
      reg_cap_wait_prev <= 1'b0;
    else
      reg_cap_wait_prev <= w_cap_wait;
  end

  // APB stream bridge: returns wait states until each timer-domain beat completes.
  m_vlsit_timer_apb_stream #(
    .PARA_ASYNC (PARA_ASYNC)
  ) u_apb_stream_bridge (
    .i_clk_apb        (i_clk_apb),
    .i_rst_n_apb      (i_rst_n_apb),
    .i_psel_apb       (i_psel),
    .i_penable_apb    (i_penable),
    .i_pwrite_apb     (i_pwrite),
    .i_paddr_apb      (i_paddr),
    .i_pwdata_apb     (i_pwdata),
    .i_pstrb_apb      (i_pstrb),
    .i_stream_sel_apb (w_stream_sel),
    .i_payload_load_apb (w_payload_load),
    .o_pready_apb     (w_stream_pready),
    .o_prdata_apb     (w_stream_prdata),
    .o_pslverr_apb    (w_stream_pslverr),
    .i_clk_timer      (i_clk_timer),
    .i_rst_n_timer    (i_rst_n_timer),
    .o_req_timer      (w_stream_req),
    .o_write_timer    (w_stream_write),
    .o_addr_timer     (w_stream_addr),
    .o_cap_sel_timer  (w_stream_cap_sel),
    .o_cmp_sel_timer  (w_stream_cmp_sel),
    .o_wdata_timer    (w_stream_wdata),
    .o_wstrb_timer    (w_stream_wstrb),
    .i_ready_timer    (w_stream_ready),
    .i_rdata_timer    (i_stream_rdata),
    .i_error_timer    (w_stream_error)
  );
  // Stream beat for the lockstep compare
  assign o_stream_beat = {w_stream_req, w_stream_write, w_stream_addr, w_stream_wdata,
                          w_stream_wstrb};

  // Capture and compare/update DMA: one 4-phase req/ack pair each, over shared APB record windows.
  m_vlsit_timer_dma #(
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH),
    .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
    .PARA_REC_CHECK     (PARA_REC_CHECK)
  ) u_timer_dma (
    .i_clk_timer            (i_clk_timer),
    .i_rst_n_timer          (i_rst_n_timer),
    .i_cap_valid            (w_queue_valid),
    .i_cap_level            (w_queue_level),
    .i_cap_flush_busy       (w_flush_busy),
    .o_cap_pop              (w_burst_pop),
    .o_cap_flush_clear      (o_cap_flush),
    .o_cap_copy_idx         (o_burst_wr_idx),
    .o_cap_rd_idx           (o_burst_rd_idx),
    .o_cap_rd_beat          (o_burst_rd_beat),
    .o_cap_rd_en            (o_burst_rd_en),
    .o_cap_rec_open         (o_burst_open),
    .o_cap_rec_done         (o_burst_rec_done),
    .o_cmp_record           (o_stage_data),
    .o_cmp_stage_wr         (o_stage_wr_en),
    .o_cmp_stage_idx        (o_stage_idx),
    .o_cmp_commit           (o_stage_commit),
    .o_cmp_expected         (o_stage_count),
    .o_cmp_clear            (o_cmp_clear),
    .o_cmp_beat_en          (o_cmp_beat_en),
    .o_cmp_beat_idx         (o_cmp_beat_idx),
    .i_cmp_stage_kind       (i_stage_kind),
    .i_cap_en               (i_dma_cfg[6]),
    .i_cmp_en               (i_dma_cfg[7]),
    .i_cap_record_cfg       (i_dma_cfg[1:0]),
    .i_cmp_record_cfg       (i_dma_cfg[3:2]),
    .i_update_event         (i_commit_event),
    .o_dma_cap_req          (o_dma_cap_req),
    .i_dma_cap_ack          (i_dma_cap_ack),
    .o_dma_cmp_req          (o_dma_cmp_req),
    .i_dma_cmp_ack          (i_dma_cmp_ack),
    .i_cap_clr              (i_dma_cfg[4]),
    .i_cmp_clr              (i_dma_cfg[5]),
    .o_cap_clr_done         (o_cap_clr_done),
    .o_cmp_clr_done         (o_cmp_clr_done),
    .i_stream_req           (w_stream_req),
    .i_stream_write         (w_stream_write),
    .i_stream_cap_sel       (w_stream_cap_sel),
    .i_stream_cmp_sel       (w_stream_cmp_sel),
    .i_stream_wdata         (w_stream_wdata),
    .i_stream_wstrb         (w_stream_wstrb),
    .o_stream_ready         (w_stream_ready),
    .o_stream_error         (w_stream_error),
    .o_update_batch_valid   (o_upd_valid),
    .o_update_batch_count   (o_upd_count),
    .o_update_period_sel    (o_upd_period_sel),
    .o_update_period_zero   (o_upd_period_zero),
    .o_update_prescale_sel  (o_upd_psc_sel),
    .o_update_prescale_zero (o_upd_psc_zero),
    .o_dma_error_event      (o_dma_err_event),
    .o_cmp_overflow_event   (o_cmp_ovf_event),
    .o_cap_queue_level      (o_dma_lvl[2:0]),
    .o_cmp_queue_level      (o_dma_lvl[5:3]),
    .o_cap_reserved_count   (o_dma_lvl[8:6]),
    .o_cmp_reserved_count   (o_dma_lvl[11:9]),
    .o_cap_req_status       (o_dma_sts[0]),
    .o_cap_burst_status     (o_dma_sts[1]),
    .o_cap_clr_status       (o_dma_sts[2]),
    .o_cmp_req_status       (o_dma_sts[3]),
    .o_cmp_burst_status     (o_dma_sts[4]),
    .o_cmp_clr_status       (o_dma_sts[5])
  );
  // A record leaves the queue and enters the burst in the same clock
  assign o_burst_wr_en = w_burst_pop;

endmodule
