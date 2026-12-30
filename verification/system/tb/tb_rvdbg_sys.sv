// =============================================================================
// Testbench   : tb_rvdbg_sys - system test of the RISC-V debug module with a real CVA6 cluster
// Project     : VLSIT_OPEN_IP_CORE
// Author      : Nguyen Quan and Claude (user)
// Date        : 2026-12-15
// Spec        : spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md (REQ-IF-010, TEST-005, DEP-001, DEP-002)
// Description : DUT 1 = m_rvdbg_top (2 harts, XLEN 32, program buffer 8, abstract memory access).
//               DUT 2 = m_vlsit_riscv_cluster_axi_top of the VLSIT_RISCV_CPU repository, RV32 profile,
//               2 CVA6 harts, read from that repository and not modified. Region 2 of the cluster is
//               the 4 KiB debug window 0x0-0xFFF on the MMIO port (DmBaseAddress 0: HaltAddress 0x800,
//               ExceptionAddress 0x808).
//               * A one-transaction-per-direction AXI4 router sends MMIO accesses below 0x1000 to the
//                 DM debug memory port and the rest to a signature device: 32-bit stores to
//                 0x1000_0000 + 0x100*h are compared with exp_h<h>.hex, 0x600D at +0x80 ends hart h.
//               * o_ctrl_hart_debug_req drives i_hart_debug_req; the halted harts execute the DM ROM.
//               * The debugger model drives JTAG pins only (IR 0x10 dtmcs, 0x11 dmi), as OpenOCD does.
//               * +TEST=OCD...: OpenOCD drives the pins through a socket (tb_rvdbg_ocd.svh, TEST-034).
//               * o_ctrl_ndmreset resets the cluster, not the DM, through a small reset controller.
//               * Tests (+TEST=SYS01|SYS02|SYS03|SYS03W) are in tb_rvdbg_sys_tests.svh; the program images and
//                 the symbol values (sym.hex) come from scripts/sys_run.py.
// =============================================================================
`timescale 1ns/1ps
module tb_rvdbg_sys;
  localparam int HARTS   = 2;
  localparam int PROFILE = 0;
  localparam int NH = 2, XLEN = 32, PB = 8, AW = 32, DW = 64, IDW = 6;
  localparam logic [63:0] MEM_BASE  = 64'h8000_0000;
  localparam int          MEM_WORDS = 131072;               // 1 MiB of 64-bit words
  localparam logic [63:0] MMIO_BASE = 64'h1000_0000;

`include "dut_ports_decl.svh"

  // ---------------------------------------------------------------- CPU cluster (VLSIT_RISCV_CPU, RV32)
  m_vlsit_riscv_cluster_axi_top #(
    .PARA_CPU_NUM(32'(HARTS)), .PARA_TIMING_PROFILE(32'(PROFILE)),
    .PARA_LLC_WAY_NUM(32'd4), .PARA_LLC_NO_LINES(32'd64),
    .PARA_ADDR_REGION_NUM(32'd3),
    .PARA_ADDR_REGION_BASE_LO('{default:32'd0, 0:32'h8000_0000, 1:32'h1000_0000, 2:32'h0000_0000}),
    .PARA_ADDR_REGION_SIZE_LO('{default:32'd0, 0:32'h4000_0000, 1:32'h0000_1000, 2:32'h0000_1000}),
    .PARA_ADDR_REGION_TYPE('{default:32'd0, 0:32'd0, 1:32'd2, 2:32'd2})
  ) u_cpu (
`include "dut_ports_conn.svh"

  // ---------------------------------------------------------------- clocks, reset
  logic clk_tck = 0, rst_n_tck = 0;
  int   cycles = 0;
  always #5  i_clk_cluster = ~i_clk_cluster;            // CLK-DM = cluster clock, 100 MHz
  bit   ocd_mode = 0;                                    // +TEST=OCD...: OpenOCD drives the JTAG pins
  always #17 if (ocd_mode) ocd_tick(); else clk_tck = ~clk_tck;   // TCK 29.4 MHz, asynchronous to CLK-DM
  always @(posedge i_clk_cluster) cycles <= cycles + 1;

  // ---------------------------------------------------------------- reset controller
  // rst_n_por resets everything. ndmreset resets the cluster only: new MMIO transactions are stopped, the
  // accepted ones finish, then the cluster is held in reset until ndmreset = 0 for rst_hold cycles
  // (+RSTHOLD, default 16). So the DM never sees an AXI transaction that is abandoned.
  logic rst_n_por = 0;
  logic soc_rst_req = 0, soc_rst = 0, iso_w = 0, iso_r = 0;
  int   rst_hold = 16, rst_cnt = 0;
  logic dm_ndmreset;
  assign i_rst_n_cluster = rst_n_por & ~soc_rst;

  // ---------------------------------------------------------------- debug module
  logic tms = 1, tdi = 1, tdo, tdo_oe;
  logic [NH-1:0] dm_dbg_req, dm_hart_rst_req;
  logic dm_sec_alarm, dm_int;
  logic dm_auth_wr_valid, dm_auth_rd_valid; logic [31:0] dm_auth_wr_data;
  logic [15:0] apb_paddr = '0; logic [31:0] apb_prdata; logic apb_pready, apb_pslverr;
  // debug memory AXI (router -> DM)
  logic [IDW-1:0] d_awid, d_bid, d_arid, d_rid; logic [AW-1:0] d_awaddr, d_araddr;
  logic [7:0] d_awlen, d_arlen; logic [2:0] d_awsize, d_arsize; logic [1:0] d_awburst, d_arburst;
  logic d_awvalid, d_awready, d_wlast, d_wvalid, d_wready, d_bvalid, d_bready, d_arvalid, d_arready;
  logic d_rlast, d_rvalid, d_rready; logic [DW-1:0] d_wdata, d_rdata; logic [DW/8-1:0] d_wstrb;
  logic [1:0] d_bresp, d_rresp;
  // SBA (PARA_SBA_EN = 0: constant idle, inputs tied)
  logic [0:0] s_awid, s_arid; logic [AW-1:0] s_awaddr, s_araddr; logic [7:0] s_awlen, s_arlen;
  logic [2:0] s_awsize, s_arsize, s_awprot, s_arprot; logic [1:0] s_awburst, s_arburst;
  logic s_awlock, s_arlock; logic [3:0] s_awcache, s_arcache, s_awqos, s_arqos, s_awregion, s_arregion;
  logic s_awvalid, s_wlast, s_wvalid, s_bready, s_arvalid, s_rready;
  logic [DW-1:0] s_wdata; logic [DW/8-1:0] s_wstrb;

  m_rvdbg_top #(
    .PARA_HART_NUM (NH), .PARA_HARTID_BASE (0), .PARA_XLEN (XLEN), .PARA_PROGBUF_SIZE (PB),
    .PARA_ABS_MEM_EN (1), .PARA_SBA_EN (0), .PARA_SBA_AXPROT (1), .PARA_AUTH_EN (0),
    .PARA_GATE_HARDEN (0), .PARA_HALT_GROUP_NUM (0), .PARA_EXT_TRIGGER_NUM (0),
    .PARA_AXI_ADDR_W (AW), .PARA_AXI_DATA_W (DW), .PARA_DMEM_ID_W (IDW), .PARA_SBA_ID_W (1),
    .PARA_IDCODE (32'h1234_5A1F), .PARA_DMEM_WR_SPLIT (0), .PARA_DMEM_EVENT_DUAL (0)
  ) u_dm (
    .i_clk_dm (i_clk_cluster), .i_rst_n_dm (rst_n_por), .i_clk_tck (clk_tck), .i_rst_n_tck (rst_n_tck),
    .i_jtag_tms (tms), .i_jtag_tdi (tdi), .o_jtag_tdo (tdo), .o_jtag_tdo_oe (tdo_oe),
    .o_ctrl_hart_debug_req (dm_dbg_req), .o_ctrl_hart_rst_req (dm_hart_rst_req),
    .i_sts_hart_in_rst ({NH{~i_rst_n_cluster}}), .i_sts_hart_unavailable ('0),
    .o_ctrl_ndmreset (dm_ndmreset), .i_sts_ndmreset_pending (soc_rst_req),
    .i_ctrl_ext_trigger (1'b0), .o_ctrl_ext_trigger (),
    .o_auth_wr_valid (dm_auth_wr_valid), .o_auth_wr_data (dm_auth_wr_data),
    .o_auth_rd_valid (dm_auth_rd_valid), .i_auth_rd_data (32'd0), .i_auth_busy (1'b0),
    .i_auth_ok (1'b1), .i_auth_fail (1'b0), .i_ctrl_debug_en (1'b1),
    .o_sec_alarm (dm_sec_alarm), .i_dft_scan_mode (1'b0),
    .i_apb_paddr (apb_paddr), .i_apb_psel (1'b0), .i_apb_penable (1'b0), .i_apb_pwrite (1'b0),
    .i_apb_pwdata (32'd0), .i_apb_pstrb (4'd0), .i_apb_pprot (3'd0), .o_apb_prdata (apb_prdata),
    .o_apb_pready (apb_pready), .o_apb_pslverr (apb_pslverr), .o_int_rvdbg (dm_int),
    .i_axi_dmem_awid (d_awid), .i_axi_dmem_awaddr (d_awaddr), .i_axi_dmem_awlen (d_awlen),
    .i_axi_dmem_awsize (d_awsize), .i_axi_dmem_awburst (d_awburst), .i_axi_dmem_awlock (1'b0),
    .i_axi_dmem_awcache (4'd0), .i_axi_dmem_awprot (3'd0), .i_axi_dmem_awqos (4'd0),
    .i_axi_dmem_awregion (4'd0), .i_axi_dmem_awvalid (d_awvalid), .o_axi_dmem_awready (d_awready),
    .i_axi_dmem_wdata (d_wdata), .i_axi_dmem_wstrb (d_wstrb), .i_axi_dmem_wlast (d_wlast),
    .i_axi_dmem_wvalid (d_wvalid), .o_axi_dmem_wready (d_wready), .o_axi_dmem_bid (d_bid),
    .o_axi_dmem_bresp (d_bresp), .o_axi_dmem_bvalid (d_bvalid), .i_axi_dmem_bready (d_bready),
    .i_axi_dmem_arid (d_arid), .i_axi_dmem_araddr (d_araddr), .i_axi_dmem_arlen (d_arlen),
    .i_axi_dmem_arsize (d_arsize), .i_axi_dmem_arburst (d_arburst), .i_axi_dmem_arlock (1'b0),
    .i_axi_dmem_arcache (4'd0), .i_axi_dmem_arprot (3'd0), .i_axi_dmem_arqos (4'd0),
    .i_axi_dmem_arregion (4'd0), .i_axi_dmem_arvalid (d_arvalid), .o_axi_dmem_arready (d_arready),
    .o_axi_dmem_rid (d_rid), .o_axi_dmem_rdata (d_rdata), .o_axi_dmem_rresp (d_rresp),
    .o_axi_dmem_rlast (d_rlast), .o_axi_dmem_rvalid (d_rvalid), .i_axi_dmem_rready (d_rready),
    .o_axi_sba_awid (s_awid), .o_axi_sba_awaddr (s_awaddr), .o_axi_sba_awlen (s_awlen),
    .o_axi_sba_awsize (s_awsize), .o_axi_sba_awburst (s_awburst), .o_axi_sba_awlock (s_awlock),
    .o_axi_sba_awcache (s_awcache), .o_axi_sba_awprot (s_awprot), .o_axi_sba_awqos (s_awqos),
    .o_axi_sba_awregion (s_awregion), .o_axi_sba_awvalid (s_awvalid), .i_axi_sba_awready (1'b0),
    .o_axi_sba_wdata (s_wdata), .o_axi_sba_wstrb (s_wstrb), .o_axi_sba_wlast (s_wlast),
    .o_axi_sba_wvalid (s_wvalid), .i_axi_sba_wready (1'b0), .i_axi_sba_bid (1'b0),
    .i_axi_sba_bresp (2'b00), .i_axi_sba_bvalid (1'b0), .o_axi_sba_bready (s_bready),
    .o_axi_sba_arid (s_arid), .o_axi_sba_araddr (s_araddr), .o_axi_sba_arlen (s_arlen),
    .o_axi_sba_arsize (s_arsize), .o_axi_sba_arburst (s_arburst), .o_axi_sba_arlock (s_arlock),
    .o_axi_sba_arcache (s_arcache), .o_axi_sba_arprot (s_arprot), .o_axi_sba_arqos (s_arqos),
    .o_axi_sba_arregion (s_arregion), .o_axi_sba_arvalid (s_arvalid), .i_axi_sba_arready (1'b0),
    .i_axi_sba_rid (1'b0), .i_axi_sba_rdata ('0), .i_axi_sba_rresp (2'b00),
    .i_axi_sba_rlast (1'b0), .i_axi_sba_rvalid (1'b0), .o_axi_sba_rready (s_rready)
  );

  // Debug request: the DM output goes straight to the cluster (same clock domain).
  // +FAULT=<n> (negative runs, R-096): 1 = the debug request never reaches the harts;
  // 2 = the RESUME bit of the FLAGS bytes (0x400-0x41F) read by the harts is cleared.
  int fault = 0;
  initial void'($value$plusargs("FAULT=%d", fault));
  assign i_hart_debug_req = (fault == 1) ? '0 : dm_dbg_req;

  // ---------------------------------------------------------------- memory port: AXI4 memory model
  logic [63:0] memory [0:MEM_WORDS-1];
  logic mw_act = 0, mr_act = 0;
  logic [63:0] mw_addr, mr_addr;
  logic [7:0]  mw_left, mr_left, mw_len, mr_len;
  logic [2:0]  mw_size, mr_size;
  logic [1:0]  mw_burst, mr_burst;
  logic [6:0]  mw_id, mr_id;
  int tb_err = 0;
  assign i_axi_mem_awready = !mw_act && !i_axi_mem_bvalid && (cycles % 3 == 0);
  assign i_axi_mem_wready  = mw_act && (cycles % 2 == 1);
  assign i_axi_mem_arready = !mr_act && !i_axi_mem_rvalid && (cycles % 3 == 1);
  function automatic int midx(input logic [63:0] a);
    if (a < MEM_BASE || a >= MEM_BASE + 64'(MEM_WORDS) * 8) begin
      $display("TB ERROR: memory access outside the model %h", a);
      tb_err++;
      return 0;
    end
    return int'((a - MEM_BASE) >> 3);
  endfunction
  function automatic logic [63:0] incr_wrap(input logic [63:0] a, input logic [2:0] s, input logic [1:0] b,
                                            input logic [7:0] len);
    logic [63:0] nxt, span;
    nxt  = a + (64'd1 << s);
    span = (64'(len) + 1) << s;
    if (b == 2'b10) nxt = (a & ~(span - 1)) | (nxt & (span - 1));
    return nxt;
  endfunction
  always @(posedge i_clk_cluster) begin
    if (!i_rst_n_cluster) begin
      mw_act <= 0; mr_act <= 0;
      i_axi_mem_bvalid <= 0; i_axi_mem_bid <= 0; i_axi_mem_bresp <= 0;
      i_axi_mem_rvalid <= 0; i_axi_mem_rid <= 0; i_axi_mem_rdata <= 0; i_axi_mem_rresp <= 0; i_axi_mem_rlast <= 0;
    end else begin
      if (o_axi_mem_awvalid && i_axi_mem_awready) begin
        mw_act <= 1; mw_addr <= o_axi_mem_awaddr; mw_left <= o_axi_mem_awlen; mw_len <= o_axi_mem_awlen;
        mw_size <= o_axi_mem_awsize; mw_id <= o_axi_mem_awid; mw_burst <= o_axi_mem_awburst;
      end
      if (o_axi_mem_wvalid && i_axi_mem_wready) begin
        for (int b = 0; b < 8; b++)
          if (o_axi_mem_wstrb[b]) memory[midx(mw_addr)][b*8 +: 8] <= o_axi_mem_wdata[b*8 +: 8];
        if (mw_left == 0) begin
          mw_act <= 0; i_axi_mem_bvalid <= 1; i_axi_mem_bid <= mw_id; i_axi_mem_bresp <= 2'b00;
        end else begin
          mw_left <= mw_left - 1'b1; mw_addr <= incr_wrap(mw_addr, mw_size, mw_burst, mw_len);
        end
      end
      if (i_axi_mem_bvalid && o_axi_mem_bready) i_axi_mem_bvalid <= 0;
      if (o_axi_mem_arvalid && i_axi_mem_arready) begin
        mr_act <= 1; mr_addr <= o_axi_mem_araddr; mr_left <= o_axi_mem_arlen; mr_len <= o_axi_mem_arlen;
        mr_size <= o_axi_mem_arsize; mr_id <= o_axi_mem_arid; mr_burst <= o_axi_mem_arburst;
      end
      if (mr_act && !i_axi_mem_rvalid) begin
        i_axi_mem_rvalid <= 1; i_axi_mem_rid <= mr_id; i_axi_mem_rdata <= memory[midx(mr_addr)];
        i_axi_mem_rresp <= 2'b00; i_axi_mem_rlast <= (mr_left == 0);
      end
      if (i_axi_mem_rvalid && o_axi_mem_rready) begin
        i_axi_mem_rvalid <= 0;
        if (mr_left == 0) mr_act <= 0;
        else begin mr_left <= mr_left - 1'b1; mr_addr <= incr_wrap(mr_addr, mr_size, mr_burst, mr_len); end
      end
    end
  end

  // ---------------------------------------------------------------- MMIO port: router to DM or device
  // One outstanding transaction per direction. The AW / AR address selects the target; W follows the
  // accepted AW (a subordinate may wait for AWVALID before WREADY, AMBA A3.3.1).
  localparam logic [63:0] DBG_TOP = 64'h1000;
  logic w_busy = 0, w_dm = 0, r_busy = 0, r_dm = 0;
  wire  aw_to_dm = (o_axi_mmio_awaddr < DBG_TOP);
  wire  ar_to_dm = (o_axi_mmio_araddr < DBG_TOP);
  // device side
  logic x_awvalid, x_awready, x_wvalid, x_wready, x_bvalid, x_bready, x_arvalid, x_arready, x_rvalid, x_rready;
  logic [5:0] x_bid, x_rid; logic [63:0] x_rdata; logic x_rlast;

  assign d_awvalid = o_axi_mmio_awvalid && !w_busy && !iso_w && aw_to_dm;
  assign x_awvalid = o_axi_mmio_awvalid && !w_busy && !iso_w && !aw_to_dm;
  assign i_axi_mmio_awready = !w_busy && !iso_w && (aw_to_dm ? d_awready : x_awready);
  assign d_awid = o_axi_mmio_awid; assign d_awaddr = o_axi_mmio_awaddr[AW-1:0]; assign d_awlen = o_axi_mmio_awlen;
  assign d_awsize = o_axi_mmio_awsize; assign d_awburst = o_axi_mmio_awburst;
  assign d_wvalid = o_axi_mmio_wvalid && w_busy && w_dm;
  assign x_wvalid = o_axi_mmio_wvalid && w_busy && !w_dm;
  assign i_axi_mmio_wready = w_busy && (w_dm ? d_wready : x_wready);
  assign d_wdata = o_axi_mmio_wdata; assign d_wstrb = o_axi_mmio_wstrb; assign d_wlast = o_axi_mmio_wlast;
  assign i_axi_mmio_bvalid = w_busy && (w_dm ? d_bvalid : x_bvalid);
  assign i_axi_mmio_bid    = w_dm ? d_bid : x_bid;
  assign i_axi_mmio_bresp  = w_dm ? d_bresp : 2'b00;
  assign d_bready = o_axi_mmio_bready && w_busy && w_dm;
  assign x_bready = o_axi_mmio_bready && w_busy && !w_dm;

  assign d_arvalid = o_axi_mmio_arvalid && !r_busy && !iso_r && ar_to_dm;
  assign x_arvalid = o_axi_mmio_arvalid && !r_busy && !iso_r && !ar_to_dm;
  assign i_axi_mmio_arready = !r_busy && !iso_r && (ar_to_dm ? d_arready : x_arready);
  assign d_arid = o_axi_mmio_arid; assign d_araddr = o_axi_mmio_araddr[AW-1:0]; assign d_arlen = o_axi_mmio_arlen;
  assign d_arsize = o_axi_mmio_arsize; assign d_arburst = o_axi_mmio_arburst;
  assign i_axi_mmio_rvalid = r_busy && (r_dm ? d_rvalid : x_rvalid);
  assign i_axi_mmio_rid    = r_dm ? d_rid : x_rid;
  logic [11:0] r_addr;
  wire  flags_rd = (fault == 2) && (r_addr[11:5] == 7'h20);         // FLAGS window 0x400-0x41F
  assign i_axi_mmio_rdata  = r_dm ? (flags_rd ? (d_rdata & ~64'h0202_0202_0202_0202) : d_rdata) : x_rdata;
  assign i_axi_mmio_rresp  = r_dm ? d_rresp : 2'b00;
  assign i_axi_mmio_rlast  = r_dm ? d_rlast : x_rlast;
  assign d_rready = o_axi_mmio_rready && r_busy && r_dm;
  assign x_rready = o_axi_mmio_rready && r_busy && !r_dm;

  int n_dm_rd = 0, n_dm_wr = 0, n_dm_err = 0;
  always @(posedge i_clk_cluster) begin
    if (!i_rst_n_cluster) begin
      w_busy <= 0; r_busy <= 0;
    end else begin
      if (o_axi_mmio_awvalid && i_axi_mmio_awready) begin w_busy <= 1; w_dm <= aw_to_dm; end
      if (i_axi_mmio_bvalid && o_axi_mmio_bready) begin
        w_busy <= 0;
        if (w_dm) begin n_dm_wr++; if (d_bresp != 2'b00) n_dm_err++; end
      end
      if (o_axi_mmio_arvalid && i_axi_mmio_arready) begin r_busy <= 1; r_dm <= ar_to_dm; r_addr <= o_axi_mmio_araddr[11:0]; end
      if (i_axi_mmio_rvalid && o_axi_mmio_rready && i_axi_mmio_rlast) begin
        r_busy <= 0;
        if (r_dm) n_dm_rd++;
      end
      if (r_dm && d_rvalid && d_rready && d_rresp != 2'b00) n_dm_err++;
    end
  end

  // Reset controller of the ndmreset request. An address already offered to a subordinate is accepted first.
  always @(posedge i_clk_cluster) begin
    if (!rst_n_por) begin
      soc_rst_req <= 0; soc_rst <= 0; iso_w <= 0; iso_r <= 0; rst_cnt <= 0;
    end else if (dm_ndmreset) begin
      soc_rst_req <= 1; rst_cnt <= rst_hold;
      if (!(o_axi_mmio_awvalid && !w_busy && !i_axi_mmio_awready)) iso_w <= 1;
      if (!(o_axi_mmio_arvalid && !r_busy && !i_axi_mmio_arready)) iso_r <= 1;
      if (iso_w && iso_r && !w_busy && !r_busy) soc_rst <= 1;
    end else if (soc_rst_req) begin
      if (!soc_rst) begin                                          // short request: finish the isolation
        if (!(o_axi_mmio_awvalid && !w_busy && !i_axi_mmio_awready)) iso_w <= 1;
        if (!(o_axi_mmio_arvalid && !r_busy && !i_axi_mmio_arready)) iso_r <= 1;
        if (iso_w && iso_r && !w_busy && !r_busy) soc_rst <= 1;
      end else if (rst_cnt > 0) rst_cnt <= rst_cnt - 1;
      else begin soc_rst <= 0; soc_rst_req <= 0; iso_w <= 0; iso_r <= 0; end
    end
  end

  // +ARLOG: print the MMIO read and write addresses other than the park-loop flag poll of hart 0.
  always @(posedge i_clk_cluster) if ($test$plusargs("ARLOG") && i_rst_n_cluster) begin
    if (o_axi_mmio_arvalid && i_axi_mmio_arready && o_axi_mmio_araddr[11:0] != 12'h400)
      $display("[%0d] MMIO AR id %h addr %h len %0d size %0d", cycles, o_axi_mmio_arid, o_axi_mmio_araddr,
               o_axi_mmio_arlen, o_axi_mmio_arsize);
    if (o_axi_mmio_awvalid && i_axi_mmio_awready)
      $display("[%0d] MMIO AW id %h addr %h", cycles, o_axi_mmio_awid, o_axi_mmio_awaddr);
  end

  // ---------------------------------------------------------------- signature device (0x1000_0000)
  localparam int MAXCHK = 64;
  logic [31:0] exp0 [0:MAXCHK-1], exp1 [0:MAXCHK-1];
  logic [31:0] meta [0:7];
  int got_cnt [2] = '{0, 0};
  logic [1:0] done = '0;
  int pass_cnt = 0, fail_cnt = 0;
  logic x_aw = 0; logic [63:0] x_addr; logic [5:0] x_id;
  assign x_awready = !x_aw && !x_bvalid;
  assign x_wready  = x_aw;
  assign x_arready = !x_rvalid;
  task automatic sig_write(input logic [63:0] a, input logic [63:0] d);
    logic [31:0] v; int h, off;
    v = a[2] ? d[63:32] : d[31:0];
    h = int'((a - MMIO_BASE) >> 8); off = int'(a[7:0]);
    if (a < MMIO_BASE || a >= MMIO_BASE + 64'h200) begin
      $display("TB ERROR: device write outside the signature window %h", a); tb_err++;
    end else if (off == 0) begin
      if (got_cnt[h] >= int'(meta[h])) begin
        $display("CHECK h%0d #%0d FAIL extra value %h", h, got_cnt[h], v); fail_cnt++;
      end else if (v === (h == 0 ? exp0[got_cnt[h]] : exp1[got_cnt[h]])) begin
        $display("CHECK h%0d #%0d PASS %h", h, got_cnt[h], v); pass_cnt++;
      end else begin
        $display("CHECK h%0d #%0d FAIL got %h expected %h", h, got_cnt[h], v,
                 (h == 0 ? exp0[got_cnt[h]] : exp1[got_cnt[h]])); fail_cnt++;
      end
      got_cnt[h]++;
    end else if (off == 32'h80) begin
      if (v != 32'h600D) begin $display("CHECK h%0d DONE FAIL code %h", h, v); fail_cnt++; end
      done[h] = 1'b1;
      $display("[%0t] hart %0d done", $time, h);
    end
  endtask
  always @(posedge i_clk_cluster) begin
    if (!i_rst_n_cluster) begin
      x_aw <= 0; x_bvalid <= 0; x_bid <= 0; x_rvalid <= 0; x_rid <= 0; x_rdata <= 0; x_rlast <= 0;
    end else begin
      if (x_awvalid && x_awready) begin x_aw <= 1; x_addr <= o_axi_mmio_awaddr; x_id <= o_axi_mmio_awid; end
      if (x_wvalid && x_wready) begin
        sig_write(x_addr, o_axi_mmio_wdata);
        if (o_axi_mmio_wlast) begin x_aw <= 0; x_bvalid <= 1; x_bid <= x_id; end
        else x_addr <= x_addr + 64'd8;
      end
      if (x_bvalid && x_bready) x_bvalid <= 0;
      if (x_arvalid && x_arready) begin
        $display("TB ERROR: device read %h (no readable device register)", o_axi_mmio_araddr); tb_err++;
        x_rvalid <= 1; x_rid <= o_axi_mmio_arid; x_rdata <= 64'hDEAD_BEEF_DEAD_BEEF; x_rlast <= 1;
      end
      if (x_rvalid && x_rready) x_rvalid <= 0;
    end
  end

  // ---------------------------------------------------------------- debugger: JTAG and DMI
  localparam logic [6:0] A_DATA0 = 7'h04, A_DATA1 = 7'h05, A_DMCTL = 7'h10, A_DMSTS = 7'h11,
                         A_HINFO = 7'h12, A_HAWSEL = 7'h14, A_HAWIN = 7'h15, A_ABSCS = 7'h16,
                         A_CMD = 7'h17, A_PB0 = 7'h20, A_HSUM0 = 7'h40;
  int dmi_idle = 8;
  int chk_pass = 0, chk_fail = 0;
  task automatic chk(input bit c, input string what);
    if (c) chk_pass++;
    else begin chk_fail++; $display("[%0t] CHECK FAIL: %s", $time, what); $fflush; end
  endtask

  task automatic jstep(input logic m, input logic d, output logic o);
    @(negedge clk_tck); tms <= m; tdi <= d;
    @(posedge clk_tck); o = tdo;
  endtask
  task automatic jtag_tlr();
    logic o;
    repeat (6) jstep(1, 1, o);
    jstep(0, 1, o);
  endtask
  task automatic ir_scan(input logic [4:0] ir);
    logic o;
    jstep(1, 1, o); jstep(1, 1, o); jstep(0, 1, o); jstep(0, 1, o);
    for (int i = 0; i < 5; i++) jstep(i == 4, ir[i], o);
    jstep(1, 1, o); jstep(0, 1, o);
  endtask
  task automatic dr_scan(input logic [63:0] din, input int len, output logic [63:0] dout);
    logic o;
    dout = 0;
    jstep(1, 1, o); jstep(0, 1, o); jstep(0, 1, o);
    for (int i = 0; i < len; i++) begin jstep(i == len - 1, din[i], o); dout[i] = o; end
    jstep(1, 1, o); jstep(0, 1, o);
  endtask
  logic [4:0] cur_ir = 5'h01;
  task automatic sel_ir(input logic [4:0] ir);
    if (cur_ir != ir) begin ir_scan(ir); cur_ir = ir; end
  endtask
  task automatic srv_dtmcs(input logic [31:0] v, output logic [31:0] cap);
    logic [63:0] o;
    sel_ir(5'h10); dr_scan(64'(v), 32, o); cap = o[31:0];
  endtask
  task automatic srv_dmi(input logic [6:0] a, input logic [31:0] d, input logic [1:0] op, output logic [31:0] rd);
    logic [63:0] o; logic [31:0] c; int tries = 0;
    forever begin
      sel_ir(5'h11); dr_scan({23'd0, a, d, op}, 41, o);
      repeat (dmi_idle) jstep(0, 1, c[0]);
      dr_scan(64'd0, 41, o);
      repeat (dmi_idle) jstep(0, 1, c[0]);
      if (o[1:0] == 2'd3) begin                       // busy: dmireset, more idle cycles, retry
        srv_dtmcs(32'h0001_0000, c);
        dmi_idle += 4; tries++;
        if (tries > 6) begin chk(0, "DMI stays busy"); break; end
      end else break;
    end
    rd = o[33:2];
  endtask
  // One process owns the JTAG pins (keeps one copy of the scan code in the Verilator model).
  logic q_go = 0, q_done = 0; int q_kind = 0; logic [6:0] q_a; logic [31:0] q_d, q_rd; logic [1:0] q_op;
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
  task automatic dmi_rd(input logic [6:0] a, output logic [31:0] v);
    jreq(0, a, 32'd0, 2'd1, v);
  endtask
  task automatic dmi_wr(input logic [6:0] a, input logic [31:0] v);
    logic [31:0] r;
    jreq(0, a, v, 2'd2, r);
  endtask

  // ---------------------------------------------------------------- debugger: run control and access
  int hsel = 0;
  function automatic logic [31:0] ctl(input int h, input logic [31:0] extra);
    return extra | (32'(h) << 16) | 32'h1;                       // dmactive = 1, hartsello = h
  endfunction
  // Polls dmstatus until (dmstatus & mask) == mask; returns 0 on time-out.
  task automatic wait_sts(input logic [31:0] mask, input int tries, output bit ok);
    logic [31:0] s;
    ok = 0;
    for (int i = 0; i < tries; i++) begin
      dmi_rd(A_DMSTS, s);
      if ((s & mask) == mask) begin ok = 1; break; end
    end
  endtask
  task automatic select(input int h);
    hsel = h; dmi_wr(A_DMCTL, ctl(h, 0));
  endtask
  task automatic halt(input int h);
    bit ok;
    select(h);
    dmi_wr(A_DMCTL, ctl(h, 32'h8000_0000));                    // haltreq
    wait_sts(32'h0000_0200, 50, ok);                             // allhalted
    chk(ok, $sformatf("hart %0d halts on haltreq", h));
    dmi_wr(A_DMCTL, ctl(h, 0));
  endtask
  task automatic resume(input int h);
    bit ok;
    select(h);
    dmi_wr(A_DMCTL, ctl(h, 32'h4000_0000));                    // resumereq
    wait_sts(32'h0002_0000, 50, ok);                             // allresumeack
    chk(ok, $sformatf("hart %0d acknowledges resumereq", h));
    dmi_wr(A_DMCTL, ctl(h, 0));
  endtask
  task automatic is_halted(input int h, output bit halted);
    logic [31:0] s;
    select(h); dmi_rd(A_DMSTS, s); halted = s[9];
  endtask
  // Abstract command; returns cmderr and clears it.
  task automatic cmd(input logic [31:0] c, output logic [2:0] err);
    logic [31:0] s;
    dmi_wr(A_CMD, c);
    for (int i = 0; i < 100; i++) begin
      dmi_rd(A_ABSCS, s);
      if (!s[12]) break;
    end
    err = s[10:8];
    if (s[12]) begin chk(0, "abstract command stays busy"); err = 3'd7; end
    if (err != 0) dmi_wr(A_ABSCS, 32'h0000_0700);
  endtask
  task automatic reg_rd(input logic [15:0] regno, output logic [31:0] v);
    logic [2:0] e;
    cmd(32'h0022_0000 | 32'(regno), e);                       // aarsize 2, transfer
    chk(e == 0, $sformatf("read register 0x%04h: cmderr %0d", regno, e));
    dmi_rd(A_DATA0, v);
  endtask
  task automatic reg_wr(input logic [15:0] regno, input logic [31:0] v);
    logic [2:0] e;
    dmi_wr(A_DATA0, v);
    cmd(32'h0023_0000 | 32'(regno), e);                       // aarsize 2, transfer, write
    chk(e == 0, $sformatf("write register 0x%04h: cmderr %0d", regno, e));
  endtask
  task automatic mem_rd(input logic [31:0] a, output logic [31:0] v);
    logic [2:0] e;
    dmi_wr(A_DATA1, a);
    cmd(32'h0220_0000, e);                                      // Access Memory, aamsize 2
    chk(e == 0, $sformatf("read memory %h: cmderr %0d", a, e));
    dmi_rd(A_DATA0, v);
  endtask
  task automatic mem_wr(input logic [31:0] a, input logic [31:0] v);
    logic [2:0] e;
    dmi_wr(A_DATA0, v); dmi_wr(A_DATA1, a);
    cmd(32'h0221_0000, e);                                      // Access Memory, aamsize 2, write
    chk(e == 0, $sformatf("write memory %h: cmderr %0d", a, e));
  endtask
  // fence.i through the program buffer (postexec, no transfer), as a debugger does after a code patch.
  task automatic fence_i();
    logic [2:0] e;
    dmi_wr(A_PB0, 32'h0000_100F);                               // fence.i
    dmi_wr(A_PB0 + 7'd1, 32'h0010_0073);                       // ebreak
    cmd(32'h0024_1000, e);                                      // aarsize 2, postexec, regno 0x1000
    chk(e == 0, $sformatf("program buffer fence.i: cmderr %0d", e));
  endtask

  localparam logic [15:0] R_DCSR = 16'h07B0, R_DPC = 16'h07B1, R_TSEL = 16'h07A0, R_TD1 = 16'h07A1,
                          R_TD2 = 16'h07A2, R_TINFO = 16'h07A4;
  function automatic logic [15:0] gpr(input int x); return 16'h1000 + 16'(x); endfunction

  // ---------------------------------------------------------------- run control
  string run_dir, test;
  string phase = "reset";
  logic [31:0] sym [0:31];
  int timeout = 3_000_000;
  task automatic wait_done(input int max_cycles);
    int t0;
    t0 = cycles;
    while (done != 2'b11 && cycles - t0 < max_cycles) @(posedge i_clk_cluster);
    chk(done == 2'b11, "both harts report done");
  endtask

`include "tb_rvdbg_sys_tests.svh"
`include "tb_rvdbg_ocd.svh"
`ifdef RVDBG_SYS_PROBE                                    // needs a CPU built with Sdtrig = 1
`include "tb_rvdbg_sys_probe.svh"
`endif

  initial begin
    if (!$value$plusargs("RUN=%s", run_dir)) $fatal(1, "+RUN=<folder> required");
    if (!$value$plusargs("TEST=%s", test)) $fatal(1, "+TEST=SYS01|SYS02|SYS03|SYS03W|SYS04|SYS05 required");
    void'($value$plusargs("TIMEOUT=%d", timeout));
    void'($value$plusargs("RSTHOLD=%d", rst_hold));
    ocd_mode = (test.len() > 3) && (test.substr(0, 2) == "OCD");
    for (int i = 0; i < MEM_WORDS; i++) memory[i] = '0;
    $readmemh({run_dir, "/program.hex"}, memory);
    $readmemh({run_dir, "/meta.hex"}, meta);
    $readmemh({run_dir, "/sym.hex"}, sym);
    if (meta[0] != 0) $readmemh({run_dir, "/exp_h0.hex"}, exp0);
    if (meta[1] != 0) $readmemh({run_dir, "/exp_h1.hex"}, exp1);
    if ($test$plusargs("WAVE")) begin                            // VCD only on request (about 30 kB per cycle)
      $dumpfile({run_dir, "/wave.vcd"});
      $dumpvars(1, tb_rvdbg_sys);
    end
    $display("RUN %s test=%s", run_dir, test);
    i_boot_addr = 64'h8000_0000;
    {i_int_msip, i_int_mtip, i_int_meip, i_int_ssip, i_int_stip, i_int_seip} = '0;
    {i_axil_awaddr, i_axil_awprot, i_axil_awvalid, i_axil_wdata, i_axil_wstrb, i_axil_wvalid, i_axil_bready} = '0;
    {i_axil_araddr, i_axil_arprot, i_axil_arvalid, i_axil_rready} = '0;
    i_clk_cluster = 0; rst_n_por = 0;
    repeat (10) @(negedge i_clk_cluster);
    rst_n_por = 1; rst_n_tck = 1;
    if (ocd_mode) begin ocd_session(); finish_test(); end
    jtag_tlr();
    case (test)
      "SYS01": sys01();
      "SYS02": sys02();
      "SYS03": sys03(1'b0);
      "SYS03W": sys03(1'b1);
      "SYS04", "SYS05": sys04();
      default: $fatal(1, "unknown test %s", test);
    endcase
    finish_test();
  end

  // Heartbeat: progress is visible in sim.log even when the run is stopped from outside.
  always @(posedge i_clk_cluster) if (cycles % 20000 == 0) begin
    $display("[%0t] cycle %0d phase=%s done=%b checks %0d/%0d dm rd/wr %0d/%0d", $time, cycles, phase, done,
             chk_pass, chk_fail, n_dm_rd, n_dm_wr);
    $fflush;
  end
  always @(posedge i_clk_cluster) if (cycles > timeout) begin
    $display("CHECK watchdog FAIL: done=%b after %0d cycles", done, cycles);
    chk_fail++;
    finish_test();
  end

  task automatic finish_test();
    for (int h = 0; h < 2; h++)
      if (got_cnt[h] != int'(meta[h])) begin
        $display("CHECK h%0d count FAIL got %0d values, expected %0d", h, got_cnt[h], meta[h]); fail_cnt++;
      end
    if (n_dm_rd == 0 || n_dm_wr == 0) begin
      $display("CHECK FAIL: no hart access reached the DM (reads %0d, writes %0d)", n_dm_rd, n_dm_wr); chk_fail++;
    end
    if (n_dm_err != 0) begin $display("CHECK FAIL: %0d DM error responses", n_dm_err); chk_fail++; end
    $display("hart accesses to the DM: %0d reads, %0d writes", n_dm_rd, n_dm_wr);
    $display("signature checks passed: %0d, failed: %0d", pass_cnt, fail_cnt);
    $display("debugger checks passed: %0d, failed: %0d", chk_pass, chk_fail);
    $display("testbench errors: %0d", tb_err);
    if (fail_cnt == 0 && chk_fail == 0 && tb_err == 0) $display("RESULT: PASS cycles=%0d", cycles);
    else $display("RESULT: FAIL cycles=%0d", cycles);
    $fflush;
    $finish;
  endtask
endmodule
