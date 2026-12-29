/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-29
 * Description  : Configurable shared-counter timer integrating APB CSR, capture, compare/PWM,
 *                PWM-input, one-pulse, timeout, interrupt, and req/ack DMA stream functions.
 *                PARA_ASIL_TARGET adds the safety mechanisms of spec section 18 (DEC-047 to
 *                DEC-053); with 0 the outputs are those of v0.22 in every clock.
 */
`timescale 1ns/1ps

module m_vlsit_timer #(
  // Parameter Description: number of capture input pins and the width of i_capture_ch.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_CAPTURE_COUNT = 32'd4,
  // Parameter Description: number of compare/PWM output pins and the width of o_timer_ch.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_OUTPUT_COUNT = 32'd4,
  // Parameter Description: width of the shared counter and counter-derived timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  // Parameter Description: selects same-clock or unrelated APB and Timer clocks.
  // Parameter values: 0 (same net) or 1 (asynchronous); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASYNC = 32'd0,
  // Parameter Description: selects the safety mechanisms; 1 and 2 need PARA_ASYNC 0.
  // Parameter values: 0 (none), 1 (ASIL B set) or 2 (ASIL D set); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASIL_TARGET = 32'd0,
  localparam logic [31:0] LPARA_SAFE = (PARA_ASIL_TARGET == 32'd0) ? 32'd0 : 32'd1,
  localparam logic [31:0] LPARA_CHANNEL_COUNT = (PARA_CAPTURE_COUNT > PARA_OUTPUT_COUNT) ?
                                                PARA_CAPTURE_COUNT : PARA_OUTPUT_COUNT,
  localparam logic [31:0] LPARA_CFG_CNT = 32'd69,
  localparam logic [31:0] LPARA_STS_CNT = 32'd38,
  localparam logic [31:0] LPARA_CH_W = PARA_COUNTER_WIDTH + 32'd1,
  localparam logic [31:0] LPARA_REC_W = PARA_COUNTER_WIDTH + 32'd32
) (
  // Clock and reset
  input  wire                           i_clk_apb,
  input  wire                           i_clk_timer,
  input  wire                           i_rst_n_apb,
  input  wire                           i_rst_n_timer,

  // APB4 programming interface
  input  wire                           i_psel_apb,
  input  wire                           i_penable_apb,
  input  wire                           i_pwrite_apb,
  input  wire  [15:0]                   i_paddr_apb,
  input  wire  [31:0]                   i_pwdata_apb,
  input  wire  [3:0]                    i_pstrb_apb,
  input  wire  [2:0]                    i_pprot_apb,
  output logic                          o_pready_apb,
  output logic [31:0]                   o_prdata_apb,
  output logic                          o_pslverr_apb,

  // Bus codes of the safety builds: address and control, write data, read data and PSLVERR
  input  wire  [7:0]                    i_apb_a_code,
  input  wire  [7:0]                    i_apb_w_code,
  output logic [7:0]                    o_apb_r_code,

  // Debug halt: stops the tick while tmr_ctrl.dbg_en is 1; asynchronous input
  input  wire                           i_dbg_halt,

  // Capture inputs and timer channel outputs
  input  wire  [PARA_CAPTURE_COUNT-1:0] i_capture_ch,
  output logic [PARA_OUTPUT_COUNT-1:0]  o_timer_ch,

  // Capture DMA req/ack and compare/update DMA req/ack (4-phase level, synchronous to i_clk_timer)
  output logic                          o_dma_cap_req,
  input  wire                           i_dma_cap_ack,
  output logic                          o_dma_cmp_req,
  input  wire                           i_dma_cmp_ack,

  // Timer interrupt output
  output logic                          o_irq_timer,

  // Safety alarm rails with opposite levels
  output logic                          o_safety_alarm_p,
  output logic                          o_safety_alarm_n,

  // Outputs for the clock monitor and the reset monitor outside of the IP
  output logic                          o_clk_timer_mon,
  output logic                          o_rst_n_apb_mon,
  output logic                          o_rst_n_timer_mon
);

  // Connections between the blocks
  logic w_int_psel;
  logic w_int_penable;
  logic w_int_pwrite;
  logic [15:0] w_int_paddr;
  logic [31:0] w_int_pwdata;
  logic [3:0] w_int_pstrb;
  logic [2:0] w_int_pprot;
  logic w_cpu_show;
  logic w_core_upd_valid;
  logic w_core_period_sel;
  logic w_core_psc_sel;
  logic w_safe_sel;
  logic [8:0] w_alm_set;
  logic w_err_clr;
  logic [1:0] w_err_sts;
  logic [3:0][63:0] w_pwm_period_word;
  logic [3:0][63:0] w_pwm_width_word;
  logic w_rst_n_apb;
  logic w_rst_n_timer;
  logic [7:0] w_capture_sync;
  logic w_dbg_halt_sync;
  logic w_csr_pready;
  logic w_csr_pslverr;
  logic [31:0] w_csr_prdata;
  logic w_reg_rd_en;
  logic [15:0] w_reg_rd_addr;
  logic w_reg_wr_en;
  logic [15:0] w_reg_wr_addr;
  logic [LPARA_CFG_CNT-1:0][31:0] w_cfg;
  logic [LPARA_STS_CNT-1:0][31:0] w_sts;
  logic [4:0] w_ctrl;
  logic [7:0] w_dma_cfg;
  logic [7:0][24:0] w_ch_cfg;
  logic [19:0] w_pi_cfg;
  logic [39:0] w_irq_en;
  logic [39:0] w_irq_inj;
  logic [PARA_COUNTER_WIDTH-1:0] w_period;
  logic [15:0] w_prescale;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_compare;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_timeout;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_opm_width;
  logic [39:0] w_raw;
  logic [7:0] w_pi_sts;
  logic [8:0] w_alm;
  logic w_cap_pop;
  logic [15:0] w_err_key;
  logic [8:0] w_err_sel;
  logic [6:0] w_err_idx;
  logic [39:0] w_raw_set;
  logic [7:0] w_pi_sts_set;
  logic [39:0] w_irq_sts;
  logic [PARA_OUTPUT_COUNT-1:0] w_timer_nxt;
  logic [PARA_COUNTER_WIDTH-1:0] w_count;
  logic [7:0] w_cap_event;
  logic [7:0] w_cap_rising;
  logic w_commit_event;
  logic [63:0] w_cnt_read;
  logic [7:0] w_opm_busy;
  logic [7:0] w_opm_armed;
  logic [3:0][PARA_COUNTER_WIDTH-1:0] w_pwm_period;
  logic [3:0][PARA_COUNTER_WIDTH-1:0] w_pwm_width;
  logic w_int_pready;
  logic w_int_pslverr;
  logic [31:0] w_int_prdata;
  logic w_csr_psel;
  logic w_cap_clr_done;
  logic w_cmp_clr_done;
  logic [7:0] w_ch_wr_en;
  logic [7:0][1:0] w_ch_wr_addr;
  logic [7:0][1:0] w_ch_rd_addr;
  logic [2:0] w_ch_sel;
  logic w_queue_wr_en;
  logic [1:0] w_queue_wr_addr;
  logic [1:0] w_queue_rd_addr;
  logic w_cap_flush;
  logic [7:0] w_cap_flush_busy;
  logic w_burst_wr_en;
  logic [1:0] w_burst_wr_idx;
  logic [1:0] w_burst_rd_idx;
  logic [1:0] w_burst_rd_beat;
  logic w_burst_rd_en;
  logic w_burst_open;
  logic w_burst_rec_done;
  logic w_cpu_valid;
  logic w_cpu_pop;
  logic [LPARA_REC_W-1:0] w_stage_data;
  logic w_stage_wr_en;
  logic [1:0] w_stage_idx;
  logic w_stage_commit;
  logic [2:0] w_stage_count;
  logic w_cmp_clear;
  logic w_cmp_beat_en;
  logic [1:0] w_cmp_beat_idx;
  logic w_upd_valid;
  logic [2:0] w_upd_count;
  logic w_upd_period_sel;
  logic w_upd_period_zero;
  logic w_upd_psc_sel;
  logic w_upd_psc_zero;
  logic [7:0] w_ovf_event;
  logic w_cap_wait_event;
  logic w_cmp_ovf_event;
  logic w_dma_err_event;
  logic [31:0] w_cap_lvl;
  logic [11:0] w_dma_lvl;
  logic [5:0] w_dma_sts;
  logic [53:0] w_stream_beat;
  logic [LPARA_CH_W-1:0] w_ch_head;
  logic [LPARA_REC_W-1:0] w_queue_head;
  logic [LPARA_REC_W-1:0] w_burst_rec;
  logic [3:0][LPARA_REC_W-1:0] w_stage;
  logic [3:0][LPARA_REC_W-1:0] w_batch;
  logic [7:0][LPARA_CH_W-1:0] w_ch_data;
  logic [LPARA_REC_W-1:0] w_queue_data;
  logic [31:0] w_stream_rdata;
  logic [5:0] w_cap_tag;
  logic [63:0] w_cap_dat;
  logic [3:0][1:0] w_stage_kind;
  logic [3:0][4:0] w_batch_tag;
  logic [3:0][PARA_COUNTER_WIDTH-1:0] w_batch_value;

  // The PWM-input results as 64-bit register words
  generate
    for (genvar gen_pair = 0; gen_pair < 4; gen_pair++) begin : gen_pwm_word
      // Results as 64-bit words for the register map
      assign w_pwm_period_word[gen_pair] = 64'(w_pwm_period[gen_pair]);
      assign w_pwm_width_word[gen_pair]  = 64'(w_pwm_width[gen_pair]);
    end
  endgenerate

  // Reset synchronizers and the monitor outputs
  m_vlsit_timer_clk_rst #(
    .PARA_ASYNC       (PARA_ASYNC),
    .PARA_ASIL_TARGET (PARA_ASIL_TARGET)
  ) u_clk_rst (
    .i_clk_apb         (i_clk_apb),
    .i_clk_timer       (i_clk_timer),
    .i_rst_n_apb       (i_rst_n_apb),
    .i_rst_n_timer     (i_rst_n_timer),
    .o_rst_n_apb       (w_rst_n_apb),
    .o_rst_n_timer     (w_rst_n_timer),
    .o_clk_timer_mon   (o_clk_timer_mon),
    .o_rst_n_apb_mon   (o_rst_n_apb_mon),
    .o_rst_n_timer_mon (o_rst_n_timer_mon)
  );

  // Synchronizers of the asynchronous inputs; an input that does not exist is 0
  m_vlsit_timer_pin_sync u_pin_sync (
    .i_clk_timer      (i_clk_timer),
    .i_rst_n_timer    (w_rst_n_timer),
    .i_capture_async  (8'(i_capture_ch)),
    .i_dbg_halt_async (i_dbg_halt),
    .o_capture_sync   (w_capture_sync),
    .o_dbg_halt_sync  (w_dbg_halt_sync)
  );

  // Register block with its words and fields
  m_vlsit_timer_csr_map #(
    .PARA_CAPTURE_COUNT (PARA_CAPTURE_COUNT),
    .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH),
    .PARA_ASYNC         (PARA_ASYNC),
    .PARA_ASIL_TARGET   (PARA_ASIL_TARGET)
  ) u_csr_map (
    .i_clk_apb      (i_clk_apb),
    .i_rst_n_apb    (w_rst_n_apb),
    .i_clk_timer    (i_clk_timer),
    .i_rst_n_timer  (w_rst_n_timer),
    .i_psel         (w_csr_psel),
    .i_penable      (w_int_penable),
    .i_pwrite       (w_int_pwrite),
    .i_paddr        (w_int_paddr),
    .i_pwdata       (w_int_pwdata),
    .i_pstrb        (w_int_pstrb),
    .i_pprot        (w_int_pprot),
    .o_pready       (w_csr_pready),
    .o_pslverr      (w_csr_pslverr),
    .o_prdata       (w_csr_prdata),
    .o_reg_rd_en    (w_reg_rd_en),
    .o_reg_rd_addr  (w_reg_rd_addr),
    .o_reg_wr_en    (w_reg_wr_en),
    .o_reg_wr_addr  (w_reg_wr_addr),
    .o_cfg          (w_cfg),
    .o_sts          (w_sts),
    .o_ctrl         (w_ctrl),
    .o_dma_cfg      (w_dma_cfg),
    .o_ch_cfg       (w_ch_cfg),
    .o_pi_cfg       (w_pi_cfg),
    .o_irq_en       (w_irq_en),
    .o_irq_inj      (w_irq_inj),
    .o_period       (w_period),
    .o_prescale     (w_prescale),
    .o_compare      (w_compare),
    .o_timeout      (w_timeout),
    .o_opm_width    (w_opm_width),
    .o_raw          (w_raw),
    .i_raw_set      (w_raw_set),
    .o_pi_sts       (w_pi_sts),
    .i_pi_sts_set   (w_pi_sts_set),
    .o_alm          (w_alm),
    .i_alm_set      (w_alm_set),
    .o_cap_pop      (w_cap_pop),
    .i_cap_clr_done (w_cap_clr_done),
    .i_cmp_clr_done (w_cmp_clr_done),
    .o_err_key      (w_err_key),
    .o_err_sel      (w_err_sel),
    .o_err_idx      (w_err_idx),
    .i_err_clr      (w_err_clr),
    .i_err_sts      (w_err_sts),
    .i_cnt          (w_cnt_read),
    .i_cap_lvl      (w_cap_lvl),
    .i_dma_lvl      (w_dma_lvl),
    .i_opm_sts      ({w_opm_armed, w_opm_busy}),
    .i_irq_sts      (w_irq_sts),
    .i_pwm_period   (w_pwm_period_word),
    .i_pwm_width    (w_pwm_width_word),
    .i_dma_sts      (w_dma_sts),
    .i_cap_tag      (w_cap_tag),
    .i_cap_dat      (w_cap_dat)
  );

  // Timing core
  m_vlsit_timer_core #(
    .PARA_CAPTURE_COUNT (PARA_CAPTURE_COUNT),
    .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
  ) u_core (
    .i_clk_timer       (i_clk_timer),
    .i_rst_n_timer     (w_rst_n_timer),
    .i_reg_wr_en       (w_reg_wr_en),
    .i_reg_wr_addr     (w_reg_wr_addr),
    .i_reg_rd_en       (w_reg_rd_en),
    .i_reg_rd_addr     (w_reg_rd_addr),
    .i_ctrl            (w_ctrl),
    .i_ch_cfg          (w_ch_cfg),
    .i_pi_cfg          (w_pi_cfg),
    .i_period          (w_period),
    .i_prescale        (w_prescale),
    .i_compare         (w_compare),
    .i_timeout         (w_timeout),
    .i_opm_width       (w_opm_width),
    .i_capture_sync    (w_capture_sync),
    .i_dbg_halt_sync   (w_dbg_halt_sync),
    .i_upd_valid       (w_core_upd_valid),
    .i_upd_count       (w_upd_count),
    .i_upd_tag         (w_batch_tag),
    .i_upd_value       (w_batch_value),
    .i_upd_period_sel  (w_core_period_sel),
    .i_upd_period_zero (w_upd_period_zero),
    .i_upd_psc_sel     (w_core_psc_sel),
    .i_upd_psc_zero    (w_upd_psc_zero),
    .i_raw             (w_raw),
    .i_irq_en          (w_irq_en),
    .i_irq_inj         (w_irq_inj),
    .i_pwm_valid       (w_pi_sts[3:0]),
    .o_raw_set         (w_raw_set),
    .o_pi_sts_set      (w_pi_sts_set),
    .o_irq_sts         (w_irq_sts),
    .o_irq_timer       (o_irq_timer),
    .i_ovf_event       (w_ovf_event),
    .i_cap_wait_event  (w_cap_wait_event),
    .i_cmp_ovf_event   (w_cmp_ovf_event),
    .i_dma_err_event   (w_dma_err_event),
    .o_timer_nxt       (w_timer_nxt),
    .o_count           (w_count),
    .o_cap_event       (w_cap_event),
    .o_cap_rising      (w_cap_rising),
    .o_commit_event    (w_commit_event),
    .o_cnt_read        (w_cnt_read),
    .o_opm_busy        (w_opm_busy),
    .o_opm_armed       (w_opm_armed),
    .o_pwm_period      (w_pwm_period),
    .o_pwm_width       (w_pwm_width)
  );

  // Control logic of the APB access, the capture path and the DMA
  m_vlsit_timer_ctrl #(
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH),
    .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
    .PARA_ASYNC         (PARA_ASYNC),
    .PARA_REC_CHECK     (LPARA_SAFE)
  ) u_ctrl (
    .i_clk_apb         (i_clk_apb),
    .i_rst_n_apb       (w_rst_n_apb),
    .i_clk_timer       (i_clk_timer),
    .i_rst_n_timer     (w_rst_n_timer),
    .i_psel            (w_int_psel),
    .i_penable         (w_int_penable),
    .i_pwrite          (w_int_pwrite),
    .i_paddr           (w_int_paddr),
    .i_pwdata          (w_int_pwdata),
    .i_pstrb           (w_int_pstrb),
    .o_pready          (w_int_pready),
    .o_pslverr         (w_int_pslverr),
    .o_prdata          (w_int_prdata),
    .o_csr_psel        (w_csr_psel),
    .i_csr_pready      (w_csr_pready),
    .i_csr_pslverr     (w_csr_pslverr),
    .i_csr_prdata      (w_csr_prdata),
    .i_dma_cfg         (w_dma_cfg),
    .i_cap_pop         (w_cap_pop),
    .o_cap_clr_done    (w_cap_clr_done),
    .o_cmp_clr_done    (w_cmp_clr_done),
    .i_cap_event       (w_cap_event),
    .i_commit_event    (w_commit_event),
    .o_dma_cap_req     (o_dma_cap_req),
    .i_dma_cap_ack     (i_dma_cap_ack),
    .o_dma_cmp_req     (o_dma_cmp_req),
    .i_dma_cmp_ack     (i_dma_cmp_ack),
    .o_ch_wr_en        (w_ch_wr_en),
    .o_ch_wr_addr      (w_ch_wr_addr),
    .o_ch_rd_addr      (w_ch_rd_addr),
    .o_ch_sel          (w_ch_sel),
    .o_queue_wr_en     (w_queue_wr_en),
    .o_queue_wr_addr   (w_queue_wr_addr),
    .o_queue_rd_addr   (w_queue_rd_addr),
    .o_cap_flush       (w_cap_flush),
    .o_cap_flush_busy  (w_cap_flush_busy),
    .o_burst_wr_en     (w_burst_wr_en),
    .o_burst_wr_idx    (w_burst_wr_idx),
    .o_burst_rd_idx    (w_burst_rd_idx),
    .o_burst_rd_beat   (w_burst_rd_beat),
    .o_burst_rd_en     (w_burst_rd_en),
    .o_burst_open      (w_burst_open),
    .o_burst_rec_done  (w_burst_rec_done),
    .i_stream_rdata    (w_stream_rdata),
    .o_cpu_valid       (w_cpu_valid),
    .o_cpu_pop         (w_cpu_pop),
    .o_stage_data      (w_stage_data),
    .o_stage_wr_en     (w_stage_wr_en),
    .o_stage_idx       (w_stage_idx),
    .o_stage_commit    (w_stage_commit),
    .o_stage_count     (w_stage_count),
    .o_cmp_clear       (w_cmp_clear),
    .o_cmp_beat_en     (w_cmp_beat_en),
    .o_cmp_beat_idx    (w_cmp_beat_idx),
    .i_stage_kind      (w_stage_kind),
    .o_upd_valid       (w_upd_valid),
    .o_upd_count       (w_upd_count),
    .o_upd_period_sel  (w_upd_period_sel),
    .o_upd_period_zero (w_upd_period_zero),
    .o_upd_psc_sel     (w_upd_psc_sel),
    .o_upd_psc_zero    (w_upd_psc_zero),
    .o_ovf_event       (w_ovf_event),
    .o_cap_wait_event  (w_cap_wait_event),
    .o_cmp_ovf_event   (w_cmp_ovf_event),
    .o_dma_err_event   (w_dma_err_event),
    .o_cap_lvl         (w_cap_lvl),
    .o_dma_lvl         (w_dma_lvl),
    .o_dma_sts         (w_dma_sts),
    .o_stream_beat     (w_stream_beat)
  );

  // Record storage and its data path
  m_vlsit_timer_rec_mem #(
    .PARA_CH_W  (LPARA_CH_W),
    .PARA_REC_W (LPARA_REC_W)
  ) u_rec_mem (
    .i_clk_timer     (i_clk_timer),
    .i_rst_n_timer   (w_rst_n_timer),
    .i_ch_data       (w_ch_data),
    .i_ch_wr_en      (w_ch_wr_en),
    .i_ch_wr_addr    (w_ch_wr_addr),
    .i_ch_rd_addr    (w_ch_rd_addr),
    .i_ch_sel        (w_ch_sel),
    .o_ch_head       (w_ch_head),
    .i_queue_data    (w_queue_data),
    .i_queue_wr_en   (w_queue_wr_en),
    .i_queue_wr_addr (w_queue_wr_addr),
    .i_queue_rd_addr (w_queue_rd_addr),
    .o_queue_head    (w_queue_head),
    .i_burst_wr_en   (w_burst_wr_en),
    .i_burst_wr_idx  (w_burst_wr_idx),
    .i_burst_rd_idx  (w_burst_rd_idx),
    .o_burst_rec     (w_burst_rec),
    .i_stage_data    (w_stage_data),
    .i_stage_wr_en   (w_stage_wr_en),
    .i_stage_idx     (w_stage_idx),
    .i_commit        (w_stage_commit),
    .i_commit_count  (w_stage_count),
    .i_clear         (w_cmp_clear),
    .o_stage         (w_stage),
    .o_batch         (w_batch)
  );

  m_vlsit_timer_rec_path #(
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
  ) u_rec_path (
    .i_count        (w_count),
    .i_cap_rising   (w_cap_rising),
    .o_ch_data      (w_ch_data),
    .i_ch_head      (w_ch_head),
    .i_ch_sel       (w_ch_sel),
    .o_queue_data   (w_queue_data),
    .i_burst_rec    (w_burst_rec),
    .i_rd_beat      (w_burst_rd_beat),
    .i_rd_en        (w_burst_rd_en),
    .o_stream_rdata (w_stream_rdata),
    .i_queue_head   (w_queue_head[PARA_COUNTER_WIDTH+4:0]),
    .i_cpu_valid    (w_cpu_show),
    .o_cap_tag      (w_cap_tag),
    .o_cap_dat      (w_cap_dat),
    .i_stage        (w_stage),
    .i_batch        (w_batch),
    .o_stage_kind   (w_stage_kind),
    .o_batch_tag    (w_batch_tag),
    .o_batch_value  (w_batch_value)
  );

  // Pin flops with the safe level selection
  m_vlsit_timer_safe_out #(
    .PARA_OUTPUT_COUNT (PARA_OUTPUT_COUNT)
  ) u_safe_out (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (w_rst_n_timer),
    .i_timer_nxt   (w_timer_nxt),
    .i_alarm       (w_safe_sel),
    .i_safe_lvl    (w_cfg[66][7:0]),
    .o_timer_ch    (o_timer_ch)
  );

  // Safety mechanisms (spec section 18). An illegal parameter value selects a module that does not
  // exist on purpose, so every tool stops with its name.
  generate
    if ((PARA_ASIL_TARGET > 32'd2) || ((PARA_ASIL_TARGET != 32'd0) && (PARA_ASYNC != 32'd0)))
    begin : gen_illegal
      m_vlsit_timer_illegal_para_asil_target u_illegal_para_asil_target ();
    end
    if (PARA_ASIL_TARGET == 32'd0) begin : gen_no_safety
      // Without safety mechanisms the bus is connected directly and the safety outputs are 0.
      assign w_int_psel        = i_psel_apb;
      assign w_int_penable     = i_penable_apb;
      assign w_int_pwrite      = i_pwrite_apb;
      assign w_int_paddr       = i_paddr_apb;
      assign w_int_pwdata      = i_pwdata_apb;
      assign w_int_pstrb       = i_pstrb_apb;
      assign w_int_pprot       = i_pprot_apb;
      assign o_pready_apb      = w_int_pready;
      assign o_prdata_apb      = w_int_prdata;
      assign o_pslverr_apb     = w_int_pslverr;
      assign o_apb_r_code      = 8'd0;
      assign w_cpu_show        = w_cpu_valid;
      assign w_core_upd_valid  = w_upd_valid;
      assign w_core_period_sel = w_upd_period_sel;
      assign w_core_psc_sel    = w_upd_psc_sel;
      assign w_safe_sel        = 1'b0;
      assign w_alm_set         = 9'd0;
      assign w_err_clr         = 1'b0;
      assign w_err_sts         = 2'd0;
      assign o_safety_alarm_p  = 1'b0;
      assign o_safety_alarm_n  = 1'b0;
      logic [$bits({
        i_apb_a_code, i_apb_w_code, w_cfg, w_sts, w_pi_sts, w_alm, w_err_key, w_err_sel, w_err_idx,
        w_cap_flush, w_cap_flush_busy, w_burst_open, w_burst_rec_done, w_cpu_pop, w_cmp_beat_en,
        w_cmp_beat_idx, w_queue_head, w_stream_beat})-1:0] w_unused_safety;
      // Signals that only the safety builds use
      assign w_unused_safety = {
        i_apb_a_code, i_apb_w_code, w_cfg, w_sts, w_pi_sts, w_alm, w_err_key, w_err_sel, w_err_idx,
        w_cap_flush, w_cap_flush_busy, w_burst_open, w_burst_rec_done, w_cpu_pop, w_cmp_beat_en,
        w_cmp_beat_idx, w_queue_head, w_stream_beat};
    end else begin : gen_safety
      logic w_reg_wr;
      logic w_reg_rd;
      logic w_apb_busy;
      logic [2:0] w_bus_done;
      logic w_bus_alarm;
      logic [7:0] w_reg_code;
      logic [7:0] w_rec_code;
      logic [LPARA_CFG_CNT-1:0][7:0] w_cfg_code;
      logic w_cfg_alarm;
      logic w_cfg_done;
      logic [7:0][7:0] w_ch_code;
      logic [7:0] w_stage_code;
      logic [7:0] w_ch_head_code;
      logic [7:0] w_queue_code;
      logic [7:0] w_burst_code;
      logic [3:0][7:0] w_stage_codes;
      logic [3:0][7:0] w_batch_codes;
      logic w_burst_bad;
      logic w_head_bad;
      logic w_rec_cap_alarm;
      logic w_rec_cmp_alarm;
      logic w_core_done;
      logic w_dcls_core_alarm;
      logic w_wdt_apb_alarm;
      logic w_wdt_dma_alarm;
      logic w_wdt_apb_done;
      logic [1:0] w_wdt_dma_done;
      logic w_ctrl_abort;
      logic [8:0] w_inj;
      logic [6:0] w_inj_idx;
      logic [1:0] w_inj_dma;
      logic [2:0] w_inj_bus;
      logic w_ctrl_done;
      logic w_dcls_ctrl_alarm;
      logic w_cap_done;
      logic w_cap_alarm;

      // The injection block gives these two requests as one line for each index.
      logic [1:0] w_unused_inj;
      // Injection requests without a use of their own
      assign w_unused_inj = w_inj[7:6];

      // Alarms in the order of the bits of tmr_alm
      assign w_alm_set = {w_cap_alarm, w_bus_alarm, w_wdt_dma_alarm, w_wdt_apb_alarm,
                          w_dcls_ctrl_alarm, w_rec_cmp_alarm, w_rec_cap_alarm, w_cfg_alarm,
                          w_dcls_core_alarm};

      // SM-06: bus codes; the access inside starts after the check
      m_vlsit_timer_bus_edc u_bus_edc (
        .i_clk_timer   (i_clk_timer),
        .i_rst_n_timer (w_rst_n_timer),
        .i_psel        (i_psel_apb),
        .i_penable     (i_penable_apb),
        .i_pwrite      (i_pwrite_apb),
        .i_paddr       (i_paddr_apb),
        .i_pwdata      (i_pwdata_apb),
        .i_pstrb       (i_pstrb_apb),
        .i_pprot       (i_pprot_apb),
        .i_a_code      (i_apb_a_code),
        .i_w_code      (i_apb_w_code),
        .o_pready      (o_pready_apb),
        .o_pslverr     (o_pslverr_apb),
        .o_prdata      (o_prdata_apb),
        .o_r_code      (o_apb_r_code),
        .o_psel        (w_int_psel),
        .o_penable     (w_int_penable),
        .o_pwrite      (w_int_pwrite),
        .o_paddr       (w_int_paddr),
        .o_pwdata      (w_int_pwdata),
        .o_pstrb       (w_int_pstrb),
        .o_pprot       (w_int_pprot),
        .i_int_pready  (w_int_pready),
        .i_int_pslverr (w_int_pslverr),
        .i_int_prdata  (w_int_prdata),
        .o_reg_wr      (w_reg_wr),
        .o_reg_rd      (w_reg_rd),
        .i_reg_code    (w_reg_code),
        .i_rec_code    (w_rec_code),
        .i_burst_bad   (w_burst_bad),
        .i_head_bad    (w_head_bad),
        .o_busy        (w_apb_busy),
        .i_wdt_abort   (w_wdt_apb_alarm),
        .i_ctrl_abort  (w_ctrl_abort),
        .i_inj         (w_inj_bus),
        .o_inj_done    (w_bus_done),
        .o_alarm       (w_bus_alarm)
      );

      m_vlsit_timer_read_code #(
        .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
      ) u_read_code (
        .i_clk_timer     (i_clk_timer),
        .i_rst_n_timer   (w_rst_n_timer),
        .i_addr          (w_int_paddr[15:2]),
        .i_rd_en         (w_reg_rd),
        .i_cfg_code      (w_cfg_code),
        .i_sts           (w_sts),
        .i_queue_head    (w_queue_head[PARA_COUNTER_WIDTH+4:0]),
        .i_cpu_valid     (w_cpu_show),
        .i_burst_rec     (w_burst_rec),
        .i_burst_rd_beat (w_burst_rd_beat),
        .o_reg_code      (w_reg_code),
        .o_rec_code      (w_rec_code)
      );

      // SM-02: register codes and the write event of the register block
      m_vlsit_timer_csr_edc #(
        .PARA_CHANNEL_COUNT (LPARA_CHANNEL_COUNT),
        .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
      ) u_csr_edc (
        .i_clk_timer   (i_clk_timer),
        .i_rst_n_timer (w_rst_n_timer),
        .i_reg_wr      (w_reg_wr),
        .i_addr        (w_int_paddr[15:2]),
        .i_wdata       (w_int_pwdata),
        .i_evt_en      (w_reg_wr_en),
        .i_evt_addr    (w_reg_wr_addr),
        .i_cfg         (w_cfg),
        .i_load_clr    (w_ctrl[3]),
        .i_cap_clr     (w_cap_clr_done),
        .i_cmp_clr     (w_cmp_clr_done),
        .i_inj         (w_inj[1]),
        .i_inj_idx     (w_inj_idx),
        .o_inj_done    (w_cfg_done),
        .o_code        (w_cfg_code),
        .o_alarm       (w_cfg_alarm)
      );

      // SM-03: record codes, stored beside the records under the same control
      m_vlsit_timer_rec_gen #(
        .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
      ) u_rec_crc_gen (
        .i_clk_timer      (i_clk_timer),
        .i_rst_n_timer    (w_rst_n_timer),
        .i_count          (w_count),
        .i_cap_rising     (w_cap_rising),
        .i_ch_wr_en       (w_ch_wr_en),
        .i_cap_flush      (w_cap_flush),
        .i_cap_flush_busy (w_cap_flush_busy),
        .o_ch_code        (w_ch_code),
        .i_beat_en        (w_cmp_beat_en),
        .i_beat_idx       (w_cmp_beat_idx),
        .i_beat_data      (w_int_pwdata),
        .i_stage_idx      (w_stage_idx),
        .i_commit         (w_stage_commit),
        .i_commit_count   (w_stage_count),
        .i_clear          (w_cmp_clear),
        .o_stage_code     (w_stage_code)
      );

      m_vlsit_timer_rec_mem #(
        .PARA_CH_W  (32'd8),
        .PARA_REC_W (32'd8)
      ) u_code_mem (
        .i_clk_timer     (i_clk_timer),
        .i_rst_n_timer   (w_rst_n_timer),
        .i_ch_data       (w_ch_code),
        .i_ch_wr_en      (w_ch_wr_en),
        .i_ch_wr_addr    (w_ch_wr_addr),
        .i_ch_rd_addr    (w_ch_rd_addr),
        .i_ch_sel        (w_ch_sel),
        .o_ch_head       (w_ch_head_code),
        .i_queue_data    (w_ch_head_code),
        .i_queue_wr_en   (w_queue_wr_en),
        .i_queue_wr_addr (w_queue_wr_addr),
        .i_queue_rd_addr (w_queue_rd_addr),
        .o_queue_head    (w_queue_code),
        .i_burst_wr_en   (w_burst_wr_en),
        .i_burst_wr_idx  (w_burst_wr_idx),
        .i_burst_rd_idx  (w_burst_rd_idx),
        .o_burst_rec     (w_burst_code),
        .i_stage_data    (w_stage_code),
        .i_stage_wr_en   (w_stage_wr_en),
        .i_stage_idx     (w_stage_idx),
        .i_commit        (w_stage_commit),
        .i_commit_count  (w_stage_count),
        .i_clear         (w_cmp_clear),
        .o_stage         (w_stage_codes),
        .o_batch         (w_batch_codes)
      );

      m_vlsit_timer_rec_chk #(
        .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
      ) u_rec_crc_chk (
        .i_clk_timer      (i_clk_timer),
        .i_rst_n_timer    (w_rst_n_timer),
        .i_burst_rec      (w_burst_rec),
        .i_burst_code     (w_burst_code),
        .i_burst_open     (w_burst_open),
        .i_burst_done     (w_burst_rec_done),
        .o_burst_bad      (w_burst_bad),
        .i_queue_head     (w_queue_head),
        .i_queue_code     (w_queue_code),
        .i_cpu_valid      (w_cpu_valid),
        .i_cpu_pop        (w_cpu_pop),
        .o_cpu_show       (w_cpu_show),
        .o_head_bad       (w_head_bad),
        .i_cap_flush      (w_cap_flush),
        .i_cap_flush_busy (w_cap_flush_busy),
        .i_stage          (w_stage),
        .i_stage_code     (w_stage_codes),
        .i_batch          (w_batch),
        .i_batch_code     (w_batch_codes),
        .i_commit         (w_stage_commit),
        .i_commit_count   (w_stage_count),
        .i_clear          (w_cmp_clear),
        .i_apply_event    (w_commit_event),
        .i_upd_valid      (w_upd_valid),
        .i_upd_count      (w_upd_count),
        .i_upd_period_sel (w_upd_period_sel),
        .i_upd_psc_sel    (w_upd_psc_sel),
        .o_upd_valid      (w_core_upd_valid),
        .o_upd_period_sel (w_core_period_sel),
        .o_upd_psc_sel    (w_core_psc_sel),
        .i_inj_cap        (w_inj[2]),
        .i_inj_cmp        (w_inj[3]),
        .o_cap_alarm      (w_rec_cap_alarm),
        .o_cmp_alarm      (w_rec_cmp_alarm)
      );

      // SM-01: lockstep of the timing core
      m_vlsit_timer_dcls_core #(
        .PARA_CAPTURE_COUNT (PARA_CAPTURE_COUNT),
        .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
        .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
      ) u_dcls_core (
        .i_clk_timer         (i_clk_timer),
        .i_rst_n_timer       (w_rst_n_timer),
        .i_reg_wr_en         (w_reg_wr_en),
        .i_reg_wr_addr       (w_reg_wr_addr),
        .i_reg_rd_en         (w_reg_rd_en),
        .i_reg_rd_addr       (w_reg_rd_addr),
        .i_ctrl              (w_ctrl),
        .i_ch_cfg            (w_ch_cfg),
        .i_pi_cfg            (w_pi_cfg),
        .i_capture_sync      (w_capture_sync),
        .i_dbg_halt_sync     (w_dbg_halt_sync),
        .i_upd_valid         (w_core_upd_valid),
        .i_upd_count         (w_upd_count),
        .i_upd_tag           (w_batch_tag),
        .i_upd_value         (w_batch_value),
        .i_upd_period_sel    (w_core_period_sel),
        .i_upd_period_zero   (w_upd_period_zero),
        .i_upd_psc_sel       (w_core_psc_sel),
        .i_upd_psc_zero      (w_upd_psc_zero),
        .i_irq_en            (w_irq_en),
        .i_irq_inj           (w_irq_inj),
        .i_ovf_event         (w_ovf_event),
        .i_cap_wait_event    (w_cap_wait_event),
        .i_cmp_ovf_event     (w_cmp_ovf_event),
        .i_dma_err_event     (w_dma_err_event),
        .i_period            (w_period),
        .i_prescale          (w_prescale),
        .i_compare           (w_compare),
        .i_timeout           (w_timeout),
        .i_opm_width         (w_opm_width),
        .i_raw_wr            (w_reg_wr),
        .i_raw_wr_addr       (w_int_paddr),
        .i_raw_wdata         (w_int_pwdata),
        .i_raw               (w_raw),
        .i_pi_sts            (w_pi_sts),
        .i_main_raw_set      (w_raw_set),
        .i_main_pi_sts_set   (w_pi_sts_set),
        .i_main_irq_sts      (w_irq_sts),
        .i_main_irq_timer    (o_irq_timer),
        .i_main_count        (w_count),
        .i_main_cap_event    (w_cap_event),
        .i_main_cap_rising   (w_cap_rising),
        .i_main_commit_event (w_commit_event),
        .i_main_cnt_read     (w_cnt_read),
        .i_main_opm_busy     (w_opm_busy),
        .i_main_opm_armed    (w_opm_armed),
        .i_main_pwm_period   (w_pwm_period),
        .i_main_pwm_width    (w_pwm_width),
        .i_main_pin          (o_timer_ch),
        .i_safe_sel          (w_safe_sel),
        .i_inj               (w_inj[0]),
        .i_inj_idx           (w_inj_idx),
        .o_inj_done          (w_core_done),
        .o_alarm             (w_dcls_core_alarm)
      );

      // SM-05: watchdogs
      m_vlsit_timer_wdt u_wdt (
        .i_clk_timer    (i_clk_timer),
        .i_rst_n_timer  (w_rst_n_timer),
        .i_limit_apb    (w_cfg[67][23:0]),
        .i_limit_dma    (w_cfg[68][23:0]),
        .i_apb_busy     (w_apb_busy),
        .o_apb_expired  (w_wdt_apb_alarm),
        .i_dma_req      ({o_dma_cmp_req, o_dma_cap_req}),
        .i_dma_ack      ({i_dma_cmp_ack, i_dma_cap_ack}),
        .o_dma_expired  (w_wdt_dma_alarm),
        .i_inj_apb      (w_inj[5]),
        .i_inj_dma      (w_inj_dma),
        .o_inj_apb_done (w_wdt_apb_done),
        .o_inj_dma_done (w_wdt_dma_done)
      );

      // SM-08: alarm outputs and error injection
      m_vlsit_timer_fault u_fault (
        .i_clk_timer      (i_clk_timer),
        .i_rst_n_timer    (w_rst_n_timer),
        .i_alm            (w_alm),
        .i_ctrl_alarm     (w_dcls_ctrl_alarm),
        .o_safety_alarm_p (o_safety_alarm_p),
        .o_safety_alarm_n (o_safety_alarm_n),
        .o_safe_sel       (w_safe_sel),
        .o_ctrl_abort     (w_ctrl_abort)
      );

      m_vlsit_timer_err_inj #(
        .PARA_CAPTURE_COUNT (PARA_CAPTURE_COUNT),
        .PARA_ASIL_TARGET   (PARA_ASIL_TARGET)
      ) u_err_inj (
        .i_clk_timer   (i_clk_timer),
        .i_rst_n_timer (w_rst_n_timer),
        .i_reg_wr      (w_reg_wr),
        .i_addr        (w_int_paddr),
        .i_key         (w_err_key),
        .i_sel         (w_err_sel),
        .i_idx         (w_err_idx),
        .o_err_clr     (w_err_clr),
        .o_err_sts     (w_err_sts),
        .i_timer_en    (w_ctrl[0]),
        .i_dma_open    ({w_dma_sts, w_burst_open, w_upd_valid, i_dma_cmp_ack, i_dma_cap_ack}),
        .o_inj         (w_inj),
        .o_inj_idx     (w_inj_idx),
        .o_inj_dma     (w_inj_dma),
        .o_inj_bus     (w_inj_bus),
        .i_core_done   (w_core_done),
        .i_cfg_done    (w_cfg_done),
        .i_ctrl_done   (w_ctrl_done),
        .i_apb_done    (w_wdt_apb_done),
        .i_dma_done    (w_wdt_dma_done),
        .i_bus_done    (w_bus_done),
        .i_cap_done    (w_cap_done)
      );

      if (PARA_ASIL_TARGET == 32'd2) begin : gen_asil_d
        // SM-04: lockstep of the control logic
        m_vlsit_timer_dcls_ctrl #(
          .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
          .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
        ) u_dcls_ctrl (
          .i_clk_timer            (i_clk_timer),
          .i_rst_n_timer          (w_rst_n_timer),
          .i_psel                 (w_int_psel),
          .i_penable              (w_int_penable),
          .i_pwrite               (w_int_pwrite),
          .i_paddr                (w_int_paddr),
          .i_pwdata               (w_int_pwdata),
          .i_pstrb                (w_int_pstrb),
          .i_csr_pready           (w_csr_pready),
          .i_csr_pslverr          (w_csr_pslverr),
          .i_dma_cfg              (w_dma_cfg),
          .i_cap_pop              (w_cap_pop),
          .i_cap_event            (w_cap_event),
          .i_commit_event         (w_commit_event),
          .i_dma_cap_ack          (i_dma_cap_ack),
          .i_dma_cmp_ack          (i_dma_cmp_ack),
          .i_stage_kind           (w_stage_kind),
          .i_main_pready          (w_int_pready),
          .i_main_pslverr         (w_int_pslverr),
          .i_main_csr_psel        (w_csr_psel),
          .i_main_cap_clr_done    (w_cap_clr_done),
          .i_main_cmp_clr_done    (w_cmp_clr_done),
          .i_main_dma_cap_req     (o_dma_cap_req),
          .i_main_dma_cmp_req     (o_dma_cmp_req),
          .i_main_ch_wr_en        (w_ch_wr_en),
          .i_main_ch_wr_addr      (w_ch_wr_addr),
          .i_main_ch_rd_addr      (w_ch_rd_addr),
          .i_main_ch_sel          (w_ch_sel),
          .i_main_queue_wr_en     (w_queue_wr_en),
          .i_main_queue_wr_addr   (w_queue_wr_addr),
          .i_main_queue_rd_addr   (w_queue_rd_addr),
          .i_main_cap_flush       (w_cap_flush),
          .i_main_cap_flush_busy  (w_cap_flush_busy),
          .i_main_burst_wr_en     (w_burst_wr_en),
          .i_main_burst_wr_idx    (w_burst_wr_idx),
          .i_main_burst_rd_idx    (w_burst_rd_idx),
          .i_main_burst_rd_beat   (w_burst_rd_beat),
          .i_main_burst_rd_en     (w_burst_rd_en),
          .i_main_burst_open      (w_burst_open),
          .i_main_burst_rec_done  (w_burst_rec_done),
          .i_main_cpu_valid       (w_cpu_valid),
          .i_main_cpu_pop         (w_cpu_pop),
          .i_main_stage_wr_en     (w_stage_wr_en),
          .i_main_stage_idx       (w_stage_idx),
          .i_main_stage_commit    (w_stage_commit),
          .i_main_stage_count     (w_stage_count),
          .i_main_cmp_clear       (w_cmp_clear),
          .i_main_cmp_beat_en     (w_cmp_beat_en),
          .i_main_cmp_beat_idx    (w_cmp_beat_idx),
          .i_main_upd_valid       (w_upd_valid),
          .i_main_upd_count       (w_upd_count),
          .i_main_upd_period_sel  (w_upd_period_sel),
          .i_main_upd_period_zero (w_upd_period_zero),
          .i_main_upd_psc_sel     (w_upd_psc_sel),
          .i_main_upd_psc_zero    (w_upd_psc_zero),
          .i_main_ovf_event       (w_ovf_event),
          .i_main_cap_wait_event  (w_cap_wait_event),
          .i_main_cmp_ovf_event   (w_cmp_ovf_event),
          .i_main_dma_err_event   (w_dma_err_event),
          .i_main_cap_lvl         (w_cap_lvl),
          .i_main_dma_lvl         (w_dma_lvl),
          .i_main_dma_sts         (w_dma_sts),
          .i_main_stream_beat     (w_stream_beat),
          .i_inj                  (w_inj[4]),
          .i_inj_idx              (w_inj_idx),
          .o_inj_done             (w_ctrl_done),
          .o_alarm                (w_dcls_ctrl_alarm)
        );

        // SM-07: second synchronizer of each capture input
        m_vlsit_timer_cap_dup #(
          .PARA_CAPTURE_COUNT (PARA_CAPTURE_COUNT)
        ) u_capture_sync_dup (
          .i_clk_timer    (i_clk_timer),
          .i_rst_n_timer  (w_rst_n_timer),
          .i_capture_ch   (i_capture_ch),
          .i_capture_sync (w_capture_sync[PARA_CAPTURE_COUNT-1:0]),
          .i_inj          (w_inj[8]),
          .i_inj_idx      (w_inj_idx[2:0]),
          .o_inj_done     (w_cap_done),
          .o_alarm        (w_cap_alarm)
        );
      end else begin : gen_asil_b
        // Mechanisms of target 2 that this build does not have
        assign w_ctrl_done       = 1'b0;
        assign w_dcls_ctrl_alarm = 1'b0;
        assign w_cap_done        = 1'b0;
        assign w_cap_alarm       = 1'b0;
        logic [$bits(w_inj)+$bits(w_stream_beat)-1:0] w_unused_asil_d;
        // Signals that only target 2 uses
        assign w_unused_asil_d   = {w_inj, w_stream_beat};
      end
    end
  endgenerate

endmodule
