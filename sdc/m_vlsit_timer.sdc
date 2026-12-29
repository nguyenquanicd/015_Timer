# Project      : Timer IP
# Author       : Nguyen Quan (user)
# Date         : 2026-12-29
# Description  : Constraint template of m_vlsit_timer (specification v0.29).
#
# The clock target is 600 MHz. Times are in ns. Set TIMER_ASYNC before you source this file;
# set the other variables only to change their defaults.
#   TIMER_ASYNC      1 when PARA_ASYNC=1, otherwise 0
#   APB_PERIOD       period of i_clk_apb; default 1.667
#   TIMER_PERIOD     period of i_clk_timer (used only when TIMER_ASYNC is 1); default 1.667
#   IO_FRACTION      part of the period used outside the IP; default 0.6
# This file was run in OpenSTA for TIMER_ASYNC 0 and 1, with a generated library (specification 13).
# Check that every get_cells call finds its registers
# after synthesis, because a tool can rename or merge them.

if {![info exists TIMER_ASYNC]} { error "Set TIMER_ASYNC to 0 or 1" }
if {![info exists APB_PERIOD]}  { set APB_PERIOD 1.667 }
if {![info exists TIMER_PERIOD]} { set TIMER_PERIOD 1.667 }
if {![info exists IO_FRACTION]} { set IO_FRACTION 0.6 }

# ---------------------------------------------------------------- clocks
if {$TIMER_ASYNC} {
  create_clock -name CLK_APB   -period $APB_PERIOD   [get_ports i_clk_apb]
  create_clock -name CLK_TIMER -period $TIMER_PERIOD [get_ports i_clk_timer]
  set tmr_clk CLK_TIMER
  set tmr_per $TIMER_PERIOD
} else {
  # Both ports are the same physical net.
  create_clock -name CLK_APB -period $APB_PERIOD [get_ports {i_clk_apb i_clk_timer}]
  set tmr_clk CLK_APB
  set tmr_per $APB_PERIOD
}

# ---------------------------------------------------------------- interfaces
set apb_in  [get_ports {i_psel_apb i_penable_apb i_pwrite_apb i_paddr_apb[*] i_pwdata_apb[*] i_pstrb_apb[*] i_pprot_apb[*] i_apb_a_code[*] i_apb_w_code[*]}]
set apb_out [get_ports {o_pready_apb o_prdata_apb[*] o_pslverr_apb o_apb_r_code[*]}]
set_input_delay  [expr {$IO_FRACTION * $APB_PERIOD}] -clock CLK_APB $apb_in
set_output_delay [expr {$IO_FRACTION * $APB_PERIOD}] -clock CLK_APB $apb_out
set_input_delay  [expr {$IO_FRACTION * $tmr_per}] -clock $tmr_clk [get_ports {i_dma_cap_ack i_dma_cmp_ack}]
set_output_delay [expr {$IO_FRACTION * $tmr_per}] -clock $tmr_clk [get_ports {o_dma_cap_req o_dma_cmp_req o_irq_timer o_timer_ch[*] o_safety_alarm_p o_safety_alarm_n}]
# Address and select choose the block that answers, without a flop when PARA_ASIL_TARGET is 0. APB
# holds them from the SETUP phase to the end of the transfer, and the manager reads the response in
# the ACCESS phase only, so these paths have two clocks. PENABLE has no such path. Paths from the
# same ports to flops keep one clock. With PARA_ASIL_TARGET 1 or 2 no such path exists.
set apb_held [get_ports {i_psel_apb i_paddr_apb[*]}]
set apb_resp [get_ports {o_pready_apb o_prdata_apb[*] o_pslverr_apb}]
set_multicycle_path 2 -setup -from $apb_held -to $apb_resp
set_multicycle_path 1 -hold  -from $apb_held -to $apb_resp
# Observation outputs for the clock and reset monitors of the SoC: no timing relation to the clocks.
set_false_path -to [get_ports {o_clk_timer_mon o_rst_n_apb_mon o_rst_n_timer_mon}]

# Asynchronous inputs: each one ends at a synchronizer cell.
set_false_path -from [get_ports {i_capture_ch[*] i_dbg_halt i_rst_n_apb i_rst_n_timer}]

# First flop of each synchronizer that has two separate flops. Half a period stays free, so that an
# unstable first flop can settle before the second flop samples it.
set sync1 [get_cells -hierarchical -regexp {.*u_dont_touch_dff_0([/.].*)?}]
set_max_delay [expr {0.5 * $tmr_per}] -from $sync1 -to [get_clocks $tmr_clk]
if {$TIMER_ASYNC} { set_max_delay [expr {0.5 * $APB_PERIOD}] -from $sync1 -to [get_clocks CLK_APB] }

# ---------------------------------------------------------------- clock crossings (PARA_ASYNC=1)
# Do not use set_clock_groups or a false path between the clocks: the data buses below are
# qualified by a synchronized request, so their delay needs a limit. The two-stage synchronizer
# gives the data at least one destination period more than the request.
if {$TIMER_ASYNC} {
  # APB to timer: stream payload and port selection, CSR address, data and strobes; request bits.
  set a2t [get_cells -hierarchical -regexp {.*(reg_payload_apb|reg_cap_sel_apb|reg_cmp_sel_apb|reg_req_toggle_apb|reg_rd_req|reg_wr_req|reg_addr|reg_wdata|reg_wstrb)(_reg)?(\[[0-9]+\])?}]
  set_max_delay $TIMER_PERIOD -from $a2t -to [get_clocks CLK_TIMER]
  set_false_path -hold -from $a2t -to [get_clocks CLK_TIMER]

  # Timer to APB: stream response (drives PRDATA and PSLVERR directly), CSR read data, acknowledges.
  # reg_timer_req_seen always equals reg_ack_toggle_timer; synthesis can merge them under one name.
  set t2a [get_cells -hierarchical -regexp {.*(reg_response_timer|reg_ack_toggle_timer|reg_timer_req_seen|reg_rdata|reg_rd_req_reg_dly|reg_wr_req_reg_dly)(_reg)?(\[[0-9]+\])?}]
  set_max_delay $APB_PERIOD -from $t2a -to [get_clocks CLK_APB]
  set_false_path -hold -from $t2a -to [get_clocks CLK_APB]

  # The reset synchronizer of the stream toggles in the APB clock takes the timer reset.
  set rst_src [get_cells -hierarchical -regexp {.*u_timer_rst_sync([/.].*)?}]
  set rst_tgl [get_cells -hierarchical -regexp {.*u_tgl_rst_sync([/.].*)?}]
  set_false_path -from $rst_src -to $rst_tgl
}
