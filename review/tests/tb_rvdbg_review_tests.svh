  // =============================================================================================
  // Review tests of the 2026-12-22 implementation review (approved plan T1-T4). Each check states
  // the behaviour the specification (or REF-001) requires; a CHECK-FAIL confirms the potential bug.
  // =============================================================================================

  // ---- T1 / PB-01: TRST-only reset after an odd number of DMI accesses ------------------------
  task automatic trst_only_pulse();
    repeat (20) @(posedge clk_tck);
    $display("TR01 TRST pulse at %0t: DTM seq %0d, DM seq %0d", $time, dut.u_dtm.reg_req_seq,
             dut.u_dm_ctrl.reg_req_seq);
    rst_n_tck = 0; repeat (4) @(posedge clk_tck); rst_n_tck = 1;
    repeat (8) @(posedge clk_tck);
    jtag_tlr(); cur_ir = 5'h01;
  endtask

  task automatic tr01();
    logic [31:0] v, w; logic [1:0] st, stw;
    // Variant A: CLK-DM at the default 800 MHz, first access after TRST is a read.
    activate();
    dmi_wr(A_DATA0, 32'hAAAA_5555);
    dmi_rd(A_DATA0, v);
    if (dut.u_dtm.reg_req_seq == 1'b0) dmi_rd(A_DATA0, v);       // make the access count odd
    chk(dut.u_dtm.reg_req_seq == 1'b1, "TR01A: odd number of DMI accesses before TRST");
    trst_only_pulse();
    dmi_idle = 8;
    dmi_rd(A_DMCTL, v); st = q_stat;
    $display("TR01A first read after TRST: dmcontrol = %h op %0d (expected 00000001 op 0)", v, st);
    chk(v == 32'h0000_0001 && st == 2'd0, "TR01A: first DMI read after a TRST-only reset returns dmcontrol (PB-01)");
    dmi_rd(A_DMCTL, v);
    $display("TR01A second read after TRST: dmcontrol = %h op %0d", v, q_stat);
    // Variant B: CLK-DM 20 times slower than TCK, first access after TRST is a write.
    reset_all();
    activate();
    dm_half = 10.15 * 20.0;
    dmi_idle = 400;
    dmi_wr(A_DATA0, 32'h1111_1111);
    dmi_rd(A_DATA0, v);
    if (dut.u_dtm.reg_req_seq == 1'b0) dmi_rd(A_DATA0, v);
    chk(dut.u_dtm.reg_req_seq == 1'b1, "TR01B: odd number of DMI accesses before TRST");
    trst_only_pulse();
    dmi_wr(A_DATA0, 32'h1234_5678); stw = q_stat;
    dmi_rd(A_DATA0, w); st = q_stat;
    $display("TR01B slow CLK-DM: write status %0d, data0 read back %h op %0d (expected 12345678)", stw, w, st);
    chk(stw == 2'd0 && w == 32'h1234_5678, "TR01B: write acknowledged after TRST is performed (PB-01)");
    dm_half = 0.625; dmi_idle = 8;
  endtask

  // ---- T2a / PB-02: fault on reg_gate while the gate must be closed ---------------------------
  logic tr_mon = 0;
  int   tr_open = 0, tr_open_alarm = 0;
  always @(posedge clk_dm) if (tr_mon) begin
    if (dut.u_sec.o_sec_gate) tr_open++;
    if (dut.u_sec.o_sec_gate && sec_alarm) tr_open_alarm++;
  end

  task automatic tr02();
    logic [31:0] v;
    if (HARD == 0) begin $display("TR02 needs PARA_GATE_HARDEN = 1: skipped"); return; end
    activate();
    dmi_wr(A_DATA0, 32'h0000_0000);
    debug_en = 4'h0;                                       // close the gate by the enable
    repeat (20) @(posedge clk_dm);
    chk(dut.u_sec.o_sec_gate == 1'b0 && sec_alarm == 1'b0, "TR02: gate closed, no alarm before the fault");
    tr_open = 0; tr_open_alarm = 0; tr_mon = 1;
    force dut.u_sec.reg_gate = 1'b1;                       // persistent fault on the primary rail
    dmi_wr(A_DATA0, 32'h5EC0_0001);
    dmi_rd(A_DATA0, v);
    release dut.u_sec.reg_gate;
    repeat (5) @(posedge clk_dm);
    tr_mon = 0;
    $display("TR02 fault on reg_gate: alarm %0d, o_sec_gate=1 for %0d cycles, of which %0d with the alarm set; data0 read %h",
             sec_alarm, tr_open, tr_open_alarm, v);
    chk(sec_alarm == 1'b1, "TR02: the non-complementary pair sets the alarm");
    chk(tr_open_alarm == 0, "TR02: o_sec_gate is 0 while the alarm is set (REQ-SEC-008, PB-02)");
    chk(v != 32'h5EC0_0001, "TR02: no DMI write is served while the gate must be closed (PB-02)");
  endtask

  // ---- T2b / PB-03: closed-to-closed changes of i_ctrl_debug_en (meta branch, window 100 %) --
  task automatic tr02b();
    int n_rise, n_alarm, n_mix;
    logic prev;
    if (HARD == 0) begin $display("TR02B needs PARA_GATE_HARDEN = 1: skipped"); return; end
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
    n_alarm = sec_alarm;
    $display("TR02B 800 transitions 0000<->1111: synchronized value 1010 seen %0d cycles, gate opened %0d times, alarm %0d",
             n_mix, n_rise, n_alarm);
    chk(n_rise == 0, "TR02B: the gate never opens while 1010 is never applied (REQ-SEC-007, PB-03)");
  endtask

  // ---- T3 / PB-04: hart reset of the command hart while the command waits in GO --------------
  task automatic tr03();
    logic [31:0] cs; logic [2:0] err; int h;
    activate();
    h = hsel1();
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0008);       // setresethaltreq
    halt_hart(h);
    hold[h] = 1;                                           // the hart cannot fetch: no GOING write
    dmi_wr(A_DATA0, 32'h0BAD_C0DE);
    dmi_wr(A_CMD, acc_reg(16'h100A, 1, XSZ, 0, 1, 0));    // write a0
    repeat (10) @(posedge clk_dm);
    chk(dut.u_dm_ctrl.reg_fsm_cmd_current_state == 2'b01 && dut.u_dm_ctrl.reg_flag_go[h] == 1'b1,
        "TR03: command waits in GO with the GO flag set");
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h2000_0000);       // hartreset
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
    hold[h] = 0;
    repeat (300) @(posedge clk_dm);
    dmi_rd(A_ABSCS, cs);
    $display("TR03 after the hart reset: FSM cmd %0d, GO flag %0d, busy %0d, cmderr %0d, hart halted %0d, a0 %h",
             dut.u_dm_ctrl.reg_fsm_cmd_current_state, dut.u_dm_ctrl.reg_flag_go[h], cs[12], cs[10:8],
             hdbg[h], hx[h][10]);
    chk(cs[12] == 1'b0 && cs[10:8] == 3'd3, "TR03: the command ends with cmderr 3 after the hart reset (ERR-019, PB-04)");
    chk(hx[h][10][31:0] != 32'h0BAD_C0DE, "TR03: the stale command did not run on the reset hart (PB-04)");
  endtask

  // ---- T4 / PB-05 and PB-06 -----------------------------------------------------------------
  int tr_ndm = 0, tr_hrst = 0;
  always @(posedge clk_dm) if (tr_mon) begin
    if (ndmreset) tr_ndm++;
    if (|hart_rst_req) tr_hrst++;
  end

  task automatic tr04();
    logic [31:0] cs, v; logic [2:0] err; int h;
    activate();
    h = hsel1();
    // PB-05: abstractcs write while busy.
    halt_hart(h);
    hold[h] = 1;
    dmi_wr(A_DATA0, 32'h0000_1234);
    dmi_wr(A_CMD, acc_reg(16'h100A, 1, XSZ, 0, 1, 0));
    repeat (10) @(posedge clk_dm);
    chk(dut.u_dm_ctrl.reg_fsm_cmd_current_state != 2'b00, "TR04: command busy");
    dmi_wr(A_ABSCS, 32'h0000_0000);
    hold[h] = 0;
    wait_cmd(err);
    $display("TR04 abstractcs write while busy: cmderr %0d after completion (REF-001 3.14.6 expects 1)", err);
    chk(err == 3'd1, "TR04: an abstractcs write while busy sets cmderr 1 (REF-001 3.14.6, PB-05)");
    clr_cmderr();
    resume_hart(h);
    // PB-06: dmcontrol writes with dmactive = 0 and other fields set.
    tr_ndm = 0; tr_hrst = 0; tr_mon = 1;
    dmi_wr(A_DMCTL, 32'h0000_0002);                        // dmactive 0, ndmreset 1
    repeat (40) @(posedge clk_dm);
    activate();
    dmi_wr(A_DMCTL, (dmctl(h, 0, 0) & ~32'h1) | 32'h2000_0000);   // dmactive 0, hartreset 1
    repeat (40) @(posedge clk_dm);
    tr_mon = 0;
    activate();
    dmi_wr(A_DMCTL, (dmctl(h, 0, 0) & ~32'h1) | 32'h0000_0008);   // dmactive 0, setresethaltreq 1
    repeat (5) @(posedge clk_dm);
    $display("TR04 dmactive = 0 writes: ndmreset high %0d cycles, hart reset request high %0d cycles, resethaltreq[%0d] = %0d",
             tr_ndm, tr_hrst, h, dut.u_dm_ctrl.reg_resethaltreq[h]);
    chk(tr_ndm == 0, "TR04: a dmactive = 0 write does not pulse ndmreset (REF-001 3.14.2, PB-06)");
    chk(tr_hrst == 0, "TR04: a dmactive = 0 write does not pulse a hart reset request (PB-06)");
    chk(dut.u_dm_ctrl.reg_resethaltreq[h] == 1'b0, "TR04: a dmactive = 0 write does not set resethaltreq (PB-06)");
    activate();
    dmi_wr(A_DMCTL, dmctl(h, 0, 0) | 32'h0000_0004);       // clrresethaltreq
  endtask
