# Parameter elaboration of m_rvdbg_top (REQ-PARAM-001, TEST-033)

Written by `rtl/param_elab/run_param_elab.py`. Sets named dm_* and bad_dm_*: top `m_rvdbg_dm_top`; dtm_* and bad_dtm_*: top `m_rvdbg_dtm` (DEC-040).

| Set | Parameters | Expected | Verilator |
|---|---|---|---|
| default | defaults | elaborates | pass |
| all_off | `PARA_ABS_MEM_EN` 0, `PARA_AUTH_EN` 0, `PARA_GATE_HARDEN` 0, `PARA_SBA_EN` 0, `PARA_DMEM_WR_SPLIT` 0, `PARA_DMEM_EVENT_DUAL` 0 | elaborates | pass |
| all_on | `PARA_ABS_MEM_EN` 1, `PARA_AUTH_EN` 1, `PARA_GATE_HARDEN` 1, `PARA_SBA_EN` 1, `PARA_DMEM_WR_SPLIT` 1, `PARA_DMEM_EVENT_DUAL` 1 | elaborates | pass |
| flip_PARA_ABS_MEM_EN | `PARA_ABS_MEM_EN` 1 | elaborates | pass |
| flip_PARA_AUTH_EN | `PARA_AUTH_EN` 1 | elaborates | pass |
| flip_PARA_GATE_HARDEN | `PARA_GATE_HARDEN` 1 | elaborates | pass |
| flip_PARA_SBA_EN | `PARA_SBA_EN` 0 | elaborates | pass |
| flip_PARA_DMEM_WR_SPLIT | `PARA_DMEM_WR_SPLIT` 1 | elaborates | pass |
| flip_PARA_DMEM_EVENT_DUAL | `PARA_DMEM_EVENT_DUAL` 1 | elaborates | pass |
| cfg_rv32 | `PARA_HART_NUM` 1, `PARA_XLEN` 32, `PARA_AXI_ADDR_W` 32, `PARA_AXI_DATA_W` 32 | elaborates | pass |
| cfg_max | `PARA_HART_NUM` 32, `PARA_PROGBUF_SIZE` 16, `PARA_ABS_MEM_EN` 1, `PARA_AUTH_EN` 1, `PARA_GATE_HARDEN` 1, `PARA_HALT_GROUP_NUM` 31, `PARA_EXT_TRIGGER_NUM` 16 | elaborates | pass |
| cfg_min | `PARA_HART_NUM` 1, `PARA_XLEN` 32, `PARA_PROGBUF_SIZE` 1, `PARA_SBA_EN` 0, `PARA_HALT_GROUP_NUM` 0, `PARA_EXT_TRIGGER_NUM` 0, `PARA_AXI_DATA_W` 32, `PARA_AXI_ADDR_W` 32 | elaborates | pass |
| hartid_base_max | `PARA_HART_NUM` 32, `PARA_HARTID_BASE` 1048544 | elaborates | pass |
| dm_default | defaults | elaborates | pass |
| dm_all_on | `PARA_ABS_MEM_EN` 1, `PARA_AUTH_EN` 1, `PARA_GATE_HARDEN` 1, `PARA_SBA_EN` 1, `PARA_DMEM_WR_SPLIT` 1, `PARA_DMEM_EVENT_DUAL` 1 | elaborates | pass |
| dm_rv32_2h | `PARA_HART_NUM` 2, `PARA_XLEN` 32, `PARA_AXI_ADDR_W` 32, `PARA_AXI_DATA_W` 32 | elaborates | pass |
| dtm_default | defaults | elaborates | pass |
| dtm_net | `PARA_DMI_ABITS` 12, `PARA_DMI_ERR_EN` 1 | elaborates | pass |
| dtm_abits_32 | `PARA_DMI_ABITS` 32, `PARA_DMI_ERR_EN` 1 | elaborates | pass |
| bad_hart_num_0 | `PARA_HART_NUM` 0 | stops with `$fatal` | pass |
| bad_hart_num_33 | `PARA_HART_NUM` 33 | stops with `$fatal` | pass |
| bad_xlen_48 | `PARA_XLEN` 48 | stops with `$fatal` | pass |
| bad_progbuf_0 | `PARA_PROGBUF_SIZE` 0 | stops with `$fatal` | pass |
| bad_progbuf_17 | `PARA_PROGBUF_SIZE` 17 | stops with `$fatal` | pass |
| bad_abs_mem_2 | `PARA_ABS_MEM_EN` 2 | stops with `$fatal` | pass |
| bad_sba_en_2 | `PARA_SBA_EN` 2 | stops with `$fatal` | pass |
| bad_axprot_8 | `PARA_SBA_AXPROT` 8 | stops with `$fatal` | pass |
| bad_auth_2 | `PARA_AUTH_EN` 2 | stops with `$fatal` | pass |
| bad_harden_2 | `PARA_GATE_HARDEN` 2 | stops with `$fatal` | pass |
| bad_group_32 | `PARA_HALT_GROUP_NUM` 32 | stops with `$fatal` | pass |
| bad_trigger_17 | `PARA_EXT_TRIGGER_NUM` 17 | stops with `$fatal` | pass |
| bad_addr_w_31 | `PARA_AXI_ADDR_W` 31 | stops with `$fatal` | pass |
| bad_addr_w_65 | `PARA_AXI_ADDR_W` 65 | stops with `$fatal` | pass |
| bad_data_w_128 | `PARA_AXI_DATA_W` 128 | stops with `$fatal` | pass |
| bad_dmem_id_0 | `PARA_DMEM_ID_W` 0 | stops with `$fatal` | pass |
| bad_dmem_id_17 | `PARA_DMEM_ID_W` 17 | stops with `$fatal` | pass |
| bad_sba_id_0 | `PARA_SBA_ID_W` 0 | stops with `$fatal` | pass |
| bad_sba_id_17 | `PARA_SBA_ID_W` 17 | stops with `$fatal` | pass |
| bad_split_2 | `PARA_DMEM_WR_SPLIT` 2 | stops with `$fatal` | pass |
| bad_dual_2 | `PARA_DMEM_EVENT_DUAL` 2 | stops with `$fatal` | pass |
| bad_idcode_bit0 | `PARA_IDCODE` 2 | stops with `$fatal` | pass |
| bad_trigger_no_group | `PARA_HALT_GROUP_NUM` 0, `PARA_EXT_TRIGGER_NUM` 1 | stops with `$fatal` | pass |
| bad_base_range | `PARA_HART_NUM` 1, `PARA_HARTID_BASE` 1048545 | stops with `$fatal` | pass |
| bad_base_wrap | `PARA_HARTID_BASE` 4294967295 | stops with `$fatal` | pass |
| bad_dm_hart_num_0 | `PARA_HART_NUM` 0 | stops with `$fatal` | pass |
| bad_dm_base_wrap | `PARA_HARTID_BASE` 4294967295 | stops with `$fatal` | pass |
| bad_dtm_abits_6 | `PARA_DMI_ABITS` 6 | stops with `$fatal` | pass |
| bad_dtm_abits_33 | `PARA_DMI_ABITS` 33 | stops with `$fatal` | pass |
| bad_dtm_err_2 | `PARA_DMI_ERR_EN` 2 | stops with `$fatal` | pass |
