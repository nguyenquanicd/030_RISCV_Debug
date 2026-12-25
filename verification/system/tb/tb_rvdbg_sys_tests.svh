// =============================================================================
// File        : tb_rvdbg_sys_tests.svh - system testcases (included in tb_rvdbg_sys)
// Project     : VLSIT_OPEN_IP_CORE
// Author      : Nguyen Quan and Claude (user)
// Date        : 2026-12-15
// Description : Three debugger sessions against two CVA6 harts that run application code.
//               sym[] holds addresses and words of the application, written by scripts/sys_run.py;
//               the index meaning is listed at each test and in sym.txt of the run folder.
//               Register numbers: 0x1000 + x for GPR x (s2 = x18, s3 = x19, a2 = x12, a3 = x13,
//               a4 = x14, a5 = x15, s5 = x21); CSRs dcsr 0x7B0, dpc 0x7B1, tselect 0x7A0,
//               tdata1 0x7A1, tdata2 0x7A2, tinfo 0x7A4.
// =============================================================================

// Common opening: activate the DM, identify it, let both harts reach their loops.
task automatic dm_open();
  logic [31:0] v;
  dmi_wr(A_DMCTL, 32'h0000_0001);
  dmi_rd(A_DMCTL, v); chk(v[0], "dmcontrol.dmactive reads 1");
  dmi_rd(A_DMSTS, v);
  chk(v[3:0] == 4'd3, $sformatf("dmstatus.version = 3 (Debug Spec 1.0), got %0d", v[3:0]));
  chk(v[7], "dmstatus.authenticated = 1 (PARA_AUTH_EN = 0)");
  dmi_rd(A_HINFO, v);
  chk(v[11:0] == 12'h3C0 && v[16] && v[15:12] == 4'd2 && v[23:20] == 4'd0,
      $sformatf("hartinfo: dataaddr 0x3C0, dataaccess 1, datasize 2, nscratch 0 (got %h)", v));
  repeat (3000) @(posedge i_clk_cluster);
endtask

// Step over a trigger at dpc (OpenOCD sequence): disable it, single-step, check cause 4 and the new dpc,
// re-arm it with tdata2 / tdata1, clear dcsr.step. The selected hart must be halted.
task automatic step_over(input int trig, input logic [31:0] td2, input logic [31:0] td1, input logic [31:0] dpc_exp);
  logic [31:0] v, dcsr; bit ok;
  reg_wr(R_TSEL, 32'(trig));
  reg_wr(R_TD1, 32'd0);
  reg_rd(R_DCSR, dcsr);
  reg_wr(R_DCSR, dcsr | 32'h0000_0004);
  resume(hsel);
  wait_sts(32'h0000_0200, 100, ok);
  chk(ok, $sformatf("step over trigger %0d: hart halts after one step", trig));
  reg_rd(R_DCSR, v);
  chk(v[8:6] == 3'd4, $sformatf("step over trigger %0d: dcsr.cause = 4, got %0d", trig, v[8:6]));
  reg_rd(R_DPC, v);
  chk(v == dpc_exp, $sformatf("step over trigger %0d: dpc %h, expected %h", trig, v, dpc_exp));
  reg_wr(R_TSEL, 32'(trig));
  reg_wr(R_TD2, td2);
  reg_wr(R_TD1, td1);
  reg_wr(R_DCSR, dcsr & ~32'h0000_0004);
endtask

// -----------------------------------------------------------------------------
// SYS01  Halt, resume, register and memory access on a running dual-hart system
// Spec : REQ-IF-010, REQ-FUNC (halt/resume, abstract register and memory commands); TEST-005
// App  : each hart h counts in s2, stores s2 to CNT(h) every pass and polls POKE(h) = CNT(h)+4;
//        when POKE(h) is not 0 it reports POKE(h) and s3 and ends.
// Flow : open DM; haltreq hart 0; hart 1 keeps running (counter read through hart 0 advances);
//        haltreq hart 1; haltsum0; registers and memory read and written on both harts; resumereq both.
// Method: debugger checks on DMI read data + signature compare of the values written by the debugger.
// sym  : 0 loop_h0, 1 loop_end_h0, 2 loop_h1, 3 loop_end_h1, 4 CNT(0), 5 CNT(1)
// Checks: dcsr.cause 3 / prv 3 / xdebugver 4, dpc inside the loop, s2 vs memory counter, running hart
//        advances, halted hart stops, haltsum0, GPR write/read back, memory write/read back, resume
//        acknowledged, signatures POKE and s3 per hart.
// -----------------------------------------------------------------------------
task automatic sys01();
  logic [31:0] v, s2, m, c1a, c1b, dpc;
  dm_open();
  phase = "SYS01 halt";
  halt(0);
  select(1); dmi_rd(A_DMSTS, v);
  chk(v[11] && !v[9], "hart 1 still running while hart 0 is halted");
  select(0);
  reg_rd(R_DCSR, v);
  chk(v[8:6] == 3'd3, $sformatf("hart 0 dcsr.cause = 3 (haltreq), got %0d", v[8:6]));
  chk(v[1:0] == 2'd3, "hart 0 dcsr.prv = M");
  chk(v[31:28] == 4'd4, "dcsr.xdebugver = 4");
  reg_rd(R_DPC, dpc);
  chk(dpc >= sym[0] && dpc < sym[1], $sformatf("hart 0 dpc %h inside the counting loop", dpc));
  reg_rd(gpr(18), s2);
  chk(s2 != 0, "hart 0 s2 counted before the halt");
  mem_rd(sym[4], m);
  chk(m == s2 || m + 1 == s2, $sformatf("CNT(0) %0d equals s2 %0d or s2 - 1", m, s2));
  reg_rd(gpr(19), v);
  chk(v == 32'h1111, "hart 0 s3 holds the value of the application");
  // The running hart's counter, read through hart 0 (coherent cluster), advances.
  mem_rd(sym[5], c1a);
  repeat (2000) @(posedge i_clk_cluster);
  mem_rd(sym[5], c1b);
  chk(c1b > c1a, $sformatf("CNT(1) advances while hart 0 is halted (%0d -> %0d)", c1a, c1b));
  halt(1);
  dmi_rd(A_HSUM0, v);
  chk(v[1:0] == 2'b11, "haltsum0 shows both harts halted");
  select(1);
  reg_rd(R_DCSR, v);
  chk(v[8:6] == 3'd3, "hart 1 dcsr.cause = 3 (haltreq)");
  reg_rd(R_DPC, dpc);
  chk(dpc >= sym[2] && dpc < sym[3], $sformatf("hart 1 dpc %h inside the counting loop", dpc));
  mem_rd(sym[5], c1a);
  repeat (1000) @(posedge i_clk_cluster);
  mem_rd(sym[5], c1b);
  chk(c1a == c1b, "CNT(1) stops while hart 1 is halted");
  // Change one register and the poke word of each hart, read them back.
  for (int h = 0; h < 2; h++) begin
    select(h);
    reg_wr(gpr(19), 32'h5EED_0000 + 32'(h));
    reg_rd(gpr(19), v);
    chk(v == 32'h5EED_0000 + 32'(h), $sformatf("hart %0d s3 write / read back", h));
    mem_wr(sym[4 + h] + 32'd4, 32'hC0DE_0000 + 32'(h));
    mem_rd(sym[4 + h] + 32'd4, v);
    chk(v == 32'hC0DE_0000 + 32'(h), $sformatf("hart %0d POKE write / read back", h));
  end
  phase = "SYS01 resume";
  resume(0);
  resume(1);
  select(0); dmi_rd(A_DMSTS, v);
  chk(v[11] || v[10] || done[0], "hart 0 running after resume");
  wait_done(300000);
endtask

// -----------------------------------------------------------------------------
// SYS02  Software breakpoint (ebreak with dcsr.ebreakm) and single step
// Spec : REQ-IF-010 (ROM entry, exception entry), program buffer execution; TEST-005
// App  : hart 0 waits for GO0, then runs 3 passes of {bp: addi a2,a2,1; addi a3,a2,0x10; loop};
//        it reports a2, a3 and a5. Hart 1 adds 10..1 and reports 55.
// Flow : halt hart 0 in its wait loop; set dcsr.ebreakm; read the instruction at bp, write ebreak,
//        fence.i through the program buffer; release GO0; resume; halt at bp (cause 1); restore the
//        instruction, fence.i; two single steps (cause 4); write a5; clear step; run to the end.
// Method: debugger checks + signature compare (a2 = 0x103 shows the patched instruction ran once).
// sym  : 0 wait_h0, 1 wait_end_h0, 2 bp_h0, 3 instruction word at bp_h0, 4 GO0
// Checks: dpc in wait loop, ebreakm read back, original word, ebreak written, cause 1 at bp, a2 before
//        bp, cause 4 and dpc + 4 / + 8 after steps, a2 / a3 after steps, signatures of both harts.
// -----------------------------------------------------------------------------
task automatic sys02();
  logic [31:0] v, dcsr; bit ok;
  dm_open();
  halt(0);
  reg_rd(R_DPC, v);
  chk(v >= sym[0] && v < sym[1], $sformatf("hart 0 dpc %h inside the wait loop", v));
  reg_rd(R_DCSR, dcsr);
  reg_wr(R_DCSR, dcsr | 32'h0000_8000);                       // ebreakm
  reg_rd(R_DCSR, v);
  chk(v[15], "dcsr.ebreakm reads 1");
  mem_rd(sym[2], v);
  chk(v == sym[3], $sformatf("instruction at the breakpoint %h = %h", v, sym[3]));
  mem_wr(sym[2], 32'h0010_0073);                              // ebreak
  mem_rd(sym[2], v);
  chk(v == 32'h0010_0073, "ebreak written at the breakpoint");
  fence_i();
  phase = "SYS02 run to breakpoint";
  mem_wr(sym[4], 32'd1);                                      // GO0
  resume(0);
  wait_sts(32'h0000_0200, 200, ok);
  chk(ok, "hart 0 halts on the software breakpoint");
  reg_rd(R_DCSR, v);
  chk(v[8:6] == 3'd1, $sformatf("dcsr.cause = 1 (ebreak), got %0d", v[8:6]));
  reg_rd(R_DPC, v);
  chk(v == sym[2], $sformatf("dpc %h = breakpoint address", v));
  reg_rd(gpr(12), v);
  chk(v == 32'h100, "a2 = 0x100: the breakpoint instruction has not run");
  // Remove the breakpoint and step over the original instruction.
  mem_wr(sym[2], sym[3]);
  fence_i();
  reg_rd(R_DCSR, dcsr);
  reg_wr(R_DCSR, dcsr | 32'h0000_0004);                       // step
  for (int s = 1; s <= 2; s++) begin
    resume(0);
    wait_sts(32'h0000_0200, 100, ok);
    chk(ok, $sformatf("hart 0 halts after step %0d", s));
    reg_rd(R_DCSR, v);
    chk(v[8:6] == 3'd4, $sformatf("step %0d: dcsr.cause = 4 (step), got %0d", s, v[8:6]));
    reg_rd(R_DPC, v);
    chk(v == sym[2] + 32'(4 * s), $sformatf("step %0d: dpc %h = breakpoint + %0d", s, v, 4 * s));
  end
  reg_rd(gpr(12), v);
  chk(v == 32'h101, "a2 = 0x101 after the stepped instruction");
  reg_rd(gpr(13), v);
  chk(v == 32'h111, "a3 = 0x111 after the second step");
  reg_wr(gpr(15), 32'hA5A5_0001);
  reg_rd(R_DCSR, dcsr);
  reg_wr(R_DCSR, dcsr & ~32'h0000_0004);
  phase = "SYS02 run to end";
  resume(0);
  wait_done(300000);
endtask

// -----------------------------------------------------------------------------
// SYS03  Hardware triggers (Sdtrig mcontrol6) and hart-array halt
//        SYS03 arms trigger 1 as an execute breakpoint at ld_h1; SYS03W arms it as a load watchpoint on
//        WATCH (same halt point, same checks). SYS03W reproduces CPU defect BUG-014 and fails today.
//        Experiment switches (BUG-014 isolation): +NOEXEC (no trigger 0), +LDTD1=<hex> (load tdata1),
//        +NOLDSET with SYS_APP_TRIG (the application sets trigger 1 in M-mode), +H0RUN, +ARLOG.
// Spec : REQ-IF-010, DEP-002 (hart triggers), hasel / hawindow; TEST-005
// App  : hart 1 waits for GO1, then 4 passes of {call fn_h1 (s5 += 1); ld: lw a4, WATCH}; reports
//        s5 = 4 and a4. Hart 0 counts until GO0 and reports it.
// Flow : halt both harts with one haltreq (hasel, hawindow = 0b11); on hart 1 read tinfo, set trigger 0
//        execute EQ fn_h1 and trigger 1 load EQ WATCH, both dmode = 1 and action 1; release GO1; resume
//        hart 1 only: halt at fn_h1 (cause 2); step over it (disable, step, re-arm); halt at ld (cause 2,
//        load not done); remove trigger 0; step over the load; next halt at ld with s5 = 2 (removed
//        trigger silent); remove trigger 1; run both to end.
// Method: debugger checks + signature compare (s5 = 4 shows no pass was skipped or repeated).
// sym  : 0 fn_h1, 1 ld_h1, 2 WATCH, 3 GO1, 4 GO0
// Checks: haltsum0 after array halt, cause 3 on both, tinfo, tdata1/tdata2 read back, cause 2 + dpc at
//        each trigger, s5 / a4 at each halt, hart 0 stays halted, trigger removal, signatures.
// -----------------------------------------------------------------------------
task automatic sys03(input bit watch);
  logic [31:0] v, td1_1, td2_1; bit ok, hl, noexec;
  logic [31:0] ld_td1 = 32'h6800_1041;                      // +LDTD1=<hex>: load trigger tdata1 (experiments)
  void'($value$plusargs("LDTD1=%h", ld_td1));
  // Trigger 1: SYS03 = execute breakpoint at ld_h1; SYS03W = load watchpoint on WATCH (the same halt point).
  td1_1 = watch ? ld_td1 : 32'h6800_1044;
  td2_1 = watch ? sym[2] : sym[1];
  dm_open();
  dmi_wr(A_HAWSEL, 32'd0);
  dmi_wr(A_HAWIN, 32'h0000_0003);
  dmi_wr(A_DMCTL, ctl(0, 32'h8400_0000));                     // haltreq, hasel
  wait_sts(32'h0000_0200, 50, ok);
  chk(ok, "allhalted for the hart array (hasel)");
  dmi_rd(A_HSUM0, v);
  chk(v[1:0] == 2'b11, "haltsum0 shows both harts halted by one haltreq");
  dmi_wr(A_DMCTL, ctl(0, 0));
  for (int h = 0; h < 2; h++) begin
    select(h);
    reg_rd(R_DCSR, v);
    chk(v[8:6] == 3'd3, $sformatf("hart %0d dcsr.cause = 3", h));
  end
  select(1);
  reg_rd(R_TINFO, v);
  chk(v == 32'h0100_8040, $sformatf("tinfo = 0x01008040 (version 1, types 6 and 15), got %h", v));
  noexec = $test$plusargs("NOEXEC");                         // experiment: load trigger only
  if (!noexec) begin
  reg_wr(R_TSEL, 32'd0);
  reg_wr(R_TD2, sym[0]);
  reg_wr(R_TD1, 32'h6800_1044);                               // mcontrol6, dmode, action 1, m, execute
  reg_rd(R_TD1, v);
  chk(v[31:27] == 5'b01101 && v[15:0] == 16'h1044, $sformatf("trigger 0 tdata1 read back %h", v));
  reg_rd(R_TD2, v);
  chk(v == sym[0], "trigger 0 tdata2 read back");
  end
  if (!$test$plusargs("NOLDSET")) begin                        // experiment: the application sets trigger 1
  reg_wr(R_TSEL, 32'd1);
  reg_wr(R_TD2, td2_1);
  reg_wr(R_TD1, td1_1);                                       // mcontrol6, dmode, action 1, m, execute / load
  reg_rd(R_TD1, v);
  chk(v[31:27] == td1_1[31:27] && v[15:0] == td1_1[15:0], $sformatf("trigger 1 tdata1 read back %h", v));
  end
  mem_wr(sym[3], 32'd1);                                      // GO1
  if ($test$plusargs("H0RUN")) begin                          // experiment: hart 0 not parked in the ROM
    select(0); mem_wr(sym[4], 32'd1); resume(0); select(1);
  end
  if (!noexec) begin
  phase = "SYS03 execute trigger";
  resume(1);
  wait_sts(32'h0000_0200, 200, ok);
  chk(ok, "hart 1 halts on the execute trigger");
  reg_rd(R_DCSR, v);
  chk(v[8:6] == 3'd2, $sformatf("execute trigger: dcsr.cause = 2, got %0d", v[8:6]));
  reg_rd(R_DPC, v);
  chk(v == sym[0], $sformatf("execute trigger: dpc %h = fn_h1", v));
  reg_rd(gpr(21), v);
  chk(v == 0, "execute trigger: s5 = 0, the matched instruction has not run");
  is_halted(0, hl);
  chk(hl, "hart 0 stays halted while hart 1 runs");
  // Step over the execute trigger as OpenOCD does: an action-1 trigger fires again when the hart
  // re-executes the instruction at dpc, so disable it, single-step, re-arm it.
  select(1);
  phase = "SYS03 step over execute trigger";
  step_over(0, sym[0], 32'h6800_1044, sym[0] + 32'd4);
  reg_rd(gpr(21), v);
  chk(v == 1, "after the step over fn_h1: s5 = 1, the call body ran once");
  end
  phase = "SYS03 load trigger";
  resume(1);
  wait_sts(32'h0000_0200, 200, ok);
  chk(ok, "hart 1 halts on the load trigger");
  reg_rd(R_DCSR, v);
  chk(v[8:6] == 3'd2, $sformatf("load trigger: dcsr.cause = 2, got %0d", v[8:6]));
  reg_rd(R_DPC, v);
  chk(v == sym[1], $sformatf("load trigger: dpc %h = the load", v));
  reg_rd(gpr(21), v);
  chk(v == 1, "load trigger: s5 = 1, the call ran once");
  reg_rd(gpr(14), v);
  chk(v == 0, "load trigger: a4 = 0, the load has not been performed");
  reg_wr(R_TSEL, 32'd0);
  reg_wr(R_TD1, 32'd0);                                       // remove trigger 0
  reg_rd(R_TD1, v);
  chk(v[15:0] == 16'h0, $sformatf("trigger 0 removed, tdata1 %h", v));
  phase = "SYS03 step over load trigger";
  step_over(1, td2_1, td1_1, sym[1] + 32'd4);
  reg_rd(gpr(14), v);
  chk(v == 32'h5A5A, "after the step over the load: a4 = 0x5A5A");
  phase = "SYS03 load trigger again";
  resume(1);
  wait_sts(32'h0000_0200, 200, ok);
  chk(ok, "hart 1 halts on the load trigger again");
  reg_rd(R_DPC, v);
  chk(v == sym[1], "second load hit: dpc = the load");
  reg_rd(gpr(21), v);
  chk(v == 2, "second load hit: s5 = 2, the removed execute trigger did not fire");
  reg_wr(R_TSEL, 32'd1);
  reg_wr(R_TD1, 32'd0);                                       // remove trigger 1
  phase = "SYS03 run to end";
  resume(1);
  select(0);
  mem_wr(sym[4], 32'd1);                                      // GO0
  resume(0);
  wait_done(300000);
  select(1); dmi_rd(A_DMSTS, v);
  chk(v[11] && !v[9], "hart 1 runs to the end without another halt");
endtask

// -----------------------------------------------------------------------------
// SYS04  Load-address trigger with action 0, armed by the application (CPU defect BUG-014)
// App  : hart 1 takes a breakpoint exception on a watched load in every scoreboard entry and while the
//        response of an older missing load sweeps over the trigger; hart 0 does the same on a device
//        address, where any read that reaches the bus is a testbench error.
// Checks: trap count, mcause, mepc, mtval, destination unchanged, older load value; the debugger halts
//        and resumes both harts once during the run.
// -----------------------------------------------------------------------------
task automatic sys04();
  dm_open();
  for (int h = 0; h < 2; h++) begin halt(h); resume(h); end
  phase = "SYS04 run to end";
  wait_done(200000);
endtask
