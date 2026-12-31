  // Tests of the safety mechanisms, TEST-023 to TEST-032 and TEST-043 (included by tb_timer_top.sv).
  // Faults are placed in the RTL with force and release. A released flop keeps the wrong value
  // until its next load, as after an upset.
  localparam logic [15:0] A_SCAP = 16'h0190, A_ALM = 16'h0194, A_SLVL = 16'h0198, A_WAPB = 16'h019c;
  localparam logic [15:0] A_WDMA = 16'h01a0, A_KEY = 16'h01a4, A_INJ = 16'h01a8, A_ISTS = 16'h01ac;
  localparam logic [7:0]  LP_SAFE = 8'ha5;
  int fi_detected = 0, fi_placed = 0;
  logic [15:0] fi_addr = '0;

  // Word address of each register with a code, in the order of the RTL index.
  function automatic logic [15:0] cfg_addr(input int i);
    if (i < 5)       cfg_addr = 16'(i * 4);
    else if (i < 29) cfg_addr = 16'(16'h0018 + (i - 5) * 4);
    else if (i < 31) cfg_addr = 16'(16'h0090 + (i - 29) * 4);
    else if (i < 33) cfg_addr = 16'(16'h00a0 + (i - 31) * 4);
    else if (i < 50) cfg_addr = 16'(16'h00ac + (i - 33) * 4);
    else if (i < 66) cfg_addr = 16'(16'h0134 + (i - 50) * 4);
    else             cfg_addr = 16'(16'h0198 + (i - 66) * 4);
  endfunction
  // 1 for a register that the safety build does not have: a channel from the channel count on, or a
  // high word with a 32-bit counter (REC-09). It reads 0 and ignores writes.
  function automatic bit no_reg(input int i);
    int ch, n;
    n  = (TB_CAP > TB_OUT) ? TB_CAP : TB_OUT;
    ch = (i >= 5 && i < 13) ? i - 5 : (i >= 13 && i < 29) ? (i - 13) / 2 :
         (i >= 33 && i < 49) ? (i - 33) / 2 : (i >= 50 && i < 66) ? (i - 50) / 2 : 0;
    no_reg = (ch >= n) || (TB_W == 32 && (i == 2 || (i >= 13 && i < 29 && i % 2 == 0) ||
             (i >= 33 && i < 49 && i % 2 == 0) || (i >= 50 && i < 66 && i % 2 == 1)));
  endfunction

  // Random legal traffic; every transfer has good codes, so no alarm may come.
  task automatic t_legal_random(input int n_acc, input int dseed);
    logic [15:0] a; logic [31:0] d; int k, sd;
    bit run;
    if (!$value$plusargs("SEED=%d", sd)) sd = dseed;
    void'($urandom(sd));
    run = 1'b1;
    fork
      while (run) begin
        @(negedge clk_tmr);
        for (int i = 0; i < TB_CAP; i++) if ($urandom_range(9) == 0) cap[i] = ~cap[i];
        if ($urandom_range(3) == 0) cap_ack = cap_req & ($urandom_range(40) != 0);
        if ($urandom_range(3) == 0) cmp_ack = cmp_req & ($urandom_range(6) == 0);
        if ($urandom_range(300) == 0) dbg_halt = ~dbg_halt;
      end
      begin
        for (int n = 0; n < n_acc; n++) begin
          k = $urandom_range(99);
          a = 16'($urandom_range(101)) << 2;   // registers up to 0x0194
          d = ($urandom_range(3) == 0) ? $urandom : $urandom_range(24);
          pprot = 3'($urandom);
          if (k < 6)       apb(1'b1, A_CTRL, ($urandom_range(7) == 0) ? $urandom : 32'd1);
          else if (k < 20) apb(1'b0, A_CAPS, 32'd0);
          else if (k < 26) apb(1'b1, A_CMPS, $urandom_range(31));
          else if (k < 40) apb(1'b0, a, 32'd0);
          else if (k < 42) apb(1'b1, A_DMA, $urandom);
          else if (k < 55) apb(1'b1, A_DMA, dma_cfg($urandom_range(4, 1), $urandom_range(4, 1)) | (($urandom_range(3) == 0) ? 32'h10 : 32'h0));
          else if (k < 62) apb(1'b1, A_CFG0 + 16'(4 * $urandom_range(7)), 32'h1 | ($urandom_range(2) << 4));
          else if (k < 75) apb(1'b1, a, d);
          else if (k < 77) apb(1'b1, a, d, 4'($urandom));
          else if (k < 78) apb(1'b0, a | 16'h2, d);
          else if (k < 80) apb(1'b0, 16'($urandom), d);
          else if (k < 86) apb(1'b1, A_PER, $urandom_range(60));
          else repeat ($urandom_range(20)) @(posedge clk_apb);
        end
        run = 1'b0;
      end
    join
    pprot = 3'b000; dbg_halt = 1'b0;
    if (TB_ASIL != 0) begin rdc(A_ALM); chk(rd == 32'd0, $sformatf("alarm bits %h after legal traffic", rd)); end
  endtask

  // Wait states: a safety build adds one to the register and the stream accesses.
  task automatic t_safe_id();
    int wr_wait, rd_wait, st_wait;
    wr(A_PER, 32'd9); wr_wait = apb_wait; rdc(A_PER); rd_wait = apb_wait;
    apb(1'b0, A_CAPS, 32'd0); st_wait = apb_wait; chk(err, "stream read without a record");
    $display("  INFO wait states: write %0d, read %0d, stream %0d", wr_wait, rd_wait, st_wait);
    if (TB_ASYNC == 0) chk(wr_wait == 1 + (TB_ASIL != 0) && rd_wait == 1 + (TB_ASIL != 0) && st_wait == 0 + (TB_ASIL != 0), "wait states");
    if (TB_ASIL == 0) begin
      for (int i = 0; i < 8; i++) begin
        wr(16'(A_SCAP + 4 * i), 32'hffff_ffff);
        rdc(16'(A_SCAP + 4 * i)); chk(rd == 32'd0, $sformatf("0x%04h reads %h", A_SCAP + 4 * i, rd));
      end
    end else begin
      rdc(A_SCAP); chk(rd == (TB_ASIL == 1 ? 32'h00b7_0001 : 32'h00ff_0002), $sformatf("tmr_safe_cap %h", rd));
      rdc(A_WAPB); chk(rd == 32'h002d_c6c0, "reset value of tmr_wdt_apb");
      rdc(A_WDMA); chk(rd == 32'h002d_c6c0, "reset value of tmr_wdt_dma");
      rdc(A_ALM);  chk(rd == 32'd0, "alarm bits after reset");
      chk({alarm_p, alarm_n} === 2'b01, "alarm rails after reset");
    end
  endtask

`ifdef TB_ASIL_B
  `define SAFE_TOP dut.gen_safety
  `define CTRL_CSR dut.u_csr_map.u_timer_csr
  logic [2207:0] fi_v;
  logic [8:0]    fi_alm;
  logic [5:0]    fi_tag;
  logic [63:0]   fi_dat;
  // Inverts the bits M of flop P between two clock edges.
  `define FLIP(P, M) begin @(negedge clk_tmr); fi_v = '0; fi_v = P; fi_v = fi_v ^ (M); force P = fi_v; #0.5; release P; fi_placed++; end

  // One register is checked in each clock: 69 clocks for all, three more to the alarm and its flag.
  localparam int LP_SCAN = 76;
  int   fi_scan_max = 0;
  logic [6:0] fi_bad_ofs = '1;   // word address of the last register with a wrong code
  int   fi_bad_n = 0;
  always @(posedge clk_tmr)
    if (rst_n_tmr && `SAFE_TOP.u_csr_edc.w_chk_code !== (`SAFE_TOP.u_csr_edc.reg_chk_code ^ {7'd0, `SAFE_TOP.u_csr_edc.w_scan_inj})) begin
      fi_bad_ofs <= `SAFE_TOP.u_csr_edc.reg_chk_ofs; fi_bad_n <= fi_bad_n + 1;
    end
  // Inverts one bit of the stored code of register fi_code_idx.
  int   fi_code_idx = 0;
  event fi_code_go;
  for (genvar g = 0; g < 69; g++) begin : gen_fi_code
    if (!no_reg(g)) begin : gen_flip
      logic [7:0] v;
      always @(fi_code_go) if (fi_code_idx == g) begin
        v = `SAFE_TOP.u_csr_edc.gen_reg_code[g].gen_store.reg_code ^ (8'd1 << (g % 8));
        force `SAFE_TOP.u_csr_edc.gen_reg_code[g].gen_store.reg_code = v; #0.5;
        release `SAFE_TOP.u_csr_edc.gen_reg_code[g].gen_store.reg_code; fi_placed++;
      end
    end
  end

  // Waits for the alarm, checks both rails, the pin levels and the alarm bits.
  task automatic want_alarm(input logic [8:0] bits, input int max, input string msg, input bit exact = 1'b1);
    int n;
    n = 0;
    while (alarm_p !== 1'b1 && n < max) begin @(posedge clk_tmr); #0.1; n++; end
    chk(alarm_p === 1'b1 && alarm_n === 1'b0, $sformatf("no alarm: %s", msg));
    if (alarm_p === 1'b1) fi_detected++;
    if (bits == 9'h002 && n > fi_scan_max) fi_scan_max = n;
    @(posedge clk_tmr); #0.1;
    chk(tch === LP_SAFE[TB_OUT-1:0], $sformatf("pins %b not safe: %s", tch, msg));
    apb(1'b0, A_ALM, 32'd0);
    chk(exact ? (rd[8:0] == bits) : ((rd[8:0] & bits) == bits), $sformatf("alarm bits %b, expected %b: %s", rd[8:0], bits, msg));
  endtask
  task automatic clear_alarm(input string msg);
    apb(1'b1, A_ALM, 32'h1ff);
    tclk(6);
    apb(1'b0, A_ALM, 32'd0); chk(rd == 32'd0, $sformatf("alarm %h comes back: %s", rd, msg));
    chk({alarm_p, alarm_n} === 2'b01, $sformatf("rails after the clear: %s", msg));
  endtask

  // Running timer: PWM, compare toggle, capture and a PWM-input pair.
  task automatic run_setup();
    reset_all();
    wr(A_SLVL, {24'd0, LP_SAFE});
    wrt(A_PER, 64'd49);
    for (int i = 0; i < 8; i++) begin wrt(16'(A_CMP0 + 8 * i), 64'd10 + 3 * i); wr(16'(A_CFG0 + 4 * i), (i % 2 == 0) ? 32'h3 : 32'h2002); end
    wr(A_CTRL, 32'd1);
    tclk(75);
  endtask

  task automatic t_dcls_faults();
    alarm_ok = 1'b1;
    run_setup(); `FLIP(dut.u_core.u_timer_counter.reg_count, 1)                          want_alarm(9'h001, 60, "main count", 0);
    run_setup(); `FLIP(`SAFE_TOP.u_dcls_core.u_core_copy.u_timer_counter.reg_count, 4)   want_alarm(9'h001, 60, "copy count", 0);
    run_setup(); `FLIP(dut.u_core.u_timer_counter.reg_period_active, 8)                  want_alarm(9'h001, 120, "active period", 0);
    run_setup(); `FLIP(dut.u_core.u_timer_counter.reg_prescale_active, 1)                want_alarm(9'h001, 120, "active prescaler", 0);
    // Channel 1 has no output in a build with one output; there channel 0 toggles.
    run_setup(); if (TB_OUT == 1) begin wr(A_CFG0, 32'h2002); tclk(60); end
    `FLIP(dut.u_core.gen_channel[(TB_OUT > 1) ? 1 : 0].u_channel.reg_compare_state, 1)   want_alarm(9'h001, 120, "compare state", 0);
    run_setup(); wrt(A_PER, 64'd999); tclk(60); wr(A_PSC, 32'd2); `FLIP(dut.u_core.reg_psc_pending_value, 1)          want_alarm(9'h001, 1200, "pending prescaler", 0);
    run_setup(); `FLIP(`SAFE_TOP.u_dcls_core.reg_raw_copy, 40'h1_0000_0000)              want_alarm(9'h001, 120, "copy of a raw flag", 0);
    run_setup(); `FLIP(`CTRL_CSR.reg_tmr_irq_raw1_mqovf, 1)                              want_alarm(9'h001, 120, "raw flag", 0);
    run_setup(); `FLIP(dut.u_core.gen_pwm_input[0].u_pwm_input.reg_period, 2)            want_alarm(9'h001, 120, "PWM-input result", 0);
    run_setup(); wr(A_CFG0, 32'h11); tclk(60);
    `FLIP(dut.u_core.gen_capture_filter[0].u_input_filter.reg_filtered, 1)               want_alarm(9'h001, 120, "input filter", 0);
    // The pin flop: the wrong level lasts for one clock and is still found, within 10 clocks.
    run_setup(); `FLIP(dut.u_safe_out.reg_timer_ch, 1)                                   want_alarm(9'h001, 10, "pin flop", 0);
    reset_all();
  `ifdef TB_ASIL_D
    run_setup(); `FLIP(dut.u_ctrl.u_queue_ctrl.reg_level, 1)                             want_alarm(9'h010, 20, "queue level", 0);
    run_setup(); `FLIP(dut.u_ctrl.gen_ch_fifo[2].u_ch_fifo_ctrl.reg_level, 2)            want_alarm(9'h010, 20, "FIFO level", 0);
    run_setup(); `FLIP(dut.u_ctrl.u_timer_dma.reg_cmp_received, 1)                       want_alarm(9'h010, 20, "record count", 0);
    run_setup(); `FLIP(`SAFE_TOP.gen_asil_d.u_dcls_ctrl.u_ctrl_copy.u_timer_dma.reg_cap_req, 1) want_alarm(9'h010, 20, "copy of req", 0);
    run_setup(); `FLIP(dut.u_ctrl.u_apb_stream_bridge.reg_payload_apb, 16)               want_alarm(9'h010, 20, "stream payload", 0);
    run_setup(); force dut.u_ctrl.o_csr_psel = 1'b0; apb(1'b0, A_VER, 32'd0);
    release dut.u_ctrl.o_csr_psel; chk(err, "no PSLVERR for an access with a lost select"); want_alarm(9'h010, 20, "lost select", 0);
  `endif
    reset_all();
  endtask

  task automatic t_csr_faults();
    logic [31:0] v;
    int lost, wrong, lost_n;
    lost = 0; wrong = 0;
    // Fault-free part first: hardware clears, reserved bits, and a read of every register.
    for (int i = 0; i < 10; i++) begin
      wr(A_CTRL, 32'h8); wr(A_CTRL, 32'h9); tclk(i);
      wr(A_DMA, 32'hd0); tclk(i); wr(A_DMA, 32'he5); tclk(i); wr(A_DMA, 32'h30); wr(A_DMA, 32'h30); tclk(i);
      wr(A_CTRL, 32'h0);
    end
    for (int i = 0; i < 66; i++) begin
      wr(cfg_addr(i), 32'hffff_ffff); rdc(cfg_addr(i));
      chk((rd == 32'd0) == no_reg(i) || i == 0 || i == 4, $sformatf("register %0d reads %h", i, rd));
      wr(cfg_addr(i), 32'h0000_0000); rdc(cfg_addr(i));
    end
    // Writes that the register block takes, rejects or ignores: every word address, also with a
    // missing strobe, a wrong alignment and an address above the map.
    for (int i = 0; i < 128; i++) begin
      v = (i >= 100) ? 32'hffff_ffff : 32'd0;
      apb(1'b1, 16'(i * 4), v); apb(1'b1, 16'(i * 4), v, 4'(1 << (i % 4)) ^ 4'hf);
      apb(1'b1, 16'(i * 4 + 1 + i % 3), v); apb(1'b1, 16'(i * 4) | (16'h0200 << (1 + i % 6)), v);
    end
    wr(A_WAPB, 32'hffff_ffff); wr(A_WDMA, 32'hffff_ffff);
    wr(A_SLVL, 32'hffff_ff00 | LP_SAFE);
    tclk(LP_SCAN);
    alarm_ok = 1'b1;
    // Every code in the store, one bit each.
    for (int i = 0; i < 69; i++) begin
      if (no_reg(i)) continue;
      apb(1'b0, cfg_addr(i), 32'd0); v = rd;
      tclk(i * 7 % 69); @(negedge clk_tmr); fi_code_idx = i; ->fi_code_go; #0.5;
      want_alarm(9'h002, LP_SCAN, $sformatf("code of register %0d", i));
      chk({7'd0, fi_bad_ofs, 2'b00} == cfg_addr(i), $sformatf("wrong register reported for %0d", i));
      apb(1'b1, cfg_addr(i), v); clear_alarm($sformatf("code of register %0d", i));
    end
    // Register bits
    `FLIP(`CTRL_CSR.reg_tmr_period_period, 32'h0001_0000) want_alarm(9'h002, LP_SCAN, "PERIOD bit"); wr(A_PER, 32'd0); clear_alarm("PERIOD bit");
    `FLIP(`CTRL_CSR.reg_tmr_cfg_mode, 2) want_alarm(9'h002, LP_SCAN, "mode bit"); wr(A_CFG0, 32'd0); clear_alarm("mode bit");
    `FLIP(`CTRL_CSR.reg_tmr_safe_lvl_level, 8'h80) tclk(LP_SCAN);
    apb(1'b0, A_ALM, 32'd0); chk(rd == 32'h002, "alarm for a bit of the safe levels");
    wr(A_SLVL, {24'd0, LP_SAFE}); clear_alarm("safe level bit");
    // Write selection of the CSR: a lost write, and a word that goes to a wrong register.
    force `CTRL_CSR.w_we_tmr_period = 1'b0; wr(A_PER, 32'h55); release `CTRL_CSR.w_we_tmr_period;
    want_alarm(9'h002, LP_SCAN, "lost write"); lost++;
    tclk(LP_SCAN);   // the write event check is faster than the scan
    chk(fi_bad_ofs == 7'h01, $sformatf("code check of a lost write: word address %h", fi_bad_ofs));
    wr(A_PER, 32'h0); clear_alarm("lost write");
    force `CTRL_CSR.w_we_tmr_period = 1'b0; force `CTRL_CSR.w_we_tmr_cmp = 8'h01;
    @(posedge clk_apb); wr(A_PER, 32'h55);
    release `CTRL_CSR.w_we_tmr_period; release `CTRL_CSR.w_we_tmr_cmp;
    want_alarm(9'h002, LP_SCAN, "word in a wrong register"); wrong++;
    wr(A_PER, 32'h0); wr(A_CMP0, 32'h0); clear_alarm("wrong register");
    // The code goes the same wrong way as the word: only the address in the code shows it (REC-12).
    force `CTRL_CSR.w_we_tmr_period = 1'b0; force `SAFE_TOP.u_csr_edc.w_wr_sel = 69'd1 << 13;
    @(posedge clk_apb);
    fork
      wr(A_PER, 32'h77);
      begin repeat (3) @(posedge clk_apb); #0.1 force `CTRL_CSR.w_we_tmr_cmp = 8'h01; @(posedge clk_apb); #0.1 release `CTRL_CSR.w_we_tmr_cmp; end
    join
    release `CTRL_CSR.w_we_tmr_period; release `SAFE_TOP.u_csr_edc.w_wr_sel;
    want_alarm(9'h002, LP_SCAN, "word and code in the same wrong register"); wrong++;
    chk(fi_bad_ofs == 7'h0e, "address in the code of the wrong register");
    wr(A_CMP0, 32'h0); wr(A_PER, 32'h0); clear_alarm("same wrong register");
    // Write event of the CSR to both timing cores (REC-13). The register and its code are right in
    // all these cases, so only the check of the event can find them.
    tclk(4); lost_n = fi_bad_n;
    force dut.w_reg_wr_en = 1'b0; wr(A_PER, 32'h55); release dut.w_reg_wr_en;
    want_alarm(9'h002, 8, "lost write event"); rdc(A_PER); tclk(LP_SCAN); chk(rd == 32'h55 && fi_bad_n == lost_n, "register and code after a lost write event");
    wr(A_PER, 32'h0); clear_alarm("lost write event");
    for (int b = 0; b < 16; b++) begin
      fi_addr = A_PER ^ (16'd1 << b); force dut.w_reg_wr_addr = fi_addr; wr(A_PER, 32'h55); release dut.w_reg_wr_addr;
      want_alarm(9'h002, 8, $sformatf("address bit %0d of the write event", b));
      wr(A_PER, 32'h0); clear_alarm("address of the write event");
    end
    @(negedge clk_tmr); force dut.w_reg_wr_addr = A_CMP0; force dut.w_reg_wr_en = 1'b1; @(negedge clk_tmr);
    release dut.w_reg_wr_en; release dut.w_reg_wr_addr;
    want_alarm(9'h002, 8, "write event without a write"); clear_alarm("write event without a write");
    // Every register once more with a changed word: write one, let the scan pass at each phase.
    for (int i = 0; i < 80; i++) begin wr(A_PER, 32'(i)); wr(A_CMP0, ~32'(i)); tclk(i % 5); end
    wr(A_PER, 32'd0); wr(A_CMP0, 32'd0); tclk(LP_SCAN); rdc(A_ALM); chk(rd == 32'd0, "alarm for writes during the scan");
    $display("  INFO lost writes %0d, wrong registers %0d, all found; longest time to the alarm %0d clocks", lost, wrong, fi_scan_max);
  endtask

  // Capture setup with n records in one burst; the caller drives the edges.
  task automatic cap_setup(input int n);
    reset_all();
    wr(A_SLVL, {24'd0, LP_SAFE});
    wrt(A_PER, 64'h0000_0000_ffff_ffff);
    wr(A_CFG0, 32'h0000_0011);
    wr(A_DMA, (n == 0) ? 32'd0 : dma_cfg(n, 1) & 32'h7f);
    wr(A_CTRL, 32'd1);
    tclk(20);
  endtask
  task automatic edges(input int n);
    repeat (n) begin pin(0, ~cap[0]); tclk(9); end
    tclk(6);
  endtask

  task automatic t_rec_faults();
    logic [31:0] tag; logic [63:0] v; bit e, ok;
    alarm_ok = 1'b1;
    // Reserved burst: a value bit, a tag bit, a code bit
    for (int i = 0; i < 3; i++) begin
      cap_setup(2); edges(2); wait_sig(0, 1'b1, 50, ok); chk(ok, "no capture request"); tclk(8);
      cap_rec(tag, v, e); chk(!e, "first record is good");
      case (i)
        0: `FLIP(dut.u_rec_mem.reg_burst, 2208'd1 << (32 + TB_W + 3))
        1: `FLIP(dut.u_rec_mem.reg_burst, 2208'd1 << (32 + TB_W + TB_W + 1))
        default: `FLIP(`SAFE_TOP.u_code_mem.reg_burst, 2208'd1 << 13)
      endcase
      tclk(3);
      apb(1'b0, A_CAPS, 32'd0); chk(err && rd == 32'd0, "wrong record without PSLVERR on the tag");
      apb(1'b0, A_CAPS, 32'd0); chk(err && rd == 32'd0, "wrong record without PSLVERR on the value");
      if (TB_W == 64) apb(1'b0, A_CAPS, 32'd0);
      want_alarm(9'h004, 10, $sformatf("capture record %0d", i));
      ack_cap();
      // Recovery: stop, clear the capture path, clear the alarm, and take a new burst.
      wr(A_CTRL, 32'd0); wr(A_DMA, dma_cfg(2, 1) & 32'h7f | 32'h10); tclk(20);
      clear_alarm("capture record");
      wr(A_CTRL, 32'd1); tclk(4); edges(2); wait_sig(0, 1'b1, 50, ok); tclk(8);
      cap_rec(tag, v, e); chk(!e, "record after recovery"); cap_rec(tag, v, e); chk(!e, "record after recovery"); ack_cap();
      rdc(A_ALM); chk(rd == 32'd0, "alarm after recovery");
    end
    // A lost record: the read pointer of the queue jumps over one entry.
    cap_setup(0); edges(3);
    rdc(A_CTAG); chk(rd[31], "no record for software");
    `FLIP(dut.u_ctrl.u_queue_ctrl.u_fifo_rd.reg_rptr, 1)
    tclk(5); apb(1'b0, A_CTAG, 32'd0); chk(err, "lost record without PSLVERR");
    want_alarm(9'h004, 10, "lost record", 0);
    // Wrong head for software: PSLVERR on each word, a pop still works
    cap_setup(0); edges(1);
    force `SAFE_TOP.w_queue_code = 8'h5a; tclk(4);
    apb(1'b0, A_CTAG, 32'd0); chk(err, "wrong head: tag"); apb(1'b0, A_CDAT, 32'd0); chk(err, "wrong head: value");
    apb(1'b0, A_CDATH, 32'd0); chk(err, "wrong head: high value");
    release `SAFE_TOP.w_queue_code; want_alarm(9'h004, 10, "wrong head");
    // Gates between the record check and the registers (REC-14): each wrong bit gives a wrong read code.
    cap_setup(0); edges(1); rdc(A_CTAG); chk(rd[31], "no record for the gate test");
    rcode_ok = 1'b1;
    for (int b = 0; b < 6 + TB_W; b++) begin
      fi_tag = dut.w_cap_tag; fi_dat = dut.w_cap_dat; rcode_bad = 0;
      if (b < 6) begin fi_tag[b] = ~fi_tag[b]; force dut.w_cap_tag = fi_tag; end
      else begin fi_dat[b-6] = ~fi_dat[b-6]; force dut.w_cap_dat = fi_dat; end
      apb(1'b0, (b < 6) ? A_CTAG : (b < 38) ? A_CDAT : A_CDATH, 32'd0);
      release dut.w_cap_tag; release dut.w_cap_dat;
      chk(rcode_bad == 1, $sformatf("gate %0d of the queue head has a good read code", b));
    end
    rcode_bad = 0; rdc(A_CTAG); rdc(A_CDAT); rdc(A_CDATH); chk(rcode_bad == 0, "read code of the queue head after the gate test");
    reset_all(); rcode_bad = 0; rdc(A_CTAG); rdc(A_CDAT); rdc(A_CDATH); chk(rcode_bad == 0, "read code without a record");
    fi_dat = 64'd1; force dut.w_cap_dat = fi_dat; apb(1'b0, A_CDAT, 32'd0); release dut.w_cap_dat; chk(rcode_bad == 1, "data without a record has a good read code");
    rcode_ok = 1'b0;
    // Compare/update batch: one wrong staged record or one wrong batch record refuses the whole batch
    for (int i = 0; i < 4; i++) begin
      reset_all(); wr(A_SLVL, {24'd0, LP_SAFE});
      wrt(A_PER, 64'd999); wrt(A_CMP0, 64'd100); wr(A_CFG0, 32'h3); wr(A_DMA, dma_cfg(1, 2) & 32'hbf); wr(A_CTRL, 32'd1);
      wait_sig(1, 1'b1, 50, ok); chk(ok, "no compare request");
      rec(32'h00, 64'd300, e); chk(!e, "good compare record"); rec(32'h08, 64'd499, e); chk(!e, "good period record");
      if (i == 0) `FLIP(dut.u_rec_mem.reg_stage, 1)
      if (i == 1) `FLIP(`SAFE_TOP.u_code_mem.reg_stage, 256)
      ack_cmp();
      if (i == 2) `FLIP(dut.u_rec_mem.reg_batch, 2208'd1 << (32 + TB_W + TB_W + 3))
      if (i == 3) `FLIP(`SAFE_TOP.u_code_mem.reg_batch, 2)
      want_alarm(9'h008, 12, $sformatf("compare record %0d", i));
      tclk(1100);
      chk(dut.u_core.u_timer_counter.reg_period_active[31:0] == 32'd999, "a refused batch changed PERIOD");
      chk(dut.u_core.w_compare_active[0][31:0] == 32'd100, "a refused batch changed the compare value");
      wr(A_CTRL, 32'd0); wr(A_DMA, dma_cfg(1, 2) & 32'h3f | 32'h20); tclk(20); clear_alarm("compare record");
      wr(A_DMA, dma_cfg(1, 2) & 32'hbf); wr(A_CTRL, 32'd1); wait_sig(1, 1'b1, 50, ok);
      rec(32'h00, 64'd300, e); rec(32'h08, 64'd499, e); ack_cmp(); tclk(1100);
      chk(dut.u_core.u_timer_counter.reg_period_active[31:0] == 32'd499, "batch after recovery not applied");
      rdc(A_ALM); chk(rd == 32'd0, "alarm after recovery of the compare path");
    end
    reset_all();
  endtask

  task automatic t_wdt();
    bit e, ok; time t0;
    wr(A_SLVL, {24'd0, LP_SAFE});
    wr(A_WAPB, 32'd60); wr(A_WDMA, 32'd200);
    alarm_ok = 1'b1;
    // The inner target does not answer.
    force dut.w_csr_pready = 1'b0; t0 = $time;
    apb(1'b0, A_VER, 32'd0);
    release dut.w_csr_pready;
    chk(err && rd == 32'd0, "no PSLVERR for a stopped access");
    chk(($time - t0) / 10 >= 60 && ($time - t0) / 10 <= 70, $sformatf("access ended after %0d clocks, limit 60", ($time - t0) / 10));
    want_alarm(9'h020, 5, "APB watchdog", (TB_ASIL == 1)); reset_all();
    // A limit of 0 means the reset value.
    alarm_ok = 1'b0;
    wr(A_SLVL, {24'd0, LP_SAFE}); wr(A_WAPB, 32'd0); wr(A_WDMA, 32'd0);
    rdc(A_VER); tclk(20);
    alarm_ok = 1'b1;
    force dut.w_csr_pready = 1'b0;
    fork
      apb(1'b0, A_VER, 32'd0);
      begin
        tclk(100); chk(alarm_p === 1'b0 && pready === 1'b0, "limit 0 stops an access early");
        @(negedge clk_tmr); force `SAFE_TOP.u_wdt.reg_apb_cnt = 24'h2d_c6b8; #0.5; release `SAFE_TOP.u_wdt.reg_apb_cnt;
      end
    join
    release dut.w_csr_pready; chk(err, "no PSLVERR at the reset value of the limit"); reset_all();
    // DMA groups: no ack, one after the other and both together
    for (int i = 1; i < 4; i++) begin
      cap_setup(0); wr(A_WDMA, 32'd200); wrt(A_PER, 64'd999);
      wr(A_DMA, {24'd0, i[1], i[0], 6'd0}); edges(1);
      if (i[0]) begin wait_sig(0, 1'b1, 80, ok); chk(ok, "no capture request"); end
      if (i[1]) begin wait_sig(1, 1'b1, 80, ok); chk(ok, "no compare request"); end
      tclk(100); chk(alarm_p === 1'b0, "DMA alarm before the limit");
      want_alarm(9'h040, 140, $sformatf("DMA watchdog %0d", i));
      chk(cap_req === i[0] && cmp_req === i[1], "req changed by the watchdog");
      clear_alarm("one alarm for one handshake"); tclk(300);
      chk(alarm_p === 1'b0, "second alarm for the same handshake");
      if (i[0]) ack_cap();
      if (i[1]) begin rec(32'h00, 64'd5, e); ack_cmp(); end
    end
    reset_all();
  endtask

  task automatic t_bus_codes();
    logic [31:0] v;
    wr(A_SLVL, {24'd0, LP_SAFE}); wrt(A_PER, 64'd77);
    for (int a = 0; a < 16'h0210; a += 4) apb(1'b0, 16'(a), 32'd0);   // the read code is checked in apb()
    apb(1'b0, 16'h1004, 32'd0); chk(rd == 32'd0, "address outside of the map");
    rdc(A_PER); chk(rd == 32'd77, "PERIOD read back");
    alarm_ok = 1'b1;
    for (int b = 0; b < 8; b++) begin
      a_flip = 8'd1 << b; apb(1'b1, A_PER, 32'd55); a_flip = '0; chk(err, "wrong address code without PSLVERR");
      want_alarm(9'h080, 8, "address code"); clear_alarm("address code");
      w_flip = 8'd1 << b; apb(1'b1, A_PER, 32'd55); w_flip = '0; chk(err, "wrong write code without PSLVERR");
      want_alarm(9'h080, 8, "write code"); clear_alarm("write code");
      rdc(A_PER); chk(rd == 32'd77, "a write with a wrong code changed the register");
    end
    a_flip = 8'h01; apb(1'b0, A_PER, 32'd0); a_flip = '0; chk(err && rd == 32'd0, "read with a wrong code gives data");
    want_alarm(9'h080, 8, "read"); clear_alarm("read");
    // The write code does not count for a read.
    w_flip = 8'hff; rdc(A_PER); w_flip = '0; tclk(5); chk(alarm_p === 1'b0, "write code checked for a read");
    // Stream ports: no record and no error event
    w_flip = 8'h10; apb(1'b1, A_CMPS, 32'd0); w_flip = '0; chk(err, "stream write"); want_alarm(9'h080, 8, "stream write"); clear_alarm("stream write");
    a_flip = 8'h10; apb(1'b0, A_CAPS, 32'd0); a_flip = '0; chk(err, "stream read"); want_alarm(9'h080, 8, "stream read"); clear_alarm("stream read");
    rdc(A_RAW1); chk(rd[3:1] == 3'd0, "a refused stream access gives an event");
    // No read event: the count snapshot is not taken.
    // Read data and code faults are seen by the bus manager.
    rcode_ok = 1'b1; rcode_bad = 0;
    force dut.w_csr_prdata = 32'd76; apb(1'b0, A_PER, 32'd0); release dut.w_csr_prdata;
    chk(rcode_bad == 1, "wrong read data with a good code");
    rcode_ok = 1'b0;
  endtask

  task automatic t_capture_dup();
  `ifdef TB_ASIL_D
    // Edges at random times against the clock: no alarm
    for (int i = 0; i < 400; i++) begin
      #($urandom_range(300) / 10.0);
      cap[$urandom_range(TB_CAP - 1)] ^= 1'b1;
    end
    tclk(10); rdc(A_ALM); chk(rd == 32'd0, "alarm for legal edges");
    wr(A_SLVL, {24'd0, LP_SAFE});
    cap = '0; tclk(6);
    alarm_ok = 1'b1;
    force `SAFE_TOP.gen_asil_d.u_capture_sync_dup.gen_pin_check[0].w_dup_sync = 1'b0;
    pin(0, 1'b1); want_alarm(9'h100, 12, "stuck second synchronizer");
    release `SAFE_TOP.gen_asil_d.u_capture_sync_dup.gen_pin_check[0].w_dup_sync; tclk(6); clear_alarm("second synchronizer");
    force dut.u_pin_sync.o_capture_sync = 8'h01; tclk(5);
    pin(0, 1'b0); want_alarm(9'h100, 12, "stuck main synchronizer", 0);
    release dut.u_pin_sync.o_capture_sync; tclk(6); clear_alarm("main synchronizer");
    // A difference of two clocks is legal, three are not.
    for (int n = 1; n < 4; n++) begin
      @(posedge clk_tmr); #0.1; force `SAFE_TOP.gen_asil_d.u_capture_sync_dup.gen_pin_check[1].w_dup_sync = 1'b1;
      tclk(n); #0.1; release `SAFE_TOP.gen_asil_d.u_capture_sync_dup.gen_pin_check[1].w_dup_sync;
      tclk(6); chk(alarm_p === (n > 2), $sformatf("difference of %0d clocks", n));
    end
  `else
    skipped = 1'b1;
  `endif
  endtask

  task automatic t_alarm_out();
    int n;
    logic q;
    // Observation outputs: 32 clocks high, 32 clocks low
    @(posedge clk_mon); n = 0; while (clk_mon === 1'b1) begin @(posedge clk_tmr); #0.1; n++; end
    chk(n == 32, $sformatf("clock monitor high for %0d clocks", n));
    n = 0; while (clk_mon === 1'b0) begin @(posedge clk_tmr); #0.1; n++; end
    chk(n == 32, $sformatf("clock monitor low for %0d clocks", n));
    chk(rst_apb_mon === 1'b1 && rst_tmr_mon === 1'b1, "reset monitors after reset");
    rst_n_tmr = 1'b0; #1 chk(rst_apb_mon === 1'b0 && rst_tmr_mon === 1'b0 && clk_mon === 1'b0, "monitors in reset");
    chk({alarm_p, alarm_n} === 2'b01, "rails in reset"); rst_n_tmr = 1'b1; reset_all();
    // Priority over force control, both levels at each pin
    alarm_ok = 1'b1;
    for (int k = 0; k < 2; k++) begin
      for (int i = 0; i < 8; i++) wr(16'(A_CFG0 + 4 * i), 32'h1_0000 | (k[0] ? 32'h2_0000 : 32'h0));
      wr(A_SLVL, k[0] ? 32'h00 : 32'hff); tclk(4);
      chk(tch === {TB_OUT{k[0]}}, "force control before the alarm");
      force dut.w_alm_set = 9'h002; @(posedge clk_tmr); #0.1; release dut.w_alm_set;
      tclk(4); chk(tch === {TB_OUT{~k[0]}}, "safe level against force control");
      apb(1'b1, A_ALM, 32'h002); tclk(4);
      chk(tch === {TB_OUT{k[0]}}, "force control after the alarm");
    end
    // A new error in the clock of the clear wins; each bit is sticky; no interrupt
    for (int b = 0; b < 9; b++) begin
      fi_alm = 9'd1 << b; force dut.w_alm_set = fi_alm; tclk(2);
      apb(1'b1, A_ALM, 32'h1ff); #0.1; release dut.w_alm_set; tclk(4);
      rdc(A_ALM); chk(rd == (32'd1 << b), $sformatf("set and clear in one clock, bit %0d: %h", b, rd));
      chk(irq === 1'b0, "interrupt for an alarm");
      apb(1'b1, A_ALM, 32'h1ff ^ (32'd1 << b)); rdc(A_ALM); chk(rd == (32'd1 << b), "a write of 0 cleared the bit");
      apb(1'b1, A_ALM, 32'd1 << b); rdc(A_ALM); chk(rd == 32'd0, "write of 1 does not clear");
    end
  endtask

  task automatic inject(input int sel, input int idx, input bit good, input string msg);
    apb(1'b1, A_KEY, 32'ha55c); apb(1'b1, A_INJ, (idx << 16) | (32'd1 << sel));
    if (!good) begin
      tclk(4); rdc(A_ISTS); chk(rd == 32'h2, $sformatf("request not refused, status %h: %s", rd, msg));
      tclk(10); rdc(A_ALM); chk(rd == 32'd0, $sformatf("refused request acted: %s", msg));
    end
  endtask
  task automatic t_inject();
    bit ok;
    wr(A_SLVL, {24'd0, LP_SAFE}); tclk(4);
    // Refused requests: no key, two mechanisms, none, illegal index, running timer, open DMA
    wr(A_INJ, 32'h1); tclk(4); rdc(A_ISTS); chk(rd == 32'h2, "accepted without key");
    wr(A_KEY, 32'ha55d); wr(A_INJ, 32'h1); tclk(4); rdc(A_ISTS); chk(rd == 32'h2, "accepted with a wrong key");
    rdc(A_KEY); chk(rd == 32'd0, "key not used up");
    wr(A_KEY, 32'ha55c); wr(A_INJ, 32'h3); tclk(4); rdc(A_ISTS); chk(rd == 32'h2, "accepted two mechanisms");
    wr(A_KEY, 32'ha55c); wr(A_INJ, 32'h0); tclk(4); rdc(A_ISTS); chk(rd == 32'h2, "accepted no mechanism");
    inject(0, 5, 0, "index 5 of dcls_core"); inject(1, 'h78/4, 0, "register without a code"); inject(1, 127, 0, "index 127");
    inject(2, 1, 0, "index 1 of rec_cap"); inject(5, 1, 0, "index 1 of wdt_apb"); inject(6, 2, 0, "index 2 of wdt_dma");
    inject(7, 3, 0, "index 3 of bus_edc"); inject(4, 4, 0, "index 4 of dcls_ctrl"); inject(8, TB_CAP, 0, "capture input that does not exist");
    if (TB_ASIL == 1) begin inject(4, 0, 0, "dcls_ctrl in the ASIL B build"); inject(8, 0, 0, "capture in the ASIL B build"); end
    wrt(A_PER, 64'd99); wr(A_CTRL, 32'd1); inject(0, 0, 0, "running timer"); wr(A_CTRL, 32'd0);
    wr(A_DMA, 32'h80); wait_sig(1, 1'b1, 40, ok); inject(0, 0, 0, "open DMA request");
    wr(A_DMA, 32'h20); tclk(20); wr(A_DMA, 32'h00); if (cmp_req) ack_cmp(); tclk(10);
    rdc(A_DSTS); chk(rd == 32'd0, $sformatf("DMA status %h", rd));
    // Every checker and every index
    alarm_ok = 1'b1;
    for (int i = 0; i < 5; i++) begin inject(0, i, 1, ""); want_alarm(9'h001, 12, $sformatf("inject dcls_core %0d", i)); clear_alarm("dcls_core"); end
    for (int i = 0; i < 69; i++) begin inject(1, cfg_addr(i) / 4, 1, ""); want_alarm(9'h002, LP_SCAN + 8, $sformatf("inject cfg_edc %0d", i)); chk(fi_bad_ofs == 7'(cfg_addr(i) / 4), "wrong register reported"); clear_alarm("cfg_edc"); end
    inject(1, A_INJ / 4, 1, ""); want_alarm(9'h002, 12, "inject the write event check"); clear_alarm("write event check");
    // A stopped scan: the request stays armed and gives no alarm, so the software test finds it.
    force `SAFE_TOP.u_csr_edc.reg_scan_idx = 7'd0; inject(1, 1, 1, ""); tclk(3 * LP_SCAN);
    chk(alarm_p === 1'b0, "alarm of a stopped scan"); rdc(A_ISTS); chk(rd == 32'h1, "request of a stopped scan is not armed");
    release `SAFE_TOP.u_csr_edc.reg_scan_idx; want_alarm(9'h002, LP_SCAN, "scan runs again"); clear_alarm("scan runs again");
    rdc(A_ISTS); chk(rd == 32'h0, "request still armed");
    inject(2, 0, 1, ""); want_alarm(9'h004, 12, "inject rec_cap"); clear_alarm("rec_cap");
    inject(3, 0, 1, ""); want_alarm(9'h008, 12, "inject rec_cmp"); clear_alarm("rec_cmp");
    if (TB_ASIL == 2) for (int i = 0; i < 4; i++) begin inject(4, i, 1, ""); want_alarm(9'h010, 12, $sformatf("inject dcls_ctrl %0d", i)); clear_alarm("dcls_ctrl"); end
    inject(5, 0, 1, ""); tclk(20); chk(alarm_p === 1'b0, "APB watchdog acts before the next access");
    apb(1'b0, A_VER, 32'd0); chk(err, "no PSLVERR for the injected time-out"); want_alarm(9'h020, 12, "inject wdt_apb"); clear_alarm("wdt_apb");
    for (int i = 0; i < 2; i++) begin inject(6, i, 1, ""); want_alarm(9'h040, 20, $sformatf("inject wdt_dma %0d", i)); clear_alarm("wdt_dma"); chk({cap_req, cmp_req} === 2'b00, "req during the injection"); end
    for (int i = 0; i < 2; i++) begin
      inject(7, i, 1, ""); tclk(4); chk(alarm_p === 1'b0, "bus code acts before the next access");
      if (i == 1) begin rdc(A_VER); chk(rd == 32'h1700, "read while a write code error is armed"); rdc(A_ISTS); chk(rd == 32'h1, "armed state"); end
      apb(1'b1, A_INJ, 32'd0); chk(err, "no PSLVERR for the injected bus code"); want_alarm(9'h080, 12, $sformatf("inject bus_edc %0d", i)); clear_alarm("bus_edc");
    end
    rcode_ok = 1'b1; rcode_bad = 0; inject(7, 2, 1, ""); apb(1'b0, A_VER, 32'd0); chk(rcode_bad == 1, "read code not inverted"); chk(rd == 32'h1700, "read data changed"); rcode_ok = 1'b0;
    rdc(A_ALM); chk(rd == 32'd0, "alarm for the read code");
    if (TB_ASIL == 2) for (int i = 0; i < TB_CAP; i++) begin inject(8, i, 1, ""); want_alarm(9'h100, 12, $sformatf("inject capture %0d", i)); clear_alarm("capture"); end
    rdc(A_ISTS); chk(rd == 32'd0, $sformatf("status %h at the end", rd));
    rdc(A_PER); chk(rd == 32'd99, "an injection changed a register");
  endtask

  // Every bit of every comparator. Hypotheses: a bit of a compared group is not connected, a result
  // of eight bits is lost on the way to the alarm, a pin or a record has no check of its own.
  // Inverts one bit of the copy side for one clock; the result must be high in exactly one clock.
  `define WALK(C, MSG) \
    for (int b = 0; b < $bits(C.i_copy); b++) begin \
      @(negedge clk_tmr); fi_v = '0; fi_v = C.i_copy; fi_v[b] = ~fi_v[b]; force C.i_copy = fi_v; \
      @(negedge clk_tmr); release C.i_copy; fi_placed++; \
      chk(C.o_mismatch === 1'b0, $sformatf("%s: early result for bit %0d", MSG, b)); \
      @(negedge clk_tmr); chk(C.o_mismatch === 1'b1, $sformatf("%s: bit %0d is not compared", MSG, b)); \
      if (C.o_mismatch === 1'b1) fi_detected++; \
      @(negedge clk_tmr); chk(C.o_mismatch === 1'b0, $sformatf("%s: result stays after bit %0d", MSG, b)); \
    end
`ifdef TB_ASIL_D
  // Stuck level at the second synchronizer of pin fi_pin
  int fi_pin = 0; logic fi_lvl = 1'b0; event fi_pin_go, fi_pin_end;
  for (genvar g = 0; g < TB_CAP; g++) begin : gen_fi_pin
    always @(fi_pin_go)  if (fi_pin == g) force `SAFE_TOP.gen_asil_d.u_capture_sync_dup.gen_pin_check[g].w_dup_sync = fi_lvl;
    always @(fi_pin_end) if (fi_pin == g) release `SAFE_TOP.gen_asil_d.u_capture_sync_dup.gen_pin_check[g].w_dup_sync;
  end
`endif
  logic [2207:0] fi_w;
  wire [3:0][7:0] v_stage_chk = {`SAFE_TOP.u_rec_crc_chk.gen_cmp_chk[3].w_stage_chk, `SAFE_TOP.u_rec_crc_chk.gen_cmp_chk[2].w_stage_chk,
                                 `SAFE_TOP.u_rec_crc_chk.gen_cmp_chk[1].w_stage_chk, `SAFE_TOP.u_rec_crc_chk.gen_cmp_chk[0].w_stage_chk};
  task automatic t_every_bit();
    bit e, ok; logic [63:0] v;
    alarm_ok = 1'b1; reset_all(); wr(A_SLVL, {24'd0, LP_SAFE}); tclk(6);
    // The pins are compared only while they follow the timer, so the alarm is cleared for each bit.
    for (int b = 0; b < TB_OUT; b++) begin
      @(negedge clk_tmr); fi_v = '0; fi_v = `SAFE_TOP.u_dcls_core.u_cmp_pin.i_copy; fi_v[b] = ~fi_v[b];
      force `SAFE_TOP.u_dcls_core.u_cmp_pin.i_copy = fi_v; @(negedge clk_tmr); release `SAFE_TOP.u_dcls_core.u_cmp_pin.i_copy; fi_placed++;
      want_alarm(9'h001, 8, $sformatf("pin %0d", b)); clear_alarm($sformatf("pin %0d", b));
    end
    `WALK(`SAFE_TOP.u_dcls_core.u_cmp_cap, "count and capture events")
    `WALK(`SAFE_TOP.u_dcls_core.u_cmp_pwm, "PWM-input results")
    `WALK(`SAFE_TOP.u_dcls_core.u_cmp_sts, "status words")
    `WALK(`SAFE_TOP.u_dcls_core.u_cmp_irq, "interrupt flags")
    want_alarm(9'h001, 4, "timing core"); clear_alarm("timing core");
  `ifdef TB_ASIL_D
    `WALK(`SAFE_TOP.gen_asil_d.u_dcls_ctrl.u_cmp_apb, "APB control")
    `WALK(`SAFE_TOP.gen_asil_d.u_dcls_ctrl.u_cmp_fifo, "FIFO control")
    `WALK(`SAFE_TOP.gen_asil_d.u_dcls_ctrl.u_cmp_dma, "DMA control")
    `WALK(`SAFE_TOP.gen_asil_d.u_dcls_ctrl.u_cmp_strm, "stream beat")
    want_alarm(9'h010, 4, "control logic"); clear_alarm("control logic");
    // Each capture pin: a stuck level at both input levels, and the injection at both input levels
    for (int p = 0; p < TB_CAP; p++) for (int l = 0; l < 2; l++) begin
      pin(p, l[0]); tclk(8);
      inject(8, p, 1, ""); want_alarm(9'h100, 12, $sformatf("injection at pin %0d, level %0d", p, l)); clear_alarm("injection at a pin");
      @(negedge clk_tmr); fi_pin = p; fi_lvl = ~l[0]; ->fi_pin_go; fi_placed++;
      want_alarm(9'h100, 12, $sformatf("stuck pin %0d, level %0d", p, l));
      // An injection at a pin that is really wrong does not hide the error.
      inject(8, p, 1, ""); tclk(12); rdc(A_ALM); chk(rd == 32'h100, $sformatf("stuck pin %0d hidden by the injection", p));
      inject(8, (p + 1) % 8, 1, ""); tclk(12); rdc(A_ALM); chk(rd == 32'h100, $sformatf("stuck pin %0d hidden by another injection", p));
      ->fi_pin_end; tclk(8); wr(A_ALM, 32'h1ff); tclk(8); rdc(A_ALM); chk(rd == 32'd0, "alarm of a pin that is good again");
    end
    cap = '0; tclk(8);
  `endif
    // Each record of a full batch, in the staging area and while it waits for the update
    for (int k = 0; k < 8; k++) begin
      reset_all(); wr(A_SLVL, {24'd0, LP_SAFE});
      wrt(A_PER, 64'd999); wrt(A_CMP0, 64'd100); wr(A_CFG0, 32'h3); wr(A_DMA, dma_cfg(1, 4) & 32'hbf); wr(A_CTRL, 32'd1);
      wait_sig(1, 1'b1, 50, ok); chk(ok, "no compare request");
      for (int i = 0; i < 4; i++) begin rec((i == 0) ? 32'h08 : 32'h00, 64'd300 + i, e); chk(!e, "record of a full batch"); end
      if (k < 4) `FLIP(dut.u_rec_mem.reg_stage, 2208'd1 << ((k % 4) * (32 + TB_W) + 5 * k + 2))
      ack_cmp();
      if (k >= 4) `FLIP(dut.u_rec_mem.reg_batch, 2208'd1 << ((k % 4) * (32 + TB_W) + 3 * k))
      want_alarm(9'h008, 12, $sformatf("record %0d of a full batch, waiting %0d", k % 4, k / 4)); tclk(1100);
      chk(dut.u_core.u_timer_counter.reg_period_active[31:0] == 32'd999 && dut.u_core.w_compare_active[0][31:0] == 32'd100, "a refused batch changed a value");
    end
    // Every bit of every record of a full batch, also the reserved tag bits, which are 0 without a fault.
    // Hypothesis: a stored bit takes no part in the code. The bits are flipped and restored between two
    // clock edges, and the result of the check of that record is read.
    reset_all(); wr(A_SLVL, {24'd0, LP_SAFE});
    wrt(A_PER, 64'd999); wr(A_CFG0, 32'h3); wr(A_DMA, dma_cfg(1, 4) & 32'hbf); wr(A_CTRL, 32'd1);
    wait_sig(1, 1'b1, 50, ok); chk(ok, "no compare request");
    for (int i = 0; i < 4; i++) begin rec(32'h00, 64'haaaa_5555_1234_8000 ^ {4{16'(i)}}, e); chk(!e, "record of a full batch"); end
    tclk(4); @(negedge clk_tmr); fi_w = '0; fi_w = dut.u_rec_mem.reg_stage;
    for (int b = 0; b < 4 * (32 + TB_W); b++) begin
      fi_v = fi_w ^ (2208'd1 << b); force dut.u_rec_mem.reg_stage = fi_v; #0.004;
      for (int r = 0; r < 4; r++)
        chk((v_stage_chk[r] !== `SAFE_TOP.u_rec_crc_chk.i_stage_code[r]) === (r == b / (32 + TB_W)), $sformatf("check of staged record %0d, wrong bit %0d", r, b));
      fi_placed++; fi_detected++;
    end
    fi_v = fi_w; force dut.u_rec_mem.reg_stage = fi_v; #0.004; release dut.u_rec_mem.reg_stage;
    ack_cmp(); tclk(4); chk(dut.w_upd_valid === 1'b1, "the batch does not wait"); @(negedge clk_tmr); fi_w = '0; fi_w = dut.u_rec_mem.reg_batch;
    for (int b = 0; b < 4 * (32 + TB_W); b++) begin
      fi_v = fi_w ^ (2208'd1 << b); force dut.u_rec_mem.reg_batch = fi_v; #0.004;
      chk(`SAFE_TOP.u_rec_crc_chk.w_batch_bad === 4'(1 << (b / (32 + TB_W))), $sformatf("check of the waiting batch %b, wrong bit %0d", `SAFE_TOP.u_rec_crc_chk.w_batch_bad, b));
      fi_placed++; fi_detected++;
    end
    fi_v = fi_w; force dut.u_rec_mem.reg_batch = fi_v; #0.004; release dut.u_rec_mem.reg_batch;
    tclk(4); chk(alarm_p === 1'b0, "alarm although each bit was restored");
    // Watchdogs with long limits; the counters are placed close to the limit. Hypothesis: the upper
    // counter or limit bits do not count, so a long limit acts early or never.
    for (int k = 0; k < 5; k++) begin
      reset_all(); wr(A_SLVL, {24'd0, LP_SAFE});
      v = (k == 0) ? 64'h55_5555 : (k == 1) ? 64'haa_aaaa : (k == 2) ? 64'hff_fff0 : (k == 3) ? 64'h80_0000 : 64'h7f_ffff;
      wr(A_WAPB, v[31:0]); wr(A_WDMA, v[31:0]); wrt(A_PER, 64'd999);
      force dut.w_csr_pready = 1'b0;
      fork
        apb(1'b0, A_VER, 32'd0);
        begin
          tclk(20); @(negedge clk_tmr); fi_v = '0; fi_v[23:0] = v[23:0] - 24'd40; force `SAFE_TOP.u_wdt.reg_apb_cnt = fi_v[23:0]; #0.5; release `SAFE_TOP.u_wdt.reg_apb_cnt;
          tclk(36); chk(alarm_p === 1'b0 && pready === 1'b0, $sformatf("access ended before the limit %h", v[23:0]));
          want_alarm_only(16, $sformatf("APB limit %h", v[23:0]));
        end
      join
      release dut.w_csr_pready; chk(err, "no PSLVERR at a long limit"); reset_all();
      wr(A_SLVL, {24'd0, LP_SAFE}); wr(A_WDMA, v[31:0]); wrt(A_PER, 64'd999); wr(A_CFG0, 32'h11); wr(A_CTRL, 32'd1);
      wr(A_DMA, 32'hc0); edges(1); wait_sig(0, 1'b1, 80, ok); chk(ok, "no capture request"); wait_sig(1, 1'b1, 80, ok); chk(ok, "no compare request");
      @(negedge clk_tmr); force `SAFE_TOP.u_wdt.gen_dma_cnt[0].reg_dma_cnt = fi_v[23:0]; force `SAFE_TOP.u_wdt.gen_dma_cnt[1].reg_dma_cnt = fi_v[23:0]; #0.5;
      release `SAFE_TOP.u_wdt.gen_dma_cnt[0].reg_dma_cnt; release `SAFE_TOP.u_wdt.gen_dma_cnt[1].reg_dma_cnt;
      tclk(36); chk(alarm_p === 1'b0, $sformatf("DMA alarm before the limit %h", v[23:0]));
      want_alarm(9'h040, 16, $sformatf("DMA limit %h", v[23:0]));
    end
    reset_all();
    // The three safety settings with random words. Hypothesis: a stored code or a mask of one of them is
    // wrong for some value; the code check runs in every clock and the read code in every access.
    wr(A_WAPB, 32'd0); wr(A_WDMA, 32'd0); alarm_ok = 1'b0;
    for (int k = 0; k < 120; k++) begin
      logic [31:0] y [3];
      y[0] = $urandom & {24'd0, 8'((1 << TB_OUT) - 1)};
      y[1] = $urandom & 32'h00ff_ffff; y[2] = $urandom & 32'h00ff_ffff;
      if (k == 0) begin y[1] = 32'h00ff_ffff; y[2] = 32'h00ff_ffff; end
      if (k > 1) begin y[1][12] = 1'b1; y[2][12] = 1'b1; end    // no limit that this test reaches
      if (k == 1) begin y[1] = 32'd0; y[2] = 32'd0; end
      wr(A_SLVL, y[0]); wr(A_WAPB, y[1]); wr(A_WDMA, y[2]);
      rdc(A_SLVL); chk(rd == y[0], $sformatf("safe level reads %h, expected %h", rd, y[0]));
      rdc(A_WAPB); chk(rd == y[1], $sformatf("APB limit reads %h, expected %h", rd, y[1]));
      rdc(A_WDMA); chk(rd == y[2], $sformatf("DMA limit reads %h, expected %h", rd, y[2]));
    end
    reset_all();
  endtask
  task automatic want_alarm_only(input int max, input string msg);
    int n;
    n = 0;
    while (alarm_p !== 1'b1 && n < max) begin @(posedge clk_tmr); #0.1; n++; end
    chk(alarm_p === 1'b1, $sformatf("no alarm: %s", msg)); if (alarm_p === 1'b1) fi_detected++;
  endtask
`endif

  task automatic t_safe(input int n);
    if (TB_ASYNC != 0 && n != 223) skipped = 1'b1;
    else case (n)
      223, 224, 330, 331: begin job = n; wait (job == 0); end
`ifdef TB_ASIL_B
      225, 226, 227, 228, 229, 230, 231, 232, 332: begin job = n; wait (job == 0); end
`endif
      default: skipped = 1'b1;
    endcase
    if (fi_placed != 0) $display("  INFO faults placed %0d, alarms seen %0d", fi_placed, fi_detected);
  endtask
  // One process for each test, see job in tb_timer_top.sv
  initial forever begin wait (job == 223); t_safe_id(); job = 0; end
  initial forever begin wait (job == 224); t_legal_random(500, 1); job = 0; end
  initial forever begin wait (job == 330); t_legal_random(900, 2); job = 0; end
  initial forever begin wait (job == 331); t_legal_random(300, 77); job = 0; end
`ifdef TB_ASIL_B
  initial forever begin wait (job == 225); t_dcls_faults(); job = 0; end
  initial forever begin wait (job == 226); t_csr_faults(); job = 0; end
  initial forever begin wait (job == 227); t_rec_faults(); job = 0; end
  initial forever begin wait (job == 228); t_wdt(); job = 0; end
  initial forever begin wait (job == 229); t_bus_codes(); job = 0; end
  initial forever begin wait (job == 230); t_capture_dup(); job = 0; end
  initial forever begin wait (job == 231); t_alarm_out(); job = 0; end
  initial forever begin wait (job == 232); t_inject(); job = 0; end
  initial forever begin wait (job == 332); t_every_bit(); job = 0; end
`endif
