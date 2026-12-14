// filelist.f - RTL files in compile order (leaf modules first, top last).
// Top module: m_rvdbg_top
// Paths are relative to the folder of this file; run tools from that folder.
// Reused library modules (000_Common/rtl_lib, 011_Async2PhaseHandshake/rtl).
../../000_Common/rtl_lib/m_vlsit_tie.sv
../../000_Common/rtl_lib/m_vlsit_afifo_cell_sync.sv
../../000_Common/rtl_lib/m_vlsit_rst_sync.sv
../../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_src.sv
../../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_dst.sv
../../011_Async2PhaseHandshake/rtl/m_vlsit_ahs2_top.sv
../../000_Common/rtl_cells/VLSIT_CELL_AND2.sv
../../000_Common/rtl_cells/VLSIT_CELL_MUX2.sv
// IP modules.
m_rvdbg_dm_ctrl.sv
m_rvdbg_dm_mem.sv
m_rvdbg_dtm.sv
m_rvdbg_rst_ctrl.sv
m_rvdbg_sba.sv
m_rvdbg_sec.sv
csr/m_vlsit_csr_sync.sv
csr/m_vlsit_csr_rvdbg.sv
m_rvdbg_top.sv
