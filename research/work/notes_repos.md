# Repository evidence notes: RISC-V debug RTL (R01..R15)

Date: 2026-12-12. Method: individual files read at the pinned commits through raw.githubusercontent.com and the GitHub tree API (no clones). Citations use `owner/repo@commit7:path:line`. Per-feature scores are in `evidence_repos.csv` (15 repos x 30 rows: F01..F29 + VER).

Scoring conventions used in the CSV:
- Wrappers and cores that reuse another repo's DM (R02 from R01, R10 from R09, R13 from R01, R14 from R03) score the DM features with the status of the source repo and the note `inherited from Rxx`. A note `added by Rxx` marks what the wrapper itself contributes. The aggregator can drop the inherited rows to avoid double counting.
- Core-only (R12) and trace-only (R11) and transport-only (R15) repos score out-of-scope features as NR, not A.
- A is used only where the code shows the absence (field tied to 0, command rejected, register not decoded, README "not implemented").

## 1. Comparison table

| ID | Repo | Function covered | DM style | Abstract-command FSM (states) | Key parameters | Interfaces | Clocks / CDC | Testbench seen | OpenOCD claim | Licence |
|---|---|---|---|---|---|---|---|---|---|---|
| R01 | pulp-platform/riscv-dbg | DM + JTAG DTM + SBA | Exec-based (debug ROM park loop, generated abstract-command words) | dm_mem: Idle, Go, CmdExecuting; DTM: Idle, Read, WaitReadValid, Write, WaitWriteValid; SBA: Idle, Read, Write, wait | NrHarts param; progbuf 8; datacount 2; BusWidth 32/64; no triggers | DMI (internal), generic req/gnt slave (ROM) and master (SBA), debug_req_o per hart, unavailable_i | TCK vs DM clk: two clearable 2-phase CDC FIFOs (dmi_cdc) | tb/ (README) | Yes, OpenOCD compliance + riscv-tests/debug | Solderpad 0.51 |
| R02 | lowRISC/opentitan rv_dm | Wrapper of R01 | Exec-based (inherited) | inherited | NrHarts param, BusWidth 32 fixed | TL-UL regs, TL-UL mem window, TL-UL SBA host, optional TL-UL DMI, JTAG | R01 CDC; LC signals synchronised (prim_lc_sync, prim_mubi sync) | not checked | not checked | Apache-2.0 |
| R03 | chipsalliance/rocket-chip | DM, JTAG DTM, SBA, core triggers/dcsr, trace framework | Exec-based (HALTED/GOING/RESUMING flags, WHERETO, ROM 0x800) | CtrlState: Waiting, CheckGenerate, Exec, Custom; SBA: Idle, ReadReq, WriteReq, ReadResp, WriteResp | nComponents; progbuf 16 (0..16); data 4 (1..16); haltgroups <32; ext triggers <=16; SBA up to 128 bit; nBreakpoints | DMI / JTAG / APB export; TileLink SBA; debugInt to harts; ext trigger req/ack | Outer (DMI clk) / Inner (core clk) via TLAsyncCrossing + AsyncQueue, safe reset option; 3-flop syncs for ext triggers and hart reset | SimJTAG (used by R14) | not stated in files read | Apache-2.0 / BSD |
| R04 | stnolting/neorv32 | DM, DTM, auth, triggers, trace buffer | Exec-based (code ROM + pseudo progbuf + DCI flags) | CMD_IDLE, CMD_CHECK, CMD_START, CMD_PENDING | NUM_HARTS 1..4; progbuf 2 + impebreak; data 1; triggers 1..16 (mcontrol6); trace depth up to 32768 | DMI internal, CPU bus to DM memory, halt_req_o per hart, ndmrstn_o | TAP runs in clk_i with 3-flop TCK oversampling (no DMI CDC) | not checked | Yes (README: OpenOCD, GDB, Segger) | BSD-3-Clause |
| R05 | syntacore/scr1 | DM, DMI, TAPC, HDU, TDU | Instruction-feeding hybrid (DM program buffer fetched by HDU, no debug ROM) | ABS_STATE: IDLE, ERR, EXEC, XREG_RW, MEM_SAVE_XREG(_FORADDR), MEM_RW, MEM_RETURN_XREG(_FORADDR), CSR_RO, CSR_SAVE_XREG, CSR_RW, CSR_RETURN_XREG; DHI: IDLE, EXEC, EXEC_RUN, EXEC_HALT, HALT_REQ, RESUME_REQ, RESUME_RUN | 1 hart; progbuf 6 + impebreak; data 2; triggers 2 or 4 + icount | JTAG TAP (+SCU chain), DMI internal, HDU pipe interface | tapc_synchronizer moves chain controls TCK -> sys clk | not checked | not in README lines read | Solderpad 0.51 |
| R06 | chipsalliance/Cores-VeeR-EL2 | DM (non-exec), JTAG TAP + DMI sync, triggers, MPC halt | Non-exec (core command port) | IDLE, HALTING, HALTED, CORE_CMD_START, CORE_CMD_WAIT, SB_CMD_START, SB_CMD_SEND, SB_CMD_RESP, CMD_DONE, RESUMING; SB: SBIDLE, WAIT_RD/WR, CMD_RD/WR(_ADDR/_DATA), RSP_RD/WR | 1 hart; progbuf 0; data 2; 4 triggers; SBA 64-bit AXI4 | dbg_cmd (gpr/csr/mem) to core, AXI4 SB master, dbg_halt_req/resume_req pulses, MPC halt/run pins | dmi_jtag_to_core_sync (enable synchroniser) | not checked | not stated | Apache-2.0 |
| R07 | XUANTIE-RV/openc906 tdt | DM, DTM (TAP5 + 2-wire TAP2), SBA, triggers | Instruction injection (ITR register, REGACC via dscratch) | REGACC: IDLE, WDSC0, RDSC0, X6_2_DSC1, DSC1_2_X6, DSC0_2_G, G_2_DSC0, C_2_X6, X6_2_C, X6_2_DSC0, DSC0_2_X6 | CORE_NUM 1..4; progbuf up to 16; data up to 12; ext halt/resume triggers 1..4; SBA AXI/AHB 32/64/128, 40-bit addr | DTM -> APB master -> DM APB slave (12-bit), system APB mux, AXI/AHB SBA, per-core halt/resume/reset, ext trigger pads | tdt_apb_master TCK -> sys_apb_clk; pulse syncs to core clk; unavail 2-flop | not checked | not stated | Apache-2.0 |
| R08 | riscv-mcu/e203_hbirdv2 | Debug spec 0.11 DM + DTM + debug CSRs | Exec-based 0.11 (debug ROM + 7-word debug RAM) | none (0.11, no abstract commands) | HART_NUM param (effectively 1); dramsize 6 | JTAG pins, ICB access to debug RAM/ROM, o_dbg_irq | sirv_gnrl_cdc_tx/rx handshake, ASYNC_FF_LEVELS=2 | bundled riscv-tests/debug | implied (Hummingbird debugger) | Apache-2.0 |
| R09 | SpinalHDL/SpinalHDL debug lib | DM + JTAG DTM + SWD DTM + JTAG tunnel | Non-exec (DebugHartBus ops DATA/EXECUTE/REG_READ/REG_WRITE) | IDLE, DECODE, READ_INT_REG, WRITE_INT_REG, WAIT_DONE, POST_EXEC, POST_EXEC_WAIT | harts <=32; progBufSize param; datacount param; optional SBA (64-bit) | DebugHartBus per hart, DebugSysBus (TileLink via fiber), JTAG, SWD, BSCAN tunnel | jtagCd/swdCd vs debugCd via ccToggle | tester/.../debug/*Test.scala | not stated | SpinalHDL lib licence |
| R10 | SpinalHDL/VexiiRiscv | Core debug + triggers, embeds R09 DM | Non-exec (inherited, injector port) | inherited | harts 1; progbuf 2; datacount XLEN/32; debugTriggers param (type 2) | DebugHartBus, JTAG/tunnel/SWD selectable | inherited ccToggle | not checked | not stated | MIT |
| R11 | pulp-platform/rv_tracer | E-Trace encoder | n/a | n/a (packet emitter, priority, filter, resync) | N retire ports; branch map 31; TIME_LEN 64; payload 248 bit | itype/iaddr/iretire/ilastsize/cause/tval/priv ingress, APB config, packet out + encapsulator_ready | single clock | tb/ per module + test vectors | n/a | Solderpad 0.51 |
| R12 | lowRISC/ibex | Core debug mode + triggers | Core for exec-based DM | n/a (controller FSM has DBG_TAKEN_IF / DBG_TAKEN_ID) | DbgTriggerEn, DbgHwBreakNum; DmHaltAddr/DmExceptionAddr | debug_req_i, RVFI | n/a | dv/ (not read) | Yes (README demo with OpenOCD/GDB) | Apache-2.0 |
| R13 | openhwfoundation/cva6 | Core Sdtrig triggers + dcsr; APU uses R01; Altera vJTAG DMI | Core for exec-based R01 | inherited | SdtrigNrTriggers; mcontrol6/icount/itrigger/etrigger options; DmBaseAddress | debug_req_i; vJTAG DMI | R01 dmi_cdc (clear tied 0 in vJTAG) | verif/tests/custom/sdtrig (listed) | not stated | Solderpad 0.51 |
| R14 | OpenXiangShan/XiangShan | Wrapper of R03 DM + NewCSR debug + triggers + trace ingress | Exec-based (inherited) | inherited | numCores; DM params in config (not read) | JTAG DTM (R03), ResetCtrlIO, dmactive handshake | R03 async DM, separate debug/TL clocks | SimJTAG harness | not stated | MulanPSL-2.0 |
| R15 | mfkiwl/cjtag_bridge | cJTAG OScan1 -> 4-wire JTAG bridge | n/a | ctrl FSM S_NTDI, S_TMS, S_TDO | TCKC <= clk_i/5 | TCKC/TMSC (tri-state) in, TCK/TMS/TDI/TDO out | 3-flop oversampling of TCKC/TMSC | sim/cjtag_bridge_tb.vhd (GHDL) | n/a | BSD-3-Clause |

## 2. Per-repository microarchitecture facts

### R01 pulp-platform/riscv-dbg
- Execution-based DM: the hart parks in a debug ROM at HaltAddress 0x800 and jumps through WhereTo (0x300) to either the generated abstract-command words or the program buffer; per-hart flags live at 0x400..0x7FF (pulp-platform/riscv-dbg@643607e:src/dm_mem.sv:81, src/dm_pkg.sv:28).
- Access Register is translated into load/store instructions (GPR, FPR, CSR through a scratch GPR); postexec without transfer short-cuts to the program buffer (src/dm_mem.sv:315, src/dm_mem.sv:396).
- Fixed package constants: progbuf 8, datacount 2, version 0.13 (src/dm_pkg.sv:20..25); impebreak not set.
- Multi-hart via NrHarts with haltsum0..3 but hasel forced to 0 (src/dm_csrs.sv:103, src/dm_csrs.sv:580).
- SBA master FSM with byte-enable masking for 8..64-bit accesses (src/dm_sba.sv:71).
- DMI CDC: two clearable 2-phase FIFOs; dmihardreset/TAP reset clear the core side through clear-pending edge detection (src/dmi_cdc.sv:50, src/dmi_cdc.sv:92).
- Deviations/limits: README states Quick Access, Access Memory, triggers and authentication are not implemented and that TCK must be slower than the system clock (README.md:26..33); hartreset written back as 0, hasresethaltreq 0 (src/dm_csrs.sv:269, src/dm_csrs.sv:582).

### R02 lowRISC/opentitan rv_dm (wrapper of R01)
- Adds TL-UL front ends: register port, debug-memory window, SBA host and an optional TL-UL DMI port that replaces JTAG (lowRISC/opentitan@db7b586:hw/ip/rv_dm/rtl/rv_dm.sv:69..93, :512).
- Life-cycle gating hardened with MuBi bit-lane multiplexers: bus side enabled by lc_hw_debug_en or lc_dft_en depending on OTP_DIS_RV_DM_LATE_DEBUG and the LATE_DEBUG_ENABLE CSR (rv_dm.sv:284; rv_dm.hjson:482 REGWEN lock).
- TAP side gated separately by the latched pinmux_hw_debug_en so the DM stays reachable during an NDM reset (rv_dm.sv:290..294 comment block).
- ndmreset acknowledgement generated after observing the LC reset assert and release through a 2-flop synchroniser (rv_dm.sv:333..400).
- Integrity errors on SBA/ROM gates raise alerts (rv_dm.sv:162).
- No authentication; life cycle substitutes for it.

### R03 chipsalliance/rocket-chip
- DM split into Outer (DMI clock: dmcontrol, hart array, hrmask) and Inner (core clock: abstract commands, progbuf) linked by TLAsyncCrossing/AsyncQueue with optional safe reset (chipsalliance/rocket-chip@052ab7b:src/main/scala/devices/debug/Debug.scala:671..746).
- Abstract FSM Waiting/CheckGenerate/Exec/Custom; Quick Access rejected at elaboration and Access Memory not enumerated (Debug.scala:84, :850, :1720).
- Rich feature set behind parameters: hart array window, halt groups with dmcs2 (FIRED state machine), external trigger in/out with req/ack and 3-flop syncs, authentication port, hart reset, implicit ebreak (Debug.scala:111..127, :1022..1150, :1354).
- SBA is a TileLink master with sbversion 1, up to 128-bit accesses, autoincrement, alignment and size checks (SBA.scala:20..199).
- Export protocols DMI, JTAG and APB; CJTAG is declared in the enumeration but not wired in Periphery.scala (Periphery.scala:24..39) -- declared-but-unused option.
- externalDisable forces TMS high, a coarse debug disable (Periphery.scala:169).
- Trace package is a framework: E-Trace style ingress bundle, abstract encoder and sinks, sink arbiter; no concrete encoder in the tree (src/main/scala/trace/TraceCoreInterface.scala, TraceEncoder.scala:26).
- Core triggers: mcontrol-like BP with chain and action (0 exception, 1 debug, watch outputs), tmatch equal/NAPOT/range, mcontext/scontext textra (rocket/Breakpoint.scala:11..118).

### R04 stnolting/neorv32
- DTM oversamples TCK with a 3-flop shift register in clk_i; the whole TAP runs synchronous to clk_i, so there is no DMI CDC but clk_i must be much faster than TCK (neorv32_debug_dtm.vhd:72..98).
- Abstract FSM CMD_IDLE/CHECK/START/PENDING accepts only cmdtype 0, GPR 0x1000..0x101f, 32-bit (neorv32_debug_dm.vhd:467..474).
- 2-word program buffer plus impebreak; one data register; nscratch 1, dataaccess with memory-mapped data (neorv32_debug_dm.vhd:325, :356..371).
- Reports Debug Spec 1.0 (version 3) and ndmresetpending (neorv32_debug_dm.vhd:323, :337).
- Authenticator is a replaceable module; the shipped one is explicitly unsecure (write 1 to authenticate) (neorv32_debug_auth.vhd:4..7, :52).
- Triggers: 1..16 mcontrol6, execute/load/store equal match, action fixed to debug mode, chain 0, tinfo Sdtrig 1.0 (neorv32_cpu_hwtrig.vhd:127..164).
- Trace buffer stores src/dst address pairs of control-flow changes with start/stop/auto-stop and an interrupt (neorv32_tracebuf.vhd:37..69).

### R05 syntacore/scr1
- DM is not ROM-based: the HDU fetches program-buffer words directly from the DM (pbuf_addr/pbuf_instr) and the abstract FSM sequences GPR save/restore for memory and CSR accesses (syntacore/scr1@6a4ed70:src/core/scr1_dm.sv:65..66, :90..103).
- Supports Access Register (GPR/FPR/CSR) and Access Memory, 6-word progbuf, impebreak (scr1_dm.sv:180..191, :756..757).
- ndmreset and hartreset outputs, havereset with power-up skip, DM clock enable gating (scr1_dm.sv:61, :253, :595).
- TAP has an extra SCU chain; chain controls cross to system clock in scr1_tapc_synchronizer (scr1_tapc_synchronizer.sv:3..33).
- TDU: 2 or 4 mcontrol triggers + optional icount (scr1_arch_description.svh:81..97, :145..146).
- Defect: TDU header and section comment say "triggers chaining supported" but tdata1.chain reads back constant 0 and no chain logic exists (scr1_pipe_tdu.sv:17, :195, :397).

### R06 chipsalliance/Cores-VeeR-EL2
- Non-exec DM: abstract register/memory commands are executed by the core through a dbg_cmd port (type 0 GPR, 1 CSR, 2 memory) or by the SB AXI master (Cores-VeeR-EL2@3cefefd:design/dbg/el2_dbg.sv:30..34, :151).
- progbufsize 0, postexec illegal; abstractauto still implemented (el2_dbg.sv:415..426, :449).
- SBA on 64-bit AXI4 with a separate SB FSM, sbversion 1 (el2_dbg.sv:64..126, :152, :312..317).
- dmcontrol implements only haltreq, resumereq, ackhavereset, ndmreset, dmactive; hartreset tied 0 (el2_dbg.sv:370..377).
- Cross-trigger style MPC pins (mpc_debug_halt_req/run_req/reset_run_req) and i_cpu_halt_req in the TLU (el2_dec_tlu_ctl.sv:52, :186..188).
- 4 triggers with PC/opcode select and mask match; chain and action fields in TLU (el2_dec_trigger.sv:6; el2_dec_tlu_ctl.sv:310, :416).
- DMI CDC through dmi_jtag_to_core_sync converting TCK-side enables into core-clock pulses (dmi_wrapper.v:83).

### R07 XUANTIE-RV/openc906 (tdt)
- DTM supports both a 5-wire TAP (TAP5) and a T-Head 2-wire TAP2 protocol with turnaround/parity states and TMS output enable (C906_RTL_FACTORY/gen_rtl/tdt/rtl/debug/tdt_dtm_ctrl.v:96, :237..247).
- DTM talks to the DM over APB (12-bit address) via tdt_apb_master; an APB mux also lets the system APB access the DM (tdt/rtl/top/tdt_dmi.v:166, :201).
- Instruction-injection DM: ITR register feeds instructions; REGACC FSM moves GPR/CSR data through dscratch0/1 with CSRRW (tdt_dm.v:81, :243..253, :2185..2187).
- Only cmdtype 0 is accepted; a vendor custom command block (CUSCS/CUSCMD/CUSBUF) adds commands 0x2/0x3 (tdt_dm.v:217..226, :2562).
- dmcs2 halt groups and 1..4 external halt/resume trigger pads (tdt_dm.v:74..78, :207, :351..357; tdt_define.h:16..56).
- SBA as AXI or AHB with 32/64/128-bit data and 40-bit address (tdt_dm.v:109..137, :3217, :3279; tdt_define.h:143..151).
- Trigger unit: mcontrol with chain/timing/actions plus icount, itrigger and etrigger (aq_dtu_mcontrol.v:64..81; aq_dtu_iie_trigger.v:89..153).
- Spec deviation: 2-wire TAP2 is proprietary, not IEEE 1149.7 cJTAG.

### R08 riscv-mcu/e203_hbirdv2
- Implements the obsolete Debug Spec 0.11 model: dminfo version 1, dmcontrol with debint/haltnot, 7-word debug RAM, debug ROM (rtl/e203/debug/sirv_debug_module.v:385..416).
- DTM registers IDCODE, DTM_INFO (dbusIdleCycles, sticky status) and DEBUG_ACCESS (sirv_jtag_dtm.v:84..177).
- TCK/DM crossing with sirv_gnrl_cdc_tx/rx handshakes (2 FF levels) on both sides (sirv_jtag_dtm.v:359..379; sirv_debug_module.v:290..310).
- Debug CSR block: dcsr/dpc/dscratch with halt, step, ebreakm (sirv_debug_csr.v:44..57).
- Defect: o_ndreset and o_fullreset are tied to 0, so the debugger cannot reset the system (sirv_debug_module.v:541..542).
- Defect/limit: debint/haltnot arrays padded to fixed width 2 assume HART_NUM=1 despite the parameter (sirv_debug_module.v:410..413).
- Not compatible with current OpenOCD 0.13/1.0 flows without legacy support.

### R09 SpinalHDL/SpinalHDL debug library
- DM enforces Debug Spec 1.0 at elaboration (DebugModule.scala:19, :102).
- Non-exec: DM sends DATA/EXECUTE/REG_READ/REG_WRITE operations on DebugHartBus; FSM IDLE/DECODE/READ_INT_REG/WRITE_INT_REG/WAIT_DONE/POST_EXEC/POST_EXEC_WAIT (DebugModule.scala:26, :432..579).
- Only cmdtype 0 (integer, optional FPU) decoded; progBufSize and datacount parameters; impebreak 1 (DebugModule.scala:13..14, :225, :493).
- set/clrresethaltreq and hartreset are TODO/null (DebugModule.scala:128..130).
- Optional SBA with fixed size 3 (64-bit) accesses (DebugModule.scala:236..275).
- Three transports: JTAG TAP, SWD (generic ADI SwdDp with a designer AP mapped to DMI; custom, non-ratified DTM) and a JTAG tunnel for FPGA BSCAN (DebugTransportModuleSwd.scala:8..12, :102; DebugTransportModuleJtag.scala:131..161).
- CDC by toggle handshakes (ccToggle) for both JTAG and SWD (DebugTransportModuleJtag.scala:92..100; DebugTransportModuleSwd.scala:80..88).

### R10 SpinalHDL/VexiiRiscv
- EmbeddedRiscvJtag instantiates the R09 DM with harts=1, progBufSize=2, datacount=XLEN/32 and selects one transport (TAP, tunnel or SWD) (EmbeddedJtagPlugin.scala:16, :38..63).
- Core debug: dpc, dcsr (step FSM using single fetch, stoptime/stopcount/stepie/ebreakm, cause), injector port for DM instructions (PrivilegedPlugin.scala:251..413).
- Triggers: debugTriggers slots of type 2 with execute and optional load/store, chain on all but the last slot, action breakpoint or debug (PrivilegedPlugin.scala:417..512).
- dmode, step and stepie carry TODO comments (PrivilegedPlugin.scala:335, :341, :487) -- partial implementation marked by the authors.
- FPU register access disabled in debug (withDebugFpuAccess false) (PrivilegedPlugin.scala:291).

### R11 pulp-platform/rv_tracer
- E-Trace encoder with formats 0..3 and sync subformats start/trap/context/support (include/te_pkg.sv:127..146).
- N parameter for multiple retirement ports; ingress itype/iaddr/iretire/ilastsize/cause/tval/priv plus tvec/epc support inputs (rtl/rv_tracer.sv:18..48).
- Pipeline of te_reg, te_branch_map, te_resync_counter, te_filter, te_priority and te_packet_emitter (rv_tracer.sv:414..547).
- Configuration over APB (rv_tracer.sv:50..68).
- README: delta and full address modes only; implicit exception/return, sequential jump, branch prediction and jump-target-cache modes, data trace, time and context not implemented (README.md:31..48).
- Deviation: time_i input exists but is unused in packets; trigger_i port commented out (rv_tracer.sv:40..43).

### R12 lowRISC/ibex
- dcsr with xdebugver 4, depc, dscratch0/1; debug entry on debug_req_i, single step, ebreakm or trigger; causes ebreak/trigger/haltreq/step (rtl/ibex_cs_registers.sv:217..279; rtl/ibex_pkg.sv:360..364; rtl/ibex_controller.sv:477..484).
- Controller FSM has dedicated DBG_TAKEN_IF and DBG_TAKEN_ID states (ibex_pkg.sv:272..273).
- Optional DbgTriggerEn with DbgHwBreakNum type-2 triggers, execute-address match only, action fixed to debug mode, no chain, no load/store (ibex_cs_registers.sv:1847..1863).
- DmHaltAddr/DmExceptionAddr parameters target an external exec-based DM (rtl/ibex_core.sv:54..55).

### R13 openhwfoundation/cva6
- Full Sdtrig trigger module: mcontrol6 (exec addr/data, load/store addr/data), icount, itrigger, etrigger, configurable per CVA6Cfg (core/include/triggers_pkg.sv:3..75; core/include/config_pkg.sv:128..139).
- Match types equal, NAPOT, >=, <, mask-low/high and negations (core/trigger_module.sv:87..140).
- Chain vector and action select (breakpoint exception or debug request when DebugEn) (trigger_module.sv:150, :535..552).
- etrigger saves mepc/mcause/mtval context outputs (trigger_module.sv:57..60).
- Altera virtual-JTAG DMI reuses R01 dmi_cdc with the CDC clear input tied to 0, so dmihardreset cannot clear the crossing (corev_apu/altera/src/dmi_vjtag.sv:260..264) -- possible recovery gap.
- dcsr xdebugver 4, dpc, dscratch0 in csr_regfile (core/csr_regfile.sv:531..537, :1290).

### R14 OpenXiangShan/XiangShan
- Uses rocket-chip TLDebugModule and DebugTransportModuleJTAG with separate debug and TL clocks (src/main/scala/device/RocketDebugWrapper.scala:49..85).
- SBA connection to the L2 crossbar is commented out in the wrapper (RocketDebugWrapper.scala:55..57).
- NewCSR debug: ebreak to debug per privilege mode including VS/VU, single step, trigger entry and critical-error entry through dcsr.cetrig (xiangshan/backend/fu/NewCSR/Debug.scala:46..91).
- Trigger enum lists all Sdtrig types but only MCONTROL is legal; trace actions TRACE_ON/OFF/NOTIFY are encoded but rejected (xiangshan/backend/fu/util/Trigger.scala:55..76, :132..147).
- Trace ingress pipeline compresses ROB commit blocks and adds iaddr from PC memory for an external encoder (backend/trace/Trace.scala:28..64; TraceBuffer.scala:24..62).

### R15 mfkiwl/cjtag_bridge
- Converts IEEE 1149.7 OScan1 (TCKC/TMSC) to 4-wire JTAG; requires an external tri-state driver (rtl/cjtag_bridge.vhd:4..5, :52..55).
- Online activation code detection and 3-state control FSM nTDI/TMS/TDO (cjtag_bridge.vhd:71, :103).
- TCKC and TMSC oversampled by 3-flop synchronisers; TCKC must be <= clk_i/5; 4-wire side must be synchronous to clk_i (cjtag_bridge.vhd:8..9, :122..128).
- README marks it work in progress and OScan1-only; db_* debug outputs exposed in the entity (cjtag_bridge.vhd:62..63).
- Repository is a mirror of stnolting/cjtag_bridge (header URL).

## 3. Cross-cutting observations
- DM style split: exec-based (R01/R02/R13, R03/R14, R04, R08) vs non-exec or injection (R05, R06, R07, R09/R10). Exec-based designs support CSR/FPR access through generated instructions; non-exec designs usually restrict register access (R04 GPR only, R06 GPR/CSR 32-bit, R09 integer only).
- Access Memory (cmdtype 2) found only in R05 and R06; Quick Access in none.
- Halt groups (dmcs2) only in R03 and R07; external trigger pins in R03 (DM) and R07 (pads), core-level cross-halt in R06 (MPC).
- Authentication: R03 (port to external authenticator) and R04 (example module). Life-cycle/lock: R02 (strong), R03 (externalDisable).
- Alternative transports: APB (R03), TL-UL DMI (R02), proprietary 2-wire (R07), SWD + BSCAN tunnel (R09/R10), Altera vJTAG (R13), cJTAG bridge (R15).
- Trace: concrete encoders only in R11 (E-Trace) and R04 (proprietary src/dst buffer); R03 and R14 provide interfaces/frameworks only. No Nexus, no data trace, no timestamp unit in any repo.

## 4. Gaps and limits of this pass
- Not read: R04 neorv32_cpu_control (core debug mode; scored from README), R07 core CP0 debug CSRs and trigger count define (cpu config), R03/R14 config files that set DebugModuleKey values, R06 trace port, testbench directories other than listed.
- Line numbers were taken from grep on the pinned files; a few locators point to the nearest declaration rather than the exact use.
