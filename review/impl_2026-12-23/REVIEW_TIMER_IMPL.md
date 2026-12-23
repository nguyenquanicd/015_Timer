# Implementation review — m_vlsit_timer / Đánh giá hiện thực — m_vlsit_timer

| Field / Trường | Value / Giá trị |
|---|---|
| IP | m_vlsit_timer (015_Timer) |
| Specification reviewed | spec/VLSIT_TIMER_HDS.md |
| Revision and date | v0.21, commit b97f5fc (2026-12-01) |
| Reviewer | Claude (AI review) |
| Review date | 2026-12-23 |
| Verdict / Kết luận | Not ready |

The details of each potential bug, with trigger, fix and reason, are in `vlsit_impl_2026-12-23.md`.

## 1. Executive summary / Tóm tắt điều hành

**EN.** m_vlsit_timer is a timer with one shared 32-bit or 64-bit counter and up to eight channels for capture, compare, PWM and one-pulse. Port names, widths and parameter defaults match the specification. The basic flows do not. With PARA_ASYNC=1 the DMA stream returns shifted and late data (PB-01, PB-02). In the default 32-bit configuration the counter read returns the value of the previous read (PB-03). A restart runs with the old settings (PB-04), and the first tick raises false events (PB-05). No full-timer simulation exists (F-001). The verdict is Not ready. First fix PB-01 to PB-03, then define the start and restart behaviour, then build a top-level testbench.

**VI.** m_vlsit_timer là timer dùng một counter chung 32-bit hoặc 64-bit, có tối đa tám channel cho capture, compare, PWM và one-pulse. Tên port, độ rộng và giá trị default của parameter khớp với đặc tả, nhưng các luồng cơ bản thì chưa. Khi PARA_ASYNC=1, stream DMA trả data bị lệch bit và trễ một beat (PB-01, PB-02). Ở cấu hình mặc định 32-bit, lệnh đọc counter trả về giá trị của lần đọc trước (PB-03). Sau khi restart, timer chạy với cấu hình cũ (PB-04) và tick đầu tiên tạo event giả (PB-05). Chưa có mô phỏng toàn bộ timer (F-001). Kết luận: Not ready. Cần sửa PB-01 đến PB-03 trước, sau đó chốt hành vi start và restart, rồi xây dựng testbench cấp top.

### 1.1 Top findings / Phát hiện quan trọng nhất

| Rank | ID | Severity | Finding (EN) | Phát hiện (VI) |
|---|---|---|---|---|
| 1 | PB-01 | Blocker | Async stream read data is shifted by one bit and PSLVERR shows data bit 0 | Khi PARA_ASYNC=1, PRDATA của stream bị lệch phải 1 bit và PSLVERR lấy nhầm bit 0 của data |
| 2 | PB-02 | Blocker | Async stream returns the response of the previous beat | Khi PARA_ASYNC=1, mỗi beat của stream trả về response của beat trước đó |
| 3 | PB-03 | Blocker | 32-bit counter read returns the value of the previous read | Ở cấu hình mặc định 32-bit, từ lần đọc thứ hai tmr_cnt trả về giá trị của lần đọc trước |
| 4 | PB-04 | Major | A restart keeps the old PERIOD, prescaler and compare until the old terminal count | Sau khi stop, ghi cấu hình mới rồi start lại, timer vẫn chạy PERIOD, prescaler và compare cũ đến hết chu kỳ cũ |
| 5 | F-001 | Blocker | No evidence that the complete timer works | Không có bằng chứng nào cho thấy toàn bộ timer hoạt động đúng |

### 1.2 Findings register / Sổ xác nhận phát hiện

| ID | Severity | Title | Evidence | Proposed verdict | Engineer Confirmation | Engineer | Date | Resolution |
|---|---|---|---|---|---|---|---|---|
| F-001 | Blocker | No evidence that the complete timer works | verification/env/verificationtb_timer_dma_reqack.sv; spec §14.2 line 679 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Top-level directed test added, 159 runs pass; coverage, formal and assertions still open; see bug_fix/results.md |
| F-002 | Major | No frequency target, SDC, CDC, RDC or synthesis evidence | spec §13 lines 640-652, §17.1 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | SDC template added; frequency target, CDC, RDC, synthesis and STA still open; see bug_fix/results.md |
| F-003 | Major | The CPU cannot read captured timestamps | spec REQ-IF-005 line 197, §11.2; m_vlsit_timer_dma.sv:179 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | CPU capture registers added; see bug_fix/results.md |
| F-004 | Major | Software cannot clear the counter, force an update or lock a multi-register update | spec REQ-CNT-005 line 165; m_vlsit_timer.sv:1383 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | `load` and `upd_hold` added; see bug_fix/results.md |
| F-005 | Minor | The specification names modules, files and registers that do not exist | spec §14.2 line 672, §19 lines 805-853, line 127 | fix | Update document | Nguyen Quan | 2026-12-24 | Names corrected in spec v0.22; see bug_fix/results.md |
| F-006 | Minor | Build files and status reports do not match the repository | rtl/filelist.f line 4; verification/env/verificationMakefile line 23; spec/rule_check_report.txt line 7 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | File list, Makefiles, README and rule report updated; see bug_fix/results.md |
| F-007 | Minor | No version register and no debug pause input | spec §11.3 lines 584-607, §6.2 lines 300-326 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | `tmr_version`, `tmr_param` and `i_dbg_halt` added; see bug_fix/results.md |
| F-008 | Minor | The armed status is 1 for channels that cannot accept a trigger | spec REQ-OPM-005 line 192; m_vlsit_timer_channel.sv:248 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | `armed` corrected; see bug_fix/results.md |
| PB-01 | Blocker | Async stream read data is shifted by one bit and PSLVERR shows data bit 0 | `m_vlsit_timer_apb_stream.sv:139`; §6.3, REQ-IF-003 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-02 | Blocker | Async stream returns the response of the previous beat | `m_vlsit_timer_apb_stream.sv:81`; §6.3, REQ-IF-003 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-03 | Blocker | 32-bit counter read returns the value of the previous read | `m_vlsit_timer.sv:1291`; §11.4, REQ-PARAM-002 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-04 | Major | A restart keeps the old PERIOD, prescaler and compare until the old terminal count | `m_vlsit_timer_counter.sv:74`; REQ-CNT-005, §11.2 S01 to S05 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-05 | Major | The first tick after reset raises false update and compare events and toggles outputs | `m_vlsit_timer_channel.sv:125`; REQ-CNT-002, REQ-OC-001, REQ-OC-002 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-06 | Major | PWM-input results are wrong when the counter reloads or counts down | `m_vlsit_timer_pwm_input.sv:108`; REQ-CAP-006, REQ-CAP-008 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-07 | Major | Compare and pulse-width records for one channel in one DMA batch overwrite each other | `m_vlsit_timer.sv:2203`; REQ-DMA-002, REQ-DMA-007 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-08 | Major | The compare DMA request starts at reset and locks the record count at 1 | `m_vlsit_timer_dma.sv:171`; REQ-DMA-005, REQ-DMA-007 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-09 | Major | Timer outputs are driven by combinational logic and can glitch | `m_vlsit_timer_channel.sv:293`; §6.2 port o_timer_ch (Synchronous) | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-10 | Major | Queue overflow causes mqovf and cqovf can never be set | `m_vlsit_timer.sv:2450`; REQ-DMA-006, §6.4 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-11 | Major | PWM-input takes a false start when the signal is already active at enable | `m_vlsit_timer_pwm_input.sv:89`; REQ-CAP-006 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-12 | Major | Outputs of a reserved pair ignore idle level and force | `m_vlsit_timer.sv:1901`; REQ-OUT-002, REQ-OUT-003 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-13 | Minor | A PWM-input pair works although the pair is not available | `m_vlsit_timer.sv:2235`; REQ-PARAM-001 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-14 | Minor | Edges during cap_clr raise a false capture overrun | `m_vlsit_timer_capture_fifo.sv:62`; REQ-CAP-005, REQ-DMA-008 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-15 | Minor | Writing timeout threshold 0 stops the running interval at once | `m_vlsit_timer_channel.sv:202`; REQ-TIME-002 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-16 | Minor | One invalid compare record raises dperr twice | `m_vlsit_timer_dma.sv:550`; REQ-DMA-008 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-17 | Minor | The capture request rises before the records are ready to read | `m_vlsit_timer_dma.sv:281`; REQ-DMA-007 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |
| PB-18 | Major | In the sync profile the timer reset does not reset the CSR | `m_vlsit_csr_timer.sv:1638`; REQ-RESET-001, REQ-RESET-002, §7.3 | fix | Fix RTL | Nguyen Quan | 2026-12-24 | Fixed in RTL v0.22; see bug_fix/results.md |

## 2. Scorecard / Bảng điểm

**EN.** The lowest scores come from wrong results in basic flows and from missing evidence for verification, timing and area.

**VI.** Điểm thấp nhất đến từ kết quả sai ở các luồng cơ bản và việc thiếu bằng chứng về kiểm chứng, timing và diện tích.

| Area | Weight | Score | Justification |
|---|---:|---:|---|
| application_fit | 1.0 | 3 | Fits capture and PWM use, but capture needs DMA (F-003). |
| features | 1.0 | 3 | Broad feature set; clear, forced update, version and pause are missing. |
| functions | 1.5 | 1 | One critical and eight high or medium functional defects in the basic flows. |
| interfaces | 1.5 | 1 | The async stream path returns wrong data and error. |
| clock_reset_cdc | 1.5 | 3 | Sound structure by reading; reset mismatch in the sync profile and no CDC result. |
| parameters | 1.0 | 4 | Defaults match; pair availability is not enforced. |
| data_representation | 0.5 | 3 | Widths are defined; the PWM-input arithmetic ignores PERIOD. |
| asic_feasibility | 1.5 | 3 | Synthesizable style; outputs are not registered. |
| sdc_timing | 1.5 | 1 | No constraint, target or report. |
| area_power | 1.0 | 1 | No number; only a structural proxy by this review. |
| performance | 1.5 | 2 | Beats and wait states are stated; targets are TBD. |
| software_ease | 1.0 | 2 | Restart, capture read and DMA start need workarounds. |
| dft | 1.0 | 3 | Assigned to the SoC flow; no obstacle seen in the structure. |
| security_ras | 1.0 | 3 | Error reaction is safe; overflow status is missing. |
| verification_quality | 1.5 | 1 | One block testbench and no stored result. |
| documentation | 0.5 | 3 | Good identifiers; stale module names. |
| integration_effort | 1.0 | 2 | The file list and Makefiles do not work as delivered. |
| market_position | 1.0 | 2 | Richer channels than DW_apb_timers, but not yet proven. |
| **Weighted** | **20.5** | **2.15** | **Verdict: Not ready** |

The verdict follows the scorecard schema: a weighted score below 2.5 is Not ready. The script `vlsit_scorecard.py` prints `Conditional` for this score, because it tests for a Blocker before it tests the score.

## 3. Application fit / Phù hợp ứng dụng

**EN.** The IP is a multi-channel capture, compare and PWM timer for a microcontroller. The feature list fits fan control, sensor timing and one-shot triggers. One shared counter means that all channels have the same period. An SoC that needs independent periodic timers must use several instances. Without DMA the capture function cannot deliver data (F-003).

**VI.** IP là timer nhiều channel có capture, compare và PWM cho microcontroller. Danh sách tính năng phù hợp với điều khiển quạt, đo sensor và one-pulse. Mọi channel dùng chung một counter nên có cùng chu kỳ. SoC cần nhiều timer độc lập phải dùng nhiều instance. Nếu không có DMA thì capture không trả được dữ liệu (F-003).

## 4. Features / Tính năng

**EN.** Every feature of section 1.3 has RTL. The missing parts are control functions that software expects: clear, forced update, commit lock, version register and debug pause.

**VI.** Mọi tính năng ở section 1.3 đều có RTL. Phần còn thiếu là các chức năng điều khiển software cần: clear, forced update, khóa commit, version register và pause khi debug.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-004 | Major | spec REQ-CNT-005 line 165; m_vlsit_timer.sv:1383 | FACT: Software cannot clear the counter, force an update or lock a multi-register update | Software không thể xóa counter, ép update hoặc khóa việc cập nhật nhiều register | Add a commit-hold bit and a self-clearing clear/update command to tmr_ctrl. |
| F-007 | Minor | spec §11.3 lines 584-607, §6.2 lines 300-326 | FACT: No version register and no debug pause input | Không có version register và không có input pause cho debug | Add a read-only version/configuration register and a synchronized pause input with an enable bit. |

## 5. Functions and cycle behaviour / Chức năng và hành vi theo chu kỳ

**EN.** The filter, the FIFO order, the one-pulse FSM and the interrupt priority are correct by code reading. The start and restart behaviour, the 32-bit counter read, the PWM-input arithmetic and the DMA record decode are not.

**VI.** Theo phân tích code, filter, thứ tự FIFO, one-pulse FSM và mức ưu tiên interrupt là đúng. Hành vi start và restart, đọc counter 32-bit, phép tính PWM-input và giải mã record DMA là sai.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-03 | Blocker | `m_vlsit_timer.sv:1291`; §11.4, REQ-PARAM-002 | FACT: 32-bit counter read returns the value of the previous read | Ở cấu hình mặc định 32-bit, từ lần đọc thứ hai tmr_cnt trả về giá trị của lần đọc trước | Return the live low word on every low-word read, for both widths. |
| PB-04 | Major | `m_vlsit_timer_counter.sv:74`; REQ-CNT-005, §11.2 S01 to S05 | FACT: A restart keeps the old PERIOD, prescaler and compare until the old terminal count | Sau khi stop, ghi cấu hình mới rồi start lại, timer vẫn chạy PERIOD, prescaler và compare cũ đến hết chu kỳ cũ | Commit all pending values while the timer is disabled, and load the start count on the rising edge of timer_en (0 for up, PERIOD for down). Alternatively add an explicit clear/update command bit. The choice needs a spec decision. |
| PB-05 | Major | `m_vlsit_timer_channel.sv:125`; REQ-CNT-002, REQ-OC-001, REQ-OC-002 | FACT: The first tick after reset raises false update and compare events and toggles outputs | Tick đầu tiên sau reset tạo event upd và cmp giả, và làm đảo output ở chế độ toggle | Use the fix of PB-04 (load the active values before the first tick) and qualify the compare event with a flag that is set after the initial load. |
| PB-06 | Major | `m_vlsit_timer_pwm_input.sv:108`; REQ-CAP-006, REQ-CAP-008 | FACT: PWM-input results are wrong when the counter reloads or counts down | Kết quả đo PWM-input sai khi counter reload giữa hai edge hoặc khi đếm xuống | Give each pair its own tick counter that restarts at each start edge, with saturation. Or add PERIOD+1 when a single reload occurred and reverse the subtraction for down-count. |
| PB-07 | Major | `m_vlsit_timer.sv:2203`; REQ-DMA-002, REQ-DMA-007 | FACT: Compare and pulse-width records for one channel in one DMA batch overwrite each other | Record compare và record one-pulse width của cùng channel trong một batch DMA ghi đè lẫn nhau | Add a separate w_dma_width_value_flat vector for tag 11 and connect it to the width timing stages. |
| PB-08 | Major | `m_vlsit_timer_dma.sv:171`; REQ-DMA-005, REQ-DMA-007 | FACT: The compare DMA request starts at reset and locks the record count at 1 | o_dma_cmp_req bật ngay sau reset và chốt số record bằng 1 trước khi software cấu hình | Add one enable bit per DMA group in tmr_dma_cfg and gate w_cap_request and w_cmp_request with it. Until then, document cmp_clr after each change of cmp_rec_cnt. |
| PB-10 | Major | `m_vlsit_timer.sv:2450`; REQ-DMA-006, §6.4 | FACT: Queue overflow causes mqovf and cqovf can never be set | Hai cause overflow mqovf và cqovf không bao giờ được set bởi hardware | Set mqovf when a compare stream write is refused because w_compare_stream_room is 0. Remove cqovf from the CSR and the specification, or define it as a real loss event. |
| PB-11 | Major | `m_vlsit_timer_pwm_input.sv:89`; REQ-CAP-006 | FACT: PWM-input takes a false start when the signal is already active at enable | PWM-input nhận sai start edge nếu tín hiệu đang active lúc enable | Let reg_active_prev follow w_active all the time, including while the pair is disabled. |
| PB-12 | Major | `m_vlsit_timer.sv:1901`; REQ-OUT-002, REQ-OUT-003 | FACT: Outputs of a reserved pair ignore idle level and force | Output của channel bị PWM-input giữ chỗ luôn bằng 0, bỏ qua idle level và force | Mask the pin only for channels at or above LPARA_CHANNEL_COUNT. Reserved channels already get i_timer_enable=0, which selects the idle level. |
| PB-14 | Minor | `m_vlsit_timer_capture_fifo.sv:62`; REQ-CAP-005, REQ-DMA-008 | FACT: Edges during cap_clr raise a false capture overrun | Edge đến trong lúc cap_clr đang chạy tạo cờ overrun giả | Mask the overflow event with ~o_flush_busy and ~i_flush_clear, and state in the specification that edges during a clear are dropped. |
| PB-15 | Minor | `m_vlsit_timer_channel.sv:202`; REQ-TIME-002 | FACT: Writing timeout threshold 0 stops the running interval at once | Ghi timeout threshold bằng 0 sẽ hủy ngay interval đang chạy | Define in the specification that threshold 0 cancels at once, or test the latched value while an interval is active. |
| PB-16 | Minor | `m_vlsit_timer_dma.sv:550`; REQ-DMA-008 | FACT: One invalid compare record raises dperr twice | Một record compare không hợp lệ tạo dperr hai lần | Raise the event only at the ack and keep reg_cmp_invalid as the internal mark. Or document both events. |

## 6. Interfaces and protocol / Giao diện và giao thức

**EN.** The 21 ports match section 6.2. The sync APB path is correct by code reading. The async stream path returns wrong data and wrong errors (PB-01, PB-02), so DMA cannot be used with PARA_ASYNC=1.

**VI.** 21 port khớp với section 6.2. Đường APB sync đúng theo phân tích code. Đường stream async trả sai data và sai error (PB-01, PB-02), nên không dùng được DMA khi PARA_ASYNC=1.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-01 | Blocker | `m_vlsit_timer_apb_stream.sv:139`; §6.3, REQ-IF-003 | FACT: Async stream read data is shifted by one bit and PSLVERR shows data bit 0 | Khi PARA_ASYNC=1, PRDATA của stream bị lệch phải 1 bit và PSLVERR lấy nhầm bit 0 của data | Write the response in the same order in which it is read. |
| PB-02 | Blocker | `m_vlsit_timer_apb_stream.sv:81`; §6.3, REQ-IF-003 | FACT: Async stream returns the response of the previous beat | Khi PARA_ASYNC=1, mỗi beat của stream trả về response của beat trước đó | Drive PRDATA and PSLVERR from reg_response_timer in the done cycle. It is stable by the protocol, because the timer side writes it before or with the ack toggle and holds it until the next request. |
| PB-17 | Minor | `m_vlsit_timer_dma.sv:281`; REQ-DMA-007 | INFERENCE: The capture request rises before the records are ready to read | o_dma_cap_req bật trước khi record được copy xong nên DMA rất nhanh có thể nhận PSLVERR | Hold the stream ready low while reg_cap_copying is 1 instead of returning an error. |

## 7. Clock, reset and CDC / Clock, reset và CDC

**EN.** Capture pins and handshake toggles use two-stage synchronizers, and each domain has a reset synchronizer. The structure is sound by reading, but no CDC or RDC tool result exists. The two resets are not equivalent in the sync profile (PB-18).

**VI.** Capture pin và toggle handshake dùng synchronizer hai tầng, mỗi domain có reset synchronizer. Cấu trúc hợp lý khi đọc code nhưng chưa có kết quả CDC hoặc RDC. Hai reset không tương đương ở profile sync (PB-18).

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-18 | Major | `m_vlsit_csr_timer.sv:1638`; REQ-RESET-001, REQ-RESET-002, §7.3 | FACT: In the sync profile the timer reset does not reset the CSR | Ở profile sync, i_rst_n_timer không reset CSR nên timer có thể chạy lại ngay với PERIOD bằng 0 | In the sync profile use one combined reset for the CSR and the core, or state in section 7.3 that both resets shall be asserted together. |

## 8. Parameters and data / Tham số và biểu diễn dữ liệu

**EN.** The four parameters have the specified defaults. Illegal values are not rejected at elaboration. Pair availability is not enforced (PB-13).

**VI.** Bốn parameter có giá trị default đúng đặc tả. Giá trị không hợp lệ không bị chặn lúc elaboration. Điều kiện tồn tại của cặp channel chưa được kiểm tra (PB-13).

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-13 | Minor | `m_vlsit_timer.sv:2235`; REQ-PARAM-001 | FACT: A PWM-input pair works although the pair is not available | Cặp PWM-input vẫn chạy dù cặp channel đó không tồn tại trong cấu hình | Add the term (LPARA_CHANNEL_COUNT >= 2*(k+1)) to each pair enable. |

## 9. ASIC feasibility / Khả thi ASIC

**EN.** The code is synthesizable in style and has no latch by reading; no synthesis was run. The outputs come from combinational logic (PB-09). The long paths are the 32-bit or 64-bit comparators of eight channels fed by one counter.

**VI.** Code có dạng synthesizable và không thấy latch khi đọc; chưa chạy synthesis. Output đi ra từ logic combinational (PB-09). Đường timing dài là comparator 32-bit hoặc 64-bit của tám channel cùng lấy từ một counter.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-09 | Major | `m_vlsit_timer_channel.sv:293`; §6.2 port o_timer_ch (Synchronous) | INFERENCE: Timer outputs are driven by combinational logic and can glitch | o_timer_ch là output combinational từ comparator nên có thể có glitch ở pin | Register the final output in m_vlsit_timer_channel, reset to 0. State the one-clock latency in the specification. |

## 10. SDC and timing / SDC và timing

**EN.** No SDC, frequency target or timing report exists (F-002).

**VI.** Chưa có SDC, mục tiêu tần số hoặc báo cáo timing (F-002).

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-002 | Major | spec §13 lines 640-652, §17.1 | FACT: No frequency target, SDC, CDC, RDC or synthesis evidence | Không có mục tiêu tần số, SDC, CDC, RDC và kết quả synthesis | Set a frequency target, then add an SDC with the bundled-data constraints and run CDC, RDC and synthesis. |

## 11. Area and power / Diện tích và công suất

**EN.** No mapped area exists. Proxy at 32 bits: the eight capture FIFOs hold 8 x 4 x 33 = 1056 bits, and the DMA queue, reservation, stage and batch hold 4 x 4 x 64 = 1024 bits. The channel bank is always written for eight channels, so small configurations depend on synthesis to remove unused logic.

**VI.** Chưa có diện tích mapped. Ước lượng proxy ở 32-bit: tám capture FIFO giữ 8 x 4 x 33 = 1056 bit; queue, reservation, stage và batch của DMA giữ 4 x 4 x 64 = 1024 bit. RTL luôn tạo tám channel nên cấu hình nhỏ phụ thuộc vào việc synthesis loại bỏ logic thừa.

## 12. Performance and throughput / Hiệu năng và thông lượng

**EN.** A sync CSR access takes one wait state and a sync stream beat takes none. A capture burst needs 2 beats per record at 32 bits and 3 at 64 bits. The specification gives no service latency target, so the depth of four entries is not justified by a number.

**VI.** Truy cập CSR sync mất một wait state, một beat stream sync không có wait state. Mỗi record capture cần 2 beat ở 32-bit và 3 beat ở 64-bit. Đặc tả không nêu mục tiêu latency nên độ sâu bốn entry chưa có số liệu chứng minh.

## 13. Software and application ease / Dễ lập trình và ứng dụng

**EN.** The map is regular and each cause has raw, enable, inject and status bits. Three points make the driver difficult: a restart uses old settings (PB-04), captured data needs DMA (F-003), and the compare DMA needs an undocumented clear after configuration (PB-08).

**VI.** Register map đều đặn, mỗi cause có raw, enable, inject và status. Ba điểm làm driver khó viết: restart dùng cấu hình cũ (PB-04), dữ liệu capture cần DMA (F-003), và compare DMA cần một bước clear chưa được ghi trong tài liệu (PB-08).

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-003 | Major | spec REQ-IF-005 line 197, §11.2; m_vlsit_timer_dma.sv:179 | FACT: The CPU cannot read captured timestamps | CPU không có cách đọc timestamp đã capture; chỉ DMA đọc được | Add one capture-data CSR per channel with read-to-pop, or a software ack bit for the stream. Decide which path owns the FIFO. |
| F-008 | Minor | spec REQ-OPM-005 line 192; m_vlsit_timer_channel.sv:248 | FACT: The armed status is 1 for channels that cannot accept a trigger | Status armed bằng 1 cả với channel không thể nhận trigger | Report armed only when the channel is available, enabled and in one-pulse mode. Document that re-arm must follow the enable. |

## 14. DFT / DFT

**EN.** The design has no gated clock and no internal reset from logic other than the FIFO software reset, which is synchronous. DFT is assigned to the SoC flow in section 16. The reset synchronizers in use have no scan bypass; a scan version exists in 000_Common.

**VI.** Design không có gated clock và không tạo reset từ logic, trừ software reset đồng bộ của FIFO. Section 16 giao DFT cho flow của SoC. Reset synchronizer đang dùng không có scan bypass; 000_Common đã có bản scan.

## 15. Security and RAS / An toàn và độ tin cậy

**EN.** PPROT is ignored by decision, and the SoC must keep the CPU away from the stream addresses. DMA protocol errors stop the group until software clears it, which is a safe reaction. Queue overflow has no working status (PB-10).

**VI.** PPROT bị bỏ qua theo quyết định thiết kế và SoC phải chặn CPU truy cập địa chỉ stream. Lỗi giao thức DMA làm nhóm dừng đến khi software clear, đây là phản ứng an toàn. Status overflow của queue không hoạt động (PB-10).

## 16. Verification quality / Chất lượng kiểm chứng

**EN.** The test plan has 21 tests, 8 assertions and 3 coverage items. The repository has one testbench for one block and no stored result (F-001).

**VI.** Kế hoạch kiểm chứng có 21 test, 8 assertion và 3 mục coverage. Repository chỉ có một testbench cho một block và không có kết quả nào được lưu (F-001).

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-001 | Blocker | verification/env/verificationtb_timer_dma_reqack.sv; spec §14.2 line 679 | FACT: No evidence that the complete timer works | Không có bằng chứng nào cho thấy toàn bộ timer hoạt động đúng | Build a top-level testbench for TEST-001 to TEST-021 and run it for both widths and both clock profiles. |

## 17. Documentation and traceability / Tài liệu và truy vết

**EN.** Requirements and decisions have clear identifiers. The traceability table names modules that do not exist (F-005).

**VI.** Requirement và decision có mã rõ ràng. Bảng truy vết lại nêu các module không tồn tại (F-005).

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-005 | Minor | spec §14.2 line 672, §19 lines 805-853, line 127 | FACT: The specification names modules, files and registers that do not exist | Đặc tả nêu tên module, file và register không tồn tại | Update sections 11.2, 14.2, 15.3 and 19 and the reference paths to the current RTL. |

## 18. Integration effort and bring-up / Công sức tích hợp và bring-up

**EN.** The integrator must supply the DMA acknowledge, the access control for two addresses, both resets together, and the common cells that are missing in the file list (F-006).

**VI.** Người tích hợp phải cung cấp ack của DMA, access control cho hai địa chỉ, hai reset cùng lúc, và các cell dùng chung còn thiếu trong file list (F-006).

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-006 | Minor | rtl/filelist.f line 4; verification/env/verificationMakefile line 23; spec/rule_check_report.txt line 7 | FACT: Build files and status reports do not match the repository | File build và báo cáo trạng thái không khớp với repository | Add the common sources to the file list, repair both Makefiles, and regenerate the rule and lint reports from the current RTL. |

## 19. Market position / Vị thế thị trường

**EN.** Compared with Synopsys DW_apb_timers 2.15a (databook, February 2025) this IP offers more channel functions, and DW offers independent timers, per-timer clocks, pause, per-timer interrupts and access protection. The two IPs solve different problems; see COMPARE_DW_APB_TIMERS.md.

**VI.** So với Synopsys DW_apb_timers 2.15a (databook, tháng 2/2025), IP này có nhiều chức năng channel hơn; DW có các timer độc lập, clock riêng cho từng timer, pause, interrupt riêng và bảo vệ truy cập. Hai IP giải quyết hai bài toán khác nhau; xem COMPARE_DW_APB_TIMERS.md.

## 20. Actions / Hành động

**EN.** Work in this order. P0 blocks integration.

**VI.** Thực hiện theo thứ tự này. P0 chặn việc tích hợp.

| Priority | Action | Owner | Evidence |
|---|---|---|---|
| P0 | Fix the async stream response and the 32-bit counter read | RTL | PB-01, PB-02, PB-03 |
| P0 | Define and implement load at start, restart and clear | specification, RTL | PB-04, PB-05, F-004 |
| P0 | Build and run a top-level testbench | verification | F-001 |
| P1 | Fix PWM-input arithmetic, DMA decode, DMA enable and output flops | RTL | PB-06, PB-07, PB-08, PB-09 |
| P1 | Decide the CPU path to captured data | specification | F-003 |
| P1 | Add SDC, CDC, RDC and synthesis | SDC/timing | F-002 |
| P2 | Fix the other items and the documents | RTL, specification | PB-10 to PB-18, F-005 to F-008 |

## 21. Consistency matrix / Ma trận nhất quán

**EN.** 56 requirements: 19 mismatch, 1 not implemented, 36 agree by code reading but have no test result (`not verified`). No requirement has the status `match`, because no result log exists.

**VI.** 56 requirement: 19 mismatch, 1 not implemented, 36 khớp khi đọc code nhưng chưa có kết quả test (`not verified`). Không requirement nào đạt `match` vì chưa có log kết quả.

| Requirement | RTL module | RTL location | Test or property | Status | Finding |
|---|---|---|---|---|---|
| REQ-CAP-001 | m_vlsit_timer_input_filter | m_vlsit_timer_input_filter.sv:42 | none run | not verified | F-001 |
| REQ-CAP-002 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:99 | none run | not verified | F-001 |
| REQ-CAP-003 | m_vlsit_timer_input_filter | m_vlsit_timer_input_filter.sv:52 | none run | not verified | F-001 |
| REQ-CAP-004 | m_vlsit_timer_capture_fifo | m_vlsit_timer_capture_fifo.sv:67 | none run | not verified | F-001 |
| REQ-CAP-005 | m_vlsit_timer_capture_fifo | m_vlsit_timer_capture_fifo.sv:62 | none run | mismatch | PB-14 |
| REQ-CAP-006 | m_vlsit_timer_pwm_input | m_vlsit_timer_pwm_input.sv:108 | none run | mismatch | PB-06 |
| REQ-CAP-007 | m_vlsit_timer | m_vlsit_timer.sv:2219 | none run | not verified | F-001 |
| REQ-CAP-008 | m_vlsit_timer_pwm_input | m_vlsit_timer_pwm_input.sv:122 | none run | mismatch | PB-06 |
| REQ-CAP-009 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:212 | none run | not verified | F-001 |
| REQ-CAP-010 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:224 | none run | not verified | F-001 |
| REQ-CAP-011 | m_vlsit_timer_pwm_input | m_vlsit_timer_pwm_input.sv:107 | none run | not verified | F-001 |
| REQ-CAP-012 | m_vlsit_timer_pwm_input | m_vlsit_timer_pwm_input.sv:112 | none run | not verified | F-001 |
| REQ-CLK-001 | m_vlsit_timer | m_vlsit_timer.sv:36 | none run | not verified | F-002 |
| REQ-CLK-002 | m_vlsit_timer | m_vlsit_timer.sv:28 | none run | not verified | F-002 |
| REQ-CNT-001 | m_vlsit_timer_counter | m_vlsit_timer_counter.sv:51 | none run | not verified | F-001 |
| REQ-CNT-002 | m_vlsit_timer_counter | m_vlsit_timer_counter.sv:46 | none run | mismatch | PB-05 |
| REQ-CNT-003 | m_vlsit_timer_counter | m_vlsit_timer_counter.sv:55 | none run | not verified | F-001 |
| REQ-CNT-004 | m_vlsit_timer_counter | m_vlsit_timer_counter.sv:45 | none run | not verified | F-001 |
| REQ-CNT-005 | m_vlsit_timer_counter;m_vlsit_timer_timing_stage | m_vlsit_timer_counter.sv:74 | none run | mismatch | PB-04 |
| REQ-DMA-001 | m_vlsit_timer | m_vlsit_timer.sv:58 | none run | not verified | F-001 |
| REQ-DMA-002 | m_vlsit_timer | m_vlsit_timer.sv:2203 | none run | mismatch | PB-07 |
| REQ-DMA-003 | m_vlsit_timer_dma | m_vlsit_timer_dma.sv:285 | none run | not verified | F-001 |
| REQ-DMA-004 | m_vlsit_timer_dma | m_vlsit_timer_dma.sv:314 | none run | not verified | F-001 |
| REQ-DMA-005 | m_vlsit_timer_dma | m_vlsit_timer_dma.sv:529 | none run | mismatch | PB-08 |
| REQ-DMA-006 | m_vlsit_timer | m_vlsit_timer.sv:2450 | none run | not implemented | PB-10 |
| REQ-DMA-007 | m_vlsit_timer_dma | m_vlsit_timer_dma.sv:166 | none run | mismatch | PB-08 |
| REQ-DMA-008 | m_vlsit_timer_dma | m_vlsit_timer_dma.sv:550 | none run | mismatch | PB-16 |
| REQ-FUNC-001 | m_vlsit_timer_counter | m_vlsit_timer.sv:1383 | none run | not verified | F-001 |
| REQ-FUNC-002 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:123 | none run | not verified | F-001 |
| REQ-IF-001 | m_vlsit_timer | m_vlsit_timer.sv:41 | none run | not verified | F-001 |
| REQ-IF-002 | m_vlsit_csr_timer | m_vlsit_csr_timer.sv:1685 | none run | not verified | F-001 |
| REQ-IF-003 | m_vlsit_timer_apb_stream | m_vlsit_timer_apb_stream.sv:139 | none run | mismatch | PB-01, PB-02 |
| REQ-IF-004 | m_vlsit_csr_timer;m_vlsit_timer | m_vlsit_timer.sv:1289 | none run | not verified | F-001 |
| REQ-IF-005 | SoC access control | m_vlsit_timer.sv:598 | none run | not verified | F-003 |
| REQ-INT-001 | m_vlsit_timer | m_vlsit_timer.sv:2316 | none run | not verified | F-001 |
| REQ-INT-002 | m_vlsit_timer | m_vlsit_timer.sv:2478 | none run | not verified | F-001 |
| REQ-INT-003 | m_vlsit_csr_timer | m_vlsit_csr_timer.sv:3418 | none run | not verified | F-001 |
| REQ-OC-001 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:125 | none run | mismatch | PB-05 |
| REQ-OC-002 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:193 | none run | mismatch | PB-05 |
| REQ-OPM-001 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:128 | none run | not verified | F-001 |
| REQ-OPM-002 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:131 | none run | not verified | F-001 |
| REQ-OPM-003 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:142 | none run | not verified | F-001 |
| REQ-OPM-004 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:268 | none run | not verified | F-001 |
| REQ-OPM-005 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:248 | none run | mismatch | F-008 |
| REQ-OUT-001 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:298 | none run | not verified | F-001 |
| REQ-OUT-002 | m_vlsit_timer | m_vlsit_timer.sv:1901 | none run | mismatch | PB-12 |
| REQ-OUT-003 | m_vlsit_timer | m_vlsit_timer.sv:1901 | none run | mismatch | PB-12 |
| REQ-PARAM-001 | m_vlsit_timer | m_vlsit_timer.sv:2235 | none run | mismatch | PB-13 |
| REQ-PARAM-002 | m_vlsit_timer | m_vlsit_timer.sv:1299 | none run | mismatch | PB-03 |
| REQ-PWM-001 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:284 | none run | not verified | F-001 |
| REQ-PWM-002 | m_vlsit_timer_timing_stage | m_vlsit_timer_timing_stage.sv:80 | none run | not verified | F-001 |
| REQ-PWM-003 | m_vlsit_timer | m_vlsit_timer.sv:1390 | none run | not verified | F-001 |
| REQ-RESET-001 | m_vlsit_timer | m_vlsit_timer.sv:585 | none run | not verified | F-002 |
| REQ-RESET-002 | m_vlsit_csr_timer | m_vlsit_csr_timer.sv:1638 | none run | mismatch | PB-18 |
| REQ-TIME-001 | m_vlsit_timer_timing_stage | m_vlsit_timer_timing_stage.sv:47 | none run | not verified | F-001 |
| REQ-TIME-002 | m_vlsit_timer_channel | m_vlsit_timer_channel.sv:202 | none run | mismatch | PB-15 |

## 22. Evidence appendix / Phụ lục bằng chứng

**EN.** Reviewed: the specification, all handwritten RTL, parts of the generated CSR, the CSR workbook, the one testbench and the stored rule report. Not assessed: simulation, lint, CDC, RDC, formal, synthesis, timing and power, because no result exists and additional tests need approval.

**VI.** Đã xem: đặc tả, toàn bộ RTL viết tay, một phần CSR được generate, workbook CSR, testbench duy nhất và báo cáo rule check đã lưu. Chưa đánh giá: mô phỏng, lint, CDC, RDC, formal, synthesis, timing và công suất, vì chưa có kết quả và test bổ sung cần được duyệt.

Stored artefact: `spec/rule_check_report.txt`, tool version not stated, 12 errors; the specification and README claim 0 errors.

SHA-256 of the inputs (first 16 digits):

| File | SHA-256 |
|---|---|
| spec/VLSIT_TIMER_HDS.md | 4e2f39c49ebb4004 |
| rtl/m_vlsit_timer.sv | 94d04a9a416a1649 |
| rtl/m_vlsit_timer_apb_stream.sv | 5fc9ce64d7316bf9 |
| rtl/m_vlsit_timer_capture_fifo.sv | 0638255f4a81b95c |
| rtl/m_vlsit_timer_channel.sv | 43922c6188faad76 |
| rtl/m_vlsit_timer_counter.sv | 2dd610fab2afede5 |
| rtl/m_vlsit_timer_dma.sv | e26f35555c8e611c |
| rtl/m_vlsit_timer_input_filter.sv | 26bf9448062078f7 |
| rtl/m_vlsit_timer_pwm_input.sv | dc58da6adbe8b368 |
| rtl/m_vlsit_timer_record_fifo.sv | 6360b795ae2fd4e8 |
| rtl/m_vlsit_timer_timing_stage.sv | 52aa4ad62758544f |
| rtl/csr/RTL/m_vlsit_csr_sync.sv | 0c636fb627a9c77b |
| rtl/csr/RTL/m_vlsit_csr_timer.sv | a515967ffde8ff5e |
