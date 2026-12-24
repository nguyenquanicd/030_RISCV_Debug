/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-14
 * Description  : Debug Module control of the RISC-V debug system (module spec M02): the DMI
 *                register profile of TOP 10.2, hart selection, halt, resume and reset control,
 *                halt and resume groups with external triggers, the abstract command engine with
 *                the debug-memory images, the custom0 timeout, the authentication port and the
 *                SBA register front end.
 *                DMI: a request word is new when its sequence bit differs from the last one seen;
 *                it executes in that cycle and its response {seq, data, op 0} is registered with a
 *                one-cycle launch pulse (TOP 10.3 DMI timing).
 *                Access gate: w_auth = gate AND authenticated; without it only dmstatus,
 *                dmcontrol.dmactive and authdata respond (REQ-SEC-001, REF-001 section 3.12).
 *                Abstract words (DEC-028): s0 and s1 are free scratch registers inside a command
 *                because the ROM keeps their copies in dscratch1 and dscratch0 and restores them;
 *                a command restores a scratch register from its copy before it ends.
 *                Hart events: HALTED and RESUMING use i_mem_hart_idx, GOING and EXCEPTION use
 *                i_mem_hart_idx_hi (DEC-026). Data-word writes follow PARA_DMEM_WR_SPLIT (DEC-025).
 *                Timing choices: the command timeout fires when the counter loaded with custom0
 *                reaches 1, so busy lasts exactly custom0 cycles (WF-015); the group halt is
 *                pipelined once (DP-008), halt request and trigger pulse 2 cycles after the
 *                HALTED event (WF-018); summaries are registered (DEC-017). DEC-031: the
 *                halt and resume group fire vectors are the pipeline registers of DP-008 and
 *                the sbaddress auto-increment is a prefix incrementer (DP-007), for the 20-level
 *                CLK-DM target. DEC-039: the Access Memory post-increment has the same prefix
 *                structure (DP-014).
 *                BUG-019: a command write while cmderr != 0 is ignored (REF-001 3.14.7).
 *                BUG-021: a hart reset clears the RESUME flag of that hart.
 *                BUG-020: no debug request while dmactive = 0; the pending halt on reset is
 *                cleared and not armed then. BUG-022: hgselect reads 0 without external
 *                triggers. BUG-023: o_auth_wr_data carries the authdata word only with the strobe.
 *                Kept by RST-SOFT-DM (dmactive = 0): dmactive, custom0, custom1, halted,
 *                havereset and resethaltreq (section 7.3).
 *                Groups: an external trigger has a halt group only; dmcs2 writes of a resume group
 *                for a trigger, or of a group number above PARA_HALT_GROUP_NUM, are ignored.
 */
`timescale 1ns/1ps

module m_rvdbg_dm_ctrl #(
  // Parameter Description: number of harts served by this DM.
  // Parameter values: 1 to 32; default is 4.
  // Parameter unit: harts
  parameter logic [31:0] PARA_HART_NUM = 32'd4,
  // Parameter Description: hart register width; sets aarsize 3 support and the data words.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_XLEN = 32'd64,
  // Parameter Description: number of program buffer words.
  // Parameter values: 1 to 16; default is 2.
  // Parameter unit: words
  parameter logic [31:0] PARA_PROGBUF_SIZE = 32'd2,
  // Parameter Description: Access Memory command support.
  // Parameter values: 0 off, 1 on; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ABS_MEM_EN = 32'd0,
  // Parameter Description: System Bus Access front end; sbcs and the SBA registers read 0 when 0.
  // Parameter values: 0 off, 1 on; default is 1.
  // Parameter unit: none
  parameter logic [31:0] PARA_SBA_EN = 32'd1,
  // Parameter Description: authentication port; when 0 authenticated follows the gate.
  // Parameter values: 0 off, 1 on; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_AUTH_EN = 32'd0,
  // Parameter Description: number of halt and resume groups (group 0 is no group).
  // Parameter values: 0 to 31; default is 4.
  // Parameter unit: groups
  parameter logic [31:0] PARA_HALT_GROUP_NUM = 32'd4,
  // Parameter Description: number of external trigger inputs and outputs.
  // Parameter values: 0 to 16; default is 2.
  // Parameter unit: triggers
  parameter logic [31:0] PARA_EXT_TRIGGER_NUM = 32'd2,
  // Parameter Description: width of the AXI4 address; sets sbaddress and sbasize.
  // Parameter values: 32 to 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_ADDR_W = 32'd64,
  // Parameter Description: width of the AXI4 data bus; sets sbaccess64.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_DATA_W = 32'd64,
  // Parameter Description: data-word write port of u_dm_mem (DEC-025): 0 one slice per word,
  // 1 one 32-bit lane per cycle.
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_DMEM_WR_SPLIT = 32'd0,
  localparam logic [31:0] LPARA_DATACOUNT = (PARA_XLEN / 32) * (1 + PARA_ABS_MEM_EN),
  localparam logic [31:0] LPARA_EXT_TRIGGER_W = (PARA_EXT_TRIGGER_NUM > 0) ? PARA_EXT_TRIGGER_NUM :
                                                32'd1,
  localparam logic [31:0] LPARA_MEM_WDATA_W = (PARA_DMEM_WR_SPLIT != 0) ? 32 : 32 * LPARA_DATACOUNT,
  localparam logic [31:0] LPARA_MEM_WSTRB_W = LPARA_MEM_WDATA_W / 8,
  localparam logic [31:0] LPARA_HART_IDX_W = 32'd5,
  localparam logic [31:0] LPARA_EBREAK = 32'h0010_0073,
  localparam logic [31:0] LPARA_JAL_0X320 = 32'h0200_006F,
  localparam logic [31:0] LPARA_JAL_0X340 = 32'h0400_006F,
  localparam logic [31:0] LPARA_JAL_W1_PB = 32'h01C0_006F,
  localparam logic [31:0] LPARA_JAL_W3_PB = 32'h0140_006F,
  localparam logic [31:0] LPARA_TIMEOUT_RST = 32'hFFFF_FFFF,
  localparam logic [31:0] LPARA_DM_VERSION = 32'd3,
  localparam logic [31:0] LPARA_DATA_ADDR = 32'h3C0,
  localparam logic [31:0] LPARA_A_DATA0 = 32'h04,
  localparam logic [31:0] LPARA_A_DMCONTROL = 32'h10,
  localparam logic [31:0] LPARA_A_DMSTATUS = 32'h11,
  localparam logic [31:0] LPARA_A_HARTINFO = 32'h12,
  localparam logic [31:0] LPARA_A_HAWINDOW = 32'h15,
  localparam logic [31:0] LPARA_A_ABSTRACTCS = 32'h16,
  localparam logic [31:0] LPARA_A_CMD = 32'h17,
  localparam logic [31:0] LPARA_A_ABSTRACTAUTO = 32'h18,
  localparam logic [31:0] LPARA_A_PROGBUF0 = 32'h20,
  localparam logic [31:0] LPARA_A_AUTHDATA = 32'h30,
  localparam logic [31:0] LPARA_A_DMCS2 = 32'h32,
  localparam logic [31:0] LPARA_A_SBCS = 32'h38,
  localparam logic [31:0] LPARA_A_SBADDRESS0 = 32'h39,
  localparam logic [31:0] LPARA_A_SBADDRESS1 = 32'h3A,
  localparam logic [31:0] LPARA_A_SBDATA0 = 32'h3C,
  localparam logic [31:0] LPARA_A_SBDATA1 = 32'h3D,
  localparam logic [31:0] LPARA_A_HALTSUM0 = 32'h40,
  localparam logic [31:0] LPARA_A_CUSTOM0 = 32'h70,
  localparam logic [31:0] LPARA_A_CUSTOM1 = 32'h71,
  localparam logic [31:0] LPARA_CMDERR_BUSY = 32'd1,
  localparam logic [31:0] LPARA_CMDERR_UNSUP = 32'd2,
  localparam logic [31:0] LPARA_CMDERR_EXC = 32'd3,
  localparam logic [31:0] LPARA_CMDERR_HALT = 32'd4,
  localparam logic [31:0] LPARA_SBERR_ALIGN = 32'd3,
  localparam logic [31:0] LPARA_SBERR_SIZE = 32'd4
) (
  // Clock and reset
  input  wire                             i_clk_dm,
  input  wire                             i_rst_n_dm,

  // DMI request and response (u_dmi_req_cdc, u_dmi_resp_cdc)
  input  wire  [41:0]                     i_dmi_req_data,
  output logic                            o_dmi_resp_req,
  output logic [34:0]                     o_dmi_resp_data,

  // Hart and system control
  output logic [PARA_HART_NUM-1:0]        o_ctrl_hart_debug_req,
  output logic [PARA_HART_NUM-1:0]        o_ctrl_hart_rst_req,
  output logic                            o_ctrl_ndmreset,
  output logic [LPARA_EXT_TRIGGER_W-1:0]  o_ctrl_ext_trigger,

  // Authentication port
  output logic                            o_auth_wr_valid,
  output logic [31:0]                     o_auth_wr_data,
  output logic                            o_auth_rd_valid,
  input  wire  [31:0]                     i_auth_rd_data,
  input  wire                             i_auth_busy,
  input  wire                             i_sec_auth_dec,

  // Security and status with u_sec
  input  wire                             i_sec_gate,
  input  wire  [PARA_HART_NUM-1:0]        i_sec_hart_in_rst,
  input  wire  [PARA_HART_NUM-1:0]        i_sec_hart_unavail,
  input  wire                             i_sec_ndmrst_pending,
  input  wire  [LPARA_EXT_TRIGGER_W-1:0]  i_sec_ext_trigger,
  output logic                            o_sec_dmactive,
  output logic                            o_sec_auth_ok,
  output logic                            o_sec_any_halt,
  output logic                            o_sec_sba_busy,
  output logic                            o_sec_sberr_evt,

  // Debug memory images to u_dm_mem
  output logic [PARA_HART_NUM-1:0]        o_mem_flag_go,
  output logic [PARA_HART_NUM-1:0]        o_mem_flag_resume,
  output logic [31:0]                     o_mem_whereto,
  output logic [255:0]                    o_mem_abscmd,
  output logic [32*PARA_PROGBUF_SIZE-1:0] o_mem_progbuf,
  output logic [32*LPARA_DATACOUNT-1:0]   o_mem_data,

  // Hart events and data writes from u_dm_mem
  input  wire                             i_mem_halted,
  input  wire                             i_mem_going,
  input  wire                             i_mem_resuming,
  input  wire                             i_mem_exception,
  input  wire  [LPARA_HART_IDX_W-1:0]     i_mem_hart_idx,
  input  wire  [LPARA_HART_IDX_W-1:0]     i_mem_hart_idx_hi,
  input  wire  [LPARA_DATACOUNT-1:0]      i_mem_data_we,
  input  wire  [LPARA_MEM_WDATA_W-1:0]    i_mem_data_wdata,
  input  wire  [LPARA_MEM_WSTRB_W-1:0]    i_mem_data_wstrb,

  // SBA command to u_sba
  output logic                            o_sba_start,
  output logic                            o_sba_wr,
  output logic [2:0]                      o_sba_size,
  output logic [PARA_AXI_ADDR_W-1:0]      o_sba_addr,
  output logic [63:0]                     o_sba_wdata,
  output logic [31:0]                     o_sba_timeout,
  output logic                            o_sba_abort,

  // SBA result from u_sba
  input  wire                             i_sba_done,
  input  wire  [63:0]                     i_sba_rdata,
  input  wire  [2:0]                      i_sba_err,
  input  wire                             i_sba_busy
);

  // FSM cmd states (TOP 10.1 FSM cmd). The unused encoding 2'b11 recovers to ENUM_ST_CMD_IDLE.
  typedef enum logic [1:0] {
    ENUM_ST_CMD_IDLE = 2'b00,
    ENUM_ST_CMD_GO   = 2'b01,
    ENUM_ST_CMD_EXEC = 2'b10
  } cmd_state_type_def;

  // Function: I-type RISC-V instruction word from its fields (abstract word generation, DP-004).
  function automatic logic [31:0] f_enc_i(input logic [11:0] imm, input logic [4:0] rs1,
                                          input logic [2:0] f3, input logic [4:0] rd,
                                          input logic [6:0] op);
    return {imm, rs1, f3, rd, op};
  endfunction

  // Function: S-type RISC-V instruction word from its fields (stores of the abstract words).
  function automatic logic [31:0] f_enc_s(input logic [11:0] imm, input logic [4:0] rs2,
                                          input logic [4:0] rs1, input logic [2:0] f3,
                                          input logic [6:0] op);
    return {imm[11:5], rs2, rs1, f3, imm[4:0], op};
  endfunction

  // Internal signal declarations: DMI
  logic                              reg_req_seq;
  logic                              w_req_seq;
  logic [6:0]                        w_req_addr;
  logic [31:0]                       w_req_wdata;
  logic [1:0]                        w_req_op;
  logic                              w_dmi_new;
  logic                              w_dmi_rd;
  logic                              w_dmi_wr;
  logic                              w_dmi_acc;
  logic                              reg_resp_req;
  logic [34:0]                       reg_resp_data;
  logic [31:0]                       w_rd_data;
  logic [31:0]                       w_rd_mux;
  // Internal signal declarations: gate and DM control
  logic                              w_auth;
  logic                              w_acc;
  logic                              reg_dmactive;
  logic                              w_soft;
  logic                              w_busy;
  logic [9:0]                        reg_hartsel;
  logic                              reg_hasel;
  logic [PARA_HART_NUM-1:0]          reg_hawindow;
  logic                              reg_ndmreset;
  logic                              w_dmctl_wr;
  logic                              w_dmctl_nb;
  logic                              w_dmctl_act;
  logic                              w_dmctl_act_nb;
  logic [9:0]                        w_hartsel_new;
  logic                              w_hasel_new;
  logic [PARA_HART_NUM-1:0]          w_sel_new;
  logic [PARA_HART_NUM-1:0]          w_sel_wr;
  logic [PARA_HART_NUM-1:0]          w_sel_cur;
  logic                              w_sel_nonexist;
  // Internal signal declarations: harts
  logic [PARA_HART_NUM-1:0]          reg_halted;
  logic [PARA_HART_NUM-1:0]          reg_resumeack;
  logic [PARA_HART_NUM-1:0]          reg_flag_resume;
  logic [PARA_HART_NUM-1:0]          reg_flag_go;
  logic [PARA_HART_NUM-1:0]          reg_haltreq;
  logic [PARA_HART_NUM-1:0]          reg_grp_req;
  logic [PARA_HART_NUM-1:0]          reg_rsthalt_pend;
  logic [PARA_HART_NUM-1:0]          reg_havereset;
  logic [PARA_HART_NUM-1:0]          reg_resethaltreq;
  logic [PARA_HART_NUM-1:0]          reg_hartrst;
  logic [PARA_HART_NUM-1:0]          reg_dbg_req;
  logic [PARA_HART_NUM-1:0]          w_unavail;
  logic [PARA_HART_NUM-1:0]          w_ev_halted;
  logic [PARA_HART_NUM-1:0]          w_ev_resuming;
  logic [PARA_HART_NUM-1:0]          w_ev_going;
  logic [PARA_HART_NUM-1:0]          w_resume_dmi;
  logic [PARA_HART_NUM-1:0]          w_grp_set;
  logic [PARA_HART_NUM-1:0]          w_res_grp;
  logic [PARA_HART_NUM-1:0]          w_cmd_hart_vec;
  logic [11:0]                       reg_sum;
  logic [11:0]                       w_sum;
  logic [31:0]                       reg_haltsum0;
  logic [31:0]                       w_halted_pad;
  // Internal signal declarations: abstract commands
  cmd_state_type_def                 reg_fsm_cmd_current_state;
  cmd_state_type_def                 w_fsm_cmd_nxt_state;
  logic [2:0]                        reg_cmderr;
  logic [2:0]                        w_cmderr_nxt;
  logic [31:0]                       reg_cmd;
  logic                              reg_run_aam;
  logic                              reg_run_inc;
  logic [1:0]                        reg_run_size;
  logic [15:0]                       reg_run_regno;
  logic [4:0]                        reg_cmd_hart;
  logic [31:0]                       reg_to_cnt;
  logic                              reg_to_en;
  logic [31:0]                       reg_custom0;
  logic [31:0]                       reg_custom1;
  logic                              reg_autoexec_pend;
  logic [15:0]                       reg_auto_pb;
  logic [11:0]                       reg_auto_data;
  logic [7:0][31:0]                  reg_abscmd;
  logic [31:0]                       reg_whereto;
  logic [7:0][31:0]                  w_gen_words;
  logic [31:0]                       w_gen_whereto;
  logic                              w_cmd_wr;
  logic                              w_cmd_issue;
  logic [31:0]                       w_cmd_val;
  logic                              w_cmd_unsup;
  logic                              w_cmd_nohalt;
  logic                              w_cmd_go;
  logic                              w_cmd_done;
  logic                              w_cmd_exc;
  logic                              w_cmd_going;
  logic                              w_cmd_timeout;
  logic                              w_cmd_inrst;
  logic                              w_cmd_abort_err;
  logic                              w_busy_err;
  logic                              w_auto_trig;
  logic [LPARA_DATACOUNT-1:0]        w_data_hit;
  logic [PARA_PROGBUF_SIZE-1:0]      w_pb_hit;
  logic [LPARA_DATACOUNT-1:0][31:0]  reg_data;
  logic [PARA_PROGBUF_SIZE-1:0][31:0] reg_progbuf;
  logic [3:0][31:0]                  w_data_pad;
  logic [15:0][31:0]                 w_pb_pad;
  logic                              w_aam_inc;
  logic [63:0]                       w_aam_addr;
  logic [2:0]                        w_aam_run_mask;
  logic [62:0]                       w_aam_ones;
  logic [6:0][63:0]                  w_aam_pfx;
  logic [63:0]                       w_aam_addr_nxt;
  // Internal signal declarations: authentication, SBA and groups
  logic                              reg_auth_wr_valid;
  logic [31:0]                       reg_auth_wr_data;
  logic                              reg_auth_rd_valid;
  logic                              w_auth_port;
  logic [31:0]                       w_sbcs;
  logic [31:0]                       w_sbaddr0;
  logic [31:0]                       w_sbaddr1;
  logic [31:0]                       w_sbdata0;
  logic [31:0]                       w_sbdata1;
  logic                              w_sbbusy;
  logic [31:0]                       w_dmcs2;

  // ---------------------------------------------------------------------------------------------
  // DMI decode and response
  // ---------------------------------------------------------------------------------------------

  // Request fields of the bundled word {seq, address, data, op} (TOP section 9).
  assign w_req_seq = i_dmi_req_data[41];
  assign w_req_addr = i_dmi_req_data[40:34];
  assign w_req_wdata = i_dmi_req_data[33:2];
  assign w_req_op = i_dmi_req_data[1:0];

  // New request: the sequence bit differs from the last one executed; op 1 reads, op 2 writes,
  // op 0 and the reserved op 3 only get a response.
  assign w_dmi_new = (w_req_seq != reg_req_seq);
  assign w_dmi_rd = w_dmi_new & (w_req_op == 2'd1);
  assign w_dmi_wr = w_dmi_new & (w_req_op == 2'd2);
  assign w_dmi_acc = w_dmi_rd | w_dmi_wr;

  // Access gate (REQ-SEC-001, REQ-SEC-004, REQ-SEC-005): authenticated is the decoded engine
  // result with PARA_AUTH_EN = 1, else the gate alone; full access also needs dmactive = 1.
  assign w_auth = (PARA_AUTH_EN != 0) ? (i_sec_gate & i_sec_auth_dec) : i_sec_gate;
  assign w_acc = w_auth & reg_dmactive;
  assign w_soft = ~reg_dmactive;

  // Busy: the abstract command engine is in GO or EXEC; the unused code counts as idle (BUG-038).
  assign w_busy = (reg_fsm_cmd_current_state == ENUM_ST_CMD_GO) |
                  (reg_fsm_cmd_current_state == ENUM_ST_CMD_EXEC);

  // DMI response registers (MFN-01): the sequence bit of the executed request, the registered
  // read data and op 0, launched with a one-cycle pulse in the same edge.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_dmi
    if (!i_rst_n_dm) begin
      reg_req_seq <= 1'b0;
      reg_resp_req <= 1'b0;
      reg_resp_data <= '0;
    end else begin
      reg_resp_req <= w_dmi_new;
      if (w_dmi_new) begin
        reg_req_seq <= w_req_seq;
        reg_resp_data <= {w_req_seq, (w_dmi_rd ? w_rd_data : 32'd0), 2'b00};
      end
    end
  end

  // ---------------------------------------------------------------------------------------------
  // dmcontrol, hart selection and dmactive
  // ---------------------------------------------------------------------------------------------

  // dmcontrol writes: every field needs full access; selection, halt, resume, acknowledge and
  // halt-on-reset fields are ignored while busy (REQ-FUNC-016).
  assign w_dmctl_wr = w_dmi_wr & (w_req_addr == LPARA_A_DMCONTROL[6:0]) & w_acc;
  assign w_dmctl_nb = w_dmctl_wr & ~w_busy;

  // Field writes that act on harts or the system (BUG-031, REF-001 3.14.2): only a write that
  // keeps dmactive = 1; a write of dmactive = 0 resets the DM and its other fields are ignored.
  // hartsel, hasel and hawindow are cleared by RST-SOFT-DM one edge later, without effect.
  assign w_dmctl_act = w_dmctl_wr & w_req_wdata[0];
  assign w_dmctl_act_nb = w_dmctl_nb & w_req_wdata[0];

  // Selection of this write (REQ-FUNC-010): the written hartsel and hasel apply to the fields
  // of the same write; hartselhi is not implemented.
  assign w_hartsel_new = w_dmctl_nb ? w_req_wdata[25:16] : reg_hartsel;
  assign w_hasel_new = w_dmctl_wr ? w_req_wdata[26] : reg_hasel;

  // Selected harts: hartsel, plus the hart array window 0 when hasel = 1. w_sel_wr is w_sel_new
  // for a dmcontrol write that is taken; only logic gated by w_dmctl_nb may use it (shorter path).
  always_comb begin : p_com_sel
    w_sel_new = '0;
    w_sel_wr = '0;
    w_sel_cur = '0;
    for (int i = 0; i < PARA_HART_NUM; i++) begin
      w_sel_new[i] = (w_hartsel_new == 10'(i)) | (w_hasel_new & reg_hawindow[i]);
      w_sel_wr[i] = (w_req_wdata[25:16] == 10'(i)) | (w_req_wdata[26] & reg_hawindow[i]);
      w_sel_cur[i] = (reg_hartsel == 10'(i)) | (reg_hasel & reg_hawindow[i]);
    end
  end

  // Nonexistent selection: hartsel at or above PARA_HART_NUM.
  assign w_sel_nonexist = ({22'd0, reg_hartsel} >= PARA_HART_NUM);

  // dmactive (OP-003): written by any dmcontrol write, also without authentication (REF-001
  // section 3.12); kept by RST-SOFT-DM, which it controls.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_dmactive
    if (!i_rst_n_dm)
      reg_dmactive <= 1'b0;
    else if (w_dmi_wr && (w_req_addr == LPARA_A_DMCONTROL[6:0]))
      reg_dmactive <= w_req_wdata[0];
  end

  // DM selection and system control registers: hartsel, hasel, hawindow and ndmreset; reset by
  // RST-SOFT-DM; ndmreset falls while the gate is closed (REQ-SEC-001).
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_dmctl
    if (!i_rst_n_dm) begin
      reg_hartsel <= '0;
      reg_hasel <= 1'b0;
      reg_hawindow <= '0;
      reg_ndmreset <= 1'b0;
    end else if (w_soft) begin
      reg_hartsel <= '0;
      reg_hasel <= 1'b0;
      reg_hawindow <= '0;
      reg_ndmreset <= 1'b0;
    end else begin
      reg_hartsel <= w_hartsel_new;
      reg_hasel <= w_hasel_new;
      if (w_dmi_wr && (w_req_addr == LPARA_A_HAWINDOW[6:0]) && w_acc)
        reg_hawindow <= w_req_wdata[PARA_HART_NUM-1:0];
      if (!w_auth)
        reg_ndmreset <= 1'b0;
      else if (w_dmctl_act)
        reg_ndmreset <= w_req_wdata[1];
    end
  end

  // ---------------------------------------------------------------------------------------------
  // Hart control and status
  // ---------------------------------------------------------------------------------------------

  // Hart availability: a hart in reset is unavailable (section 7.3).
  assign w_unavail = i_sec_hart_unavail | i_sec_hart_in_rst;

  // Hart events per index (section 10.2 "Hart index from the bus").
  always_comb begin : p_com_hart_ev
    w_ev_halted = '0;
    w_ev_resuming = '0;
    w_ev_going = '0;
    w_cmd_hart_vec = '0;
    for (int i = 0; i < PARA_HART_NUM; i++) begin
      w_ev_halted[i] = i_mem_halted & (i_mem_hart_idx == 5'(i));
      w_ev_resuming[i] = i_mem_resuming & (i_mem_hart_idx == 5'(i));
      w_ev_going[i] = i_mem_going & (i_mem_hart_idx_hi == 5'(i));
      w_cmd_hart_vec[i] = (reg_cmd_hart == 5'(i));
    end
  end

  // Resume request of this write (REQ-FUNC-003): selected halted harts when haltreq = 0.
  assign w_resume_dmi = {PARA_HART_NUM{w_dmctl_act_nb & w_req_wdata[30] & ~w_req_wdata[31]}} &
                        w_sel_wr & reg_halted;

  // Hart state registers (OP-004 to OP-008, REQ-SEC-002):
  // - halted: set by HALTED, cleared by RESUMING or hart reset;
  // - resumeack and RESUME flag: resume request (DMI or group) clears ack and sets the flag;
  //   RESUMING sets ack and clears the flag; a closed gate sets the flag of every halted hart;
  // - haltreq, hart reset request, halt-on-reset and havereset per selected hart;
  // - group halt request held until the hart halts; pending halt on reset while in reset;
  // - debug request: registered OR of the requests, 0 once the hart halts or the gate closes.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_hart
    if (!i_rst_n_dm) begin
      reg_halted <= '0;
      reg_resumeack <= '0;
      reg_flag_resume <= '0;
      reg_haltreq <= '0;
      reg_grp_req <= '0;
      reg_rsthalt_pend <= '0;
      reg_havereset <= '0;
      reg_resethaltreq <= '0;
      reg_hartrst <= '0;
      reg_dbg_req <= '0;
    end else begin
      for (int i = 0; i < PARA_HART_NUM; i++) begin
        // Halted state, kept by RST-SOFT-DM.
        if (w_ev_halted[i])
          reg_halted[i] <= 1'b1;
        else if (w_ev_resuming[i] || i_sec_hart_in_rst[i])
          reg_halted[i] <= 1'b0;
        // havereset: set while the hart is in reset; cleared by ackhavereset.
        if (i_sec_hart_in_rst[i])
          reg_havereset[i] <= 1'b1;
        else if (w_dmctl_act_nb && w_req_wdata[28] && w_sel_new[i])
          reg_havereset[i] <= 1'b0;
        // Halt on reset request: clrresethaltreq wins over setresethaltreq.
        if (w_dmctl_act_nb && w_req_wdata[2] && w_sel_new[i])
          reg_resethaltreq[i] <= 1'b0;
        else if (w_dmctl_act_nb && w_req_wdata[3] && w_sel_new[i])
          reg_resethaltreq[i] <= 1'b1;
        // Pending halt on reset: armed in reset while dmactive = 1, kept until the hart halts;
        // cleared while dmactive = 0 (BUG-020).
        if (w_ev_halted[i] || !w_auth || w_soft)
          reg_rsthalt_pend[i] <= 1'b0;
        else if (i_sec_hart_in_rst[i] && reg_resethaltreq[i])
          reg_rsthalt_pend[i] <= 1'b1;
        // Debug request output flop (REQ-FUNC-001, REQ-FUNC-009, REQ-FUNC-024).
        // No request while dmactive = 0 (BUG-020, REF-001 3.14.2).
        reg_dbg_req[i] <= w_auth & reg_dmactive & ~reg_halted[i] & ~w_ev_halted[i] &
                          (reg_haltreq[i] | reg_grp_req[i] | w_grp_set[i] | reg_rsthalt_pend[i] |
                           (reg_resethaltreq[i] & i_sec_hart_in_rst[i]));
        if (w_soft || !w_auth) begin
          reg_resumeack[i] <= 1'b0;
          reg_flag_resume[i] <= ~w_auth & reg_halted[i] & ~w_ev_resuming[i] & ~i_sec_hart_in_rst[i];
          reg_haltreq[i] <= 1'b0;
          reg_grp_req[i] <= 1'b0;
          reg_hartrst[i] <= 1'b0;
        end else begin
          // Resume acknowledge and RESUME flag.
          // BUG-021: a hart in reset has left the ROM, so its RESUME flag is cleared; otherwise
          // the next halt would read the stale flag and resume at once.
          if (w_ev_resuming[i]) begin
            reg_resumeack[i] <= 1'b1;
            reg_flag_resume[i] <= 1'b0;
          end else if (w_resume_dmi[i] || w_res_grp[i]) begin
            reg_resumeack[i] <= 1'b0;
            reg_flag_resume[i] <= 1'b1;
          end
          if (i_sec_hart_in_rst[i])
            reg_flag_resume[i] <= 1'b0;
          // haltreq and hartreset of the selected harts.
          if (w_dmctl_act_nb && w_sel_new[i])
            reg_haltreq[i] <= w_req_wdata[31];
          if (w_dmctl_act && w_sel_new[i])
            reg_hartrst[i] <= w_req_wdata[29];
          // Group halt request: set by a group fire of a running hart, cleared by its halt.
          if (w_ev_halted[i] || reg_halted[i])
            reg_grp_req[i] <= 1'b0;
          else if (w_grp_set[i])
            reg_grp_req[i] <= 1'b1;
        end
      end
    end
  end

  // Summaries (REQ-FUNC-004, DEC-017): all and any of havereset, resumeack, unavailable, running
  // and halted over the selected existing harts; a nonexistent hartsel makes every "all" 0.
  always_comb begin : p_com_sum
    logic w_any_sel;
    w_sum = '0;
    w_any_sel = |w_sel_cur;
    w_sum[11] = w_any_sel & ~w_sel_nonexist & (&(reg_havereset | ~w_sel_cur));
    w_sum[10] = |(reg_havereset & w_sel_cur);
    w_sum[9] = w_any_sel & ~w_sel_nonexist & (&(reg_resumeack | ~w_sel_cur));
    w_sum[8] = |(reg_resumeack & w_sel_cur);
    w_sum[7] = w_sel_nonexist & ~w_any_sel;
    w_sum[6] = w_sel_nonexist;
    w_sum[5] = w_any_sel & ~w_sel_nonexist & (&(w_unavail | ~w_sel_cur));
    w_sum[4] = |(w_unavail & w_sel_cur);
    w_sum[3] = w_any_sel & ~w_sel_nonexist & (&((~reg_halted & ~w_unavail) | ~w_sel_cur));
    w_sum[2] = |(~reg_halted & ~w_unavail & w_sel_cur);
    w_sum[1] = w_any_sel & ~w_sel_nonexist & (&((reg_halted & ~w_unavail) | ~w_sel_cur));
    w_sum[0] = |(reg_halted & ~w_unavail & w_sel_cur);
  end

  // Halted state padded to 32 harts for haltsum0; an unavailable hart is not halted (BUG-032).
  assign w_halted_pad = 32'(reg_halted & ~w_unavail);

  // Registered summaries and haltsum0 (DEC-017): haltsum0 covers harts 0 to 31, the window of
  // hartsel[9:5] = 0, and reads 0 for another window.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_sum
    if (!i_rst_n_dm) begin
      reg_sum <= '0;
      reg_haltsum0 <= '0;
    end else begin
      reg_sum <= w_sum;
      reg_haltsum0 <= (reg_hartsel[9:5] == 5'd0) ? w_halted_pad : 32'd0;
    end
  end

  // ---------------------------------------------------------------------------------------------
  // Halt and resume groups, external triggers (MF-04)
  // ---------------------------------------------------------------------------------------------
  generate
    if (PARA_HALT_GROUP_NUM > 0) begin : gen_group
      logic [PARA_HART_NUM-1:0][4:0]       reg_hgrp;
      logic [PARA_HART_NUM-1:0][4:0]       reg_rgrp;
      logic [LPARA_EXT_TRIGGER_W-1:0][4:0] reg_tgrp;
      logic                                reg_hgselect;
      logic                                reg_grouptype;
      logic [3:0]                          reg_exttrig;
      logic [PARA_HART_NUM-1:0]            w_halt_new;
      logic [LPARA_EXT_TRIGGER_W-1:0]      w_trig_in;
      logic [LPARA_EXT_TRIGGER_W-1:0]      w_trig_out_nxt;
      logic [LPARA_EXT_TRIGGER_W-1:0]      reg_trig_out;
      logic [31:0]                         reg_fire;
      logic [31:0]                         w_fire;
      logic [31:0]                         w_fire_hart;
      logic [31:0]                         w_fire_trig;
      logic [31:0][PARA_HART_NUM-1:0]      w_rgrp_hit;
      logic [31:0]                         w_rfire_nxt;
      logic [31:0]                         reg_rfire;
      logic [31:0]                         w_rfire;
      logic                                w_dmcs2_wr;
      logic                                w_grp_legal;
      logic                                w_hgsel_eff;
      logic [4:0]                          w_grp_rd;

      // dmcs2 write with full access; a group number is legal up to PARA_HALT_GROUP_NUM.
      assign w_dmcs2_wr = w_dmi_wr & (w_req_addr == LPARA_A_DMCS2[6:0]) & w_acc;
      assign w_grp_legal = ({27'd0, w_req_wdata[6:2]} <= PARA_HALT_GROUP_NUM);
      // hgselect is 0 when the DM has no external triggers (REF-001 3.14.17, BUG-022); the stored
      // bit and the hgwrite target of the same write both use this value (BUG-036).
      assign w_hgsel_eff = w_req_wdata[0] & (PARA_EXT_TRIGGER_NUM != 32'd0);

      // The trigger loops run over LPARA_EXT_TRIGGER_W. Without triggers it is 1, and the single
      // entry stays in group 0, which never fires, because w_hgsel_eff is 0.
      // dmcs2 registers (REF-001 3.14.17): hgselect, grouptype, dmexttrigger (legal triggers
      // only) and, with hgwrite = 1, the group of the selected harts or of the selected trigger.
      always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_dmcs2
        if (!i_rst_n_dm) begin
          reg_hgrp <= '0;
          reg_rgrp <= '0;
          reg_tgrp <= '0;
          reg_hgselect <= 1'b0;
          reg_grouptype <= 1'b0;
          reg_exttrig <= '0;
        end else if (w_soft) begin
          reg_hgrp <= '0;
          reg_rgrp <= '0;
          reg_tgrp <= '0;
          reg_hgselect <= 1'b0;
          reg_grouptype <= 1'b0;
          reg_exttrig <= '0;
        end else if (w_dmcs2_wr) begin
          reg_hgselect <= w_hgsel_eff;
          reg_grouptype <= w_req_wdata[11];
          if ({28'd0, w_req_wdata[10:7]} < LPARA_EXT_TRIGGER_W)
            reg_exttrig <= w_req_wdata[10:7];
          if (w_req_wdata[1] && w_grp_legal) begin
            for (int i = 0; i < PARA_HART_NUM; i++) begin
              if (!w_hgsel_eff && w_sel_cur[i] && !w_req_wdata[11])
                reg_hgrp[i] <= w_req_wdata[6:2];
              if (!w_hgsel_eff && w_sel_cur[i] && w_req_wdata[11])
                reg_rgrp[i] <= w_req_wdata[6:2];
            end
            for (int k = 0; k < LPARA_EXT_TRIGGER_W; k++) begin
              if (w_hgsel_eff && !w_req_wdata[11] && (w_req_wdata[10:7] == 4'(k)))
                reg_tgrp[k] <= w_req_wdata[6:2];
            end
          end
        end
      end

      // Group read value: the group of hartsel (halt or resume) or of the selected trigger.
      always_comb begin : p_com_grp_rd
        w_grp_rd = 5'd0;
        if (!reg_hgselect) begin
          for (int i = 0; i < PARA_HART_NUM; i++) begin
            if (reg_hartsel == 10'(i))
              w_grp_rd = reg_grouptype ? reg_rgrp[i] : reg_hgrp[i];
          end
        end else begin
          for (int k = 0; k < LPARA_EXT_TRIGGER_W; k++) begin
            if (!reg_grouptype && (reg_exttrig == 4'(k)))
              w_grp_rd = reg_tgrp[k];
          end
        end
      end

      // dmcs2 read value.
      assign w_dmcs2 = {20'd0, reg_grouptype, reg_exttrig, w_grp_rd, 1'b0, reg_hgselect};

      // Event sources of a group fire: newly halted harts and synchronized trigger edges.
      assign w_halt_new = w_ev_halted & ~reg_halted;
      assign w_trig_in = (PARA_EXT_TRIGGER_NUM > 0) ? i_sec_ext_trigger : '0;

      // Event pipeline stage (DP-008): the group fire vector is registered, so that the event
      // decode and the 32-input group OR are in one stage and the group select of every hart in
      // the next. Same latency as registering the events first (group halt in 3 cycles).
      always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_grp_ev
        if (!i_rst_n_dm) begin
          reg_fire <= '0;
          reg_trig_out <= '0;
        end else begin
          reg_fire <= (w_fire_hart | w_fire_trig) & 32'hFFFF_FFFE;
          reg_trig_out <= w_trig_out_nxt & {LPARA_EXT_TRIGGER_W{w_auth & reg_dmactive}};
        end
      end

      // Group fire (REQ-FUNC-024): bit g = 1 when a hart of halt group g has just halted or a
      // trigger input of group g fired; group 0 never fires.
      always_comb begin : p_com_fire_hart
        w_fire_hart = 32'd0;
        for (int i = 0; i < PARA_HART_NUM; i++) begin
          if (w_halt_new[i])
            w_fire_hart[reg_hgrp[i]] = 1'b1;
        end
      end

      // Trigger part of the group fire: bit g = 1 when a trigger input of group g fired.
      always_comb begin : p_com_fire_trig
        w_fire_trig = 32'd0;
        for (int k = 0; k < LPARA_EXT_TRIGGER_W; k++) begin
          if (w_trig_in[k])
            w_fire_trig[reg_tgrp[k]] = 1'b1;
        end
      end

      // Group fire of both sources, from the pipeline stage; group 0 never fires.
      assign w_fire = reg_fire;

      // Resume group fire (REQ-FUNC-025): bit g = 1 when the debugger resumes a hart of resume
      // group g in this cycle; group 0 never fires.
      // Written as AND-OR: the group match of each hart comes from registers only, so the late
      // resume request passes one AND and one OR tree (no priority chain over the harts).
      always_comb begin : p_com_rfire
        w_rgrp_hit = '0;
        for (int g = 1; g < 32; g++) begin
          for (int i = 0; i < PARA_HART_NUM; i++)
            w_rgrp_hit[g][i] = (reg_rgrp[i] == 5'(g));
        end
        w_rfire_nxt = 32'd0;
        for (int g = 1; g < 32; g++)
          w_rfire_nxt[g] = |(w_resume_dmi & w_rgrp_hit[g]);
      end

      // Resume pipeline stage (DP-008, DEC-031): the resume group fire vector is registered, so
      // that the group decode and OR are in one stage and the group select of every hart in the
      // next. Same latency as registering the resume events first (the register it replaces);
      // a soft reset or a closed gate clears it, as it cleared those events.
      always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_grp_res
        if (!i_rst_n_dm)
          reg_rfire <= '0;
        else if (w_soft || !w_auth)
          reg_rfire <= '0;
        else
          reg_rfire <= w_rfire_nxt;
      end

      // Resume group fire of the previous cycle, from the pipeline stage.
      assign w_rfire = reg_rfire;

      // Group requests: running harts of a fired halt group, halted harts of a fired resume
      // group, and the output triggers of a fired halt group.
      always_comb begin : p_com_grp_req
        w_grp_set = '0;
        w_res_grp = '0;
        w_trig_out_nxt = '0;
        for (int i = 0; i < PARA_HART_NUM; i++) begin
          w_grp_set[i] = w_fire[reg_hgrp[i]] & ~reg_halted[i];
          w_res_grp[i] = w_rfire[reg_rgrp[i]] & reg_halted[i];
        end
        for (int k = 0; k < LPARA_EXT_TRIGGER_W; k++) begin
          w_trig_out_nxt[k] = w_fire[reg_tgrp[k]];
        end
      end

      // External trigger outputs: one-cycle pulses.
      assign o_ctrl_ext_trigger = reg_trig_out;
    end else begin : gen_no_group
      // No halt groups: no group request, dmcs2 reads 0, trigger outputs stay 0.
      assign w_grp_set = '0;
      assign w_res_grp = '0;
      assign w_dmcs2 = 32'd0;
      assign o_ctrl_ext_trigger = '0;
    end
  endgenerate

  // ---------------------------------------------------------------------------------------------
  // Abstract command engine (MF-03)
  // ---------------------------------------------------------------------------------------------

  // Data and program buffer word hits of this DMI access (read or write).
  always_comb begin : p_com_word_hit
    w_data_hit = '0;
    w_pb_hit = '0;
    for (int k = 0; k < LPARA_DATACOUNT; k++)
      w_data_hit[k] = w_dmi_acc & w_acc & (w_req_addr == 7'(LPARA_A_DATA0 + k));
    for (int k = 0; k < PARA_PROGBUF_SIZE; k++)
      w_pb_hit[k] = w_dmi_acc & w_acc & (w_req_addr == 7'(LPARA_A_PROGBUF0 + k));
  end

  // Command write and busy error (REQ-FUNC-016, ERR-003): a write of command, abstractcs
  // (BUG-030) or abstractauto, or an access of a data or program buffer word, while busy.
  assign w_cmd_wr = w_dmi_wr & (w_req_addr == LPARA_A_CMD[6:0]) & w_acc;
  assign w_busy_err = w_busy & ((|w_data_hit) | (|w_pb_hit) | w_cmd_wr |
                                (w_dmi_wr & (w_req_addr == LPARA_A_ABSTRACTCS[6:0]) & w_acc) |
                                (w_dmi_wr & (w_req_addr == LPARA_A_ABSTRACTAUTO[6:0]) & w_acc));

  // Auto-execute trigger (REQ-FUNC-018): an access of an enabled data or program buffer word
  // while idle and cmderr = 0 runs the last command in the next cycle.
  assign w_auto_trig = ((|(w_data_hit & reg_auto_data[LPARA_DATACOUNT-1:0])) |
                        (|(w_pb_hit & reg_auto_pb[PARA_PROGBUF_SIZE-1:0]))) &
                       ~w_busy & (reg_cmderr == 3'd0);

  // Command issue: a command write while idle, or a pending auto-execute; the value is the
  // written word or the last command.
  assign w_cmd_issue = (w_cmd_wr & ~w_busy) | (reg_autoexec_pend & w_acc);
  assign w_cmd_val = w_cmd_wr ? w_req_wdata : reg_cmd;

  // Command support check (REQ-FUNC-012, REQ-FUNC-013, REQ-FUNC-019): Access Register with
  // aarsize 2 (or 3 when PARA_XLEN = 64) and regno in the CSR, GPR or FPR range when transfer =
  // 1; Access Memory when enabled, aamvirtual = 0 and aamsize up to PARA_XLEN; else cmderr = 2.
  always_comb begin : p_com_cmd_check
    w_cmd_unsup = 1'b1;
    case (w_cmd_val[31:24])
      8'd0: begin
        w_cmd_unsup = w_cmd_val[17] &
                      (~((w_cmd_val[22:20] == 3'd2) |
                         ((w_cmd_val[22:20] == 3'd3) & (PARA_XLEN == 64))) |
                       ~((w_cmd_val[15:12] == 4'h0) | (w_cmd_val[15:6] == 10'h040)));
      end
      8'd2: begin
        w_cmd_unsup = (PARA_ABS_MEM_EN == 0) | w_cmd_val[23] |
                      (w_cmd_val[22:20] > ((PARA_XLEN == 64) ? 3'd3 : 3'd2));
      end
      default:
        w_cmd_unsup = 1'b1;
    endcase
  end

  // Halted check (REQ-FUNC-014): hartsel shall exist, be halted and be available.
  always_comb begin : p_com_cmd_halt
    w_cmd_nohalt = 1'b1;
    for (int i = 0; i < PARA_HART_NUM; i++) begin
      if (reg_hartsel == 10'(i))
        w_cmd_nohalt = ~reg_halted[i] | w_unavail[i];
    end
  end

  // Command start: issued, cmderr = 0, supported and the hart halted.
  assign w_cmd_go = w_cmd_issue & (reg_cmderr == 3'd0) & ~w_cmd_unsup & ~w_cmd_nohalt;

  // Abstract word generation (DP-004, DEC-028); unused words are ebreak, the last word is ebreak
  // or 'jal 0x340' with postexec; WHERETO jumps to 0x320, or to 0x340 for a postexec command
  // without transfer. Data offset 0x3C0; RV64 Access Memory takes its address from data2.
  always_comb begin : p_com_gen
    logic [2:0] w_f3_x;
    logic [2:0] w_f3_m;
    logic [4:0] w_r;
    w_gen_words = {8{LPARA_EBREAK}};
    w_gen_whereto = LPARA_JAL_0X320;
    w_f3_x = (PARA_XLEN == 64) ? 3'd3 : 3'd2;
    w_r = w_cmd_val[4:0];
    w_f3_m = {1'b0, w_cmd_val[21:20]};
    case ({w_cmd_val[25], w_cmd_val[17], w_cmd_val[16]})
      3'b010: begin
        // Access Register read: GPR or FPR store, or CSR read through s0.
        casez (w_cmd_val[15:5])
          11'b0001_0000_000: begin
            w_gen_words[0] = f_enc_s(LPARA_DATA_ADDR[11:0], w_r, 5'd0, w_f3_m, 7'h23);
            w_gen_words[1] = w_cmd_val[18] ? LPARA_JAL_W1_PB : LPARA_EBREAK;
          end
          11'b0001_0000_001: begin
            w_gen_words[0] = f_enc_s(LPARA_DATA_ADDR[11:0], w_r, 5'd0, w_f3_m, 7'h27);
            w_gen_words[1] = w_cmd_val[18] ? LPARA_JAL_W1_PB : LPARA_EBREAK;
          end
          default: begin
            w_gen_words[0] = f_enc_i(w_cmd_val[11:0], 5'd0, 3'd2, 5'd8, 7'h73);
            w_gen_words[1] = f_enc_s(LPARA_DATA_ADDR[11:0], 5'd8, 5'd0, w_f3_m, 7'h23);
            w_gen_words[2] = f_enc_i(12'h7B3, 5'd0, 3'd2, 5'd8, 7'h73);
            w_gen_words[3] = w_cmd_val[18] ? LPARA_JAL_W3_PB : LPARA_EBREAK;
          end
        endcase
      end
      3'b011: begin
        // Access Register write: GPR or FPR load, or CSR write through s0.
        casez (w_cmd_val[15:5])
          11'b0001_0000_000: begin
            w_gen_words[0] = f_enc_i(LPARA_DATA_ADDR[11:0], 5'd0, w_f3_m, w_r, 7'h03);
            w_gen_words[1] = w_cmd_val[18] ? LPARA_JAL_W1_PB : LPARA_EBREAK;
          end
          11'b0001_0000_001: begin
            w_gen_words[0] = f_enc_i(LPARA_DATA_ADDR[11:0], 5'd0, w_f3_m, w_r, 7'h07);
            w_gen_words[1] = w_cmd_val[18] ? LPARA_JAL_W1_PB : LPARA_EBREAK;
          end
          default: begin
            w_gen_words[0] = f_enc_i(LPARA_DATA_ADDR[11:0], 5'd0, w_f3_m, 5'd8, 7'h03);
            w_gen_words[1] = f_enc_i(w_cmd_val[11:0], 5'd8, 3'd1, 5'd0, 7'h73);
            w_gen_words[2] = f_enc_i(12'h7B3, 5'd0, 3'd2, 5'd8, 7'h73);
            w_gen_words[3] = w_cmd_val[18] ? LPARA_JAL_W3_PB : LPARA_EBREAK;
          end
        endcase
      end
      3'b100, 3'b110: begin
        // Access Memory read (cmdtype 2, write = 0; bit 17 is not used by Access Memory):
        // address to s0, load, store to data0, restore s0.
        w_gen_words[0] = f_enc_i((PARA_XLEN == 64) ? 12'h3C8 : 12'h3C4, 5'd0, w_f3_x, 5'd8,
                                 7'h03);
        case (w_cmd_val[21:20])
          2'd0:    w_gen_words[1] = f_enc_i(12'h000, 5'd8, 3'd4, 5'd8, 7'h03);
          2'd1:    w_gen_words[1] = f_enc_i(12'h000, 5'd8, 3'd5, 5'd8, 7'h03);
          2'd2:    w_gen_words[1] = f_enc_i(12'h000, 5'd8, (PARA_XLEN == 64) ? 3'd6 : 3'd2,
                                            5'd8, 7'h03);
          default: w_gen_words[1] = f_enc_i(12'h000, 5'd8, 3'd3, 5'd8, 7'h03);
        endcase
        w_gen_words[2] = f_enc_s(LPARA_DATA_ADDR[11:0], 5'd8, 5'd0, w_f3_x, 7'h23);
        w_gen_words[3] = f_enc_i(12'h7B3, 5'd0, 3'd2, 5'd8, 7'h73);
      end
      3'b101, 3'b111: begin
        // Access Memory write (write = 1): address to s0, data0 to s1, store, restore s0, s1.
        w_gen_words[0] = f_enc_i((PARA_XLEN == 64) ? 12'h3C8 : 12'h3C4, 5'd0, w_f3_x, 5'd8,
                                 7'h03);
        w_gen_words[1] = f_enc_i(LPARA_DATA_ADDR[11:0], 5'd0, w_f3_x, 5'd9, 7'h03);
        w_gen_words[2] = f_enc_s(12'h000, 5'd9, 5'd8, w_f3_m, 7'h23);
        w_gen_words[3] = f_enc_i(12'h7B3, 5'd0, 3'd2, 5'd8, 7'h73);
        w_gen_words[4] = f_enc_i(12'h7B2, 5'd0, 3'd2, 5'd9, 7'h73);
      end
      default: begin
        // Access Register without transfer: WHERETO jumps to the program buffer with postexec.
        if (w_cmd_val[18])
          w_gen_whereto = LPARA_JAL_0X340;
      end
    endcase
  end

  // Command end conditions: completion by HALTED, exception by EXCEPTION (priority), start by
  // GOING, all from the command hart; timeout at count 1; the command hart in reset.
  assign w_cmd_done = i_mem_halted & (i_mem_hart_idx == reg_cmd_hart) &
                      (reg_fsm_cmd_current_state == ENUM_ST_CMD_EXEC) & ~w_cmd_exc;
  // Exception of the command hart while the command executes (EXCEPTION write).
  assign w_cmd_exc = i_mem_exception & (i_mem_hart_idx_hi == reg_cmd_hart) &
                     (reg_fsm_cmd_current_state == ENUM_ST_CMD_EXEC);
  // Start of execution: GOING write of the command hart in state GO.
  assign w_cmd_going = i_mem_going & (i_mem_hart_idx_hi == reg_cmd_hart) &
                       (reg_fsm_cmd_current_state == ENUM_ST_CMD_GO);
  // Timeout: the counter loaded with custom0 reaches 1 while busy (WF-015).
  assign w_cmd_timeout = w_busy & reg_to_en & (reg_to_cnt == 32'd1);
  // A reset of the command hart ends the command in state GO or EXEC (BUG-029, ERR-019): in GO
  // the hart has not yet read the GO flag, which must not survive its reset.
  assign w_cmd_inrst = |(i_sec_hart_in_rst & w_cmd_hart_vec) & w_busy;

  // Error end of a busy command: gate closed, timeout, or reset of the hart (cmderr = 3).
  assign w_cmd_abort_err = w_busy & ~w_cmd_done & ~w_cmd_exc &
                           (~w_auth | w_cmd_timeout | w_cmd_inrst);

  // FSM cmd next-state logic (TOP 10.1 FSM cmd).
  always_comb begin : p_com_fsm_cmd
    w_fsm_cmd_nxt_state = reg_fsm_cmd_current_state;
    case (reg_fsm_cmd_current_state)
      ENUM_ST_CMD_IDLE: begin
        if (w_cmd_go)
          w_fsm_cmd_nxt_state = ENUM_ST_CMD_GO;
      end
      ENUM_ST_CMD_GO: begin
        if (w_cmd_abort_err)
          w_fsm_cmd_nxt_state = ENUM_ST_CMD_IDLE;
        else if (w_cmd_going)
          w_fsm_cmd_nxt_state = ENUM_ST_CMD_EXEC;
      end
      ENUM_ST_CMD_EXEC: begin
        if (w_cmd_exc || w_cmd_done || w_cmd_abort_err)
          w_fsm_cmd_nxt_state = ENUM_ST_CMD_IDLE;
      end
      // The unused code acts as IDLE, so a command in that cycle is not lost (BUG-038).
      default:
        w_fsm_cmd_nxt_state = w_cmd_go ? ENUM_ST_CMD_GO : ENUM_ST_CMD_IDLE;
    endcase
  end

  // FSM cmd current state: idle at RST-DM and RST-SOFT-DM.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_fsm_cmd
    if (!i_rst_n_dm)
      reg_fsm_cmd_current_state <= ENUM_ST_CMD_IDLE;
    else if (w_soft)
      reg_fsm_cmd_current_state <= ENUM_ST_CMD_IDLE;
    else
      reg_fsm_cmd_current_state <= w_fsm_cmd_nxt_state;
  end

  // cmderr next value (ERR-002 to ERR-006): a new error is set only while cmderr = 0 and has
  // priority over the write-1-to-clear of abstractcs.
  always_comb begin : p_com_cmderr
    w_cmderr_nxt = reg_cmderr;
    casez ({(reg_cmderr == 3'd0), w_busy_err, w_cmd_issue & w_cmd_unsup,
            w_cmd_issue & w_cmd_nohalt, w_cmd_exc | w_cmd_abort_err,
            w_dmi_wr & (w_req_addr == LPARA_A_ABSTRACTCS[6:0]) & w_acc})
      6'b11????: w_cmderr_nxt = LPARA_CMDERR_BUSY[2:0];
      6'b101???: w_cmderr_nxt = LPARA_CMDERR_UNSUP[2:0];
      6'b1001??: w_cmderr_nxt = LPARA_CMDERR_HALT[2:0];
      6'b10001?: w_cmderr_nxt = LPARA_CMDERR_EXC[2:0];
      6'b0????1: w_cmderr_nxt = reg_cmderr & ~w_req_wdata[10:8];
      default:   w_cmderr_nxt = reg_cmderr;
    endcase
  end

  // Command registers: cmderr; the last command (aarpostincrement adds 1 to regno at the end);
  // the running command, its hart and the timeout counter loaded with custom0 at the start;
  // abstractauto; the auto-execute pending flag; the abstract words and WHERETO.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_cmd
    if (!i_rst_n_dm) begin
      reg_cmderr <= '0;
      reg_cmd <= '0;
      reg_run_aam <= 1'b0;
      reg_run_inc <= 1'b0;
      reg_run_size <= '0;
      reg_run_regno <= '0;
      reg_cmd_hart <= '0;
      reg_to_cnt <= '0;
      reg_to_en <= 1'b0;
      reg_auto_pb <= '0;
      reg_auto_data <= '0;
      reg_autoexec_pend <= 1'b0;
      reg_abscmd <= {8{LPARA_EBREAK}};
      reg_whereto <= LPARA_EBREAK;
    end else if (w_soft) begin
      reg_cmderr <= '0;
      reg_cmd <= '0;
      reg_run_aam <= 1'b0;
      reg_run_inc <= 1'b0;
      reg_run_size <= '0;
      reg_run_regno <= '0;
      reg_cmd_hart <= '0;
      reg_to_cnt <= '0;
      reg_to_en <= 1'b0;
      reg_auto_pb <= '0;
      reg_auto_data <= '0;
      reg_autoexec_pend <= 1'b0;
      reg_abscmd <= {8{LPARA_EBREAK}};
      reg_whereto <= LPARA_EBREAK;
    end else begin
      reg_cmderr <= w_cmderr_nxt;
      reg_autoexec_pend <= w_auto_trig;
      // BUG-019: a command write while cmderr != 0 is ignored (REF-001 3.14.7), so auto-execute
      // later re-runs the last accepted command.
      if (w_cmd_wr && !w_busy && (reg_cmderr == 3'd0))
        reg_cmd <= w_req_wdata;
      else if (w_cmd_done && !reg_run_aam && reg_run_inc)
        reg_cmd[15:0] <= reg_run_regno + 16'd1;
      if (w_dmi_wr && (w_req_addr == LPARA_A_ABSTRACTAUTO[6:0]) && w_acc && !w_busy) begin
        reg_auto_pb <= w_req_wdata[31:16] & 16'((32'd1 << PARA_PROGBUF_SIZE) - 32'd1);
        reg_auto_data <= w_req_wdata[11:0] & 12'((32'd1 << LPARA_DATACOUNT) - 32'd1);
      end
      if (w_cmd_go) begin
        reg_run_aam <= w_cmd_val[25];
        reg_run_inc <= w_cmd_val[19] & (w_cmd_val[25] | w_cmd_val[17]);
        reg_run_size <= w_cmd_val[21:20];
        reg_run_regno <= w_cmd_val[15:0];
        reg_cmd_hart <= reg_hartsel[4:0];
        reg_to_cnt <= reg_custom0;
        reg_to_en <= (reg_custom0 != 32'd0);
        reg_abscmd <= w_gen_words;
        reg_whereto <= w_gen_whereto;
      end else if (w_busy && (reg_to_cnt != 32'd0)) begin
        reg_to_cnt <= reg_to_cnt - 32'd1;
      end
    end
  end

  // GO flag (OP-009): set for the command hart at the start, cleared by its GOING write, outside
  // state GO, or by an error end in GO (the clear does not depend on the command check, DP-004).
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_flag_go
    if (!i_rst_n_dm) begin
      reg_flag_go <= '0;
    end else if (w_soft) begin
      reg_flag_go <= '0;
    end else begin
      for (int i = 0; i < PARA_HART_NUM; i++) begin
        if (w_cmd_go && (reg_hartsel == 10'(i)))
          reg_flag_go[i] <= 1'b1;
        else if (w_ev_going[i] || (reg_fsm_cmd_current_state != ENUM_ST_CMD_GO) || w_cmd_abort_err)
          reg_flag_go[i] <= 1'b0;
      end
    end
  end

  // Access Memory post-increment (OP-012): the address word(s) plus 2^aamsize at the end.
  assign w_aam_inc = w_cmd_done & reg_run_aam & reg_run_inc;

  // Current Access Memory address: data1 for RV32, data3:data2 for RV64.
  generate
    if (LPARA_DATACOUNT >= 4) begin : gen_aam64
      // RV64: the address is data3:data2.
      assign w_aam_addr = {reg_data[3], reg_data[2]};
    end else if (LPARA_DATACOUNT >= 2) begin : gen_aam32
      // RV32: the address is data1.
      assign w_aam_addr = {32'd0, reg_data[1]};
    end else begin : gen_no_aam
      // Without Access Memory there is no address to increment.
      assign w_aam_addr = 64'd0;
    end
  endgenerate

  // Next Access Memory address (DP-014): address + 2^aamsize as a prefix incrementer of 6 AND
  // levels, the structure of the sbaddress auto-increment (DP-007). Bit i toggles when every bit
  // from aamsize to i-1 is 1. The bits below aamsize are forced to 1 in w_aam_ones and never
  // toggle, so the result equals the sum for a misaligned address too.
  assign w_aam_run_mask = {&reg_run_size, reg_run_size[1], |reg_run_size};
  // Address with the bits below the access size set (bit 63 has no carry-out use).
  assign w_aam_ones = w_aam_addr[62:0] | {60'd0, w_aam_run_mask};
  assign w_aam_pfx[0] = {w_aam_ones, 1'b1};
  generate
    for (genvar lv = 0; lv < 6; lv++) begin : gen_aam_pfx
      // Prefix level lv: AND with the value 2^lv bits lower (Kogge-Stone).
      assign w_aam_pfx[lv+1] = w_aam_pfx[lv] & {w_aam_pfx[lv][63-(2**lv):0], {(2**lv){1'b1}}};
    end
  endgenerate
  // Incremented address: toggle the bits whose carry-in is 1, at or above aamsize.
  assign w_aam_addr_nxt = w_aam_addr ^ (w_aam_pfx[6] & ~{61'd0, w_aam_run_mask});

  // Data words (MEM-003): DMI write while idle, hart byte writes (the hart wins, section 10.4),
  // and the Access Memory post-increment; cleared by RST-SOFT-DM.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_data
    if (!i_rst_n_dm) begin
      reg_data <= '0;
    end else if (w_soft) begin
      reg_data <= '0;
    end else begin
      for (int k = 0; k < LPARA_DATACOUNT; k++) begin
        if (w_data_hit[k] && w_dmi_wr && !w_busy)
          reg_data[k] <= w_req_wdata;
        if (i_mem_data_we[k]) begin
          for (int b = 0; b < 4; b++) begin
            if (i_mem_data_wstrb[((PARA_DMEM_WR_SPLIT != 0) ? 0 : 4 * k) + b])
              reg_data[k][8*b +: 8] <= i_mem_data_wdata[((PARA_DMEM_WR_SPLIT != 0) ? 0 : 32 * k) +
                                                        8*b +: 8];
          end
        end
        if (w_aam_inc && (PARA_XLEN == 64) && (k == 2))
          reg_data[k] <= w_aam_addr_nxt[31:0];
        if (w_aam_inc && (PARA_XLEN == 64) && (k == 3))
          reg_data[k] <= w_aam_addr_nxt[63:32];
        if (w_aam_inc && (PARA_XLEN == 32) && (k == 1))
          reg_data[k] <= w_aam_addr_nxt[31:0];
      end
    end
  end

  // Program buffer words (MEM-002): DMI write while idle; cleared by RST-SOFT-DM.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_progbuf
    if (!i_rst_n_dm) begin
      reg_progbuf <= '0;
    end else if (w_soft) begin
      reg_progbuf <= '0;
    end else begin
      for (int k = 0; k < PARA_PROGBUF_SIZE; k++) begin
        if (w_pb_hit[k] && w_dmi_wr && !w_busy)
          reg_progbuf[k] <= w_req_wdata;
      end
    end
  end

  // Padded data and program buffer words for the DMI read multiplexer (COM-12).
  generate
    for (genvar g_d = 0; g_d < 4; g_d++) begin : gen_data_pad
      if (g_d < LPARA_DATACOUNT) begin : gen_word
        // Implemented data word.
        assign w_data_pad[g_d] = reg_data[g_d];
      end else begin : gen_none
        // Data word above datacount reads 0.
        assign w_data_pad[g_d] = 32'd0;
      end
    end
    for (genvar g_p = 0; g_p < 16; g_p++) begin : gen_pb_pad
      if (g_p < PARA_PROGBUF_SIZE) begin : gen_word
        // Implemented program buffer word.
        assign w_pb_pad[g_p] = reg_progbuf[g_p];
      end else begin : gen_none
        // Program buffer word above progbufsize reads 0.
        assign w_pb_pad[g_p] = 32'd0;
      end
    end
  endgenerate

  // Timeout registers custom0 and custom1 (DEC-007): reset 0xFFFF_FFFF, kept by RST-SOFT-DM.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_custom
    if (!i_rst_n_dm) begin
      reg_custom0 <= LPARA_TIMEOUT_RST;
      reg_custom1 <= LPARA_TIMEOUT_RST;
    end else begin
      if (w_dmi_wr && (w_req_addr == LPARA_A_CUSTOM0[6:0]) && w_acc)
        reg_custom0 <= w_req_wdata;
      if (w_dmi_wr && (w_req_addr == LPARA_A_CUSTOM1[6:0]) && w_acc)
        reg_custom1 <= w_req_wdata;
    end
  end

  // ---------------------------------------------------------------------------------------------
  // Authentication port (MF-06)
  // ---------------------------------------------------------------------------------------------

  // authdata access: PARA_AUTH_EN = 1 and the gate open, also before authentication.
  assign w_auth_port = (PARA_AUTH_EN != 0) & i_sec_gate & (w_req_addr == LPARA_A_AUTHDATA[6:0]);

  // Authentication strobes (REQ-SEC-004): a DMI write pulses o_auth_wr_valid with the data, a DMI
  // read pulses o_auth_rd_valid after it took i_auth_rd_data.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_auth
    if (!i_rst_n_dm) begin
      reg_auth_wr_valid <= 1'b0;
      reg_auth_wr_data <= '0;
      reg_auth_rd_valid <= 1'b0;
    end else begin
      reg_auth_wr_valid <= w_dmi_wr & w_auth_port;
      reg_auth_rd_valid <= w_dmi_rd & w_auth_port;
      // The word is driven only in the strobe cycle and is 0 otherwise (BUG-023, TOP section 18).
      if (w_dmi_wr && w_auth_port)
        reg_auth_wr_data <= w_req_wdata;
      else
        reg_auth_wr_data <= '0;
    end
  end

  // ---------------------------------------------------------------------------------------------
  // SBA front end (MF-05)
  // ---------------------------------------------------------------------------------------------
  generate
    if (PARA_SBA_EN != 0) begin : gen_sba
      logic                       reg_sbbusyerror;
      logic                       reg_sbreadonaddr;
      logic [2:0]                 reg_sbaccess;
      logic                       reg_sbautoinc;
      logic                       reg_sbreadondata;
      logic [2:0]                 reg_sberror;
      logic [63:0]                reg_sbaddr;
      logic [63:0]                reg_sbdata;
      logic                       reg_sb_wr;
      logic                       reg_sberr_nz_d;
      logic                       w_sb_acc;
      logic                       w_sb_noerr;
      logic                       w_wr_addr0;
      logic                       w_wr_addr1;
      logic                       w_wr_data0;
      logic                       w_wr_data1;
      logic                       w_rd_data0;
      logic                       w_sb_req;
      logic                       w_sb_req_wr;
      logic [PARA_AXI_ADDR_W-1:0] w_sb_addr_now;
      logic [63:0]                w_sb_data_now;
      logic                       w_size_bad;
      logic                       w_align_bad;
      logic                       w_sb_start;
      logic [2:0]                 w_sb_lowmask;
      logic [62:0]                w_sb_ones;
      logic [6:0][63:0]           w_sb_pfx;
      logic [63:0]                w_sb_addr_inc;
      logic [2:0]                 w_sb_run_mask;
      logic [2:0]                 reg_sb_size;
      logic                       reg_sb_inc;

      // SBA register accesses with full access; an access while sbbusy sets sbbusyerror.
      assign w_sb_acc = w_dmi_acc & w_acc &
                        ((w_req_addr == LPARA_A_SBADDRESS0[6:0]) |
                         (w_req_addr == LPARA_A_SBADDRESS1[6:0]) |
                         (w_req_addr == LPARA_A_SBDATA0[6:0]) | (w_req_addr == LPARA_A_SBDATA1[6:0]));
      // No SBA error pending: a request may start only then.
      assign w_sb_noerr = ~reg_sbbusyerror & (reg_sberror == 3'd0);

      // Accepted register writes and the sbdata0 read, all while not busy.
      assign w_wr_addr0 = w_dmi_wr & w_acc & ~i_sba_busy & (w_req_addr == LPARA_A_SBADDRESS0[6:0]);
      assign w_wr_addr1 = w_dmi_wr & w_acc & ~i_sba_busy & (w_req_addr == LPARA_A_SBADDRESS1[6:0]) &
                          (PARA_AXI_ADDR_W > 32);
      // Writes of sbdata0 (starts a write) and sbdata1 (64-bit bus only).
      assign w_wr_data0 = w_dmi_wr & w_acc & ~i_sba_busy & (w_req_addr == LPARA_A_SBDATA0[6:0]);
      assign w_wr_data1 = w_dmi_wr & w_acc & ~i_sba_busy & (w_req_addr == LPARA_A_SBDATA1[6:0]) &
                          (PARA_AXI_DATA_W == 64);
      // Read of sbdata0 (starts a read with sbreadondata).
      assign w_rd_data0 = w_dmi_rd & w_acc & ~i_sba_busy & (w_req_addr == LPARA_A_SBDATA0[6:0]);

      // Access request (OP-013, OP-014): read on a write of sbaddress0 with sbreadonaddr or on a
      // read of sbdata0 with sbreadondata; write on a write of sbdata0; only without an error.
      assign w_sb_req_wr = w_wr_data0;
      assign w_sb_req = w_sb_noerr & ((w_wr_addr0 & reg_sbreadonaddr) |
                                      (w_rd_data0 & reg_sbreadondata) | w_wr_data0);

      // Address and data of the access, including the word written in this cycle.
      assign w_sb_addr_now = PARA_AXI_ADDR_W'(w_wr_addr0 ? {reg_sbaddr[63:32], w_req_wdata} :
                                                           reg_sbaddr);
      assign w_sb_data_now = w_wr_data0 ? {reg_sbdata[63:32], w_req_wdata} : reg_sbdata;

      // Size and alignment checks (REQ-FUNC-021): sizes 8 to 32 bits, 64 bits with a 64-bit bus.
      assign w_size_bad = (reg_sbaccess > ((PARA_AXI_DATA_W == 64) ? 3'd3 : 3'd2));
      // Byte-offset bits below the access size: 2^sbaccess - 1 for sizes 0 to 3, all ones above
      // (written as a decode, same value as (1 << sbaccess) - 1 on 3 bits).
      assign w_sb_lowmask = {reg_sbaccess[2] | (&reg_sbaccess[1:0]), |reg_sbaccess[2:1], |reg_sbaccess};
      assign w_align_bad = |(w_sb_addr_now[2:0] & w_sb_lowmask);
      assign w_sb_start = w_sb_req & ~w_size_bad & ~w_align_bad;

      // Auto-increment (DP-007): sbaddress + 2^sbaccess as a prefix incrementer of 6 AND levels,
      // so that the path stays within FREQ-001 (a generic '+' maps to a ripple carry chain).
      // Bit i toggles when every bit from sbaccess to i-1 is 1; the bits below sbaccess are forced
      // to 1 in w_sb_ones (bit 63 has no carry-out use) and never toggle (the access is
      // aligned, REQ-FUNC-021). The size is the one the access started with (BUG-039).
      assign w_sb_run_mask = {reg_sb_size[2] | (&reg_sb_size[1:0]), |reg_sb_size[2:1], |reg_sb_size};
      // Address with the bits below the access size set.
      assign w_sb_ones = reg_sbaddr[62:0] | {60'd0, w_sb_run_mask};
      assign w_sb_pfx[0] = {w_sb_ones, 1'b1};
      for (genvar lv = 0; lv < 6; lv++) begin : gen_sb_pfx
        // Prefix level lv: AND with the value 2^lv bits lower (Kogge-Stone).
        assign w_sb_pfx[lv+1] = w_sb_pfx[lv] & {w_sb_pfx[lv][63-(2**lv):0], {(2**lv){1'b1}}};
      end
      // Incremented address: toggle the bits whose carry-in is 1, at or above sbaccess.
      assign w_sb_addr_inc = reg_sbaddr ^ (w_sb_pfx[6] & ~{61'd0, w_sb_run_mask});

      // SBA registers (REF-001 3.14.22 to 3.14.28): sbcs fields with write-1-to-clear errors,
      // sbaddress and sbdata; the result of an access updates sbdata (read), sberror and the
      // auto-incremented address; reset by RST-SOFT-DM.
      always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_sba
        if (!i_rst_n_dm) begin
          reg_sbbusyerror <= 1'b0;
          reg_sbreadonaddr <= 1'b0;
          reg_sbaccess <= 3'd2;
          reg_sbautoinc <= 1'b0;
          reg_sbreadondata <= 1'b0;
          reg_sberror <= '0;
          reg_sbaddr <= '0;
          reg_sbdata <= '0;
          reg_sb_wr <= 1'b0;
          reg_sb_size <= 3'd2;
          reg_sb_inc <= 1'b0;
          reg_sberr_nz_d <= 1'b0;
        end else if (w_soft) begin
          reg_sbbusyerror <= 1'b0;
          reg_sbreadonaddr <= 1'b0;
          reg_sbaccess <= 3'd2;
          reg_sbautoinc <= 1'b0;
          reg_sbreadondata <= 1'b0;
          reg_sberror <= '0;
          reg_sbaddr <= '0;
          reg_sbdata <= '0;
          reg_sb_wr <= 1'b0;
          reg_sb_size <= 3'd2;
          reg_sb_inc <= 1'b0;
          reg_sberr_nz_d <= 1'b0;
        end else begin
          reg_sberr_nz_d <= (reg_sberror != 3'd0);
          if (w_dmi_wr && w_acc && (w_req_addr == LPARA_A_SBCS[6:0])) begin
            reg_sbreadonaddr <= w_req_wdata[20];
            reg_sbaccess <= w_req_wdata[19:17];
            reg_sbautoinc <= w_req_wdata[16];
            reg_sbreadondata <= w_req_wdata[15];
          end
          // sbbusyerror: set by an access while busy, cleared by writing 1.
          if (w_sb_acc && i_sba_busy)
            reg_sbbusyerror <= 1'b1;
          else if (w_dmi_wr && w_acc && (w_req_addr == LPARA_A_SBCS[6:0]) && w_req_wdata[22])
            reg_sbbusyerror <= 1'b0;
          // sberror: result error, then check errors, then write-1-to-clear.
          casez ({i_sba_done & (i_sba_err != 3'd0), w_sb_req & w_size_bad,
                  w_sb_req & w_align_bad, w_dmi_wr & w_acc & (w_req_addr == LPARA_A_SBCS[6:0])})
            4'b1???: reg_sberror <= i_sba_err;
            4'b01??: reg_sberror <= LPARA_SBERR_SIZE[2:0];
            4'b001?: reg_sberror <= LPARA_SBERR_ALIGN[2:0];
            4'b0001: reg_sberror <= reg_sberror & ~w_req_wdata[14:12];
            default: reg_sberror <= reg_sberror;
          endcase
          // Address: DMI writes, then the auto-increment after a successful access.
          if (w_wr_addr0)
            reg_sbaddr[31:0] <= w_req_wdata;
          if (w_wr_addr1)
            reg_sbaddr[63:32] <= w_req_wdata;
          if (i_sba_done && (i_sba_err == 3'd0) && reg_sb_inc)
            reg_sbaddr <= w_sb_addr_inc;
          // Data: DMI writes, then the read result (sbdata1 only for a 64-bit read).
          if (w_wr_data0)
            reg_sbdata[31:0] <= w_req_wdata;
          if (w_wr_data1)
            reg_sbdata[63:32] <= w_req_wdata;
          if (i_sba_done && (i_sba_err == 3'd0) && !reg_sb_wr) begin
            reg_sbdata[31:0] <= i_sba_rdata[31:0];
            if (reg_sb_size == 3'd3)
              reg_sbdata[63:32] <= i_sba_rdata[63:32];
          end
          // Direction, size and auto-increment of the running access: a later sbcs write must not
          // change its completion (BUG-039).
          if (w_sb_start) begin
            reg_sb_wr <= w_sb_req_wr;
            reg_sb_size <= reg_sbaccess;
            reg_sb_inc <= reg_sbautoinc;
          end
        end
      end

      // Register read values (REF-001 3.14.22): sbversion 1, sbasize PARA_AXI_ADDR_W, access
      // sizes 8, 16, 32 and 64 with a 64-bit bus.
      assign w_sbbusy = i_sba_busy;
      assign w_sbcs = {3'd1, 6'd0, reg_sbbusyerror, i_sba_busy, reg_sbreadonaddr, reg_sbaccess,
                       reg_sbautoinc, reg_sbreadondata, reg_sberror, PARA_AXI_ADDR_W[6:0], 1'b0,
                       (PARA_AXI_DATA_W == 64), 3'b111};
      // Read values of sbaddress0/1 and sbdata0/1; the upper words read 0 when not implemented.
      assign w_sbaddr0 = reg_sbaddr[31:0];
      assign w_sbaddr1 = (PARA_AXI_ADDR_W > 32) ? reg_sbaddr[63:32] : 32'd0;
      assign w_sbdata0 = reg_sbdata[31:0];
      assign w_sbdata1 = (PARA_AXI_DATA_W == 64) ? reg_sbdata[63:32] : 32'd0;

      // SBA command outputs; sberr event when sberror leaves 0 (REQ-SEC-006 path to u_sec).
      assign o_sba_start = w_sb_start;
      assign o_sba_wr = w_sb_req_wr;
      assign o_sba_size = reg_sbaccess;
      assign o_sba_addr = w_sb_addr_now;
      assign o_sba_wdata = w_sb_data_now;
      assign o_sec_sberr_evt = (reg_sberror != 3'd0) & ~reg_sberr_nz_d;
    end else begin : gen_no_sba
      // No SBA: the registers read 0 and the command outputs stay idle.
      assign w_sbbusy = 1'b0;
      assign w_sbcs = 32'd0;
      assign w_sbaddr0 = 32'd0;
      assign w_sbaddr1 = 32'd0;
      assign w_sbdata0 = 32'd0;
      assign w_sbdata1 = 32'd0;
      assign o_sba_start = 1'b0;
      assign o_sba_wr = 1'b0;
      assign o_sba_size = 3'd0;
      assign o_sba_addr = '0;
      assign o_sba_wdata = 64'd0;
      assign o_sec_sberr_evt = 1'b0;
    end
  endgenerate

  // ---------------------------------------------------------------------------------------------
  // DMI read multiplexer (DP-001)
  // ---------------------------------------------------------------------------------------------

  // Register read values of TOP 10.2; unimplemented addresses read 0 (REQ-ERR-001).
  always_comb begin : p_com_rd_mux
    w_rd_mux = 32'd0;
    casez (w_req_addr)
      7'b000_01??, 7'b000_10??, 7'b000_11??:
        w_rd_mux = (w_req_addr[6:2] == 5'b000_01) ? w_data_pad[w_req_addr[1:0]] : 32'd0;
      LPARA_A_DMCONTROL[6:0]:
        w_rd_mux = {2'b00, |(reg_hartrst & w_sel_cur), 2'b00, reg_hasel, reg_hartsel, 14'd0,
                    reg_ndmreset, reg_dmactive};
      LPARA_A_HARTINFO[6:0]:
        w_rd_mux = {8'd0, 4'd0, 3'd0, 1'b1, LPARA_DATACOUNT[3:0], LPARA_DATA_ADDR[11:0]};
      LPARA_A_HAWINDOW[6:0]:
        w_rd_mux = 32'(reg_hawindow);
      LPARA_A_ABSTRACTCS[6:0]:
        w_rd_mux = {3'd0, PARA_PROGBUF_SIZE[4:0], 11'd0, w_busy, 1'b0, reg_cmderr, 4'd0,
                    LPARA_DATACOUNT[3:0]};
      LPARA_A_ABSTRACTAUTO[6:0]:
        w_rd_mux = {reg_auto_pb, 4'd0, reg_auto_data};
      7'b010_????:
        w_rd_mux = w_pb_pad[w_req_addr[3:0]];
      LPARA_A_DMCS2[6:0]:
        w_rd_mux = w_dmcs2;
      LPARA_A_SBCS[6:0]:
        w_rd_mux = w_sbcs;
      LPARA_A_SBADDRESS0[6:0]:
        w_rd_mux = w_sbaddr0;
      LPARA_A_SBADDRESS1[6:0]:
        w_rd_mux = w_sbaddr1;
      LPARA_A_SBDATA0[6:0]:
        w_rd_mux = w_sbdata0;
      LPARA_A_SBDATA1[6:0]:
        w_rd_mux = w_sbdata1;
      LPARA_A_HALTSUM0[6:0]:
        w_rd_mux = reg_haltsum0;
      LPARA_A_CUSTOM0[6:0]:
        w_rd_mux = reg_custom0;
      LPARA_A_CUSTOM1[6:0]:
        w_rd_mux = reg_custom1;
      default:
        w_rd_mux = 32'd0;
    endcase
  end

  // Gated read data (REQ-SEC-001): dmstatus always; dmcontrol shows only dmactive and authdata
  // returns the engine data without authentication; every other register needs w_auth.
  always_comb begin : p_com_rd_gate
    w_rd_data = 32'd0;
    casez ({(w_req_addr == LPARA_A_DMSTATUS[6:0]), (w_req_addr == LPARA_A_AUTHDATA[6:0]), w_auth})
      3'b1??:  w_rd_data = {7'd0, i_sec_ndmrst_pending, 1'b0, 1'b1, 2'd0, reg_sum, w_auth,
                            (PARA_AUTH_EN != 0) & i_auth_busy, 1'b1, 1'b0,
                            LPARA_DM_VERSION[3:0]};
      3'b01?:  w_rd_data = w_auth_port ? i_auth_rd_data : 32'd0;
      3'b001:  w_rd_data = w_rd_mux;
      default: w_rd_data = (w_req_addr == LPARA_A_DMCONTROL[6:0]) ? {31'd0, reg_dmactive} : 32'd0;
    endcase
  end

  // ---------------------------------------------------------------------------------------------
  // Output mapping
  // ---------------------------------------------------------------------------------------------

  // DMI response, hart and system control, authentication strobes.
  assign o_dmi_resp_req = reg_resp_req;
  assign o_dmi_resp_data = reg_resp_data;
  assign o_ctrl_hart_debug_req = reg_dbg_req;
  assign o_ctrl_hart_rst_req = reg_hartrst;
  assign o_ctrl_ndmreset = reg_ndmreset;
  assign o_auth_wr_valid = reg_auth_wr_valid;
  assign o_auth_wr_data = reg_auth_wr_data;
  assign o_auth_rd_valid = reg_auth_rd_valid;

  // Security and status to u_sec.
  assign o_sec_dmactive = reg_dmactive;
  assign o_sec_auth_ok = w_auth;
  assign o_sec_any_halt = |reg_halted;
  assign o_sec_sba_busy = w_sbbusy;

  // Debug memory images to u_dm_mem.
  assign o_mem_flag_go = reg_flag_go;
  assign o_mem_flag_resume = reg_flag_resume;
  assign o_mem_whereto = reg_whereto;
  assign o_mem_abscmd = reg_abscmd;
  assign o_mem_progbuf = reg_progbuf;
  assign o_mem_data = reg_data;

  // SBA timeout and abort (drain at dmactive = 0).
  assign o_sba_timeout = reg_custom1;
  assign o_sba_abort = ~reg_dmactive;

endmodule
