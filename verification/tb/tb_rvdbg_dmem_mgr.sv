// -----------------------------------------------------------------------------------------------
// Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system, verification
// Author  : Nguyen Quan and Claude (user)
// File    : tb_rvdbg_dmem_mgr.sv
// Purpose : AXI4 manager that drives the debug memory subordinate port of the DUT for N hart
//           models (round-robin, one transaction at a time, REF-007 A3). Values to and from the
//           clients are right-aligned to the access address. A 64-bit access on a 32-bit bus is
//           an INCR burst of two beats. Random valid and ready delays come from the seed. The
//           tests use burst_rd and burst_wr for direct INCR, WRAP and FIXED bursts while the
//           harts are idle (lock = 1).
// -----------------------------------------------------------------------------------------------
`timescale 1ns/1ps

module tb_rvdbg_dmem_mgr #(
  parameter int N   = 4,
  parameter int DW  = 64,
  parameter int AW  = 64,
  parameter int IDW = 4
) (
  input  logic                clk,
  input  logic                rst_n,
  input  logic                lock,
  input  logic                bus_rst_n,   // 0: the bus is in reset, a transfer ends with an error
  input  int                  delay_max,
  // clients
  input  logic [N-1:0]        c_req,
  input  logic [N-1:0]        c_we,
  input  logic [N-1:0][63:0]  c_addr,
  input  logic [N-1:0][63:0]  c_wdata,
  input  logic [N-1:0][2:0]   c_size,
  output logic [N-1:0]        c_done,
  output logic [63:0]         c_rdata,
  output logic                c_err,
  // AXI4 manager
  output logic [IDW-1:0]      awid,
  output logic [AW-1:0]       awaddr,
  output logic [7:0]          awlen,
  output logic [2:0]          awsize,
  output logic [1:0]          awburst,
  output logic                awvalid,
  input  logic                awready,
  output logic [DW-1:0]       wdata,
  output logic [DW/8-1:0]     wstrb,
  output logic                wlast,
  output logic                wvalid,
  input  logic                wready,
  input  logic [IDW-1:0]      bid,
  input  logic [1:0]          bresp,
  input  logic                bvalid,
  output logic                bready,
  output logic [IDW-1:0]      arid,
  output logic [AW-1:0]       araddr,
  output logic [7:0]          arlen,
  output logic [2:0]          arsize,
  output logic [1:0]          arburst,
  output logic                arvalid,
  input  logic                arready,
  input  logic [IDW-1:0]      rid,
  input  logic [DW-1:0]       rdata,
  input  logic [1:0]          rresp,
  input  logic                rlast,
  input  logic                rvalid,
  output logic                rready
);

  localparam int BW = DW / 8;
  int     rr;
  int     n_rd, n_wr;
  logic   busy;

  initial begin
    awid = 0; awaddr = 0; awlen = 0; awsize = 0; awburst = 1; awvalid = 0;
    wdata = 0; wstrb = 0; wlast = 0; wvalid = 0; bready = 0;
    arid = 0; araddr = 0; arlen = 0; arsize = 0; arburst = 1; arvalid = 0; rready = 0;
    c_done = 0; c_rdata = 0; c_err = 0; rr = 0; n_rd = 0; n_wr = 0; busy = 0;
  end

  task automatic rnd_wait();
    int d;
    d = (delay_max > 0) ? $urandom_range(delay_max, 0) : 0;
    repeat (d) @(posedge clk);
  endtask

  // One AXI read burst: returns the beats.
  task automatic axi_rd(input logic [IDW-1:0] id, input logic [63:0] a, input int len,
                        input logic [2:0] sz, input logic [1:0] bt,
                        output logic [DW-1:0] beats [16], output logic [1:0] resp, output int nb);
    rnd_wait();
    arid <= id; araddr <= a[AW-1:0]; arlen <= 8'(len); arsize <= sz; arburst <= bt; arvalid <= 1;
    do @(posedge clk); while (!arready && bus_rst_n);
    arvalid <= 0;
    resp = 0; nb = 0;
    forever begin
      rready <= ($urandom_range(3, 0) != 0) || (delay_max == 0);
      @(posedge clk);
      if (!bus_rst_n) begin resp = 2'b10; break; end
      if (rvalid && rready) begin
        beats[nb] = rdata; resp |= rresp; nb++;
        if (rlast) break;
      end
    end
    rready <= 0;
    n_rd++;
  endtask

  // One AXI write burst.
  task automatic axi_wr(input logic [IDW-1:0] id, input logic [63:0] a, input int len,
                        input logic [2:0] sz, input logic [1:0] bt,
                        input logic [DW-1:0] beats [16], input logic [BW-1:0] strb [16],
                        output logic [1:0] resp);
    rnd_wait();
    awid <= id; awaddr <= a[AW-1:0]; awlen <= 8'(len); awsize <= sz; awburst <= bt; awvalid <= 1;
    do @(posedge clk); while (!awready && bus_rst_n);
    awvalid <= 0;
    for (int b = 0; b <= len; b++) begin
      rnd_wait();
      wdata <= beats[b]; wstrb <= strb[b]; wlast <= (b == len); wvalid <= 1;
      do @(posedge clk); while (!wready && bus_rst_n);
      wvalid <= 0; wlast <= 0;
    end
    rnd_wait();
    bready <= 1;
    do @(posedge clk); while (!bvalid && bus_rst_n);
    resp = bus_rst_n ? bresp : 2'b10;
    bready <= 0;
    n_wr++;
  endtask

  // Single access of a client, right-aligned value.
  task automatic serve(input int c);
    logic [DW-1:0] beats [16];
    logic [BW-1:0] strb [16];
    logic [1:0]    resp;
    logic [63:0]   a, v, wd;
    logic [2:0]    sz;
    int            nb, sh;
    a = c_addr[c]; sz = c_size[c]; wd = c_wdata[c];
    sh = int'(a[$clog2(BW)-1:0]) * 8;
    if (!c_we[c]) begin
      if (sz == 3 && DW == 32) begin
        axi_rd(IDW'(c), a, 1, 3'd2, 2'b01, beats, resp, nb);
        v = {beats[1][31:0], beats[0][31:0]};
      end else begin
        axi_rd(IDW'(c), a, 0, sz, 2'b01, beats, resp, nb);
        v = 64'(beats[0] >> sh);
      end
      c_rdata <= v;
    end else begin
      if (sz == 3 && DW == 32) begin
        beats[0] = wd[31:0]; beats[1] = wd[63:32]; strb[0] = '1; strb[1] = '1;
        axi_wr(IDW'(c), a, 1, 3'd2, 2'b01, beats, strb, resp);
      end else begin
        beats[0] = DW'(wd << sh);
        strb[0]  = BW'(((1 << (1 << sz)) - 1) << (sh / 8));
        axi_wr(IDW'(c), a, 0, sz, 2'b01, beats, strb, resp);
      end
    end
    c_err <= (resp != 0);
    c_done[c] <= 1;
    @(posedge clk);
    c_done[c] <= 0;
  endtask

  // Round-robin arbiter: one client transaction at a time unless the tests hold the bus.
  initial begin : p_arb
    forever begin
      @(posedge clk);
      if (rst_n && bus_rst_n && !lock && (c_req != 0)) begin
        for (int k = 0; k < N; k++) begin
          int c;
          c = (rr + k) % N;
          if (c_req[c]) begin
            busy = 1;
            serve(c);
            busy = 0;
            rr = (c + 1) % N;
            break;
          end
        end
      end
    end
  end

  // Direct burst read for the tests (call with lock = 1 and the arbiter idle).
  task automatic burst_rd(input logic [63:0] a, input int len, input logic [2:0] sz,
                          input logic [1:0] bt, output logic [DW-1:0] beats [16],
                          output logic [1:0] resp, output int nb);
    wait (!busy);
    axi_rd(IDW'(N), a, len, sz, bt, beats, resp, nb);
  endtask

  // Direct burst write for the tests.
  task automatic burst_wr(input logic [63:0] a, input int len, input logic [2:0] sz,
                          input logic [1:0] bt, input logic [DW-1:0] beats [16],
                          input logic [BW-1:0] strb [16], output logic [1:0] resp);
    wait (!busy);
    axi_wr(IDW'(N), a, len, sz, bt, beats, strb, resp);
  endtask

endmodule
