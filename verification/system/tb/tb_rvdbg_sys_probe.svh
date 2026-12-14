// Debug aid (BUG-014 analysis, read-only view of the CPU): with +PROBE, prints the load-trigger and
// load-unit state of hart 1 every cycle in which hart 1 is outside Debug Mode and its load path is
// active. At most 4000 lines. No effect without +PROBE.
`define RVDBG_H1 u_cpu.u_vlsit_riscv_cluster_core.u_vlsit_riscv_cpu_tile_array.gen_tile[1].gen_active_tile.u_vlsit_riscv_cpu_tile.u_dont_touch_cva6
`define RVDBG_TM `RVDBG_H1.csr_regfile_i.tm_gen.trigger_module_i
`define RVDBG_LU `RVDBG_H1.ex_stage_i.lsu_i.i_load_unit
  bit probe_en;
  int probe_lines;
  initial probe_en = $test$plusargs("PROBE");
  always @(posedge i_clk_cluster) if (probe_en && probe_lines < 4000) begin
    if (!`RVDBG_TM.debug_mode_i &&
        (`RVDBG_TM.sdtrig_lsu_inputs_valid_i || `RVDBG_TM.sdtrig_load_cancel_q || `RVDBG_LU.valid_o ||
         `RVDBG_LU.state_q != 0 || `RVDBG_TM.flush_o || `RVDBG_LU.valid_i)) begin
      probe_lines++;
      $display("PROBE c=%0d lsu_in v=%b we=%b va=%h | fireLA=%b cancel_q=%b act_q=%h stall=%b flush=%b | LU vin=%b st=%0d dreq=%b gnt=%b kill=%b rvalid=%b vout=%b exv=%b cause=%h tid_o=%0d ctrl_tid=%0d ctrl_va=%h | ready=%b",
        cycles, `RVDBG_TM.sdtrig_lsu_inputs_valid_i, `RVDBG_TM.sdtrig_lsu_inputs_fu_i, `RVDBG_TM.sdtrig_lsu_inputs_vaddr_i,
        `RVDBG_TM.fire_req_LA.valid, `RVDBG_TM.sdtrig_load_cancel_q, `RVDBG_TM.sdtrig_load_action_q,
        `RVDBG_TM.sdtrig_load_stall_o, `RVDBG_TM.flush_o,
        `RVDBG_LU.valid_i, `RVDBG_LU.state_q, `RVDBG_LU.req_port_o.data_req, `RVDBG_LU.req_port_i.data_gnt,
        `RVDBG_LU.req_port_o.kill_req, `RVDBG_LU.req_port_i.data_rvalid, `RVDBG_LU.valid_o, `RVDBG_LU.ex_o.valid,
        `RVDBG_LU.ex_o.cause, `RVDBG_LU.trans_id_o, `RVDBG_LU.lsu_ctrl_i.trans_id, `RVDBG_LU.lsu_ctrl_i.vaddr,
        `RVDBG_H1.ex_stage_i.lsu_ready_o);
    end
  end
