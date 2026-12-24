# Lint summary of m_rvdbg_top

Tool: Verilator 5.055 devel rev v5.054-666-g82c52b78e (mod), `-Wall`. Written by `lint/run_lint.py`.

| Configuration | Parameter overrides | IP warnings with a reason | IP warnings without a reason | 000_Common warnings |
|---|---|---|---|---|
| base | defaults | 23 | 0 | 17 |
| rv32 | `PARA_HART_NUM` 1, `PARA_XLEN` 32, `PARA_AXI_ADDR_W` 32, `PARA_AXI_DATA_W` 32 | 25 | 0 | 17 |
| max | `PARA_HART_NUM` 32, `PARA_PROGBUF_SIZE` 16, `PARA_ABS_MEM_EN` 1, `PARA_AUTH_EN` 1, `PARA_GATE_HARDEN` 1, `PARA_HALT_GROUP_NUM` 31, `PARA_EXT_TRIGGER_NUM` 16 | 22 | 0 | 17 |
| min | `PARA_HART_NUM` 1, `PARA_XLEN` 32, `PARA_AXI_ADDR_W` 32, `PARA_AXI_DATA_W` 32, `PARA_PROGBUF_SIZE` 1, `PARA_SBA_EN` 0, `PARA_HALT_GROUP_NUM` 0, `PARA_EXT_TRIGGER_NUM` 0 | 45 | 0 | 17 |
| split | `PARA_DMEM_WR_SPLIT` 1, `PARA_DMEM_EVENT_DUAL` 1 | 23 | 0 | 17 |
| notrig | `PARA_EXT_TRIGGER_NUM` 0 | 24 | 0 | 17 |

## Reasons

| File | Signal | Configurations | Why the RTL is not changed |
|---|---|---|---|
| m_rvdbg_dm_ctrl.sv | `i_sba_busy` | min | SBA is not built |
| m_rvdbg_dm_ctrl.sv | `i_sba_done` | min | SBA is not built |
| m_rvdbg_dm_ctrl.sv | `i_sba_err` | min | SBA is not built |
| m_rvdbg_dm_ctrl.sv | `i_sba_rdata` | min | SBA is not built |
| m_rvdbg_dm_ctrl.sv | `i_sec_ext_trigger` | min | No external trigger is built |
| m_rvdbg_dm_ctrl.sv | `reg_run_size` | rv32, min | Read only by the Access Memory address increment, which these configurations do not build |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_araddr` | base, rv32, max, min, split, notrig | The interconnect decodes the 4 KiB window (ASM-002); only bits 11:0 are used |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_arcache` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_arlock` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_arprot` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_arqos` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_arregion` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_awaddr` | base, rv32, max, min, split, notrig | The interconnect decodes the 4 KiB window (ASM-002); only bits 11:0 are used |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_awcache` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_awlock` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_awprot` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_awqos` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_awregion` | base, rv32, max, min, split, notrig | AXI4 port that the debug memory does not need; kept for a complete AXI4 interface |
| m_rvdbg_dm_mem.sv | `i_axi_dmem_wlast` | base, rv32, max, min, split, notrig | The beat counter loaded from AWLEN finds the last beat |
| m_rvdbg_sba.sv | `i_axi_sba_bid` | base, rv32, max, split, notrig | One outstanding single-beat transfer: ID and RLAST carry no information |
| m_rvdbg_sba.sv | `i_axi_sba_rid` | base, rv32, max, split, notrig | One outstanding single-beat transfer: ID and RLAST carry no information |
| m_rvdbg_sba.sv | `i_axi_sba_rlast` | base, rv32, max, split, notrig | One outstanding single-beat transfer: ID and RLAST carry no information |
| m_rvdbg_sba.sv | `i_sba_wdata` | rv32 | The upper word is used only with a 64-bit data bus |
| m_rvdbg_sec.sv | `i_auth_fail` | base, rv32, min, split, notrig | Authentication is not built; the port stays (DEC-033) |
| m_rvdbg_sec.sv | `i_ctrl_ext_trigger` | min, notrig | No external trigger is built; the port stays (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_arready` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_awready` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_bid` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_bresp` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_bvalid` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_rdata` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_rid` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_rlast` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_rresp` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_rvalid` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `i_axi_sba_wready` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `w_req_ack_data_nc` | base, rv32, max, min, split, notrig | Unused acknowledge data output of the reused IP 011 |
| m_rvdbg_top.sv | `w_resp_ack_data_nc` | base, rv32, max, min, split, notrig | Unused acknowledge data output of the reused IP 011 |
| m_rvdbg_top.sv | `w_sba_abort` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `w_sba_addr` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `w_sba_size` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `w_sba_start` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `w_sba_timeout` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `w_sba_wdata` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_rvdbg_top.sv | `w_sba_wr` | min | SBA is not built; the ports stay in every configuration (DEC-033) |
| m_vlsit_csr_rvdbg.sv | `i_apb_pprot` | base, rv32, max, min, split, notrig | Generated by the APB CSR generator; the file is not edited by hand |
| m_vlsit_csr_rvdbg.sv | `reg_wdata` | base, rv32, max, min, split, notrig | Generated by the APB CSR generator; the file is not edited by hand |
| m_vlsit_csr_rvdbg.sv | `w_rd_ack_fall` | base, rv32, max, min, split, notrig | Generated by the APB CSR generator; the file is not edited by hand |
| m_vlsit_csr_rvdbg.sv | `w_wmask` | base, rv32, max, min, split, notrig | Generated by the APB CSR generator; the file is not edited by hand |
