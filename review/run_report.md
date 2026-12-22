# Run report — implementation review of 030_RISCV_Debug (2026-12-22)

## Inputs reviewed
- Specification: `spec/VLSIT_RISCV_DEBUG_HDS/VLSIT_RISCV_DEBUG_HDS.md` v0.2 (61 requirements), `modules/M01`-`M06`, `rvdbg_csr.json`.
- RTL: `rtl/*.sv`, `rtl/csr/*.sv`, `rtl/filelist.f` at submodule commit c6e1594 (last RTL change 4f5a5fe, 2026-12-15); library crossings `011_Async2PhaseHandshake` as instantiated.
- Verification: `verification/tb`, `verification/system`, `dv_spec.md`, `bug_report.md`, `sim/regression_summary.md` (170/170 PASS), `sim/faults_summary.md` (15/15), coverage (line 99.07 %).
- Evidence dating was done with `git log` per file. The mtime-based `STALE` flags in `artifacts.json` are false positives caused by the checkout time, except `rtl/param_elab/*.log` (commit c72275b, 0 bytes) and `verification/sim/cdc_logs` (commit 3ce6ee9), which really are older than the last RTL change.

## Method
- Static contract: custom port/parameter comparison (the skill's `vlsit_crosscheck.py` parsed 0 ports from this specification layout): 115/115 ports and 18/18 parameter defaults match.
- Behaviour: 32 review items, cycle-level reading of every RTL module by four parallel reviewer agents, consolidated and spot-checked by the lead reviewer (PB-01, PB-02, PB-04 and the 4 audit-sample items re-read in the RTL).
- Gate: `vlsit_review_gate.py` metrics PASS (no Critical, 0 waivers, closure 100 %, sampling 26 %), 35 rows Pending engineer decision.

## Simulation run during the review (disclosure, rule R-024)
One reviewer agent, before any test plan was presented, built a reduced Icarus model in the session folder (`C:\AIUsage\sessions\2026-12-22_rvdbg-impl-review\scripts\tb_a01`): `u_rst_ctrl`, `u_dtm` (a copy with 16 enum ternaries rewritten as if/else for Icarus), both `m_vlsit_ahs2_top` crossings wired as in the top, and a DM-response model copied from `m_rvdbg_dm_ctrl.sv:342-370`. It reproduced PB-01 (first read after TRST returned 0xAAAA5555 with op 0 instead of 0x00000001) and measured REQ-PERF-001 margin (first busy capture at a CLK-DM/TCK ratio of about 5.6). Nothing in the repository was changed. PB-01 still needs confirmation on the full testbench.

## Approved test plan and results
Approved by the user on 2026-12-22 ("Run T1-T6"). Run on a copy of the RTL and testbench under `C:\AIUsage\sessions\2026-12-22_rvdbg-impl-review\work`; the repository was not changed. The new testcases are in `tests/tb_rvdbg_review_tests.svh`, hooked into the copied `tb_rvdbg_top.sv` by one `include` line and into `run_one` by one dispatch line. Logs are in `tests/logs/`.

Tools: Verilator 5.054 + g++ 13.3 (WSL Ubuntu 24.04) for simulation; Verilator 5.055 (OSS CAD Suite 2026-12-20) for elaboration and lint. Sanity run TC01 on the same CFG-BASE build: PASS.

| ID | Test (testcase, config) | Result | Outcome |
|---|---|---|---|
| T1 | TR01A TRST-only reset, first access a read (CFG-BASE) | FAIL | PB-01 confirmed: dmcontrol read returned 0xAAAA5555 op 0 |
| T1 | TR01B same, CLK-DM = f(TCK)/20, write then read (CFG-BASE) | pass | lost-write variant not reproduced (stays INFERENCE) |
| T2 | TR02 force `reg_gate` = 1 with the enable closed (CFG-ALT) | FAIL | PB-02 confirmed: gate open 3505 cycles with alarm set, DMI write served |
| T2 | TR02B 800 enable transitions 0000/1111, metastability window 100 %, seeds 1-3 (CFG-ALT meta) | FAIL | PB-03 confirmed: 49 / 44 / 45 one-cycle openings, no alarm |
| T3 | TR03 hart reset while the command waits in GO (CFG-BASE) | FAIL | PB-04 confirmed: stale command ran on the reset hart, cmderr 0 |
| T4 | TR04 abstractcs write while busy; dmactive = 0 writes (CFG-BASE) | FAIL | PB-05 confirmed (cmderr 0); PB-06 confirmed (1-cycle ndmreset and hart reset pulses, resethaltreq set) |
| T5 | Elaboration with PARA_HARTID_BASE 0x000F_FFFF/1, 0xFFFF_FFF0/32, positive control 0x0010_0000/1 | FAIL | PB-08 confirmed: only the positive control fires $fatal |
| T6 | Lint -Wall CFG-BASE / ALT / RV32 / MIN and the VLSIT_SYNTHESIS branch | exit 1 everywhere | F-04 confirmed (42 / 39 / 50 / 65 warnings, none functional); F-15 confirmed (MODMISSING TIEH, TIEL, SYNC_2FF_RN) |

## Not assessed
STA and timing closure, CDC/RDC tool analysis, synthesis area/power, gate-level simulation, OpenOCD interoperability, the asynchronous CSR branch. Simulation was possible only through WSL (no native C++ compiler).

## Deliverables (this folder)
`vlsit_impl_2026-12-22.md`, `REVIEW_RVDBG_IMPL.md`, `scorecard.json`, `scorecard.md`, `matrix.csv`, `findings.json`, `gate_findings.json`, `gate_metrics.json`, `gate_audit.json`, `gate_groups.json`, `inventory.json`, `rtl_inventory.json`, `artifacts.json`, `run_report.md`, `tests/`.
