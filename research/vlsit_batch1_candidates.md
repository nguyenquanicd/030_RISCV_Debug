# Batch 1 candidates — awaiting user approval (2026-12-12)

Nothing in this list has been downloaded or registered. "Open" = HTTP 200 without login when checked on 2026-12-12. Page numbers are PDF page indices from automatic text search (may be off by 1-2).

## A. Product documents (datasheets / reference manuals) — 15 per batch max

| ID | Title (publisher) | Family key | Rev / date | Direct URL | Open | Notice | Size | Debug coverage | Proposed local file | Note |
|---|---|---|---|---|---|---|---|---|---|---|
| D01 | EIC7700X SoC TRM Part 1 (ESWIN; SiFive P550) | sifive_p5_eswin_eic7700x | Rev 1.1, 2025-01-03 | https://github.com/eswincomputing/EIC7700X-SoC-Technical-Reference-Manual/releases/download/v1.0.0-20250103/EIC7700X_SoC_Technical_Reference_Manual_Part1.pdf | Yes | (c) 2024 ESWIN | 22.8 MB | DM regs, progbuf, SBA, triggers p306-327, halt groups p323, N-Trace encoder/funnel/sink p328+ | ds_eswin_eic7700x_trm_p1.pdf | Official |
| D02 | RP2350 Datasheet (Raspberry Pi; Hazard3) | raspberrypi_hazard3_rp2350 | 2026-11-19 build | https://pip.raspberrypi.com/documents/RP-008373-DS-rp2350-datasheet.pdf | Yes | (c) Raspberry Pi Ltd | 11.1 MB | DM 0.13.2 multi-hart + SBA p85, debug keys/disable p89, cross-core trigger p110, triggers p283 | ds_rpi_rp2350.pdf | DM reached via SWD-DP, not JTAG DTM |
| D03 | ESP32-C6 TRM (Espressif) | espressif_esp32c6 | v1.2, 2026-03 | https://documentation.espressif.com/esp32-c6_technical_reference_manual_en.pdf | Yes | (c) Espressif | 12.7 MB | DM 0.13 p71, triggers p76-81, trace encoder Ch.2, cross-trigger p83, USB-Serial-JTAG Ch.32 | ds_espressif_esp32c6_trm.pdf | Official |
| D04 | R9A02G021 User's Manual: Hardware (Renesas) | renesas_r9a02g021 | Rev 1.10, 2024-02 | https://www.renesas.com/en/document/mah/r9a02g021-users-manual-hardware | Yes | (c) Renesas | 8.8 MB | cJTAG p50, debug authentication p52, DM/DTM, full register spec p89-100 | ds_renesas_r9a02g021_um.pdf | Best register detail |
| D05 | RZ/Five User's Manual: Hardware (Renesas; Andes AX45MP) | andes_ax45mp_rzfive | Rev 1.30, 2025-06 | https://www.renesas.com/en/document/mah/rzfive-group-users-manual-hardware | Yes | (c) Renesas | 16.9 MB | Debug interface Ch.43 p2412-2419, DM via system bus and DTM | ds_renesas_rzfive_um.pdf | Official |
| D06 | QingKeV2 Debug Manual (WCH) | wch_qingke_v2 | V1.0, 2023-02 | https://raw.githubusercontent.com/openwch/ch32v003/main/RISC-V%20QingKeV2%20Microprocessor%20Debug%20Manual.pdf | Yes | WCH, no licence stated | 0.5 MB | 1-wire SDI transport, DM regs 0.13.2 | ds_wch_qingke_v2_debug.pdf | Official openwch repo |
| D07 | PolarFire SoC MSS TRM (Microchip; SiFive U54/E51) | microchip_polarfire_soc | DS60001702S, 2026-06 | https://ww1.microchip.com/downloads/aemDocuments/documents/FPGA/ProductDocuments/ReferenceManuals/PolarFire_SoC_FPGA_MSS_Technical_Reference_Manual_VC.pdf | Yes | (c) Microchip | 2.7 MB | Debug p28-33 (0.13), trace p33-39 | ds_microchip_polarfire_mss_trm.pdf | Official |
| D08 | OpenC906 User Manual (T-Head, Chinese, official repo) | thead_c906 | 2024-06-27 | https://github.com/XUANTIE-RV/openc906/tree/main/doc | Yes | Apache-2.0 repo | 3.6 MB | Debug chapter: DM regs, progbuf, SBA, mcontrol, spec 0.13.2 | ds_thead_openc906_um_zh.pdf | Chinese (English only on a course mirror) |
| D09 | CV32E40P User Manual, Debug & Trigger (OpenHW) | openhw_cv32e40p | latest HTML, 2026-04 | https://docs.openhwgroup.org/projects/cv32e40p-user-manual/en/latest/debug.html | Yes | Solderpad (repo) | HTML | Core-side 0.13.2, 1 trigger | ds_openhw_cv32e40p_debug.html | Design org, HTML |
| D10 | Ibex Debug Support + OpenTitan rv_dm (lowRISC) | lowrisc_ibex_opentitan | living HTML | https://ibex-core.readthedocs.io/en/latest/03_reference/debug.html | Yes | Apache-2.0 (repo) | HTML | Core-side triggers; rv_dm life-cycle gated debug | ds_lowrisc_ibex_debug.html | Design org, HTML |
| D11 | SiFive U74 Core Complex Manual | sifive_u7 | 21G3.02.00 | https://www.scs.stanford.edu/~zyedidia/docs/sifive/sifive-u74.pdf | Yes | (c) SiFive, all rights reserved | 1.6 MB | Full debug chapter p207-229 incl. halt groups, SBA | ds_sifive_u74_ccm.pdf | **Third-party mirror** — not canonical |
| D12 | SiFive FE310-G002 Manual | sifive_e3_fe310 | v1p4 | https://www.scs.stanford.edu/~zyedidia/docs/sifive/sifive-fe310.pdf | Yes | (c) SiFive | 1.8 MB | Debug + JTAG DTM p114-123 | ds_sifive_fe310_g002.pdf | **Third-party mirror** — not canonical |
| D13 | nRF54L15 Datasheet, VPR chapter (Nordic) | nordic_vpr_nrf54l | — | https://docs.nordicsemi.com/r/bundle/ps_nrf54l15/page/vpr.html | Not verified (403) | — | HTML | DMCONTROL/DMSTATUS/authdata via AUX-AP (snippet) | — | Unverified |

Rejected: StarFive JH7110 (no debug chapter, duplicates U74), Nuclei Bumblebee / GD32VF103 (no DM content), Andes AX45MP manual and SiFive portal (login), ESP32-C3 (same family line as D03), K210, BL602/BL808, Codasip, X280 (login or no debug content).

## B. Papers — 15 per batch max

| ID | Title / venue / DOI | Full text | OA basis | Topic | Counts? |
|---|---|---|---|---|---|
| P01 | Portable, Compact, Fault-Tolerant Processor for Spaceflight — MDPI Aerospace 2026, 10.3390/aerospace13050464 | https://www.mdpi.com/2226-4310/13/5/464/pdf | CC BY 4.0 | DM 1.0, progbuf, SBA, Sdtrig, OpenOCD | Yes |
| P02 | FPGA Prototyping: On-chip DM for RISC-V SoC, OpenOCD over JTAG — PAJES 2025, 10.5505/pajes.2025.95694 | https://pdf.journalagent.com/pajes/pdfs/PAJES-95694-RESEARCH_ARTICLE-BAL.pdf | Diamond OA, licence not stated | DM + DTM + OpenOCD | Yes if content readable (Turkish) |
| P03 | A fast on-chip debugging design for RISC-V — J. Phys. Conf. Ser. 1976, 2021, 10.1088/1742-6596/1976/1/012056 | https://iopscience.iop.org/article/10.1088/1742-6596/1976/1/012056/pdf | CC BY 3.0 | JTAG debug, breakpoints | Yes |
| P04 | A novel method for on-chip debugging based on RISC-V — MATEC 355, 2022, 10.1051/matecconf/202235503055 | https://www.matec-conferences.org/articles/matecconf/pdf/2022/02/matecconf_icpcm2022_03055.pdf | CC BY | Run control, breakpoints | Yes (check overlap with P03) |
| P05 | A Secure JTAG Wrapper for SoC Testing and Debugging — IEEE Access 2022, 10.1109/ACCESS.2022.3164712 | https://ieeexplore.ieee.org/ielx7/6287639/9668973/09749066.pdf | CC BY 4.0 | Debug-port authentication on SCR1 | Yes |
| P06 | DeTRAP: Return Address Protection With Debug Triggers — IEEE SecDev 2024, 10.1109/SecDev61143.2024.00021 | https://arxiv.org/pdf/2408.17248 | arXiv non-exclusive | Sdtrig triggers | Yes (arXiv version of accepted paper) |
| P07 | CFI Verification System based on RISC-V Instruction Trace Encoder — Euromicro DSD 2022, 10.1109/DSD57027.2022.00067 | HAL author version | Green | E-Trace encoder | Yes if HAL accessible |
| P08 | CIFER — IEEE HOST 2023, 10.1109/HOST55118.2023.10133542 | https://hal.science/hal-04667634/document | Green | Trace encoder extension | Yes if HAL accessible |
| P09 | CCFI Verification Scheme Based on RISC-V Trace Encoder — Springer LNCS 2023, 10.1007/978-3-031-29497-6_3 | https://hal.science/hal-04667799v1/document | Green | Trace encoder | Yes if HAL accessible |
| P10 | Experimental EMFI detection using Trace Verifier — Microproc. Microsyst. 2023, 10.1016/j.micpro.2023.104968 | https://hal.science/hal-04667590/document | Accepted manuscript | Trace-based fault detection | Yes if accessible |
| P11 | Exploiting post-silicon debug hardware ... STL — IEEE VTS 2022, 10.1109/VTS52500.2021.9794219 | PoliTo IRIS camera-ready | Green | Debug observability | Yes |
| P12 | A RISC-V Processor Design for Transparent Tracing — MDPI Electronics 2020, 10.3390/electronics9111873 | https://www.mdpi.com/2079-9292/9/11/1873/pdf | CC BY | Trace pipeline | Yes |
| P13 | FPGA Open-Source HW-SW Framework for Side-Channel Research — IEEE TC 2025, 10.1109/TC.2025.3551936 | https://arxiv.org/pdf/2407.17432 | CC BY 4.0 | Debug infrastructure (secondary) | Yes (secondary relevance) |
| P14 | Cultivating Security: Debug Authentication for SoC Root of Trust — VLSI-SoC 2025 | Research Square preprint only | Preprint | DM authentication | **No** (only pre-review copy) — context |
| P15 | Efficient Trace for RISC-V in CVA6 — RISC-V Summit Europe 2025 | https://arxiv.org/pdf/2504.01972 | arXiv | E-Trace encoder | **No** (2-page extended abstract) — context |

Gap: no open-access peer-reviewed paper found on halt groups / cross-trigger or on pulp riscv-dbg / OpenTitan rv_dm.

## C. RTL repositories — cited at pinned commit, nothing downloaded (add-repo)

| ID | Repository | Licence | HDL | Commit | TB | Covers | Relation |
|---|---|---|---|---|---|---|---|
| R01 | pulp-platform/riscv-dbg | SHL-0.51 | SV | 643607e19df3435cfd77cc56143e2637f5900a6e | yes | TAP/DTM, DMI CDC, DM, progbuf 8, SBA, 0.13.2 | origin |
| R02 | lowRISC/opentitan (hw/ip/rv_dm) | Apache-2.0 | SV | db7b58618a904a9223fce5dd40d64997b26fba4f | yes (UVM) | TL-UL wrapper, life-cycle debug gating | vendors R01 |
| R03 | chipsalliance/rocket-chip | Apache-2.0 / BSD-3 | Chisel | 052ab7b5bfc43d21022399bdb3561874286a3eaa | sim harness | DM, DTM, SBA, auth, halt groups, trace encoder/sink | origin |
| R04 | stnolting/neorv32 | BSD-3-Clause | VHDL | 6a05f82e0974fd8ca74af5399ed0455738667a7d | yes | DM 1.0 (4 harts), DTM, authenticator, Sdtrig | origin |
| R05 | syntacore/scr1 | SHL-2.0 | SV | 6a4ed70df7f45f639d9b066e44d13eff760357eb | yes | TAP, DMI, DM, HDU, TDU triggers | origin |
| R06 | chipsalliance/Cores-VeeR-EL2 | Apache-2.0 | SV/Verilog | 3cefefd15d1ee5768da16d41dda1372dddf9fa0b | yes | TAP, DMI, DM, SBA, triggers | origin (EH1 same lineage) |
| R07 | XUANTIE-RV/openc906 | Apache-2.0 | Verilog | b0c06eb1f8b3bae663bd8b87eac89ff48e68a57f | yes | DTM (2-wire pins?), DM multi-hart, auth, SBA AXI, triggers | origin |
| R08 | riscv-mcu/e203_hbirdv2 | Apache-2.0 | Verilog | 9f3e34f337f5d0a1236a285871ffa2032491617a | yes | DTM, DM — legacy spec 0.11 | origin |
| R09 | SpinalHDL/SpinalHDL (lib) | MIT (lib) | SpinalHDL | 398ca6ed5780ac965766a24d347ce13091a0d016 | yes | DM 1.0, DTM JTAG + SWD | origin |
| R10 | SpinalHDL/VexiiRiscv | MIT | SpinalHDL | 50cd27b0b38f321dd42dce490e647fb73a5ffb20 | yes | core debug + triggers | uses R09 |
| R11 | pulp-platform/rv_tracer | SHL-0.51 | SV | b7e65fd780ae76eeb7dc5ad67851d1fb00804929 | yes | E-Trace branch-trace encoder | origin (vendored in cva6) |
| R12 | lowRISC/ibex | Apache-2.0 | SV | 9552204b7c4cceede6df298ecab94858fdd514bb | yes | core-side debug, triggers | origin |
| R13 | openhwfoundation/cva6 | SHL-0.51 | SV | b5bb9983a7e97002a8dbda27586a1f9efa680235 | yes | Sdtrig trigger module, vJTAG DMI | DM = R01 submodule |
| R14 | OpenXiangShan/XiangShan | MulanPSL-2.0 | Chisel | c0b1d3f90c9db39dabc14435ce7d97f99124b7aa | difftest | Sdtrig, trace interface | DM = R03 |
| R15 | mfkiwl/cjtag_bridge | BSD-3-Clause | VHDL | bd4131c91f6926aa8af4563de7f9f6c0f5d7c3a5 | yes | cJTAG 2-wire to JTAG bridge | copy of deleted stnolting original |

Rejected: picorv32, darkriscv, ultraembedded/riscv (no DM), openc910 (proprietary HAD, non-standard), pulp trace_debugger (superseded by R11), bluespec RISCV_Debug_Module (Bluespec only, fallback), unlicensed small repos. No N-Trace or trace-funnel RTL found.
