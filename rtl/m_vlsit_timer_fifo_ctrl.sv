/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-31
 * Description  : Control of one four-entry FIFO: pointers, flags, occupancy and flush, built
 *                from the two control modules of the common synchronous FIFO. The storage is
 *                outside, in m_vlsit_timer_rec_mem, because the lockstep region of the control
 *                logic contains no storage (SM-04, DEC-053).
 *                With PARA_FULL_EXACT 1 the full flag falls at the edge of the read that makes
 *                room (DEC-064, BUG-005); with 0 it falls one clock later.
 */
`timescale 1ns/1ps

module m_vlsit_timer_fifo_ctrl #(
  // Parameter Description: Full flag without delay after a read
  // Parameter values: 0 = the flag falls one clock after the read, 1 = it falls with the read
  // Parameter unit: none
  parameter logic [31:0] PARA_FULL_EXACT = 32'd0,
  localparam logic [31:0] LPARA_DEPTH = 32'd4,
  localparam logic [31:0] LPARA_ADDR_W = 32'd2,
  localparam logic [31:0] LPARA_OCC_W = 32'd3,
  localparam logic [31:0] LPARA_PTR_W = 32'd3
) (
  // Timer clock and reset
  input  wire                     i_clk_timer,
  input  wire                     i_rst_n_timer,

  // Write and read requests
  input  wire                     i_push,
  input  wire                     i_pop,
  output logic                    o_valid,
  output logic                    o_full,
  output logic [LPARA_OCC_W-1:0]  o_level,

  // Pulse for each entry lost because the FIFO is full; an entry dropped by a flush does not count
  output logic                    o_overflow_event,

  // DMA flush control
  input  wire                     i_flush_clear,
  output logic                    o_flush_busy,

  // Storage access; the word of the read address appears one clock later
  output logic                    o_mem_wr_en,
  output logic [LPARA_ADDR_W-1:0] o_mem_wr_addr,
  output logic [LPARA_ADDR_W-1:0] o_mem_rd_addr
);

  // FIFO state
  logic w_fifo_empty;
  logic w_push_accept;
  logic w_pop_accept;
  logic [LPARA_PTR_W-1:0] w_wr_ptr;
  logic [LPARA_PTR_W-1:0] w_rd_ptr;
  logic [LPARA_PTR_W-1:0] w_rd_ptr_full;
  logic w_rst_req;
  logic w_rst_ack;
  logic [LPARA_OCC_W-1:0] reg_level;

  // Outputs of the common FIFO that this wrapper does not need
  logic w_unused_full_thr;
  logic w_unused_overflow;
  logic w_unused_wr_data;
  logic w_unused_rd_data;
  logic w_unused_empty_thr;
  logic w_unused_underflow;
  logic w_unused_rd_blk;

  // The FIFO is full for the writer during a flush, so a full FIFO keeps the oldest entries and a
  // flush takes no new one.
  assign w_push_accept    = i_push & ~o_full;
  assign w_pop_accept     = i_pop & ~w_fifo_empty;
  assign o_overflow_event = i_push & o_full & ~i_flush_clear & ~o_flush_busy;
  assign o_valid          = ~w_fifo_empty;
  assign o_level          = reg_level;

  // Read pointer for the full flag. The common FIFO loads its flag from this pointer, so a pointer
  // that already counts the read of this clock gives a flag without delay. No read is accepted
  // during a flush, so the flush sequence sees the same pointer in both cases.
  assign w_rd_ptr_full = w_rd_ptr + {{(LPARA_PTR_W - 1){1'b0}}, w_pop_accept & (PARA_FULL_EXACT != 32'd0)};

  // Write side: write pointer, full flag and flush sequence
  m_vlsit_sfifo_wr #(
    .PARA_SFIFO_DEPTH      (LPARA_DEPTH),
    .PARA_SFIFO_DATA_W     (32'd1),
    .PARA_SFIFO_PTR_RETIME (32'd0)
  ) u_fifo_wr (
    .i_clk_wr      (i_clk_timer),
    .i_rst_n_wr    (i_rst_n_timer),
    .i_wr_en       (w_push_accept),
    .i_wr_data     (1'b0),
    .i_full_thr    (LPARA_DEPTH[LPARA_OCC_W-1:0]),
    .o_full        (o_full),
    .o_full_thr    (w_unused_full_thr),
    .o_overflow    (w_unused_overflow),
    .i_rst_n_sw    (~i_flush_clear),
    .o_sw_rst_busy (o_flush_busy),
    .o_req_wr      (w_rst_req),
    .i_ack_rd      (w_rst_ack),
    .i_rd_ptr      (w_rd_ptr_full),
    .o_wr_ptr      (w_wr_ptr),
    .o_mem_wr_en   (o_mem_wr_en),
    .o_mem_wr_addr (o_mem_wr_addr),
    .o_mem_wr_data (w_unused_wr_data)
  );

  // Read side: read pointer and empty flag
  m_vlsit_sfifo_rd #(
    .PARA_SFIFO_DEPTH      (LPARA_DEPTH),
    .PARA_SFIFO_DATA_W     (32'd1),
    .PARA_SFIFO_PTR_RETIME (32'd0)
  ) u_fifo_rd (
    .i_clk_rd      (i_clk_timer),
    .i_rst_n_rd    (i_rst_n_timer),
    .i_rd_en       (w_pop_accept),
    .i_empty_thr   (3'd1),
    .o_rd_data     (w_unused_rd_data),
    .o_empty       (w_fifo_empty),
    .o_empty_thr   (w_unused_empty_thr),
    .o_underflow   (w_unused_underflow),
    .o_rd_blk      (w_unused_rd_blk),
    .i_req_wr      (w_rst_req),
    .o_ack_rd      (w_rst_ack),
    .i_wr_ptr      (w_wr_ptr),
    .o_rd_ptr      (w_rd_ptr),
    .o_mem_rd_addr (o_mem_rd_addr),
    .i_mem_rd_data (1'b0)
  );

  // Occupancy tracks accepted writes and reads; a transfer in both directions leaves it unchanged.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_level
    if (!i_rst_n_timer) begin
      reg_level <= '0;
    end else begin
      casez ({i_flush_clear, w_push_accept, w_pop_accept})
        3'b1??:  reg_level <= '0;
        3'b010:  reg_level <= reg_level + 1'b1;
        3'b001:  reg_level <= reg_level - 1'b1;
        default: reg_level <= reg_level;
      endcase
    end
  end

endmodule
