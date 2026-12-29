# TIMER_ASIL_D Safety Specification

| Item | Value |
|---|---|
| Version / date | 0.9 / 2026-12-29 |
| Target | ASIL D |
| Source specification | VLSIT_TIMER_HDS.md 0.28 and RTL of 015_Timer with the changes REC-09, REC-10, REC-14 and REC-15 and shorter paths (specification v0.28), PARA_ASIL_TARGET 2 |
| Development | Safety Element out of Context (SEooC) |
| Selected configuration | CFG-3 ASIL D set |
| Result | PASS (estimate), score 93.3 |
| Credited mechanisms at integration | SM-09, SM-10, SM-11 |
| Evidence level | ESTIMATE |
| Diagrams | timer_asil_d_safety.drawio |
| FMEDA workbook | timer_asil_d_fmeda.xlsx |
| Safety manual | timer_asil_d_safety_manual.md |

> This document supports an ISO 26262:2018 safety case. It is not a certificate, a confirmation review or a functional safety assessment. Failure rates or coverages are assumptions, so the verdict compares configurations and is not sign-off evidence.

## Tóm tắt tiếng Việt (Vietnamese summary)

**Kết quả (ước tính, chưa phải bằng chứng sign-off), tính từ RTL của đặc tả v0.28:**

| Cấu hình | Nội dung | ASIL B | ASIL D |
|---|---|---|---|
| CFG-0 | `PARA_ASIL_TARGET` = 0, không có cơ chế nào | không đạt | không đạt |
| CFG-2 | bộ ASIL B cũ, không có SM-06, chỉ để so sánh | đạt: 95,14 %; đếm chặt 89,5 % | không đạt |
| CFG-2A | **bộ ASIL B**, có trong RTL với giá trị 1 | đạt: 98,12 %; đếm chặt 91,9 % | không đạt |
| CFG-3 | **bộ ASIL D**, có trong RTL với giá trị 2 | đạt | đạt: 99,63 %; đếm chặt 99,1 % |

Số phần trăm là SPFM của lỗi vĩnh viễn, lấy ở mục tiêu an toàn (SG) yếu nhất. Báo cáo này xét mục tiêu ASIL D, tức `PARA_ASIL_TARGET` = 2, cấu hình CFG-3.

**Thay đổi chính của bản 0.8 và 0.9:** chỉ cập nhật ước lượng timing (OI-08); RTL và các chỉ số an toàn không đổi.

**Bản 0.7:** hai đường logic dài của RTL được rút ngắn; các chỉ số an toàn gần như không đổi.

**Bản 0.6:** RTL có bốn cải tiến REC-09, REC-10, REC-14 và REC-15. Diện tích hai cấu hình an toàn giảm khoảng 20 %. Kích thước khối và tỉ lệ các kiểu lỗi được đo lại.

Công cụ tính điểm giờ xét từng mục tiêu an toàn riêng. Vì vậy số của bản 0.5 không so sánh trực tiếp được; mục 1 có số của bản 0.5 tính lại theo cách mới. SPFM giảm nhẹ do phần cứng an toàn nhỏ hơn, còn PMHF không tăng.

**Việc bắt buộc của người tích hợp SoC:** bộ giám sát clock (SM-09), bộ giám sát reset (SM-10) và LBIST khi khởi động (SM-11) **nằm ngoài IP** nhưng được tính vào điểm. SoC phải tự làm theo mục 2. Cột `Element alone` cho kết quả khi thiếu chúng.

**Bus manager phải tạo và kiểm tra mã của SM-06 (AOU-13), ở cả ASIL B và ASIL D.** Nếu không kiểm tra dữ liệu đọc, SPFM của ASIL D còn 96,9 %: **không đạt**. ASIL B còn 95,2 %, vẫn đạt theo cách đếm chuẩn, nhưng chỉ 89,5 % theo cách đếm chặt.

**Kiểm tra khi khởi động:** phần mềm tiêm được một lỗi vào trước mỗi bộ phát hiện trong IP rồi đọc lại cảnh báo.

**Rủi ro chính:**

1. Tỉ lệ lỗi là số giữ chỗ; độ bao phủ lấy từ tài liệu và lập luận. Cần dữ liệu của nhà máy và chiến dịch tiêm lỗi.
2. Nếu chỉ tính logic chức năng đang dùng (đếm chặt), CFG-3 đạt 99,1 %, chỉ hơn ngưỡng 99 % một chút. CFG-2A đạt 91,9 %, trên ngưỡng 90 % (mục 8).
3. Trong netlist phẳng, số cell tăng khoảng 60 % (ASIL B) và 69 % (ASIL D) so với giá trị 0, vẫn cao hơn nhiều so với giới hạn giả định 35 %.
4. 600 MHz mới chỉ đạt trong ước lượng với thư viện tự sinh và một clock (OI-08), chưa phải sign-off. Slack nhỏ nhất là 0,262 ns (ASIL B) và 0,245 ns (ASIL D) khi FO4 = 10 ps, ở các ngõ ra đọc APB.

## 1. Scope and element description

The element is the Timer with 4 capture inputs, 4 outputs, a 32-bit counter and one clock (`PARA_ASYNC` 0). The whole Timer is safety relevant. Channels 4 to 7 do not exist in this configuration and are left out (OI-04).

Parameter `PARA_ASIL_TARGET` selects the set of mechanisms at elaboration.

| Value | Set | Configuration here |
|---|---|---|
| 0 (default) | no safety mechanism | CFG-0 |
| 1 | ASIL B set | CFG-2A |
| 2 | ASIL D set | CFG-3 |

Values 1 and 2 are different designs, so each has its own scan of the RTL, its own sizes and its own report. This file reports target ASIL D, value 2, configuration CFG-3.

Changes from version 0.7 to 0.9:

- A timing estimate with OpenSTA replaces the count of logic levels in OI-08. The RTL, the failure modes and all scores are unchanged.

Changes from version 0.6 to 0.7:

- Two paths of the safety builds are shorter. Each word of the queue head has a code tree of its own, and the valid flag selects the finished code (REC-14). An injected register error acts at the compare (REC-15). The function of the read code is proven equal for 32 and 64 bits.
- The estimate of the longest path is 19 logic levels for ASIL B and 20 for ASIL D, as in version 0.5.
- The sizes and shares are measured again: 116 826 gate equivalents for ASIL B and 125 893 for ASIL D, 196 and 158 more than version 0.6. No failure mode, coverage or number of a row changed.

Changes from version 0.5 to 0.6:

- REC-09: the registers of channels 4 to 7 and the upper value words have no flops in the safety builds. The register block shrinks from 25 532 to 10 955 gate equivalents and from 2163 to 879 flops. The rows FM-217, FM-218 and FM-227 are retired; all other numbers stay.
- REC-15: SM-02 checks one register in each cycle. With its code store it shrinks from 20 190 to 5 933 gate equivalents. An error raises the alarm within 72 cycles, 0.12 us at 600 MHz.
- REC-14: the read code of the queue head is made in front of the 38 AND gates. The rows of these gates now have the coverage of SM-06.
- REC-10: the source of the PERIOD stage has no unused value. No effect on the netlist.
- The estimate of the longest path rose from 19 to 21 logic levels (ASIL B) and from 20 to 23 (ASIL D). Version 0.7 takes this back.
- The whole ASIL B build shrinks from 146 278 to 116 630 gate equivalents, the ASIL D build from 155 574 to 125 735.
- **The tool now computes the metrics for each safety goal, and the table shows the weakest one.** So the results of version 0.5 cannot be compared directly. The next table has version 0.5 again with the new method.

| Result, weakest goal | 0.5 as published | 0.5, new method | 0.6, new method |
|---|---|---|---|
| CFG-2A, SPFM permanent / transient | 98.39 % / 98.67 % | 98.44 % / 98.69 % | 98.12 % / 98.44 % |
| CFG-2A, LFM and PMHF | 94.40 %, 0.079 FIT | 92.70 %, 0.072 FIT | 91.84 %, 0.072 FIT |
| CFG-2A, strict count, permanent | 96.12 % | 93.37 % | 91.91 % |
| CFG-3, SPFM permanent / transient | 99.55 % / 99.76 % | 99.65 % / 99.82 % | 99.63 % / 99.79 % |
| CFG-3, LFM and PMHF | 94.21 %, 0.016 FIT | 92.58 %, 0.010 FIT | 91.77 %, 0.010 FIT |
| CFG-3, strict count, permanent | 98.86 % | 99.04 % | 99.14 % |

The SPFM falls a little because safe registers and safety hardware left the total. The rate of dangerous faults (PMHF) did not rise.

Changes from version 0.4 to 0.5:

- The RTL compares the write event that the register block gives to the timing cores with a second event (REC-13, SM-02). The failure mode counted without a mechanism before; it now has the coverage of SM-02.
- The row of the old group is split. The write event keeps the number FM-228. The read event is a safe fault with a 32-bit counter (FM-358). The pop command of the capture queue still has no mechanism (FM-359, FM-360). FM-229 is retired. All other numbers stay.
- The sizes and shares are measured again.
- Result: CFG-2A 98.25 % to 98.39 %, CFG-3 99.42 % to 99.55 % (SPFM, permanent faults).

Changes from version 0.3 to 0.4:

- The model is written again from the RTL of commit 1d3c828. Every instance is covered, and each mechanism has its place in the code. SM-01 to SM-08 were plans before.
- The sizes are measured in a netlist with generic gates. The shares of the failure modes come from the same netlist: each gate counts for the output or register that it feeds. The failure rates and coverages did not change.
- SM-04 no longer gets credit for the register block. The control lockstep does not contain it.
- A lost register write is now credited to SM-02, because the code store has a write decode of its own (REC-12).
- New rows without a mechanism: the write event from the register block to the core (REC-13, closed in version 0.5), the software view of the queue head (REC-14) and, for ASIL B, records that are lost before their code is stored.
- Result: CFG-2A 95.06 % to 98.25 %, CFG-3 99.54 % to 99.42 % (SPFM, permanent faults). The largest part of the rise of CFG-2A comes from the measured shares, the lost writes and the larger safety hardware in the total. The strict count in section 8 leaves this hardware out.
- The rows have new numbers, FM-201 and higher.

This analysis describes the RTL below `m_vlsit_timer` (109 files, inventory `m_vlsit_timer_rtl_inventory.json`). Blocks, sizes and mechanisms come from the RTL; CFG-3 is the design as built.

| Top parameter | Value |
|---|---|
| PARA_CAPTURE_COUNT | 4 |
| PARA_OUTPUT_COUNT | 4 |
| PARA_COUNTER_WIDTH | 32 |
| PARA_ASYNC | 0 |
| PARA_ASIL_TARGET | 2 |

| Block | Name | Parent | Function | Gates | Flops | Memory bits | Safety related |
|---|---|---|---|---|---|---|---|
| HOST | APB manager and DMA controller | - | driver software, APB accesses and DMA bursts on the stream window | - | - | - | external |
| SENS | External signal sources | - | drive the capture pins; their own faults are outside the IP | - | - | - | external |
| LOAD | Loads on the timer pins | - | receive o_timer_ch; board and pads are outside the IP | - | - | - | external |
| SOCMON | SoC clock, reset, LBIST | - | external clock and reset monitors and LBIST; built by the SoC integrator, NOT in this IP | - | - | - | external |
| SYS | SoC fault manager | - | receives the alarms and brings the SoC to the safe state | - | - | - | external |
| IP | m_vlsit_timer | - | timer with capture, compare, PWM, one-pulse, timeout, PWM input and DMA; the top holds connections only | - | - | - | yes |
| CSR | u_csr_map | IP | register bank, register write decode, read mux, raw interrupt flags, alarm bits | 10955 | 879 | 0 | yes |
| RSTSYNC | u_clk_rst reset synchronisers | IP | reset synchronisers of the CSR and of the core | 24 | 4 | 0 | yes |
| HALT | u_dbg_halt_sync | IP | synchroniser of the debug halt input | 12 | 2 | 0 | yes |
| CAPSYNC | u_capture_sync 0-3 | IP | two-flop synchronisers of the capture pins | 48 | 8 | 0 | yes |
| CORE | u_core | IP | all logic of i_clk_timer that makes waveforms, timestamps and events | - | - | - | yes |
| CORL | own logic of u_core | CORE | channel events, prescaler update, DMA batch decode, count read, interrupt OR | 4405 | 37 | 0 | yes |
| CNT | u_timer_counter | CORE | prescaler, counter, active period, update event | 1813 | 100 | 0 | yes |
| PSTG | u_period_stage | CORE | pending period value | 317 | 34 | 0 | yes |
| STG | u_cmp / timeout / width stages 0-3 | CORE | pending and active timing values of channels 0 to 3 | 7256 | 788 | 0 | yes |
| CHAN | u_channel 0-3 | CORE | compare, one-pulse state machine, timeout | 11456 | 676 | 0 | yes |
| FILT | u_input_filter 0-3 | CORE | sampling filter and edge detection | 792 | 60 | 0 | yes |
| PWMIN | u_pwm_input 0-1 | CORE | period and width measurement | 2528 | 270 | 0 | yes |
| CTRL | u_ctrl | IP | APB dispatch, FIFO control, arbiter, DMA control and stream port | - | - | - | yes |
| CTL | own logic of u_ctrl | CTRL | APB dispatch, PRDATA select, arbiter state, capture select | 256 | 8 | 0 | yes |
| ARB | u_arb_search_hold / move | CTRL | round-robin choice of the next capture record | 142 | 0 | 0 | yes |
| CF_CTL | u_ch_fifo_ctrl 0-3 | CTRL | pointers, flags, flush control | 1056 | 84 | 0 | yes |
| CQ_CTL | u_queue_ctrl | CTRL | pointers, flags, flush control of the shared queue | 261 | 21 | 0 | yes |
| DMA | u_timer_dma | CTRL | DMA requests, burst counters, tag check of compare records | 1097 | 82 | 0 | yes |
| STRM | u_apb_stream_bridge | CTRL | APB access to the DMA stream window | 487 | 56 | 0 | yes |
| REC | record storage and path | IP | capture and compare records on the way between the core and the bus | - | - | - | yes |
| CF_MEM | u_ch_mem 0-3 | REC | flop storage of the timestamps | 6080 | 660 | 0 | yes |
| CQ_MEM | u_queue_mem | REC | flop storage of the shared capture queue | 2938 | 320 | 0 | yes |
| RMEM | own logic of u_rec_mem | REC | burst, staging and batch records, head select | 7732 | 768 | 0 | yes |
| RECP | u_rec_path | REC | word select of the stream read, software view of the queue head | 148 | 0 | 0 | yes |
| SAFE | u_safe_out | IP | output flops of the timer pins, safe level select in the safety builds | 33 | 4 | 0 | yes |
| CHX | channels 4-7 | IP | hardware of the channels that this configuration does not have | - | - | - | yes |
| X_CORE | core parts of channels 4-7 | CHX | same functions as channels 0 to 3 | 792 | 60 | 0 | no: channels 4 to 7 do not exist in the analysed configuration (4 capture, 4 output): constants switch them off (m_vlsit_timer_core.sv:357); what the mapped netlist still holds has constant inputs (OI-04) |
| X_FIFO | FIFO parts of channels 4-7 | CHX | same functions as channels 0 to 3 | 7136 | 744 | 0 | no: channels 4 to 7 do not exist in the analysed configuration (4 capture, 4 output): constants switch them off (m_vlsit_timer_core.sv:357); what the mapped netlist still holds has constant inputs (OI-04) |
| CKTREE | clock and reset distribution | IP | buffers that the layout tool adds; not visible in the RTL | 1823 | 0 | 0 | yes |
| LS1_CP | u_core_copy, flag copies | IP | second copy of the timing core, of the raw flags and of the pin flops | 29644 | 2074 | 0 | yes |
| LS1_DLY | u_dcls_core input delay | IP | delays the inputs of the copy by 2 cycles | 5544 | 924 | 0 | yes |
| LS1_CMP | u_dcls_core comparators | IP | delay the main outputs by 2 cycles and compare | 5032 | 549 | 0 | yes |
| CFG_EDC | u_csr_edc | IP | CRC-8 over each register word and its address; one register is checked in each cycle | 5899 | 321 | 0 | yes |
| REC_BIT | u_code_mem | REC | 8 code bits beside each stored record | 4436 | 456 | 0 | yes |
| REC_GEN | u_rec_crc_gen | REC | makes the code at the capture and at the write beats of the stream port | 2072 | 53 | 0 | yes |
| REC_CHK | u_rec_crc_chk | REC | checks the burst record, the queue head, the staged records and the batch | 6347 | 89 | 0 | yes |
| LS2_CP | u_ctrl_copy | IP | second copy of APB dispatch, FIFO control, arbiter, DMA control and stream port | 4269 | 339 | 0 | yes |
| LS2_DLY | u_dcls_ctrl input delay | IP | delays every input of the copy by 2 cycles | 1020 | 170 | 0 | yes |
| LS2_CMP | u_dcls_ctrl comparators | IP | delay the main outputs by 2 cycles and compare | 3555 | 436 | 0 | yes |
| WDT | u_wdt | IP | limits the time of an APB access and of a DMA handshake | 1917 | 127 | 0 | yes |
| BUSEDC | u_bus_edc | IP | holds each request, checks its codes and starts the access inside | 1198 | 79 | 0 | yes |
| RDCODE | u_read_code | IP | makes the read code at the source, with an address decode of its own | 2663 | 8 | 0 | yes |
| SYNC2 | u_capture_sync_dup | IP | second synchronisers and compare with a 2-cycle tolerance | 145 | 17 | 0 | yes |
| FAULT | u_fault | IP | dual-rail alarm and the request for the safe pin levels | 24 | 2 | 0 | yes |
| ERRINJ | u_err_inj | IP | key, one-shot error injection for each checker, armed status | 390 | 23 | 0 | yes |
| CKMON | u_clk_rst monitor outputs | IP | divided clock for the external clock monitor | 54 | 6 | 0 | yes |

## 2. Assumptions and Assumptions of Use

### Work of the SoC integrator

**The clock monitor, the reset monitor and the start-up LBIST are NOT part of this IP, but the score of CFG-1, CFG-2, CFG-2A and CFG-3 counts them. If one is missing, use the column `Element alone`.** That column still assumes the codes in the bus manager (AOU-13).

The result without them is only a little lower. That does not make them optional: the FMEDA counts the clock and reset buffers inside the IP, not a failed source in the SoC. The 99 % coverage of the lockstep also assumes that one clock or reset fault cannot hit both copies unseen (DFI-01, DFI-02).

| What the SoC builds | Signals | Requirement | Reference |
|---|---|---|---|
| Clock monitor (SM-09) | `i_clk_timer` and the clock observation output | stop and wrong frequency, independent reference clock, alarm within 1 ms | AOU-04, HSR-12 |
| Reset monitor (SM-10) | both reset inputs and both synchronised resets | unexpected or missing reset, alarm within 1 ms | AOU-05, HSR-13 |
| Start-up LBIST (SM-11) | scan ports of the IP | each power-up, before the first access | AOU-06, HSR-14 |
| Codes in the APB manager and the DMA controller (SM-06) | address, write data and read data | make the codes, check each read word, report within 1 ms; **without the read check ASIL D fails, and ASIL B has no margin** (section 8) | AOU-13, HSR-07 |
| Supply and temperature monitor | supply domain of the IP | not in the score, needed by the lockstep | AOU-07 |
| Fault manager | both alarm rails, clock alarm, reset alarm | safe state within the FTTI | AOU-11 |

### All assumptions

| ID | Topic | Status | Assumption |
|---|---|---|---|
| AOU-01 | Goals | open | The integrator confirms SG-01 to SG-04, their ASIL and the FTTI of 10 ms against the hazard analysis of the item. |
| AOU-02 | Configuration | open | 4 capture inputs, 4 outputs, 32-bit counter, PARA_ASYNC 0: i_clk_apb and i_clk_timer are the same net. A 64-bit counter, more channels or two clocks need their own analysis. |
| AOU-03 | Pads and sources | open | Faults of the pads, the board, the signal sources and the loads are outside the IP. The SoC checks the driven signal at the load when it needs this protection. |
| AOU-04 | SoC MUST BUILD: clock monitor (SM-09) | open | The IP has no clock monitor. The SoC monitors i_clk_timer and the clock observation output of the IP for stop and for a frequency outside the allowed range. The reference clock is independent. The alarm is raised within 1 ms and goes straight to the SoC fault manager, never through the IP. It covers at least 90 % of the clock faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| AOU-05 | SoC MUST BUILD: reset monitor (SM-10) | open | The IP has no reset monitor. The SoC monitors i_rst_n_apb, i_rst_n_timer and the two synchronised resets that the IP brings out when PARA_ASIL_TARGET is 1 or 2. A reset that is active without a request, or stays inactive after a request, raises an alarm within 1 ms that does not pass through the IP. It covers at least 90 % of the reset faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| AOU-06 | SoC MUST BUILD: start-up test (SM-11) | open | The SoC runs LBIST on the IP at each power-up before the first access, with a stuck-at coverage of at least 90 % and within 100 ms. The software then injects one error into each checker and reads the alarm back (HSR-11). |
| AOU-07 | SoC MUST BUILD: supply and temperature | open | The SoC monitors the supply and the temperature of the IP. This is not counted in the score, but the lockstep depends on it (DFI-03). |
| AOU-08 | Debug and scan | open | tmr_ctrl.dbg_en stays 0 in the mission mode, so that i_dbg_halt has no effect. The scan mode is off. |
| AOU-09 | Software | open | The software reads back each configuration register before it starts the timer and after each change. It reads every capture queue in use at least every 5 ms and compares the number of records with the expected number. In the ASIL B set this count is the only way to find a record that was never stored. It is not credited in the score. |
| AOU-10 | Interrupt wire | open | The interrupt wire and the interrupt controller are outside the IP. The software supervises the period of each safety-relevant interrupt against another time base. |
| AOU-11 | Alarm | open | The SoC connects both rails of the alarm, treats equal rails as an alarm, and reaches the safe state within the FTTI. The programmed safe pin levels are safe for the load. |
| AOU-12 | Budget | open | The IP may use 10 % of the item target, and the lifetime is 10 000 operating hours. |
| AOU-13 | SoC MUST BUILD: codes in the bus manager (SM-06) | open | For PARA_ASIL_TARGET 1 and 2 the APB manager and the DMA controller send a code with each address and write data word, check the code of each read data word, and report an error to the SoC fault manager within 1 ms. The bridges on the way pass the codes on or check and make them again. The score counts this check. The IP alone cannot find wrong read data that leaves on PRDATA. |

## 3. Malfunctions

| ID | Function | Guide word | Malfunction | Effect at the element boundary |
|---|---|---|---|---|
| MF-01 | PWM and compare output | incorrect | The output has a wrong period, duty cycle or polarity. | the load is driven too strongly or too weakly |
| MF-02 | Output and one-pulse | stuck, unintended, missing | The output is stuck, or a pulse is missing or comes without a trigger. | the load stays on or off |
| MF-03 | Update of period, compare and prescaler | wrong place or time | An update reaches the wrong channel, comes at the wrong time or only in part. | wrong output waveform |
| MF-04 | Capture and PWM input | incorrect | A timestamp or a PWM input result is wrong. | the software controls with a wrong measurement |
| MF-05 | Capture record | lost, repeated, wrong tag | A record is lost, repeated or belongs to another channel. | the software computes a wrong interval |
| MF-06 | Counter | stopped, jumped, wrong rate | The counter stops, jumps or runs at a wrong rate. | waveform, measurement and events are wrong together |
| MF-07 | Interrupt and timeout | lost, late, spurious | An interrupt or timeout is lost, late or comes without a cause. | a periodic task or a supervision fails |
| MF-08 | Configuration | changes by itself | A register bit changes without a write. | mode, polarity, period or mask is wrong |
| MF-09 | APB and DMA | does not end | An APB access or a DMA handshake never ends. | the bus or the DMA channel is blocked |

## 4. Safety goals

| ID | Safety goal | ASIL | Status | Safe state | FTTI (ms) | Malfunctions |
|---|---|---|---|---|---|---|
| SG-01 | The IP shall not drive a wrong output waveform without an indication. | D | assumed | each timer pin at its programmed safe level, driven by the IP itself, and the alarm active | 10 | MF-01, MF-02, MF-03, MF-06, MF-08 |
| SG-02 | The IP shall not deliver a wrong or lost measurement result without an indication. | D | assumed | the result is marked as an error, and the alarm active | 10 | MF-04, MF-05, MF-06, MF-08 |
| SG-03 | The IP shall not lose, delay or invent an interrupt, timeout or tick without an indication. | D | assumed | the alarm active on its own path, not through o_irq_timer | 10 | MF-06, MF-07, MF-08 |
| SG-04 | The IP shall not block an APB access or a DMA transfer without an indication. | D | assumed | the access ends with PSLVERR, and the alarm active | 10 | MF-09 |

## 5. Safety requirements

### Functional safety requirements (FSR)

| ID | Requirement | ASIL | Parents | Allocated to | Verification |
|---|---|---|---|---|---|
| FSR-01 | A wrong output waveform shall be detected, and the pins shall go to their safe level within the FTTI. | D | SG-01 | - | - |
| FSR-02 | A wrong or lost measurement result shall be detected and marked as an error within the FTTI. | D | SG-02 | - | - |
| FSR-03 | A lost, late or spurious event shall be indicated within the FTTI by an alarm that does not use o_irq_timer. | D | SG-03 | - | - |
| FSR-04 | An APB access or DMA handshake without end shall be ended or reported within the FTTI. | D | SG-04 | - | - |
| FSR-05 | Loss of a safety mechanism shall be found before the next drive cycle. | D | SG-01, SG-02, SG-03, SG-04 | - | - |
| FSR-06 | The SoC shall detect a failed clock or reset of the IP and react without the help of the IP. | D | SG-01, SG-02, SG-03, SG-04 | - | - |

### Technical safety requirements (TSR)

| ID | Requirement | ASIL | Parents | Allocated to | Verification |
|---|---|---|---|---|---|
| TSR-01 | The timing core and the raw interrupt flags shall run in lockstep. A lockstep shall hold one clock domain, no synchroniser, and only inputs and outputs of that domain. | D | FSR-01, FSR-02, FSR-03 | - | - |
| TSR-02 | Each configuration word shall carry a code that is checked all the time. | D | FSR-01, FSR-02, FSR-03 | - | - |
| TSR-03 | Each capture and compare record shall carry a code and a sequence from its source to its use. | D | FSR-01, FSR-02 | - | - |
| TSR-04 | Target 2: the APB dispatch and the buffer control shall run in lockstep. | D | FSR-01, FSR-02, FSR-04 | - | - |
| TSR-05 | Each APB access and each DMA handshake shall have a time limit below the FTTI. | D | FSR-04 | - | - |
| TSR-06 | An alarm shall drive each timer pin to a programmed safe level and leave the IP on two rails. | D | FSR-01, FSR-03 | - | - |
| TSR-07 | Each checker and alarm shall be testable at start-up. | D | FSR-05 | - | - |
| TSR-08 | SoC integration: the clock and resets of the IP shall be monitored outside the IP, with alarms that do not use the IP. | D | FSR-06 | - | - |
| TSR-09 | PARA_ASIL_TARGET shall select no mechanisms (0), the ASIL B set (1) or the ASIL D set (2) at elaboration. | D | FSR-01, FSR-02, FSR-03, FSR-04 | - | - |
| TSR-10 | Targets 1 and 2: the APB address, write data and read data shall carry codes. | D | FSR-01, FSR-02, FSR-03 | - | - |

### Hardware safety requirements (HSR)

| ID | Requirement | ASIL | Parents | Allocated to | Verification |
|---|---|---|---|---|---|
| HSR-01 | SM-01 and SM-04 shall feed the copy with inputs delayed by 2 cycles and compare it with main outputs delayed by 2 cycles. The functional outputs shall not be delayed. | D | TSR-01, TSR-04 | SM-01, SM-04 | fault injection and directed test |
| HSR-02 | Synchronisers shall stay outside each lockstep. Both copies shall use the one synchronised value. The copy shall have its own reset release flops, 2 cycles behind the main logic. | D | TSR-01, TSR-04 | SM-01, SM-04 | CDC and RDC check, review |
| HSR-03 | SM-01 shall compare the timer pins behind u_safe_out, the capture timestamps, the PWM input results, the count read value, the raw interrupt flags and o_irq_timer. | D | TSR-01 | SM-01 | fault injection and directed test |
| HSR-04 | SM-02 shall make the code from the checked write data and the register address with a write decode of its own, and check it behind the register outputs. Each register shall be checked at least once in 76 cycles. The check of each register shall use the fixed address of that register. | D | TSR-02 | SM-02 | fault injection and directed test |
| HSR-05 | SM-03 shall make the code at the capture or at the APB stream port. It shall check capture records at the output of the queue and of the burst, where the read code of SM-06 takes over, and compare records at the commit and while they wait. The sequence count shall be kept on both sides and not be sent. | D | TSR-03 | SM-03 | fault injection and directed test |
| HSR-06 | SM-05 shall end an APB access or report a DMA handshake after a programmed limit of 5 ms at most. Each DMA group shall have its own counter. | D | TSR-05 | SM-05 | fault injection and directed test |
| HSR-07 | SM-06 shall hold address and write data in flops and check them there before the access reaches a register or a record. The read code shall come from the code stored with the register or record, not from PRDATA, and its selection shall be separate from the read mux (targets 1 and 2). | D | TSR-10 | SM-06 | fault injection and directed test |
| HSR-08 | Each capture pin shall have two synchronisers. A difference longer than 2 cycles shall raise an alarm (target 2). | D | TSR-03, TSR-04 | SM-07 | fault injection and directed test |
| HSR-09 | SM-08 shall latch each alarm, drive o_safety_alarm_p/n with opposite levels, and set each pin to its safe level within 10 cycles. | D | TSR-06 | SM-08 | fault injection and directed test |
| HSR-10 | The safe level of each pin shall be a register with a code, separate from the idle level of the channel. | D | TSR-06 | SM-08, SM-02 | fault injection and directed test |
| HSR-11 | Software shall be able to inject one error before the detector of each mechanism and to read its alarm back. The injection shall be one shot, need a key, be refused while the timer or DMA runs, and never change a functional value. | D | TSR-07 | SM-08 | fault injection and directed test |
| HSR-12 | EXTERNAL, SoC: monitor i_clk_timer and the clock observation output for stop and wrong frequency with an independent reference. Alarm within 1 ms. | D | TSR-08 | SM-09 | SoC integration review and SoC level test |
| HSR-13 | EXTERNAL, SoC: monitor both reset inputs and the two synchronised resets that the IP shall bring out. Alarm within 1 ms. | D | TSR-08 | SM-10 | SoC integration review and SoC level test |
| HSR-14 | EXTERNAL, SoC: run LBIST on the IP at each power-up before the first access. | D | TSR-07 | SM-11 | SoC integration review and SoC level test |
| HSR-15 | With PARA_ASIL_TARGET 0 the IP shall behave cycle for cycle like the RTL of version 0.22. | D | TSR-09 | IP | regression and equivalence check |
| HSR-16 | For PARA_ASIL_TARGET 1 or 2 the IP shall bring out a divided clock taken at the end of the clock trunk and both synchronised resets. | D | TSR-08 | CKMON | directed test and layout review |

## 6. Safety mechanisms

### Lockstep rules

| Lockstep | Clock | Logic inside | Outside, protected by |
|---|---|---|---|
| SM-01 | `i_clk_timer` | counter, prescaler, timing stages, channels, filter logic, PWM input, raw interrupt flags, own logic of `u_core` | capture and halt synchronisers, reset synchronisers |
| SM-04 (only with `PARA_ASIL_TARGET` 2) | `i_clk_timer` | APB dispatch, FIFO control, arbiter, DMA control, stream bridge | storage (SM-03), registers (SM-02), read mux (SM-06), reset synchronisers |

1. One clock domain, no synchroniser inside, and only inputs and outputs of that domain.
2. The main copy gets its inputs directly and drives the function without delay.
3. The second copy gets every input 2 cycles later.
4. The comparator delays the main outputs by 2 cycles, so both sides show the same cycle.
5. The reset of the second copy is released 2 cycles later, and the compare starts after that.
6. The timer pins are compared behind `u_safe_out`. That compare is masked while an alarm holds the pins at their safe level.
7. The register block is in neither lockstep. SM-02 and SM-06 protect it.

With `PARA_ASYNC` 1 the two clocks are different, and these lockstep regions are not valid (AOU-02).

### Start-up test by software

1. Tell the SoC fault manager that a test starts, stop the timer and check that no alarm is active.
2. Write the key, set one bit of `tmr_err_inj.sel` with its `idx`, and make the access that uses the checker.
3. Read the alarm status, both alarm rails and the pin levels within the sum of FDTI and FRTI.
4. Clear the status, run a good access, and repeat for the next checker and each group of compared signals.
5. Lock the injection again. A missing alarm means that the checker is lost.

Section 18.4 of the specification gives the details for each checker. SM-09, SM-10 and SM-11 are external; see section 2.

| ID | Name | Type | Principle | Alarm | DC RF | DC latent | FDTI + FRTI (ms) | FTTI (ms) | Coverage basis | Confidence |
|---|---|---|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | hardware redundancy | Second copy of the timing core, all in i_clk_timer. Its inputs are 2 cycles late; the main outputs are delayed by 2 cycles only for the compare. The timer pins are compared behind u_safe_out. | alm_dcls_core, pins at safe level | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, hardware redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-02 | Register EDC | information redundancy | CRC-8 over each register word and its address, made from the checked request with a write decode of its own, and checked against the fixed address of the register. One register is checked in each cycle, so every register is checked once in 69 cycles and an error raises the alarm within 72 cycles (0.12 us at 600 MHz). Registers that this configuration does not use have no flops and read 0. The write event and address for the timing cores are compared every cycle with an event made again from the checked request. | alm_cfg_edc, pins at safe level | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, information redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-03 | Record CRC with sequence | information redundancy | CRC-8 over each capture or compare record, its tag and a sequence count that both sides keep. Capture records are checked at the output of their storage (queue head and burst), compare records at the commit and in every cycle while they wait. A record that is lost before the first storage is not seen, because the count uses the same write enable. | alm_rec_crc, PSLVERR or batch refused | 99.00 % | 99.00 % | 5.01 | 10 | ISO 26262-5 Annex D, information redundancy: high; the count finds lost, repeated and swapped records; a detected fault latches an alarm, so it is not latent | literature |
| SM-04 | Control lockstep (DCLS) | hardware redundancy | Second copy of the APB dispatch, FIFO control, arbiter, DMA control and stream bridge, all in i_clk_timer, with the same 2 cycle offset. The register block, the storage and the synchronisers stay outside. | alm_dcls_ctrl, PSLVERR | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, hardware redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-05 | APB and DMA watchdog | temporal monitoring | Ends an APB access and reports a DMA handshake that exceed a programmed time, 5 ms at most. The DMA counter starts with the request, so a request that never comes is not seen. | alm_wdt, PSLVERR | 90.00 % | 90.00 % | 5.1 | 10 | ISO 26262-5 Annex D, time monitoring: medium; a detected fault latches an alarm, so it is not latent | literature |
| SM-06 | APB bus EDC | information redundancy | Codes on address, write data and read data. Each request is held in flops and checked there, before the access inside starts; the write decode after them is covered by SM-02. The read code is made at the source with its own address decode, for the queue head in front of the gates that show 0 without a record (REC-14), and checked by the bus manager (AOU-13). | alm_bus_edc, PSLVERR | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, information redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-07 | Duplicate capture synchroniser | hardware redundancy | Second synchroniser on each capture pin. Levels that differ for more than 2 cycles raise an alarm. | alm_capture | 90.00 % | 90.00 % | 0.011 | 10 | ISO 26262-5 Annex D, hardware redundancy: high, taken as medium because a difference of up to 2 cycles is tolerated; a detected fault latches an alarm, so it is not latent | literature |
| SM-08 | Alarm collector, safe outputs | self-test | Latches every alarm in tmr_alm, drives a dual-rail output and the safe pin levels, and lets software inject one error into each checker at start-up. | o_safety_alarm_p/n, pins at safe level | 0.00 % | 90.00 % | 51 | n/a | one injection for each checker, alarm and pin | assumed |
| SM-09 | External clock monitor (at integration, AOU-04) | monitoring (external) | EXTERNAL: built by the SoC integrator, not part of this IP. Checks i_clk_timer and the clock observation output of the IP for stop and frequency against an independent clock (AOU-04). | SoC clock alarm, not through the IP | 90.00 % | 90.00 % | 2 | 10 | ISO 26262-5 Annex D, clock monitoring: medium; a detected fault latches an alarm, so it is not latent | literature |
| SM-10 | External reset monitor (at integration, AOU-05) | monitoring (external) | EXTERNAL: built by the SoC integrator, not part of this IP. Checks the reset inputs and the two synchronised resets that the IP brings out (AOU-05). | SoC reset alarm, not through the IP | 90.00 % | 90.00 % | 2 | 10 | ISO 26262-5 Annex D, reset monitoring: medium; a detected fault latches an alarm, so it is not latent | literature |
| SM-11 | External start-up LBIST (at integration, AOU-06) | self-test (external) | EXTERNAL: built by the SoC integrator, not part of this IP. Logic self-test of the IP at each power-up before the first access (AOU-06). | SoC self-test result | 0.00 % | 90.00 % | 101 | n/a | stuck-at coverage target of the test insertion | assumed |

> **Note:** Mechanisms under `At integration` are implemented outside this element, by the integrator, and are credited in the metrics, score and verdict. The credit is valid only when the integrator fulfils the named Assumption of Use; `Element alone` shows the result without it. Their hardware, failure rate and area are not in this FMEDA.

| ID | Mechanism at integration | Assumption of Use | Text |
|---|---|---|---|
| SM-09 | External clock monitor | AOU-04 | The IP has no clock monitor. The SoC monitors i_clk_timer and the clock observation output of the IP for stop and for a frequency outside the allowed range. The reference clock is independent. The alarm is raised within 1 ms and goes straight to the SoC fault manager, never through the IP. It covers at least 90 % of the clock faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| SM-10 | External reset monitor | AOU-05 | The IP has no reset monitor. The SoC monitors i_rst_n_apb, i_rst_n_timer and the two synchronised resets that the IP brings out when PARA_ASIL_TARGET is 1 or 2. A reset that is active without a request, or stays inactive after a request, raises an alarm within 1 ms that does not pass through the IP. It covers at least 90 % of the reset faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| SM-11 | External start-up LBIST | AOU-06 | The SoC runs LBIST on the IP at each power-up before the first access, with a stuck-at coverage of at least 90 % and within 100 ms. The software then injects one error into each checker and reads the alarm back (HSR-11). |

### Evidence of the coverage

A mechanism that runs only at start-up or on demand gets no credit for transient faults.

| ID | Name | Runs | DC permanent | DC transient | DC latent | Method | Formula or basis | Campaigns | Confidence |
|---|---|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | not stated | 99.00 % | 99.00 % | 99.00 % | not stated | ISO 26262-5 Annex D, hardware redundancy: high; a detected fault latches an alarm, so it is not latent | FI-01 | literature |
| SM-02 | Register EDC | not stated | 99.00 % | 99.00 % | 99.00 % | not stated | ISO 26262-5 Annex D, information redundancy: high; a detected fault latches an alarm, so it is not latent | FI-02 | literature |
| SM-03 | Record CRC with sequence | not stated | 99.00 % | 99.00 % | 99.00 % | not stated | ISO 26262-5 Annex D, information redundancy: high; the count finds lost, repeated and swapped records; a detected fault latches an alarm, so it is not latent | FI-03 | literature |
| SM-04 | Control lockstep (DCLS) | not stated | 99.00 % | 99.00 % | 99.00 % | not stated | ISO 26262-5 Annex D, hardware redundancy: high; a detected fault latches an alarm, so it is not latent | FI-04 | literature |
| SM-05 | APB and DMA watchdog | not stated | 90.00 % | 90.00 % | 90.00 % | not stated | ISO 26262-5 Annex D, time monitoring: medium; a detected fault latches an alarm, so it is not latent | FI-05 | literature |
| SM-06 | APB bus EDC | not stated | 99.00 % | 99.00 % | 99.00 % | not stated | ISO 26262-5 Annex D, information redundancy: high; a detected fault latches an alarm, so it is not latent | FI-06 | literature |
| SM-07 | Duplicate capture synchroniser | not stated | 90.00 % | 90.00 % | 90.00 % | not stated | ISO 26262-5 Annex D, hardware redundancy: high, taken as medium because a difference of up to 2 cycles is tolerated; a detected fault latches an alarm, so it is not latent | FI-07 | literature |
| SM-08 | Alarm collector, safe outputs | not stated | 0.00 % | 0.00 % | 90.00 % | not stated | one injection for each checker, alarm and pin | FI-08 | assumed |
| SM-09 | External clock monitor | not stated | 90.00 % | 90.00 % | 90.00 % | not stated | ISO 26262-5 Annex D, clock monitoring: medium; a detected fault latches an alarm, so it is not latent | - | literature |
| SM-10 | External reset monitor | not stated | 90.00 % | 90.00 % | 90.00 % | not stated | ISO 26262-5 Annex D, reset monitoring: medium; a detected fault latches an alarm, so it is not latent | - | literature |
| SM-11 | External start-up LBIST | not stated | 0.00 % | 0.00 % | 90.00 % | not stated | stuck-at coverage target of the test insertion | - | assumed |

### Error injection for software tests in silicon

Software uses these controls on the real chip to prove that each mechanism still detects an error and that its alarm arrives. Scope `detector`: the error enters before the check. Scope `alarm`: only the alarm is forced, so the detector stays untested.

| ID | Mechanism | State | Scope | Software control | Injected error | Expected reaction | Return to normal | Guard against unintended use | Hardware, evidence or reason |
|---|---|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | implemented | detector | tmr_err_inj.sel: dcls_core with idx = group | inverts one comparator input of the chosen signal group | alm_dcls_core, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_dcls_cmp.sv:40 |
| SM-02 | Register EDC | implemented | detector | tmr_err_inj.sel: cfg_edc with idx = register, or 0x6A for the write event | inverts one code bit at the next check of the chosen register, or the second write event at its compare; the request stays armed until the check has run | alm_cfg_edc, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_csr_edc.sv:350, m_vlsit_timer_csr_edc.sv:271 |
| SM-03 | Record CRC with sequence | implemented | detector | tmr_err_inj.sel: rec_cap, rec_cmp | gives the free checker one test record of zeros with a wrong code bit; no edge and no DMA transfer is needed | alm_rec_crc, PSLVERR or batch refused and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_rec_chk.sv:122, m_vlsit_timer_rec_chk.sv:201 |
| SM-04 | Control lockstep (DCLS) | implemented | detector | tmr_err_inj.sel: dcls_ctrl with idx = group | inverts one comparator input of the chosen signal group | alm_dcls_ctrl, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_dcls_cmp.sv:40, m_vlsit_timer.sv:962 |
| SM-05 | APB and DMA watchdog | implemented | detector | tmr_err_inj.sel: wdt_apb, wdt_dma | lets the next APB access start with an expired limit, or shows the counter of one DMA group an open handshake close to its limit | alm_wdt, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_wdt.sv:71, m_vlsit_timer_wdt.sv:101 |
| SM-06 | APB bus EDC | implemented | detector | tmr_err_inj.sel: bus_edc with idx = address, write data or read data | inverts one bit of the received code, or one bit of the read code; the error of the read code is reported by the bus manager only | alm_bus_edc, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_bus_edc.sv:152, m_vlsit_timer_bus_edc.sv:242 |
| SM-07 | Duplicate capture synchroniser | implemented | detector | tmr_err_inj.sel: capture with idx = pin | inverts one of the two synchronised levels at the compare | alm_capture and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_cap_dup.sv:57 |
| SM-08 | Alarm collector, safe outputs | implemented | detector | tmr_err_inj.sel: all fields, one after the other | an error at each checker, so that each alarm input, both rails and the safe pin levels are seen | o_safety_alarm_p/n, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | m_vlsit_timer_err_inj.sv:102, m_vlsit_timer_err_inj.sv:116 |
| SM-09 | External clock monitor | by the integrator | - | - | - | SoC clock alarm, not through the IP | - | - | AOU-04 |
| SM-10 | External reset monitor | by the integrator | - | - | - | SoC reset alarm, not through the IP | - | - | AOU-05 |
| SM-11 | External start-up LBIST | by the integrator | - | - | - | SoC self-test result | - | - | AOU-06 |

Software test sequence, for each row: bring the element into the state that the guard requires, clear the status, activate the control, wait for the expected reaction within FDTI + FRTI, then return to normal and check that no alarm is left. A missing reaction is a failure of the mechanism.

| ID | Activate | Check | Return to normal |
|---|---|---|---|
| SM-01 | tmr_err_inj.sel: dcls_core with idx = group | alm_dcls_core, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-02 | tmr_err_inj.sel: cfg_edc with idx = register, or 0x6A for the write event | alm_cfg_edc, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-03 | tmr_err_inj.sel: rec_cap, rec_cmp | alm_rec_crc, PSLVERR or batch refused and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-04 | tmr_err_inj.sel: dcls_ctrl with idx = group | alm_dcls_ctrl, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-05 | tmr_err_inj.sel: wdt_apb, wdt_dma | alm_wdt, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-06 | tmr_err_inj.sel: bus_edc with idx = address, write data or read data | alm_bus_edc, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-07 | tmr_err_inj.sel: capture with idx = pin | alm_capture and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-08 | tmr_err_inj.sel: all fields, one after the other | o_safety_alarm_p/n, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |

### Mechanisms found in the RTL

| ID | Name | State in the RTL | Evidence | Note |
|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | implemented | m_vlsit_timer_dcls_core.sv:207, m_vlsit_timer_dcls_core.sv:224, m_vlsit_timer_dcls_core.sv:300, m_vlsit_timer_dcls_core.sv:326, m_vlsit_timer_dcls_cmp.sv:48, m_vlsit_timer_dcls_core.sv:425 | The write event and address that the register block gives to the core go to both copies, so this compare does not see an error there. SM-02 checks them (REC-13). |
| SM-02 | Register EDC | implemented | m_vlsit_timer_csr_edc.sv:250, m_vlsit_timer_csr_edc.sv:300, m_vlsit_timer_csr_edc.sv:343, m_vlsit_timer_csr_edc.sv:371, m_vlsit_timer_csr_edc.sv:368, m_vlsit_timer_csr_edc.sv:269, m_vlsit_timer_csr_edc.sv:284, m_vlsit_timer_csr_edc.sv:387 |  |
| SM-03 | Record CRC with sequence | implemented | m_vlsit_timer_rec_gen.sv:60, m_vlsit_timer_rec_gen.sv:104, m_vlsit_timer_rec_chk.sv:123, m_vlsit_timer_rec_chk.sv:134, m_vlsit_timer_rec_chk.sv:189, m_vlsit_timer_rec_chk.sv:207, m_vlsit_timer_rec_chk.sv:160, m_vlsit_timer_rec_chk.sv:243 | The check is before the 38 AND gates of the software view of the queue head. SM-06 covers these gates (REC-14). |
| SM-04 | Control lockstep (DCLS) | implemented | m_vlsit_timer_dcls_ctrl.sv:224, m_vlsit_timer_dcls_ctrl.sv:238, m_vlsit_timer_dcls_ctrl.sv:326, m_vlsit_timer_dcls_ctrl.sv:355, m_vlsit_timer_dcls_ctrl.sv:430 |  |
| SM-05 | APB and DMA watchdog | implemented | m_vlsit_timer_wdt.sv:74, m_vlsit_timer_wdt.sv:107, m_vlsit_timer_wdt.sv:118, m_vlsit_timer_bus_edc.sv:156 |  |
| SM-06 | APB bus EDC | implemented | m_vlsit_timer_bus_edc.sv:125, m_vlsit_timer_bus_edc.sv:152, m_vlsit_timer_bus_edc.sv:245, m_vlsit_timer_bus_edc.sv:242, m_vlsit_timer_read_code.sv:110, m_vlsit_timer_read_code.sv:137, m_vlsit_timer_read_code.sv:161, m_vlsit_timer_read_code.sv:150 | The read code is checked outside the IP, by the bus manager (AOU-13). |
| SM-07 | Duplicate capture synchroniser | implemented | m_vlsit_timer_cap_dup.sv:46, m_vlsit_timer_cap_dup.sv:57, m_vlsit_timer_cap_dup.sv:66, m_vlsit_timer_cap_dup.sv:78 |  |
| SM-08 | Alarm collector, safe outputs | implemented | m_vlsit_timer_fault.sv:46, m_vlsit_timer_fault.sv:47, m_vlsit_timer_fault.sv:48, m_vlsit_timer_safe_out.sv:41, m_vlsit_timer.sv:597 |  |
| SM-09 | External clock monitor | external | - |  |
| SM-10 | External reset monitor | external | - |  |
| SM-11 | External start-up LBIST | external | - |  |

### Answers to the findings of the RTL scan

| ID | Answer |
|---|---|
| RF-001 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-002 | DFI-01 |
| RF-003 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-004 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-005 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-006 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-007 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-008 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-009 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-010 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-011 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-012 | DFI-01 |
| RF-013 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-014 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-015 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-016 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-017 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-018 | Not a redundant pair: two uses of the same helper module (delay or comparator) for different signals. |
| RF-019 | The checks around this tree have the injection: u_bus_edc, u_csr_edc and u_rec_crc_chk. |
| RF-020 | A function, not a mechanism; its faults are covered by SM-01. |
| RF-021 | The code generator is tested through its checker u_rec_crc_chk and by every good record. |
| RF-022 | A function, not a mechanism; its faults are covered by SM-01. |

### Answers to the mechanism candidates of the RTL scan

| ID | Answer |
|---|---|
| SC-001 | SM-06 |
| SC-002 | SM-07 |
| SC-003 | Code tree used by SM-02, SM-03 and SM-06; no monitor of its own. |
| SC-004 | Code tree used by SM-02, SM-03 and SM-06; no monitor of its own. |
| SC-005 | SM-02 |
| SC-006 | Comparator of SM-01, and of SM-04 with PARA_ASIL_TARGET 2. |
| SC-007 | SM-01 |
| SC-008 | SM-04 |
| SC-009 | SM-08 |
| SC-010 | SM-08 |
| SC-011 | Normal function, no mechanism: equality match of the counter, the prescaler and the channels. |
| SC-012 | SM-03 |
| SC-013 | SM-03 |
| SC-014 | SM-03 |
| SC-015 | SM-08 |
| SC-016 | Normal function, no mechanism: pending and active timing values. |
| SC-017 | SM-05 |
| SC-018 | SM-08 |
| SC-019 | Wires and status bits of SM-02, SM-03 and SM-06. |
| SC-020 | tmr_err_key and tmr_err_inj are the injection of SM-08 for all detectors. tmr_irq_inj0/1 only sets interrupt flags and tests no detector. |
| SC-021 | Wires and status bits of SM-01 and SM-04. |
| SC-022 | The register prefix TMR means timer; there is no voter. |
| SC-023 | The watchdog names belong to SM-05; the timeout names are the capture timeout of the channels. |
| SC-024 | SM-08 |
| SC-025 | Outputs for the external monitors SM-09 and SM-10; the IP itself has no monitor. |
| SC-026 | Normal function, no mechanism: compare values of the channels. |
| SC-027 | Wires and status bits of SM-02, SM-03 and SM-06. |
| SC-028 | tmr_err_key and tmr_err_inj are the injection of SM-08 for all detectors. tmr_irq_inj0/1 only sets interrupt flags and tests no detector. |
| SC-029 | Wires and status bits of SM-01 and SM-04. |
| SC-030 | The watchdog names belong to SM-05; the timeout names are the capture timeout of the channels. |
| SC-031 | SM-06 |
| SC-032 | SM-07 |
| SC-033 | SM-07 |
| SC-034 | Normal function, no mechanism: output compare, one-pulse and capture timeout of the timed signal. |
| SC-035 | Normal function, no mechanism: output compare, one-pulse and capture timeout of the timed signal. |
| SC-036 | Divided clock and synchronised resets for the external monitors SM-09 and SM-10; the IP itself has no monitor. |
| SC-037 | Normal function, no mechanism: compare, shadow and timeout values of the channels. |
| SC-038 | Normal function, no mechanism: compare, shadow and timeout values of the channels. |
| SC-039 | Normal function, no mechanism: compare, shadow and timeout values of the channels. |
| SC-040 | Normal function, no mechanism: shadow means the pending period and prescaler value. |
| SC-041 | SM-02 |
| SC-042 | SM-02 |
| SC-043 | SM-02 |
| SC-044 | SM-08 |
| SC-045 | Wires and status bits of SM-02, SM-03 and SM-06. |
| SC-046 | tmr_err_key and tmr_err_inj are the injection of SM-08 for all detectors. tmr_irq_inj0/1 only sets interrupt flags and tests no detector. |
| SC-047 | Wires and status bits of SM-01 and SM-04. |
| SC-048 | The register prefix TMR means timer; there is no voter. |
| SC-049 | The watchdog names belong to SM-05; the timeout names are the capture timeout of the channels. |
| SC-050 | Comparator of SM-01, and of SM-04 with PARA_ASIL_TARGET 2. |
| SC-051 | SM-01 |
| SC-052 | SM-01 |
| SC-053 | SM-01 |
| SC-054 | SM-04 |
| SC-055 | SM-04 |
| SC-056 | Normal function, no mechanism: compare here means the compare stream. |
| SC-057 | SM-03 |
| SC-058 | SM-03 |
| SC-059 | SM-05 |

### Protection of each block (CFG-3)

| Block | State | Protected by | Failure modes without a mechanism |
|---|---|---|---|
| m_vlsit_timer/u_csr_map | partly covered | SM-01, SM-02, SM-05, SM-06 | FM-359, FM-360 |
| m_vlsit_timer/u_clk_rst reset synchronisers | covered | SM-10 | - |
| m_vlsit_timer/u_dbg_halt_sync | covered | - | - |
| m_vlsit_timer/u_capture_sync 0-3 | covered | SM-07 | - |
| m_vlsit_timer/u_core/own logic of u_core | covered | SM-01 | - |
| m_vlsit_timer/u_core/u_timer_counter | covered | SM-01 | - |
| m_vlsit_timer/u_core/u_period_stage | covered | SM-01 | - |
| m_vlsit_timer/u_core/u_cmp / timeout / width stages 0-3 | covered | SM-01 | - |
| m_vlsit_timer/u_core/u_channel 0-3 | covered | SM-01 | - |
| m_vlsit_timer/u_core/u_input_filter 0-3 | covered | SM-01 | - |
| m_vlsit_timer/u_core/u_pwm_input 0-1 | covered | SM-01 | - |
| m_vlsit_timer/u_ctrl/own logic of u_ctrl | covered | SM-03, SM-04, SM-06 | - |
| m_vlsit_timer/u_ctrl/u_arb_search_hold / move | covered | SM-03, SM-04 | - |
| m_vlsit_timer/u_ctrl/u_ch_fifo_ctrl 0-3 | covered | SM-03, SM-04 | - |
| m_vlsit_timer/u_ctrl/u_queue_ctrl | covered | SM-03, SM-04 | - |
| m_vlsit_timer/u_ctrl/u_timer_dma | covered | SM-03, SM-04, SM-05 | - |
| m_vlsit_timer/u_ctrl/u_apb_stream_bridge | covered | SM-03, SM-04, SM-05 | - |
| m_vlsit_timer/record storage and path/u_ch_mem 0-3 | covered | SM-03 | - |
| m_vlsit_timer/record storage and path/u_queue_mem | covered | SM-03 | - |
| m_vlsit_timer/record storage and path/own logic of u_rec_mem | covered | SM-03 | - |
| m_vlsit_timer/record storage and path/u_rec_path | covered | SM-03, SM-06 | - |
| m_vlsit_timer/u_safe_out | covered | SM-01 | - |
| m_vlsit_timer/channels 4-7/core parts of channels 4-7 | not safety related | - | - |
| m_vlsit_timer/channels 4-7/FIFO parts of channels 4-7 | not safety related | - | - |
| m_vlsit_timer/clock and reset distribution | covered | SM-01, SM-02, SM-03, SM-04, SM-09, SM-10 | - |
| m_vlsit_timer/u_core_copy, flag copies | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_core input delay | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_core comparators | safety mechanism | - | - |
| m_vlsit_timer/u_csr_edc | safety mechanism | - | - |
| m_vlsit_timer/record storage and path/u_code_mem | safety mechanism | - | - |
| m_vlsit_timer/record storage and path/u_rec_crc_gen | safety mechanism | - | - |
| m_vlsit_timer/record storage and path/u_rec_crc_chk | safety mechanism | - | - |
| m_vlsit_timer/u_ctrl_copy | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_ctrl input delay | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_ctrl comparators | safety mechanism | - | - |
| m_vlsit_timer/u_wdt | safety mechanism | - | - |
| m_vlsit_timer/u_bus_edc | safety mechanism | - | - |
| m_vlsit_timer/u_read_code | safety mechanism | - | - |
| m_vlsit_timer/u_capture_sync_dup | safety mechanism | - | - |
| m_vlsit_timer/u_fault | safety mechanism | - | - |
| m_vlsit_timer/u_err_inj | safety mechanism | - | - |
| m_vlsit_timer/u_clk_rst monitor outputs | safety mechanism | - | - |

### Protection of each data route (CFG-3)

**R1 Compare value from register to pin**

| From | To | Protected by | Note |
|---|---|---|---|
| APB manager and DMA controller | u_bus_edc | SM-06 |  |
| u_bus_edc | own logic of u_ctrl | SM-02 |  |
| own logic of u_ctrl | u_csr_map | SM-02 |  |
| u_csr_map | u_cmp / timeout / width stages 0-3 | SM-02 |  |
| u_cmp / timeout / width stages 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_safe_out | SM-01 |  |
| u_safe_out | Loads on the timer pins | UNPROTECTED | outside the IP: pads, board and load; feedback by the SoC (AOU-03) |

**R2 Period to pin**

| From | To | Protected by | Note |
|---|---|---|---|
| APB manager and DMA controller | u_bus_edc | SM-06 |  |
| u_bus_edc | own logic of u_ctrl | SM-02 |  |
| own logic of u_ctrl | u_csr_map | SM-02 |  |
| u_csr_map | u_period_stage | SM-02 |  |
| u_period_stage | u_timer_counter | SM-01 |  |
| u_timer_counter | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_safe_out | SM-01 |  |
| u_safe_out | Loads on the timer pins | UNPROTECTED | outside the IP: pads, board and load; feedback by the SoC (AOU-03) |

**R3 Compare record by DMA to pin**

| From | To | Protected by | Note |
|---|---|---|---|
| APB manager and DMA controller | u_bus_edc | SM-06 |  |
| u_bus_edc | u_apb_stream_bridge | SM-03 |  |
| u_apb_stream_bridge | u_timer_dma | SM-03 |  |
| u_timer_dma | own logic of u_rec_mem | SM-03 |  |
| own logic of u_rec_mem | own logic of u_core | SM-03 |  |
| own logic of u_core | u_cmp / timeout / width stages 0-3 | SM-01 |  |
| u_cmp / timeout / width stages 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_safe_out | SM-01 |  |
| u_safe_out | Loads on the timer pins | UNPROTECTED | outside the IP: pads, board and load; feedback by the SoC (AOU-03) |

**R4 Capture record read by software**

| From | To | Protected by | Note |
|---|---|---|---|
| External signal sources | u_capture_sync 0-3 | UNPROTECTED | outside the IP: signal source, board and pads (AOU-03) |
| u_capture_sync 0-3 | u_input_filter 0-3 | SM-07 |  |
| u_input_filter 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_ch_mem 0-3 | SM-01 |  |
| u_ch_mem 0-3 | u_queue_mem | SM-03 |  |
| u_queue_mem | u_rec_path | SM-06 |  |
| u_rec_path | u_csr_map | SM-06 |  |
| u_csr_map | own logic of u_ctrl | SM-06 |  |
| own logic of u_ctrl | u_bus_edc | SM-06 |  |
| u_bus_edc | APB manager and DMA controller | SM-06 |  |

**R5 Capture record read by DMA**

| From | To | Protected by | Note |
|---|---|---|---|
| External signal sources | u_capture_sync 0-3 | UNPROTECTED | outside the IP: signal source, board and pads (AOU-03) |
| u_capture_sync 0-3 | u_input_filter 0-3 | SM-07 |  |
| u_input_filter 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_ch_mem 0-3 | SM-01 |  |
| u_ch_mem 0-3 | u_queue_mem | SM-03 |  |
| u_queue_mem | own logic of u_rec_mem | SM-03 |  |
| own logic of u_rec_mem | u_rec_path | SM-03, SM-06 |  |
| u_rec_path | own logic of u_ctrl | SM-06 |  |
| own logic of u_ctrl | u_bus_edc | SM-06 |  |
| u_bus_edc | APB manager and DMA controller | SM-06 |  |

**R6 PWM input result**

| From | To | Protected by | Note |
|---|---|---|---|
| External signal sources | u_capture_sync 0-3 | UNPROTECTED | outside the IP: signal source, board and pads (AOU-03) |
| u_capture_sync 0-3 | u_input_filter 0-3 | SM-07 |  |
| u_input_filter 0-3 | u_pwm_input 0-1 | SM-01 |  |
| u_pwm_input 0-1 | u_csr_map | SM-01 |  |
| u_csr_map | own logic of u_ctrl | SM-06 |  |
| own logic of u_ctrl | u_bus_edc | SM-06 |  |
| u_bus_edc | APB manager and DMA controller | SM-06 |  |

**R7 Event to interrupt**

| From | To | Protected by | Note |
|---|---|---|---|
| u_timer_counter | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_csr_map | SM-01 |  |
| u_csr_map | own logic of u_core | SM-01 |  |
| own logic of u_core | APB manager and DMA controller | UNPROTECTED | interrupt wire outside the IP; software supervises the period of the interrupt (AOU-10) |

## 7. Dependent failure analysis

| ID | Class | Initiator | Redundancy | Elements | Coupling | Avoid or control | Mechanisms | Measure checked against the same initiator | Verification | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| DFI-01 | - | Common clock | - | SM-01, SM-04, SM-07 | one clock for main and copy | copy runs 2 cycles late; external clock monitor SM-09 (AOU-04) | - | - | - | low with SM-09, open without it |
| DFI-02 | - | Common reset | - | SM-01, SM-04 | both copies start from the same reset inputs | separate reset release flops for the copy, 2 cycles later; external reset monitor SM-10 (AOU-05) | - | - | - | low with SM-10, open without it |
| DFI-03 | - | Common supply and temperature | - | SM-01, SM-04, SM-07 | one supply domain | 2 cycle offset; supply and temperature monitor in the SoC (AOU-07) | - | - | - | to be confirmed by the integrator |
| DFI-04 | - | Placement | - | both copies of SM-01 and SM-04; both synchronisers of SM-07 | adjacent cells, shared routing | separate regions in the floorplan | - | - | - | to be verified in layout |
| DFI-05 | - | Shared input value | - | SM-01, SM-04 | both copies use the same register outputs and the same synchronised capture level | registers carry SM-02, records carry SM-03, the raw flags have a second copy, the capture level is compared by SM-07 for ASIL D | - | - | - | the write event and address from the register block go to both copies, but SM-02 compares them with a second event (REC-13). The pop command of the capture queue is a single point in both sets, and the capture synchroniser is one in the ASIL B set. Both are counted as uncovered |
| DFI-06 | - | Shared address decode | - | SM-02 and the register bank | a wrong decode writes a good word to another register | SM-02 makes the code with a write decode of its own and with the register address (REC-12), so a wrong and a lost write leave a code that does not fit | - | - | - | low; the event that tells the core about the write has its own check in SM-02 (REC-13) |
| DFI-07 | - | Synthesis | - | SM-01, SM-04, SM-02, SM-03, SM-07 | the tool can merge equal flops | keep constraints and a netlist check | - | - | - | to be verified after synthesis |
| DFI-08 | - | Shared alarm collector | - | all checkers, u_fault | one collector for all alarms | dual-rail output, start-up injection SM-08; PSLVERR is a second path for SM-03 to SM-06 | - | - | - | low |
| DFI-09 | - | Safe output stage | - | u_safe_out, SM-01 | one mux in series with each pin | SM-01 compares behind the mux; the compare is masked while the safe level is selected | - | - | - | a select stuck at the safe level gives no alarm, but the pin is safe; another stuck mux gives an alarm but can keep the pin wrong; the SoC removes the load (AOU-11) |
| DFI-10 | - | Systematic fault | - | both copies of SM-01 and SM-04 | same RTL and same tool | development process and regression; not covered by lockstep | - | - | - | outside this analysis |

## 8. FMEDA results

### Largest groups without a mechanism

| Group | CFG-2 | CFG-2A | CFG-3 |
|---|---|---|---|
| Read mux of the registers | 2.57 % | covered by SM-06 | covered by SM-06 |
| Flags and flush control of the capture FIFOs | 0.69 % | 0.67 % | covered by SM-04 |
| Batch flags of the DMA control | 0.37 % | 0.36 % | covered by SM-04 |

The values are parts of the total permanent failure rate. SM-06 stays in the ASIL B set because only it covers the read mux; without it the strict count misses the limit.

### Sensitivity of the result

SPFM, permanent / transient. Bold values miss the limit of the target of that column.

| Check | CFG-2, limit 90 % | CFG-2A, limit 90 % | CFG-3, limit 99 % |
|---|---|---|---|
| As counted by the method | 95.14 % / 98.05 % | 98.12 % / 98.44 % | 99.63 % / 99.79 % |
| Without the hardware of the mechanisms | **89.61 %** / 92.34 % | 92.15 % / 92.34 % | 99.15 % / 99.43 % |
| Without the unused registers | 95.12 % / 98.04 % | 98.11 % / 98.44 % | 99.63 % / 99.79 % |
| Strict: without both | **89.52 %** / 91.97 % | 91.91 % / 91.97 % | 99.14 % / 99.42 % |
| Every coverage capped at 99 % | 95.14 % / 97.79 % | 98.12 % / 98.19 % | 99.63 % / 99.61 % |
| Lockstep coverage 97 % in place of 99 % | 94.95 % / 97.88 % | 97.93 % / 98.28 % | 99.28 % / 99.47 % |
| Lockstep coverage 95 % in place of 99 % | 94.76 % / 97.71 % | 97.75 % / 98.11 % | **98.90 %** / 99.15 % |
| No check of the read codes in the bus manager | 95.14 % / 98.05 % | 95.25 % / 98.06 % | **96.93 %** / 99.43 % |
| Same, strict count | **89.52 %** / 91.97 % | **89.52 %** / 91.97 % | **91.52 %** / **98.30 %** |

The hardware of the mechanisms has almost no single-point faults, and the unused registers have only safe faults. Both are in the total, as the method allows, and both raise the SPFM (OI-06). With the strict count CFG-2A is about 1.9 points above its limit and CFG-3 only about 0.14 points, so a small loss of coverage can make CFG-3 fail.

The read check of SM-06 is in the bus manager. Without it CFG-3 fails. CFG-2A still passes the standard count but fails the strict count (AOU-13).

Failure rates ten times higher do not change the SPFM; the PMHF stays below its limit (0.72 FIT against 10 FIT for CFG-2A, 0.10 FIT against 1 FIT for CFG-3).

Limits for ASIL D: SPFM >= 99 %, LFM >= 90 %, PMHF < 1 FIT (10 % share of the item target).

Selected configuration, failure modes ranked by residual failure rate:

| Row | Block | Type | Failure mode | Lambda (FIT) | DC RF | Residual (FIT) |
|---|---|---|---|---|---|---|
| FM-251 | CHAN | transient | Pulse missing, extra or wrong length | 0.20199 | 99.00 % | 0.002020 |
| FM-245 | STG | transient | Pending value or valid wrong | 0.19999 | 99.00 % | 0.002000 |
| FM-247 | STG | transient | Active value wrong | 0.19401 | 99.00 % | 0.001940 |
| FM-253 | CHAN | transient | Event lost, late or false | 0.13402 | 99.00 % | 0.001340 |
| FM-257 | PWMIN | transient | Period or width wrong | 0.12901 | 99.00 % | 0.001290 |
| FM-360 | CSR | transient | Command lost or extra | 0.00048 | 0.00 % | 0.000483 |
| FM-261 | CAPSYNC | transient | Synchronised level stuck or wrong | 0.00400 | 90.00 % | 0.000400 |
| FM-286 | RMEM | transient | Stored bit wrong | 0.38400 | 99.90 % | 0.000384 |
| FM-321 | BUSEDC | transient | Wrong address, data or code held | 0.03600 | 99.00 % | 0.000360 |
| FM-239 | CNT | transient | Count wrong, stopped or beyond the period | 0.03350 | 99.00 % | 0.000335 |
| FM-275 | CF_MEM | transient | Stored bit wrong | 0.33000 | 99.90 % | 0.000330 |
| FM-273 | CF_CTL | transient | Record not stored, or state stuck | 0.03200 | 99.00 % | 0.000320 |
| FM-214 | CSR | transient | Register bit wrong | 0.31851 | 99.90 % | 0.000319 |
| FM-255 | FILT | transient | Edge lost, false or late | 0.03000 | 99.00 % | 0.000300 |
| FM-224 | CSR | transient | Wrong address, data or strobe held | 0.02602 | 99.00 % | 0.000260 |

The complete tables are in the workbook.

### Result of each safety goal (CFG-3)

| Goal | Text | ASIL | SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Limits (SPFM, LFM, PMHF) | Unused allowance | Own modes controlled | Verdict | Failed gates |
|---|---|---|---|---|---|---|---|---|---|---|---|
| SG-01 | The IP shall not drive a wrong output waveform without an indication. | D | 99.66 % | 99.79 % | 93.63 % | 0.0102 | >= 99 %, >= 90 %, < 1 FIT | 36.36 % | 99.63 % | PASS | - |
| SG-02 | The IP shall not deliver a wrong or lost measurement result without an indication. | D | 99.63 % | 99.84 % | 93.89 % | 0.0085 | >= 99 %, >= 90 %, < 1 FIT | 38.95 % | 99.59 % | PASS | - |
| SG-03 | The IP shall not lose, delay or invent an interrupt, timeout or tick without an indication. | D | 99.74 % | 99.80 % | 93.37 % | 0.0091 | >= 99 %, >= 90 %, < 1 FIT | 33.77 % | 99.70 % | PASS | - |
| SG-04 | The IP shall not block an APB access or a DMA transfer without an indication. | D | 99.96 % | 99.98 % | 91.77 % | 0.0006 | >= 99 %, >= 90 %, < 1 FIT | 17.74 % | 99.95 % | PASS | - |

Each safety goal is judged on its own and the weakest one decides. A goal counts all failure modes of the blocks that can violate it; modes without effect on it are safe faults. `Own modes controlled` leaves these safe faults out: a low value next to a PASS means that the logic of this goal is weak and only small compared with its blocks. `Unused allowance` is the part of the permitted uncovered failure rate that is still free.

### Result of each block (CFG-3)

A block without protection stays visible here, also when the total passes.

| Block | Name | SPFM perm. | SPFM trans. | Residual (FIT) | Part of all residual | Note |
|---|---|---|---|---|---|---|
| STG | u_cmp / timeout / width stages 0-3 | 99.00 % | 99.00 % | 0.004085 | 26.50 % | - |
| CHAN | u_channel 0-3 | 99.00 % | 99.00 % | 0.003609 | 23.41 % | - |
| CSR | u_csr_map | 98.91 % | 99.66 % | 0.001733 | 11.24 % | below the target |
| PWMIN | u_pwm_input 0-1 | 99.00 % | 99.00 % | 0.001401 | 9.08 % | - |
| RMEM | own logic of u_rec_mem | 99.00 % | 99.90 % | 0.000539 | 3.49 % | - |
| CNT | u_timer_counter | 99.00 % | 99.00 % | 0.000536 | 3.47 % | - |
| CF_MEM | u_ch_mem 0-3 | 99.00 % | 99.90 % | 0.000452 | 2.93 % | - |
| CF_CTL | u_ch_fifo_ctrl 0-3 | 99.00 % | 99.00 % | 0.000441 | 2.86 % | - |
| BUSEDC | u_bus_edc | 99.14 % | 99.00 % | 0.000415 | 2.69 % | mechanism, counted in the LFM |
| CAPSYNC | u_capture_sync 0-3 | 90.00 % | 90.00 % | 0.000410 | 2.65 % | below the target |
| FILT | u_input_filter 0-3 | 99.00 % | 99.00 % | 0.000316 | 2.04 % | - |
| DMA | u_timer_dma | 99.00 % | 99.35 % | 0.000288 | 1.86 % | - |
| CORL | own logic of u_core | 99.00 % | 99.00 % | 0.000273 | 1.77 % | - |
| CQ_MEM | u_queue_mem | 99.00 % | 99.90 % | 0.000219 | 1.41 % | - |
| RSTSYNC | u_clk_rst reset synchronisers | 90.00 % | 90.00 % | 0.000205 | 1.32 % | below the target |
| PSTG | u_period_stage | 99.00 % | 99.00 % | 0.000176 | 1.14 % | - |
| CQ_CTL | u_queue_ctrl | 99.00 % | 99.00 % | 0.000110 | 0.71 % | - |
| CKTREE | clock and reset distribution | 98.10 % | - | 0.000069 | 0.44 % | below the target |
| STRM | u_apb_stream_bridge | 99.27 % | 99.79 % | 0.000063 | 0.40 % | - |
| CTL | own logic of u_ctrl | 99.00 % | 99.00 % | 0.000045 | 0.29 % | - |
| SAFE | u_safe_out | 99.00 % | 99.00 % | 0.000021 | 0.13 % | - |
| RECP | u_rec_path | 99.00 % | - | 0.000003 | 0.01 % | - |
| ARB | u_arb_search_hold / move | 99.00 % | - | 0.000003 | 0.01 % | - |
| HALT | u_dbg_halt_sync | 100.00 % | 100.00 % | 0.000000 | 0.00 % | - |
| LS1_CP | u_core_copy, flag copies | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| LS1_DLY | u_dcls_core input delay | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| LS1_CMP | u_dcls_core comparators | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| CFG_EDC | u_csr_edc | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| REC_BIT | u_code_mem | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| REC_GEN | u_rec_crc_gen | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| REC_CHK | u_rec_crc_chk | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| LS2_CP | u_ctrl_copy | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| LS2_DLY | u_dcls_ctrl input delay | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| LS2_CMP | u_dcls_ctrl comparators | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| WDT | u_wdt | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| RDCODE | u_read_code | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| SYNC2 | u_capture_sync_dup | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| FAULT | u_fault | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| ERRINJ | u_err_inj | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |
| CKMON | u_clk_rst monitor outputs | 100.00 % | 100.00 % | 0.000000 | 0.00 % | mechanism, counted in the LFM |

### Sensitivity of the verdict (CFG-3)

Verdict of CFG-3 with other inputs:

| Changed input | SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Weakest goal | Verdict |
|---|---|---|---|---|---|---|
| As modelled | 99.63 % | 99.79 % | 91.77 % | 0.0102 | SG-04 | PASS |
| Equal shares for all failure modes of a block | 99.03 % | 98.93 % | 91.58 % | 0.0539 | SG-02 | FAIL |
| No safe faults | 99.24 % | 99.16 % | 91.77 % | 0.0402 | SG-01 | PASS |
| All base failure rates doubled | 99.63 % | 99.79 % | 91.77 % | 0.0204 | SG-04 | PASS |

Coverage of one mechanism that may be lost, as a fraction of its value, while every gate still passes. A mechanism that decides the verdict needs evidence first:

| Mechanism | Name | Coverage that may be lost | Meaning | Coverage method |
|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | 3.61 % | DECIDES THE VERDICT | not stated |
| SM-03 | Record CRC with sequence | 4.51 % | DECIDES THE VERDICT | not stated |
| SM-02 | Register EDC | 9.57 % | DECIDES THE VERDICT | not stated |
| SM-06 | APB bus EDC | 20.41 % | - | not stated |
| SM-04 | Control lockstep (DCLS) | 47.16 % | - | not stated |
| SM-05 | APB and DMA watchdog | none is needed | - | not stated |
| SM-07 | Duplicate capture synchroniser | none is needed | - | not stated |
| SM-08 | Alarm collector, safe outputs | none is needed | - | not stated |
| SM-09 | External clock monitor | none is needed | - | not stated |
| SM-10 | External reset monitor | none is needed | - | not stated |
| SM-11 | External start-up LBIST | none is needed | - | not stated |

### Base failure rates

| Item | Value and source |
|---|---|
| Method | NOT STATED |
| Technology | NOT STATED |
| Mission profile | NOT STATED |
| Junction temperature (C) | NOT STATED |
| Confidence level | NOT STATED |
| Soft error conditions | NOT STATED |
| Package | NOT STATED |
| Scaling to the target conditions | NOT STATED |
| logic_permanent_per_mgate = 2 FIT | placeholder, same value as for 033_OSPI; replace with foundry data (assumed) |
| memory_permanent_per_mbit = 1 FIT | placeholder, same value as for 033_OSPI; replace with foundry data (assumed) |
| flop_transient_per_mflop = 500 FIT | placeholder, same value as for 033_OSPI; replace with foundry data (assumed) |
| memory_transient_per_mbit = 700 FIT | placeholder, same value as for 033_OSPI; replace with foundry data (assumed) |

## 9. Safety score of each configuration

CFG-2A is the RTL with `PARA_ASIL_TARGET` 1 and CFG-3 the RTL with `PARA_ASIL_TARGET` 2. CFG-2 is the earlier ASIL B set without SM-06 and is kept for comparison only; no parameter value builds it. **The verdict column of this table uses the limits of ASIL D for every row.** The configuration that this RTL build really has is CFG-3.

The column `Area` compares with the function part of the same safety build, which no longer has the unused registers. So the percentages stay nearly the same although both parts are smaller. Compared with the logic in use, the added area is about 100 % for CFG-2, 106 % for CFG-2A and 120 % for CFG-3. A second count with whole netlists gives 32 232, 51 699 and 54 440 cells for values 0, 1 and 2, which is 60 % and 69 % more (version 0.5: 106 % and 114 %). The area limit of 35 % is an assumption and not a gate.

| Config | Name | SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Area | Score | Verdict | Failed gates | Weakest goal | Worst row | At integration | Element alone |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| CFG-0 | no mechanism | 20.70 % | 13.77 % | 95.93 % | 1.8078 | 0.00 % | 46.9 | FAIL (estimate) | SPFM permanent, SPFM transient, PMHF | SG-01 | FM-286 | - | same |
| CFG-1 | no mechanism, with SoC part | 21.09 % | 13.88 % | 99.41 % | 1.8057 | 0.00 % | 57.0 | FAIL (estimate) | SPFM permanent, SPFM transient, PMHF | SG-01 | FM-286 | SM-09, SM-10, SM-11 | FAIL (estimate), 46.9 |
| CFG-2 | earlier ASIL B set, without SM-06 | 95.14 % | 98.05 % | 91.84 % | 0.0953 | 88.17 % | 70.1 | FAIL (estimate) | SPFM permanent, SPFM transient | SG-02 | FM-273 | SM-09, SM-10, SM-11 | FAIL (estimate), 69.9 |
| CFG-2A | ASIL B set | 98.12 % | 98.45 % | 91.85 % | 0.0721 | 93.72 % | 79.7 | FAIL (estimate) | SPFM permanent, SPFM transient | SG-02 | FM-273 | SM-09, SM-10, SM-11 | FAIL (estimate), 78.5 |
| CFG-3 | ASIL D set | 99.63 % | 99.79 % | 91.77 % | 0.0102 | 106.64 % | 93.3 | PASS (estimate) | - | SG-04 | FM-251 | SM-09, SM-10, SM-11 | PASS (estimate), 93.3 |

> **Note:** Mechanisms under `At integration` are implemented outside this element, by the integrator, and are credited in the metrics, score and verdict. The credit is valid only when the integrator fulfils the named Assumption of Use; `Element alone` shows the result without it. Their hardware, failure rate and area are not in this FMEDA.

| ID | Mechanism at integration | Assumption of Use | Text |
|---|---|---|---|
| SM-09 | External clock monitor | AOU-04 | The IP has no clock monitor. The SoC monitors i_clk_timer and the clock observation output of the IP for stop and for a frequency outside the allowed range. The reference clock is independent. The alarm is raised within 1 ms and goes straight to the SoC fault manager, never through the IP. It covers at least 90 % of the clock faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| SM-10 | External reset monitor | AOU-05 | The IP has no reset monitor. The SoC monitors i_rst_n_apb, i_rst_n_timer and the two synchronised resets that the IP brings out when PARA_ASIL_TARGET is 1 or 2. A reset that is active without a request, or stays inactive after a request, raises an alarm within 1 ms that does not pass through the IP. It covers at least 90 % of the reset faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| SM-11 | External start-up LBIST | AOU-06 | The SoC runs LBIST on the IP at each power-up before the first access, with a stuck-at coverage of at least 90 % and within 100 ms. The software then injects one error into each checker and reads the alarm back (HSR-11). |

A configuration passes only when every gate passes. The score ranks configurations and never offsets a failed gate.

| Config | Mechanisms | Note |
|---|---|---|
| CFG-0 | none | PARA_ASIL_TARGET = 0; reference point |
| CFG-1 | SM-09, SM-10, SM-11 | PARA_ASIL_TARGET = 0 with the external monitors and LBIST of the SoC |
| CFG-2 | SM-01, SM-02, SM-03, SM-05, SM-08, SM-09, SM-10, SM-11 | for comparison only; replaced by CFG-2A (REC-11) |
| CFG-2A | SM-01, SM-02, SM-03, SM-05, SM-08, SM-06, SM-09, SM-10, SM-11 | PARA_ASIL_TARGET = 1, with the external monitors and LBIST of the SoC |
| CFG-3 | SM-01, SM-02, SM-03, SM-04, SM-05, SM-06, SM-07, SM-08, SM-09, SM-10, SM-11 | PARA_ASIL_TARGET = 2, with the external monitors and LBIST of the SoC |

### Least hardware for ASIL D

Designs that reach every gate:

| Design | Aim | Mechanisms | Area | Latency (cycles) | Unused allowance | Weakest goal | Verdict | Proof |
|---|---|---|---|---|---|---|---|---|
| Selected: CFG-3 | choice of the user | SM-01, SM-02, SM-03, SM-04, SM-05, SM-06, SM-07, SM-08, SM-09, SM-10, SM-11 | 106.64 % | 0 | 17.74 % | SG-04 | PASS | - |
| Smallest area | least added area that passes | SM-01, SM-02, SM-03, SM-04, SM-06, SM-08 | 103.67 % | 0 | 18.24 % | SG-04 | PASS | proven minimum |
| Balanced | least added area that keeps 25 % of every allowance unused | no set found | - | - | - | - | FAIL | proven: none exists |
| Largest margin | largest margin that was found | SM-01, SM-02, SM-03, SM-04, SM-06, SM-08 | 103.67 % | 0 | 18.24 % | SG-04 | PASS | best found |

The search obeys every gate of every goal, the fault tolerant time, the alarm path, `requires` and `excludes`, the measures against dependent failures, and the limits in `optimize`. It cannot know a reason that is missing in the model: a mechanism that serves availability, debug or a customer requirement belongs in `optimize.must`.

What each mechanism of CFG-3 buys:

| Mechanism | Name | Added kgate | Latency (cycles) | Power | Verification effort | Residual FIT it removes | FIT per kgate | What fails without it |
|---|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | 40.22 | - | - | - | 1.057265 | 0.026287 | SPFM permanent, SPFM transient |
| SM-03 | Record CRC with sequence | 12.86 | - | - | - | 0.940546 | 0.073166 | SPFM permanent, SPFM transient |
| SM-04 | Control lockstep (DCLS) | 8.84 | - | - | - | 0.059898 | 0.006773 | SPFM permanent, SPFM transient |
| SM-02 | Register EDC | 5.90 | - | - | - | 0.370739 | 0.062848 | SPFM permanent, SPFM transient |
| SM-06 | APB bus EDC | 3.86 | - | - | - | 0.023169 | 0.006001 | SPFM permanent |
| SM-05 | APB and DMA watchdog | 1.92 | - | - | - | 0.003932 | 0.002051 | NOT NEEDED by a gate |
| SM-08 | Alarm collector, safe outputs | 0.47 | - | - | - | 0.000000 | 0.000000 | alarm path |
| SM-07 | Duplicate capture synchroniser | 0.14 | - | - | - | 0.003686 | 0.025423 | NOT NEEDED by a gate |
| SM-09 | External clock monitor | 0.00 | - | - | - | 0.000230 | no gates | NOT NEEDED by a gate |
| SM-10 | External reset monitor | 0.00 | - | - | - | 0.001942 | no gates | NOT NEEDED by a gate |
| SM-11 | External start-up LBIST | 0.00 | - | - | - | 0.000000 | no gates | NOT NEEDED by a gate |

## 10. Verification and fault injection plan

**The fault campaign of this plan has not been run.** The coverages stay estimates until it confirms them.

What exists for the RTL of specification v0.26:

| Check | Result |
|---|---|
| Directed test at the top level, eleven configurations, five of them safety builds | 394 runs pass, 0 fail, 68 not applicable |
| Directed faults and injected errors in this test | Every placed fault gives its alarm. New: one bit of each stored code at different positions of the check, longest time to the alarm 72 cycles; each of the 38 gates of the queue head gives a wrong read code (70 gates with a 64-bit counter); a stopped check leaves the injection request armed |
| `PARA_ASIL_TARGET` 0 against version 0.22, side-by-side simulation | 0 differences in 12 runs, repeated for version 0.26 |
| Read code block before and after version 0.26 | equivalence proven with ABC for 32 and 64 bits; a wrong copy is found |
| Timing core before and after REC-10, `PARA_ASIL_TARGET` independent | equivalence proven with yosys for the default parameters |

The directed test shows that each detector can raise its alarm. It does not measure a coverage. CDC, RDC, formal, synthesis with a cell library, timing analysis and code coverage were not run.

| ID | Target | Fault model | Level | Mechanism | Faults / fault list | Faults needed | Confidence | Workload | Observation points | Diagnostic points | Window (ms) | Pass criterion | Measured coverage |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| FI-01 | all flops and gates of the timing core | bit flip and stuck-at | - | SM-01 | - / - | - | - | - | - | - | - | measured coverage not below 99 %, pins at the safe level within 10 cycles | not run |
| FI-02 | register and code bits | bit flip and stuck-at | - | SM-02 | - / - | - | - | - | - | - | - | alarm for each single and double error | not run |
| FI-03 | record storage, pointers, read select, burst buffers | bit flip and stuck-at | - | SM-03 | - / - | - | - | - | - | - | - | no wrong record without PSLVERR or alarm | not run |
| FI-04 | APB dispatch, FIFO, arbiter and DMA control | bit flip and stuck-at | - | SM-04 | - / - | - | - | - | - | - | - | measured coverage not below 99 % | not run |
| FI-05 | PREADY, DMA request and acknowledge | stuck-at | - | SM-05 | - / - | - | - | - | - | - | - | alarm at the programmed limit | not run |
| FI-06 | address, write data, read mux | bit flip and stuck-at | - | SM-06 | - / - | - | - | - | - | - | - | alarm for each single error | not run |
| FI-07 | capture synchronisers | stuck-at and random delay of one cycle | - | SM-07 | - / - | - | - | - | - | - | - | alarm for stuck-at, no alarm for the delay | not run |
| FI-08 | each bit of tmr_err_inj.sel and each idx | software test | - | SM-08 | - / - | - | - | - | - | - | - | each alarm bit, both rails and each safe pin level seen | not run |

The coverage counts detected faults against all dangerous faults; safe faults are left out. The model may claim at most the lower bound.

## 11. Open issues

| ID | Issue | Owner | Impact |
|---|---|---|---|
| OI-01 | All failure rates are placeholders, and the coverages come from literature or argument. No fault campaign has confirmed them. | foundry contact, safety manager | the verdict is an estimate and not sign-off evidence |
| OI-04 | Synthesis with generic gates removes the logic of channels 4 to 7. Their input filters, FIFO control and interrupt mask bits remain with constant inputs. | designer | safe faults that raise the SPFM; section 8 gives the result without them |
| OI-05 | The clock and reset buffers are not in the RTL; their size is an estimate. | physical design | share of the failure rate that the external monitors cover |
| OI-06 | The SPFM counts the hardware of the mechanisms and the safe faults of unused registers in the total, as the method allows. Both raise the result. Section 8 gives the strict count. | safety manager | by the strict count the ASIL D set is only about 0.14 points above 99 % |
| OI-07 | The safety hardware is larger than the function allows for by the assumed limit: 60 % more cells for ASIL B and 69 % for ASIL D than with value 0. | designer | far above the assumed area limit of 35 %, also after REC-09 and REC-15 |
| OI-08 | A timing estimate with a generated library (inverter delay FO4 = 10 ps, one clock, no wires or corners) meets 600 MHz with a slack of 0.262 ns for ASIL B and 0.245 ns for ASIL D. The APB read outputs set the limit. PARA_ASYNC 1 is not possible in a safety build. | designer | 600 MHz is an estimate only for the safety builds; sign-off synthesis and timing analysis needed |
| OI-09 | Half of the write decode faults are taken as wrong register and half as lost write. The same split is used for early and missing PREADY and for the DMA request. | designer | no effect on the write decode, because SM-02 finds both cases; small effect on the other two |
| OI-10 | The sizes come from a netlist with generic gates, not from a cell library. The shares of the failure modes are measured in the same netlist by the output that the logic feeds. | designer | repeat with the netlist of the target library |
| OI-11 | The model uses the older schema of the analysis tool. The tool asks for more data: failure modes at the ports, a split of responsibilities, more classes in the analysis of dependent failures, and methods and samples of the fault campaign. | safety manager | warnings only; the scores do not change, but an assessor will ask for this data |

## 12. Improvement recommendations

The effect is that of the recommendation alone, added to CFG-3.

| ID | Priority | Finding | Change | Mechanisms | Blocks | Effect | Alternative | Verification | Status |
|---|---|---|---|---|---|---|---|---|---|
| REC-01 | must | Version 0.22 had no redundancy in the timing core. The terminal count is an equality match only (m_vlsit_timer_inc_match.sv), so an upset above PERIOD lets the counter run to the end of the 32-bit range, about 7.2 s at 600 MHz without prescaler. | SM-01: lockstep of the timing core, compared behind the safe output stage. In the RTL. | SM-01 | u_timer_counter, u_period_stage, u_cmp / timeout / width stages 0-3, u_channel 0-3, u_input_filter 0-3, u_pwm_input 0-1, own logic of u_core, u_safe_out | not visible in the metrics | An independent output monitor for each pin: smaller, but it does not see wrong timestamps, PWM input results or timeouts. | Flip each flop of the core; measure the coverage. CDC check that no path from another domain enters the lockstep. | done |
| REC-02 | must | In version 0.22 no register carried a code. One upset changes the period, polarity or interrupt mask until software writes again. | SM-02: CRC-8 for each register word and its address, one register checked in each cycle. In the RTL. | SM-02 | u_csr_map | not visible in the metrics | Inverted shadow copy: same coverage, but one more flop for each register bit in place of 8 for each register. | Flip each register and code bit; alarm within 72 cycles. | done |
| REC-03 | must | In version 0.22 capture and compare records crossed flop storage and burst buffers without a code. | SM-03: CRC-8 with a sequence count from the capture to the output of the storage, and from the stream port to the batch update. In the RTL. | SM-03 | u_ch_fifo_ctrl 0-3, u_ch_mem 0-3, u_queue_ctrl, u_queue_mem, u_timer_dma, u_apb_stream_bridge, u_arb_search_hold / move | not visible in the metrics | Parity for each byte: smaller, but misses a lost or repeated record. | Flip each storage, pointer and select bit; drop and repeat records. | done |
| REC-04 | must | In version 0.22 neither the APB stream access nor the DMA request had a time limit. A stuck acknowledge blocked the transfer for ever. | SM-05: watchdog for APB accesses and DMA handshakes, 5 ms at most. In the RTL. | SM-05 | u_apb_stream_bridge, u_timer_dma, u_csr_map | not visible in the metrics | A bus watchdog in the SoC: covers the APB part only. | Hold back PREADY and the DMA acknowledge. | done |
| REC-05 | must | Version 0.22 had no alarm output, and nothing forced the pins to a safe level. tmr_irq_inj0/1 only sets the interrupt flags and tests no detector. | SM-08: alarm collector with two rails, safe pin levels, error injection with key and one-shot bits, and observation outputs for the clock and both resets. In the RTL. | SM-08 | u_fault, u_err_inj, u_safe_out | not visible in the metrics | Safe pin levels in the pad ring of the SoC; the alarm is still needed. | Inject one error into each checker; check both rails and each pin. | done |
| REC-06 | must | For ASIL D the APB dispatch, the FIFO control and the DMA control are single points. An illegal DMA state returns to idle without an indication (m_vlsit_timer_dma.sv). | SM-04: lockstep of the control logic. In the RTL for PARA_ASIL_TARGET 2; not part of the ASIL B set. | SM-04 | own logic of u_ctrl, u_ch_fifo_ctrl 0-3, u_queue_ctrl, u_arb_search_hold / move, u_timer_dma, u_apb_stream_bridge | not visible in the metrics | Duplicated pointers and state codes: smaller, about 90 %. | Flip each flop and force each gate of the control logic. | done |
| REC-07 | must | In version 0.22 read data and write data were bare on the APB. A fault in the read mux gives a wrong count or PWM result without an indication. | SM-06 for PARA_ASIL_TARGET 1 and 2: codes on address, write data and read data, the read code taken from the source. In the RTL; the bus manager must check the read code (AOU-13). | SM-06 | u_csr_map | not visible in the metrics | Software reads each value twice: finds transients only. | Flip each bus bit and each select of the read mux. | done |
| REC-11 | must | The first ASIL B set (CFG-2) missed the limit of 90 % in version 0.2. With the finished RTL it passes the standard count, but not the strict count. The read mux has no mechanism in this set. | SM-06 is in the set of PARA_ASIL_TARGET 1 (CFG-2A). In the RTL. The bus manager needs the codes for ASIL B too (AOU-13). | SM-06 | u_csr_map | not visible in the metrics | Add SM-04 in place of SM-06: no change at the bus manager, but the strict count still misses 90 %. | Same as REC-07. | done |
| REC-08 | should | Each capture pin has one synchroniser, and both lockstep copies use its output. | SM-07: second synchroniser with a tolerant compare, outside the lockstep. In the RTL for PARA_ASIL_TARGET 2; not part of the ASIL B set. | SM-07 | u_capture_sync 0-3 | not visible in the metrics | The software compares two capture channels on the same signal. | Force one synchroniser; check that asynchronous edges give no false alarm. | done |
| REC-09 | should | Up to version 0.5 the upper words of 25 timing values existed as registers although the 32-bit counter does not use them, and the registers of channels 4 to 7 existed without their channels. Together they were about 61 % of the flops of the register block, and each word also had a code. | Hardware holds these registers at 0 in the safety builds, so synthesis removes their flops, and their codes are constants (m_vlsit_timer_csr_map.sv, m_vlsit_timer_csr_edc.sv:312). In the RTL for PARA_ASIL_TARGET 1 and 2. Value 0 keeps them, because HSR-15 asks for the behavior of version 0.22. | - | u_csr_map | not visible in the metrics | Keep them; they are safe faults but cost area and code bits. | Regression with 32 and 64 bits, 3, 4 and 8 channels: these registers read 0 and ignore writes (test 226). | done |
| REC-12 | should | In version 0.2 the register write decode had no mechanism in the ASIL B set. A wrong decode wrote the word and its valid code to another register. | The code of SM-02 contains the register address, and the check of each register uses its own fixed address. In the RTL. The code store also has a write decode of its own (m_vlsit_timer_csr_edc.sv:300), so a lost write is found too. | SM-02 | u_csr_map | not visible in the metrics | Add SM-04 to the ASIL B set; it does not contain the register block, so it would not help here. | Force each write select; count the wrong and the lost writes separately. | done |
| REC-13 | should | When a register is written, the register block tells the core with a write event and an address (m_vlsit_csr_timer.sv:1355, 1383). Both lockstep copies use the same event. Up to version 0.4 no mechanism saw a lost event or a wrong address: the register and its code are right, but the core does not take the new value. | u_csr_edc makes the event a second time from the checked request and compares enable and address in every cycle (m_vlsit_timer_csr_edc.sv:284); a difference raises alm_cfg_edc. In the RTL for PARA_ASIL_TARGET 1 and 2, with its own injection index. | SM-02 | u_csr_map | not visible in the metrics | Give the second copy of SM-01 its events from u_bus_edc in place of the register block: no extra comparator, the pin compare finds the fault. | Force the event off, each address bit, and an event without a write; check the alarm (test 226). No alarm for ignored and rejected writes. | done |
| REC-10 | could | Up to version 0.5 the active value in u_period_stage was not connected; the counter holds the value that is used. Synthesis removed it. | Parameter PARA_ACTIVE_EN of m_vlsit_timer_timing_stage is 0 for this stage. No effect on area or safety. In the RTL. | - | u_period_stage | not visible in the metrics | Leave it as it is. | Equivalence check of the timing core: proven. | done |
| REC-14 | could | The software view of the queue head passes 38 AND gates behind the record check (m_vlsit_timer_rec_path.sv:79). Up to version 0.5 the read code was made behind them, so a fault there gave a wrong timestamp with a valid read code. | The read code of the head is made from the word in front of these gates (m_vlsit_timer_read_code.sv:110). In the RTL for PARA_ASIL_TARGET 1 and 2. | SM-06 | u_rec_path | not visible in the metrics | Keep it: the share of the failure rate is about 0.03 %. | Force each gate; check the read code (test 227). | done |
| REC-15 | could | Up to version 0.5 SM-02 checked all 69 register words in every cycle with one CRC tree for each word. With its code store it had about 20 200 gate equivalents, more than a fifth of the safety hardware. | One register is checked in each cycle (m_vlsit_timer_csr_edc.sv:343). All registers are checked within 69 cycles, far below the FTTI of 10 ms. The block now has about 5 900 gate equivalents. In the RTL for PARA_ASIL_TARGET 1 and 2. | SM-02 | u_csr_edc | not visible in the metrics | Keep it: fastest detection and simplest control. | Directed test 226: longest time to the alarm 72 cycles. FI-02 is not run yet. | done |

### Effect of further mechanisms

Start: CFG-3 ASIL D set

| SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Area | Score | Failed gates |
|---|---|---|---|---|---|---|
| 99.63 % | 99.79 % | 91.77 % | 0.0102 | 106.64 % | 93.3 | none |

CFG-3 reaches every gate (estimate).

Largest residual failure modes that remain at the end of the path:

| Row | Block | Type | Failure mode | DC RF | Residual (FIT) |
|---|---|---|---|---|---|
| FM-251 | u_channel 0-3 | transient | Pulse missing, extra or wrong length | 99.00 % | 0.002020 |
| FM-245 | u_cmp / timeout / width stages 0-3 | transient | Pending value or valid wrong | 99.00 % | 0.002000 |
| FM-247 | u_cmp / timeout / width stages 0-3 | transient | Active value wrong | 99.00 % | 0.001940 |
| FM-253 | u_channel 0-3 | transient | Event lost, late or false | 99.00 % | 0.001340 |
| FM-257 | u_pwm_input 0-1 | transient | Period or width wrong | 99.00 % | 0.001290 |
| FM-360 | u_csr_map | transient | Command lost or extra | 0.00 % | 0.000483 |
| FM-261 | u_capture_sync 0-3 | transient | Synchronised level stuck or wrong | 90.00 % | 0.000400 |
| FM-286 | own logic of u_rec_mem | transient | Stored bit wrong | 99.90 % | 0.000384 |

## 13. Systematic faults and freedom from interference

Random hardware metrics say nothing about design errors. These activities control them:

| Activity | Status | Evidence or reason | Owner |
|---|---|---|---|
| Requirements are traced to design and tests | NOT STATED | - | - |
| Robust design principles are kept: synchronous, modular, defined after reset | NOT STATED | - | - |
| RTL coding rules are checked | NOT STATED | - | - |
| Lint is clean or every finding is explained | NOT STATED | - | - |
| Clock domain crossings are reviewed | NOT STATED | - | - |
| Reset domain crossings are reviewed | NOT STATED | - | - |
| Third-party macros are validated and used within their constraints | NOT STATED | - | - |
| Functional verification covers every requirement | NOT STATED | - | - |
| Code and functional coverage are closed | NOT STATED | - | - |
| Timing constraints and timing are reviewed | NOT STATED | - | - |
| Netlist is equivalent to the RTL, safety logic is not optimised away | NOT STATED | - | - |
| Production test and its isolation in operation are reviewed | NOT STATED | - | - |
| Equivalence, timing and clock crossings are checked again after test insertion and after layout | NOT STATED | - | - |
| Physical independence is checked in the layout | NOT STATED | - | - |
| Voltage drop, electromigration and crosstalk are signed off | NOT STATED | - | - |
| Design rules and layout against schematic are clean | NOT STATED | - | - |
| Manufacturing test coverage and screening of early failures are defined | NOT STATED | - | - |
| Characterisation, error injection and qualification are done on silicon | NOT STATED | - | - |
| Versions of specification, RTL, model and evidence are recorded | NOT STATED | - | - |
| Confidence in the tools is assessed | NOT STATED | - | - |

## 14. Abbreviations

| Term | Meaning |
|---|---|
| ASIL | Automotive Safety Integrity Level |
| SM | Safety Mechanism |
| SG | Safety Goal |
| FSR / TSR / HSR | Functional / Technical / Hardware Safety Requirement |
| SEooC | Safety Element out of Context |
| FTTI | Fault Tolerant Time Interval |
| FDTI / FRTI | Fault Detection / Fault Reaction Time Interval |
| DC | Diagnostic Coverage |
| SPFM / LFM | Single-Point / Latent Fault Metric |
| PMHF | Probabilistic Metric for random Hardware Failures |
| FIT | Failures In Time, 1 per 1e9 hours |
| DFA | Dependent Failure Analysis |
| FMEDA | Failure Modes, Effects and Diagnostic Analysis |
| AoU | Assumption of Use: a condition the SoC integrator must meet |
| APB | Advanced Peripheral Bus |
| CRC, EDC | Cyclic Redundancy Check, Error Detecting Code |
| CSR | Control and Status Register |
| DCLS | Dual-Core Lockstep: two copies of the same logic with compared outputs |
| DMA | Direct Memory Access |
| FIFO | First In, First Out buffer |
| IRQ | Interrupt Request |
| LBIST | Logic Built-In Self-Test |
| PWM | Pulse Width Modulation |
