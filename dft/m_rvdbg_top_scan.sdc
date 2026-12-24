# ------------------------------------------------------------------------------------------------
# Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system
# File    : m_rvdbg_top_scan.sdc
# Purpose : Scan-mode constraint of m_rvdbg_top (HDS section 16). Use it in place of EXC-006 of
#           sdc/m_rvdbg_top.sdc; the scan clocks, scan enable and scan ports come from the SoC DFT
#           flow. Not yet run through a DFT or STA tool.
# ------------------------------------------------------------------------------------------------

# Scan mode: the reset synchronizers are bypassed, so i_rst_n_dm and i_rst_n_tck control the
# asynchronous resets, and the debug gate is closed (REQ-DFT-001).
set_case_analysis 1 [get_ports i_dft_scan_mode]

# Leaving scan mode: assert i_rst_n_dm (ASM-015). Scan can leave any value in the software lock,
# the gate and the alarm register.
