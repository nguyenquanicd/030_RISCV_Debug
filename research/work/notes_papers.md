# Paper evidence notes — RISC-V debug feature study

Companion to `evidence_papers.csv` (11 papers x 30 rows = 330 rows; F01..F29 + VER). P03 and P04 were added in a follow-up pass.
Text was taken from the local copies in `vlsit_sources/` with PyMuPDF. All 9 files gave usable text; the `.bin`/arXiv files are PDFs. Figures that are only images (for example P02 Fig. 1 and Fig. 3, P01 Fig. 1) could not be read, so anything shown only in a figure is not in the scoring.
Scoring rule: P = the paper discusses or implements the feature in substance; AMB = mentioned in passing, or a non-standard equivalent; NR = not reported.

## Duplication and overlap summary

- **P07 and P10 are the same work, conference then journal.** The HAL author version of P10 has exactly the same title as P07 ("A CFI Verification System based on the RISC-V Instruction Trace Encoder"). The manifest title for P10 ("Experimental EMFI detection ... Trace Verifier solution") does not match the HAL front page, although the DOI 10.1016/j.micpro.2023.104968 does match. P10 repeats P07's method, encoder, verifier and area tables almost word for word. It adds an electromagnetic fault-injection experiment on an FPGA (Sec. V-D), a memory-overhead figure (4.29 %) and some changed parameters (88-bit metadata entries instead of 96, about 6 cycles to verify instead of 4). **Count P07+P10 as one work** for prevalence.
- **P08 and P09 are distinct but incremental.** Both extend the pulp-platform E-Trace encoder with a hash-signature mode and reuse P07's Trace Verifier. P09 (COSADE 2023, CCFI) signs the executed instructions, giving code integrity plus control-flow integrity. P08 (HOST 2023, CIFER) also signs the core's pipeline control signals, which it calls control-flow and execution integrity. The text describing the encoder and verifier is shared. Treat them as **two publications from one design line**. Together with P07/P10 they make one author-group family (Zgheib, Potin, Rigaud, Dutertre; Mines Saint-Etienne / CEA). For F22 this family should count as one independent source, not four.
- **P10 is now marked in the manifest as a duplicate of P07** (same work_key). Its CSV rows are kept, and every P10 row's notes start with "Duplicate of P07".
- **P03 and P04 describe the same design from the same group** (S. Gao, W. Gao et al., China Agricultural University). Both use the same 2-stage RV32 IoT core, the same JTAG instructions (IDCODE, HALT/STEP, INTERRUPT), the same Debug RAM (0x400) / Debug ROM (0x800) flow, the same waveform signal names and largely the same reference list. They divide the material between them: P03 covers the JTAG interface module (TAP, data-register set, 41-bit bus-access register) and the processing module, with a halt waveform. P04 covers the changes inside the core (debug mode with dpc/dcsr, a tselect/tdata/mcontrol breakpoint module, pipeline flush, single step), adds a single-step waveform and gives a 180 nm synthesis figure. Overlap is high: about half of each paper's design content repeats the other, and neither paper cites the other. **Count P03+P04 as one design** for prevalence. Neither is a copy of the other. P02 cites P04 (its ref. [17]).
- P01 and P12 both target space applications; they do not overlap technically.
- P06 and P13 both use breakpoint-style hardware for security work: P06 for return-address protection, P13 for side-channel acquisition. Their mechanisms are different (standard Sdtrig versus custom).

---

## P01 — Guzman-Garcia et al., "A Portable, Compact, and Fault-Tolerant Processor for Spaceflight Applications" (GRV)
- **Venue/year:** MDPI Aerospace 13(5):464, 2026 (NASA GSFC).
- **Contribution:** GRV is a 32-bit, 3-stage RISC-V core written in VHDL. It is fault tolerant through TMR at RTL level and EDAC on memories and the register file, and it is portable across Microchip and Lattice space FPGAs. It sits in an AMBA 2.0 AHB/APB SoC. Debug gets only one short subsection.
- **Debug claims (Sec. 3.6, p.7):** a "minimal" RISC-V Debug Spec 1.0 DM. It uses the execution-based scheme, with program buffer and System Bus Access, halt, resume and single step. It is reached through standard JTAG and is said to work with OpenOCD and GDB. Table 1 lists Sdext and Sdtrig. The DM sits on AHB (Sec. 3.2).
- **Quantitative results (Table 2, p.12; whole core plus peripherals, no separate debug figure):**
  - RTG4: 4,896 4LUT / 3,216 DFF at 75 MHz.
  - CertusPro-NX: 8,369 LUT4 / 4,552 registers at 100 MHz; the FT version has 9,140 registers at 50 MHz.
  - RTProASIC3: 27,002 core cells at 32 MHz (FT version 54,036 cells at 16 MHz).
  - CoreMark/MHz 1.05 (Sec. 6.1).
- **OpenOCD/GDB connection details:** compatibility is stated only. No TAP IDCODE, IR length, adapter, OpenOCD config or session log is given. The test board has a JTAG header (Sec. 5, p.10).
- **Limitations:** the debug claim cannot be checked from the paper. Trigger count and type, progbufsize, SBA width, reset support and abstract-command support are all unstated. There is no debug area breakdown. The radiation campaign is future work.
- **Informs:** DM top level (execution-based plus progbuf plus SBA), choice of the "minimal 1.0" profile, placing the DM as an AHB slave, and the idea of TMR on debug registers in rad-hard builds.

## P02 — Bal, Korkmaz et al., "FPGA Prototyping: On-chip Debug Module for RISC-V Based SoC and Testing Processes Using Raspberry Pi with OpenOCD over JTAG"
- **Venue/year:** Pamukkale Univ. J. Eng. Sci. 31(7):1299-1306, 2025. The paper is in Turkish with an English abstract and conclusions; the analyst translated the rest.
- **Contribution:** an RV32IMAFBC SoC (5-stage CPU, 4-stage FPU, AHB/APB, 48 KB data cache, 128 KB instruction cache) on a Terasic DE10-Lite. A Raspberry Pi 4 runs OpenOCD over JTAG to load and run test programs: FPU sine, I2C accelerometer, bit-manipulation ANDN, FreeRTOS, atomics and CSR tests. The debug module is described only at block level (Fig. 1 and Fig. 3 are images and could not be read).
- **Quantitative results:**
  - FPGA use: 98.46 % of logic elements (48,552/49,760), Sec. 2 / Fig. 2.
  - Clock 16.66 MHz.
  - CoreMark 41.97 it/s, 2.51 CoreMark/MHz (Sec. 4.5, Table 4).
  - Dhrystone 70,582 /s, 40.17 DMIPS, 2.41 DMIPS/MHz (Table 5).
  - No debug-module area figure.
- **OpenOCD connection details (Sec. 3, Table 2, p.1302):**
  - Adapter: Raspberry Pi 4 Model B GPIO bit-bang. GPIO4 = TDI, GPIO5 = TDO, GPIO12 = TMS, GPIO13 = TCK (4-wire, no TRST/SRST listed).
  - Software flow: Raspbian, Eclipse IDE, RISC-V GNU toolchain, OpenOCD, JTAG, on-chip debug module.
  - **Not given:** TAP IDCODE, IR length, OpenOCD target or config file, and whether GDB is used (the paper says Eclipse, implying GDB, but never names it).
- **Spec version:** the paper cites the 2019 `riscv-debug-release.pdf` (ref. [11]). That suggests 0.13, but this is an inference only.
- **Limitations:** no DM register-level description; no detail of halt, resume, abstract commands or progbuf. The claim of "real-time monitoring" of internal signals is not explained. The core's ancestry is unclear: mmRISC-1, which has its own DM, is cited only in a benchmark comparison.
- **Informs:** host-tool bring-up (low-cost Raspberry Pi adapter) and the pin list for an FPGA debug test. It adds nothing to DM architecture.

## P03 — Gao, Xiao, Yang, Wu, Gao, "A fast on-chip debugging design for RISC-V processor"
- **Venue/year:** J. Phys.: Conf. Ser. 1976:012056 (CCCAR 2021), IOP, CC BY 3.0. A 4-page short paper.
- **Contribution:** JTAG debug for a 2-stage RV32 IoT core. Custom JTAG data registers (HALT, single-step, debug-interrupt, control, bus-access) cut the amount of data shifted in through TDI. The debug-interrupt and single-step registers are wired straight to the bus-access register. The processing module drives halt, run, step and breakpoint, and routes debug-bus reads to the debug register group, Debug RAM or Debug ROM. Halt is entered by HALT, then loading code into Debug RAM, then INTERRUPT. The PC goes to 0x800 (the handler) and then 0x400 (Debug RAM).
- **Functions (Table 1):** halt, run, single step, read and write of memory and registers, PC breakpoint.
- **Interface details (Sec. 2.1):**
  - Pins TDI, TDO, TCK, TMS and TRST.
  - Data registers: device ID (IDCODE), control, debug-bus access, debug interrupt, halt, single step, bypass.
  - The **bus-access register is 41 bits: 2-bit op, 34-bit data, 5-bit address.** This is the same shape as the debug-0.11 `dbus` register.
  - **IDCODE value and IR length are not given.**
- **Quantitative results:** none (no area, frequency or speed-up). Verification was RTL simulation in Vivado only, with a halt waveform (Fig. 3-4).
- **Limitations:**
  - "Fast" is claimed but never measured.
  - Not compliant with Debug Spec 0.13/1.0: custom JTAG instructions, no dtmcs/dmi, no abstract commands.
  - No host-tool (OpenOCD/GDB) support.
  - Single hart only; no silicon or FPGA run.
- **Informs:** DTM design trade-offs, mainly direct JTAG instructions versus DMI scans for lower scan latency. It also shows an execution-based DM using Debug RAM/ROM. The likely link to the 0.11 spec is an inference from the address map and the dbus width. The signal names (`cmt_dcause`, `dbg_irq_r`) and the 2-stage pipeline resemble the Hummingbird E203; this is also unconfirmed.

## P04 — Gao, Wu, Xiao, Wang, Yang, Gao, "A novel method for on-chip debugging based on RISC-V processor"
- **Venue/year:** MATEC Web Conf. 355:03055 (ICPCM 2021/2022), EDP Sciences, CC BY 4.0. A 5-page short paper.
- **Contribution:** the same design as P03, but described from inside the core:
  - Debug mode ranks above M-mode; on entry the PC is saved to dpc and the cause to dcsr (Sec. 3.3.1).
  - A hardware breakpoint module with tselect, tdata and mcontrol; a match enters debug mode (Sec. 3.3.2).
  - Pipeline-flush logic on the debug interrupt (Sec. 3.3.3).
  - A step-state register that masks other debug causes (Sec. 3.3.4).
  - Debug is entered as an interrupt, because the core does not support nested interrupts.
  - Single step is entered by STEP plus INTERRUPT over TDI; the core runs from Debug RAM and then leaves debug mode (Fig. 3-4).
- **Quantitative results:** whole chip about **11 mm² in SMIC 180 nm** (Synopsys Design Compiler, logic synthesis). There is no separate debug area and no frequency.
- **Limitations:** the trigger count is not given. Software breakpoints are claimed in the abstract but not described. Verification is RTL simulation only. No host tool, no spec version, and no IDCODE value or IR length.
- **Informs:** core-side Sdext integration (dcsr/dpc capture, step masking, pipeline flush on debug entry) and the minimum trigger CSRs (tselect/tdata/mcontrol) in a small 2-stage core.

## P06 — Richter, Zhou, Criswell, "DeTRAP: RISC-V Return Address Protection With Debug Triggers"
- **Venue/year:** IEEE SecDev 2024 (arXiv 2408.17248 copy).
- **Contribution:** DeTRAP uses Sdtrig triggers configured by M-mode software to make a shadow stack write-protected. It uses three triggers: a 2-trigger chain (PC ≥ untrusted code base AND store address < untrusted stack base) and one store-address trigger guarding the top of the shadow stack. It also fixes Rocket's undocumented failure to chain PC triggers with memory triggers: Rocket compared different pipeline stages, and DeTRAP adds "pretrigger" pipeline registers.
- **Quantitative results:**
  - Pipeline area +0.14 % (unrouted, Sky130, Chipyard/Hammer/OpenROAD, TinyRocketConfig with 4 triggers; Sec. VII-F).
  - The contribution list (p.2) says instead "adding just 0.87 % to the core pipeline". This inconsistency is in the paper itself.
  - FPGA prototype: rv32imafdc Rocket at 50 MHz on an XC7A100T with 8 address-match breakpoints (Table II).
  - Run-time overhead: 0.5 % on CoreMark-Pro, 0.8 % on BEEBS, 1.9 % on CoreMark, 1.4 % on Embench.
  - Code-size overhead: 7.9 % / 6.7 %.
- **Other trigger facts:** SiFive FU540/FU740 have 2 triggers per hart and FE310 has 8. Most implementations limit chains to 2 triggers. The authors know of no implementation that matches on opcode or data value.
- **Spec version:** the Rocket baseline follows the 0.13 trigger draft; the authors implemented a "more recent" trigger ISA but do not name the version.
- **Limitations:** single-core bare-metal only. Triggers raise breakpoint exceptions, not entry to debug mode. Debugger-versus-software trigger ownership (dmode) is not discussed. Longer chains and data matching are left as future work.
- **Informs:** trigger module design (F14/F17). Mixed PC/load-store chains must be aligned across pipeline stages. The trigger count matters, and a conformance test for chaining across pipeline stages is worth adding. Software may share triggers for security use.

## P07 — Zgheib, Potin, Rigaud, Dutertre, "A CFI Verification System based on the RISC-V Instruction Trace Encoder"
- **Venue/year:** Euromicro DSD 2022, pp.456-463 (HAL author version).
- **Contribution:** a "Trace Verifier" (TV) reads packets from the pulp-platform E-Trace encoder (formats 0-3, 31-entry branch map, resync counter, PC-range filter) attached to Ibex. It checks control flow against metadata held in BRAM. An optional encoder extension emits a packet after every discontinuity and forwards the instruction word, so corrupted branches can be detected.
- **Quantitative results (Artix-7, Sec. VI, Table IV):**
  - Ibex 640 slices; CV32E40P 1,171 slices.
  - Encoder 184 slices; the extension takes it to 186.
  - TV core 95 / 107 / 100 slices for the three variants.
  - TV is about 17 % of Ibex+encoder area, about 10 % of CV32E40P+encoder.
  - Metadata is 10-26 % of code size.
  - Check latency about 3-4 cycles per packet.
- **Spec version:** riscv-trace-spec GitHub, Nov 2020 snapshot; no version number given.
- **Limitations:** simulation only. Forward-edge and data attacks are not covered. Verifier FIFO depth depends on the application. No trace sink or debugger path is studied.
- **Informs:** E-Trace encoder sizing (about 184-239 Artix-7 slices for the pulp encoder), its packet-emission conditions, and the use of the encoder as an always-on monitor port. This supports an optional trace ingress port and filter.

## P08 — Zgheib et al., "CIFER: Code Integrity and control Flow verification for programs Executed on a RISC-V core"
- **Venue/year:** IEEE HOST 2023, pp.100-110 (HAL author version).
- **Contribution:** control-flow and execution integrity. The encoder is extended (backward compatible) to carry a MISR hash signature of the instructions plus Ibex pipeline control signals. The TV compares these with static metadata.
- **Quantitative results (Artix-7, Sec. VI):**
  - Encoder 239 slices, plus 46 for the integrity mode (285 total).
  - 47-bit signature module 58 slices, plus 25 for its connection to Ibex.
  - TV 357 slices (16-bit index) or 182 slices (12-bit index).
  - Total overhead 35.1-55 %.
  - 6-8 cycles per packet.
  - FIFO and LIFO sized 512 and 16 entries.
  - Metadata 16-68 % of code.
- **Limitations:** tightly tied to Ibex signals. Forward-edge and data faults are not covered. Area overhead is high.
- **Informs:** only the trace encoder (F22), as an example of extending E-Trace with custom packets. No DM relevance.

## P09 — Zgheib et al., "A CCFI Verification Scheme Based on the RISC-V Trace Encoder"
- **Venue/year:** COSADE 2023, LNCS, pp.42-61 (HAL author version).
- **Contribution:** code and control-flow integrity. The encoder is extended with a per-instruction hash signature, and the TV checks signatures for each basic block.
- **Quantitative results (Sec. 6):**
  - Encoder 239 slices, plus a 62-slice signature module (301 total).
  - TV core 170 slices; BRAM 256 blocks plus 148 slices at 16-bit width.
  - Total 26.1-44.5 %.
  - Maximum FIFO/LIFO depths seen: 153 / 9.
  - 6-8 cycles per packet.
  - Metadata 15-55 % of code.
- **Limitations:** same as P08. Overlaps strongly with P08 (see the summary above).
- **Informs:** F22 only.

## P10 — Zgheib et al., Microprocessors and Microsystems 103:104968, 2023 (manifest title "Experimental EMFI detection on a RISC-V core using the Trace Verifier solution") — **duplicate of P07**
- **Manifest status:** marked as a duplicate of P07 (same work_key). Its rows are kept for traceability, but it must not be counted separately.
- **Venue/year:** Elsevier Microprocessors and Microsystems, 2023. The HAL accepted manuscript carries P07's title.
- **Contribution:** the journal version of P07. It adds a real EM-pulse fault-injection run on Ibex (50 MHz, Nexys Artix-7, motorized XYZ stage, −605 V pulse). The run skipped the BNE in VerifyPIN, and the TV raised an error 6 cycles after the faulty packet (Sec. V-D, Fig. 14-15).
- **Quantitative results:**
  - Area 17 %, memory 4.29 % (abstract).
  - Encoder 184/186 slices (Table V).
  - Metadata 88 bits per discontinuity.
- **Informs:** same as P07. It is the only paper in the set with hardware fault experiments on a trace path.

## P12 — Gamino del Rio, Martinez Hellin, Polo et al., "A RISC-V Processor Design for Transparent Tracing"
- **Venue/year:** MDPI Electronics 9(11):1873, 2020 (Univ. Alcalá; patent ES2697548A1).
- **Contribution:** a 5-stage RV32 core written from scratch with a custom trace instruction. A dual-instruction fetch and a parallel trace pipeline execute the trace instruction alongside the preceding instruction, so instrumentation adds no cycles. The trace ID is latched in R_TRACE and driven to external monitoring hardware; a logic analyser time-tags it for RapiTime WCET analysis.
- **Quantitative results:**
  - LUTs 1,216 to 1,651 (+435, +0.68 % of device); registers 496 to 681 (+185) on an XC7A100T (Table 5, p.19). That is about 36 % relative to the small core.
  - Power 0.117 W to 0.118 W.
  - Critical path unchanged.
  - Instrumented code takes 3-4.3 % more cycles on a standard core and 0 % on the modified core (Sec. 6, Tables 2-3).
- **Limitations:** a non-standard ISA extension, and software instrumentation only. No branch or data trace, no on-chip timestamp, no buffer. Nexus is mentioned only in related work. No debug spec involved.
- **Informs:** only marginally the trace output (F25) and timestamping (time is applied outside the chip). It is a contrast case to E-Trace and N-Trace. Low relevance to the DM.

## P13 — Zoni, Galimberti, Galli, "An FPGA-Based Open-Source Hardware-Software Framework for Side-Channel Security Research"
- **Venue/year:** IEEE Transactions on Computers, 2025 (arXiv 2407.17432).
- **Contribution:** an open SCA research SoC (RV32IM, Wishbone, TRNG, DFS actuator, FreeRTOS) on a NewAE CW305 Artix-7 board. It has a **custom** debug subsystem: a global debug unit reached by UART that masters the Wishbone bus, plus local debug units. The CPU local debug unit offers halt, reset, resume, single step, register/PC/performance-counter access, a configurable PC breakpoint table and a "triggerpoint" table that toggles a board pin to arm the oscilloscope.
- **Quantitative results (Table I):**
  - Global debug unit 286 LUT / 248 FF.
  - CPU local debug unit 875 LUT / 587 FF.
  - DFS local debug unit 19 LUT / 29 FF.
  - CPU 4,386 LUT / 3,192 FF.
  - Debug therefore adds about 27 % of CPU LUTs.
  - CPU at 100 MHz and 50 MHz.
- **Limitations:** not compliant with the RISC-V Debug Spec, no JTAG, no OpenOCD. The paper calls it only "GDB-like". Requests are serialized one at a time.
- **Informs:** external trigger output (F19), UART debug transport (F02) as a non-standard option, and a useful area reference point for a minimal non-standard run-control and breakpoint unit.

---

## Cross-paper takeaways for the debug blocks
- **DM / DTM (F01-F13):** P01 and P02 cover them at block level only. P03+P04 (one design) give the most detail, but of a non-standard, 0.11-style JTAG debug: custom JTAG instructions, a 41-bit dbus-like register, Debug RAM/ROM, dcsr/dpc. No paper in the set gives an IDCODE value, IR length, dtmcs/dmi field values, or a measured DM area. Spec-based (0.13/1.0) architecture must come from specifications and repositories, not from these papers.
- **Triggers (F14, F17):** P06 is the only substantive source on chaining across pipeline stages and typical trigger counts (2-8). P04 gives only a minimal tselect/tdata/mcontrol description.
- **Trace (F22):** the Zgheib family (one effective source) gives pulp E-Trace encoder area and packet behaviour. P12 is a non-standard contrast case.
- **External trigger (F19):** P13 only, and non-standard.
- **F29 host tools:** P01 claims OpenOCD/GDB without detail. P02 gives the only concrete adapter wiring.
