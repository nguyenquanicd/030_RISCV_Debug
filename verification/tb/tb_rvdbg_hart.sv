// -----------------------------------------------------------------------------------------------
// Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system, verification
// Author  : Nguyen Quan and Claude (user)
// File    : tb_rvdbg_hart.sv
// Purpose : Behavioral RISC-V hart for the debug testbench (Sdext subset, DEP-001). It executes
//           the real debug ROM, abstract words and program buffer of the DUT over the AXI4 debug
//           memory port, one instruction at a time:
//           - running mode: increments x31 every 4 cycles (proves that the hart runs and that a
//             halt keeps the registers);
//           - debug entry on debug_req: dpc <- pc, dcsr.cause, pc <- 0x800;
//           - debug mode: RV32I/RV64I loads, stores, addi/andi/ori/xori/slli, lui, auipc, beq/bne,
//             jal, jalr, fence, csrrw/csrrs/csrrc(i), F loads and stores, ebreak (to 0x800),
//             dret (back to running at dpc);
//           - an exception in debug mode (illegal instruction, unknown CSR, access fault, bus
//             error) jumps to 0x808 without changing dpc (REF-001 4.1);
//           - addresses below 0x1000 go to the DM bus; other addresses go to the system memory
//             port; addresses at or above 0xFFF0_0000 raise an access fault.
//           The hart index register file and CSRs are readable by the tests hierarchically.
// -----------------------------------------------------------------------------------------------
`timescale 1ns/1ps

module tb_rvdbg_hart #(
  parameter int XLEN    = 64,
  parameter int HARTID  = 0
) (
  input  logic        clk,
  input  logic        in_rst,
  input  logic        debug_req,
  // DM bus request (served by tb_rvdbg_dmem_mgr)
  output logic        dm_req,
  output logic        dm_we,
  output logic [63:0] dm_addr,
  output logic [63:0] dm_wdata,
  output logic [2:0]  dm_size,
  input  logic        dm_done,
  input  logic [63:0] dm_rdata,
  input  logic        dm_err,
  // System memory request (served by tb_rvdbg_top)
  output logic        sm_req,
  output logic        sm_we,
  output logic [63:0] sm_addr,
  output logic [63:0] sm_wdata,
  output logic [2:0]  sm_size,
  input  logic        sm_done,
  input  logic [63:0] sm_rdata
);

  localparam logic [63:0] XMASK = (XLEN == 64) ? 64'hFFFF_FFFF_FFFF_FFFF : 64'h0000_0000_FFFF_FFFF;

  logic [63:0] x [32];
  logic [63:0] f [32];
  logic [63:0] pc;
  logic [63:0] dpc;
  logic [31:0] dcsr;
  logic [63:0] dscratch0;
  logic [63:0] dscratch1;
  logic [63:0] mscratch;
  logic        dbg_mode;
  int          n_instr;
  int          n_exc;
  int          n_entry;
  int          run_div;
  logic [31:0] last_instr;
  logic        trace;

  initial begin
    dm_req = 0; dm_we = 0; dm_addr = 0; dm_wdata = 0; dm_size = 0;
    sm_req = 0; sm_we = 0; sm_addr = 0; sm_wdata = 0; sm_size = 0;
    reset_state();
  end

  task automatic reset_state();
    for (int i = 0; i < 32; i++) begin
      x[i] = (i == 0) ? 64'd0 : (64'h1000_0000_0000_0000 * HARTID + 64'h100 * i) & XMASK;
      f[i] = 64'h3FF0_0000_0000_0000 + i;
    end
    pc = 64'h8000_0000;
    dpc = 0; dcsr = 32'h4000_0003; dscratch0 = 0; dscratch1 = 0; mscratch = 0;
    dbg_mode = 0; run_div = 0;
  endtask

  // DM bus access: one request at a time; the manager answers with dm_done.
  task automatic dm_access(input logic we, input logic [63:0] a, input logic [63:0] wd,
                           input logic [2:0] sz, output logic [63:0] rd, output logic err);
    dm_we <= we; dm_addr <= a; dm_wdata <= wd; dm_size <= sz; dm_req <= 1'b1;
    do @(posedge clk); while (!dm_done && !in_rst);
    dm_req <= 1'b0;
    rd = dm_rdata; err = dm_err | in_rst;
  endtask

  // System memory access.
  task automatic sm_access(input logic we, input logic [63:0] a, input logic [63:0] wd,
                           input logic [2:0] sz, output logic [63:0] rd);
    sm_we <= we; sm_addr <= a; sm_wdata <= wd; sm_size <= sz; sm_req <= 1'b1;
    do @(posedge clk); while (!sm_done);
    sm_req <= 1'b0;
    rd = sm_rdata;
  endtask

  // Memory access dispatcher with the access-fault range.
  task automatic mem(input logic we, input logic [63:0] a, input logic [63:0] wd, input logic [2:0] sz,
                     output logic [63:0] rd, output logic fault);
    logic e;
    fault = 0; rd = 0;
    if (a >= 64'hFFF0_0000 && a < 64'h1_0000_0000) begin
      fault = 1;
    end else if (a < 64'h1000) begin
      dm_access(we, a, wd, sz, rd, e);
      fault = e;
    end else begin
      sm_access(we, a, wd, sz, rd);
    end
  endtask

  function automatic logic [63:0] sext(input logic [63:0] v, input int bits);
    logic [63:0] m;
    m = 64'd1 << (bits - 1);
    return ((v & ((64'd1 << bits) - 1)) ^ m) - m;
  endfunction

  function automatic logic csr_known(input logic [11:0] a);
    return a == 12'h7B0 || a == 12'h7B1 || a == 12'h7B2 || a == 12'h7B3 || a == 12'h340 ||
           a == 12'hF14 || a == 12'h301;
  endfunction

  function automatic logic [63:0] csr_rd(input logic [11:0] a);
    case (a)
      12'h7B0: return {32'd0, dcsr};
      12'h7B1: return dpc;
      12'h7B2: return dscratch0;
      12'h7B3: return dscratch1;
      12'h340: return mscratch;
      12'hF14: return 64'(HARTID);
      12'h301: return (XLEN == 64) ? 64'h8000_0000_0014_112D : 64'h4014_112D;
      default: return 0;
    endcase
  endfunction

  task automatic csr_wr(input logic [11:0] a, input logic [63:0] v);
    case (a)
      12'h7B0: dcsr = {v[31:9], dcsr[8:6], v[5:0]};
      12'h7B1: dpc = v & XMASK;
      12'h7B2: dscratch0 = v & XMASK;
      12'h7B3: dscratch1 = v & XMASK;
      12'h340: mscratch = v & XMASK;
      default: ;
    endcase
  endtask

  task automatic set_x(input logic [4:0] r, input logic [63:0] v);
    if (r != 0) x[r] = v & XMASK;
  endtask

  // Execute one debug-mode instruction; returns 1 when it raises an exception.
  task automatic execute(input logic [31:0] ins, output logic exc);
    logic [6:0]  op;
    logic [4:0]  rd, rs1, rs2;
    logic [2:0]  f3;
    logic [63:0] imm_i, imm_s, imm_b, imm_j, a, v, old;
    logic        flt;
    exc = 0;
    op = ins[6:0]; rd = ins[11:7]; f3 = ins[14:12]; rs1 = ins[19:15]; rs2 = ins[24:20];
    imm_i = sext({52'd0, ins[31:20]}, 12);
    imm_s = sext({52'd0, ins[31:25], ins[11:7]}, 12);
    imm_b = sext({51'd0, ins[31], ins[7], ins[30:25], ins[11:8], 1'b0}, 13);
    imm_j = sext({43'd0, ins[31], ins[19:12], ins[20], ins[30:21], 1'b0}, 21);
    last_instr = ins;
    case (op)
      7'h03, 7'h07: begin
        a = (x[rs1] + imm_i) & XMASK;
        if ((op == 7'h03 && (f3 == 3'd7 || (XLEN == 32 && (f3 == 3'd3 || f3 == 3'd6)))) ||
            (op == 7'h07 && f3 != 3'd2 && f3 != 3'd3)) begin
          exc = 1;
        end else begin
          mem(1'b0, a, 0, {1'b0, f3[1:0]}, v, flt);
          if (flt) exc = 1;
          else if (op == 7'h07) f[rd] = (f3 == 3'd2) ? {32'hFFFF_FFFF, v[31:0]} : v;
          else case (f3)
            3'd0: set_x(rd, sext(v, 8));
            3'd1: set_x(rd, sext(v, 16));
            3'd2: set_x(rd, sext(v, 32));
            3'd3: set_x(rd, v);
            3'd4: set_x(rd, v & 64'hFF);
            3'd5: set_x(rd, v & 64'hFFFF);
            default: set_x(rd, v & 64'hFFFF_FFFF);
          endcase
        end
      end
      7'h23, 7'h27: begin
        a = (x[rs1] + imm_s) & XMASK;
        if ((op == 7'h23 && (f3 > 3'd3 || (XLEN == 32 && f3 == 3'd3))) ||
            (op == 7'h27 && f3 != 3'd2 && f3 != 3'd3)) begin
          exc = 1;
        end else begin
          mem(1'b1, a, (op == 7'h27) ? f[rs2] : x[rs2], f3, v, flt);
          if (flt) exc = 1;
        end
      end
      7'h13: begin
        case (f3)
          3'd0: set_x(rd, x[rs1] + imm_i);
          3'd4: set_x(rd, x[rs1] ^ imm_i);
          3'd6: set_x(rd, x[rs1] | imm_i);
          3'd7: set_x(rd, x[rs1] & imm_i);
          3'd1: set_x(rd, x[rs1] << ins[25:20]);
          default: exc = 1;
        endcase
      end
      7'h37: set_x(rd, sext({32'd0, ins[31:12], 12'd0}, 32));
      7'h17: set_x(rd, pc + sext({32'd0, ins[31:12], 12'd0}, 32));
      7'h63: begin
        if (f3 == 3'd0 && x[rs1] == x[rs2]) begin pc = pc + imm_b - 4; end
        else if (f3 == 3'd1 && x[rs1] != x[rs2]) begin pc = pc + imm_b - 4; end
        else if (f3 != 3'd0 && f3 != 3'd1) exc = 1;
      end
      7'h6F: begin set_x(rd, pc + 4); pc = pc + imm_j - 4; end
      7'h67: begin
        v = pc + 4; pc = ((x[rs1] + imm_i) & ~64'd1) - 4; set_x(rd, v);
      end
      7'h0F: ;
      7'h73: begin
        if (f3 == 3'd0) begin
          if (ins == 32'h0010_0073) begin
            pc = 64'h800 - 4;                      // ebreak in debug mode: re-enter the ROM
          end else if (ins == 32'h7B20_0073) begin
            dbg_mode = 0; pc = dpc - 4;            // dret
          end else exc = 1;
        end else if (!csr_known(ins[31:20]) || f3 == 3'd4) begin
          exc = 1;
        end else begin
          old = csr_rd(ins[31:20]);
          v = f3[2] ? {59'd0, rs1} : x[rs1];
          case (f3[1:0])
            2'd1: csr_wr(ins[31:20], v);
            2'd2: if (rs1 != 0) csr_wr(ins[31:20], old | v);
            2'd3: if (rs1 != 0) csr_wr(ins[31:20], old & ~v);
            default: ;
          endcase
          set_x(rd, old);
        end
      end
      default: exc = 1;
    endcase
    pc = (pc + 4) & XMASK;
  endtask

  // Main process: reset, running mode, debug entry and debug-mode execution.
  initial begin : p_hart
    logic [63:0] rd;
    logic        flt, exc;
    n_instr = 0; n_exc = 0; n_entry = 0;
    trace = $test$plusargs("HART_TRACE");
    forever begin
      @(posedge clk);
      if (in_rst) begin
        reset_state();
      end else if (!dbg_mode) begin
        if (debug_req) begin
          dpc = pc; dcsr[8:6] = 3'd3; pc = 64'h800; dbg_mode = 1; n_entry++;
        end else begin
          run_div++;
          if (run_div == 4) begin run_div = 0; x[31] = (x[31] + 1) & XMASK; pc = (pc + 4) & XMASK; end
        end
      end else begin
        mem(1'b0, pc, 0, 3'd2, rd, flt);
        if (in_rst) continue;
        if (trace) $display("HART%0d %0t pc=%h ins=%h flt=%0d s0=%h s1=%h", HARTID, $time, pc, rd[31:0], flt, x[8], x[9]);
        if (flt) begin
          exc = 1;
        end else begin
          execute(rd[31:0], exc);
          n_instr++;
        end
        if (exc && dbg_mode) begin
          n_exc++;
          pc = 64'h808;
        end
      end
    end
  end

endmodule
