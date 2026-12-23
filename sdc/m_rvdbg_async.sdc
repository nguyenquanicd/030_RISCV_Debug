# ------------------------------------------------------------------------------------------------
# Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system
# Author  : Nguyen Quan and Claude (user)
# File    : m_rvdbg_async.sdc
# Purpose : Timing constraints of the asynchronous wrapper halves (HDS 6.6 and 17.1.3, EXC-007 to
#           EXC-009). Read it at the level that contains both halves (TOP). Set the two instance
#           paths and the two periods for the SoC. Synopsys syntax (Design Compiler, PrimeTime);
#           not yet run through an STA tool.
# ------------------------------------------------------------------------------------------------

# Integration values: instance paths of the halves and clock periods in ns.
set RVDBG_ASYNC_DBG  u_dbg_block/u_rvdbg_async_dbg
set RVDBG_ASYNC_NOC  u_noc_block/u_rvdbg_async_noc
set T_CLK_DM         1.25
set T_CLK_NOC        1.00

# Clock names; create the clocks at their SoC sources when they do not exist yet.
set CLK_DM_NAME      CLK_DM
set CLK_NOC_NAME     CLK_NOC

# Bundled payload rule: a toggle needs at least 2 receiving-clock edges in its synchronizer before
# the payload is captured. Payload and toggle therefore get a maximum delay of one period of the
# faster clock, which leaves one receiving period of margin.
set RVDBG_CDC_MAX [expr {min($T_CLK_DM, $T_CLK_NOC)}]

# EXC-007: every path between the halves, both directions, measured without clock latency.
# Do not put CLK_DM and CLK_NOC in set_clock_groups -asynchronous and do not declare a false path
# between them: both have priority over set_max_delay and would remove this limit.
set noc_pins [get_pins $RVDBG_ASYNC_NOC/o_cdc_*]
set dbg_pins [get_pins $RVDBG_ASYNC_DBG/o_cdc_*]
set_max_delay $RVDBG_CDC_MAX -ignore_clock_latency \
  -from [get_clocks $CLK_NOC_NAME] -through $noc_pins -to [get_clocks $CLK_DM_NAME]
set_max_delay $RVDBG_CDC_MAX -ignore_clock_latency \
  -from [get_clocks $CLK_DM_NAME] -through $dbg_pins -to [get_clocks $CLK_NOC_NAME]
set_false_path -hold -from [get_clocks $CLK_NOC_NAME] -through $noc_pins -to [get_clocks $CLK_DM_NAME]
set_false_path -hold -from [get_clocks $CLK_DM_NAME] -through $dbg_pins -to [get_clocks $CLK_NOC_NAME]

# EXC-008: DM reset pin of both halves. Assertion is asynchronous; the release is synchronized in
# each half, so recovery and removal of the synchronized reset stay checked.
set_false_path -through [get_pins $RVDBG_ASYNC_NOC/i_rst_n_dm]
set_false_path -through [get_pins $RVDBG_ASYNC_DBG/i_rst_n_dm]

# EXC-009: functional mode, scan bypass of the resets off.
set_case_analysis 0 [get_pins $RVDBG_ASYNC_NOC/i_dft_scan_mode]
set_case_analysis 0 [get_pins $RVDBG_ASYNC_DBG/i_dft_scan_mode]

# i_rst_n_noc has no exception: ASM-013 requires a CLK-NOC flop as its source, so it is timed.
