/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-14
 * Description  : Structural top of the RISC-V debug system (DTM, DM, debug memory, SBA manager,
 *                security and CSR): parameters, ports, interconnect and instances only (section
 *                14.2). The DMI crosses CLK-TCK and CLK-DM through two m_vlsit_ahs2_top instances
 *                (CDC-001, CDC-002); the version register and the CSR control tie-offs come from
 *                m_vlsit_tie instances (R-067, section 11.3); the SBA outputs are tied idle by
 *                m_vlsit_tie when PARA_SBA_EN = 0. Illegal configurations stop elaboration with
 *                $fatal (REQ-PARAM-001).
 *                Decisions: DEC-025 PARA_DMEM_WR_SPLIT, DEC-026 PARA_DMEM_EVENT_DUAL (both
 *                passed to u_dm_mem; PARA_DMEM_WR_SPLIT also to u_dm_ctrl).
 *                Deviation (R-011): the REQ-PARAM-001 check uses $fatal, which P14 allows only in
 *                the VLSIT_SYNTHESIS simulation branch (SCP-03); synthesis flows skip the check.
 */
`timescale 1ns/1ps

module m_rvdbg_top #(
  // Parameter Description: number of harts connected to the DM.
  // Parameter values: 1 to 32; default is 4.
  // Parameter unit: harts
  parameter logic [31:0] PARA_HART_NUM = 32'd4,
  // Parameter Description: mhartid of hart 0 of this DM.
  // Parameter values: 0 to 2^20 - 32; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_HARTID_BASE = 32'd0,
  // Parameter Description: register width of the harts.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_XLEN = 32'd64,
  // Parameter Description: number of program buffer words.
  // Parameter values: 1 to 16; default is 2.
  // Parameter unit: words
  parameter logic [31:0] PARA_PROGBUF_SIZE = 32'd2,
  // Parameter Description: builds Access Memory.
  // Parameter values: 0 off, 1 on; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ABS_MEM_EN = 32'd0,
  // Parameter Description: builds System Bus Access.
  // Parameter values: 0 off, 1 on; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_SBA_EN = 32'd1,
  // Parameter Description: AxPROT value of SBA transactions.
  // Parameter values: 0 to 7; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_SBA_AXPROT = 32'd1,
  // Parameter Description: builds the authentication port.
  // Parameter values: 0 off, 1 on; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_AUTH_EN = 32'd0,
  // Parameter Description: builds the fault-injection hardened debug gate.
  // Parameter values: 0 off, 1 on; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_GATE_HARDEN = 32'd0,
  // Parameter Description: number of halt and resume groups, group 0 excluded.
  // Parameter values: 0 to 31; default is 4.
  // Parameter unit: groups
  parameter logic [31:0] PARA_HALT_GROUP_NUM = 32'd4,
  // Parameter Description: number of external trigger inputs and outputs.
  // Parameter values: 0 to 16; default is 2.
  // Parameter unit: triggers
  parameter logic [31:0] PARA_EXT_TRIGGER_NUM = 32'd2,
  // Parameter Description: AXI address width of both AXI ports.
  // Parameter values: 32 to 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_ADDR_W = 32'd64,
  // Parameter Description: AXI data width of both AXI ports.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_DATA_W = 32'd64,
  // Parameter Description: AXI ID width of the debug memory subordinate.
  // Parameter values: 1 to 16; default is 4.
  // Parameter unit: bits
  parameter logic [31:0] PARA_DMEM_ID_W = 32'd4,
  // Parameter Description: AXI ID width of the SBA manager.
  // Parameter values: 1 to 16; default is 1.
  // Parameter unit: bits
  parameter logic [31:0] PARA_SBA_ID_W = 32'd1,
  // Parameter Description: JTAG IDCODE value (placeholder, ASM-001).
  // Parameter values: any 32-bit value with bit 0 = 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_IDCODE = 32'h0000_0001,
  // Parameter Description: data-word write port of the debug memory (DEC-025): 0 one slice per
  // word, 1 one 32-bit lane per cycle with a W stall.
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_DMEM_WR_SPLIT = 32'd0,
  // Parameter Description: two hart events in one 64-bit W beat (DEC-026): 0 the lane-1 event
  // is dropped, 1 both are reported.
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_DMEM_EVENT_DUAL = 32'd0,
  localparam logic [31:0] LPARA_DATACOUNT = (PARA_XLEN / 32) * (1 + PARA_ABS_MEM_EN),
  localparam logic [31:0] LPARA_EXT_TRIGGER_W = (PARA_EXT_TRIGGER_NUM > 0) ? PARA_EXT_TRIGGER_NUM :
                                                32'd1,
  localparam logic [31:0] LPARA_GATE_W = (PARA_GATE_HARDEN == 32'd1) ? 32'd4 : 32'd1,
  localparam logic [31:0] LPARA_HART_IDX_W = 32'd5,
  localparam logic [31:0] LPARA_MEM_WDATA_W = (PARA_DMEM_WR_SPLIT != 0) ? 32 : 32 * LPARA_DATACOUNT,
  localparam logic [31:0] LPARA_MEM_WSTRB_W = LPARA_MEM_WDATA_W / 8,
  localparam logic [31:0] LPARA_DMI_REQ_W = 32'd42,
  localparam logic [31:0] LPARA_DMI_RESP_W = 32'd35,
  localparam logic [31:0] LPARA_CDC_SYNC_TYPE = 32'd2,
  localparam logic [31:0] LPARA_VERSION = 32'h0001_0000,
  localparam logic [31:0] LPARA_CSR_TIE_W = 32'd7,
  localparam logic [31:0] LPARA_CSR_TIE = 32'h0000_002F,
  localparam logic [31:0] LPARA_SBA_AX_W = PARA_SBA_ID_W + PARA_AXI_ADDR_W + 32'd30,
  localparam logic [31:0] LPARA_SBA_RES_W = 32'd69
) (
  // Clocks and resets
  input  wire                            i_clk_dm,
  input  wire                            i_rst_n_dm,
  input  wire                            i_clk_tck,
  input  wire                            i_rst_n_tck,

  // JTAG
  input  wire                            i_jtag_tms,
  input  wire                            i_jtag_tdi,
  output logic                           o_jtag_tdo,
  output logic                           o_jtag_tdo_oe,

  // Hart and system control
  output logic [PARA_HART_NUM-1:0]       o_ctrl_hart_debug_req,
  output logic [PARA_HART_NUM-1:0]       o_ctrl_hart_rst_req,
  input  wire  [PARA_HART_NUM-1:0]       i_sts_hart_in_rst,
  input  wire  [PARA_HART_NUM-1:0]       i_sts_hart_unavailable,
  output logic                           o_ctrl_ndmreset,
  input  wire                            i_sts_ndmreset_pending,
  input  wire  [LPARA_EXT_TRIGGER_W-1:0] i_ctrl_ext_trigger,
  output logic [LPARA_EXT_TRIGGER_W-1:0] o_ctrl_ext_trigger,

  // Authentication engine
  output logic                           o_auth_wr_valid,
  output logic [31:0]                    o_auth_wr_data,
  output logic                           o_auth_rd_valid,
  input  wire  [31:0]                    i_auth_rd_data,
  input  wire                            i_auth_busy,
  input  wire  [LPARA_GATE_W-1:0]        i_auth_ok,
  input  wire                            i_auth_fail,

  // Debug enable, alarm and scan
  input  wire  [LPARA_GATE_W-1:0]        i_ctrl_debug_en,
  output logic                           o_sec_alarm,
  input  wire                            i_dft_scan_mode,

  // APB CSR port
  input  wire  [15:0]                    i_apb_paddr,
  input  wire                            i_apb_psel,
  input  wire                            i_apb_penable,
  input  wire                            i_apb_pwrite,
  input  wire  [31:0]                    i_apb_pwdata,
  input  wire  [3:0]                     i_apb_pstrb,
  input  wire  [2:0]                     i_apb_pprot,
  output logic [31:0]                    o_apb_prdata,
  output logic                           o_apb_pready,
  output logic                           o_apb_pslverr,

  // Interrupt
  output logic                           o_int_rvdbg,

  // AXI4 debug memory subordinate
  input  wire  [PARA_DMEM_ID_W-1:0]      i_axi_dmem_awid,
  input  wire  [PARA_AXI_ADDR_W-1:0]     i_axi_dmem_awaddr,
  input  wire  [7:0]                     i_axi_dmem_awlen,
  input  wire  [2:0]                     i_axi_dmem_awsize,
  input  wire  [1:0]                     i_axi_dmem_awburst,
  input  wire                            i_axi_dmem_awlock,
  input  wire  [3:0]                     i_axi_dmem_awcache,
  input  wire  [2:0]                     i_axi_dmem_awprot,
  input  wire  [3:0]                     i_axi_dmem_awqos,
  input  wire  [3:0]                     i_axi_dmem_awregion,
  input  wire                            i_axi_dmem_awvalid,
  output logic                           o_axi_dmem_awready,
  input  wire  [PARA_AXI_DATA_W-1:0]     i_axi_dmem_wdata,
  input  wire  [PARA_AXI_DATA_W/8-1:0]   i_axi_dmem_wstrb,
  input  wire                            i_axi_dmem_wlast,
  input  wire                            i_axi_dmem_wvalid,
  output logic                           o_axi_dmem_wready,
  output logic [PARA_DMEM_ID_W-1:0]      o_axi_dmem_bid,
  output logic [1:0]                     o_axi_dmem_bresp,
  output logic                           o_axi_dmem_bvalid,
  input  wire                            i_axi_dmem_bready,
  input  wire  [PARA_DMEM_ID_W-1:0]      i_axi_dmem_arid,
  input  wire  [PARA_AXI_ADDR_W-1:0]     i_axi_dmem_araddr,
  input  wire  [7:0]                     i_axi_dmem_arlen,
  input  wire  [2:0]                     i_axi_dmem_arsize,
  input  wire  [1:0]                     i_axi_dmem_arburst,
  input  wire                            i_axi_dmem_arlock,
  input  wire  [3:0]                     i_axi_dmem_arcache,
  input  wire  [2:0]                     i_axi_dmem_arprot,
  input  wire  [3:0]                     i_axi_dmem_arqos,
  input  wire  [3:0]                     i_axi_dmem_arregion,
  input  wire                            i_axi_dmem_arvalid,
  output logic                           o_axi_dmem_arready,
  output logic [PARA_DMEM_ID_W-1:0]      o_axi_dmem_rid,
  output logic [PARA_AXI_DATA_W-1:0]     o_axi_dmem_rdata,
  output logic [1:0]                     o_axi_dmem_rresp,
  output logic                           o_axi_dmem_rlast,
  output logic                           o_axi_dmem_rvalid,
  input  wire                            i_axi_dmem_rready,

  // AXI4 SBA manager
  output logic [PARA_SBA_ID_W-1:0]       o_axi_sba_awid,
  output logic [PARA_AXI_ADDR_W-1:0]     o_axi_sba_awaddr,
  output logic [7:0]                     o_axi_sba_awlen,
  output logic [2:0]                     o_axi_sba_awsize,
  output logic [1:0]                     o_axi_sba_awburst,
  output logic                           o_axi_sba_awlock,
  output logic [3:0]                     o_axi_sba_awcache,
  output logic [2:0]                     o_axi_sba_awprot,
  output logic [3:0]                     o_axi_sba_awqos,
  output logic [3:0]                     o_axi_sba_awregion,
  output logic                           o_axi_sba_awvalid,
  input  wire                            i_axi_sba_awready,
  output logic [PARA_AXI_DATA_W-1:0]     o_axi_sba_wdata,
  output logic [PARA_AXI_DATA_W/8-1:0]   o_axi_sba_wstrb,
  output logic                           o_axi_sba_wlast,
  output logic                           o_axi_sba_wvalid,
  input  wire                            i_axi_sba_wready,
  input  wire  [PARA_SBA_ID_W-1:0]       i_axi_sba_bid,
  input  wire  [1:0]                     i_axi_sba_bresp,
  input  wire                            i_axi_sba_bvalid,
  output logic                           o_axi_sba_bready,
  output logic [PARA_SBA_ID_W-1:0]       o_axi_sba_arid,
  output logic [PARA_AXI_ADDR_W-1:0]     o_axi_sba_araddr,
  output logic [7:0]                     o_axi_sba_arlen,
  output logic [2:0]                     o_axi_sba_arsize,
  output logic [1:0]                     o_axi_sba_arburst,
  output logic                           o_axi_sba_arlock,
  output logic [3:0]                     o_axi_sba_arcache,
  output logic [2:0]                     o_axi_sba_arprot,
  output logic [3:0]                     o_axi_sba_arqos,
  output logic [3:0]                     o_axi_sba_arregion,
  output logic                           o_axi_sba_arvalid,
  input  wire                            i_axi_sba_arready,
  input  wire  [PARA_SBA_ID_W-1:0]       i_axi_sba_rid,
  input  wire  [PARA_AXI_DATA_W-1:0]     i_axi_sba_rdata,
  input  wire  [1:0]                     i_axi_sba_rresp,
  input  wire                            i_axi_sba_rlast,
  input  wire                            i_axi_sba_rvalid,
  output logic                           o_axi_sba_rready
);

  // Internal signal declarations: resets and DMI crossing
  logic                           w_rst_n_tck;
  logic                           w_rst_n_dmi;
  logic                           w_rst_n_dm;
  logic                           w_dmi_req;
  logic [LPARA_DMI_REQ_W-1:0]     w_dmi_req_data_tck;
  logic [LPARA_DMI_REQ_W-1:0]     w_dmi_req_data_dm;
  logic                           w_dmi_resp_req;
  logic [LPARA_DMI_RESP_W-1:0]    w_dmi_resp_data_dm;
  logic [LPARA_DMI_RESP_W-1:0]    w_dmi_resp_data_tck;
  logic [1:0]                     w_tie_cdc;
  logic                           w_req_ack_data_nc;
  logic                           w_resp_ack_data_nc;
  // Internal signal declarations: security and status
  logic                           w_sec_gate;
  logic                           w_sec_auth_dec;
  logic [PARA_HART_NUM-1:0]       w_sec_hart_in_rst;
  logic [PARA_HART_NUM-1:0]       w_sec_hart_unavail;
  logic                           w_sec_ndmrst_pending;
  logic [LPARA_EXT_TRIGGER_W-1:0] w_sec_ext_trigger;
  logic                           w_sec_dmactive;
  logic                           w_sec_auth_ok;
  logic                           w_sec_any_halt;
  logic                           w_sec_sba_busy;
  logic                           w_sec_sberr_evt;
  // Internal signal declarations: debug memory
  logic [PARA_HART_NUM-1:0]       w_mem_flag_go;
  logic [PARA_HART_NUM-1:0]       w_mem_flag_resume;
  logic [31:0]                    w_mem_whereto;
  logic [255:0]                   w_mem_abscmd;
  logic [32*PARA_PROGBUF_SIZE-1:0] w_mem_progbuf;
  logic [32*LPARA_DATACOUNT-1:0]  w_mem_data;
  logic                           w_mem_halted;
  logic                           w_mem_going;
  logic                           w_mem_resuming;
  logic                           w_mem_exception;
  logic [LPARA_HART_IDX_W-1:0]    w_mem_hart_idx;
  logic [LPARA_HART_IDX_W-1:0]    w_mem_hart_idx_hi;
  logic [LPARA_DATACOUNT-1:0]     w_mem_data_we;
  logic [LPARA_MEM_WDATA_W-1:0]   w_mem_data_wdata;
  logic [LPARA_MEM_WSTRB_W-1:0]   w_mem_data_wstrb;
  // Internal signal declarations: SBA command and result
  logic                           w_sba_start;
  logic                           w_sba_wr;
  logic [2:0]                     w_sba_size;
  logic [PARA_AXI_ADDR_W-1:0]     w_sba_addr;
  logic [63:0]                    w_sba_wdata;
  logic [31:0]                    w_sba_timeout;
  logic                           w_sba_abort;
  logic                           w_sba_done;
  logic [63:0]                    w_sba_rdata;
  logic [2:0]                     w_sba_err;
  logic                           w_sba_busy;
  // Internal signal declarations: CSR fields
  logic [31:0]                    w_tie_version;
  logic [LPARA_CSR_TIE_W-1:0]     w_tie_csr;
  logic                           w_csr_lock_set;
  logic                           w_csr_raw_sberr;
  logic                           w_csr_raw_auerr;
  logic                           w_csr_raw_disc;
  logic                           w_csr_raw_conn;
  logic                           w_csr_en_sberr;
  logic                           w_csr_en_auerr;
  logic                           w_csr_en_disc;
  logic                           w_csr_en_conn;
  logic                           w_csr_inj_sberr;
  logic                           w_csr_inj_auerr;
  logic                           w_csr_inj_disc;
  logic                           w_csr_inj_conn;
  logic                           w_irq_we_conn;
  logic                           w_irq_we_disc;
  logic                           w_irq_we_auerr;
  logic                           w_irq_we_sberr;
  logic                           w_irq_sts_conn;
  logic                           w_irq_sts_disc;
  logic                           w_irq_sts_auerr;
  logic                           w_irq_sts_sberr;
  logic                           w_sts_dbg_en;
  logic                           w_sts_sw_lock;
  logic                           w_sts_dm_active;
  logic                           w_sts_auth_ok;
  logic                           w_sts_any_halt;
  logic                           w_sts_sba_busy;
  logic                           w_sts_gate_alarm;
  logic [15:0]                    w_auth_fail_cnt;

  // ---------------------------------------------------------------------------------------------
  // Configuration check (REQ-PARAM-001): no logic, elaboration stops on an illegal combination.
  // Simulation branch of SCP-03: $fatal is not allowed in the synthesizable code (P14), so the
  // check runs in simulation and in every elaboration without VLSIT_SYNTHESIS.
  // ---------------------------------------------------------------------------------------------
`ifndef VLSIT_SYNTHESIS
  generate
    if ((PARA_HART_NUM < 1) || (PARA_HART_NUM > 32) ||
        ((PARA_XLEN != 32) && (PARA_XLEN != 64)) ||
        (PARA_PROGBUF_SIZE < 1) || (PARA_PROGBUF_SIZE > 16) ||
        (PARA_ABS_MEM_EN > 1) || (PARA_SBA_EN > 1) || (PARA_SBA_AXPROT > 7) ||
        (PARA_AUTH_EN > 1) || (PARA_GATE_HARDEN > 1) || (PARA_HALT_GROUP_NUM > 31) ||
        (PARA_EXT_TRIGGER_NUM > 16) || (PARA_AXI_ADDR_W < 32) || (PARA_AXI_ADDR_W > 64) ||
        ((PARA_AXI_DATA_W != 32) && (PARA_AXI_DATA_W != 64)) ||
        (PARA_DMEM_ID_W < 1) || (PARA_DMEM_ID_W > 16) ||
        (PARA_SBA_ID_W < 1) || (PARA_SBA_ID_W > 16) ||
        (PARA_DMEM_WR_SPLIT > 1) || (PARA_DMEM_EVENT_DUAL > 1) || (PARA_IDCODE[0] == 1'b0) ||
        ((PARA_EXT_TRIGGER_NUM > 0) && (PARA_HALT_GROUP_NUM == 0)) ||
        (PARA_HARTID_BASE > 32'h000F_FFE0) ||
        (({1'b0, PARA_HARTID_BASE} + {1'b0, PARA_HART_NUM}) > 33'h0_0010_0000)) begin : gen_cfg_err
      $fatal(1, "m_rvdbg_top: illegal parameter configuration (REQ-PARAM-001)");
    end
  endgenerate
`endif

  // ---------------------------------------------------------------------------------------------
  // Resets (M06)
  // ---------------------------------------------------------------------------------------------
  m_rvdbg_rst_ctrl u_rst_ctrl (
    .i_clk_tck        (i_clk_tck),
    .i_clk_dm         (i_clk_dm),
    .i_rst_n_tck      (i_rst_n_tck),
    .i_rst_n_dm       (i_rst_n_dm),
    .i_dft_scan_mode  (i_dft_scan_mode),
    .o_rst_n_tck_sync (w_rst_n_tck),
    .o_rst_n_dmi_sync (w_rst_n_dmi),
    .o_rst_n_dm_sync  (w_rst_n_dm)
  );

  // ---------------------------------------------------------------------------------------------
  // DTM (M01) and DMI crossing (CDC-001, CDC-002)
  // ---------------------------------------------------------------------------------------------
  m_rvdbg_dtm #(
    .PARA_IDCODE (PARA_IDCODE)
  ) u_dtm (
    .i_clk_tck       (i_clk_tck),
    .i_rst_n_tck     (w_rst_n_tck),
    .i_rst_n_dmi     (w_rst_n_dmi),
    .i_jtag_tms      (i_jtag_tms),
    .i_jtag_tdi      (i_jtag_tdi),
    .o_jtag_tdo      (o_jtag_tdo),
    .o_jtag_tdo_oe   (o_jtag_tdo_oe),
    .o_dmi_req       (w_dmi_req),
    .o_dmi_req_data  (w_dmi_req_data_tck),
    .i_dmi_resp_data (w_dmi_resp_data_tck)
  );

  // Handshake tie-offs of both crossings: i_ack = 1 (the destination accepts at once) and an
  // unused 1-bit acknowledge data of 0.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (32'd2),
    .PARA_TIE_VALUE (32'd2)
  ) u_tie_cdc (
    .o_tie (w_tie_cdc)
  );

  // DMI request crossing CLK-TCK to CLK-DM (CDC-001).
  m_vlsit_ahs2_top #(
    .PARA_AHS2_DATA_W        (LPARA_DMI_REQ_W),
    .PARA_AHS2_ACK_DATA_W    (32'd1),
    .PARA_AHS2_SYNC_TYPE     (LPARA_CDC_SYNC_TYPE),
    .PARA_AHS2_DST_MODE      (32'd0),
    .PARA_AHS2_ACK_DATA_MODE (32'd0)
  ) u_dmi_req_cdc (
    .i_clk_src   (i_clk_tck),
    .i_rst_n_src (w_rst_n_dmi),
    .i_req       (w_dmi_req),
    .i_data      (w_dmi_req_data_tck),
    .o_ack_data  (w_req_ack_data_nc),
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_dst (w_rst_n_dm),
    .o_data      (w_dmi_req_data_dm),
    .i_ack       (w_tie_cdc[1]),
    .i_ack_data  (w_tie_cdc[0])
  );

  // DMI response crossing CLK-DM to CLK-TCK (CDC-002).
  m_vlsit_ahs2_top #(
    .PARA_AHS2_DATA_W        (LPARA_DMI_RESP_W),
    .PARA_AHS2_ACK_DATA_W    (32'd1),
    .PARA_AHS2_SYNC_TYPE     (LPARA_CDC_SYNC_TYPE),
    .PARA_AHS2_DST_MODE      (32'd0),
    .PARA_AHS2_ACK_DATA_MODE (32'd0)
  ) u_dmi_resp_cdc (
    .i_clk_src   (i_clk_dm),
    .i_rst_n_src (w_rst_n_dm),
    .i_req       (w_dmi_resp_req),
    .i_data      (w_dmi_resp_data_dm),
    .o_ack_data  (w_resp_ack_data_nc),
    .i_clk_dst   (i_clk_tck),
    .i_rst_n_dst (w_rst_n_dmi),
    .o_data      (w_dmi_resp_data_tck),
    .i_ack       (w_tie_cdc[1]),
    .i_ack_data  (w_tie_cdc[0])
  );

  // ---------------------------------------------------------------------------------------------
  // Security (M05)
  // ---------------------------------------------------------------------------------------------
  m_rvdbg_sec #(
    .PARA_HART_NUM        (PARA_HART_NUM),
    .PARA_EXT_TRIGGER_NUM (PARA_EXT_TRIGGER_NUM),
    .PARA_AUTH_EN         (PARA_AUTH_EN),
    .PARA_GATE_HARDEN     (PARA_GATE_HARDEN)
  ) u_sec (
    .i_clk_dm               (i_clk_dm),
    .i_rst_n_dm             (w_rst_n_dm),
    .i_ctrl_debug_en        (i_ctrl_debug_en),
    .i_auth_ok              (i_auth_ok),
    .i_auth_fail            (i_auth_fail),
    .i_dft_scan_mode        (i_dft_scan_mode),
    .i_sts_hart_in_rst      (i_sts_hart_in_rst),
    .i_sts_hart_unavailable (i_sts_hart_unavailable),
    .i_sts_ndmreset_pending (i_sts_ndmreset_pending),
    .i_ctrl_ext_trigger     (i_ctrl_ext_trigger),
    .o_int_rvdbg            (o_int_rvdbg),
    .o_sec_alarm            (o_sec_alarm),
    .o_sec_gate             (w_sec_gate),
    .o_sec_auth_dec         (w_sec_auth_dec),
    .o_sec_hart_in_rst      (w_sec_hart_in_rst),
    .o_sec_hart_unavail     (w_sec_hart_unavail),
    .o_sec_ndmrst_pending   (w_sec_ndmrst_pending),
    .o_sec_ext_trigger      (w_sec_ext_trigger),
    .i_sec_dmactive         (w_sec_dmactive),
    .i_sec_auth_ok          (w_sec_auth_ok),
    .i_sec_any_halt         (w_sec_any_halt),
    .i_sec_sba_busy         (w_sec_sba_busy),
    .i_sec_sberr_evt        (w_sec_sberr_evt),
    .i_lock_set             (w_csr_lock_set),
    .i_irq_raw_conn         (w_csr_raw_conn),
    .i_irq_raw_disc         (w_csr_raw_disc),
    .i_irq_raw_auerr        (w_csr_raw_auerr),
    .i_irq_raw_sberr        (w_csr_raw_sberr),
    .i_irq_en_conn          (w_csr_en_conn),
    .i_irq_en_disc          (w_csr_en_disc),
    .i_irq_en_auerr         (w_csr_en_auerr),
    .i_irq_en_sberr         (w_csr_en_sberr),
    .i_irq_inj_conn         (w_csr_inj_conn),
    .i_irq_inj_disc         (w_csr_inj_disc),
    .i_irq_inj_auerr        (w_csr_inj_auerr),
    .i_irq_inj_sberr        (w_csr_inj_sberr),
    .o_irq_we_conn          (w_irq_we_conn),
    .o_irq_we_disc          (w_irq_we_disc),
    .o_irq_we_auerr         (w_irq_we_auerr),
    .o_irq_we_sberr         (w_irq_we_sberr),
    .o_irq_sts_conn         (w_irq_sts_conn),
    .o_irq_sts_disc         (w_irq_sts_disc),
    .o_irq_sts_auerr        (w_irq_sts_auerr),
    .o_irq_sts_sberr        (w_irq_sts_sberr),
    .o_sts_dbg_en           (w_sts_dbg_en),
    .o_sts_sw_lock          (w_sts_sw_lock),
    .o_sts_dm_active        (w_sts_dm_active),
    .o_sts_auth_ok          (w_sts_auth_ok),
    .o_sts_any_halt         (w_sts_any_halt),
    .o_sts_sba_busy         (w_sts_sba_busy),
    .o_sts_gate_alarm       (w_sts_gate_alarm),
    .o_auth_fail_cnt        (w_auth_fail_cnt)
  );

  // ---------------------------------------------------------------------------------------------
  // DM control (M02)
  // ---------------------------------------------------------------------------------------------
  m_rvdbg_dm_ctrl #(
    .PARA_HART_NUM        (PARA_HART_NUM),
    .PARA_XLEN            (PARA_XLEN),
    .PARA_PROGBUF_SIZE    (PARA_PROGBUF_SIZE),
    .PARA_ABS_MEM_EN      (PARA_ABS_MEM_EN),
    .PARA_SBA_EN          (PARA_SBA_EN),
    .PARA_AUTH_EN         (PARA_AUTH_EN),
    .PARA_HALT_GROUP_NUM  (PARA_HALT_GROUP_NUM),
    .PARA_EXT_TRIGGER_NUM (PARA_EXT_TRIGGER_NUM),
    .PARA_AXI_ADDR_W      (PARA_AXI_ADDR_W),
    .PARA_AXI_DATA_W      (PARA_AXI_DATA_W),
    .PARA_DMEM_WR_SPLIT   (PARA_DMEM_WR_SPLIT)
  ) u_dm_ctrl (
    .i_clk_dm              (i_clk_dm),
    .i_rst_n_dm            (w_rst_n_dm),
    .i_dmi_req_data        (w_dmi_req_data_dm),
    .o_dmi_resp_req        (w_dmi_resp_req),
    .o_dmi_resp_data       (w_dmi_resp_data_dm),
    .o_ctrl_hart_debug_req (o_ctrl_hart_debug_req),
    .o_ctrl_hart_rst_req   (o_ctrl_hart_rst_req),
    .o_ctrl_ndmreset       (o_ctrl_ndmreset),
    .o_ctrl_ext_trigger    (o_ctrl_ext_trigger),
    .o_auth_wr_valid       (o_auth_wr_valid),
    .o_auth_wr_data        (o_auth_wr_data),
    .o_auth_rd_valid       (o_auth_rd_valid),
    .i_auth_rd_data        (i_auth_rd_data),
    .i_auth_busy           (i_auth_busy),
    .i_sec_auth_dec        (w_sec_auth_dec),
    .i_sec_gate            (w_sec_gate),
    .i_sec_hart_in_rst     (w_sec_hart_in_rst),
    .i_sec_hart_unavail    (w_sec_hart_unavail),
    .i_sec_ndmrst_pending  (w_sec_ndmrst_pending),
    .i_sec_ext_trigger     (w_sec_ext_trigger),
    .o_sec_dmactive        (w_sec_dmactive),
    .o_sec_auth_ok         (w_sec_auth_ok),
    .o_sec_any_halt        (w_sec_any_halt),
    .o_sec_sba_busy        (w_sec_sba_busy),
    .o_sec_sberr_evt       (w_sec_sberr_evt),
    .o_mem_flag_go         (w_mem_flag_go),
    .o_mem_flag_resume     (w_mem_flag_resume),
    .o_mem_whereto         (w_mem_whereto),
    .o_mem_abscmd          (w_mem_abscmd),
    .o_mem_progbuf         (w_mem_progbuf),
    .o_mem_data            (w_mem_data),
    .i_mem_halted          (w_mem_halted),
    .i_mem_going           (w_mem_going),
    .i_mem_resuming        (w_mem_resuming),
    .i_mem_exception       (w_mem_exception),
    .i_mem_hart_idx        (w_mem_hart_idx),
    .i_mem_hart_idx_hi     (w_mem_hart_idx_hi),
    .i_mem_data_we         (w_mem_data_we),
    .i_mem_data_wdata      (w_mem_data_wdata),
    .i_mem_data_wstrb      (w_mem_data_wstrb),
    .o_sba_start           (w_sba_start),
    .o_sba_wr              (w_sba_wr),
    .o_sba_size            (w_sba_size),
    .o_sba_addr            (w_sba_addr),
    .o_sba_wdata           (w_sba_wdata),
    .o_sba_timeout         (w_sba_timeout),
    .o_sba_abort           (w_sba_abort),
    .i_sba_done            (w_sba_done),
    .i_sba_rdata           (w_sba_rdata),
    .i_sba_err             (w_sba_err),
    .i_sba_busy            (w_sba_busy)
  );

  // ---------------------------------------------------------------------------------------------
  // Debug memory (M03)
  // ---------------------------------------------------------------------------------------------
  m_rvdbg_dm_mem #(
    .PARA_HART_NUM        (PARA_HART_NUM),
    .PARA_HARTID_BASE     (PARA_HARTID_BASE),
    .PARA_XLEN            (PARA_XLEN),
    .PARA_PROGBUF_SIZE    (PARA_PROGBUF_SIZE),
    .PARA_ABS_MEM_EN      (PARA_ABS_MEM_EN),
    .PARA_AXI_ADDR_W      (PARA_AXI_ADDR_W),
    .PARA_AXI_DATA_W      (PARA_AXI_DATA_W),
    .PARA_DMEM_ID_W       (PARA_DMEM_ID_W),
    .PARA_DMEM_WR_SPLIT   (PARA_DMEM_WR_SPLIT),
    .PARA_DMEM_EVENT_DUAL (PARA_DMEM_EVENT_DUAL)
  ) u_dm_mem (
    .i_clk_dm            (i_clk_dm),
    .i_rst_n_dm          (w_rst_n_dm),
    .i_axi_dmem_awid     (i_axi_dmem_awid),
    .i_axi_dmem_awaddr   (i_axi_dmem_awaddr),
    .i_axi_dmem_awlen    (i_axi_dmem_awlen),
    .i_axi_dmem_awsize   (i_axi_dmem_awsize),
    .i_axi_dmem_awburst  (i_axi_dmem_awburst),
    .i_axi_dmem_awlock   (i_axi_dmem_awlock),
    .i_axi_dmem_awcache  (i_axi_dmem_awcache),
    .i_axi_dmem_awprot   (i_axi_dmem_awprot),
    .i_axi_dmem_awqos    (i_axi_dmem_awqos),
    .i_axi_dmem_awregion (i_axi_dmem_awregion),
    .i_axi_dmem_awvalid  (i_axi_dmem_awvalid),
    .o_axi_dmem_awready  (o_axi_dmem_awready),
    .i_axi_dmem_wdata    (i_axi_dmem_wdata),
    .i_axi_dmem_wstrb    (i_axi_dmem_wstrb),
    .i_axi_dmem_wlast    (i_axi_dmem_wlast),
    .i_axi_dmem_wvalid   (i_axi_dmem_wvalid),
    .o_axi_dmem_wready   (o_axi_dmem_wready),
    .o_axi_dmem_bid      (o_axi_dmem_bid),
    .o_axi_dmem_bresp    (o_axi_dmem_bresp),
    .o_axi_dmem_bvalid   (o_axi_dmem_bvalid),
    .i_axi_dmem_bready   (i_axi_dmem_bready),
    .i_axi_dmem_arid     (i_axi_dmem_arid),
    .i_axi_dmem_araddr   (i_axi_dmem_araddr),
    .i_axi_dmem_arlen    (i_axi_dmem_arlen),
    .i_axi_dmem_arsize   (i_axi_dmem_arsize),
    .i_axi_dmem_arburst  (i_axi_dmem_arburst),
    .i_axi_dmem_arlock   (i_axi_dmem_arlock),
    .i_axi_dmem_arcache  (i_axi_dmem_arcache),
    .i_axi_dmem_arprot   (i_axi_dmem_arprot),
    .i_axi_dmem_arqos    (i_axi_dmem_arqos),
    .i_axi_dmem_arregion (i_axi_dmem_arregion),
    .i_axi_dmem_arvalid  (i_axi_dmem_arvalid),
    .o_axi_dmem_arready  (o_axi_dmem_arready),
    .o_axi_dmem_rid      (o_axi_dmem_rid),
    .o_axi_dmem_rdata    (o_axi_dmem_rdata),
    .o_axi_dmem_rresp    (o_axi_dmem_rresp),
    .o_axi_dmem_rlast    (o_axi_dmem_rlast),
    .o_axi_dmem_rvalid   (o_axi_dmem_rvalid),
    .i_axi_dmem_rready   (i_axi_dmem_rready),
    .i_mem_flag_go       (w_mem_flag_go),
    .i_mem_flag_resume   (w_mem_flag_resume),
    .i_mem_whereto       (w_mem_whereto),
    .i_mem_abscmd        (w_mem_abscmd),
    .i_mem_progbuf       (w_mem_progbuf),
    .i_mem_data          (w_mem_data),
    .o_mem_halted        (w_mem_halted),
    .o_mem_going         (w_mem_going),
    .o_mem_resuming      (w_mem_resuming),
    .o_mem_exception     (w_mem_exception),
    .o_mem_hart_idx      (w_mem_hart_idx),
    .o_mem_hart_idx_hi   (w_mem_hart_idx_hi),
    .o_mem_data_we       (w_mem_data_we),
    .o_mem_data_wdata    (w_mem_data_wdata),
    .o_mem_data_wstrb    (w_mem_data_wstrb)
  );

  // ---------------------------------------------------------------------------------------------
  // SBA manager (M04), built when PARA_SBA_EN = 1; otherwise the outputs are tied idle
  // ---------------------------------------------------------------------------------------------
  generate
    if (PARA_SBA_EN != 0) begin : gen_sba
      m_rvdbg_sba #(
        .PARA_SBA_AXPROT (PARA_SBA_AXPROT),
        .PARA_AXI_ADDR_W (PARA_AXI_ADDR_W),
        .PARA_AXI_DATA_W (PARA_AXI_DATA_W),
        .PARA_SBA_ID_W   (PARA_SBA_ID_W)
      ) u_sba (
        .i_clk_dm           (i_clk_dm),
        .i_rst_n_dm         (w_rst_n_dm),
        .o_axi_sba_awid     (o_axi_sba_awid),
        .o_axi_sba_awaddr   (o_axi_sba_awaddr),
        .o_axi_sba_awlen    (o_axi_sba_awlen),
        .o_axi_sba_awsize   (o_axi_sba_awsize),
        .o_axi_sba_awburst  (o_axi_sba_awburst),
        .o_axi_sba_awlock   (o_axi_sba_awlock),
        .o_axi_sba_awcache  (o_axi_sba_awcache),
        .o_axi_sba_awprot   (o_axi_sba_awprot),
        .o_axi_sba_awqos    (o_axi_sba_awqos),
        .o_axi_sba_awregion (o_axi_sba_awregion),
        .o_axi_sba_awvalid  (o_axi_sba_awvalid),
        .i_axi_sba_awready  (i_axi_sba_awready),
        .o_axi_sba_wdata    (o_axi_sba_wdata),
        .o_axi_sba_wstrb    (o_axi_sba_wstrb),
        .o_axi_sba_wlast    (o_axi_sba_wlast),
        .o_axi_sba_wvalid   (o_axi_sba_wvalid),
        .i_axi_sba_wready   (i_axi_sba_wready),
        .i_axi_sba_bid      (i_axi_sba_bid),
        .i_axi_sba_bresp    (i_axi_sba_bresp),
        .i_axi_sba_bvalid   (i_axi_sba_bvalid),
        .o_axi_sba_bready   (o_axi_sba_bready),
        .o_axi_sba_arid     (o_axi_sba_arid),
        .o_axi_sba_araddr   (o_axi_sba_araddr),
        .o_axi_sba_arlen    (o_axi_sba_arlen),
        .o_axi_sba_arsize   (o_axi_sba_arsize),
        .o_axi_sba_arburst  (o_axi_sba_arburst),
        .o_axi_sba_arlock   (o_axi_sba_arlock),
        .o_axi_sba_arcache  (o_axi_sba_arcache),
        .o_axi_sba_arprot   (o_axi_sba_arprot),
        .o_axi_sba_arqos    (o_axi_sba_arqos),
        .o_axi_sba_arregion (o_axi_sba_arregion),
        .o_axi_sba_arvalid  (o_axi_sba_arvalid),
        .i_axi_sba_arready  (i_axi_sba_arready),
        .i_axi_sba_rid      (i_axi_sba_rid),
        .i_axi_sba_rdata    (i_axi_sba_rdata),
        .i_axi_sba_rresp    (i_axi_sba_rresp),
        .i_axi_sba_rlast    (i_axi_sba_rlast),
        .i_axi_sba_rvalid   (i_axi_sba_rvalid),
        .o_axi_sba_rready   (o_axi_sba_rready),
        .i_sba_start        (w_sba_start),
        .i_sba_wr           (w_sba_wr),
        .i_sba_size         (w_sba_size),
        .i_sba_addr         (w_sba_addr),
        .i_sba_wdata        (w_sba_wdata),
        .i_sba_timeout      (w_sba_timeout),
        .i_sba_abort        (w_sba_abort),
        .o_sba_done         (w_sba_done),
        .o_sba_rdata        (w_sba_rdata),
        .o_sba_err          (w_sba_err),
        .o_sba_busy         (w_sba_busy)
      );
    end else begin : gen_no_sba
      logic w_tie_zero;

      // Idle level for the AXI4 manager outputs and the SBA result to u_dm_ctrl: one tie-low
      // cell fans out to every bit (m_vlsit_tie values are at most 32 bits wide).
      m_vlsit_tie #(
        .PARA_TIE_WIDTH (32'd1),
        .PARA_TIE_VALUE (32'd0)
      ) u_tie_sba (
        .o_tie (w_tie_zero)
      );

      // AW channel outputs idle.
      assign {o_axi_sba_awid, o_axi_sba_awaddr, o_axi_sba_awlen, o_axi_sba_awsize,
              o_axi_sba_awburst, o_axi_sba_awlock, o_axi_sba_awcache, o_axi_sba_awprot,
              o_axi_sba_awqos, o_axi_sba_awregion, o_axi_sba_awvalid} =
             {LPARA_SBA_AX_W{w_tie_zero}};
      // AR channel outputs idle.
      assign {o_axi_sba_arid, o_axi_sba_araddr, o_axi_sba_arlen, o_axi_sba_arsize,
              o_axi_sba_arburst, o_axi_sba_arlock, o_axi_sba_arcache, o_axi_sba_arprot,
              o_axi_sba_arqos, o_axi_sba_arregion, o_axi_sba_arvalid} =
             {LPARA_SBA_AX_W{w_tie_zero}};
      // W, B and R channel outputs idle.
      assign {o_axi_sba_wdata, o_axi_sba_wstrb, o_axi_sba_wlast, o_axi_sba_wvalid,
              o_axi_sba_bready, o_axi_sba_rready} =
             {(PARA_AXI_DATA_W + PARA_AXI_DATA_W / 8 + 32'd4){w_tie_zero}};
      // SBA result inputs of u_dm_ctrl idle: no done, no data, no error, not busy.
      assign {w_sba_done, w_sba_rdata, w_sba_err, w_sba_busy} = {LPARA_SBA_RES_W{w_tie_zero}};
    end
  endgenerate

  // ---------------------------------------------------------------------------------------------
  // CSR block (generated) with the version and control tie-offs (section 11.3)
  // ---------------------------------------------------------------------------------------------

  // Version register value (R-067): ver_major 0x0001, ver_minor 0x0000.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (32'd32),
    .PARA_TIE_VALUE (LPARA_VERSION)
  ) u_tie_version (
    .o_tie (w_tie_version)
  );

  // CSR control tie-offs: [6] i_protect_en = 0, [5] i_slverr_en = 1, [4] lock hardware clear = 0,
  // [3:0] hardware load data of the four irq_raw fields = 1.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (LPARA_CSR_TIE_W),
    .PARA_TIE_VALUE (LPARA_CSR_TIE)
  ) u_tie_csr_ctrl (
    .o_tie (w_tie_csr)
  );

  // APB CSR block in CLK-DM (PARA_ASYNCHRONOUS = 0: i_clk_reg is the APB clock).
  m_vlsit_csr_rvdbg #(
    .PARA_ASYNCHRONOUS (32'd0)
  ) u_csr (
    .i_clk_apb                      (i_clk_dm),
    .i_rst_n_apb                    (w_rst_n_dm),
    .i_clk_reg                      (i_clk_dm),
    .i_rst_n_reg                    (w_rst_n_dm),
    .i_apb_psel                     (i_apb_psel),
    .i_apb_penable                  (i_apb_penable),
    .i_apb_pwrite                   (i_apb_pwrite),
    .i_apb_paddr                    (i_apb_paddr),
    .i_apb_pwdata                   (i_apb_pwdata),
    .i_apb_pstrb                    (i_apb_pstrb),
    .i_apb_pprot                    (i_apb_pprot),
    .o_apb_pready                   (o_apb_pready),
    .o_apb_pslverr                  (o_apb_pslverr),
    .o_apb_prdata                   (o_apb_prdata),
    .i_protect_en                   (w_tie_csr[6]),
    .i_slverr_en                    (w_tie_csr[5]),
    .i_rvdbg_version_ver_major      (w_tie_version[31:16]),
    .i_rvdbg_version_ver_minor      (w_tie_version[15:0]),
    .i_rvdbg_sts_gate_alarm         (w_sts_gate_alarm),
    .i_rvdbg_sts_sba_busy           (w_sts_sba_busy),
    .i_rvdbg_sts_any_halt           (w_sts_any_halt),
    .i_rvdbg_sts_auth_ok            (w_sts_auth_ok),
    .i_rvdbg_sts_dm_active          (w_sts_dm_active),
    .i_rvdbg_sts_sw_lock            (w_sts_sw_lock),
    .i_rvdbg_sts_dbg_en             (w_sts_dbg_en),
    .o_rvdbg_lock_lock_set          (w_csr_lock_set),
    .i_hw_clr_rvdbg_lock_lock_set   (w_tie_csr[4]),
    .i_rvdbg_auth_cnt_fail_cnt      (w_auth_fail_cnt),
    .o_rvdbg_irq_raw_sberr          (w_csr_raw_sberr),
    .i_hw_wdata_rvdbg_irq_raw_sberr (w_tie_csr[0]),
    .i_hw_we_rvdbg_irq_raw_sberr    (w_irq_we_sberr),
    .o_rvdbg_irq_raw_auerr          (w_csr_raw_auerr),
    .i_hw_wdata_rvdbg_irq_raw_auerr (w_tie_csr[1]),
    .i_hw_we_rvdbg_irq_raw_auerr    (w_irq_we_auerr),
    .o_rvdbg_irq_raw_disc           (w_csr_raw_disc),
    .i_hw_wdata_rvdbg_irq_raw_disc  (w_tie_csr[2]),
    .i_hw_we_rvdbg_irq_raw_disc     (w_irq_we_disc),
    .o_rvdbg_irq_raw_conn           (w_csr_raw_conn),
    .i_hw_wdata_rvdbg_irq_raw_conn  (w_tie_csr[3]),
    .i_hw_we_rvdbg_irq_raw_conn     (w_irq_we_conn),
    .o_rvdbg_irq_en_sberr           (w_csr_en_sberr),
    .o_rvdbg_irq_en_auerr           (w_csr_en_auerr),
    .o_rvdbg_irq_en_disc            (w_csr_en_disc),
    .o_rvdbg_irq_en_conn            (w_csr_en_conn),
    .o_rvdbg_irq_inj_sberr          (w_csr_inj_sberr),
    .o_rvdbg_irq_inj_auerr          (w_csr_inj_auerr),
    .o_rvdbg_irq_inj_disc           (w_csr_inj_disc),
    .o_rvdbg_irq_inj_conn           (w_csr_inj_conn),
    .i_rvdbg_irq_sts_sberr          (w_irq_sts_sberr),
    .i_rvdbg_irq_sts_auerr          (w_irq_sts_auerr),
    .i_rvdbg_irq_sts_disc           (w_irq_sts_disc),
    .i_rvdbg_irq_sts_conn           (w_irq_sts_conn)
  );

endmodule
