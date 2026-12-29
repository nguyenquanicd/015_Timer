# RDC review of m_vlsit_timer - 2026-12-29

## 1. Summary

**Result: the reset structure of the one-clock and safety builds is correct. With two clocks there is one RTL defect: a reset of only one side leaves the stream handshake out of step (G-01). Two rules for the SoC are missing in the specification (G-02, G-03).**

| Item | Value |
|---|---|
| Design | `m_vlsit_timer` |
| RTL | `rtl/`, commit `b19f027` |
| SDC | `sdc/m_vlsit_timer.sdc` |
| Tool report | absent; no commercial RDC tool was run |
| Waiver | absent |
| Domains | 4 |
| Crossings | 12 |
| Pulse / level | 0 / 12 |
| Mechanisms | 4 used, 0 claimed |
| Violations | 0 |
| Groups | 4 |
| Verdicts | fix RTL 1, fix SDC 0, waive 3, not RDC 0 |
| Check | `RESULT: PASS (0 error(s), 0 warning(s), 9 section(s), 4 figure(s), 4 group(s), engineer confirmed 4, pending 0)` |
| Gate | `RESULT: PASS, 4 finding(s)` |

**Method.** The crossings come from a flattened netlist (Yosys, before logic optimization), in which every flop keeps its register name. A script finds the clock and the reset of each flop and traces its data and enable inputs back to flops and ports. The scripts of the review skill were run first, but they do not follow a signal through module ports and found 1 crossing only, so their result is not used. Builds: `PARA_ASYNC` 1 with a 32-bit and a 64-bit counter, and `PARA_ASYNC` 0 with `PARA_ASIL_TARGET` 0, 1 and 2; 4 capture inputs and 4 outputs. The 32-bit and 64-bit two-clock builds have the same crossing registers; the 64-bit build only has more destination registers. The reset cases were then simulated with Icarus Verilog, with the random delay models of the synchronizers switched on.

## 2. Inputs

| Input | Path | SHA-256 | Present |
|---|---|---|---|
| RTL | `rtl/`, 35 files, commit `b19f027` | `6e139fc7701a8db17827a8c7434b65bbe80dcd0bf3454a3da837622a3ad9f795` (hash of the file hashes) | yes |
| SDC | `sdc/m_vlsit_timer.sdc` | `1ef3cdfe764e1a4f1c6e3aad8bd7049a2c92c27ae9e7347e2f24b4f8e38e0636` | yes |
| Specification | `spec/VLSIT_TIMER_HDS.md` v0.28 | `1b35113ceef3dbc1e4aa42d06b3b166df4b1c95bf505ff9cb5e9154f840469da` | yes |
| Tool report | - | - | no |
| Waiver | - | - | no |

## 3. Reset domains

| Domain | Reset signal | Assertion | Flops | Clock | Source (file:line) | SDC constraint |
|---|---|---|---|---|---|---|
| RST_APB | `o_rst_n_apb` of `u_clk_rst` | asynchronous, synchronous release | 137 (two clocks); 2190 / 913 / 931 (one clock, target 0 / 1 / 2) | `i_clk_apb` | m_vlsit_timer_clk_rst.sv:48 | m_vlsit_timer.sdc:53 |
| RST_TIMER | `o_rst_n_timer` of `u_clk_rst` | asynchronous, synchronous release | 4758 (two clocks, 32-bit); 2622 / 4741 / 5254 (one clock) | `i_clk_timer` | m_vlsit_timer_clk_rst.sv:53 | m_vlsit_timer.sdc:53 |
| RST_COPY | `reg_rst_n_copy` of the lockstep copies | asynchronous, released 2 clocks later | 2031 / 2375 (target 1 / 2) | `i_clk_timer` | m_vlsit_timer_dcls_core.sv:187 | timed as a normal path |
| NO_RESET | none | none | 984 (target 0, 32-bit); 1216 (target 1 and 2) | `i_clk_timer` | m_vlsit_timer_rec_mem.sv:106 | none needed |

The two flops of each reset synchronizer are reset by the reset inputs directly and are not counted. No reset passes through logic, except the AND of the two reset inputs in the one-clock builds (m_vlsit_timer_clk_rst.sv:44). With one clock the register block uses the APB reset (m_vlsit_csr_timer.sv:1227).

## 4. Reset domain crossings

R-01 to R-08 exist with `PARA_ASYNC` 1 only.

| Id | Signal | From (flop, domain) | To (flop, domain) | Function | Pulse or level | Relationship | Mechanism | Evidence |
|---|---|---|---|---|---|---|---|---|
| R-01 | `reg_req_toggle_apb` | RST_APB | RST_TIMER | Stream request toggle | level | asynchronous | `none` | m_vlsit_timer_apb_stream.sv:134, m_vlsit_timer_apb_stream.sv:117, m_vlsit_timer.sdc:62 |
| R-02 | `reg_ack_toggle_timer` | RST_TIMER | RST_APB | Stream acknowledge toggle | level | asynchronous | `none` | m_vlsit_timer_apb_stream.sv:146, m_vlsit_timer_apb_stream.sv:126, m_vlsit_timer.sdc:68 |
| R-03 | `reg_rd_req`, `reg_wr_req` | RST_APB | RST_TIMER | Register requests; 0 while idle, like their reset value | level | asynchronous | `crossing_flop` | m_vlsit_csr_timer.sv:1423, m_vlsit_csr_timer.sv:1455, m_vlsit_timer.sdc:62 |
| R-04 | `reg_rd_req_reg_dly`, `reg_wr_req_reg_dly` | RST_TIMER | RST_APB | Register acknowledges; 0 while idle, like their reset value | level | asynchronous | `crossing_flop` | m_vlsit_csr_timer.sv:1463, m_vlsit_csr_timer.sv:1411, m_vlsit_timer.sdc:68 |
| R-05 | `reg_addr`, `reg_wdata`, `reg_wstrb` | RST_APB | RST_TIMER | Register address, data and strobes | level | asynchronous | `crossing_flop` | m_vlsit_csr_timer.sv:1246, m_vlsit_csr_timer.sv:1558, m_vlsit_timer.sdc:62 |
| R-06 | `reg_rdata` | RST_TIMER | RST_APB | Register read data | level | asynchronous | `crossing_flop` | m_vlsit_csr_timer.sv:3890, m_vlsit_csr_timer.sv:3900, m_vlsit_timer.sdc:68 |
| R-07 | `reg_payload_apb`, `reg_cap_sel_apb`, `reg_cmp_sel_apb` | RST_APB | RST_TIMER | Stream payload and port selection | level | asynchronous | `crossing_flop` | m_vlsit_timer_apb_stream.sv:67, m_vlsit_timer_apb_stream.sv:151, m_vlsit_timer.sdc:62 |
| R-08 | `reg_response_timer` | RST_TIMER | RST_APB | Stream answer, straight to the APB ports | level | asynchronous | `crossing_flop` | m_vlsit_timer_apb_stream.sv:147, m_vlsit_timer_apb_stream.sv:108, m_vlsit_timer.sdc:68 |
| R-09 | APB and timer registers of the one-clock builds | RST_APB, RST_TIMER | RST_TIMER, RST_APB | All paths between the two synchronized resets with `PARA_ASYNC` 0 | level | synchronous | `sync` | m_vlsit_timer_clk_rst.sv:44, m_vlsit_timer_clk_rst.sv:45, m_vlsit_timer.sdc:53 |
| R-10 | inputs of the lockstep copies | RST_TIMER | RST_COPY | The copy leaves reset 2 clocks after the main logic | level | synchronous | `sequencer` | m_vlsit_timer_dcls_core.sv:187, m_vlsit_timer_dcls_ctrl.sv:206, m_vlsit_timer.sdc:53 |
| R-11 | record write and read control | RST_TIMER | NO_RESET | Control of the record memories, which have no reset | level | same clock | `none` | m_vlsit_timer_rec_mem.sv:106, m_vlsit_timer.sdc:53 |
| R-12 | record read data | NO_RESET | RST_TIMER | Records read from the memories | level | same clock | `none` | m_vlsit_timer_rec_mem.sv:109, m_vlsit_timer_ctrl.sv:289, m_vlsit_timer.sdc:53 |

## 5. Reset mechanisms

### 5.1 `sync`

- How it works: Each domain has one two-flop reset synchronizer: assertion is immediate, release follows the own clock. With one clock, both synchronizers get the AND of the two reset inputs, so either input resets everything.
- RTL evidence: m_vlsit_timer_clk_rst.sv:44
- Figure: ![sync](svg/01_reset_synchroniser.svg)
- Crossings: R-09
- Risk if the assumption fails: One domain runs against a partner that is still in reset.

### 5.2 `sequencer`

- How it works: Two flops release the lockstep copy exactly 2 clocks after the main logic, and the compare starts after that.
- RTL evidence: m_vlsit_timer_dcls_core.sv:187
- Figure: ![sequencer](svg/03_reset_sequencer.svg)
- Crossings: R-10
- Risk if the assumption fails: A false lockstep alarm after reset.

### 5.3 `crossing_flop`

- How it works: The receiving flop has its own reset and takes the value only while a request is active. In the idle state all requests and acknowledges have their reset value, so a reset of one side changes nothing on the other side.
- RTL evidence: m_vlsit_csr_timer.sv:1423, m_vlsit_csr_timer.sv:1463, m_vlsit_csr_timer.sv:1246, m_vlsit_csr_timer.sv:3890
- Figure: ![crossing_flop](svg/04_crossing_flop.svg)
- Crossings: R-03, R-04, R-05, R-06, R-07, R-08
- Risk if the assumption fails: A register takes a changing value. This is possible only when a reset arrives during an access, see G-02.

### 5.4 `none`

- How it works: R-01 and R-02: nothing keeps the two toggles equal when only one side is reset, see G-01. R-11 and R-12: the memories have no reset; their valid flags have one, see G-04.
- RTL evidence: m_vlsit_timer_apb_stream.sv:134, m_vlsit_timer_apb_stream.sv:146, m_vlsit_timer_rec_mem.sv:106, m_vlsit_timer_rec_mem.sv:109
- Figure: ![none](svg/06_no_mechanism.svg)
- Crossings: R-01, R-02, R-11, R-12
- Risk if the assumption fails: See G-01 and G-04.

## 6. Tool violation summary

No RDC tool report was available, so there are no tool violations to list.

## 7. Groups by root cause

| Group | Root cause | Members | Paths | Verdict | Evidence |
|---|---|---|---|---|---|
| G-01 | A reset of one side only leaves the stream handshake out of step | 2 | R-01, R-02 | fix RTL | m_vlsit_timer_apb_stream.sv:102, m_vlsit_timer_apb_stream.sv:104, m_vlsit_timer_apb_stream.sv:134, m_vlsit_timer_apb_stream.sv:145 |
| G-02 | The reset rule does not name register accesses | 6 | R-03, R-04, R-05, R-06, R-07, R-08 | waive | m_vlsit_csr_timer.sv:1246, m_vlsit_csr_timer.sv:1558 |
| G-03 | An APB access that starts before the internal reset release never ends | 1 | R-09 | waive | m_vlsit_timer_clk_rst.sv:48, m_vlsit_csr_timer.sv:1244 |
| G-04 | The record memories have no reset | 2 | R-11, R-12 | waive | m_vlsit_timer_rec_mem.sv:106, m_vlsit_timer_ctrl.sv:289 |

**Findings register**

| ID | Severity | Title | Evidence | Proposed verdict | Engineer Confirmation | Engineer | Date | Resolution |
|---|---|---|---|---|---|---|---|---|
| G-01 | Medium | A reset of one side only leaves the stream handshake out of step | m_vlsit_timer_apb_stream.sv:102, m_vlsit_timer_apb_stream.sv:104, m_vlsit_timer_apb_stream.sv:134, m_vlsit_timer_apb_stream.sv:145 | fix RTL | Fix RTL | Nguyen Quan | 2026-12-29 | BUG-002: see `bug_report/vlsit_timer_rdc_review.md` |
| G-02 | Low | The reset rule does not name register accesses | m_vlsit_csr_timer.sv:1246, m_vlsit_csr_timer.sv:1558 | waive | Waive | Nguyen Quan | 2026-12-29 | BUG-003: see `bug_report/vlsit_timer_rdc_review.md` |
| G-03 | Medium | An APB access that starts before the internal reset release never ends | m_vlsit_timer_clk_rst.sv:48, m_vlsit_csr_timer.sv:1244 | waive | Waive | Nguyen Quan | 2026-12-29 | BUG-004: see `bug_report/vlsit_timer_rdc_review.md` |
| G-04 | Low | The record memories have no reset | m_vlsit_timer_rec_mem.sv:106, m_vlsit_timer_ctrl.sv:289 | waive | Waive | Nguyen Quan | 2026-12-30 | Waived: the logic reads an entry only after it was written, so the unknown value after power-up is not used. Risk: an unknown value reaches the output if a read comes before the write. Reopen if the FIFO control or the memory changes. |

### 7.1 `G-01` A reset of one side only leaves the stream handshake out of step

- Members: R-01, R-02
- Assessment: With `PARA_ASYNC` 1 each reset input resets only its own side. The stream request and acknowledge are toggles, so after an odd number of beats they rest at 1. A reset of one side sets its toggle to 0 while the other side keeps 1. The timer side then sees a request that nobody made, and the APB side can take the old acknowledge as the answer to a new beat. The specification asks the SoC to stop the DMA and to avoid a pending stream access before a reset, but this fault also appears when the bus is idle.
- Test: Simulation, one side reset while idle, 3 clock ratios, 504 runs with 0 to 3 beats before the reset: 198 runs are wrong, all with 1 or 3 beats. In each of them the timer side does an extra operation, or a beat made during or soon after the reset ends at once without being done. An access during a timer reset returns 0 without PSLVERR. When both resets are asserted together, all runs are correct.
- Verdict: fix RTL
- Mechanism of the crossing: `none`
- Risk if accepted: A stream beat soon after the reset of one side is lost, or returns old or zero data without an error. The extra operation itself is answered with an error inside the timer and changes no record, because the reset or the zero payload stops it.
- Condition that invalidates the verdict: Not a waiver.
- Owner: RTL designer
- Fix: Reset both sides of the toggle pair when either reset is active. Two more reset synchronizers in `gen_async` do this; only the toggle flops and their two synchronizers use them. The one-clock and safety builds do not change. The constraint file needs a false path to the reset pins of the two new synchronizers.
- Why: Both toggles always start from 0 together, so they can not disagree. The change was tried on a copy of the RTL: the same 504 runs give 0 wrong results. The project RTL was not changed.
- Alternative: Without an RTL change: the specification can require that the SoC always asserts both resets together when `PARA_ASYNC` is 1.

```systemverilog
assign w_rst_n_hs_src = i_rst_n_apb & i_rst_n_timer;
m_vlsit_rst_sync u_hs_apb_rst_sync   (.i_clk_dst (i_clk_apb),   .i_rst_n_src (w_rst_n_hs_src), .o_rst_n_dst (w_rst_n_hs_apb));
m_vlsit_rst_sync u_hs_timer_rst_sync (.i_clk_dst (i_clk_timer), .i_rst_n_src (w_rst_n_hs_src), .o_rst_n_dst (w_rst_n_hs_timer));
// p_ff_apb_stream and u_ack_toggle_sync use w_rst_n_hs_apb
// p_ff_timer_stream and u_req_toggle_sync use w_rst_n_hs_timer
```

### 7.2 `G-02` The reset rule does not name register accesses

- Members: R-03, R-04, R-05, R-06, R-07, R-08
- Assessment: An APB reset clears the register address and data at once, without the timer clock. If a register write is just being taken in the timer clock, a timer register can sample a changing value. REQ-RESET-001 forbids a pending stream access at a reset, but it does not name register accesses.
- Test: Simulation, reset at 140 moments of a register write, 3 clock ratios: after a timer reset the access always ends and the register is valid; after an APB reset the register always holds the old or the new value. Simulation does not show metastability, so it does not prove this case safe.
- Verdict: waive
- Mechanism of the crossing: `crossing_flop`
- Risk if accepted: One configuration register can hold a wrong value after an APB reset in the middle of a write.
- Condition that invalidates the verdict: The waiver holds only when the specification forbids every APB access at the start of a reset with `PARA_ASYNC` 1. This sentence must be added to REQ-RESET-001.
- Owner: SoC integrator (confirmed 2026-12-30)

### 7.3 `G-03` An APB access that starts before the internal reset release never ends

- Members: R-09
- Assessment: The internal reset is released a few clocks after the reset pin. An access whose SETUP phase falls into this time is not seen by the IP, and PREADY stays 0. The bus then waits forever. This holds for all builds. The specification does not say how long the SoC must wait.
- Test: Simulation with random release delay, 8 seeds, 3 builds (two clocks; one clock with `PARA_ASIL_TARGET` 0 and 2): accesses that start 1, 2 or 3 clocks after the release can hang; from 4 clocks on all accesses are correct. No false lockstep alarm was seen.
- Verdict: waive
- Mechanism of the crossing: `sync`
- Risk if accepted: The bus stops after a reset if a manager starts too early.
- Condition that invalidates the verdict: The waiver holds only when the specification requires that the first SETUP phase starts at least 4 APB clocks after the release of both resets. For two clocks the timer must also have left reset, or the first register access waits for it.
- Owner: SoC integrator (confirmed 2026-12-30)

### 7.4 `G-04` The record memories have no reset

- Members: R-11, R-12
- Assessment: The record memories keep their content through a reset, and a record that is written at that moment can be damaged. The valid flags and pointers are reset, so the logic never uses such a record as valid. The specification allows this: the payload needs no reset.
- Test: Checked in the netlist: only record payload flops have no reset.
- Verdict: waive
- Mechanism of the crossing: `none`
- Risk if accepted: Software that reads the capture data register without a valid flag reads an undefined value.
- Condition that invalidates the verdict: The waiver ends if a record is used without its valid flag.
- Owner: RTL designer (confirmed 2026-12-30)

**Audit sample.** `vlsit_review_gate.py sample` selected 1 of 4 findings. Every finding was traced to the RTL.

| Sampled finding | Judgement | Basis |
|---|---|---|
| G-01 | tp | RTL lines and netlist read again; simulated |

False positives: 0. False negatives: 0 found. The same author made the review and the audit, so this is not an independent check.

## 8. SDC gaps

| Gap | What is missing | Where it should be added | Effect on the review |
|---|---|---|---|
| None today | The reset inputs have a false path (m_vlsit_timer.sdc:53), and the release of the internal resets is timed | - | None |
| After the fix of G-01 | A false path to the reset pins of the two new reset synchronizers | `sdc/m_vlsit_timer.sdc`, part `PARA_ASYNC=1` | The fix is not complete without it |

## 9. Open questions and limits

- G-01: change the RTL, or require that both resets are always asserted together? The review recommends the RTL change.
- Not analysed: scan mode. The reset synchronizers of this IP have no scan input; the reset control during scan is a SoC or test question.
- Not analysed: a commercial RDC tool was not available.
- The simulations use one behavioral bus manager and a 32-bit counter. They do not model metastability inside the register block.
