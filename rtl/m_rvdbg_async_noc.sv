/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-23
 * Description  : NoC-side half of the asynchronous wrapper of m_rvdbg_top. It is placed next to
 *                the NoC port, runs on CLK-NOC and is reset by the DM reset, not by the NoC
 *                reset, because ndmreset resets the NoC but not the DM. i_rst_n_noc is used as a
 *                synchronized status. While it is low the NoC ports are quiet; a debug memory or
 *                APB access in flight is completed toward the DM and its response is discarded;
 *                an SBA access in flight is answered with SLVERR, so the SBA manager never waits
 *                for a lost response. One read and one write are outstanding per AXI port.
 */
`timescale 1ns/1ps

module m_rvdbg_async_noc #(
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
  // Parameter Description: AXI ID width of the SBA port.
  // Parameter values: 1 to 16; default is 1.
  // Parameter unit: bit
  parameter logic [31:0] PARA_SBA_ID_W = 32'd1,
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
  localparam logic [31:0] LPARA_APB_RESP_W = LPARA_APB_DATA_W + 32'd1,
  localparam logic [31:0] LPARA_RESP_SLVERR = 32'd2,
  localparam logic [31:0] LPARA_BURST_INCR = 32'd1
) (
  // Clock, resets and scan mode
  input  wire                         i_clk_noc,
  input  wire                         i_rst_n_noc,
  input  wire                         i_rst_n_dm,
  input  wire                         i_dft_scan_mode,

  // AXI4 debug memory subordinate, from the NoC
  input  wire  [PARA_DMEM_ID_W-1:0]   i_axi_dmem_awid,
  input  wire  [11:0]                 i_axi_dmem_awaddr,
  input  wire  [7:0]                  i_axi_dmem_awlen,
  input  wire  [2:0]                  i_axi_dmem_awsize,
  input  wire  [1:0]                  i_axi_dmem_awburst,
  input  wire                         i_axi_dmem_awvalid,
  output logic                        o_axi_dmem_awready,
  input  wire  [PARA_AXI_DATA_W-1:0]  i_axi_dmem_wdata,
  input  wire  [LPARA_STRB_W-1:0]     i_axi_dmem_wstrb,
  input  wire                         i_axi_dmem_wlast,
  input  wire                         i_axi_dmem_wvalid,
  output logic                        o_axi_dmem_wready,
  output logic [PARA_DMEM_ID_W-1:0]   o_axi_dmem_bid,
  output logic [1:0]                  o_axi_dmem_bresp,
  output logic                        o_axi_dmem_bvalid,
  input  wire                         i_axi_dmem_bready,
  input  wire  [PARA_DMEM_ID_W-1:0]   i_axi_dmem_arid,
  input  wire  [11:0]                 i_axi_dmem_araddr,
  input  wire  [7:0]                  i_axi_dmem_arlen,
  input  wire  [2:0]                  i_axi_dmem_arsize,
  input  wire  [1:0]                  i_axi_dmem_arburst,
  input  wire                         i_axi_dmem_arvalid,
  output logic                        o_axi_dmem_arready,
  output logic [PARA_DMEM_ID_W-1:0]   o_axi_dmem_rid,
  output logic [PARA_AXI_DATA_W-1:0]  o_axi_dmem_rdata,
  output logic [1:0]                  o_axi_dmem_rresp,
  output logic                        o_axi_dmem_rlast,
  output logic                        o_axi_dmem_rvalid,
  input  wire                         i_axi_dmem_rready,

  // AXI4 SBA manager, to the NoC
  output logic [PARA_SBA_ID_W-1:0]    o_axi_sba_awid,
  output logic [PARA_AXI_ADDR_W-1:0]  o_axi_sba_awaddr,
  output logic [7:0]                  o_axi_sba_awlen,
  output logic [2:0]                  o_axi_sba_awsize,
  output logic [1:0]                  o_axi_sba_awburst,
  output logic                        o_axi_sba_awlock,
  output logic [3:0]                  o_axi_sba_awcache,
  output logic [2:0]                  o_axi_sba_awprot,
  output logic [3:0]                  o_axi_sba_awqos,
  output logic [3:0]                  o_axi_sba_awregion,
  output logic                        o_axi_sba_awvalid,
  input  wire                         i_axi_sba_awready,
  output logic [PARA_AXI_DATA_W-1:0]  o_axi_sba_wdata,
  output logic [LPARA_STRB_W-1:0]     o_axi_sba_wstrb,
  output logic                        o_axi_sba_wlast,
  output logic                        o_axi_sba_wvalid,
  input  wire                         i_axi_sba_wready,
  input  wire  [1:0]                  i_axi_sba_bresp,
  input  wire                         i_axi_sba_bvalid,
  output logic                        o_axi_sba_bready,
  output logic [PARA_SBA_ID_W-1:0]    o_axi_sba_arid,
  output logic [PARA_AXI_ADDR_W-1:0]  o_axi_sba_araddr,
  output logic [7:0]                  o_axi_sba_arlen,
  output logic [2:0]                  o_axi_sba_arsize,
  output logic [1:0]                  o_axi_sba_arburst,
  output logic                        o_axi_sba_arlock,
  output logic [3:0]                  o_axi_sba_arcache,
  output logic [2:0]                  o_axi_sba_arprot,
  output logic [3:0]                  o_axi_sba_arqos,
  output logic [3:0]                  o_axi_sba_arregion,
  output logic                        o_axi_sba_arvalid,
  input  wire                         i_axi_sba_arready,
  input  wire  [PARA_AXI_DATA_W-1:0]  i_axi_sba_rdata,
  input  wire  [1:0]                  i_axi_sba_rresp,
  input  wire                         i_axi_sba_rvalid,
  output logic                        o_axi_sba_rready,

  // APB CSR completer, from the NoC
  input  wire  [15:0]                 i_apb_paddr,
  input  wire                         i_apb_psel,
  input  wire                         i_apb_pwrite,
  input  wire  [31:0]                 i_apb_pwdata,
  input  wire  [3:0]                  i_apb_pstrb,
  input  wire  [2:0]                  i_apb_pprot,
  output logic [31:0]                 o_apb_prdata,
  output logic                        o_apb_pready,
  output logic                        o_apb_pslverr,

  // Asynchronous channels of the debug memory port, to the other half
  output logic                        o_cdc_dmem_aw_req,
  output logic [LPARA_DM_AX_W-1:0]    o_cdc_dmem_aw_data,
  input  wire                         i_cdc_dmem_aw_ack,
  output logic                        o_cdc_dmem_w_req,
  output logic [LPARA_DM_W_W-1:0]     o_cdc_dmem_w_data,
  input  wire                         i_cdc_dmem_w_ack,
  input  wire                         i_cdc_dmem_b_req,
  input  wire  [LPARA_DM_B_W-1:0]     i_cdc_dmem_b_data,
  output logic                        o_cdc_dmem_b_ack,
  output logic                        o_cdc_dmem_ar_req,
  output logic [LPARA_DM_AX_W-1:0]    o_cdc_dmem_ar_data,
  input  wire                         i_cdc_dmem_ar_ack,
  input  wire                         i_cdc_dmem_r_req,
  input  wire  [LPARA_DM_R_W-1:0]     i_cdc_dmem_r_data,
  output logic                        o_cdc_dmem_r_ack,

  // Asynchronous channels of the SBA port, to the other half
  input  wire                         i_cdc_sba_aw_req,
  input  wire  [LPARA_SB_AX_W-1:0]    i_cdc_sba_aw_data,
  output logic                        o_cdc_sba_aw_ack,
  input  wire                         i_cdc_sba_w_req,
  input  wire  [LPARA_SB_W_W-1:0]     i_cdc_sba_w_data,
  output logic                        o_cdc_sba_w_ack,
  output logic                        o_cdc_sba_b_req,
  output logic [LPARA_SB_B_W-1:0]     o_cdc_sba_b_data,
  input  wire                         i_cdc_sba_b_ack,
  input  wire                         i_cdc_sba_ar_req,
  input  wire  [LPARA_SB_AX_W-1:0]    i_cdc_sba_ar_data,
  output logic                        o_cdc_sba_ar_ack,
  output logic                        o_cdc_sba_r_req,
  output logic [LPARA_SB_R_W-1:0]     o_cdc_sba_r_data,
  input  wire                         i_cdc_sba_r_ack,

  // Asynchronous channel of the APB CSR port, to the other half
  output logic                        o_cdc_apb_req,
  output logic [LPARA_APB_REQ_W-1:0]  o_cdc_apb_req_data,
  input  wire                         i_cdc_apb_ack,
  input  wire  [LPARA_APB_RESP_W-1:0] i_cdc_apb_resp_data
);

  // Debug memory write FSM: IDLE takes AW, DATA sends the W beats, RESP waits for B. The unused
  // encoding recovers to IDLE.
  typedef enum logic [1:0] {
    ENUM_ST_DWR_IDLE = 2'b00,
    ENUM_ST_DWR_DATA = 2'b01,
    ENUM_ST_DWR_RESP = 2'b10
  } dwr_state_type_def;

  // SBA write FSM: REQ sends AW and W, RESP waits for B, ERR answers SLVERR after a NoC reset.
  // The unused encoding recovers to REQ.
  typedef enum logic [1:0] {
    ENUM_ST_SWR_REQ  = 2'b00,
    ENUM_ST_SWR_RESP = 2'b01,
    ENUM_ST_SWR_ERR  = 2'b10
  } swr_state_type_def;

  // SBA read FSM: REQ sends AR, RESP waits for R, ERR answers SLVERR after a NoC reset. The
  // unused encoding recovers to REQ.
  typedef enum logic [1:0] {
    ENUM_ST_SRD_REQ  = 2'b00,
    ENUM_ST_SRD_RESP = 2'b01,
    ENUM_ST_SRD_ERR  = 2'b10
  } srd_state_type_def;

  // Internal signal declarations: resets and tie-off
  logic w_rst_n_sync;
  logic w_rst_n;
  logic w_noc_up;
  logic w_noc_down;
  logic w_tie;
  // Internal signal declarations: channels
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
  // Internal signal declarations: debug memory write and read
  dwr_state_type_def reg_fsm_dwr_current_state;
  dwr_state_type_def w_fsm_dwr_nxt_state;
  logic w_dwr_aw_hs;
  logic w_dwr_w_hs;
  logic w_dwr_done;
  logic w_dwr_cut;
  logic [LPARA_DM_AX_W-1:0] reg_dwr_aw;
  logic [7:0] reg_dwr_cnt;
  logic reg_dwr_sent;
  logic reg_dwr_aw_pend;
  logic reg_dwr_drop;
  logic reg_drd_busy;
  logic reg_drd_drop;
  logic w_drd_done;
  // Internal signal declarations: SBA write and read
  swr_state_type_def reg_fsm_swr_current_state;
  swr_state_type_def w_fsm_swr_nxt_state;
  srd_state_type_def reg_fsm_srd_current_state;
  srd_state_type_def w_fsm_srd_nxt_state;
  logic w_swr_req;
  logic w_swr_err;
  logic w_swr_aw_end;
  logic w_swr_w_end;
  logic reg_swr_aw_done;
  logic reg_swr_w_done;
  logic w_srd_err;
  // Internal signal declarations: APB guard
  logic reg_apb_busy;
  logic reg_apb_drop;
  logic w_apb_start;
  logic w_apb_psel;
  logic w_apb_done;
  logic w_pruser_nc;
  logic w_pbuser_nc;
  logic w_wakeup_nc;

  // NoC in reset, seen in CLK-NOC two edges after the reset level changes.
  assign w_noc_down = ~w_noc_up;

  // ---------------------------------------------------------------------------------------------
  // Debug memory write: AW is held here and crosses only after the first W beat was launched, so
  // a NoC reset between AW and W leaves nothing pending in the DM.
  // ---------------------------------------------------------------------------------------------

  // AW is taken in IDLE. A W beat crosses from the NoC, or is a padding beat without strobes
  // when a started burst was cut by a NoC reset. The ready of the source half marks the beat.
  assign o_axi_dmem_awready = (reg_fsm_dwr_current_state == ENUM_ST_DWR_IDLE) & w_noc_up;
  assign w_dwr_aw_hs = i_axi_dmem_awvalid & o_axi_dmem_awready;
  assign w_dmem_w_valid = (reg_fsm_dwr_current_state == ENUM_ST_DWR_DATA) &
                          (reg_dwr_drop | (i_axi_dmem_wvalid & w_noc_up));
  // W payload: padding beat or NoC beat; the last padding beat carries WLAST.
  assign w_dmem_w_data = reg_dwr_drop ?
                         {{(PARA_AXI_DATA_W + LPARA_STRB_W){1'b0}}, (reg_dwr_cnt == 8'd0)} :
                         {i_axi_dmem_wdata, i_axi_dmem_wstrb, i_axi_dmem_wlast};
  // W beat launched, and WREADY toward the NoC.
  assign w_dwr_w_hs = w_dmem_w_ready;
  assign o_axi_dmem_wready = w_dmem_w_ready & ~reg_dwr_drop;

  // AW launch from the holding register; the request stays until the source half takes it, also
  // during a NoC reset, because the DM already has the first W beat.
  assign w_dmem_aw_valid = reg_dwr_aw_pend;
  assign w_dmem_aw_data = reg_dwr_aw;

  // B goes to the NoC, or is discarded when the write was cut by a NoC reset.
  assign {o_axi_dmem_bid, o_axi_dmem_bresp} = w_dmem_b_data;
  assign o_axi_dmem_bvalid = w_dmem_b_valid & ~reg_dwr_drop & w_noc_up;
  assign w_dmem_b_ready = reg_dwr_drop | (i_axi_dmem_bready & w_noc_up);
  assign w_dwr_done = w_dmem_b_valid & w_dmem_b_ready;

  // Cut: the NoC is in reset while a write has at least its first beat launched.
  assign w_dwr_cut = w_noc_down & (reg_fsm_dwr_current_state != ENUM_ST_DWR_IDLE) &
                     (reg_dwr_sent | w_dwr_w_hs);

  // Debug memory write next state. A NoC reset before the first launched beat cancels the write.
  always_comb begin : p_com_fsm_dwr
    w_fsm_dwr_nxt_state = reg_fsm_dwr_current_state;
    case (reg_fsm_dwr_current_state)
      ENUM_ST_DWR_IDLE: begin
        if (w_dwr_aw_hs)
          w_fsm_dwr_nxt_state = ENUM_ST_DWR_DATA;
      end
      ENUM_ST_DWR_DATA: begin
        if (w_dwr_w_hs && (reg_dwr_cnt == 8'd0))
          w_fsm_dwr_nxt_state = ENUM_ST_DWR_RESP;
        else if (w_noc_down && !reg_dwr_sent && !w_dwr_w_hs)
          w_fsm_dwr_nxt_state = ENUM_ST_DWR_IDLE;
      end
      ENUM_ST_DWR_RESP: begin
        if (w_dwr_done)
          w_fsm_dwr_nxt_state = ENUM_ST_DWR_IDLE;
      end
      default: w_fsm_dwr_nxt_state = ENUM_ST_DWR_IDLE;
    endcase
  end

  // Debug memory write current state.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_fsm_dwr
    if (!w_rst_n)
      reg_fsm_dwr_current_state <= ENUM_ST_DWR_IDLE;
    else
      reg_fsm_dwr_current_state <= w_fsm_dwr_nxt_state;
  end

  // Write bookkeeping: held AW, beats left after the current one, first beat launched, AW waiting
  // for its launch.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_dwr
    if (!w_rst_n) begin
      reg_dwr_aw      <= '0;
      reg_dwr_cnt     <= '0;
      reg_dwr_sent    <= 1'b0;
      reg_dwr_aw_pend <= 1'b0;
    end else if (w_dwr_aw_hs) begin
      reg_dwr_aw   <= {i_axi_dmem_awid, i_axi_dmem_awaddr, i_axi_dmem_awlen, i_axi_dmem_awsize,
                       i_axi_dmem_awburst};
      reg_dwr_cnt  <= i_axi_dmem_awlen;
      reg_dwr_sent <= 1'b0;
    end else begin
      reg_dwr_cnt     <= reg_dwr_cnt - 8'(w_dwr_w_hs);
      reg_dwr_sent    <= reg_dwr_sent | w_dwr_w_hs;
      reg_dwr_aw_pend <= (reg_dwr_aw_pend & ~w_dmem_aw_ready) | (w_dwr_w_hs & ~reg_dwr_sent);
    end
  end

  // Drop flag of the write: set when the NoC goes into reset with a started write, cleared when
  // the DM has answered.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_dwr_drop
    if (!w_rst_n)
      reg_dwr_drop <= 1'b0;
    else
      reg_dwr_drop <= (reg_dwr_drop | w_dwr_cut) & ~w_dwr_done;
  end

  // ---------------------------------------------------------------------------------------------
  // Debug memory read: one burst at a time
  // ---------------------------------------------------------------------------------------------

  // AR crosses while no read is open; its ready is the launch mark of the source half.
  assign w_dmem_ar_valid = i_axi_dmem_arvalid & w_noc_up & ~reg_drd_busy;
  assign w_dmem_ar_data = {i_axi_dmem_arid, i_axi_dmem_araddr, i_axi_dmem_arlen, i_axi_dmem_arsize,
                           i_axi_dmem_arburst};
  // ARREADY toward the NoC.
  assign o_axi_dmem_arready = w_dmem_ar_ready;

  // R beats go to the NoC, or are discarded up to the last beat after a NoC reset.
  assign {o_axi_dmem_rid, o_axi_dmem_rdata, o_axi_dmem_rresp, o_axi_dmem_rlast} = w_dmem_r_data;
  assign o_axi_dmem_rvalid = w_dmem_r_valid & ~reg_drd_drop & w_noc_up;
  assign w_dmem_r_ready = reg_drd_drop | (i_axi_dmem_rready & w_noc_up);
  assign w_drd_done = w_dmem_r_valid & w_dmem_r_ready & w_dmem_r_data[0];

  // Read bookkeeping: open from the AR launch to the last R beat; the drop flag marks an open
  // read cut by a NoC reset.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_drd
    if (!w_rst_n) begin
      reg_drd_busy <= 1'b0;
      reg_drd_drop <= 1'b0;
    end else begin
      reg_drd_busy <= (reg_drd_busy | w_dmem_ar_ready) & ~w_drd_done;
      reg_drd_drop <= (reg_drd_drop | (w_noc_down & (reg_drd_busy | w_dmem_ar_ready))) & ~w_drd_done;
    end
  end

  // ---------------------------------------------------------------------------------------------
  // SBA write: one single-beat write at a time (IF-003)
  // ---------------------------------------------------------------------------------------------

  // Constant attributes of the SBA write, equal to the outputs of m_rvdbg_sba.
  assign o_axi_sba_awid = '0;
  assign o_axi_sba_awlen = 8'd0;
  assign o_axi_sba_awburst = 2'(LPARA_BURST_INCR);
  assign o_axi_sba_awlock = 1'b0;
  assign o_axi_sba_awcache = 4'd0;
  assign o_axi_sba_awqos = 4'd0;
  assign o_axi_sba_awregion = 4'd0;
  assign o_axi_sba_wlast = 1'b1;

  // AW and W are offered in REQ while the NoC is up. In ERR both are taken without the NoC.
  assign w_swr_req = (reg_fsm_swr_current_state == ENUM_ST_SWR_REQ) & w_noc_up;
  assign w_swr_err = (reg_fsm_swr_current_state == ENUM_ST_SWR_ERR);
  assign {o_axi_sba_awaddr, o_axi_sba_awsize, o_axi_sba_awprot} = w_sba_aw_data;
  assign o_axi_sba_awvalid = w_sba_aw_valid & w_swr_req;
  assign w_sba_aw_ready = (w_swr_req & i_axi_sba_awready) | w_swr_err;
  assign {o_axi_sba_wdata, o_axi_sba_wstrb} = w_sba_w_data;
  assign o_axi_sba_wvalid = w_sba_w_valid & w_swr_req;
  assign w_sba_w_ready = (w_swr_req & i_axi_sba_wready) | w_swr_err;
  assign w_swr_aw_end = reg_swr_aw_done | (w_sba_aw_valid & w_sba_aw_ready);
  assign w_swr_w_end = reg_swr_w_done | (w_sba_w_valid & w_sba_w_ready);

  // B: the NoC response in RESP, or SLVERR in ERR when both AW and W have been taken.
  assign w_sba_b_valid = ((reg_fsm_swr_current_state == ENUM_ST_SWR_RESP) & i_axi_sba_bvalid &
                          w_noc_up) | (w_swr_err & reg_swr_aw_done & reg_swr_w_done);
  // B payload and BREADY toward the NoC.
  assign w_sba_b_data = w_swr_err ? 2'(LPARA_RESP_SLVERR) : i_axi_sba_bresp;
  assign o_axi_sba_bready = w_sba_b_ready & ~w_swr_err;

  // SBA write next state: a NoC reset with any part of a write present leads to ERR.
  always_comb begin : p_com_fsm_swr
    w_fsm_swr_nxt_state = reg_fsm_swr_current_state;
    case (reg_fsm_swr_current_state)
      ENUM_ST_SWR_REQ: begin
        if (w_swr_aw_end && w_swr_w_end)
          w_fsm_swr_nxt_state = ENUM_ST_SWR_RESP;
        else if (w_noc_down && (w_sba_aw_valid || w_sba_w_valid || w_swr_aw_end || w_swr_w_end))
          w_fsm_swr_nxt_state = ENUM_ST_SWR_ERR;
      end
      ENUM_ST_SWR_RESP: begin
        if (w_sba_b_ready)
          w_fsm_swr_nxt_state = ENUM_ST_SWR_REQ;
        else if (w_noc_down)
          w_fsm_swr_nxt_state = ENUM_ST_SWR_ERR;
      end
      ENUM_ST_SWR_ERR: begin
        if (w_sba_b_ready)
          w_fsm_swr_nxt_state = ENUM_ST_SWR_REQ;
      end
      default: w_fsm_swr_nxt_state = ENUM_ST_SWR_REQ;
    endcase
  end

  // SBA write current state.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_fsm_swr
    if (!w_rst_n)
      reg_fsm_swr_current_state <= ENUM_ST_SWR_REQ;
    else
      reg_fsm_swr_current_state <= w_fsm_swr_nxt_state;
  end

  // AW and W taken flags of the open SBA write, cleared when its response is launched.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_swr
    if (!w_rst_n) begin
      reg_swr_aw_done <= 1'b0;
      reg_swr_w_done  <= 1'b0;
    end else begin
      reg_swr_aw_done <= w_swr_aw_end & ~w_sba_b_ready;
      reg_swr_w_done  <= w_swr_w_end & ~w_sba_b_ready;
    end
  end

  // ---------------------------------------------------------------------------------------------
  // SBA read: one single-beat read at a time (IF-003)
  // ---------------------------------------------------------------------------------------------

  // Constant attributes of the SBA read, equal to the outputs of m_rvdbg_sba.
  assign o_axi_sba_arid = '0;
  assign o_axi_sba_arlen = 8'd0;
  assign o_axi_sba_arburst = 2'(LPARA_BURST_INCR);
  assign o_axi_sba_arlock = 1'b0;
  assign o_axi_sba_arcache = 4'd0;
  assign o_axi_sba_arqos = 4'd0;
  assign o_axi_sba_arregion = 4'd0;

  // AR is offered in REQ while the NoC is up. In ERR it is taken without the NoC.
  assign w_srd_err = (reg_fsm_srd_current_state == ENUM_ST_SRD_ERR);
  assign {o_axi_sba_araddr, o_axi_sba_arsize, o_axi_sba_arprot} = w_sba_ar_data;
  assign o_axi_sba_arvalid = w_sba_ar_valid & (reg_fsm_srd_current_state == ENUM_ST_SRD_REQ) &
                             w_noc_up;
  // AR taken by the NoC, or without the NoC in ERR.
  assign w_sba_ar_ready = (o_axi_sba_arvalid & i_axi_sba_arready) | w_srd_err;

  // R: the NoC response in RESP, or zero data with SLVERR in ERR when AR has been taken.
  assign w_sba_r_valid = ((reg_fsm_srd_current_state == ENUM_ST_SRD_RESP) & i_axi_sba_rvalid &
                          w_noc_up) | (w_srd_err & ~w_sba_ar_valid);
  // R payload.
  assign w_sba_r_data = w_srd_err ? {{PARA_AXI_DATA_W{1'b0}}, 2'(LPARA_RESP_SLVERR)} :
                                    {i_axi_sba_rdata, i_axi_sba_rresp};
  // RREADY toward the NoC.
  assign o_axi_sba_rready = w_sba_r_ready & ~w_srd_err;

  // SBA read next state: a NoC reset with a read present leads to ERR.
  always_comb begin : p_com_fsm_srd
    w_fsm_srd_nxt_state = reg_fsm_srd_current_state;
    case (reg_fsm_srd_current_state)
      ENUM_ST_SRD_REQ: begin
        if (w_noc_down && w_sba_ar_valid)
          w_fsm_srd_nxt_state = ENUM_ST_SRD_ERR;
        else if (w_sba_ar_valid && w_sba_ar_ready)
          w_fsm_srd_nxt_state = ENUM_ST_SRD_RESP;
      end
      ENUM_ST_SRD_RESP: begin
        if (w_sba_r_ready)
          w_fsm_srd_nxt_state = ENUM_ST_SRD_REQ;
        else if (w_noc_down)
          w_fsm_srd_nxt_state = ENUM_ST_SRD_ERR;
      end
      ENUM_ST_SRD_ERR: begin
        if (w_sba_r_ready)
          w_fsm_srd_nxt_state = ENUM_ST_SRD_REQ;
      end
      default: w_fsm_srd_nxt_state = ENUM_ST_SRD_REQ;
    endcase
  end

  // SBA read current state.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_fsm_srd
    if (!w_rst_n)
      reg_fsm_srd_current_state <= ENUM_ST_SRD_REQ;
    else
      reg_fsm_srd_current_state <= w_fsm_srd_nxt_state;
  end

  // ---------------------------------------------------------------------------------------------
  // APB CSR guard: the transfer toward the bridge half is regenerated, so a transfer that starts
  // after a NoC reset waits until the cut one has ended and never sees its response.
  // ---------------------------------------------------------------------------------------------

  // Start: PSEL high with no open transfer is always a new transfer, in its Setup phase or held
  // in its Access phase behind a cut transfer.
  assign w_apb_start = i_apb_psel & w_noc_up & ~reg_apb_busy;
  assign w_apb_psel = w_apb_start | reg_apb_busy;
  assign o_apb_pready = w_apb_done & ~reg_apb_drop & w_noc_up;

  // Guard flags: transfer open; open transfer cut by a NoC reset.
  always_ff @(posedge i_clk_noc, negedge w_rst_n) begin : p_ff_apb
    if (!w_rst_n) begin
      reg_apb_busy <= 1'b0;
      reg_apb_drop <= 1'b0;
    end else begin
      reg_apb_busy <= w_apb_start | (reg_apb_busy & ~w_apb_done);
      reg_apb_drop <= (reg_apb_drop | (w_noc_down & reg_apb_busy)) & ~w_apb_done;
    end
  end

  // ---------------------------------------------------------------------------------------------
  // Resets and crossings
  // ---------------------------------------------------------------------------------------------

  // Reset of this half: the DM reset, asserted asynchronously and released in CLK-NOC. Both
  // halves use the DM reset only, so the toggles of every channel stay in step (RDC-003).
  m_vlsit_rst_sync #(
    .PARA_RST_SYNC_TYPE (LPARA_RST_SYNC_TYPE)
  ) u_vlsit_rst_sync (
    .i_clk_dst   (i_clk_noc),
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

  // NoC reset level as a status bit of CLK-NOC (RDC-004); it resets no flop of this module.
  m_vlsit_afifo_cell_sync #(
    .PARA_AFIFO_CELL_RST_VAL (32'd0),
    .PARA_AFIFO_CELL_TYPE    (PARA_ASYNC_SYNC_TYPE)
  ) u_noc_rst_sync (
    .i_clk_dst   (i_clk_noc),
    .i_rst_n_dst (w_rst_n),
    .i_d         (i_rst_n_noc),
    .o_q         (w_noc_up)
  );

  // Source half of the dmem_aw channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_aw_src (
    .i_clk_src   (i_clk_noc),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_dmem_aw_valid),
    .i_data      (w_dmem_aw_data),
    .o_ready     (w_dmem_aw_ready),
    .o_cdc_req   (o_cdc_dmem_aw_req),
    .o_cdc_data  (o_cdc_dmem_aw_data),
    .i_cdc_ack   (i_cdc_dmem_aw_ack)
  );

  // Source half of the dmem_w channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_W_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_w_src (
    .i_clk_src   (i_clk_noc),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_dmem_w_valid),
    .i_data      (w_dmem_w_data),
    .o_ready     (w_dmem_w_ready),
    .o_cdc_req   (o_cdc_dmem_w_req),
    .o_cdc_data  (o_cdc_dmem_w_data),
    .i_cdc_ack   (i_cdc_dmem_w_ack)
  );

  // Destination half of the dmem_b channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_B_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_b_dst (
    .i_clk_dst   (i_clk_noc),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_dmem_b_valid),
    .o_data      (w_dmem_b_data),
    .i_ready     (w_dmem_b_ready),
    .i_cdc_req   (i_cdc_dmem_b_req),
    .i_cdc_data  (i_cdc_dmem_b_data),
    .o_cdc_ack   (o_cdc_dmem_b_ack)
  );

  // Source half of the dmem_ar channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_ar_src (
    .i_clk_src   (i_clk_noc),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_dmem_ar_valid),
    .i_data      (w_dmem_ar_data),
    .o_ready     (w_dmem_ar_ready),
    .o_cdc_req   (o_cdc_dmem_ar_req),
    .o_cdc_data  (o_cdc_dmem_ar_data),
    .i_cdc_ack   (i_cdc_dmem_ar_ack)
  );

  // Destination half of the dmem_r channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_DM_R_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_dmem_r_dst (
    .i_clk_dst   (i_clk_noc),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_dmem_r_valid),
    .o_data      (w_dmem_r_data),
    .i_ready     (w_dmem_r_ready),
    .i_cdc_req   (i_cdc_dmem_r_req),
    .i_cdc_data  (i_cdc_dmem_r_data),
    .o_cdc_ack   (o_cdc_dmem_r_ack)
  );

  // Destination half of the sba_aw channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_aw_dst (
    .i_clk_dst   (i_clk_noc),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_sba_aw_valid),
    .o_data      (w_sba_aw_data),
    .i_ready     (w_sba_aw_ready),
    .i_cdc_req   (i_cdc_sba_aw_req),
    .i_cdc_data  (i_cdc_sba_aw_data),
    .o_cdc_ack   (o_cdc_sba_aw_ack)
  );

  // Destination half of the sba_w channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_W_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_w_dst (
    .i_clk_dst   (i_clk_noc),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_sba_w_valid),
    .o_data      (w_sba_w_data),
    .i_ready     (w_sba_w_ready),
    .i_cdc_req   (i_cdc_sba_w_req),
    .i_cdc_data  (i_cdc_sba_w_data),
    .o_cdc_ack   (o_cdc_sba_w_ack)
  );

  // Source half of the sba_b channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_B_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_b_src (
    .i_clk_src   (i_clk_noc),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_sba_b_valid),
    .i_data      (w_sba_b_data),
    .o_ready     (w_sba_b_ready),
    .o_cdc_req   (o_cdc_sba_b_req),
    .o_cdc_data  (o_cdc_sba_b_data),
    .i_cdc_ack   (i_cdc_sba_b_ack)
  );

  // Destination half of the sba_ar channel.
  m_rvdbg_async_dst #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_AX_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_ar_dst (
    .i_clk_dst   (i_clk_noc),
    .i_rst_n_dst (w_rst_n),
    .o_valid     (w_sba_ar_valid),
    .o_data      (w_sba_ar_data),
    .i_ready     (w_sba_ar_ready),
    .i_cdc_req   (i_cdc_sba_ar_req),
    .i_cdc_data  (i_cdc_sba_ar_data),
    .o_cdc_ack   (o_cdc_sba_ar_ack)
  );

  // Source half of the sba_r channel.
  m_rvdbg_async_src #(
    .PARA_ASYNC_DATA_W    (LPARA_SB_R_W),
    .PARA_ASYNC_SYNC_TYPE (PARA_ASYNC_SYNC_TYPE)
  ) u_sba_r_src (
    .i_clk_src   (i_clk_noc),
    .i_rst_n_src (w_rst_n),
    .i_valid     (w_sba_r_valid),
    .i_data      (w_sba_r_data),
    .o_ready     (w_sba_r_ready),
    .o_cdc_req   (o_cdc_sba_r_req),
    .o_cdc_data  (o_cdc_sba_r_data),
    .i_cdc_ack   (i_cdc_sba_r_ack)
  );

  // Tie-off of the unused APB5 inputs of the bridge half.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (32'd1),
    .PARA_TIE_VALUE (32'd0)
  ) u_vlsit_tie (
    .o_tie (w_tie)
  );

  // APB CSR crossing, requester half.
  m_vlsit_apbcdc_mst #(
    .PARA_APBCDC_ADDR_W      (LPARA_APB_ADDR_W),
    .PARA_APBCDC_DATA_W      (LPARA_APB_DATA_W),
    .PARA_APBCDC_APB5        (32'd0),
    .PARA_APBCDC_USER_REQ_W  (32'd0),
    .PARA_APBCDC_USER_DATA_W (32'd0),
    .PARA_APBCDC_USER_RESP_W (32'd0),
    .PARA_APBCDC_HS_TYPE     (32'd0),
    .PARA_APBCDC_CELL_TYPE   (PARA_ASYNC_SYNC_TYPE)
  ) u_vlsit_apbcdc_mst (
    .i_clk_mst      (i_clk_noc),
    .i_rst_n_mst    (w_rst_n),
    .i_apb_psel     (w_apb_psel),
    .i_apb_penable  (reg_apb_busy),
    .i_apb_pwrite   (i_apb_pwrite),
    .i_apb_paddr    (i_apb_paddr),
    .i_apb_pprot    (i_apb_pprot),
    .i_apb_pstrb    (i_apb_pstrb),
    .i_apb_pwdata   (i_apb_pwdata),
    .i_apb_pwakeup  (w_tie),
    .i_apb_pauser   (w_tie),
    .i_apb_pwuser   (w_tie),
    .o_apb_pready   (w_apb_done),
    .o_apb_prdata   (o_apb_prdata),
    .o_apb_pslverr  (o_apb_pslverr),
    .o_apb_pruser   (w_pruser_nc),
    .o_apb_pbuser   (w_pbuser_nc),
    .o_req          (o_cdc_apb_req),
    .o_req_payload  (o_cdc_apb_req_data),
    .o_wakeup       (w_wakeup_nc),
    .i_ack          (i_cdc_apb_ack),
    .i_resp_payload (i_cdc_apb_resp_data)
  );

endmodule
