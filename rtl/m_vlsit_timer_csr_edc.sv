/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-29
 * Description  : Codes of the configuration registers (SM-02, REQ-SAFE-003). The code of a
 *                written word is made from the checked request flops and stored with a write
 *                selection of its own. One register is checked in each clock, all of them in 69
 *                clocks (REC-15), against its fixed address, so a word in a wrong register is
 *                found (REC-12). A register that the build does not have reads 0 and has a
 *                constant code (REC-09). A hardware
 *                clear takes only the part of its bit out of the code. The write event that the
 *                register block gives to the core is compared with an event made here (REC-13).
 */
`timescale 1ns/1ps

module m_vlsit_timer_csr_edc #(
  // Parameter Description: number of channels; the registers of the other channels do not exist.
  // Parameter values: 1 through 8; default is 4.
  // Parameter unit: channel
  parameter logic [31:0] PARA_CHANNEL_COUNT = 32'd4,
  // Parameter Description: counter width; with 32 the high words of the timing values are 0.
  // Parameter values: 32 or 64; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_COUNTER_WIDTH = 32'd32,
  localparam logic [31:0] LPARA_CFG_CNT = 32'd69,
  localparam logic [31:0] LPARA_IDX_EVT = 32'h6a,  // injection index of the write event check
  localparam logic [31:0] LPARA_CODE_BIT3 = 32'h38,  // part of data bit 3 in the code
  localparam logic [31:0] LPARA_CODE_BIT4 = 32'h70,  // part of data bit 4 in the code
  localparam logic [31:0] LPARA_CODE_BIT5 = 32'he0   // part of data bit 5 in the code
) (
  // Clock and reset
  input  wire                            i_clk_timer,
  input  wire                            i_rst_n_timer,

  // Checked write access; i_reg_wr comes one clock after the request flops are loaded and checked
  input  wire                            i_reg_wr,
  input  wire  [15:2]                    i_addr,
  input  wire  [31:0]                    i_wdata,

  // Write event and address of the register block, as the timing cores get them
  input  wire                            i_evt_en,
  input  wire  [15:0]                    i_evt_addr,

  // Register words and the hardware clears of tmr_ctrl.load, tmr_dma_cfg.cap_clr and .cmp_clr
  input  wire  [LPARA_CFG_CNT-1:0][31:0] i_cfg,
  input  wire                            i_load_clr,
  input  wire                            i_cap_clr,
  input  wire                            i_cmp_clr,

  // Error injection at the next check of the register with word address i_inj_idx, or at the check
  // of the write event when i_inj_idx is the word address of tmr_err_inj. The request stays active
  // until o_inj_done.
  input  wire                            i_inj,
  input  wire  [6:0]                     i_inj_idx,
  output logic                           o_inj_done,

  // Stored codes and the alarm
  output logic [LPARA_CFG_CNT-1:0][7:0]  o_code,
  output logic                           o_alarm
);

  // Code of the written word
  logic [31:0] w_mask;
  logic [7:0] w_wr_code;
  logic [31:0] reg_mask;
  logic w_in_map;
  logic [LPARA_CFG_CNT-1:0] w_wr_sel;

  logic [LPARA_CFG_CNT-1:0][6:0] w_cfg_ofs;
  logic [LPARA_CFG_CNT-1:0][31:0] w_cfg_mask;

  // Code store with the parts that a hardware clear takes out
  logic [LPARA_CFG_CNT-1:0][7:0] w_code;
  logic [LPARA_CFG_CNT-1:0][7:0] w_clr_part;
  logic [7:0] w_load_part;
  logic [7:0] w_cap_part;
  logic [7:0] w_cmp_part;
  logic w_cap_bit;
  logic w_cmp_bit;
  logic w_load_bit;

  // Second write event and the result of its check
  logic [127:0] w_evt_words;
  logic reg_evt_word;
  logic w_evt_en;
  logic [15:0] w_evt_addr;
  logic w_evt_inj;
  logic [16:0] reg_evt_csr;
  logic [16:0] reg_evt_own;
  logic reg_evt_bad;

  // Check of one register in each clock: selection, then its word, address and code
  logic [6:0] reg_scan_idx;
  logic [LPARA_CFG_CNT-1:0] w_scan_sel;
  logic [6:0] w_scan_ofs;
  logic [31:0] w_scan_word;
  logic [7:0] w_scan_code;
  logic w_scan_inj;
  logic [6:0] reg_chk_ofs;
  logic [31:0] reg_chk_word;
  logic [7:0] reg_chk_code;
  logic [7:0] w_chk_code;
  logic reg_bad;
  logic reg_alarm;

  // Constants: word address and implemented bits of each register
  assign w_cfg_ofs = {
    7'h68, 7'h67, 7'h66, 7'h5c, 7'h5b, 7'h5a, 7'h59, 7'h58, 7'h57, 7'h56, 7'h55, 7'h54, 7'h53,
    7'h52, 7'h51, 7'h50, 7'h4f, 7'h4e, 7'h4d, 7'h3b, 7'h3a, 7'h39, 7'h38, 7'h37, 7'h36, 7'h35,
    7'h34, 7'h33, 7'h32, 7'h31, 7'h30, 7'h2f, 7'h2e, 7'h2d, 7'h2c, 7'h2b, 7'h29, 7'h28, 7'h25,
    7'h24, 7'h1d, 7'h1c, 7'h1b, 7'h1a, 7'h19, 7'h18, 7'h17, 7'h16, 7'h15, 7'h14, 7'h13, 7'h12,
    7'h11, 7'h10, 7'h0f, 7'h0e, 7'h0d, 7'h0c, 7'h0b, 7'h0a, 7'h09, 7'h08, 7'h07, 7'h06, 7'h04,
    7'h03, 7'h02, 7'h01, 7'h00
  };
  // Implemented bits of each register
  assign w_cfg_mask = {
    32'h00ffffff, 32'h00ffffff, 32'h000000ff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'h000fffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'h000000ff, 32'h000000ff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff, 32'hffffffff,
    32'hffffffff, 32'hffffffff, 32'h01ffffff, 32'h01ffffff, 32'h01ffffff, 32'h01ffffff,
    32'h01ffffff, 32'h01ffffff, 32'h01ffffff, 32'h01ffffff, 32'h000000ff, 32'h0000ffff,
    32'hffffffff, 32'hffffffff, 32'h0000001f
  };

  // 1 for a register without storage: a channel that does not exist, or the high word of a timing
  // value with a 32-bit counter. i_reg is the register number, 0 to 68.
  function automatic logic func_no_reg(input logic [31:0] i_reg, input logic [31:0] i_channels,
                                       input logic [31:0] i_width);
    logic [31:0] w_ch;
    logic w_high;
    begin
      casez (1'b1)
        ((i_reg >= 32'd5) & (i_reg < 32'd13)): begin   // channel configuration
          w_ch   = i_reg - 32'd5;
          w_high = 1'b0;
        end
        ((i_reg >= 32'd13) & (i_reg < 32'd29)): begin  // compare, low and high word
          w_ch   = (i_reg - 32'd13) >> 1;
          w_high = ~i_reg[0];
        end
        ((i_reg >= 32'd33) & (i_reg < 32'd49)): begin  // time-out, low and high word
          w_ch   = (i_reg - 32'd33) >> 1;
          w_high = ~i_reg[0];
        end
        ((i_reg >= 32'd50) & (i_reg < 32'd66)): begin  // one-pulse width, low and high word
          w_ch   = (i_reg - 32'd50) >> 1;
          w_high = i_reg[0];
        end
        default: begin                                  // shared registers; 2 is tmr_period_hi
          w_ch   = 32'd0;
          w_high = (i_reg == 32'd2);
        end
      endcase
      func_no_reg = (w_ch >= i_channels) | (w_high & (i_width == 32'd32));
    end
  endfunction

  // Code of each register after reset: the code of its word address and its reset value.
  function automatic logic [7:0] func_code_rst(input logic [6:0] i_idx);
    case (i_idx)
      7'd0: func_code_rst = 8'hff;
      7'd1: func_code_rst = 8'h9d;
      7'd2: func_code_rst = 8'h3b;
      7'd3: func_code_rst = 8'h59;
      7'd4: func_code_rst = 8'h70;
      7'd5: func_code_rst = 8'hb4;
      7'd6: func_code_rst = 8'hd6;
      7'd7: func_code_rst = 8'he6;
      7'd8: func_code_rst = 8'h84;
      7'd9: func_code_rst = 8'h22;
      7'd10: func_code_rst = 8'h40;
      7'd11: func_code_rst = 8'h69;
      7'd12: func_code_rst = 8'h0b;
      7'd13: func_code_rst = 8'had;
      7'd14: func_code_rst = 8'hcf;
      7'd15: func_code_rst = 8'hcd;
      7'd16: func_code_rst = 8'haf;
      7'd17: func_code_rst = 8'h09;
      7'd18: func_code_rst = 8'h6b;
      7'd19: func_code_rst = 8'h42;
      7'd20: func_code_rst = 8'h20;
      7'd21: func_code_rst = 8'h86;
      7'd22: func_code_rst = 8'he4;
      7'd23: func_code_rst = 8'hd4;
      7'd24: func_code_rst = 8'hb6;
      7'd25: func_code_rst = 8'h10;
      7'd26: func_code_rst = 8'h72;
      7'd27: func_code_rst = 8'h5b;
      7'd28: func_code_rst = 8'h39;
      7'd29: func_code_rst = 8'h14;
      7'd30: func_code_rst = 8'h76;
      7'd31: func_code_rst = 8'h82;
      7'd32: func_code_rst = 8'he0;
      7'd33: func_code_rst = 8'h24;
      7'd34: func_code_rst = 8'h0d;
      7'd35: func_code_rst = 8'h6f;
      7'd36: func_code_rst = 8'hc9;
      7'd37: func_code_rst = 8'hab;
      7'd38: func_code_rst = 8'ha9;
      7'd39: func_code_rst = 8'hcb;
      7'd40: func_code_rst = 8'h6d;
      7'd41: func_code_rst = 8'h0f;
      7'd42: func_code_rst = 8'h26;
      7'd43: func_code_rst = 8'h44;
      7'd44: func_code_rst = 8'he2;
      7'd45: func_code_rst = 8'h80;
      7'd46: func_code_rst = 8'hb0;
      7'd47: func_code_rst = 8'hd2;
      7'd48: func_code_rst = 8'h74;
      7'd49: func_code_rst = 8'h16;
      7'd50: func_code_rst = 8'hc3;
      7'd51: func_code_rst = 8'h65;
      7'd52: func_code_rst = 8'h07;
      7'd53: func_code_rst = 8'h05;
      7'd54: func_code_rst = 8'h67;
      7'd55: func_code_rst = 8'hc1;
      7'd56: func_code_rst = 8'ha3;
      7'd57: func_code_rst = 8'h8a;
      7'd58: func_code_rst = 8'he8;
      7'd59: func_code_rst = 8'h4e;
      7'd60: func_code_rst = 8'h2c;
      7'd61: func_code_rst = 8'h1c;
      7'd62: func_code_rst = 8'h7e;
      7'd63: func_code_rst = 8'hd8;
      7'd64: func_code_rst = 8'hba;
      7'd65: func_code_rst = 8'h93;
      7'd66: func_code_rst = 8'h18;
      7'd67: func_code_rst = 8'h75;
      7'd68: func_code_rst = 8'h45;
      default: func_code_rst = 8'hff;
    endcase
  endfunction

  // The bits that the addressed register does not implement read as 0, so the code uses 0.
  assign w_in_map = (i_addr[15:9] == '0);
  // Mask of the addressed register
  always_comb begin : p_com_mask
    w_mask = '0;
    for (int idx = 0; idx < LPARA_CFG_CNT; idx++)
      w_mask = w_mask | ({32{i_addr[8:2] == w_cfg_ofs[idx]}} & w_cfg_mask[idx]);
  end
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (32'd39),
    .PARA_INV    (32'd1)
  ) u_wr_code (
    .i_data ({i_addr[8:2], i_wdata & reg_mask}),
    .o_code (w_wr_code)
  );

  // The mask is ready one clock before the write, so the code of the write has a short path.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_mask
    if (!i_rst_n_timer)
      reg_mask <= '0;
    else
      reg_mask <= w_mask;
  end

  // One bit for each word address with a writable field: a write there gives an event.
  assign w_evt_words = 128'h000007e81ffff0000ffffbb83fffffdf;
  // The event from the checked request. The register block gives address 0 without an event.
  assign w_evt_en    = i_reg_wr & reg_evt_word;
  assign w_evt_addr  = {16{w_evt_en}} & {i_addr, 2'b00};
  assign w_evt_inj   = i_inj & (i_inj_idx == LPARA_IDX_EVT[6:0]);
  // Both events are stored and then compared in every clock, so a lost, a wrong and an extra event
  // are found. The flops in front of the compare cut the path from the register block.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_event
    if (!i_rst_n_timer) begin
      reg_evt_word <= 1'b0;
      reg_evt_csr  <= '0;
      reg_evt_own  <= '0;
      reg_evt_bad  <= 1'b0;
    end else begin
      reg_evt_word <= w_in_map & w_evt_words[i_addr[8:2]];
      reg_evt_csr  <= {i_evt_en, i_evt_addr};
      reg_evt_own  <= {w_evt_en ^ w_evt_inj, w_evt_addr};
      reg_evt_bad  <= (reg_evt_csr != reg_evt_own);
    end
  end

  // A command bit that hardware clears in this clock: its value is the one that would be stored.
  assign w_load_bit  = w_wr_sel[0] ? i_wdata[3] : i_cfg[0][3];
  assign w_cap_bit   = w_wr_sel[4] ? i_wdata[4] : i_cfg[4][4];
  assign w_cmp_bit   = w_wr_sel[4] ? i_wdata[5] : i_cfg[4][5];
  assign w_load_part = {8{i_load_clr & w_load_bit}} & LPARA_CODE_BIT3[7:0];
  assign w_cap_part  = {8{i_cap_clr & w_cap_bit}} & LPARA_CODE_BIT4[7:0];
  assign w_cmp_part  = {8{i_cmp_clr & w_cmp_bit}} & LPARA_CODE_BIT5[7:0];

  // One code for each register
  generate
    for (genvar gen_reg = 0; gen_reg < LPARA_CFG_CNT; gen_reg++) begin : gen_reg_code
      // Write selection of the code store
      assign w_wr_sel[gen_reg] = i_reg_wr & w_in_map & (i_addr[8:2] == w_cfg_ofs[gen_reg]);
      if (gen_reg == 0) begin : gen_ctrl
        // Hardware clears tmr_ctrl.load
        assign w_clr_part[gen_reg] = w_load_part;
      end else if (gen_reg == 4) begin : gen_dma_cfg
        // Hardware clears cap_clr and cmp_clr
        assign w_clr_part[gen_reg] = w_cap_part ^ w_cmp_part;
      end else begin : gen_no_clear
        // Hardware clears no bit of this register
        assign w_clr_part[gen_reg] = '0;
      end

      if (func_no_reg(gen_reg, PARA_CHANNEL_COUNT, PARA_COUNTER_WIDTH)) begin : gen_no_reg
        logic w_unused_reg;
        // The register reads 0, so its code is the constant of its address.
        assign w_unused_reg    = w_wr_sel[gen_reg] | (|w_clr_part[gen_reg]);
        assign w_code[gen_reg] = func_code_rst(7'(gen_reg));
      end else begin : gen_store
        logic [7:0] reg_code;
        // Code store
        always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_reg_code
          if (!i_rst_n_timer)
            reg_code <= func_code_rst(7'(gen_reg));
          else
            reg_code <= (w_wr_sel[gen_reg] ? w_wr_code : reg_code) ^
                        w_clr_part[gen_reg];
        end
        // Stored code
        assign w_code[gen_reg] = reg_code;
      end
    end
  endgenerate
  // Stored codes, also the source of the read code
  assign o_code = w_code;

  // Selection of the register that is checked in this clock. A wrong selection gives a word that
  // does not fit to its address and code.
  always_comb begin : p_com_scan
    w_scan_sel  = '0;
    w_scan_ofs  = '0;
    w_scan_word = '0;
    w_scan_code = '0;
    for (int idx = 0; idx < LPARA_CFG_CNT; idx++) begin
      w_scan_sel[idx] = (reg_scan_idx == 7'(idx));
      w_scan_ofs      = w_scan_ofs | ({7{w_scan_sel[idx]}} & w_cfg_ofs[idx]);
      w_scan_word     = w_scan_word | ({32{w_scan_sel[idx]}} & i_cfg[idx]);
      w_scan_code     = w_scan_code | ({8{w_scan_sel[idx]}} & w_code[idx]);
    end
  end
  // An injected error acts once, in the clock in which the word of its register is compared.
  assign w_scan_inj = i_inj & (i_inj_idx == reg_chk_ofs);
  // End of the request
  assign o_inj_done = w_scan_inj | w_evt_inj;

  // The word and the code are taken in the same clock, so a write between two checks does no harm.
  // The reset value is the one of register 0.
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_scan
    if (!i_rst_n_timer) begin
      reg_scan_idx <= '0;
      reg_chk_ofs  <= '0;
      reg_chk_word <= '0;
      reg_chk_code <= func_code_rst(7'd0);
      reg_bad      <= 1'b0;
    end else begin
      reg_scan_idx <= (reg_scan_idx == 7'(LPARA_CFG_CNT - 32'd1)) ? '0 : (reg_scan_idx + 1'b1);
      reg_chk_ofs  <= w_scan_ofs;
      reg_chk_word <= w_scan_word;
      reg_chk_code <= w_scan_code;
      reg_bad      <= (w_chk_code != (reg_chk_code ^ {7'd0, w_scan_inj}));
    end
  end
  m_vlsit_timer_crc8 #(
    .PARA_DATA_W (32'd39),
    .PARA_INV    (32'd1)
  ) u_chk_code (
    .i_data ({reg_chk_ofs, reg_chk_word}),
    .o_code (w_chk_code)
  );

  // One alarm for all registers and the write event
  always_ff @(posedge i_clk_timer, negedge i_rst_n_timer) begin : p_ff_alarm
    if (!i_rst_n_timer)
      reg_alarm <= 1'b0;
    else
      reg_alarm <= reg_bad | reg_evt_bad;
  end
  // Alarm output
  assign o_alarm = reg_alarm;

endmodule
