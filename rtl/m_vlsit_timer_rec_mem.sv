/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Storage of the capture and compare/update records: eight channel FIFOs, the
 *                shared capture queue, the reserved burst, the staging area and the committed
 *                batch. It has no control function. The safety builds use a second instance for
 *                the record codes (SM-03), with the same control.
 */
`timescale 1ns/1ps

module m_vlsit_timer_rec_mem #(
  // Parameter Description: width of one channel FIFO entry.
  // Parameter values: 1 or more; default is 33.
  // Parameter unit: bit
  parameter logic [31:0] PARA_CH_W = 32'd33,
  // Parameter Description: width of one entry of the queue, the burst, the stage and the batch.
  // Parameter values: 1 or more; default is 64.
  // Parameter unit: bit
  parameter logic [31:0] PARA_REC_W = 32'd64,
  localparam logic [31:0] LPARA_DEPTH = 32'd4
) (
  // Timer clock and reset
  input  wire                        i_clk_timer,
  input  wire                        i_rst_n_timer,

  // Channel FIFOs: write data and control, and the head of the chosen channel
  input  wire  [7:0][PARA_CH_W-1:0]  i_ch_data,
  input  wire  [7:0]                 i_ch_wr_en,
  input  wire  [7:0][1:0]            i_ch_wr_addr,
  input  wire  [7:0][1:0]            i_ch_rd_addr,
  input  wire  [2:0]                 i_ch_sel,
  output logic [PARA_CH_W-1:0]       o_ch_head,

  // Shared capture queue
  input  wire  [PARA_REC_W-1:0]      i_queue_data,
  input  wire                        i_queue_wr_en,
  input  wire  [1:0]                 i_queue_wr_addr,
  input  wire  [1:0]                 i_queue_rd_addr,
  output logic [PARA_REC_W-1:0]      o_queue_head,

  // Reserved capture burst, copied from the queue
  input  wire                        i_burst_wr_en,
  input  wire  [1:0]                 i_burst_wr_idx,
  input  wire  [1:0]                 i_burst_rd_idx,
  output logic [PARA_REC_W-1:0]      o_burst_rec,

  // Compare/update staging area and committed batch
  input  wire  [PARA_REC_W-1:0]      i_stage_data,
  input  wire                        i_stage_wr_en,
  input  wire  [1:0]                 i_stage_idx,
  input  wire                        i_commit,
  input  wire  [2:0]                 i_commit_count,
  input  wire                        i_clear,
  output logic [3:0][PARA_REC_W-1:0] o_stage,
  output logic [3:0][PARA_REC_W-1:0] o_batch
);

  // Channel FIFO heads and burst storage
  logic [7:0][PARA_CH_W-1:0] w_ch_head;
  logic [3:0][PARA_REC_W-1:0] reg_burst;
  logic [3:0][PARA_REC_W-1:0] reg_stage;
  logic [3:0][PARA_REC_W-1:0] reg_batch;

  // One memory for each channel; the arbiter selects one head.
  generate
    for (genvar gen_ch = 0; gen_ch < 8; gen_ch++) begin : gen_ch_mem
      m_vlsit_sfifo_mem #(
        .PARA_SFIFO_DEPTH         (LPARA_DEPTH),
        .PARA_SFIFO_DATA_W        (PARA_CH_W),
        .PARA_SFIFO_MEM_USE_MACRO (32'd0)
      ) u_ch_mem (
        .i_clk_wr  (i_clk_timer),
        .i_wr_en   (i_ch_wr_en[gen_ch]),
        .i_wr_addr (i_ch_wr_addr[gen_ch]),
        .i_wr_data (i_ch_data[gen_ch]),
        .i_clk_rd  (i_clk_timer),
        .i_rd_addr (i_ch_rd_addr[gen_ch]),
        .o_rd_data (w_ch_head[gen_ch])
      );
    end
  endgenerate
  // Head of the chosen channel
  assign o_ch_head = w_ch_head[i_ch_sel];

  // Shared capture queue
  m_vlsit_sfifo_mem #(
    .PARA_SFIFO_DEPTH         (LPARA_DEPTH),
    .PARA_SFIFO_DATA_W        (PARA_REC_W),
    .PARA_SFIFO_MEM_USE_MACRO (32'd0)
  ) u_queue_mem (
    .i_clk_wr  (i_clk_timer),
    .i_wr_en   (i_queue_wr_en),
    .i_wr_addr (i_queue_wr_addr),
    .i_wr_data (i_queue_data),
    .i_clk_rd  (i_clk_timer),
    .i_rd_addr (i_queue_rd_addr),
    .o_rd_data (o_queue_head)
  );

  // Reserved capture records need no reset: they are read only after they are written.
  always_ff @(posedge i_clk_timer) begin : p_ff_burst
    if (i_burst_wr_en)
      reg_burst[i_burst_wr_idx] <= o_queue_head;
  end
  // Record of the read position
  assign o_burst_rec = reg_burst[i_burst_rd_idx];

  // Valid records wait in the staging area until the whole burst commits.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_stage
    if (!i_rst_n_timer)
      reg_stage <= '0;
    else if (i_clear)
      reg_stage <= '0;
    else if (i_stage_wr_en)
      reg_stage[i_stage_idx] <= i_stage_data;
  end
  // Staging area
  assign o_stage = reg_stage;

  // The batch takes the configured number of staged records.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_batch
    if (!i_rst_n_timer) begin
      reg_batch <= '0;
    end else if (i_clear) begin
      reg_batch <= '0;
    end else if (i_commit) begin
      for (int idx = 0; idx < 4; idx++)
        if (idx < {29'd0, i_commit_count})
          reg_batch[idx] <= reg_stage[idx];
    end
  end
  // Committed batch
  assign o_batch = reg_batch;

endmodule
