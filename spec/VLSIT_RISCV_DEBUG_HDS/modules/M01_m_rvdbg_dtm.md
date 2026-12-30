---
module: "m_rvdbg_dtm"
top_specification: "../VLSIT_RISCV_DEBUG_HDS.md"
revision: "0.3"
---

# M01. m_rvdbg_dtm module specification

This file is one section of the IP specification (rules R-081 to R-084). The TOP specification `../VLSIT_RISCV_DEBUG_HDS.md` holds the IP-level requirements, interfaces, registers and PPA targets; this file narrows them to one module and adds only what the module needs. Refer to the TOP specification instead of copying it. Every behavior traces to a requirement of the TOP specification (`REQ-...`).

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_rvdbg_dtm` |
| Parent and instance names | `m_rvdbg_top/u_dtm` |
| Purpose | JTAG Debug Transport Module: the IEEE 1149.1 TAP controller with a 5-bit IR, IDCODE and BYPASS, and the `dtmcs` and `dmi` data registers of REF-001 §6.1. It launches a DMI request after each accepted `dmi` scan and stores the response for the next Capture-DR. |
| TOP requirements implemented | REQ-IF-001 to REQ-IF-007, REQ-PERF-001 |
| Clock and reset domains | CLK-TCK with RST-TCK (TAP) and RST-DMI (DMI path, DEC-035); falling-edge flops for TDO and Update actions (TOP section 7.1) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | TAP controller, IR length 5, IDCODE and BYPASS | Always | REQ-IF-001 to REQ-IF-004 |
| MF-02 | `dtmcs`: version 1, abits `PARA_DMI_ABITS`, idle 2, `dmireset`, `dtmhardreset` | Always | REQ-IF-005 |
| MF-03 | `dmi` register, sticky busy, DMI request and response | Always | REQ-IF-006, REQ-IF-007 |
| MF-04 | DMI address wider than 7 bits, for a debug network (TOP 6.7) | `PARA_DMI_ABITS` > 7 | REQ-IF-005, REQ-IF-006 |
| MF-05 | Failed DMI response reported as `dmistat` = 2 (TOP 6.7) | `PARA_DMI_ERR_EN` = 1 | REQ-IF-012 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | TAP state and IR | TCK rising edge with TMS | State of TOP FSM `tap`; IR updated on the Update-IR falling edge | 1 | REQ-IF-001 |
| MFN-02 | IDCODE and BYPASS scan | Shift-DR with IR = 0x01 or BYPASS | `o_jtag_tdo` shifts `PARA_IDCODE` LSB first, or one bypass bit | 1 per bit | REQ-IF-004 |
| MFN-03 | `dtmcs` read and write | Capture-DR and Update-DR with IR = 0x10 | Constant fields captured; `dmireset` clears `dmistat`; `dtmhardreset` moves FSM `dmi` to DROP when a request is outstanding, clears `dmistat` and clears the copies of address, data, op and response, but keeps the sequence bit (BUG-035) | 1 | REQ-IF-005 |
| MFN-04 | DMI request | Update-DR with IR = 0x11, op 1 or 2, FSM `dmi` IDLE, `dmistat` = 0 | `o_dmi_req` pulse with the payload and a toggled sequence bit | 1 | REQ-IF-007 |
| MFN-05 | DMI response and busy | `i_dmi_resp_data[34]` equal to the request sequence bit; Capture-DR while waiting | Response stored; op 0 captured (op 2 only with `PARA_DMI_ERR_EN` = 1, MFN-06); op 3 and sticky `dmistat` = 3 while waiting | 1 | REQ-IF-006 |
| MFN-06 | DMI failure (`PARA_DMI_ERR_EN` = 1) | Matching response with op 2 in state WAIT | Sticky `dmistat` = 2, also over a `dmireset` in the same cycle; `reg_fail_seen` records that a Capture-DR of `dmi` showed it, and only then `dmireset` clears it; `dtmhardreset` always clears it | 1 | REQ-IF-012 |

## 4. Architecture

### 4.1 Function blocks and child instances

Function blocks are logic written directly in the RTL of this module (dashed outline in 4.2); child instances have a solid outline.

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| TAP controller | function | FSM `tap` (TOP 10.1) and the decode of the 16 states | 4-bit state register | `i_jtag_tms` | All blocks: capture, shift, update strobes |
| Instruction register | function | 5-bit IR shift stage and the parallel IR (falling edge) | 5-bit shift, 5-bit IR | TAP controller, `i_jtag_tdi` | Register select, TDO output |
| IDCODE and BYPASS | function | 32-bit IDCODE shift register loaded with `PARA_IDCODE`, 1-bit BYPASS | 33 flops | TAP controller, `i_jtag_tdi` | TDO output |
| dtmcs register | function | 32-bit `dtmcs` shift register; capture of version, abits, idle, `dmistat`; update of `dmireset` and `dtmhardreset` | 32-bit shift | TAP controller, DMI control | DMI control, TDO output |
| dmi register | function | 41-bit `dmi` shift register (address 7, data 32, op 2) | 41-bit shift | TAP controller, DMI control | DMI control, TDO output |
| DMI control | function | FSM `dmi` (TOP 10.1), sticky `dmistat`, sequence bit, request payload register, response register | 2-bit state, 2-bit `dmistat`, 1-bit sequence, 41-bit request (address 7, data 32, op 2) plus the sequence bit, 1-bit launch flag, 32-bit response data (the capture op comes from `dmistat` and busy) | dmi register, dtmcs register, `i_dmi_resp_data` | `o_dmi_req`, `o_dmi_req_data`, dmi register capture |
| TDO output | function | Selects the LSB of the selected shift register and drives TDO and its enable on the falling TCK edge | 2 falling-edge flops | All shift registers, TAP controller | `o_jtag_tdo`, `o_jtag_tdo_oe` |

### 4.2 Block diagram

![Block diagram of m_rvdbg_dtm: dashed blocks are function blocks, solid blocks are child instances](figures/bd_dtm/m_rvdbg_dtm_block_diagram.svg)

```json
{
  "page_name": "BLOCK_DIAGRAM",
  "out_name": "m_rvdbg_dtm_block_diagram.drawio",
  "table_suffix": "",
  "layout": {
    "gap_h": 100,
    "gap_v": 90,
    "margin": 40,
    "block_h": 60
  },
  "top": {
    "frame_label": [
      "m_rvdbg_dtm",
      "(module)"
    ],
    "block_label": [
      "m_rvdbg_dtm",
      "(module)"
    ],
    "block_row": [
      "m_rvdbg_dtm (module)",
      "JTAG Debug Transport Module",
      "Section 1"
    ]
  },
  "frame_row": [
    "m_rvdbg_dtm frame",
    "JTAG Debug Transport Module: the IEEE 1149",
    "Section 1"
  ],
  "frame_interfaces": [],
  "blocks": [
    {
      "key": "TAP",
      "label": [
        "TAP controller",
        "(function)"
      ],
      "width": 160,
      "row": 0,
      "col": 0,
      "row_name": "TAP controller (function)",
      "function": "FSM tap (TOP 10.1) and the decode of the 16 states",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "IR",
      "label": [
        "Instruction register",
        "(function)"
      ],
      "width": 240,
      "row": 0,
      "col": 1,
      "row_name": "Instruction register (function)",
      "function": "5-bit IR shift stage and the parallel IR (falling edge)",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "TDO",
      "label": [
        "TDO output",
        "(function)"
      ],
      "width": 120,
      "row": 0,
      "col": 2,
      "row_name": "TDO output (function)",
      "function": "Selects the LSB of the selected shift register and drives TDO and its enable on the falling TCK edge",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "IDC",
      "label": [
        "IDCODE and BYPASS",
        "(function)"
      ],
      "width": 200,
      "row": 1,
      "col": 0,
      "row_name": "IDCODE and BYPASS (function)",
      "function": "32-bit IDCODE shift register loaded with PARA_IDCODE, 1-bit BYPASS",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "DTMCS",
      "label": [
        "dtmcs register",
        "(function)"
      ],
      "width": 160,
      "row": 1,
      "col": 1,
      "row_name": "dtmcs register (function)",
      "function": "32-bit dtmcs shift register; capture of version, abits, idle, dmistat; update of dmireset and dtmhardreset",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "DMIR",
      "label": [
        "dmi register",
        "(function)"
      ],
      "width": 140,
      "row": 1,
      "col": 2,
      "row_name": "dmi register (function)",
      "function": "41-bit dmi shift register (address 7, data 32, op 2)",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "CTL",
      "label": [
        "DMI control",
        "(function)"
      ],
      "width": 140,
      "row": 2,
      "col": 2,
      "row_name": "DMI control (function)",
      "function": "FSM dmi (TOP 10.1), sticky dmistat, sequence bit, request payload register, response register",
      "source": "Section 4.1",
      "block_type": "function"
    }
  ],
  "connectors": [
    {
      "id": "TST",
      "src": "TAP",
      "src_side": "R",
      "dst": "IR",
      "dst_side": "L"
    },
    {
      "id": "TSD",
      "src": "TAP",
      "src_side": "B",
      "dst": "IDC",
      "dst_side": "T"
    },
    {
      "id": "IRS",
      "src": "IR",
      "src_side": "B",
      "dst": "DTMCS",
      "dst_side": "T"
    },
    {
      "id": "SO",
      "src": "IR",
      "src_side": "R",
      "dst": "TDO",
      "dst_side": "L"
    },
    {
      "id": "DSO",
      "src": "DMIR",
      "src_side": "T",
      "dst": "TDO",
      "dst_side": "B"
    },
    {
      "id": "DCS",
      "src": "DTMCS",
      "src_side": "R",
      "dst": "DMIR",
      "dst_side": "L"
    },
    {
      "id": "DMU",
      "src": "DMIR",
      "src_side": "B",
      "dst": "CTL",
      "dst_side": "T"
    }
  ],
  "externals": [
    {
      "id": "JTAG",
      "block": "TAP",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "JTAG",
        "TMS TDI"
      ]
    },
    {
      "id": "TDOO",
      "block": "TDO",
      "side": "R",
      "dir": "out",
      "pos": 0,
      "text": [
        "TDOO",
        "TDO, TDO enable"
      ]
    },
    {
      "id": "DREQ",
      "block": "CTL",
      "side": "B",
      "dir": "out",
      "pos": -30,
      "text": [
        "DREQ"
      ]
    },
    {
      "id": "DRSP",
      "block": "CTL",
      "side": "R",
      "dir": "in",
      "pos": 0,
      "text": [
        "DRSP"
      ]
    }
  ],
  "nets": [],
  "interfaces": [
    {
      "id": "JTAG",
      "name": "JTAG inputs",
      "category": "standard protocol (IEEE 1149.1)",
      "active": "probe -> TAP controller",
      "signals": "i_jtag_tms, i_jtag_tdi, i_clk_tck, i_rst_n_tck"
    },
    {
      "id": "TST",
      "name": "TAP strobes to the IR",
      "category": "internal control",
      "active": "TAP controller -> Instruction register",
      "signals": "capture_ir, shift_ir, update_ir, tlr"
    },
    {
      "id": "TSD",
      "name": "TAP strobes to the data registers",
      "category": "internal control",
      "active": "TAP controller -> IDCODE and BYPASS (and the other data registers)",
      "signals": "capture_dr, shift_dr, update_dr, tlr"
    },
    {
      "id": "IRS",
      "name": "Selected instruction",
      "category": "internal control",
      "active": "Instruction register -> data registers",
      "signals": "ir_sel_idcode, ir_sel_dtmcs, ir_sel_dmi, ir_sel_bypass"
    },
    {
      "id": "SO",
      "name": "Serial outputs of the IR and the IDCODE, BYPASS and dtmcs registers",
      "category": "internal data",
      "active": "Instruction register -> TDO output",
      "signals": "ir_shift[0], idcode_shift[0], bypass_reg, dtmcs_shift[0]"
    },
    {
      "id": "DSO",
      "name": "Serial output of the dmi register",
      "category": "internal data",
      "active": "dmi register -> TDO output",
      "signals": "dmi_shift[0]"
    },
    {
      "id": "DCS",
      "name": "dtmcs actions to the dmi path",
      "category": "internal control",
      "active": "dtmcs register -> dmi register",
      "signals": "dmireset, dtmhardreset"
    },
    {
      "id": "DMU",
      "name": "dmi update and capture",
      "category": "internal data",
      "active": "dmi register -> DMI control",
      "signals": "dmi_shift[40:0] at Update-DR; capture data 34 bits and op from DMI control"
    },
    {
      "id": "TDOO",
      "name": "TDO pins",
      "category": "standard protocol (IEEE 1149.1)",
      "active": "TDO output -> probe",
      "signals": "o_jtag_tdo, o_jtag_tdo_oe"
    },
    {
      "id": "DREQ",
      "name": "DMI request",
      "category": "internal handshake",
      "active": "DMI control -> u_dmi_req_cdc",
      "signals": "o_dmi_req, o_dmi_req_data"
    },
    {
      "id": "DRSP",
      "name": "DMI response",
      "category": "internal handshake",
      "active": "u_dmi_resp_cdc -> DMI control",
      "signals": "i_dmi_resp_data"
    }
  ],
  "legend_note": "The enclosing frame is m_rvdbg_dtm. Dashed blocks are function blocks of its own RTL; solid blocks are child instances. Clock and reset trees are not drawn.",
  "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-2. Block diagram of m_rvdbg_dtm: dashed blocks are function blocks, solid blocks are child instances. Source: `figures/bd_dtm/m_rvdbg_dtm_block_diagram.drawio` (draw.io, VLSIT library, drawn by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| `i_clk_tck` | input | 1 | clock | CLK-TCK | N/A: a clock has no qualifier | JTAG test clock TCK | TOP port of the same name |
| `i_rst_n_tck` | input | 1 | reset | CLK-TCK | N/A: an input has no reset value | RST-TCK from `u_rst_ctrl` (`o_rst_n_tck_sync`): resets FSM `tap`, the IR, the scan registers and TDO | `u_rst_ctrl` |
| `i_rst_n_dmi` | input | 1 | reset | CLK-TCK | N/A: an input has no reset value | RST-DMI from `u_rst_ctrl` (`o_rst_n_dmi_sync`): the DM reset released in CLK-TCK; resets FSM `dmi`, the sequence bit, the request and response registers and `dmistat`; not asserted by TRST* (DEC-035, BUG-026) | `u_rst_ctrl` |
| `i_jtag_tms` | input | 1 | data (sampled at every TCK rising edge) | CLK-TCK | N/A (the pad pull-up gives 1, REF-006 §3.3.1 b) | JTAG test mode select TMS | TOP port of the same name |
| `i_jtag_tdi` | input | 1 | data (valid in Shift-IR and Shift-DR) | CLK-TCK | N/A (the pad pull-up gives 1) | JTAG test data input TDI | TOP port of the same name |
| `o_jtag_tdo` | output | 1 | data (valid while `o_jtag_tdo_oe` = 1) | CLK-TCK | 0 | JTAG test data output TDO | TOP port of the same name |
| `o_jtag_tdo_oe` | output | 1 | level | CLK-TCK | 0 | TDO output enable for the tri-state pad; 1 only in Shift-IR and Shift-DR | TOP port of the same name |
| `o_dmi_req` | output | 1 | pulse (1 TCK cycle) | CLK-TCK | 0 | Launch of a DMI request; it rises at the Update-DR falling edge that accepts the scan | `u_dmi_req_cdc` `i_req` |
| `o_dmi_req_data` | output | `PARA_DMI_ABITS` + 35 (42) | data (stable from `o_dmi_req` until the next launch) | CLK-TCK | 0 | Request payload: bit `PARA_DMI_ABITS` + 34 (41) sequence, address from bit 34 up, 33:2 data, 1:0 op | `u_dmi_req_cdc` `i_data` |
| `i_dmi_resp_data` | input | 35 | data (new when bit 34 changes) | CLK-TCK | N/A: an input has no reset value | Response payload: bit 34 sequence, 33:2 data, 1:0 op (always 0 from the DM of this IP; read only with `PARA_DMI_ERR_EN` = 1) | `u_dmi_resp_cdc` `o_data` |

### 5.2 Interface groups and protocol

- **JTAG pins**: IEEE 1149.1 (REF-006): TMS and TDI sampled at the TCK rising edge; TDO changes at the falling edge and is enabled only in Shift-IR and Shift-DR (TOP 6.3 IF-001).
- **DMI request** (`o_dmi_req`, `o_dmi_req_data`): one-cycle request to `u_dmi_req_cdc` (IP 011 `i_req` level, launched when no transaction is outstanding). The DTM launches only from FSM `dmi` IDLE, which is entered after the previous response; the previous handshake of `u_dmi_req_cdc` has completed by then (its acknowledge returns 3 TCK edges after the DM accept, before the response).
- **DMI response** (`i_dmi_resp_data`): bundled data; a response is taken when bit 34 equals the request sequence bit (level compare, TOP DEC-005).

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| `PARA_IDCODE` | 0x0000_0001 | Bit 0 = 1 | Constant loaded at Capture-DR of IDCODE (TOP ASM-001) |
| `PARA_DMI_ABITS` | 7 | 7 to 32 | `dtmcs.abits`, length of `dmi`, width of `o_dmi_req_data`; no change of latency |
| `PARA_DMI_ERR_EN` | 0 | 0, 1 | 1: `gen_dmi_err` with `reg_fail_seen`; 0: `gen_no_dmi_err` ties both controls to 0 (`m_vlsit_tie`) |

The widths 41 and 42 in this file are those of the default `PARA_DMI_ABITS` = 7.

## 7. FSMs

### 7.1 FSM tap

The 16 states of IEEE 1149.1 (REF-006 §5): `ENUM_ST_TLR`, `ENUM_ST_RTI`, the six DR states and the six IR states; their functions and the exact TMS conditions are in TOP section 10.1 "FSM tap".

![FSM tap](../figures/fsm_tap/rvdbg_fsm_tap.svg)

Figure 7-1. FSM tap. Source: [draw.io](../figures/fsm_tap/rvdbg_fsm_tap.drawio), [JSON](../figures/fsm_tap/rvdbg_fsm_tap.json).

### 7.2 FSM dmi

| State | Function |
|---|---|
| `ENUM_ST_DMI_IDLE` | No request outstanding; Capture-DR reports op 0 or the sticky `dmistat` |
| `ENUM_ST_DMI_WAIT` | Request outstanding; Capture-DR reports op 3 |
| `ENUM_ST_DMI_DROP` | The outstanding response will be discarded |

Transitions, exact conditions and priorities: TOP section 10.1 "FSM dmi"; this file does not repeat them.

![FSM dmi](../figures/fsm_dmi/rvdbg_fsm_dmi.svg)

Figure 7-2. FSM dmi. Source: [draw.io](../figures/fsm_dmi/rvdbg_fsm_dmi.drawio), [JSON](../figures/fsm_dmi/rvdbg_fsm_dmi.json).

## 8. Waveforms

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| WF-001 | MFN-01, MFN-02 | Success: TAP reset and IDCODE scan | TAP pins, TAP state | ![WF-001](../figures/wf_001_tap_idcode.svg) |
| WF-002 | MFN-04, MFN-05 | Success: DMI write | TAP state, FSM `dmi`, request and response | ![WF-002](../figures/wf_002_dmi_write.svg) |
| WF-003 | MFN-05 | Success: DMI read | As WF-002 with response data | ![WF-003](../figures/wf_003_dmi_read.svg) |
| WF-004 | MFN-05, MFN-03 | Error: busy and `dmireset` | `dmistat`, captured op | ![WF-004](../figures/wf_004_dmi_busy.svg) |
| WF-025 | MFN-03 | Corner: `dtmhardreset` with a response in flight | FSM `dmi`, sequence bits | ![WF-025](../figures/wf_025_dtmhardreset.svg) |

WF-xxx figures are the TOP waveforms of section 10.3; MWF figures are drawn for this module only.

## 9. Registers used

None: the module uses no APB CSR field. It implements the JTAG registers `dtmcs` and `dmi` of REF-001 §6.1 (TOP 10.2).

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-TCK | 50 MHz | 30 FO4 | Capture multiplexer into the `dmi` shift register, about 8 FO4 (DP-010); TDO path about 4 FO4 in half a cycle (DP-011) | Within target |

Area and power estimate: About 160 flops (shift registers 33 + 32 + 41 + 5, IR 5, request 42, response 34, control). Power: TCK runs only while a probe is connected.

## 11. Reset, errors and corner cases

RST-TCK puts FSM `tap` in Test-Logic-Reset and the IR to IDCODE. RST-DMI (the DM reset only) puts FSM `dmi` to IDLE, `dmistat` to 0 and the sequence bit to 0, so a TRST*-only reset keeps the DMI path in step with the DM and a DMI access in flight completes; a sticky `dmistat` is then cleared by `dmireset` or `dtmhardreset` (BUG-026). Five TCK cycles with TMS = 1 also reach Test-Logic-Reset. A response whose sequence bit does not match is discarded. The unused code of FSM `dmi` behaves as IDLE (BUG-038). Errors: busy (ERR-001); a failed response with `PARA_DMI_ERR_EN` = 1 (MFN-06); a scan with op 3 is treated as a nop.

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01, MFN-02 | Simulation and formal | SVA-001, SVA-002, COV-001 |
| MFN-03 to MFN-05 | Simulation | TEST-002, TEST-004, TEST-025, SVA-003 |
| MFN-06, `PARA_DMI_ABITS` | Simulation | TEST-040 |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| MOI-01-01 | IDCODE value of each product (TOP TBD-001) | Integrator | Closed: parameter with mandatory override (TOP DEC-019, 2026-12-13) |
