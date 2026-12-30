// -----------------------------------------------------------------------------------------------
// Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system, verification
// Author  : Nguyen Quan and Claude (user)
// File    : tb_rvdbg_top.sv
// Purpose : Specification-based testbench of m_rvdbg_top (dv_spec.md). Builds one DUT
//           configuration from the CFG_* macros, connects:
//           - a JTAG driver with DMI tasks (debugger side, REF-001 6.1),
//           - N behavioral harts (tb_rvdbg_hart) that run the real debug ROM through the AXI4
//             debug memory port (tb_rvdbg_dmem_mgr),
//           - an AXI4 system memory subordinate for SBA, shared with the harts' system memory,
//           - an APB4 driver for the CSR, an authentication engine model, a hart reset model,
//           - the protocol checkers of tb_rvdbg_checkers.sv.
//           +TEST=<name> runs one testcase (or ALL), +SEED=<n> sets the random seed, +wave dumps
//           a VCD, +FAULT=<n> injects the controlled fault of a negative run (R-096).
// -----------------------------------------------------------------------------------------------
`timescale 1ns/1ps

`ifndef CFG_HART_NUM
  `define CFG_HART_NUM 4
`endif
`ifndef CFG_XLEN
  `define CFG_XLEN 64
`endif
`ifndef CFG_PROGBUF
  `define CFG_PROGBUF 2
`endif
`ifndef CFG_ABS_MEM
  `define CFG_ABS_MEM 0
`endif
`ifndef CFG_SBA_EN
  `define CFG_SBA_EN 1
`endif
`ifndef CFG_AUTH_EN
  `define CFG_AUTH_EN 0
`endif
`ifndef CFG_GATE_HARDEN
  `define CFG_GATE_HARDEN 0
`endif
`ifndef CFG_HALT_GROUP
  `define CFG_HALT_GROUP 4
`endif
`ifndef CFG_EXT_TRIG
  `define CFG_EXT_TRIG 2
`endif
`ifndef CFG_AXI_ADDR_W
  `define CFG_AXI_ADDR_W 64
`endif
`ifndef CFG_AXI_DATA_W
  `define CFG_AXI_DATA_W 64
`endif
`ifndef CFG_WR_SPLIT
  `define CFG_WR_SPLIT 0
`endif
`ifndef CFG_EVENT_DUAL
  `define CFG_EVENT_DUAL 0
`endif
`ifndef CFG_NAME
  `define CFG_NAME "CFG-BASE"
`endif

// CFG_ASYNC places the asynchronous wrapper halves (HDS 6.6) between m_rvdbg_top and the bus
// models: the bus models then run on clk_noc, and ndmreset resets the NoC. Without it BUS_CLK is
// clk_dm and DN(s) is the bus signal itself, so the bench is the original one.
`ifdef CFG_ASYNC
  `define BUS_CLK clk_noc
  `define DN(s) x_``s
  `define BUS_ALIGN @(posedge clk_noc)
  `define BUS_ABORT (!bus_up)
`else
  `define BUS_CLK clk_dm
  `define DN(s) s
  `define BUS_ALIGN
  `define BUS_ABORT 1'b0
`endif

module tb_rvdbg_top;

  // ---------------------------------------------------------------------------------------------
  // Configuration
  // ---------------------------------------------------------------------------------------------
  localparam int NH    = `CFG_HART_NUM;
  localparam int XLEN  = `CFG_XLEN;
  localparam int PB    = `CFG_PROGBUF;
  localparam int AMEM  = `CFG_ABS_MEM;
  localparam int SBA   = `CFG_SBA_EN;
  localparam int AUTH  = `CFG_AUTH_EN;
  localparam int HARD  = `CFG_GATE_HARDEN;
  localparam int HG    = `CFG_HALT_GROUP;
  localparam int ET    = `CFG_EXT_TRIG;
  localparam int AW    = `CFG_AXI_ADDR_W;
  localparam int DW    = `CFG_AXI_DATA_W;
  localparam int ETW   = (ET > 0) ? ET : 1;
  localparam int GW    = (HARD != 0) ? 4 : 1;
  localparam logic [3:0] GOPEN = (HARD != 0) ? 4'hA : 4'h1;
  localparam int DCNT  = (XLEN / 32) * (1 + AMEM);
  localparam logic [31:0] IDCODE = 32'h1234_5A1F;
  localparam int IDW   = 4;

  // DM register addresses (REF-001 3.14).
  localparam logic [6:0] A_DATA0 = 7'h04, A_DATA1 = 7'h05, A_DATA2 = 7'h06, A_DATA3 = 7'h07,
                         A_DMCTL = 7'h10, A_DMSTS = 7'h11, A_HINFO = 7'h12, A_HAWSEL = 7'h14,
                         A_HAWIN = 7'h15, A_ABSCS = 7'h16, A_CMD = 7'h17, A_AUTO = 7'h18,
                         A_PB0 = 7'h20, A_AUTHD = 7'h30, A_DMCS2 = 7'h32, A_SBCS = 7'h38,
                         A_SBA0 = 7'h39, A_SBA1 = 7'h3A, A_SBD0 = 7'h3C, A_SBD1 = 7'h3D,
                         A_HSUM0 = 7'h40, A_CUST0 = 7'h70, A_CUST1 = 7'h71;

  // ---------------------------------------------------------------------------------------------
  // Clocks, resets and DUT signals
  // ---------------------------------------------------------------------------------------------
  logic clk_dm = 0, clk_tck = 0;
  logic rst_n_dm = 0, rst_n_tck = 0;
  logic dm_clk_stop = 0;               // stops the DM clock (keeps a DMI request outstanding)
  // CLK-DM half period in ns: default 0.625 (800 MHz, about 16 x f(TCK)); +DMRATIO=r sets
  // f(CLK-DM) to r / 1.03 times f(CLK-TCK), slightly off an integer ratio so that the edges drift
  // (TEST-002 runs r = 1, 2, 4, 8, 16).
  real dm_half = 0.625;
  int  dm_ratio = 16;
  initial if ($value$plusargs("DMRATIO=%d", dm_ratio)) dm_half = 10.15 * 1.03 / dm_ratio;
  always #(dm_half) if (!dm_clk_stop) clk_dm = ~clk_dm;
  always #10.15 clk_tck = ~clk_tck;

  logic tms = 1, tdi = 1, tdo, tdo_oe;
  logic [NH-1:0] dbg_req, hart_rst_req, sts_in_rst, sts_unavail;
  logic ndmreset, ndmrst_pend;
  logic [ETW-1:0] trig_in, trig_out;
  logic auth_wr_valid, auth_rd_valid, auth_busy, auth_fail;
  logic [31:0] auth_wr_data, auth_rd_data;
  logic [GW-1:0] auth_ok, debug_en;
  string test_name;
  logic sec_alarm, scan_mode, int_rvdbg;
// Hardened-gate injection for TEST-037 (REQ-SEC-008), used by TC09 in configurations with
// PARA_GATE_HARDEN = 1: a rising edge of inj_gate makes the gate pair equal for 3 cycles, a rising
// edge of inj_lock writes an illegal lock code. Both must raise the sticky alarm.
  logic inj_gate = 1'b0, inj_lock = 1'b0;
// TC32: a rising edge of inj_req forces one register of the hardened gate for 3 cycles.
// inj_kind 0: reg_gate_n equal to reg_gate; 1: reg_gate inverted; 2: lock code inj_code;
// 3: alarm register set.
  logic       inj_req = 1'b0;
  int         inj_kind = 0;
  logic [3:0] inj_code = 4'h0;
  logic [15:0] paddr; logic psel, penable, pwrite; logic [31:0] pwdata, prdata; logic [3:0] pstrb;
  logic [2:0] pprot; logic pready, pslverr;
  // debug memory AXI
  logic [IDW-1:0] d_awid, d_bid, d_arid, d_rid; logic [AW-1:0] d_awaddr, d_araddr;
  logic [7:0] d_awlen, d_arlen; logic [2:0] d_awsize, d_arsize; logic [1:0] d_awburst, d_arburst;
  logic d_awvalid, d_awready, d_wlast, d_wvalid, d_wready, d_bvalid, d_bready, d_arvalid, d_arready;
  logic d_rlast, d_rvalid, d_rready; logic [DW-1:0] d_wdata, d_rdata; logic [DW/8-1:0] d_wstrb;
  logic [1:0] d_bresp, d_rresp;
  // SBA AXI
  logic [0:0] s_awid, s_bid, s_arid, s_rid; logic [AW-1:0] s_awaddr, s_araddr;
  logic [7:0] s_awlen, s_arlen; logic [2:0] s_awsize, s_arsize, s_awprot, s_arprot;
  logic [1:0] s_awburst, s_arburst; logic s_awlock, s_arlock; logic [3:0] s_awcache, s_arcache;
  logic [3:0] s_awqos, s_arqos, s_awregion, s_arregion;
  logic s_awvalid, s_awready, s_wlast, s_wvalid, s_wready, s_bvalid, s_bready, s_arvalid;
  logic s_arready, s_rlast, s_rvalid, s_rready; logic [DW-1:0] s_wdata, s_rdata;
  logic [DW/8-1:0] s_wstrb; logic [1:0] s_bresp, s_rresp;

`ifdef CFG_ASYNC
  // Asynchronous wrapper: x_<name> are the ports of m_rvdbg_top, <name> the ports at the NoC.
  // NOCPS sets the CLK-NOC half period in ps (default 1000, 500 MHz).
  logic clk_noc = 0, rst_n_noc = 0, noc_rst_req = 0;
  int   noc_half_ps = 1000, noc_rst_cnt = 0, n_noc_rst = 0;
  initial void'($value$plusargs("NOCPS=%d", noc_half_ps));
  always #(noc_half_ps * 1ps) clk_noc = ~clk_noc;
  // NoC reset: ndmreset or a test request, asserted and released on CLK-NOC, 6 cycles or more.
  logic [1:0] ndm_q = 0;
  always @(posedge clk_noc) begin
    ndm_q <= {ndm_q[0], ndmreset | ~rst_n_dm};
    noc_rst_cnt <= (ndm_q[1] | noc_rst_req) ? 6 : ((noc_rst_cnt > 0) ? noc_rst_cnt - 1 : 0);
    rst_n_noc <= ~(ndm_q[1] | noc_rst_req) & (noc_rst_cnt == 0);
    if (rst_n_noc & (ndm_q[1] | noc_rst_req)) n_noc_rst++;
  end
  logic [15:0] x_paddr; logic x_psel, x_penable, x_pwrite; logic [31:0] x_pwdata, x_prdata; logic [3:0] x_pstrb;
  logic [2:0] x_pprot; logic x_pready, x_pslverr;

  logic [IDW-1:0] x_d_awid, x_d_bid, x_d_arid, x_d_rid; logic [AW-1:0] x_d_awaddr, x_d_araddr;
  logic [7:0] x_d_awlen, x_d_arlen; logic [2:0] x_d_awsize, x_d_arsize; logic [1:0] x_d_awburst, x_d_arburst;
  logic x_d_awvalid, x_d_awready, x_d_wlast, x_d_wvalid, x_d_wready, x_d_bvalid, x_d_bready, x_d_arvalid, x_d_arready;
  logic x_d_rlast, x_d_rvalid, x_d_rready; logic [DW-1:0] x_d_wdata, x_d_rdata; logic [DW/8-1:0] x_d_wstrb;
  logic [1:0] x_d_bresp, x_d_rresp;

  logic [0:0] x_s_awid, x_s_bid, x_s_arid, x_s_rid; logic [AW-1:0] x_s_awaddr, x_s_araddr;
  logic [7:0] x_s_awlen, x_s_arlen; logic [2:0] x_s_awsize, x_s_arsize, x_s_awprot, x_s_arprot;
  logic [1:0] x_s_awburst, x_s_arburst; logic x_s_awlock, x_s_arlock; logic [3:0] x_s_awcache, x_s_arcache;
  logic [3:0] x_s_awqos, x_s_arqos, x_s_awregion, x_s_arregion;
  logic x_s_awvalid, x_s_awready, x_s_wlast, x_s_wvalid, x_s_wready, x_s_bvalid, x_s_bready, x_s_arvalid;
  logic x_s_arready, x_s_rlast, x_s_rvalid, x_s_rready; logic [DW-1:0] x_s_wdata, x_s_rdata;
  logic [DW/8-1:0] x_s_wstrb; logic [1:0] x_s_bresp, x_s_rresp;
  logic c_dmem_aw_q, c_dmem_aw_k; logic [IDW+25-1:0] c_dmem_aw;
  logic c_dmem_w_q, c_dmem_w_k; logic [DW+DW/8+1-1:0] c_dmem_w;
  logic c_dmem_b_q, c_dmem_b_k; logic [IDW+2-1:0] c_dmem_b;
  logic c_dmem_ar_q, c_dmem_ar_k; logic [IDW+25-1:0] c_dmem_ar;
  logic c_dmem_r_q, c_dmem_r_k; logic [IDW+DW+3-1:0] c_dmem_r;
  logic c_sba_aw_q, c_sba_aw_k; logic [AW+6-1:0] c_sba_aw;
  logic c_sba_w_q, c_sba_w_k; logic [DW+DW/8-1:0] c_sba_w;
  logic c_sba_b_q, c_sba_b_k; logic [2-1:0] c_sba_b;
  logic c_sba_ar_q, c_sba_ar_k; logic [AW+6-1:0] c_sba_ar;
  logic c_sba_r_q, c_sba_r_k; logic [DW+2-1:0] c_sba_r;
  logic c_p_q, c_p_k; logic [55:0] c_pq; logic [32:0] c_pr;
  assign x_s_bid = '0; assign x_s_rid = '0; assign x_s_rlast = 1'b1;

  m_rvdbg_async_noc #(.PARA_AXI_ADDR_W (AW), .PARA_AXI_DATA_W (DW), .PARA_DMEM_ID_W (IDW)) u_async_noc (
    .i_clk_noc (clk_noc), .i_rst_n_noc (rst_n_noc), .i_rst_n_dm (rst_n_dm), .i_dft_scan_mode (scan_mode),
    .i_axi_dmem_awid (d_awid), .i_axi_dmem_awaddr (d_awaddr[11:0]), .i_axi_dmem_awlen (d_awlen),
    .i_axi_dmem_awsize (d_awsize), .i_axi_dmem_awburst (d_awburst), .i_axi_dmem_awvalid (d_awvalid),
    .i_axi_dmem_wdata (d_wdata), .i_axi_dmem_wstrb (d_wstrb), .i_axi_dmem_wlast (d_wlast),
    .i_axi_dmem_wvalid (d_wvalid), .i_axi_dmem_bready (d_bready), .i_axi_dmem_arid (d_arid),
    .i_axi_dmem_araddr (d_araddr[11:0]), .i_axi_dmem_arlen (d_arlen), .i_axi_dmem_arsize (d_arsize),
    .i_axi_dmem_arburst (d_arburst), .i_axi_dmem_arvalid (d_arvalid), .i_axi_dmem_rready (d_rready),
    .o_axi_dmem_awready (d_awready), .o_axi_dmem_wready (d_wready), .o_axi_dmem_bid (d_bid),
    .o_axi_dmem_bresp (d_bresp), .o_axi_dmem_bvalid (d_bvalid), .o_axi_dmem_arready (d_arready),
    .o_axi_dmem_rid (d_rid), .o_axi_dmem_rdata (d_rdata), .o_axi_dmem_rresp (d_rresp),
    .o_axi_dmem_rlast (d_rlast), .o_axi_dmem_rvalid (d_rvalid), .o_axi_sba_awaddr (s_awaddr),
    .o_axi_sba_awsize (s_awsize), .o_axi_sba_awprot (s_awprot), .o_axi_sba_awvalid (s_awvalid),
    .o_axi_sba_wdata (s_wdata), .o_axi_sba_wstrb (s_wstrb), .o_axi_sba_wvalid (s_wvalid),
    .o_axi_sba_bready (s_bready), .o_axi_sba_araddr (s_araddr), .o_axi_sba_arsize (s_arsize),
    .o_axi_sba_arprot (s_arprot), .o_axi_sba_arvalid (s_arvalid), .o_axi_sba_rready (s_rready),
    .o_axi_sba_awid (s_awid), .o_axi_sba_awlen (s_awlen), .o_axi_sba_awburst (s_awburst),
    .o_axi_sba_awlock (s_awlock), .o_axi_sba_awcache (s_awcache), .o_axi_sba_awqos (s_awqos),
    .o_axi_sba_awregion (s_awregion), .o_axi_sba_wlast (s_wlast), .o_axi_sba_arid (s_arid),
    .o_axi_sba_arlen (s_arlen), .o_axi_sba_arburst (s_arburst), .o_axi_sba_arlock (s_arlock),
    .o_axi_sba_arcache (s_arcache), .o_axi_sba_arqos (s_arqos), .o_axi_sba_arregion (s_arregion),
    .i_axi_sba_awready (s_awready), .i_axi_sba_wready (s_wready), .i_axi_sba_bresp (s_bresp),
    .i_axi_sba_bvalid (s_bvalid), .i_axi_sba_arready (s_arready), .i_axi_sba_rdata (s_rdata),
    .i_axi_sba_rresp (s_rresp), .i_axi_sba_rvalid (s_rvalid), .i_apb_paddr (paddr), .i_apb_psel (psel),
    .i_apb_pwrite (pwrite), .i_apb_pwdata (pwdata), .i_apb_pstrb (pstrb), .i_apb_pprot (pprot),
    .o_apb_prdata (prdata), .o_apb_pready (pready), .o_apb_pslverr (pslverr),
    .o_cdc_dmem_aw_req (c_dmem_aw_q), .o_cdc_dmem_aw_data (c_dmem_aw), .i_cdc_dmem_aw_ack (c_dmem_aw_k),
    .o_cdc_dmem_w_req (c_dmem_w_q), .o_cdc_dmem_w_data (c_dmem_w), .i_cdc_dmem_w_ack (c_dmem_w_k),
    .i_cdc_dmem_b_req (c_dmem_b_q), .i_cdc_dmem_b_data (c_dmem_b), .o_cdc_dmem_b_ack (c_dmem_b_k),
    .o_cdc_dmem_ar_req (c_dmem_ar_q), .o_cdc_dmem_ar_data (c_dmem_ar), .i_cdc_dmem_ar_ack (c_dmem_ar_k),
    .i_cdc_dmem_r_req (c_dmem_r_q), .i_cdc_dmem_r_data (c_dmem_r), .o_cdc_dmem_r_ack (c_dmem_r_k),
    .i_cdc_sba_aw_req (c_sba_aw_q), .i_cdc_sba_aw_data (c_sba_aw), .o_cdc_sba_aw_ack (c_sba_aw_k),
    .i_cdc_sba_w_req (c_sba_w_q), .i_cdc_sba_w_data (c_sba_w), .o_cdc_sba_w_ack (c_sba_w_k),
    .o_cdc_sba_b_req (c_sba_b_q), .o_cdc_sba_b_data (c_sba_b), .i_cdc_sba_b_ack (c_sba_b_k),
    .i_cdc_sba_ar_req (c_sba_ar_q), .i_cdc_sba_ar_data (c_sba_ar), .o_cdc_sba_ar_ack (c_sba_ar_k),
    .o_cdc_sba_r_req (c_sba_r_q), .o_cdc_sba_r_data (c_sba_r), .i_cdc_sba_r_ack (c_sba_r_k),
    .o_cdc_apb_req (c_p_q), .o_cdc_apb_req_data (c_pq), .i_cdc_apb_ack (c_p_k), .i_cdc_apb_resp_data (c_pr));

  m_rvdbg_async_dbg #(.PARA_AXI_ADDR_W (AW), .PARA_AXI_DATA_W (DW), .PARA_DMEM_ID_W (IDW)) u_async_dbg (
    .i_clk_dm (clk_dm), .i_rst_n_dm (rst_n_dm), .i_dft_scan_mode (scan_mode),
    .o_axi_dmem_awid (x_d_awid), .o_axi_dmem_awaddr (x_d_awaddr), .o_axi_dmem_awlen (x_d_awlen),
    .o_axi_dmem_awsize (x_d_awsize), .o_axi_dmem_awburst (x_d_awburst),
    .o_axi_dmem_awvalid (x_d_awvalid), .o_axi_dmem_wdata (x_d_wdata), .o_axi_dmem_wstrb (x_d_wstrb),
    .o_axi_dmem_wlast (x_d_wlast), .o_axi_dmem_wvalid (x_d_wvalid), .o_axi_dmem_bready (x_d_bready),
    .o_axi_dmem_arid (x_d_arid), .o_axi_dmem_araddr (x_d_araddr), .o_axi_dmem_arlen (x_d_arlen),
    .o_axi_dmem_arsize (x_d_arsize), .o_axi_dmem_arburst (x_d_arburst),
    .o_axi_dmem_arvalid (x_d_arvalid), .o_axi_dmem_rready (x_d_rready),
    .i_axi_dmem_awready (x_d_awready), .i_axi_dmem_wready (x_d_wready), .i_axi_dmem_bid (x_d_bid),
    .i_axi_dmem_bresp (x_d_bresp), .i_axi_dmem_bvalid (x_d_bvalid), .i_axi_dmem_arready (x_d_arready),
    .i_axi_dmem_rid (x_d_rid), .i_axi_dmem_rdata (x_d_rdata), .i_axi_dmem_rresp (x_d_rresp),
    .i_axi_dmem_rlast (x_d_rlast), .i_axi_dmem_rvalid (x_d_rvalid), .i_axi_sba_awaddr (x_s_awaddr),
    .i_axi_sba_awsize (x_s_awsize), .i_axi_sba_awprot (x_s_awprot), .i_axi_sba_awvalid (x_s_awvalid),
    .i_axi_sba_wdata (x_s_wdata), .i_axi_sba_wstrb (x_s_wstrb), .i_axi_sba_wvalid (x_s_wvalid),
    .i_axi_sba_bready (x_s_bready), .i_axi_sba_araddr (x_s_araddr), .i_axi_sba_arsize (x_s_arsize),
    .i_axi_sba_arprot (x_s_arprot), .i_axi_sba_arvalid (x_s_arvalid), .i_axi_sba_rready (x_s_rready),
    .o_axi_sba_awready (x_s_awready), .o_axi_sba_wready (x_s_wready), .o_axi_sba_bresp (x_s_bresp),
    .o_axi_sba_bvalid (x_s_bvalid), .o_axi_sba_arready (x_s_arready), .o_axi_sba_rdata (x_s_rdata),
    .o_axi_sba_rresp (x_s_rresp), .o_axi_sba_rvalid (x_s_rvalid), .o_apb_paddr (x_paddr),
    .o_apb_psel (x_psel), .o_apb_penable (x_penable), .o_apb_pwrite (x_pwrite),
    .o_apb_pwdata (x_pwdata), .o_apb_pstrb (x_pstrb), .o_apb_pprot (x_pprot), .i_apb_prdata (x_prdata),
    .i_apb_pready (x_pready), .i_apb_pslverr (x_pslverr),
    .i_cdc_dmem_aw_req (c_dmem_aw_q), .i_cdc_dmem_aw_data (c_dmem_aw), .o_cdc_dmem_aw_ack (c_dmem_aw_k),
    .i_cdc_dmem_w_req (c_dmem_w_q), .i_cdc_dmem_w_data (c_dmem_w), .o_cdc_dmem_w_ack (c_dmem_w_k),
    .o_cdc_dmem_b_req (c_dmem_b_q), .o_cdc_dmem_b_data (c_dmem_b), .i_cdc_dmem_b_ack (c_dmem_b_k),
    .i_cdc_dmem_ar_req (c_dmem_ar_q), .i_cdc_dmem_ar_data (c_dmem_ar), .o_cdc_dmem_ar_ack (c_dmem_ar_k),
    .o_cdc_dmem_r_req (c_dmem_r_q), .o_cdc_dmem_r_data (c_dmem_r), .i_cdc_dmem_r_ack (c_dmem_r_k),
    .o_cdc_sba_aw_req (c_sba_aw_q), .o_cdc_sba_aw_data (c_sba_aw), .i_cdc_sba_aw_ack (c_sba_aw_k),
    .o_cdc_sba_w_req (c_sba_w_q), .o_cdc_sba_w_data (c_sba_w), .i_cdc_sba_w_ack (c_sba_w_k),
    .i_cdc_sba_b_req (c_sba_b_q), .i_cdc_sba_b_data (c_sba_b), .o_cdc_sba_b_ack (c_sba_b_k),
    .o_cdc_sba_ar_req (c_sba_ar_q), .o_cdc_sba_ar_data (c_sba_ar), .i_cdc_sba_ar_ack (c_sba_ar_k),
    .i_cdc_sba_r_req (c_sba_r_q), .i_cdc_sba_r_data (c_sba_r), .o_cdc_sba_r_ack (c_sba_r_k),
    .i_cdc_apb_req (c_p_q), .i_cdc_apb_req_data (c_pq), .o_cdc_apb_ack (c_p_k), .o_cdc_apb_resp_data (c_pr));
`endif

  m_rvdbg_top #(
    .PARA_HART_NUM (NH), .PARA_HARTID_BASE (0), .PARA_XLEN (XLEN), .PARA_PROGBUF_SIZE (PB),
    .PARA_ABS_MEM_EN (AMEM), .PARA_SBA_EN (SBA), .PARA_SBA_AXPROT (1), .PARA_AUTH_EN (AUTH),
    .PARA_GATE_HARDEN (HARD), .PARA_HALT_GROUP_NUM (HG), .PARA_EXT_TRIGGER_NUM (ET),
    .PARA_AXI_ADDR_W (AW), .PARA_AXI_DATA_W (DW), .PARA_DMEM_ID_W (IDW), .PARA_SBA_ID_W (1),
    .PARA_IDCODE (IDCODE), .PARA_DMEM_WR_SPLIT (`CFG_WR_SPLIT), .PARA_DMEM_EVENT_DUAL (`CFG_EVENT_DUAL)
  ) dut (
    .i_clk_dm (clk_dm), .i_rst_n_dm (rst_n_dm), .i_clk_tck (clk_tck), .i_rst_n_tck (rst_n_tck),
    .i_jtag_tms (tms), .i_jtag_tdi (tdi), .o_jtag_tdo (tdo), .o_jtag_tdo_oe (tdo_oe),
    .o_ctrl_hart_debug_req (dbg_req), .o_ctrl_hart_rst_req (hart_rst_req),
    .i_sts_hart_in_rst (sts_in_rst), .i_sts_hart_unavailable (sts_unavail),
    .o_ctrl_ndmreset (ndmreset), .i_sts_ndmreset_pending (ndmrst_pend),
    .i_ctrl_ext_trigger (trig_in), .o_ctrl_ext_trigger (trig_out),
    .o_auth_wr_valid (auth_wr_valid), .o_auth_wr_data (auth_wr_data),
    .o_auth_rd_valid (auth_rd_valid), .i_auth_rd_data (auth_rd_data), .i_auth_busy (auth_busy),
    .i_auth_ok (auth_ok), .i_auth_fail (auth_fail), .i_ctrl_debug_en (debug_en),
    .o_sec_alarm (sec_alarm), .i_dft_scan_mode (scan_mode),
    .i_apb_paddr (`DN(paddr)), .i_apb_psel (`DN(psel)), .i_apb_penable (`DN(penable)), .i_apb_pwrite (`DN(pwrite)),
    .i_apb_pwdata (`DN(pwdata)), .i_apb_pstrb (`DN(pstrb)), .i_apb_pprot (`DN(pprot)), .o_apb_prdata (`DN(prdata)),
    .o_apb_pready (`DN(pready)), .o_apb_pslverr (`DN(pslverr)), .o_int_rvdbg (int_rvdbg),
    .i_axi_dmem_awid (`DN(d_awid)), .i_axi_dmem_awaddr (`DN(d_awaddr)), .i_axi_dmem_awlen (`DN(d_awlen)),
    .i_axi_dmem_awsize (`DN(d_awsize)), .i_axi_dmem_awburst (`DN(d_awburst)), .i_axi_dmem_awlock (1'b0),
    .i_axi_dmem_awcache (4'd0), .i_axi_dmem_awprot (3'd0), .i_axi_dmem_awqos (4'd0),
    .i_axi_dmem_awregion (4'd0), .i_axi_dmem_awvalid (`DN(d_awvalid)), .o_axi_dmem_awready (`DN(d_awready)),
    .i_axi_dmem_wdata (`DN(d_wdata)), .i_axi_dmem_wstrb (`DN(d_wstrb)), .i_axi_dmem_wlast (`DN(d_wlast)),
    .i_axi_dmem_wvalid (`DN(d_wvalid)), .o_axi_dmem_wready (`DN(d_wready)), .o_axi_dmem_bid (`DN(d_bid)),
    .o_axi_dmem_bresp (`DN(d_bresp)), .o_axi_dmem_bvalid (`DN(d_bvalid)), .i_axi_dmem_bready (`DN(d_bready)),
    .i_axi_dmem_arid (`DN(d_arid)), .i_axi_dmem_araddr (`DN(d_araddr)), .i_axi_dmem_arlen (`DN(d_arlen)),
    .i_axi_dmem_arsize (`DN(d_arsize)), .i_axi_dmem_arburst (`DN(d_arburst)), .i_axi_dmem_arlock (1'b0),
    .i_axi_dmem_arcache (4'd0), .i_axi_dmem_arprot (3'd0), .i_axi_dmem_arqos (4'd0),
    .i_axi_dmem_arregion (4'd0), .i_axi_dmem_arvalid (`DN(d_arvalid)), .o_axi_dmem_arready (`DN(d_arready)),
    .o_axi_dmem_rid (`DN(d_rid)), .o_axi_dmem_rdata (`DN(d_rdata)), .o_axi_dmem_rresp (`DN(d_rresp)),
    .o_axi_dmem_rlast (`DN(d_rlast)), .o_axi_dmem_rvalid (`DN(d_rvalid)), .i_axi_dmem_rready (`DN(d_rready)),
    .o_axi_sba_awid (`DN(s_awid)), .o_axi_sba_awaddr (`DN(s_awaddr)), .o_axi_sba_awlen (`DN(s_awlen)),
    .o_axi_sba_awsize (`DN(s_awsize)), .o_axi_sba_awburst (`DN(s_awburst)), .o_axi_sba_awlock (`DN(s_awlock)),
    .o_axi_sba_awcache (`DN(s_awcache)), .o_axi_sba_awprot (`DN(s_awprot)), .o_axi_sba_awqos (`DN(s_awqos)),
    .o_axi_sba_awregion (`DN(s_awregion)), .o_axi_sba_awvalid (`DN(s_awvalid)), .i_axi_sba_awready (`DN(s_awready)),
    .o_axi_sba_wdata (`DN(s_wdata)), .o_axi_sba_wstrb (`DN(s_wstrb)), .o_axi_sba_wlast (`DN(s_wlast)),
    .o_axi_sba_wvalid (`DN(s_wvalid)), .i_axi_sba_wready (`DN(s_wready)), .i_axi_sba_bid (`DN(s_bid)),
    .i_axi_sba_bresp (`DN(s_bresp)), .i_axi_sba_bvalid (`DN(s_bvalid)), .o_axi_sba_bready (`DN(s_bready)),
    .o_axi_sba_arid (`DN(s_arid)), .o_axi_sba_araddr (`DN(s_araddr)), .o_axi_sba_arlen (`DN(s_arlen)),
    .o_axi_sba_arsize (`DN(s_arsize)), .o_axi_sba_arburst (`DN(s_arburst)), .o_axi_sba_arlock (`DN(s_arlock)),
    .o_axi_sba_arcache (`DN(s_arcache)), .o_axi_sba_arprot (`DN(s_arprot)), .o_axi_sba_arqos (`DN(s_arqos)),
    .o_axi_sba_arregion (`DN(s_arregion)), .o_axi_sba_arvalid (`DN(s_arvalid)), .i_axi_sba_arready (`DN(s_arready)),
    .i_axi_sba_rid (`DN(s_rid)), .i_axi_sba_rdata (`DN(s_rdata)), .i_axi_sba_rresp (`DN(s_rresp)),
    .i_axi_sba_rlast (`DN(s_rlast)), .i_axi_sba_rvalid (`DN(s_rvalid)), .o_axi_sba_rready (`DN(s_rready))
  );

  // ---------------------------------------------------------------------------------------------
  // Harts, debug memory manager and system memory
  // ---------------------------------------------------------------------------------------------
  logic [NH-1:0] c_req, c_we, c_done, sm_req, sm_we;
  logic [NH-1:0] sm_done;
  logic [NH-1:0][63:0] c_addr, c_wdata, sm_addr, sm_wdata;
  logic [NH-1:0][2:0] c_size, sm_size;
  logic [63:0] c_rdata, sm_rdata;
  logic c_err, mgr_lock;
  logic [NH-1:0] hold;
  int delay_max;
  logic [NH-1:0] c_req_g;

  assign c_req_g = c_req & ~hold;

  // Mirrors of the hart state for the testcases (Verilator needs constant generate indexes).
  logic [63:0] hx [NH][32];
  logic [63:0] hdpc [NH], hds0 [NH], hds1 [NH], hms [NH];
  logic        hdbg [NH];

  // Debug request and reset at the harts: the receiving clock domain synchronizes them.
  logic [NH-1:0] hart_dbg_req, hart_in_rst;
`ifdef CFG_ASYNC
  logic [NH-1:0] dbg_req_q, in_rst_q;
  always @(posedge clk_noc) begin
    dbg_req_q <= dbg_req; hart_dbg_req <= dbg_req_q;
    in_rst_q <= sts_in_rst; hart_in_rst <= in_rst_q;
  end
`else
  assign hart_dbg_req = dbg_req;
  assign hart_in_rst = sts_in_rst;
`endif

  for (genvar h = 0; h < NH; h++) begin : gen_hart
    always @* begin
      hx[h] = u_hart.x; hdpc[h] = u_hart.dpc; hds0[h] = u_hart.dscratch0;
      hds1[h] = u_hart.dscratch1; hms[h] = u_hart.mscratch; hdbg[h] = u_hart.dbg_mode;
    end
    tb_rvdbg_hart #(.XLEN (XLEN), .HARTID (h)) u_hart (
      .clk (`BUS_CLK), .in_rst (hart_in_rst[h]), .debug_req (hart_dbg_req[h]),
      .dm_req (c_req[h]), .dm_we (c_we[h]), .dm_addr (c_addr[h]), .dm_wdata (c_wdata[h]),
      .dm_size (c_size[h]), .dm_done (c_done[h]), .dm_rdata (c_rdata), .dm_err (c_err),
      .sm_req (sm_req[h]), .sm_we (sm_we[h]), .sm_addr (sm_addr[h]), .sm_wdata (sm_wdata[h]),
      .sm_size (sm_size[h]), .sm_done (sm_done[h]), .sm_rdata (sm_rdata));
  end

  tb_rvdbg_dmem_mgr #(.N (NH), .DW (DW), .AW (AW), .IDW (IDW)) u_mgr (
    .clk (`BUS_CLK), .rst_n (rst_n_dm), .lock (mgr_lock),
`ifdef CFG_ASYNC
    .bus_rst_n (rst_n_dm & rst_n_noc),
`else
    .bus_rst_n (rst_n_dm),   // a DM reset ends the transfer (it resets the whole system)
`endif
    .delay_max (delay_max),
    .c_req (c_req_g), .c_we (c_we), .c_addr (c_addr), .c_wdata (c_wdata), .c_size (c_size),
    .c_done (c_done), .c_rdata (c_rdata), .c_err (c_err),
    .awid (d_awid), .awaddr (d_awaddr), .awlen (d_awlen), .awsize (d_awsize), .awburst (d_awburst),
    .awvalid (d_awvalid), .awready (d_awready), .wdata (d_wdata), .wstrb (d_wstrb), .wlast (d_wlast),
    .wvalid (d_wvalid), .wready (d_wready), .bid (d_bid), .bresp (d_bresp), .bvalid (d_bvalid),
    .bready (d_bready), .arid (d_arid), .araddr (d_araddr), .arlen (d_arlen), .arsize (d_arsize),
    .arburst (d_arburst), .arvalid (d_arvalid), .arready (d_arready), .rid (d_rid), .rdata (d_rdata),
    .rresp (d_rresp), .rlast (d_rlast), .rvalid (d_rvalid), .rready (d_rready));

  // System memory: bytes, shared by the harts and the SBA subordinate.
  logic [7:0] smem [logic [63:0]];
  function automatic logic [63:0] smem_rd(input logic [63:0] a, input int nbytes);
    logic [63:0] v = 0;
    for (int i = 0; i < nbytes; i++) v[8*i +: 8] = smem.exists(a + i) ? smem[a + i] : 8'h00;
    return v;
  endfunction
  task automatic smem_wr(input logic [63:0] a, input logic [63:0] v, input int nbytes);
    for (int i = 0; i < nbytes; i++) smem[a + i] = v[8*i +: 8];
  endtask

  // Hart system memory port: one access per cycle, answered at the next edge.
  always @(posedge `BUS_CLK) begin
    sm_done <= '0;
    for (int h = 0; h < NH; h++) begin
      if (sm_req[h] && !sm_done[h]) begin
        if (sm_we[h]) smem_wr(sm_addr[h], sm_wdata[h], 1 << sm_size[h]);
        else sm_rdata <= smem_rd(sm_addr[h], 1 << sm_size[h]);
        sm_done[h] <= 1'b1;
        break;
      end
    end
  end

  // SBA AXI4 subordinate over the system memory. Regions: 0xE000_0000 SLVERR, 0xF000_0000
  // DECERR, 0xD000_0000 answers after sba_hang_cycles (timeout tests).
  int sba_hang_cycles = 400;
  // Region 0xC: the subordinate holds ARREADY / AWREADY low for sba_addr_hold cycles (address-phase
  // timeout, REQ-ERR-004); AXI allows any delay before READY.
  int sba_addr_hold = 0;
  int sba_lat = 2;
  int n_sba_rd = 0, n_sba_wr = 0;
  function automatic logic [1:0] sba_resp(input logic [63:0] a);
    if (a[31:28] == 4'hE) return 2'b10;
    if (a[31:28] == 4'hF) return 2'b11;
    return 2'b00;
  endfunction
  // Waits are counted in CLK-DM cycles, as the time-out of the DM; a bus reset ends them. bus_up is
  // low while the bus is in reset.
  logic bus_up;
`ifdef CFG_ASYNC
  assign bus_up = rst_n_dm & rst_n_noc;
`else
  assign bus_up = rst_n_dm;
`endif
  task automatic sba_wait(input int n);
`ifdef CFG_ASYNC
    for (int i = 0; i < n && bus_up; i++) @(posedge clk_dm);
    if (n > 0) `BUS_ALIGN;
`else
    repeat (n) @(posedge clk_dm);
`endif
  endtask
  initial begin : p_sba_rd
    logic [63:0] a; logic [2:0] sz; int lat;
    s_arready = 0; s_rvalid = 0; s_rdata = 0; s_rresp = 0; s_rlast = 0; s_rid = 0;
    forever begin
      @(posedge `BUS_CLK);
      if (s_arvalid && bus_up) begin
        if (s_araddr[31:28] == 4'hC) begin sba_wait(sba_addr_hold); if (`BUS_ABORT) continue; end
        s_arready <= 1; @(posedge `BUS_CLK); s_arready <= 0;
        a = 64'(s_araddr); sz = s_arsize; s_rid <= s_arid;
        lat = (a[31:28] == 4'hD) ? sba_hang_cycles : $urandom_range(sba_lat, 0);
        sba_wait(lat); if (`BUS_ABORT) continue;
        s_rdata <= DW'(smem_rd(a & ~64'(DW/8 - 1), DW/8));
        s_rresp <= sba_resp(a); s_rlast <= 1; s_rvalid <= 1;
        do @(posedge `BUS_CLK); while (!s_rready && bus_up);
        s_rvalid <= 0; s_rlast <= 0; n_sba_rd++;
      end
    end
  end
  initial begin : p_sba_wr
    logic [63:0] a; int lat;
    s_awready = 0; s_wready = 0; s_bvalid = 0; s_bresp = 0; s_bid = 0;
    forever begin
      @(posedge `BUS_CLK);
      if (s_awvalid && bus_up) begin
        if (s_awaddr[31:28] == 4'hC) begin sba_wait(sba_addr_hold); if (`BUS_ABORT) continue; end
        s_awready <= 1; @(posedge `BUS_CLK); s_awready <= 0;
        a = 64'(s_awaddr); s_bid <= s_awid;
        s_wready <= 1;
        do @(posedge `BUS_CLK); while (!s_wvalid && bus_up);
        s_wready <= 0;
        if (sba_resp(a) == 2'b00 && bus_up) begin
          for (int i = 0; i < DW/8; i++)
            if (s_wstrb[i]) smem[(a & ~64'(DW/8 - 1)) + i] = s_wdata[8*i +: 8];
        end
        lat = (a[31:28] == 4'hD) ? sba_hang_cycles : $urandom_range(sba_lat, 0);
        sba_wait(lat); if (`BUS_ABORT) continue;
        s_bresp <= sba_resp(a); s_bvalid <= 1;
        do @(posedge `BUS_CLK); while (!s_bready && bus_up);
        s_bvalid <= 0; if (bus_up) n_sba_wr++;
      end
    end
  end

  // Hart reset model: a reset request or ndmreset holds the harts in reset for 24 cycles after
  // the request falls; ndmresetpending follows the system reset.
  int rst_cnt [NH];
  int ndm_cnt;
  initial begin for (int h = 0; h < NH; h++) rst_cnt[h] = 0; ndm_cnt = 0; end
  logic [NH-1:0] ext_hart_rst;        // TC17: hart reset from outside the DM (watchdog, power domain)
  always @(posedge clk_dm) begin
    ndm_cnt <= ndmreset ? 24 : (ndm_cnt > 0 ? ndm_cnt - 1 : 0);
    for (int h = 0; h < NH; h++)
      rst_cnt[h] <= (hart_rst_req[h] || ndmreset || ext_hart_rst[h]) ? 24 : (rst_cnt[h] > 0 ? rst_cnt[h] - 1 : 0);
  end
  always_comb begin
    for (int h = 0; h < NH; h++) sts_in_rst[h] = (rst_cnt[h] > 0);
    ndmrst_pend = (ndm_cnt > 0);
  end

  // Authentication engine model: writing 0xA5A5_0001 authenticates after 3 cycles of busy; any
  // other value gives one i_auth_fail pulse; reads return a challenge.
  logic auth_state = 0;
  assign auth_rd_data = 32'hC0DE_0042;
  initial begin auth_busy = 0; auth_fail = 0; end
  // The engine captures the data word with the strobe (TOP 6.2: o_auth_wr_data is valid with
  // o_auth_wr_valid only) and answers 3 cycles later.
  logic [31:0] auth_q = 0;
  int          auth_cnt = 0;
  always @(posedge clk_dm) begin
    auth_fail <= 0;
    if (auth_wr_valid) begin
      auth_q <= auth_wr_data;
      auth_busy <= 1;
      auth_cnt <= 3;
    end else if (auth_cnt > 0) begin
      auth_cnt <= auth_cnt - 1;
      if (auth_cnt == 1) begin
        auth_busy <= 0;
        if (auth_q == 32'hA5A5_0001) auth_state <= 1; else auth_fail <= 1;
      end
    end
  end
  // TC32 drives every i_auth_ok code through auth_ovr.
  logic       auth_ovr_en = 1'b0;
  logic [3:0] auth_ovr = 4'h0;
  assign auth_ok = auth_ovr_en ? GW'(auth_ovr) : auth_state ? GW'(GOPEN) : GW'(0);

  // Debug trace of the debug memory port (+DBG_AXI).
  logic dbg_axi;
  initial dbg_axi = $test$plusargs("DBG_AXI");
  always @(posedge `BUS_CLK) if (dbg_axi) begin
    if (d_awvalid && d_awready) $display("DBG %0t AW id=%0d a=%h len=%0d size=%0d", $time, d_awid, d_awaddr, d_awlen, d_awsize);
    if (d_wvalid && d_wready) $display("DBG %0t W d=%h s=%h last=%0d", $time, d_wdata, d_wstrb, d_wlast);
    if (d_bvalid && d_bready) $display("DBG %0t B id=%0d", $time, d_bid);
    if (d_arvalid && d_arready) $display("DBG %0t AR id=%0d a=%h len=%0d", $time, d_arid, d_araddr, d_arlen);
    if (d_rvalid) $display("DBG %0t R ready=%0d last=%0d d=%h", $time, d_rready, d_rlast, d_rdata);
    if (dut.u_dm_mem.o_mem_halted) $display("DBG %0t EV halted idx=%0d", $time, dut.u_dm_mem.o_mem_hart_idx);
  end

  // ---------------------------------------------------------------------------------------------
  // Checkers
  // ---------------------------------------------------------------------------------------------
  tb_chk_jtag #(.IDCODE (IDCODE)) u_chk_jtag (
    .tck (clk_tck), .trst_n (dut.w_rst_n_tck), .tms (tms), .tdi (tdi), .tdo (tdo),
    .tdo_oe (tdo_oe), .dut_state (dut.u_dtm.reg_fsm_tap_current_state), .dut_ir (dut.u_dtm.reg_ir));
  tb_chk_axi_sub #(.DW (DW), .AW (AW), .IDW (IDW)) u_chk_dmem (
    .clk (clk_dm), .rst_n (dut.w_rst_n_dm), .awid (`DN(d_awid)), .awaddr (`DN(d_awaddr)), .awlen (`DN(d_awlen)),
    .awvalid (`DN(d_awvalid)), .awready (`DN(d_awready)), .wvalid (`DN(d_wvalid)), .wready (`DN(d_wready)),
    .wlast (`DN(d_wlast)), .bid (`DN(d_bid)), .bresp (`DN(d_bresp)), .bvalid (`DN(d_bvalid)), .bready (`DN(d_bready)),
    .arid (`DN(d_arid)), .araddr (`DN(d_araddr)), .arlen (`DN(d_arlen)), .arvalid (`DN(d_arvalid)),
    .arready (`DN(d_arready)), .rid (`DN(d_rid)), .rdata (`DN(d_rdata)), .rresp (`DN(d_rresp)), .rlast (`DN(d_rlast)),
    .rvalid (`DN(d_rvalid)), .rready (`DN(d_rready)));
  tb_chk_axi_mgr #(.DW (DW), .AW (AW), .PROT (3'd1)) u_chk_sba (
    .clk (clk_dm), .rst_n (dut.w_rst_n_dm), .awaddr (`DN(s_awaddr)), .awlen (`DN(s_awlen)),
    .awsize (`DN(s_awsize)), .awburst (`DN(s_awburst)), .awprot (`DN(s_awprot)), .awvalid (`DN(s_awvalid)),
    .awready (`DN(s_awready)), .wdata (`DN(s_wdata)), .wstrb (`DN(s_wstrb)), .wlast (`DN(s_wlast)),
    .wvalid (`DN(s_wvalid)), .wready (`DN(s_wready)), .bvalid (`DN(s_bvalid)), .bready (`DN(s_bready)),
    .araddr (`DN(s_araddr)), .arlen (`DN(s_arlen)), .arsize (`DN(s_arsize)), .arburst (`DN(s_arburst)),
    .arprot (`DN(s_arprot)), .arvalid (`DN(s_arvalid)), .arready (`DN(s_arready)), .rvalid (`DN(s_rvalid)),
    .rready (`DN(s_rready)));
  tb_chk_apb u_chk_apb (
    .clk (clk_dm), .rst_n (dut.w_rst_n_dm), .psel (`DN(psel)), .penable (`DN(penable)), .pwrite (`DN(pwrite)),
    .paddr (`DN(paddr)), .pstrb (`DN(pstrb)), .pready (`DN(pready)), .pslverr (`DN(pslverr)), .prdata (`DN(prdata)));
`ifdef CFG_ASYNC
  // Protocol checkers at the NoC ports of the wrapper. Skipped: D17 and S22 (the ports go quiet
  // two CLK-NOC edges after the reset level), D19, D20, S19, S20 and A5 (cycle counts of the top).
  tb_chk_axi_sub #(.DW (DW), .AW (AW), .IDW (IDW), .SKIP (32'h001A_0000)) u_chk_dmem_noc (
    .clk (clk_noc), .rst_n (dut.w_rst_n_dm & rst_n_noc), .awid (d_awid), .awaddr (d_awaddr), .awlen (d_awlen),
    .awvalid (d_awvalid), .awready (d_awready), .wvalid (d_wvalid), .wready (d_wready),
    .wlast (d_wlast), .bid (d_bid), .bresp (d_bresp), .bvalid (d_bvalid), .bready (d_bready),
    .arid (d_arid), .araddr (d_araddr), .arlen (d_arlen), .arvalid (d_arvalid),
    .arready (d_arready), .rid (d_rid), .rdata (d_rdata), .rresp (d_rresp), .rlast (d_rlast),
    .rvalid (d_rvalid), .rready (d_rready));
  tb_chk_axi_mgr #(.DW (DW), .AW (AW), .PROT (3'd1), .SKIP (32'h0058_0000)) u_chk_sba_noc (
    .clk (clk_noc), .rst_n (dut.w_rst_n_dm & rst_n_noc), .awaddr (s_awaddr), .awlen (s_awlen),
    .awsize (s_awsize), .awburst (s_awburst), .awprot (s_awprot), .awvalid (s_awvalid),
    .awready (s_awready), .wdata (s_wdata), .wstrb (s_wstrb), .wlast (s_wlast),
    .wvalid (s_wvalid), .wready (s_wready), .bvalid (s_bvalid), .bready (s_bready),
    .araddr (s_araddr), .arlen (s_arlen), .arsize (s_arsize), .arburst (s_arburst),
    .arprot (s_arprot), .arvalid (s_arvalid), .arready (s_arready), .rvalid (s_rvalid),
    .rready (s_rready));
  tb_chk_apb #(.SKIP (32'h0000_0020)) u_chk_apb_noc (
    .clk (clk_noc), .rst_n (dut.w_rst_n_dm & rst_n_noc), .psel (psel), .penable (penable), .pwrite (pwrite),
    .paddr (paddr), .pstrb (pstrb), .pready (pready), .pslverr (pslverr), .prdata (prdata));
`endif
  tb_chk_dmi u_chk_dmi (
    .clk_dm (clk_dm), .rst_n_dm (dut.w_rst_n_dm), .rst_n_tck (dut.w_rst_n_tck),
    .req_dm (dut.w_dmi_req_data_dm),
    .resp_req (dut.w_dmi_resp_req), .resp_data (dut.w_dmi_resp_data_dm));

  // ---------------------------------------------------------------------------------------------
  // Check bookkeeping
  // ---------------------------------------------------------------------------------------------
  int n_chk = 0, n_err = 0, t_chk = 0, t_err = 0;
  string cur_test = "";
  task automatic chk(input logic cond, input string msg);
    n_chk++; t_chk++;
    if (cond !== 1'b1) begin
      n_err++; t_err++;
      $display("CHECK-FAIL [%s] %0t: %s", cur_test, $time, msg);
    end
  endtask

  // ---------------------------------------------------------------------------------------------
  // JTAG and DMI driver (REF-006 6, REF-001 6.1)
  // ---------------------------------------------------------------------------------------------
  int dmi_idle = 8;
  int n_dmi_busy = 0;                  // busy answers seen by the JTAG server (REQ-PERF-001)
  logic [1:0] q_stat = 2'd0;           // op status of the last DMI access
  logic tolerate_busy = 0;             // TC15: a reset may leave the DTM busy; no check failure
  task automatic jstep(input logic m, input logic d, output logic o);
    @(negedge clk_tck); tms <= m; tdi <= d;
    @(posedge clk_tck); o = tdo;
  endtask
  task automatic jtag_tlr();
    logic o;
    repeat (6) jstep(1, 1, o);
    jstep(0, 1, o);
  endtask
  task automatic ir_scan(input logic [4:0] ir, output logic [4:0] cap);
    logic o;
    jstep(1, 1, o); jstep(1, 1, o); jstep(0, 1, o); jstep(0, 1, o);
    for (int i = 0; i < 5; i++) begin jstep(i == 4, ir[i], o); cap[i] = o; end
    jstep(1, 1, o); jstep(0, 1, o);
  endtask
  task automatic dr_scan(input logic [63:0] din, input int len, output logic [63:0] dout);
    logic o;
    dout = 0;
    jstep(1, 1, o); jstep(0, 1, o); jstep(0, 1, o);
    for (int i = 0; i < len; i++) begin jstep(i == len - 1, din[i], o); dout[i] = o; end
    jstep(1, 1, o); jstep(0, 1, o);
  endtask
  task automatic rti(input int n);
    logic o;
    repeat (n) jstep(0, 1, o);
  endtask
  logic [4:0] cur_ir = 5'h01;
  task automatic sel_ir(input logic [4:0] ir);
    logic [4:0] c;
    if (cur_ir != ir) begin ir_scan(ir, c); cur_ir = ir; end
  endtask
  task automatic srv_dtmcs(input logic [31:0] v, output logic [31:0] cap);
    logic [63:0] o;
    sel_ir(5'h10); dr_scan(64'(v), 32, o); cap = o[31:0];
  endtask
  // One dmi scan: returns the captured {addr, data, op}.
  task automatic dmi_scan(input logic [6:0] a, input logic [31:0] d, input logic [1:0] op,
                          output logic [40:0] cap);
    logic [63:0] o;
    sel_ir(5'h11); dr_scan({23'd0, a, d, op}, 41, o); cap = o[40:0];
    rti(dmi_idle);
  endtask
  // DMI access with busy recovery (dmireset and more idle cycles).
  task automatic srv_dmi(input logic [6:0] a, input logic [31:0] d, input logic [1:0] op,
                         output logic [31:0] rd);
    logic [40:0] cap; logic [31:0] c;
    int tries = 0;
    forever begin
      dmi_scan(a, d, op, cap);
      dmi_scan(7'd0, 32'd0, 2'd0, cap);
      if (cap[1:0] == 2'd3) begin
        n_dmi_busy++;
        if (tolerate_busy)
          $display("TC15 the server reads busy and repeats the access: DTM dmistat %0d, IR %h",
                   dut.u_dtm.reg_dmistat, dut.u_dtm.reg_ir);
        srv_dtmcs(32'h0001_0000, c);
        dmi_idle += 4; tries++;
        if (tries > 6) begin if (!tolerate_busy) chk(0, "DMI stays busy"); break; end
      end else break;
    end
    q_stat = cap[1:0];
    rd = cap[33:2];
  endtask
  // JTAG server: one process owns the JTAG pins and runs every DMI and dtmcs access, so that the
  // scan code exists once in the model (Verilator inlines every task call; hundreds of inlined
  // scans make the model too large to optimize).
  logic        q_go = 0, q_done = 0;
  int          q_kind = 0;
  logic [6:0]  q_a;
  logic [31:0] q_d, q_rd;
  logic [1:0]  q_op;
  initial begin : p_jtag_server
    forever begin
      wait (q_go);
      if (q_kind == 0) srv_dmi(q_a, q_d, q_op, q_rd);
      else srv_dtmcs(q_d, q_rd);
      q_done = 1;
      wait (!q_go);
      q_done = 0;
    end
  end
  task automatic jreq(input int kind, input logic [6:0] a, input logic [31:0] d, input logic [1:0] op,
                      output logic [31:0] rd);
    q_kind = kind; q_a = a; q_d = d; q_op = op; q_go = 1;
    wait (q_done);
    rd = q_rd; q_go = 0;
    wait (!q_done);
  endtask
  task automatic dmi_acc(input logic [6:0] a, input logic [31:0] d, input logic [1:0] op,
                         output logic [31:0] rd);
    jreq(0, a, d, op, rd);
  endtask
  task automatic dtmcs_wr(input logic [31:0] v, output logic [31:0] cap);
    jreq(1, 7'd0, v, 2'd0, cap);
  endtask
  task automatic dmi_rd(input logic [6:0] a, output logic [31:0] v);
    dmi_acc(a, 32'd0, 2'd1, v);
  endtask
  task automatic dmi_wr(input logic [6:0] a, input logic [31:0] v);
    logic [31:0] r;
    dmi_acc(a, v, 2'd2, r);
  endtask

  // ---------------------------------------------------------------------------------------------
  // APB driver
  // ---------------------------------------------------------------------------------------------
  initial begin psel = 0; penable = 0; pwrite = 0; paddr = 0; pwdata = 0; pstrb = 0; pprot = 0; end
  task automatic apb(input logic wr, input logic [15:0] a, input logic [31:0] wd,
                     input logic [3:0] st, output logic [31:0] rd, output logic err);
    @(posedge `BUS_CLK);
    psel <= 1; penable <= 0; pwrite <= wr; paddr <= a; pwdata <= wd; pstrb <= wr ? st : 4'd0;
    @(posedge `BUS_CLK); penable <= 1;
    do @(posedge `BUS_CLK); while (!pready && !`BUS_ABORT);
    rd = prdata; err = pslverr;
    psel <= 0; penable <= 0;
  endtask
  task automatic apb_rd(input logic [15:0] a, output logic [31:0] v);
    logic e; apb(0, a, 0, 0, v, e);
  endtask
  task automatic apb_wr(input logic [15:0] a, input logic [31:0] v);
    logic [31:0] r; logic e; apb(1, a, v, 4'hF, r, e);
  endtask

  // ---------------------------------------------------------------------------------------------
  // Debug helpers (REF-001 3 and B)
  // ---------------------------------------------------------------------------------------------
  function automatic logic [31:0] dmctl(input int h, input logic halt, input logic resume);
    return {halt, resume, 4'd0, 10'(h), 15'd0, 1'b1};
  endfunction
  task automatic wait_sts(input int bitn, input logic val, input string what);
    logic [31:0] s; int n = 0;
    do begin dmi_rd(A_DMSTS, s); n++; end while (s[bitn] !== val && n < 40);
    chk(s[bitn] === val, what);
  endtask
  logic skip_auth = 0;                 // TC13 authenticates by itself
  task automatic activate();
    logic [31:0] v;
    dmi_wr(A_DMCTL, 32'h1);
    if (AUTH != 0 && !skip_auth && !auth_state) begin
      dmi_wr(A_AUTHD, 32'hA5A5_0001);
      repeat (40) @(posedge clk_dm);
    end
    dmi_rd(A_DMCTL, v);
    chk(v[0] == 1'b1, "dmactive reads 1");
  endtask
  task automatic halt_hart(input int h);
    dmi_wr(A_DMCTL, dmctl(h, 1, 0));
    wait_sts(9, 1, $sformatf("hart %0d allhalted", h));
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
  endtask
  task automatic resume_hart(input int h);
    dmi_wr(A_DMCTL, dmctl(h, 0, 1));
    wait_sts(17, 1, $sformatf("hart %0d allresumeack", h));
    dmi_wr(A_DMCTL, dmctl(h, 0, 0));
  endtask
  task automatic wait_cmd(output logic [2:0] err);
    logic [31:0] cs; int n = 0;
    do begin dmi_rd(A_ABSCS, cs); n++; end while (cs[12] && n < 60);
    err = cs[10:8];
  endtask
  task automatic clr_cmderr();
    dmi_wr(A_ABSCS, 32'h0000_0700);
  endtask
  function automatic logic [31:0] acc_reg(input logic [15:0] regno, input logic wr,
                                          input logic [2:0] sz, input logic post, input logic xfer,
                                          input logic inc);
    return {8'd0, 1'b0, sz, inc, post, xfer, wr, regno};
  endfunction
  task automatic reg_rd(input logic [15:0] regno, input logic [2:0] sz, output logic [63:0] v,
                        output logic [2:0] err);
    logic [31:0] lo, hi;
    dmi_wr(A_CMD, acc_reg(regno, 0, sz, 0, 1, 0));
    wait_cmd(err);
    dmi_rd(A_DATA0, lo); hi = 0;
    if (sz == 3) dmi_rd(A_DATA1, hi);
    v = {hi, lo};
  endtask
  task automatic reg_wr(input logic [15:0] regno, input logic [2:0] sz, input logic [63:0] v,
                        output logic [2:0] err);
    dmi_wr(A_DATA0, v[31:0]);
    if (sz == 3) dmi_wr(A_DATA1, v[63:32]);
    dmi_wr(A_CMD, acc_reg(regno, 1, sz, 0, 1, 0));
    wait_cmd(err);
  endtask
  localparam logic [2:0] XSZ = (XLEN == 64) ? 3'd3 : 3'd2;
  localparam logic [63:0] XM = (XLEN == 64) ? 64'hFFFF_FFFF_FFFF_FFFF : 64'hFFFF_FFFF;

  // Fresh start between testcases: resets, idle DMI, active DM.
  task automatic reset_all();
    logic [31:0] c;
    rst_n_dm = 0; rst_n_tck = 0; tms = 1; tdi = 1;
    debug_en = GW'(GOPEN); trig_in = '0; scan_mode = 0; sts_unavail = '0; hold = '0; ext_hart_rst = '0;
    mgr_lock = 0; auth_state = 0; cur_ir = 5'h01; dmi_idle = 8; skip_auth = 0;
    // System reset (HDS ASM-014): the harts are reset with the DM and leave reset before it. A hart
    // that stays in the park loop writes HALTED only once and would be unknown to the DM.
    ext_hart_rst = '1;
    repeat (2) @(posedge clk_dm);
    ext_hart_rst = '0;
    repeat (60) @(posedge clk_dm);
    rst_n_dm = 1; rst_n_tck = 1;
    repeat (8) @(posedge clk_tck);
    jtag_tlr();
  endtask

  // ---------------------------------------------------------------------------------------------
  // Waveform windows (R-033): +wave dumps only the armed windows. wf_arm() starts a window at the
  // next DMI request that the DTM launches and keeps it for <ncyc> DM clock cycles;
  // wf_begin()/wf_end() bound a window in time (JTAG-only waveforms). The log line WF-MARK gives
  // the window that scripts/wf_extract.py cuts out of wave.vcd.
  // ---------------------------------------------------------------------------------------------
  logic  wave_on = 0;
  string wf_id = "";
  int    wf_ncyc = 0;
  logic  wf_armed = 0;
  task automatic wf_begin(input string id);
    if (wave_on) begin
      wf_id = id; $dumpon; $display("WF-MARK %s begin %0.0f", id, $realtime * 1000.0);
    end
  endtask
  task automatic wf_end();
    if (wave_on) begin
      #1; $display("WF-MARK %s end %0.0f", wf_id, $realtime * 1000.0); $dumpoff;
    end
  endtask
  task automatic wf_arm(input string id, input int ncyc);
    wf_id = id; wf_ncyc = ncyc; wf_armed = wave_on;
  endtask
  // The window opens when the DTM launches the next request (TCK side, before the crossing).
  always @(posedge clk_tck) begin
    if (wf_armed && dut.w_dmi_req) begin
      wf_armed = 0;
      fork begin
        @(negedge clk_dm);
        wf_begin(wf_id);
        repeat (wf_ncyc) @(posedge clk_dm);
        wf_end();
      end join_none
    end
  end

  `include "tb_rvdbg_tests.svh"

  // ---------------------------------------------------------------------------------------------
  // Controlled faults of the negative runs (R-096): each one breaks a function that one testcase
  // checks; the run of that testcase must then fail.
  // ---------------------------------------------------------------------------------------------
  // Each fault is compiled in by -DTB_FAULT=<n> (a separate build): Verilator 5 does not finish
  // optimizing a model that holds all the force statements at once.
  int fault_id = 0;
// Hardened-gate injection: the signals inj_* are declared with the DUT signals.
// Value to force, captured once before the force. A force that selects its value from the forced
// register becomes 'force r = ~r' in Verilator, which is evaluated again and toggles.
  logic       inj_val = 1'b0;
  if (HARD == 1) begin : g_gate_inj
    always @(posedge inj_gate) begin
      force dut.u_sec.gen_harden.reg_gate_n = dut.u_sec.reg_gate;
      repeat (3) @(posedge clk_dm);
      release dut.u_sec.gen_harden.reg_gate_n;
    end
    always @(posedge inj_req) begin
      inj_val = (inj_kind == 0) ? dut.u_sec.reg_gate : ~dut.u_sec.reg_gate;
      case (inj_kind)
        0: force dut.u_sec.gen_harden.reg_gate_n = inj_val;
        1: force dut.u_sec.reg_gate = inj_val;
        2: force dut.u_sec.reg_sw_lock = inj_code;
        default: force dut.u_sec.gen_harden.reg_gate_alarm = 1'b1;
      endcase
      repeat (3) @(posedge clk_dm);
      case (inj_kind)
        0: release dut.u_sec.gen_harden.reg_gate_n;
        1: release dut.u_sec.reg_gate;
        2: release dut.u_sec.reg_sw_lock;
        default: release dut.u_sec.gen_harden.reg_gate_alarm;
      endcase
    end
    always @(posedge inj_lock) begin
      force dut.u_sec.reg_sw_lock = 4'b0001;
      repeat (3) @(posedge clk_dm);
      release dut.u_sec.reg_sw_lock;
    end
  end

`ifdef TB_FAULT
  initial begin
    fault_id = `TB_FAULT;
    $display("FAULT-INJECTION: %0d", fault_id);
  end
  if (`TB_FAULT == 1) begin : g_fault1 initial force dut.u_dtm.o_jtag_tdo_oe = 1'b0; end // TC01
  if (`TB_FAULT == 2) begin : g_fault2 initial force dut.u_dm_ctrl.reg_flag_resume = '0; end // TC02
  if (`TB_FAULT == 3) begin : g_fault3 initial force dut.u_dm_ctrl.reg_data[0][0] = 1'b0; end // TC03
  if (`TB_FAULT == 4) begin : g_fault4 initial force dut.u_dm_ctrl.w_cmd_unsup = 1'b0; end // TC04
  if (`TB_FAULT == 5) begin : g_fault5 initial force dut.u_dm_ctrl.reg_auto_pb = '0; end // TC05
  if (`TB_FAULT == 6) begin : g_fault6 initial force dut.u_dm_ctrl.o_sba_size = 3'd2; end // TC06
  if (`TB_FAULT == 7) begin : g_fault7 initial force dut.u_dm_ctrl.w_grp_set = '0; end // TC07
  if (`TB_FAULT == 8) begin : g_fault8 initial force dut.u_dm_ctrl.reg_to_en = 1'b0; end // TC08
  if (`TB_FAULT == 9) begin : g_fault9 initial force dut.u_sec.o_sec_gate = 1'b1; end // TC09
  if (`TB_FAULT == 10) begin : g_fault10 initial force dut.u_dm_ctrl.reg_havereset = '0; end // TC10
  if (`TB_FAULT == 11) begin : g_fault11 initial force dut.u_dm_mem.w_addr_nxt = dut.u_dm_mem.reg_addr; end // TC11
  if (`TB_FAULT == 12) begin : g_fault12 initial force dut.u_dm_ctrl.w_aam_inc = 1'b0; end // TC12
  if (`TB_FAULT == 13) begin : g_fault13 initial force dut.u_dm_ctrl.o_auth_wr_valid = 1'b0; end // TC13
  if (`TB_FAULT == 14) begin : g_fault14 initial force dut.u_dm_ctrl.reg_progbuf[0][31] = 1'b0; end // TC14
  if (`TB_FAULT == 15) begin : g_fault15 // TC15: sbaddress auto-increment by twice the size
    initial force dut.u_dm_ctrl.gen_sba.w_sb_addr_inc = dut.u_dm_ctrl.gen_sba.reg_sbaddr + 64'd8;
  end
`endif

  // ---------------------------------------------------------------------------------------------
  // Main
  // ---------------------------------------------------------------------------------------------
  int seed;
  initial begin
    if (!$value$plusargs("SEED=%d", seed)) seed = 1;
    void'($urandom(seed));
    delay_max = 2;
    if (!$value$plusargs("TEST=%s", test_name)) test_name = "ALL";
    if ($test$plusargs("wave")) begin
      wave_on = 1; $dumpfile("wave.vcd"); $dumpvars(0, tb_rvdbg_top); $dumpoff;
    end
`ifdef VLSIT_SYNTHESIS
    $display("SIM-BRANCH: synthesis");
`else
    $display("SIM-BRANCH: metastable seed=%0d", seed);
`endif
    $display("CONFIG: %s harts=%0d xlen=%0d progbuf=%0d absmem=%0d sba=%0d auth=%0d harden=%0d groups=%0d trig=%0d aw=%0d dw=%0d split=%0d dual=%0d",
             `CFG_NAME, NH, XLEN, PB, AMEM, SBA, AUTH, HARD, HG, ET, AW, DW, `CFG_WR_SPLIT, `CFG_EVENT_DUAL);
    run_tests(test_name);
    finish_report();
    $finish;
  end

  initial begin
    #20ms;
    $display("CHECK-FAIL watchdog: simulation time limit");
    n_err++;
    finish_report();
    $finish;
  end

endmodule
