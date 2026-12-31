/*
 * Project      : Timer IP
 * Author       : Nguyen Quan (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-30
 * Description  : Reference model of the timing core and of the record path, written from
 *                spec/VLSIT_TIMER_HDS.md and not from the RTL. It runs next to the design in every
 *                test and compares in every clock. Intervals count down from their length, FIFOs are
 *                lists, and a batch is the list of words that the bus transferred, so that a mistake
 *                in the RTL is not repeated here.
 *                Core part: register values and pin levels in, all outputs of the core compared.
 *                Record part: APB and DMA pins in, records, order, levels and errors compared.
 */
`timescale 1ns/1ps

module tb_timer_model #(
  parameter int W   = 32,
  parameter int CAP = 4,
  parameter int OUT = 4
) (
  input wire clk, input wire rst_n, input wire clk_apb, input wire rst_n_apb,
  // Register values and events at the core
  input wire wr_en, input wire [15:0] wr_addr, input wire rd_en, input wire [15:0] rd_addr,
  input wire [4:0] ctrl, input wire [7:0][24:0] ch_cfg, input wire [19:0] pi_cfg, input wire [7:0] dma_cfg,
  input wire [W-1:0] period, input wire [15:0] psc,
  input wire [7:0][W-1:0] cmp, input wire [7:0][W-1:0] tout, input wire [7:0][W-1:0] ow,
  input wire [39:0] raw, input wire [39:0] irq_en, input wire [39:0] irq_inj, input wire [7:0] pi_sts,
  // Pins
  input wire [7:0] cap_pin, input wire halt_pin, input wire [7:0] cap_sync, input wire halt_sync, input wire [OUT-1:0] tch, input wire irq, input wire pins_safe,
  input wire psel, input wire penable, input wire pwrite, input wire pready, input wire pslverr,
  input wire [15:0] paddr, input wire [31:0] pwdata, input wire [31:0] prdata, input wire [3:0] pstrb,
  input wire cap_req, input wire cap_ack, input wire cmp_req, input wire cmp_ack,
  // Outputs of the core
  input wire [W-1:0] d_count, input wire d_commit, input wire [7:0] d_cap_event, input wire [7:0] d_cap_rising,
  input wire [39:0] d_raw_set, input wire [7:0] d_pi_set, input wire [39:0] d_irq_sts, input wire [OUT-1:0] d_nxt,
  input wire [7:0] d_busy, input wire [7:0] d_armed, input wire [63:0] d_cnt_read,
  input wire [3:0][W-1:0] d_pper, input wire [3:0][W-1:0] d_pwid,
  // Observed points of the record path: queue write, flush, applied batch and status
  input wire d_qwr, input wire [2:0] d_qsel, input wire [W+31:0] d_qdata,
  input wire d_flush, input wire d_fbusy, input wire [31:0] d_lvl, input wire [11:0] d_dlvl,
  input wire d_uvalid, input wire [2:0] d_ucount, input wire [3:0][4:0] d_utag, input wire [3:0][W-1:0] d_uval,
  input wire cpu_pop, input wire d_bcopy
);
  localparam int N = (CAP > OUT) ? CAP : OUT;
  typedef logic [W-1:0] val_t;
  bit on   = 1'b0;           // core compare enabled
  bit on_r = 1'b0;           // record compare enabled
  int bad = 0, clocks = 0;
  int n_cap = 0, n_ovf = 0, n_upd = 0, n_opm = 0, n_tout = 0, n_pwm = 0, n_batch = 0, n_rec = 0, n_poke = 0;

  task automatic miss(input string what, input logic [63:0] got, input logic [63:0] want);
    bad++;
    if (bad <= 12) $display("  MODEL @%0t %s = %h, expected %h", $time, what, got, want);
  endtask

  // ------------------------------------------------------------------ timing core
  // Shadow values: 0 PERIOD, 1..8 compare, 9..16 one-pulse width, 17..24 timeout, 25 prescaler
  val_t        sh_new [26];            // complete value that waits
  val_t        sh_act [26];            // value in use
  bit          sh_wait [26], sh_lo [26], sh_hi [26];
  bit          wr_q; logic [15:0] ad_q;
  bit          en_q;
  val_t        cnt; logic [16:0] div;   // div: clocks since the last tick
  logic [7:0]  sy1; bit ha1;                             // synchronized pins in this clock
  logic [8:0]  ph0, ph1, ph2, syn;                       // pin levels of the last clocks
  int          smp [8], run_n [8];
  logic [7:0]  lvl, up, dn;
  bit [7:0]    cst, opm_q, arm, armcmd_q, tact, tdone, tev;
  int          ost [8];                 // 0 idle, 1 delay, 2 pulse
  val_t        oleft [8], owid [8], tleft [8];
  bit [3:0]    pprev, phs, phw, pval, pmeas, pcom, povr, pvq;
  val_t        pel [4], plw [4], pper [4], pwid [4];
  logic [63:0] snap; bit snap_v;
  logic [OUT-1:0] nxt_q;

  function automatic logic [15:0] sh_addr(input int i);
    sh_addr = (i == 0) ? 16'h0004 : (i <= 8) ? 16'(16'h0038 + 8 * (i - 1)) :
              (i <= 16) ? 16'(16'h0134 + 8 * (i - 9)) : (i <= 24) ? 16'(16'h00ac + 8 * (i - 17)) : 16'h000c;
  endfunction

  bit run, hlt, load, tick, term, upd, com, lo, hi, full, acc, ed_c, ed_t, act, st_e, en_e, res;
  bit [7:0] av, ce, cr, cme, x_busy, x_arm, wkill;
  bit [3:0] pen;
  logic [7:0] ovf_x;
  val_t npval [26]; bit nup [26];
  val_t w_eff; logic [OUT-1:0] x_nxt; logic [7:0] x_all; logic [39:0] x_raw; bit l; int m, p, ts, per_s;
  logic [63:0] x_rd;

  task automatic core_reset();
    for (int i = 0; i < 26; i++) begin sh_new[i] = '0; sh_act[i] = '0; sh_wait[i] = 0; sh_lo[i] = 0; sh_hi[i] = 0; end
    wr_q = 0; ad_q = '0; en_q = 0; cnt = '0; div = '0; ph0 = '0; ph1 = '0; ph2 = '0; lvl = '0; up = '0; dn = '0;
    cst = '0; opm_q = '0; arm = '1; armcmd_q = '0; tact = '0; tdone = '0; tev = '0;
    for (int i = 0; i < 8; i++) begin smp[i] = 0; run_n[i] = 0; ost[i] = 0; oleft[i] = '0; owid[i] = '0; tleft[i] = '0; end
    pprev = '0; phs = '0; phw = '0; pval = '0; pmeas = '0; pcom = '0; povr = '0; pvq = '0;
    for (int i = 0; i < 4; i++) begin pel[i] = '0; plw[i] = '0; pper[i] = '0; pwid[i] = '0; end
    snap = '0; snap_v = 0; nxt_q = '0;
  endtask

  logic [24:0] cf [8]; logic [4:0] ut;                  // settings of the channels, one tag
  task automatic core_step();
    // The synchronizer is allowed to show a pin change after two or after three clock edges.
    sy1 = cap_sync; ha1 = halt_sync; syn = {halt_sync, cap_sync};
    if (on && ((syn & ~(ph1 | ph2)) != '0 || (~syn & ph1 & ph2) != '0)) miss("synchronized pins", 64'(syn), 64'(ph1));
    for (int i = 0; i < 8; i++) cf[i] = ch_cfg[i];
    run  = ctrl[0] & en_q;
    hlt  = ha1 & ctrl[4];
    load = !run | ctrl[3];
    tick = run & !hlt & !ctrl[3] & (div >= {1'b0, sh_act[25][15:0]});
    term = ctrl[1] ? (cnt == '0) : (cnt >= sh_act[0]);
    upd  = tick & term;
    com  = (upd | load) & !ctrl[2];
    for (int k = 0; k < 4; k++) pen[k] = pi_cfg[5*k+4] & (N >= 2*k + 2);
    // Values from an accepted DMA batch: the last record of a target counts.
    for (int i = 0; i < 26; i++) begin nup[i] = 0; npval[i] = '0; end
    if (d_uvalid && com) begin
      n_upd++;
      for (int r = 0; r < d_ucount && r < 4; r++) begin
        ut = d_utag[r];
        case (ut[4:3])
          2'd0: m = 1 + ut[2:0];
          2'd1: m = 0;
          2'd2: m = 25;
          default: m = 9 + ut[2:0];
        endcase
        nup[m] = 1; npval[m] = d_uval[r];
      end
    end
    // Channels: events and levels of this clock
    x_all = '0; ce = '0; cr = '0; cme = '0; wkill = '0;
    for (int i = 0; i < 8; i++) begin
      av[i] = (i < N) & !pen[i/2];
      act   = av[i] & run; m = cf[i][2:0]; ts = cf[i][22:20];
      case (cf[i][4:3])
        2'd0: begin ed_c = up[i]; ed_t = (ts < CAP) & up[ts]; end
        2'd1: begin ed_c = dn[i]; ed_t = (ts < CAP) & dn[ts]; end
        2'd2: begin ed_c = up[i] | dn[i]; ed_t = (ts < CAP) & (up[ts] | dn[ts]); end
        default: begin ed_c = 0; ed_t = 0; end
      endcase
      ce[i]  = act & (m == 1) & ed_c;
      cr[i]  = ce[i] & up[i];
      cme[i] = act & tick & (m == 2 || m == 3) & (cnt == sh_act[1+i]);
      x_busy[i] = (ost[i] != 0);
      x_arm[i]  = act & (m == 4) & opm_q[i] & arm[i] & (ost[i] == 0);
      case (m)
        2: l = act ? (cst[i] ^ cf[i][14]) : cf[i][15];
        3: l = act ? ((ctrl[1] ? (cnt <= sh_act[1+i]) : (cnt < sh_act[1+i])) ^ cf[i][14]) : cf[i][15];
        4: l = act ? ((ost[i] == 2) ^ cf[i][14]) : cf[i][15];
        default: l = cf[i][15];
      endcase
      x_all[i] = cf[i][16] ? cf[i][17] : l;
      wkill[i] = x_arm[i] & ed_t;      // trigger accepted in this clock
    end
    x_nxt = x_all[OUT-1:0];
    x_raw = {pmeas, d_raw_set[35:33], upd, tev, cme, d_raw_set[15:8], ce} | irq_inj;
    x_rd  = (W == 64 && snap_v && !(rd_en && rd_addr == 16'h0078)) ? snap : {32'd0, cnt[31:0]};
    if (W == 64 && snap_v) x_rd[63:32] = snap[63:32];
    if (on) begin
      clocks++;
      if (d_count  !== cnt)   miss("count", 64'(d_count), 64'(cnt));
      if (d_commit !== com)   miss("commit event", 64'(d_commit), 64'(com));
      if (d_cap_event !== ce) miss("capture events", 64'(d_cap_event), 64'(ce));
      if (d_cap_rising !== cr) miss("capture edge type", 64'(d_cap_rising), 64'(cr));
      if (d_raw_set !== x_raw) miss("interrupt set events", 64'(d_raw_set), 64'(x_raw));
      if (d_pi_set !== {povr, pcom}) miss("PWM-input status set", 64'(d_pi_set), 64'({povr, pcom}));
      if (d_irq_sts !== (raw & irq_en) || irq !== |(raw & irq_en)) miss("interrupt status", 64'(d_irq_sts), 64'(raw & irq_en));
      if (d_nxt !== x_nxt)    miss("next pin level", 64'(d_nxt), 64'(x_nxt));
      if (!pins_safe && tch !== nxt_q) miss("pin level", 64'(tch), 64'(nxt_q));
      if (d_busy !== x_busy)  miss("one-pulse busy", 64'(d_busy), 64'(x_busy));
      if (d_armed !== x_arm)  miss("one-pulse armed", 64'(d_armed), 64'(x_arm));
      if (d_cnt_read !== x_rd) miss("count register", d_cnt_read, x_rd);
      for (int k = 0; k < 4; k++) begin
        if (d_pper[k] !== pper[k]) miss("PWM-input period", 64'(d_pper[k]), 64'(pper[k]));
        if (d_pwid[k] !== pwid[k]) miss("PWM-input width", 64'(d_pwid[k]), 64'(pwid[k]));
      end
    end
    nxt_q = x_nxt;
    // ---------------------------------------------------------------- next state
    if (rd_en && rd_addr == 16'h0078) begin snap = 64'(cnt); snap_v = 1; end
    else if (rd_en && rd_addr == 16'h007c) snap_v = 0;
    for (int i = 0; i < 8; i++) begin
      act = av[i] & run; m = cf[i][2:0];
      // Capture timeout: ticks left until the report
      tev[i] = 0;
      if (!act || m != 1 || !cf[i][18]) begin tact[i] = 0; tdone[i] = 0; end
      else if (ce[i] || (!tact[i] && !cf[i][19] && sh_new[17+i] != '0)) begin
        tleft[i] = sh_new[17+i]; tact[i] = (tleft[i] != '0); tdone[i] = 0;
      end else if (tact[i] && !tdone[i] && tick) begin
        tleft[i] = tleft[i] - 1'b1;
        if (tleft[i] == '0) begin tdone[i] = 1; tev[i] = 1; n_tout++; end
      end
      // Compare level
      if (!act || m != 2) cst[i] = 0;
      else if (cme[i]) cst[i] = (cf[i][13:12] == 0) ? 1'b1 : (cf[i][13:12] == 1) ? 1'b0 :
                                (cf[i][13:12] == 2) ? ~cst[i] : cst[i];
      // One pulse: ticks left of the delay or of the pulse
      acc = wkill[i];
      w_eff = sh_wait[9+i] ? sh_new[9+i] : sh_act[9+i];
      st_e = act & (m == 4);
      if (!st_e) begin ost[i] = 0; arm[i] = 1; end
      else if (!opm_q[i]) begin arm[i] = !cf[i][23]; ost[i] = 0; end
      else if (acc) begin
        n_opm++;
        arm[i] = 0; owid[i] = (w_eff == '0) ? val_t'(1) : w_eff;
        if (sh_act[1+i] == '0) begin ost[i] = 2; oleft[i] = owid[i]; end
        else begin ost[i] = 1; oleft[i] = sh_act[1+i]; end
      end else begin
        if (ost[i] == 0 && cf[i][23] && cf[i][24] && !armcmd_q[i]) arm[i] = 1;
        if (ost[i] != 0 && tick) begin
          oleft[i] = oleft[i] - 1'b1;
          if (oleft[i] == '0) begin
            if (ost[i] == 1) begin ost[i] = 2; oleft[i] = owid[i]; end
            else begin ost[i] = 0; if (!cf[i][23]) arm[i] = 1; end
          end
        end
      end
      opm_q[i] = st_e; armcmd_q[i] = cf[i][24];
    end
    // PWM input: intervals from start edge to start edge
    for (int k = 0; k < 4; k++) begin
      p = pi_cfg[5*k +: 3]; l = lvl[p] ^ pi_cfg[5*k+3];
      en_e = pen[k] & run & (p < CAP);
      pmeas[k] = 0; pcom[k] = 0; povr[k] = 0;
      res = pvq[k] & !pi_sts[k];
      if (res) pval[k] = 0;
      if (en_e && l && !pprev[k]) begin
        if (phs[k] && phw[k]) begin
          pmeas[k] = 1; n_pwm++;
          if (pval[k]) povr[k] = 1;
          else begin pval[k] = 1; pcom[k] = 1; pper[k] = pel[k]; pwid[k] = plw[k]; end
        end
        phs[k] = 1; phw[k] = 0; pel[k] = val_t'(tick);
      end else begin
        if (en_e && !l && pprev[k] && phs[k]) begin plw[k] = pel[k]; phw[k] = 1; end
        if (tick && pel[k] != '1) pel[k] = pel[k] + 1'b1;
      end
      if (!en_e) begin phs[k] = 0; phw[k] = 0; end
      pprev[k] = l; pvq[k] = pi_sts[k];
    end
    // Values: a batch or a waiting value is applied; the width value at a trigger
    for (int i = 0; i < 26; i++) begin
      if (i >= 17 && i <= 24) begin end
      else if (i >= 9 && i <= 16) begin
        if (wkill[i-9] && sh_wait[i]) begin sh_act[i] = sh_new[i]; sh_wait[i] = 0; end
        if (nup[i]) sh_act[i] = npval[i];
      end else if (com) begin
        if (nup[i]) sh_act[i] = npval[i]; else if (sh_wait[i]) sh_act[i] = sh_new[i];
        sh_wait[i] = 0;
      end
      // A register write completes a value; with 64 bits both halves are needed.
      lo = wr_q & (ad_q == sh_addr(i)); hi = wr_q & (ad_q == sh_addr(i) + 16'd4) & (i != 25);
      if (W == 64 && i != 25) begin sh_lo[i] |= lo; sh_hi[i] |= hi; full = sh_lo[i] & sh_hi[i]; end
      else full = lo;
      if (full) begin
        sh_lo[i] = 0; sh_hi[i] = 0; sh_wait[i] = 1;
        sh_new[i] = (i == 0) ? period : (i <= 8) ? cmp[i-1] : (i <= 16) ? ow[i-9] : (i <= 24) ? tout[i-17] : val_t'(psc);
      end
    end
    // Counter with the values that were just applied
    if (ctrl[0] && load) begin cnt = ctrl[1] ? sh_act[0] : '0; div = '0; end
    else if (tick) begin cnt = term ? (ctrl[1] ? sh_act[0] : '0) : ctrl[1] ? cnt - 1'b1 : cnt + 1'b1; div = '0; end
    else if (run && !hlt) div = div + 1'b1;
    en_q = ctrl[0];
    // Input filter: the level changes after sample_n + 1 equal samples in a row
    up = '0; dn = '0;
    for (int i = 0; i < 8; i++) begin
      per_s = (cf[i][7:5] <= 5) ? (1 << cf[i][7:5]) : 1;
      smp[i]++;
      if (smp[i] >= per_s) begin
        smp[i] = 0;
        if (sy1[i] == lvl[i]) run_n[i] = 0;
        else begin
          run_n[i]++;
          if (run_n[i] > cf[i][11:8]) begin lvl[i] = sy1[i]; run_n[i] = 0; up[i] = sy1[i]; dn[i] = !sy1[i]; end
        end
      end
    end
    ph2 = ph1; ph1 = ph0; ph0 = {halt_pin, cap_pin};
    wr_q = wr_en; ad_q = wr_addr;
  endtask

  // ------------------------------------------------------------------ record path
  typedef logic [W+31:0] rec_t;                       // tag above the value
  rec_t chq [8][4]; int chn [8]; int wait_g [8];
  bit was_full [8]; bit drop [8]; int n_early = 0, n_reuse = 0;
  //     // channel FIFOs and grants to others while waiting
  rec_t shq [4];    int shn;                          // shared queue
  rec_t bur [4];    int burn, burr, burb;             // burst: records, read index, beat
  rec_t bat [4];    int batn, batb, batx; bit batbad, batopen, batwait, req_q, creq_q, uv_q;
  logic [7:0] dcfg_q = '0;   // tmr_dma before the last clock edge
  // Words taken in the first clock of a request, and requests on the clock edge of a new record count
  int n_first = 0, n_cfgedge = 0;
  logic [31:0] tg; logic [63:0] vv, vc; rec_t rr, rb; bit ok_t; int kx;
  int dperr_x;                                        // expected protocol errors since the last check
  bit [39:0] raw_q, set_q;

  task automatic rec_reset();
    for (int i = 0; i < 8; i++) begin chn[i] = 0; wait_g[i] = 0; was_full[i] = 0; end
    shn = 0; burn = 0; burr = 0; burb = 0; batn = 0; batb = 0; batx = 1; batbad = 0; batopen = 0; batwait = 0;
    req_q = 0; creq_q = 0; dcfg_q = dma_cfg; uv_q = 0; dperr_x = 0; raw_q = '0; set_q = '0;
  endtask

  // Timer clock: records from the pins to the shared queue and to the burst
  task automatic rec_step();
    // A flag set by an event stays set, also when software clears it in the same clock.
    if ((raw & set_q) !== set_q) miss("interrupt flag after its event", 64'(raw), 64'(set_q));
    if ((raw & ~raw_q & ~set_q) !== '0) miss("interrupt flag without an event", 64'(raw), 64'(raw_q | set_q));
    raw_q = raw; set_q = d_raw_set;
    if (d_flush) begin
      for (int i = 0; i < 8; i++) begin chn[i] = 0; wait_g[i] = 0; was_full[i] = 0; end
      shn = 0; burn = 0; burr = 0; burb = 0;
    end else if (!d_fbusy) begin
      for (int i = 0; i < 8; i++) begin
        if (d_lvl[4*i +: 4] !== 4'(chn[i])) miss($sformatf("level of channel %0d", i), 64'(d_lvl[4*i +: 4]), 64'(chn[i]));
      end
      if (d_dlvl[2:0] !== 3'(shn)) miss("level of the shared queue", 64'(d_dlvl[2:0]), 64'(shn));
      if (d_qwr) begin
        kx = d_qsel; n_rec++;
        if (chn[kx] == 0) miss("queue write without a record of channel", 64'(kx), 64'd0);
        else begin
          rr = chq[kx][0];
          if (d_qdata !== rr) miss($sformatf("record of channel %0d", kx), 64'(d_qdata), 64'(rr));
          if (shn >= 4) miss("queue write while full", 64'(shn), 64'd3);
        end
        for (int i = 0; i < 8; i++) if (i != kx && chn[i] != 0) begin
          wait_g[i]++;
          if (wait_g[i] > 8) miss($sformatf("channel %0d waits for more than one round", i), 64'(wait_g[i]), 64'd8);
        end
        wait_g[kx] = 0;
      end
      for (int i = 0; i < 8; i++) begin
        // An edge is lost only while four records are stored. An edge in the clock after a read of a
        // full FIFO is stored (BUG-005); n_reuse counts these edges.
        drop[i] = ce[i] && (chn[i] == 4);
        if ((d_raw_set[8+i] & ~irq_inj[8+i]) !== (drop[i] && !irq_inj[8+i]))
          miss($sformatf("overflow of channel %0d with %0d records", i, chn[i]), 64'(d_raw_set[8+i]), 64'(drop[i]));
        if (ce[i]) begin
          n_cap++;
          if (drop[i]) n_ovf++;
          if (was_full[i] && chn[i] != 4) begin n_reuse++; if (d_raw_set[8+i]) n_early++; end
        end
        was_full[i] = (chn[i] == 4);
      end
      // Removals first, on the state before this clock
      if (cpu_pop) begin if (shn == 0) miss("pop of an empty queue", 64'd1, 64'd0); else begin shq[0] = shq[1]; shq[1] = shq[2]; shq[2] = shq[3]; shn--; end end
      if (d_bcopy) burst_in();
      if (d_qwr && chn[d_qsel] != 0) begin shq[shn] = rr; shn++; end
      for (int i = 0; i < 8; i++) if (ce[i] && !drop[i]) begin
        chq[i][chn[i]] = {27'd0, 1'b0, !cr[i], 3'(i), d_count}; chn[i]++;
      end
      if (d_qwr && chn[d_qsel] != 0) begin
        for (int j = 0; j < 3; j++) chq[d_qsel][j] = chq[d_qsel][j+1];
        chn[d_qsel]--;
      end
    end
    // A complete capture burst is released by its acknowledge.
    if (cap_req && cap_ack && burn != 0 && burr == burn && burb == 0) begin burn = 0; burr = 0; end
    // Compare/update batch
    batch_open();
    creq_q = cmp_req; dcfg_q = dma_cfg;
    if (d_uvalid && !uv_q) begin
      n_batch++;
      if (!batwait) miss("batch without a complete burst", 64'd1, 64'd0);
      if (d_ucount !== 3'(batx)) miss("records in the batch", 64'(d_ucount), 64'(batx));
      for (int r = 0; r < batx; r++) begin
        if (d_utag[r] !== bat[r][W +: 5]) miss("tag of a batch record", 64'(d_utag[r]), 64'(bat[r][W +: 5]));
        if (d_uval[r] !== bat[r][W-1:0]) miss("value of a batch record", 64'(d_uval[r]), 64'(bat[r][W-1:0]));
      end
      batwait = 0;
    end
    uv_q = d_uvalid;
    if (cmp_req && cmp_ack && batopen) begin
      batopen = 0;
      batwait = (batn == batx) && !batbad && batb == 0;
    end
  endtask

  // One record enters the burst; called for each copy.
  task automatic burst_in();
    if (shn == 0) miss("burst copy of an empty queue", 64'd1, 64'd0);
    else if (burn >= 4) miss("burst copy into a full burst", 64'(burn), 64'd3);
    else begin bur[burn] = shq[0]; burn++; shq[0] = shq[1]; shq[1] = shq[2]; shq[2] = shq[3]; shn--; end
  endtask

  // A new request opens a batch. The record count is the one before the clock edge of the request: a write to
  // tmr_dma that lands on the same edge counts for the next batch.
  task automatic batch_open();
    if (cmp_req && !creq_q) begin batopen = 1; batn = 0; batb = 0; batbad = 0; batx = 1 + dcfg_q[3:2]; creq_q = 1; n_cfgedge += int'(dcfg_q[3:2] != dma_cfg[3:2]); end
  endtask

  // Bus transfers on the stream ports. The first word can be taken in the first clock of the request.
  logic [31:0] xw;
  always @(negedge clk_apb) if (on_r && rst_n_apb && psel && penable && pready) begin
    if (paddr == 16'h0200 && !pwrite && !pslverr) begin
      if (burr >= burn) miss("record word without a record", 64'(prdata), 64'd0);
      else begin
        rb = bur[burr]; vc = 64'(rb[W-1:0]);
        xw = (burb == 0) ? rb[W +: 32] : (burb == 1) ? vc[31:0] : vc[63:32];
        if (prdata !== xw) miss($sformatf("word %0d of record %0d", burb, burr), 64'(prdata), 64'(xw));
        burb++;
        if (burb == 1 + W/32) begin burb = 0; burr++; end
      end
    end
    if (paddr == 16'h0204 && pwrite && !pslverr) begin
      n_first += int'(cmp_req && !creq_q); batch_open();
      if (batn >= batx) miss("word taken without room", 64'(batn), 64'(batx));
      else begin
        if (pstrb != 4'hf) miss("word taken with a missing strobe", 64'(pstrb), 64'hf);
        if (batb == 0) begin tg = pwdata; vv = '0; end
        else if (batb == 1) vv[31:0] = pwdata; else vv[63:32] = pwdata;
        batb++;
        if (batb == 1 + W/32) begin
          bat[batn] = {tg, vv[W-1:0]};
          case (tg[4:3])
            2'd0, 2'd3: ok_t = (tg[31:5] == '0) && (tg[2:0] < OUT);
            2'd1: ok_t = (tg[31:0] == 32'd8);
            default: ok_t = (tg[31:0] == 32'd16) && (vv[63:16] == '0);
          endcase
          if (!ok_t) batbad = 1;
          batb = 0; batn++;
        end
      end
    end
  end

  // After the pins changed at the falling edge and before the next rising edge
  always @(negedge clk) begin
    #0.2;
    if (!rst_n) begin core_reset(); rec_reset(); end
    else begin
      core_step();
      if (on_r) rec_step(); else rec_reset();
    end
  end
endmodule
