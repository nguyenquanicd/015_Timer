/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-11-03
 * Description  : Shared up/down counter with PERIOD reload, a fixed 16-bit prescaler and atomic
 *                shadow updates at the terminal-count boundary. Implements REQ-CNT-001..005.
 */
`timescale 1ns/1ps

module m_vlsit_timer_counter #(
  // Parameter Description: width of counter and all counter-derived timing values.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32,
  localparam logic [31:0] LPARA_PRESCALE_W = 32'd16
) (
  // Timer clock and reset
  input  wire                           i_clk_timer,
  input  wire                           i_rst_n_timer,

  // Counter configuration
  input  wire                           i_enable,
  input  wire                           i_dir_down,
  input  wire                           i_load_cmd,
  input  wire                           i_halt,
  input  wire  [PARA_COUNTER_WIDTH-1:0] i_period_shadow,
  input  wire  [15:0]                   i_prescale_shadow,
  input  wire                           i_period_shadow_zero,
  input  wire                           i_prescale_shadow_zero,
  input  wire                           i_period_commit,
  input  wire                           i_prescale_commit,

  // Counter state and events
  output logic [PARA_COUNTER_WIDTH-1:0] o_count,
  output logic                          o_run,
  output logic                          o_load_event,
  output logic                          o_tick,
  output logic                          o_update_event
);

  // Internal signal declarations
  logic [PARA_COUNTER_WIDTH-1:0] reg_period_active;
  logic [15:0] reg_prescale_active;
  logic [15:0] reg_prescale_count;
  logic [PARA_COUNTER_WIDTH-1:0] reg_count;
  logic reg_enable_dly;
  logic w_start_load;
  logic w_terminal;
  logic reg_at_zero;
  logic reg_at_period;
  logic reg_prescale_done;
  logic w_count_is_one;
  logic w_count_over_period;
  logic w_count_meets_period;
  logic w_prescale_meets;
  logic w_load_is_zero;
  logic w_prescale_load_is_zero;
  logic w_nxt_at_zero;
  logic w_nxt_at_period;
  logic w_nxt_prescale_done;
  logic [PARA_COUNTER_WIDTH-1:0] w_period_load;
  logic [PARA_COUNTER_WIDTH-1:0] w_next_count;

  // The first enabled clock loads the start count and is not a counting clock. Pending timing
  // values can load in every stopped clock, in the first enabled clock, and at a load command.
  assign o_run        = i_enable & reg_enable_dly;
  assign o_load_event = ~o_run | i_load_cmd;
  assign w_start_load = i_enable & o_load_event;
  assign w_period_load = i_period_commit ? i_period_shadow : reg_period_active;

  // The prescaler divides by PSC+1; PSC zero therefore produces one tick per timer clock.
  assign o_tick = o_run & ~i_halt & ~i_load_cmd & reg_prescale_done;
  assign w_terminal = i_dir_down ? reg_at_zero : reg_at_period;
  assign o_update_event = o_tick & w_terminal;
  assign o_count = reg_count;

  // Next-count selection (combinational) keeps the sequential process nesting shallow.
  always_comb begin : p_com_next_count
    w_next_count = reg_count;              // default: hold count
    casez ({w_start_load, o_tick, w_terminal, i_dir_down})
      4'b1??1, 4'b0111: w_next_count = w_period_load;
      4'b1??0, 4'b0110: w_next_count = '0;
      4'b0101:          w_next_count = reg_count - 1'b1;
      4'b0100:          w_next_count = reg_count + 1'b1;
      default:          w_next_count = reg_count;
    endcase
  end

  // The end-of-period and prescaler results are prepared one clock ahead, in parallel with the
  // counts that they describe. The active values change only at a reload or a load, so while the
  // timer runs the flags equal: count == 0, count >= PERIOD, and prescale count >= PSC. In a
  // stopped clock they are not used, and the first enabled clock loads all of them.
  assign w_count_is_one          = (reg_count == {{(PARA_COUNTER_WIDTH-1){1'b0}}, 1'b1});
  assign w_count_over_period     = (reg_count > reg_period_active);
  assign w_load_is_zero          = i_period_commit ? i_period_shadow_zero : (reg_period_active == '0);
  assign w_prescale_load_is_zero = i_prescale_commit ? i_prescale_shadow_zero :
                                   (reg_prescale_active == '0);

  m_vlsit_timer_inc_match #(.PARA_VALUE_WIDTH (PARA_COUNTER_WIDTH)) u_period_match (
    .i_value  (reg_count),
    .i_target (reg_period_active),
    .o_match  (w_count_meets_period)
  );

  m_vlsit_timer_inc_match #(.PARA_VALUE_WIDTH (LPARA_PRESCALE_W)) u_prescale_match (
    .i_value  (reg_prescale_count),
    .i_target (reg_prescale_active),
    .o_match  (w_prescale_meets)
  );

  // Flags of the next count, selected with the same priority as the count itself.
  always_comb begin : p_com_nxt_flags
    w_nxt_at_zero   = reg_at_zero;        // default: the count holds
    w_nxt_at_period = reg_at_period;
    casez ({w_start_load, o_tick, w_terminal, i_dir_down})
      4'b1??1, 4'b0111: begin
        w_nxt_at_zero   = w_load_is_zero;
        w_nxt_at_period = 1'b1;
      end
      4'b1??0, 4'b0110: begin
        w_nxt_at_zero   = 1'b1;
        w_nxt_at_period = w_load_is_zero;
      end
      4'b0101: begin
        w_nxt_at_zero   = w_count_is_one;
        w_nxt_at_period = w_count_over_period;
      end
      4'b0100: begin
        w_nxt_at_zero   = 1'b0;
        w_nxt_at_period = w_count_meets_period;
      end
      default: begin
        w_nxt_at_zero   = reg_at_zero;
        w_nxt_at_period = reg_at_period;
      end
    endcase
  end

  // Flag of the next prescale count: a restart at 0, one step up, or no change.
  always_comb begin : p_com_nxt_prescale_done
    w_nxt_prescale_done = reg_prescale_done;
    if (w_start_load | o_tick)
      w_nxt_prescale_done = w_prescale_load_is_zero;
    else if (o_run & ~i_halt)
      w_nxt_prescale_done = w_prescale_meets;
  end

  // Flag registers
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_flags
    if (!i_rst_n_timer) begin
      reg_at_zero       <= 1'b0;
      reg_at_period     <= 1'b0;
      reg_prescale_done <= 1'b0;
    end else begin
      reg_at_zero       <= w_nxt_at_zero;
      reg_at_period     <= w_nxt_at_period;
      reg_prescale_done <= w_nxt_prescale_done;
    end
  end

  // Counter, prescaler, and active timing values. The count keeps its value while stopped.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_counter
    if (!i_rst_n_timer) begin
      reg_enable_dly      <= 1'b0;
      reg_count           <= '0;
      reg_period_active   <= '0;
      reg_prescale_active <= '0;
      reg_prescale_count  <= '0;
    end else begin
      reg_enable_dly <= i_enable;
      reg_count      <= w_next_count;
      if (w_start_load | o_tick)
        reg_prescale_count <= '0;
      else if (o_run & ~i_halt)
        reg_prescale_count <= reg_prescale_count + 1'b1;
      if (i_period_commit)
        reg_period_active <= i_period_shadow;
      if (i_prescale_commit)
        reg_prescale_active <= i_prescale_shadow;
    end
  end

endmodule
