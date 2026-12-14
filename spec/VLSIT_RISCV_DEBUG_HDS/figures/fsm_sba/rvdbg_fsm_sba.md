# FSM: FSM sba (m_rvdbg_sba)

Initial state: `ENUM_ST_SBA_IDLE`

Reset entry: `i_rst_n_dm` active-low.

![FSM: FSM sba (m_rvdbg_sba)](<rvdbg_fsm_sba.svg>)

Sources: [rvdbg_fsm_sba.drawio](<rvdbg_fsm_sba.drawio>) | [rvdbg_fsm_sba.json](<rvdbg_fsm_sba.json>) | [rvdbg_fsm_sba_layout_report.txt](<rvdbg_fsm_sba_layout_report.txt>)

## Transition and global state control mapping

| Kind | Label / effect | Boolean expression |
|---|---|---|
| Transition | read start | `(sbreadonaddr write of sbaddress0 \|\| sbreadondata read of sbdata0) && sberror == 0 && !sbbusyerror && gate && aligned && size supported` |
| Transition | write start | `DMI write of sbdata0 && sberror == 0 && !sbbusyerror && gate && aligned && size supported` |
| Transition | address accepted | `o_axi_sba_arvalid && i_axi_sba_arready` |
| Transition | read done | `i_axi_sba_rvalid && o_axi_sba_rready` |
| Transition | write accepted | `AW handshake done && W handshake done` |
| Transition | write done | `i_axi_sba_bvalid && o_axi_sba_bready` |
| Transition | timeout or abort | `timeout counter == 0 (sberror = 1) \|\| !dmactive` |
| Transition | drained | `last outstanding R or B handshake completes` |
