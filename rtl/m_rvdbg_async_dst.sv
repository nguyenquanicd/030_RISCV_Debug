/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-23
 * Description  : Destination half of one asynchronous valid/ready channel of the debug wrapper.
 *                It adds the valid output to m_vlsit_ahs2_dst: a word is captured while the output
 *                register is empty, and o_valid stays high until i_ready.
 */
`timescale 1ns/1ps

module m_rvdbg_async_dst #(
  // Parameter Description: width of the channel payload.
  // Parameter values: 1 to 1024; default is 32.
  // Parameter unit: bit
  parameter logic [31:0] PARA_ASYNC_DATA_W = 32'd32,
  // Parameter Description: synchronizer cell of the handshake bit (m_vlsit_afifo_cell_sync).
  // Parameter values: 2, 3, or 4 flops; default is 2.
  // Parameter unit: count
  parameter logic [31:0] PARA_ASYNC_SYNC_TYPE = 32'd2
) (
  // Destination clock and reset
  input  wire                          i_clk_dst,
  input  wire                          i_rst_n_dst,

  // Asynchronous channel: request toggle, stable payload, acknowledge toggle
  input  wire                          i_cdc_req,
  input  wire  [PARA_ASYNC_DATA_W-1:0] i_cdc_data,
  output logic                         o_cdc_ack,

  // Destination channel
  output logic                         o_valid,
  output logic [PARA_ASYNC_DATA_W-1:0] o_data,
  input  wire                          i_ready
);

  // Internal signal declarations
  logic reg_taken;
  logic w_empty;
  logic w_tie;
  logic w_ack_data_nc;

  // Valid: the acknowledge toggles when a word is captured, reg_taken when it is taken, so the
  // two bits differ while the output register holds a word. A new word is accepted when empty.
  assign o_valid = o_cdc_ack ^ reg_taken;
  assign w_empty = ~o_valid;

  // Taken toggle: follows the acknowledge toggle when the user takes the word.
  always_ff @(posedge i_clk_dst, negedge i_rst_n_dst) begin : p_ff_taken
    if (!i_rst_n_dst)
      reg_taken <= 1'b0;
    else
      reg_taken <= reg_taken ^ (o_valid & i_ready);
  end

  // Tie-off of the unused return payload.
  m_vlsit_tie #(
    .PARA_TIE_WIDTH (32'd1),
    .PARA_TIE_VALUE (32'd0)
  ) u_vlsit_tie (
    .o_tie (w_tie)
  );

  // Request synchronizer, capture register and acknowledge toggle.
  m_vlsit_ahs2_dst #(
    .PARA_AHS2_DATA_W        (PARA_ASYNC_DATA_W),
    .PARA_AHS2_ACK_DATA_W    (32'd1),
    .PARA_AHS2_SYNC_TYPE     (PARA_ASYNC_SYNC_TYPE),
    .PARA_AHS2_DST_MODE      (32'd0),
    .PARA_AHS2_ACK_DATA_MODE (32'd0)
  ) u_vlsit_ahs2_dst (
    .i_clk_dst   (i_clk_dst),
    .i_rst_n_dst (i_rst_n_dst),
    .i_req       (i_cdc_req),
    .i_data      (i_cdc_data),
    .i_ack       (w_empty),
    .i_ack_data  (w_tie),
    .o_data      (o_data),
    .o_ack       (o_cdc_ack),
    .o_ack_data  (w_ack_data_nc)
  );

endmodule
