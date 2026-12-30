# Falling-edge flops of m_rvdbg_top (HDS section 16)

All flops that use the falling edge of a clock are in `u_dtm` (`m_rvdbg_dtm`), clock `i_clk_tck`.
Put them on a separate scan chain, or place a lock-up latch where a chain changes the clock edge
(cells of the DFT flow, not RTL). The list comes from the elaborated RTL (yosys-slang, cell
attribute CLK_POLARITY = 0).

| Register in `u_dtm` | Bits | Asynchronous reset pin of `m_rvdbg_dtm` |
|---|---|---|
| `reg_dmi_launch` | 1 | `i_rst_n_dmi` |
| `reg_dmistat` | 2 | `i_rst_n_dmi` |
| `reg_fsm_dmi_current_state` | 2 | `i_rst_n_dmi` |
| `reg_ir` | 5 | `i_rst_n_tck` |
| `reg_req_addr` | 7 | `i_rst_n_dmi` |
| `reg_req_op` | 2 | `i_rst_n_dmi` |
| `reg_req_seq` | 1 | `i_rst_n_dmi` |
| `reg_req_wdata` | 32 | `i_rst_n_dmi` |
| `reg_resp_data` | 32 | `i_rst_n_dmi` |
| `reg_tdo` | 1 | `i_rst_n_tck` |
| `reg_tdo_oe` | 1 | `i_rst_n_tck` |
| Total | 86 | |

When `m_rvdbg_dtm` is instantiated with other parameters (HDS section 6.7): `reg_req_addr` has
`PARA_DMI_ABITS` bits, and `PARA_DMI_ERR_EN` = 1 adds `gen_dmi_err.reg_fail_seen` (1 bit,
`i_rst_n_dmi`). `m_rvdbg_dm_top` has no falling-edge flop.
