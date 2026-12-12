# Host software and open verification tools for RISC-V debug IP

Scope: what the open-source host software around RISC-V debug (except OpenOCD internals, which are covered elsewhere) expects from the debug hardware, and which open-source tools we can use to check a JTAG TAP + DTM + DMI + Debug Module (Debug Spec 0.13.2 / 1.0) with Sdtrig triggers before silicon. Evidence rows are in `evidence_hostsw_tools.csv` (source ids S10-S20). Every line number below refers to the commit in the table.

Collection date: 2026-12-12. All clones were shallow and sparse. Nothing was built, and the clones were deleted afterwards.

| id | Repository | URL | Commit | Licence | Date |
|---|---|---|---|---|---|
| S10 | binutils-gdb (GDB) | https://sourceware.org/git/binutils-gdb.git | 5a104fd94cb36ceafba9b47590a6070b9bf8ce98 | GPL-3.0-or-later | 2026-12-12 |
| S11 | llvm-project (LLDB) | https://github.com/llvm/llvm-project | 282cdaa778ff5d18a8e87fd41c85068e89432aed | Apache-2.0 WITH LLVM-exception | 2026-12-12 |
| S12 | probe-rs | https://github.com/probe-rs/probe-rs | 6b45aab6be9957281a9db149a96aa35a484bbf47 | MIT OR Apache-2.0 | 2026-12-12 |
| S13 | riscv-tests (debug/) | https://github.com/riscv-software-src/riscv-tests | 61d7d4863db26c864aeeb84c8381b614b762085e | BSD-3-Clause (Regents of UC) | 2026-12-12 |
| S14 | riscv-isa-sim (Spike) | https://github.com/riscv-software-src/riscv-isa-sim | 6e069e9faefe19a68502cc884e8414513fbd0a98 | BSD-3-Clause (Regents of UC) | 2026-12-12 |
| S15 | OpenOCD (drivers and manual only) | https://github.com/openocd-org/openocd | ff85231eaa1101bcb49015c86495cb5b0984f5b4 | GPL-2.0-or-later | 2026-12-12 |
| S16 | pulp-platform riscv-dbg (tb/) | https://github.com/pulp-platform/riscv-dbg | 643607e19df3435cfd77cc56143e2637f5900a6e | Solderpad Hardware License 0.51 (+ LICENSE.SiFive for parts) | 2026-12-12 |
| S17 | riscv-trace-spec (E-Trace + referenceFlow) | https://github.com/riscv-non-isa/riscv-trace-spec | cde3076c7456b443028efea451805fe818cb9485 | spec CC-BY-4.0; referenceFlow BSD-2-Clause / MIT | 2026-12-12 |
| S18 | tg-nexus-trace (N-Trace, TCI, refcode) | https://github.com/riscv-non-isa/tg-nexus-trace | 28f6ef9be6a41625f34d401695349cdb04e11e5f | docs CC-BY-4.0; refcode/c permissive ISC-style (IAR Systems) | 2026-12-12 |
| S19 | cortex-debug (VS Code) | https://github.com/Marus/cortex-debug | 7926f94cdd78b8aea6f41a7b26c738bb83649640 | MIT | 2026-12-12 |
| S20 | Zephyr (west OpenOCD runner) | https://github.com/zephyrproject-rtos/zephyr | 467e846b12e6a6c2eb9436ba5e4894ed4d5c4395 | Apache-2.0 | 2026-12-12 |

The GitHub mirror `bminor/binutils-gdb` returned "repository not found", so the sourceware repository was used.

## A. GDB

- **Target description.** Only `org.gnu.gdb.riscv.cpu` is required. It holds x0-x31 and pc, under architectural or ABI names (gdb.texinfo:51219). x16-x31 may be left out; GDB then treats the target as RV32E/"embedded" (riscv-tdep.c:361-383). XLEN is the bit size of `pc`, and every cpu register must have that size (riscv-tdep.c:376).
- **fpu** is optional. If it is present, f0-f31 are all required, fflags/frm/fcsr may be missing, and FLEN is the f-register size (riscv-tdep.c:462).
- **csr** is optional, and each CSR in it is optional on its own. A CSR that is missing is simply not shown (riscv-tdep.c:582). The fflags/frm/fcsr registers may sit in either the fpu or the csr feature (gdb.texinfo:51239).
- **virtual** is optional and holds only `priv`: one byte with the privilege level in bits [1:0]. No hardware register backs it (gdb.texinfo:51230). OpenOCD maps it to dcsr.prv, so dcsr.prv must be writable for `PrivChange` to pass.
- **vector** is optional. If present, v0-v31 must all have the same size, which sets VLEN (riscv-tdep.c:678).
- **Register numbering.** GDB uses x0-x31 = 0-31, pc = 32, f0-f31 = 33-64, CSR n = 65+n (up to 4160), priv = 4161, then v0-v31 (riscv-tdep.h:30-66). These numbers are unrelated to the DM abstract `regno` (CSR 0x0000-0x0fff, GPR 0x1000-0x101f, FPR 0x1020-0x103f). The stub translates between them, so the DM only needs the spec numbering.
- **No target description.** If the stub sends none, GDB builds a default from the ELF flags, with no CSRs (riscv-tdep.c:3976). OpenOCD always sends one, so what GDB shows depends on what OpenOCD discovers in the DM.
- **misa** is decoded for display: MXL from the top two bits plus the extension letters (riscv-tdep.c:1245).
- **Software breakpoints** are written as `ebreak` (0x00100073) or `c.ebreak` (0x9002) (riscv-tdep.c:904). With `set riscv use-compressed-breakpoints auto`, GDB picks c.ebreak when the address is only 2-byte aligned or the existing instruction is 16-bit. To decide, it first reads one opcode byte (riscv-tdep.c:850-899; the command is defined at riscv-tdep.c:4850). The hardware therefore needs byte reads, 16-bit writes (or a read-modify-write in the stub), dcsr.ebreakm/s/u, and a fence.i path so that I-caches see the patched code.
- **Hardware breakpoints and watchpoints** reach the stub as RSP Z1/Z2/Z3/Z4 packets (gdb.texinfo:44433-44480). GDB never programs triggers itself. The stub reports a hit as `watch/rwatch/awatch:addr` (gdb.texinfo:44558). The RISC-V gdbarch declares *non-steppable* watchpoints, so GDB expects to single-step over the access after a hit (riscv-tdep.c:4314). Triggers with timing=before match this; a hit after the access is still handled, but the access has already happened.

## B. LLDB

- The LLDB front page lists RISC-V among architectures still "in active development", with a link to an issue rather than a support claim (lldb/docs/index.md:84).
- LLDB's built-in fallback register lists cover AArch64, MSP430 and x86 only. For RISC-V the register list must come from the stub's `target.xml` (GDBRemoteRegisterFallback.cpp:80). The triple is taken from `<architecture>riscv:rv32|rv64</architecture>` (ProcessGDBRemote.cpp:6202).
- The ABI plugin adds x0-x31 alias names (ABISysV_riscv.cpp:899). Only c.ebreak and ebreak are accepted as trap encodings (ArchitectureRISCV.cpp:35).
- **Conclusion:** LLDB adds no hardware requirement beyond GDB. It is not a sign-off client for bare-metal RISC-V; at most, run it as a smoke test against OpenOCD.

## C. probe-rs (its own RISC-V debugger, MIT/Apache)

This is a second DM client, written independently of OpenOCD, so it is a good cross-check.

- **DTM.** dtmcs.version must be 1 (jtag_dtm.rs:249). dtmcs.idle sets the starting Run-Test/Idle count, which grows on busy (jtag_dtm.rs:247, 210). dmireset is used for recovery.
- **DM version.** Only dmstatus.version 2 (0.13) or 3 (1.0) is accepted (communication_interface.rs:168).
- **Harts.** HARTSELLEN is found by writing hartsel all-ones and reading it back (l.1027). Harts are then enumerated until `anynonexistent` is set; probe-rs trusts that bit outright only when HARTSELLEN ≤ 10 (l.1187). For 1.0 DMs it also uses `setkeepalive`, `stickyunavail` and `ackunavail`.
- **Discovery** reads progbufsize, datacount and hartinfo.nscratch. abstractauto support is detected by writing it and reading it back (l.1099-1133). impebreak is honoured. confstrptr is read when it is valid.
- **XLEN** is detected by trying a 64-bit abstract read of s0. Any abstract error means RV32 (l.886). The DM must therefore return cmderr=2 when aarsize > XLEN.
- **CSRs** use Access Register first, with a progbuf fallback only on cmderr "not supported" (l.1491).
- **Memory.** When sbversion=1, SBA is the default for every width set in sbaccess8..128. Otherwise progbuf is used if progbufsize>0, else abstract Access Memory (l.1137, enum l.4224). Block transfers use sbreadonaddr, sbreadondata and sbautoincrement, and check sbbusyerror (l.2117). Accesses wider than 32 bits are rejected on some paths.
- **Triggers.** They are enumerated by the Debug Spec 5.1 method: tselect write/readback, tinfo=1 meaning none, and tdata1.type when tinfo traps (mod.rs:402). Hardware breakpoints use only type 2 (mcontrol) or type 6 (mcontrol6), with action=1, match=0, execute=1 and m+u set (mod.rs:858). **probe-rs does not implement RISC-V data watchpoints.**
- **Run control.** Step sets dcsr.step=1, stepie=0 and stopcount=1 (mod.rs:677). The halt reason comes from dcsr.cause (mod.rs:550). Reset first tries dmcontrol.hartreset with haltreq. If hartreset does not read back as 1, it falls back to ndmreset, polls ndmresetpending (1.0), and then waits for allhavereset and allhalted (communication_interface.rs:3598).
- **Semihosting** is detected from the `slli x0,x0,0x1f; ebreak; srai x0,x0,7` sequence (mod.rs:350).
- **Probes with a RISC-V interface:** CMSIS-DAP (JTAG), J-Link, FTDI, Black Magic, CH347, XDS110, WCH-Link and **Xilinx Virtual Cable (XVC)**. ESP USB-JTAG lives in the separate `probe-rs-espressif` crate. A memory-mapped DTM also covers a RISC-V DM behind a CoreSight MEM-AP (mem_ap_dtm.rs:3, RP2350 style).
- **Not supported:** DM 0.11, sbversion 0, data watchpoints, and wide (>32-bit) accesses on some paths. probe-rs has no OpenOCD-style remote_bitbang/jtag_vpi client at this commit. Its TCP route is XVC: an FPGA prototype with an XVC server works out of the box, and a small DPI XVC server in the RTL testbench (not checked here) would let probe-rs attach to a simulation as well.

## D. riscv-tests debug suite

- **Purpose.** End-to-end Python (pexpect) tests drive GDB → OpenOCD → simulator or hardware. Passing them gives "pretty confident" coverage of the debug interface (README.md:4). The suite needs riscv gcc, gdb, spike and openocd.
- **Target description.** A target is a `targets.Target` subclass (targets.py:78) plus an OpenOCD cfg:
  - Hart fields: xlen, misa, ram, ram_size, bad_address, instruction_hardware_breakpoint_count, reset_vectors, honors_tdata1_dmode, progbufsize, support_cease.
  - Target flags: support_hasel, support_mcontrol, support_mcontrol6, support_icount, support_itrigger, support_etrigger, support_memory_sampling, test_semihosting, support_manual_hwbp, invalid_memory_returns_zero, support_unavailable_control, skip_tests.
  - Tests that do not apply can be excluded with a YAML file passed to `--exclude-tests`.
- **Test classes by group** (gdbserver.py):
  - **Registers:** InfoTest, SimpleS0/S1/T0/T1/F18/V13, CustomRegisterTest (Spike-only), SimpleNoExistTest (csr2288 must fail cleanly), Registers, WriteGprs, WriteCsrs (mscratch by name and as csr832), CheckMisa, VectorTest.
  - **Memory:** SimpleMemoryTest, MemTest8/16/32/64, MemTestReadInvalid, MemTestBlockReadInvalid, MemTestBlock0-2, RepeatReadTest, DownloadTest, DebugCompareSections. **SBA:** MemorySampleTest/Single/Mixed (they need SBA; spike32 turns them off).
  - **Run control and reset:** InstantHaltTest (after `monitor reset halt`, pc must be a reset vector and mstatus.MIE/MPRV must be 0), InstantChangePc, StepTest, JumpHbreak, DebugTurbostep, UserInterrupt, InterruptTest, DisconnectTest, EbreakTest, DebugExit, DebugFunctionCall, DebugChangeString, DebugSymbols, DebugBreakpoint, ProgramTest.
  - **Triggers:** Hwbp1, Hwbp2, TooManyHwbp (trigger exhaustion must be reported twice without corrupting state), HwbpManual, McontrolManual, Mcontrol6Manual, ProgramHwWatchpoint, ProgramSwWatchpoint, TriggerExecuteInstant, TriggerLoadAddressInstant, TriggerStoreAddressInstant, TriggerDmode, McontrolTest, Mcontrol6Test, IcountTest, ItriggerTest, EtriggerTest.
  - **Privilege and MMU:** PrivRw, PrivChange, Sv32/39/48Test, and their HW variants.
  - **Multi-hart and halt groups:** MulticoreRegTest, MulticoreRunAllHaltOne, MulticoreRtosSwitchActiveHartTest, SmpSimultaneousRunHalt (gated by `support_hasel`), StepThread2Test, FreeRtosTest. The Spike multi-hart configs exercise hasel and halt groups through the `--dm-no-hasel` and `--dm-no-halt-groups` axes.
  - **Semihosting:** Semihosting, SemihostingFileio.
  - **Unavailable harts:** UnavailableMultiTest, UnavailableRun/Cycle/HaltedTest, CeaseStepiTest. These are driven through a Spike-specific DMCUSTOM register.
  - **OpenOCD-only (openocd.py):** RegTest, StepTest, ResumeTest.
- **Progbuf and abstract axes** come from Spike options (`progbufsize`, `support_abstract_csr`, and the others listed in testlib.py:146-171). Debug Module authentication is exercised by the spike cfg (authdata challenge+1, spike-1.cfg:28).
- **Running against Spike:** `make` or `./gdbserver.py targets/RISC-V/spike32.py [TestName]`. testlib launches Spike with `--rbb-port 0`, and the cfg uses `adapter driver remote_bitbang`, IR length 5, idcode 0xdeadbeef and a RAM work area (spike-1.cfg:3).
- **Running against RTL:** the `VcsSim` class starts `simv +jtag_vpi_enable`, waits for `Listening on port N`, and exports JTAG_VPI_PORT for the OpenOCD cfg (testlib.py:247). Any Verilator binary that prints the same line can stand in, through `--sim_cmd`. For hardware, a target such as HiFive1.py points at a physical probe cfg.

## E. Simulation hooks and reference model

- **Spike as golden DM model.** debug_module_config_t (debug_module.h:14) has these knobs: progbufsize (2), datacount (2), SBA width (`--dm-sba`), auth, abstract_rti, hasel, abstract CSR access, abstract FPR access, halt groups, impebreak and abstractauto. They map to command-line options (spike.cc:80-94). Spike reports dmstatus.version=3 (1.0) and sbversion=1 (debug_module.cc:156, 184). Its cmderr behaviour is: not-supported = 2, busy = 1, halt/resume = 4 (l.845, 523, 827). Access Memory supports aamsize, aampostincrement and aamvirtual (l.1094). The TAP uses IR length 5 with IDCODE=1, DTMCS=0x10, DMI=0x11 and BYPASS=0x1f; the DMI width is abits+34 (jtag_dtm.cc:15, 156). DMI busy is modelled with `--dmi-rti` (jtag_dtm.cc:153, 201). Triggers mcontrol, mcontrol6, icount, itrigger and etrigger are modelled with chain, hit and timing (triggers.h).
- **Spike remote bitbang server** understands B/b, r, 0-7, R and Q only (remote_bitbang.cc:129-141). Keep `remote_bitbang use_remote_sleep off`.
- **OpenOCD remote_bitbang driver** (doc/openocd.texi:3068) uses ASCII characters: '0'-'7' set tck/tms/tdi, R reads tdo, r-u set trst/srst, Z/z are optional sleeps, B/b blink, O/o and c-g are for SWD, Q quits (remote_bitbang.c:161-274). It works over TCP or UNIX sockets.
- **OpenOCD jtag_vpi driver** is a TCP client (default 127.0.0.1:5555). It sends CMD_RESET, CMD_TMS_SEQ, CMD_SCAN_CHAIN, CMD_SCAN_CHAIN_FLIP_TMS and CMD_STOP_SIMU (jtag_vpi.c:33-42). Whole scans go in one packet, so it is faster than bit-bang in slow RTL simulations. `stop_sim_on_exit` ends the simulation.
- **pulp riscv-dbg tb.** `SimJTAG.sv` imports DPI-C `jtag_tick` (SimJTAG.sv:3). The `remote_bitbang/` C server opens a non-blocking TCP listen socket (remote_bitbang.c:34). `tb_top_verilator.sv/.cpp` and `veri-run-openocd.py` run Verilator, and the README describes the flow make veri-run → openocd -f cfg → gdb (README.md:30). Its `dm_compliance_test.cfg` calls `riscv test_compliance`, which is **absent from upstream OpenOCD** at ff85231e; it needs an old riscv-openocd fork.
- **Recommended open flow for our IP.** Verilator, with our TAP/DTM/DM plus a small core or hart stub, plus SimJTAG DPI (remote_bitbang). A jtag_vpi server is the alternative where speed matters. Then OpenOCD, GDB and the riscv-tests debug suite with our own target .py/.cfg. Spike runs the same suite with matching `--dm-*` options as the golden reference. Details are in the flow below.

## F. Front ends on OpenOCD + GDB

- cortex-debug (VS Code) is reported to work with RISC-V. It adds SVD peripheral views, an RTOS thread view, a memory view, Live Watch and RTT (README.md:7, 24, 27, 33). SWO/ETM decoding is Arm-only (README.md:15).
- Zephyr `west debug/debugserver/attach/rtt` only starts OpenOCD (GDB port 3333) and GDB, with an optional RTT server on 5555 (runners/openocd.py:149, 237).
- Eclipse Embedded CDT and PlatformIO follow the same pattern: launch OpenOCD, then GDB. They were not cloned, so there is no file:line evidence for them.
- **Hardware impact:** none beyond OpenOCD+GDB, except two things. Live Watch and RTT read memory while the hart runs, which needs **SBA**. RTOS awareness needs ordinary memory reads. A vendor SVD file is a documentation deliverable, not a hardware feature.

## G. Trace decoders (for the later trace IP)

- **E-Trace (riscv-trace-spec referenceFlow, Siemens, BSD-2/MIT).** The chain is patched Spike CSV → post-ISS → `encoder_input` CSV (ingress-port signals) → encoder model → `te_inst` as CSV or byte stream → decoder model (byte stream or CSV, plus the ELF) → checker against the Spike trace (README:116-128). Data trace uses `te_data`/`te_inst` suites named `dtype*`; instruction trace uses `itype*` (README:103, 141). Python reference encoder and decoder ship with the spec (decoder.adoc:4; scripts/encoder_model.py, decoder_model.py).
- **N-Trace (tg-nexus-trace refcode/c, IAR, permissive licence).** `NexRv` can dump, encode, decode and diff Nexus message files. `-conv -rtl` builds a PC file from an RTL trace file (NexRv.c:170-176). The messages handled are Ownership, DirectBranch, IndirectBranch, Error, ProgTraceSync, DirectBranchSync, IndirectBranchSync, ResourceFull, IndirectBranchHist(Sync), RepeatBranch and ProgTraceCorrelation (NexRvMsg.h:46-121).
- **Trace Control Interface (tg-nexus-trace docs).** Every component has a required control register at offset 0x000 (trTeControl, trRamControl, trPibControl, trFunnelControl). Base-address discovery is left to tool configuration (RISC-V-Trace-Control-Interface.adoc:217, 414-478). A Trace Connectors specification is in the same repo.
- **OpenOCD** at ff85231e documents no RISC-V trace commands. Trace will need its own host scripts, which read the sink through SBA, plus the reference decoders above.
- **Compatibility guidance:** keep the encoder ingress port signal-compatible with the E-Trace `encoder_input` CSV columns. Make the sink drainable over SBA. Emit either the `te_inst` byte stream or Nexus messages that NexRv accepts. Publish the trace component base addresses.

## Requirements for our debug IP

**MUST**

1. JTAG TAP with IR length 5: IDCODE=0x01, DTMCS=0x10, DMI=0x11, BYPASS=0x1f. dtmcs.version=1, with correct abits and an honest `idle` hint. The DMI DR is abits+34 bits. op=3 (busy) works and dmireset recovers from it.
2. dmstatus.version = 2 (0.13.2) or 3 (1.0). Implement `anynonexistent`/`allnonexistent` correctly (probe-rs depends on them when hartsel > 10 bits), `impebreak` as built, and `allhavereset`/`ackhavereset`.
3. Abstract Access Register for all GPRs at XLEN. cmderr=2 when aarsize > XLEN (needed for XLEN detection) and for any unsupported regno or cmdtype. cmderr=1 when busy, cmderr=4 when the hart is not halted. cmderr is sticky and write-1-to-clear.
4. CSR access either by abstract command or by a progbuf of ≥ 2 words with impebreak, or 3 without. This must cover dpc, dcsr, misa, mscratch, tselect/tdata1/tdata2/tinfo and mstatus. A missing CSR must give a clean error, not a hang.
5. dcsr fields: cause, step, stepie, stopcount, ebreakm/s/u and a writable prv (for GDB `priv`). The hart halts on `ebreak` (32-bit) and on `c.ebreak` when C is present.
6. Memory access by at least one method: SBA (sbversion=1), progbuf, or abstract Access Memory. 8/16/32-bit accesses are needed for c.ebreak insertion and MemTest8/16. Faults must report sberror or cmderr.
7. Trigger enumeration per Debug Spec 5.1: tselect readback, then tinfo (or tdata1.type=0) ends the list. At least mcontrol (type 2, 0.13.2) or mcontrol6 (type 6, 1.0) with execute match on address (action=1, m/s/u). Exhaustion must be handled cleanly (TooManyHwbp).
8. A reset path to "halt at reset vector": ndmreset and/or hartreset, plus haltreq or resethaltreq. Reset must leave mstatus.MIE=0 and MPRV=0.

**SHOULD**

1. SBA with sbaccess8/16/32 (and 64 for RV64), sbautoincrement, sbreadonaddr, sbreadondata and sbbusyerror. This enables fast download, memory sampling, Live Watch and RTT, and trace sink readout.
2. Abstract FPR access when F/D is present, and abstractauto (autoexecdata/progbuf) that reads back faithfully.
3. tdata1.dmode is implemented (TriggerDmode). Load/store address triggers fire before the access (timing=before), to match GDB's non-steppable watchpoint model. Z2/Z3/Z4 are mapped through OpenOCD.
4. hasel and hart array mask, plus halt groups (dmcs2), for SMP. ndmresetpending, setkeepalive and stickyunavail for 1.0.
5. confstrptr or a documented memory map. A vendor SVD for front ends.
6. hartinfo.nscratch ≥ 1 and dataaddr/datasize reported consistently.

**MAY**

1. Authentication (authdata). Only the Spike toy scheme is tested by the open tools.
2. icount, itrigger and etrigger (type 3/4/5). OpenOCD commands and riscv-tests exist for them.
3. Hart unavailable / cease support (riscv-tests Unavailable* tests rely on Spike DMCUSTOM).
4. A DMI-over-MEM-AP option (probe-rs mem_ap_dtm) if we ever sit behind an Arm DAP.
5. 64/128-bit SBA. Open hosts barely use it.

## Recommended pre-silicon compatibility flow

1. **Golden baseline.** Build Spike and run `riscv-tests/debug` against the Spike configuration that matches our parameters: `--dm-progsize N`, `--dm-sba W` or none, `--dm-no-abstract-fpr` and the other `--dm-*` options. Record pass, fail and not-applicable per test as the expected result.
2. **RTL harness.** Verilator top with our TAP/DTM/DMI/DM and the target hart, or a minimal hart model that implements debug mode, progbuf execution and Sdtrig. Use pulp `SimJTAG.sv` + DPI remote_bitbang server, or a jtag_vpi VPI/DPI server when simulation speed matters. Print `Listening on port N` so testlib can pick up the port.
3. **OpenOCD cfg** for the RTL: `adapter driver remote_bitbang` or `jtag_vpi`, `jtag newtap riscv cpu -irlen 5 -expected-id <our IDCODE>`, `target create ... riscv`, a work area in RAM, `gdb_report_data_abort enable` and `gdb_report_register_access_error enable`. `riscv expose_csrs` is optional.
4. **riscv-tests target file** `targets/VLSIT/<cfg>.py`. Fill in xlen, misa, ram, bad_address, reset_vectors, trigger count, progbufsize, honors_tdata1_dmode and the support_* flags. Use `--sim_cmd` to launch the Verilator binary, and an exclusion YAML for intended gaps. Run the full suite per DM parameter set and require the same results as step 1.
5. **Second client.** Run probe-rs against an FPGA build over XVC or a CMSIS-DAP/FTDI probe, or against the RTL through a DPI XVC server. This exercises the discovery paths OpenOCD does not use the same way: hartsel all-ones probe, abstractauto readback, aarsize-64 XLEN probe and hartreset readback.
6. **Unit-level DM checks** below the suite: directed and SVA tests on the DMI for cmderr codes, busy, sberror, hartsel/hasel, havereset and triggers, using Spike `debug_module.cc` behaviour as the reference for each field.
7. **Front-end smoke test:** VS Code cortex-debug or Zephyr `west debug` on the FPGA prototype to check Live Watch and RTT through SBA.
8. **Later, trace IP:** dump the ingress port as E-Trace `encoder_input` CSV and compare our encoder against the referenceFlow encoder model, then decode with the reference decoder. Or use NexRv `-conv -rtl` / `-deco` / `-diff` for N-Trace.

## Open questions

1. Target version: 0.13.2 (dmstatus.version=2, mcontrol) or 1.0 (version=3, mcontrol6)? Spike and the riscv-tests defaults lean towards 1.0. Both open hosts accept either.
2. Is SBA in scope? Without it, memory sampling, Live Watch and RTT do not work, and probe-rs and OpenOCD fall back to progbuf or abstract memory, which is slower and needs the hart halted.
3. Progbuf size and impebreak: will we match Spike's default (2 words + impebreak) so the golden configuration needs no option changes?
4. Will we implement tdata1.dmode and timing=before for load/store triggers (TriggerDmode, *Instant tests)?
5. Which RTL JTAG bridge: remote_bitbang (simple, already in riscv-dbg, SHL-0.51) or jtag_vpi (faster)? Does the licence of the reused testbench code suit our release?
6. `riscv test_compliance` is no longer in upstream OpenOCD. Should a DMI-level compliance test be written in-house (from the riscv-tests and Spike behaviour) rather than depend on an old fork?
7. LLDB is not production-ready for bare-metal RISC-V. Confirm it can be left out of the compatibility list.
8. Trace: E-Trace or N-Trace as the primary format? The answer decides which reference decoder becomes the golden checker.
