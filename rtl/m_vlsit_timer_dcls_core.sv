/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Lockstep copy of the timing core and of the raw interrupt flags (SM-01, REQ-
 *                SAFE-002). The copy gets its inputs and its reset release two clocks late; the
 *                main outputs are delayed by the same time and compared in five groups. The
 *                region has one clock and no synchronizer.
 */
`timescale 1ns/1ps

module m_vlsit_timer_dcls_core #(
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
  localparam logic [31:0] LPARA_IN_W = 32'd387 + 32'd4 * PARA_COUNTER_WIDTH,
  localparam logic [31:0] LPARA_CAP_W = 32'd17 + PARA_COUNTER_WIDTH,
  localparam logic [31:0] LPARA_STS_W = 32'd80,
  localparam logic [31:0] LPARA_IRQ_W = 32'd137,
  localparam logic [31:0] LPARA_PWM_W = 32'd8 * PARA_COUNTER_WIDTH,
  localparam logic [31:0] LPARA_ADDR_RAW0 = 32'h008c,
  localparam logic [31:0] LPARA_ADDR_RAW1 = 32'h009c,
  localparam logic [31:0] LPARA_ADDR_PI_STS = 32'h0130
) (
  // Timer clock and reset
  input  wire                                i_clk_timer,
  input  wire                                i_rst_n_timer,

  // Inputs of the main timing core
  input  wire                                i_reg_wr_en,
  input  wire  [15:0]                        i_reg_wr_addr,
  input  wire                                i_reg_rd_en,
  input  wire  [15:0]                        i_reg_rd_addr,
  input  wire  [4:0]                         i_ctrl,
  input  wire  [7:0][24:0]                   i_ch_cfg,
  input  wire  [19:0]                        i_pi_cfg,
  input  wire  [7:0]                         i_capture_sync,
  input  wire                                i_dbg_halt_sync,
  input  wire                                i_upd_valid,
  input  wire  [2:0]                         i_upd_count,
  input  wire  [3:0][4:0]                    i_upd_tag,
  input  wire  [3:0][PARA_COUNTER_WIDTH-1:0] i_upd_value,
  input  wire                                i_upd_period_sel,
  input  wire                                i_upd_period_zero,
  input  wire                                i_upd_psc_sel,
  input  wire                                i_upd_psc_zero,
  input  wire  [39:0]                        i_irq_en,
  input  wire  [39:0]                        i_irq_inj,
  input  wire  [7:0]                         i_ovf_event,
  input  wire                                i_cap_wait_event,
  input  wire                                i_cmp_ovf_event,
  input  wire                                i_dma_err_event,

  // Timing value words; they are stable for three clocks after their write event
  input  wire  [PARA_COUNTER_WIDTH-1:0]      i_period,
  input  wire  [15:0]                        i_prescale,
  input  wire  [7:0][PARA_COUNTER_WIDTH-1:0] i_compare,
  input  wire  [7:0][PARA_COUNTER_WIDTH-1:0] i_timeout,
  input  wire  [7:0][PARA_COUNTER_WIDTH-1:0] i_opm_width,

  // Checked register writes, and the interrupt and PWM-input flags of the main registers
  input  wire                                i_raw_wr,
  input  wire  [15:0]                        i_raw_wr_addr,
  input  wire  [31:0]                        i_raw_wdata,
  input  wire  [39:0]                        i_raw,
  input  wire  [7:0]                         i_pi_sts,

  // Outputs of the main timing core and the timer pins
  input  wire  [39:0]                        i_main_raw_set,
  input  wire  [7:0]                         i_main_pi_sts_set,
  input  wire  [39:0]                        i_main_irq_sts,
  input  wire                                i_main_irq_timer,
  input  wire  [PARA_COUNTER_WIDTH-1:0]      i_main_count,
  input  wire  [7:0]                         i_main_cap_event,
  input  wire  [7:0]                         i_main_cap_rising,
  input  wire                                i_main_commit_event,
  input  wire  [63:0]                        i_main_cnt_read,
  input  wire  [7:0]                         i_main_opm_busy,
  input  wire  [7:0]                         i_main_opm_armed,
  input  wire  [3:0][PARA_COUNTER_WIDTH-1:0] i_main_pwm_period,
  input  wire  [3:0][PARA_COUNTER_WIDTH-1:0] i_main_pwm_width,
  input  wire  [PARA_OUTPUT_COUNT-1:0]       i_main_pin,

  // Selection of the safe pin levels; the pins are not compared while it is active
  input  wire                                i_safe_sel,

  // Error injection for one clock in one output group
  input  wire                                i_inj,
  input  wire  [6:0]                         i_inj_idx,
  output logic                               o_inj_done,

  // Alarm
  output logic                               o_alarm
);

  // Delayed inputs of the copy
  logic [LPARA_IN_W-1:0] w_in;
  logic [LPARA_IN_W-1:0] w_in_dly;
  logic w_dly_reg_wr_en;
  logic [15:0] w_dly_reg_wr_addr;
  logic w_dly_reg_rd_en;
  logic [15:0] w_dly_reg_rd_addr;
  logic [4:0] w_dly_ctrl;
  logic [7:0][24:0] w_dly_ch_cfg;
  logic [19:0] w_dly_pi_cfg;
  logic [7:0] w_dly_capture_sync;
  logic w_dly_dbg_halt_sync;
  logic w_dly_upd_valid;
  logic [2:0] w_dly_upd_count;
  logic [3:0][4:0] w_dly_upd_tag;
  logic [3:0][PARA_COUNTER_WIDTH-1:0] w_dly_upd_value;
  logic w_dly_upd_period_sel;
  logic w_dly_upd_period_zero;
  logic w_dly_upd_psc_sel;
  logic w_dly_upd_psc_zero;
  logic [39:0] w_dly_irq_en;
  logic [39:0] w_dly_irq_inj;
  logic [7:0] w_dly_ovf_event;
  logic w_dly_cap_wait_event;
  logic w_dly_cmp_ovf_event;
  logic w_dly_dma_err_event;

  // Outputs of the copy
  logic [39:0] w_cp_raw_set;
  logic [7:0] w_cp_pi_sts_set;
  logic [39:0] w_cp_irq_sts;
  logic w_cp_irq_timer;
  logic [PARA_OUTPUT_COUNT-1:0] w_cp_timer_nxt;
  logic [PARA_COUNTER_WIDTH-1:0] w_cp_count;
  logic [7:0] w_cp_cap_event;
  logic [7:0] w_cp_cap_rising;
  logic w_cp_commit_event;
  logic [63:0] w_cp_cnt_read;
  logic [7:0] w_cp_opm_busy;
  logic [7:0] w_cp_opm_armed;
  logic [3:0][PARA_COUNTER_WIDTH-1:0] w_cp_pwm_period;
  logic [3:0][PARA_COUNTER_WIDTH-1:0] w_cp_pwm_width;

  // Copy of the sticky flags and of the pin flops
  logic [39:0] w_raw_w1c;
  logic [7:0] w_pi_w1c;
  logic [39:0] w_raw_w1c_dly;
  logic [7:0] w_pi_w1c_dly;
  logic [39:0] reg_raw_copy;
  logic [7:0] reg_pi_sts_copy;
  logic [PARA_OUTPUT_COUNT-1:0] reg_pin_copy;
  logic [PARA_OUTPUT_COUNT-1:0] w_pin_dly;
  logic [3:0] reg_safe_sel_dly;
  logic reg_pwm_new;

  // Comparator inputs and results
  logic [LPARA_CAP_W-1:0] w_cap_main;
  logic [LPARA_CAP_W-1:0] w_cap_dly;
  logic [LPARA_CAP_W-1:0] w_cap_copy;
  logic [LPARA_STS_W-1:0] w_sts_main;
  logic [LPARA_STS_W-1:0] w_sts_dly;
  logic [LPARA_STS_W-1:0] w_sts_copy;
  logic [LPARA_IRQ_W-1:0] w_irq_main;
  logic [LPARA_IRQ_W-1:0] w_irq_dly;
  logic [LPARA_IRQ_W-1:0] w_irq_copy;
  logic [4:0] w_mismatch;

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

  // Every input that can change at any time reaches the copy two clocks later.
  assign w_in = {i_reg_wr_en, i_reg_wr_addr, i_reg_rd_en, i_reg_rd_addr, i_ctrl, i_ch_cfg,
                 i_pi_cfg, i_capture_sync, i_dbg_halt_sync, i_upd_valid, i_upd_count,
                 i_upd_tag, i_upd_value, i_upd_period_sel, i_upd_period_zero, i_upd_psc_sel,
                 i_upd_psc_zero, i_irq_en, i_irq_inj, i_ovf_event, i_cap_wait_event,
                 i_cmp_ovf_event, i_dma_err_event};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_IN_W)
  ) u_dly_in (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_in),
    .o_data        (w_in_dly)
  );
  // Delayed inputs of the copy
  assign {w_dly_reg_wr_en, w_dly_reg_wr_addr, w_dly_reg_rd_en, w_dly_reg_rd_addr, w_dly_ctrl,
          w_dly_ch_cfg, w_dly_pi_cfg, w_dly_capture_sync, w_dly_dbg_halt_sync, w_dly_upd_valid,
          w_dly_upd_count, w_dly_upd_tag, w_dly_upd_value, w_dly_upd_period_sel,
          w_dly_upd_period_zero, w_dly_upd_psc_sel, w_dly_upd_psc_zero, w_dly_irq_en,
          w_dly_irq_inj, w_dly_ovf_event, w_dly_cap_wait_event, w_dly_cmp_ovf_event,
          w_dly_dma_err_event} = w_in_dly;

  // Copy of the timing core
  m_vlsit_timer_core #(
    .PARA_CAPTURE_COUNT (PARA_CAPTURE_COUNT),
    .PARA_OUTPUT_COUNT  (PARA_OUTPUT_COUNT),
    .PARA_COUNTER_WIDTH (PARA_COUNTER_WIDTH)
  ) u_core_copy (
    .i_clk_timer       (i_clk_timer),
    .i_rst_n_timer     (reg_rst_n_copy),
    .i_reg_wr_en       (w_dly_reg_wr_en),
    .i_reg_wr_addr     (w_dly_reg_wr_addr),
    .i_reg_rd_en       (w_dly_reg_rd_en),
    .i_reg_rd_addr     (w_dly_reg_rd_addr),
    .i_ctrl            (w_dly_ctrl),
    .i_ch_cfg          (w_dly_ch_cfg),
    .i_pi_cfg          (w_dly_pi_cfg),
    .i_period          (i_period),
    .i_prescale        (i_prescale),
    .i_compare         (i_compare),
    .i_timeout         (i_timeout),
    .i_opm_width       (i_opm_width),
    .i_capture_sync    (w_dly_capture_sync),
    .i_dbg_halt_sync   (w_dly_dbg_halt_sync),
    .i_upd_valid       (w_dly_upd_valid),
    .i_upd_count       (w_dly_upd_count),
    .i_upd_tag         (w_dly_upd_tag),
    .i_upd_value       (w_dly_upd_value),
    .i_upd_period_sel  (w_dly_upd_period_sel),
    .i_upd_period_zero (w_dly_upd_period_zero),
    .i_upd_psc_sel     (w_dly_upd_psc_sel),
    .i_upd_psc_zero    (w_dly_upd_psc_zero),
    .i_raw             (reg_raw_copy),
    .i_irq_en          (w_dly_irq_en),
    .i_irq_inj         (w_dly_irq_inj),
    .i_pwm_valid       (reg_pi_sts_copy[3:0]),
    .o_raw_set         (w_cp_raw_set),
    .o_pi_sts_set      (w_cp_pi_sts_set),
    .o_irq_sts         (w_cp_irq_sts),
    .o_irq_timer       (w_cp_irq_timer),
    .i_ovf_event       (w_dly_ovf_event),
    .i_cap_wait_event  (w_dly_cap_wait_event),
    .i_cmp_ovf_event   (w_dly_cmp_ovf_event),
    .i_dma_err_event   (w_dly_dma_err_event),
    .o_timer_nxt       (w_cp_timer_nxt),
    .o_count           (w_cp_count),
    .o_cap_event       (w_cp_cap_event),
    .o_cap_rising      (w_cp_cap_rising),
    .o_commit_event    (w_cp_commit_event),
    .o_cnt_read        (w_cp_cnt_read),
    .o_opm_busy        (w_cp_opm_busy),
    .o_opm_armed       (w_cp_opm_armed),
    .o_pwm_period      (w_cp_pwm_period),
    .o_pwm_width       (w_cp_pwm_width)
  );

  // Copy of the sticky flags: a write of one clears, and an event in the same clock wins. The write
  // comes from the checked request flops, not from the register block.
  assign w_raw_w1c[31:0]  = {32{i_raw_wr & (i_raw_wr_addr == LPARA_ADDR_RAW0[15:0])}} & i_raw_wdata;
  assign w_raw_w1c[39:32] = {8{i_raw_wr & (i_raw_wr_addr == LPARA_ADDR_RAW1[15:0])}} &
                            i_raw_wdata[7:0];
  // Software clear of the PWM-input status bits
  assign w_pi_w1c         = {8{i_raw_wr & (i_raw_wr_addr == LPARA_ADDR_PI_STS[15:0])}} &
                            i_raw_wdata[7:0];
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (32'd48)
  ) u_dly_w1c (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        ({w_raw_w1c, w_pi_w1c}),
    .o_data        ({w_raw_w1c_dly, w_pi_w1c_dly})
  );
  // Copy of the raw flags; a new event wins over a clear
  always_ff @(posedge i_clk_timer, negedge reg_rst_n_copy) begin : p_ff_flag_copy
    if (!reg_rst_n_copy) begin
      reg_raw_copy    <= '0;
      reg_pi_sts_copy <= '0;
      reg_pin_copy    <= '0;
    end else begin
      reg_raw_copy    <= (reg_raw_copy & ~w_raw_w1c_dly) | w_cp_raw_set;
      reg_pi_sts_copy <= (reg_pi_sts_copy & ~w_pi_w1c_dly) | w_cp_pi_sts_set;
      reg_pin_copy    <= w_cp_timer_nxt;
    end
  end

  // Group 0: the timer pins behind their flops. They have the safe levels during an alarm, so the
  // comparison stops until the delayed pins show the normal levels again.
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (PARA_OUTPUT_COUNT)
  ) u_dly_pin (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (i_main_pin),
    .o_data        (w_pin_dly)
  );
  // Copy of the pin flops, and the masks of the pin and result compare
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_mask
    if (!i_rst_n_timer) begin
      reg_safe_sel_dly <= '0;
      reg_pwm_new      <= 1'b0;
    end else begin
      reg_safe_sel_dly <= {reg_safe_sel_dly[2:0], i_safe_sel};
      reg_pwm_new      <= (|i_main_pi_sts_set[3:0]);
    end
  end
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (PARA_OUTPUT_COUNT)
  ) u_cmp_pin (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en & ~i_safe_sel & (reg_safe_sel_dly == '0)),
    .i_inject      (i_inj & (i_inj_idx == 7'd0)),
    .i_main        (w_pin_dly),
    .i_copy        (reg_pin_copy),
    .o_mismatch    (w_mismatch[0])
  );

  // Group 1: count, capture events and the event that applies pending values
  assign w_cap_main = {i_main_count, i_main_cap_event, i_main_cap_rising, i_main_commit_event};
  assign w_cap_copy = {w_cp_count, w_cp_cap_event, w_cp_cap_rising, w_cp_commit_event};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_CAP_W)
  ) u_dly_cap (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_cap_main),
    .o_data        (w_cap_dly)
  );
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_CAP_W)
  ) u_cmp_cap (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en),
    .i_inject      (i_inj & (i_inj_idx == 7'd1)),
    .i_main        (w_cap_dly),
    .i_copy        (w_cap_copy),
    .o_mismatch    (w_mismatch[1])
  );

  // Group 2: PWM-input results. A result stays until software takes it, so it is compared without a
  // delay, except in the two clocks in which only the main logic has the new one.
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_PWM_W)
  ) u_cmp_pwm (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en & ~reg_pwm_new & ~(|i_main_pi_sts_set[3:0])),
    .i_inject      (i_inj & (i_inj_idx == 7'd2)),
    .i_main        ({i_main_pwm_period, i_main_pwm_width}),
    .i_copy        ({w_cp_pwm_period, w_cp_pwm_width}),
    .o_mismatch    (w_mismatch[2])
  );

  // Group 3: count and status words for software
  assign w_sts_main = {i_main_cnt_read, i_main_opm_busy, i_main_opm_armed};
  assign w_sts_copy = {w_cp_cnt_read, w_cp_opm_busy, w_cp_opm_armed};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_STS_W)
  ) u_dly_sts (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_sts_main),
    .o_data        (w_sts_dly)
  );
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_STS_W)
  ) u_cmp_sts (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en),
    .i_inject      (i_inj & (i_inj_idx == 7'd3)),
    .i_main        (w_sts_dly),
    .i_copy        (w_sts_copy),
    .o_mismatch    (w_mismatch[3])
  );

  // Group 4: flag events, raw interrupt flags, PWM-input flags and the interrupt output
  assign w_irq_main = {i_main_raw_set, i_main_pi_sts_set, i_main_irq_sts, i_main_irq_timer, i_raw,
            i_pi_sts};
  // Interrupt signals of the copy, in the order of the main group
  assign w_irq_copy = {w_cp_raw_set, w_cp_pi_sts_set, w_cp_irq_sts, w_cp_irq_timer, reg_raw_copy,
            reg_pi_sts_copy};
  m_vlsit_timer_delay2 #(
    .PARA_DATA_W (LPARA_IRQ_W)
  ) u_dly_irq (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_data        (w_irq_main),
    .o_data        (w_irq_dly)
  );
  m_vlsit_timer_dcls_cmp #(
    .PARA_DATA_W (LPARA_IRQ_W)
  ) u_cmp_irq (
    .i_clk_timer   (i_clk_timer),
    .i_rst_n_timer (i_rst_n_timer),
    .i_enable      (reg_cmp_en),
    .i_inject      (i_inj & (i_inj_idx == 7'd4)),
    .i_main        (w_irq_dly),
    .i_copy        (w_irq_copy),
    .o_mismatch    (w_mismatch[4])
  );

  // Result of all groups. An injected error acts for one clock.
  assign o_alarm    = (|w_mismatch);
  assign o_inj_done = i_inj;

endmodule
