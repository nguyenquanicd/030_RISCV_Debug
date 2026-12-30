// -----------------------------------------------------------------------------------------------
// Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system, verification
// Author  : Nguyen Quan and Claude (user)
// File    : tb_rvdbg_tests.svh (included in tb_rvdbg_top)
// Purpose : Integrated testcases. Every testcase header gives the software flow, the method and
//           the checks; every expected value comes from the TOP or module specification (REF-001
//           for the debug registers). A testcase that does not apply to the configuration prints
//           SKIP with the reason.
// -----------------------------------------------------------------------------------------------

  // Debug ROM of section 9 (DEC-024), PARA_HARTID_BASE = 0.
  logic [31:0] rom_exp [32] = '{
    32'h7B341073, 32'h0180006F, 32'hF14024F3, 32'h00048493, 32'h01F4F493, 32'h10902623,
    32'h0080006F, 32'h7B249073, 32'h0FF0000F, 32'hF14024F3, 32'h00048493, 32'h01F4F493,
    32'h10902023, 32'h4004C403, 32'hFE040EE3, 32'h00147413, 32'h00041A63, 32'h10902423,
    32'h7B302473, 32'h7B2024F3, 32'h7B200073, 32'h10902223, 32'h7B302473, 32'h7B2024F3,
    32'h30000067, 32'h00100073, 32'h00100073, 32'h00100073, 32'h00100073, 32'h00100073,
    32'h00100073, 32'h00100073};

  int trig_out_pulses [ETW];
  initial for (int k = 0; k < ETW; k++) trig_out_pulses[k] = 0;
  always @(posedge clk_dm) for (int k = 0; k < ETW; k++) if (trig_out[k]) trig_out_pulses[k]++;

  // Access Memory command word (REF-001 3.7.1.3): cmdtype 2, aamvirtual, aamsize, aampostincrement,
  // write; target-specific and the low bits 0.
  function automatic logic [31:0] aam_cmd(input logic virt, input logic [2:0] sz, input logic post,
                                         input logic wr);
    return {8'd2, virt, sz, post, 2'b00, wr, 2'b00, 14'd0};
  endfunction

  function automatic int hsel1();   // a second hart for multi-hart cases, or hart 0
    return (NH > 1) ? 1 : 0;
  endfunction

  // =============================================================================================
  // TC01 JTAG TAP, DTM registers and DMI flow control
  // Flow   : TLR -> IDCODE scan -> BYPASS scan -> dtmcs read -> dmstatus before dmactive -> reserved
  //          op -> dmactive -> hartinfo/abstractcs -> DMI busy (no idle) -> dmireset ->
  //          dtmhardreset -> APB version
  // Method : JTAG driver with a reference TAP model (J01-J22), DMI checker (M01-M08)
  // Spec   : REQ-IF-001..007, DEC-023, section 9 dtmcs/hartinfo, R-067, WF-001..004, WF-025
  // =============================================================================================
  task automatic tc01();
    logic [63:0] o; logic [4:0] c; logic [31:0] v, cs; logic [40:0] cap; logic e;
    wf_begin("WF-001");
    jtag_tlr();
    dr_scan(64'd0, 32, o);
    wf_end();
    chk(o[31:0] == IDCODE, "IDCODE after Test-Logic-Reset");
    ir_scan(5'h1F, c); cur_ir = 5'h1F;
    chk(c[1:0] == 2'b01, "IR capture pattern 01");
    dr_scan(64'h5A, 8, o);
    chk(o[7:0] == 8'hB4, "BYPASS delays TDI by one bit and captures 0");
    // IR and DR scans through Pause-IR / Pause-DR and Exit2 (TEST-001, all TAP transitions).
    begin
      logic b;
      jstep(1, 1, b); jstep(1, 1, b); jstep(0, 1, b); jstep(0, 1, b);       // Shift-IR
      jstep(0, 1, b); jstep(0, 0, b); jstep(0, 0, b); jstep(1, 0, b);       // IR[3:0], Exit1-IR
      jstep(0, 0, b); jstep(0, 0, b); jstep(1, 0, b); jstep(0, 0, b);       // Pause, Exit2, Shift
      jstep(1, 0, b);                                                       // IR[4], Exit1-IR
      jstep(0, 0, b); jstep(1, 0, b); jstep(1, 0, b); jstep(0, 0, b);       // Pause, Exit2, Update, RTI
      cur_ir = 5'h01;
      o = 0;
      jstep(1, 0, b); jstep(0, 0, b); jstep(0, 0, b);                       // Shift-DR
      for (int i = 0; i < 16; i++) begin jstep(i == 15, 0, b); o[i] = b; end
      jstep(0, 0, b); jstep(0, 0, b); jstep(1, 0, b); jstep(0, 0, b);       // Pause, Exit2, Shift
      for (int i = 16; i < 32; i++) begin jstep(i == 31, 0, b); o[i] = b; end
      jstep(0, 0, b); jstep(1, 0, b); jstep(1, 0, b); jstep(0, 0, b);       // Pause, Exit2, Update, RTI
      chk(o[31:0] == IDCODE, "IR and DR scans through Pause-IR and Pause-DR keep the IDCODE");
    end
    dtmcs_wr(32'd0, cs);
    chk(cs[3:0] == 4'd1 && cs[9:4] == 6'd7 && cs[14:12] == 3'd2 && cs[11:10] == 2'd0,
        "dtmcs version 1, abits 7, idle 2, dmistat 0");
    wf_arm("WF-003", 24);
    dmi_rd(A_DMSTS, v);
    chk(v[3:0] == 4'd3 && v[22] == 1'b1, "dmstatus version 3 and impebreak before dmactive");
    dmi_scan(A_DMSTS, 32'd0, 2'd3, cap); dmi_scan(7'd0, 32'd0, 2'd0, cap);
    chk(cap[1:0] == 2'd0, "reserved op 3 acts as nop, response op 0");
    wf_arm("WF-002", 24);
    activate();
    dmi_rd(A_HINFO, v);
    chk(v[11:0] == 12'h3C0 && v[15:12] == 4'(DCNT) && v[16] == 1'b1 && v[23:20] == 4'd0,
        "hartinfo dataaddr 0x3C0, datasize, dataaccess 1, nscratch 0 (DEC-028)");
    dmi_rd(A_ABSCS, v);
    chk(v[28:24] == 5'(PB) && v[3:0] == 4'(DCNT), "abstractcs progbufsize and datacount");
    // Busy, Example 1 of section 9 (DEC-023): the DM clock is stopped so that the read stays
    // outstanding while the next scans run.
    wf_begin("WF-004");
    dm_clk_stop = 1;
    dmi_scan(A_DMSTS, 32'd0, 2'd1, cap);
    dmi_scan(7'd0, 32'd0, 2'd0, cap);
    chk(cap[1:0] == 2'd3, "nop scan while a read is outstanding captures op 3");
    dtmcs_wr(32'd0, cs);
    chk(cs[11:10] == 2'd0, "the nop scan leaves dmistat = 0 (DEC-023)");
    dmi_scan(A_DATA0, 32'h1111_2222, 2'd2, cap);
    chk(cap[1:0] == 2'd3, "write scan while busy captures op 3");
    dm_clk_stop = 0;
    rti(20);
    dtmcs_wr(32'd0, cs);
    chk(cs[11:10] == 2'd3, "sticky dmistat = 3 after an op 2 scan while busy (DEC-023)");
    dtmcs_wr(32'h0001_0000, cs);
    dtmcs_wr(32'd0, cs);
    chk(cs[11:10] == 2'd0, "dmireset clears dmistat");
    wf_end();
    // Sticky busy again (outside the WF-004 window): every scan is ignored until dmireset.
    dm_clk_stop = 1;
    dmi_scan(A_DMSTS, 32'd0, 2'd1, cap);
    dmi_scan(A_DATA0, 32'h3333_4444, 2'd2, cap);
    dm_clk_stop = 0;
    rti(20);
    dmi_scan(A_DMSTS, 32'd0, 2'd1, cap); dmi_scan(7'd0, 32'd0, 2'd0, cap);
    chk(cap[1:0] == 2'd3, "scans are ignored while dmistat is sticky");
    dtmcs_wr(32'h0001_0000, cs);
    dtmcs_wr(32'd0, cs);
    chk(cs[11:10] == 2'd0, "dmireset clears dmistat again");
    dmi_rd(A_DATA0, v);
    chk(v != 32'h1111_2222, "write scanned while busy was ignored");
    // dtmhardreset while a request is outstanding (WF-025).
    wf_begin("WF-025");
    dm_clk_stop = 1;
    dmi_scan(A_DMSTS, 32'd0, 2'd1, cap);
    dtmcs_wr(32'h0002_0000, cs);
    dm_clk_stop = 0;
    rti(20);
    wf_end();
    dmi_rd(A_DMCTL, v);
    chk(v[0] == 1'b1, "DMI works after dtmhardreset, the late response is dropped");
    dmi_wr(A_DATA0, 32'h3344_5566);
    dmi_rd(A_DATA0, v);
    chk(v == 32'h3344_5566, "write and read after dtmhardreset");
    apb_rd(16'h0, v);
    chk(v == 32'h0001_0000, "rvdbg_version 1.0 over APB (R-067)");
  endtask

  // =============================================================================================
  // TC02 Halt and resume through the debug ROM, hart array mask
  // Flow   : dmactive -> haltreq hart 0 -> park loop -> registers frozen -> resumereq -> running ->
  //          hasel + hawindow halt of all harts -> haltsum0 -> resume all
  // Method : hart models run the real ROM over AXI (D01-D22); dmstatus summaries (DEC-017)
  // Spec   : REQ-FUNC-001..004, REQ-FUNC-010, OP-004..008, WF-005, WF-006, WF-026, WF-027
  // =============================================================================================
  task automatic tc02();
    logic [31:0] v; logic [63:0] x31a, x31b, s0a, s1a;
    activate();
    dmi_rd(A_DMSTS, v);
    chk(v[11] && v[10] && !v[8], "hart 0 allrunning before the halt");
    s0a = hx[0][8]; s1a = hx[0][9];
    wf_arm("WF-005", 80);
    halt_hart(0);
    chk(hdbg[0] && dbg_req[0] == 1'b0, "hart 0 in debug mode, debug request removed");
    x31a = hx[0][31];
    repeat (200) @(posedge clk_dm);
    x31b = hx[0][31];
    chk(x31a == x31b, "a halted hart does not run");
    chk(hds1[0] == s0a && hds0[0] == s1a,
        "ROM saved s0 in dscratch1 and s1 in dscratch0 (DEC-028)");
    dmi_rd(A_HSUM0, v);
    chk(v[0] == 1'b1, "haltsum0 bit 0");
    wf_arm("WF-006", 80);
    resume_hart(0);
    repeat (100) @(posedge clk_dm);
    chk(!hdbg[0] && hx[0][31] != x31b, "hart 0 runs again after dret");
    chk(hx[0][8] == s0a && hx[0][9] == s1a, "s0 and s1 restored by the ROM");
    dmi_rd(A_DMSTS, v);
    chk(v[11] && !v[9], "allrunning after resume");
    if (NH > 1) begin
      dmi_wr(A_HAWIN, 32'((64'd1 << NH) - 1));
      wf_arm("WF-027", 120);
      dmi_wr(A_DMCTL, {1'b1, 4'd0, 1'b1, 10'd0, 15'd0, 1'b1});
      wait_sts(9, 1, "allhalted over the hart array mask");
      dmi_rd(A_HSUM0, v);
      chk(v == 32'((64'd1 << NH) - 1), "haltsum0 shows every hart");
      dmi_wr(A_DMCTL, {1'b0, 1'b1, 3'd0, 1'b1, 10'd0, 15'd0, 1'b1});
      wait_sts(17, 1, "allresumeack over the hart array mask");
      dmi_wr(A_DMCTL, 32'h1);
    end
    // haltreq and resumereq in one write: haltreq wins (REF-001 3.14.2).
    wf_arm("WF-026", 80);
    dmi_wr(A_DMCTL, {1'b1, 1'b1, 4'd0, 10'd0, 15'd0, 1'b1});
    wait_sts(9, 1, "haltreq wins over resumereq in the same write");
    dmi_wr(A_DMCTL, 32'h1);
    resume_hart(0);
  endtask

  // =============================================================================================
  // TC03 Abstract Access Register to GPRs, s0/s1 handling, post-increment and auto-execute
  // Flow   : halt -> read x1 -> write s0, s1, x5 -> read back -> 32-bit access -> post-increment
  //          read of x10 with autoexecdata -> resume -> values in the hart
  // Method : command words executed by the hart model; values compared with the hart registers
  // Spec   : REQ-FUNC-012, REQ-FUNC-017, REQ-FUNC-018, DP-004, DEC-028, WF-007, WF-029
  // =============================================================================================
  task automatic tc03();
    logic [63:0] v, p0, p1; logic [2:0] e; logic [31:0] w; int h;
    h = hsel1();
    activate();
    halt_hart(h);
    wf_arm("WF-007", 120);
    reg_rd(16'h1001, XSZ, v, e);
    chk(e == 0 && v == (hx[h][1] & XM), "read x1");
    p0 = 64'hDEAD_BEEF_0BAD_F00D & XM; p1 = 64'h1234_5678_9ABC_DEF0 & XM;
    reg_wr(16'h1008, XSZ, p0, e);
    chk(e == 0, "write s0");
    reg_wr(16'h1009, XSZ, p1, e);
    reg_wr(16'h1005, XSZ, 64'h55AA, e);
    reg_rd(16'h1008, XSZ, v, e);
    chk(v == p0, "read back s0 through the command words");
    reg_rd(16'h1009, XSZ, v, e);
    chk(v == p1, "read back s1");
    reg_wr(16'h1006, 3'd2, 64'h8000_0001, e);
    chk(hx[h][6] == (64'hFFFF_FFFF_8000_0001 & XM), "32-bit write sign-extends (lw)");
    // Post-increment with auto-execute on data0.
    reg_wr(16'h100A, XSZ, 64'hA0, e); reg_wr(16'h100B, XSZ, 64'hA1, e); reg_wr(16'h100C, XSZ, 64'hA2, e);
    dmi_wr(A_CMD, acc_reg(16'h100A, 0, 3'd2, 0, 1, 1));
    wait_cmd(e);
    dmi_wr(A_AUTO, 32'h1);
    wf_arm("WF-029", 160);
    dmi_rd(A_DATA0, w);
    chk(w == 32'hA0, "post-increment read x10");
    wait_cmd(e);
    dmi_rd(A_DATA0, w);
    chk(w == 32'hA1 && e == 0, "auto-execute read x11");
    wait_cmd(e);
    dmi_wr(A_AUTO, 32'h0);
    dmi_rd(A_DATA0, w);
    chk(w == 32'hA2, "auto-execute read x12");
    dmi_rd(A_CMD, w);
    chk(w == 32'h0, "command reads 0 (write-only register)");
    resume_hart(h);
    repeat (50) @(posedge clk_dm);
    chk(hx[h][8] == p0 && hx[h][9] == p1 && hx[h][5] == 64'h55AA,
        "written s0, s1, x5 survive the resume");
  endtask

  // =============================================================================================
  // TC04 CSR and FPR access, command errors 2 and 3, write-1-to-clear
  // Flow   : halt -> read dpc -> write mscratch -> FPR write/read -> aarsize 4 (cmderr 2) -> clear ->
  //          unknown CSR (exception, cmderr 3) -> clear -> cmdtype 1 (cmderr 2) -> resume
  // Spec   : REQ-FUNC-012..015, ERR-002..006, DEC-028, WF-008, WF-009
  // =============================================================================================
  task automatic tc04();
    logic [63:0] v, s0; logic [2:0] e; logic [31:0] w; int h;
    h = 0;
    activate();
    s0 = hx[h][8];
    halt_hart(h);
    chk(hds1[h] == s0, "user s0 saved in dscratch1 at the halt (DEC-028)");
    reg_rd(16'h07B1, XSZ, v, e);
    chk(e == 0 && v == hdpc[h], "read dpc through s0");
    reg_wr(16'h0340, XSZ, 64'h0000_0000_CAFE_0001, e);
    chk(e == 0 && hms[h] == 64'hCAFE_0001, "write mscratch");
    chk(hds1[h] == s0, "dscratch1 still holds the user s0 after the CSR command");
    reg_wr(16'h1023, XSZ, 64'h4000_0000_0000_0003 & XM, e);
    reg_rd(16'h1023, XSZ, v, e);
    chk(e == 0 && v == (64'h4000_0000_0000_0003 & XM), "FPR f3 write and read");
    wf_arm("WF-009", 40);
    dmi_wr(A_CMD, acc_reg(16'h1001, 0, 3'd4, 0, 1, 0));
    wait_cmd(e);
    chk(e == 3'd2, "aarsize 4 unsupported: cmderr 2");
    dmi_wr(A_CMD, acc_reg(16'h1001, 0, 3'd2, 0, 1, 0));
    wait_cmd(e);
    chk(e == 3'd2, "cmderr is sticky and blocks the next command");
    clr_cmderr();
    wf_arm("WF-008", 120);
    dmi_wr(A_CMD, acc_reg(16'h07C0, 0, XSZ, 0, 1, 0));
    wait_cmd(e);
    chk(e == 3'd3, "unknown CSR raises an exception: cmderr 3");
    chk(hdbg[h], "hart still halted after the exception");
    clr_cmderr();
    dmi_wr(A_CMD, 32'h0100_0000);
    wait_cmd(e);
    chk(e == 3'd2, "Quick Access unsupported: cmderr 2");
    clr_cmderr();
    dmi_rd(A_ABSCS, w);
    chk(w[10:8] == 3'd0, "write 1 clears cmderr");
    resume_hart(h);
    repeat (50) @(posedge clk_dm);
    chk(hx[h][8] == s0, "s0 kept across the exception and the resume");
  endtask

  // =============================================================================================
  // TC05 Program buffer: postexec, transfer = 0, autoexecprogbuf, exception, busy error
  // Spec   : REQ-FUNC-012, REQ-FUNC-016, REQ-FUNC-018, MEM-002, ERR-003, WF-010
  // =============================================================================================
  task automatic tc05();
    logic [63:0] v; logic [2:0] e; logic [31:0] w; int h;
    h = 0;
    activate();
    halt_hart(h);
    dmi_wr(A_PB0, 32'h0012_8293);                       // addi x5, x5, 1
    if (PB > 1) dmi_wr(A_PB0 + 1, 32'h0010_0073);
    dmi_rd(A_PB0, w);
    chk(w == 32'h0012_8293, "program buffer word reads back");
    reg_wr(16'h1005, XSZ, 64'd10, e);
    wf_arm("WF-010", 160);
    dmi_wr(A_CMD, acc_reg(16'h1005, 1, XSZ, 1, 1, 0));
    wait_cmd(e);
    chk(e == 0 && hx[h][5] == 64'd11, "transfer then postexec: x5 = 11");
    dmi_wr(A_CMD, acc_reg(16'h0000, 0, XSZ, 1, 0, 0));
    wait_cmd(e);
    chk(e == 0 && hx[h][5] == 64'd12, "postexec without transfer: x5 = 12");
    dmi_wr(A_AUTO, 32'h0001_0000);
    dmi_wr(A_PB0, 32'h0012_8293);
    wait_cmd(e);
    chk(hx[h][5] == 64'd13, "autoexecprogbuf runs the command again: x5 = 13");
    dmi_wr(A_AUTO, 32'h0);
    dmi_wr(A_PB0, 32'hFFFF_FFFF);
    dmi_wr(A_CMD, acc_reg(16'h0000, 0, XSZ, 1, 0, 0));
    wait_cmd(e);
    chk(e == 3'd3 && hdbg[h], "illegal instruction in the program buffer: cmderr 3");
    clr_cmderr();
    // Busy error: the hart is held off the bus, so the command stays busy.
    dmi_wr(A_PB0, 32'h0012_8293);
    hold[h] = 1;
    dmi_wr(A_CMD, acc_reg(16'h0000, 0, XSZ, 1, 0, 0));
    dmi_rd(A_ABSCS, w);
    chk(w[12] == 1'b1, "busy while the hart is held");
    dmi_wr(A_PB0, 32'h0000_0013);
    dmi_rd(A_ABSCS, w);
    chk(w[10:8] == 3'd1, "program buffer write while busy: cmderr 1");
    dmi_rd(A_PB0, w);
    chk(w == 32'h0012_8293, "the write while busy was ignored");
    hold[h] = 0;
    wait_cmd(e);
    clr_cmderr();
    resume_hart(h);
  endtask

  // =============================================================================================
  // TC06 System Bus Access: sizes, lanes, auto-increment, read on address and data, errors,
  //      timeout, busy error
  // Spec   : REQ-FUNC-020..023, REQ-ERR-004, ERR-007..010, M04, WF-011..014, WF-028
  // =============================================================================================
  task automatic tc06();
    logic [31:0] v, cs; logic [63:0] a;
    if (SBA == 0) begin $display("SKIP TC06: PARA_SBA_EN = 0"); chk(1, "skip"); return; end
    activate();
    dmi_rd(A_SBCS, cs);
    chk(cs[31:29] == 3'd1 && cs[11:5] == 7'(AW) && cs[2:0] == 3'b111 && cs[3] == (DW == 64),
        "sbcs: version 1, sbasize, access sizes");
    a = 64'h8000_1000;
    dmi_wr(A_SBCS, {9'd0, 1'b0, 1'b0, 1'b0, 3'd2, 1'b0, 1'b0, 15'd0});
    dmi_wr(A_SBA0, a[31:0]);
    if (AW > 32) dmi_wr(A_SBA1, 32'd0);
    dmi_wr(A_SBD0, 32'h1122_3344);
    repeat (20) @(posedge clk_dm);
    chk(smem_rd(a, 4) == 64'h1122_3344, "32-bit SBA write reaches the memory");
    // 8-bit and 16-bit writes.
    dmi_wr(A_SBCS, {12'd0, 3'd0, 17'd0});
    dmi_wr(A_SBA0, a[31:0] + 1);
    dmi_wr(A_SBD0, 32'h0000_00AB);
    dmi_wr(A_SBCS, {12'd0, 3'd1, 17'd0});
    dmi_wr(A_SBA0, a[31:0] + 2);
    dmi_wr(A_SBD0, 32'h0000_CDEF);
    repeat (20) @(posedge clk_dm);
    chk(smem_rd(a, 4) == 64'hCDEF_AB44, "8-bit and 16-bit writes hit only their lanes");
    // Read on address, 32 bit.
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 17'd0});
    wf_arm("WF-011", 24);
    dmi_wr(A_SBA0, a[31:0]);
    dmi_rd(A_SBD0, v);
    chk(v == 32'hCDEF_AB44, "sbreadonaddr read");
    // 8-bit read at an odd address.
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd0, 17'd0});
    wf_arm("WF-028", 24);
    dmi_wr(A_SBA0, a[31:0] + 3);
    dmi_rd(A_SBD0, v);
    chk(v == 32'h0000_00CD, "8-bit read at an odd address is right-aligned");
    // Auto-increment writes back to back.
    dmi_wr(A_SBCS, {12'd0, 3'd2, 1'b1, 16'd0});
    dmi_wr(A_SBA0, 32'h8000_5000);
    wf_arm("WF-012", 24);
    dmi_wr(A_SBD0, 32'hA1); dmi_wr(A_SBD0, 32'hA2);
    repeat (20) @(posedge clk_dm);
    chk(smem_rd(64'h8000_5000, 8) == 64'h0000_00A2_0000_00A1, "auto-increment writes back to back");
    // Auto-increment with read on data.
    smem_wr(64'h8000_2000, 64'h0000_0002_0000_0001, 8); smem_wr(64'h8000_2008, 64'h0000_0004_0000_0003, 8);
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 1'b1, 1'b1, 15'd0});
    dmi_wr(A_SBA0, 32'h8000_2000);
    dmi_rd(A_SBD0, v); chk(v == 1, "auto-increment beat 1");
    dmi_rd(A_SBD0, v); chk(v == 2, "auto-increment beat 2");
    dmi_rd(A_SBD0, v); chk(v == 3, "auto-increment beat 3");
    dmi_rd(A_SBA0, v); chk(v == 32'h8000_2010, "address advanced by 4 per access");
    if (DW == 64) begin
      dmi_wr(A_SBCS, {12'd0, 3'd3, 17'd0});
      dmi_wr(A_SBA0, 32'h8000_3000);
      dmi_wr(A_SBD1, 32'h8877_6655);
      dmi_wr(A_SBD0, 32'h4433_2211);
      repeat (20) @(posedge clk_dm);
      chk(smem_rd(64'h8000_3000, 8) == 64'h8877_6655_4433_2211, "64-bit SBA write");
      dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd3, 17'd0});
      dmi_wr(A_SBA0, 32'h8000_3000);
      repeat (20) @(posedge clk_dm);
      dmi_rd(A_SBD1, v);
      chk(v == 32'h8877_6655, "64-bit SBA read: sbdata1 holds the upper word");
      dmi_rd(A_SBD0, v);
      chk(v == 32'h4433_2211, "64-bit SBA read: sbdata0 holds the lower word");
    end
    // Alignment error.
    dmi_wr(A_SBCS, {12'd0, 3'd2, 17'd0});
    dmi_wr(A_SBA0, 32'h8000_1001);
    dmi_wr(A_SBD0, 32'h0);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd3, "unaligned access: sberror 3");
    dmi_wr(A_SBCS, {17'd0, 3'd7, 12'd0});
    dmi_wr(A_SBCS, {12'd0, 3'd4, 17'd0});
    dmi_wr(A_SBA0, 32'h8000_1000);
    dmi_wr(A_SBD0, 32'h0);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd4, "128-bit access: sberror 4");
    dmi_wr(A_SBCS, {17'd0, 3'd7, 12'd0});
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd0, "sberror cleared by writing 1");
    // Bus errors.
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 17'd0});
    wf_arm("WF-013", 24);
    dmi_wr(A_SBA0, 32'hE000_0000);
    repeat (40) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd7, "SLVERR: sberror 7");
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 17'd0} | {17'd0, 3'd7, 12'd0});
    dmi_wr(A_SBA0, 32'hF000_0000);
    repeat (40) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd2, "DECERR: sberror 2");
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 17'd0} | {17'd0, 3'd7, 12'd0});
    // Timeout with custom1 and busy error during the drain.
    dmi_wr(A_CUST1, 32'd60);
    sba_hang_cycles = 6000;
    wf_arm("WF-014", 100);
    dmi_wr(A_SBA0, 32'hD000_0000);
    dmi_rd(A_SBD0, v);
    dmi_rd(A_SBCS, cs);
    chk(cs[21] == 1'b1 && cs[22] == 1'b1, "access while sbbusy sets sbbusyerror");
    repeat (6200) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd1 && cs[21] == 1'b0, "timeout: sberror 1, drain finished");
    dmi_wr(A_SBCS, {9'd0, 1'b1, 2'b00, 3'd2, 2'b00, 3'd7, 12'd0});
    dmi_rd(A_SBCS, cs);
    chk(cs[22] == 1'b0 && cs[14:12] == 3'd0, "sbbusyerror and sberror cleared");
    // Timeout while the subordinate holds ARREADY / AWREADY low (region 0xC); the drain ends at
    // the late response (REQ-ERR-004, FSM sba RD_ADDR / WR_REQ to DRAIN).
    sba_addr_hold = 300;
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 17'd0});
    dmi_wr(A_SBA0, 32'hC000_0000);
    repeat (450) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd1 && cs[21] == 1'b0, "read address-phase timeout: sberror 1, drain finished");
    dmi_wr(A_SBCS, {9'd0, 1'b1, 2'b00, 3'd2, 2'b00, 3'd7, 12'd0});
    dmi_wr(A_SBCS, {12'd0, 3'd2, 17'd0});
    dmi_wr(A_SBA0, 32'hC000_0010);
    dmi_wr(A_SBD0, 32'h5A5A_5A5A);
    repeat (450) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd1 && cs[21] == 1'b0, "write address-phase timeout: sberror 1, drain finished");
    dmi_wr(A_SBCS, {9'd0, 1'b1, 2'b00, 3'd2, 2'b00, 3'd7, 12'd0});
    // Timeout while the subordinate holds BVALID low (region 0xD); FSM sba WR_RESP to DRAIN.
    sba_hang_cycles = 300;
    dmi_wr(A_SBCS, {12'd0, 3'd2, 17'd0});
    dmi_wr(A_SBA0, 32'hD000_0010);
    dmi_wr(A_SBD0, 32'hA5A5_A5A5);
    repeat (450) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd1 && cs[21] == 1'b0, "write response timeout: sberror 1, drain finished");
    dmi_wr(A_SBCS, {9'd0, 1'b1, 2'b00, 3'd2, 2'b00, 3'd7, 12'd0});
    sba_addr_hold = 0;
    sba_hang_cycles = 400;
    dmi_wr(A_CUST1, 32'hFFFF_FFFF);
  endtask

  // =============================================================================================
  // TC07 Halt groups, resume groups and external triggers
  // Spec   : REQ-FUNC-024, REQ-FUNC-025, MF-04, DP-008, WF-018
  // =============================================================================================
  task automatic tc07();
    logic [31:0] v; int p0;
    if (HG == 0 || NH < 3 || ET == 0) begin $display("SKIP TC07: needs groups, 3 harts and triggers"); chk(1, "skip"); return; end
    activate();
    // Halt group 1: harts 0 and 2, trigger 0.
    dmi_wr(A_DMCTL, dmctl(0, 0, 0)); dmi_wr(A_DMCS2, {25'd0, 5'd1, 1'b1, 1'b0});
    dmi_wr(A_DMCTL, dmctl(2, 0, 0)); dmi_wr(A_DMCS2, {25'd0, 5'd1, 1'b1, 1'b0});
    dmi_wr(A_DMCS2, {20'd0, 1'b0, 4'd0, 5'd1, 1'b1, 1'b1});
    dmi_rd(A_DMCS2, v);
    chk(v[0] == 1'b1 && v[6:2] == 5'd1, "trigger 0 in halt group 1");
    dmi_wr(A_DMCS2, 32'd0);
    dmi_wr(A_DMCTL, dmctl(2, 0, 0));
    dmi_rd(A_DMCS2, v);
    chk(v[6:2] == 5'd1, "hart 2 in halt group 1");
    p0 = trig_out_pulses[0];
    wf_arm("WF-018", 80);
    halt_hart(0);
    dmi_wr(A_DMCTL, dmctl(2, 0, 0));
    wait_sts(9, 1, "hart 2 halted by the group");
    chk(trig_out_pulses[0] > p0, "trigger output 0 pulsed");
    dmi_wr(A_DMCTL, dmctl(1, 0, 0));
    dmi_rd(A_DMSTS, v);
    chk(v[11] == 1'b1, "hart 1 (no group) keeps running");
    // Resume group 2: harts 0 and 2.
    dmi_wr(A_DMCTL, dmctl(0, 0, 0)); dmi_wr(A_DMCS2, {20'd0, 1'b1, 4'd0, 5'd2, 1'b1, 1'b0});
    dmi_wr(A_DMCTL, dmctl(2, 0, 0)); dmi_wr(A_DMCS2, {20'd0, 1'b1, 4'd0, 5'd2, 1'b1, 1'b0});
    resume_hart(0);
    dmi_wr(A_DMCTL, dmctl(2, 0, 0));
    wait_sts(11, 1, "hart 2 resumed by the resume group");
    // External trigger input halts group 1.
    @(posedge clk_dm); trig_in[0] = 1; repeat (4) @(posedge clk_dm); trig_in[0] = 0;
    dmi_wr(A_DMCTL, dmctl(0, 0, 0));
    wait_sts(9, 1, "trigger input halts hart 0");
    dmi_wr(A_DMCTL, dmctl(2, 0, 0));
    wait_sts(9, 1, "trigger input halts hart 2");
    resume_hart(0);
    dmi_wr(A_DMCTL, dmctl(2, 0, 0));
    wait_sts(11, 1, "hart 2 resumed with hart 0");
  endtask

  // =============================================================================================
  // TC08 Command errors 4 and 1, command timeout (custom0), recovery
  // Spec   : REQ-FUNC-013, REQ-FUNC-014, REQ-FUNC-016, REQ-ERR-003, ERR-003..005, DEC-007, WF-015
  // =============================================================================================
  task automatic tc08();
    logic [63:0] v; logic [2:0] e; logic [31:0] w; int t0, t1;
    activate();
    dmi_wr(A_CMD, acc_reg(16'h1001, 0, XSZ, 0, 1, 0));
    wait_cmd(e);
    chk(e == 3'd4, "command to a running hart: cmderr 4");
    clr_cmderr();
    dmi_wr(A_DMCTL, dmctl(NH, 0, 0));
    dmi_rd(A_DMSTS, w);
    chk(w[14] && w[15], "nonexistent hart: anynonexistent and allnonexistent");
    dmi_wr(A_CMD, acc_reg(16'h1001, 0, XSZ, 0, 1, 0));
    wait_cmd(e);
    chk(e == 3'd4, "command to a nonexistent hart: cmderr 4");
    clr_cmderr();
    halt_hart(0);
    dmi_wr(A_CUST0, 32'd20000);              // 25 us: longer than the DMI accesses below
    hold[0] = 1;
    dmi_wr(A_CMD, acc_reg(16'h1001, 0, XSZ, 0, 1, 0));
    t0 = $time;
    dmi_rd(A_DATA0, w);
    dmi_rd(A_ABSCS, w);
    chk(w[12] == 1'b1 && w[10:8] == 3'd1, "data0 access while busy: cmderr 1");
    wait_cmd(e);
    chk(e == 3'd1, "first error stays (timeout does not overwrite cmderr 1)");
    clr_cmderr();
    dmi_wr(A_CUST0, 32'd300);
    wf_arm("WF-015", 330);
    dmi_wr(A_CMD, acc_reg(16'h1001, 0, XSZ, 0, 1, 0));
    wait_cmd(e);
    chk(e == 3'd3, "command timeout after custom0 cycles: cmderr 3");
    hold[0] = 0;
    repeat (200) @(posedge clk_dm);
    clr_cmderr();
    dmi_wr(A_CUST0, 32'hFFFF_FFFF);
    reg_rd(16'h1001, XSZ, v, e);
    chk(e == 0 && v == (hx[0][1] & XM), "commands work again after the timeout");
    dmi_rd(A_CUST0, w);
    chk(w == 32'hFFFF_FFFF, "custom0 reads back");
    resume_hart(0);
  endtask

  // =============================================================================================
  // TC09 Debug gate, software lock, CSR status, interrupts, APB errors
  // Spec   : REQ-SEC-001..003, REQ-SEC-008, REQ-REG-001..004, REQ-DFT-001, 11.3, 11.4, 6.4, WF-022..024
  // =============================================================================================
  task automatic tc09();
    logic [31:0] v; logic e; logic [31:0] r;
    activate();
    apb_wr(16'h14, 32'h3);                    // irq_en conn, disc
    wf_begin("WF-023");
    apb_rd(16'h4, v);
    chk(v[0] == 1'b1 && v[2] == 1'b1, "rvdbg_sts: dbg_en and dm_active");
    apb_rd(16'h10, v);
    chk(v[0] == 1'b1, "irq_raw.conn set by dmactive rising");
    chk(int_rvdbg == 1'b1, "o_int_rvdbg for an enabled event");
    apb_wr(16'h10, 32'hF);
    repeat (4) @(posedge clk_dm);
    chk(int_rvdbg == 1'b0, "irq_raw write 1 to clear");
    wf_end();
    halt_hart(0);
    debug_en = GW'(0);
    repeat (60) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    chk(v[7] == 1'b0, "authenticated = 0 with the gate closed");
    repeat (400) @(posedge clk_dm);
    chk(!hdbg[0], "a halted hart is resumed when the gate closes");
    dmi_wr(A_DATA0, 32'h1234);
    dmi_rd(A_DATA0, v);
    chk(v == 32'h0, "data0 is not accessible with the gate closed");
    dmi_wr(A_DMCTL, dmctl(0, 1, 0));
    repeat (100) @(posedge clk_dm);
    chk(!hdbg[0] && dbg_req[0] == 1'b0, "haltreq ignored with the gate closed");
    apb_rd(16'h4, v);
    chk(v[0] == 1'b0, "rvdbg_sts.dbg_en = 0");
    debug_en = GW'(GOPEN);
    repeat (20) @(posedge clk_dm);
    // Event injection (REQ-REG-002): the rising edge of irq_inj.sberr sets irq_raw.sberr.
    apb_wr(16'h10, 32'hF);
    apb_wr(16'h18, 32'h8);
    repeat (4) @(posedge clk_dm);
    apb_rd(16'h10, v);
    chk(v[3] == 1'b1, "irq_inj.sberr rising edge sets irq_raw.sberr");
    apb_wr(16'h18, 32'h0);
    apb_wr(16'h10, 32'hF);
    // Scan mode forces the debug enable to 0 (REQ-DFT-001).
    // Changed at the falling edge, so that both gate comparators sample the same value.
    @(negedge clk_dm); scan_mode = 1;
    repeat (60) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    chk(v[7] == 1'b0, "scan mode closes the debug gate (REQ-DFT-001)");
    @(negedge clk_dm); scan_mode = 0;
    repeat (60) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    chk(v[7] == 1'b1, "the gate opens again after scan mode");
    wf_begin("WF-022");
    apb_wr(16'h8, 32'h1);                     // software lock
    repeat (20) @(posedge clk_dm);
    apb_rd(16'h4, v);
    chk(v[1] == 1'b1, "rvdbg_sts.sw_lock after the lock write");
    wf_end();
    dmi_rd(A_DMSTS, v);
    chk(v[7] == 1'b0, "the lock closes the gate");
    apb_wr(16'h8, 32'h0);
    apb_rd(16'h4, v);
    chk(v[1] == 1'b1, "a write of 0 does not unlock (DEC-008)");
    wf_begin("WF-024");
    apb(1, 16'h14, 32'h0, 4'h3, r, e);
    chk(e == 1'b1, "partial PSTRB: PSLVERR");
    apb(0, 16'h6, 32'h0, 4'h0, r, e);
    chk(e == 1'b1, "unaligned PADDR: PSLVERR");
    wf_end();
    apb_rd(16'h20, v);
    chk(v == 32'h0, "unmapped CSR offset reads 0");
    apb_rd(16'h8, v);
    chk(v == 32'h0, "rvdbg_lock is write-only and reads 0");
    apb_rd(16'h14, v);
    chk(v == 32'h3, "rvdbg_irq_en reads back conn and disc");
    apb_rd(16'hC, v); apb_rd(16'h18, v); apb_rd(16'h1C, v);
    // Hardened gate faults (TEST-037, REQ-SEC-008): equal gate registers, then an illegal lock code.
    if (HARD == 1) begin
      chk(sec_alarm == 1'b0, "no alarm before the injection");
      inj_gate = 1'b1; repeat (6) @(posedge clk_dm); inj_gate = 1'b0;
      repeat (4) @(posedge clk_dm);
      apb_rd(16'h4, v);
      chk(sec_alarm == 1'b1 && v[6] == 1'b1, "equal gate registers raise o_sec_alarm and gate_alarm");
      repeat (20) @(posedge clk_dm);
      chk(sec_alarm == 1'b1, "the alarm is sticky after the fault is gone");
      reset_all();
      chk(sec_alarm == 1'b0, "RST-DM clears the alarm");
      inj_lock = 1'b1; repeat (6) @(posedge clk_dm); inj_lock = 1'b0;
      repeat (4) @(posedge clk_dm);
      chk(sec_alarm == 1'b1, "an illegal lock code raises o_sec_alarm");
    end
  endtask

  // =============================================================================================
  // TC10 ndmreset, hartreset, havereset, resethaltreq, dmactive soft reset
  // Spec   : REQ-FUNC-005..009, REQ-RESET-002, section 7.3, WF-016, WF-017, WF-030
  // =============================================================================================
  task automatic tc10();
    logic [31:0] v; int h;
    activate();
    wf_arm("WF-016", 120);
    dmi_wr(A_DMCTL, 32'h0000_0003);
    repeat (10) @(posedge clk_dm);
    chk(ndmreset == 1'b1 && sts_in_rst[0] == 1'b1, "ndmreset drives the system reset");
    dmi_rd(A_DMSTS, v);
    chk(v[24] == 1'b1, "ndmresetpending while the system is in reset");
    dmi_wr(A_DMCTL, 32'h0000_0001);
    repeat (60) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    chk(v[24] == 1'b0 && v[19] == 1'b1, "ndmresetpending cleared, allhavereset");
    dmi_wr(A_DMCTL, 32'h1000_0001);
    dmi_rd(A_DMSTS, v);
    chk(v[18] == 1'b0, "ackhavereset clears havereset");
    h = hsel1();
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0008);       // setresethaltreq
    dmi_rd(A_DMSTS, v);
    chk(v[5] == 1'b1, "hasresethaltreq");
    wf_arm("WF-017", 120);
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h2000_0000);       // hartreset
    dmi_rd(A_DMCTL, v);
    chk(v[29] == 1'b1, "hartreset reads back");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    wait_sts(9, 1, "hart halts when it leaves reset (resethaltreq)");
    dmi_rd(A_DMSTS, v);
    chk(v[19] == 1'b1, "havereset of the reset hart");
    if (NH > 1) begin
      dmi_wr(A_DMCTL, dmctl(0, 0, 0));
      dmi_rd(A_DMSTS, v);
      chk(v[18] == 1'b0, "the other hart has no havereset");
      dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    end
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0004);       // clrresethaltreq
    dmi_wr(A_DATA0, 32'h5555);
    hold[h] = 1;
    dmi_wr(A_CMD, acc_reg(16'h1001, 0, XSZ, 0, 1, 0));    // stays busy: the hart is held
    wf_arm("WF-030", 40);
    dmi_wr(A_DMCTL, 32'h0);                                // dmactive = 0
    dmi_rd(A_DMCTL, v);
    chk(v[0] == 1'b0, "dmactive = 0");
    hold[h] = 0;
    dmi_wr(A_DMCTL, 32'h1);
    dmi_rd(A_ABSCS, v);
    chk(v[12] == 1'b0 && v[10:8] == 3'd0, "dmactive = 0 ends the command, busy 0, cmderr 0");
    dmi_rd(A_DATA0, v);
    chk(v == 32'h0, "soft reset cleared data0");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    dmi_rd(A_DMSTS, v);
    chk(v[9] == 1'b1, "halted state kept across dmactive = 0");
    resume_hart(h);
  endtask

  // =============================================================================================
  // TC11 Debug memory port: bursts, ROM content, ignored writes, data window
  // Spec   : REQ-IF-008..010, DEC-004, DEC-024, DP-009, WF-019, WF-020
  // =============================================================================================
  task automatic tc11();
    logic [DW-1:0] b [16]; logic [DW/8-1:0] s [16]; logic [1:0] r; int nb; logic [31:0] v;
    logic [31:0] w [16];
    activate();
    mgr_lock = 1;
    repeat (10) @(posedge clk_dm);
    wf_begin("WF-019");
    u_mgr.burst_rd(64'h800, 7, 3'd2, 2'b01, b, r, nb);
    wf_end();
    for (int i = 0; i < 8; i++) w[i] = (DW == 64) ? (((64'h800 + 4*i) & 4) ? b[i][63:32] : b[i][31:0]) : b[i][31:0];
    chk(r == 0 && nb == 8, "INCR read of 8 beats, OKAY");
    chk(w[0] == rom_exp[0] && w[3] == rom_exp[3] && w[7] == rom_exp[7], "ROM words 0, 3, 7 (DEC-024)");
    u_mgr.burst_rd(64'h808, 3, 3'd2, 2'b10, b, r, nb);
    for (int i = 0; i < 4; i++) w[i] = (DW == 64) ? ((i == 0 || i == 2) ? b[i][31:0] : b[i][63:32]) : b[i][31:0];
    chk(w[0] == rom_exp[2] && w[1] == rom_exp[3] && w[2] == rom_exp[0] && w[3] == rom_exp[1],
        "WRAP read wraps at the 16-byte boundary");
    u_mgr.burst_rd(64'h804, 1, 3'd2, 2'b00, b, r, nb);
    w[0] = (DW == 64) ? b[0][63:32] : b[0][31:0]; w[1] = (DW == 64) ? b[1][63:32] : b[1][31:0];
    chk(w[0] == rom_exp[1] && w[1] == rom_exp[1], "FIXED read repeats the address");
    b[0] = '1; s[0] = '1;
    wf_begin("WF-020");
    u_mgr.burst_wr(64'h800, 0, 3'd2, 2'b01, b, s, r);
    wf_end();
    chk(r == 0, "write to the ROM answers OKAY");
    u_mgr.burst_rd(64'h800, 0, 3'd2, 2'b01, b, r, nb);
    chk(b[0][31:0] == rom_exp[0], "the ROM write is ignored");
    b[0] = DW'(64'h0000_0000_C0FF_EE00); s[0] = 'hF;
    u_mgr.burst_wr(64'h3C0, 0, 3'd2, 2'b01, b, s, r);
    u_mgr.burst_rd(64'h500, 0, 3'd2, 2'b01, b, r, nb);
    chk(b[0] == 0, "unmapped offset reads 0");
    u_mgr.burst_rd(64'h380, 0, 3'd2, 2'b01, b, r, nb);
    // IMPEBREAK sits at 0x340 + 4 * PROGBUF_SIZE (section 9): 0x380 holds it only with 16 words,
    // otherwise 0x380 is an unused offset that reads 0.
    chk(b[0][31:0] == ((PB == 16) ? 32'h0010_0073 : 32'h0), "offset 0x380 after the program buffer (section 9)");
    u_mgr.burst_rd(64'h340 + 4 * PB, 0, 3'd2, 2'b01, b, r, nb);
    w[0] = (DW == 64 && ((64'h340 + 4 * PB) & 4)) ? b[0][63:32] : b[0][31:0];
    chk(w[0] == 32'h0010_0073, "IMPEBREAK directly after the last program buffer word (DEC-018)");
    mgr_lock = 0;
    dmi_rd(A_DATA0, v);
    chk(v == 32'hC0FF_EE00, "a hart write to 0x3C0 updates data0");
  endtask

  // =============================================================================================
  // TC12 Access Memory through the hart: sizes, post-increment, s0/s1 handling, fault
  // Flow   : the last part sweeps the post-increment: for every size, addresses that end in n ones
  //          (carry chain of n bits, DP-014), aligned and misaligned, and addresses of all ones with
  //          a single 0 at bit z (the carry must stop there), compared with address + size
  // Spec   : REQ-FUNC-019, OP-012, DEC-028, DEC-039, WF-031
  // =============================================================================================
  task automatic tc12();
    logic [31:0] v; logic [2:0] e; logic [63:0] s0, s1, a, x, g;
    automatic int len [14] = '{4, 9, 17, 31, 32, 33, 47, 63, 64, -1, -3, -8, -16, -29};
    if (AMEM == 0) begin $display("SKIP TC12: PARA_ABS_MEM_EN = 0"); chk(1, "skip"); return; end
    activate();
    s0 = hx[0][8]; s1 = hx[0][9];
    halt_hart(0);
    smem_wr(64'h8000_4000, 64'h0807_0605_0403_0201, 8);
    // Write 32 bit with post-increment (address in data1, or data3:data2 for RV64).
    dmi_wr(A_DATA0, 32'hAABB_CCDD);
    if (XLEN == 64) begin dmi_wr(A_DATA2, 32'h8000_4000); dmi_wr(A_DATA3, 32'h0); end
    else dmi_wr(A_DATA1, 32'h8000_4000);
    wf_arm("WF-031", 160);
    dmi_wr(A_CMD, aam_cmd(1'b0, 3'd2, 1'b1, 1'b1));
    wait_cmd(e);
    chk(e == 0 && smem_rd(64'h8000_4000, 4) == 64'hAABB_CCDD, "Access Memory 32-bit write");
    dmi_rd((XLEN == 64) ? A_DATA2 : A_DATA1, v);
    chk(v == 32'h8000_4004, "post-increment by 4");
    dmi_wr(A_CMD, aam_cmd(1'b0, 3'd0, 1'b0, 1'b0));
    wait_cmd(e);
    dmi_rd(A_DATA0, v);
    chk(e == 0 && v == 32'h05, "Access Memory 8-bit read");
    dmi_wr(A_CMD, aam_cmd(1'b0, 3'd1, 1'b0, 1'b0));
    wait_cmd(e);
    dmi_rd(A_DATA0, v);
    chk(v == 32'h0605, "Access Memory 16-bit read");
    if (XLEN == 64) begin dmi_wr(A_DATA2, 32'hFFF0_0000); end else dmi_wr(A_DATA1, 32'hFFF0_0000);
    dmi_wr(A_CMD, aam_cmd(1'b0, 3'd2, 1'b0, 1'b1));
    wait_cmd(e);
    chk(e == 3'd3, "access fault: cmderr 3");
    clr_cmderr();
    dmi_wr(A_CMD, aam_cmd(1'b1, 3'd2, 1'b0, 1'b0));
    wait_cmd(e);
    chk(e == 3'd2, "aamvirtual = 1 unsupported: cmderr 2");
    clr_cmderr();
    for (int sz = 0; sz <= ((XLEN == 64) ? 3 : 2); sz++) begin
      foreach (len[i]) begin
        // RV32: up to 31 ones; the hart model faults at and above 0xFFF0_0000.
        if (XLEN == 32 && len[i] > 31) continue;
        for (int mis = 0; mis < ((sz == 0) ? 1 : 2); mis++) begin
          a = (XLEN == 64) ? 64'h5A5A_0000_0000_0000 : 64'h5A5A_0000;
          for (int j = 0; j < 64; j++) begin
            if (j < len[i]) a[j] = 1'b1;
            else if (j == len[i]) a[j] = 1'b0;
          end
          // Negative entry: all ones below the sign bit, one 0 at bit z = sz - 1 - len.
          if (len[i] < 0)
            a = ((XLEN == 64) ? 64'h7FFF_FFFF_FFFF_FFFF : 64'h7FFF_FFFF) &
                ~(64'd1 << ((sz - 1 - len[i] > 30) ? 30 : sz - 1 - len[i]));
          // Aligned address: clear the bits below the size.
          if (mis == 0) a = (a >> sz) << sz;
          x = a + (64'd1 << sz);
          if (XLEN == 64) begin dmi_wr(A_DATA2, a[31:0]); dmi_wr(A_DATA3, a[63:32]); end
          else dmi_wr(A_DATA1, a[31:0]);
          dmi_wr(A_CMD, aam_cmd(1'b0, 3'(sz), 1'b1, 1'b0));
          wait_cmd(e);
          g = '0;
          dmi_rd((XLEN == 64) ? A_DATA2 : A_DATA1, v); g[31:0] = v;
          if (XLEN == 64) begin dmi_rd(A_DATA3, v); g[63:32] = v; end
          else x[63:32] = '0;
          chk(e == 0 && g == x, $sformatf("post-increment size %0d of %h: %h", sz, a, g));
        end
      end
    end
    resume_hart(0);
    repeat (50) @(posedge clk_dm);
    chk(hx[0][8] == s0 && hx[0][9] == s1,
        "s0 and s1 restored after Access Memory and a fault (DEC-028)");
  endtask

  // =============================================================================================
  // TC13 Authentication port, failed-attempt counter and auerr interrupt
  // Spec   : REQ-SEC-004..006, OP-016, WF-021
  // =============================================================================================
  task automatic tc13();
    logic [31:0] v;
    if (AUTH == 0) begin $display("SKIP TC13: PARA_AUTH_EN = 0"); chk(1, "skip"); return; end
    skip_auth = 1;
    activate();
    dmi_rd(A_DMSTS, v);
    chk(v[7] == 1'b0, "not authenticated after reset");
    dmi_wr(A_DATA0, 32'h77);
    dmi_rd(A_DATA0, v);
    chk(v == 0, "data0 blocked before authentication");
    dmi_rd(A_AUTHD, v);
    chk(v == 32'hC0DE_0042, "authdata returns the engine challenge");
    apb_wr(16'h14, 32'h4);
    wf_arm("WF-021", 40);
    dmi_wr(A_AUTHD, 32'h1234_0000);
    repeat (20) @(posedge clk_dm);
    apb_rd(16'hC, v);
    chk(v[15:0] == 16'd1, "fail_cnt = 1 after a wrong key");
    chk(int_rvdbg == 1'b1, "auerr interrupt");
    dmi_wr(A_AUTHD, 32'hA5A5_0001);
    repeat (40) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    chk(v[7] == 1'b1 && v[6] == 1'b0, "authenticated, authbusy 0");
    dmi_wr(A_DATA0, 32'h77);
    dmi_rd(A_DATA0, v);
    chk(v == 32'h77, "data0 accessible after authentication");
  endtask

  // =============================================================================================
  // TC14 DTM and DMI at the clock ratio set by +DMRATIO (1, 2, 4, 8 or 16; default about 16)
  // Spec   : REQ-IF-005, REQ-IF-007, REQ-PERF-001, REQ-CLK-002, TEST-002
  // Flow: dtmcs fields -> activate -> write and read back every data and program-buffer word,
  //       custom0/1 and sbaddress0 -> read-only registers -> 16 accesses with 2 Run-Test/Idle
  //       cycles: no busy answer when the ratio is 8 or more (REQ-PERF-001), otherwise the busy
  //       recovery (dmireset, more idle cycles) must deliver every value.
  // Method: values read back over DMI; the JTAG server counts busy answers.
  // =============================================================================================
  task automatic tc14();
    logic [31:0] v, c, w;
    int nb, nd, bad;
    nd = (XLEN / 32) * (1 + AMEM);
    $display("TC14 clock ratio %0d (CLK-DM half period %0.4f ns)", dm_ratio, dm_half);
    dtmcs_wr(32'd0, c);
    chk(c[3:0] == 4'd1 && c[9:4] == 6'd7, "dtmcs version 1, abits 7");
    chk(c[14:12] == 3'd2 && c[20:18] == 3'd0, "dtmcs idle 2, errinfo 0");
    activate();
    bad = 0;
    for (int i = 0; i < nd; i++) begin
      w = 32'h5A00_0000 ^ (32'(i) << 12) ^ 32'(dm_ratio);
      dmi_wr(7'(A_DATA0 + i), w); dmi_rd(7'(A_DATA0 + i), v);
      if (v !== w) bad++;
    end
    for (int i = 0; i < PB; i++) begin
      w = 32'hA500_0000 ^ (32'(i) << 8) ^ 32'(dm_ratio);
      dmi_wr(7'(A_PB0 + i), w); dmi_rd(7'(A_PB0 + i), v);
      if (v !== w) bad++;
    end
    chk(bad == 0, "every data and program-buffer word reads back what was written");
    dmi_wr(A_CUST0, 32'h0001_2345); dmi_rd(A_CUST0, v); w = v;
    dmi_wr(A_CUST1, 32'h0006_789A); dmi_rd(A_CUST1, v);
    chk(w == 32'h0001_2345 && v == 32'h0006_789A, "custom0 and custom1 read back");
    if (SBA != 0) begin
      dmi_wr(A_SBA0, 32'h8000_7770); dmi_rd(A_SBA0, v);
      chk(v == 32'h8000_7770, "sbaddress0 reads back");
    end
    dmi_rd(A_DMSTS, v);
    chk(v[3:0] == 4'd3, "dmstatus version 3");
    dmi_rd(A_ABSCS, v);
    chk(v[28:24] == 5'(PB) && v[3:0] == 4'(nd), "abstractcs progbufsize and datacount");
    nb = n_dmi_busy; bad = 0;
    dmi_idle = 2;
    for (int i = 0; i < 8; i++) begin
      w = 32'h3C00_0000 | (32'(dm_ratio) << 8) | 32'(i);
      dmi_wr(A_DATA0, w); dmi_rd(A_DATA0, v);
      if (v !== w) bad++;
    end
    chk(bad == 0, "16 accesses with 2 idle cycles deliver every value");
    if (dm_ratio >= 8)
      chk(n_dmi_busy == nb, "no busy answer with 2 idle cycles at ratio >= 8 (REQ-PERF-001)");
    else
      $display("TC14 ratio %0d < 8: %0d busy answers recovered by dmireset", dm_ratio, n_dmi_busy - nb);
  endtask

  // =============================================================================================
  // TC15 Resets of each domain at random times during DMI traffic
  // Spec   : REQ-CLK-001..003, REQ-RESET-001, DEC-005, TEST-032
  // Flow: 6 rounds, alternately i_rst_n_tck and i_rst_n_dm pulsed for 2 to 6 TCK cycles at a
  //       random time (100 to 1200 TCK cycles, random phase) while 12 DMI writes run (sbdata0 with
  //       auto-increment when SBA is built, data0 otherwise) -> TAP reset, dmireset, activate ->
  //       checks -> 4 new SBA writes.
  // Method: an access is acknowledged when its status is 0, no reset fell inside it and it ended
  //       before the reset (after a TAP reset the server is out of step until recovery). Bus
  //       writes are counted at the SBA subordinate. Every acknowledged write is performed
  //       exactly once, no value is written out of order or more often than it was sent, sbaddress0 advanced once per
  //       bus write (TCK reset); after recovery every access is performed once.
  // =============================================================================================
  int rst_inj_cnt = 0;
  task automatic inj_reset(input int kind, input int dly_tck, input int len);
    repeat (dly_tck) @(posedge clk_tck);
    #($urandom_range(19000, 0) / 1000.0);
    rst_inj_cnt++;
    $display("TC15 reset %s at %0t for %0d TCK cycles", (kind == 0) ? "i_rst_n_tck" : "i_rst_n_dm",
             $time, len);
    if (kind == 0) rst_n_tck = 0; else rst_n_dm = 0;
    repeat (len) @(posedge clk_tck);
    #($urandom_range(19000, 0) / 1000.0);
    if (kind == 0) rst_n_tck = 1; else rst_n_dm = 1;
  endtask

  task automatic tc15();
    logic [31:0] v, c, d, base;
    logic [31:0] vals [12];
    logic        ack [12];
    logic        pre [12];
    int          seen [12];
    int          rep [12];
    int          inj0, nw0, nbus, last, j, bad, lost, kind;
    for (int it = 0; it < 6; it++) begin
      kind = it % 2;
      activate();
      base = 32'h8000_4000 + 32'(it) * 32'h100;
      if (SBA != 0) begin
        dmi_wr(A_SBCS, 32'h0045_7000);          // sbaccess 32 bits, auto-increment, clear errors
        dmi_wr(A_SBA0, base);
      end
      inj0 = rst_inj_cnt; nw0 = n_sba_wr;
      tolerate_busy = 1;
      fork
        inj_reset(kind, $urandom_range(1200, 100), $urandom_range(6, 2));
        begin
          for (int k = 0; k < 12; k++) begin
            int r0, b0;
            r0 = rst_inj_cnt; b0 = n_dmi_busy;
            d = 32'hC0DE_0000 | (32'(it) << 8) | 32'(k);
            vals[k] = d;
            if (SBA != 0) dmi_wr(A_SBD0, d); else dmi_wr(A_DATA0, d);
            ack[k] = (rst_inj_cnt == r0) && (q_stat == 2'd0);
            pre[k] = (rst_inj_cnt == inj0);
            // A TAP reset between the two scans of an access returns the IR to IDCODE, so the
            // server can read a false busy and repeat a write that the DM has performed.
            rep[k] = (rst_inj_cnt != r0) ? n_dmi_busy - b0 : 0;
          end
        end
      join
      tolerate_busy = 0;
      // Recovery: TAP reset, dmireset, DM activation.
      wait (rst_n_tck && rst_n_dm);
      repeat (8) @(posedge clk_tck);
      jtag_tlr(); cur_ir = 5'h01; dmi_idle = 8;
      dtmcs_wr(32'h0001_0000, c);
      // The first accesses after a TRST-only reset are reads of known non-zero registers that differ,
      // so a stale response or a lost request is seen (TC18 fixes the sequence-bit phase).
      if (kind == 0) begin
        dmi_rd(A_DMCTL, v);
        chk(v == 32'h0000_0001, $sformatf("round %0d: first read after TRST returns dmcontrol", it));
        dmi_rd(A_ABSCS, v);
        chk(v[28:24] == 5'(PB) && v[3:0] != 4'd0,
            $sformatf("round %0d: second read after TRST returns abstractcs", it));
      end
      activate();
      chk(rst_inj_cnt == inj0 + 1, $sformatf("round %0d: one reset injected during the traffic", it));
      dmi_rd(A_DMSTS, v);
      chk(v[3:0] == 4'd3, $sformatf("round %0d: dmstatus readable after recovery", it));
      if (SBA != 0) begin
        nbus = n_sba_wr - nw0;
        foreach (seen[k]) seen[k] = 0;
        bad = 0; last = -1;
        for (int m = 0; m < nbus; m++) begin
          v = 32'(smem_rd(64'(base) + 64'(4 * m), 4));
          j = -1;
          for (int k = 0; k < 12; k++) if (vals[k] == v) j = k;
          if (j < 0 || j < last || (j == last && seen[j] > rep[j])) bad++;
          else begin seen[j]++; last = j; end
        end
        lost = 0;
        for (int k = 0; k < 12; k++)
          if (ack[k] && pre[k] && seen[k] != 1) lost++;
        if (bad != 0 || lost != 0) begin
          for (int k = 0; k < 12; k++)
            $display("TC15 round %0d write %0d value %h ack %0d before-reset %0d performed %0d repeats %0d",
                     it, k, vals[k], ack[k], pre[k], seen[k], rep[k]);
          for (int m = 0; m < nbus; m++)
            $display("TC15 round %0d bus word %0d = %h", it, m, 32'(smem_rd(64'(base) + 64'(4 * m), 4)));
        end
        chk(bad == 0, $sformatf("round %0d: %0d bus writes, no value twice or out of order", it, nbus));
        chk(lost == 0, $sformatf("round %0d: every acknowledged write performed exactly once", it));
        if (kind == 0) begin
          dmi_rd(A_SBA0, v);
          chk(v == base + 32'(4 * nbus), $sformatf("round %0d: sbaddress0 advanced once per bus write", it));
        end
        // After recovery: 4 writes, each performed once.
        base = base + 32'h80;
        nw0 = n_sba_wr;
        dmi_wr(A_SBCS, 32'h0045_7000);
        dmi_wr(A_SBA0, base);
        for (int k = 0; k < 4; k++) dmi_wr(A_SBD0, 32'h0B0B_0000 | 32'(k));
        repeat (20) @(posedge clk_dm);
        bad = 0;
        for (int k = 0; k < 4; k++)
          if (32'(smem_rd(64'(base) + 64'(4 * k), 4)) != (32'h0B0B_0000 | 32'(k))) bad++;
        dmi_rd(A_SBA0, v);
        chk(bad == 0 && n_sba_wr - nw0 == 4 && v == base + 32'd16,
            $sformatf("round %0d: after recovery 4 writes give 4 bus writes", it));
      end else begin
        bad = 0;
        for (int k = 0; k < 4; k++) begin
          dmi_wr(A_DATA0, 32'h0B0B_0000 | 32'(k)); dmi_rd(A_DATA0, v);
          if (v != (32'h0B0B_0000 | 32'(k))) bad++;
        end
        chk(bad == 0, $sformatf("round %0d: after recovery data0 accesses are exact", it));
      end
    end
  endtask

  // =============================================================================================
  // TC16 Ignored command write while cmderr is set, RESUME flag cleared by a hart reset
  // Spec   : REQ-FUNC-013, REQ-FUNC-018, ERR-002, OP-005, TOP 5.4 invariant 4, BUG-019, BUG-021
  // Flow: halt hart -> unsupported command (cmderr 2) -> command write B while cmderr = 2 (must be
  //       ignored) -> clear cmderr -> autoexecdata[0] -> data0 write re-runs the LAST accepted
  //       command (the unsupported one: cmderr 2, register untouched) -> B with cmderr 0 runs ->
  //       hold the hart, resumereq (RESUME flag set, no RESUMING) -> hart reset -> release ->
  //       halt again: the hart must stay halted (no stale RESUME flag).
  // Method: a0 (x10) of the hart model (s0/s1 are ROM scratch registers, DEC-028), abstractcs, dmstatus; RESUME flag probe in u_dm_ctrl.
  // =============================================================================================
  task automatic tc16();
    logic [31:0] v; logic [2:0] err; logic [63:0] x10a; int h;
    activate();
    h = hsel1();
    halt_hart(h);
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    // BUG-019: a command write while cmderr != 0 is ignored (REF-001 3.14.7).
    dmi_wr(A_CMD, 32'hFF00_0000);                           // cmdtype 255: unsupported
    wait_cmd(err);
    chk(err == 3'd2, "unsupported command gives cmderr 2");
    x10a = hx[h][10];
    dmi_wr(A_DATA0, 32'h5A5A_1234);
    dmi_wr(A_CMD, acc_reg(16'h100A, 1, XSZ, 0, 1, 0));    // B: write a0 (x10), must be ignored
    wait_cmd(err);
    chk(err == 3'd2, "command write while cmderr = 2 starts nothing, cmderr kept");
    chk((hx[h][10] & XM) == (x10a & XM), "ignored command did not write a0");
    clr_cmderr();
    dmi_wr(A_AUTO, 32'h1);                                  // autoexecdata[0]
    dmi_wr(A_DATA0, 32'h5A5A_1234);                         // re-runs the last accepted command
    wait_cmd(err);
    chk(err == 3'd2, "auto-execute re-ran the last accepted (unsupported) command, not B");
    chk((hx[h][10] & XM) == (x10a & XM), "a0 still unchanged after auto-execute");
    dmi_wr(A_AUTO, 32'h0);
    clr_cmderr();
    dmi_wr(A_CMD, acc_reg(16'h100A, 1, XSZ, 0, 1, 0));    // B again with cmderr = 0
    wait_cmd(err);
    chk(err == 3'd0 && (hx[h][10] & 64'hFFFF_FFFF) == 64'h5A5A_1234, "command B runs with cmderr 0");
    // BUG-021: a hart reset clears the RESUME flag of that hart.
    hold[h] = 1;                                            // hart cannot fetch: no RESUMING write
    dmi_wr(A_DMCTL, dmctl(h, 0, 1));                        // resumereq
    repeat (10) @(posedge clk_dm);
    chk(dut.u_dm_ctrl.reg_flag_resume[h] == 1'b1, "RESUME flag set, hart held before RESUMING");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h2000_0000);       // hartreset
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    hold[h] = 0;
    repeat (60) @(posedge clk_dm);
    chk(dut.u_dm_ctrl.reg_flag_resume[h] == 1'b0, "hart reset cleared the RESUME flag");
    dmi_rd(A_DMSTS, v);
    chk(v[11] == 1'b1 && v[9] == 1'b0, "hart runs after its reset");
    dmi_wr(A_DMCTL, 32'h1000_0001 | dmctl(h, 0, 0));        // ackhavereset
    halt_hart(h);
    repeat (100) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    chk(v[9] == 1'b1 && v[17] == 1'b0, "hart stays halted: no resume from a stale flag");
    resume_hart(h);
  endtask

  // =============================================================================================
  // TC17 Halt-on-reset while dmactive = 0, hgselect without external triggers, authdata not kept
  // Spec   : REQ-FUNC-009, REQ-SEC-001, TOP section 18, REF-001 3.14.2 and 3.14.17, BUG-020,
  //          BUG-022, BUG-023
  // Flow: setresethaltreq -> dmactive = 0 -> hart reset from outside the DM: no debug request,
  //       the hart runs -> dmactive = 1: no late halt, resethaltreq kept -> hart reset with
  //       dmactive = 1 halts the hart (positive control) -> hgselect write (reads 0 without
  //       external triggers) -> authdata write: the engine gets the word with the strobe and the
  //       port is 0 afterwards.
  // Method: hart debug request counted every CLK-DM cycle, dmstatus, dmcs2 read back,
  //         o_auth_wr_data and the word captured by the authentication model.
  // =============================================================================================
  task automatic tc17();
    logic [31:0] v; int h; int nreq;
    activate();
    h = hsel1();
    // BUG-020: no debug request while dmactive = 0.
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0008);       // setresethaltreq
    dmi_rd(A_DMSTS, v);
    chk(v[5] == 1'b1, "hasresethaltreq set");
    dmi_wr(A_DMCTL, 32'h0);                                // dmactive = 0
    dmi_rd(A_DMCTL, v);
    chk(v[0] == 1'b0, "dmactive = 0");
    nreq = 0;
    @(posedge clk_dm); ext_hart_rst[h] = 1; @(posedge clk_dm); ext_hart_rst[h] = 0;
    repeat (100) begin @(posedge clk_dm); if (dbg_req[h]) nreq++; end
    chk(nreq == 0, "no debug request after a hart reset while dmactive = 0");
    chk(hdbg[h] == 1'b0, "the hart runs after its reset (no debugger active)");
    activate();
    repeat (100) begin @(posedge clk_dm); if (dbg_req[h]) nreq++; end
    chk(nreq == 0, "no late halt when dmactive returns to 1");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    dmi_rd(A_DMSTS, v);
    chk(v[11] == 1'b1 && v[9] == 1'b0, "hart still running");
    chk(v[5] == 1'b1, "resethaltreq kept across dmactive = 0");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h1000_0000);       // ackhavereset
    @(posedge clk_dm); ext_hart_rst[h] = 1; @(posedge clk_dm); ext_hart_rst[h] = 0;
    wait_sts(9, 1, "hart reset with dmactive = 1 halts the hart (positive control)");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0004);       // clrresethaltreq
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h1000_0000);       // ackhavereset
    resume_hart(h);
    // BUG-022: hgselect is 0 when the DM has no external triggers.
    if (HG > 0) begin
      dmi_wr(A_DMCS2, 32'h0000_0001);
      dmi_rd(A_DMCS2, v);
      if (ET == 0) chk(v[0] == 1'b0, "hgselect reads 0 without external triggers");
      else         chk(v[0] == 1'b1, "hgselect = 1 with external triggers");
      dmi_wr(A_DMCS2, 32'h0);
    end
    // BUG-023: the authdata word is on o_auth_wr_data only with the strobe.
    if (AUTH != 0) begin
      dmi_wr(A_AUTHD, 32'hA5A5_0001);
      repeat (10) @(posedge clk_dm);
      chk(auth_q == 32'hA5A5_0001, "the engine received the authdata word with the strobe");
      chk(auth_wr_data == 32'h0, "o_auth_wr_data is 0 after the strobe (data not kept)");
      dmi_rd(A_DMSTS, v);
      chk(v[7] == 1'b1, "still authenticated");
    end
  endtask


  // =============================================================================================
  // TC18 TRST-only reset after an odd number of DMI accesses (BUG-026)
  // Spec   : REQ-IF-006, REQ-IF-007, REQ-RESET-001, DEC-005, CDC-001, CDC-002
  // Flow: (A) activate -> write and read data0 until the DTM sequence bit is 1 -> TRST pulse with
  //       the DM reset high -> TAP reset -> read dmcontrol; (B) the same with CLK-DM 20 times slower
  //       than TCK, then a data0 write and read.
  // Method: value and op status of the first accesses after the TRST pulse.
  // =============================================================================================
  task automatic tc18_trst();
    repeat (20) @(posedge clk_tck);
    $display("TC18 TRST pulse at %0t: DTM seq %0d, DM seq %0d", $time, dut.u_dtm.reg_req_seq,
             dut.u_dm_ctrl.reg_req_seq);
    rst_n_tck = 0; repeat (4) @(posedge clk_tck); rst_n_tck = 1;
    repeat (8) @(posedge clk_tck);
    jtag_tlr(); cur_ir = 5'h01;
  endtask

  task automatic tc18();
    logic [31:0] v, w; logic [1:0] st, stw;
    activate();
    dmi_wr(A_DATA0, 32'hAAAA_5555);
    dmi_rd(A_DATA0, v);
    if (dut.u_dtm.reg_req_seq == 1'b0) dmi_rd(A_DATA0, v);
    chk(dut.u_dtm.reg_req_seq == 1'b1, "A: odd number of DMI accesses before TRST");
    tc18_trst();
    dmi_idle = 8;
    dmi_rd(A_DMCTL, v); st = q_stat;
    $display("TC18A first read after TRST: dmcontrol = %h op %0d (expected 00000001 op 0)", v, st);
    chk(v == 32'h0000_0001 && st == 2'd0, "A: first DMI read after a TRST-only reset returns dmcontrol");
    dmi_rd(A_DMCTL, v);
    chk(v == 32'h0000_0001 && q_stat == 2'd0, "A: second DMI read after TRST returns dmcontrol");
    reset_all();
    activate();
    dm_half = 10.15 * 20.0;
    dmi_idle = 400;
    dmi_wr(A_DATA0, 32'h1111_1111);
    dmi_rd(A_DATA0, v);
    if (dut.u_dtm.reg_req_seq == 1'b0) dmi_rd(A_DATA0, v);
    chk(dut.u_dtm.reg_req_seq == 1'b1, "B: odd number of DMI accesses before TRST");
    tc18_trst();
    dmi_wr(A_DATA0, 32'h1234_5678); stw = q_stat;
    dmi_rd(A_DATA0, w); st = q_stat;
    $display("TC18B slow CLK-DM: write status %0d, data0 %h op %0d", stw, w, st);
    chk(stw == 2'd0 && w == 32'h1234_5678, "B: the write acknowledged after TRST is performed");
    // C: CLK-DM at 1/24 of TCK, both sequence-bit phases, first access after TRST is a read.
    dm_half = 10.15 * 24.0;
    dmi_idle = 480;
    for (int i = 0; i < 4; i++) begin
      dmi_wr(A_DATA0, 32'hC000_0001 + 32'(i));
      if (dut.u_dtm.reg_req_seq != i[0]) dmi_rd(A_DATA0, w);
      tc18_trst();
      dmi_rd(A_DMCTL, v);
      chk(v == 32'h0000_0001 && q_stat == 2'd0, $sformatf("C%0d: first read after TRST at ratio 1/24", i));
      dmi_rd(A_DATA0, w);
      chk(w == 32'hC000_0001 + 32'(i), $sformatf("C%0d: data0 kept over TRST at ratio 1/24", i));
    end
    dm_half = 0.625; dmi_idle = 8;
  endtask

  // =============================================================================================
  // TC19 Fault on the primary gate register of the hardened gate (BUG-027)
  // Spec   : REQ-SEC-008, DEC-022, TOP section 18
  // Flow: enable closed -> force u_sec.reg_gate = 1 -> DMI write and read of data0 -> release.
  // Method: o_sec_gate and o_sec_alarm every CLK-DM cycle; data0 read value. CFG-ALT only.
  // =============================================================================================
  logic tc_mon = 0;
  int   tc_open = 0, tc_open_alarm = 0, tc_ndm = 0, tc_hrst = 0;
  always @(posedge clk_dm) if (tc_mon) begin
    if (dut.u_sec.o_sec_gate) tc_open++;
    if (dut.u_sec.o_sec_gate && sec_alarm) tc_open_alarm++;
    if (ndmreset) tc_ndm++;
    if (|hart_rst_req) tc_hrst++;
  end

  task automatic tc19();
    logic [31:0] v;
    if (HARD == 0) begin $display("TC19 needs PARA_GATE_HARDEN = 1: nothing to check"); return; end
    activate();
    dmi_wr(A_DATA0, 32'h0000_0000);
    debug_en = 4'h0;
    repeat (20) @(posedge clk_dm);
    chk(dut.u_sec.o_sec_gate == 1'b0 && sec_alarm == 1'b0, "gate closed, no alarm before the fault");
    tc_open = 0; tc_open_alarm = 0; tc_mon = 1;
    force dut.u_sec.reg_gate = 1'b1;
    dmi_wr(A_DATA0, 32'h5EC0_0001);
    dmi_rd(A_DATA0, v);
    release dut.u_sec.reg_gate;
    repeat (5) @(posedge clk_dm);
    tc_mon = 0;
    $display("TC19 fault on reg_gate: alarm %0d, gate open %0d cycles, %0d with the alarm; data0 %h",
             sec_alarm, tc_open, tc_open_alarm, v);
    chk(sec_alarm == 1'b1, "the non-complementary pair sets the alarm");
    chk(tc_open_alarm == 0, "o_sec_gate is 0 while the alarm is set");
    chk(v != 32'h5EC0_0001, "no DMI write is served while the gate must be closed");
  endtask

  // =============================================================================================
  // TC20 Closed-to-closed changes of the hardened enable (BUG-028)
  // Spec   : REQ-SEC-007, CDC-003
  // Flow: 400 pairs of enable changes 0000 -> 1111 -> 0000 at random phase. Meaningful on the
  //       metastability branch (run with +AFIFO_MSYNC_WIN_PCT=100); CFG-ALT only.
  // Method: count gate openings and cycles where the synchronized enable is 1010.
  // =============================================================================================
  task automatic tc20();
    int n_rise, n_mix;
    logic prev;
    if (HARD == 0) begin $display("TC20 needs PARA_GATE_HARDEN = 1: nothing to check"); return; end
    activate();
    debug_en = 4'h0;
    repeat (20) @(posedge clk_dm);
    n_rise = 0; n_mix = 0; prev = 0;
    fork
      begin
        for (int i = 0; i < 400; i++) begin
          #($urandom_range(1250, 0) / 1000.0); debug_en = 4'hF;
          repeat ($urandom_range(8, 4)) @(posedge clk_dm);
          #($urandom_range(1250, 0) / 1000.0); debug_en = 4'h0;
          repeat ($urandom_range(8, 4)) @(posedge clk_dm);
        end
      end
      begin
        repeat (400 * 20) begin
          @(posedge clk_dm);
          if (dut.u_sec.w_debug_en_sync == 4'hA) n_mix++;
          if (dut.u_sec.o_sec_gate && !prev) n_rise++;
          prev = dut.u_sec.o_sec_gate;
        end
      end
    join
    $display("TC20 800 enable changes: synchronized 1010 in %0d cycles, gate opened %0d times, alarm %0d",
             n_mix, n_rise, sec_alarm);
    chk(n_rise == 0, "the gate never opens while 1010 is never applied");
    debug_en = 4'hA;
    repeat (20) @(posedge clk_dm);
    chk(dut.u_sec.o_sec_gate == 1'b1, "the gate opens with a stable 1010 (positive control)");
  endtask

  // =============================================================================================
  // TC21 Reset of the command hart while the command waits in GO (BUG-029)
  // Spec   : ERR-019, TOP 5.4 invariant 3
  // Flow: setresethaltreq -> halt -> hold the hart fetch -> Access Register write of a0 (GO) ->
  //       hartreset -> release -> the hart halts again on reset.
  // Method: abstractcs, FSM cmd, GO flag and a0 of the hart model.
  // =============================================================================================
  task automatic tc21();
    logic [31:0] cs; int h;
    activate();
    h = hsel1();
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0008);
    halt_hart(h);
    hold[h] = 1;
    dmi_wr(A_DATA0, 32'h0BAD_C0DE);
    dmi_wr(A_CMD, acc_reg(16'h100A, 1, XSZ, 0, 1, 0));
    repeat (10) @(posedge clk_dm);
    chk(dut.u_dm_ctrl.reg_fsm_cmd_current_state == 2'b01 && dut.u_dm_ctrl.reg_flag_go[h] == 1'b1,
        "command waits in GO with the GO flag set");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h2000_0000);
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    hold[h] = 0;
    repeat (300) @(posedge clk_dm);
    dmi_rd(A_ABSCS, cs);
    $display("TC21 after the hart reset: FSM cmd %0d, GO flag %0d, busy %0d, cmderr %0d, halted %0d, a0 %h",
             dut.u_dm_ctrl.reg_fsm_cmd_current_state, dut.u_dm_ctrl.reg_flag_go[h], cs[12], cs[10:8],
             hdbg[h], hx[h][10]);
    chk(cs[12] == 1'b0 && cs[10:8] == 3'd3, "the command ends with cmderr 3 after the hart reset");
    chk(hx[h][10][31:0] != 32'h0BAD_C0DE, "the stale command did not run on the reset hart");
    clr_cmderr();
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h1000_0004);       // ackhavereset, clrresethaltreq
  endtask

  // =============================================================================================
  // TC22 abstractcs write while busy (BUG-030)
  // Spec   : REF-001 3.14.6, REQ-FUNC-016, ERR-003
  // Flow: halt -> hold the hart fetch -> command (busy) -> write abstractcs = 0 -> release -> end;
  //       then the same with cmderr already 2: a W1C write while busy must not clear it.
  // Method: cmderr after the command.
  // =============================================================================================
  task automatic tc22();
    logic [2:0] err; int h;
    activate();
    h = hsel1();
    halt_hart(h);
    hold[h] = 1;
    dmi_wr(A_DATA0, 32'h0000_1234);
    dmi_wr(A_CMD, acc_reg(16'h100A, 1, XSZ, 0, 1, 0));
    repeat (10) @(posedge clk_dm);
    chk(dut.u_dm_ctrl.reg_fsm_cmd_current_state != 2'b00, "command busy");
    dmi_wr(A_ABSCS, 32'h0000_0000);
    hold[h] = 0;
    wait_cmd(err);
    $display("TC22 abstractcs write while busy: cmderr %0d (expected 1)", err);
    chk(err == 3'd1, "an abstractcs write while busy sets cmderr 1");
    clr_cmderr();
    wait_cmd(err);
    chk(err == 3'd0, "cmderr cleared by W1C while idle");
    resume_hart(h);
  endtask

  // =============================================================================================
  // TC23 dmcontrol writes with dmactive = 0 and other fields set (BUG-031)
  // Spec   : REF-001 3.14.2, section 7.3 RST-SOFT-DM
  // Flow: {dmactive 0, ndmreset 1}; activate; {dmactive 0, hartreset 1}; activate;
  //       {dmactive 0, setresethaltreq 1}.
  // Method: ndmreset and hart reset request counted every CLK-DM cycle; resethaltreq probe.
  // =============================================================================================
  task automatic tc23();
    int h;
    activate();
    h = hsel1();
    tc_ndm = 0; tc_hrst = 0; tc_mon = 1;
    dmi_wr(A_DMCTL, 32'h0000_0002);
    repeat (40) @(posedge clk_dm);
    activate();
    dmi_wr(A_DMCTL, (dmctl(h, 0, 0) & ~32'h1) | 32'h2000_0000);
    repeat (40) @(posedge clk_dm);
    tc_mon = 0;
    activate();
    dmi_wr(A_DMCTL, (dmctl(h, 0, 0) & ~32'h1) | 32'h0000_0008);
    repeat (5) @(posedge clk_dm);
    $display("TC23 dmactive = 0 writes: ndmreset %0d cycles, hart reset request %0d cycles, resethaltreq[%0d] %0d",
             tc_ndm, tc_hrst, h, dut.u_dm_ctrl.reg_resethaltreq[h]);
    chk(tc_ndm == 0, "a dmactive = 0 write does not pulse ndmreset");
    chk(tc_hrst == 0, "a dmactive = 0 write does not pulse a hart reset request");
    chk(dut.u_dm_ctrl.reg_resethaltreq[h] == 1'b0, "a dmactive = 0 write does not set resethaltreq");
    activate();
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h1000_0004);       // ackhavereset, clrresethaltreq
  endtask

  // =============================================================================================
  // TC24 Halted hart that becomes unavailable (BUG-032)
  // Spec   : REQ-FUNC-004, REQ-FUNC-011, REF-001 haltsum0
  // Flow: halt -> i_sts_hart_unavailable = 1 -> read dmstatus and haltsum0 -> unavailable = 0 ->
  //       read again -> resume.
  // Method: dmstatus anyhalted/allhalted/anyunavail/allunavail and haltsum0 bit of the hart.
  // =============================================================================================
  task automatic tc24();
    logic [31:0] v, s; int h;
    activate();
    h = hsel1();
    halt_hart(h);
    sts_unavail[h] = 1'b1;
    repeat (10) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    dmi_rd(A_HSUM0, s);
    $display("TC24 halted + unavailable: anyhalted %0d allhalted %0d anyunavail %0d allunavail %0d haltsum0 %h",
             v[8], v[9], v[12], v[13], s);
    chk(v[12] == 1'b1 && v[13] == 1'b1, "the hart is reported unavailable");
    chk(v[8] == 1'b0 && v[9] == 1'b0, "an unavailable hart is not reported halted in dmstatus");
    chk(s[h] == 1'b0, "an unavailable hart is not reported halted in haltsum0");
    sts_unavail[h] = 1'b0;
    repeat (10) @(posedge clk_dm);
    dmi_rd(A_DMSTS, v);
    dmi_rd(A_HSUM0, s);
    chk(v[9] == 1'b1 && s[h] == 1'b1, "halted again once available (positive control)");
    resume_hart(h);
  endtask

  // =============================================================================================
  // TC25 Split write port latency (BUG-034, REQ-FUNC-002, DEC-025, DEC-027)
  // Flow   : one 64-bit W beat to data0/data1 with both lanes strobed -> cycle of the W handshake
  //          and of the data0 and data1 updates
  // Check  : both lanes reach data0 and data1 2 CLK-DM cycles after the W handshake; with
  //          PARA_DMEM_WR_SPLIT = 1 lane 0, decoded in the stall cycle, takes 1 cycle
  // =============================================================================================
  task automatic tc25();
    logic [DW-1:0] b [16]; logic [DW/8-1:0] s [16]; logic [1:0] r;
    int c, hs_c, d0_c, d1_c;
    logic [31:0] d0, d1;
    if (DW != 64) begin $display("SKIP TC25: needs a 64-bit debug memory port"); chk(1, "skip"); return; end
    activate();
    mgr_lock = 1;
    repeat (10) @(posedge clk_dm);
    d0 = dut.u_dm_ctrl.reg_data[0]; d1 = dut.u_dm_ctrl.reg_data[1];
    b[0] = DW'(64'h2222_2222_1111_1111); s[0] = '1;
    hs_c = -1; d0_c = -1; d1_c = -1;
    fork
      u_mgr.burst_wr(64'h3C0, 0, 3'd3, 2'b01, b, s, r);
      begin
        c = 0;
        repeat (200) begin
          @(negedge clk_dm); c++;
          if (hs_c < 0 && dut.u_dm_mem.w_w_hs) hs_c = c;
          if (d0_c < 0 && dut.u_dm_ctrl.reg_data[0] != d0) d0_c = c;
          if (d1_c < 0 && dut.u_dm_ctrl.reg_data[1] != d1) d1_c = c;
        end
      end
    join
    $display("TC25 split=%0d hs=%0d data0=%0d data1=%0d", `CFG_WR_SPLIT, hs_c, d0_c, d1_c);
    chk(r == 2'b00 && hs_c > 0, "the W beat is accepted");
    chk(dut.u_dm_ctrl.reg_data[0] == 32'h1111_1111 && dut.u_dm_ctrl.reg_data[1] == 32'h2222_2222,
        "both lanes written");
    chk(d1_c == hs_c + 2, "lane 1 reaches data1 2 cycles after the W handshake (DEC-027)");
    chk(d0_c == hs_c + ((`CFG_WR_SPLIT != 0) ? 1 : 2),
        "lane 0 reaches data0 2 cycles after the W handshake, 1 with the split port (DEC-025)");
    mgr_lock = 0;
  endtask

  // =============================================================================================
  // TC26 dtmhardreset clears the captured address and data (BUG-035, REQ-IF-005)
  // Flow   : dmstatus read (non-zero data) -> dtmhardreset -> nop dmi scan
  // Check  : the nop scan captures address 0 and data 0
  // =============================================================================================
  task automatic tc26();
    logic [31:0] v, c;
    activate();
    dmi_rd(A_DMSTS, v);
    chk(v != 32'd0 && dut.u_dtm.reg_req_addr == A_DMSTS, "positive control: last address and data held");
    dtmcs_wr(32'h0002_0000, c);
    dmi_acc(7'd0, 32'd0, 2'd0, v);
    chk(v == 32'd0, "data captured after dtmhardreset is 0");
    chk(dut.u_dtm.reg_req_addr == 7'd0, "address captured after dtmhardreset is 0");
    dmi_rd(A_DMSTS, v);
    chk(v != 32'd0, "next read after dtmhardreset works");
  endtask

  // =============================================================================================
  // TC27 hgwrite with hgselect = 1 and no external triggers (BUG-036, REF-001 3.14.17)
  // Flow   : dmcs2 = {group 1, hgwrite 1, hgselect 1} -> dmcs2 read -> restore group 0
  // Check  : the write acts as hgselect = 0: the selected hart moves to halt group 1
  // =============================================================================================
  task automatic tc27();
    logic [31:0] v;
    if (HG == 0 || ET != 0) begin $display("SKIP TC27: needs halt groups and no external triggers"); chk(1, "skip"); return; end
    activate();
    dmi_wr(A_DMCS2, {25'd0, 5'd1, 1'b1, 1'b1});
    dmi_rd(A_DMCS2, v);
    chk(v[0] == 1'b0, "hgselect reads 0 without external triggers");
    chk(v[6:2] == 5'd1, "hgwrite with hgselect = 1 moves the selected hart to group 1");
    dmi_wr(A_DMCS2, {25'd0, 5'd0, 1'b1, 1'b0});
    dmi_rd(A_DMCS2, v);
    chk(v[6:2] == 5'd0, "positive control: hgselect = 0 write moves it back to group 0");
  endtask

  // =============================================================================================
  // TC28 Event word written without byte 0 (BUG-037, TOP section 9)
  // Flow   : harts running -> byte write of 0 to 0x101 (HALTED word, byte 1 only)
  // Check  : no hart event; no hart reports halted
  // =============================================================================================
  task automatic tc28();
    logic [DW-1:0] b [16]; logic [DW/8-1:0] s [16]; logic [1:0] r; logic [31:0] v;
    int ev;
    activate();
    mgr_lock = 1;
    repeat (10) @(posedge clk_dm);
    b[0] = '0; s[0] = (DW/8)'(2);
    ev = 0;
    fork
      u_mgr.burst_wr(64'h101, 0, 3'd0, 2'b01, b, s, r);
      repeat (200) begin
        @(negedge clk_dm);
        if (dut.u_dm_mem.o_mem_halted || dut.u_dm_mem.o_mem_going || dut.u_dm_mem.o_mem_resuming ||
            dut.u_dm_mem.o_mem_exception) ev++;
      end
    join
    chk(r == 2'b00, "byte write to the HALTED word answers OKAY");
    chk(ev == 0, "a write without byte 0 raises no hart event");
    dmi_rd(A_DMSTS, v);
    chk(v[8] == 1'b0, "no hart reports halted (anyhalted = 0)");
    mgr_lock = 0;
  endtask

  // =============================================================================================
  // TC29 Unused FSM sba encoding during a drain (BUG-038, TOP 10.1 FSM sba)
  // Flow   : SBA read that times out -> DRAIN with the counter at 0 -> clear sberror -> the SBA
  //          state shows the unused code 6 for one cycle (forced), then DRAIN again
  // Check  : the unused code behaves as IDLE: no second timeout, sberror stays 0; the drain ends;
  //          the unused codes of FSM cmd and FSM dmi do not report busy
  // =============================================================================================
  // State injection of TC29 in FSM sba, in a generate block because CFG-MIN has no u_sba.
  // tc29_inj: 1 = unused code 6; 2 = DRAIN again, with the AR-done flag of the interrupted read
  // (the unused code clears it as IDLE does; the DUT itself never returns from there to DRAIN).
  int   tc29_inj = 0;
  logic tc29_drain_zero;
  generate
    if (SBA != 0) begin : gen_tc29
      assign tc29_drain_zero = dut.gen_sba.u_sba.w_drain & dut.gen_sba.u_sba.reg_to_en &
                               dut.gen_sba.u_sba.reg_to_zero;
      always @(tc29_inj) begin
        case (tc29_inj)
          1: force dut.gen_sba.u_sba.reg_fsm_sba_current_state =
                   type(dut.gen_sba.u_sba.reg_fsm_sba_current_state)'(3'd6);
          2: begin
            force dut.gen_sba.u_sba.reg_fsm_sba_current_state =
                  type(dut.gen_sba.u_sba.reg_fsm_sba_current_state)'(3'd5);
            force dut.gen_sba.u_sba.reg_ar_done = 1'b1;
          end
          default: begin
            release dut.gen_sba.u_sba.reg_fsm_sba_current_state;
            release dut.gen_sba.u_sba.reg_ar_done;
          end
        endcase
      end
    end else begin : gen_no_tc29
      assign tc29_drain_zero = 1'b0;
    end
  endgenerate

  task automatic tc29();
    logic [31:0] cs;
    activate();
    repeat (100) @(posedge clk_tck);
    @(negedge clk_dm);
    force dut.u_dm_ctrl.reg_fsm_cmd_current_state = type(dut.u_dm_ctrl.reg_fsm_cmd_current_state)'(2'd3);
    @(posedge clk_dm); #0.1;
    chk(dut.u_dm_ctrl.w_busy == 1'b0, "unused FSM cmd code does not report busy");
    release dut.u_dm_ctrl.reg_fsm_cmd_current_state;
    @(posedge clk_tck);
    force dut.u_dtm.reg_fsm_dmi_current_state = type(dut.u_dtm.reg_fsm_dmi_current_state)'(2'd3);
    @(negedge clk_tck); #0.1;
    chk(dut.u_dtm.w_dmi_outstanding == 1'b0, "unused FSM dmi code does not report a request");
    release dut.u_dtm.reg_fsm_dmi_current_state;
    repeat (4) @(posedge clk_tck);
    dmi_rd(A_DMSTS, cs);
    chk(cs[3:0] == 4'd3, "DMI access after the unused codes works");
    if (SBA == 0) begin $display("SKIP TC29 part 2: PARA_SBA_EN = 0"); return; end
    dmi_wr(A_CUST1, 32'd60);
    sba_hang_cycles = 40000;
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 17'd0});
    dmi_wr(A_SBA0, 32'hD000_0000);
    repeat (400) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd1 && cs[21] == 1'b1, "positive control: timeout, drain in progress");
    dmi_wr(A_SBCS, {9'd0, 1'b0, 2'b00, 3'd2, 2'b00, 3'd7, 12'd0});
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd0 && cs[21] == 1'b1, "sberror cleared during the drain");
    @(negedge clk_dm);
    chk(tc29_drain_zero, "DRAIN with the timeout counter at 0");
    tc29_inj = 1;
    @(negedge clk_dm);
    tc29_inj = 2;
    @(negedge clk_dm);
    tc29_inj = 0;
    repeat (10) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[14:12] == 3'd0, "unused SBA state code raises no sberror");
    repeat (42000) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[21] == 1'b0, "drain finished");
    dmi_wr(A_SBCS, {9'd0, 1'b1, 2'b00, 3'd2, 2'b00, 3'd7, 12'd0});
    sba_hang_cycles = 400;
    dmi_wr(A_CUST1, 32'hFFFF_FFFF);
  endtask

  // =============================================================================================
  // TC30 sbaccess written while sbbusy = 1 (BUG-039, REF-001 3.14.22)
  // Flow   : 32-bit read with autoincrement held in the address phase -> sbcs.sbaccess = 3 while
  //          busy -> wait for completion
  // Check  : sbaddress advances by 4, sbdata1 keeps its value, sbdata0 has the read data
  // =============================================================================================
  task automatic tc30();
    logic [31:0] v, cs;
    if (SBA == 0 || DW != 64) begin $display("SKIP TC30: needs SBA and a 64-bit bus"); chk(1, "skip"); return; end
    activate();
    dmi_wr(A_CUST1, 32'hFFFF_FFFF);
    smem_wr(64'hC000_1000, 64'h8765_4321_1234_5678, 8);
    sba_addr_hold = 20000;
    dmi_wr(A_SBD1, 32'h5A5A_5A5A);
    dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 1'b1, 16'd0});
    if (AW > 32) dmi_wr(A_SBA1, 32'd0);
    dmi_wr(A_SBA0, 32'hC000_1000);
    dmi_wr(A_SBCS, {11'd0, 1'b0, 3'd3, 1'b1, 16'd0});
    dmi_rd(A_SBCS, cs);
    chk(cs[21] == 1'b1 && cs[19:17] == 3'd3, "sbaccess = 3 written while sbbusy = 1");
    repeat (21000) @(posedge clk_dm);
    dmi_rd(A_SBCS, cs);
    chk(cs[21] == 1'b0 && cs[14:12] == 3'd0 && cs[22] == 1'b0, "access completed without error");
    dmi_rd(A_SBA0, v);
    chk(v == 32'hC000_1004, "sbaddress advances by the size the access started with (4)");
    dmi_rd(A_SBD1, v);
    chk(v == 32'h5A5A_5A5A, "sbdata1 is not overwritten by a 32-bit read");
    sba_addr_hold = 0;
    dmi_wr(A_SBCS, {12'd0, 3'd2, 17'd0});
    dmi_rd(A_SBD0, v);
    chk(v == 32'h1234_5678, "sbdata0 holds the 32-bit read data");
  endtask

  // TC32 code sweep and register faults of the hardened gate (REQ-SEC-007, REQ-SEC-008, TEST-036,
  // TEST-037): 16 enable codes, 16 i_auth_ok codes, and faults on both gate registers, the lock
  // code (all 14 illegal codes) and the alarm register, with a gated DMI access after each.
  task automatic tc32_access(input logic open, input logic [31:0] d, input string what);
    logic [31:0] v, s;
    dmi_wr(A_DATA0, d);
    dmi_rd(A_DATA0, v);
    dmi_rd(A_DMSTS, s);
    chk(v == (open ? d : 32'h0) && s[7] == open,
        $sformatf("%s: %s", what, open ? "authenticated, data0 served" : "not authenticated, data0 blocked"));
  endtask

  task automatic tc32();
    if (HARD == 0) begin $display("SKIP TC32: PARA_GATE_HARDEN = 0"); chk(1, "skip"); return; end
    // A: enable codes, each entered from the previous code; 1010 is the positive control.
    activate();
    for (int c = 0; c < 16; c++) begin
      debug_en = GW'(c);
      repeat (20) @(posedge clk_dm);
      chk(dut.u_sec.o_sec_gate == (c == 10), $sformatf("enable code %b: gate state", 4'(c)));
      if (c == 10) activate();
      tc32_access(c == 10, 32'hE0AB_0000 | 32'(c), $sformatf("enable code %b", 4'(c)));
    end
    chk(sec_alarm == 1'b0, "enable codes do not set the alarm");
    // B: authentication codes.
    debug_en = GW'(GOPEN);
    repeat (20) @(posedge clk_dm);
    if (AUTH != 0) begin
      auth_ovr_en = 1'b1;
      for (int c = 0; c < 16; c++) begin
        auth_ovr = 4'(c);
        repeat (20) @(posedge clk_dm);
        if (c == 10) dmi_wr(A_DMCTL, 32'h1);
        tc32_access(c == 10, 32'hA0C0_0000 | 32'(c), $sformatf("i_auth_ok code %b", 4'(c)));
      end
      auth_ovr_en = 1'b0;
    end
    // C: 0 reg_gate_n open, 1 reg_gate_n closed, 2 reg_gate open, 3 reg_gate closed, 4 alarm,
    // 5 to 18 the illegal lock codes.
    for (int k = 0; k < 19; k++) begin
      reset_all();
      activate();
      if (k == 1 || k == 3) begin debug_en = '0; repeat (20) @(posedge clk_dm); end
      chk(sec_alarm == 1'b0 && dut.u_sec.o_sec_gate == !(k == 1 || k == 3),
          $sformatf("fault %0d: alarm 0 and expected gate before the fault", k));
      inj_kind = (k < 2) ? 0 : (k < 4) ? 1 : (k == 4) ? 3 : 2;
      inj_code = (k < 9) ? 4'(k - 4) : (k < 5 + 14) ? 4'(k - 3) : 4'h0;
      inj_req = 1'b1; repeat (6) @(posedge clk_dm); inj_req = 1'b0;
      chk(sec_alarm == 1'b1 && dut.u_sec.o_sec_gate == 1'b0,
          $sformatf("fault %0d (kind %0d, code %b): alarm set, gate closed", k, inj_kind, inj_code));
      debug_en = GW'(GOPEN);
      repeat (20) @(posedge clk_dm);
      tc32_access(1'b0, 32'hFA00_0000 | 32'(k), $sformatf("fault %0d", k));
    end
  endtask

`ifdef CFG_ASYNC
  // =============================================================================================
  // TC31 NoC reset during accesses through the asynchronous wrapper (HDS 6.6, CFG_ASYNC builds)
  // =============================================================================================
  task automatic noc_reset_pulse();
    @(posedge clk_noc) noc_rst_req <= 1; repeat (3) @(posedge clk_noc); noc_rst_req <= 0;
    wait (!rst_n_noc); wait (rst_n_noc);
  endtask
  task automatic tc31();
    logic [31:0] v, cs, idv; logic [2:0] e; logic [63:0] x; int h, n0;
    logic [31:0] ad;
    activate();
    apb_rd(16'h0000, idv);
    // SBA cut in each phase: address held off (0xC) and response pending (0xD), read and write. The
    // DM time-out is off, so only the SLVERR of the wrapper (sberror 7) can end the access.
    if (SBA != 0) begin
      dmi_wr(A_CUST1, 32'd0);
      sba_hang_cycles = 1000000; sba_addr_hold = 1000000;
      for (int k = 0; k < 4; k++) begin
        ad = {k[1] ? 4'hC : 4'hD, 28'h000_0040};
        dmi_wr(A_SBCS, {9'd0, 1'b1, 1'b0, ~k[0], 3'd2, 2'b00, 3'd7, 12'd0});
        dmi_wr(A_SBA0, ad);
        if (k[0]) dmi_wr(A_SBD0, 32'h1357_2468);
        repeat (300) @(posedge clk_dm);
        dmi_rd(A_SBCS, cs);
        chk(cs[21] == 1'b1 && cs[14:12] == 3'd0, $sformatf("SBA case %0d open before the NoC reset", k));
        noc_reset_pulse();
        repeat (200) @(posedge clk_dm);
        dmi_rd(A_SBCS, cs);
        chk(cs[21] == 1'b0 && cs[14:12] == 3'd7, $sformatf("SBA case %0d ends with sberror 7", k));
        dmi_wr(A_SBCS, {9'd0, 1'b1, 1'b0, 1'b0, 3'd2, 2'b00, 3'd7, 12'd0});
        dmi_wr(A_SBA0, 32'h8000_6000 + 32'(4 * k));
        dmi_wr(A_SBD0, 32'hC0DE_0000 + 32'(k));
        dmi_wr(A_SBCS, {11'd0, 1'b1, 3'd2, 17'd0});
        dmi_wr(A_SBA0, 32'h8000_6000 + 32'(4 * k));
        dmi_rd(A_SBCS, cs); dmi_wr(A_SBCS, 32'h0); dmi_rd(A_SBD0, v);
        chk(cs[14:12] == 3'd0 && v == 32'hC0DE_0000 + 32'(k), "SBA works after the NoC reset");
      end
      sba_hang_cycles = 400; sba_addr_hold = 0;
      dmi_wr(A_CUST1, 32'hFFFF_FFFF);
    end
    // ndmreset at random points while the halted hart polls the debug memory: the hart halts again
    // when it leaves reset, and register access works.
    h = hsel1();
    halt_hart(h);
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0008);
    for (int k = 0; k < 12; k++) begin
      n0 = n_noc_rst;
      repeat ($urandom_range(60, 0)) @(posedge clk_noc);
      dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0002);
      repeat ($urandom_range(40, 1)) @(posedge clk_dm);
      dmi_wr(A_DMCTL, dmctl(h, 0, 0));
      wait_sts(9, 1, "hart halts after ndmreset");
      chk(n_noc_rst > n0, "ndmreset reset the NoC");
      reg_wr(16'h1009, XSZ, 64'hA5A5_0000_1234_0000 + 64'(k), e);
      chk(e == 3'd0, "register write after ndmreset");
      reg_rd(16'h1009, XSZ, x, e);
      chk(e == 3'd0 && (x & XM) == ((64'hA5A5_0000_1234_0000 + 64'(k)) & XM), "register read after ndmreset");
    end
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0004);
    // APB read cut by a NoC reset: the next read returns its own data.
    for (int k = 0; k < 10; k++) begin
      fork
        apb_rd(16'h0004, v);
        begin repeat (k) @(posedge clk_noc); noc_reset_pulse(); end
      join
      apb_rd(16'h0000, v);
      chk(v == idv, "APB read after a cut read");
    end
  endtask
`endif

  // ---------------------------------------------------------------------------------------------
  // Test runner and final report
  // ---------------------------------------------------------------------------------------------
`ifdef CFG_ASYNC
  localparam int NTEST = 32;
`else
  localparam int NTEST = 31;
`endif
  string tests [NTEST] = '{"TC01", "TC02", "TC03", "TC04", "TC05", "TC06", "TC07", "TC08", "TC09",
                        "TC10", "TC11", "TC12", "TC13", "TC14", "TC15", "TC16", "TC17", "TC18",
                        "TC19", "TC20", "TC21", "TC22", "TC23", "TC24",
                        "TC25", "TC26", "TC27", "TC28", "TC29", "TC30", "TC32"
`ifdef CFG_ASYNC
                        , "TC31"
`endif
                        };
  task automatic run_one(input string t);
    cur_test = t; t_chk = 0; t_err = 0;
    reset_all();
    $display("TEST-START %s at %0t", t, $time);
    case (t)
      "TC01": tc01(); "TC02": tc02(); "TC03": tc03(); "TC04": tc04(); "TC05": tc05();
      "TC06": tc06(); "TC07": tc07(); "TC08": tc08(); "TC09": tc09(); "TC10": tc10();
      "TC11": tc11(); "TC12": tc12(); "TC13": tc13(); "TC14": tc14(); "TC15": tc15(); "TC16": tc16(); "TC17": tc17();
      "TC18": tc18(); "TC19": tc19(); "TC20": tc20(); "TC21": tc21(); "TC22": tc22(); "TC23": tc23();
      "TC24": tc24();
      "TC25": tc25(); "TC26": tc26(); "TC27": tc27(); "TC28": tc28(); "TC29": tc29(); "TC30": tc30();
      "TC32": tc32();
`ifdef CFG_ASYNC
      "TC31": tc31();
`endif
      default: begin $display("CHECK-FAIL unknown test %s", t); n_err++; end
    endcase
    $display("TEST-END %s %s checks=%0d failures=%0d", t, (t_err == 0) ? "PASS" : "FAIL", t_chk, t_err);
  endtask
  task automatic run_tests(input string name);
    if (name == "ALL") foreach (tests[i]) run_one(tests[i]);
    else run_one(name);
  endtask

  // Required assertions of this configuration (R-025): every assertion of an interface that the
  // configuration builds; J10/J11/A18/A19 are progress markers and count too.
  task automatic finish_report();
    int af, ne, tot;
    af = 0; ne = 0; tot = 0;
    for (int i = 1; i <= 22; i++) begin
      $display("ASSERT J%0d hits=%0d fails=%0d", i, u_chk_jtag.hit[i], u_chk_jtag.fail[i]);
      af += u_chk_jtag.fail[i]; tot++; if (u_chk_jtag.hit[i] == 0) ne++;
    end
    for (int i = 1; i <= 22; i++) begin
      $display("ASSERT D%0d hits=%0d fails=%0d", i, u_chk_dmem.hit[i], u_chk_dmem.fail[i]);
      af += u_chk_dmem.fail[i]; tot++; if (u_chk_dmem.hit[i] == 0) ne++;
    end
    for (int i = 1; i <= 22; i++) begin
      $display("ASSERT S%0d hits=%0d fails=%0d", i, u_chk_sba.hit[i], u_chk_sba.fail[i]);
      af += u_chk_sba.fail[i]; tot++; if (SBA != 0 && u_chk_sba.hit[i] == 0) ne++;
    end
    for (int i = 1; i <= 20; i++) begin
      $display("ASSERT A%0d hits=%0d fails=%0d", i, u_chk_apb.hit[i], u_chk_apb.fail[i]);
      af += u_chk_apb.fail[i]; tot++; if (u_chk_apb.hit[i] == 0) ne++;
    end
    for (int i = 1; i <= 8; i++) begin
      $display("ASSERT M%0d hits=%0d fails=%0d", i, u_chk_dmi.hit[i], u_chk_dmi.fail[i]);
      af += u_chk_dmi.fail[i]; tot++; if (u_chk_dmi.hit[i] == 0) ne++;
    end
`ifdef CFG_ASYNC
    for (int i = 1; i <= 22; i++) begin
      $display("ASSERT ND%0d hits=%0d fails=%0d", i, u_chk_dmem_noc.hit[i], u_chk_dmem_noc.fail[i]);
      $display("ASSERT NS%0d hits=%0d fails=%0d", i, u_chk_sba_noc.hit[i], u_chk_sba_noc.fail[i]);
      af += u_chk_dmem_noc.fail[i] + u_chk_sba_noc.fail[i]; tot += 2;
      if (i <= 20) begin
        $display("ASSERT NA%0d hits=%0d fails=%0d", i, u_chk_apb_noc.hit[i], u_chk_apb_noc.fail[i]);
        af += u_chk_apb_noc.fail[i]; tot++;
      end
    end
`endif
    if (test_name != "ALL") ne = 0;
    $display("SUMMARY test=%s checks=%0d check_failures=%0d assertions=%0d", test_name, n_chk, n_err, tot);
    $display("assertion failures: %0d, assertions never exercised: %0d", af, ne);
    $display("RESULT: %s", (n_err == 0 && af == 0 && ne == 0) ? "PASS" : "FAIL");
  endtask
