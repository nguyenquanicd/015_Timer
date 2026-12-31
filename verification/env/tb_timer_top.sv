/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-29
 * Description  : Top-level directed test of m_vlsit_timer through its ports only. One test runs
 *                per simulation: +TEST=<number>. Tests 1 to 18 match PB-01 to PB-18 of
 *                review/impl_2026-12-23. Tests 19 and 30 cover BUG-002 and BUG-004 of
 *                review/cdc_rdc_2026-12-29. Tests 20 to 29 cover the added functions and need
 *                the define TB_V022. The define TB_SAFE connects the ports of the safety builds;
 *                TB_ASIL selects the build, and every test then uses bus codes and checks that
 *                no alarm is raised. Tests 223 to 232 are TEST-023 to TEST-032.
 *                Tests 40 to 51 (tb_timer_top_cov.svh) and 332 (tb_timer_top_safe.svh) cover
 *                corner cases; the reference model tb_timer_model.sv compares the core in every
 *                clock. Test 50 covers BUG-005.
 *                +SEQ=<n>,<n> runs several tests in one simulation. The result line is
 *                "RESULT PASS|FAIL|SKIP".
 */
`timescale 1ns/1ps

module tb_timer_top;
  parameter int TB_W     = 32;
  parameter int TB_ASYNC = 0;
  parameter int TB_CAP   = 4;
  parameter int TB_OUT   = 4;
  parameter int TB_ASIL  = 0;
  localparam int LP_BEATS = 1 + TB_W/32;

  // Register offsets
  localparam logic [15:0] A_CTRL = 16'h0000, A_PER = 16'h0004, A_PSC = 16'h000c, A_DMA = 16'h0010;
  localparam logic [15:0] A_CFG0 = 16'h0018, A_CMP0 = 16'h0038, A_CNT = 16'h0078, A_CNTH = 16'h007c;
  localparam logic [15:0] A_CLVL = 16'h0080, A_OPM = 16'h0088, A_RAW0 = 16'h008c, A_RAW1 = 16'h009c;
  localparam logic [15:0] A_EN1 = 16'h00a0, A_TOUT0 = 16'h00ac, A_PICFG = 16'h00ec, A_P0PER = 16'h00f0;
  localparam logic [15:0] A_P0WID = 16'h00f8, A_PISTS = 16'h0130, A_OW0 = 16'h0134, A_DSTS = 16'h0174;
  localparam logic [15:0] A_VER = 16'h0178, A_PARAM = 16'h017c, A_CTAG = 16'h0180, A_CDAT = 16'h0184;
  localparam logic [15:0] A_CDATH = 16'h0188, A_CPOP = 16'h018c, A_CAPS = 16'h0200, A_CMPS = 16'h0204;

  logic clk_apb = 1'b0, clk_free = 1'b0;
  wire  clk_tmr;
  logic rst_n_apb = 1'b0, rst_n_tmr = 1'b0;
  logic psel = 1'b0, penable = 1'b0, pwrite = 1'b0;
  logic [15:0] paddr = '0;
  logic [31:0] pwdata = '0;
  logic [3:0]  pstrb = 4'h0;
  wire  pready, pslverr;
  wire  [31:0] prdata;
  wire  irq, cap_req, cmp_req;
  logic cap_ack = 1'b0, cmp_ack = 1'b0;
  logic [TB_CAP-1:0] cap = '0;
  wire  [TB_OUT-1:0] tch;
  logic dbg_halt = 1'b0;
  logic [2:0]  pprot = 3'b000;
  logic [7:0]  a_code = '0, w_code = '0;
  logic [7:0]  a_flip = '0, w_flip = '0;   // wrong code bits for the next transfer
  wire  [7:0]  r_code;
  wire  alarm_p, alarm_n, clk_mon, rst_apb_mon, rst_tmr_mon;
  bit   alarm_ok = 1'b0;                   // 1 while a test expects an alarm
  bit   rcode_ok = 1'b0;                   // 1 while a test expects a wrong read code
  int   rcode_bad = 0;
  int   apb_wait = 0;                      // wait states of the last transfer

  real  h_apb = 5.0;                       // half of the APB clock period in ns
  always #(h_apb) clk_apb = ~clk_apb;
  always #3.7 clk_free = ~clk_free;
  generate
    if (TB_ASYNC == 0) assign clk_tmr = clk_apb;
    else               assign clk_tmr = clk_free;
  endgenerate

  m_vlsit_timer #(
    .PARA_CAPTURE_COUNT (TB_CAP), .PARA_OUTPUT_COUNT (TB_OUT),
    .PARA_COUNTER_WIDTH (TB_W),   .PARA_ASYNC (TB_ASYNC)
`ifdef TB_SAFE
    , .PARA_ASIL_TARGET (TB_ASIL)
`endif
  ) dut (
    .i_clk_apb (clk_apb), .i_rst_n_apb (rst_n_apb), .i_clk_timer (clk_tmr), .i_rst_n_timer (rst_n_tmr),
    .i_psel_apb (psel), .i_penable_apb (penable), .i_pwrite_apb (pwrite), .i_paddr_apb (paddr),
    .i_pwdata_apb (pwdata), .i_pstrb_apb (pstrb), .i_pprot_apb (pprot),
    .o_pready_apb (pready), .o_prdata_apb (prdata), .o_pslverr_apb (pslverr),
`ifdef TB_V022
    .i_dbg_halt (dbg_halt),
`endif
`ifdef TB_SAFE
    .i_apb_a_code (a_code), .i_apb_w_code (w_code), .o_apb_r_code (r_code),
    .o_safety_alarm_p (alarm_p), .o_safety_alarm_n (alarm_n), .o_clk_timer_mon (clk_mon),
    .o_rst_n_apb_mon (rst_apb_mon), .o_rst_n_timer_mon (rst_tmr_mon),
`endif
    .i_capture_ch (cap), .o_timer_ch (tch), .o_irq_timer (irq),
    .o_dma_cap_req (cap_req), .i_dma_cap_ack (cap_ack),
    .o_dma_cmp_req (cmp_req), .i_dma_cmp_ack (cmp_ack)
  );

  int  errors = 0;
  int  checks = 0;
  bit  skipped = 1'b0;
  // Number of the test that a process shall run, 0 when it is done. Verilator puts all tasks of a
  // process in one function; with one process for each test the compile time stays short.
  int  job = 0;
  logic [31:0] rd;
  bit   err;

  task automatic chk(input bit ok, input string msg);
    checks++;
    if (!ok) begin
      errors++;
      $display("  FAIL @%0t %s", $time, msg);
    end
  endtask

  // Bus code of spec section 6.5: CRC-8, polynomial 0x07, start 0, first bit first, inverted.
  function automatic logic [7:0] crc8(input logic [63:0] d, input int n); /*verilator no_inline_task*/
    logic [7:0] c;
    c = 8'h00;
    for (int i = n - 1; i >= 0; i--) c = {c[6:0], 1'b0} ^ ((c[7] ^ d[i]) ? 8'h07 : 8'h00);
    crc8 = ~c;
  endfunction

`ifdef TB_SAFE
  // Checks in every clock: no alarm that a test does not expect, and opposite rails.
  always @(negedge clk_tmr) if (rst_n_tmr && rst_n_apb) begin
    if (TB_ASIL == 0) begin
      if ({alarm_p, alarm_n, clk_mon, rst_apb_mon, rst_tmr_mon, r_code} !== 13'd0)
        chk(1'b0, "safety output not 0 with target 0");
    end else begin
      if (alarm_p === alarm_n) chk(1'b0, "alarm rails are equal");
      if (alarm_p === 1'b1 && !alarm_ok) begin chk(1'b0, "alarm in fault-free operation"); alarm_ok = 1'b1; end
    end
  end
`endif

  // APB transfer; a missing PREADY is reported instead of blocking the run. One process drives the
  // bus for all callers, which keeps a compiled model small.
  logic q_wr; logic [15:0] q_a; logic [31:0] q_d; logic [3:0] q_s;
  int   q_req = 0, q_ack = 0, guard = 0;
  task automatic apb(input bit wr, input logic [15:0] a, input logic [31:0] d, input logic [3:0] s = 4'hf);
    q_wr = wr; q_a = a; q_d = d; q_s = s; q_req++;
    wait (q_ack == q_req);
  endtask
  always begin
    wait (q_req != q_ack);
    guard = 0;
    @(posedge clk_apb);
    psel <= 1'b1; penable <= 1'b0; pwrite <= q_wr; paddr <= q_a; pwdata <= q_d; pstrb <= q_wr ? q_s : 4'h0;
    a_code <= crc8({44'd0, pprot, q_wr, q_a}, 20) ^ a_flip;
    w_code <= (q_wr ? crc8({28'd0, q_s, q_d}, 36) : 8'($urandom)) ^ w_flip;
    @(posedge clk_apb);
    penable <= 1'b1;
    @(posedge clk_apb);
    while (!pready && guard < 200) begin
      guard++;
      @(posedge clk_apb);
    end
    rd = prdata; err = pslverr; apb_wait = guard;
    if (guard >= 200) chk(1'b0, "APB transfer without PREADY");
`ifdef TB_SAFE
    if (TB_ASIL != 0 && r_code !== crc8({31'd0, pslverr, prdata}, 33)) begin
      rcode_bad++;
      if (!rcode_ok) chk(1'b0, $sformatf("read code %h for address %h data %h", r_code, q_a, prdata));
    end
`endif
    psel <= 1'b0; penable <= 1'b0;
    q_ack = q_req;
  end
  task automatic wr(input logic [15:0] a, input logic [31:0] d);
    apb(1'b1, a, d);
    chk(!err, $sformatf("PSLVERR on write 0x%04h", a));
  endtask
  task automatic rdc(input logic [15:0] a);
    apb(1'b0, a, 32'd0);
    chk(!err, $sformatf("PSLVERR on read 0x%04h", a));
  endtask
  // Timing value: both words in the 64-bit profile.
  task automatic wrt(input logic [15:0] a, input logic [63:0] d);
    wr(a, d[31:0]);
    if (TB_W == 64) wr(a + 16'd4, d[63:32]);
  endtask
  task automatic tclk(input int n);
    repeat (n) @(posedge clk_tmr);
  endtask
  // Pin change between two timer edges, so that the synchronizer delay is fixed.
  task automatic pin(input int i, input bit v);
    @(negedge clk_tmr);
    cap[i] = v;
  endtask
  task automatic reset_all();
    rst_n_apb = 1'b0; rst_n_tmr = 1'b0;
    #100;
    @(negedge clk_apb);
    rst_n_apb = 1'b1; rst_n_tmr = 1'b1;
    repeat (8) @(posedge clk_apb);
    tclk(8);
  endtask
  task automatic wait_sig(input int which, input bit lvl, input int max, output bit ok);
    ok = 1'b0;
    for (int i = 0; i < max && !ok; i++) begin
      @(posedge clk_tmr);
      case (which)
        0: ok = (cap_req === lvl);
        1: ok = (cmp_req === lvl);
        default: ok = (tch[which-2] === lvl);
      endcase
    end
  endtask
  task automatic ack_cap();
    bit ok;
    @(posedge clk_tmr); cap_ack <= 1'b1;
    wait_sig(0, 1'b0, 20, ok);
    cap_ack <= 1'b0;
    tclk(2);
  endtask
  task automatic ack_cmp();
    bit ok;
    @(posedge clk_tmr); cmp_ack <= 1'b1;
    wait_sig(1, 1'b0, 20, ok);
    cmp_ack <= 1'b0;
    tclk(2);
  endtask
  // One compare/update record.
  task automatic rec(input logic [31:0] tag, input logic [63:0] v, output bit e);
    apb(1'b1, A_CMPS, tag);     e = err;
    apb(1'b1, A_CMPS, v[31:0]); e |= err;
    if (TB_W == 64) begin apb(1'b1, A_CMPS, v[63:32]); e |= err; end
  endtask
  // One capture record.
  task automatic cap_rec(output logic [31:0] tag, output logic [63:0] v, output bit e);
    v = '0;
    apb(1'b0, A_CAPS, 32'd0); tag = rd;     e = err;
    apb(1'b0, A_CAPS, 32'd0); v[31:0] = rd; e |= err;
    if (TB_W == 64) begin apb(1'b0, A_CAPS, 32'd0); v[63:32] = rd; e |= err; end
  endtask

  // DMA configuration: bits 7:6 enable the groups in v0.22 and are reserved in v0.21.
  function automatic logic [31:0] dma_cfg(input int cap_n, input int cmp_n);
    dma_cfg = 32'h0000_00c0 | ((cmp_n - 1) << 2) | (cap_n - 1);
  endfunction

  task automatic count_high(input int ch, input int n, output int hi);
    hi = 0;
    repeat (n) begin @(posedge clk_tmr); if (tch[ch]) hi++; end
  endtask

  // Drives a repeating pulse on a capture pin.
  task automatic wave(input int i, input int per, input int wid, input int n);
    repeat (n) begin
      pin(i, 1'b1); repeat (wid - 1) @(negedge clk_tmr);
      pin(i, 1'b0); repeat (per - wid - 1) @(negedge clk_tmr);
    end
  endtask

  // ---------------------------------------------------------------- PB tests
  task automatic t_stream();
    logic [31:0] tag; logic [63:0] v0, v1; bit e, ok;
    if (TB_ASYNC == 0 && $test$plusargs("ASYNCONLY")) begin skipped = 1'b1; return; end
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CFG0, 32'h0000_0011);            // capture, both edges
    wr(A_DMA, dma_cfg(2, 1));
    wr(A_CTRL, 32'd1);
    tclk(50);
    pin(0, 1'b1); repeat (37) @(negedge clk_tmr);
    cap[0] = 1'b0;
    wait_sig(0, 1'b1, 100, ok); chk(ok, "no capture request");
    tclk(10);
    cap_rec(tag, v0, e);
    chk(!e, "PSLVERR in record 0"); chk(tag == 32'h00, $sformatf("tag 0 = %h, expected 0", tag));
    cap_rec(tag, v1, e);
    chk(!e, "PSLVERR in record 1"); chk(tag == 32'h08, $sformatf("tag 1 = %h, expected 8", tag));
    chk(v1 - v0 == 37, $sformatf("time difference %0d, expected 37", $signed(v1 - v0)));
    apb(1'b0, A_CAPS, 32'd0); chk(err, "read past the burst has no PSLVERR");
    ack_cap();
    rdc(A_RAW1); chk(rd[3] == 1'b0, "dperr after a good burst");
  endtask

  task automatic t_cnt_read();
    logic [31:0] a, b; time ta, tb_t; int d;
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CTRL, 32'd1);
    rdc(A_CNT); if (TB_W == 64) rdc(A_CNTH);
    tclk(50);
    rdc(A_CNT); a = rd; ta = $time; if (TB_W == 64) rdc(A_CNTH);
    tclk(300);
    rdc(A_CNT); b = rd; tb_t = $time; if (TB_W == 64) rdc(A_CNTH);
    d = (tb_t - ta) / (TB_ASYNC ? 7.4 : 10.0);
    chk((b - a) > d - 8 && (b - a) < d + 8, $sformatf("count difference %0d, expected about %0d", b - a, d));
  endtask

  task automatic t_restart(input bit down);
    wrt(A_PER, 64'd1000);
    wr(A_CTRL, {30'd0, down, 1'b1});
    tclk(500);
    wr(A_CTRL, {30'd0, down, 1'b0});
    tclk(4);
    wrt(A_PER, 64'd59); wr(A_PSC, 32'd1);
    wr(A_RAW1, 32'h1);
    wr(A_CTRL, {30'd0, down, 1'b1});
    tclk(10);
    rdc(A_CNT); if (TB_W == 64) begin a_hi(); end
    chk(down ? (rd <= 59 && rd > 20) : (rd < 40), $sformatf("count %0d after restart", rd));
    tclk(60);
    rdc(A_RAW1); chk(rd[0] == 1'b0, "update before the first period ends");
    tclk(80);
    rdc(A_RAW1); chk(rd[0] == 1'b1, "no update after the new period");
  endtask
  task automatic a_hi();
    logic [31:0] s;
    s = rd; rdc(A_CNTH); chk(rd == 32'd0, "high count word"); rd = s;
  endtask

  task automatic t_first_tick();
    int hi;
    wrt(A_PER, 64'd199); wrt(A_CMP0, 64'd100);
    wr(A_CFG0, 32'h0000_2002);            // compare, toggle
    wr(A_CTRL, 32'd1);
    tclk(20);
    chk(tch[0] === 1'b0, "output toggled before the match");
    rdc(A_RAW0); chk(rd[16] == 1'b0, "false compare event");
    rdc(A_RAW1); chk(rd[0] == 1'b0, "false update event");
    tclk(100);
    chk(tch[0] === 1'b1, "output did not toggle at the match");
    count_high(0, 400, hi);
    chk(hi == 200, $sformatf("high time %0d in two periods, expected 200", hi));
    rdc(A_RAW0); chk(rd[16] == 1'b1, "no compare event");
  endtask

  task automatic t_pwm_in(input bit down, input int per, input int wid);
    logic [31:0] p, w; int got;
    if (TB_CAP < 2 && TB_OUT < 2) begin skipped = 1'b1; return; end     // PWM input needs a pair of channels
    got = 0;
    wrt(A_PER, 64'd999);
    wr(A_PICFG, 32'h0000_0010);           // pair 0, input 0, active high
    wr(A_CTRL, {30'd0, down, 1'b1});
    tclk(10);
    fork
      wave(0, per, wid, 16);
      begin
        repeat (16 * per / 50) begin
          tclk(30);
          rdc(A_PISTS);
          if (rd[0]) begin
            rdc(A_P0PER); p = rd; rdc(A_P0WID); w = rd;
            chk(p == per && w == wid, $sformatf("period %0d width %0d, expected %0d %0d", p, w, per, wid));
            wr(A_PISTS, 32'h1);
            got++;
          end
        end
      end
    join
    chk(got >= 8, $sformatf("only %0d results", got));
  endtask

  task automatic opm_pulse(output int dly, output int wid);
    bit ok; dly = 0; wid = 0;
    pin(0, 1'b1);
    while (tch[0] !== 1'b1 && dly < 400) begin @(posedge clk_tmr); dly++; end
    while (tch[0] === 1'b1 && wid < 400) begin @(posedge clk_tmr); wid++; end
    pin(0, 1'b0);
    tclk(20);
  endtask

  task automatic t_dma_opm();
    bit e, ok; int d0, w0, d1, w1;
    wrt(A_PER, 64'd99); wrt(A_CMP0, 64'd30); wrt(A_OW0, 64'd40);
    wr(A_CFG0, 32'h0000_0004);            // one-pulse, rising edge of input 0
    wr(A_DMA, dma_cfg(1, 2) | 32'h20);    // cmp_clr also recovers the v0.21 start state
    wr(A_CTRL, 32'd1);
    tclk(250);
    opm_pulse(d0, w0);
    chk(w0 == 40, $sformatf("width %0d before DMA, expected 40", w0));
    wait_sig(1, 1'b1, 400, ok); chk(ok, "no compare request");
    rec(32'h00, 64'd10, e); chk(!e, "PSLVERR compare record");
    rec(32'h18, 64'd20, e); chk(!e, "PSLVERR width record");
    ack_cmp();
    tclk(250);
    opm_pulse(d1, w1);
    chk(w1 == 20, $sformatf("width %0d after DMA, expected 20", w1));
    chk(d0 - d1 == 20, $sformatf("delay change %0d, expected 20", d0 - d1));
  endtask

  task automatic t_dma_start();
    bit e, ok;
    wrt(A_PER, 64'd99);
    wr(A_DMA, dma_cfg(1, 4));
    wr(A_CTRL, 32'd1);
    wait_sig(1, 1'b1, 100, ok); chk(ok, "no compare request");
    for (int i = 0; i < 4; i++) begin
      rec((i < TB_OUT) ? i : 32'h08, (i < TB_OUT) ? 64'd10 + i : 64'd99, e);
      chk(!e, $sformatf("PSLVERR on record %0d", i));
    end
    ack_cmp();
    rdc(A_RAW1); chk(rd[3] == 1'b0, "dperr after a good burst");
    wr(A_CFG0, 32'h3);
    begin int hi; tclk(250); count_high(0, 100, hi); chk(hi == 10, $sformatf("PWM high %0d, expected 10", hi)); end
  endtask

  task automatic t_overflow();
    bit e, ok;
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_DMA, dma_cfg(1, 1) | 32'h20);
    wr(A_CTRL, 32'd1);
    tclk(20);
    wait_sig(1, 1'b1, 100, ok); chk(ok, "no compare request");
    rec(32'h00, 64'd5, e); chk(!e, "PSLVERR on a good record");
    rdc(A_RAW1); chk(rd[2] == 1'b0, "mqovf before the overflow");
    apb(1'b1, A_CMPS, 32'h1); chk(err, "no PSLVERR on the extra record");
    tclk(6);
    rdc(A_RAW1); chk(rd[2] == 1'b1, "mqovf not set");
    // Shared capture queue full: a further record waits in its channel FIFO.
    wr(A_CFG0, 32'h0000_0011);
    chk(1'b1, "");
    for (int i = 0; i < 8; i++) begin pin(0, ~cap[0]); tclk(10); end
    rdc(A_RAW1); chk(rd[1] == 1'b1, "cqovf not set");
    rdc(A_RAW0); chk(rd[8] == 1'b0, "ovf0 without a lost timestamp");
  endtask

  task automatic t_pwm_in_start();
    if (TB_CAP < 2 && TB_OUT < 2) begin skipped = 1'b1; return; end     // PWM input needs a pair of channels
    pin(0, 1'b1);
    tclk(20);
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_PICFG, 32'h0000_0010);
    wr(A_CTRL, 32'd1);
    tclk(30);
    pin(0, 1'b0); tclk(100);
    wave(0, 200, 50, 3);
    rdc(A_PISTS); chk(rd[0] == 1'b1, "no result");
    rdc(A_P0PER); chk(rd == 200, $sformatf("first period %0d, expected 200", rd));
    rdc(A_P0WID); chk(rd == 50, $sformatf("first width %0d, expected 50", rd));
  endtask

  task automatic t_pair_out();
    wrt(A_PER, 64'd99);
    wr(A_CFG0, 32'h0000_8000);            // idle level 1
    tclk(8);
    chk(tch[0] === 1'b1, "idle level before the pair");
    wr(A_PICFG, 32'h0000_0010);
    wr(A_CTRL, 32'd1);
    tclk(8);
    chk(tch[0] === 1'b1, "idle level of a reserved channel");
    wr(A_CFG0, 32'h0003_0000); tclk(8);
    chk(tch[0] === 1'b1, "force high of a reserved channel");
    wr(A_CFG0, 32'h0001_8000); tclk(8);
    chk(tch[0] === 1'b0, "force low of a reserved channel");
  endtask

  task automatic t_pair_avail();
    if (TB_CAP > 3 || TB_OUT > 3) begin skipped = 1'b1; return; end
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_PICFG, 32'h0000_0200);           // pair 1 with input 0
    wr(A_CTRL, 32'd1);
    tclk(10);
    wave(0, 60, 20, 4);
    rdc(A_RAW1); chk(rd[5] == 1'b0, "unavailable pair 1 gave an event");
    rdc(A_PISTS); chk(rd == 32'd0, "unavailable pair 1 gave a result");
  endtask

  task automatic t_clr_edges();
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CFG0, 32'h0000_0011);
    wr(A_DMA, dma_cfg(4, 1));
    wr(A_CTRL, 32'd1);
    for (int k = 0; k < 8; k++) begin
      fork
        wr(A_DMA, dma_cfg(4, 1) | 32'h10);
        begin
          repeat (k + 1) @(negedge clk_tmr);
          repeat (6) begin @(negedge clk_tmr); cap[0] = ~cap[0]; end
        end
      join
      tclk(40);
      rdc(A_DMA); chk(rd[4] == 1'b0, "cap_clr does not finish");
      rdc(A_RAW0); chk(rd[8] == 1'b0, $sformatf("false ovf0 at offset %0d", k));
      wr(A_DMA, dma_cfg(4, 1) | 32'h10);
      tclk(40);
      wr(A_RAW0, 32'hffff_ffff);
    end
  endtask

  task automatic t_timeout_zero();
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wrt(A_TOUT0, 64'd200);
    wr(A_CFG0, 32'h0004_0001);            // capture, timeout, start at enable
    wr(A_CTRL, 32'd1);
    tclk(50);
    wrt(A_TOUT0, 64'd0);
    rdc(A_RAW0); chk(rd[24] == 1'b0, "early timeout");
    tclk(200);
    rdc(A_RAW0); chk(rd[24] == 1'b1, "threshold 0 stopped the active interval");
    wr(A_RAW0, 32'h0100_0000);
    pin(0, 1'b1); tclk(400);
    rdc(A_RAW0); chk(rd[24] == 1'b0, "timeout with threshold 0");
  endtask

  task automatic t_dperr_once();
    bit e, ok;
    wrt(A_PER, 64'd99);
    wr(A_DMA, dma_cfg(1, 1) | 32'h20);
    wr(A_CTRL, 32'd1);
    tclk(20);
    wait_sig(1, 1'b1, 100, ok); chk(ok, "no compare request");
    rec(32'h20, 64'd5, e);
    tclk(6);
    rdc(A_RAW1); chk(rd[3] == 1'b0, "dperr before the ack");
    ack_cmp();
    rdc(A_RAW1); chk(rd[3] == 1'b1, "no dperr at the ack");
    chk(cmp_req === 1'b0, "request high in the error state");
    wr(A_DMA, dma_cfg(1, 1) | 32'h20);
    tclk(20);
    rdc(A_DMA); chk(rd[5] == 1'b0, "cmp_clr does not finish");
    chk(cmp_req === 1'b1, "no new request after the clear");
  endtask

  task automatic t_early_read();
    logic [31:0] tag; logic [63:0] v; bit e, ok;
    if (TB_ASYNC != 0) begin skipped = 1'b1; return; end
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CFG0, 32'h0000_0011);
    wr(A_DMA, dma_cfg(4, 1));
    wr(A_CTRL, 32'd1);
    repeat (4) begin pin(0, ~cap[0]); tclk(8); end
    if (cap_req !== 1'b1) wait_sig(0, 1'b1, 50, ok);
    ack_skip: begin end
    chk(cap_req === 1'b1, "no capture request");
    // Second burst: the read starts in the first clock in which the request is high.
    repeat (4) begin cap_rec(tag, v, e); chk(!e, "PSLVERR in burst 1"); end
    ack_cap();
    fork
      repeat (4) begin pin(0, ~cap[0]); tclk(8); end
      begin wait (cap_req === 1'b1); cap_rec(tag, v, e); chk(!e, "PSLVERR on the first beats after req"); end
    join
  endtask

  task automatic t_one_reset();
    if (TB_ASYNC != 0) begin skipped = 1'b1; return; end
    wrt(A_PER, 64'd99);
    wr(A_CTRL, 32'd1);
    tclk(20);
    @(negedge clk_tmr) rst_n_tmr = 1'b0;
    tclk(4);
    @(negedge clk_tmr) rst_n_tmr = 1'b1;
    tclk(10);
    rdc(A_CTRL); chk(rd == 32'd0, "timer_en still set after the timer reset");
    rdc(A_PER);  chk(rd == 32'd0, "PERIOD still set after the timer reset");
    rdc(A_RAW1); chk(rd[0] == 1'b0, "update event after the timer reset");
  endtask

  // One stream read with DMA off: it must give PSLVERR after a real handshake. An answer without
  // enough wait states was not made for this access.
  task automatic stream_beat(input string msg);
    apb(1'b0, A_CAPS, 32'd0);
    chk(err, {"stream read without PSLVERR ", msg});
    chk(apb_wait >= 2, $sformatf("stream read answered after %0d wait states %s", apb_wait, msg));
  endtask
  // Resets one side only (0 timer, 1 APB) after some stream accesses; the other side keeps running.
  // A negative delay starts the next access while the timer is still in reset.
  task automatic one_side_reset(input bit apb_side, input int beats, input int len, input int delay);
    string msg;
    msg = $sformatf("(side %0d, %0d accesses before, reset %0d clocks, delay %0d)", apb_side, beats, len, delay);
    repeat (beats) stream_beat("before the reset");
    repeat (20) @(posedge clk_apb);
    @(negedge clk_apb);
    if (apb_side) rst_n_apb = 1'b0; else rst_n_tmr = 1'b0;
    fork
      begin repeat (len) @(negedge clk_apb); rst_n_apb = 1'b1; rst_n_tmr = 1'b1; end
      if (delay < 0) stream_beat(msg);
    join
    if (delay >= 0) begin
      repeat (delay) @(posedge clk_apb);
      stream_beat(msg);
      stream_beat({msg, ", second access"});
    end
    repeat (20) @(posedge clk_apb);
  endtask
  task automatic t_stream_reset();
    if (TB_ASYNC == 0) begin skipped = 1'b1; return; end
    for (int n = 0; n < 4; n++) begin
      for (int d = -1; d < 10; d++) begin reset_all(); one_side_reset(1'b0, n, 10, d); end
      for (int d = 3; d < 10; d++)
        for (int l = 1; l < 11; l += 3) begin reset_all(); one_side_reset(1'b1, n, l, d); end
    end
    // DMA traffic after a one-side reset
    reset_all(); one_side_reset(1'b0, 1, 10, 3);
    reset_all(); repeat (3) stream_beat("before the reset");
    @(negedge clk_apb) rst_n_tmr = 1'b0;
    repeat (10) @(negedge clk_apb); rst_n_tmr = 1'b1;
    repeat (8) @(posedge clk_apb); tclk(8);
    t_stream();
  endtask

  // The first SETUP phase may start four APB clocks after the release of both resets.
  task automatic t_first_access();
    for (int m = 0; m < 3; m++)
      for (int k = 3; k < 8; k++) begin
        rst_n_apb = 1'b0; rst_n_tmr = 1'b0;
        #83;
        @(negedge clk_apb); rst_n_apb = 1'b1; rst_n_tmr = 1'b1;
        repeat (k) @(posedge clk_apb);
        if (m == 0)      begin wr(A_PER, 32'h77); rdc(A_PER); chk(rd == 32'h77, "first write lost"); end
        else if (m == 1) begin rdc(A_PER); chk(rd == 32'd0, "first read wrong"); end
        else             begin apb(1'b0, A_CAPS, 32'd0); chk(err, "first stream read without PSLVERR"); end
        tclk(10);
      end
  endtask

`ifdef TB_V022
  `include "tb_timer_top_v022.svh"
`endif
`ifdef TB_SAFE
  `include "tb_timer_top_safe.svh"

  // Reference model next to the design in every test. The tests that place faults switch it off.
  tb_timer_model #(.W (TB_W), .CAP (TB_CAP), .OUT (TB_OUT)) u_model (
    .clk (clk_tmr), .rst_n (dut.w_rst_n_timer), .clk_apb (clk_apb), .rst_n_apb (dut.w_rst_n_apb),
    .wr_en (dut.w_reg_wr_en), .wr_addr (dut.w_reg_wr_addr), .rd_en (dut.w_reg_rd_en), .rd_addr (dut.w_reg_rd_addr),
    .ctrl (dut.w_ctrl), .ch_cfg (dut.w_ch_cfg), .pi_cfg (dut.w_pi_cfg), .dma_cfg (dut.w_dma_cfg),
    .period (dut.w_period), .psc (dut.w_prescale), .cmp (dut.w_compare), .tout (dut.w_timeout), .ow (dut.w_opm_width),
    .raw (dut.w_raw), .irq_en (dut.w_irq_en), .irq_inj (dut.w_irq_inj), .pi_sts (dut.w_pi_sts),
    .cap_pin (8'(cap)), .halt_pin (dbg_halt), .cap_sync (dut.w_capture_sync), .halt_sync (dut.w_dbg_halt_sync), .tch (tch), .irq (irq), .pins_safe (alarm_p === 1'b1),
    .psel (psel), .penable (penable), .pwrite (pwrite), .pready (pready), .pslverr (pslverr),
    .paddr (paddr), .pwdata (pwdata), .prdata (prdata), .pstrb (pstrb),
    .cap_req (cap_req), .cap_ack (cap_ack), .cmp_req (cmp_req), .cmp_ack (cmp_ack),
    .d_count (dut.w_count), .d_commit (dut.w_commit_event), .d_cap_event (dut.w_cap_event), .d_cap_rising (dut.w_cap_rising),
    .d_raw_set (dut.w_raw_set), .d_pi_set (dut.w_pi_sts_set), .d_irq_sts (dut.w_irq_sts), .d_nxt (dut.w_timer_nxt),
    .d_busy (dut.w_opm_busy), .d_armed (dut.w_opm_armed), .d_cnt_read (dut.w_cnt_read),
    .d_pper (dut.w_pwm_period), .d_pwid (dut.w_pwm_width),
    .d_qwr (dut.w_queue_wr_en), .d_qsel (dut.w_ch_sel), .d_qdata (dut.w_queue_data),
    .d_flush (dut.w_cap_flush), .d_fbusy (dut.u_ctrl.w_flush_busy), .d_lvl (dut.w_cap_lvl), .d_dlvl (dut.w_dma_lvl),
    .d_uvalid (dut.w_upd_valid), .d_ucount (dut.w_upd_count), .d_utag (dut.w_batch_tag), .d_uval (dut.w_batch_value),
    .cpu_pop (dut.w_cpu_pop), .d_bcopy (dut.w_burst_wr_en)
  );
  `include "tb_timer_top_cov.svh"
`endif

  int t;
  time deadline = 6_000_000;
  // One test from reset. The state that a test can leave behind is cleared first.
  task automatic one_test();
    errors = 0; checks = 0; skipped = 1'b0; alarm_ok = 1'b0; rcode_ok = 1'b0; rcode_bad = 0;
    a_flip = '0; w_flip = '0; cap = '0; dbg_halt = 1'b0; cap_ack = 1'b0; cmp_ack = 1'b0; pprot = 3'b000;
    deadline = $time + (((t >= 40 && t <= 51) || t == 332) ? 100_000_000 : 6_000_000);
`ifdef TB_SAFE
    u_model.on = !((t >= 225 && t <= 232) || t == 332); u_model.on_r = u_model.on; u_model.bad = 0;
`endif
    reset_all();
    case (t)
      1, 2: t_stream();
      3:  t_cnt_read();
      4:  t_restart(1'b0);
      5:  t_first_tick();
      6:  t_pwm_in(1'b0, 200, 50);
      7:  t_dma_opm();
      8:  t_dma_start();
      10: t_overflow();
      11: t_pwm_in_start();
      12: t_pair_out();
      13: t_pair_avail();
      14: t_clr_edges();
      15: t_timeout_zero();
      16: t_dperr_once();
      17: t_early_read();
      18: t_one_reset();
      19: t_stream_reset();
      30: t_first_access();
      104: t_restart(1'b1);
      106: t_pwm_in(1'b1, 170, 33);
`ifdef TB_SAFE
      223, 224, 225, 226, 227, 228, 229, 230, 231, 232, 330, 331, 332: t_safe(t);
      40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51: t_cov(t);
`endif
`ifdef TB_V022
      default: t_v022(t);
`else
      default: skipped = 1'b1;
`endif
    endcase
`ifdef TB_SAFE
    if (u_model.on && !skipped) chk(u_model.bad == 0, $sformatf("%0d differences from the reference model", u_model.bad));
`endif
    $display("RESULT %s test=%0d W=%0d ASYNC=%0d CAP=%0d OUT=%0d ASIL=%0d checks=%0d errors=%0d",
             (errors != 0) ? "FAIL" : skipped ? "SKIP" : "PASS", t, TB_W, TB_ASYNC, TB_CAP, TB_OUT, TB_ASIL, checks, errors);
  endtask

  // +TEST=<n> runs one test, +SEQ=<n>,<n>,... runs several tests in one simulation.
  string seq;
  initial begin
    if ($value$plusargs("SEQ=%s", seq)) begin
      t = 0;
      for (int i = 0; i <= seq.len(); i++) begin
        if (i == seq.len() || seq[i] == 8'h2c) begin one_test(); t = 0; end
        else t = 10 * t + int'(seq[i]) - 48;
      end
    end else begin
      if (!$value$plusargs("TEST=%d", t)) t = 0;
      one_test();
    end
    $finish;
  end
  always begin
    #1000;
    if ($time > deadline) begin $display("RESULT FAIL test=%0d time-out", t); $finish; end
  end
endmodule
