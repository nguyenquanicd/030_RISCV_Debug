---
document_type: asic_ip_design_specification
document_id: "RISC-V-DEBUG-SYSTEM-SPEC"
title: "RISC-V Debug System Design Specification"
ip_name: "RISC-V Debug System"
version: "0.3"
status: "RTL implemented and verified (regression 2026-12-15); engineer review pending"
language: "SystemVerilog IEEE 1800-2017"
rtl_rules: "VLSIT_RTL_Design_Rule.md"
csr_spec: "VLSIT_CSR_Specification_Template.xlsx"
---

# RISC-V Debug System Design Specification

> **Purpose:** Normative design contract for architecture, RTL, verification, DFT, and physical integration of this IP.
>
> Requirement terms: **shall** = mandatory and testable; **should** = recommended; **may** = optional. Every mandatory requirement has a stable REQ-<AREA>-<NNN> identifier and a verification method.

## Document map

1. [Purpose, scope, and product context](#1-purpose-scope-and-product-context)
2. [Normative references and precedence](#2-normative-references-and-precedence)
3. [Requirements and traceability](#3-requirements-and-traceability)
4. [Features and configurations](#4-features-and-configurations)
5. [Architecture](#5-architecture)
6. [External interfaces and ports](#6-external-interfaces-and-ports)
7. [Clock, reset, and power](#7-clock-reset-and-power)
8. [Parameters and elaboration configurations](#8-parameters-and-elaboration-configurations)
9. [Data representation and arithmetic](#9-data-representation-and-arithmetic)
10. [Detailed functional behavior](#10-detailed-functional-behavior)
11. [Register and programming model (CSR from workbook)](#11-register-and-programming-model)
12. [Error handling and recovery](#12-error-handling-and-recovery)
13. [Performance, power, and area](#13-performance-power-and-area)
14. [RTL implementation contract](#14-rtl-implementation-contract)
15. [Verification specification](#15-verification-specification)
16. [DFT and testability](#16-dft-and-testability)
17. [Physical design and timing integration](#17-physical-design-and-timing-integration)
18. [Security, safety, and reliability](#18-security-safety-and-reliability)
19. [Requirement-to-verification traceability](#19-requirement-to-verification-traceability)
20. [Assumptions, dependencies, and decisions](#20-assumptions-dependencies-and-decisions)
21. [Glossary](#21-glossary)
22. [References used to shape this template](#22-references-used-to-shape-this-template)

## 1. Purpose, scope, and product context

### 1.1 Purpose and scope

The RISC-V Debug System IP (design prefix `rvdbg`, top module `m_rvdbg_top`) is the external debug subsystem of a RISC-V System-on-Chip (SoC). It lets a host computer that runs the GNU Debugger (GDB) and the Open On-Chip Debugger (OpenOCD) connect through a standard four- or five-wire Joint Test Action Group (JTAG) probe. The host can then halt, resume, single-step and reset 1 to 32 RISC-V harts, read and write their registers, and read and write system memory while the harts run. The IP implements the RISC-V Debug Specification 1.0 (REF-001) for the Debug Module (DM), the Debug Module Interface (DMI) and the JTAG Debug Transport Module (DTM). It stays compatible with debuggers written for version 0.13.2 (REF-002). The JTAG Test Access Port (TAP) follows IEEE 1149.1 (REF-006).

The DM is execution-based (REF-001 appendix A.2). The harts run abstract commands and the program buffer from a small memory, the debug memory, that the DM serves on an Advanced eXtensible Interface 4 (AXI4) subordinate port. System Bus Access (SBA) reaches the system memory through an AXI4 manager port. A small block of Control and Status Registers (CSRs) on the Advanced Peripheral Bus (APB) lets SoC software see the debug state, take an interrupt when a debugger connects, and lock debug until the next reset.

**Included:**

- The JTAG TAP with a 5-bit instruction register, IDCODE, BYPASS, `dtmcs` and `dmi` (REF-001 §6.1).
- The DMI clock-domain crossing between the JTAG clock and the DM clock.
- The DM registers on the DMI (REF-001 §3.14), with the implementation profile of section 10.2:
  - run control, reset control, hart selection and the hart array mask;
  - halt and resume groups with external triggers;
  - the Access Register abstract command, the program buffer and abstract auto-execute;
  - SBA, the authentication hook, and two vendor timeout registers.
- The debug memory (debug ROM, flags, abstract-command words, program buffer, data) on the AXI4 subordinate port.
- The SBA engine on the AXI4 manager port.
- The security gate:
  - the life-cycle enable input;
  - the software lock;
  - the authentication hook;
  - the failed-attempt counter.
- The APB CSR block generated from the workbook, and the debug-event interrupt.
- The Synopsys Design Constraints (SDC) file of the IP clocks, crossings and JTAG I/O (section 17); `sdc/m_rvdbg_top.sdc` is not delivered yet (the constraints are in section 17.1).

**Excluded:**

- Debug Mode, `dcsr`, `dpc`, `dscratch0`/`dscratch1` and the `dret` instruction inside the hart (REF-001 ch.4, Sdext). The hart owns these, and the integration requirements are in section 20.
- Trigger modules (REF-001 ch.5, Sdtrig). The hart owns them. The VLSIT CVA6 cluster contains the CVA6 trigger module, which the RV32 profile builds since 2026-12-30; a CPU with `Sdtrig` = 0 gives a debugger only software breakpoints (DEP-002, TBD-005). Status 2026-12-30: the designer agreed to enable the triggers. Four `mcontrol6` triggers (execute, load and store address, actions 0 and 1) work with this DM, OpenOCD and GDB (`verification/dv_spec.md` G.12); the changes (BUG-043, BUG-044) are in the RV32 profile of VLSIT_RISCV_CPU (local `main`, commit `34f8d3a`). The pipeline profile and the 64-bit configuration keep `Sdtrig` = 0. TBD-005 is closed.
- Instruction or data trace (E-Trace, N-Trace), trace funnel and trace sinks.
- The cJTAG (IEEE 1149.7) two-wire transport, Serial Wire Debug (SWD), and USB-to-JTAG bridges.
- The Quick Access abstract command. Commands of this type end with `cmderr` = 2.
- The authentication algorithm and its key storage. The IP gives a port for an external engine (section 6.2).
- Boundary-scan cells and the boundary-scan instructions. The TAP may share pins with a boundary-scan TAP through an SoC-level TAP selector (ASM-006).
- The JTAG pads, pull resistors and voltage domain of the pins.

### 1.2 Deployment assumptions

| Item | Specification |
|---|---|
| Target SoC / product class | Open IP for many SoCs (user answer 2026-12-12). Reference integration: the VLSIT RISC-V CPU cluster (CVA6, 2 or 4 harts of RV64 per cluster, RV32 variant) on a 64-bit AXI4 interconnect (DEP-001) |
| Technology / library assumptions | Technology independent. Depth targets in FO4 (section 13.1). The 800 MHz target assumes a 40 nm low-power library, as in the VLSIT CPU synthesis (ASM-003) |
| Operating modes and workload | Interactive debug sessions: connect, halt, register and memory access, breakpoints set by the debugger in hart triggers, firmware download, SMP stop; background memory reads while harts run |
| Security / privilege context | Debug can be disabled by the life cycle (`i_ctrl_debug_en`), locked by software until reset, or gated by authentication (section 18). `PARA_GATE_HARDEN` = 1 builds a fault-injection hardened gate with 4-bit codes and a redundant checker (DEC-022). In Debug Mode a hart bypasses its Physical Memory Protection (PMP) for the debug memory, so the DM is a privileged agent |
| External dependencies | Hart Sdext support and the integration contract of section 20 (DEP-001); an SoC reset controller that serves `o_ctrl_ndmreset` and `o_ctrl_hart_rst_req`; an interconnect route for the debug memory window and the SBA manager; an optional authentication engine; a JEDEC manufacturer identity for IDCODE (ASM-001) |

### 1.3 Feature summary

| Feature ID | Feature | Required / optional | Configuration condition | Requirements |
|---|---|---|---|---|
| FEAT-001 | JTAG TAP and DTM (IDCODE, BYPASS, `dtmcs`, `dmi`) | Required | Always present | REQ-IF-001 to REQ-IF-006 |
| FEAT-002 | DMI clock-domain crossing between JTAG clock and DM clock | Required | Always present | REQ-CLK-002, REQ-IF-007 |
| FEAT-003 | Run control: halt, resume, single step, `havereset`, hart status | Required | Always present | REQ-FUNC-001 to REQ-FUNC-006 |
| FEAT-004 | Reset control: `ndmreset`, `hartreset`, halt-on-reset | Required | Always present | REQ-FUNC-007 to REQ-FUNC-009 |
| FEAT-005 | Multi-hart selection: `hartsel`, hart array mask, `haltsum0` | Required | `PARA_HART_NUM` 1 to 32 | REQ-FUNC-010, REQ-FUNC-011 |
| FEAT-006 | Abstract command Access Register (GPR, CSR, FPR) with `postexec` and `aarpostincrement` | Required | Always present | REQ-FUNC-012 to REQ-FUNC-016 |
| FEAT-007 | Program buffer with implicit `ebreak` and abstract auto-execute | Required | `PARA_PROGBUF_SIZE` 1 to 16 | REQ-FUNC-017, REQ-FUNC-018 |
| FEAT-008 | Abstract command Access Memory | Optional | `PARA_ABS_MEM_EN` = 1 | REQ-FUNC-019 |
| FEAT-009 | System Bus Access through an AXI4 manager | Optional | `PARA_SBA_EN` = 1 | REQ-FUNC-020 to REQ-FUNC-023 |
| FEAT-010 | Halt and resume groups with external triggers | Optional | `PARA_HALT_GROUP_NUM` > 0 | REQ-FUNC-024, REQ-FUNC-025 |
| FEAT-011 | Debug memory on an AXI4 subordinate (execution-based DM) | Required | Always present | REQ-IF-008 to REQ-IF-010 |
| FEAT-012 | Abstract-command and SBA timeouts set through DMI `custom0` and `custom1` | Required | Always present | REQ-ERR-003, REQ-ERR-004 |
| FEAT-013 | Debug security: life-cycle enable, software lock, authentication hook, failed-attempt counter, optional fault-injection hardened gate | Required (authentication and hardening optional) | `PARA_AUTH_EN` selects authentication; `PARA_GATE_HARDEN` selects the hardened gate | REQ-SEC-001 to REQ-SEC-008 |
| FEAT-014 | APB CSR block and debug-event interrupt | Required | Always present | REQ-REG-001 to REQ-REG-004 |
| FEAT-015 | Asynchronous wrapper halves between the DM bus ports and the NoC (section 6.6) | Optional | Integration choice: instantiate `m_rvdbg_async_dbg` and `m_rvdbg_async_noc` around `m_rvdbg_top` | REQ-CLK-004, REQ-RESET-003 |
| FEAT-016 | DM with a DMI port, and DTM with a wider DMI address and failure status, for a debug network (section 6.7) | Optional | Integration choice: `m_rvdbg_dm_top` and `m_rvdbg_dtm` instead of `m_rvdbg_top` | REQ-IF-012, REQ-IF-013 |

### 1.4 Real-world applications of the features

The user selected "open IP for many SoCs" (2026-12-12): the applications below come from the product documents of the research study ([vlsit_research_report.md](../../research/vlsit_research_report.md), sources D01 to D10) and from the host-software study ([vlsit_host_software_study.md](../../research/vlsit_host_software_study.md)).

| Feature ID | Real-world application (named system, example product) | What the application needs from the feature | Typical values | Consequence if missing or wrong | Requirements | Source |
|---|---|---|---|---|---|---|
| FEAT-001 | Board bring-up of a Linux-capable RISC-V SoC with a USB-JTAG probe and OpenOCD, as on the ESWIN EIC7700X (SiFive P550) | A TAP that OpenOCD can scan without a vendor plug-in: IR of 5 bits, IDCODE after reset, `dtmcs.version` = 1 | IR length 5; TCK up to 25 MHz on PolarFire SoC pins; TCK period at least 50 ns on RZ/Five | OpenOCD stops at "IR capture error" or "unsupported DTM version", and the board cannot be debugged | REQ-IF-001 to REQ-IF-006 | Research D01 p306, D07 p28, D05 p2471; host study HSR-01 to HSR-04 |
| FEAT-002 | Every JTAG-debugged SoC: the probe clock is unrelated to the core clock, for example ESP32-C6 USB-JTAG or a 4-pin JTAG header | Every DMI scan crosses from TCK to the core clock without data corruption | TCK 1 to 50 MHz against a 100 to 800 MHz system clock | Random corruption of register and memory values during download, or a hang of the DMI | REQ-CLK-002 | Research §5.2 rank 5 (R01 `dmi_cdc.sv`) |
| FEAT-003 | GDB `break`, `continue`, `step` on a microcontroller such as the Renesas R9A02G021 or the Raspberry Pi RP2350 RISC-V cores | Halt within a bounded time, resume with acknowledge, single step through `dcsr.step` | Halt latency well below the 1 s poll period of OpenOCD; 4 hardware breakpoints per hart | GDB cannot stop the program, or reports the target as running after `continue` | REQ-FUNC-001 to REQ-FUNC-006 | Research §5.2 rank 1, 2 (9/9 families) |
| FEAT-004 | Debugging the first instruction after reset of boot ROM code, as with OpenOCD `reset halt` on EIC7700X and RZ/Five | Halt on reset exit and a reset of all harts that keeps the DM alive | Halt before instruction 1 (0 instructions executed) after reset; `ndmreset` held until the SoC reset controller reports done; `havereset` seen within 3 CLK-DM cycles | Boot code runs before the debugger can stop it; the debug session is lost at every reset | REQ-FUNC-007 to REQ-FUNC-009 | Research §5.2 rank 8 (6/6 families), D05 p341, D06 Table 3-4 |
| FEAT-005 | SMP Linux debug on a 4-hart application cluster (EIC7700X has 4 P550 harts; PolarFire SoC has 5 harts) | Per-hart status, selection of any hart, halt of several harts with one write | 1 to 32 harts; status of all harts in one `haltsum0` read | OpenOCD cannot examine harts beyond the first, so SMP debug is impossible | REQ-FUNC-010, REQ-FUNC-011 | Research §5.2 rank 17 (5/7 families), D01, D07 |
| FEAT-006 | GDB `info registers` and `p $mstatus` on any target | Read and write of GPR, CSR and FPR registers of a halted hart | 32 GPR, up to 4096 CSR addresses, 32 FPR; 32-bit and 64-bit | OpenOCD fails `examine` because it reads registers first on connect | REQ-FUNC-012 to REQ-FUNC-016 | Research §5.2 rank 4 (6/6 families); host study HSR-09 |
| FEAT-007 | Firmware download and cache maintenance (fence.i after download) on execution-based DMs such as EIC7700X (16 words) and RZ/Five | A program buffer that runs debugger instructions in the hart, and auto-execute for fast block transfer | 2 to 16 words in products; auto-execute about doubles download speed | No CSR access beyond Access Register, no instruction cache flush, slow download | REQ-FUNC-017, REQ-FUNC-018 | Research §5.2 rank 7, 10 (8/8 and 6/6 families), D01 p324 |
| FEAT-008 | Memory access on a DM without SBA and with a small program buffer, as on the Renesas R9A02G021 | Memory read and write by an abstract command | 8 to 64-bit accesses | Only needed when progbuf and SBA are both missing; rare (1/5 families) | REQ-FUNC-019 | Research §5.2 rank 27, D04 p95 |
| FEAT-009 | Live variable watch and Real-Time Transfer (RTT) log of a running motor-control or networking firmware, as in SEGGER J-Link and OpenOCD `rtt` on RISC-V MCUs | Memory and peripheral reads while the harts keep running | 8 to 64-bit accesses; one read per DMI scan pair | The firmware must be halted to read memory, which breaks real-time loops (for example a motor control period of 50 µs) | REQ-FUNC-020 to REQ-FUNC-023 | Research §5.2 rank 18 (5/7 families); host study HSR-13 |
| FEAT-010 | Stopping all harts of an SMP cluster and a neighbouring DSP together on a breakpoint, as with the halt groups of EIC7700X | All harts in a group halt within a few cycles of the first one; a cross-trigger to another DM | 1 halt group and 1 resume group in D01; this IP up to 31 groups | The other harts keep running and change shared memory after the breakpoint, which hides the bug | REQ-FUNC-024, REQ-FUNC-025 | Research §5.2 rank 14, 19, D01 p325 |
| FEAT-011 | Every execution-based DM (EIC7700X, RZ/Five, PolarFire SoC, PULP riscv-dbg) | A debug ROM at the halt address and flags the hart can poll | ROM at 0x800, flags at 0x400 in a 4 KiB window | A hart cannot enter or leave Debug Mode, so no command can run | REQ-IF-008 to REQ-IF-010 | Research §6.2 (5/5 families) |
| FEAT-012 | A hart that hangs in a wrong program buffer, or an AXI target that never responds, during a production test with OpenOCD | The DM reports an error instead of staying busy forever | Default limit 0xFFFF_FFFF cycles, about 5.4 s at 800 MHz | OpenOCD waits until its own command timeout (2 s by default) and loses the target | REQ-ERR-003, REQ-ERR-004 | User answer 2026-12-12; host study HSR-17 |
| FEAT-013 | Production devices that must close the debug port, as RP2350 (OTP debug key), ESP32-C6 (eFuse) and Renesas (ID authentication) | Disable by life cycle or software after secure boot, and optional challenge-response unlock | Lock effective 2 CLK-DM cycles after the `o_apb_pready` cycle of the APB write, before the first untrusted instruction runs; 16-bit counter of failed attempts | Field attackers read keys and firmware through JTAG | REQ-SEC-001 to REQ-SEC-006 | Research §5.2 rank 9, 16 (4/4 and 4/5 families), D02 p89, D03 p73, D04 p52 |
| FEAT-014 | Firmware that pauses a watchdog or logs the event when a debugger connects, as required by the watchdog notes of R9A02G021 and RZ/Five | A status and an interrupt that tell software that a debugger is attached | 1 interrupt line for 4 events; status readable in 1 APB access (2 CLK-DM cycles) | The watchdog resets the SoC during a debug session (false reset) | REQ-REG-001 to REQ-REG-004 | Research §7 (safety, D04 p65-66, D05 p2419) |

## 2. Normative references and precedence

### 2.1 Normative references

| Ref ID | Document and revision | Applicable clauses | Authority / notes |
|---|---|---|---|
| REF-001 | The RISC-V Debug Specification, version 1.0 (ratified), PDF sha256 ce2787b2…fc8, converted to `reference/md_doc/vlsit_riscv_debug_spec_1_0.md` of the specification skill | §3.1 to §3.14 (DM), §6.1 (JTAG DTM), appendix A.2 (execution-based DM), A.3 (DMI signals) | Protocol authority for DM, DMI and DTM behavior and for every DMI register |
| REF-002 | RISC-V External Debug Support, version 0.13.2, PDF sha256 f203abb9…de1, converted to `vlsit_riscv_debug_spec_0_13_2.md` | §3, §6 | Compatibility target for debuggers that implement 0.13.2 |
| REF-003 | VLSIT RTL Design Rules v2, VLSIT_RTL_Design_Rule.md (same folder as this template) | All applicable rules | Mandatory RTL coding, hierarchy, reset, CDC, and naming baseline |
| REF-004 | IEEE 1800-2017 SystemVerilog | Synthesizable subset | Subject to REF-003 and selected frontend support |
| REF-005 | VLSIT CSR Specification Template workbook, project copy `VLSIT_RISCV_DEBUG_CSR.xlsx` (this folder), sheet `CSR` | Configuration and register definition sheets for this IP | Sole authority for the APB register interface, register map, fields, access types, and reset values (Section 11) |
| REF-006 | IEEE Std 1149.1-1990 (with 1149.1a-1993), Test Access Port and Boundary-Scan Architecture, user-supplied copy converted to `vlsit_jtag_ieee_1149_1_1990.md` (not redistributable) | §3.3 to §3.6 (TAP pins), §5.1 to §5.3 (TAP controller), §6.1, §6.2 (instruction register), §7.12 (IDCODE), §8 (test data registers), §9.1 (BYPASS) | Authority for the TAP controller and the IDCODE and BYPASS registers. REF-001 refers to the current revision; the TAP state machine is unchanged in substance (ASM-007) |
| REF-007 | AMBA AXI and ACE Protocol Specification, ARM IHI 0022H, converted to `vlsit_axi_amba_axi_ihi0022h.md` (not redistributable) | A3.1 to A3.4, A7.2 | Authority for both AXI4 ports |
| REF-008 | AMBA APB Protocol Specification, APB4 profile as built by APB-CSR-Generator (`reference/vlsit_csr_generator.md`) | Generator behavior table | Authority for the APB CSR port |
| REF-009 | RISC-V Debug research study of this IP: `research/vlsit_research_report.md` and `research/vlsit_host_software_study.md` (030 repository, commit 9d89ec4) | §5 to §8; HSR-01 to HSR-20 | Product requirements, host-software compatibility rules and application data |
| REF-010 | JEDEC JEP106 Standard Manufacturer's Identification Code (current issue) | Bank and code of the manufacturer | Value of the IDCODE manufacturer field (ASM-001) |

### 2.2 Source-of-truth and conflict handling

1. REF-001 defines the DM, DMI and DTM behavior for the implementation profile of section 10.2. REF-006 defines the TAP controller and REF-007 the AXI4 ports.
2. Approved product requirements and decisions (section 20) define product-specific behavior.
3. This specification defines the IP contract and shall remain consistent with the selected protocols and the VLSIT RTL Design Rules v2.
4. REF-003 is the mandatory RTL coding, hierarchy, reset, CDC, and naming baseline. If a proposed requirement conflicts with it, revise the specification requirement or choose a compliant implementation; do not create a local RTL exception.
5. REF-005 is the only place where APB CSRs are specified. The DMI registers of the DM are defined by REF-001 §3.14; this document states only which optional fields exist and their constant values, by section reference (DEC-001).
6. The exact protocol revisions, roles and optional signals are recorded in section 2.3. No signal absent from the selected profile is a port.
7. Conflicts are resolved by an explicit product decision in section 20.

**Naming rule:** the default naming rule of vlsit-rtl-generator, VLSIT RTL Design Rules v2 section 2, path `tools/.claude/skills/vlsit-asic-ip-microspec/reference/templates/VLSIT_RTL_Design_Rule.md`, version 2 (rule R-026; user answer "A: VLSIT v2", 2026-12-12). Two ports of the same protocol carry the interface name after the protocol tag (`i_axi_dmem_*`, `o_axi_sba_*`), by analogy with NAM-10 (DEC-002).

### 2.3 Compliance declaration

| Standard | Revision / profile | Role implemented | Options | Deviations |
|---|---|---|---|---|
| RISC-V Debug Specification (REF-001) | 1.0; DM `version` = 3; DTM `version` = 1; also accepted by 0.13.2 debuggers (REF-002) | Debug Module, DMI, JTAG DTM | Execution-based; Access Register; Access Memory optional; progbuf 1 to 16 with `impebreak` = 1; SBA optional; hart array mask; halt/resume groups optional; authentication optional | No Quick Access; no `keepalive`; no `confstrptr`; `stickyunavail` = 0; `relaxedpriv` = 0; `errinfo` = 0 (not implemented). `dtmhardreset` does not abandon an outstanding DMI access: the DTM reports busy until the late response has arrived and is discarded (DEC-006). `sbbusyerror` is also set by a read of `sbaddress` while `sbbusy` = 1, where REF-001 names only writes (REQ-FUNC-023). A write of `haltreq` = 0 while `busy` = 1 is ignored, where REF-001 §3.14.2 forbids only the write of 1 (REQ-FUNC-016). Triggers and Sdext are in the hart |
| IEEE 1149.1 (REF-006) | 1990 with 1149.1a-1993 | TAP of a component | TRST* pin; IDCODE register; 5-bit IR | Only BYPASS and IDCODE of the public instructions; no boundary-scan register, so the component alone is not a complete 1149.1 device (DEC-003) |
| AMBA AXI4 (REF-007) | IHI 0022H, AXI4 | Debug memory: subordinate; SBA: manager | ID, LEN, SIZE, BURST, LOCK, CACHE, PROT, QOS, REGION; no USER; no AXI5 or ATOP | Exclusive access is not supported: OKAY response (REF-007 A7.2) |
| AMBA APB4 (REF-008) | APB4 as built by APB-CSR-Generator | Completer | PSTRB, PPROT, PSLVERR | Full-word writes only (generator limit) |

## 3. Requirements and traceability

| ID | Requirement using shall/should/may | Source | Applies to | Verification method |
|---|---|---|---|---|
| REQ-IF-001 | The TAP controller shall implement the 16-state controller of REF-006 Figure 5-1; every transition shall use TMS sampled at the rising edge of TCK, and TDO shall change only on the falling edge of TCK. | REF-006 §3.3.1, §3.5.1, §5.1.1 | All | Simulation (TEST-001), SVA-001 |
| REQ-IF-002 | The TAP shall enter Test-Logic-Reset asynchronously when `i_rst_n_tck` is 0, at power-on through `i_rst_n_dm`, and after five TCK rising edges with TMS = 1; no system reset other than these shall initialize it. | REF-006 §3.6.1, §5.3.1 | All | Simulation (TEST-001) |
| REQ-IF-003 | The instruction register shall be 5 bits, shall load the binary 00001 (IDCODE) in Test-Logic-Reset, shall capture 00001 in Capture-IR, and shall select BYPASS for every unimplemented code. | REF-001 §6.1.2; REF-006 §6.1.1 | All | Simulation (TEST-001) |
| REQ-IF-004 | The IDCODE register shall be 32 bits with the value `PARA_IDCODE`, whose bit 0 shall be 1. | REF-006 §7.12.1; REF-001 §6.1.3 | All | Elaboration check, simulation |
| REQ-IF-005 | `dtmcs` shall report `version` = 1, `abits` = `PARA_DMI_ABITS` of `m_rvdbg_dtm` (7 in `m_rvdbg_top`), `idle` = 2 and `errinfo` = 0; `dmireset` shall clear the sticky `dmistat`; `dtmhardreset` shall clear the DTM state, including the last address, data and op that a `dmi` capture returns, and discard a response still in flight. | REF-001 §6.1.4 | All | Simulation (TEST-002, TEST-025) |
| REQ-IF-006 | `dmi` shall be `PARA_DMI_ABITS` + 34 bits (address, 32-bit data, 2-bit op), 41 bits in `m_rvdbg_top`. A scan that starts an operation (op 1 or 2) while a previous one is outstanding shall be ignored and shall set the sticky busy status 3 at Update-DR; a nop scan shall not set it; with `PARA_DMI_ERR_EN` = 0, the value in `m_rvdbg_top`, the DTM shall never return status 2 (REQ-IF-012 for the value 1). | REF-001 §6.1.5; DEC-023 | All | Simulation (TEST-004) |
| REQ-IF-007 | Every DMI request shall reach the DM exactly once and every response shall reach the DTM exactly once, through the two-phase crossing of section 7.2. | REF-001 §3.1, A.3 | All | Simulation, CDC analysis |
| REQ-IF-008 | The AXI4 debug memory subordinate shall serve the 4 KiB debug window of section 9 with bursts of type FIXED, INCR and WRAP of 1 to 256 beats and any AxSIZE up to the data width, return OKAY for every access, and ignore AxLOCK, AxCACHE, AxPROT, AxQOS and AxREGION. | REF-007 A3.4, A7.2 | All | Protocol checker, simulation (TEST-019, TEST-020) |
| REQ-IF-009 | Writes to the debug ROM, the abstract-command words, the program buffer and unmapped offsets shall be ignored; reads of unmapped offsets shall return 0. | DEC-004 | All | Simulation (TEST-020) |
| REQ-IF-010 | The debug ROM shall start at offset 0x800 (halt entry) with the exception entry at 0x808 and shall implement the park loop of REF-001 A.2. | REF-001 A.2; DEP-001 | All | Simulation with the hart model and with the VLSIT CPU (TEST-005) |
| REQ-IF-011 | The SBA manager shall issue single-beat INCR transactions with ID 0, AxSIZE equal to the access size, the byte strobes of the addressed bytes, AxCACHE = 0000 and AxPROT = `PARA_SBA_AXPROT`, and shall have at most one transaction outstanding. | REF-001 §3.10; REF-007 A3.4 | `PARA_SBA_EN` = 1 | Protocol checker, simulation (TEST-011 to TEST-014) |
| REQ-IF-012 | With `PARA_DMI_ERR_EN` = 1 a DMI response with op 2 shall set the sticky `dmistat` = 2; it shall stay until a `dmi` capture has shown it and a `dmireset` follows, or until `dtmhardreset` or the DMI reset; a failure that was shown and cleared shall not be reported again. | REF-001 §6.1.4, §6.1.5; DEC-040 | FEAT-016 | Simulation (TEST-040) |
| REQ-IF-013 | `m_rvdbg_dm_top` shall give, through its DMI port, the same DM behavior as `m_rvdbg_top` through JTAG. | DEC-040 | FEAT-016 | Simulation (TEST-041) |
| REQ-FUNC-001 | Writing `haltreq` = 1 shall assert `o_ctrl_hart_debug_req` of every selected hart that exists and is available, and the request shall stay asserted until the hart is halted or the debugger writes `haltreq` = 0. | REF-001 §3.5, §3.14.2 | All | Simulation (TEST-005) |
| REQ-FUNC-002 | The halted flag of a hart shall be 1 (`dmstatus` reports it one CLK-DM cycle later, because the summaries are registered) from the second CLK-DM cycle after the W handshake of its HALTED write until the second cycle after the W handshake of its RESUMING write (DEC-027). With `PARA_DMEM_WR_SPLIT` = 1, the lower 32-bit lane of a 64-bit beat with strobes in both lanes takes effect one cycle earlier (DEC-025). | REF-001 A.2 | All | Simulation (TEST-005, TEST-006) |
| REQ-FUNC-003 | Writing `resumereq` = 1 while `haltreq` = 0 shall clear `resumeack` of every selected halted hart and set its RESUME flag; `resumeack` shall be set when the hart writes the RESUMING word. `resumereq` shall be ignored while `haltreq` = 1 is written in the same access. | REF-001 §3.5, §3.14.2 | All | Simulation (TEST-006, TEST-026) |
| REQ-FUNC-004 | `dmstatus` shall report the all/any summaries of `halted`, `running`, `unavail`, `nonexistent`, `resumeack` and `havereset` over the selected harts, with `version` = 3, `authenticated`, `authbusy`, `hasresethaltreq` = 1, `impebreak` = 1 and `ndmresetpending`; a hart is counted in exactly one of `halted`, `running` and `unavail` (an unavailable hart is not halted, BUG-032). | REF-001 §3.14.1 | All | Simulation, register test |
| REQ-FUNC-005 | `havereset` of a hart shall be set when the hart is in reset for any cause and shall be cleared only by `ackhavereset`. | REF-001 §3.2, §3.4 | All | Simulation (TEST-016, TEST-017) |
| REQ-FUNC-006 | Single step shall be supported by `dcsr.step` of the hart, written through Access Register, followed by a resume. | REF-001 §4.5 | All | Simulation with the VLSIT CPU |
| REQ-FUNC-007 | `ndmreset` shall drive `o_ctrl_ndmreset` as a level, and `ndmresetpending` shall follow `i_sts_ndmreset_pending`; neither shall reset the DM, the DTM or the DMI. | REF-001 §3.2 | All | Simulation (TEST-016) |
| REQ-FUNC-008 | `hartreset` shall drive `o_ctrl_hart_rst_req` of every selected hart as a level. | REF-001 §3.2, §3.14.2 | All | Simulation (TEST-017) |
| REQ-FUNC-009 | A hart with `resethaltreq` set shall have `o_ctrl_hart_debug_req` asserted while it is in reset and until it halts, so that it halts before executing its first instruction. | REF-001 §3.14.2 | All | Simulation (TEST-016) |
| REQ-FUNC-010 | Hart selection shall decode `hartsello` (`hartselhi` reads 0) and the hart array mask (`hasel`, `hawindowsel`, `hawindow`); harts at or above `PARA_HART_NUM` shall be nonexistent. | REF-001 §3.3, §3.14.2, §3.14.4, §3.14.5 | All | Simulation (TEST-027) |
| REQ-FUNC-011 | `haltsum0` shall report the halted state of harts 0 to 31 (an unavailable hart reads 0, BUG-032); `haltsum1` to `haltsum3` shall read 0. | REF-001 §3.14.18 to §3.14.21 | All | Register test |
| REQ-FUNC-012 | Access Register shall support GPR (`regno` 0x1000 to 0x101F), CSR (0x0000 to 0x0FFF) and FPR (0x1020 to 0x103F), with `transfer`, `write`, `postexec` and `aarpostincrement`. | REF-001 §3.7.1.1 | All | Simulation (TEST-007) |
| REQ-FUNC-013 | `aarsize` 2 shall be accepted; `aarsize` 3 shall be accepted when `PARA_XLEN` = 64; with `transfer` = 1, other `aarsize` values and other `regno` ranges shall end with `cmderr` = 2 without hart activity (with `transfer` = 0 neither `aarsize` nor `regno` is checked); other `cmdtype` values shall end with `cmderr` = 2. | REF-001 §3.7.1.1 | All | Simulation (TEST-009) |
| REQ-FUNC-014 | A command for a hart that is not halted shall end with `cmderr` = 4 without hart activity. | REF-001 §3.14.6 | All | Simulation (TEST-009) |
| REQ-FUNC-015 | An exception in the hart while it runs a command shall end the command with `cmderr` = 3. | REF-001 §3.7, A.2 | All | Simulation (TEST-008) |
| REQ-FUNC-016 | A write to `abstractcs` while `busy` = 1 shall set `cmderr` = 1 if `cmderr` was 0 (BUG-030; its write-1-to-clear still applies). A write to `command`, `abstractauto`, `data` or `progbuf`, or a read of `data` or `progbuf`, while `busy` = 1 shall set `cmderr` = 1 if `cmderr` was 0 and shall not change the register; writes of `hartsel`, `haltreq`, `resumereq`, `ackhavereset`, `setresethaltreq` and `clrresethaltreq` while `busy` = 1 shall be ignored. | REF-001 §3.14.2, §3.14.6 | All | Simulation (TEST-009) |
| REQ-FUNC-017 | The program buffer shall have `PARA_PROGBUF_SIZE` words followed by an implicit `ebreak`. | REF-001 §3.8 | All | Simulation (TEST-010) |
| REQ-FUNC-018 | `abstractauto` shall re-execute the last command after a DMI access to an enabled `data` or `progbuf` word while `cmderr` = 0. | REF-001 §3.14.8 | All | Simulation (TEST-010, TEST-029) |
| REQ-FUNC-019 | When `PARA_ABS_MEM_EN` = 1, Access Memory shall support `aamsize` up to `PARA_XLEN`, `write` and `aampostincrement`; `aamvirtual` = 1 shall end with `cmderr` = 2. | REF-001 §3.7.1.3 | `PARA_ABS_MEM_EN` = 1 | Simulation (TEST-031) |
| REQ-FUNC-020 | SBA shall support 8, 16 and 32-bit accesses, 64-bit accesses when `PARA_AXI_DATA_W` = 64, `sbreadonaddr`, `sbreadondata` and `sbautoincrement`. | REF-001 §3.10, §3.14.22 | `PARA_SBA_EN` = 1 | Simulation (TEST-011, TEST-012, TEST-028) |
| REQ-FUNC-021 | A misaligned SBA address shall end with `sberror` = 3 and an unsupported size with `sberror` = 4, without a bus transaction. | REF-001 §3.14.22 | `PARA_SBA_EN` = 1 | Simulation (TEST-013) |
| REQ-FUNC-022 | An AXI DECERR shall set `sberror` = 2 and an AXI SLVERR shall set `sberror` = 7. | REF-001 §3.14.22; REF-007 A3.4 | `PARA_SBA_EN` = 1 | Simulation (TEST-013) |
| REQ-FUNC-023 | A DMI access (read or write) to `sbaddress` or `sbdata` while `sbbusy` = 1 shall set `sbbusyerror` and shall not start an access. | REF-001 §3.14.22 | `PARA_SBA_EN` = 1 | Simulation (TEST-012) |
| REQ-FUNC-024 | When any hart of halt group g > 0 halts, or when an external trigger input of group g fires, every hart of group g shall receive a halt request within 3 cycles of `i_clk_dm`, and every external trigger output of group g shall pulse. | REF-001 §3.6, §3.14.17 | `PARA_HALT_GROUP_NUM` > 0 | Simulation (TEST-018) |
| REQ-FUNC-025 | When a resume request resumes a hart of resume group g > 0, every halted hart of group g shall be resumed. | REF-001 §3.6, §3.14.17 | `PARA_HALT_GROUP_NUM` > 0 | Simulation (TEST-018) |
| REQ-ERR-001 | An unimplemented DMI address shall read 0 and ignore writes, with op status 0. | REF-001 §3.14 | All | Register test |
| REQ-ERR-002 | Abstract and SBA errors shall stay set until the debugger clears them by writing 1 to `cmderr` or `sberror`; no new command or SBA access shall start while the error is set. | REF-001 §3.14.6, §3.14.22 | All | Simulation |
| REQ-ERR-003 | When an abstract command has been busy for `custom0` CLK-DM cycles without completing (0 disables), it shall end with `cmderr` = 3; `busy` lasts exactly `custom0` cycles. | DEC-007; user answer 2026-12-12 | All | Simulation (TEST-015) |
| REQ-ERR-004 | When an SBA transaction exceeds the value of DMI `custom1` (in `i_clk_dm` cycles, 0 disables), the timeout shall fire in transaction cycle `custom1` + 1, where cycle 1 is the first cycle in which `sbbusy` = 1, and `sberror` = 1 shall be visible in the next cycle; the response of that cycle wins (OP-020), and the manager shall wait for and discard the late response while `sbbusy` stays 1. | DEC-007 | `PARA_SBA_EN` = 1 | Simulation (TEST-014) |
| REQ-SEC-001 | While `i_ctrl_debug_en` is not asserted (0, or any value other than the open code 4'b1010 when `PARA_GATE_HARDEN` = 1), the software lock is set or the gate alarm is set, `authenticated` shall be 0, every DM register except those of REF-001 §3.12 shall read 0 and ignore writes, `o_ctrl_hart_debug_req`, `o_ctrl_hart_rst_req`, `o_ctrl_ndmreset` and `o_ctrl_ext_trigger` shall be 0, and no SBA access shall start. | REF-001 §3.12; DEC-009 | All | Simulation (TEST-022) |
| REQ-SEC-002 | When debug becomes disabled or locked while harts are halted, the DM shall set the RESUME flag of every halted hart so that they leave Debug Mode, and shall end any running command. | DEC-009 | All | Simulation (TEST-022) |
| REQ-SEC-003 | Writing 1 to `rvdbg_lock.lock_set` shall set the software lock, which only `i_rst_n_dm` clears. | User answer 2026-12-12; DEC-008 | All | Simulation (TEST-022) |
| REQ-SEC-004 | When `PARA_AUTH_EN` = 1, `authenticated` shall equal the decoded `i_auth_ok` (1, or the code 4'b1010 when `PARA_GATE_HARDEN` = 1) gated by the debug gate; a DMI write of `authdata` shall pulse `o_auth_wr_valid` with the data, and a DMI read of `authdata` shall return `i_auth_rd_data` and pulse `o_auth_rd_valid`. | REF-001 §3.12, §3.14.16 | `PARA_AUTH_EN` = 1 | Simulation (TEST-021) |
| REQ-SEC-005 | When `PARA_AUTH_EN` = 0, `authenticated` shall equal the enable gated by the lock, and `authdata` shall read 0. | REF-001 §3.12 | `PARA_AUTH_EN` = 0 | Simulation |
| REQ-SEC-006 | `i_auth_fail` shall increment the saturating counter `rvdbg_auth_cnt.fail_cnt` and set `rvdbg_irq_raw.auerr`. | User answer 2026-12-12 | `PARA_AUTH_EN` = 1 | Simulation (TEST-021) |
| REQ-SEC-007 | When `PARA_GATE_HARDEN` = 1, `i_ctrl_debug_en` and `i_auth_ok` shall be 4-bit codes: only 4'b1010 shall permit debug or authenticate, and every other value, including a value seen while the bits change, shall act as 0; the synchronized enable shall equal 4'b1010 in two consecutive CLK-DM cycles before the gate opens (DEC-035, BUG-028). | DEC-022 | `PARA_GATE_HARDEN` = 1 | Simulation (TEST-036) |
| REQ-SEC-008 | When `PARA_GATE_HARDEN` = 1, the software lock shall be held as a 4-bit code and the debug gate as a pair of complementary registers; a lock code other than unlocked (4'b0101) or locked (4'b0000), or a pair that is not complementary, shall set a sticky alarm within 2 CLK-DM cycles that closes the gate until RST-DM and drives `o_sec_alarm` and `rvdbg_sts.gate_alarm`; the gate output shall be open only while the pair is complementary and the alarm is 0 (DEC-035, BUG-027). When `PARA_GATE_HARDEN` = 0 both shall be 0. | DEC-022 | All | Simulation with fault forcing (TEST-037) |
| REQ-REG-001 | The APB CSR block shall be generated by APB-CSR-Generator from REF-005 and shall be synchronous to `i_clk_dm`. | REF-005; R-030 | All | Generator run, lint |
| REQ-REG-002 | `rvdbg_irq_raw` events shall be set on: `dmactive` 0 to 1 (`conn`), `dmactive` 1 to 0 (`disc`), an authentication failure (`auerr`), and `sberror` becoming non-zero (`sberr`), and on the rising edge of the matching `rvdbg_irq_inj` bit. | User answer 2026-12-12 | All | Simulation (TEST-023) |
| REQ-REG-003 | `o_int_rvdbg` shall be the registered OR (1 CLK-DM cycle) of `rvdbg_irq_sts`, which is `rvdbg_irq_raw` AND `rvdbg_irq_en`. | R-040 | All | Simulation (TEST-023) |
| REQ-REG-004 | `rvdbg_version` shall be driven by tie cells through `m_vlsit_tie` with version 1.0. | R-067 | All | Lint, register test |
| REQ-CLK-001 | The IP shall have two asynchronous clock domains, CLK-TCK (`i_clk_tck`) and CLK-DM (`i_clk_dm`); the DM, both AXI4 ports, the APB port and all hart signals shall be synchronous to CLK-DM. | User answer 2026-12-12 | All | CDC analysis |
| REQ-CLK-002 | The DMI shall cross between CLK-TCK and CLK-DM only through two instances of `m_vlsit_ahs2_top` with 2-stage synchronizers. | User answer 2026-12-12; DEC-005 | All | CDC analysis (CDC-001, CDC-002) |
| REQ-CLK-003 | Every asynchronous input bit (`i_ctrl_debug_en`, `i_sts_hart_in_rst`, `i_sts_hart_unavailable`, `i_sts_ndmreset_pending`, `i_ctrl_ext_trigger`) shall be synchronized by a 2-stage library synchronizer in CLK-DM. | REF-003 | All | CDC analysis |
| REQ-CLK-004 | When the asynchronous wrapper is used, every signal between `m_rvdbg_async_dbg` (CLK-DM) and `m_rvdbg_async_noc` (CLK-NOC) shall belong to a 2-phase bundled-data channel; the two halves shall work with any ratio of the two clocks. | Designer request 2026-12-23; DEC-036 | FEAT-015 | CDC analysis (CDC-005, CDC-006); simulation (TEST-038) |
| REQ-RESET-001 | `i_rst_n_dm` shall reset all CLK-DM state, including the software lock and the failed-attempt counter; `i_rst_n_tck` AND `i_rst_n_dm` shall reset the CLK-TCK state of the TAP (TAP controller, IR, scan registers, TDO), and `i_rst_n_dm` alone shall reset the CLK-TCK state of the DMI path (FSM dmi, sequence bit, request and response registers and `dmistat` of the DTM, and the CLK-TCK halves of both DMI crossings), so that a TRST*-only reset neither loses nor duplicates a DMI access (DEC-035, BUG-026). Each reset shall assert asynchronously and release synchronously to its clock through `m_vlsit_rst_sync`. | REF-003; user answer 2026-12-12 | All | Reset test, RDC analysis |
| REQ-RESET-002 | `dmactive` = 0 shall return every DM register and the abstract and SBA state to reset, except the state listed in section 7.3, while the AXI handshakes in flight complete. | REF-001 §3.14.2 | All | Simulation (TEST-030) |
| REQ-RESET-003 | A NoC reset (`i_rst_n_noc` = 0) shall not reset any state of the asynchronous wrapper or of the DM. It shall leave no AXI or APB access of the DM pending: an access of the NoC in flight is completed in the DM and its response is discarded, and an SBA access in flight ends with SLVERR (`sberror` = 7). | Designer request 2026-12-23; DEC-036 | FEAT-015 | Simulation (TEST-039), RDC analysis (RDC-003, RDC-004) |
| REQ-PARAM-001 | Illegal parameter values shall stop elaboration with a message. | REF-003 | All | Elaboration test |
| REQ-PERF-001 | A DMI register access shall return its response to CLK-TCK in time for a Capture-DR that follows 2 Run-Test/Idle cycles (`dtmcs.idle` = 2) when f(CLK-DM) is at least 8 times f(CLK-TCK). | DEC-006 | All | Simulation (TEST-002) |
| REQ-DFT-001 | When `i_dft_scan_mode` = 1, the reset synchronizers shall be bypassed and the debug enable shall be forced to 0. | User answer 2026-12-12 | All | DFT rule check |
| REQ-PD-001 | The IP shall deliver an SDC file with the clocks, the asynchronous clock groups, the `set_max_delay` constraints of the DMI bundled data and the JTAG I/O delays of section 17 (`sdc/m_rvdbg_top.sdc`, with a maximum delay between the clocks in place of asynchronous clock groups, EXC-001). | User answer 2026-12-12 | All | SDC review |

## 4. Features and configurations

| Configuration ID | Enabled features | Disabled features | Interfaces / widths | Intended use | Verification target |
|---|---|---|---|---|---|
| CFG-BASE | FEAT-001 to FEAT-007, FEAT-009 to FEAT-014 without authentication | Access Memory, authentication | `PARA_HART_NUM` 4, `PARA_XLEN` 64, AXI address 64, AXI data 64, progbuf 2, 4 halt groups, 2 external triggers | Reference integration with the VLSIT CVA6 cluster | Full regression, OpenOCD connection test |
| CFG-RV32 | As CFG-BASE | As CFG-BASE | `PARA_HART_NUM` 1, `PARA_XLEN` 32, AXI address 32, AXI data 32, progbuf 2 | Single-hart RV32 microcontroller | Regression subset; SBA 64-bit access must be rejected |
| CFG-MAX | All features including authentication and Access Memory | None | `PARA_HART_NUM` 32, `PARA_XLEN` 64, AXI data 64, progbuf 16, 31 halt groups, 16 external triggers | Largest legal instance, timing and area bound | Elaboration, lint, synthesis, regression subset |
| CFG-MIN | FEAT-001 to FEAT-007, FEAT-011, FEAT-012, FEAT-013 without authentication, FEAT-014 | SBA, halt groups, Access Memory, authentication | `PARA_HART_NUM` 1, `PARA_XLEN` 32, AXI data 32, progbuf 1 | Smallest DM; memory access only through the program buffer | Elaboration, lint, regression subset |

Optional features:

- **SBA (`PARA_SBA_EN` = 0):** the AXI4 manager ports stay in the port list. Every output, valid and ready included, is tied to 0 by one `m_vlsit_tie` instance (`gen_no_sba.u_tie_sba`). `sbcs`, `sbaddress*` and `sbdata*` read 0 (`sbversion` = 0, `sbasize` = 0 and all `sbaccess*` bits 0), so the debugger sees that SBA is absent (REF-001 §3.14.22). The SBA engine is not elaborated.
- **Halt groups (`PARA_HALT_GROUP_NUM` = 0):** `dmcs2` reads 0 and ignores writes; `o_ctrl_ext_trigger` is tied to 0; `i_ctrl_ext_trigger` is ignored.
- **External triggers (`PARA_EXT_TRIGGER_NUM` = 0):** the trigger ports keep a width of 1; the output is tied to 0 and the input is ignored.
- **Authentication (`PARA_AUTH_EN` = 0):** the authentication outputs are tied to 0 and the inputs are ignored. `authdata` reads 0 and `rvdbg_auth_cnt.fail_cnt` stays 0.
- **Hardened gate (`PARA_GATE_HARDEN` = 0):** `i_ctrl_debug_en` and `i_auth_ok` are 1 bit, the lock and the gate are single flops, and `o_sec_alarm` and `rvdbg_sts.gate_alarm` are tied to 0.
- **Access Memory (`PARA_ABS_MEM_EN` = 0):** `cmdtype` 2 ends with `cmderr` = 2.

Illegal combinations stop elaboration (section 8). The only illegal feature combination is `PARA_EXT_TRIGGER_NUM` > 0 with `PARA_HALT_GROUP_NUM` = 0. `PARA_XLEN` = 64 with `PARA_AXI_DATA_W` = 32 is legal: SBA then has no 64-bit access. `PARA_XLEN` = 32 with `PARA_AXI_DATA_W` = 64 is also legal: the hart issues 32-bit accesses on a 64-bit bus.

## 5. Architecture

### 5.1 Overview and block responsibilities

The IP has two clock domains:

- **TCK domain:** the TAP and the TCK half of the DMI crossing.
- **DM domain:** everything else.

The parts work as follows:

- **DMI path:** the DTM turns each `dmi` scan into one DMI request. The request crosses into CLK-DM, where `m_rvdbg_dm_ctrl` executes it in two cycles, and the response crosses back.
- **Debug memory:** the harts reach it through the AXI4 subordinate of `m_rvdbg_dm_mem`. It holds the debug ROM, the per-hart flags, and the instruction words that `m_rvdbg_dm_ctrl` writes for each abstract command.
- **SBA:** `m_rvdbg_sba` executes SBA accesses on the AXI4 manager.
- **Security and software visibility:** `m_rvdbg_sec` holds the security gate, the interrupt events and the counters. It connects them to the generated APB CSR block `m_vlsit_csr_rvdbg`.

| Block | Responsibility | Inputs / outputs | Clock/reset domain | State or storage |
|---|---|---|---|---|
| `u_dtm` (`m_rvdbg_dtm`) | TAP controller, instruction register, IDCODE, BYPASS, `dtmcs`, `dmi` shift register, DMI request launch, response capture, busy and hard reset | JTAG pins; DMI request to `u_dmi_req_cdc`; DMI response from `u_dmi_resp_cdc` | CLK-TCK / synchronized TCK reset | TAP state, IR, 41-bit shift register, DMI state, sequence bits |
| `u_dmi_req_cdc` (`m_vlsit_ahs2_top`) | Carries the DMI request word with a sequence bit from CLK-TCK to CLK-DM | 42-bit payload | CLK-TCK to CLK-DM | Toggle and bundled data registers |
| `u_dmi_resp_cdc` (`m_vlsit_ahs2_top`) | Carries the DMI response word with a sequence bit from CLK-DM to CLK-TCK | 35-bit payload | CLK-DM to CLK-TCK | Toggle and bundled data registers |
| `u_dm_ctrl` (`m_rvdbg_dm_ctrl`) | DM registers of REF-001 §3.14 and the per-hart state they control: hart selection, status, halt/resume/reset control, halt groups. Also the abstract command engine, program buffer and data words, timeouts, the authentication port and the SBA register front end | DMI request and response; hart control and status; debug memory events from `u_dm_mem`; SBA command and result to `u_sba`; gate from `u_sec` | CLK-DM / synchronized DM reset, plus soft reset by `dmactive` | All DM registers, per-hart flags and status, data and progbuf words, timeout counter |
| `u_dm_mem` (`m_rvdbg_dm_mem`) | AXI4 subordinate of the debug memory: debug ROM, flags, WHERETO, abstract-command words, program buffer, data. Decodes hart writes to HALTED, GOING, RESUMING and EXCEPTION | `i_axi_dmem_*`/`o_axi_dmem_*`; word images from `u_dm_ctrl`; hart events and data writes to `u_dm_ctrl` | CLK-DM / synchronized DM reset | FSM `mem`, round-robin pointer, burst address and beat counter, R data register, event and hart-index registers, data-word write registers; the ROM is combinational |
| `u_sba` (`m_rvdbg_sba`) | AXI4 manager for SBA: alignment and size checks, byte lanes, response mapping, timeout and drain | `o_axi_sba_*`/`i_axi_sba_*`; command and result with `u_dm_ctrl` | CLK-DM / synchronized DM reset | SBA state, address and data hold registers, timeout counter |
| `u_sec` (`m_rvdbg_sec`) | Synchronizers of the asynchronous inputs, software lock latch, debug gate, authentication decode, optional hardened gate checker and alarm, interrupt event detection, injection edges, failed-attempt counter, CSR status inputs, interrupt output | `i_ctrl_debug_en`, `i_sts_*`, `i_ctrl_ext_trigger`, `i_auth_ok`, `i_auth_fail`; CSR ports; gate and decoded authentication to `u_dm_ctrl`; `o_sec_alarm` | CLK-DM / synchronized DM reset | Lock latch, counter, edge registers, synchronizer flops |
| `u_csr` (`m_vlsit_csr_rvdbg`) | APB CSR block generated from REF-005 | APB port; field ports | CLK-DM / synchronized DM reset | Generated register flops |
| `u_rst_ctrl` (`m_rvdbg_rst_ctrl`) | Reset controller of the IP: AND of `i_rst_n_tck` and `i_rst_n_dm` for the TCK domain, one `m_vlsit_rst_sync` per domain, and the scan-mode bypass multiplexer required by REF-003 RST-04 | `i_rst_n_tck`, `i_rst_n_dm`, `i_dft_scan_mode`, both clocks; synchronized resets to all blocks | CLK-TCK, CLK-DM | Synchronizer flops only |
| `u_tie_version` (`m_vlsit_tie`) | Tie cells for `rvdbg_version` | Constant 0x0001_0000 | None | None |
| `u_tie_csr_ctrl` (`m_vlsit_tie`) | Tie cells for the CSR control inputs: `i_protect_en` 0, `i_slverr_en` 1, `i_hw_clr_rvdbg_lock_lock_set` 0, `i_hw_wdata_rvdbg_irq_raw_*` 1 | Constant 0x2F (7 bits) | None | None |
| `u_tie_cdc` (`m_vlsit_tie`) | Tie cells for `i_ack` = 1 and `i_ack_data` = 0 of both DMI crossings | Constant 2'b10 | None | None |
| `gen_no_sba.u_tie_sba` (`m_vlsit_tie`) | Tie-0 source of every SBA output when `PARA_SBA_EN` = 0 | Constant 0 | None | None |

Fixed trade-offs:

- **Execution-based DM** (REF-001 A.2; research §6.2): the DM needs no hart-specific register port. It costs a debug memory slave on the bus and some hart cycles per command.
- **One clock for DM, AXI, APB and harts** (user answer 2026-12-12): the DMI is the only asynchronous crossing, and the debug memory needs no CDC.
- **Two-phase crossing with one outstanding DMI request:** REF-001 §6.1.5 allows only one operation at a time.

### 5.2 Block diagram

![Block diagram of m_rvdbg_top (editable source figures/rvdbg_block_diagram.drawio)](figures/rvdbg_block_diagram.svg)

```json
{
  "page_name": "BLOCK_DIAGRAM",
  "out_name": "rvdbg_block_diagram.drawio",
  "table_suffix": "",
  "layout": {
    "gap_h": 100,
    "gap_v": 90,
    "margin": 40,
    "block_h": 60
  },
  "top": {
    "frame_label": [
      "TOP",
      "(m_rvdbg_top)"
    ],
    "block_label": [
      "TOP",
      "(m_rvdbg_top)"
    ],
    "block_row": [
      "TOP (m_rvdbg_top)",
      "Structural top of the RISC-V debug system: JTAG DTM, DMI crossing, Debug Module, debug memory, SBA, security and CSR.",
      "Section 14.2"
    ]
  },
  "frame_row": [
    "TOP (m_rvdbg_top) frame",
    "Structural top of the RISC-V debug system: JTAG DTM, DMI crossing, Debug Module, debug memory, SBA, security and CSR.",
    "Section 14.2"
  ],
  "frame_interfaces": [],
  "blocks": [
    {
      "key": "U_DTM",
      "label": [
        "u_dtm",
        "(m_rvdbg_dtm)"
      ],
      "width": 180,
      "row": 0,
      "col": 0,
      "row_name": "u_dtm (m_rvdbg_dtm)",
      "function": "JTAG TAP controller with IDCODE and BYPASS, the dtmcs and dmi registers, and the launch of DMI requests and capture of responses",
      "source": "Section 14.2"
    },
    {
      "key": "U_DMI_REQ_CDC",
      "label": [
        "u_dmi_req_cdc",
        "(m_vlsit_ahs2_top)"
      ],
      "width": 220,
      "row": 0,
      "col": 1,
      "row_name": "u_dmi_req_cdc (m_vlsit_ahs2_top)",
      "function": "Two-phase handshake crossing of the 42-bit DMI request from CLK-TCK to CLK-DM",
      "source": "Section 14.2"
    },
    {
      "key": "U_DM_CTRL",
      "label": [
        "u_dm_ctrl",
        "(m_rvdbg_dm_ctrl)"
      ],
      "width": 220,
      "row": 0,
      "col": 2,
      "row_name": "u_dm_ctrl (m_rvdbg_dm_ctrl)",
      "function": "Debug Module registers, hart selection, halt, resume and reset control, halt groups, abstract command engine, program buffer and data words, timeouts, authentication port and SBA register front end",
      "source": "Section 14.2"
    },
    {
      "key": "U_DM_MEM",
      "label": [
        "u_dm_mem",
        "(m_rvdbg_dm_mem)"
      ],
      "width": 200,
      "row": 0,
      "col": 3,
      "row_name": "u_dm_mem (m_rvdbg_dm_mem)",
      "function": "AXI4 subordinate serving the 4 KiB debug memory window to the harts: debug ROM, flags, command words, program buffer and data",
      "source": "Section 14.2"
    },
    {
      "key": "U_RST_CTRL",
      "label": [
        "u_rst_ctrl",
        "(m_rvdbg_rst_ctrl)"
      ],
      "width": 220,
      "row": 1,
      "col": 0,
      "row_name": "u_rst_ctrl (m_rvdbg_rst_ctrl)",
      "function": "Combines and synchronizes the TCK and DM resets and bypasses the synchronizers in scan mode",
      "source": "Section 14.2"
    },
    {
      "key": "U_DMI_RESP_CDC",
      "label": [
        "u_dmi_resp_cdc",
        "(m_vlsit_ahs2_top)"
      ],
      "width": 220,
      "row_name": "u_dmi_resp_cdc (m_vlsit_ahs2_top)",
      "function": "Two-phase handshake crossing of the 35-bit DMI response from CLK-DM to CLK-TCK",
      "source": "Section 14.2",
      "row": 1,
      "col": 1
    },
    {
      "key": "U_SBA",
      "label": [
        "u_sba",
        "(m_rvdbg_sba)"
      ],
      "width": 180,
      "row": 1,
      "col": 2,
      "row_name": "u_sba (m_rvdbg_sba)",
      "function": "AXI4 manager performing one single-beat system bus access at a time for the debugger",
      "source": "Section 14.2"
    },
    {
      "key": "U_SEC",
      "label": [
        "u_sec",
        "(m_rvdbg_sec)"
      ],
      "width": 180,
      "row": 1,
      "col": 3,
      "row_name": "u_sec (m_rvdbg_sec)",
      "function": "Synchronizers of asynchronous inputs, debug gate, sticky software lock, failed-attempt counter, interrupt events and interrupt output",
      "source": "Section 14.2"
    },
    {
      "key": "U_TIE_VERSION",
      "label": [
        "u_tie_version",
        "(m_vlsit_tie)"
      ],
      "width": 180,
      "row": 3,
      "col": 3,
      "row_name": "u_tie_version (m_vlsit_tie)",
      "function": "Tie cells driving the version register value 1.0",
      "source": "Section 14.2"
    },
    {
      "key": "U_CSR",
      "label": [
        "u_csr",
        "(m_vlsit_csr_rvdbg)"
      ],
      "width": 240,
      "row": 2,
      "col": 3,
      "row_name": "u_csr (m_vlsit_csr_rvdbg)",
      "function": "Generated APB CSR block: version, status, lock and interrupt registers",
      "source": "Section 14.2"
    }
  ],
  "connectors": [
    {
      "id": "DREQ",
      "src": "U_DTM",
      "src_side": "R",
      "dst": "U_DMI_REQ_CDC",
      "dst_side": "L"
    },
    {
      "id": "DREQS",
      "src": "U_DMI_REQ_CDC",
      "src_side": "R",
      "dst": "U_DM_CTRL",
      "dst_side": "L"
    },
    {
      "id": "DRSP",
      "src": "U_DM_CTRL",
      "src_side": "B",
      "dst": "U_DMI_RESP_CDC",
      "dst_side": "R"
    },
    {
      "id": "DRSPT",
      "src": "U_DMI_RESP_CDC",
      "src_side": "L",
      "dst": "U_DTM",
      "dst_side": "B"
    },
    {
      "id": "DMW",
      "src": "U_DM_CTRL",
      "src_side": "R",
      "dst": "U_DM_MEM",
      "dst_side": "L"
    },
    {
      "id": "SBAC",
      "src": "U_DM_CTRL",
      "src_side": "B",
      "dst": "U_SBA",
      "dst_side": "T"
    },
    {
      "id": "GATE",
      "src": "U_SEC",
      "src_side": "T",
      "dst": "U_DM_CTRL",
      "dst_side": "B"
    },
    {
      "id": "CSRF",
      "src": "U_CSR",
      "src_side": "T",
      "dst": "U_SEC",
      "dst_side": "B"
    },
    {
      "id": "TIEV",
      "src": "U_TIE_VERSION",
      "src_side": "T",
      "dst": "U_CSR",
      "dst_side": "B"
    },
    {
      "id": "RSTT",
      "src": "U_RST_CTRL",
      "src_side": "T",
      "dst": "U_DTM",
      "dst_side": "B"
    }
  ],
  "externals": [
    {
      "id": "JTAG",
      "block": "U_DTM",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "JTAG",
        "TAP pins"
      ],
      "pad": true
    },
    {
      "id": "RSTIN",
      "block": "U_RST_CTRL",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "RSTIN",
        "resets, scan mode"
      ]
    },
    {
      "id": "HART",
      "block": "U_DM_CTRL",
      "side": "T",
      "dir": "out",
      "pos": -30,
      "text": [
        "HART",
        "debug, reset, trigger out"
      ]
    },
    {
      "id": "AUTH",
      "block": "U_DM_CTRL",
      "side": "T",
      "dir": "out",
      "pos": 30,
      "text": [
        "AUTH",
        "auth engine"
      ]
    },
    {
      "id": "DMEM",
      "block": "U_DM_MEM",
      "side": "R",
      "dir": "in",
      "pos": 0,
      "text": [
        "DMEM",
        "AXI4 sub (harts)"
      ]
    },
    {
      "id": "SBA",
      "block": "U_SBA",
      "side": "B",
      "dir": "out",
      "pos": 0,
      "text": [
        "SBA",
        "AXI4 mgr"
      ]
    },
    {
      "id": "SYNC",
      "block": "U_SEC",
      "side": "R",
      "dir": "in",
      "pos": -15,
      "text": [
        "SYNC",
        "control inputs"
      ]
    },
    {
      "id": "o_int_rvdbg",
      "block": "U_SEC",
      "side": "R",
      "dir": "out",
      "pos": 15,
      "text": [
        "o_int_rvdbg",
        "o_sec_alarm"
      ]
    },
    {
      "id": "APB",
      "block": "U_CSR",
      "side": "R",
      "dir": "in",
      "pos": 0,
      "text": [
        "APB",
        "APB4 sub"
      ]
    }
  ],
  "nets": [],
  "interfaces": [
    {
      "id": "JTAG",
      "name": "IEEE 1149.1 test access port (CLK-TCK)",
      "category": "standard protocol (IEEE 1149.1)",
      "active": "debug probe -> u_dtm",
      "signals": "probe -> IP: i_clk_tck, i_rst_n_tck, i_jtag_tms, i_jtag_tdi; IP -> probe: o_jtag_tdo, o_jtag_tdo_oe"
    },
    {
      "id": "RSTIN",
      "name": "Reset and DFT inputs",
      "category": "reset",
      "active": "SoC reset controller -> u_rst_ctrl",
      "signals": "i_rst_n_dm, i_rst_n_tck, i_dft_scan_mode; clocks i_clk_dm and i_clk_tck go to every block of their domain (tree not drawn)"
    },
    {
      "id": "RSTT",
      "name": "Synchronized resets",
      "category": "reset",
      "active": "u_rst_ctrl -> all blocks",
      "signals": "TCK reset to u_dtm and the TCK halves of the crossings; DM reset to every CLK-DM block (tree not drawn)"
    },
    {
      "id": "DREQ",
      "name": "DMI request launch (CLK-TCK)",
      "category": "internal handshake",
      "active": "u_dtm -> u_dmi_req_cdc",
      "signals": "i_req, i_data[41:0] (sequence bit, address 7, data 32, op 2)"
    },
    {
      "id": "DREQS",
      "name": "DMI request delivery (CLK-DM)",
      "category": "internal handshake",
      "active": "u_dmi_req_cdc -> u_dm_ctrl",
      "signals": "o_data[41:0], toggle-change detection by the sequence bit, i_ack tied 1"
    },
    {
      "id": "DRSP",
      "name": "DMI response launch (CLK-DM)",
      "category": "internal handshake",
      "active": "u_dm_ctrl -> u_dmi_resp_cdc",
      "signals": "i_req, i_data[34:0] (sequence bit, data 32, op 2)"
    },
    {
      "id": "DRSPT",
      "name": "DMI response delivery (CLK-TCK)",
      "category": "internal handshake",
      "active": "u_dmi_resp_cdc -> u_dtm",
      "signals": "o_data[34:0]"
    },
    {
      "id": "DMW",
      "name": "Debug memory images and hart events",
      "category": "internal bus",
      "active": "u_dm_ctrl -> u_dm_mem",
      "signals": "u_dm_ctrl -> u_dm_mem: flags, command words, WHERETO, program buffer, data words; u_dm_mem -> u_dm_ctrl: HALTED, GOING, RESUMING, EXCEPTION events with hart index, data word writes"
    },
    {
      "id": "SBAC",
      "name": "SBA command and result",
      "category": "internal handshake",
      "active": "u_dm_ctrl -> u_sba",
      "signals": "u_dm_ctrl -> u_sba: start, write, size, address, data, timeout; u_sba -> u_dm_ctrl: done, read data, error, busy"
    },
    {
      "id": "GATE",
      "name": "Debug gate and status",
      "category": "internal control",
      "active": "u_sec -> u_dm_ctrl",
      "signals": "u_sec -> u_dm_ctrl: debug gate, decoded i_auth_ok, synchronized i_sts_hart_in_rst, i_sts_hart_unavailable, i_sts_ndmreset_pending, i_ctrl_ext_trigger, failed-attempt pulse; u_dm_ctrl -> u_sec: dmactive, authenticated, any halt, sbbusy, sberror event"
    },
    {
      "id": "CSRF",
      "name": "CSR field ports",
      "category": "internal register",
      "active": "u_csr -> u_sec",
      "signals": "u_csr -> u_sec: o_rvdbg_lock_lock_set, o_rvdbg_irq_raw_conn, o_rvdbg_irq_raw_disc, o_rvdbg_irq_raw_auerr, o_rvdbg_irq_raw_sberr, o_rvdbg_irq_en_conn, o_rvdbg_irq_en_disc, o_rvdbg_irq_en_auerr, o_rvdbg_irq_en_sberr, o_rvdbg_irq_inj_conn, o_rvdbg_irq_inj_disc, o_rvdbg_irq_inj_auerr, o_rvdbg_irq_inj_sberr; u_sec -> u_csr: i_rvdbg_sts_dbg_en, i_rvdbg_sts_sw_lock, i_rvdbg_sts_dm_active, i_rvdbg_sts_auth_ok, i_rvdbg_sts_any_halt, i_rvdbg_sts_sba_busy, i_rvdbg_sts_gate_alarm, i_rvdbg_auth_cnt_fail_cnt, i_rvdbg_irq_sts_conn, i_rvdbg_irq_sts_disc, i_rvdbg_irq_sts_auerr, i_rvdbg_irq_sts_sberr, i_hw_we_rvdbg_irq_raw_conn, i_hw_we_rvdbg_irq_raw_disc, i_hw_we_rvdbg_irq_raw_auerr, i_hw_we_rvdbg_irq_raw_sberr, i_hw_wdata_rvdbg_irq_raw_conn, i_hw_wdata_rvdbg_irq_raw_disc, i_hw_wdata_rvdbg_irq_raw_auerr, i_hw_wdata_rvdbg_irq_raw_sberr; tie 0: i_hw_clr_rvdbg_lock_lock_set"
    },
    {
      "id": "TIEV",
      "name": "Version constant",
      "category": "tie",
      "active": "u_tie_version -> u_csr",
      "signals": "o_tie[31:16] -> i_rvdbg_version_ver_major, o_tie[15:0] -> i_rvdbg_version_ver_minor"
    },
    {
      "id": "HART",
      "name": "Hart and system control",
      "category": "sideband",
      "active": "u_dm_ctrl -> harts and reset controller",
      "signals": "o_ctrl_hart_debug_req, o_ctrl_hart_rst_req, o_ctrl_ndmreset, o_ctrl_ext_trigger"
    },
    {
      "id": "AUTH",
      "name": "Authentication engine port",
      "category": "sideband",
      "active": "u_dm_ctrl -> authentication engine",
      "signals": "IP -> engine: o_auth_wr_valid, o_auth_wr_data, o_auth_rd_valid; engine -> IP: i_auth_rd_data, i_auth_busy, i_auth_fail (i_auth_ok goes to u_sec, interface SYNC)"
    },
    {
      "id": "DMEM",
      "name": "Debug memory port (CLK-DM)",
      "category": "standard protocol (AXI4)",
      "active": "harts -> u_dm_mem",
      "signals": "harts -> IP: i_axi_dmem_araddr, i_axi_dmem_arburst, i_axi_dmem_arcache, i_axi_dmem_arid, i_axi_dmem_arlen, i_axi_dmem_arlock, i_axi_dmem_arprot, i_axi_dmem_arqos, i_axi_dmem_arregion, i_axi_dmem_arsize, i_axi_dmem_arvalid, i_axi_dmem_awaddr, i_axi_dmem_awburst, i_axi_dmem_awcache, i_axi_dmem_awid, i_axi_dmem_awlen, i_axi_dmem_awlock, i_axi_dmem_awprot, i_axi_dmem_awqos, i_axi_dmem_awregion, i_axi_dmem_awsize, i_axi_dmem_awvalid, i_axi_dmem_bready, i_axi_dmem_rready, i_axi_dmem_wdata, i_axi_dmem_wlast, i_axi_dmem_wstrb, i_axi_dmem_wvalid; IP -> harts: o_axi_dmem_arready, o_axi_dmem_awready, o_axi_dmem_bid, o_axi_dmem_bresp, o_axi_dmem_bvalid, o_axi_dmem_rdata, o_axi_dmem_rid, o_axi_dmem_rlast, o_axi_dmem_rresp, o_axi_dmem_rvalid, o_axi_dmem_wready"
    },
    {
      "id": "SBA",
      "name": "System bus access port (CLK-DM)",
      "category": "standard protocol (AXI4)",
      "active": "u_sba -> system interconnect",
      "signals": "IP -> interconnect: o_axi_sba_araddr, o_axi_sba_arburst, o_axi_sba_arcache, o_axi_sba_arid, o_axi_sba_arlen, o_axi_sba_arlock, o_axi_sba_arprot, o_axi_sba_arqos, o_axi_sba_arregion, o_axi_sba_arsize, o_axi_sba_arvalid, o_axi_sba_awaddr, o_axi_sba_awburst, o_axi_sba_awcache, o_axi_sba_awid, o_axi_sba_awlen, o_axi_sba_awlock, o_axi_sba_awprot, o_axi_sba_awqos, o_axi_sba_awregion, o_axi_sba_awsize, o_axi_sba_awvalid, o_axi_sba_bready, o_axi_sba_rready, o_axi_sba_wdata, o_axi_sba_wlast, o_axi_sba_wstrb, o_axi_sba_wvalid; interconnect -> IP: i_axi_sba_arready, i_axi_sba_awready, i_axi_sba_bid, i_axi_sba_bresp, i_axi_sba_bvalid, i_axi_sba_rdata, i_axi_sba_rid, i_axi_sba_rlast, i_axi_sba_rresp, i_axi_sba_rvalid, i_axi_sba_wready"
    },
    {
      "id": "SYNC",
      "name": "Control and status inputs",
      "category": "sideband",
      "active": "SoC -> u_sec",
      "signals": "asynchronous: i_ctrl_debug_en, i_sts_hart_in_rst, i_sts_hart_unavailable, i_sts_ndmreset_pending, i_ctrl_ext_trigger; CLK-DM: i_auth_ok (decoded in u_sec)"
    },
    {
      "id": "o_int_rvdbg",
      "name": "Debug event interrupt and gate alarm",
      "category": "interrupt",
      "active": "u_sec -> interrupt controller",
      "signals": "o_int_rvdbg, o_sec_alarm"
    },
    {
      "id": "APB",
      "name": "CSR access port (CLK-DM)",
      "category": "standard protocol (APB4)",
      "active": "SoC APB -> u_csr",
      "signals": "i_apb_psel, i_apb_penable, i_apb_pwrite, i_apb_paddr, i_apb_pwdata, i_apb_pstrb, i_apb_pprot; o_apb_prdata, o_apb_pready, o_apb_pslverr"
    }
  ],
  "legend_note": "The enclosing frame is m_rvdbg_top; blocks inside are its instances. Clock trees and the synchronized reset tree are not drawn; the interface table lists them.",
  "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 5-1. Block diagram of m_rvdbg_top (editable source figures/rvdbg_block_diagram.drawio). Source: `figures/rvdbg_block_diagram.drawio` (draw.io, VLSIT library, drawn by `vlsit_spec_diagram.py`).*

### 5.3 Transaction and dataflow

**DMI access.**

1. The debugger scans `dmi` with op 1 (read) or op 2 (write).
2. At Update-DR the DTM latches the address, data and op. It toggles its request sequence bit and drives `i_req` of `u_dmi_req_cdc` for one TCK cycle.
3. The payload appears on `o_data` of `u_dmi_req_cdc` after the third CLK-DM edge that follows the launch (two synchronizer edges and the accept edge). In that cycle `u_dm_ctrl` detects the new sequence bit and executes the access.
4. At the end of that cycle `u_dm_ctrl` registers the response, with the same sequence bit, and pulses the request of `u_dmi_resp_cdc` for one cycle.
5. After three TCK rising edges (two synchronizer edges and the accept edge) the DTM sees that the response sequence bit equals its request bit. At the next falling edge it stores the data and status for the next Capture-DR.

**Abstract command (Access Register).**

1. The debugger writes `command`. `u_dm_ctrl` checks the command against the hart state and the supported profile.
2. If the command is accepted, `u_dm_ctrl` writes up to eight instruction words into the abstract-command area and writes the WHERETO jump. It then sets the GO flag of the selected hart and sets `busy`.
3. The hart is in the park loop of the debug ROM. It reads its flag over AXI, writes GOING and jumps through WHERETO.
4. The hart executes the words, and the program buffer if `postexec` = 1. It then executes `ebreak`, which re-enters the ROM at 0x800, where the hart writes HALTED.
5. A HALTED write while `busy` = 1 completes the command. If the hart takes an exception, it writes EXCEPTION instead, which ends the command with `cmderr` = 3.

**SBA access.** A DMI write of `sbdata0`, or a read trigger, starts one AXI4 single-beat transaction in `u_sba`. `sbbusy` stays 1 until the response returns and `sbdata` or `sberror` is updated.

**Halt and resume.**

- **Halt:** `haltreq` drives `o_ctrl_hart_debug_req`. The hart enters Debug Mode, jumps to 0x800 and writes HALTED.
- **Resume:** the DM sets the RESUME flag of the hart. The hart writes RESUMING and executes `dret`.

<!-- SEQ-DIAGRAM:rvdbg_abstract_cmd_sequence -->
![Sequence of an abstract register read: host, DTM, DM control and hart](figures/rvdbg_abstract_cmd_sequence.svg)

```json
{
  "title": "Abstract command flow",
  "out_name": "rvdbg_abstract_cmd_sequence.drawio",
  "participants": [
    {
      "id": "H",
      "label": "Host (OpenOCD)"
    },
    {
      "id": "T",
      "label": "u_dtm (TCK)"
    },
    {
      "id": "C",
      "label": "u_dm_ctrl (DM)"
    },
    {
      "id": "M",
      "label": "u_dm_mem (AXI subordinate)"
    },
    {
      "id": "R",
      "label": "Hart"
    }
  ],
  "messages": [
    {
      "src": "H",
      "dst": "T",
      "text": "dmi write command (Update-DR)"
    },
    {
      "src": "T",
      "dst": "C",
      "text": "request via u_dmi_req_cdc"
    },
    {
      "src": "C",
      "dst": "M",
      "text": "abstract words, WHERETO, GO flag"
    },
    {
      "src": "C",
      "dst": "T",
      "text": "response via u_dmi_resp_cdc",
      "kind": "reply"
    },
    {
      "src": "R",
      "dst": "M",
      "text": "read flag (GO set), write GOING"
    },
    {
      "src": "R",
      "dst": "M",
      "text": "fetch WHERETO, abstract words, progbuf"
    },
    {
      "src": "R",
      "dst": "M",
      "text": "store or load data0"
    },
    {
      "src": "R",
      "dst": "M",
      "text": "ebreak, write HALTED"
    },
    {
      "src": "M",
      "dst": "C",
      "text": "HALTED event: busy = 0"
    },
    {
      "src": "H",
      "dst": "T",
      "text": "dmi read abstractcs (busy, cmderr)"
    }
  ]
}
```

*Figure 5-2. Sequence of an abstract register read: host, DTM, DM control and hart. Source: `figures/rvdbg_abstract_cmd_sequence.drawio` (draw.io, VLSIT library, generated by `vlsit_sequence_diagram.py`).*
<!-- /SEQ-DIAGRAM:rvdbg_abstract_cmd_sequence -->

### 5.4 Invariants

1. At most one DMI request is outstanding between the DTM and the DM. The response sequence bit always equals the request sequence bit of the last launched request.
2. The abstract-command engine serves one hart at a time. `busy` = 1 if and only if the command FSM is not in `ENUM_ST_CMD_IDLE`.
3. At most one GO flag is set at any time, and only while `busy` = 1.
4. A RESUME flag is set only for a halted hart (by `resumereq`, a resume group, or a gate closure). It clears when that hart writes RESUMING, while that hart is in reset (BUG-021), or at `dmactive` = 0 while the gate is open.
5. The SBA manager has at most one AXI transaction outstanding, and `sbbusy` = 1 while it has one.
6. The debug memory subordinate serves one AXI transaction at a time. Every accepted burst gets exactly AxLEN + 1 beats and one response.
7. From the cycle after the debug gate or `authenticated` falls, every hart-control output and every external trigger output is 0; no new SBA transaction starts while it is 0, and one already in flight completes.
8. `o_jtag_tdo_oe` is 1 only in Shift-IR and Shift-DR (REF-006 §3.5.1 b).

## 6. External interfaces and ports

### 6.1 Interface inventory

| Interface ID | Type and revision | Role | Direction at IP boundary | Clock domain | Required / optional | Configurations |
|---|---|---|---|---|---|---|
| IF-001 | JTAG, IEEE 1149.1-1990 TAP with RISC-V DTM (REF-001 §6.1) | Target TAP | TCK, TMS, TDI, TRST* in; TDO and TDO output enable out | CLK-TCK | Required | All |
| IF-002 | AXI4 (REF-007) | Subordinate (debug memory) | Requests in, responses out | CLK-DM | Required | All |
| IF-003 | AXI4 (REF-007) | Manager (SBA) | Requests out, responses in | CLK-DM | Ports always present; connection optional (section 6.5, DEC-033) | All; idle when `PARA_SBA_EN` = 0 |
| IF-004 | APB4 (REF-008) | Completer (CSR) | Requests in, responses out | CLK-DM | Ports always present; connection optional (section 6.5, DEC-033) | All |
| IF-005 | Hart debug control (custom level signals, REF-001 A.2) | Controller | Halt and reset requests out, status in | CLK-DM (status inputs asynchronous) | Required | All |
| IF-006 | SoC reset control (custom level signals) | Requester | `o_ctrl_ndmreset` out, `i_sts_ndmreset_pending` in | CLK-DM (input asynchronous) | Required | All |
| IF-007 | External triggers (REF-001 §3.6) | Source and sink | Pulses out, edges in | CLK-DM (input asynchronous) | Optional | `PARA_EXT_TRIGGER_NUM` > 0 |
| IF-008 | Authentication engine port (custom, tag `auth`) | Requester | Write and read pulses out, data and status in | CLK-DM | Optional | `PARA_AUTH_EN` = 1 |
| IF-009 | Security and DFT controls | Sink | Static and level inputs | Asynchronous | Required | All |
| IF-010 | Interrupt | Source | Level out | CLK-DM | Required | All |

### 6.2 Complete port list

Every port exists in every configuration, and widths follow the parameters of section 8. When a feature is not built, its ports are tied off inside the IP or ignored, as the Configurations column states.

| Port | Direction | Width | Meaning (function) | Clock domain | Signal type | Reset / idle value | Timing / sampling | Configurations |
|---|---|---:|---|---|---|---|---|---|
| `i_clk_dm` | Input | 1 | DM clock: clock of the DM, both AXI4 ports, the APB port, the hart signals and the interrupt | CLK-DM | clock | N/A: a clock has no qualifier | Rising edge; up to 800 MHz | All |
| `i_rst_n_dm` | Input | 1 | DM reset, active low: debug power-on or always-on reset of the SoC; never driven by `o_ctrl_ndmreset` | Asynchronous | reset | N/A: a reset has no qualifier | Asynchronous assertion; release synchronized to `i_clk_dm` | All |
| `i_clk_tck` | Input | 1 | JTAG test clock TCK | CLK-TCK | clock | N/A: a clock has no qualifier | Rising and falling edges used (REF-006 §5.1.1 c); up to 50 MHz | All |
| `i_rst_n_tck` | Input | 1 | JTAG test reset TRST*, active low. Tie to 1 if the board has no TRST*; power-on reset still comes from `i_rst_n_dm` | Asynchronous | reset | N/A: a reset has no qualifier | Asynchronous assertion; release synchronized to `i_clk_tck`; TMS held at 1 for at least 2 TCK rising edges after release (REF-006 §3.6.1 d) | All |
| `i_jtag_tms` | Input | 1 | JTAG test mode select TMS | CLK-TCK | data (sampled at every TCK rising edge) | N/A (the pad pull-up gives 1, REF-006 §3.3.1 b) | Sampled at the rising edge of `i_clk_tck` | All |
| `i_jtag_tdi` | Input | 1 | JTAG test data input TDI | CLK-TCK | data (valid in Shift-IR and Shift-DR) | N/A (the pad pull-up gives 1) | Sampled at the rising edge of `i_clk_tck` | All |
| `o_jtag_tdo` | Output | 1 | JTAG test data output TDO | CLK-TCK | data (valid while `o_jtag_tdo_oe` = 1) | 0 | Changes only at the falling edge of `i_clk_tck` (REF-006 §3.5.1 a) | All |
| `o_jtag_tdo_oe` | Output | 1 | TDO output enable for the tri-state pad; 1 only in Shift-IR and Shift-DR | CLK-TCK | level | 0 | Changes at the falling edge of `i_clk_tck` | All |
| `o_ctrl_hart_debug_req` | Output | `PARA_HART_NUM` | Halt request per hart, to the debug request input of the hart (CVA6 `debug_req_i`) | CLK-DM | level | 0 | Registered; held until the hart is halted or the request is withdrawn | All |
| `o_ctrl_hart_rst_req` | Output | `PARA_HART_NUM` | Hart reset request per hart, from `dmcontrol.hartreset`, to the SoC reset controller | CLK-DM | level | 0 | Registered; held while `hartreset` = 1 for the hart | All |
| `i_sts_hart_in_rst` | Input | `PARA_HART_NUM` | 1 while the hart is held in reset (any cause); sets `havereset` and `unavail` | Asynchronous | level | N/A: an asynchronous level has no qualifier | Synchronized by 2 flops in CLK-DM; pulses shorter than 2 periods of `i_clk_dm` may be missed (ASM-004) | All |
| `i_sts_hart_unavailable` | Input | `PARA_HART_NUM` | 1 while the hart is powered down or otherwise unavailable; tie to 0 if the SoC has no such state | Asynchronous | level | N/A: an asynchronous level has no qualifier | Synchronized by 2 flops in CLK-DM | All |
| `o_ctrl_ndmreset` | Output | 1 | Non-debug-module reset request from `dmcontrol.ndmreset`, to the SoC reset controller | CLK-DM | level | 0 | Registered; held while `ndmreset` = 1 | All |
| `i_sts_ndmreset_pending` | Input | 1 | 1 while the system reset requested by `o_ctrl_ndmreset` is still in progress; drives `dmstatus.ndmresetpending` | Asynchronous | level | N/A: an asynchronous level has no qualifier | Synchronized by 2 flops in CLK-DM | All |
| `i_ctrl_ext_trigger` | Input | `LPARA_EXT_TRIGGER_W` | External trigger inputs (REF-001 §3.6), for example from another DM | Asynchronous | level (the rising edge is the event) | N/A: an asynchronous level has no qualifier | Synchronized by 2 flops; the source holds each pulse for at least 3 periods of `i_clk_dm` (ASM-005) | Used when `PARA_EXT_TRIGGER_NUM` > 0 |
| `o_ctrl_ext_trigger` | Output | `LPARA_EXT_TRIGGER_W` | External trigger outputs (REF-001 §3.6) | CLK-DM | pulse (1 cycle of `i_clk_dm`) | 0 | Registered; a receiver in another clock domain uses a pulse synchronizer such as `m_vlsit_event_sync` | Tied to 0 when `PARA_EXT_TRIGGER_NUM` = 0 |
| `o_auth_wr_valid` | Output | 1 | Authentication data write strobe: a DMI write of `authdata` | CLK-DM | pulse (1 cycle) | 0 | Registered | Tied to 0 when `PARA_AUTH_EN` = 0 |
| `o_auth_wr_data` | Output | 32 | Authentication data written by the debugger; 0 outside the strobe cycle (DEC-034) | CLK-DM | data (valid with `o_auth_wr_valid`) | 0 | Registered | Tied to 0 when `PARA_AUTH_EN` = 0 |
| `o_auth_rd_valid` | Output | 1 | Authentication data read strobe: a DMI read of `authdata` has taken `i_auth_rd_data` | CLK-DM | pulse (1 cycle) | 0 | Registered | Tied to 0 when `PARA_AUTH_EN` = 0 |
| `i_auth_rd_data` | Input | 32 | Authentication data that the engine returns to the debugger, for example a challenge | CLK-DM | data (sampled when a DMI read of `authdata` executes) | N/A: an input has no reset value | Sampled at the rising edge of `i_clk_dm` | Ignored when `PARA_AUTH_EN` = 0 |
| `i_auth_busy` | Input | 1 | Engine busy; drives `dmstatus.authbusy` | CLK-DM | level | N/A: an input has no reset value | Sampled at the rising edge of `i_clk_dm` | Ignored when `PARA_AUTH_EN` = 0 |
| `i_auth_ok` | Input | `LPARA_GATE_W` | The engine has authenticated the debugger; decoded in `u_sec` (1, or 4'b1010 when `PARA_GATE_HARDEN` = 1) and drives `dmstatus.authenticated` through the gate | CLK-DM | level | N/A: an input has no reset value | Sampled at the rising edge of `i_clk_dm` | Ignored when `PARA_AUTH_EN` = 0 |
| `i_auth_fail` | Input | 1 | The engine reports one failed attempt | CLK-DM | pulse (1 cycle per attempt) | N/A: an input has no reset value | Sampled at the rising edge of `i_clk_dm` | Ignored when `PARA_AUTH_EN` = 0 |
| `i_ctrl_debug_en` | Input | `LPARA_GATE_W` | Debug permission from the life-cycle controller or one-time-programmable fuses; 1 permits debug, or with `PARA_GATE_HARDEN` = 1 only the code 4'b1010; any other value disables debug | Asynchronous | level (static during a session) | N/A: an input has no reset value | Synchronized by 2 flops per bit in CLK-DM; valid before `i_rst_n_dm` is released (ASM-008) | All |
| `o_sec_alarm` | Output | 1 | Gate fault alarm for the SoC security monitor: the hardened gate checker has seen a fault (REQ-SEC-008); sticky until RST-DM | CLK-DM | level | 0 | Registered in `u_sec`; tied 0 when `PARA_GATE_HARDEN` = 0 | All |
| `i_dft_scan_mode` | Input | 1 | Scan test mode: bypasses the reset synchronizers and forces the debug gate to 0 | Asynchronous | static | N/A: an input has no reset value | Constant during a test pattern; 0 in functional mode | All |
| `i_apb_paddr` | Input | 16 | APB address (byte address inside the CSR block) | CLK-DM | data (valid with `i_apb_psel`) | N/A: an input has no reset value | Sampled at the rising edge of `i_clk_dm` | All |
| `i_apb_psel` | Input | 1 | APB select | CLK-DM | level | N/A: an input has no reset value | APB4 protocol (REF-008) | All |
| `i_apb_penable` | Input | 1 | APB enable (access phase) | CLK-DM | level | N/A: an input has no reset value | APB4 protocol | All |
| `i_apb_pwrite` | Input | 1 | APB write | CLK-DM | data (valid with `i_apb_psel`) | N/A: an input has no reset value | APB4 protocol | All |
| `i_apb_pwdata` | Input | 32 | APB write data | CLK-DM | data (valid with `i_apb_psel` and `i_apb_pwrite`) | N/A: an input has no reset value | APB4 protocol | All |
| `i_apb_pstrb` | Input | 4 | APB write strobes; must be 0xF for a write | CLK-DM | data (valid with `i_apb_psel`) | N/A: an input has no reset value | APB4 protocol | All |
| `i_apb_pprot` | Input | 3 | APB protection; not checked because `i_protect_en` is tied to 0 | CLK-DM | data (valid with `i_apb_psel`) | N/A: an input has no reset value | APB4 protocol | All |
| `o_apb_prdata` | Output | 32 | APB read data | CLK-DM | data (valid with `o_apb_pready` on a read) | 0 | Registered in the generated CSR | All |
| `o_apb_pready` | Output | 1 | APB ready | CLK-DM | level | 0 | One wait state for a normal access (section 11.4) | All |
| `o_apb_pslverr` | Output | 1 | APB error response | CLK-DM | level (valid with `o_apb_pready`) | 0 | Section 11.4 | All |
| `o_int_rvdbg` | Output | 1 | Debug event interrupt, active high, level | CLK-DM | level | 0 | Registered; OR of `rvdbg_irq_sts` | All |
| `i_axi_dmem_awid` | Input | `PARA_DMEM_ID_W` | Write address ID of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awaddr` | Input | `PARA_AXI_ADDR_W` | Write address of the debug memory subordinate. Bits [11:0] decoded; upper bits ignored (the interconnect routes only the debug window) | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awlen` | Input | 8 | Burst length minus one of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awsize` | Input | 3 | Bytes per beat, encoded of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awburst` | Input | 2 | Burst type of the debug memory subordinate. FIXED, INCR and WRAP accepted; the reserved value 0b11 is treated as INCR | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awlock` | Input | 1 | Exclusive access of the debug memory subordinate. Ignored (exclusive access not supported, OKAY) | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awcache` | Input | 4 | Memory attributes of the debug memory subordinate. Ignored | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awprot` | Input | 3 | Protection attributes of the debug memory subordinate. Ignored | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awqos` | Input | 4 | Quality of service of the debug memory subordinate. Ignored | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awregion` | Input | 4 | Region identifier of the debug memory subordinate. Ignored | CLK-DM | data (valid with awvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_awvalid` | Input | 1 | Write address valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_awready` | Output | 1 | Write address ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | Combinational: NOT `i_axi_dmem_arvalid` after reset (FSM `mem` IDLE, pointer on the read) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_wdata` | Input | `PARA_AXI_DATA_W` | Write data of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with wvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_wstrb` | Input | `PARA_AXI_DATA_W`/8 | Write byte strobes of the debug memory subordinate. Honoured per byte for writable words | CLK-DM | data (valid with wvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_wlast` | Input | 1 | Last beat of the burst of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with wvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_wvalid` | Input | 1 | Write data valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_wready` | Output | 1 | Write data ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_bid` | Output | `PARA_DMEM_ID_W` | Write response ID of the debug memory subordinate. Echoes the accepted AWID | CLK-DM | data (valid with bvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_bresp` | Output | 2 | Write response of the debug memory subordinate. Always OKAY (0b00) | CLK-DM | data (valid with bvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_bvalid` | Output | 1 | Write response valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_bready` | Input | 1 | Write response ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arid` | Input | `PARA_DMEM_ID_W` | Read address ID of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_araddr` | Input | `PARA_AXI_ADDR_W` | Read address of the debug memory subordinate. Bits [11:0] decoded; upper bits ignored (the interconnect routes only the debug window) | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arlen` | Input | 8 | Burst length minus one of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arsize` | Input | 3 | Bytes per beat, encoded of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arburst` | Input | 2 | Burst type of the debug memory subordinate. FIXED, INCR and WRAP accepted; the reserved value 0b11 is treated as INCR | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arlock` | Input | 1 | Exclusive access of the debug memory subordinate. Ignored (exclusive access not supported, OKAY) | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arcache` | Input | 4 | Memory attributes of the debug memory subordinate. Ignored | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arprot` | Input | 3 | Protection attributes of the debug memory subordinate. Ignored | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arqos` | Input | 4 | Quality of service of the debug memory subordinate. Ignored | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arregion` | Input | 4 | Region identifier of the debug memory subordinate. Ignored | CLK-DM | data (valid with arvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_arvalid` | Input | 1 | Read address valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_arready` | Output | 1 | Read address ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | Combinational: 1 after reset (FSM `mem` IDLE, round-robin pointer on the read) | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_rid` | Output | `PARA_DMEM_ID_W` | Read data ID of the debug memory subordinate. Echoes the accepted ARID | CLK-DM | data (valid with rvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_rdata` | Output | `PARA_AXI_DATA_W` | Read data of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with rvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_rresp` | Output | 2 | Read response of the debug memory subordinate. Always OKAY (0b00) | CLK-DM | data (valid with rvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_rlast` | Output | 1 | Last beat of the burst of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with rvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_dmem_rvalid` | Output | 1 | Read data valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All |
| `i_axi_dmem_rready` | Input | 1 | Read data ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All |
| `o_axi_sba_awid` | Output | `PARA_SBA_ID_W` | Write address ID of the SBA manager. Constant 0 | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awaddr` | Output | `PARA_AXI_ADDR_W` | Write address of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awlen` | Output | 8 | Burst length minus one of the SBA manager. Constant 0 (single beat) | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awsize` | Output | 3 | Bytes per beat, encoded of the SBA manager. `sbaccess` of `sbcs` | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awburst` | Output | 2 | Burst type of the SBA manager. Constant INCR (0b01) | CLK-DM | data (valid with awvalid) | 0b01 (0 when `PARA_SBA_EN` = 0) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awlock` | Output | 1 | Exclusive access of the SBA manager. Constant 0 | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awcache` | Output | 4 | Memory attributes of the SBA manager. Constant 0b0000 (Device non-bufferable) | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awprot` | Output | 3 | Protection attributes of the SBA manager. Constant `PARA_SBA_AXPROT` | CLK-DM | data (valid with awvalid) | `PARA_SBA_AXPROT` (0 when `PARA_SBA_EN` = 0) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awqos` | Output | 4 | Quality of service of the SBA manager. Constant 0 | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awregion` | Output | 4 | Region identifier of the SBA manager. Constant 0 | CLK-DM | data (valid with awvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_awvalid` | Output | 1 | Write address valid of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_awready` | Input | 1 | Write address ready of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_wdata` | Output | `PARA_AXI_DATA_W` | Write data of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with wvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_wstrb` | Output | `PARA_AXI_DATA_W`/8 | Write byte strobes of the SBA manager. Lanes of the addressed bytes only | CLK-DM | data (valid with wvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_wlast` | Output | 1 | Last beat of the burst of the SBA manager. Constant 1 | CLK-DM | data (valid with wvalid) | 1 (0 when `PARA_SBA_EN` = 0) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_wvalid` | Output | 1 | Write data valid of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_wready` | Input | 1 | Write data ready of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_bid` | Input | `PARA_SBA_ID_W` | Write response ID of the SBA manager. Ignored | CLK-DM | data (valid with bvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_bresp` | Input | 2 | Write response of the SBA manager. OKAY, EXOKAY: success; SLVERR: `sberror` 7; DECERR: `sberror` 2 | CLK-DM | data (valid with bvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_bvalid` | Input | 1 | Write response valid of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_bready` | Output | 1 | Write response ready of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arid` | Output | `PARA_SBA_ID_W` | Read address ID of the SBA manager. Constant 0 | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_araddr` | Output | `PARA_AXI_ADDR_W` | Read address of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arlen` | Output | 8 | Burst length minus one of the SBA manager. Constant 0 (single beat) | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arsize` | Output | 3 | Bytes per beat, encoded of the SBA manager. `sbaccess` of `sbcs` | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arburst` | Output | 2 | Burst type of the SBA manager. Constant INCR (0b01) | CLK-DM | data (valid with arvalid) | 0b01 (0 when `PARA_SBA_EN` = 0) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arlock` | Output | 1 | Exclusive access of the SBA manager. Constant 0 | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arcache` | Output | 4 | Memory attributes of the SBA manager. Constant 0b0000 (Device non-bufferable) | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arprot` | Output | 3 | Protection attributes of the SBA manager. Constant `PARA_SBA_AXPROT` | CLK-DM | data (valid with arvalid) | `PARA_SBA_AXPROT` (0 when `PARA_SBA_EN` = 0) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arqos` | Output | 4 | Quality of service of the SBA manager. Constant 0 | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arregion` | Output | 4 | Region identifier of the SBA manager. Constant 0 | CLK-DM | data (valid with arvalid) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_arvalid` | Output | 1 | Read address valid of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_arready` | Input | 1 | Read address ready of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_rid` | Input | `PARA_SBA_ID_W` | Read data ID of the SBA manager. Ignored | CLK-DM | data (valid with rvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_rdata` | Input | `PARA_AXI_DATA_W` | Read data of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | data (valid with rvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_rresp` | Input | 2 | Read response of the SBA manager. OKAY, EXOKAY: success; SLVERR: `sberror` 7; DECERR: `sberror` 2 | CLK-DM | data (valid with rvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_rlast` | Input | 1 | Last beat of the burst of the SBA manager. Ignored (single beat) | CLK-DM | data (valid with rvalid) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `i_axi_sba_rvalid` | Input | 1 | Read data valid of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | N/A (input) | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |
| `o_axi_sba_rready` | Output | 1 | Read data ready of the SBA manager. Per REF-007 A3.2 to A3.4 | CLK-DM | level (valid/ready handshake) | 0 | Sampled at the rising edge of `i_clk_dm` | All (constant idle when `PARA_SBA_EN` = 0) |

### 6.3 Protocol behavior

**IF-001 JTAG TAP and DTM** (REF-006 §3 to §9; REF-001 §6.1). The IP is the only TAP on its pins and implements these instructions:

| IR code | Instruction | Data register | Length (bits) | Source |
|---|---|---|---:|---|
| 0x01 | IDCODE | IDCODE | 32 | REF-001 §6.1.3; REF-006 §7.12 |
| 0x10 | DTMCS | `dtmcs` | 32 | REF-001 §6.1.4 |
| 0x11 | DMI | `dmi` | 41 | REF-001 §6.1.5 |
| 0x1F | BYPASS | BYPASS | 1 | REF-001 §6.1.6; REF-006 §9.1 |
| Any other | BYPASS | BYPASS | 1 | REF-001 §6.1.2 |

Data registers behave as follows (REF-006 §5.1.1 c, §8.3):

- They capture in Capture-DR.
- They shift in Shift-DR on the rising edge of TCK: TDI enters the most significant bit and the least significant bit goes to TDO.
- They update in Update-DR on the falling edge of TCK.

BYPASS captures 0 (REF-006 §9.1.1). The instruction register captures 0b00001 (REF-006 §6.1.1 d) and updates at Update-IR.

The `dmi` register works as follows (REF-001 §6.1.5):

- **Capture-DR:** loads `{address, data, op}`. `address` and `data` come from the last response. `op` is the sticky `dmistat` when it is non-zero; otherwise it is 3 while a request is still outstanding, or 0 once the response has arrived.
- **Update-DR:** starts a new request when the scanned op is 1 or 2, `dmistat` is 0 and no request is outstanding. When `dmistat` is 0 but a request is outstanding, the scanned operation is ignored and `dmistat` becomes 3 (sticky). Op 0 (nop) and op 3 (reserved) start nothing and never set `dmistat`, even while a request is outstanding; their Capture-DR still reads op 3 while busy (DEC-023).

Example 1 (DEC-023): a read is outstanding. Scan 1 shifts op 0: Capture-DR reads op 3, Update-DR leaves `dmistat` = 0. Scan 2 shifts op 2 (write): Capture-DR reads op 3, Update-DR ignores the write and sets `dmistat` = 3. Scan 3 after the response: Capture-DR reads op 3 (sticky) until `dtmcs.dmireset` = 1, after which Capture-DR reads op 0 and the next write starts.

`dtmcs` reads `version` = 1, `abits` = 7 (`PARA_DMI_ABITS`), `idle` = 2, `errinfo` = 0 and the sticky `dmistat`. It has two write actions:

- **`dmireset` = 1:** clears `dmistat`.
- **`dtmhardreset` = 1:** clears `dmistat` and returns the DTM to idle. If a request was outstanding, the DTM keeps waiting for its response and discards it when it arrives. Until then it refuses new operations (DEC-006).

| Case | Legal behavior | Illegal / unsupported case | IP response | Requirement IDs |
|---|---|---|---|---|
| IR scan of any length | 5-bit IR | IR shorter or longer than 5 bits | The last 5 bits shifted in are latched; the debugger takes the length from the BSDL file or the OpenOCD setting `irlen 5` | REQ-IF-003 |
| `dmi` scan with op 1 or 2 while idle | Starts one DMI access | — | Response available at the next Capture-DR | REQ-IF-006 |
| `dmi` scan while a request is outstanding | The debugger waits longer in Run-Test/Idle | Scan with too few Run-Test/Idle cycles | Scanned op ignored; `dmistat` = 3 (sticky) | REQ-IF-006 |
| `dmi` scan with op 3 | — | Reserved op | Treated as nop | REQ-IF-006 |
| DR scan of a length other than the register length | — | Too short or too long | The register keeps the last bits shifted, and the update uses them (normal 1149.1 behavior) | REQ-IF-001 |

**IF-002 AXI4 debug memory subordinate** (REF-007 A3, A7.2).

- **One transaction at a time.** When AR and AW are both valid in the idle state, a round-robin pointer chooses between them; the read goes first after reset. `awready` and `arready` are 1 only in the idle state, when their transaction is chosen.
- **Read timing.** The first R beat is valid in the second cycle after the AR handshake (one idle cycle). Then one beat per cycle follows while `i_axi_dmem_rready` = 1.
- **Write timing.** Write data is taken one beat per cycle. The write response comes in the cycle after the last write beat.
- **Burst addressing.** Burst addresses follow REF-007 A3.4 for FIXED, INCR and WRAP, and the response ID equals the request ID.
- **Window wrap.** A burst may cross the end of the 4 KiB window. Its address then wraps inside the window, because only bits [11:0] are decoded (ASM-002).

| Case | Legal behavior | Illegal / unsupported case | IP response | Requirement IDs |
|---|---|---|---|---|
| Read of ROM, flags, WHERETO, abstract words, progbuf, data | Returns the word image | — | OKAY | REQ-IF-008 |
| Write to HALTED, GOING, RESUMING or EXCEPTION | Raises the hart event when byte 0 of the word, which holds the hart index, is strobed | Byte 0 not strobed: no event (BUG-037) | OKAY | REQ-IF-008 |
| Write to data | Updates the data word, per byte strobe | — | OKAY | REQ-IF-008 |
| Write to ROM, WHERETO, abstract words, progbuf or an unmapped offset | — | Write without effect | Ignored, OKAY | REQ-IF-009 |
| Read of an unmapped offset | — | — | Data 0, OKAY | REQ-IF-009 |
| Exclusive access (AxLOCK = 1) | — | Not supported | Performed as a normal access, OKAY (REF-007 A7.2) | REQ-IF-008 |
| AxSIZE larger than the data width | — | Illegal AXI | Not defined; the protocol checker flags it | REQ-IF-008 |

**IF-003 AXI4 SBA manager** (REF-007 A3; REF-001 §3.10).

- **Transaction shape.** Single beat, INCR, ID 0, at most one transaction outstanding.
- **Handshakes.** AW and W are presented in the same cycle and each is held until accepted. `bready` and `rready` are 1 while a response is awaited.
- **Byte lanes.** The access uses the lanes selected by the address bits below the data width. Read data is taken from those lanes and placed right-aligned in `sbdata0`, and in `sbdata1` for 64 bits.

| Case | Legal behavior | Illegal / unsupported case | IP response | Requirement IDs |
|---|---|---|---|---|
| Aligned access of a supported size | One AXI transaction | — | `sbdata` updated (read), `sbbusy` = 0 | REQ-FUNC-020 |
| Address not aligned to the size | — | Misaligned | `sberror` = 3, no transaction | REQ-FUNC-021 |
| Size of 64 bits with `PARA_AXI_DATA_W` = 32, or size of 128 bits | — | Unsupported | `sberror` = 4, no transaction | REQ-FUNC-021 |
| SLVERR | — | Target error | `sberror` = 7 | REQ-FUNC-022 |
| DECERR | — | No target at the address | `sberror` = 2 | REQ-FUNC-022 |
| No response within `custom1` cycles | — | Hung target | `sberror` = 1; drain until the late response, `sbbusy` = 1 | REQ-ERR-004 |

**IF-004 APB4 CSR.** The generated block behaves as described in section 11.4.

**IF-005 Hart debug control.** The hart is integrated per REF-001 A.2 and DEP-001:

- `o_ctrl_hart_debug_req[i]` makes hart i enter Debug Mode at its next instruction boundary and jump to 0x800.
- An exception in Debug Mode makes the hart jump to 0x808.
- The hart reaches the debug memory window with Debug Mode privileges.
- The hart index written to the HALTED, GOING, RESUMING and EXCEPTION words is `mhartid` minus `PARA_HARTID_BASE` (DEC-010).

**IF-006 Reset control.** `o_ctrl_ndmreset` and `o_ctrl_hart_rst_req` are requests. The SoC reset controller asserts the reset and holds it for its own minimum time. It reports progress on `i_sts_ndmreset_pending` and `i_sts_hart_in_rst`.

**IF-007 External triggers.** See section 10.2, OP-015.

**IF-008 Authentication port.**

- **Write:** for each accepted DMI write of `authdata`, `o_auth_wr_valid` pulses for one cycle with `o_auth_wr_data`.
- **Read:** a DMI read of `authdata` returns the value of `i_auth_rd_data` in its execution cycle. `o_auth_rd_valid` pulses for one cycle after that read.
- **Status:** `i_auth_busy` and `i_auth_ok` are levels; `i_auth_ok` is a 4-bit code (authenticated = 4'b1010) when `PARA_GATE_HARDEN` = 1. `i_auth_fail` is a one-cycle pulse for each failed attempt.
- **Ownership:** the engine algorithm and its keys are outside the IP (REF-001 §3.12).

### 6.4 Interrupts and events

| Signal/event | Polarity | Assert condition | Clear/deassert condition | Mask/priority | Crossing | Reset state |
|---|---|---|---|---|---|---|
| `o_int_rvdbg` | Active high, level | Any bit of `rvdbg_irq_sts` is 1 (registered: 1 CLK-DM cycle later) | Software clears the raw bits by writing 1 to `rvdbg_irq_raw` | `rvdbg_irq_en` per event; no priority | None (CLK-DM) | 0 |
| Event `conn` | — | `dmcontrol.dmactive` changes from 0 to 1, or rising edge of `rvdbg_irq_inj.conn` | Write 1 to `rvdbg_irq_raw.conn` | `rvdbg_irq_en.conn` | None | 0 |
| Event `disc` | — | `dmcontrol.dmactive` changes from 1 to 0, or rising edge of `rvdbg_irq_inj.disc` | Write 1 to `rvdbg_irq_raw.disc` | `rvdbg_irq_en.disc` | None | 0 |
| Event `auerr` | — | `i_auth_fail` = 1 while `PARA_AUTH_EN` = 1 (each such cycle), or rising edge of `rvdbg_irq_inj.auerr` | Write 1 to `rvdbg_irq_raw.auerr` | `rvdbg_irq_en.auerr` | None | 0 |
| `o_sec_alarm` | Active high, level | The hardened gate checker sees a fault (REQ-SEC-008); `PARA_GATE_HARDEN` = 1 only, constant 0 otherwise | RST-DM only (sticky) | Not maskable; not part of `o_int_rvdbg` | None (CLK-DM) | 0 |
| Event `sberr` | — | `sberror` changes from 0 to non-zero, or rising edge of `rvdbg_irq_inj.sberr` | Write 1 to `rvdbg_irq_raw.sberr` | `rvdbg_irq_en.sberr` | None | 0 |
| `o_ctrl_ext_trigger[k]` | Active high pulse | A hart of the halt group of trigger k newly halts, or an input trigger of that group fires (OP-015); registered, 2 cycles after HALTED; 0 while `authenticated` = 0 or `dmactive` = 0 | Self-clearing after 1 cycle | Group assignment in `dmcs2` | The receiver synchronizes | 0 |

### 6.5 Integration of optional interfaces

Every port of section 6.2 is present in every configuration (DEC-033). Which interfaces the SoC connects is the decision of the system integration engineer; the table gives the required connection when an interface is not used and what is lost. IF-001 (JTAG), IF-002 (debug memory subordinate), IF-005 (hart debug control), IF-006 (SoC reset control), IF-009 (security and DFT controls) and the clocks and resets must always be connected: without IF-002 no hart can enter, run or leave debug mode.

| Interface | When it may be left unconnected | Inputs to tie | Outputs | Effect |
|---|---|---|---|---|
| IF-003 SBA manager (AXI4) | The debugger needs no memory access while the harts run; memory is reached through the harts (program buffer, or Access Memory with `PARA_ABS_MEM_EN` = 1) | Set `PARA_SBA_EN` = 0 (recommended): `sbcs` then reads 0, so the debugger sees no SBA, and the outputs are tied idle by `u_tie_sba`. Tie every `i_axi_sba_*` input to 0 | Leave open | No system bus access. With `PARA_SBA_EN` = 1 and the ports tied to 0, an SBA access waits for a ready that never comes and ends only by the `custom1` timeout (reset value 0xFFFF_FFFF cycles), so this combination must not be used |
| IF-004 CSR (APB4) | The SoC software does not need the debug interrupt, the software lock or the status and version registers | `i_apb_psel` = 0, `i_apb_penable` = 0, other `i_apb_*` inputs 0 | `o_apb_*` and `o_int_rvdbg` open | All CSR fields keep their reset values: `rvdbg_irq_en` = 0, so `o_int_rvdbg` stays 0; `rvdbg_lock.lock_set` = 0, so the debug gate depends only on `i_ctrl_debug_en` and authentication (REQ-SEC-003 not available). The debugger side is unchanged |
| IF-007 External triggers | No cross-trigger with other cores or instruments | `i_ctrl_ext_trigger` = 0 | `o_ctrl_ext_trigger` open | Halt groups between harts of this DM still work; or set `PARA_EXT_TRIGGER_NUM` = 0 |
| IF-008 Authentication port | `PARA_AUTH_EN` = 0 | `i_auth_rd_data`, `i_auth_busy`, `i_auth_fail` = 0; `i_auth_ok` to any value (not used when `PARA_AUTH_EN` = 0) | `o_auth_*` open | `authenticated` reads 1 while the debug gate is open (section 18) |
| IF-010 Interrupt | No CPU handles debug events | — | `o_int_rvdbg` open | No interrupt; the events stay visible in `rvdbg_irq_raw` if IF-004 is connected |

### 6.6 Asynchronous wrapper of the bus ports (FEAT-015)

`m_rvdbg_top` has synchronous AXI4 and APB4 ports on CLK-DM. When the Debug block and the NoC are separate physical blocks, the clock tree of CLK-DM would have to be balanced over the whole TOP. The wrapper removes that need: two halves are placed in the two blocks and only 2-phase bundled-data channels run between them. `m_rvdbg_top` is not changed.

| Half | Placement | Clock | Connects to |
|---|---|---|---|
| `m_rvdbg_async_dbg` | Debug block, next to `m_rvdbg_top` | CLK-DM | IF-002, IF-003 and IF-004 of `m_rvdbg_top` |
| `m_rvdbg_async_noc` | NoC side | CLK-NOC | NoC manager port (debug memory), NoC subordinate port (SBA), APB bus |

All CPUs and clusters reach the debug memory through the NoC, so one pair of halves serves every hart; the number of CPUs does not change the wrapper.

#### 6.6.1 Channels

Each channel has the wires `cdc_<channel>_req` (toggle), `cdc_<channel>_data` (payload, held from the request toggle to the acknowledge) and `cdc_<channel>_ack` (toggle). Every request and acknowledge bit passes one library synchronizer of `PARA_ASYNC_SYNC_TYPE` flops (2 to 4, default 2; the same value in both halves).

| Channel | Direction | Payload | Width (bits) |
|---|---|---|---|
| `dmem_aw`, `dmem_ar` | NoC to DM | ID, address [11:0], length, size, burst | `PARA_DMEM_ID_W` + 25 |
| `dmem_w` | NoC to DM | data, strobe, last | `PARA_AXI_DATA_W` × 9 / 8 + 1 |
| `dmem_b` | DM to NoC | ID, response | `PARA_DMEM_ID_W` + 2 |
| `dmem_r` | DM to NoC | ID, data, response, last | `PARA_DMEM_ID_W` + `PARA_AXI_DATA_W` + 3 |
| `sba_aw`, `sba_ar` | DM to NoC | address, size, protection | `PARA_AXI_ADDR_W` + 6 |
| `sba_w` | DM to NoC | data, strobe | `PARA_AXI_DATA_W` × 9 / 8 |
| `sba_b` | NoC to DM | response | 2 |
| `sba_r` | NoC to DM | data, response | `PARA_AXI_DATA_W` + 2 |
| `apb` | NoC to DM, response back | request (IP 005 format); response: error, read data | 56; 33 |

A channel carries one beat per round trip, that is 2 to 3 cycles of the receiving clock for the request plus the same in the sending clock for the acknowledge (with 2-flop synchronizers). The throughput is lower than that of the synchronous ports; the debug traffic does not need more (one instruction or data word at a time).

#### 6.6.2 Behavior

- One read and one write are outstanding per AXI port of the NoC half.
- The debug memory write address is sent to the DM only after the first data beat has been sent, so a NoC reset between the two leaves nothing pending in the DM.
- AXI attributes that the DM does not use (lock, cache, protection, QoS, region) do not cross. The NoC half drives the constant SBA attributes again.
- The APB port has no `penable` input in the NoC half: IP 005 starts on `psel`, and the Debug half creates setup and access phases again.

#### 6.6.3 NoC reset

`ndmreset` resets the NoC but not the DM (REF-001 §3.2). `i_rst_n_noc` is therefore a synchronized status in the NoC half and resets no flop (RDC-004).

| Access in flight when the NoC reset is asserted | Action |
|---|---|
| Debug memory write, not sent to the DM | Cancelled |
| Debug memory write, first beat sent | The missing beats are sent with strobe 0; the response is discarded |
| Debug memory read | The remaining beats up to RLAST are discarded |
| SBA read or write | Answered with SLVERR, `sbcs.sberror` = 7; the debugger clears it and repeats the access |
| APB access | Completed in the CSR block (a write takes effect); the response is discarded |

While the NoC is in reset, the NoC ports drive no valid and no PREADY and accept no new access, and a new SBA access is answered with SLVERR.

#### 6.6.4 Integration rules

1. Connect the `cdc_*` ports of the two halves directly, without logic, and constrain them with `sdc/m_rvdbg_async.sdc` (EXC-007 to EXC-009).
2. Connect the same `i_rst_n_dm` to both halves and to `m_rvdbg_top`. Do not connect the NoC reset or `ndmreset` to it.
3. At `m_rvdbg_top`, tie the inputs that do not cross: `i_axi_dmem_*` lock, cache, prot, qos and region = 0, `i_axi_sba_bid` and `i_axi_sba_rid` = 0, `i_axi_sba_rlast` = 1.
4. Route the 4 KiB window 0x0000_0000 to 0x0000_0FFF of every CPU to the debug memory port of the NoC half (ASM-002, ASM-012), and keep CLK-NOC running while a debugger is connected (ASM-013).
5. The hart signals (IF-005) and reset signals (IF-006) do not pass the wrapper. The receiver of `o_ctrl_hart_debug_req`, `o_ctrl_hart_rst_req` and `o_ctrl_ndmreset` synchronizes each bit with 2 flops in its own clock. The inputs from the harts are already synchronized in `u_sec` (CDC-003).
6. With `PARA_SBA_EN` = 0 the SBA channels remain in the wrapper and stay idle.

**Padding beats.** The strobe-0 padding beats of a cut burst have no effect: a data word is written per byte strobe, and a hart event needs byte 0 strobed (section 9, BUG-037).

### 6.7 DM with a DMI port and DTM for a debug network (FEAT-016)

`m_rvdbg_top` holds one DTM and one DM. An SoC with several DMs, or with a debug network between the JTAG pins and the DMs, uses the two parts separately (DEC-040). `m_rvdbg_top` is not changed.

| Part | Use |
|---|---|
| `m_rvdbg_dtm` with `PARA_DMI_ABITS` > 7 and `PARA_DMI_ERR_EN` = 1 | One per JTAG port. The network decodes the upper address bits and may answer with a failure |
| `m_rvdbg_dm_top` | One per DM. The same DM, CSR, security and SBA logic as `m_rvdbg_top`, with a DMI port instead of the JTAG port |

**DMI port of `m_rvdbg_dm_top`.** All signals are synchronous to `i_clk_dmi`, which may be asynchronous to `i_clk_dm`. `PARA_IDCODE` does not exist; every other port and parameter is that of `m_rvdbg_top`.

| Port | Direction | Width | Function |
|---|---|---|---|
| `i_clk_dmi` | input | 1 | Clock of the DMI master (CLK-DMI). It takes the place of CLK-TCK in sections 7 and 17: EXC-001 to EXC-003 apply to it |
| `i_dmi_req` | input | 1 | One-cycle pulse that launches a request; not while a response is outstanding |
| `i_dmi_req_data` | input | 42 | Bit 41 sequence, 40:34 address, 33:2 data, 1:0 op; stable from `i_dmi_req` until the response |
| `o_dmi_resp_data` | output | 35 | Bit 34 sequence, 33:2 data, 1:0 op (always 0); the response has arrived when bit 34 equals the sequence bit of the request |

Rules for the DMI master:

1. The sequence bit is 0 after reset and toggles at every request, so the first request carries 1.
2. The sequence bit restarts at 0 with every reset by `i_rst_n_dm`. A reset of the master alone is not allowed while the DM keeps running, because the two sequence bits would then differ.
3. The master releases its reset in CLK-DMI; `m_rvdbg_dm_top` synchronizes `i_rst_n_dm` to CLK-DMI for its own flops.

**Failed response.** With `PARA_DMI_ERR_EN` = 1 a response with op 2 in state `ENUM_ST_DMI_WAIT` sets the sticky `dmistat` = 2 (REF-001 §6.1.5), and operations are ignored as for busy. The response data of a failure has no meaning.

- A failure has priority over a `dmireset` in the same cycle and over `dmistat` = 3.
- `dmireset` clears `dmistat` = 2 only after a Capture-DR of `dmi` has shown it as op 2. Reason: a debugger that clears an earlier busy would otherwise also clear a failure that arrived in the meantime, and would take the failed access as good. A capture of `dtmcs` does not count, because OpenOCD discards the value it reads in the `dtmcs` scan that writes `dmireset` (`increase_dmi_busy_delay` in `riscv-013.c`). A debugger that reads only `dtmcs` therefore sees 2 until it makes one `dmi` scan.
- `dtmhardreset` always clears it, and drops a failure that is still in flight.
- TRST* does not clear it (as DEC-035).

`rtl/m_rvdbg_dm_top.sv` is generated from `rtl/m_rvdbg_top.sv` by `rtl/gen_dm_top.py`. After a change of `m_rvdbg_top.sv`, run the script again; `--check` reports a difference. File list: `filelist.f` followed by `filelist_dm.f`.

## 7. Clock, reset, and power

### 7.1 Clock domains

| Domain | Clock port | Edge | Frequency range | Source | Relationship to other clocks | Gating policy |
|---|---|---|---|---|---|---|
| CLK-DM | `i_clk_dm` | Rising | 8 × f(CLK-TCK) to 800 MHz for the response latency of REQ-PERF-001; any lower frequency works, but the DMI then reports busy | SoC clock of the CPU cluster and the AXI interconnect | Asynchronous to CLK-TCK | Shall run whenever a debugger is connected; the SoC shall not gate it while `rvdbg_sts.dm_active` = 1 (ASM-009) |
| CLK-TCK | `i_clk_tck` | Rising and falling | 0 to 50 MHz, duty cycle 40 to 60 % | JTAG probe, through the pad | Asynchronous to CLK-DM | Stops between scans (normal JTAG behavior) |
| CLK-NOC | `i_clk_noc` of `m_rvdbg_async_noc` (FEAT-015 only) | Rising | Any; set by the SoC | NoC clock | Asynchronous to CLK-DM and CLK-TCK | Shall run while a debugger is connected and during the NoC reset (ASM-013) |

### 7.2 CDC and RDC

| Crossing ID | From → to | Signals | Structure | Reset handling | Constraints / verification |
|---|---|---|---|---|---|
| CDC-001 | CLK-TCK → CLK-DM | DMI request: 1 sequence bit, 7-bit address, 32-bit data, 2-bit op | `u_dmi_req_cdc`: `m_vlsit_ahs2_top` with `PARA_AHS2_DATA_W` = 42, `PARA_AHS2_SYNC_TYPE` = 2, `PARA_AHS2_DST_MODE` = 0, `PARA_AHS2_ACK_DATA_MODE` = 0 and `i_ack` tied to 1. Toggle request, 2-flop synchronizer, bundled data held stable; the acknowledge toggle returns through a 2-flop synchronizer (`u_src/u_sync_ack`) in the source clock | The source half is reset by the DMI reset (the DM reset released in CLK-TCK) and the destination half by the DM reset, so both halves and both sequence bits are reset together and a TRST*-only reset leaves the crossing untouched (RDC-001, DEC-035) | `set_max_delay` on the bundled data (EXC-002); CDC analysis; simulation with random clock ratios |
| CDC-002 | CLK-DM → CLK-TCK | DMI response: 1 sequence bit, 32-bit data, 2-bit op | `u_dmi_resp_cdc`: `m_vlsit_ahs2_top` with `PARA_AHS2_DATA_W` = 35, other parameters as in CDC-001 | As CDC-001 (the destination half is reset by the DMI reset). The DTM discards a response whose sequence bit does not match its outstanding request | As CDC-001 (EXC-003) |
| CDC-003 | Asynchronous → CLK-DM | `i_ctrl_debug_en`, `i_sts_hart_in_rst`, `i_sts_hart_unavailable`, `i_sts_ndmreset_pending`, `i_ctrl_ext_trigger` | One `m_vlsit_afifo_cell_sync` (`PARA_AFIFO_CELL_TYPE` = 2, one 2-flop synchronizer cell) per bit in `u_sec`. All are levels; the bits of a vector are independent. The bits of the 4-bit enable code of `PARA_GATE_HARDEN` = 1 are synchronized one by one, so a change between two closed codes can show 4'b1010 for one cycle; the gate therefore opens only when the synchronized code is 4'b1010 in two consecutive cycles (BUG-028). Integration rule: `i_auth_ok` is not synchronized; it is decoded combinationally, so the authentication engine shall drive every bit from a CLK-DM flop | DM reset; reset value 0 (debug disabled, hart not in reset) | False path to the first flop (EXC-004); CDC analysis |
| CDC-004 | Asynchronous → CLK-TCK, CLK-DM | Release of `i_rst_n_tck` and `i_rst_n_dm` | `m_vlsit_rst_sync` per domain | — | Recovery and removal checked after synchronization; RDC analysis |
| CDC-005 | CLK-NOC → CLK-DM | FEAT-015: channels `dmem_aw`, `dmem_w`, `dmem_ar`, `sba_b`, `sba_r`, `apb` request | `m_rvdbg_async_src` and `m_rvdbg_async_dst` (IP 011 `m_vlsit_ahs2_src`, `m_vlsit_ahs2_dst`); for `apb` the IP 005 halves `m_vlsit_apbcdc_mst` (CLK-NOC) and `m_vlsit_apbcdc_slv` (CLK-DM). Toggle request and acknowledge through `PARA_ASYNC_SYNC_TYPE`-flop synchronizers; payload held stable until the acknowledge | Both halves are reset by the DM reset only (RDC-003) | EXC-007; simulation with the metastability model (TEST-038) |
| CDC-006 | CLK-DM → CLK-NOC | FEAT-015: channels `dmem_b`, `dmem_r`, `sba_aw`, `sba_w`, `sba_ar`, `apb` response | As CDC-005 | As CDC-005 | As CDC-005 |
| RDC-001 | DM reset → TCK domain | TAP and DMI path of the DTM, CLK-TCK halves of the DMI crossings | The TCK reset includes `i_rst_n_dm`; the DMI reset is `i_rst_n_dm` alone released by its own `m_vlsit_rst_sync` in CLK-TCK, so a DM reset resets the whole TCK domain and TRST* resets only the TAP (DEC-035) | — | RDC analysis |
| RDC-002 | `dmactive` soft reset → AXI ports | AXI handshake state | `dmactive` = 0 resets neither `u_dm_mem` nor the AXI state of `u_sba`; beats in flight complete | — | Simulation (TEST-030) |
| RDC-003 | DM reset → both halves of every wrapper channel | Request and acknowledge toggles | `i_rst_n_dm` resets both halves; each half releases it with its own `m_vlsit_rst_sync`, with the scan bypass of REQ-DFT-001. The toggles of both sides restart at 0 | A half that leaves reset first can launch a request at once: it is held as a level until the other half samples it | RDC analysis; simulation |
| RDC-004 | NoC reset → wrapper | `i_rst_n_noc` | Not used as an asynchronous reset. One `m_vlsit_afifo_cell_sync` in CLK-NOC makes the status that quiets the NoC ports and starts the actions of section 6.6.3 | ASM-013 | RDC analysis; simulation (TEST-039) |

### 7.3 Reset domains and sequencing

| Reset ID | Port | Polarity / assertion | Sync or async | Scope | Deassertion | Reset value |
|---|---|---|---|---|---|---|
| RST-DM | `i_rst_n_dm` | Active-low | Async assertion / synchronized release by `u_rst_ctrl` (`m_vlsit_rst_sync`, 2 stages) | All CLK-DM state: DM registers, debug memory, SBA, security (software lock, counter), CSR | 2 rising edges of `i_clk_dm` after release | All flops 0, except `custom0` and `custom1` = 0xFFFF_FFFF, `sbcs.sbaccess` = 2, the abstract-command words and WHERETO = `ebreak` (0x0010_0073), and with `PARA_GATE_HARDEN` = 1 the lock code = 4'b0101 and `reg_gate_n` = 1 |
| RST-TCK | `i_rst_n_tck` AND `i_rst_n_dm` | Active-low | Async assertion / synchronized release by `u_rst_ctrl` (`m_vlsit_rst_sync`, 2 stages) | CLK-TCK state of the TAP: TAP (Test-Logic-Reset), IR (IDCODE), scan registers, TDO | 2 rising edges of `i_clk_tck` after release | TAP in Test-Logic-Reset, IR = 0b00001 |
| RST-DMI | `i_rst_n_dm` | Active-low | Async assertion / synchronized release in CLK-TCK by `u_rst_ctrl` (`m_vlsit_rst_sync`, 2 stages) | CLK-TCK state of the DMI path: FSM dmi, sequence bit, request and response registers and `dmistat` of the DTM, CLK-TCK halves of both DMI crossings; not reset by TRST* (DEC-035, BUG-026) | 2 rising edges of `i_clk_tck` after release | FSM dmi idle, sequence bit 0, `dmistat` = 0 |
| RST-SOFT-DM | `dmcontrol.dmactive` = 0 | Active-low level | Synchronous to `i_clk_dm` | DM registers of REF-001 §3.14 except `dmactive`, `custom0` and `custom1`. Kept: `halted` (reflects the hart), `havereset` (cleared only by `ackhavereset`, REQ-FUNC-005) and `resethaltreq`. Cleared: the pending halt on reset (it is not armed again while `dmactive` = 0, and no debug request is driven while `dmactive` = 0, DEC-034), GO and RESUME flags, `resumeack`, `haltreq`, `hartreset`, `ndmreset`, `hawindow`, groups, the abstract command state, `data`, `progbuf` and the SBA front end; the SBA manager drains a transaction in flight (`o_sba_abort`). Not affected: the DMI response register, the authentication port, `u_sec`, `u_dm_mem` and the CSR. The other fields of the `dmcontrol` write that clears `dmactive` are ignored (`ndmreset`, `hartreset`, `haltreq`, `resumereq`, `ackhavereset`, `setresethaltreq`, `clrresethaltreq`; REF-001 §3.14.2, BUG-031) | Next write of `dmactive` = 1 | Reset values of REF-001 §3.14 |
| RST-SOFT-DTM | `dtmcs.dtmhardreset` = 1 | Pulse | Synchronous to `i_clk_tck` (Update-DR) | DTM state and `dmistat`; not the sequence bit | Immediate | `dmistat` = 0; the DTM copies of address, write data, op and response data = 0 (BUG-035); FSM `dmi` to `ENUM_ST_DMI_IDLE`, or to `ENUM_ST_DMI_DROP` when a request is outstanding (`ENUM_ST_DMI_WAIT`, section 10.1) |

Reset rules:

- `o_ctrl_ndmreset` and `o_ctrl_hart_rst_req` never reset the IP (REF-001 §3.2).
- The Test-Logic-Reset state reached through TMS resets the IR to IDCODE. It does not reset `dmistat` or the DMI state; only `dtmhardreset` and RST-DMI reset those, and `dmireset` clears `dmistat` (REF-001 §6.1.4). TRST* does not reset them (DEC-035).
- While RST-DM is asserted, the AXI valid outputs are 0 (REF-007 A3.1).
- The DM does not depend on the hart reset. A hart in reset is reported as unavailable.
- In scan mode (`i_dft_scan_mode` = 1) the synchronizers pass the reset ports through directly (REQ-DFT-001).

### 7.4 Power intent (if applicable)

N/A: the IP has one power domain. It shall be in the same power domain as CLK-DM, which stays on while a debug session is open (ASM-009).

Harts in another power domain report `i_sts_hart_unavailable` = 1 while they are powered down. During that time the SoC isolation cells hold `i_sts_hart_in_rst` at 0 and `i_sts_hart_unavailable` at 1 (DEP-003).

## 8. Parameters and elaboration configurations

Each parameter is declared as `parameter logic [31:0] PARA_*` with the three PAR-02 comment lines; the table gives their content.

| Parameter | Purpose | Default | Legal values / range | Dependencies / invalid combinations | Effect |
|---|---|---|---|---|---|
| `PARA_HART_NUM` | Number of harts connected to the DM (unit: count) | 4 | 1 to 32 | — | Width of the hart ports; harts at or above this number are nonexistent |
| `PARA_HARTID_BASE` | `mhartid` of hart 0 of this DM (unit: none) | 0 | 0 to 2^20 − 32 | `PARA_HARTID_BASE` + `PARA_HART_NUM` ≤ 2^20 | The debug ROM subtracts it from `mhartid` (DEC-010) |
| `PARA_XLEN` | Register width of the harts (unit: bit) | 64 | 32, 64 | — | `aarsize` 3 support; `LPARA_DATACOUNT` |
| `PARA_PROGBUF_SIZE` | Number of program buffer words (unit: count) | 2 | 1 to 16 | — | Debug memory size; `abstractcs.progbufsize` |
| `PARA_ABS_MEM_EN` | Builds Access Memory (unit: none) | 0 | 0, 1 | — | `LPARA_DATACOUNT` |
| `PARA_SBA_EN` | Builds SBA (unit: none) | 1 | 0, 1 | — | SBA engine and `sbcs` contents |
| `PARA_SBA_AXPROT` | AxPROT value of SBA transactions (unit: none) | 1 (privileged, secure, data) | 0 to 7 | — | `o_axi_sba_awprot`, `o_axi_sba_arprot` |
| `PARA_AUTH_EN` | Builds the authentication port (unit: none) | 0 | 0, 1 | — | `authenticated` source, `authdata` |
| `PARA_GATE_HARDEN` | Builds the fault-injection hardened debug gate (unit: none) | 0 | 0, 1 | — | Width of `i_ctrl_debug_en` and `i_auth_ok` (`LPARA_GATE_W`); 4-bit lock code; complementary gate registers; `o_sec_alarm` and `rvdbg_sts.gate_alarm` (DEC-022) |
| `PARA_HALT_GROUP_NUM` | Number of halt and resume groups, group 0 excluded (unit: count) | 4 | 0 to 31 | — | `dmcs2` |
| `PARA_EXT_TRIGGER_NUM` | Number of external trigger inputs and outputs (unit: count) | 2 | 0 to 16 | A value above 0 requires `PARA_HALT_GROUP_NUM` > 0 | Trigger port behavior |
| `PARA_AXI_ADDR_W` | AXI address width of both AXI ports (unit: bit) | 64 | 32 to 64 | — | Port widths; `sbcs.sbasize` |
| `PARA_AXI_DATA_W` | AXI data width of both AXI ports (unit: bit) | 64 | 32, 64 | — | Port widths; `sbaccess64` |
| `PARA_DMEM_ID_W` | AXI ID width of the debug memory subordinate (unit: bit) | 4 | 1 to 16 | — | Port widths |
| `PARA_SBA_ID_W` | AXI ID width of the SBA manager (unit: bit) | 1 | 1 to 16 | — | Port widths |
| `PARA_IDCODE` | JTAG IDCODE value (unit: none) | 0x0000_0001 (placeholder) | Any 32-bit value with bit 0 = 1 | The integrator shall set the version, part number and JEP106 manufacturer identity (ASM-001) | IDCODE register |
| `PARA_DMEM_WR_SPLIT` | Data-word write port of `u_dm_mem` to `u_dm_ctrl` (unit: none) | 0 | 0, 1 | — | 0: one 32-bit slice per data word, a 64-bit beat writes two words in one cycle; 1: one 32-bit lane per cycle, a 64-bit beat with both lanes enabled holds WREADY low one extra cycle (DEC-025) |
| `PARA_DMEM_EVENT_DUAL` | Two hart events in one 64-bit W beat (unit: none) | 0 | 0, 1 | — | 0: when both lanes carry an event the lane-1 event is dropped; 1: both are reported, the second index on `o_mem_hart_idx_hi` (DEC-026) |

Parameters of `m_rvdbg_dtm` that `m_rvdbg_top` leaves at their defaults (section 6.7, DEC-040):

| Parameter | Purpose | Default | Legal values / range | Dependencies / invalid combinations | Effect |
|---|---|---|---|---|---|
| `PARA_DMI_ABITS` | Width of the DMI address (unit: bit) | 7 | 7 to 32 | The DM of this IP decodes 7 bits; the network decodes the others | `dtmcs.abits`; length of `dmi` (`PARA_DMI_ABITS` + 34); width of `o_dmi_req_data` (`PARA_DMI_ABITS` + 35) |
| `PARA_DMI_ERR_EN` | Reports a failed DMI response (unit: none) | 0 | 0, 1 | — | 1: response op 2 sets `dmistat` = 2; one more flop, `reg_fail_seen` |

| Localparam | Value | Use |
|---|---|---|
| `LPARA_DATACOUNT` | (`PARA_XLEN` / 32) × (1 + `PARA_ABS_MEM_EN`) | Number of `data` words: 1, 2 or 4 |
| `LPARA_EXT_TRIGGER_W` | `PARA_EXT_TRIGGER_NUM` when it is above 0, otherwise 1 | Width of the trigger ports |
| `LPARA_HART_IDX_W` | 5 | Width of the hart index (32 harts) |
| `LPARA_GATE_W` | 4 when `PARA_GATE_HARDEN` = 1, otherwise 1 | Width of `i_ctrl_debug_en` and `i_auth_ok` |
| `LPARA_GATE_OPEN` | 4'b1010 when `PARA_GATE_HARDEN` = 1, otherwise 1'b1 | Value of `i_ctrl_debug_en` that permits debug and of `i_auth_ok` that authenticates |
| `LPARA_MEM_WDATA_W` | 32 when `PARA_DMEM_WR_SPLIT` = 1, otherwise 32 × `LPARA_DATACOUNT` | Width of the data-word write port between `u_dm_mem` and `u_dm_ctrl` (DEC-025) |
| `LPARA_MEM_WSTRB_W` | `LPARA_MEM_WDATA_W` / 8 | Byte-strobe width of that port |

| Configuration | Parameter overrides | Features/interfaces | Expected hierarchy | Elaboration/lint/synthesis target |
|---|---|---|---|---|
| CFG-BASE | Defaults | Section 4 | All modules of section 14.2 | Elaboration, lint, synthesis at 800 MHz |
| CFG-RV32 | `PARA_HART_NUM` 1, `PARA_XLEN` 32, `PARA_AXI_ADDR_W` 32, `PARA_AXI_DATA_W` 32 | Section 4 | All | Elaboration, lint |
| CFG-MAX | `PARA_HART_NUM` 32, `PARA_PROGBUF_SIZE` 16, `PARA_ABS_MEM_EN` 1, `PARA_AUTH_EN` 1, `PARA_GATE_HARDEN` 1, `PARA_HALT_GROUP_NUM` 31, `PARA_EXT_TRIGGER_NUM` 16 | Section 4 | All | Elaboration, lint, synthesis (worst timing and area) |
| CFG-MIN | `PARA_HART_NUM` 1, `PARA_XLEN` 32, `PARA_PROGBUF_SIZE` 1, `PARA_SBA_EN` 0, `PARA_HALT_GROUP_NUM` 0, `PARA_EXT_TRIGGER_NUM` 0, `PARA_AXI_DATA_W` 32, `PARA_AXI_ADDR_W` 32 | Section 4 | `m_rvdbg_sba` not elaborated | Elaboration, lint, synthesis (minimum area) |

The top module checks for illegal configurations at elaboration time in simulation and lint flows (the check sits in the `` `ifndef VLSIT_SYNTHESIS `` branch, an R-011 deviation of SCP-03 recorded in the RTL header; synthesis skips it). The check instantiates no logic and stops elaboration with `$fatal` (REQ-PARAM-001) for any of these cases:

- a parameter outside its legal range;
- `PARA_IDCODE[0]` = 0;
- `PARA_EXT_TRIGGER_NUM` > 0 with `PARA_HALT_GROUP_NUM` = 0;
- `PARA_HARTID_BASE` > 2^20 - 32 (BUG-033);
- `PARA_HARTID_BASE` + `PARA_HART_NUM` > 2^20, computed in 33 bits so that a large base cannot wrap (BUG-033).

## 9. Data representation and arithmetic

Bit 0 is the least significant bit everywhere, and all quantities are unsigned. The AXI4 data buses are little-endian: byte lane n carries the address offset n modulo the bus width in bytes (REF-007 A3.4, byte invariance).

**Debug memory map.** The 4 KiB window sits at the address that the interconnect routes to IF-002. Offsets are in bytes and are decoded from AxADDR[11:0]. This is the private memory of the execution-based DM (REF-001 A.2), not a software register map.

| Offset | Size | Name | Hart access | Content |
|---|---|---|---|---|
| 0x100 | 4 | HALTED | Write | The hart writes its index when it enters the park loop (halted) |
| 0x104 | 4 | GOING | Write | The hart writes its index when it has seen the GO flag and starts the command |
| 0x108 | 4 | RESUMING | Write | The hart writes its index when it has seen the RESUME flag and is about to execute `dret` |
| 0x10C | 4 | EXCEPTION | Write | The hart writes its index after an exception during a command |
| 0x300 | 4 | WHERETO | Read | One `jal` instruction to 0x320 (abstract words) or 0x340 (program buffer) |
| 0x320 to 0x33C | 8 × 4 | ABSCMD | Read | Instruction words generated for the command; unused words hold `ebreak` |
| 0x340 to 0x37C | `PARA_PROGBUF_SIZE` × 4 | PROGBUF | Read | Program buffer words written by the debugger |
| 0x340 + 4 × `PARA_PROGBUF_SIZE` | 4 | IMPEBREAK | Read | `ebreak` (0x0010_0073) |
| 0x3C0 to 0x3CC | `LPARA_DATACOUNT` × 4 | DATA | Read and write | `data0` to `data3` |
| 0x400 to 0x41F | 32 × 1 | FLAGS | Read | One byte per hart index: bit 0 GO, bit 1 RESUME, other bits 0 |
| 0x800 to 0x87F | 32 × 4 | ROM | Read | Debug ROM: halt entry at 0x800, exception entry at 0x808 |
| Other offsets | — | — | — | Read 0, write ignored |

`hartinfo` reports `dataaccess` = 1, `datasize` = `LPARA_DATACOUNT`, `dataaddr` = 0x3C0 and `nscratch` = 0 (REF-001 §3.14.3). The ROM keeps `s0` in `dscratch1` and `s1` in `dscratch0`, so no debug scratch register is left for the debugger; the Access Memory and CSR command words use `s0` and `s1` as scratch registers and restore them from these copies (DEC-028, which supersedes DEC-011).

The debug ROM (DEC-024) is 32 words and the same for RV32 and RV64. The hart index is (`mhartid` − `PARA_HARTID_BASE`[4:0]) AND 31, computed in `s1`. The halt entry saves `s0` and `s1`; the exception entry saves nothing, so the copies of the last halt entry stay valid after an exception inside a command. The GOING and RESUMING paths restore `s0` and `s1` before `jalr` and `dret`, so the abstract words and the program buffer see the user registers. The source is `verification/scripts/rom_asm.py`.

| Offset | Word | Instruction | Note |
|---|---|---|---|
| 0x800 | 0x7B341073 | `csrw dscratch1, s0` | Halt entry: save s0 |
| 0x804 | 0x0180006F | `j 0x81C` |  |
| 0x808 | 0xF14024F3 | `csrr s1, mhartid` | Exception entry: saves nothing |
| 0x80C | built from `PARA_HARTID_BASE` | `addi s1, s1, -BASE[4:0]` |  |
| 0x810 | 0x01F4F493 | `andi s1, s1, 31` |  |
| 0x814 | 0x10902623 | `sw s1, 0x10C(x0)` | Write EXCEPTION |
| 0x818 | 0x0080006F | `j 0x820` |  |
| 0x81C | 0x7B249073 | `csrw dscratch0, s1` | Save s1 |
| 0x820 | 0x0FF0000F | `fence` |  |
| 0x824 | 0xF14024F3 | `csrr s1, mhartid` |  |
| 0x828 | built from `PARA_HARTID_BASE` | `addi s1, s1, -BASE[4:0]` |  |
| 0x82C | 0x01F4F493 | `andi s1, s1, 31` |  |
| 0x830 | 0x10902023 | `sw s1, 0x100(x0)` | Write HALTED |
| 0x834 | 0x4004C403 | `lbu s0, 0x400(s1)` | Park loop: read the flag byte |
| 0x838 | 0xFE040EE3 | `beqz s0, 0x834` |  |
| 0x83C | 0x00147413 | `andi s0, s0, 1` |  |
| 0x840 | 0x00041A63 | `bnez s0, 0x854` | GO set: go to 0x854 |
| 0x844 | 0x10902423 | `sw s1, 0x108(x0)` | Write RESUMING |
| 0x848 | 0x7B302473 | `csrr s0, dscratch1` |  |
| 0x84C | 0x7B2024F3 | `csrr s1, dscratch0` |  |
| 0x850 | 0x7B200073 | `dret` | Resume |
| 0x854 | 0x10902223 | `sw s1, 0x104(x0)` | Write GOING |
| 0x858 | 0x7B302473 | `csrr s0, dscratch1` |  |
| 0x85C | 0x7B2024F3 | `csrr s1, dscratch0` |  |
| 0x860 | 0x30000067 | `jalr x0, 0x300(x0)` | Jump through WHERETO |
| 0x864 to 0x87C | 0x00100073 | `ebreak` | Unused words |

Every DM word lies below offset 0x800 or in the ROM. When the window is at address 0, the ROM can therefore reach every DM word with `x0`-relative loads and stores (12-bit signed offset) (REF-001 A.2; DEP-001).

| Quantity | Width | Encoding / range | Extension / truncation | Overflow / invalid behavior |
|---|---:|---|---|---|
| DMI request | 41 + 1 | `{seq, address[6:0], data[31:0], op[1:0]}`; op 0 nop, 1 read, 2 write, 3 reserved (treated as nop) | — | Address of an unimplemented register: read 0, write ignored |
| DMI response | 34 + 1 | `{seq, data[31:0], op[1:0]}`; op is always 0 | — | — |
| Hart index | 5 | 0 to `PARA_HART_NUM` − 1 | Taken from bits [4:0] of the 32-bit word the hart writes; the ROM has already subtracted `PARA_HARTID_BASE` | Bits [31:5] not 0, or index ≥ `PARA_HART_NUM`: the write is ignored |
| `hartsel` | 20 (`hartsello` 10 bits used, `hartselhi` reads 0) | 0 to 1023 can be written; a value ≥ `PARA_HART_NUM` selects a nonexistent hart | `HARTSELLEN` = 10 | Nonexistent hart: `anynonexistent` = 1, and commands end with `cmderr` = 4 |
| Abstract and SBA timeout (`custom0`, `custom1`) | 32 | 0 disables; 1 to 0xFFFF_FFFF cycles of `i_clk_dm` | — | `custom0`: counter loaded at command acceptance, decremented each busy cycle; the timeout is in the cycle where it reaches 1, so `busy` lasts exactly `custom0` cycles. `custom1`: counter loaded at the transaction start, decremented each transaction cycle; the timeout fires in transaction cycle `custom1` + 1 (registered zero flag, DEC-031), and a response in that cycle wins |
| SBA address | `PARA_AXI_ADDR_W` | `sbaddress1:sbaddress0`; `sbaddress1` reads 0 when `PARA_AXI_ADDR_W` = 32, otherwise all 32 bits are stored and read back | Bits above `PARA_AXI_ADDR_W` are not driven on AxADDR | The register increments modulo 2^64; the AXI address is its low `PARA_AXI_ADDR_W` bits |
| SBA access size | 3 (`sbaccess`) | 0: 8 bit, 1: 16 bit, 2: 32 bit, 3: 64 bit, 4: 128 bit | Read data zero-extended into `sbdata0`; `sbdata1` is written only by a 64-bit read and keeps its value otherwise (REF-001 §3.14.28 allows any value) | Unsupported size: `sberror` = 4 |
| Failed-attempt count | 16 | 0 to 0xFFFF, saturating | — | Saturates at 0xFFFF (no wrap) |
| `regno` after `aarpostincrement` | 16 | `regno` + 1 | — | Wraps from 0xFFFF to 0x0000; REF-001 §3.7.1.1 leaves overflow to the implementation, and the next command then targets a CSR number and is legal |

## 10. Detailed functional behavior

### 10.1 Modes and state transitions

The IP has five finite-state machines (FSMs):

| FSM | Owner | Clock / reset | Purpose |
|---|---|---|---|
| `tap` | `m_rvdbg_dtm` | CLK-TCK / RST-TCK | IEEE 1149.1 TAP controller (REF-006 Figure 5-1) |
| `dmi` | `m_rvdbg_dtm` | CLK-TCK / RST-DMI, RST-SOFT-DTM | DMI request launch and response wait in the DTM |
| `cmd` | `m_rvdbg_dm_ctrl` | CLK-DM / RST-DM, RST-SOFT-DM | Abstract command engine |
| `sba` | `m_rvdbg_sba` | CLK-DM / RST-DM | SBA AXI4 manager |
| `mem` | `m_rvdbg_dm_mem` | CLK-DM / RST-DM | Debug memory AXI4 subordinate |

The run state of each hart (halted, resume acknowledged, `havereset`) is held in per-hart flag bits, not in an FSM. Their set and clear conditions are in OP-004 to OP-008.

<!-- FSM figures are inserted below by vlsit_fsm_diagram.py -->

#### FSM tap

Purpose, owning block, clock and reset: the TAP controller of REF-006 §5.1 in `m_rvdbg_dtm`. It changes state at the rising edge of `i_clk_tck` on the value of `i_jtag_tms` (REF-006 §5.1.1 b). RST-TCK forces `ENUM_ST_TEST_LOGIC_RESET` asynchronously (REF-006 §3.6.1 a, §5.3.1).

| Mode/state | Entry condition | State function | Hold behavior | Outputs / side effects |
|---|---|---|---|---|
| `ENUM_ST_TEST_LOGIC_RESET` | RST-TCK, or TMS = 1 in `ENUM_ST_SELECT_IR_SCAN` | Test logic disabled; the IR holds IDCODE | Stays while TMS = 1 | IR parallel output set to 0b00001 (REF-006 Table 6-1) |
| `ENUM_ST_RUN_TEST_IDLE` | TMS = 0 in Test-Logic-Reset, Update-DR or Update-IR | Idle between scans; DMI requests progress in the DM | Stays while TMS = 0 | None |
| `ENUM_ST_SELECT_DR_SCAN` | TMS = 1 in Run-Test/Idle, Update-DR or Update-IR | Temporary state | None (one cycle) | None |
| `ENUM_ST_CAPTURE_DR` | TMS = 0 in Select-DR-Scan | Load the selected data register | None | Data register parallel load (rising edge) |
| `ENUM_ST_SHIFT_DR` | TMS = 0 in Capture-DR or Exit2-DR | Shift the selected data register | Stays while TMS = 0 | `o_jtag_tdo_oe` = 1 |
| `ENUM_ST_EXIT1_DR` | TMS = 1 in Capture-DR or Shift-DR | Temporary state | None | None |
| `ENUM_ST_PAUSE_DR` | TMS = 0 in Exit1-DR | Shift paused | Stays while TMS = 0 | None |
| `ENUM_ST_EXIT2_DR` | TMS = 1 in Pause-DR | Temporary state | None | None |
| `ENUM_ST_UPDATE_DR` | TMS = 1 in Exit1-DR or Exit2-DR | Update the selected data register | None | `dtmcs` actions and DMI request launch (falling edge) |
| `ENUM_ST_SELECT_IR_SCAN` | TMS = 1 in Select-DR-Scan | Temporary state | None | None |
| `ENUM_ST_CAPTURE_IR` | TMS = 0 in Select-IR-Scan | Load 0b00001 into the IR shift stage | None | IR capture |
| `ENUM_ST_SHIFT_IR` | TMS = 0 in Capture-IR or Exit2-IR | Shift the IR | Stays while TMS = 0 | `o_jtag_tdo_oe` = 1 |
| `ENUM_ST_EXIT1_IR` | TMS = 1 in Capture-IR or Shift-IR | Temporary state | None | None |
| `ENUM_ST_PAUSE_IR` | TMS = 0 in Exit1-IR | Shift paused | Stays while TMS = 0 | None |
| `ENUM_ST_EXIT2_IR` | TMS = 1 in Pause-IR | Temporary state | None | None |
| `ENUM_ST_UPDATE_IR` | TMS = 1 in Exit1-IR or Exit2-IR | Latch the new instruction | None | IR parallel output updated (falling edge) |

| Source state | Destination state | Abstract transition event | Exact condition / priority |
|---|---|---|---|
| `ENUM_ST_TEST_LOGIC_RESET` | `ENUM_ST_RUN_TEST_IDLE` | leave reset | TMS = 0 |
| `ENUM_ST_RUN_TEST_IDLE` | `ENUM_ST_SELECT_DR_SCAN` | start scan | TMS = 1 |
| `ENUM_ST_SELECT_DR_SCAN` | `ENUM_ST_CAPTURE_DR` | select DR | TMS = 0 |
| `ENUM_ST_SELECT_DR_SCAN` | `ENUM_ST_SELECT_IR_SCAN` | go to IR | TMS = 1 |
| `ENUM_ST_CAPTURE_DR` | `ENUM_ST_SHIFT_DR` | shift DR | TMS = 0 |
| `ENUM_ST_CAPTURE_DR` | `ENUM_ST_EXIT1_DR` | skip shift | TMS = 1 |
| `ENUM_ST_SHIFT_DR` | `ENUM_ST_EXIT1_DR` | end shift | TMS = 1 |
| `ENUM_ST_EXIT1_DR` | `ENUM_ST_PAUSE_DR` | pause | TMS = 0 |
| `ENUM_ST_EXIT1_DR` | `ENUM_ST_UPDATE_DR` | update | TMS = 1 |
| `ENUM_ST_PAUSE_DR` | `ENUM_ST_EXIT2_DR` | end pause | TMS = 1 |
| `ENUM_ST_EXIT2_DR` | `ENUM_ST_SHIFT_DR` | resume shift | TMS = 0 |
| `ENUM_ST_EXIT2_DR` | `ENUM_ST_UPDATE_DR` | update | TMS = 1 |
| `ENUM_ST_UPDATE_DR` | `ENUM_ST_RUN_TEST_IDLE` | idle | TMS = 0 |
| `ENUM_ST_UPDATE_DR` | `ENUM_ST_SELECT_DR_SCAN` | next scan | TMS = 1 |
| `ENUM_ST_SELECT_IR_SCAN` | `ENUM_ST_CAPTURE_IR` | select IR | TMS = 0 |
| `ENUM_ST_SELECT_IR_SCAN` | `ENUM_ST_TEST_LOGIC_RESET` | reset | TMS = 1 |
| `ENUM_ST_CAPTURE_IR` | `ENUM_ST_SHIFT_IR` | shift IR | TMS = 0 |
| `ENUM_ST_CAPTURE_IR` | `ENUM_ST_EXIT1_IR` | skip shift | TMS = 1 |
| `ENUM_ST_SHIFT_IR` | `ENUM_ST_EXIT1_IR` | end shift | TMS = 1 |
| `ENUM_ST_EXIT1_IR` | `ENUM_ST_PAUSE_IR` | pause | TMS = 0 |
| `ENUM_ST_EXIT1_IR` | `ENUM_ST_UPDATE_IR` | update | TMS = 1 |
| `ENUM_ST_PAUSE_IR` | `ENUM_ST_EXIT2_IR` | end pause | TMS = 1 |
| `ENUM_ST_EXIT2_IR` | `ENUM_ST_SHIFT_IR` | resume shift | TMS = 0 |
| `ENUM_ST_EXIT2_IR` | `ENUM_ST_UPDATE_IR` | update | TMS = 1 |
| `ENUM_ST_UPDATE_IR` | `ENUM_ST_RUN_TEST_IDLE` | idle | TMS = 0 |
| `ENUM_ST_UPDATE_IR` | `ENUM_ST_SELECT_DR_SCAN` | next scan | TMS = 1 |

The state register is 4 bits wide and every encoding is used, so no invalid encoding exists. Five TCK rising edges with TMS = 1 reach `ENUM_ST_TEST_LOGIC_RESET` from any state (REF-006 §5.1.2).

<!-- FSM-DIAGRAM:FSM tap -->
![FSM tap: IEEE 1149.1 TAP controller of m_rvdbg_dtm](figures/fsm_tap/rvdbg_fsm_tap.svg)

```json
{
  "page_name": "FSM_TAP",
  "out_name": "rvdbg_fsm_tap.drawio",
  "function": "FSM tap (m_rvdbg_dtm)",
  "initial": "ENUM_ST_TEST_LOGIC_RESET",
  "reset": {
    "signal": "i_rst_n_tck",
    "active_level": "low"
  },
  "state_pattern": "^ENUM_ST_[A-Z0-9_]+$",
  "states": [
    {
      "name": "ENUM_ST_TEST_LOGIC_RESET",
      "conditional_exit": true,
      "hold_conditions": [
        "TMS = 1"
      ]
    },
    {
      "name": "ENUM_ST_RUN_TEST_IDLE",
      "conditional_exit": true,
      "hold_conditions": [
        "TMS = 0"
      ]
    },
    {
      "name": "ENUM_ST_SELECT_DR_SCAN",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_CAPTURE_DR",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SHIFT_DR",
      "conditional_exit": true,
      "hold_conditions": [
        "TMS = 0"
      ]
    },
    {
      "name": "ENUM_ST_EXIT1_DR",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_PAUSE_DR",
      "conditional_exit": true,
      "hold_conditions": [
        "TMS = 0"
      ]
    },
    {
      "name": "ENUM_ST_EXIT2_DR",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_UPDATE_DR",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SELECT_IR_SCAN",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_CAPTURE_IR",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SHIFT_IR",
      "conditional_exit": true,
      "hold_conditions": [
        "TMS = 0"
      ]
    },
    {
      "name": "ENUM_ST_EXIT1_IR",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_PAUSE_IR",
      "conditional_exit": true,
      "hold_conditions": [
        "TMS = 0"
      ]
    },
    {
      "name": "ENUM_ST_EXIT2_IR",
      "conditional_exit": false,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_UPDATE_IR",
      "conditional_exit": false,
      "hold_conditions": []
    }
  ],
  "transitions": [
    {
      "src": "ENUM_ST_TEST_LOGIC_RESET",
      "dst": "ENUM_ST_TEST_LOGIC_RESET",
      "label": "TMS = 1",
      "route_type": "curved",
      "route_side": "bottom"
    },
    {
      "src": "ENUM_ST_RUN_TEST_IDLE",
      "dst": "ENUM_ST_RUN_TEST_IDLE",
      "label": "TMS = 0",
      "route_type": "curved",
      "route_side": "bottom"
    },
    {
      "src": "ENUM_ST_SHIFT_DR",
      "dst": "ENUM_ST_SHIFT_DR",
      "label": "TMS = 0",
      "route_type": "curved",
      "route_side": "top"
    },
    {
      "src": "ENUM_ST_PAUSE_DR",
      "dst": "ENUM_ST_PAUSE_DR",
      "label": "TMS = 0",
      "route_type": "curved",
      "route_side": "top"
    },
    {
      "src": "ENUM_ST_SHIFT_IR",
      "dst": "ENUM_ST_SHIFT_IR",
      "label": "TMS = 0",
      "route_type": "curved",
      "route_side": "top"
    },
    {
      "src": "ENUM_ST_PAUSE_IR",
      "dst": "ENUM_ST_PAUSE_IR",
      "label": "TMS = 0",
      "route_type": "curved",
      "route_side": "top"
    },
    {
      "src": "ENUM_ST_TEST_LOGIC_RESET",
      "dst": "ENUM_ST_RUN_TEST_IDLE",
      "label": "TMS = 0",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_RUN_TEST_IDLE",
      "dst": "ENUM_ST_SELECT_DR_SCAN",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SELECT_DR_SCAN",
      "dst": "ENUM_ST_CAPTURE_DR",
      "label": "TMS = 0",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SELECT_DR_SCAN",
      "dst": "ENUM_ST_SELECT_IR_SCAN",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_CAPTURE_DR",
      "dst": "ENUM_ST_SHIFT_DR",
      "label": "TMS = 0",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_CAPTURE_DR",
      "dst": "ENUM_ST_EXIT1_DR",
      "label": "TMS = 1",
      "route_type": "curved",
      "waypoints": [
        [
          590,
          600
        ],
        [
          590,
          1010
        ],
        [
          680,
          1010
        ]
      ]
    },
    {
      "src": "ENUM_ST_SHIFT_DR",
      "dst": "ENUM_ST_EXIT1_DR",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_EXIT1_DR",
      "dst": "ENUM_ST_PAUSE_DR",
      "label": "TMS = 0",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_EXIT1_DR",
      "dst": "ENUM_ST_UPDATE_DR",
      "label": "TMS = 1",
      "route_type": "curved",
      "waypoints": [
        [
          680,
          1190
        ],
        [
          560,
          1190
        ],
        [
          560,
          1760
        ],
        [
          690,
          1760
        ]
      ]
    },
    {
      "src": "ENUM_ST_PAUSE_DR",
      "dst": "ENUM_ST_EXIT2_DR",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_EXIT2_DR",
      "dst": "ENUM_ST_SHIFT_DR",
      "label": "TMS = 0",
      "route_type": "curved",
      "waypoints": [
        [
          1000,
          1600
        ],
        [
          1000,
          850
        ]
      ]
    },
    {
      "src": "ENUM_ST_EXIT2_DR",
      "dst": "ENUM_ST_UPDATE_DR",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_UPDATE_DR",
      "dst": "ENUM_ST_RUN_TEST_IDLE",
      "label": "TMS = 0",
      "route_type": "curved",
      "waypoints": [
        [
          300,
          1890
        ],
        [
          300,
          450
        ]
      ]
    },
    {
      "src": "ENUM_ST_UPDATE_DR",
      "dst": "ENUM_ST_SELECT_DR_SCAN",
      "label": "TMS = 1",
      "route_type": "curved",
      "waypoints": [
        [
          480,
          1820
        ],
        [
          480,
          480
        ],
        [
          650,
          480
        ]
      ]
    },
    {
      "src": "ENUM_ST_SELECT_IR_SCAN",
      "dst": "ENUM_ST_CAPTURE_IR",
      "label": "TMS = 0",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SELECT_IR_SCAN",
      "dst": "ENUM_ST_TEST_LOGIC_RESET",
      "label": "TMS = 1",
      "route_type": "curved",
      "waypoints": [
        [
          1800,
          -60
        ],
        [
          470,
          -60
        ],
        [
          470,
          100
        ]
      ]
    },
    {
      "src": "ENUM_ST_CAPTURE_IR",
      "dst": "ENUM_ST_SHIFT_IR",
      "label": "TMS = 0",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_CAPTURE_IR",
      "dst": "ENUM_ST_EXIT1_IR",
      "label": "TMS = 1",
      "route_type": "curved",
      "waypoints": [
        [
          1960,
          600
        ],
        [
          1960,
          1010
        ],
        [
          1870,
          1010
        ]
      ]
    },
    {
      "src": "ENUM_ST_SHIFT_IR",
      "dst": "ENUM_ST_EXIT1_IR",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_EXIT1_IR",
      "dst": "ENUM_ST_PAUSE_IR",
      "label": "TMS = 0",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_EXIT1_IR",
      "dst": "ENUM_ST_UPDATE_IR",
      "label": "TMS = 1",
      "route_type": "curved",
      "waypoints": [
        [
          1870,
          1190
        ],
        [
          1990,
          1190
        ],
        [
          1990,
          1850
        ]
      ]
    },
    {
      "src": "ENUM_ST_PAUSE_IR",
      "dst": "ENUM_ST_EXIT2_IR",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_EXIT2_IR",
      "dst": "ENUM_ST_SHIFT_IR",
      "label": "TMS = 0",
      "route_type": "curved",
      "waypoints": [
        [
          1550,
          1600
        ],
        [
          1550,
          850
        ]
      ]
    },
    {
      "src": "ENUM_ST_EXIT2_IR",
      "dst": "ENUM_ST_UPDATE_IR",
      "label": "TMS = 1",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_UPDATE_IR",
      "dst": "ENUM_ST_RUN_TEST_IDLE",
      "label": "TMS = 0",
      "route_type": "curved",
      "waypoints": [
        [
          1800,
          2010
        ],
        [
          0,
          2010
        ],
        [
          0,
          350
        ]
      ]
    },
    {
      "src": "ENUM_ST_UPDATE_IR",
      "dst": "ENUM_ST_SELECT_DR_SCAN",
      "label": "TMS = 1",
      "route_type": "curved",
      "waypoints": [
        [
          1270,
          1850
        ],
        [
          1270,
          480
        ],
        [
          850,
          480
        ]
      ]
    }
  ],
  "condition_aliases": [
    {
      "label": "TMS = 0",
      "expression": "i_jtag_tms == 1'b0 (sampled at the rising edge of i_clk_tck)"
    },
    {
      "label": "TMS = 1",
      "expression": "i_jtag_tms == 1'b1 (sampled at the rising edge of i_clk_tck)"
    }
  ],
  "layout": {
    "positions": {
      "ENUM_ST_TEST_LOGIC_RESET": [
        200,
        100
      ],
      "ENUM_ST_RUN_TEST_IDLE": [
        200,
        350
      ],
      "ENUM_ST_SELECT_DR_SCAN": [
        750,
        350
      ],
      "ENUM_ST_CAPTURE_DR": [
        750,
        600
      ],
      "ENUM_ST_SHIFT_DR": [
        750,
        850
      ],
      "ENUM_ST_EXIT1_DR": [
        750,
        1100
      ],
      "ENUM_ST_PAUSE_DR": [
        750,
        1350
      ],
      "ENUM_ST_EXIT2_DR": [
        750,
        1600
      ],
      "ENUM_ST_UPDATE_DR": [
        750,
        1850
      ],
      "ENUM_ST_SELECT_IR_SCAN": [
        1800,
        350
      ],
      "ENUM_ST_CAPTURE_IR": [
        1800,
        600
      ],
      "ENUM_ST_SHIFT_IR": [
        1800,
        850
      ],
      "ENUM_ST_EXIT1_IR": [
        1800,
        1100
      ],
      "ENUM_ST_PAUSE_IR": [
        1800,
        1350
      ],
      "ENUM_ST_EXIT2_IR": [
        1800,
        1600
      ],
      "ENUM_ST_UPDATE_IR": [
        1800,
        1850
      ]
    }
  }
}
```

*Figure 10-1. FSM tap: IEEE 1149.1 TAP controller of m_rvdbg_dtm. Source: `figures/fsm_tap/rvdbg_fsm_tap.drawio` (draw.io, VLSIT library, generated by `vlsit_fsm_diagram.py`).*
<!-- /FSM-DIAGRAM:FSM tap -->

#### FSM dmi

Purpose, owning block, clock and reset: the DMI request controller of `m_rvdbg_dtm`. It decides whether a `dmi` Update-DR may launch a request, and it receives the response. RST-DMI and `dtmhardreset` act on it as stated below; TRST* does not (DEC-035).

| Mode/state | Entry condition | State function | Hold behavior | Outputs / side effects |
|---|---|---|---|---|
| `ENUM_ST_DMI_IDLE` | RST-DMI; response received; discarded response received | No request outstanding; Capture-DR reports op 0 or the sticky `dmistat` | Stays until a request is launched | None |
| `ENUM_ST_DMI_WAIT` | Request launched at Update-DR | Request outstanding; Capture-DR reports op 3 | Stays until the response with the matching sequence bit arrives | A new op scanned in this state sets `dmistat` = 3 |
| `ENUM_ST_DMI_DROP` | `dtmhardreset` while waiting | The outstanding response will be discarded | Stays until the response arrives | New ops are refused: `dmistat` = 3 |

| Source state | Destination state | Abstract transition event | Exact condition / priority |
|---|---|---|---|
| `ENUM_ST_DMI_IDLE` | `ENUM_ST_DMI_WAIT` | request launch | Update-DR with IR = DMI, scanned op 1 or 2, `dmistat` = 0 |
| `ENUM_ST_DMI_WAIT` | `ENUM_ST_DMI_IDLE` | response | Response sequence bit equals the request sequence bit (a level compare; the bit differs from the launch until the response arrives); the response data is stored (the response op is always 0 in `m_rvdbg_top`; section 6.7 for a failed response) |
| `ENUM_ST_DMI_WAIT` | `ENUM_ST_DMI_DROP` | hard reset | Update-DR with IR = DTMCS and `dtmhardreset` = 1 (priority over a response in the same cycle: the response is then discarded) |
| `ENUM_ST_DMI_DROP` | `ENUM_ST_DMI_IDLE` | response discarded | Response sequence bit equals the request sequence bit |

The 2-bit state register has one unused encoding. It behaves as `ENUM_ST_DMI_IDLE`: no request is outstanding, a launch in that cycle is accepted, and without one the next state is `ENUM_ST_DMI_IDLE` (BUG-038). The state register changes at the falling edge of `i_clk_tck`, together with the Update-DR actions.

<!-- FSM-DIAGRAM:FSM dmi -->
![FSM dmi: DMI request controller of m_rvdbg_dtm](figures/fsm_dmi/rvdbg_fsm_dmi.svg)

```json
{
  "page_name": "FSM_DMI",
  "out_name": "rvdbg_fsm_dmi.drawio",
  "function": "FSM dmi (m_rvdbg_dtm)",
  "initial": "ENUM_ST_DMI_IDLE",
  "reset": {
    "signal": "i_rst_n_dmi",
    "active_level": "low"
  },
  "state_pattern": "^ENUM_ST_[A-Z0-9_]+$",
  "states": [
    {
      "name": "ENUM_ST_DMI_IDLE",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_DMI_WAIT",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_DMI_DROP",
      "conditional_exit": true,
      "hold_conditions": []
    }
  ],
  "transitions": [
    {
      "src": "ENUM_ST_DMI_IDLE",
      "dst": "ENUM_ST_DMI_IDLE",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_DMI_WAIT",
      "dst": "ENUM_ST_DMI_WAIT",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_DMI_DROP",
      "dst": "ENUM_ST_DMI_DROP",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_DMI_IDLE",
      "dst": "ENUM_ST_DMI_WAIT",
      "label": "request launch",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_DMI_WAIT",
      "dst": "ENUM_ST_DMI_IDLE",
      "label": "response",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_DMI_WAIT",
      "dst": "ENUM_ST_DMI_DROP",
      "label": "hard reset",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_DMI_DROP",
      "dst": "ENUM_ST_DMI_IDLE",
      "label": "response discarded",
      "route_type": "curved"
    }
  ],
  "condition_aliases": [
    {
      "label": "request launch",
      "expression": "Update-DR && IR == DMI && (op == 1 || op == 2) && dmistat == 0"
    },
    {
      "label": "response",
      "expression": "response sequence bit == request sequence bit (level compare) && !(Update-DR && IR == DTMCS && dtmhardreset)"
    },
    {
      "label": "hard reset",
      "expression": "Update-DR && IR == DTMCS && dtmhardreset == 1 (priority over response)"
    },
    {
      "label": "response discarded",
      "expression": "response sequence bit == request sequence bit"
    }
  ]
}
```

*Figure 10-2. FSM dmi: DMI request controller of m_rvdbg_dtm. Source: `figures/fsm_dmi/rvdbg_fsm_dmi.drawio` (draw.io, VLSIT library, generated by `vlsit_fsm_diagram.py`).*
<!-- /FSM-DIAGRAM:FSM dmi -->

#### FSM cmd

Purpose, owning block, clock and reset: the abstract command engine of `m_rvdbg_dm_ctrl` (REF-001 §3.7, A.2). RST-DM and RST-SOFT-DM force `ENUM_ST_CMD_IDLE`. `busy` is 1 in every state except `ENUM_ST_CMD_IDLE`.

| Mode/state | Entry condition | State function | Hold behavior | Outputs / side effects |
|---|---|---|---|---|
| `ENUM_ST_CMD_IDLE` | Reset; command completed, failed or timed out | Accepts a command from `command` or `abstractauto` | Stays without an accepted command | `busy` = 0 |
| `ENUM_ST_CMD_GO` | Accepted command | GO flag of the selected hart set; waiting for the hart to write GOING | Stays until GOING, timeout or gate loss | Timeout counter loaded from `custom0` and counting |
| `ENUM_ST_CMD_EXEC` | GOING written by the selected hart | The hart executes the abstract words and the program buffer | Stays until HALTED, EXCEPTION, timeout or gate loss | GO flag cleared; timeout counter counting |

| Source state | Destination state | Abstract transition event | Exact condition / priority |
|---|---|---|---|
| `ENUM_ST_CMD_IDLE` | `ENUM_ST_CMD_GO` | command accepted | DMI write of `command` while `busy` = 0, or a pending auto-execute, with `cmderr` = 0, `dmactive` = 1, gate = 1 and authenticated, a supported command, and `hartsel` naming an existing hart that is halted and available. A rejected command sets `cmderr` = 2 (checked first) or 4 and stays in IDLE; with `cmderr` ≠ 0 the command starts nothing and the written value is not stored, so a later auto-execute re-runs the last accepted command (REF-001 §3.14.7, BUG-019) |
| `ENUM_ST_CMD_GO` | `ENUM_ST_CMD_EXEC` | hart started | GOING write with the index of the selected hart |
| `ENUM_ST_CMD_GO` | `ENUM_ST_CMD_IDLE` | timeout or abort | Timeout: the counter loaded with `custom0` at acceptance reaches 1, so `busy` lasts exactly `custom0` cycles (`cmderr` = 3); or gate = 0 (`cmderr` = 3); or the command hart enters reset (`cmderr` = 3, ERR-019, BUG-029); or `dmactive` = 0 (no error kept) |
| `ENUM_ST_CMD_EXEC` | `ENUM_ST_CMD_IDLE` | command done | HALTED write by the selected hart; `aarpostincrement` applied. HALTED or EXCEPTION in the same cycle as a timeout, gate loss or hart reset ends the command by that write |
| `ENUM_ST_CMD_EXEC` | `ENUM_ST_CMD_IDLE` | exception | EXCEPTION write by the selected hart: `cmderr` = 3 (priority over a HALTED write in the same cycle) |
| `ENUM_ST_CMD_EXEC` | `ENUM_ST_CMD_IDLE` | timeout or abort | As GO to IDLE; also the selected hart entering reset (`cmderr` = 3) |

The 2-bit state register has one unused encoding. It behaves as `ENUM_ST_CMD_IDLE`: `busy` = 0, a command in that cycle is accepted, and without one the next state is `ENUM_ST_CMD_IDLE` (BUG-038).

<!-- FSM-DIAGRAM:FSM cmd -->
![FSM cmd: abstract command engine of m_rvdbg_dm_ctrl](figures/fsm_cmd/rvdbg_fsm_cmd.svg)

```json
{
  "page_name": "FSM_CMD",
  "out_name": "rvdbg_fsm_cmd.drawio",
  "function": "FSM cmd (m_rvdbg_dm_ctrl)",
  "initial": "ENUM_ST_CMD_IDLE",
  "reset": {
    "signal": "i_rst_n_dm",
    "active_level": "low"
  },
  "state_pattern": "^ENUM_ST_[A-Z0-9_]+$",
  "states": [
    {
      "name": "ENUM_ST_CMD_IDLE",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_CMD_GO",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_CMD_EXEC",
      "conditional_exit": true,
      "hold_conditions": []
    }
  ],
  "transitions": [
    {
      "src": "ENUM_ST_CMD_IDLE",
      "dst": "ENUM_ST_CMD_IDLE",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_CMD_GO",
      "dst": "ENUM_ST_CMD_GO",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_CMD_EXEC",
      "dst": "ENUM_ST_CMD_EXEC",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_CMD_IDLE",
      "dst": "ENUM_ST_CMD_GO",
      "label": "command accepted",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_CMD_GO",
      "dst": "ENUM_ST_CMD_EXEC",
      "label": "hart started",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_CMD_GO",
      "dst": "ENUM_ST_CMD_IDLE",
      "label": "timeout or abort",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_CMD_EXEC",
      "dst": "ENUM_ST_CMD_IDLE",
      "label": "command ended",
      "route_type": "curved"
    }
  ],
  "condition_aliases": [
    {
      "label": "command accepted",
      "expression": "(DMI write of command || autoexec) && cmderr == 0 && gate && supported && selected hart halted"
    },
    {
      "label": "hart started",
      "expression": "GOING write && written index == selected hart"
    },
    {
      "label": "timeout or abort",
      "expression": "timeout counter == 0 (cmderr = 3) || !gate (cmderr = 3) || !dmactive"
    },
    {
      "label": "command ended",
      "expression": "HALTED write by selected hart || EXCEPTION write (cmderr = 3, priority over HALTED) || timeout counter == 0 || !gate || !dmactive || selected hart in reset (cmderr = 3)"
    }
  ]
}
```

*Figure 10-3. FSM cmd: abstract command engine of m_rvdbg_dm_ctrl. Source: `figures/fsm_cmd/rvdbg_fsm_cmd.drawio` (draw.io, VLSIT library, generated by `vlsit_fsm_diagram.py`).*
<!-- /FSM-DIAGRAM:FSM cmd -->

#### FSM sba

Purpose, owning block, clock and reset: the SBA engine of `m_rvdbg_sba` (REF-001 §3.10). Only RST-DM resets it. `dmactive` = 0 clears the SBA registers but lets an AXI transaction in flight finish in `ENUM_ST_SBA_DRAIN` (RDC-002).

| Mode/state | Entry condition | State function | Hold behavior | Outputs / side effects |
|---|---|---|---|---|
| `ENUM_ST_SBA_IDLE` | Reset; response received or drained | Waits for an access request | Stays without a request | `sbbusy` = 0 |
| `ENUM_ST_SBA_RD_ADDR` | Read request accepted by the checks | Drives AR | Stays until `i_axi_sba_arready` = 1 | `o_axi_sba_arvalid` = 1 |
| `ENUM_ST_SBA_RD_DATA` | AR accepted | Waits for R | Stays until `i_axi_sba_rvalid` = 1 | `o_axi_sba_rready` = 1 |
| `ENUM_ST_SBA_WR_REQ` | Write request accepted by the checks | Drives AW and W | Stays until both are accepted | `o_axi_sba_awvalid`, `o_axi_sba_wvalid` = 1 until each handshake |
| `ENUM_ST_SBA_WR_RESP` | AW and W accepted | Waits for B | Stays until `i_axi_sba_bvalid` = 1 | `o_axi_sba_bready` = 1 |
| `ENUM_ST_SBA_DRAIN` | Timeout, or `dmactive` = 0, while a transaction is in flight | Completes the AXI handshakes and discards the result | Stays until the handshake of the outstanding channel completes | `sbbusy` = 1; handshakes driven as in the left state |

| Source state | Destination state | Abstract transition event | Exact condition / priority |
|---|---|---|---|
| `ENUM_ST_SBA_IDLE` | `ENUM_ST_SBA_RD_ADDR` | read start | Read trigger, `sberror` = 0, `sbbusyerror` = 0, gate = 1, aligned, size supported |
| `ENUM_ST_SBA_IDLE` | `ENUM_ST_SBA_WR_REQ` | write start | DMI write of `sbdata0` with the same checks |
| `ENUM_ST_SBA_RD_ADDR` | `ENUM_ST_SBA_RD_DATA` | address accepted | `o_axi_sba_arvalid` and `i_axi_sba_arready` |
| `ENUM_ST_SBA_RD_DATA` | `ENUM_ST_SBA_IDLE` | read done | `i_axi_sba_rvalid`: data or `sberror` stored; auto-increment; `sbreadondata` read of the next word is started from IDLE |
| `ENUM_ST_SBA_WR_REQ` | `ENUM_ST_SBA_WR_RESP` | write accepted | Both AW and W handshakes done (same or different cycles) |
| `ENUM_ST_SBA_WR_RESP` | `ENUM_ST_SBA_IDLE` | write done | `i_axi_sba_bvalid`: `sberror` stored; auto-increment |
| `ENUM_ST_SBA_RD_ADDR`, `ENUM_ST_SBA_RD_DATA`, `ENUM_ST_SBA_WR_REQ`, `ENUM_ST_SBA_WR_RESP` | `ENUM_ST_SBA_DRAIN` | timeout or abort | Timeout (the enabled counter has been 0 for one cycle, i.e. transaction cycle `custom1` + 1; `sberror` = 1), or `dmactive` = 0. In `ENUM_ST_SBA_RD_DATA` and `ENUM_ST_SBA_WR_RESP` an R or B response in the same cycle has priority and the FSM returns to IDLE. In `ENUM_ST_SBA_RD_ADDR` and `ENUM_ST_SBA_WR_REQ` the timeout or abort has priority over an address handshake in the same cycle, which DRAIN then completes |
| `ENUM_ST_SBA_DRAIN` | `ENUM_ST_SBA_IDLE` | drained | The last outstanding handshake (R or B) completes |

The 3-bit state register has two unused encodings. They behave as `ENUM_ST_SBA_IDLE`: `sbbusy` = 0, the timeout counter does not run, a start in that cycle is accepted, and without one the next state is `ENUM_ST_SBA_IDLE` (BUG-038). In `ENUM_ST_SBA_DRAIN` a pending AR, AW or W is kept valid until it is accepted (REF-007 A3.2: valid cannot be withdrawn), and the response is then awaited.

<!-- FSM-DIAGRAM:FSM sba -->
![FSM sba: SBA engine of m_rvdbg_sba](figures/fsm_sba/rvdbg_fsm_sba.svg)

```json
{
  "page_name": "FSM_SBA",
  "out_name": "rvdbg_fsm_sba.drawio",
  "function": "FSM sba (m_rvdbg_sba)",
  "initial": "ENUM_ST_SBA_IDLE",
  "reset": {
    "signal": "i_rst_n_dm",
    "active_level": "low"
  },
  "state_pattern": "^ENUM_ST_[A-Z0-9_]+$",
  "states": [
    {
      "name": "ENUM_ST_SBA_IDLE",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SBA_RD_ADDR",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SBA_RD_DATA",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SBA_WR_REQ",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SBA_WR_RESP",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_SBA_DRAIN",
      "conditional_exit": true,
      "hold_conditions": []
    }
  ],
  "transitions": [
    {
      "src": "ENUM_ST_SBA_IDLE",
      "dst": "ENUM_ST_SBA_IDLE",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_SBA_RD_ADDR",
      "dst": "ENUM_ST_SBA_RD_ADDR",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_SBA_RD_DATA",
      "dst": "ENUM_ST_SBA_RD_DATA",
      "label": "",
      "route_type": "curved",
      "route_side": "right"
    },
    {
      "src": "ENUM_ST_SBA_WR_REQ",
      "dst": "ENUM_ST_SBA_WR_REQ",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_SBA_WR_RESP",
      "dst": "ENUM_ST_SBA_WR_RESP",
      "label": "",
      "route_type": "curved",
      "route_side": "right"
    },
    {
      "src": "ENUM_ST_SBA_DRAIN",
      "dst": "ENUM_ST_SBA_DRAIN",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_SBA_IDLE",
      "dst": "ENUM_ST_SBA_RD_ADDR",
      "label": "read start",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SBA_IDLE",
      "dst": "ENUM_ST_SBA_WR_REQ",
      "label": "write start",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SBA_RD_ADDR",
      "dst": "ENUM_ST_SBA_RD_DATA",
      "label": "address accepted",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SBA_RD_DATA",
      "dst": "ENUM_ST_SBA_IDLE",
      "label": "read done",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SBA_WR_REQ",
      "dst": "ENUM_ST_SBA_WR_RESP",
      "label": "write accepted",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SBA_WR_RESP",
      "dst": "ENUM_ST_SBA_IDLE",
      "label": "write done",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_SBA_RD_ADDR",
      "dst": "ENUM_ST_SBA_DRAIN",
      "label": "timeout or abort",
      "route_type": "curved",
      "route_side": "top"
    },
    {
      "src": "ENUM_ST_SBA_RD_DATA",
      "dst": "ENUM_ST_SBA_DRAIN",
      "label": "timeout or abort",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_SBA_WR_REQ",
      "dst": "ENUM_ST_SBA_DRAIN",
      "label": "timeout or abort",
      "route_type": "curved",
      "route_side": "bottom"
    },
    {
      "src": "ENUM_ST_SBA_WR_RESP",
      "dst": "ENUM_ST_SBA_DRAIN",
      "label": "timeout or abort",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_SBA_DRAIN",
      "dst": "ENUM_ST_SBA_IDLE",
      "label": "drained",
      "route_type": "curved"
    }
  ],
  "condition_aliases": [
    {
      "label": "read start",
      "expression": "(sbreadonaddr write of sbaddress0 || sbreadondata read of sbdata0) && sberror == 0 && !sbbusyerror && gate && aligned && size supported"
    },
    {
      "label": "write start",
      "expression": "DMI write of sbdata0 && sberror == 0 && !sbbusyerror && gate && aligned && size supported"
    },
    {
      "label": "address accepted",
      "expression": "o_axi_sba_arvalid && i_axi_sba_arready"
    },
    {
      "label": "read done",
      "expression": "i_axi_sba_rvalid && o_axi_sba_rready"
    },
    {
      "label": "write accepted",
      "expression": "AW handshake done && W handshake done"
    },
    {
      "label": "write done",
      "expression": "i_axi_sba_bvalid && o_axi_sba_bready"
    },
    {
      "label": "timeout or abort",
      "expression": "timeout counter == 0 (sberror = 1) || !dmactive"
    },
    {
      "label": "drained",
      "expression": "last outstanding R or B handshake completes"
    }
  ],
  "layout": {
    "positions": {
      "ENUM_ST_SBA_IDLE": [
        200,
        500
      ],
      "ENUM_ST_SBA_RD_ADDR": [
        600,
        200
      ],
      "ENUM_ST_SBA_RD_DATA": [
        1100,
        200
      ],
      "ENUM_ST_SBA_DRAIN": [
        1500,
        500
      ],
      "ENUM_ST_SBA_WR_RESP": [
        1100,
        800
      ],
      "ENUM_ST_SBA_WR_REQ": [
        600,
        800
      ]
    }
  }
}
```

*Figure 10-4. FSM sba: SBA engine of m_rvdbg_sba. Source: `figures/fsm_sba/rvdbg_fsm_sba.drawio` (draw.io, VLSIT library, generated by `vlsit_fsm_diagram.py`).*
<!-- /FSM-DIAGRAM:FSM sba -->

#### FSM mem

Purpose, owning block, clock and reset: the AXI4 subordinate of `m_rvdbg_dm_mem`. Only RST-DM resets it.

| Mode/state | Entry condition | State function | Hold behavior | Outputs / side effects |
|---|---|---|---|---|
| `ENUM_ST_MEM_IDLE` | Reset; burst completed | Arbitrates AR against AW (round robin) | Stays without a request | `o_axi_dmem_arready` or `o_axi_dmem_awready` = 1 for the chosen channel |
| `ENUM_ST_MEM_RD` | AR accepted | Returns AxLEN + 1 beats | Stays until the last beat is accepted | `o_axi_dmem_rvalid` = 1 from the second cycle of the state (registered RDATA, loaded in the first cycle); `o_axi_dmem_rlast` on the last beat |
| `ENUM_ST_MEM_WR` | AW accepted | Accepts AxLEN + 1 write beats | Stays until beat AxLEN + 1 is accepted (`i_axi_dmem_wlast` is ignored) | `o_axi_dmem_wready` = 1; one write per beat |
| `ENUM_ST_MEM_BRESP` | Last write beat accepted | Returns the write response | Stays until `i_axi_dmem_bready` = 1 | `o_axi_dmem_bvalid` = 1 |

| Source state | Destination state | Abstract transition event | Exact condition / priority |
|---|---|---|---|
| `ENUM_ST_MEM_IDLE` | `ENUM_ST_MEM_RD` | read accepted | AR handshake; AR wins when the round-robin pointer points to read, or AW is not valid |
| `ENUM_ST_MEM_IDLE` | `ENUM_ST_MEM_WR` | write accepted | AW handshake; AW wins when the pointer points to write, or AR is not valid |
| `ENUM_ST_MEM_RD` | `ENUM_ST_MEM_IDLE` | read done | Last beat handshake (`o_axi_dmem_rlast`, `i_axi_dmem_rready`) |
| `ENUM_ST_MEM_WR` | `ENUM_ST_MEM_BRESP` | write data done | Handshake of beat AxLEN + 1 (beat count 0); `i_axi_dmem_wlast` is not used |
| `ENUM_ST_MEM_BRESP` | `ENUM_ST_MEM_IDLE` | response done | `i_axi_dmem_bready` = 1 |

The 2-bit state register uses every encoding. A write beat whose `wlast` disagrees with the beat count is accepted with the count: the FSM ends the burst at beat AxLEN + 1 and ignores `wlast` otherwise. A protocol checker flags that case in verification.

<!-- FSM-DIAGRAM:FSM mem -->
![FSM mem: AXI4 subordinate of m_rvdbg_dm_mem](figures/fsm_mem/rvdbg_fsm_mem.svg)

```json
{
  "page_name": "FSM_MEM",
  "out_name": "rvdbg_fsm_mem.drawio",
  "function": "FSM mem (m_rvdbg_dm_mem)",
  "initial": "ENUM_ST_MEM_IDLE",
  "reset": {
    "signal": "i_rst_n_dm",
    "active_level": "low"
  },
  "state_pattern": "^ENUM_ST_[A-Z0-9_]+$",
  "states": [
    {
      "name": "ENUM_ST_MEM_IDLE",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_MEM_RD",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_MEM_WR",
      "conditional_exit": true,
      "hold_conditions": []
    },
    {
      "name": "ENUM_ST_MEM_BRESP",
      "conditional_exit": true,
      "hold_conditions": []
    }
  ],
  "transitions": [
    {
      "src": "ENUM_ST_MEM_IDLE",
      "dst": "ENUM_ST_MEM_IDLE",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_MEM_RD",
      "dst": "ENUM_ST_MEM_RD",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_MEM_WR",
      "dst": "ENUM_ST_MEM_WR",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_MEM_BRESP",
      "dst": "ENUM_ST_MEM_BRESP",
      "label": "",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_MEM_IDLE",
      "dst": "ENUM_ST_MEM_RD",
      "label": "read accepted",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_MEM_RD",
      "dst": "ENUM_ST_MEM_IDLE",
      "label": "read done",
      "route_type": "curved"
    },
    {
      "src": "ENUM_ST_MEM_IDLE",
      "dst": "ENUM_ST_MEM_WR",
      "label": "write accepted",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_MEM_WR",
      "dst": "ENUM_ST_MEM_BRESP",
      "label": "write data done",
      "route_type": "straight"
    },
    {
      "src": "ENUM_ST_MEM_BRESP",
      "dst": "ENUM_ST_MEM_IDLE",
      "label": "response done",
      "route_type": "curved"
    }
  ],
  "condition_aliases": [
    {
      "label": "read accepted",
      "expression": "i_axi_dmem_arvalid && o_axi_dmem_arready (AR chosen: pointer at read || !i_axi_dmem_awvalid)"
    },
    {
      "label": "read done",
      "expression": "o_axi_dmem_rvalid && i_axi_dmem_rready && o_axi_dmem_rlast"
    },
    {
      "label": "write accepted",
      "expression": "i_axi_dmem_awvalid && o_axi_dmem_awready (AW chosen: pointer at write || !i_axi_dmem_arvalid)"
    },
    {
      "label": "write data done",
      "expression": "i_axi_dmem_wvalid && o_axi_dmem_wready && beat == AxLEN + 1"
    },
    {
      "label": "response done",
      "expression": "o_axi_dmem_bvalid && i_axi_dmem_bready"
    }
  ]
}
```

*Figure 10-5. FSM mem: AXI4 subordinate of m_rvdbg_dm_mem. Source: `figures/fsm_mem/rvdbg_fsm_mem.drawio` (draw.io, VLSIT library, generated by `vlsit_fsm_diagram.py`).*
<!-- /FSM-DIAGRAM:FSM mem -->

### 10.2 Operations

**DMI register implementation profile.** The DMI registers and their fields are defined by REF-001 §3.14. Only the implementation choices are listed here, so that nothing of the standard is restated (DEC-001).

| DMI register (address) | REF-001 | Implemented | Constant or implementation-defined values |
|---|---|---|---|
| `data0` to `data3` (0x04 to 0x07) | §3.14.14 | `data0` to `data`(`LPARA_DATACOUNT` − 1) | Others read 0 |
| `dmcontrol` (0x10) | §3.14.2 | All fields except `setkeepalive`, `clrkeepalive`, `hartselhi`, `ackunavail` | `hartselhi` = 0; keepalive bits ignored; `ackunavail` ignored because `stickyunavail` = 0 |
| `dmstatus` (0x11) | §3.14.1 | All fields | `version` = 3, `confstrptrvalid` = 0, `hasresethaltreq` = 1, `impebreak` = 1, `stickyunavail` = 0 |
| `hartinfo` (0x12) | §3.14.3 | All fields | Section 9 |
| `haltsum1` (0x13) | §3.14.19 | Not implemented | Reads 0 (32 harts or fewer) |
| `hawindowsel` (0x14) | §3.14.4 | Yes | Only window 0 exists; the field is 0 |
| `hawindow` (0x15) | §3.14.5 | Yes | Bits at and above `PARA_HART_NUM` are 0 |
| `abstractcs` (0x16) | §3.14.6 | All fields | `progbufsize` = `PARA_PROGBUF_SIZE`, `datacount` = `LPARA_DATACOUNT`, `relaxedpriv` = 0 |
| `command` (0x17) | §3.14.7 | Yes | Section 10.2 OP-009 to OP-012 |
| `abstractauto` (0x18) | §3.14.8 | Yes | Bits beyond `PARA_PROGBUF_SIZE` and `LPARA_DATACOUNT` are 0 |
| `confstrptr0` to `confstrptr3` (0x19 to 0x1C) | §3.14.9 to §3.14.12 | Not implemented | Read 0 |
| `nextdm` (0x1D) | §3.14.13 | Yes | 0 (single DM) |
| `custom` (0x1F) | §3.14.31 | Not implemented | Reads 0 |
| `progbuf0` to `progbuf15` (0x20 to 0x2F) | §3.14.15 | `PARA_PROGBUF_SIZE` words | Others read 0 |
| `authdata` (0x30) | §3.14.16 | When `PARA_AUTH_EN` = 1 | Reads 0 otherwise |
| `dmcs2` (0x32) | §3.14.17 | When `PARA_HALT_GROUP_NUM` > 0 | `grouptype` 0 and 1 for harts, 0 only for external triggers (`grouptype` = 1 with `hgselect` = 1 is ignored and `group` reads 0); `hgselect` reads 0 when `PARA_EXT_TRIGGER_NUM` = 0 (DEC-034), and a write with `hgselect` = 1 then acts as `hgselect` = 0, also for `hgwrite` of the same write (BUG-036); `group` 0 to `PARA_HALT_GROUP_NUM` (a larger value with `hgwrite` = 1 is ignored); `dmexttrigger` 0 to `PARA_EXT_TRIGGER_NUM` − 1 (another value is ignored); `hgwrite` applies to all selected harts |
| `haltsum2`, `haltsum3` (0x34, 0x35) | §3.14.20, §3.14.21 | Not implemented | Read 0 |
| `sbcs` (0x38) | §3.14.22 | When `PARA_SBA_EN` = 1 | `sbversion` = 1, `sbasize` = `PARA_AXI_ADDR_W`, `sbaccess128` = 0, `sbaccess64` = (`PARA_AXI_DATA_W` = 64), `sbaccess32`/`16`/`8` = 1. `sbaccess` and `sbautoincrement` are taken when an access starts; a write of `sbcs` during the access applies to the next one (BUG-039) |
| `sbaddress0`, `sbaddress1` (0x39, 0x3A) | §3.14.23, §3.14.24 | `sbaddress1` when `PARA_AXI_ADDR_W` > 32 | — |
| `sbaddress2`, `sbaddress3` (0x3B, 0x37) | §3.14.25, §3.14.26 | Not implemented | Read 0 |
| `sbdata0`, `sbdata1` (0x3C, 0x3D) | §3.14.27, §3.14.28 | `sbdata1` when `PARA_AXI_DATA_W` = 64 | — |
| `sbdata2`, `sbdata3` (0x3E, 0x3F) | §3.14.29, §3.14.30 | Not implemented | Read 0 |
| `haltsum0` (0x40) | §3.14.18 | Yes | Bit i = halted state of hart i, registered (DEC-017); reads 0 when `hartsel[19:5]` ≠ 0 |
| `custom0` (0x70) | §3.14.32 | Yes (vendor) | Abstract-command timeout, 32-bit read and write, reset 0xFFFF_FFFF, 0 disables (DEC-007) |
| `custom1` (0x71) | §3.14.32 | Yes (vendor) | SBA timeout, same format (DEC-007) |
| Any other address | — | No | Reads 0, write ignored |

While the gate is closed, every register reads 0 and ignores writes except `dmstatus` and `dmcontrol.dmactive`; while the gate is open and `authenticated` = 0, `authdata` also responds (REF-001 §3.12, REQ-SEC-001). `custom0` and `custom1` follow that rule too.

| Operation ID | Inputs / preconditions | Processing semantics | Result / completion | Latency / ordering |
|---|---|---|---|---|
| OP-001 TAP scan | TCK running | IR and DR scans per REF-006 §5, §6, §8 | IDCODE, BYPASS, `dtmcs`, `dmi` shifted | One TCK per bit |
| OP-002 DMI access | `dmi` scan with op 1 or 2, DTM idle | Request crosses CDC-001, executes in `u_dm_ctrl`, response crosses CDC-002 | Read data and op 0 at the next Capture-DR | 2 CLK-DM cycles for the crossing, 1 to execute and launch the response, 3 TCK edges back (section 10.3) |
| OP-003 Activate and deactivate DM | Write `dmactive` | 1: DM leaves soft reset; 0: RST-SOFT-DM | `dmactive` reads the written value in the next access; `conn` or `disc` event | 1 CLK-DM cycle |
| OP-004 Halt | `haltreq` = 1, gate = 1, hart exists and is available; `busy` = 0 (REQ-FUNC-016) | `o_ctrl_hart_debug_req[i]` = 1 from the next cycle; the hart writes HALTED | `halted[i]` = 1, `allhalted` | Hart dependent; DM side 1 cycle |
| OP-005 Resume | `resumereq` = 1, `haltreq` = 0, hart halted; `busy` = 0 (REQ-FUNC-016) | `resumeack[i]` = 0 and `flag_resume[i]` = 1; the hart writes RESUMING | `resumeack[i]` = 1, `halted[i]` = 0 | Hart dependent |
| OP-006 Hart reset | `hartreset` = 1 | `o_ctrl_hart_rst_req[i]` = 1 for each selected hart | Hart reset; `havereset` set while `i_sts_hart_in_rst` = 1 | Reset controller dependent |
| OP-007 System reset | `ndmreset` = 1 | `o_ctrl_ndmreset` = 1; `ndmresetpending` follows `i_sts_ndmreset_pending` | Harts reset; DM kept | Reset controller dependent |
| OP-008 Halt on reset and `havereset` | `setresethaltreq`, `clrresethaltreq`, `ackhavereset`; `busy` = 0 (REQ-FUNC-016) | `resethaltreq[i]` set or cleared per selected hart; while hart i is in reset with `resethaltreq[i]` = 1, `o_ctrl_hart_debug_req[i]` = 1 until it halts; `ackhavereset` clears `havereset` | Hart halts at its first instruction | 1 cycle |
| OP-009 Access Register | `cmdtype` 0; hart halted; checks of REQ-FUNC-013 | Instruction words generated (load or store between the register and DATA, or CSR read/write through `s0`), GO flag, hart execution | Register value in `data0` and `data1` (read) or written to the register (write) | About 20 to 40 hart cycles plus 2 AXI round trips (hart dependent) |
| OP-010 Post-execution | `postexec` = 1 | WHERETO or the last abstract word jumps to PROGBUF; IMPEBREAK ends it | Program buffer executed after the transfer | Plus the program buffer length |
| OP-011 Auto-execute | `abstractauto` bit set for the accessed `data` or `progbuf` word; `cmderr` = 0 | The last `command` is executed again after the DMI access | As OP-009 | GO 2 cycles after the request word (1 cycle later than a `command` write) |
| OP-012 Access Memory | `PARA_ABS_MEM_EN` = 1; `cmdtype` 2 | Words generated: load or store between the address in `data1` (RV32) or `data2`/`data3` (RV64) and `data0`/`data1`, then `aampostincrement` | Memory read or written by the hart | As OP-009 |
| OP-013 SBA read | `PARA_SBA_EN` = 1; `sbreadonaddr` with a write of `sbaddress0`, or `sbreadondata` with a read of `sbdata0` | Section 6.3 IF-003 | `sbdata0`/`sbdata1` updated, `sbbusy` = 0 | AXI latency plus 2 cycles |
| OP-014 SBA write | `PARA_SBA_EN` = 1; write of `sbdata0` (and `sbdata1` before it for 64-bit) | Section 6.3 IF-003 | Write performed, `sbbusy` = 0 | AXI latency plus 2 cycles |
| OP-015 Halt group and external trigger | `PARA_HALT_GROUP_NUM` > 0; `dmcs2` written with `hgwrite` = 1 | A HALTED write of a running hart of group g, or a synchronized rising edge of an input trigger of group g, requests a halt of every running hart of group g and pulses every output trigger of group g. A resume of a hart in resume group g resumes every halted hart of group g | Group halted or resumed | Halt request within 3 CLK-DM cycles of the event |
| OP-016 Authentication | `PARA_AUTH_EN` = 1; gate = 1 | `authdata` writes and reads go to the engine port | `authenticated` follows the decoded `i_auth_ok` | 1 cycle per access |
| OP-017 Software lock | APB write of `rvdbg_lock.lock_set` = 1 | Lock latch set; gate closed | Debug disabled until RST-DM | Lock set 1 and gate closed 2 CLK-DM cycles after the cycle in which `o_apb_pready` = 1 |
| OP-018 Hart debug memory access | Hart AXI4 access to the window | Section 9 and IF-002 | Data, or HALTED/GOING/RESUMING/EXCEPTION events | Events and data-word writes take effect 2 cycles after the W handshake (DEC-027); the first R beat (RVALID) is valid in the second cycle after the AR handshake (WF-019) |
| OP-019 APB CSR access | APB4 transfer | Generated CSR (section 11) | Status, lock, interrupts | 1 wait state |
| OP-020 Timeout | `custom0` or `custom1` not 0 | `custom0`: counter loaded at command acceptance, decremented each busy cycle, error when it reaches 1. `custom1`: counter loaded at the transaction start, decremented each transaction cycle, error in the cycle after it reaches 0 (registered zero flag, DEC-031); a response in that cycle wins. | `cmderr` = 3 or `sberror` = 1 | Command: `busy` lasts exactly `custom0` cycles. SBA: the timeout fires in transaction cycle `custom1` + 1. |

**Hart index from the bus.** The hart writes its index into HALTED, GOING, RESUMING or EXCEPTION. These write events change hart state only when the index is valid (section 9):

| Event | Effect in `u_dm_ctrl` |
|---|---|
| HALTED with index i | `halted[i]` = 1. If the command FSM is in `ENUM_ST_CMD_EXEC` and i is the command hart, the command completes. If hart i was running before this write and is in halt group g > 0, the group halt of OP-015 starts (the HALTED write that ends an abstract command does not fire the group). |
| GOING with index i | `flag_go[i]` = 0; if the command FSM is in `ENUM_ST_CMD_GO` and i is the command hart, it moves to `ENUM_ST_CMD_EXEC` |
| RESUMING with index i | `halted[i]` = 0, `resumeack[i]` = 1, `flag_resume[i]` = 0 |
| EXCEPTION with index i | Command ends with `cmderr` = 3 when i is the command hart |

**Simultaneous requests.**

- When one DMI write sets both `haltreq` = 1 and `resumereq` = 1, the resume is ignored (REQ-FUNC-003).
- When a HALTED write and a group halt request for the same hart occur in the same cycle, the hart is halted and the request is dropped.
- When the gate closes during a command, the command ends with `cmderr` = 3 and every halted hart gets its RESUME flag (REQ-SEC-002).

### 10.3 Cycle-level behavior

**Waveform plan (rule R-024).** The user chose option C, the 25 proposed waveforms plus 5 corner cases, on 2026-12-12. All sources are in `figures/`.

| Waveform ID | Function / operation | Scenario (success / error / corner) | Signals shown | Figure | Confirmed by user |
|---|---|---|---|---|---|
| WF-001 | OP-001 TAP reset and IDCODE scan | Success: TRST, then a 32-bit IDCODE shift | `i_clk_tck`, `i_rst_n_tck`, `i_jtag_tms`, TAP state, `o_jtag_tdo_oe`, `o_jtag_tdo` | [WF-001](figures/wf_001_tap_idcode.svg) | 2026-12-12 |
| WF-002 | OP-002 DMI write across the CDC | Success | TAP state, DTM state, request toggle, synchronized toggle, `o_data` sequence bit, DM register write, response toggle | [WF-002](figures/wf_002_dmi_write.svg) | 2026-12-12 |
| WF-003 | OP-002 DMI read across the CDC | Success | As WF-002 plus response data at Capture-DR | [WF-003](figures/wf_003_dmi_read.svg) | 2026-12-12 |
| WF-004 | OP-002 DMI busy and `dmireset` | Error: scan too early, sticky busy, clear | TAP state, DTM state, `dmistat`, scanned op | [WF-004](figures/wf_004_dmi_busy.svg) | 2026-12-12 |
| WF-005 | OP-004 Halt | Success | `haltreq`, `o_ctrl_hart_debug_req`, AXI write of HALTED, `halted`, `allhalted` | [WF-005](figures/wf_005_halt.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-006 | OP-005 Resume | Success | `resumereq`, RESUME flag, flag read, RESUMING write, `resumeack`, `halted` | [WF-006](figures/wf_006_resume.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-007 | OP-009 Access Register read of a GPR | Success | `command` write, `busy`, GO flag, GOING, data write by the hart, HALTED, `data0` | [WF-007](figures/wf_007_abs_read.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-008 | OP-009 exception | Error: `cmderr` = 3 | GOING, EXCEPTION write, `busy`, `cmderr` | [WF-008](figures/wf_008_abs_exception.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-009 | OP-009 rejected and busy commands | Error: `cmderr` = 2 (unsupported `aarsize`), then `cmderr` = 1 (write of `data0` while busy) | DMI request, `busy`, `cmderr`, command FSM | [WF-009](figures/wf_009_cmderr.svg) | 2026-12-12 |
| WF-010 | OP-010 and OP-011 post-execution and auto-execute | Success | `command` with `postexec`, WHERETO target, program buffer fetch, `abstractauto` trigger | [WF-010](figures/wf_010_postexec_auto.svg) | 2026-12-12 |
| WF-011 | OP-013 SBA read | Success | `sbaddress0` write, AR, R, `sbdata0`, `sbbusy` | [WF-011](figures/wf_011_sba_read.svg) | 2026-12-12 |
| WF-012 | OP-014 SBA writes with auto-increment back to back | Success, back to back | `sbdata0` writes, AW, W, B, `sbaddress0`, `sbbusy` | [WF-012](figures/wf_012_sba_write_inc.svg) | 2026-12-12 |
| WF-013 | OP-013 SBA AXI error | Error: DECERR | AR, R with DECERR, `sberror`, `rvdbg_irq_raw.sberr`, `o_int_rvdbg` | [WF-013](figures/wf_013_sba_axi_err.svg) | 2026-12-12 |
| WF-014 | OP-020 SBA timeout and drain | Error: timeout | AR, counter, `sberror`, late R, `sbbusy` | [WF-014](figures/wf_014_sba_timeout.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-015 | OP-020 abstract-command timeout | Error: timeout | Command FSM, counter, `cmderr`, `busy` | [WF-015](figures/wf_015_cmd_timeout.svg) | 2026-12-12 |
| WF-016 | OP-007 and OP-008 `ndmreset` with halt on reset | Success | `ndmreset`, `o_ctrl_ndmreset`, `i_sts_ndmreset_pending`, `i_sts_hart_in_rst`, `havereset`, `o_ctrl_hart_debug_req`, HALTED | [WF-016](figures/wf_016_ndmreset_haltreset.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-017 | OP-006 hart reset | Success | `hartreset`, `o_ctrl_hart_rst_req`, `i_sts_hart_in_rst`, `havereset`, `ackhavereset` | [WF-017](figures/wf_017_hartreset.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-018 | OP-015 halt group and external trigger | Success | HALTED of hart 0, `o_ctrl_hart_debug_req[1]`, `o_ctrl_ext_trigger[0]`, `i_ctrl_ext_trigger[1]` | [WF-018](figures/wf_018_halt_group.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-019 | OP-018 hart fetch with an AXI burst | Success: INCR burst of 4 beats | AR, R beats, `rlast`, FSM `mem` | [WF-019](figures/wf_019_dmem_burst.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-020 | OP-018 write to ROM or an unmapped offset | Error case without error response: ignored, OKAY | AW, W, B, memory content unchanged | [WF-020](figures/wf_020_dmem_ignored.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-021 | OP-016 authentication | Success after one failure | `authdata` write, `o_auth_wr_valid`, `i_auth_fail`, `i_auth_ok`, `authenticated`, `rvdbg_auth_cnt.fail_cnt` | [WF-021](figures/wf_021_auth.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-022 | OP-017 debug disable and software lock | Error for the debugger: access refused, forced resume | `i_ctrl_debug_en`, `lock_set`, gate, `authenticated`, RESUME flag, `o_ctrl_hart_debug_req` | [WF-022](figures/wf_022_lock.svg) | 2026-12-12 |
| WF-023 | OP-019 APB CSR access and interrupt | Success | APB read and write, `rvdbg_irq_raw.conn`, `o_int_rvdbg`, write-1-to-clear | [WF-023](figures/wf_023_apb_irq.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-024 | OP-019 APB error | Error: partial strobe | APB write with `i_apb_pstrb` = 0x3, `o_apb_pslverr` | [WF-024](figures/wf_024_apb_slverr.svg) | 2026-12-12 |
| WF-025 | OP-002 `dtmhardreset` with a response in flight | Corner: reset while waiting | DTM state, request toggle, response toggle, discarded response | [WF-025](figures/wf_025_dtmhardreset.svg) | 2026-12-12 |
| WF-026 | OP-004 and OP-005 `haltreq` and `resumereq` in the same write | Corner | DMI write, `o_ctrl_hart_debug_req`, RESUME flag not set | [WF-026](figures/wf_026_halt_resume_same.svg) | 2026-12-12 |
| WF-027 | OP-004 halt of several harts with the hart array mask | Corner | `hasel`, `hawindow`, `o_ctrl_hart_debug_req[3:0]`, `anyhalted`, `allhalted` | [WF-027](figures/wf_027_hart_array.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-028 | OP-013 SBA 8-bit read at an odd address | Corner: byte lanes | `sbaddress0` = 0x...03, `o_axi_sba_arsize`, R lane 3, `sbdata0` | [WF-028](figures/wf_028_sba_byte.svg) | 2026-12-12 |
| WF-029 | OP-011 auto-execute on consecutive `data0` writes | Corner: back to back | DMI writes of `data0`, `busy`, command restarts | [WF-029](figures/wf_029_autoexec_data.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-030 | OP-003 `dmactive` = 0 during a command | Corner: soft reset while busy | Command FSM, `dmactive`, GO flag, `busy`, AXI read in flight completing | [WF-030](figures/wf_030_dmactive_abort.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12) |
| WF-031 | OP-012 Access Memory word read (`PARA_ABS_MEM_EN` = 1) | Success, with `aampostincrement` | `command` write, `busy`, GO flag, hart AXI fetch of the generated load, `data0`, `data2` address increment | [WF-031](figures/wf_031_abs_mem.svg) | Redrawn 2026-12-15 from RTL and simulation; re-confirmation by the designer pending (first confirmed 2026-12-12; added: OP-012 is enabled only by a parameter) |

#### 10.3.1 Waveforms

**WF-001.** TRST* low, then TMS 0-1-0-0 reaches Shift-DR; IDCODE shifts LSB first on falling TCK edges; | = 28 shift cycles omitted.

![WF-001 TAP reset and IDCODE scan (OP-001)](figures/wf_001_tap_idcode.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_tck",
   "wave": "ppppppp|pppp"
  },
  {
   "name": "i_rst_n_tck",
   "wave": "01.....|...."
  },
  {
   "name": "i_jtag_tms",
   "wave": "1010...|1.0."
  },
  {
   "name": "TAP state",
   "wave": "=.====.|.===",
   "data": [
    "TLR",
    "RTI",
    "SelDR",
    "CapDR",
    "ShiftDR",
    "Exit1",
    "Upd",
    "RTI"
   ]
  },
  {
   "name": "IR",
   "wave": "=......|....",
   "data": [
    "IDCODE"
   ]
  },
  {
   "name": "o_jtag_tdo_oe",
   "wave": "0....1.|.0..",
   "phase": 0.5
  },
  {
   "name": "o_jtag_tdo",
   "wave": "z....10|.z..",
   "phase": 0.5
  }
 ],
 "head": {
  "text": "WF-001 TAP reset and IDCODE scan (OP-001)"
 },
 "foot": {
  "text": "TRST* low, then TMS 0-1-0-0 reaches Shift-DR; IDCODE shifts LSB first on falling TCK edges; | = 28 shift cycles omitted."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-6. WF-001 TAP reset and IDCODE scan (OP-001). Source: `figures/wf_001_tap_idcode.json` (WaveJSON).*

**WF-002.** Ratio drawn 8:1 (CFG-BASE 16:1). Update-DR falling edge latches the request; DM writes dmcontrol at DM edge 4; DTM idle before Capture-DR.

![WF-002 DMI write across the clock crossing (OP-002)](figures/wf_002_dmi_write.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_tck",
   "wave": "ppppppp",
   "period": 8
  },
  {
   "name": "TAP state",
   "wave": "===.===",
   "data": [
    "Exit1-DR",
    "Update-DR",
    "Run-Test/Idle",
    "Select-DR",
    "Capture-DR",
    "Shift-DR"
   ],
   "period": 8
  },
  {
   "name": "FSM dmi",
   "wave": "=...........=...........................=...............",
   "data": [
    "IDLE",
    "WAIT",
    "IDLE"
   ]
  },
  {
   "name": "req toggle (TCK)",
   "wave": "0...............1......................................."
  },
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppppppppppppppppppppppppppppppppppppppppppp"
  },
  {
   "name": "req toggle sync",
   "wave": "0.................1....................................."
  },
  {
   "name": "req o_data seq",
   "wave": "=..................=....................................",
   "data": [
    "0",
    "1"
   ]
  },
  {
   "name": "DM register access",
   "wave": "0...................10.................................."
  },
  {
   "name": "resp toggle (DM)",
   "wave": "0....................1.................................."
  },
  {
   "name": "resp seq (TCK)",
   "wave": "=.......................................=...............",
   "data": [
    "0",
    "1"
   ]
  },
  {
   "name": "dmi DR captured",
   "wave": "x...............................................=.......",
   "data": [
    "op 0"
   ]
  }
 ],
 "head": {
  "text": "WF-002 DMI write across the clock crossing (OP-002)"
 },
 "foot": {
  "text": "Ratio drawn 8:1 (CFG-BASE 16:1). Update-DR falling edge latches the request; DM writes dmcontrol at DM edge 4; DTM idle before Capture-DR."
 }
}
```

*Figure 10-7. WF-002 DMI write across the clock crossing (OP-002). Source: `figures/wf_002_dmi_write.json` (WaveJSON).*

**WF-003.** As WF-002; the DM registers the read data with the response; the next Capture-DR of dmi loads data and op 0.

![WF-003 DMI read across the clock crossing (OP-002)](figures/wf_003_dmi_read.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_tck",
   "wave": "ppppppp",
   "period": 8
  },
  {
   "name": "TAP state",
   "wave": "===.===",
   "data": [
    "Exit1-DR",
    "Update-DR",
    "Run-Test/Idle",
    "Select-DR",
    "Capture-DR",
    "Shift-DR"
   ],
   "period": 8
  },
  {
   "name": "FSM dmi",
   "wave": "=...........=...........................=...............",
   "data": [
    "IDLE",
    "WAIT",
    "IDLE"
   ]
  },
  {
   "name": "req toggle (TCK)",
   "wave": "0...............1......................................."
  },
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppppppppppppppppppppppppppppppppppppppppppp"
  },
  {
   "name": "req toggle sync",
   "wave": "0.................1....................................."
  },
  {
   "name": "req o_data seq",
   "wave": "=..................=....................................",
   "data": [
    "0",
    "1"
   ]
  },
  {
   "name": "DM register access",
   "wave": "0...................10.................................."
  },
  {
   "name": "resp toggle (DM)",
   "wave": "0....................1.................................."
  },
  {
   "name": "resp seq (TCK)",
   "wave": "=.......................................=...............",
   "data": [
    "0",
    "1"
   ]
  },
  {
   "name": "resp data (TCK)",
   "wave": "x.......................................=...............",
   "data": [
    "dmstatus"
   ]
  },
  {
   "name": "dmi DR captured",
   "wave": "x...............................................=.......",
   "data": [
    "data, op 0"
   ]
  }
 ],
 "head": {
  "text": "WF-003 DMI read across the clock crossing (OP-002)"
 },
 "foot": {
  "text": "As WF-002; the DM registers the read data with the response; the next Capture-DR of dmi loads data and op 0."
 }
}
```

*Figure 10-8. WF-003 DMI read across the clock crossing (OP-002). Source: `figures/wf_003_dmi_read.json` (WaveJSON).*

**WF-004.** The next dmi scan starts before the response: Capture-DR loads op 3, dmistat stays 3 and later scans are ignored until dtmcs.dmireset = 1.

![WF-004 DMI busy and dmireset (OP-002, ERR-001)](figures/wf_004_dmi_busy.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_tck",
   "wave": "pppppppp|ppp"
  },
  {
   "name": "TAP state",
   "wave": "=======.|==.",
   "data": [
    "Upd-DR",
    "SelDR",
    "CapDR",
    "ShiftDR",
    "Exit1",
    "Upd-DR",
    "RTI",
    "Upd-DR",
    "RTI"
   ]
  },
  {
   "name": "IR",
   "wave": "=.......|=..",
   "data": [
    "DMI",
    "DTMCS"
   ]
  },
  {
   "name": "FSM dmi",
   "wave": "==.....=|...",
   "data": [
    "IDLE",
    "WAIT",
    "IDLE"
   ]
  },
  {
   "name": "captured op",
   "wave": "x..=....|...",
   "data": [
    "3 (busy)"
   ]
  },
  {
   "name": "dmistat",
   "wave": "=.....=.|.=.",
   "data": [
    "0",
    "3",
    "0"
   ]
  },
  {
   "name": "scan accepted",
   "wave": "010.....|...",
   "phase": -0.5
  }
 ],
 "head": {
  "text": "WF-004 DMI busy and dmireset (OP-002, ERR-001)"
 },
 "foot": {
  "text": "The next dmi scan starts before the response: Capture-DR loads op 3 (busy); its Update-DR with op 1 or 2 sets the sticky dmistat = 3 (DEC-023) and is ignored; later scans are ignored until dtmcs.dmireset = 1."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-9. WF-004 DMI busy and dmireset (OP-002, ERR-001). Source: `figures/wf_004_dmi_busy.json` (WaveJSON).*

**WF-005.** haltreq raises the debug request 1 cycle later; the hart writes its index to HALTED (0x100); `halted` is set 2 cycles after the W handshake (event registered in `u_dm_mem`, then the hart state in `u_dm_ctrl`, DEC-027) and `allhalted` 1 cycle later (registered summary, DP-002); | = hart entry time. Redrawn from simulation 2026-12-15 (TBD-006).

![WF-005 Halt of hart 0 (OP-004)](figures/wf_005_halt.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppp|ppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=....|.......",
   "data": [
    "wr dmcontrol haltreq=1"
   ]
  },
  {
   "name": "o_ctrl_hart_debug_req[0]",
   "wave": "0..1..|....0.."
  },
  {
   "name": "i_axi_dmem_awvalid",
   "wave": "0.....|.10...."
  },
  {
   "name": "i_axi_dmem_awaddr",
   "wave": "x.....|.=x....",
   "data": [
    "0x100"
   ]
  },
  {
   "name": "i_axi_dmem_wvalid",
   "wave": "0.....|.1.0..."
  },
  {
   "name": "o_axi_dmem_wready",
   "wave": "0.....|..10..."
  },
  {
   "name": "i_axi_dmem_wdata",
   "wave": "x.....|.=.x...",
   "data": [
    "0x0"
   ]
  },
  {
   "name": "o_axi_dmem_bvalid",
   "wave": "0.....|...10.."
  },
  {
   "name": "halted[0]",
   "wave": "0.....|....1.."
  },
  {
   "name": "allhalted",
   "wave": "0.....|.....1."
  }
 ],
 "head": {
  "text": "WF-005 Halt of hart 0 (OP-004)"
 },
 "foot": {
  "text": "haltreq raises the debug request 1 cycle later; the hart writes its index to HALTED (0x100); halted is set 2 cycles after the W handshake (DEC-027), allhalted 1 cycle later; | = hart entry time."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-10. WF-005 Halt of hart 0 (OP-004). Source: `figures/wf_005_halt.json` (WaveJSON).*

**WF-006.** resumereq clears resumeack and sets the RESUME flag; the hart reads FLAGS (0x400) and writes RESUMING (0x108) before dret; `halted` falls and `resumeack` rises 2 cycles after the W handshake (DEC-027), `allresumeack` 1 cycle later. Redrawn from simulation 2026-12-15 (TBD-006).

![WF-006 Resume of hart 0 (OP-005)](figures/wf_006_resume.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppp|pppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=..|..........",
   "data": [
    "wr dmcontrol resumereq=1"
   ]
  },
  {
   "name": "flag_resume[0]",
   "wave": "0.1.|........0."
  },
  {
   "name": "resumeack[0]",
   "wave": "1.0.|........1."
  },
  {
   "name": "i_axi_dmem_araddr",
   "wave": "x...|.=x.......",
   "data": [
    "0x400"
   ]
  },
  {
   "name": "o_axi_dmem_rdata",
   "wave": "x...|..=x......",
   "data": [
    "0x2"
   ]
  },
  {
   "name": "i_axi_dmem_awaddr",
   "wave": "x...|.....=x...",
   "data": [
    "0x108"
   ]
  },
  {
   "name": "W beat",
   "wave": "0...|......10.."
  },
  {
   "name": "halted[0]",
   "wave": "1...|........0."
  },
  {
   "name": "allresumeack",
   "wave": "1.0.|.........1"
  }
 ],
 "head": {
  "text": "WF-006 Resume of hart 0 (OP-005)"
 },
 "foot": {
  "text": "resumereq clears resumeack and sets the RESUME flag; the hart reads FLAGS (0x400) and writes RESUMING (0x108); halted falls and resumeack rises 2 cycles after the W handshake (DEC-027)."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-11. WF-006 Resume of hart 0 (OP-005). Source: `figures/wf_006_resume.json` (WaveJSON).*

**WF-007.** command sets GO; the hart writes GOING (0x104), runs WHERETO and the abstract words, stores the GPR to DATA (0x3C0), then writes HALTED. GOING, the DATA write and HALTED take effect 2 cycles after their W handshake (DEC-027).

![WF-007 Access Register read of a GPR (OP-009)](figures/wf_007_abs_read.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=..................",
   "data": [
    "wr command"
   ]
  },
  {
   "name": "FSM cmd",
   "wave": "=.=......=........=.",
   "data": [
    "IDLE",
    "GO",
    "EXEC",
    "IDLE"
   ]
  },
  {
   "name": "busy",
   "wave": "0.1...............0."
  },
  {
   "name": "flag_go[0]",
   "wave": "0.1......0.........."
  },
  {
   "name": "dmem AR addr",
   "wave": "x...=x...==x........",
   "data": [
    "0x400",
    "0x300",
    "0x320"
   ]
  },
  {
   "name": "dmem AW addr",
   "wave": "x.....=x....=x.=x...",
   "data": [
    "0x104",
    "0x3C0",
    "0x100"
   ]
  },
  {
   "name": "dmem W data",
   "wave": "x......=x....=x.=x..",
   "data": [
    "0x0",
    "GPR value",
    "0x0"
   ]
  },
  {
   "name": "data0",
   "wave": "=..............=....",
   "data": [
    "old",
    "GPR value"
   ]
  }
 ],
 "head": {
  "text": "WF-007 Access Register read of a GPR (OP-009)"
 },
 "foot": {
  "text": "command sets GO; the hart writes GOING (0x104), runs WHERETO and the abstract words, stores the GPR to DATA (0x3C0), then writes HALTED. GOING, the DATA write and HALTED take effect 2 cycles after their W handshake (DEC-027)."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-12. WF-007 Access Register read of a GPR (OP-009). Source: `figures/wf_007_abs_read.json` (WaveJSON).*

**WF-008.** The load faults; the hart enters 0x808 and writes EXCEPTION (0x10C): 2 cycles after its W handshake cmderr = 3 and busy = 0 (DEC-027); the later HALTED write has no command effect.

![WF-008 Exception during an abstract command (OP-009, ERR-004)](figures/wf_008_abs_exception.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppp"
  },
  {
   "name": "FSM cmd",
   "wave": "=...=.....=...",
   "data": [
    "GO",
    "EXEC",
    "IDLE"
   ]
  },
  {
   "name": "busy",
   "wave": "1.........0..."
  },
  {
   "name": "dmem AW addr",
   "wave": "x=x....=x..=x.",
   "data": [
    "0x104",
    "0x10C",
    "0x100"
   ]
  },
  {
   "name": "W beat",
   "wave": "0.10....10..10"
  },
  {
   "name": "cmderr",
   "wave": "=.........=...",
   "data": [
    "0",
    "3"
   ]
  },
  {
   "name": "halted[0]",
   "wave": "1............."
  }
 ],
 "head": {
  "text": "WF-008 Exception during an abstract command (OP-009, ERR-004)"
 },
 "foot": {
  "text": "The load faults; the hart enters 0x808 and writes EXCEPTION (0x10C): 2 cycles after its W handshake cmderr = 3 and busy = 0 (DEC-027); the later HALTED write has no command effect."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-13. WF-008 Exception during an abstract command (OP-009, ERR-004). Source: `figures/wf_008_abs_exception.json` (WaveJSON).*

**WF-009.** aarsize = 4 is not supported: cmderr = 2, no hart activity. After the clear, a data0 write while busy sets cmderr = 1 and is ignored.

![WF-009 Rejected command and access while busy (OP-009, ERR-002, ERR-003)](figures/wf_009_cmderr.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "ppppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=.=.=..=....",
   "data": [
    "wr command aarsize=4",
    "wr abstractcs cmderr=7",
    "wr command",
    "wr data0"
   ]
  },
  {
   "name": "FSM cmd",
   "wave": "=.....=......",
   "data": [
    "IDLE",
    "GO"
   ]
  },
  {
   "name": "busy",
   "wave": "0.....1......"
  },
  {
   "name": "cmderr",
   "wave": "=.=.=....=...",
   "data": [
    "0",
    "2",
    "0",
    "1"
   ]
  },
  {
   "name": "data0",
   "wave": "=............",
   "data": [
    "A"
   ]
  }
 ],
 "head": {
  "text": "WF-009 Rejected command and access while busy (OP-009, ERR-002, ERR-003)"
 },
 "foot": {
  "text": "aarsize = 4 is not supported: cmderr = 2, no hart activity. After the clear, a data0 write while busy sets cmderr = 1 and is ignored."
 },
 "config": {
  "hscale": 3
 }
}
```

*Figure 10-14. WF-009 Rejected command and access while busy (OP-009, ERR-002, ERR-003). Source: `figures/wf_009_cmderr.json` (WaveJSON).*

**WF-010.** With postexec the hart runs the program buffer after the transfer and stops at IMPEBREAK; a data0 read with autoexecdata = 1 reruns the command.

![WF-010 Post-execution and auto-execute (OP-010, OP-011)](figures/wf_010_postexec_auto.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=............=.....",
   "data": [
    "wr command postexec=1",
    "rd data0"
   ]
  },
  {
   "name": "FSM cmd",
   "wave": "=.=.=.......=...=...",
   "data": [
    "IDLE",
    "GO",
    "EXEC",
    "IDLE",
    "GO"
   ]
  },
  {
   "name": "busy",
   "wave": "0.1.........0...1..."
  },
  {
   "name": "dmem AR addr",
   "wave": "x....======x........",
   "data": [
    "0x300",
    "0x320",
    "0x324",
    "0x340",
    "0x344",
    "0x348"
   ]
  },
  {
   "name": "fetched word",
   "wave": "x.....==.===x.......",
   "data": [
    "WHERETO",
    "ABSCMD",
    "PROGBUF0",
    "PROGBUF1",
    "IMPEBREAK"
   ]
  },
  {
   "name": "abstractauto.data0",
   "wave": "1..................."
  }
 ],
 "head": {
  "text": "WF-010 Post-execution and auto-execute (OP-010, OP-011)"
 },
 "foot": {
  "text": "With postexec the hart runs the program buffer after the transfer and stops at IMPEBREAK; a data0 read with autoexecdata = 1 reruns the command."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-15. WF-010 Post-execution and auto-execute (OP-010, OP-011). Source: `figures/wf_010_postexec_auto.json` (WaveJSON).*

**WF-011.** The sbaddress0 write starts the read; one AXI4 single beat (ARLEN 0, ARSIZE from sbaccess); sbdata0 loads R data; sbaddress0 auto-increments.

![WF-011 SBA read with sbreadonaddr (OP-013)](figures/wf_011_sba_read.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=..........",
   "data": [
    "wr sbaddress0"
   ]
  },
  {
   "name": "FSM sba",
   "wave": "=.=.=..=....",
   "data": [
    "IDLE",
    "RD_ADDR",
    "RD_DATA",
    "IDLE"
   ]
  },
  {
   "name": "sbbusy",
   "wave": "0.1....0...."
  },
  {
   "name": "o_axi_sba_arvalid",
   "wave": "0.1.0......."
  },
  {
   "name": "o_axi_sba_araddr",
   "wave": "x.=.x.......",
   "data": [
    "0x8000_0000"
   ]
  },
  {
   "name": "i_axi_sba_arready",
   "wave": "0..10......."
  },
  {
   "name": "o_axi_sba_rready",
   "wave": "0...1..0...."
  },
  {
   "name": "i_axi_sba_rvalid",
   "wave": "0.....10...."
  },
  {
   "name": "i_axi_sba_rdata",
   "wave": "x.....=x....",
   "data": [
    "D0"
   ]
  },
  {
   "name": "sbdata0",
   "wave": "=......=....",
   "data": [
    "old",
    "D0"
   ]
  },
  {
   "name": "sbaddress0",
   "wave": "=......=....",
   "data": [
    "0x8000_0000",
    "0x8000_0004"
   ]
  }
 ],
 "head": {
  "text": "WF-011 SBA read with sbreadonaddr (OP-013)"
 },
 "foot": {
  "text": "The sbaddress0 write starts the read; one AXI4 single beat (ARLEN 0, ARSIZE from sbaccess); sbdata0 loads R data; sbaddress0 auto-increments."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-16. WF-011 SBA read with sbreadonaddr (OP-013). Source: `figures/wf_011_sba_read.json` (WaveJSON).*

**WF-012.** Each sbdata0 write starts one AXI4 write; AW and W are driven together; the address increments by 4 after B; | = next dmi scan.

![WF-012 SBA writes with auto-increment (OP-014)](figures/wf_012_sba_write_inc.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppp|ppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=......|.=.......",
   "data": [
    "wr sbdata0 W0",
    "wr sbdata0 W1"
   ]
  },
  {
   "name": "FSM sba",
   "wave": "=.=.=.=.|..=.=.=..",
   "data": [
    "IDLE",
    "WR_REQ",
    "WR_RESP",
    "IDLE",
    "WR_REQ",
    "WR_RESP",
    "IDLE"
   ]
  },
  {
   "name": "sbbusy",
   "wave": "0.1...0.|..1...0.."
  },
  {
   "name": "o_axi_sba_awvalid",
   "wave": "0.1.0...|..1.0...."
  },
  {
   "name": "o_axi_sba_awaddr",
   "wave": "x.=.x...|..=.x....",
   "data": [
    "0x1000",
    "0x1004"
   ]
  },
  {
   "name": "o_axi_sba_wvalid",
   "wave": "0.1.0...|..1.0...."
  },
  {
   "name": "o_axi_sba_wdata",
   "wave": "x.=.x...|..=.x....",
   "data": [
    "W0",
    "W1"
   ]
  },
  {
   "name": "AW and W ready",
   "wave": "0..10...|...10...."
  },
  {
   "name": "i_axi_sba_bvalid",
   "wave": "0....10.|.....10.."
  },
  {
   "name": "sbaddress0",
   "wave": "=.....=.|......=..",
   "data": [
    "0x1000",
    "0x1004",
    "0x1008"
   ]
  }
 ],
 "head": {
  "text": "WF-012 SBA writes with auto-increment (OP-014)"
 },
 "foot": {
  "text": "Each sbdata0 write starts one AXI4 write; AW and W are driven together; the address increments by 4 after B; | = next dmi scan."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-17. WF-012 SBA writes with auto-increment (OP-014). Source: `figures/wf_012_sba_write_inc.json` (WaveJSON).*

**WF-013.** RRESP = DECERR sets sberror = 2; the sberr event loads rvdbg_irq_raw.sberr; with irq_en.sberr = 1 the interrupt rises.

![WF-013 SBA read with DECERR (OP-013, ERR-009)](figures/wf_013_sba_axi_err.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppp"
  },
  {
   "name": "FSM sba",
   "wave": "=.=..=......",
   "data": [
    "RD_ADDR",
    "RD_DATA",
    "IDLE"
   ]
  },
  {
   "name": "o_axi_sba_arvalid",
   "wave": "1.0........."
  },
  {
   "name": "i_axi_sba_rvalid",
   "wave": "0...10......"
  },
  {
   "name": "i_axi_sba_rresp",
   "wave": "x...=x......",
   "data": [
    "DECERR"
   ]
  },
  {
   "name": "sberror",
   "wave": "=....=......",
   "data": [
    "0",
    "2"
   ]
  },
  {
   "name": "irq_raw.sberr",
   "wave": "0.....1....."
  },
  {
   "name": "o_int_rvdbg",
   "wave": "0......1...."
  },
  {
   "name": "sbdata0",
   "wave": "=...........",
   "data": [
    "old"
   ]
  }
 ],
 "head": {
  "text": "WF-013 SBA read with DECERR (OP-013, ERR-009)"
 },
 "foot": {
  "text": "RRESP = DECERR sets sberror = 2; the sberr event loads rvdbg_irq_raw.sberr; with irq_en.sberr = 1 the interrupt rises."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-18. WF-013 SBA read with DECERR (OP-013, ERR-009). Source: `figures/wf_013_sba_axi_err.json` (WaveJSON).*

**WF-014.** custom1 = 5 for the figure: the counter loaded with 5 reaches 0 after 5 cycles and sberror = 1 is set 1 cycle later, N + 1 = 6 cycles after the transaction starts; sbbusy stays 1 in DRAIN until the late R beat, whose data is discarded.

![WF-014 SBA timeout and drain (OP-020, ERR-011)](figures/wf_014_sba_timeout.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppp|ppppp"
  },
  {
   "name": "FSM sba",
   "wave": "===....=..|..=..",
   "data": [
    "IDLE",
    "RD_ADDR",
    "RD_DATA",
    "DRAIN",
    "IDLE"
   ]
  },
  {
   "name": "timeout counter",
   "wave": "x======x..|.....",
   "data": [
    "5",
    "4",
    "3",
    "2",
    "1",
    "0"
   ]
  },
  {
   "name": "o_axi_sba_arvalid",
   "wave": "010.......|....."
  },
  {
   "name": "o_axi_sba_rready",
   "wave": "0.1.......|..0.."
  },
  {
   "name": "i_axi_sba_rvalid",
   "wave": "0.........|.10.."
  },
  {
   "name": "sberror",
   "wave": "=......=..|.....",
   "data": [
    "0",
    "1"
   ]
  },
  {
   "name": "sbbusy",
   "wave": "01........|..0.."
  },
  {
   "name": "sbdata0",
   "wave": "=.........|.....",
   "data": [
    "old"
   ]
  }
 ],
 "head": {
  "text": "WF-014 SBA timeout and drain (OP-020, ERR-011)"
 },
 "foot": {
  "text": "custom1 = 5 for the figure: the counter loaded with 5 reaches 0 after 5 cycles and sberror = 1 is set 1 cycle later, N + 1 = 6 cycles after the transaction starts; sbbusy stays 1 in DRAIN until the late R beat, whose data is discarded."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-19. WF-014 SBA timeout and drain (OP-020, ERR-011). Source: `figures/wf_014_sba_timeout.json` (WaveJSON).*

**WF-015.** custom0 = 4 for the figure: the hart never writes GOING; after 4 cycles cmderr = 3, the GO flag is cleared and busy falls.

![WF-015 Abstract-command timeout (OP-020, ERR-006)](figures/wf_015_cmd_timeout.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=..........",
   "data": [
    "wr command"
   ]
  },
  {
   "name": "FSM cmd",
   "wave": "=.=...=.....",
   "data": [
    "IDLE",
    "GO",
    "IDLE"
   ]
  },
  {
   "name": "timeout counter",
   "wave": "x.====x.....",
   "data": [
    "4",
    "3",
    "2",
    "1"
   ]
  },
  {
   "name": "flag_go[0]",
   "wave": "0.1...0....."
  },
  {
   "name": "busy",
   "wave": "0.1...0....."
  },
  {
   "name": "cmderr",
   "wave": "=.....=.....",
   "data": [
    "0",
    "3"
   ]
  }
 ],
 "head": {
  "text": "WF-015 Abstract-command timeout (OP-020, ERR-006)"
 },
 "foot": {
  "text": "custom0 = 4 for the figure: the hart never writes GOING; after 4 cycles cmderr = 3, the GO flag is cleared and busy falls."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-20. WF-015 Abstract-command timeout (OP-020, ERR-006). Source: `figures/wf_015_cmd_timeout.json` (WaveJSON).*

**WF-016.** Inputs are asynchronous and pass a 2-flop synchronizer: ndmresetpending follows 2 cycles after the input, havereset and the halt-on-reset request 3 cycles after it (plus up to 1 cycle for a mid-cycle change). While hart 0 is in reset with resethaltreq, debug_req is held until halted; | = reset time.

![WF-016 ndmreset with halt on reset (OP-007, OP-008)](figures/wf_016_ndmreset_haltreset.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "ppppppppp|pppppp|ppp"
  },
  {
   "name": "DMI request",
   "wave": "x=.=.....|=.....|...",
   "data": [
    "setresethaltreq",
    "ndmreset=1",
    "ndmreset=0"
   ]
  },
  {
   "name": "resethaltreq[0]",
   "wave": "0.1......|......|..."
  },
  {
   "name": "o_ctrl_ndmreset",
   "wave": "0...1....|.0....|..."
  },
  {
   "name": "i_sts_ndmreset_pending",
   "wave": "0....1...|...0..|..."
  },
  {
   "name": "ndmresetpending",
   "wave": "0......1.|.....0|..."
  },
  {
   "name": "i_sts_hart_in_rst[0]",
   "wave": "0....1...|....0.|..."
  },
  {
   "name": "havereset[0]",
   "wave": "0.......1|......|..."
  },
  {
   "name": "o_ctrl_hart_debug_req[0]",
   "wave": "0.......1|......|.0."
  },
  {
   "name": "halted[0]",
   "wave": "0........|......|.1."
  }
 ],
 "head": {
  "text": "WF-016 ndmreset with halt on reset (OP-007, OP-008)"
 },
 "foot": {
  "text": "Inputs are asynchronous and pass a 2-flop synchronizer: ndmresetpending follows 2 cycles after the input, havereset and the halt-on-reset request 3 cycles after it (plus up to 1 cycle for a mid-cycle change). While hart 0 is in reset with resethaltreq, debug_req is held until halted; | = reset time."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-21. WF-016 ndmreset with halt on reset (OP-007, OP-008). Source: `figures/wf_016_ndmreset_haltreset.json` (WaveJSON).*

**WF-017.** hartreset drives the level request of the selected hart; havereset is set while the hart reports reset and cleared by ackhavereset.

![WF-017 Hart reset and ackhavereset (OP-006, OP-008)](figures/wf_017_hartreset.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=.....=....=...",
   "data": [
    "hartreset=1",
    "hartreset=0",
    "ackhavereset=1"
   ]
  },
  {
   "name": "o_ctrl_hart_rst_req[0]",
   "wave": "0.1.....0......."
  },
  {
   "name": "i_sts_hart_in_rst[0]",
   "wave": "0..1.....0......"
  },
  {
   "name": "havereset[0]",
   "wave": "0.....1......0.."
  },
  {
   "name": "allhavereset",
   "wave": "0......1......0."
  }
 ],
 "head": {
  "text": "WF-017 Hart reset and ackhavereset (OP-006, OP-008)"
 },
 "foot": {
  "text": "hartreset drives the level request of the selected hart; havereset is set while the hart reports reset and cleared by ackhavereset."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-22. WF-017 Hart reset and ackhavereset (OP-006, OP-008). Source: `figures/wf_017_hartreset.json` (WaveJSON).*

**WF-018.** Harts 0 and 1 and trigger 0 are in halt group 1. The HALTED event of hart 0 (t0) raises hart 1 request and trigger out 0 at t0 + 2.

![WF-018 Halt group 1 and external trigger (OP-015)](figures/wf_018_halt_group.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "ppppppp|pppp"
  },
  {
   "name": "HALTED event hart 0",
   "wave": "0.10...|...."
  },
  {
   "name": "halted[0]",
   "wave": "0..1...|...."
  },
  {
   "name": "o_ctrl_hart_debug_req[1]",
   "wave": "0...1..|.0.."
  },
  {
   "name": "o_ctrl_ext_trigger[0]",
   "wave": "0...10.|...."
  },
  {
   "name": "halted[1]",
   "wave": "0......|.1.."
  },
  {
   "name": "i_ctrl_ext_trigger[1]",
   "wave": "0......|...."
  }
 ],
 "head": {
  "text": "WF-018 Halt group 1 and external trigger (OP-015)"
 },
 "foot": {
  "text": "Harts 0 and 1 and trigger 0 are in halt group 1. The HALTED event of hart 0 (t0) raises hart 1 request and trigger out 0 at t0 + 2."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-23. WF-018 Halt group 1 and external trigger (OP-015). Source: `figures/wf_018_halt_group.json` (WaveJSON).*

**WF-019.** ARLEN = 3, ARSIZE = 2, address 0x800 (ROM); the first R beat is valid in the second cycle after the AR handshake (one idle cycle, in which the read data register is loaded); RLAST on beat 4; then FSM mem returns to IDLE (BUG-003).

![WF-019 Hart fetch with an INCR burst of 4 beats (OP-018)](figures/wf_019_dmem_burst.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppp"
  },
  {
   "name": "i_axi_dmem_arvalid",
   "wave": "010......."
  },
  {
   "name": "o_axi_dmem_arready",
   "wave": "1.0......."
  },
  {
   "name": "i_axi_dmem_araddr",
   "wave": "x=x.......",
   "data": [
    "0x800"
   ]
  },
  {
   "name": "FSM mem",
   "wave": "=.=....=..",
   "data": [
    "IDLE",
    "RD",
    "IDLE"
   ]
  },
  {
   "name": "o_axi_dmem_rvalid",
   "wave": "0..1...0.."
  },
  {
   "name": "i_axi_dmem_rready",
   "wave": "1........."
  },
  {
   "name": "o_axi_dmem_rdata",
   "wave": "x..====x..",
   "data": [
    "ROM0",
    "ROM1",
    "ROM2",
    "ROM3"
   ]
  },
  {
   "name": "o_axi_dmem_rlast",
   "wave": "0.....10.."
  },
  {
   "name": "o_axi_dmem_rresp",
   "wave": "x..=...x..",
   "data": [
    "OKAY"
   ]
  }
 ],
 "head": {
  "text": "WF-019 Hart fetch with an INCR burst of 4 beats (OP-018)"
 },
 "foot": {
  "text": "ARLEN = 3, ARSIZE = 2, address 0x800 (ROM); the first R beat is valid in the second cycle after the AR handshake (one idle cycle); RLAST on beat 4; then FSM mem returns to IDLE."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-24. WF-019 Hart fetch with an INCR burst of 4 beats (OP-018). Source: `figures/wf_019_dmem_burst.json` (WaveJSON).*

**WF-020.** AW to 0x800 (ROM) is accepted in cycle 1; WREADY is high in the next cycle (2), BVALID with BRESP = OKAY in cycle 3 and FSM `mem` is back in IDLE in cycle 4. No storage changes; the same holds for unmapped and read-only offsets. Redrawn from simulation 2026-12-15 (TBD-006).

![WF-020 Write to the ROM is ignored with OKAY (OP-018, DEC-004)](figures/wf_020_dmem_ignored.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "ppppppppp"
  },
  {
   "name": "i_axi_dmem_awvalid",
   "wave": "010......"
  },
  {
   "name": "i_axi_dmem_awaddr",
   "wave": "x=x......",
   "data": [
    "0x800"
   ]
  },
  {
   "name": "FSM mem",
   "wave": "=.===....",
   "data": [
    "IDLE",
    "WR",
    "BRESP",
    "IDLE"
   ]
  },
  {
   "name": "i_axi_dmem_wvalid",
   "wave": "0.10....."
  },
  {
   "name": "o_axi_dmem_wready",
   "wave": "0.10....."
  },
  {
   "name": "o_axi_dmem_bvalid",
   "wave": "0..10...."
  },
  {
   "name": "i_axi_dmem_bready",
   "wave": "0..10...."
  },
  {
   "name": "o_axi_dmem_bresp",
   "wave": "x..=x....",
   "data": [
    "OKAY"
   ]
  },
  {
   "name": "ROM word 0x800",
   "wave": "=........",
   "data": [
    "unchanged"
   ]
  }
 ],
 "head": {
  "text": "WF-020 Write to the ROM is ignored with OKAY (OP-018, DEC-004)"
 },
 "foot": {
  "text": "AW to 0x800 (ROM) accepted in cycle 1; WREADY in cycle 2; BVALID with BRESP = OKAY in cycle 3; FSM mem IDLE in cycle 4. No storage changes."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-25. WF-020 Write to the ROM is ignored with OKAY (OP-018, DEC-004). Source: `figures/wf_020_dmem_ignored.json` (WaveJSON).*

**WF-021.** Each authdata write gives one o_auth_wr_valid pulse; i_auth_fail increments fail_cnt and raises auerr; i_auth_ok sets authenticated.

![WF-021 Authentication after one failure (OP-016)](figures/wf_021_auth.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=.......=........",
   "data": [
    "wr authdata K0",
    "wr authdata K1"
   ]
  },
  {
   "name": "o_auth_wr_valid",
   "wave": "0.10......10......"
  },
  {
   "name": "o_auth_wr_data",
   "wave": "x.=x......=x......",
   "data": [
    "K0",
    "K1"
   ]
  },
  {
   "name": "i_auth_busy",
   "wave": "0..1..0....1..0..."
  },
  {
   "name": "i_auth_fail",
   "wave": "0.....10.........."
  },
  {
   "name": "i_auth_ok",
   "wave": "0.............1..."
  },
  {
   "name": "authenticated",
   "wave": "0.............1..."
  },
  {
   "name": "fail_cnt",
   "wave": "=......=..........",
   "data": [
    "0",
    "1"
   ]
  },
  {
   "name": "irq_raw.auerr",
   "wave": "0......1.........."
  }
 ],
 "head": {
  "text": "WF-021 Authentication after one failure (OP-016)"
 },
 "foot": {
  "text": "Each authdata write gives one o_auth_wr_valid pulse; i_auth_fail increments fail_cnt and raises auerr; i_auth_ok sets authenticated."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-26. WF-021 Authentication after one failure (OP-016). Source: `figures/wf_021_auth.json` (WaveJSON).*

**WF-022.** The APB write of lock_set sets the sticky latch; the gate closes 2 CLK-DM cycles after the PREADY cycle; the halted hart gets its RESUME flag; DMI reads return 0.

![WF-022 Software lock while hart 0 is halted (OP-017, DEC-009)](figures/wf_022_lock.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "ppppppp|pppppp"
  },
  {
   "name": "i_ctrl_debug_en",
   "wave": "1......|......"
  },
  {
   "name": "APB wr lock_set=1",
   "wave": "0.10...|......"
  },
  {
   "name": "sw_lock latch",
   "wave": "0..1...|......"
  },
  {
   "name": "debug gate",
   "wave": "1...0..|......"
  },
  {
   "name": "authenticated",
   "wave": "1...0..|......"
  },
  {
   "name": "flag_resume[0]",
   "wave": "0....1.|.0...."
  },
  {
   "name": "halted[0]",
   "wave": "1......|.0...."
  },
  {
   "name": "DMI read data",
   "wave": "x......|...=x.",
   "data": [
    "0x0"
   ]
  }
 ],
 "head": {
  "text": "WF-022 Software lock while hart 0 is halted (OP-017, DEC-009)"
 },
 "foot": {
  "text": "The APB write of lock_set sets the sticky latch; the gate closes 2 CLK-DM cycles after the PREADY cycle; the halted hart gets its RESUME flag; DMI reads return 0."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-27. WF-022 Software lock while hart 0 is halted (OP-017, DEC-009). Source: `figures/wf_022_lock.json` (WaveJSON).*

**WF-023.** dmactive 0 -> 1 loads irq_raw.conn; with irq_en.conn = 1 o_int_rvdbg rises; an APB write of 1 clears irq_raw.conn at the edge where PREADY rises and o_int_rvdbg falls 1 cycle later (1 wait state per transfer).

![WF-023 conn event, interrupt and write-1-to-clear (OP-019)](figures/wf_023_apb_irq.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppp"
  },
  {
   "name": "dmactive",
   "wave": "01.............."
  },
  {
   "name": "irq_raw.conn",
   "wave": "0.1.........0..."
  },
  {
   "name": "o_int_rvdbg",
   "wave": "0..1.........0.."
  },
  {
   "name": "i_apb_psel",
   "wave": "0....1..0.1..0.."
  },
  {
   "name": "i_apb_penable",
   "wave": "0.....1.0..1.0.."
  },
  {
   "name": "i_apb_pwrite",
   "wave": "x....0....1....."
  },
  {
   "name": "i_apb_paddr",
   "wave": "x....=..x.=..x..",
   "data": [
    "0x1C",
    "0x10"
   ]
  },
  {
   "name": "i_apb_pwdata",
   "wave": "x.........=..x..",
   "data": [
    "0x1"
   ]
  },
  {
   "name": "o_apb_pready",
   "wave": "0......10...10.."
  },
  {
   "name": "o_apb_prdata",
   "wave": "x......=x.......",
   "data": [
    "0x1"
   ]
  }
 ],
 "head": {
  "text": "WF-023 conn event, interrupt and write-1-to-clear (OP-019)"
 },
 "foot": {
  "text": "dmactive 0 -> 1 loads irq_raw.conn; with irq_en.conn = 1 o_int_rvdbg rises; an APB write of 1 clears irq_raw.conn at the edge where PREADY rises and o_int_rvdbg falls 1 cycle later (1 wait state per transfer)."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-28. WF-023 conn event, interrupt and write-1-to-clear (OP-019). Source: `figures/wf_023_apb_irq.json` (WaveJSON).*

**WF-024.** PSTRB = 0x3: the generator answers with PSLVERR = 1 in the first ACCESS cycle (0 wait states) because i_slverr_en = 1; no register changes.

![WF-024 APB write with a partial strobe (OP-019, ERR-013)](figures/wf_024_apb_slverr.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppp"
  },
  {
   "name": "i_apb_psel",
   "wave": "01..0..."
  },
  {
   "name": "i_apb_penable",
   "wave": "0.1.0..."
  },
  {
   "name": "i_apb_pwrite",
   "wave": "x1..x..."
  },
  {
   "name": "i_apb_paddr",
   "wave": "x=..x...",
   "data": [
    "0x14"
   ]
  },
  {
   "name": "i_apb_pstrb",
   "wave": "x=..x...",
   "data": [
    "0x3"
   ]
  },
  {
   "name": "o_apb_pready",
   "wave": "0.10...."
  },
  {
   "name": "o_apb_pslverr",
   "wave": "0.10...."
  },
  {
   "name": "rvdbg_irq_en",
   "wave": "=.......",
   "data": [
    "unchanged"
   ]
  }
 ],
 "head": {
  "text": "WF-024 APB write with a partial strobe (OP-019, ERR-013)"
 },
 "foot": {
  "text": "PSTRB = 0x3: the generator answers with PSLVERR = 1 in the first ACCESS cycle (0 wait states) because i_slverr_en = 1; no register changes."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-29. WF-024 APB write with a partial strobe (OP-019, ERR-013). Source: `figures/wf_024_apb_slverr.json` (WaveJSON).*

**WF-025.** Ratio drawn 8:1. dtmhardreset moves FSM dmi to DROP; the late response (seq 1) is discarded; the next request uses seq 0 again.

![WF-025 dtmhardreset with a response in flight (OP-002, DEC-006)](figures/wf_025_dtmhardreset.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_tck",
   "wave": "pppppp",
   "period": 8
  },
  {
   "name": "TAP state",
   "wave": "====.=",
   "data": [
    "Update-DR (dmi)",
    "...",
    "Update-DR (dtmcs)",
    "Run-Test/Idle",
    "Update-DR (dmi)"
   ],
   "period": 8
  },
  {
   "name": "FSM dmi",
   "wave": "=...=...............=...........=...........=...",
   "data": [
    "IDLE",
    "WAIT",
    "DROP",
    "IDLE",
    "WAIT"
   ]
  },
  {
   "name": "req toggle (TCK)",
   "wave": "0.......1...................................0..."
  },
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppppppppppppppppppppppppppppppppppp"
  },
  {
   "name": "resp toggle (DM)",
   "wave": "0................1.............................."
  },
  {
   "name": "resp seq (TCK)",
   "wave": "=...............................=...............",
   "data": [
    "0",
    "1"
   ]
  },
  {
   "name": "stored response",
   "wave": "=...............................................",
   "data": [
    "none"
   ]
  }
 ],
 "head": {
  "text": "WF-025 dtmhardreset with a response in flight (OP-002, DEC-006)"
 },
 "foot": {
  "text": "Ratio drawn 8:1. dtmhardreset moves FSM dmi to DROP; the late response (seq 1) is discarded; the next request uses seq 0 again."
 }
}
```

*Figure 10-30. WF-025 dtmhardreset with a response in flight (OP-002, DEC-006). Source: `figures/wf_025_dtmhardreset.json` (WaveJSON).*

**WF-026.** REF-001: resumereq is ignored when haltreq is set in the same write: the RESUME flag is not set and resumeack is unchanged.

![WF-026 haltreq and resumereq in one write (OP-004, OP-005)](figures/wf_026_halt_resume_same.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=......",
   "data": [
    "wr haltreq=1 resumereq=1"
   ]
  },
  {
   "name": "o_ctrl_hart_debug_req[0]",
   "wave": "0..1...."
  },
  {
   "name": "flag_resume[0]",
   "wave": "0......."
  },
  {
   "name": "resumeack[0]",
   "wave": "1......."
  }
 ],
 "head": {
  "text": "WF-026 haltreq and resumereq in one write (OP-004, OP-005)"
 },
 "foot": {
  "text": "REF-001: resumereq is ignored when haltreq is set in the same write: the RESUME flag is not set and resumeack is unchanged."
 },
 "config": {
  "hscale": 3
 }
}
```

*Figure 10-31. WF-026 haltreq and resumereq in one write (OP-004, OP-005). Source: `figures/wf_026_halt_resume_same.json` (WaveJSON).*

**WF-027.** hasel = 1 with hawindow = 0b1011 and hartsel = 2: harts 0, 1, 2 and 3 are selected (hartsel always included); anyhalted then allhalted.

![WF-027 Halt through the hart array mask (OP-004, REQ-FUNC-010)](figures/wf_027_hart_array.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=.=........",
   "data": [
    "wr hawindow 0b1011",
    "wr hasel=1 haltreq=1"
   ]
  },
  {
   "name": "o_ctrl_hart_debug_req",
   "wave": "=....=.====.",
   "data": [
    "0000",
    "1111",
    "1110",
    "0110",
    "0010",
    "0000"
   ]
  },
  {
   "name": "halted[3:0]",
   "wave": "=......====.",
   "data": [
    "0000",
    "0001",
    "1001",
    "1101",
    "1111"
   ]
  },
  {
   "name": "anyhalted",
   "wave": "0.......1..."
  },
  {
   "name": "allhalted",
   "wave": "0..........1"
  }
 ],
 "head": {
  "text": "WF-027 Halt through the hart array mask (OP-004, REQ-FUNC-010)"
 },
 "foot": {
  "text": "hasel = 1 with hawindow = 0b1011 and hartsel = 2: harts 0, 1, 2 and 3 are selected (hartsel always included); anyhalted then allhalted."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-32. WF-027 Halt through the hart array mask (OP-004, REQ-FUNC-010). Source: `figures/wf_027_hart_array.json` (WaveJSON).*

**WF-028.** sbaccess = 0 (8 bits), address ...03: ARSIZE = 0; the byte is taken from lane 3 of RDATA and right-aligned into sbdata0, upper bits 0.

![WF-028 SBA 8-bit read at an odd address (OP-013, REQ-FUNC-020)](figures/wf_028_sba_byte.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=........",
   "data": [
    "wr sbaddress0 0x2003"
   ]
  },
  {
   "name": "o_axi_sba_araddr",
   "wave": "x.=.x.....",
   "data": [
    "0x2003"
   ]
  },
  {
   "name": "o_axi_sba_arsize",
   "wave": "x.=.x.....",
   "data": [
    "0 (1 B)"
   ]
  },
  {
   "name": "i_axi_sba_rvalid",
   "wave": "0....10..."
  },
  {
   "name": "i_axi_sba_rdata",
   "wave": "x....=x...",
   "data": [
    "0x..44_3322_1100"
   ]
  },
  {
   "name": "sbdata0",
   "wave": "=.....=...",
   "data": [
    "old",
    "0x0000_0033"
   ]
  }
 ],
 "head": {
  "text": "WF-028 SBA 8-bit read at an odd address (OP-013, REQ-FUNC-020)"
 },
 "foot": {
  "text": "sbaccess = 0 (8 bits), address ...03: ARSIZE = 0; the byte is taken from lane 3 of RDATA and right-aligned into sbdata0, upper bits 0."
 },
 "config": {
  "hscale": 3
 }
}
```

*Figure 10-33. WF-028 SBA 8-bit read at an odd address (OP-013, REQ-FUNC-020). Source: `figures/wf_028_sba_byte.json` (WaveJSON).*

**WF-029.** abstractauto.autoexecdata[0] = 1: each data0 write updates data0 in the next cycle and starts the command again (GO) 2 cycles after the request word, 1 cycle later than a command write; | = time of one dmi scan.

![WF-029 Auto-execute on consecutive data0 writes (OP-011)](figures/wf_029_autoexec_data.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppp|ppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=........|.=.........",
   "data": [
    "wr data0 V0",
    "wr data0 V1"
   ]
  },
  {
   "name": "FSM cmd",
   "wave": "=..=.=..=.|...=.=..=..",
   "data": [
    "IDLE",
    "GO",
    "EXEC",
    "IDLE",
    "GO",
    "EXEC",
    "IDLE"
   ]
  },
  {
   "name": "busy",
   "wave": "0..1....0.|...1....0.."
  },
  {
   "name": "data0",
   "wave": "=.=.......|..=........",
   "data": [
    "old",
    "V0",
    "V1"
   ]
  },
  {
   "name": "HALTED event",
   "wave": "0......10.|.......10.."
  }
 ],
 "head": {
  "text": "WF-029 Auto-execute on consecutive data0 writes (OP-011)"
 },
 "foot": {
  "text": "abstractauto.autoexecdata[0] = 1: each data0 write updates data0 in the next cycle and starts the command again (GO) 2 cycles after the request word, 1 cycle later than a command write; | = time of one dmi scan."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-34. WF-029 Auto-execute on consecutive data0 writes (OP-011). Source: `figures/wf_029_autoexec_data.json` (WaveJSON).*

**WF-030.** RST-SOFT-DM clears the command FSM, flags, data and progbuf 1 cycle after dmactive falls; an AXI read beat already accepted still completes (FSM mem is not reset).

![WF-030 dmactive = 0 during a command (OP-003, RDC-002)](figures/wf_030_dmactive_abort.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x.=...........",
   "data": [
    "wr dmactive=0"
   ]
  },
  {
   "name": "FSM cmd",
   "wave": "=...=.........",
   "data": [
    "EXEC",
    "IDLE"
   ]
  },
  {
   "name": "dmactive",
   "wave": "1..0.........."
  },
  {
   "name": "flag_go[0]",
   "wave": "0............."
  },
  {
   "name": "busy",
   "wave": "1...0........."
  },
  {
   "name": "FSM mem",
   "wave": "=..=...=......",
   "data": [
    "IDLE",
    "RD",
    "IDLE"
   ]
  },
  {
   "name": "o_axi_dmem_rvalid",
   "wave": "0...1..0......"
  },
  {
   "name": "o_axi_dmem_rlast",
   "wave": "0.....10......"
  },
  {
   "name": "data0",
   "wave": "=...=.........",
   "data": [
    "V",
    "0"
   ]
  }
 ],
 "head": {
  "text": "WF-030 dmactive = 0 during a command (OP-003, RDC-002)"
 },
 "foot": {
  "text": "RST-SOFT-DM clears the command FSM, flags, data and progbuf 1 cycle after dmactive falls; an AXI read beat already accepted still completes (FSM mem is not reset)."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-35. WF-030 dmactive = 0 during a command (OP-003, RDC-002). Source: `figures/wf_030_dmactive_abort.json` (WaveJSON).*

**WF-031.** PARA_ABS_MEM_EN = 1, RV64: the generated load reads the address in data2/data3 into data0; the address increments by 4 when the command ends.

![WF-031 Access Memory word read with aampostincrement (OP-012)](figures/wf_031_abs_mem.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "pppppppppppppppppppp"
  },
  {
   "name": "DMI request",
   "wave": "x=..................",
   "data": [
    "wr command cmdtype=2"
   ]
  },
  {
   "name": "FSM cmd",
   "wave": "=.=....=........=...",
   "data": [
    "IDLE",
    "GO",
    "EXEC",
    "IDLE"
   ]
  },
  {
   "name": "busy",
   "wave": "0.1.............0..."
  },
  {
   "name": "flag_go[0]",
   "wave": "0.1....0............"
  },
  {
   "name": "hart access",
   "wave": "x....=.=..=.=.=.x...",
   "data": [
    "wr GOING",
    "fetch ABSCMD",
    "ld [A]",
    "wr DATA0",
    "wr HALTED"
   ]
  },
  {
   "name": "data0",
   "wave": "=.............=.....",
   "data": [
    "old",
    "M[A]"
   ]
  },
  {
   "name": "data2 (address)",
   "wave": "=...............=...",
   "data": [
    "A",
    "A+4"
   ]
  }
 ],
 "head": {
  "text": "WF-031 Access Memory word read with aampostincrement (OP-012)"
 },
 "foot": {
  "text": "PARA_ABS_MEM_EN = 1, RV64: the generated load reads the address in data2/data3 into data0; the address increments by 4 when the command ends."
 },
 "config": {
  "hscale": 2
 }
}
```

*Figure 10-36. WF-031 Access Memory word read with aampostincrement (OP-012). Source: `figures/wf_031_abs_mem.json` (WaveJSON).*

**DMI access timing.** All times are rising edges of the named clock. t0 is the Update-DR falling edge of TCK.

| Cycle / event | Input condition | State/action | Output condition |
|---|---|---|---|
| TCK falling edge in Update-DR (t0) | Scanned op 1 or 2, DTM idle | DTM latches the request; FSM `dmi` goes to WAIT; `i_req` of `u_dmi_req_cdc` = 1 | — |
| Next TCK rising edge | — | `u_dmi_req_cdc` launches: request toggle changes | — |
| CLK-DM edges 1 and 2 | — | 2-flop synchronizer of the toggle | — |
| CLK-DM edge 3 | Synchronized toggle differs from the destination toggle | Accept: `o_data` of `u_dmi_req_cdc` takes the payload | New sequence bit visible to `u_dm_ctrl` |
| CLK-DM edge 4 | New sequence bit | `u_dm_ctrl` executes the access (register write, read data registered) | `i_req` of `u_dmi_resp_cdc` = 1 with the response |
| CLK-DM edge 5 | — | `u_dmi_resp_cdc` launches the response toggle | — |
| TCK rising edges 1 to 3 after that | — | Synchronizer and accept in CLK-TCK; DTM sees the matching sequence bit | FSM `dmi` returns to IDLE |

**Busy margin.** Let r1 be the first TCK rising edge after t0. With k Run-Test/Idle cycles, the next Capture-DR action happens at rising edge r(3 + k). The response must be accepted in CLK-TCK before that edge, so its toggle must change before edge r(k). The toggle changes about 6 CLK-DM periods after r1: 5 edges plus up to 1 period of phase.

The condition is therefore 6 × T(CLK-DM) < (k − 1) × T(CLK-TCK):

- With `dtmcs.idle` = 2 (k = 2) it holds when f(CLK-DM) ≥ 8 × f(CLK-TCK): 800 MHz against 50 MHz is a ratio of 16.
- For a slower DM clock the debugger needs more Run-Test/Idle cycles; otherwise it sees busy (op 3) and retries.

OpenOCD ignores the `idle` hint and adds Run-Test/Idle cycles itself after a busy (host study HSR-05). DEC-006 records the value.

**Halt timing.**

| Cycle / event | Input condition | State/action | Output condition |
|---|---|---|---|
| t0 | DMI write of `dmcontrol` with `haltreq` = 1 executes | `haltreq` state of the selected harts set | — |
| t1 | — | Registered request | `o_ctrl_hart_debug_req[i]` = 1 |
| Hart dependent | Hart enters Debug Mode, jumps to 0x800 | Hart writes HALTED over AXI | — |
| Write beat + 1 | HALTED event registered in `u_dm_mem` (`o_mem_halted`) | — | — |
| Write beat + 2 | — | `halted[i]` = 1 (DEC-027) | `o_ctrl_hart_debug_req[i]` = 0 at the same edge |
| Write beat + 3 | — | `allhalted`/`anyhalted` registered (DEC-017) | — |

**Group halt timing.** For a HALTED write of a running hart of group g, the halt request and the trigger pulse come 2 CLK-DM cycles after the registered HALTED event (`o_mem_halted`), 3 cycles after the W handshake; for an input trigger, 4 cycles after an input edge aligned to a CLK-DM edge (2 synchronizer flops + fire register + request register) (REQ-FUNC-024). The halt request goes to the running harts of group g and the pulse to the output triggers of group g.

### 10.4 Arbitration, buffering, and throughput

- **DMI:** one request at a time (invariant 1). Throughput is limited by the JTAG scan: a 41-bit `dmi` scan plus about 6 state transitions and 1 idle cycle is about 48 TCK cycles, so about 1.0 M DMI accesses per second at TCK = 50 MHz.
- **Debug memory:** one AXI transaction at a time. When AR and AW are valid in the same cycle in `ENUM_ST_MEM_IDLE`, the round-robin pointer chooses. The pointer moves to the other channel after each accepted transaction, so neither channel waits for more than one transaction of the other. Read bursts deliver one beat per cycle. With N harts polling their flags, each hart sees at most N − 1 transactions ahead of it. No AXI ordering issue arises because responses complete before the next request is accepted (REF-007 A6).
- **DMI against AXI:** the debugger (DMI) and the harts (AXI) both write the `data` and `progbuf` words. A DMI write while `busy` = 0 cannot meet a hart write, because a hart writes `data` only while it executes a command (`busy` = 1), and DMI writes during `busy` are refused (REQ-FUNC-016). If a hart writes `data` while `busy` = 0 (a wrong program), the hart write wins in that cycle.
- **SBA:** one transaction at a time. Throughput with `sbautoincrement` and `sbreadondata` is one access per DMI scan pair, which the JTAG scan limits.
- **Hart status:** no arbitration. Each hart has its own flag bits. One W beat gives one event; a 64-bit beat with events in both lanes gives two with `PARA_DMEM_EVENT_DUAL` = 1, and with 0 the lane-1 event is dropped (DEC-026).

### 10.5 Memories and storage

| Storage ID | Kind | Depth × width | Ports | Read latency | Write mask | Reset/init | ECC/parity | Implementation |
|---|---|---|---|---|---|---|---|---|
| MEM-001 | Debug ROM | 32 × 32 bits | 1 read (AXI) | 1 cycle to the R register (RVALID 2 cycles after the AR handshake) | — | Constant | None | Combinational constant table, synthesized as logic |
| MEM-002 | Program buffer | `PARA_PROGBUF_SIZE` × 32 | DMI write and read; AXI read | 1 cycle to the R register (RVALID 2 cycles after the AR handshake) | Full word (DMI) | 0 at RST-DM and RST-SOFT-DM | None | Flops in `u_dm_ctrl` |
| MEM-003 | Data words | `LPARA_DATACOUNT` × 32 | DMI write and read; AXI read and byte write | 1 cycle to the R register (RVALID 2 cycles after the AR handshake) | Byte (AXI WSTRB) | 0 at RST-DM and RST-SOFT-DM | None | Flops in `u_dm_ctrl` |
| MEM-004 | Abstract-command words | 8 × 32 + WHERETO | Written by the command FSM; AXI read | 1 cycle to the R register (RVALID 2 cycles after the AR handshake) | Full word | `ebreak` | None | Flops in `u_dm_ctrl` |
| MEM-005 | Flags | `PARA_HART_NUM` × 2 bits | Set and cleared by `u_dm_ctrl`; AXI read | 1 cycle to the R register (RVALID 2 cycles after the AR handshake) | — | 0 | None | Flops in `u_dm_ctrl` |

No SRAM macro is used. A read and a write of the same word in the same cycle return the old value: the read data register samples before the write takes effect.

## 11. Register and programming model

The IP has two register sets:

- **DMI registers** (REF-001 §3.14): the debugger reaches them through JTAG. They are defined by the standard; their implementation profile is in section 10.2.
- **APB CSR block:** SoC software uses it. It is defined only by the workbook REF-005.

### 11.1 CSR specification source

The APB CSRs of this IP are defined only in the VLSIT CSR Specification Template workbook (REF-005). This document does not declare or restate their register interface, register map, fields, offsets, access types or reset values.

| Item | Specification |
|---|---|
| CSR workbook file | `VLSIT_RISCV_DEBUG_CSR.xlsx` in this folder, filled from `rvdbg_csr.json` by `vlsit_csr_tool.py fill` |
| Sheet used for this IP | `CSR` |
| Workbook revision / date | 0.1, 2026-12-12 |
| CSR generator | APB-CSR-Generator, version 3.3 or newer (`https://github.com/nguyenquanicd/APB-CSR-Generator`); the hardware-clear port of the `wo` field is named `i_hw_clr_`; with the embedded version 2.7 it is `i_hw_clear_` |
| CSR module name | `m_vlsit_csr_rvdbg` |
| Register prefix | `rvdbg` |
| IP version | 1.0 (`rvdbg_version` at offset 0x0, user answer 2026-12-12) |
| Asynchronous | 0 (one clock) |
| APB clock and register clock | Both `i_clk_dm` (CLK-DM); `i_clk_reg` and `i_rst_n_reg` of the CSR are tied to `i_clk_dm` and to the synchronized DM reset |
| Source of `i_protect_en` and `i_slverr_en` | Constant tie-offs through `m_vlsit_tie`: `i_protect_en` = 0, `i_slverr_en` = 1 (user answer 2026-12-12) |

Workbook requirements:

- The `CSR` sheet contains `Table - Configuration` and `Table - Register Definition`. Its configuration is APB, data width 32, address width 16, write strobe 4 and Asynchronous 0.
- The first register is `rvdbg_version` at offset 0x0 with `ver_major` and `ver_minor`, version 1.0 (rule R-067).
- The interrupt set `rvdbg_irq_raw`, `rvdbg_irq_en`, `rvdbg_irq_inj` and `rvdbg_irq_sts` carries the same fields (rule R-040).
- The register RTL is generated from the workbook, never written by hand.
- The set-only behavior of the software lock cannot be expressed by a generator field type. It is built from a `wo` field and a latch outside the CSR (DEC-008).

### 11.2 Software sequences

The IP has two users:

- **SoC software (firmware or an operating-system driver):** uses the APB CSR block. Its sequences are initialization, interrupt service and the software debug lock.
- **External debugger (OpenOCD with GDB, or another tool):** uses the DMI registers through JTAG. Its sequences are the debug modes.

For a debugger step, the CSR column reads "N/A: DMI register", since the step accesses a DMI register of REF-001 §3.14, not a workbook CSR. The Interface column then names the DMI register, the field and the value, which follows REF-001 (the approved external documentation of rule R-077). A DMI write is written as `dmi write`, the register name, a colon and the field assignments, for example `dmi write dmcontrol: haltreq = 1`. A DMI read is written as `dmi read` and the register name, for example `dmi read dmstatus`. Every DMI read takes two `dmi` scans: one to start it and one to fetch the result.

#### 11.2.1 Programming and use overview

**Scope and prerequisites:** the whole life of a debug session on a SoC that uses CFG-BASE. Power is on and `i_rst_n_dm` has been released.

**Limitations:** the order of steps S04 to S10 is chosen by the debugger. S03 ends every later debugger step until the next DM reset.

<!-- FLOW-DIAGRAM:rvdbg_sw_flow -->
![Programming and use flow of a debug session](figures/rvdbg_sw_flow.svg)

```json
{
  "title": "Basic programming and use flow of m_rvdbg_top",
  "out_name": "rvdbg_sw_flow.drawio",
  "nodes": [
    {
      "id": "S01",
      "kind": "step",
      "option": "M",
      "text": "SoC reset released, life cycle drives i_ctrl_debug_en"
    },
    {
      "id": "S02",
      "kind": "step",
      "option": "M",
      "text": "SoC software initializes the CSR block"
    },
    {
      "id": "S03",
      "kind": "decision",
      "option": "O",
      "text": "Product locks debug after secure boot?"
    },
    {
      "id": "S03A",
      "kind": "step",
      "option": "O",
      "text": "Write rvdbg_lock.lock_set = 1"
    },
    {
      "id": "S04",
      "kind": "step",
      "option": "M",
      "text": "Debugger connects: TAP reset, IDCODE, dtmcs"
    },
    {
      "id": "S05",
      "kind": "step",
      "option": "M",
      "text": "dmactive = 1, read dmstatus"
    },
    {
      "id": "S06",
      "kind": "decision",
      "option": "O",
      "text": "authenticated = 0 and authentication built?"
    },
    {
      "id": "S06A",
      "kind": "step",
      "option": "O",
      "text": "Authenticate through authdata"
    },
    {
      "id": "S07",
      "kind": "step",
      "option": "M",
      "text": "Run control, register and memory access"
    },
    {
      "id": "S08",
      "kind": "step",
      "option": "O",
      "text": "SBA access while harts run (PARA_SBA_EN = 1)"
    },
    {
      "id": "S09",
      "kind": "step",
      "option": "O",
      "text": "SoC interrupt service on conn, disc, auerr, sberr"
    },
    {
      "id": "S10",
      "kind": "step",
      "option": "M",
      "text": "Debugger disconnects: dmactive = 0"
    }
  ],
  "edges": [
    {
      "src": "S01",
      "dst": "S02"
    },
    {
      "src": "S02",
      "dst": "S03"
    },
    {
      "src": "S03",
      "dst": "S03A",
      "label": "yes"
    },
    {
      "src": "S03",
      "dst": "S04",
      "label": "no"
    },
    {
      "src": "S04",
      "dst": "S05"
    },
    {
      "src": "S05",
      "dst": "S06"
    },
    {
      "src": "S06",
      "dst": "S06A",
      "label": "yes"
    },
    {
      "src": "S06",
      "dst": "S07",
      "label": "no"
    },
    {
      "src": "S06A",
      "dst": "S07"
    },
    {
      "src": "S07",
      "dst": "S08"
    },
    {
      "src": "S08",
      "dst": "S09"
    },
    {
      "src": "S07",
      "dst": "S09"
    },
    {
      "src": "S09",
      "dst": "S10"
    }
  ]
}
```

*Figure 11-1. Programming and use flow of a debug session. Source: `figures/rvdbg_sw_flow.drawio` (draw.io, VLSIT library, generated by `vlsit_flow_diagram.py`).*
<!-- /FLOW-DIAGRAM:rvdbg_sw_flow -->

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| S01 | SoC reset released, life cycle drives `i_ctrl_debug_en` | M | N/A: no bus access; the reset controller drives `i_rst_n_dm` and the life-cycle controller drives the `i_ctrl_debug_en` pin | N/A: hardware pins, no register access | Puts the DM in a known state and decides whether debug is permitted at all |
| S02 | SoC software initializes the CSR block | M | APB read and write | `rvdbg_version`, `rvdbg_sts`, `rvdbg_irq_raw`, `rvdbg_irq_en` (section 11.2.2) | Lets software check the IP revision and receive debug events |
| S03 | Product locks debug after secure boot | O (selected when the product policy closes debug in the field) | APB write | `rvdbg_lock.lock_set` = 1 (section 11.2.13) | Closes the debug port before untrusted software runs |
| S04 | Debugger connects: TAP reset, IDCODE, `dtmcs` | M | JTAG: TAP reset and IR/DR scans | N/A: JTAG data registers of REF-001 §6.1, not workbook CSRs | Identifies the device and the DTM version (section 11.2.5) |
| S05 | `dmactive` = 1, read `dmstatus` | M | `dmi write dmcontrol: dmactive = 1`, `dmi read dmstatus` | N/A: DMI registers of REF-001 §3.14 | Takes the DM out of soft reset and reads its version and authentication state |
| S06 | Authenticate through `authdata` | O (selected when `dmstatus.authenticated` = 0 and `PARA_AUTH_EN` = 1) | `dmi read authdata`, `dmi write authdata` | N/A: DMI register `authdata` | Unlocks the DM for an authorized debugger (section 11.2.12) |
| S07 | Run control, register and memory access | M | DMI accesses of sections 11.2.6 to 11.2.11 | N/A: DMI registers | The actual debug work: halt, inspect, modify, resume |
| S08 | SBA access while harts run | O (selected when `PARA_SBA_EN` = 1 and the debugger reads memory without halting) | DMI accesses of `sbcs`, `sbaddress0`, `sbdata0` | N/A: DMI registers | Reads live variables without stopping the firmware (section 11.2.9) |
| S09 | SoC interrupt service | O (selected when software enabled the events in S02) | APB read and write | `rvdbg_irq_sts`, `rvdbg_irq_raw` (section 11.2.3) | Lets firmware react to a debugger, for example by pausing a watchdog |
| S10 | Debugger disconnects | M | `dmi write dmcontrol: dmactive = 0` | N/A: DMI register `dmcontrol` | Returns the DM to soft reset and raises the `disc` event |

#### 11.2.2 Initialization

**Scope and prerequisites:** SoC boot firmware, all configurations. `i_rst_n_dm` has been released and the APB path to the CSR block is open.

**Limitations:** writes must be full words (`i_apb_pstrb` = 0xF), as section 11.4 explains. The CSR block has no enable bit; the DM works without any software setup, so initialization only prepares the interrupt.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| I01 | Check the IP revision | M | APB read | `rvdbg_version`: read; expect `ver_major` = 0x0001 and `ver_minor` = 0x0000 | Confirms that the driver matches the hardware revision |
| I02 | Read the debug state | M | APB read | `rvdbg_sts`: read `dbg_en`, `sw_lock` and `dm_active` | Tells the firmware whether debug is permitted and whether a debugger is already attached at boot |
| I03 | Clear stale events | M | APB write | `rvdbg_irq_raw`: write 0x0000_000F (write 1 to clear `conn`, `disc`, `auerr`, `sberr`) | Removes events from before the driver started, so the first interrupt is a new one |
| I04 | Enable the wanted events | M | APB write | `rvdbg_irq_en`: write 1 to the wanted fields, for example `conn` = 1 and `disc` = 1 | Selects which debug events raise `o_int_rvdbg` |
| I05 | Test the interrupt path | O (selected in a power-on self test) | APB write twice | `rvdbg_irq_inj.conn`: write 0, then 1; then read `rvdbg_irq_sts.conn` = 1 and clear it in `rvdbg_irq_raw.conn` | Proves the wiring from the CSR block to the interrupt controller without a debugger |
| I06 | Enable the interrupt source in the interrupt controller | M | Interrupt controller programming (for example the PLIC of the SoC, owned by the SoC) | N/A: register of the interrupt controller, outside this IP | Routes `o_int_rvdbg` to the hart that runs the driver |

#### 11.2.3 Interrupt service

**Scope and prerequisites:** SoC software, all configurations. Initialization (11.2.2) is done and `o_int_rvdbg` has been taken by the interrupt controller.

**Limitations:**

- The interrupt is a level. It stays asserted until software clears every enabled raw bit.
- `auerr` appears only when `PARA_AUTH_EN` = 1, and `sberr` only when `PARA_SBA_EN` = 1.
- An event that arrives while software clears it is kept: the hardware load wins, as section 11.3 explains.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| Q01 | Claim the interrupt | M | Interrupt controller claim (SoC PLIC, outside this IP) | N/A: register of the interrupt controller | Finds that the debug IP is the source |
| Q02 | Read the cause | M | APB read | `rvdbg_irq_sts`: read | Identifies which enabled events are pending |
| Q03 | Debugger connected | O (selected when `rvdbg_irq_sts.conn` = 1) | APB read | `rvdbg_sts.dm_active`: read, expect 1 | Confirms the session, then pauses the watchdog or logs the event |
| Q04 | Debugger disconnected | O (selected when `rvdbg_irq_sts.disc` = 1) | APB read | `rvdbg_sts.dm_active`: read, expect 0 | Restarts the watchdog after the session |
| Q05 | Authentication failure | O (selected when `rvdbg_irq_sts.auerr` = 1) | APB read | `rvdbg_auth_cnt.fail_cnt`: read | Counts attacks; the policy may then lock debug (11.2.13) |
| Q06 | System bus access error | O (selected when `rvdbg_irq_sts.sberr` = 1) | APB read | `rvdbg_sts.sba_busy`: read | Logs that the debugger accessed an address that failed |
| Q07 | Acknowledge | M | APB write | `rvdbg_irq_raw`: write 1 to every field seen in Q02 | Clears the raw events, so `o_int_rvdbg` returns to 0 |
| Q08 | Complete the interrupt | M | Interrupt controller complete (SoC PLIC) | N/A: register of the interrupt controller | Lets the controller deliver the next interrupt |

#### 11.2.4 Direct Memory Access (DMA)

**Not applicable.** The IP has no DMA request or acknowledge interface and moves no data on behalf of SoC software. The SBA manager is a bus master, but only the external debugger controls it; it is described as a debug mode in section 11.2.9. No DMA alternative is needed.

#### 11.2.5 Mode 1: connect and examine

**Scope and prerequisites:** debugger, all configurations. The JTAG probe is connected and powered, `i_ctrl_debug_en` = the open code (1, or 4'b1010 when `PARA_GATE_HARDEN` = 1) and the software lock is not set. This is the sequence of the OpenOCD `riscv` target during `examine` (host study HSR-01 to HSR-08).

**Limitations:**

- The debugger must know that the IR length is 5. It must also either wait at least `dtmcs.idle` = 2 Run-Test/Idle cycles after each `dmi` update, or handle busy by `dmireset` and a retry.
- Hart discovery works only while `authenticated` = 1.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| C01 | Reset the TAP | M | JTAG: 5 TCK cycles with TMS = 1, or TRST* low | N/A: TAP controller state, no register | Puts the TAP in Test-Logic-Reset with IDCODE selected |
| C02 | Read IDCODE | M | JTAG: DR scan of 32 bits | N/A: JTAG IDCODE register | Identifies the device; the value is `PARA_IDCODE` |
| C03 | Read `dtmcs` | M | JTAG: IR scan 0x10, DR scan of 32 bits | N/A: JTAG `dtmcs` register | Reads `version` = 1, `abits` = 7, `idle` = 2 |
| C04 | Clear DMI errors | M | JTAG `dtmcs` write: `dmireset` = 1 | N/A: JTAG `dtmcs` | Starts from a clean DMI status |
| C05 | Activate the DM | M | `dmi write dmcontrol: dmactive = 0`, then `dmactive = 1`; `dmi read dmcontrol` until `dmactive` = 1 | N/A: DMI register `dmcontrol` | Resets and activates the DM, and raises the `conn` event for SoC software |
| C06 | Read the DM status | M | `dmi read dmstatus` | N/A: DMI register `dmstatus` | Checks `version` = 3 and `authenticated` |
| C07 | Find the number of harts | M | `dmi write dmcontrol: hartsello = 0x3FF`, read back; then for each index, write `hartsel` and `dmi read dmstatus` until `anynonexistent` = 1 | N/A: DMI registers `dmcontrol`, `dmstatus` | Discovers `HARTSELLEN` = 10 and `PARA_HART_NUM` |
| C08 | Read the capabilities | M | `dmi read hartinfo`, `abstractcs`, `sbcs` | N/A: DMI registers | Reads `datacount`, `progbufsize`, data address, SBA sizes |
| C09 | Read the register width | O (selected when the debugger does not know XLEN) | Mode 2 halt, then Mode 3 read of `misa` (`regno` 0x0301) with `aarsize` 3, falling back to 2 on `cmderr` = 2 | N/A: DMI registers | Finds XLEN = 64 or 32; OpenOCD restores the run state afterwards |

#### 11.2.6 Mode 2: halt, resume and single step

**Scope and prerequisites:** debugger, all configurations. The DM is active and authenticated, and the hart is selected with `hartsel`.

**Limitations:**

- The halt time depends on the hart.
- A hart in reset or unavailable is not halted until it becomes available.
- Single step depends on `dcsr.step` of the hart (REF-001 §4.5, DEP-001).

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| H01 | Request a halt | M | `dmi write dmcontrol: dmactive = 1, hartsel = i, haltreq = 1` | N/A: DMI register `dmcontrol` | Asserts `o_ctrl_hart_debug_req[i]` |
| H02 | Wait for the halt | M | `dmi read dmstatus` until `allhalted` = 1 | N/A: DMI register `dmstatus` | Confirms that the hart has written HALTED |
| H03 | Withdraw the request | M | `dmi write dmcontrol: haltreq = 0` | N/A: DMI register `dmcontrol` | Prevents a new halt right after the next resume |
| H04 | Enable single step | O (selected for a GDB `stepi`) | Mode 3 write of `dcsr` (`regno` 0x07B0) with `step` = 1 | N/A: hart CSR `dcsr` through Access Register | Makes the hart halt again after one instruction |
| H05 | Request a resume | M | `dmi write dmcontrol: resumereq = 1` (with `haltreq` = 0) | N/A: DMI register `dmcontrol` | Sets the RESUME flag; the hart leaves Debug Mode with `dret` |
| H06 | Wait for the acknowledge | M | `dmi read dmstatus` until `allresumeack` = 1 | N/A: DMI register `dmstatus` | Confirms that the hart has written RESUMING |
| H07 | Complete the step | O (selected after H04) | `dmi read dmstatus` until `allhalted` = 1, then Mode 3 write of `dcsr` with `step` = 0 | N/A: DMI register and hart CSR | Ends the single step and restores normal resume |

#### 11.2.7 Mode 3: register access

**Scope and prerequisites:** debugger, all configurations. The selected hart is halted (Mode 2) and `cmderr` = 0.

**Limitations:**

- `aarsize` 3 needs `PARA_XLEN` = 64.
- An FPR access needs a hart with the F or D extension; otherwise the command ends with `cmderr` = 3.
- A register that does not exist in the hart ends with `cmderr` = 3.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| R01 | Check the hart state | M | `dmi read dmstatus`: `allhalted` = 1 | N/A: DMI register `dmstatus` | A command for a running hart would end with `cmderr` = 4 |
| R02 | Load the write value | O (selected for a register write) | `dmi write data0` (and `data1` for 64 bits) | N/A: DMI registers `data0`, `data1` | Places the value that the hart loads into the register |
| R03 | Issue the command | M | `dmi write command: cmdtype = 0, aarsize = 3, transfer = 1, write = 0 or 1, regno` | N/A: DMI register `command` | Starts the abstract command engine (FSM `cmd`) |
| R04 | Wait for completion | M | `dmi read abstractcs` until `busy` = 0 | N/A: DMI register `abstractcs` | The hart has executed the words and written HALTED |
| R05 | Check and clear the error | M | `dmi read abstractcs.cmderr`; when not 0, `dmi write abstractcs: cmderr = 7` | N/A: DMI register `abstractcs` | Detects unsupported, busy, exception or hart-state errors and re-enables commands |
| R06 | Read the value | O (selected for a register read) | `dmi read data0` (and `data1`) | N/A: DMI registers `data0`, `data1` | Returns the register value to the debugger |

#### 11.2.8 Mode 4: memory access through the program buffer

**Scope and prerequisites:** debugger, all configurations. The hart is halted. The debugger has saved `s0` and `s1` with Mode 3 reads.

**Limitations:**

- The access uses the hart's view of memory: its address translation, PMP and caches, as REF-001 §3.8 states.
- After writing instructions to memory, the debugger shall run `fence.i` through the program buffer.
- `PARA_PROGBUF_SIZE` = 1 holds one instruction, followed by the implicit `ebreak`.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| P01 | Write the program | M | `dmi write progbuf0: lw s1, 0(s0)`; `dmi write progbuf1: addi s0, s0, 4` (or `sw` for a write) | N/A: DMI registers `progbuf0`, `progbuf1` | Places the load or store loop body in the program buffer |
| P02 | Set the address and run once | M | `dmi write data0` = address; `dmi write command: transfer = 1, write = 1, postexec = 1, regno = 0x1008 (s0)` | N/A: DMI registers `data0`, `command` | Loads `s0` with the address and runs the program buffer once |
| P03 | Wait and check | M | `dmi read abstractcs`: `busy` = 0, `cmderr` = 0 | N/A: DMI register `abstractcs` | An access fault ends with `cmderr` = 3 |
| P04 | Read the loaded value | M | `dmi write command: transfer = 1, write = 0, regno = 0x1009 (s1)`, then `dmi read data0` | N/A: DMI registers `command`, `data0` | Moves the memory value from `s1` to the debugger |
| P05 | Block transfer | O (selected for more than one word) | `dmi write abstractauto: autoexecdata = 1`; `dmi write command: transfer = 1, write = 0, postexec = 1, regno = 0x1009`; then repeated `dmi read data0` | N/A: DMI registers `abstractauto`, `command`, `data0` | Each read of `data0` returns one word and starts the next load (OP-011) |
| P06 | Stop and restore | M | `dmi write abstractauto: 0`; Mode 3 writes of `s0` and `s1` | N/A: DMI registers | Ends the block mode and restores the hart registers |

#### 11.2.9 Mode 5: memory access through SBA

**Scope and prerequisites:** debugger, `PARA_SBA_EN` = 1. The harts may be running.

**Limitations:**

- SBA uses physical addresses and is not coherent with the hart data caches. The debugger shall write back or invalidate those caches through the program buffer when cached data matters (ASM-011).
- 64-bit accesses need `PARA_AXI_DATA_W` = 64.
- Only one access is outstanding at a time.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| B01 | Read the capabilities | M | `dmi read sbcs` | N/A: DMI register `sbcs` | Checks `sbversion` = 1, `sbasize` and the supported sizes |
| B02 | Configure the access | M | `dmi write sbcs: sbaccess = 2, sbreadonaddr = 1, sbreadondata = 1, sbautoincrement = 1` | N/A: DMI register `sbcs` | Selects 32-bit accesses and the automatic read and increment |
| B03 | Set the upper address | O (selected when `PARA_AXI_ADDR_W` > 32) | `dmi write sbaddress1` | N/A: DMI register `sbaddress1` | Sets address bits 63:32 |
| B04 | Set the address | M | `dmi write sbaddress0` | N/A: DMI register `sbaddress0` | With `sbreadonaddr` = 1, starts the first read |
| B05 | Read the data | O (selected for a read) | `dmi read sbdata0`, repeated | N/A: DMI register `sbdata0` | Returns one word; with `sbreadondata` = 1 the next read starts |
| B06 | Write the data | O (selected for a write) | `dmi write sbdata0`, repeated | N/A: DMI register `sbdata0` | Each write starts one AXI write and increments the address |
| B07 | Check and clear errors | M | `dmi read sbcs`; when `sberror` or `sbbusyerror` is not 0, write 1 to them | N/A: DMI register `sbcs` | Detects bus errors, timeouts and too-fast accesses, and re-enables SBA |

#### 11.2.10 Mode 6: reset and halt on reset

**Scope and prerequisites:** debugger, all configurations. The SoC reset controller serves `o_ctrl_ndmreset` and `o_ctrl_hart_rst_req` (DEP-006).

**Limitations:**

- The length of the reset is set by the SoC reset controller.
- `ndmreset` resets the whole SoC except this IP. An SBA transaction in flight may receive no response during that time; this ends with an SBA timeout (OP-020).

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| X01 | Request halt on reset | O (selected for `reset halt`) | `dmi write dmcontrol: hartsel = i, setresethaltreq = 1` | N/A: DMI register `dmcontrol` | Makes hart i halt before its first instruction after reset |
| X02 | Assert the reset | M | `dmi write dmcontrol: ndmreset = 1` (whole system) or `hartreset = 1` (selected harts) | N/A: DMI register `dmcontrol` | Drives `o_ctrl_ndmreset` or `o_ctrl_hart_rst_req` |
| X03 | Release the reset | M | `dmi write dmcontrol: ndmreset = 0` or `hartreset = 0` | N/A: DMI register `dmcontrol` | Lets the reset controller release the harts |
| X04 | Wait for the end of the reset | M | `dmi read dmstatus` until `ndmresetpending` = 0 and `allunavail` = 0 | N/A: DMI register `dmstatus` | Confirms that the reset controller has finished |
| X05 | Wait for the halt | O (selected after X01) | `dmi read dmstatus` until `allhalted` = 1 | N/A: DMI register `dmstatus` | The hart halted at the reset vector |
| X06 | Acknowledge the reset | M | `dmi write dmcontrol: ackhavereset = 1`; `dmi read dmstatus`: `allhavereset` = 0 | N/A: DMI registers | Clears `havereset` so that the next reset is visible |
| X07 | Remove halt on reset | O (selected after X01) | `dmi write dmcontrol: clrresethaltreq = 1` | N/A: DMI register `dmcontrol` | Lets the next reset run without a halt |

#### 11.2.11 Mode 7: multi-hart halt with groups and external triggers

**Scope and prerequisites:** debugger, `PARA_HALT_GROUP_NUM` > 0. External triggers additionally need `PARA_EXT_TRIGGER_NUM` > 0. Used by OpenOCD SMP targets.

**Limitations:**

- Harts of a group halt within 3 CLK-DM cycles of the first, plus their own halt latency.
- An external trigger input needs a source pulse of at least 3 CLK-DM periods (ASM-005).
- Group 0 means "not in a group" (REF-001 §3.6).

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| G01 | Put the harts in a halt group | M | For each hart: `dmi write dmcontrol: hartsel = i`; `dmi write dmcs2: hgwrite = 1, grouptype = 0, group = 1` | N/A: DMI registers `dmcontrol`, `dmcs2` | All harts of group 1 halt together |
| G02 | Join an external trigger | O (selected for a cross-trigger with another DM or a DSP) | `dmi write dmcs2: hgselect = 1, dmexttrigger = k, grouptype = 0, group = 1, hgwrite = 1` | N/A: DMI register `dmcs2` | Trigger k now halts group 1 and pulses when group 1 halts |
| G03 | Put the harts in a resume group | O (selected for a synchronous resume) | `dmi write dmcs2: hgwrite = 1, grouptype = 1, group = 1` for each hart | N/A: DMI register `dmcs2` | Resuming one hart resumes the whole group |
| G04 | Run and detect the halt | M | Mode 2 resume; then `dmi write dmcontrol: hasel = 1`, `dmi write hawindow` = mask, `dmi read dmstatus` until `allhalted` = 1 | N/A: DMI registers | A breakpoint in one hart halts the whole group |
| G05 | Resume all | M | `dmi write dmcontrol: hasel = 1, resumereq = 1`; `dmi read dmstatus` until `allresumeack` = 1 | N/A: DMI registers | Resumes every selected hart |

#### 11.2.12 Mode 8: authentication

**Scope and prerequisites:** debugger, `PARA_AUTH_EN` = 1, `i_ctrl_debug_en` = the open code (1, or 4'b1010 when `PARA_GATE_HARDEN` = 1) and the software lock is not set. The authentication engine of the SoC is connected to the `auth` port.

**Limitations:**

- The data format and the number of words are defined by the engine, not by this IP (REF-001 §3.12).
- While `authenticated` = 0, only the registers of REF-001 §3.12 respond.
- Every failure increments `rvdbg_auth_cnt.fail_cnt`.

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| U01 | Read the state | M | `dmi read dmstatus`: `authenticated` = 0, `authbusy` | N/A: DMI register `dmstatus` | Finds that authentication is needed |
| U02 | Read the challenge | O (selected when the engine uses a challenge) | `dmi read authdata`, repeated as the engine requires | N/A: DMI register `authdata` | Gets the challenge from `i_auth_rd_data`; `o_auth_rd_valid` lets the engine advance |
| U03 | Write the response | M | `dmi write authdata`, repeated as the engine requires; wait for `authbusy` = 0 between words | N/A: DMI register `authdata` | Sends the key or response to the engine through `o_auth_wr_valid` |
| U04 | Check the result | M | `dmi read dmstatus` until `authbusy` = 0; check `authenticated` = 1 | N/A: DMI register `dmstatus` | The engine accepted the debugger; all DM registers respond |
| U05 | Handle a failure | O (selected when `authenticated` stays 0) | Repeat from U01 after a delay | N/A: DMI registers | The SoC sees the `auerr` event and the counter |

#### 11.2.13 Mode 9: software debug lock

**Scope and prerequisites:** SoC software, all configurations. Typically the secure boot code runs this before it starts untrusted software.

**Limitations:**

- The lock cannot be released by software; only `i_rst_n_dm` releases it.
- An `ndmreset` from a debugger does not release it, because it does not reset the IP.
- After the lock, halted harts are resumed automatically (REQ-SEC-002).

| No. | Step | Option (M/O) | Interface | CSR | Description |
|---|---|---|---|---|---|
| L01 | Check whether a debugger is attached | O (selected when the policy logs or refuses an attached debugger) | APB read | `rvdbg_sts.dm_active`: read | Lets the boot code record that a debugger was present before the lock |
| L02 | Lock | M | APB write | `rvdbg_lock.lock_set`: write 1 | Sets the lock latch; the debug gate closes |
| L03 | Confirm | M | APB read | `rvdbg_sts`: read `sw_lock` = 1 and `auth_ok` = 0 | Proves that the debugger has lost access |
| L04 | Continue booting | M | N/A: no access to the IP | N/A: no register access | Untrusted software now runs without a debug path |

### 11.3 CSR connection to the design

| Workbook register.field | Direction at the CSR | Design signal | Clock domain of the signal | Behavior notes |
|---|---|---|---|---|
| `rvdbg_version.ver_major`, `rvdbg_version.ver_minor` | Status in | `u_tie_version` (`m_vlsit_tie`, `PARA_TIE_WIDTH` = 32, `PARA_TIE_VALUE` = 0x0001_0000) | None (tie cells) | Library tie cells; no flop (rule R-067) |
| `rvdbg_sts.dbg_en` | Status in | Decoded synchronized `i_ctrl_debug_en` from `u_sec` (1 only for the open code; forced 0 in scan mode) | CLK-DM | Follows the pin 2 cycles later |
| `rvdbg_sts.sw_lock` | Status in | Lock latch `reg_sw_lock` in `u_sec` | CLK-DM | Set by `o_rvdbg_lock_lock_set`, cleared only by RST-DM |
| `rvdbg_sts.dm_active` | Status in | `dmcontrol.dmactive` from `u_dm_ctrl` | CLK-DM | — |
| `rvdbg_sts.auth_ok` | Status in | `dmstatus.authenticated` from `u_dm_ctrl` | CLK-DM | — |
| `rvdbg_sts.any_halt` | Status in | OR of the halted bits of all harts from `u_dm_ctrl` | CLK-DM | Combinational OR of the per-hart `halted` flops (no extra register) |
| `rvdbg_sts.sba_busy` | Status in | `sbbusy` from `u_sba`, including `ENUM_ST_SBA_DRAIN` | CLK-DM | 0 when `PARA_SBA_EN` = 0 |
| `rvdbg_sts.gate_alarm` | Status in | Sticky alarm register `reg_gate_alarm` in `u_sec` (same value as `o_sec_alarm`) | CLK-DM | 0 when `PARA_GATE_HARDEN` = 0 (DEC-022) |
| `rvdbg_lock.lock_set` | Control out (`wo`) and hardware clear | `o_rvdbg_lock_lock_set` sets `reg_sw_lock` in `u_sec`; `i_hw_clr_rvdbg_lock_lock_set` is tied to 0 through `m_vlsit_tie` | CLK-DM | The field reads 0; the latch keeps the lock after a later write of 0 (DEC-008) |
| `rvdbg_auth_cnt.fail_cnt` | Status in | Saturating 16-bit counter `reg_auth_fail_cnt` in `u_sec`, incremented by `i_auth_fail` | CLK-DM | 0 when `PARA_AUTH_EN` = 0; cleared only by RST-DM |
| `rvdbg_irq_raw.conn`, `.disc`, `.auerr`, `.sberr` | Hardware load | `i_hw_we_rvdbg_irq_raw_conn` (and the same port of each field) = event pulse from `u_sec`; `i_hw_wdata_rvdbg_irq_raw_conn` (and each field) = 1 | CLK-DM | One-cycle load of 1 per event; a load wins over a simultaneous software clear, so no event is lost |
| `rvdbg_irq_en.conn`, `.disc`, `.auerr`, `.sberr` | Control out | Masks in `u_sec` | CLK-DM | — |
| `rvdbg_irq_inj.conn`, `.disc`, `.auerr`, `.sberr` | Control out | Rising-edge detector in `u_sec`; the edge is ORed into the event pulse | CLK-DM | Software writes 0 and then 1 for each injection (rule R-040) |
| `rvdbg_irq_sts.conn`, `.disc`, `.auerr`, `.sberr` | Status in | `rvdbg_irq_raw` AND `rvdbg_irq_en`, computed in `u_sec` | CLK-DM | `o_int_rvdbg` is the registered OR of these four bits |

The event sources of `u_sec` are:

- **`conn`:** rising edge of `dmactive`.
- **`disc`:** falling edge of `dmactive`.
- **`auerr`:** `i_auth_fail` while `PARA_AUTH_EN` = 1.
- **`sberr`:** `sberror` changing from 0 to non-zero, reported by `u_dm_ctrl`.

All of these are in CLK-DM, so the CSR needs no synchronizer.

### 11.4 APB access behavior of the CSR

The behavior is that of APB-CSR-Generator with Asynchronous = 0, measured as recorded in `reference/vlsit_csr_generator.md`.

| Case | Behavior |
|---|---|
| Normal read or write | `o_apb_pready` one cycle after the first ACCESS cycle (1 wait state); `o_apb_pslverr` = 0 |
| Write with PSTRB not all ones | `o_apb_pslverr` = 1 and no change, because `i_slverr_en` = 1; 0 wait states |
| Address not word aligned | `o_apb_pslverr` = 1, because `i_slverr_en` = 1; 0 wait states. On a read `o_apb_prdata` keeps the value of the previous read: it is not valid with `o_apb_pslverr` = 1 and software shall not use it |
| Aligned address that is not a register | OKAY; a read returns 0; a write is ignored |
| Non-secure access (PPROT[1] = 1) | Not checked, because `i_protect_en` = 0: the access is performed |
| Reserved bits | Read as 0; writes ignored |
| `wo` field `rvdbg_lock.lock_set` | Reads as 0 |
| Reset | Registers take the workbook reset values at RST-DM: asynchronous assertion, release synchronous to `i_clk_dm` |

## 12. Error handling and recovery

| Error ID | Detection condition | Observable response/status | Interrupt | Clear/recovery | Reset behavior |
|---|---|---|---|---|---|
| ERR-001 | `dmi` scan while a request is outstanding | `dmistat` = 3, op 3 at Capture-DR; the scan is ignored | None | `dtmcs.dmireset` = 1, then repeat with more Run-Test/Idle cycles | Cleared by RST-DMI and `dtmhardreset`; not by TRST* (DEC-035) |
| ERR-002 | Command with unsupported `cmdtype`, `aarsize` (with `transfer` = 1), `regno` range, `aamvirtual` = 1, `aamsize` above `PARA_XLEN`, or Access Memory with `PARA_ABS_MEM_EN` = 0 | `cmderr` = 2, no hart activity | None | Write 1 to `cmderr` | Cleared by RST-DM and RST-SOFT-DM |
| ERR-003 | DMI write of `command`, `abstractcs` or `abstractauto`, or a DMI read or write of `data` or `progbuf`, while `busy` = 1 | `cmderr` = 1 (if it was 0); the access has no effect, except the write-1-to-clear of `abstractcs` (BUG-030) | None | Wait for `busy` = 0, write 1 to `cmderr` | As ERR-002 |
| ERR-004 | Exception in the hart during a command | `cmderr` = 3 | None | Write 1 to `cmderr`; the hart stays halted | As ERR-002 |
| ERR-005 | Command for a hart that is not halted, does not exist, or is unavailable (including in reset) | `cmderr` = 4 | None | Halt the hart, write 1 to `cmderr` | As ERR-002 |
| ERR-006 | Abstract-command timeout (`custom0`) | `cmderr` = 3; the GO flag is cleared; the hart may still be running the command in Debug Mode | None | Write 1 to `cmderr`; then `hartreset` or `ndmreset` to recover the hart | As ERR-002 |
| ERR-007 | Misaligned SBA address | `sberror` = 3, no transaction | `sberr` | Write 1 to `sberror` | Cleared by RST-DM and RST-SOFT-DM |
| ERR-008 | Unsupported SBA size | `sberror` = 4, no transaction | `sberr` | As ERR-007 | As ERR-007 |
| ERR-009 | AXI DECERR on SBA | `sberror` = 2 | `sberr` | As ERR-007 | As ERR-007 |
| ERR-010 | AXI SLVERR on SBA | `sberror` = 7 | `sberr` | As ERR-007 | As ERR-007 |
| ERR-011 | SBA timeout (`custom1`) | `sberror` = 1; `sbbusy` stays 1 until the late response is drained | `sberr` | Wait for `sbbusy` = 0, write 1 to `sberror`; if the response never comes, only RST-DM recovers | As ERR-007 (the drain is not cut by RST-SOFT-DM) |
| ERR-012 | DMI access to `sbaddress` or `sbdata` while `sbbusy` = 1 | `sbbusyerror` = 1; the access has no effect | None | Write 1 to `sbbusyerror` | As ERR-007 |
| ERR-013 | APB partial-strobe write or misaligned address | `o_apb_pslverr` = 1 | None | Software repeats with a full, aligned access | — |
| ERR-014 | Authentication failure | `authenticated` stays 0; `rvdbg_auth_cnt.fail_cnt` + 1 | `auerr` | Software clears the raw bit | Counter cleared only by RST-DM |
| ERR-015 | DMI access while the gate is closed or unauthenticated | Reads 0, writes ignored (REF-001 §3.12) | None | Authenticate, or no recovery while locked | — |
| ERR-016 | Unimplemented DMI address | Reads 0, writes ignored, op 0 | None | None | — |
| ERR-017 | Hart write to a read-only or unmapped debug memory offset | Ignored, OKAY | None | None | — |
| ERR-018 | Gate closed or `authenticated` = 0 while `busy` = 1 | `cmderr` = 3; RESUME flag set for every halted hart | None | Restore the gate, write 1 to `cmderr` | As ERR-002 |
| ERR-019 | Command hart enters reset while the command is busy (`ENUM_ST_CMD_GO` or `ENUM_ST_CMD_EXEC`, BUG-029) | `cmderr` = 3 | None | Write 1 to `cmderr` | As ERR-002 |

Status precedence for simultaneous events:

1. In one cycle, for the command hart, an EXCEPTION write beats a HALTED write, and either write beats a timeout, a gate closure or the entry of the command hart into reset: the command ends by that write (no error for HALTED, `cmderr` = 3 for EXCEPTION). New errors while `cmderr` = 0 rank 1 (busy) > 2 (unsupported) > 4 (not halted) > 3. Only the first non-zero `cmderr` is kept.
2. `sberror` keeps its first non-zero value. In one cycle a bus result beats the size check (4), which beats the alignment check (3).
3. `sbbusyerror` is independent of `sberror`.

## 13. Performance, power, and area

| Metric ID | Metric | Target / limit | Conditions | Measurement method | Hard / goal |
|---|---|---|---|---|---|
| PPA-001 | Maximum frequency of CLK-DM | 800 MHz | CFG-BASE and CFG-MAX, 40 nm low-power library, worst corner of the SoC (ASM-003) | STA with the IP SDC | Hard |
| PPA-002 | Maximum frequency of CLK-TCK | 50 MHz | All configurations | STA with the IP SDC | Hard |
| PPA-003 | Area | About 1 300 flops and 20 kGE (estimate) for CFG-BASE; about 3 500 flops for CFG-MAX, of which about 20 belong to the hardened gate (`PARA_GATE_HARDEN` = 1) | Estimate from the storage of section 10.5 and the registers of section 10.2 | Synthesis cell area | Goal |
| PPA-004 | Dynamic power | Idle when no debugger is connected: only the DMI synchronizers and the hart status synchronizers toggle | CFG-BASE, `dmactive` = 0 | Synthesis power estimate with idle activity | Goal |
| PERF-001 | DMI access rate | 1 access per `dmi` scan pair; about 1.0 M scans per second at TCK = 50 MHz | No busy (f(CLK-DM) ≥ 8 × f(CLK-TCK)) | Simulation and OpenOCD measurement | Goal |
| PERF-002 | SBA read throughput | 1 access per `dmi` scan with `sbreadondata` and `sbautoincrement`: about 4 MB/s with 32-bit accesses at TCK = 50 MHz | AXI read latency below 40 CLK-DM cycles | Simulation | Goal |
| PERF-003 | Group halt latency | The halt request and the trigger pulse come 2 CLK-DM cycles after the registered HALTED event (`o_mem_halted`), 3 cycles after the W handshake; for an input trigger, 4 cycles after an input edge aligned to a CLK-DM edge (2 synchronizer flops + fire register + request register) | `PARA_HALT_GROUP_NUM` > 0 | Simulation (TEST-018) | Hard |

### 13.1 Frequency and combinational logic depth targets

| Target ID | Clock domain | Target frequency (period) | Hard / goal | Usable logic time per stage | Maximum combinational depth per register-to-register stage | Input and output logic budget | Technology basis | Source |
|---|---|---|---|---|---|---|---|---|
| FREQ-001 | CLK-DM | 800 MHz (1.25 ns) | Hard | 1.25 ns − clock-to-Q − setup − uncertainty, about 0.9 ns | 20 FO4 | AXI, APB and hart inputs: at most 6 FO4 of logic before the first flop; all outputs driven directly by flops; named exceptions IOX-001 to IOX-004 below | Technology-independent FO4; 40 nm LP, FO4 about 30 to 40 ps (ASM-003) | User answer 2026-12-12 |
| FREQ-002 | CLK-TCK | 50 MHz (20 ns) | Hard | Full cycle 20 ns for rising-to-rising paths; half cycle 10 ns minus the I/O budget for the falling-edge TDO and update paths | 30 FO4 | TMS and TDI: at most 4 FO4 before the first flop; TDO driven by a falling-edge flop | Technology-independent FO4 | User answer 2026-12-12 |

Measured 2026-12-15 (yosys ltp, generic gate levels, default parameters): CLK-DM 20, CLK-TCK 11. A generic gate level is not an FO4 delay: the value shows that the paths are balanced, not that timing is met. Timing closure needs a mapped netlist and STA with the target library, which have not been run. The count also depends on the ABC recipe. The default recipe of yosys optimizes area and can turn a prefix tree back into a chain, so its value is not a delay estimate for an adder. Measured 2026-12-24 with that recipe and with two delay recipes (`balance; map` and `balance; dch; map`): default parameters 22, 24 and 23 levels; all optional features enabled (CFG-ALT) 38, 27 and 24 levels. With the delay recipes the deepest path is the command decode into `cmderr` in both configurations (DP-004), above the 20-level target; whether it meets FREQ-001 is open until STA is run.

Named exceptions of the input and output rule of FREQ-001. The FO4 numbers are estimates without a library:

| ID | Path | Logic | Estimate | Integration consequence |
|---|---|---|---|---|
| IOX-001 | `i_axi_dmem_arvalid`, `i_axi_dmem_awvalid` -> `o_axi_dmem_awready`, `o_axi_dmem_arready` | Round-robin choice between the two channels in the idle state | About 3 FO4, input to output | No combinational path from READY to VALID in the interconnect; the wrapper of section 6.6 or a register slice breaks the path |
| IOX-002 | `i_axi_dmem_wstrb` -> `o_axi_dmem_wready` (only `PARA_DMEM_WR_SPLIT` = 1) | OR of the strobes of both lanes | About 4 FO4, input to output | As IOX-001 |
| IOX-003 | `i_axi_dmem_wdata`, `i_axi_dmem_wstrb` -> event register of `u_dm_mem` | Strobe mask, zero check of bits 31:5, hart index check | About 8 FO4, input to flop | Input delay budget of these pins is 2 FO4 tighter than the rule |
| IOX-004 | `i_axi_sba_rvalid`, `i_axi_sba_rresp`, `i_axi_sba_rdata`, `i_axi_sba_bvalid`, `i_axi_sba_bresp` -> `sbdata` and `sberror` flops of `u_dm_ctrl` | Lane selection and response decode (DP-006) | About 8 FO4, input to flop | As IOX-003 |

### 13.2 Deep combinational paths and architecture decisions

| Path ID | Block / function | Start register -> end register | Estimated depth (method) | Target | Decision | Latency or interface impact | Requirement |
|---|---|---|---|---|---|---|---|
| DP-001 | `u_dm_ctrl` DMI read multiplexer | DMI request register -> response data register | About 16 FO4: 7-bit decode (3) plus a 64-input 32-bit multiplexer (6 levels × 2) plus gating (1) | FREQ-001 | Meets target; summary inputs are flops (DP-002) | None | REQ-IF-007 |
| DP-002 | `u_dm_ctrl` all/any summaries of `dmstatus` over 32 harts with the hart array mask | Hart state flops -> DMI response register | About 26 FO4 when computed in the read path: mask selection (3), 32-input AND/OR trees (8), plus DP-001 | FREQ-001 | Precompute: the summaries are registered every cycle (DEC-017) | The summaries lag hart events by 1 CLK-DM cycle, which is invisible to the debugger (a DMI access takes more than 5 cycles) | REQ-FUNC-004 |
| DP-003 | `u_dm_mem` read decode | AxADDR register -> RDATA register | About 18 FO4: 12-bit decode (4) plus a 72-word multiplexer (7 levels × 2) | FREQ-001 | Meets target; RDATA is registered (1 cycle read latency) | Included in section 6.3 | REQ-IF-008 |
| DP-004 | `u_dm_ctrl` instruction generation from `command` | DMI request register -> ABSCMD word flops | About 12 FO4: range compare of `regno` (4), opcode multiplexer (4), field insertion (4) | FREQ-001 | Meets target; words are written at command acceptance | None | REQ-FUNC-012 |
| DP-005 | Timeout counters in `u_dm_ctrl` and `u_sba` | Counter flops -> counter flops and error flag | About 14 FO4: 32-bit decrement with carry look-ahead (10) plus zero detect (4) | FREQ-001 | Meets target; zero detect taken from the next-state value (`u_sba` registers a zero flag, `reg_to_zero`, since 2026-12-15) | None | REQ-ERR-003, REQ-ERR-004 |
| DP-006 | `u_sba` byte-lane selection | `i_axi_sba_rdata` pins -> `sbdata` flops of `u_dm_ctrl` (there is no R data register) | About 8 FO4: 8:1 lane multiplexer (3 levels × 2) plus zero extension | FREQ-001 | Meets target | None | REQ-FUNC-020 |
| DP-007 | `u_dm_ctrl` `sbaddress` auto-increment | `sbaddress`, `sbaccess` flops -> `sbaddress` flops | About 14 FO4: size decode (2), 6-level prefix AND of a power-of-two incrementer, toggle (1), register load multiplexer (3) | FREQ-001 | Meets target when written as a prefix incrementer (a generic `+` measured 58 generic gate levels on 2026-12-14; 20 after the change, 2026-12-15) | None | REQ-FUNC-020 |
| DP-008 | `u_dm_ctrl` group halt broadcast over 32 harts | HALTED event -> halt request flops | About 22 FO4: index decode (3), group match of 32 harts (4), 32-input OR per group (8), request merge (4), plus event logic (3) | FREQ-001 | Pipeline: the 32-bit group fire vector is registered (stage 1: event decode and group OR; stage 2: group select of each hart and request merge). Before 2026-12-15 the HALTED event vector was registered instead, which left 22 generic gate levels in stage 2 | The group halt request and the trigger pulse come 2 CLK-DM cycles after the registered HALTED event (`o_mem_halted`), 3 cycles after the W handshake (section 10.3); unchanged by the move | REQ-FUNC-024 |
| DP-012 | `u_dm_ctrl` group resume broadcast over 32 harts | dmcontrol resume write -> RESUME flag and `resumeack` flops of the group | 20 generic gate levels measured on 2026-12-15 (resume-group number decode, OR over the harts, 32:1 select per hart, flag merge) | FREQ-001 | Pipeline: the 32-bit resume group fire vector is registered (stage 1: resume request of the write, group match from the `dmcs2` registers, AND-OR per group; stage 2: group select of each hart and flag merge). It replaces the register of the resume events, so the latency is unchanged | None: group resume one cycle after the resume write, as before (REQ-FUNC-025) | REQ-FUNC-025 |
| DP-013 | `u_dm_ctrl` dmcontrol write to hart state | DMI request register -> RESUME flag, `haltreq`, resume group fire flops | 20 generic gate levels measured on 2026-12-15: address and op decode (5), `hartsel` / `hasel` / hart array mask selection (9), resume request and flag merge (6) | FREQ-001 | Meets the target with no margin; the next step, if STA needs it, is to register the decoded hart selection of the write (one more CLK-DM cycle per DMI write, invisible to the debugger) | None today | REQ-FUNC-001..003 |
| DP-014 | `u_dm_ctrl` Access Memory post-increment (`PARA_ABS_MEM_EN` = 1) | `aamsize` and `data` flops -> `data1` (RV32) or `data3:data2` (RV64) flops | Address logic alone, generic gate levels measured on 2026-12-24 with the delay recipes: 14 to 15 with a generic `+`, 9 as a prefix incrementer; the load multiplexer of `data` follows | FREQ-001 | Prefix incrementer as DP-007 (DEC-039) | None | REQ-FUNC-019 |
| DP-009 | `u_dm_mem` WRAP and INCR burst address | Address register -> address register | About 10 FO4: 12-bit add and wrap mask | FREQ-001 | Meets target | None | REQ-IF-008 |
| DP-010 | `u_dtm` capture multiplexer and shift register | Register flops -> shift register (rising edge) | About 8 FO4 | FREQ-002 | Meets target | None | REQ-IF-001 |
| DP-011 | `u_dtm` TDO path | Shift register bit 0 -> falling-edge TDO flop | 11 generic gate levels measured (IR decode and TDO multiplexer) in half a cycle | FREQ-002 | Meets target | None | REQ-IF-001 |

The SDC and analysis flow are in section 17. Timing closure is claimed only from STA of the synthesized netlist with that SDC.

## 14. RTL implementation contract

### 14.1 Required coding baseline

The VLSIT RTL Design Rules v2 in VLSIT_RTL_Design_Rule.md is the mandatory RTL coding authority (REF-003). The specification and the RTL deliverables comply with it; no project-local RTL exception is added. The key rules are:

- **Files and hierarchy:** one synthesizable module per `.sv` file, with matching module and file names. The top is a structural wrapper.
- **Ports and types:** ANSI ports with `input wire` and `output logic`; unsigned 4-state `logic` vectors.
- **Processes:** `always_comb` and `always_ff`, one clock per process, with separate next-state logic.
- **Parameters:** `parameter logic [31:0] PARA_*` with the three PAR-02 comment lines; derived values are `localparam logic [31:0] LPARA_*`.
- **Reset and CDC:** dedicated reset-synchronizer and CDC modules. A CDC source is registered, with no combinational logic before or between synchronizer stages. Test reset muxes sit only in `m_rvdbg_rst_ctrl`.
- **Not allowed:** packages, interfaces, macros other than the cell-wrapper flow macro, initial blocks, latches, casex.
- **Files and comments:** the file header has the six required fields; RTL comment lines are at most 100 characters.

Specific to this IP:

- **Debug ROM:** a constant `always_comb` case table in `m_rvdbg_dm_mem`, not an initial block or a memory file.
- **TCK falling-edge flops** (TDO, IR and data register update): written as `always_ff @(negedge i_clk_tck ...)` in `m_rvdbg_dtm`, or with `m_vlsit_clk_inv` feeding a rising-edge process (CLK-02 of REF-003). The RTL generator chooses the form that REF-003 allows.

### 14.2 RTL hierarchy

| Module | Responsibility | Parent / instance | Clock/reset domains | Interface | Source | Module specification |
|---|---|---|---|---|---|---|
| `m_rvdbg_top` | Structural top: parameters, ports, interconnect and instances only | — | CLK-TCK, CLK-DM | All ports of section 6.2 | top | This file |
| `m_rvdbg_dtm` | TAP controller, IR, IDCODE, BYPASS, `dtmcs`, `dmi`, DMI request and response control | `m_rvdbg_top/u_dtm` | CLK-TCK | JTAG pins; CDC request source and response destination | new | [M01](modules/M01_m_rvdbg_dtm.md) |
| `m_rvdbg_dm_ctrl` | DM registers, hart control and status, halt groups, abstract command engine, program buffer and data, timeouts, authentication port, SBA register front end | `m_rvdbg_top/u_dm_ctrl` | CLK-DM | DMI request and response; hart signals; debug memory events; SBA command | new | [M02](modules/M02_m_rvdbg_dm_ctrl.md) |
| `m_rvdbg_dm_mem` | AXI4 debug memory subordinate and debug ROM | `m_rvdbg_top/u_dm_mem` | CLK-DM | `i_axi_dmem_*`, `o_axi_dmem_*`; word images and events with `u_dm_ctrl` | new | [M03](modules/M03_m_rvdbg_dm_mem.md) |
| `m_rvdbg_sba` | SBA AXI4 manager | `m_rvdbg_top/u_sba` (generate block `gen_sba` when `PARA_SBA_EN` = 1) | CLK-DM | `o_axi_sba_*`, `i_axi_sba_*`; SBA command and result | new | [M04](modules/M04_m_rvdbg_sba.md) |
| `m_rvdbg_sec` | Input synchronizers, debug gate, software lock, failed-attempt counter, interrupt events and output, CSR status | `m_rvdbg_top/u_sec` | CLK-DM | Security pins, CSR field ports, gate | new | [M05](modules/M05_m_rvdbg_sec.md) |
| `m_rvdbg_rst_ctrl` | Reset controller: TCK reset combination, reset synchronizers, scan bypass | `m_rvdbg_top/u_rst_ctrl` | CLK-TCK, CLK-DM | Reset pins, `i_dft_scan_mode`; synchronized resets | new | [M06](modules/M06_m_rvdbg_rst_ctrl.md) |
| `m_rvdbg_async_dbg` | Debug-block half of the asynchronous wrapper (section 6.6) | Not in `m_rvdbg_top`; instantiated by the SoC | CLK-DM | Bus ports of `m_rvdbg_top`; `cdc_*` channels | new | Section 6.6 |
| `m_rvdbg_async_noc` | NoC-side half: outstanding control and NoC reset handling | Not in `m_rvdbg_top`; instantiated by the SoC | CLK-NOC | AXI4 and APB ports of the NoC; `cdc_*` channels | new | Section 6.6 |
| `m_rvdbg_async_src`, `m_rvdbg_async_dst` | Valid/ready adapters of the IP 011 source and destination halves | Children of both wrapper halves | CLK-DM, CLK-NOC | One channel | new | Section 6.6 |
| `m_rvdbg_dm_top` | DM with a DMI port, generated from `m_rvdbg_top` (section 6.7); the same children without `u_dtm` | Not in `m_rvdbg_top`; instantiated by the SoC | CLK-DMI, CLK-DM | DMI port; ports of `m_rvdbg_top` without JTAG | generated | Section 6.7 |
| `m_vlsit_ahs2_top` | Two-phase handshake crossing (IP 011) | `m_rvdbg_top/u_dmi_req_cdc`, `m_rvdbg_top/u_dmi_resp_cdc` | CLK-TCK, CLK-DM | Section 7.2 | reused | [IP 011 specification](../../../011_Async2PhaseHandshake/spec/VLSIT_ASYNC_2_PHASE_HANDSHAKE_HDS.md) |
| `m_vlsit_csr_rvdbg` | APB CSR block | `m_rvdbg_top/u_csr` | CLK-DM | APB; field ports | generated | [Workbook](VLSIT_RISCV_DEBUG_CSR.xlsx) |
| `m_vlsit_rst_sync` | Reset synchronizer | `m_rvdbg_rst_ctrl/u_rst_sync_tck`, `u_rst_sync_dm` | CLK-TCK, CLK-DM | — | reused | [000_Common README](../../../000_Common/README.md) |
| `m_vlsit_afifo_cell_sync` | One-bit synchronizer cell wrapper | `m_rvdbg_sec/gen_sync_en[*].u_sync`, `gen_sync_hart[*].u_sync_rst`, `gen_sync_hart[*].u_sync_unavail`, `u_sync_ndmrst`, `gen_trigger.gen_sync_trig[*].u_sync` (`LPARA_GATE_W` + 2 × `PARA_HART_NUM` + 1 + `PARA_EXT_TRIGGER_NUM` instances) | CLK-DM | — | reused | [000_Common README](../../../000_Common/README.md) |
| `m_vlsit_tie` | Tie cells | `m_rvdbg_top/u_tie_version`, `u_tie_csr_ctrl`, `u_tie_cdc`, `gen_no_sba.u_tie_sba` (when `PARA_SBA_EN` = 0) | — | — | reused | [000_Common README](../../../000_Common/README.md) |
| `VLSIT_CELL_AND2` | Reset AND cell (R-032) | `m_rvdbg_rst_ctrl/u_dont_touch_rst_and_tck` | Asynchronous reset | — | reused | [000_Common README](../../../000_Common/README.md) |
| `VLSIT_CELL_MUX2` | Scan-bypass reset multiplexer cell (R-032) | `m_rvdbg_rst_ctrl/u_dont_touch_rst_mux_tck`, `u_dont_touch_rst_mux_dm` | Asynchronous reset | — | reused | [000_Common README](../../../000_Common/README.md) |
| `m_vlsit_ahs2_src`, `m_vlsit_ahs2_dst` | Source and destination halves of the crossing (IP 011) | children of `u_dmi_req_cdc` and `u_dmi_resp_cdc` | CLK-TCK, CLK-DM | — | reused | [IP 011 specification](../../../011_Async2PhaseHandshake/spec/VLSIT_ASYNC_2_PHASE_HANDSHAKE_HDS.md) |

The structural top holds no logic. The tie-offs of unused optional outputs, for example the SBA outputs when `PARA_SBA_EN` = 0, are made by `m_vlsit_tie` instances in the top's generate branches.

### 14.3 Synthesis assumptions

| Item | Value / source |
|---|---|
| Top / source file list | `rtl/filelist.f` (compile order, top `m_rvdbg_top`): 000_Common `m_vlsit_tie`, `m_vlsit_afifo_cell_sync`, `m_vlsit_rst_sync`, `VLSIT_CELL_AND2`, `VLSIT_CELL_MUX2`; IP 011 `m_vlsit_ahs2_src`, `m_vlsit_ahs2_dst`, `m_vlsit_ahs2_top`; `m_rvdbg_*.sv`; the generated `csr/m_vlsit_csr_sync.sv` (not elaborated with `PARA_ASYNCHRONOUS` = 0) and `csr/m_vlsit_csr_rvdbg.sv` The wrapper halves have their own list `rtl/filelist_async.f`, read after `filelist.f` |
| Frontend version and options | IEEE 1800-2017; Synopsys Design Compiler or Yosys with the slang frontend for open checks; flow macro `VLSIT_SYNTHESIS` selects the library cells in the cell wrappers |
| Parameters/configuration | CFG-BASE for timing sign-off; CFG-MAX for the worst case |
| Libraries/corners | SoC library; reference 40 nm low-power (ASM-003) |
| Memory flow | No memory macro (section 10.5) |
| Lint rule configuration | VLSIT lint configuration of the RTL skill (`vlsit-rtl-generator`) |
| Redundant logic to keep | With `PARA_GATE_HARDEN` = 1, `set_dont_touch` on the complementary gate registers `reg_gate` and `reg_gate_n`, on the delayed enable sample `reg_debug_en_d`, on the two code comparators that feed them, on the gate output AND and on the lock-code register of `u_sec`, so that synthesis does not merge the redundant copies (DEC-022); in every configuration, `set_dont_touch` on the R-032 reset cells `u_rst_ctrl/u_dont_touch_rst_and_tck`, `u_dont_touch_rst_mux_tck`, `u_dont_touch_rst_mux_dmi` and `u_dont_touch_rst_mux_dm` |

## 15. Verification specification

### 15.1 Scope and strategy

| Level | Environment | Purpose |
|---|---|---|
| Block simulation | SystemVerilog testbench with:<br>- a JTAG bit-bang driver;<br>- a behavioral hart model that runs the protocol of REF-001 A.2 (flag polling, HALTED, GOING, RESUMING, EXCEPTION writes) with programmable delays and exceptions;<br>- an AXI4 memory model with programmable latency, DECERR, SLVERR and no-response;<br>- an APB driver;<br>- an authentication engine model | All REQ-FUNC, REQ-IF and REQ-ERR requirements |
| Integration simulation | `m_rvdbg_top` with the VLSIT CVA6 cluster, executing the real debug ROM | REQ-IF-010, REQ-FUNC-006, DEP-001 |
| Host-software compatibility | Verilator model with a remote-bitbang JTAG server, connected to upstream OpenOCD `ff85231e`. Runs the riscv-tests debug suite (`gdbserver.py`) with GDB (host study) | Proves that standard tools work unchanged |
| Formal | Property checking of the TAP FSM, the DMI crossing protocol, the FSM `cmd` invariants and both AXI4 interfaces | SVA-001 to SVA-012 |
| CDC and RDC | Structural CDC and RDC analysis of section 7.2 | CDC-001 to CDC-004, RDC-001, RDC-002 |
| Lint and synthesis | VLSIT rule checker, lint, synthesis of CFG-BASE, CFG-RV32, CFG-MAX, CFG-MIN | REQ-PARAM-001, REQ-REG-001, PPA |

Every random test logs its seed. A regression runs each test with 10 seeds and the random clock ratios f(CLK-DM)/f(CLK-TCK) of 1, 3, 8 and 16.

### 15.2 Requirement-based test plan

| Test ID | Requirements | Scenario / stimulus | Expected result | Test type | Configuration |
|---|---|---|---|---|---|
| TEST-001 | REQ-IF-001 to REQ-IF-004 | TRST, TMS reset, all TAP transitions, IR scans of every code, IDCODE and BYPASS scans | IEEE state sequence; IDCODE = `PARA_IDCODE`; unknown codes select BYPASS | Directed | All |
| TEST-002 | REQ-IF-005, REQ-IF-007, REQ-PERF-001 | `dtmcs` read, DMI writes and reads of every implemented register at clock ratios 1 to 16 | Correct data; no busy with 2 idle cycles at ratio ≥ 8 | Directed and random | CFG-BASE |
| TEST-003 | REQ-ERR-001, REQ-SEC-001 | DMI access of every address 0x00 to 0x7F | Profile of section 10.2; unimplemented addresses read 0 | Directed | All |
| TEST-004 | REQ-IF-006, DEC-023 | `dmi` scans with too few idle cycles; `dmireset`; Example 1 of section 9 (nop scan, then write scan while busy) | Sticky busy; ignored scans; clear; Example 1: nop scan reads op 3 and leaves `dmistat` = 0, write scan sets `dmistat` = 3, op 0 after `dmireset` | Directed | CFG-BASE |
| TEST-005 | REQ-FUNC-001, REQ-FUNC-002, REQ-IF-010 | Halt of each hart; halt of an unavailable hart; halt request withdrawn | Debug request timing of section 10.3; `allhalted` | Directed | CFG-BASE |
| TEST-006 | REQ-FUNC-003 | Resume of halted and running harts | `resumeack` behavior | Directed | CFG-BASE |
| TEST-007 | REQ-FUNC-012 | Access Register read and write of GPR, CSR, FPR with sizes 2 and 3, `aarpostincrement` | Values transferred; `regno` incremented | Random | CFG-BASE, CFG-RV32 |
| TEST-008 | REQ-FUNC-015 | Hart model raises an exception | `cmderr` = 3 | Directed | CFG-BASE |
| TEST-009 | REQ-FUNC-013, REQ-FUNC-014, REQ-FUNC-016 | Unsupported commands, running hart, accesses while busy | `cmderr` 2, 4, 1; ignored writes | Directed | All |
| TEST-010 | REQ-FUNC-017, REQ-FUNC-018 | `postexec`, `progbuf` sizes 1 and 16, `abstractauto` on progbuf and data | Program buffer and implicit `ebreak` executed | Directed | CFG-BASE, CFG-MAX, CFG-MIN |
| TEST-011 | REQ-FUNC-020, REQ-IF-011 | SBA reads of all sizes with `sbreadonaddr` | AXI single beats with correct AxSIZE; data right-aligned | Random | CFG-BASE, CFG-RV32 |
| TEST-012 | REQ-FUNC-020, REQ-FUNC-023 | SBA writes with auto-increment back to back; access while busy | Correct strobes and addresses; `sbbusyerror` | Random | CFG-BASE |
| TEST-013 | REQ-FUNC-021, REQ-FUNC-022 | Misaligned, unsupported size, DECERR, SLVERR | `sberror` 3, 4, 2, 7; `sberr` event | Directed | CFG-BASE, CFG-RV32 |
| TEST-014 | REQ-ERR-004 | AXI target without response, then late response | `sberror` = 1; drain; `sbbusy` | Directed | CFG-BASE |
| TEST-015 | REQ-ERR-003 | Hart model never writes HALTED; `custom0` = 100 | `cmderr` = 3 after exactly 100 cycles | Directed | CFG-BASE |
| TEST-016 | REQ-FUNC-005, REQ-FUNC-007, REQ-FUNC-009 | `ndmreset` with `resethaltreq`; reset controller model with pending | `havereset`, `ndmresetpending`, halt at reset exit | Directed | CFG-BASE |
| TEST-017 | REQ-FUNC-008, REQ-FUNC-005 | `hartreset` of selected harts, `ackhavereset` | Reset request levels; `havereset` cleared | Directed | CFG-BASE |
| TEST-018 | REQ-FUNC-024, REQ-FUNC-025 | Groups, external trigger in and out, resume group | Halt within 3 cycles; trigger pulses | Directed and random | CFG-BASE, CFG-MAX |
| TEST-019 | REQ-IF-008 | AXI4 bursts FIXED, INCR, WRAP of 1 to 256 beats, all sizes, simultaneous AR and AW | Protocol checker clean; round robin | Random | CFG-BASE, CFG-RV32 |
| TEST-020 | REQ-IF-009 | Writes to ROM, abstract words, progbuf, unmapped offsets | Ignored, OKAY | Directed | CFG-BASE |
| TEST-021 | REQ-SEC-004, REQ-SEC-006 | Engine model with challenge, failure, success | Pulses, counter, `auerr`, `authenticated` | Directed | CFG-MAX |
| TEST-022 | REQ-SEC-001 to REQ-SEC-003 | `i_ctrl_debug_en` = 0; lock while halted and busy | Registers read 0; forced resume; command ends | Directed | CFG-BASE |
| TEST-023 | REQ-REG-002, REQ-REG-003 | Each event and each injection; clear during an event | Interrupt level and raw bits; event kept on collision | Directed | CFG-BASE |
| TEST-024 | REQ-REG-001, REQ-REG-004 | APB access of every register; partial strobe, misaligned | Section 11.4 | Directed | CFG-BASE |
| TEST-025 | REQ-IF-005 | `dtmhardreset` with a response in flight | Response discarded; next access correct | Directed | CFG-BASE |
| TEST-026 | REQ-FUNC-003 | `haltreq` and `resumereq` in one write | Resume ignored | Directed | CFG-BASE |
| TEST-027 | REQ-FUNC-010 | Hart array mask selections and nonexistent harts | `any*`/`all*` summaries | Random | CFG-BASE, CFG-MAX |
| TEST-028 | REQ-FUNC-020 | 8-bit and 16-bit SBA at every byte offset | Byte lanes and strobes | Directed | CFG-BASE, CFG-RV32 |
| TEST-029 | REQ-FUNC-018 | Consecutive `data0` writes with `autoexecdata` | Each write starts a command after the previous one | Directed | CFG-BASE |
| TEST-030 | REQ-RESET-002 | `dmactive` = 0 during a command and during an SBA access | Soft reset; AXI beats complete | Directed | CFG-BASE |
| TEST-031 | REQ-FUNC-019 | Access Memory of all sizes, `aampostincrement`, `aamvirtual` = 1 | Memory accesses; `cmderr` = 2 for virtual | Directed | CFG-MAX |
| TEST-032 | REQ-CLK-001 to REQ-CLK-003, REQ-RESET-001 | Resets of each domain at random times during DMI traffic | No lost or duplicated DMI access after recovery | Random | CFG-BASE |
| TEST-033 | REQ-PARAM-001 | Elaboration of illegal parameter sets | Elaboration stops with a message | Elaboration | — |
| TEST-035 | REQ-DFT-001 | `i_dft_scan_mode` = 1 with `i_ctrl_debug_en` = 1 and a DMI halt request; reset pins toggled in scan mode | Debug gate 0, no hart request; flops reset directly by the pins | Directed | CFG-BASE |
| TEST-036 | REQ-SEC-007 | `PARA_GATE_HARDEN` = 1: every 4-bit value of `i_ctrl_debug_en` and of `i_auth_ok`, and a change from 4'b1010 to 4'b0101 bit by bit | Only 4'b1010 permits debug and authenticates; every intermediate value closes the gate | Directed and random | CFG-MAX |
| TEST-037 | REQ-SEC-008 | `PARA_GATE_HARDEN` = 1: force one gate register, force each lock-code bit, while halted and idle | Alarm within 2 cycles, gate closed, forced resume, `o_sec_alarm` = `rvdbg_sts.gate_alarm` = 1 until RST-DM; with `PARA_GATE_HARDEN` = 0 both stay 0 | Directed with `force` | CFG-MAX, CFG-BASE |
| TEST-038 | REQ-CLK-004 | All directed tests of the DM run through the wrapper, with several CLK-NOC to CLK-DM ratios; random traffic on all channels in a unit testbench of the two halves | Same results as with the synchronous ports; no protocol violation at the NoC ports or at the ports of `m_rvdbg_top` | Directed and random | All |
| TEST-039 | REQ-RESET-003 | NoC reset at random times during debug memory, SBA and APB accesses, and `ndmreset` with halt on reset while a hart polls the debug memory | SBA accesses end with `sberror` = 7 or complete; no stale response; the next access is correct | Directed and random | All |
| TEST-040 | REQ-IF-012, REQ-IF-005, REQ-IF-006 | `m_rvdbg_dtm` with 12 address bits and failed responses that arrive at every TCK cycle around the scans of an earlier busy; `dtmhardreset`, TRST* and the DMI reset; the default parameters with op 2 | No failure lost, none reported twice, operations ignored while sticky; default parameters ignore op 2 | Directed, unit testbench `tb_rvdbg_dtm_err` | FEAT-016 |
| TEST-041 | REQ-IF-013 | All testcases of the IP testbench with `m_rvdbg_dtm` and `m_rvdbg_dm_top` connected by the DMI port | Same results as `m_rvdbg_top` | Directed and random | Configuration `dmi` |
| TEST-034 | All host-visible requirements | OpenOCD `examine`, `halt`, `resume`, `step`, `reset halt`, `load_image`, `verify_image`, `mdw` with SBA, GDB `gdbserver.py` suite | All pass | Integration | CFG-BASE with the CVA6 cluster |

Implementation status 2026-12-15: TEST-034 is not implemented in the testbench (`verification/dv_spec.md` section 12.2); TEST-036 is TC20 and TC32 (2026-12-24); the other tests are merged into TC01 to TC15 and the system tests SYS01 to SYS03.

### 15.3 Assertions and coverage

| Property / coverage ID | Intent | Requirements | Checker / source set | Acceptance criterion |
|---|---|---|---|---|
| SVA-001 | The TAP next state equals the REF-006 Figure 5-1 function of the current state and TMS | REQ-IF-001 | Verification, formal | Proven |
| SVA-002 | `o_jtag_tdo_oe` = 1 only in Shift-IR and Shift-DR | REQ-IF-001 | Verification | Proven |
| SVA-003 | At most one DMI request outstanding; each response matches the request sequence bit | REQ-IF-007 | Verification, formal | Proven |
| SVA-004 | `busy` = 1 if and only if the FSM `cmd` is not idle | Invariant 2 | Verification | Proven |
| SVA-005 | At most one GO flag set, and only while `busy` = 1 | Invariant 3 | Verification | Proven |
| SVA-006 | AXI4 subordinate rules (valid stable until ready, RLAST on beat AxLEN + 1, B after the last W) | REQ-IF-008 | AXI protocol checker | No violation in all tests |
| SVA-007 | AXI4 manager rules and single outstanding | REQ-IF-011 | AXI protocol checker | No violation in all tests |
| SVA-008 | Gate = 0 implies, from the next CLK-DM cycle, `o_ctrl_hart_debug_req`, `o_ctrl_hart_rst_req`, `o_ctrl_ndmreset` and `o_ctrl_ext_trigger` = 0, and no SBA AR or AW handshake starts | REQ-SEC-001 | Verification, formal | Proven |
| SVA-009 | `cmderr` and `sberror` never change from non-zero to another non-zero value | REQ-ERR-002 | Verification | No violation |
| SVA-010 | `o_ctrl_hart_debug_req[i]` = 0 when hart i does not exist | REQ-FUNC-001 | Verification | No violation |
| SVA-011 | The software lock never falls without RST-DM | REQ-SEC-003 | Verification, formal | Proven |
| SVA-013 | With `PARA_GATE_HARDEN` = 1, `o_sec_gate` = 1 implies the synchronized enable equals 4'b1010, the lock code equals 4'b0101 and the alarm is 0; the alarm never falls without RST-DM | REQ-SEC-007, REQ-SEC-008 | Verification, formal | Proven |
| SVA-012 | The APB CSR obeys the APB4 handshake | REQ-REG-001 | APB protocol checker | No violation |
| COV-001 | Every TAP state and transition | REQ-IF-001 | Functional coverage | 100 % |
| COV-002 | Every DMI address read and written, for every `dmistat` value | REQ-IF-006 | Functional coverage | 100 % |
| COV-003 | Every `cmderr` and `sberror` value | REQ-ERR-002 | Functional coverage | 100 % of reachable values |
| COV-004 | `regno` ranges × `aarsize` × `write` × `postexec` | REQ-FUNC-012 | Functional coverage | 100 % |
| COV-005 | AXI burst type × length class × size for the subordinate | REQ-IF-008 | Functional coverage | 100 % |
| COV-006 | Clock ratio bins × DMI busy | REQ-PERF-001 | Functional coverage | All bins hit |
| COV-007 | Code coverage of the RTL | All | Simulator | Line ≥ 95 %, branch ≥ 90 %, toggle ≥ 80 % with written exclusions |

Implementation status 2026-12-15: SVA-004, SVA-005, SVA-008 to SVA-011 and SVA-013 are not implemented yet. The testbench has the protocol checkers J, D, S, A and M; no formal run has been made.

X policy: no X reaches an output after reset. The data words and the program buffer are reset, so no payload is resetless.

### 15.4 Formal, CDC, and RDC

| Analysis | Scope | Assumptions / constraints | Evaluation method |
|---|---|---|---|
| Formal | `m_rvdbg_dtm` TAP and FSM `dmi`; `m_rvdbg_dm_ctrl` FSM `cmd` with an abstract hart; `m_rvdbg_dm_mem` and `m_rvdbg_sba` AXI4 properties; `m_rvdbg_sec` lock | Hart and AXI environments constrained by REF-001 A.2 and REF-007 | Full proof of SVA-001 to SVA-005, SVA-008, SVA-011; bounded proof (depth 40) of the AXI properties |
| CDC | CDC-001 to CDC-006 | Clock groups of EXC-001; bundled-data constraints EXC-002, EXC-003 and EXC-007 | Structural CDC tool: no unsynchronized crossing, no reconvergence, the bundled data stable when the toggle is sampled |
| RDC | RDC-001 to RDC-004; soft resets | Reset relationships of section 7.3 | RDC tool: no asynchronous reset crossing into a domain that is not reset at the same time without a guard |

## 16. DFT and testability

| Topic | Requirement / decision |
|---|---|
| Scan architecture and scan eligibility | Full scan of both domains (user answer 2026-12-12). Every flop is scan eligible, including the synchronizer cells, which keep their cell type |
| Scan/test clocks, controls, reset behavior | `i_clk_dm` and `i_clk_tck` are driven directly by the tester in scan mode. With `i_dft_scan_mode` = 1, `m_rvdbg_rst_ctrl` passes `i_rst_n_dm` and `i_rst_n_tck` AND `i_rst_n_dm` directly to the flops, bypassing the synchronizers (REF-003 RST-04). The scan enable is inserted by the DFT tool |
| Test-mode entry/exit and safe state | `i_dft_scan_mode` = 1 forces the debug gate to 0 in `m_rvdbg_sec`, so no debug access can be made while scan data is loaded (REQ-DFT-001). After a test, RST-DM is asserted before functional use (mandatory, ASM-015) |
| MBIST, memory repair, LBIST | None: no memory macro. The debug ROM is logic |
| Test access, wrappers, test points | The IP TAP is not a boundary-scan TAP (DEC-003). The SoC may place it behind a TAP selector (ASM-006) |
| Clock-gating test enable | No clock gating in the IP |
| ATPG constraints and exclusions | `i_dft_scan_mode` = 1 during ATPG. The falling-edge TCK flops of `m_rvdbg_dtm` are on a separate scan chain or use lock-up latches at the chain boundary |
| DFT insertion architecture and generated test artifacts | Scan insertion by the SoC DFT flow; the IP delivers the scan-mode constraint (`dft/m_rvdbg_top_scan.sdc`) and a list of the falling-edge flops (`dft/negedge_flops.md`) |

## 17. Physical design and timing integration

### 17.1 Timing constraints and budgets

The IP delivers `sdc/m_rvdbg_top.sdc` (REQ-PD-001; not delivered yet: the constraints are in this section 17.1). The SoC integrator supplies the port clocks and the I/O delays of the AXI, APB and hart ports.

#### 17.1.1 Clock and analysis scenarios

| Clock ID | Port / source object | Primary/generated and master | Period, waveform, phase / ratio | Latency / uncertainty / transition | Clock group / mode | Constraint source |
|---|---|---|---|---|---|---|
| CLK-DM | `i_clk_dm` | Primary | 1.25 ns, 50 % duty cycle | Uncertainty 0.1 ns (setup) and 0.05 ns (hold) before CTS; latency by the SoC | Asynchronous to CLK-TCK (EXC-001: max delay 1.25 ns, no hold check); functional mode | `sdc/m_rvdbg_top.sdc` |
| CLK-TCK | `i_clk_tck` | Primary | 20 ns, 50 % duty cycle (40 to 60 % allowed) | Uncertainty 0.5 ns; transition 2 ns at the pad | Asynchronous to CLK-DM (EXC-001); functional mode | `sdc/m_rvdbg_top.sdc` |

Analysis views: setup at the slow corner and hold at the fast corner of the SoC library; functional mode with `i_dft_scan_mode` = 0 (EXC-006); scan mode in the SoC DFT flow.

#### 17.1.2 Interface timing budgets

| Interface / port group | Direction | Reference clock | External min / max delay | Input transition / output load | IP timing budget | Mode / condition | Constraint source |
|---|---|---|---|---|---|---|---|
| `i_jtag_tms`, `i_jtag_tdi` | Input | CLK-TCK rising | 1 ns / 8 ns | 2 ns transition | 10 ns for the pad and up to 4 FO4 of logic | Functional | `sdc/m_rvdbg_top.sdc` |
| `o_jtag_tdo`, `o_jtag_tdo_oe` | Output | CLK-TCK falling (`-clock_fall`) | −1 ns / 8 ns | 10 pF pad load (SoC) | Half cycle minus the pad and the probe setup | Functional | `sdc/m_rvdbg_top.sdc` |
| AXI4, APB, hart and auth ports | Input and output | CLK-DM | Set by the SoC; default 60 % of the period of external delay | SoC | 40 % of the period inside the IP; all outputs come from flops | Functional | SoC SDC; IP default in `sdc/m_rvdbg_top.sdc` |
| Asynchronous inputs of CDC-003 and resets | Input | None | Not timed to a clock | — | Into the first synchronizer flop only | Functional | EXC-004, EXC-005 |

Max transition, max capacitance and max fanout follow the SoC library defaults. The JTAG ports go to the pad ring, and their pad cells are part of the SoC.

#### 17.1.3 Timing exception inventory

| Exception ID | Type / SDC command | From | Through | To | Value and setup/hold/min/max meaning | Mode / condition | Technical rationale |
|---|---|---|---|---|---|---|---|
| EXC-001 | `set_max_delay -ignore_clock_latency` and `set_false_path -hold` | Clock CLK_TCK, clock CLK_DM | — | Clock CLK_DM, clock CLK_TCK | 1.25 ns setup in both directions; no hold check | All | The two clocks are unrelated; every crossing is synchronized (section 7.2). Not `set_clock_groups -asynchronous`: STA tools give clock groups and false paths priority over `set_max_delay`, which would cancel EXC-002 and EXC-003 (corrected 2026-12-15) |
| EXC-002 | `set_max_delay -ignore_clock_latency` (covered by EXC-001) | Payload flops of the source half of `u_dmi_req_cdc` (CLK-TCK) | — | Payload capture flops of the destination half (CLK-DM) | 1.25 ns, setup only | All | Bundled data must arrive before the toggle passes 2 synchronizer stages, which take at least 2 CLK-DM periods |
| EXC-003 | `set_max_delay -ignore_clock_latency` (covered by EXC-001) | Payload flops of the source half of `u_dmi_resp_cdc` (CLK-DM) | — | Payload capture flops of the destination half (CLK-TCK) | 1.25 ns, setup only | All | As EXC-002 (the delay is bounded by the faster clock) |
| EXC-004 | `set_false_path` | Ports `i_ctrl_debug_en`, `i_sts_hart_in_rst*`, `i_sts_hart_unavailable*`, `i_sts_ndmreset_pending`, `i_ctrl_ext_trigger*` | — | First flop of each `m_vlsit_afifo_cell_sync` in `u_sec` | No timing | All | Asynchronous levels with 2-flop synchronizers (CDC-003) |
| EXC-005 | `set_false_path` | Ports `i_rst_n_dm`, `i_rst_n_tck` | — | Asynchronous reset pins of the synchronizer flops in `u_rst_ctrl` | No timing on assertion; recovery and removal of the synchronized resets are checked normally | Functional | Asynchronous assertion, synchronized release (section 7.3) |
| EXC-006 | `set_case_analysis 0` | Port `i_dft_scan_mode` | — | — | Constant 0 | Functional mode only | The scan bypass multiplexers in `u_rst_ctrl` and the gate force are inactive in function |
| EXC-007 | `set_max_delay -ignore_clock_latency` and `set_false_path -hold` | Clock CLK_NOC or CLK_DM | `o_cdc_*` pins of the sending half | Clock of the other half | The smaller of the two clock periods, setup only | All (FEAT-015) | CDC-005 and CDC-006: the payload shall arrive before the toggle has passed 2 synchronizer stages. No `set_clock_groups -asynchronous` between the two clocks, because it has priority over the maximum delay |
| EXC-008 | `set_false_path` | — | `i_rst_n_dm` pins of both wrapper halves | — | No timing on assertion; the synchronized release is checked normally | All (FEAT-015) | RDC-003 |
| EXC-009 | `set_case_analysis 0` | `i_dft_scan_mode` pins of both wrapper halves | — | — | Constant 0 | Functional mode only (FEAT-015) | As EXC-006 |

The commands are in `sdc/m_rvdbg_top.sdc` (Synopsys syntax). The payload registers of EXC-002 and EXC-003 are `u_src/reg_data` and `u_dst/reg_data` of `u_dmi_req_cdc` and `u_dmi_resp_cdc`; EXC-001 has the same value and covers them, so the file needs no cell names that change in synthesis. The earlier text used `-datapath_only`, which is not a Synopsys option (corrected 2026-12-24). The scan-mode constraint is in `dft/m_rvdbg_top_scan.sdc`.

The constraints of the asynchronous wrapper (EXC-007 to EXC-009) are in `sdc/m_rvdbg_async.sdc`. The file is read at the level that contains both halves. None of the files has been run in a timing tool yet.

### 17.2 Physical assumptions

| Topic | Requirement / assumption |
|---|---|
| Hard/memory macros and views | None |
| Floorplan, placement region, pin placement | Soft IP. Place `u_dtm` near the JTAG pads and the rest near the CPU cluster. The DMI crossing is the only long route between the two parts |
| Utilization/congestion target | SoC default |
| Power intent, clock/reset trees | One power domain, always on during debug (section 7.4). CLK-TCK is a small tree from the pad; the falling-edge flops need balanced skew to the rising-edge flops |
| High-fanout controls, physical-only cells | The synchronized resets drive about 1 300 flops (CFG-BASE) and are buffered by CTS-like reset tree synthesis |
| ECO/spare cells | SoC policy |
| Extraction and timing-analysis corners | SoC corners |
| Delivery form: RTL/netlist/hardened layout | Synthesizable RTL with the SDC |

## 18. Security, safety, and reliability

| Topic | Requirement / rationale | Verification method / expected behavior |
|---|---|---|
| Security boundary and threat assumptions | Required. The DM is a privileged agent: a hart in Debug Mode bypasses PMP for the debug window and can access any address, and SBA reaches physical memory. The threat is an attacker with physical JTAG access to a production device. The IP gives three barriers: the life-cycle enable, the software lock and authentication (REQ-SEC-001 to REQ-SEC-006) | TEST-021, TEST-022, SVA-008, SVA-011 |
| Access control / privilege | Required. When the gate is closed, only `dmstatus` and `dmcontrol.dmactive` respond (`authdata` also needs the gate open), and no hart, reset or bus action is possible. SBA uses `PARA_SBA_AXPROT`, so the SoC interconnect can block debugger accesses to secure targets by AxPROT | TEST-003, TEST-022 |
| Secure clearing / zeroization | Required. RST-SOFT-DM clears the data words and the program buffer, so a later session cannot read the values of an earlier one. The authentication data is not kept in the IP: `o_auth_wr_data` carries the `authdata` word only in the cycle of `o_auth_wr_valid` and is 0 otherwise (DEC-034) | TEST-030 |
| Information leakage / side channels | Not addressed beyond the gate. The IDCODE and `dtmcs` stay readable when debug is disabled, as needed for board test; they carry no secret | Inspection |
| ECC/parity and fault detection | Optional (`PARA_GATE_HARDEN` = 1, DEC-022). The IP holds no long-lived data; the debug gate is its only security-critical state. The hardened gate uses 4-bit codes for the enable, the authentication result and the lock (as the multi-bit enables of OpenTitan `rv_dm`) and a complementary register pair with a sticky alarm. A single bit flip or glitch then closes debug instead of opening it. The fault model is one fault at a time: the sticky alarm is one flop, so a second fault that clears it after a first fault has set it is not covered. The duplicated registers need a `dont_touch` constraint (section 14.3) | TEST-036, TEST-037 |
| Safety goal / integrity level | N/A: debug is not a safety function. The IP shall not disturb the harts when no debugger is connected: all hart outputs are 0 while `dmactive` = 0 | TEST-005 |
| Diagnostics, fail-safe state, recovery | Required. The timeouts (REQ-ERR-003, REQ-ERR-004) prevent a hung debug session. The fail-safe state is debug disabled (`i_ctrl_debug_en` = 0 after reset until the life cycle sets it) | TEST-014, TEST-015 |

## 19. Requirement-to-verification traceability

| Requirement ID | RTL module/location | Test/property | Verification method / analysis | Configuration |
|---|---|---|---|---|
| REQ-IF-001 | `m_rvdbg_dtm` FSM `tap` | TEST-001, SVA-001, SVA-002, COV-001 | Simulation, formal | All |
| REQ-IF-002 | `m_rvdbg_dtm`, `m_rvdbg_rst_ctrl` | TEST-001, TEST-032 | Simulation | All |
| REQ-IF-003 | `m_rvdbg_dtm` IR | TEST-001 | Simulation | All |
| REQ-IF-004 | `m_rvdbg_dtm` IDCODE, top parameter check | TEST-001, TEST-033 | Simulation, elaboration | All |
| REQ-IF-005 | `m_rvdbg_dtm` `dtmcs`, FSM `dmi` | TEST-002, TEST-025 | Simulation | All |
| REQ-IF-006 | `m_rvdbg_dtm` `dmi` | TEST-004, COV-002 | Simulation | All |
| REQ-IF-007 | `m_rvdbg_dtm`, `u_dmi_req_cdc`, `u_dmi_resp_cdc`, `m_rvdbg_dm_ctrl` | TEST-002, TEST-032, SVA-003 | Simulation, formal, CDC | All |
| REQ-IF-008 | `m_rvdbg_dm_mem` | TEST-019, SVA-006, COV-005 | Simulation, protocol checker | All |
| REQ-IF-009 | `m_rvdbg_dm_mem` | TEST-020 | Simulation | All |
| REQ-IF-010 | `m_rvdbg_dm_mem` ROM | TEST-005, TEST-034 | Simulation with CVA6 | CFG-BASE |
| REQ-IF-011 | `m_rvdbg_sba` | TEST-011 to TEST-014, SVA-007 | Simulation, protocol checker | `PARA_SBA_EN` = 1 |
| REQ-IF-012 | `m_rvdbg_dtm` `gen_dmi_err` | TEST-040 | Simulation | FEAT-016 |
| REQ-IF-013 | `m_rvdbg_dm_top` | TEST-041 | Simulation, elaboration, lint | FEAT-016 |
| REQ-FUNC-001 | `m_rvdbg_dm_ctrl` hart control | TEST-005, SVA-010 | Simulation | All |
| REQ-FUNC-002 | `m_rvdbg_dm_ctrl` hart status | TEST-005, TEST-006 | Simulation | All |
| REQ-FUNC-003 | `m_rvdbg_dm_ctrl` | TEST-006, TEST-026 | Simulation | All |
| REQ-FUNC-004 | `m_rvdbg_dm_ctrl` summaries | TEST-027 | Simulation | All |
| REQ-FUNC-005 | `m_rvdbg_dm_ctrl` | TEST-016, TEST-017 | Simulation | All |
| REQ-FUNC-006 | Hart (`dcsr.step`) with `m_rvdbg_dm_ctrl` | TEST-034 | Integration | CFG-BASE |
| REQ-FUNC-007 | `m_rvdbg_dm_ctrl` | TEST-016 | Simulation | All |
| REQ-FUNC-008 | `m_rvdbg_dm_ctrl` | TEST-017 | Simulation | All |
| REQ-FUNC-009 | `m_rvdbg_dm_ctrl` | TEST-016 | Simulation | All |
| REQ-FUNC-010 | `m_rvdbg_dm_ctrl` selection | TEST-027 | Simulation | All |
| REQ-FUNC-011 | `m_rvdbg_dm_ctrl` | TEST-003 | Simulation | All |
| REQ-FUNC-012 | `m_rvdbg_dm_ctrl` FSM `cmd`, `m_rvdbg_dm_mem` | TEST-007, COV-004 | Simulation | All |
| REQ-FUNC-013 | `m_rvdbg_dm_ctrl` | TEST-009 | Simulation | All |
| REQ-FUNC-014 | `m_rvdbg_dm_ctrl` | TEST-009 | Simulation | All |
| REQ-FUNC-015 | `m_rvdbg_dm_ctrl`, `m_rvdbg_dm_mem` | TEST-008 | Simulation | All |
| REQ-FUNC-016 | `m_rvdbg_dm_ctrl` | TEST-009, SVA-004 | Simulation | All |
| REQ-FUNC-017 | `m_rvdbg_dm_mem` | TEST-010 | Simulation | All |
| REQ-FUNC-018 | `m_rvdbg_dm_ctrl` | TEST-010, TEST-029 | Simulation | All |
| REQ-FUNC-019 | `m_rvdbg_dm_ctrl` | TEST-031 | Simulation | CFG-MAX |
| REQ-FUNC-020 | `m_rvdbg_sba`, `m_rvdbg_dm_ctrl` | TEST-011, TEST-012, TEST-028 | Simulation | `PARA_SBA_EN` = 1 |
| REQ-FUNC-021 | `m_rvdbg_sba` | TEST-013 | Simulation | `PARA_SBA_EN` = 1 |
| REQ-FUNC-022 | `m_rvdbg_sba` | TEST-013 | Simulation | `PARA_SBA_EN` = 1 |
| REQ-FUNC-023 | `m_rvdbg_dm_ctrl` | TEST-012 | Simulation | `PARA_SBA_EN` = 1 |
| REQ-FUNC-024 | `m_rvdbg_dm_ctrl` groups | TEST-018 | Simulation | `PARA_HALT_GROUP_NUM` > 0 |
| REQ-FUNC-025 | `m_rvdbg_dm_ctrl` groups | TEST-018 | Simulation | `PARA_HALT_GROUP_NUM` > 0 |
| REQ-ERR-001 | `m_rvdbg_dm_ctrl` | TEST-003 | Simulation | All |
| REQ-ERR-002 | `m_rvdbg_dm_ctrl`, `m_rvdbg_sba` | SVA-009, COV-003 | Simulation | All |
| REQ-ERR-003 | `m_rvdbg_dm_ctrl` timeout | TEST-015 | Simulation | All |
| REQ-ERR-004 | `m_rvdbg_sba` timeout | TEST-014 | Simulation | `PARA_SBA_EN` = 1 |
| REQ-SEC-001 | `m_rvdbg_sec` gate, `m_rvdbg_dm_ctrl` | TEST-022, SVA-008 | Simulation, formal | All |
| REQ-SEC-002 | `m_rvdbg_dm_ctrl` | TEST-022 | Simulation | All |
| REQ-SEC-003 | `m_rvdbg_sec` lock | TEST-022, SVA-011 | Simulation, formal | All |
| REQ-SEC-004 | `m_rvdbg_dm_ctrl` authentication port | TEST-021 | Simulation | `PARA_AUTH_EN` = 1 |
| REQ-SEC-005 | `m_rvdbg_dm_ctrl` | TEST-022 | Simulation | `PARA_AUTH_EN` = 0 |
| REQ-SEC-006 | `m_rvdbg_sec` counter | TEST-021 | Simulation | `PARA_AUTH_EN` = 1 |
| REQ-SEC-007 | `m_rvdbg_sec` enable and authentication decode | TEST-036, SVA-013 | Simulation, formal | `PARA_GATE_HARDEN` = 1 |
| REQ-SEC-008 | `m_rvdbg_sec` hardened gate checker | TEST-037, SVA-013 | Simulation with fault forcing, formal | All |
| REQ-REG-001 | `m_vlsit_csr_rvdbg` | TEST-024, SVA-012 | Generator run, simulation | All |
| REQ-REG-002 | `m_rvdbg_sec` events | TEST-023 | Simulation | All |
| REQ-REG-003 | `m_rvdbg_sec` | TEST-023 | Simulation | All |
| REQ-REG-004 | `m_rvdbg_top` `u_tie_version` | TEST-024 | Simulation, lint | All |
| REQ-CLK-001 | `m_rvdbg_top` | TEST-032 | CDC analysis | All |
| REQ-CLK-002 | `u_dmi_req_cdc`, `u_dmi_resp_cdc` | TEST-002, TEST-032 | CDC analysis, simulation | All |
| REQ-CLK-003 | `m_rvdbg_sec` synchronizers | TEST-032 | CDC analysis | All |
| REQ-CLK-004 | `m_rvdbg_async_dbg`, `m_rvdbg_async_noc` | TEST-038 | Simulation, CDC analysis | FEAT-015 |
| REQ-RESET-001 | `m_rvdbg_rst_ctrl` | TEST-032 | Simulation, RDC | All |
| REQ-RESET-002 | `m_rvdbg_dm_ctrl`, `m_rvdbg_sba` | TEST-030 | Simulation | All |
| REQ-RESET-003 | `m_rvdbg_async_noc` | TEST-039 | Simulation, RDC | FEAT-015 |
| REQ-PARAM-001 | `m_rvdbg_top` | TEST-033 | Elaboration | — |
| REQ-PERF-001 | `m_rvdbg_dtm`, `m_rvdbg_dm_ctrl` | TEST-002, COV-006 | Simulation | CFG-BASE |
| REQ-DFT-001 | `m_rvdbg_rst_ctrl`, `m_rvdbg_sec` | TEST-035, DFT rule check | Simulation, DFT tool | All |
| REQ-PD-001 | `sdc/m_rvdbg_top.sdc` | SDC review | Inspection | All |

## 20. Assumptions, dependencies, and decisions

| ID | Type | Assumption / dependency / unresolved decision | Technical impact / version / configuration | Resolution / status |
|---|---|---|---|---|
| ASM-001 | Assumption | `PARA_IDCODE` default 0x0000_0001 is a placeholder (bit 0 = 1, all other fields 0). The integrator sets the version, part number and the JEP106 manufacturer identity (REF-010). The value 0x1000_0CDB proposed in the discussion was withdrawn because its manufacturer field is not a real JEP106 code | IDCODE seen by OpenOCD; a wrong code makes `expected-id` checks fail | Closed by DEC-019 |
| ASM-002 | Assumption | The interconnect routes exactly the 4 KiB debug window to IF-002 at address 0x0000_0000. A burst that crosses the window end wraps inside it | Debug ROM addressing with `x0` offsets (REF-001 A.2) | Matches the VLSIT CPU `DmBaseAddress` = 0x0 (DEP-001) |
| ASM-003 | Assumption | The 800 MHz target assumes a 40 nm low-power library with FO4 of about 30 to 40 ps, as in the VLSIT CPU synthesis | Depth targets of section 13.1 | Confirm with the SoC library |
| ASM-004 | Assumption | The SoC reset controller holds each hart reset for at least 2 CLK-DM periods, so that `i_sts_hart_in_rst` is seen | `havereset` and halt on reset | Integration check |
| ASM-005 | Assumption | An external trigger input pulse lasts at least 3 CLK-DM periods | Missed trigger otherwise | Integration check |
| ASM-006 | Assumption | The IP TAP is alone on the JTAG pins or behind an SoC TAP selector; a boundary-scan TAP, if any, is a separate TAP in the chain | OpenOCD chain description (`irlen 5`) | Integration decision |
| ASM-007 | Assumption | The TAP state machine, IDCODE and BYPASS of IEEE 1149.1-1990 (REF-006) are the same in substance as in IEEE 1149.1-2013, which REF-001 cites | TAP behavior | Closed by DEC-021 |
| ASM-008 | Assumption | `i_ctrl_debug_en` is valid before `i_rst_n_dm` is released and does not change during a session | A change during a session is handled by REQ-SEC-002 but ends the session | Integration check |
| ASM-009 | Assumption | CLK-DM runs and the IP is powered while `rvdbg_sts.dm_active` = 1 | DMI accesses stall (busy) otherwise | Integration check |
| ASM-010 | Assumption | The hart fetches the debug window as non-cacheable memory and its PMP and PMA permit the window in Debug Mode (REF-001 A.2) | Abstract commands fail otherwise | Part of DEP-001 |
| ASM-011 | Assumption | SBA is not coherent with the hart caches; the debugger writes back or invalidates caches through the program buffer when needed (VLSIT CPU review note) | Stale data through SBA | Documented in 11.2.9 |
| DEP-001 | Dependency | Hart integration (VLSIT CVA6 cluster and any other hart):<br>- Sdext with `debug_req` per hart;<br>- `dret`;<br>- halt address 0x800 and exception address 0x808 in the window;<br>- DM base 0x0;<br>- `mhartid` = `PARA_HARTID_BASE` + index;<br>- `dcsr.step`, `dscratch0` and `dscratch1` | REQ-IF-010, REQ-FUNC-006 | Checked against the VLSIT CPU RTL (DEC-020) |
| DEP-002 | Dependency | Triggers are in the hart. The VLSIT CVA6 cluster contains the CVA6 `trigger_module` (instantiated in `csr_regfile.sv`), but both configuration packages of VLSIT_RISCV_CPU c80a1de (`cv64a6_imafdc_sv39_hpdcache_wb_config_pkg.sv`, `cv32a6_imafc_sv32_hpdcache_wb_config_pkg.sv`) set `Sdtrig` = 0 with `SdtrigNrTriggers` = 4 | Without Sdtrig, GDB hardware breakpoints and watchpoints fail; software breakpoints (`ebreak`) still work | Hart feature; not part of this IP. Status 2026-12-15: the VLSIT_RISCV_CPU RV32 profile is being extended with an Sdtrig trigger module (uncommitted); execute triggers work with this DM in the system test SYS03; load watchpoints are blocked by CPU bug BUG-014. Status 2026-12-25: that trigger module was not committed and `Sdtrig` is still 0; a load unit fix for BUG-014 is tested and is on the CPU branch `fix/sdtrig-load-cancel`, not merged. Status 2026-12-26: the load unit fix is merged in VLSIT_RISCV_CPU `main` (c86ee47); `Sdtrig` is still 0. Status 2026-12-30: the designer agreed to enable the triggers. Four `mcontrol6` triggers (execute, load and store address, actions 0 and 1) work with this DM, OpenOCD and GDB (`verification/dv_spec.md` G.12); the changes (BUG-043, BUG-044) are in the RV32 profile of VLSIT_RISCV_CPU (local `main`, commit `34f8d3a`). The pipeline profile and the 64-bit configuration keep `Sdtrig` = 0. TBD-005 is closed |
| DEP-003 | Dependency | Isolation values for harts in a power-down domain (section 7.4) | `unavail` reporting | SoC power intent |
| DEP-004 | Dependency | `m_vlsit_ahs2_top` of IP 011 and the 000_Common library (`m_vlsit_rst_sync`, `m_vlsit_afifo_cell_sync`, `m_vlsit_tie`) at their released versions | CDC structure, cells | Reused as delivered |
| DEP-005 | Dependency | APB-CSR-Generator 3.3 or newer (or 2.7 with the `i_hw_clear_` port name) | CSR RTL generation | Met: generated with APB-CSR-Generator 3.7, commit a5ec92e (see `rtl/csr/CSR_GENERATED.md` for version and commit) |
| DEP-006 | Dependency | SoC reset controller: serves `o_ctrl_ndmreset` and `o_ctrl_hart_rst_req` as level requests, drives `i_sts_ndmreset_pending` and `i_sts_hart_in_rst`, and never resets this IP with them | REQ-FUNC-007, REQ-FUNC-008 | Integration |
| DEP-007 | Dependency | Interrupt controller (PLIC) routes `o_int_rvdbg` | 11.2.3 | Integration |
| DEC-001 | Decision | The DMI registers are not restated: section 10.2 lists only the implemented subset and the constant values, citing REF-001 §3.14. Rule R-016 covers the APB CSRs of the workbook | Single source for DMI behavior | Recorded 2026-12-12 |
| DEC-002 | Decision | The two AXI4 ports carry the interface name after the protocol tag: `i_axi_dmem_*`/`o_axi_dmem_*` and `o_axi_sba_*`/`i_axi_sba_*`. REF-003 PRT-01 does not cover two ports of one protocol; this follows the instance-name rule of NAM-10 | Port names | Recorded 2026-12-12 |
| DEC-003 | Decision | The TAP implements only IDCODE, BYPASS, DTMCS and DMI. It has no boundary-scan register, so the IP alone is not a complete IEEE 1149.1 component | Board test uses a separate boundary-scan TAP | Recorded (user scope "TAP + DTM") |
| DEC-004 | Decision | Hart writes to read-only or unmapped debug memory offsets are ignored with OKAY, not SLVERR | No exception in Debug Mode for a wrong program; the debugger sees no error | Recorded (WF-020 approved 2026-12-12) |
| DEC-005 | Decision | The DMI crossing uses two instances of `m_vlsit_ahs2_top` (request and response) with a sequence bit in each payload. Reasons:<br>- IP 011 has no destination valid output;<br>- its return payload is sampled at the accept edge, before the DM can compute a response.<br>The sequence bit gives the new-word indication. The DMI state on both sides is reset only by the DM reset, so the two sequence bits stay in step; TRST* resets only the TAP (DEC-035, BUG-026) | CDC-001, CDC-002 | Recorded 2026-12-12 (user chose a two-phase handshake) |
| DEC-006 | Decision | DTM details:<br>- `dtmcs.idle` = 2;<br>- `errinfo` = 0 (not implemented);<br>- the DTM never returns op 2;<br>- after `dtmhardreset` with a request outstanding, the DTM waits in `ENUM_ST_DMI_DROP` and discards the response, because the crossing cannot cancel a launched word;<br>- `ENUM_ST_DMI_DROP` has no other exit. A response can be lost only when one side of a DMI crossing is reset without the other, and both sides reset with the DM reset only (BUG-026). An exit in the DTM alone would not recover such a loss: the crossing cannot launch until the lost word is acknowledged, and the next request would reuse the sequence bit of the last response and return stale data (review PB-10, designer decision 2026-12-23: no RTL change). | REQ-IF-005, REQ-PERF-001 | Recorded 2026-12-12 |
| DEC-007 | Decision | Timeouts are in the DMI vendor registers `custom0` (abstract command) and `custom1` (SBA):<br>- 32 bits, in CLK-DM cycles;<br>- reset 0xFFFF_FFFF (the maximum, about 5.4 s at 800 MHz); 0 disables (user answer 2026-12-12: configured through JTAG, default maximum);<br>- on expiry `cmderr` = 3 or `sberror` = 1;<br>- SBA then drains the late response, because AXI cannot cancel a transaction | REQ-ERR-003, REQ-ERR-004 | Recorded 2026-12-12 |
| DEC-008 | Decision | Software lock is sticky until reset (user answer 2026-12-12). The generator has no set-only field type (rule R-049), so the lock is a `wo` field `rvdbg_lock.lock_set` whose output sets a latch in `m_rvdbg_sec`; the hardware clear input is tied to 0 | REQ-SEC-003 | Recorded 2026-12-12 |
| DEC-009 | Decision | When the gate closes (enable 0, lock or authentication lost):<br>- every halted hart gets its RESUME flag;<br>- a running command ends with `cmderr` = 3;<br>- hart, reset and trigger outputs go to 0. | REQ-SEC-001, REQ-SEC-002 | Recorded 2026-12-12 |
| DEC-010 | Decision | `PARA_HARTID_BASE` allows a DM whose harts do not start at `mhartid` 0; the debug ROM subtracts it before writing the hart index | ROM content depends on the parameter | Recorded 2026-12-12 |
| DEC-011 | Decision | Superseded by DEC-028 (2026-12-13). Was: `hartinfo.nscratch` = 1, the ROM keeps `s0` in `dscratch1` and `dscratch0` is free for the debugger | ROM design | Superseded |
| DEC-012 | Decision | `dmstatus.version` = 3 (version 1.0). OpenOCD accepts 2 and 3 (host study, riscv-013.c). Tools that accept only 2 are not supported | Compatibility | Recorded (user answer: spec 1.0 compatible with 0.13.2) |
| DEC-013 | Decision | Not implemented: Quick Access, `keepalive`, `confstrptr`, `stickyunavail`, `relaxedpriv`, `haltsum1` to `haltsum3`, `sbaddress2`, `sbaddress3`, `sbdata2`, `sbdata3` | Smaller DM; within REF-001 options | Recorded 2026-12-12 |
| DEC-014 | Decision | New module `m_rvdbg_rst_ctrl` holds the scan bypass of the reset synchronizers, because REF-003 RST-04 places test reset muxes in a reset-controller module | Six new modules instead of five | Recorded 2026-12-12 |
| DEC-015 | Decision | SBA attributes: AxCACHE = 0000 (Device non-bufferable), so that writes reach their endpoint before the response. AxPROT is set by `PARA_SBA_AXPROT` | Interconnect firewalls can filter debugger accesses | Recorded 2026-12-12 |
| DEC-016 | Decision | Interrupt events `conn`, `disc`, `auerr`, `sberr` and the CSR contents (user answer 2026-12-12: all 5 register groups) | Workbook | Recorded 2026-12-12 |
| DEC-017 | Decision | The all/any summaries of `dmstatus` and `haltsum0` are registered every cycle (DP-002) | 1-cycle lag, not visible through DMI | Recorded 2026-12-12 |
| DEC-018 | Decision | Debug memory layout of section 9: ABSCMD 8 words at 0x320, PROGBUF at 0x340 up to 16 words with the implicit `ebreak` after it, DATA at 0x3C0 | `progbufsize` 1 to 16 with `impebreak` = 1 | Recorded 2026-12-12 |
| DEC-019 | Decision | `PARA_IDCODE` stays a parameter with the default 0x0000_0001 (TBD-001 closed, user answer 2026-12-13). An open IP has no single JEP106 manufacturer identity, so every SoC shall override it with its own version, part number and JEP106 code; the default is only for simulation | IDCODE seen by OpenOCD (`-expected-id`) | Recorded 2026-12-13 |
| DEC-020 | Decision | DEP-001 checked against the VLSIT CPU RTL, commit c80a1de (TBD-002 closed, user answer 2026-12-13: checked from the RTL by the AI agent; the CPU owner may re-confirm):<br>- `DebugEn` = 1, `HaltAddress` = 0x800, `ExceptionAddress` = 0x808, `DmBaseAddress` = 0x0 in both configuration packages;<br>- `debug_req_i` per tile from `i_hart_debug_req`; `dret`, `dcsr.step`, `dscratch0` and `dscratch1` in `csr_regfile.sv`;<br>- `hart_id_i` = tile index 0 to 3 (`m_vlsit_riscv_cpu_tile_array.sv`), so `PARA_HARTID_BASE` = 0 for one cluster;<br>- the execute regions include 0x0 to 0xFFF;<br>- the instruction cache is disabled in Debug Mode (`icache_en_o`);<br>- the data side does not cache the window, because the default cached region is 0x8000_0000 to 0xBFFF_FFFF (ASM-012);<br>- the 32-bit index store of the ROM uses 4 of the 8 strobes of the 64-bit port, which the debug memory honours per byte | REQ-IF-010, ASM-010 | Recorded 2026-12-13 |
| DEC-021 | Decision | The TAP clauses are checked against IEEE 1149.1-1990 only (TBD-003 closed, user answer 2026-12-13). The TAP state machine, IDCODE and BYPASS used here are unchanged in substance in the 2013 revision; its additions (for example initialization data registers and TMP) are not used by this TAP | REF-006 | Recorded 2026-12-13 |
| DEC-022 | Decision | Optional fault-injection hardened gate, `PARA_GATE_HARDEN` (TBD-004 closed, user answers 2026-12-13):<br>- `i_ctrl_debug_en` and `i_auth_ok` are 4 bits; only 4'b1010 opens or authenticates;<br>- the software lock is a 4-bit code: unlocked 4'b0101 at reset, locked 4'b0000;<br>- the gate is held twice, as `reg_gate` and its complement `reg_gate_n`, each from its own comparator;<br>- a non-complementary pair or a lock code outside the two legal values sets the sticky alarm `reg_gate_alarm`, which closes the gate (DEC-009 applies) until RST-DM;<br>- the alarm drives the new output `o_sec_alarm` and the new field `rvdbg_sts.gate_alarm`; it is not an interrupt event;<br>- default 0, so CFG-BASE keeps the 1-bit ports | REQ-SEC-007, REQ-SEC-008; about 20 extra flops | Recorded 2026-12-13 |
| DEC-023 | Decision | The sticky busy `dmistat` = 3 is set at Update-DR, only by a scanned op 1 or 2 while a request is outstanding; a nop scan while busy reads op 3 but does not set the sticky status. Options were: A, Update-DR with op 1 or 2, as section 9 and REQ-IF-006 state; B, every dmi Capture-DR while busy, as WF-004 was drawn and as riscv-dbg does. Answer A (designer, 2026-12-13, RTL generation): it follows REQ-IF-006, lets a debugger poll with nop scans without a dmireset, and OpenOCD handles both. WF-004 redrawn | REQ-IF-006, TEST-004 | Confirmed by the designer |
| DEC-024 | Decision | Debug ROM content (section 9 table): 32 words, XLEN independent, hart index in `s1` = (`mhartid` − `PARA_HARTID_BASE`[4:0]) AND 31, HALTED written once per entry, flags polled with `lbu`; exception entry saves nothing (RTL generation, 2026-12-13) | REQ-IF-010, DEP-001 | Recorded by the RTL author |
| DEC-025 | Decision | `PARA_DMEM_WR_SPLIT` selects the data-word write port: 0 one slice per word (option A), 1 one 32-bit lane per cycle with a W stall (option B). Designer answer 2026-12-13: "a parameter selects option A or B". With option B the two lanes of a 64-bit beat that has strobes in both lanes land in different cycles: data words and hart events of lane 0 take effect 1 CLK-DM cycle after the W handshake, those of lane 1 2 cycles after it; a beat with strobes in one lane keeps 2 cycles (BUG-034, designer decision 2026-12-23: document the latency) | REQ-IF-008, MEM-003 | Confirmed by the designer |
| DEC-026 | Decision | `PARA_DMEM_EVENT_DUAL` selects how two events in one 64-bit beat are reported: 0 lane 0 only, 1 both, with `o_mem_hart_idx_hi`; `u_dm_ctrl` takes HALTED and RESUMING from `i_mem_hart_idx` and GOING and EXCEPTION from `i_mem_hart_idx_hi`. Designer answer 2026-12-13 | OP-018 | Confirmed by the designer |
| DEC-027 | Decision | Hart events are registered in `u_dm_mem` and the hart state in `u_dm_ctrl`, so `dmstatus` and the command FSM see a HALTED, GOING, RESUMING or EXCEPTION write 2 CLK-DM cycles after the W handshake, and data-word writes reach `data0`..`data3` 2 cycles after the W handshake (registered write port of `u_dm_mem`). With `PARA_DMEM_WR_SPLIT` = 1 lane 0 of a 64-bit beat with strobes in both lanes is one cycle earlier (DEC-025). WF-005 and WF-006 were redrawn on 2026-12-15; WF-007, -008, -016, -017, -018, -021, -023, -027, -029, -030, -031 were aligned to the RTL on 2026-12-15. WF-020 was redrawn from simulation on 2026-12-15 (TBD-006 closed) | OP-018, REQ-FUNC-001 | Recorded by the RTL author |
| DEC-028 | Decision | Access Memory writes need two scratch registers: the ROM also keeps `s1` in `dscratch0`, `hartinfo.nscratch` = 0, and no `dscratch` register is free for the debugger; OpenOCD still works through `dataaccess` = 1. While a hart is halted, `dscratch0` and `dscratch1` hold the saved `s1` and `s0`: an abstract write of `dscratch0` or `dscratch1` replaces that copy, and the hart resumes with the written value in `s1` or `s0`. Designer answer 2026-12-13: "use dscratch0 too". Supersedes DEC-011 | REQ-FUNC-019, REF-001 §3.14.3 | Confirmed by the designer |
| DEC-029 | Decision | The REQ-PARAM-001 configuration check uses `$fatal` inside the `VLSIT_SYNTHESIS` simulation branch (rule SCP-03, P14): simulation, lint and elaboration without the macro stop on an illegal configuration; synthesis flows skip the check | REQ-PARAM-001 | Recorded by the RTL author |
| DEC-030 | Decision | `i_auth_fail` is not a port of `u_dm_ctrl`: only `u_sec` uses it (REQ-SEC-006) | M02 section 6 | Recorded by the RTL author |
| DEC-031 | Decision | CLK-DM logic depth closure (FREQ-001, R-104): the `sbaddress` auto-increment is a prefix incrementer (DP-007), the `u_sba` timeout uses a registered zero flag (DP-005) and the group-halt pipeline register holds the group fire vector instead of the HALTED events (DP-008). Second step (designer request "pipeline it", 2026-12-15): the resume-group fire vector is registered in place of the resume events (DP-012), and the `u_sba` response-done term uses RVALID / BVALID in RD_DATA / WR_RESP, where the ready is 1, so the ready logic is off the timeout and error path. No cycle of any port changes. Measured with `vlsit_logic_depth.py` (default parameters): 58 generic gate levels before, 20 after (target 20); the deepest path is now DP-013 | `m_rvdbg_dm_ctrl.sv`, `m_rvdbg_sba.sv`; section 13.2 | Recorded 2026-12-15 (designer request "fix the open issues") |
| DEC-032 | Decision | RTL corrections of 2026-12-15 (designer request to fix BUG-019 and BUG-021): (1) a DMI write of `command` while `cmderr` ≠ 0 is ignored and does not replace the stored command (REF-001 §3.14.7), so auto-execute re-runs the last accepted command; (2) the RESUME flag of hart i is cleared while hart i is in reset, so a later halt does not resume from a stale flag (TOP 5.4 invariant 4). No port, latency or CSR change. Test TC16. `verification/bug_report.md` BUG-019, BUG-021 | `m_rvdbg_dm_ctrl.sv`; sections 5.4, 10.1 | Recorded 2026-12-15 (designer request) |
| DEC-033 | Decision | Interfaces kept as they are (designer answer 2026-12-15): every port stays on the TOP in every configuration, and whether the SBA manager (IF-003), the CSR port (IF-004), the external triggers (IF-007) and the authentication port (IF-008) are connected is the decision of the system integration engineer. Section 6.5 gives the tie-off of each unused interface and its effect; IF-002 (debug memory) stays mandatory | Sections 6.1, 6.5 | Recorded 2026-12-15 (designer request) |
| DEC-034 | Decision | RTL corrections of 2026-12-15 (designer accepted the recommendation for BUG-020, BUG-022, BUG-023, BUG-024): (1) no hart debug request while `dmactive` = 0, and the pending halt on reset is cleared and not armed while `dmactive` = 0; `resethaltreq` itself is still kept (REF-001 §3.14.2); (2) `dmcs2.hgselect` reads 0 when `PARA_EXT_TRIGGER_NUM` = 0 (REF-001 §3.14.17); (3) `o_auth_wr_data` is 0 outside the strobe cycle, so the key is not kept in the IP (section 18); (4) BUG-024: the RTL is kept, section 9 describes the `sbaddress1` bits above `PARA_AXI_ADDR_W`. No port, latency or CSR change. Test TC17 | `m_rvdbg_dm_ctrl.sv`; sections 6.2, 7.3, 9, 18 | Recorded 2026-12-15 (designer request) |
| DEC-035 | Decision | RTL corrections of 2026-12-23 (designer request "Fix PB-01 to PB-08 in the RTL" after the implementation review of 2026-12-22, with option choices for BUG-026, BUG-028 and BUG-030): (1) BUG-026: a DMI reset (`i_rst_n_dm` released in CLK-TCK, new `u_rst_ctrl` output `o_rst_n_dmi_sync`, new `u_dtm` input `i_rst_n_dmi`) resets the DMI path of the DTM and the CLK-TCK halves of both DMI crossings; TRST* resets only the TAP; a sticky `dmistat` survives TRST* and is cleared by `dmireset` or `dtmhardreset`; (2) BUG-027: with `PARA_GATE_HARDEN` = 1 the gate output is `reg_gate` AND NOT `reg_gate_n` AND NOT alarm; (3) BUG-028: with `PARA_GATE_HARDEN` = 1 the synchronized enable must be 4'b1010 in two consecutive cycles (`reg_debug_en_d`), one more CLK-DM cycle of opening latency; (4) BUG-029: a reset of the command hart ends the command in GO as in EXEC (cmderr 3); (5) BUG-030: a write of `abstractcs` while busy sets cmderr 1; its write-1-to-clear is not blocked, which keeps the CLK-DM logic depth at 20 levels (designer choice); (6) BUG-031: the fields of a `dmcontrol` write with `dmactive` = 0 other than `dmactive`, `hartsel` and `hasel` are ignored; (7) BUG-032: an unavailable hart is not reported halted; (8) BUG-033: the elaboration check covers the `PARA_HARTID_BASE` range and computes the sum in 33 bits. New port of `m_rvdbg_rst_ctrl` and `m_rvdbg_dtm` only; no top-level port or CSR change. Tests TC18 to TC24 | `m_rvdbg_rst_ctrl.sv`, `m_rvdbg_dtm.sv`, `m_rvdbg_sec.sv`, `m_rvdbg_dm_ctrl.sv`, `m_rvdbg_top.sv`; sections 3, 7, 8, 10, 12, 14, 20; M01, M02, M05, M06 | Recorded 2026-12-23 (designer request) |
| DEC-036 | Decision | Asynchronous wrapper (designer choice 2026-12-23: connection through the NoC): two halves around the unchanged `m_rvdbg_top`; one 2-phase channel per AXI channel (IP 011) and the split APB bridge (IP 005) instead of asynchronous FIFOs, because the debug traffic is low and a 2-phase channel has the fewest wires with a timing relation; both halves reset by the DM reset only, and the NoC reset used as a status | `m_rvdbg_async_*.sv`, `filelist_async.f`, `sdc/m_rvdbg_async.sdc`; sections 3, 4, 6.6, 7, 14, 15, 17, 19 | Recorded 2026-12-23 (designer request) |
| DEC-037 | Decision | RTL corrections of 2026-12-23, second batch (review PB-12 to PB-16, designer approval of the fix plan): (1) `dtmhardreset` clears the DTM copies of address, data, op and response (BUG-035); (2) the `hgwrite` target uses the effective `hgselect` (BUG-036); (3) a hart event needs byte 0 of its word strobed (BUG-037); (4) the unused codes of FSM `dmi`, `cmd` and `sba` behave as IDLE in every output, not only in the next state (BUG-038); (5) `sbaccess` and `sbautoincrement` are captured when an SBA access starts (BUG-039) | REQ-IF-005, REQ-IF-008, REQ-FUNC-020 | Approved by the designer 2026-12-23 |
| DEC-038 | Decision | Closure of the remaining items of the implementation review of 2026-12-22 (PB-17 to PB-19, F-01 to F-16): specification wording, `sdc/m_rvdbg_top.sdc`, lint and elaboration scripts, `rtl/filelist_syn.f`, the `dft` files, TC32. RTL changes without a change of behavior, for lint only: local declarations in `m_rvdbg_dm_mem` and `m_rvdbg_dm_ctrl`, trigger loops over `LPARA_EXT_TRIGGER_W`, SBA address of `PARA_AXI_ADDR_W` bits. PB-18: no RTL change; the SoC resets the DM after scan (ASM-015). Not done: CDC and RDC tools, STA, netlist simulation, formal, OpenOCD | F-01 to F-16, PB-17 to PB-19 | Approved by the designer 2026-12-24 |
| DEC-039 | Decision | The Access Memory post-increment is a prefix incrementer of 6 AND levels, the structure of DP-007 (DP-014). The function is unchanged for aligned and misaligned addresses: the 64-bit sum is proven by SAT, and `m_rvdbg_dm_ctrl` is proven equivalent to the former RTL for RV64 and RV32 with Access Memory and for RV64 without it (yosys). Correction of the reason: the 70 levels reported earlier for CFG-ALT came from the area recipe of the measurement; with a delay recipe the former `+` was not the deepest path, so the change adds margin on this path and does not change the depth of the IP (section 13.1). Cost: about 100 to 175 generic cells in CFG-ALT with the delay recipes | `m_rvdbg_dm_ctrl.sv`; section 13.2; TC12 extended | Recorded 2026-12-25 (designer request in chat) |
| DEC-040 | Decision | Support for a debug network with several DMs (designer request 2026-12-29): (1) `m_rvdbg_dtm` has the parameters `PARA_DMI_ABITS` and `PARA_DMI_ERR_EN`; with the defaults it is proven equivalent to the former RTL (yosys, 266 of 266 equivalence cells); (2) a failure is held until a `dmi` scan has shown it, so that a `dmireset` for an earlier busy cannot hide it; (3) new module `m_rvdbg_dm_top`, generated from `m_rvdbg_top`, instead of an option in `m_rvdbg_top`, because constraints, DFT lists and testbenches use the hierarchy of `m_rvdbg_top`. No change of `m_rvdbg_top` | REQ-IF-005, REQ-IF-006, REQ-IF-012, REQ-IF-013; sections 6.7, 8, 14.2; TEST-040, TEST-041 | Recorded 2026-12-29 (designer request) |
| TBD-006 | Closed 2026-12-15 | Redraw WF-005, WF-006 (2-cycle event latency, DEC-027) and WF-020 (WREADY in the cycle after AW, BVALID one cycle later) from simulation: done, WaveJSON and SVG updated; the inline WaveDrom blocks of section 10.3 (WF-001, WF-005, WF-006, WF-019, WF-020) were also replaced by the content of their WaveJSON files on 2026-12-15 | Waveforms of section 10.3 | RTL author |
| ASM-012 | Assumption | The SoC address-region table of the VLSIT CPU (`PARA_ADDR_REGION_*`, type 0 = cached) does not mark the debug window 0x0 to 0xFFF as cached | A cached window would make the hart read stale flags | Integration check (DEC-020) |
| ASM-013 | Assumption | FEAT-015: `i_rst_n_noc` comes from a CLK-NOC flop, stays low for at least 4 CLK-NOC cycles, and CLK-NOC runs during the NoC reset and while a debugger is connected | A shorter reset can be missed by the wrapper; without CLK-NOC no hart can enter or leave Debug Mode | Integration check |
| ASM-014 | Assumption | All configurations: `i_rst_n_dm` is asserted only together with the CPUs and the NoC (power-on or system reset) | A DM reset alone drops the accesses in flight, and their managers wait for a response that does not come. A hart that was halted stays in the park loop; it writes HALTED only when it enters the loop, so the DM reports it as running and cannot halt or resume it until the hart is reset | Integration check |
| ASM-015 | Assumption | The SoC asserts `i_rst_n_dm` after every use of `i_dft_scan_mode` = 1 and before functional use, because scan can leave any value in the software lock, the gate registers and the alarm register | Without this reset the debug port can be left unlocked after a test (review PB-18) | Integration check |
| TBD-005 | Closed item (2026-12-30) | The VLSIT CPU configuration enables Sdtrig (`Sdtrig` = 1 with `mcontrol6`) so that GDB hardware breakpoints and watchpoints work (DEP-002). Status 2026-12-15: the VLSIT_RISCV_CPU RV32 profile is being extended with an Sdtrig trigger module (uncommitted); execute triggers work with this DM in the system test SYS03; load watchpoints are blocked by CPU bug BUG-014. Status 2026-12-25: that trigger module was not committed and `Sdtrig` is still 0; a load unit fix for BUG-014 is tested and is on the CPU branch `fix/sdtrig-load-cancel`, not merged. Status 2026-12-26: the load unit fix is merged in VLSIT_RISCV_CPU `main` (c86ee47); `Sdtrig` is still 0. Status 2026-12-30: the designer agreed to enable the triggers. Four `mcontrol6` triggers (execute, load and store address, actions 0 and 1) work with this DM, OpenOCD and GDB (`verification/dv_spec.md` G.12); the changes (BUG-043, BUG-044) are in the RV32 profile of VLSIT_RISCV_CPU (local `main`, commit `34f8d3a`). The pipeline profile and the 64-bit configuration keep `Sdtrig` = 0. TBD-005 is closed | Debug feature set of the SoC, not this IP | CPU owner |

## 21. Glossary

| Term / acronym | Definition |
|---|---|
| Abstract command | DM operation started by a write of `command`: Access Register, Quick Access or Access Memory (REF-001 §3.7) |
| AXI4 | Advanced eXtensible Interface 4 (REF-007) |
| APB | Advanced Peripheral Bus |
| CDC / RDC | Clock-domain crossing / reset-domain crossing |
| CSR | Control and Status Register; here the APB registers of the workbook, or a hart CSR when stated |
| Debug gate | Internal signal of `m_rvdbg_sec`: 1 when `i_ctrl_debug_en` holds the open value (1, or 4'b1010 when `PARA_GATE_HARDEN` = 1), the software lock is 0, the gate alarm is 0 and scan mode is off |
| Gate alarm | Sticky fault flag of the hardened gate (`PARA_GATE_HARDEN` = 1): set when the complementary gate registers agree or the lock code is corrupted; drives `o_sec_alarm` and `rvdbg_sts.gate_alarm` |
| Debug memory | The 4 KiB window served by `m_rvdbg_dm_mem` (section 9) |
| DM | Debug Module (REF-001 ch.3) |
| DMI | Debug Module Interface between the DTM and the DM |
| DTM | Debug Transport Module; here the JTAG DTM (REF-001 §6.1) |
| Execution-based DM | A DM that makes the hart execute instructions from the debug memory to perform commands (REF-001 A.2) |
| FO4 | Delay of an inverter driving four copies of itself |
| Hart | Hardware thread of a RISC-V core |
| JEP106 | JEDEC manufacturer identification code used in IDCODE |
| OpenOCD | Open On-Chip Debugger |
| SBA | System Bus Access (REF-001 §3.10) |
| TAP | Test Access Port (REF-006) |
| TCK, TMS, TDI, TDO, TRST* | JTAG clock, mode select, data in, data out, reset |

## 22. References used to shape this template

These sources informed the document organization. The exact normative documents are listed in [Normative references](#21-normative-references); this template does not replace them.

1. Arm, *Introducing the Arm architecture*: distinguishes architecture specifications, product-specific Technical Reference Manuals (TRMs), and Configuration/Integration Manuals (CIMs), with CIMs aimed at SoC integration.
   [developer.arm.com/-/media/Arm%20Developer%20Community/PDF/Learn%20the%20Architecture/Introducing%20the%20Arm%20architecture.pdf](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/Learn%20the%20Architecture/Introducing%20the%20Arm%20architecture.pdf)
2. Arm, *CoreLink SIE-200 System IP for Embedded Technical Reference Manual*, DDI 0571: functional-description example includes function, port list, bus properties, and read/write timing.
   [developer.arm.com/documentation/ddi0571/latest/functional-description/ahb5-to-internal-sram-interface-module](https://developer.arm.com/documentation/ddi0571/latest/functional-description/ahb5-to-internal-sram-interface-module)
3. Synopsys, *DesignWare DW_axi IP Directory*: lists Databook, Installation Guide, Release Notes, and User Guide as distinct documents.
   [synopsys.com/dw/ipdir.php?c=DW_axi](https://www.synopsys.com/dw/ipdir.php?c=DW_axi)
4. Synopsys, *Using DW_ahb_dmac in an AXI Subsystem*: references Databook functional-description and integration-considerations chapters; discusses configuration, interface propagation, subsystem connections, clock assumptions, performance/area trade-offs, and integration.
   [www.synopsys.com/dw/dwtb/ahb_dmac/ahb_dmac.html](https://www.synopsys.com/dw/dwtb/ahb_dmac/ahb_dmac.html)
5. Synopsys, *What Is Static Timing Analysis?*: overview of static timing analysis and definitions of false-path and multicycle-path concepts.
   [www.synopsys.com/glossary/what-is-static-timing-analysis.html](https://www.synopsys.com/glossary/what-is-static-timing-analysis.html)
