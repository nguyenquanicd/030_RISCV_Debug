/*
 * Project      : VLSIT_OPEN_IP_CORE
 * Author       : Nguyen Quan and Claude (user)
 * AI Flow      : VLSIT RTL Generator AI Automation Flow
 * AI Flow Page : https://github.com/nguyenquanicd/VLSIT_RTL_Generator_AI_Model
 * Date         : 2026-12-13
 * Description  : Debug memory of the RISC-V debug system (module spec M03): an AXI4 subordinate
 *                that serves the 4 KiB window of TOP section 9 to the harts - debug ROM, flags,
 *                WHERETO, abstract-command words, program buffer with IMPEBREAK and data words -
 *                and turns hart writes into HALTED, GOING, RESUMING, EXCEPTION events and data
 *                word writes for u_dm_ctrl. One transaction at a time, round-robin AR/AW with the
 *                read first after reset; FIXED, INCR and WRAP bursts; the beat count ends a
 *                write burst (TOP 10.1); every response is OKAY.
 *                Decisions: DEC-024 debug ROM (32 words, XLEN independent, hart index =
 *                (mhartid - PARA_HARTID_BASE[4:0]) & 31 in s1); DEC-028 s0 kept in dscratch1
 *                and s1 in dscratch0 from the halt entry, restored by GOING and RESUMING;
 *                DEC-025 PARA_DMEM_WR_SPLIT
 *                (data-word write port per word, or one 32-bit lane per cycle with a W stall);
 *                DEC-026 PARA_DMEM_EVENT_DUAL (one event per cycle, or both events of a 64-bit
 *                beat with o_mem_hart_idx_hi).
 *                Unused inputs: AxLOCK, AxCACHE, AxPROT, AxQOS, AxREGION, WLAST and the address
 *                bits above bit 11 are ignored by the specification (IF-002, ASM-002).
 */
`timescale 1ns/1ps

module m_rvdbg_dm_mem #(
  // Parameter Description: number of harts served by this DM; sets the flag bytes.
  // Parameter values: 1 to 32; default is 4.
  // Parameter unit: harts
  parameter logic [31:0] PARA_HART_NUM = 32'd4,
  // Parameter Description: mhartid of hart 0 of this DM; the ROM subtracts its low 5 bits
  // (DEC-024).
  // Parameter values: 0 to 2^20 - 32; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_HARTID_BASE = 32'd0,
  // Parameter Description: hart register width; sets the number of data words with PARA_ABS_MEM_EN.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_XLEN = 32'd64,
  // Parameter Description: number of program buffer words; IMPEBREAK follows the last word.
  // Parameter values: 1 to 16; default is 2.
  // Parameter unit: words
  parameter logic [31:0] PARA_PROGBUF_SIZE = 32'd2,
  // Parameter Description: Access Memory command support; doubles the number of data words.
  // Parameter values: 0 off, 1 on; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_ABS_MEM_EN = 32'd0,
  // Parameter Description: width of the AXI4 address; only bits 11:0 are decoded.
  // Parameter values: 32 to 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_ADDR_W = 32'd64,
  // Parameter Description: width of the AXI4 data bus.
  // Parameter values: 32 or 64; default is 64.
  // Parameter unit: bits
  parameter logic [31:0] PARA_AXI_DATA_W = 32'd64,
  // Parameter Description: width of the AXI4 ID of the debug memory subordinate.
  // Parameter values: 1 to 16; default is 4.
  // Parameter unit: bits
  parameter logic [31:0] PARA_DMEM_ID_W = 32'd4,
  // Parameter Description: data-word write port (DEC-025): 0 one 32-bit slice per data word, both
  // words of a 64-bit beat in one cycle; 1 one 32-bit lane per cycle, a 64-bit beat with both
  // lanes strobed takes two cycles (wready low in the first).
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_DMEM_WR_SPLIT = 32'd0,
  // Parameter Description: events of one 64-bit beat (DEC-026): 0 the upper-lane event is dropped
  // when the lower lane carries an event in the same cycle; 1 both events are sent, the upper one
  // with o_mem_hart_idx_hi.
  // Parameter values: 0 or 1; default is 0.
  // Parameter unit: none
  parameter logic [31:0] PARA_DMEM_EVENT_DUAL = 32'd0,
  localparam logic [31:0] LPARA_DATACOUNT = (PARA_XLEN / 32) * (1 + PARA_ABS_MEM_EN),
  localparam logic [31:0] LPARA_LANES = PARA_AXI_DATA_W / 32,
  localparam logic [31:0] LPARA_MEM_WDATA_W = (PARA_DMEM_WR_SPLIT != 0) ? 32 : 32 * LPARA_DATACOUNT,
  localparam logic [31:0] LPARA_MEM_WSTRB_W = LPARA_MEM_WDATA_W / 8,
  localparam logic [31:0] LPARA_HART_IDX_W = 32'd5,
  localparam logic [31:0] LPARA_EBREAK = 32'h0010_0073,
  localparam logic [31:0] LPARA_ROM_ADDI = {12'(12'd0 - {7'd0, PARA_HARTID_BASE[4:0]}), 5'd9, 3'd0,
                                            5'd9, 7'h13}
) (
  // Clock and reset
  input  wire                             i_clk_dm,
  input  wire                             i_rst_n_dm,

  // AXI4 subordinate: write address channel
  input  wire  [PARA_DMEM_ID_W-1:0]       i_axi_dmem_awid,
  input  wire  [PARA_AXI_ADDR_W-1:0]      i_axi_dmem_awaddr,
  input  wire  [7:0]                      i_axi_dmem_awlen,
  input  wire  [2:0]                      i_axi_dmem_awsize,
  input  wire  [1:0]                      i_axi_dmem_awburst,
  input  wire                             i_axi_dmem_awlock,
  input  wire  [3:0]                      i_axi_dmem_awcache,
  input  wire  [2:0]                      i_axi_dmem_awprot,
  input  wire  [3:0]                      i_axi_dmem_awqos,
  input  wire  [3:0]                      i_axi_dmem_awregion,
  input  wire                             i_axi_dmem_awvalid,
  output logic                            o_axi_dmem_awready,

  // AXI4 subordinate: write data channel
  input  wire  [PARA_AXI_DATA_W-1:0]      i_axi_dmem_wdata,
  input  wire  [PARA_AXI_DATA_W/8-1:0]    i_axi_dmem_wstrb,
  input  wire                             i_axi_dmem_wlast,
  input  wire                             i_axi_dmem_wvalid,
  output logic                            o_axi_dmem_wready,

  // AXI4 subordinate: write response channel
  output logic [PARA_DMEM_ID_W-1:0]       o_axi_dmem_bid,
  output logic [1:0]                      o_axi_dmem_bresp,
  output logic                            o_axi_dmem_bvalid,
  input  wire                             i_axi_dmem_bready,

  // AXI4 subordinate: read address channel
  input  wire  [PARA_DMEM_ID_W-1:0]       i_axi_dmem_arid,
  input  wire  [PARA_AXI_ADDR_W-1:0]      i_axi_dmem_araddr,
  input  wire  [7:0]                      i_axi_dmem_arlen,
  input  wire  [2:0]                      i_axi_dmem_arsize,
  input  wire  [1:0]                      i_axi_dmem_arburst,
  input  wire                             i_axi_dmem_arlock,
  input  wire  [3:0]                      i_axi_dmem_arcache,
  input  wire  [2:0]                      i_axi_dmem_arprot,
  input  wire  [3:0]                      i_axi_dmem_arqos,
  input  wire  [3:0]                      i_axi_dmem_arregion,
  input  wire                             i_axi_dmem_arvalid,
  output logic                            o_axi_dmem_arready,

  // AXI4 subordinate: read data channel
  output logic [PARA_DMEM_ID_W-1:0]       o_axi_dmem_rid,
  output logic [PARA_AXI_DATA_W-1:0]      o_axi_dmem_rdata,
  output logic [1:0]                      o_axi_dmem_rresp,
  output logic                            o_axi_dmem_rlast,
  output logic                            o_axi_dmem_rvalid,
  input  wire                             i_axi_dmem_rready,

  // Word images from u_dm_ctrl
  input  wire  [PARA_HART_NUM-1:0]        i_mem_flag_go,
  input  wire  [PARA_HART_NUM-1:0]        i_mem_flag_resume,
  input  wire  [31:0]                     i_mem_whereto,
  input  wire  [255:0]                    i_mem_abscmd,
  input  wire  [32*PARA_PROGBUF_SIZE-1:0] i_mem_progbuf,
  input  wire  [32*LPARA_DATACOUNT-1:0]   i_mem_data,

  // Hart events and data writes to u_dm_ctrl
  output logic                            o_mem_halted,
  output logic                            o_mem_going,
  output logic                            o_mem_resuming,
  output logic                            o_mem_exception,
  output logic [LPARA_HART_IDX_W-1:0]     o_mem_hart_idx,
  output logic [LPARA_HART_IDX_W-1:0]     o_mem_hart_idx_hi,
  output logic [LPARA_DATACOUNT-1:0]      o_mem_data_we,
  output logic [LPARA_MEM_WDATA_W-1:0]    o_mem_data_wdata,
  output logic [LPARA_MEM_WSTRB_W-1:0]    o_mem_data_wstrb
);

  // FSM mem states (TOP 10.1 FSM mem); the 2-bit register uses every encoding.
  typedef enum logic [1:0] {
    ENUM_ST_MEM_IDLE  = 2'b00,
    ENUM_ST_MEM_RD    = 2'b01,
    ENUM_ST_MEM_WR    = 2'b10,
    ENUM_ST_MEM_BRESP = 2'b11
  } mem_state_type_def;

  // Internal signal declarations
  mem_state_type_def                        reg_fsm_mem_current_state;
  mem_state_type_def                        w_fsm_mem_nxt_state;
  logic                                     reg_rr_wr;
  logic [11:0]                              reg_addr;
  logic [7:0]                               reg_cnt;
  logic [3:0]                               reg_len;
  logic [2:0]                               reg_size;
  logic [1:0]                               reg_burst;
  logic [PARA_DMEM_ID_W-1:0]                reg_id;
  logic                                     reg_rd_more;
  logic                                     reg_rvalid;
  logic                                     reg_rlast;
  logic [PARA_AXI_DATA_W-1:0]               reg_rdata;
  logic                                     w_ar_hs;
  logic                                     w_aw_hs;
  logic                                     w_r_load;
  logic                                     w_r_hs;
  logic                                     w_w_hs;
  logic                                     w_beat_adv;
  logic                                     w_wready;
  logic                                     w_need_split;
  logic                                     w_split_first;
  logic [11:0]                              w_low_mask;
  logic [11:0]                              w_wrap_mask;
  logic [11:0]                              w_addr_incr;
  logic [11:0]                              w_addr_nxt;
  logic [31:0][7:0]                         w_flag_pad;
  logic [16:0][31:0]                        w_pb_pad;
  logic [3:0][31:0]                         w_data_pad;
  logic [LPARA_LANES-1:0][9:0]              w_lane_word_idx;
  logic [LPARA_LANES-1:0][31:0]             w_lane_rdata;
  logic [LPARA_LANES-1:0]                   w_lane_act;
  logic [LPARA_LANES-1:0][31:0]             w_lane_wdata;
  logic [LPARA_LANES-1:0][3:0]              w_lane_wstrb;
  logic [LPARA_LANES-1:0]                   w_lane_ev;
  logic [LPARA_LANES-1:0]                   w_lane_ev_eff;
  logic [LPARA_LANES-1:0][1:0]              w_lane_ev_type;
  logic [LPARA_LANES-1:0][4:0]              w_lane_ev_idx;
  logic [3:0]                               w_ev_type_hit;
  logic                                     w_ev_any;
  logic                                     w_ev_odd;
  logic [4:0]                               w_ev_idx;
  logic [4:0]                               w_ev_idx_odd;
  logic [LPARA_DATACOUNT-1:0]               w_data_hit;
  logic                                     reg_ev_halted;
  logic                                     reg_ev_going;
  logic                                     reg_ev_resuming;
  logic                                     reg_ev_exception;
  logic [LPARA_HART_IDX_W-1:0]              reg_hart_idx;
  logic [LPARA_HART_IDX_W-1:0]              reg_hart_idx_hi;
  logic [LPARA_DATACOUNT-1:0]               reg_data_we;
  logic [LPARA_MEM_WDATA_W-1:0]             reg_data_wdata;
  logic [LPARA_MEM_WSTRB_W-1:0]             reg_data_wstrb;

  // ---------------------------------------------------------------------------------------------
  // AXI control: arbitration, FSM mem, burst address
  // ---------------------------------------------------------------------------------------------

  // Address channel handshakes (IF-002): in the idle state the round-robin pointer picks the
  // read (reg_rr_wr = 0) or the write; a channel is ready when it is picked or the other is idle.
  assign o_axi_dmem_arready = (reg_fsm_mem_current_state == ENUM_ST_MEM_IDLE) &
                              (~reg_rr_wr | ~i_axi_dmem_awvalid);
  // Write address ready: idle, and the pointer picks the write or no read is waiting.
  assign o_axi_dmem_awready = (reg_fsm_mem_current_state == ENUM_ST_MEM_IDLE) &
                              (reg_rr_wr | ~i_axi_dmem_arvalid);
  // Address handshakes of the two channels.
  assign w_ar_hs = i_axi_dmem_arvalid & o_axi_dmem_arready;
  assign w_aw_hs = i_axi_dmem_awvalid & o_axi_dmem_awready;

  // Data channel handshakes: read beat accepted, write beat accepted.
  assign w_r_hs = reg_rvalid & i_axi_dmem_rready;
  assign w_w_hs = i_axi_dmem_wvalid & w_wready;

  // Read beat load (MFN-01): a new beat enters the R register while beats remain and the
  // register is empty or being emptied.
  assign w_r_load = (reg_fsm_mem_current_state == ENUM_ST_MEM_RD) & reg_rd_more &
                    (~reg_rvalid | i_axi_dmem_rready);

  // FSM mem next-state logic (TOP 10.1): read or write accepted from idle; read done at the
  // handshake of the last beat; write done at the beat that ends the count; response done.
  always_comb begin : p_com_fsm_mem
    w_fsm_mem_nxt_state = reg_fsm_mem_current_state;
    case (reg_fsm_mem_current_state)
      ENUM_ST_MEM_IDLE: begin
        if (w_ar_hs)
          w_fsm_mem_nxt_state = ENUM_ST_MEM_RD;
        else if (w_aw_hs)
          w_fsm_mem_nxt_state = ENUM_ST_MEM_WR;
      end
      ENUM_ST_MEM_RD: begin
        if (w_r_hs && reg_rlast)
          w_fsm_mem_nxt_state = ENUM_ST_MEM_IDLE;
      end
      ENUM_ST_MEM_WR: begin
        if (w_w_hs && (reg_cnt == 8'd0))
          w_fsm_mem_nxt_state = ENUM_ST_MEM_BRESP;
      end
      ENUM_ST_MEM_BRESP: begin
        if (i_axi_dmem_bready)
          w_fsm_mem_nxt_state = ENUM_ST_MEM_IDLE;
      end
      default:
        w_fsm_mem_nxt_state = ENUM_ST_MEM_IDLE;
    endcase
  end

  // FSM mem current state: idle at RST-DM.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_fsm_mem
    if (!i_rst_n_dm)
      reg_fsm_mem_current_state <= ENUM_ST_MEM_IDLE;
    else
      reg_fsm_mem_current_state <= w_fsm_mem_nxt_state;
  end

  // Burst address generation (DP-009, REF-007 A3.4) without a subtractor in the beat loop:
  // - low mask: the byte offset bits inside one beat, 2^size - 1;
  // - WRAP mask: ((AxLEN + 1) << size) - 1, written as (AxLEN << size) | low mask, which is the
  //   same value for the legal WRAP lengths 2, 4, 8 and 16 (AxLEN + 1 a power of two);
  // - INCR: the address with its offset bits set, plus 1, is the next aligned address.
  // The 12-bit arithmetic wraps inside the 4 KiB window.
  assign w_low_mask = ~(12'hFFF << reg_size);
  assign w_wrap_mask = ({8'd0, reg_len} << reg_size) | w_low_mask;
  assign w_addr_incr = (reg_addr | w_low_mask) + 12'd1;

  // Next beat address by burst type: FIXED holds, WRAP wraps at the boundary, INCR and the
  // reserved type 0b11 increment.
  always_comb begin : p_com_addr_nxt
    w_addr_nxt = w_addr_incr;
    case (reg_burst)
      2'b00:   w_addr_nxt = reg_addr;
      2'b10:   w_addr_nxt = (reg_addr & ~w_wrap_mask) | (w_addr_incr & w_wrap_mask);
      default: w_addr_nxt = w_addr_incr;
    endcase
  end

  // Beat advance: a read beat loaded into the R register or a write beat accepted.
  assign w_beat_adv = w_r_load | (w_w_hs & (reg_fsm_mem_current_state == ENUM_ST_MEM_WR));

  // Transaction registers: the accepted address channel is captured (address bits 11:0, length
  // and its low 4 bits for WRAP, size, burst, ID); the address advances and the count falls
  // at every read load or write beat;
  // the round-robin pointer moves to the other channel after each accepted transaction.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_txn
    if (!i_rst_n_dm) begin
      reg_rr_wr <= 1'b0;
      reg_addr <= '0;
      reg_cnt <= '0;
      reg_len <= '0;
      reg_size <= '0;
      reg_burst <= '0;
      reg_id <= '0;
      reg_rd_more <= 1'b0;
    end else begin
      casez ({w_ar_hs, w_aw_hs, w_beat_adv})
        3'b1??: begin
          reg_rr_wr <= 1'b1;
          reg_addr <= i_axi_dmem_araddr[11:0];
          reg_cnt <= i_axi_dmem_arlen;
          reg_len <= i_axi_dmem_arlen[3:0];
          reg_size <= i_axi_dmem_arsize;
          reg_burst <= i_axi_dmem_arburst;
          reg_id <= i_axi_dmem_arid;
          reg_rd_more <= 1'b1;
        end
        3'b01?: begin
          reg_rr_wr <= 1'b0;
          reg_addr <= i_axi_dmem_awaddr[11:0];
          reg_cnt <= i_axi_dmem_awlen;
          reg_len <= i_axi_dmem_awlen[3:0];
          reg_size <= i_axi_dmem_awsize;
          reg_burst <= i_axi_dmem_awburst;
          reg_id <= i_axi_dmem_awid;
        end
        3'b001: begin
          reg_addr <= w_addr_nxt;
          reg_cnt <= reg_cnt - 8'd1;
          if (w_r_load && (reg_cnt == 8'd0))
            reg_rd_more <= 1'b0;
        end
        default: begin
          // No transaction event: the registers hold.
        end
      endcase
    end
  end

  // ---------------------------------------------------------------------------------------------
  // Read decode and ROM
  // ---------------------------------------------------------------------------------------------

  // Padded images: one flag byte per hart index 0 to 31 (bit 0 GO, bit 1 RESUME), program buffer
  // words 0 to 16 with IMPEBREAK after the last word, data words 0 to 3; positions without a
  // word read 0, so every variable index below stays in range (COM-12).
  generate
    for (genvar g_h = 0; g_h < 32; g_h++) begin : gen_flag_pad
      if (g_h < PARA_HART_NUM) begin : gen_hart
        // Flag byte of an existing hart.
        assign w_flag_pad[g_h] = {6'd0, i_mem_flag_resume[g_h], i_mem_flag_go[g_h]};
      end else begin : gen_none
        // No hart at this index: the byte reads 0.
        assign w_flag_pad[g_h] = 8'd0;
      end
    end
    for (genvar g_p = 0; g_p < 17; g_p++) begin : gen_pb_pad
      if (g_p < PARA_PROGBUF_SIZE) begin : gen_word
        // Program buffer word.
        assign w_pb_pad[g_p] = i_mem_progbuf[32*g_p +: 32];
      end else if (g_p == PARA_PROGBUF_SIZE) begin : gen_impebreak
        // IMPEBREAK word directly after the last program buffer word.
        assign w_pb_pad[g_p] = LPARA_EBREAK;
      end else begin : gen_none
        // Beyond IMPEBREAK: reads 0.
        assign w_pb_pad[g_p] = 32'd0;
      end
    end
    for (genvar g_d = 0; g_d < 4; g_d++) begin : gen_data_pad
      if (g_d < LPARA_DATACOUNT) begin : gen_word
        // Implemented data word.
        assign w_data_pad[g_d] = i_mem_data[32*g_d +: 32];
      end else begin : gen_none
        // Data word not implemented in this configuration: reads 0.
        assign w_data_pad[g_d] = 32'd0;
      end
    end
  endgenerate

  // Lane word index: lane l of the current beat holds the 32-bit word at byte offset
  // {beat address, l} x 4; a 32-bit bus has the single lane 0.
  generate
    for (genvar g_l = 0; g_l < LPARA_LANES; g_l++) begin : gen_lane
      if (LPARA_LANES == 1) begin : gen_w32
        // 32-bit bus: one word per beat.
        assign w_lane_word_idx[g_l] = reg_addr[11:2];
      end else begin : gen_w64
        // 64-bit bus: the beat address selects a word pair, the lane the word.
        assign w_lane_word_idx[g_l] = {reg_addr[11:3], 1'(g_l)};
      end

      // Read multiplexer of lane l (DP-003, TOP section 9): ROM 0x800-0x87F, flags 0x400-0x41F,
      // WHERETO 0x300, abstract words 0x320-0x33C, program buffer and IMPEBREAK 0x340-0x380,
      // data 0x3C0-0x3CC; event words and unmapped offsets read 0 (REQ-IF-009).
      always_comb begin : p_com_rd_mux
        w_lane_rdata[g_l] = 32'd0;
        casez (w_lane_word_idx[g_l])
          10'b10_000?_????: begin
            // Debug ROM (DEC-024): halt entry 0x800, exception entry 0x808.
            case (w_lane_word_idx[g_l][4:0])
              5'h00:   w_lane_rdata[g_l] = 32'h7B34_1073;   // 800 csrw dscratch1, s0 (halt entry)
              5'h01:   w_lane_rdata[g_l] = 32'h0180_006F;   // 804 j    0x81C
              5'h02:   w_lane_rdata[g_l] = 32'hF140_24F3;   // 808 csrr s1, mhartid (exception)
              5'h03:   w_lane_rdata[g_l] = LPARA_ROM_ADDI;  // 80C addi s1, s1, -base[4:0]
              5'h04:   w_lane_rdata[g_l] = 32'h01F4_F493;   // 810 andi s1, s1, 31
              5'h05:   w_lane_rdata[g_l] = 32'h1090_2623;   // 814 sw   s1, 0x10C(x0) EXCEPTION
              5'h06:   w_lane_rdata[g_l] = 32'h0080_006F;   // 818 j    0x820
              5'h07:   w_lane_rdata[g_l] = 32'h7B24_9073;   // 81C csrw dscratch0, s1
              5'h08:   w_lane_rdata[g_l] = 32'h0FF0_000F;   // 820 fence
              5'h09:   w_lane_rdata[g_l] = 32'hF140_24F3;   // 824 csrr s1, mhartid
              5'h0A:   w_lane_rdata[g_l] = LPARA_ROM_ADDI;  // 828 addi s1, s1, -base[4:0]
              5'h0B:   w_lane_rdata[g_l] = 32'h01F4_F493;   // 82C andi s1, s1, 31
              5'h0C:   w_lane_rdata[g_l] = 32'h1090_2023;   // 830 sw   s1, 0x100(x0) HALTED
              5'h0D:   w_lane_rdata[g_l] = 32'h4004_C403;   // 834 lbu  s0, 0x400(s1) flags
              5'h0E:   w_lane_rdata[g_l] = 32'hFE04_0EE3;   // 838 beqz s0, 0x834
              5'h0F:   w_lane_rdata[g_l] = 32'h0014_7413;   // 83C andi s0, s0, 1
              5'h10:   w_lane_rdata[g_l] = 32'h0004_1A63;   // 840 bnez s0, 0x854
              5'h11:   w_lane_rdata[g_l] = 32'h1090_2423;   // 844 sw   s1, 0x108(x0) RESUMING
              5'h12:   w_lane_rdata[g_l] = 32'h7B30_2473;   // 848 csrr s0, dscratch1
              5'h13:   w_lane_rdata[g_l] = 32'h7B20_24F3;   // 84C csrr s1, dscratch0
              5'h14:   w_lane_rdata[g_l] = 32'h7B20_0073;   // 850 dret
              5'h15:   w_lane_rdata[g_l] = 32'h1090_2223;   // 854 sw   s1, 0x104(x0) GOING
              5'h16:   w_lane_rdata[g_l] = 32'h7B30_2473;   // 858 csrr s0, dscratch1
              5'h17:   w_lane_rdata[g_l] = 32'h7B20_24F3;   // 85C csrr s1, dscratch0
              5'h18:   w_lane_rdata[g_l] = 32'h3000_0067;   // 860 jalr x0, 0x300(x0) WHERETO
              default: w_lane_rdata[g_l] = LPARA_EBREAK;  // 864-87C unused: ebreak
            endcase
          end
          10'b01_0000_0???: w_lane_rdata[g_l] = {w_flag_pad[{w_lane_word_idx[g_l][2:0], 2'd3}],
                                                 w_flag_pad[{w_lane_word_idx[g_l][2:0], 2'd2}],
                                                 w_flag_pad[{w_lane_word_idx[g_l][2:0], 2'd1}],
                                                 w_flag_pad[{w_lane_word_idx[g_l][2:0], 2'd0}]};
          10'b00_1100_0000: w_lane_rdata[g_l] = i_mem_whereto;
          10'b00_1100_1???: w_lane_rdata[g_l] = i_mem_abscmd[32*w_lane_word_idx[g_l][2:0] +: 32];
          10'b00_1101_????: w_lane_rdata[g_l] = w_pb_pad[{1'b0, w_lane_word_idx[g_l][3:0]}];
          10'b00_1110_0000: w_lane_rdata[g_l] = w_pb_pad[16];
          10'b00_1111_00??: w_lane_rdata[g_l] = w_data_pad[w_lane_word_idx[g_l][1:0]];
          default:          w_lane_rdata[g_l] = 32'd0;
        endcase
      end
    end
  endgenerate

  // R register (MEM-001 registered RDATA): loads one beat per w_r_load with RLAST on the last
  // count; RVALID falls after a handshake without a new load; RID holds the accepted ARID.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_rdata
    if (!i_rst_n_dm) begin
      reg_rvalid <= 1'b0;
      reg_rlast <= 1'b0;
      reg_rdata <= '0;
    end else if (w_r_load) begin
      reg_rvalid <= 1'b1;
      reg_rlast <= (reg_cnt == 8'd0);
      reg_rdata <= w_lane_rdata;
    end else if (w_r_hs) begin
      reg_rvalid <= 1'b0;
      reg_rlast <= 1'b0;
    end
  end

  // ---------------------------------------------------------------------------------------------
  // Write decode and events
  // ---------------------------------------------------------------------------------------------

  // Write lanes: data and strobes of each 32-bit lane of the W beat.
  assign w_lane_wdata = i_axi_dmem_wdata;
  assign w_lane_wstrb = i_axi_dmem_wstrb;

  // W ready and lane activity (DEC-025): without split every lane of the beat is decoded at the
  // handshake; with split a 64-bit beat with both lanes strobed decodes lane 0 in a first cycle
  // with wready low and lane 1 at the handshake.
  generate
    if ((PARA_DMEM_WR_SPLIT != 0) && (LPARA_LANES == 2)) begin : gen_split
      logic reg_split_phase;
      // Split needed when both lanes of the beat carry strobes.
      assign w_need_split = (|w_lane_wstrb[0]) & (|w_lane_wstrb[1]);
      assign w_split_first = w_need_split & ~reg_split_phase;
      assign w_wready = (reg_fsm_mem_current_state == ENUM_ST_MEM_WR) & ~w_split_first;
      assign w_lane_act[0] = (reg_fsm_mem_current_state == ENUM_ST_MEM_WR) & i_axi_dmem_wvalid &
                             (~w_need_split | ~reg_split_phase);
      // Lane 1 is decoded at the handshake (second half of a split beat, or an unsplit beat).
      assign w_lane_act[1] = (reg_fsm_mem_current_state == ENUM_ST_MEM_WR) & i_axi_dmem_wvalid &
                             (~w_need_split | reg_split_phase);

      // Split phase: set after the first half of a split beat, cleared by its handshake.
      always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_split_phase
        if (!i_rst_n_dm)
          reg_split_phase <= 1'b0;
        else if (w_w_hs)
          reg_split_phase <= 1'b0;
        else if ((reg_fsm_mem_current_state == ENUM_ST_MEM_WR) && i_axi_dmem_wvalid &&
                 w_split_first)
          reg_split_phase <= 1'b1;
      end
    end else begin : gen_no_split
      // No split: every lane is decoded at the handshake of the beat.
      assign w_need_split = 1'b0;
      assign w_split_first = 1'b0;
      assign w_wready = (reg_fsm_mem_current_state == ENUM_ST_MEM_WR);
      assign w_lane_act = {LPARA_LANES{(reg_fsm_mem_current_state == ENUM_ST_MEM_WR) &
                                       i_axi_dmem_wvalid}};
    end
  endgenerate

  // Event decode per lane (TOP section 9): a strobed write to 0x100-0x10C whose strobe-masked
  // word has bits 31:5 = 0 and an index below PARA_HART_NUM is an event of type word[1:0]
  // (0 HALTED, 1 GOING, 2 RESUMING, 3 EXCEPTION); other writes to these words are ignored. Byte 0
  // holds the index and must be strobed (BUG-037).
  generate
    for (genvar g_e = 0; g_e < LPARA_LANES; g_e++) begin : gen_ev
      logic [31:0] w_masked;
      // Strobe-masked lane word: unwritten bytes count as 0.
      assign w_masked = w_lane_wdata[g_e] & {{8{w_lane_wstrb[g_e][3]}}, {8{w_lane_wstrb[g_e][2]}},
                                             {8{w_lane_wstrb[g_e][1]}}, {8{w_lane_wstrb[g_e][0]}}};
      // Lane event: write with byte 0 strobed to an event word with a valid hart index.
      assign w_lane_ev[g_e] = w_lane_act[g_e] & w_lane_wstrb[g_e][0] &
                              (w_lane_word_idx[g_e][9:2] == 8'h10) & (w_masked[31:5] == 27'd0) &
                              ({27'd0, w_masked[4:0]} < PARA_HART_NUM);
      // Event type and hart index of the lane.
      assign w_lane_ev_type[g_e] = w_lane_word_idx[g_e][1:0];
      assign w_lane_ev_idx[g_e] = w_masked[4:0];
    end
  endgenerate

  // Event selection (DEC-026): on a 64-bit bus lane 0 holds HALTED or RESUMING and lane 1 holds
  // GOING or EXCEPTION; with PARA_DMEM_EVENT_DUAL = 0 the lane 1 event is dropped when lane 0
  // carries an event in the same cycle.
  generate
    if (LPARA_LANES == 1) begin : gen_ev_w32
      // 32-bit bus: one lane, one event per beat.
      assign w_lane_ev_eff = w_lane_ev;
      assign w_ev_idx = w_lane_ev_idx[0];
      assign w_ev_idx_odd = w_lane_ev_idx[0];
      assign w_ev_odd = w_lane_ev[0] & w_lane_ev_type[0][0];
    end else begin : gen_ev_w64
      // 64-bit bus: lane 1 event dropped beside a lane 0 event unless PARA_DMEM_EVENT_DUAL = 1.
      assign w_lane_ev_eff[0] = w_lane_ev[0];
      assign w_lane_ev_eff[1] = w_lane_ev[1] & ((PARA_DMEM_EVENT_DUAL != 0) | ~w_lane_ev[0]);
      assign w_ev_idx = w_lane_ev[0] ? w_lane_ev_idx[0] : w_lane_ev_idx[1];
      assign w_ev_idx_odd = w_lane_ev_idx[1];
      assign w_ev_odd = w_lane_ev_eff[1];
    end
  endgenerate

  // Event type hits: one bit per event type over the lanes.
  always_comb begin : p_com_ev_type
    w_ev_type_hit = 4'd0;
    for (int i = 0; i < LPARA_LANES; i++) begin
      if (w_lane_ev_eff[i])
        w_ev_type_hit[w_lane_ev_type[i]] = 1'b1;
    end
  end

  // Any event in this cycle.
  assign w_ev_any = |w_lane_ev_eff;

  // Data word hits (MFN-04): data word k (offset 0x3C0 + 4k) is written when its lane is active,
  // strobed and addressed; on a 64-bit bus word k is in lane k[0].
  generate
    for (genvar g_k = 0; g_k < LPARA_DATACOUNT; g_k++) begin : gen_data_hit
      // Data word hit: active, strobed lane addressed at the data word.
      assign w_data_hit[g_k] = w_lane_act[(LPARA_LANES == 2) ? (g_k & 1) : 0] &
                               (|w_lane_wstrb[(LPARA_LANES == 2) ? (g_k & 1) : 0]) &
                               (w_lane_word_idx[(LPARA_LANES == 2) ? (g_k & 1) : 0] ==
                                (10'h0F0 + 10'(g_k)));
    end
  endgenerate

  // Event outputs (MFN-03): one-cycle pulses in the cycle after the beat (per-clock default 0);
  // o_mem_hart_idx carries the index of the event (lane 0 first); o_mem_hart_idx_hi carries the
  // GOING or EXCEPTION index with PARA_DMEM_EVENT_DUAL = 1 and equals o_mem_hart_idx otherwise.
  always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_event
    if (!i_rst_n_dm) begin
      reg_ev_halted <= 1'b0;
      reg_ev_going <= 1'b0;
      reg_ev_resuming <= 1'b0;
      reg_ev_exception <= 1'b0;
      reg_hart_idx <= '0;
      reg_hart_idx_hi <= '0;
    end else begin
      reg_ev_halted <= w_ev_type_hit[0];
      reg_ev_going <= w_ev_type_hit[1];
      reg_ev_resuming <= w_ev_type_hit[2];
      reg_ev_exception <= w_ev_type_hit[3];
      if (w_ev_any)
        reg_hart_idx <= w_ev_idx;
      if ((PARA_DMEM_EVENT_DUAL != 0) && w_ev_odd)
        reg_hart_idx_hi <= w_ev_idx_odd;
      else if ((PARA_DMEM_EVENT_DUAL == 0) && w_ev_any)
        reg_hart_idx_hi <= w_ev_idx;
    end
  end

  // Data write outputs (MFN-04, DEC-025): write-enable pulses per word (per-clock default 0);
  // with split each pulse carries its 32-bit lane, otherwise each word has its own slice.
  generate
    if (PARA_DMEM_WR_SPLIT != 0) begin : gen_data_out_split
      logic w_hit_lane1;
      // Lane of the data hit: lane 1 when an odd data word is written on a 64-bit bus.
      if (LPARA_LANES == 2) begin : gen_w64
        // 64-bit bus: the odd data word is in lane 1.
        assign w_hit_lane1 = w_lane_act[1] & (|w_lane_wstrb[1]) &
                             (w_lane_word_idx[1][9:2] == 8'h3C);
      end else begin : gen_w32
        // 32-bit bus: every data word is in lane 0.
        assign w_hit_lane1 = 1'b0;
      end

      // Data registers of the split port: the hit lane, loaded with any hit.
      always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_data_out
        if (!i_rst_n_dm) begin
          reg_data_we <= '0;
          reg_data_wdata <= '0;
          reg_data_wstrb <= '0;
        end else begin
          reg_data_we <= w_data_hit;
          if (|w_data_hit) begin
            reg_data_wdata <= w_lane_wdata[w_hit_lane1];
            reg_data_wstrb <= w_lane_wstrb[w_hit_lane1];
          end
        end
      end
    end else begin : gen_data_out_wide
      // Data registers of the wide port: word k loads its slice from lane k[0] when it is hit.
      always_ff @(posedge i_clk_dm, negedge i_rst_n_dm) begin : p_ff_data_out
        if (!i_rst_n_dm) begin
          reg_data_we <= '0;
          reg_data_wdata <= '0;
          reg_data_wstrb <= '0;
        end else begin
          reg_data_we <= w_data_hit;
          for (int k = 0; k < LPARA_DATACOUNT; k++) begin
            if (w_data_hit[k]) begin
              reg_data_wdata[32*k +: 32] <= w_lane_wdata[(LPARA_LANES == 2) ? (k & 1) : 0];
              reg_data_wstrb[4*k +: 4] <= w_lane_wstrb[(LPARA_LANES == 2) ? (k & 1) : 0];
            end
          end
        end
      end
    end
  endgenerate

  // Output mapping: AXI responses (always OKAY, IDs echoed), write ready, events and data writes.
  assign o_axi_dmem_wready = w_wready;
  assign o_axi_dmem_bid = reg_id;
  assign o_axi_dmem_bresp = 2'b00;
  assign o_axi_dmem_bvalid = (reg_fsm_mem_current_state == ENUM_ST_MEM_BRESP);
  assign o_axi_dmem_rid = reg_id;
  assign o_axi_dmem_rdata = reg_rdata;
  assign o_axi_dmem_rresp = 2'b00;
  assign o_axi_dmem_rlast = reg_rlast;
  assign o_axi_dmem_rvalid = reg_rvalid;
  assign o_mem_halted = reg_ev_halted;
  assign o_mem_going = reg_ev_going;
  assign o_mem_resuming = reg_ev_resuming;
  assign o_mem_exception = reg_ev_exception;
  assign o_mem_hart_idx = reg_hart_idx;
  assign o_mem_hart_idx_hi = reg_hart_idx_hi;
  assign o_mem_data_we = reg_data_we;
  assign o_mem_data_wdata = reg_data_wdata;
  assign o_mem_data_wstrb = reg_data_wstrb;

endmodule
