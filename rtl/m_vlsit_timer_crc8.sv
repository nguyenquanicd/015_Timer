/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-26
 * Description  : CRC-8 of the safety builds: polynomial 0x07, start value 0, most significant
 *                bit first. The code is a parity tree for each bit, so there is no clock of
 *                delay. With PARA_INV 1 all code bits are inverted, which is the stored and
 *                transmitted form; the form without inversion can be combined by exclusive or
 *                (DEC-047, DEC-048).
 */
`timescale 1ns/1ps

module m_vlsit_timer_crc8 #(
  // Parameter Description: number of data bits covered by the code.
  // Parameter values: 1 to 119; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_DATA_W = 32'd32,
  // Parameter Description: inversion of the finished code.
  // Parameter values: 0 (not inverted) or 1 (inverted); default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_INV = 32'd1,
  localparam logic [31:0] LPARA_POLY = 32'h0000_0007
) (
  // Data and its code
  input  wire  [PARA_DATA_W-1:0] i_data,
  output logic [7:0]             o_code
);

  logic [7:0][PARA_DATA_W-1:0] w_sel;
  logic [PARA_DATA_W-1:0] w_fb;

  // Data bits that belong to each code bit. The loop shifts the data, one symbol per bit, through
  // the polynomial; no input takes part, so the result is a constant.
  always_comb begin : p_com_sel
    w_sel = '0;
    w_fb  = '0;
    for (int idx = PARA_DATA_W - 32'd1; idx >= 0; idx--) begin
      w_fb      = w_sel[7];
      w_fb[idx] = ~w_fb[idx];
      for (int code = 7; code > 0; code--)
        w_sel[code] = w_sel[code-1] ^ ({PARA_DATA_W{LPARA_POLY[code]}} & w_fb);
      w_sel[0] = {PARA_DATA_W{LPARA_POLY[0]}} & w_fb;
    end
  end

  // One parity tree for each code bit, so the depth grows with the logarithm of the data width.
  generate
    for (genvar gen_code = 0; gen_code < 8; gen_code++) begin : gen_tree
      // Parity of the selected data bits
      assign o_code[gen_code] = (^(i_data & w_sel[gen_code])) ^ (PARA_INV == 32'd1);
    end
  endgenerate

endmodule
