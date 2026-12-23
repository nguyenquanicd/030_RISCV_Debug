// -----------------------------------------------------------------------------------------------
// Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system, verification
// Author  : Nguyen Quan and Claude (user)
// File    : tb_rvdbg_checkers.sv
// Purpose : Protocol assertions with hit counting (R-024, R-025). Each check is sampled at the
//           clock edge of its interface; "hit" counts the cycles in which the antecedent held, and
//           a failing consequent prints ASSERT-FAIL. tb_rvdbg_top prints every count at the end.
//           - tb_chk_jtag : IEEE 1149.1 TAP rules on TDO/TDO_OE with a reference TAP FSM (J01-J22)
//           - tb_chk_axi_sub : AXI4 subordinate rules on the debug memory port (D01-D22)
//           - tb_chk_axi_mgr : AXI4 manager rules on the SBA port (S01-S22)
//           - tb_chk_apb : APB4 completer rules on the CSR port (A01-A20)
//           - tb_chk_dmi : DMI crossing rules between the DTM and the DM (M01-M08)
// -----------------------------------------------------------------------------------------------
`timescale 1ns/1ps

// SKIP[ID] = 1 disables assertion ID: the instances at the NoC ports of the asynchronous wrapper
// skip the assertions that fix a cycle count of m_rvdbg_top (they stay on at its own ports).
`define TB_CHK(ID, ANTE, CONS, MSG) \
  if ((ANTE) && !SKIP[ID]) begin \
    hit[ID] = hit[ID] + 1; \
    if (!(CONS)) begin fail[ID] = fail[ID] + 1; \
      if (fail[ID] < 5) $display("ASSERT-FAIL %s%0d at %0t: %s", PFX, ID, $time, MSG); end \
  end

// -----------------------------------------------------------------------------------------------
// JTAG TAP checker with a reference TAP state machine (REF-006 6.1, 5.1.1).
// -----------------------------------------------------------------------------------------------
module tb_chk_jtag #(parameter logic [31:0] IDCODE = 32'h1) (
  input logic       tck,
  input logic       trst_n,
  input logic       tms,
  input logic       tdi,
  input logic       tdo,
  input logic       tdo_oe,
  input logic [3:0] dut_state,
  input logic [4:0] dut_ir
);
  localparam string PFX = "J";
  localparam logic [31:0] SKIP = 0;
  int hit [1:22];
  int fail [1:22];
  logic [3:0] st, st_q;
  logic [4:0] ir_ref;
  logic       tdo_p, oe_p;
  int         shift_n;
  logic [31:0] cap;
  // State encoding of m_rvdbg_dtm (classic 1149.1 encoding).
  localparam logic [3:0] TLR = 4'hF, RTI = 4'hC, SDR = 4'h7, CDR = 4'h6, SHDR = 4'h2,
                         E1DR = 4'h1, PDR = 4'h3, E2DR = 4'h0, UDR = 4'h5, SIR = 4'h4,
                         CIR = 4'hE, SHIR = 4'hA, E1IR = 4'h9, PIR = 4'hB, E2IR = 4'h8, UIR = 4'hD;

  function automatic logic [3:0] nxt(input logic [3:0] s, input logic m);
    case (s)
      TLR: return m ? TLR : RTI;   RTI: return m ? SDR : RTI;
      SDR: return m ? SIR : CDR;   CDR: return m ? E1DR : SHDR;
      SHDR: return m ? E1DR : SHDR; E1DR: return m ? UDR : PDR;
      PDR: return m ? E2DR : PDR;  E2DR: return m ? UDR : SHDR;
      UDR: return m ? SDR : RTI;   SIR: return m ? TLR : CIR;
      CIR: return m ? E1IR : SHIR; SHIR: return m ? E1IR : SHIR;
      E1IR: return m ? UIR : PIR;  PIR: return m ? E2IR : PIR;
      E2IR: return m ? UIR : SHIR; default: return m ? SDR : RTI;
    endcase
  endfunction

  initial begin
    for (int i = 1; i <= 22; i++) begin hit[i] = 0; fail[i] = 0; end
    st = TLR; ir_ref = 5'h01; tdo_p = 0; oe_p = 0; shift_n = 0;
  end

  // Rising edge: reference FSM and state comparison.
  always @(posedge tck or negedge trst_n) begin
    if (!trst_n) begin
      st = TLR; ir_ref = 5'h01;
    end else begin
      st_q = st;
      `TB_CHK(1, 1'b1, dut_state == st, "DUT TAP state differs from the reference before the edge")
      `TB_CHK(2, st == TLR, dut_ir == 5'h01, "IR is IDCODE in Test-Logic-Reset")
      `TB_CHK(3, st == SHIR || st == SHDR, tdo_oe, "TDO_OE is 1 in a shift state")
      `TB_CHK(4, st == E1IR || st == E1DR || st == UIR || st == UDR, !tdo_oe, "TDO_OE is 0 after the shift (Exit1, Update)")
      `TB_CHK(5, st == RTI || st == TLR || st == PDR || st == PIR, !tdo_oe, "TDO_OE is 0 outside the shift states")
      `TB_CHK(6, !$isunknown(tms), !$isunknown(tdo_oe), "TDO_OE is known")
      `TB_CHK(7, tdo_oe, !$isunknown(tdo), "TDO is known while enabled")
      `TB_CHK(8, st == SHIR && shift_n == 0, tdo == 1'b1, "first Shift-IR bit is 1 (capture 01, REF-006 6.1.1)")
      `TB_CHK(9, st == SHIR && shift_n == 1, tdo == 1'b0, "second Shift-IR bit is 0")
      `TB_CHK(10, st == UIR, 1'b1, "Update-IR reached")
      `TB_CHK(11, st == UDR, 1'b1, "Update-DR reached")
      `TB_CHK(12, st == TLR && tms, nxt(st, tms) == TLR, "TMS = 1 keeps Test-Logic-Reset")
      `TB_CHK(13, st == SHDR && ir_ref == 5'h01 && shift_n < 32, tdo == IDCODE[shift_n], "IDCODE bit")
      `TB_CHK(14, st == SHDR && ir_ref == 5'h1F && shift_n == 0, tdo == 1'b0, "BYPASS captures 0")
      `TB_CHK(15, st == SHDR && ir_ref == 5'h10 && shift_n < 4, tdo == (shift_n == 0), "dtmcs.version = 1")
      `TB_CHK(16, st == SHDR && ir_ref == 5'h10 && shift_n >= 4 && shift_n < 10, tdo == (shift_n == 4 || shift_n == 5 || shift_n == 6), "dtmcs.abits = 7")
      `TB_CHK(17, st == SHDR && ir_ref == 5'h10 && shift_n >= 12 && shift_n < 15, tdo == (shift_n == 13), "dtmcs.idle = 2")
      `TB_CHK(18, st == SHDR && ir_ref == 5'h10 && shift_n >= 18 && shift_n < 32, tdo == 1'b0, "dtmcs reserved bits are 0")
      `TB_CHK(19, st == E1DR && ir_ref == 5'h11, shift_n == 41, "every dmi scan shifts 41 bits")
      `TB_CHK(20, (st == SHDR || st == SHIR), dut_state == st, "shift state of the DUT")
      // Next state and IR update.
      if (st == SHIR || st == SHDR) begin
        if (st == SHIR) cap = {tdi, cap[31:1]};
        shift_n++;
      end else if (st == CDR || st == CIR) begin
        // Only Capture starts a new shift: Exit1, Pause and Exit2 keep the register (REF-006).
        shift_n = 0;
      end
      if (st == UIR) ir_ref = cap[31:27];
      st = nxt(st, tms);
      if (st == TLR) ir_ref = 5'h01;
    end
  end

  // Falling edge: TDO and TDO_OE change only here (REF-006 3.5.1). An asynchronous TAP reset
  // may change them at any time (REF-006 3.5.1 and 5.3), so a cycle with a reset assertion since
  // the last falling edge is not checked (TEST-032, BUG-016 analysis).
  logic rst_seen = 1'b0;
  always @(negedge trst_n) rst_seen = 1'b1;
  always @(posedge tck) begin
    `TB_CHK(21, !rst_seen, tdo == tdo_p, "TDO changed at the rising edge")
    `TB_CHK(22, !rst_seen, tdo_oe == oe_p, "TDO_OE changed at the rising edge")
  end
  always @(negedge tck) begin
    #0.1;
    tdo_p = tdo; oe_p = tdo_oe; rst_seen = !trst_n;
  end
endmodule

// -----------------------------------------------------------------------------------------------
// AXI4 subordinate checker on the debug memory port (REF-007 A3; section 6.3 of the TOP spec).
// -----------------------------------------------------------------------------------------------
module tb_chk_axi_sub #(parameter int DW = 64, parameter int AW = 64, parameter int IDW = 4,
                        parameter logic [31:0] SKIP = 0) (
  input logic           clk,
  input logic           rst_n,
  input logic [IDW-1:0] awid,
  input logic [AW-1:0]  awaddr,
  input logic [7:0]     awlen,
  input logic           awvalid,
  input logic           awready,
  input logic           wvalid,
  input logic           wready,
  input logic           wlast,
  input logic [IDW-1:0] bid,
  input logic [1:0]     bresp,
  input logic           bvalid,
  input logic           bready,
  input logic [IDW-1:0] arid,
  input logic [AW-1:0]  araddr,
  input logic [7:0]     arlen,
  input logic           arvalid,
  input logic           arready,
  input logic [IDW-1:0] rid,
  input logic [DW-1:0]  rdata,
  input logic [1:0]     rresp,
  input logic           rlast,
  input logic           rvalid,
  input logic           rready
);
  localparam string PFX = "D";
  int hit [1:22];
  int fail [1:22];
  logic           bv_q, rv_q, bwait_q, rwait_q;
  logic [IDW-1:0] bid_q, rid_q, awid_c, arid_c;
  logic [1:0]     bresp_q, rresp_q;
  logic [DW-1:0]  rdata_q;
  logic           rlast_q;
  int             rd_left, wr_left, rd_out, wr_out, ar_cyc, rd_first;
  logic           wr_aw_done;
  logic           lastw_q;

  initial begin
    for (int i = 1; i <= 22; i++) begin hit[i] = 0; fail[i] = 0; end
    rd_left = 0; wr_left = 0; rd_out = 0; wr_out = 0; wr_aw_done = 0; ar_cyc = -1; rd_first = 0; lastw_q = 0;
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      `TB_CHK(17, 1'b1, !bvalid && !rvalid, "BVALID and RVALID are 0 in reset")
      rd_left = 0; wr_left = 0; rd_out = 0; wr_out = 0; wr_aw_done = 0; ar_cyc = -1;
      bwait_q = 0; rwait_q = 0;
    end else begin
      `TB_CHK(1, bwait_q, bvalid, "BVALID held until BREADY")
      `TB_CHK(2, bwait_q, bid == bid_q && bresp == bresp_q, "B payload stable while waiting")
      `TB_CHK(3, rwait_q, rvalid, "RVALID held until RREADY")
      `TB_CHK(4, rwait_q, rdata == rdata_q && rid == rid_q && rresp == rresp_q && rlast == rlast_q, "R payload stable while waiting")
      `TB_CHK(5, bvalid, bresp == 2'b00, "BRESP is OKAY (DEC-004)")
      `TB_CHK(6, rvalid, rresp == 2'b00, "RRESP is OKAY")
      `TB_CHK(7, bvalid && bready, bid == awid_c, "BID echoes AWID")
      `TB_CHK(8, rvalid && rready, rid == arid_c, "RID echoes ARID")
      `TB_CHK(9, rvalid && rready, rlast == (rd_left == 1), "RLAST on the last beat only")
      `TB_CHK(10, rvalid, rd_out > 0, "no R beat without an accepted AR")
      `TB_CHK(11, bvalid, wr_out > 0 && wr_left == 0, "no B before the last W beat")
      `TB_CHK(12, wvalid && wready, wr_aw_done, "W accepted only after AW")
      `TB_CHK(13, wvalid && wready, wr_left > 0, "no W beat beyond AWLEN + 1")
      `TB_CHK(14, 1'b1, !$isunknown({awready, wready, bvalid, arready, rvalid}), "handshake outputs known")
      `TB_CHK(15, awvalid && awready, !(arvalid && arready), "AR and AW not accepted in the same cycle")
      `TB_CHK(16, arvalid && arready, rd_out == 0 && wr_out == 0, "one transaction at a time")
      `TB_CHK(18, rvalid, !$isunknown(rdata), "RDATA known")
      `TB_CHK(19, lastw_q, bvalid, "BVALID in the cycle after the last W beat (WF-020)")
      `TB_CHK(20, rvalid && rd_first == 1, ar_cyc == 1, "first R beat one idle cycle after the AR handshake (WF-019)")
      `TB_CHK(21, awvalid && awready, rd_out == 0 && wr_out == 0, "AW accepted only when idle")
      `TB_CHK(22, bvalid, !$isunknown(bid), "BID known")
      // Bookkeeping.
      if (ar_cyc >= 0) ar_cyc++;
      if (rvalid && rd_first == 1) rd_first = 2;
      if (arvalid && arready) begin rd_left = arlen + 1; rd_out = 1; arid_c = arid; ar_cyc = 0; rd_first = 1; end
      if (rvalid && rready) begin rd_left--; if (rd_left == 0) begin rd_out = 0; ar_cyc = -1; end end
      if (awvalid && awready) begin wr_left = awlen + 1; wr_out = 1; awid_c = awid; wr_aw_done = 1; end
      lastw_q = wvalid && wready && (wr_left == 1);
      if (wvalid && wready) wr_left--;
      if (bvalid && bready) begin wr_out = 0; wr_aw_done = 0; end
      bwait_q = bvalid && !bready; bid_q = bid; bresp_q = bresp;
      rwait_q = rvalid && !rready; rid_q = rid; rresp_q = rresp; rdata_q = rdata; rlast_q = rlast;
    end
  end
endmodule

// -----------------------------------------------------------------------------------------------
// AXI4 manager checker on the SBA port (REF-007 A3; M04 spec).
// -----------------------------------------------------------------------------------------------
module tb_chk_axi_mgr #(parameter int DW = 64, parameter int AW = 64, parameter logic [2:0] PROT = 3'd1,
                        parameter logic [31:0] SKIP = 0) (
  input logic          clk,
  input logic          rst_n,
  input logic [AW-1:0] awaddr,
  input logic [7:0]    awlen,
  input logic [2:0]    awsize,
  input logic [1:0]    awburst,
  input logic [2:0]    awprot,
  input logic          awvalid,
  input logic          awready,
  input logic [DW-1:0] wdata,
  input logic [DW/8-1:0] wstrb,
  input logic          wlast,
  input logic          wvalid,
  input logic          wready,
  input logic          bvalid,
  input logic          bready,
  input logic [AW-1:0] araddr,
  input logic [7:0]    arlen,
  input logic [2:0]    arsize,
  input logic [1:0]    arburst,
  input logic [2:0]    arprot,
  input logic          arvalid,
  input logic          arready,
  input logic          rvalid,
  input logic          rready
);
  localparam string PFX = "S";
  int hit [1:22];
  int fail [1:22];
  logic          aw_w, w_w, ar_w;
  logic [AW-1:0] awaddr_q, araddr_q;
  logic [2:0]    awsize_q, arsize_q;
  logic [DW-1:0] wdata_q;
  logic [DW/8-1:0] wstrb_q;
  int            rd_out, wr_out, b_out;
  logic [DW/8-1:0] lane_mask;

  initial begin
    for (int i = 1; i <= 22; i++) begin hit[i] = 0; fail[i] = 0; end
    rd_out = 0; wr_out = 0; b_out = 0; aw_w = 0; w_w = 0; ar_w = 0;
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      `TB_CHK(22, 1'b1, !awvalid && !wvalid && !arvalid, "valids are 0 in reset")
      rd_out = 0; wr_out = 0; b_out = 0; aw_w = 0; w_w = 0; ar_w = 0;
    end else begin
      lane_mask = (DW/8)'(((1 << (1 << awsize)) - 1) << awaddr[$clog2(DW/8)-1:0]);
      `TB_CHK(1, aw_w, awvalid, "AWVALID held until AWREADY")
      `TB_CHK(2, aw_w, awaddr == awaddr_q && awsize == awsize_q, "AW payload stable")
      `TB_CHK(3, w_w, wvalid, "WVALID held until WREADY")
      `TB_CHK(4, w_w, wdata == wdata_q && wstrb == wstrb_q, "W payload stable")
      `TB_CHK(5, ar_w, arvalid, "ARVALID held until ARREADY")
      `TB_CHK(6, ar_w, araddr == araddr_q && arsize == arsize_q, "AR payload stable")
      `TB_CHK(7, awvalid, awlen == 8'd0, "single-beat write")
      `TB_CHK(8, arvalid, arlen == 8'd0, "single-beat read")
      `TB_CHK(9, wvalid, wlast, "WLAST on the only beat")
      `TB_CHK(10, awvalid, awburst == 2'b01, "AWBURST INCR")
      `TB_CHK(11, arvalid, arburst == 2'b01, "ARBURST INCR")
      `TB_CHK(12, awvalid, awprot == PROT, "AWPROT = PARA_SBA_AXPROT")
      `TB_CHK(13, arvalid, arprot == PROT, "ARPROT = PARA_SBA_AXPROT")
      `TB_CHK(14, awvalid, (8 << awsize) <= DW, "AWSIZE within the bus")
      `TB_CHK(15, wvalid, (wstrb & ~lane_mask) == 0 || !awvalid, "WSTRB inside the addressed lanes")
      `TB_CHK(16, awvalid, (awaddr & ((1 << awsize) - 1)) == 0, "AWADDR aligned to the size")
      `TB_CHK(17, arvalid && arready, rd_out == 0, "at most one read outstanding")
      `TB_CHK(18, awvalid && awready, b_out == 0, "at most one write outstanding")
      `TB_CHK(19, b_out > 0 && bvalid, bready, "BREADY while a write is outstanding")
      `TB_CHK(20, rd_out > 0 && rvalid, rready, "RREADY while a read is outstanding")
      `TB_CHK(21, arvalid, !awvalid, "read and write requests are not issued together")
      if (arvalid && arready) rd_out++;
      if (rvalid && rready) rd_out--;
      if (awvalid && awready) b_out++;
      if (bvalid && bready) b_out--;
      aw_w = awvalid && !awready; awaddr_q = awaddr; awsize_q = awsize;
      w_w = wvalid && !wready; wdata_q = wdata; wstrb_q = wstrb;
      ar_w = arvalid && !arready; araddr_q = araddr; arsize_q = arsize;
    end
  end
endmodule

// -----------------------------------------------------------------------------------------------
// APB4 completer checker on the CSR port (REF APB4; section 11.4 of the TOP spec).
// -----------------------------------------------------------------------------------------------
module tb_chk_apb #(parameter logic [31:0] SKIP = 0) (
  input logic        clk,
  input logic        rst_n,
  input logic        psel,
  input logic        penable,
  input logic        pwrite,
  input logic [15:0] paddr,
  input logic [3:0]  pstrb,
  input logic        pready,
  input logic        pslverr,
  input logic [31:0] prdata
);
  localparam string PFX = "A";
  int hit [1:20];
  int fail [1:20];
  logic setup_q;
  logic [15:0] addr_q;
  logic acc_q, wr_q;
  int   wait_n;
  initial begin for (int i = 1; i <= 20; i++) begin hit[i] = 0; fail[i] = 0; end setup_q = 0; wait_n = 0; end
  always @(posedge clk) begin
    if (!rst_n) begin
      setup_q = 0; wait_n = 0;
    end else begin
      `TB_CHK(1, psel && penable, setup_q || wait_n > 0, "ACCESS follows SETUP")
      `TB_CHK(2, psel && penable, paddr == addr_q, "PADDR stable in ACCESS")
      `TB_CHK(3, psel && penable && pready, !$isunknown(pslverr), "PSLVERR known at completion")
      `TB_CHK(4, psel && penable && pready && !pwrite, !$isunknown(prdata), "PRDATA known at read completion")
      `TB_CHK(5, psel && penable, wait_n < 16, "transfer completes within 16 cycles")
      `TB_CHK(6, psel && penable && pready && pwrite && pstrb != 4'hF, pslverr, "partial PSTRB gives PSLVERR (i_slverr_en = 1)")
      `TB_CHK(7, psel && penable && pready && paddr[1:0] != 0, pslverr, "unaligned PADDR gives PSLVERR")
      `TB_CHK(8, psel && penable && pready && !pwrite && paddr == 16'h0, prdata == 32'h0001_0000, "rvdbg_version = 1.0")
      `TB_CHK(9, psel && penable && pready && !pwrite && paddr == 16'h1C, prdata[31:4] == 0, "irq_sts reserved bits 0")
      `TB_CHK(10, psel && penable && pready && !pwrite && paddr == 16'h4, prdata[31:7] == 0, "rvdbg_sts reserved bits 0")
      `TB_CHK(11, psel && penable && pready && !pwrite && paddr == 16'h8, prdata == 0, "rvdbg_lock reads 0 (wo)")
      `TB_CHK(12, psel && penable && pready && !pwrite && paddr == 16'hC, prdata[31:16] == 0, "auth_cnt high bits 0")
      `TB_CHK(13, psel && penable && pready && !pwrite && paddr == 16'h10, prdata[31:4] == 0, "irq_raw reserved bits 0")
      `TB_CHK(14, psel && penable && pready && !pwrite && paddr == 16'h14, prdata[31:4] == 0, "irq_en reserved bits 0")
      `TB_CHK(15, psel && penable && pready && !pwrite && paddr == 16'h18, prdata[31:4] == 0, "irq_inj reserved bits 0")
      `TB_CHK(16, psel && penable && pready && !pwrite && paddr > 16'h1C && paddr[1:0] == 0, prdata == 0 || pslverr, "unmapped offset reads 0 or errors")
      `TB_CHK(17, !psel, !$isunknown(pready), "PREADY known when idle")
      `TB_CHK(18, psel && !penable, 1'b1, "SETUP phase seen")
      `TB_CHK(19, psel && penable && pready, 1'b1, "transfer completed")
      `TB_CHK(20, psel && penable && pready && pwrite && pstrb == 4'hF && paddr[1:0] == 0 && paddr <= 16'h1C, !pslverr, "aligned full write is OKAY")
      if (psel && penable && !pready) wait_n++; else wait_n = 0;
      setup_q = psel && !penable; addr_q = paddr;
    end
  end
endmodule

// -----------------------------------------------------------------------------------------------
// DMI crossing checker (section 9 DMI request and response words; CDC-001, CDC-002).
// -----------------------------------------------------------------------------------------------
module tb_chk_dmi (
  input logic        clk_dm,
  input logic        rst_n_dm,
  input logic        rst_n_tck,
  input logic [41:0] req_dm,
  input logic        resp_req,
  input logic [34:0] resp_data
);
  localparam string PFX = "M";
  localparam logic [31:0] SKIP = 0;
  int hit [1:8];
  int fail [1:8];
  logic        seq_q;
  logic [41:0] req_q;
  logic        new_q;
  // DEC-005, CDC-001: after a TCK-only reset the request crossing may deliver one spurious word
  // with op 0 (nop); M8 accepts one op-0 word per TCK reset (TEST-032).
  int          nop_ok = 0;
  always @(negedge rst_n_tck) nop_ok = 1;
  initial begin for (int i = 1; i <= 8; i++) begin hit[i] = 0; fail[i] = 0; end seq_q = 0; new_q = 0; end
  always @(posedge clk_dm) begin
    if (!rst_n_dm) begin
      seq_q = 0; new_q = 0; req_q = 0;
    end else begin
      `TB_CHK(1, new_q, resp_req, "response launched one cycle after a new request")
      `TB_CHK(2, resp_req, resp_data[34] == seq_q, "response sequence bit equals the request")
      `TB_CHK(3, resp_req, resp_data[1:0] == 2'b00, "response op is 0")
      `TB_CHK(4, resp_req, !$isunknown(resp_data), "response known")
      `TB_CHK(5, req_dm[41] == seq_q, req_dm == req_q, "request word stable between requests")
      `TB_CHK(6, !new_q, !resp_req, "no response without a request")
      `TB_CHK(7, req_dm[41] != seq_q, !$isunknown(req_dm), "new request word known")
      `TB_CHK(8, req_dm[41] != seq_q, req_dm[1:0] == 2'b01 || req_dm[1:0] == 2'b10 ||
              (nop_ok > 0 && req_dm[1:0] == 2'b00), "only op 1 and 2 reach the DM (DEC-023)")
      if (req_dm[41] != seq_q && nop_ok > 0) nop_ok = 0;
      new_q = (req_dm[41] != seq_q);
      seq_q = req_dm[41];
      req_q = req_dm;
    end
  end
endmodule
