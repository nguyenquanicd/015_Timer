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
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32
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
  logic [PARA_COUNTER_WIDTH-1:0] w_period_load;
  logic [PARA_COUNTER_WIDTH-1:0] w_next_count;

  // The first enabled clock loads the start count and is not a counting clock. Pending timing
  // values can load in every stopped clock, in the first enabled clock, and at a load command.
  assign o_run        = i_enable & reg_enable_dly;
  assign o_load_event = ~o_run | i_load_cmd;
  assign w_start_load = i_enable & o_load_event;
  assign w_period_load = i_period_commit ? i_period_shadow : reg_period_active;

  // The prescaler divides by PSC+1; PSC zero therefore produces one tick per timer clock.
  assign o_tick = o_run & ~i_halt & ~i_load_cmd & (reg_prescale_count >= reg_prescale_active);
  assign w_terminal = i_dir_down ? (reg_count == '0) : (reg_count >= reg_period_active);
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
