/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-23
 * Description  : Debug-side half of the asynchronous wrapper of m_rvdbg_top. It is placed next to
 *                m_rvdbg_top in the Debug block, runs on CLK-DM and is reset by the DM reset. The
 *                debug memory AXI, SBA AXI and APB ports connect to m_rvdbg_top; the i_cdc_* and
 *                o_cdc_* ports connect to m_rvdbg_async_noc through asynchronous TOP wires.
 *                The AXI attributes that m_rvdbg_top does not use or drives as constants do not
 *                cross; the integrator ties those inputs of m_rvdbg_top (HDS 6.6).
 */
`timescale 1ns/1ps

module m_rvdbg_async_dbg #(
  // Parameter Description: AXI address width of the SBA port, equal to m_rvdbg_top.
  // Parameter values: 32 to 64; default is 64.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_ADDR_W = 32'd64,
  // Parameter Description: AXI data width of both AXI ports, equal to m_rvdbg_top.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bit
  parameter logic [31:0] PARA_AXI_DATA_W = 32'd64,
  // Parameter Description: AXI ID width of the debug memory port, equal to m_rvdbg_top.
  // Parameter values: 1 to 16; default is 4.
  // Parameter unit: bit
  parameter logic [31:0] PARA_DMEM_ID_W = 32'd4,
  // Parameter Description: synchronizer cell of every handshake bit, equal in both halves.
  // Parameter values: 2, 3, or 4 flops; default is 2.
  // Parameter unit: count
  parameter logic [31:0] PARA_ASYNC_SYNC_TYPE = 32'd2,
  localparam logic [31:0] LPARA_STRB_W = PARA_AXI_DATA_W / 8,
  localparam logic [31:0] LPARA_DM_AX_W = PARA_DMEM_ID_W + 32'd25,
  localparam logic [31:0] LPARA_DM_W_W = PARA_AXI_DATA_W + LPARA_STRB_W + 32'd1,
  localparam logic [31:0] LPARA_DM_B_W = PARA_DMEM_ID_W + 32'd2,
  localparam logic [31:0] LPARA_DM_R_W = PARA_DMEM_ID_W + PARA_AXI_DATA_W + 32'd3,
  localparam logic [31:0] LPARA_SB_AX_W = PARA_AXI_ADDR_W + 32'd6,
  localparam logic [31:0] LPARA_SB_W_W = PARA_AXI_DATA_W + LPARA_STRB_W,
  localparam logic [31:0] LPARA_SB_B_W = 32'd2,
  localparam logic [31:0] LPARA_SB_R_W = PARA_AXI_DATA_W + 32'd2,
  localparam logic [31:0] LPARA_RST_SYNC_TYPE = 32'd2,
  localparam logic [31:0] LPARA_APB_ADDR_W = 32'd16,
  localparam logic [31:0] LPARA_APB_DATA_W = 32'd32,
  localparam logic [31:0] LPARA_APB_REQ_W = LPARA_APB_ADDR_W + LPARA_APB_DATA_W + 32'd8,
  localparam logic [31:0] LPARA_APB_RESP_W = LPARA_APB_DATA_W + 32'd1
) (
  // Clock, DM reset and scan mode
  input  wire                         i_clk_dm,
  input  wire                         i_rst_n_dm,
  input  wire                         i_dft_scan_mode,

  // AXI4 debug memory manager, to m_rvdbg_top
  output logic [PARA_DMEM_ID_W-1:0]   o_axi_dmem_awid,
  output logic [PARA_AXI_ADDR_W-1:0]  o_axi_dmem_awaddr,
  output logic [7:0]                  o_axi_dmem_awlen,
  output logic [2:0]                  o_axi_dmem_awsize,
  output logic [1:0]                  o_axi_dmem_awburst,
  output logic                        o_axi_dmem_awvalid,
  input  wire                         i_axi_dmem_awready,
  output logic [PARA_AXI_DATA_W-1:0]  o_axi_dmem_wdata,
  output logic [LPARA_STRB_W-1:0]     o_axi_dmem_wstrb,
  output logic                        o_axi_dmem_wlast,
  output logic                        o_axi_dmem_wvalid,
  input  wire                         i_axi_dmem_wready,
  input  wire  [PARA_DMEM_ID_W-1:0]   i_axi_dmem_bid,
  input  wire  [1:0]                  i_axi_dmem_bresp,
  input  wire                         i_axi_dmem_bvalid,
  output logic                        o_axi_dmem_bready,
  output logic [PARA_DMEM_ID_W-1:0]   o_axi_dmem_arid,
  output logic [PARA_AXI_ADDR_W-1:0]  o_axi_dmem_araddr,
  output logic [7:0]                  o_axi_dmem_arlen,
  output logic [2:0]                  o_axi_dmem_arsize,
  output logic [1:0]                  o_axi_dmem_arburst,
  output logic                        o_axi_dmem_arvalid,
  input  wire                         i_axi_dmem_arready,
  input  wire  [PARA_DMEM_ID_W-1:0]   i_axi_dmem_rid,
  input  wire  [PARA_AXI_DATA_W-1:0]  i_axi_dmem_rdata,
  input  wire  [1:0]                  i_axi_dmem_rresp,
  input  wire                         i_axi_dmem_rlast,
  input  wire                         i_axi_dmem_rvalid,
  output logic                        o_axi_dmem_rready,

  // AXI4 SBA subordinate, from m_rvdbg_top
  input  wire  [PARA_AXI_ADDR_W-1:0]  i_axi_sba_awaddr,
  input  wire  [2:0]                  i_axi_sba_awsize,
  input  wire  [2:0]                  i_axi_sba_awprot,
  input  wire                         i_axi_sba_awvalid,
  output logic                        o_axi_sba_awready,
  input  wire  [PARA_AXI_DATA_W-1:0]  i_axi_sba_wdata,
  input  wire  [LPARA_STRB_W-1:0]     i_axi_sba_wstrb,
  input  wire                         i_axi_sba_wvalid,
  output logic                        o_axi_sba_wready,
  output logic [1:0]                  o_axi_sba_bresp,
  output logic                        o_axi_sba_bvalid,
  input  wire                         i_axi_sba_bready,
  input  wire  [PARA_AXI_ADDR_W-1:0]  i_axi_sba_araddr,
  input  wire  [2:0]                  i_axi_sba_arsize,
  input  wire  [2:0]                  i_axi_sba_arprot,
  input  wire                         i_axi_sba_arvalid,
  output logic                        o_axi_sba_arready,
  output logic [PARA_AXI_DATA_W-1:0]  o_axi_sba_rdata,
  output logic [1:0]                  o_axi_sba_rresp,
  output logic                        o_axi_sba_rvalid,
  input  wire                         i_axi_sba_rready,

  // APB CSR requester, to m_rvdbg_top
  output logic [15:0]                 o_apb_paddr,
  output logic                        o_apb_psel,
  output logic                        o_apb_penable,
  output logic                        o_apb_pwrite,
  output logic [31:0]                 o_apb_pwdata,
  output logic [3:0]                  o_apb_pstrb,
  output logic [2:0]                  o_apb_pprot,
  input  wire  [31:0]                 i_apb_prdata,
  input  wire                         i_apb_pready,
  input  wire                         i_apb_pslverr,

  // Asynchronous channels of the debug memory port, to the other half
  input  wire                         i_cdc_dmem_aw_req,
  input  wire  [LPARA_DM_AX_W-1:0]    i_cdc_dmem_aw_data,
  output logic                        o_cdc_dmem_aw_ack,
  input  wire                         i_cdc_dmem_w_req,
  input  wire  [LPARA_DM_W_W-1:0]     i_cdc_dmem_w_data,
  output logic                        o_cdc_dmem_w_ack,
  output logic                        o_cdc_dmem_b_req,
  output logic [LPARA_DM_B_W-1:0]     o_cdc_dmem_b_data,
  input  wire                         i_cdc_dmem_b_ack,
  input  wire                         i_cdc_dmem_ar_req,
  input  wire  [LPARA_DM_AX_W-1:0]    i_cdc_dmem_ar_data,
  output logic                        o_cdc_dmem_ar_ack,
  output logic                        o_cdc_dmem_r_req,
  output logic [LPARA_DM_R_W-1:0]     o_cdc_dmem_r_data,
  input  wire                         i_cdc_dmem_r_ack,

  // Asynchronous channels of the SBA port, to the other half
  output logic                        o_cdc_sba_aw_req,
  output logic [LPARA_SB_AX_W-1:0]    o_cdc_sba_aw_data,
  input  wire                         i_cdc_sba_aw_ack,
  output logic                        o_cdc_sba_w_req,
  output logic [LPARA_SB_W_W-1:0]     o_cdc_sba_w_data,
  input  wire                         i_cdc_sba_w_ack,
  input  wire                         i_cdc_sba_b_req,
  input  wire  [LPARA_SB_B_W-1:0]     i_cdc_sba_b_data,
  output logic                        o_cdc_sba_b_ack,
  output logic                        o_cdc_sba_ar_req,
  output logic [LPARA_SB_AX_W-1:0]    o_cdc_sba_ar_data,
  input  wire                         i_cdc_sba_ar_ack,
  input  wire                         i_cdc_sba_r_req,
  input  wire  [LPARA_SB_R_W-1:0]     i_cdc_sba_r_data,
  output logic                        o_cdc_sba_r_ack,

  // Asynchronous channel of the APB CSR port, to the other half
  input  wire                         i_cdc_apb_req,
  input  wire  [LPARA_APB_REQ_W-1:0]  i_cdc_apb_req_data,
  output logic                        o_cdc_apb_ack,
  output logic [LPARA_APB_RESP_W-1:0] o_cdc_apb_resp_data
);

  // Internal signal declarations
  logic w_rst_n_sync;
  logic w_rst_n;
  logic w_tie;
  logic w_pwakeup_nc;
  logic w_pauser_nc;
  logic w_pwuser_nc;
  logic w_dmem_aw_valid;
  logic w_dmem_aw_ready;
  logic [LPARA_DM_AX_W-1:0] w_dmem_aw_data;
  logic w_dmem_w_valid;
  logic w_dmem_w_ready;
  logic [LPARA_DM_W_W-1:0] w_dmem_w_data;
  logic w_dmem_b_valid;
  logic w_dmem_b_ready;
  logic [LPARA_DM_B_W-1:0] w_dmem_b_data;
  logic w_dmem_ar_valid;
  logic w_dmem_ar_ready;
  logic [LPARA_DM_AX_W-1:0] w_dmem_ar_data;
  logic w_dmem_r_valid;
  logic w_dmem_r_ready;
  logic [LPARA_DM_R_W-1:0] w_dmem_r_data;
  logic w_sba_aw_valid;
  logic w_sba_aw_ready;
  logic [LPARA_SB_AX_W-1:0] w_sba_aw_data;
  logic w_sba_w_valid;
  logic w_sba_w_ready;
  logic [LPARA_SB_W_W-1:0] w_sba_w_data;
  logic w_sba_b_valid;
  logic w_sba_b_ready;
  logic [LPARA_SB_B_W-1:0] w_sba_b_data;
  logic w_sba_ar_valid;
  logic w_sba_ar_ready;
  logic [LPARA_SB_AX_W-1:0] w_sba_ar_data;
  logic w_sba_r_valid;
  logic w_sba_r_ready;
  logic [LPARA_SB_R_W-1:0] w_sba_r_data;

  // Debug memory request channels: the 12-bit window offset is zero-extended, m_rvdbg_top decodes
  // address bits 11:0 only.
  assign {o_axi_dmem_awid, o_axi_dmem_awaddr[11:0], o_axi_dmem_awlen, o_axi_dmem_awsize,
          o_axi_dmem_awburst} = w_dmem_aw_data;
  // Upper AW address bits and the AW handshake.
  assign o_axi_dmem_awaddr[PARA_AXI_ADDR_W-1:12] = '0;
  assign o_axi_dmem_awvalid = w_dmem_aw_valid;
  assign w_dmem_aw_ready = i_axi_dmem_awready;
  assign {o_axi_dmem_wdata, o_axi_dmem_wstrb, o_axi_dmem_wlast} = w_dmem_w_data;
  assign o_axi_dmem_wvalid = w_dmem_w_valid;
  assign w_dmem_w_ready = i_axi_dmem_wready;
  assign {o_axi_dmem_arid, o_axi_dmem_araddr[11:0], o_axi_dmem_arlen, o_axi_dmem_arsize,
          o_axi_dmem_arburst} = w_dmem_ar_data;
  // Upper AR address bits and the AR handshake.
  assign o_axi_dmem_araddr[PARA_AXI_ADDR_W-1:12] = '0;
  assign o_axi_dmem_arvalid = w_dmem_ar_valid;
  assign w_dmem_ar_ready = i_axi_dmem_arready;

  // Debug memory response channels.
  assign w_dmem_b_data = {i_axi_dmem_bid, i_axi_dmem_bresp};
  assign w_dmem_b_valid = i_axi_dmem_bvalid;
  assign o_axi_dmem_bready = w_dmem_b_ready;
  assign w_dmem_r_data = {i_axi_dmem_rid, i_axi_dmem_rdata, i_axi_dmem_rresp, i_axi_dmem_rlast};
  assign w_dmem_r_valid = i_axi_dmem_rvalid;
  assign o_axi_dmem_rready = w_dmem_r_ready;

  // SBA request channels: only the fields that vary cross.
  assign w_sba_aw_data = {i_axi_sba_awaddr, i_axi_sba_awsize, i_axi_sba_awprot};
  assign w_sba_aw_valid = i_axi_sba_awvalid;
  assign o_axi_sba_awready = w_sba_aw_ready;
  assign w_sba_w_data = {i_axi_sba_wdata, i_axi_sba_wstrb};
  assign w_sba_w_valid = i_axi_sba_wvalid;
  assign o_axi_sba_wready = w_sba_w_ready;
  assign w_sba_ar_data = {i_axi_sba_araddr, i_axi_sba_arsize, i_axi_sba_arprot};
  assign w_sba_ar_valid = i_axi_sba_arvalid;
  assign o_axi_sba_arready = w_sba_ar_ready;

  // SBA response channels.
  assign o_axi_sba_bresp = w_sba_b_data;
  assign o_axi_sba_bvalid = w_sba_b_valid;
  assign w_sba_b_ready = i_axi_sba_bready;
  assign {o_axi_sba_rdata, o_axi_sba_rresp} = w_sba_r_data;
  assign o_axi_sba_rvalid = w_sba_r_valid;
  assign w_sba_r_ready = i_axi_sba_rready;

  // Reset of this half: the DM reset, asserted asynchronously and released in CLK-DM. Both
  // halves use the DM reset only, so the toggles of every channel stay in step (RDC-003).
  m_vlsit_rst_sync #(
    .PARA_RST_SYNC_TYPE (LPARA_RST_SYNC_TYPE)
  ) u_vlsit_rst_sync (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_src (i_rst_n_dm),
    .o_rst_n_dst (w_rst_n_sync)
  );

  // Scan bypass: the reset is controllable from the pin in scan mode (RST-04).
  VLSIT_CELL_MUX2 u_dont_touch_rst_mux (
    .I0 (w_rst_n_sync),
    .I1 (i_rst_n_dm),
    .S  (i_dft_scan_mode),
    .Z  (w_rst_n)
  );

  // Destination half of the dmem_aw channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_aw_dst (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_dmem_aw_valid),
    .o_data      (w_dmem_aw_data),
    .i_ready     (w_dmem_aw_ready),
    .i_cdc_req   (i_cdc_dmem_aw_req),
    .i_cdc_data  (i_cdc_dmem_aw_data),
    .o_cdc_ack   (o_cdc_dmem_aw_ack)
  );

  // Destination half of the dmem_w channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_W_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_w_dst (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_dmem_w_valid),
    .o_data      (w_dmem_w_data),
    .i_ready     (w_dmem_w_ready),
    .i_cdc_req   (i_cdc_dmem_w_req),
    .i_cdc_data  (i_cdc_dmem_w_data),
    .o_cdc_ack   (o_cdc_dmem_w_ack)
  );

  // Source half of the dmem_b channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_B_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_b_src (
    .i_clk_src   (i_clk_dm),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_dmem_b_valid),
    .i_data      (w_dmem_b_data),
    .o_ready     (w_dmem_b_ready),
    .o_cdc_req   (o_cdc_dmem_b_req),
    .o_cdc_data  (o_cdc_dmem_b_data),
    .i_cdc_ack   (i_cdc_dmem_b_ack)
  );

  // Destination half of the dmem_ar channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_ar_dst (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_dmem_ar_valid),
    .o_data      (w_dmem_ar_data),
    .i_ready     (w_dmem_ar_ready),
    .i_cdc_req   (i_cdc_dmem_ar_req),
    .i_cdc_data  (i_cdc_dmem_ar_data),
    .o_cdc_ack   (o_cdc_dmem_ar_ack)
  );

  // Source half of the dmem_r channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_R_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_r_src (
    .i_clk_src   (i_clk_dm),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_dmem_r_valid),
    .i_data      (w_dmem_r_data),
    .o_ready     (w_dmem_r_ready),
    .o_cdc_req   (o_cdc_dmem_r_req),
    .o_cdc_data  (o_cdc_dmem_r_data),
    .i_cdc_ack   (i_cdc_dmem_r_ack)
  );

  // Source half of the sba_aw channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_aw_src (
    .i_clk_src   (i_clk_dm),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_sba_aw_valid),
    .i_data      (w_sba_aw_data),
    .o_ready     (w_sba_aw_ready),
    .o_cdc_req   (o_cdc_sba_aw_req),
    .o_cdc_data  (o_cdc_sba_aw_data),
    .i_cdc_ack   (i_cdc_sba_aw_ack)
  );

  // Source half of the sba_w channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_W_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_w_src (
    .i_clk_src   (i_clk_dm),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_sba_w_valid),
    .i_data      (w_sba_w_data),
    .o_ready     (w_sba_w_ready),
    .o_cdc_req   (o_cdc_sba_w_req),
    .o_cdc_data  (o_cdc_sba_w_data),
    .i_cdc_ack   (i_cdc_sba_w_ack)
  );

  // Destination half of the sba_b channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_B_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_b_dst (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_sba_b_valid),
    .o_data      (w_sba_b_data),
    .i_ready     (w_sba_b_ready),
    .i_cdc_req   (i_cdc_sba_b_req),
    .i_cdc_data  (i_cdc_sba_b_data),
    .o_cdc_ack   (o_cdc_sba_b_ack)
  );

  // Source half of the sba_ar channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_ar_src (
    .i_clk_src   (i_clk_dm),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_sba_ar_valid),
    .i_data      (w_sba_ar_data),
    .o_ready     (w_sba_ar_ready),
    .o_cdc_req   (o_cdc_sba_ar_req),
    .o_cdc_data  (o_cdc_sba_ar_data),
    .i_cdc_ack   (i_cdc_sba_ar_ack)
  );

  // Destination half of the sba_r channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_R_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_r_dst (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_sba_r_valid),
    .o_data      (w_sba_r_data),
    .i_ready     (w_sba_r_ready),
    .i_cdc_req   (i_cdc_sba_r_req),
    .i_cdc_data  (i_cdc_sba_r_data),
    .o_cdc_ack   (o_cdc_sba_r_ack)
  );

  // Tie-off of the unused APB5 inputs of the bridge half.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (32'd1),
    .PARA_TIE_VALUE (32'd0)
  ) u_vlsit_tie (
    .o_tie (w_tie)
  );

  // APB CSR crossing, completer half: runs one APB transfer per request.
  m_vlsit_apbcdc_slv #(
    .PARA_APBCDC_ADDR_W      (LPARA_APB_ADDR_W),
    .PARA_APBCDC_DATA_W      (LPARA_APB_DATA_W),
    .PARA_APBCDC_APB5        (32'd0),
    .PARA_APBCDC_USER_REQ_W  (32'd0),
    .PARA_APBCDC_USER_DATA_W (32'd0),
    .PARA_APBCDC_USER_RESP_W (32'd0),
    .PARA_APBCDC_HS_TYPE     (32'd0),
    .PARA_APBCDC_CELL_TYPE   (PARA_ASYNC_SYNC_TYPE)
  ) u_vlsit_apbcdc_slv (
    .i_clk_slv      (i_clk_dm),
    .i_rst_n_slv    (w_rst_n),
    .o_apb_psel     (o_apb_psel),
    .o_apb_penable  (o_apb_penable),
    .o_apb_pwrite   (o_apb_pwrite),
    .o_apb_paddr    (o_apb_paddr),
    .o_apb_pprot    (o_apb_pprot),
    .o_apb_pstrb    (o_apb_pstrb),
    .o_apb_pwdata   (o_apb_pwdata),
    .o_apb_pwakeup  (w_pwakeup_nc),
    .o_apb_pauser   (w_pauser_nc),
    .o_apb_pwuser   (w_pwuser_nc),
    .i_apb_pready   (i_apb_pready),
    .i_apb_prdata   (i_apb_prdata),
    .i_apb_pslverr  (i_apb_pslverr),
    .i_apb_pruser   (w_tie),
    .i_apb_pbuser   (w_tie),
    .i_req          (i_cdc_apb_req),
    .i_req_payload  (i_cdc_apb_req_data),
    .i_wakeup       (w_tie),
    .o_ack          (o_cdc_apb_ack),
    .o_resp_payload (o_cdc_apb_resp_data)
  );

endmodule
