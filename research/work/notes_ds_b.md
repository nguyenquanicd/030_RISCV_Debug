# Architecture and integration notes: sources D06-D10

Locators give the section and the PDF page (printed page in brackets where it differs). "Unknown" means the source does not document the item.

## D06: WCH QingKeV2 Microprocessor Debug Manual V1.0

- **Transport and pins:** one bidirectional wire (SWIO). The host connects through a WCH-LINK adapter over USB (Ch.1 Fig 1-1, p2). Bits are coded by the length of the low pulse. There are two speed modes, fast 1x and normal 2x, and normal 2x is the default after reset (2.2, p3-4). The link has its own packet format: a 7-bit DM address, a R/W bit, 32-bit data and optional even parity, plus a "bypass" packet that repeats the last address (2.1, p3).
- **Interface registers:** CPBR, CFGR and SHDWCFGR sit at 0x7C-0x7E. Writes need KEY=0x5AA5. CRC8, dual/quad IO and command extension are listed but not supported in this version (2.3, p4-7). Holding the line low for more than 256 time bases resets the interface (2.4, p7).
- **Debug clock/reset domains:** the interface runs on a divided clock; for example the CH32V003 uses HSI/3 = 8 MHz (2.4, p7). No CDC or DMI clocking is described, so that is unknown. ndmreset resets everything except the DM, and dmactive=0 resets the DM (Table 3-4, p9).
- **DM:** follows 0.13.2 (Ch.3, p8). Implemented registers: data0-1, dmcontrol, dmstatus, hartinfo, abstractcs, command, abstractauto, progbuf0-7 and haltsum0 (Table 3-1, p8). Only Access Register commands are supported (Table 3-8, p11). The program buffer has 8 words, and the DM appends an ebreak when the buffer is full (p8-9). hartinfo says data0 is memory-mapped at 0xE00000F4 (Table 3-6, p10).
- **SBA bus:** none, because sbcs is not in the implemented list. Memory is reached through program-buffer load/store instructions (3.2, p18-20).
- **Harts:** one, so the hartsel field is reserved (Table 3-4, p9; Table 3-11, p13).
- **Triggers:** dcsr.cause lists trigger entry, but dpc update for a trigger is "temporarily not supported" (Tables 3-12 and 3-14, p12-14). The trigger count is unknown.
- **Trace sink:** none documented.
- **Security/lock:** dmstatus.authenticated resets to 1 and there is no authdata (Table 3-5, p10). No debug lock is described.
- **Low-power behaviour:** unknown. The core supports WFE (p1), and dcsr.stoptime stops the system timer in debug mode (p12).
- **OpenOCD/GDB:** not mentioned. Only the WCH-LINK hardware is named.

## D07: Microchip PolarFire SoC MSS TRM (DS60001702S)

- **Transport and pins:** the MSS has a JTAG debug port that conforms to debug spec 0.13. Its instruction register is 8 bits (3.1.13, p28). The port can be reached from fabric JTAG I/Os or from on-chip JTAG pins, selected in the MSS Configurator (3.1.13.4.1, Fig 3-6, p32). Inside the trace block, JPAM bridges the JTAG debug module (3.1.14.4.2, p35).
- **Debug clock/reset domains:** the MSS JTAG port runs at 50 MHz and the pins at 25 MHz (p28). The trace message bus uses the MSS AXI clock (3.1.14.4.3, p36). The debugger can assert DEBUGER_RESET, which acts like SCB_MSS_RESET (Table 8-1, p149). Boot mode 0 keeps the harts in a loop until a debugger sets their PCs (7.1.1, p139-140). DMI CDC is unknown.
- **DM:** a SiFive execution-based DM. Its memory map holds a 16-word program buffer and one word of data RAM at 0x300-0x3FF, a debug ROM at 0x800-0xFFF and flags. Only GPR Access Register commands are supported; everything else runs from the program buffer (3.1.13.3, p31-32).
- **Harts:** the E51 plus four U54 cores, all debugged through one port. SoftConsole debugs one core at a time (3.1.13.4.2, p33). Halt groups are unknown.
- **Triggers:** 2 breakpoint registers per core (mcontrol type 2). They support exact, NAPOT and chained-range matching, action 0 (breakpoint exception) or 1 (enter Debug mode), and maskmax=4. Trigger types 3 and above are reserved (3.1.13.2, p29-31).
- **SBA bus:** unknown (not mentioned).
- **Trace:** 5 RISC-V trace modules provide instruction trace with filtering (3.1.14.4.9, p36). AXI Monitor 0 traces address and data on S1-S8, and AXI Monitor 1 traces addresses on L2-to-DDR (p36). There is a 40-signal Fabric Trace logic analyser, a Virtual Console and an AXI Communicator for firmware (3.1.14, p33-36).
- **Trace sink:** the System Memory Buffer stores messages in shared DDR through the AXI switch (3.1.14.4.8, p36). Off-chip output goes through the JTAG Communicator; no trace pins are described. The protocol is message based (UltraSoC style) and is not called Nexus. Lauterbach is the named trace IDE (p33, p37). Timestamps are unknown.
- **Security/lock:** no debug authentication or lock is described in 3.1.13. Secure boot (7.1, p139-147) authenticates eNVM only. The SCB system registers configure "trace and debug connectivity" (p117).
- **Low-power behaviour:** unknown. The watchdog halts in the Debug state (p103).
- **OpenOCD/GDB:** not stated. Microchip SoftConsole handles multi-core debug and SmartDebug handles the fabric (3.1.13.4, p32).

## D08: XuanTie C906 User Manual (openc906, 20240627, Chinese)

- **Transport and pins:** standard 5-wire JTAG, compatible with debug 0.13.2. The chain is debugger software, then a debug agent over the network, then a probe over USB, then JTAG to the CPU (11.1, PDF p78 [61], Fig 11.1).
- **DM registers:** DATA0-1, DMCONTROL, DMSTATUS, HAWINDOW, ABSTRACTCS, COMMAND, ABSTRACTAUTO, NEXTDM, PROGBUF0-15 (0x20-0x2F), DMCS2, SBCS/SBADDRESS0/SBDATA0 and HALTSUM0. T-Head adds custom registers: ITR (0x1F) sends an instruction directly to the LSU, and there are CUSTOMCS/CUSTOMCMD/CUSTOMBUF0-7 and COMPID (Table 11.1, p79; p80). CUSTOMCMD types are an async debug request, an internal register move and PC sampling (Table 11.3, p80).
- **Config options:** minimum is 1 program buffer word with implicit ebreak and 1 hardware breakpoint. Typical is 2 program buffer words, 3 breakpoints and an 8-entry PCFIFO. Maximum is 2 program buffer words, 8 chainable breakpoints, a 16-entry PCFIFO and a separate debug AXI port (11.3, p80-81).
- **Inconsistency:** Table 1.1 (p19) says the openc906 maximum configuration has "4 program buffers". That contradicts the 2 words in 11.3.
- **SBA bus:** SBCS is present, and memory can be accessed while the CPU runs at full speed (p78). The maximum configuration adds a dedicated debug AXI interface (p80). The main bus is a 128-bit AXI4 master (p18).
- **Harts:** the C906 is single-core, but the DM implements HAWINDOW, HALTSUM0 and DMCS2. The meaning of the halt groups is undocumented.
- **Debug clock/reset domains:** unknown. Debug entry after reset and asynchronous debug entry are supported (p78, p81).
- **Trace sink:** no trace encoder. The PCFIFO records recent PC jumps on chip, and CUSTOMCMD PC sampling copies the last jump target (p80).
- **Security/lock:** unknown, no authdata.
- **Low-power behaviour:** the CPU power-down example requires software to forbid external debug requests before WFI, and WFI gates the CPU clock (13.6, p101; 14.1.61, p132). MCYCLE stops in debug mode (p317).
- **OpenOCD/GDB:** not mentioned. The T-Head DebugServer agent is named (16.1.9.1, p328).

## D09: CV32E40P User Manual, Debug & Trigger (HTML, latest)

- **The core has no DM.** Debug is execution based per spec 0.13.2. An external DM and DTM are required, and the recommended open-source DM is PULP "RISC-V Debug Support for PULP Cores" (riscv-dbg) (Debug & Trigger, Note).
- **Core-DM interface:** debug_req_i is the halt request, synchronous to clk_i, and must be held for at least one cycle. The status outputs are debug_havereset_o, debug_running_o and debug_halted_o, and exactly one is asserted at a time. dm_halt_addr_i and dm_exception_addr_i give the entry addresses and must be word aligned (Table 62, Debug Interface).
- **Reset behaviour:** the core is "unavailable" until rst_ni is released and fetch_enable_i is sampled. If debug_req_i is asserted before or with fetch_enable_i, the core halts straight out of reset (Debug state).
- **Core registers:** dcsr, dpc and dscratch0/1, plus tselect, tdata1, tdata2 and tinfo. tdata1.dmode is hardwired to 1 (Core Debug Registers).
- **Triggers:** one trigger, instruction-address match only (Debug & Trigger intro).
- **Not supported:** optional debug features 10-12 from spec section 4.1 (program buffer control transfers). Single-step with an interrupt executes the first handler instruction, which the 1.0 intent does not allow (Interrupts during Single-Step).
- **Not covered by this core page:** transport, SBA, harts, trace sink, security and low power. These are unknown here and depend on the integrator and the external DM.
- **OpenOCD/GDB:** GDB-over-JTAG is mentioned only as an illustration.

## D10: Ibex Reference Guide, Debug Support (debug.rst @ 9552204b)

- **The core has no DM.** Debug is execution based per spec 0.13. An external DM and DTM are required: PULP riscv-dbg is recommended, and OpenTitan is the integration example (Debug Support, note).
- **Core-DM interface:** a single input, debug_req_i. The parameters are DmBaseAddr, DmAddrMask, DmHaltAddr and DmExceptionAddr (Interface; Parameters).
- **Triggers:** DbgTriggerEn enables tselect/tdata1/tdata2, and DbgHwBreakNum sets the trigger count. Trigger types are not described in this file (Parameters; Core Debug Registers).
- **Core registers:** dcsr, dpc and two dscratch registers, accessible only in Debug mode (Core Debug Registers).
- **Security:** this commit's file includes a CHERIoT section. In Debug mode, CHERIoT capability checks are bypassed, so debug ROM, program buffer and abstract-command code can read all memory. The doc warns integrators to keep untrusted parties away from the DM, and it adds depcc, dscratchc0 and dscratchc1 (Debug Mode in CHERIoT). No lock mechanism is described.
- **Unknown:** transport, debug clock domains, SBA, harts, trace sink and low power.
- **OpenOCD/GDB:** GDB-over-JTAG is mentioned only as an illustration.
