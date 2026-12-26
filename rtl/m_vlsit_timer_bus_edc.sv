/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : Bus code check of the safety builds (SM-06, REQ-SAFE-006, section 6.5). The
 *                SETUP phase of the manager is stored in flops and checked there; a good access
 *                starts inside one clock later, a wrong one ends with PSLVERR and has no
 *                effect. The module also makes the read code, ends an access that a watchdog or
 *                the control lockstep gives up, and gives the write and read events to the
 *                other safety modules.
 */
`timescale 1ns/1ps

module m_vlsit_timer_bus_edc #(
  localparam logic [31:0] LPARA_STRM_CAP = 32'h0200,
  localparam logic [31:0] LPARA_STRM_CMP = 32'h0204,
  localparam logic [31:0] LPARA_CAP_TAG = 32'h0180,
  localparam logic [31:0] LPARA_CAP_DAT_H = 32'h0188,
  localparam logic [31:0] LPARA_SLVERR_CODE = 32'h62  // part of PSLVERR in the read code
) (
  // Clock and reset
  input  wire         i_clk_timer,
  input  wire         i_rst_n_timer,

  // APB access of the bus manager with its codes
  input  wire         i_psel,
  input  wire         i_penable,
  input  wire         i_pwrite,
  input  wire  [15:0] i_paddr,
  input  wire  [31:0] i_pwdata,
  input  wire  [3:0]  i_pstrb,
  input  wire  [2:0]  i_pprot,
  input  wire  [7:0]  i_a_code,
  input  wire  [7:0]  i_w_code,
  output logic        o_pready,
  output logic        o_pslverr,
  output logic [31:0] o_prdata,
  output logic [7:0]  o_r_code,

  // Checked APB access inside the IP
  output logic        o_psel,
  output logic        o_penable,
  output logic        o_pwrite,
  output logic [15:0] o_paddr,
  output logic [31:0] o_pwdata,
  output logic [3:0]  o_pstrb,
  output logic [2:0]  o_pprot,
  input  wire         i_int_pready,
  input  wire         i_int_pslverr,
  input  wire  [31:0] i_int_prdata,

  // Register access events, in the clock in which the CSR has its own event
  output logic        o_reg_wr,
  output logic        o_reg_rd,

  // Read code sources and the results of the record check
  input  wire  [7:0]  i_reg_code,
  input  wire  [7:0]  i_rec_code,
  input  wire         i_burst_bad,
  input  wire         i_head_bad,

  // Open access, and the two reasons to give it up: watchdog and control lockstep
  output logic        o_busy,
  input  wire         i_wdt_abort,
  input  wire         i_ctrl_abort,

  // Error injection {read code, write code, address code} and the end of each
  input  wire  [2:0]  i_inj,
  output logic [2:0]  o_inj_done,

  // Alarm for a wrong code
  output logic        o_alarm
);

  // Access states
  typedef enum logic [1:0] {
    ENUM_ST_BUS_IDLE   = 2'd0,
    ENUM_ST_BUS_CHECK  = 2'd1,
    ENUM_ST_BUS_ACCESS = 2'd2,
    ENUM_ST_BUS_ERR    = 2'd3
  } bus_state_type_def;
  bus_state_type_def reg_fsm_bus_current_state;
  bus_state_type_def w_fsm_bus_nxt_state;

  // Request flops and their check
  logic reg_pwrite;
  logic [15:0] reg_paddr;
  logic [31:0] reg_pwdata;
  logic [3:0] reg_pstrb;
  logic [2:0] reg_pprot;
  logic [7:0] reg_a_code;
  logic [7:0] reg_w_code;
  logic [7:0] w_a_code;
  logic [7:0] w_w_code;
  logic w_code_good;
  logic w_st_check;
  logic w_st_access;
  logic w_st_err;
  logic w_stream;
  logic reg_stream;
  logic w_abort;

  // Events and response
  logic reg_reg_wr;
  logic reg_reg_rd;
  logic reg_cap_rd;
  logic reg_head_err;
  logic w_err;
  logic w_data_on;
  logic [7:0] w_data_code;

  // The SETUP phase stores the whole request; the check uses only the flops.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_request
    if (!i_rst_n_timer) begin
      reg_pwrite <= 1'b0;
      reg_paddr  <= '0;
      reg_pwdata <= '0;
      reg_pstrb  <= '0;
      reg_pprot  <= '0;
      reg_a_code <= '0;
      reg_w_code <= '0;
    end else if (i_psel & ~i_penable) begin
      reg_pwrite <= i_pwrite;
      reg_paddr  <= i_paddr;
      reg_pwdata <= i_pwdata;
      reg_pstrb  <= i_pstrb;
      reg_pprot  <= i_pprot;
      reg_a_code <= i_a_code;
      reg_w_code <= i_w_code;
    end
  end

  // Codes of the stored request. The write code counts only for a write. The error injection
  // inverts one bit of the received code.
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (32'd20),
    .PARA_INV    (32'd1)
  ) u_a_code (
    .i_data ({reg_pprot, reg_pwrite, reg_paddr}),
    .o_code (w_a_code)
  );
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (32'd36),
    .PARA_INV    (32'd1)
  ) u_w_code (
    .i_data ({reg_pstrb, reg_pwdata}),
    .o_code (w_w_code)
  );
  // Result of the code check; the write code counts for a write only
  assign w_code_good = (w_a_code == (reg_a_code ^ {7'd0, i_inj[0]})) &
                       (~reg_pwrite | (w_w_code == (reg_w_code ^ {7'd0, i_inj[1]})));

  // State decode
  assign w_abort     = i_wdt_abort | i_ctrl_abort;
  assign w_st_check  = (reg_fsm_bus_current_state == ENUM_ST_BUS_CHECK);
  assign w_st_access = (reg_fsm_bus_current_state == ENUM_ST_BUS_ACCESS);
  assign w_st_err    = (reg_fsm_bus_current_state == ENUM_ST_BUS_ERR);
  assign o_busy      = (reg_fsm_bus_current_state != ENUM_ST_BUS_IDLE);

  // Access sequence: check, then the access inside, or the error response. An access inside that
  // is given up can answer late; that answer is not forwarded.
  always_comb begin : p_com_fsm_bus
    w_fsm_bus_nxt_state = reg_fsm_bus_current_state;
    case (reg_fsm_bus_current_state)
      ENUM_ST_BUS_IDLE:
        if (i_psel && !i_penable)
          w_fsm_bus_nxt_state = ENUM_ST_BUS_CHECK;
        else
          w_fsm_bus_nxt_state = ENUM_ST_BUS_IDLE;
      ENUM_ST_BUS_CHECK:
        if (w_code_good && !w_abort)
          w_fsm_bus_nxt_state = ENUM_ST_BUS_ACCESS;
        else
          w_fsm_bus_nxt_state = ENUM_ST_BUS_ERR;
      ENUM_ST_BUS_ACCESS:
        casez ({i_int_pready | ~i_psel, w_abort})
          2'b1?:   w_fsm_bus_nxt_state = ENUM_ST_BUS_IDLE;
          2'b01:   w_fsm_bus_nxt_state = ENUM_ST_BUS_ERR;
          default: w_fsm_bus_nxt_state = ENUM_ST_BUS_ACCESS;
        endcase
      default:
        w_fsm_bus_nxt_state = ENUM_ST_BUS_IDLE;
    endcase
  end
  // State register of the access sequence
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_fsm_bus
    if (!i_rst_n_timer)
      reg_fsm_bus_current_state <= ENUM_ST_BUS_IDLE;
    else
      reg_fsm_bus_current_state <= w_fsm_bus_nxt_state;
  end

  // The access inside has its SETUP phase in the check clock, only with good codes.
  assign o_psel    = (w_st_check & w_code_good) | w_st_access;
  assign o_penable = w_st_access;
  assign o_pwrite  = reg_pwrite;
  assign o_paddr   = reg_paddr;
  assign o_pwdata  = reg_pwdata;
  assign o_pstrb   = reg_pstrb;
  assign o_pprot   = reg_pprot;

  // Register events of this module. They need an aligned address, and full strobes for a write,
  // as in the register block.
  assign w_stream = (reg_paddr == LPARA_STRM_CAP[15:0]) | (reg_paddr == LPARA_STRM_CMP[15:0]);
  // Register strobes for a checked access only; the stream ports have none
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_events
    if (!i_rst_n_timer) begin
      reg_reg_wr   <= 1'b0;
      reg_reg_rd   <= 1'b0;
      reg_cap_rd   <= 1'b0;
      reg_head_err <= 1'b0;
      reg_stream   <= 1'b0;
    end else begin
      reg_reg_wr   <= w_st_check & w_code_good & reg_pwrite & ~w_stream & (reg_pstrb == 4'hf) &
                      (reg_paddr[1:0] == 2'b00);
      reg_reg_rd   <= w_st_check & w_code_good & ~reg_pwrite & ~w_stream &
                      (reg_paddr[1:0] == 2'b00);
      reg_cap_rd   <= w_st_check & ~reg_pwrite & (reg_paddr >= LPARA_CAP_TAG[15:0]) &
                      (reg_paddr <= LPARA_CAP_DAT_H[15:0]);
      reg_head_err <= reg_cap_rd & i_head_bad;
      reg_stream   <= w_stream;
    end
  end
  // Strobe outputs
  assign o_reg_wr = reg_reg_wr;
  assign o_reg_rd = reg_reg_rd;

  // Response: an error answer carries no data. A record with a wrong code gives an error for each
  // of its words.
  assign w_err     = w_st_err | i_int_pslverr | w_abort | reg_head_err |
                     (reg_stream & ~reg_pwrite & i_burst_bad);
  // Read data leaves only for a good read
  assign w_data_on = w_st_access & ~reg_pwrite & ~w_err;
  assign o_pready  = w_st_err | (w_st_access & i_int_pready);
  assign o_pslverr = o_pready & w_err;
  assign o_prdata  = {32{w_data_on}} & i_int_prdata;

  // Read code over {PSLVERR, PRDATA}: the part of the data comes from its source.
  assign w_data_code = {8{w_data_on}} & (reg_stream ? i_rec_code : i_reg_code);
  assign o_r_code    = ~(w_data_code ^ ({8{w_err}} & LPARA_SLVERR_CODE[7:0]) ^ {7'd0, i_inj[2]});

  // Alarm and the end of an injected error
  assign o_alarm       = w_st_check & ~w_code_good;
  assign o_inj_done[0] = i_inj[0] & w_st_check;
  assign o_inj_done[1] = i_inj[1] & w_st_check & reg_pwrite;
  assign o_inj_done[2] = i_inj[2] & o_pready;

endmodule
