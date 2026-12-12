# RISC-V Debug System — Host Debug Software Compatibility Study (addendum)

| Item | Value |
|---|---|
| Parent study | `vlsit_research_report.md` (same folder), profile `full`, status READY |
| Question | Which standard host debug software must a RISC-V debug system support, and what does each tool require from the debug hardware (JTAG Test Access Port (TAP), Debug Transport Module (DTM), Debug Module Interface (DMI), Debug Module (DM), Sdext, Sdtrig)? |
| Priority | Reputable open-source software first; commercial probes as a second compatibility ring |
| Date | 2026-12-12 |
| Method | Source-code reading at pinned commits (open source); public vendor documents read as text (commercial). No tool was built or run. |
| Evidence | `work/evidence_hostsw_openocd.csv` (126 rows), `work/evidence_hostsw_tools.csv` (92 rows), `work/evidence_hostsw_vendors.csv` (70 rows); notes `work/notes_hostsw_*.md` |

## 1. Executive summary

1. **The compatibility target is upstream OpenOCD + GNU Debugger (GDB).** The RISC-V fork `riscv-collab/riscv-openocd` is archived; its README states that RISC-V support was merged into mainline OpenOCD (S01). Upstream accepts both Debug Spec 0.13.2 (`dmstatus.version`=2) and 1.0 (`version`=3) (S02 `riscv-013.c:600-601`, re-checked by us).
2. **GDB itself asks little of hardware.** Only the `org.gnu.gdb.riscv.cpu` feature (x0–x31, pc) is mandatory; every Control and Status Register (CSR) is optional. GDB never programs triggers: it sends Z1–Z4 Remote Serial Protocol packets and OpenOCD maps them onto Sdtrig (S10).
3. **OpenOCD uses a small subset of the DM.** It needs a correct DTM (IR 0x10/0x11, sticky busy `op=3`, `dmireset`), Access Register for General-Purpose Registers (GPRs), `cmderr` with correct codes, `ndmreset` + `havereset`, and *one* working memory path. It never uses `hartreset`, `resethaltreq`, `keepalive`, Quick Access, `confstrptr`, `haltsum`, `dtmcs.idle` or `dtmhardreset` (S02; `hartreset`/`keepalive`/`resethaltreq` absent from `riscv-013.c`, re-checked).
4. **A second open client behaves differently and must also pass.** probe-rs (MIT/Apache-2.0) *does* use `dtmcs.idle`, tries `hartreset` first, probes `abstractauto` by read-back, and prefers System Bus Access (SBA) for memory (S12). A DM that only satisfies OpenOCD can still fail probe-rs.
5. **Commercial probes add three hardware asks**: SBA (live memory, Real-Time Transfer (RTT), Live Watch — J-Link, IAR, Lauterbach), an nSRST pin reset path with the DM reachable during system reset (Lauterbach, IAR default), and a correct program-buffer path because J-Link fixes the memory-access order to progbuf → SBA → abstract (V01, V04, V06, V07). No public vendor document rejects Debug Spec 1.0 or demands a minimum program-buffer size.
6. **Open verification is available end-to-end.** Spike (BSD) is a configurable golden DM model (`--dm-progsize`, `--dm-sba`, `--dm-auth`, …); the `riscv-tests/debug` suite (BSD, 92 test classes) runs OpenOCD + GDB against a target described by one Python file and can launch an RTL simulator; OpenOCD `remote_bitbang`/`jtag_vpi` connect to Verilator RTL (S13, S14, S15, S16).
7. **Recommendation for the spec:** keep option 2 of the parent report and fix the parameter defaults in section 6 below — Debug Spec 1.0 with 0.13.2-compatible behaviour, progbuf 2 words + `impebreak`, SBA on by default, triggers type 6 (`mcontrol6`) with type 2 compatibility, both `ndmreset` and `hartreset`, plain 4/5-wire JTAG as primary transport.

## 2. Scope, sources and rights

### 2.1 Software studied

| ID | Software | Repository / document | Commit or version | Licence | Ring |
|---|---|---|---|---|---|
| S02 | OpenOCD (upstream) | github.com/openocd-org/openocd | `ff85231e` (2026-12-11) | GPL-2.0-or-later | 1 – primary |
| S01 | OpenOCD RISC-V fork (archived) | github.com/riscv-collab/riscv-openocd | `10b7a647` (2026-07-17) | GPL-2.0-or-later | legacy users |
| S10 | GDB | sourceware binutils-gdb | `5a104fd9` | GPL-3.0 | 1 – primary |
| S12 | probe-rs | github.com/probe-rs/probe-rs | `6b45aab6` | MIT OR Apache-2.0 | 1 – second client |
| S11 | LLDB | github.com/llvm/llvm-project | `282cdaa7` | Apache-2.0 WITH LLVM-exception | 3 – watch only |
| S13 | riscv-tests debug suite | github.com/riscv-software-src/riscv-tests | `61d7d486` | BSD | verification |
| S14 | Spike (riscv-isa-sim) | github.com/riscv-software-src/riscv-isa-sim | `6e069e9f` | BSD | verification golden |
| S15 | OpenOCD JTAG drivers / manual | (= S02 tree) | `ff85231e` | GPL-2.0-or-later | verification |
| S16 | pulp riscv-dbg testbench | github.com/pulp-platform/riscv-dbg | `643607e1` | SHL-0.51 | verification |
| S17 | E-Trace reference flow | github.com/riscv-non-isa/riscv-trace-spec | `cde3076c` | CC-BY-4.0 / BSD-2 / MIT | later trace IP |
| S18 | N-Trace (NexRv) | github.com/riscv-non-isa/tg-nexus-trace | `28f6ef9b` | CC-BY-4.0 / permissive | later trace IP |
| S19 | cortex-debug (VS Code) | github.com/Marus/cortex-debug | `7926f94c` | MIT | front end |
| S20 | Zephyr `west debug` | github.com/zephyrproject-rtos/zephyr | `467e846b` | Apache-2.0 | front end |
| V01–V05, V18 | SEGGER J-Link / Ozone / RTT | kb.segger.com pages | live, accessed 2026-12-12 | proprietary docs | 2 – commercial |
| V06 | Lauterbach TRACE32 | debugger_riscv.pdf | release 09.2026 | proprietary docs | 2 |
| V07–V08 | IAR C-SPY / I-jet | EWRISCV Debugging Guide, docs.iar.com | Oct 2023, 3.4x | proprietary docs | 2 |
| V09–V20 | Espressif, Ashling, Microchip, SiFive, WCH, probe hardware | see `work/notes_hostsw_vendors.md` §1 | various | proprietary docs | 2 / info |

Ring 1 = must pass before tape-out; ring 2 = should pass, checked from documents; ring 3 = not a requirement.

### 2.2 Rights and limits

- Open-source repositories were cloned to a scratch folder, read and deleted; nothing was copied into this repository except locators and paraphrases. Licences above are the declared repository licences, not a legal review.
- Vendor PDFs were read as text in scratch and deleted (rule R-018). Only URLs, section names and paraphrases are kept.
- Unavailable: Andes ICEman manual (mirror 404), AICE-MICRO brief (timeout), Digilent JTAG-HS2 manual (HTTP 403), Ashling Opella-XD datasheet. The WCH and Andes material came from third-party mirrors (medium/low confidence).

## 3. Host software landscape

| Tool | Role | Talks to hardware via | Debug spec | Notes for designers |
|---|---|---|---|---|
| OpenOCD upstream | debug server (gdbserver) | JTAG adapters: FTDI, J-Link, CMSIS-DAP, ESP USB-JTAG; sim: `remote_bitbang`, `jtag_vpi`, `vdebug` | 0.13.2, 1.0 (0.11 legacy file) | de facto reference host; cJTAG OScan1 only through `ftdi oscan1_mode` |
| GDB | debugger front end | OpenOCD gdbserver (RSP) | n/a | target description XML from OpenOCD; Z1–Z4 → triggers via OpenOCD |
| probe-rs | debug server + flasher + `probe-rs gdb`/DAP server | CMSIS-DAP, J-Link, FTDI, Black Magic, CH347, XDS110, WCH-Link, Xilinx Virtual Cable (XVC) | DTM v1, DM 0.13/1.0 | independent DM driver; no `remote_bitbang`/`jtag_vpi` |
| LLDB | debugger | gdbserver stub | n/a | RISC-V still "in active development"; not a sign-off tool |
| cortex-debug, Eclipse Embedded CDT, Zephyr `west debug`, PlatformIO | IDE / build front ends | OpenOCD or probe-rs + GDB | n/a | need nothing extra except SBA for Live Watch / RTT; System View Description (SVD) file for peripheral views |
| SEGGER J-Link / Ozone | commercial probe + IDE | JTAG, cJTAG OScan1 | 0.11, 0.13.2, 1.0 (not 1.0 RC) | one hart at a time, one DM, no halt groups |
| Lauterbach TRACE32 | commercial probe + trace | JTAG, cJTAG (incl. Star-2) | not stated explicitly | uses Quick Access if present; multi-DM, SMP; N-Trace and E-Trace |
| IAR C-SPY / I-jet | commercial IDE + probe | JTAG, cJTAG | not stated | SBA declared by the user; SiFive Nexus trace only |
| Spike + riscv-tests | open verification | Spike `remote_bitbang` / RTL `jtag_vpi`/`remote_bitbang` | Spike DM reports 1.0 | golden behaviour for each DM option |

## 4. Consolidated hardware requirement matrix

Levels: **M** = tool fails without it, **S** = works degraded, **O** = used if present, **–** = never used, **?** = not stated publicly.

| # | Hardware feature | OpenOCD (S02) | GDB (S10) | probe-rs (S12) | J-Link (V01) | TRACE32 (V06) | IAR (V07) | Spec decision |
|---|---|---|---|---|---|---|---|---|
| 1 | TAP, IR length 5, IDCODE 0x01, dtmcs 0x10, dmi 0x11, BYPASS all-ones | M (IR length from cfg) | – | M | M (auto-detect) | M | M | **Fixed** |
| 2 | `dtmcs.version`=1, `abits` 7..32 | M | – | M | M | ? | ? | **Fixed** |
| 3 | `dtmcs.idle` accurate | – (read, ignored) | – | S (initial run-test/idle count) | ? | ? | ? | **Required**: report true minimum |
| 4 | Sticky busy `op=3` + `dmireset` | M | – | M | ? | ? | ? | **Fixed** |
| 5 | `dtmhardreset`, `dmistat` | – | – | ? | ? | ? | ? | implement per spec, not relied on |
| 6 | DM at DMI 0x0, `nextdm` chain | M (base 0 or `-dbgbase`) / O (chain) | – | M | M (one DM only) | O (multi-DM) | ? | single DM default; `nextdm`=0 |
| 7 | DM answers while `dmactive`=0; survives `dmactive` reset at connect | M | – | M | ? | M (default connect) | ? | **Fixed** |
| 8 | `dmstatus.version` 2 or 3 | M | – | M | M (no 1.0 RC behaviour) | ? | ? | 3 (1.0), compatible field behaviour with 0.13.2 |
| 9 | `anynonexistent`/`allnonexistent` correct | M | – | M (hartsel probe) | ? | ? | ? | **Fixed** |
| 10 | `havereset` + `ackhavereset` | M (upstream waits for `allhavereset`) | – | M | ? | ? | ? | **Fixed** |
| 11 | `ndmreset` | M (only reset used) | – | S (fallback) | ? | O (NDMRST mode) | O | **Fixed** |
| 12 | `hartreset` | – | – | S (tried first, read-back) | ? | O (HartRST mode) | O (core reset) | implement (parameter, default on) |
| 13 | `resethaltreq` / `hasresethaltreq` | – (holds `haltreq` instead) | – | ? | ? | O | O | implement (cheap), not relied on |
| 14 | nSRST pin with DM reachable during system reset | – (adapter `reset_config`, weak) | – | ? | ? | M (default reset) | S (hardware reset) | **Required** at SoC level (always-on debug domain) |
| 15 | Abstract Access Register, GPRs at XLEN | M | – | M | ? | ? | ? | **Fixed** |
| 16 | `cmderr`=2 for `aarsize` > XLEN (XLEN probe) | M | – | M | ? | ? | ? | **Fixed** |
| 17 | `cmderr` codes 1/2/3/4, W1C | M | – | M | ? | ? | ? | **Fixed** |
| 18 | Abstract access to CSRs/FPRs | S (avoids progbuf) | – | S | ? | ? | ? | CSRs via progbuf allowed; abstract CSR = option |
| 19 | Program buffer + `impebreak` | M for progbuf path (≥3 words incl. `impebreak` for memory, ≥2 for fence) | – | S | M if present (first in fixed order) | ? | ? | **2 words + `impebreak`** (Spike default) |
| 20 | `abstractauto.autoexecdata` with faithful read-back | M with progbuf memory path (not read back) | – | S (probed by read-back) | ? | ? | ? | **Fixed** |
| 21 | SBA (`sbversion`=1, 8/16/32[/64], autoincrement, readonaddr/readondata, errors) | S | – | S (preferred path) | S (RTT, run-time access) | S (run-time access) | S (Live Watch; user declares) | **Parameter, default on** |
| 22 | Abstract Access Memory | O | – | O (last choice) | O (assumed if no progbuf/SBA) | ? | ? | optional parameter, default off |
| 23 | Quick Access | – | – | – | – | O (used if present) | ? | not implemented (state `cmderr`=2) |
| 24 | `hasel` + hart array mask | O (SMP; hart 0 always in set) | – | ? | – | O | ? | implement when NHART>1 |
| 25 | Halt/resume groups (`dmcs2`) | O (only when cfg asks; `hgselect`=0) | – | ? | – | O | ? | parameter for multi-core |
| 26 | Authentication (`authdata`) | O | – | ? | ? | ? | ? | parameter; `authenticated`=1 when off |
| 27 | `dcsr` cause/step/ebreakm/s/u/prv, `dpc`, `misa` readable, `dcsr` writable | M | S (`priv` virtual reg) | M | M (ebreak path) | M | M | **Fixed** (Sdext) |
| 28 | Writable WARL-safe `misa` | S (writes bits 24:0, restores) | – | ? | ? | ? | ? | core requirement: WARL-safe |
| 29 | Triggers: `tselect` WARL read-back, `tinfo`, exact `tdata1/2` read-back, `tdata1` writable to 0 | M if triggers exist | – | M | M | M | M | **Fixed** |
| 30 | Trigger type 2 and/or 6, execute address match, `dmode`=1, `action`=1 | M (Z1) | – (delegated) | M (breakpoints only) | M (2/6 only) | M | M | type 6 + type 2 option |
| 31 | Load/store address match, `timing`=before | S (Z2–Z4) | S (expects step-over after hit) | – (no watchpoints) | S | S | S | **Required** |
| 32 | ≥ 2 chainable triggers, NAPOT/mask | S (range watchpoints) | – | – | S (data match combos) | S (ranges) | S (≥ 4 for flash stepping) | default 4 triggers |
| 33 | icount / itrigger / etrigger / tmexttrigger | O (manual commands) | – | – | – | ? | ? | parameter, default off |
| 34 | `confstrptr`, `haltsum` | – | – | ? | ? | ? | ? | `haltsum0` when NHART>1; `confstrptr`=0 |
| 35 | cJTAG IEEE 1149.7 OScan1 | O (`ftdi oscan1_mode` only) | – | ? | O (needs TMSC keeper) | O (+ Star-2) | O | later option, not in first release |
| 36 | DMI behind Arm CoreSight AP | – (own cfg) | – | O (`mem_ap_dtm`) | O (script) | O | ? | not in scope |
| 37 | FPGA boundary-scan (BSCAN) tunnel | O (`use_bscan_tunnel`) | – | O (XVC) | – | – | – | FPGA prototype only |

## 5. Conflicts between tools and how the design resolves them

| Conflict | Evidence | Resolution in the IP |
|---|---|---|
| Memory-access order: J-Link fixed progbuf → SBA → abstract; OpenOCD and TRACE32 configurable; probe-rs prefers SBA | V01, V04, S02, S12 | every implemented path must be correct on its own; verification runs each path separately (`riscv set_mem_access`) |
| Reset: OpenOCD only `ndmreset`; probe-rs `hartreset` then `ndmreset`; TRACE32/IAR default nSRST | S02, S12, V06, V07 | implement `ndmreset`, `hartreset` and a reset-request output to the SoC reset controller; keep TAP/DTM/DM on an always-on reset domain (also parent report RDC items) |
| `dtmcs.idle`: OpenOCD ignores it, probe-rs uses it | S02, S12 | report a true lower bound; never rely on hosts to wait it (busy must still work) |
| Halt groups: OpenOCD optional, J-Link none | S02, V01 | design must work with groups disabled; groups are a latency improvement only |
| Quick Access: only TRACE32 uses it | V06 | not implemented → `cmderr`=2, which TRACE32 tolerates as "not supported" (confirm in hardware tests) |
| Trace format: TRACE32 N-Trace + E-Trace; IAR / J-Trace SiFive Nexus; OpenOCD none | V06, V07, S17, S18 | trace remains a separate IP (parent report option 2); decide E-Trace vs N-Trace there |
| `hasel`: OpenOCD writes `hartsel`=0 with `hasel`=1, so hart 0 is always selected | S02 (TODO issue 748) | DM uses the spec union of `hartsel` and the mask; test SMP halt with hart 0 excluded in the cfg |

## 6. Derived host-compatibility requirements for the micro-architecture spec

IDs `HSR-nn` are proposed requirement IDs for the spec; "Fixed" means not configurable.

| ID | Requirement | Level | Reason (tools) |
|---|---|---|---|
| HSR-01 | JTAG TAP IEEE 1149.1, IR length 5, IDCODE=0x01 (value by parameter, bit 0 = 1), dtmcs=0x10, dmi=0x11, BYPASS=0x1F; TRSTn optional input with power-on reset | Fixed | all |
| HSR-02 | `dtmcs.version`=1; `abits` = parameter ≥ 7; `idle` = true minimum run-test/idle cycles; `dmireset` and `dtmhardreset` implemented | Fixed | OpenOCD, probe-rs |
| HSR-03 | DMI busy returns `op=3`, sticky until `dmireset`; `op=2` on a failed access | Fixed | OpenOCD, probe-rs, Spike `--dmi-rti` model |
| HSR-04 | Single DM at DMI address 0, `nextdm`=0; DM registers readable while `dmactive`=0; `dmactive` 1→0 resets DM state but keeps DTM state | Fixed | OpenOCD, probe-rs, TRACE32 |
| HSR-05 | `dmstatus.version`=3; register semantics chosen so a 0.13.2 host also works (no 1.0 RC-only behaviour) | Fixed | OpenOCD, probe-rs, J-Link |
| HSR-06 | `hartsel` WARL to log2(NHART); `anynonexistent`/`allnonexistent`; exactly one of running/halted/unavailable per hart | Fixed | OpenOCD, probe-rs |
| HSR-07 | `havereset`/`allhavereset` set by `ndmreset` and `hartreset`; cleared by `ackhavereset` | Fixed | OpenOCD upstream, probe-rs |
| HSR-08 | `ndmreset` (system except debug), `hartreset` (parameter, default on), `resethaltreq` + `hasresethaltreq`=1; external reset-request output and DM reachable during nSRST | Fixed / Param | OpenOCD, probe-rs, TRACE32, IAR |
| HSR-09 | Halt latency: `haltreq` → `allhalted` within ≤ 64 DMI reads at the minimum TCK/core-clock ratio; resume similarly | Fixed | OpenOCD 256-poll limit with margin |
| HSR-10 | Abstract Access Register for GPRs (0x1000–0x101F) at XLEN; `postexec` with `transfer`=0; `cmderr`=2 for `aarsize` > XLEN, unsupported `regno`/`cmdtype`; `cmderr`=1 busy, 3 exception, 4 halt/resume; W1C | Fixed | OpenOCD, probe-rs |
| HSR-11 | Program buffer: PARA_PROGBUF_SIZE default 2 with `impebreak`=1; `datacount` ≥ 1 (RV32) / ≥ 2 (RV64), and ≥ 2 (RV32) / ≥ 4 (RV64) if abstract Access Memory is enabled; `abstractauto.autoexecdata[0]` and `autoexecprogbuf` with exact read-back | Param | OpenOCD progbuf memory path, probe-rs probe, Spike default |
| HSR-12 | `dcsr` (cause, step, stepie, stopcount, stoptime, ebreakm/s/u, prv writable, nmip), `dpc`, `dscratch0` (`hartinfo.nscratch` ≥ 1); `ebreak` and `c.ebreak` enter debug mode when `ebreak*`=1; `fence.i` from progbuf makes debugger writes visible | Fixed (core side) | all |
| HSR-13 | SBA: PARA_SBA default on; `sbversion`=1, `sbasize` = system address width, `sbaccess8/16/32` (+64 for RV64), `sbautoincrement`, `sbreadonaddr`, `sbreadondata`, `sbbusyerror`, `sberror` with exact `sbaddress` after errors | Param, default on | J-Link RTT, IAR Live Watch, TRACE32 run-time, probe-rs, OpenOCD sampling |
| HSR-14 | Triggers: PARA_NTRIG default 4; `tselect` WARL read-back; `tinfo` present; type 6 (`mcontrol6`) by default, type 2 selectable; execute/load/store, match 0/1/2/3 (equal, NAPOT, ≥, <), `chain`, `dmode`, `action`=0/1, `timing`=before for load/store; `tdata1/2` read back exactly; write 0 disables | Param | OpenOCD, GDB Z1–Z4, J-Link, TRACE32, IAR |
| HSR-15 | Multi-hart: `hasel` + hart array window and `haltsum0` when NHART > 1; `dmcs2` halt/resume groups as parameter; correct with groups unused | Param | OpenOCD SMP, TRACE32 |
| HSR-16 | Authentication: PARA_AUTH default off (`authenticated`=1); when on, the `authdata` handshake follows the spec and is tested with OpenOCD `riscv authdata_*` | Param | OpenOCD, Spike `--dm-auth` |
| HSR-17 | Not implemented, reported correctly: Quick Access, `aarsize`=4, `confstrptr` (= 0), custom DM registers | Fixed | all tools tolerate `cmderr`=2 / zero |
| HSR-18 | Debug clock and reset: TAP/DTM/DM on an always-on power and reset domain; document maximum TCK as a fraction of the DM clock (reference point: ESP32-C3 about 1/4–1/6 of the CPU clock) | Fixed | TRACE32, Espressif |
| HSR-19 | Board/package guidance in the integration guide: VTref without series resistor, pull-ups on TMS and TRSTn, RTCK tied low if unused, standard 20-pin/10-pin headers | Doc | V17–V20 |
| HSR-20 | cJTAG OScan1 (TAP.7) as a later option with TMSC keeper and escape/Online Activation Code (OAC) sequence support | Later | J-Link, TRACE32, OpenOCD `ftdi oscan1_mode` |

## 7. Pre-silicon compatibility verification flow

1. **Golden baseline (Spike).** Run `riscv-tests/debug` (`gdbserver.py`) on Spike configured like our DM (`--dm-progsize 2`, `--dm-sba 32/64`, `--dm-auth` when enabled, `--dmi-rti N`). Record pass / fail / not-applicable per test.
2. **RTL harness.** Verilator top: TAP + DTM + DMI + DM + a hart model (or the real core) with debug mode, progbuf execution and Sdtrig. JTAG bridge: pulp `SimJTAG` + DPI `remote_bitbang` (SHL-0.51, reusable with attribution) or a `jtag_vpi` server; print `Listening on port N` for `testlib.py`.
3. **OpenOCD cfg** for RTL: `adapter driver remote_bitbang`, `jtag newtap … -irlen 5 -expected-id <IDCODE>`, `target create … riscv`, RAM work area, `gdb_report_data_abort enable`, `gdb_report_register_access_error enable`.
4. **riscv-tests target file** `targets/VLSIT/<cfg>.py` with xlen, misa, RAM, bad address, reset vector, trigger count, progbuf size, `honors_tdata1_dmode`, `support_*` flags; run the full suite per parameter set via `--sim_cmd`; results must equal step 1.
5. **Memory-path matrix.** Repeat the memory tests with `riscv set_mem_access progbuf`, `sysbus`, `abstract` separately (covers J-Link's fixed order).
6. **Reset matrix.** `ndmreset`, `hartreset`, `resethaltreq`, and the SoC nSRST path, each followed by halt-at-reset-vector checks.
7. **Second client.** probe-rs on the FPGA prototype (XVC or FTDI/CMSIS-DAP) — exercises `dtmcs.idle`, `abstractauto` read-back, `hartreset` first, SBA-first memory.
8. **DMI-level directed tests + SystemVerilog Assertions (SVA)** for `cmderr`, busy, `sberror`, `hartsel`/`hasel`, `havereset`, triggers, with Spike `debug_module.cc` as field-level reference. This replaces `riscv test_compliance`, which upstream OpenOCD no longer has.
9. **Front-end smoke test** on FPGA: VS Code cortex-debug or Zephyr `west debug` (Live Watch/RTT via SBA); commercial probes (J-Link, TRACE32) if available in the lab.

## 8. Impact on the parent study

- Confirms the parent recommendation (option 2: core + multi-core + security, parameterised; trace as separate IP).
- Moves SBA from "option" to "parameter, default on" (four of six tools degrade without it).
- Adds `hartreset` and an SoC reset-request output as requirements (probe-rs, TRACE32, IAR), although OpenOCD does not use them.
- Confirms that riscv-dbg (parent R01) lacking Quick Access and Access Memory is not a host-compatibility problem: no ring-1 tool requires either.

## 9. Open decisions for the user

1. Debug Spec target: 1.0 with 0.13.2-compatible behaviour (recommended) or 0.13.2 only.
2. SBA default on (recommended) and data widths (32 or 64).
3. Progbuf size default 2 + `impebreak` (recommended, matches Spike) or larger.
4. Trigger default count 4 and default type 6 (recommended) or type 2.
5. Simulation JTAG bridge: `remote_bitbang` (recommended for first bring-up) or `jtag_vpi`.
6. cJTAG OScan1 in the first release or later (recommended later).
7. Commercial probes available for lab checks (J-Link, TRACE32, I-jet)?

## 10. Evidence limits and confidence

- No tool was built or run; all OpenOCD, GDB, probe-rs and Spike statements come from source reading at the listed commits. Four OpenOCD claims were re-checked by us against `ff85231e` (`dmstatus.version` 2/3; `dtmcs.idle` stored but unused; no `hartreset`/`keepalive`/`resethaltreq`; `misa` probe writes bits 24:0 — the agent's first note said 25:0 and was corrected).
- OpenOCD `op=2` handling and `abstractauto` read-back behaviour are inferred, not exercised (notes_hostsw_openocd.md open questions 1–2).
- Commercial requirements are limited to public documents; Lauterbach, IAR, Ashling and SiFive give no explicit spec-version list; no vendor states a minimum progbuf size.
- The 256-poll halt limit has no time base in OpenOCD; HSR-09 is a design margin, to be measured in simulation.
- Confidence: high for open-source items (code locators), medium for commercial items, low for Andes/WCH (mirrors).

## 11. Abbreviations

| Abbreviation | Expansion |
|---|---|
| AP | Access Port (Arm CoreSight) |
| BSCAN | Boundary-Scan user instruction (FPGA JTAG tunnel) |
| CMSIS-DAP | Common Microcontroller Software Interface Standard – Debug Access Port |
| CSR | Control and Status Register |
| cJTAG | compact JTAG, IEEE 1149.7 |
| DM | Debug Module |
| DMI | Debug Module Interface |
| DTM | Debug Transport Module |
| FPR | Floating-Point Register |
| GDB | GNU Debugger |
| GPR | General-Purpose Register |
| HSR | Host-Software Requirement (ID prefix of this addendum) |
| IR | Instruction Register (JTAG) |
| JTAG | Joint Test Action Group, IEEE 1149.1 test access port |
| LLDB | LLVM debugger |
| NAPOT | Naturally Aligned Power-Of-Two (address range match) |
| OAC | Online Activation Code (cJTAG) |
| OScan1 | IEEE 1149.7 2-pin scan format 1 |
| RDC | Reset Domain Crossing |
| RSP | GDB Remote Serial Protocol |
| RTT | SEGGER Real-Time Transfer |
| SBA | System Bus Access |
| SMP | Symmetric Multi-Processing |
| SVA | SystemVerilog Assertions |
| SVD | System View Description |
| TAP | Test Access Port |
| TCK / TMS / TMSC / TCKC | JTAG clock / mode select; cJTAG data / clock |
| TRSTn / nSRST | JTAG test reset / system reset pin (active low) |
| VTref | target reference voltage pin |
| WARL | Write Any, Read Legal |
| XLEN | integer register width (32 or 64) |
| XVC | Xilinx Virtual Cable |

## 12. Deliverables of this addendum

| File | Content |
|---|---|
| `vlsit_host_software_study.md` | this addendum |
| `work/evidence_hostsw_openocd.csv`, `work/notes_hostsw_openocd.md` | OpenOCD fork + upstream source evidence |
| `work/evidence_hostsw_tools.csv`, `work/notes_hostsw_tools.md` | GDB, LLDB, probe-rs, riscv-tests, Spike, simulation hooks, front ends, trace decoders |
| `work/evidence_hostsw_vendors.csv`, `work/notes_hostsw_vendors.md` | commercial probe and IDE documents |
