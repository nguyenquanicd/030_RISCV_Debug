# RISC-V Debug System for SoCs — Feature, Architecture and Integration Study

| Item | Value |
|---|---|
| Target | On-chip debug system of a RISC-V system-on-chip (SoC): JTAG transport, Debug Module, core Debug Mode, triggers, trace, multi-hart and security features |
| Question | Which functions and features are needed so that a standard probe and standard host software (OpenOCD and GDB) can connect, how common is each in products, papers and open RTL, and how should the IP be organized |
| Research profile | `full` (products + papers + RTL repositories), chosen by the user on 2026-12-12 |
| Source mode | `search` (user choice "search for everything"); 2 papers were later supplied by the user because the publisher sites blocked scripted download |
| Status | See section 3 (`check` result) |
| Date | 2026-12-12 |
| IP folder | `VLSIT_OPEN_IP_CORE/030_RISCV_Debug` |

## 1. Executive summary

**Target and question.** This study covers the debug subsystem of a RISC-V SoC. The aim is to find what a debug IP must provide so that the GNU Debugger (GDB) and the Open On-Chip Debugger (OpenOCD) can connect through a standard Joint Test Action Group (JTAG, IEEE 1149.1) probe. It also asks which optional blocks (hardware triggers, processor trace, multi-hart control and debug security) are common, and how each is built.

**Evidence base.** The corpus has three populations:
- 10 product families documented in manufacturer or design-house datasheets and reference manuals (D01–D10).
- 10 distinct peer-reviewed full-text papers (P01–P04, P06–P09, P12, P13; P10 is the journal version of P07 and is counted once).
- 15 licensed RTL repositories pinned at commits (R01–R15).

The standards (RISC-V Debug Specification 0.13.2 and 1.0, Efficient Trace for RISC-V (E-Trace), N-Trace, IEEE 1149.1 and IEEE 1149.7) are a separate evidence class and are not counted.

**Top findings** (rates are corpus occurrence rates, not market share):
1. **Mandatory core.** Every product family that documents the feature has the following four: run control with reset (9/9), core Debug Mode with `dcsr`/`dpc`/`dscratch` (9/9), at least one address-match trigger (9/9), and the Access Register abstract command (6/6). The JTAG Test Access Port (TAP) with the Debug Transport Module (DTM) appears in 6/7 families; the exception is RP2350, which uses Serial Wire Debug (SWD). These features form the minimum OpenOCD-compatible set [S1 ch.3, ch.4, ch.6].
2. **The specification generation in shipped products is still 0.13 / 0.13.2.** 9 of 10 families claim 0.13 or 0.13.2. Only ESWIN EIC7700X (SiFive P550) claims 1.0 [D01 p306]. In open RTL only neorv32 (R04) and the SpinalHDL library (R09) claim 1.0. A new IP should implement 1.0 and stay compatible with 0.13.2 debuggers. OpenOCD's `riscv-013` driver serves both, because both use DMI version 1.
3. **Execution-based Debug Modules dominate.** 5/5 assessable product families and 6/8 repositories run abstract commands as instructions on the hart, using a debug ROM and a program buffer. Program buffers range from 1 to 16 words. Quick Access (1/4 families, 0/8 repos) and Access Memory (1/5 families, 2/8 repos) are rare.
4. **Optional features vary widely.** System Bus Access is in 5/7 families and 5/8 repos, multi-hart selection in 5/7 families, and debug authentication in 4/5 families but only 2/8 repos, of which one is labelled "unsecure" by its authors. Debug disable/lock is in 4/4 families. Halt/resume groups are in 2/3 families and 2/8 repos.
5. **Trace is the least mature area.** It is present in 3/5 assessable families (one E-Trace, one Nexus/N-Trace, one message-based). Every documented sink writes to on-chip memory; no family in the corpus brings RISC-V trace out on pins. In open RTL there is one E-Trace encoder (R11) and no N-Trace, funnel or timestamp unit.
6. **Triggers beyond address match are rare in products.** The instruction-count trigger (`icount`) and the interrupt/exception triggers are in 0/4 assessable families but in 3/10 and 2/10 repositories.

**Confidence and limits.** Confidence is high for findings 1–3, where several independent sources agree, and medium for findings 4–6, where denominators are small because most datasheets are silent. The paper corpus contributes little at the register level. No paper gives a measured Debug Module area, an IDCODE value or an OpenOCD configuration. Section 12 lists the gaps.

## 2. Scope and method

- **Profile:** `full`. The user wanted both the product landscape and implementation references before defining a specification (rule R-027).
- **Blocks studied:** the user confirmed all four groups:
  1. Core path: JTAG TAP/DTM, Debug Module Interface (DMI), Debug Module (DM) and core Debug Mode (Sdext).
  2. Triggers (Sdtrig).
  3. Trace: E-Trace and N-Trace encoders, funnel and sink.
  4. Multi-core and security: halt groups, cross-trigger, authentication and lock, and compact JTAG (cJTAG, IEEE 1149.7).
- **Source mode:** search for everything (R-026). Batch 1 was proposed with 13 product documents, 15 papers and 15 repositories, at most 15 per catalog (R-031), and approved by the user on 2026-12-12. Four papers were blocked by the publisher sites (HTTP 403/420). The user downloaded two of them (P03, P04) in a browser, and they were registered as `user-authorized`. P05 failed for the user and was dropped on the user's instruction. P11 was not supplied.
- **Counts by origin:** 33 qualifying records in total. 31 came from the search: 10 datasheets, 8 papers counted (9 downloaded, with P10 counted once with P07) and 15 repositories. 2 papers came from the user (P03, P04).
- **Protocol:** the frozen question, inclusion and exclusion criteria, catalogs, exact queries and batch decisions are in [vlsit_research_protocol.md](vlsit_research_protocol.md). The candidate tables are in [vlsit_batch1_candidates.md](vlsit_batch1_candidates.md).
  - Catalogs: GitHub (skill search script and API), web search with manufacturer sites, MDPI, IOP, EDP Sciences, arXiv (only where acceptance at a peer-reviewed venue is stated), HAL and IEEE Xplore.
  - Date range: 2017 to 2026-12-12. Language: English, plus one Chinese manual (D08) and one Turkish paper (P02).
- **Deduplication:**
  - Products: one family key per vendor product family.
  - Papers: by DOI, then by title and authors. P10 shares a work key with P07.
  - Repositories: by normalized URL. Vendored or reused Debug Modules (R02 uses R01, R13 uses R01, R14 uses R03, R10 uses R09) are scored once. Rows marked "inherited" are excluded from repository rates by [work/vlsit_feature_rates.py](work/vlsit_feature_rates.py).
- **Extraction:** a frozen taxonomy of 29 features ([vlsit_feature_taxonomy.md](vlsit_feature_taxonomy.md)). Every source × feature cell is scored as P (explicit presence), A (explicit absence), NR (not reported) or AMB (ambiguous), with a page or line locator. The matrices are in `work/evidence_*.csv`, and the source notes are in `work/notes_*.md`.

## 3. Evidence inventory and quality

| Class | Qualifying | Shortfall vs profile | Exclusions |
|---|---:|---|---|
| Product families (datasheets/manuals) | 10 | none (10 required) | SiFive U74 and FE310 manuals: only third-party mirrors, so not downloaded. Nordic nRF54L VPR page: not verifiable. StarFive JH7110, GD32VF103, Nuclei Bumblebee: no Debug Module content. Andes and SiFive portals: login required. |
| Peer-reviewed full-text papers | 10 distinct | none (10 required) | P05 and P11 not obtained (publisher blocked scripted access; user could not supply P05). P14 is a preprint only and P15 is a 2-page extended abstract; both kept as context. P10 is a duplicate of P07. |
| RTL repositories (licensed, pinned) | 15 | none (5 required) | picorv32, darkriscv, ultraembedded/riscv: no Debug Module. openc910: proprietary non-standard debug. Unlicensed repositories excluded. |

**Quality notes.**
- **Products:** D09 (CV32E40P) and D10 (Ibex) come from design organisations rather than chip manufacturers, and they document only the core side of debug.
  - D08 is the official Chinese manual. It contradicts itself on program-buffer size: Table 1.1 says 4 words, section 11.3 says 2.
  - D05 defers DM register detail to an Andes manual that needs a login, so several D05 cells are NR.
- **Papers:** independence is limited.
  - P03 and P04 describe one design from one group; they are distinct publications, but about half of each repeats the other.
  - P07 (with P10), P08 and P09 come from one author group, so for trace (F22) they are one independent source.
  - Only P01 describes a specification-compliant DM, and only in one paragraph.
- **Repositories:** quality evidence differs widely. R01, R04, R05, R06, R11 and R12 ship testbenches or compliance flows. R08 implements the obsolete 0.11 specification.

The mechanical evidence gate (`check`) verifies manifest counts, unique keys, file presence and SHA-256 digests. It does not validate relevance or the truth of claims; those were checked manually (R-024). The `check` output at report time is recorded in section 13.

## 3a. Implementation references

| Repository@commit | Licence | HDL | Block/function covered | Architecture | Interfaces | Testbench/coverage | FPGA/silicon evidence | Defects or gaps found | Reuse verdict |
|---|---|---|---|---|---|---|---|---|---|
| R01 pulp-platform/riscv-dbg@643607e | SHL-0.51 | SystemVerilog | DM, JTAG DTM, SBA | Execution-based; debug ROM at 0x800; abstract-command FSM Idle/Go/CmdExecuting; progbuf 8, data 2 [R01 src/dm_pkg.sv:20] | DMI, generic req/gnt slave and SBA master, `debug_req` per hart | tb/, OpenOCD compliance tests (README) | Used in OpenTitan, CVA6, core-v-mcu silicon and FPGA | No Quick Access or Access Memory (`src/dm_mem.sv:499-500` commented out); no triggers or authentication; `hasel` forced 0; TCK must be slower than the system clock [README.md:26-33] | Strong base for a 0.13.2 DM; needs 1.0 updates |
| R02 lowRISC/opentitan rv_dm@db7b586 | Apache-2.0 | SystemVerilog | Wrapper of R01 | Adds TL-UL ports, life-cycle gating hardened with MuBi [rv_dm.sv:284] | TL-UL regs, memory window, SBA, optional TL-UL DMI | UVM (dv/) | OpenTitan silicon (Earl Grey) | No authentication; life cycle replaces it | Reference for security gating |
| R03 chipsalliance/rocket-chip@052ab7b | Apache-2.0 / BSD-3 | Chisel | DM, DTM, SBA, triggers, trace framework | Execution-based; Outer (DMI clock) / Inner (core clock) split with async crossing [Debug.scala:671-746]; halt groups, external triggers, authentication port | DMI, JTAG, APB, TileLink SBA | SimJTAG harness | Many silicon tape-outs (SiFive heritage) | cJTAG declared but not wired [Periphery.scala:24-39]; trace package has no concrete encoder | Best feature-complete reference (Chisel) |
| R04 stnolting/neorv32@6a05f82 | BSD-3-Clause | VHDL | DM 1.0, DTM, authenticator, triggers, trace buffer | Execution-based; FSM CMD_IDLE/CHECK/START/PENDING; up to 4 harts; progbuf 2 + impebreak | DMI, CPU bus, per-hart halt request | sim/ | FPGA (README) | TCK oversampled in `clk_i` (no CDC); shipped authenticator is unsecure [neorv32_debug_auth.vhd:4-7] | Compact 1.0 reference |
| R05 syntacore/scr1@6a4ed70 | SHL-2.0 | SystemVerilog | DM, DMI, TAP, hart debug unit (HDU), trigger unit (TDU) | Instruction-feeding hybrid, no debug ROM; detailed ABS_STATE FSM; Access Memory supported | JTAG + SCU chain, HDU pipeline port | sim/, riscv-tests | Commercial core heritage | `tdata1.chain` reads 0 despite "chaining supported" comment [scr1_pipe_tdu.sv:17,195] | Reference for a non-ROM DM |
| R06 chipsalliance/Cores-VeeR-EL2@3cefefd | Apache-2.0 | SystemVerilog/Verilog | DM (non-execution), TAP, DMI sync, triggers | Core command port; progbuf 0; 64-bit AXI4 SBA [el2_dbg.sv:30-34] | `dbg_cmd`, AXI4 SB, MPC halt/run pins | verification/block/dmi | Western Digital silicon heritage | `hartreset` tied 0 | Reference for a program-buffer-less DM |
| R07 XUANTIE-RV/openc906@b0c06eb | Apache-2.0 | Verilog | DM, DTM (5-wire + 2-wire), SBA, triggers | Instruction injection (ITR), REGACC FSM; halt groups, 1–4 external trigger pads | DTM–APB–DM, AXI/AHB SBA | smart_run tests | C906 silicon (Allwinner D1) | 2-wire TAP2 is proprietary, not IEEE 1149.7 [tdt_dtm_ctrl.v:96] | Reference for multi-core cross-trigger pads |
| R08 riscv-mcu/e203_hbirdv2@9f3e34f | Apache-2.0 | Verilog | Spec 0.11 DM and DTM | Debug RAM/ROM, no abstract commands | JTAG, ICB | riscv-tests/debug | FPGA | `o_ndreset`/`o_fullreset` tied 0 [sirv_debug_module.v:541-542]; 0.11 is obsolete | Do not reuse |
| R09 SpinalHDL/SpinalHDL@398ca6e | MIT (lib) | SpinalHDL | DM 1.0, JTAG DTM, SWD DTM, BSCAN tunnel | Non-execution (DebugHartBus operations) | JTAG, SWD, TileLink SBA | tester DebugModule tests | FPGA | `resethaltreq`/`hartreset` TODO [DebugModule.scala:128-130]; SWD DTM is not ratified | Reference for SWD transport |
| R10 SpinalHDL/VexiiRiscv@50cd27b | MIT | SpinalHDL | Core debug + triggers (uses R09) | Step FSM, type-2 triggers with chain | DebugHartBus | yes | FPGA | `dmode`/`step` TODOs | Context only |
| R11 pulp-platform/rv_tracer@b7e65fd | SHL-0.51 | SystemVerilog | E-Trace encoder | Formats 0–3; N retirement ports; APB configuration | E-Trace ingress, packet out | tb/ per module | FPGA (P07–P09 used it) | `time_i` unused; several E-Trace modes not implemented [README.md:31-48] | Only open E-Trace encoder |
| R12 lowRISC/ibex@9552204 | Apache-2.0 | SystemVerilog | Core Debug Mode + triggers | DBG_TAKEN_IF/ID controller states | `debug_req_i` | UVM debug tests | OpenTitan silicon | Execute-only triggers, no chain | Reference for core-side Sdext |
| R13 openhwfoundation/cva6@b5bb998 | SHL-0.51 | SystemVerilog | Full Sdtrig trigger module | mcontrol6, icount, itrigger, etrigger, chain, action select [triggers_pkg.sv:3-75] | `debug_req_i`, Altera vJTAG DMI | verif/ sdtrig tests | FPGA, silicon (CVA6 tape-outs) | vJTAG DMI ties the CDC clear to 0 [dmi_vjtag.sv:260-264] | Best open Sdtrig reference |
| R14 OpenXiangShan/XiangShan@c0b1d3f | MulanPSL-2.0 | Chisel | NewCSR debug, triggers, trace ingress (uses R03 DM) | Per-privilege ebreak, critical-error entry | JTAG via R03 | difftest | Silicon (Kunminghu) | SBA to L2 commented out [RocketDebugWrapper.scala:55-57]; trace actions rejected | Context for high-end cores |
| R15 mfkiwl/cjtag_bridge@bd4131c | BSD-3-Clause | VHDL | cJTAG OScan1 to 4-wire bridge | 3-state FSM; TCKC ≤ clk/5 | TCKC/TMSC to TCK/TMS/TDI/TDO | GHDL tb | none stated | Mirror of a deleted original; work in progress | Reference for the 2-wire option |

Code is cited as `repository@commit:path:line` in `work/evidence_repos.csv`. Star counts were not used.

## 4. Feature/function taxonomy

| Feature ID | Normalized feature | Source terminology | Function/user outcome | Evidence status | Confidence |
|---|---|---|---|---|---|
| F01 | JTAG TAP + DTM | DTM, `dtmcs`, `dmi`, IDCODE, TAP5 | Standard probe reaches the DM | Products, papers, repos | high |
| F02 | Alternative debug transport | cJTAG/OScan1, SWD-DP+APB-AP, SDI 1-wire, USB-Serial-JTAG, BSCAN/vJTAG | Fewer pins or no dedicated pins | Products, repos | medium |
| F03 | DMI with clock-domain crossing | `dmi_cdc`, async bridge, AsyncQueue | TCK independent of the core clock | Repos, 2 products | medium |
| F04 | Run control and reset | haltreq, resumereq, ndmreset, hartreset, havereset | Halt, resume and reset from the host | All classes | high |
| F05 | Multi-hart selection | hartsel, hasel, hawindow, haltsum | Debug of multi-core SoCs | Products, repos | medium |
| F06 | Abstract command: Access Register | cmdtype 0, REGACC | Read and write GPRs and CSRs | Products, repos | high |
| F07 | Abstract command: Quick Access | cmdtype 1 | Fast sample of a running hart | Rare | medium |
| F08 | Abstract command: Access Memory | cmdtype 2 | Memory access without progbuf or SBA | Rare | medium |
| F09 | Program buffer | progbuf0-15, impebreak, Debug RAM | Run arbitrary instructions in Debug Mode | Products, repos | high |
| F10 | System Bus Access | sbcs, sbaddress, sbdata | Memory access while harts run | Products, repos | medium |
| F11 | Abstract auto-execute | abstractauto, autoexec | Fast block transfers | Products, repos | medium |
| F12 | Core Debug Mode (Sdext) | dcsr, dpc, dscratch, step, ebreakm | Precise halt and single step | All classes | high |
| F13 | Execution-based DM | debug ROM, flags, WhereTo | Small DM, reuses core datapath | Products, repos | high |
| F14 | Address/data match trigger | mcontrol, mcontrol6, breakpoint | Hardware breakpoints and watchpoints | All classes | high |
| F15 | Instruction-count trigger | icount | Single step from software, profiling | Repos only | medium |
| F16 | Interrupt/exception triggers | itrigger, etrigger, tmexttrigger | Halt on a trap | Repos only | medium |
| F17 | Trigger chaining and actions | chain, action | Range breakpoints, data-conditional halts | Products, repos | medium |
| F18 | Halt/resume groups | dmcs2, haltgroup | Stop all cores together | 2 products, 2 repos | medium |
| F19 | External cross-trigger | CORE_XT_EN, ext trigger req/ack, MPC pins | Halt other subsystems or pins | Products, repos | medium |
| F20 | Debug authentication | authdata, debug key, OSIS ID | Restrict debug to authorized users | Products, repos | medium |
| F21 | Debug disable/lock | eFuse, OTP, life cycle, OCDDIS | Protect deployed devices | Products, repos | medium |
| F22 | Instruction trace encoder (E-Trace) | Processor Trace 1.0, branch trace | Non-intrusive execution history | Products, papers, repo | medium |
| F23 | Nexus/N-Trace | IEEE-ISTO 5001 | Trace in Nexus message format | 1 product | low |
| F24 | On-chip trace buffer | trace SRAM, SBA sink, System Memory Buffer | Trace without pins | Products, repo | medium |
| F25 | Off-chip trace port / funnel | funnel, PIB, TPIU | High-bandwidth trace | 1 product (funnel) | low |
| F26 | Data trace | AXI monitor data trace | Observe load/store values | 1 product | low |
| F27 | Trace timestamp | 40-bit timestamp | Time-correlate trace | 1 product | low |
| F28 | Debug across low power and reset | unavail, ndmresetpending, DTM on ungated supply | Debug sleeping or resetting parts | Products, repos | medium |
| F29 | Host tool support documented | OpenOCD, GDB | Works with standard tools | Products, repos | medium |

## 5. Feature ranking by corpus occurrence (R-032)

### 5.1 How to read and score the table

| Column | Meaning | How it is scored | Allowed values |
|---|---|---|---|
| Rank | Position of the feature in the ranking | Rows sorted by Ranking % from high to low; equal percentages keep the higher usefulness first | 1, 2, 3 ... without gaps |
| Feature/function | Normalized feature name from the taxonomy (section 4) | Synonyms in the sources are merged under one name; the name is explained in table 14.2 | text |
| Products n/N (%) | How many studied product families document the feature | n = families whose document explicitly shows it (status P); N = families whose documents show presence or explicit absence (P + A); NR and AMB families are left out (R-011); p = round(100 x n / N) | `n/N (p%)` or `n/a` |
| IP/RTL repos n/N (%) | How many studied RTL repositories implement the feature | n = repositories whose own code implements it (cited file and line); N = repositories where presence or absence is shown in code; features inherited from a reused DM are excluded | `n/N (p%)` or `n/a` |
| Papers n/N (%) | How much research attention the feature receives | n = distinct eligible papers that substantively discuss it; N = 10 distinct papers analyzed | `n/N (p%)` or `n/a` |
| Ranking % | The value used to sort the rows | p of the product-family population (primary population of the `full` profile); an estimate from this corpus, not a market share | 0-100 |
| Usefulness (1-5) | Value of the feature for the user of the debug IP | Level from the usefulness scale below, judged from the host-tool flow and the sources | integer 1-5 |
| Why useful | The reason for the usefulness level | One sentence naming the need or the consequence of leaving it out | text |
| Area/resource (1-5) | Cost of adding the feature | Level from the area/resource scale below, relative to a minimal debug subsystem (TAP/DTM + DM with Access Register and run control + core Debug Mode) | integer 1-5 |
| Area basis | Where the area level comes from | `measured` (cited synthesis figure), `documented` (source states the cost) or `estimated` (engineering estimate, structure named) | text |
| Confidence | How far the row can be trusted | `high`: N ≥ 6 and independent sources agree; `medium`: N of 3–5 or some inference; `low`: N ≤ 2, conflict or mostly inference | high, medium, low |

Cell rules:
- A rate cell is `n/N (p%)` with `p` = round(100 x n / N), or `n/a` when that population was not studied. `N` counts only the sources able to show the feature (R-011).
- Ranking % equals `p` of the product population. Rows are sorted by ranking % from high to low, and ranks run 1, 2, 3 ...
- Usefulness and area/resource are integers from 1 to 5 on the scales below, each with its reason.

**Usefulness scale** (value for the user of the debug IP or SoC):

| Level | Meaning |
|---:|---|
| 5 | Essential: the IP cannot serve its main applications without it |
| 4 | High: expected by most users; its absence needs a workaround in software or another block |
| 3 | Medium: valuable in a clear subset of applications |
| 2 | Low: convenience, or needed only by a niche application |
| 1 | Marginal: rarely used, or superseded by another feature |

**Area/resource scale** (cost relative to the minimal debug subsystem without the feature):

| Level | Meaning | Typical content |
|---:|---|---|
| 1 | Very small, below about 1% | a few flip-flops, a control bit, a comparator |
| 2 | Small, about 1-5% | counters, a small FSM, a few configuration registers |
| 3 | Moderate, about 5-15% | a small FIFO or buffer, a CRC or checksum unit, an extra datapath |
| 4 | Large, about 15-40% | memories, wide datapaths, multipliers, a second protocol engine |
| 5 | Very large, above about 40% | large memories, cryptographic or DSP engines, a PHY or analog block |

### 5.2 Feature ranking table

| Rank | Feature/function | Products n/N (%) | IP/RTL repos n/N (%) | Papers n/N (%) | Ranking % | Usefulness (1-5) | Why useful | Area/resource (1-5) | Area basis | Confidence |
|---:|---|---:|---:|---:|---:|---:|---|---:|---|---|
| 1 | Run control and reset | 9/9 (100%) | 7/7 (100%) | 4/10 (40%) | 100 | 5 | OpenOCD cannot halt, resume or reset a hart without it [S1 3.12.2] | 2 | estimated: dmcontrol/dmstatus registers and per-hart handshake FSM | high |
| 2 | Core Debug Mode (Sdext) | 9/9 (100%) | 9/9 (100%) | 3/10 (30%) | 100 | 5 | Precise halt, single step and ebreak entry are the basis of every GDB session [S1 ch.4] | 2 | estimated: dcsr/dpc/dscratch CSRs and pipeline-flush control in the core | high |
| 3 | Address/data match trigger | 9/9 (100%) | 9/10 (90%) | 4/10 (40%) | 100 | 5 | Breakpoints in ROM/flash and watchpoints need hardware comparators | 2 | measured: +0.14 % of Rocket pipeline for 4 triggers with chaining fix [P06 s.VII-F] | high |
| 4 | Abstract command: Access Register | 6/6 (100%) | 7/8 (88%) | 0/10 (0%) | 100 | 5 | Mandatory in the spec for GPR access; OpenOCD reads registers first on connect [S1 3.7.1] | 2 | estimated: command decoder and abstract FSM | high |
| 5 | DMI with clock-domain crossing | 2/2 (100%) | 7/7 (100%) | 0/10 (0%) | 100 | 5 | TCK is asynchronous to the core clock; a wrong crossing corrupts every scan | 2 | estimated: two handshake FIFOs of about 41 bits [R01 src/dmi_cdc.sv:50] | low |
| 6 | Host tool support documented | 2/2 (100%) | 3/3 (100%) | 2/10 (20%) | 100 | 5 | The user goal is connection to standard OpenOCD and GDB without custom software | 1 | estimated: no hardware; configuration file and documentation | low |
| 7 | Program buffer | 8/8 (100%) | 6/8 (75%) | 1/10 (10%) | 100 | 4 | Needed for CSR, FPU and memory access in execution-based DMs and for cache maintenance | 2 | estimated: 2-16 words of 32-bit registers plus impebreak | high |
| 8 | Debug across low power and reset | 6/6 (100%) | 5/5 (100%) | 0/10 (0%) | 100 | 4 | Debugging boot code and sleeping cores needs halt-on-reset and a DTM on an always-on supply | 1 | estimated: unavail/stickyunavail status, havereset flag, power-domain isolation | medium |
| 9 | Debug disable / lock | 4/4 (100%) | 2/6 (33%) | 0/10 (0%) | 100 | 4 | Deployed products must close the debug port [D02 p89; D03 p73; D04 p52] | 1 | estimated: gate signals from OTP or life-cycle controller | medium |
| 10 | Abstract auto-execute | 6/6 (100%) | 7/8 (88%) | 0/10 (0%) | 100 | 3 | Speeds memory download by repeating a command on each data access [D01 p324] | 1 | estimated: two bit masks and a trigger | high |
| 11 | Trigger chaining and actions | 6/6 (100%) | 6/9 (67%) | 1/10 (10%) | 100 | 3 | Range breakpoints and data-conditional halts; action select lets software own triggers | 1 | estimated: chain bit and action multiplexer per trigger | high |
| 12 | Alternative debug transport | 5/5 (100%) | 6/11 (55%) | 1/10 (10%) | 100 | 3 | Pin-limited MCUs use 2-wire or USB transports [D04 p50; D03 ch.32] | 2 | estimated: cJTAG OScan1 state machine about the size of a TAP [R15] | medium |
| 13 | Execution-based DM | 5/5 (100%) | 6/8 (75%) | 3/10 (30%) | 100 | 3 | Reuses the core datapath, so the DM stays small and CSR access is generic | 2 | estimated: debug ROM of about 20 words and flag registers | medium |
| 14 | External cross-trigger | 2/2 (100%) | 3/10 (30%) | 1/10 (10%) | 100 | 3 | Heterogeneous SoCs halt neighbouring cores or DSPs together | 2 | estimated: req/ack pairs and a small matrix [D01 p325] | low |
| 15 | JTAG TAP + DTM | 6/7 (86%) | 8/8 (100%) | 4/10 (40%) | 86 | 5 | Standard probes and OpenOCD's riscv-013 driver expect the JTAG DTM | 2 | estimated: TAP FSM, 5-bit IR, dtmcs and 41-bit dmi shift registers | high |
| 16 | Debug authentication | 4/5 (80%) | 2/8 (25%) | 0/10 (0%) | 80 | 4 | Secure products allow field debug only after a challenge or key [D04 p52; D02 p89] | 2 | estimated: authdata register and FSM; the crypto engine is external | medium |
| 17 | Multi-hart selection | 5/7 (71%) | 5/8 (62%) | 0/10 (0%) | 71 | 4 | Multi-core SoCs need per-hart halt status and selection | 2 | estimated: hartsel decoder, haltsum registers and per-hart flags | medium |
| 18 | System Bus Access | 5/7 (71%) | 5/8 (62%) | 1/10 (10%) | 71 | 4 | Reads memory and peripherals while harts run (live variables, RTT) | 3 | estimated: bus-master FSM with byte lanes and auto-increment [R01 src/dm_sba.sv:71] | medium |
| 19 | Halt/resume groups | 2/3 (67%) | 2/8 (25%) | 0/10 (0%) | 67 | 3 | Stops all harts within a few cycles for SMP debug | 2 | estimated: group registers and a broadcast network [R03 Debug.scala:1022-1150] | medium |
| 20 | Instruction trace encoder (E-Trace) | 3/5 (60%) | 2/5 (40%) | 3/10 (30%) | 60 | 4 | Non-intrusive history for real-time and post-mortem debug | 4 | measured: 184-239 Artix-7 slices vs 640 slices for Ibex [P07 Tab.IV; P08 s.VI] | medium |
| 21 | On-chip trace buffer | 3/5 (60%) | 1/5 (20%) | 0/10 (0%) | 60 | 3 | Trace without dedicated pins; read back over JTAG [D03 ch.2] | 4 | estimated: trace SRAM or bus-master sink with FIFO (128x8 FIFO in D03) | medium |
| 22 | Nexus / N-Trace | 1/2 (50%) | 0/5 (0%) | 0/10 (0%) | 50 | 2 | Needed only for tool chains that consume Nexus messages [D01 p328] | 4 | estimated: Nexus message encoder of similar size to an E-Trace encoder | low |
| 23 | Data trace | 1/2 (50%) | 0/5 (0%) | 0/10 (0%) | 50 | 2 | Shows load/store values; bandwidth is very high | 5 | estimated: wide capture datapath and larger buffers [D07 p36] | low |
| 24 | Off-chip trace port / funnel | 1/3 (33%) | 0/5 (0%) | 1/10 (10%) | 33 | 3 | Combines several encoders; pins give high bandwidth but none were found for RISC-V | 3 | estimated: funnel arbiter; pin interface adds pads | low |
| 25 | Trace timestamp | 1/3 (33%) | 0/5 (0%) | 0/10 (0%) | 33 | 2 | Correlates trace from several cores in time | 2 | documented: 40-bit timestamp counter [D01 p338] | low |
| 26 | Abstract command: Quick Access | 1/4 (25%) | 0/8 (0%) | 0/10 (0%) | 25 | 1 | Rarely used by OpenOCD; program buffer covers the use case | 1 | estimated: halt/resume sequencing around a progbuf run | medium |
| 27 | Abstract command: Access Memory | 1/5 (20%) | 2/8 (25%) | 0/10 (0%) | 20 | 3 | Memory access for DMs without progbuf or SBA [D04 p95] | 2 | estimated: address/size logic reusing the core load/store path | medium |
| 28 | Instruction-count trigger | 0/4 (0%) | 3/10 (30%) | 0/10 (0%) | 0 | 3 | Hardware single step for software debuggers and profiling | 2 | estimated: count register and decrement logic per trigger | medium |
| 29 | Interrupt/exception triggers | 0/4 (0%) | 2/10 (20%) | 0/10 (0%) | 0 | 2 | Halts on a trap before the handler runs | 1 | estimated: cause-mask comparator | medium |

**Notes under the table.**
- **Not assessable (NR or AMB) product families per feature**, which are excluded from N:
  - F04, F12, F14: 1 each.
  - F09: 2.
  - F01, F05, F10: 3 each.
  - F06, F11, F17, F28, F07: 4 each.
  - F02, F13, F20, F22, F24, F08: 5 each.
  - F21: 6.
  - F18, F25, F27: 7 each.
  - F03, F19, F29, F23, F26: 8 each.
  - Rows with N ≤ 2 (ranks 5, 6, 14, 22, 23) rest on very few documents and should be read as "documented where reported", not as prevalence.
- **Repositories:** 56 inherited cells (R02, R10, R13, R14) are excluded. Out-of-scope features of the core-only, trace-only and bridge-only repositories (R11, R12, R15) are NR.
- **Papers:** N = 10 distinct papers. AMB counts are 1–3 per feature and are not in n.
- **Sampling limits:** the product corpus over-represents MCU and RISC-V-only families with open documentation. SiFive core manuals (mirrors only) and Andes core manuals (login) were excluded. The rates therefore do not describe the market.

## 6. System architecture and microarchitecture

**Figure 1:** [vlsit_riscv_debug_system.drawio](vlsit_riscv_debug_system.drawio). Solid boxes are documented in the specification and in at least two corpus sources; dashed boxes are optional features; grey boxes are off-chip. Every box carries its citations.

**6.1 Chain from host to hart** (documented: S1 ch.2; D03 p71; P02 Tab.2):
1. GDB talks to OpenOCD over the GDB remote serial protocol.
2. OpenOCD drives a USB probe, which drives the JTAG pins.
3. The TAP selects the DTM registers `dtmcs` and `dmi`. Each `dmi` scan carries an address, 32 bits of data and a 2-bit operation, so it is `abits + 34` bits wide [R01 dmi_jtag.sv:76; D04 p99].
4. The DMI request crosses from TCK to the debug clock domain [R01 src/dmi_cdc.sv; D04 p100] and reaches the DM.
5. The DM drives `debug_req` to the selected hart and reads its halted/running/havereset status [D09 Tab.62].

**6.2 Debug Module organisation.** Three styles appear in the corpus:

| Style | How abstract commands run | Examples | Trade-off |
|---|---|---|---|
| Execution-based | The hart parks in a debug ROM (0x800) and jumps to generated instructions or the program buffer; flags at 0x400 handshake per hart | R01, R03, R04, R08; D01 p308, D05 p2416, D07 p31 | Smallest DM; generic CSR/FPR access; needs a DM memory slave on the bus and costs core cycles |
| Non-execution (command port) | The DM sends register/memory operations to a dedicated core port | R06 el2_dbg.sv:30-34; R09 DebugModule.scala:26 | No debug ROM in the memory map; register coverage is limited to what the port implements |
| Instruction injection / hybrid | The DM feeds instructions directly to the pipeline (ITR or HDU fetch) | R07 tdt_dm.v:81; R05 scr1_dm.sv:65-66 | No ROM, but tight coupling to one core |

The abstract-command engine is a small state machine in every repository. It ranges from 4 states (R04) to about 17 (R05 ABS_STATE). Section 3a gives the per-repository state lists. One design detail matters: the DM keeps `cmderr`, rejects new commands while `busy`, and reports `cmderr` (not supported, exception, halt/resume) [S1 3.12.6]. A single FSM figure was not produced because the state sets differ by design style (see section 13).

**6.3 Triggers.** All products implement type-2 or type-6 match triggers (2–8 per hart): D07 has 2, D02/D03/D04/D01 have 4, D05 has 8. Matching is exact or NAPOT; R13 and D04 add range modes. Only R13 and R07 implement `icount`, `itrigger` and `etrigger`. P06 shows that chaining a PC trigger with a load/store trigger needs pipeline-stage alignment ("pretrigger" registers) [P06 s.V]. R05 claims chaining in a comment but hardwires `chain` to 0 [R05 scr1_pipe_tdu.sv:195].

**6.4 Trace.** The documented chains are:
- **E-Trace** (D03): encoder, then a 128x8 FIFO, then an AHB write into SRAM [D03 ch.2 p90-94].
- **N-Trace** (D01): encoder per core, then a funnel with a 40-bit timestamp, then SBA into system memory [D01 p328-349].
- **Message-based** (D07): trace into DDR, read out through a JTAG communicator [D07 p33-39].

No product in the corpus has RISC-V trace pins. RP2350 has trace pins only for its Arm cores [D02 p87]. The open E-Trace encoder (R11) supports delta and full address modes only, and its `time_i` input is unused.

**6.5 Multi-core and security.**
- **Halt groups:** `dmcs2` is documented in D01 (1 halt and 1 resume group) and implemented in R03 and R07. ESP32-C6 uses a vendor register (`CORE_XT_EN`) instead [D03 p83].
- **Security mechanisms**, in increasing strength:
  1. `authdata` with an unlock ID (D04).
  2. An OTP debug key entered through the debug port (D02).
  3. eFuse/OTP permanent disable (D02, D03, D04).
  4. Life-cycle gating hardened with redundant MuBi encoding (R02).
- **Debug Mode as a privilege bypass:** in Debug Mode the hart bypasses PMP and, on CHERIoT Ibex, capability checks. The documentation therefore warns integrators to keep untrusted parties away from the DM [D10 "Debug Mode in CHERIoT"].

## 7. Integration and physical interface requirements

| Feature/interface | Local block | External peer | Protocol/logical contract | Pad/physical-layer-interface/electrical evidence | Clock/reset/power | Package/board/process | Open integration questions |
|---|---|---|---|---|---|---|---|
| JTAG 4/5-wire | TAP/DTM | USB-JTAG probe | IEEE 1149.1, RISC-V DTM (IDCODE, dtmcs, dmi) | D01: VDDIO18, TRST on one port only [p47]. D05: JTAG_PVDD, TCK cycle ≥ 50 ns [p2471]. D07: pins at 25 MHz [p28]. D03: GPIO4-7, no TRST [p72] | TCK domain asynchronous to core; TRST optional | Pin count 4-5; boundary scan may share the TAP (D05 BSCANP) | IO voltage, pull resistors and TRST use of the target SoC are unknown until the pad library is chosen |
| cJTAG 2-wire | cJTAG adapter + TAP | cJTAG probe | IEEE 1149.7 OScan1 | D04: TCKC/TMSC, pull-up, TCKC ≤ 6.25 MHz at VCC 2.7-5.5 V [p49-50, p883] | Oversampling needs clk ≥ 5 × TCKC [R15 cjtag_bridge.vhd:8-9] | 2 pins; bidirectional TMSC needs a tri-state pad | OpenOCD supports cJTAG only with specific probes; confirm the adapter list |
| SWD | SW-DP + APB-AP | SWD probe | ARM ADIv5 with a vendor AP mapped to the DMI (non-ratified) | D02: SWCLK/SWDIO on IOVDD, fail-safe, pull-up [p1335] | DP always-on, DM in switched domain [D02 p86] | 2 pins | Not a RISC-V standard transport; needs custom OpenOCD support |
| USB-JTAG bridge | USB Serial/JTAG | Host USB | USB to internal JTAG | D03: USB D+/D- only [ch.32 p1027] | Needs the USB PHY powered | Saves 4 pins | Requires a USB PHY in the SoC |
| SBA | DM bus master | Interconnect | AXI4 / AHB / TL-UL / OBI | none (on-chip) | DM clock domain | n/a | Access permissions and coherence: D01 states SBA is coherent and not PMP-checked [p326] |
| DM memory slave | DM | Interconnect (hart fetch) | Debug ROM/flags window | none | DM clock | n/a | Address range reserved in the memory map (0x0-0xFFF typical) |
| Trace sink | Funnel/sink | System memory or pins | Bus writes or PIB | No RISC-V trace pins found | Trace clock = bus clock [D07 p36] | Pins would need high-speed IO | Bandwidth per encoder unknown in corpus |
| Security gate | DTM/DM enable | OTP / life-cycle controller | Enable level or multi-bit | none | Must be valid before DTM reset release | n/a | Which life-cycle states enable debug |

**Integration trade-offs (R-014).**
- **Power:**
  - The DTM must sit on an always-on or ungated supply to survive core power-down [D01 p327-328; D02 p86].
  - Debug registers can be kept in standby while the DM itself stops answering [D04 p51].
- **Performance:**
  - DMI scan length and idle cycles limit download speed; abstractauto and SBA raise throughput [D01 p324].
  - Trace adds no run-time cost, but uses bus bandwidth in on-chip sink mode [D03 ch.2].
- **Area:** see section 5.
  - A minimal non-standard debug unit is about 27% of a small CPU's LUTs [P13 Tab.I].
  - An E-Trace encoder is about 29% of Ibex [P07 Tab.IV].
- **Clock/reset:**
  - TCK must be asynchronous-safe. R01 needs TCK slower than the system clock [R01 README:33]. R04 needs `clk_i` much faster than TCK.
  - `ndmreset` must not reset the DTM or DM [D05 p341; D06 Table 3-4].
- **Memory:** an execution-based DM needs a memory-mapped ROM and flags window; a trace sink needs SRAM or a share of system memory.
- **Security:** DM access bypasses PMP [D01 p326]. Debug must therefore be gated by life cycle or authentication in secure products [R02 rv_dm.sv:284].
- **Safety:** watchdog and timers must stop in Debug Mode to avoid false resets [D04 p65-66; D05 p2419; D07 p103]. TMR of debug registers is proposed for radiation environments [P01 s.3.6].
- **Test:** the TAP may be shared with boundary scan [D05 p2413]. The factory test JTAG can be fused off [D02 p790].
- **Software:** the OpenOCD `riscv` target covers 0.13 and 1.0. Vendor-specific transports (SWD AP, 1-wire SDI, 2-wire TAP2) need vendor tools [D06; R07].
- **Backward compatibility:** 0.11 DMs (R08) are not supported by current OpenOCD.
- **Package and process:** the pin count (2 to 5) is the main package impact. No process dependency was found.

## 8. Configuration, registers and software usability

- **Discovery:** OpenOCD reads `dtmcs` (version, abits, idle) and then `dmstatus` (version, authenticated, any/all halted). It probes `hartinfo`, `abstractcs` (datacount, progbufsize) and `sbcs` [S1 ch.3]. Every value the IP reports must be consistent; a wrong progbufsize breaks register access.
- **Recommended visible parameters**, from the corpus range:
  - harts 1–4 (R04, R07);
  - progbuf 2–16 (R04: 2, D01: 16);
  - data 1–12;
  - triggers 2–8 per hart;
  - SBA width 32/64.
- **Error reporting:** `cmderr` codes, `sbcs.sberror`, sticky `dmistat` in `dtmcs` (cleared by `dmireset`) [S1 6.1.4; R01 dmi_jtag.sv].
- **Boot and reset debug:** halt-on-reset (`resethaltreq`) and `havereset` let a debugger stop at the first instruction [D02 p265; D09 Reset behaviour]. R01 does not implement `hasresethaltreq` [R01 dm_csrs.sv:582].
- **Version register:** VLSIT rule R-067/R-103 requires a `<prefix>_version` register at offset 0x0 for CSR-based IPs. The DM register space is fixed by the specification, so a version register would belong in a separate SoC-level control block (open question).

## 9. Licensing, patent and dependency review

This section records evidence only. It is not legal advice; implementation rights need review by qualified counsel (R-017).

| Item | Evidence | Source and date | Jurisdiction | Status / uncertainty |
|---|---|---|---|---|
| RISC-V Debug Specification 1.0, E-Trace, N-Trace | Published by RISC-V International. The Regulations Appendix A IPR Policy says contributing members grant implementers a royalty-free licence under their Necessary Claims, limited to claims unavoidably infringed by implementing normative elements. It excludes claims infringed by enabling technologies, and terminates for a non-member implementer who sues a member. | riscv.org/regulations, Appendix A s.2, s.6.43 and Schedule 1 "Necessary Claims", read 2026-12-12 | Worldwide (contract) | Covers members' Necessary Claims only; non-member patents and implementation choices are not covered |
| US11119149B2 "Debug command execution using existing datapath circuitry" | Abstract commands converted to instructions using existing datapath/DMA paths; names the RISC-V External Debug Support 0.13.1 | Google Patents, read 2026-12-12: original assignee Western Digital, current assignee Cadence; priority 2018-11-30, granted 2021-09-14, shown "Active, expires 2039-04-18" | US | Relevant to non-execution DM designs that reuse the core datapath; claim scope not analyzed; family members in other jurisdictions not checked |
| US11537505B2 "Forced debug mode entry" | Forcing a processor to a quiescent state after a timeout on a halt request, by resetting bus interface units | Google Patents, read 2026-12-12: Cadence; priority 2020-10-16, granted 2022-12-27, anticipated expiry 2041-02-10 | US | Relevant to halt-timeout recovery logic; claim scope not analyzed |
| Patent search coverage | Web search plus Google Patents records only; no search of EPO, CNIPA, JPO or KIPO databases; no search on trace encoders by assignee | 2026-12-12 | — | No record found for halt groups or E-Trace encoders in this limited search; that does not show the features are free to implement |
| Repository licences | Apache-2.0 (R02, R03 part, R06, R07, R08, R12), BSD-3-Clause (R03 part, R04, R15), Solderpad SHL-0.51/2.0 (R01, R05, R11, R13), MIT (R09 lib, R10), MulanPSL-2.0 (R14) | Repository LICENSE files at the pinned commits | — | Permissive. Solderpad adds hardware-specific wording; MulanPSL-2.0 is a Chinese permissive licence. Check attribution and patent-grant clauses before reuse. |
| Document rights | Manufacturer datasheets: all rights reserved. Papers: CC BY 3.0/4.0 or author versions. User-downloaded P03 carries a download IP stamp. | Manifest `license_notice` column | — | Kept in `vlsit_sources/` for internal research only; not redistributed (R-018) |
| Third-party dependencies | OpenOCD (GPL-2.0) and GDB (GPL-3.0) are host tools, not linked into the IP | — | — | No IP licence impact |

## 10. Opportunities for new or improved features

| Proposal | Unmet need and evidence | User/software benefit | Architecture and integration change | Power, performance and area (PPA), security and compatibility risks | Licensing uncertainty | Validation experiment | Confidence |
|---|---|---|---|---|---|---|---|
| A. Debug Spec 1.0 DM with full 0.13.2 host compatibility and Access Memory | 9/10 product families are still on 0.13/0.13.2; Access Memory is in only 1/5 families and 2/8 repos; R01 lacks it [R01 dm_mem.sv:499] | Faster memory access on cores without SBA; long product life on the ratified spec | Execution-based DM plus a small Access Memory path using the core load/store unit | Area level 2; must not break OpenOCD 0.12 flows | Spec covered by the RVI policy; US11119149B2 concerns a datapath-reuse implementation, so the design needs review | Run OpenOCD `riscv` compliance tests and riscv-tests/debug on an FPGA for both spec versions | medium |
| B. Life-cycle and authentication gate as a separate block | Authentication in 4/5 families but only 2/8 repos, one "unsecure" [R04 neorv32_debug_auth.vhd:4]; R02 shows a hardened gate | Secure field debug for products that use the collection's crypto IPs (027 ChaCha, 028 signature) | Gate between DTM and DMI driven by an OTP/life-cycle input and a challenge-response FSM | Area level 2 plus crypto reuse; risk of permanent lockout if mis-sequenced | Unknown; patent search on debug authentication not done | Formal check of the gate FSM; fault injection on the enable signals | medium |
| C. Minimal open E-Trace path with an SRAM sink and timestamp | Only one open encoder (R11, time unused); no open funnel or sink; no RISC-V trace pins in any product family | Non-intrusive tracing for real-time software without a commercial trace IP | Encoder per hart, funnel, timestamp, SRAM or SBA sink readable over the DM | Area level 4; bus bandwidth; must follow E-Trace packet format for decoder compatibility | E-Trace spec under RVI policy; encoder patents not searched | Decode packets with the open-source reference decoder and compare with an instruction-level simulator | low |
| D. Optional cJTAG OScan1 front end | 2-pin transport needed in pin-limited MCUs [D04 p50]; only open RTL is a mirrored WIP bridge [R15] | Saves 2-3 package pins | cJTAG adapter in front of the TAP, selectable at reset | Tri-state pad needed; OpenOCD support depends on the probe | IEEE 1149.7 licence terms not reviewed | Interoperability test with a cJTAG probe | low |

These are research hypotheses; novelty and freedom to operate were not assessed.

## 11. Trade-offs and recommendation

| Option | Content | Benefit | Cost and risk | Evidence |
|---|---|---|---|---|
| 1. Minimal OpenOCD-compatible core | JTAG DTM, DMI CDC, execution-based DM (1.0, 0.13.2-compatible), Access Register, progbuf 2-8 + impebreak, abstractauto, SBA, 2-4 mcontrol6 triggers with chain, halt-on-reset, debug-disable input | Covers every feature present in ≥ 80% of assessable product families (except authentication); small | Area levels 1-3 per feature; trace and multi-core left out | Section 5 ranks 1-18 |
| 2. Option 1 plus multi-core and security | Adds multi-hart selection (hasel), halt/resume groups, external triggers, authentication/life-cycle gate, icount | Matches high-end MCU and application SoC products (D01, D02, D03) | More verification for group timing and lockout safety | D01 p325, D02 p89, R03, R07 |
| 3. Option 2 plus trace | Adds E-Trace encoder, funnel, timestamp and SRAM/SBA sink | Full debug and trace subsystem | Area level 4-5; few open references; decoder tooling needed | D01, D03, R11 |

**Recommendation:** specify option 2 as the IP, with every option-2 feature behind a compile-time parameter, and plan trace (option 3) as a separate IP that attaches through the E-Trace ingress port. This matches how D01, D03 and R03 separate trace from the DM.

Decision criteria for the user:
- Number of harts in the target SoCs.
- Whether secure products are planned.
- Pin budget.
- Whether trace is needed in the first release.

## 12. Risks, gaps and next research steps

- **Inaccessible evidence:**
  - P05 (secure JTAG wrapper) and P11 (post-silicon debug for STL) were not obtained.
  - SiFive and Andes core manuals were not used (mirror only, or login). They hold the richest commercial DM detail.
- **Small denominators:** rows with N ≤ 2 (DMI CDC, host tool documentation, cross-trigger, N-Trace, data trace) are weak prevalence evidence.
- **Corpus bias:** documented MCUs and open cores dominate. High-end application processors with commercial trace (for example SiFive Insight, Siemens Tessent Enhanced Trace) are seen only through D01 and D07.
- **Source conflicts:**
  - D08 progbuf 4 vs 2.
  - P06 area 0.87 % vs 0.14 %.
  - The first search agent reported that R01 supports Access Memory and Quick Access; the code shows neither [R01 dm_mem.sv:499-500]. The code-based finding is used.
- **Papers:** no corpus paper reports a measured spec-compliant DM area, an IDCODE or IR length, or an OpenOCD configuration.
- **Patents:** US only; family members, EPO/CNIPA and trace-encoder patents are not searched; claim scope is not analyzed.
- **Requirements to confirm with the user:**
  - Debug spec version (1.0 with 0.13.2 compatibility recommended).
  - Number of harts.
  - Bus protocol for SBA and the DM slave (the collection has APB, AXI and TL-UL bridges).
  - Security model (life cycle, OTP key or authdata).
  - Transports (JTAG only, or plus cJTAG/USB).
  - Trace in scope or a separate IP.
- **Next steps:**
  1. Write the micro-architecture specification with `vlsit-asic-ip-microspec`.
  2. Run the OpenOCD compliance test on an FPGA prototype.
  3. Run a wider patent search if the IP is to be commercialized.

## 13. Deliverables

| Deliverable ID | Kind | Status | Version | File | Reason when not produced |
|---|---|---|---|---|---|
| report | report | final | 1 | vlsit_research_report.md | — |
| manifest | manifest | final | 1 | vlsit_source_manifest.csv | — |
| block_diagram | diagram | final | 1 | vlsit_riscv_debug_system.drawio | — |
| evidence_products_a | data | final | 1 | work/evidence_ds_a.csv | — |
| evidence_products_b | data | final | 1 | work/evidence_ds_b.csv | — |
| evidence_papers | data | final | 1 | work/evidence_papers.csv | — |
| evidence_repos | data | final | 1 | work/evidence_repos.csv | — |
| feature_rates | data | final | 1 | work/feature_rates.csv | — |
| rates_script | other | final | 1 | work/vlsit_feature_rates.py | — |
| source_notes | other | final | 1 | work/notes_ds_a.md, work/notes_ds_b.md, work/notes_papers.md, work/notes_repos.md (one register row each: notes_ds_a, notes_ds_b, notes_papers, notes_repos) | — |
| protocol | other | final | 1 | vlsit_research_protocol.md | — |
| batch1_candidates | other | final | 1 | vlsit_batch1_candidates.md | — |
| taxonomy | other | final | 1 | vlsit_feature_taxonomy.md | — |
| fsm_figure | figure | not-produced | — | — | Abstract-command state sets differ by DM style (section 6.2); a single FSM would imply one design. Deferred to the specification stage. |
| waveform | figure | not-produced | — | — | No corpus source gives a cycle-level DMI or halt sequence that could be drawn without inference |

Mechanical check at report time: `check` returns the status recorded in the completion notice. `report-check` validates the tables of sections 5 and 14.

## 14. Abbreviations and feature glossary (R-033)

### 14.1 Abbreviations

| Abbreviation | Full term | Meaning in this report |
|---|---|---|
| ABS | Abstract (command state) | Prefix of the SCR1 abstract-command FSM states |
| ADI | Arm Debug Interface | Arm debug architecture whose SW-DP is reused by RP2350 |
| AHB | Advanced High-performance Bus | AMBA system bus used for SBA or trace sinks |
| AMB | Ambiguous | Evidence status: mention cannot be mapped to the feature definition |
| AMBA | Advanced Microcontroller Bus Architecture | Arm bus family (AHB, APB, AXI) |
| AND | Logical AND (licence expression) | SPDX operator joining two licences of rocket-chip |
| AP | Access Port | Arm debug port component; RP2350 maps the DM behind an APB-AP |
| APB | Advanced Peripheral Bus | AMBA peripheral bus |
| API | Application Programming Interface | Software interface |
| APU | Application Processor Unit | CVA6 SoC wrapper directory |
| ARM | Arm Limited (ADIv5 architecture) | Owner of the SWD/ADIv5 debug architecture |
| ASIC | Application-Specific Integrated Circuit | Target implementation technology |
| ATB | Advanced Trace Bus | Arm trace bus; not found for RISC-V sinks |
| AXI | Advanced eXtensible Interface | AMBA high-performance bus |
| AXI4 | Advanced eXtensible Interface version 4 | AXI revision used for SBA in VeeR EL2 |
| BEEBS | Bristol/Embecosm Embedded Benchmark Suite | Benchmark used in P06 |
| BP | Breakpoint | Rocket-chip trigger unit |
| BRAM | Block RAM | FPGA embedded memory |
| BSCAN | Boundary-Scan primitive | FPGA primitive that tunnels JTAG to user logic |
| BSCANP | Boundary-Scan select Pin | RZ/Five pin selecting boundary scan on the shared TAP |
| BSD | Berkeley Software Distribution (licence) | Permissive licence family |
| BY | Attribution (Creative Commons BY) | Creative Commons attribution licence term |
| CC | Creative Commons | Licence family of open-access papers |
| CDC | Clock-Domain Crossing | Safe transfer between TCK and the debug clock |
| CFI | Control-Flow Integrity | Security use of trace in P07-P09 |
| CHERIoT | Capability Hardware Enhanced RISC Instructions for IoT | Capability extension of Ibex mentioned in D10 |
| CNIPA | China National Intellectual Property Administration | Patent office not searched |
| COSADE | Constructive Side-Channel Analysis and Secure Design | Workshop that published P09 |
| CPU | Central Processing Unit | Processor core |
| CRC | Cyclic Redundancy Check | Checksum (area scale example) |
| CSR | Control and Status Register | RISC-V architectural register (dcsr, tdata1) |
| CV32E40P | CORE-V 32-bit E40P core | OpenHW Group RISC-V core (D09) |
| CVA6 | CORE-V Application class 6-stage core | OpenHW application core (R13) |
| DDR | Double Data Rate (memory) | External memory used as a trace sink in D07 |
| DFF | D flip-flop | FPGA register count unit |
| DFS | Dynamic Frequency Scaling | Actuator in P13 |
| DHI | Debug Hart Interface | SCR1 HDU state-machine prefix |
| DM | Debug Module | Block that implements debug registers and abstract commands |
| DMA | Direct Memory Access | Bus transfer engine |
| DMI | Debug Module Interface | Bus between DTM and DM |
| DMIPS | Dhrystone Million Instructions Per Second | Benchmark figure of P02 |
| DOI | Digital Object Identifier | Paper identifier |
| DP | Debug Port | Arm SW-DP |
| DSD | Digital System Design (Euromicro conference) | Venue of P07 |
| DSP | Digital Signal Processor | Processor type (area scale example, D01 cross-trigger) |
| DTM | Debug Transport Module | Converts JTAG or another transport into DMI accesses |
| DV | Design Verification | OpenTitan verification folder |
| E-Trace | Efficient Trace for RISC-V | RISC-V branch-trace standard |
| E40P | Embedded 4-stage core, P variant (OpenHW naming) | Part of the CV32E40P core name |
| EDAC | Error Detection And Correction | Memory protection in P01 |
| EDP | EDP Sciences (publisher) | Publisher of MATEC Web of Conferences (P04) |
| EIC7700X | ESWIN EIC7700X SoC | Product of D01 with SiFive P550 cores |
| EL2 | Embedded Low-power core 2 (VeeR) | VeeR EL2 core of R06 |
| EM | Electromagnetic | Fault-injection method |
| EMFI | Electromagnetic Fault Injection | Experiment in P10 |
| EPO | European Patent Office | Patent office not searched |
| ESWIN | ESWIN Computing (company) | Vendor of D01 |
| ETH | Eidgenössische Technische Hochschule (ETH Zurich) | University co-leading the PULP project |
| ETM | Embedded Trace Macrocell | Arm trace source in RP2350 |
| FE310 | SiFive Freedom E310 SoC | SiFive MCU whose manual was only available as a mirror |
| FIFO | First-In, First-Out buffer | Queue for trace packets or DMI requests |
| FPGA | Field-Programmable Gate Array | Prototyping platform |
| FPR | Floating-Point Register | Register class reached through Access Register |
| FPU | Floating-Point Unit | Core unit |
| FSM | Finite-State Machine | Controller of the DM, DTM or bridges |
| FT | Fault-Tolerant | P01 core variant |
| GD32VF103 | GigaDevice GD32VF103 MCU | Rejected candidate without DM documentation |
| GDB | GNU Debugger | Host debugger |
| GHDL | GHDL VHDL simulator | Open-source simulator used by R15 |
| GNU | GNU's Not Unix | Free-software project that publishes GDB |
| GPIO | General-Purpose Input/Output | Pins used as JTAG on ESP32-C6 and by the RPi adapter |
| GPL | GNU General Public License | Licence of OpenOCD and GDB |
| GPR | General-Purpose Register | Integer register x0-x31 |
| HAL | Hyper Articles en Ligne | French open repository hosting P07-P10 |
| HDL | Hardware Description Language | Verilog, SystemVerilog, VHDL, Chisel, SpinalHDL |
| HDU | Hart Debug Unit | SCR1 core debug block |
| HMAC | Hash-based Message Authentication Code | ESP32-C6 JTAG re-enable mechanism |
| HOST | Hardware-Oriented Security and Trust (IEEE symposium) | Venue of P08 |
| HP | High-Performance (core) | ESP32-C6 main core |
| HSI | High-Speed Internal oscillator | WCH clock source |
| HTTP | Hypertext Transfer Protocol | Download protocol; 403/420/429 are HTTP error codes |
| I2C | Inter-Integrated Circuit | Serial bus tested in P02 |
| ICB | Internal Chip Bus | Hummingbird E203 bus |
| ID | Identifier | — |
| IDCODE | Identification code register | JTAG device identifier |
| IDE | Integrated Development Environment | Eclipse, SoftConsole |
| IEEE | Institute of Electrical and Electronics Engineers | Standards body (1149.1, 1149.7) |
| IO | Input/Output | Pad or pin |
| IOP | IOP Publishing (Institute of Physics) | Publisher of P03 |
| IoT | Internet of Things | Target market of P03/P04 |
| IOVDD | IO supply voltage | RP2350 IO supply for SWD pins |
| IP | Intellectual Property (block) | Reusable hardware design |
| IPR | Intellectual Property Rights | RVI policy name |
| IR | Instruction Register | JTAG TAP register selecting DTM registers |
| ISA | Instruction Set Architecture | RISC-V specification layer |
| ISTO | Industry Standards and Technology Organization | Publisher of Nexus 5001 |
| ITM | Instrumentation Trace Macrocell | Arm trace source in RP2350 |
| ITR | Instruction Transfer Register | C906 instruction-injection register |
| IV | Table IV (Roman numeral) | Table number in P07 |
| JH7110 | StarFive JH7110 SoC | Rejected candidate |
| JPAM | JTAG Processor Access Module | PolarFire trace block bridge |
| JPO | Japan Patent Office | Patent office not searched |
| JTAG | Joint Test Action Group | IEEE 1149.1 test access port standard |
| KIPO | Korean Intellectual Property Office | Patent office not searched |
| LC | Life Cycle | OpenTitan device life-cycle state |
| LGPL | GNU Lesser General Public License | Licence of SpinalHDL core |
| LICENSE | Repository licence file | File read to identify repository licences |
| LNCS | Lecture Notes in Computer Science | Springer series of P09 |
| LP | Low-Power (core) | ESP32-C6 second core |
| LPOSC | Low-Power Oscillator | RP2350 clock |
| LSU | Load-Store Unit | Core unit |
| LUT | Look-Up Table | FPGA logic unit |
| LVD | Low-Voltage Detector | Reset source masked in Debug Mode on D04 |
| MATEC | MATEC Web of Conferences | Proceedings series of P04 |
| MCU | Microcontroller Unit | Product class |
| MDPI | Multidisciplinary Digital Publishing Institute | Publisher of P01 and P12 |
| MISR | Multiple-Input Signature Register | Hash used in P08 |
| MIT | Massachusetts Institute of Technology (licence) | Permissive licence |
| MPC | Multi-Processor Controller (debug pins) | VeeR halt/run pins |
| MSS | Microprocessor Sub-System | PolarFire SoC CPU complex |
| MuBi | Multi-Bit (encoded boolean) | OpenTitan redundant enable encoding |
| N-Trace | Nexus-based trace for RISC-V | RISC-V trace standard using Nexus messages |
| NAPOT | Naturally Aligned Power-Of-Two | Trigger match mode |
| NR | Not Reported | Evidence status |
| OBI | Open Bus Interface | PULP bus protocol |
| OCD | On-Chip Debug | Renesas term for the debugger |
| OCDDIS | On-Chip Debug Disable bit | Renesas option bit disabling debug (D04) |
| OScan1 | One-scan format 1 | IEEE 1149.7 2-pin scan format |
| OSIS | OCD/Serial programmer ID Setting | Renesas unlock ID |
| OTP | One-Time Programmable memory | Debug disable and key storage |
| PC | Program Counter | — |
| PCFIFO | Program Counter FIFO | C906 PC history buffer |
| PDF | Portable Document Format | Source file format |
| PHY | Physical-layer interface | Electrical interface block (USB PHY) |
| PIB | Pin Interface Block | Off-chip trace port in RISC-V trace connectors |
| PMP | Physical Memory Protection | RISC-V memory protection bypassed by the DM |
| POR | Power-On Reset | — |
| PPA | Power, Performance and Area | Implementation cost metrics |
| PT1 | Patent reference 1 | US11119149B2 in section 15 |
| PT2 | Patent reference 2 | US11537505B2 in section 15 |
| PULP | Parallel Ultra-Low-Power platform | ETH Zurich / Bologna open hardware project (R01, R11) |
| R9A02G021 | Renesas R9A02G021 MCU | Product of D04 |
| RAM | Random-Access Memory | — |
| README | Repository read-me file | Repository documentation cited for features |
| REGACC | Register Access FSM | C906 DM state machine that moves register data |
| RISC | Reduced Instruction Set Computer | As in RISC-V, the open ISA studied |
| ROB | Re-Order Buffer | XiangShan commit structure |
| ROM | Read-Only Memory | Debug ROM |
| RP2350 | Raspberry Pi RP2350 MCU | Product of D02 with Hazard3 RISC-V cores |
| RPi | Raspberry Pi | Low-cost JTAG adapter in P02 |
| RSP | Remote Serial Protocol | GDB-to-OpenOCD protocol |
| RTG4 | Radiation-Tolerant FPGA 4 | Microchip FPGA used in P01 |
| RTL | Register-Transfer Level | Hardware design abstraction |
| RTT | Real-Time Transfer | Segger host-communication method using SBA |
| RV32 | RISC-V 32-bit base ISA | — |
| RVI | RISC-V International | Standards organization |
| SB | System Bus | VeeR name for the SBA master |
| SBA | System Bus Access | DM bus master |
| SCA | Side-Channel Analysis | Research area of P13 |
| SCB | System Control Block | PolarFire system registers |
| SCR1 | Syntacore SCR1 core | RISC-V MCU core (R05) |
| SCU | System Control Unit | SCR1 extra TAP chain |
| SDI | Serial Debug Interface | WCH 1-wire transport |
| SHA | Secure Hash Algorithm | SHA-256 digests in the manifest |
| SHL | Solderpad Hardware License | Repository licence |
| SMIC | Semiconductor Manufacturing International Corporation | Foundry of P04 synthesis |
| SMP | Symmetric Multi-Processing | Multi-core debug scenario |
| SoC | System-on-Chip | Integrated system |
| SPDX | Software Package Data Exchange | Licence identifier standard |
| SRAM | Static Random-Access Memory | Trace sink memory |
| STL | Software Test Library | Topic of P11 |
| SW | Serial Wire | Arm two-pin debug |
| SWCLK | Serial Wire Clock | SWD clock pin |
| SWD | Serial Wire Debug | Arm 2-pin debug protocol |
| SWDIO | Serial Wire Data Input/Output | SWD data pin |
| TAP | Test Access Port | JTAG state machine and registers |
| TAP2 | 2-wire TAP (T-Head) | Proprietary 2-wire transport in C906 |
| TAP5 | 5-wire TAP (T-Head) | Standard 5-wire JTAG mode in C906 |
| TCK | Test Clock | JTAG clock pin |
| TCKC | Test Clock Compact | cJTAG clock pin |
| TDI | Test Data In | JTAG pin |
| TDO | Test Data Out | JTAG pin |
| TDU | Trigger Debug Unit | SCR1 trigger block |
| TL | TileLink | Chips Alliance bus protocol |
| TLU | Trap Logic Unit | VeeR control block |
| TMR | Triple Modular Redundancy | Radiation hardening in P01 |
| TMS | Test Mode Select | JTAG pin |
| TMSC | Test Mode Select Compact | cJTAG data pin |
| TPIU | Trace Port Interface Unit | Arm trace port in RP2350 |
| TRM | Technical Reference Manual | Product document type |
| TRNG | True Random Number Generator | Block in P13 |
| TRST | Test Reset | Optional JTAG reset pin |
| TV | Trace Verifier | Monitor in P07-P10 |
| UART | Universal Asynchronous Receiver-Transmitter | Transport of P13 debug unit |
| UL | Uncached Lightweight (TileLink) | TL-UL protocol variant |
| URL | Uniform Resource Locator | Web address of a source |
| US | United States | Patent jurisdiction |
| USB | Universal Serial Bus | Probe link and ESP32-C6 USB-JTAG |
| UVM | Universal Verification Methodology | Testbench methodology |
| VCC | Supply voltage | — |
| VDDIO18 | 1.8 V IO supply | EIC7700X JTAG supply |
| VHDL | VHSIC Hardware Description Language | HDL of R04 and R15 |
| VHSIC | Very High Speed Integrated Circuit | Origin of the VHDL name |
| VI | Section VI (Roman numeral) | Section number in P07/P08 |
| VLSI | Very Large Scale Integration | — |
| VLSIT | VLSI Technology (house prefix) | Project naming prefix |
| VPR | Nordic VPR RISC-V coprocessor | Core in the unverified nRF54L candidate |
| VS | Virtual Supervisor (mode) | Hypervisor privilege mode in XiangShan |
| VTS | VLSI Test Symposium | Venue of P11 |
| VU | Virtual User (mode) | Hypervisor privilege mode in XiangShan |
| WCET | Worst-Case Execution Time | Use of trace in P12 |
| WCH | Nanjing Qinheng Microelectronics | Vendor of D06 |
| WDT | Watchdog Timer | Stopped in Debug Mode |
| WFI | Wait For Interrupt | RISC-V sleep instruction |
| WIP | Work In Progress | R15 status |
| XLEN | Register width (32 or 64) | RISC-V parameter |

### 14.2 Feature/function glossary

| Feature/function | Definition | How it works | Why a user needs it | Related features |
|---|---|---|---|---|
| Run control and reset | Ability of the debugger to halt, resume and reset harts | `dmcontrol.haltreq/resumereq` drive `debug_req`; `ndmreset` resets the system except debug logic; `havereset` reports resets | Basic stop/go control of software | Core Debug Mode, Multi-hart selection |
| Core Debug Mode (Sdext) | Special processor mode entered on halt | The core saves the PC in `dpc` and the cause in `dcsr`, then runs from the DM; `dret` returns | Precise inspection without disturbing software state | Run control, Program buffer |
| Address/data match trigger | Hardware comparator on instruction or data address/value | `tdata1` (mcontrol/mcontrol6) selects match type and action, `tdata2` holds the value | Breakpoints in non-writable memory; watchpoints | Trigger chaining and actions |
| Abstract command: Access Register | DM command that reads or writes a hart register | Written to `command` with cmdtype 0; data moves through `data0-n` | Register view in GDB | Program buffer, Execution-based DM |
| DMI with clock-domain crossing | Transfer of DMI requests between the TCK and DM clock domains | Handshake or async FIFOs, typically 2-phase | Lets the probe run at any TCK | JTAG TAP + DTM |
| Host tool support documented | Statement or demonstration of OpenOCD/GDB support | Configuration files, compliance runs | Confidence that standard tools work | All core features |
| Program buffer | Small instruction memory executed by the hart in Debug Mode | Debugger writes `progbuf0-n`; postexec runs it; `impebreak` appends ebreak | CSR, FPU, memory and cache operations | Access Register, Abstract auto-execute |
| Debug across low power and reset | Debug behaviour when cores sleep, lose power or reset | `unavail` status, halt-on-reset, DTM on always-on supply | Debug boot code and low-power software | Run control |
| Debug disable / lock | Mechanism that blocks debug access | OTP/eFuse bits, life-cycle state or lock registers gate the DTM or DMI | Protects deployed devices and secrets | Debug authentication |
| Abstract auto-execute | Automatic re-execution of the last command | `abstractauto` bits trigger the command on data or progbuf access | Fast memory download | Program buffer |
| Trigger chaining and actions | Combination of triggers and choice of result | `chain` ANDs adjacent triggers; `action` selects breakpoint exception or Debug Mode | Range or conditional breakpoints; software use of triggers | Address/data match trigger |
| Alternative debug transport | Debug access other than 4/5-wire JTAG | cJTAG OScan1, SWD with an AP, 1-wire SDI, USB-JTAG, FPGA BSCAN | Saves pins or reuses existing interfaces | JTAG TAP + DTM |
| Execution-based DM | DM style where the hart executes commands | Hart parks in debug ROM and fetches generated instructions | Small DM and generic register access | Program buffer |
| External cross-trigger | Halt or trigger signals between the DM and other cores or pins | Req/ack trigger lines and a matrix | Halt heterogeneous subsystems together | Halt/resume groups |
| JTAG TAP + DTM | IEEE 1149.1 port with RISC-V DTM registers | TAP FSM, IR selects `dtmcs`/`dmi`; scans become DMI accesses | Standard probe connectivity | DMI CDC |
| Debug authentication | Check that the debugger is allowed | `authdata` challenge-response or key compare before `authenticated` is set | Secure field debug | Debug disable / lock |
| Multi-hart selection | Selecting and summarizing several harts | `hartsel`, `hasel`, `hawindow`, `haltsum0-3` | Multi-core debug | Halt/resume groups |
| System Bus Access | DM master on the system bus | `sbcs/sbaddress/sbdata` start reads and writes | Memory access while harts run | Abstract command: Access Memory |
| Halt/resume groups | Groups of harts that halt or resume together | `dmcs2` assigns groups; a halt in one hart propagates in hardware | Synchronous stop in SMP software | External cross-trigger |
| Instruction trace encoder (E-Trace) | Encoder that compresses retired-instruction flow | Emits packets on branches, exceptions and synchronisation | Non-intrusive execution history | On-chip trace buffer, Trace timestamp |
| On-chip trace buffer | Storage for trace packets on chip | FIFO and bus writes to SRAM or system memory | Trace without pins | Instruction trace encoder |
| Nexus / N-Trace | Trace in IEEE-ISTO 5001 message format | Nexus messages for program flow | Tool chains built on Nexus | Instruction trace encoder |
| Data trace | Trace of load/store addresses or values | Bus or core monitors emit data messages | Find data corruption | Off-chip trace port / funnel |
| Off-chip trace port / funnel | Combining encoders and exporting trace | Funnel arbitrates encoder streams; PIB drives trace pins | High-bandwidth multi-core trace | On-chip trace buffer |
| Trace timestamp | Time value attached to trace messages | Shared counter sampled by encoders | Correlate trace across cores | Off-chip trace port / funnel |
| Abstract command: Quick Access | Command that halts, runs progbuf and resumes | cmdtype 1 | Low-latency sampling | Program buffer |
| Abstract command: Access Memory | Command that reads or writes memory | cmdtype 2 with size and post-increment | Memory access without SBA or progbuf | System Bus Access |
| Instruction-count trigger | Trigger that fires after N instructions | `icount` decrements on retirement | Hardware single step for software debuggers | Address/data match trigger |
| Interrupt/exception triggers | Triggers on interrupt or exception causes | `itrigger`/`etrigger` compare cause bits | Halt at trap entry | Address/data match trigger |

## 15. References

**Standards (separate evidence class, not counted).**
- [S1] RISC-V Debug Specification 1.0, ratified 2025-02-21, https://docs.riscv.org/reference/debug/ (chapters 2-6).
- [S2] RISC-V External Debug Support 0.13.2.
- [S3] Efficient Trace for RISC-V (E-Trace) 2.0.
- [S4] RISC-V N-Trace and trace connectors, https://docs.riscv.org/reference/
- [S5] IEEE 1149.1.
- [S6] IEEE 1149.7.
- [L1] RISC-V International Regulations, Appendix A IPR Policy, https://riscv.org/regulations (read 2026-12-12).

**Product documents** (local copies and SHA-256 in `vlsit_source_manifest.csv`).
- [D01] ESWIN EIC7700X SoC TRM Part 1, Rev 1.1.
- [D02] Raspberry Pi RP2350 Datasheet, build 2026-11-19.
- [D03] Espressif ESP32-C6 TRM v1.2.
- [D04] Renesas R9A02G021 User's Manual: Hardware, Rev 1.10.
- [D05] Renesas RZ/Five User's Manual: Hardware, Rev 1.30.
- [D06] WCH QingKeV2 Microprocessor Debug Manual V1.0.
- [D07] Microchip PolarFire SoC MSS TRM DS60001702S.
- [D08] T-Head XuanTie C906 User Manual (openc906) 20240627.
- [D09] OpenHW CV32E40P User Manual, Debug & Trigger.
- [D10] lowRISC Ibex Reference Guide, Debug Support (debug.rst @ 9552204b).

**Papers.**
- [P01] Guzman-Garcia et al., Aerospace 13(5):464, 2026, doi:10.3390/aerospace13050464.
- [P02] Bal, Korkmaz et al., Pamukkale Univ. J. Eng. Sci., 2025, doi:10.5505/pajes.2025.95694.
- [P03] Gao et al., J. Phys.: Conf. Ser. 1976:012056, 2021, doi:10.1088/1742-6596/1976/1/012056.
- [P04] Gao et al., MATEC Web Conf. 355:03055, 2022, doi:10.1051/matecconf/202235503055.
- [P06] Richter, Zhou, Criswell, IEEE SecDev 2024, doi:10.1109/SecDev61143.2024.00021.
- [P07] Zgheib et al., Euromicro DSD 2022, doi:10.1109/DSD57027.2022.00067.
- [P08] Zgheib et al., IEEE HOST 2023, doi:10.1109/HOST55118.2023.10133542.
- [P09] Zgheib et al., COSADE 2023 (LNCS), doi:10.1007/978-3-031-29497-6_3.
- [P10] Zgheib et al., Microprocessors and Microsystems 2023, doi:10.1016/j.micpro.2023.104968 (duplicate of P07).
- [P12] Gamino del Río et al., Electronics 9(11):1873, 2020, doi:10.3390/electronics9111873.
- [P13] Zoni, Galimberti, Galli, IEEE Trans. Computers 2025, doi:10.1109/TC.2025.3551936.

**Repositories:** R01-R15 as listed in section 3a, with commits.

**Patents.**
- [PT1] US11119149B2, https://patents.google.com/patent/US11119149B2/en (read 2026-12-12).
- [PT2] US11537505B2, https://patents.google.com/patent/US11537505B2/en (read 2026-12-12).
