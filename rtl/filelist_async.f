// filelist_async.f - RTL files of the asynchronous wrapper halves, in compile order.
// Tops: m_rvdbg_async_dbg (Debug block) and m_rvdbg_async_noc (NoC side). Read after filelist.f.
// Paths are relative to the folder of this file; run tools from that folder.
// Reused library modules (005_AsyncAPBBridge/rtl).
../../005_AsyncAPBBridge/rtl/m_vlsit_apbcdc_sync.sv
../../005_AsyncAPBBridge/rtl/m_vlsit_apbcdc_mst.sv
../../005_AsyncAPBBridge/rtl/m_vlsit_apbcdc_slv.sv
// IP modules.
m_rvdbg_async_src.sv
m_rvdbg_async_dst.sv
m_rvdbg_async_dbg.sv
m_rvdbg_async_noc.sv
