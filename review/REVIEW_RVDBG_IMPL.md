# Implementation review — RISC-V Debug System (m_rvdbg_top) / Đánh giá hiện thực — RISC-V Debug System

| Field / Trường | Value / Giá trị |
|---|---|
| IP | 030_RISCV_Debug, top `m_rvdbg_top` |
| Specification reviewed | `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` v0.2 and `modules/M01`-`M06` |
| RTL reviewed | `rtl/` (9 modules, 4 824 lines) at commit c6e1594; last RTL change 4f5a5fe (2026-12-15) |
| Reviewer | Claude (AI, vlsit-ip-impl-review) |
| Review date | 2026-12-22 |
| Weighted score | 3.10 / 5 |
| Verdict / Kết luận | Conditional |

## 1. Executive summary / Tóm tắt điều hành

**EN.** The RISC-V Debug System IP implements a REF-001 1.0 execution-based debug module with JTAG DTM, SBA, halt groups, a security gate and an APB CSR block. The RTL matches the static contract exactly (115/115 ports, 18/18 parameters) and 47 of 61 requirements match with test evidence; the directed regression passes 170/170 runs with 15/15 injected faults detected. The review found 19 potential bugs (3 Major, 8 Minor, 8 Observation) and 16 findings. The verdict is Conditional because of three Major RTL defects and missing implementation evidence: a TRST-only reset makes the first DMI read return stale data with status 0 (PB-01, confirmed on the full testbench); the optional hardened gate does not close on an alarm (PB-02) and can open on a transient enable mix (PB-03); and no SDC, CDC, RDC or synthesis evidence exists (F-02). The three actions that matter most: fix the TRST reset scope of the DMI crossings, fix the hardened gate output and filter, and deliver the SDC with CDC/RDC and STA runs.

**VI.** IP RISC-V Debug System hiện thực debug module execution-based theo REF-001 1.0 với JTAG DTM, SBA, halt group, security gate và khối APB CSR. RTL khớp hoàn toàn hợp đồng tĩnh (115/115 port, 18/18 parameter) và 47 trên 61 requirement khớp có bằng chứng test; regression pass 170/170 lần chạy và phát hiện 15/15 fault. Review tìm thấy 19 bug tiềm tàng (3 Major, 8 Minor, 8 Observation) và 16 phát hiện. Kết luận là Conditional vì ba lỗi RTL mức Major và thiếu bằng chứng hiện thực: reset chỉ bằng TRST làm lệnh đọc DMI đầu tiên trả dữ liệu cũ với status 0 (PB-01, đã xác nhận trên testbench đầy đủ); hardened gate không đóng khi có alarm (PB-02) và có thể mở do tổ hợp tạm thời của enable (PB-03); chưa có SDC, CDC, RDC hay synthesis (F-02). Ba việc quan trọng nhất: sửa phạm vi reset TRST của DMI crossing, sửa ngõ ra và bộ lọc của hardened gate, giao SDC kèm kết quả CDC/RDC và STA.

### 1.1 Top findings / Phát hiện quan trọng nhất

| Rank | ID | Severity | Area | Finding (EN) | Phát hiện (VI) |
|---|---|---|---|---|---|
| 1 | PB-01 | Major | interfaces | Stale DMI response accepted after a TRST-only reset: the first read returns old data with status 0 | Response DMI cũ được nhận sau reset chỉ bằng TRST; lệnh đọc đầu tiên trả dữ liệu cũ với status 0. |
| 2 | PB-02 | Major | security_ras | Hardened gate: the alarm and the complement register do not gate `o_sec_gate`; a fault on `reg_gate` opens debug | Hardened gate: alarm và thanh ghi bù không chặn o_sec_gate; lỗi trên reg_gate mở debug. |
| 3 | PB-03 | Major | security_ras | Hardened gate: a closed-to-closed change of `i_ctrl_debug_en` can show 4'b1010 for one cycle and open the gate without an alarm | Hardened gate: enable đổi giữa hai mã đóng có thể tạm hiện 1010 một chu kỳ và mở gate không có alarm. |
| 4 | F-02 | Major | sdc_timing | No SDC, CDC, RDC, formal, synthesis or netlist evidence exists | Không có SDC, CDC, RDC, formal, synthesis hay netlist. |
| 5 | F-03 | Major | verification_quality | The hardened-gate requirements REQ-SEC-007 and REQ-SEC-008 are not or only weakly verified | REQ-SEC-007/008 của hardened gate chưa được kiểm chứng đầy đủ. |
| 6 | F-01 | Major | clock_reset_cdc | The TRST-only reset claims of DEC-005 and CDC-001/002 are false | Khẳng định của DEC-005 và CDC-001/002 về reset chỉ bằng TRST là sai. |
| 7 | PB-04 | Minor | functions | Hart reset of the command hart in state GO does not end the command; the GO flag survives the reset | Hart reset khi lệnh ở GO không kết thúc lệnh; cờ GO còn sau reset. |

### 1.2 Findings register / Sổ xác nhận phát hiện

**EN.** One row per finding and per potential bug (rule R-034). The reviewer writes `Pending`; the engineer replaces it with `Fix RTL`, `Update document`, `Waive` or `Need more info` and fills Engineer, Date and Resolution.

**VI.** Mỗi phát hiện và mỗi bug tiềm tàng một dòng. Người review ghi `Pending`; kỹ sư thay bằng quyết định của mình và điền Engineer, Date và Resolution.

| ID | Severity | Title | Evidence | Proposed verdict | Engineer Confirmation | Engineer | Date | Resolution |
|---|---|---|---|---|---|---|---|---|
| PB-01 | Major | Stale DMI response accepted after a TRST-only reset: the first read returns old data with status 0 | `rtl/m_rvdbg_dtm.sv:267` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-026, commit 340fb22; TC18 fails before and passes after |
| PB-02 | Major | Hardened gate: the alarm and the complement register do not gate `o_sec_gate`; a fault on `reg_gate` opens debug | `rtl/m_rvdbg_sec.sv:369` (`assign o_sec_gate = reg_gate;`) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-027, commit 340fb22; TC19 fails before and passes after |
| PB-03 | Major | Hardened gate: a closed-to-closed change of `i_ctrl_debug_en` can show 4'b1010 for one cycle and open the gate without an alarm | `rtl/m_rvdbg_sec.sv:146` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-028, commit 340fb22; TC20 (seeds 1 to 3) fails before and passes after |
| PB-04 | Minor | Hart reset of the command hart in state GO does not end the command; the GO flag survives the reset | `rtl/m_rvdbg_dm_ctrl.sv:918-919` (`w_cmd_inrst` only in EXEC) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-029, commit 340fb22; TC21 fails before and passes after |
| PB-05 | Minor | A write of `abstractcs` while busy does not set cmderr = 1, and its W1C clears a sticky error while the command runs | `rtl/m_rvdbg_dm_ctrl.sv:776-777` (`w_busy_err` sources) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-030, commit 340fb22; TC22 fails before and passes after; the write-1-to-clear is not blocked (DEC-035) |
| PB-06 | Minor | A dmcontrol write with dmactive = 0 still pulses ndmreset/hartreset for one cycle and keeps setresethaltreq | `rtl/m_rvdbg_dm_ctrl.sv:379` (`w_dmctl_wr` uses the current dmactive) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-031, commit 340fb22; TC23 fails before and passes after |
| PB-07 | Minor | A hart that is halted and unavailable is reported halted in dmstatus any/allhalted and in haltsum0 | `rtl/m_rvdbg_dm_ctrl.sv:556-557` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-032, commit 340fb22; TC24 fails before and passes after |
| PB-08 | Minor | The elaboration check misses the PARA_HARTID_BASE range and overflows on the 32-bit sum | `rtl/m_rvdbg_top.sv:336-353` (check block) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-033, commit 340fb22; elaboration test T5 stops with $fatal after the fix |
| PB-09 | Minor | RDC: TRST asserted at the CLK-DM accept edge can corrupt the bundled DMI request payload | `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv:185-188` (payload async-reset by the TCK reset) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Removed by BUG-026, commit 340fb22: TRST no longer resets the DMI payload; no separate test |
| PB-10 | Minor | FSM dmi DROP has no exit without a response, so dtmhardreset cannot recover a lost transaction | `rtl/m_rvdbg_dtm.sv:283-291` (DROP leaves only on `w_resp_match`) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | No RTL change; DEC-006 and section 2.3 state the behavior; commit 497b8f0 |
| PB-11 | Minor | With PARA_DMEM_WR_SPLIT = 1, lane 0 of a two-lane W beat is decoded one cycle before the W handshake | `rtl/m_rvdbg_dm_mem.sv:486-489` (`w_lane_act[0]` while WREADY = 0) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-034, commit 497b8f0; lane latency documented; TC25 |
| PB-12 | Observation | dtmhardreset does not clear the captured address and data registers of the DTM | `rtl/m_rvdbg_dtm.sv:319-340` (`reg_req_addr` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-035, commit 497b8f0; TC26 fails before and passes after |
| PB-13 | Observation | dmcs2 hgwrite with hgselect = 1 on a DM without external triggers updates no hart group | `rtl/m_rvdbg_dm_ctrl.sv:624` (stored hgselect forced 0) versus `rtl/m_rvdbg_dm_ctrl.sv:630` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-036, commit 497b8f0; TC27 fails before and passes after |
| PB-14 | Observation | An event word written without byte 0 strobed is decoded as an event of hart 0 | `rtl/m_rvdbg_dm_mem.sv:519-529` (`w_masked` zeroes unstrobed bytes; only `/wstrb` and masked[31:5] = 0 are required) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-037, commit 497b8f0; TC28 fails before and passes after |
| PB-15 | Observation | Unused FSM sba encodings count as in-transaction and can raise a false timeout after a state upset | `rtl/m_rvdbg_sba.sv:154-155` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-038, commit 497b8f0; TC29 fails before and passes after |
| PB-16 | Observation | Changing sbcs.sbaccess while sbbusy = 1 changes the auto-increment and sbdata1 handling of the access in flight | `rtl/m_rvdbg_dm_ctrl.sv:1286-1291` (sbcs written regardless of busy) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-039, commit 497b8f0; TC30 fails before and passes after |
| PB-17 | Observation | The sticky gate alarm is a single flop, so a second fault can clear it without RST-DM | `rtl/m_rvdbg_sec.sv:210-215` | none | Waive | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Needs two coordinated faults, outside the single-fault model. Risk: the alarm is lost and the gate can reopen. Reopen if the threat model includes two faults |
| PB-18 | Observation | Scan can preload the lock, alarm and gate flops; recovery relies on the SoC asserting RST-DM after test | `rtl/m_rvdbg_sec.sv:162-176` | none | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | ASM-015: the SoC resets the DM after scan; commit b28b1cb; no RTL change |
| PB-19 | Observation | An APB error read returns the previous read data on PRDATA | `rtl/csr/m_vlsit_csr_rvdbg.sv:606-612` (`reg_rdata` loads only on `w_rd_en`) | none | Waive | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | No requirement is violated and PSLVERR marks the read as failed. Risk: a driver that ignores PSLVERR sees the previous register value. Reopen if a requirement on PRDATA after an error is added |
| F-01 | Major | The TRST-only reset claims of DEC-005 and CDC-001/002 are false | section 7.2 CDC-001/CDC-002 (lines 1171-1172) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | DEC-005, CDC-001, CDC-002, RDC-001 corrected (340fb22); reset of the DMI path corrected in sections 7.3, 10.1, 12 and Figure FSM dmi on 2026-12-28 |
| F-02 | Major | No SDC, CDC, RDC, formal, synthesis or netlist evidence exists | folders sdc/ | fix | Need more info | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Open: SDC delivered (b28b1cb) but not run through a tool; CDC, RDC, synthesis with a target library, STA, formal and netlist runs are missing |
| F-03 | Major | The hardened-gate requirements REQ-SEC-007 and REQ-SEC-008 are not or only weakly verified | verification/dv_spec.md section 2.6 and section 12.2 G3; verification/tb/tb_rvdbg_top.sv:648-660; tb_rvdbg_tests.svh:578-649 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | TC19, TC20 and TC32 added (340fb22, b28b1cb); one-cycle glitches and two faults at once stay outside (G3) |
| F-04 | Minor | The lint log ends with an error exit and covers only the default configuration | rtl/lint_verilator.log line 1-3 and last lines (exit code 1) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | lint/run_lint.py, 6 configurations, no IP warning without a reason; commits b28b1cb and 59f83b9 |
| F-05 | Minor | The parameter-elaboration logs are empty and predate the last RTL change | section 8 / REQ-PARAM-001; rtl/param_elab/*.log (0 bytes | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | rtl/param_elab/run_param_elab.py, 38 parameter sets with the expected result; commits b28b1cb and 59f83b9 |
| F-06 | Minor | TC15 cannot detect PB-01, and the closures of BUG-017/018 rely on the false DEC-005 claim | section 15.2 TEST-032; verification/tb/tb_rvdbg_tests.svh:888-985 (TC15); verification/bug_report.md BUG-017 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | TC15 reads first after TRST, TC18 adds the slow clock ratios, checker M8 without the nop allowance; commit b28b1cb |
| F-07 | Minor | Specification gaps behind PB-04 to PB-07 | section 3 REQ-FUNC-016 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | REQ-FUNC-016, ERR-003, ERR-019, RST-SOFT-DM and dmstatus rows; commit 340fb22 |
| F-08 | Minor | The timing rules of FREQ-001 are not met as written and the CLK-DM depth has no margin | section 13.1 FREQ-001 (line 5475) | fix | Need more info | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Open: FREQ-001 exceptions IOX-001 to IOX-004 and DP-006 are corrected (b28b1cb); mapped STA is missing (see F-02) |
| F-09 | Minor | IF-002 still states a 1-cycle read latency; the BUG-003 fix is incomplete | section 6.3 IF-002 (line 1085) versus M03 MFN-01 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Section 6.3 read timing corrected; commit b28b1cb |
| F-10 | Minor | The PARA_HARTID_BASE range contradicts its dependency | section 8 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Section 8 range and the elaboration check agree (BUG-033); commit 340fb22 |
| F-11 | Minor | The DTM module specification M01 is internally inconsistent | M01 section 3 MFN-05 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | M01 and section 2.3 corrected (b28b1cb); level compare of the sequence bit stated in FSM dmi on 2026-12-28 |
| F-12 | Minor | Security wording is wrong or incomplete around the hardened gate and the lock | section 7.2 CDC-003 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | CDC-003, rule for i_auth_ok, OP-017 and MWF-05-02 corrected (340fb22, b28b1cb); caption of WF-022 on 2026-12-28 |
| F-13 | Observation | Wording of several DM and SBA requirements is imprecise or stricter than REF-001 | REQ-ERR-003 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Requirements corrected (b28b1cb); deviation for haltreq = 0 while busy added to section 2.3 on 2026-12-28 |
| F-14 | Observation | Module traceability, an area note and the README are out of date | M03 section 1 line 18 and section 13 line 402 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | M03 traceability, MOI-03-01, M04 area note and README corrected; commit b28b1cb |
| F-15 | Observation | filelist.f is incomplete for a synthesis read and the DFT deliverables of section 16 are missing | rtl/filelist.f lines 5-12; section 16 last row | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | rtl/filelist_syn.f and dft/ added; commit b28b1cb |
| F-16 | Observation | Known verification method gaps remain open | verification/dv_spec.md section 12.2 G1 | fix | Need more info | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Open in part: OpenOCD (OCD01 to OCD10) and GDB (GDB01 to GDB05) tests pass (dv_spec Appendix G, 2026-12-30); functional, branch and toggle coverage, formal and netlist runs are missing |

## 2. Scorecard / Bảng điểm

| Area | Weight | Score | Justification |
|---|---:|---:|---|
| application_fit | 1.0 | 4 | The deployment table, the 14 features and their real-world applications are clear and sourced from the research study; the IP fits an OpenOCD/GDB debug subsystem for RISC-V SoCs. |
| features | 1.0 | 4 | Every feature has requirements and a configuration condition; excluded features (Sdtrig, trace, cJTAG, Quick Access) are explicit. Minor: several REF-001 deviations are not recorded in section 2.3. |
| functions | 1.5 | 4 | All DM functions are implemented and pass the regression; only Minor potential bugs remain (PB-04 to PB-07, PB-11, PB-13, PB-14). |
| interfaces | 1.5 | 3 | 115/115 ports and the AXI/APB behaviour match, but the DMI interface can return stale data after a TRST-only reset (PB-01, Major). |
| clock_reset_cdc | 1.5 | 2 | The CDC structure is sound in normal operation, but the TRST-only reset breaks exactly-once delivery (PB-01), an RDC hazard exists (PB-09), the specification claim is false (F-01) and there is no CDC or RDC tool evidence (F-02). |
| parameters | 1.0 | 4 | Parameters and defaults match; the elaboration check misses one range (PB-08) and the elaboration logs are empty (F-05). |
| data_representation | 0.5 | 4 | Debug memory map, ROM encodings, lane placement and SBA data extraction were re-derived and match; partial-strobe event writes are undefined (PB-14). |
| asic_feasibility | 1.5 | 3 | Synthesizable RTL with a yosys logic-depth run at exactly the 20-level limit; no mapped synthesis, no STA and FREQ-001 is contradicted by documented combinational paths (F-08, F-02). |
| sdc_timing | 1.5 | 1 | The SDC file is not delivered and no STA exists; only the section 17.1 text could be reviewed (F-02). |
| area_power | 1.0 | 2 | Area (about 1 300 flops / 20 kGE) and power are estimates without any synthesis run (PPA-003/004 goals only). |
| performance | 1.5 | 4 | DMI latency meets REQ-PERF-001 with margin (busy appears only below about 5.6x) and is regressed at ratios 1-16; halt-group latency and SBA throughput are quantified. |
| software_ease | 1.0 | 4 | Standard REF-001 register model usable by OpenOCD, a clear APB CSR block and software sequences for nine modes; small deviations (PB-05, PB-16) and no OpenOCD run yet. |
| dft | 1.0 | 3 | Scan bypass and debug force are implemented, but the falling-edge flop list and scan constraint are missing (F-15) and security state can be preloaded by scan (PB-18). |
| security_ras | 1.0 | 2 | Lock, gate and authentication work in the default build, but the optional hardened gate has two Major defects (PB-02, PB-03) and wrong security claims (F-12). |
| verification_quality | 1.5 | 3 | Strong directed regression (170/170 pass, 15/15 faults detected, 99 % line coverage, CVA6 system tests), but no formal, CDC, RDC or OpenOCD evidence, the hardened gate is untested and all three Major bugs escape the regression (F-03, F-06, F-16). |
| documentation | 0.5 | 3 | Very detailed specification with traceability and waveforms, but M01/M03/M04 inconsistencies, imprecise wording and a stale README (F-09, F-11, F-13, F-14). |
| integration_effort | 1.0 | 4 | Port list, parameters, integration contract with the CPU (DEP-001) and software sequences are complete; filelist.f and DFT deliverables are incomplete (F-15). |
| market_position | 1.0 | 3 | INFERENCE (no external source re-read in this review): feature set comparable to the PULP riscv-dbg and vendor DMs of the research study (execution-based DM, SBA, halt groups, authentication hook), without trace or Sdtrig in the IP. |
| **Weighted** | **20.5** | **3.10** | **Verdict: Conditional** |

**EN.** Weighted score 3.10 / 5, verdict Conditional (no Blocker; 2.5 <= score < 4.0). The lowest scores are SDC and timing (1: the SDC is not delivered and no STA exists), and clock/reset/CDC, area/power and security (2: PB-01, PB-02, PB-03, no CDC/RDC evidence, no synthesis).

**VI.** Điểm có trọng số 3.10 / 5, kết luận Conditional (không có Blocker; 2.5 <= điểm < 4.0). Điểm thấp nhất là SDC và timing (1: chưa giao SDC, chưa có STA), tiếp theo là clock/reset/CDC, diện tích/công suất và bảo mật (2: PB-01, PB-02, PB-03, chưa có CDC/RDC, chưa có synthesis).

## 3. Application fit / Phù hợp ứng dụng

**EN.** The IP is the external debug subsystem of a RISC-V SoC: JTAG TAP and DTM, DMI crossing, an execution-based DM with Access Register, program buffer, optional Access Memory and SBA, halt groups, a security gate and an APB CSR block. The deployment table, the real-world application table and the research study justify every feature. FACT: no finding in this area.

**VI.** IP là hệ thống debug ngoài của SoC RISC-V: JTAG TAP và DTM, DMI crossing, DM execution-based với Access Register, program buffer, Access Memory và SBA tùy chọn, halt group, security gate và khối APB CSR. Bảng triển khai và bảng ứng dụng thực tế giải thích mọi feature. FACT: không có phát hiện ở mục này.

Score / Điểm: application_fit: 4/5.

## 4. Features / Tính năng

**EN.** Fourteen features, each with requirements and a configuration condition; the excluded list is explicit. The REF-001 deviations found in this review (dtmhardreset DROP, busy-error list) are not recorded in the compliance declaration of section 2.3 (see F-07, F-11, F-13).

**VI.** Mười bốn feature, mỗi feature có requirement và điều kiện cấu hình; danh sách loại trừ rõ ràng. Các deviation so với REF-001 tìm thấy trong review (DROP của dtmhardreset, danh sách busy error) chưa được ghi trong compliance declaration ở mục 2.3.

Score / Điểm: features: 4/5.

## 5. Functions and cycle behaviour / Chức năng và hành vi theo chu kỳ

**EN.** The DM functions were traced cycle by cycle (review items RI-07 to RI-20). They match the specification in the default configuration; the potential bugs are corner cases: a hart reset during GO, an abstractcs write while busy, a dmactive = 0 write with other fields, halted-and-unavailable status, split-mode latency and partial-strobe events.

**VI.** Các chức năng DM được truy vết theo từng chu kỳ (RI-07 đến RI-20). Chúng khớp đặc tả ở cấu hình mặc định; các bug tiềm tàng là corner case: hart reset trong GO, ghi abstractcs khi busy, ghi dmactive = 0 kèm field khác, trạng thái halted và unavailable cùng lúc, latency ở split mode và event với strobe một phần.

Score / Điểm: functions: 4/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-04 | Minor | `rtl/m_rvdbg_dm_ctrl.sv:918-919` (`w_cmd_inrst` only in EXEC), `rtl/m_rvdbg_dm_ctrl.sv:1040-1052` (GO flag clear has no reset term), `rtl/m_rvdbg_dm_ctrl.sv:933-938` | FACT: Hart reset of the command hart in state GO does not end the command; the GO flag survives the reset | Hart reset khi lệnh ở GO không kết thúc lệnh; cờ GO còn sau reset. | Drop the EXEC qualifier of `w_cmd_inrst` (any busy state) and add `i_sec_hart_in_rst[i]` to the clear condition of `reg_flag_go[i]`; extend the FSM cmd GO->IDLE row and ERR-019 to state the GO case. |
| PB-05 | Minor | `rtl/m_rvdbg_dm_ctrl.sv:776-777` (`w_busy_err` sources), `rtl/m_rvdbg_dm_ctrl.sv:962-969` | FACT: A write of `abstractcs` while busy does not set cmderr = 1, and its W1C clears a sticky error while the command runs | Ghi abstractcs khi busy không đặt cmderr = 1. | Add `(w_dmi_wr & (w_req_addr == LPARA_A_ABSTRACTCS[6:0]) & w_acc)` to `w_busy_err` and block the cmderr W1C while busy; add abstractcs to REQ-FUNC-016 and ERR-003. |
| PB-06 | Minor | `rtl/m_rvdbg_dm_ctrl.sv:379` (`w_dmctl_wr` uses the current dmactive), `rtl/m_rvdbg_dm_ctrl.sv:429-430`, `rtl/m_rvdbg_dm_ctrl.sv:528-529`, `rtl/m_rvdbg_dm_ctrl.sv:493-494`, soft clear `rtl/m_rvdbg_dm_ctrl.sv:417-421`, `rtl/m_rvdbg_dm_ctrl.sv:506-511` | FACT: A dmcontrol write with dmactive = 0 still pulses ndmreset/hartreset for one cycle and keeps setresethaltreq | Ghi dmcontrol với dmactive = 0 vẫn tạo xung ndmreset/hartreset một chu kỳ. | Qualify every dmcontrol field write except dmactive with the written dmactive bit (`w_dmctl_wr & w_req_wdata[0]`), and state in section 7.3 that the other fields of a dmactive = 0 write are ignored. |
| PB-07 | Minor | `rtl/m_rvdbg_dm_ctrl.sv:556-557`, `rtl/m_rvdbg_dm_ctrl.sv:561`, `rtl/m_rvdbg_dm_ctrl.sv:571` | FACT: A hart that is halted and unavailable is reported halted in dmstatus any/allhalted and in haltsum0 | Hart vừa halted vừa unavailable vẫn được báo halted. | Mask the halted summaries and haltsum0 with `~w_unavail` exactly as the running summary is masked, and state the halted/unavailable exclusivity in section 10.2. |
| PB-11 | Minor | `rtl/m_rvdbg_dm_mem.sv:486-489` (`w_lane_act[0]` while WREADY = 0), `rtl/m_rvdbg_dm_mem.sv:524`, `rtl/m_rvdbg_dm_mem.sv:570`, `rtl/m_rvdbg_dm_mem.sv:589-592`, `rtl/m_rvdbg_dm_mem.sv:624-628` | FACT: With PARA_DMEM_WR_SPLIT = 1, lane 0 of a two-lane W beat is decoded one cycle before the W handshake | PARA_DMEM_WR_SPLIT = 1: lane 0 được decode sớm một chu kỳ. | Delay the lane-0 write and event registers by one cycle in the first split phase (or decode lane 0 at the handshake and lane 1 one cycle later), or state the split-mode latency in DEC-025/DEC-027 and REQ-FUNC-002. |
| PB-13 | Observation | `rtl/m_rvdbg_dm_ctrl.sv:624` (stored hgselect forced 0) versus `rtl/m_rvdbg_dm_ctrl.sv:630`, `rtl/m_rvdbg_dm_ctrl.sv:632`, `rtl/m_rvdbg_dm_ctrl.sv:636` (target uses the written bit) | FACT: dmcs2 hgwrite with hgselect = 1 on a DM without external triggers updates no hart group | Ghi dmcs2 với hgselect = 1 khi không có external trigger không cập nhật group. | Use the effective hgselect (`w_req_wdata[0] & (PARA_EXT_TRIGGER_NUM != 0)`) for the hgwrite target selection. |
| PB-14 | Observation | `rtl/m_rvdbg_dm_mem.sv:519-529` (`w_masked` zeroes unstrobed bytes; only `/wstrb` and masked[31:5] = 0 are required) | FACT: An event word written without byte 0 strobed is decoded as an event of hart 0 | Ghi event word không strobe byte 0 bị hiểu là event của hart 0. | Add `w_lane_wstrb[g][0]` (the byte that holds bits [4:0]) to the event condition and state the rule in section 9. |
| F-07 | Minor | section 3 REQ-FUNC-016, section 12 ERR-003/ERR-019, section 10.1 FSM cmd GO row, section 7.3 RST-SOFT-DM, section 10.2 dmstatus and haltsum0 rows | FACT: Specification gaps behind PB-04 to PB-07 | Khoảng trống đặc tả đứng sau PB-04 đến PB-07. | Update the four specification rows together with the RTL fixes. |

## 6. Interfaces and protocol / Giao diện và giao thức

**EN.** All 115 ports match name, direction and width. The AXI4 subordinate and manager and the APB4 completer follow their protocols (valid held until ready, one outstanding SBA transaction, OKAY on the debug memory). The JTAG/DMI interface fails exactly-once delivery after a TRST-only reset (PB-01).

**VI.** Cả 115 port khớp tên, hướng và độ rộng. AXI4 subordinate, manager và APB4 completer tuân thủ giao thức. Giao diện JTAG/DMI mất tính chất exactly-once sau reset chỉ bằng TRST (PB-01).

Score / Điểm: interfaces: 3/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-01 | Major | `rtl/m_rvdbg_dtm.sv:267`, `rtl/m_rvdbg_dtm.sv:322-332`, `rtl/m_rvdbg_top.sv:402-431`, `rtl/m_rvdbg_dm_ctrl.sv:343-368`, `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv:181-193`, `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_dst.sv:96-112` | FACT: Stale DMI response accepted after a TRST-only reset: the first read returns old data with status 0 | Response DMI cũ được nhận sau reset chỉ bằng TRST; lệnh đọc đầu tiên trả dữ liệu cũ với status 0. | Reset the TCK halves of both DMI crossings and the DTM DMI control (seq, FSM dmi, dmistat) only with the synchronized DM reset, and let TRST reset only the TAP controller and the IR (option a); optionally also hold `o_dmi_req` and `o_dmi_resp_req` as levels until the crossing source accepts them (option b). Update REQ-RESET-001, DEC-005 and section 7.2 accordingly. |
| PB-10 | Minor | `rtl/m_rvdbg_dtm.sv:283-291` (DROP leaves only on `w_resp_match`), `rtl/m_rvdbg_dtm.sv:270` | INFERENCE: FSM dmi DROP has no exit without a response, so dtmhardreset cannot recover a lost transaction | Trạng thái DROP không có lối ra nếu response không bao giờ tới. | Bound DROP with a small TCK-cycle timeout (or leave DROP on the next dtmhardreset) and record the deviation from REF-001 in DEC-006; fixing PB-01 removes the known trigger. |
| PB-12 | Observation | `rtl/m_rvdbg_dtm.sv:319-340` (`reg_req_addr`, `reg_req_wdata`, `reg_req_op`, `reg_resp_data` reset only by RST-TCK) | FACT: dtmhardreset does not clear the captured address and data registers of the DTM | dtmhardreset không xóa thanh ghi địa chỉ và dữ liệu của DTM. | Clear `reg_req_addr`, `reg_req_wdata`, `reg_req_op` and `reg_resp_data` on dtmhardreset (keep `reg_req_seq`), or list the retained registers in REQ-IF-005 and section 7.3. |
| PB-19 | Observation | `rtl/csr/m_vlsit_csr_rvdbg.sv:606-612` (`reg_rdata` loads only on `w_rd_en`), `rtl/csr/m_vlsit_csr_rvdbg.sv:182-184` | FACT: An APB error read returns the previous read data on PRDATA | Đọc APB lỗi trả lại dữ liệu đọc trước đó trên PRDATA. | Record in the integration guide. |
| F-09 | Minor | section 6.3 IF-002 (line 1085) versus M03 MFN-01, OP-018, MEM-001 and FSM mem | FACT: IF-002 still states a 1-cycle read latency; the BUG-003 fix is incomplete | IF-002 vẫn ghi latency đọc 1 chu kỳ; sửa BUG-003 chưa trọn. | Reword IF-002 like WF-019. |

## 7. Clock, reset and CDC / Clock, reset và CDC

**EN.** Two asynchronous domains, two-phase handshake crossings and per-bit 2-flop synchronizers, with asynchronous assertion and synchronized release per domain. The TCK halves of the crossings are reset by TRST while the DM halves are not, which is the root of PB-01 and PB-09; the specification claims the opposite (F-01). No CDC or RDC tool run exists (F-02).

**VI.** Hai domain bất đồng bộ, crossing two-phase handshake và synchronizer 2 flop theo từng bit, reset assert bất đồng bộ và release đồng bộ theo từng domain. Nửa TCK của crossing bị TRST reset trong khi nửa DM thì không, đó là gốc của PB-01 và PB-09; đặc tả khẳng định ngược lại (F-01). Chưa có kết quả tool CDC hoặc RDC (F-02).

Score / Điểm: clock_reset_cdc: 2/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-09 | Minor | `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv:185-188` (payload async-reset by the TCK reset), `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_dst.sv:104-111` (capture in CLK-DM), `rtl/m_rvdbg_top.sv:403`, `rtl/m_rvdbg_top.sv:408` | INFERENCE: RDC: TRST asserted at the CLK-DM accept edge can corrupt the bundled DMI request payload | RDC: TRST có thể làm hỏng payload DMI request khi phía DM đang capture. | Apply the PB-01 option (a): reset the TCK halves of the crossings with the synchronized DM reset only, so TRST never changes a payload that the DM side may capture; add the crossing to the RDC table. |
| F-01 | Major | section 7.2 CDC-001/CDC-002 (lines 1171-1172), section 20 DEC-005, M01 section 5.2 | FACT: The TRST-only reset claims of DEC-005 and CDC-001/002 are false | Khẳng định của DEC-005 và CDC-001/002 về reset chỉ bằng TRST là sai. | Correct DEC-005, CDC-001/002 and REQ-RESET-001 together with the PB-01 fix; re-open the BUG-017/018 analysis. |

## 8. Parameters and data / Tham số và biểu diễn dữ liệu

**EN.** Eighteen parameters with the specified defaults and localparams; the debug memory map, ROM encodings and lane placement were re-derived and match. The elaboration check misses the PARA_HARTID_BASE range (PB-08), the range itself is inconsistent (F-10), and the elaboration logs are empty (F-05).

**VI.** Mười tám parameter đúng giá trị mặc định; memory map, mã lệnh ROM và vị trí lane được tính lại và khớp. Elaboration check bỏ sót range của PARA_HARTID_BASE (PB-08), range trong đặc tả không nhất quán (F-10) và log elaboration rỗng (F-05).

Score / Điểm: parameters: 4/5, data_representation: 4/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-08 | Minor | `rtl/m_rvdbg_top.sv:336-353` (check block), `rtl/m_rvdbg_top.sv:349` (`(PARA_HARTID_BASE + PARA_HART_NUM) > 32'h0010_0000`) | FACT: The elaboration check misses the PARA_HARTID_BASE range and overflows on the 32-bit sum | Elaboration check bỏ sót range PARA_HARTID_BASE và tràn tổng 32 bit. | Add `(PARA_HARTID_BASE > 32'h000F_FFE0)` to the check and compute the sum in 33 bits (`{1'b0,PARA_HARTID_BASE} + {1'b0,PARA_HART_NUM}`); align the section 8 range with the dependency (F-11). |
| F-05 | Minor | section 8 / REQ-PARAM-001; rtl/param_elab/*.log (0 bytes, commit c72275b); verification/sim/cdc_logs (commit 3ce6ee9) versus RTL commit 4f5a5fe | FACT: The parameter-elaboration logs are empty and predate the last RTL change | Log elaboration rỗng và cũ hơn lần sửa RTL cuối. | Re-run the elaboration matrix (default, all on, all off, each flag, every illegal set) and the CDC statistics on the current RTL and keep the tool output. |
| F-10 | Minor | section 8, PARA_HARTID_BASE row | FACT: The PARA_HARTID_BASE range contradicts its dependency | Range PARA_HARTID_BASE mâu thuẫn với ràng buộc phụ thuộc. | Choose one rule and implement it (PB-08). |

## 9. ASIC feasibility / Khả thi ASIC

**EN.** The RTL is synthesizable (yosys with slang reads it) and the CLK-DM depth was pipelined to 20 generic levels, exactly the limit. No mapped synthesis exists, and several documented combinational paths contradict the FREQ-001 rule (F-08).

**VI.** RTL tổng hợp được (yosys với slang đọc được) và độ sâu logic CLK-DM được pipeline xuống 20 mức generic, đúng bằng giới hạn. Chưa có synthesis với thư viện, và một số đường tổ hợp đã ghi trong đặc tả mâu thuẫn với quy tắc FREQ-001 (F-08).

Score / Điểm: asic_feasibility: 3/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-08 | Minor | section 13.1 FREQ-001 (line 5475), section 13.2 DP-006, DP-012, DP-013; rtl/logic_depth/CLK-DM.json | FACT: The timing rules of FREQ-001 are not met as written and the CLK-DM depth has no margin | Quy tắc timing FREQ-001 không được đáp ứng như viết; độ sâu CLK-DM không còn margin. | Relax or qualify FREQ-001 for the documented paths and add the I/O budgets to the SDC; confirm the 800 MHz target by synthesis and STA (F-02). |

## 10. SDC and timing / SDC và timing

**EN.** The SDC file is not delivered; the section 17.1 Tcl is technically reasonable (max_delay on bundled data, false paths to the synchronizers, case analysis on scan) but cannot be checked against cell names or STA.

**VI.** File SDC chưa được giao; đoạn Tcl ở mục 17.1 hợp lý về kỹ thuật (max_delay cho bundled data, false path tới synchronizer, case analysis cho scan) nhưng chưa thể kiểm tra với tên cell hoặc STA.

Score / Điểm: sdc_timing: 1/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-02 | Major | folders sdc/, cdc/, rdc/, lint/, syn/ (empty); section 15.4; section 17.1; REQ-PD-001 | FACT: No SDC, CDC, RDC, formal, synthesis or netlist evidence exists | Không có SDC, CDC, RDC, formal, synthesis hay netlist. | Deliver the SDC of section 17.1, run a CDC and an RDC tool and at least one synthesis with STA at the 800 MHz target before integration sign-off. |

## 11. Area and power / Diện tích và công suất

**EN.** INFERENCE: about 1 300 flops and 20 kGE for CFG-BASE is a plausible structural proxy given the storage of section 10.5, but no synthesis with a named library exists, so area and power are estimates only (covered by F-02).

**VI.** INFERENCE: khoảng 1 300 flop và 20 kGE cho CFG-BASE là ước lượng cấu trúc hợp lý theo storage ở mục 10.5, nhưng chưa có synthesis với thư viện cụ thể nên diện tích và công suất chỉ là ước lượng (thuộc F-02).

Score / Điểm: area_power: 2/5.

## 12. Performance and throughput / Hiệu năng và thông lượng

**EN.** FACT: the DMI response arrives about 6 CLK-DM periods after the request, inside the 8 x f(TCK) bound of REQ-PERF-001; TC14 regresses ratios 1 to 16. Halt-group latency (3 cycles) and SBA throughput are quantified in section 13.

**VI.** FACT: response DMI đến sau khoảng 6 chu kỳ CLK-DM, nằm trong giới hạn 8 x f(TCK) của REQ-PERF-001; TC14 chạy regression với tỉ lệ 1 đến 16. Latency của halt group (3 chu kỳ) và throughput SBA được định lượng ở mục 13.

Score / Điểm: performance: 4/5.

## 13. Software and application ease / Dễ lập trình và ứng dụng

**EN.** The DM follows the REF-001 register model that OpenOCD already supports, and the APB CSR block gives SoC software a status register, an interrupt and a lock. Section 11.2 describes nine use modes. Small deviations (PB-05, PB-16) and the missing OpenOCD run (F-16) remain.

**VI.** DM theo register model của REF-001 mà OpenOCD đã hỗ trợ, khối APB CSR cho phần mềm SoC thanh ghi trạng thái, interrupt và lock. Mục 11.2 mô tả chín chế độ sử dụng. Còn vài deviation nhỏ (PB-05, PB-16) và chưa chạy OpenOCD (F-16).

Score / Điểm: software_ease: 4/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-16 | Observation | `rtl/m_rvdbg_dm_ctrl.sv:1286-1291` (sbcs written regardless of busy), `rtl/m_rvdbg_dm_ctrl.sv:1249-1256`, `rtl/m_rvdbg_dm_ctrl.sv:1311-1312`, `rtl/m_rvdbg_dm_ctrl.sv:1320`; `rtl/m_rvdbg_sba.sv:255` (size captured at start) | FACT: Changing sbcs.sbaccess while sbbusy = 1 changes the auto-increment and sbdata1 handling of the access in flight | Đổi sbaccess khi sbbusy = 1 làm sai auto-increment của truy cập đang chạy. | Capture the access size at the start in dm_ctrl (as `reg_sb_wr` already does for the direction) and use the captured size for the increment and the sbdata1 update. |

## 14. DFT / DFT

**EN.** Scan mode bypasses the reset synchronizers and forces the debug gate closed. The falling-edge TCK flop list and the scan constraint are not delivered (F-15), and scan can preload the security state (PB-18).

**VI.** Ở scan mode, reset synchronizer được bypass và debug gate bị ép đóng. Danh sách flop cạnh xuống TCK và constraint scan chưa được giao (F-15), và scan có thể nạp trước trạng thái bảo mật (PB-18).

Score / Điểm: dft: 3/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-18 | Observation | `rtl/m_rvdbg_sec.sv:162-176`, `rtl/m_rvdbg_sec.sv:202-215` (all scan-eligible per section 16) | INFERENCE: Scan can preload the lock, alarm and gate flops; recovery relies on the SoC asserting RST-DM after test | Scan có thể nạp trước lock, alarm và gate. | Record in the integration guide. |

## 15. Security and RAS / An toàn và độ tin cậy

**EN.** The default gate, lock, authentication hook and DEC-009 clean-up work as specified. The optional hardened gate does not meet REQ-SEC-007/008: the alarm does not close the output (PB-02) and a transient enable mix can open it without an alarm (PB-03).

**VI.** Gate, lock, authentication hook và cơ chế dọn dẹp DEC-009 ở cấu hình mặc định hoạt động đúng đặc tả. Hardened gate tùy chọn chưa đạt REQ-SEC-007/008: alarm không đóng ngõ ra (PB-02) và một tổ hợp tạm thời của enable có thể mở gate mà không có alarm (PB-03).

Score / Điểm: security_ras: 2/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| PB-02 | Major | `rtl/m_rvdbg_sec.sv:369` (`assign o_sec_gate = reg_gate;`), `rtl/m_rvdbg_sec.sv:171-176`, `rtl/m_rvdbg_sec.sv:202-215`, consumer `rtl/m_rvdbg_dm_ctrl.sv:350`, `rtl/m_rvdbg_dm_ctrl.sv:1153` | FACT: Hardened gate: the alarm and the complement register do not gate `o_sec_gate`; a fault on `reg_gate` opens debug | Hardened gate: alarm và thanh ghi bù không chặn o_sec_gate; lỗi trên reg_gate mở debug. | In `gen_harden` drive `o_sec_gate = reg_gate & ~reg_gate_n & ~reg_gate_alarm` with the AND kept under dont_touch; leave `gen_no_harden` unchanged; extend the TC09 injection to `reg_gate` and check that the gate is closed after the alarm. |
| PB-03 | Major | `rtl/m_rvdbg_sec.sv:146`, `rtl/m_rvdbg_sec.sv:157`, `rtl/m_rvdbg_sec.sv:190-192`, `rtl/m_rvdbg_sec.sv:226-236`, `rtl/m_rvdbg_sec.sv:171-176`, `rtl/m_rvdbg_sec.sv:376` | FACT: Hardened gate: a closed-to-closed change of `i_ctrl_debug_en` can show 4'b1010 for one cycle and open the gate without an alarm | Hardened gate: enable đổi giữa hai mã đóng có thể tạm hiện 1010 một chu kỳ và mở gate không có alarm. | Open the gate only when the synchronized code equals 1010 in two consecutive cycles (a 4-bit delayed copy compared in both comparators, +1 cycle of opening latency), or state an integration rule that every run-time transition of `i_ctrl_debug_en` is between 1010 and its complement 0101; correct CDC-003 and M05 section 5.2 in both cases, and add the same rule for `i_auth_ok`. |
| PB-15 | Observation | `rtl/m_rvdbg_sba.sv:154-155`, `rtl/m_rvdbg_sba.sv:174`, `rtl/m_rvdbg_sba.sv:331`, `rtl/m_rvdbg_sba.sv:333` | FACT: Unused FSM sba encodings count as in-transaction and can raise a false timeout after a state upset | Mã trạng thái không dùng của FSM sba được tính là đang giao dịch. | Define `w_in_txn` as the OR of the four transaction states instead of the complement of IDLE and DRAIN. |
| PB-17 | Observation | `rtl/m_rvdbg_sec.sv:210-215`, `rtl/m_rvdbg_sec.sv:218` | INFERENCE: The sticky gate alarm is a single flop, so a second fault can clear it without RST-DM | Alarm sticky chỉ là một flop, lỗi thứ hai có thể xóa nó. | Record in the integration guide. |
| F-12 | Minor | section 7.2 CDC-003, M05 section 5.2 and section 5.1, M05 MWF-05-02, FEAT-013 (line 129), WF-022, REQ-SEC-007 | FACT: Security wording is wrong or incomplete around the hardened gate and the lock | Phát biểu bảo mật về hardened gate và lock sai hoặc thiếu. | Correct the five statements together with PB-02 and PB-03. |

## 16. Verification quality / Chất lượng kiểm chứng

**EN.** FACT: 170/170 regression runs pass on the current RTL, 15/15 injected faults are detected, line coverage is 99.07 % and three CVA6 system tests run. However the three High potential bugs all escape the regression, the hardened gate is untested, and no formal, CDC, RDC, OpenOCD or netlist evidence exists.

**VI.** FACT: 170/170 lần chạy regression pass trên RTL hiện tại, 15/15 fault được phát hiện, line coverage 99.07 % và có ba system test với CVA6. Tuy vậy cả ba bug tiềm tàng mức High đều lọt qua regression, hardened gate chưa được test, và chưa có bằng chứng formal, CDC, RDC, OpenOCD hay netlist.

Score / Điểm: verification_quality: 3/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-03 | Major | verification/dv_spec.md section 2.6 and section 12.2 G3; verification/tb/tb_rvdbg_top.sv:648-660; tb_rvdbg_tests.svh:578-649 | FACT: The hardened-gate requirements REQ-SEC-007 and REQ-SEC-008 are not or only weakly verified | REQ-SEC-007/008 của hardened gate chưa được kiểm chứng đầy đủ. | Add TEST-036 and a full TEST-037 (both rails, closure check, code sweep, metastability model at 100 %). |
| F-04 | Minor | rtl/lint_verilator.log line 1-3 and last lines (exit code 1) | FACT: The lint log ends with an error exit and covers only the default configuration | Log lint kết thúc với exit code 1 và chỉ cho cấu hình mặc định. | Lint every configuration of section 8 and record the expected warnings in a waiver file so that a clean run exits 0. |
| F-06 | Minor | section 15.2 TEST-032; verification/tb/tb_rvdbg_tests.svh:888-985 (TC15); verification/bug_report.md BUG-017, BUG-018 | FACT: TC15 cannot detect PB-01, and the closures of BUG-017/018 rely on the false DEC-005 claim | TC15 không phát hiện được PB-01; việc đóng BUG-017/018 dựa trên khẳng định sai. | Add a read-first check and a slow-CLK-DM round to TC15 and re-open the BUG-018 analysis. |
| F-16 | Observation | verification/dv_spec.md section 12.2 G1, G5, G6, G7, G8, G9 and section 13 R2 | FACT: Known verification method gaps remain open | Các khoảng trống phương pháp kiểm chứng đã biết vẫn còn mở. | Plan the OpenOCD VPI run and a formal pass on the FSMs before tape-out. |

## 17. Documentation and traceability / Tài liệu và truy vết

**EN.** The HDS is detailed, with requirement IDs, decisions, waveforms and a traceability table. Several module-level statements are inconsistent or out of date (F-09, F-11, F-13, F-14).

**VI.** HDS chi tiết, có requirement ID, decision, waveform và bảng truy vết. Một số phát biểu ở mức module không nhất quán hoặc đã cũ (F-09, F-11, F-13, F-14).

Score / Điểm: documentation: 3/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-11 | Minor | M01 section 3 MFN-05, M01 section 5.1, M01 section 7.2 state table, HDS section 5.3 steps 3 and 5, HDS section 10.1 FSM dmi, DEC-006 | FACT: The DTM module specification M01 is internally inconsistent | Đặc tả module DTM M01 không nhất quán. | Correct M01 and record the dtmhardreset deviation in DEC-006. |
| F-13 | Observation | REQ-ERR-003, REQ-ERR-004 (line 213), REQ-FUNC-002, REQ-FUNC-016, REQ-FUNC-023 (line 207), section 9 (line 1311), section 10.4 (line 4956), DEC-028 | FACT: Wording of several DM and SBA requirements is imprecise or stricter than REF-001 | Cách diễn đạt một số requirement DM và SBA chưa chính xác. | Tighten the wording in the next specification revision. |
| F-14 | Observation | M03 section 1 line 18 and section 13 line 402, M04 section 10 line 357, README.md line 7 | FACT: Module traceability, an area note and the README are out of date | Truy vết module, ghi chú diện tích và README đã cũ. | Update M03, M04 and README. |

## 18. Integration effort and bring-up / Công sức tích hợp và bring-up

**EN.** The port list, the CPU integration contract (DEP-001) and the software sequences give an integrator what is needed; the filelist for synthesis and the DFT notes are incomplete (F-15).

**VI.** Danh sách port, hợp đồng tích hợp với CPU (DEP-001) và trình tự phần mềm đủ cho người tích hợp; filelist cho synthesis và ghi chú DFT chưa đầy đủ (F-15).

Score / Điểm: integration_effort: 4/5.

| ID | Severity | Locator | Statement (EN) | Phát hiện (VI) | Action |
|---|---|---|---|---|---|
| F-15 | Observation | rtl/filelist.f lines 5-12; section 16 last row | FACT: filelist.f is incomplete for a synthesis read and the DFT deliverables of section 16 are missing | filelist.f thiếu cell cho synthesis; thiếu deliverable DFT ở mục 16. | Complete filelist.f and deliver the DFT notes. |

## 19. Market position / Vị thế thị trường

**EN.** INFERENCE (no external source re-read in this review): the feature set is comparable to PULP riscv-dbg and the vendor DMs of the research study (execution-based DM, SBA, halt groups, authentication hook); trace and Sdtrig are outside the IP. No finding.

**VI.** INFERENCE (không đọc lại nguồn ngoài trong review này): tập feature tương đương PULP riscv-dbg và các DM thương mại trong nghiên cứu (DM execution-based, SBA, halt group, authentication hook); trace và Sdtrig nằm ngoài IP. Không có phát hiện.

Score / Điểm: market_position: 3/5.

## 20. Actions / Hành động

**EN.** Actions ordered by the risk they remove; P0 blocks integration sign-off.

**VI.** Hành động xếp theo mức rủi ro được loại bỏ; P0 chặn sign-off tích hợp.

| Priority | Action | Owner | Evidence |
|---|---|---|---|
| P0 | Keep the DMI crossings and the DTM DMI state out of TRST; correct DEC-005 and CDC-001/002; add a read-first TRST test | RTL, specification, verification | PB-01, PB-09, F-01, F-06 |
| P0 | Gate `o_sec_gate` with both rails and the alarm; add a two-sample filter of the hardened enable; add TEST-036/037 | RTL, verification | PB-02, PB-03, F-03, F-12 |
| P0 | Deliver the SDC; run CDC, RDC and synthesis with STA at 800 MHz | Implementation | F-02, F-08 |
| P1 | Fix PB-04 to PB-08 and PB-11 with the matching specification rows | RTL, specification | PB-04..PB-08, PB-11, F-07, F-10 |
| P1 | Lint every configuration with a waiver file; re-run the elaboration matrix | RTL | F-04, F-05 |
| P2 | Documentation clean-up, filelist and DFT deliverables, OpenOCD and formal runs | Specification, verification | F-09, F-11, F-13..F-16 |

## 21. Consistency matrix / Ma trận nhất quán

**EN.** One row per requirement of the HDS (61), from `matrix.csv`. A row whose status is not `match` points to its finding or potential bug.

**VI.** Mỗi requirement của HDS một dòng (61), lấy từ `matrix.csv`. Dòng có trạng thái khác `match` trỏ tới mã phát hiện tương ứng.

| Requirement | RTL module | RTL location | Test or property | Status | Finding |
|---|---|---|---|---|---|
| REQ-IF-001 | m_rvdbg_dtm | `rtl/m_rvdbg_dtm.sv:129` | TEST-001 (TC01); J01-J22 | match | - |
| REQ-IF-002 | m_rvdbg_dtm;m_rvdbg_rst_ctrl | `rtl/m_rvdbg_dtm.sv:170` | TEST-001 (TC01); TC15 | match | - |
| REQ-IF-003 | m_rvdbg_dtm | `rtl/m_rvdbg_dtm.sv:179` | TEST-001 (TC01) | match | - |
| REQ-IF-004 | m_rvdbg_dtm;m_rvdbg_top | `rtl/m_rvdbg_dtm.sv:201` | TEST-001 (TC01); elaboration check | match | - |
| REQ-IF-005 | m_rvdbg_dtm | `rtl/m_rvdbg_dtm.sv:305` | TEST-002, TEST-025 (TC01) | mismatch | PB-12 (dtmhardreset keeps address/data); PB-10 |
| REQ-IF-006 | m_rvdbg_dtm | `rtl/m_rvdbg_dtm.sv:262` | TEST-004 (TC01) | match | - |
| REQ-IF-007 | m_rvdbg_dtm;m_vlsit_ahs2_top;m_rvdbg_dm_ctrl | `rtl/m_rvdbg_top.sv:402` | TC01; TC14; TC15; review TR01A FAIL; no CDC tool | mismatch | PB-01, PB-09, F-01 |
| REQ-IF-008 | m_rvdbg_dm_mem | `rtl/m_rvdbg_dm_mem.sv:223` | TEST-019 sampled (TC11, all) | match | F-16 sampling |
| REQ-IF-009 | m_rvdbg_dm_mem | `rtl/m_rvdbg_dm_mem.sv:404` | TEST-020 (TC11) | match | - |
| REQ-IF-010 | m_rvdbg_dm_mem | `rtl/m_rvdbg_dm_mem.sv:407` | TEST-005 (TC02); SYS01-SYS03 | match | - |
| REQ-IF-011 | m_rvdbg_sba | `rtl/m_rvdbg_sba.sv:339` | TEST-011..014 (TC06); S01-S22 | match | - |
| REQ-FUNC-001 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:503` | TEST-005 (TC02) | match | - |
| REQ-FUNC-002 | m_rvdbg_dm_mem;m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_mem.sv:486` | TEST-005, TEST-006 (TC02) | mismatch | PB-11 (PARA_DMEM_WR_SPLIT = 1 only) |
| REQ-FUNC-003 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:456` | TEST-006, TEST-026 (TC02) | match | - |
| REQ-FUNC-004 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:542` | register test (TC02) | mismatch | PB-07 |
| REQ-FUNC-005 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:486` | TEST-016, TEST-017 (TC10) | match | - |
| REQ-FUNC-006 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:823` | SYS01-SYS03 (CVA6) | match | - |
| REQ-FUNC-007 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:427` | TEST-016 (TC10) | match | PB-06 one-cycle pulse on a dmactive = 0 write |
| REQ-FUNC-008 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:528` | TEST-017 (TC10) | match | - |
| REQ-FUNC-009 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:497` | TEST-016 (TC10) | match | - |
| REQ-FUNC-010 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:384` | TEST-027 (TC02) | match | - |
| REQ-FUNC-011 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:571` | register test (TC02) | mismatch | PB-07 |
| REQ-FUNC-012 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:823` | TEST-007 (TC03) | match | - |
| REQ-FUNC-013 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:797` | TEST-009 (TC04) | match | - |
| REQ-FUNC-014 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:812` | TEST-009 (TC04) | match | - |
| REQ-FUNC-015 | m_rvdbg_dm_ctrl;m_rvdbg_dm_mem | `rtl/m_rvdbg_dm_ctrl.sv:911` | TEST-008 (TC04); review TR03 FAIL | match | PB-04 reset in GO not covered by spec (F-07) |
| REQ-FUNC-016 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:776` | TEST-009 (TC04, TC16); review TR04 vs REF-001 FAIL | match | matches TOP; REF-001 deviation PB-05, F-07 |
| REQ-FUNC-017 | m_rvdbg_dm_mem | `rtl/m_rvdbg_dm_mem.sv:366` | TEST-010 (TC05, TC11) | match | - |
| REQ-FUNC-018 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:779` | TEST-010, TEST-029 (TC05) | match | - |
| REQ-FUNC-019 | m_rvdbg_dm_ctrl;m_rvdbg_dm_mem | `rtl/m_rvdbg_dm_ctrl.sv:874` | TEST-031 (TC12) | match | - |
| REQ-FUNC-020 | m_rvdbg_sba;m_rvdbg_dm_ctrl | `rtl/m_rvdbg_sba.sv:229` | TEST-011, -012, -028 (TC06) | match | PB-16 (sbcs write during busy) |
| REQ-FUNC-021 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:1237` | TEST-013 (TC06) | match | - |
| REQ-FUNC-022 | m_rvdbg_sba | `rtl/m_rvdbg_sba.sv:317` | TEST-013 (TC06) | match | - |
| REQ-FUNC-023 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:1293` | TEST-012 (TC06) | match | F-13 stricter than REF-001 |
| REQ-FUNC-024 | m_rvdbg_dm_ctrl;m_rvdbg_sec | `rtl/m_rvdbg_dm_ctrl.sv:674` | TEST-018 (TC07) | match | - |
| REQ-FUNC-025 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:713` | TEST-018 (TC07) | match | PB-13 dmcs2 without triggers |
| REQ-ERR-001 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:1406` | register test (TC01-TC02) | match | - |
| REQ-ERR-002 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:962` | TC04; TC06 | match | - |
| REQ-ERR-003 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:916` | TEST-015 (TC08) | match | - |
| REQ-ERR-004 | m_rvdbg_sba | `rtl/m_rvdbg_sba.sv:286` | TEST-014 (TC06) | match | F-13 reference cycle |
| REQ-SEC-001 | m_rvdbg_sec;m_rvdbg_dm_ctrl | `rtl/m_rvdbg_sec.sv:157` | TEST-022 (TC09) | match | - |
| REQ-SEC-002 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:508` | TEST-022 (TC09) | match | - |
| REQ-SEC-003 | m_rvdbg_sec;m_vlsit_csr_rvdbg | `rtl/m_rvdbg_sec.sv:162` | TEST-022 (TC09) | match | PB-18 scan preload |
| REQ-SEC-004 | m_rvdbg_dm_ctrl;m_rvdbg_sec | `rtl/m_rvdbg_dm_ctrl.sv:350` | TEST-021 (TC13) | match | - |
| REQ-SEC-005 | m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dm_ctrl.sv:350` | TC09 (CFG-BASE) | match | - |
| REQ-SEC-006 | m_rvdbg_sec | `rtl/m_rvdbg_sec.sv:312` | TEST-021 (TC13) | match | - |
| REQ-SEC-007 | m_rvdbg_sec | `rtl/m_rvdbg_sec.sv:146` | none in regression; review TR02B FAIL | mismatch | PB-03, F-03 |
| REQ-SEC-008 | m_rvdbg_sec | `rtl/m_rvdbg_sec.sv:369` | TEST-037 partial (TC09); review TR02 FAIL | mismatch | PB-02, PB-17, F-03 |
| REQ-REG-001 | m_vlsit_csr_rvdbg | `rtl/csr/m_vlsit_csr_rvdbg.sv:173` | generator run; lint | match | F-04 lint exit 1 |
| REQ-REG-002 | m_rvdbg_sec | `rtl/m_rvdbg_sec.sv:348` | TEST-023 (TC09) | match | - |
| REQ-REG-003 | m_rvdbg_sec | `rtl/m_rvdbg_sec.sv:361` | TEST-023 (TC09) | match | - |
| REQ-REG-004 | m_rvdbg_top | `rtl/m_rvdbg_top.sv:738` | register test (TC09) | match | - |
| REQ-CLK-001 | m_rvdbg_top | `rtl/m_rvdbg_top.sv:371` | structural review; no CDC tool | match | - |
| REQ-CLK-002 | m_rvdbg_top;m_vlsit_ahs2_top | `rtl/m_rvdbg_top.sv:402` | no CDC tool run | not verified | F-02 |
| REQ-CLK-003 | m_rvdbg_sec | `rtl/m_rvdbg_sec.sv:226` | no CDC tool run | not verified | F-02 |
| REQ-RESET-001 | m_rvdbg_rst_ctrl;m_rvdbg_top | `rtl/m_rvdbg_rst_ctrl.sv:44` | TEST-032 (TC15); review TR01A FAIL; no RDC tool | mismatch | PB-01, PB-09 (TRST-only reset of the TCK halves) |
| REQ-RESET-002 | m_rvdbg_dm_ctrl;m_rvdbg_sba | `rtl/m_rvdbg_dm_ctrl.sv:411` | TEST-030 (TC10); review TR04 FAIL | mismatch | PB-06 |
| REQ-PARAM-001 | m_rvdbg_top | `rtl/m_rvdbg_top.sv:349` | TEST-033 (logs empty); review T5 FAIL | mismatch | PB-08, F-05 |
| REQ-PERF-001 | m_rvdbg_dtm;m_rvdbg_dm_ctrl | `rtl/m_rvdbg_dtm.sv:265` | TEST-002 (TC14 ratios 1-16) | match | - |
| REQ-DFT-001 | m_rvdbg_rst_ctrl;m_rvdbg_sec | `rtl/m_rvdbg_rst_ctrl.sv:44` | TC09; DFT rule check not run | match | - |
| REQ-PD-001 | sdc (not delivered) | `rtl/m_rvdbg_top.sv:402` | SDC review: file absent | not implemented | F-02 |

## 22. Evidence appendix / Phụ lục bằng chứng

**EN.** Inputs, artefacts with their tool, version and date, what could not be assessed, and the audit sample.

**VI.** Đầu vào, artefact kèm tool, phiên bản và ngày, những gì chưa đánh giá được và mẫu audit.

| Artefact | Tool / version | Date (commit) | Content | Status |
|---|---|---|---|---|
| `rtl/*.sv`, `rtl/csr/*.sv` | - | 2026-12-15 (4f5a5fe, c72275b) | 9 modules, 4 824 lines | reviewed |
| `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` | - | 2026-12-15 (4f5a5fe) | v0.2, 61 requirements, 25 open ASM/TBD items | reviewed |
| `verification/sim/regression_summary.md` and 210 run folders | Verilator 5.050 | 2026-12-15 (4f5a5fe) | 170/170 PASS (base, alt, rv32, min; syn and meta branches) | current |
| `verification/sim/faults_summary.md` | Verilator 5.050 | 2026-12-15 (4f5a5fe) | 15/15 faults detected | current |
| `verification/sim/coverage_merged.info` | verilator_coverage | 2026-12-15 (4f5a5fe) | line coverage 99.07 % | current |
| `verification/system/runs/SYS01-SYS03` | Verilator + CVA6 | 2026-12-15 (4f5a5fe) | two-hart CPU system tests | current |
| `rtl/lint_verilator.log` | Verilator 5.050 -Wall | 2026-12-15 (4f5a5fe) | 42 warnings, exit 1, default config only | current, not clean (F-04) |
| `rtl/logic_depth/*` | Yosys 0.69 + slang | 2026-12-15 (4f5a5fe) | CLK-DM 20, CLK-TCK 11 generic levels | current (F-08) |
| `rtl/param_elab/*.log` | unknown | 2026-12-15 (c72275b) | 0 bytes | STALE and empty (F-05) |
| `verification/sim/cdc_logs/*` | Verilator metastability model | 2026-12-15 (3ce6ee9) | synchronizer capture statistics | STALE (F-05) |
| `sdc/`, `cdc/`, `rdc/`, `lint/`, `syn/` | - | - | empty | MISSING (F-02) |

Not assessed: STA and timing closure, CDC/RDC tool analysis, the asynchronous CSR branch, real OpenOCD interoperability, gate-level behaviour. The reviewer's reduced-model simulation (PB-01, REQ-PERF-001) ran on copies before the test plan was approved and is disclosed in `vlsit_impl_2026-12-22.md` section 6. Rule R-029: every potential bug was analysed in depth (19, no group above ten), nothing was aggregated.

### 22.1 Gate metrics, audit sample and root-cause groups / Chỉ số gate, mẫu audit và nhóm nguyên nhân

**EN.** `vlsit_review_gate.py` was run on `gate_findings.json` (35 rows: 19 potential bugs and 16 findings). Metrics: no Critical, 0 waivers out of a budget of 10, every row with a verdict, closure 100 %, 14 of 35 rows (40 %) traced by the lead reviewer to the RTL, a log or a review test, 35 rows Pending the engineer decision. The deterministic 10 % audit sample drew PB-07, PB-11, PB-13 and PB-18; each was re-read in the RTL by the lead reviewer and confirmed (PB-07 at m_rvdbg_dm_ctrl.sv:556-557 and :571 with the command check at :816; PB-11 at m_rvdbg_dm_mem.sv:486-489; PB-13 at m_rvdbg_dm_ctrl.sv:624-636; PB-18 at m_rvdbg_sec.sv:162-215). Grouping by root cause gives 5 multi-member groups: RC-1 TRST reset scope (PB-01, PB-09, PB-10, F-01, F-06), RC-2 hardened gate (PB-02, PB-03, PB-17, F-03, F-12), RC-3 DM control corner cases (PB-04 to PB-07, F-07), RC-4 HARTID_BASE range (PB-08, F-05, F-10), RC-5 sign-off evidence (F-02, F-04, F-08); the other 15 rows are single-member groups. The gate vocabulary has no "fix verification" value: F-03, F-06 and F-16 carry `fix HAS` with a `verdict_note`.

**VI.** `vlsit_review_gate.py` chạy trên `gate_findings.json` (35 dòng: 19 bug tiềm tàng và 16 phát hiện). Không có Critical, 0 waiver trên ngân sách 10, mọi dòng có verdict, closure 100 %, 14 trên 35 dòng (40 %) được người review chính truy lại tới RTL, log hoặc test review, 35 dòng đang chờ kỹ sư quyết định. Mẫu audit 10 % chọn PB-07, PB-11, PB-13 và PB-18; cả bốn được đọc lại trong RTL và xác nhận. Nhóm theo nguyên nhân gốc cho 5 nhóm nhiều phần tử (RC-1 đến RC-5); 15 dòng còn lại là nhóm đơn. Bộ giá trị verdict của gate không có "fix verification": F-03, F-06 và F-16 mang `fix HAS` kèm `verdict_note`.

### 22.2 Approved review tests / Kết quả test bổ sung đã được duyệt

**EN.** The user approved the test plan T1-T6 on 2026-12-22. Tests ran on a copy of the RTL and testbench (repository unchanged); the new testcases are in `review/tests/tb_rvdbg_review_tests.svh` and the logs in `review/tests/logs/`. Results: PB-01 (read variant), PB-02, PB-03, PB-04, PB-05, PB-06 and PB-08 are confirmed by failing checks on today's RTL; the PB-01 lost-write variant was not reproduced (TR01B passes); lint of every configuration exits 1 without functional warnings (F-04), and the synthesis-branch read with `filelist.f` fails with MODMISSING (F-15). The detailed table is in `vlsit_impl_2026-12-22.md` section 6.

**VI.** Người dùng duyệt kế hoạch test T1-T6 ngày 2026-12-22. Test chạy trên bản sao RTL và testbench (repository không đổi); testcase mới nằm trong `review/tests/tb_rvdbg_review_tests.svh`, log trong `review/tests/logs/`. Kết quả: PB-01 (biến thể đọc), PB-02, PB-03, PB-04, PB-05, PB-06 và PB-08 được xác nhận bằng các check thất bại trên RTL hiện tại; biến thể mất lệnh ghi của PB-01 không tái hiện được (TR01B pass); lint mọi cấu hình kết thúc với exit 1 nhưng không có cảnh báo chức năng (F-04); đọc nhánh synthesis chỉ bằng `filelist.f` báo MODMISSING (F-15). Bảng chi tiết ở mục 6 của `vlsit_impl_2026-12-22.md`.
