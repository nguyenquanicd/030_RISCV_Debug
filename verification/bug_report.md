# VLSIT RISC-V Debug System - Bug Report

| Item | Value |
|---|---|
| Document | `verification/bug_report.md` |
| IP | VLSIT RISC-V debug system, top module `m_rvdbg_top`, RTL in `030_RISCV_Debug/rtl/` (git repository `030_RISCV_Debug`, branch `main`) |
| Version | 14 |
| Date | 2026-12-30 |
| Status | Analysis for engineering decision. No row is decided until an engineer fills the Engineer Confirmation column. |
| Author | Claude Opus 5.5 (AI agent, model `claude-opus-5-5`), for Nguyen Quan |
| Companion documents | `verification/dv_spec.md`, `verification/waveforms_sim/waveform_compare.md` (index required by the waveform evidence check) |

**How to read this report.** This is the only list of defects of the IP (R-310): every defect found by a test, a checker, a review or a tool run is here, and the design verification specification refers to it by bug ID. Each bug has one table (R-311). The analysis columns are filled by the author; the last four rows (`Engineer Confirmation`, `Engineer`, `Date`, `Resolution`) are filled only by the engineer who decides (R-312). The author writes `Pending` and leaves the other three empty.

**Note on the order of events.** BUG-001 and BUG-002 are defects of RTL written in this same session by the author. They blocked every later test, so the author corrected them before the engineer's decision and recorded the change in this report. The corrections are therefore applied but not confirmed: the engineer may still reject them. All other bugs are testbench, tool or document items; no RTL was changed for them. Only the final RTL is kept (designer's request, 2026-12-15); the earlier copies and failing logs no longer exist, so the Reproduction rows describe the change to undo instead. On 2026-12-15 both failures were reproduced again by undoing the change in a temporary build; those logs are in `sim/bug_evidence/`.

Allowed `Engineer Confirmation` values: `Pending` (author), `Fix RTL`, `Update document`, `Ignore (waive)`, `Need more info`.

Allowed `Classification` values: `RTL defect`, `Specification defect`, `Specification ambiguity`, `Testbench defect`, `Tool or flow issue`, `Not a defect`.

Allowed `Status` values: `Open`, `Fixed - awaiting regression`, `Closed`.

---

## 1. Index

| Bug ID | Title | Severity | Classification | Proposed action | Engineer Confirmation | Status |
|---|---|---|---|---|---|---|
| BUG-001 | Hart events at 0x100-0x10C never decoded (word index compared with 0x40) | Critical | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-002 | Access Memory write generates the read program | High | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-003 | WF-019 caption "the first beat follows AR by 1 cycle" is ambiguous | Low | Specification ambiguity | Update document (done) | Update document | Closed |
| BUG-004 | Checker D20 expected the first R beat two edges after the wrong reference | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-005 | TC01 could not create a busy Update-DR | Medium | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-006 | Access Memory command word built with 30 bits | Medium | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-007 | User s0/s1 sampled after the halt in TC04 and TC12 | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-008 | Assertions J19 and M8 defined against the specification | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-009 | Timeout values in TC06 and TC08 shorter than one DMI access | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-010 | CFG-ALT tests ran without authentication | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-011 | Verilator 5.050 does not finish optimizing the first testbench | Medium | Tool or flow issue | Fix build script (done) | Update document | Closed |
| BUG-012 | JTAG checker J8/J13 restarted the shift count in Pause and Exit states | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-013 | TC11 expected IMPEBREAK at 0x380 for every program buffer size | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-014 | CVA6 load-address trigger reports its exception on the wrong scoreboard entry (CPU repository, not this IP) | High | Not a defect | Fix RTL in VLSIT_RISCV_CPU (done) | Fix RTL | Closed |
| BUG-015 | System test resumed on an armed execute trigger without stepping over it | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-016 | JTAG checker J21/J22 flagged the asynchronous TAP reset as a rising-edge TDO change | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-017 | DMI checker M8 rejected the spurious nop word that DEC-005 allows after a TCK-only reset | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-018 | TC15 counted DMI writes acknowledged after a TCK reset as lost | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-019 | `command` written while `cmderr` is not 0 is stored and later run by auto-execute | Medium | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-020 | Debug request can be raised while `dmactive` = 0 by the kept halt-on-reset request | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-021 | RESUME flag stays set across a hart reset | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-022 | `hgselect` is writable when there are no external triggers | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-023 | Last `authdata` word is kept in a register | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-024 | `sbaddress1` keeps the bits above `PARA_AXI_ADDR_W` | Low | Specification ambiguity | Update document | Update document | Closed |
| BUG-025 | Authentication model read `o_auth_wr_data` 3 cycles after the strobe | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-026 | Stale DMI response accepted after a TRST-only reset | High | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-027 | Hardened gate output ignores the complement register and the alarm | High | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-028 | Hardened gate opens for one cycle on a closed-to-closed enable change | High | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-029 | Hart reset of the command hart in state GO runs the stale command | Medium | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-030 | abstractcs write while busy does not set cmderr 1 | Medium | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-031 | dmcontrol write with dmactive = 0 pulses ndmreset / hartreset and sets resethaltreq | Medium | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-032 | Halted and unavailable hart reported halted in dmstatus and haltsum0 | Medium | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-033 | Elaboration check misses the PARA_HARTID_BASE range and overflows | Medium | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-034 | Data-word latency of the split write port is not documented | Medium | Specification defect | Update document | Update document | Closed |
| BUG-035 | dtmhardreset keeps the last DMI address and data | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-036 | hgwrite is lost when hgselect = 1 is written without external triggers | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-037 | Hart event raised by a write that does not strobe the hart index | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-038 | Outputs of the unused FSM codes do not behave as IDLE | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-039 | sbcs write during an SBA access changes the completion of that access | Low | RTL defect | Fix RTL | Fix RTL | Closed |
| BUG-040 | TC32 fault on reg_gate uses a force that depends on the forced register | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-041 | CVA6 store buffer assertions fire when the debugger steps over a store (CPU repository, not this IP) | Low | Not a defect | Correct the assertions in VLSIT_RISCV_CPU (done) | Fix RTL | Closed |
| BUG-042 | System testbench does not compile with a CPU that has no triggers | Low | Testbench defect | Fix testbench (done) | Update document | Closed |
| BUG-043 | CVA6 store-address trigger loses the store before it, the hart hangs (CPU repository, not this IP) | High | Not a defect | Fix RTL in VLSIT_RISCV_CPU (done) | Fix RTL | Closed |
| BUG-044 | CVA6 trigger module cannot be used by an external debugger (CPU repository, not this IP) | Medium | Not a defect | Fix RTL in VLSIT_RISCV_CPU (done) | Fix RTL | Closed |

## 2. Summary

| Item | Count |
|---|---|
| Bugs | 44 |
| Critical | 1 |
| High | 6 |
| Medium | 11 |
| Low | 26 |
| Pending confirmation | 0 |
| Engineer confirmed | 44 |
| Closed | 44 |
| Open | 0 |

Regression on the final RTL and testbench (DEC-031, DEC-032 and DEC-034 fixes for BUG-019 to BUG-023, TC16 and TC17 added), 2026-12-15: 170 of 170 runs pass (`dv_spec.md` Appendix B), plus the four ALL runs with 0 assertion failures; system tests SYS01-SYS03 with two CVA6 harts pass, SYS03W fails on CPU defect BUG-014 (`dv_spec.md` Appendix F). The rows marked `Fixed - awaiting regression` stay so until the engineer confirms them and the change is committed (section 4).

Regression on the BUG-026 to BUG-033 fixes (DEC-035, TC18 to TC24 added), 2026-12-23: 72 of 72 runs pass (TC01-TC24, CFG-BASE and CFG-ALT synthesis branch, CFG-ALT metastability branch, seed 1) with 0 assertion failures; TC20 also passes with seeds 2 and 3 at window 100 %. CFG-RV32 and CFG-MIN were linted and elaborated, not simulated. BUG-026 to BUG-033 are closed by commit 340fb22.

Regression on the BUG-034 to BUG-039 changes (DEC-037, TC25 to TC30 added), 2026-12-23: 581 of 581 runs pass with 0 assertion failures (10 builds: CFG-BASE, ALT, RV32, MIN synthesis branch; CFG-BASE and CFG-ALT metastability branch, seeds 1 to 3; the four configurations behind the asynchronous wrapper, seeds 1 and 2, CFG-BASE also at three CLK-NOC periods). TC29 forces FSM states; it does not model a real upset. BUG-034 to BUG-039 are closed by commit 497b8f0. Review item PB-09 is covered by BUG-026 and PB-10 by DEC-006; neither has a bug ID.

Regression on the changes of DEC-038 (TC32 added, TC15 and TC18 extended, M8 without the nop allowance), 2026-12-24: 599 of 599 runs pass with 0 assertion failures (the 10 builds of the 2026-12-23 regression, Verilator 5.054). The M8 allowance described in BUG-017 was removed: since BUG-026 a TRST*-only reset does not touch the DMI crossing. No new bug was found.

Regression on the change of DEC-039 and on the fix of BUG-040, 2026-12-25: 609 of 609 runs pass with 0 assertion failures (the 10 builds of the 2026-12-23 regression, Verilator 5.054; new: the ALL run on both metastability builds with seeds 1 to 3 and on the wrapper builds with seed 2). BUG-040 is closed by commit 59f83b9.

Regression on the `-fno-gate` build option (BUG-011), 2026-12-25 to 2026-12-26: 609 of 609 runs pass with 0 assertion failures (the 10 builds of the 2026-12-23 regression, all built again, Verilator 5.054; same run list as the previous regression, RTL and testcases unchanged). It ran in two parts because it was paused after five builds; all runs of the interrupted sixth build were repeated. BUG-011 is closed by commit 6384177.

Regression of the CPU repository on the BUG-014 fix (VLSIT_RISCV_CPU c86ee47), 2026-12-26: 158 of 158 runs pass (Verilator 5.055, private copy): `rv32_dual` profiles 0 to 2, 88 runs; `rv32_profile` testbench, 36 runs (32-bit and 64-bit, 2 and 4 harts); atomic, CMO, FENCE.I and directory-holder suites, 34 runs. The 32 profile 0 runs were repeated on the original CPU (b3d0539): instruction traces, AXI and pin logs, memory dumps and end times are identical. This CPU configuration has `Sdtrig` = 0, so the regression shows that normal operation is unchanged; the trigger behavior is covered by SYS04 and SYS03W `+NOEXEC` (2026-12-25). In the private copy, the run scripts of the four suites were adapted to this Verilator version: two runtime files and the `VM_DPI=1` flag were added, and exactly 16 known warnings, all in files that the fix does not change, were accepted. The verification folders `p1`, `p2` and `sim` of the CPU repository have their own copy of the original load unit and were not run. BUG-014 is closed by VLSIT_RISCV_CPU commit c86ee47.

Regression on the change of DEC-040, 2026-12-30: 434 of 434 runs pass, TEST-040 passes (402 checks), lint and parameter elaboration as expected. The 10-build regressions above also contain the asynchronous wrapper and more seeds; those builds were not repeated.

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
| Log | The original log of 2026-12-14 was deleted by mistake. Reproduced on 2026-12-15 by restoring `8'h40` in `rtl/m_rvdbg_dm_mem.sv:525` in a temporary build: `verification/sim/bug_evidence/TC02_before_fix_BUG001.log` (first `CHECK-FAIL [TC02] 97004000: hart 0 allhalted`, 4 failures). Pass after: `verification/sim/bug_evidence/TC02_after_fix_BUG001.log` (TEST-END TC02 PASS checks=16 failures=0) |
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
| Resolution | Correction `rtl/m_rvdbg_dm_mem.sv:525` (`8'h10`) committed in `c72275b` (first RTL commit, merged into `main`) and unchanged up to `d642949`. Fail before: `sim/bug_evidence/TC02_before_fix_BUG001.log`. Pass after: `sim/bug_evidence/TC02_after_fix_BUG001.log`, and every regression since (170 of 170 on 2026-12-15). Closed 2026-12-15 |
| Status | Closed |

### BUG-002 Access Memory write generates the read program

| Field | Value |
|---|---|
| ID | BUG-002 |
| Title | Access Memory write generates the read program |
| Level | system |
| Found by | TC12 check "Access Memory 32-bit write" on CFG-ALT; hart trace of the abstract words |
| Testcase | TC12, CFG-ALT (`PARA_ABS_MEM_EN` = 1) |
| Seed | 1 (not random) |
| Log | The original log of 2026-12-14 was deleted by mistake. Reproduced on 2026-12-15 by restoring the old case labels at `rtl/m_rvdbg_dm_ctrl.sv:874` and `:889` (read `3'b100, 3'b101, 3'b110`, write `3'b111`) in a temporary CFG-ALT build: `verification/sim/bug_evidence/TC12_before_fix_BUG002.log` (`CHECK-FAIL [TC12] 24695000: Access Memory 32-bit write`). Pass after: `verification/sim/bug_evidence/TC12_after_fix_BUG002.log` (TEST-END TC12 PASS checks=10 failures=0) |
| Reproduction | In a copy of `rtl/`, put the labels back to `3'b100, 3'b101, 3'b110` (read) and `3'b111` (write) in `m_rvdbg_dm_ctrl.sv:836`, then `python scripts/run_sim.py build alt` and `python scripts/run_sim.py run alt TC12` |
| Symptom | For command 0x0219_0000 (cmdtype 2, aamsize 2, aampostincrement 1, write 1) the hart executes `ld s0, 0x3C8(x0)`, `lbu s0, 0(s0)`, `sd s0, 0x3C0(x0)`: a byte read, not a word write |
| Expected | REF-001 3.7.1.3 and TOP DP-004 / DEC-028: write = 1 stores data0 to the address in data2/data3 (RV64) with the size of `aamsize` |
| Root-cause analysis | `p_com_gen` selects the program with `{cmd[25], cmd[17], cmd[16]}`. Bit 17 is `transfer` of Access Register; in Access Memory it is reserved 0, so a write is `3'b101`, which the case listed among the read labels (`3'b100, 3'b101, 3'b110`); the write label was only `3'b111`. `rtl/m_rvdbg_dm_ctrl.sv:874` (case item "Access Memory read"; line 836 in `c72275b`) |
| Evidence | Hart trace `+HART_TRACE` in the log above, lines `pc=...320 ins=3c803403`, `pc=...324 ins=00046403`, `pc=...328 ins=3c803023` |
| Classification | RTL defect |
| Confidence | FACT |
| Severity | High: every Access Memory write misbehaves when `PARA_ABS_MEM_EN` = 1; the default configuration is not affected |
| Proposed action | Fix RTL: read labels `3'b100, 3'b110`, write labels `3'b101, 3'b111`. Fail before: TC12 CFG-ALT. Pass after: TC12 CFG-ALT in `dv_spec.md` Appendix B |
| Conclusion | The program selector uses a bit that Access Memory does not define; the author applied the correction and recommends keeping it |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat, recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Correction (read labels `3'b100, 3'b110`, write labels `3'b101, 3'b111`, now `rtl/m_rvdbg_dm_ctrl.sv:874` and `:889`) committed in `c72275b` (first RTL commit, merged into `main`) and unchanged up to `d642949`. Fail before: `sim/bug_evidence/TC12_before_fix_BUG002.log`. Pass after: `sim/bug_evidence/TC12_after_fix_BUG002.log`, and every regression since (170 of 170 on 2026-12-15). Closed 2026-12-15 |
| Status | Closed |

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
| Conclusion | The drawing and the RTL agree; only the caption needed rewording. Done 2026-12-15 in the TOP specification (WF-019 caption and WaveJSON `foot`, SVG re-rendered); committed in `3ce6ee9` |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` WF-019 caption and WaveJSON `foot` reworded; first committed in `3ce6ee9` (HDS revision 0.1), kept in revision 0.2 (`4f5a5fe`, `main` `7f92630`). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_checkers.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `c72275b` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_tests.svh`), not the RTL; the RTL was not changed for this bug. Correction committed in `c72275b` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_tests.svh`), not the RTL; the RTL was not changed for this bug. Correction committed in `c72275b` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_tests.svh`), not the RTL; the RTL was not changed for this bug. Correction committed in `c72275b` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_checkers.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `c72275b` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_tests.svh`), not the RTL; the RTL was not changed for this bug. Correction committed in `c72275b` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_top.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `c72275b` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Symptom | Build never finishes. With 5.054, one direct-call build was stopped after 420 s; the current testbench builds, but the `V3Gate` pass takes most of the Verilator time |
| Expected | A build in about one minute |
| Root-cause analysis | Two effects, measured with Verilator 5.054 on 2026-12-25. (1) `V3Gate` is slow on this testbench: 148.6 s of 187.9 s in the stage times of the CFG-ALT build. (2) Verilator inlines every task call: with direct calls instead of the JTAG server, 244 MB of C++ was written before the time limit, against 15.6 MB with the server. `-fno-inline-funcs` is refused (IMPURE tasks) and `-fno-inline-funcs-eager` does not help. Earlier bisection with 5.050: without the testcases 1 s, TC07-TC09 107 s, TC03-TC06 more than 150 s |
| Evidence | CFG-BASE, Verilator 5.054, 2026-12-25: CPU time of Verilator 113 s with `V3Gate` and 9.1 s with `-fno-gate`; the ALL run passes on both builds with identical logs (simulation 28.3 s and 24.6 s with seed 1, 30.5 s and 27.8 s with seed 2). Regression with `-fno-gate`: 609 of 609 runs pass, 0 assertion failures (section 2). Bisection timings above |
| Classification | Tool or flow issue |
| Confidence | FACT for the time spent in `V3Gate` and the size of the generated code; the reason inside Verilator was not studied |
| Severity | Medium for the flow: the JTAG server is required |
| Proposed action | Build with `-fno-gate` (`scripts/run_sim.py`) and keep the JTAG server process: the option alone does not make direct calls usable |
| Conclusion | Corrected in the build script. The JTAG server process stays, because `-fno-gate` does not reduce the code that Verilator generates for direct calls |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-25: "Phân tích và sừa bug 011 luôn", recorded by the author; it replaces "Need more info" of the same day) |
| Date | 2026-12-25 |
| Resolution | `scripts/run_sim.py` passes `-fno-gate` to Verilator. The allowed decision values have no flow entry, so the decision to fix is recorded as `Update document`: the changed file is the build script, not the RTL. Why `V3Gate` is slow inside Verilator was not studied and no report was sent to the Verilator project. Committed in `6384177`. Closed 2026-12-26 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_checkers.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `bb55c94` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_tests.svh`), not the RTL; the RTL was not changed for this bug. Correction committed in `bb55c94` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

---

### BUG-014 CVA6 load-address trigger reports its exception on the wrong scoreboard entry

| Field | Value |
|---|---|
| ID | BUG-014 |
| Title | CVA6 load-address trigger reports its exception on the wrong scoreboard entry, the hart hangs (CPU repository, not this IP) |
| Level | system |
| Found by | System test SYS03W (`verification/system`, real RV32 cluster, 2 CVA6 harts, uncommitted Sdtrig RTL of VLSIT_RISCV_CPU on disk 2026-12-15) |
| Testcase | SYS04 (added 2026-12-25: load trigger with action 0, 73 traps on hart 1 and 9 on hart 0); SYS03W and SYS03W with `+NOEXEC`; isolation runs of 2026-12-15 with `+NOEXEC`, `+LDTD1=...`, `+H0RUN`, `SYS_APP_TRIG`; probe runs (`+PROBE`, `tb/tb_rvdbg_sys_probe.svh`) |
| Seed | not applicable (no random stimulus) |
| Log | `system/runs/SYS03W/sim.log:8` (first failure: "hart 1 halts on the load trigger"); probe evidence `system/runs/SYS03W_probe/sim.log` (cycles 17958-17970) and `system/runs/SYS03W_apptrig_probe/sim.log` (cycles 13544-13545, 37029-37039) |
| Reproduction | Build the CPU with `Sdtrig`, `SdtrigMcontrol6`, `SdtrigMcontrol6ExecAddr` and `SdtrigMcontrol6LoadAddr` = 1 and `SdtrigSupportedActions` = 2'b11, then `python system/scripts/sys_run.py run SYS04`. The committed CPU configuration (b3d0539) has `Sdtrig` = 0, so the defect is dormant there |
| Symptom | After the debugger writes `tselect` = 1, `tdata2` = WATCH, `tdata1` = 0x6800_1041 (mcontrol6, load, action 1) through Access Register commands and resumes, hart 1 retires the `jalr` before `lw a4, 0(a1)` (trace cycle 43600) and then retires nothing: no Debug Mode entry, no fetch of 0x800 on the MMIO port (`+ARLOG`), no trap. Every later abstract command ends with `cmderr` 4 |
| Expected | Debug Mode entry with `dcsr.cause` = 2 and `dpc` = the load (CPU HDS DEC-051) |
| Root-cause analysis | Probe on hart 1 (2026-12-15): the trigger matches the load in its issue cycle (`fire_req_LA`), but `trigger_module` only registers the cancel (VLSIT_RISCV_CPU `rtl/common/modified/cva6/core/trigger_module.sv:811-816`). One cycle later the load unit kills the request and raises the exception with `trans_id_o = lsu_ctrl_i.trans_id` (`load_unit.sv:520-524`, upstream CVA6 code), but `lsu_ctrl_i` is then zero: the exception goes to scoreboard entry 0 instead of the load entry (1 in SYS03W), the load never completes and commit stops. It works only when the load holds entry 0, which happens right after the flush of a `csrw tdata1` (`scoreboard.sv:285` resets the issue pointer); this is why the application-armed case and CPU TC-13 pass and why the first analysis wrongly blamed Debug Mode writes. Second defect in the same cycles: the load is sent to the cache and granted before the kill (`dreq=1 gnt=1`), so a "before" load trigger still accesses memory. The DM is not involved: the hart issues no request to the debug window |
| Evidence | Original load unit: SYS04 FAIL, both harts hang (`system/runs/SYS04_before_fix/sim.log`); SYS03W `+NOEXEC` FAIL, hart 1 hangs (`system/runs/SYS03W_noexec_before_fix/sim.log`; cycle 17961 `ctrl_tid=1`, cycle 17962 `tid_o=0`). Fixed load unit, same configuration and programs: SYS04 PASS in 10412 cycles (`system/runs/SYS04/sim.log`); SYS03W `+NOEXEC` halts at the load, steps over it and runs to the end (`system/runs/SYS03W_noexec/sim.log`; cycle 17962 `tid_o=1`; second halt, cycle 41419, `tid_o=5`). SYS01 and SYS02 PASS on both with identical instruction traces of both harts. Lint of the `cva6` core with `Sdtrig` = 0 and 1: no new message in `load_unit.sv`. Original analysis: VLSIT_RISCV_CPU `project_support/reports/sdtrig_load_trigger_trans_id_2026-12-15/BUG_REPORT.md` |
| Classification | Not a defect |
| Confidence | FACT for the wrong scoreboard entry and its correction (traced cycle by cycle, before and after); INFERENCE for the three additional cases |
| Severity | High for the system: any data watchpoint whose load is not in scoreboard entry 0 hangs the hart. No effect on the 030 RTL |
| Proposed action | Fix RTL in the VLSIT_RISCV_CPU repository, file `rtl/common/modified/cva6/core/load_unit.sv`. The author proposal of 2026-12-16 (option A') covered only the wrong scoreboard entry. Reading the same branch showed three more cases, which the fix also covers (INFERENCE from the RTL; not reproduced one by one): (1) a matching load that was not granted stays in the LSU buffer and runs again before the flush; (2) the response of an older load in the cancel cycle is overwritten by the exception; (3) `kill_req` is raised although no request was granted in the previous cycle |
| Conclusion | Not a defect of `m_rvdbg_top`. The load unit fix was tested in an isolated copy of the CPU repository and is on its `main` branch since 2026-12-26 (c86ee47, pushed). Watchpoints also need the points under Resolution (DEP-002) |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-25: "Bạn hãy phân tích av2 fix bug 014 luông", recorded by the author; it replaces "Need more info" of the same day) |
| Date | 2026-12-25 |
| Resolution | The exception is reported with the identifier and address of the last load buffer entry when the matching load was already accepted, else with those of the load still presented. That load is then removed, the report waits for the write-back of an older load, and only a granted request is killed. With `Sdtrig` = 0 the cancel input is tied to 0 and the added logic is inactive. Not corrected by this fix, seen in both CPU builds and outside the load unit: (a) execute triggers with action 1 set by the debugger do not halt the hart (SYS03 and SYS03W without `+NOEXEC` fail); (b) `dcsr.cause` is 3 instead of 2 after a trigger halt; (c) `tinfo` reads 0x01008078; (d) a write of type 0 to `tdata1` does not flush the pipeline, and in SYS04 the next load still trapped. Committed in VLSIT_RISCV_CPU as `c86ee47`, merged into its `main` and pushed on 2026-12-26 after the regression of that repository (158 of 158 runs pass, section 2). Failing before and passing after the fix: SYS04 (`system/runs/SYS04_before_fix`, `system/runs/SYS04`). Points (a) to (d) are not part of this bug; they are BUG-044. Closed 2026-12-26 (designer in chat: "Đóng BUG-014", recorded by the author) |
| Status | Closed |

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
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/system/tb/tb_rvdbg_sys_tests.svh`), not the RTL; the RTL was not changed for this bug. Correction committed in `bb55c94` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15, system tests SYS01-SYS03 PASS). Closed 2026-12-16 |
| Status | Closed |

### BUG-016 JTAG checker J21/J22 and the asynchronous TAP reset

| Field | Value |
|---|---|
| ID | BUG-016 |
| Title | JTAG checker J21/J22 flagged the asynchronous TAP reset as a rising-edge TDO change |
| Level | testbench |
| Found by | First run of TC15 (TEST-032), 2026-12-15: `ASSERT-FAIL J21 at 150190000` and `J22` at the same time |
| Testcase | TC15 |
| Seed | 1 |
| Log | `verification/sim/base_syn_TC15_s1/sim.log` (first run replaced by the passing rerun) |
| Reproduction | In `verification/tb/tb_rvdbg_checkers.sv`, `tb_chk_jtag`, set the antecedent of J21 and J22 back to `1'b1` and run `python scripts/run_sim.py run base TC15` |
| Symptom | TDO and TDO_OE differ at a rising TCK edge from the value sampled at the previous falling edge |
| Expected | IEEE 1149.1 lets TDO change only at the falling edge in normal operation; an asserted TRST* resets the TAP asynchronously, and TDO_OE then falls at once (REF-006) |
| Root-cause analysis | The checker compared every rising edge with the last falling edge, including the cycle in which `i_jtag_trst_n` fell. The RTL reset TDO_OE asynchronously, as specified. Fixed: a cycle with a TRST* assertion since the last falling edge is not checked (`verification/tb/tb_rvdbg_checkers.sv:111`, `rst_seen`) |
| Evidence | The failing time 150190000 is 10 ns after the TCK reset at 150180000 printed by TC15; no failure in normal operation in 150 regression runs |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low: false failure, no escape |
| Proposed action | Fix testbench (done) |
| Conclusion | No RTL change |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_checkers.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `3ce6ee9` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

### BUG-017 DMI checker M8 and the spurious nop word after a TCK-only reset

| Field | Value |
|---|---|
| ID | BUG-017 |
| Title | DMI checker M8 rejected the spurious nop word that DEC-005 allows after a TCK-only reset |
| Level | testbench |
| Found by | TC15, 2026-12-15: `ASSERT-FAIL M8 at 257319000: only op 1 and 2 reach the DM`, 4 ns after a TCK reset |
| Testcase | TC15 |
| Seed | 1 |
| Log | `verification/sim/base_syn_TC15_s1/sim.log` (first run replaced by the passing rerun) |
| Reproduction | In `tb_chk_dmi`, remove the `nop_ok` term of M8 and run TC15 |
| Symptom | A request word with op 0 reaches `u_dm_ctrl` after `i_rst_n_tck` alone was asserted |
| Expected | TOP section 7.2 CDC-001 and DEC-005: the TCK reset clears the source half of `u_dmi_req_cdc` only; when its toggle was 1 the destination sees one new word with payload 0, that is op 0 (nop), which has no effect |
| Root-cause analysis | M8 was written for normal operation and did not include the documented reset case. Fixed: M8 accepts one op-0 word after each TCK reset (`verification/tb/tb_rvdbg_checkers.sv:382`, `nop_ok`) |
| Evidence | TC15 checks that no DMI write is lost or duplicated after that word (6 rounds, ratios 1-16, all pass); the DM decodes only op 1 and 2 (`m_rvdbg_dm_ctrl.sv`, `w_dmi_rd` / `w_dmi_wr`) |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low: false failure, no escape |
| Proposed action | Fix testbench (done) |
| Conclusion | No RTL change; the behavior is the documented one |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_checkers.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `3ce6ee9` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

### BUG-018 TC15 lost-write check after a TCK reset

| Field | Value |
|---|---|
| ID | BUG-018 |
| Title | TC15 counted DMI writes acknowledged after a TCK reset as lost |
| Level | testbench |
| Found by | First run of TC15, 2026-12-15: `round 0: every acknowledged write performed exactly once` failed; writes 4 to 11 reported acknowledged but never performed |
| Testcase | TC15 |
| Seed | 1 |
| Log | `verification/sim/base_syn_TC15_s1/sim.log` (first run replaced by the passing rerun) |
| Reproduction | In `tc15`, change the lost condition back to `ack[k] && (kind == 0 \|\| pre[k])` |
| Symptom | Writes after the TCK reset read status 0 but are not on the bus |
| Expected | After a TAP reset the JTAG server is out of step (instruction register back to IDCODE) until the test resets the TAP and selects dmi again; its scans in that window are not DMI accesses, so their status 0 is not an acknowledgement |
| Root-cause analysis | The first version of the check counted those scans as acknowledged. Fixed: only accesses that ended before the reset count (`pre[k]`), for both reset kinds (`verification/tb/tb_rvdbg_tests.svh:967`) |
| Evidence | The four writes before the reset were each performed once; the fifth (cut by the reset) was performed once (allowed); the 4 writes after recovery are performed once in every round |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low: false failure, no escape |
| Proposed action | Fix testbench (done) |
| Conclusion | No RTL change |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_tests.svh`), not the RTL; the RTL was not changed for this bug. Correction committed in `3ce6ee9` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |

### BUG-019 `command` written while `cmderr` is not 0 is stored and later run by auto-execute

| Field | Value |
|---|---|
| ID | BUG-019 |
| Title | `command` written while `cmderr` is not 0 is stored and later run by auto-execute |
| Level | block (u_dm_ctrl, abstract command front end) |
| Found by | Specification-to-RTL audit of 2026-12-15 (FSM and operation review of TOP 10.1/10.2 against `m_rvdbg_dm_ctrl.sv`); then reproduced by the new testcase TC16 |
| Testcase | TC16 (CFG-BASE), checks "auto-execute re-ran the last accepted (unsupported) command, not B" and "a0 still unchanged after auto-execute" (`verification/tb/tb_rvdbg_tests.svh:1030-1036`) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC16_before_fix_BUG019_BUG021.log` (CHECK-FAIL at 33424000 ps). Pass after: `verification/sim/bug_evidence/TC16_after_fix_BUG019_BUG021.log` (TEST-END TC16 PASS checks=14 failures=0) |
| Reproduction | `python scripts/run_sim.py build base` then `python scripts/run_sim.py run base TC16` with the RTL before the fix (copy kept as `m_rvdbg_dm_ctrl.sv.pre_bug019` in the session scratchpad; to recreate, remove the `(reg_cmderr == 3'd0)` term at `rtl/m_rvdbg_dm_ctrl.sv:1007`). Sequence: halt hart 1; write `command` = 0xFF00_0000 (unsupported, `cmderr` = 2); write `data0`; write `command` B = Access Register write of a0 (regno 0x100A) while `cmderr` = 2; clear `cmderr`; set `abstractauto.autoexecdata[0]`; write `data0` |
| Symptom | The `data0` write auto-executes command B (a0 = 0x5A5A_1234, `cmderr` = 0) although B was written while `cmderr` = 2. The debugger expects the last accepted command, the unsupported one, which ends with `cmderr` = 2 and does not touch a0 |
| Expected | REF-001 §3.14.7 (`command`): if `cmderr` is non-zero, writes to this register are ignored. REQ-FUNC-018: auto-execute runs the last command written. TOP 10.1 cmd accept row |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:1007-1008` (before the fix 999-1000): `if (w_cmd_wr && !w_busy) reg_cmd <= w_req_wdata;` stored every `command` write while not busy. The start condition `w_cmd_go` (line 809) already required `reg_cmderr == 0`, so the write itself started nothing, but the stored value replaced the last accepted command. `reg_autoexec_pend` (line 998) later issues `reg_cmd`, which now held the ignored value |
| Evidence | TC16 run before and after the one-term change (logs above): before, checks 1035 and 1036 fail (auto-execute gives `cmderr` 0 and writes a0); after, all 14 checks pass. Regression on all configurations: see Resolution |
| Classification | RTL defect |
| Confidence | FACT (shown by the run before and after the change) |
| Severity | Medium: after an error, a debugger that uses auto-execute (for example a memory fill with `autoexecdata`) runs a command it believes was rejected; this can write the wrong register or memory word |
| Proposed action | Fix RTL: store `command` only when `busy` = 0 and `cmderr` = 0 (`rtl/m_rvdbg_dm_ctrl.sv:1007`) |
| Conclusion | Missing `cmderr` term on the `command` store; corrected by one term, no port, latency, CSR or logic-depth change (CLK-DM still 20/20 levels). Spec: TOP 10.1 cmd accept row and DEC-032 updated |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-15: "Fix BUG-019 và BUG-021 trong RTL", recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (DEC-032). Fail before: `sim/bug_evidence/TC16_before_fix_BUG019_BUG021.log` (4 of 14 checks fail). Pass after: `sim/bug_evidence/TC16_after_fix_BUG019_BUG021.log`. Full regression on the fixed RTL, 2026-12-15: 160 of 160 runs PASS (TC01-TC16, 4 configurations synthesis branch, CFG-BASE and CFG-ALT metastability branch seeds 1-3), ALL runs 4 of 4 with 0 assertion failures, clock ratios 10 of 10, negative runs 15 of 15 detected, line coverage 99.07 % (1171 of 1182). Rule check, lint, parameter elaboration (6 configurations) and CLK-DM logic depth 20/20 pass. Committed in `4f5a5fe` on `feature/rvdbg-dec031-g2` (2026-12-15), merged into `main`; closed 2026-12-15. |
| Status | Closed |

### BUG-020 Debug request can be raised while `dmactive` = 0 by the kept halt-on-reset request

| Field | Value |
|---|---|
| ID | BUG-020 |
| Title | Debug request can be raised while `dmactive` = 0 by the kept halt-on-reset request |
| Level | block (u_dm_ctrl, hart control) |
| Found by | Specification-to-RTL audit of 2026-12-15 (four read-only reviews of the TOP specification against the RTL); then reproduced by the new testcase TC17 |
| Testcase | TC17 in CFG-BASE, CFG-ALT and CFG-RV32, checks "no debug request after a hart reset while dmactive = 0", "the hart runs after its reset", "no late halt when dmactive returns to 1", "hart still running" (`verification/tb/tb_rvdbg_tests.svh:1088-1095`) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC17_before_fix_base.log`, `_alt.log`, `_rv32.log` (first CHECK-FAIL at 13819000 ps in CFG-BASE). Pass after: `verification/sim/bug_evidence/TC17_after_fix_{base,alt,rv32}.log` |
| Reproduction | `python scripts/run_sim.py build base` then `python scripts/run_sim.py run base TC17` with the RTL before the fix (copy `m_rvdbg_dm_ctrl.sv.pre_bug020` in the session scratchpad). Sequence: `setresethaltreq` for hart 1; write `dmcontrol` = 0 (`dmactive` = 0); reset hart 1 from outside the DM (`ext_hart_rst`, a watchdog or power-domain reset; `hartreset` cannot be written while `dmactive` = 0); count `o_ctrl_hart_debug_req[1]` for 100 cycles; write `dmactive` = 1 and count again |
| Symptom | `o_ctrl_hart_debug_req[1]` rises while `dmactive` = 0 and the hart enters debug mode with no debugger connected; it is still halted after `dmactive` returns to 1 |
| Expected | TOP section 18 (safety goal): all hart outputs are 0 while `dmactive` = 0. REF-001 §3.14.2: `dmactive` = 0 puts the DM in its reset state; only `resethaltreq` may be kept |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:503` (before the fix 496): `reg_dbg_req` needed only `w_auth` (the gate), not `dmactive`. `reg_rsthalt_pend` (line 497, before 493) was armed by a hart reset with `resethaltreq` = 1 and kept across RST-SOFT-DM, so the request rose during and after `dmactive` = 0 |
| Evidence | TC17 run before and after the change in three configurations (logs above): before, 4 checks fail in each; after, all checks pass. The positive control (hart reset with `dmactive` = 1 halts the hart, `resethaltreq` kept across `dmactive` = 0) passes before and after |
| Classification | RTL defect |
| Confidence | FACT (shown by the run before and after the change) |
| Severity | Low: needs `resethaltreq` set by a debugger that then disconnects, followed by a hart reset; the effect is a hart stopped with no debugger, which looks like a hang |
| Proposed action | Fix RTL (option a): gate `reg_dbg_req` with `reg_dmactive` (line 503); clear and do not arm `reg_rsthalt_pend` while `dmactive` = 0 (line 497). `resethaltreq` itself stays kept |
| Conclusion | Missing `dmactive` term on the hart debug request and the pending halt on reset; corrected with two terms, no port, latency or CSR change. Spec: TOP 7.3 RST-SOFT-DM row, M02 section 11 and DEC-034 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-15: "Theo khuyến nghị" for BUG-020, BUG-022, BUG-023 and BUG-024, recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (DEC-034). Fail before and pass after: TC17 logs above. Full regression on the fixed RTL, 2026-12-15: 170 of 170 runs PASS (TC01-TC17, 4 configurations synthesis branch, CFG-BASE and CFG-ALT metastability branch seeds 1-3), ALL runs 4 of 4 with 0 assertion failures, clock ratios 10 of 10, negative runs 15 of 15 detected, line coverage 99.07 % (1177 of 1188). Rule check, lint, parameter elaboration (6 configurations) and CLK-DM logic depth 20/20 pass. Committed in `4f5a5fe` on `feature/rvdbg-dec031-g2` (2026-12-15), merged into `main`; closed 2026-12-15. |
| Status | Closed |

### BUG-021 RESUME flag stays set across a hart reset

| Field | Value |
|---|---|
| ID | BUG-021 |
| Title | RESUME flag stays set across a hart reset |
| Level | block (u_dm_ctrl, hart control) |
| Found by | Specification-to-RTL audit of 2026-12-15 (TOP 5.4 invariant 4 against `m_rvdbg_dm_ctrl.sv`); then reproduced by the new testcase TC16 |
| Testcase | TC16 (CFG-BASE), checks "hart reset cleared the RESUME flag" and "hart stays halted: no resume from a stale flag" (`verification/tb/tb_rvdbg_tests.svh:1051-1058`) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC16_before_fix_BUG019_BUG021.log` (CHECK-FAIL at 48866000 ps and 62148000 ps). Pass after: `verification/sim/bug_evidence/TC16_after_fix_BUG019_BUG021.log` |
| Reproduction | Same build and run as BUG-019 (TC16, second part). Sequence: halt hart 1; hold the hart model (`hold[h]` = 1, the hart cannot fetch, so it never writes RESUMING); write `resumereq` (RESUME flag set); write `hartreset` = 1 then 0 (the hart model stays in reset 24 cycles); release the hold; after the reset the hart runs; acknowledge `havereset`; halt the hart again and wait 100 cycles |
| Symptom | After the hart reset `dut.u_dm_ctrl.reg_flag_resume[1]` is still 1. When the hart is halted again, the ROM reads the stale RESUME flag, the hart writes RESUMING and runs: `dmstatus.allhalted` = 0 and `allresumeack` = 1 although no resume was requested |
| Expected | TOP 5.4 invariant 4: a RESUME flag is set only for a halted hart and ends when that hart leaves the halted state. A hart reset ends the halted state (`halted` clears, `m_rvdbg_dm_ctrl.sv:478`), so the flag must clear too. REF-001 §3.5: a hart resumes only on a `resumereq` (or a resume group) after it halted |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:507-517` (before the fix 504-512): `reg_flag_resume[i]` was cleared only by the RESUMING event, `dmactive` = 0 or a gate closure. `i_sec_hart_in_rst[i]` cleared `reg_halted[i]` but not the flag. A reset between `resumereq` and the RESUMING write therefore left the flag set for the next halt. In the gate-closed branch (line 501) the flag was also set for a hart in reset in the cycle where `reg_halted` had not yet cleared |
| Evidence | TC16 run before and after the change (logs above): before, checks 1051 and 1058 fail; after, all 14 checks pass. Regression on all configurations: see Resolution |
| Classification | RTL defect |
| Confidence | FACT (shown by the run before and after the change) |
| Severity | Low: needs a hart reset inside the short window between `resumereq` and the RESUMING write (or a hart that cannot fetch); the effect is that the next halt does not stay halted, which the debugger sees as a failed halt |
| Proposed action | Fix RTL: clear `reg_flag_resume[i]` while `i_sec_hart_in_rst[i]` = 1 (separate statement after the resume branch, `rtl/m_rvdbg_dm_ctrl.sv:518-519`, last assignment wins) and mask the gate-closed set with `~i_sec_hart_in_rst[i]` (line 501) |
| Conclusion | Missing reset term on the RESUME flag; corrected with two terms, no port, latency or CSR change, logic depth CLK-DM 20/20. Spec: TOP 5.4 invariant 4 and DEC-032 updated |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-15: "Fix BUG-019 và BUG-021 trong RTL", recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (DEC-032). Fail before: `sim/bug_evidence/TC16_before_fix_BUG019_BUG021.log` (4 of 14 checks fail). Pass after: `sim/bug_evidence/TC16_after_fix_BUG019_BUG021.log`. Full regression on the fixed RTL, 2026-12-15: 160 of 160 runs PASS (TC01-TC16, 4 configurations synthesis branch, CFG-BASE and CFG-ALT metastability branch seeds 1-3), ALL runs 4 of 4 with 0 assertion failures, clock ratios 10 of 10, negative runs 15 of 15 detected, line coverage 99.07 % (1171 of 1182). Rule check, lint, parameter elaboration (6 configurations) and CLK-DM logic depth 20/20 pass. Committed in `4f5a5fe` on `feature/rvdbg-dec031-g2` (2026-12-15), merged into `main`; closed 2026-12-15. |
| Status | Closed |

### BUG-022 `hgselect` is writable when there are no external triggers

| Field | Value |
|---|---|
| ID | BUG-022 |
| Title | `hgselect` is writable when there are no external triggers |
| Level | block (u_dm_ctrl, halt groups) |
| Found by | Specification-to-RTL audit of 2026-12-15 (four read-only reviews of the TOP specification against the RTL); then reproduced by the new testcase TC17 |
| Testcase | TC17 in CFG-RV32 (halt groups on, external triggers off), check "hgselect reads 0 without external triggers" (`verification/tb/tb_rvdbg_tests.svh:1107`); in CFG-BASE the same step checks that `hgselect` = 1 is stored when triggers exist |
| Seed | 1 (the path is not random) |
| Log | Fail before: `verification/sim/bug_evidence/TC17_before_fix_rv32.log` (CHECK-FAIL at 42437000 ps). Pass after: `verification/sim/bug_evidence/TC17_after_fix_rv32.log` |
| Reproduction | `python scripts/run_sim.py build rv32` and `python scripts/run_sim.py run rv32 TC17` with the RTL before the fix. Sequence: write `dmcs2` = 0x1 (`hgselect` = 1), read `dmcs2`. No configuration of the earlier regression had halt groups with no external trigger, so CFG-RV32 now sets `PARA_EXT_TRIGGER_NUM` = 0 (`scripts/run_sim.py`) |
| Symptom | `dmcs2.hgselect` reads 1; from then on `group` reads 0 and `hgwrite` writes act on a trigger that does not exist |
| Expected | REF-001 §3.14.17: `hgselect` is 0 (read-only) when the DM has no external triggers |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:624` (before 618): `reg_hgselect <= w_req_wdata[0];` in every configuration |
| Evidence | TC17 in CFG-RV32 before and after (logs above); CFG-BASE keeps `hgselect` = 1 (positive control) |
| Classification | RTL defect |
| Confidence | FACT (shown by the run before and after the change) |
| Severity | Low: a debugger that probes `hgselect` to find external triggers sees one that does not exist |
| Proposed action | Fix RTL: `reg_hgselect <= w_req_wdata[0] & (PARA_EXT_TRIGGER_NUM != 0)` (line 624) |
| Conclusion | Missing configuration term; corrected with one term. Spec: TOP section 9 `dmcs2` row and DEC-034 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-15: "Theo khuyến nghị" for BUG-020, BUG-022, BUG-023 and BUG-024, recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (DEC-034). Fail before and pass after: TC17 CFG-RV32 logs above. Full regression on the fixed RTL, 2026-12-15: 170 of 170 runs PASS (TC01-TC17, 4 configurations synthesis branch, CFG-BASE and CFG-ALT metastability branch seeds 1-3), ALL runs 4 of 4 with 0 assertion failures, clock ratios 10 of 10, negative runs 15 of 15 detected, line coverage 99.07 % (1177 of 1188). Rule check, lint, parameter elaboration (6 configurations) and CLK-DM logic depth 20/20 pass. Committed in `4f5a5fe` on `feature/rvdbg-dec031-g2` (2026-12-15), merged into `main`; closed 2026-12-15. |
| Status | Closed |

### BUG-023 Last `authdata` word is kept in a register

| Field | Value |
|---|---|
| ID | BUG-023 |
| Title | Last `authdata` word is kept in a register |
| Level | block (u_dm_ctrl, authentication port) |
| Found by | Specification-to-RTL audit of 2026-12-15 (four read-only reviews of the TOP specification against the RTL); then reproduced by the new testcase TC17 |
| Testcase | TC17 in CFG-ALT (`PARA_AUTH_EN` = 1), checks "the engine received the authdata word with the strobe", "o_auth_wr_data is 0 after the strobe", "still authenticated" (`verification/tb/tb_rvdbg_tests.svh:1115-1118`) |
| Seed | 1 (the path is not random) |
| Log | Fail before: `verification/sim/bug_evidence/TC17_before_fix_alt.log` (CHECK-FAIL at 49067000 ps). Pass after: `verification/sim/bug_evidence/TC17_after_fix_alt.log` |
| Reproduction | `python scripts/run_sim.py build alt` and `python scripts/run_sim.py run alt TC17` with the RTL before the fix. Sequence: write `authdata` = 0xA5A5_0001, wait 10 cycles, sample `o_auth_wr_data` |
| Symptom | `o_auth_wr_data` keeps 0xA5A5_0001 (the key) until the next RST-DM |
| Expected | TOP section 18: the authentication data is not kept in the IP; TOP 6.2: `o_auth_wr_data` is valid with `o_auth_wr_valid` |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:1166-1169` (before 1152-1153): `reg_auth_wr_data` loaded the word on a write and had no other load, so it held the last key |
| Evidence | TC17 in CFG-ALT before and after (logs above). The fix exposed a testbench defect: the authentication model read the data 3 cycles after the strobe (BUG-025); it was corrected first, and the positive checks pass before and after |
| Classification | RTL defect |
| Confidence | FACT (shown by the run before and after the change) |
| Severity | Low: the key stays visible on an internal bus and in 32 flops, readable by scan or by a probe |
| Proposed action | Fix RTL (option a): load 0 in every cycle without an `authdata` write (line 1169) |
| Conclusion | Register without a clear; corrected, no port or latency change (the data is still valid in the strobe cycle). Spec: TOP 6.2 `o_auth_wr_data`, section 18, M02 port table and DEC-034 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-15: "Theo khuyến nghị" for BUG-020, BUG-022, BUG-023 and BUG-024, recorded by the author) |
| Date | 2026-12-15 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (DEC-034). Fail before and pass after: TC17 CFG-ALT logs above. Full regression on the fixed RTL, 2026-12-15: 170 of 170 runs PASS (TC01-TC17, 4 configurations synthesis branch, CFG-BASE and CFG-ALT metastability branch seeds 1-3), ALL runs 4 of 4 with 0 assertion failures, clock ratios 10 of 10, negative runs 15 of 15 detected, line coverage 99.07 % (1177 of 1188). Rule check, lint, parameter elaboration (6 configurations) and CLK-DM logic depth 20/20 pass. Committed in `4f5a5fe` on `feature/rvdbg-dec031-g2` (2026-12-15), merged into `main`; closed 2026-12-15. |
| Status | Closed |

### BUG-024 `sbaddress1` keeps the bits above `PARA_AXI_ADDR_W`

| Field | Value |
|---|---|
| ID | BUG-024 |
| Title | `sbaddress1` keeps the bits above `PARA_AXI_ADDR_W` |
| Level | review |
| Found by | Specification-to-RTL audit of 2026-12-15 (four read-only reviews of the TOP specification against the RTL) |
| Testcase | none yet |
| Seed | not applicable |
| Log | none: found by code reading, not by a run |
| Reproduction | `PARA_AXI_ADDR_W` = 48: write `sbaddress1` = 0xFFFF_FFFF and read it back |
| Symptom | The earlier TOP text said unused high bits read 0; REF-001 leaves bits above `sbasize` to the implementation. Visible only for 32 < `PARA_AXI_ADDR_W` < 64 |
| Expected | See Symptom (REF-001 or TOP specification text) |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:1293,1319`: all 32 bits of `sbaddress1` are stored and read back when 32 < `PARA_AXI_ADDR_W` < 64 |
| Evidence | Code reading of the cited lines; no RTL was changed |
| Classification | Specification ambiguity |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Update document: keep the RTL; TOP section 9 states the as-built behavior (all 32 bits of `sbaddress1` are stored and read back for 32 < `PARA_AXI_ADDR_W` < 64) |
| Conclusion | Implementation-defined behavior allowed by REF-001; the specification now matches the RTL |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-15: "Theo khuyến nghị" for BUG-020, BUG-022, BUG-023 and BUG-024, recorded by the author) |
| Date | 2026-12-15 |
| Resolution | `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` revision 0.2 (front matter `version: "0.2"`), section 9 SBA address row and DEC-034; committed in `4f5a5fe` and merged into `main` (`d642949`), 2026-12-15. Closed 2026-12-15 |
| Status | Closed |


### BUG-025 Authentication model read `o_auth_wr_data` 3 cycles after the strobe

| Field | Value |
|---|---|
| ID | BUG-025 |
| Title | Authentication model read `o_auth_wr_data` 3 cycles after the strobe |
| Level | testbench |
| Found by | Review of the testbench while writing TC17 for BUG-023, before the RTL fix |
| Testcase | TC13, TC17 and every CFG-ALT test that authenticates (`activate()`) |
| Seed | 1 |
| Log | No failing log: found by code reading before the RTL change; the corrected model passes on the old RTL (`TC17_before_fix_alt.log`: "the engine received the authdata word" passes) and on the new RTL |
| Reproduction | Apply the BUG-023 RTL fix with the old model (`tb_rvdbg_top.sv.pre_tc17` in the session scratchpad): the model compares 0 with the key 3 cycles after the strobe, so authentication fails in CFG-ALT |
| Symptom | With the BUG-023 fix the old model would never authenticate, and every CFG-ALT test would fail |
| Expected | TOP 6.2: `o_auth_wr_data` is valid with `o_auth_wr_valid`; an engine must capture the word in the strobe cycle |
| Root-cause analysis | `verification/tb/tb_rvdbg_top.sv:327-341` (before: a `fork` that waited 3 cycles and then read `auth_wr_data`); the model relied on the register holding the key (BUG-023) |
| Evidence | Model rewritten to capture `auth_q` with the strobe (`tb_rvdbg_top.sv:332`); regression 170 of 170 PASS |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Fix testbench (done): capture the word with `auth_wr_valid`, answer 3 cycles later |
| Conclusion | The model depended on undocumented RTL behavior; corrected before the RTL change |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-16, recorded by the author) |
| Date | 2026-12-16 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_top.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `4f5a5fe` and kept up to `7f92630` (`main`); every regression since passes (170 of 170 on 2026-12-15). Closed 2026-12-16 |
| Status | Closed |
### BUG-026 Stale DMI response accepted after a TRST-only reset

| Field | Value |
|---|---|
| ID | BUG-026 |
| Title | Stale DMI response accepted after a TRST-only reset |
| Level | block (u_dtm, u_rst_ctrl, DMI crossings u_dmi_req_cdc / u_dmi_resp_cdc) |
| Found by | Implementation review 2026-12-22 (PB-01, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | TR01 variant A (review test, CFG-BASE), check "first DMI read after a TRST-only reset returns dmcontrol" |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC18_before_fix_BUG026.log` (CHECK-FAIL A at 14707000 ps). Pass after: `verification/sim/bug_evidence/TC18_after_fix_BUG026.log` |
| Reproduction | Build CFG-BASE syn branch with the review testcases; run `sim +TEST=TR01 +SEED=1`. Sequence: activate, write data0 = 0xAAAA5555, read data0 (odd number of DMI accesses), pulse `i_rst_n_tck` for 4 TCK cycles with `i_rst_n_dm` = 1, TAP reset, read dmcontrol |
| Symptom | The first read after the TRST pulse returns 0xAAAA5555 (the previous data0 response) with op 0; the second read returns 0x00000001 |
| Expected | REQ-IF-007 (every response delivered exactly once), REQ-IF-006 (Capture-DR returns the response of the last request), DEC-005 and section 7.2 CDC-001/CDC-002 (after a TRST-only reset a stale response is discarded) |
| Root-cause analysis | `rtl/m_rvdbg_rst_ctrl.sv:42-46` builds one TCK reset from TRST AND the DM reset; `rtl/m_rvdbg_top.sv:403` and `rtl/m_rvdbg_top.sv:423` reset the TCK halves of both DMI crossings and `rtl/m_rvdbg_dtm.sv:298-341` (FSM dmi, sequence bit, dmistat) with it, while the DM halves (`rtl/m_rvdbg_top.sv:409`, `:418`) and the DM sequence bit (`rtl/m_rvdbg_dm_ctrl.sv:358-368`) keep their state. The DTM sequence restarts at 0, the DM sees a spurious word, its response is dropped by the not-ready source, the old response word is re-delivered and its sequence bit matches the next request (`rtl/m_rvdbg_dtm.sv:267`) |
| Evidence | Run IDs: before/TC18_base_syn_s1 FAIL -> after/TC18_base_syn_s1 PASS; neighbours after/TC01_base_syn_s1, after/TC15_base_syn_s1 (random domain resets), after/TC14_base_syn_s1, after/TC18_alt_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | High |
| Proposed action | Fix RTL (user option 1): add a TCK-domain reset that is the DM reset only; TRST resets only the TAP controller, the IR and the scan registers; FSM dmi, sequence bit, dmistat, the request/response registers of the DTM and the TCK halves of both crossings use the new reset |
| Conclusion | The single TCK reset desynchronized the DTM and DM sequence bits on a TRST-only reset. A DMI reset (DM reset only, released in CLK-TCK) now resets the DMI path and the TCK halves of both crossings; TRST* resets only the TAP (user option 1). Spec REQ-RESET-001, RST-DMI row, CDC-001/002, RDC-001, DEC-005, DEC-035, M01, M06 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_rst_ctrl.sv` (new `u_rst_sync_dmi`, `u_dont_touch_rst_mux_dmi`, port `o_rst_n_dmi_sync`), `rtl/m_rvdbg_dtm.sv` (port `i_rst_n_dmi` for `p_ff_fsm_dmi` and `p_ff_dmi_ctrl`), `rtl/m_rvdbg_top.sv` (DMI reset to the TCK halves of both crossings). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-027 Hardened gate output ignores the complement register and the alarm

| Field | Value |
|---|---|
| ID | BUG-027 |
| Title | Hardened gate output ignores the complement register and the alarm |
| Level | block (u_sec, gen_harden) |
| Found by | Implementation review 2026-12-22 (PB-02, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | TR02 (review test, CFG-ALT), checks "o_sec_gate is 0 while the alarm is set" and "no DMI write is served while the gate must be closed" |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC19_before_fix_BUG027.log` (2 CHECK-FAIL at 13759000 ps). Pass after: `verification/sim/bug_evidence/TC19_after_fix_BUG027.log` |
| Reproduction | Build CFG-ALT syn branch; run `sim +TEST=TR02 +SEED=1`. Sequence: activate, set `i_ctrl_debug_en` = 0000 (gate closed), `force dut.u_sec.reg_gate = 1`, write and read data0 through DMI, release |
| Symptom | `o_sec_gate` = 1 for 3505 CLK-DM cycles, all with `o_sec_alarm` = 1; the data0 write is served and read back |
| Expected | REQ-SEC-008 and DEC-022: a non-complementary gate pair sets a sticky alarm that closes the gate until RST-DM; section 18: a single fault closes debug |
| Root-cause analysis | `rtl/m_rvdbg_sec.sv:369` drives `o_sec_gate = reg_gate` only; `reg_gate_n` (`rtl/m_rvdbg_sec.sv:202-207`) and `reg_gate_alarm` (`rtl/m_rvdbg_sec.sv:210-215`) reach only the alarm outputs |
| Evidence | Run IDs: before/TC19_alt_syn_s1 FAIL -> after/TC19_alt_syn_s1 PASS (gate open 0 cycles with the alarm, data0 write not served); neighbour after/TC09_alt_syn_s1 PASS (TEST-036, TEST-037) |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | High |
| Proposed action | Fix RTL: in gen_harden drive `o_sec_gate = reg_gate & ~reg_gate_n & ~reg_gate_alarm`; gen_no_harden unchanged |
| Conclusion | The gate output ignored `reg_gate_n` and the alarm. With `PARA_GATE_HARDEN` = 1 `o_sec_gate` is now `reg_gate` AND NOT `reg_gate_n` AND NOT alarm. Spec REQ-SEC-008, keep list, DEC-035, M05 (MWF-05-02 redrawn) |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_sec.sv` (`o_sec_gate` assigned in `gen_harden` and `gen_no_harden`). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-028 Hardened gate opens for one cycle on a closed-to-closed enable change

| Field | Value |
|---|---|
| ID | BUG-028 |
| Title | Hardened gate opens for one cycle on a closed-to-closed enable change |
| Level | block (u_sec, enable synchronizers and gate comparators) |
| Found by | Implementation review 2026-12-22 (PB-03, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | TR02B (review test, CFG-ALT metastability branch, window 100 %), check "the gate never opens while 1010 is never applied" |
| Seed | 1 (the path is not random) ; TR02B also seeds 2 and 3 |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC20_before_fix_BUG028_s1.log`, `_s2.log`, `_s3.log` (49, 44, 45 openings). Pass after: `verification/sim/bug_evidence/TC20_after_fix_BUG028_s1.log`, `_s2.log`, `_s3.log` (0 openings) |
| Reproduction | Build CFG-ALT meta branch; run `sim +TEST=TR02B +SEED=<1..3> +AFIFO_MSYNC_EN=1 +AFIFO_MSYNC_SEED=<s> +AFIFO_MSYNC_WIN_PCT=100`. 800 transitions of `i_ctrl_debug_en` between 0000 and 1111 at random phase |
| Symptom | The synchronized enable equals 1010 in 49, 44 and 45 cycles (seeds 1-3); the gate opens each time; no alarm |
| Expected | REQ-SEC-007: every value other than 1010, including transient values, acts as 0; section 7.2 CDC-003 |
| Root-cause analysis | `rtl/m_rvdbg_sec.sv:226-236` synchronizes each enable bit separately, so one cycle can show any old/new mix; `rtl/m_rvdbg_sec.sv:146` decodes that mix and both comparators (`:157`, `:190-192`) see the same value, so the pair stays complementary |
| Evidence | Run IDs: before/TC20_alt_meta_s1 FAIL -> after/TC20_alt_meta_s1 PASS; before/TC20_alt_meta_s2 FAIL -> after/TC20_alt_meta_s2 PASS; before/TC20_alt_meta_s3 FAIL -> after/TC20_alt_meta_s3 PASS; the synchronized enable still shows 1010 in 49/44/45 cycles, none opens the gate; neighbour after/TC09_alt_meta_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | High |
| Proposed action | Fix RTL (user option 1): in gen_harden open only when the synchronized code is 1010 in two consecutive CLK-DM cycles (one 4-bit delayed copy, compared in both comparators); +1 cycle opening latency in PARA_GATE_HARDEN = 1 only |
| Conclusion | A one-cycle mix of old and new enable bits decoded as 1010 opened the gate. With `PARA_GATE_HARDEN` = 1 both comparators now need 1010 in two consecutive cycles (`reg_debug_en_d`), +1 cycle opening latency (user option 1). Spec REQ-SEC-007, keep list, DEC-035, M05 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_sec.sv` (`reg_debug_en_d`, `w_en_open` per generate branch). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-029 Hart reset of the command hart in state GO runs the stale command

| Field | Value |
|---|---|
| ID | BUG-029 |
| Title | Hart reset of the command hart in state GO runs the stale command |
| Level | block (u_dm_ctrl, FSM cmd) |
| Found by | Implementation review 2026-12-22 (PB-04, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | TR03 (review test, CFG-BASE), checks "the command ends with cmderr 3 after the hart reset" and "the stale command did not run on the reset hart" |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC21_before_fix_BUG029.log` (2 CHECK-FAIL). Pass after: `verification/sim/bug_evidence/TC21_after_fix_BUG029.log` |
| Reproduction | Build CFG-BASE syn branch; run `sim +TEST=TR03 +SEED=1`. Sequence: setresethaltreq, halt hart 1, hold its fetch, write data0 = 0x0BADC0DE and an Access Register write of a0 (FSM in GO), hartreset 1 then 0, release |
| Symptom | After the reset the hart halts, reads the stale GO flag and runs the command: a0 = 0x0BADC0DE, cmderr 0, busy 0 |
| Expected | ERR-019 and TOP 5.4 invariant 3: a command whose hart enters reset ends with cmderr 3; the BUG-021 rationale: no flag survives a hart reset |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:918-919` qualifies the reset abort with state EXEC only; the GO flag (`rtl/m_rvdbg_dm_ctrl.sv:1040-1052`) is cleared only by GOING, leaving GO or an abort |
| Evidence | Run IDs: before/TC21_base_syn_s1 FAIL -> after/TC21_base_syn_s1 PASS (cmderr 3, a0 not written); neighbours after/TC10_base_syn_s1, after/TC16_base_syn_s1, after/TC08_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Medium |
| Proposed action | Fix RTL: qualify `w_cmd_inrst` with busy (GO or EXEC) instead of EXEC; the abort then ends the command with cmderr 3 and clears the GO flag |
| Conclusion | The hart-reset abort was qualified with state EXEC only. It is now qualified with busy (GO or EXEC), so the command ends with cmderr 3 and the GO flag is cleared. Spec ERR-019, FSM cmd table, DEC-035, M02 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (`w_cmd_inrst`). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-030 abstractcs write while busy does not set cmderr 1

| Field | Value |
|---|---|
| ID | BUG-030 |
| Title | abstractcs write while busy does not set cmderr 1 |
| Level | block (u_dm_ctrl, cmderr) |
| Found by | Implementation review 2026-12-22 (PB-05, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | TR04 part 1 (review test, CFG-BASE), check "an abstractcs write while busy sets cmderr 1" |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC22_before_fix_BUG030.log` (CHECK-FAIL). Pass after: `verification/sim/bug_evidence/TC22_after_fix_BUG030.log` |
| Reproduction | Build CFG-BASE syn branch; run `sim +TEST=TR04 +SEED=1`. Sequence: halt hart 1, hold its fetch, issue a command (busy), write abstractcs = 0, release, wait for the end |
| Symptom | cmderr = 0 after completion |
| Expected | REF-001 section 3.14.6: writing abstractcs while a command executes sets cmderr 1 if it is 0 (the TOP REQ-FUNC-016 and ERR-003 omit abstractcs) |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:776-777` (`w_busy_err`) lists data, progbuf, command and abstractauto accesses only; the W1C row of `rtl/m_rvdbg_dm_ctrl.sv:962-969` applies while busy |
| Evidence | Run IDs: before/TC22_base_syn_s1 FAIL -> after/TC22_base_syn_s1 PASS (cmderr 1); neighbours after/TC05_base_syn_s1, after/TC08_base_syn_s1, after/TC04_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Medium |
| Proposed action | Fix RTL: add the abstractcs write to `w_busy_err` and block its write-1-to-clear while busy; add abstractcs to REQ-FUNC-016 and ERR-003 |
| Conclusion | `w_busy_err` omitted the abstractcs write. It is added; the write-1-to-clear while busy is kept (designer choice 2026-12-23: blocking it added 4 CLK-DM logic levels and is not required by REF-001). Spec REQ-FUNC-016, ERR-003, DEC-035, M02 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (`w_busy_err`). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-031 dmcontrol write with dmactive = 0 pulses ndmreset / hartreset and sets resethaltreq

| Field | Value |
|---|---|
| ID | BUG-031 |
| Title | dmcontrol write with dmactive = 0 pulses ndmreset / hartreset and sets resethaltreq |
| Level | block (u_dm_ctrl, dmcontrol) |
| Found by | Implementation review 2026-12-22 (PB-06, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | TR04 part 2 (review test, CFG-BASE), checks "a dmactive = 0 write does not pulse ndmreset", "... a hart reset request", "... does not set resethaltreq" |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC23_before_fix_BUG031.log` (3 CHECK-FAIL). Pass after: `verification/sim/bug_evidence/TC23_after_fix_BUG031.log` |
| Reproduction | Same run as BUG-030. Sequence: from dmactive = 1 write dmcontrol = 0x0000_0002; activate; write {dmactive 0, hartreset 1}; activate; write {dmactive 0, setresethaltreq 1} |
| Symptom | `o_ctrl_ndmreset` and `o_ctrl_hart_rst_req` each high for 1 CLK-DM cycle; `reg_resethaltreq[1]` = 1 |
| Expected | REF-001 section 3.14.2: writing dmactive = 0 returns the DM to reset state; dmactive is the only bit that can take a non-reset value in that write |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:378` evaluates `w_dmctl_wr` with the current dmactive, so the fields of a deactivating write are loaded at `:429-430`, `:493-494` and `:528-529` and cleared by `w_soft` only one edge later (resethaltreq is kept by RST-SOFT-DM) |
| Evidence | Run IDs: before/TC23_base_syn_s1 FAIL -> after/TC23_base_syn_s1 PASS (ndmreset 0 cycles, hart reset request 0 cycles, resethaltreq 0); neighbours after/TC10_base_syn_s1, after/TC17_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Medium |
| Proposed action | Fix RTL: qualify `w_dmctl_wr` with the written dmactive bit (`w_req_wdata[0]`); state in section 7.3 that the other fields of a dmactive = 0 write are ignored |
| Conclusion | The fields of a deactivating dmcontrol write were loaded before RST-SOFT-DM. They are now qualified with the written dmactive bit (`w_dmctl_act`, `w_dmctl_act_nb`); hartsel, hasel and hawindow unchanged. Spec RST-SOFT-DM row, DEC-035, M02 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (ndmreset, hartreset, haltreq, resumereq, ackhavereset, set/clrresethaltreq). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-032 Halted and unavailable hart reported halted in dmstatus and haltsum0

| Field | Value |
|---|---|
| ID | BUG-032 |
| Title | Halted and unavailable hart reported halted in dmstatus and haltsum0 |
| Level | block (u_dm_ctrl, summaries) |
| Found by | Implementation review 2026-12-22 (PB-07, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | TC24 (CFG-BASE), checks "an unavailable hart is not reported halted in dmstatus" and "... in haltsum0" |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC24_before_fix_BUG032.log` (2 CHECK-FAIL). Pass after: `verification/sim/bug_evidence/TC24_after_fix_BUG032.log` |
| Reproduction | `sim +TEST=TC24 +SEED=1` (CFG-BASE syn branch). Sequence: activate, halt hart 1, set `i_sts_hart_unavailable[1]` = 1, read dmstatus and haltsum0, clear it, read again |
| Symptom | dmstatus anyhalted = allhalted = 1 together with anyunavail = allunavail = 1; haltsum0 = 0x00000002 |
| Expected | REF-001 haltsum0: unavailable harts are not considered halted; the command check `rtl/m_rvdbg_dm_ctrl.sv:816` already treats them as not halted |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv:556-557` and `rtl/m_rvdbg_dm_ctrl.sv:561` use `reg_halted` without the `~w_unavail` mask that the running summaries use (`:554-555`) |
| Evidence | Run IDs: before/TC24_base_syn_s1 FAIL -> after/TC24_base_syn_s1 PASS (anyhalted 0, allhalted 0, haltsum0 0, positive control halted again once available); neighbours after/TC02_base_syn_s1, after/TC10_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Medium |
| Proposed action | Fix RTL: mask the halted summaries and haltsum0 with `~w_unavail`; state the exclusivity in section 10.2 |
| Conclusion | The halted summaries and haltsum0 did not mask unavailable harts. They now use `reg_halted & ~w_unavail`. Spec REQ-FUNC-004, REQ-FUNC-011, DEC-035, M02 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_dm_ctrl.sv` (`w_sum[1:0]`, `w_halted_pad`). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-033 Elaboration check misses the PARA_HARTID_BASE range and overflows

| Field | Value |
|---|---|
| ID | BUG-033 |
| Title | Elaboration check misses the PARA_HARTID_BASE range and overflows |
| Level | top (parameter check) |
| Found by | Implementation review 2026-12-22 (PB-08, `review/vlsit_impl_2026-12-22.md`), confirmed by the approved review tests (`review/tests/`) |
| Testcase | T5 elaboration (review test): Verilator lint-only of `m_rvdbg_top` with `-GPARA_HARTID_BASE=32'h000FFFFF -GPARA_HART_NUM=1` and `-GPARA_HARTID_BASE=32'hFFFFFFF0 -GPARA_HART_NUM=32` |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/T5_before_fix_BUG033_illegal_FFFFFFF0_n32.log`, `verification/sim/bug_evidence/T5_before_fix_BUG033_illegal_FFFFF_n1.log` (no message). Pass after: `verification/sim/bug_evidence/T5_after_fix_BUG033_illegal_FFFFFFF0_n32.log`, `verification/sim/bug_evidence/T5_after_fix_BUG033_illegal_FFFFF_n1.log` (REQ-PARAM-001 message), `verification/sim/bug_evidence/T5_after_fix_BUG033_legal_FFFE0_n32.log` (legal, no message) |
| Reproduction | `verilator --lint-only -Wno-fatal --top-module m_rvdbg_top <filelist> -G...`; the positive control `-GPARA_HARTID_BASE=32'h00100000 -GPARA_HART_NUM=1` reports the $fatal message |
| Symptom | Both illegal sets elaborate without the REQ-PARAM-001 message |
| Expected | Section 8: PARA_HARTID_BASE range 0 to 2^20 - 32 and PARA_HARTID_BASE + PARA_HART_NUM <= 2^20; REQ-PARAM-001: an illegal value stops elaboration |
| Root-cause analysis | `rtl/m_rvdbg_top.sv:349` checks only the 32-bit sum, which wraps for large bases; the range of PARA_HARTID_BASE is not checked |
| Evidence | Run IDs: T5_base_fffffff0_32 FAIL -> T5after_illegal_FFFFFFF0_n32 PASS; T5_illegal_FFFFF_n1 FAIL -> T5after_illegal_FFFFF_n1 PASS; T5after_legal_FFFE0_n32 PASS; T5after_posctl_100000_n1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Medium |
| Proposed action | Fix RTL: add `(PARA_HARTID_BASE > 32'h000F_FFE0)` and compute the sum in 33 bits |
| Conclusion | The check had no range test of PARA_HARTID_BASE and a 32-bit sum that wrapped. It now checks PARA_HARTID_BASE <= 2^20 - 32 and the sum in 33 bits. Spec section 8 check list, DEC-035 |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: "Fix PB-01 to PB-08 in the RTL", with option choices for PB-01 and PB-03, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Fixed in `rtl/m_rvdbg_top.sv` (`gen_cfg_err` condition). Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang, CFG-BASE): 21 before, 20 after. Branch `fix/bug-026-033`, commit 340fb22 |
| Status | Closed |

### BUG-034 Data-word latency of the split write port is not documented

| Field | Value |
|---|---|
| ID | BUG-034 |
| Title | Data-word latency of the split write port is not documented |
| Level | block (u_dm_mem write decode) |
| Found by | Implementation review 2026-12-22 (PB-11, `review/vlsit_impl_2026-12-22.md`), confirmed by a directed test |
| Testcase | TC25 (CFG-ALT) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC25_before_fix_BUG034.log`. Pass after: `verification/sim/bug_evidence/TC25_after_fix_BUG034.log` |
| Reproduction | `sim +TEST=TC25 +SEED=1` (CFG-ALT syn branch). Sequence: one 64-bit W beat to data0 and data1 with strobes in both lanes; the cycles of the W handshake and of both updates are recorded |
| Symptom | With `PARA_DMEM_WR_SPLIT` = 1 data0 changes 1 cycle after the W handshake and data1 2 cycles after it |
| Expected | DEC-027 stated 2 cycles for every data word, without an exception for the split port |
| Root-cause analysis | `rtl/m_rvdbg_dm_mem.sv` `gen_split`: the write port carries one 32-bit lane per cycle, so lane 0 is decoded in the stall cycle and lane 1 at the handshake |
| Evidence | b2before/TC25_alt_syn_s1 FAIL (the former expectation (2 cycles for both lanes) fails: hs = 3, data0 = 4, data1 = 5) -> reg11/TC25_alt_syn_s1 PASS (data0 1 cycle and data1 2 cycles after the handshake, as documented); neighbours reg11/TC25_base_syn_s1, reg11/TC11_alt_syn_s1 PASS |
| Classification | Specification defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Medium |
| Proposed action | Update document: State the two latencies in REQ-FUNC-002, DEC-025, DEC-027 and M03; TC25 expects them |
| Conclusion | The order of the two words is harmless and the behaviour stays. A beat with strobes in one lane keeps 2 cycles |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: approval of the fix plan of batch 2, PB-09 to PB-16, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Changed: HDS REQ-FUNC-002, DEC-025, DEC-027 and M03 (MFN-03, MFN-04); no RTL change. No RTL change. Branch `fix/bug-034-039`, commit 497b8f0 |
| Status | Closed |

### BUG-035 dtmhardreset keeps the last DMI address and data

| Field | Value |
|---|---|
| ID | BUG-035 |
| Title | dtmhardreset keeps the last DMI address and data |
| Level | block (u_dtm) |
| Found by | Implementation review 2026-12-22 (PB-12, `review/vlsit_impl_2026-12-22.md`), confirmed by a directed test |
| Testcase | TC26 (CFG-BASE) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC26_before_fix_BUG035.log`. Pass after: `verification/sim/bug_evidence/TC26_after_fix_BUG035.log` |
| Reproduction | `sim +TEST=TC26 +SEED=1` (CFG-BASE syn branch). Sequence: read dmstatus, write `dtmcs.dtmhardreset` = 1, scan a nop and look at the captured word |
| Symptom | The nop scan still returns the address and data of the access before the hard reset |
| Expected | REF-001 6.1.4: dtmhardreset resets the DTM; REQ-IF-005 |
| Root-cause analysis | `rtl/m_rvdbg_dtm.sv` process `p_ff_dmi_ctrl` had no `dtmhardreset` branch for the request and response copies |
| Evidence | b2before/TC26_base_syn_s1 FAIL (2 checks fail) -> reg11/TC26_base_syn_s1 PASS (5 checks pass); neighbours reg11/TC01_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Low |
| Proposed action | Fix RTL: Clear address, write data, op and response data on `dtmhardreset`; keep the sequence bit, which DROP compares |
| Conclusion | The launched payload is held in `u_dmi_req_cdc`, so a request in flight is not changed |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: approval of the fix plan of batch 2, PB-09 to PB-16, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Changed: `rtl/m_rvdbg_dtm.sv`; HDS REQ-IF-005, RST-SOFT-DTM, DEC-037, M01. Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang): CFG-BASE 20 before and after, CFG-ALT 70 before and after. Branch `fix/bug-034-039`, commit 497b8f0 |
| Status | Closed |

### BUG-036 hgwrite is lost when hgselect = 1 is written without external triggers

| Field | Value |
|---|---|
| ID | BUG-036 |
| Title | hgwrite is lost when hgselect = 1 is written without external triggers |
| Level | block (u_dm_ctrl, halt groups) |
| Found by | Implementation review 2026-12-22 (PB-13, `review/vlsit_impl_2026-12-22.md`), confirmed by a directed test |
| Testcase | TC27 (CFG-RV32) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC27_before_fix_BUG036.log`. Pass after: `verification/sim/bug_evidence/TC27_after_fix_BUG036.log` |
| Reproduction | `sim +TEST=TC27 +SEED=1` (CFG-RV32 syn branch). Sequence: write dmcs2 with group 1, hgwrite 1 and hgselect 1 in a configuration without triggers, read dmcs2 |
| Symptom | hgselect reads 0, but the selected hart stays in group 0 |
| Expected | REF-001 3.14.17: hgselect is 0 when there are no external triggers, so the write addresses the harts |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv`: the stored bit was masked (BUG-022), the target of `hgwrite` used the raw write data |
| Evidence | b2before/TC27_rv32_syn_s1 FAIL (1 check fails) -> reg11/TC27_rv32_syn_s1 PASS (4 checks pass); neighbours reg11/TC17_rv32_syn_s1, reg11/TC04_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Low |
| Proposed action | Fix RTL: One effective value `w_hgsel_eff` for the stored bit and the three targets |
| Conclusion | Incomplete correction of BUG-022, now consistent |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: approval of the fix plan of batch 2, PB-09 to PB-16, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Changed: `rtl/m_rvdbg_dm_ctrl.sv`; HDS 10.2 `dmcs2`, DEC-037, M02. Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang): CFG-BASE 20 before and after, CFG-ALT 70 before and after. Branch `fix/bug-034-039`, commit 497b8f0 |
| Status | Closed |

### BUG-037 Hart event raised by a write that does not strobe the hart index

| Field | Value |
|---|---|
| ID | BUG-037 |
| Title | Hart event raised by a write that does not strobe the hart index |
| Level | block (u_dm_mem) |
| Found by | Implementation review 2026-12-22 (PB-14, `review/vlsit_impl_2026-12-22.md`), confirmed by a directed test |
| Testcase | TC28 (CFG-BASE) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC28_before_fix_BUG037.log`. Pass after: `verification/sim/bug_evidence/TC28_after_fix_BUG037.log` |
| Reproduction | `sim +TEST=TC28 +SEED=1` (CFG-BASE syn branch). Sequence: with the harts running, write byte 0x101 only (HALTED word, byte 1) |
| Symptom | Hart 0 is reported halted |
| Expected | The index is in byte 0; without it there is no valid event (HDS section 9) |
| Root-cause analysis | `rtl/m_rvdbg_dm_mem.sv` `w_lane_ev` accepted any strobe of the lane; the masked index then reads 0 |
| Evidence | b2before/TC28_base_syn_s1 FAIL (2 checks fail) -> reg11/TC28_base_syn_s1 PASS (4 checks pass); neighbours reg11/TC11_base_syn_s1, reg11/TC05_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Low |
| Proposed action | Fix RTL: Require the strobe of byte 0 |
| Conclusion | Also removes the limitation of HDS 6.6 for padded write bursts of the asynchronous wrapper |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: approval of the fix plan of batch 2, PB-09 to PB-16, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Changed: `rtl/m_rvdbg_dm_mem.sv`; HDS 6.6, section 9, DEC-037, M03. Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang): CFG-BASE 20 before and after, CFG-ALT 70 before and after. Branch `fix/bug-034-039`, commit 497b8f0 |
| Status | Closed |

### BUG-038 Outputs of the unused FSM codes do not behave as IDLE

| Field | Value |
|---|---|
| ID | BUG-038 |
| Title | Outputs of the unused FSM codes do not behave as IDLE |
| Level | block (u_sba, u_dm_ctrl, u_dtm) |
| Found by | Implementation review 2026-12-22 (PB-15, `review/vlsit_impl_2026-12-22.md`), confirmed by a directed test |
| Testcase | TC29 (CFG-BASE) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC29_before_fix_BUG038.log`. Pass after: `verification/sim/bug_evidence/TC29_after_fix_BUG038.log` |
| Reproduction | `sim +TEST=TC29 +SEED=1` (CFG-BASE syn branch). Sequence: force the unused code of FSM sba for one cycle during a drain with the timeout counter at 0, then the unused codes of FSM cmd and FSM dmi |
| Symptom | The unused sba code raises a second timeout and sberror; the unused cmd and dmi codes report busy |
| Expected | HDS 10.1: the unused codes decode to IDLE |
| Root-cause analysis | `w_in_txn`, `o_sba_busy` (`rtl/m_rvdbg_sba.sv`), `w_busy` (`rtl/m_rvdbg_dm_ctrl.sv`) and `w_dmi_outstanding` (`rtl/m_rvdbg_dtm.sv`) were written as "not IDLE" |
| Evidence | b2before/TC29_base_syn_s1 FAIL (3 checks fail) -> reg11/TC29_base_syn_s1 PASS (9 checks pass); neighbours reg11/TC06_base_syn_s1, reg11/TC03_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Low |
| Proposed action | Fix RTL: Decode the used states; the unused codes also accept a new access, so that one starting in that cycle is not lost |
| Conclusion | The codes are reachable only by an upset; the used states are unchanged |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: approval of the fix plan of batch 2, PB-09 to PB-16, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Changed: `rtl/m_rvdbg_sba.sv`, `rtl/m_rvdbg_dm_ctrl.sv`, `rtl/m_rvdbg_dtm.sv`; HDS 10.1, DEC-037, M01, M04. Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang): CFG-BASE 20 before and after, CFG-ALT 70 before and after. The first version of the batch measured 22 levels in CFG-BASE; the resume request now uses the written selection directly (`w_sel_wr`, logically equal because it is gated by the accepted `dmcontrol` write), which restores 20. Branch `fix/bug-034-039`, commit 497b8f0 |
| Status | Closed |

### BUG-039 sbcs write during an SBA access changes the completion of that access

| Field | Value |
|---|---|
| ID | BUG-039 |
| Title | sbcs write during an SBA access changes the completion of that access |
| Level | block (u_dm_ctrl, SBA front end) |
| Found by | Implementation review 2026-12-22 (PB-16, `review/vlsit_impl_2026-12-22.md`), confirmed by a directed test |
| Testcase | TC30 (CFG-BASE) |
| Seed | 1 (the path is not random) |
| Log | Fail before the fix: `verification/sim/bug_evidence/TC30_before_fix_BUG039.log`. Pass after: `verification/sim/bug_evidence/TC30_after_fix_BUG039.log` |
| Reproduction | `sim +TEST=TC30 +SEED=1` (CFG-BASE syn branch). Sequence: hold a 32-bit auto-increment read in the address phase, write `sbaccess` = 3, release the read |
| Symptom | sbaddress advances by 8 instead of 4 and sbdata1 is overwritten |
| Expected | The access completes with the size it was started with |
| Root-cause analysis | `rtl/m_rvdbg_dm_ctrl.sv` used the live `reg_sbaccess` and `reg_sbautoinc` at completion |
| Evidence | b2before/TC30_base_syn_s1 FAIL (2 checks fail) -> reg11/TC30_base_syn_s1 PASS (6 checks pass); neighbours reg11/TC06_base_syn_s1 PASS |
| Classification | RTL defect |
| Confidence | FACT (shown by a failing run on the unmodified RTL) |
| Severity | Low |
| Proposed action | Fix RTL: Capture both when the access starts (4 flops) and use the captured values at completion |
| Conclusion | A write of sbcs during an access applies to the next access |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-23: approval of the fix plan of batch 2, PB-09 to PB-16, recorded by the author) |
| Date | 2026-12-23 |
| Resolution | Changed: `rtl/m_rvdbg_dm_ctrl.sv`; HDS 10.2 `sbcs`, DEC-037, M02. Lint (Verilator 5.055 -Wall, CFG-BASE/ALT/RV32/MIN): 42/39/50/65 warnings before and after, no new warning. CLK-DM logic depth (Yosys 0.72 + slang): CFG-BASE 20 before and after, CFG-ALT 70 before and after. Branch `fix/bug-034-039`, commit 497b8f0 |
| Status | Closed |

### BUG-040 TC32 fault on reg_gate uses a force that depends on the forced register

| Field | Value |
|---|---|
| ID | BUG-040 |
| Title | TC32 fault on reg_gate uses a force that depends on the forced register |
| Level | testbench (`tb_rvdbg_top.sv`, block g_gate_inj) |
| Found by | ALL run on the CFG-ALT metastability build, a combination that was not in the regression before |
| Testcase | TC32 in the ALL run |
| Seed | 1 (seeds 2 to 4 pass) |
| Log | Fail before the fix: `verification/sim/bug_evidence/ALL_before_fix_BUG040.log`. Pass after: `verification/sim/bug_evidence/ALL_after_fix_BUG040.log` |
| Reproduction | `sim +TEST=ALL +SEED=1 +AFIFO_MSYNC_EN=1 +AFIFO_MSYNC_SEED=1 +AFIFO_MSYNC_WIN_PCT=50` (CFG-ALT metastability build) |
| Symptom | Fault 2 of TC32 (reg_gate inverted while the gate is open): no alarm and the gate stays open |
| Expected | The non-complementary pair sets the alarm one cycle later |
| Root-cause analysis | The injection was written as `if (reg_gate) force reg_gate = 0; else force reg_gate = 1;`. Verilator 5.054 merges both branches into `force reg_gate = ~reg_gate` and evaluates it again while the force is active, so the forced value toggles and different readers see different values. The trace shows reg_gate = reg_gate_n = 0 for two clock edges without an alarm, which the RTL cannot do; the generated C++ holds the expression `~VforceVec.read(reg_gate)` |
| Evidence | aam3/alt_meta_ALL_s1 FAIL (2 checks fail) -> reg14/alt_meta_ALL_s1 PASS |
| Classification | Testbench defect |
| Confidence | FACT (trace and generated code) |
| Severity | Low |
| Proposed action | Fix testbench (done): capture the value in `inj_val` once before the force |
| Conclusion | No RTL defect. The earlier passes of TC32 faults 2 and 3 were not reliable; TC32 and its changed RTL copies were run again after the fix |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-25, recorded by the author) |
| Date | 2026-12-25 |
| Resolution | Testbench correction confirmed by the designer. The allowed decision values have no testbench entry, so the decision is recorded as `Update document`: the changed document is the testbench (`verification/tb/tb_rvdbg_top.sv`), not the RTL; the RTL was not changed for this bug. Correction committed in `59f83b9` (`main`); run reg14/alt_meta_ALL_s1 passes after the fix and the regression of 2026-12-25 passes (609 of 609). Closed 2026-12-25 |
| Status | Closed |

### BUG-041 CVA6 store buffer assertions fire on a single step over a store

| Field | Value |
|---|---|
| ID | BUG-041 |
| Title | CVA6 store buffer assertions fire when the debugger steps over a store (CPU repository, not this IP) |
| Level | CPU repository, `store_buffer.sv` lines 364 to 372 (c86ee47) |
| Found by | OpenOCD test OCD04 (`dv_spec.md` Appendix G) |
| Testcase | OCD04, single step over stores on both harts |
| Seed | not applicable |
| Log | `verification/system/runs/OCD04_before_fix/sim.log:15` |
| Reproduction | `python system/scripts/ocd_run.py run OCD04` |
| Symptom | `commit_and_flush` fires 8 times and `uc_store_not_flushed` 4 times. Without an error limit the first message stops the simulation |
| Expected | No assertion message during a legal single step |
| Root-cause analysis | With `dcsr.step` = 1 the CSR file enters Debug Mode in the cycle in which the instruction commits (`csr_regfile.sv:2331`), and the controller flushes the pipeline in that cycle (`controller.sv:240`). For a store, `commit_i` and `flush_i` of the store buffer are then 1 together. The store buffer handles this: a cached store is copied to the commit queue in the same cycle, and an uncached store has already been answered (state UC_OK). The assertions forbid the overlap without an exception for the single step |
| Evidence | Each hart steps over 4 stores, 2 to memory and 2 to the signature device: 8 stores give 8 `commit_and_flush`, and the 4 device stores give 4 `uc_store_not_flushed`. OCD04 reads the memory after each stepped memory store and finds the correct value; the signature device receives each value exactly once |
| Classification | Not a defect |
| Confidence | FACT for the overlap and the correct data of these 8 stores; OCD09 steps `amoadd.w`, `lr.w`, `sc.w` and the three cache-block instructions on both harts with correct data |
| Severity | Low |
| Proposed action | Allow the overlap of commit and flush in the two assertions when single step is active, in VLSIT_RISCV_CPU |
| Conclusion | No defect of the debug module and no wrong data seen; the assertions stop simulations that single-step a store |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-27, recorded by the author) |
| Date | 2026-12-27 |
| Resolution | The CPU repository records the same defect as its BUG-028. Its correction of the two assertions in `store_buffer.sv` (plan approved 2026-12-25) is in commit `009dae1` of VLSIT_RISCV_CPU. This correction, together with a new assertion in `cva6.sv` (not committed in VLSIT_RISCV_CPU), was tested here in a private copy of CPU c86ee47: OCD04 fires 12 assertion messages before and none after (86 checks PASS), OCD01 to OCD09 pass, and four inserted defects are each detected by an assertion (`dv_spec.md` G.10). CPU regression with both changes, 2026-12-27 to 2026-12-28: 158 of 158 runs pass with no assertion message (rv32_dual 88 on three profiles; rv32_profile 36 on 32 and 64 bits with 2 and 4 harts; atomic, CMO, FENCE.I and directory-holder suites 34 with 2 and 4 harts). Repeated on the committed CPU main `6f0ebc0`, which contains `009dae1`, with the new assertion added, 2026-12-28: OCD01 to OCD09 pass without an assertion message (`dv_spec.md` G.10). Failing before: `system/runs/OCD04_before_fix/`; passing after: `system/runs/OCD04/` |
| Status | Closed |

### BUG-042 System testbench needs a CPU with triggers

| Field | Value |
|---|---|
| ID | BUG-042 |
| Title | System testbench does not compile with a CPU that has no triggers |
| Level | testbench (`system/tb/tb_rvdbg_sys.sv`) |
| Found by | Build for the OpenOCD tests with VLSIT_RISCV_CPU c86ee47 |
| Testcase | `sys_run.py build` |
| Seed | not applicable |
| Log | `dv_spec.md` G.10, deviation 2 |
| Reproduction | `python system/scripts/sys_run.py build` at 030 cae72d8 with VLSIT_RISCV_CPU c86ee47 |
| Symptom | Verilator stops with 12 errors: Can't find definition of 'tm_gen' |
| Expected | The testbench compiles with the committed CPU |
| Root-cause analysis | `system/tb/tb_rvdbg_sys_probe.svh:5`, a debug aid for BUG-014, names signals inside the trigger module. That module exists only when `Sdtrig` = 1, which was true only in private CPU copies |
| Evidence | Same sources with the include made optional: the build passes, SYS01 and SYS02 PASS with the cycle counts of 2026-12-15 |
| Classification | Testbench defect |
| Confidence | FACT |
| Severity | Low |
| Proposed action | Fix testbench (done): the probe is compiled only when `SYS_PROBE` is set |
| Conclusion | No RTL defect |
| Engineer Confirmation | Update document |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-27, recorded by the author) |
| Date | 2026-12-27 |
| Resolution | The optional include is in commit `8ccc6fe`. Addition: `sys_run.py` reports the trigger tests as SKIP when the CPU is built with `Sdtrig` = 0 (`dv_spec.md` G.10). Checked with `Sdtrig` = 0 (SYS03 SKIP, SYS01 and SYS02 PASS) and `Sdtrig` = 1 (SYS03 runs and reports FAIL, a known limit of the committed trigger module). The addition is in commit `eb52749`; repeated with VLSIT_RISCV_CPU `6f0ebc0` on 2026-12-28: SYS01 and SYS02 PASS, SYS03 SKIP |
| Status | Closed |

---

### BUG-043 CVA6 store-address trigger loses the store before it

| Field | Value |
|---|---|
| ID | BUG-043 |
| Title | CVA6 store-address trigger loses the store before it, the hart hangs (CPU repository, not this IP) |
| Level | system |
| Found by | GDB04 (watchpoint on the loop counter), 2026-12-30: hart 0 retires nothing after cycle 283195 while the simulation runs on past cycle 4000000 |
| Testcase | SYS05 (new: store trigger with action 0, 38 traps on hart 1 and 9 on hart 0), GDB04 |
| Seed | not applicable (no random stimulus) |
| Log | `dv_spec.md` G.12 |
| Reproduction | Build the CPU with `Sdtrig` = 1 and `SdtrigMcontrol6Store` = 1 and the store unit of VLSIT_RISCV_CPU aa958c9, then `python system/scripts/sys_run.py run SYS05`. The committed CPU configuration has `Sdtrig` = 0, so the defect is dormant there |
| Symptom | Both harts of SYS05 stop retiring near cycle 1000, in the first cases with one older store directly before the watched store |
| Expected | The older store completes; the watched store does not write and enters the breakpoint handler or Debug Mode |
| Root-cause analysis | `store_unit.sv`: a store needs two cycles. In the second cycle (`VALID_STORE`) it is written to the store buffer and reports its completion. When the next store matches a trigger in that cycle, the trigger branch replaces the whole state machine: `st_valid` is 0 and the result port carries the matching store. The older store is not written and never completes, so the scoreboard waits for ever. The branch also leaves the matching store in the LSU buffer, from where it runs again before the flush |
| Evidence | Original store unit: SYS05 FAIL, 0 signatures, watchdog at 60001 cycles. Changed store unit, same program: SYS05 PASS, 38 and 9 traps, every older store in memory, watched word and destination of the watched AMO unchanged, no extra write on the device port. GDB04 PASS |
| Classification | Not a defect |
| Confidence | FACT |
| Severity | High for the system: a write watchpoint stops the hart when another store is directly before the watched one. No effect on the 030 RTL |
| Proposed action | Fix RTL in VLSIT_RISCV_CPU, `rtl/common/modified/cva6/core/store_unit.sv`: the report of the trigger waits for one cycle while the older store completes, and the matching store is removed from the LSU buffer when it is reported. With `Sdtrig` = 0 the added registers do not exist |
| Conclusion | Not a defect of `m_rvdbg_top`. The change was tested in a private copy of the CPU repository and is now in that repository |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-30, recorded by the author) |
| Date | 2026-12-30 |
| Resolution | Commit `35622e1` "fix(rtl): keep the previous store when a store-address trigger matches" (VLSIT_RISCV_CPU local `main`, not pushed on 2026-12-30). Failing before: `system/runs/sdtrig/SYS05_before_fix/` and `GDB04_before_fix/`; passing after: `system/runs/sdtrig/SYS05/` and `GDB04/`. CPU regression: `system/runs/sdtrig/cpu_regression.txt`. Closed 2026-12-30 |
| Status | Closed |

---

### BUG-044 CVA6 trigger module cannot be used by an external debugger

| Field | Value |
|---|---|
| ID | BUG-044 |
| Title | CVA6 trigger module cannot be used by an external debugger (CPU repository, not this IP) |
| Level | system |
| Found by | SYS03 and SYS03W (points a to d, listed under BUG-014 on 2026-12-25), OCD08 and OCD10 (points e to g), 2026-12-30 |
| Testcase | SYS03, SYS03W, OCD08, OCD10, GDB03 |
| Seed | not applicable (no random stimulus) |
| Log | `dv_spec.md` G.12 |
| Reproduction | Build the CPU with `Sdtrig` = 1 and the third-party `trigger_module.sv`, then run the testcases above |
| Symptom | (a) an execute trigger with action 1 does not halt the hart; (b) `dcsr.cause` is 3 instead of 2 after a trigger halt; (c) `tinfo` lists trigger types that are not built; (d) a write of type 0 to `tdata1` does not flush the pipeline; (e) an unused trigger reads as a type that OpenOCD 0.12.0 does not use ("Couldn't find an available hardware trigger"); (f) `tdata1` keeps option bits that are not built, also after a write of a type that is not built; (g) a trigger can match in Debug Mode |
| Expected | Sdtrig 1.0: WARL trigger registers, action 1 enters Debug Mode with cause 2, no match in Debug Mode |
| Root-cause analysis | `trigger_module.sv`: without trigger chaining the execute path always selects the breakpoint exception; the halt uses the cause of a debugger request (24), so `csr_regfile.sv` cannot tell them apart; `tinfo` is a constant; the fields of `tdata1` are stored as written |
| Evidence | With the changed files: SYS03 and SYS03W PASS, OCD08 PASS (26 checks: four hardware breakpoints work, the fifth is refused, cause 2), OCD10 PASS (36 checks: legal values, ownership by `dmode`, no match in Debug Mode), GDB03 PASS |
| Classification | Not a defect |
| Confidence | FACT |
| Severity | Medium for the system: no hardware breakpoint or watchpoint with a debugger; software breakpoints work. No effect on the 030 RTL |
| Proposed action | Fix RTL in VLSIT_RISCV_CPU: modified copy of `trigger_module.sv`, `csr_regfile.sv`, and the RV32 configuration with four `mcontrol6` triggers (execute, load and store address, actions 0 and 1). The pipe profile keeps `Sdtrig` = 0 with its own configuration package, because its elaboration check requires it; the 64-bit configuration also stays at 0 |
| Conclusion | Not a defect of `m_rvdbg_top`. The change was tested in a private copy of the CPU repository and is now in that repository (TBD-005 closed) |
| Engineer Confirmation | Fix RTL |
| Engineer | Nguyen Quan (designer; decision given in chat 2026-12-30, recorded by the author) |
| Date | 2026-12-30 |
| Resolution | Commit `301d159` "feat(rtl): hardware triggers for an external debugger in the RV32 profile" and commit `95dd956` (test of the trigger CSRs, CPU specification) (VLSIT_RISCV_CPU local `main`, not pushed on 2026-12-30). Failing before: `system/runs/sdtrig/OCD10_before_fix/`; passing after: `system/runs/sdtrig/OCD10/`, `OCD08/`, `GDB03/`, `SYS03/` and `SYS03W/`. CPU regression: `system/runs/sdtrig/cpu_regression.txt`. Closed 2026-12-30 |
| Status | Closed |

---

## 4. Closing rules

- `Fix RTL`: the bug closes when the Resolution names the commit and the run IDs of the test failing before and passing after the fix (R-311, R-312).
- `Update document`: the bug closes when the Resolution names the document and its new revision.
- `Ignore (waive)`: the bug closes when the Resolution names the waiver ID with its reason, risk and the condition that would reopen it (R-115).
- `Need more info`: the bug stays open; the Resolution states the question and to whom it was asked.
