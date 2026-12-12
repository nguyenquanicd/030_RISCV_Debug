# Research protocol and search log — RISC-V debug system

Frozen: 2026-12-12. Profile: `full` (R-027). Source mode: `search` (R-026, user choice "Search for everything").

## 1. Question

What functions, features, architecture and microarchitecture does an on-chip debug system of a RISC-V system-on-chip (SoC) need so that a standard JTAG (Joint Test Action Group, IEEE 1149.1) probe and standard host software (OpenOCD, the Open On-Chip Debugger, and GDB, the GNU Debugger) can connect, and how common is each feature in products, papers and open RTL (register-transfer level) designs?

## 2. Scope (user-confirmed blocks)

1. Core debug path: JTAG TAP and Debug Transport Module (DTM), Debug Module Interface (DMI), Debug Module (DM: run control, abstract commands, program buffer, system bus access), core Debug Mode (Sdext: dcsr, dpc, dscratch).
2. Trigger module (Sdtrig): breakpoints, watchpoints, instruction count, interrupt/exception triggers, chaining.
3. Trace: Efficient Trace (E-Trace) and Nexus-based trace (N-Trace) encoders, trace funnel, trace sinks (on-chip RAM, off-chip pins).
4. Multi-core and security: halt groups and cross-triggering, debug authentication and lock, compact JTAG (cJTAG, IEEE 1149.7) 2-wire option.

Application context: general-purpose RISC-V microcontroller and application SoCs of the VLSIT_OPEN_IP_CORE collection (029_CLINT is a sibling IP).

## 3. Inclusion and exclusion criteria

| Class | Included | Excluded |
|---|---|---|
| Product documents | Manufacturer or design-house datasheet, reference manual, core manual or databook of a RISC-V product family that documents at least one debug block above; freely accessible without login | Product briefs, marketing pages, application notes (context only), duplicate revisions of one family |
| Papers | Peer-reviewed journal or conference paper, full text openly accessible, about RISC-V debug, trace, triggers or debug security | Abstract-only records, theses, slides, patents, white papers, preprints without peer-review proof (context only) |
| RTL repositories | Public repository with HDL sources of a debug block, explicit licence, pinned commit | No licence (context only), vendored copies (counted once with their origin) |
| Standards | RISC-V Debug Specification 0.13.2 and 1.0, E-Trace, N-Trace, trace connectors, IEEE 1149.1/1149.7 | Kept as a separate evidence class; not counted toward thresholds |

Date range: 2017 (debug spec 0.13 drafts) to 2026-12-12. Language: English (Chinese documents allowed when an English version does not exist; noted).

## 4. Catalogs and queries

| Date | Catalog | Query | Batch |
|---|---|---|---|
| 2026-12-12 | GitHub (skill script `vlsit_rtl_repo_search.py`) | `riscv debug module jtag dtm`, limit 15 | 1 |
| 2026-12-12 | Web search | `RISC-V core datasheet manual "debug module" "abstract commands" "program buffer" JTAG OpenOCD pdf` | 1 |
| 2026-12-12 | Web search | `RISC-V debug specification hardware implementation paper IEEE "debug module" JTAG trace` | 1 |
| 2026-12-12 | Web search + vendor sites | Per family: `<vendor> <product> reference manual debug module JTAG` | 1 |
| 2026-12-12 | Scholarly indexes (IEEE Xplore, MDPI, arXiv with venue proof, ACM) | `RISC-V debug module`, `RISC-V trace encoder`, `RISC-V JTAG debug`, `secure debug RISC-V` | 1 |
| 2026-12-12 | GitHub API, per named project | riscv-dbg, opentitan rv_dm, rocket-chip, neorv32, scr1, VeeR, hbirdv2, rv_tracer, others | 1 |

Deduplication: product family key per vendor family; papers by DOI then title/authors; repositories by normalized URL, vendored copies counted once with their origin.

## 5. Batch decisions

| Batch | Proposed | Approved by user | Result |
|---|---|---|---|
| 1 | 13 product docs, 15 papers, 15 RTL repos (see `vlsit_batch1_candidates.md`) | Yes, 2026-12-12: D01-D10, P01-P13, R01-R15; D11-D13, P14-P15 skipped | Retained: 10 datasheet families (D10 taken from the pinned rst source after readthedocs 429), 9 papers, 15 repos. Blocked by the publisher site (not bypassed): P03 (IOP 403), P04 (MATEC 403), P05 (IEEE 420), P11 (PoliTo IRIS 403). Shortfall: 1 paper. |
| 1b | User downloads in browser: P03, P04, P05, P11 (option A) | Yes, 2026-12-12 | User supplied P03 and P04 (registered `user-authorized`); P05 failed for the user and was dropped on the user's instruction; P11 not supplied. Deduplication: P10 (Elsevier journal, HAL hal-04667590) is the extension of P07 and is counted once (manifest `work_key` set to P07 DOI). P03/P04 are distinct DOIs by one author group with overlapping content; counted separately, overlap flagged as a limit. Unique papers: 10. |
