# Commercial RISC-V debug probes and IDEs: what they need from the target debug hardware

Scope: public vendor documentation only (web pages and public PDFs). There were no logins and no bypass attempts. All sources were accessed 2026-12-12.
The evidence rows are in `evidence_hostsw_vendors.csv` (70 rows, source IDs V01..V20).
Paraphrases are our own wording.

## 1. Source table

| ID | URL | Title / section | Doc date or version | Accessible |
|---|---|---|---|---|
| V01 | https://kb.segger.com/J-Link_RISC-V | SEGGER KB "J-Link RISC-V" | live wiki | yes |
| V02 | https://kb.segger.com/J-Link_cJTAG_specifics | SEGGER KB "J-Link cJTAG specifics" | live wiki | yes |
| V03 | https://kb.segger.com/RTT | SEGGER KB "RTT" (RISC-V specifics) | live wiki | yes |
| V04 | https://kb.segger.com/Memory_accesses | SEGGER KB "Memory accesses" | live wiki | yes |
| V05 | https://www.segger.com/risc-v/ | SEGGER "RISC-V Support from SEGGER" | live page | yes (marketing only) |
| - | https://segger.com/products/debug-probes/j-link/technology/cpus-and-devices/risc-v-support | J-Link RISC-V support page | - | redirected to the home page; no content |
| V06 | https://www2.lauterbach.com/pdf/debugger_riscv.pdf | Lauterbach "RISC-V Debugger and Trace" | Release 09.2026 | yes (public PDF; read as text, file not kept) |
| V07 | https://wwwfiles.iar.com/riscv/EWRISCV_DebuggingGuide.pdf | IAR "C-SPY Debugging Guide for RISC-V" | 12th ed. Oct 2023 (EWRISCV 3.30.x) | yes (15.5 MB PDF; read as text in scratch, deleted) |
| V08 | https://docs.iar.com/ewriscv/3.4x/en/.../--drv_system_bus_access.html | IAR "--drv_system_bus_access" | EWRISCV 3.4x | yes |
| V09 | https://docs.espressif.com/projects/esp-idf/en/stable/esp32c3/api-guides/jtag-debugging/index.html | ESP-IDF "JTAG Debugging" (ESP32-C3) | stable | yes |
| V10 | https://docs.espressif.com/projects/esp-idf/en/stable/esp32c3/api-guides/jtag-debugging/tips-and-quirks.html | ESP-IDF "Tips and Quirks" | stable | yes |
| - | .../jtag-debugging/configure-ft2232h-jtag.html | ESP-IDF FT2232H page | - | 404 |
| V11 | https://www.ashling.com/ashling-opella-xd/ | Ashling "Opella-XD" | live page | yes |
| V12 | https://ashling.com/wp-content/uploads/2025/11/ds336-riscfree.pdf | Ashling DS336 "RiscFree SDK" | v2.1 | yes |
| - | Opella-XD datasheet ds337 | - | - | not fetched (not found by URL) |
| V13 | https://obscuredarling.github.io/qwpo4578/ref/Andes_ICE_Management_Software_UM067_V4.1.pdf | Andes ICEman UM067 V4.1 (third-party mirror) | 2025-09 | no (404 on fetch; search snippet only) |
| - | https://www.mouser.com/catalog/specsheets/AndeShape_AICE-MICRO_R1.2_PB199_V1.0.pdf | AndeShape AICE-MICRO product brief | - | no (timeout) |
| V14 | https://mi-v-ecosystem.github.io/SoftConsole-Documentation/SoftConsole-v2022.2-RISC-V/using_softconsole/debugging.html | Microchip SoftConsole v2022.2 "Debugging" | v2022.2 | yes |
| V15 | https://static.dev.sifive.com/dev-tools/FreedomStudio/2021.04/freedom-studio-manual-2021-04.pdf | SiFive "Freedom Studio User Manual" | 2021-04 | yes (read as text; file not kept) |
| V16 | https://code.nolog.cz/Kizarm/RISC-V/raw/branch/main/V003/doc/RISC-V%20QingKeV2%20Microprocessor%20Debug%20Manual.pdf | WCH "QingKeV2 Microprocessor Debug Manual" (third-party mirror of the WCH document) | V1.0 | yes (the official wch-ic.com link redirected to the home page) |
| V17 | https://www.olimex.com/Products/ARM/JTAG/ARM-USB-TINY-H/ | Olimex ARM-USB-TINY-H | live page | yes |
| V18 | https://kb.segger.com/20-pin_J-Link_Connector | SEGGER "20-pin J-Link Connector" | live wiki | yes |
| V19 | https://arm-software.github.io/CMSIS_5/DAP/html/group__DAP__Info.html | Arm CMSIS-DAP "DAP_Info" | CMSIS 5 | yes |
| V20 | https://docs.espressif.com/projects/esp-iot-solution/en/latest/hw-reference/ESP-Prog_guide.html | Espressif "ESP-Prog guide" | latest | yes |
| - | https://digilent.com/reference/programmers/jtag-hs2/reference-manual | Digilent JTAG-HS2 reference manual | - | no (HTTP 403) |

## 2. SEGGER J-Link / Ozone / RTT (V01-V05, V18)

- **Spec versions** ("1 Debugging"): J-Link supports 0.11, 0.13.2 and 1.0. "1.3 Limitations" warns that pre-ratification 1.0 release candidates may not work. Implement either ratified 1.0 or 0.13.2 exactly, not a mixture.
- **Transport** ("1.1 Supported Interfaces"): J-Link supports JTAG-DTM and DMI behind a CoreSight DAP over SWD or JTAG. In the DAP case the user must give the AP index and the DMI base in a script, because J-Link has no ROM-table discovery for RISC-V ("4.1 RISC-V behind a CoreSight DAP").
- **Memory access** ("2 Memory accesses", "2.1"):
  - J-Link auto-detects the method from progbufsize and sbcs.sbasize. Abstract memory access is always assumed available.
  - While the hart is halted, the order of preference is progbuf, then SBA, then abstract memory access. While it runs, only SBA is usable.
  - The user cannot force a method.
  - No minimum progbuf size is stated. A progbuf-only, SBA-only or abstract-only DM all work.
- **DM features never mentioned** on the page: impebreak, quick access, abstractauto, authentication, hasel, resethaltreq.
- **Multi-hart / multi-DM**: J-Link debugs one hart at a time. Halt/resume groups and multiple DMs are not supported.
- **Triggers** ("1.2", "1.3", "3 Watchpoint support"):
  - Execute breakpoints use mcontrol (type 2) and mcontrol6 (type 6).
  - itrigger, etrigger and tmexttrigger are not used.
  - With timing=after, the reported PC can differ from the breakpoint address.
  - Watchpoints: only three address/data combinations are supported (addr-exact/data-exact, addr-exact/data-any, addr-any/data-exact).
- **JTAG** ("4 JTAG chain auto-detection"): J-Link expects IR length 5 for a RISC-V TAP. It knows TAPs by IDCODE. An unknown single TAP with IRLen 4 or 5 is still selected automatically. Multi-TAP chains may need a JTAGConf setting or a script.
- **Cache** ("5 Cache Handling"): J-Link has no generic cache maintenance and does not rely on fence.i. A device script may be needed when software breakpoints and an I-cache are both present.
- **cJTAG** (V02):
  - J-Link supports IEEE 1149.7 in OScan1 format. It has a standard connect sequence and a short one ("SetcJTAGInitMode = 1", for partial implementations such as the SiFive E31 Arty).
  - The target must release TMSC on the TCKC rising edge and implement a keeper on TMSC. SEGGER says missing or buggy keepers are common on RISC-V parts; its workaround forces at least 500 kHz.
- **RTT** (V03 "RISC-V specifics"): non-intrusive RTT uses SBA, which J-Link detects automatically, or an AHB/AXI-AP when behind a DAP. Without either, RTT falls back to "stop mode": the probe halts, reads and resumes the CPU, costing hundreds of µs per poll.
  - V04 lists RISC-V only under stop mode, which is inconsistent with V03. Treat background RTT over SBA as depending on the J-Link version.
- **Ozone / trace** (V05): Ozone gained RISC-V semihosting. J-Trace PRO streaming trace is announced only for SiFive cores with BTM (Nexus-style), so there is no generic E-Trace or N-Trace claim.
- **Connector** (V18): the 20-pin pinout is:

  | Pin | Signal | Note |
  |---|---|---|
  | 1 | VTref | no series resistor |
  | 3 | nTRST | pulled high, kept separate from system reset; J-Link works without it, with some limits |
  | 5 | TDI | |
  | 7 | TMS | pull-up |
  | 9 | TCK | |
  | 11 | RTCK | tie to GND if not used |
  | 13 | TDO | |
  | 15 | nRESET | |
  | 19 | 5 V out | |

## 3. Lauterbach TRACE32 (V06, manual release 09.2026)

- **Spec version** ("Debug Specification for External Debug Support"): the driver follows "the official" external debug specification and points to the latest ratified release. There is no explicit list of supported revisions, so 0.13.2 vs 1.0 support cannot be verified from this text.
- **Topology** ("Implicit JTAG-DTM + DM Configuration"): the default is one JTAG-DTM on the port and one DM at DMI 0x0. Explicit RVDMIAP/COREDEBUG settings cover other cases: daisy chains, CoreSight APB-AP access, and multiple DMs. Example scripts use the standard IR length 5.
- **cJTAG** ("JTAG-DTM with cJTAG port"; "CJTAGFLAGS"): IEEE 1149.7 is supported. Workaround flags exist for:
  - no TCA scan
  - no keeper
  - inverted SREDGE
  - old opcodes before cJTAG 1.14
  - APFC unlock
  - OAC required

  Star-2 TCA addressing is also supported.
- **Memory access** ("SYStem.MemAccessStop", "SYStem.MemAccess"):
  - While halted, the method is AUTO, abstract access memory, progbuf or SB, and the user can force one.
  - Run-time access uses SBA or a bus AP, or else stop-and-go.
  - The optional **Quick Access** abstract command is used for minimally intrusive run-time access.
- **DM reset** ("SYStem.Option.DMACTiveRESet", default ON): the debugger clears and then sets dmcontrol.dmactive at connect.
- **Reset** ("SYStem.Option.ResetMode"):
  - The default is **SRST**, the nSRST pin of the connector. Other methods are SRST2 (the DM must be fully accessible while SRST is asserted), NDMRST (ndmreset) and HartRST (hartreset).
  - A halt request is issued around the reset to stop at the reset vector.
  - External resets are detected on nSRST by default ("SYStem.Option.ResetDetection").
- **Availability** ("Hart State: Unavailable"): dmstatus any/allunavail are displayed. The DM, DMI and JTAG should stay powered and accessible while harts are in reset or powered down.
- **Multicore**: SMP, selective SMP, AMP and multiple DMs are configured with HART.INDEX and CORE.ASSIGN.
- **Breakpoints** ("On-chip Breakpoint Resources"):
  - Address/data match triggers are optional and shared between instruction and data breakpoints.
  - Ranges use mask (NAPOT) matching when possible, otherwise two triggers.
  - Software breakpoints use EBREAK and need read/write access to the memory.
- **Trace** ("RISC-V Trace Standards"): Lauterbach supports:
  - both N-Trace and E-Trace (v2.0 naming)
  - Trace Control Interface v1.0 blocks: encoder, funnel, SRAM sink and system-memory sink, PIB (Mictor38 or MIPI20 connector), ATB bridge
  - legacy SiFive Nexus v0

  Each trace control block is up to 4 KB and must be 4 KB aligned.
- **Connector** ("RISC-V Debug Cable with 20 pin Connector"): the pinout follows the Arm 20-pin layout with VREF, TRST-, TDI, TMS, TCK, RTCK, TDO and RESET-. Pins 2, 17 and 19 must not be connected on the target.
- **Troubleshooting**: debugging fails if nTRST is tied to GND. For FPGA or emulation targets, start at a 50 kHz JTAG clock.

## 4. IAR C-SPY / I-jet (V07, V08)

- **Interface** ("I-jet : Interface"): JTAG (the default) or cJTAG. Speed is auto or manual.
  - With several TAPs or harts, the user sets the TAP position, the hart index and the preceding bits. Chains with non-RISC-V TAPs are supported.
  - No debug-spec version is stated.
- **Reset** ("I-jet : Setup"): the reset strategies are:
  - software: set PC and SP
  - hardware: nSRST pulse, 300 ms by default
  - core: a single hart, which maps to hartreset
  - system: all harts and peripherals, with reset-vector catch; maps to ndmreset plus halt on reset

  All strategies halt after reset. The delay after nSRST release can be configured because the chip may hold the core in internal reset.
- **SBA** ("Allow system bus access"; `--drv_system_bus_access`): the user must declare SBA; it is not auto-detected. Live Watch and live Memory windows require it.
- **Breakpoints**: stepping in flash uses hardware breakpoints. When they run out, C-SPY falls back to slow instruction stepping.
- **Multicore**: SMP and AMP with I-jet or I-jet Trace.
- **Trace** ("Requirements for using Nexus-based trace"): only SiFive Nexus-based trace is supported (SRAM sink, or external trace with I-jet Trace). E-Trace is not mentioned in this edition.

## 5. Other tool chains (brief)

| Tool / vendor | Transport | Spec version | Non-standard points |
|---|---|---|---|
| Ashling Opella-XD / RiscFree (V11, V12) | JTAG, cJTAG, IJTAG, EJTAG, SWD; TCK 1 kHz to 100 MHz; I/O 0.9 to 3.6 V; 12-way 0.1" RISC-V adapter | not stated publicly | SoC-wide breakpoints (halt all cores); JTAG over TCP/IP to simulators and emulators (VCS, Verilator, Palladium, Veloce, HAPS, ZeBu) |
| Andes ICEman / AICE (V13) | 4-wire JTAG and the Andes 2-wire "SDP" via separate configs; AICE-MICRO is FT2232H based and works with OpenOCD | not verifiable | Official manual not publicly reachable; low confidence |
| SiFive Freedom Studio (V15) | OpenOCD (Olimex) or J-Link (including on-board OB); UI selects JTAG, cJTAG or **BSCAN** (DTM tunnelled through an FPGA user-IR); IP packages after 2019.08 declare the protocol | not stated | Runtime PC sampling with OpenOCD/Olimex |
| Microchip SoftConsole (V14) | Bundled OpenOCD with FlashPro3/4/5 or Olimex; default TCK 6 MHz (Olimex 2 MHz); RISC-V board script `board/microsemi-riscv.cfg` | not stated | GDB is set to `mem inaccessible-by-default off` and a long remote timeout |
| Espressif ESP32-C3 (V09, V10) | Standard JTAG TAP through on-chip USB-Serial/JTAG (chip rev v0.3+) or pad JTAG plus FT2232H (ESP-Prog); no SWD; no TRST pin; SRST optional | 0.13-style DM (sample log: IDCODE 0x00005c25, datacount=2, progbufsize=16, 1 hart) | Espressif OpenOCD fork; max TCK tied to CPU clock (20 MHz at 80 MHz CPU, 26 MHz at 160 MHz); 8 hardware breakpoints and 8 watchpoints |
| WCH-Link (V16) | Proprietary single-wire SDI on SWIO; pulse-width-coded bits; 7-bit address, rw bit, 32-bit data, even parity | DM claims 0.13.2 | No JTAG-DTM; no SBA; trigger module unsupported; progbuf 8, datacount 2; cmderr=6 reused for "parity error"; other WCH parts use a 2-wire RVSWD (community sources). Not a compatibility target for us |

## 6. Probe hardware facts for the chip designer (V17-V20, plus V02, V06, V09, V18)

- **Headers**:
  - 20-pin Arm-style (J-Link, Lauterbach, Olimex): VTref, nTRST, TDI, TMS, TCK, RTCK, TDO, nRESET. RTCK is optional; ground it or leave it unconnected as the vendor says.
  - 10-pin Cortex-style and 12-way (Ashling) headers also exist. The pinout of the 10-pin and Ashling 12-way headers was not available in the pages we read.
  - ESP-Prog has a 3.3 V / 5 V selectable FT2232HL JTAG header, and delays JTAG connection until the target has powered up.
- **VTref**: VTref must come from the target I/O rail without a series resistor (V18). Olimex accepts 2.0 to 5.0 V. Ashling accepts 0.9 to 3.6 V.
- **TRSTn**: optional for J-Link and absent on the ESP32-C3. It must never be tied to GND (Lauterbach). Use a pull-up and keep it separate from system reset.
- **SRSTn**: Lauterbach uses nSRST by default and IAR's "hardware" reset uses it. OpenOCD flows (Espressif) treat it as optional. Provide an open-drain or bidirectional SRSTn and a working ndmreset.
- **cJTAG**:
  - Probes need TMSC with a keeper and release on the TCKC rising edge (V02).
  - J-Link uses OScan1 only.
  - Lauterbach has workaround flags for partial implementations.
  - SiFive tools expose cJTAG as a launch option.
- **TCK**:
  - Without RTCK, Olimex advises TCK of at most about clk/6.
  - ESP32-C3 limits TCK to about 1/4 to 1/6 of the CPU clock.
  - Probes go up to 100 MHz (Ashling) and 50 MHz (J-Link ULTRA+, as quoted in V03).
  - Lauterbach recommends 50 kHz for FPGA bring-up.
- **CMSIS-DAP**: JTAG is an optional capability bit, so an SWD-only CMSIS-DAP probe cannot reach a JTAG-DTM.

## 7. Combined vendor requirements

**MUST**
1. A standard JTAG-DTM TAP with IR length 5 at a known chain position, plus a valid IDCODE. (J-Link auto-detection, Lauterbach and IAR defaults.)
2. One DM at DMI base 0x0 for the zero-configuration case. (J-Link supports only one DM; this is the Lauterbach implicit configuration.)
3. At least one working memory path when halted: progbuf, SBA or abstract access memory. J-Link assumes abstract access memory exists when there is neither progbuf nor SBA.
4. For cJTAG: OScan1 support, a TMSC keeper, and TMSC release on the TCKC rising edge.
5. An EBREAK path to debug mode (dcsr.ebreakm/s/u) so that software breakpoints work.
6. A DM that survives a dmactive reset at connect (Lauterbach default) and keeps the DTM state.

**SHOULD**
1. Implement **SBA**. It is needed for:
   - IAR Live Watch and live memory
   - J-Link run-time memory access and background RTT
   - Lauterbach real-time access (E: access class)
2. Implement ratified 1.0 or 0.13.2 exactly, not an RC-level 1.0 (J-Link).
3. Provide triggers of type mcontrol (2) or mcontrol6 (6) with:
   - execute matching with timing=before
   - load/store address matching
   - data-value matching or chaining, for the J-Link watchpoint combinations
   - NAPOT/mask matching (Lauterbach ranges)
   - at least 2 triggers, 4 or more preferred (IAR stepping in flash)
4. Support all of the following reset paths:
   - the nSRST pin, with the DM accessible during SRST
   - ndmreset
   - hartreset
   - halt-on-reset (resethaltreq, or haltreq held across reset)

   This lets the Lauterbach SRST/SRST2/NDMRST/HartRST modes and the IAR hardware/core/system strategies all work.
5. Keep the DM, DMI and TAP in an always-on domain, and report anyunavail/allunavail correctly (Lauterbach).
6. Make progbuf `fence.i` effective, or keep the I-cache coherent with debugger writes (J-Link cache note).
7. Document the maximum ratio of TCK to the DM clock.
8. Board guidance: VTref without a series resistor, a pull-up on TMS, a pull-up on TRSTn (never GND), RTCK grounded if unused, and Lauterbach pins 2, 17 and 19 left unconnected.

**MAY**
1. Quick Access abstract command (Lauterbach run-time access).
2. Halt groups. J-Link does not use them; Ashling SoC-wide breakpoints would benefit.
3. Multiple DMs. Lauterbach supports them, J-Link does not.
4. DMI behind a CoreSight APB-AP. J-Link and Lauterbach support it, but J-Link needs a script.
5. cJTAG Star-2 (TCA). Lauterbach only.
6. Trace:
   - N-Trace and E-Trace with Trace Control Interface v1.0 (Lauterbach)
   - SiFive Nexus/BTM (J-Trace, IAR)
   - each trace control block 4 KB and 4 KB aligned
7. FPGA BSCAN tunnelling (SiFive) and JTAG-over-TCP for simulation (Ashling).

**NOT-USED by at least one vendor**: itrigger, etrigger and tmexttrigger, halt/resume groups, and multiple DMs (all J-Link). WCH's proprietary SDI is not compatible with any JTAG tool.

## 8. Conflicts or differences against OpenOCD behaviour

The OpenOCD side below is our general understanding of upstream OpenOCD's riscv-013 target. Another task is verifying it; it is **not** verified in this task.

1. **Memory access order**:
   - J-Link: progbuf, then SBA, then abstract when halted, and the user cannot override it.
   - Lauterbach and OpenOCD: the user can choose the order.
   - Impact: a buggy progbuf path cannot be avoided under J-Link. All three paths must be correct.
2. **SBA detection**: IAR needs the user to declare SBA; J-Link, Lauterbach and OpenOCD detect it from sbcs. There is no hardware conflict, but SBA must be reported correctly.
3. **Halt groups and multiple DMs**: OpenOCD can use dmcs2 halt groups for SMP and can walk nextdm. J-Link supports neither.
   - Impact: SMP stop latency under J-Link depends on software halts per hart.
   - Keep the design working with halt groups disabled.
4. **Quick Access**: Lauterbach uses it when present; OpenOCD does not. It is optional and causes no conflict, but if implemented it must be correct, because Lauterbach will use it.
5. **Default reset**:
   - Lauterbach defaults to the nSRST pin; IAR "hardware" reset also uses nSRST.
   - OpenOCD RISC-V flows usually use ndmreset, and Espressif says SRST is weakly supported.
   - Impact: provide both.
6. **Spec revisions**: J-Link rejects 1.0 RC behaviour, and Lauterbach gives no explicit revision list. No public vendor statement says 1.0 (dmstatus.version=3) is unsupported; J-Link lists 1.0 as supported.
7. **cJTAG**: J-Link uses OScan1 with a full or short connect sequence, and Lauterbach has its own workaround flags. OpenOCD cJTAG support depends on the adapter and fork.
   - Impact: a TAP.7 needs a full escape/OAC/EC sequence and keeper behaviour to work with all of them.
8. **DMI behind a CoreSight AP**: J-Link and Lauterbach need user scripts with the AP index and base, and OpenOCD needs its own configuration. No auto-discovery exists anywhere, so prefer a plain JTAG-DTM as the primary path.
9. **Trace**: commercial tools support N-Trace (Lauterbach) or SiFive Nexus (IAR, J-Trace), while OpenOCD has limited trace support. Choosing E-Trace only would exclude IAR and J-Trace today.

## 9. Not verifiable from public sources

- Explicit list of debug spec revisions for Lauterbach, IAR, Ashling, Andes, SiFive and Microchip.
- Minimum progbuf size or datacount demanded by any commercial tool. None is stated; J-Link explicitly accepts 0.
- Vendor use of impebreak, abstractauto, authentication, hasel, resethaltreq and sbcs widths. These are not mentioned in the public pages.
- Andes ICEman/AICE details: the manual was only on a mirror that returned 404, and the Mouser product brief timed out.
- Digilent JTAG-HS2 electrical data (HTTP 403).
- Opella-XD datasheet (ds337) and the RISC-V 12-way adapter pinout.
- Pinouts of the 10-pin Cortex and cJTAG headers, and TMSC/TCKC pin mapping for J-Link or Lauterbach.
- Whether J-Link background RTT over SBA is current behaviour, given the V03/V04 inconsistency.
- IAR content newer than the Oct 2023 guide (3.4x), except the SBA option page.
