/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Control of the two DMA groups: req/ack handshake, burst reservation, stream
 *                beat checks, record parser and clear sequence. The capture group sends tagged
 *                timestamps, the compare/update group receives timing values that are applied
 *                together. The records are stored outside, in m_vlsit_timer_rec_mem, so this
 *                module can be part of the lockstep region of SM-04.
 */
`timescale 1ns/1ps

module m_vlsit_timer_dma #(
  // Parameter Description: width of the timestamp and timing-value payload.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32,
  // Parameter Description: number of output channels addressed by compare/update tags.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_OUTPUT_COUNT = 4,
  // Parameter Description: 1 adds one wait clock after the copy of the capture records, so that the
  // registered result of the record check is ready before the first read.
  // Parameter values: 0 (no record check) or 1 (record check present); default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_REC_CHECK = 32'd0,
  localparam logic [31:0] LPARA_RECORD_W = 32 + PARA_COUNTER_WIDTH
) (
  // Timer clock and reset
  input  wire                       i_clk_timer,
  input  wire                       i_rst_n_timer,

  // Capture-record queue input and dequeue control
  input  wire                       i_cap_valid,
  input  wire  [2:0]                i_cap_level,
  input  wire                       i_cap_flush_busy,
  output logic                      o_cap_pop,
  output logic                      o_cap_flush_clear,

  // Reserved capture records: write position, read position and read progress
  output logic [1:0]                o_cap_copy_idx,
  output logic [1:0]                o_cap_rd_idx,
  output logic [1:0]                o_cap_rd_beat,
  output logic                      o_cap_rd_en,
  output logic                      o_cap_rec_open,
  output logic                      o_cap_rec_done,

  // Staged and committed compare/update records: write control, record kinds of the stage
  output logic [LPARA_RECORD_W-1:0] o_cmp_record,
  output logic                      o_cmp_stage_wr,
  output logic [1:0]                o_cmp_stage_idx,
  output logic                      o_cmp_commit,
  output logic [2:0]                o_cmp_expected,
  output logic                      o_cmp_clear,
  output logic                      o_cmp_beat_en,
  output logic [1:0]                o_cmp_beat_idx,
  input  wire  [3:0][1:0]           i_cmp_stage_kind,

  // DMA enables, record-count configuration and timer boundary
  input  wire                       i_cap_en,
  input  wire                       i_cmp_en,
  input  wire  [1:0]                i_cap_record_cfg,
  input  wire  [1:0]                i_cmp_record_cfg,
  input  wire                       i_update_event,

  // Capture and compare/update req/ack handshakes (synchronous to i_clk_timer)
  output logic                      o_dma_cap_req,
  input  wire                       i_dma_cap_ack,
  output logic                      o_dma_cmp_req,
  input  wire                       i_dma_cmp_ack,

  // CSR clear requests and completion pulses (the pulse loads 0 into the rwi clear bit)
  input  wire                       i_cap_clr,
  input  wire                       i_cmp_clr,
  output logic                      o_cap_clr_done,
  output logic                      o_cmp_clr_done,

  // APB stream beat in the timer domain
  input  wire                       i_stream_req,
  input  wire                       i_stream_write,
  input  wire                       i_stream_cap_sel,
  input  wire                       i_stream_cmp_sel,
  input  wire  [31:0]               i_stream_wdata,
  input  wire  [3:0]                i_stream_wstrb,
  output logic                      o_stream_ready,
  output logic                      o_stream_error,

  // Transactional compare/update batch, consumed atomically at a boundary
  output logic                      o_update_batch_valid,
  output logic [2:0]                o_update_batch_count,
  output logic                      o_update_period_sel,
  output logic                      o_update_period_zero,
  output logic                      o_update_prescale_sel,
  output logic                      o_update_prescale_zero,
  output logic                      o_dma_error_event,
  output logic                      o_cmp_overflow_event,

  // DMA and reservation state for the CSR status register
  output logic [2:0]                o_cap_queue_level,
  output logic [2:0]                o_cmp_queue_level,
  output logic [2:0]                o_cap_reserved_count,
  output logic [2:0]                o_cmp_reserved_count,
  output logic                      o_cap_req_status,
  output logic                      o_cap_burst_status,
  output logic                      o_cap_clr_status,
  output logic                      o_cmp_req_status,
  output logic                      o_cmp_burst_status,
  output logic                      o_cmp_clr_status
);

  // Handshake state of each DMA group. REQ holds req until ack, WAITLOW holds the group until the
  // DMA drops ack, ERR waits for the CSR clear, and CLEAR/WAIT/DONE are the recovery sequence.
  typedef enum logic [2:0] {
    ENUM_ST_DMA_IDLE    = 3'b000,
    ENUM_ST_DMA_REQ     = 3'b001,
    ENUM_ST_DMA_WAITLOW = 3'b010,
    ENUM_ST_DMA_ERR     = 3'b011,
    ENUM_ST_DMA_CLEAR   = 3'b100,
    ENUM_ST_DMA_WAIT    = 3'b101,
    ENUM_ST_DMA_DONE    = 3'b110
  } dma_state_type_def;
  dma_state_type_def reg_fsm_cap_current_state;
  dma_state_type_def w_fsm_cap_nxt_state;
  dma_state_type_def reg_fsm_cmp_current_state;
  dma_state_type_def w_fsm_cmp_nxt_state;

  // Capture reservation and burst state
  logic w_cap_rd_wait;
  logic [2:0] reg_cap_expected;
  logic [2:0] w_cap_cfg_records;
  logic [2:0] reg_cap_fill_count;
  logic [2:0] reg_cap_record_index;
  logic [1:0] reg_cap_beat_index;
  logic reg_cap_active;
  logic reg_cap_copying;
  logic reg_cap_filled;
  logic reg_cap_req;
  logic reg_cap_ack_d;
  logic w_cap_request;
  logic w_cap_start;
  logic w_cap_copy;
  logic w_cap_copy_last;
  logic w_cap_clear;
  logic w_cap_flush;
  logic w_cap_beat_last;
  logic w_cap_stream_access;
  logic w_cap_stream_handshake;
  logic w_cap_ack_spurious;
  logic w_cap_ack_good;
  logic w_cap_release;
  logic w_cap_clr_busy;
  logic reg_cap_flush_busy_seen;

  // Compare/update write parser and commit batch state
  logic [2:0] reg_cmp_expected;
  logic [2:0] w_cmp_cfg_records;
  logic [2:0] reg_cmp_received;
  logic [1:0] reg_cmp_beat_index;
  logic [31:0] reg_cmp_tag;
  logic reg_cmp_active;
  logic reg_cmp_invalid;
  logic reg_cmp_batch_valid;
  logic [2:0] reg_cmp_batch_count;
  logic reg_cmp_req;
  logic reg_cmp_ack_d;
  logic w_cmp_request;
  logic w_cmp_start;
  logic w_cmp_stream_access;
  logic w_cmp_stream_handshake;
  logic w_cmp_tag_valid;
  logic w_cmp_ack_spurious;
  logic w_cmp_ack_good;
  logic w_cmp_commit;
  logic w_cmp_clear;
  logic w_cmp_beat_step;
  logic w_cmp_record_end;
  logic w_cmp_record_bad;
  logic w_cmp_value_fits_psc;
  logic w_cmp_value_zero;
  logic [3:0] reg_cmp_stage_zero;
  logic reg_upd_period_sel;
  logic reg_upd_period_zero;
  logic reg_upd_prescale_sel;
  logic reg_upd_prescale_zero;
  logic w_upd_period_sel;
  logic w_upd_period_zero;
  logic w_upd_prescale_sel;
  logic w_upd_prescale_zero;
  logic w_cmp_clr_busy;
  logic [LPARA_RECORD_W-1:0] w_cmp_record_input;
  logic reg_cap_error_event;
  logic reg_cmp_error_event;
  logic w_stream_error;
  logic w_stream_ready;
  logic w_stream_address_valid;
  logic w_capture_stream_done;
  logic w_compare_stream_room;

  // Convert two-bit count-minus-one encodings into one through four records.
  assign w_cap_cfg_records = {1'b0, i_cap_record_cfg} + 3'd1;
  assign w_cmp_cfg_records = {1'b0, i_cmp_record_cfg} + 3'd1;

  // A new burst starts only when its group is enabled, from idle, with no clear requested, no
  // ack still high from the DMA, and (capture) enough complete records or (compare/update) an
  // empty staging area.
  assign w_cap_request = i_cap_en & ~reg_cap_active & ~reg_cap_copying & ~reg_cap_filled &
                         ~i_dma_cap_ack & (i_cap_level >= w_cap_cfg_records);
  // A compare burst is requested when no batch waits
  assign w_cmp_request = i_cmp_en & ~reg_cmp_active & ~reg_cmp_batch_valid & ~i_dma_cmp_ack;
  assign w_cap_ack_spurious = i_dma_cap_ack & ~reg_cap_ack_d;
  assign w_cmp_ack_spurious = i_dma_cmp_ack & ~reg_cmp_ack_d;
  assign w_cap_start = (reg_fsm_cap_current_state == ENUM_ST_DMA_IDLE) & ~i_cap_clr &
                       ~w_cap_ack_spurious & w_cap_request;
  // Start of a compare burst
  assign w_cmp_start = (reg_fsm_cmp_current_state == ENUM_ST_DMA_IDLE) & ~i_cmp_clr &
                       ~w_cmp_ack_spurious & w_cmp_request;

  // ack is a valid burst completion only when the APB stream beats of the whole burst are done.
  assign w_cap_ack_good = w_capture_stream_done;
  assign w_cmp_ack_good = reg_cmp_active & ~reg_cmp_invalid &
                          (reg_cmp_received == reg_cmp_expected) &
                          (reg_cmp_beat_index == '0);
  // End of a complete capture burst
  assign w_cap_release = (reg_fsm_cap_current_state == ENUM_ST_DMA_REQ) & i_dma_cap_ack & w_cap_ack_good;
  assign w_cmp_commit  = (reg_fsm_cmp_current_state == ENUM_ST_DMA_REQ) & i_dma_cmp_ack & w_cmp_ack_good;

  // One record is copied from the queue in each clock
  assign w_cap_copy = reg_cap_copying & i_cap_valid;
  assign w_cap_copy_last = w_cap_copy & ((reg_cap_fill_count + 1'b1) >= reg_cap_expected);
  // CLEAR state decodes of both groups.
  assign w_cap_clear = (reg_fsm_cap_current_state == ENUM_ST_DMA_CLEAR);
  assign w_cmp_clear = (reg_fsm_cmp_current_state == ENUM_ST_DMA_CLEAR);
  // A clear and the release of a finished burst both empty the reservation.
  assign w_cap_flush = w_cap_clear | w_cap_release;
  assign w_cap_beat_last = (reg_cap_beat_index == ((PARA_COUNTER_WIDTH == 32) ? 2'd1 : 2'd2));
  assign o_cap_pop = w_cap_copy;
  assign o_cap_flush_clear = w_cap_clear;
  assign o_cap_clr_done = (reg_fsm_cap_current_state == ENUM_ST_DMA_DONE);
  assign o_cmp_clr_done = (reg_fsm_cmp_current_state == ENUM_ST_DMA_DONE);
  assign w_cap_clr_busy = (reg_fsm_cap_current_state == ENUM_ST_DMA_CLEAR) |
                          (reg_fsm_cap_current_state == ENUM_ST_DMA_WAIT) |
                          (reg_fsm_cap_current_state == ENUM_ST_DMA_DONE);
  // A clear is active or asked for
  assign w_cmp_clr_busy = (reg_fsm_cmp_current_state == ENUM_ST_DMA_CLEAR) |
                          (reg_fsm_cmp_current_state == ENUM_ST_DMA_DONE);
  // Request outputs
  assign o_dma_cap_req = reg_cap_req;
  assign o_dma_cmp_req = reg_cmp_req;

  // Capture queue level/status and compare batch occupancy feed the generated CSR status inputs.
  assign o_cap_queue_level = i_cap_level;
  assign o_cmp_queue_level = reg_cmp_batch_valid ? reg_cmp_batch_count : reg_cmp_received;
  assign o_cap_reserved_count = reg_cap_active ? reg_cap_expected : 3'd0;
  assign o_cmp_reserved_count = reg_cmp_active ? (reg_cmp_expected - reg_cmp_received) :
                                reg_cmp_batch_valid ? reg_cmp_batch_count : 3'd0;
  // State for the status register
  assign o_cap_req_status = reg_cap_req;
  assign o_cap_burst_status = reg_cap_active;
  assign o_cap_clr_status = w_cap_clr_busy;
  assign o_cmp_req_status = reg_cmp_req;
  assign o_cmp_burst_status = reg_cmp_active;
  assign o_cmp_clr_status = w_cmp_clr_busy;
  assign o_update_batch_valid = reg_cmp_batch_valid;
  assign o_update_batch_count = reg_cmp_batch_count;
  assign o_update_period_sel = reg_cmp_batch_valid & reg_upd_period_sel;
  assign o_update_period_zero = reg_upd_period_zero;
  assign o_update_prescale_sel = reg_cmp_batch_valid & reg_upd_prescale_sel;
  assign o_update_prescale_zero = reg_upd_prescale_zero;

  // Record storage control. The storage and the read data selection are outside of this module.
  assign o_cap_copy_idx  = reg_cap_fill_count[1:0];
  assign o_cap_rd_idx    = reg_cap_record_index[1:0];
  assign o_cap_rd_beat   = reg_cap_beat_index;
  assign o_cap_rd_en     = w_cap_stream_handshake;
  assign o_cap_rec_open  = reg_cap_filled & (reg_cap_record_index < reg_cap_expected);
  assign o_cap_rec_done  = w_cap_stream_handshake & w_cap_beat_last;
  assign o_cmp_record    = w_cmp_record_input;
  assign o_cmp_stage_wr  = w_cmp_record_end & w_cmp_tag_valid;
  assign o_cmp_stage_idx = reg_cmp_received[1:0];
  assign o_cmp_commit    = w_cmp_commit;
  assign o_cmp_expected  = reg_cmp_expected;
  assign o_cmp_clear     = w_cmp_clear;
  assign o_cmp_beat_en   = w_cmp_stream_handshake;
  assign o_cmp_beat_idx  = reg_cmp_beat_index;

  // A read waits while the records are copied and, with a record check, one clock longer.
  generate
    if (PARA_REC_CHECK == 32'd1) begin : gen_rec_wait
      logic reg_cap_copying_dly;
      // With the record check a read waits one more clock for the check result
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_copying_dly
        if (!i_rst_n_timer)
          reg_cap_copying_dly <= 1'b0;
        else
          reg_cap_copying_dly <= reg_cap_copying;
      end
      // A read waits for the copy and the check
      assign w_cap_rd_wait = reg_cap_copying | reg_cap_copying_dly;
    end else begin : gen_no_rec_wait
      // A read waits for the copy
      assign w_cap_rd_wait = reg_cap_copying;
    end
  endgenerate

  // Determine whether a stream address and operation are valid before changing any queue state.
  assign w_stream_address_valid = i_stream_cap_sel | i_stream_cmp_sel;
  // Stream port decode
  assign w_cap_stream_access = i_stream_req & i_stream_cap_sel;
  // Compare/update stream port
  assign w_cmp_stream_access = i_stream_req & i_stream_cmp_sel;
  // The record index moves on with the last beat of a record, so it tells when a burst is read.
  assign w_capture_stream_done = reg_cap_filled & (reg_cap_record_index >= reg_cap_expected);
  assign w_compare_stream_room = (reg_cmp_received < reg_cmp_expected) &
                                 (reg_cmp_received < 3'd4);
  // The low value word is stored only when a 64-bit value needs a third beat.
  generate
    if (PARA_COUNTER_WIDTH == 64) begin : gen_cmp_record_64
      logic [31:0] reg_cmp_value_low;
      // Low value word, held for the high word
      always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_value_low
        if (!i_rst_n_timer)
          reg_cmp_value_low <= '0;
        else if (w_cmp_clear)
          reg_cmp_value_low <= '0;
        else if (w_cmp_stream_handshake & (reg_cmp_beat_index == 2'd1))
          reg_cmp_value_low <= i_stream_wdata;
      end
      // Record of three beats
      assign w_cmp_record_input = {reg_cmp_tag, i_stream_wdata, reg_cmp_value_low};
    end else begin : gen_cmp_record_32
      // Record of two beats
      assign w_cmp_record_input = {reg_cmp_tag, i_stream_wdata};
    end
  endgenerate

  // A record is valid when its target exists and, for the prescaler, its value fits in 16 bits.
  function automatic logic w_cmp_record_valid(input logic [31:0] i_tag, input logic i_value_fits_psc);
    begin
      case (i_tag[4:3])
        2'b00: w_cmp_record_valid = (i_tag[31:5] == '0) &
                                    ({1'b0, i_tag[2:0]} < PARA_OUTPUT_COUNT[3:0]);
        2'b01: w_cmp_record_valid = (i_tag[31:5] == '0) &
                                    (i_tag[2:0] == '0);
        2'b10: w_cmp_record_valid = (i_tag[31:5] == '0) &
                                    (i_tag[2:0] == '0) & i_value_fits_psc;
        2'b11: w_cmp_record_valid = (i_tag[31:5] == '0) &
                                    ({1'b0, i_tag[2:0]} < PARA_OUTPUT_COUNT[3:0]);
        default: w_cmp_record_valid = 1'b0;
      endcase
    end
  endfunction

  // Validate record tags and payload constraints before accepting a staged command.
  assign w_cmp_value_fits_psc = (w_cmp_record_input[PARA_COUNTER_WIDTH-1:16] == '0);
  assign w_cmp_value_zero = (w_cmp_record_input[PARA_COUNTER_WIDTH-1:0] == '0);
  assign w_cmp_tag_valid = w_cmp_record_valid(reg_cmp_tag, w_cmp_value_fits_psc);

  // Write beats: the tag comes first and the last value word ends the record.
  assign w_cmp_beat_step = w_cmp_stream_handshake & ~reg_cmp_beat_index[1];
  // A record ends at beat 1 with a 32-bit value and at beat 2 with a 64-bit value.
  assign w_cmp_record_end = w_cmp_stream_handshake &
                            ((reg_cmp_beat_index == 2'd2) |
                             ((reg_cmp_beat_index == 2'd1) & (PARA_COUNTER_WIDTH == 32)));
  // A bad tag, a bad value, or an unknown beat position makes the burst invalid.
  assign w_cmp_record_bad = (w_cmp_stream_handshake & (reg_cmp_beat_index == 2'd0) &
                             (i_stream_wdata[31:5] != '0)) |
                            (w_cmp_record_end & ~w_cmp_tag_valid) |
                            (w_cmp_stream_handshake & (reg_cmp_beat_index == 2'd3));

  // Stream beats are refused while either group is clearing.
  always_comb begin : p_com_stream_rsp
    w_stream_error = 1'b0;
    w_stream_ready = 1'b0;
    case (1'b1)
      ~i_stream_req: begin
        w_stream_ready = 1'b0;
      end
      (w_cap_clr_busy | w_cmp_clr_busy): begin
        w_stream_ready = 1'b1;
        w_stream_error = 1'b1;
      end
      ~w_stream_address_valid: begin
        w_stream_ready = 1'b1;
        w_stream_error = 1'b1;
      end
      (i_stream_write & (i_stream_wstrb != 4'hf)): begin
        w_stream_ready = 1'b1;
        w_stream_error = 1'b1;
      end
      // A read that arrives while the reserved records are copied waits for at most five clocks.
      (w_cap_stream_access & ~i_stream_write & w_cap_rd_wait): begin
        w_stream_ready = 1'b0;
      end
      w_cap_stream_access: begin
        w_stream_ready = 1'b1;
        if (i_stream_write | ~reg_cap_filled | w_capture_stream_done |
            (reg_cap_record_index >= reg_cap_expected)) begin
          w_stream_error = 1'b1;
        end else begin
          // The third beat exists only with a 64-bit value; a fourth one never exists.
          w_stream_error = (reg_cap_beat_index == 2'd3) |
                           ((PARA_COUNTER_WIDTH == 32) & (reg_cap_beat_index == 2'd2));
        end
      end
      w_cmp_stream_access: begin
        w_stream_ready = 1'b1;
        if (~i_stream_write | ~reg_cmp_active | ~w_compare_stream_room)
          w_stream_error = 1'b1;
      end
      default: begin
        w_stream_ready = i_stream_req;
        w_stream_error = i_stream_req;
      end
    endcase
  end
  // Answer to the stream beat
  assign o_stream_ready = w_stream_ready;
  assign o_stream_error = w_stream_error;
  // Accepted beats. Each group uses only its own conditions, so the state of one group does not
  // pass through the response logic of the other. They equal: ready and no error.
  assign w_cap_stream_handshake = w_cap_stream_access & ~i_stream_write &
                                  ~w_cap_clr_busy & ~w_cmp_clr_busy & ~w_cap_rd_wait &
                                  reg_cap_filled & (reg_cap_record_index < reg_cap_expected) &
                                  ((reg_cap_beat_index <= 2'd1) |
                                   ((PARA_COUNTER_WIDTH == 64) & (reg_cap_beat_index == 2'd2)));
  // Accepted compare/update beat
  assign w_cmp_stream_handshake = w_cmp_stream_access & i_stream_write & (i_stream_wstrb == 4'hf) &
                                  ~w_cap_clr_busy & ~w_cmp_clr_busy &
                                  reg_cmp_active & w_compare_stream_room;

  // A compare/update write is an overflow when all configured slots hold records or when the
  // committed batch still waits for the update boundary.
  assign o_cmp_overflow_event = w_cmp_stream_access & i_stream_write & (i_stream_wstrb == 4'hf) &
                                ~w_cap_clr_busy & ~w_cmp_clr_busy &
                                (reg_cmp_active ? ~w_compare_stream_room : reg_cmp_batch_valid);

  // Capture handshake transitions: req is held until ack; a clear request has priority.
  always_comb begin : p_com_cap_nxt
    w_fsm_cap_nxt_state = reg_fsm_cap_current_state;
    case (reg_fsm_cap_current_state)
      ENUM_ST_DMA_IDLE: begin
        casez ({i_cap_clr, w_cap_ack_spurious, w_cap_request})
          3'b1??: w_fsm_cap_nxt_state = ENUM_ST_DMA_CLEAR;
          3'b01?: w_fsm_cap_nxt_state = ENUM_ST_DMA_ERR;
          3'b001: w_fsm_cap_nxt_state = ENUM_ST_DMA_REQ;
          default: w_fsm_cap_nxt_state = ENUM_ST_DMA_IDLE;
        endcase
      end
      ENUM_ST_DMA_REQ: begin
        casez ({i_cap_clr, i_dma_cap_ack, w_cap_ack_good})
          3'b1??:  w_fsm_cap_nxt_state = ENUM_ST_DMA_CLEAR;
          3'b011:  w_fsm_cap_nxt_state = ENUM_ST_DMA_WAITLOW;
          3'b010:  w_fsm_cap_nxt_state = ENUM_ST_DMA_ERR;
          default: w_fsm_cap_nxt_state = ENUM_ST_DMA_REQ;
        endcase
      end
      ENUM_ST_DMA_WAITLOW: begin
        if (i_cap_clr)
          w_fsm_cap_nxt_state = ENUM_ST_DMA_CLEAR;
        else if (~i_dma_cap_ack)
          w_fsm_cap_nxt_state = ENUM_ST_DMA_IDLE;
      end
      ENUM_ST_DMA_ERR: begin
        if (i_cap_clr)
          w_fsm_cap_nxt_state = ENUM_ST_DMA_CLEAR;
      end
      ENUM_ST_DMA_CLEAR: w_fsm_cap_nxt_state = ENUM_ST_DMA_WAIT;
      ENUM_ST_DMA_WAIT: begin
        if (~i_cap_flush_busy & reg_cap_flush_busy_seen)
          w_fsm_cap_nxt_state = ENUM_ST_DMA_DONE;
      end
      ENUM_ST_DMA_DONE: w_fsm_cap_nxt_state = ENUM_ST_DMA_IDLE;
      default: w_fsm_cap_nxt_state = ENUM_ST_DMA_IDLE;
    endcase
  end

  // Capture handshake state register.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_fsm_cap
    if (!i_rst_n_timer)
      reg_fsm_cap_current_state <= ENUM_ST_DMA_IDLE;
    else
      reg_fsm_cap_current_state <= w_fsm_cap_nxt_state;
  end

  // Registered req output and sampled ack used to detect a rising ack edge.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_req_ack
    if (!i_rst_n_timer) begin
      reg_cap_req <= 1'b0;
      reg_cap_ack_d <= 1'b0;
    end else begin
      reg_cap_req <= (w_fsm_cap_nxt_state == ENUM_ST_DMA_REQ);
      reg_cap_ack_d <= i_dma_cap_ack;
    end
  end

  // Track completion of all per-channel and shared FIFO reset handshakes.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_flush_busy
    if (!i_rst_n_timer) begin
      reg_cap_flush_busy_seen <= 1'b0;
    end else begin
      if (reg_fsm_cap_current_state == ENUM_ST_DMA_CLEAR)
        reg_cap_flush_busy_seen <= 1'b0;
      else if ((reg_fsm_cap_current_state == ENUM_ST_DMA_WAIT) & i_cap_flush_busy)
        reg_cap_flush_busy_seen <= 1'b1;
    end
  end

  // Capture burst status: a start opens a reservation, the last copied record fills it, and a
  // release or a clear ends it.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_sts
    if (!i_rst_n_timer) begin
      reg_cap_expected <= 3'd1;
      reg_cap_active <= 1'b0;
      reg_cap_copying <= 1'b0;
      reg_cap_filled <= 1'b0;
    end else begin
      if (w_cap_clear)
        reg_cap_expected <= 3'd1;
      else if (w_cap_start)
        reg_cap_expected <= w_cap_cfg_records;

      if (w_cap_flush)
        reg_cap_active <= 1'b0;
      else if (w_cap_start)
        reg_cap_active <= 1'b1;

      if (w_cap_flush | w_cap_copy_last)
        reg_cap_copying <= 1'b0;
      else if (w_cap_start)
        reg_cap_copying <= 1'b1;

      casez ({w_cap_flush, w_cap_copy_last, w_cap_start})
        3'b1??: reg_cap_filled <= 1'b0;
        3'b01?: reg_cap_filled <= 1'b1;
        3'b001: reg_cap_filled <= 1'b0;
        default: reg_cap_filled <= reg_cap_filled;
      endcase
    end
  end

  // Capture burst counters: records copied, words read, and the position of the next read beat.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_count
    if (!i_rst_n_timer) begin
      reg_cap_fill_count <= '0;
      reg_cap_record_index <= '0;
      reg_cap_beat_index <= '0;
    end else begin
      casez ({w_cap_flush, w_cap_copy, w_cap_start})
        3'b1??: reg_cap_fill_count <= '0;
        3'b01?: reg_cap_fill_count <= reg_cap_fill_count + 1'b1;
        3'b001: reg_cap_fill_count <= '0;
        default: reg_cap_fill_count <= reg_cap_fill_count;
      endcase

      casez ({w_cap_flush, w_cap_stream_handshake & w_cap_beat_last, w_cap_start})
        3'b1??: reg_cap_record_index <= '0;
        3'b01?: reg_cap_record_index <= reg_cap_record_index + 1'b1;
        3'b001: reg_cap_record_index <= '0;
        default: reg_cap_record_index <= reg_cap_record_index;
      endcase

      casez ({w_cap_flush, w_cap_stream_handshake, w_cap_start})
        3'b1??: begin
          reg_cap_beat_index <= '0;
        end
        3'b01?: begin
          reg_cap_beat_index <= w_cap_beat_last ? 2'd0 : (reg_cap_beat_index + 1'b1);
        end
        3'b001: begin
          reg_cap_beat_index <= '0;
        end
        default: begin
          reg_cap_beat_index <= reg_cap_beat_index;
        end
      endcase
    end
  end

  // Protocol error: ack before the burst is complete, or ack with no request.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cap_err
    if (!i_rst_n_timer)
      reg_cap_error_event <= 1'b0;
    else
      reg_cap_error_event <= ~i_cap_clr &
        (((reg_fsm_cap_current_state == ENUM_ST_DMA_REQ) & i_dma_cap_ack & ~w_cap_ack_good) |
         ((reg_fsm_cap_current_state == ENUM_ST_DMA_IDLE) & w_cap_ack_spurious));
  end

  // Compare/update handshake transitions: req is held until ack; a clear request has priority.
  always_comb begin : p_com_cmp_nxt
    w_fsm_cmp_nxt_state = reg_fsm_cmp_current_state;
    case (reg_fsm_cmp_current_state)
      ENUM_ST_DMA_IDLE: begin
        casez ({i_cmp_clr, w_cmp_ack_spurious, w_cmp_request})
          3'b1??: w_fsm_cmp_nxt_state = ENUM_ST_DMA_CLEAR;
          3'b01?: w_fsm_cmp_nxt_state = ENUM_ST_DMA_ERR;
          3'b001: w_fsm_cmp_nxt_state = ENUM_ST_DMA_REQ;
          default: w_fsm_cmp_nxt_state = ENUM_ST_DMA_IDLE;
        endcase
      end
      ENUM_ST_DMA_REQ: begin
        casez ({i_cmp_clr, i_dma_cmp_ack, w_cmp_ack_good})
          3'b1??:  w_fsm_cmp_nxt_state = ENUM_ST_DMA_CLEAR;
          3'b011:  w_fsm_cmp_nxt_state = ENUM_ST_DMA_WAITLOW;
          3'b010:  w_fsm_cmp_nxt_state = ENUM_ST_DMA_ERR;
          default: w_fsm_cmp_nxt_state = ENUM_ST_DMA_REQ;
        endcase
      end
      ENUM_ST_DMA_WAITLOW: begin
        if (i_cmp_clr)
          w_fsm_cmp_nxt_state = ENUM_ST_DMA_CLEAR;
        else if (~i_dma_cmp_ack)
          w_fsm_cmp_nxt_state = ENUM_ST_DMA_IDLE;
      end
      ENUM_ST_DMA_ERR: begin
        if (i_cmp_clr)
          w_fsm_cmp_nxt_state = ENUM_ST_DMA_CLEAR;
      end
      ENUM_ST_DMA_CLEAR: w_fsm_cmp_nxt_state = ENUM_ST_DMA_DONE;
      ENUM_ST_DMA_DONE: w_fsm_cmp_nxt_state = ENUM_ST_DMA_IDLE;
      default: w_fsm_cmp_nxt_state = ENUM_ST_DMA_IDLE;
    endcase
  end

  // Compare/update handshake state register.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_fsm_cmp
    if (!i_rst_n_timer)
      reg_fsm_cmp_current_state <= ENUM_ST_DMA_IDLE;
    else
      reg_fsm_cmp_current_state <= w_fsm_cmp_nxt_state;
  end

  // Registered req output and sampled ack used to detect a rising ack edge.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_req_ack
    if (!i_rst_n_timer) begin
      reg_cmp_req <= 1'b0;
      reg_cmp_ack_d <= 1'b0;
    end else begin
      reg_cmp_req <= (w_fsm_cmp_nxt_state == ENUM_ST_DMA_REQ);
      reg_cmp_ack_d <= i_dma_cmp_ack;
    end
  end

  // Compare/update burst parser: a start opens a burst, each complete record counts once, and a
  // commit or a clear closes the burst. A bad record is remembered until the next start.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_parser
    if (!i_rst_n_timer) begin
      reg_cmp_expected <= 3'd1;
      reg_cmp_received <= '0;
      reg_cmp_beat_index <= '0;
      reg_cmp_tag <= '0;
      reg_cmp_active <= 1'b0;
      reg_cmp_invalid <= 1'b0;
    end else begin
      if (w_cmp_clear)
        reg_cmp_expected <= 3'd1;
      else if (w_cmp_start)
        reg_cmp_expected <= w_cmp_cfg_records;

      if (w_cmp_clear | w_cmp_commit)
        reg_cmp_active <= 1'b0;
      else if (w_cmp_start)
        reg_cmp_active <= 1'b1;

      if (w_cmp_clear)
        reg_cmp_tag <= '0;
      else if (w_cmp_stream_handshake & (reg_cmp_beat_index == 2'd0))
        reg_cmp_tag <= i_stream_wdata;

      casez ({w_cmp_clear, w_cmp_record_end, w_cmp_start})
        3'b1??: reg_cmp_received <= '0;
        3'b01?: reg_cmp_received <= reg_cmp_received + 1'b1;
        3'b001: reg_cmp_received <= '0;
        default: reg_cmp_received <= reg_cmp_received;
      endcase

      casez ({w_cmp_clear | w_cmp_record_end, w_cmp_beat_step, w_cmp_start})
        3'b1??: reg_cmp_beat_index <= '0;
        3'b01?: reg_cmp_beat_index <= reg_cmp_beat_index + 1'b1;
        3'b001: reg_cmp_beat_index <= '0;
        default: reg_cmp_beat_index <= reg_cmp_beat_index;
      endcase

      casez ({w_cmp_clear, w_cmp_record_bad, w_cmp_start})
        3'b1??: reg_cmp_invalid <= 1'b0;
        3'b01?: reg_cmp_invalid <= 1'b1;
        3'b001: reg_cmp_invalid <= 1'b0;
        default: reg_cmp_invalid <= reg_cmp_invalid;
      endcase
    end
  end

  // The committed batch is held until the next update event applies it.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_batch
    if (!i_rst_n_timer) begin
      reg_cmp_batch_valid <= 1'b0;
      reg_cmp_batch_count <= '0;
    end else begin
      casez ({w_cmp_clear, w_cmp_commit, i_update_event & reg_cmp_batch_valid})
        3'b1??: begin
          reg_cmp_batch_valid <= 1'b0;
          reg_cmp_batch_count <= '0;
        end
        3'b01?: begin
          reg_cmp_batch_valid <= 1'b1;
          reg_cmp_batch_count <= reg_cmp_expected;
        end
        3'b001: begin
          reg_cmp_batch_valid <= 1'b0;
          reg_cmp_batch_count <= '0;
        end
        default: begin
          reg_cmp_batch_valid <= reg_cmp_batch_valid;
          reg_cmp_batch_count <= reg_cmp_batch_count;
        end
      endcase
    end
  end

  // The staged records are stable before the commit, so the PERIOD and prescaler targets are
  // decoded there and not at the update event. The last record of a target wins.
  always_comb begin : p_com_upd_decode
    w_upd_period_sel    = 1'b0;
    w_upd_period_zero   = 1'b1;
    w_upd_prescale_sel  = 1'b0;
    w_upd_prescale_zero = 1'b1;
    for (int w_upd_loop = 0; w_upd_loop < 4; w_upd_loop = w_upd_loop + 1) begin
      if (w_upd_loop < reg_cmp_expected) begin
        if (i_cmp_stage_kind[w_upd_loop[1:0]] == 2'b01) begin
          w_upd_period_sel  = 1'b1;
          w_upd_period_zero = reg_cmp_stage_zero[w_upd_loop[1:0]];
        end
        if (i_cmp_stage_kind[w_upd_loop[1:0]] == 2'b10) begin
          w_upd_prescale_sel  = 1'b1;
          w_upd_prescale_zero = reg_cmp_stage_zero[w_upd_loop[1:0]];
        end
      end
    end
  end

  // One flag per staged record marks a zero value. The flags need no clear, because they are used
  // only with a valid batch.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_zero
    if (!i_rst_n_timer) begin
      reg_cmp_stage_zero <= '1;
      reg_upd_period_sel <= 1'b0;
      reg_upd_period_zero <= 1'b1;
      reg_upd_prescale_sel <= 1'b0;
      reg_upd_prescale_zero <= 1'b1;
    end else begin
      if (w_cmp_record_end)
        reg_cmp_stage_zero[reg_cmp_received[1:0]] <= w_cmp_value_zero;
      if (w_cmp_commit) begin
        reg_upd_period_sel <= w_upd_period_sel;
        reg_upd_period_zero <= w_upd_period_zero;
        reg_upd_prescale_sel <= w_upd_prescale_sel;
        reg_upd_prescale_zero <= w_upd_prescale_zero;
      end
    end
  end

  // Protocol error: ack before the burst is complete, ack with an invalid record, or ack with
  // no request. An invalid record is only marked when it is written and reported here once.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_cmp_err
    if (!i_rst_n_timer)
      reg_cmp_error_event <= 1'b0;
    else
      reg_cmp_error_event <= ~i_cmp_clr &
        (((reg_fsm_cmp_current_state == ENUM_ST_DMA_REQ) & i_dma_cmp_ack & ~w_cmp_ack_good) |
         ((reg_fsm_cmp_current_state == ENUM_ST_DMA_IDLE) & w_cmp_ack_spurious));
  end

  // One error event for both groups
  assign o_dma_error_event = reg_cap_error_event | reg_cmp_error_event;

endmodule
