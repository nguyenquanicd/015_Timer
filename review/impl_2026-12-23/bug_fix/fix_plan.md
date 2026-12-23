# Fix plan - m_vlsit_timer PB-01 to PB-18 and improvements

Date: 2026-12-24. Base: commit b97f5fc (specification v0.21). Target: specification v0.22.
Tests: `verification/env/tb_timer_top.sv`, run by `verification/env/run_timer_top.py`.

## Reproduction on the old RTL

17 of the 18 bugs fail in simulation on the old RTL. PB-09 is a structural problem and is checked on the netlist.
Icarus Verilog cannot compile two enum assignments of the old `m_vlsit_timer_dma.sv` (lines 329 and 468). The simulated copy uses the same logic as `if/else`; the project file was not changed for this.

## Bug fixes

| Bug | Root cause | Change | Side effect |
|---|---|---|---|
| PB-01 | `m_vlsit_timer_apb_stream.sv:139`, bit order | Store `{data, error}` | None |
| PB-02 | `m_vlsit_timer_apb_stream.sv:81-84`, response one clock late | Return the held timer-side response directly | The response path needs a delay constraint; see the SDC |
| PB-03 | `m_vlsit_timer.sv:1299`, snapshot used at 32 bits | Use the snapshot only at 64 bits | None |
| PB-04, PB-05 | `m_vlsit_timer_counter.sv:74`, no load while stopped | Commit pending values while stopped; load the start count at enable; clear the compare output state at enable | The first tick comes one timer clock later. Count restarts at each enable |
| PB-06 | `m_vlsit_timer_pwm_input.sv:108,122`, difference of a counter that wraps at PERIOD | Count ticks from each start edge, with saturation | One counter-width register per pair more |
| PB-07 | `m_vlsit_timer.sv:2203`, shared data slot | Separate data vector for pulse width | None |
| PB-08 | `m_vlsit_timer_dma.sv:166,171`, no enable | New bits `tmr_dma_cfg.cap_en`, `cmp_en`, reset 0 | Firmware shall set the bits |
| PB-09 | `m_vlsit_timer_channel.sv:293`, combinational pin | Output flop, reset 0 | Outputs change one timer clock later |
| PB-10 | `m_vlsit_timer.sv:2448-2451` | `mqovf`: write refused because all slots are used. `cqovf`: a record starts to wait because the shared queue is full (no data loss) | None |
| PB-11 | `m_vlsit_timer_pwm_input.sv:89` | Track the input level while the pair is disabled | None |
| PB-12 | `m_vlsit_timer.sv:1901` | Mask only channels that are not implemented | None |
| PB-13 | `m_vlsit_timer.sv:2235`, and the same pattern at 1408 | Add the pair availability to the enable and to the channel reservation | An unavailable pair no longer blocks a channel |
| PB-14 | `m_vlsit_timer_capture_fifo.sv:61` | No push and no overrun during a clear | Edges during a clear are dropped |
| PB-15 | `m_vlsit_timer_channel.sv:202` | Threshold 0 acts at the next interval start | `timeout_en=0` is the way to stop at once |
| PB-16 | `m_vlsit_timer_dma.sv:550,563` | Event only at the ack | None |
| PB-17 | `m_vlsit_timer_dma.sv:281` | Wait states while records are copied | Up to four wait states on the first beat |
| PB-18 | `m_vlsit_timer.sv:585-595` | Sync profile: either reset input resets the whole IP | None |

## Improvements from the review

| Item | Change |
|---|---|
| F-003 | CPU capture read when `cap_en=0`: `tmr_cap_tag`, `tmr_cap_dat`, `tmr_cap_dat_h`, and a self-clearing `tmr_cap_pop` |
| F-004 | `tmr_ctrl.upd_hold` holds all commits; `tmr_ctrl.load` (self-clearing) loads the start count and pending values |
| F-007 | `tmr_version`, `tmr_param`; input `i_dbg_halt` with `tmr_ctrl.dbg_en` stops the tick |
| F-008 | `armed` is 1 only when a trigger can be accepted |
| F-001 | The new top-level testbench becomes part of the project |
| F-002 | SDC template with the CDC delay constraints; clock periods stay variables |
| F-005, F-006 | Correct the specification names, file list, Makefiles and README |

Not in this plan: independent period per channel, and a PPROT check. The first needs one counter per channel and a new register map. Until then use one instance per period.

## Similar-bug sweep

| Pattern | Result |
|---|---|
| Overflow computed from a full flag that is also 1 during a clear | `m_vlsit_timer_record_fifo.sv:60` has it, but its push is gated by the full flag, so it cannot occur |
| Pair number used without availability | Found also in the channel reservation (1408 and following); part of PB-13 |
| Previous-value flop held at 0 while disabled | Only `m_vlsit_timer_pwm_input.sv:89` |
| Enum in a conditional operator | Only `m_vlsit_timer_dma.sv:329,468`; both change to `if/else` |
