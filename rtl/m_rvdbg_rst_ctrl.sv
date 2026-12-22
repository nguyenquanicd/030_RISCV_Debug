/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-13
 * Description  : Reset controller of the RISC-V debug system (module spec M06). The TCK reset is
 *                the AND of TRST* and the DM reset (RDC-001); the DMI reset is the DM reset
 *                released in CLK-TCK, so a TRST-only reset spares the DMI path (BUG-026); each
 *                reset is asserted asynchronously and released on the 2nd rising edge of its
 *                clock by m_vlsit_rst_sync; in scan mode the synchronizers are bypassed so that
 *                ATPG drives the resets directly (REQ-DFT-001). The AND gate and the bypass
 *                multiplexers are library cells, so this module is the dedicated wrapper of the
 *                reset-tree cells (R-062, RST-04).
 */
`timescale 1ns/1ps

module m_rvdbg_rst_ctrl #(
  // Synchronizer type of both reset synchronizers: 2 = one 2-flop cell (module spec M06 section 6)
  localparam logic [31:0] LPARA_RST_SYNC_TYPE = 32'd2
) (
  // Clocks
  input  wire  i_clk_tck,
  input  wire  i_clk_dm,

  // Reset inputs
  input  wire  i_rst_n_tck,
  input  wire  i_rst_n_dm,

  // DFT
  input  wire  i_dft_scan_mode,

  // Synchronized resets
  output logic o_rst_n_tck_sync,
  output logic o_rst_n_dmi_sync,
  output logic o_rst_n_dm_sync
);

  // Internal signal declarations
  logic w_rst_n_tck_comb;
  logic w_rst_n_tck_sync;
  logic w_rst_n_dmi_sync;
  logic w_rst_n_dm_sync;

  // TCK reset combine (MFN-02): the TCK domain is also reset by the DM reset, so a DM power-on
  // reset clears the TAP and the TCK half of the DMI crossing (RDC-001).
  VLSIT_CELL_AND2 u_dont_touch_rst_and_tck (
    .A (i_rst_n_tck),
    .B (i_rst_n_dm),
    .Z (w_rst_n_tck_comb)
  );

  // Reset synchronizers (MFN-01, MFN-02): asynchronous assertion, release on the 2nd rising edge
  // of the domain clock (PARA_RST_SYNC_TYPE = 2 is fixed by the module specification).
  m_vlsit_rst_sync #(
    .PARA_RST_SYNC_TYPE (LPARA_RST_SYNC_TYPE)
  ) u_rst_sync_tck (
    .i_clk_dst   (i_clk_tck),
    .i_rst_n_src (w_rst_n_tck_comb),
    .o_rst_n_dst (w_rst_n_tck_sync)
  );

  // DMI reset (BUG-026): the DM reset alone, released in CLK-TCK; it resets the DMI state of the
  // DTM and the TCK halves of both DMI crossings, which must stay in step with the DM halves.
  m_vlsit_rst_sync #(
    .PARA_RST_SYNC_TYPE (LPARA_RST_SYNC_TYPE)
  ) u_rst_sync_dmi (
    .i_clk_dst   (i_clk_tck),
    .i_rst_n_src (i_rst_n_dm),
    .o_rst_n_dst (w_rst_n_dmi_sync)
  );

  m_vlsit_rst_sync #(
    .PARA_RST_SYNC_TYPE (LPARA_RST_SYNC_TYPE)
  ) u_rst_sync_dm (
    .i_clk_dst   (i_clk_dm),
    .i_rst_n_src (i_rst_n_dm),
    .o_rst_n_dst (w_rst_n_dm_sync)
  );

  // Scan bypass (MFN-03): with i_dft_scan_mode = 1 each output is the unsynchronized reset, so the
  // resets are controllable from the reset pins during scan test without synchronizer delay.
  VLSIT_CELL_MUX2 u_dont_touch_rst_mux_tck (
    .I0 (w_rst_n_tck_sync),
    .I1 (w_rst_n_tck_comb),
    .S  (i_dft_scan_mode),
    .Z  (o_rst_n_tck_sync)
  );

  VLSIT_CELL_MUX2 u_dont_touch_rst_mux_dmi (
    .I0 (w_rst_n_dmi_sync),
    .I1 (i_rst_n_dm),
    .S  (i_dft_scan_mode),
    .Z  (o_rst_n_dmi_sync)
  );

  VLSIT_CELL_MUX2 u_dont_touch_rst_mux_dm (
    .I0 (w_rst_n_dm_sync),
    .I1 (i_rst_n_dm),
    .S  (i_dft_scan_mode),
    .Z  (o_rst_n_dm_sync)
  );

endmodule
