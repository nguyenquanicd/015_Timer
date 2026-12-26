# Configurable Multi-Channel Timer IP

## IP overview and status

Configurable timer IP with capture, compare, pulse-width modulation, one-pulse, APB, and direct-memory-access request/acknowledge functions.

**Status (2026-12-24, specification v0.22):** Verilator lint gives 0 errors and 18 or 19 warnings, depending on the configuration; they are in the common library and the generated CSR file. The VLSIT rule check gives 0 errors. The directed top-level test passes in six configurations. CDC, RDC, formal, synthesis, timing analysis and coverage were not run.

## Standard directory structure

~~~text
<IP>/
├── README.md             Overall IP description and current status
├── LICENSE               Usage terms and retained upstream notices
├── spec/
│   ├── README.md          Index of key specifications, registers, and figures
│   └── spec/figures/           Block diagrams, waveforms, and specification figures
├── rtl/                   Active synthesizable RTL; the sole filelist is filelist.f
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

**Trạng thái (2026-12-24, đặc tả v0.22):** Verilator lint có 0 lỗi và 18 hoặc 19 cảnh báo tùy cấu hình; các cảnh báo này nằm trong thư viện dùng chung và file CSR sinh tự động. VLSIT rule check có 0 lỗi. Test có hướng ở mức top đạt trong sáu cấu hình. Chưa chạy CDC, RDC, formal, synthesis, phân tích timing và coverage.

## Cấu trúc thư mục chuẩn

~~~text
<IP>/
├── README.md             Mô tả IP và trạng thái có bằng chứng
├── LICENSE               Điều khoản sử dụng và thông báo nguồn
├── spec/
│   ├── README.md          Chỉ mục đặc tả, thanh ghi và hình vẽ chính
│   └── spec/figures/           Sơ đồ khối, waveform và hình của đặc tả
├── rtl/                   RTL tổng hợp được; filelist duy nhất là filelist.f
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
| `VLSIT_TIMER_HDS.md` | Normative design contract, architecture, CSR programming flow, application benefits, port/clock details, verification plan, assumptions, decisions, and revision history. Current revision: v0.23. It adds the safety features (`PARA_ASIL_TARGET`) as a specification only; the RTL implements v0.22. |
| `m_timer_CSR_async_v0.21.xlsx` | Current review CSR workbook. The generated CSR RTL still comes from `m_timer_CSR_async_v0.20.xlsx`, which has no safety registers. `ASYNC_CSR` is the canonical register definition; `CSR` mirrors it for the direct synchronous generator branch. The register map ends at 0x01AC. DMA stream ports are at 0x0200 and 0x0204. |
| `rtl/` | Timer RTL and the CSR generated by APB-CSR-Generator v3.7; use `rtl/filelist.f`. |
| `verification/env/` | Top-level test `tb_timer_top.sv` with `run_timer_top.py` (`make verify`), and the DMA block test `verificationtb_timer_dma_reqack.sv` for 32-bit records (`make dma`). |
| `sdc/m_vlsit_timer.sdc` | Constraint template. The default clock period is 1.667 ns (600 MHz). |
| `spec/figures/` | WaveJSON and rendered timing diagrams referenced by the HDS. |
| `reference/` | Source documents used for DMA protocol and commercial timer behavior references. |

## Current design baseline

- `PARA_CAPTURE_COUNT` and `PARA_OUTPUT_COUNT`: 1–8 each, default 4 (pin bus widths of `i_capture_ch` and `o_timer_ch`).
- `PARA_COUNTER_WIDTH`: 32 or 64, default 32; all timing quantities use this width except the 16-bit prescaler.
- `PARA_ASYNC`: default 0; synchronous mode requires APB and Timer clocks to use the same physical net. Value 1 selects asynchronous APB/Timer clock crossing.
- APB4 control/status path: 32-bit data, 16-bit local address.
- Capture: one two-stage synchronizer/filter per input and a four-entry timestamp FIFO per implemented channel.
- DMA: separate capture and compare/update request groups; one to four tagged records per independent programmed burst.
- DMA APB ports: capture stream read at 0x0200; compare/update stream write at 0x0204. Records remain reserved/staged until matching burst-complete acknowledgement.
- Output: compare, PWM, and independent one-pulse operation with boundary-committed preload values.

The canonical ASYNC_CSR sheet is in `m_timer_CSR_async_v0.21.xlsx`; the RTL still has the registers of v0.20. The DMA interface is two 4-phase level req/ack pairs. Software enables each group with `cap_en` or `cmp_en` and recovers from an error with `cap_clr` or `cmp_clr`.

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
| `VLSIT_TIMER_HDS.md` | Đặc tả kiến trúc, giao diện, CSR, verification và các quyết định. Phiên bản hiện tại: v0.23, thêm các tính năng an toàn (`PARA_ASIL_TARGET`) ở mức đặc tả; RTL vẫn theo v0.22. |
| `m_timer_CSR_async_v0.21.xlsx` | Workbook CSR (RTL hiện tại vẫn sinh từ v0.20); sheet `ASYNC_CSR` là nguồn định nghĩa thanh ghi, `CSR` là bản đồng bộ tương ứng. |
| `rtl/` | RTL của Timer và CSR sinh bằng APB-CSR-Generator v3.7; dùng `rtl/filelist.f`. |
| `verification/env/` | Test mức top `tb_timer_top.sv` với `run_timer_top.py` (`make verify`) và test khối DMA cho record 32 bit (`make dma`). |
| `sdc/m_vlsit_timer.sdc` | Mẫu ràng buộc timing. Chu kỳ clock mặc định là 1.667 ns (600 MHz). |
| `spec/figures/`, `reference/` | Waveform và tài liệu tham chiếu. |

### Trạng thái

CSR lấy từ workbook v0.20 với 99 thanh ghi và 543 port. Phần mềm phải đặt `cap_en` hoặc `cmp_en` để có DMA request; mỗi lần start, counter nạp lại giá trị đầu; cổng mới `i_dbg_halt` phải được nối hoặc tie xuống 0; output trễ thêm một chu kỳ clock timer. WF-001 đến WF-013 đã được vẽ lại từ mô phỏng RTL và được duyệt ngày 2026-12-25. Tần số mục tiêu là 600 MHz, chưa được xác nhận bằng synthesis hoặc STA.
