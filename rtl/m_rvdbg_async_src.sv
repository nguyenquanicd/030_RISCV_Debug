/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-23
 * Description  : Source half of one asynchronous valid/ready channel of the debug wrapper.
 *                It adds the ready output to m_vlsit_ahs2_src: the word is launched when i_valid
 *                is high and the previous word was acknowledged, and o_ready is high for the one
 *                cycle after the launch. o_ready is derived from the request toggle only, so the
 *                acknowledge bit keeps a single synchronizer (no reconvergence).
 */
`timescale 1ns/1ps

module m_rvdbg_async_src #(
  // Parameter Description: width of the channel payload.
  // Parameter values: 1 to 1024; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_ASYNC_DATA_W = 32'd32,
  // Parameter Description: synchronizer cell of the handshake bit (m_vlsit_afifo_cell_sync).
  // Parameter values: 2, 3, or 4 flops; default is 2.
  // Parameter unit: count
  parameter logic [31:0] PARA_ASYNC_SYNC_TYPE = 32'd2
) (
  // Source clock and reset
  input  wire                          i_clk_src,
  input  wire                          i_rst_n_src,

  // Source channel: i_valid and i_data hold until o_ready
  input  wire                          i_valid,
  input  wire  [PARA_ASYNC_DATA_W-1:0] i_data,
  output logic                         o_ready,

  // Asynchronous channel: request toggle, stable payload, acknowledge toggle
  output logic                         o_cdc_req,
  output logic [PARA_ASYNC_DATA_W-1:0] o_cdc_data,
  input  wire                          i_cdc_ack
);

  // Internal signal declarations
  logic reg_req_d;
  logic w_tie;
  logic w_ack_data_nc;

  // Ready: high in the cycle after a launch, when the request toggle differs from its delayed
  // copy. The acknowledge needs at least two more source edges, so the held i_valid cannot
  // launch the same word twice.
  assign o_ready = o_cdc_req ^ reg_req_d;

  // Delayed request toggle: reset to 0 like the request toggle.
  always_ff @(posedge i_clk_src, negedge i_rst_n_src) begin : p_ff_req_d
    if (!i_rst_n_src)
      reg_req_d <= 1'b0;
    else
      reg_req_d <= o_cdc_req;
  end

  // Tie-off of the unused return payload.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (32'd1),
    .PARA_TIE_VALUE (32'd0)
  ) u_vlsit_tie (
    .o_tie (w_tie)
  );

  // Launch register, payload register and acknowledge synchronizer.
  m_vlsit_ahs2_src #(
    .PARA_AHS2_DATA_W     (PARA_ASYNC_DATA_W),
    .PARA_AHS2_ACK_DATA_W (32'd1),
    .PARA_AHS2_SYNC_TYPE  (PARA_ASYNC_SYNC_TYPE)
  ) u_vlsit_ahs2_src (
    .i_clk_src   (i_clk_src),
    .i_rst_n_src (i_rst_n_src),
    .i_req       (i_valid),
    .i_data      (i_data),
    .i_ack       (i_cdc_ack),
    .i_ack_data  (w_tie),
    .o_req       (o_cdc_req),
    .o_data      (o_cdc_data),
    .o_ack_data  (w_ack_data_nc)
  );

endmodule
