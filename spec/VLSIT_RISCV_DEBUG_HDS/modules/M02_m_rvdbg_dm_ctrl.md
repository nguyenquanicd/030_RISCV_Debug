---
module: "m_rvdbg_dm_ctrl"
top_specification: "../VLSIT_RISCV_DEBUG_HDS.md"
revision: "0.2"
---

# M02. m_rvdbg_dm_ctrl module specification

This file is one section of the IP specification (rules R-081 to R-084). The TOP specification `../VLSIT_RISCV_DEBUG_HDS.md` holds the IP-level requirements, interfaces, registers and PPA targets; this file narrows them to one module and adds only what the module needs. Refer to the TOP specification instead of copying it. Every behavior traces to a requirement of the TOP specification (`REQ-...`).

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_rvdbg_dm_ctrl` |
| Parent and instance names | `m_rvdbg_top/u_dm_ctrl` |
| Purpose | Debug Module control: implements the DMI register profile of TOP 10.2, hart selection, halt, resume and reset control, halt groups and external triggers, the abstract command engine with the debug-memory images, the timeouts, the authentication port and the SBA register front end. |
| TOP requirements implemented | REQ-IF-007, REQ-FUNC-001 to REQ-FUNC-025, REQ-ERR-001 to REQ-ERR-003, REQ-SEC-001, REQ-SEC-002, REQ-SEC-004, REQ-SEC-005, REQ-RESET-002 |
| Clock and reset domains | CLK-DM with RST-DM and RST-SOFT-DM (`dmactive` = 0) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | DMI register file (TOP 10.2 profile) | Always | REQ-FUNC-011, REQ-ERR-001 |
| MF-02 | Hart control and status, hart array mask | Always | REQ-FUNC-001 to REQ-FUNC-010 |
| MF-03 | Abstract commands, program buffer, auto-execute, timeout | Access Memory with `PARA_ABS_MEM_EN` = 1 | REQ-FUNC-012 to REQ-FUNC-019, REQ-ERR-003 |
| MF-04 | Halt and resume groups, external triggers | `PARA_HALT_GROUP_NUM` > 0 | REQ-FUNC-024, REQ-FUNC-025 |
| MF-05 | SBA registers | `PARA_SBA_EN` = 1 | REQ-FUNC-020 to REQ-FUNC-023 |
| MF-06 | Authentication port and gate handling | `PARA_AUTH_EN` = 1 for the port | REQ-SEC-001, REQ-SEC-002, REQ-SEC-004, REQ-SEC-005 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | DMI access | New sequence bit on `i_dmi_req_data` | Register written or read; `o_dmi_resp_req` with the response | 1 (executes in the cycle of the new sequence bit; the response is launched at the same edge) | REQ-IF-007 |
| MFN-02 | Halt | `haltreq` = 1 | `o_ctrl_hart_debug_req[i]` = 1 until `i_mem_halted` for hart i | 1 | REQ-FUNC-001 |
| MFN-03 | Resume | `resumereq` = 1, `haltreq` = 0 | `o_mem_flag_resume[i]` = 1; `resumeack` on `i_mem_resuming` | 1 | REQ-FUNC-003 |
| MFN-04 | Hart and system reset | `hartreset`, `ndmreset`, `setresethaltreq`, `ackhavereset` | `o_ctrl_hart_rst_req`, `o_ctrl_ndmreset`, `havereset`, halt on reset; ignored in a write that clears `dmactive` (BUG-031) | 1 | REQ-FUNC-005 to REQ-FUNC-009 |
| MFN-05 | Abstract command | Write of `command` or auto-execute | FSM `cmd`; images on `o_mem_*`; `cmderr`; timeout; a write of `abstractcs` while busy sets `cmderr` = 1 (BUG-030); a reset of the command hart in GO or EXEC ends the command with `cmderr` = 3 (BUG-029) | As OP-009 | REQ-FUNC-012 to REQ-FUNC-019 |
| MFN-06 | Halt group | `i_mem_halted` of a group member or `i_sec_ext_trigger` | Halt request of the group at t0 + 2; `o_ctrl_ext_trigger` pulse | 2 | REQ-FUNC-024 |
| MFN-07 | SBA front end | Write of `sbaddress0` or `sbdata0`, read of `sbdata0` | `o_sba_start`; `sbdata`, `sberror`, `sbbusyerror` updated on `i_sba_done` | 1 | REQ-FUNC-020 to REQ-FUNC-023 |
| MFN-08 | Authentication | DMI access of `authdata` | `o_auth_wr_valid` or `o_auth_rd_valid` pulse; `authenticated` follows `i_sec_auth_dec` (decoded `i_auth_ok` from `u_sec`) | 1 | REQ-SEC-004 |
| MFN-09 | Gate loss | `i_sec_gate` = 0 | Registers read 0; resume forced; command ends with `cmderr` = 3; hart outputs 0 | 1 | REQ-SEC-001, REQ-SEC-002 |

## 4. Architecture

### 4.1 Function blocks and child instances

Function blocks are logic written directly in the RTL of this module (dashed outline in 4.2); child instances have a solid outline.

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| DMI decode and response | function | Decodes the request, writes the selected register, builds the read data (DP-001) and launches the response | Response register 35 bits, sequence bit | `i_dmi_req_data`, all register blocks | `o_dmi_resp_*`, register write strobes |
| Hart selection | function | `hartsel`, `hasel`, `hawindowsel`, `hawindow`; selected-hart mask | 10-bit `hartsel`, `hasel`, `PARA_HART_NUM`-bit `hawindow` (`hawindowsel` reads 0) | DMI decode | Hart control, Abstract command engine |
| Hart control and status | function | Per-hart halt request, halted, resume ack, `havereset`, `resethaltreq`, reset requests, registered summaries (DEC-017) | 11 bits per hart (halted, resume ack, RESUME flag, GO flag, halt request, group request, reset-halt pending, `havereset`, `resethaltreq`, `hartreset`, debug request) plus 12-bit summary and 32-bit `haltsum0` registers | Hart selection, `i_mem_*` events, `i_sec_*` status | `o_ctrl_*`, `o_mem_flag_resume`, `dmstatus`, `haltsum0` |
| Halt groups | function | `dmcs2` group tables, group halt and resume broadcast, trigger in and out. Pipeline registers (DP-008, DP-012, DEC-031): `reg_fire` holds the halt-group fire vector (newly halted harts and trigger edges), `reg_rfire` holds the resume-group fire vector (cleared by soft reset or a closed gate); the group select of every hart uses them one cycle later. The `hgwrite` target uses the effective `hgselect`, which is 0 without external triggers (BUG-036) | 5-bit halt group and 5-bit resume group per hart, 5-bit group per trigger, `hgselect`, `grouptype`, 4-bit `dmexttrigger`, 32-bit `reg_fire`, 32-bit `reg_rfire`, 1 output flop per trigger | Hart control events, `i_sec_ext_trigger` | Hart control, `o_ctrl_ext_trigger` |
| Abstract command engine | function | FSM `cmd`, `cmderr`, instruction generation (DP-004), `abstractauto`, `custom0` timeout counter | 2-bit state, 3-bit `cmderr`, 8 × 32 words, 32-bit counter | DMI decode, Hart control, `i_mem_*` | `o_mem_flag_go`, `o_mem_whereto`, `o_mem_abscmd` |
| Data and program buffer | function | `data` and `progbuf` words, written by DMI or by a hart | 32 × (`LPARA_DATACOUNT` + `PARA_PROGBUF_SIZE`) | DMI decode, `i_mem_data_*` | `o_mem_data`, `o_mem_progbuf`, DMI read |
| SBA front end | function | `sbcs`, `sbaddress`, `sbdata`, `custom1`; checks for alignment and size; auto-increment by 2^`sbaccess` written as a 6-level prefix (Kogge-Stone) incrementer (DP-007, DEC-031). Size and auto-increment are captured at the start and used at completion (BUG-039) | About 144 flops (64-bit `sbaddress`, 64-bit `sbdata`, `sbcs` fields, 3-bit size and 1-bit auto-increment of the running access, `sberror` edge flop) | DMI decode, `i_sba_*` | `o_sba_*`, DMI read |
| Authentication port | function | Strobes for `authdata` accesses; `authenticated` | 34 flops (write strobe, 32-bit write data, read strobe); `authenticated` is combinational (gate AND decoded `i_auth_ok`) | DMI decode, `i_auth_*`, `i_sec_auth_dec` | `o_auth_*`, gate logic |
| Security and status out | function | Combines the gate with `authenticated`; status and event outputs to `u_sec` | Event edge flops | `i_sec_gate`, all blocks | `o_sec_*` |

### 4.2 Block diagram

![Block diagram of m_rvdbg_dm_ctrl: dashed blocks are function blocks, solid blocks are child instances](figures/bd_dm_ctrl/m_rvdbg_dm_ctrl_block_diagram.svg)

```json
{
  "page_name": "BLOCK_DIAGRAM",
  "out_name": "m_rvdbg_dm_ctrl_block_diagram.drawio",
  "table_suffix": "",
  "layout": {
    "gap_h": 100,
    "gap_v": 90,
    "margin": 40,
    "block_h": 60
  },
  "top": {
    "frame_label": [
      "m_rvdbg_dm_ctrl",
      "(module)"
    ],
    "block_label": [
      "m_rvdbg_dm_ctrl",
      "(module)"
    ],
    "block_row": [
      "m_rvdbg_dm_ctrl (module)",
      "Debug Module control",
      "Section 1"
    ]
  },
  "frame_row": [
    "m_rvdbg_dm_ctrl frame",
    "Debug Module control: implements the DMI register profile of TOP 10",
    "Section 1"
  ],
  "frame_interfaces": [],
  "blocks": [
    {
      "key": "DEC",
      "label": [
        "DMI decode and response",
        "(function)"
      ],
      "width": 280,
      "row": 0,
      "col": 0,
      "row_name": "DMI decode and response (function)",
      "function": "Decodes the request, writes the selected register, builds the read data (DP-001) and launches the response",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "HSEL",
      "label": [
        "Hart selection",
        "(function)"
      ],
      "width": 160,
      "row": 0,
      "col": 1,
      "row_name": "Hart selection (function)",
      "function": "hartsel, hasel, hawindowsel, hawindow; selected-hart mask",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "HCTL",
      "label": [
        "Hart control and status",
        "(function)"
      ],
      "width": 280,
      "row": 0,
      "col": 2,
      "row_name": "Hart control and status (function)",
      "function": "hartsel, hasel, hawindowsel, hawindow; selected-hart mask",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "GRP",
      "label": [
        "Halt groups",
        "(function)"
      ],
      "width": 140,
      "row": 0,
      "col": 3,
      "row_name": "Halt groups (function)",
      "function": "dmcs2 group tables, group halt and resume broadcast, trigger in and out",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "ABS",
      "label": [
        "Abstract command engine",
        "(function)"
      ],
      "width": 280,
      "row": 1,
      "col": 1,
      "row_name": "Abstract command engine (function)",
      "function": "FSM cmd, cmderr, instruction generation (DP-004), abstractauto, custom0 timeout counter",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "SECB",
      "label": [
        "Security and status out",
        "(function)"
      ],
      "width": 280,
      "row": 1,
      "col": 3,
      "row_name": "Security and status out (function)",
      "function": "Combines the gate with authenticated; status and event outputs to u_sec",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "DATA",
      "label": [
        "Data and program buffer",
        "(function)"
      ],
      "width": 280,
      "row": 1,
      "col": 0,
      "row_name": "Data and program buffer (function)",
      "function": "data and progbuf words, written by DMI or by a hart",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "SBAF",
      "label": [
        "SBA front end",
        "(function)"
      ],
      "width": 160,
      "row": 2,
      "col": 0,
      "row_name": "SBA front end (function)",
      "function": "sbcs, sbaddress, sbdata, custom1; checks for alignment and size; auto-increment",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "AUTH",
      "label": [
        "Authentication port",
        "(function)"
      ],
      "width": 220,
      "row": 2,
      "col": 1,
      "row_name": "Authentication port (function)",
      "function": "Pulses for authdata accesses; authenticated state",
      "source": "Section 4.1",
      "block_type": "function"
    }
  ],
  "connectors": [
    {
      "id": "RW",
      "src": "DEC",
      "src_side": "R",
      "dst": "HSEL",
      "dst_side": "L"
    },
    {
      "id": "SEL",
      "src": "HSEL",
      "src_side": "R",
      "dst": "HCTL",
      "dst_side": "L"
    },
    {
      "id": "CMD",
      "src": "HSEL",
      "src_side": "B",
      "dst": "ABS",
      "dst_side": "T"
    },
    {
      "id": "DW",
      "src": "DEC",
      "src_side": "B",
      "dst": "DATA",
      "dst_side": "T"
    },
    {
      "id": "HEV",
      "src": "HCTL",
      "src_side": "B",
      "dst": "GRP",
      "dst_side": "T"
    },
    {
      "id": "SBW",
      "src": "DATA",
      "src_side": "B",
      "dst": "SBAF",
      "dst_side": "T"
    },
    {
      "id": "ATW",
      "src": "ABS",
      "src_side": "B",
      "dst": "AUTH",
      "dst_side": "T"
    },
    {
      "id": "STS",
      "src": "GRP",
      "src_side": "B",
      "dst": "SECB",
      "dst_side": "T"
    }
  ],
  "externals": [
    {
      "id": "DREQ",
      "block": "DEC",
      "side": "L",
      "dir": "in",
      "pos": -10,
      "text": [
        "DREQ",
        "DMI request"
      ]
    },
    {
      "id": "DRSP",
      "block": "DEC",
      "side": "T",
      "dir": "out",
      "pos": 0,
      "text": [
        "DRSP",
        "DMI response"
      ]
    },
    {
      "id": "HART",
      "block": "HCTL",
      "side": "T",
      "dir": "out",
      "pos": 0,
      "text": [
        "HART",
        "hart and system control"
      ]
    },
    {
      "id": "MEMI",
      "block": "DATA",
      "side": "L",
      "dir": "out",
      "pos": 0,
      "text": [
        "MEMI",
        "images"
      ]
    },
    {
      "id": "MEME",
      "block": "HCTL",
      "side": "B",
      "dir": "in",
      "pos": 0,
      "text": [
        "MEME",
        "memory events"
      ]
    },
    {
      "id": "TRIG",
      "block": "GRP",
      "side": "R",
      "dir": "out",
      "pos": 0,
      "text": [
        "TRIG",
        "trigger out"
      ]
    },
    {
      "id": "SBAC",
      "block": "SBAF",
      "side": "B",
      "dir": "out",
      "pos": 0,
      "text": [
        "SBAC",
        "SBA command"
      ]
    },
    {
      "id": "AUTHP",
      "block": "AUTH",
      "side": "B",
      "dir": "out",
      "pos": 0,
      "text": [
        "AUTHP",
        "auth engine"
      ]
    },
    {
      "id": "SECP",
      "block": "SECB",
      "side": "B",
      "dir": "in",
      "pos": 0,
      "text": [
        "SECP",
        "gate, status"
      ]
    }
  ],
  "nets": [],
  "interfaces": [
    {
      "id": "DREQ",
      "name": "DMI request",
      "category": "internal handshake",
      "active": "u_dmi_req_cdc -> DMI decode",
      "signals": "i_dmi_req_data; clock and reset of every block (tree not drawn): i_clk_dm, i_rst_n_dm"
    },
    {
      "id": "DRSP",
      "name": "DMI response",
      "category": "internal handshake",
      "active": "DMI decode -> u_dmi_resp_cdc",
      "signals": "o_dmi_resp_req, o_dmi_resp_data"
    },
    {
      "id": "RW",
      "name": "Register writes for selection",
      "category": "internal register",
      "active": "DMI decode -> Hart selection",
      "signals": "dmcontrol write: hartsello, hartselhi, hasel; hawindowsel, hawindow writes"
    },
    {
      "id": "SEL",
      "name": "Selected harts",
      "category": "internal control",
      "active": "Hart selection -> Hart control and status",
      "signals": "hart_sel_mask, hartsel index, dmcontrol request bits"
    },
    {
      "id": "CMD",
      "name": "Command target",
      "category": "internal control",
      "active": "Hart selection -> Abstract command engine",
      "signals": "hartsel index, command write, abstractauto triggers"
    },
    {
      "id": "DW",
      "name": "Data and program buffer access",
      "category": "internal register",
      "active": "DMI decode -> Data and program buffer",
      "signals": "data and progbuf write strobes and data, read data"
    },
    {
      "id": "HEV",
      "name": "Hart events to groups",
      "category": "internal control",
      "active": "Hart control and status -> Halt groups",
      "signals": "halted event vector, resume event vector, group halt and resume requests back"
    },
    {
      "id": "SBW",
      "name": "SBA register access",
      "category": "internal register",
      "active": "Data and program buffer (DMI write path) -> SBA front end",
      "signals": "sbcs, sbaddress0, sbaddress1, sbdata0, sbdata1, custom1 write strobes and data"
    },
    {
      "id": "ATW",
      "name": "Authentication access",
      "category": "internal control",
      "active": "Abstract command engine (DMI decode path) -> Authentication port",
      "signals": "authdata write and read strobes"
    },
    {
      "id": "STS",
      "name": "Status to security block",
      "category": "internal control",
      "active": "Halt groups and other blocks -> Security and status out",
      "signals": "any halt, dmactive, sberror event, sbbusy, authenticated"
    },
    {
      "id": "HART",
      "name": "Hart and system control",
      "category": "sideband",
      "active": "Hart control and status -> harts",
      "signals": "o_ctrl_hart_debug_req, o_ctrl_hart_rst_req, o_ctrl_ndmreset"
    },
    {
      "id": "MEMI",
      "name": "Debug memory images",
      "category": "internal data",
      "active": "Abstract command engine and Data and program buffer -> u_dm_mem",
      "signals": "o_mem_flag_go, o_mem_flag_resume, o_mem_whereto, o_mem_abscmd, o_mem_progbuf, o_mem_data"
    },
    {
      "id": "MEME",
      "name": "Debug memory events",
      "category": "internal control",
      "active": "u_dm_mem -> Hart control and status",
      "signals": "i_mem_halted, i_mem_going, i_mem_resuming, i_mem_exception, i_mem_hart_idx, i_mem_hart_idx_hi, i_mem_data_we, i_mem_data_wdata, i_mem_data_wstrb"
    },
    {
      "id": "TRIG",
      "name": "External trigger output",
      "category": "sideband",
      "active": "Halt groups -> other debug agents",
      "signals": "o_ctrl_ext_trigger"
    },
    {
      "id": "SBAC",
      "name": "SBA command and result",
      "category": "internal handshake",
      "active": "SBA front end -> u_sba",
      "signals": "o_sba_start, o_sba_wr, o_sba_size, o_sba_addr, o_sba_wdata, o_sba_timeout, o_sba_abort; i_sba_done, i_sba_rdata, i_sba_err, i_sba_busy"
    },
    {
      "id": "AUTHP",
      "name": "Authentication engine port",
      "category": "sideband",
      "active": "Authentication port -> engine",
      "signals": "o_auth_wr_valid, o_auth_wr_data, o_auth_rd_valid; i_auth_rd_data, i_auth_busy"
    },
    {
      "id": "SECP",
      "name": "Gate and status with u_sec",
      "category": "internal control",
      "active": "u_sec -> Security and status out",
      "signals": "i_sec_gate, i_sec_auth_dec, i_sec_hart_in_rst, i_sec_hart_unavail, i_sec_ndmrst_pending, i_sec_ext_trigger; o_sec_dmactive, o_sec_auth_ok, o_sec_any_halt, o_sec_sba_busy, o_sec_sberr_evt"
    }
  ],
  "legend_note": "The enclosing frame is m_rvdbg_dm_ctrl. Dashed blocks are function blocks of its own RTL; solid blocks are child instances. Clock and reset trees are not drawn.",
  "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-2. Block diagram of m_rvdbg_dm_ctrl: dashed blocks are function blocks, solid blocks are child instances. Source: `figures/bd_dm_ctrl/m_rvdbg_dm_ctrl_block_diagram.drawio` (draw.io, VLSIT library, drawn by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| `i_clk_dm` | input | 1 | clock | CLK-DM | N/A: a clock has no qualifier | DM clock: clock of the DM, both AXI4 ports, the APB port, the hart signals and the interrupt | TOP port of the same name |
| `i_rst_n_dm` | input | 1 | reset | CLK-DM | N/A: an input has no reset value | RST-DM from `u_rst_ctrl` | `u_rst_ctrl` |
| `i_dmi_req_data` | input | 42 | data (new when bit 41 changes) | CLK-DM | N/A: an input has no reset value | DMI request payload from `u_dmi_req_cdc` `o_data` | `u_dmi_req_cdc` |
| `o_dmi_resp_req` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Launch of the response | `u_dmi_resp_cdc` `i_req` |
| `o_dmi_resp_data` | output | 35 | data (stable until the next launch) | CLK-DM | 0 | Response payload: bit 34 sequence, 33:2 data, 1:0 op | `u_dmi_resp_cdc` `i_data` |
| `o_ctrl_hart_debug_req` | output | `PARA_HART_NUM` | level | CLK-DM | 0 | Halt request per hart, to the debug request input of the hart (CVA6 `debug_req_i`) | TOP port of the same name |
| `o_ctrl_hart_rst_req` | output | `PARA_HART_NUM` | level | CLK-DM | 0 | Hart reset request per hart, from `dmcontrol.hartreset`, to the SoC reset controller | TOP port of the same name |
| `o_ctrl_ndmreset` | output | 1 | level | CLK-DM | 0 | Non-debug-module reset request from `dmcontrol.ndmreset`, to the SoC reset controller | TOP port of the same name |
| `o_ctrl_ext_trigger` | output | `LPARA_EXT_TRIGGER_W` | pulse (1 cycle of `i_clk_dm`) | CLK-DM | 0 | External trigger outputs (REF-001 §3.6) | TOP port of the same name |
| `o_auth_wr_valid` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Authentication data write strobe: a DMI write of `authdata` | TOP port of the same name |
| `o_auth_wr_data` | output | 32 | data (valid with `o_auth_wr_valid`) | CLK-DM | 0 | Authentication data written by the debugger; 0 outside the strobe cycle (DEC-034) | TOP port of the same name |
| `o_auth_rd_valid` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Authentication data read strobe: a DMI read of `authdata` has taken `i_auth_rd_data` | TOP port of the same name |
| `i_auth_rd_data` | input | 32 | data (sampled when a DMI read of `authdata` executes) | CLK-DM | N/A: an input has no reset value | Authentication data that the engine returns to the debugger, for example a challenge | TOP port of the same name |
| `i_auth_busy` | input | 1 | level | CLK-DM | N/A: an input has no reset value | Engine busy; drives `dmstatus.authbusy` | TOP port of the same name |
| `i_sec_auth_dec` | input | 1 | level | CLK-DM | N/A: an input has no reset value | Decoded authentication result: `i_auth_ok` = 1, or the code 4'b1010 when `PARA_GATE_HARDEN` = 1 (TOP REQ-SEC-007); drives `dmstatus.authenticated` through the gate | `u_sec` |
| `i_sec_gate` | input | 1 | level | CLK-DM | N/A: an input has no reset value | Debug gate from `u_sec` | `u_sec` |
| `i_sec_hart_in_rst` | input | `PARA_HART_NUM` | level | CLK-DM | N/A: an input has no reset value | Synchronized `i_sts_hart_in_rst` | `u_sec` |
| `i_sec_hart_unavail` | input | `PARA_HART_NUM` | level | CLK-DM | N/A: an input has no reset value | Synchronized `i_sts_hart_unavailable` | `u_sec` |
| `i_sec_ndmrst_pending` | input | 1 | level | CLK-DM | N/A: an input has no reset value | Synchronized `i_sts_ndmreset_pending` | `u_sec` |
| `i_sec_ext_trigger` | input | `LPARA_EXT_TRIGGER_W` | pulse (1 cycle per rising edge) | CLK-DM | N/A: an input has no reset value | Synchronized rising edges of `i_ctrl_ext_trigger` | `u_sec` |
| `o_sec_dmactive` | output | 1 | level | CLK-DM | 0 | `dmcontrol.dmactive` | `u_sec` |
| `o_sec_auth_ok` | output | 1 | level | CLK-DM | 0 (1 when `PARA_AUTH_EN` = 0 and the gate is open) | `dmstatus.authenticated` | `u_sec` |
| `o_sec_any_halt` | output | 1 | level | CLK-DM | 0 | OR of the halted bits | `u_sec` |
| `o_sec_sba_busy` | output | 1 | level | CLK-DM | 0 | `sbbusy` | `u_sec` |
| `o_sec_sberr_evt` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | `sberror` changed from 0 to non-zero | `u_sec` |
| `o_mem_flag_go` | output | `PARA_HART_NUM` | level | CLK-DM | 0 | GO flag per hart | `u_dm_mem` |
| `o_mem_flag_resume` | output | `PARA_HART_NUM` | level | CLK-DM | 0 | RESUME flag per hart | `u_dm_mem` |
| `o_mem_whereto` | output | 32 | data (static while `busy` = 1) | CLK-DM | `ebreak` | WHERETO instruction | `u_dm_mem` |
| `o_mem_abscmd` | output | 256 | data (static while `busy` = 1) | CLK-DM | `ebreak` in each word | 8 abstract-command words | `u_dm_mem` |
| `o_mem_progbuf` | output | 32 × `PARA_PROGBUF_SIZE` | data | CLK-DM | 0 | Program buffer words | `u_dm_mem` |
| `o_mem_data` | output | 32 × `LPARA_DATACOUNT` | data | CLK-DM | 0 | Data words | `u_dm_mem` |
| `i_mem_halted` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | HALTED write event | `u_dm_mem` |
| `i_mem_going` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | GOING write event | `u_dm_mem` |
| `i_mem_resuming` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | RESUMING write event | `u_dm_mem` |
| `i_mem_exception` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | EXCEPTION write event | `u_dm_mem` |
| `i_mem_hart_idx` | input | 5 | data (valid with an event pulse) | CLK-DM | N/A: an input has no reset value | Hart index of HALTED and RESUMING (DEC-026) | `u_dm_mem` |
| `i_mem_hart_idx_hi` | input | 5 | data (valid with an event pulse) | CLK-DM | N/A: an input has no reset value | Hart index of GOING and EXCEPTION (DEC-026) | `u_dm_mem` |
| `i_mem_data_we` | input | `LPARA_DATACOUNT` | pulse (1 cycle per word) | CLK-DM | N/A: an input has no reset value | Write of a data word by a hart | `u_dm_mem` |
| `i_mem_data_wdata` | input | 32 × `LPARA_DATACOUNT`, or 32 when `PARA_DMEM_WR_SPLIT` = 1 (DEC-025) | data (valid with `i_mem_data_we`) | CLK-DM | N/A: an input has no reset value | Data word value | `u_dm_mem` |
| `i_mem_data_wstrb` | input | 4 × `LPARA_DATACOUNT`, or 4 when `PARA_DMEM_WR_SPLIT` = 1 | data (valid with `i_mem_data_we`) | CLK-DM | N/A: an input has no reset value | Byte enables of the data word | `u_dm_mem` |
| `o_sba_start` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Start of one SBA access | `u_sba` |
| `o_sba_wr` | output | 1 | data (valid with `o_sba_start`) | CLK-DM | 0 | 1: write, 0: read | `u_sba` |
| `o_sba_size` | output | 3 | data (valid with `o_sba_start`) | CLK-DM | 0 | `sbaccess` (0 to 3) | `u_sba` |
| `o_sba_addr` | output | `PARA_AXI_ADDR_W` | data (valid with `o_sba_start`) | CLK-DM | 0 | `sbaddress` | `u_sba` |
| `o_sba_wdata` | output | 64 | data (valid with `o_sba_start`) | CLK-DM | 0 | `sbdata1`:`sbdata0` | `u_sba` |
| `o_sba_timeout` | output | 32 | static | CLK-DM | 0xFFFF_FFFF | `custom1` timeout value | `u_sba` |
| `o_sba_abort` | output | 1 | level | CLK-DM | 1 while `dmactive` = 0 | Soft reset of the SBA engine (drain) | `u_sba` |
| `i_sba_done` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | Access finished (data or error valid) | `u_sba` |
| `i_sba_rdata` | input | 64 | data (valid with `i_sba_done`) | CLK-DM | N/A: an input has no reset value | Right-aligned read data | `u_sba` |
| `i_sba_err` | input | 3 | data (valid with `i_sba_done`) | CLK-DM | N/A: an input has no reset value | `sberror` code (0, 1, 2, 7) | `u_sba` |
| `i_sba_busy` | input | 1 | level | CLK-DM | N/A: an input has no reset value | Engine busy, including drain | `u_sba` |

### 5.2 Interface groups and protocol

- **DMI** (`i_dmi_req_data`, `o_dmi_resp_*`): IP 011 bundled data with a sequence bit (TOP DEC-005, CDC-001, CDC-002).
- **Hart and system control** (`o_ctrl_*`): levels, registered (TOP 6.3 IF-004, IF-005).
- **Debug memory images and events** (`o_mem_*`, `i_mem_*`): images are flop outputs read by `u_dm_mem`; events are one-cycle pulses with the hart index.
- **SBA command** (`o_sba_*`, `i_sba_*`): one access at a time; a new `o_sba_start` only when `i_sba_busy` = 0.
- **Authentication** (`o_auth_*`, `i_auth_*`): TOP IF-007.
- **Security and status** (`i_sec_*`, `o_sec_*`): CLK-DM levels and pulses with `u_sec`.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| `PARA_HART_NUM` | 4 | 1 to 32 | Width of the hart vectors |
| `PARA_XLEN` | 64 | 32, 64 | `aarsize` 3; `LPARA_DATACOUNT` |
| `PARA_PROGBUF_SIZE` | 2 | 1 to 16 | Program buffer storage |
| `PARA_ABS_MEM_EN` | 0 | 0, 1 | Access Memory command |
| `PARA_SBA_EN` | 1 | 0, 1 | SBA front end; `sbcs`, `sbaddress*` and `sbdata*` read 0 (including `sbversion`) when 0 |
| `PARA_AUTH_EN` | 0 | 0, 1 | Authentication port |
| `PARA_HALT_GROUP_NUM` | 4 | 0 to 31 | Group tables |
| `PARA_EXT_TRIGGER_NUM` | 2 | 0 to 16 | Trigger handling |
| `PARA_AXI_ADDR_W` | 64 | 32 to 64 | `sbaddress` width, `sbasize` |
| `PARA_AXI_DATA_W` | 64 | 32, 64 | `sbaccess64` |
| `PARA_DMEM_WR_SPLIT` | 0 | 0, 1 | Data-word write port (DEC-025) |

## 7. FSMs

### 7.1 FSM cmd

| State | Function |
|---|---|
| `ENUM_ST_CMD_IDLE` | Accepts a command from `command` or `abstractauto` |
| `ENUM_ST_CMD_GO` | GO flag of the selected hart set; waiting for the hart to write GOING |
| `ENUM_ST_CMD_EXEC` | The hart executes the abstract words and the program buffer |

Transitions, exact conditions and priorities: TOP section 10.1 "FSM cmd"; this file does not repeat them.

![FSM cmd](../figures/fsm_cmd/rvdbg_fsm_cmd.svg)

Figure 7-1. FSM cmd. Source: [draw.io](../figures/fsm_cmd/rvdbg_fsm_cmd.drawio), [JSON](../figures/fsm_cmd/rvdbg_fsm_cmd.json).

## 8. Waveforms

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| WF-005 | MFN-02 | Success: halt | Debug request, HALTED | ![WF-005](../figures/wf_005_halt.svg) |
| WF-006 | MFN-03 | Success: resume | RESUME flag, RESUMING | ![WF-006](../figures/wf_006_resume.svg) |
| WF-016 | MFN-04 | Success: `ndmreset` with halt on reset | Reset requests, `havereset` | ![WF-016](../figures/wf_016_ndmreset_haltreset.svg) |
| WF-017 | MFN-04 | Success: hart reset | `hartreset`, `havereset` | ![WF-017](../figures/wf_017_hartreset.svg) |
| WF-007 | MFN-05 | Success: Access Register | FSM `cmd`, GO flag, data0 | ![WF-007](../figures/wf_007_abs_read.svg) |
| WF-008 | MFN-05 | Error: exception | `cmderr` = 3 | ![WF-008](../figures/wf_008_abs_exception.svg) |
| WF-009 | MFN-01, MFN-05 | Error: unsupported and busy | `cmderr` 2 and 1 | ![WF-009](../figures/wf_009_cmderr.svg) |
| WF-015 | MFN-05 | Error: timeout | Counter, `cmderr` | ![WF-015](../figures/wf_015_cmd_timeout.svg) |
| WF-018 | MFN-06 | Success: group halt | Group requests, trigger out | ![WF-018](../figures/wf_018_halt_group.svg) |
| WF-011 | MFN-07 | Success: SBA read | SBA registers | ![WF-011](../figures/wf_011_sba_read.svg) |
| WF-013 | MFN-07 | Error: SBA DECERR | `sberror` | ![WF-013](../figures/wf_013_sba_axi_err.svg) |
| WF-021 | MFN-08 | Success after a failure: authentication | Auth port | ![WF-021](../figures/wf_021_auth.svg) |
| WF-022 | MFN-09 | Error for the debugger: gate loss | Forced resume | ![WF-022](../figures/wf_022_lock.svg) |
| WF-030 | MFN-01 | Corner: `dmactive` = 0 while busy | Soft reset | ![WF-030](../figures/wf_030_dmactive_abort.svg) |

WF-xxx figures are the TOP waveforms of section 10.3; MWF figures are drawn for this module only.

## 9. Registers used

None: the module uses no APB CSR field. Its status reaches the CSR through `u_sec`. It implements the DMI registers of TOP 10.2.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-DM | 800 MHz | 20 FO4 | Group halt broadcast, about 22 FO4 before pipelining (DP-008); DMI read multiplexer about 16 FO4 (DP-001); summaries precomputed (DP-002); Access Memory post-increment as a prefix incrementer (DP-014) | DP-008 pipelined (+1 cycle, REQ-FUNC-024); others within target |

Area and power estimate: About 900 flops in CFG-BASE (data and program buffer 128, abstract words 288, SBA front end 170, hart and group state about 60, timeouts 64, registers). Power: clock gating is not used; activity is low when no debugger is connected.

## 11. Reset, errors and corner cases

RST-DM resets every register. RST-SOFT-DM (`dmactive` = 0) resets all registers except `dmactive`, `custom0`, `custom1`, the `halted` bits, `havereset` and `resethaltreq` (REF-001 §3.2, TOP 7.3); the other fields of the `dmcontrol` write that clears `dmactive` are ignored (BUG-031); the pending halt on reset is cleared and no debug request is driven while `dmactive` = 0 (DEC-034), and leaves `u_sba` to drain (`o_sba_abort`). Errors: ERR-002 to ERR-006, ERR-012, ERR-015, ERR-016 (TOP section 12). Simultaneous HALTED and EXCEPTION: EXCEPTION wins (TOP 10.1). The halted summaries of `dmstatus` and `haltsum0` exclude unavailable harts, so a hart is counted in exactly one of halted, running and unavailable (BUG-032).

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01 | Simulation | TEST-002, TEST-003, COV-002 |
| MFN-02 to MFN-04 | Simulation | TEST-005, TEST-006, TEST-016, TEST-017, TEST-026, TEST-027 |
| MFN-05 | Simulation and formal | TEST-007 to TEST-010, TEST-015, TEST-029, TEST-031, SVA-004, SVA-005 |
| MFN-06 | Simulation | TEST-018 |
| MFN-07 | Simulation | TEST-011 to TEST-014 |
| MFN-08, MFN-09 | Simulation and formal | TEST-021, TEST-022, SVA-008 |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| MOI-02-01 | Confirm with the CPU owner the abstract-word sequences per hart (TOP TBD-002) | CPU owner | Open |
