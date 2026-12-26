# TIMER_ASIL_D Safety Specification

| Item | Value |
|---|---|
| Version / date | 0.3 / 2026-12-26 |
| Target | ASIL D |
| Source specification | VLSIT_TIMER_HDS.md 0.23 and RTL of 015_Timer commit a0bef15 |
| Development | Safety Element out of Context (SEooC) |
| Selected configuration | CFG-3 ASIL D set |
| Result | PASS (estimate), score 95.2 |
| Credited mechanisms at integration | SM-09, SM-10, SM-11 |
| Evidence level | ESTIMATE |
| Diagrams | timer_asil_d_safety.drawio |
| FMEDA workbook | timer_asil_d_fmeda.xlsx |

> This document supports an ISO 26262:2018 safety case. It is not a certificate, a confirmation review or a functional safety assessment. Failure rates or coverages are assumptions, so the verdict compares configurations and is not sign-off evidence.

## Tóm tắt tiếng Việt (Vietnamese summary)

**Kết quả (ước tính, chưa phải bằng chứng sign-off):**

| Cấu hình | Nội dung | ASIL B | ASIL D |
|---|---|---|---|
| CFG-0 | RTL hiện tại | không đạt | không đạt |
| CFG-2 | bộ ASIL B cũ, không có SM-06, chỉ để so sánh | đạt: 91,2 % (bản 0.2: 89,5 %, không đạt); đếm chặt 83,2 % | không đạt |
| CFG-2A | **bộ ASIL B đã chọn**, có SM-06 | đạt: 95,1 % | không đạt |
| CFG-3 | bộ ASIL D đã duyệt | đạt | đạt: 99,5 % |

Báo cáo này xét mục tiêu ASIL D, tức `PARA_ASIL_TARGET` = 2, cấu hình CFG-3.

**Thay đổi chính của bản 0.3 (REC-12):** mã của thanh ghi chứa cả địa chỉ, nên một từ dữ liệu bị ghi nhầm thanh ghi sẽ bị phát hiện. Lần ghi bị mất chưa được tính là phát hiện.

**SM-06 trong bộ ASIL B:** sau REC-12, cấu hình không có SM-06 cũng vượt ngưỡng theo cách đếm chuẩn, nhưng theo cách đếm chặt chỉ đạt 83,2 %. SM-06 được giữ lại để có biên an toàn và để bảo vệ đường đọc APB.

**Việc bắt buộc của người tích hợp SoC:** bộ giám sát clock (SM-09), bộ giám sát reset (SM-10) và LBIST khi khởi động (SM-11) **nằm ngoài IP** nhưng được tính vào điểm. SoC phải tự làm theo mục 2. Cột `Element alone` cho kết quả khi thiếu chúng.

**Bus manager phải tạo và kiểm tra mã của SM-06 (AOU-13), ở cả ASIL B và ASIL D.** Nếu không kiểm tra dữ liệu đọc, SPFM của ASIL D còn 96,4 %: **không đạt**. ASIL B còn 91,4 %, vẫn đạt theo cách đếm chuẩn, nhưng chỉ 83,2 % theo cách đếm chặt. Cột `Element alone` không thể hiện điều này.

**Lockstep:** có hai vùng, cùng một miền clock và không có bộ đồng bộ bên trong. Bản phụ chạy trễ 2 chu kỳ. Đường chức năng không bị trễ.

**Kiểm tra khi khởi động:** phần mềm tiêm được một lỗi vào trước mỗi bộ phát hiện trong IP rồi đọc lại cảnh báo.

**Rủi ro chính:**

1. Tỉ lệ lỗi là số giữ chỗ; độ bao phủ lấy từ tài liệu và lập luận. Cần dữ liệu của nhà máy và tiêm lỗi thật.
2. Nếu chỉ tính logic chức năng đang dùng, SPFM lỗi vĩnh viễn của CFG-2A là 90,4 % (ngưỡng 90 %), gần như không còn biên, và của CFG-3 là 98,96 %, dưới ngưỡng 99 % (mục 8).
3. Các cơ chế SM-01 đến SM-08 và tham số `PARA_ASIL_TARGET` đã có trong đặc tả v0.23, nhưng chưa có trong RTL.
4. Diện tích tăng khoảng 46 % (ASIL B) và 68 % (ASIL D) so với toàn bộ RTL, hoặc 63 % và 92 % nếu chỉ so với phần logic đang dùng.

## 1. Scope and element description

The element is the Timer with 4 capture inputs, 4 outputs, a 32-bit counter and one clock (`PARA_ASYNC` 0). The whole Timer is safety relevant. Channels 4 to 7 do not exist in this configuration and are left out (OI-04).

Parameter `PARA_ASIL_TARGET` selects the set of mechanisms at elaboration. It is defined in specification v0.23; the RTL does not contain it yet.

| Value | Set | Configuration here |
|---|---|---|
| 0 (default) | no added mechanism, same behaviour as today | CFG-0 |
| 1 | ASIL B set | CFG-2A |
| 2 | ASIL D set | CFG-3 |

The mechanisms, shares and coverages were fixed before the first score. Later design changes that the user accepted are SM-06 in the ASIL B set (REC-11, version 0.2) and the register address in the code of SM-02 (REC-12, version 0.3).

Changes from version 0.2:

- REC-12: a word in a wrong register is now found by SM-02 (FM-127). A lost write stays uncovered in CFG-2A (FM-128). The two cases get half of the old rate each, because a select stuck at 1 writes the wrong register and a select stuck at 0 loses the write. This split is an assumption (OI-09).
- SM-02 uses a CRC-8 in place of a 7-bit Hamming code, so that the stored code can leave the IP as read code. Errors of up to 3 bits are still always found. One code flop more for each register.
- `u_bus_edc` holds each request in its own flops and checks it there. These flops have new rows (FM-129, FM-130). The access registers of the CSR are now behind that check, so their credit moved from SM-06 to SM-02.
- One DMA watchdog counter for each group, and larger sizes of `u_bus_edc` and `u_csr_edc`.
- Result: CFG-2A 93.5 % to 95.1 %, CFG-3 unchanged at 99.5 %. CFG-2, kept for comparison, rises from 89.5 % to 91.2 % and now passes too.

This file reports target ASIL D, value 2, configuration CFG-3.

This analysis describes the RTL below `m_vlsit_timer` (88 files, inventory `m_vlsit_timer_rtl_inventory.json`). Blocks, sizes and mechanisms come from the RTL; CFG-0 is the design as built.

| Top parameter | Value |
|---|---|
| PARA_CAPTURE_COUNT | 4 |
| PARA_OUTPUT_COUNT | 4 |
| PARA_COUNTER_WIDTH | 32 |
| PARA_ASYNC | 0 |

| Block | Name | Parent | Function | Gates | Flops | Memory bits | Safety related |
|---|---|---|---|---|---|---|---|
| HOST | APB manager and DMA controller | - | driver software, APB accesses and DMA bursts on the stream window | - | - | - | external |
| SENS | External signal sources | - | drive the capture pins; their own faults are outside the IP | - | - | - | external |
| LOAD | Loads on the timer pins | - | receive o_timer_ch; board and pads are outside the IP | - | - | - | external |
| SOCMON | SoC clock, reset, LBIST | - | external clock and reset monitors and LBIST; built by the SoC integrator, NOT in this IP | - | - | - | external |
| SYS | SoC fault manager | - | receives the alarms and brings the SoC to the safe state | - | - | - | external |
| IP | m_vlsit_timer | - | timer with capture, compare, PWM, one-pulse, timeout, PWM input and DMA | - | - | - | yes |
| TOP | own logic of m_vlsit_timer | IP | channel select and events, prescaler update, snapshot, arbiter, DMA batch decode, IRQ OR, APB dispatch | 7806 | 112 | 0 | yes |
| RSTSYNC | u_apb_rst_sync, u_timer_rst_sync | IP | reset synchronisers of the CSR and of the core | 54 | 4 | 0 | yes |
| HALT | u_dbg_halt_sync | IP | synchroniser of the debug halt input | 18 | 2 | 0 | yes |
| CSR | u_timer_csr | IP | register bank, APB decode, read mux, raw interrupt flags | 45934 | 2066 | 0 | yes |
| CORE | timing core | IP | all logic of i_clk_timer that makes waveforms, timestamps and events | - | - | - | yes |
| CNT | u_timer_counter | CORE | prescaler, counter, active period, update event | 1973 | 100 | 0 | yes |
| PSTG | u_period_stage | CORE | pending period value | 656 | 69 | 0 | yes |
| STG | u_cmp / timeout / width stages 0-3 | CORE | pending and active timing values of channels 0 to 3 | 7872 | 828 | 0 | yes |
| CHAN | u_channel 0-3 | CORE | compare, one-pulse state machine, timeout, output flop | 11796 | 680 | 0 | yes |
| FILT | input filter logic 0-3 | CORE | sampling filter and edge detection | 1044 | 60 | 0 | yes |
| PWMIN | u_pwm_input 0-1 | CORE | period and width measurement | 3016 | 270 | 0 | yes |
| CAPSYNC | capture synchronisers 0-3 | IP | two-flop synchronisers of the capture pins | 72 | 8 | 0 | yes |
| BUF | capture and DMA buffers | IP | records on the way from the core to the bus | - | - | - | yes |
| CF_CTL | u_capture_fifo 0-3 control | BUF | pointers, flags, flush control | 12624 | 132 | 0 | yes |
| CF_MEM | u_capture_fifo 0-3 storage | BUF | flop storage of the timestamps | 4752 | 660 | 0 | yes |
| ARB | u_arb_search_hold / move | BUF | round-robin choice of the next capture record | 214 | 0 | 0 | yes |
| CQ_CTL | u_capture_dma_queue control | BUF | pointers and flags of the DMA queue | 3152 | 33 | 0 | yes |
| CQ_MEM | u_capture_dma_queue storage | BUF | flop storage of the tagged records | 2304 | 320 | 0 | yes |
| DMA | u_timer_dma | BUF | DMA requests, burst buffers, tag check of compare records | 7571 | 849 | 0 | yes |
| STRM | u_apb_stream_bridge | BUF | APB access to the DMA stream window | 1101 | 95 | 0 | yes |
| CHX | channels 4-7 | IP | hardware of the channels that this configuration does not have | - | - | - | yes |
| X_CORE | stages, channels, filters, pairs 4-7 | CHX | same functions as channels 0 to 3 | 23800 | 1846 | 0 | no: channels 4 to 7 do not exist in the analysed configuration (4 capture, 4 output): constants switch them off (m_vlsit_timer.sv:1569, 2021) and synthesis removes them; to be confirmed in the netlist (OI-04) |
| X_FIFO | u_capture_fifo 4-7 | CHX | same functions as channels 0 to 3 | 17376 | 792 | 0 | no: channels 4 to 7 do not exist in the analysed configuration (4 capture, 4 output): constants switch them off (m_vlsit_timer.sv:1569, 2021) and synthesis removes them; to be confirmed in the netlist (OI-04) |
| CKTREE | clock and reset distribution | IP | buffers that the layout tool adds; not visible in the RTL | 2358 | 0 | 0 | yes |
| LS1_CP | u_dcls_core copy | IP | second copy of the timing core and of the raw interrupt flags | 32962 | 2159 | 0 | yes |
| LS1_DLY | u_dcls_core input delay | IP | delays every input of the copy by 2 cycles | 9480 | 1580 | 0 | yes |
| LS1_CMP | u_dcls_core comparator | IP | delays the main outputs by 2 cycles and compares | 5120 | 640 | 0 | yes |
| CFG_EDC | u_csr_edc | IP | CRC-8 over each register word and its address, checked every cycle | 12000 | 560 | 0 | yes |
| REC_BIT | code bits of the records | BUF | 8 check bits next to each stored record | 2130 | 296 | 0 | yes |
| REC_GEN | u_rec_crc_gen | BUF | makes the code at the capture and at the APB stream port | 1600 | 25 | 0 | yes |
| REC_CHK | u_rec_crc_chk | BUF | checks the code at PRDATA and when a compare batch is applied | 1900 | 45 | 0 | yes |
| LS2_CP | u_dcls_ctrl copy | IP | second copy of APB decode, FIFO control, arbiter, DMA control and stream bridge | 26954 | 399 | 0 | yes |
| LS2_DLY | u_dcls_ctrl input delay | IP | delays every input of the copy by 2 cycles | 1560 | 260 | 0 | yes |
| LS2_CMP | u_dcls_ctrl comparator | IP | delays the main outputs by 2 cycles and compares | 4480 | 560 | 0 | yes |
| WDT | u_wdt | IP | limits the time of an APB access and of a DMA handshake | 1300 | 105 | 0 | yes |
| BUSEDC | u_bus_edc | IP | holds each request and checks its codes, sends the code of the read data | 3500 | 105 | 0 | yes |
| SYNC2 | u_capture_sync_dup | IP | second synchronisers and compare with a 2-cycle tolerance | 500 | 40 | 0 | yes |
| FAULT | u_fault | IP | latches the alarms, dual-rail output, observation outputs for clock and reset | 900 | 70 | 0 | yes |
| ERRINJ | u_err_inj | IP | key, one-shot error injection for each checker, armed status | 650 | 60 | 0 | yes |
| SAFE | u_safe_out | IP | drives each timer pin to its safe level after an alarm | 250 | 16 | 0 | yes |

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
| AOU-09 | Software | open | The software reads back each configuration register before it starts the timer and after each change. It reads every capture queue in use at least every 5 ms and compares the number of records with the expected number, so that the sequence check of SM-03 sees a lost record in time. |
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
| TSR-04 | Target 2: the APB decode and the buffer control shall run in lockstep. | D | FSR-01, FSR-02, FSR-04 | - | - |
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
| HSR-02 | Synchronisers shall stay outside each lockstep. Both copies shall use the one synchronised value. The copy shall have its own reset synchroniser output, released 2 cycles later. | D | TSR-01, TSR-04 | SM-01, SM-04 | CDC and RDC check, review |
| HSR-03 | SM-01 shall compare the timer pins behind u_safe_out, the capture timestamps, the PWM input results, the count read value, the raw interrupt flags and o_irq_timer. | D | TSR-01 | SM-01 | fault injection and directed test |
| HSR-04 | SM-02 shall make the code from the checked write data and the register address, and check it behind the register outputs every cycle. The check of each register shall use the fixed address of that register. | D | TSR-02 | SM-02 | fault injection and directed test |
| HSR-05 | SM-03 shall make the code at the capture or at the APB stream port and check it at PRDATA or when the batch is applied. The sequence count shall be kept on both sides and not be sent. | D | TSR-03 | SM-03 | fault injection and directed test |
| HSR-06 | SM-05 shall end an APB access or report a DMA handshake after a programmed limit of 5 ms at most. Each DMA group shall have its own counter. | D | TSR-05 | SM-05 | fault injection and directed test |
| HSR-07 | SM-06 shall hold address and write data in flops and check them there before the access reaches a register or a record. The read code shall come from the code stored with the register or record, not from PRDATA, and its selection shall be separate from the read mux (targets 1 and 2). | D | TSR-10 | SM-06 | fault injection and directed test |
| HSR-08 | Each capture pin shall have two synchronisers. A difference longer than 2 cycles shall raise an alarm (target 2). | D | TSR-03, TSR-04 | SM-07 | fault injection and directed test |
| HSR-09 | SM-08 shall latch each alarm, drive o_safety_alarm_p/n with opposite levels, and set each pin to its safe level within 10 cycles. | D | TSR-06 | SM-08 | fault injection and directed test |
| HSR-10 | The safe level of each pin shall be a register with a code, separate from the idle level of the channel. | D | TSR-06 | SM-08, SM-02 | fault injection and directed test |
| HSR-11 | Software shall be able to inject one error before the detector of each mechanism and to read its alarm back. The injection shall be one shot, need a key, be refused while the timer or DMA runs, and never change a functional value. | D | TSR-07 | SM-08 | fault injection and directed test |
| HSR-12 | EXTERNAL, SoC: monitor i_clk_timer and the clock observation output for stop and wrong frequency with an independent reference. Alarm within 1 ms. | D | TSR-08 | SM-09 | SoC integration review and SoC level test |
| HSR-13 | EXTERNAL, SoC: monitor both reset inputs and the two synchronised resets that the IP shall bring out. Alarm within 1 ms. | D | TSR-08 | SM-10 | SoC integration review and SoC level test |
| HSR-14 | EXTERNAL, SoC: run LBIST on the IP at each power-up before the first access. | D | TSR-07 | SM-11 | SoC integration review and SoC level test |
| HSR-15 | With PARA_ASIL_TARGET 0 the IP shall behave cycle for cycle like the present RTL. | D | TSR-09 | IP | regression and equivalence check |
| HSR-16 | For PARA_ASIL_TARGET 1 or 2 the IP shall bring out a divided clock taken at the end of the clock trunk and both synchronised resets. | D | TSR-08 | FAULT | directed test and layout review |

## 6. Safety mechanisms

### Lockstep rules

| Lockstep | Clock | Logic inside | Outside, protected by |
|---|---|---|---|
| SM-01 | `i_clk_timer` | counter, prescaler, timing stages, channels, filter logic, PWM input, raw interrupt flags, event logic of the top | capture and halt synchronisers, reset synchronisers |
| SM-04 | `i_clk_timer` | APB decode, FIFO control, arbiter, DMA control, stream bridge | storage (SM-03), registers (SM-02), read mux (SM-06), idle toggle synchronisers |

1. One clock domain, no synchroniser inside, and only inputs and outputs of that domain.
2. The main copy gets its inputs directly and drives the function without delay.
3. The second copy gets every input 2 cycles later.
4. The comparator delays the main outputs by 2 cycles, so both sides show the same cycle.
5. The reset of the second copy is released 2 cycles later, and the compare starts after that.
6. The timer pins are compared behind `u_safe_out`. That compare is masked while an alarm holds the pins at their safe level.

With `PARA_ASYNC` 1 the two clocks are different, and these lockstep regions are not valid (AOU-02).

### Start-up test by software

1. Tell the SoC fault manager that a test starts, stop the timer and check that no alarm is active.
2. Write the key, set one bit of `tmr_err_inj.sel` with its `idx`, and make the access that uses the checker.
3. Read the alarm status, both alarm rails and the pin levels within the sum of FDTI and FRTI.
4. Clear the status, run a good access, and repeat for the next checker and each group of compared signals.
5. Lock the injection again. A missing alarm means that the checker is lost.

Section 18.4 of the specification gives the details for each checker. The registers are in CSR workbook v0.21, not yet in the RTL (OI-02). SM-09, SM-10 and SM-11 are external; see section 2.

| ID | Name | Type | Principle | Alarm | DC RF | DC latent | FDTI + FRTI (ms) | FTTI (ms) | Coverage basis | Confidence |
|---|---|---|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | hardware redundancy | Second copy of the timing core, all in i_clk_timer. Its inputs are 2 cycles late; the main outputs are delayed by 2 cycles only for the compare. The timer pins are compared behind u_safe_out. | alm_dcls_core, pins at safe level | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, hardware redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-02 | Register EDC | information redundancy | CRC-8 over each register word and its address, made from the checked request with a write selection of its own, and checked every cycle against the fixed address of the register. | alm_cfg_edc, pins at safe level | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, information redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-03 | Record CRC with sequence | information redundancy | CRC-8 over each capture or compare record, its tag and a sequence count that both sides keep. Capture records are checked at PRDATA, compare records when they are applied. | alm_rec_crc, PSLVERR or batch refused | 99.00 % | 99.00 % | 5.01 | 10 | ISO 26262-5 Annex D, information redundancy: high; the count finds lost, repeated and swapped records; a detected fault latches an alarm, so it is not latent | literature |
| SM-04 | Control lockstep (DCLS) | hardware redundancy | Second copy of the APB decode, FIFO control, arbiter, DMA control and stream bridge, all in i_clk_timer, with the same 2 cycle offset. Storage, read mux and synchronisers stay outside. | alm_dcls_ctrl, PSLVERR | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, hardware redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-05 | APB and DMA watchdog | temporal monitoring | Ends an APB access and reports a DMA handshake that exceed a programmed time, 5 ms at most. | alm_wdt, PSLVERR | 90.00 % | 90.00 % | 5.1 | 10 | ISO 26262-5 Annex D, time monitoring: medium; a detected fault latches an alarm, so it is not latent | literature |
| SM-06 | APB bus EDC | information redundancy | Codes on address, write data and read data. Each request is held in flops and checked there, before the CSR or the stream port sees it; the write decode after them is not covered by SM-06. The read code is taken from the source and checked by the bus manager (AOU-13). | alm_bus_edc, PSLVERR | 99.00 % | 99.00 % | 0.011 | 10 | ISO 26262-5 Annex D, information redundancy: high; a detected fault latches an alarm, so it is not latent | literature |
| SM-07 | Duplicate capture synchroniser | hardware redundancy | Second synchroniser on each capture pin. Levels that differ for more than 2 cycles raise an alarm. | alm_capture | 90.00 % | 90.00 % | 0.011 | 10 | ISO 26262-5 Annex D, hardware redundancy: high, taken as medium because a difference of up to 2 cycles is tolerated; a detected fault latches an alarm, so it is not latent | literature |
| SM-08 | Alarm collector, safe outputs | self-test | Latches every alarm, drives a dual-rail output and the safe pin levels, and lets software inject one error into each checker at start-up. | o_safety_alarm_p/n, pins at safe level | 0.00 % | 90.00 % | 51 | n/a | one injection for each checker, alarm and pin | assumed |
| SM-09 | External clock monitor (at integration, AOU-04) | monitoring (external) | EXTERNAL: built by the SoC integrator, not part of this IP. Checks i_clk_timer and the clock observation output of the IP for stop and frequency against an independent clock (AOU-04). | SoC clock alarm, not through the IP | 90.00 % | 90.00 % | 2 | 10 | ISO 26262-5 Annex D, clock monitoring: medium; a detected fault latches an alarm, so it is not latent | literature |
| SM-10 | External reset monitor (at integration, AOU-05) | monitoring (external) | EXTERNAL: built by the SoC integrator, not part of this IP. Checks the reset inputs and the two synchronised resets that the IP brings out (AOU-05). | SoC reset alarm, not through the IP | 90.00 % | 90.00 % | 2 | 10 | ISO 26262-5 Annex D, reset monitoring: medium; a detected fault latches an alarm, so it is not latent | literature |
| SM-11 | External start-up LBIST (at integration, AOU-06) | self-test (external) | EXTERNAL: built by the SoC integrator, not part of this IP. Logic self-test of the IP at each power-up before the first access (AOU-06). | SoC self-test result | 0.00 % | 90.00 % | 101 | n/a | stuck-at coverage target of the test insertion | assumed |

> **Note:** Mechanisms under `At integration` are implemented outside this element, by the integrator, and are credited in the metrics, score and verdict. The credit is valid only when the integrator fulfils the named Assumption of Use; `Element alone` shows the result without it. Their hardware, failure rate and area are not in this FMEDA.

| ID | Mechanism at integration | Assumption of Use | Text |
|---|---|---|---|
| SM-09 | External clock monitor | AOU-04 | The IP has no clock monitor. The SoC monitors i_clk_timer and the clock observation output of the IP for stop and for a frequency outside the allowed range. The reference clock is independent. The alarm is raised within 1 ms and goes straight to the SoC fault manager, never through the IP. It covers at least 90 % of the clock faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| SM-10 | External reset monitor | AOU-05 | The IP has no reset monitor. The SoC monitors i_rst_n_apb, i_rst_n_timer and the two synchronised resets that the IP brings out when PARA_ASIL_TARGET is 1 or 2. A reset that is active without a request, or stays inactive after a request, raises an alarm within 1 ms that does not pass through the IP. It covers at least 90 % of the reset faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. |
| SM-11 | External start-up LBIST | AOU-06 | The SoC runs LBIST on the IP at each power-up before the first access, with a stuck-at coverage of at least 90 % and within 100 ms. The software then injects one error into each checker and reads the alarm back (HSR-11). |

### Error injection for software tests in silicon

Software uses these controls on the real chip to prove that each mechanism still detects an error and that its alarm arrives. Scope `detector`: the error enters before the check. Scope `alarm`: only the alarm is forced, so the detector stays untested.

| ID | Mechanism | State | Scope | Software control | Injected error | Expected reaction | Return to normal | Guard against unintended use | Hardware, evidence or reason |
|---|---|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | planned | detector | tmr_err_inj.sel: dcls_core with idx = group | inverts one comparator input of the chosen signal group | alm_dcls_core, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | XOR in the u_dcls_core comparator; controls in u_err_inj |
| SM-02 | Register EDC | planned | detector | tmr_err_inj.sel: cfg_edc with idx = register | inverts one code bit of the chosen register word at the check | alm_cfg_edc, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | XOR in u_csr_edc; controls in u_err_inj |
| SM-03 | Record CRC with sequence | planned | detector | tmr_err_inj.sel: rec_cap, rec_cmp | gives the free checker one test record of zeros with a wrong code bit; no edge and no DMA transfer is needed | alm_rec_crc, PSLVERR or batch refused and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | test input of u_rec_crc_chk; controls in u_err_inj |
| SM-04 | Control lockstep (DCLS) | planned | detector | tmr_err_inj.sel: dcls_ctrl with idx = group | inverts one comparator input of the chosen signal group | alm_dcls_ctrl, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | XOR in the u_dcls_ctrl comparator; controls in u_err_inj |
| SM-05 | APB and DMA watchdog | planned | detector | tmr_err_inj.sel: wdt_apb, wdt_dma | lets the next APB access start with an expired limit, or shows the counter of one DMA group an open handshake close to its limit | alm_wdt, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | mux in u_wdt; controls in u_err_inj |
| SM-06 | APB bus EDC | planned | detector | tmr_err_inj.sel: bus_edc with idx = address, write data or read data | inverts one bit of the received code, or one bit of the read code; the error of the read code is reported by the bus manager only | alm_bus_edc, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | XOR in u_bus_edc; controls in u_err_inj |
| SM-07 | Duplicate capture synchroniser | planned | detector | tmr_err_inj.sel: capture with idx = pin | inverts one of the two synchronised levels at the compare | alm_capture and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | XOR in u_capture_sync_dup; controls in u_err_inj |
| SM-08 | Alarm collector, safe outputs | planned | detector | tmr_err_inj.sel: all fields, one after the other | an error at each checker, so that each alarm input, both rails and the safe pin levels are seen | o_safety_alarm_p/n, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; tmr_err_inj_sts.armed is visible; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) | u_err_inj; controls in u_err_inj |
| SM-09 | External clock monitor | by the integrator | - | - | - | SoC clock alarm, not through the IP | - | - | AOU-04 |
| SM-10 | External reset monitor | by the integrator | - | - | - | SoC reset alarm, not through the IP | - | - | AOU-05 |
| SM-11 | External start-up LBIST | by the integrator | - | - | - | SoC self-test result | - | - | AOU-06 |

Software test sequence, for each row: bring the element into the state that the guard requires, clear the status, activate the control, wait for the expected reaction within FDTI + FRTI, then return to normal and check that no alarm is left. A missing reaction is a failure of the mechanism.

| ID | Activate | Check | Return to normal |
|---|---|---|---|
| SM-01 | tmr_err_inj.sel: dcls_core with idx = group | alm_dcls_core, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-02 | tmr_err_inj.sel: cfg_edc with idx = register | alm_cfg_edc, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-03 | tmr_err_inj.sel: rec_cap, rec_cmp | alm_rec_crc, PSLVERR or batch refused and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-04 | tmr_err_inj.sel: dcls_ctrl with idx = group | alm_dcls_ctrl, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-05 | tmr_err_inj.sel: wdt_apb, wdt_dma | alm_wdt, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-06 | tmr_err_inj.sel: bus_edc with idx = address, write data or read data | alm_bus_edc, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-07 | tmr_err_inj.sel: capture with idx = pin | alm_capture and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |
| SM-08 | tmr_err_inj.sel: all fields, one after the other | o_safety_alarm_p/n, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access |

### Mechanisms found in the RTL

| ID | Name | State in the RTL | Evidence | Note |
|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | absent | - |  |
| SM-02 | Register EDC | absent | - |  |
| SM-03 | Record CRC with sequence | absent | - |  |
| SM-04 | Control lockstep (DCLS) | absent | - |  |
| SM-05 | APB and DMA watchdog | absent | - |  |
| SM-06 | APB bus EDC | absent | - |  |
| SM-07 | Duplicate capture synchroniser | absent | - |  |
| SM-08 | Alarm collector, safe outputs | absent | - |  |
| SM-09 | External clock monitor | external | - |  |
| SM-10 | External reset monitor | external | - |  |
| SM-11 | External start-up LBIST | external | - |  |

### Answers to the findings of the RTL scan

| ID | Answer |
|---|---|
| RF-001 | The equality match is a function, not a mechanism, so there is no detector to inject into; its faults are covered by SM-01. |
| RF-002 | The timing stage is a function, not a mechanism; its faults are covered by SM-01. |

### Answers to the mechanism candidates of the RTL scan

| ID | Answer |
|---|---|
| SC-001 | Normal function, no mechanism: equality match of the counter, prescaler and one-pulse; no alarm. |
| SC-002 | Normal function, no mechanism: pending and active timing values; the name contains timing, not a time limit. |
| SC-003 | tmr_irq_inj0/1 sets raw interrupt flags only and tests no detector, so it is not the error injection of a mechanism; see REC-05. |
| SC-004 | The register prefix TMR means timer; there is no voter. |
| SC-005 | Normal function, no mechanism: capture timeout of the timed signal, not of the IP. |
| SC-006 | Normal function, no mechanism: output compare of a channel; it does not compare redundant logic. |
| SC-007 | Wires of tmr_irq_inj0/1, see SC-003 and REC-05. |
| SC-008 | Normal function, no mechanism: shadow means the pending period and prescaler value; the copies are not compared. |
| SC-009 | The register prefix TMR means timer; there is no voter. |
| SC-010 | Normal function, no mechanism: enable bits of the capture timeout. |
| SC-011 | Normal function, no mechanism: output compare of the channel. |
| SC-012 | Normal function, no mechanism: capture timeout of the channel. |
| SC-013 | Normal function, no mechanism: pending period and prescaler value; the copies are not compared. |
| SC-014 | Compare here means the compare stream. The tag check and the burst length check (dperr) see illegal tags only; they are not credited, and SM-03 replaces them. |

### Protection of each block (CFG-3)

| Block | State | Protected by | Failure modes without a mechanism |
|---|---|---|---|
| m_vlsit_timer/own logic of m_vlsit_timer | covered | SM-01, SM-03, SM-04 | - |
| m_vlsit_timer/u_apb_rst_sync, u_timer_rst_sync | covered | SM-01, SM-10 | - |
| m_vlsit_timer/u_dbg_halt_sync | covered | - | - |
| m_vlsit_timer/u_timer_csr | covered | SM-01, SM-02, SM-03, SM-04, SM-05, SM-06 | - |
| m_vlsit_timer/timing core/u_timer_counter | covered | SM-01 | - |
| m_vlsit_timer/timing core/u_period_stage | covered | SM-01 | - |
| m_vlsit_timer/timing core/u_cmp / timeout / width stages 0-3 | covered | SM-01 | - |
| m_vlsit_timer/timing core/u_channel 0-3 | covered | SM-01 | - |
| m_vlsit_timer/timing core/input filter logic 0-3 | covered | SM-01 | - |
| m_vlsit_timer/timing core/u_pwm_input 0-1 | covered | SM-01 | - |
| m_vlsit_timer/capture synchronisers 0-3 | covered | SM-07 | - |
| m_vlsit_timer/capture and DMA buffers/u_capture_fifo 0-3 control | covered | SM-03, SM-04 | - |
| m_vlsit_timer/capture and DMA buffers/u_capture_fifo 0-3 storage | covered | SM-03 | - |
| m_vlsit_timer/capture and DMA buffers/u_arb_search_hold / move | covered | SM-03, SM-04 | - |
| m_vlsit_timer/capture and DMA buffers/u_capture_dma_queue control | covered | SM-03, SM-04, SM-05 | - |
| m_vlsit_timer/capture and DMA buffers/u_capture_dma_queue storage | covered | SM-03 | - |
| m_vlsit_timer/capture and DMA buffers/u_timer_dma | covered | SM-03, SM-04, SM-05 | - |
| m_vlsit_timer/capture and DMA buffers/u_apb_stream_bridge | covered | SM-03, SM-04, SM-05 | - |
| m_vlsit_timer/channels 4-7/stages, channels, filters, pairs 4-7 | not safety related | - | - |
| m_vlsit_timer/channels 4-7/u_capture_fifo 4-7 | not safety related | - | - |
| m_vlsit_timer/clock and reset distribution | covered | SM-01, SM-02, SM-03, SM-09, SM-10 | - |
| m_vlsit_timer/u_dcls_core copy | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_core input delay | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_core comparator | safety mechanism | - | - |
| m_vlsit_timer/u_csr_edc | safety mechanism | - | - |
| m_vlsit_timer/capture and DMA buffers/code bits of the records | safety mechanism | - | - |
| m_vlsit_timer/capture and DMA buffers/u_rec_crc_gen | safety mechanism | - | - |
| m_vlsit_timer/capture and DMA buffers/u_rec_crc_chk | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_ctrl copy | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_ctrl input delay | safety mechanism | - | - |
| m_vlsit_timer/u_dcls_ctrl comparator | safety mechanism | - | - |
| m_vlsit_timer/u_wdt | safety mechanism | - | - |
| m_vlsit_timer/u_bus_edc | safety mechanism | - | - |
| m_vlsit_timer/u_capture_sync_dup | safety mechanism | - | - |
| m_vlsit_timer/u_fault | safety mechanism | - | - |
| m_vlsit_timer/u_err_inj | safety mechanism | - | - |
| m_vlsit_timer/u_safe_out | safety mechanism | - | - |

### Protection of each data route (CFG-3)

**R1 Compare value from register to pin**

| From | To | Protected by | Note |
|---|---|---|---|
| APB manager and DMA controller | u_timer_csr | SM-06 |  |
| u_timer_csr | u_cmp / timeout / width stages 0-3 | SM-02 |  |
| u_cmp / timeout / width stages 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_safe_out | SM-01 |  |
| u_safe_out | Loads on the timer pins | UNPROTECTED | outside the IP: pads, board and load; feedback by the SoC (AOU-03) |

**R2 Period to pin**

| From | To | Protected by | Note |
|---|---|---|---|
| APB manager and DMA controller | u_timer_csr | SM-06 |  |
| u_timer_csr | u_period_stage | SM-02 |  |
| u_period_stage | u_timer_counter | SM-01 |  |
| u_timer_counter | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_safe_out | SM-01 |  |
| u_safe_out | Loads on the timer pins | UNPROTECTED | outside the IP: pads, board and load; feedback by the SoC (AOU-03) |

**R3 Compare record by DMA to pin**

| From | To | Protected by | Note |
|---|---|---|---|
| APB manager and DMA controller | u_apb_stream_bridge | SM-06 |  |
| u_apb_stream_bridge | u_timer_dma | SM-03 |  |
| u_timer_dma | own logic of m_vlsit_timer | SM-03 |  |
| own logic of m_vlsit_timer | u_cmp / timeout / width stages 0-3 | SM-01 |  |
| u_cmp / timeout / width stages 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_safe_out | SM-01 |  |
| u_safe_out | Loads on the timer pins | UNPROTECTED | outside the IP: pads, board and load; feedback by the SoC (AOU-03) |

**R4 Capture record read by software**

| From | To | Protected by | Note |
|---|---|---|---|
| External signal sources | capture synchronisers 0-3 | UNPROTECTED | outside the IP: signal source, board and pads (AOU-03) |
| capture synchronisers 0-3 | input filter logic 0-3 | SM-07 |  |
| input filter logic 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_capture_fifo 0-3 storage | SM-01 |  |
| u_capture_fifo 0-3 storage | u_timer_csr | SM-03 |  |
| u_timer_csr | APB manager and DMA controller | SM-06 |  |

**R5 Capture record read by DMA**

| From | To | Protected by | Note |
|---|---|---|---|
| External signal sources | capture synchronisers 0-3 | UNPROTECTED | outside the IP: signal source, board and pads (AOU-03) |
| capture synchronisers 0-3 | input filter logic 0-3 | SM-07 |  |
| input filter logic 0-3 | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_capture_fifo 0-3 storage | SM-01 |  |
| u_capture_fifo 0-3 storage | own logic of m_vlsit_timer | SM-03 |  |
| own logic of m_vlsit_timer | u_capture_dma_queue storage | SM-03 |  |
| u_capture_dma_queue storage | u_timer_dma | SM-03 |  |
| u_timer_dma | u_apb_stream_bridge | SM-03 |  |
| u_apb_stream_bridge | APB manager and DMA controller | SM-06 |  |

**R6 PWM input result**

| From | To | Protected by | Note |
|---|---|---|---|
| External signal sources | capture synchronisers 0-3 | UNPROTECTED | outside the IP: signal source, board and pads (AOU-03) |
| capture synchronisers 0-3 | input filter logic 0-3 | SM-07 |  |
| input filter logic 0-3 | u_pwm_input 0-1 | SM-01 |  |
| u_pwm_input 0-1 | u_timer_csr | SM-01 |  |
| u_timer_csr | APB manager and DMA controller | SM-06 |  |

**R7 Event to interrupt**

| From | To | Protected by | Note |
|---|---|---|---|
| u_timer_counter | u_channel 0-3 | SM-01 |  |
| u_channel 0-3 | u_timer_csr | SM-01 |  |
| u_timer_csr | own logic of m_vlsit_timer | SM-01 |  |
| own logic of m_vlsit_timer | APB manager and DMA controller | UNPROTECTED | interrupt wire outside the IP; software supervises the period of the interrupt (AOU-10) |

## 7. Dependent failure analysis

| ID | Initiator | Elements | Coupling mechanism | Measure | Residual |
|---|---|---|---|---|---|
| DFI-01 | Common clock | SM-01, SM-04, SM-07 | one clock for main and copy | copy runs 2 cycles late; external clock monitor SM-09 (AOU-04) | low with SM-09, open without it |
| DFI-02 | Common reset | SM-01, SM-04 | both copies start from the same reset inputs | separate reset synchroniser for the copy, released 2 cycles later; external reset monitor SM-10 (AOU-05) | low with SM-10, open without it |
| DFI-03 | Common supply and temperature | SM-01, SM-04, SM-07 | one supply domain | 2 cycle offset; supply and temperature monitor in the SoC (AOU-07) | to be confirmed by the integrator |
| DFI-04 | Placement | both copies of SM-01 and SM-04; both synchronisers of SM-07 | adjacent cells, shared routing | separate regions in the floorplan | to be verified in layout |
| DFI-05 | Shared input value | SM-01, SM-04 | both copies use the same register outputs and the same synchronised capture level | registers carry SM-02, records carry SM-03, the capture level is compared by SM-07 for ASIL D | in the ASIL B set the synchroniser is a single point; it is counted as uncovered |
| DFI-06 | Shared address decode | SM-02 and the register bank | a wrong decode writes a good word to another register | SM-02: the code holds the register address (REC-12). SM-04 for ASIL D. SM-06 checks before the decode and does not see it | a lost write is counted as uncovered for ASIL B; software reads the register back (AOU-09), not credited |
| DFI-07 | Synthesis | SM-01, SM-04, SM-02, SM-03, SM-07 | the tool can merge equal flops | keep constraints and a netlist check | to be verified after synthesis |
| DFI-08 | Shared alarm collector | all checkers, u_fault | one collector for all alarms | dual-rail output, start-up injection SM-08; PSLVERR is a second path for SM-03 to SM-06 | low |
| DFI-09 | Safe output stage | u_safe_out, SM-01 | one mux in series with each pin | SM-01 compares behind the mux | a stuck mux gives an alarm but can keep the pin wrong; the SoC removes the load (AOU-11) |
| DFI-10 | Systematic fault | both copies of SM-01 and SM-04 | same RTL and same tool | development process and regression; not covered by lockstep | outside this analysis |

## 8. FMEDA results

### Why SM-06 is in the ASIL B set

SM-06 was added in version 0.2, when the set without it (CFG-2) reached 89.5 % and missed the limit of 90 %. **With REC-12 CFG-2 reaches 91.2 %, so SM-06 is no longer needed to pass the standard count.** It stays in the set for these reasons:

- The largest group without a mechanism in CFG-2 is the read mux of the registers, 3.8 % of the permanent rate. Only SM-06 covers it.
- With the strict count CFG-2 has 83.2 %, CFG-2A 90.4 %.
- REC-12 needs a checked request in front of the CSR, and that check is part of SM-06.

Two larger groups stay without a mechanism in CFG-2A: the flags of the capture FIFOs (2.7 %) and lost register writes (1.4 %). CFG-3 covers both with SM-04.

### Sensitivity of the result

SPFM, permanent / transient. Bold values miss the limit of the target of that column.

| Check | CFG-2, limit 90 % | CFG-2A, limit 90 % | CFG-3, limit 99 % |
|---|---|---|---|
| As counted by the method | 91.24 % / 99.17 % | 95.06 % / 99.36 % | 99.54 % / 99.78 % |
| Without the hardware of the mechanisms | **86.01 %** / 98.44 % | 91.97 % / 98.80 % | 99.13 % / 99.55 % |
| Without the unused registers | 90.22 % / 99.06 % | 94.50 % / 99.28 % | 99.50 % / 99.75 % |
| Strict: without both | **83.23 %** / 98.01 % | 90.38 % / 98.47 % | **98.96 %** / 99.43 % |
| Every coverage capped at 99 % | 91.24 % / 98.98 % | 95.06 % / 99.17 % | 99.54 % / 99.61 % |
| Lockstep coverage 97 % in place of 99 % | 90.86 % / 98.81 % | 94.69 % / 99.00 % | 99.14 % / 99.45 % |
| Lockstep coverage 95 % in place of 99 % | 90.48 % / 98.45 % | 94.32 % / 98.65 % | **98.74 %** / 99.12 % |
| No check of the read codes in the bus manager | 91.24 % / 99.17 % | 91.40 % / 99.17 % | **96.44 %** / 99.61 % |
| Same, strict count | **83.23 %** / 98.01 % | **83.23 %** / 98.01 % | **91.81 %** / **98.97 %** |

The hardware of the mechanisms has no single-point faults and the unused registers have only safe faults. Both are in the total, as the method allows, and both raise the SPFM (OI-06). With the strict count CFG-2A passes by less than 0.4 points and CFG-3 misses its limit by less than 0.1 point. The strict pass of CFG-2A needs a wrong-register part of at least about 43 % of the write decode faults; 50 % is assumed. The standard count passes for every split.

The read check of SM-06 is in the bus manager. Without it CFG-3 fails, and CFG-2A keeps 91.4 % by the standard count but fails the strict count with 83.2 % (AOU-13).

Failure rates ten times higher do not change the SPFM; the PMHF stays below its limit (0.56 FIT against 10 FIT for CFG-2A, 0.16 FIT against 1 FIT for CFG-3).

Limits for ASIL D: SPFM >= 99 %, LFM >= 90 %, PMHF < 1 FIT (10 % share of the item target).

Selected configuration, failure modes ranked by residual failure rate:

| Row | Block | Type | Failure mode | Lambda (FIT) | DC RF | Residual (FIT) |
|---|---|---|---|---|---|---|
| FM-045 | STG | transient | Pending value or valid wrong | 0.21528 | 99.00 % | 0.002153 |
| FM-047 | STG | transient | Active value wrong | 0.19872 | 99.00 % | 0.001987 |
| FM-051 | CHAN | transient | Pulse missing, extra or wrong length | 0.19720 | 99.00 % | 0.001972 |
| FM-053 | CHAN | transient | Event lost, late or false | 0.13600 | 99.00 % | 0.001360 |
| FM-057 | PWMIN | transient | Period or width wrong | 0.12825 | 99.00 % | 0.001283 |
| FM-063 | CF_CTL | transient | Record lost, repeated or overwritten | 0.04620 | 99.00 % | 0.000462 |
| FM-078 | DMA | transient | Stored bit wrong | 0.40115 | 99.90 % | 0.000401 |
| FM-061 | CAPSYNC | transient | Synchronised level stuck or wrong | 0.00400 | 90.00 % | 0.000400 |
| FM-130 | BUSEDC | transient | Wrong address, data or control held | 0.03675 | 99.00 % | 0.000368 |
| FM-037 | CNT | transient | Count wrong, stopped or beyond the period | 0.03300 | 99.00 % | 0.000330 |
| FM-067 | CF_MEM | transient | Stored bit wrong | 0.33000 | 99.90 % | 0.000330 |
| FM-004 | TOP | transient | Count read wrong | 0.03248 | 99.00 % | 0.000325 |
| FM-019 | CSR | transient | Register bit wrong | 0.30267 | 99.90 % | 0.000303 |
| FM-055 | FILT | transient | Edge lost, false or late | 0.03000 | 99.00 % | 0.000300 |
| FM-029 | CSR | transient | Wrong address or data held | 0.02583 | 99.00 % | 0.000258 |

The complete tables are in the workbook.

## 9. Safety score of each configuration

CFG-2A is `PARA_ASIL_TARGET` 1 and CFG-3 is `PARA_ASIL_TARGET` 2. CFG-2 is the earlier ASIL B set without SM-06 and is kept for comparison only. **The verdict column of this table uses the limits of ASIL D for every row.**

The column `Area` compares with the whole RTL, including channels 4 to 7. Compared with the logic in use, the added area is 60 % for CFG-2, 63 % for CFG-2A and 92 % for CFG-3. The area limit of 35 % is an assumption and not a gate.

| Config | Name | SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Area | Score | Verdict | Failed gates | Worst row | At integration | Element alone |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| CFG-0 | RTL as built, no mechanism | 16.57 % | 21.58 % | 100.00 % | 2.6562 | 0.00 % | 41.7 | FAIL (estimate) | SPFM permanent, SPFM transient, PMHF | FM-078 | - | same |
| CFG-1 | RTL as built with SoC part | 16.80 % | 21.63 % | 99.86 % | 2.6539 | 0.00 % | 51.7 | FAIL (estimate) | SPFM permanent, SPFM transient, PMHF | FM-078 | SM-09, SM-10, SM-11 | FAIL (estimate), 41.7 |
| CFG-2 | earlier ASIL B set, without SM-06 | 91.24 % | 99.17 % | 95.22 % | 0.0808 | 43.91 % | 71.4 | FAIL (estimate) | SPFM permanent | FM-065 | SM-09, SM-10, SM-11 | FAIL (estimate), 71.3 |
| CFG-2A | ASIL B set | 95.06 % | 99.36 % | 95.29 % | 0.0563 | 46.17 % | 73.7 | FAIL (estimate) | SPFM permanent | FM-065 | SM-09, SM-10, SM-11 | FAIL (estimate), 73.5 |
| CFG-3 | ASIL D set | 99.54 % | 99.78 % | 94.77 % | 0.0163 | 67.71 % | 95.2 | PASS (estimate) | - | FM-045 | SM-09, SM-10, SM-11 | PASS (estimate), 95.2 |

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

## 10. Verification and fault injection plan

Nothing in this plan has been run. The mechanisms do not exist in the RTL yet.

| ID | Target | Fault model | Mechanism | Pass criterion |
|---|---|---|---|---|
| FI-01 | all flops and gates of the timing core | bit flip and stuck-at | SM-01 | measured coverage not below 99 %, pins at the safe level within 10 cycles |
| FI-02 | register and code bits | bit flip and stuck-at | SM-02 | alarm for each single and double error |
| FI-03 | record storage, pointers, read select, burst buffers | bit flip and stuck-at | SM-03 | no wrong record without PSLVERR or alarm |
| FI-04 | APB decode, FIFO, arbiter and DMA control | bit flip and stuck-at | SM-04 | measured coverage not below 99 % |
| FI-05 | PREADY, DMA request and acknowledge | stuck-at | SM-05 | alarm at the programmed limit |
| FI-06 | address, write data, read mux | bit flip and stuck-at | SM-06 | alarm for each single error |
| FI-07 | capture synchronisers | stuck-at and random delay of one cycle | SM-07 | alarm for stuck-at, no alarm for the delay |
| FI-08 | each bit of tmr_err_inj.sel and each idx | software test | SM-08 | each alarm bit, both rails and each safe pin level seen |

## 11. Open issues

| ID | Issue | Owner | Impact |
|---|---|---|---|
| OI-01 | All failure rates are placeholders, and the coverages come from literature or argument. | foundry contact, safety manager | the verdict is an estimate and not sign-off evidence |
| OI-02 | Specification v0.23 and CSR workbook v0.21 define PARA_ASIL_TARGET, the ports and the registers. The RTL still implements v0.22. | designer | this result applies only after the RTL is written |
| OI-03 | None of SM-01 to SM-08 exists in the RTL. Their sizes are estimates. | designer | area, SPFM and LFM change after the RTL is written |
| OI-04 | Channels 4 to 7 are left out because constants switch them off. No synthesis has confirmed that they are removed. | designer | if they stay in the netlist, a fault there can set a raw interrupt flag |
| OI-05 | The clock and reset buffers are not in the RTL; their size is an estimate. | physical design | share of the failure rate that the external monitors cover |
| OI-06 | The SPFM counts the hardware of the mechanisms and the safe faults of unused registers in the total, as the method allows. Both raise the result. Section 8 gives the strict count. | safety manager | the assessor may ask for the stricter count |
| OI-07 | The input delay of SM-01 must hold back about 600 configuration bits by 2 cycles. | designer | about 9 500 gates; a smaller scheme is possible |
| OI-08 | The lockstep comparators and the code checks add logic to paths that already need 17 logic levels for 600 MHz. | designer | the main path must not get a compare or a mux other than u_safe_out; new timing estimate needed |
| OI-09 | The split of write decode faults into wrong register (50 %) and lost write (50 %) is an assumption. | designer | CFG-2A keeps its result for every split; its strict count needs at least about 43 % wrong register |

## 12. Improvement recommendations

The effect is that of the recommendation alone, added to CFG-0.

| ID | Priority | Finding | Change | Mechanisms | Blocks | Effect | Alternative | Verification | Status |
|---|---|---|---|---|---|---|---|---|---|
| REC-01 | must | The timing core has no redundancy. The terminal count is an equality match only (m_vlsit_timer_inc_match.sv), so an upset above PERIOD lets the counter run to the end of the 32-bit range, about 7.2 s at 600 MHz without prescaler. | Add SM-01: lockstep of the timing core, compared behind the safe output stage. | SM-01 | u_timer_counter, u_period_stage, u_cmp / timeout / width stages 0-3, u_channel 0-3, input filter logic 0-3, u_pwm_input 0-1, own logic of m_vlsit_timer | 2.6562 -> 1.5345 FIT, score 41.7 -> 44.6, area 30.58 % | An independent output monitor for each pin: smaller, but it does not see wrong timestamps, PWM input results or timeouts. | Flip each flop of the core; measure the coverage. CDC check that no path from another domain enters the lockstep. | accepted |
| REC-02 | must | No register carries a code. One upset changes the period, polarity or interrupt mask until software writes again. | Add SM-02: CRC-8 for each register word and its address, checked every cycle. | SM-02 | u_timer_csr | 2.6562 -> 2.2823 FIT, score 41.7 -> 40.9, area 7.71 % | Inverted shadow copy: same coverage, about 2000 flops in place of 560. | Flip each register and code bit; alarm in the next cycles. | accepted |
| REC-03 | must | Capture and compare records cross flop storage and burst buffers without a code. The error flags of the FIFO cores are open (w_unused_overflow, w_unused_underflow in m_vlsit_timer_capture_fifo.sv). | Add SM-03: CRC-8 with a sequence count from capture to PRDATA and from the stream port to the batch update. | SM-03 | u_capture_fifo 0-3 control, u_capture_fifo 0-3 storage, u_capture_dma_queue control, u_capture_dma_queue storage, u_timer_dma, u_apb_stream_bridge, u_arb_search_hold / move | 2.6562 -> 1.6035 FIT, score 41.7 -> 57.0, area 3.62 % | Parity for each byte: smaller, but misses a lost or repeated record. | Flip each storage, pointer and select bit; drop and repeat records. | accepted |
| REC-04 | must | Neither the APB stream access nor the DMA request has a time limit. A stuck acknowledge blocks the transfer for ever. | Add SM-05: watchdog for APB accesses and DMA handshakes, 5 ms at most. | SM-05 | u_apb_stream_bridge, u_timer_dma, u_timer_csr | 2.6562 -> 2.6304 FIT, score 41.7 -> 51.8, area 0.83 % | A bus watchdog in the SoC: covers the APB part only. | Hold back PREADY and the DMA acknowledge. | accepted |
| REC-05 | must | The IP has no alarm output, and nothing forces the pins to a safe level. tmr_irq_inj0/1 only sets the interrupt flags and tests no detector. | Add SM-08: alarm collector with two rails, safe pin levels, error injection with key and one-shot bits, and observation outputs for the clock and both resets. | SM-08 | u_fault, u_err_inj, u_safe_out | 2.6562 -> 2.6564 FIT, score 41.7 -> 41.7, area 1.15 % | Safe pin levels in the pad ring of the SoC; the alarm is still needed. | Inject one error into each checker; check both rails and each pin. | accepted |
| REC-06 | must | For ASIL D the decode, the FIFO control and the DMA control are single points. An illegal DMA state returns to idle without an indication (m_vlsit_timer_dma.sv). | Add SM-04: lockstep of the control logic for PARA_ASIL_TARGET 2. | SM-04 | u_timer_csr, u_capture_fifo 0-3 control, u_capture_dma_queue control, u_arb_search_hold / move, u_timer_dma, u_apb_stream_bridge, own logic of m_vlsit_timer | 2.6562 -> 2.4641 FIT, score 41.7 -> 37.4, area 21.21 % | Duplicated pointers and state codes: smaller, about 90 %. | Flip each flop and force each gate of the control logic. | accepted |
| REC-07 | must | Read data and write data are bare on the APB. A fault in the read mux gives a wrong count or PWM result without an indication. | Add SM-06 for PARA_ASIL_TARGET 1 and 2: codes on address, write data and read data, the read code taken from the source. | SM-06 | u_timer_csr | 2.6562 -> 2.6231 FIT, score 41.7 -> 51.8, area 2.25 % | Software reads each value twice: finds transients only. | Flip each bus bit and each select of the read mux. | accepted |
| REC-11 | must | The earlier ASIL B set (CFG-2) reached 89.5 % SPFM for permanent faults in version 0.2; the limit is 90 %. With REC-12 it reaches 91.2 %, but only 83.2 % by the strict count. The read mux has no mechanism in this set. | Add SM-06 to the set of PARA_ASIL_TARGET 1 (CFG-2A): 95.1 %, about 2 % more area. The bus manager then needs the codes for ASIL B too (AOU-13). | SM-06 | u_timer_csr | 2.6562 -> 2.6231 FIT, score 41.7 -> 51.8, area 2.25 % | Add SM-04: 96.3 %, about 21 % more area, no change at the bus manager. | Same as REC-07. | accepted |
| REC-08 | should | Each capture pin has one synchroniser, and both lockstep copies use its output. | Add SM-07 for PARA_ASIL_TARGET 2: second synchroniser with a tolerant compare, outside the lockstep. | SM-07 | capture synchronisers 0-3 | 2.6562 -> 2.6525 FIT, score 41.7 -> 51.7, area 0.32 % | The software compares two capture channels on the same signal. | Force one synchroniser; check that asynchronous edges give no false alarm. | accepted |
| REC-09 | should | The upper words of 25 timing values exist as registers although the 32-bit counter does not use them (800 flops), and the registers of channels 4 to 7 exist without their channels. | Remove these registers in the CSR generator when the parameters do not need them. | - | u_timer_csr | not visible in the metrics | Keep them; they are safe faults but cost area and code bits. | Regression with 32 and 64 bits, 4 and 8 channels. | proposed |
| REC-12 | should | In version 0.2 the write decode of the registers had no mechanism in CFG-2A (2.8 % of the permanent rate). A wrong decode writes the word and its valid code to another register. | Include the register address in the code of SM-02. The check of each register uses its own fixed address, so a word that was meant for another register raises alm_cfg_edc. A lost write is not credited (FM-128), although the separate write selection of the code store is expected to find most of them. | SM-02 | u_timer_csr | 2.6562 -> 2.2823 FIT, score 41.7 -> 40.9, area 7.71 % | Add SM-04 to the ASIL B set: also finds lost writes, about 21 % more area. | Force each write select; count the wrong and the lost writes separately. | accepted |
| REC-10 | could | The active value in u_period_stage is not connected; the counter holds the value that is used. | Remove the copy, or compare it with the counter as an extra check. | - | u_period_stage | not visible in the metrics | Leave it as it is. | Equivalence check. | proposed |

### Effect of further mechanisms

Start: CFG-0 RTL as built, no mechanism

| SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Area | Score | Failed gates |
|---|---|---|---|---|---|---|
| 16.57 % | 21.58 % | 100.00 % | 2.6562 | 0.00 % | 41.7 | SPFM permanent, SPFM transient, PMHF |

Each further mechanism alone:

| Add | Name | SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Area | Score | Failed gates |
|---|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | 62.27 % | 73.51 % | 52.47 % | 1.5345 | 30.58 % | 44.6 | SPFM permanent, SPFM transient, LFM, PMHF |
| SM-03 | Record CRC with sequence | 43.82 % | 55.85 % | 88.75 % | 1.6035 | 3.62 % | 57.0 | SPFM permanent, SPFM transient, LFM, PMHF |
| SM-02 | Register EDC | 34.92 % | 38.14 % | 72.49 % | 2.2823 | 7.71 % | 40.9 | SPFM permanent, SPFM transient, LFM, PMHF |
| SM-04 | Control lockstep (DCLS) | 53.00 % | 38.03 % | 57.41 % | 2.4641 | 21.21 % | 37.4 | SPFM permanent, SPFM transient, LFM, PMHF |
| SM-06 | APB bus EDC | 26.77 % | 23.33 % | 90.26 % | 2.6231 | 2.25 % | 51.8 | SPFM permanent, SPFM transient, PMHF |
| SM-05 | APB and DMA watchdog | 20.71 % | 23.44 % | 93.02 % | 2.6304 | 0.83 % | 51.8 | SPFM permanent, SPFM transient, PMHF |
| SM-07 | Duplicate capture synchroniser | 16.99 % | 22.19 % | 97.40 % | 2.6525 | 0.32 % | 51.7 | SPFM permanent, SPFM transient, PMHF |
| SM-10 | External reset monitor (at integration, AOU-05) | 16.67 % | 21.63 % | 99.94 % | 2.6542 | 0.00 % | 51.7 | SPFM permanent, SPFM transient, PMHF |
| SM-09 | External clock monitor (at integration, AOU-04) | 16.70 % | 21.58 % | 99.92 % | 2.6559 | 0.00 % | 51.7 | SPFM permanent, SPFM transient, PMHF |
| SM-11 | External start-up LBIST (at integration, AOU-06) | 16.57 % | 21.58 % | 100.00 % | 2.6562 | 0.00 % | 41.7 | SPFM permanent, SPFM transient, PMHF |
| SM-08 | Alarm collector, safe outputs | 17.78 % | 23.36 % | 99.17 % | 2.6564 | 1.15 % | 41.7 | SPFM permanent, SPFM transient, PMHF |

Step by step, largest gain first:

| Step | Add | Name | SPFM perm. | SPFM trans. | LFM | PMHF (FIT) | Area | Score | Failed gates |
|---|---|---|---|---|---|---|---|---|---|
| 1 | SM-06 | APB bus EDC | 26.77 % | 23.33 % | 90.26 % | 2.6231 | 2.25 % | 51.8 | SPFM permanent, SPFM transient, PMHF |
| 2 | SM-10 | External reset monitor (at integration, AOU-05) | 26.86 % | 23.39 % | 90.26 % | 2.6210 | 2.25 % | 51.8 | SPFM permanent, SPFM transient, PMHF |
| 3 | SM-08 | Alarm collector, safe outputs | 27.88 % | 25.10 % | 98.27 % | 2.6212 | 3.40 % | 51.8 | SPFM permanent, SPFM transient, PMHF |
| 4 | SM-01 | Core lockstep (DCLS) | 68.95 % | 74.41 % | 95.07 % | 1.5003 | 33.99 % | 61.0 | SPFM permanent, SPFM transient, PMHF |
| 5 | SM-03 | Record CRC with sequence | 84.84 % | 92.84 % | 95.57 % | 0.4562 | 37.61 % | 71.3 | SPFM permanent, SPFM transient |
| 6 | SM-02 | Register EDC | 92.95 % | 99.04 % | 95.45 % | 0.0824 | 45.33 % | 72.0 | SPFM permanent |
| 7 | SM-04 | Control lockstep (DCLS) | 99.44 % | 99.72 % | 94.81 % | 0.0203 | 66.55 % | 95.3 | none |

CFG-0+SM-06+SM-10+SM-08+SM-01+SM-03+SM-02+SM-04 reaches every gate (estimate).

Largest residual failure modes that remain at the end of the path:

| Row | Block | Type | Failure mode | DC RF | Residual (FIT) |
|---|---|---|---|---|---|
| FM-061 | capture synchronisers 0-3 | transient | Synchronised level stuck or wrong | 0.00 % | 0.004000 |
| FM-045 | u_cmp / timeout / width stages 0-3 | transient | Pending value or valid wrong | 99.00 % | 0.002153 |
| FM-047 | u_cmp / timeout / width stages 0-3 | transient | Active value wrong | 99.00 % | 0.001987 |
| FM-051 | u_channel 0-3 | transient | Pulse missing, extra or wrong length | 99.00 % | 0.001972 |
| FM-053 | u_channel 0-3 | transient | Event lost, late or false | 99.00 % | 0.001360 |
| FM-057 | u_pwm_input 0-1 | transient | Period or width wrong | 99.00 % | 0.001283 |
| FM-063 | u_capture_fifo 0-3 control | transient | Record lost, repeated or overwritten | 99.00 % | 0.000462 |
| FM-078 | u_timer_dma | transient | Stored bit wrong | 99.90 % | 0.000401 |

## 13. Abbreviations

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
