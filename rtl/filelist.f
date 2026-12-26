# Master filelist: union of active synthesizable RTL profiles for this IP.
# Select the required top module and profile-specific defines at the tool invocation.
# Paths are relative to this file; invoke the simulator from this directory.
# Synthesis with VLSIT_SYNTHESIS defined also needs the cells ../../000_Common/rtl_cells/VLSIT_CELL_*.sv.
../../000_Common/rtl_lib/m_vlsit_afifo_cell_sync.sv
../../000_Common/rtl_lib/m_vlsit_rst_sync.sv
../../002_SyncFIFO/rtl/m_vlsit_sfifo_mem.sv
../../002_SyncFIFO/rtl/m_vlsit_sfifo_rd.sv
../../002_SyncFIFO/rtl/m_vlsit_sfifo_wr.sv
csr/RTL/m_vlsit_csr_sync.sv
csr/RTL/m_vlsit_csr_timer.sv
m_vlsit_timer_clk_rst.sv
m_vlsit_timer_pin_sync.sv
m_vlsit_timer_csr_map.sv
m_vlsit_timer_input_filter.sv
m_vlsit_timer_inc_match.sv
m_vlsit_timer_rr_search.sv
m_vlsit_timer_counter.sv
m_vlsit_timer_timing_stage.sv
m_vlsit_timer_channel.sv
m_vlsit_timer_pwm_input.sv
m_vlsit_timer_core.sv
m_vlsit_timer_fifo_ctrl.sv
m_vlsit_timer_apb_stream.sv
m_vlsit_timer_dma.sv
m_vlsit_timer_ctrl.sv
m_vlsit_timer_rec_mem.sv
m_vlsit_timer_rec_path.sv
m_vlsit_timer_safe_out.sv
# Safety mechanisms, used with PARA_ASIL_TARGET 1 or 2
m_vlsit_timer_crc8.sv
m_vlsit_timer_bus_edc.sv
m_vlsit_timer_read_code.sv
m_vlsit_timer_csr_edc.sv
m_vlsit_timer_rec_gen.sv
m_vlsit_timer_rec_chk.sv
m_vlsit_timer_delay2.sv
m_vlsit_timer_dcls_cmp.sv
m_vlsit_timer_dcls_core.sv
m_vlsit_timer_dcls_ctrl.sv
m_vlsit_timer_wdt.sv
m_vlsit_timer_cap_dup.sv
m_vlsit_timer_fault.sv
m_vlsit_timer_err_inj.sv
m_vlsit_timer.sv
