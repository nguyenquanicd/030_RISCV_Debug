# VLSIT RISC-V Debug System - Bug Report

| Item | Value |
|---|---|
| Document | `verification/bug_report.md` |
| IP | VLSIT RISC-V debug system, top module `m_rvdbg_top`, RTL in `030_RISCV_Debug/rtl/` (not under version control; baseline = the files dated 2026-12-14) |
| Version | 2 |
| Date | 2026-12-15 |
| Status | Analysis for engineering decision. No row is decided until an engineer fills the Engineer Confirmation column. |
| Author | Claude Opus 5.5 (AI agent, model `claude-opus-5-5`), for Nguyen Quan |
| Companion documents | `verification/dv_spec.md`, `verification/waveforms_sim/waveform_compare.md` (index required by the waveform evidence check) |

**How to read this report.** This is the only list of defects of the IP (R-310): every defect found by a test, a checker, a review or a tool run is here, and the design verification specification refers to it by bug ID. Each bug has one table (R-311). The analysis columns are filled by the author; the last four rows (`Engineer Confirmation`, `Engineer`, `Date`, `Resolution`) are filled only by the engineer who decides (R-312). The author writes `Pending` and leaves the other three empty.

**Note on the order of events.** BUG-001 and BUG-002 are defects of RTL written in this same session by the author. They blocked every later test, so the author corrected them before the engineer's decision and recorded the change in this report. The corrections are therefore applied but not confirmed: the engineer may still reject them. All other bugs are testbench, tool or document items; no RTL was changed for them. Only the final RTL is kept (designer's request, 2026-12-15); the earlier copies and failing logs no longer exist, so the Reproduction rows describe the change to undo instead.

Allowed `Engineer Confirmation` values: `Pending` (author), `Fix RTL`, `Update document`, `Ignore (waive)`, `Need more info`.

Allowed `Classification` values: `RTL defect`, `Specification defect`, `Specification ambiguity`, `Testbench defect`, `Tool or flow issue`, `Not a defect`.

Allowed `Status` values: `Open`, `Fixed - awaiting regression`, `Closed`.

---

## 1. Index

| Bug ID | Title | Severity | Classification | Proposed action | Engineer Confirmation | Status |
|---|---|---|---|---|---|---|
| BUG-001 | Hart events at 0x100-0x10C never decoded (word index compared with 0x40) | Critical | RTL defect | Fix RTL | Fix RTL | Fixed - awaiting regression |
| BUG-002 | Access Memory write generates the read program | High | RTL defect | Fix RTL | Fix RTL | Fixed - awaiting regression |
| BUG-003 | WF-019 caption "the first beat follows AR by 1 cycle" is ambiguous | Low | Specification ambiguity | Update document | Pending | Open |
| BUG-004 | Checker D20 expected the first R beat two edges after the wrong reference | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-005 | TC01 could not create a busy Update-DR | Medium | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-006 | Access Memory command word built with 30 bits | Medium | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-007 | User s0/s1 sampled after the halt in TC04 and TC12 | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-008 | Assertions J19 and M8 defined against the specification | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-009 | Timeout values in TC06 and TC08 shorter than one DMI access | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-010 | CFG-ALT tests ran without authentication | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-011 | Verilator 5.050 does not finish optimizing the first testbench | Medium | Tool or flow issue | Need more info (keep the workaround) | Pending | Open |
| BUG-012 | JTAG checker J8/J13 restarted the shift count in Pause and Exit states | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-013 | TC11 expected IMPEBREAK at 0x380 for every program buffer size | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |
| BUG-014 | CVA6 hart hangs on a load trigger written from Debug Mode (CPU repository, not this IP) | High | Not a defect | Need more info (report to the VLSIT_RISCV_CPU owner) | Pending | Open |
| BUG-015 | System test resumed on an armed execute trigger without stepping over it | Low | Testbench defect | Fix testbench (done) | Pending | Fixed - awaiting regression |

## 2. Summary

| Item | Count |
|---|---|
| Bugs | 15 |
| Critical | 1 |
| High | 2 |
| Medium | 3 |
| Low | 9 |
| Pending confirmation | 13 |
| Engineer confirmed | 2 |
| Closed | 0 |

Regression on the final RTL and testbench, 2026-12-15: 130 of 130 runs pass (`dv_spec.md` Appendix B), plus the four ALL runs with 0 assertion failures; system tests SYS01-SYS03 with two CVA6 harts pass, SYS03W fails on CPU defect BUG-014 (`dv_spec.md` Appendix F). The rows marked `Fixed - awaiting regression` stay so until the engineer confirms them and the change is committed (section 4).

---

## 3. Bugs

### BUG-001 Hart events at 0x100-0x10C never decoded

| Field | Value |
|---|---|
| ID | BUG-001 |
| Title | Hart events at 0x100-0x10C never decoded (word index compared with 0x40) |
| Level | system |
| Found by | TC02 check "hart 0 allhalted"; hart trace showed the hart parked in the ROM loop |
| Testcase | TC02, CFG-BASE (every test that halts a hart fails the same way) |
| Seed | 1 (not random for this path) |
| Log | First failure was `CHECK-FAIL [TC02] ... hart 0 allhalted` at line 11 of the TC02 log of 2026-12-14. The log file and the RTL copy before the fix were deleted by mistake in the clean-up of `verification/sim/` on 2026-12-14; only this record remains |
| Reproduction | In a copy of `rtl/`, change `8'h10` back to `8'h40` in `m_rvdbg_dm_mem.sv:525` (event-word compare), then `python scripts/run_sim.py build base` and `python scripts/run_sim.py run base TC02` |
| Symptom | The hart executes `sw s1, 0x100(x0)` (AXI AW address 0x100, WSTRB 0x0F, BRESP OKAY at 8.13 us) but `o_mem_halted` never pulses; `allhalted` stays 0 |
| Expected | TOP section 9 and DEC-024: a write of the hart index to 0x100 is the HALTED event, 0x104 GOING, 0x108 RESUMING, 0x10C EXCEPTION |
| Root-cause analysis | `w_lane_word_idx` is the 32-bit word index (byte address bits 11:2). The event decode compared `w_lane_word_idx[9:2] == 8'h40`, which selects byte addresses 0x400-0x40C (the flag window), not 0x100-0x10C. The correct value is `8'h10`. `rtl/m_rvdbg_dm_mem.sv:525` |
| Evidence | Trace with `+DBG_AXI`: AW 0x100 and W accepted, no `EV halted` line; after the change the same run prints the event and TC02 passes |
| Classification | RTL defect |
| Confidence | FACT (shown by the run before and after the one-line change) |
| Severity | Critical: no hart can ever be halted, so no debug function works |
| Proposed action | Fix RTL: `rtl/m_rvdbg_dm_mem.sv:525` compare with `8'h10`. Fail before: TC02 (log above). Pass after: TC02 to TC12 in `dv_spec.md` Appendix B. Fault 11 of the negative runs keeps the event path under test |
| Conclusion | Wrong constant in the event-word decode of `m_rvdbg_dm_mem`; the author applied the one-line correction and recommends keeping it |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat, recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Keep the correction (`rtl/m_rvdbg_dm_mem.sv:525`). Fail before: TC02 run of 2026-12-14 (log lost, see Log row). Pass after: TC02-TC12 in `dv_spec.md` Appendix B (2026-12-14, 130/130). Closes when the RTL is committed (commit not made yet). |
| Status | Fixed - awaiting regression |

### BUG-002 Access Memory write generates the read program

| Field | Value |
|---|---|
| ID | BUG-002 |
| Title | Access Memory write generates the read program |
| Level | system |
| Found by | TC12 check "Access Memory 32-bit write" on CFG-ALT; hart trace of the abstract words |
| Testcase | TC12, CFG-ALT (`PARA_ABS_MEM_EN` = 1) |
| Seed | 1 (not random) |
| Log | First failure was `CHECK-FAIL [TC12] ... Access Memory 32-bit write` at line 1270 of the CFG-ALT TC12 log of 2026-12-14. The log file and the RTL copy before the fix were deleted by mistake in the clean-up of `verification/sim/` on 2026-12-14; only this record remains |
| Reproduction | In a copy of `rtl/`, put the labels back to `3'b100, 3'b101, 3'b110` (read) and `3'b111` (write) in `m_rvdbg_dm_ctrl.sv:836`, then `python scripts/run_sim.py build alt` and `python scripts/run_sim.py run alt TC12` |
| Symptom | For command 0x0219_0000 (cmdtype 2, aamsize 2, aampostincrement 1, write 1) the hart executes `ld s0, 0x3C8(x0)`, `lbu s0, 0(s0)`, `sd s0, 0x3C0(x0)`: a byte read, not a word write |
| Expected | REF-001 3.7.1.3 and TOP DP-004 / DEC-028: write = 1 stores data0 to the address in data2/data3 (RV64) with the size of `aamsize` |
| Root-cause analysis | `p_com_gen` selects the program with `{cmd[25], cmd[17], cmd[16]}`. Bit 17 is `transfer` of Access Register; in Access Memory it is reserved 0, so a write is `3'b101`, which the case listed among the read labels (`3'b100, 3'b101, 3'b110`); the write label was only `3'b111`. `rtl/m_rvdbg_dm_ctrl.sv:836` (case item "Access Memory read", line number of the corrected file) |
| Evidence | Hart trace `+HART_TRACE` in the log above, lines `pc=...320 ins=3c803403`, `pc=...324 ins=00046403`, `pc=...328 ins=3c803023` |
| Classification | RTL defect |
| Confidence | FACT |
| Severity | High: every Access Memory write misbehaves when `PARA_ABS_MEM_EN` = 1; the default configuration is not affected |
| Proposed action | Fix RTL: read labels `3'b100, 3'b110`, write labels `3'b101, 3'b111`. Fail before: TC12 CFG-ALT. Pass after: TC12 CFG-ALT in `dv_spec.md` Appendix B |
| Conclusion | The program selector uses a bit that Access Memory does not define; the author applied the correction and recommends keeping it |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat, recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Keep the correction (`rtl/m_rvdbg_dm_ctrl.sv:836`). Fail before: CFG-ALT TC12 run of 2026-12-14 (log lost, see Log row). Pass after: TC12 CFG-ALT in `dv_spec.md` Appendix B (2026-12-14). Closes when the RTL is committed (commit not made yet). |
| Status | Fixed - awaiting regression |

### BUG-003 WF-019 caption is ambiguous

| Field | Value |
|---|---|
| ID | BUG-003 |
| Title | WF-019 caption "the first beat follows AR by 1 cycle" is ambiguous |
| Level | review |
| Found by | Checker D20 during TC02 (see BUG-004) |
| Testcase | Every test that fetches from the debug memory |
| Seed | not random |
| Log | `verification/sim/base_syn_TC02_s1/sim.log` (no failure after BUG-004) |
| Reproduction | Compare `spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_019_dmem_burst.json` with `verification/waveforms_sim/wf_019_dmem_burst.svg` |
| Symptom | The figure draws ARVALID/ARREADY in cycle 1, an empty cycle 2 and RVALID from cycle 3; the caption says "follows AR by 1 cycle", which can be read as RVALID in cycle 2 |
| Expected | One unambiguous latency |
| Root-cause analysis | Caption text of WF-019 in TOP section 10.3 (`VLSIT_RISCV_DEBUG_HDS.md:3995` and the WaveJSON `foot`) |
| Evidence | The RTL drives RVALID in the second cycle after the AR handshake, as drawn; D20 now checks the drawing |
| Classification | Specification ambiguity |
| Confidence | FACT |
| Severity | Low: documentation only |
| Proposed action | Update document: "the first R beat is valid in the second cycle after the AR handshake (one idle cycle)" |
| Conclusion | The drawing and the RTL agree; only the caption needs rewording |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Open |

### BUG-004 Checker D20 reference

| Field | Value |
|---|---|
| ID | BUG-004 |
| Title | Checker D20 expected the first R beat two edges after the wrong reference |
| Level | block |
| Found by | Assertion D20 failed on every read burst of TC02 |
| Testcase | TC02, CFG-BASE |
| Seed | 1 |
| Log | first run of TC02 in this session (`ASSERT-FAIL D20 at 8062000`); not kept |
| Reproduction | In `tb/tb_rvdbg_checkers.sv` set D20 back to `ar_cyc == 2` and run TC02 |
| Symptom | D20 fails on the first beat of every read |
| Expected | WF-019 drawing (see BUG-003) |
| Root-cause analysis | `ar_cyc` is 0 at the first edge after the handshake; the check was first written as 2, then as 0, while the drawing gives 1. `tb/tb_rvdbg_checkers.sv:188` |
| Evidence | `+DBG_AXI` trace: AR at 5867 ns, RVALID sampled at 5869 ns (second DM edge) |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Fix testbench (done): `ar_cyc == 1`; the fault-injection runs show D20 still fails on a wrong latency (fault 1 and 6 runs list D-assertion failures) |
| Conclusion | Checker constant corrected to the drawing |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

### BUG-005 TC01 busy scenario

| Field | Value |
|---|---|
| ID | BUG-005 |
| Title | TC01 could not create a busy Update-DR |
| Level | system |
| Found by | TC01 checks "sticky dmistat = 3", "scans are ignored", "write scanned while busy was ignored" |
| Testcase | TC01, CFG-BASE |
| Seed | 1 |
| Log | first run of TC01 in this session; not kept |
| Reproduction | Replace the `dm_clk_stop` lines of TC01 by `dmi_idle = 0` back-to-back scans |
| Symptom | Capture-DR read op 3 but `dmistat` stayed 0 |
| Expected | DEC-023: the sticky status is set only at Update-DR of an op 1/2 scan while a request is outstanding |
| Root-cause analysis | The DM answers within about three TCK cycles, so 41 shift cycles later the request is no longer outstanding at Update-DR. The RTL behaves as DEC-023 states; the test stimulus could not reach the case. Stimulus now at `tb/tb_rvdbg_tests.svh:72` |
| Evidence | `rtl/m_rvdbg_dtm.sv:312` sets `dmistat` only with `w_dmi_outstanding` at Update-DR |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Medium: without the fix the sticky-busy path was untested |
| Proposed action | Fix testbench (done): TC01 stops the DM clock (`dm_clk_stop`) to keep a request outstanding, and follows Example 1 of section 9 (nop scan, then write scan) |
| Conclusion | Stimulus corrected; DEC-023 behavior now checked |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

### BUG-006 Access Memory command word width

| Field | Value |
|---|---|
| ID | BUG-006 |
| Title | Access Memory command word built with 30 bits |
| Level | system |
| Found by | TC12 checks on CFG-ALT (all seven failed, no Access Memory program executed) |
| Testcase | TC12, CFG-ALT |
| Seed | 1 |
| Log | first CFG-ALT run in this session; not kept |
| Reproduction | Replace `aam_cmd(...)` by `{8'd2, virt, sz, post, 2'b00, wr, 14'd0}` |
| Symptom | The DM rejected or misread the command |
| Expected | REF-001 3.7.1.3: cmdtype [31:24], aamvirtual 23, aamsize [22:20], aampostincrement 19, write 16, target-specific [15:14] |
| Root-cause analysis | The concatenation omitted the 2-bit target-specific field, so every field was shifted down by 2. `tb/tb_rvdbg_tests.svh:26` |
| Evidence | `tb/tb_rvdbg_tests.svh` function `aam_cmd` |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Medium |
| Proposed action | Fix testbench (done): `aam_cmd()` builds the 32-bit word |
| Conclusion | Corrected; this exposed BUG-002 |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

### BUG-007 User s0/s1 sampling

| Field | Value |
|---|---|
| ID | BUG-007 |
| Title | User s0/s1 sampled after the halt in TC04 and TC12 |
| Level | system |
| Found by | TC04 check "s0 kept across the exception and the resume" |
| Testcase | TC04 CFG-BASE, TC12 CFG-ALT |
| Seed | 1 |
| Log | first run of TC04 in this session; not kept |
| Reproduction | Move `s0 = hx[h][8]` after `halt_hart(h)` |
| Symptom | Expected value was the ROM scratch value 0, the hart restored the user value |
| Expected | DEC-028: the ROM saves s0 in dscratch1 and s1 in dscratch0 at entry and restores them at resume |
| Root-cause analysis | While halted, s0 holds the flag byte of the park loop; the test took that as the user value. `tb/tb_rvdbg_tests.svh:218` |
| Evidence | `+HART_TRACE` shows s0 = 0x800 before entry and 0 in the park loop |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Fix testbench (done): sample before the halt and compare dscratch1 while halted |
| Conclusion | Corrected; the RTL behavior matches DEC-028 |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

### BUG-008 Assertions J19 and M8

| Field | Value |
|---|---|
| ID | BUG-008 |
| Title | Assertions J19 and M8 defined against the specification |
| Level | block |
| Found by | ALL run on CFG-BASE: "assertions never exercised: 7" |
| Testcase | ALL, CFG-BASE |
| Seed | 1 |
| Log | first ALL run in this session; not kept |
| Reproduction | Restore the old J19/M8 lines |
| Symptom | J19 ("dmi length 41 reached" in Shift-DR) never fired; M8 ("reserved op seen" at the DM) never fired |
| Expected | J19: the counter reaches 41 only at Exit1-DR; M8: DEC-023 says op 0 and op 3 start nothing, so op 3 never reaches the DM |
| Root-cause analysis | J19 sampled the counter in the wrong state (`tb/tb_rvdbg_checkers.sv:91`); M8 expected a forbidden event (`tb/tb_rvdbg_checkers.sv:371`) |
| Evidence | `tb/tb_rvdbg_checkers.sv` J19 and M8 |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Fix testbench (done): J19 "every dmi scan shifts 41 bits" at Exit1-DR; M8 "only op 1 and 2 reach the DM". A9-A15 were never exercised for want of stimulus; TC09 now reads every CSR |
| Conclusion | Corrected; every required assertion fires in each configuration |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

### BUG-009 Timeout values in TC06 and TC08

| Field | Value |
|---|---|
| ID | BUG-009 |
| Title | Timeout values in TC06 and TC08 shorter than one DMI access |
| Level | system |
| Found by | TC06 "access while sbbusy sets sbbusyerror", TC08 "data0 access while busy: cmderr 1" |
| Testcase | TC06, TC08, CFG-BASE |
| Seed | 1 |
| Log | first runs in this session; not kept |
| Reproduction | Set `sba_hang_cycles` = 1500 in TC06 or `custom0` = 300 before the busy check of TC08 |
| Symptom | The access meant to hit the busy period came after the timeout |
| Expected | ERR-011 and ERR-003 behavior while busy |
| Root-cause analysis | One DMI access over JTAG takes about 1 us (two 41-bit scans at 49 MHz TCK); 300 or 60 DM cycles end before it. `tb/tb_rvdbg_tests.svh:395`, `tb/tb_rvdbg_tests.svh:474` |
| Evidence | `tb/tb_rvdbg_tests.svh` TC06 and TC08 |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Fix testbench (done): hang 6000 cycles in TC06, custom0 = 20000 for the busy check and 300 for the timeout check of TC08 |
| Conclusion | Corrected |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

### BUG-010 Authentication in CFG-ALT

| Field | Value |
|---|---|
| ID | BUG-010 |
| Title | CFG-ALT tests ran without authentication |
| Level | system |
| Found by | TC01 and TC02 on CFG-ALT |
| Testcase | ALL, CFG-ALT |
| Seed | 1 |
| Log | first CFG-ALT run in this session; not kept |
| Reproduction | Remove the authentication step of `activate()` |
| Symptom | Every gated register read 0; no halt |
| Expected | REQ-SEC-004: with `PARA_AUTH_EN` = 1 the DM is closed until authenticated |
| Root-cause analysis | The test helper did not authenticate; the RTL was correct. `tb/tb_rvdbg_top.sv:516` |
| Evidence | `tb/tb_rvdbg_top.sv` task `activate` |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Fix testbench (done): `activate()` authenticates unless TC13 tests the authentication itself |
| Conclusion | Corrected |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

### BUG-011 Verilator optimization stall

| Field | Value |
|---|---|
| ID | BUG-011 |
| Title | Verilator 5.050 does not finish optimizing the first testbench |
| Level | tool |
| Found by | Build of CFG-BASE: `verilator_bin` ran more than 20 minutes in `V3Gate` (`--debugi 3`) |
| Testcase | build only |
| Seed | not applicable |
| Log | not kept (the debug folder was removed after the bisection) |
| Reproduction | Make `dmi_acc` call `dmi_scan` directly instead of the JTAG server process |
| Symptom | Build never finishes; `--lint-only` and `-fno-gate` also stall |
| Expected | A build in about one minute |
| Root-cause analysis | Verilator inlines every task call; several hundred calls of the scan tasks produce a very large graph. Bisection: the testbench without the testcases builds in 1 s, TC07-TC09 in 107 s, TC03-TC06 more than 150 s. `/*verilator no_inline_task*/` is refused for tasks that use module variables (IMPURE) |
| Evidence | Bisection timings above |
| Classification | Tool or flow issue |
| Confidence | INFERENCE (cause reasoned from the bisection, not from Verilator source) |
| Severity | Medium for the flow: the workaround is required |
| Proposed action | Need more info: keep the workaround (one JTAG server process; testcases post requests), or report to Verilator |
| Conclusion | Workaround in place: the build takes about 80 s per configuration |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Open |

---

### BUG-012 JTAG checker J8/J13 shift count reset in Pause and Exit states

| Field | Value |
|---|---|
| ID | BUG-012 |
| Title | JTAG checker J8/J13 shift count reset in Pause and Exit states |
| Level | testbench |
| Found by | Assertions J8 and J13 of `tb_chk_jtag` (5 ASSERT-FAIL) after the coverage addition to TC01 (walk through Pause-IR, Pause-DR, Exit2) |
| Testcase | TC01, CFG-BASE syn |
| Seed | 1 |
| Log | `sim/base_syn_TC01_s1/sim.log` of 2026-12-15 (replaced by the passing rerun) |
| Reproduction | In `tb/tb_rvdbg_checkers.sv`, `tb_chk_jtag`, reset `shift_n` in every non-shift state again, then run TC01 |
| Symptom | J8/J13 report a wrong captured length after Pause-DR / Exit2-DR, while the TC01 IDCODE value read in two halves of 16 bits is correct |
| Expected | Exit1, Pause and Exit2 keep the shift register (REF-006); the count restarts only in Capture |
| Root-cause analysis | The checker cleared its shift counter in every state other than Shift, so a shift split by Pause counted only the last part. The DTM keeps the register as required (`tb/tb_rvdbg_checkers.sv:97`, `tb_chk_jtag`: counter now cleared only in Capture-DR / Capture-IR) |
| Evidence | TC01 check `o[31:0] == IDCODE` passed in the failing run; after the checker change J8/J13 pass with hits in the Pause walk |
| Classification | Testbench defect |
| Confidence | FACT (the DUT-level check passed in the same run; the corrected testbench passes) |
| Severity | Low: false failure, no escape |
| Proposed action | Fix testbench (done) |
| Conclusion | No RTL change. Rerun on 2026-12-15 passes (`dv_spec.md` Appendix B) |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

---

### BUG-013 TC11 IMPEBREAK address expectation

| Field | Value |
|---|---|
| ID | BUG-013 |
| Title | TC11 IMPEBREAK address expectation |
| Level | testbench |
| Found by | TC11 check of the word at offset 0x380 after the coverage addition (2026-12-15) |
| Testcase | TC11, CFG-BASE syn |
| Seed | 1 |
| Log | `sim/base_syn_TC11_s1/sim.log` of 2026-12-15 (replaced by the passing rerun) |
| Reproduction | In `tb/tb_rvdbg_tests.svh` TC11, expect 0x0010_0073 at 0x380 for every `PARA_PROGBUF_SIZE` |
| Symptom | Read of 0x380 returned 0 with `PARA_PROGBUF_SIZE` = 2 and the check failed |
| Expected | Section 9 memory map: IMPEBREAK at 0x340 + 4 x `PARA_PROGBUF_SIZE`; 0x380 holds IMPEBREAK only when the size is 16 |
| Root-cause analysis | The test placed IMPEBREAK at 0x380 for all sizes. The RTL follows the specification (`rtl/m_rvdbg_dm_mem.sv` padding `w_pb_pad`). `tb/tb_rvdbg_tests.svh:747` (TC11) now expects 0x380 = IMPEBREAK only when PB = 16 and checks 0x340 + 4 x PB in every configuration |
| Evidence | Specification section 9 table row `0x340 + 4 x PARA_PROGBUF_SIZE`; TC11 passes in base, alt, rv32 and min after the change |
| Classification | Testbench defect |
| Confidence | FACT (the DUT-level check passed in the same run; the corrected testbench passes) |
| Severity | Low: false failure, no escape |
| Proposed action | Fix testbench (done) |
| Conclusion | No RTL change. Rerun on 2026-12-15 passes (`dv_spec.md` Appendix B) |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

---

### BUG-014 CVA6 hart hangs on a load trigger written from Debug Mode

| Field | Value |
|---|---|
| ID | BUG-014 |
| Title | CVA6 hart hangs on a load trigger written from Debug Mode (CPU repository, not this IP) |
| Level | system |
| Found by | System test SYS03W (`verification/system`, real RV32 cluster, 2 CVA6 harts, uncommitted Sdtrig RTL of VLSIT_RISCV_CPU on disk 2026-12-15) |
| Testcase | SYS03W; isolation runs SYS03W with `+NOEXEC`, `+LDTD1=60000041`, `+H0RUN`, `SYS_APP_TRIG=60001041 +NOEXEC +NOLDSET` |
| Seed | not applicable (no random stimulus) |
| Log | `system/runs/SYS03W/sim.log:8` (first failure: "hart 1 halts on the load trigger"); `system/runs/SYS03W_apptrig/sim.log:8` |
| Reproduction | `python system/scripts/sys_run.py run SYS03W` |
| Symptom | After the debugger writes `tselect` = 1, `tdata2` = WATCH, `tdata1` = 0x6800_1041 (mcontrol6, load, action 1) through Access Register commands and resumes, hart 1 retires the `jalr` before `lw a4, 0(a1)` (trace cycle 43600) and then retires nothing: no Debug Mode entry, no fetch of 0x800 on the MMIO port (`+ARLOG`), no trap. Every later abstract command ends with `cmderr` 4 |
| Expected | Debug Mode entry with `dcsr.cause` = 2 and `dpc` = the load (CPU HDS DEC-051) |
| Root-cause analysis | Isolation (no CPU file changed): the hang stays with `dmode` 0, with action 0 (breakpoint exception: no trap either), without the execute trigger (`+NOEXEC`), with a `nop` between `jalr` and the load, and with hart 0 running instead of parked in the ROM (`+H0RUN`). It disappears when the application writes the same trigger with `csrw` in M-mode (`SYS_APP_TRIG`): the first load hit halts correctly and an action-0 hit traps with `mcause` 3; the hang comes back as soon as the debugger rewrites the trigger from Debug Mode during the step-over. Execute triggers written from Debug Mode work (SYS03 passes). The defect is therefore in the CPU handling of a load trigger whose CSRs were written in Debug Mode (`rtl/common/modified/cva6/core/trigger_module.sv` and the LSU match path of the VLSIT_RISCV_CPU repository); the exact line is not traced because that repository is owned by another session and was only read. The DM side is excluded: the hart issues no MMIO request at all after the `jalr` |
| Evidence | Retire traces `system/runs/SYS03W*/trace_hart_1.dasm`; MMIO address log of `+ARLOG`; the passing first load hit of `SYS03W_apptrig` |
| Classification | Not a defect |
| Confidence | INFERENCE (cause localised to the CPU by the isolation runs; the CPU line is not identified) |
| Severity | High for the system: data watchpoints set by a debugger hang the hart. No effect on the 030 RTL |
| Proposed action | Need more info: hand the reproduction to the owner of VLSIT_RISCV_CPU (Sdtrig, DEC-051); CPU TC-13 does not cover triggers written in Debug Mode. Keep SYS03W as the known failing test until the CPU is fixed |
| Conclusion | Not a defect of `m_rvdbg_top`; open dependency DEP-002 |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Open |

---

### BUG-015 System test resumed on an armed execute trigger

| Field | Value |
|---|---|
| ID | BUG-015 |
| Title | System test resumed on an armed execute trigger without stepping over it |
| Level | testbench |
| Found by | First run of SYS03 (2026-12-15): after the execute-trigger halt at `fn_h1`, `resumereq` halted the hart again at `fn_h1` |
| Testcase | SYS03 |
| Seed | not applicable |
| Log | first run log replaced by the passing rerun (`system/runs/SYS03/sim.log`) |
| Reproduction | In `system/tb/tb_rvdbg_sys_tests.svh:285`, replace the `step_over` call by a plain `resume(1)` |
| Symptom | Second halt with `dpc` = `fn_h1` and `s5` = 0 |
| Expected | A debugger steps over an action-1 trigger at `dpc`: disable, single-step, re-arm (OpenOCD sequence) |
| Root-cause analysis | An action-1 trigger fires again when the hart re-executes the instruction at `dpc`; the testbench assumed the CPU skips it once. The CPU test TC-13 hides this because its stand-in ROM clears `tdata1` before `dret`. Fixed with task `step_over` (`system/tb/tb_rvdbg_sys_tests.svh:30`) |
| Evidence | SYS03 passes with 93 debugger checks after the change |
| Classification | Testbench defect |
| Confidence | FACT (reproduced, and the corrected sequence passes) |
| Severity | Low: false failure, no escape |
| Proposed action | Fix testbench (done) |
| Conclusion | No RTL change |
| Engineer Confirmation | Pending |
| Engineer |  |
| Date |  |
| Resolution |  |
| Status | Fixed - awaiting regression |

---

## 4. Closing rules

- `Fix RTL`: the bug closes when the Resolution names the commit and the run IDs of the test failing before and passing after the fix (R-311, R-312).
- `Update document`: the bug closes when the Resolution names the document and its new revision.
- `Ignore (waive)`: the bug closes when the Resolution names the waiver ID with its reason, risk and the condition that would reopen it (R-115).
- `Need more info`: the bug stays open; the Resolution states the question and to whom it was asked.
