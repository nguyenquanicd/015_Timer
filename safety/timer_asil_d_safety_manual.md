# TIMER_ASIL_D Safety Manual

For the integrator of this element. The analysis behind it is in the safety specification and the FMEDA workbook.

| Item | Value |
|---|---|
| Version / date | 0.9 / 2026-12-29 |
| Capability | ASIL D |
| Development | Safety Element out of Context (SEooC) |
| Configuration | CFG-3 ASIL D set |
| Result | PASS (estimate, not for sign-off) |
| PMHF of the weakest goal | 0.0102 FIT |
| Share of the item target used as budget | 10.00 % |
| Operating hours | 10000 |
| Multiple-point fault detection interval | NOT STATED |

## 1. Safety goals and safe states

| Goal | Text | ASIL | Status | Safe state | FTTI (ms) |
|---|---|---|---|---|---|
| SG-01 | The IP shall not drive a wrong output waveform without an indication. | D | assumed | each timer pin at its programmed safe level, driven by the IP itself, and the alarm active | 10 |
| SG-02 | The IP shall not deliver a wrong or lost measurement result without an indication. | D | assumed | the result is marked as an error, and the alarm active | 10 |
| SG-03 | The IP shall not lose, delay or invent an interrupt, timeout or tick without an indication. | D | assumed | the alarm active on its own path, not through o_irq_timer | 10 |
| SG-04 | The IP shall not block an APB access or a DMA transfer without an indication. | D | assumed | the access ends with PSLVERR, and the alarm active | 10 |

## 2. What the integrator must do

The capability above is valid only when every row is confirmed for the target system.

| ID | Topic | Assumption of Use | How to confirm it | Status |
|---|---|---|---|---|
| AOU-01 | Goals | The integrator confirms SG-01 to SG-04, their ASIL and the FTTI of 10 ms against the hazard analysis of the item. | NOT STATED | open |
| AOU-02 | Configuration | 4 capture inputs, 4 outputs, 32-bit counter, PARA_ASYNC 0: i_clk_apb and i_clk_timer are the same net. A 64-bit counter, more channels or two clocks need their own analysis. | NOT STATED | open |
| AOU-03 | Pads and sources | Faults of the pads, the board, the signal sources and the loads are outside the IP. The SoC checks the driven signal at the load when it needs this protection. | NOT STATED | open |
| AOU-04 | SoC MUST BUILD: clock monitor (SM-09) | The IP has no clock monitor. The SoC monitors i_clk_timer and the clock observation output of the IP for stop and for a frequency outside the allowed range. The reference clock is independent. The alarm is raised within 1 ms and goes straight to the SoC fault manager, never through the IP. It covers at least 90 % of the clock faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. | NOT STATED | open |
| AOU-05 | SoC MUST BUILD: reset monitor (SM-10) | The IP has no reset monitor. The SoC monitors i_rst_n_apb, i_rst_n_timer and the two synchronised resets that the IP brings out when PARA_ASIL_TARGET is 1 or 2. A reset that is active without a request, or stays inactive after a request, raises an alarm within 1 ms that does not pass through the IP. It covers at least 90 % of the reset faults, and the SoC tests it at each power-up. Without this monitor the integrator must use the result of the element alone. | NOT STATED | open |
| AOU-06 | SoC MUST BUILD: start-up test (SM-11) | The SoC runs LBIST on the IP at each power-up before the first access, with a stuck-at coverage of at least 90 % and within 100 ms. The software then injects one error into each checker and reads the alarm back (HSR-11). | NOT STATED | open |
| AOU-07 | SoC MUST BUILD: supply and temperature | The SoC monitors the supply and the temperature of the IP. This is not counted in the score, but the lockstep depends on it (DFI-03). | NOT STATED | open |
| AOU-08 | Debug and scan | tmr_ctrl.dbg_en stays 0 in the mission mode, so that i_dbg_halt has no effect. The scan mode is off. | NOT STATED | open |
| AOU-09 | Software | The software reads back each configuration register before it starts the timer and after each change. It reads every capture queue in use at least every 5 ms and compares the number of records with the expected number. In the ASIL B set this count is the only way to find a record that was never stored. It is not credited in the score. | NOT STATED | open |
| AOU-10 | Interrupt wire | The interrupt wire and the interrupt controller are outside the IP. The software supervises the period of each safety-relevant interrupt against another time base. | NOT STATED | open |
| AOU-11 | Alarm | The SoC connects both rails of the alarm, treats equal rails as an alarm, and reaches the safe state within the FTTI. The programmed safe pin levels are safe for the load. | NOT STATED | open |
| AOU-12 | Budget | The IP may use 10 % of the item target, and the lifetime is 10 000 operating hours. | NOT STATED | open |
| AOU-13 | SoC MUST BUILD: codes in the bus manager (SM-06) | For PARA_ASIL_TARGET 1 and 2 the APB manager and the DMA controller send a code with each address and write data word, check the code of each read data word, and report an error to the SoC fault manager within 1 ms. The bridges on the way pass the codes on or check and make them again. The score counts this check. The IP alone cannot find wrong read data that leaves on PRDATA. | NOT STATED | open |

These mechanisms are outside the element, but the result counts them. Without them the element has the result PASS.

| ID | Mechanism to provide | Coverage needed | Detection and reaction (ms) | Assumption of Use |
|---|---|---|---|---|
| SM-09 | External clock monitor | 90.00 % | 2 | AOU-04 |
| SM-10 | External reset monitor | 90.00 % | 2 | AOU-05 |
| SM-11 | External start-up LBIST | 0.00 % | 101 | AOU-06 |

## 3. Alarms and reaction

Collector: u_fault in the IP; SoC fault manager for SM-09 to SM-11. Output: o_safety_alarm_p/n. Reaction: u_fault latches the alarms of SM-01 to SM-07. u_safe_out sets each timer pin to its programmed safe level. A bus access in progress ends with PSLVERR. The alarms of SM-09, SM-10 and SM-11 go straight to the SoC fault manager and do not pass through the IP.

| ID | Mechanism | Alarm | Detection (ms) | Reaction (ms) | Corrected error visible through |
|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | alm_dcls_core, pins at safe level | 0.001 | 0.01 | - |
| SM-02 | Register EDC | alm_cfg_edc, pins at safe level | 0.001 | 0.01 | - |
| SM-03 | Record CRC with sequence | alm_rec_crc, PSLVERR or batch refused | 5 | 0.01 | - |
| SM-04 | Control lockstep (DCLS) | alm_dcls_ctrl, PSLVERR | 0.001 | 0.01 | - |
| SM-05 | APB and DMA watchdog | alm_wdt, PSLVERR | 5 | 0.1 | - |
| SM-06 | APB bus EDC | alm_bus_edc, PSLVERR | 0.001 | 0.01 | - |
| SM-07 | Duplicate capture synchroniser | alm_capture | 0.001 | 0.01 | - |
| SM-08 | Alarm collector, safe outputs | o_safety_alarm_p/n, pins at safe level | 50 | 1 | - |
| SM-09 | External clock monitor | SoC clock alarm, not through the IP | 1 | 1 | - |
| SM-10 | External reset monitor | SoC reset alarm, not through the IP | 1 | 1 | - |
| SM-11 | External start-up LBIST | SoC self-test result | 100 | 1 | - |

## 4. Tests that software runs

| ID | Mechanism | Runs | Longest interval (h) | Error injection | Expected reaction | Return to normal | Guard |
|---|---|---|---|---|---|---|---|
| SM-01 | Core lockstep (DCLS) | - | - | tmr_err_inj.sel: dcls_core with idx = group | alm_dcls_core, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |
| SM-02 | Register EDC | - | - | tmr_err_inj.sel: cfg_edc with idx = register, or 0x6A for the write event | alm_cfg_edc, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |
| SM-03 | Record CRC with sequence | - | - | tmr_err_inj.sel: rec_cap, rec_cmp | alm_rec_crc, PSLVERR or batch refused and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |
| SM-04 | Control lockstep (DCLS) | - | - | tmr_err_inj.sel: dcls_ctrl with idx = group | alm_dcls_ctrl, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |
| SM-05 | APB and DMA watchdog | - | - | tmr_err_inj.sel: wdt_apb, wdt_dma | alm_wdt, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |
| SM-06 | APB bus EDC | - | - | tmr_err_inj.sel: bus_edc with idx = address, write data or read data | alm_bus_edc, PSLVERR and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |
| SM-07 | Duplicate capture synchroniser | - | - | tmr_err_inj.sel: capture with idx = pin | alm_capture and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |
| SM-08 | Alarm collector, safe outputs | - | - | tmr_err_inj.sel: all fields, one after the other | o_safety_alarm_p/n, pins at safe level and the bit in the alarm status | the bit clears itself; software clears the status, which releases the pins, and runs a good access | reset value off, one shot; accepted only after the key is written and while the timer is stopped and the DMA is idle; the armed state is visible in the status; an unintended injection changes the check side only (a code bit, a compare input or a watchdog limit) and gives a false alarm (rows of u_err_inj) |

For each row with an error injection: bring the element into the state that the guard requires, clear the status, activate the control, wait for the expected reaction, return to normal and check that no alarm is left. Treat a missing reaction as a failure of the mechanism.

## 5. Configurations

| Config | Mechanisms | Result | Area | PMHF (FIT) | Note |
|---|---|---|---|---|---|
| CFG-0 | none | FAIL | 0.00 % | 1.8078 | PARA_ASIL_TARGET = 0; reference point |
| CFG-1 | SM-09, SM-10, SM-11 | FAIL | 0.00 % | 1.8057 | PARA_ASIL_TARGET = 0 with the external monitors and LBIST of the SoC |
| CFG-2 | SM-01, SM-02, SM-03, SM-05, SM-08, SM-09, SM-10, SM-11 | FAIL | 88.17 % | 0.0953 | for comparison only; replaced by CFG-2A (REC-11) |
| CFG-2A | SM-01, SM-02, SM-03, SM-05, SM-08, SM-06, SM-09, SM-10, SM-11 | FAIL | 93.72 % | 0.0721 | PARA_ASIL_TARGET = 1, with the external monitors and LBIST of the SoC |
| CFG-3 (this manual) | SM-01, SM-02, SM-03, SM-04, SM-05, SM-06, SM-07, SM-08, SM-09, SM-10, SM-11 | PASS | 106.64 % | 0.0102 | PARA_ASIL_TARGET = 2, with the external monitors and LBIST of the SoC |

## 6. Failure modes at the boundary

NOT STATED.

## 7. Failure rate assumptions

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

The integrator scales the rates when the mission profile, the package or the technology differs.

## 8. Responsibilities

NOT STATED.
