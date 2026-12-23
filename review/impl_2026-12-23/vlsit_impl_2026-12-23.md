# Implementation review of m_vlsit_timer - 2026-12-23

## 1. Summary

The Timer is **not ready** for integration. Code reading found 18 potential bugs. The most serious are: the async DMA stream returns wrong data (PB-01, PB-02), and the default 32-bit counter read returns an old value (PB-03). No full-timer simulation exists. This review did not run a simulation either; every bug below comes from the code.

| Item | Value |
|---|---|
| Design | `m_vlsit_timer` (015_Timer, commit b97f5fc, specification v0.21) |
| Review | Implementation review |
| Date | 2026-12-23 |
| Review items | 16 |
| Items with issues | 15 |
| Potential bugs | 18 |
| Findings | 8 |
| Critical | 1 |
| High | 2 |
| Medium | 1 |
| Low | 4 |
| Waivable | 0 |
| Fixable | 8 |
| Engineer confirmed | 26 |
| Pending confirmation | 0 |

The four severity rows count the findings (F). The potential bugs (PB) are: Critical 3, High 6, Medium 4, Low 5.

## 2. Review items

| Item | Title | Result | Related |
|---|---|---|---|
| RI-01 | Shared counter and prescaler | issue | PB-05 |
| RI-02 | Shadow commit and restart | issue | PB-04, F-004 |
| RI-03 | Counter read and snapshot | issue | PB-03 |
| RI-04 | Input synchronizer and filter | pass | none |
| RI-05 | Capture FIFO and overrun | issue | PB-14, F-003 |
| RI-06 | PWM-input measurement | issue | PB-06, PB-11, PB-13 |
| RI-07 | Capture timeout | issue | PB-15 |
| RI-08 | Compare and output action | issue | PB-05 |
| RI-09 | PWM generation and output control | issue | PB-09, PB-12 |
| RI-10 | One-pulse FSM | issue | F-008 |
| RI-11 | Capture DMA handshake | issue | PB-17, F-003 |
| RI-12 | Compare and update DMA | issue | PB-07, PB-08, PB-10, PB-16 |
| RI-13 | APB stream bridge | issue | PB-01, PB-02 |
| RI-14 | CSR access and interrupts | issue | PB-10 |
| RI-15 | Clock, reset and CDC | issue | PB-18, F-002 |
| RI-16 | Port list and parameters | issue | PB-13 |

### RI-01 Shared counter and prescaler

- Scope: §5.1, REQ-FUNC-001, REQ-CNT-001 to REQ-CNT-004
- RTL: `m_vlsit_timer_counter.sv:45-65`, `m_vlsit_timer_counter.sv:68-87`
- Behaviour: Reset clears the count, the prescaler and the active values. A tick occurs when the prescale count reaches the active prescaler, so the interval is PSC+1 clocks. Up mode counts to PERIOD and then loads 0. Down mode counts to 0 and then loads PERIOD, or the pending PERIOD at the same event. The compare with >= avoids a lock-up when PERIOD gets smaller. At the first tick after reset the active PERIOD is 0, so an update event is raised at once.
- Expected: Up counts 0 to PERIOD, down counts PERIOD to 0, and update is raised only on reload.
- Result: `issue`
- Related: PB-05

### RI-02 Shadow commit and restart

- Scope: REQ-CNT-005, REQ-PWM-002, REQ-PWM-003, REQ-TIME-001, §11.2
- RTL: `m_vlsit_timer_timing_stage.sv:47-87`, `m_vlsit_timer.sv:1349-1395`
- Behaviour: A write sets a pending flag. In the 64-bit profile both words must be written before the value is eligible, and a repeated value counts, because the write event is used. PERIOD, prescaler and compare commit at the same update event, so they are atomic while the timer runs. When the timer is stopped no update event can occur, so nothing is loaded before the restart. A write between two separate APB writes can also be split by an update event.
- Expected: Atomic commit while running, and loading before counting starts while disabled.
- Result: `issue`
- Related: PB-04, F-004

### RI-03 Counter read and snapshot

- Scope: REQ-PARAM-002, §11.4
- RTL: `m_vlsit_timer.sv:1282-1304`
- Behaviour: A read event at 0x0078 stores the 64-bit count and sets a valid flag. A read event at 0x007C clears the flag. In the 64-bit profile the low word is live and the high word comes from the snapshot, which is coherent. In the 32-bit profile the low word uses the stored snapshot when the flag is set, and software does not read the high word, so each read returns the count of the read before it.
- Expected: The 32-bit profile returns the current counter; the 64-bit profile returns a coherent pair.
- Result: `issue`
- Related: PB-03

### RI-04 Input synchronizer and filter

- Scope: REQ-CAP-001 to REQ-CAP-003, REQ-CAP-007
- RTL: `m_vlsit_timer_input_filter.sv:42-124`
- Behaviour: Each pin passes a two-stage synchronizer. The sample counter gives one sample per 1 to 32 clocks; codes 6 and 7 act as divider 1. A level that differs from the filtered level becomes the candidate and must be equal for sample_n+1 samples in a row. A sample equal to the filtered level restarts the count. Rising and falling are one-clock pulses at the accepted change. The boundary cases N=1, N=2 and N=3 were traced by hand and are correct.
- Expected: Two-flop synchronizer, then N equal samples at the selected divider.
- Result: `pass`
- Related: none

### RI-05 Capture FIFO and overrun

- Scope: REQ-CAP-004, REQ-CAP-005
- RTL: `m_vlsit_timer_capture_fifo.sv:43-113`, `m_vlsit_sfifo_wr.sv:111-164`
- Behaviour: A selected edge pushes the count and the edge type. When four entries are stored the new timestamp is refused and an overrun event is raised; the old entries stay. A push and a pop in the same clock keep the level. The arbiter normally moves entries to the shared queue at once, so the channel level reads 0 most of the time. During the software reset of the FIFO the full flag is also 1, and an edge then raises a false overrun.
- Expected: Four entries in order, drop the newest on full, sticky overrun only for real loss.
- Result: `issue`
- Related: PB-14, F-003

### RI-06 PWM-input measurement

- Scope: REQ-CAP-006 to REQ-CAP-008, REQ-CAP-011, REQ-CAP-012
- RTL: `m_vlsit_timer_pwm_input.sv:61-127`, `m_vlsit_timer.sv:2213-2287`
- Behaviour: A start edge stores the count. The next end edge gives the width and the next start edge gives the period, both by subtraction modulo 2^N. Both results load together only when the valid flag is clear; otherwise the result is dropped and the overrun event is raised. The acknowledge logic is correct. The subtraction is correct only for up-count with an all-ones PERIOD. An active level at enable is taken as a start edge.
- Expected: Correct period and width with the shared counter, for available pairs only.
- Result: `issue`
- Related: PB-06, PB-11, PB-13

### RI-07 Capture timeout

- Scope: REQ-CAP-009, REQ-CAP-010, REQ-TIME-002
- RTL: `m_vlsit_timer_channel.sv:202-239`, `m_vlsit_timer.sv:1413`
- Behaviour: Start mode 0 starts the interval when the channel is enabled, and mode 1 at the first edge. Every selected edge restarts the interval with the current threshold. At the threshold one event is raised and the expired flag blocks more events until the next edge. A non-zero write during an interval does not change it. A write of 0 cancels it at once, because the live threshold is tested with the highest priority.
- Expected: One event per interval; an active interval keeps its latched value.
- Result: `issue`
- Related: PB-15

### RI-08 Compare and output action

- Scope: REQ-OC-001, REQ-OC-002
- RTL: `m_vlsit_timer_channel.sv:125-127`, `m_vlsit_timer_channel.sv:193-200`
- Behaviour: A match is raised for one tick when the count equals the active compare value, in compare and PWM mode. Set, clear and toggle act on reg_compare_state at the match. The state is reset only by the hardware reset, so it keeps its level over stop and start. At the first tick after reset the count and the active compare are both 0, so a match and its action occur although software programmed another value.
- Expected: Event and action only at the programmed value.
- Result: `issue`
- Related: PB-05

### RI-09 PWM generation and output control

- Scope: REQ-PWM-001, REQ-OUT-001 to REQ-OUT-003
- RTL: `m_vlsit_timer_channel.sv:284-309`, `m_vlsit_timer.sv:1859-1901`
- Behaviour: Up-count drives active while count < compare, and down-count while count <= compare, as DEC-027 states. Up-count gives 0 percent at compare 0, and 100 percent at a compare above PERIOD unless PERIOD is all ones. Down-count cannot give 0 percent. Force has the highest priority, then the mode output with polarity, then idle. The whole path to the pin is combinational. Channels reserved by PWM-input are tied to 0 before the pin.
- Expected: Edge-aligned PWM with a synchronous output, and force and idle on every implemented channel.
- Result: `issue`
- Related: PB-09, PB-12

### RI-10 One-pulse FSM

- Scope: REQ-OPM-001 to REQ-OPM-005
- RTL: `m_vlsit_timer_channel.sv:140-171`, `m_vlsit_timer_channel.sv:241-279`
- Behaviour: IDLE accepts a trigger only when the channel is armed and in one-pulse mode, and latches delay and width. Delay 0 goes directly to PULSE. DELAY and PULSE advance on the shared tick, so the first tick can be shorter than a full tick when the prescaler is above 0. A trigger in DELAY or PULSE is ignored. Automatic mode re-arms at the end of the pulse; software mode re-arms on a rising command in IDLE. Disable returns to IDLE. The armed flag also reads 1 for disabled channels.
- Expected: Non-retriggerable delayed pulse with automatic or software re-arm, and a usable status.
- Result: `issue`
- Related: F-008

### RI-11 Capture DMA handshake

- Scope: REQ-DMA-001 to REQ-DMA-005, REQ-DMA-007, REQ-DMA-008
- RTL: `m_vlsit_timer_dma.sv:159-206`, `m_vlsit_timer_dma.sv:314-450`
- Behaviour: The request starts when the queue holds the configured number of records and the ack is low. Records are copied to a reservation in one to four clocks and read as tag, low word and, at 64 bits, high word. A good ack releases them. An early or spurious ack goes to the error state, raises dperr and drops the request. The clear waits for the FIFO busy flags and then clears its CSR bit. The next request waits until the ack is low.
- Expected: Four-phase handshake with a release only after a complete burst.
- Result: `issue`
- Related: PB-17, F-003

### RI-12 Compare and update DMA

- Scope: REQ-DMA-002, REQ-DMA-005 to REQ-DMA-008
- RTL: `m_vlsit_timer_dma.sv:166-181`, `m_vlsit_timer_dma.sv:453-603`, `m_vlsit_timer.sv:2171-2211`
- Behaviour: The request starts in the first clocks after reset and latches the record count at that time. Each record is staged and its tag is checked, including the output count and the 16-bit prescaler limit. A good ack moves the records to the batch, which is applied at the next update event. During decode, tag 00 and tag 11 of one channel share one data slot. A write beyond the count is refused with PSLVERR but sets no sticky flag.
- Expected: The configured number of records, each applied to its own target, and a sticky overflow.
- Result: `issue`
- Related: PB-07, PB-08, PB-10, PB-16

### RI-13 APB stream bridge

- Scope: REQ-IF-003, REQ-IF-005
- RTL: `m_vlsit_timer_apb_stream.sv:65-84`, `m_vlsit_timer_apb_stream.sv:108-143`
- Behaviour: In the sync profile the stream answers in the access phase, and data and error pass through directly; this path is correct. In the async profile the APB side freezes the payload and toggles a request. The timer side performs one beat, stores the response and toggles the ack. The stored response uses another bit order than the reader, and the APB side samples its own response register one clock too early.
- Expected: One beat per access, with the data and error of the same beat at PREADY.
- Result: `issue`
- Related: PB-01, PB-02

### RI-14 CSR access and interrupts

- Scope: REQ-IF-001, REQ-IF-002, REQ-IF-004, REQ-INT-001 to REQ-INT-003
- RTL: `m_vlsit_csr_timer.sv:3418-3420`, `m_vlsit_timer.sv:2310-2317`, `m_vlsit_timer.sv:2382-2517`
- Behaviour: A hardware event has priority over a write-one clear in the same clock, so the cause stays set as DEC-036 requires. Each status bit is raw and enable, and the interrupt output is the OR of 40 status bits. The injection bits are levels: while an injection bit is 1 its raw bit cannot be cleared. Stream addresses are decoded before the CSR, so the CSR never answers them. The interrupt output is combinational from flops of one clock domain.
- Expected: Set-dominant sticky causes with individual enables and one interrupt output.
- Result: `issue`
- Related: PB-10

### RI-15 Clock, reset and CDC

- Scope: REQ-CLK-001, REQ-CLK-002, REQ-RESET-001, REQ-RESET-002
- RTL: `m_vlsit_timer.sv:585-599`, `m_vlsit_csr_timer.sv:1637-1638`
- Behaviour: Each reset has its own synchronizer with asynchronous assertion and synchronous release. In the async profile the CSR flops use the timer clock and reset, so CSR and core are reset together. In the sync profile the CSR flops use the APB reset and the core uses the timer reset. A reset of only one side leaves the two halves in different states. The toggles of the stream bridge reset to 0 on both sides.
- Expected: Each reset leaves the timer disabled and in a consistent state.
- Result: `issue`
- Related: PB-18, F-002

### RI-16 Port list and parameters

- Scope: §6.2, §8, REQ-PARAM-001, REQ-PARAM-002
- RTL: `m_vlsit_timer.sv:12-65`
- Behaviour: All 21 ports of section 6.2 exist in the RTL with the same name, direction and width. The defaults 4, 4, 32 and 0 are equal to section 8. The skill script reported three default mismatches, but these come from its reading of the wrong table column and were checked by hand. No elaboration check stops an illegal value such as a counter width of 48. Pair availability is not checked.
- Expected: The port and parameter contract of sections 6.2 and 8.
- Result: `issue`
- Related: PB-13

## 3. Potential bugs

`FACT` means that the code shows the behaviour. `INFERENCE` means that it also depends on timing or on the system. No item was simulated.

### PB-01 Async stream read data is shifted by one bit and PSLVERR shows data bit 0

- Location: `m_vlsit_timer_apb_stream.sv:139`; §6.3, REQ-IF-003
- Trigger: PARA_ASYNC=1 and any APB access to 0x0200 or 0x0204.
- Behaviour: Line 139 stores {error, rdata}, so the error is bit 32 and the data is bits 31:0. Lines 83 and 84 read PRDATA from bits 32:1 and PSLVERR from bit 0. PRDATA therefore becomes {error, rdata[31:1]} and PSLVERR becomes rdata[0].
- Expected: PRDATA equals the stream word and PSLVERR equals the stream error (REQ-IF-003).
- Impact: Every captured timestamp and tag read by DMA is wrong, and every odd word returns a false bus error. Real errors are reported as PRDATA[31]. The async profile cannot transfer DMA data.
- Severity: `Critical`
- Confidence: `FACT`
- Confirm: Async-profile test: read one capture record with a known tag and an odd timestamp; compare PRDATA and PSLVERR beat by beat.
- Verdict: `fix`
- Fix: Write the response in the same order in which it is read.
- Why: The write and read sides then use the same bit positions, so data and error are no longer exchanged.

```systemverilog
reg_response_timer <= {i_rdata_timer, i_error_timer}; // [32:1] data, [0] error
```

### PB-02 Async stream returns the response of the previous beat

- Location: `m_vlsit_timer_apb_stream.sv:81`; §6.3, REQ-IF-003
- Trigger: PARA_ASYNC=1 and two or more stream beats, or the first beat after reset.
- Behaviour: w_async_apb_done (line 66) drives PREADY combinationally in the cycle in which the ack toggle matches. reg_response_apb is loaded at the end of that same cycle (line 123). The requester samples PRDATA and PSLVERR at that edge, so it sees the old register value: zero for the first beat, then beat N-1 for beat N.
- Expected: PREADY is asserted together with the response of the same beat (REQ-IF-003).
- Impact: All DMA capture data is late by one beat, and a refused compare write is reported on the wrong beat or not at all. This remains after PB-01 is fixed.
- Severity: `Critical`
- Confidence: `FACT`
- Confirm: Async-profile test with four different stream words, plus an assertion that PRDATA at PREADY equals the response of the same request.
- Verdict: `fix`
- Fix: Drive PRDATA and PSLVERR from reg_response_timer in the done cycle. It is stable by the protocol, because the timer side writes it before or with the ack toggle and holds it until the next request.
- Why: The bundled response is settled when the synchronized ack arrives, so it can be used directly and no extra cycle is needed.

```systemverilog
assign o_prdata_apb  = (PARA_ASYNC == 32'd1) ? reg_response_timer[LPARA_DATA_W:1] : i_rdata_timer;
assign o_pslverr_apb = (PARA_ASYNC == 32'd1) ? reg_response_timer[0] : i_error_timer;
```

### PB-03 32-bit counter read returns the value of the previous read

- Location: `m_vlsit_timer.sv:1291`; §11.4, REQ-PARAM-002
- Trigger: PARA_COUNTER_WIDTH=32 (default). Read 0x0078 twice without a read of 0x007C between the two reads.
- Behaviour: The first read returns the live count and also sets reg_counter_snapshot_valid (line 1293). Lines 1299 to 1302 use the live count for a read only when the width is 64. In the 32-bit profile every later read therefore returns the stored snapshot, taken at the read before it. Only a read of 0x007C clears the flag, and 32-bit software has no reason to read it.
- Expected: Section 11.4: tmr_cnt returns the current 32-bit counter.
- Impact: Software that measures elapsed time or polls the counter gets stale values without any error. This is the default configuration.
- Severity: `Critical`
- Confidence: `FACT`
- Confirm: Default-configuration test: three reads of 0x0078 with 100 idle clocks between them; each value must match the internal counter at the read.
- Verdict: `fix`
- Fix: Return the live low word on every low-word read, for both widths.
- Why: The read event itself selects the live counter, so the snapshot is only used for the high word.

```systemverilog
assign w_counter_read_low = w_counter[31:0]; // the snapshot is only needed for the high word
```

### PB-04 A restart keeps the old PERIOD, prescaler and compare until the old terminal count

- Location: `m_vlsit_timer_counter.sv:74`; REQ-CNT-005, §11.2 S01 to S05
- Trigger: Run the timer, clear timer_en, write new PERIOD, PSC and compare values, set timer_en again.
- Behaviour: Shadow values commit only on o_update_event (counter lines 80 to 85, timing stage lines 80 to 83), and that event needs i_enable (line 45). While stopped nothing is loaded, and the counter keeps its old count. After the restart the timer continues from the old count with the old period, prescaler and compare values until the old terminal count.
- Expected: REQ-CNT-005: while disabled, writes shall be loaded before counting starts.
- Impact: The first interval after every reconfiguration is wrong. With a 32-bit period and a large prescaler this can take hours, and the PWM output runs with the old duty. There is no CSR to clear the counter or to force an update.
- Severity: `High`
- Confidence: `FACT`
- Confirm: Test: run with PERIOD=1000, stop at count 500, write PERIOD=9, start; the next update must occur after 10 ticks.
- Verdict: `fix`
- Fix: Commit all pending values while the timer is disabled, and load the start count on the rising edge of timer_en (0 for up, PERIOD for down). Alternatively add an explicit clear/update command bit. The choice needs a spec decision.
- Why: Pending values become active before the first tick, as the requirement and the documented software sequence expect.

### PB-05 The first tick after reset raises false update and compare events and toggles outputs

- Location: `m_vlsit_timer_channel.sv:125`; REQ-CNT-002, REQ-OC-001, REQ-OC-002
- Trigger: Reset, configure a compare or PWM channel with a non-zero compare value, enable the timer.
- Behaviour: After reset the count, active period and active compare are all 0. At the first tick the terminal condition is true, so upd is raised. In the same tick i_count == i_compare is true for every compare and PWM channel, because the new compare value commits only at this same event. cmpN is raised, and in compare mode the set, clear or toggle action is executed.
- Expected: No update before the first period ends, and a compare event only at the programmed match.
- Impact: Software gets false interrupts at start, even with the documented clear-then-enable sequence of section 11.2. In toggle mode the output phase is inverted from then on.
- Severity: `High`
- Confidence: `FACT`
- Confirm: Test: compare toggle with C=5, PERIOD=9 after reset; the output must not change before count 5, and raw upd and cmp must stay 0 until then.
- Verdict: `fix`
- Fix: Use the fix of PB-04 (load the active values before the first tick) and qualify the compare event with a flag that is set after the initial load.
- Why: The comparators then never see the reset value of the active registers, so the false match cannot occur.

### PB-06 PWM-input results are wrong when the counter reloads or counts down

- Location: `m_vlsit_timer_pwm_input.sv:108`; REQ-CAP-006, REQ-CAP-008
- Trigger: PWM-input enabled with PERIOD below the all-ones value and a reload between two edges, or dir_down=1.
- Behaviour: Period and width are computed as i_count - start modulo 2^N (lines 108 and 122). The counter wraps at PERIOD, not at 2^N. Example: PERIOD=999, start 900, next edge at 100: the true period is 200 ticks but the result is 2^32 - 800. When the counter runs down, the difference is the negative of the elapsed time.
- Expected: The measured period and pulse width in ticks, in both count directions.
- Impact: A PWM channel and a PWM-input pair share the counter, so using both at once gives wrong measurements for each edge pair that spans a reload. The specification does not state any limit.
- Severity: `High`
- Confidence: `FACT`
- Confirm: Test: PERIOD=999 with an input of period 200 and width 50 in both directions; every result must be 200 and 50.
- Verdict: `fix`
- Fix: Give each pair its own tick counter that restarts at each start edge, with saturation. Or add PERIOD+1 when a single reload occurred and reverse the subtraction for down-count.
- Why: An elapsed-tick counter does not depend on PERIOD or direction, and saturation makes long inputs visible.

### PB-07 Compare and pulse-width records for one channel in one DMA batch overwrite each other

- Location: `m_vlsit_timer.sv:2203`; REQ-DMA-002, REQ-DMA-007
- Trigger: One DMA burst with a tag 00 record (compare) and a tag 11 record (one-pulse width) for the same channel.
- Behaviour: Both tags write the same slot of w_dma_compare_value_flat (lines 2191 and 2203) while they set two different update strobes. The loop keeps only the last value, so both the compare register and the width register are loaded with it.
- Expected: Each record updates its own target with its own value.
- Impact: A one-pulse channel updated by DMA gets a delay equal to its width, or the reverse, without any error. This is the natural way to update a one-pulse channel.
- Severity: `High`
- Confidence: `FACT`
- Confirm: Test: one batch with compare=10 and width=20 for channel 0; check both active values after the update event.
- Verdict: `fix`
- Fix: Add a separate w_dma_width_value_flat vector for tag 11 and connect it to the width timing stages.
- Why: Each target then has its own data path, so the records cannot collide.

```systemverilog
2'b11: begin
  w_dma_width_update[w_dma_tag[2:0]] = 1'b1;
  w_dma_width_value_flat[w_dma_tag[2:0]*PARA_COUNTER_WIDTH +: PARA_COUNTER_WIDTH] = w_dma_value;
end
```

### PB-08 The compare DMA request starts at reset and locks the record count at 1

- Location: `m_vlsit_timer_dma.sv:171`; REQ-DMA-005, REQ-DMA-007
- Trigger: Release reset, then write cmp_rec_cnt with a value above 0 and start the DMA channel.
- Behaviour: The request needs only an idle FSM, an empty batch and a low ack (line 166), so it starts in the first clocks after reset. Line 529 latches reg_cmp_expected from the reset value, which means one record. A later write of cmp_rec_cnt does not change the open burst. The DMA writes record 2, and line 298 refuses it with PSLVERR.
- Expected: The burst uses the record count that software configured, and no request is raised before the feature is enabled.
- Impact: The first compare burst fails for any record count above one. A pending request is also visible to a DMA controller that does not use this feature. Software can recover with cmp_clr after the configuration, but this step is not documented.
- Severity: `High`
- Confidence: `FACT`
- Confirm: Test: reset, set cmp_rec_cnt=3, run a four-record burst; no PSLVERR and no dperr are allowed.
- Verdict: `fix`
- Fix: Add one enable bit per DMA group in tmr_dma_cfg and gate w_cap_request and w_cmp_request with it. Until then, document cmp_clr after each change of cmp_rec_cnt.
- Why: The request can only start after software has set the count and the enable, so the latched value is the configured value.

```systemverilog
assign w_cmp_request = i_cmp_dma_en & ~reg_cmp_active & ~reg_cmp_batch_valid & ~i_dma_cmp_ack;
```

### PB-09 Timer outputs are driven by combinational logic and can glitch

- Location: `m_vlsit_timer_channel.sv:293`; §6.2 port o_timer_ch (Synchronous)
- Trigger: Any PWM channel while several counter bits change in one clock, or a change of force, polarity, idle or mode.
- Behaviour: p_com_pwm compares the full counter with the compare value, and p_com_output muxes the result with polarity, idle and force. The path goes through w_timer_pin (m_vlsit_timer.sv:1901) to o_timer_ch with no flop. When the counter bits change with different delays the comparator can switch for a short time.
- Expected: Section 6.2 gives the output timing as synchronous. A pad output that drives a gate driver or a clock-like input must be free of glitches.
- Impact: Short false pulses at the pin can switch an external driver. The output delay is also long and depends on the counter width.
- Severity: `High`
- Confidence: `INFERENCE`
- Confirm: Gate-level simulation with delays, or a structural check that each o_timer_ch bit comes directly from a flop.
- Verdict: `fix`
- Fix: Register the final output in m_vlsit_timer_channel, reset to 0. State the one-clock latency in the specification.
- Why: A flop output changes once per clock edge, so comparator hazards cannot reach the pin.

### PB-10 Queue overflow causes mqovf and cqovf can never be set

- Location: `m_vlsit_timer.sv:2450`; REQ-DMA-006, §6.4
- Trigger: Write one compare record more than the queue accepts, or fill the shared capture queue.
- Behaviour: The mqovf event input is the constant 1'b0 (lines 2450 and 2451), so only the injection bit can set it. The capture queue push is gated with ~w_cap_queue_full (line 2065), so its overflow event is always 0. An extra compare write gets PSLVERR but leaves no sticky status.
- Expected: REQ-DMA-006: a full queue rejects the new record and sets sticky overflow status.
- Impact: A mandatory status is missing. Firmware that enables these interrupts waits for events that never come.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Test: write record N+1 in an open burst and check raw1.mqovf; formal cover of both causes.
- Verdict: `fix`
- Fix: Set mqovf when a compare stream write is refused because w_compare_stream_room is 0. Remove cqovf from the CSR and the specification, or define it as a real loss event.
- Why: The status bit is then connected to the condition that the requirement names.

### PB-11 PWM-input takes a false start when the signal is already active at enable

- Location: `m_vlsit_timer_pwm_input.sv:89`; REQ-CAP-006
- Trigger: Enable a PWM-input pair while the selected filtered signal is at its active level.
- Behaviour: reg_active_prev is held at 0 while the pair is disabled (line 89). In the first enabled cycle w_active is 1 and the previous value is 0, so w_start_event is true although no edge occurred. The first pulse width and period are measured from the enable time.
- Expected: Measurement starts at the first real start edge.
- Impact: The first result after each enable can be too short. It is marked valid, and because an unread result is preserved, the correct next result is dropped.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Test: hold the input active, enable the pair, then apply period 200 and width 50; the first result must be 200 and 50.
- Verdict: `fix`
- Fix: Let reg_active_prev follow w_active all the time, including while the pair is disabled.
- Why: The edge detector then compares two real samples, so only a true transition gives a start event.

```systemverilog
reg_active_prev <= w_active;
```

### PB-12 Outputs of a reserved pair ignore idle level and force

- Location: `m_vlsit_timer.sv:1901`; REQ-OUT-002, REQ-OUT-003
- Trigger: Enable a PWM-input pair and set idle_level=1 or force_en=1, force_val=1 on one of its two channels.
- Behaviour: w_channel_available is 0 for both channels of an enabled pair (lines 1409 and 1424). Lines 1901 and 1920 then drive the pin to 0 instead of w_timer_output, so the idle and force logic of the channel is bypassed.
- Expected: Force overrides the pin even when the channel mode is disabled, and a disabled output shows its idle level.
- Impact: An active-low load turns on when software enables a measurement pair, and force cannot prevent it.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Test: for a reserved channel check all four combinations of force and idle level at the pin.
- Verdict: `fix`
- Fix: Mask the pin only for channels at or above LPARA_CHANNEL_COUNT. Reserved channels already get i_timer_enable=0, which selects the idle level.
- Why: The channel output logic then handles reserved channels as disabled channels, which includes force and idle.

### PB-13 A PWM-input pair works although the pair is not available

- Location: `m_vlsit_timer.sv:2235`; REQ-PARAM-001
- Trigger: Elaborate with two channels, enable pair 1 with input 0.
- Behaviour: The enable of each pair checks only that the selected input exists (lines 2216, 2235, 2254 and 2273). It does not check LPARA_CHANNEL_COUNT >= 2*(k+1). Pair 1 measures and raises pwm1.
- Expected: Pair k is available only when LPARA_CHANNEL_COUNT >= 2*(k+1).
- Impact: Software can depend on a function that the specification says is absent, and unused logic stays in small configurations.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: Elaborate with counts 1 to 8 and check that pwmK stays 0 for each unavailable pair.
- Verdict: `fix`
- Fix: Add the term (LPARA_CHANNEL_COUNT >= 2*(k+1)) to each pair enable.
- Why: The enable becomes a constant 0 for absent pairs, so synthesis removes their logic as well.

### PB-14 Edges during cap_clr raise a false capture overrun

- Location: `m_vlsit_timer_capture_fifo.sv:62`; REQ-CAP-005, REQ-DMA-008
- Trigger: Set cap_clr while a capture channel still receives edges.
- Behaviour: During its software reset the FIFO drives o_full=1 (m_vlsit_sfifo_wr.sv:259). The wrapper computes the overflow as i_push & w_fifo_full, so an edge in this window sets ovfN although the queue is empty.
- Expected: Overrun reports only a timestamp lost because four entries are stored.
- Impact: Firmware sees an overrun right after the recovery sequence and can repeat the recovery without need.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: Test: apply an edge in each cycle of the clear sequence and check raw0.ovf.
- Verdict: `fix`
- Fix: Mask the overflow event with ~o_flush_busy and ~i_flush_clear, and state in the specification that edges during a clear are dropped.
- Why: The full flag of the reset sequence is then separated from the real full condition.

### PB-15 Writing timeout threshold 0 stops the running interval at once

- Location: `m_vlsit_timer_channel.sv:202`; REQ-TIME-002
- Trigger: Capture timeout with tout_start=0 is running; write threshold 0.
- Behaviour: In start mode 0 the pending value becomes active at once (m_vlsit_timer.sv:1413). The channel checks the live threshold input against 0 with the highest priority (lines 202 to 211), so the interval is cleared. A non-zero value does not disturb the running interval.
- Expected: A new value shall not alter an active interval.
- Impact: Behaviour differs between zero and non-zero values. The effect is small, because software usually writes 0 to stop the timeout.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: Test: write 0 in the middle of an interval and check whether tout is raised at the old threshold.
- Verdict: `fix`
- Fix: Define in the specification that threshold 0 cancels at once, or test the latched value while an interval is active.
- Why: One stated rule removes the difference between the document and the code.

### PB-16 One invalid compare record raises dperr twice

- Location: `m_vlsit_timer_dma.sv:550`; REQ-DMA-008
- Trigger: Write a compare record with an illegal tag, clear dperr, then let the DMA raise ack.
- Behaviour: The error event is raised when the last word of the record is written (line 550 or 563) and again at the ack (line 585), because reg_cmp_invalid keeps the ack from being good.
- Expected: One dperr event for an ack with an invalid record.
- Impact: Software that clears the first event gets a second interrupt for the same error.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: Test: count dperr events for one burst with an illegal tag.
- Verdict: `fix`
- Fix: Raise the event only at the ack and keep reg_cmp_invalid as the internal mark. Or document both events.
- Why: The error is then reported once, at the point that the requirement names.

### PB-17 The capture request rises before the records are ready to read

- Location: `m_vlsit_timer_dma.sv:281`; REQ-DMA-007
- Trigger: A DMA that starts its first APB stream access within the one to four clocks after the request.
- Behaviour: The request is registered in the cycle in which the copy starts (line 365). The copy moves one record per clock (lines 406 to 415). A read before reg_cap_filled is refused with PSLVERR (line 281).
- Expected: Records can be read as soon as the request is high.
- Impact: A tightly coupled DMA can get a bus error on the first beat. A DMA behind an interconnect and an APB bridge is normally too slow to hit the window.
- Severity: `Low`
- Confidence: `INFERENCE`
- Confirm: Test: start the read one clock after the request with cap_rec_cnt=3.
- Verdict: `fix`
- Fix: Hold the stream ready low while reg_cap_copying is 1 instead of returning an error.
- Why: The bus waits for a few clocks and then gets valid data, whatever the DMA speed.

### PB-18 In the sync profile the timer reset does not reset the CSR

- Location: `m_vlsit_csr_timer.sv:1638`; REQ-RESET-001, REQ-RESET-002, §7.3
- Trigger: PARA_ASYNC=0 and i_rst_n_timer is asserted alone while timer_en is 1.
- Behaviour: The CSR flops use i_rst_n_apb when PARA_ASYNCHRONOUS is 0. After a timer-only reset the CSR still holds timer_en=1, the modes and the old PERIOD, while the core has lost its pending flags and has an active period of 0. The timer restarts at once, raises upd on each tick, and does not reload the PERIOD that software reads back.
- Expected: Reset shall disable the timer and channels.
- Impact: The CSR shows a valid configuration that the hardware does not use. The two resets are separate ports, so the integrator can create this case.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Test: sync profile, reset only the timer side while running; timer_en must read 0 and upd must stay 0.
- Verdict: `fix`
- Fix: In the sync profile use one combined reset for the CSR and the core, or state in section 7.3 that both resets shall be asserted together.
- Why: Core and CSR then always leave reset in the same state.

## 4. Findings

**Findings register.** The reviewer writes `Pending`. The engineer replaces it with `Fix RTL`, `Update document`, `Waive` or `Need more info`, and fills the last three columns.

| ID | Severity | Title | Evidence | Proposed verdict | Engineer Confirmation | Engineer | Date | Resolution |
|---|---|---|---|---|---|---|---|---|
| F-001 | Critical | No evidence that the complete timer works | verification/env/verificationtb_timer_dma_reqack.sv; spec §14.2 line 679 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Top-level directed test added, 159 runs pass; coverage, formal and assertions still open; see bug_fix/results.md |
| F-002 | High | No frequency target, SDC, CDC, RDC or synthesis evidence | spec §13 lines 640-652, §17.1 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | SDC template added; frequency target, CDC, RDC, synthesis and STA still open; see bug_fix/results.md |
| F-003 | High | The CPU cannot read captured timestamps | spec REQ-IF-005 line 197, §11.2; m_vlsit_timer_dma.sv:179 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | CPU capture registers added; see bug_fix/results.md |
| F-004 | Medium | Software cannot clear the counter, force an update or lock a multi-register update | spec REQ-CNT-005 line 165; m_vlsit_timer.sv:1383 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | `load` and `upd_hold` added; see bug_fix/results.md |
| F-005 | Low | The specification names modules, files and registers that do not exist | spec §14.2 line 672, §19 lines 805-853, line 127 | fix | Update document | Nguyen Quan | 2026-12-24 | Names corrected in spec v0.22; see bug_fix/results.md |
| F-006 | Low | Build files and status reports do not match the repository | rtl/filelist.f line 4; verification/env/verificationMakefile line 23; spec/rule_check_report.txt line 7 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | File list, Makefiles, README and rule report updated; see bug_fix/results.md |
| F-007 | Low | No version register and no debug pause input | spec §11.3 lines 584-607, §6.2 lines 300-326 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | `tmr_version`, `tmr_param` and `i_dbg_halt` added; see bug_fix/results.md |
| F-008 | Low | The armed status is 1 for channels that cannot accept a trigger | spec REQ-OPM-005 line 192; m_vlsit_timer_channel.sv:248 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | `armed` corrected; see bug_fix/results.md |
| PB-01 | Critical | Async stream read data is shifted by one bit and PSLVERR shows data bit 0 | `m_vlsit_timer_apb_stream.sv:139`; §6.3, REQ-IF-003 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-02 | Critical | Async stream returns the response of the previous beat | `m_vlsit_timer_apb_stream.sv:81`; §6.3, REQ-IF-003 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-03 | Critical | 32-bit counter read returns the value of the previous read | `m_vlsit_timer.sv:1291`; §11.4, REQ-PARAM-002 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-04 | High | A restart keeps the old PERIOD, prescaler and compare until the old terminal count | `m_vlsit_timer_counter.sv:74`; REQ-CNT-005, §11.2 S01 to S05 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-05 | High | The first tick after reset raises false update and compare events and toggles outputs | `m_vlsit_timer_channel.sv:125`; REQ-CNT-002, REQ-OC-001, REQ-OC-002 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-06 | High | PWM-input results are wrong when the counter reloads or counts down | `m_vlsit_timer_pwm_input.sv:108`; REQ-CAP-006, REQ-CAP-008 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-07 | High | Compare and pulse-width records for one channel in one DMA batch overwrite each other | `m_vlsit_timer.sv:2203`; REQ-DMA-002, REQ-DMA-007 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-08 | High | The compare DMA request starts at reset and locks the record count at 1 | `m_vlsit_timer_dma.sv:171`; REQ-DMA-005, REQ-DMA-007 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-09 | High | Timer outputs are driven by combinational logic and can glitch | `m_vlsit_timer_channel.sv:293`; §6.2 port o_timer_ch (Synchronous) | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-10 | Medium | Queue overflow causes mqovf and cqovf can never be set | `m_vlsit_timer.sv:2450`; REQ-DMA-006, §6.4 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-11 | Medium | PWM-input takes a false start when the signal is already active at enable | `m_vlsit_timer_pwm_input.sv:89`; REQ-CAP-006 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-12 | Medium | Outputs of a reserved pair ignore idle level and force | `m_vlsit_timer.sv:1901`; REQ-OUT-002, REQ-OUT-003 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-13 | Low | A PWM-input pair works although the pair is not available | `m_vlsit_timer.sv:2235`; REQ-PARAM-001 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-14 | Low | Edges during cap_clr raise a false capture overrun | `m_vlsit_timer_capture_fifo.sv:62`; REQ-CAP-005, REQ-DMA-008 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-15 | Low | Writing timeout threshold 0 stops the running interval at once | `m_vlsit_timer_channel.sv:202`; REQ-TIME-002 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-16 | Low | One invalid compare record raises dperr twice | `m_vlsit_timer_dma.sv:550`; REQ-DMA-008 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-17 | Low | The capture request rises before the records are ready to read | `m_vlsit_timer_dma.sv:281`; REQ-DMA-007 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-18 | Medium | In the sync profile the timer reset does not reset the CSR | `m_vlsit_csr_timer.sv:1638`; REQ-RESET-001, REQ-RESET-002, §7.3 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |

### F-001 No evidence that the complete timer works

- Evidence: verification/env/verificationtb_timer_dma_reqack.sv; spec §14.2 line 679
- Severity: `Critical`
- Assessment: The repository has one testbench. It drives only the DMA block, at 32 bits and with one record. The specification itself says that no full-timer simulation was run. None of TEST-001 to TEST-021 has a full-timer testbench or a result log, and the scan found no simulation, CDC, RDC or synthesis report. PB-01 to PB-08 would each fail a simple directed test.
- Verdict: `fix`
- Fix: Build a top-level testbench for TEST-001 to TEST-021 and run it for both widths and both clock profiles.
- Why: Each defect of this review is visible at the top-level ports, so directed tests can detect it and keep it fixed.
- Owner: verification

### F-002 No frequency target, SDC, CDC, RDC or synthesis evidence

- Evidence: spec §13 lines 640-652, §17.1
- Severity: `High`
- Assessment: The timer frequency, area and power are TBD. No SDC file or CDC report exists, although the async profile has a bundled-data crossing that needs a delay constraint. Timing closure cannot be assessed.
- Verdict: `fix`
- Fix: Set a frequency target, then add an SDC with the bundled-data constraints and run CDC, RDC and synthesis.
- Why: The bundled payload is safe only when its delay is constrained against the synchronized toggle.
- Owner: SDC/timing

### F-003 The CPU cannot read captured timestamps

- Evidence: spec REQ-IF-005 line 197, §11.2; m_vlsit_timer_dma.sv:179
- Severity: `High`
- Assessment: No CSR returns a captured value. The stream at 0x0200 is reserved for DMA, and its records are released only by the i_dma_cap_ack pin. Section 11.2 still tells software to drain timestamps through an APB data port. Records below cap_rec_cnt also stay in the queue with no way to read them.
- Verdict: `fix`
- Fix: Add one capture-data CSR per channel with read-to-pop, or a software ack bit for the stream. Decide which path owns the FIFO.
- Why: Input capture then works in a small SoC without DMA, and the last records of a burst can be read.
- Owner: specification

### F-004 Software cannot clear the counter, force an update or lock a multi-register update

- Evidence: spec REQ-CNT-005 line 165; m_vlsit_timer.sv:1383
- Severity: `Medium`
- Assessment: PERIOD, prescaler and compare are separate APB writes. An update event between two writes commits only the first one, so a new period can run with the old duty for one cycle. No bit holds the commit until all writes are done. No bit clears the counter.
- Verdict: `fix`
- Fix: Add a commit-hold bit and a self-clearing clear/update command to tmr_ctrl.
- Why: Software can then prepare all values and release them at one boundary, which is the aim of FEAT-007.
- Owner: specification

### F-005 The specification names modules, files and registers that do not exist

- Evidence: spec §14.2 line 672, §19 lines 805-853, line 127
- Severity: `Low`
- Assessment: Section 14.2 lists m_vlsit_timer_irq and m_vlsit_timer_dma_record_queue. Section 19 also uses m_vlsit_timer_one_pulse, m_vlsit_timer_output, m_vlsit_timer_capture_timeout and m_vlsit_timer_csr. None of them is in rtl/. SVA-003 still describes DMA-330 signals that were removed in v0.19. Section 11.2 uses tmr_irq_raw, while the register is tmr_irq_raw0.
- Verdict: `fix`
- Fix: Update sections 11.2, 14.2, 15.3 and 19 and the reference paths to the current RTL.
- Why: Traceability works only when each row points to a module that exists.
- Owner: specification

### F-006 Build files and status reports do not match the repository

- Evidence: rtl/filelist.f line 4; verification/env/verificationMakefile line 23; spec/rule_check_report.txt line 7
- Severity: `Low`
- Assessment: The file list omits the 000_Common cells that the RTL instantiates (reset and toggle synchronizers). The verification Makefile points to a missing ../rtl folder and a missing testbench name, and both Makefiles use tool paths of another PC. README claims 28 verification files and 0 rule errors, but the stored rule report has 12 errors.
- Verdict: `fix`
- Fix: Add the common sources to the file list, repair both Makefiles, and regenerate the rule and lint reports from the current RTL.
- Why: A clean checkout can then be compiled and the reported status can be reproduced.
- Owner: verification

### F-007 No version register and no debug pause input

- Evidence: spec §11.3 lines 584-607, §6.2 lines 300-326
- Severity: `Low`
- Assessment: The register map has no version or configuration register, so a driver cannot detect the channel count or the counter width. No input stops the counter while the CPU is halted by a debugger. DW_apb_timers has both functions (databook 5.1.9 and 2.3.8).
- Verdict: `fix`
- Fix: Add a read-only version/configuration register and a synchronized pause input with an enable bit.
- Why: One driver can then support all configurations, and PWM or timeout does not run on while the CPU is halted.
- Owner: specification

### F-008 The armed status is 1 for channels that cannot accept a trigger

- Evidence: spec REQ-OPM-005 line 192; m_vlsit_timer_channel.sv:248
- Severity: `Low`
- Assessment: reg_opm_armed resets to 1 and is held at 1 while the channel is disabled, in another mode or not implemented. A software re-arm command that is written before the enable has no effect, because entry to the mode sets the flag again from sw_arm_en.
- Verdict: `fix`
- Fix: Report armed only when the channel is available, enabled and in one-pulse mode. Document that re-arm must follow the enable.
- Why: The status then answers the question that REQ-OPM-005 asks: can a trigger be accepted now.
- Owner: RTL

## 5. Actions

| Action | Owner | Blocks sign-off |
|---|---|---|
| Fix PB-01, PB-02 and PB-03 | RTL | Yes |
| Decide the start, restart and clear behaviour, then fix PB-04 and PB-05 | specification, RTL | Yes |
| Fix PB-06 to PB-09 | RTL | Yes |
| Build the full-timer testbench (F-001) | verification | Yes |
| Decide the CPU capture path (F-003) and the update controls (F-004) | specification | Yes |
| Add SDC, CDC, RDC and synthesis results (F-002) | SDC/timing | Yes |
| Fix the Medium and Low items and the documents | RTL, specification | No |

### Proposed test plan (waits for approval)

| Test | Stimulus | Tool | Shows |
|---|---|---|---|
| T1 | Lint of the top with the missing common cells added | Verilator, slang | The current RTL compiles; lint counts for all four width and clock profiles |
| T2 | Counter: first start, stop, reprogram, restart, both directions; three reads of tmr_cnt | Icarus or Verilator | PB-03, PB-04, PB-05 |
| T3 | PWM-input with a small PERIOD, both directions, active at enable, unavailable pair | Icarus or Verilator | PB-06, PB-11, PB-13 |
| T4 | Compare DMA: record count after reset, compare plus width in one batch, illegal tag, overflow | Icarus or Verilator | PB-07, PB-08, PB-10, PB-16 |
| T5 | Async profile: capture stream read and refused compare write | Icarus or Verilator | PB-01, PB-02 |
| T6 | Outputs of reserved channels, edges during cap_clr, timeout 0, early capture read, timer-only reset | Icarus or Verilator | PB-12, PB-14, PB-15, PB-17, PB-18 |

The tests use read-only copies of the RTL. They do not change the RTL or the specification.

## 6. Limits

- No simulation, lint, CDC, RDC, formal or synthesis run was made in this review.
- The generated CSR was read in part: access timing, clock and reset selection, and the interrupt clear logic.
- The stored rule-check report was read, but it was not reproduced.
- `INFERENCE` items PB-09 and PB-17 need delays or a real DMA to confirm.
