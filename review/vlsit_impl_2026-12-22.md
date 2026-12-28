# Implementation review of m_rvdbg_top (030_RISCV_Debug) - 2026-12-22

Specification `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` v0.2 and the module specifications M01-M06, RTL at commit c6e1594 (last RTL change 4f5a5fe, 2026-12-15), verification evidence of the same commit. Companion bilingual report: `REVIEW_RVDBG_IMPL.md`. Severity scale of this file: High = Major, Medium = Minor, Low = Observation.

## 1. Summary

| Item | Value |
|---|---|
| Design | `m_rvdbg_top` |
| Review | Implementation review (specification vs RTL, with evidence) |
| Date | 2026-12-22 |
| Review items | 32 |
| Items with issues | 16 |
| Potential bugs | 19 |
| Findings | 16 |
| Critical | 0 |
| High | 3 |
| Medium | 9 |
| Low | 4 |
| Waivable | 0 |
| Fixable | 16 |
| Engineer confirmed | 35 |
| Pending confirmation | 0 |
| Weighted score | 3.10 / 5 |
| Verdict | Conditional |

**Verdict: Conditional.** The RTL implements the specification closely: 115/115 ports and 18/18 parameters match, 61 requirements were traced (47 match), and the regression passes 170/170 runs with 15/15 injected faults detected. Three High potential bugs block integration sign-off: a stale DMI response after a TRST-only reset (PB-01, confirmed on the full testbench), and two defects of the optional hardened debug gate (PB-02, PB-03). No SDC, CDC, RDC, formal or synthesis evidence exists (F-02).

| Potential bugs by severity | Count |
|---|---|
| High | 3 |
| Medium | 8 |
| Low | 8 |

## 2. Review items

Every review point is checked one by one. Each item names its scope, the behaviour analysed from the RTL, what is expected, the result and the related IDs.

| Item | Title | Result | Related |
|---|---|---|---|
| RI-01 | TAP controller, instruction register, IDCODE, BYPASS and TDO timing | pass | none |
| RI-02 | dtmcs, dmi register, sticky busy and FSM dmi (dmireset, dtmhardreset, DROP) | issue | PB-01, PB-10, PB-12, F-11 |
| RI-03 | DMI clock-domain crossing and exactly-once delivery across resets | issue | PB-01, PB-09, F-01, F-02, F-06 |
| RI-04 | Reset controller, reset distribution and scan bypass | pass | none |
| RI-05 | Clock domains and synchronizers of the asynchronous inputs | pass | F-02 |
| RI-06 | Top port list, parameters, localparams and elaboration checks | issue | PB-08, F-05, F-10 |
| RI-07 | DMI request decode, response and unimplemented addresses | pass | none |
| RI-08 | dmcontrol writes, dmactive, hartsel, hasel and the hart array mask | issue | PB-06, F-07 |
| RI-09 | dmstatus summaries and haltsum0 | issue | PB-07, F-07 |
| RI-10 | haltreq, resumereq and the halted status timing | pass | none |
| RI-11 | havereset, ackhavereset, hartreset, ndmreset and halt on reset | pass | none |
| RI-12 | Command decode, cmderr priority and busy errors | issue | PB-05, F-07 |
| RI-13 | Access Register program generation, postexec, aarpostincrement and single step | pass | none |
| RI-14 | FSM cmd end conditions, GO flag and the custom0 timeout | issue | PB-04, F-07 |
| RI-15 | Program buffer, implicit ebreak and abstract auto-execute | pass | none |
| RI-16 | Access Memory command | pass | none |
| RI-17 | Halt and resume groups and external triggers | issue | PB-13 |
| RI-18 | AXI4 debug memory subordinate: arbitration, handshakes, bursts and memory map | pass | F-09 |
| RI-19 | Debug ROM park loop, flags and WHERETO | pass | none |
| RI-20 | Hart event decode and data-word writes, PARA_DMEM_WR_SPLIT and PARA_DMEM_EVENT_DUAL | issue | PB-11, PB-14, F-13 |
| RI-21 | SBA manager AXI protocol, response mapping and FSM sba | issue | PB-15 |
| RI-22 | SBA register front end: size and alignment checks, sbbusyerror, auto-increment | issue | PB-16, F-13 |
| RI-23 | SBA timeout (custom1) and drain of the late response | pass | F-13 |
| RI-24 | Debug gate, software lock, authentication and DEC-009 clean-up | pass | F-12 |
| RI-25 | Fault-injection hardened gate (PARA_GATE_HARDEN = 1) | issue | PB-02, PB-03, PB-17, F-03, F-12 |
| RI-26 | Failed-attempt counter, interrupt events and the interrupt output | pass | none |
| RI-27 | APB CSR block, register map and version | issue | PB-19 |
| RI-28 | Scan mode and security state | issue | PB-18, F-15 |
| RI-29 | DMI response latency | pass | none |
| RI-30 | SDC and timing integration | not-assessable | F-02, F-08 |
| RI-31 | Lint and elaboration evidence of the current RTL | issue | F-04, F-05 |
| RI-32 | Verification evidence, traceability and regression quality | issue | F-03, F-06, F-16 |

### RI-01 TAP controller, instruction register, IDCODE, BYPASS and TDO timing

- Scope: REQ-IF-001, REQ-IF-002, REQ-IF-003, REQ-IF-004; FEAT-001; section 10.1 FSM tap
- RTL: `rtl/m_rvdbg_dtm.sv:62-79`, `rtl/m_rvdbg_dtm.sv:129-175`, `rtl/m_rvdbg_dtm.sv:179-215`, `rtl/m_rvdbg_dtm.sv:345-368`, `rtl/m_rvdbg_top.sv:347`
- Behaviour: Reset: `i_rst_n_tck` (synchronized TCK reset) clears the 4-bit TAP state to Test-Logic-Reset and the IR shift stage and parallel IR to 00001 (IDCODE). Normal flow: the 16 next-state assignments (dtm.sv:132-163) match the 26 rows of the section 10.1 table and IEEE 1149.1 Figure 5-1; five TMS = 1 edges reach TLR from any state, worst case from Shift-DR. Capture-IR loads 00001, Update-IR loads the IR on the falling edge; only 0x01, 0x10 and 0x11 select a register, every other code (0x00, 0x1F included) selects BYPASS, whose flop captures 0. IDCODE captures PARA_IDCODE and shifts LSB first; the bit-0 check is a $fatal in the top (sim branch only, documented R-011 deviation). TDO and TDO_OE are falling-edge flops, OE only in Shift-IR/Shift-DR, TDO 0 when disabled, no combinational TDI-to-TDO path. Reduced-model scans returned IDCODE 0x00000001 and BYPASS 0100 as expected.
- Expected: IEEE 1149.1 TAP, 5-bit IR with IDCODE after reset and on Capture-IR, BYPASS for unimplemented codes, TDO only on the falling edge.
- Result: `pass`
- Related: none

### RI-02 dtmcs, dmi register, sticky busy and FSM dmi (dmireset, dtmhardreset, DROP)

- Scope: REQ-IF-005, REQ-IF-006, REQ-PERF-001 (capture value); DEC-006, DEC-023; section 7.3 RST-SOFT-DTM
- RTL: `rtl/m_rvdbg_dtm.sv:219-230`, `rtl/m_rvdbg_dtm.sv:232-263`, `rtl/m_rvdbg_dtm.sv:265-303`, `rtl/m_rvdbg_dtm.sv:305-341`
- Behaviour: dtmcs captures {errinfo 0, idle 2, dmistat, abits 7, version 1} = 0x00002071 with dmistat 0 (confirmed in the reduced-model scan). The dmi Capture-DR loads {address, response data, op} where op = sticky dmistat if non-zero, else 3 while outstanding (WAIT or DROP), else 0; dmistat only ever holds 0 or 3, so status 2 is never returned. At Update-DR an op 1 or 2 while outstanding sets dmistat = 3 and does not launch; nop and op 3 never set it; op 3 is a nop. FSM dmi: IDLE->WAIT on launch (seq toggled, payload registered at the falling edge), WAIT->IDLE on a level match of the response seq, WAIT->DROP on dtmhardreset (which beats a same-edge response), DROP->IDLE on the next match without storing. Boundary: DROP has no exit if the response never comes (PB-10); dtmhardreset leaves the address and data registers (PB-12); after a TRST-only reset the level match accepts a stale word (PB-01).
- Expected: REF-001 section 6.1.4/6.1.5 and REQ-IF-005/006: version 1, abits 7, idle 2, dmireset clears dmistat, dtmhardreset clears the DTM state and discards an in-flight response, busy status 3 sticky, never status 2.
- Result: `issue`
- Related: PB-01, PB-10, PB-12, F-11

### RI-03 DMI clock-domain crossing and exactly-once delivery across resets

- Scope: REQ-IF-007, REQ-CLK-002, REQ-RESET-001; CDC-001, CDC-002, RDC-001; DEC-005
- RTL: `rtl/m_rvdbg_top.sv:358-432`, `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv:181-193`, `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_dst.sv:96-112`, `rtl/m_rvdbg_dm_ctrl.sv:336-370`, `rtl/m_rvdbg_dtm.sv:267`
- Behaviour: Two `m_vlsit_ahs2_top` instances (42-bit request, 35-bit response, SYNC_TYPE 2, `i_ack` tied 1 by u_tie_cdc) are the only CLK-TCK/CLK-DM path. Normal flow: the DTM launches a one-cycle falling-edge pulse sampled by one rising edge of the source; the DM accepts a word when its seq differs from its own copy, executes it in 2 cycles and pulses the response request; the acknowledge always returns to the source before the DTM can launch again, so no pulse meets a busy source (traced with plus or minus one cycle of metastability). DM reset also resets the TCK halves through the AND in u_rst_ctrl, so both sides restart consistently. TRST alone resets only the TCK halves and the DTM seq: the DM-side halves keep their toggles, the spurious nop's response is dropped by a not-ready source and the stale response is re-delivered and matched (PB-01, reproduced); TRST in the accept window can corrupt the bundled payload (PB-09). No CDC tool run exists (F-02).
- Expected: REQ-IF-007: every request reaches the DM exactly once and every response reaches the DTM exactly once; DEC-005: a TRST-only reset produces only a harmless nop.
- Result: `issue`
- Related: PB-01, PB-09, F-01, F-02, F-06

### RI-04 Reset controller, reset distribution and scan bypass

- Scope: REQ-RESET-001, REQ-DFT-001; section 7.3 RST-DM, RST-TCK; M06
- RTL: `rtl/m_rvdbg_rst_ctrl.sv:44-82`, `rtl/m_rvdbg_top.sv:358-366`, `rtl/m_rvdbg_sec.sv:157`, `rtl/m_rvdbg_sec.sv:192`, `rtl/m_rvdbg_sec.sv:376`
- Behaviour: `u_dont_touch_rst_and_tck` ANDs `i_rst_n_tck` with `i_rst_n_dm`; each domain has one `m_vlsit_rst_sync` (one VLSIT_CELL_SYNC_2FF_RN, D tied 1) giving asynchronous assertion and release on the second rising edge; a VLSIT_CELL_MUX2 per domain selects the raw reset when `i_dft_scan_mode` = 1. Every TCK-domain instance (u_dtm, request source, response destination) uses the synchronized TCK reset and every DM-domain instance (u_sec, u_dm_ctrl, u_dm_mem, u_sba, u_csr, the DM halves) the synchronized DM reset; no raw reset reaches a functional flop. `o_ctrl_ndmreset` and the hart reset requests never reach the IP resets. In scan mode u_sec forces both gate comparators and `o_sts_dbg_en` to 0. The falling-edge DTM flops see the release half a TCK cycle later, a normal half-cycle recovery path.
- Expected: Asynchronous assertion and synchronized release per domain, TCK reset includes the DM reset, scan bypass of the synchronizers and debug forced off in scan mode.
- Result: `pass`
- Related: none

### RI-05 Clock domains and synchronizers of the asynchronous inputs

- Scope: REQ-CLK-001, REQ-CLK-003; CDC-003
- RTL: `rtl/m_rvdbg_sec.sv:224-304`, `rtl/m_rvdbg_top.sv:437-497`
- Behaviour: CLK-TCK feeds only u_dtm, the request source and the response destination; everything else, both AXI ports, APB and the hart signals, is on CLK-DM. Each bit of `i_ctrl_debug_en`, `i_sts_hart_in_rst`, `i_sts_hart_unavailable`, `i_sts_ndmreset_pending` and `i_ctrl_ext_trigger` passes through its own `m_vlsit_afifo_cell_sync` (TYPE 2, one 2-flop cell, reset 0 = debug disabled, hart not in reset). Triggers are edge-detected after the synchronizer (one-cycle pulse, trigger rise to pulse in 2 cycles, matching MWF-05-01). `i_auth_ok` and `i_auth_fail` are CLK-DM signals by specification and are not synchronized. Per-bit synchronization of the 4-bit hardened enable is the root of PB-03 (covered in RI-25). No CDC tool report exists to confirm the structure (F-02).
- Expected: Two asynchronous domains only; every asynchronous input bit through a 2-stage library synchronizer in CLK-DM.
- Result: `pass`
- Related: F-02

### RI-06 Top port list, parameters, localparams and elaboration checks

- Scope: Section 6.2 (115 ports), section 8 (18 parameters, 8 localparams), REQ-PARAM-001
- RTL: `rtl/m_rvdbg_top.sv:21-245`, `rtl/m_rvdbg_top.sv:96-102`, `rtl/m_rvdbg_top.sv:336-353`
- Behaviour: A scripted comparison of the section 6.2 table with the m_rvdbg_top header found 115 ports on both sides with identical names, directions and widths, including every parameter-dependent width. All 18 parameters exist with the section 8 defaults (HART_NUM 4, XLEN 64, PROGBUF 2, SBA_EN 1, AXPROT 1, HALT_GROUP 4, EXT_TRIG 2, ADDR/DATA 64, DMEM_ID 4, SBA_ID 1, IDCODE 1, the rest 0) and the localparams follow the section 8 formulas. The elaboration check (sim branch, `$fatal`) covers every range, IDCODE[0] and the EXT_TRIG/HALT_GROUP dependency, but not the PARA_HARTID_BASE range and with a 32-bit sum that wraps for large bases (PB-08). The elaboration logs that should evidence the checks are empty (F-05).
- Expected: Ports and parameters exactly as sections 6.2 and 8; illegal values stop elaboration with a message.
- Result: `issue`
- Related: PB-08, F-05, F-10

### RI-07 DMI request decode, response and unimplemented addresses

- Scope: REQ-ERR-001, REQ-IF-007 (DM side), REQ-SEC-001 (read view)
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:336-371`, `rtl/m_rvdbg_dm_ctrl.sv:1372-1423`
- Behaviour: Reset: DM seq 0, no response pending. A word is new when its seq differs from the DM copy; op 1 is a read, op 2 a write, op 0/3 only respond. The response {seq, read ? data : 0, 2'b00} is registered with a one-cycle request, so the DTM always sees op 0; read data is the pre-write value of the same cycle. Unimplemented addresses (data4..11 at 0x08-0x0F, haltsum1/2/3, hawindowsel, nextdm, confstrptr, command reads) return 0 and ignore writes through the default arm of the read multiplexer. With the gate closed only dmstatus, dmcontrol.dmactive, authdata and custom0/custom1 behave as section 10.2 states; everything else reads 0.
- Expected: REQ-ERR-001: an unimplemented DMI address reads 0 and ignores writes with op status 0.
- Result: `pass`
- Related: none

### RI-08 dmcontrol writes, dmactive, hartsel, hasel and the hart array mask

- Scope: REQ-FUNC-010, REQ-RESET-002; section 7.3 RST-SOFT-DM
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:379-432`, `rtl/m_rvdbg_dm_ctrl.sv:466-538`, `rtl/m_rvdbg_dm_ctrl.sv:1374-1380`
- Behaviour: dmactive is written by every dmcontrol write regardless of the gate; all other fields need `w_acc` = gate and current dmactive, so a 0->1 activation ignores the other fields of the same write. hartsel writes are ignored while busy, hasel is not; writes apply to the new hartsel/hasel; harts with hartsel >= PARA_HART_NUM are nonexistent (boundary hartsel = PARA_HART_NUM nonexistent, hart 31 exists with 32 harts); all 10 hartsello bits are stored so HARTSELLEN discovery reads 1023; hartselhi reads 0; hawindow stores PARA_HART_NUM bits. Soft reset (dmactive = 0) clears exactly the list of section 7.3 and keeps dmactive, custom0/1, halted, havereset and resethaltreq. Simultaneous event: a write {dmactive = 0, ndmreset or hartreset = 1} uses the current dmactive, so the reset requests pulse for one cycle and setresethaltreq survives (PB-06).
- Expected: REF-001 section 3.14.2: dmactive = 0 returns the DM state to reset and is the only bit that can take a non-reset value in that write; section 7.3 kept/cleared lists.
- Result: `issue`
- Related: PB-06, F-07

### RI-09 dmstatus summaries and haltsum0

- Scope: REQ-FUNC-004, REQ-FUNC-011; DEC-017
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:542-573`, `rtl/m_rvdbg_dm_ctrl.sv:1416-1418`
- Behaviour: dmstatus layout: ndmresetpending 24, stickyunavail 0, impebreak 1, the all/any summaries 19:8, authenticated 7, authbusy 6, hasresethaltreq 1, confstrptrvalid 0, version 3. Summaries are computed over the existing selected harts and registered (DEC-017, one cycle after reg_halted); every 'all' is forced 0 when hartsel is nonexistent and allnonexistent is set only when no existing hart is selected. anyhavereset/allhavereset and allresumeack behave as REF-001 with nonexistent harts. running is masked by unavailable, halted is not: a hart that is halted and unavailable is reported in any/allhalted and in haltsum0 while the command check treats it as not halted (PB-07). haltsum0 returns harts 0..31 for window 0 and 0 otherwise; haltsum1..3 read 0.
- Expected: REQ-FUNC-004 summaries over the selected harts; REF-001 haltsum0: unavailable harts are not considered halted.
- Result: `issue`
- Related: PB-07, F-07

### RI-10 haltreq, resumereq and the halted status timing

- Scope: REQ-FUNC-001, REQ-FUNC-002, REQ-FUNC-003; DEC-027; TEST-005, TEST-006, TEST-026
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:455-457`, `rtl/m_rvdbg_dm_ctrl.sv:503-505`, `rtl/m_rvdbg_dm_ctrl.sv:516-527`, `rtl/m_rvdbg_dm_mem.sv:517-600`
- Behaviour: The debug request is `w_auth & dmactive & ~halted & ~ev_halted & (haltreq | group | resethalt)`: asserted for every selected existing hart until it halts or haltreq is written 0, dropped in the HALTED event cycle and not driven to a halted hart during a command. resumereq requires haltreq = 0 in the same write (WF-026) and acts only on harts halted at the write: it clears resumeack and sets the RESUME flag; the RESUMING write sets resumeack and clears the flag and wins over a same-cycle request. The HALTED write is decoded at the W handshake, the event flop pulses one cycle later and reg_halted is set in the second cycle after the handshake (DEC-027) for PARA_DMEM_WR_SPLIT = 0; the split configuration is one cycle early (PB-11, RI-20). Running harts in a hasel window keep their resumeack, as REQ-FUNC-003 says.
- Expected: REQ-FUNC-001..003: request held until halted or cleared; halted from the second cycle after the HALTED W handshake; resumereq ignored with haltreq = 1 and acknowledged by RESUMING.
- Result: `pass`
- Related: none

### RI-11 havereset, ackhavereset, hartreset, ndmreset and halt on reset

- Scope: REQ-FUNC-005, REQ-FUNC-007, REQ-FUNC-008, REQ-FUNC-009; BUG-020
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:427-430`, `rtl/m_rvdbg_dm_ctrl.sv:486-500`, `rtl/m_rvdbg_dm_ctrl.sv:526-529`, `rtl/m_rvdbg_dm_ctrl.sv:1433`
- Behaviour: havereset is set every cycle the synchronized hart-in-reset is 1 (priority) and cleared only by ackhavereset of selected harts (ignored while busy); it survives the soft reset. ackhavereset and hartreset in one write clear havereset, which sets again when the reset input rises. hartreset and ndmreset are levels (`o_ctrl_hart_rst_req = reg_hartrst`, `o_ctrl_ndmreset = reg_ndmreset`), cleared by gate loss and soft reset; ndmresetpending follows the synchronized input; neither reaches the IP resets. resethaltreq: clrresethaltreq wins over setresethaltreq; the request is driven while the hart is in reset and, through `reg_rsthalt_pend`, until it halts; it is not armed and not driven while dmactive = 0 or the gate is closed (BUG-020 fix complete, every sibling source gated).
- Expected: REQ-FUNC-005/007/008/009: havereset sticky until ackhavereset; ndmreset and hartreset levels that never reset the DM; halt before the first instruction after reset.
- Result: `pass`
- Related: none

### RI-12 Command decode, cmderr priority and busy errors

- Scope: REQ-FUNC-013, REQ-FUNC-014, REQ-FUNC-016, REQ-ERR-002; BUG-019
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:768-821`, `rtl/m_rvdbg_dm_ctrl.sv:958-972`, `rtl/m_rvdbg_dm_ctrl.sv:1013`
- Behaviour: A command is issued on a command write while idle and cmderr = 0, or by a pending auto-execute; it is stored only when idle and cmderr = 0 (BUG-019 fix, no sibling gap). cmdtype 0 with transfer = 1 is unsupported (cmderr 2) when aarsize is not 2 (or 3 with XLEN 64) or regno is outside GPR/CSR/FPR; transfer = 0 is not checked; cmdtype 2 is unsupported without PARA_ABS_MEM_EN, with aamvirtual or with aamsize above XLEN; other types give 2. A command for a hart that is nonexistent, unavailable, in reset or not halted gives cmderr 4; 2 is checked before 4. Busy errors: data/progbuf read or write, command and abstractauto writes set cmderr 1 if 0; only the first error is kept (1 > 2 > 4 > 3); W1C only when cmderr != 0. A write of abstractcs while busy is not a busy error, and its W1C clears a sticky error during the command (PB-05).
- Expected: REQ-FUNC-013/014/016 and REF-001 section 3.14.6 (which also lists abstractcs writes as busy errors).
- Result: `issue`
- Related: PB-05, F-07

### RI-13 Access Register program generation, postexec, aarpostincrement and single step

- Scope: REQ-FUNC-006, REQ-FUNC-012; OP-009, OP-010; DEC-028
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:823-904`, `rtl/m_rvdbg_dm_ctrl.sv:1015-1025`, `rtl/m_rvdbg_dm_ctrl.sv:1054-1095`
- Behaviour: The JAL constants were checked (0x0200006F = +0x20, 0x0400006F = +0x40, 0x01C0006F = +0x1C, 0x0140006F = +0x14). GPR read stores the register to 0x3C0 with sw/sd, FPR uses fsw/fsd, CSR uses csrrs s0 then store then restore s0 from dscratch1; writes use the matching loads and csrrw. postexec ends with a jal to the program buffer, otherwise ebreak; transfer = 0 with postexec points WHERETO at 0x340. aarpostincrement adds 1 to regno only after a successful completion (not on exception, timeout or abort) and wraps 0xFFFF to 0. Single step is the hart's dcsr.step written through Access Register and was exercised in the CPU system tests SYS01-SYS03. Side effect: an abstract write of dscratch0/1 replaces the ROM copy of s1/s0 (documentation gap, F-13).
- Expected: REQ-FUNC-012: GPR, CSR and FPR access with transfer, write, postexec and aarpostincrement; REQ-FUNC-006 single step through dcsr.step.
- Result: `pass`
- Related: none

### RI-14 FSM cmd end conditions, GO flag and the custom0 timeout

- Scope: REQ-FUNC-015, REQ-ERR-003; section 10.1 FSM cmd; ERR-019; BUG-021
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:906-956`, `rtl/m_rvdbg_dm_ctrl.sv:1021-1052`, `rtl/m_rvdbg_dm_ctrl.sv:1136-1146`
- Behaviour: Done is the HALTED write of the command hart in EXEC without exception; EXCEPTION has priority and ends with cmderr 3; GOING moves GO to EXEC; abort (cmderr 3) is busy and not done and not exception and (gate loss or timeout or command hart in reset in EXEC). Write events beat timeout, gate and reset in the same cycle. custom0 = N loads the counter at accept and the timeout fires when it reaches 1, so busy lasts exactly N cycles; custom0 = 0 disables it; custom0/1 reset to 0xFFFF_FFFF and survive the soft reset. The GO flag is set at accept and cleared by GOING, by leaving GO or by abort, but not by a hart reset, and the reset abort is qualified with EXEC only: a hart reset in GO leaves the command pending and can run it after the reset (PB-04).
- Expected: REQ-ERR-003 exact custom0 cycles; ERR-019 and the BUG-021 rationale: a command whose hart enters reset ends with cmderr 3 and no flag survives the reset.
- Result: `issue`
- Related: PB-04, F-07

### RI-15 Program buffer, implicit ebreak and abstract auto-execute

- Scope: REQ-FUNC-017, REQ-FUNC-018; OP-011
- RTL: `rtl/m_rvdbg_dm_mem.sv:366-377`, `rtl/m_rvdbg_dm_mem.sv:445`, `rtl/m_rvdbg_dm_ctrl.sv:779-787`, `rtl/m_rvdbg_dm_ctrl.sv:1010-1020`, `rtl/m_rvdbg_dm_ctrl.sv:1073-1111`
- Behaviour: The program buffer occupies 0x340 + 4k for k < PARA_PROGBUF_SIZE, the implicit ebreak sits at 0x340 + 4 x PARA_PROGBUF_SIZE (0x380 only for size 16) and higher words read 0; abstractcs.progbufsize reports the size and dmstatus.impebreak = 1. abstractauto masks to the implemented words, its write is ignored while busy (cmderr 1). A read or write of an enabled data/progbuf word while idle and cmderr = 0 sets a pending flag and the last command is issued in the next cycle, after the data write has landed or the read has returned the old value; no trigger while cmderr != 0. DMI writes to data/progbuf are blocked while busy and flagged; hart writes to data words are allowed at any time.
- Expected: REQ-FUNC-017: PARA_PROGBUF_SIZE words followed by an implicit ebreak; REQ-FUNC-018: re-execute on access of an enabled word while cmderr = 0.
- Result: `pass`
- Related: none

### RI-16 Access Memory command

- Scope: REQ-FUNC-019; DEC-028; BUG-002
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:874-897`, `rtl/m_rvdbg_dm_ctrl.sv:1089-1094`, `rtl/m_rvdbg_dm_mem.sv:378-386`
- Behaviour: Read: s0 is loaded from data1 (RV32, 0x3C4) or data2/3 (RV64, 0x3C8 with ld), the sized load lbu/lhu/lwu/lw/ld reads memory, the result is stored full-XLEN to data0 and s0 is restored. Write: the address goes to s0 and data0 to s1, the sized store is executed and s0/s1 are restored from dscratch1/dscratch0 (DEC-028; the BUG-002 labels are intact). aamvirtual = 1 and aamsize above XLEN give cmderr 2; aampostincrement adds 2^aamsize to the address words on success only. The ROM halt entry executes a fence before HALTED, which orders the memory store before completion. Built only with PARA_ABS_MEM_EN = 1; otherwise cmdtype 2 gives cmderr 2.
- Expected: REQ-FUNC-019: aamsize up to XLEN, write and aampostincrement; aamvirtual = 1 ends with cmderr 2.
- Result: `pass`
- Related: none

### RI-17 Halt and resume groups and external triggers

- Scope: REQ-FUNC-024, REQ-FUNC-025; PERF-003; DP-008, DP-012; BUG-022
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:578-757`, `rtl/m_rvdbg_sec.sv:272-304`
- Behaviour: The fire vector collects the halt groups of newly halted harts and the trigger-input edges (one-cycle pulse from u_sec), is registered once with group 0 masked, raises the group request one cycle later and the debug request one cycle after that: within 3 cycles of the HALTED event. Trigger outputs pulse for a fired group, gated by the gate and dmactive. Resume groups are driven by DMI resumes only, registered, cleared by soft reset or gate loss and applied to halted harts of the group. dmcs2 writes need full access, legal group numbers only, dmexttrigger stored only below PARA_EXT_TRIGGER_NUM; with no external trigger the stored hgselect is forced 0 (BUG-022), but hgwrite still uses the written hgselect, so the write updates no hart group (PB-13). A group halt request cannot be withdrawn by the debugger for a hart that never halts (observation).
- Expected: REQ-FUNC-024: every hart of the group gets a halt request within 3 cycles and triggers pulse; REQ-FUNC-025: halted harts of the resume group resume.
- Result: `issue`
- Related: PB-13

### RI-18 AXI4 debug memory subordinate: arbitration, handshakes, bursts and memory map

- Scope: REQ-IF-008, REQ-IF-009, REQ-RESET-002 (dm_mem); TEST-019, TEST-020
- RTL: `rtl/m_rvdbg_dm_mem.sv:223-341`, `rtl/m_rvdbg_dm_mem.sv:404-468`, `rtl/m_rvdbg_dm_mem.sv:524-526`, `rtl/m_rvdbg_dm_mem.sv:652-660`
- Behaviour: Reset: FSM IDLE, round-robin pointer on read, RVALID/RLAST 0. With both AR and AW valid exactly one ready is 1 and the pointer moves after each accepted transaction, so no starvation; readies are 0 in RD/WR/BRESP. Write: WREADY = 1 only in WR (the cycle after AW), each beat advances the address and decrements the 8-bit count, the count-0 beat ends the burst (WLAST ignored), BVALID follows one cycle later and BID/BRESP stay stable while BREADY is 0. Read: RVALID in the second cycle after AR, data held while RREADY = 0, one beat per cycle, RLAST on beat AxLEN+1, RID echoed. Burst address: INCR handles an unaligned first beat, the WRAP mask is correct for 2/4/8/16 beats, FIXED holds, 256 beats work, the 12-bit address wraps inside the 4 KiB window. Unmapped offsets read 0, ROM/flags/WHERETO/ABSCMD/PROGBUF writes are ignored with OKAY, AxLOCK is served as a normal access. u_dm_mem has no dmactive input, so a burst in flight completes on soft reset.
- Expected: REQ-IF-008/009: FIXED/INCR/WRAP 1 to 256 beats, any AxSIZE, OKAY always, unmapped reads 0 and ignored writes; RDC-002 bursts complete on dmactive = 0.
- Result: `pass`
- Related: F-09

### RI-19 Debug ROM park loop, flags and WHERETO

- Scope: REQ-IF-010; DEC-010, DEC-024; section 9
- RTL: `rtl/m_rvdbg_dm_mem.sv:78-79`, `rtl/m_rvdbg_dm_mem.sv:357-364`, `rtl/m_rvdbg_dm_mem.sv:407-442`
- Behaviour: All 23 fixed ROM words and the `addi s1, s1, -BASE[4:0]` template were re-assembled independently and match section 9. Halt entry at 0x800 saves s0/s1 to dscratch1/dscratch0, executes a fence, computes the hart index, writes HALTED and polls its flag byte at 0x400 + index; GO (bit 0) has priority over RESUME (bit 1). GO writes GOING, restores s0/s1 and jumps through WHERETO (0x300); RESUME writes RESUMING, restores and executes dret. The exception entry at 0x808 computes the index, writes EXCEPTION and joins the halt path at 0x820. Branch targets verified (0x804->0x81C, 0x818->0x820, 0x838->0x834, 0x840->0x854, 0x860 jalr 0x300). Flag bytes of harts >= PARA_HART_NUM read 0; WHERETO resets to ebreak in dm_ctrl.
- Expected: REQ-IF-010: ROM at 0x800 with the exception entry at 0x808 implementing the REF-001 A.2 park loop.
- Result: `pass`
- Related: none

### RI-20 Hart event decode and data-word writes, PARA_DMEM_WR_SPLIT and PARA_DMEM_EVENT_DUAL

- Scope: REQ-FUNC-002 (timing), REQ-FUNC-015 (EXCEPTION word); DEC-025, DEC-026, DEC-027; BUG-001
- RTL: `rtl/m_rvdbg_dm_mem.sv:475-512`, `rtl/m_rvdbg_dm_mem.sv:517-600`, `rtl/m_rvdbg_dm_mem.sv:604-649`, `rtl/m_rvdbg_dm_ctrl.sv:441-453`, `rtl/m_rvdbg_dm_ctrl.sv:1079-1088`
- Behaviour: An event needs an active, strobed lane addressing 0x100-0x10C (word index 0x40-0x43, BUG-001 constant 8'h10 intact), a strobe-masked word with bits [31:5] = 0 and an index below PARA_HART_NUM; the type is the word index [1:0]. Lanes are decoded from WSTRB, so a 32-bit sw to 0x104 is GOING on lane 1. With DUAL = 0 a lane-1 event is dropped when lane 0 has one; with DUAL = 1 both are reported, the second on idx_hi; dm_ctrl reads HALTED/RESUMING from idx and GOING/EXCEPTION from idx_hi, consistent in both settings. Two harts writing back to back produce separate pulses (at least 3 cycles apart). Data words honour WSTRB per byte; a 64-bit beat writes two words in one cycle (SPLIT = 0) or in two cycles (SPLIT = 1). Boundaries: in split mode lane 0 is decoded one cycle before the W handshake (PB-11); a write without byte 0 strobed and zero data is taken as hart 0 (PB-14).
- Expected: DEC-027: event and data effects in the second cycle after the W handshake; section 9: index from bits [4:0] of the written word.
- Result: `issue`
- Related: PB-11, PB-14, F-13

### RI-21 SBA manager AXI protocol, response mapping and FSM sba

- Scope: REQ-IF-011, REQ-FUNC-020, REQ-FUNC-022; DEC-015; section 10.1 FSM sba
- RTL: `rtl/m_rvdbg_sba.sv:154-280`, `rtl/m_rvdbg_sba.sv:303-378`, `rtl/m_rvdbg_top.sv:642-732`
- Behaviour: Reset: IDLE with every valid and ready 0. A start is accepted only in IDLE and dm_ctrl gates every start with not busy, so at most one transaction is outstanding; AxID 0, AxLEN 0, INCR, AxLOCK 0, AxCACHE 0000, AxPROT = PARA_SBA_AXPROT, WLAST 1, AW and W presented in the same cycle. WDATA is shifted to the addressed lanes and WSTRB is the size mask shifted by the offset; read data is shifted down, masked and zero-extended. Valids are held until ready including across the transition to DRAIN on timeout or abort, with payload registers loaded only in IDLE; BREADY waits until AW and W are done. RRESP/BRESP DECERR gives 2, SLVERR 7, OKAY/EXOKAY 0. With PARA_SBA_EN = 0 every output is tied 0 by gen_no_sba. Unused state codes 6/7 count as in-transaction for one cycle (PB-15).
- Expected: REQ-IF-011 single-beat INCR, ID 0, size and strobes of the access, AxCACHE 0, one outstanding; REQ-FUNC-022 DECERR -> 2, SLVERR -> 7; FSM sba unused codes behave as IDLE.
- Result: `issue`
- Related: PB-15

### RI-22 SBA register front end: size and alignment checks, sbbusyerror, auto-increment

- Scope: REQ-FUNC-020, REQ-FUNC-021, REQ-FUNC-023, REQ-ERR-002
- RTL: `rtl/m_rvdbg_dm_ctrl.sv:1176-1362`
- Behaviour: sbcs reads sbversion 1, sbbusyerror, sbbusy, sbreadonaddr, sbaccess, sbautoincrement, sbreadondata, sberror, sbasize = PARA_AXI_ADDR_W, access64 = (DATA_W == 64), access32/16/8 = 1; with PARA_SBA_EN = 0 all read 0. A read starts on a write of sbaddress0 with sbreadonaddr (new address) or on a read of sbdata0 with sbreadondata (old data returned); a write starts on a write of sbdata0. Size errors (4) are checked before alignment errors (3), neither starts a bus access; no start while sberror or sbbusyerror is set. Any access of sbaddress0/1 or sbdata0/1 while busy sets sbbusyerror and has no effect. Auto-increment adds 2^sbaccess with a prefix incrementer only after a successful access; sbdata1 is updated by a 64-bit read. The completion uses the current sbaccess, so an sbcs write during busy changes the increment and sbdata1 handling (PB-16).
- Expected: REQ-FUNC-020/021/023: 8/16/32(/64)-bit access with readonaddr, readondata and autoincrement, sberror 3/4 without a bus access, sbbusyerror on access while busy.
- Result: `issue`
- Related: PB-16, F-13

### RI-23 SBA timeout (custom1) and drain of the late response

- Scope: REQ-ERR-004, REQ-RESET-002 (SBA); DEC-031
- RTL: `rtl/m_rvdbg_sba.sv:174`, `rtl/m_rvdbg_sba.sv:186-213`, `rtl/m_rvdbg_sba.sv:286-299`, `rtl/m_rvdbg_sba.sv:331-334`, `rtl/m_rvdbg_dm_ctrl.sv:1455`
- Behaviour: At the start the counter loads custom1 = N; in the first transaction cycle it decrements and a registered zero flag reaches 1 in transaction cycle N+1, where the timeout fires unless a response completes in the same cycle (response wins); sberror = 1 is visible one cycle later. N = 0 disables the timeout. On timeout or on dmactive = 0 (`o_sba_abort`) the FSM moves to DRAIN, keeps every pending valid until its handshake, accepts the late R or B response and discards it; `o_sba_done` cannot fire in DRAIN and sbbusy stays 1 until the drain ends. dmactive returning to 1 does not cut the drain. Traced for N = 1 and N = 2.
- Expected: REQ-ERR-004: sberror = 1 custom1 + 1 cycles after the start, wait for and discard the late response with sbbusy = 1; RDC-002 transactions complete on dmactive = 0.
- Result: `pass`
- Related: F-13

### RI-24 Debug gate, software lock, authentication and DEC-009 clean-up

- Scope: REQ-SEC-001, REQ-SEC-002, REQ-SEC-003, REQ-SEC-004, REQ-SEC-005; DEC-008, DEC-009; BUG-021, BUG-023
- RTL: `rtl/m_rvdbg_sec.sv:143-176`, `rtl/csr/m_vlsit_csr_rvdbg.sv:399-414`, `rtl/m_rvdbg_dm_ctrl.sv:350-351`, `rtl/m_rvdbg_dm_ctrl.sv:497-511`, `rtl/m_rvdbg_dm_ctrl.sv:921-923`, `rtl/m_rvdbg_dm_ctrl.sv:1152-1171`
- Behaviour: The gate opens when the decoded enable is open, the lock is free, no alarm and no scan mode. The lock is a set-only latch loaded by the write-only CSR bit and cleared only by RST-DM (a later write of 0 clears only the CSR flop). Lock latency: PREADY in T+2, lock latched at T+3, gate closed at T+4 after the APB SETUP cycle, that is +1/+2 after the PREADY cycle. authenticated = gate & decoded i_auth_ok with PARA_AUTH_EN = 1, else the gate. On gate loss dm_ctrl clears haltreq, group requests, hartreset and ndmreset, stops the debug requests and trigger outputs from the next edge, sets RESUME for every halted hart not resuming and not in reset (BUG-021 fix) and aborts a running command with cmderr 3; no SBA start is possible. authdata pulses o_auth_wr_valid with the data for one cycle (BUG-023 fix) and returns i_auth_rd_data with o_auth_rd_valid; with PARA_AUTH_EN = 0 it reads 0.
- Expected: REQ-SEC-001..005: closed gate makes every register except section 3.12 read 0 and drives the hart and reset outputs 0; lock cleared only by reset; halted harts released and commands ended on lock.
- Result: `pass`
- Related: F-12

### RI-25 Fault-injection hardened gate (PARA_GATE_HARDEN = 1)

- Scope: REQ-SEC-007, REQ-SEC-008; DEC-022; section 18
- RTL: `rtl/m_rvdbg_sec.sv:146-157`, `rtl/m_rvdbg_sec.sv:169-222`, `rtl/m_rvdbg_sec.sv:226-236`, `rtl/m_rvdbg_sec.sv:369-370`
- Behaviour: Static decode: only 4'b1010 opens and only 4'b1010 authenticates. The lock is a 4-bit code (FREE 0101, SET 0000); any other code is locked and raises the alarm at the next edge. Comparator A drives `reg_gate`, comparator B drives `reg_gate_n` (reset 0/1); when the two are equal the sticky alarm sets one edge later, drives o_sec_alarm and rvdbg_sts.gate_alarm and is not part of the interrupt. Closure: `o_sec_gate` = `reg_gate` alone, so the alarm only acts through the next value of `reg_gate`; a fault on `reg_gate` itself opens debug for a cycle (flip) or for the whole fault (stuck-at) while the alarm is set (PB-02). Transients: the per-bit synchronizers can present 1010 for one cycle on a closed-to-closed change and both comparators see it, so no alarm (PB-03). The alarm flop itself is single-rail (PB-17). The testbench injects only on reg_gate_n and the lock code (F-03).
- Expected: REQ-SEC-007: every value other than 1010, including transient values, acts as 0; REQ-SEC-008: a non-complementary pair or illegal lock code sets a sticky alarm within 2 cycles that closes the gate until RST-DM.
- Result: `issue`
- Related: PB-02, PB-03, PB-17, F-03, F-12

### RI-26 Failed-attempt counter, interrupt events and the interrupt output

- Scope: REQ-SEC-006, REQ-REG-002, REQ-REG-003; section 6.4; WF-023
- RTL: `rtl/m_rvdbg_sec.sv:306-366`, `rtl/csr/m_vlsit_csr_rvdbg.sv:428-442`, `rtl/m_rvdbg_dm_ctrl.sv:1346`, `rtl/m_rvdbg_dm_ctrl.sv:1440`
- Behaviour: With PARA_AUTH_EN = 1 the 16-bit counter increments for every cycle i_auth_fail = 1 and saturates at 0xFFFF; reset 0, no other clear; with PARA_AUTH_EN = 0 it is tied 0 and i_auth_fail is ignored (which is why the default-configuration lint reports it unused). Raw events: conn = rising edge of dmactive, disc = falling edge, auerr = i_auth_fail, sberr = sberror becoming non-zero, each also set by the rising edge of the matching injection bit; a hardware load wins over a same-cycle W1C. irq_sts = raw & en and o_int_rvdbg is the registered OR, one cycle after the raw bit; the WF-023 sequence was traced cycle by cycle (dv_spec notes the drawing shows one cycle more than the simulation).
- Expected: REQ-SEC-006 saturating counter and auerr; REQ-REG-002 the four events and injection edges; REQ-REG-003 registered OR of raw AND enable.
- Result: `pass`
- Related: none

### RI-27 APB CSR block, register map and version

- Scope: REQ-REG-001, REQ-REG-004; section 11.1, 11.3, 11.4
- RTL: `rtl/csr/m_vlsit_csr_rvdbg.sv:20-31`, `rtl/csr/m_vlsit_csr_rvdbg.sv:173-224`, `rtl/csr/m_vlsit_csr_rvdbg.sv:345-376`, `rtl/csr/m_vlsit_csr_rvdbg.sv:380-581`, `rtl/m_rvdbg_top.sv:738-811`
- Behaviour: The generated block runs on i_clk_dm with the synchronized DM reset (the asynchronous branch is not built). A normal access completes with one wait state (PREADY in the second cycle after SETUP, PSLVERR 0); a misaligned address or a partial-strobe write completes in the first ACCESS cycle with PSLVERR = 1 and no write; PPROT is ignored (protect_en tied 0, slverr_en tied 1 through u_tie_csr_ctrl = 0x2F); an unmapped aligned address reads 0 and ignores writes. Offsets 0x00-0x1C, field positions, access types and reset values match rvdbg_csr.json; read-only registers have no write enable and reserved bits read 0. rvdbg_version reads 0x0001_0000 from m_vlsit_tie. On an error read PRDATA keeps the previous read value (PB-19).
- Expected: REQ-REG-001 generated APB4 block synchronous to CLK-DM; REQ-REG-004 version 1.0 through tie cells; section 11.4 APB behaviour.
- Result: `issue`
- Related: PB-19

### RI-28 Scan mode and security state

- Scope: REQ-DFT-001; section 16
- RTL: `rtl/m_rvdbg_sec.sv:157`, `rtl/m_rvdbg_sec.sv:162-176`, `rtl/m_rvdbg_sec.sv:192`, `rtl/m_rvdbg_sec.sv:202-215`, `rtl/m_rvdbg_rst_ctrl.sv:44-82`
- Behaviour: With i_dft_scan_mode = 1 both comparators are forced closed, so reg_gate captures 0 and o_sts_dbg_en is 0 in every capture cycle, and the reset synchronizers are bypassed. Every flop is scan-eligible (section 16), including reg_sw_lock, reg_gate and reg_gate_alarm: scan shift can load a FREE lock code or an open gate, and these values survive scan exit unless the SoC asserts RST-DM after test, which section 16 only assumes (PB-18). The falling-edge flop list and scan constraint promised by section 16 are not delivered (F-15).
- Expected: REQ-DFT-001: synchronizers bypassed and debug enable forced 0 in scan mode; REQ-SEC-003 lock cleared only by RST-DM.
- Result: `issue`
- Related: PB-18, F-15

### RI-29 DMI response latency

- Scope: REQ-PERF-001; DEC-006; TEST-002 (TC14)
- RTL: `rtl/m_rvdbg_dtm.sv:265-303`, `rtl/m_rvdbg_dm_ctrl.sv:336-370`, `rtl/m_rvdbg_top.sv:371-432`
- Behaviour: From the Update-DR falling edge the request source toggles at the next TCK rising edge; with idle = 2 the Capture-DR comes at the fifth rising edge, so the response must be in the TCK destination one edge earlier. The DM path is 2 synchronizer edges, the accept edge, the response register and the source toggle: about 5 CLK-DM edges plus one edge of phase, about 6 CLK-DM periods, below the 8 x f(TCK) bound. The reviewer's reduced model (40 reads per point, 2 seeds) showed no busy capture at ratios 8.2, 8.0, 7.1 and 6.25 and the first busy at 5.6; the regression TC14 runs ratios 1 to 16 and passes.
- Expected: REQ-PERF-001: the response is captured after 2 Run-Test/Idle cycles when f(CLK-DM) >= 8 x f(CLK-TCK).
- Result: `pass`
- Related: none

### RI-30 SDC and timing integration

- Scope: REQ-PD-001; section 13.1, 13.2, 17.1; PPA-001, PPA-002
- RTL: `rtl/m_rvdbg_top.sv:371-432` (bundled-data flops of EXC-002/003), `rtl/m_rvdbg_dtm.sv:345-368` (falling-edge TDO)
- Behaviour: The SDC file is not delivered; the section 17.1 Tcl was read instead. EXC-002/003 target the source and destination payload flops of both crossings, EXC-001 uses max_delay instead of clock groups, EXC-005 false-paths the reset ports to the synchronizer reset pins and EXC-006 sets the scan port to 0. The TCK half-cycle paths (rising-edge shift registers to the falling-edge TDO and DMI control) are timed by the single TCK clock. FREQ-001 rules are contradicted by combinational AXI ready, SBA response and event-decode paths, and the CLK-DM depth measured with yosys generic levels is exactly the 20 FO4 limit (F-08). No STA exists (F-02).
- Expected: REQ-PD-001 SDC with clocks, asynchronous groups, bundled-data max delays and JTAG I/O delays; FREQ-001/002 met by STA.
- Result: `not-assessable`
- Related: F-02, F-08

### RI-31 Lint and elaboration evidence of the current RTL

- Scope: REQ-REG-001 (lint), REQ-PARAM-001 (elaboration), VLSIT RTL rules
- RTL: `rtl/m_rvdbg_top.sv:336-353`, `rtl/m_rvdbg_sec.sv:59`, `rtl/m_rvdbg_dm_mem.sv:183-184`
- Behaviour: rtl/lint_verilator.log was produced by Verilator 5.050 -Wall on another machine on the commit of the current RTL and ends with exit code 1 after 42 warnings: the library contributes BLKSEQ and UNUSEDPARAM, the IP contributes UNUSEDSIGNAL warnings that are expected for the default parameters (i_auth_fail with PARA_AUTH_EN = 0, w_need_split and w_split_first with PARA_DMEM_WR_SPLIT = 0, unused AXI side-band inputs). No waiver file exists and no other configuration was linted (F-04). The nine rtl/param_elab logs are empty and older than the last RTL commit, so the elaboration checks have no evidence (F-05).
- Expected: A zero-exit lint per configuration with waived expected warnings, and non-empty elaboration logs of the current RTL.
- Result: `issue`
- Related: F-04, F-05

### RI-32 Verification evidence, traceability and regression quality

- Scope: Section 15, section 19; verification/dv_spec.md; regression_summary.md; faults_summary.md
- RTL: `rtl/m_rvdbg_top.sv:21-813` (DUT of tb_rvdbg_top), `rtl/m_rvdbg_sec.sv:369`, `rtl/m_rvdbg_dtm.sv:267`
- Behaviour: The regression of 2026-12-15 runs 17 testcases in four configurations (base, alt, rv32, min) on the synthesis and metastability branches: 170 of 170 runs pass on the commit of the current RTL; 15 of 15 injected faults are detected; line coverage is 99.07 %; system tests SYS01-SYS03 run the real CVA6 harts. Gaps: REQ-SEC-007/008 untested or weakly tested (F-03), TC15 cannot see PB-01 (F-06), no OpenOCD run, no functional/branch/toggle coverage, two-state simulation, no formal or netlist simulation, several TESTs only sampled (F-16). All three Major potential bugs of this review escape the current regression.
- Expected: Section 15/19: every requirement traced to a test or property and evidenced on the current RTL.
- Result: `issue`
- Related: F-03, F-06, F-16

## 3. Potential bugs

Each potential bug found by the item analysis: trigger, behaviour, expected behaviour, impact, severity, confidence and the test that confirms it.

### PB-01 Stale DMI response accepted after a TRST-only reset: the first read returns old data with status 0

- Location: `rtl/m_rvdbg_dtm.sv:267`, `rtl/m_rvdbg_dtm.sv:322-332`, `rtl/m_rvdbg_top.sv:402-431`, `rtl/m_rvdbg_dm_ctrl.sv:343-368`, `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv:181-193`, `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_dst.sv:96-112`
- Trigger: The host performs an odd number of DMI accesses (DTM, DM and both crossing parities are 1), then the probe pulses TRST (`i_rst_n_tck` = 0) while `i_rst_n_dm` stays 1, then issues the first DMI access after the TAP reset.
- Behaviour: TRST resets the TCK halves only: DTM seq -> 0, `u_dmi_req_cdc.u_src` req/data -> 0, `u_dmi_resp_cdc.u_dst` ack/data -> 0; the DM halves keep their toggle state. The DM sees a spurious all-zero word (seq 0 != 1), answers with a one-cycle `reg_resp_req` pulse, but `u_dmi_resp_cdc.u_src` is not ready (its synchronized ack was reset) so the pulse is dropped while the old word {seq 1, data D} stays in the source. After TRST release `u_dst` delivers the old word. The first post-reset launch toggles the DTM seq to 1 and the level compare at dtm.sv:267 matches the stale word: Capture-DR returns D with op 0. Confirmed on the full testbench (TR01A, CFG-BASE): the first read of dmcontrol after the TRST pulse returned 0xAAAA5555 (the previous data0 response) with op 0 instead of 0x00000001; the second read was correct. A reduced model had also shown a lost-but-acknowledged write with CLK-DM much slower than TCK; on the full testbench with CLK-DM = f(TCK)/20 (TR01B) the write was performed, so the lost-write variant remains INFERENCE.
- Expected: REQ-IF-007 (every request and response exactly once), DEC-005 and section 7.2 CDC-001/CDC-002 (after a TRST-only reset any spurious word is a harmless nop and a stale response is discarded by its sequence bit), REQ-IF-006 / section 6.3 (Capture-DR returns the response of the last request).
- Impact: Silent wrong read data (op 0 = success), and possibly a lost write (not reproduced), on the first DMI access after a TRST-only reset. TRST pulses are common at debugger attach (OpenOCD reset_config trst_only / trst_and_srst), and the first access is usually a read of dmcontrol or dmstatus, so the debugger can mis-read the DM state.
- Severity: `High`
- Confidence: `FACT`
- Confirm: Confirmed by TR01A (review test, full testbench). Directed test: odd number of DMI accesses, TRST-only pulse, TAP reset, then a READ of a register with a known non-zero value as the first access; variant with CLK-DM slower than TCK/20 and a write-then-read. SVA on both crossing sources: `i_req |-> reg_req == w_ack_s` (no dropped launch).
- Verdict: `fix`
- Fix: Reset the TCK halves of both DMI crossings and the DTM DMI control (seq, FSM dmi, dmistat) only with the synchronized DM reset, and let TRST reset only the TAP controller and the IR (option a); optionally also hold `o_dmi_req` and `o_dmi_resp_req` as levels until the crossing source accepts them (option b). Update REQ-RESET-001, DEC-005 and section 7.2 accordingly.
- Why: With option (a) the two halves of each crossing and the sequence bits on both sides are always reset together, so the parities can never diverge and no spurious word or stale response exists; option (b) removes the remaining case where a one-cycle request pulse meets a not-ready source.
- Related items: RI-02, RI-03

### PB-02 Hardened gate: the alarm and the complement register do not gate `o_sec_gate`; a fault on `reg_gate` opens debug

- Location: `rtl/m_rvdbg_sec.sv:369` (`assign o_sec_gate = reg_gate;`), `rtl/m_rvdbg_sec.sv:171-176`, `rtl/m_rvdbg_sec.sv:202-215`, consumer `rtl/m_rvdbg_dm_ctrl.sv:350`, `rtl/m_rvdbg_dm_ctrl.sv:1153`
- Trigger: PARA_GATE_HARDEN = 1. (A) a single-cycle 0->1 flip of `reg_gate` while the gate must be closed; (B) a persistent fault (stuck-at-1, held laser) on `reg_gate` after the enable is removed or the lock is written.
- Behaviour: `o_sec_gate` is driven by `reg_gate` alone; `reg_gate_n` and `reg_gate_alarm` reach only `o_sec_alarm` and `rvdbg_sts.gate_alarm`. dm_ctrl uses only `i_sec_gate` for `w_auth`. (A) the flip makes `o_sec_gate` = 1 for that cycle and the alarm sets one edge later; (B) `reg_gate == reg_gate_n` sets the sticky alarm, but `o_sec_gate` stays 1 for the whole fault, so `authenticated` = 1 and DMI accesses are served while `o_sec_alarm` = 1. A fault on `reg_gate_n` (the case the testbench injects) is handled correctly. Confirmed by TR02 (CFG-ALT): with `reg_gate` forced to 1 and the enable at 0000, `o_sec_gate` stayed 1 for 3505 cycles, all of them with `o_sec_alarm` = 1, and a DMI write of data0 was served.
- Expected: REQ-SEC-008 / DEC-022: a non-complementary pair sets a sticky alarm within 2 CLK-DM cycles that closes the gate until RST-DM; section 18: a single bit flip or glitch closes debug instead of opening it; M05 MWF-05-02 shows `o_sec_gate` falling in the alarm cycle.
- Impact: The dual-rail pair protects only against faults on the complement register; the primary register that actually opens debug is unprotected at the output. This defeats the purpose of the optional fault-injection-hardened gate (CFG-MAX, security products). Default CFG-BASE (PARA_GATE_HARDEN = 0) is not affected.
- Severity: `High`
- Confidence: `FACT`
- Confirm: CFG-ALT test: open the gate, write the lock, `force u_sec.reg_gate = 1` for 50 cycles and read dmstatus.authenticated and a gated register; SVA `o_sec_alarm |-> !o_sec_gate` and `o_sec_gate |-> !u_sec.gen_harden.reg_gate_n`.
- Verdict: `fix`
- Fix: In `gen_harden` drive `o_sec_gate = reg_gate & ~reg_gate_n & ~reg_gate_alarm` with the AND kept under dont_touch; leave `gen_no_harden` unchanged; extend the TC09 injection to `reg_gate` and check that the gate is closed after the alarm.
- Why: The output then needs both rails to agree on open and no alarm, so a single fault on either register, or any alarm, forces the gate closed in the same cycle, which is the fail-safe behaviour REQ-SEC-008 and section 18 require and also makes MWF-05-02 correct.
- Related items: RI-25

```systemverilog
assign o_sec_gate = reg_gate & ~reg_gate_n & ~reg_gate_alarm; // gen_harden
```

### PB-03 Hardened gate: a closed-to-closed change of `i_ctrl_debug_en` can show 4'b1010 for one cycle and open the gate without an alarm

- Location: `rtl/m_rvdbg_sec.sv:146`, `rtl/m_rvdbg_sec.sv:157`, `rtl/m_rvdbg_sec.sv:190-192`, `rtl/m_rvdbg_sec.sv:226-236`, `rtl/m_rvdbg_sec.sv:171-176`, `rtl/m_rvdbg_sec.sv:376`
- Trigger: PARA_GATE_HARDEN = 1, lock free, no alarm, no scan. `i_ctrl_debug_en` changes at run time between two non-open codes whose bitwise mix covers 1010 (for example 0000 -> 1111, 1000 -> 0010, 1110 -> 1011) inside the aperture of a CLK-DM edge.
- Behaviour: Each enable bit has its own 2-flop `m_vlsit_afifo_cell_sync` (sec.sv:226-236), so for one cycle the synchronized vector can be any old/new mix; with bits 3 and 1 resolving new and bits 2 and 0 old, 0000 -> 1111 gives 1010. `w_en_open` (sec.sv:146) is then 1, `reg_gate` = 1 for one cycle and `o_sec_gate` = 1. Comparator B uses the same synchronized vector, so `reg_gate_n` = 0 in the same cycle: the pair stays complementary and no alarm is raised. `rvdbg_sts.dbg_en` also pulses. Confirmed by TR02B (CFG-ALT, metastability model with a 100 % window, 800 transitions between 0000 and 1111 per seed): the synchronized value was 1010 in 49, 44 and 45 cycles for seeds 1 to 3, the gate opened each time and no alarm was raised. Whether a real life-cycle source makes such a transition is INFERENCE.
- Expected: REQ-SEC-007: every value other than 4'b1010, including a value seen while the bits change, shall act as 0. Section 7.2 CDC-003 and M05 section 5.2 claim that such a value always differs from 1010, which is false for closed-to-closed transitions.
- Impact: A one-cycle open window: a DMI request that lands in that cycle takes effect (for example a haltreq gives a one-cycle hart debug request) before DEC-009 clean-up runs. Exposure depends on the life-cycle/OTP encoding of the SoC.
- Severity: `High`
- Confidence: `FACT`
- Confirm: CFG-ALT simulation with the metastability model at 100 % window (`+AFIFO_MSYNC_EN=1 +AFIFO_MSYNC_WIN_PCT=100`), `debug_en` 4'h0 -> 4'hF after activation, many seeds; SVA `$rose(u_sec.reg_gate) |-> $past(w_debug_en_sync,1)==4'hA && $past(w_debug_en_sync,2)==4'hA`.
- Verdict: `fix`
- Fix: Open the gate only when the synchronized code equals 1010 in two consecutive cycles (a 4-bit delayed copy compared in both comparators, +1 cycle of opening latency), or state an integration rule that every run-time transition of `i_ctrl_debug_en` is between 1010 and its complement 0101; correct CDC-003 and M05 section 5.2 in both cases, and add the same rule for `i_auth_ok`.
- Why: A transient mix lasts one cycle because every synchronizer bit settles after one more edge, so requiring two equal samples filters every skew pattern, while the integration rule removes the closed-to-closed transitions that are the only way to create a 1010 mix.
- Related items: RI-25

### PB-04 Hart reset of the command hart in state GO does not end the command; the GO flag survives the reset

- Location: `rtl/m_rvdbg_dm_ctrl.sv:918-919` (`w_cmd_inrst` only in EXEC), `rtl/m_rvdbg_dm_ctrl.sv:1040-1052` (GO flag clear has no reset term), `rtl/m_rvdbg_dm_ctrl.sv:933-938`
- Trigger: An abstract command is accepted (FSM cmd in GO, `reg_flag_go[h]` = 1) and hart h enters reset (`hartreset`, which is not busy-gated, `ndmreset` or an SoC reset) before it writes GOING.
- Behaviour: `w_cmd_inrst` is qualified with state EXEC, so the reset is not an abort in GO; `reg_flag_go` is cleared only by GOING, by leaving GO or by an abort. The FSM stays in GO with busy = 1 and the flag set. If the hart halts after the reset (haltreq or resethaltreq) it reads the stale GO flag, writes GOING and runs the old command on the freshly reset hart, ending with cmderr = 0. Otherwise the DM stays busy until the custom0 timeout (default 0xFFFF_FFFF cycles, about 5.4 s at 800 MHz), during which haltreq, resumereq, hartsel and ackhavereset writes are ignored, and then ends with cmderr = 3. Confirmed by TR03 (CFG-BASE): after a hart reset in GO the hart halted through resethaltreq, read the stale GO flag and ran the command on the freshly reset hart (a0 = 0x0BAD_C0DE, cmderr 0, busy 0).
- Expected: Section 5.4 invariant 3, ERR-019 (a command whose hart enters reset ends with cmderr = 3) and the BUG-021 rationale (a flag of a hart in reset must not survive); the specification defines the reset end condition only for EXEC (F-08).
- Impact: Rare window, but an abstract command can execute silently after a hart reset, or run control is blocked for seconds; sibling of the closed BUG-021.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Hold the hart model fetch, issue a command (GO), pulse hartreset, set haltreq, release; expect cmderr = 3 and no GOING. SVA `state==GO && |(i_sec_hart_in_rst & w_cmd_hart_vec) |=> state==IDLE` and `i_sec_hart_in_rst[i] |=> !reg_flag_go[i]`.
- Verdict: `fix`
- Fix: Drop the EXEC qualifier of `w_cmd_inrst` (any busy state) and add `i_sec_hart_in_rst[i]` to the clear condition of `reg_flag_go[i]`; extend the FSM cmd GO->IDLE row and ERR-019 to state the GO case.
- Why: The abort then covers both busy states, so the command ends with cmderr = 3 and the GO flag is removed as soon as the hart leaves the ROM, exactly as BUG-021 did for the RESUME flag.
- Related items: RI-14

```systemverilog
assign w_cmd_inrst = |(i_sec_hart_in_rst & w_cmd_hart_vec) & w_busy;
```

### PB-05 A write of `abstractcs` while busy does not set cmderr = 1, and its W1C clears a sticky error while the command runs

- Location: `rtl/m_rvdbg_dm_ctrl.sv:776-777` (`w_busy_err` sources), `rtl/m_rvdbg_dm_ctrl.sv:962-969`
- Trigger: A command is busy (GO or EXEC) and the debugger writes `abstractcs` (any value), with cmderr = 0 or with cmderr already non-zero.
- Behaviour: `w_busy_err` is raised by data/progbuf accesses, command and abstractauto writes, not by an abstractcs write. With cmderr = 0 nothing is recorded; with cmderr != 0 the write-1-to-clear is applied while the command still runs, so the debugger loses the earlier error indication. Confirmed by TR04 (CFG-BASE): cmderr was 0 after the command completed.
- Expected: REF-001 section 3.14.6 (abstractcs): writing this register while an abstract command executes sets cmderr = 1 if it is 0; cmderr = 1 lists command, abstractcs and abstractauto. The TOP REQ-FUNC-016 and ERR-003 omit abstractcs, so the RTL matches the TOP specification and deviates from REF-001 (F-08).
- Impact: Protocol compliance gap with REF-001; low practical impact because OpenOCD polls busy = 0 before clearing cmderr, but a strict compliance test fails.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Start a command held in GO, write abstractcs = 0, read abstractcs after busy = 0 and expect cmderr = 1; SVA `w_busy && wr && addr==0x16 && cmderr==0 |=> cmderr==1`.
- Verdict: `fix`
- Fix: Add `(w_dmi_wr & (w_req_addr == LPARA_A_ABSTRACTCS[6:0]) & w_acc)` to `w_busy_err` and block the cmderr W1C while busy; add abstractcs to REQ-FUNC-016 and ERR-003.
- Why: The busy-error source list then equals the REF-001 list, so the first error is recorded and the sticky error can no longer be cleared before the command ends.
- Related items: RI-12

### PB-06 A dmcontrol write with dmactive = 0 still pulses ndmreset/hartreset for one cycle and keeps setresethaltreq

- Location: `rtl/m_rvdbg_dm_ctrl.sv:379` (`w_dmctl_wr` uses the current dmactive), `rtl/m_rvdbg_dm_ctrl.sv:429-430`, `rtl/m_rvdbg_dm_ctrl.sv:528-529`, `rtl/m_rvdbg_dm_ctrl.sv:493-494`, soft clear `rtl/m_rvdbg_dm_ctrl.sv:417-421`, `rtl/m_rvdbg_dm_ctrl.sv:506-511`
- Trigger: `reg_dmactive` = 1 and the gate open; the debugger writes dmcontrol with dmactive = 0 together with ndmreset = 1, hartreset = 1 or setresethaltreq = 1.
- Behaviour: `w_dmctl_wr` is evaluated with the current dmactive = 1, so `reg_ndmreset` / `reg_hartrst` load 1 at the write edge and are cleared by `w_soft` only at the next edge: `o_ctrl_ndmreset` / `o_ctrl_hart_rst_req` pulse high for exactly one CLK-DM cycle. `resethaltreq` is set in the same edge and, being in the kept list of RST-SOFT-DM, survives the deactivation. Confirmed by TR04: ndmreset and the hart reset request were each high for exactly 1 CLK-DM cycle and resethaltreq was set by a dmactive = 0 write.
- Expected: REF-001 section 3.14.2: writing dmactive = 0 returns the module state to reset values; dmactive is the only bit that can be written to something other than its reset value. Section 7.3 RST-SOFT-DM does not define the other fields of that write (F-08).
- Impact: A one-cycle request on a system reset line that the SoC reset controller may or may not honour (ASM-004 assumes at least 2 cycles), and a halt-on-reset request that unexpectedly survives a DM deactivation.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: From dmactive = 1 write dmcontrol = 0x0000_0002 and check that `o_ctrl_ndmreset` never rises; SVA `dmi_wr && addr==0x10 && !wdata[0] |=> !o_ctrl_ndmreset && !(|o_ctrl_hart_rst_req)`.
- Verdict: `fix`
- Fix: Qualify every dmcontrol field write except dmactive with the written dmactive bit (`w_dmctl_wr & w_req_wdata[0]`), and state in section 7.3 that the other fields of a dmactive = 0 write are ignored.
- Why: A deactivating write then changes only dmactive, as REF-001 requires, so no reset request or halt-on-reset request can be created by it.
- Related items: RI-08

### PB-07 A hart that is halted and unavailable is reported halted in dmstatus any/allhalted and in haltsum0

- Location: `rtl/m_rvdbg_dm_ctrl.sv:556-557`, `rtl/m_rvdbg_dm_ctrl.sv:561`, `rtl/m_rvdbg_dm_ctrl.sv:571`
- Trigger: Hart i has `reg_halted[i]` = 1 and the SoC asserts `i_sts_hart_unavailable[i]` = 1 without putting it in reset (for example a power-down request while halted).
- Behaviour: The `running` summary is masked by unavailable (dm_ctrl.sv:554-555) but `halted` is not (556-557, 571): dmstatus reports anyhalted/allhalted = 1 and anyunavail/allunavail = 1 at the same time and haltsum0 bit i = 1, while the command check (dm_ctrl.sv:816) treats the same hart as not halted and returns cmderr = 4.
- Expected: REF-001 haltsum0: unavailable or nonexistent harts are not considered halted; REQ-FUNC-004 / REQ-FUNC-011 summaries; the specification does not state the exclusivity (F-08).
- Impact: Inconsistent status for an unusual SoC condition; a debugger may try a command on a hart it believes halted and get cmderr = 4.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Halt hart 1, force `i_sts_hart_unavailable[1]` = 1, read dmstatus and haltsum0; expect anyhalted = 0 and haltsum0[1] = 0.
- Verdict: `fix`
- Fix: Mask the halted summaries and haltsum0 with `~w_unavail` exactly as the running summary is masked, and state the halted/unavailable exclusivity in section 10.2.
- Why: All status views then use the same definition of halted as the command check, which is the REF-001 definition.
- Related items: RI-09

### PB-08 The elaboration check misses the PARA_HARTID_BASE range and overflows on the 32-bit sum

- Location: `rtl/m_rvdbg_top.sv:336-353` (check block), `rtl/m_rvdbg_top.sv:349` (`(PARA_HARTID_BASE + PARA_HART_NUM) > 32'h0010_0000`)
- Trigger: `PARA_HARTID_BASE` = 0x000F_FFFF with `PARA_HART_NUM` = 1 (outside the section 8 range 0..2^20-32), or `PARA_HARTID_BASE` = 0xFFFF_FFF0 with `PARA_HART_NUM` = 32 (the 32-bit sum wraps to 0x10).
- Behaviour: Neither case reaches `$fatal`: the range of PARA_HARTID_BASE itself is not checked and the sum is computed in 32 bits, so a wrapped sum compares below 2^20. Confirmed by T5 (Verilator 5.055 elaboration of the RTL copy): the positive control BASE = 0x0010_0000 reports the $fatal message, while BASE = 0x000F_FFFF with 1 hart and BASE = 0xFFFF_FFF0 with 32 harts elaborate without it.
- Expected: Section 8 and REQ-PARAM-001: a parameter outside its legal range, or PARA_HARTID_BASE + PARA_HART_NUM > 2^20, stops elaboration.
- Impact: An illegal hart-ID base elaborates silently and the debug ROM subtraction (DEC-010) then produces wrong hart indexes; configuration-time only.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: Elaboration runs with the two parameter sets above must stop with $fatal; today they elaborate.
- Verdict: `fix`
- Fix: Add `(PARA_HARTID_BASE > 32'h000F_FFE0)` to the check and compute the sum in 33 bits (`{1'b0,PARA_HARTID_BASE} + {1'b0,PARA_HART_NUM}`); align the section 8 range with the dependency (F-11).
- Why: The range test catches every base above the legal maximum and the 33-bit sum cannot wrap, so every illegal combination reaches $fatal.
- Related items: RI-06

### PB-09 RDC: TRST asserted at the CLK-DM accept edge can corrupt the bundled DMI request payload

- Location: `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv:185-188` (payload async-reset by the TCK reset), `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_dst.sv:104-111` (capture in CLK-DM), `rtl/m_rvdbg_top.sv:403`, `rtl/m_rvdbg_top.sv:408`
- Trigger: A DMI request is launched and TRST asserts asynchronously in the setup/hold window of the CLK-DM edge at which `u_dmi_req_cdc.u_dst` captures the payload.
- Behaviour: `u_src.reg_data` changes from the request word to 0 at an arbitrary time relative to CLK-DM, so `u_dst` can capture a mix of request and zero bits (or a metastable value). If the sequence bit resolves to the new value the DM executes a word whose op, address and data are subsets of the original bits, for example a command write turned into a dmcontrol write. EXC-002 bounds the data path, not the reset path, and this crossing is not listed in the section 7.2 RDC table.
- Expected: REQ-IF-007 (requests delivered unmodified) and section 15.4 RDC (no asynchronous reset crossing into a domain that is not reset at the same time without a guard).
- Impact: Very low probability (a window of about 100 ps per in-flight access) but the result is an unintended DM register write.
- Severity: `Medium`
- Confidence: `INFERENCE`
- Confirm: RDC tool run (Questa RDC or SpyGlass RDC) on `u_dmi_req_cdc`; simulation with TRST scheduled on the accept edge and X-propagation of asynchronous reset.
- Verdict: `fix`
- Fix: Apply the PB-01 option (a): reset the TCK halves of the crossings with the synchronized DM reset only, so TRST never changes a payload that the DM side may capture; add the crossing to the RDC table.
- Why: Without an asynchronous TRST on the source payload flops the only reset of the payload is RST-DM, which also resets the capturing half, so no reset-domain crossing remains.
- Related items: RI-03

### PB-10 FSM dmi DROP has no exit without a response, so dtmhardreset cannot recover a lost transaction

- Location: `rtl/m_rvdbg_dtm.sv:283-291` (DROP leaves only on `w_resp_match`), `rtl/m_rvdbg_dtm.sv:270`
- Trigger: A request whose response never arrives (reachable through the slow-DM variant of PB-01, where the launch pulse is dropped), followed by the standard debugger recovery `dtmhardreset`.
- Behaviour: WAIT moves to DROP on dtmhardreset, and DROP waits for a sequence match that never comes. Every op 1 or 2 then sets dmistat = 3 and every Capture-DR returns op 3; only RST-TCK (TRST or the DM reset) recovers, and TRST can re-trigger PB-01.
- Expected: REF-001 section 6.1.4: dtmhardreset makes the DTM forget outstanding DMI transactions and is meant for the case where the outstanding transaction will never complete; the HDS (DEC-006) deliberately waits instead (F-12).
- Impact: The DTM stays permanently busy after a lost transaction; in this IP a transaction can only be lost through PB-01, so fixing PB-01 removes the main trigger.
- Severity: `Medium`
- Confidence: `INFERENCE`
- Confirm: After the PB-01 slow-DM scenario issue dtmhardreset and check whether op 3 persists across further scans.
- Verdict: `fix`
- Fix: Bound DROP with a small TCK-cycle timeout (or leave DROP on the next dtmhardreset) and record the deviation from REF-001 in DEC-006; fixing PB-01 removes the known trigger.
- Why: A bounded DROP always returns to IDLE, so dtmhardreset regains its REF-001 recovery role even if a response is ever lost.
- Related items: RI-02

### PB-11 With PARA_DMEM_WR_SPLIT = 1, lane 0 of a two-lane W beat is decoded one cycle before the W handshake

- Location: `rtl/m_rvdbg_dm_mem.sv:486-489` (`w_lane_act[0]` while WREADY = 0), `rtl/m_rvdbg_dm_mem.sv:524`, `rtl/m_rvdbg_dm_mem.sv:570`, `rtl/m_rvdbg_dm_mem.sv:589-592`, `rtl/m_rvdbg_dm_mem.sv:624-628`
- Trigger: PARA_DMEM_WR_SPLIT = 1, PARA_AXI_DATA_W = 64, a W beat with both lanes strobed (for example an RV64 Access Register read `sd x, 0x3C0(x0)` or a 64-bit store to 0x100).
- Behaviour: In cycle A (WVALID = 1, WREADY = 0, first split phase) lane 0 is decoded and its event or data-write register pulses in A+1; dm_ctrl updates data0 or the hart state in A+2. The W handshake is in cycle B = A+1, so the lane-0 effect appears one cycle after the handshake (and the decode happens before the beat is accepted). The default PARA_DMEM_WR_SPLIT = 0 is not affected.
- Expected: DEC-027 and REQ-FUNC-002: data-word writes and hart events take effect in the second CLK-DM cycle after the W handshake; M03 MFN-03/MFN-04 latency.
- Impact: No functional failure with the debug ROM (it writes events with `sw`, one lane) and AXI forbids withdrawing WVALID, but a cycle-exact checker of TEST-005/006 fails in split configurations and side effects precede the acceptance of the beat.
- Severity: `Medium`
- Confidence: `FACT`
- Confirm: SPLIT = 1 on a 64-bit bus: one beat to 0x3C0 with WSTRB 0xFF and one to 0x100 with WSTRB 0xFF; assert that both lane effects occur exactly 2 cycles after `w_w_hs`.
- Verdict: `fix`
- Fix: Delay the lane-0 write and event registers by one cycle in the first split phase (or decode lane 0 at the handshake and lane 1 one cycle later), or state the split-mode latency in DEC-025/DEC-027 and REQ-FUNC-002.
- Why: Either change makes the documented latency and the RTL agree for every value of PARA_DMEM_WR_SPLIT.
- Related items: RI-20

### PB-12 dtmhardreset does not clear the captured address and data registers of the DTM

- Location: `rtl/m_rvdbg_dtm.sv:319-340` (`reg_req_addr`, `reg_req_wdata`, `reg_req_op`, `reg_resp_data` reset only by RST-TCK)
- Trigger: The debugger writes dtmcs.dtmhardreset = 1 after a DMI read and then performs a nop dmi scan.
- Behaviour: dtmhardreset clears dmistat and moves FSM dmi to IDLE or DROP, but the next dmi Capture-DR still returns the address of the last request and the data of the last response (with op 0 or 3).
- Expected: REQ-IF-005: dtmhardreset shall clear the DTM state; REF-001: return all registers and internal state to their reset value. Section 7.3 RST-SOFT-DTM narrows the scope to the DTM state and dmistat, which is ambiguous.
- Impact: Cosmetic: OpenOCD ignores the captured data of the first scan after a reset; only a strict compliance check notices it.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: dtmhardreset after a read, then a nop scan: check that the captured address and data are 0.
- Verdict: `fix`
- Fix: Clear `reg_req_addr`, `reg_req_wdata`, `reg_req_op` and `reg_resp_data` on dtmhardreset (keep `reg_req_seq`), or list the retained registers in REQ-IF-005 and section 7.3.
- Why: Either the DTM then returns reset values after dtmhardreset as REF-001 states, or the specification documents the deviation explicitly.
- Related items: RI-02

### PB-13 dmcs2 hgwrite with hgselect = 1 on a DM without external triggers updates no hart group

- Location: `rtl/m_rvdbg_dm_ctrl.sv:624` (stored hgselect forced 0) versus `rtl/m_rvdbg_dm_ctrl.sv:630`, `rtl/m_rvdbg_dm_ctrl.sv:632`, `rtl/m_rvdbg_dm_ctrl.sv:636` (target uses the written bit)
- Trigger: PARA_HALT_GROUP_NUM > 0 and PARA_EXT_TRIGGER_NUM = 0; the debugger writes dmcs2 = {hgselect = 1, hgwrite = 1, group = g}.
- Behaviour: The stored hgselect is forced to 0 (BUG-022 fix), but the hgwrite target selection uses the written `w_req_wdata[0]` = 1, so the write targets the (non-existent) trigger groups and no hart group changes; hgselect reads back 0.
- Expected: REF-001 section 3.14.17: hgselect is read-only 0 without external triggers, so the write should act as hgselect = 0; the alternative reading (ignore) is defensible but is not stated in the specification.
- Impact: Negligible for a debugger that probes hgselect first; sibling of the closed BUG-022.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: CFG-RV32 TC17 extension: write dmcs2 = 0x0000_0007, read with hgselect = 0 and expect group 1 (or document that the write is ignored).
- Verdict: `fix`
- Fix: Use the effective hgselect (`w_req_wdata[0] & (PARA_EXT_TRIGGER_NUM != 0)`) for the hgwrite target selection.
- Why: The target then follows the same forced-zero value that the register stores and reads back.
- Related items: RI-17

### PB-14 An event word written without byte 0 strobed is decoded as an event of hart 0

- Location: `rtl/m_rvdbg_dm_mem.sv:519-529` (`w_masked` zeroes unstrobed bytes; only `|wstrb` and masked[31:5] = 0 are required)
- Trigger: A store to 0x101-0x103, 0x105-0x107 and so on, for example `sb x0, 0x101(x0)` from program-buffer code, or a byte write of 0 into the upper bytes of an event word.
- Behaviour: The masked word is 0, so the index is 0 < PARA_HART_NUM and a HALTED/GOING/RESUMING/EXCEPTION event is raised for hart 0 although bits [4:0] were never written. A RESUMING event clears halted[0] and sets resumeack[0] while hart 0 is still parked; a spurious EXCEPTION or HALTED can end a running command of hart 0.
- Expected: Section 9: the hart index is taken from bits [4:0] of the word the hart writes; a write that does not contain bits [4:0] is not specified (F-14); the natural reading is no event.
- Impact: Only a wrong debugger program or a faulty hart triggers it (the ROM uses `sw`), but it silently corrupts the state of hart 0.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: AXI write to 0x101 with WSTRB 0x2 and WDATA 0: expect no `o_mem_*` event pulse.
- Verdict: `fix`
- Fix: Add `w_lane_wstrb[g][0]` (the byte that holds bits [4:0]) to the event condition and state the rule in section 9.
- Why: An event then needs the index byte to be written, so a partial write can no longer invent the index 0.
- Related items: RI-20

### PB-15 Unused FSM sba encodings count as in-transaction and can raise a false timeout after a state upset

- Location: `rtl/m_rvdbg_sba.sv:154-155`, `rtl/m_rvdbg_sba.sv:174`, `rtl/m_rvdbg_sba.sv:331`, `rtl/m_rvdbg_sba.sv:333`
- Trigger: A single-event upset or fault injection drives the SBA state register to an unused encoding 3'd6 or 3'd7 while the timeout counter is at its zero flag.
- Behaviour: `w_in_txn` is defined as not IDLE and not DRAIN, so the unused codes count as a transaction: in that cycle `o_sba_done` with error 1 can fire and dm_ctrl sets sberror = 1 for a transaction that does not exist; the default branch returns the FSM to IDLE one cycle later.
- Expected: Section 10.1 FSM sba: unused encodings decode to IDLE, with the outputs of IDLE.
- Impact: Negligible functional impact; relevant only for the fault-tolerance story of the IP (REQ-SEC-008 culture).
- Severity: `Low`
- Confidence: `FACT`
- Confirm: Forced-state simulation: force the SBA state to 3'd6 for one cycle with the timeout counter at 1 and check that sberror stays 0.
- Verdict: `fix`
- Fix: Define `w_in_txn` as the OR of the four transaction states instead of the complement of IDLE and DRAIN.
- Why: The unused encodings then behave as IDLE for every output, as the FSM sba table states.
- Related items: RI-21

### PB-16 Changing sbcs.sbaccess while sbbusy = 1 changes the auto-increment and sbdata1 handling of the access in flight

- Location: `rtl/m_rvdbg_dm_ctrl.sv:1286-1291` (sbcs written regardless of busy), `rtl/m_rvdbg_dm_ctrl.sv:1249-1256`, `rtl/m_rvdbg_dm_ctrl.sv:1311-1312`, `rtl/m_rvdbg_dm_ctrl.sv:1320`; `rtl/m_rvdbg_sba.sv:255` (size captured at start)
- Trigger: Start a 32-bit SBA read, then, before it completes, write sbcs with sbaccess = 3.
- Behaviour: `u_sba` performs the access with the size captured at the start, but on completion dm_ctrl uses the current `reg_sbaccess`: sbaddress increments by 8 instead of 4 and sbdata1 is overwritten with the upper half of the read data.
- Expected: REF-001 section 3.14.22 does not make an sbcs write during busy an error, so the access in flight should complete with the size it was started with.
- Impact: Only a debugger that rewrites sbcs while polling busy is affected; OpenOCD does not.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: Directed test: start a 32-bit read with sbautoincrement, write sbcs.sbaccess = 3 while busy, check sbaddress + 4 and sbdata1 unchanged.
- Verdict: `fix`
- Fix: Capture the access size at the start in dm_ctrl (as `reg_sb_wr` already does for the direction) and use the captured size for the increment and the sbdata1 update.
- Why: The completion handling then uses the same size as the bus access, independent of later sbcs writes.
- Related items: RI-22

### PB-17 The sticky gate alarm is a single flop, so a second fault can clear it without RST-DM

- Location: `rtl/m_rvdbg_sec.sv:210-215`, `rtl/m_rvdbg_sec.sv:218`
- Trigger: After an alarm caused by a transient fault, a second fault flips `reg_gate_alarm` from 1 to 0.
- Behaviour: The alarm is cleared without RST-DM and the gate reopens if the enable and the lock still permit it; nothing else records that an alarm happened.
- Expected: REQ-SEC-008: the alarm is sticky until RST-DM.
- Impact: Needs two coordinated faults, outside the single-fault model of section 18; recorded for the threat model.
- Severity: `Low`
- Confidence: `INFERENCE`
- Confirm: Force `reg_gate_alarm` = 0 one cycle after an alarm and check `o_sec_alarm` and the gate.
- Verdict: `none`
- Why: recorded for the threat model and the integration guide; no RTL change is proposed in this revision.
- Related items: RI-25

### PB-18 Scan can preload the lock, alarm and gate flops; recovery relies on the SoC asserting RST-DM after test

- Location: `rtl/m_rvdbg_sec.sv:162-176`, `rtl/m_rvdbg_sec.sv:202-215` (all scan-eligible per section 16)
- Trigger: Scan mode is entered after the lock is set, `reg_sw_lock` is shifted to FREE and `reg_gate` to 1, and scan mode is left without RST-DM.
- Behaviour: The lock is cleared until reset and the gate is open for one cycle without any reset; the scan force of the comparators applies only while `i_dft_scan_mode` = 1.
- Expected: REQ-SEC-003: only `i_rst_n_dm` clears the lock; section 16 assumes that RST-DM is asserted after a test before functional use.
- Impact: Standard scan-attack surface; the mitigation is an SoC assumption, not a hardware feature.
- Severity: `Low`
- Confidence: `INFERENCE`
- Confirm: Record the assumption as an ASM entry in section 20, or force the lock to SET on the falling edge of `i_dft_scan_mode` and verify it.
- Verdict: `none`
- Why: recorded for the threat model and the integration guide; no RTL change is proposed in this revision.
- Related items: RI-28

### PB-19 An APB error read returns the previous read data on PRDATA

- Location: `rtl/csr/m_vlsit_csr_rvdbg.sv:606-612` (`reg_rdata` loads only on `w_rd_en`), `rtl/csr/m_vlsit_csr_rvdbg.sv:182-184`
- Trigger: Software issues a misaligned APB read (PADDR[1:0] != 0) after a normal read of another register.
- Behaviour: PSLVERR = 1 with PREADY in the first ACCESS cycle, and PRDATA shows the value of the previous good read because `reg_rdata` is not reloaded on an error.
- Expected: AMBA APB4 allows any PRDATA when PSLVERR = 1; section 11.4 is silent.
- Impact: No requirement is violated; a stale value may be visible to a careless driver.
- Severity: `Low`
- Confidence: `FACT`
- Confirm: APB misaligned read after a read of rvdbg_version: observe PRDATA = 0x0001_0000 with PSLVERR = 1.
- Verdict: `none`
- Why: recorded for the threat model and the integration guide; no RTL change is proposed in this revision.
- Related items: RI-27

## 4. Findings

**Findings register.** One row per finding and per potential bug. The reviewer fills the first five columns and writes `Pending`; the engineer replaces it with `Fix RTL`, `Update document`, `Waive` or `Need more info` and fills Engineer, Date (YYYY-MM-DD) and Resolution.

| ID | Severity | Title | Evidence | Proposed verdict | Engineer Confirmation | Engineer | Date | Resolution |
|---|---|---|---|---|---|---|---|---|
| PB-01 | High | Stale DMI response accepted after a TRST-only reset: the first read returns old data with status 0 | `rtl/m_rvdbg_dtm.sv:267` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-026, commit 340fb22; TC18 fails before and passes after |
| PB-02 | High | Hardened gate: the alarm and the complement register do not gate `o_sec_gate`; a fault on `reg_gate` opens debug | `rtl/m_rvdbg_sec.sv:369` (`assign o_sec_gate = reg_gate;`) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-027, commit 340fb22; TC19 fails before and passes after |
| PB-03 | High | Hardened gate: a closed-to-closed change of `i_ctrl_debug_en` can show 4'b1010 for one cycle and open the gate without an alarm | `rtl/m_rvdbg_sec.sv:146` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-028, commit 340fb22; TC20 (seeds 1 to 3) fails before and passes after |
| PB-04 | Medium | Hart reset of the command hart in state GO does not end the command; the GO flag survives the reset | `rtl/m_rvdbg_dm_ctrl.sv:918-919` (`w_cmd_inrst` only in EXEC) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-029, commit 340fb22; TC21 fails before and passes after |
| PB-05 | Medium | A write of `abstractcs` while busy does not set cmderr = 1, and its W1C clears a sticky error while the command runs | `rtl/m_rvdbg_dm_ctrl.sv:776-777` (`w_busy_err` sources) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-030, commit 340fb22; TC22 fails before and passes after; the write-1-to-clear is not blocked (DEC-035) |
| PB-06 | Medium | A dmcontrol write with dmactive = 0 still pulses ndmreset/hartreset for one cycle and keeps setresethaltreq | `rtl/m_rvdbg_dm_ctrl.sv:379` (`w_dmctl_wr` uses the current dmactive) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-031, commit 340fb22; TC23 fails before and passes after |
| PB-07 | Medium | A hart that is halted and unavailable is reported halted in dmstatus any/allhalted and in haltsum0 | `rtl/m_rvdbg_dm_ctrl.sv:556-557` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-032, commit 340fb22; TC24 fails before and passes after |
| PB-08 | Medium | The elaboration check misses the PARA_HARTID_BASE range and overflows on the 32-bit sum | `rtl/m_rvdbg_top.sv:336-353` (check block) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-033, commit 340fb22; elaboration test T5 stops with $fatal after the fix |
| PB-09 | Medium | RDC: TRST asserted at the CLK-DM accept edge can corrupt the bundled DMI request payload | `../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv:185-188` (payload async-reset by the TCK reset) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Removed by BUG-026, commit 340fb22: TRST no longer resets the DMI payload; no separate test |
| PB-10 | Medium | FSM dmi DROP has no exit without a response, so dtmhardreset cannot recover a lost transaction | `rtl/m_rvdbg_dtm.sv:283-291` (DROP leaves only on `w_resp_match`) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | No RTL change; DEC-006 and section 2.3 state the behavior; commit 497b8f0 |
| PB-11 | Medium | With PARA_DMEM_WR_SPLIT = 1, lane 0 of a two-lane W beat is decoded one cycle before the W handshake | `rtl/m_rvdbg_dm_mem.sv:486-489` (`w_lane_act[0]` while WREADY = 0) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-034, commit 497b8f0; lane latency documented; TC25 |
| PB-12 | Low | dtmhardreset does not clear the captured address and data registers of the DTM | `rtl/m_rvdbg_dtm.sv:319-340` (`reg_req_addr` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-035, commit 497b8f0; TC26 fails before and passes after |
| PB-13 | Low | dmcs2 hgwrite with hgselect = 1 on a DM without external triggers updates no hart group | `rtl/m_rvdbg_dm_ctrl.sv:624` (stored hgselect forced 0) versus `rtl/m_rvdbg_dm_ctrl.sv:630` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-036, commit 497b8f0; TC27 fails before and passes after |
| PB-14 | Low | An event word written without byte 0 strobed is decoded as an event of hart 0 | `rtl/m_rvdbg_dm_mem.sv:519-529` (`w_masked` zeroes unstrobed bytes; only `/wstrb` and masked[31:5] = 0 are required) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-037, commit 497b8f0; TC28 fails before and passes after |
| PB-15 | Low | Unused FSM sba encodings count as in-transaction and can raise a false timeout after a state upset | `rtl/m_rvdbg_sba.sv:154-155` | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-038, commit 497b8f0; TC29 fails before and passes after |
| PB-16 | Low | Changing sbcs.sbaccess while sbbusy = 1 changes the auto-increment and sbdata1 handling of the access in flight | `rtl/m_rvdbg_dm_ctrl.sv:1286-1291` (sbcs written regardless of busy) | fix | Fix RTL | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | BUG-039, commit 497b8f0; TC30 fails before and passes after |
| PB-17 | Low | The sticky gate alarm is a single flop, so a second fault can clear it without RST-DM | `rtl/m_rvdbg_sec.sv:210-215` | none | Waive | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Needs two coordinated faults, outside the single-fault model. Risk: the alarm is lost and the gate can reopen. Reopen if the threat model includes two faults |
| PB-18 | Low | Scan can preload the lock, alarm and gate flops; recovery relies on the SoC asserting RST-DM after test | `rtl/m_rvdbg_sec.sv:162-176` | none | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | ASM-015: the SoC resets the DM after scan; commit b28b1cb; no RTL change |
| PB-19 | Low | An APB error read returns the previous read data on PRDATA | `rtl/csr/m_vlsit_csr_rvdbg.sv:606-612` (`reg_rdata` loads only on `w_rd_en`) | none | Waive | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | No requirement is violated and PSLVERR marks the read as failed. Risk: a driver that ignores PSLVERR sees the previous register value. Reopen if a requirement on PRDATA after an error is added |
| F-01 | High | The TRST-only reset claims of DEC-005 and CDC-001/002 are false | section 7.2 CDC-001/CDC-002 (lines 1171-1172) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | DEC-005, CDC-001, CDC-002, RDC-001 corrected (340fb22); reset of the DMI path corrected in sections 7.3, 10.1, 12 and Figure FSM dmi on 2026-12-28 |
| F-02 | High | No SDC, CDC, RDC, formal, synthesis or netlist evidence exists | folders sdc/ | fix | Need more info | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Open: SDC delivered (b28b1cb) but not run through a tool; CDC, RDC, synthesis with a target library, STA, formal and netlist runs are missing |
| F-03 | High | The hardened-gate requirements REQ-SEC-007 and REQ-SEC-008 are not or only weakly verified | verification/dv_spec.md section 2.6 and section 12.2 G3; verification/tb/tb_rvdbg_top.sv:648-660; tb_rvdbg_tests.svh:578-649 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | TC19, TC20 and TC32 added (340fb22, b28b1cb); one-cycle glitches and two faults at once stay outside (G3) |
| F-04 | Medium | The lint log ends with an error exit and covers only the default configuration | rtl/lint_verilator.log line 1-3 and last lines (exit code 1) | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | lint/run_lint.py, 6 configurations, no IP warning without a reason; commits b28b1cb and 59f83b9 |
| F-05 | Medium | The parameter-elaboration logs are empty and predate the last RTL change | section 8 / REQ-PARAM-001; rtl/param_elab/*.log (0 bytes | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | rtl/param_elab/run_param_elab.py, 38 parameter sets with the expected result; commits b28b1cb and 59f83b9 |
| F-06 | Medium | TC15 cannot detect PB-01, and the closures of BUG-017/018 rely on the false DEC-005 claim | section 15.2 TEST-032; verification/tb/tb_rvdbg_tests.svh:888-985 (TC15); verification/bug_report.md BUG-017 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | TC15 reads first after TRST, TC18 adds the slow clock ratios, checker M8 without the nop allowance; commit b28b1cb |
| F-07 | Medium | Specification gaps behind PB-04 to PB-07 | section 3 REQ-FUNC-016 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | REQ-FUNC-016, ERR-003, ERR-019, RST-SOFT-DM and dmstatus rows; commit 340fb22 |
| F-08 | Medium | The timing rules of FREQ-001 are not met as written and the CLK-DM depth has no margin | section 13.1 FREQ-001 (line 5475) | fix | Need more info | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Open: FREQ-001 exceptions IOX-001 to IOX-004 and DP-006 are corrected (b28b1cb); mapped STA is missing (see F-02) |
| F-09 | Medium | IF-002 still states a 1-cycle read latency; the BUG-003 fix is incomplete | section 6.3 IF-002 (line 1085) versus M03 MFN-01 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Section 6.3 read timing corrected; commit b28b1cb |
| F-10 | Medium | The PARA_HARTID_BASE range contradicts its dependency | section 8 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Section 8 range and the elaboration check agree (BUG-033); commit 340fb22 |
| F-11 | Medium | The DTM module specification M01 is internally inconsistent | M01 section 3 MFN-05 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | M01 and section 2.3 corrected (b28b1cb); level compare of the sequence bit stated in FSM dmi on 2026-12-28 |
| F-12 | Medium | Security wording is wrong or incomplete around the hardened gate and the lock | section 7.2 CDC-003 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | CDC-003, rule for i_auth_ok, OP-017 and MWF-05-02 corrected (340fb22, b28b1cb); caption of WF-022 on 2026-12-28 |
| F-13 | Low | Wording of several DM and SBA requirements is imprecise or stricter than REF-001 | REQ-ERR-003 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Requirements corrected (b28b1cb); deviation for haltreq = 0 while busy added to section 2.3 on 2026-12-28 |
| F-14 | Low | Module traceability, an area note and the README are out of date | M03 section 1 line 18 and section 13 line 402 | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | M03 traceability, MOI-03-01, M04 area note and README corrected; commit b28b1cb |
| F-15 | Low | filelist.f is incomplete for a synthesis read and the DFT deliverables of section 16 are missing | rtl/filelist.f lines 5-12; section 16 last row | fix | Update document | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | rtl/filelist_syn.f and dft/ added; commit b28b1cb |
| F-16 | Low | Known verification method gaps remain open | verification/dv_spec.md section 12.2 G1 | fix | Need more info | Nguyen Quan (designer; confirmed in chat, recorded by the author) | 2026-12-28 | Open in part: OpenOCD 9 of 9 tests pass (dv_spec Appendix G); GDB, functional, branch and toggle coverage, formal and netlist runs are missing |

### F-01 The TRST-only reset claims of DEC-005 and CDC-001/002 are false

- Evidence: section 7.2 CDC-001/CDC-002 (lines 1171-1172), section 20 DEC-005, M01 section 5.2
- Assessment: `FACT` The specification states that after a TRST-only reset any spurious word is a harmless nop and a spurious response is discarded by its sequence bit. PB-01 shows that the nop's response is dropped by a not-ready source and the stale response is delivered with a sequence bit that matches the next request. BUG-017 and BUG-018 were closed on the basis of this claim. Owner: specification + RTL.
- Severity: `High`
- Verdict: `fix`
- Fix: Rewrite DEC-005 and the reset-handling cells of CDC-001/002 to the chosen PB-01 fix (TCK halves reset by RST-DM only) and add the TRST to DM-side crossing to the RDC table.
- Why: The documented reset behaviour then matches an implementation in which both halves of each crossing are always reset together.

### F-02 No SDC, CDC, RDC, formal, synthesis or netlist evidence exists

- Evidence: folders sdc/, cdc/, rdc/, lint/, syn/ (empty); section 15.4; section 17.1; REQ-PD-001
- Assessment: `FACT` REQ-PD-001 requires `sdc/m_rvdbg_top.sdc`; the file is not delivered (section 17.1 admits it). REQ-IF-007, REQ-CLK-002/003 and RDC-001 name CDC and RDC analysis, section 15.4 names formal proofs of SVA-001..011, and PPA-001/002 require STA with the IP SDC; none of these runs exists. The only structural evidence is a yosys generic-gate logic-depth run. Owner: verification / implementation.
- Severity: `High`
- Verdict: `fix`
- Fix: Write sdc/m_rvdbg_top.sdc from the section 17.1 Tcl with the exact cell names, run CDC/RDC on CFG-BASE and CFG-MAX, and synthesize CFG-BASE/CFG-MAX with a 40 nm library and STA.
- Why: These are the only artefacts that can prove the clock, crossing and timing requirements; simulation cannot.

### F-03 The hardened-gate requirements REQ-SEC-007 and REQ-SEC-008 are not or only weakly verified

- Evidence: verification/dv_spec.md section 2.6 and section 12.2 G3; verification/tb/tb_rvdbg_top.sv:648-660; tb_rvdbg_tests.svh:578-649
- Assessment: `FACT` dv_spec section 2.6 lists REQ-SEC-007/008 (TEST-036/037) as requirements without a test. TC09 forces only `reg_gate_n` and an illegal lock code and checks that the alarm rises; it never injects on `reg_gate`, never checks that the gate or `authenticated` is closed after the alarm, never sweeps the 15 non-open enable and `i_auth_ok` codes and never applies a closed-to-closed enable transition. PB-02 and PB-03 therefore escape the regression; the review tests TR02 and TR02B fail on today's RTL. Owner: verification.
- Severity: `High`
- Verdict: `fix`
- Fix: Add a TC18 that sweeps all 16 enable and auth codes, applies closed-to-closed transitions under the metastability model and injects faults on reg_gate, reg_gate_n, the lock code and the alarm, checking authenticated and a gated DMI access after each.
- Why: The test then exercises exactly the scenarios of PB-02 and PB-03 and would fail on today's RTL.

### F-04 The lint log ends with an error exit and covers only the default configuration

- Evidence: rtl/lint_verilator.log line 1-3 and last lines (exit code 1)
- Assessment: `FACT` `verilator --lint-only -Wall` (5.050, run on another machine, path C:\Users\PC\Tools) ends with `%Error: Exiting due to 42 warning(s)`, exit code 1: 12 BLKSEQ and 5 UNUSEDPARAM in the 000_Common library and 25 UNUSEDSIGNAL, most of them in this IP and expected for the default parameters (for example `i_auth_fail` unused with PARA_AUTH_EN = 0, `w_need_split` and `w_split_first` unused with PARA_DMEM_WR_SPLIT = 0). No waiver file exists. Review test T6 linted CFG-BASE, CFG-ALT, CFG-RV32 and CFG-MIN with Verilator 5.055 -Wall: every configuration exits 1 (42, 39, 50 and 65 warnings, 17 of them from the 000_Common library in each); the IP-owned warnings are UNUSEDSIGNAL of configuration-dependent ports and signals plus 5 UNSIGNED constant comparisons in CFG-RV32 (dm_ctrl.sv:626, 635, 652, 692, 742 with PARA_EXT_TRIGGER_NUM = 0); none indicates a functional defect. Owner: RTL / verification.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Add lint/run_lint.py that lints CFG-BASE, CFG-RV32, CFG-MAX and CFG-MIN with a Verilator waiver file for the configuration-dependent UNUSED warnings and the library BLKSEQ, and store the logs under lint/.
- Why: A zero-exit lint per configuration is then the evidence REQ-REG-001 and the RTL rules ask for.

### F-05 The parameter-elaboration logs are empty and predate the last RTL change

- Evidence: section 8 / REQ-PARAM-001; rtl/param_elab/*.log (0 bytes, commit c72275b); verification/sim/cdc_logs (commit 3ce6ee9) versus RTL commit 4f5a5fe
- Assessment: `FACT` All nine rtl/param_elab logs are 0 bytes, so REQ-PARAM-001 (TEST-033, the $fatal checks) has no evidence; they were committed in c72275b, before the dm_ctrl and sba change of 4f5a5fe. The metastability statistics in verification/sim/cdc_logs date from 3ce6ee9 and are also older than 4f5a5fe (the meta regression logs themselves are current). Owner: RTL / verification.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Re-run the parameter elaboration of section 8 with Verilator and Icarus, capturing stdout, including the illegal sets that must stop with $fatal (and the PB-08 cases).
- Why: Non-empty logs of the current RTL are the only evidence that the configurations elaborate and the illegal ones stop.

### F-06 TC15 cannot detect PB-01, and the closures of BUG-017/018 rely on the false DEC-005 claim

- Evidence: section 15.2 TEST-032; verification/tb/tb_rvdbg_tests.svh:888-985 (TC15); verification/bug_report.md BUG-017, BUG-018
- Assessment: `FACT` TC15 recovers after a TCK reset with writes (`dtmcs_wr`, `activate()`) and reads dmstatus only later, so the stale first response is never observed and with a fast CLK-DM the early acknowledge of the first write is harmless. BUG-018 even recorded writes that read status 0 but were not on the bus and attributed it to the TAP being out of step. The review test TR01A, which makes the first access after TRST a read, fails on today's RTL. Owner: verification.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Make the first DMI access after every TCK reset in TC15 a read of a register with a known non-zero value, add a CLK-DM/TCK ratio below 1/20, and compare against a scoreboard of executed DM requests.
- Why: The test then reproduces PB-01 on today's RTL and protects its fix.

### F-07 Specification gaps behind PB-04 to PB-07

- Evidence: section 3 REQ-FUNC-016, section 12 ERR-003/ERR-019, section 10.1 FSM cmd GO row, section 7.3 RST-SOFT-DM, section 10.2 dmstatus and haltsum0 rows
- Assessment: `FACT` REQ-FUNC-016 and ERR-003 omit the abstractcs write required by REF-001 section 3.14.6 (PB-05); the hart reset end condition is defined only for EXEC, not for GO and not for the GO flag (PB-04); the other dmcontrol fields of a dmactive = 0 write are undefined (PB-06); the halted/unavailable exclusivity is not stated (PB-07). Owner: specification.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Add abstractcs to REQ-FUNC-016/ERR-003, extend ERR-019 and the FSM cmd table to GO, state in section 7.3 that a dmactive = 0 write ignores the other fields, and state in section 10.2 that unavailable harts are not reported halted.
- Why: Each row then describes the behaviour that REF-001 requires and that the fixed RTL implements.

### F-08 The timing rules of FREQ-001 are not met as written and the CLK-DM depth has no margin

- Evidence: section 13.1 FREQ-001 (line 5475), section 13.2 DP-006, DP-012, DP-013; rtl/logic_depth/CLK-DM.json
- Assessment: `FACT` FREQ-001 requires all outputs driven directly by flops and at most 6 FO4 of input logic, but AXI ARREADY/AWREADY of the debug memory are combinational from the other channel's VALID, WREADY depends on WSTRB in split mode, SBA done/rdata go combinationally from the AXI inputs into dm_ctrl flops, and the event decode runs from WDATA/WSTRB. DP-006 cites an SBA R data register that does not exist (M04 section 4.1). The measured CLK-DM depth is 20 generic gate levels (yosys ltp) against a 20 FO4 limit: no margin, and generic levels are not FO4. Owner: specification / STA.
- Severity: `Medium`
- Verdict: `fix`
- Fix: List the combinational input-to-output and input-to-register paths as named exceptions of FREQ-001 with their FO4 estimate, correct DP-006, and replace the generic-level measurement by mapped STA.
- Why: The specification then states rules the RTL meets, and timing closure is claimed from STA instead of a generic-gate proxy.

### F-09 IF-002 still states a 1-cycle read latency; the BUG-003 fix is incomplete

- Evidence: section 6.3 IF-002 (line 1085) versus M03 MFN-01, OP-018, MEM-001 and FSM mem
- Assessment: `FACT` IF-002 says read data comes 1 cycle after the address handshake; MFN-01, OP-018 (line 2610), MEM-001 (line 4962), FSM mem (line 2422) and the RTL give RVALID in the second cycle after the AR handshake. BUG-003 reworded only the WF-019 caption. Owner: specification.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Change IF-002 to: the first R beat is valid in the second cycle after the AR handshake (one idle cycle).
- Why: All latency statements of the debug memory then agree with each other and with the RTL.

### F-10 The PARA_HARTID_BASE range contradicts its dependency

- Evidence: section 8, PARA_HARTID_BASE row
- Assessment: `FACT` The legal range is 0 to 2^20 - 32, while the dependency BASE + NUM <= 2^20 allows up to 2^20 - 1; the RTL implements only the sum, with an overflow (PB-08). Owner: specification + RTL.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Keep the range 0 to 2^20 - PARA_HART_NUM in section 8 and check both the range and a 33-bit sum in the top.
- Why: One rule in the specification and the same rule in the elaboration check remove the ambiguity.

### F-11 The DTM module specification M01 is internally inconsistent

- Evidence: M01 section 3 MFN-05, M01 section 5.1, M01 section 7.2 state table, HDS section 5.3 steps 3 and 5, HDS section 10.1 FSM dmi, DEC-006
- Assessment: `FACT` M01 says the captured op is 0 or 2, while REQ-IF-006, DEC-006 and section 10.1 say op 2 is never returned; four rows of the M01 section 7.2 state table list transitions as states; the latency wording of M01 section 5.1 and HDS section 5.3 is off by one edge; section 10.1 says the response sequence bit changes while the RTL uses a level compare (the difference that PB-01 exploits); the DROP semantics deviate from REF-001 dtmhardreset without a recorded deviation. Owner: specification.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Fix the five M01/HDS statements listed in the detail and add a deviation line to section 2.3 for dtmhardreset.
- Why: The module specification then matches REQ-IF-006, the RTL and the compliance declaration.

### F-12 Security wording is wrong or incomplete around the hardened gate and the lock

- Evidence: section 7.2 CDC-003, M05 section 5.2 and section 5.1, M05 MWF-05-02, FEAT-013 (line 129), WF-022, REQ-SEC-007
- Assessment: `FACT` CDC-003 and M05 section 5.2 claim that a value seen while the enable bits change never equals 1010 (false, PB-03); REQ-SEC-007 also covers `i_auth_ok`, which is decoded combinationally, but no integration rule requires the engine to drive it from CLK-DM flops; MWF-05-02 draws `o_sec_gate` falling in the alarm cycle (the RTL falls one cycle later, PB-02); the reference point of 'lock effective 2 cycles after the APB write' is not defined (the RTL is +1/+2 cycles after the PREADY cycle); M05 gives the combinational `o_sec_auth_dec` a reset value of 0. Owner: specification / security architect.
- Severity: `Medium`
- Verdict: `fix`
- Fix: Rewrite CDC-003 with the chosen PB-03 mitigation, add an integration rule for i_auth_ok, define the lock latency from the PREADY cycle, redraw MWF-05-02 after the PB-02 fix and mark o_sec_auth_dec as combinational.
- Why: The security claims then describe what the RTL guarantees and what the integrator must provide.

### F-13 Wording of several DM and SBA requirements is imprecise or stricter than REF-001

- Evidence: REQ-ERR-003, REQ-ERR-004 (line 213), REQ-FUNC-002, REQ-FUNC-016, REQ-FUNC-023 (line 207), section 9 (line 1311), section 10.4 (line 4956), DEC-028
- Assessment: `FACT` REQ-ERR-004 names no reference cycle for 'custom1 + 1 cycles after the transaction starts' (sberror is visible custom1 + 2 cycles after the start pulse); dv_spec section 12.1 item 6 notes the same for OP-020; REQ-FUNC-023 makes reads of sbaddress during busy an error, stricter than REF-001; section 10.4 says events of different harts in one cycle are all applied, false for PARA_DMEM_EVENT_DUAL = 0; section 9 does not define partial-strobe event writes (PB-14); REQ-FUNC-016 ignores haltreq = 0 writes while busy, stricter than REF-001 section 3.7; REQ-FUNC-002 does not say which signal (internal halted or the registered summaries, which lag by one cycle) it refers to; DEC-028 does not document that an abstract write of dscratch0/1 replaces the ROM copy of s1/s0. The REF-001 comparison for REQ-FUNC-023 was not re-read in this review. Owner: specification.
- Severity: `Low`
- Verdict: `fix`
- Fix: Rewrite each listed sentence with the exact reference cycle or rule, and record the intentional deviations from REF-001 in section 2.3.
- Why: Precise wording removes the ambiguities that produced several closed bugs (BUG-003, BUG-024).

### F-14 Module traceability, an area note and the README are out of date

- Evidence: M03 section 1 line 18 and section 13 line 402, M04 section 10 line 357, README.md line 7
- Assessment: `FACT` M03 traceability omits REQ-FUNC-002, REQ-FUNC-015, REQ-FUNC-019 and REQ-RESET-002, and MOI-03-01 (ROM listing) is still Open although DEC-024 and section 9 settle it; M04 section 10 counts 64 read-data flops that M04 section 4.1 correctly says do not exist; README.md still says 'Research stage ... No specification or RTL yet'. Owner: specification / repository.
- Severity: `Low`
- Verdict: `fix`
- Fix: Complete the M03 traceability, close MOI-03-01, remove the read-data flops from the M04 area note and rewrite the README status to the current spec/RTL/verification state.
- Why: Readers and integrators then see the real state of the IP.

### F-15 filelist.f is incomplete for a synthesis read and the DFT deliverables of section 16 are missing

- Evidence: rtl/filelist.f lines 5-12; section 16 last row
- Assessment: `FACT` filelist.f lists only VLSIT_CELL_AND2 and VLSIT_CELL_MUX2, while the VLSIT_SYNTHESIS branches of m_vlsit_rst_sync, m_vlsit_afifo_cell_sync and m_vlsit_tie instantiate VLSIT_CELL_TIEH, VLSIT_CELL_TIEL and VLSIT_CELL_SYNC_2FF_RN (run_sim.py adds them itself); review test T6 linted the -DVLSIT_SYNTHESIS branch with filelist.f alone and Verilator stops with MODMISSING for these three cells. Section 16 promises a scan-mode constraint and a list of the falling-edge TCK flops; neither exists. Owner: RTL / DFT.
- Severity: `Low`
- Verdict: `fix`
- Fix: Add the three cells to filelist.f (or a filelist_syn.f) and add dft/ with the falling-edge flop list and the i_dft_scan_mode constraint.
- Why: An integrator can then read the IP into synthesis and DFT with the delivered files alone.

### F-16 Known verification method gaps remain open

- Evidence: verification/dv_spec.md section 12.2 G1, G5, G6, G7, G8, G9 and section 13 R2
- Assessment: `FACT` No OpenOCD interoperability run (TEST-034), no functional, branch or toggle coverage (line coverage 99.07 % only), two-state simulation only, no netlist simulation, no formal proof of the SVA of section 15.3, and TEST-003 (every DMI address), TEST-019 (all burst lengths and sizes) and TEST-028 (every byte offset) only sampled. Owner: verification.
- Severity: `Low`
- Verdict: `fix`
- Fix: Run OpenOCD through a JTAG VPI against the system model, add branch/toggle coverage, and run the vlsit-formal-verification flow on FSM tap, dmi, cmd, sba and mem.
- Why: These close the interoperability and corner-case gaps that directed simulation cannot reach, and two of the potential bugs of this review (PB-01, PB-04) are of exactly that kind.

## 5. Actions

| Action | Owner | Blocks sign-off |
|---|---|---|
| Fix PB-01 (keep the DMI crossings and DTM DMI state out of TRST), correct DEC-005/CDC-001/002 (F-01), add the read-first TRST test (F-06) | RTL + specification + verification | Yes |
| Fix PB-02 and PB-03 in the hardened gate, correct the security wording (F-12) and add TEST-036/037 (F-03) | RTL + verification | Yes, for any configuration with PARA_GATE_HARDEN = 1 |
| Deliver the SDC, run CDC, RDC and synthesis with STA at 800 MHz (F-02, F-08) | Implementation | Yes |
| Fix PB-04 to PB-08 and PB-11 and the matching specification rows (F-07, F-10) | RTL + specification | No (Minor) |
| Re-run lint per configuration with a waiver file and the parameter-elaboration matrix (F-04, F-05) | RTL | No |
| Clean up documentation (F-09, F-11, F-13, F-14) and deliverables (F-15); plan OpenOCD and formal runs (F-16) | Specification + verification | No |
| Engineer decision on every Pending row of the findings register | Designer | Yes |

## 6. Limits

- The existing regression logs of commit 4f5a5fe were read; the only new simulations are the approved review tests listed below. The RTL and the specification were not modified.
- One reviewer agent built a reduced Icarus model (u_rst_ctrl, u_dtm, both m_vlsit_ahs2_top crossings, a DM-response model copied from m_rvdbg_dm_ctrl.sv:342-370, and a DTM copy with 16 enum ternaries rewritten as if/else) under C:\AIUsage\sessions\2026-12-22_rvdbg-impl-review\scripts\tb_a01 to reproduce PB-01 and measure REQ-PERF-001. This ran before the test plan of rule R-024 was presented, so it is disclosed here; it touched only copies. PB-01 was later confirmed on the full testbench (TR01A); the lost-write variant was not reproduced there.
- Approved test plan T1-T6 (user approval 2026-12-22) was run on a copy of the RTL and the testbench under C:\AIUsage\sessions\2026-12-22_rvdbg-impl-review\work (review testcases in `tb_rvdbg_review_tests.svh`, copied to `review/tests/`); the repository was not changed. Tools: Verilator 5.054 with g++ 13.3 in WSL Ubuntu 24.04 for simulation, Verilator 5.055 (OSS CAD Suite 2026-12-20) for elaboration and lint. Sanity run TC01 on the same build: PASS.

| Test | Configuration | Result | Outcome |
|---|---|---|---|
| T1 TR01A TRST-only reset, first access a read | CFG-BASE | FAIL | PB-01 confirmed: 0xAAAA5555 op 0 instead of 0x00000001 |
| T1 TR01B TRST-only reset, slow CLK-DM (f(TCK)/20), write then read | CFG-BASE | pass | lost-write variant not reproduced |
| T2 TR02 force reg_gate = 1 with enable closed | CFG-ALT | FAIL | PB-02 confirmed: gate open 3505 cycles with the alarm set, DMI write served |
| T2 TR02B 800 enable transitions 0000/1111, metastability window 100 %, seeds 1-3 | CFG-ALT meta | FAIL | PB-03 confirmed: 49/44/45 one-cycle openings, no alarm |
| T3 TR03 hart reset while the command waits in GO | CFG-BASE | FAIL | PB-04 confirmed: stale command ran on the reset hart, cmderr 0 |
| T4 TR04 abstractcs write while busy; dmactive = 0 writes | CFG-BASE | FAIL | PB-05 confirmed (cmderr 0); PB-06 confirmed (1-cycle ndmreset and hart reset pulses, resethaltreq set) |
| T5 elaboration with illegal PARA_HARTID_BASE | top only | FAIL | PB-08 confirmed: no $fatal for 0x000F_FFFF/1 and 0xFFFF_FFF0/32; positive control fires |
| T6 lint -Wall of CFG-BASE/ALT/RV32/MIN and the synthesis branch | top only | exit 1 for all | F-04 confirmed (no clean configuration, no functional warning); F-15 confirmed (MODMISSING TIEH, TIEL, SYNC_2FF_RN) |

- No CDC, RDC, formal or STA tool output was available; the original Icarus limitation no longer applies because the simulations above used Verilator in WSL.
- The asynchronous CSR branch (PARA_ASYNCHRONOUS = 1) is not built in this IP and was not assessed.
- REF-001 clauses were checked from the specification text and the public dm_registers.xml of the riscv-debug-spec repository; IEEE 1149.1 and AMBA clauses were checked from the HDS citations only.
- The market position score is an INFERENCE without a new external source.
- Audit sample of rule R-028: drawn with vlsit_review_gate.py and recorded in REVIEW_RVDBG_IMPL.md section 22.
