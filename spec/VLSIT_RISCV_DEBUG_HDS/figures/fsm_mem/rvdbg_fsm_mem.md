# FSM: FSM mem (m_rvdbg_dm_mem)

Initial state: `ENUM_ST_MEM_IDLE`

Reset entry: `i_rst_n_dm` active-low.

![FSM: FSM mem (m_rvdbg_dm_mem)](<rvdbg_fsm_mem.svg>)

Sources: [rvdbg_fsm_mem.drawio](<rvdbg_fsm_mem.drawio>) | [rvdbg_fsm_mem.json](<rvdbg_fsm_mem.json>) | [rvdbg_fsm_mem_layout_report.txt](<rvdbg_fsm_mem_layout_report.txt>)

## Transition and global state control mapping

| Kind | Label / effect | Boolean expression |
|---|---|---|
| Transition | read accepted | `i_axi_dmem_arvalid && o_axi_dmem_arready (AR chosen: pointer at read \|\| !i_axi_dmem_awvalid)` |
| Transition | read done | `o_axi_dmem_rvalid && i_axi_dmem_rready && o_axi_dmem_rlast` |
| Transition | write accepted | `i_axi_dmem_awvalid && o_axi_dmem_awready (AW chosen: pointer at write \|\| !i_axi_dmem_arvalid)` |
| Transition | write data done | `i_axi_dmem_wvalid && o_axi_dmem_wready && beat == AxLEN + 1` |
| Transition | response done | `o_axi_dmem_bvalid && i_axi_dmem_bready` |
