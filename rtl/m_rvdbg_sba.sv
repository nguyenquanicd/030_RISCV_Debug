/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-13
 * Description  : System Bus Access manager of the RISC-V debug system (module spec M04): one AXI4
 *                single-beat read or write at a time for the SBA registers of u_dm_ctrl, byte
 *                lane alignment (DP-006), the custom1 timeout (DP-005) and the drain of a late
 *                response. o_sba_done, o_sba_rdata and o_sba_err are valid in the cycle of the
 *                R or B handshake, or of the timeout, so that sbdata0 loads one cycle after RVALID
 *                (WF-011). A response and a timeout in the same cycle: the response wins.
 *                DEC-031: the timeout zero flag is registered from the next-state value (DP-005).
 *                Unused inputs: BID, RID and RLAST are ignored by the specification (IF-003).
 */
`timescale 1ns/1ps

module m_rvdbg_sba #(
  // Parameter Description: AxPROT value of every SBA transaction.
  // Parameter values: 0 to 7; default is 1 (privileged, secure, data).
  // Parameter unit: none
  parameter logic [31:0] PARA_SBA_AXPROT = 32'd1,
  // Parameter Description: width of the AXI4 address.
  // Parameter values: 32 to 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_ADDR_W = 32'd64,
  // Parameter Description: width of the AXI4 data bus; a 64-bit access needs 64.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_DATA_W = 32'd64,
  // Parameter Description: width of the AXI4 ID of the SBA manager; ID 0 is always used.
  // Parameter values: 1 to 16; default is 1.
  // Parameter unit: bits
  parameter logic [31:0] PARA_SBA_ID_W = 32'd1,
  localparam logic [31:0] LPARA_STRB_W = PARA_AXI_DATA_W / 8,
  localparam logic [31:0] LPARA_OFS_W = (PARA_AXI_DATA_W == 64) ? 3 : 2,
  localparam logic [31:0] LPARA_RESP_SLVERR = 32'd2,
  localparam logic [31:0] LPARA_RESP_DECERR = 32'd3,
  localparam logic [31:0] LPARA_ERR_TIMEOUT = 32'd1,
  localparam logic [31:0] LPARA_ERR_DECERR = 32'd2,
  localparam logic [31:0] LPARA_ERR_SLVERR = 32'd7
) (
  // Clock and reset
  input  wire                        i_clk_dm,
  input  wire                        i_rst_n_dm,

  // AXI4 manager: write address channel
  output logic [PARA_SBA_ID_W-1:0]   o_axi_sba_awid,
  output logic [PARA_AXI_ADDR_W-1:0] o_axi_sba_awaddr,
  output logic [7:0]                 o_axi_sba_awlen,
  output logic [2:0]                 o_axi_sba_awsize,
  output logic [1:0]                 o_axi_sba_awburst,
  output logic                       o_axi_sba_awlock,
  output logic [3:0]                 o_axi_sba_awcache,
  output logic [2:0]                 o_axi_sba_awprot,
  output logic [3:0]                 o_axi_sba_awqos,
  output logic [3:0]                 o_axi_sba_awregion,
  output logic                       o_axi_sba_awvalid,
  input  wire                        i_axi_sba_awready,

  // AXI4 manager: write data channel
  output logic [PARA_AXI_DATA_W-1:0] o_axi_sba_wdata,
  output logic [LPARA_STRB_W-1:0]    o_axi_sba_wstrb,
  output logic                       o_axi_sba_wlast,
  output logic                       o_axi_sba_wvalid,
  input  wire                        i_axi_sba_wready,

  // AXI4 manager: write response channel
  input  wire  [PARA_SBA_ID_W-1:0]   i_axi_sba_bid,
  input  wire  [1:0]                 i_axi_sba_bresp,
  input  wire                        i_axi_sba_bvalid,
  output logic                       o_axi_sba_bready,

  // AXI4 manager: read address channel
  output logic [PARA_SBA_ID_W-1:0]   o_axi_sba_arid,
  output logic [PARA_AXI_ADDR_W-1:0] o_axi_sba_araddr,
  output logic [7:0]                 o_axi_sba_arlen,
  output logic [2:0]                 o_axi_sba_arsize,
  output logic [1:0]                 o_axi_sba_arburst,
  output logic                       o_axi_sba_arlock,
  output logic [3:0]                 o_axi_sba_arcache,
  output logic [2:0]                 o_axi_sba_arprot,
  output logic [3:0]                 o_axi_sba_arqos,
  output logic [3:0]                 o_axi_sba_arregion,
  output logic                       o_axi_sba_arvalid,
  input  wire                        i_axi_sba_arready,

  // AXI4 manager: read data channel
  input  wire  [PARA_SBA_ID_W-1:0]   i_axi_sba_rid,
  input  wire  [PARA_AXI_DATA_W-1:0] i_axi_sba_rdata,
  input  wire  [1:0]                 i_axi_sba_rresp,
  input  wire                        i_axi_sba_rlast,
  input  wire                        i_axi_sba_rvalid,
  output logic                       o_axi_sba_rready,

  // Command from u_dm_ctrl
  input  wire                        i_sba_start,
  input  wire                        i_sba_wr,
  input  wire  [2:0]                 i_sba_size,
  input  wire  [PARA_AXI_ADDR_W-1:0] i_sba_addr,
  input  wire  [63:0]                i_sba_wdata,
  input  wire  [31:0]                i_sba_timeout,
  input  wire                        i_sba_abort,

  // Result to u_dm_ctrl
  output logic                       o_sba_done,
  output logic [63:0]                o_sba_rdata,
  output logic [2:0]                 o_sba_err,
  output logic                       o_sba_busy
);

  // FSM sba states (TOP 10.1 FSM sba). Unused encodings recover to ENUM_ST_SBA_IDLE.
  typedef enum logic [2:0] {
    ENUM_ST_SBA_IDLE    = 3'd0,
    ENUM_ST_SBA_RD_ADDR = 3'd1,
    ENUM_ST_SBA_RD_DATA = 3'd2,
    ENUM_ST_SBA_WR_REQ  = 3'd3,
    ENUM_ST_SBA_WR_RESP = 3'd4,
    ENUM_ST_SBA_DRAIN   = 3'd5
  } sba_state_type_def;

  // Internal signal declarations
  sba_state_type_def           reg_fsm_sba_current_state;
  sba_state_type_def           w_fsm_sba_nxt_state;
  logic                        reg_wr;
  logic [PARA_AXI_ADDR_W-1:0]  reg_addr;
  logic [2:0]                  reg_size;
  logic [PARA_AXI_DATA_W-1:0]  reg_wdata;
  logic [LPARA_STRB_W-1:0]     reg_wstrb;
  logic                        reg_ar_done;
  logic                        reg_aw_done;
  logic                        reg_w_done;
  logic [31:0]                 reg_to_cnt;
  logic                        reg_to_zero;
  logic                        reg_to_en;
  logic                        w_in_txn;
  logic                        w_idle;
  logic                        w_drain;
  logic                        w_ar_hs;
  logic                        w_aw_hs;
  logic                        w_w_hs;
  logic                        w_r_hs;
  logic                        w_b_hs;
  logic                        w_resp_done;
  logic                        w_timeout;
  logic [LPARA_OFS_W-1:0]      w_ofs;
  logic [LPARA_STRB_W-1:0]     w_size_mask;
  logic [PARA_AXI_DATA_W-1:0]  w_rdata_shift;
  logic [63:0]                 w_rdata_mask;
  logic [1:0]                  w_resp;
  logic [2:0]                  w_resp_err;

  // Transaction phase: a transaction is in flight in the address, data, request and response
  // states; DRAIN keeps driving the outstanding handshakes of the interrupted transaction.
  assign w_in_txn = (reg_fsm_sba_current_state == ENUM_ST_SBA_RD_ADDR) |
                    (reg_fsm_sba_current_state == ENUM_ST_SBA_RD_DATA) |
                    (reg_fsm_sba_current_state == ENUM_ST_SBA_WR_REQ) |
                    (reg_fsm_sba_current_state == ENUM_ST_SBA_WR_RESP);
  // Drain phase.
  assign w_drain = (reg_fsm_sba_current_state == ENUM_ST_SBA_DRAIN);
  // Idle phase: IDLE and the two unused codes, which act as IDLE (BUG-038).
  assign w_idle = ~(w_in_txn | w_drain);

  // AXI handshakes of the five channels.
  assign w_ar_hs = o_axi_sba_arvalid & i_axi_sba_arready;
  assign w_aw_hs = o_axi_sba_awvalid & i_axi_sba_awready;
  assign w_w_hs = o_axi_sba_wvalid & i_axi_sba_wready;
  assign w_r_hs = o_axi_sba_rready & i_axi_sba_rvalid;
  assign w_b_hs = o_axi_sba_bready & i_axi_sba_bvalid;

  // Response of the transaction: an R or B handshake in RD_DATA or WR_RESP. RREADY is 1 in
  // RD_DATA and BREADY in WR_RESP, so the handshake is the valid alone there (DEC-031: keeps
  // the ready logic off the timeout and error path).
  assign w_resp_done = ((reg_fsm_sba_current_state == ENUM_ST_SBA_RD_DATA) & i_axi_sba_rvalid) |
                       ((reg_fsm_sba_current_state == ENUM_ST_SBA_WR_RESP) & i_axi_sba_bvalid);

  // Timeout (REQ-ERR-004, DP-005): the enabled counter has reached 0 in a transaction state and
  // no response completes in this cycle; the zero flag is registered from the next-state value.
  assign w_timeout = w_in_txn & reg_to_en & reg_to_zero & ~w_resp_done;

  // FSM sba next-state logic (TOP 10.1): start to RD_ADDR or WR_REQ; address phase to data or
  // response phase; response to IDLE; timeout or abort to DRAIN; DRAIN to IDLE at the last
  // outstanding R or B handshake.
  always_comb begin : p_com_fsm_sba
    w_fsm_sba_nxt_state = reg_fsm_sba_current_state;
    case (reg_fsm_sba_current_state)
      ENUM_ST_SBA_IDLE: begin
        if (i_sba_start && !i_sba_abort)
          w_fsm_sba_nxt_state = i_sba_wr ? ENUM_ST_SBA_WR_REQ : ENUM_ST_SBA_RD_ADDR;
      end
      ENUM_ST_SBA_RD_ADDR: begin
        if (w_timeout || i_sba_abort)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_DRAIN;
        else if (w_ar_hs)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_RD_DATA;
      end
      ENUM_ST_SBA_RD_DATA: begin
        if (w_r_hs)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_IDLE;
        else if (w_timeout || i_sba_abort)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_DRAIN;
      end
      ENUM_ST_SBA_WR_REQ: begin
        if (w_timeout || i_sba_abort)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_DRAIN;
        else if ((reg_aw_done || w_aw_hs) && (reg_w_done || w_w_hs))
          w_fsm_sba_nxt_state = ENUM_ST_SBA_WR_RESP;
      end
      ENUM_ST_SBA_WR_RESP: begin
        if (w_b_hs)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_IDLE;
        else if (w_timeout || i_sba_abort)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_DRAIN;
      end
      ENUM_ST_SBA_DRAIN: begin
        if (w_r_hs || w_b_hs)
          w_fsm_sba_nxt_state = ENUM_ST_SBA_IDLE;
      end
      // The unused codes act as IDLE, so a start in that cycle is not lost (BUG-038).
      default: begin
        w_fsm_sba_nxt_state = ENUM_ST_SBA_IDLE;
        if (i_sba_start && !i_sba_abort)
          w_fsm_sba_nxt_state = i_sba_wr ? ENUM_ST_SBA_WR_REQ : ENUM_ST_SBA_RD_ADDR;
      end
    endcase
  end

  // FSM sba current state: idle at RST-DM with every valid low.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_fsm_sba
    if (!i_rst_n_dm)
      reg_fsm_sba_current_state <= ENUM_ST_SBA_IDLE;
    else
      reg_fsm_sba_current_state <= w_fsm_sba_nxt_state;
  end

  // Write lane placement (DP-006): the byte offset inside the bus word and the strobe mask of the
  // access size; the data of an aligned access is shifted onto the lanes of its address.
  assign w_ofs = i_sba_addr[LPARA_OFS_W-1:0];

  // Strobe mask of the access size: 1, 2, 4 or 8 bytes.
  always_comb begin : p_com_size_mask
    w_size_mask = '0;
    case (i_sba_size)
      3'd0:    w_size_mask = LPARA_STRB_W'(8'h01);
      3'd1:    w_size_mask = LPARA_STRB_W'(8'h03);
      3'd2:    w_size_mask = LPARA_STRB_W'(8'h0F);
      default: w_size_mask = LPARA_STRB_W'(8'hFF);
    endcase
  end

  // Request registers: captured at the start pulse in IDLE and held for the whole transaction, so
  // the AXI request channels stay stable until their handshakes.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_req
    if (!i_rst_n_dm) begin
      reg_wr <= 1'b0;
      reg_addr <= '0;
      reg_size <= '0;
      reg_wdata <= '0;
      reg_wstrb <= '0;
    end else if (w_idle && i_sba_start && !i_sba_abort) begin
      reg_wr <= i_sba_wr;
      reg_addr <= i_sba_addr;
      reg_size <= i_sba_size;
      reg_wdata <= PARA_AXI_DATA_W'(i_sba_wdata) << {w_ofs, 3'd0};
      reg_wstrb <= w_size_mask << w_ofs;
    end
  end

  // Handshake-done flags: AR, AW and W done flags clear at the start and set at their handshake,
  // so a valid falls after its handshake and DRAIN completes only what is still outstanding.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_hs_done
    if (!i_rst_n_dm) begin
      reg_ar_done <= 1'b0;
      reg_aw_done <= 1'b0;
      reg_w_done <= 1'b0;
    end else if (w_idle) begin
      reg_ar_done <= 1'b0;
      reg_aw_done <= 1'b0;
      reg_w_done <= 1'b0;
    end else begin
      if (w_ar_hs)
        reg_ar_done <= 1'b1;
      if (w_aw_hs)
        reg_aw_done <= 1'b1;
      if (w_w_hs)
        reg_w_done <= 1'b1;
    end
  end

  // Timeout counter (DP-005, OP-020): loaded with custom1 at the start (0 disables it) and
  // decremented each cycle of the transaction until 0. reg_to_zero is 1 exactly when reg_to_cnt
  // is 0; it is computed from the next-state value so that the timeout does not wait for the
  // decrement carry chain.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_timeout
    if (!i_rst_n_dm) begin
      reg_to_cnt <= '0;
      reg_to_en <= 1'b0;
      reg_to_zero <= 1'b1;
    end else if (w_idle) begin
      reg_to_cnt <= i_sba_timeout;
      reg_to_en <= (i_sba_timeout != 32'd0);
      reg_to_zero <= (i_sba_timeout == 32'd0);
    end else if (w_in_txn && !reg_to_zero) begin
      reg_to_cnt <= reg_to_cnt - 32'd1;
      reg_to_zero <= (reg_to_cnt == 32'd1);
    end
  end

  // Read lane extraction (DP-006): the beat is shifted right by the byte offset of the address
  // and masked to the access size, right-aligned and zero-extended to 64 bits.
  assign w_rdata_shift = i_axi_sba_rdata >> {reg_addr[LPARA_OFS_W-1:0], 3'd0};

  // Read data mask by access size: 8, 16, 32 or 64 bits.
  always_comb begin : p_com_rdata_mask
    w_rdata_mask = 64'd0;
    case (reg_size)
      3'd0:    w_rdata_mask = {56'd0, 8'hFF};
      3'd1:    w_rdata_mask = {48'd0, 16'hFFFF};
      3'd2:    w_rdata_mask = {32'd0, 32'hFFFF_FFFF};
      default: w_rdata_mask = {64{1'b1}};
    endcase
  end

  // Response code of the completing channel: R in a read, B in a write.
  assign w_resp = reg_wr ? i_axi_sba_bresp : i_axi_sba_rresp;

  // Response error mapping (REQ-FUNC-022): OKAY and EXOKAY 0, SLVERR 7, DECERR 2.
  always_comb begin : p_com_resp_err
    w_resp_err = 3'd0;
    case (w_resp)
      LPARA_RESP_SLVERR[1:0]: w_resp_err = LPARA_ERR_SLVERR[2:0];
      LPARA_RESP_DECERR[1:0]: w_resp_err = LPARA_ERR_DECERR[2:0];
      default:                w_resp_err = 3'd0;
    endcase
  end

  // Result to u_dm_ctrl: done at the response or at the timeout of a transaction that is not
  // aborted; read data valid with a read response; error 1 on timeout, else the response code.
  assign o_sba_done = (w_resp_done | w_timeout) & ~i_sba_abort;
  assign o_sba_rdata = 64'(w_rdata_shift) & w_rdata_mask;
  assign o_sba_err = w_timeout ? LPARA_ERR_TIMEOUT[2:0] : w_resp_err;
  assign o_sba_busy = ~w_idle;

  // AXI request valids and response readies (IF-003): AR, AW and W are held until their
  // handshakes, also in DRAIN; R and B are accepted in the data or response phase and in DRAIN
  // once the request channels are done.
  assign o_axi_sba_arvalid = ((reg_fsm_sba_current_state == ENUM_ST_SBA_RD_ADDR) |
                              (w_drain & ~reg_wr)) & ~reg_ar_done;
  // AXI read address valid: RD_ADDR, or DRAIN of a read until AR is done.
  assign o_axi_sba_rready = (reg_fsm_sba_current_state == ENUM_ST_SBA_RD_DATA) |
                            (w_drain & ~reg_wr & reg_ar_done);
  // AXI read ready: RD_DATA, or DRAIN of a read after AR.
  assign o_axi_sba_awvalid = ((reg_fsm_sba_current_state == ENUM_ST_SBA_WR_REQ) |
                              (w_drain & reg_wr)) & ~reg_aw_done;
  // AXI write address valid: WR_REQ, or DRAIN of a write until AW is done.
  assign o_axi_sba_wvalid = ((reg_fsm_sba_current_state == ENUM_ST_SBA_WR_REQ) |
                             (w_drain & reg_wr)) & ~reg_w_done;
  // AXI write data valid: WR_REQ, or DRAIN of a write until W is done.
  assign o_axi_sba_bready = (reg_fsm_sba_current_state == ENUM_ST_SBA_WR_RESP) |
                            (w_drain & reg_wr & reg_aw_done & reg_w_done);

  // AXI request fields: single beat INCR, ID 0, size from sbaccess, AxCACHE 0 (device
  // non-bufferable), AxPROT from PARA_SBA_AXPROT, no lock, QoS or region.
  assign o_axi_sba_awid = '0;
  assign o_axi_sba_awaddr = reg_addr;
  assign o_axi_sba_awlen = 8'd0;
  assign o_axi_sba_awsize = reg_size;
  assign o_axi_sba_awburst = 2'b01;
  assign o_axi_sba_awlock = 1'b0;
  assign o_axi_sba_awcache = 4'd0;
  assign o_axi_sba_awprot = PARA_SBA_AXPROT[2:0];
  assign o_axi_sba_awqos = 4'd0;
  assign o_axi_sba_awregion = 4'd0;
  assign o_axi_sba_wdata = reg_wdata;
  assign o_axi_sba_wstrb = reg_wstrb;
  assign o_axi_sba_wlast = 1'b1;
  assign o_axi_sba_arid = '0;
  assign o_axi_sba_araddr = reg_addr;
  assign o_axi_sba_arlen = 8'd0;
  assign o_axi_sba_arsize = reg_size;
  assign o_axi_sba_arburst = 2'b01;
  assign o_axi_sba_arlock = 1'b0;
  assign o_axi_sba_arcache = 4'd0;
  assign o_axi_sba_arprot = PARA_SBA_AXPROT[2:0];
  assign o_axi_sba_arqos = 4'd0;
  assign o_axi_sba_arregion = 4'd0;

endmodule
