| Configuration | Line, all points | Line | Expression, all points | Expression | Toggle, all points | Toggle |
|---|---|---|---|---|---|---|
| `w32_a0_c1_o1_s0` | 88.70 % | 768/768 = **100.00 %** | 76.94 % | 1804/1804 = **100.00 %** | 66.79 % | 57780/57825 = **99.92 %** |
| `w32_a0_c1_o8_s1` | 92.03 % | 922/922 = **100.00 %** | 82.38 % | 2898/2904 = **99.79 %** | 66.58 % | 82538/82788 = **99.70 %** |
| `w32_a0_c3_o2_s0` | 90.03 % | 780/780 = **100.00 %** | 78.90 % | 1850/1850 = **100.00 %** | 69.97 % | 60551/60551 = **100.00 %** |
| `w32_a0_c3_o2_s2` | 92.38 % | 934/934 = **100.00 %** | 77.83 % | 2938/2939 = **99.97 %** | 48.12 % | 59330/59338 = **99.99 %** |
| `w32_a0_c4_o4_s0` | 90.03 % | 780/780 = **100.00 %** | 79.79 % | 1871/1871 = **100.00 %** | 72.24 % | 62548/62548 = **100.00 %** |
| `w32_a0_c4_o4_s1` | 92.03 % | 922/922 = **100.00 %** | 78.73 % | 2895/2895 = **100.00 %** | 52.29 % | 63501/63501 = **100.00 %** |
| `w32_a0_c4_o4_s2` | 92.38 % | 934/934 = **100.00 %** | 79.37 % | 2975/2975 = **100.00 %** | 52.91 % | 65827/65827 = **100.00 %** |
| `w32_a0_c5_o3_s0` | 90.03 % | 780/780 = **100.00 %** | 80.34 % | 1884/1884 = **100.00 %** | 72.62 % | 62861/62861 = **100.00 %** |
| `w32_a0_c8_o1_s2` | 92.38 % | 934/934 = **100.00 %** | 84.83 % | 3089/3089 = **100.00 %** | 68.25 % | 86644/86649 = **99.99 %** |
| `w32_a0_c8_o8_s0` | 90.03 % | 780/780 = **100.00 %** | 81.91 % | 1921/1921 = **100.00 %** | 77.62 % | 67267/67268 = **100.00 %** |
| `w32_a0_c8_o8_s2` | 92.38 % | 934/934 = **100.00 %** | 84.78 % | 3087/3087 = **100.00 %** | 69.03 % | 87767/87767 = **100.00 %** |
| `w32_a1_c1_o8_s0` | 90.66 % | 799/799 = **100.00 %** | 80.65 % | 1919/1919 = **100.00 %** | 75.37 % | 65397/65803 = **99.38 %** |
| `w32_a1_c4_o4_s0` | 90.66 % | 799/799 = **100.00 %** | 80.23 % | 1909/1909 = **100.00 %** | 72.35 % | 62730/62730 = **100.00 %** |
| `w32_a1_c6_o7_s0` | 90.66 % | 799/799 = **100.00 %** | 81.86 % | 1948/1948 = **100.00 %** | 75.44 % | 65441/65493 = **99.92 %** |
| `w64_a0_c1_o1_s1` | 91.09 % | 916/916 = **100.00 %** | 76.75 % | 3108/3108 = **100.00 %** | 44.68 % | 65200/65362 = **99.75 %** |
| `w64_a0_c2_o5_s0` | 90.20 % | 786/786 = **100.00 %** | 79.53 % | 1869/1869 = **100.00 %** | 78.14 % | 82619/82963 = **99.59 %** |
| `w64_a0_c4_o4_s0` | 90.20 % | 786/786 = **100.00 %** | 80.00 % | 1880/1880 = **100.00 %** | 78.43 % | 82921/82922 = **100.00 %** |
| `w64_a0_c4_o4_s2` | 92.50 % | 940/940 = **100.00 %** | 82.98 % | 3246/3246 = **100.00 %** | 64.07 % | 97987/97987 = **100.00 %** |
| `w64_a0_c7_o6_s2` | 92.50 % | 940/940 = **100.00 %** | 88.69 % | 3319/3322 = **99.91 %** | 80.20 % | 124343/124343 = **100.00 %** |
| `w64_a0_c8_o8_s1` | 92.16 % | 928/928 = **100.00 %** | 89.90 % | 3202/3202 = **100.00 %** | 87.02 % | 132917/132917 = **100.00 %** |
| `w64_a1_c4_o4_s0` | 90.82 % | 805/805 = **100.00 %** | 80.40 % | 1917/1918 = **99.95 %** | 78.50 % | 83103/83104 = **100.00 %** |
| `w64_a1_c8_o1_s0` | 90.82 % | 805/805 = **100.00 %** | 82.61 % | 1970/1970 = **100.00 %** | 84.27 % | 89204/89216 = **99.99 %** |

| Category | Line | Expression | Toggle | Reason |
|---|---|---|---|---|
| CONST | 0 | 0 | 710777 | The bit has one value in this build: every flop starts at its reset value, every input takes 0 and 1, and the values are propagated to a fixed point. The bit is tied by the parameters. |
| CONST-T0 | 0 | 0 | 41065 | As CONST. The simulator counts the step from its start value to the constant at time 0, which is no activity of the design, or a safety test forced the bit. |
| NEVER-TRUE | 1248 | 10663 | 0 | The condition of the row or branch is 0 for every reachable value of its signals (same fixed point). |
| DEAD-BRANCH | 8 | 8 | 0 | The point is inside the begin-end body of a branch that is proved to be never taken in this build (NEVER-TRUE, PROOF or PROOF-APB for the branch itself). |
| PROOF | 325 | 1269 | 77549 | Model check (IC3/PDR or SAT on the free flops): from reset and with any input, the bit never leaves its reset value or the condition is never true. This holds without a hardware fault; points of the safety checks that a fault reaches are hit by the fault tests and stay in the result. |
| PROOF-APB | 0 | 0 | 330 | As PROOF, with inputs that follow the APB protocol: SETUP lasts one clock, ACCESS follows it, and the request does not change before PREADY. An illegal APB master could reach the point. |
| FULL-CASE | 44 | 0 | 0 | The default branch of a selection in which every value has a branch of its own. |
| SIM-MODEL | 1012 | 308 | 3344 | Simulation model of metastability in a synchronizer cell, under `ifndef VLSIT_SYNTHESIS. It is not in the netlist. |
| ELAB | 800 | 140 | 0 | Function or table that is evaluated with parameters and generate indexes only. It gives constants and has no signal as input, so no stimulus changes it. |

Points that no test reaches and that are not excluded:

| Kind | Module | Line | Point | Configurations |
|---|---|---|---|---|
| toggle | `m_vlsit_timer` | 178 | `w_stage_data` (4) | w32_a0_c1_o1_s0 w64_a1_c8_o1_s0 |
| toggle | `m_vlsit_timer` | 201 | `w_queue_head` (6) | w32_a0_c1_o8_s1 w32_a1_c1_o8_s0 |
| toggle | `m_vlsit_timer` | 202 | `w_burst_rec` (10) | w32_a0_c1_o8_s1 w32_a1_c1_o8_s0 |
| toggle | `m_vlsit_timer` | 547 | `gen_no_safety.w_unused_safety` (2) | w32_a1_c1_o8_s0 |
| toggle | `m_vlsit_timer` | 561 | `gen_safety.w_cfg_code` (2) | w32_a0_c8_o1_s2 w64_a0_c1_o1_s1 |
| expr | `m_vlsit_timer_cap_dup` | 57 | `(i_capture_sync[6]==0 && w_dup_sync==1 && (i_inj_idx == 32'sh6)==0) => 1` (1) | w64_a0_c7_o6_s2 |
| toggle | `m_vlsit_timer_core` | 167 | `w_tout_active` (959) | w32_a0_c1_o8_s1 w32_a1_c1_o8_s0 w32_a1_c6_o7_s0 w64_a0_c2_o5_s0 |
| expr | `m_vlsit_timer_core` | 369 | `(w_ch_available[1]==1 && w_timer_run==1 && (w_ch_mode[(32'h3 * 32'sh1)[4:0]+:3] == LPARA_MODE_OPM[2:0])==1 && o_opm_busy[1]==0 && o_opm_armed[1]==1 && (w_ch_edge_sel[(32'h2 * 32'sh1)[3:0]+:2] == LPARA_EDGE_FALL[1:0])==1 && w_trigger_falling[1]==1) => 1` (1) | w32_a0_c1_o8_s1 |
| expr | `m_vlsit_timer_core` | 369 | `(w_ch_available[7]==1 && w_timer_run==1 && (w_ch_mode[(32'h3 * 32'sh7)[4:0]+:3] == LPARA_MODE_OPM[2:0])==1 && o_opm_busy[7]==0 && o_opm_armed[7]==1 && (w_ch_edge_sel[(32'h2 * 32'sh7)[3:0]+:2] == LPARA_EDGE_RISE[1:0])==1 && w_trigger_rising[7]==1) => 1` (1) | w32_a0_c1_o8_s1 |
| expr | `m_vlsit_timer_core` | 369 | `(w_ch_available[0]==1 && w_timer_run==1 && (w_ch_mode[(32'h3 * 32'sh0)[4:0]+:3] == LPARA_MODE_OPM[2:0])==1 && o_opm_busy[0]==0 && o_opm_armed[0]==1 && (w_ch_edge_sel[(32'h2 * 32'sh0)[3:0]+:2] == LPARA_EDGE_FALL[1:0])==1 && w_trigger_falling[0]==1) => 1` (1) | w64_a0_c7_o6_s2 |
| expr | `m_vlsit_timer_core` | 369 | `(w_ch_available[2]==1 && w_timer_run==1 && (w_ch_mode[(32'h3 * 32'sh2)[4:0]+:3] == LPARA_MODE_OPM[2:0])==1 && o_opm_busy[2]==0 && o_opm_armed[2]==1 && (w_ch_edge_sel[(32'h2 * 32'sh2)[3:0]+:2] == LPARA_EDGE_RISE[1:0])==1 && w_trigger_rising[2]==1) => 1` (1) | w64_a1_c4_o4_s0 |
| toggle | `m_vlsit_timer_csr_edc` | 60 | `o_code` (2) | w32_a0_c8_o1_s2 w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_csr_edc` | 75 | `w_code` (2) | w32_a0_c8_o1_s2 w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_csr_edc` | 318 | `gen_reg_code[66].gen_store.reg_code` (2) | w32_a0_c8_o1_s2 w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_ctrl` | 100 | `o_stage_data` (4) | w32_a0_c1_o1_s0 w64_a1_c8_o1_s0 |
| toggle | `m_vlsit_timer_dcls_core` | 152 | `w_pi_w1c` (12) | w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_dcls_core` | 154 | `w_pi_w1c_dly` (12) | w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_delay2` | 23 | `i_data` (8) | w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_delay2` | 24 | `o_data` (8) | w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_delay2` | 27 | `reg_data_d1` (8) | w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_delay2` | 28 | `reg_data_d2` (8) | w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_dma` | 51 | `o_cmp_record` (4) | w32_a0_c1_o1_s0 w64_a1_c8_o1_s0 |
| toggle | `m_vlsit_timer_dma` | 161 | `reg_cmp_tag` (4) | w32_a0_c1_o1_s0 w64_a1_c8_o1_s0 |
| toggle | `m_vlsit_timer_dma` | 192 | `w_cmp_record_input` (4) | w32_a0_c1_o1_s0 w64_a1_c8_o1_s0 |
| toggle | `m_vlsit_timer_pwm_input` | 48 | `reg_elapsed` (129) | w32_a0_c1_o1_s0 w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_read_code` | 35 | `i_cfg_code` (2) | w32_a0_c8_o1_s2 w64_a0_c1_o1_s1 |
| toggle | `m_vlsit_timer_read_code` | 39 | `i_queue_head` (2) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_read_code` | 43 | `i_burst_rec` (4) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_read_code` | 58 | `w_head_word` (2) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_read_code` | 60 | `w_head_code` (2) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_rec_chk` | 27 | `i_burst_rec` (4) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_rec_chk` | 34 | `i_queue_head` (2) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_rec_chk` | 74 | `reg_cap_seq` (8) | w32_a0_c3_o2_s2 |
| toggle | `m_vlsit_timer_rec_chk` | 79 | `w_burst_ch` (4) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_rec_chk` | 80 | `w_head_ch` (2) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_rec_chk` | 82 | `w_head_word` (4) | w32_a0_c1_o8_s1 |
| expr | `m_vlsit_timer_rec_chk` | 112 | `((w_burst_ch == 32'sh0)==0 && (w_head_ch == 32'sh0)==0) => 0` (1) | w32_a0_c1_o8_s1 |
| expr | `m_vlsit_timer_rec_chk` | 112 | `(i_burst_done==1 && (w_burst_ch == 32'sh3)==1) => 1` (2) | w32_a0_c1_o8_s1 w32_a0_c3_o2_s2 |
| expr | `m_vlsit_timer_rec_chk` | 112 | `(i_burst_done==1 && (w_burst_ch == 32'sh4)==1) => 1` (1) | w32_a0_c1_o8_s1 |
| expr | `m_vlsit_timer_rec_chk` | 112 | `(i_burst_done==1 && (w_burst_ch == 32'sh5)==1) => 1` (1) | w32_a0_c1_o8_s1 |
| expr | `m_vlsit_timer_rec_chk` | 112 | `(i_burst_done==1 && (w_burst_ch == 32'sh7)==1) => 1` (1) | w64_a0_c7_o6_s2 |
| toggle | `m_vlsit_timer_rec_mem` | 42 | `o_queue_head` (4) | w32_a0_c1_o8_s1 w32_a1_c1_o8_s0 |
| toggle | `m_vlsit_timer_rec_mem` | 48 | `o_burst_rec` (4) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_rec_mem` | 51 | `i_stage_data` (4) | w32_a0_c1_o1_s0 w64_a1_c8_o1_s0 |
| toggle | `m_vlsit_timer_rec_mem` | 63 | `reg_burst` (27) | w32_a0_c1_o8_s1 w32_a0_c8_o8_s0 w32_a1_c1_o8_s0 w64_a0_c1_o1_s1 w64_a0_c4_o4_s0 w64_a1_c4_o4_s0 |
| toggle | `m_vlsit_timer_rec_path` | 32 | `i_burst_rec` (10) | w32_a0_c1_o8_s1 w32_a1_c1_o8_s0 |
| toggle | `m_vlsit_timer_rec_path` | 38 | `i_queue_head` (2) | w32_a0_c1_o8_s1 |
| toggle | `m_vlsit_timer_rec_path` | 52 | `w_word` (10) | w32_a0_c1_o8_s1 w32_a1_c1_o8_s0 |
