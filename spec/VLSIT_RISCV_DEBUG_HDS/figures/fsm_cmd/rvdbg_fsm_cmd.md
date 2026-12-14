# FSM: FSM cmd (m_rvdbg_dm_ctrl)

Initial state: `ENUM_ST_CMD_IDLE`

Reset entry: `i_rst_n_dm` active-low.

![FSM: FSM cmd (m_rvdbg_dm_ctrl)](<rvdbg_fsm_cmd.svg>)

Sources: [rvdbg_fsm_cmd.drawio](<rvdbg_fsm_cmd.drawio>) | [rvdbg_fsm_cmd.json](<rvdbg_fsm_cmd.json>) | [rvdbg_fsm_cmd_layout_report.txt](<rvdbg_fsm_cmd_layout_report.txt>)

## Transition and global state control mapping

| Kind | Label / effect | Boolean expression |
|---|---|---|
| Transition | command accepted | `(DMI write of command \|\| autoexec) && cmderr == 0 && gate && supported && selected hart halted` |
| Transition | hart started | `GOING write && written index == selected hart` |
| Transition | timeout or abort | `timeout counter == 0 (cmderr = 3) \|\| !gate (cmderr = 3) \|\| !dmactive` |
| Transition | command ended | `HALTED write by selected hart \|\| EXCEPTION write (cmderr = 3, priority over HALTED) \|\| timeout counter == 0 \|\| !gate \|\| !dmactive \|\| selected hart in reset (cmderr = 3)` |
