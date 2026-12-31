# timer - Bug Report - verification

| Item | Value |
|---|---|
| Document | `bug_report/vlsit_timer_verification.md` |
| IP | timer |
| Top module and RTL baseline | `m_vlsit_timer`, commit `ea8b51b` |
| Version | 1 |
| Date | 2026-12-30 |
| Author | Claude Opus 5.6 |
| Evidence documents | `verification/code_coverage/README.md`, `spec/VLSIT_TIMER_HDS.md` |

**How to read this report.** It holds the bugs found by the step `verification`. Each bug has one table and appears in no other step report. The overall report in the `spec/` folder lists the bugs of all steps with their history. The author fills the analysis rows, writes `Pending` in `Engineer Confirmation` and leaves `Engineer`, `Date` and `Resolution` empty; only the engineer who decides fills them.

Allowed `Engineer Confirmation` values: `Pending` (author), `Fix RTL`, `Fix SDC`, `Fix setup`, `Update document`, `Waive`, `Need more info`.

Allowed `Classification` values: `RTL defect`, `Specification defect`, `Specification ambiguity`, `Constraint defect`, `Testbench defect`, `Tool or flow issue`, `Not a defect`.

Allowed `Status` values: `Open`, `Fixed - awaiting regression`, `Closed`.

## 1. Index

| Bug ID | Title | Severity | Classification | Proposed action | Engineer Confirmation | Status |
|---|---|---|---|---|---|---|
| BUG-005 | A capture edge is dropped in the clock after a read of a full channel FIFO | Low | RTL defect | Fix RTL | Fix RTL | Fixed - awaiting regression |

## 2. Summary

| Item | Count |
|---|---|
| Bugs | 1 |
| Critical | 0 |
| High | 0 |
| Medium | 0 |
| Low | 1 |
| Pending confirmation | 0 |
| Engineer confirmed | 1 |
| Closed | 0 |

## 3. Bugs

### BUG-005 A capture edge is dropped in the clock after a read of a full channel FIFO

| Field | Value |
|---|---|
| ID | BUG-005 |
| Title | A capture edge is dropped in the clock after a read of a full channel FIFO |
| Source ID | none |
| Found on | 2026-12-30 |
| Level | system |
| Found by | Reference model `tb_timer_model.sv` (check of the overflow events) |
| Testcase | Test 50 of `run_timer_top.py`, all configurations. It sweeps an edge across the read of a full FIFO for each capture channel. |
| Seed | not random |
| Log | not run in the repository; the command below writes `work/w32_a0_c4_o4_s0_t50.log` |
| Reproduction | `python verification/env/run_timer_top.py --work work --configs 0 --tests 50` |
| Symptom | The channel FIFO holds four records. The arbiter takes one of them, and in the next clock a capture edge arrives. Three records are stored at that time, but the edge is dropped and `ovfN` is set. In a sweep of 12 distances between the DMA acknowledge and the edge, exactly one distance gives the error. Icarus Verilog and Verilator give the same result. |
| Expected | REQ-CAP-005: the timer discards a new timestamp and sets the overrun flag when the FIFO is full. With three records in the FIFO the edge must be stored. |
| Root-cause analysis | `m_vlsit_sfifo_wr` calculates `reg_full` from the registered read pointer, so the flag falls one clock after the read pointer has moved. In that clock `m_vlsit_timer_fifo_ctrl` still sees `o_full` = 1: `w_push_accept` stays 0 and `o_overflow_event` is 1. The late flag is safe for the FIFO, because it never overwrites a record. Location: 002_SyncFIFO/rtl/m_vlsit_sfifo_wr.sv:157, rtl/m_vlsit_timer_fifo_ctrl.sv:65, rtl/m_vlsit_timer_fifo_ctrl.sv:67 |
| Evidence | Message of test 50: `BUG-005: 1 edges dropped although the channel FIFO had room` |
| Classification | RTL defect |
| Confidence | FACT (shown by simulation and the code) |
| Severity | Low: the edge is lost only when the channel FIFO was full one clock before, so the software or the DMA is already late. The loss is reported by `ovfN`; no stored record is damaged. |
| Proposed action | Fix RTL: the write side of the channel FIFOs gets the read pointer that already counts the read of this clock, so the full flag falls at the edge of the read. The first proposal, a full decision from `reg_level` alone, is not enough: the common FIFO also blocks the write with its own late flag. The shared FIFO stays unchanged. Test 50 fails before and passes after. |
| Conclusion | The full flag of the channel FIFO was one clock late after a read. The write side now sees the read in the same clock. |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan |
| Date | 2026-12-31 |
| Resolution | Corrected in the working tree, not committed: `rtl/m_vlsit_timer_fifo_ctrl.sv` and `rtl/m_vlsit_timer_ctrl.sv` (DEC-064). Before the fix test 50 fails; after it test 50 passes in all 22 configurations, and the full regression with Icarus Verilog gives 1,076 runs pass, 0 fail, 178 not applicable. With `PARA_ASIL_TARGET` 0 a side-by-side simulation with v0.22 shows no difference in 12 runs. The bug closes when the commit is named here. |
| Status | Fixed - awaiting regression |

## 4. Closing rules

- `Fix RTL`: the bug closes when the Resolution names the commit and the run IDs of the test failing before and passing after the fix.
- `Fix SDC`, `Fix setup`: the bug closes when the Resolution names the commit and the run or report that is clean after the change.
- `Update document`: the bug closes when the Resolution names the document and its new revision.
- `Waive`: the bug closes when the Resolution names the waiver ID with its reason, risk and the condition that would reopen it.
- `Need more info`: the bug stays open; the Resolution states the question and to whom it was asked.
