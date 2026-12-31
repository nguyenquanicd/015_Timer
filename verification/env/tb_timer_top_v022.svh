  // Tests of the functions added in specification v0.22 (included by tb_timer_top.sv).

  // Software reads captured records without DMA.
  task automatic t_cpu_capture();
    logic [31:0] first;
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CFG0, 32'h0000_0011);
    wr(A_CTRL, 32'd1);
    rdc(A_CTAG); chk(rd == 32'd0, "record reported while the queue is empty");
    wr(A_CPOP, 32'd1); tclk(8);
    pin(0, 1'b1); repeat (41) @(negedge clk_tmr);
    cap[0] = 1'b0;
    tclk(20);
    chk(cap_req === 1'b0, "DMA request while cap_en is 0");
    rdc(A_CTAG); chk(rd == 32'h8000_0000, $sformatf("tag %h, expected rising edge of channel 0", rd));
    rdc(A_CDAT); first = rd;
    rdc(A_CDAT); chk(rd == first, "a read removed the record");
    rdc(A_CDATH); chk(rd == 32'd0, "high timestamp word");
    wr(A_CPOP, 32'd1); tclk(8);
    rdc(A_CPOP); chk(rd == 32'd0, "pop does not clear itself");
    rdc(A_CTAG); chk(rd == 32'h8000_0008, $sformatf("tag %h, expected falling edge of channel 0", rd));
    rdc(A_CDAT); chk(rd - first == 41, $sformatf("time difference %0d, expected 41", rd - first));
    wr(A_CPOP, 32'd1); tclk(8);
    rdc(A_CTAG); chk(rd == 32'd0, "record left after two pops");
    rdc(A_CLVL); chk(rd == 32'd0, "capture level not 0");
  endtask

  // The load command applies pending values and restarts the count without an update event.
  task automatic t_load(input bit down);
    logic [31:0] ctrl;
    ctrl = {30'd0, down, 1'b1};
    wrt(A_PER, 64'd5000);
    wr(A_CTRL, ctrl);
    tclk(400);
    wrt(A_PER, 64'd900);
    wr(A_CTRL, ctrl | 32'h8);
    tclk(8);
    rdc(A_CNT);
    chk(down ? (rd < 900 && rd > 800) : (rd < 100), $sformatf("count %0d after load", rd));
    if (TB_W == 64) rdc(A_CNTH);
    rdc(A_CTRL); chk(rd == ctrl, "load does not clear itself");
    rdc(A_RAW1); chk(rd[0] == 1'b0, "load raised the update event");
    tclk(900);
    rdc(A_RAW1); chk(rd[0] == 1'b1, "new period not used after load");
  endtask

  // upd_hold keeps PERIOD and compare values pending; release applies both together.
  task automatic t_hold();
    int hi;
    wrt(A_PER, 64'd99); wrt(A_CMP0, 64'd30);
    wr(A_CFG0, 32'h0000_0003);
    wr(A_CTRL, 32'd1);
    tclk(250);
    count_high(0, 200, hi); chk(hi == 60, $sformatf("PWM high %0d, expected 60", hi));
    wr(A_CTRL, 32'd5);
    wrt(A_PER, 64'd199); wrt(A_CMP0, 64'd80);
    tclk(300);
    count_high(0, 200, hi); chk(hi == 60, $sformatf("PWM high %0d during hold, expected 60", hi));
    wr(A_CTRL, 32'd1);
    tclk(250);
    count_high(0, 400, hi); chk(hi == 160, $sformatf("PWM high %0d after hold, expected 160", hi));
  endtask

  // The debug halt stops the tick only when dbg_en is set.
  task automatic t_debug();
    logic [31:0] a;
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CTRL, 32'd1);
    @(negedge clk_tmr) dbg_halt = 1'b1;
    tclk(20);
    rdc(A_CNT); a = rd; if (TB_W == 64) rdc(A_CNTH);
    tclk(50);
    rdc(A_CNT); chk(rd - a > 40, "halt without dbg_en"); if (TB_W == 64) rdc(A_CNTH);
    wr(A_CTRL, 32'h11);
    tclk(20);
    rdc(A_CNT); a = rd; if (TB_W == 64) rdc(A_CNTH);
    tclk(100);
    rdc(A_CNT); chk(rd == a, "count changes during the halt"); if (TB_W == 64) rdc(A_CNTH);
    @(negedge clk_tmr) dbg_halt = 1'b0;
    tclk(50);
    rdc(A_CNT); chk(rd > a && rd - a < 100, $sformatf("count moved %0d after the halt", rd - a));
  endtask

  task automatic t_ident();
    rdc(A_VER); chk(rd == 32'h0000_1700, $sformatf("version %h", rd));
    rdc(A_PARAM);
    chk(rd == {22'd0, TB_ASYNC == 1, TB_W == 64, TB_OUT[3:0], TB_CAP[3:0]}, $sformatf("parameters %h", rd));
  endtask

  // armed is 1 only while a trigger can be accepted.
  task automatic t_armed();
    int d, w;
    wrt(A_PER, 64'd99); wrt(A_CMP0, 64'd10); wrt(A_OW0, 64'd20);
    rdc(A_OPM); chk(rd == 32'd0, $sformatf("one-pulse status %h after reset", rd));
    wr(A_CFG0, 32'h0000_0004);
    rdc(A_OPM); chk(rd == 32'd0, $sformatf("one-pulse status %h while stopped", rd));
    wr(A_CTRL, 32'd1); tclk(8);
    rdc(A_OPM); chk(rd != 32'd0, "not armed in one-pulse mode");
    opm_pulse(d, w); chk(w == 20, $sformatf("pulse width %0d, expected 20", w));
    wr(A_CFG0, 32'h0000_0003); tclk(8);
    rdc(A_OPM); chk(rd == 32'd0, $sformatf("one-pulse status %h in PWM mode", rd));
  endtask

  // No DMA request before software enables the group.
  task automatic t_dma_off();
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CFG0, 32'h0000_0011);
    wr(A_CTRL, 32'd1);
    repeat (4) begin pin(0, ~cap[0]); tclk(8); end
    tclk(20);
    chk(cap_req === 1'b0 && cmp_req === 1'b0, "DMA request with both enables 0");
    wr(A_DMA, 32'h40); tclk(20);
    chk(cap_req === 1'b1 && cmp_req === 1'b0, "cap_en does not enable only the capture group");
    wr(A_DMA, 32'hc0); tclk(20);
    chk(cmp_req === 1'b1, "cmp_en does not enable the compare group");
  endtask

  // Clearing the enable lets an open burst finish and stops the next one.
  task automatic t_dma_stop();
    bit e, ok;
    wrt(A_PER, 64'd99);
    wr(A_DMA, dma_cfg(1, 2));
    wr(A_CTRL, 32'd1);
    wait_sig(1, 1'b1, 100, ok); chk(ok, "no compare request");
    rec(32'h00, 64'd10, e); chk(!e, "PSLVERR on record 0");
    wr(A_DMA, 32'h0000_0004);
    chk(cmp_req === 1'b1, "open request removed");
    rec(32'h08, 64'd49, e); chk(!e, "PSLVERR on record 1");
    ack_cmp();
    tclk(300);
    chk(cmp_req === 1'b0, "new request after cmp_en=0");
    rdc(A_RAW1); chk(rd[3] == 1'b0, "dperr after a good burst");
    wr(A_RAW1, 32'h1);
    tclk(60);
    rdc(A_RAW1); chk(rd[0] == 1'b1, "DMA PERIOD record not applied");
  endtask

  // upd_hold also holds a complete DMA batch.
  task automatic t_dma_hold();
    bit e, ok; int hi;
    wrt(A_PER, 64'd99); wrt(A_CMP0, 64'd30);
    wr(A_CFG0, 32'h0000_0003);
    wr(A_CTRL, 32'd5);
    tclk(20);
    wr(A_CTRL, 32'd1); wr(A_CTRL, 32'd1); tclk(250);
    wr(A_CTRL, 32'd5);
    wr(A_DMA, dma_cfg(1, 1));
    wait_sig(1, 1'b1, 100, ok); chk(ok, "no compare request");
    rec(32'h00, 64'd70, e); chk(!e, "PSLVERR on the record");
    ack_cmp();
    tclk(250);
    count_high(0, 100, hi); chk(hi == 30, $sformatf("PWM high %0d during hold, expected 30", hi));
    wr(A_CTRL, 32'd1);
    tclk(250);
    count_high(0, 100, hi); chk(hi == 70, $sformatf("PWM high %0d after hold, expected 70", hi));
  endtask

  // Two complete values are written back to back at every position of one 50-clock period, so the
  // second write also completes in the update clock that applies the first. The last value must win.
  task automatic t_write_at_update(input bit use_period);
    int hi;
    int lost;
    bit ok;
    lost = 0;
    wrt(A_PER, 64'd49); wrt(A_CMP0, 64'd15);
    wr(A_CFG0, 32'h0000_0003);
    wr(A_CTRL, 32'd1);
    tclk(110);
    for (int off = 0; off < 50; off++) begin
      wait_sig(2, 1'b0, 200, ok); chk(ok, "PWM output stays high");
      wait_sig(2, 1'b1, 200, ok); chk(ok, "PWM output stays low");
      tclk(off);
      if (use_period) begin
        wrt(A_PER, 64'd99); wrt(A_PER, 64'd74);
        tclk(180);
        count_high(0, 300, hi);
        if (hi != 60) lost++;
        wrt(A_PER, 64'd49);
      end else begin
        wrt(A_CMP0, 64'd25); wrt(A_CMP0, 64'd35);
        tclk(105);
        count_high(0, 50, hi);
        if (hi != 35) lost++;
        wrt(A_CMP0, 64'd15);
      end
      tclk(105);
    end
    chk(lost == 0, $sformatf("last value not used for %0d of 50 write positions", lost));
  endtask

  task automatic t_v022(input int n);
    case (n)
      20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 121, 129: begin job = n; wait (job == 0); end
      default: skipped = 1'b1;
    endcase
  endtask
  // One process for each test, see job in tb_timer_top.sv
  initial forever begin wait (job == 20); t_cpu_capture(); job = 0; end
  initial forever begin wait (job == 21); t_load(1'b0); job = 0; end
  initial forever begin wait (job == 22); t_hold(); job = 0; end
  initial forever begin wait (job == 23); t_debug(); job = 0; end
  initial forever begin wait (job == 24); t_ident(); job = 0; end
  initial forever begin wait (job == 25); t_armed(); job = 0; end
  initial forever begin wait (job == 26); t_dma_off(); job = 0; end
  initial forever begin wait (job == 27); t_dma_stop(); job = 0; end
  initial forever begin wait (job == 28); t_dma_hold(); job = 0; end
  initial forever begin wait (job == 29); t_write_at_update(1'b0); job = 0; end
  initial forever begin wait (job == 121); t_load(1'b1); job = 0; end
  initial forever begin wait (job == 129); t_write_at_update(1'b1); job = 0; end
