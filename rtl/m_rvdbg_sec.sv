/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-13
 * Description  : Security and SoC status block of the RISC-V debug system (module spec M05).
 *                Synchronizes the asynchronous inputs (CDC-003), forms the registered debug gate
 *                from the life-cycle enable, the sticky software lock, the gate alarm and scan
 *                mode, decodes the authentication result, counts authentication failures,
 *                builds the four debug events and the interrupt, and drives the CSR status
 *                fields. PARA_GATE_HARDEN = 1 builds the fault-injection hardened gate of
 *                DEC-022: 4-bit enable, authentication and lock codes, complementary gate
 *                registers fed by duplicated comparators, and a sticky alarm. The duplicated
 *                registers and comparators need dont_touch in synthesis (TOP section 14.3).
 *                Set-only registers cleared by RST-DM alone (R-100 c): the software lock
 *                (REQ-SEC-003, DEC-008) and the gate alarm (REQ-SEC-008).
 */
`timescale 1ns/1ps

module m_rvdbg_sec #(
  // Parameter Description: number of harts connected to the DM; one status synchronizer pair
  // per hart.
  // Parameter values: 1 to 32; default is 4.
  // Parameter unit: count
  parameter logic [31:0] PARA_HART_NUM = 32'd4,
  // Parameter Description: number of external trigger inputs; 0 builds no trigger synchronizer
  // and ties o_sec_ext_trigger to 0.
  // Parameter values: 0 to 16; default is 2.
  // Parameter unit: count
  parameter logic [31:0] PARA_EXT_TRIGGER_NUM = 32'd2,
  // Parameter Description: 1 builds the failed-attempt counter and the auerr event of i_auth_fail;
  // 0 ties the counter to 0 and ignores i_auth_fail.
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_AUTH_EN = 32'd0,
  // Parameter Description: 1 builds the fault-injection hardened gate (DEC-022): 4-bit enable and
  // authentication codes, 4-bit lock code, complementary gate registers and the sticky alarm.
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_GATE_HARDEN = 32'd0,
  localparam logic [31:0] LPARA_EXT_TRIGGER_W = (PARA_EXT_TRIGGER_NUM > 32'd0) ?
                                                PARA_EXT_TRIGGER_NUM : 32'd1,
  localparam logic [31:0] LPARA_GATE_W = (PARA_GATE_HARDEN == 32'd1) ? 32'd4 : 32'd1,
  localparam logic [31:0] LPARA_GATE_OPEN = (PARA_GATE_HARDEN == 32'd1) ? 32'hA : 32'h1,
  localparam logic [31:0] LPARA_LOCK_FREE = (PARA_GATE_HARDEN == 32'd1) ? 32'h5 : 32'h0,
  localparam logic [31:0] LPARA_LOCK_SET = (PARA_GATE_HARDEN == 32'd1) ? 32'h0 : 32'h1,
  localparam logic [31:0] LPARA_SYNC_TYPE = 32'd2,
  localparam logic [31:0] LPARA_SYNC_RST_VAL = 32'd0,
  localparam logic [31:0] LPARA_FAIL_CNT_MAX = 32'h0000_FFFF
) (
  // Clock and reset
  input  wire                            i_clk_dm,
  input  wire                            i_rst_n_dm,

  // Life-cycle enable, authentication result and DFT
  input  wire  [LPARA_GATE_W-1:0]        i_ctrl_debug_en,
  input  wire  [LPARA_GATE_W-1:0]        i_auth_ok,
  input  wire                            i_auth_fail,
  input  wire                            i_dft_scan_mode,

  // Asynchronous SoC status and trigger inputs
  input  wire  [PARA_HART_NUM-1:0]       i_sts_hart_in_rst,
  input  wire  [PARA_HART_NUM-1:0]       i_sts_hart_unavailable,
  input  wire                            i_sts_ndmreset_pending,
  input  wire  [LPARA_EXT_TRIGGER_W-1:0] i_ctrl_ext_trigger,

  // Interrupt and alarm
  output logic                           o_int_rvdbg,
  output logic                           o_sec_alarm,

  // Gate and synchronized status to u_dm_ctrl
  output logic                           o_sec_gate,
  output logic                           o_sec_auth_dec,
  output logic [PARA_HART_NUM-1:0]       o_sec_hart_in_rst,
  output logic [PARA_HART_NUM-1:0]       o_sec_hart_unavail,
  output logic                           o_sec_ndmrst_pending,
  output logic [LPARA_EXT_TRIGGER_W-1:0] o_sec_ext_trigger,

  // Status and events from u_dm_ctrl
  input  wire                            i_sec_dmactive,
  input  wire                            i_sec_auth_ok,
  input  wire                            i_sec_any_halt,
  input  wire                            i_sec_sba_busy,
  input  wire                            i_sec_sberr_evt,

  // CSR lock, interrupt raw, enable and injection fields
  input  wire                            i_lock_set,
  input  wire                            i_irq_raw_conn,
  input  wire                            i_irq_raw_disc,
  input  wire                            i_irq_raw_auerr,
  input  wire                            i_irq_raw_sberr,
  input  wire                            i_irq_en_conn,
  input  wire                            i_irq_en_disc,
  input  wire                            i_irq_en_auerr,
  input  wire                            i_irq_en_sberr,
  input  wire                            i_irq_inj_conn,
  input  wire                            i_irq_inj_disc,
  input  wire                            i_irq_inj_auerr,
  input  wire                            i_irq_inj_sberr,

  // CSR interrupt event loads and status
  output logic                           o_irq_we_conn,
  output logic                           o_irq_we_disc,
  output logic                           o_irq_we_auerr,
  output logic                           o_irq_we_sberr,
  output logic                           o_irq_sts_conn,
  output logic                           o_irq_sts_disc,
  output logic                           o_irq_sts_auerr,
  output logic                           o_irq_sts_sberr,

  // CSR status fields
  output logic                           o_sts_dbg_en,
  output logic                           o_sts_sw_lock,
  output logic                           o_sts_dm_active,
  output logic                           o_sts_auth_ok,
  output logic                           o_sts_any_halt,
  output logic                           o_sts_sba_busy,
  output logic                           o_sts_gate_alarm,
  output logic [15:0]                    o_auth_fail_cnt
);

  // Internal signal declarations
  logic [LPARA_GATE_W-1:0] w_debug_en_sync;
  logic                    w_en_open;
  logic                    w_locked;
  logic                    w_gate_alarm;
  logic                    w_gate_open;
  logic [LPARA_GATE_W-1:0] reg_sw_lock;
  logic                    reg_gate;
  logic                    reg_dmactive_d;
  logic                    reg_inj_conn_d;
  logic                    reg_inj_disc_d;
  logic                    reg_inj_auerr_d;
  logic                    reg_inj_sberr_d;
  logic                    reg_int_rvdbg;
  logic                    w_auth_fail_en;
  logic                    w_irq_sts_conn;
  logic                    w_irq_sts_disc;
  logic                    w_irq_sts_auerr;
  logic                    w_irq_sts_sberr;

  // Enable decode (MFN-02, REQ-SEC-007): debug is permitted only by the open code of the
  // synchronized enable; it is built in gen_harden (two consecutive samples, BUG-028) and in
  // gen_no_harden (one sample).

  // Lock decode (MFN-03): any lock code other than the unlocked code counts as locked, so a
  // corrupted code also closes the gate.
  assign w_locked = (reg_sw_lock != LPARA_LOCK_FREE[LPARA_GATE_W-1:0]);

  // Authentication decode (MFN-06): combinational, authenticated only with the open code.
  assign o_sec_auth_dec = (i_auth_ok == LPARA_GATE_OPEN[LPARA_GATE_W-1:0]);

  // Debug gate comparator A (MFN-02): enable open, not locked, no alarm, not in scan mode.
  always_comb begin : p_com_gate_open
    w_gate_open = w_en_open & ~w_locked & ~w_gate_alarm & ~i_dft_scan_mode;
  end

  // Software lock (MFN-03, DEC-008): the lock code loads the locked code at the lock write and
  // holds it otherwise; only RST-DM restores the unlocked code (set-only by specification).
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_sw_lock
    if (!i_rst_n_dm)
      reg_sw_lock <= LPARA_LOCK_FREE[LPARA_GATE_W-1:0];
    else if (i_lock_set)
      reg_sw_lock <= LPARA_LOCK_SET[LPARA_GATE_W-1:0];
  end

  // Debug gate register (MFN-02): registered so that the gate is effective 2 cycles after the
  // APB lock write (FEAT-013); 0 at reset, so the gate is closed until the enable is synchronized.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_gate
    if (!i_rst_n_dm)
      reg_gate <= 1'b0;
    else
      reg_gate <= w_gate_open;
  end

  // Hardened gate checker (MFN-07, DEC-022): the complement register is fed by its own copy of
  // the gate comparator; a pair that is not complementary or a lock code that is neither the
  // unlocked nor the locked code sets the alarm one cycle later; the alarm closes the gate
  // through w_gate_alarm and stays set until RST-DM (REQ-SEC-008). The gate output is the AND of
  // the pair and the inverted alarm, so a fault of either register or a set alarm closes it
  // (BUG-027).
  if (PARA_GATE_HARDEN == 32'd1) begin : gen_harden
    logic                    w_gate_open_dup;
    logic                    w_lock_bad;
    logic                    reg_gate_n;
    logic                    reg_gate_alarm;
    logic [LPARA_GATE_W-1:0] reg_debug_en_d;

    // Delayed enable sample (BUG-028, REQ-SEC-007): the bits of the enable code are synchronized
    // one by one, so a code change can show any mix of old and new bits for one cycle; the open
    // code must be seen in two consecutive cycles, so such a mix never opens the gate.
    always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_debug_en_d
      if (!i_rst_n_dm)
        reg_debug_en_d <= '0;
      else
        reg_debug_en_d <= w_debug_en_sync;
    end

    // Enable decode A: open code in the synchronized and in the delayed sample.
    assign w_en_open = (w_debug_en_sync == LPARA_GATE_OPEN[LPARA_GATE_W-1:0]) &
                       (reg_debug_en_d == LPARA_GATE_OPEN[LPARA_GATE_W-1:0]);

    // Duplicated gate comparator B: the same function as comparator A from separate logic.
    always_comb begin : p_com_gate_dup
      w_gate_open_dup = (w_debug_en_sync == LPARA_GATE_OPEN[LPARA_GATE_W-1:0]) &
                        (reg_debug_en_d == LPARA_GATE_OPEN[LPARA_GATE_W-1:0]) &
                        (reg_sw_lock == LPARA_LOCK_FREE[LPARA_GATE_W-1:0]) &
                        ~reg_gate_alarm & ~i_dft_scan_mode;
    end

    // Lock code check: only the unlocked and the locked codes are legal.
    always_comb begin : p_com_lock_check
      w_lock_bad = (reg_sw_lock != LPARA_LOCK_FREE[LPARA_GATE_W-1:0]) &
                   (reg_sw_lock != LPARA_LOCK_SET[LPARA_GATE_W-1:0]);
    end

    // Complement gate register: reset 1, the complement of reg_gate.
    always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_gate_n
      if (!i_rst_n_dm)
        reg_gate_n <= 1'b1;
      else
        reg_gate_n <= ~w_gate_open_dup;
    end

    // Sticky alarm: set by a non-complementary pair or a bad lock code, cleared by RST-DM only.
    always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_gate_alarm
      if (!i_rst_n_dm)
        reg_gate_alarm <= 1'b0;
      else if ((reg_gate == reg_gate_n) || w_lock_bad)
        reg_gate_alarm <= 1'b1;
    end

    // The alarm register closes the gate and drives the alarm outputs.
    assign w_gate_alarm = reg_gate_alarm;

    // Gate output (BUG-027, REQ-SEC-008): open only with a complementary pair and no alarm.
    assign o_sec_gate = reg_gate & ~reg_gate_n & ~reg_gate_alarm;
  end else begin : gen_no_harden
    // Enable decode: one sample of the synchronized 1-bit enable.
    assign w_en_open = (w_debug_en_sync == LPARA_GATE_OPEN[LPARA_GATE_W-1:0]);

    // Without hardening the alarm does not exist and reads 0 (DEC-022).
    assign w_gate_alarm = 1'b0;

    // Gate output: the single gate register.
    assign o_sec_gate = reg_gate;
  end

  // Enable synchronizers (MFN-01, CDC-003): one library 2-flop cell with reset value 0 per enable
  // bit (LPARA_SYNC_TYPE, LPARA_SYNC_RST_VAL); every synchronizer of this module uses this cell.
  for (genvar gen_idx = 0; gen_idx < LPARA_GATE_W; gen_idx++) begin : gen_sync_en
    m_vlsit_afifo_cell_sync #(
      .PARA_AFIFO_CELL_RST_VAL (LPARA_SYNC_RST_VAL),
      .PARA_AFIFO_CELL_TYPE    (LPARA_SYNC_TYPE)
    ) u_sync (
      .i_clk_dst   (i_clk_dm),
      .i_rst_n_dst (i_rst_n_dm),
      .i_d         (i_ctrl_debug_en[gen_idx]),
      .o_q         (w_debug_en_sync[gen_idx])
    );
  end

  // Hart status synchronizers (MFN-01): reset status and unavailable status of each hart.
  for (genvar gen_idx = 0; gen_idx < PARA_HART_NUM; gen_idx++) begin : gen_sync_hart
    m_vlsit_afifo_cell_sync #(
      .PARA_AFIFO_CELL_RST_VAL (LPARA_SYNC_RST_VAL),
      .PARA_AFIFO_CELL_TYPE    (LPARA_SYNC_TYPE)
    ) u_sync_rst (
      .i_clk_dst   (i_clk_dm),
      .i_rst_n_dst (i_rst_n_dm),
      .i_d         (i_sts_hart_in_rst[gen_idx]),
      .o_q         (o_sec_hart_in_rst[gen_idx])
    );

    m_vlsit_afifo_cell_sync #(
      .PARA_AFIFO_CELL_RST_VAL (LPARA_SYNC_RST_VAL),
      .PARA_AFIFO_CELL_TYPE    (LPARA_SYNC_TYPE)
    ) u_sync_unavail (
      .i_clk_dst   (i_clk_dm),
      .i_rst_n_dst (i_rst_n_dm),
      .i_d         (i_sts_hart_unavailable[gen_idx]),
      .o_q         (o_sec_hart_unavail[gen_idx])
    );
  end

  // ndmreset pending synchronizer (MFN-01).
  m_vlsit_afifo_cell_sync #(
    .PARA_AFIFO_CELL_RST_VAL (LPARA_SYNC_RST_VAL),
    .PARA_AFIFO_CELL_TYPE    (LPARA_SYNC_TYPE)
  ) u_sync_ndmrst (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_dst (i_rst_n_dm),
    .i_d         (i_sts_ndmreset_pending),
    .o_q         (o_sec_ndmrst_pending)
  );

  // External triggers (MFN-01, MWF-05-01): each input is synchronized, and the output pulses for
  // one cycle in the cycle where the synchronized level rises; the edge flop holds the previous
  // synchronized level. Without triggers the output is tied to 0.
  if (PARA_EXT_TRIGGER_NUM > 32'd0) begin : gen_trigger
    logic [LPARA_EXT_TRIGGER_W-1:0] w_trigger_sync;
    logic [LPARA_EXT_TRIGGER_W-1:0] reg_trigger_d;

    for (genvar gen_idx = 0; gen_idx < LPARA_EXT_TRIGGER_W; gen_idx++) begin : gen_sync_trig
      m_vlsit_afifo_cell_sync #(
        .PARA_AFIFO_CELL_RST_VAL (LPARA_SYNC_RST_VAL),
        .PARA_AFIFO_CELL_TYPE    (LPARA_SYNC_TYPE)
      ) u_sync (
        .i_clk_dst   (i_clk_dm),
        .i_rst_n_dst (i_rst_n_dm),
        .i_d         (i_ctrl_ext_trigger[gen_idx]),
        .o_q         (w_trigger_sync[gen_idx])
      );
    end

    // Edge flops of the synchronized triggers.
    always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_trigger
      if (!i_rst_n_dm)
        reg_trigger_d <= '0;
      else
        reg_trigger_d <= w_trigger_sync;
    end

    // One-cycle pulse at the rising edge of each synchronized trigger.
    assign o_sec_ext_trigger = w_trigger_sync & ~reg_trigger_d;
  end else begin : gen_no_trigger
    // No trigger: the output is tied to 0.
    assign o_sec_ext_trigger = '0;
  end

  // Failed-attempt counter (MFN-04, REQ-SEC-006): saturating 16-bit count of i_auth_fail, built
  // only with authentication; cleared by RST-DM only.
  if (PARA_AUTH_EN == 32'd1) begin : gen_auth_cnt
    logic [15:0] reg_auth_fail_cnt;

    // Count one per failure pulse and hold at 0xFFFF.
    always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_auth_cnt
      if (!i_rst_n_dm)
        reg_auth_fail_cnt <= '0;
      else if (i_auth_fail && (reg_auth_fail_cnt != LPARA_FAIL_CNT_MAX[15:0]))
        reg_auth_fail_cnt <= reg_auth_fail_cnt + 16'd1;
    end

    // Counter value to the CSR and the auerr event source.
    assign o_auth_fail_cnt = reg_auth_fail_cnt;
    assign w_auth_fail_en = i_auth_fail;
  end else begin : gen_no_auth_cnt
    // Without authentication the counter reads 0 and i_auth_fail is ignored.
    assign o_auth_fail_cnt = '0;
    assign w_auth_fail_en = 1'b0;
  end

  // Event edge flops (MFN-05): previous dmactive and previous injection levels.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_event
    if (!i_rst_n_dm) begin
      reg_dmactive_d <= 1'b0;
      reg_inj_conn_d <= 1'b0;
      reg_inj_disc_d <= 1'b0;
      reg_inj_auerr_d <= 1'b0;
      reg_inj_sberr_d <= 1'b0;
    end else begin
      reg_dmactive_d <= i_sec_dmactive;
      reg_inj_conn_d <= i_irq_inj_conn;
      reg_inj_disc_d <= i_irq_inj_disc;
      reg_inj_auerr_d <= i_irq_inj_auerr;
      reg_inj_sberr_d <= i_irq_inj_sberr;
    end
  end

  // Event loads (REQ-REG-002, WF-023): a one-cycle load of 1 into rvdbg_irq_raw in the cycle of
  // the event, so the raw bit is set one cycle after the event; an injection is the rising edge
  // of its rvdbg_irq_inj bit.
  assign o_irq_we_conn = (i_sec_dmactive & ~reg_dmactive_d) | (i_irq_inj_conn & ~reg_inj_conn_d);
  assign o_irq_we_disc = (~i_sec_dmactive & reg_dmactive_d) | (i_irq_inj_disc & ~reg_inj_disc_d);
  assign o_irq_we_auerr = w_auth_fail_en | (i_irq_inj_auerr & ~reg_inj_auerr_d);
  assign o_irq_we_sberr = i_sec_sberr_evt | (i_irq_inj_sberr & ~reg_inj_sberr_d);

  // Interrupt status (REQ-REG-003): raw AND enable per event.
  assign w_irq_sts_conn = i_irq_raw_conn & i_irq_en_conn;
  assign w_irq_sts_disc = i_irq_raw_disc & i_irq_en_disc;
  assign w_irq_sts_auerr = i_irq_raw_auerr & i_irq_en_auerr;
  assign w_irq_sts_sberr = i_irq_raw_sberr & i_irq_en_sberr;

  // Interrupt output (REQ-REG-003): registered OR of the four status bits; the gate alarm is not
  // an interrupt event (DEC-022).
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_int
    if (!i_rst_n_dm)
      reg_int_rvdbg <= 1'b0;
    else
      reg_int_rvdbg <= w_irq_sts_conn | w_irq_sts_disc | w_irq_sts_auerr | w_irq_sts_sberr;
  end

  // Output mapping: gate, alarm, interrupt status and CSR status fields (TOP 11.3).
  assign o_sec_alarm = w_gate_alarm;
  assign o_int_rvdbg = reg_int_rvdbg;
  assign o_irq_sts_conn = w_irq_sts_conn;
  assign o_irq_sts_disc = w_irq_sts_disc;
  assign o_irq_sts_auerr = w_irq_sts_auerr;
  assign o_irq_sts_sberr = w_irq_sts_sberr;
  assign o_sts_dbg_en = w_en_open & ~i_dft_scan_mode;
  assign o_sts_sw_lock = w_locked;
  assign o_sts_dm_active = i_sec_dmactive;
  assign o_sts_auth_ok = i_sec_auth_ok;
  assign o_sts_any_halt = i_sec_any_halt;
  assign o_sts_sba_busy = i_sec_sba_busy;
  assign o_sts_gate_alarm = w_gate_alarm;

endmodule
