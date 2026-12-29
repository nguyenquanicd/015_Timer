/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Timing core of the Timer IP: input filters, shared counter and prescaler,
 *                timing value stages, eight channels, four PWM-input pairs and the interrupt
 *                event logic. The safety builds run a copy of this module in lockstep (SM-01,
 *                REQ-SAFE-002), so it has one clock and contains no synchronizer.
 */
`timescale 1ns/1ps

module m_vlsit_timer_core #(
  // Parameter Description: number of implemented capture inputs.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_CAPTURE_COUNT = 32'd4,
  // Parameter Description: number of implemented timer outputs.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_OUTPUT_COUNT = 32'd4,
  // Parameter Description: width of the shared counter and counter-derived timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  localparam logic [31:0] LPARA_CHANNEL_COUNT = (PARA_CAPTURE_COUNT > PARA_OUTPUT_COUNT) ?
                                                PARA_CAPTURE_COUNT : PARA_OUTPUT_COUNT,
  localparam logic [31:0] LPARA_MODE_CAP = 32'd1,
  localparam logic [31:0] LPARA_MODE_OPM = 32'd4,
  localparam logic [31:0] LPARA_EDGE_RISE = 32'd0,
  localparam logic [31:0] LPARA_EDGE_FALL = 32'd1,
  localparam logic [31:0] LPARA_EDGE_BOTH = 32'd2,
  localparam logic [31:0] LPARA_ADDR_PERIOD = 32'h0004,
  localparam logic [31:0] LPARA_ADDR_PERIOD_HI = 32'h0008,
  localparam logic [31:0] LPARA_ADDR_PRESCALE = 32'h000c,
  localparam logic [31:0] LPARA_ADDR_CMP = 32'h0038,
  localparam logic [31:0] LPARA_ADDR_CNT = 32'h0078,
  localparam logic [31:0] LPARA_ADDR_CNT_HI = 32'h007c,
  localparam logic [31:0] LPARA_ADDR_TOUT = 32'h00ac,
  localparam logic [31:0] LPARA_ADDR_OW = 32'h0134
) (
  // Timer clock and reset
  input  wire                                i_clk_timer,
  input  wire                                i_rst_n_timer,

  // Register access events; a value word is stable for three clocks after its write event
  input  wire                                i_reg_wr_en,
  input  wire  [15:0]                        i_reg_wr_addr,
  input  wire                                i_reg_rd_en,
  input  wire  [15:0]                        i_reg_rd_addr,

  // Control fields {dbg_en, load, upd_hold, dir_down, timer_en}, channel and PWM-input fields
  input  wire  [4:0]                         i_ctrl,
  input  wire  [7:0][24:0]                   i_ch_cfg,
  input  wire  [19:0]                        i_pi_cfg,

  // Timing value words of the registers
  input  wire  [PARA_COUNTER_WIDTH-1:0]      i_period,
  input  wire  [15:0]                        i_prescale,
  input  wire  [7:0][PARA_COUNTER_WIDTH-1:0] i_compare,
  input  wire  [7:0][PARA_COUNTER_WIDTH-1:0] i_timeout,
  input  wire  [7:0][PARA_COUNTER_WIDTH-1:0] i_opm_width,

  // Synchronized pin levels
  input  wire  [7:0]                         i_capture_sync,
  input  wire                                i_dbg_halt_sync,

  // Committed compare/update batch of the DMA
  input  wire                                i_upd_valid,
  input  wire  [2:0]                         i_upd_count,
  input  wire  [3:0][4:0]                    i_upd_tag,
  input  wire  [3:0][PARA_COUNTER_WIDTH-1:0] i_upd_value,
  input  wire                                i_upd_period_sel,
  input  wire                                i_upd_period_zero,
  input  wire                                i_upd_psc_sel,
  input  wire                                i_upd_psc_zero,

  // Interrupt flags, enables and software set bits in the order {tmr_irq_raw1, tmr_irq_raw0}
  input  wire  [39:0]                        i_raw,
  input  wire  [39:0]                        i_irq_en,
  input  wire  [39:0]                        i_irq_inj,
  input  wire  [3:0]                         i_pwm_valid,
  output logic [39:0]                        o_raw_set,
  output logic [7:0]                         o_pi_sts_set,
  output logic [39:0]                        o_irq_sts,
  output logic                               o_irq_timer,

  // Events of the control logic for the raw interrupt flags
  input  wire  [7:0]                         i_ovf_event,
  input  wire                                i_cap_wait_event,
  input  wire                                i_cmp_ovf_event,
  input  wire                                i_dma_err_event,

  // Timer output levels before the pin flops
  output logic [PARA_OUTPUT_COUNT-1:0]       o_timer_nxt,

  // Counter, capture events and the event that applies pending values
  output logic [PARA_COUNTER_WIDTH-1:0]      o_count,
  output logic [7:0]                         o_cap_event,
  output logic [7:0]                         o_cap_rising,
  output logic                               o_commit_event,

  // Status values for software
  output logic [63:0]                        o_cnt_read,
  output logic [7:0]                         o_opm_busy,
  output logic [7:0]                         o_opm_armed,
  output logic [3:0][PARA_COUNTER_WIDTH-1:0] o_pwm_period,
  output logic [3:0][PARA_COUNTER_WIDTH-1:0] o_pwm_width
);

  // Register event tracking and counter snapshot
  logic reg_wr_en_dly;
  logic [15:0] reg_wr_addr_dly;
  logic [63:0] reg_counter_snapshot;
  logic reg_snapshot_valid;
  logic w_cnt_rd;
  logic w_cnt_hi_rd;

  // Shared timebase
  logic [PARA_COUNTER_WIDTH-1:0] w_counter;
  logic w_timer_tick;
  logic w_timer_run;
  logic w_update_event;
  logic w_load_event;
  logic w_commit_event;

  // PERIOD and prescaler shadows
  logic [PARA_COUNTER_WIDTH-1:0] w_unused_period_active;
  logic [PARA_COUNTER_WIDTH-1:0] w_period_pending;
  logic w_period_pending_valid;
  logic w_unused_period_act_zero;
  logic w_period_pending_zero;
  logic [15:0] reg_psc_pending_value;
  logic reg_psc_pending;
  logic reg_psc_pending_zero;
  logic [15:0] w_prescale_shadow;
  logic w_prescale_commit;

  // Channel configuration fields
  logic [7:0][2:0] w_ch_mode;
  logic [7:0][1:0] w_ch_edge_sel;
  logic [7:0] w_ch_timeout_start;
  logic [7:0][2:0] w_ch_trigger_sel;
  logic [3:0] w_pair_enable;
  logic [3:0][2:0] w_pair_input;
  logic [7:0] w_ch_available;

  // Channel events and timing values
  logic [7:0] w_filtered;
  logic [7:0] w_filter_rising;
  logic [7:0] w_filter_falling;
  logic [7:0] w_trigger_rising;
  logic [7:0] w_trigger_falling;
  logic [7:0] w_cap_event;
  logic [7:0] w_compare_event;
  logic [7:0] w_timeout_event;
  logic [7:0] w_opm_accept;
  logic [7:0] w_tout_start_event;
  logic [7:0] w_timer_nxt;
  logic w_unused_timer_nxt;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_compare_active;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_unused_cmp_pending;
  logic [7:0] w_unused_cmp_pend_valid;
  logic [7:0] w_unused_cmp_act_zero;
  logic [7:0] w_unused_cmp_pend_zero;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_tout_active;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_tout_pending;
  logic [7:0] w_tout_pending_valid;
  logic [7:0] w_tout_active_zero;
  logic [7:0] w_tout_pending_zero;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_width_active;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_width_pending;
  logic [7:0] w_width_pending_valid;
  logic [7:0] w_unused_width_act_zero;
  logic [7:0] w_unused_width_pend_zero;

  // Decoded compare/update batch
  logic [3:0][1:0] w_upd_kind;
  logic [3:0][2:0] w_upd_ch;
  logic [3:0][15:0] w_upd_psc;
  logic [7:0] w_upd_cmp_sel;
  logic [7:0] w_upd_width_sel;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_upd_cmp_value;
  logic [7:0][PARA_COUNTER_WIDTH-1:0] w_upd_width_value;
  logic [PARA_COUNTER_WIDTH-1:0] w_upd_period_value;
  logic [15:0] w_upd_psc_value;

  // PWM-input events and the clear of its result
  logic [3:0] w_pwm_measure_event;
  logic [3:0] w_pwm_result_commit;
  logic [3:0] w_pwm_overrun_event;
  logic [3:0] w_pwm_clear_valid;
  logic [3:0] reg_pwm_valid_prev;

  // Qualify every synchronized input before edge detection or timestamp capture.
  generate
    for (genvar gen_pin = 0; gen_pin < 8; gen_pin++) begin : gen_capture_filter
      m_vlsit_timer_input_filter u_input_filter (
        .i_clk_timer    (i_clk_timer),
        .i_rst_n_timer  (i_rst_n_timer),
        .i_capture_sync (i_capture_sync[gen_pin]),
        .i_sample_div   (i_ch_cfg[gen_pin][7:5]),
        .i_sample_n     (i_ch_cfg[gen_pin][11:8]),
        .o_filtered     (w_filtered[gen_pin]),
        .o_rising       (w_filter_rising[gen_pin]),
        .o_falling      (w_filter_falling[gen_pin])
      );
    end
  endgenerate

  // Delay the write event by one clock, so the register outputs hold the written value with it.
  // A read of the low count word stores the whole count; a read of the high word releases it.
  assign w_cnt_rd    = i_reg_rd_en & (i_reg_rd_addr == LPARA_ADDR_CNT[15:0]);
  assign w_cnt_hi_rd = i_reg_rd_en & (i_reg_rd_addr == LPARA_ADDR_CNT_HI[15:0]);
  // Write event for the low and high word staging, and the count snapshot
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_csr_events
    if (!i_rst_n_timer) begin
      reg_wr_en_dly        <= 1'b0;
      reg_wr_addr_dly      <= '0;
      reg_counter_snapshot <= '0;
      reg_snapshot_valid   <= 1'b0;
    end else begin
      reg_wr_en_dly   <= i_reg_wr_en;
      reg_wr_addr_dly <= i_reg_wr_addr;
      if (w_cnt_rd)
        reg_counter_snapshot <= {{(64-PARA_COUNTER_WIDTH){1'b0}}, w_counter};
      if (w_cnt_rd)
        reg_snapshot_valid <= 1'b1;
      else if (w_cnt_hi_rd)
        reg_snapshot_valid <= 1'b0;
    end
  end

  // The 32-bit profile always reads the live count. The 64-bit profile keeps the snapshot pair.
  assign o_cnt_read[31:0]  = ((PARA_COUNTER_WIDTH == 32'd64) && reg_snapshot_valid && !w_cnt_rd) ?
                             reg_counter_snapshot[31:0] : w_counter[31:0];
  // High word: the snapshot, or 0 with a 32-bit counter
  assign o_cnt_read[63:32] = ((PARA_COUNTER_WIDTH == 32'd64) && reg_snapshot_valid) ?
                             reg_counter_snapshot[63:32] : 32'd0;

  // Pending timing values take effect at a reload, while the timer is stopped, at its start, or at
  // a load command. upd_hold keeps them pending.
  assign w_commit_event = (w_update_event | w_load_event) & ~i_ctrl[2];
  assign o_commit_event = w_commit_event;
  assign o_count        = w_counter;

  // PERIOD shadow words are staged as a pair and committed with the shared commit event. The
  // counter holds the active PERIOD.
  m_vlsit_timer_timing_stage #(
    .PARA_VALUE_WIDTH (PARA_COUNTER_WIDTH),
    .PARA_ACTIVE_EN   (32'd0)
  ) u_period_stage (
    .i_clk_timer     (i_clk_timer),
    .i_rst_n_timer   (i_rst_n_timer),
    .i_write_low     (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_PERIOD[15:0])),
    .i_write_high    (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_PERIOD_HI[15:0])),
    .i_value         (i_period),
    .i_activate      (w_commit_event),
    .i_dma_update    (i_upd_period_sel & w_commit_event),
    .i_dma_value     (w_upd_period_value),
    .o_active_value  (w_unused_period_active),
    .o_pending_value (w_period_pending),
    .o_pending_valid (w_period_pending_valid),
    .o_active_zero   (w_unused_period_act_zero),
    .o_pending_zero  (w_period_pending_zero)
  );

  // Prescaler shadow activates on the same boundary as PERIOD and compare/PWM shadows.
  assign w_prescale_shadow = i_upd_psc_sel ? w_upd_psc_value : reg_psc_pending_value;
  assign w_prescale_commit = w_commit_event & (reg_psc_pending | i_upd_psc_sel);
  // Prescaler value that waits for the update boundary
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_prescale_stage
    if (!i_rst_n_timer) begin
      reg_psc_pending_value <= '0;
      reg_psc_pending_zero  <= 1'b1;
      reg_psc_pending       <= 1'b0;
    end else if (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_PRESCALE[15:0])) begin
      reg_psc_pending_value <= i_prescale;
      reg_psc_pending_zero  <= (i_prescale == '0);
      reg_psc_pending       <= 1'b1;
    end else if (w_commit_event) begin
      reg_psc_pending       <= 1'b0;
    end
  end

  // Shared counter and prescaler generate the common tick and update boundary.
  m_vlsit_timer_counter #(
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
  ) u_timer_counter (
    .i_clk_timer            (i_clk_timer),
    .i_rst_n_timer          (i_rst_n_timer),
    .i_enable               (i_ctrl[0]),
    .i_dir_down             (i_ctrl[1]),
    .i_load_cmd             (i_ctrl[3]),
    .i_halt                 (i_dbg_halt_sync & i_ctrl[4]),
    .i_period_shadow        (i_upd_period_sel ? w_upd_period_value : w_period_pending),
    .i_prescale_shadow      (w_prescale_shadow),
    .i_period_shadow_zero   (i_upd_period_sel ? i_upd_period_zero : w_period_pending_zero),
    .i_prescale_shadow_zero (i_upd_psc_sel ? i_upd_psc_zero : reg_psc_pending_zero),
    .i_period_commit        (w_commit_event & (w_period_pending_valid | i_upd_period_sel)),
    .i_prescale_commit      (w_prescale_commit),
    .o_count                (w_counter),
    .o_run                  (w_timer_run),
    .o_load_event           (w_load_event),
    .o_tick                 (w_timer_tick),
    .o_update_event         (w_update_event)
  );

  // Fields of the committed records: kind and channel of the tag, and a prescaler value
  generate
    for (genvar gen_rec = 0; gen_rec < 4; gen_rec++) begin : gen_upd_fields
      // Kind, channel and value of each record of the batch
      assign w_upd_kind[gen_rec] = i_upd_tag[gen_rec][4:3];
      assign w_upd_ch[gen_rec]   = i_upd_tag[gen_rec][2:0];
      assign w_upd_psc[gen_rec]  = i_upd_value[gen_rec][15:0];
    end
  endgenerate

  // Decode the committed batch ahead of the boundary. Only the update strobes wait for the commit
  // event, so the late event does not pass through the decoder. A later record of a target wins.
  always_comb begin : p_com_upd_decode
    w_upd_cmp_sel      = '0;
    w_upd_width_sel    = '0;
    w_upd_cmp_value    = '0;
    w_upd_width_value  = '0;
    w_upd_period_value = '0;
    w_upd_psc_value    = '0;
    for (int idx = 0; idx < 4; idx++) begin
      if (i_upd_valid & (idx < {29'd0, i_upd_count})) begin
        case (w_upd_kind[idx])
          2'b00: begin
            w_upd_cmp_sel[w_upd_ch[idx]]   = 1'b1;
            w_upd_cmp_value[w_upd_ch[idx]] = i_upd_value[idx];
          end
          2'b01: w_upd_period_value = i_upd_value[idx];
          2'b10: w_upd_psc_value    = w_upd_psc[idx];
          default: begin
            w_upd_width_sel[w_upd_ch[idx]]   = 1'b1;
            w_upd_width_value[w_upd_ch[idx]] = i_upd_value[idx];
          end
        endcase
      end
    end
  end

  // Eight channels over the shared counter
  generate
    for (genvar gen_ch = 0; gen_ch < 8; gen_ch++) begin : gen_channel
      // Fields of tmr_ch<n>_cfg that this level uses
      assign w_ch_mode[gen_ch]          = i_ch_cfg[gen_ch][2:0];
      assign w_ch_edge_sel[gen_ch]      = i_ch_cfg[gen_ch][4:3];
      assign w_ch_timeout_start[gen_ch] = i_ch_cfg[gen_ch][19];
      assign w_ch_trigger_sel[gen_ch]   = i_ch_cfg[gen_ch][22:20];

      // A channel of an enabled PWM-input pair is reserved for the measurement.
      assign w_ch_available[gen_ch] = (gen_ch < LPARA_CHANNEL_COUNT) & ~w_pair_enable[gen_ch/2];

      // The one-pulse trigger comes from one implemented capture input.
      assign w_trigger_rising[gen_ch]  = ({1'b0, w_ch_trigger_sel[gen_ch]} < PARA_CAPTURE_COUNT[3:0]) ?
                                         w_filter_rising[w_ch_trigger_sel[gen_ch]] : 1'b0;
      // Trigger edge of the selected capture input; no edge for an input that does not exist
      assign w_trigger_falling[gen_ch] = ({1'b0, w_ch_trigger_sel[gen_ch]} < PARA_CAPTURE_COUNT[3:0]) ?
                                         w_filter_falling[w_ch_trigger_sel[gen_ch]] : 1'b0;

      // An accepted trigger takes over a pending pulse width.
      assign w_opm_accept[gen_ch] =
        w_ch_available[gen_ch] & w_timer_run & (w_ch_mode[gen_ch] == LPARA_MODE_OPM[2:0]) &
        ~o_opm_busy[gen_ch] & o_opm_armed[gen_ch] &
        (((w_ch_edge_sel[gen_ch] == LPARA_EDGE_RISE[1:0]) & w_trigger_rising[gen_ch]) |
         ((w_ch_edge_sel[gen_ch] == LPARA_EDGE_FALL[1:0]) & w_trigger_falling[gen_ch]) |
         ((w_ch_edge_sel[gen_ch] == LPARA_EDGE_BOTH[1:0]) &
          (w_trigger_rising[gen_ch] | w_trigger_falling[gen_ch])));

      // A timeout interval starts at a capture or, if selected, with the timer.
      assign w_tout_start_event[gen_ch] =
        w_cap_event[gen_ch] |
        (w_timer_run & w_ch_available[gen_ch] & (w_ch_mode[gen_ch] == LPARA_MODE_CAP[2:0]) &
         ~w_ch_timeout_start[gen_ch] & (w_tout_pending_valid[gen_ch] | w_tout_active_zero[gen_ch]));

      // Compare value: applied with PERIOD at the commit event
      m_vlsit_timer_timing_stage #(
        .PARA_VALUE_WIDTH (PARA_COUNTER_WIDTH)
      ) u_cmp_stage (
        .i_clk_timer     (i_clk_timer),
        .i_rst_n_timer   (i_rst_n_timer),
        .i_write_low     (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_CMP[15:0] + 16'(gen_ch * 8))),
        .i_write_high    (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_CMP[15:0] + 16'(gen_ch * 8 + 4))),
        .i_value         (i_compare[gen_ch]),
        .i_activate      (w_commit_event),
        .i_dma_update    (w_upd_cmp_sel[gen_ch] & w_commit_event),
        .i_dma_value     (w_upd_cmp_value[gen_ch]),
        .o_active_value  (w_compare_active[gen_ch]),
        .o_pending_value (w_unused_cmp_pending[gen_ch]),
        .o_pending_valid (w_unused_cmp_pend_valid[gen_ch]),
        .o_active_zero   (w_unused_cmp_act_zero[gen_ch]),
        .o_pending_zero  (w_unused_cmp_pend_zero[gen_ch])
      );

      // Timeout threshold: applied when an interval starts
      m_vlsit_timer_timing_stage #(
        .PARA_VALUE_WIDTH (PARA_COUNTER_WIDTH)
      ) u_timeout_stage (
        .i_clk_timer     (i_clk_timer),
        .i_rst_n_timer   (i_rst_n_timer),
        .i_write_low     (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_TOUT[15:0] + 16'(gen_ch * 8))),
        .i_write_high    (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_TOUT[15:0] + 16'(gen_ch * 8 + 4))),
        .i_value         (i_timeout[gen_ch]),
        .i_activate      (w_tout_start_event[gen_ch]),
        .i_dma_update    (1'b0),
        .i_dma_value     ('0),
        .o_active_value  (w_tout_active[gen_ch]),
        .o_pending_value (w_tout_pending[gen_ch]),
        .o_pending_valid (w_tout_pending_valid[gen_ch]),
        .o_active_zero   (w_tout_active_zero[gen_ch]),
        .o_pending_zero  (w_tout_pending_zero[gen_ch])
      );

      // One-pulse width: applied when a trigger is accepted
      m_vlsit_timer_timing_stage #(
        .PARA_VALUE_WIDTH (PARA_COUNTER_WIDTH)
      ) u_opm_width_stage (
        .i_clk_timer     (i_clk_timer),
        .i_rst_n_timer   (i_rst_n_timer),
        .i_write_low     (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_OW[15:0] + 16'(gen_ch * 8))),
        .i_write_high    (reg_wr_en_dly & (reg_wr_addr_dly == LPARA_ADDR_OW[15:0] + 16'(gen_ch * 8 + 4))),
        .i_value         (i_opm_width[gen_ch]),
        .i_activate      (w_opm_accept[gen_ch]),
        .i_dma_update    (w_upd_width_sel[gen_ch] & w_commit_event),
        .i_dma_value     (w_upd_width_value[gen_ch]),
        .o_active_value  (w_width_active[gen_ch]),
        .o_pending_value (w_width_pending[gen_ch]),
        .o_pending_valid (w_width_pending_valid[gen_ch]),
        .o_active_zero   (w_unused_width_act_zero[gen_ch]),
        .o_pending_zero  (w_unused_width_pend_zero[gen_ch])
      );

      // Channel function; a value that is applied in this clock is passed on directly.
      m_vlsit_timer_channel #(
        .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
      ) u_channel (
        .i_clk_timer          (i_clk_timer),
        .i_rst_n_timer        (i_rst_n_timer),
        .i_timer_enable       (w_ch_available[gen_ch] & w_timer_run),
        .i_timer_tick         (w_timer_tick),
        .i_dir_down           (i_ctrl[1]),
        .i_count              (w_counter),
        .i_compare            (w_compare_active[gen_ch]),
        .i_timeout_threshold  ((w_tout_pending_valid[gen_ch] & w_tout_start_event[gen_ch]) ?
                               w_tout_pending[gen_ch] : w_tout_active[gen_ch]),
        .i_timeout_nonzero    ((w_tout_pending_valid[gen_ch] & w_tout_start_event[gen_ch]) ?
                               ~w_tout_pending_zero[gen_ch] : ~w_tout_active_zero[gen_ch]),
        .i_opm_width          ((w_width_pending_valid[gen_ch] & w_opm_accept[gen_ch]) ?
                               w_width_pending[gen_ch] : w_width_active[gen_ch]),
        .i_mode               (w_ch_mode[gen_ch]),
        .i_edge_sel           (w_ch_edge_sel[gen_ch]),
        .i_cmp_action         (i_ch_cfg[gen_ch][13:12]),
        .i_timeout_enable     (i_ch_cfg[gen_ch][18]),
        .i_timeout_start_mode (w_ch_timeout_start[gen_ch]),
        .i_opm_sw_rearm_en    (i_ch_cfg[gen_ch][23]),
        .i_opm_rearm_cmd      (i_ch_cfg[gen_ch][24]),
        .i_output_polarity    (i_ch_cfg[gen_ch][14]),
        .i_idle_level         (i_ch_cfg[gen_ch][15]),
        .i_force_enable       (i_ch_cfg[gen_ch][16]),
        .i_force_value        (i_ch_cfg[gen_ch][17]),
        .i_capture_rising     (w_filter_rising[gen_ch]),
        .i_capture_falling    (w_filter_falling[gen_ch]),
        .i_trigger_rising     (w_trigger_rising[gen_ch]),
        .i_trigger_falling    (w_trigger_falling[gen_ch]),
        .o_capture_event      (w_cap_event[gen_ch]),
        .o_capture_rising     (o_cap_rising[gen_ch]),
        .o_compare_event      (w_compare_event[gen_ch]),
        .o_timeout_event      (w_timeout_event[gen_ch]),
        .o_opm_busy           (o_opm_busy[gen_ch]),
        .o_opm_armed          (o_opm_armed[gen_ch]),
        .o_timer_nxt          (w_timer_nxt[gen_ch])
      );
    end
  endgenerate
  // Next pin levels, for the output flops
  assign o_timer_nxt         = w_timer_nxt[PARA_OUTPUT_COUNT-1:0];
  assign w_unused_timer_nxt  = (|w_timer_nxt);
  assign o_cap_event = w_cap_event;

  // PWM-input pairs: a pair exists only when both of its channels are implemented. A result is kept
  // until software clears its valid flag.
  assign w_pwm_clear_valid = reg_pwm_valid_prev & ~i_pwm_valid;
  // Valid flags of the previous clock, to find a new overrun
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_pwm_valid
    if (!i_rst_n_timer)
      reg_pwm_valid_prev <= '0;
    else
      reg_pwm_valid_prev <= i_pwm_valid;
  end
  generate
    for (genvar gen_pair = 0; gen_pair < 4; gen_pair++) begin : gen_pwm_input
      // Fields of the pair configuration
      assign w_pair_input[gen_pair]  = i_pi_cfg[gen_pair*5 +: 3];
      assign w_pair_enable[gen_pair] = i_pi_cfg[gen_pair*5+4] &
                                       (LPARA_CHANNEL_COUNT >= (2 * gen_pair + 2));
      m_vlsit_timer_pwm_input #(
        .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
      ) u_pwm_input (
        .i_clk_timer     (i_clk_timer),
        .i_rst_n_timer   (i_rst_n_timer),
        .i_enable        (w_pair_enable[gen_pair] & w_timer_run &
                          ({1'b0, w_pair_input[gen_pair]} < PARA_CAPTURE_COUNT[3:0])),
        .i_active_low    (i_pi_cfg[gen_pair*5+3]),
        .i_signal        (w_filtered[w_pair_input[gen_pair]]),
        .i_tick          (w_timer_tick),
        .i_clear_valid   (w_pwm_clear_valid[gen_pair]),
        .o_period        (o_pwm_period[gen_pair]),
        .o_pulse_width   (o_pwm_width[gen_pair]),
        .o_measure_event (w_pwm_measure_event[gen_pair]),
        .o_result_commit (w_pwm_result_commit[gen_pair]),
        .o_overrun_event (w_pwm_overrun_event[gen_pair])
      );
    end
  endgenerate

  // Set events of the sticky flags. Only an enabled, pending cause reaches the interrupt output.
  assign o_raw_set    = {w_pwm_measure_event, i_dma_err_event, i_cmp_ovf_event, i_cap_wait_event,
                         w_update_event, w_timeout_event, w_compare_event, i_ovf_event, w_cap_event} |
                        i_irq_inj;
  // Set events of the PWM-input status
  assign o_pi_sts_set = {w_pwm_overrun_event, w_pwm_result_commit};
  assign o_irq_sts    = i_raw & i_irq_en;
  assign o_irq_timer  = |o_irq_sts;

endmodule
