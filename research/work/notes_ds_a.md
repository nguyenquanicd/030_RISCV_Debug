# Datasheet notes, group A (D01-D05)

Page numbers are PDF page indices (1-based) of the local files listed in the manifest. "Unknown" means the document does not say.

## D01 - ESWIN EIC7700X TRM Part 1 (SiFive P550 MCPU)

- Harts: four 64-bit P550 cores (RV64GC), 4 hardware breakpoints per hart (3.4.1, p187; 3.4.1.18, p312).
- Transport: the core-complex debug interface is either APB or JTAG/cJTAG (p328). SoC pins: JTAG0/1/2 with TCK/TMS/TDI/TDO; only JTAG2 has TRST; all on VDDIO18 (pin list p47). The datasheet does not say which JTAG port serves the MCPU. SYSCON bypass bits remove the U84, NPU E21, LPCPU E21 and VQ7 DSP from the JTAG chain (p162). MCPU IDCODE fields are set in mcput_cfg (mfr 0x489, p160).
- Clock/reset: most of the DM runs on debug_clock. dmcontrol stays writable without debug_clock, so haltreq can be set while ndreset holds the core in reset (p306). dmactive=0 gates the DM TileLink clock (p320). debug_ndreset resets the whole chip only when mcput_debug_ndreset_en=1 (p70, p159).
- DM type: execution-based Rocket-chip style DM, with debug ROM at 0x800 and FLAGS/HALTED/GOING handshake (p308-309, p316). Abstract commands cover GPRs only. progbuf=16, data=2, autoexec is supported (p321-324).
- SBA: bus master on the crossbar, 64-bit, coherent, not subject to PMP, works while harts run (p326-327).
- Cross-trigger: one halt group and one resume group (dmcs2). DM external trigger req/ack pairs go to a cross-trigger matrix (p325-326). The trace encoder has 3 trigger inputs and 3 outputs, broadcast and OR-reduced across encoders (p339-340).
- Trace: one Nexus (IEEE-ISTO 5001-2012) branch-trace encoder per core feeds one Trace Funnel. The funnel sink is SBA to system memory (hasSBASink=1). There is no SRAM, ATB or PIB sink, so no off-chip trace pins (p328-349). Timestamp is 40-bit, slave mode from the funnel (p338). Trace control is a TileLink slave on CBUS, which a JTAG probe can reach via SBA (p328).
- Security: dmstatus.authenticated resets to 1 and authbusy exists, but no authdata flow is documented. No fuse or lifecycle debug lock for the MCPU is documented (unknown).
- Low power: a hart that executes WFI becomes "unavailable" in dmstatus. While part of the cluster is off, the DM stays up. When the whole core complex is off, the DM is off but the DTM stays on ungated supply (JTAG) or APB is clamped (p327-328).
- Tools: OpenOCD uses autoexec for block memory transfers (p324). GDB is not mentioned.

## D02 - Raspberry Pi RP2350 datasheet (Hazard3)

- Harts: two Hazard3 harts (IDs 0/1), alongside two Cortex-M33 (3.5.3, p85; 3.8.5.2, p265).
- Transport: SWD only, on dedicated SWCLK/SWDIO pins (IOVDD domain, pull-up, fail-safe; Table 1677, p1335). One multidrop-capable SW-DP plus a CoreSight APB-AP at 0xA000 together form the RISC-V DTM. DM register addresses are multiplied by 4 (p84-85, p265). There is no public JTAG; a factory-test JTAG is fused off (10.10, p790-791). Self-hosted debug window at 0x40140000 (p86). DBGFORCE lets one core bitbang SWD to debug the other (p86).
- Power/clock: SW-DP and RP-AP are always-on. The DM is in the switched core domain on clk_sys. CDBGPWRUPREQ powers up the core domain, sequenced by the 32 kHz LPOSC (3.5.4, p86). The DM is momentarily unavailable while the clk_sys generator resets (p86).
- Reset: hartreset resets only the selected cores. ndmreset resets both cores only. Full reset is via SW-DP SYSRESETREQ, watchdog or the RUN pin. Rescue reset via RP-AP works with clocks stopped (p85-86, p89).
- DM: v0.13.2, GPR abstract access only, progbuf=2 with impebreak, abstractauto, hart array mask, halt-on-reset (p264-265). SBA arbitrates with core 1's load/store port. Bus filters (ACCESSCTRL) treat SBA as a debug access (p85).
- Triggers: 4 exact instruction-address triggers, no chaining, action is breakpoint exception or debug mode (p300-301).
- Security: OTP CRIT1.DEBUG_DISABLE and SECURE_DEBUG_DISABLE. A 128-bit OTP debug key (key 5/6) is entered through RP-AP DBGKEY. DEBUGEN and DEBUGEN_LOCK let Secure software re-enable or lock debug. DEBUG_DISABLE gates the RISC-V APB-AP (3.5.9, p89-90).
- Trace: the CoreSight ETM/ITM, funnel, 4-bit DDR TPIU (75 MHz) and trace-FIFO-to-SRAM DMA are for the Arm cores only. No RISC-V trace (p84, p87-88).
- Tools: OpenOCD/GDB are not named. The datasheet refers to generic 0.13.2 debug translators and Segger RTT over SBA (p85).

## D03 - Espressif ESP32-C6 TRM v1.2

- Harts: an HP CPU (hart 0) and an LP CPU (hart 1) behind one DM (3.4, p118).
- Transport: standard JTAG to the DTM. The JTAG source is either pads MTMS/MTDI/MTCK/MTDO (GPIO4-7; no TRST) or the built-in USB Serial/JTAG controller, which needs only USB D+/D-. The source is chosen by eFuse plus the GPIO15 strap (1.10.4, p72-73; IO MUX p262; ch.32, p1027-1028). The pad IO voltage domain is not given in the debug chapter (unknown).
- Clock/reset domains of the DM/DTM: unknown. CDC is not described.
- DM: v0.13. Abstract commands cover GPRs, progbuf=16 words, SBA is word-aligned (p71-72). dscratch0/1 are reserved for the DM (p75).
- Triggers: 4 mcontrol (type 2) on the HP core, exact or NAPOT, on execute/load/store address. The action is breakpoint exception or debug mode, with no chain field. tcontrol mte/mpte is present (1.11, p76-80). The LP core has 2 triggers (p118).
- Cross-trigger: custom CORE_XT_EN register at 0x20000900 inside the DM. It halts the other core when one halts and overrides RunStall. Resume needs the debugger (1.13, p83-84). HP_SYSTEM_CORE_DEBUG_RUNSTALL_ENABLE is in HP system registers (p594).
- Trace: RISC-V Processor Trace 1.0 (E-Trace) encoder on the HP CPU only, instruction delta trace with no context and no timestamp. A 128x8 FIFO feeds AHB writes into internal SRAM, loop or non-loop. The debugger dumps trace over JTAG/USB-JTAG (ch.2, p90-94). There are no trace pins.
- Security: eFuse DIS_PAD_JTAG and DIS_USB_JTAG are permanent. SOFT_DIS_JTAG is temporary and can be re-enabled through HMAC downstream mode against an eFuse key (p73; 21.2.2, p664).
- Low power: the LP CPU defaults to the debug "unavail" state until LPPERI_CPU_REG is cleared (p118). Other sleep behaviour of the debug logic is unknown.
- Tools: the documentation names gdb as debugger, OpenOCD as translator and ESP-Prog as adapter. OpenOCD selects hart 0/1 (p71, p118).

## D04 - Renesas R9A02G021 UM Rev 1.10

- Harts: one RV32IMAC+B hart, 48 MHz (2.1, p49; 2.8.1, p89).
- Transport: 2-wire cJTAG only (IEEE 1149.7 style; TCKC on P300/EXTAL, TMSC on P301; pull-up). The cJTAG adapter supports OScan1 with short connect sequence and escape reset (2.2, p50; 2.8.2, p91). TCKC runs up to 6.25 MHz, cycle 160 ns min, at VCC 2.7-5.5 V (p49; 37.10, p883). The DTM TAP has BYPASS/IDCODE(0x0E000447)/dtmcs/dmi (p62, p99-100).
- CDC: the DMI uses an asynchronous bridge, so 2 extra cycles are needed after Update-DR (p100). The DM is reset by POR and dmactive, the DTM by POR and dmihardreset (Table 2.3, p54).
- DM: v0.13.2. Access Register (GPR, CSR, dpc), Quick Access, Access Memory (8/16/32-bit, post-increment) and autoexec are all supported. progbuf=8, data=4, impebreak=0 (p89-96). There is no SBA ("no direct system bus access by the debugger", p55).
- Triggers: 4 type-2 triggers with match modes 0-5 plus 1.0 modes 8/9/12/13. They chain in pairs and the action is 0 or 1 (p97-99).
- Security: a 128-bit authdata is compared against an OSIS unlock ID in option-setting memory. OCDDIS disables debug (recoverable with ALeRASE). FAPR=0 locks debug permanently. Debug is locked in UART boot mode (2.4, p51-54).
- Low power: debug registers are retained in Snooze/Software Standby, but the DM does not answer the DMI there. The OCD first sets dtmcs.dmihardreset, then OCDREG MCUCTRL.DBIRQ (DMI 0x400) to wake and halt the MCU (2.3.2.1, p51; 2.5.7, p62-63). DBGSTOPCR masks WDT/LVD/parity resets and stops timers in OCD mode (p65-66).
- Trace: none documented. GDB/OpenOCD are not named; the manual refers to a generic "OCD emulator".

## D05 - Renesas RZ/Five UM Rev 1.30 (Andes AX45MP)

- Harts: a single AX45MP core at 1.0 GHz with 8 triggers (1.2.1, p52; Table 2.2, p62-63).
- Transport: 5-pin JTAG (TCK, TMS, TDI, TDO, TRST#). The DEBUGEN pin must be high before PRST# release to boot in debug mode. BSCANP selects boundary scan (43.1.2, p2413-2414). JTAG IO domain is JTAG_PVDD; TCK cycle 50 ns min (48.5.6, p2471). The timing table also uses SWCLK/SWDIO names, but SWD is not described elsewhere.
- DM/DTM: Andes NCEPLDM200 and NCEJDTM200, debug spec v0.13. Register details are deferred to the AX45MP-1C reference manual (43.1, p2412; 43.3.2, p2417).
- DM type: the system-bus view shows Debug ROM, a 64-byte program buffer window and abstract data at base 0x0_10C0_0000, so it is execution-based (43.2.1, p2416). The DMI map lists progbuf0-15, autoexec, hawindow and sbcs (p2416).
- SBA: the DM masters the whole 0-0x3_FFFF_FFFF system-bus space (43.2.3, p2416). The DM is a bus master in the access table, and its security attributes cannot be changed (5.3, p104, p107). The DM slave security level is set via SYS_SLVACCCTL1.DM_SL (p127).
- Reset: the debug reset, TRST# and ndmreset ranges are in Table 7.11. The DTM and DM are not reset by ndmreset or by WDT system reset (7.3.2.1, p341).
- Security: three modes: no authentication (default), SEC authentication through the security IP, and authentication refusal. The last two exist only on secure part numbers (43.4.1, p2418; 1.3, p60).
- Debug events stop the WDT and GTM counters (43.6.2-43.6.3, p2419). No external cross-trigger is described.
- Trace: the core configuration says "Trace interface: None" (Table 2.2, p63).
- Low-power behaviour of the debug logic: unknown. OpenOCD/GDB: not mentioned.
