/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-29
 * Description  : APB bridge of the capture and compare/update stream ports. It holds the APB
 *                access with wait states until the Timer clock domain finishes the beat. The
 *                synchronizers exist only with PARA_ASYNC 1; the lockstep copy (SM-04) is built
 *                with PARA_ASYNC 0 and has none. The timer reset clears the toggles of both
 *                sides, and an APB reset leaves them as they are (DEC-061).
 */
`timescale 1ns/1ps

module m_vlsit_timer_apb_stream #(
  // Parameter Description: selects whether APB and Timer clocks are unrelated.
  // Parameter values: 0 (same clock net) or 1 (asynchronous clocks); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ASYNC = 32'd0,
  localparam logic [31:0] LPARA_ADDR_W = 32'd16,
  localparam logic [31:0] LPARA_DATA_W = 32'd32,
  localparam logic [31:0] LPARA_ADDR_CAPTURE_STREAM = 32'h0200,
  localparam logic [31:0] LPARA_ADDR_COMPARE_STREAM = 32'h0204
) (
  // APB-side request and response
  input  wire                     i_clk_apb,
  input  wire                     i_rst_n_apb,
  input  wire                     i_psel_apb,
  input  wire                     i_penable_apb,
  input  wire                     i_pwrite_apb,
  input  wire  [LPARA_ADDR_W-1:0] i_paddr_apb,
  input  wire  [LPARA_DATA_W-1:0] i_pwdata_apb,
  input  wire  [3:0]              i_pstrb_apb,
  input  wire                     i_stream_sel_apb,
  input  wire                     i_payload_load_apb,
  output logic                    o_pready_apb,
  output logic [LPARA_DATA_W-1:0] o_prdata_apb,
  output logic                    o_pslverr_apb,

  // Timer-domain operation and response
  input  wire                     i_clk_timer,
  input  wire                     i_rst_n_timer,
  output logic                    o_req_timer,
  output logic                    o_write_timer,
  output logic [LPARA_ADDR_W-1:0] o_addr_timer,
  output logic                    o_cap_sel_timer,
  output logic                    o_cmp_sel_timer,
  output logic [LPARA_DATA_W-1:0] o_wdata_timer,
  output logic [3:0]              o_wstrb_timer,
  input  wire                     i_ready_timer,
  input  wire  [LPARA_DATA_W-1:0] i_rdata_timer,
  input  wire                     i_error_timer
);

  // APB-side request state
  logic [LPARA_ADDR_W+LPARA_DATA_W+4:0] reg_payload_apb;
  logic reg_cap_sel_apb;
  logic reg_cmp_sel_apb;
  logic w_apb_access;

  // Access phase of a stream transfer
  assign w_apb_access = i_stream_sel_apb & i_psel_apb & i_penable_apb;

  // The SETUP phase loads the payload in both modes, so no APB pin reaches the DMA logic directly.
  // It is stable until the access ends.
  always_ff @(posedge i_clk_apb, negedge i_rst_n_apb) begin : p_ff_payload
    if (!i_rst_n_apb)
      reg_payload_apb <= '0;
    else if (i_payload_load_apb)
      reg_payload_apb <= {i_pwrite_apb, i_paddr_apb, i_pwdata_apb, i_pstrb_apb};
  end
  // The address is decoded before the flops, so the DMA logic starts from one bit for each port.
  always_ff @(posedge i_clk_apb, negedge i_rst_n_apb) begin : p_ff_port_sel
    if (!i_rst_n_apb) begin
      reg_cap_sel_apb <= 1'b0;
      reg_cmp_sel_apb <= 1'b0;
    end else if (i_payload_load_apb) begin
      reg_cap_sel_apb <= (i_paddr_apb == LPARA_ADDR_CAPTURE_STREAM[15:0]);
      reg_cmp_sel_apb <= (i_paddr_apb == LPARA_ADDR_COMPARE_STREAM[15:0]);
    end
  end
  // Port selection, stable like the payload
  assign o_cap_sel_timer = reg_cap_sel_apb;
  assign o_cmp_sel_timer = reg_cmp_sel_apb;
  // Stored request, stable until the answer
  assign {o_write_timer, o_addr_timer, o_wdata_timer, o_wstrb_timer} = reg_payload_apb;

  generate
    if (PARA_ASYNC == 32'd1) begin : gen_async
      // Toggle handshake between the two clocks
      logic w_req_toggle_timer_sync;
      logic w_ack_toggle_apb_sync;
      logic reg_ack_toggle_timer;
      logic reg_timer_req_seen;
      logic [LPARA_DATA_W:0] reg_response_timer;
      logic w_timer_req_pending;
      logic reg_req_toggle_apb;
      logic reg_apb_pending;
      logic w_apb_launch;
      logic w_apb_idle;
      // Resets of the APB side of the handshake
      logic w_rst_n_tgl_apb;
      logic w_rst_n_pend_apb;

      // The two toggles must stay equal while no access runs. If one side alone went back to 0, the
      // difference would look like a request or an answer. The timer reset therefore clears the
      // toggles of both sides. An APB reset clears only the access state, so it changes nothing in
      // the running timer clock domain.
      m_vlsit_rst_sync u_tgl_rst_sync (
        .i_clk_dst   (i_clk_apb),
        .i_rst_n_src (i_rst_n_timer),
        .o_rst_n_dst (w_rst_n_tgl_apb)
      );
      // Either reset ends the access state
      assign w_rst_n_pend_apb = i_rst_n_apb & w_rst_n_tgl_apb;

      // The request stays asserted until the timer side accepts and acknowledges the payload.
      // A new request waits until the last one is answered. That is always so, except after an APB
      // reset that cut an access.
      assign w_apb_idle          = (w_ack_toggle_apb_sync == reg_req_toggle_apb);
      assign w_apb_launch        = w_apb_access & ~reg_apb_pending & w_apb_idle;
      assign w_timer_req_pending = (w_req_toggle_timer_sync != reg_timer_req_seen);
      assign o_req_timer         = w_timer_req_pending;
      assign o_pready_apb        = reg_apb_pending & w_apb_idle;

      // The timer side holds {data, error} from its acknowledge toggle until the next request, so
      // the response is stable when the synchronized toggle arrives and belongs to the same beat.
      assign o_prdata_apb  = reg_response_timer[LPARA_DATA_W:1];
      assign o_pslverr_apb = reg_response_timer[0];

      // Only the handshake toggles are synchronized.
      m_vlsit_afifo_cell_sync #(
        .PARA_AFIFO_CELL_RST_VAL (32'd0),
        .PARA_AFIFO_CELL_TYPE    (32'd1)
      ) u_req_toggle_sync (
        .i_clk_dst   (i_clk_timer),
        .i_rst_n_dst (i_rst_n_timer),
        .i_d         (reg_req_toggle_apb),
        .o_q         (w_req_toggle_timer_sync)
      );
      m_vlsit_afifo_cell_sync #(
        .PARA_AFIFO_CELL_RST_VAL (32'd0),
        .PARA_AFIFO_CELL_TYPE    (32'd1)
      ) u_ack_toggle_sync (
        .i_clk_dst   (i_clk_apb),
        .i_rst_n_dst (w_rst_n_tgl_apb),
        .i_d         (reg_ack_toggle_timer),
        .o_q         (w_ack_toggle_apb_sync)
      );

      // APB launches exactly one stable payload for each stream ACCESS phase.
      always_ff @(posedge i_clk_apb, negedge w_rst_n_tgl_apb) begin : p_ff_apb_toggle
        if (!w_rst_n_tgl_apb)
          reg_req_toggle_apb <= 1'b0;
        else
          reg_req_toggle_apb <= reg_req_toggle_apb ^ w_apb_launch;
      end
      // Access state: set by the launch, cleared at the end of the access
      always_ff @(posedge i_clk_apb, negedge w_rst_n_pend_apb) begin : p_ff_apb_pending
        if (!w_rst_n_pend_apb)
          reg_apb_pending <= 1'b0;
        else
          reg_apb_pending <= w_apb_access & (reg_apb_pending | w_apb_idle);
      end

      // The Timer core performs the operation once and returns its response with the toggle.
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_timer_stream
        if (!i_rst_n_timer) begin
          reg_timer_req_seen   <= 1'b0;
          reg_ack_toggle_timer <= 1'b0;
          reg_response_timer   <= '0;
        end else if (w_timer_req_pending & i_ready_timer) begin
          reg_timer_req_seen   <= w_req_toggle_timer_sync;
          reg_ack_toggle_timer <= w_req_toggle_timer_sync;
          reg_response_timer   <= {i_rdata_timer, i_error_timer};
        end
      end
    end else begin : gen_sync
      // Same clock: the SETUP phase starts the request, so it is active in the ACCESS phase without
      // an added wait state. It stays until the Timer core accepts it.
      logic reg_sync_req;
      logic w_apb_setup;
      logic w_unused_clock_reset;
      // SETUP phase of a stream access
      assign w_apb_setup = i_stream_sel_apb & i_psel_apb & ~i_penable_apb;
      // Request flop of the same-clock path
      always_ff @(posedge i_clk_apb, negedge i_rst_n_apb) begin : p_ff_sync_req
        if (!i_rst_n_apb)
          reg_sync_req <= 1'b0;
        else if (w_apb_setup)
          reg_sync_req <= 1'b1;
        else if (i_ready_timer)
          reg_sync_req <= 1'b0;
      end
      // Outputs of the same-clock path
      assign o_req_timer   = reg_sync_req;
      assign o_pready_apb  = reg_sync_req & i_ready_timer;
      assign o_prdata_apb  = i_rdata_timer;
      assign o_pslverr_apb = i_error_timer;
      assign w_unused_clock_reset = i_clk_timer & i_rst_n_timer & w_apb_access;
    end
  endgenerate

endmodule
