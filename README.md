# Configurable Multi-Channel Timer IP

## IP overview and status

Configurable timer IP with capture, compare, pulse-width modulation, one-pulse, APB, and direct-memory-access request/acknowledge functions.

**Status (2026-12-31, specification v0.30):** Verilator lint gives 0 errors and 19 warnings; they are in the common library and the generated CSR file. The VLSIT rule check gives 0 errors. The top-level test passes in 22 configurations, ten of them safety builds (1,076 runs pass, 0 fail, 178 not applicable). Code coverage after the exclusion list is 100 % for lines, at least 99.79 % for expressions and at least 99.38 % for toggles in each configuration ([result](verification/code_coverage/timer_coverage.md)). With `PARA_ASIL_TARGET` 0 a side-by-side simulation shows no difference from v0.22. A timing estimate of v0.29 with a generated library, not repeated for v0.30, meets 600 MHz for all three values of `PARA_ASIL_TARGET` with one clock, and for value 0 with two clocks; it has no wires or corners and is not sign-off. The clock and reset crossings were reviewed on the netlist, and the four bugs found are corrected ([overview](spec/VLSIT_TIMER_BUG_REPORT.md)). A commercial CDC or RDC tool, formal, synthesis and timing with a real library, functional coverage and a fault campaign were not run.

## Standard directory structure

~~~text
<IP>/
├── README.md             Overall IP description and current status
├── LICENSE               Usage terms and retained upstream notices
├── spec/
│   ├── README.md          Index of key specifications, registers, and figures
│   └── spec/figures/           Block diagrams, waveforms, and specification figures
├── rtl/                   Active synthesizable RTL; the sole filelist is filelist.f
├── safety/                ISO 26262 safety analysis for ASIL B and ASIL D
├── lint/                  Lint setup and retained lint evidence
├── cdc/                   Clock-domain-crossing analysis and reports
├── rdc/                   Reset-domain-crossing analysis and reports
├── sdc/                   Timing constraints and timing collateral
├── syn/                   Synthesis setup and evidence
├── research/              Source research and external references
├── verification/          Exactly five direct categories
│   ├── docs/              Flat folder for plans, reports, and documentation
│   ├── tests/             Reusable testcase sources and generators
│   ├── models/            Independent reference models
│   ├── env/               Testbench, BFMs, scripts, and configuration
│   └── sim/               Isolated runs and preserved run archives
├── review/
│   ├── reference/         Supporting review evidence
│   └── *.md               One Markdown report per review step
└── archive/               Historical source snapshots and inactive collateral
~~~

000_Common is a shared-library exception and does not use this per-IP layout. Existing self-contained simulation workspaces remain atomic under verification/sim/ where moving their internal files would invalidate recorded run inputs or relative-path assumptions. formal/ is used when a standalone formal environment can be separated safely; otherwise formal collateral remains inside that self-contained verification package.

## Tổng quan IP và trạng thái

Configurable timer IP with capture, compare, pulse-width modulation, one-pulse, APB, and direct-memory-access request/acknowledge functions.

**Trạng thái (2026-12-31, đặc tả v0.30):** Verilator lint có 0 lỗi và 19 cảnh báo; các cảnh báo này nằm trong thư viện dùng chung và file CSR sinh tự động. VLSIT rule check có 0 lỗi. Test ở mức top đạt trong 22 cấu hình, trong đó có mười cấu hình an toàn (1.076 lượt đạt, 0 lỗi, 178 không áp dụng). Độ phủ mã sau danh sách loại trừ là 100 % cho dòng lệnh, ít nhất 99,79 % cho biểu thức và ít nhất 99,38 % cho toggle ở mỗi cấu hình ([kết quả](verification/code_coverage/timer_coverage.md)). Với `PARA_ASIL_TARGET` = 0, mô phỏng song song không thấy khác biệt so với v0.22. Ước lượng timing của v0.29 với thư viện tự sinh, chưa làm lại cho v0.30, đạt 600 MHz cho cả ba giá trị của `PARA_ASIL_TARGET` khi dùng một clock, và cho giá trị 0 khi dùng hai clock; ước lượng này không có dây nối hay corner và không phải sign-off. Clock crossing và reset crossing đã được review trên netlist, bốn lỗi tìm thấy đã được sửa ([tổng hợp](spec/VLSIT_TIMER_BUG_REPORT.md)). Chưa chạy công cụ CDC/RDC thương mại, formal, synthesis và timing với thư viện thật, functional coverage và chiến dịch tiêm lỗi.

## Cấu trúc thư mục chuẩn

~~~text
<IP>/
├── README.md             Mô tả IP và trạng thái có bằng chứng
├── LICENSE               Điều khoản sử dụng và thông báo nguồn
├── spec/
│   ├── README.md          Chỉ mục đặc tả, thanh ghi và hình vẽ chính
│   └── spec/figures/           Sơ đồ khối, waveform và hình của đặc tả
├── rtl/                   RTL tổng hợp được; filelist duy nhất là filelist.f
├── safety/                Phân tích an toàn ISO 26262 cho ASIL B và ASIL D
├── lint/                  Cấu hình lint và bằng chứng lint
├── cdc/                   Phân tích và báo cáo crossing clock domain
├── rdc/                   Phân tích và báo cáo crossing reset domain
├── sdc/                   Ràng buộc và tài liệu timing
├── syn/                   Cấu hình và bằng chứng synthesis
├── research/              Nghiên cứu nguồn và tài liệu tham khảo
├── verification/          Đúng năm loại thư mục trực tiếp
│   ├── docs/              Thư mục phẳng chứa plan, report và tài liệu
│   ├── tests/             Testcase và script sinh testcase
│   ├── models/            Reference model độc lập
│   ├── env/               Testbench, BFM, script và cấu hình
│   └── sim/               Run mô phỏng và archive được giữ lại
├── review/
│   ├── reference/         Bằng chứng hỗ trợ review
│   └── *.md               Mỗi bước review có một report Markdown
└── archive/               Snapshot RTL cũ và tài liệu không còn hoạt động
~~~


This folder contains the current Timer hardware design specification and its CSR source workbook. The Timer shares one counter across a statically selected 1–8 channel set (default 4), supports 32-bit or 64-bit timing values (default 32), and uses a fixed 16-bit prescaler. The 64-bit counter uses a coherent low-word-then-high-word read sequence. The design scope includes input capture, output compare, edge-aligned PWM, paired PWM-input measurement, one-pulse operation, capture timeout, APB4 programming, aggregated interrupts, and DMA-330 request/data-stream behavior.

## Files

| File | Purpose |
|---|---|
| `VLSIT_TIMER_HDS.md` | Normative design contract, architecture, CSR programming flow, application benefits, port/clock details, verification plan, assumptions, decisions, and revision history. Current revision: v0.30. It corrects BUG-005 (a capture edge right after a read of a full channel FIFO) and adds the code coverage and the corner-case tests. |
| `m_timer_CSR_async_v0.22.xlsx` | CSR workbook of the generated CSR RTL. `ASYNC_CSR` is the canonical register definition; `CSR` mirrors it for the direct synchronous generator branch. The register map ends at 0x01AC. DMA stream ports are at 0x0200 and 0x0204. |
| `rtl/` | Timer RTL and the CSR generated by APB-CSR-Generator v3.7; use `rtl/filelist.f`. |
| `verification/code_coverage/` | Code coverage of 22 configurations: scripts, result, and the exclusion list with the reason of each entry. |
| `verification/env/` | Top-level test `tb_timer_top.sv` with the reference model `tb_timer_model.sv` and `run_timer_top.py` (`make verify`), and the DMA block test `verificationtb_timer_dma_reqack.sv` for 32-bit records (`make dma`). |
| `safety/` | ISO 26262 safety analysis v0.9 for ASIL B and ASIL D: safety specification, FMEDA workbook, protection diagrams and safety manual for the integrator. |
| `sdc/m_vlsit_timer.sdc` | Constraint template. The default clock period is 1.667 ns (600 MHz). |
| `spec/figures/` | WaveJSON and rendered timing diagrams referenced by the HDS. |
| `research/` | Source documents used for DMA protocol and commercial timer behavior references. |

## Current design baseline

- `PARA_CAPTURE_COUNT` and `PARA_OUTPUT_COUNT`: 1–8 each, default 4 (pin bus widths of `i_capture_ch` and `o_timer_ch`).
- `PARA_COUNTER_WIDTH`: 32 or 64, default 32; all timing quantities use this width except the 16-bit prescaler.
- `PARA_ASYNC`: default 0; synchronous mode requires APB and Timer clocks to use the same physical net. Value 1 selects asynchronous APB/Timer clock crossing.
- APB4 control/status path: 32-bit data, 16-bit local address.
- Capture: one two-stage synchronizer/filter per input and a four-entry timestamp FIFO per implemented channel.
- DMA: separate capture and compare/update request groups; one to four tagged records per independent programmed burst.
- DMA APB ports: capture stream read at 0x0200; compare/update stream write at 0x0204. Records remain reserved/staged until matching burst-complete acknowledgement.
- `PARA_ASIL_TARGET`: default 0, no safety mechanisms. 1 adds the ASIL B set and 2 the ASIL D set; both need `PARA_ASYNC` 0. The safety targets are estimates, not a certification.
- Output: compare, PWM, and independent one-pulse operation with boundary-committed preload values.

The canonical ASYNC_CSR sheet is in `m_timer_CSR_async_v0.22.xlsx`. The DMA interface is two 4-phase level req/ack pairs. Software enables each group with `cap_en` or `cmp_en` and recovers from an error with `cap_clr` or `cmp_clr`.

## Safety builds (since v0.23)

With `PARA_ASIL_TARGET` 0 connect the code inputs `i_apb_a_code` and `i_apb_w_code` to 0; the new outputs stay 0. With 1 or 2:

- The bus manager sends the two codes and checks `o_apb_r_code` (specification section 6.5). Each APB access has one more wait state.
- The SoC reads both alarm rails and supplies the clock monitor, the reset monitor and the start-up test (section 18.3).
- Any alarm sets the timer pins to the levels in `tmr_safe_lvl` until software clears `tmr_alm`.
- Software tests each checker with `tmr_err_key` and `tmr_err_inj` (section 18.4).

### Safety analysis (v0.9, 2026-12-29)

The ISO 26262:2018 analysis is written from the RTL. The scores include the external clock monitor, reset monitor and start-up test. Each number is the result of the weakest safety goal.

| Item | ASIL B (`PARA_ASIL_TARGET` 1) | ASIL D (`PARA_ASIL_TARGET` 2) |
|---|---|---|
| Safety specification | [timer_asil_b_safety_spec.md](safety/timer_asil_b_safety_spec.md) | [timer_asil_d_safety_spec.md](safety/timer_asil_d_safety_spec.md) |
| FMEDA | [timer_asil_b_fmeda.xlsx](safety/timer_asil_b_fmeda.xlsx) | [timer_asil_d_fmeda.xlsx](safety/timer_asil_d_fmeda.xlsx) |
| Protection diagrams | [timer_asil_b_safety.drawio](safety/timer_asil_b_safety.drawio) | [timer_asil_d_safety.drawio](safety/timer_asil_d_safety.drawio) |
| Safety manual | [timer_asil_b_safety_manual.md](safety/timer_asil_b_safety_manual.md) | [timer_asil_d_safety_manual.md](safety/timer_asil_d_safety_manual.md) |
| SPFM, permanent / transient faults | 98.12 % / 98.44 % (limit 90 %) | 99.63 % / 99.79 % (limit 99 %) |
| LFM | 91.84 % (limit 60 %) | 91.77 % (limit 90 %) |
| PMHF | 0.072 FIT (limit 10 FIT) | 0.010 FIT (limit 1 FIT) |
| Result | PASS (estimate) | PASS (estimate) |

## Changes that software and integration must handle (v0.22)

- Set `tmr_dma_cfg.cap_en` or `cmp_en` to get DMA requests. Both reset to 0.
- Each start of the timer loads the start count. The count does not continue from its old value.
- Connect the new input `i_dbg_halt`, or tie it low.
- Timer outputs change one timer clock later than in v0.21.

## Tiếng Việt

Thư mục này chứa đặc tả Timer và workbook CSR. Timer dùng một counter chung cho 1–8 kênh, hỗ trợ giá trị thời gian 32 hoặc 64 bit, capture, compare, PWM, one-pulse, APB4, interrupt và DMA request/ack.

### Tệp

| Tệp | Mục đích |
|---|---|
| `VLSIT_TIMER_HDS.md` | Đặc tả kiến trúc, giao diện, CSR, verification và các quyết định. Phiên bản hiện tại: v0.30, sửa BUG-005 (cạnh capture ngay sau khi đọc FIFO kênh đang đầy), thêm độ phủ mã và các test tình huống biên. |
| `m_timer_CSR_async_v0.22.xlsx` | Workbook CSR của RTL hiện tại; sheet `ASYNC_CSR` là nguồn định nghĩa thanh ghi, `CSR` là bản đồng bộ tương ứng. |
| `rtl/` | RTL của Timer và CSR sinh bằng APB-CSR-Generator v3.7; dùng `rtl/filelist.f`. |
| `verification/code_coverage/` | Độ phủ mã của 22 cấu hình: script, kết quả và danh sách loại trừ kèm lý do của từng mục. |
| `verification/env/` | Test mức top `tb_timer_top.sv` với mô hình tham chiếu `tb_timer_model.sv` và `run_timer_top.py` (`make verify`) và test khối DMA cho record 32 bit (`make dma`). |
| `safety/` | Phân tích an toàn ISO 26262 v0.9 cho ASIL B và ASIL D: đặc tả an toàn, workbook FMEDA, sơ đồ bảo vệ và safety manual cho người tích hợp. |
| `sdc/m_vlsit_timer.sdc` | Mẫu ràng buộc timing. Chu kỳ clock mặc định là 1.667 ns (600 MHz). |
| `spec/figures/`, `research/` | Waveform và tài liệu tham chiếu. |

### Phân tích an toàn (v0.9, 2026-12-29)

Phân tích ISO 26262:2018 được viết từ RTL. Điểm số có tính bộ giám sát clock, bộ giám sát reset và self-test khởi động ở bên ngoài IP. Mỗi số là kết quả của mục tiêu an toàn yếu nhất.

| Mục | ASIL B (`PARA_ASIL_TARGET` 1) | ASIL D (`PARA_ASIL_TARGET` 2) |
|---|---|---|
| Đặc tả an toàn | [timer_asil_b_safety_spec.md](safety/timer_asil_b_safety_spec.md) | [timer_asil_d_safety_spec.md](safety/timer_asil_d_safety_spec.md) |
| FMEDA | [timer_asil_b_fmeda.xlsx](safety/timer_asil_b_fmeda.xlsx) | [timer_asil_d_fmeda.xlsx](safety/timer_asil_d_fmeda.xlsx) |
| Sơ đồ bảo vệ | [timer_asil_b_safety.drawio](safety/timer_asil_b_safety.drawio) | [timer_asil_d_safety.drawio](safety/timer_asil_d_safety.drawio) |
| Safety manual | [timer_asil_b_safety_manual.md](safety/timer_asil_b_safety_manual.md) | [timer_asil_d_safety_manual.md](safety/timer_asil_d_safety_manual.md) |
| SPFM, lỗi vĩnh viễn / tạm thời | 98,12 % / 98,44 % (ngưỡng 90 %) | 99,63 % / 99,79 % (ngưỡng 99 %) |
| LFM | 91,84 % (ngưỡng 60 %) | 91,77 % (ngưỡng 90 %) |
| PMHF | 0,072 FIT (ngưỡng 10 FIT) | 0,010 FIT (ngưỡng 1 FIT) |
| Kết quả | ĐẠT (ước tính) | ĐẠT (ước tính) |

### Trạng thái

CSR lấy từ workbook v0.22 với 107 thanh ghi (58 dòng) và 488 port. `PARA_ASIL_TARGET` mặc định là 0 (không có cơ chế an toàn); 1 là bộ ASIL B, 2 là bộ ASIL D, cả hai cần `PARA_ASYNC` = 0. Với giá trị 0, nối `i_apb_a_code` và `i_apb_w_code` xuống 0. Phần mềm phải đặt `cap_en` hoặc `cmp_en` để có DMA request; mỗi lần start, counter nạp lại giá trị đầu; cổng mới `i_dbg_halt` phải được nối hoặc tie xuống 0; output trễ thêm một chu kỳ clock timer. WF-001 đến WF-013 đã được vẽ lại từ mô phỏng RTL và được duyệt ngày 2026-12-25. Tần số mục tiêu là 600 MHz, chưa được xác nhận bằng synthesis hoặc STA.
