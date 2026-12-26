/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Data path around the record storage: write data of the channel FIFOs, the
 *                tagged record of the shared queue, the word selection of a stream read, the
 *                queue head for software and the fields of the committed batch.
 */
`timescale 1ns/1ps

module m_vlsit_timer_rec_path #(
  // Parameter Description: width of the timestamps and the timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  localparam logic [31:0] LPARA_CH_W = PARA_COUNTER_WIDTH + 32'd1,
  localparam logic [31:0] LPARA_REC_W = PARA_COUNTER_WIDTH + 32'd32
) (
  // Capture event data and the channel FIFO entries {timestamp, rising edge}
  input  wire  [PARA_COUNTER_WIDTH-1:0]      i_count,
  input  wire  [7:0]                         i_cap_rising,
  output logic [7:0][LPARA_CH_W-1:0]         o_ch_data,

  // Tagged record {27'd0, edge type, channel, timestamp} for the shared queue
  input  wire  [LPARA_CH_W-1:0]              i_ch_head,
  input  wire  [2:0]                         i_ch_sel,
  output logic [LPARA_REC_W-1:0]             o_queue_data,

  // Stream read: record of the burst, beat number, accepted beat
  input  wire  [LPARA_REC_W-1:0]             i_burst_rec,
  input  wire  [1:0]                         i_rd_beat,
  input  wire                                i_rd_en,
  output logic [31:0]                        o_stream_rdata,

  // Queue head for software: {valid, edge type, channel} and timestamp
  input  wire  [PARA_COUNTER_WIDTH+4:0]      i_queue_head,
  input  wire                                i_cpu_valid,
  output logic [5:0]                         o_cap_tag,
  output logic [63:0]                        o_cap_dat,

  // Kinds of the staged records and fields of the committed batch
  input  wire  [3:0][LPARA_REC_W-1:0]        i_stage,
  input  wire  [3:0][LPARA_REC_W-1:0]        i_batch,
  output logic [3:0][1:0]                    o_stage_kind,
  output logic [3:0][4:0]                    o_batch_tag,
  output logic [3:0][PARA_COUNTER_WIDTH-1:0] o_batch_value
);

  // Words of the record in the order of the stream beats
  logic [2:0][31:0] w_word;
  logic [63:0] w_burst_time;
  logic [63:0] w_head_time;

  // All channels store the same count; the entry differs in the edge.
  generate
    for (genvar gen_ch = 0; gen_ch < 8; gen_ch++) begin : gen_ch_data
      // Channel FIFO entry
      assign o_ch_data[gen_ch] = {i_count, i_cap_rising[gen_ch]};
    end
  endgenerate

  // Edge type 0 is a rising edge and 1 a falling edge.
  assign o_queue_data = {28'd0, ~i_ch_head[0], i_ch_sel, i_ch_head[PARA_COUNTER_WIDTH:1]};

  // Stream beats: tag, low value word, then the high value word of a 64-bit value
  assign w_burst_time = 64'(i_burst_rec[PARA_COUNTER_WIDTH-1:0]);
  assign w_word[0]    = i_burst_rec[PARA_COUNTER_WIDTH +: 32];
  assign w_word[1]    = w_burst_time[31:0];
  assign w_word[2]    = w_burst_time[63:32];
  assign o_stream_rdata = ({32{i_rd_en & (i_rd_beat == 2'd0)}} & w_word[0]) |
                          ({32{i_rd_en & (i_rd_beat == 2'd1)}} & w_word[1]) |
                          ({32{i_rd_en & (i_rd_beat == 2'd2)}} & w_word[2]);

  // The software view of the queue head is 0 while no record is shown.
  assign w_head_time = 64'(i_queue_head[PARA_COUNTER_WIDTH-1:0]);
  assign o_cap_tag   = {6{i_cpu_valid}} & {1'b1, i_queue_head[PARA_COUNTER_WIDTH +: 5]};
  assign o_cap_dat   = {64{i_cpu_valid}} & w_head_time;

  // Field view of the staged records and of the batch
  generate
    for (genvar gen_rec = 0; gen_rec < 4; gen_rec++) begin : gen_fields
      // Record kind and batch fields
      assign o_stage_kind[gen_rec]  = i_stage[gen_rec][PARA_COUNTER_WIDTH+3 +: 2];
      assign o_batch_tag[gen_rec]   = i_batch[gen_rec][PARA_COUNTER_WIDTH +: 5];
      assign o_batch_value[gen_rec] = i_batch[gen_rec][PARA_COUNTER_WIDTH-1:0];
    end
  endgenerate

endmodule
