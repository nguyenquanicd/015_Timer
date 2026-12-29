# timer - Bug Report - rdc_review

| Item | Value |
|---|---|
| Document | `bug_report/vlsit_timer_rdc_review.md` |
| IP | timer |
| Top module and RTL baseline | `m_vlsit_timer`, commit `b19f027` |
| Version | 1 |
| Date | 2026-12-29 |
| Author | Claude Opus 5.6 |
| Evidence documents | `review/cdc_rdc_2026-12-29/rdc/`, `spec/VLSIT_TIMER_HDS.md` v0.28 |

**How to read this report.** It holds the bugs found by the step `rdc_review`. Each bug has one table and appears in no other step report. The overall report in the `spec/` folder lists the bugs of all steps with their history. The author fills the analysis rows, writes `Pending` in `Engineer Confirmation` and leaves `Engineer`, `Date` and `Resolution` empty; only the engineer who decides fills them.

Allowed `Engineer Confirmation` values: `Pending` (author), `Fix RTL`, `Fix SDC`, `Fix setup`, `Update document`, `Waive`, `Need more info`.

Allowed `Classification` values: `RTL defect`, `Specification defect`, `Specification ambiguity`, `Constraint defect`, `Testbench defect`, `Tool or flow issue`, `Not a defect`.

Allowed `Status` values: `Open`, `Fixed - awaiting regression`, `Closed`.

## 1. Index

| Bug ID | Title | Severity | Classification | Proposed action | Engineer Confirmation | Status |
|---|---|---|---|---|---|---|
| BUG-002 | A reset of one side only leaves the stream handshake out of step | Medium | RTL defect | Fix RTL | Fix RTL | Fixed - awaiting regression |
| BUG-003 | The reset rule does not name register accesses | Low | Specification ambiguity | Update document | Update document | Fixed - awaiting regression |
| BUG-004 | An APB access that starts before the internal reset release never ends | Medium | Specification ambiguity | Update document | Update document | Fixed - awaiting regression |

## 2. Summary

| Item | Count |
|---|---|
| Bugs | 3 |
| Critical | 0 |
| High | 0 |
| Medium | 2 |
| Low | 1 |
| Pending confirmation | 0 |
| Engineer confirmed | 3 |
| Closed | 0 |

## 3. Bugs

### BUG-002 A reset of one side only leaves the stream handshake out of step

| Field | Value |
|---|---|
| ID | BUG-002 |
| Title | A reset of one side only leaves the stream handshake out of step |
| Source ID | `RDC_REVIEW_TIMER.md#G-01` |
| Found on | 2026-12-29 |
| Level | review |
| Found by | RDC review, netlist trace and simulation |
| Testcase | not applicable |
| Seed | not applicable |
| Log | not run |
| Reproduction | `PARA_ASYNC` 1: do 1 or 3 stream beats, wait until the bus is idle, reset one side only, then start a stream beat |
| Symptom | Simulation, one side reset while idle, 3 clock ratios, 504 runs with 0 to 3 beats before the reset: 198 runs are wrong, all with 1 or 3 beats. In each of them the timer side does an extra operation, or a beat made during or soon after the reset ends at once without being done. An access during a timer reset returns 0 without PSLVERR. When both resets are asserted together, all runs are correct. |
| Expected | REQ-RESET-001: reset clears the request and acknowledge state of the stream; REQ-IF-003: exactly one beat for each access |
| Root-cause analysis | With `PARA_ASYNC` 1 each reset input resets only its own side. The stream request and acknowledge are toggles, so after an odd number of beats they rest at 1. A reset of one side sets its toggle to 0 while the other side keeps 1. The timer side then sees a request that nobody made, and the APB side can take the old acknowledge as the answer to a new beat. The specification asks the SoC to stop the DMA and to avoid a pending stream access before a reset, but this fault also appears when the bus is idle. Location: m_vlsit_timer_apb_stream.sv:102, m_vlsit_timer_apb_stream.sv:104, m_vlsit_timer_apb_stream.sv:134, m_vlsit_timer_apb_stream.sv:145 |
| Evidence | m_vlsit_timer_apb_stream.sv:102, m_vlsit_timer_apb_stream.sv:104, m_vlsit_timer_apb_stream.sv:134, m_vlsit_timer_apb_stream.sv:145 |
| Classification | RTL defect |
| Confidence | FACT |
| Severity | Medium: A stream beat soon after the reset of one side is lost, or returns old or zero data without an error. The extra operation itself is answered with an error inside the timer and changes no record, because the reset or the zero payload stops it. |
| Proposed action | Fix RTL: Reset both sides of the toggle pair when either reset is active. Two more reset synchronizers in `gen_async` do this; only the toggle flops and their two synchronizers use them. The one-clock and safety builds do not change. The constraint file needs a false path to the reset pins of the two new synchronizers. Both toggles always start from 0 together, so they can not disagree. The change was tried on a copy of the RTL: the same 504 runs give 0 wrong results. The project RTL was not changed. Without an RTL change: the specification can require that the SoC always asserts both resets together when `PARA_ASYNC` is 1. |
| Conclusion | The toggle pair must be reset together. The review recommends the RTL change. |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan |
| Date | 2026-12-29 |
| Resolution | Corrected in the working tree, not committed: `rtl/m_vlsit_timer_apb_stream.sv` (DEC-061). The method differs from the first proposal: the timer reset clears the toggles of both sides, and an APB reset leaves them as they are, so no reset reaches the running timer clock domain. Test 19 of `run_timer_top.py` fails on commit b19f027 and passes after the change, with 32 and 64 bits; 504 reset cases: 198 wrong before, 0 after. Full regression: 407 pass, 0 fail, 77 not applicable. |
| Status | Fixed - awaiting regression |

### BUG-003 The reset rule does not name register accesses

| Field | Value |
|---|---|
| ID | BUG-003 |
| Title | The reset rule does not name register accesses |
| Source ID | `RDC_REVIEW_TIMER.md#G-02` |
| Found on | 2026-12-29 |
| Level | review |
| Found by | RDC review, netlist trace and simulation |
| Testcase | not applicable |
| Seed | not applicable |
| Log | not run |
| Reproduction | `PARA_ASYNC` 1: assert the APB reset while a register write is in progress |
| Symptom | Simulation, reset at 140 moments of a register write, 3 clock ratios: after a timer reset the access always ends and the register is valid; after an APB reset the register always holds the old or the new value. Simulation does not show metastability, so it does not prove this case safe. |
| Expected | The specification states every access that must not be open at a reset |
| Root-cause analysis | An APB reset clears the register address and data at once, without the timer clock. If a register write is just being taken in the timer clock, a timer register can sample a changing value. REQ-RESET-001 forbids a pending stream access at a reset, but it does not name register accesses. Location: m_vlsit_csr_timer.sv:1246, m_vlsit_csr_timer.sv:1558 |
| Evidence | m_vlsit_csr_timer.sv:1246, m_vlsit_csr_timer.sv:1558 |
| Classification | Specification ambiguity |
| Confidence | INFERENCE |
| Severity | Low: One configuration register can hold a wrong value after an APB reset in the middle of a write. |
| Proposed action | Update document: REQ-RESET-001 shall forbid every APB access, not only stream accesses, at the start of a reset with `PARA_ASYNC` 1. |
| Conclusion | The RTL can stay. The specification needs one more rule for the SoC. |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan |
| Date | 2026-12-29 |
| Resolution | Corrected in the working tree, not committed: `spec/VLSIT_TIMER_HDS.md` v0.29, REQ-RESET-001 and section 7.3 (DEC-063). |
| Status | Fixed - awaiting regression |

### BUG-004 An APB access that starts before the internal reset release never ends

| Field | Value |
|---|---|
| ID | BUG-004 |
| Title | An APB access that starts before the internal reset release never ends |
| Source ID | `RDC_REVIEW_TIMER.md#G-03` |
| Found on | 2026-12-29 |
| Level | review |
| Found by | RDC review, netlist trace and simulation |
| Testcase | not applicable |
| Seed | not applicable |
| Log | not run |
| Reproduction | Start an APB access 1 to 3 clocks after the release of the reset pins |
| Symptom | Simulation with random release delay, 8 seeds, 3 builds (two clocks; one clock with `PARA_ASIL_TARGET` 0 and 2): accesses that start 1, 2 or 3 clocks after the release can hang; from 4 clocks on all accesses are correct. No false lockstep alarm was seen. |
| Expected | The specification states when the first access may start |
| Root-cause analysis | The internal reset is released a few clocks after the reset pin. An access whose SETUP phase falls into this time is not seen by the IP, and PREADY stays 0. The bus then waits forever. This holds for all builds. The specification does not say how long the SoC must wait. Location: m_vlsit_timer_clk_rst.sv:48, m_vlsit_csr_timer.sv:1244 |
| Evidence | m_vlsit_timer_clk_rst.sv:48, m_vlsit_csr_timer.sv:1244 |
| Classification | Specification ambiguity |
| Confidence | FACT |
| Severity | Medium: The bus stops after a reset if a manager starts too early. |
| Proposed action | Update document: The first SETUP phase shall start at least 4 APB clocks after the release of both resets. |
| Conclusion | The RTL can stay. The specification needs one more rule for the SoC. |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan |
| Date | 2026-12-29 |
| Resolution | Corrected in the working tree, not committed: `spec/VLSIT_TIMER_HDS.md` v0.29, REQ-RESET-003 and section 7.3 (DEC-063). Test 30 of `run_timer_top.py` covers the limit in all eleven configurations. |
| Status | Fixed - awaiting regression |

## 4. Closing rules

- `Fix RTL`: the bug closes when the Resolution names the commit and the run IDs of the test failing before and passing after the fix.
- `Fix SDC`, `Fix setup`: the bug closes when the Resolution names the commit and the run or report that is clean after the change.
- `Update document`: the bug closes when the Resolution names the document and its new revision.
- `Waive`: the bug closes when the Resolution names the waiver ID with its reason, risk and the condition that would reopen it.
- `Need more info`: the bug stays open; the Resolution states the question and to whom it was asked.
