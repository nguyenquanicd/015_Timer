# Master filelist: union of active synthesizable RTL profiles for this IP.
# Select the required top module and profile-specific defines at the tool invocation.
# Paths are relative to this file; invoke the simulator from this directory.
# Synthesis with VLSIT_SYNTHESIS defined also needs the cells ../../000_Common/rtl_cells/VLSIT_CELL_*.sv.
../../000_Common/rtl_lib/m_vlsit_afifo_cell_sync.sv
../../000_Common/rtl_lib/m_vlsit_rst_sync.sv
../../002_SyncFIFO/rtl/m_vlsit_sfifo_mem.sv
../../002_SyncFIFO/rtl/m_vlsit_sfifo_rd.sv
../../002_SyncFIFO/rtl/m_vlsit_sfifo_wr.sv
../../002_SyncFIFO/rtl/m_vlsit_sfifo_top.sv
csr/RTL/m_vlsit_csr_sync.sv
csr/RTL/m_vlsit_csr_timer.sv
m_vlsit_timer_input_filter.sv
m_vlsit_timer_capture_fifo.sv
m_vlsit_timer_record_fifo.sv
m_vlsit_timer_inc_match.sv
m_vlsit_timer_rr_search.sv
m_vlsit_timer_counter.sv
m_vlsit_timer_timing_stage.sv
m_vlsit_timer_channel.sv
m_vlsit_timer_pwm_input.sv
m_vlsit_timer_apb_stream.sv
m_vlsit_timer_dma.sv
m_vlsit_timer.sv
