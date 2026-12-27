// =============================================================================
// File        : tb_rvdbg_ocd.svh - OpenOCD mode of tb_rvdbg_sys (+TEST=OCD..., TEST-034)
// Description : The JTAG pins follow the characters of the OpenOCD driver remote_bitbang, one per TCK half
//               period of the free-running clock (17 ns). '0'-'7' = TCK,TMS,TDI; 'R' = return TDO;
//               'r'-'u' = TRST,SRST; 'B','b' = LED, ignored; 'Q' = quit.
//               +OCD_REPLAY=<file> plays a recorded run back and compares every TDO value.
// =============================================================================
  import "DPI-C" function int  ocd_open(input string trace_path, input string port_path, input int is_replay, input int wait_sec);
  import "DPI-C" function int  ocd_next();
  import "DPI-C" function int  ocd_reply(input int tdo_bit);
  import "DPI-C" function void ocd_advance();
  import "DPI-C" function void ocd_close();
  bit ocd_live = 0, ocd_end = 0;
  int ocd_chars = 0, ocd_tdo_diff = 0;

  function automatic void ocd_tick();
    int c;
    if (!ocd_live || ocd_end) return;
    c = ocd_next();
    if (c == -1) return;
    if (c == -2) begin ocd_end = 1; return; end
    ocd_chars++;
    if (c >= 48 && c <= 55)       {clk_tck, tms, tdi} = 3'(c - 48);
    else if (c == 82)             ocd_tdo_diff += ocd_reply(int'(tdo));
    else if (c >= 114 && c <= 117) begin
      rst_n_tck = ((c - 114) & 2) == 0;
      if (((c - 114) & 1) != 0) $display("[%0t] SRST requested by OpenOCD: not connected", $time);
    end else if (c == 81)         ocd_end = 1;
    else if (c != 66 && c != 98) begin $display("TB ERROR: remote_bitbang character %0d", c); tb_err++; end
    ocd_advance();
  endfunction

  // Instructions that a hart commits outside Debug Mode between its reset and its first halt.
`define RVDBG_CVA6(h) u_cpu.u_vlsit_riscv_cluster_core.u_vlsit_riscv_cpu_tile_array.gen_tile[h].gen_active_tile.u_vlsit_riscv_cpu_tile.u_dont_touch_cva6
  wire [1:0] h_dbg    = {`RVDBG_CVA6(1).debug_mode, `RVDBG_CVA6(0).debug_mode};
  wire [1:0] h_commit = {|`RVDBG_CVA6(1).commit_ack, |`RVDBG_CVA6(0).commit_ack};
  int n_rst = 0, n_commit [2] = '{0, 0};
  logic [1:0] h_dbg_q = '0, h_first = '0;
  always @(posedge i_clk_cluster) if (ocd_mode) begin
    h_dbg_q <= h_dbg;
    for (int h = 0; h < 2; h++)
      if (!i_rst_n_cluster) begin n_commit[h] <= 0; h_first[h] <= 1; end
      else if (h_first[h]) begin
        if (h_dbg[h]) begin
          h_first[h] <= 0;
          $display("[%0t] RESET %0d hart %0d first halt after %0d commit cycles", $time, n_rst, h, n_commit[h]);
        end else if (h_commit[h]) n_commit[h] <= n_commit[h] + 1;
      end
  end
  always @(negedge i_rst_n_cluster) if (ocd_mode) begin
    n_rst++; $display("[%0t] RESET %0d: ndmreset resets the cluster", $time, n_rst);
  end

  task automatic ocd_session();
    string replay;
    int rc;
    phase = "OCD session";
    if ($value$plusargs("OCD_REPLAY=%s", replay)) rc = ocd_open(replay, "", 1, 0);
    else rc = ocd_open({run_dir, "/ocd_trace.txt"}, {run_dir, "/port.txt"}, 0, 120);
    if (rc != 0) $fatal(1, "OCD: no connection or no trace file");
    $display("[%0t] OCD: connected", $time); $fflush;
    ocd_live = 1;
    wait (ocd_end);
    ocd_close();
    $display("[%0t] OCD: end of the connection, %0d characters", $time, ocd_chars);
    chk(ocd_tdo_diff == 0, $sformatf("replay: %0d TDO values differ from the recorded run", ocd_tdo_diff));
    phase = "OCD run to end";
    wait_done(50000);
  endtask
