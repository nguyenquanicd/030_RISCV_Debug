# FSM: FSM tap (m_rvdbg_dtm)

Initial state: `ENUM_ST_TEST_LOGIC_RESET`

Reset entry: `i_rst_n_tck` active-low.

![FSM: FSM tap (m_rvdbg_dtm)](<rvdbg_fsm_tap.svg>)

Sources: [rvdbg_fsm_tap.drawio](<rvdbg_fsm_tap.drawio>) | [rvdbg_fsm_tap.json](<rvdbg_fsm_tap.json>) | [rvdbg_fsm_tap_layout_report.txt](<rvdbg_fsm_tap_layout_report.txt>)

## Transition and global state control mapping

| Kind | Label / effect | Boolean expression |
|---|---|---|
| Transition | TMS = 0 | `i_jtag_tms == 1'b0 (sampled at the rising edge of i_clk_tck)` |
| Transition | TMS = 1 | `i_jtag_tms == 1'b1 (sampled at the rising edge of i_clk_tck)` |
