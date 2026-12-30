`timescale 1ns/1ps
// ------------------------------------------------------------------------------------------------
// File    : tb_rvdbg_dtm_err.sv
// Purpose : Unit testbench of m_rvdbg_dtm for DEC-040: DMI address width and failed DMI response.
//           u_net has PARA_DMI_ABITS = 12 and PARA_DMI_ERR_EN = 1, u_def has the default parameters.
//           A response model answers each request after a chosen number of TCK cycles with a chosen
//           op, so a failure can arrive at any cycle around a dmireset.
// Run     : python run_sim.py dtm
// ------------------------------------------------------------------------------------------------
module tb_rvdbg_dtm_err;
  localparam int IR_DTMCS = 5'h10, IR_DMI = 5'h11;
  logic tck = 0, trst_n = 0, dmi_rst_n = 0, tms = 1, tdi = 0;
  logic tdo_n, tdo_d, req_n, req_d;
  logic [46:0] rq_n;
  logic [41:0] rq_d;
  logic [34:0] rs_n = '0, rs_d = '0;
  logic [1:0]  resp_op = 0;      // op of the next responses
  int          resp_dly = 2;     // TCK cycles from request to response
  int          cnt = -1, nreq = 0, errors = 0, checks = 0;
  bit          sel_d = 0;        // 0 scans u_net, 1 scans u_def
  logic [31:0] mem [4096];

  always #10 tck = ~tck;

  m_rvdbg_dtm #(.PARA_IDCODE (32'h1), .PARA_DMI_ABITS (12), .PARA_DMI_ERR_EN (1)) u_net (
    .i_clk_tck (tck), .i_rst_n_tck (trst_n), .i_rst_n_dmi (dmi_rst_n), .i_jtag_tms (tms), .i_jtag_tdi (tdi),
    .o_jtag_tdo (tdo_n), .o_jtag_tdo_oe (), .o_dmi_req (req_n), .o_dmi_req_data (rq_n), .i_dmi_resp_data (rs_n));
  m_rvdbg_dtm u_def (
    .i_clk_tck (tck), .i_rst_n_tck (trst_n), .i_rst_n_dmi (dmi_rst_n), .i_jtag_tms (tms), .i_jtag_tdi (tdi),
    .o_jtag_tdo (tdo_d), .o_jtag_tdo_oe (), .o_dmi_req (req_d), .o_dmi_req_data (rq_d), .i_dmi_resp_data (rs_d));

  // Response model of u_net: a 4096-word memory. u_def gets the same op one cycle after its request.
  always @(posedge tck) begin
    if (req_n) begin
      nreq <= nreq + 1; cnt <= resp_dly;
    end else if (cnt > 0) cnt <= cnt - 1;
    if (cnt == 0) begin
      cnt <= -1;
      if (rq_n[1:0] == 2 && resp_op == 0) mem[rq_n[45:34]] <= rq_n[33:2];
      rs_n <= {rq_n[46], (rq_n[1:0] == 1 && resp_op == 0) ? mem[rq_n[45:34]] : 32'h0, resp_op};
    end
    if (req_d) rs_d <= {rq_d[41], 32'h5A5A_0001, resp_op};
  end

  task automatic ck(input logic [63:0] got, exp, input string what);
    checks++;
    if (got !== exp) begin errors++; $display("CHECK-FAIL %0t %s: got %h expected %h", $time, what, got, exp); end
  endtask

  task automatic clk(input logic m, d, output logic q);
    @(negedge tck); #1 tms = m; tdi = d; #8 q = sel_d ? tdo_d : tdo_n; @(posedge tck);
  endtask

  // Scan of n bits, starting and ending in Run-Test/Idle, then idle cycles.
  task automatic scan(input bit ir, input int n, input logic [63:0] v, input int idle, output logic [63:0] q);
    logic b;
    q = '0;
    clk(1, 0, b); if (ir) clk(1, 0, b); clk(0, 0, b); clk(0, 0, b);
    for (int i = 0; i < n; i++) begin clk(i == n - 1, v[i], b); q[i] = b; end
    clk(1, 0, b); clk(0, 0, b);
    repeat (idle) clk(0, 0, b);
  endtask

  int ir_now = -1;
  task automatic dr(input int ir, n, input logic [63:0] v, input int idle, output logic [63:0] q);
    logic [63:0] x;
    if (ir_now != ir) scan(1, 5, ir, 0, x);
    ir_now = ir;
    scan(0, n, v, idle, q);
  endtask

  task automatic dtmcs(input logic [31:0] v, output logic [31:0] q);
    logic [63:0] x; dr(IR_DTMCS, 32, v, 0, x); q = x[31:0];
  endtask

  task automatic dmi(input logic [1:0] op, input logic [11:0] a, input logic [31:0] d, input int idle,
                     output logic [1:0] rop, output logic [31:0] rd);
    logic [63:0] x;
    if (sel_d) dr(IR_DMI, 41, {23'd0, a[6:0], d, op}, idle, x);
    else       dr(IR_DMI, 46, {18'd0, a, d, op}, idle, x);
    rop = x[1:0]; rd = x[33:2];
  endtask

  logic [1:0] op, op2; logic [31:0] d, cs; logic b; int n0;

  initial begin
    repeat (4) @(posedge tck); trst_n = 1; dmi_rst_n = 1;
    repeat (6) clk(1, 0, b); clk(0, 0, b);

    // 1. dtmcs fields and address width
    dtmcs(0, cs); ck(cs, 32'h0000_20C1, "u_net dtmcs: abits 12, idle 2, version 1");
    sel_d = 1; dtmcs(0, cs); ck(cs, 32'h0000_2071, "u_def dtmcs: abits 7"); sel_d = 0;
    dmi(2, 12'hA5C, 32'hCAFE_0001, 6, op, d); ck({rq_n[45:34], rq_n[33:0]}, {12'hA5C, 32'hCAFE_0001, 2'd2}, "request fields");
    dmi(2, 12'h25C, 32'hCAFE_0002, 6, op, d); ck(op, 0, "write good");
    dmi(1, 12'hA5C, 0, 6, op, d);
    dmi(1, 12'h25C, 0, 6, op, d); ck({op, d}, {2'd0, 32'hCAFE_0001}, "read 0xA5C, all address bits used");
    dmi(0, 0, 0, 0, op, d); ck({op, d}, {2'd0, 32'hCAFE_0002}, "read 0x25C");

    // 2. a failed access: sticky, later operations ignored, dmireset clears it, no false failure after
    resp_op = 2; dmi(1, 12'h111, 0, 6, op, d); resp_op = 0;
    dmi(0, 0, 0, 0, op, d); ck(op, 2, "failure reported");
    n0 = nreq; dmi(2, 12'h25C, 32'h0, 6, op, d); ck(op, 2, "failure is sticky"); ck(nreq, n0, "operation ignored while sticky");
    dtmcs(32'h1_0000, cs); ck(cs[11:10], 2, "dmistat = 2");
    dtmcs(0, cs); ck(cs[11:10], 0, "dmireset cleared a failure that was read");
    dmi(1, 12'h25C, 0, 6, op, d); ck(op, 0, "the scan of the next access shows no old failure");
    dmi(0, 0, 0, 0, op, d); ck({op, d}, {2'd0, 32'hCAFE_0002}, "next access good, ignored write had no effect");

    resp_op = 2; dmi(1, 12'h111, 0, 6, op, d); resp_op = 0;   // a dtmcs capture alone does not count
    dtmcs(32'h1_0000, cs); ck(cs[11:10], 2, "failure in dtmcs");
    dmi(0, 0, 0, 0, op, d); ck(op, 2, "kept until a dmi scan has shown it");
    dtmcs(32'h1_0000, cs); dmi(0, 0, 0, 0, op, d); ck(op, 0, "cleared after the dmi scan");

    // 3. failure around the dmireset of an earlier busy, at every cycle of the scans
    for (int k = 40; k < 230; k++) begin
      resp_op = 2; resp_dly = k; dmi(1, 12'h222, 0, 0, op, d);
      dmi(1, 12'h333, 0, 0, op2, d);              // too early: busy, or the failure when it is already there
      dtmcs(32'h1_0000, cs);                      // the debugger clears the busy
      for (int i = 0; i < 6; i++) begin dmi(0, 0, 0, 2, op, d); if (op != 3) break; dtmcs(32'h1_0000, cs); end
      if (op2 == 2) ck(op, 0, "failure was read in dmi before the clear");
      else ck(op, 2, $sformatf("failure after %0d cycles is not lost", k));
      dtmcs(32'h1_0000, cs); dtmcs(0, cs); ck(cs[11:10], 0, "clear after read");
    end

    // 4. dtmhardreset drops a failure in flight and clears one that was not read
    resp_dly = 120; dmi(1, 12'h444, 0, 0, op, d); dtmcs(32'h2_0000, cs); repeat (140) clk(0, 0, b);
    dmi(0, 0, 0, 0, op, d); ck(op, 0, "dropped failure is not reported");
    resp_dly = 2; dmi(1, 12'h444, 0, 6, op, d); dtmcs(32'h2_0000, cs);
    dmi(0, 0, 0, 0, op, d); ck(op, 0, "dtmhardreset clears a failure");

    // 5. TRST* keeps the failure (DEC-035), the DMI reset clears it
    dmi(1, 12'h444, 0, 6, op, d); @(negedge tck) trst_n = 0; repeat (2) @(posedge tck); trst_n = 1; ir_now = -1;
    repeat (6) clk(1, 0, b); clk(0, 0, b); dmi(0, 0, 0, 0, op, d); ck(op, 2, "failure survives TRST*");
    @(negedge tck) dmi_rst_n = 0; repeat (2) @(posedge tck); dmi_rst_n = 1; rs_n = '0; rs_d = '0;
    dmi(0, 0, 0, 0, op, d); ck(op, 0, "DMI reset clears the failure");

    // 6. default parameters: op 2 of a response is not used, as before DEC-040
    sel_d = 1; ir_now = -1; dmi(1, 12'h011, 0, 6, op, d);
    dmi(0, 0, 0, 0, op, d); ck({op, d}, {2'd0, 32'h5A5A_0001}, "u_def ignores op 2");
    dtmcs(0, cs); ck(cs[11:10], 0, "u_def dmistat stays 0");

    $display("%0d checks, %0d errors", checks, errors);
    $display("RESULT: %s", errors == 0 ? "PASS" : "FAIL");
    $finish;
  end
  initial begin #20ms $display("RESULT: FAIL (timeout)"); $finish; end
endmodule
