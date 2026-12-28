# FSM: FSM dmi (m_rvdbg_dtm)

Initial state: `ENUM_ST_DMI_IDLE`

Reset entry: `i_rst_n_dmi` active-low.

![FSM: FSM dmi (m_rvdbg_dtm)](<rvdbg_fsm_dmi.svg>)

Sources: [rvdbg_fsm_dmi.drawio](<rvdbg_fsm_dmi.drawio>) | [rvdbg_fsm_dmi.json](<rvdbg_fsm_dmi.json>) | [rvdbg_fsm_dmi_layout_report.txt](<rvdbg_fsm_dmi_layout_report.txt>)

## Transition and global state control mapping

| Kind | Label / effect | Boolean expression |
|---|---|---|
| Transition | request launch | `Update-DR && IR == DMI && (op == 1 \|\| op == 2) && dmistat == 0` |
| Transition | response | `response sequence bit == request sequence bit (level compare) && !(Update-DR && IR == DTMCS && dtmhardreset)` |
| Transition | hard reset | `Update-DR && IR == DTMCS && dtmhardreset == 1 (priority over response)` |
| Transition | response discarded | `response sequence bit == request sequence bit` |
