# Results of the bug fixes - m_vlsit_timer v0.22

Date: 2026-12-24. Old RTL: commit b97f5fc. New RTL: working tree, not committed.
Decision: the user asked to fix all bugs and to add the improvements, and selected the design options DEC-042 to DEC-044.

## Before and after

Configurations: A = 32-bit sync, B = 64-bit sync, C = 32-bit async, D = 64-bit async, all with 4 inputs and 4 outputs; E = 32-bit sync with 3 inputs and 2 outputs; F = 32-bit sync with 8 inputs and 8 outputs.

| Bug | Test | Old RTL fails in | New RTL |
|---|---|---|---|
| PB-01, PB-02 | 1 | C, D | Pass in A to F |
| PB-03 | 3 | A, C, E, F | Pass in A to F |
| PB-04 | 4, 104 | A to F | Pass in A to F |
| PB-05 | 5 | A to F | Pass in A to F |
| PB-06 | 6, 106 | A to F | Pass in A to F |
| PB-07 | 7 | A to F | Pass in A to F |
| PB-08 | 8 | A, B, E, F | Pass in A to F |
| PB-09 | Netlist (Yosys) | Output driven by a multiplexer | Output driven by a flop |
| PB-10 | 10 | A to F | Pass in A to F |
| PB-11 | 11 | A to F | Pass in A to F |
| PB-12 | 12 | A to F | Pass in A to F |
| PB-13 | 13 | E | Pass in E; not applicable in the others |
| PB-14 | 14 | A to F | Pass in A to F |
| PB-15 | 15 | A to F | Pass in A to F |
| PB-16 | 16 | A to F | Pass in A to F |
| PB-17 | 17 | A, B, E, F | Pass in A, B, E, F; not applicable to async |
| PB-18 | 18 | A, B, E, F | Pass in A, B, E, F; not applicable to async |
| Added functions | 20 to 28, 121 | Not present | Pass in A to F |

Total on the new RTL: 159 pass, 0 fail, 9 not applicable. After this run only a comment in `m_vlsit_timer_dma.sv` changed; tests 1, 7, 8, 10, 16, 20, 27 and 28 then passed again in A and D.

Notes on the evidence:

- Icarus cannot compile two enum assignments of the old DMA block. The old RTL was simulated with these two lines written as `if/else`.
- Test 8 had a wrong value for configuration E in the first version. The corrected test was run again on the old RTL in A and E, where it fails, and on the new RTL in A to F, where it passes.
- The DMA block test passes with 32-bit records on the old and the new RTL. It does not support 64-bit records and fails in the same way on both.

## Lint and rules

| Check | Old RTL | New RTL |
|---|---|---|
| Verilator, errors | 0 | 0 |
| Verilator, warnings in A / B / C / E | 43 / 41 / 42 / 43 | 43 / 41 / 42 / 43, none added |
| VLSIT rule check, errors | 54 (51 COM-13, 3 R-100) | 52 (49 COM-13, 3 R-100) |

COM-13 asks for one `if` chain per register, and R-100 for no parameter condition inside a register process. Both are structure rules. The remaining errors are in code that these fixes did not need to change.

## Rule and lint cleanup after v0.22

The code was restructured without a change of function. The table compares it with the released v0.22.

| Check | v0.22 | After the cleanup |
|---|---|---|
| VLSIT rule check, errors / warnings | 52 / 147 | 0 / 144 |
| Verilator, warnings in A / B / C / E | 43 / 41 / 42 / 43 | 19 / 19 / 18 / 19 |
| Top-level simulation, six configurations | 159 pass, 0 fail, 9 not applicable | 159 pass, 0 fail, 9 not applicable |

- Each register now has one selection statement with its priority written out (COM-13), and the APB stream registers load in every build (R-100).
- Sticky flags inside the FIFO and PWM-input blocks that no output used were removed. The status bits in the CSR are unchanged.
- Remaining lint warnings: 17 in `000_Common`, and 1 or 2 in the generated CSR file (`i_apb_pprot[2,0]`, which the APB protection check does not need, and `w_rd_ack_fall`, a generator output used only in the asynchronous profile). They need a change of the library or of the generator.
- Yosys equivalence check against v0.22, two-value logic: each changed block is proven at 32 and 64 bits, and the whole IP is proven in three configurations: default, 3 inputs with 2 outputs, and 64-bit asynchronous.

## Write lost at an update boundary

Found during the cleanup and also present in the first v0.22 release. In `m_vlsit_timer_timing_stage`, a value whose write completed in the same clock in which an older pending value became active was lost: clearing the pending flag had priority over setting it. PERIOD, compare, timeout and one-pulse width use this block.

- Fix: the new value has priority, so it stays pending and becomes active at the next activation.
- Tests 29 (compare) and 129 (PERIOD) write two values back to back at each of 50 positions in a 50-clock period. In configurations A and D the old RTL loses the last value at 1 to 4 positions, and the fixed RTL at none.
- Timeout and one-pulse width have no top-level test of this case; they use the same block.
- After the fix: 171 pass, 0 fail, 9 not applicable in six configurations. The rule check and lint results do not change.

## Shorter paths for the 600 MHz target

| Path | Change |
|---|---|
| Counter end of period to update and reload | The end-of-period and prescaler results are registered one clock ahead. The DMA update decode no longer waits for the update event |
| One-pulse and timeout compares | An equality test without a carry chain (`m_vlsit_timer_inc_match`) replaces the add and magnitude compare |
| Choice of the next capture FIFO | The choice is registered, made from the FIFO levels one clock ahead |
| APB pins to the DMA stream logic, same-clock build | The APB SETUP phase loads the request into flops |
| Timeout start and restart (second round) | A zero flag is stored with each timing value, so no wide zero test follows the start logic |
| DMA update into the counter (second round) | A zero flag moves with each DMA record |
| DMA stream checks (second round) | Capture and compare beats have separate accept conditions; the redundant word counter was removed |
| Capture FIFO choice after a DMA clear (second round) | Two searches run in parallel and the queue state selects one |
| Capture FIFO search (third round) | `m_vlsit_timer_rr_search` replaces the chain of eight steps with two parallel fixed-priority searches |
| DMA update to the end-of-period flag (fourth round) | The PERIOD and prescaler targets of a batch are decoded when the batch is accepted, and stored in four flops |
| Compare value to the output pin (second round) | The wide compare drives only the last selection |

Depth estimate after the first round, 32-bit build (Yosys, generic two-input gates, speed-optimized mapping): the longest path went from 34 to 21 levels, and the register inputs and outputs above 16 levels from 1,999 of 10,811 to 569 of 10,926. In the 64-bit asynchronous build they went from 38 to 23 levels and from 3,725 to 1,087. The guide value is 16 levels for 600 MHz. After the second round the 32-bit build had 6 above 16 levels, with a longest path of 25 levels in the capture FIFO search. After the third round it had 1 of 10,975: the DMA update to the end-of-period flag of the counter, at 19 levels. After the fourth round the longest path is 17 levels in both builds: 1 of 10,935 is above 16 in the 32-bit build (a DMA update into the counter value), and 5 of 17,031 in the 64-bit asynchronous build (register read data in `m_vlsit_csr_timer`). The estimate moves by a couple of levels between runs. This is an estimate, not a timing result.

Interface timing and register behavior do not change:

- Counter, channel and DMA block: proven identical to the previous RTL by Yosys temporal induction at 32 and 64 bits. Deliberately broken copies were not accepted.
- Whole IP: 24 random runs next to the previous RTL (32-bit, 64-bit with 8 channels, 32-bit asynchronous), all outputs compared at every clock, no difference. The metastability model was off in these runs.
- Regression: 171 pass, 0 fail, 9 not applicable in six configurations. Lint warnings are unchanged; the rule check has 0 errors and 137 warnings.
- Test 14 found a lost capture in a first version of the FIFO choice, and the random runs found a different record order in the second version. Both were corrected before these results. The proofs, the random runs and the regression were run on the final RTL.
- Third round: the new search gives the same choice as the old one in all 2,048 input combinations. The random runs, the regression, lint and the rule check were repeated with the same results.
- Fourth round: the DMA block proof was repeated at 32 and 64 bits, and a broken copy was not accepted at 32 bits. The random runs, the regression, lint and the rule check were repeated with the same results.

## Open items

- Not run: CDC, RDC, formal, synthesis, timing analysis, coverage. The SDC template was read by a Tcl interpreter with stub commands only.
- Clock frequency target: 600 MHz (user, 2026-12-24); not yet confirmed by synthesis or STA.
- The waveform figures were not redrawn. In them, timer outputs change one clock earlier than in v0.22, and WF-011 uses older signal names.
- Independent period per channel: not included.
