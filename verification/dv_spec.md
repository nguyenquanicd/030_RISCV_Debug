# VLSIT RISC-V Debug System - Design Verification Specification

| Item | Value |
|---|---|
| Document | `verification/dv_spec.md` |
| IP | VLSIT RISC-V debug system, top module `m_rvdbg_top`, folder `030_RISCV_Debug/` |
| Version | 0.4 |
| Issue | as-built (after the regression of 2026-12-15) |
| Date | 2026-12-15 |
| Status | Draft for engineering review. No part of this document is a sign-off. |
| Author | Claude Opus 5.5 (AI agent, model `claude-opus-5-5`), for Nguyen Quan |
| Companion documents | `verification/bug_report.md` (defects, R-106). Regression, negative runs, coverage and the waveform comparison are Appendices B to E of this document |
| Diagram source | `figures/dv_env.drawio`, `figures/dv_tb_structure.drawio` (with their JSON sources `figures/dv_env.json`, `figures/dv_tb_structure.json`), `figures/dv_ocd_connection.drawio`, `figures/dv_ocd_build.drawio` |

**How to read this document.** Every number was read from a named file on 2026-12-14 or, for the results updated in version 0.3, on 2026-12-15: run logs under `verification/sim/`, the summaries listed above and the source files. File references use `path:line` relative to `030_RISCV_Debug/verification/` unless they start with `rtl/` or `spec/`. Where no file shows a fact, the document says "not measured" or "not implemented". Sections 1 to 8 describe the environment and the method; section 9 gives the inventory; sections 10 and 11 give the results; sections 12 and 13 list the gaps and risks. Two RTL lines were changed while the testbench was brought up (BUG-001 and BUG-002 of `bug_report.md`). On 2026-12-15 the RTL was changed once more to close the CLK-DM logic depth (DEC-031 of the TOP specification: SBA address incrementer, SBA timeout flag, halt-group pipeline register; no port-visible timing change); every result of version 0.4 was measured on that RTL.

Written from the template `vlsit_dv_spec.md.tpl` of the `vlsit-rtl-generator` skill (R-105, R-248). This is the only narrative document of the verification environment (R-297): defects live in `bug_report.md` and are referred to here by their bug IDs. The verification plan of the skill flow (test plan, waveform plan, coverage choice) is folded into this document; there is no separate `verification_plan.md` or `vplan.csv`.

---

## 1. Introduction

### 1.1 Purpose

This document lets a verification engineer who has not seen the code review the testbench of the 030 debug system: what is driven and modelled, how a testcase is written, how the environment makes sure that a passing test means a correct DUT, which tests exist, what they found, and which parts of the specification are not yet verified.

### 1.2 Scope

In scope:

- The RTL of `rtl/filelist.f` (top `m_rvdbg_top`, 9 IP files, the generated CSR block and the library cells it uses), in four parameter configurations (section 4.4).
- The verification assets in `verification/`: testbench `tb/`, scripts `scripts/`, run records `sim/`, waveform evidence `waveforms_sim/`.
- Results of the regression, the negative (fault-injection) runs and the coverage baseline of 2026-12-14.

Out of scope (each with the reason and where the gap is recorded):

- Formal verification: not requested in this step; the `vlsit-formal-verification` skill can take the TOP specification as input - section 12.2, G6.
- Gate-level and netlist simulation: no synthesized netlist exists; only the `VLSIT_SYNTHESIS` branch with library cell models is simulated - section 12.2, G7.
- Interoperability with a real debugger (OpenOCD, TEST-034) and a real CPU (CVA6): not in this environment; covered in part by the system environment of Appendices F and G - section 12.2, G1.
- Low-power and X-propagation simulation: the IP has no power domains; Verilator is two-state - section 12.2, G8.

### 1.3 References

| Key | Document |
|---|---|
| REF-001 | RISC-V External Debug Support, version 0.13.2 / 1.0 (as cited by the HDS) |
| REF-006 | IEEE 1149.1 JTAG (as cited by the HDS) |
| REF-007 | AMBA AXI4 (IHI0022H, as cited by the HDS) |
| HDS | `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` (TOP) and `spec/VLSIT_RISCV_DEBUG_HDS/modules/M01..M06`; verification chapter = TOP section 16 (TEST-001 to TEST-037), waveform plan = TOP section 10.3 |
| RULE | `vlsit-rtl-generator` skill, `rule.md` and `reference/vlsit_testbench_guide.md` |

### 1.4 Abbreviations

| Term | Meaning |
|---|---|
| DUT | Design under test: one instance of `m_rvdbg_top` |
| DM | Debug Module (`u_dm_ctrl`, `u_dm_mem`, `u_sba`, `u_sec`) in the clock domain CLK-DM |
| DTM | Debug Transport Module (`u_dtm`) in the TCK domain |
| DMI | Debug Module Interface (41-bit scan register, request/response crossing) |
| SBA | System Bus Access (AXI4 manager port of the DM) |
| AAM | Abstract command Access Memory (cmdtype 2) |
| ROM | Debug ROM of the DM at 0x800 (DEC-024) |
| BFM | Bus functional model |

### 1.5 DUT boundary (R-298)

| Item | Value | Source |
|---|---|---|
| Top module and parameters | `m_rvdbg_top`; the four configurations of section 4.4 set `PARA_HART_NUM`, `PARA_XLEN`, `PARA_PROGBUF_SIZE`, `PARA_ABS_MEM_EN`, `PARA_SBA_EN`, `PARA_AUTH_EN`, `PARA_GATE_HARDEN`, `PARA_HALT_GROUP_NUM`, `PARA_EXT_TRIGGER_NUM`, `PARA_AXI_ADDR_W`, `PARA_AXI_DATA_W`, `PARA_DMEM_WR_SPLIT`, `PARA_DMEM_EVENT_DUAL`; fixed `PARA_IDCODE` = 0x1234_5A1F, `PARA_DMEM_ID_W` = 4, `PARA_SBA_ID_W` = 1, `PARA_SBA_AXPROT` = 1 | `tb/tb_rvdbg_top.sv:105` (instance) |
| Inside the DUT | `u_rst_ctrl`, `u_dtm`, `u_dmi_req_cdc`, `u_dmi_resp_cdc` (011 two-phase handshake), `u_sec`, `u_dm_ctrl`, `u_dm_mem`, `u_sba`, `u_csr` (generated), library tie and cell instances | `rtl/filelist.f` |
| Modelled by the environment | JTAG debugger, harts (CPU cores), AXI4 manager of the harts' debug memory accesses, system memory and AXI4 SBA subordinate, hart reset controller, authentication engine, APB host | section 5 |
| Clocks and resets at the boundary | `i_clk_dm` 800 MHz (1.25 ns), `i_clk_tck` 49.3 MHz (20.3 ns), asynchronous; `i_rst_n_dm`, `i_rst_n_tck` active low, asserted together for 62 DM cycles and released together; the harts are reset with them and leave reset first (HDS ASM-014); `i_dft_scan_mode` = 0 except in TC09 | `tb/tb_rvdbg_top.sv:64`, task `reset_all` |

### 1.6 Superseded documents (R-297)

| Earlier document | What it held | Replaced by section |
|---|---|---|
| None | - | - |

---

## 2. Verification strategy

### 2.1 Goals

1. Every operation of TOP section 10.2 (OP-001 to OP-020) that a debugger can start over JTAG works end to end with the real debug ROM, judged by checks whose expected values come from the HDS and REF-001, never from the DUT.
2. Every standard interface (JTAG, AXI4 debug memory, AXI4 SBA, APB4) obeys its protocol in every run, judged by at least 20 counted assertions per interface; a run fails if an assertion fails or never fires.
3. The DMI clock-domain crossing works with a randomized synchronizer resolution (metastability model, three seeds) as well as in the synthesis branch.
4. Every testcase detects at least one deliberate RTL fault (negative run per testcase, R-096).
5. Every planned waveform of TOP section 10.3 is reproduced by simulation and compared with the specification figure (R-033).

### 2.2 Levels

| Level | Scope | Location | Simulator or tool | Oracle |
|---|---|---|---|---|
| 0 Models | Behavioral hart, AXI4 manager, system memory, reset and authentication models | `tb/tb_rvdbg_hart.sv`, `tb/tb_rvdbg_dmem_mgr.sv`, `tb/tb_rvdbg_top.sv` | Verilator 5.050 (MSYS2 UCRT64) | Exercised through the system tests; no separate self-test (section 12.2, G4) |
| Qualification | Protocol checkers and testcase checks against deliberate faults | `tb/tb_rvdbg_top.sv` (`TB_FAULT`), `scripts/run_sim.py faults` | Verilator 5.050 (5.054 for the run of 2026-12-24) | 15 negative runs, each must fail |
| 3 System | `m_rvdbg_top` with all models | `tb/` | Verilator 5.050 | Testcase checks, 94 assertions, hart register comparison |
| 4 Integration | `m_rvdbg_top` with the real VLSIT RV32 cluster (2 CVA6 harts) running application code | `system/` (Appendix F) | Verilator 5.053 (OSS CAD Suite, the CPU flow) | Debugger checks over DMI, application signatures, 2 negative runs per test |

Unit and block levels are not used: the module behavior is reached through the top in every case.

### 2.3 Principles

- **Independent oracles.** The checkers of `tb/tb_rvdbg_checkers.sv` are written from REF-006, REF-007, the APB4 rules and TOP sections 6.3, 9 and 10.3; they read DUT ports and two DTM state registers only for the TAP comparison (J01, J20). The hart model is written from the RISC-V ISA and executes the ROM words read from the DUT, so a wrong ROM word shows as wrong hart behavior.
- **The tools judge, not the author.** A run passes only on the conditions of section 8.4, read by `scripts/run_sim.py` from the log.
- **Fail before, pass after.** BUG-001 and BUG-002 failed TC02 and TC12 before the fix; the failing logs were lost in a clean-up (`bug_report.md`), the passing runs are in Appendix B.
- **Evidence is kept.** Each run folder keeps `sim.log`; waveform windows are cut into `waveforms_sim/`; build folders are deleted after the runs (resource rule of the user).
- **Time and resource budget.** One build about 80 s; the full regression in a few minutes; at most 5 parallel jobs (4 used).

### 2.4 Method allocation

| Feature group (specification) | Unit level | Block / system level | Reference model | Monitor or assertion checks | Status of the method |
|---|---|---|---|---|---|
| JTAG TAP and DTM registers (REQ-IF-001..006) | - | TC01 | Reference TAP FSM in `tb_chk_jtag` | J01-J22 | Measured |
| DMI crossing and busy (REQ-IF-005..007, DEC-023) | - | TC01, all | - | M01-M08 | Measured |
| Halt, resume, hart array (REQ-FUNC-001..004, -010) | - | TC02, TC07, TC10 | Hart model | D01-D22 | Measured |
| Abstract commands, progbuf, auto-execute (REQ-FUNC-012..018) | - | TC03, TC04, TC05, TC08 | Hart model | D01-D22 | Measured |
| Access Memory (REQ-FUNC-019) | - | TC12 (CFG-ALT) | Hart model, system memory | D01-D22 | Measured |
| SBA (REQ-FUNC-020..023, REQ-ERR-004) | - | TC06 | System memory | S01-S22 | Measured |
| Groups and triggers (REQ-FUNC-024, -025) | - | TC07 | - | - | Measured |
| Resets (REQ-FUNC-005..009) | - | TC10 | Hart reset model | - | Measured |
| Debug memory port (REQ-IF-008..010) | - | TC11, all | ROM table of HDS section 9 | D01-D22 | Measured |
| Security gate, lock, CSR, interrupts (REQ-SEC-001..003, REQ-REG-*, REQ-DFT-001) | - | TC09 | - | A01-A20 | Measured |
| Authentication (REQ-SEC-004..006) | - | TC13 (CFG-ALT) | Authentication model | - | Measured |
| Clock ratios, random resets (REQ-CLK-*, REQ-RESET-001, REQ-PERF-001) | - | TC14 (ratios 1-16), TC15 (random resets) | `+DMRATIO`, reset injection, busy counter | - | Measured |
| Hardened gate fault behavior (REQ-SEC-007, -008) | - | TC09 in CFG-ALT forces a gate register / the lock code (`inj_gate`, `inj_lock`) | - | - | Alarm path covered; glitch timing not modelled (G3) |

### 2.5 Goals that drive the environment

| Goal | Value | Source |
|---|---|---|
| DUT interfaces and protocols | JTAG (IEEE 1149.1, DTM per REF-001 6), AXI4 subordinate (debug memory), AXI4 manager (SBA), APB4 subordinate (CSR), hart request/status pins, authentication port | HDS section 6 |
| Reference model | SystemVerilog behavioral hart that executes RV32I/RV64I subsets, CSR and `dret`; no separate DM model | this document |
| Vertical reuse | Not planned: the checkers are modules that can be instantiated on the SoC ports later | - |
| Horizontal reuse | The JTAG/DMI tasks and the AXI checkers can serve other VLSIT IPs | - |
| Configurations to cover | CFG-BASE, CFG-ALT, CFG-RV32, CFG-MIN (section 4.4) | HDS section 8 |
| Expected number of testcases | At least 10 (R-048); 13 written | RULE |
| Tools and licenses available | Verilator 5.050 with g++ 16.2 (MSYS2 UCRT64); no commercial simulator | user environment |
| Schedule and team skill | Single session, SystemVerilog module testbench | user |

### 2.6 Traceability (R-305)

| Requirement | Testcases | Checks (assertion IDs, check calls) | Coverage bins | Latest result |
|---|---|---|---|---|
| REQ-IF-001..004 (TEST-001) | TC01 | J01-J22; TC01 checks 1-3 | - | see section 10 |
| REQ-IF-005..007 (TEST-002, -004, -025) | TC01 | M01-M08; TC01 checks 4-19 | - | see section 10 |
| REQ-FUNC-001..004, -010 (TEST-005, -006, -026, -027) | TC02 | TC02 checks; D01-D22 | - | see section 10 |
| REQ-FUNC-012, -017, -018 (TEST-007, -010, -029) | TC03, TC05 | TC03, TC05 checks | - | see section 10 |
| REQ-FUNC-013..016 (TEST-008, -009, -015) | TC04, TC05, TC08 | TC04, TC05, TC08 checks | - | see section 10 |
| REQ-FUNC-019 (TEST-031) | TC12 | TC12 checks | - | see section 10 |
| REQ-FUNC-020..023, REQ-ERR-004 (TEST-011..014, -028) | TC06 | TC06 checks; S01-S22 | - | see section 10 |
| REQ-FUNC-024, -025 (TEST-018) | TC07 | TC07 checks | - | see section 10 |
| REQ-FUNC-005..009, REQ-RESET-002 (TEST-016, -017, -030) | TC10 | TC10 checks | - | see section 10 |
| REQ-IF-008..010 (TEST-019, -020) | TC11, all | TC11 checks; D01-D22 | - | see section 10 |
| REQ-SEC-001..003, REQ-REG-001..004, REQ-DFT-001 (TEST-022..024, -035) | TC09 | TC09 checks; A01-A20 | - | see section 10 |
| REQ-SEC-004..006 (TEST-021) | TC13 | TC13 checks | - | see section 10 |
| REQ-IF-005, REQ-PERF-001, REQ-CLK-002 (TEST-002 clock ratios) | TC14 at `+DMRATIO` = 1, 2, 4, 8, 16 | TC14 checks; J01-J22, M01-M08 | - | see section 10 |
| REQ-CLK-001..003, REQ-RESET-001 (TEST-032) | TC15 at `+DMRATIO` = 1, 2, 4, 8, 16 and in the regression | TC15 checks; J21/J22 with the reset allowance of BUG-016; M8 without an allowance since 2026-12-24 | - | see section 10 |
| REQ-PARAM-001 (TEST-033) | none (`rtl/param_elab/run_param_elab.py`) | 13 legal sets elaborate, 25 illegal sets stop with `$fatal`; logs and summary in `rtl/param_elab` | - | pass, 38 of 38, 2026-12-24 (Verilator only; Icarus 14 stops on this RTL with an internal error) |

The rows above are condensed from the table that this command prints from the `Spec` header lines of the testcases and the regression summary (one row per requirement):

```powershell
python scripts/trace_table.py --results dv_spec.md
```

Host interoperability (TEST-034) is covered in part by the OpenOCD tests of Appendix G. See section 12.2.

---

## 3. Environment options and the user's choice (R-249)

### 3.1 Option summaries

#### Option A: SystemVerilog module testbench with behavioral harts (chosen)

```text
 testcases (tasks) -> JTAG server, APB task -> m_rvdbg_top -> AXI manager <- hart models
                                               |-> SBA subordinate / system memory
 checkers (modules, hit and fail counters) observe every port
```

- Methodology: one top module, reusable tasks, module checkers with counted assertions written as `TB_CHK` macros (Verilator has no concurrent SVA coverage), behavioral harts that run the real ROM.
- Reused: the two-phase handshake and synchronizer library models of 000/011, including their metastability window model.
- New testcase: one task in `tb_rvdbg_tests.svh` of 20 to 60 lines calling `dmi_wr`, `reg_rd`, `halt_hart` and `chk`.

#### Option B: UVM environment with agents

```text
 uvm_test -> env { jtag_agent, apb_agent, axi_mgr_agent, axi_sub_agent, hart_agents, scoreboard }
```

- Methodology: UVM agents per interface, register model generated from the CSR workbook, sequences per operation.
- Reused: none available locally for JTAG/DMI.
- New testcase: a sequence class and a test class.

### 3.2 Comparison

| Criterion | Option A | Option B |
|---|---|---|
| Reuse across tests (environment unchanged per test) | Yes, tests are tasks | Yes |
| Vertical reuse (block to SoC, passive monitors) | Checkers are passive modules | Agents in passive mode |
| Horizontal reuse (other IPs, projects) | JTAG/DMI tasks and AXI checkers | Agents |
| Effort to write one new testcase (lines, hours) | 20-60 lines, under 1 hour | 50-150 lines, 1-3 hours |
| Effort to build the environment (person-weeks) | About 1 | 3-5 |
| Simulation speed | About 600 us of simulated time per second | Lower (class overhead) |
| Constrained-random and coverage support | Seeds and random delays only; no covergroups (Verilator) | Full, but needs a commercial simulator |
| Reference model integration | Hart model in SystemVerilog | Same, or DPI |
| Debug and waveform visibility | VCD windows per waveform ID | Same |
| Tools and licenses needed | Verilator, g++ (available) | UVM-capable simulator (not available) |
| Team learning curve | Low | Medium |
| Main risk | Weaker random coverage | No simulator available |
| Fit for this DUT | Good: the DUT is driven through few interfaces | Good, but not runnable here |

### 3.3 Recommendation

Option A: it runs with the tools that exist, gives counted assertions and real-ROM execution, and can be moved into a UVM environment later by wrapping the tasks in sequences.

### 3.4 User's choice

| Decision | Value |
|---|---|
| Chosen option | A |
| User's reason or own idea (verbatim) | "Duyệt, viết hết" (approval of the RTL and testbench plan in the skill flow) |
| Date and person | 2026-12-13, Nguyen Quan |

---

## 4. Environment architecture

### 4.1 Block diagrams (R-292, R-296)

Every figure is a draw.io file with an SVG export; the legend of each figure is drawn in it: the frame is the testbench top, solid blocks are processes or instances, arrows go from manager to subordinate or from source to sink, and the BLOCK_INFORMATION page of each `.drawio` file lists every block and interface with its signals.

![Environment](figures/dv_env.svg)

*Figure 4-1. Environment. Source: `figures/dv_env.drawio`.*

![Testbench structure](figures/dv_tb_structure.svg)

*Figure 4-2. Testbench structure. Source: `figures/dv_tb_structure.drawio`.*

### 4.2 Layers

| Layer | Contents | Changes when a new test is added? |
|---|---|---|
| Test | One task `tcNN()` in `tb/tb_rvdbg_tests.svh`, and its entry in `run_one` | Yes - only this layer |
| Scenario library | Helper tasks `activate`, `halt_hart`, `resume_hart`, `reg_rd`, `reg_wr`, `wait_cmd`, `wait_sts`, `aam_cmd` | Only when a new reusable scenario is needed |
| Environment | JTAG server, APB driver, hart models, AXI manager, system memory with SBA subordinate, reset and authentication models, checkers, waveform windows | No |
| Interface and DUT wrapper | `tb_rvdbg_top` clocks, resets and the DUT instance | No |

### 4.3 File map

| File | Lines | Role |
|---|---|---|
| `tb/tb_rvdbg_top.sv` | 919 | Testbench top: clocks, DUT, models, JTAG server, APB driver, API tasks, checkers, waveform windows, fault injection, main |
| `tb/tb_rvdbg_tests.svh` | 1742 | Testcases TC01-TC31, runner, end-of-test report |
| `tb/tb_rvdbg_hart.sv` | 282 | Behavioral hart |
| `tb/tb_rvdbg_dmem_mgr.sv` | 200 | AXI4 manager for the harts' debug memory accesses |
| `tb/tb_rvdbg_checkers.sv` | 395 | Checkers `tb_chk_jtag`, `tb_chk_axi_sub`, `tb_chk_axi_mgr`, `tb_chk_apb`, `tb_chk_dmi` |
| `tb/tb_rvdbg_async.sv` | 418 | Unit testbench of the two halves of the asynchronous wrapper back to back: random traffic on all channels, random NoC resets, scoreboards |
| `tb/tb_rvdbg_dtm_err.sv` | 146 | Unit testbench of `m_rvdbg_dtm` with a wide DMI address and failed responses (TEST-040); `run_sim.py dtm` |
| `tb/tb_rvdbg_dmi_dut.sv` | 320 | DUT of the configuration `dmi`: `m_rvdbg_dtm` and `m_rvdbg_dm_top` connected by the DMI port (TEST-041) |
| `scripts/run_sim.py` | 218 | Build, run, regression, clock-ratio and negative-run driver |
| `scripts/wf_extract.py` | 225 | Cuts waveform windows into VCD, WaveJSON and SVG |
| `scripts/rom_asm.py` | 40 | Assembler that produced the ROM words of DEC-024 |

### 4.4 Configuration

| Field, macro or define | Type and range | Default | Where it is set | Effect |
|---|---|---|---|---|
| `CFG_HART_NUM`, `CFG_XLEN`, `CFG_PROGBUF`, `CFG_ABS_MEM`, `CFG_SBA_EN`, `CFG_AUTH_EN`, `CFG_GATE_HARDEN`, `CFG_HALT_GROUP`, `CFG_EXT_TRIG`, `CFG_AXI_ADDR_W`, `CFG_AXI_DATA_W`, `CFG_WR_SPLIT`, `CFG_EVENT_DUAL` | macros mapped to the DUT parameters | 4, 64, 2, 0, 1, 0, 0, 4, 2, 64, 64, 0, 0 | `scripts/run_sim.py` `CONFIGS` | DUT parameters and the testbench widths |
| `VLSIT_SYNTHESIS` | define | set in branch `syn` | `run_sim.py --branch` | Library cell models instead of the simulation models |
| `CFG_ASYNC` | define | unset | `run_sim.py`, configurations `<cfg>_async` | Builds the DUT behind `m_rvdbg_async_dbg` and `m_rvdbg_async_noc` (HDS 6.6). The harts, the SBA subordinate and the APB driver then run on `clk_noc`. The protocol checkers are instantiated twice: at the ports of `m_rvdbg_top` (all assertions) and at the NoC ports (without D17, D19, D20, S19, S20, S22 and A5, which fix a cycle count of `m_rvdbg_top`) |
| `+NOCPS=` | plusarg | 1000 | command line | Half period of `clk_noc` in ps (`CFG_ASYNC` builds) |
| `TB_FAULT` | define 1-15 | unset | `run_sim.py faults` | Compiles one deliberate fault (section 8.2) |
| `+TEST=` | plusarg | ALL | command line | Testcase |
| `+SEED=` | plusarg | 1 | command line | Seed of `$urandom` and of the metastability model |
| `+wave` | plusarg | off | command line | Dumps the waveform windows |
| `+AFIFO_MSYNC_EN/SEED/WIN_PCT` | plusargs | off | `run_sim.py --branch meta` | Metastability model of the synchronizers |
| `+HART_TRACE`, `+DBG_AXI` | plusargs | off | command line | Debug traces |

Configurations: CFG-BASE = defaults; CFG-ALT = `ABS_MEM` 1, `AUTH_EN` 1, `GATE_HARDEN` 1, `WR_SPLIT` 1, `EVENT_DUAL` 1, `PROGBUF` 4; CFG-RV32 = 1 hart, XLEN 32, AXI 32/32, `ABS_MEM` 1 (added 2026-12-15 so that TC12 also runs with XLEN 32), `EXT_TRIG` 0 (added 2026-12-15: the only configuration with halt groups and no external trigger, for BUG-022 in TC17); CFG-MIN = CFG-RV32 with `PROGBUF` 1, SBA, groups and triggers off.

### 4.5 Directory layout

```text
verification/
  dv_spec.md, bug_report.md
  figures/        dv_env.*, dv_tb_structure.*
  tb/             testbench sources
  scripts/        run_sim.py, wf_extract.py, rom_asm.py
  sim/            run folders (sim.log), cdc_logs/, coverage_merged.info
  waveforms_sim/  {stem}.vcd/.json/.svg per WF, waveform_compare.md
  build/          temporary build trees (deleted after the runs)
```

### 4.6 Interfaces and signals (R-298)

| Interface | Signals (name[width]) | Direction (from the DUT) | Clock | Reset | Protocol and revision | Driven by | Observed by |
|---|---|---|---|---|---|---|---|
| JTAG | `i_jtag_tms`, `i_jtag_tdi`, `o_jtag_tdo`, `o_jtag_tdo_oe` | in, in, out, out | `i_clk_tck` | `i_rst_n_tck` low | IEEE 1149.1, DTM of REF-001 6 | `p_jtag_server` | `u_chk_jtag` |
| APB | `i_apb_paddr[15:0]`, `i_apb_psel`, `i_apb_penable`, `i_apb_pwrite`, `i_apb_pwdata[31:0]`, `i_apb_pstrb[3:0]`, `i_apb_pprot[2:0]`, `o_apb_prdata[31:0]`, `o_apb_pready`, `o_apb_pslverr` | in x7, out x3 | `i_clk_dm` | `i_rst_n_dm` low | APB4 | task `apb` | `u_chk_apb` |
| Debug memory | `i_axi_dmem_*` AW, W, AR, `o_axi_dmem_*` B, R (ID 4, address and data per configuration) | AXI4 subordinate | `i_clk_dm` | `i_rst_n_dm` low | AXI4 (REF-007) | `u_mgr` | `u_chk_dmem` |
| SBA | `o_axi_sba_*` AW, W, AR, `i_axi_sba_*` B, R | AXI4 manager | `i_clk_dm` | `i_rst_n_dm` low | AXI4 | DUT; answered by `p_sba_rd`, `p_sba_wr` | `u_chk_sba` |
| Hart control | `o_ctrl_hart_debug_req[N]`, `o_ctrl_hart_rst_req[N]`, `i_sts_hart_in_rst[N]`, `i_sts_hart_unavailable[N]`, `o_ctrl_ndmreset`, `i_sts_ndmreset_pending` | out, out, in, in, out, in | `i_clk_dm` | `i_rst_n_dm` low | HDS 6.3 | reset model, harts | testcases |
| Triggers | `i_ctrl_ext_trigger[ET]`, `o_ctrl_ext_trigger[ET]` | in, out | `i_clk_dm` | `i_rst_n_dm` low (output 0) | HDS 6.3 | testcases | TC07 pulse counter |
| Authentication | `o_auth_wr_valid`, `o_auth_wr_data[31:0]`, `o_auth_rd_valid`, `i_auth_rd_data[31:0]`, `i_auth_busy`, `i_auth_ok[GW]`, `i_auth_fail` | out x3, in x4 | `i_clk_dm` | `i_rst_n_dm` low (outputs 0) | HDS 6.3 | authentication model | TC13 |
| Security and DFT | `i_ctrl_debug_en[GW]`, `o_sec_alarm`, `i_dft_scan_mode`, `o_int_rvdbg` | in, out, in, out | `i_clk_dm` | `i_rst_n_dm` low (`o_sec_alarm`, `o_int_rvdbg` 0) | HDS 6.3 | testcases | TC09 |
| DMI (internal) | `w_dmi_req_data_dm[41:0]`, `w_dmi_resp_req`, `w_dmi_resp_data_dm[34:0]` | internal | `i_clk_dm` | `i_rst_n_dm` low | HDS 7.2 | DUT | `u_chk_dmi` |

### 4.7 Build flow (R-299)

| Configuration | Filelist(s) | Simulator | Command (from a clean checkout) | Output folder |
|---|---|---|---|---|
| CFG-BASE | `rtl/filelist.f` + `tb/*.sv` (+ `000_Common/rtl_cells/VLSIT_CELL_*.sv` in branch syn) | Verilator 5.050, g++ 16.2 | `python scripts/run_sim.py build base` | `build/base_syn/`, runs in `sim/base_syn_{TEST}_s{seed}/` |
| CFG-ALT | same | same | `python scripts/run_sim.py build alt` | `build/alt_syn/` |
| CFG-RV32 | same | same | `python scripts/run_sim.py build rv32` | `build/rv32_syn/` |
| CFG-MIN | same | same | `python scripts/run_sim.py build min` | `build/min_syn/` |
| Metastability branch | `rtl/filelist.f` + `tb/*.sv` without `VLSIT_SYNTHESIS` | same | `python scripts/run_sim.py build base --branch meta` (and `alt`) | `build/base_meta/` |

The build is independent of the RTL step: `run_sim.py` reads `rtl/filelist.f` and the testbench files only. `VLSIT_VERILATOR_TOOL` selects another Verilator installation.

---

## 5. Component description

### 5.1 p_jtag_server: JTAG and DMI driver

**Purpose.** Owns the JTAG pins and performs every DMI access (`srv_dmi`) and `dtmcs` access (`srv_dtmcs`) that a testcase posts through `jreq`; recovers from a busy DMI with `dmireset` and more idle cycles.

**Interface.** JTAG pins of the DUT; request variables `q_go`, `q_kind`, `q_a`, `q_d`, `q_op`, `q_rd`, `q_done`.

| Call or knob | What it does |
|---|---|
| `dmi_rd(addr, v)`, `dmi_wr(addr, v)` | One DMI read or write: the request scan and a nop scan that returns the result; retries on op 3 after `dmireset` (at most 6 times, then a failed check) |
| `dtmcs_wr(v, cap)` | One 32-bit `dtmcs` scan |
| `dmi_idle` | Run-Test/Idle cycles after each scan (8) |
| `ir_scan`, `dr_scan`, `jtag_tlr`, `dmi_scan` | Raw scans used by TC01 |

**Limitations.** One access at a time; TCK runs continuously; TRST is not driven (the TAP is reset with TMS).

**Internal diagram.** Not needed: one process.

### 5.2 gen_hart (tb_rvdbg_hart): behavioral hart

**Purpose.** Stands in for a CPU core: runs (increments x31) until `debug_req`, then enters debug mode at 0x800 and executes the ROM, abstract words and program buffer read from the DUT; supports the RV64I/RV32I loads, stores, OP-IMM, LUI, AUIPC, branches, JAL/JALR, FENCE, the CSRs 0x7B0-0x7B3, 0x340, 0xF14, 0x301, FLD/FSD, EBREAK and DRET. An illegal instruction or an access to 0xFFF0_0000-0xFFFF_FFFF jumps to 0x808.

**Interface.** `clk`, `in_rst`, `debug_req`; DM bus `dm_*`; system memory `sm_*`.

| Call or knob | What it does |
|---|---|
| `+HART_TRACE` | Prints every executed debug-mode instruction |
| `hold[h]` (top) | Keeps the hart off the bus (busy and timeout tests) |
| `hx`, `hdbg`, `hdpc`, `hds0`, `hds1`, `hms` (top) | Mirrors of the hart state read by the checks |

**Limitations.** No compressed, M, A or F arithmetic; no interrupts; one instruction per bus access; not a cycle model of a real core.

**Internal diagram.** Not needed.

### 5.3 u_mgr (tb_rvdbg_dmem_mgr): AXI4 manager of the harts

**Purpose.** Arbitrates the harts round robin and turns each access into a single-beat AXI4 transaction (64-bit access on a 32-bit bus = 2-beat INCR) with random delays up to `delay_max`; `burst_rd`/`burst_wr` issue direct bursts for TC11.

**Interface.** Hart side `c_*`; AXI4 manager side to the DUT `d_*`; `lock` stops the harts while a direct burst runs.

| Call or knob | What it does |
|---|---|
| `burst_rd(addr, len, size, burst, data, resp, n)` | One read burst, returns the beats |
| `burst_wr(addr, len, size, burst, data, strb, resp)` | One write burst |
| `delay_max` | Random VALID delay (2) |

**Limitations.** One outstanding transaction; no simultaneous AR and AW.

**Internal diagram.** Not needed.

### 5.4 smem and p_sba_rd / p_sba_wr: system memory and SBA subordinate

**Purpose.** Byte-addressed associative memory shared by the harts and the SBA port; the subordinate answers with random latency, SLVERR at 0xE000_0000, DECERR at 0xF000_0000 and after `sba_hang_cycles` at 0xD000_0000.

**Interface.** SBA AXI4 `s_*`; hart port `sm_*`.

| Call or knob | What it does |
|---|---|
| `smem_rd(a, n)`, `smem_wr(a, v, n)` | Backdoor access for the checks |
| `sba_hang_cycles`, `sba_lat` | Hang time and random latency |
| `rst_n_dm` low | Abandons the transaction in progress (the subordinate shares the DM reset in a SoC); TC15 |

**Limitations.** One read and one write process; no bursts beyond one beat (the DUT issues single beats).

**Internal diagram.** Not needed.

### 5.5 Hart reset model and authentication model

**Purpose.** The reset model holds `i_sts_hart_in_rst` for 24 cycles after `o_ctrl_hart_rst_req` or `o_ctrl_ndmreset` falls and drives `i_sts_ndmreset_pending`. The authentication model accepts key 0xA5A5_0001 after 3 busy cycles, pulses `i_auth_fail` for any other key and returns the challenge 0xC0DE_0042.

**Interface.** Hart control and authentication ports of section 4.6.

| Call or knob | What it does |
|---|---|
| `auth_state` | Authenticated state (cleared by `reset_all`) |

**Limitations.** Fixed reset length; one key.

**Internal diagram.** Not needed.

### 5.6 tb_rvdbg_checkers: protocol checkers

**Purpose.** Count and judge the protocol rules: `tb_chk_jtag` (J01-J22, reference TAP FSM, IDCODE, BYPASS, `dtmcs` fields, TDO timing), `tb_chk_axi_sub` (D01-D22), `tb_chk_axi_mgr` (S01-S22), `tb_chk_apb` (A01-A20), `tb_chk_dmi` (M01-M08).

**Interface.** Observation only, see Figure 4-2.

| Call or knob | What it does |
|---|---|
| `TB_CHK(ID, ANTE, CONS, MSG)` | Counts a hit when ANTE holds; counts a fail and prints `ASSERT-FAIL {prefix}{ID}` when CONS does not |
| `hit[]`, `fail[]` | Read by `finish_report` |

**Reset allowances.** J21/J22 skip a TCK cycle in which TRST* was asserted (asynchronous TAP reset, BUG-016). M8 has no allowance since 2026-12-24: a TRST-only reset does not touch the DMI crossing (DEC-035), so an op-0 word at the DM is an error. This replaces the allowance of BUG-017.

**Limitations.** Immediate checks sampled on clock edges, not concurrent SVA; no cover of sequences longer than the bookkeeping.

**Internal diagram.** Not needed.

### 5.7 finish_report: waveform windows and end-of-test report

**Purpose.** `wf_arm(id, n)` opens a VCD window at the next DMI launch for n DM cycles; `wf_begin`/`wf_end` bound time windows; `finish_report` prints every assertion count, the summary and the pass line.

**Interface.** `$dumpon`/`$dumpoff`, log lines `WF-MARK`, `ASSERT`, `SUMMARY`, `RESULT`.

| Call or knob | What it does |
|---|---|
| `+wave` | Enables the windows |

**Limitations.** Window lengths are fixed per waveform.

**Internal diagram.** Not needed.

---

## 6. Methodology and reuse design

### 6.1 Methodology

Directed, self-checking system tests with random bus delays. Each testcase is an integrated sequence (several functions in one run, R-048) whose expected values come from the HDS; the hart model executes what the DUT serves, so the abstract-command programs of DP-004 are checked by their effect on the hart registers and memory.

### 6.2 Reuse design (R-287)

| Mechanism | How it is used here |
|---|---|
| Parameterized interfaces and agents | Checkers and the AXI manager take width parameters from the configuration |
| Configuration object or macros (no hard-coded values in tests) | `CFG_*` macros; tests read `NH`, `XLEN`, `AMEM`, `SBA`, `AUTH` and skip when a feature is absent |
| Scenario API or sequence library | API tasks of section 4.2 |
| Overrides, callbacks or injectors for variants and error injection | `TB_FAULT` defines; `hold`, `dm_clk_stop`, `sba_hang_cycles`, error regions of the SBA subordinate |
| Passive mode for vertical reuse | Checkers are passive |
| Generators for repetitive files (R-276) | Not used |

| Test | Environment change needed | Reason | Moved into |
|---|---|---|---|
| TC01 | `dm_clk_stop` | Keep a DMI request outstanding (BUG-005) | environment clock |
| TC13 | `skip_auth` | Authenticate inside the test | `activate` |

### 6.3 Coverage strategy (R-303)

| Metric | Kind | Target | Measured by | Merged over |
|---|---|---|---|---|
| Line | code | 99 % line (designer, 2026-12-15); baseline 97.8 % (R-047) | Verilator `--coverage-line`, `verilator_coverage` | CFG-BASE, CFG-ALT, CFG-RV32, CFG-MIN, seed 1 |
| Functional covergroups | functional | Not implemented | - | - |
| Assertion cover | every antecedent reached | 100 percent of the 94 assertions per configuration that builds the interface | `finish_report` "assertions never exercised: 0" | each ALL run |
| Requirement coverage | requirements with a passing check | 100 percent of section 2.6 rows with tests | `scripts/trace_table.py` | - |

- Merge: `verilator_coverage --write sim/coverage_merged.dat sim/*_cov/coverage.dat`, then `--write-info sim/coverage_merged.info`; the merged files stay in `sim/`.
- Exclusions and waivers: none yet; an exclusion is approved by the designer and recorded in Appendix D with the line, the reason and the date (unreachable `default` branches are listed there, not excluded).
- Fast closure: not used; the four ALL runs take a few minutes, so no grading or ranking is needed. Formal proof of the unreachable `default` branches is left to the formal flow (G6).

### 6.4 Regression and branches (R-304)

| Tier | Tests | Seeds per test | Time budget | When it runs |
|---|---|---|---|---|
| Full | TC01-TC30 and TC32 in CFG-BASE, CFG-ALT, CFG-RV32, CFG-MIN (synthesis branch) and in CFG-BASE, CFG-ALT (metastability branch) | 1 (syn), 3 (meta) | under 10 minutes after the builds | every RTL change |
| Negative | 15 fault builds | 1 | about 20 minutes | after a testbench change |
| Clock ratios | TC14 and TC15 at `+DMRATIO` = 1, 2, 4, 8, 16 (`python scripts/run_sim.py ratios`) | 1 | about 5 minutes | every change of a crossing or a reset |
| Asynchronous wrapper | TC01-TC31 in `base_async`, `alt_async`, `rv32_async`, `min_async` (metastability branch); TC02, 03, 06, 08, 10, 11, 31 at `+NOCPS` = 313, 625, 2500 | 1 to 3 | about 2 minutes after the builds | every change of a wrapper file or of a bus port |

| Branch | Applies? | Command | Seeds | Defects it can expose |
|---|---|---|---|---|
| RTL with `VLSIT_SYNTHESIS` cells (`SIM-BRANCH: synthesis`) | yes | `python scripts/run_sim.py regress` | 1 | functional defects, cell-model integration |
| Netlist (synthesized or gate level) | no - no netlist yet | - | - | - |
| Metastability (`SIM-BRANCH: metastable seed={n}`) | yes - DMI request and response crossings, enable and status synchronizers | `python scripts/run_sim.py regress --meta base,alt --seeds 1,2,3` | 1, 2, 3 | crossings that fail when a synchronizer resolves one cycle late or early |
| X-propagation / low power | no - two-state simulator, no power domains | - | - | - |

---

## 7. How to write a test

### 7.1 File template

```systemverilog
  // =============================================================================================
  // TC14 {title}
  // Purpose: {function and interaction under test}
  // Flow   : {software or transaction sequence, step by step}
  // Method : <directed / random delays; models and checkers involved>
  // Spec   : {REQ-..., OP-..., WF-..., DEC-...}
  // Checks : C1 <...>, C2 <...>, C3 <...>, C4 <...>, C5 <...>
  // Oracle : HDS section {n} and REF-001 {clause}; never DUT outputs
  // Defect : <the RTL fault this test must detect; fault ID of the negative run>
  // Replay : python scripts/run_sim.py run {cfg} TC14 --seed {n}
  // =============================================================================================
  task automatic tc14();
    logic [31:0] v;
    if ({feature absent}) begin $display("SKIP TC14: {reason}"); chk(1, "skip"); return; end
    activate();
    ...
    chk(v == {expected}, "{check text}");
  endtask
```

### 7.2 Build-time configuration

| Macro, define or plusarg | Where | Effect |
|---|---|---|
| `CFG_*` | `run_sim.py` `CONFIGS` | DUT parameters |
| `VLSIT_SYNTHESIS` | `--branch syn` | Synthesis branch |
| `TB_FAULT` | `faults` command | Negative run |

### 7.3 Environment API

| Task | Effect |
|---|---|
| `activate()` | `dmactive` = 1, authenticates when `PARA_AUTH_EN` = 1 |
| `halt_hart(h)`, `resume_hart(h)` | Halt or resume with the ack checks |
| `reg_rd(regno, size, v, err)`, `reg_wr(...)` | Access Register command and data words |
| `wait_cmd(err)`, `clr_cmderr()` | Wait for `busy` = 0; clear `cmderr` |
| `wait_sts(bit, val, text)` | Poll `dmstatus` |
| `apb_rd`, `apb_wr`, `apb` | APB transfers |
| `chk(cond, text)` | Counted check |
| `wf_arm`, `wf_begin`, `wf_end` | Waveform windows |

### 7.4 Rules for a test

1. Every expected value comes from the HDS or REF-001 and is written in the check, not read back from the DUT.
2. A test has at least five distinct checks and exercises at least two functions in one sequence.
3. A test that needs an absent feature prints `SKIP` with the reason and passes one trivial check.
4. A test leaves no hart halted or held and starts from `reset_all` (the runner does it).
5. A test has a negative run (`TB_FAULT`) that it detects.

### 7.5 Worked example

TC04 (`tb/tb_rvdbg_tests.svh`): samples the user s0, halts hart 0, checks that dscratch1 holds s0 (DEC-028), reads `dpc`, writes `mscratch`, writes and reads an FPR, sends `aarsize` 4 (cmderr 2, sticky), an unknown CSR (cmderr 3, hart stays halted), a Quick Access (cmderr 2), clears `cmderr`, resumes and checks that s0 survived.

### 7.6 Running a test

```powershell
python scripts/run_sim.py build base
python scripts/run_sim.py run base TC04 --seed 1
python scripts/run_sim.py run base TC04 --branch meta --seed 2 --wave
```

### 7.7 Review checklist for a new or changed test

| # | Question |
|---|---|
| 1 | Does the header state purpose, configuration, flow, checks, oracle, defect and replay command? |
| 2 | Does every header checkpoint have a check call with the expected value? |
| 3 | Are the expected values traceable to the standard or the specification, not to observed DUT behaviour? |
| 4 | Would the test fail if the targeted defect were present (negative run)? |
| 5 | Are hierarchical DUT accesses limited to fault forcing and waveform triggers? |
| 6 | Does the run log show every assertion with zero failures and a non-zero number of checks? |
| 7 | Is the run inside the time budget and registered in `TESTS` of `run_sim.py` and in section 9? |

### 7.8 Testcase structure, randomization and self-checking (R-300)

- Structure: `run_one` calls `reset_all` (system reset of DM, TAP and harts, gate open, TAP reset), prints `TEST-START`, runs the task, prints `TEST-END {PASS|FAIL} checks={n} failures={m}`; `finish_report` prints the assertion table and `RESULT`.
- Reusable sequences and tasks: section 7.3.
- Randomization and seeds: `+SEED={n}` seeds `$urandom` (AXI delays of `u_mgr`, SBA latency) and the metastability model; the log prints `SIM-BRANCH: metastable seed={n}` in the metastability branch.
- Replay a seed: `python scripts/run_sim.py run {cfg} {TEST} --branch meta --seed {n}`.
- Self-checking: every expected value is compared during the run by `chk` or `TB_CHK`; no result is judged from a waveform.

---

## 8. How correctness is ensured

### 8.1 Oracles

| Oracle | Source of the expected behaviour | What it reads | What it detects | What it cannot detect |
|---|---|---|---|---|
| Testcase checks (`chk`) | HDS sections 9, 10, 11 and REF-001 3 | DM registers over DMI, CSR over APB, hart registers, system memory | Wrong register values, wrong command results, missing halts or resets | Behavior no test triggers; timing inside a cycle |
| Hart model | RISC-V ISA and DEC-024/028 | ROM, abstract words and program buffer served by the DUT | Wrong ROM or command words (as wrong hart state) | Wrong words that the model executes the same way as the right ones |
| `tb_chk_jtag` | REF-006, REF-001 6 | JTAG pins, DTM state and IR | TAP sequencing, IDCODE, BYPASS, `dtmcs` fields, TDO timing | DMI content |
| `tb_chk_axi_sub`, `tb_chk_axi_mgr` | REF-007, HDS 6.3 and WF-019/020 | AXI channels | Handshake, stability, ID, last, response, latency rules | Data correctness beyond RDATA known |
| `tb_chk_apb` | APB4, HDS 11 | APB signals | Protocol, error responses, reserved bits | Field side effects |
| `tb_chk_dmi` | HDS 7.2, DEC-023 | DMI crossing signals | Single delivery, stable words, op filter | Response content |

### 8.2 Qualification of the oracles

| Oracle part | Qualification (without the DUT where possible) | Result and date |
|---|---|---|
| Testcase checks and checkers | 15 negative runs, one deliberate RTL fault for each of TC01 to TC15 (`TB_FAULT` 1-15, Appendix C); the first fault chosen for TC12 (a forced command word) was missed and replaced by a forced `w_aam_inc` = 0 | PASS: 15 of 15 detected, 2026-12-24 |
| D20 constant | Compared with the WF-019 drawing (BUG-004) | corrected 2026-12-14 |
| Hart model | Exercised by every test; the BUG-001/002 traces showed the executed words | no separate self-test (G4) |

### 8.3 Allowance rule

No allowance mechanism: no test violates a protocol on purpose; error responses (SLVERR, DECERR, PSLVERR) are legal protocol events and the checkers expect them.

### 8.4 Pass rule

A run passes when `sim.log` contains `RESULT: PASS`, which `finish_report` prints only when the testcase check failures are 0, the assertion failures are 0 and, in an ALL run, no required assertion has 0 hits (`tb/tb_rvdbg_tests.svh`, task `finish_report`); `scripts/run_sim.py` (`run`) also requires exit code 0. The SBA assertions are required only when `PARA_SBA_EN` = 1. A suite passes when every row of Appendix B is PASS and every negative run of Appendix C is DETECTED.

### 8.5 Evidence and reproducibility

Each run folder `sim/{cfg}_{branch}_{TEST}_s{seed}/` keeps `sim.log` with the configuration line, the branch line, the checks, the assertion table and the pass line. Tool version: Verilator 5.050 (2026-07-01 build), g++ 16.2 (MSYS2 UCRT64). Build trees are removed after the runs; the sources and the commands of Appendix A rebuild them. The RTL is not under version control, so no commit hash is recorded (section 13).

### 8.6 Fail-before / pass-after for bug fixes

BUG-001 and BUG-002: each failed its testcase on the RTL before the fix (TC02, CFG-ALT TC12) and passes after it (Appendix B). Only the final RTL is kept, so the failing logs no longer exist; `bug_report.md` gives the one-line change to undo for a replay. Evidence level: first-run failure recorded, fix-undone replay described but not kept.

### 8.7 Residual risk of the method

- The hart model is written by the same author as the ROM and the command words; a shared misunderstanding of an instruction encoding would pass. The ROM words were also produced by an independent assembler (`scripts/rom_asm.py`) and match the HDS table.
- No functional coverage: rare orderings (for example a resume request racing a GOING write) are only hit by chance.
- Clock ratios are tested at five values (1, 2, 4, 8, 16, each 3 % off the integer so that the edges drift) and resets at 6 random times per run; other ratios and reset phases are covered only by chance (G2, closed in part).
- Immediate assertions sampled at clock edges miss glitches between edges.

### 8.8 Assertions and checkers (R-301)

| Checker (file) | Protocol or interface | Bind target | Parameters | Assertion IDs | Requirements | Reset and disable | Hit count method |
|---|---|---|---|---|---|---|---|
| `tb_chk_jtag` (`tb/tb_rvdbg_checkers.sv`) | JTAG TAP and DTM | instance `u_chk_jtag` on the JTAG pins, `dut.u_dtm.reg_fsm_tap_current_state`, `dut.u_dtm.reg_ir` | `IDCODE` | J01-J22 | REQ-IF-001..006 | `w_rst_n_tck` low resets the reference | `hit[]`, `fail[]`, printed by `finish_report` |
| `tb_chk_axi_sub` | AXI4 subordinate (debug memory) | `u_chk_dmem` on `d_*` | `DW`, `AW`, `IDW` | D01-D22 | REQ-IF-008..010 | `w_rst_n_dm` low | same |
| `tb_chk_axi_mgr` | AXI4 manager (SBA) | `u_chk_sba` on `s_*` | `DW`, `AW`, `PROT` | S01-S22 | REQ-FUNC-020..023 | `w_rst_n_dm` low | same; required only with `PARA_SBA_EN` = 1 |
| `tb_chk_apb` | APB4 CSR | `u_chk_apb` | - | A01-A20 | REQ-REG-001..004 | `w_rst_n_dm` low | same |
| `tb_chk_dmi` | DMI crossing | `u_chk_dmi` | - | M01-M08 | REQ-IF-007, DEC-023 | `w_rst_n_dm` low | same |

Unexercised checkers: an assertion with zero hits in an ALL run fails the run (`finish_report`).

### 8.9 Scoreboard and reference model (R-302)

| Scoreboard or model | Transactions compared | Expected side (source) | Actual side (sample point) | Matching rule | End-of-test check | Error count read by the pass rule |
|---|---|---|---|---|---|---|
| Hart state comparison | Abstract-command results | Values written by the test (HDS 10.2 semantics) | Hart register mirrors `hx`, `hds0`, `hds1`, `hdpc`, `hms` | Direct comparison per check | `TEST-END ... failures=0` | `n_err` |
| System memory comparison | SBA and AAM data | Values written by the test | `smem` backdoor | Direct comparison | same | `n_err` |

---

## 9. Test inventory

| Test (build options) | Scenario IDs | Purpose | Checks listed in the header | Requirements | Environment parts | Disturbance or injection | Waveform | Result and date |
|---|---|---|---|---|---|---|---|---|
| TC01 (all configurations) | TEST-001, -002, -004, -025 | TAP, IDCODE, BYPASS, `dtmcs`, DMI read/write, busy Example 1, `dmireset`, `dtmhardreset`, Pause-IR / Pause-DR / Exit2 walk | C1-C21 | REQ-IF-001..007, DEC-023 | JTAG server, `u_chk_jtag`, `u_chk_dmi` | `dm_clk_stop` holds a request outstanding | WF-001, -002, -003, -004, -025 | pass, 21 checks, 2026-12-15 |
| TC02 (all) | TEST-005, -006, -026, -027 | Halt, resume, hart array mask, `haltreq` + `resumereq` in one write, unavailable hart | C1-C16 (13 with one hart) | REQ-FUNC-001..004, -010 | harts, `u_mgr`, `u_chk_dmem` | none | WF-005, -006, -026, -027 | pass, 16 / 13 checks |
| TC03 (all) | TEST-007, -029 | GPR read/write 32/64-bit, s0/s1 preservation, `aarpostincrement`, `autoexecdata` | C1-C13 | REQ-FUNC-012, -018 | harts | none | WF-007, -029 | pass, 13 checks |
| TC04 (all) | TEST-008, -009 | `dpc`, `mscratch`, FPR, `cmderr` 2 and 3, exception, Quick Access, dscratch1 | C1-C15 | REQ-FUNC-013..015 | harts | none | WF-008, -009 | pass, 15 checks |
| TC05 (all) | TEST-010 | `postexec`, `autoexecprogbuf`, illegal instruction, busy error | C1-C11 | REQ-FUNC-016..018 | harts | `hold` keeps a hart off the bus | WF-010 | pass, 11 checks |
| TC06 (`PARA_SBA_EN` = 1) | TEST-011..014, -028 | SBA sizes, odd byte, auto-increment, 64-bit write and read, `sberror` 2/3/4/7, timeouts in the response, address and write-response phases | C1-C25 (22 in CFG-RV32) | REQ-FUNC-020..023, REQ-ERR-004 | SBA subordinate, `u_chk_sba` | SLVERR, DECERR, hang and address-hold regions | WF-011..014, -028 | pass, 25 / 22 checks, 2026-12-15; SKIP in CFG-MIN |
| TC07 (groups, 3+ harts, triggers) | TEST-018 | Halt groups, resume groups, external trigger in/out | C1-C13 | REQ-FUNC-024, -025 | harts, trigger pins | none | WF-018 | pass, 13 checks; SKIP in CFG-RV32, CFG-MIN |
| TC08 (all) | TEST-009, -015 | `cmderr` 4, nonexistent hart, busy `cmderr` 1, command timeout | C1-C11 | REQ-FUNC-013, -016, REQ-ERR-003 | harts | `hold`, `custom0` timeout values | WF-015 | pass, 11 checks |
| TC09 (all) | TEST-022..024, -035 | Interrupts, injection, scan mode, gate close, lock, PSLVERR, CSR reads; with HARD = 1 the gate alarm (TEST-037) | C1-C22 (27 in CFG-ALT) | REQ-SEC-001..003, REQ-REG-001..004, REQ-DFT-001 | APB driver, `u_chk_apb` | `i_ctrl_debug_en`, `i_dft_scan_mode`, `inj_gate` / `inj_lock` forces (CFG-ALT) | WF-022, -023, -024 | pass, 22 / 27 checks, 2026-12-15 |
| TC10 (all) | TEST-016, -017, -030 | `ndmreset`, `havereset`, `resethaltreq`, `hartreset`, `dmactive` = 0 during a command | C1-C15 (14 with one hart) | REQ-FUNC-005..009, REQ-RESET-002 | reset model | `hold` | WF-016, -017, -030 | pass, 15 / 14 checks |
| TC11 (all) | TEST-019, -020 | Debug memory bursts INCR/WRAP/FIXED, ignored ROM write, unmapped, data window, IMPEBREAK and pad word | C1-C11 | REQ-IF-008..010 | `u_mgr` bursts, `u_chk_dmem` | `lock` stops the harts | WF-019, -020 | pass, 11 checks, 2026-12-15 |
| TC12 (`PARA_ABS_MEM_EN` = 1) | TEST-031 | Access Memory sizes, `aampostincrement` (every size, carry chains of 4 to 64 bits, 4 to 31 on RV32, aligned and misaligned, and a carry that stops at a single 0 bit), `aamvirtual`, s0/s1 preservation | C1-C10 | REQ-FUNC-019 | harts, system memory | none | WF-031 | pass, 108 checks (CFG-ALT), 55 checks (CFG-RV32); SKIP elsewhere |
| TC13 (`PARA_AUTH_EN` = 1) | TEST-021 | Challenge, failure, success, access before and after | C1-C8 | REQ-SEC-004..006 | authentication model | wrong key | WF-021 | pass, 8 checks (CFG-ALT); SKIP elsewhere |
| TC14 (all; `+DMRATIO`) | TEST-002 | `dtmcs` fields, every data and program-buffer word, `custom0/1`, `sbaddress0`, read-only fields, 16 accesses with 2 idle cycles; busy counted by the JTAG server | C1-C10 | REQ-IF-005, REQ-PERF-001, REQ-CLK-002 | JTAG server (`n_dmi_busy`), `u_chk_dmi` | CLK-DM / TCK ratio 1, 2, 4, 8, 16 | none planned | pass, 10 checks, ratios 1-16 (CFG-BASE) and default ratio in all configurations, 2026-12-15 |
| TC15 (all; `+DMRATIO`) | TEST-032 | 6 rounds: `i_rst_n_tck` or `i_rst_n_dm` for 2-6 TCK cycles at a random time during 12 DMI writes (SBA auto-increment, or `data0` without SBA); recovery; exactly-once, order and `sbaddress0` checks (the write that a TAP reset interrupts may appear once more for each repeat that the JTAG server sends after a false busy read with IR = IDCODE); 4 writes after recovery | C1-C45 (6 rounds) | REQ-CLK-001..003, REQ-RESET-001 | reset injection `inj_reset`, SBA subordinate, `u_chk_jtag`, `u_chk_dmi` | asynchronous resets at random phase | none planned | pass, 45 checks (CFG-BASE), ratios 1-16, 2026-12-15 |
| TC16 (all) | REQ-FUNC-013, REQ-FUNC-018, TOP 5.4 invariant 4 | `command` write while `cmderr` = 2 is ignored, auto-execute re-runs the last accepted command, a0 untouched; RESUME flag of a held hart cleared by a hart reset, next halt stays halted | C1-C14 | BUG-019, BUG-021, DEC-032 | harts (`hold`), `u_dm_ctrl.reg_flag_resume` probe | RTL before the fix (4 checks fail, `sim/bug_evidence/`) | none | pass, 14 checks, 2026-12-15 |
| TC17 (all; parts by configuration) | REQ-FUNC-009, REQ-SEC-001, TOP section 18 | `setresethaltreq`, `dmactive` = 0, hart reset from outside the DM: no debug request, no late halt, `resethaltreq` kept, positive control with `dmactive` = 1; `hgselect` reads 0 without external triggers (CFG-RV32) and 1 with them (CFG-BASE); `authdata` word only with the strobe (CFG-ALT) | C1-C15 | BUG-020, BUG-022, BUG-023, DEC-034 | harts, `ext_hart_rst`, authentication model | RTL before the fix (4-5 checks fail per configuration, `sim/bug_evidence/`) | none | pass, 12 (CFG-BASE), 15 (CFG-ALT), 12 (CFG-RV32), 11 (CFG-MIN) checks, 2026-12-15 |
| TC18 (all) | REQ-IF-006, REQ-IF-007, REQ-RESET-001, DEC-005 | TRST*-only reset after an odd number of DMI accesses (A), and with CLK-DM 20 times slower than TCK (B): the first read returns `dmcontrol`, a write acknowledged after TRST* is performed | A, B (7 checks) | BUG-026, DEC-035 | JTAG server, `rst_n_tck` | RTL before the fix (check A fails, `sim/bug_evidence/`) | none | pass, CFG-BASE and CFG-ALT, 2026-12-23 |
| TC19 (`PARA_GATE_HARDEN` = 1) | REQ-SEC-008, TEST-037 | Enable closed, `force u_sec.reg_gate = 1`: alarm set, `o_sec_gate` 0 in every alarm cycle, a data0 write is not served | 5 checks | BUG-027, DEC-035 | `u_sec` force | RTL before the fix (2 checks fail) | none | pass, CFG-ALT, 2026-12-23 |
| TC20 (`PARA_GATE_HARDEN` = 1, metastability branch) | REQ-SEC-007, CDC-003 | 800 changes 0000 <-> 1111 of `i_ctrl_debug_en` at random phase with window 100 %: the gate never opens; positive control with a stable 1010 | 3 checks | BUG-028, DEC-035 | metastability model | RTL before the fix (49, 44, 45 openings for seeds 1-3) | none | pass, CFG-ALT meta seeds 1-3, 2026-12-23 |
| TC21 (all) | ERR-019, TOP 5.4 invariant 3 | Reset of the command hart while the command waits in GO: cmderr 3, the stale command does not run | 5 checks | BUG-029, DEC-035 | harts, `hold` | RTL before the fix (2 checks fail) | none | pass, 2026-12-23 |
| TC22 (all) | REQ-FUNC-016, ERR-003 | `abstractcs` write while busy sets cmderr 1; W1C while idle clears it | 6 checks | BUG-030, DEC-035 | harts, `hold` | RTL before the fix (1 check fails) | none | pass, 2026-12-23 |
| TC23 (all) | REF-001 3.14.2, TOP 7.3 | `dmcontrol` writes with `dmactive` = 0 and `ndmreset`, `hartreset`, `setresethaltreq`: no pulse, no state | 7 checks | BUG-031, DEC-035 | reset monitors | RTL before the fix (3 checks fail) | none | pass, 2026-12-23 |
| TC24 (all) | REQ-FUNC-004, REQ-FUNC-011 | Halted hart made unavailable: not halted in `dmstatus` and `haltsum0`; halted again once available | 7 checks | BUG-032, DEC-035 | `sts_unavail` | RTL before the fix (2 checks fail) | none | pass, 2026-12-23 |
| TC25 (64-bit debug memory port) | REQ-FUNC-002, DEC-025, DEC-027 | One 64-bit beat with both lanes strobed: data0 and data1 change 2 cycles after the W handshake; lane 0 after 1 cycle with `PARA_DMEM_WR_SPLIT` = 1 | 5 checks | BUG-034 | `u_dm_ctrl.reg_data` probe | the former expectation of 2 cycles for both lanes fails in CFG-ALT | none | pass, 2026-12-23; SKIP with a 32-bit port |
| TC26 (all) | REQ-IF-005 | `dtmhardreset` after a read: the next nop scan captures address 0 and data 0 | 5 checks | BUG-035, DEC-037 | JTAG server | RTL before the fix (2 checks fail) | none | pass, 2026-12-23 |
| TC27 (all; `PARA_HALT_GROUP_NUM` > 0 without external triggers) | REF-001 3.14.17 | `dmcs2` write with `hgwrite` = 1 and `hgselect` = 1 acts on the selected hart | 4 checks | BUG-036, DEC-037 | `dmcs2` read back | RTL before the fix (1 check fails, CFG-RV32) | none | pass, 2026-12-23; SKIP in the other configurations |
| TC28 (all) | REQ-IF-008, REQ-IF-010 | Write of byte 0x101 only: no hart event, no hart halted | 4 checks | BUG-037, DEC-037 | debug memory manager | RTL before the fix (2 checks fail) | none | pass, 2026-12-23 |
| TC29 (all; SBA part with `PARA_SBA_EN` = 1) | HDS 10.1 | Unused codes of FSM `sba`, `cmd` and `dmi` forced for one cycle: no second timeout, no busy | 9 checks | BUG-038, DEC-037 | state force | RTL before the fix (3 checks fail) | none | pass, 2026-12-23 |
| TC30 (`PARA_SBA_EN` = 1, 64-bit bus) | REQ-FUNC-020, REF-001 3.14.22 | `sbaccess` changed while an auto-increment read is held: `sbaddress` + 4, `sbdata1` kept | 6 checks | BUG-039, DEC-037 | SBA subordinate stall | RTL before the fix (2 checks fail) | none | pass, 2026-12-23; SKIP in CFG-RV32 and CFG-MIN |
| TC32 (`PARA_GATE_HARDEN` = 1) | REQ-SEC-007, REQ-SEC-008, TEST-036, TEST-037 | All 16 enable codes and all 16 `i_auth_ok` codes; faults of 3 cycles on both gate registers (gate open and closed), the alarm register and all 14 illegal lock codes; after each a `data0` write, a `data0` read and `dmstatus.authenticated` | 127 checks | Review F-03, DEC-038 | `u_sec` force, `auth_ovr` | Changed `m_rvdbg_sec`, faults 1 to 4 below (all fail) | none | pass, 2026-12-24; SKIP without `PARA_GATE_HARDEN` |
| TC31 (`CFG_ASYNC` builds) | REQ-RESET-003, TEST-039 | NoC reset during an SBA access in 4 phases, 12 `ndmreset` pulses with halt on reset while the hart polls the debug memory, 10 NoC resets during APB accesses; normal access after each | 72 checks (60 in CFG-MIN) | HDS 6.6, RDC-004, DEC-036 | `noc_rst_req`, checkers on both sides | NoC reset at random times | none | pass, 4 configurations, 2026-12-23 |
| `tb_rvdbg_dtm_err` (`run_sim.py dtm`) | REQ-IF-012, TEST-040 | Failed responses at 190 different delays around a busy and its `dmireset`; `dtmhardreset`, TRST*, DMI reset; default parameters | 402 checks | HDS 6.7, DEC-040 | Response model in the testbench | Response delay | An earlier version of `reg_fail_seen` that missed a failure in the capture cycle (2 checks failed) | pass, 2026-12-29 |

---

## 10. Results

### 10.1 Summary

Read from the run logs `sim/{cfg}_syn_ALL_s1/sim.log`, `system/runs/*/sim.log` and Appendices B to F on 2026-12-15 (final RTL and final testbench).

| Campaign | Date | Tests or rows | Pass | Fail | Not evidenced |
|---|---|---|---|---|---|
| Regression, synthesis branch (CFG-BASE, CFG-ALT, CFG-RV32, CFG-MIN, seed 1; DEC-031, DEC-032, DEC-034 RTL) | 2026-12-15 | 68 | 68 | 0 | 0 (SKIP rows listed in section 9) |
| Regression, metastability branch (CFG-BASE, CFG-ALT, seeds 1, 2, 3) | 2026-12-15 | 102 | 102 | 0 | 0 |
| Clock-ratio runs (TC14, TC15 at ratios 1, 2, 4, 8, 16, CFG-BASE) | 2026-12-15 | 10 | 10 | 0 | 0 |
| ALL runs with the assertion table (4 configurations) | 2026-12-15 | 4 | 4 | 0 | 0; checks 256 / 280 / 246 / 199; 94 assertions, 0 failures, 0 required assertions never exercised |
| Negative runs (one RTL fault per testcase) | 2026-12-15 | 15 | 15 detected | 0 missed | 0; TC16 and TC17 are qualified by the runs on the RTL before the BUG-019/021 and BUG-020/022/023 fixes (`sim/bug_evidence/TC16_before_fix_*.log`, `TC17_before_fix_*.log`) |
| Line coverage (Appendix D) | 2026-12-15 | 1188 points | 1177 hit (99.07 %) | 11 not hit (unreachable `default`) | 0 |
| Waveform evidence (R-033) | 2026-12-14 | 31 | 12 match | 19 different (explained in Appendix E) | 0; not regenerated after the 2026-12-15 test additions (the WF windows were not changed) |
| System tests with two CVA6 harts (Appendix F; rerun on the DEC-031, DEC-032, DEC-034 RTL) | 2026-12-15 | 3 | 3 | 0 | SYS03W (load watchpoint) fails, known CPU defect BUG-014 |
| System negative runs (Appendix F; rerun on the DEC-031, DEC-032, DEC-034 RTL) | 2026-12-15 | 6 | 6 detected | 0 missed | 0 |
| Regression with the DEC-040 RTL and the corrected TC09, synthesis branch (CFG-BASE, CFG-ALT, CFG-RV32, CFG-MIN and configuration `dmi`, seed 1) | 2026-12-30 | 155 | 155 | 0 | 0 (SKIP rows listed in section 9) |
| Regression with the DEC-040 RTL and the corrected TC09, metastability branch (CFG-BASE, CFG-ALT and `dmi`, seeds 1, 2, 3) | 2026-12-30 | 279 | 279 | 0 | 0 |
| Unit testbench `tb_rvdbg_dtm_err` (TEST-040) | 2026-12-30 | 402 checks | 402 | 0 | 0 |

Note: the first run with the DEC-040 RTL (2026-12-29) had 4 failures, all of TC09 in CFG-ALT. The cause was the testbench: it changed `scan_mode` at the rising edge of `clk_dm`, so the two gate comparators could sample different values and the alarm was set; the RTL before DEC-040 failed in the same way. Since 2026-12-30 TC09 changes `scan_mode` at the falling edge, and all 434 runs pass. The declarations of `inj_*` and `test_name` were moved before their first use, so Verilator 5.055 needs no `-Wno-USEBEFOREDECL`.

### 10.2 Failing tests

| Test | First failure line (`run.log:line`) | Checker | Triage status |
|---|---|---|---|
| SYS03W (`system/`) | `system/runs/SYS03W/sim.log:8` | debugger check "hart 1 halts on the load trigger" | Known: CPU defect BUG-014 (fix tested on 2026-12-25 in an isolated CPU copy, Appendix F; in VLSIT_RISCV_CPU `main` since 2026-12-26, c86ee47; SYS03W still fails on the execute trigger); no other failure in the final runs. Failures seen during bring-up are BUG-001..BUG-013 and BUG-015 |

---

## 11. Coverage and assertion status

| Kind | Status | Evidence |
|---|---|---|
| Code coverage | Line coverage 99.07 % (1177 of 1188 points, DEC-031, DEC-032, DEC-034 RTL) merged over four configurations, target 99 % (designer, 2026-12-15) met; the 11 lines not hit are unreachable `default` branches (Appendix D); baseline 2026-12-14 was 97.8 % | Appendix D, `sim/coverage_merged.info` |
| Functional coverage | Not implemented | no output exists |
| Assertions | 94 bound and active (J22, D22, S22, A20, M8); every required assertion fired in every ALL run, lowest count 1 in CFG-BASE; the 22 SBA assertions are not required in CFG-MIN (21 have 0 hits there) | `sim/{cfg}_syn_ALL_s1/sim.log`, lines `ASSERT` |
| Requirement coverage | Counted by hand from section 2.6: requirements with a passing check except those listed under section 2.6 | this document |

---

## 12. Known gaps and inconsistencies

### 12.1 Inconsistencies between files

1. Closed 2026-12-15: WF-019 caption reworded to "the first R beat is valid in the second cycle after the AR handshake (one idle cycle)" (BUG-003).
2. The specification TEST rows (TOP section 16) name TEST-001 to TEST-037; this testbench merges them into TC01-TC17 (section 2.6; TC16 and TC17 are the regression tests of BUG-019 to BUG-023) and does not implement TEST-003 all addresses and TEST-034. TEST-036 and TEST-037 are TC09, TC19, TC20 and TC32.
3. Hart event latency: WF-005 and WF-006 were redrawn on 2026-12-15 with the DEC-027 latency (2 cycles from the beat) and TBD-006 is closed. The drawings WF-007 and WF-008 still show 1 cycle; they were outside TBD-006 and are not changed.
4. WF-020 was redrawn from the simulation on 2026-12-15 (TBD-006). WF-023 (`o_int_rvdbg` falls 1 cycle after PREADY, drawn 2) and WF-029 (GO 2 cycles after the request word, drawn in the same cycle) differ from the simulation; the simulation follows the operation text - Appendix E.
5. WF-016 caption says `havereset` 2 cycles after the input; the 2-flop synchronizer plus a register gives 2 to 3 - Appendix E.
6. OP-020 says the timeouts fire after "exactly" N cycles; the SBA timeout fires at N + 1 and the command timeout at N (drawings and RTL agree with each other) - Appendix E.
7. Eleven simulated windows (WF-001, -009, -010, -012, -013, -014, -017, -021, -027, -030, -031) stop early or show another scenario than the drawing (testbench window, not RTL): listed as G10.

### 12.2 Gaps of the method

| # | Gap | Effect |
|---|---|---|
| G1 | Real CPU in the loop since 2026-12-15 (Appendix F) and real OpenOCD 0.12.0 since 2026-12-27 and GDB 18.1 since 2026-12-30 (Appendix G: OCD01 to OCD10 and GDB01 to GDB05 with two CVA6 harts). TEST-034 stays open in part: no SBA, no 64-bit or 4-hart configuration, no `gdbserver.py` suite, no real probe | These parts are unproven with a real debugger. Hardware breakpoints and watchpoints work with the CPU changes of BUG-043 and BUG-044, which are in the RV32 profile of the CPU repository since 2026-12-30 (TBD-005 closed) |
| G2 | Closed in part on 2026-12-15 by TC14 and TC15: five clock ratios (1-16) and 6 random resets per run; reset phases and ratios in between are sampled, not swept | A crossing defect that needs one exact reset phase can still go undetected |
| G3 | Hardened gate: closed in part on 2026-12-24 by TC32 (all enable, authentication and illegal lock codes, faults on both gate registers and the alarm register). Faults last 3 cycles; one-cycle glitches at a chosen time and two faults at once are not modelled | A fault outside the forced cases can go undetected |
| G4 | No self-test of the hart model | A model defect could hide a DUT defect of the same kind |
| G5 | No functional coverage | Rare orderings are not measured |
| G6 | No formal verification | Corner cases of the FSMs are not proven |
| G7 | No netlist simulation | Synthesis/simulation mismatches are not seen |
| G8 | Two-state simulation | X-propagation from uninitialized registers is not seen |
| G10 | Waveform windows of fixed length, armed on a different scenario than the drawing for eleven WF IDs | Those drawings are compared only in part (R-033) |
| G9 | TEST-003 (every DMI address), TEST-019 (all burst lengths and sizes, simultaneous AR/AW), TEST-028 (every byte offset) only sampled | Address-decode and lane defects at untested values can go undetected |

---

## 13. Risks, open questions and recommendations

| Item | Risk, question or recommendation | Options | Owner |
|---|---|---|---|
| R1 | BUG-001 and BUG-002 were fixed before the engineer's decision; confirmed Fix RTL on 2026-12-15 and committed (c72275b) | Done: the Resolution rows of `bug_report.md` name the commit and the run logs; both bugs closed on 2026-12-15 (7f92630) | Designer |
| R2 | Line coverage 99.07 %, target 99 % met; branch, toggle and functional coverage not measured | Decide whether branch or toggle coverage is needed | Designer |
| R3 | Gap G3 covers security requirements (G2 closed in part by TC14, TC15) | Closed by TC20 and TC32; two faults at once are outside the fault model | Verification |
| R4 | The DEC-031 RTL change (CLK-DM depth), TC14/TC15 and the specification updates of 2026-12-15 were not committed when this item was written | Done: committed on 2026-12-15 (3ce6ee9, 4f5a5fe) | Designer |
| R5 | Interoperability with a real debugger (G1) | Stage 1 done on 2026-12-27, stage 2 (GDB) on 2026-12-30 (Appendix G). Next: SBA and the 64-bit configuration | Verification |
| R6 | Load-address watchpoints hang the CVA6 hart when the load is not in scoreboard entry 0 (BUG-014, CPU repository) | Load unit fix merged in VLSIT_RISCV_CPU on 2026-12-26 (c86ee47). SYS04 and SYS03W pass with `Sdtrig` = 1 (2026-12-30, G.12). The same kind of defect for stores is BUG-043. Closed 2026-12-30: the CPU repository contains the changes (TBD-005) | CPU designer |

Recommendations are ordered by the risk they remove.

---

## 14. Approval

| Issue | Version | Reviewer (name, role) | Date | Disposition | Comments |
|---|---|---|---|---|---|
| as-built | 0.4 | Nguyen Quan, designer | 2026-12-30 | Approved | Decision given in chat, recorded by the author. The approval covers the document as it was on that day; the open items of sections 12 and 13 stay open |

---

## Appendix A - Reproduction

```powershell
cd 030_RISCV_Debug/verification
python scripts/run_sim.py build base
python scripts/run_sim.py build alt
python scripts/run_sim.py build rv32
python scripts/run_sim.py build min
python scripts/run_sim.py build base --branch meta
python scripts/run_sim.py build alt --branch meta
python scripts/run_sim.py regress --configs base,alt,rv32,min --meta base,alt --seeds 1,2,3 --jobs 4
python scripts/run_sim.py faults --jobs 3
python scripts/run_sim.py run base TC02 --wave
python scripts/wf_extract.py sim/base_syn_TC02_s1 --out waveforms_sim
python {vlsit-rtl-generator}/scripts/vlsit_sim_evidence.py check ../spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md waveforms_sim --logs sim
```

## Appendix B - Regression runs

Every run of the final regression of 2026-12-15 (`python scripts/run_sim.py regress --configs base,alt,rv32,min --meta base,alt --seeds 1,2,3 --jobs 4`, final RTL and testbench; rerun on the DEC-034 RTL with TC16 and TC17: 170 of 170 PASS). Each log path is relative to `verification/`. PASS (SKIP) = the testcase is not applicable to the configuration and reports so.

| Config | Branch | Test | Seed | Result | Log |
|---|---|---|---|---|---|
| base | syn | TC01 | 1 | PASS | sim/base_syn_TC01_s1/sim.log |
| base | syn | TC02 | 1 | PASS | sim/base_syn_TC02_s1/sim.log |
| base | syn | TC03 | 1 | PASS | sim/base_syn_TC03_s1/sim.log |
| base | syn | TC04 | 1 | PASS | sim/base_syn_TC04_s1/sim.log |
| base | syn | TC05 | 1 | PASS | sim/base_syn_TC05_s1/sim.log |
| base | syn | TC06 | 1 | PASS | sim/base_syn_TC06_s1/sim.log |
| base | syn | TC07 | 1 | PASS | sim/base_syn_TC07_s1/sim.log |
| base | syn | TC08 | 1 | PASS | sim/base_syn_TC08_s1/sim.log |
| base | syn | TC09 | 1 | PASS | sim/base_syn_TC09_s1/sim.log |
| base | syn | TC10 | 1 | PASS | sim/base_syn_TC10_s1/sim.log |
| base | syn | TC11 | 1 | PASS | sim/base_syn_TC11_s1/sim.log |
| base | syn | TC12 | 1 | PASS | sim/base_syn_TC12_s1/sim.log |
| base | syn | TC13 | 1 | PASS | sim/base_syn_TC13_s1/sim.log |
| base | syn | TC14 | 1 | PASS | sim/base_syn_TC14_s1/sim.log |
| base | syn | TC15 | 1 | PASS | sim/base_syn_TC15_s1/sim.log |
| base | syn | TC16 | 1 | PASS | sim/base_syn_TC16_s1/sim.log |
| base | syn | TC17 | 1 | PASS | sim/base_syn_TC17_s1/sim.log |
| alt | syn | TC01 | 1 | PASS | sim/alt_syn_TC01_s1/sim.log |
| alt | syn | TC02 | 1 | PASS | sim/alt_syn_TC02_s1/sim.log |
| alt | syn | TC03 | 1 | PASS | sim/alt_syn_TC03_s1/sim.log |
| alt | syn | TC04 | 1 | PASS | sim/alt_syn_TC04_s1/sim.log |
| alt | syn | TC05 | 1 | PASS | sim/alt_syn_TC05_s1/sim.log |
| alt | syn | TC06 | 1 | PASS | sim/alt_syn_TC06_s1/sim.log |
| alt | syn | TC07 | 1 | PASS | sim/alt_syn_TC07_s1/sim.log |
| alt | syn | TC08 | 1 | PASS | sim/alt_syn_TC08_s1/sim.log |
| alt | syn | TC09 | 1 | PASS | sim/alt_syn_TC09_s1/sim.log |
| alt | syn | TC10 | 1 | PASS | sim/alt_syn_TC10_s1/sim.log |
| alt | syn | TC11 | 1 | PASS | sim/alt_syn_TC11_s1/sim.log |
| alt | syn | TC12 | 1 | PASS | sim/alt_syn_TC12_s1/sim.log |
| alt | syn | TC13 | 1 | PASS | sim/alt_syn_TC13_s1/sim.log |
| alt | syn | TC14 | 1 | PASS | sim/alt_syn_TC14_s1/sim.log |
| alt | syn | TC15 | 1 | PASS | sim/alt_syn_TC15_s1/sim.log |
| alt | syn | TC16 | 1 | PASS | sim/alt_syn_TC16_s1/sim.log |
| alt | syn | TC17 | 1 | PASS | sim/alt_syn_TC17_s1/sim.log |
| rv32 | syn | TC01 | 1 | PASS | sim/rv32_syn_TC01_s1/sim.log |
| rv32 | syn | TC02 | 1 | PASS | sim/rv32_syn_TC02_s1/sim.log |
| rv32 | syn | TC03 | 1 | PASS | sim/rv32_syn_TC03_s1/sim.log |
| rv32 | syn | TC04 | 1 | PASS | sim/rv32_syn_TC04_s1/sim.log |
| rv32 | syn | TC05 | 1 | PASS | sim/rv32_syn_TC05_s1/sim.log |
| rv32 | syn | TC06 | 1 | PASS | sim/rv32_syn_TC06_s1/sim.log |
| rv32 | syn | TC07 | 1 | PASS | sim/rv32_syn_TC07_s1/sim.log |
| rv32 | syn | TC08 | 1 | PASS | sim/rv32_syn_TC08_s1/sim.log |
| rv32 | syn | TC09 | 1 | PASS | sim/rv32_syn_TC09_s1/sim.log |
| rv32 | syn | TC10 | 1 | PASS | sim/rv32_syn_TC10_s1/sim.log |
| rv32 | syn | TC11 | 1 | PASS | sim/rv32_syn_TC11_s1/sim.log |
| rv32 | syn | TC12 | 1 | PASS | sim/rv32_syn_TC12_s1/sim.log |
| rv32 | syn | TC13 | 1 | PASS | sim/rv32_syn_TC13_s1/sim.log |
| rv32 | syn | TC14 | 1 | PASS | sim/rv32_syn_TC14_s1/sim.log |
| rv32 | syn | TC15 | 1 | PASS | sim/rv32_syn_TC15_s1/sim.log |
| rv32 | syn | TC16 | 1 | PASS | sim/rv32_syn_TC16_s1/sim.log |
| rv32 | syn | TC17 | 1 | PASS | sim/rv32_syn_TC17_s1/sim.log |
| min | syn | TC01 | 1 | PASS | sim/min_syn_TC01_s1/sim.log |
| min | syn | TC02 | 1 | PASS | sim/min_syn_TC02_s1/sim.log |
| min | syn | TC03 | 1 | PASS | sim/min_syn_TC03_s1/sim.log |
| min | syn | TC04 | 1 | PASS | sim/min_syn_TC04_s1/sim.log |
| min | syn | TC05 | 1 | PASS | sim/min_syn_TC05_s1/sim.log |
| min | syn | TC06 | 1 | PASS | sim/min_syn_TC06_s1/sim.log |
| min | syn | TC07 | 1 | PASS | sim/min_syn_TC07_s1/sim.log |
| min | syn | TC08 | 1 | PASS | sim/min_syn_TC08_s1/sim.log |
| min | syn | TC09 | 1 | PASS | sim/min_syn_TC09_s1/sim.log |
| min | syn | TC10 | 1 | PASS | sim/min_syn_TC10_s1/sim.log |
| min | syn | TC11 | 1 | PASS | sim/min_syn_TC11_s1/sim.log |
| min | syn | TC12 | 1 | PASS | sim/min_syn_TC12_s1/sim.log |
| min | syn | TC13 | 1 | PASS | sim/min_syn_TC13_s1/sim.log |
| min | syn | TC14 | 1 | PASS | sim/min_syn_TC14_s1/sim.log |
| min | syn | TC15 | 1 | PASS | sim/min_syn_TC15_s1/sim.log |
| min | syn | TC16 | 1 | PASS | sim/min_syn_TC16_s1/sim.log |
| min | syn | TC17 | 1 | PASS | sim/min_syn_TC17_s1/sim.log |
| base | meta | TC01 | 1 | PASS | sim/base_meta_TC01_s1/sim.log |
| base | meta | TC02 | 1 | PASS | sim/base_meta_TC02_s1/sim.log |
| base | meta | TC03 | 1 | PASS | sim/base_meta_TC03_s1/sim.log |
| base | meta | TC04 | 1 | PASS | sim/base_meta_TC04_s1/sim.log |
| base | meta | TC05 | 1 | PASS | sim/base_meta_TC05_s1/sim.log |
| base | meta | TC06 | 1 | PASS | sim/base_meta_TC06_s1/sim.log |
| base | meta | TC07 | 1 | PASS | sim/base_meta_TC07_s1/sim.log |
| base | meta | TC08 | 1 | PASS | sim/base_meta_TC08_s1/sim.log |
| base | meta | TC09 | 1 | PASS | sim/base_meta_TC09_s1/sim.log |
| base | meta | TC10 | 1 | PASS | sim/base_meta_TC10_s1/sim.log |
| base | meta | TC11 | 1 | PASS | sim/base_meta_TC11_s1/sim.log |
| base | meta | TC12 | 1 | PASS | sim/base_meta_TC12_s1/sim.log |
| base | meta | TC13 | 1 | PASS | sim/base_meta_TC13_s1/sim.log |
| base | meta | TC14 | 1 | PASS | sim/base_meta_TC14_s1/sim.log |
| base | meta | TC15 | 1 | PASS | sim/base_meta_TC15_s1/sim.log |
| base | meta | TC16 | 1 | PASS | sim/base_meta_TC16_s1/sim.log |
| base | meta | TC17 | 1 | PASS | sim/base_meta_TC17_s1/sim.log |
| base | meta | TC01 | 2 | PASS | sim/base_meta_TC01_s2/sim.log |
| base | meta | TC02 | 2 | PASS | sim/base_meta_TC02_s2/sim.log |
| base | meta | TC03 | 2 | PASS | sim/base_meta_TC03_s2/sim.log |
| base | meta | TC04 | 2 | PASS | sim/base_meta_TC04_s2/sim.log |
| base | meta | TC05 | 2 | PASS | sim/base_meta_TC05_s2/sim.log |
| base | meta | TC06 | 2 | PASS | sim/base_meta_TC06_s2/sim.log |
| base | meta | TC07 | 2 | PASS | sim/base_meta_TC07_s2/sim.log |
| base | meta | TC08 | 2 | PASS | sim/base_meta_TC08_s2/sim.log |
| base | meta | TC09 | 2 | PASS | sim/base_meta_TC09_s2/sim.log |
| base | meta | TC10 | 2 | PASS | sim/base_meta_TC10_s2/sim.log |
| base | meta | TC11 | 2 | PASS | sim/base_meta_TC11_s2/sim.log |
| base | meta | TC12 | 2 | PASS | sim/base_meta_TC12_s2/sim.log |
| base | meta | TC13 | 2 | PASS | sim/base_meta_TC13_s2/sim.log |
| base | meta | TC14 | 2 | PASS | sim/base_meta_TC14_s2/sim.log |
| base | meta | TC15 | 2 | PASS | sim/base_meta_TC15_s2/sim.log |
| base | meta | TC16 | 2 | PASS | sim/base_meta_TC16_s2/sim.log |
| base | meta | TC17 | 2 | PASS | sim/base_meta_TC17_s2/sim.log |
| base | meta | TC01 | 3 | PASS | sim/base_meta_TC01_s3/sim.log |
| base | meta | TC02 | 3 | PASS | sim/base_meta_TC02_s3/sim.log |
| base | meta | TC03 | 3 | PASS | sim/base_meta_TC03_s3/sim.log |
| base | meta | TC04 | 3 | PASS | sim/base_meta_TC04_s3/sim.log |
| base | meta | TC05 | 3 | PASS | sim/base_meta_TC05_s3/sim.log |
| base | meta | TC06 | 3 | PASS | sim/base_meta_TC06_s3/sim.log |
| base | meta | TC07 | 3 | PASS | sim/base_meta_TC07_s3/sim.log |
| base | meta | TC08 | 3 | PASS | sim/base_meta_TC08_s3/sim.log |
| base | meta | TC09 | 3 | PASS | sim/base_meta_TC09_s3/sim.log |
| base | meta | TC10 | 3 | PASS | sim/base_meta_TC10_s3/sim.log |
| base | meta | TC11 | 3 | PASS | sim/base_meta_TC11_s3/sim.log |
| base | meta | TC12 | 3 | PASS | sim/base_meta_TC12_s3/sim.log |
| base | meta | TC13 | 3 | PASS | sim/base_meta_TC13_s3/sim.log |
| base | meta | TC14 | 3 | PASS | sim/base_meta_TC14_s3/sim.log |
| base | meta | TC15 | 3 | PASS | sim/base_meta_TC15_s3/sim.log |
| base | meta | TC16 | 3 | PASS | sim/base_meta_TC16_s3/sim.log |
| base | meta | TC17 | 3 | PASS | sim/base_meta_TC17_s3/sim.log |
| alt | meta | TC01 | 1 | PASS | sim/alt_meta_TC01_s1/sim.log |
| alt | meta | TC02 | 1 | PASS | sim/alt_meta_TC02_s1/sim.log |
| alt | meta | TC03 | 1 | PASS | sim/alt_meta_TC03_s1/sim.log |
| alt | meta | TC04 | 1 | PASS | sim/alt_meta_TC04_s1/sim.log |
| alt | meta | TC05 | 1 | PASS | sim/alt_meta_TC05_s1/sim.log |
| alt | meta | TC06 | 1 | PASS | sim/alt_meta_TC06_s1/sim.log |
| alt | meta | TC07 | 1 | PASS | sim/alt_meta_TC07_s1/sim.log |
| alt | meta | TC08 | 1 | PASS | sim/alt_meta_TC08_s1/sim.log |
| alt | meta | TC09 | 1 | PASS | sim/alt_meta_TC09_s1/sim.log |
| alt | meta | TC10 | 1 | PASS | sim/alt_meta_TC10_s1/sim.log |
| alt | meta | TC11 | 1 | PASS | sim/alt_meta_TC11_s1/sim.log |
| alt | meta | TC12 | 1 | PASS | sim/alt_meta_TC12_s1/sim.log |
| alt | meta | TC13 | 1 | PASS | sim/alt_meta_TC13_s1/sim.log |
| alt | meta | TC14 | 1 | PASS | sim/alt_meta_TC14_s1/sim.log |
| alt | meta | TC15 | 1 | PASS | sim/alt_meta_TC15_s1/sim.log |
| alt | meta | TC16 | 1 | PASS | sim/alt_meta_TC16_s1/sim.log |
| alt | meta | TC17 | 1 | PASS | sim/alt_meta_TC17_s1/sim.log |
| alt | meta | TC01 | 2 | PASS | sim/alt_meta_TC01_s2/sim.log |
| alt | meta | TC02 | 2 | PASS | sim/alt_meta_TC02_s2/sim.log |
| alt | meta | TC03 | 2 | PASS | sim/alt_meta_TC03_s2/sim.log |
| alt | meta | TC04 | 2 | PASS | sim/alt_meta_TC04_s2/sim.log |
| alt | meta | TC05 | 2 | PASS | sim/alt_meta_TC05_s2/sim.log |
| alt | meta | TC06 | 2 | PASS | sim/alt_meta_TC06_s2/sim.log |
| alt | meta | TC07 | 2 | PASS | sim/alt_meta_TC07_s2/sim.log |
| alt | meta | TC08 | 2 | PASS | sim/alt_meta_TC08_s2/sim.log |
| alt | meta | TC09 | 2 | PASS | sim/alt_meta_TC09_s2/sim.log |
| alt | meta | TC10 | 2 | PASS | sim/alt_meta_TC10_s2/sim.log |
| alt | meta | TC11 | 2 | PASS | sim/alt_meta_TC11_s2/sim.log |
| alt | meta | TC12 | 2 | PASS | sim/alt_meta_TC12_s2/sim.log |
| alt | meta | TC13 | 2 | PASS | sim/alt_meta_TC13_s2/sim.log |
| alt | meta | TC14 | 2 | PASS | sim/alt_meta_TC14_s2/sim.log |
| alt | meta | TC15 | 2 | PASS | sim/alt_meta_TC15_s2/sim.log |
| alt | meta | TC16 | 2 | PASS | sim/alt_meta_TC16_s2/sim.log |
| alt | meta | TC17 | 2 | PASS | sim/alt_meta_TC17_s2/sim.log |
| alt | meta | TC01 | 3 | PASS | sim/alt_meta_TC01_s3/sim.log |
| alt | meta | TC02 | 3 | PASS | sim/alt_meta_TC02_s3/sim.log |
| alt | meta | TC03 | 3 | PASS | sim/alt_meta_TC03_s3/sim.log |
| alt | meta | TC04 | 3 | PASS | sim/alt_meta_TC04_s3/sim.log |
| alt | meta | TC05 | 3 | PASS | sim/alt_meta_TC05_s3/sim.log |
| alt | meta | TC06 | 3 | PASS | sim/alt_meta_TC06_s3/sim.log |
| alt | meta | TC07 | 3 | PASS | sim/alt_meta_TC07_s3/sim.log |
| alt | meta | TC08 | 3 | PASS | sim/alt_meta_TC08_s3/sim.log |
| alt | meta | TC09 | 3 | PASS | sim/alt_meta_TC09_s3/sim.log |
| alt | meta | TC10 | 3 | PASS | sim/alt_meta_TC10_s3/sim.log |
| alt | meta | TC11 | 3 | PASS | sim/alt_meta_TC11_s3/sim.log |
| alt | meta | TC12 | 3 | PASS | sim/alt_meta_TC12_s3/sim.log |
| alt | meta | TC13 | 3 | PASS | sim/alt_meta_TC13_s3/sim.log |
| alt | meta | TC14 | 3 | PASS | sim/alt_meta_TC14_s3/sim.log |
| alt | meta | TC15 | 3 | PASS | sim/alt_meta_TC15_s3/sim.log |
| alt | meta | TC16 | 3 | PASS | sim/alt_meta_TC16_s3/sim.log |
| alt | meta | TC17 | 3 | PASS | sim/alt_meta_TC17_s3/sim.log |

Clock-ratio runs (`python scripts/run_sim.py ratios --configs base`, 2026-12-15): TC14 and TC15 at `+DMRATIO` = 1, 2, 4, 8, 16, 10 of 10 PASS; logs `sim/base_syn_TC14_r{n}/sim.log`, `sim/base_syn_TC15_r{n}/sim.log`. TC14 counted 1 busy answer at ratios 1 and 2 (recovered) and none at 4, 8 and 16.

## Appendix C - Negative runs (R-096)

One deliberate RTL fault for each of TC01 to TC15, built with `-DTB_FAULT=n` (`python scripts/run_sim.py faults`). Last run 2026-12-24 with Verilator 5.054 on RTL and testbench of commit 1072aa6 (DEC-037, TC25 to TC31 added), after the testbench change: 15 of 15 detected. The same builds and tests were driven by a parallel script that calls a fault DETECTED only when the injection line, a failing check or assertion and `RESULT: FAIL` are all in the log, so that a crash or a time-out does not count; none occurred. The logs of this run are not kept in the repository. The run of 2026-12-15 (DEC-031 RTL) also detected 15 of 15.

TC16 to TC32 have no `TB_FAULT` build. TC32, and the parts of TC15 and TC18 added on 2026-12-24, are qualified by the changed RTL copies in the table below. TC16 to TC24 and TC26 to TC30 are qualified by the failing run on the RTL before the fix (section 9).

Regression on the changes of DEC-038 (TC32 added, TC15 and TC18 extended, M8 without the nop allowance), 2026-12-24: 599 of 599 runs pass with 0 assertion failures (the 10 builds of the 2026-12-23 regression, Verilator 5.054).

Regression on the change of DEC-039 (Access Memory post-increment, TC12 extended), and on the testbench fix of BUG-040, 2026-12-25: 609 of 609 runs pass with 0 assertion failures (the 10 builds of the 2026-12-23 regression, Verilator 5.054; new: the ALL run on both metastability builds with seeds 1 to 3 and on the wrapper builds with seed 2). TC12 now has 108 checks in CFG-ALT and 55 in CFG-RV32.

Regression on the `-fno-gate` build option (BUG-011), 2026-12-25 to 2026-12-26: 609 of 609 runs pass with 0 assertion failures (the 10 builds of the 2026-12-23 regression, all built again, Verilator 5.054; same run list as the previous regression, RTL and testcases unchanged). It ran in two parts because it was paused after five builds; all runs of the interrupted sixth build were repeated.

Changed RTL copies, CFG-ALT synthesis branch, seed 1, last run 2026-12-25 after the fix of BUG-040 (logs in `verification/sim/negative_batch3`; the same build without a fault passes all four tests):

| Fault | Change | Test | First failing check |
|---|---|---|---|
| 1 | Both gate comparators ignore bit 0 of the enable code | TC32 | Enable code 1011: gate state |
| 2 | The authentication decode ignores bit 0 of `i_auth_ok` | TC32 | `i_auth_ok` code 1011: not authenticated |
| 3 | No lock code check | TC32 | Illegal lock code 0001: alarm set |
| 4 | The alarm register does not close the gate | TC32 | Fault on `reg_gate_n`: alarm set, gate closed |
| 5 | TRST* also resets the DMI state (the state before BUG-026) | TC15, TC18 | M8: only op 1 and 2 reach the DM |
| 6 | The last level of the Access Memory prefix incrementer is missing (DP-014) | TC12 | Post-increment of 7FFFFFFFFFFFFFFE, size 0 |

| Fault | Testcase | Configuration | First failing check or assertion | Failures | Result |
|---|---|---|---|---|---|
| 1 | TC01 | CFG-BASE | assertion J3: TDO_OE is 1 in a shift state | 4 | DETECTED |
| 2 | TC02 | CFG-BASE | check: hart 0 allresumeack | 6 | DETECTED |
| 3 | TC03 | CFG-BASE | check: read back s0 through the command words | 4 | DETECTED |
| 4 | TC04 | CFG-BASE | check: aarsize 4 unsupported: cmderr 2 | 3 | DETECTED |
| 5 | TC05 | CFG-BASE | check: autoexecprogbuf runs the command again: x5 = 13 | 1 | DETECTED |
| 6 | TC06 | CFG-BASE | assertion S16: AWADDR aligned to the size | 6 | DETECTED |
| 7 | TC07 | CFG-BASE | check: hart 2 halted by the group | 3 | DETECTED |
| 8 | TC08 | CFG-BASE | check: command timeout after custom0 cycles: cmderr 3 | 1 | DETECTED |
| 9 | TC09 | CFG-BASE | check: authenticated = 0 with the gate closed | 6 | DETECTED |
| 10 | TC10 | CFG-BASE | check: ndmresetpending cleared, allhavereset | 2 | DETECTED |
| 11 | TC11 | CFG-BASE | check: ROM words 0, 3, 7 (DEC-024) | 2 | DETECTED |
| 12 | TC12 | CFG-ALT | check: post-increment by 4 | 3 | DETECTED |
| 13 | TC13 | CFG-ALT | check: fail_cnt = 1 after a wrong key | 4 | DETECTED |
| 14 | TC14 | CFG-BASE | check: every data and program-buffer word reads back what was written | 1 | DETECTED |
| 15 | TC15 | CFG-BASE | check: round 0: 4 bus writes, no value twice or out of order | 20 | DETECTED |

| Fault | Forced signal (`tb/tb_rvdbg_top.sv`, `TB_FAULT`) |
|---|---|
| 1 | DTM `tdo_oe` |
| 2 | `reg_flag_resume` |
| 3 | `reg_data[0][0]` |
| 4 | `w_cmd_unsup` |
| 5 | `reg_auto_pb` |
| 6 | `o_sba_size` |
| 7 | `w_grp_set` |
| 8 | `reg_to_en` |
| 9 | `u_sec.o_sec_gate` |
| 10 | `reg_havereset` |
| 11 | debug memory `w_addr_nxt` |
| 12 | `w_aam_inc` = 0 (replaces a forced command word that TC12 missed) |
| 13 | `o_auth_wr_valid` |
| 14 | `reg_progbuf[0][31]` = 0 |
| 15 | `gen_sba.w_sb_addr_inc` = `reg_sbaddr` + 8 (auto-increment by twice the 32-bit size) |

## Appendix D - Line coverage

Verilator `--coverage-line` (build 5.050), merged on 2026-12-15 over the ALL runs of CFG-BASE, CFG-ALT, CFG-RV32 and CFG-MIN on the DEC-031, DEC-032, DEC-034 RTL (seed 1, synthesis branch, TC01-TC17; `sim/{cfg}_syn_ALL_s1_cov/`). Data: `sim/coverage_merged.dat`, `sim/coverage_merged.info`; the table counts the RTL files only (the testbench files are in the same `.info`). The msys64 `verilator_coverage` wrapper needs the Perl module Pod::Usage, which is not installed, so the merge ran the OSS CAD Suite binary `verilator_coverage_bin.exe` directly (it reads the same `.dat` format). Baseline 2026-12-14: 97.8 % (1152 of 1178). Target set by the designer on 2026-12-15: 99 % line (R-047).

```powershell
verilator_coverage_bin --write sim/coverage_merged.dat sim/base_syn_ALL_s1_cov/coverage.dat sim/alt_syn_ALL_s1_cov/coverage.dat sim/rv32_syn_ALL_s1_cov/coverage.dat sim/min_syn_ALL_s1_cov/coverage.dat
verilator_coverage_bin --write-info sim/coverage_merged.info sim/coverage_merged.dat
```

| File | Line points | Hit | Coverage | Lines not hit |
|---|---|---|---|---|
| `VLSIT_CELL_MUX2.sv` | 1 | 1 | 100.0 % | - |
| `VLSIT_CELL_SYNC_2FF_RN.sv` | 4 | 4 | 100.0 % | - |
| `m_vlsit_ahs2_dst.sv` | 7 | 7 | 100.0 % | - |
| `m_vlsit_ahs2_src.sv` | 8 | 8 | 100.0 % | - |
| `m_vlsit_csr_rvdbg.sv` | 150 | 150 | 100.0 % | - |
| `m_rvdbg_dm_ctrl.sv` | 549 | 546 | 99.5 % | 884, 943, 944 |
| `m_rvdbg_dm_mem.sv` | 171 | 169 | 98.8 % | 264, 265 |
| `m_rvdbg_dtm.sv` | 148 | 144 | 97.3 % | 164, 165, 292, 293 |
| `m_rvdbg_sba.sv` | 99 | 97 | 98.0 % | 214, 215 |
| `m_rvdbg_sec.sv` | 51 | 51 | 100.0 % | - |
| **Total** | 1188 | 1177 | **99.07 %** | |

#### Lines added to the hit set on 2026-12-15

Line numbers of the RTL before DEC-031 (the DEC-031 edits move `m_rvdbg_dm_ctrl.sv` lines after 760 by about 7 and `m_rvdbg_sba.sv` lines after 150 by 2). Every new or changed DEC-031 line (SBA prefix incrementer, timeout flag, halt-group register) is hit: none is in the not-hit list.

| Lines | Code | Test added |
|---|---|---|
| `m_rvdbg_dtm.sv` 144-145, 158-161 | Pause-DR, Pause-IR and Exit2 | TC01 walks Pause-IR / Pause-DR / Exit2 and reads IDCODE in two 16-bit halves |
| `m_rvdbg_sba.sv` 183-184, 195-196 | Timeout while ARREADY / AWREADY are held low, drain | TC06: `sba_addr_hold` = 300 cycles in region 0xC, read and write |
| `m_rvdbg_sba.sv` 204 | Timeout while BVALID is held low (WR_RESP to DRAIN) | TC06: write to 0xD000_0010 with `sba_hang_cycles` = 300 and `custom1` = 60 |
| `m_rvdbg_dm_ctrl.sv` 1054 | `aampostincrement` address write-back, XLEN 32 | CFG-RV32 now has `PARA_ABS_MEM_EN` = 1, TC12 runs there |
| `m_rvdbg_dm_ctrl.sv` 1261 | Upper `sbdata1` word of a 64-bit SBA read | TC06: 64-bit SBA read at 0x8000_3000 |
| `m_rvdbg_dm_mem.sv` 445 | Program-buffer pad word | TC11 reads 0x380 (IMPEBREAK only when PB = 16) and 0x340 + 4 x PB |
| `m_rvdbg_sec.sv` 214 | Gate alarm on disagreeing duplicated gate or illegal lock code | TC09 (HARD = 1): `inj_gate` / `inj_lock` force the registers for 3 cycles (TEST-037) |

#### The 11 lines not hit

| Lines | Code | Why not hit |
|---|---|---|
| `m_rvdbg_dtm.sv` 164-165, 292-293; `m_rvdbg_sba.sv` 212-213; `m_rvdbg_dm_mem.sv` 264-265; `m_rvdbg_dm_ctrl.sv` 912-913 | `default` branches of complete `case` statements | Unreachable by design (safe-state recovery of an illegal state encoding); reachable only with a forced state |
| `m_rvdbg_dm_ctrl.sv` 853 | Default of the AAM load-size selection | Unreachable for legal sizes: `aamsize` > 3 is rejected before this point |

No line is excluded; the 11 lines are listed, not waived.

## Appendix E - Waveform comparison (R-033)

Simulated windows are in `waveforms_sim/` (`.vcd`, WaveJSON `.json`, `.svg`); the comparison was made by an AI agent on 2026-12-14 and is not yet reviewed by an engineer. Appendix E keeps only the index table that `vlsit_sim_evidence.py check` reads.

| WF-ID | Specification figure | Simulated file | Result | Note |
|---|---|---|---|---|
| WF-001 | [wf_001_tap_idcode.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_001_tap_idcode.svg) | [wf_001_tap_idcode.svg](waveforms_sim/wf_001_tap_idcode.svg) ([.vcd](waveforms_sim/wf_001_tap_idcode.vcd)) | DIFFERENT | `i_rst_n_tck` is low at spec col 0 but stays 1 in the whole sim window: the TAP reaches Test-Logic-Reset through TMS = 1 (sim cols 0-5, state F at col 3). After that, TMS 0-1-0-0, `o_jtag_tdo_oe` = 1 in Shift-DR (sim col 10, spec col 5) and 32 bits of IDCODE 0x1234_5A1F LSB first (bit 0 = 1) match the drawing. |
| WF-002 | [wf_002_dmi_write.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_002_dmi_write.svg) | [wf_002_dmi_write.svg](waveforms_sim/wf_002_dmi_write.svg) ([.vcd](waveforms_sim/wf_002_dmi_write.vcd)) | MATCH | DM side only: the request word (write `dmcontrol` = 1) appears at sim col 1, and the 1-cycle access/response pulse `w_dmi_resp_req` with `reg_dmactive` = 1 comes at col 2. In the drawing, the access comes 1 cycle after the request data (spec cols 19, 20). The TCK side (TAP, toggles, `dmi` capture) is not dumped and was not judged. |
| WF-003 | [wf_003_dmi_read.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_003_dmi_read.svg) | [wf_003_dmi_read.svg](waveforms_sim/wf_003_dmi_read.svg) ([.vcd](waveforms_sim/wf_003_dmi_read.vcd)) | MATCH | The read of `dmstatus` at sim col 1 returns its data with the response at col 2 (data 0x0040_0CA3: version 3, impebreak, op 0). The drawing registers the read data with the response 1 cycle after the request (spec cols 19-21). The TCK-side capture was not dumped. |
| WF-004 | [wf_004_dmi_busy.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_004_dmi_busy.svg) | [wf_004_dmi_busy.svg](waveforms_sim/wf_004_dmi_busy.svg) ([.vcd](waveforms_sim/wf_004_dmi_busy.vcd)) | MATCH | A nop scan while busy leaves `dmistat` = 0 (sim cols 55-99), and the op 2 scan sets `dmistat` = 3 at its Update-DR (sim col 212; spec Update-DR col 5, set col 6). `dtmcs.dmireset` clears it at sim col 325 (spec col 10). The sim shows the falling-edge update in the Update-DR column, and the drawing shows it 1 column later. This is the sampling convention, and the order is the same. |
| WF-005 | [wf_005_halt.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_005_halt.svg) | [wf_005_halt.svg](waveforms_sim/wf_005_halt.svg) ([.vcd](waveforms_sim/wf_005_halt.vcd)) | DIFFERENT | `haltreq` (sim col 2) to `o_ctrl_hart_debug_req` (col 3) is 1 cycle, as drawn. The HALTED W handshake is at sim col 66 and `reg_halted` rises at col 68 (2 cycles); the drawing shows the W beat at col 9 and `halted[0]` at col 10 (1 cycle). |
| WF-006 | [wf_006_resume.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_006_resume.svg) | [wf_006_resume.svg](waveforms_sim/wf_006_resume.svg) ([.vcd](waveforms_sim/wf_006_resume.vcd)) | DIFFERENT | FLAGS read (0x400, rdata 0x2 at sim col 16), RESUMING AW 0x108 (col 44), then `halted` 0, `resumeack` 1 and `flag_resume` 0 together (col 48). This is the drawn order, but the event comes 2 cycles after the beat (`o_mem_resuming` at col 47); the drawing shows 1 (W beat col 11, state col 12). `resumeack` is already 0 at sim col 0, so the 1-to-0 change drawn at spec col 2 is not visible. |
| WF-007 | [wf_007_abs_read.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_007_abs_read.svg) | [wf_007_abs_read.svg](waveforms_sim/wf_007_abs_read.svg) ([.vcd](waveforms_sim/wf_007_abs_read.vcd)) | DIFFERENT | `command` (sim col 1) to GO and `busy` (col 2) is the same as the drawing (cols 1-2). The GOING event `o_mem_going` (col 60) moves the FSM to EXEC at col 61, 2 cycles after the beat; the drawing shows W col 7 and EXEC col 8. The 120-cycle window ends with FSM = EXEC and `busy` = 1, so the drawn DATA store, HALTED write and end of `busy` (spec cols 12-17) are missing. |
| WF-008 | [wf_008_abs_exception.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_008_abs_exception.svg) | [wf_008_abs_exception.svg](waveforms_sim/wf_008_abs_exception.svg) ([.vcd](waveforms_sim/wf_008_abs_exception.vcd)) | DIFFERENT | `cmderr` = 3, `busy` = 0 and FSM IDLE (sim col 119) come 1 cycle after `o_mem_exception` (col 118), so 2 cycles after the EXCEPTION beat. The drawing shows the W beat at col 8 and `cmderr` at col 9. The window ends at col 119, before the later HALTED write that the drawing shows (spec col 12). |
| WF-009 | [wf_009_cmderr.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_009_cmderr.svg) | [wf_009_cmderr.svg](waveforms_sim/wf_009_cmderr.svg) ([.vcd](waveforms_sim/wf_009_cmderr.vcd)) | DIFFERENT | The `aarsize` = 4 command (sim col 2) gives `cmderr` = 2 one cycle later (col 3), with no GO and no hart activity, as drawn (spec cols 1-2). The 40-cycle window ends there, so the clear, the busy command and `cmderr` = 1 for the `data0` write while busy (spec cols 3-9) are not in the window. |
| WF-010 | [wf_010_postexec_auto.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_010_postexec_auto.svg) | [wf_010_postexec_auto.svg](waveforms_sim/wf_010_postexec_auto.svg) ([.vcd](waveforms_sim/wf_010_postexec_auto.vcd)) | DIFFERENT | The `postexec` command (sim col 1) gives GO at col 2 and EXEC at col 46. The 160-cycle window ends with `busy` = 1, so the end of the command and the `data0` auto-execute restart (spec cols 12-16) are missing. |
| WF-011 | [wf_011_sba_read.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_011_sba_read.svg) | [wf_011_sba_read.svg](waveforms_sim/wf_011_sba_read.svg) ([.vcd](waveforms_sim/wf_011_sba_read.vcd)) | MATCH | `sbaddress0` write (sim col 2) gives `sbbusy` and ARVALID at col 3, ARREADY at col 4, RREADY from the cycle after AR, R at col 5, and `sbbusy` 0 at col 6. The drawing has the same sequence: write col 1, AR cols 2-3, R col 6, `sbbusy` 0 col 7. The testbench used `sbautoincrement` = 0, and `sbaddress0` is not dumped. |
| WF-012 | [wf_012_sba_write_inc.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_012_sba_write_inc.svg) | [wf_012_sba_write_inc.svg](waveforms_sim/wf_012_sba_write_inc.svg) ([.vcd](waveforms_sim/wf_012_sba_write_inc.vcd)) | DIFFERENT | The first `sbdata0` write (sim col 1) drives AW and W together at col 2 to 0x8000_5000. B comes at col 5 and `sbbusy` falls at col 6, as drawn (spec cols 1-6). The 24-cycle window ends before the second write, so the back-to-back AW at the incremented address (spec col 11, 0x1004) is missing. |
| WF-013 | [wf_013_sba_axi_err.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_013_sba_axi_err.svg) | [wf_013_sba_axi_err.svg](waveforms_sim/wf_013_sba_axi_err.svg) ([.vcd](waveforms_sim/wf_013_sba_axi_err.vcd)) | DIFFERENT | In the sim, RRESP = 2 (SLVERR) at col 7 gives `sberror` = 7 at col 8; the drawing has DECERR at col 4 and `sberror` = 2 at col 5. `o_int_rvdbg` stays 0 in the sim; the drawing shows it rising at spec col 7. |
| WF-014 | [wf_014_sba_timeout.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_014_sba_timeout.svg) | [wf_014_sba_timeout.svg](waveforms_sim/wf_014_sba_timeout.svg) ([.vcd](waveforms_sim/wf_014_sba_timeout.vcd)) | DIFFERENT | With `custom1` = 60 and AR at sim col 2, `sberror` = 1 comes at col 63, which is N + 1 after the start. The drawing has the same relation: N = 5, start col 1, error col 7. The late R beat and the end of `sbbusy` in DRAIN (spec cols 12-13) are not in the 100-cycle window, because the memory hangs for 6000 cycles. |
| WF-015 | [wf_015_cmd_timeout.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_015_cmd_timeout.svg) | [wf_015_cmd_timeout.svg](waveforms_sim/wf_015_cmd_timeout.svg) ([.vcd](waveforms_sim/wf_015_cmd_timeout.vcd)) | MATCH | With `custom0` = 300, GO and `busy` start at sim col 2 and the counter goes from 0x12C to 0. At col 302, exactly 300 cycles later, `cmderr` = 3, the GO flag clears, `busy` falls and the FSM goes to IDLE. The drawing shows the same for N = 4 (start col 2, end col 6), and no GOING write. |
| WF-016 | [wf_016_ndmreset_haltreset.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_016_ndmreset_haltreset.svg) | [wf_016_ndmreset_haltreset.svg](waveforms_sim/wf_016_ndmreset_haltreset.svg) ([.vcd](waveforms_sim/wf_016_ndmreset_haltreset.vcd)) | DIFFERENT | `o_ctrl_ndmreset` (sim col 2), the reset-controller inputs (col 3) and `havereset` (col 6) follow the drawn order. But `o_ctrl_hart_debug_req` and `halted` never change in the 120-cycle window, while the drawing shows the halt-on-reset request at spec col 8 and HALTED at col 18. In the sim, `havereset` comes 3 edges after the input, and the drawing shows 2 (spec cols 5 to 7). |
| WF-017 | [wf_017_hartreset.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_017_hartreset.svg) | [wf_017_hartreset.svg](waveforms_sim/wf_017_hartreset.svg) ([.vcd](waveforms_sim/wf_017_hartreset.vcd)) | DIFFERENT | `o_ctrl_hart_rst_req` (sim col 3, hart 1) leads to `i_sts_hart_in_rst` (col 4), as drawn. But `havereset` is already 0xE at col 0 and never changes, while the drawing shows it set at spec col 5 and cleared by `ackhavereset` at col 13. The window also ends before `hartreset` = 0. |
| WF-018 | [wf_018_halt_group.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_018_halt_group.svg) | [wf_018_halt_group.svg](waveforms_sim/wf_018_halt_group.svg) ([.vcd](waveforms_sim/wf_018_halt_group.vcd)) | MATCH | HALTED event of hart 0: `o_mem_halted` at sim col 68 (t0), `halted` at col 69 (t0 + 1). The group request to the other hart and a 1-cycle `o_ctrl_ext_trigger[0]` pulse come at col 70 (t0 + 2), as drawn at spec cols 2, 3 and 4. The group partner is hart 2, not hart 1, and the window ends before that hart halts. |
| WF-019 | [wf_019_dmem_burst.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_019_dmem_burst.svg) | [wf_019_dmem_burst.svg](waveforms_sim/wf_019_dmem_burst.svg) ([.vcd](waveforms_sim/wf_019_dmem_burst.vcd)) | MATCH | AR handshake at edge 1 (0x800), FSM RD at col 1, first RVALID at col 2. That leaves one idle cycle, as drawn (AR col 1, RD col 2, RVALID col 3) and as in BUG-003. RLAST is on the last beat, RRESP is OKAY, and the FSM goes to IDLE after the last handshake (col 14). The testbench used ARLEN = 7 with RREADY backpressure, where the drawing uses ARLEN = 3. |
| WF-020 | [wf_020_dmem_ignored.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_020_dmem_ignored.svg) | [wf_020_dmem_ignored.svg](waveforms_sim/wf_020_dmem_ignored.svg) ([.vcd](waveforms_sim/wf_020_dmem_ignored.vcd)) | DIFFERENT | AW to 0x800 at sim col 1, then WREADY at col 2 (the cycle after AW), BVALID at col 3 with BRESP OKAY, and the FSM back to IDLE at col 4. The drawing has WREADY at col 3, BVALID at col 4 and IDLE at col 6. |
| WF-021 | [wf_021_auth.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_021_auth.svg) | [wf_021_auth.svg](waveforms_sim/wf_021_auth.svg) ([.vcd](waveforms_sim/wf_021_auth.vcd)) | DIFFERENT | The `authdata` write (sim col 2) gives one `o_auth_wr_valid` pulse with the key at col 3, followed by `i_auth_busy` and `i_auth_fail` (col 7), as drawn (spec cols 1, 2, 6). The 40-cycle window ends before the second write, so `i_auth_ok` never rises; the drawing shows it at spec col 14 and `authenticated` at col 15. |
| WF-022 | [wf_022_lock.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_022_lock.svg) | [wf_022_lock.svg](waveforms_sim/wf_022_lock.svg) ([.vcd](waveforms_sim/wf_022_lock.vcd)) | MATCH | The sticky lock latch `u_sec.reg_sw_lock` (sim col 4) closes the gate `reg_gate` 1 cycle later (col 5), with `i_ctrl_debug_en` = 1. The drawing has latch col 3 and gate col 4. The APB transfer, `flag_resume`, `halted` and DMI read data are not dumped. No hart was halted at that point of TC09, so the forced resume was not judged. |
| WF-023 | [wf_023_apb_irq.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_023_apb_irq.svg) | [wf_023_apb_irq.svg](waveforms_sim/wf_023_apb_irq.svg) ([.vcd](waveforms_sim/wf_023_apb_irq.vcd)) | DIFFERENT | APB reads and the write have 1 wait state, and the read of `rvdbg_irq_raw` returns 0x1, as drawn. `o_int_rvdbg` is already 1 at sim col 0, so the drawn rise after `dmactive` (spec col 3) is not in the window. After the write-1-to-clear, `o_int_rvdbg` falls 1 cycle after the PREADY cycle (sim cols 11 to 12); the drawing shows 2 cycles (spec cols 12 to 14). |
| WF-024 | [wf_024_apb_slverr.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_024_apb_slverr.svg) | [wf_024_apb_slverr.svg](waveforms_sim/wf_024_apb_slverr.svg) ([.vcd](waveforms_sim/wf_024_apb_slverr.vcd)) | MATCH | The write to 0x14 with PSTRB = 0x3 gets PREADY and PSLVERR in the first ACCESS cycle (sim col 2), with 0 wait states, as drawn (spec col 2). The window also contains a second transfer (unaligned PADDR 0x6), and PSLVERR stays 1 outside PREADY, where APB ignores it. |
| WF-025 | [wf_025_dtmhardreset.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_025_dtmhardreset.svg) | [wf_025_dtmhardreset.svg](waveforms_sim/wf_025_dtmhardreset.svg) ([.vcd](waveforms_sim/wf_025_dtmhardreset.vcd)) | MATCH | The `dmi` Update-DR (sim col 45) makes a request outstanding. The `dtmcs` scan with `dtmhardreset` comes next (Update-DR col 101). The request stays outstanding (DROP) until the late response is discarded at col 105, and `dmistat` stays 0. The drawing has WAIT, then DROP at the `dtmcs` Update-DR, then IDLE at the late response. Sequence bits, the DROP state and the next request (spec col 44) are not dumped or are outside the window. |
| WF-026 | [wf_026_halt_resume_same.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_026_halt_resume_same.svg) | [wf_026_halt_resume_same.svg](waveforms_sim/wf_026_halt_resume_same.svg) ([.vcd](waveforms_sim/wf_026_halt_resume_same.vcd)) | MATCH | `reg_haltreq` (sim col 2) raises `o_ctrl_hart_debug_req` 1 cycle later (col 3), as drawn at spec col 3. `reg_flag_resume` stays 0 and `resumeack` stays unchanged for the whole window. The sim also shows the later halt completing (col 64), which is beyond the drawing. |
| WF-027 | [wf_027_hart_array.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_027_hart_array.svg) | [wf_027_hart_array.svg](waveforms_sim/wf_027_hart_array.svg) ([.vcd](waveforms_sim/wf_027_hart_array.vcd)) | DIFFERENT | `reg_haltreq` = 0xF at sim col 3 drives `o_ctrl_hart_debug_req` = 0xF at col 4, which matches the drawn mask decode (spec col 5). No hart writes HALTED within the 120-cycle window, so `halted`, `anyhalted`, `allhalted` and the per-hart drop of the request (spec cols 7-11) are missing. The testbench used `hawindow` = 0xF and `hartsel` = 0, where the drawing uses 0b1011 and 2. |
| WF-028 | [wf_028_sba_byte.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_028_sba_byte.svg) | [wf_028_sba_byte.svg](waveforms_sim/wf_028_sba_byte.svg) ([.vcd](waveforms_sim/wf_028_sba_byte.vcd)) | MATCH | `sbaddress0` = 0x8000_1003 (sim col 2) gives ARADDR 0x8000_1003 with ARSIZE = 0 at col 3. R comes at col 6 and `sbbusy` falls at col 7. The drawing has ARSIZE 0 at col 2, R at col 5 and `sbdata0` at col 6. `sbdata0` is not dumped; the testbench check of TC06 (0xCD from lane 3) covers the right alignment. |
| WF-029 | [wf_029_autoexec_data.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_029_autoexec_data.svg) | [wf_029_autoexec_data.svg](waveforms_sim/wf_029_autoexec_data.svg) ([.vcd](waveforms_sim/wf_029_autoexec_data.vcd)) | DIFFERENT | The trigger is a `data0` read (op 1, sim col 2), not a write. GO comes at col 4, 2 cycles after the request; the drawing shows GO in the cycle after the request (spec col 2). The window ends at col 159 with FSM = EXEC, so the end of the command and the second restart (spec cols 8-19) are missing. |
| WF-030 | [wf_030_dmactive_abort.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_030_dmactive_abort.svg) | [wf_030_dmactive_abort.svg](waveforms_sim/wf_030_dmactive_abort.svg) ([.vcd](waveforms_sim/wf_030_dmactive_abort.vcd)) | DIFFERENT | The write `dmactive` = 0 (sim col 2) clears the FSM, `busy`, the GO flag and the counter at col 4, as drawn (request col 2, clear col 4). `o_axi_dmem_rvalid` and `rlast` never change in the sim, while the drawing shows an accepted read beat completing after the soft reset (spec cols 4-6). |
| WF-031 | [wf_031_abs_mem.svg](../spec/VLSIT_RISCV_DEBUG_HDS/figures/wf_031_abs_mem.svg) | [wf_031_abs_mem.svg](waveforms_sim/wf_031_abs_mem.svg) ([.vcd](waveforms_sim/wf_031_abs_mem.vcd)) | DIFFERENT | The command at sim col 1 is an Access Memory write (`cmdtype` 2, `aamsize` 2, `aampostincrement` 1, `write` 1), but the drawing shows a read. GO comes at col 2, and GOING at col 44 gives EXEC at col 45 (2 cycles after the beat, as drawn at spec cols 5 to 7). The 160-cycle window ends with `busy` = 1, before the end of the command and the address increment (spec col 16). |

#### Differences explained

Line numbers refer to `../spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md`.

**A finding that applies to several rows: the hart event latency (DEC-027).** DEC-027 (line 5822) records that HALTED, GOING, RESUMING and EXCEPTION reach `dmstatus` and the command FSM 2 CLK-DM cycles after the W handshake. TBD-006 (line 5826) lists only WF-005, WF-006 and WF-020 for redrawing. The simulation shows the same 2-cycle latency in WF-007 and WF-008, and those drawings still show 1 cycle. WF-031 is already drawn with 2 cycles. The OP-018 row (line 2593, "events 1 cycle after the beat") and the WF-005 caption (line 2981, "halted is set 1 cycle after the beat") also still state 1 cycle and contradict DEC-027.

##### WF-001

- **What differs.** The drawing starts with TRST* (`i_rst_n_tck` = 0, line 2652). In the simulation window `i_rst_n_tck` stays 1. TC01 calls `jtag_tlr()`, which reaches Test-Logic-Reset with five TMS = 1 cycles (sim TMS cols 0-5).
- **What matches.** From Test-Logic-Reset on, the sim agrees with the drawing:
  - IR = IDCODE;
  - TMS 0-1-0-0 to Shift-DR;
  - `o_jtag_tdo_oe` = 1 only in Shift-DR;
  - 32 bits LSB first.
- **Which is right.** Both are correct per OP-001 (line 2576) and IEEE 1149.1, which allows both reset paths.
- **Points at:** testbench window. The window starts after the TRST release. Add a TRST pulse inside the window if the drawing is to be reproduced.

##### WF-005

- **What differs.** In the sim, the W handshake of HALTED is at col 66, `o_mem_halted` at col 67 and `reg_halted` at col 68. The drawing sets `halted[0]` 1 cycle after the beat (spec col 9 to 10, caption line 2981).
- **What matches.** `o_ctrl_hart_debug_req` falls at col 68 in the sim, which is beat + 2 as in the drawing (spec col 11). The `haltreq` to request latency of 1 cycle matches OP-004 (line 2579).
- **Which is right.** DEC-027 (line 5822) states 2 cycles, which is the simulated behaviour. The caption (line 2981) and OP-018 (line 2593) still say 1.
- **Points at:** the drawing (TBD-006, line 5826), and the caption and OP-018 text.

##### WF-006

- **What differs.**
  - RESUMING is registered at col 47 (`o_mem_resuming`), and `halted` = 0, `resumeack` = 1 and `flag_resume` = 0 come at col 48, 2 cycles after the beat. The drawing shows 1 cycle (W beat col 11, state col 12).
  - `resumeack` is 0 already at sim col 0, so the 1-to-0 change at the `resumereq` write (spec col 2) does not appear. TC02 had not resumed the hart before, so `resumeack` was still at its reset value.
- **What matches.** The order: RESUME flag set, FLAGS read returning 0x2, RESUMING write, then the state change.
- **Which is right.** DEC-027 (line 5822) for the latency. REQ-FUNC-003 (line 187) for `resumeack`: it is cleared by `resumereq`, and the sim value is consistent with it.
- **Points at:** the drawing (TBD-006, 2-cycle latency). The initial `resumeack` value is testbench history.

##### WF-007

- **What differs.**
  - GOING: `o_mem_going` at sim col 60, FSM EXEC and `flag_go` = 0 at col 61. That is 2 cycles after the W beat, the beat being one column before `o_mem_going`, as seen directly in WF-005. The drawing has the W data at col 7 and EXEC at col 8.
  - The 120-cycle window (`wf_arm("WF-007", 120)`) ends with EXEC and `busy` = 1. The drawn DATA store, the HALTED write, FSM IDLE and `busy` = 0 (spec cols 12-17) are not in the window.
  - The command addresses hart 1 (`flag_go` = 0x2), not hart 0. That is a scenario choice only.
- **Which is right.** DEC-027 (line 5822) and the GOING row of the event table (line 2602).
- **Points at:**
  - The drawing for the latency. WF-007 is not listed in TBD-006 and should be added.
  - The testbench window for the missing completion. Lengthen the window to about 250 cycles.

##### WF-008

- **What differs.**
  - `o_mem_exception` at sim col 118, and `cmderr` = 3, `busy` = 0 and FSM IDLE at col 119. That is 2 cycles after the EXCEPTION beat; the drawing has W beat col 8 and `cmderr` col 9.
  - GOING to EXEC also takes 2 cycles (cols 44 to 45).
  - The window ends at col 119, so the later HALTED write without command effect (spec col 12, caption line 3216) is not shown.
- **Which is right.** DEC-027 (line 5822) and the EXCEPTION row (line 2604). The error code 3 matches line 3216.
- **Points at:** the drawing for the latency (add WF-008 to TBD-006), and the testbench window for the missing HALTED write.

##### WF-009

- **What differs.** Only the first error case is in the 40-cycle window: `aarsize` = 4 gives `cmderr` = 2 one cycle after the request, with no GO. The drawing also shows the write-1-to-clear and a new command, then a `data0` write while busy giving `cmderr` = 1 (spec cols 3-9, caption line 3280). That case is run in TC08 (`data0 access while busy`), outside any WF-009 window. In the window, the sim instead shows a second command blocked by the sticky `cmderr`.
- **Which is right.** Both agree on what is shown, per REQ-FUNC-013/014 and ERR-002/003.
- **Points at:** the testbench window.

##### WF-010

- **What differs.** The `postexec` command reaches EXEC at sim col 46 and is still busy at col 159. The program buffer fetch, IMPEBREAK, `busy` = 0 and the `data0` auto-execute restart (spec cols 5-16, caption line 3345) are outside the 160-cycle window. TC05 also re-runs auto-execute through `autoexecprogbuf`, not `autoexecdata`.
- **Points at:** the testbench window.

##### WF-012

- **What differs.** The window holds one `sbdata0` write. The second write, issued at JTAG speed after the 24-cycle window, is not shown. The drawing shows two writes with the address incremented from 0x1000 to 0x1004 after B (spec col 11, caption line 3514).
- **What matches.** In the first write, AW and W are driven together, B comes before `sbbusy` = 0, and `sbbusy` falls 1 cycle after B.
- **Which is right.** OP-014 (line 2589). The testbench checks the increment by reading memory: TC06 "auto-increment writes back to back".
- **Points at:** the testbench window. Lengthen it to cover two DMI scans.

##### WF-013

- **What differs.**
  - The testbench window is armed on the SLVERR case (address 0xE000_0000): RRESP = 2 gives `sberror` = 7. The drawing shows DECERR giving `sberror` = 2.
  - `o_int_rvdbg` stays 0 because TC06 does not set `rvdbg_irq_en.sberr`. The drawing (caption line 3606) assumes `irq_en.sberr` = 1.
- **What matches.** The latency from R to `sberror` (1 cycle).
- **Which is right.** The simulated value is right for SLVERR: REQ-FUNC-022 (line 206), the `i_axi_sba_rresp` port row (line 1034), lines 1107-1108 and ERR-010 (line 5422). The DECERR case runs right after the window.
- **Points at:** the testbench window and setup. Arm WF-013 on the DECERR access at 0xF000_0000 and enable `irq_en.sberr`. Nothing points at the RTL.

##### WF-014

- **What differs.** The memory model hangs the R channel for 6000 cycles (`sba_hang_cycles`). Within the 100-cycle window, `sbbusy` and RREADY stay 1 and no R beat comes. The drawing shows the late R beat and `sbbusy` = 0 in DRAIN (spec cols 12-13, caption line 3679).
- **What matches.** The timeout itself: the error at start + N + 1, the same relation as the drawing (counter loaded at col 1 with 5, error at col 7).
- **Points at:** the testbench window. A shorter hang or a second window at the drain end would show it.
- **Note.** OP-020 (line 2595) says "exactly the programmed number of cycles". The SBA counter reaches 0 after N cycles and `sberror` is set 1 cycle later, both in the drawing and in the RTL. The command timeout of WF-015 sets `cmderr` exactly N cycles after the start. An engineer may want one convention for both.

##### WF-016

- **What differs.**
  - TC10 arms WF-016 on a plain `ndmreset` (`dmcontrol` = 0x3). `setresethaltreq` is written only later, for the `hartreset` case. In the window, `o_ctrl_hart_debug_req` and `halted` therefore never change, while the drawing shows the halt-on-reset request during reset and the HALTED write (spec cols 8 and 18, caption line 3827).
  - The reset-controller inputs change at the clock edge (VCD 5861875 ps). `reg_havereset` follows 3 edges later (5865625 ps), and the drawing shows 2 (spec cols 5 to 7).
- **Which is right.** For the first point, REQ-FUNC-009 (line 193) requires the behaviour that is drawn. The `hartreset` path of TC10 checks it ("hart halts when it leaves reset"), but no window covers it. For the second point, line 933 and REQ-CLK-003 (line 228) give a 2-flop synchronizer, and `havereset` is a register behind it. With an input changing at an edge, 3 edges is the expected result. For an asynchronous input the caption's "seen 2 cycles later" can only be nominal.
- **Points at:** the testbench window for the missing halt-on-reset. The drawing or caption for the synchronizer latency: draw `havereset` 3 cycles after an edge-aligned input, or say "2 to 3 cycles".

##### WF-017

- **What differs.** `havereset` of hart 1 is already set from the earlier `ndmreset`: TC10 acknowledged only hart 0. `reg_havereset` = 0xE never changes in the window. The window also ends before `hartreset` = 0 and before `ackhavereset`. The drawing shows `havereset` set while the hart is in reset and cleared by `ackhavereset` (spec cols 5 and 13, caption line 3894).
- **Which is right.** REQ-FUNC-005 (line 189). The simulated value is consistent with it, because `havereset` is cleared only by `ackhavereset`.
- **Points at:** the testbench. Acknowledge `havereset` of the target hart before arming WF-017, and lengthen the window.

##### WF-020

- **What differs.** WREADY comes in the cycle after AW (sim col 2), BVALID 1 cycle after the W handshake (col 3), and IDLE follows at col 4. The drawing shows WREADY 2 cycles after AW (col 3), BVALID at col 4 and IDLE at col 6.
- **What matches.** BRESP = OKAY and the ignored write (DEC-004, line 5799).
- **Which is right.** TBD-006 (line 5826) already describes the simulated timing ("WREADY in the cycle after AW, BVALID one cycle later"). No text fixes the cycle count otherwise.
- **Points at:** the drawing (TBD-006).

##### WF-021

- **What differs.** Only the failed attempt is in the 40-cycle window: one `o_auth_wr_valid` pulse, `i_auth_busy`, `i_auth_fail`. The second `authdata` write with the right key, `i_auth_ok` and `authenticated` (spec cols 9-15, caption line 4151) come later in TC13, after a 20-cycle wait, an APB read and a DMI scan. `fail_cnt` and `irq_raw.auerr` are not dumped.
- **Points at:** the testbench window.

##### WF-023

- **What differs.**
  - `o_int_rvdbg` is already 1 when the window opens. The window starts at the end of the `irq_en` write, after `activate()`, so the rise caused by `dmactive` 0 to 1 (spec col 3, caption line 4286) is not in the window.
  - After the write-1-to-clear to `rvdbg_irq_raw`, `o_int_rvdbg` falls 1 cycle after the PREADY cycle (sim cols 11 to 12). The drawing shows `irq_raw` clearing 1 cycle after PREADY and `o_int_rvdbg` 1 cycle later still (spec cols 12, 13, 14).
- **Why.** The generated CSR block (`../../rtl/csr/m_vlsit_csr_rvdbg.sv` lines 364-375) writes the register on the captured request (`w_wr_en`) and registers PREADY from it. The raw bit therefore clears at the edge where PREADY rises, and the registered OR (`m_rvdbg_sec.sv` lines 361-366) falls 1 cycle later.
- **Which is right.** The text fixes only "registered OR" (lines 959 and 5383) and "1 wait state" (OP-019, line 2594). Both hold in the simulation. No text fixes when the write takes effect within the transfer.
- **Points at:** the drawing for the clear timing (1 cycle earlier), and the testbench window for the missing rise.

##### WF-027

- **What differs.**
  - The mask decode is right: all four requests rise 1 cycle after `haltreq`. No hart writes HALTED within the 120 cycles, so `halted`, `anyhalted`, `allhalted` and the per-hart drop of `o_ctrl_hart_debug_req` (spec cols 7-11) are missing.
  - The testbench sets `hawindow` = 0xF with `hartsel` = 0. The corner case of the caption (line 4548) is therefore not exercised: `hawindow` = 0b1011 with `hartsel` = 2, where `hartsel` is always included.
- **Which is right.** REQ-FUNC-010 (line 194). The simulation shows nothing that contradicts it.
- **Points at:** the testbench window and scenario. A longer window is needed, and the TC02 mask should be 0b1011 with `hartsel` = 2.

##### WF-029

- **What differs.**
  - TC03 triggers auto-execute with a `data0` read (post-increment loop), not a `data0` write as drawn (caption line 4678).
  - GO comes 2 cycles after the request word appears (sim cols 2 to 4). The drawing puts GO and the `data0` update in the same cycle (spec col 2). In WF-007, a `command` write starts GO 1 cycle after the request word (sim cols 1 to 2), so auto-execute starts 1 cycle later than a direct command.
  - The window ends in EXEC, so the end of the command and the second restart are missing.
- **Which is right.** OP-011 (line 2586) says "starts 1 cycle after the DMI access". This matches the sim when the access is the DM execution cycle (request + 1). The drawing has no cycle between the access and GO.
- **Points at:** the drawing for the start latency, and the testbench window and scenario (read instead of write) for the rest.

##### WF-030

- **What differs.** TC10 holds the hart off the bus (`hold[h] = 1`) to keep the command busy, so no AXI read is in flight. `o_axi_dmem_rvalid` and `rlast` stay 0 in the window. The drawing shows a read beat accepted before the soft reset still completing (spec cols 3-6, caption line 4742).
- **What matches.** The soft reset itself: FSM, `busy`, GO flag and counter cleared 2 cycles after the request word, as drawn.
- **Which is right.** OP-003 (line 2578). The simulated part is consistent with it.
- **Points at:** the testbench scenario. A window with a hart fetch in flight at the `dmactive` = 0 write is needed.

##### WF-031

- **What differs.**
  - The window is armed on the first TC12 command, an Access Memory write with post-increment. The drawing shows a word read with post-increment (caption line 4820).
  - The window ends at col 159 in EXEC, so the load, the `data0` update, the HALTED write and the `data2` increment (spec cols 10-16) are missing.
- **What matches.** GO 1 cycle after the request, and GOING to EXEC in 2 cycles, which is how this figure is drawn.
- **Which is right.** OP-012 (line 2587). The testbench checks the increment by reading `data2` ("post-increment by 4").
- **Points at:** the testbench window and scenario. Arm the window on a read command and lengthen it.

## Appendix F - System tests with the CVA6 cluster

**Purpose.** TEST-005 and REQ-IF-010 ask for the debug module to work with the VLSIT CPU. Appendix F runs `m_rvdbg_top` with the real RV32 cluster of the VLSIT_RISCV_CPU repository: two CVA6 harts execute application code from DRAM while a debugger model drives only the JTAG pins, as OpenOCD does. The CPU repository is read, never written: its filelist `rtl/rv32_profile/filelist_rv32.f` (with the uncommitted Sdtrig trigger module of DEC-051, state of 2026-12-15), its port lists `verification/rv32_profile/tb/dut_ports_*.svh` and its instruction encoder `asm_rv32.py`.

**Rerun on the final RTL (2026-12-15, after the resume-group pipeline DP-012 and the BUG-019 to BUG-023 fixes, DEC-032 and DEC-034):** SYS01 PASS (40951 cycles), SYS02 PASS (44195), SYS03 PASS (77977), SYS03W FAIL at the 400000-cycle limit with the same first failure (`system/runs/SYS03W/sim.log:8`, BUG-014); system negative runs 6 of 6 DETECTED. The cycle counts equal those of the DEC-031 run.

**Rerun on the DEC-031 RTL (2026-12-15).** SYS01 PASS (40951 cycles), SYS02 PASS (44195), SYS03 PASS (77977), SYS03W FAIL at the 400000-cycle limit (BUG-014, unchanged); system faults 6 of 6 detected. The `+PROBE` debug aid (`system/tb/tb_rvdbg_sys_probe.svh`) prints the CVA6 trigger-module and load-unit signals used for the BUG-014 root cause; its runs are `system/runs/SYS03W_probe/` and `system/runs/SYS03W_apptrig_probe/`.

**BUG-014 fix check (2026-12-25).** CPU repository b3d0539 in an isolated copy, `Sdtrig` enabled in its RV32 configuration, Verilator 5.055, upstream `trigger_module.sv` (the modified module of 2026-12-15 was never committed). Results with the original and the fixed `load_unit.sv`: SYS01 and SYS02 PASS on both, with identical traces; SYS04 FAIL, then PASS; SYS03W with `+NOEXEC` (load watchpoint only) hangs, then runs to the end with two failing checks, `tinfo` and `dcsr.cause`; SYS03 and SYS03W FAIL on both, because the execute trigger set by the debugger does not halt the hart. The last three points are outside the load unit (BUG-014, Resolution). Logs: `system/runs/SYS04/`, `SYS04_before_fix/`, `SYS03W_noexec/`, `SYS03W_noexec_before_fix/`.

**Environment** (`system/tb/tb_rvdbg_sys.sv`).

| Part | Function |
|---|---|
| `u_cpu` | `m_vlsit_riscv_cluster_axi_top`, 2 harts, region 2 = debug window 0x0-0xFFF on the MMIO port (HaltAddress 0x800, ExceptionAddress 0x808) |
| `u_dm` | `m_rvdbg_top`: 2 harts, XLEN 32, program buffer 8, `ABS_MEM` 1, SBA off, AXI 32-bit address / 64-bit data, ID 6 bits; `i_clk_dm` = cluster clock (100 MHz), TCK 29.4 MHz asynchronous |
| MMIO router | One transaction per direction; AR/AW below 0x1000 go to the DM debug memory port, the rest to the signature device; W follows the accepted AW |
| Memory model | AXI4 subordinate on the memory port, 1 MiB at 0x8000_0000, ready on some cycles only |
| Signature device | 32-bit stores to 0x1000_0000 + 0x100 x h compared with `exp_h{h}.hex`; 0x600D at +0x80 ends hart h |
| Debugger model | JTAG server process (IR 0x10 `dtmcs`, 0x11 `dmi`, busy recovery), tasks `halt`, `resume`, `reg_rd`/`reg_wr` (Access Register), `mem_rd`/`mem_wr` (Access Memory), `fence_i` (program buffer, `postexec`), `step_over` (OpenOCD trigger step-over) |
| Debug request | `o_ctrl_hart_debug_req` drives `i_hart_debug_req` directly (same clock) |

**Tests** (`system/tb/tb_rvdbg_sys_tests.svh`; programs and symbols from `system/scripts/sys_run.py`).

| Test | Debug functions | Application | Result 2026-12-15 |
|---|---|---|---|
| SYS01 | DM activation, `hartinfo`, halt one hart while the other runs, `dcsr`/`dpc`, GPR and memory read/write, `haltsum0`, resume both | Both harts count and poll a poke word | PASS: 46 debugger checks, 4 signatures; 7996 hart reads and 57 writes of the DM |
| SYS02 | Software breakpoint (`dcsr.ebreakm`, `ebreak` patched by Access Memory, `fence.i` through the program buffer), halt cause 1, restore, two single steps (cause 4), register write, run to end | Hart 0 runs a 3-pass loop with the breakpoint; hart 1 adds 10..1 | PASS: 51 debugger checks, 4 signatures (`a2` = 0x103: the patched instruction ran once) |
| SYS03 | Hart-array halt (`hasel`, `hawindow`), `tinfo`, two mcontrol6 execute triggers (`dmode` 1, action 1) with read-back, halt cause 2 before the instruction, step-over, selective resume, trigger removal | Hart 1 calls a function 4 times; hart 0 waits | PASS: 93 debugger checks, 3 signatures (`s5` = 4: no pass skipped or repeated) |
| SYS03W | SYS03 with trigger 1 as a load watchpoint | same | FAIL, known: CPU defect BUG-014 (the load-trigger exception is written back to scoreboard entry 0, not to the load; the hart hangs) |
| SYS04 (2026-12-25) | none: load-address trigger with action 0, armed by the application; needs a CPU built with `Sdtrig` = 1 and load triggers | Hart 1: 73 watched loads (cache hits after 0 to 8 `nop`; 64 loads next to an older cache miss with a shifted response); hart 0: 9 watched device reads. The handler checks `mcause`, `mtval`, `mepc`; the program checks that the target register is unchanged and the older load delivers its value | Original load unit: FAIL, both harts hang. Fixed load unit: PASS, 10412 cycles, no device read on the bus |

**Negative runs (R-096).** `python scripts/sys_run.py faults` on 2026-12-15: fault 1 (`+FAULT=1`, the debug request never reaches the harts) and fault 2 (`+FAULT=2`, the RESUME bit of the FLAGS bytes read by the harts is cleared) on SYS01-SYS03: 6 of 6 DETECTED (`system/runs/faults_summary.md`). Fault 1 fails at the first halt check, fault 2 at the first resume acknowledgement.

**Reproduction.**

```powershell
cd 030_RISCV_Debug/verification/system
python scripts/sys_run.py build --jobs 4
python scripts/sys_run.py run ALL
python scripts/sys_run.py faults
python scripts/sys_run.py run SYS03W
python scripts/sys_run.py clean
```

`VLSIT_RV32_CPU` names the CPU checkout (default: `VLSIT_RISCV_CPU` beside `VLSIT_OPEN_IP_CORE`); `--wave` writes `wave.vcd` (about 30 kB per cycle, 1.3 GB for SYS01). Build 140-170 s, each test 2-4 s.

**Limits.** The debugger sequences are written in SystemVerilog, not run by OpenOCD (G1). SBA, authentication, halt groups and `ndmreset` are not exercised with the CPU. No assertion is bound on the DM debug memory port in this environment; protocol checks of that port are in the level-3 environment. The draw.io diagram of this environment is not drawn yet.

## Appendix G - Interoperability test with OpenOCD (TEST-034)

**Status: stage 1 approved by the designer and run on 2026-12-27: 8 of 8 tests pass, 5 of 5 negative runs are detected; OCD09 was added on the same day and passes. Results and deviations from the plan are in G.10. Stage 2 (GDB) and the hardware triggers were approved and run on 2026-12-30; the results are in G.12.** Sections G.1 to G.9 are the plan approved for stage 1; G.11 explains the connection and the steps to repeat the test.

### G.1 Purpose and scope

SYS01 to SYS04 (Appendix F) use debugger sequences written in SystemVerilog by the author of the testbench, so a misreading of the debug specification can be present in both the RTL and the test. This test replaces that debugger model with the unmodified OpenOCD program, which drives the same JTAG pins of `m_rvdbg_top`; the harts are the two CVA6 cores of VLSIT_RISCV_CPU.

| In scope | Not in scope (stays open in TEST-034) |
|---|---|
| Stage 1: OpenOCD alone, controlled by Tcl scripts: `examine`, `halt`, `resume`, `step`, software breakpoint, register and memory access, `load_image`, `verify_image`, `reset halt`, `reset run`, two harts as one SMP group | SBA: the cluster has no SBA path in this environment and `PARA_SBA_EN` = 0 |
| Stage 2 (optional, separate approval): GDB connected to OpenOCD: `info registers`, `break`, `continue`, `stepi`, `x`, `monitor reset halt`, `detach` | Hardware breakpoints and watchpoints: the CPU configuration has `Sdtrig` = 0 (TBD-005); only the refusal is checked (since 2026-12-30 in scope, G.12) |
| Negative runs: the two faults of Appendix F must make the scripts fail | 64-bit harts and four harts (CFG-BASE), authentication, the asynchronous wrapper, the riscv-tests `gdbserver.py` suite (needs a RISC-V compiler) |

A pass therefore closes TEST-034 in part, and gap G1 in part.

### G.2 Tools to download

Nothing suitable is installed (checked on 2026-12-27: no OpenOCD and no RISC-V GDB in Windows, MSYS2 or WSL).

| Option | Version and source | Size | Assessment |
|---|---|---|---|
| **A (proposed)** | MSYS2 package `mingw-w64-ucrt-x86_64-openocd` 0.12.0-4 from `mirror.msys2.org`, with six libraries (hidapi, libusb, confuse, libftdi, libjaylink, capstone) | 3.9 MB | Native Windows program, same platform as the Verilator model. The package recipe enables `remote_bitbang`; the 0.12.0 source has the Windows socket code of that driver |
| B | Ubuntu 24.04 package `openocd` 0.12.0-1build2 in WSL | 3.1 MB plus libraries | Same OpenOCD release; needs administrator rights in WSL and a network connection between WSL and Windows |
| C | Upstream source at `ff85231e`, the commit of the host study and of HDS section 15 | Not measured | Newest behavior, but OpenOCD must be compiled first. Useful as a second run if option A shows a difference caused by the OpenOCD version |

Version note: the host study read commit `ff85231e`; option A is the 0.12.0 release. The points checked in the 0.12.0 source: `dmstatus.version` 2 and 3 are accepted; `reset halt` uses `haltreq` with `ndmreset`, not `resethaltreq`; an unreadable `tselect` means "no triggers" and is not an error; the three memory access methods `progbuf`, `sysbus` and `abstract` can be selected.

Handling of the files: each package is downloaded into its own empty folder below `work/downloads/`, its SHA-256 is compared with the value published on `packages.msys2.org`, and all of them are unpacked into `downloads\ucrt64\`. The installation in `msys64` is not changed, because other work uses its compiler. OpenOCD is licensed GPL-2.0-or-later: it runs as a separate program and no part of it is copied into this repository.

| Package (`mingw-w64-ucrt-x86_64-`) | SHA-256 published by MSYS2 (read on 2026-12-27) |
|---|---|
| `openocd` 0.12.0-4 | `77828e153e03960578fd25bbd9e261cce41585ca092811cefa5adb8ac1960edb` |
| `hidapi` 0.16.0-1 | `885f13bd11413bae705333404531441c94eb6f5604104895ea173fc50fb96639` |
| `libusb` 1.0.30-1 | `20106e6ff31b4581bb111b28a68b6b79a50dc3e5fc3033944e1c4b3ff8cd812e` |
| `libftdi` 1.5-14 | `86e815eded989834f30f5fe7bd8defd060fdd5304fe83fe01c1c9ccf07f0e6fa` |
| `libjaylink` 0.5.0-1 | `4c8bf13fb702867eda21308b2156e4e654b7880a047c42b24574e88bbf6f8854` |
| `capstone` 5.0.9-1 | `be5f6ef080c1ccc64f96572e52e9f025bf95d826e58de34775b443ce80edd079` |
| `confuse` 3.4-1 | `d3e35627e56a87720d800f62d01cfaafdda4a309532662af77701f4a74813739` |

Stage 2 uses `gdb-multiarch` 18.1-5. Since 2026-12-30 all packages of both stages (34 files, 67.4 MB) are stored unchanged in `tools/pkg/` of this repository with their SHA-256 in `tools/host_packages.json`, and `tools/setup_env.py install` unpacks them. This replaces the file handling and the statement about copies above; the licences are listed in `tools/README.md`.

### G.3 Environment

![OpenOCD connection](figures/dv_ocd_connection.svg)

*Figure G-1. OpenOCD and the simulated design at run time. Source: `figures/dv_ocd_connection.drawio`. Dashed arrows: program start.*

`remote_bitbang` sends one character for each pin update: `0` to `7` = TCK, TMS, TDI levels; `R` = return TDO; `r` to `u` = TRST and SRST; `B`/`b` = LED (ignored); `Q` = quit.

**Files to add or change** (all in `verification/system/`; no RTL file and no file of the CPU repository is changed):

| File | Change |
|---|---|
| `tb/rvdbg_ocd_dpi.cpp` (new) | Socket server on 127.0.0.1, one client, non-blocking receive; written for this project |
| `tb/tb_rvdbg_ocd.svh` (new) | Turns the characters into pin levels, one character every 17 ns, which gives the TCK of Appendix F (29.4 MHz, asynchronous to CLK-DM). Writes every character with its simulation time to `ocd_trace.txt`; `+OCD_REPLAY=` with the name of that file plays it back without OpenOCD, so a failure can be repeated exactly |
| `tb/tb_rvdbg_sys.sv` | Selects the pin source: existing JTAG server, or `+TEST=OCD`. Connects `o_ctrl_ndmreset` to the reset of the cluster (G.4) |
| `ocd/rvdbg_sys.cfg`, `ocd/ocd01.tcl` to `ocd08.tcl` (new) | OpenOCD configuration and one script for each test |
| `scripts/ocd_run.py` (new) | Starts the model, waits for its port, starts OpenOCD, applies a time limit, stops only the two processes it started, evaluates the logs |
| `scripts/sys_run.py` | Builds the new file, links the Windows socket library, adds the application program `OCD` |

**OpenOCD configuration (draft).**

```tcl
adapter driver remote_bitbang
remote_bitbang host 127.0.0.1
remote_bitbang port $::env(OCD_PORT)
transport select jtag
bindto 127.0.0.1
telnet_port disabled
tcl_port disabled
gdb_port disabled                 ;# a port number in stage 2
jtag newtap rv cpu -irlen 5 -expected-id 0x12345A1F
target create rv.h0 riscv -chain-position rv.cpu -coreid 0
target create rv.h1 riscv -chain-position rv.cpu -coreid 1
rv.h0 configure -work-area-phys 0x800F0000 -work-area-size 0x1000 -work-area-backup 1
riscv set_command_timeout_sec 120 ;# simulation is slower than hardware
riscv set_reset_timeout_sec 300
```

### G.4 Reset connection

`reset halt` asserts `ndmreset`, which the present environment leaves unconnected. In OCD mode the testbench acts as the SoC reset controller:

- The cluster reset is asserted while `o_ctrl_ndmreset` = 1 and for 16 CLK-DM cycles after it. `i_sts_ndmreset_pending` and `i_sts_hart_in_rst` report that time.
- The DM, the DTM and the TAP are not reset (REQ-FUNC-007).
- The MMIO router is reset with the DM, not with the cluster. Transactions that the harts had already issued to the DM are completed by the router and their responses discarded, so the DM never sees an abandoned AXI transaction.
- SYS01 to SYS03 never set `ndmreset`, so they shall give the same cycle counts before and after the change.

### G.5 Tests

Each script stops at the first wrong value and ends OpenOCD with a non-zero exit code. Expected values come from the application program or from this table, not from the RTL.

| Test | OpenOCD commands | Expected result | Requirements |
|---|---|---|---|
| OCD01 | `init`, `scan_chain`, `targets`, `riscv dmi_read 0x11` | IDCODE 0x12345A1F; both harts examined, XLEN = 32; `misa` as in the CPU configuration; `dmstatus.version` = 3; no "unsupported" message | FEAT-001, FEAT-005 |
| OCD02 | `halt`, `reg`, write and read back `x5` to `x31`, `resume`, on each hart | The counter of the application stops while its hart is halted and continues after `resume`; the other hart is not disturbed; registers keep their values | REQ-FUNC-001 to REQ-FUNC-005, REQ-FUNC-012 |
| OCD03 | `mwb/mwh/mww`, `mdb/mdh/mdw` with `riscv set_mem_access abstract`, then `progbuf` | Same data with both methods and with all sizes; the application reads the values written by OpenOCD | Access Memory, program buffer |
| OCD04 | `step` 10 times; `bp ADDR 4`, `resume`, `wait_halt`, `rbp` | `pc` follows the program listing; each breakpoint hit stops at its address; final signature correct (the patched instruction runs once for each pass) | REQ-FUNC-006, FEAT-003 |
| OCD05 | `load_image` of 2 KiB with random content, `verify_image`, then a small program is loaded and started | Verification passes; one changed byte makes a second `verify_image` fail; the loaded program ends with its signature | TEST-034 |
| OCD06 | `reset halt`, `reg pc`, `resume`; then `reset run` | Both harts halt with `pc` = 0x8000_0000 and no instruction executed (instruction trace); after `resume` and after `reset run` the application starts again | REQ-FUNC-007, FEAT-004 |
| OCD07 | `target smp rv.h0 rv.h1`, `halt`, `resume` | One command halts and resumes both harts | REQ-FUNC-010, REQ-FUNC-011 |
| OCD09 | Single step over atomic and cache-block instructions, with the memory read after each step | Each step ends at the next instruction with `dcsr.cause` = 4, and registers and memory have the expected values. `sc.w` may fail, because the hart is in Debug Mode between `lr.w` and `sc.w` | Added after BUG-041 |
| OCD08 | `bp ADDR 4 hw`; read of a CSR that does not exist; `mdw` of an address without a device | Each command returns an error to the user, no time-out, and `halt`, `reg` and `resume` work afterwards | Error handling (`cmderr` 2, 3) |
| OCDG1 (stage 2) | GDB batch script through the OpenOCD GDB port | `info registers`, `break`, `continue`, `stepi`, `x`, `monitor reset halt` and `detach` give the values of OCD02 to OCD06 | FEAT-003, FEAT-006 |

### G.6 Pass criteria

1. OCD01 to OCD08 end with exit code 0, and the simulation reports `RESULT: PASS`: application signatures correct, no DM error response, no testbench error.
2. The OpenOCD log has no `Error:` line except those expected in OCD05 (second verification) and OCD08. Every `Warn :` line is listed in the results with its reason.
3. **Negative runs (R-096):** with `+FAULT=1` (debug request blocked) and `+FAULT=2` (RESUME flag cleared), OCD02 and OCD04 shall fail.
4. SYS01, SYS02 and SYS03 pass with the same cycle counts as before the testbench change, built from the same CPU and DM sources.
5. The replay of one recorded run gives the same result as the original run.

A failure is entered in `bug_report.md` with its classification. RTL and specification are not changed without the designer's decision.

### G.7 Procedure

1. Download and check the packages of option A (G.2); start `openocd --version`.
2. Make a private copy of VLSIT_RISCV_CPU at commit c86ee47, because the working folder of that repository has uncommitted work of another session.
3. Build the present model and run SYS01 to SYS03 (reference cycle counts).
4. Add the files of G.3, build again, repeat SYS01 to SYS03 and compare.
5. Run OCD01, then OCD02 to OCD08 one after the other, then the negative runs and the replay.
6. Enter the results, tool versions and logs in this appendix; update TEST-034, G1 and R5.
7. Stage 2 only after a separate approval.

Planned commands:

```powershell
cd 030_RISCV_Debug/verification/system
python scripts/sys_run.py build --jobs 4
python scripts/ocd_run.py run ALL --openocd work/downloads/ucrt64/bin/openocd.exe
python scripts/ocd_run.py faults
python scripts/ocd_run.py replay OCD04
```

### G.8 Run time and risks

Estimate, not measured: SYS01 to SYS03 simulate about 10 000 to 20 000 cycles per second, one TCK period is 3.4 cycles and one DMI scan about 50 TCK periods, so about 60 to 120 DMI scans per second. A connection should take seconds, a 2 KiB `load_image` with verification up to some minutes. The build takes about 3 minutes on an idle machine and was several times longer on a loaded one.

| # | Risk | Handling |
|---|---|---|
| 1 | OpenOCD measures time-outs in real time and the simulation is slow | Time-outs of 120 s and 300 s; background polling off (`poll off`) except where a test needs it |
| 2 | OpenOCD 0.12.0 clears `haltreq` as soon as it sees `havereset`. If the reset controller still holds the harts in reset, they could start without halting | The hold time of G.4 is shorter than one DMI scan. OCD06 is repeated with a hold time longer than several scans, and the result is recorded as an integration note |
| 3 | Results depend on the moment at which each command arrives, so cycle counts differ between runs | Checks do not use absolute cycle counts; the recorded trace allows an exact replay |
| 4 | The OpenOCD release differs from the commit of the host study | Option C if a failure points to the OpenOCD version |
| 5 | The Windows firewall can ask about a listening program | Server and OpenOCD bind only to 127.0.0.1 |

### G.9 Decisions requested

| # | Decision | Proposal |
|---|---|---|
| 1 | OpenOCD source | Option A, 3.9 MB, unpacked in the session folder |
| 2 | Extent | Stage 1 now; stage 2 (GDB, 80.4 MB) after the results of stage 1 |
| 3 | Testbench change | Files of G.3 and the reset connection of G.4; no RTL change |

### G.10 Results of stage 1 (2026-12-27)

**Setup.** OpenOCD 0.12.0 (MSYS2 0.12.0-4, all seven SHA-256 values as in G.2), Verilator 5.055, VLSIT_RISCV_CPU c86ee47, RTL of this repository at cae72d8 without any change. Logs: `system/runs/OCD*/sim.log` and `openocd.log`.

| Test | Checks | Cycles | Result |
|---|---|---|---|
| OCD01 | 22 | 171181 | PASS: IDCODE 0x12345A1F, both harts examined, XLEN 32, `misa` 0x40141127 equal to the value read by the application |
| OCD02 | 72 | 503664 | PASS |
| OCD03 | 110 | 800198 | PASS: all four combinations of write and read method agree |
| OCD04 | 86 | 1260611 | PASS; 12 CPU assertion messages, see BUG-041 |
| OCD05 | 9 | 816704 | PASS: 2 KiB loaded and verified, changed byte found, loaded program returns 5050 |
| OCD06 | 20 | 221131 | PASS: after `reset halt` both harts halt at 0x80000000 with 0 commit cycles |
| OCD07 | 24 | 557581 | PASS: three rounds, one command for both harts |
| OCD08 | 24 | 196831 | PASS: every refused request is reported and both access methods stay usable |

| OCD09 (added after BUG-041) | 96 | 594181 | PASS: single step over `amoadd.w`, `lr.w`, `sc.w`, `cbo.clean`, `cbo.flush`, `cbo.inval` and the stores and loads next to them, on both harts |

Each test also ends with the four checks of the application on each hart (8 of 8 in every run): no register or instruction was lost, repeated or changed by the debugger.

| Other run | Result |
|---|---|
| `+FAULT=1` and `+FAULT=2` on OCD02 and OCD04 | 4 of 4 DETECTED ("unable to halt hart 0", "unable to resume hart 0") |
| OCD01 with a wrong expected IDCODE | DETECTED through the `Error:` lines. OpenOCD itself continues after a wrong IDCODE and returns 0 |
| OCD06 with the cluster held in reset for 20000 cycles (`--rsthold 20000`) | PASS, again 0 commit cycles before the halt; risk 2 of G.8 was not observed |
| Replay of OCD04 and OCD06 without OpenOCD | Same result, same end cycle, every TDO value equal |
| SYS01 and SYS02 before and after the testbench change | PASS, 40951 and 44195 cycles, same log apart from paths and run time |

**Warnings of OpenOCD.** Two lines about the missing `adapter speed` in every run (the driver has no speed setting). In OCD08, "Failed to read memory" once for each method (intended).

**Deviations from the plan.**

1. SYS03 cannot be a passing reference. It sets hardware triggers, and the committed CPU has `Sdtrig` = 0; it fails in the same way before and after the change (386792 cycles, same log). The earlier passes of SYS03 used a CPU copy with triggers that was never committed.
2. The testbench did not compile with the committed CPU, because `tb_rvdbg_sys_probe.svh` names signals of the trigger module (BUG-042). It is now included only when `SYS_PROBE` is set.
3. Reset connection: the reset controller first stops new MMIO transactions, waits for the accepted ones and then resets the cluster. Nothing has to be discarded, which is simpler than G.4.
4. OpenOCD 0.12.0 does not step over a software breakpoint in `resume` (its `handle_breakpoints` argument is only logged). OCD04 checks this behavior and then steps over the breakpoint as GDB does.
5. In the first runs OCD04 let the simulation continue after the two CPU assertions of BUG-041. Since the correction of these assertions (see below) every assertion message fails a test.
6. The scripts of OCD02, OCD04 and OCD06 were corrected after their first run (register names, breakpoint step, state of a hart read with background polling off), and the check for unexpected `Error:` lines was added. All results above are from the final scripts, except the replays and the long reset, which ran before that last check was added; the log of the long reset has no `Error:` line.

**Rerun with the corrected CPU assertions (BUG-041, 2026-12-27).** CPU c86ee47 with two changes in a private copy: the assertions of `store_buffer.sv` as corrected in the CPU repository under its BUG-028, and a new assertion `store_commit_flush_only_in_step` in `cva6.sv` (a store commits in the clock of a flush only during a single step). No synthesized logic changes. OCD01 to OCD09: 9 of 9 PASS without any assertion message (OCD04: 86 checks, 1261672 cycles). The first run of OCD04 was stopped at the 900 s limit of the runner on a loaded machine, without an error up to that point; the limit is now 1800 s and the complete repetition passed. SYS01 and SYS02 PASS with unchanged cycle counts, SYS03 SKIP. CPU regression with both changes, 2026-12-27 to 2026-12-28: 158 of 158 runs pass with no assertion message (rv32_dual 88 on three profiles; rv32_profile 36 on 32 and 64 bits with 2 and 4 harts; atomic, CMO, FENCE.I and directory-holder suites 34 with 2 and 4 harts).

Four defects in a second private copy show that the assertions still protect the store path:

| Defect | Test | Result |
|---|---|---|
| none (same copy, control run) | OCD09 | PASS |
| A cached store committed in the clock of a flush does not reach the commit queue | OCD09 | DETECTED by `commit_and_flush` |
| Debug Mode entry in the clock of a store commit without the step flag | OCD09 | DETECTED by `store_commit_flush_only_in_step` |
| A completed device store retires without a commit to the store buffer | OCD04 | DETECTED by `uc_store_not_flushed` |
| A device store retires and is flushed before the memory has answered | OCD04 | DETECTED by `uc_store_not_flushed` |

**Repetition on the committed CPU (2026-12-28).** VLSIT_RISCV_CPU main `6f0ebc0` contains the corrected `store_buffer.sv` (commit `009dae1`) and further changes of the CSR file, the decoder, the MMU and the coherence fabric. With the new assertion of `cva6.sv` added in a private copy, OCD01 to OCD09 pass, 9 of 9, without an assertion message (OCD04: 86 checks, 1261738 cycles; OCD09: 96 checks, 593434 cycles). SYS01 and SYS02 PASS with unchanged cycle counts, SYS03 SKIP. The 158 regression runs above used c86ee47 with the two changes, not `6f0ebc0`.

OCD04 and OCD09 need a CPU with the corrected assertions (`009dae1` or later); with c86ee47 itself the first stepped store stops the simulation. Logs: `system/runs/OCD04/`, `system/runs/OCD09/`; first run with the messages: `system/runs/OCD04_before_fix/`.

**Trigger tests on a CPU without triggers.** `sys_run.py` reads `Sdtrig` from the CPU configuration when it builds the model. With `Sdtrig` = 0 it reports SYS03, SYS03W, SYS04, SYS05, OCD10, GDB03 and GDB04 as SKIP with the reason, and counts them separately from PASS. The decision never depends on the behavior of a test: on a private copy with `Sdtrig` = 1 SYS03 runs completely and reports its real result, FAIL, because the committed `trigger_module.sv` does not keep the triggers written by the debugger (same finding as on 2026-12-25, Appendix F).

**Limits.** An image loaded before `reset halt` was not tested: `ndmreset` also resets the last-level cache of the cluster, so modified lines that are not yet in memory are lost. Load the image after the reset. The recorded traces (up to 4 MB) are not stored in the repository; `ocd_run.py` writes them again.

### G.11 How OpenOCD is connected to the Verilog code

OpenOCD is not compiled into the simulation. Two separate programs run on the same laptop, and a local TCP socket replaces the USB debug probe and the JTAG cable of a real board (Figure G-1).

| Real board | This test |
|---|---|
| OpenOCD on the host PC | The same unmodified `openocd.exe` |
| USB debug probe | OpenOCD driver `remote_bitbang`: it writes pin levels as characters to a socket |
| JTAG cable | TCP connection on 127.0.0.1; nothing leaves the laptop |
| JTAG pins of the chip | `rvdbg_ocd_dpi.cpp` receives the characters, `tb_rvdbg_ocd.svh` drives `clk_tck`, `tms`, `tdi`, `rst_n_tck` and samples `tdo` |
| Chip | RTL of `m_rvdbg_top` and of the CVA6 cluster, compiled by Verilator |

**Path of one command**, for example `halt`:

1. The Tcl script calls `halt`. The RISC-V driver of OpenOCD turns it into a write of `dmcontrol.haltreq` = 1 through the DMI.
2. The JTAG layer turns the DMI write into a scan of 41 data bits (7 address, 32 data, 2 operation).
3. `remote_bitbang` sends two characters for each bit: TCK low with the new TMS and TDI, then TCK high. For example `1` = TCK 0, TMS 0, TDI 1, and `5` = TCK 1, TMS 0, TDI 1. To read TDO it adds an `R` between them.
4. `ocd_next()` in the C++ file reads the characters from the socket. The testbench calls it every 17 ns of simulated time and puts each character on the pins.
5. The TAP and the DTM in the RTL see normal JTAG edges. The DM raises `o_ctrl_hart_debug_req`, and the CVA6 hart enters the debug ROM.
6. For each `R`, `ocd_reply()` sends the level of TDO back as `0` or `1`. OpenOCD builds `dmstatus` from these bits and reports the hart as halted.

When OpenOCD sends nothing, `ocd_next()` returns at once and the clock of the harts keeps running, as on a real board. Simulated time and real time are independent, so the time-outs in `rvdbg_sys.cfg` are long.

![Build and run steps](figures/dv_ocd_build.svg)

*Figure G-2. How the Verilog code and the C++ file are combined into one program. Source: `figures/dv_ocd_build.drawio`.*

**Combining the sources (step A of Figure G-2, done by `sys_run.py build`):**

1. Verilator translates the RTL of 030, the RTL of the CPU and the testbench into C++. The testbench declares the C++ functions with `import "DPI-C"`.
2. g++ compiles the generated C++, the Verilator runtime files and `rvdbg_ocd_dpi.cpp`.
3. g++ links everything with the Windows socket library (`-lws2_32`) into `build/Vtb_rvdbg_sys.exe`. This is the point where the socket server and the Verilog code become one program.

**Running a test (step B, done by `ocd_run.py`):**

1. Write the application program (`program.hex`) and its addresses (`sym.tcl`) into the run folder.
2. Start `Vtb_rvdbg_sys.exe` with `+TEST=OCDnn`. It opens a free port, writes the number to `port.txt` and waits up to 120 s for a client.
3. Start `openocd.exe` with `rvdbg_sys.cfg` and `ocdNN.tcl`; the port is passed in the variable `OCD_PORT`.
4. OpenOCD connects, runs the test script and closes the connection. The simulation waits for the application to finish and checks its signatures.
5. Compare: exit code of OpenOCD, `OCD_RESULT PASS`, no unexpected `Error:` line, and `RESULT: PASS` of the simulation.

**Commands.** The programs and libraries are in `tools/pkg/`; `tools/README.md` describes the set-up of a new computer. In a PowerShell window:

```powershell
cd 030_RISCV_Debug
python tools/setup_env.py install
python tools/setup_env.py check
python verification/system/scripts/sys_run.py build --jobs 8
python verification/system/scripts/ocd_run.py run OCD01
python verification/system/scripts/ocd_run.py run ALL --jobs 4
python verification/system/scripts/ocd_run.py faults
python verification/system/scripts/gdb_run.py run ALL
```

`VLSIT_RV32_CPU` is needed only when the CPU repository is not next to `VLSIT_OPEN_IP_CORE`.

The build is needed again only after a change of the RTL or of the testbench. A change of a `.tcl`, `.cfg` or GDB test file needs no build.

### G.12 Results of stage 2 and of the hardware triggers (2026-12-30)

**Setup.** GDB 18.1 and OpenOCD 0.12.0 from `tools/pkg/`, Verilator 5.055, the RTL of this repository. The designer agreed on 2026-12-30 to the download of GDB and to triggers in the CPU. The CPU is a private copy of VLSIT_RISCV_CPU aa958c9 with the changes of BUG-043 and BUG-044 and `Sdtrig` = 1; the same RTL is in the CPU repository since 2026-12-30 (local `main`, commit `95dd956`; TBD-005 closed).

GDB runs on the PC and connects to OpenOCD through TCP; OpenOCD connects to the simulated JTAG pins as in Figure G-1. `gdb_run.py` writes the application as an ELF file with symbols, starts the three programs, and ends OpenOCD through its Tcl port after GDB has detached.

| Test | Content | Checks | Cycles | Result |
|---|---|---|---|---|
| GDB01 | Connect, registers, memory read and write, detach | 18 | 784924 | PASS |
| GDB02 | `break`, `continue`, `stepi`, `tbreak`; the instruction under the breakpoint is not lost or repeated | 22 | 1427281 | PASS |
| GDB03 | `hbreak` at two addresses in three passes of the loop: stop before the instruction, `dcsr.cause` 2, memory unchanged, then `stepi` (cause 4) | 31 | 1898584 | PASS |
| GDB04 | `watch`, `rwatch`, `awatch`; the trace shows that the hart stops before the store and that GDB then steps over it | 21 | 1750561 | PASS; the hart hung with the original store unit (BUG-043) |
| GDB05 | Two harts as two threads, breakpoint on hart 1, `monitor reset halt` | 17 | 1409171 | PASS |
| OCD08 (with triggers) | Four hardware breakpoints, the fifth is refused, `dcsr.cause` 2 | 26 | 283834 | PASS |
| OCD10 (new) | Legal values of `tselect`, `tdata1` and `tinfo`; M-mode cannot change a trigger with `dmode` = 1; no match in Debug Mode | 36 | 324307 | PASS |
| OCD01 to OCD07, OCD09 | As in G.10 | 22, 72, 110, 86, 9, 20, 24, 96 | - | PASS, 8 of 8 |
| SYS01 to SYS04, SYS03W | As in Appendix F | - | 40951, 44195, 77977, 10412, 77977 | PASS, 5 of 5 |
| SYS05 (new) | Store trigger with action 0, set by the application: 38 watched stores and AMOs on hart 1 (0 to 12 older stores before them, older load miss, older AMO), 9 watched device writes on hart 0 | - | 10412 | PASS; FAIL with the original store unit (BUG-043) |

Each GDB and OpenOCD run also ends with the checks of the application (8 signatures) and without an assertion message or an `Error:` line that the test does not expect.

**Negative runs.** GDB02 with `+FAULT=1` (no halt request) and `+FAULT=2` (no resume): 2 of 2 DETECTED.

**CPU without triggers.** Same tests on a model of the committed CPU aa958c9 (`Sdtrig` = 0): SYS01 and SYS02 PASS with the same cycle counts, OCD08 PASS (24 checks: a hardware breakpoint is refused), GDB02 PASS (22 checks); SYS03, SYS03W, SYS04, SYS05 and OCD10 are reported as SKIP; GDB03 and GDB04 are skipped by the same rule. Logs: `system/runs/no_sdtrig/`; logs of the table above: `system/runs/sdtrig/`.

**Regression of the changed CPU.** CPU testbench `rv32_profile`, 32 bits: TC-01 to TC-10 PASS with two harts and with four harts (10 of 10 each); 64 bits, two harts: the six applicable tests PASS (TC-01, TC-02, TC-03 and TC-08 are written for RV32 only). Suite `rv32_dual`, profile 0: 63 of 63 PASS; `t_rv32d_swp_csr` was changed first, because it expected an illegal instruction for the trigger CSRs. Not run: 64 bits with four harts, `rv32_dual` profiles 1 and 2, and the simulation of the pipeline profile (elaboration only). List: `system/runs/sdtrig/cpu_regression.txt`.

**Findings.**

1. BUG-043 and BUG-044, both in the CPU. No defect of the 030 RTL was found.
2. OpenOCD 0.12.0 crashes when a `gdb-detach` event handler resumes the hart. The scripts do not use such a handler.
3. GDB needs an ELF file with symbols: without them it searches for the start of a function from address 0, which takes very long in simulation.
4. GDB prints "keep_alive() was not invoked" because the simulation is slow; `set remotetimeout 600` prevents a time-out.

**CPU commit names.** The history of VLSIT_RISCV_CPU on GitHub was rewritten on 2026-12-30 to remove internal paths and references; the commits kept their titles and dates and got new identifiers. The documents of this repository keep the identifier that was tested at the time:

| Identifier in the documents | Identifier on GitHub | Title |
|---|---|---|
| c80a1de | 259ce42 | Add G23/G23R/G8b timing options |
| b3d0539 | 8381343 | close BUG-023 |
| c86ee47 | 92b904c | report a load-address trigger on the load that matched it |
| 009dae1 | c9181ff | CSR, debug, MMU, coherence and arbiter defects |
| 6f0ebc0 | 96fec41 | close BUG-024 to BUG-034 |
| aa958c9 | 3e83739 | rv32_dual bug report: close BUG-035 |

**Not covered.** SBA, 64-bit harts and four harts with a real debugger, a real JTAG probe, and the riscv-tests `gdbserver.py` suite, which needs a RISC-V compiler.
