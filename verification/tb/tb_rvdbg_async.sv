// -----------------------------------------------------------------------------------------------
// Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system, verification
// Author  : Nguyen Quan and Claude (user)
// File    : tb_rvdbg_async.sv
// Purpose : Unit testbench of the asynchronous wrapper halves m_rvdbg_async_noc and
//           m_rvdbg_async_dbg connected back to back (HDS 6.6). Random traffic runs on the debug
//           memory write and read, SBA write and read, and APB ports while the NoC reset is
//           asserted at random times. The payload is a function of the address, so a stale, lost
//           or mispaired response or beat is seen as a data error; a stuck port ends in the
//           watchdog. +SEED, +NOCRST=0|1, +NOCHALF / +DMHALF (ps), +TXN (transfers per port).
// -----------------------------------------------------------------------------------------------
`timescale 1ns/1ps
`ifndef CFG_AXI_ADDR_W
  `define CFG_AXI_ADDR_W 64
`endif
`ifndef CFG_AXI_DATA_W
  `define CFG_AXI_DATA_W 64
`endif

module tb_rvdbg_async;
  localparam int AW = `CFG_AXI_ADDR_W, DW = `CFG_AXI_DATA_W, SW = DW / 8, IDW = 4;
  localparam int AXW = IDW + 25, WW = DW + SW + 1, BW = IDW + 2, RW = IDW + DW + 3;
  localparam int SAXW = AW + 6, SWW = DW + SW, SRW = DW + 2;

  logic clk_noc = 0, clk_dm = 0, rst_n_dm = 0, rst_n_noc = 0;
  int noc_half = 1000, dm_half = 625, txn = 400, noc_rst_en = 1, stuck = 0;
  always #(noc_half * 1ps) clk_noc = ~clk_noc;
  always #(dm_half * 1ps) clk_dm = ~clk_dm;

  int n_err = 0;
  task automatic err(input string s);
    n_err++; if (n_err < 20) $display("CHECK-FAIL %0t: %s", $time, s);
  endtask
  function automatic logic [DW-1:0] f(input logic [31:0] a);     // payload of a word address
    logic [63:0] v;
    v = {a ^ 32'h5A5A_1234, a * 32'h9E37_79B1};
    return DW'(v);
  endfunction
  function automatic logic rnd(input int pct); return $urandom_range(99, 0) < pct; endfunction

  // ---- NoC side ports ------------------------------------------------------------------------
  logic [IDW-1:0] n_awid, n_bid, n_arid, n_rid; logic [11:0] n_awaddr, n_araddr;
  logic [7:0] n_awlen, n_arlen; logic n_awvalid, n_awready, n_wlast, n_wvalid, n_wready, n_bvalid;
  logic n_bready, n_arvalid, n_arready, n_rlast, n_rvalid, n_rready; logic [1:0] n_bresp, n_rresp;
  logic [DW-1:0] n_wdata, n_rdata; logic [SW-1:0] n_wstrb;
  logic [0:0] m_awid, m_arid; logic [AW-1:0] m_awaddr, m_araddr; logic [7:0] m_awlen, m_arlen;
  logic [2:0] m_awsize, m_arsize, m_awprot, m_arprot; logic [1:0] m_awburst, m_arburst;
  logic m_awlock, m_arlock, m_awvalid, m_awready, m_wlast, m_wvalid, m_wready, m_bvalid, m_bready;
  logic [3:0] m_awcache, m_awqos, m_awregion, m_arcache, m_arqos, m_arregion;
  logic m_arvalid, m_arready, m_rvalid, m_rready; logic [1:0] m_bresp, m_rresp;
  logic [DW-1:0] m_wdata, m_rdata; logic [SW-1:0] m_wstrb;
  logic [15:0] p_paddr; logic p_psel, p_penable, p_pwrite, p_pready, p_pslverr;
  logic [31:0] p_pwdata, p_prdata;
  // ---- Debug side ports ----------------------------------------------------------------------
  logic [IDW-1:0] d_awid, d_bid, d_arid, d_rid; logic [AW-1:0] d_awaddr, d_araddr;
  logic [7:0] d_awlen, d_arlen; logic [2:0] d_awsize, d_arsize; logic [1:0] d_awburst, d_arburst;
  logic d_awvalid, d_awready, d_wlast, d_wvalid, d_wready, d_bvalid, d_bready, d_arvalid;
  logic d_arready, d_rlast, d_rvalid, d_rready; logic [1:0] d_bresp, d_rresp;
  logic [DW-1:0] d_wdata, d_rdata; logic [SW-1:0] d_wstrb;
  logic [AW-1:0] s_awaddr, s_araddr; logic [2:0] s_awsize, s_arsize;
  logic s_awvalid, s_awready, s_wvalid, s_wready, s_bvalid, s_bready, s_arvalid, s_arready;
  logic s_rvalid, s_rready; logic [1:0] s_bresp, s_rresp; logic [DW-1:0] s_wdata, s_rdata;
  logic [SW-1:0] s_wstrb;
  logic [15:0] q_paddr; logic q_psel, q_penable, q_pwrite, q_pready, q_pslverr;
  logic [31:0] q_pwdata, q_prdata; logic [3:0] q_pstrb; logic [2:0] q_pprot;
  // ---- Asynchronous wires --------------------------------------------------------------------
  logic c_daw_q, c_daw_k, c_dw_q, c_dw_k, c_db_q, c_db_k, c_dar_q, c_dar_k, c_dr_q, c_dr_k;
  logic c_saw_q, c_saw_k, c_sw_q, c_sw_k, c_sb_q, c_sb_k, c_sar_q, c_sar_k, c_sr_q, c_sr_k;
  logic c_p_q, c_p_k; logic [AXW-1:0] c_daw, c_dar; logic [WW-1:0] c_dw; logic [BW-1:0] c_db;
  logic [RW-1:0] c_dr; logic [SAXW-1:0] c_saw, c_sar; logic [SWW-1:0] c_sw; logic [1:0] c_sb;
  logic [SRW-1:0] c_sr; logic [55:0] c_pq; logic [32:0] c_pr;

  m_rvdbg_async_noc #(.PARA_AXI_ADDR_W (AW), .PARA_AXI_DATA_W (DW), .PARA_DMEM_ID_W (IDW)) u_noc (
    .i_clk_noc (clk_noc), .i_rst_n_noc (rst_n_noc), .i_rst_n_dm (rst_n_dm), .i_dft_scan_mode (1'b0),
    .i_axi_dmem_awid (n_awid), .i_axi_dmem_awaddr (n_awaddr), .i_axi_dmem_awlen (n_awlen),
    .i_axi_dmem_awsize (3'($clog2(SW))), .i_axi_dmem_awburst (2'b01), .i_axi_dmem_awvalid (n_awvalid),
    .o_axi_dmem_awready (n_awready), .i_axi_dmem_wdata (n_wdata), .i_axi_dmem_wstrb (n_wstrb),
    .i_axi_dmem_wlast (n_wlast), .i_axi_dmem_wvalid (n_wvalid), .o_axi_dmem_wready (n_wready),
    .o_axi_dmem_bid (n_bid), .o_axi_dmem_bresp (n_bresp), .o_axi_dmem_bvalid (n_bvalid),
    .i_axi_dmem_bready (n_bready), .i_axi_dmem_arid (n_arid), .i_axi_dmem_araddr (n_araddr),
    .i_axi_dmem_arlen (n_arlen), .i_axi_dmem_arsize (3'($clog2(SW))), .i_axi_dmem_arburst (2'b01),
    .i_axi_dmem_arvalid (n_arvalid), .o_axi_dmem_arready (n_arready), .o_axi_dmem_rid (n_rid),
    .o_axi_dmem_rdata (n_rdata), .o_axi_dmem_rresp (n_rresp), .o_axi_dmem_rlast (n_rlast),
    .o_axi_dmem_rvalid (n_rvalid), .i_axi_dmem_rready (n_rready),
    .o_axi_sba_awid (m_awid), .o_axi_sba_awaddr (m_awaddr), .o_axi_sba_awlen (m_awlen),
    .o_axi_sba_awsize (m_awsize), .o_axi_sba_awburst (m_awburst), .o_axi_sba_awlock (m_awlock),
    .o_axi_sba_awcache (m_awcache), .o_axi_sba_awprot (m_awprot), .o_axi_sba_awqos (m_awqos),
    .o_axi_sba_awregion (m_awregion), .o_axi_sba_awvalid (m_awvalid), .i_axi_sba_awready (m_awready),
    .o_axi_sba_wdata (m_wdata), .o_axi_sba_wstrb (m_wstrb), .o_axi_sba_wlast (m_wlast),
    .o_axi_sba_wvalid (m_wvalid), .i_axi_sba_wready (m_wready), .i_axi_sba_bresp (m_bresp),
    .i_axi_sba_bvalid (m_bvalid), .o_axi_sba_bready (m_bready), .o_axi_sba_arid (m_arid),
    .o_axi_sba_araddr (m_araddr), .o_axi_sba_arlen (m_arlen), .o_axi_sba_arsize (m_arsize),
    .o_axi_sba_arburst (m_arburst), .o_axi_sba_arlock (m_arlock), .o_axi_sba_arcache (m_arcache),
    .o_axi_sba_arprot (m_arprot), .o_axi_sba_arqos (m_arqos), .o_axi_sba_arregion (m_arregion),
    .o_axi_sba_arvalid (m_arvalid), .i_axi_sba_arready (m_arready), .i_axi_sba_rdata (m_rdata),
    .i_axi_sba_rresp (m_rresp), .i_axi_sba_rvalid (m_rvalid), .o_axi_sba_rready (m_rready),
    .i_apb_paddr (p_paddr), .i_apb_psel (p_psel), .i_apb_pwrite (p_pwrite), .i_apb_pwdata (p_pwdata),
    .i_apb_pstrb (4'hF), .i_apb_pprot (3'd0), .o_apb_prdata (p_prdata), .o_apb_pready (p_pready),
    .o_apb_pslverr (p_pslverr),
    .o_cdc_dmem_aw_req (c_daw_q), .o_cdc_dmem_aw_data (c_daw), .i_cdc_dmem_aw_ack (c_daw_k),
    .o_cdc_dmem_w_req (c_dw_q), .o_cdc_dmem_w_data (c_dw), .i_cdc_dmem_w_ack (c_dw_k),
    .i_cdc_dmem_b_req (c_db_q), .i_cdc_dmem_b_data (c_db), .o_cdc_dmem_b_ack (c_db_k),
    .o_cdc_dmem_ar_req (c_dar_q), .o_cdc_dmem_ar_data (c_dar), .i_cdc_dmem_ar_ack (c_dar_k),
    .i_cdc_dmem_r_req (c_dr_q), .i_cdc_dmem_r_data (c_dr), .o_cdc_dmem_r_ack (c_dr_k),
    .i_cdc_sba_aw_req (c_saw_q), .i_cdc_sba_aw_data (c_saw), .o_cdc_sba_aw_ack (c_saw_k),
    .i_cdc_sba_w_req (c_sw_q), .i_cdc_sba_w_data (c_sw), .o_cdc_sba_w_ack (c_sw_k),
    .o_cdc_sba_b_req (c_sb_q), .o_cdc_sba_b_data (c_sb), .i_cdc_sba_b_ack (c_sb_k),
    .i_cdc_sba_ar_req (c_sar_q), .i_cdc_sba_ar_data (c_sar), .o_cdc_sba_ar_ack (c_sar_k),
    .o_cdc_sba_r_req (c_sr_q), .o_cdc_sba_r_data (c_sr), .i_cdc_sba_r_ack (c_sr_k),
    .o_cdc_apb_req (c_p_q), .o_cdc_apb_req_data (c_pq), .i_cdc_apb_ack (c_p_k),
    .i_cdc_apb_resp_data (c_pr));

  m_rvdbg_async_dbg #(.PARA_AXI_ADDR_W (AW), .PARA_AXI_DATA_W (DW), .PARA_DMEM_ID_W (IDW)) u_dbg (
    .i_clk_dm (clk_dm), .i_rst_n_dm (rst_n_dm), .i_dft_scan_mode (1'b0),
    .o_axi_dmem_awid (d_awid), .o_axi_dmem_awaddr (d_awaddr), .o_axi_dmem_awlen (d_awlen),
    .o_axi_dmem_awsize (d_awsize), .o_axi_dmem_awburst (d_awburst), .o_axi_dmem_awvalid (d_awvalid),
    .i_axi_dmem_awready (d_awready), .o_axi_dmem_wdata (d_wdata), .o_axi_dmem_wstrb (d_wstrb),
    .o_axi_dmem_wlast (d_wlast), .o_axi_dmem_wvalid (d_wvalid), .i_axi_dmem_wready (d_wready),
    .i_axi_dmem_bid (d_bid), .i_axi_dmem_bresp (d_bresp), .i_axi_dmem_bvalid (d_bvalid),
    .o_axi_dmem_bready (d_bready), .o_axi_dmem_arid (d_arid), .o_axi_dmem_araddr (d_araddr),
    .o_axi_dmem_arlen (d_arlen), .o_axi_dmem_arsize (d_arsize), .o_axi_dmem_arburst (d_arburst),
    .o_axi_dmem_arvalid (d_arvalid), .i_axi_dmem_arready (d_arready), .i_axi_dmem_rid (d_rid),
    .i_axi_dmem_rdata (d_rdata), .i_axi_dmem_rresp (d_rresp), .i_axi_dmem_rlast (d_rlast),
    .i_axi_dmem_rvalid (d_rvalid), .o_axi_dmem_rready (d_rready),
    .i_axi_sba_awaddr (s_awaddr), .i_axi_sba_awsize (s_awsize), .i_axi_sba_awprot (3'd1),
    .i_axi_sba_awvalid (s_awvalid), .o_axi_sba_awready (s_awready), .i_axi_sba_wdata (s_wdata),
    .i_axi_sba_wstrb (s_wstrb), .i_axi_sba_wvalid (s_wvalid), .o_axi_sba_wready (s_wready),
    .o_axi_sba_bresp (s_bresp), .o_axi_sba_bvalid (s_bvalid), .i_axi_sba_bready (s_bready),
    .i_axi_sba_araddr (s_araddr), .i_axi_sba_arsize (s_arsize), .i_axi_sba_arprot (3'd1),
    .i_axi_sba_arvalid (s_arvalid), .o_axi_sba_arready (s_arready), .o_axi_sba_rdata (s_rdata),
    .o_axi_sba_rresp (s_rresp), .o_axi_sba_rvalid (s_rvalid), .i_axi_sba_rready (s_rready),
    .o_apb_paddr (q_paddr), .o_apb_psel (q_psel), .o_apb_penable (q_penable), .o_apb_pwrite (q_pwrite),
    .o_apb_pwdata (q_pwdata), .o_apb_pstrb (q_pstrb), .o_apb_pprot (q_pprot), .i_apb_prdata (q_prdata),
    .i_apb_pready (q_pready), .i_apb_pslverr (q_pslverr),
    .i_cdc_dmem_aw_req (c_daw_q), .i_cdc_dmem_aw_data (c_daw), .o_cdc_dmem_aw_ack (c_daw_k),
    .i_cdc_dmem_w_req (c_dw_q), .i_cdc_dmem_w_data (c_dw), .o_cdc_dmem_w_ack (c_dw_k),
    .o_cdc_dmem_b_req (c_db_q), .o_cdc_dmem_b_data (c_db), .i_cdc_dmem_b_ack (c_db_k),
    .i_cdc_dmem_ar_req (c_dar_q), .i_cdc_dmem_ar_data (c_dar), .o_cdc_dmem_ar_ack (c_dar_k),
    .o_cdc_dmem_r_req (c_dr_q), .o_cdc_dmem_r_data (c_dr), .i_cdc_dmem_r_ack (c_dr_k),
    .o_cdc_sba_aw_req (c_saw_q), .o_cdc_sba_aw_data (c_saw), .i_cdc_sba_aw_ack (c_saw_k),
    .o_cdc_sba_w_req (c_sw_q), .o_cdc_sba_w_data (c_sw), .i_cdc_sba_w_ack (c_sw_k),
    .i_cdc_sba_b_req (c_sb_q), .i_cdc_sba_b_data (c_sb), .o_cdc_sba_b_ack (c_sb_k),
    .o_cdc_sba_ar_req (c_sar_q), .o_cdc_sba_ar_data (c_sar), .i_cdc_sba_ar_ack (c_sar_k),
    .i_cdc_sba_r_req (c_sr_q), .i_cdc_sba_r_data (c_sr), .o_cdc_sba_r_ack (c_sr_k),
    .i_cdc_apb_req (c_p_q), .i_cdc_apb_req_data (c_pq), .o_cdc_apb_ack (c_p_k),
    .o_cdc_apb_resp_data (c_pr));

  // ---- Debug memory: NoC manager -------------------------------------------------------------
  // Writes use word addresses 12'h000-12'h7F8, each transaction with a new tag in the data.
  int w_done = 0, w_cut = 0, r_done = 0, r_cut = 0, w_st = 0, w_beat = 0, r_st = 0, r_beat = 0;
  logic [15:0] w_tag = 0;
  function automatic logic [31:0] wkey(input logic [15:0] tag, input int beat);
    return {tag, 16'(beat)};
  endfunction
  always @(posedge clk_noc) begin
    if (!rst_n_noc) begin
      if (w_st != 0) w_cut++;
      n_awvalid <= 0; n_wvalid <= 0; n_wlast <= 0; n_bready <= 0; w_st <= 0;
    end else case (w_st)
      0: if (w_done < txn && rnd(60)) begin
        w_tag <= w_tag + 1; n_awid <= IDW'(w_tag); n_awaddr <= {1'b0, 8'(w_tag), 3'b0};
        n_awlen <= 8'($urandom_range(3, 0)); n_awvalid <= 1; w_st <= 1; w_beat <= 0;
      end
      1: if (n_awready) begin n_awvalid <= 0; w_st <= 2; end
      2: begin
        if (n_wvalid && n_wready) begin
          n_wvalid <= 0; n_wlast <= 0; w_beat <= w_beat + 1;
          if (w_beat == 32'(n_awlen)) begin w_st <= 3; end
        end else if (!n_wvalid && rnd(60)) begin
          n_wvalid <= 1; n_wdata <= f(wkey(w_tag, w_beat)); n_wstrb <= '1;
          n_wlast <= (w_beat == 32'(n_awlen));
        end
      end
      default: begin
        n_bready <= rnd(50);
        if (n_bvalid && n_bready) begin
          n_bready <= 0; w_st <= 0; w_done++;
          if (n_bid != n_awid || n_bresp != 0) err("dmem B id or resp");
          if (dm_wtag != w_tag || dm_wbeats != 32'(n_awlen) + 1) err("dmem write not complete in the DM");
        end
      end
    endcase
    if (rst_n_noc && n_bvalid && w_st != 3) err("dmem B without a write");
    if (rst_n_noc && n_rvalid && r_st != 2) err("dmem R without a read");
    if (!rst_n_noc) begin
      if (r_st != 0) r_cut++;
      n_arvalid <= 0; n_rready <= 0; r_st <= 0;
    end else case (r_st)
      0: if (r_done < txn && rnd(60)) begin
        n_arid <= IDW'($urandom); n_araddr <= 12'($urandom) & 12'hFF8; n_arlen <= 8'($urandom_range(3, 0));
        n_arvalid <= 1; r_st <= 1; r_beat <= 0;
      end
      1: if (n_arready) begin n_arvalid <= 0; r_st <= 2; end
      default: begin
        n_rready <= rnd(60);
        if (n_rvalid && n_rready) begin
          r_beat <= r_beat + 1;
          if (n_rid != n_arid || n_rdata != f({20'(r_beat), n_araddr}) || n_rresp != 0) err("dmem R payload");
          if (n_rlast != (r_beat == 32'(n_arlen))) err("dmem RLAST");
          if (n_rlast) begin r_st <= 0; r_done++; n_rready <= 0; end
        end
      end
    endcase
  end
  initial begin
    n_awvalid = 0; n_wvalid = 0; n_bready = 0; n_arvalid = 0; n_rready = 0; n_wlast = 0;
    n_awid = 0; n_awaddr = 0; n_awlen = 0; n_wdata = 0; n_wstrb = 0; n_arid = 0; n_araddr = 0; n_arlen = 0;
  end

  // ---- Debug memory: DM model, one transaction at a time as m_rvdbg_dm_mem --------------------
  int dm_st = 0, dm_cnt = 0, dm_wbeats = 0, dm_pad = 0; logic [15:0] dm_wtag = 0; logic dm_padded = 0;
  logic [IDW-1:0] dm_id; logic [11:0] dm_a; logic [7:0] dm_len;
  assign d_bid = dm_id; assign d_bresp = 0; assign d_rid = dm_id; assign d_rresp = 0;
  assign d_rlast = (dm_cnt == 32'(dm_len)); assign d_rdata = f({20'(dm_cnt), dm_a});
  always @(posedge clk_dm) begin
    d_awready <= 0; d_arready <= 0; d_wready <= 0;
    if (!rst_n_dm) begin dm_st <= 0; d_bvalid <= 0; d_rvalid <= 0; end
    else case (dm_st)
      0: if (d_awvalid && !d_awready && rnd(50)) begin
           d_awready <= 1; dm_st <= 1; dm_cnt <= 0; dm_id <= d_awid; dm_a <= d_awaddr[11:0]; dm_len <= d_awlen;
           dm_padded <= 0;
           if (d_awsize != 3'($clog2(SW)) || d_awburst != 2'b01 || d_awaddr[AW-1:12] != 0) err("AW attributes");
         end else if (d_arvalid && !d_arready && rnd(50)) begin
           d_arready <= 1; dm_st <= 3; dm_cnt <= 0; dm_id <= d_arid; dm_a <= d_araddr[11:0]; dm_len <= d_arlen;
           if (d_arsize != 3'($clog2(SW)) || d_arburst != 2'b01 || d_araddr[AW-1:12] != 0) err("AR attributes");
         end
      1: if (d_wvalid && d_wready) begin
           if (d_wlast != (dm_cnt == 32'(dm_len))) err("W beat paired with the wrong AW (WLAST)");
           if (d_wstrb == 0) begin
             dm_pad++; dm_padded <= 1;
             if (dm_cnt == 0) err("padding as the first beat");
           end else begin
             if (dm_padded) err("NoC beat after padding");
             // the address holds the low tag bits; the data must be the beat of the same write
             if (d_wdata != f(wkey(16'(w_tag_of(dm_a)), dm_cnt))) err("W data paired with the wrong AW");
           end
           dm_cnt <= dm_cnt + 1;
           if (dm_cnt == 32'(dm_len)) begin
             dm_st <= 2; d_bvalid <= 1; dm_wtag <= 16'(w_tag_of(dm_a)); dm_wbeats <= dm_cnt + 1;
           end
         end else d_wready <= rnd(60);
      2: if (d_bready) begin d_bvalid <= 0; dm_st <= 0; end
      default: begin
        if (d_rvalid && d_rready) begin
          d_rvalid <= 0;
          if (d_rlast) dm_st <= 0; else dm_cnt <= dm_cnt + 1;
        end else if (!d_rvalid) d_rvalid <= rnd(60);
      end
    endcase
  end
  // The write tag of a DM address: a write is in the DM no later than 128 writes after its issue.
  function automatic logic [15:0] w_tag_of(input logic [11:0] a);
    for (int k = 0; k < 128; k++) begin
      logic [15:0] t;
      t = w_tag - 16'(k);
      if (8'(t - 1) == a[10:3]) return t;
    end
    return 16'hFFFF;
  endfunction

  // ---- SBA: DM-side manager, at most one read and one write open -----------------------------
  // rst_seen counts NoC reset cycles, so an SLVERR is legal only when a reset met the transfer.
  int rst_seen = 1, sw_done = 0, sw_err = 0, sr_done = 0, sr_err = 0, sw_st = 0, sr_st = 0, sw_r0 = 0, sr_r0 = 0;
  always @(posedge clk_dm) begin
    if (!rst_n_dm) begin
      s_awvalid <= 0; s_wvalid <= 0; s_bready <= 0; sw_st <= 0; s_arvalid <= 0; s_rready <= 0; sr_st <= 0;
    end else begin
      case (sw_st)
        0: if (sw_done < txn && rnd(40)) begin
          s_awaddr <= AW'({$urandom, 3'b0}); s_awsize <= 3'($clog2(SW)); s_wstrb <= SW'($urandom | 1);
          s_awvalid <= rnd(70); s_wvalid <= 0; sw_st <= 1; sw_r0 <= rst_low ? rst_seen - 1 : rst_seen;
        end
        1: begin                                      // offer AW and W in any order
          s_awvalid <= 1; s_wvalid <= 1; s_wdata <= f(s_awaddr[31:0]); sw_st <= 2;
          if (s_awvalid && s_awready) s_awvalid <= 0;
        end
        2: begin
          if (s_awready) s_awvalid <= 0;
          if (s_wready) s_wvalid <= 0;
          s_bready <= 1;
          if (s_bvalid && s_bready) begin
            s_bready <= 0; sw_st <= 0; sw_done++;
            if (s_awvalid || s_wvalid) err("SBA B before AW and W");
            if (s_bresp == 2'b10) begin
              sw_err++;
              if (rst_seen == sw_r0) err("SBA write SLVERR without a NoC reset");
            end else if (s_bresp != 0) err("SBA BRESP");
            else if (noc_w_last != s_awaddr) err("SBA write OKAY but not in the memory");
          end
        end
        default: sw_st <= 0;
      endcase
      case (sr_st)
        0: if (sr_done < txn && rnd(40)) begin
          s_araddr <= AW'({$urandom, 3'b0}); s_arsize <= 3'($clog2(SW)); s_arvalid <= 1; sr_st <= 1;
          sr_r0 <= rst_low ? rst_seen - 1 : rst_seen;
        end
        default: begin
          if (s_arready) s_arvalid <= 0;
          s_rready <= rnd(70);
          if (s_rvalid && s_rready) begin
            s_rready <= 0; sr_st <= 0; sr_done++;
            if (s_arvalid) err("SBA R before AR");
            if (s_rresp == 2'b10) begin
              sr_err++;
              if (rst_seen == sr_r0) err("SBA read SLVERR without a NoC reset");
            end else if (s_rresp != 0 || s_rdata != f(s_araddr[31:0])) err("SBA R payload");
          end
        end
      endcase
    end
  end
  initial begin s_awvalid = 0; s_wvalid = 0; s_bready = 0; s_arvalid = 0; s_rready = 0; s_awaddr = 0;
    s_wdata = 0; s_wstrb = 0; s_awsize = 0; s_araddr = 0; s_arsize = 0; end

  // ---- SBA: NoC memory, forgets everything in the NoC reset -----------------------------------
  logic [AW-1:0] noc_w_last = 0, mw_a; int mr_lat = 0, mw_lat = 0; logic mw_aw = 0, mw_w = 0, mr_b = 0;
  logic [DW-1:0] mw_d; logic pv_aw = 0, pv_w = 0, pv_ar = 0;
  always @(posedge clk_noc) begin
    if (!rst_n_noc) begin
      m_awready <= 0; m_wready <= 0; m_arready <= 0; m_bvalid <= 0; m_rvalid <= 0;
      mw_aw <= 0; mw_w <= 0; mr_b <= 0; pv_aw <= 0; pv_w <= 0; pv_ar <= 0;
    end else begin
      m_awready <= rnd(40) && !mw_aw && !(m_awvalid && m_awready);
      m_wready <= rnd(40) && !mw_w && !(m_wvalid && m_wready);
      m_arready <= rnd(40) && !mr_b && !(m_arvalid && m_arready);
      if (pv_aw && !m_awvalid) err("SBA AWVALID withdrawn");
      if (pv_w && !m_wvalid) err("SBA WVALID withdrawn");
      if (pv_ar && !m_arvalid) err("SBA ARVALID withdrawn");
      pv_aw <= m_awvalid && !m_awready; pv_w <= m_wvalid && !m_wready; pv_ar <= m_arvalid && !m_arready;
      if (m_awvalid && m_awready) begin
        mw_aw <= 1; mw_a <= m_awaddr; mw_lat <= $urandom_range(8, 0);
        if (m_awlen != 0 || m_awburst != 2'b01 || m_awprot != 3'd1 || m_awsize != 3'($clog2(SW))) err("SBA AW attributes");
      end
      if (m_wvalid && m_wready) begin mw_w <= 1; mw_d <= m_wdata; if (!m_wlast) err("SBA WLAST"); end
      if (mw_aw && mw_w && !m_bvalid) begin
        if (mw_lat > 0) mw_lat <= mw_lat - 1;
        else begin
          m_bvalid <= 1; m_bresp <= 0; noc_w_last <= mw_a;
          if (mw_d != f(mw_a[31:0])) err("SBA W data");
        end
      end
      if (m_bvalid && m_bready) begin m_bvalid <= 0; mw_aw <= 0; mw_w <= 0; end
      if (m_arvalid && m_arready) begin
        mr_b <= 1; mr_lat <= $urandom_range(8, 0); m_rdata <= f(m_araddr[31:0]); m_rresp <= 0;
        if (m_arlen != 0 || m_arburst != 2'b01 || m_arprot != 3'd1 || m_arsize != 3'($clog2(SW))) err("SBA AR attributes");
      end
      if (mr_b && !m_rvalid) begin if (mr_lat > 0) mr_lat <= mr_lat - 1; else m_rvalid <= 1; end
      if (m_rvalid && m_rready) begin m_rvalid <= 0; mr_b <= 0; end
    end
  end
  initial begin m_awready = 0; m_wready = 0; m_arready = 0; m_bvalid = 0; m_rvalid = 0; m_bresp = 0;
    m_rresp = 0; m_rdata = 0; end

  // ---- APB: NoC requester and DM completer ---------------------------------------------------
  int p_done = 0, p_cut = 0; logic [15:0] ap_wlast = 0;
  always @(posedge clk_noc) begin
    if (!rst_n_noc) begin
      if (p_psel) p_cut++;
      p_psel <= 0; p_penable <= 0;
    end else if (!p_psel) begin
      if (p_done < txn && rnd(50)) begin
        p_psel <= 1; p_pwrite <= rnd(50); p_paddr <= 16'($urandom); p_pwdata <= $urandom;
      end
    end else if (!p_penable) p_penable <= 1;
    else if (p_pready) begin
      p_done++;
      if (p_pslverr != p_paddr[0]) err("APB PSLVERR");
      if (!p_pwrite && p_prdata != 32'(f(32'(p_paddr)))) err("APB PRDATA of another transfer");
      if (p_pwrite && ap_wlast != p_paddr) err("APB write not done");
      p_penable <= 0; p_psel <= rnd(50); p_pwrite <= rnd(50); p_paddr <= 16'($urandom); p_pwdata <= $urandom;
    end
    if (rst_n_noc && p_pready && !(p_psel && p_penable)) err("APB PREADY outside the Access phase");
  end
  initial begin p_psel = 0; p_penable = 0; p_pwrite = 0; p_paddr = 0; p_pwdata = 0; q_pready = 0; end
  assign q_pslverr = q_paddr[0]; assign q_prdata = 32'(f(32'(q_paddr)));
  always @(posedge clk_dm) begin
    q_pready <= q_psel && rnd(40) && !(q_penable && q_pready);
    if (rst_n_dm && q_psel && q_penable && q_pready && q_pwrite) ap_wlast <= q_paddr;
  end

  // ---- NoC reset: asserted and released on CLK-NOC, 4 to 20 cycles (ASM-013) ------------------
  int n_rst = 0; logic rst_low = 1;
  initial begin : p_main
    int seed, wd, last, now;
    void'($value$plusargs("SEED=%d", seed)); void'($value$plusargs("TXN=%d", txn));
    void'($value$plusargs("NOCRST=%d", noc_rst_en));
    void'($value$plusargs("NOCHALF=%d", noc_half)); void'($value$plusargs("DMHALF=%d", dm_half));
    void'($urandom(seed));
    #20 rst_n_dm = 1;
    fork
      forever begin
        repeat (6) @(posedge clk_noc);
        rst_n_noc <= 1; rst_low = 0;
        // The gap scales with the clock ratio, so that transfers can end between two resets.
        repeat ($urandom_range(120, 5) * (1 + dm_half / noc_half)) @(posedge clk_noc);
        wait (noc_rst_en != 0);
        @(posedge clk_noc); rst_n_noc <= 0; rst_low = 1; rst_seen++; n_rst++;
        repeat ($urandom_range(14, 0)) @(posedge clk_noc);
      end
      begin
        wd = 0; last = 0;
        while (w_done < txn || r_done < txn || sw_done < txn || sr_done < txn || p_done < txn) begin
          repeat (100) @(posedge clk_noc);
          now = w_done + r_done + sw_done + sr_done + p_done;
          wd = (now == last) ? wd + 1 : 0; last = now;
          if (wd > 200) begin err("watchdog: a port is stuck"); break; end
        end
      end
    join_any
    if (noc_rst_en != 0 && (w_cut == 0 || r_cut == 0 || sw_err == 0 || sr_err == 0 || p_cut == 0 || dm_pad == 0))
      err("a reset scenario was not reached");
    $display("ports: w=%0d/%0d cut r=%0d/%0d cut sbaw=%0d/%0d err sbar=%0d/%0d err apb=%0d/%0d cut pad=%0d resets=%0d",
             w_done, w_cut, r_done, r_cut, sw_done, sw_err, sr_done, sr_err, p_done, p_cut, dm_pad, n_rst);
    $display("RESULT: %s errors=%0d", (n_err == 0) ? "PASS" : "FAIL", n_err);
    $finish;
  end
endmodule
