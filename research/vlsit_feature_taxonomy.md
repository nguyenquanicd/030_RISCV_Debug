# Feature taxonomy — RISC-V debug system (frozen 2026-12-12)

Each source is scored per feature as: `P` explicit presence, `A` explicit absence, `NR` not reported, `AMB` ambiguous. Only `P` counts in a numerator; `P`+`A` form the assessable denominator for product families and repositories. For papers, `P` = substantively discusses the feature.

| ID | Feature | Definition (what counts as P) |
|---|---|---|
| F01 | JTAG TAP + DTM | IEEE 1149.1 TAP with RISC-V DTM registers (IDCODE, dtmcs, dmi) |
| F02 | Alternative debug transport | Non-JTAG or reduced-pin transport to the DM: cJTAG/IEEE 1149.7, SWD/ADIv5/APB access, 1-wire, USB-JTAG bridge, FPGA BSCAN/virtual JTAG, DM on system bus |
| F03 | DMI with clock-domain crossing | DMI bus between DTM and DM, with documented CDC or separate debug clock domain |
| F04 | Run control and reset | haltreq/resumereq, ndmreset and/or hartreset, havereset/ackhavereset |
| F05 | Multi-hart selection | hartsel > 1 hart, hasel/hart array window, haltsum registers |
| F06 | Abstract command: Access Register | cmdtype 0 access to GPR (and CSR/FPR) |
| F07 | Abstract command: Quick Access | cmdtype 1 |
| F08 | Abstract command: Access Memory | cmdtype 2 |
| F09 | Program buffer | progbufsize >= 1 (record size), impebreak |
| F10 | System Bus Access | sbcs/sbaddress/sbdata master on the system bus |
| F11 | Abstract auto-execute | abstractauto (autoexecdata/autoexecprogbuf) |
| F12 | Core Debug Mode (Sdext) | dcsr, dpc, dscratch; single step; ebreak to debug mode |
| F13 | Execution-based DM | DM implemented with debug ROM/RAM executed by the hart in Debug Mode |
| F14 | Address/data match trigger | mcontrol/mcontrol6 (or equivalent hardware breakpoint/watchpoint); record count |
| F15 | Instruction-count trigger | icount |
| F16 | Interrupt/exception triggers | itrigger, etrigger, tmexttrigger |
| F17 | Trigger chaining and actions | chain bit, action select (breakpoint exception vs enter debug mode), trigger-to-trace actions |
| F18 | Halt/resume groups | dmcs2 halt groups / resume groups across harts |
| F19 | External cross-trigger | debug halt/trigger signals to/from other cores, subsystems or pins outside the DM halt groups |
| F20 | Debug authentication | authdata challenge-response or key/password unlock |
| F21 | Debug disable / lock | fuse, life-cycle, secure-boot or register lock disabling debug |
| F22 | Instruction trace encoder (E-Trace) | branch/instruction trace encoder per RISC-V E-Trace or equivalent |
| F23 | Nexus / N-Trace | IEEE-ISTO 5001 / RISC-V N-Trace messages |
| F24 | On-chip trace buffer | trace sink to dedicated SRAM or system memory |
| F25 | Off-chip trace port / funnel | trace pins (PIB), funnel combining several encoders |
| F26 | Data trace | load/store data or address trace |
| F27 | Trace timestamp | timestamp unit for trace |
| F28 | Debug across low power and reset | debug keeps working or is retained across sleep/power gating, reset hold, ndmresetpending, stickyunavail |
| F29 | Host tool support documented | OpenOCD and/or GDB support stated or demonstrated |

Recorded but not ranked: debug specification version claimed (0.11 / 0.13 / 0.13.2 / 1.0).
