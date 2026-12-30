/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-13
 * Description  : JTAG Debug Transport Module of the RISC-V debug system (module spec M01): the
 *                IEEE 1149.1 TAP controller with a 5-bit IR, IDCODE and BYPASS, and the dtmcs
 *                and dmi data registers of REF-001 section 6.1. It launches one DMI request
 *                after each accepted dmi scan and stores the response for the next Capture-DR.
 *                Edges: the TAP state, the IR and DR shift stages capture and shift at the rising
 *                edge of TCK; the IR update, the DMI control (FSM dmi, dmistat, sequence bit,
 *                request and response registers) and TDO change at the falling edge of TCK, as
 *                REF-006 section 5.1.1 and TOP section 7.1 require (CLK-TCK uses both edges, TOP
 *                14.x "TCK falling-edge flops"; the negedge form is chosen, so no clock-inverter
 *                cell is needed). Busy: a dmi scan with op 1 or 2 while a request is outstanding
 *                sets the sticky dmistat = 3 at Update-DR (REQ-IF-006, DEC-023).
 *                DEC-040: PARA_DMI_ABITS sets the DMI address width; PARA_DMI_ERR_EN = 1 reports a
 *                response with op = 2 (a DMI network could not complete the access) as the sticky
 *                dmistat = 2, which dmireset clears only after a dmi scan has shown it.
 */
`timescale 1ns/1ps

module m_rvdbg_dtm #(
  // Parameter Description: JTAG IDCODE value: version, part number and JEP106 manufacturer
  // identity; bit 0 shall be 1; every SoC overrides the default (DEC-019).
  // Parameter values: any 32-bit value with bit 0 = 1; default is 0x0000_0001.
  // Parameter unit: none
  parameter logic [31:0] PARA_IDCODE = 32'h0000_0001,
  // Parameter Description: DMI address width, reported as dtmcs.abits (DEC-040).
  // Parameter values: 7 to 32; default is 7, the address width of one DM.
  // Parameter unit: bits
  parameter logic [31:0] PARA_DMI_ABITS = 32'd7,
  // Parameter Description: reports a failed DMI response (op = 2) as dmistat = 2 (DEC-040).
  // Parameter values: 0 off, 1 on; default is 0, because the DM of this IP never fails an access.
  // Parameter unit: none
  parameter logic [31:0] PARA_DMI_ERR_EN = 32'd0,
  localparam logic [31:0] LPARA_IR_W = 32'd5,
  localparam logic [31:0] LPARA_DMI_W = PARA_DMI_ABITS + 32'd34,
  localparam logic [31:0] LPARA_REQ_W = PARA_DMI_ABITS + 32'd35,
  localparam logic [31:0] LPARA_RESP_W = 32'd35,
  localparam logic [31:0] LPARA_DTM_VERSION = 32'd1,
  localparam logic [31:0] LPARA_DTM_IDLE = 32'd2,
  localparam logic [31:0] LPARA_IR_IDCODE = 32'h01,
  localparam logic [31:0] LPARA_IR_DTMCS = 32'h10,
  localparam logic [31:0] LPARA_IR_DMI = 32'h11,
  localparam logic [31:0] LPARA_DMI_OP_NOP = 32'd0,
  localparam logic [31:0] LPARA_DMI_OP_RD = 32'd1,
  localparam logic [31:0] LPARA_DMI_OP_WR = 32'd2,
  localparam logic [31:0] LPARA_DMI_OP_FAIL = 32'd2,
  localparam logic [31:0] LPARA_DMI_OP_BUSY = 32'd3
) (
  // JTAG clock and reset
  input  wire                     i_clk_tck,
  input  wire                     i_rst_n_tck,

  // DMI reset: the DM reset released in CLK-TCK; not asserted by TRST* (BUG-026)
  input  wire                     i_rst_n_dmi,

  // JTAG pins
  input  wire                     i_jtag_tms,
  input  wire                     i_jtag_tdi,
  output logic                    o_jtag_tdo,
  output logic                    o_jtag_tdo_oe,

  // DMI request to u_dmi_req_cdc
  output logic                    o_dmi_req,
  output logic [LPARA_REQ_W-1:0]  o_dmi_req_data,

  // DMI response from u_dmi_resp_cdc
  input  wire  [LPARA_RESP_W-1:0] i_dmi_resp_data
);

  // FSM tap states: the 16 states of IEEE 1149.1 Figure 5-1 (TOP 10.1 FSM tap) with the classic
  // 4-bit encoding; every encoding is a state, so no recovery state is needed (ENM-03).
  typedef enum logic [3:0] {
    ENUM_ST_EXIT2_DR         = 4'h0,
    ENUM_ST_EXIT1_DR         = 4'h1,
    ENUM_ST_SHIFT_DR         = 4'h2,
    ENUM_ST_PAUSE_DR         = 4'h3,
    ENUM_ST_SELECT_IR_SCAN   = 4'h4,
    ENUM_ST_UPDATE_DR        = 4'h5,
    ENUM_ST_CAPTURE_DR       = 4'h6,
    ENUM_ST_SELECT_DR_SCAN   = 4'h7,
    ENUM_ST_EXIT2_IR         = 4'h8,
    ENUM_ST_EXIT1_IR         = 4'h9,
    ENUM_ST_SHIFT_IR         = 4'hA,
    ENUM_ST_PAUSE_IR         = 4'hB,
    ENUM_ST_RUN_TEST_IDLE    = 4'hC,
    ENUM_ST_UPDATE_IR        = 4'hD,
    ENUM_ST_CAPTURE_IR       = 4'hE,
    ENUM_ST_TEST_LOGIC_RESET = 4'hF
  } tap_state_type_def;

  // FSM dmi states (TOP 10.1 FSM dmi). Unused encoding 2'b11 recovers to ENUM_ST_DMI_IDLE.
  typedef enum logic [1:0] {
    ENUM_ST_DMI_IDLE = 2'b00,
    ENUM_ST_DMI_WAIT = 2'b01,
    ENUM_ST_DMI_DROP = 2'b10
  } dmi_state_type_def;

  // Internal signal declarations
  tap_state_type_def        reg_fsm_tap_current_state;
  tap_state_type_def        w_fsm_tap_nxt_state;
  dmi_state_type_def        reg_fsm_dmi_current_state;
  dmi_state_type_def        w_fsm_dmi_nxt_state;
  logic [LPARA_IR_W-1:0]    reg_ir_shift;
  logic [LPARA_IR_W-1:0]    reg_ir;
  logic [31:0]              reg_idcode_shift;
  logic                     reg_bypass_shift;
  logic [31:0]              reg_dtmcs_shift;
  logic [LPARA_DMI_W-1:0]   reg_dmi_shift;
  logic [1:0]               reg_dmistat;
  logic                     reg_req_seq;
  logic [PARA_DMI_ABITS-1:0] reg_req_addr;
  logic [31:0]              reg_req_wdata;
  logic [1:0]               reg_req_op;
  logic                     reg_dmi_launch;
  logic [31:0]              reg_resp_data;
  logic                     reg_tdo;
  logic                     reg_tdo_oe;
  logic                     w_sel_idcode;
  logic                     w_sel_dtmcs;
  logic                     w_sel_dmi;
  logic                     w_upd_dmi;
  logic                     w_upd_dtmcs;
  logic                     w_op_start;
  logic                     w_resp_match;
  logic                     w_dmi_outstanding;
  logic                     w_launch;
  logic [1:0]               w_dmistat_nxt;
  logic [1:0]               w_capture_op;
  logic [31:0]              w_dtmcs_capture;
  logic                     w_tdo_nxt;
  logic                     w_dmi_fail;
  logic                     w_fail_hold;

  // Configuration check (DEC-040), simulation branch of SCP-03 as in m_rvdbg_top (DEC-029).
`ifndef VLSIT_SYNTHESIS
  generate
    if ((PARA_DMI_ABITS < 7) || (PARA_DMI_ABITS > 32) || (PARA_DMI_ERR_EN > 1)) begin : gen_cfg_err
      $fatal(1, "m_rvdbg_dtm: illegal parameter configuration (REQ-PARAM-001)");
    end
  endgenerate
`endif

  // Data register select: decode of the parallel IR; BYPASS is every code without a register.
  assign w_sel_idcode = (reg_ir == LPARA_IR_IDCODE[4:0]);
  assign w_sel_dtmcs = (reg_ir == LPARA_IR_DTMCS[4:0]);
  assign w_sel_dmi = (reg_ir == LPARA_IR_DMI[4:0]);

  // FSM tap next-state logic (REQ-IF-001): every transition uses TMS sampled at the rising edge;
  // five rising edges with TMS = 1 reach Test-Logic-Reset from any state.
  always_comb begin : p_com_fsm_tap
    w_fsm_tap_nxt_state = reg_fsm_tap_current_state;
    case (reg_fsm_tap_current_state)
      ENUM_ST_TEST_LOGIC_RESET:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_TEST_LOGIC_RESET : ENUM_ST_RUN_TEST_IDLE;
      ENUM_ST_RUN_TEST_IDLE:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_SELECT_DR_SCAN : ENUM_ST_RUN_TEST_IDLE;
      ENUM_ST_SELECT_DR_SCAN:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_SELECT_IR_SCAN : ENUM_ST_CAPTURE_DR;
      ENUM_ST_CAPTURE_DR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_EXIT1_DR : ENUM_ST_SHIFT_DR;
      ENUM_ST_SHIFT_DR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_EXIT1_DR : ENUM_ST_SHIFT_DR;
      ENUM_ST_EXIT1_DR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_UPDATE_DR : ENUM_ST_PAUSE_DR;
      ENUM_ST_PAUSE_DR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_EXIT2_DR : ENUM_ST_PAUSE_DR;
      ENUM_ST_EXIT2_DR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_UPDATE_DR : ENUM_ST_SHIFT_DR;
      ENUM_ST_UPDATE_DR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_SELECT_DR_SCAN : ENUM_ST_RUN_TEST_IDLE;
      ENUM_ST_SELECT_IR_SCAN:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_TEST_LOGIC_RESET : ENUM_ST_CAPTURE_IR;
      ENUM_ST_CAPTURE_IR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_EXIT1_IR : ENUM_ST_SHIFT_IR;
      ENUM_ST_SHIFT_IR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_EXIT1_IR : ENUM_ST_SHIFT_IR;
      ENUM_ST_EXIT1_IR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_UPDATE_IR : ENUM_ST_PAUSE_IR;
      ENUM_ST_PAUSE_IR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_EXIT2_IR : ENUM_ST_PAUSE_IR;
      ENUM_ST_EXIT2_IR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_UPDATE_IR : ENUM_ST_SHIFT_IR;
      ENUM_ST_UPDATE_IR:
        w_fsm_tap_nxt_state = i_jtag_tms ? ENUM_ST_SELECT_DR_SCAN : ENUM_ST_RUN_TEST_IDLE;
      default:
        w_fsm_tap_nxt_state = ENUM_ST_TEST_LOGIC_RESET;
    endcase
  end

  // FSM tap current state: RST-TCK puts the TAP in Test-Logic-Reset asynchronously (REQ-IF-002).
  always_ff @(posedge i_clk_tck, negedge i_rst_n_tck) begin : p_ff_fsm_tap
    if (!i_rst_n_tck)
      reg_fsm_tap_current_state <= ENUM_ST_TEST_LOGIC_RESET;
    else
      reg_fsm_tap_current_state <= w_fsm_tap_nxt_state;
  end

  // IR shift stage (REQ-IF-003): captures 00001 in Capture-IR and shifts in Shift-IR with TDI into
  // the most significant bit.
  always_ff @(posedge i_clk_tck, negedge i_rst_n_tck) begin : p_ff_ir_shift
    if (!i_rst_n_tck)
      reg_ir_shift <= LPARA_IR_IDCODE[4:0];
    else if (reg_fsm_tap_current_state == ENUM_ST_CAPTURE_IR)
      reg_ir_shift <= LPARA_IR_IDCODE[4:0];
    else if (reg_fsm_tap_current_state == ENUM_ST_SHIFT_IR)
      reg_ir_shift <= {i_jtag_tdi, reg_ir_shift[LPARA_IR_W-1:1]};
  end

  // Parallel IR (REQ-IF-003): IDCODE in Test-Logic-Reset, loaded from the shift stage at the
  // falling edge in Update-IR.
  always_ff @(negedge i_clk_tck, negedge i_rst_n_tck) begin : p_ff_ir
    if (!i_rst_n_tck)
      reg_ir <= LPARA_IR_IDCODE[4:0];
    else if (reg_fsm_tap_current_state == ENUM_ST_TEST_LOGIC_RESET)
      reg_ir <= LPARA_IR_IDCODE[4:0];
    else if (reg_fsm_tap_current_state == ENUM_ST_UPDATE_IR)
      reg_ir <= reg_ir_shift;
  end

  // IDCODE and BYPASS (MFN-02): IDCODE captures PARA_IDCODE, BYPASS captures 0; both shift with
  // TDI into the most significant bit when selected.
  always_ff @(posedge i_clk_tck, negedge i_rst_n_tck) begin : p_ff_idcode_bypass
    if (!i_rst_n_tck) begin
      reg_idcode_shift <= PARA_IDCODE;
      reg_bypass_shift <= 1'b0;
    end else begin
      if (w_sel_idcode && (reg_fsm_tap_current_state == ENUM_ST_CAPTURE_DR))
        reg_idcode_shift <= PARA_IDCODE;
      else if (w_sel_idcode && (reg_fsm_tap_current_state == ENUM_ST_SHIFT_DR))
        reg_idcode_shift <= {i_jtag_tdi, reg_idcode_shift[31:1]};
      if (reg_fsm_tap_current_state == ENUM_ST_CAPTURE_DR)
        reg_bypass_shift <= 1'b0;
      else if (reg_fsm_tap_current_state == ENUM_ST_SHIFT_DR)
        reg_bypass_shift <= i_jtag_tdi;
    end
  end

  // dtmcs capture value (MFN-03, REQ-IF-005): errinfo [20:18] = 0, idle [14:12] = 2,
  // dmistat [11:10], abits [9:4], version [3:0] = 1; write-only and reserved bits read 0.
  assign w_dtmcs_capture = {11'd0, 3'd0, 1'b0, 1'b0, 1'b0, LPARA_DTM_IDLE[2:0], reg_dmistat,
                            PARA_DMI_ABITS[5:0], LPARA_DTM_VERSION[3:0]};

  // dtmcs shift register (MFN-03): captures the constant fields and dmistat, shifts when selected.
  always_ff @(posedge i_clk_tck, negedge i_rst_n_tck) begin : p_ff_dtmcs_shift
    if (!i_rst_n_tck)
      reg_dtmcs_shift <= '0;
    else if (w_sel_dtmcs && (reg_fsm_tap_current_state == ENUM_ST_CAPTURE_DR))
      reg_dtmcs_shift <= w_dtmcs_capture;
    else if (w_sel_dtmcs && (reg_fsm_tap_current_state == ENUM_ST_SHIFT_DR))
      reg_dtmcs_shift <= {i_jtag_tdi, reg_dtmcs_shift[31:1]};
  end

  // Captured dmi op (REQ-IF-006): the sticky dmistat when it is non-zero, otherwise 3 while a
  // request is outstanding, otherwise 0; op 2 only with PARA_DMI_ERR_EN = 1 (DEC-006, DEC-040).
  // The unused state code counts as idle (BUG-038).
  assign w_dmi_outstanding = (reg_fsm_dmi_current_state == ENUM_ST_DMI_WAIT) |
                             (reg_fsm_dmi_current_state == ENUM_ST_DMI_DROP);

  // Captured op selection: sticky status first, then busy, then success.
  always_comb begin : p_com_capture_op
    w_capture_op = LPARA_DMI_OP_NOP[1:0];
    if (reg_dmistat != LPARA_DMI_OP_NOP[1:0])
      w_capture_op = reg_dmistat;
    else if (w_dmi_outstanding)
      w_capture_op = LPARA_DMI_OP_BUSY[1:0];
  end

  // dmi shift register (MFN-05): captures {address of the last request, data of the last
  // response, op}, shifts when selected.
  always_ff @(posedge i_clk_tck, negedge i_rst_n_tck) begin : p_ff_dmi_shift
    if (!i_rst_n_tck)
      reg_dmi_shift <= '0;
    else if (w_sel_dmi && (reg_fsm_tap_current_state == ENUM_ST_CAPTURE_DR))
      reg_dmi_shift <= {reg_req_addr, reg_resp_data, w_capture_op};
    else if (w_sel_dmi && (reg_fsm_tap_current_state == ENUM_ST_SHIFT_DR))
      reg_dmi_shift <= {i_jtag_tdi, reg_dmi_shift[LPARA_DMI_W-1:1]};
  end

  // Update-DR strobes: the falling edge in Update-DR applies the scanned dtmcs or dmi value.
  assign w_upd_dmi = w_sel_dmi & (reg_fsm_tap_current_state == ENUM_ST_UPDATE_DR);
  assign w_upd_dtmcs = w_sel_dtmcs & (reg_fsm_tap_current_state == ENUM_ST_UPDATE_DR);

  // A dmi scan starts an operation when its op is read or write; nop and reserved op 3 start
  // nothing (IF-001 table).
  assign w_op_start = w_upd_dmi & ((reg_dmi_shift[1:0] == LPARA_DMI_OP_RD[1:0]) |
                                   (reg_dmi_shift[1:0] == LPARA_DMI_OP_WR[1:0]));

  // Response recognition (DEC-005): the response word is new when its sequence bit equals the
  // sequence bit of the outstanding request.
  assign w_resp_match = (i_dmi_resp_data[LPARA_RESP_W-1] == reg_req_seq);

  // Launch condition (MFN-04): op 1 or 2, no sticky status and no request outstanding.
  assign w_launch = w_op_start & (reg_dmistat == LPARA_DMI_OP_NOP[1:0]) & ~w_dmi_outstanding;

  // FSM dmi next-state logic (TOP 10.1 FSM dmi): launch to WAIT; matching response to IDLE;
  // dtmhardreset while waiting to DROP, with priority over a response in the same edge; the
  // response of a dropped request returns to IDLE and is discarded.
  always_comb begin : p_com_fsm_dmi
    w_fsm_dmi_nxt_state = reg_fsm_dmi_current_state;
    case (reg_fsm_dmi_current_state)
      ENUM_ST_DMI_IDLE: begin
        if (w_launch)
          w_fsm_dmi_nxt_state = ENUM_ST_DMI_WAIT;
      end
      ENUM_ST_DMI_WAIT: begin
        if (w_upd_dtmcs && reg_dtmcs_shift[17])
          w_fsm_dmi_nxt_state = ENUM_ST_DMI_DROP;
        else if (w_resp_match)
          w_fsm_dmi_nxt_state = ENUM_ST_DMI_IDLE;
      end
      ENUM_ST_DMI_DROP: begin
        if (w_resp_match)
          w_fsm_dmi_nxt_state = ENUM_ST_DMI_IDLE;
      end
      // The unused code acts as IDLE, so a launch in that cycle is not lost (BUG-038).
      default:
        w_fsm_dmi_nxt_state = w_launch ? ENUM_ST_DMI_WAIT : ENUM_ST_DMI_IDLE;
    endcase
  end

  // FSM dmi current state: falling-edge register, idle at the DMI reset (DM reset only, so a
  // TRST-only reset keeps it in step with the DM side of the crossings, BUG-026).
  always_ff @(negedge i_clk_tck, negedge i_rst_n_dmi) begin : p_ff_fsm_dmi
    if (!i_rst_n_dmi)
      reg_fsm_dmi_current_state <= ENUM_ST_DMI_IDLE;
    else
      reg_fsm_dmi_current_state <= w_fsm_dmi_nxt_state;
  end

  // Failed response (DEC-040). w_dmi_fail: the matching response in WAIT carries op 2 and no
  // dtmhardreset drops it. w_fail_hold: dmistat = 2 was not captured by a dmi scan yet.
  // Without the hold, a dmireset sent for an earlier busy would clear a failure that arrived in
  // the meantime, and the debugger would take the failed access as good. A dtmcs capture does not
  // count: OpenOCD discards what it reads in the dtmcs scan that writes dmireset.
  generate
    if (PARA_DMI_ERR_EN != 0) begin : gen_dmi_err
      logic reg_fail_seen;

      // Response check: op field of the matching response.
      assign w_dmi_fail = (reg_fsm_dmi_current_state == ENUM_ST_DMI_WAIT) & w_resp_match &
                          (i_dmi_resp_data[1:0] == LPARA_DMI_OP_FAIL[1:0]) &
                          ~(w_upd_dtmcs & reg_dtmcs_shift[17]);
      assign w_fail_hold = (reg_dmistat == LPARA_DMI_OP_FAIL[1:0]) & ~reg_fail_seen;

      // Failure seen: set in Capture-DR of a dmi scan that shows op 2, cleared by a new failure.
      // The capture edge is half a cycle later, so a failure of this same edge is shown as well.
      always_ff @(negedge i_clk_tck, negedge i_rst_n_dmi) begin : p_ff_fail_seen
        if (!i_rst_n_dmi)
          reg_fail_seen <= 1'b0;
        else if ((reg_fsm_tap_current_state == ENUM_ST_CAPTURE_DR) && w_sel_dmi)
          reg_fail_seen <= (w_dmistat_nxt == LPARA_DMI_OP_FAIL[1:0]);
        else if (w_dmi_fail)
          reg_fail_seen <= 1'b0;
      end
    end else begin : gen_no_dmi_err
      // No failure source: both controls idle.
      m_vlsit_tie #(
        .PARA_TIE_WIDTH (32'd2),
        .PARA_TIE_VALUE (32'd0)
      ) u_tie_dmi_err (
        .o_tie ({w_dmi_fail, w_fail_hold})
      );
    end
  endgenerate

  // Sticky dmistat (REQ-IF-005, REQ-IF-006, DEC-023, DEC-040): a failed response sets 2, also in
  // the edge of a dmireset and over a busy status; dtmhardreset clears it, dmireset clears it
  // unless it is a failure that was not captured; an op 1 or 2 scanned while a request is
  // outstanding sets 3. The dtmcs and dmi registers are never updated in the same edge.
  always_comb begin : p_com_dmistat
    w_dmistat_nxt = reg_dmistat;
    if (w_dmi_fail)
      w_dmistat_nxt = LPARA_DMI_OP_FAIL[1:0];
    else if (w_upd_dtmcs && (reg_dtmcs_shift[17] || (reg_dtmcs_shift[16] && !w_fail_hold)))
      w_dmistat_nxt = LPARA_DMI_OP_NOP[1:0];
    else if (w_op_start && (reg_dmistat == LPARA_DMI_OP_NOP[1:0]) && w_dmi_outstanding)
      w_dmistat_nxt = LPARA_DMI_OP_BUSY[1:0];
  end

  // DMI control registers (MFN-04, MFN-05), falling edge: dmistat; the request payload and its
  // toggled sequence bit at each launch; the one-cycle launch flag; the response data stored when
  // the matching response arrives in WAIT (a dropped response is not stored). dtmhardreset clears
  // the payload and response copies and keeps the sequence bit, which DROP still compares
  // (BUG-035). Reset by the DMI reset, not by TRST* (BUG-026).
  always_ff @(negedge i_clk_tck, negedge i_rst_n_dmi) begin : p_ff_dmi_ctrl
    if (!i_rst_n_dmi) begin
      reg_dmistat <= LPARA_DMI_OP_NOP[1:0];
      reg_req_seq <= 1'b0;
      reg_req_addr <= '0;
      reg_req_wdata <= '0;
      reg_req_op <= LPARA_DMI_OP_NOP[1:0];
      reg_dmi_launch <= 1'b0;
      reg_resp_data <= '0;
    end else begin
      reg_dmistat <= w_dmistat_nxt;
      reg_dmi_launch <= w_launch;
      if (w_launch) begin
        reg_req_seq <= ~reg_req_seq;
        reg_req_addr <= reg_dmi_shift[LPARA_DMI_W-1:34];
        reg_req_wdata <= reg_dmi_shift[33:2];
        reg_req_op <= reg_dmi_shift[1:0];
      end else if (w_upd_dtmcs && reg_dtmcs_shift[17]) begin
        reg_req_addr <= '0;
        reg_req_wdata <= '0;
        reg_req_op <= LPARA_DMI_OP_NOP[1:0];
      end
      if (w_upd_dtmcs && reg_dtmcs_shift[17])
        reg_resp_data <= '0;
      else if ((reg_fsm_dmi_current_state == ENUM_ST_DMI_WAIT) && w_resp_match)
        reg_resp_data <= i_dmi_resp_data[33:2];
    end
  end

  // TDO source: LSB of the IR shift stage in Shift-IR, else LSB of the selected data register,
  // else BYPASS. Priority casez: Shift-IR first; the three register selects are one-hot.
  always_comb begin : p_com_tdo
    w_tdo_nxt = reg_bypass_shift;
    casez ({(reg_fsm_tap_current_state == ENUM_ST_SHIFT_IR), w_sel_idcode, w_sel_dtmcs, w_sel_dmi})
      4'b1???: w_tdo_nxt = reg_ir_shift[0];
      4'b01??: w_tdo_nxt = reg_idcode_shift[0];
      4'b001?: w_tdo_nxt = reg_dtmcs_shift[0];
      4'b0001: w_tdo_nxt = reg_dmi_shift[0];
      default: w_tdo_nxt = reg_bypass_shift;
    endcase
  end

  // TDO output flops (REQ-IF-001): TDO and its enable change only at the falling edge; the
  // enable is 1 only in Shift-IR and Shift-DR, and TDO is 0 while disabled.
  always_ff @(negedge i_clk_tck, negedge i_rst_n_tck) begin : p_ff_tdo
    if (!i_rst_n_tck) begin
      reg_tdo <= 1'b0;
      reg_tdo_oe <= 1'b0;
    end else begin
      reg_tdo_oe <= (reg_fsm_tap_current_state == ENUM_ST_SHIFT_IR) |
                    (reg_fsm_tap_current_state == ENUM_ST_SHIFT_DR);
      reg_tdo <= w_tdo_nxt & ((reg_fsm_tap_current_state == ENUM_ST_SHIFT_IR) |
                              (reg_fsm_tap_current_state == ENUM_ST_SHIFT_DR));
    end
  end

  // Output mapping: TDO, and the DMI request {sequence, address, data, op} with its launch flag.
  assign o_jtag_tdo = reg_tdo;
  assign o_jtag_tdo_oe = reg_tdo_oe;
  assign o_dmi_req = reg_dmi_launch;
  assign o_dmi_req_data = {reg_req_seq, reg_req_addr, reg_req_wdata, reg_req_op};

endmodule
