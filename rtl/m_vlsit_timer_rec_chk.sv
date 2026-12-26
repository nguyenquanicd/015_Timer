/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Check of the capture and compare/update records (SM-03, REQ-SAFE-004). The
 *                reserved capture record and the queue head are checked before they are read; a
 *                wrong record gives an error for each of its words. A compare/update batch with
 *                a wrong record is not applied at all. All check results come from flops.
 */
`timescale 1ns/1ps

module m_vlsit_timer_rec_chk #(
  // Parameter Description: width of the timestamps and the timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  localparam logic [31:0] LPARA_REC_W = PARA_COUNTER_WIDTH + 32'd32,
  localparam logic [31:0] LPARA_CODE_W = 32'd101
) (
  // Timer clock and reset
  input  wire                         i_clk_timer,
  input  wire                         i_rst_n_timer,

  // Reserved capture record with its code
  input  wire  [LPARA_REC_W-1:0]      i_burst_rec,
  input  wire  [7:0]                  i_burst_code,
  input  wire                         i_burst_open,
  input  wire                         i_burst_done,
  output logic                        o_burst_bad,

  // Queue head with its code: shown to software one clock after it has been checked
  input  wire  [LPARA_REC_W-1:0]      i_queue_head,
  input  wire  [7:0]                  i_queue_code,
  input  wire                         i_cpu_valid,
  input  wire                         i_cpu_pop,
  output logic                        o_cpu_show,
  output logic                        o_head_bad,

  // Flush of the capture path
  input  wire                         i_cap_flush,
  input  wire  [7:0]                  i_cap_flush_busy,

  // Compare/update staging area and batch with their codes
  input  wire  [3:0][LPARA_REC_W-1:0] i_stage,
  input  wire  [3:0][7:0]             i_stage_code,
  input  wire  [3:0][LPARA_REC_W-1:0] i_batch,
  input  wire  [3:0][7:0]             i_batch_code,
  input  wire                         i_commit,
  input  wire  [2:0]                  i_commit_count,
  input  wire                         i_clear,
  input  wire                         i_apply_event,

  // Batch controls, and the same controls after a wrong batch is refused
  input  wire                         i_upd_valid,
  input  wire  [2:0]                  i_upd_count,
  input  wire                         i_upd_period_sel,
  input  wire                         i_upd_psc_sel,
  output logic                        o_upd_valid,
  output logic                        o_upd_period_sel,
  output logic                        o_upd_psc_sel,

  // Error injection for one clock: a record of zeros with one wrong code bit
  input  wire                         i_inj_cap,
  input  wire                         i_inj_cmp,

  // Alarms
  output logic                        o_cap_alarm,
  output logic                        o_cmp_alarm
);

  // Expected sequence counts
  logic [7:0][4:0] reg_cap_seq;
  logic [4:0] reg_cmp_base;
  logic [4:0] w_stage_base;

  // Capture checks
  logic [2:0] w_burst_ch;
  logic [2:0] w_head_ch;
  logic [LPARA_CODE_W-1:0] w_burst_word;
  logic [LPARA_CODE_W-1:0] w_head_word;
  logic [7:0] w_burst_chk;
  logic [7:0] w_head_chk;
  logic [7:0] w_burst_ref;
  logic reg_burst_bad;
  logic reg_burst_alarm;
  logic reg_head_show;
  logic reg_head_bad;

  // Compare/update checks
  logic [3:0] w_stage_bad;
  logic [3:0] w_batch_bad;
  logic reg_stage_bad;
  logic reg_batch_bad;
  logic reg_commit_dly;
  logic w_refuse;
  logic reg_cmp_alarm;

  // Expected count of each channel: it advances with the last word of a stream record or with a
  // software pop, and starts again at a flush.
  assign w_burst_ch = i_burst_rec[PARA_COUNTER_WIDTH +: 3];
  assign w_head_ch  = i_queue_head[PARA_COUNTER_WIDTH +: 3];
  generate
    for (genvar gen_ch = 0; gen_ch < 8; gen_ch++) begin : gen_cap_seq
      // Expected number of the next record of each channel
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_seq
        if (!i_rst_n_timer)
          reg_cap_seq[gen_ch] <= '0;
        else if (i_cap_flush | (|i_cap_flush_busy))
          reg_cap_seq[gen_ch] <= '0;
        else if ((i_burst_done & (w_burst_ch == gen_ch)) | (i_cpu_pop & (w_head_ch == gen_ch)))
          reg_cap_seq[gen_ch] <= reg_cap_seq[gen_ch] + 1'b1;
      end
    end
  endgenerate

  // Reserved record. The injected error replaces it by zeros while no burst is open.
  assign w_burst_word = {reg_cap_seq[w_burst_ch], i_burst_rec[PARA_COUNTER_WIDTH +: 32],
                         64'(i_burst_rec[PARA_COUNTER_WIDTH-1:0])} & {LPARA_CODE_W{~i_inj_cap}};
  // The injection uses a wrong code of a zero record
  assign w_burst_ref  = i_inj_cap ? 8'hfe : i_burst_code;
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (LPARA_CODE_W),
    .PARA_INV    (32'd1)
  ) u_burst_chk (
    .i_data (w_burst_word),
    .o_code (w_burst_chk)
  );

  // Queue head
  assign w_head_word = {reg_cap_seq[w_head_ch], i_queue_head[PARA_COUNTER_WIDTH +: 32],
                        64'(i_queue_head[PARA_COUNTER_WIDTH-1:0])};
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (LPARA_CODE_W),
    .PARA_INV    (32'd1)
  ) u_head_chk (
    .i_data (w_head_word),
    .o_code (w_head_chk)
  );

  // Registered capture results. After a pop the next head is hidden until its check is done.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_result
    if (!i_rst_n_timer) begin
      reg_burst_bad   <= 1'b0;
      reg_burst_alarm <= 1'b0;
      reg_head_show   <= 1'b0;
      reg_head_bad    <= 1'b0;
    end else begin
      reg_burst_bad   <= i_burst_open & (w_burst_chk != w_burst_ref);
      reg_burst_alarm <= (i_burst_open | i_inj_cap) & (w_burst_chk != w_burst_ref);
      reg_head_show   <= i_cpu_valid & ~i_cpu_pop;
      reg_head_bad    <= i_cpu_valid & ~i_cpu_pop & (w_head_chk != i_queue_code);
    end
  end
  // Result outputs
  assign o_burst_bad = reg_burst_bad;
  assign o_cpu_show  = reg_head_show & i_cpu_valid;
  assign o_head_bad  = reg_head_bad;
  assign o_cap_alarm = reg_burst_alarm | reg_head_bad;

  // The staged records follow the waiting batch, if there is one.
  // The numbers are stored one clock ahead; no record is committed or applied right after a change.
  assign w_stage_base = reg_cmp_base + ({2'd0, i_upd_count} & {5{i_upd_valid}});
  generate
    for (genvar gen_rec = 0; gen_rec < 4; gen_rec++) begin : gen_cmp_chk
      logic [4:0] reg_stage_seq;
      logic [4:0] reg_batch_seq;
      logic [LPARA_CODE_W-1:0] w_stage_word;
      logic [LPARA_CODE_W-1:0] w_batch_word;
      logic [7:0] w_stage_chk;
      logic [7:0] w_batch_chk;
      logic [7:0] w_batch_ref;
      logic w_inj_here;

      // Record of the staging area
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_seq
        if (!i_rst_n_timer) begin
          reg_stage_seq <= gen_rec;
          reg_batch_seq <= gen_rec;
        end else begin
          reg_stage_seq <= w_stage_base + gen_rec;
          reg_batch_seq <= reg_cmp_base + gen_rec;
        end
      end
      // Data of the staged record with its expected number
      assign w_stage_word = {reg_stage_seq, i_stage[gen_rec][PARA_COUNTER_WIDTH +: 32],
                             64'(i_stage[gen_rec][PARA_COUNTER_WIDTH-1:0])};
      m_vlsit_timer_crc8 #(
        .PARA_DATA_W (LPARA_CODE_W),
        .PARA_INV    (32'd1)
      ) u_stage_chk (
        .i_data (w_stage_word),
        .o_code (w_stage_chk)
      );
      // Check of a staged record at the commit
      assign w_stage_bad[gen_rec] = (gen_rec < i_commit_count) &
                                    (w_stage_chk != i_stage_code[gen_rec]);

      // Record of the batch; the injected error uses the checker of record 0.
      assign w_inj_here   = i_inj_cmp & (gen_rec == 0);
      assign w_batch_word = {reg_batch_seq, i_batch[gen_rec][PARA_COUNTER_WIDTH +: 32],
                             64'(i_batch[gen_rec][PARA_COUNTER_WIDTH-1:0])} &
                            {LPARA_CODE_W{~w_inj_here}};
      // The injection uses a wrong code of a zero record
      assign w_batch_ref  = w_inj_here ? 8'hfe : i_batch_code[gen_rec];
      m_vlsit_timer_crc8 #(
        .PARA_DATA_W (LPARA_CODE_W),
        .PARA_INV    (32'd1)
      ) u_batch_chk (
        .i_data (w_batch_word),
        .o_code (w_batch_chk)
      );
      // Check of a waiting batch record in every clock
      assign w_batch_bad[gen_rec] = (((gen_rec < i_upd_count) & i_upd_valid) | w_inj_here) &
                                    (w_batch_chk != w_batch_ref);
    end
  endgenerate

  // Committed records that are applied or dropped, and the registered results. The batch can be
  // applied in the first clock after its commit; the result of the staging area covers that clock.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_result
    if (!i_rst_n_timer) begin
      reg_cmp_base   <= '0;
      reg_stage_bad  <= 1'b0;
      reg_batch_bad  <= 1'b0;
      reg_commit_dly <= 1'b0;
      reg_cmp_alarm  <= 1'b0;
    end else begin
      casez ({i_clear, i_apply_event & i_upd_valid})
        2'b1?:   reg_cmp_base <= '0;
        2'b01:   reg_cmp_base <= reg_cmp_base + {2'd0, i_upd_count};
        default: reg_cmp_base <= reg_cmp_base;
      endcase
      reg_stage_bad  <= (|w_stage_bad);
      reg_batch_bad  <= (|w_batch_bad);
      reg_commit_dly <= i_commit;
      reg_cmp_alarm  <= (reg_commit_dly & reg_stage_bad) | reg_batch_bad;
    end
  end

  // A wrong batch does not reach the timing core. It is taken out at the commit event as usual.
  assign w_refuse         = reg_commit_dly ? reg_stage_bad : reg_batch_bad;
  assign o_upd_valid      = i_upd_valid & ~w_refuse;
  assign o_upd_period_sel = i_upd_period_sel & ~w_refuse;
  assign o_upd_psc_sel    = i_upd_psc_sel & ~w_refuse;
  assign o_cmp_alarm      = reg_cmp_alarm;

endmodule
