/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Register block of the Timer IP: the generated CSR with its fields gathered in
 *                words. The configuration words and the other words are in address order, so
 *                the register code check (SM-02) and the read code (SM-06) can use them by
 *                index. It also holds the version and the capability constants and the hardware
 *                clears of the command bits (REQ-SAFE-001, DEC-053).
 */
`timescale 1ns/1ps

module m_vlsit_timer_csr_map #(
  // Parameter Description: number of capture inputs, shown in tmr_param.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_CAPTURE_COUNT = 32'd4,
  // Parameter Description: number of outputs, shown in tmr_param.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_OUTPUT_COUNT = 32'd4,
  // Parameter Description: counter width, shown in tmr_param.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  // Parameter Description: selects same-clock or unrelated APB and Timer clocks.
  // Parameter values: 0 (same net) or 1 (asynchronous); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASYNC = 32'd0,
  // Parameter Description: safety mechanism set, shown in tmr_safe_cap.
  // Parameter values: 0 (none), 1 (ASIL B set) or 2 (ASIL D set); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASIL_TARGET = 32'd0,
  localparam logic [31:0] LPARA_CFG_CNT = 32'd69,
  localparam logic [31:0] LPARA_STS_CNT = 32'd38,
  localparam logic [31:0] LPARA_VERSION = 32'h0000_1700,  // major 0, minor 23, patch 0
  localparam logic [31:0] LPARA_SAFE_CAP = (PARA_ASIL_TARGET == 32'd2) ? 32'h00ff_0002 :
                                           (PARA_ASIL_TARGET == 32'd1) ? 32'h00b7_0001 : 32'd0
) (
  // Clocks and synchronized resets
  input  wire                                i_clk_apb,
  input  wire                                i_rst_n_apb,
  input  wire                                i_clk_timer,
  input  wire                                i_rst_n_timer,

  // APB access of the register block
  input  wire                                i_psel,
  input  wire                                i_penable,
  input  wire                                i_pwrite,
  input  wire  [15:0]                        i_paddr,
  input  wire  [31:0]                        i_pwdata,
  input  wire  [3:0]                         i_pstrb,
  input  wire  [2:0]                         i_pprot,
  output logic                               o_pready,
  output logic                               o_pslverr,
  output logic [31:0]                        o_prdata,

  // Register access events
  output logic                               o_reg_rd_en,
  output logic [15:0]                        o_reg_rd_addr,
  output logic                               o_reg_wr_en,
  output logic [15:0]                        o_reg_wr_addr,

  // Register words in address order: configuration words, then all other words
  output logic [LPARA_CFG_CNT-1:0][31:0]     o_cfg,
  output logic [LPARA_STS_CNT-1:0][31:0]     o_sts,

  // Fields of the configuration words for the timing core and the control logic
  output logic [4:0]                         o_ctrl,
  output logic [7:0]                         o_dma_cfg,
  output logic [7:0][24:0]                   o_ch_cfg,
  output logic [19:0]                        o_pi_cfg,
  output logic [39:0]                        o_irq_en,
  output logic [39:0]                        o_irq_inj,
  output logic [PARA_COUNTER_WIDTH-1:0]      o_period,
  output logic [15:0]                        o_prescale,
  output logic [7:0][PARA_COUNTER_WIDTH-1:0] o_compare,
  output logic [7:0][PARA_COUNTER_WIDTH-1:0] o_timeout,
  output logic [7:0][PARA_COUNTER_WIDTH-1:0] o_opm_width,

  // Sticky flags {tmr_irq_raw1, tmr_irq_raw0}, tmr_pi_sts and tmr_alm with their set events
  output logic [39:0]                        o_raw,
  input  wire  [39:0]                        i_raw_set,
  output logic [7:0]                         o_pi_sts,
  input  wire  [7:0]                         i_pi_sts_set,
  output logic [8:0]                         o_alm,
  input  wire  [8:0]                         i_alm_set,

  // Commands and their hardware clear
  output logic                               o_cap_pop,
  input  wire                                i_cap_clr_done,
  input  wire                                i_cmp_clr_done,
  output logic [15:0]                        o_err_key,
  output logic [8:0]                         o_err_sel,
  output logic [6:0]                         o_err_idx,
  input  wire                                i_err_clr,
  input  wire  [1:0]                         i_err_sts,

  // Status values
  input  wire  [63:0]                        i_cnt,
  input  wire  [31:0]                        i_cap_lvl,
  input  wire  [11:0]                        i_dma_lvl,
  input  wire  [15:0]                        i_opm_sts,
  input  wire  [39:0]                        i_irq_sts,
  input  wire  [3:0][63:0]                   i_pwm_period,
  input  wire  [3:0][63:0]                   i_pwm_width,
  input  wire  [5:0]                         i_dma_sts,
  input  wire  [5:0]                         i_cap_tag,
  input  wire  [63:0]                        i_cap_dat
);

  // Field outputs of the configuration registers, one vector for each register
  logic [4:0] w_ctrl;
  logic [31:0] w_period;
  logic [31:0] w_period_hi;
  logic [15:0] w_prescale;
  logic [7:0] w_dma_cfg;
  logic [24:0] w_ch0_cfg;
  logic [24:0] w_ch1_cfg;
  logic [24:0] w_ch2_cfg;
  logic [24:0] w_ch3_cfg;
  logic [24:0] w_ch4_cfg;
  logic [24:0] w_ch5_cfg;
  logic [24:0] w_ch6_cfg;
  logic [24:0] w_ch7_cfg;
  logic [31:0] w_ch0_cmp;
  logic [31:0] w_c0_cmp_h;
  logic [31:0] w_ch1_cmp;
  logic [31:0] w_c1_cmp_h;
  logic [31:0] w_ch2_cmp;
  logic [31:0] w_c2_cmp_h;
  logic [31:0] w_ch3_cmp;
  logic [31:0] w_c3_cmp_h;
  logic [31:0] w_ch4_cmp;
  logic [31:0] w_c4_cmp_h;
  logic [31:0] w_ch5_cmp;
  logic [31:0] w_c5_cmp_h;
  logic [31:0] w_ch6_cmp;
  logic [31:0] w_c6_cmp_h;
  logic [31:0] w_ch7_cmp;
  logic [31:0] w_c7_cmp_h;
  logic [31:0] w_irq_en0;
  logic [31:0] w_irq_inj0;
  logic [7:0] w_irq_en1;
  logic [7:0] w_irq_inj1;
  logic [31:0] w_c0_tout;
  logic [31:0] w_c0_tout_h;
  logic [31:0] w_c1_tout;
  logic [31:0] w_c1_tout_h;
  logic [31:0] w_c2_tout;
  logic [31:0] w_c2_tout_h;
  logic [31:0] w_c3_tout;
  logic [31:0] w_c3_tout_h;
  logic [31:0] w_c4_tout;
  logic [31:0] w_c4_tout_h;
  logic [31:0] w_c5_tout;
  logic [31:0] w_c5_tout_h;
  logic [31:0] w_c6_tout;
  logic [31:0] w_c6_tout_h;
  logic [31:0] w_c7_tout;
  logic [31:0] w_c7_tout_h;
  logic [19:0] w_pi_cfg;
  logic [31:0] w_c0_ow;
  logic [31:0] w_c0_ow_h;
  logic [31:0] w_c1_ow;
  logic [31:0] w_c1_ow_h;
  logic [31:0] w_c2_ow;
  logic [31:0] w_c2_ow_h;
  logic [31:0] w_c3_ow;
  logic [31:0] w_c3_ow_h;
  logic [31:0] w_c4_ow;
  logic [31:0] w_c4_ow_h;
  logic [31:0] w_c5_ow;
  logic [31:0] w_c5_ow_h;
  logic [31:0] w_c6_ow;
  logic [31:0] w_c6_ow_h;
  logic [31:0] w_c7_ow;
  logic [31:0] w_c7_ow_h;
  logic [7:0] w_safe_lvl;
  logic [23:0] w_wdt_apb;
  logic [23:0] w_wdt_dma;

  // Register address after the build check
  logic [15:0] w_paddr;
  logic w_safe_addr;

  // The registers 0x0190 to 0x01ac exist only in a safety build. Without one, address bit 6 moves
  // them to 0x01d0 to 0x01ec, which has no register: a read gives 0 and a write does nothing.
  assign w_safe_addr = (PARA_ASIL_TARGET == 32'd0) &
                       ((i_paddr[15:4] == 12'h019) | (i_paddr[15:4] == 12'h01a));
  // Address of the generated register block
  assign w_paddr     = {i_paddr[15:7], i_paddr[6] | w_safe_addr, i_paddr[5:0]};

  // Configuration words in address order; reserved bits are 0.
  assign o_cfg[0] = {27'd0, w_ctrl};
  assign o_cfg[1] = w_period;
  assign o_cfg[2] = w_period_hi;
  assign o_cfg[3] = {16'd0, w_prescale};
  assign o_cfg[4] = {24'd0, w_dma_cfg};
  assign o_cfg[5] = {7'd0, w_ch0_cfg};
  assign o_cfg[6] = {7'd0, w_ch1_cfg};
  assign o_cfg[7] = {7'd0, w_ch2_cfg};
  assign o_cfg[8] = {7'd0, w_ch3_cfg};
  assign o_cfg[9] = {7'd0, w_ch4_cfg};
  assign o_cfg[10] = {7'd0, w_ch5_cfg};
  assign o_cfg[11] = {7'd0, w_ch6_cfg};
  assign o_cfg[12] = {7'd0, w_ch7_cfg};
  assign o_cfg[13] = w_ch0_cmp;
  assign o_cfg[14] = w_c0_cmp_h;
  assign o_cfg[15] = w_ch1_cmp;
  assign o_cfg[16] = w_c1_cmp_h;
  assign o_cfg[17] = w_ch2_cmp;
  assign o_cfg[18] = w_c2_cmp_h;
  assign o_cfg[19] = w_ch3_cmp;
  assign o_cfg[20] = w_c3_cmp_h;
  assign o_cfg[21] = w_ch4_cmp;
  assign o_cfg[22] = w_c4_cmp_h;
  assign o_cfg[23] = w_ch5_cmp;
  assign o_cfg[24] = w_c5_cmp_h;
  assign o_cfg[25] = w_ch6_cmp;
  assign o_cfg[26] = w_c6_cmp_h;
  assign o_cfg[27] = w_ch7_cmp;
  assign o_cfg[28] = w_c7_cmp_h;
  assign o_cfg[29] = w_irq_en0;
  assign o_cfg[30] = w_irq_inj0;
  assign o_cfg[31] = {24'd0, w_irq_en1};
  assign o_cfg[32] = {24'd0, w_irq_inj1};
  assign o_cfg[33] = w_c0_tout;
  assign o_cfg[34] = w_c0_tout_h;
  assign o_cfg[35] = w_c1_tout;
  assign o_cfg[36] = w_c1_tout_h;
  assign o_cfg[37] = w_c2_tout;
  assign o_cfg[38] = w_c2_tout_h;
  assign o_cfg[39] = w_c3_tout;
  assign o_cfg[40] = w_c3_tout_h;
  assign o_cfg[41] = w_c4_tout;
  assign o_cfg[42] = w_c4_tout_h;
  assign o_cfg[43] = w_c5_tout;
  assign o_cfg[44] = w_c5_tout_h;
  assign o_cfg[45] = w_c6_tout;
  assign o_cfg[46] = w_c6_tout_h;
  assign o_cfg[47] = w_c7_tout;
  assign o_cfg[48] = w_c7_tout_h;
  assign o_cfg[49] = {12'd0, w_pi_cfg};
  assign o_cfg[50] = w_c0_ow;
  assign o_cfg[51] = w_c0_ow_h;
  assign o_cfg[52] = w_c1_ow;
  assign o_cfg[53] = w_c1_ow_h;
  assign o_cfg[54] = w_c2_ow;
  assign o_cfg[55] = w_c2_ow_h;
  assign o_cfg[56] = w_c3_ow;
  assign o_cfg[57] = w_c3_ow_h;
  assign o_cfg[58] = w_c4_ow;
  assign o_cfg[59] = w_c4_ow_h;
  assign o_cfg[60] = w_c5_ow;
  assign o_cfg[61] = w_c5_ow_h;
  assign o_cfg[62] = w_c6_ow;
  assign o_cfg[63] = w_c6_ow_h;
  assign o_cfg[64] = w_c7_ow;
  assign o_cfg[65] = w_c7_ow_h;
  assign o_cfg[66] = {24'd0, w_safe_lvl};
  assign o_cfg[67] = {8'd0, w_wdt_apb};
  assign o_cfg[68] = {8'd0, w_wdt_dma};

  // Status, flag and command words in address order; reserved bits are 0.
  assign o_sts[0] = i_cnt[31:0];
  assign o_sts[1] = i_cnt[63:32];
  assign o_sts[2] = i_cap_lvl;
  assign o_sts[3] = {20'd0, i_dma_lvl};
  assign o_sts[4] = {16'd0, i_opm_sts};
  assign o_sts[5] = o_raw[31:0];
  assign o_sts[6] = i_irq_sts[31:0];
  assign o_sts[7] = {24'd0, o_raw[39:32]};
  assign o_sts[8] = {24'd0, i_irq_sts[39:32]};
  assign o_sts[9] = i_pwm_period[0][31:0];
  assign o_sts[10] = i_pwm_period[0][63:32];
  assign o_sts[11] = i_pwm_width[0][31:0];
  assign o_sts[12] = i_pwm_width[0][63:32];
  assign o_sts[13] = i_pwm_period[1][31:0];
  assign o_sts[14] = i_pwm_period[1][63:32];
  assign o_sts[15] = i_pwm_width[1][31:0];
  assign o_sts[16] = i_pwm_width[1][63:32];
  assign o_sts[17] = i_pwm_period[2][31:0];
  assign o_sts[18] = i_pwm_period[2][63:32];
  assign o_sts[19] = i_pwm_width[2][31:0];
  assign o_sts[20] = i_pwm_width[2][63:32];
  assign o_sts[21] = i_pwm_period[3][31:0];
  assign o_sts[22] = i_pwm_period[3][63:32];
  assign o_sts[23] = i_pwm_width[3][31:0];
  assign o_sts[24] = i_pwm_width[3][63:32];
  assign o_sts[25] = {24'd0, o_pi_sts};
  assign o_sts[26] = {26'd0, i_dma_sts};
  assign o_sts[27] = LPARA_VERSION;
  assign o_sts[28] = {22'd0, (PARA_ASYNC == 32'd1), (PARA_COUNTER_WIDTH == 32'd64),
                       PARA_OUTPUT_COUNT[3:0], PARA_CAPTURE_COUNT[3:0]};
  // Capture tag register: valid, edge type and channel
  assign o_sts[29] = {i_cap_tag[5], 26'd0, i_cap_tag[4:0]};
  assign o_sts[30] = i_cap_dat[31:0];
  assign o_sts[31] = i_cap_dat[63:32];
  assign o_sts[32] = {31'd0, o_cap_pop};
  assign o_sts[33] = LPARA_SAFE_CAP;
  assign o_sts[34] = {23'd0, o_alm};
  assign o_sts[35] = {16'd0, o_err_key};
  assign o_sts[36] = {9'd0, o_err_idx, 7'd0, o_err_sel};
  assign o_sts[37] = {30'd0, i_err_sts};

  // Field view of the configuration words. A 32-bit build does not use the high value words.
  assign o_ctrl     = o_cfg[0][4:0];
  assign o_dma_cfg  = o_cfg[4][7:0];
  assign o_pi_cfg   = o_cfg[49][19:0];
  assign o_irq_en   = {o_cfg[31][7:0], o_cfg[29]};
  assign o_irq_inj  = {o_cfg[32][7:0], o_cfg[30]};
  assign o_period   = PARA_COUNTER_WIDTH'({o_cfg[2], o_cfg[1]});
  assign o_prescale = o_cfg[3][15:0];
  generate
    for (genvar gen_ch = 0; gen_ch < 8; gen_ch++) begin : gen_ch_fields
      // Fields of each channel
      assign o_ch_cfg[gen_ch]    = o_cfg[5+gen_ch][24:0];
      assign o_compare[gen_ch]   = PARA_COUNTER_WIDTH'({o_cfg[14+2*gen_ch], o_cfg[13+2*gen_ch]});
      assign o_timeout[gen_ch]   = PARA_COUNTER_WIDTH'({o_cfg[34+2*gen_ch], o_cfg[33+2*gen_ch]});
      assign o_opm_width[gen_ch] = PARA_COUNTER_WIDTH'({o_cfg[51+2*gen_ch], o_cfg[50+2*gen_ch]});
    end
  endgenerate

  // Generated register bank; the APB side can cross independently to the Timer register clock.
  m_vlsit_csr_timer #(
    .PARA_ASYNCHRONOUS (PARA_ASYNC)
  ) u_timer_csr (
    .i_clk_apb                      (i_clk_apb),
    .i_rst_n_apb                    (i_rst_n_apb),
    .i_clk_reg                      (i_clk_timer),
    .i_rst_n_reg                    (i_rst_n_timer),
    .i_apb_psel                     (i_psel),
    .i_apb_penable                  (i_penable),
    .i_apb_pwrite                   (i_pwrite),
    .i_apb_paddr                    (w_paddr),
    .i_apb_pwdata                   (i_pwdata),
    .i_apb_pstrb                    (i_pstrb),
    .i_apb_pprot                    (i_pprot),
    .o_apb_pready                   (o_pready),
    .o_apb_pslverr                  (o_pslverr),
    .o_apb_prdata                   (o_prdata),
    .i_protect_en                   (1'b0),
    .i_slverr_en                    (1'b1),
    .o_reg_rd_en                    (o_reg_rd_en),
    .o_reg_rd_addr                  (o_reg_rd_addr),
    .o_reg_wr_en                    (o_reg_wr_en),
    .o_reg_wr_addr                  (o_reg_wr_addr),
    .o_tmr_ctrl_timer_en            (w_ctrl[0]),
    .o_tmr_ctrl_dir_down            (w_ctrl[1]),
    .o_tmr_ctrl_upd_hold            (w_ctrl[2]),
    .o_tmr_ctrl_load                (w_ctrl[3]),
    .i_hw_wdata_tmr_ctrl_load       (1'b0),
    .i_hw_we_tmr_ctrl_load          (w_ctrl[3]),
    .o_tmr_ctrl_dbg_en              (w_ctrl[4]),
    .o_tmr_period_period            (w_period),
    .o_tmr_period_hi_period_hi      (w_period_hi),
    .o_tmr_prescale_psc             (w_prescale[15:0]),
    .o_tmr_dma_cfg_cap_rec_cnt      (w_dma_cfg[1:0]),
    .o_tmr_dma_cfg_cmp_rec_cnt      (w_dma_cfg[3:2]),
    .o_tmr_dma_cfg_cap_clr          (w_dma_cfg[4]),
    .i_hw_wdata_tmr_dma_cfg_cap_clr (1'b0),
    .i_hw_we_tmr_dma_cfg_cap_clr    (i_cap_clr_done),
    .o_tmr_dma_cfg_cmp_clr          (w_dma_cfg[5]),
    .i_hw_wdata_tmr_dma_cfg_cmp_clr (1'b0),
    .i_hw_we_tmr_dma_cfg_cmp_clr    (i_cmp_clr_done),
    .o_tmr_dma_cfg_cap_en           (w_dma_cfg[6]),
    .o_tmr_dma_cfg_cmp_en           (w_dma_cfg[7]),
    .o_tmr_ch0_cfg_mode             (w_ch0_cfg[2:0]),
    .o_tmr_ch0_cfg_edge_sel         (w_ch0_cfg[4:3]),
    .o_tmr_ch0_cfg_sample_div       (w_ch0_cfg[7:5]),
    .o_tmr_ch0_cfg_sample_n         (w_ch0_cfg[11:8]),
    .o_tmr_ch0_cfg_cmp_action       (w_ch0_cfg[13:12]),
    .o_tmr_ch0_cfg_out_pol          (w_ch0_cfg[14]),
    .o_tmr_ch0_cfg_idle_level       (w_ch0_cfg[15]),
    .o_tmr_ch0_cfg_force_en         (w_ch0_cfg[16]),
    .o_tmr_ch0_cfg_force_val        (w_ch0_cfg[17]),
    .o_tmr_ch0_cfg_timeout_en       (w_ch0_cfg[18]),
    .o_tmr_ch0_cfg_tout_start       (w_ch0_cfg[19]),
    .o_tmr_ch0_cfg_trig_sel         (w_ch0_cfg[22:20]),
    .o_tmr_ch0_cfg_sw_arm_en        (w_ch0_cfg[23]),
    .o_tmr_ch0_cfg_arm_cmd          (w_ch0_cfg[24]),
    .o_tmr_ch1_cfg_mode             (w_ch1_cfg[2:0]),
    .o_tmr_ch1_cfg_edge_sel         (w_ch1_cfg[4:3]),
    .o_tmr_ch1_cfg_sample_div       (w_ch1_cfg[7:5]),
    .o_tmr_ch1_cfg_sample_n         (w_ch1_cfg[11:8]),
    .o_tmr_ch1_cfg_cmp_action       (w_ch1_cfg[13:12]),
    .o_tmr_ch1_cfg_out_pol          (w_ch1_cfg[14]),
    .o_tmr_ch1_cfg_idle_level       (w_ch1_cfg[15]),
    .o_tmr_ch1_cfg_force_en         (w_ch1_cfg[16]),
    .o_tmr_ch1_cfg_force_val        (w_ch1_cfg[17]),
    .o_tmr_ch1_cfg_timeout_en       (w_ch1_cfg[18]),
    .o_tmr_ch1_cfg_tout_start       (w_ch1_cfg[19]),
    .o_tmr_ch1_cfg_trig_sel         (w_ch1_cfg[22:20]),
    .o_tmr_ch1_cfg_sw_arm_en        (w_ch1_cfg[23]),
    .o_tmr_ch1_cfg_arm_cmd          (w_ch1_cfg[24]),
    .o_tmr_ch2_cfg_mode             (w_ch2_cfg[2:0]),
    .o_tmr_ch2_cfg_edge_sel         (w_ch2_cfg[4:3]),
    .o_tmr_ch2_cfg_sample_div       (w_ch2_cfg[7:5]),
    .o_tmr_ch2_cfg_sample_n         (w_ch2_cfg[11:8]),
    .o_tmr_ch2_cfg_cmp_action       (w_ch2_cfg[13:12]),
    .o_tmr_ch2_cfg_out_pol          (w_ch2_cfg[14]),
    .o_tmr_ch2_cfg_idle_level       (w_ch2_cfg[15]),
    .o_tmr_ch2_cfg_force_en         (w_ch2_cfg[16]),
    .o_tmr_ch2_cfg_force_val        (w_ch2_cfg[17]),
    .o_tmr_ch2_cfg_timeout_en       (w_ch2_cfg[18]),
    .o_tmr_ch2_cfg_tout_start       (w_ch2_cfg[19]),
    .o_tmr_ch2_cfg_trig_sel         (w_ch2_cfg[22:20]),
    .o_tmr_ch2_cfg_sw_arm_en        (w_ch2_cfg[23]),
    .o_tmr_ch2_cfg_arm_cmd          (w_ch2_cfg[24]),
    .o_tmr_ch3_cfg_mode             (w_ch3_cfg[2:0]),
    .o_tmr_ch3_cfg_edge_sel         (w_ch3_cfg[4:3]),
    .o_tmr_ch3_cfg_sample_div       (w_ch3_cfg[7:5]),
    .o_tmr_ch3_cfg_sample_n         (w_ch3_cfg[11:8]),
    .o_tmr_ch3_cfg_cmp_action       (w_ch3_cfg[13:12]),
    .o_tmr_ch3_cfg_out_pol          (w_ch3_cfg[14]),
    .o_tmr_ch3_cfg_idle_level       (w_ch3_cfg[15]),
    .o_tmr_ch3_cfg_force_en         (w_ch3_cfg[16]),
    .o_tmr_ch3_cfg_force_val        (w_ch3_cfg[17]),
    .o_tmr_ch3_cfg_timeout_en       (w_ch3_cfg[18]),
    .o_tmr_ch3_cfg_tout_start       (w_ch3_cfg[19]),
    .o_tmr_ch3_cfg_trig_sel         (w_ch3_cfg[22:20]),
    .o_tmr_ch3_cfg_sw_arm_en        (w_ch3_cfg[23]),
    .o_tmr_ch3_cfg_arm_cmd          (w_ch3_cfg[24]),
    .o_tmr_ch4_cfg_mode             (w_ch4_cfg[2:0]),
    .o_tmr_ch4_cfg_edge_sel         (w_ch4_cfg[4:3]),
    .o_tmr_ch4_cfg_sample_div       (w_ch4_cfg[7:5]),
    .o_tmr_ch4_cfg_sample_n         (w_ch4_cfg[11:8]),
    .o_tmr_ch4_cfg_cmp_action       (w_ch4_cfg[13:12]),
    .o_tmr_ch4_cfg_out_pol          (w_ch4_cfg[14]),
    .o_tmr_ch4_cfg_idle_level       (w_ch4_cfg[15]),
    .o_tmr_ch4_cfg_force_en         (w_ch4_cfg[16]),
    .o_tmr_ch4_cfg_force_val        (w_ch4_cfg[17]),
    .o_tmr_ch4_cfg_timeout_en       (w_ch4_cfg[18]),
    .o_tmr_ch4_cfg_tout_start       (w_ch4_cfg[19]),
    .o_tmr_ch4_cfg_trig_sel         (w_ch4_cfg[22:20]),
    .o_tmr_ch4_cfg_sw_arm_en        (w_ch4_cfg[23]),
    .o_tmr_ch4_cfg_arm_cmd          (w_ch4_cfg[24]),
    .o_tmr_ch5_cfg_mode             (w_ch5_cfg[2:0]),
    .o_tmr_ch5_cfg_edge_sel         (w_ch5_cfg[4:3]),
    .o_tmr_ch5_cfg_sample_div       (w_ch5_cfg[7:5]),
    .o_tmr_ch5_cfg_sample_n         (w_ch5_cfg[11:8]),
    .o_tmr_ch5_cfg_cmp_action       (w_ch5_cfg[13:12]),
    .o_tmr_ch5_cfg_out_pol          (w_ch5_cfg[14]),
    .o_tmr_ch5_cfg_idle_level       (w_ch5_cfg[15]),
    .o_tmr_ch5_cfg_force_en         (w_ch5_cfg[16]),
    .o_tmr_ch5_cfg_force_val        (w_ch5_cfg[17]),
    .o_tmr_ch5_cfg_timeout_en       (w_ch5_cfg[18]),
    .o_tmr_ch5_cfg_tout_start       (w_ch5_cfg[19]),
    .o_tmr_ch5_cfg_trig_sel         (w_ch5_cfg[22:20]),
    .o_tmr_ch5_cfg_sw_arm_en        (w_ch5_cfg[23]),
    .o_tmr_ch5_cfg_arm_cmd          (w_ch5_cfg[24]),
    .o_tmr_ch6_cfg_mode             (w_ch6_cfg[2:0]),
    .o_tmr_ch6_cfg_edge_sel         (w_ch6_cfg[4:3]),
    .o_tmr_ch6_cfg_sample_div       (w_ch6_cfg[7:5]),
    .o_tmr_ch6_cfg_sample_n         (w_ch6_cfg[11:8]),
    .o_tmr_ch6_cfg_cmp_action       (w_ch6_cfg[13:12]),
    .o_tmr_ch6_cfg_out_pol          (w_ch6_cfg[14]),
    .o_tmr_ch6_cfg_idle_level       (w_ch6_cfg[15]),
    .o_tmr_ch6_cfg_force_en         (w_ch6_cfg[16]),
    .o_tmr_ch6_cfg_force_val        (w_ch6_cfg[17]),
    .o_tmr_ch6_cfg_timeout_en       (w_ch6_cfg[18]),
    .o_tmr_ch6_cfg_tout_start       (w_ch6_cfg[19]),
    .o_tmr_ch6_cfg_trig_sel         (w_ch6_cfg[22:20]),
    .o_tmr_ch6_cfg_sw_arm_en        (w_ch6_cfg[23]),
    .o_tmr_ch6_cfg_arm_cmd          (w_ch6_cfg[24]),
    .o_tmr_ch7_cfg_mode             (w_ch7_cfg[2:0]),
    .o_tmr_ch7_cfg_edge_sel         (w_ch7_cfg[4:3]),
    .o_tmr_ch7_cfg_sample_div       (w_ch7_cfg[7:5]),
    .o_tmr_ch7_cfg_sample_n         (w_ch7_cfg[11:8]),
    .o_tmr_ch7_cfg_cmp_action       (w_ch7_cfg[13:12]),
    .o_tmr_ch7_cfg_out_pol          (w_ch7_cfg[14]),
    .o_tmr_ch7_cfg_idle_level       (w_ch7_cfg[15]),
    .o_tmr_ch7_cfg_force_en         (w_ch7_cfg[16]),
    .o_tmr_ch7_cfg_force_val        (w_ch7_cfg[17]),
    .o_tmr_ch7_cfg_timeout_en       (w_ch7_cfg[18]),
    .o_tmr_ch7_cfg_tout_start       (w_ch7_cfg[19]),
    .o_tmr_ch7_cfg_trig_sel         (w_ch7_cfg[22:20]),
    .o_tmr_ch7_cfg_sw_arm_en        (w_ch7_cfg[23]),
    .o_tmr_ch7_cfg_arm_cmd          (w_ch7_cfg[24]),
    .o_tmr_ch0_cmp_value            (w_ch0_cmp),
    .o_tmr_c0_cmp_h_hi              (w_c0_cmp_h),
    .o_tmr_ch1_cmp_value            (w_ch1_cmp),
    .o_tmr_c1_cmp_h_hi              (w_c1_cmp_h),
    .o_tmr_ch2_cmp_value            (w_ch2_cmp),
    .o_tmr_c2_cmp_h_hi              (w_c2_cmp_h),
    .o_tmr_ch3_cmp_value            (w_ch3_cmp),
    .o_tmr_c3_cmp_h_hi              (w_c3_cmp_h),
    .o_tmr_ch4_cmp_value            (w_ch4_cmp),
    .o_tmr_c4_cmp_h_hi              (w_c4_cmp_h),
    .o_tmr_ch5_cmp_value            (w_ch5_cmp),
    .o_tmr_c5_cmp_h_hi              (w_c5_cmp_h),
    .o_tmr_ch6_cmp_value            (w_ch6_cmp),
    .o_tmr_c6_cmp_h_hi              (w_c6_cmp_h),
    .o_tmr_ch7_cmp_value            (w_ch7_cmp),
    .o_tmr_c7_cmp_h_hi              (w_c7_cmp_h),
    .i_tmr_cnt_value                (o_sts[0]),
    .i_tmr_cnt_hi_hi                (o_sts[1]),
    .i_tmr_cap_lvl_lvl_ch0          (o_sts[2][3:0]),
    .i_tmr_cap_lvl_lvl_ch1          (o_sts[2][7:4]),
    .i_tmr_cap_lvl_lvl_ch2          (o_sts[2][11:8]),
    .i_tmr_cap_lvl_lvl_ch3          (o_sts[2][15:12]),
    .i_tmr_cap_lvl_lvl_ch4          (o_sts[2][19:16]),
    .i_tmr_cap_lvl_lvl_ch5          (o_sts[2][23:20]),
    .i_tmr_cap_lvl_lvl_ch6          (o_sts[2][27:24]),
    .i_tmr_cap_lvl_lvl_ch7          (o_sts[2][31:28]),
    .i_tmr_dma_lvl_cap_lvl          (o_sts[3][2:0]),
    .i_tmr_dma_lvl_cmp_lvl          (o_sts[3][5:3]),
    .i_tmr_dma_lvl_cap_reserved     (o_sts[3][8:6]),
    .i_tmr_dma_lvl_cmp_reserved     (o_sts[3][11:9]),
    .i_tmr_opm_sts_busy_ch0         (o_sts[4][0]),
    .i_tmr_opm_sts_busy_ch1         (o_sts[4][1]),
    .i_tmr_opm_sts_busy_ch2         (o_sts[4][2]),
    .i_tmr_opm_sts_busy_ch3         (o_sts[4][3]),
    .i_tmr_opm_sts_busy_ch4         (o_sts[4][4]),
    .i_tmr_opm_sts_busy_ch5         (o_sts[4][5]),
    .i_tmr_opm_sts_busy_ch6         (o_sts[4][6]),
    .i_tmr_opm_sts_busy_ch7         (o_sts[4][7]),
    .i_tmr_opm_sts_armed_ch0        (o_sts[4][8]),
    .i_tmr_opm_sts_armed_ch1        (o_sts[4][9]),
    .i_tmr_opm_sts_armed_ch2        (o_sts[4][10]),
    .i_tmr_opm_sts_armed_ch3        (o_sts[4][11]),
    .i_tmr_opm_sts_armed_ch4        (o_sts[4][12]),
    .i_tmr_opm_sts_armed_ch5        (o_sts[4][13]),
    .i_tmr_opm_sts_armed_ch6        (o_sts[4][14]),
    .i_tmr_opm_sts_armed_ch7        (o_sts[4][15]),
    .o_tmr_irq_raw0_cap0            (o_raw[0]),
    .i_hw_wdata_tmr_irq_raw0_cap0   (i_raw_set[0]),
    .i_hw_we_tmr_irq_raw0_cap0      (i_raw_set[0]),
    .o_tmr_irq_raw0_cap1            (o_raw[1]),
    .i_hw_wdata_tmr_irq_raw0_cap1   (i_raw_set[1]),
    .i_hw_we_tmr_irq_raw0_cap1      (i_raw_set[1]),
    .o_tmr_irq_raw0_cap2            (o_raw[2]),
    .i_hw_wdata_tmr_irq_raw0_cap2   (i_raw_set[2]),
    .i_hw_we_tmr_irq_raw0_cap2      (i_raw_set[2]),
    .o_tmr_irq_raw0_cap3            (o_raw[3]),
    .i_hw_wdata_tmr_irq_raw0_cap3   (i_raw_set[3]),
    .i_hw_we_tmr_irq_raw0_cap3      (i_raw_set[3]),
    .o_tmr_irq_raw0_cap4            (o_raw[4]),
    .i_hw_wdata_tmr_irq_raw0_cap4   (i_raw_set[4]),
    .i_hw_we_tmr_irq_raw0_cap4      (i_raw_set[4]),
    .o_tmr_irq_raw0_cap5            (o_raw[5]),
    .i_hw_wdata_tmr_irq_raw0_cap5   (i_raw_set[5]),
    .i_hw_we_tmr_irq_raw0_cap5      (i_raw_set[5]),
    .o_tmr_irq_raw0_cap6            (o_raw[6]),
    .i_hw_wdata_tmr_irq_raw0_cap6   (i_raw_set[6]),
    .i_hw_we_tmr_irq_raw0_cap6      (i_raw_set[6]),
    .o_tmr_irq_raw0_cap7            (o_raw[7]),
    .i_hw_wdata_tmr_irq_raw0_cap7   (i_raw_set[7]),
    .i_hw_we_tmr_irq_raw0_cap7      (i_raw_set[7]),
    .o_tmr_irq_raw0_ovf0            (o_raw[8]),
    .i_hw_wdata_tmr_irq_raw0_ovf0   (i_raw_set[8]),
    .i_hw_we_tmr_irq_raw0_ovf0      (i_raw_set[8]),
    .o_tmr_irq_raw0_ovf1            (o_raw[9]),
    .i_hw_wdata_tmr_irq_raw0_ovf1   (i_raw_set[9]),
    .i_hw_we_tmr_irq_raw0_ovf1      (i_raw_set[9]),
    .o_tmr_irq_raw0_ovf2            (o_raw[10]),
    .i_hw_wdata_tmr_irq_raw0_ovf2   (i_raw_set[10]),
    .i_hw_we_tmr_irq_raw0_ovf2      (i_raw_set[10]),
    .o_tmr_irq_raw0_ovf3            (o_raw[11]),
    .i_hw_wdata_tmr_irq_raw0_ovf3   (i_raw_set[11]),
    .i_hw_we_tmr_irq_raw0_ovf3      (i_raw_set[11]),
    .o_tmr_irq_raw0_ovf4            (o_raw[12]),
    .i_hw_wdata_tmr_irq_raw0_ovf4   (i_raw_set[12]),
    .i_hw_we_tmr_irq_raw0_ovf4      (i_raw_set[12]),
    .o_tmr_irq_raw0_ovf5            (o_raw[13]),
    .i_hw_wdata_tmr_irq_raw0_ovf5   (i_raw_set[13]),
    .i_hw_we_tmr_irq_raw0_ovf5      (i_raw_set[13]),
    .o_tmr_irq_raw0_ovf6            (o_raw[14]),
    .i_hw_wdata_tmr_irq_raw0_ovf6   (i_raw_set[14]),
    .i_hw_we_tmr_irq_raw0_ovf6      (i_raw_set[14]),
    .o_tmr_irq_raw0_ovf7            (o_raw[15]),
    .i_hw_wdata_tmr_irq_raw0_ovf7   (i_raw_set[15]),
    .i_hw_we_tmr_irq_raw0_ovf7      (i_raw_set[15]),
    .o_tmr_irq_raw0_cmp0            (o_raw[16]),
    .i_hw_wdata_tmr_irq_raw0_cmp0   (i_raw_set[16]),
    .i_hw_we_tmr_irq_raw0_cmp0      (i_raw_set[16]),
    .o_tmr_irq_raw0_cmp1            (o_raw[17]),
    .i_hw_wdata_tmr_irq_raw0_cmp1   (i_raw_set[17]),
    .i_hw_we_tmr_irq_raw0_cmp1      (i_raw_set[17]),
    .o_tmr_irq_raw0_cmp2            (o_raw[18]),
    .i_hw_wdata_tmr_irq_raw0_cmp2   (i_raw_set[18]),
    .i_hw_we_tmr_irq_raw0_cmp2      (i_raw_set[18]),
    .o_tmr_irq_raw0_cmp3            (o_raw[19]),
    .i_hw_wdata_tmr_irq_raw0_cmp3   (i_raw_set[19]),
    .i_hw_we_tmr_irq_raw0_cmp3      (i_raw_set[19]),
    .o_tmr_irq_raw0_cmp4            (o_raw[20]),
    .i_hw_wdata_tmr_irq_raw0_cmp4   (i_raw_set[20]),
    .i_hw_we_tmr_irq_raw0_cmp4      (i_raw_set[20]),
    .o_tmr_irq_raw0_cmp5            (o_raw[21]),
    .i_hw_wdata_tmr_irq_raw0_cmp5   (i_raw_set[21]),
    .i_hw_we_tmr_irq_raw0_cmp5      (i_raw_set[21]),
    .o_tmr_irq_raw0_cmp6            (o_raw[22]),
    .i_hw_wdata_tmr_irq_raw0_cmp6   (i_raw_set[22]),
    .i_hw_we_tmr_irq_raw0_cmp6      (i_raw_set[22]),
    .o_tmr_irq_raw0_cmp7            (o_raw[23]),
    .i_hw_wdata_tmr_irq_raw0_cmp7   (i_raw_set[23]),
    .i_hw_we_tmr_irq_raw0_cmp7      (i_raw_set[23]),
    .o_tmr_irq_raw0_tout0           (o_raw[24]),
    .i_hw_wdata_tmr_irq_raw0_tout0  (i_raw_set[24]),
    .i_hw_we_tmr_irq_raw0_tout0     (i_raw_set[24]),
    .o_tmr_irq_raw0_tout1           (o_raw[25]),
    .i_hw_wdata_tmr_irq_raw0_tout1  (i_raw_set[25]),
    .i_hw_we_tmr_irq_raw0_tout1     (i_raw_set[25]),
    .o_tmr_irq_raw0_tout2           (o_raw[26]),
    .i_hw_wdata_tmr_irq_raw0_tout2  (i_raw_set[26]),
    .i_hw_we_tmr_irq_raw0_tout2     (i_raw_set[26]),
    .o_tmr_irq_raw0_tout3           (o_raw[27]),
    .i_hw_wdata_tmr_irq_raw0_tout3  (i_raw_set[27]),
    .i_hw_we_tmr_irq_raw0_tout3     (i_raw_set[27]),
    .o_tmr_irq_raw0_tout4           (o_raw[28]),
    .i_hw_wdata_tmr_irq_raw0_tout4  (i_raw_set[28]),
    .i_hw_we_tmr_irq_raw0_tout4     (i_raw_set[28]),
    .o_tmr_irq_raw0_tout5           (o_raw[29]),
    .i_hw_wdata_tmr_irq_raw0_tout5  (i_raw_set[29]),
    .i_hw_we_tmr_irq_raw0_tout5     (i_raw_set[29]),
    .o_tmr_irq_raw0_tout6           (o_raw[30]),
    .i_hw_wdata_tmr_irq_raw0_tout6  (i_raw_set[30]),
    .i_hw_we_tmr_irq_raw0_tout6     (i_raw_set[30]),
    .o_tmr_irq_raw0_tout7           (o_raw[31]),
    .i_hw_wdata_tmr_irq_raw0_tout7  (i_raw_set[31]),
    .i_hw_we_tmr_irq_raw0_tout7     (i_raw_set[31]),
    .o_tmr_irq_en0_cap0             (w_irq_en0[0]),
    .o_tmr_irq_en0_cap1             (w_irq_en0[1]),
    .o_tmr_irq_en0_cap2             (w_irq_en0[2]),
    .o_tmr_irq_en0_cap3             (w_irq_en0[3]),
    .o_tmr_irq_en0_cap4             (w_irq_en0[4]),
    .o_tmr_irq_en0_cap5             (w_irq_en0[5]),
    .o_tmr_irq_en0_cap6             (w_irq_en0[6]),
    .o_tmr_irq_en0_cap7             (w_irq_en0[7]),
    .o_tmr_irq_en0_ovf0             (w_irq_en0[8]),
    .o_tmr_irq_en0_ovf1             (w_irq_en0[9]),
    .o_tmr_irq_en0_ovf2             (w_irq_en0[10]),
    .o_tmr_irq_en0_ovf3             (w_irq_en0[11]),
    .o_tmr_irq_en0_ovf4             (w_irq_en0[12]),
    .o_tmr_irq_en0_ovf5             (w_irq_en0[13]),
    .o_tmr_irq_en0_ovf6             (w_irq_en0[14]),
    .o_tmr_irq_en0_ovf7             (w_irq_en0[15]),
    .o_tmr_irq_en0_cmp0             (w_irq_en0[16]),
    .o_tmr_irq_en0_cmp1             (w_irq_en0[17]),
    .o_tmr_irq_en0_cmp2             (w_irq_en0[18]),
    .o_tmr_irq_en0_cmp3             (w_irq_en0[19]),
    .o_tmr_irq_en0_cmp4             (w_irq_en0[20]),
    .o_tmr_irq_en0_cmp5             (w_irq_en0[21]),
    .o_tmr_irq_en0_cmp6             (w_irq_en0[22]),
    .o_tmr_irq_en0_cmp7             (w_irq_en0[23]),
    .o_tmr_irq_en0_tout0            (w_irq_en0[24]),
    .o_tmr_irq_en0_tout1            (w_irq_en0[25]),
    .o_tmr_irq_en0_tout2            (w_irq_en0[26]),
    .o_tmr_irq_en0_tout3            (w_irq_en0[27]),
    .o_tmr_irq_en0_tout4            (w_irq_en0[28]),
    .o_tmr_irq_en0_tout5            (w_irq_en0[29]),
    .o_tmr_irq_en0_tout6            (w_irq_en0[30]),
    .o_tmr_irq_en0_tout7            (w_irq_en0[31]),
    .o_tmr_irq_inj0_cap0            (w_irq_inj0[0]),
    .o_tmr_irq_inj0_cap1            (w_irq_inj0[1]),
    .o_tmr_irq_inj0_cap2            (w_irq_inj0[2]),
    .o_tmr_irq_inj0_cap3            (w_irq_inj0[3]),
    .o_tmr_irq_inj0_cap4            (w_irq_inj0[4]),
    .o_tmr_irq_inj0_cap5            (w_irq_inj0[5]),
    .o_tmr_irq_inj0_cap6            (w_irq_inj0[6]),
    .o_tmr_irq_inj0_cap7            (w_irq_inj0[7]),
    .o_tmr_irq_inj0_ovf0            (w_irq_inj0[8]),
    .o_tmr_irq_inj0_ovf1            (w_irq_inj0[9]),
    .o_tmr_irq_inj0_ovf2            (w_irq_inj0[10]),
    .o_tmr_irq_inj0_ovf3            (w_irq_inj0[11]),
    .o_tmr_irq_inj0_ovf4            (w_irq_inj0[12]),
    .o_tmr_irq_inj0_ovf5            (w_irq_inj0[13]),
    .o_tmr_irq_inj0_ovf6            (w_irq_inj0[14]),
    .o_tmr_irq_inj0_ovf7            (w_irq_inj0[15]),
    .o_tmr_irq_inj0_cmp0            (w_irq_inj0[16]),
    .o_tmr_irq_inj0_cmp1            (w_irq_inj0[17]),
    .o_tmr_irq_inj0_cmp2            (w_irq_inj0[18]),
    .o_tmr_irq_inj0_cmp3            (w_irq_inj0[19]),
    .o_tmr_irq_inj0_cmp4            (w_irq_inj0[20]),
    .o_tmr_irq_inj0_cmp5            (w_irq_inj0[21]),
    .o_tmr_irq_inj0_cmp6            (w_irq_inj0[22]),
    .o_tmr_irq_inj0_cmp7            (w_irq_inj0[23]),
    .o_tmr_irq_inj0_tout0           (w_irq_inj0[24]),
    .o_tmr_irq_inj0_tout1           (w_irq_inj0[25]),
    .o_tmr_irq_inj0_tout2           (w_irq_inj0[26]),
    .o_tmr_irq_inj0_tout3           (w_irq_inj0[27]),
    .o_tmr_irq_inj0_tout4           (w_irq_inj0[28]),
    .o_tmr_irq_inj0_tout5           (w_irq_inj0[29]),
    .o_tmr_irq_inj0_tout6           (w_irq_inj0[30]),
    .o_tmr_irq_inj0_tout7           (w_irq_inj0[31]),
    .i_tmr_irq_sts0_cap0            (o_sts[6][0]),
    .i_tmr_irq_sts0_cap1            (o_sts[6][1]),
    .i_tmr_irq_sts0_cap2            (o_sts[6][2]),
    .i_tmr_irq_sts0_cap3            (o_sts[6][3]),
    .i_tmr_irq_sts0_cap4            (o_sts[6][4]),
    .i_tmr_irq_sts0_cap5            (o_sts[6][5]),
    .i_tmr_irq_sts0_cap6            (o_sts[6][6]),
    .i_tmr_irq_sts0_cap7            (o_sts[6][7]),
    .i_tmr_irq_sts0_ovf0            (o_sts[6][8]),
    .i_tmr_irq_sts0_ovf1            (o_sts[6][9]),
    .i_tmr_irq_sts0_ovf2            (o_sts[6][10]),
    .i_tmr_irq_sts0_ovf3            (o_sts[6][11]),
    .i_tmr_irq_sts0_ovf4            (o_sts[6][12]),
    .i_tmr_irq_sts0_ovf5            (o_sts[6][13]),
    .i_tmr_irq_sts0_ovf6            (o_sts[6][14]),
    .i_tmr_irq_sts0_ovf7            (o_sts[6][15]),
    .i_tmr_irq_sts0_cmp0            (o_sts[6][16]),
    .i_tmr_irq_sts0_cmp1            (o_sts[6][17]),
    .i_tmr_irq_sts0_cmp2            (o_sts[6][18]),
    .i_tmr_irq_sts0_cmp3            (o_sts[6][19]),
    .i_tmr_irq_sts0_cmp4            (o_sts[6][20]),
    .i_tmr_irq_sts0_cmp5            (o_sts[6][21]),
    .i_tmr_irq_sts0_cmp6            (o_sts[6][22]),
    .i_tmr_irq_sts0_cmp7            (o_sts[6][23]),
    .i_tmr_irq_sts0_tout0           (o_sts[6][24]),
    .i_tmr_irq_sts0_tout1           (o_sts[6][25]),
    .i_tmr_irq_sts0_tout2           (o_sts[6][26]),
    .i_tmr_irq_sts0_tout3           (o_sts[6][27]),
    .i_tmr_irq_sts0_tout4           (o_sts[6][28]),
    .i_tmr_irq_sts0_tout5           (o_sts[6][29]),
    .i_tmr_irq_sts0_tout6           (o_sts[6][30]),
    .i_tmr_irq_sts0_tout7           (o_sts[6][31]),
    .o_tmr_irq_raw1_upd             (o_raw[32]),
    .i_hw_wdata_tmr_irq_raw1_upd    (i_raw_set[32]),
    .i_hw_we_tmr_irq_raw1_upd       (i_raw_set[32]),
    .o_tmr_irq_raw1_cqovf           (o_raw[33]),
    .i_hw_wdata_tmr_irq_raw1_cqovf  (i_raw_set[33]),
    .i_hw_we_tmr_irq_raw1_cqovf     (i_raw_set[33]),
    .o_tmr_irq_raw1_mqovf           (o_raw[34]),
    .i_hw_wdata_tmr_irq_raw1_mqovf  (i_raw_set[34]),
    .i_hw_we_tmr_irq_raw1_mqovf     (i_raw_set[34]),
    .o_tmr_irq_raw1_dperr           (o_raw[35]),
    .i_hw_wdata_tmr_irq_raw1_dperr  (i_raw_set[35]),
    .i_hw_we_tmr_irq_raw1_dperr     (i_raw_set[35]),
    .o_tmr_irq_raw1_pwm0            (o_raw[36]),
    .i_hw_wdata_tmr_irq_raw1_pwm0   (i_raw_set[36]),
    .i_hw_we_tmr_irq_raw1_pwm0      (i_raw_set[36]),
    .o_tmr_irq_raw1_pwm1            (o_raw[37]),
    .i_hw_wdata_tmr_irq_raw1_pwm1   (i_raw_set[37]),
    .i_hw_we_tmr_irq_raw1_pwm1      (i_raw_set[37]),
    .o_tmr_irq_raw1_pwm2            (o_raw[38]),
    .i_hw_wdata_tmr_irq_raw1_pwm2   (i_raw_set[38]),
    .i_hw_we_tmr_irq_raw1_pwm2      (i_raw_set[38]),
    .o_tmr_irq_raw1_pwm3            (o_raw[39]),
    .i_hw_wdata_tmr_irq_raw1_pwm3   (i_raw_set[39]),
    .i_hw_we_tmr_irq_raw1_pwm3      (i_raw_set[39]),
    .o_tmr_irq_en1_upd              (w_irq_en1[0]),
    .o_tmr_irq_en1_cqovf            (w_irq_en1[1]),
    .o_tmr_irq_en1_mqovf            (w_irq_en1[2]),
    .o_tmr_irq_en1_dperr            (w_irq_en1[3]),
    .o_tmr_irq_en1_pwm0             (w_irq_en1[4]),
    .o_tmr_irq_en1_pwm1             (w_irq_en1[5]),
    .o_tmr_irq_en1_pwm2             (w_irq_en1[6]),
    .o_tmr_irq_en1_pwm3             (w_irq_en1[7]),
    .o_tmr_irq_inj1_upd             (w_irq_inj1[0]),
    .o_tmr_irq_inj1_cqovf           (w_irq_inj1[1]),
    .o_tmr_irq_inj1_mqovf           (w_irq_inj1[2]),
    .o_tmr_irq_inj1_dperr           (w_irq_inj1[3]),
    .o_tmr_irq_inj1_pwm0            (w_irq_inj1[4]),
    .o_tmr_irq_inj1_pwm1            (w_irq_inj1[5]),
    .o_tmr_irq_inj1_pwm2            (w_irq_inj1[6]),
    .o_tmr_irq_inj1_pwm3            (w_irq_inj1[7]),
    .i_tmr_irq_sts1_upd             (o_sts[8][0]),
    .i_tmr_irq_sts1_cqovf           (o_sts[8][1]),
    .i_tmr_irq_sts1_mqovf           (o_sts[8][2]),
    .i_tmr_irq_sts1_dperr           (o_sts[8][3]),
    .i_tmr_irq_sts1_pwm0            (o_sts[8][4]),
    .i_tmr_irq_sts1_pwm1            (o_sts[8][5]),
    .i_tmr_irq_sts1_pwm2            (o_sts[8][6]),
    .i_tmr_irq_sts1_pwm3            (o_sts[8][7]),
    .o_tmr_c0_tout_thr              (w_c0_tout),
    .o_tmr_c0_tout_h_hi             (w_c0_tout_h),
    .o_tmr_c1_tout_thr              (w_c1_tout),
    .o_tmr_c1_tout_h_hi             (w_c1_tout_h),
    .o_tmr_c2_tout_thr              (w_c2_tout),
    .o_tmr_c2_tout_h_hi             (w_c2_tout_h),
    .o_tmr_c3_tout_thr              (w_c3_tout),
    .o_tmr_c3_tout_h_hi             (w_c3_tout_h),
    .o_tmr_c4_tout_thr              (w_c4_tout),
    .o_tmr_c4_tout_h_hi             (w_c4_tout_h),
    .o_tmr_c5_tout_thr              (w_c5_tout),
    .o_tmr_c5_tout_h_hi             (w_c5_tout_h),
    .o_tmr_c6_tout_thr              (w_c6_tout),
    .o_tmr_c6_tout_h_hi             (w_c6_tout_h),
    .o_tmr_c7_tout_thr              (w_c7_tout),
    .o_tmr_c7_tout_h_hi             (w_c7_tout_h),
    .o_tmr_pi_cfg_pair0_input       (w_pi_cfg[2:0]),
    .o_tmr_pi_cfg_low0              (w_pi_cfg[3]),
    .o_tmr_pi_cfg_pair0_en          (w_pi_cfg[4]),
    .o_tmr_pi_cfg_pair1_input       (w_pi_cfg[7:5]),
    .o_tmr_pi_cfg_low1              (w_pi_cfg[8]),
    .o_tmr_pi_cfg_pair1_en          (w_pi_cfg[9]),
    .o_tmr_pi_cfg_pair2_input       (w_pi_cfg[12:10]),
    .o_tmr_pi_cfg_low2              (w_pi_cfg[13]),
    .o_tmr_pi_cfg_pair2_en          (w_pi_cfg[14]),
    .o_tmr_pi_cfg_pair3_input       (w_pi_cfg[17:15]),
    .o_tmr_pi_cfg_low3              (w_pi_cfg[18]),
    .o_tmr_pi_cfg_pair3_en          (w_pi_cfg[19]),
    .i_tmr_p0_per_value             (o_sts[9]),
    .i_tmr_p0_per_h_hi              (o_sts[10]),
    .i_tmr_p0_wid_value             (o_sts[11]),
    .i_tmr_p0_wid_h_hi              (o_sts[12]),
    .i_tmr_p1_per_value             (o_sts[13]),
    .i_tmr_p1_per_h_hi              (o_sts[14]),
    .i_tmr_p1_wid_value             (o_sts[15]),
    .i_tmr_p1_wid_h_hi              (o_sts[16]),
    .i_tmr_p2_per_value             (o_sts[17]),
    .i_tmr_p2_per_h_hi              (o_sts[18]),
    .i_tmr_p2_wid_value             (o_sts[19]),
    .i_tmr_p2_wid_h_hi              (o_sts[20]),
    .i_tmr_p3_per_value             (o_sts[21]),
    .i_tmr_p3_per_h_hi              (o_sts[22]),
    .i_tmr_p3_wid_value             (o_sts[23]),
    .i_tmr_p3_wid_h_hi              (o_sts[24]),
    .o_tmr_pi_sts_valid0            (o_pi_sts[0]),
    .i_hw_wdata_tmr_pi_sts_valid0   (i_pi_sts_set[0]),
    .i_hw_we_tmr_pi_sts_valid0      (i_pi_sts_set[0]),
    .o_tmr_pi_sts_valid1            (o_pi_sts[1]),
    .i_hw_wdata_tmr_pi_sts_valid1   (i_pi_sts_set[1]),
    .i_hw_we_tmr_pi_sts_valid1      (i_pi_sts_set[1]),
    .o_tmr_pi_sts_valid2            (o_pi_sts[2]),
    .i_hw_wdata_tmr_pi_sts_valid2   (i_pi_sts_set[2]),
    .i_hw_we_tmr_pi_sts_valid2      (i_pi_sts_set[2]),
    .o_tmr_pi_sts_valid3            (o_pi_sts[3]),
    .i_hw_wdata_tmr_pi_sts_valid3   (i_pi_sts_set[3]),
    .i_hw_we_tmr_pi_sts_valid3      (i_pi_sts_set[3]),
    .o_tmr_pi_sts_ovr0              (o_pi_sts[4]),
    .i_hw_wdata_tmr_pi_sts_ovr0     (i_pi_sts_set[4]),
    .i_hw_we_tmr_pi_sts_ovr0        (i_pi_sts_set[4]),
    .o_tmr_pi_sts_ovr1              (o_pi_sts[5]),
    .i_hw_wdata_tmr_pi_sts_ovr1     (i_pi_sts_set[5]),
    .i_hw_we_tmr_pi_sts_ovr1        (i_pi_sts_set[5]),
    .o_tmr_pi_sts_ovr2              (o_pi_sts[6]),
    .i_hw_wdata_tmr_pi_sts_ovr2     (i_pi_sts_set[6]),
    .i_hw_we_tmr_pi_sts_ovr2        (i_pi_sts_set[6]),
    .o_tmr_pi_sts_ovr3              (o_pi_sts[7]),
    .i_hw_wdata_tmr_pi_sts_ovr3     (i_pi_sts_set[7]),
    .i_hw_we_tmr_pi_sts_ovr3        (i_pi_sts_set[7]),
    .o_tmr_c0_ow_width              (w_c0_ow),
    .o_tmr_c0_ow_h_hi               (w_c0_ow_h),
    .o_tmr_c1_ow_width              (w_c1_ow),
    .o_tmr_c1_ow_h_hi               (w_c1_ow_h),
    .o_tmr_c2_ow_width              (w_c2_ow),
    .o_tmr_c2_ow_h_hi               (w_c2_ow_h),
    .o_tmr_c3_ow_width              (w_c3_ow),
    .o_tmr_c3_ow_h_hi               (w_c3_ow_h),
    .o_tmr_c4_ow_width              (w_c4_ow),
    .o_tmr_c4_ow_h_hi               (w_c4_ow_h),
    .o_tmr_c5_ow_width              (w_c5_ow),
    .o_tmr_c5_ow_h_hi               (w_c5_ow_h),
    .o_tmr_c6_ow_width              (w_c6_ow),
    .o_tmr_c6_ow_h_hi               (w_c6_ow_h),
    .o_tmr_c7_ow_width              (w_c7_ow),
    .o_tmr_c7_ow_h_hi               (w_c7_ow_h),
    .i_tmr_dma_sts_cap_req          (o_sts[26][0]),
    .i_tmr_dma_sts_cap_burst        (o_sts[26][1]),
    .i_tmr_dma_sts_cap_clr_busy     (o_sts[26][2]),
    .i_tmr_dma_sts_cmp_req          (o_sts[26][3]),
    .i_tmr_dma_sts_cmp_burst        (o_sts[26][4]),
    .i_tmr_dma_sts_cmp_clr_busy     (o_sts[26][5]),
    .i_tmr_version_rev_patch        (o_sts[27][7:0]),
    .i_tmr_version_rev_minor        (o_sts[27][15:8]),
    .i_tmr_version_rev_major        (o_sts[27][23:16]),
    .i_tmr_param_cap_count          (o_sts[28][3:0]),
    .i_tmr_param_out_count          (o_sts[28][7:4]),
    .i_tmr_param_cnt_64             (o_sts[28][8]),
    .i_tmr_param_async_mode         (o_sts[28][9]),
    .i_tmr_cap_tag_chan             (o_sts[29][2:0]),
    .i_tmr_cap_tag_edge_type        (o_sts[29][4:3]),
    .i_tmr_cap_tag_valid            (o_sts[29][31]),
    .i_tmr_cap_dat_value            (o_sts[30]),
    .i_tmr_cap_dat_h_hi             (o_sts[31]),
    .o_tmr_cap_pop_pop              (o_cap_pop),
    .i_hw_wdata_tmr_cap_pop_pop     (1'b0),
    .i_hw_we_tmr_cap_pop_pop        (o_cap_pop),
    .i_tmr_safe_cap_asil_target     (o_sts[33][1:0]),
    .i_tmr_safe_cap_mechanisms      (o_sts[33][23:16]),
    .o_tmr_alm_dcls_core            (o_alm[0]),
    .i_hw_wdata_tmr_alm_dcls_core   (i_alm_set[0]),
    .i_hw_we_tmr_alm_dcls_core      (i_alm_set[0]),
    .o_tmr_alm_cfg_edc              (o_alm[1]),
    .i_hw_wdata_tmr_alm_cfg_edc     (i_alm_set[1]),
    .i_hw_we_tmr_alm_cfg_edc        (i_alm_set[1]),
    .o_tmr_alm_rec_cap              (o_alm[2]),
    .i_hw_wdata_tmr_alm_rec_cap     (i_alm_set[2]),
    .i_hw_we_tmr_alm_rec_cap        (i_alm_set[2]),
    .o_tmr_alm_rec_cmp              (o_alm[3]),
    .i_hw_wdata_tmr_alm_rec_cmp     (i_alm_set[3]),
    .i_hw_we_tmr_alm_rec_cmp        (i_alm_set[3]),
    .o_tmr_alm_dcls_ctrl            (o_alm[4]),
    .i_hw_wdata_tmr_alm_dcls_ctrl   (i_alm_set[4]),
    .i_hw_we_tmr_alm_dcls_ctrl      (i_alm_set[4]),
    .o_tmr_alm_wdt_apb              (o_alm[5]),
    .i_hw_wdata_tmr_alm_wdt_apb     (i_alm_set[5]),
    .i_hw_we_tmr_alm_wdt_apb        (i_alm_set[5]),
    .o_tmr_alm_wdt_dma              (o_alm[6]),
    .i_hw_wdata_tmr_alm_wdt_dma     (i_alm_set[6]),
    .i_hw_we_tmr_alm_wdt_dma        (i_alm_set[6]),
    .o_tmr_alm_bus_edc              (o_alm[7]),
    .i_hw_wdata_tmr_alm_bus_edc     (i_alm_set[7]),
    .i_hw_we_tmr_alm_bus_edc        (i_alm_set[7]),
    .o_tmr_alm_capture              (o_alm[8]),
    .i_hw_wdata_tmr_alm_capture     (i_alm_set[8]),
    .i_hw_we_tmr_alm_capture        (i_alm_set[8]),
    .o_tmr_safe_lvl_level           (w_safe_lvl[7:0]),
    .o_tmr_wdt_apb_limit            (w_wdt_apb[23:0]),
    .o_tmr_wdt_dma_limit            (w_wdt_dma[23:0]),
    .o_tmr_err_key_key              (o_err_key),
    .i_hw_wdata_tmr_err_key_key     (16'd0),
    .i_hw_we_tmr_err_key_key        (i_err_clr),
    .o_tmr_err_inj_sel              (o_err_sel),
    .i_hw_wdata_tmr_err_inj_sel     (9'd0),
    .i_hw_we_tmr_err_inj_sel        (i_err_clr),
    .o_tmr_err_inj_idx              (o_err_idx),
    .i_hw_wdata_tmr_err_inj_idx     (7'd0),
    .i_hw_we_tmr_err_inj_idx        (i_err_clr),
    .i_tmr_err_inj_sts_armed        (o_sts[37][0]),
    .i_tmr_err_inj_sts_refused      (o_sts[37][1])
  );

endmodule
