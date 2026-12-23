# Run report - m_vlsit_timer implementation review

- Date: 2026-12-23
- Input: 015_Timer at commit b97f5fc. RTL and specification were not modified.
- Output: `vlsit_impl_2026-12-23.md` (details), `REVIEW_TIMER_IMPL.md` (bilingual), `COMPARE_DW_APB_TIMERS.md`, `matrix.csv`, `scorecard.json`, `findings.json`.

## Checks

| Check | Result |
|---|---|
| Dated report format | PASS |
| Bilingual report, matrix and register | PASS |
| Review gate | **FAIL**: 4 open Critical items (F-001, PB-01, PB-02, PB-03) |
| Port and parameter comparison | 21 of 21 ports match; the 3 reported default mismatches are errors of the script, checked by hand |
| Structural RTL scan | 16 hits; all are false positives, checked by hand |

## Proposed tests, not run, wait for approval

| Test | Stimulus | Tool | Shows |
|---|---|---|---|
| T1 | Lint of the top with the missing common cells added | Verilator, slang | The current RTL compiles; lint counts for all four width and clock profiles |
| T2 | Counter: first start, stop, reprogram, restart, both directions; three reads of tmr_cnt | Icarus or Verilator | PB-03, PB-04, PB-05 |
| T3 | PWM-input with a small PERIOD, both directions, active at enable, unavailable pair | Icarus or Verilator | PB-06, PB-11, PB-13 |
| T4 | Compare DMA: record count after reset, compare plus width in one batch, illegal tag, overflow | Icarus or Verilator | PB-07, PB-08, PB-10, PB-16 |
| T5 | Async profile: capture stream read and refused compare write | Icarus or Verilator | PB-01, PB-02 |
| T6 | Outputs of reserved channels, edges during cap_clr, timeout 0, early capture read, timer-only reset | Icarus or Verilator | PB-12, PB-14, PB-15, PB-17, PB-18 |

## Not assessed

Simulation, lint, CDC, RDC, formal, synthesis, timing and power.
