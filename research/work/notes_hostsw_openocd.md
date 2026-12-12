# OpenOCD host-software requirements for a RISC-V debug IP (DTM + DMI + DM + Sdext + Sdtrig)

| Item | S01 (fork) | S02 (upstream) |
|---|---|---|
| Repository | https://github.com/riscv-collab/riscv-openocd, branch `riscv` | https://github.com/openocd-org/openocd, branch `master` |
| Commit (HEAD) | `10b7a647da03cb64fd25db76261712c388ad6468` (commit date 2026-07-17) | `ff85231eaa1101bcb49015c86495cb5b0984f5b4` (commit date 2026-12-11) |
| Licence | GPL-2.0-or-later | GPL-2.0-or-later |
| Clone date | 2026-12-12 (shallow, blobless) | 2026-12-12 (shallow, blobless) |

Evidence rows: `evidence_hostsw_openocd.csv` (same folder). Locators use `riscv-openocd@10b7a64:` and `openocd@ff85231:`. No build was run; the clones were deleted after reading.

**Main point about the two trees.** The fork is archived. Its README says RISC-V support was merged upstream and that development continues in mainline OpenOCD (`riscv-openocd@10b7a64:README.md:1`). Upstream is five months newer and is a superset of the fork's RISC-V code. **Upstream is the compatibility target.** The fork matters only for users who still run old fork builds. Each section lists the differences between the trees.

---

## 1. DTM (JTAG TAP)

- **IR codes:** fixed constants: IDCODE `0x01`, dtmcs `0x10`, dmi `0x11` (`riscv.c:44-56` upstream, `riscv.c:42-55` fork). The code never sends BYPASS itself; the JTAG core puts other TAPs in BYPASS with all-ones. The legacy 0.11 driver is the only code that selects IDCODE.
- **IR length:** taken from `jtag newtap -irlen` (`riscv.c:764`). The opcode is zero-extended to that width. Every bundled RISC-V cfg uses `-irlen 5`. `riscv set_ir idcode|dtmcs|dmi <value>` can override the codes, for example for FPGA BSCAN user IRs.
- **dtmcs access:** every access is an IR=dtmcs scan, a 32-bit DR scan, then IR=dmi again (`riscv.c:424`). If dtmcs reads as 0, OpenOCD reports no connectivity.
- **dtmcs fields:**
  - `version`: 0 selects the legacy 0.11 backend. 1 selects the 0.13/1.0 backend. Any other value is an error.
  - `abits`: must be between 1 and 32. Values below 7 only produce a warning.
  - `idle`: **read but never used**.
  - `dmistat`: never read.
  - `dtmhardreset`: never written.
  - `dmireset`: written after every busy response.
- **DMI scans:** abits+34 bits. A result is returned in the following scan. Every batch ends with a NOP. OpenOCD learns the number of Run-Test/Idle cycles after each scan, starting at 0. On `op=3` (busy) it writes dmireset, raises the delay by delay/10+1 and replays from the first busy scan. There are four delay classes: base, abstract command, sysbus read and sysbus write. A command fails if busy persists longer than `set_command_timeout_sec` (default 5 s).
- **op=2 (failed):** checked only in the progbuf memory-read pipeline. Plain `dmi_read`/`dmi_write` ignore it.
- **Hardware conclusion:**
  - Implement IR=5 (any width works if the cfg matches), the standard codes, dtmcs.version=1 and abits≥7.
  - Make `dmireset` clear the sticky busy state.
  - Keep `op` sticky busy until dmireset.
  - Do not rely on `dtmcs.idle` to protect slow DM accesses. Return `op=3` instead, because OpenOCD adapts to it.
  - Avoid `op=2` in normal operation.

**Fork vs upstream:** the DTM handling is identical.

## 2. DM discovery and examine sequence (upstream `riscv-013.c:2034-2240`)

1. Read dtmcs and check version and abits.
2. **DM chain:** start at DMI 0 and follow `nextdm` until the configured `-dbgbase` is reached. `nextdm=0` ends the chain; the limit is 100 DMs. Upstream first writes `dmactive=1` to each intermediate DM (`activate_dm`, `:528`). The fork does not.
3. **Reset the DM (once per DM):** read dmcontrol. If dmactive=1, write 0 (keeping hartsel) and poll until it reads 0. Then write dmactive=1 and poll until it reads 1.
4. **Probe hartsel width:** write hartsello/hi all-ones with hasel=1 and dmactive=1, then read back. The read-back gives the hartsel width and `hasel_supported`.
5. **Enumerate harts:** select index 0,1,2,… and read dmstatus until `anynonexistent=1`. A dmstatus.version other than 2 or 3 is fatal, and so is `authenticated=0`. Write `ackhavereset` for any hart that shows havereset. Zero harts is fatal.
6. **Per-hart reads:** dmstatus (version must be 2 or 3), hartinfo, then a check of `authenticated`, then sbcs, then abstractcs (datacount, progbufsize). `impebreak` comes from dmstatus.
7. If `progbufsize+impebreak<2`, warn that fences cannot run.
8. Get the hart state. If the hart is unavailable, examine fails (upstream).
9. If the hart is running, halt it with haltreq (failure is fatal).
10. Examine registers: XLEN probe, misa, vlenb, mtopi.
11. Write dcsr config.
12. Resume the hart if it was running.
13. Program halt/resume groups if configured.

Other discovery facts:
- **Authentication:** `riscv authdata_read/write`. OpenOCD waits for `authbusy=0` before and after a write. If authentication succeeds it re-examines every hart of the DM. The code accepts index 0 only.
- **Never accessed:** confstrptr, haltsum0-3, `custom`, `keepalive`, `ndmresetpending`, `stickyunavail`.
- **cmderr handling:** OpenOCD reads abstractcs after each command. If busy, it polls until clear and grows the abstract delay. It clears cmderr by writing all-ones (W1C). `cmderr=2` is cached per 32-bit command word, and that command is not tried again in the session.
- **Minimums:**
  - None are enforced at examine.
  - Abstract Access Register for GPRs is required in practice; see §3.
  - Progbuf memory access needs `progbufsize+impebreak ≥ 3`.
  - Fences need ≥2.
  - Abstract register access needs datacount ≥1 (RV32) or ≥2 (RV64).
  - Abstract memory access needs datacount ≥2 (RV32) or ≥4 (RV64), because arg1 sits at data1 or data2-3.

**Fork vs upstream:**
- The fork does not activate intermediate DMs.
- The fork caps harts at 2^20.
- The fork has no "unavailable at examine" branch.
- The fork has no explicit group configuration (see §6).

## 3. Register access paths

- **Access Register (cmdtype 0) encoding:**
  - regno: GPR `0x1000+n`, FPR `0x1020+n`, CSR `0x000-0xFFF`, custom `0xC000+n`.
  - aarsize: 2 or 3 only. 128-bit is never generated.
  - transfer=1 for data moves. transfer=0 with postexec=1 runs the progbuf; that command always uses aarsize=2 and regno=0x1000, even on RV64.
- **XLEN detection:** read s0 with aarsize=3. Success means RV64; any cmderr means RV32. **An RV32 DM must return cmderr for aarsize=3**, preferably 2 (not supported).
- **Fallback:**
  - With the hart halted: abstract first, then the program buffer (`csrr s0`, `fmv.x.*`, or `fsd` plus scratch for RV32+D).
  - With the hart running: abstract only.
  - The progbuf path always moves the value through s0 using abstract GPR access, so **abstract GPR access is mandatory**.
  - mstatus.FS/VS is set temporarily for FPR/vector access.
- **CSR existence:** inferred from misa and XLEN, not probed. Exceptions are vlenb, mtopi and mtopei, which are probed by attempting a read.
- **misa:** reading misa is mandatory. With upstream `-detect-misa` on (the default), OpenOCD writes all-ones to misa[24:0] (GENMASK(24,0), checked 2026-12-12), reads back and restores. The read-back value becomes the extension list.
- **Quick Access:** never used.
- **Program buffer use:**
  - Writable progbuf is probed with `auipc`/`sw`.
  - hartinfo.dataaccess makes data registers usable as scratch.
  - Progbuf contents are cached by OpenOCD.
  - An exception in the progbuf must give `cmderr=3`.

**Fork vs upstream:** the encoding is the same. MISA extension detection is upstream-only.

## 4. Memory access

- **Method order:** default `progbuf → sysbus → abstract`. Upstream command: `riscv mem_access`; `set_mem_access` remains as a deprecated alias. In the fork the command is `set_mem_access`.
  - A *skipped* method falls through to the next one.
  - A *failed* method aborts the access. Examples: a bus fault inside a progbuf load, or a DM access error.
- **progbuf:**
  - Needs ≥3 words (progbufsize+impebreak) and a halted hart.
  - Sizes up to XLEN and at most 8 bytes.
  - Pipeline: `load/store s1,0(s0); addi s0,s0,size; ebreak`, with **abstractauto.autoexecdata[0]=1**, so each read or write of data0 runs one step. OpenOCD never reads abstractauto back.
  - Busy (`cmderr=1`) is recovered by learning a delay and restarting.
  - Upstream also sets `dcsr.mprven` (and mstatus.MPP/MPV for virtual accesses).
- **sysbus:**
  - Physical/M-mode accesses only.
  - Sizes come from `sbaccess*`; addresses must be below 2^sbasize; 64-bit is the maximum.
  - sbversion must be 0 or 1; upstream rejects values above 1.
  - v1 reads use sbreadonaddr, sbautoincrement and sbreadondata.
  - OpenOCD waits for `sbbusy=0` before touching sbcs. `sbbusyerror` and `sberror` are W1C.
  - After sbbusyerror or DMI busy, OpenOCD re-reads sbaddress to resume, so autoincrement must be exact.
  - SBA is the only way to access memory while the hart runs, and the only source for `memory_sample` (which also needs sbversion 1 and sbasize ≤ 64).
- **abstract (cmdtype 2):**
  - aamsize 8 to 64 bits.
  - aampostincrement is tried first and cached as unsupported on cmderr=2.
  - aamvirtual is set only for virtual accesses.
  - Address goes in arg1 (data1 or data2-3).
- **Fences:** autofence (default on) runs `fence.i` and `fence rw,rw` through progbuf before step/resume and around progbuf memory accesses. Exceptions are tolerated. Upstream adds optional `cbo.flush` before SBA writes (`-sba-flush-cache`, default off).
- **Virtual addresses:** default `virt2phys_mode sw`, in which OpenOCD walks page tables with physical reads. Mode `hw` uses mprven or aamvirtual.

**Fork vs upstream:**
- The fork has no sbversion>1 rejection.
- The fork sets mprven only in hw translation mode.
- The fork has no cbo.flush option.

## 5. Run control

- **Halt:**
  1. Write haltreq=1 (single hart, or hasel for several).
  2. Poll dmstatus **at most 256 times**, with no time base, until anyrunning=0.
  3. Clear haltreq.
- **Resume/step:**
  1. Write resumereq=1.
  2. Poll up to 256 times with a 10 µs sleep each, waiting for `allresumeack`; a step also waits for `allhalted`.
  3. Clear resumereq.
  4. If `allunavail` is seen during the poll, the command fails.
- **dcsr (read-modify-write before every resume/step and at examine):**
  - Written: `step`, `ebreakm/s/u/vs/vu` (default 1) and upstream `cetrig`.
  - Never written: `stepie`, `stopcount`, `stoptime`, `nmip`. Their reset values apply, so make stepie reset to 0.
  - `prv`/`v` are exposed as the virtual `priv` register.
  - `cause` is decoded as 1 ebreak, 2 trigger, 3 haltreq, 4 step, 5 resethaltreq, 6 group, plus 7 with extcause 0 (critical error, upstream only).
- **Single step:** `dcsr.step` with resumereq. Software breakpoints at the PC are removed and watchpoints disabled during the step. `riscv set_maskisr steponly` masks mstatus.xIE.
- **Reset (no user script):**
  1. One dmcontrol write: `ndmreset=1`, `haltreq=reset_halt`, `dmactive=1`.
  2. Deassert: `ndmreset=0` with haltreq kept.
  3. Poll dmstatus until **allhavereset=1** (upstream).
  4. Write `ackhavereset=1` with haltreq=0.

  The following are **never used**: `hartreset`, `setresethaltreq/clrresethaltreq/hasresethaltreq`, `setkeepalive/clrkeepalive`.
- **Unexpected reset:** anyhavereset during poll is reported and acknowledged, and a halt is re-requested if the hart was halted. `tick()` then halts the hart briefly to rewrite dcsr.
- **Software breakpoints:** ebreak or c.ebreak written to memory. They rely on ebreakm/s/u=1 and on memory writes followed by fence.i.
- **Semihosting:** detects the `slli x0,x0,0x1f` / `ebreak` / `srai x0,x0,7` sequence around the stop PC.

**Fork vs upstream:**
- The fork's reset deassert also completes when the hart merely becomes available, without havereset.
- The fork has no cetrig and no extcause decode.
- Both trees provide the `-ebreak` configure option; `set_ebreakm/s/u` are deprecated in both.

## 6. Multi-hart / SMP

- **Configuration:** one `riscv` target per hart (`-coreid`), joined with `target smp`. `-rtos hwthread` is generic OpenOCD.
- **Simultaneous halt/resume:** if `hasel` reads back 1 and several harts of one DM are prepped, OpenOCD writes hasel=1, hartsel=0 and the `hawindowsel/hawindow` bitmap, then sends one haltreq or resumereq. Otherwise it handles harts one by one, in the order set by `riscv resume_order`.
- **Groups (upstream):** dmcs2 is programmed only when the user gives `-halt-group N` / `-resume-group N`. The write uses hgwrite=1, hgselect=0 and grouptype, then a read-back; a mismatch is an error. hgselect=1, dmexttrigger and external triggers are never used. Harts that halted with cause=6 are re-polled, then the rest are halted by haltreq.
- **Groups (fork):** the fork **automatically** puts SMP harts into halt group = smp index and only logs an info message if that fails.
- **Hardware conclusion:** halt groups and hart arrays are optional (MAY). They reduce skid but are not required for SMP debug.

## 7. Triggers (Sdtrig)

- **Enumeration** (lazy, with the hart halted):
  1. Read tselect. If the read fails, the hart is treated as having no triggers.
  2. For t=0..31, write tselect=t and read it back. A mismatch ends enumeration.
  3. For each trigger, read tinfo. tinfo=0 or tinfo bit 0 set ends enumeration. If tinfo cannot be read, OpenOCD uses `1<<tdata1.type`, and type 0 ends enumeration.
  4. Read `tinfo.version` once.
  5. Triggers left with dmode=1 from an earlier session are cleared to tdata1=0.
  6. At most 32 triggers are used.
- **Programming** (write-then-verify):
  1. Write tselect, tdata1=0, tdata2, then tdata1.
  2. Read tdata1 and tdata2 back.
  3. Any mismatch, other than maskmax and the S/U/VS/VU bits of absent modes, rejects that trigger and OpenOCD tries the next one.
  4. tdata3, textra, tcontrol and the context registers are never written.
- **Type order:** legacy type 1, then **mcontrol (type 2)**, then **mcontrol6 (type 6)**.
- **Fields written:** type, dmode=1, action=1, m=1, s/u (plus vs/vu for type 6) per misa, execute/load/store, size=any (0), match, chain. `timing`, `select` and `hit` are left 0.
- **GDB use:**
  - Z1 (hbreak): one execute trigger with match=0 (equal).
  - Z2/3/4 watchpoints: NAPOT (match=1, checked against maskmax), then a chained GE+LT pair, then LT+GE, then a single equality trigger with a warning. `riscv set_enable_trigger_feature` can disable eq, napot or ge_lt.
- **After a trigger halt:** OpenOCD scans the hit bits (mcontrol `hit`, mcontrol6 `hit0/hit1`, icount/itrigger/etrigger `hit`) and clears the one that is set. Only one hit is assumed. Without hit bits it guesses from dpc.
- **icount, itrigger, etrigger:** used only through the `riscv icount|itrigger|etrigger set` commands. Stepping never uses icount.
- **`riscv reserve_trigger`** excludes trigger indices from OpenOCD's use.
- **Hardware conclusion:**
  - Implement tselect WARL and tdata1/tdata2 that read back exactly what was accepted.
  - Implement full-width tdata2.
  - Implement type-2 or type-6 execute/equal matching with dmode/action=1.
  - Recommended: a hit bit, ≥2 chainable triggers for range watchpoints, and NAPOT support with an honest maskmax.

**Fork vs upstream:** the logic is identical apart from line numbers.

## 8. Other commands relevant to hardware

| Command | Behaviour and hardware relevance |
|---|---|
| `expose_csrs`, `expose_custom`, `hide_csrs` | Control GDB visibility only. Custom registers use abstract regno 0xC000+n. |
| `set_command_timeout_sec` | Default 5 s. Raise it for RTL simulation. |
| `use_bscan_tunnel` / `set_bscan_tunnel_ir` | SiFive-style FPGA tunnel. USER4 defaults to 0x23<<(irlen-6). DR = 1 select bit, 7-bit width, width+1 data bits, 3 trailing zeros. |
| `set_ir` | Overrides the IR codes. |
| `dmi_read/dmi_write`, `dm_read/dm_write` | Raw register access. |
| `info` | Reports abits, progbufsize, sbversion, sbasize, sbaccess*, authenticated, and read/write-while-running. |
| `virt2phys_mode` | Values sw, hw or off. `set_enable_virtual` and `set_enable_virt2phys` are deprecated wrappers. |
| `set_maskisr` | Masks interrupts around steps. |
| `autofence` | Toggles automatic fences. |
| `exec_progbuf` | Runs up to 16 user instructions on a halted hart. |
| `memory_sample` / `dump_sample_buf` | SBA-based sampling while the hart runs. |
| `profile` | Generic halt / read-PC / resume loop. There is no non-intrusive PC sampling hook. |
| `reset_delays` | Testing only. |
| `smp`, `smp_gdb` | SMP display and control. |

## 9. Debug spec versions

- **dtmcs.version:**
  - 0 → `riscv-011.c` (0.11, debug RAM). Do not implement this version.
  - 1 → `riscv-013.c`, which covers 0.13.x and 1.0.
- **dmstatus.version:** 2 and 3 are both accepted, so **1.0 DMs are supported upstream and in the fork**, even though the manual still says "primarily 0.13".
- **1.0 features used upstream:** `dcsr.cetrig` and extcause (Smdbltrp), mcontrol6, tinfo.version, `allresumeack`/`anyunavail` semantics, and halt/resume groups.
- **Known limitations and TODOs relevant to hardware:**
  - DMI failures while dmactive=0 are treated as errors (debug-spec issue 1021 is referenced).
  - When hasel=1, hartsel=0 is also part of the selected set (issue 748).
  - Only one trigger hit is handled.
  - dcsr writes are not read back.
  - The manual says `-cetrig` defaults to on, but the code zero-fills the config, so it is effectively off.
  - Abstract memory access at 128 bits is not implemented.
  - Addresses are 64 bits at most.
  - progbuf exec failures during a step return OK after attempting a halt (a TODO).

## 10. Transports

- **JTAG only.** The riscv target drives `target->tap` directly or through a BSCAN tunnel. There is no SWD and no other DMI transport. `esp_usb_jtag` is just a USB JTAG probe.
- **cJTAG (IEEE 1149.7):**
  - Only the `ftdi` driver supports it (`ftdi oscan1_mode on`, `ftdi jscan3_mode on`, build option `--enable-ftdi-cjtag`, TMSC_EN signal, Olimex ARM-JTAG-SWD-style adapters). Example cfgs: Olimex `*-cjtag.cfg`. The fork also has `sifive-e31arty-cjtag.cfg`.
  - Upstream also adds a generic cJTAG scan-format API in the JTAG core (JSCAN0/3, OSCAN1/2, escape sequences), but no driver implements it yet.
  - The CKLink driver uses a vendor 2-wire mode toggle.
- **RTL simulation:**
  - `remote_bitbang`: TCP or UNIX socket, one character per pin state, plus reset, blink and sleep commands.
  - `jtag_vpi`: TCP with CMD_SCAN_CHAIN.
  - `vdebug`: Cadence.

  All of these carry plain JTAG, so the TAP and DTM RTL can be tested unchanged with stock OpenOCD.

---

## Hardware compatibility checklist

### MUST (stock upstream OpenOCD fails or misbehaves without it)
1. JTAG TAP with IR codes 0x10 (dtmcs) and 0x11 (dmi), and an IR length declared in the cfg (5 recommended). IDCODE at 0x01 is recommended.
2. dtmcs: version=1, abits in 7..32, non-zero read value, `dmireset` clears sticky busy.
3. dmi: abits+34-bit DR with the standard op/data/address layout. Busy is reported as `op=3` and stays sticky until dmireset. Results are returned on the next scan.
4. DM at DMI base 0 (or the cfg sets `-dbgbase`). `nextdm` is valid (0 terminates). The DM answers DMI accesses normally while `dmactive=0`.
5. dmcontrol.dmactive reads back 0 and 1 faithfully. hartsel bits are WARL, and unimplemented bits read 0.
6. dmstatus: version 2 or 3; authenticated=1, or a working authdata handshake; correct anynonexistent for unimplemented indices; exactly one of running/halted/unavailable per existing hart; allresumeack; anyhavereset/allhavereset with a working ackhavereset; impebreak.
7. haltreq halts within about 256 dmstatus reads. resumereq + resumeack completes within 256 polls of about 10 µs each.
8. Reset: `ndmreset` resets the harts and sets **havereset**. haltreq held across reset gives a halt-on-reset.
9. Abstract Access Register: transfer for GPRs (regno 0x1000-0x101F) at XLEN. An RV32 DM must return cmderr on aarsize=3. postexec with transfer=0 and aarsize=2 must run the progbuf on any XLEN.
10. abstractcs: busy, cmderr with W1C semantics and the correct codes (1 busy, 2 not supported, 3 exception), datacount ≥1 (RV32) or ≥2 (RV64).
11. Access to CSRs dcsr, dpc, misa, tselect/tdata1/tdata2 (abstract or progbuf). misa readable; dcsr writable (step, ebreakm/s/u); dcsr.cause correct.
12. Some memory path: progbuf ≥3 words (including impebreak) with abstractauto.autoexecdata, **or** SBA v1 with sbaccess for the sizes GDB uses, **or** abstract Access Memory with datacount ≥2/4. Without one of these, software breakpoints and GDB memory access fail.
13. Triggers, if implemented: tselect WARL with read-back, and tdata1/tdata2 that read back exactly the accepted configuration. tdata1 must be writable to 0. Type 2 or 6 must support execute/equal with dmode=1 and action=1.

### SHOULD (works, but degraded, slower or missing a feature)
- progbufsize+impebreak ≥2, so fence/fence.i can run; recommended progbuf ≥2 words plus impebreak=1 to get progbuf memory access.
- SBA v1 with sbautoincrement, sbreadonaddr/sbreadondata, exact sbaddress after errors, sbbusyerror/sberror: memory access while running, memory_sample, faster bulk access.
- Abstract access to all CSRs and FPRs, which avoids progbuf fallback and works while running.
- `cmderr=3` on progbuf exceptions (needed to tolerate missing fence.i).
- Trigger hit bits. ≥2 chainable triggers for range watchpoints. NAPOT with an honest maskmax. tinfo with the version field.
- dcsr.stepie reset value 0. Correct dcsr.mprven if hardware translation is wanted.
- WARL-safe writable misa (upstream writes all extension bits and restores them).
- Low DMI/abstract latency; OpenOCD adapts, but every busy costs a replay.

### MAY (used if present)
- hasel + hawindowsel/hawindow, for simultaneous SMP halt/resume.
- dmcs2 halt/resume groups (hgselect=0 only, used only when the cfg asks).
- Abstract Access Memory (aampostincrement, aamvirtual), hartinfo.dataaccess, authentication, multiple DMs via nextdm, BSCAN tunnel, cJTAG OScan1 (ftdi only), custom registers (regno 0xC000+), icount/itrigger/etrigger (manual commands only), mcontrol6/tinfo v1 hit semantics, dcsr.cetrig/extcause.

### NOT-USED (spec features OpenOCD never touches)
- dtmcs.idle (read, ignored), dtmcs.dmistat, dtmcs.dtmhardreset.
- Quick Access, aarsize=4 (128-bit), aamsize=4.
- hartreset, setresethaltreq/clrresethaltreq/hasresethaltreq, setkeepalive/clrkeepalive.
- confstrptr0-3, haltsum0-3, custom DM registers, ndmresetpending, stickyunavail.
- dmcs2 hgselect=1 / dmexttrigger.
- dcsr stepie, stopcount, stoptime and nmip writes.
- tdata3/textra, tcontrol, mcontext/scontext/hcontext, trigger actions other than 1, mcontrol timing/select.
- The 0.11 debug-RAM model.

## Open questions and uncertainties

1. **abstractauto without autoexecdata.** OpenOCD writes `abstractauto.autoexecdata=1` but never reads it back. It is not verified whether the progbuf memory pipeline detects a DM that ignores autoexecdata or silently returns stale data. Treat autoexecdata[0] as required whenever progbuf ≥3.
2. **`op=2` (failed) handling** is only partial: it is checked only in the progbuf read batch. Other paths can return garbage silently. This is inferred from grep, not exercised.
3. **`-cetrig` default:** the manual says on, but the code default is off (calloc). Writing it is harmless if the bit is WARL 0.
4. **hasel with hartsel=0:** with hasel=1 OpenOCD writes hartsel=0, so hart 0 is always in the selected set (TODO issue 748). The DM must treat hartsel plus the hawindow mask as a union, as the spec requires. If hart 0 is not prepped this may halt or resume it unintentionally (unverified).
5. **Halt latency limit:** the 256-iteration polls for halt and resume have no time base, so the real limit depends on TCK frequency and adapter latency. Measure the limit in simulation with remote_bitbang.
6. **Reset differences:** the fork and upstream differ in reset completion (allhavereset vs available). Designing havereset correctly satisfies both.
7. **Untested code paths:** no OpenOCD build or run was done. Every statement comes from reading the source at the stated commits.
8. **Supported transports are JTAG only.** Upstream's generic cJTAG core API has no implementing driver yet. Only `ftdi oscan1_mode` is practical for 2-wire debug.
