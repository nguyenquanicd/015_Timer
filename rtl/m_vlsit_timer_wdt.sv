/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Watchdogs of the safety builds (SM-05, REQ-SAFE-005): one counter for an open
 *                APB access and one for the handshake of each DMA group. An APB access that is
 *                too long is given up; a DMA handshake that is too long raises one alarm and
 *                the request stays as it is.
 */
`timescale 1ns/1ps

module m_vlsit_timer_wdt #(
  localparam logic [31:0] LPARA_CNT_W = 32'd24,
  localparam logic [31:0] LPARA_LIMIT_RST = 32'h002d_c6c0  // 5 ms at 600 MHz; used for a limit of 0
) (
  // Timer clock and reset
  input  wire                    i_clk_timer,
  input  wire                    i_rst_n_timer,

  // Limits of tmr_wdt_apb and tmr_wdt_dma, in Timer clocks
  input  wire  [LPARA_CNT_W-1:0] i_limit_apb,
  input  wire  [LPARA_CNT_W-1:0] i_limit_dma,

  // Open APB access; o_apb_expired gives it up
  input  wire                    i_apb_busy,
  output logic                   o_apb_expired,

  // DMA handshakes {compare/update group, capture group}
  input  wire  [1:0]             i_dma_req,
  input  wire  [1:0]             i_dma_ack,
  output logic                   o_dma_expired,

  // Error injection: the next APB access starts at its limit; a DMA counter sees an open handshake
  // that is close to its limit
  input  wire                    i_inj_apb,
  input  wire  [1:0]             i_inj_dma,
  output logic                   o_inj_apb_done,
  output logic [1:0]             o_inj_dma_done
);

  // Limits in use
  logic [LPARA_CNT_W-1:0] reg_limit_apb;
  logic [LPARA_CNT_W-1:0] reg_limit_dma;

  // Counters and results
  logic [LPARA_CNT_W-1:0] reg_apb_cnt;
  logic reg_apb_expired;
  logic [1:0] reg_dma_expired;

  // A limit of 0 would stop every access, so it means the reset value.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_limit
    if (!i_rst_n_timer) begin
      reg_limit_apb <= LPARA_LIMIT_RST[LPARA_CNT_W-1:0];
      reg_limit_dma <= LPARA_LIMIT_RST[LPARA_CNT_W-1:0];
    end else begin
      reg_limit_apb <= (i_limit_apb == '0) ? LPARA_LIMIT_RST[LPARA_CNT_W-1:0] : i_limit_apb;
      reg_limit_dma <= (i_limit_dma == '0) ? LPARA_LIMIT_RST[LPARA_CNT_W-1:0] : i_limit_dma;
    end
  end

  // APB counter: it runs while an access is open.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_apb_cnt
    if (!i_rst_n_timer) begin
      reg_apb_cnt     <= '0;
      reg_apb_expired <= 1'b0;
    end else begin
      casez ({i_apb_busy, i_inj_apb})
        2'b1?:   reg_apb_cnt <= reg_apb_cnt + 1'b1;
        2'b01:   reg_apb_cnt <= reg_limit_apb;
        default: reg_apb_cnt <= '0;
      endcase
      reg_apb_expired <= i_apb_busy & ~reg_apb_expired & (reg_apb_cnt >= reg_limit_apb);
    end
  end
  // APB watchdog outputs
  assign o_apb_expired  = reg_apb_expired;
  assign o_inj_apb_done = i_inj_apb & reg_apb_expired;

  // DMA counters: from the rise of req to the fall of ack. The counter stops at its alarm, so one
  // handshake gives one alarm.
  generate
    for (genvar gen_grp = 0; gen_grp < 2; gen_grp++) begin : gen_dma_cnt
      logic [LPARA_CNT_W-1:0] reg_dma_cnt;
      logic reg_dma_done;
      logic w_dma_open;
      logic reg_dma_hit;

      // A handshake is open from req until ack is low again
      assign w_dma_open = i_dma_req[gen_grp] | i_dma_ack[gen_grp] | i_inj_dma[gen_grp];
      // Counter of the group; it stops after the alarm of this handshake
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_dma_cnt
        if (!i_rst_n_timer) begin
          reg_dma_cnt              <= '0;
          reg_dma_hit              <= 1'b0;
          reg_dma_done             <= 1'b0;
          reg_dma_expired[gen_grp] <= 1'b0;
        end else begin
          casez ({w_dma_open, i_inj_dma[gen_grp] & (reg_dma_cnt == '0), reg_dma_done | reg_dma_hit})
            3'b11?:  reg_dma_cnt <= {reg_limit_dma[LPARA_CNT_W-1:2], 2'b00} | 24'd1;
            3'b100:  reg_dma_cnt <= reg_dma_cnt + 1'b1;
            3'b101:  reg_dma_cnt <= reg_dma_cnt;
            default: reg_dma_cnt <= '0;
          endcase
          // The result of the compare is stored first, so the counter has a short path.
          reg_dma_hit              <= w_dma_open & ~reg_dma_done & ~reg_dma_hit &
                                      (reg_dma_cnt >= reg_limit_dma);
          reg_dma_done             <= w_dma_open & (reg_dma_done | reg_dma_hit);
          reg_dma_expired[gen_grp] <= reg_dma_hit;
        end
      end
      // End of the injection
      assign o_inj_dma_done[gen_grp] = i_inj_dma[gen_grp] & reg_dma_expired[gen_grp];
    end
  endgenerate
  // One alarm for both groups
  assign o_dma_expired = (|reg_dma_expired);

endmodule
