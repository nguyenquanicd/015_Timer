# timer - Bug Report - cdc_review

| Item | Value |
|---|---|
| Document | `bug_report/vlsit_timer_cdc_review.md` |
| IP | timer |
| Top module and RTL baseline | `m_vlsit_timer`, commit `b19f027` |
| Version | 1 |
| Date | 2026-12-29 |
| Author | Claude Opus 5.6 |
| Evidence documents | `review/cdc_rdc_2026-12-29/cdc/`, `spec/VLSIT_TIMER_HDS.md` v0.28 |

**How to read this report.** It holds the bugs found by the step `cdc_review`. Each bug has one table and appears in no other step report. The overall report in the `spec/` folder lists the bugs of all steps with their history. The author fills the analysis rows, writes `Pending` in `Engineer Confirmation` and leaves `Engineer`, `Date` and `Resolution` empty; only the engineer who decides fills them.

Allowed `Engineer Confirmation` values: `Pending` (author), `Fix RTL`, `Fix SDC`, `Fix setup`, `Update document`, `Waive`, `Need more info`.

Allowed `Classification` values: `RTL defect`, `Specification defect`, `Specification ambiguity`, `Constraint defect`, `Testbench defect`, `Tool or flow issue`, `Not a defect`.

Allowed `Status` values: `Open`, `Fixed - awaiting regression`, `Closed`.

## 1. Index

| Bug ID | Title | Severity | Classification | Proposed action | Engineer Confirmation | Status |
|---|---|---|---|---|---|---|
| BUG-001 | No limit for the delay between the two synchronizer flops | Medium | Constraint defect | Fix SDC | Fix SDC | Fixed - awaiting regression |

## 2. Summary

| Item | Count |
|---|---|
| Bugs | 1 |
| Critical | 0 |
| High | 0 |
| Medium | 1 |
| Low | 0 |
| Pending confirmation | 0 |
| Engineer confirmed | 1 |
| Closed | 0 |

## 3. Bugs

### BUG-001 No limit for the delay between the two synchronizer flops

| Field | Value |
|---|---|
| ID | BUG-001 |
| Title | No limit for the delay between the two synchronizer flops |
| Source ID | `vlsit_cdc_2026-12-29.md#F-01` |
| Found on | 2026-12-29 |
| Level | review |
| Found by | CDC review, netlist trace and OpenSTA |
| Testcase | not applicable |
| Seed | not applicable |
| Log | not run |
| Reproduction | Place the two flops far apart; timing analysis reports no violation |
| Symptom | `sdc/m_vlsit_timer.sdc` has no limit between the first and the second flop of the type 1 synchronizers |
| Expected | The settling time of a synchronizer is protected by a delay limit or by one two-flop cell |
| Root-cause analysis | The library wrapper with cell type 1 has two separate flops (m_vlsit_timer_apb_stream.sv:115, m_vlsit_timer_pin_sync.sv:33, m_vlsit_timer.sdc:53). The path between them is timed as a normal path of one clock. |
| Evidence | m_vlsit_timer_apb_stream.sv:115, m_vlsit_timer_pin_sync.sv:33, m_vlsit_timer.sdc:53 |
| Classification | Constraint defect |
| Confidence | FACT |
| Severity | Medium: Placement can use up the settling time, and the failure rate of the synchronizers rises without any timing violation. |
| Proposed action | Fix SDC: Add a limit of half a period from the first flop. It was tried in OpenSTA on the 32-bit two-clock netlist: the pattern finds all 7 first flops, and the worst slack is 0.80 ns. Test: count the flops found and read the slack. |
| Conclusion | Add the limit to the constraint file. The RTL does not change. |
| Engineer Confirmation | Fix SDC |
| Engineer | Nguyen Quan |
| Date | 2026-12-29 |
| Resolution | Corrected in the working tree, not committed: `sdc/m_vlsit_timer.sdc`, first flop of each synchronizer limited to half a period (DEC-062). OpenSTA estimate, 32-bit and 64-bit two-clock netlists: 7 first flops found, worst slack 0.80 ns. |
| Status | Fixed - awaiting regression |

## 4. Closing rules

- `Fix RTL`: the bug closes when the Resolution names the commit and the run IDs of the test failing before and passing after the fix.
- `Fix SDC`, `Fix setup`: the bug closes when the Resolution names the commit and the run or report that is clean after the change.
- `Update document`: the bug closes when the Resolution names the document and its new revision.
- `Waive`: the bug closes when the Resolution names the waiver ID with its reason, risk and the condition that would reopen it.
- `Need more info`: the bug stays open; the Resolution states the question and to whom it was asked.
