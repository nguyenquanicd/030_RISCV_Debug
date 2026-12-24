# ------------------------------------------------------------------------------------------------
# Project : VLSIT_OPEN_IP_CORE - 030 RISC-V debug system
# File    : m_rvdbg_top.sdc
# Purpose : Timing constraints of m_rvdbg_top (REQ-PD-001, HDS 17.1, EXC-001 to EXC-006),
#           functional mode. Synopsys syntax (Design Compiler, PrimeTime); units ns and pF.
#           Not yet run through a synthesis or STA tool.
# ------------------------------------------------------------------------------------------------

set T_CLK_DM   1.25
set T_CLK_TCK  20.0

# Clocks (17.1.1).
create_clock -name CLK_DM  -period $T_CLK_DM  [get_ports i_clk_dm]
create_clock -name CLK_TCK -period $T_CLK_TCK [get_ports i_clk_tck]
set_clock_uncertainty -setup 0.10 [get_clocks CLK_DM]
set_clock_uncertainty -hold  0.05 [get_clocks CLK_DM]
set_clock_uncertainty 0.50 [get_clocks CLK_TCK]

# EXC-001 to EXC-003: one CLK-DM period for every path between the clocks, both directions,
# measured without clock latency. This covers the toggles and the bundled payload of
# u_dmi_req_cdc and u_dmi_resp_cdc (u_src/reg_data to u_dst/reg_data), so no cell names are needed.
# Do not add set_clock_groups -asynchronous or a setup false path between the clocks: both have
# priority over set_max_delay and would remove this limit.
set_max_delay $T_CLK_DM -ignore_clock_latency -from [get_clocks CLK_TCK] -to [get_clocks CLK_DM]
set_max_delay $T_CLK_DM -ignore_clock_latency -from [get_clocks CLK_DM]  -to [get_clocks CLK_TCK]
set_false_path -hold -from [get_clocks CLK_TCK] -to [get_clocks CLK_DM]
set_false_path -hold -from [get_clocks CLK_DM]  -to [get_clocks CLK_TCK]

# EXC-004: asynchronous levels into the synchronizers of u_sec (CDC-003).
set_false_path -from [get_ports {i_ctrl_debug_en* i_sts_hart_in_rst* i_sts_hart_unavailable* \
                                 i_sts_ndmreset_pending i_ctrl_ext_trigger*}]

# EXC-005: asynchronous reset pins. The synchronized release inside the IP stays checked.
set_false_path -from [get_ports {i_rst_n_dm i_rst_n_tck}]

# EXC-006: functional mode.
set_case_analysis 0 [get_ports i_dft_scan_mode]

# JTAG interface (17.1.2): inputs sampled on the rising edge, outputs from the falling edge.
set_input_delay  -clock CLK_TCK -max 8.0 [get_ports {i_jtag_tms i_jtag_tdi}]
set_input_delay  -clock CLK_TCK -min 1.0 [get_ports {i_jtag_tms i_jtag_tdi}]
set_output_delay -clock CLK_TCK -clock_fall -max  8.0 [get_ports {o_jtag_tdo o_jtag_tdo_oe}]
set_output_delay -clock CLK_TCK -clock_fall -min -1.0 [get_ports {o_jtag_tdo o_jtag_tdo_oe}]
set_input_transition 2.0 [get_ports {i_clk_tck i_jtag_tms i_jtag_tdi}]
set_load 10.0 [get_ports {o_jtag_tdo o_jtag_tdo_oe}]

# CLK-DM interfaces (17.1.2): default external delay of 60 % of the period. The SoC replaces it.
# i_auth_ok is synchronous to CLK-DM and must come from flops (integration rule of CDC-003).
set RVDBG_IO_DELAY [expr {0.6 * $T_CLK_DM}]
set dm_in  [get_ports {i_axi_* i_apb_* i_auth_*}]
set dm_out [get_ports {o_axi_* o_apb_* o_auth_* o_ctrl_* o_sec_alarm o_int_rvdbg}]
set_input_delay  -clock CLK_DM -max $RVDBG_IO_DELAY $dm_in
set_input_delay  -clock CLK_DM -min 0.0 $dm_in
set_output_delay -clock CLK_DM -max $RVDBG_IO_DELAY $dm_out
set_output_delay -clock CLK_DM -min 0.0 $dm_out
