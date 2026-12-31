  // Corner-case tests 40 to 51 (included by tb_timer_top.sv). Each test starts from a way in which the
  // design could be wrong. The reference model compares every clock; the tests add checks at the pins
  // and registers.
  localparam logic [15:0] A_RAW0_ = 16'h008c, A_EN0 = 16'h0090, A_INJ0 = 16'h0094, A_STS0 = 16'h0098;
  localparam logic [15:0] A_INJ1 = 16'h00a4, A_STS1 = 16'h00a8;
  localparam int W_REC = TB_W + 32;
  localparam int LP_N = (TB_CAP > TB_OUT) ? TB_CAP : TB_OUT;

  // Stops the timer, ends open bursts and clears all queues.
  task automatic quiet();
    bit run;
    wr(A_CTRL, 32'd0); @(negedge clk_tmr) dbg_halt = 1'b0; cap_ack <= 1'b0; cmp_ack <= 1'b0;
    wr(A_INJ0, 32'd0); wr(A_INJ1, 32'd0);
    tclk(4);
    wr(A_DMA, 32'h30);
    run = 1'b1;
    for (int i = 0; i < 40 && run; i++) begin rdc(A_DMA); run = |rd[5:4]; end
    chk(!run, "DMA clear does not finish");
    chk(cap_req === 1'b0 && cmp_req === 1'b0, "request after the clear");
  endtask

  // Interesting timing value: ends of the range, word boundaries, and small numbers.
  function automatic logic [63:0] pick(input int wide);
    int k;
    k = $urandom_range(15);
    if (!wide) pick = (k < 3) ? 64'(k) : (k < 12) ? 64'($urandom_range(24)) : 64'($urandom_range(90));
    else case (k)
      0: pick = '1;
      1: pick = 64'h0000_0000_ffff_ffff;
      2: pick = 64'h0000_0001_0000_0000;
      3: pick = 64'h8000_0000_8000_0000;
      4: pick = 64'h7fff_ffff_ffff_fff0 + $urandom_range(20);
      5: pick = 64'hffff_ffff_ffff_fff0 + $urandom_range(15);
      6: pick = 64'h0000_0000_ffff_fff8 + $urandom_range(20);
      default: pick = {$urandom, $urandom};
    endcase
  endfunction

  // Reads every status register of a stopped timer and compares it with the model.
  task automatic check_status(input string msg);
    logic [31:0] x;
    tclk(6);
    rdc(A_CNT);  chk(rd == u_model.cnt[31:0], {"count register ", msg});
    rdc(A_CNTH); chk(rd == ((TB_W == 64) ? 32'(64'(u_model.cnt) >> 32) : 32'd0), {"high count register ", msg});
    rdc(A_OPM);  chk(rd == 32'd0, {"one-pulse status of a stopped timer ", msg});
    for (int k = 0; k < 4; k++) begin
      rdc(16'(A_P0PER + 16*k));      chk(rd == u_model.pper[k][31:0], $sformatf("period of pair %0d %s", k, msg));
      rdc(16'(A_P0PER + 16*k + 4));  chk(rd == 32'(64'(u_model.pper[k]) >> 32), $sformatf("high period of pair %0d %s", k, msg));
      rdc(16'(A_P0PER + 16*k + 8));  chk(rd == u_model.pwid[k][31:0], $sformatf("width of pair %0d %s", k, msg));
      rdc(16'(A_P0PER + 16*k + 12)); chk(rd == 32'(64'(u_model.pwid[k]) >> 32), $sformatf("high width of pair %0d %s", k, msg));
    end
    x = '0; for (int i = 0; i < 8; i++) x[4*i +: 4] = 4'(u_model.chn[i]);
    rdc(A_CLVL); chk(rd == x, $sformatf("channel levels %h, expected %h %s", rd, x, msg));
    rdc(16'h0084); chk(rd[2:0] == 3'(u_model.shn), {"queue level ", msg});
    rdc(A_STS0); x = rd; rdc(A_RAW0); chk((rd & dut.w_irq_en[31:0]) == x, {"interrupt status 0 ", msg});
    rdc(A_STS1); x = rd; rdc(A_RAW1); chk((rd[7:0] & dut.w_irq_en[39:32]) == x[7:0], {"interrupt status 1 ", msg});
  endtask

  // Legal compare/update burst with random targets.
  task automatic serve_cmp(input int wide);
    int n, k; bit e; logic [31:0] tag; logic [63:0] v;
    n = 1 + dut.w_dma_cfg[3:2];
    for (int i = 0; i < n; i++) begin
      k = $urandom_range(9);
      v = pick(wide);
      tag = (k < 4) ? $urandom_range(TB_OUT-1) : (k < 6) ? 32'h08 : (k < 7) ? 32'h10 : 32'h18 + $urandom_range(TB_OUT-1);
      if (tag == 32'h10) v = 64'($urandom_range(wide ? 65535 : 3));
      rec(tag, v, e); chk(!e, $sformatf("PSLVERR on batch record %0d", i));
    end
    ack_cmp();
  endtask
  task automatic serve_cap();
    int n; bit e; logic [31:0] tag; logic [63:0] v;
    n = 1 + dut.w_dma_cfg[1:0];
    for (int i = 0; i < n; i++) begin cap_rec(tag, v, e); chk(!e, $sformatf("PSLVERR on burst record %0d", i)); end
    ack_cap();
  endtask
  // Software takes one record without DMA.
  task automatic serve_cpu();
    logic [W_REC-1:0] h; bit some;
    rdc(A_CTAG);
    if (rd[31]) begin
      h = u_model.shq[0]; some = 1'b1;
      chk(rd == {1'b1, 26'd0, h[TB_W +: 5]}, $sformatf("tag of the queue head %h", rd));
      rdc(A_CDAT); chk(rd == h[31:0], "timestamp of the queue head");
      rdc(A_CDATH); chk(rd == 32'(64'(h[TB_W-1:0]) >> 32), "high timestamp of the queue head");
      wr(A_CPOP, 32'd1);
    end
  endtask

  // Random settings of all channels, random edges, and random register writes while the timer runs.
  // Hypotheses: a value is applied at the wrong clock, two events in one clock lose one of them, an
  // output polarity or an edge choice acts on the wrong channel, a stopped channel keeps state.
  task automatic t_random(input int phases, input int wide, input int dseed);
    int sd, k, ch, rate; bit run, dma; logic [31:0] c, cfg [8]; logic [4:0] ctl; logic [63:0] v;
    if (!$value$plusargs("SEED=%d", sd)) sd = dseed;
    void'($urandom(sd));
    for (int ph = 0; ph < phases; ph++) begin
      quiet();
      wrt(A_PER, wide ? pick(1) : 64'($urandom_range(40)));
      wr(A_PSC, ($urandom_range(3) == 0) ? $urandom_range(3) : 32'd0);
      for (int i = 0; i < 8; i++) begin
        wrt(16'(A_CMP0 + 8*i), pick(wide)); wrt(16'(A_TOUT0 + 8*i), pick(0)); wrt(16'(A_OW0 + 8*i), pick(0));
        c = $urandom;
        c[2:0] = ($urandom_range(9) == 0) ? 3'($urandom) : 3'($urandom_range(4, 1));
        if ($urandom_range(3) != 0) c[7:5] = 3'd0;
        if ($urandom_range(3) != 0) c[11:8] = 4'($urandom_range(2));
        if ($urandom_range(3) != 0) c[16] = 1'b0;
        if ($urandom_range(2) != 0) c[22:20] = 3'($urandom_range(TB_CAP-1));
        cfg[i] = c & 32'h01ff_ffff;
        wr(16'(A_CFG0 + 4*i), cfg[i]);
      end
      c = $urandom; for (int p = 0; p < 4; p++) if ($urandom_range(2) != 0) c[5*p+4] = 1'b0;
      wr(A_PICFG, c & 32'h000f_ffff);
      wr(A_EN0, $urandom); wr(A_EN1, 32'(8'($urandom)));
      dma = $urandom_range(1);
      wr(A_DMA, dma ? (32'h0000_00c0 | $urandom_range(15)) : 32'd0);
      ctl = 5'b00001; ctl[1] = $urandom_range(1); ctl[4] = $urandom_range(1);
      wr(A_CTRL, {27'd0, ctl});
      run = 1'b1; rate = $urandom_range(3);
      fork
        while (run) begin
          @(negedge clk_tmr);
          for (int i = 0; i < TB_CAP; i++) if ($urandom_range(3 + 12 * rate) == 0) cap[i] = ~cap[i];
          if ($urandom_range(80) == 0) dbg_halt = ~dbg_halt;
        end
        begin
          for (int n = 0; n < 60; n++) begin
            k = $urandom_range(99); ch = $urandom_range(7);
            if (cap_req === 1'b1 && $urandom_range(2) != 0) serve_cap();
            else if (cmp_req === 1'b1 && $urandom_range(2) != 0) serve_cmp(wide);
            else if (k < 12) wrt(16'(A_CMP0 + 8*ch), pick(wide));
            else if (k < 20) wrt(16'(A_OW0 + 8*ch), pick(0));
            else if (k < 28) wrt(16'(A_TOUT0 + 8*ch), pick(0));
            else if (k < 34) wrt(A_PER, wide ? pick(1) : 64'($urandom_range(40)));
            else if (k < 37) wr(A_PSC, $urandom_range(3));
            else if (k < 40) wr(16'(A_CMP0 + 4*$urandom_range(15)), $urandom_range(30));   // half of a 64-bit value
            else if (k < 48) begin
              if ($urandom_range(3) == 0) ctl[1] = ~ctl[1];
              if ($urandom_range(3) == 0) ctl[2] = ~ctl[2];
              ctl[3] = $urandom_range(1); ctl[0] = ($urandom_range(5) != 0);
              wr(A_CTRL, {27'd0, ctl}); ctl[3] = 1'b0;
            end
            else if (k < 58) begin
              cfg[ch][24] = ~cfg[ch][24]; if ($urandom_range(3) == 0) cfg[ch][17:14] = 4'($urandom);
              wr(16'(A_CFG0 + 4*ch), cfg[ch]);
            end
            else if (k < 66) wr(A_RAW0, $urandom);
            else if (k < 70) wr(A_RAW1, 32'(8'($urandom)));
            else if (k < 78) begin rdc(A_PISTS); wr(A_PISTS, rd); end
            else if (k < 82) begin rdc(A_CNT); rdc(A_CNTH); end
            else if (k < 88) begin if (!dma) serve_cpu(); end
            else if (k < 90) begin wr(A_INJ0, 32'd1 << $urandom_range(31)); wr(A_INJ0, 32'd0); end
            else if (k < 92) begin wr(A_DMA, ($urandom_range(3) == 0) ? 32'h30 | dut.w_dma_cfg : 32'(dut.w_dma_cfg)); tclk(12); end
            else tclk($urandom_range(60));
          end
          run = 1'b0;
        end
      join
      // End a burst that is still open, then compare the final state.
      wr(A_CTRL, 32'd0); tclk(4);
      wr(A_DMA, 32'd0); tclk(4);
      if (cap_req === 1'b1) serve_cap();
      if (cmp_req === 1'b1) serve_cmp(wide);
      check_status($sformatf("in phase %0d", ph));
    end
  endtask

  // DMA protocol. Hypotheses: a wrong record is applied, a refused word moves the beat position, an
  // acknowledge without a request is not seen, a clear in some state leaves the group blocked.
  task automatic cmp_open(input int n);
    bit ok;
    wr(A_DMA, 32'h80 | ((n - 1) << 2)); wait_sig(1, 1'b1, 100, ok); chk(ok, "no compare request");
  endtask
  task automatic want_dperr(input bit x, input string msg);
    tclk(4); rdc(A_RAW1); chk(rd[3] == x, {"dperr ", msg}); wr(A_RAW1, 32'h8);
  endtask
  task automatic t_dma_rules();
    bit e, ok; logic [31:0] tag, bad [10]; logic [63:0] v, bv [10]; int hi;
    quiet(); wrt(A_PER, 64'd19); wrt(A_CMP0, 64'd5); wr(A_CFG0, 32'h3);
    wr(A_CTRL, 32'd1); tclk(30);
    count_high(0, 100, hi); chk(hi == 25, $sformatf("PWM high %0d, expected 25", hi));
    // Accesses without a burst and in the wrong direction
    for (int d = 0; d < 2; d++) begin
      apb(1'b0, A_CAPS, 32'd0); chk(err, "capture read without a burst");
      apb(1'b1, A_CAPS, 32'd1); chk(err, "write to the capture port");
      apb(1'b0, A_CMPS, 32'd0); chk(err, "read of the compare port");
      if (d == 0) begin apb(1'b1, A_CMPS, 32'd0); chk(err, "compare write without a burst"); end
      apb(1'b1, A_CMPS, 32'd0, 4'h7); chk(err, "compare write with a missing strobe");
      if (d == 0) cmp_open(1);
    end
    // The refused words did not move the beat position: this record is good.
    rec(32'h0, 64'd8, e); chk(!e, "record after refused words"); apb(1'b1, A_CMPS, 32'd0); chk(err, "word after the last record");
    rdc(A_RAW1); chk(rd[2], "mqovf for a word after the last record"); wr(A_RAW1, 32'h4);
    ack_cmp(); tclk(30); count_high(0, 100, hi); chk(hi == 40, $sformatf("PWM high %0d, expected 40", hi));
    want_dperr(1'b0, "after a good burst");
    // Wrong records: none may change a value, and each gives one error at the acknowledge.
    bad[0] = 32'(TB_OUT);       bv[0] = 64'd3;  bad[1] = 32'h18 | 32'(TB_OUT); bv[1] = 64'd3;
    bad[2] = 32'h09;            bv[2] = 64'd3;  bad[3] = 32'h0c;               bv[3] = 64'd3;
    bad[4] = 32'h11;            bv[4] = 64'd3;  bad[5] = 32'h10;               bv[5] = 64'h1_0000;
    bad[6] = 32'h20;            bv[6] = 64'd3;  bad[7] = 32'h8000_0008;        bv[7] = 64'd3;
    bad[8] = 32'h10;            bv[8] = 64'h8000_0000_0000_0000 >> (64 - TB_W); bad[9] = 32'h0000_0118; bv[9] = 64'd3;
    for (int i = 0; i < 10; i++) for (int pos = 0; pos < 2; pos++) begin
      if (i < 2 && TB_OUT == 8) begin bad[i] = 32'h20 + 32'(i); end
      wr(A_DMA, 32'h20); tclk(6); cmp_open(2);
      if (pos == 1) begin rec(32'h0, 64'd2, e); chk(!e, "good record next to a wrong one"); end
      rec(bad[i], bv[i], e);
      if (pos == 0) begin rec(32'h0, 64'd2, e); chk(!e, "good record next to a wrong one"); end
      want_dperr(1'b0, "before the acknowledge");
      ack_cmp(); want_dperr(1'b1, $sformatf("missing for tag %h value %h at place %0d", bad[i], bv[i], pos));
      tclk(30); count_high(0, 100, hi); chk(hi == 40, $sformatf("PWM high %0d after a wrong batch, expected 40", hi));
      chk(cmp_req === 1'b0, "request in the error state");
    end
    // Acknowledge before the burst is complete: after no record, half a record, one of two records
    for (int k = 0; k < 3; k++) begin
      wr(A_DMA, 32'h20); tclk(6); cmp_open(2);
      if (k == 1) apb(1'b1, A_CMPS, 32'd0);
      if (k == 2) rec(32'h0, 64'd2, e);
      ack_cmp(); want_dperr(1'b1, "missing for an early compare acknowledge");
      tclk(30); count_high(0, 100, hi); chk(hi == 40, "early acknowledge changed a value");
    end
    // Acknowledge without a request, both groups; with a clear in the same time no error is reported.
    wr(A_DMA, 32'h30); tclk(10); wr(A_DMA, 32'h0); tclk(4);
    want_dperr(1'b0, "after the clear");
    @(posedge clk_tmr) cmp_ack <= 1'b1; tclk(3); cmp_ack <= 1'b0; want_dperr(1'b1, "missing for a compare acknowledge without a request");
    @(posedge clk_tmr) cap_ack <= 1'b1; tclk(3); cap_ack <= 1'b0; want_dperr(1'b1, "missing for a capture acknowledge without a request");
    wr(A_DMA, 32'h80); tclk(10); chk(cmp_req === 1'b0, "request before the clear of an error");
    wr(A_DMA, 32'h30); tclk(10);
    // Capture burst of each length: early acknowledge, then the same with complete reads
    wr(A_CFG0, 32'h11); wrt(A_PER, 64'd400); tclk(30);
    for (int n = 1; n <= 4; n++) for (int m = 0; m < 3; m++) begin
      wr(A_DMA, 32'h40 | (n - 1));
      repeat (n) begin pin(0, ~cap[0]); tclk(5); end
      wait_sig(0, 1'b1, 60, ok); chk(ok, "no capture request");
      apb(1'b1, A_CAPS, 32'd5); chk(err, "write to an open capture burst");
      apb(1'b0, A_CMPS, 32'd5); chk(err, "read of the compare port in a capture burst");
      wr(A_CPOP, 32'd1);                      // software pop is ignored while DMA owns the queue
      if (m == 0) begin
        for (int i = 0; i < n; i++) begin cap_rec(tag, v, e); chk(!e, $sformatf("record %0d of %0d", i, n)); end
        apb(1'b0, A_CAPS, 32'd0); chk(err, "read after the last record");
        ack_cap(); want_dperr(1'b0, "after a good capture burst");
      end else begin
        if (m == 2) apb(1'b0, A_CAPS, 32'd0);  // only the tag of the first record
        ack_cap(); want_dperr(1'b1, "missing for an early capture acknowledge");
        chk(cap_req === 1'b0, "capture request in the error state");
        wr(A_DMA, 32'h50 | (n - 1)); tclk(20);
        rdc(A_DSTS); chk(rd == 32'd0, $sformatf("DMA status %h after the clear", rd));
      end
    end
    // Clear in every state of both groups, with the acknowledge low and held high
    for (int d = 0; d < 12; d++) begin
      wr(A_DMA, 32'hc0);
      fork
        begin tclk(d); wr(A_DMA, 32'h30 | ((d % 2 == 1) ? 32'hc0 : 32'h0)); apb(1'b0, A_CAPS, 32'd0); apb(1'b1, A_CMPS, 32'd0); end
        begin pin(0, ~cap[0]); tclk(6); cap_ack <= (d % 3 != 0) & cap_req; cmp_ack <= (d % 3 != 0) & cmp_req; tclk(8); cap_ack <= 1'b0; cmp_ack <= 1'b0; end
      join
      tclk(20); wr(A_DMA, 32'h30); tclk(20);
      rdc(A_DMA); chk(rd[5:4] == 2'd0, "clear does not finish");
      rdc(A_DSTS); chk(rd == 32'd0, $sformatf("DMA status %h after a clear at %0d", rd, d)); wr(A_RAW1, 32'hff);
    end
    cmp_open(1); rec(32'h08, 64'd29, e); chk(!e, "record after the clears"); ack_cmp(); want_dperr(1'b0, "after the clears");
    // Prescaler, PERIOD and compare in one batch; the last record of a target counts.
    wr(A_CTRL, 32'd0); wrt(A_PER, 64'd19); wrt(A_CMP0, 64'd5); wr(A_CFG0, 32'h3); wr(A_CTRL, 32'd1); wr(A_DMA, 32'h20); tclk(10);
    cmp_open(4); rec(32'h10, 64'd1, e); rec(32'h08, 64'd3, e); rec(32'h08, 64'd9, e); rec(32'h00, 64'd4, e); chk(!e, "PSLVERR in the mixed batch");
    ack_cmp(); tclk(80); count_high(0, 200, hi); chk(hi == 80, $sformatf("PWM high %0d after the mixed batch, expected 80", hi));
    quiet();
  endtask

  // Register map. Hypotheses: a write reaches a second register, a bit is lost, an access without a
  // register has an effect, a refused write changes the register.
  function automatic logic [31:0] reg_mask(input int i);
    logic [31:0] m;
    case (i)
      0: m = 32'h0000_0016;               // enable stays 0, load clears itself
      3: m = 32'h0000_ffff;
      4: m = 32'h0000_000f;               // enables stay 0, clears end by themselves
      5, 6, 7, 8, 9, 10, 11, 12: m = 32'h01ff_ffff;
      31, 32: m = 32'h0000_00ff;
      49: m = 32'h000f_ffff;
      default: m = 32'hffff_ffff;
    endcase
    if (TB_ASIL != 0 && no_reg(i)) m = 32'd0;
    reg_mask = m;
  endfunction
  task automatic t_regs();
    int sd;
    logic [31:0] x [66]; logic [31:0] v; int j;
    quiet(); sd = 77; void'($urandom(sd));
    for (int r = 0; r < 8; r++) begin
      for (int i = 0; i < 66; i++) begin
        v = (r == 0) ? 32'hffff_ffff : (r == 1) ? 32'd0 : (r == 2) ? 32'haaaa_aaaa : (r == 3) ? 32'h5555_5555 : $urandom;
        if (i == 0) v &= 32'h0000_0016; if (i == 4) v &= 32'h0000_000f;
        x[i] = v & reg_mask(i); wr(cfg_addr(i), v);
      end
      for (int i = 0; i < 66; i++) begin rdc(cfg_addr(i)); chk(rd == x[i], $sformatf("register %0d reads %h, expected %h", i, rd, x[i])); end
      // Refused and unmapped writes
      for (int i = 0; i < 66; i++) begin
        pprot = 3'($urandom);                  // PPROT is ignored
        apb(1'b1, cfg_addr(i), ~x[i], 4'(14 - i % 15)); chk(err, "write with a missing strobe");
        apb(1'b1, cfg_addr(i) | 16'(1 + i % 3), ~x[i]); chk(err, "write to an unaligned address");
        apb(1'b1, cfg_addr(i) ^ (16'h0200 << ((i + 1) % 7)), ~x[i]); chk(!err, "write to an unmapped address");
        apb(1'b0, cfg_addr(i) ^ (16'h0200 << ((i + 1) % 7)), 32'd0); chk(!err && rd == 32'd0, "read of an unmapped address");
        apb(1'b0, cfg_addr(i) | 16'(1 + i % 3), 32'd0); chk(err, "read of an unaligned address");
      end
      // Without the safety mechanisms the safety registers read 0 and a write has no effect.
      if (TB_ASIL == 0) for (int a = 16'h0190; a <= 16'h01ac; a += 4) begin
        wr(16'(a), $urandom); chk(!err, "write to an absent safety register"); rdc(16'(a)); chk(rd == 32'd0, $sformatf("absent safety register %h reads %h", a, rd));
      end
      for (int i = 0; i < 66; i++) begin rdc(cfg_addr(i)); chk(rd == x[i], $sformatf("register %0d changed by a refused write", i)); end
      // One write changes one register only.
      j = (r * 17 + 5) % 66; if (j == 0 || j == 4) j = 1;
      x[j] = $urandom & reg_mask(j); wr(cfg_addr(j), x[j]);
      for (int i = 0; i < 66; i++) begin rdc(cfg_addr(i)); chk(rd == x[i], $sformatf("register %0d changed by a write to %0d", i, j)); end
      // Read-only registers ignore writes.
      for (int a = 16'h0078; a <= 16'h0088; a += 4) begin rdc(16'(a)); v = rd; wr(16'(a), ~v); rdc(16'(a)); chk(rd == v, "write to a read-only register"); end
      wr(A_INJ0, 32'd0); x[30] = 32'd0; wr(A_INJ1, 32'd0); x[32] = 32'd0;
    end
    for (int i = 0; i < 66; i++) wr(cfg_addr(i), 32'd0);
    pprot = 3'b000; wr(A_RAW0, 32'hffff_ffff); wr(A_RAW1, 32'hff); quiet();
  endtask

  // Each interrupt flag alone. Hypotheses: an enable bit acts on another cause, a clear removes a
  // neighbour, a flag is lost when it is cleared in the clock of its event.
  task automatic t_irq();
    logic [31:0] raw0, raw1;
    quiet(); wr(A_RAW0, 32'hffff_ffff); wr(A_RAW1, 32'hff); wr(A_EN0, 32'd0); wr(A_EN1, 32'd0); tclk(4);
    for (int b = 0; b < 40; b++) begin
      wr((b < 32) ? A_INJ0 : A_INJ1, 32'd1 << (b % 32)); wr((b < 32) ? A_INJ0 : A_INJ1, 32'd0); tclk(4);
      rdc(A_RAW0); raw0 = rd; rdc(A_RAW1); raw1 = rd;
      chk({raw1[7:0], raw0} == 40'd1 << b, $sformatf("raw flags %h for cause %0d", {raw1[7:0], raw0}, b));
      chk(irq === 1'b0, "interrupt while masked");
      wr(A_EN0, ~(32'(40'd1 << b))); wr(A_EN1, 32'(8'(~(40'(40'd1 << b) >> 32)))); tclk(4);
      chk(irq === 1'b0, $sformatf("interrupt %0d with only the other enables", b));
      wr(A_EN0, 32'(40'd1 << b)); wr(A_EN1, 32'(8'(40'(40'd1 << b) >> 32))); tclk(4);
      chk(irq === 1'b1, $sformatf("no interrupt for cause %0d", b));
      rdc(A_STS0); chk(rd == raw0, "status 0"); rdc(A_STS1); chk(rd == raw1, "status 1");
      wr(A_RAW0, ~raw0); wr(A_RAW1, 32'(8'(~raw1))); tclk(4); chk(irq === 1'b1, "clear of the other causes removed this one");
      wr(A_RAW0, raw0); wr(A_RAW1, raw1); tclk(4); chk(irq === 1'b0, "cause not cleared");
      wr(A_EN0, 32'd0); wr(A_EN1, 32'd0);
    end
    // PERIOD 0 without a prescaler gives an update in every clock, so each clear meets an event.
    wrt(A_PER, 64'd0); wr(A_PSC, 32'd0); wr(A_CTRL, 32'd1); tclk(6);
    for (int i = 0; i < 4; i++) begin wr(A_RAW1, 32'h1); rdc(A_RAW1); chk(rd[0], "update flag lost by a clear in the same clock"); end
    wr(A_CTRL, 32'd0); tclk(4); wr(A_RAW1, 32'h1); rdc(A_RAW1); chk(!rd[0], "update flag of a stopped timer");
    quiet();
  endtask

  // Input filter: for each divider and each sample count, a level that is one sample too short is
  // rejected and one with enough samples is accepted, on every input.
  task automatic t_filter();
    int ch, len, n_ev;
    quiet(); wrt(A_PER, 64'h0000_0000_ffff_ffff);
    for (int d = 0; d < 8; d++) for (int n = 0; n < 16; n++) if (d != 5 || n % 5 == 0) begin
      ch = (d + n) % TB_CAP; len = (n + 1) * ((d < 6) ? (1 << d) : 1);
      wr(A_CTRL, 32'd0); wr(16'(A_CFG0 + 4*ch), 32'h11 | (d << 5) | (n << 8)); wr(A_CTRL, 32'd1);
      tclk(4); wr(A_RAW0, 32'hff);
      for (int lvl = 1; lvl >= 0; lvl--) begin
        if (len > ((d < 6) ? (1 << d) : 1)) begin
          pin(ch, bit'(lvl)); repeat (len - ((d < 6) ? (1 << d) : 1)) @(negedge clk_tmr); cap[ch] = bit'(1 - lvl);
          tclk(len + 40); rdc(A_RAW0); chk(rd[7:0] == 8'd0, $sformatf("short level accepted: divider %0d, samples %0d, level %0d", d, n + 1, lvl));
        end
        pin(ch, bit'(lvl)); repeat (len) @(negedge clk_tmr);
        if (d % 2 == 0) begin tclk(6); end else begin tclk(40); end
        rdc(A_RAW0); chk(rd[7:0] == 8'(1 << ch), $sformatf("level not accepted: divider %0d, samples %0d, level %0d", d, n + 1, lvl));
        wr(A_RAW0, 32'hff);
      end
      wr(16'(A_CFG0 + 4*ch), 32'd0);
    end
    quiet();
  endtask

  // Long intervals. The elapsed count of an interval is placed close to its end in the design and in
  // the model, because a real wait would take 2^32 clocks or more. Hypotheses: a carry stops at a
  // word boundary, the end is missed for a long value, the PWM-input count wraps instead of stopping.
  event go_opm, go_tout, go_pel; int at_i = 0; logic [63:0] at_v = '0;
  for (genvar g = 0; g < 8; g++) begin : gen_place
    logic [TB_W-1:0] v;
    always @(go_opm) if (at_i == g) begin
      v = at_v[TB_W-1:0];
      force dut.u_core.gen_channel[g].u_channel.reg_opm_elapsed = v; #0.2; release dut.u_core.gen_channel[g].u_channel.reg_opm_elapsed;
`ifdef TB_ASIL_B
      repeat (2) @(posedge clk_tmr); #0.4;
      force dut.gen_safety.u_dcls_core.u_core_copy.gen_channel[g].u_channel.reg_opm_elapsed = v; #0.2;
      release dut.gen_safety.u_dcls_core.u_core_copy.gen_channel[g].u_channel.reg_opm_elapsed;
`endif
    end
    logic [TB_W-1:0] w;
    always @(go_tout) if (at_i == g) begin
      w = at_v[TB_W-1:0];
      force dut.u_core.gen_channel[g].u_channel.reg_timeout_elapsed = w; #0.2; release dut.u_core.gen_channel[g].u_channel.reg_timeout_elapsed;
`ifdef TB_ASIL_B
      repeat (2) @(posedge clk_tmr); #0.4;
      force dut.gen_safety.u_dcls_core.u_core_copy.gen_channel[g].u_channel.reg_timeout_elapsed = w; #0.2;
      release dut.gen_safety.u_dcls_core.u_core_copy.gen_channel[g].u_channel.reg_timeout_elapsed;
`endif
    end
  end
  for (genvar g = 0; g < 4; g++) begin : gen_place_pair
    logic [TB_W-1:0] v;
    always @(go_pel) if (at_i == g) begin
      v = at_v[TB_W-1:0];
      force dut.u_core.gen_pwm_input[g].u_pwm_input.reg_elapsed = v; #0.2; release dut.u_core.gen_pwm_input[g].u_pwm_input.reg_elapsed;
`ifdef TB_ASIL_B
      repeat (2) @(posedge clk_tmr); #0.4;
      force dut.gen_safety.u_dcls_core.u_core_copy.gen_pwm_input[g].u_pwm_input.reg_elapsed = v; #0.2;
      release dut.gen_safety.u_dcls_core.u_core_copy.gen_pwm_input[g].u_pwm_input.reg_elapsed;
`endif
    end
  end
  // kind 0 one-pulse, 1 timeout, 2 PWM input
  task automatic place(input int kind, input int i, input logic [63:0] v);
    @(posedge clk_tmr); #0.4; at_i = i; at_v = v;
    case (kind)
      0: begin u_model.oleft[i] = TB_W'(((u_model.ost[i] == 1) ? 64'(u_model.sh_act[1+i]) : 64'(u_model.owid[i])) - v); ->go_opm; end
      1: begin u_model.tleft[i] = TB_W'(64'(u_model.sh_new[17+i]) - v); ->go_tout; end
      default: begin u_model.pel[i] = TB_W'(v); ->go_pel; end
    endcase
    #0.3;
  endtask
  task automatic t_long();
    int sd;
    logic [63:0] d, w, t, top; int i, k, src, hi; bit ok;
    top = (TB_W == 64) ? '1 : 64'h0000_0000_ffff_ffff;
    sd = 4242; void'($urandom(sd));
    for (int r = 0; r < 40; r++) begin
      quiet(); wr(A_PICFG, 32'd0);
      i = r % LP_N; src = r % TB_CAP;
      // One pulse with a long delay and a long width
      d = (r == 0) ? top : (r == 1) ? 64'h0000_0000_ffff_ffff : (r == 2 && TB_W == 64) ? 64'h0000_0001_0000_0000 : (pick(1) & top) | 64'd64;
      w = (r == 0) ? top : (pick(1) & top) | 64'd64;
      wrt(A_PER, 64'($urandom_range(50))); wrt(16'(A_CMP0 + 8*i), d); wrt(16'(A_OW0 + 8*i), w);
      wr(16'(A_CFG0 + 4*i), 32'h14 | (src << 20)); wr(A_CTRL, 32'd1); tclk(6);
      pin(src, ~cap[src]); tclk(8);
      rdc(A_OPM); chk(rd[i], "one-pulse not busy in a long delay");
      place(0, i, $urandom_range(1) ? d - 64'd24 : (({$urandom, $urandom} & top) % (d - 64'd24)));
      if (u_model.oleft[i] > 24) begin tclk(4); place(0, i, d - 64'd12); end
      tclk(30);
      if (i < TB_OUT) chk(tch[i] === 1'b1, $sformatf("pulse did not start after a delay of %h", d));
      place(0, i, $urandom_range(1) ? w - 64'd24 : (({$urandom, $urandom} & top) % (w - 64'd24)));
      if (u_model.oleft[i] > 24) begin tclk(4); place(0, i, w - 64'd12); end
      tclk(30);
      if (i < TB_OUT) chk(tch[i] === 1'b0, $sformatf("pulse did not end after a width of %h", w));
      rdc(A_OPM); chk(!rd[i], "one-pulse busy after a long pulse"); wr(16'(A_CFG0 + 4*i), 32'd0);
      // Timeout with a long threshold
      i = src; t = (r == 0) ? top : (pick(1) & top) | 64'd64;
      wr(A_CTRL, 32'd0); wrt(16'(A_TOUT0 + 8*i), t); wr(16'(A_CFG0 + 4*i), 32'h0004_0011); wr(A_RAW0, 32'hffff_ffff); wr(A_CTRL, 32'd1); tclk(6);
      place(1, i, ({$urandom, $urandom} & top) % (t - 64'd30)); tclk(4);
      place(1, i, t - 64'd30); rdc(A_RAW0); chk(!rd[24+i], $sformatf("timeout of %h is early", t)); tclk(36);
      rdc(A_RAW0); chk(rd[24+i], $sformatf("no timeout after %h", t)); wr(16'(A_CFG0 + 4*i), 32'd0);
      // PWM input with a long period; the count stops at all ones.
      k = r % (LP_N / 2 == 0 ? 1 : LP_N / 2);
      if (LP_N >= 2) begin
        wr(A_CTRL, 32'd0); pin(src, 1'b0); tclk(6); wr(A_PISTS, 32'hff);
        wr(A_PICFG, (32'h10 | src) << (5*k)); wr(A_CTRL, 32'd1); tclk(4);
        w = {$urandom, $urandom} & top & ~64'hff; t = (r % 4 == 0) ? top - 64'd20 : w | ({$urandom, $urandom} & top); if (t > top - 64'd200 && r % 4 != 0) t = top - 64'd200;
        pin(src, 1'b1); tclk(8); place(2, k, w); tclk(5); pin(src, 1'b0); tclk(8); place(2, k, t); tclk(60); pin(src, 1'b1); tclk(8);
        rdc(A_PISTS); chk(rd[k], "no result for a long period");
        rdc(16'(A_P0PER + 16*k)); hi = rd; if (TB_W == 64) rdc(16'(A_P0PER + 16*k + 4));
        chk({(TB_W == 64) ? rd : 32'd0, 32'(hi)} >= t && (r % 4 != 0 || {(TB_W == 64) ? rd : 32'd0, 32'(hi)} == top), $sformatf("long period %h, expected at least %h", hi, t));
        wr(A_PISTS, 32'hff); wr(A_CTRL, 32'd0); wr(A_PICFG, 32'd0);
      end
    end
    quiet();
  endtask

  // Count at its limits: down from a large PERIOD, turn to up, back over the word boundary, wrap at
  // the largest PERIOD. All channels capture there, so every storage bit carries a large value.
  task automatic t_wide_count();
    int sd;
    logic [63:0] p, top; int hi;
    top = (TB_W == 64) ? '1 : 64'h0000_0000_ffff_ffff;
    sd = 99; void'($urandom(sd));
    for (int r = 0; r < 24; r++) begin
      quiet();
      case (r)
        0, 1: p = top;
        2: p = (64'h0000_0001_0000_0004) & top;
        3: p = 64'h0000_0000_8000_0003;
        default: p = {$urandom, $urandom} & top;
      endcase
      if (r % 5 == 4) p = ~p & top;
      wrt(A_PER, p); wr(A_PSC, 32'd0);
      for (int i = 0; i < 8; i++) begin wrt(16'(A_CMP0 + 8*i), (p - 64'(2 * i)) & top); wr(16'(A_CFG0 + 4*i), (i < TB_CAP && r % 3 != 0) ? 32'h11 : (r % 2 == 0) ? 32'h3 : 32'h2002); end
      wr(A_DMA, (r % 2 == 1) ? 32'h43 : 32'd0);
      wr(A_CTRL, 32'd3); tclk(12);
      for (int e = 0; e < 5; e++) begin @(negedge clk_tmr); for (int i = 0; i < TB_CAP; i++) cap[i] = ~cap[i]; tclk(7); end
      rdc(A_CNT); hi = rd; rdc(A_CNTH);
      chk(p - {(TB_W == 64) ? rd : 32'd0, 32'(hi)} < 64'd120, $sformatf("count %h_%h while counting down from %h", rd, hi, p));
      wr(A_CTRL, 32'd1);                        // up from here to PERIOD: ends with one update
      wr(A_RAW1, 32'h1); tclk(200); rdc(A_RAW1); chk(rd[0], $sformatf("no update at PERIOD %h", p));
      rdc(A_CNT); chk(rd < 32'd400, "count did not restart at 0 after the largest value"); rdc(A_CNTH); chk(rd == 32'd0, "high count after the restart");
      for (int g = 0; g < 9; g++) begin
        if (r % 2 == 1) begin if (cap_req === 1'b1) serve_cap(); tclk(12); end
        else begin serve_cpu(); tclk(6); end
      end
      wr(A_CTRL, 32'd0); check_status($sformatf("for PERIOD %h", p));
    end
    quiet();
  endtask

  // Corner cases that random settings do not reach. Hypotheses: a reserved tag bit is ignored, the
  // prescaler loses its upper bits, a result that comes in the clock of its clear is lost, a clear
  // while the acknowledge is still high blocks the group, a value bit has no path to its active copy,
  // a carry stops below the bit that ends an interval,
  // a value written in the clock of an update is lost.
  task automatic t_corner();
    localparam logic [63:0] P5 = 64'h5555_5555_5555_5555, PA = 64'haaaa_aaaa_aaaa_aaaa;
    logic [63:0] top, w, t, per, wid, v; logic [31:0] tag; int k, n; bit e, ok, some;
    top = (TB_W == 64) ? '1 : 64'h0000_0000_ffff_ffff;
    // A record with any reserved tag bit is refused as a whole.
    quiet(); wrt(A_PER, 64'd19); wrt(A_CMP0, 64'd5); wr(A_CFG0, 32'h3); wr(A_CTRL, 32'd1); wr(A_RAW1, 32'hff);
    for (int b = 5; b < 32; b++) begin
      cmp_open(1); rec(32'h08 | (32'd1 << b), 64'd29, e); ack_cmp();
      want_dperr(1'b1, $sformatf("missing for reserved tag bit %0d", b));
      wr(A_DMA, 32'h20); tclk(8);
    end
    tclk(30); count_high(0, 100, n); chk(n == 25, $sformatf("PWM high %0d after refused tags, expected 25", n));
    // Both values of each bit pass from the stream to each compare register and pulse width.
    for (int r = 0; r < 3; r++) for (int kind = 0; kind < 2; kind++) for (int c = 0; c < TB_OUT; c += 4) begin
      n = (TB_OUT - c > 4) ? 4 : TB_OUT - c; cmp_open(n);
      for (int i = 0; i < n; i++) begin rec(32'(kind * 24 + c + i), (((r + i) % 2 == 0) ? P5 : PA) & top, e); chk(!e, "PSLVERR on a pattern record"); end
      ack_cmp(); tclk(30);
      // The next burst can have another length: the group is off and clear before the record count changes.
      wr(A_DMA, 32'h20); tclk(8); rdc(A_RAW1); chk(!rd[3], "DMA error in the pattern bursts");
    end
    // Longest prescaler: one count step in 65536 clocks.
    quiet(); wrt(A_PER, 64'd5); wr(A_PSC, 32'h0000_ffff); wr(A_CTRL, 32'd1);
    tclk(65480); rdc(A_CNT); chk(rd == 32'd0, "count before the end of the longest prescaler");
    tclk(120);   rdc(A_CNT); chk(rd == 32'd1, $sformatf("count %0d after one step of the longest prescaler", rd));
    quiet(); wr(A_PSC, 32'd0);
    // End values that are a power of two: the last step carries through all lower bits.
    // With two clocks or bus codes an access takes longer than a short third step: the sweep starts higher.
    for (int b = (TB_ASYNC != 0 || TB_ASIL != 0) ? 6 : 4; b < 13; b++) begin
      wr(A_CTRL, 32'd0); wr(A_PSC, 32'd1 << b); wr(A_CTRL, 32'd1); tclk((9 << b) / 4 + 12); rdc(A_CNT);
      chk(rd == 32'd2, $sformatf("count %0d after two steps of prescaler %0d", rd, 1 << b));
    end
    wr(A_CTRL, 32'd0); wr(A_PSC, 32'd0);
    for (int b = 6; b < TB_W; b++) begin
      v = 64'd1 << b; wr(A_CTRL, 32'd0); wrt(A_PER, v); wrt(A_CMP0, 64'd0); wrt(A_OW0, v); wrt(A_TOUT0, v); wr(A_CFG0, 32'h0004_0014);
      wr(A_CTRL, 32'd3); tclk(6); wr(A_CTRL, 32'd1); wr(A_RAW1, 32'h1);        // down for some steps, then up to PERIOD
      tclk(60); rdc(A_RAW1); chk(rd[0], $sformatf("no update at PERIOD 2^%0d", b));
      pin(0, ~cap[0]); tclk(8); chk(tch[0] === 1'b1, "pulse did not start");
      place(0, 0, v - 64'd24); tclk(30); chk(tch[0] === 1'b0, $sformatf("pulse of 2^%0d did not end", b));
      wr(A_CFG0, 32'h0004_0011); wr(A_RAW0, 32'hffff_ffff); pin(0, ~cap[0]); tclk(8);
      place(1, 0, v - 64'd40); rdc(A_RAW0); chk(!rd[24], $sformatf("timeout of 2^%0d is early", b));
      tclk(46); rdc(A_RAW0); chk(rd[24], $sformatf("no timeout after 2^%0d", b)); wr(A_CFG0, 32'd0);
    end
    quiet();
    // Patterns in the values that become active at a start, an update, an accepted trigger or an edge
    for (int r = 0; r < 8; r++) begin
      wr(A_CTRL, 32'd0); wrt(A_PER, 64'd6);
      for (int i = 0; i < 8; i++) begin
        v = (r / 2 == 3) ? 64'd0 : ((r / 2 + i) % 2 == 0) ? P5 & top : PA & top;
        wrt(16'(A_CMP0 + 8*i), (i % 2 == r % 2) ? 64'd0 : v); wrt(16'(A_TOUT0 + 8*i), v); wrt(16'(A_OW0 + 8*i), v);
        wr(16'(A_CFG0 + 4*i), (i % 2 == r % 2) ? 32'h34 | ((i % TB_CAP) << 20) : (i < TB_CAP) ? 32'h000c_0031 : 32'h0000_0003);
      end
      wr(A_CTRL, 32'd1); tclk(8);
      for (int m = 0; m < 2; m++) begin @(negedge clk_tmr); for (int i = 0; i < TB_CAP; i++) cap[i] = ~cap[i]; tclk(16); end
      for (int i = 0; i < 8; i++) wr(16'(A_CFG0 + 4*i), 32'd0);
    end
    quiet();
    // Two writes of one value, the second at each distance from the update that applies the first:
    // the last value wins, also when it comes in the clock of the update.
    wrt(A_PER, 64'd39); wrt(A_CMP0, 64'd5); wr(A_CFG0, 32'h3); wr(A_CTRL, 32'd1);
    for (int d = 0; d < 44; d++) begin
      do @(posedge clk_tmr); while (u_model.cnt != 0);
      wrt(A_CMP0, 64'd10); tclk(d); wrt(A_CMP0, 64'(20 + d % 2)); tclk(90);
      count_high(0, 80, n); chk(n == 2 * (20 + d % 2), $sformatf("PWM high %0d, expected %0d: second write %0d clocks after the first", n, 2 * (20 + d % 2), d));
    end
    quiet();
    // PWM input: patterns in period and width, for each pair
    for (k = 0; k < LP_N / 2; k++) begin
      wr(A_CTRL, 32'd0); pin(k % TB_CAP, 1'b0); tclk(6); wr(A_PISTS, 32'hff);
      wr(A_PICFG, (32'h10 | (k % TB_CAP)) << (5*k)); wr(A_CTRL, 32'd1); tclk(4);
      pin(k % TB_CAP, 1'b1); tclk(8);
      for (int r = 0; r < 5; r++) begin
        w = ((r % 2 == 0) ? P5 : (r == 1) ? PA >> 2 : PA) & top & ~64'hff;
        t = ((r % 2 == 0) ? PA : (r == 1) ? P5 : 64'hd555_5555_5555_5555 >> (64 - TB_W)) & top & ~64'hff;
        if (r < 4) begin w |= (r % 2 == 0) ? 64'h40 : 64'h80; t |= (r % 2 == 0) ? 64'h80 : 64'h40; end else begin w = 64'd64; t = 64'd256; end
        place(2, k, w); tclk(5); pin(k % TB_CAP, 1'b0); tclk(8);
        place(2, k, t); tclk(5); pin(k % TB_CAP, 1'b1); tclk(8);
        rdc(A_PISTS); chk(rd[k], $sformatf("no result of pair %0d", k)); wr(A_PISTS, rd);
        rdc(16'(A_P0PER + 16*k)); per[31:0] = rd; rdc(16'(A_P0PER + 16*k + 4)); per[63:32] = rd;
        rdc(16'(A_P0PER + 16*k + 8)); wid[31:0] = rd; rdc(16'(A_P0PER + 16*k + 12)); wid[63:32] = rd;
        chk(per >= t && per < t + 64'd24, $sformatf("period %h of pair %0d, expected from %h", per, k, t));
        chk(wid >= w && wid < w + 64'd24, $sformatf("width %h of pair %0d, expected from %h", wid, k, w));
      end
      // The clear of the old result at each clock around the start edge that brings the next one: the
      // new result is taken or reported as overrun, and is never lost.
      for (int d = 0; d < 16; d++) begin
        wr(A_PISTS, 32'hff); pin(k % TB_CAP, 1'b0); tclk(9); pin(k % TB_CAP, 1'b1); tclk(9);
        rdc(A_PISTS); chk(rd[k], "no result before the clear"); pin(k % TB_CAP, 1'b0); tclk(14 + d);
        fork
          wr(A_PISTS, 32'd1 << k);
          begin repeat (d + 1) @(negedge clk_tmr); cap[k % TB_CAP] = 1'b1; end
        join
        tclk(9); rdc(A_PISTS); chk(rd[k] | rd[4+k], $sformatf("result lost by a clear at distance %0d", d));
      end
      wr(A_PICFG, 32'd0);
    end
    // Clear while the acknowledge of a finished burst is still high, both groups
    quiet(); wrt(A_PER, 64'd400); wr(A_CFG0, 32'h31); wr(A_CTRL, 32'd1);
    for (int g = 0; g < 2; g++) begin
      if (g == 0) begin
        wr(A_DMA, 32'h40); pin(0, ~cap[0]); wait_sig(0, 1'b1, 60, ok); chk(ok, "no capture request");
        cap_rec(tag, v, e); chk(!e, "record before the held acknowledge"); @(negedge clk_tmr) cap_ack = 1'b1;
      end else begin
        cmp_open(1); rec(32'h08, 64'd399, e); chk(!e, "batch record before the held acknowledge"); @(negedge clk_tmr) cmp_ack = 1'b1;
      end
      wait_sig(g, 1'b0, 20, ok); chk(ok, "request stays high after the acknowledge");
      wr(A_DMA, (g == 0) ? 32'h10 : 32'h20); tclk(20);
      rdc(A_DMA); chk(rd[5:4] == 2'd0, "clear does not finish while the acknowledge is high"); @(negedge clk_tmr) begin cap_ack = 1'b0; cmp_ack = 1'b0; end
      tclk(20); wr(A_DMA, 32'h30); tclk(20); rdc(A_DSTS); chk(rd == 32'd0, $sformatf("DMA status %h after a clear with a held acknowledge", rd)); wr(A_RAW1, 32'hff);
    end
    wr(A_DMA, 32'h40); pin(0, ~cap[0]); wait_sig(0, 1'b1, 60, ok); chk(ok, "no capture request after the clears"); serve_cap();
    cmp_open(1); serve_cmp(0); want_dperr(1'b0, "after the clears");
    quiet();
  endtask

  // Stream accesses at each distance from the events of the timer side, with a slow, the usual and a
  // fast APB clock (one clock ratio with a common clock). Hypotheses: a beat that arrives while the
  // reserved records are copied gives old data, a beat during a clear is taken into the next burst.
  task automatic t_ratio();
    logic [31:0] tag; logic [63:0] v, v0; bit e, done, open, lv; int n_err, n_ok, n_clr, nr;
    n_err = 0; n_ok = 0; n_clr = 0;
    for (int c = 0; c < ((TB_ASYNC != 0) ? 3 : 1); c++) begin
      quiet(); @(negedge clk_apb) h_apb = (c == 0) ? 5.0 : (c == 1) ? 0.7 : 17.3; repeat (4) @(posedge clk_apb);
      // A stream port in the wrong direction is refused
      apb(1'b1, A_CAPS, 32'd0); chk(err, "write to the capture port"); apb(1'b0, A_CMPS, 32'd0); chk(err, "read of the compare port");
      // An APB reset inside a stream beat is outside the rules for the SoC (DEC-063), but the bridge must
      // recover: the next beat waits for the open handshake and then gets an answer of its own.
      if (TB_ASYNC != 0) for (int k = 0; k < 6; k++) begin
        @(posedge clk_apb); psel <= 1'b1; penable <= 1'b0; pwrite <= 1'b0; paddr <= A_CAPS;
        @(posedge clk_apb); penable <= 1'b1;
        repeat (k + 1) @(posedge clk_apb);
        rst_n_apb = 1'b0; psel <= 1'b0; penable <= 1'b0;
        repeat (3) @(negedge clk_apb); rst_n_apb = 1'b1;
        repeat (4) @(posedge clk_apb);
        apb(1'b0, A_CAPS, 32'd0); chk(err, "beat after an APB reset inside a beat");
        wrt(A_PER, 64'd77); rdc(A_PER); chk(rd == 32'd77, "register access after an APB reset inside a beat");
        apb(1'b1, A_CMPS, 32'h08); chk(err, "compare beat without a request"); tclk(10);
      end
      wrt(A_PER, 64'h0000_0000_ffff_fff0); wr(A_CFG0, 32'h31); wr(A_CTRL, 32'd1); wr(A_RAW1, 32'hff);
      for (int d = 0; d < 40; d++) begin
        // A read that arrives before, during and after the copy of the reserved records (1 or 4)
        nr = (d >= 20) ? 4 : 1; lv = ~cap[0]; wr(A_DMA, 32'h40 | (nr - 1)); tclk(4);
        for (int k = 1; k < nr; k++) begin @(negedge clk_tmr); cap[0] = ~cap[0]; tclk(4); end
        tclk(16);
        fork
          begin tclk(d % 20 + 1); open = cap_req; apb(1'b0, A_CAPS, 32'd0); e = err; tag = rd; end
          begin @(negedge clk_tmr); cap[0] = ~cap[0]; end
        join
        v0 = 64'(u_model.cnt);
        if (open) chk(!e, $sformatf("read refused although the request is high, distance %0d", d));
        if (e) begin n_err++; wait_sig(0, 1'b1, 60, done); chk(done, "no capture request"); cap_rec(tag, v, e); chk(!e, "record after an early read"); end
        else begin
          n_ok++; v = '0; apb(1'b0, A_CAPS, 32'd0); chk(!err, "value after a read that waited"); v[31:0] = rd;
          if (TB_W == 64) begin apb(1'b0, A_CAPS, 32'd0); chk(!err, "high value after a read that waited"); v[63:32] = rd; end
        end
        // The model compares every word of the record; here: bits 4:3 are 00 for a rising and 01 for a falling edge.
        chk(tag == (lv ? 32'h0 : 32'h8), $sformatf("tag %h at distance %0d", tag, d));
        chk(v <= v0 + 64'd40 && v + 64'd300 > v0, $sformatf("timestamp %h, count %h at distance %0d", v, v0, d));
        for (int k = 1; k < nr; k++) begin
          cap_rec(tag, v, e); chk(!e && tag == ((lv ^ k[0]) ? 32'h0 : 32'h8), $sformatf("record %0d of the burst, tag %h", k, tag));
        end
        ack_cap();
        // Stream beats right behind a clear of one group: refused, or taken by a burst that is open
        wr(A_DMA, 32'h80 | ((d % 2 == 0) ? 32'h20 : 32'h10));
        apb(1'b1, A_CMPS, 32'h08); if (err) n_clr++;
        apb(1'b0, A_CAPS, 32'd0); chk(err, "capture beat without a record");
        wr(A_DMA, 32'h30); tclk(30); rdc(A_DSTS); chk(rd == 32'd0, "DMA status after the clear");
        wr(A_DMA, 32'h80); wait_sig(1, 1'b1, 60, done); chk(done, "no compare request after the clear");
        rec(32'h08, 64'h0000_0000_ffff_fff0, e); chk(!e, "record after the clear"); ack_cmp();
        rdc(A_RAW1); chk(!rd[3], $sformatf("error of a good burst after the clear, distance %0d", d)); wr(A_RAW1, 32'hff);
        // A compare burst is open while the capture group is cleared: each word is taken or refused,
        // and a refused word is sent again. The record must arrive complete.
        wr(A_CTRL, 32'd0); wr(A_DMA, 32'h30); tclk(20); wr(A_CTRL, 32'd1); wr(A_RAW1, 32'hff);
        wr(A_DMA, 32'h80); wait_sig(1, 1'b1, 60, done); chk(done, "no compare request before the clear");
        if (d % 4 > 1) begin apb(1'b1, A_CMPS, 32'h08); chk(!err, "tag of an open burst"); end
        wr(A_DMA, 32'h90); tclk(d / 4);
        for (int w = (d % 4 > 1) ? 1 : 0; w < 1 + TB_W / 32; w++) for (int k = 0; k < 40; k++) begin
          apb(1'b1, A_CMPS, (w == 0) ? 32'h08 : (w == 1) ? 32'hffff_ff00 + d : 32'd0);
          if (!err) break; n_clr++;
        end
        chk(!err, "word refused after the clear of the other group"); ack_cmp(); tclk(8); rdc(A_RAW1);
        chk(!rd[3], $sformatf("record lost a word in a clear of the other group, distance %0d", d));
        wr(A_CTRL, 32'd0); tclk(4); wr(A_CTRL, 32'd1); wr(A_DMA, 32'h30); tclk(20); wr(A_RAW1, 32'hff);
      end
      $display("  INFO APB half period %0.1f ns: %0d early reads refused, %0d reads with data, %0d beats refused in a clear", h_apb, n_err, n_ok, n_clr);
      chk(n_err > 0 && n_ok > 0, "the sweep does not cross the start of the burst");
    end
    quiet(); @(negedge clk_apb) h_apb = 5.0; repeat (4) @(posedge clk_apb);
    t_req_edge();
  endtask

  // The first clock of a compare request. Hypotheses: a word that arrives in this clock gets an answer
  // without an error but is lost; a record count that is written on the same edge gives a burst whose
  // length differs from the batch.
  task automatic t_req_edge();
    bit e, done; int f0, g0, n_len [3];
    f0 = u_model.n_first; g0 = u_model.n_cfgedge; n_len = '{default: 0};
    wrt(A_PER, 64'h0000_0000_ffff_fff0);
    for (int c = 0; c < 2; c++) for (int k = 0; k < 10; k++) begin
      quiet(); wr(A_RAW1, 32'hff); wr(A_CTRL, 32'd1);
      wr(A_DMA, (c == 0) ? 32'h80 : 32'ha0); if (k != 0) tclk(k);
      apb(1'b1, A_CMPS, 32'h08); e = err;
      wait_sig(1, 1'b1, 60, done); chk(done, "no compare request");
      if (e) begin apb(1'b1, A_CMPS, 32'h08); chk(!err, "first word of an open burst"); end
      for (int w = 0; w < TB_W / 32; w++) begin apb(1'b1, A_CMPS, (w == 0) ? 32'hffff_f000 + k : 32'd0); chk(!err, "value word of an open burst"); end
      apb(1'b1, A_CMPS, 32'h08); chk(err, $sformatf("word lost at distance %0d of the request", k));
      ack_cmp(); tclk(6); rdc(A_RAW1); chk(!rd[3], $sformatf("error of a complete burst, distance %0d", k));
    end
    for (int k = 0; k < 16; k++) begin
      // An acknowledge that is still high keeps the request low, so its end sets the time of the request.
      quiet(); wr(A_CTRL, 32'd1); @(negedge clk_tmr) cmp_ack <= 1'b1; tclk(4);
      wr(A_DMA, 32'ha0); tclk(20); wr(A_RAW1, 32'hff); chk(!cmp_req, "request while the acknowledge is high");
      fork
        begin tclk(k); @(negedge clk_tmr) cmp_ack <= 1'b0; end
        wr(A_DMA, 32'h84);
      join
      wait_sig(1, 1'b1, 60, done); chk(done, "no compare request after a new record count"); tclk(2);
      n_len[u_model.batx]++;
      for (int r = 0; r < u_model.batx; r++) begin rec(32'h08, 64'h0000_0000_ffff_f000, e); chk(!e, $sformatf("record %0d of %0d refused", r, u_model.batx)); end
      apb(1'b1, A_CMPS, 32'h08); chk(err, "word behind the last record");
      ack_cmp(); tclk(6); rdc(A_RAW1); chk(!rd[3], $sformatf("error of a burst next to a new record count, distance %0d", k));
    end
    $display("  INFO first clock of the request: %0d words; record count on the same edge: %0d; bursts of 1 and 2 records: %0d, %0d",
             u_model.n_first - f0, u_model.n_cfgedge - g0, n_len[1], n_len[2]);
    if (TB_ASYNC == 0) begin
      chk(u_model.n_first != f0, "no word met the first clock of a request");
      chk(u_model.n_cfgedge != g0, "no record count met the edge of a request");
    end
    chk(n_len[1] != 0 && n_len[2] != 0, "the sweep does not cross the write of the record count");
    quiet();
  endtask

  // BUG-005: a full channel FIFO gives a record away, and an edge comes in the next clock. Three records
  // are stored at that time, so the edge must be stored too. The first pass measures the time of that read,
  // the others sweep an edge across it for each channel; the test fails when no edge met the clock after a read.
  task automatic t_bug5();
    int e0, r0, t_rd;
    for (int k = 0; k < TB_CAP; k++) begin
      e0 = u_model.n_early; r0 = u_model.n_reuse;
      // With two clocks the phase moves the read by a few clocks, so the sweep is repeated until it hits.
      for (int r = 0; r < 8 && (r == 0 || u_model.n_reuse == r0); r++) begin
        t_rd = 0;
        for (int d = -1; d < 22; d++) begin
          quiet(); wrt(A_PER, 64'd400); wr(A_CFG0 + 4 * k, 32'h31); wr(A_DMA, 32'h40); wr(A_CTRL, 32'd1);
          repeat (12) begin pin(k, ~cap[k]); tclk(4); end         // burst, queue and channel FIFO are full
          wr(A_RAW0, 32'hffff_ffff);
          fork
            serve_cap();
            if (d < 0) while (u_model.chn[k] == 4 && t_rd < 500) begin tclk(1); t_rd++; end
            else begin tclk((t_rd > 18) ? t_rd - 18 + d : d); pin(k, ~cap[k]); end
          join
          tclk(10); quiet();                                     // the model checks records, levels and overflow
        end
      end
      chk(u_model.n_early == e0, $sformatf("channel %0d: %0d edges dropped although the FIFO had room", k, u_model.n_early - e0));
      chk(u_model.n_reuse > r0, $sformatf("channel %0d: no edge in the clock after a read of the full FIFO", k));
    end
  endtask

  task automatic t_cov(input int n);
    case (n)
      40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51: begin job = n; wait (job == 0); end
      default: skipped = 1'b1;
    endcase
    $display("  INFO model: %0d clocks, %0d captures, %0d overflows (%0d edges right after a read of a full FIFO), %0d records, %0d batches, %0d pulses, %0d timeouts, %0d PWM results",
             u_model.clocks, u_model.n_cap, u_model.n_ovf, u_model.n_reuse, u_model.n_rec, u_model.n_batch, u_model.n_opm, u_model.n_tout, u_model.n_pwm);
  endtask
  // One process for each test, see job in tb_timer_top.sv
  initial forever begin wait (job == 40); t_random(30, 0, 1001); job = 0; end
  initial forever begin wait (job == 41); t_random(30, 1, 2002); job = 0; end
  initial forever begin wait (job == 42); t_dma_rules(); job = 0; end
  initial forever begin wait (job == 43); t_regs(); job = 0; end
  initial forever begin wait (job == 44); t_irq(); job = 0; end
  initial forever begin wait (job == 45); t_filter(); job = 0; end
  initial forever begin wait (job == 46); t_long(); job = 0; end
  initial forever begin wait (job == 47); t_wide_count(); job = 0; end
  initial forever begin wait (job == 48); t_random(60, 0, 3003); job = 0; end
  initial forever begin wait (job == 49); t_corner(); job = 0; end
  initial forever begin wait (job == 50); t_bug5(); job = 0; end
  initial forever begin wait (job == 51); t_ratio(); job = 0; end
