---
module: "m_rvdbg_sba"
top_specification: "../VLSIT_RISCV_DEBUG_HDS.md"
revision: "0.1"
---

# M04. m_rvdbg_sba module specification

This file is one section of the IP specification (rules R-081 to R-084). The TOP specification `../VLSIT_RISCV_DEBUG_HDS.md` holds the IP-level requirements, interfaces, registers and PPA targets; this file narrows them to one module and adds only what the module needs. Refer to the TOP specification instead of copying it. Every behavior traces to a requirement of the TOP specification (`REQ-...`).

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_rvdbg_sba` |
| Parent and instance names | `m_rvdbg_top/u_sba` (generate block `gen_sba` when `PARA_SBA_EN` = 1) |
| Purpose | System Bus Access manager: performs one AXI4 single-beat read or write at a time for the SBA registers, aligns the byte lanes, applies the `custom1` timeout and drains a late response. |
| TOP requirements implemented | REQ-IF-011, REQ-FUNC-020 to REQ-FUNC-022, REQ-ERR-004 |
| Clock and reset domains | CLK-DM with RST-DM (drain on `dmactive` = 0, RDC-002) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | AXI4 single beats, ARLEN/AWLEN 0, sizes 8 to 64 bits | `PARA_SBA_EN` = 1 | REQ-IF-011, REQ-FUNC-020 |
| MF-02 | Error mapping DECERR 2, SLVERR 7 | `PARA_SBA_EN` = 1 | REQ-FUNC-022 |
| MF-03 | Timeout and drain | `PARA_SBA_EN` = 1 | REQ-ERR-004 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Read | `i_sba_start`, `i_sba_wr` = 0 | AR then R; `o_sba_done` with data | AXI latency + 2 | REQ-FUNC-020 |
| MFN-02 | Write | `i_sba_start`, `i_sba_wr` = 1 | AW and W together, then B; `o_sba_done` | AXI latency + 2 | REQ-FUNC-020 |
| MFN-03 | Bus error | RRESP or BRESP not OKAY | `o_sba_err` 2 or 7 | 0 | REQ-FUNC-022 |
| MFN-04 | Timeout and drain | Counter has been 0 for one cycle (registered zero flag, DEC-031) without a response in that cycle, or `i_sba_abort` | `o_sba_err` = 1 (timeout); FSM DRAIN until the response | `custom1` + 1 cycles | REQ-ERR-004 |

## 4. Architecture

### 4.1 Function blocks and child instances

Function blocks are logic written directly in the RTL of this module (dashed outline in 4.2); child instances have a solid outline.

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| SBA FSM and AXI control | function | FSM `sba`, valid and ready handshakes, ID 0, AxPROT `PARA_SBA_AXPROT`, AxCACHE 0; the two unused state codes behave as IDLE (BUG-038) | 3-bit state, AR/AW/W done flags, request registers (`reg_wr`, `reg_addr`, `reg_size`) | `i_sba_*`, AXI ready and response channels | AXI request channels, `o_sba_done`, `o_sba_busy` |
| Byte lane alignment | function | Places write data and strobes on the lanes of the address; extracts and zero-extends read data (DP-006) | Write data and strobe registers loaded at start; no read data register (`o_sba_rdata` is combinational from `i_axi_sba_rdata`) | `i_sba_addr`, `i_sba_size`, `i_sba_wdata`, R data | W data and strobes, `o_sba_rdata` |
| Timeout counter | function | Loads `i_sba_timeout` at start, decrements each cycle of the transaction; the zero flag `reg_to_zero` is registered from the next-state value (DP-005, DEC-031); the timeout is masked by the response-done term, which uses RVALID in RD_DATA and BVALID in WR_RESP (DEC-031) | 32-bit counter, `reg_to_en`, `reg_to_zero` | SBA FSM, R and B valids | SBA FSM, `o_sba_err`, `o_sba_done` |

### 4.2 Block diagram

![Block diagram of m_rvdbg_sba: dashed blocks are function blocks, solid blocks are child instances](figures/bd_sba/m_rvdbg_sba_block_diagram.svg)

```json
{
  "page_name": "BLOCK_DIAGRAM",
  "out_name": "m_rvdbg_sba_block_diagram.drawio",
  "table_suffix": "",
  "layout": {
    "gap_h": 100,
    "gap_v": 90,
    "margin": 40,
    "block_h": 60
  },
  "top": {
    "frame_label": [
      "m_rvdbg_sba",
      "(module)"
    ],
    "block_label": [
      "m_rvdbg_sba",
      "(module)"
    ],
    "block_row": [
      "m_rvdbg_sba (module)",
      "System Bus Access manager",
      "Section 1"
    ]
  },
  "frame_row": [
    "m_rvdbg_sba frame",
    "System Bus Access manager: performs one AXI4 single-beat read or write at a time for the SBA registers, aligns the byte lanes, applies the `custom1` timeout and drains a late response",
    "Section 1"
  ],
  "frame_interfaces": [],
  "blocks": [
    {
      "key": "FSM",
      "label": [
        "SBA FSM and AXI control",
        "(function)"
      ],
      "width": 280,
      "row": 0,
      "col": 0,
      "row_name": "SBA FSM and AXI control (function)",
      "function": "FSM sba, valid and ready handshakes, ID 0, AxPROT PARA_SBA_AXPROT, AxCACHE 0",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "LANE",
      "label": [
        "Byte lane alignment",
        "(function)"
      ],
      "width": 220,
      "row": 0,
      "col": 1,
      "row_name": "Byte lane alignment (function)",
      "function": "Places write data and strobes on the lanes of the address; extracts and zero-extends read data (DP-006)",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "TMO",
      "label": [
        "Timeout counter",
        "(function)"
      ],
      "width": 180,
      "row": 1,
      "col": 0,
      "row_name": "Timeout counter (function)",
      "function": "Loads the timeout value at start, decrements each cycle and flags 0",
      "source": "Section 4.1",
      "block_type": "function"
    }
  ],
  "connectors": [
    {
      "id": "LN",
      "src": "FSM",
      "src_side": "R",
      "dst": "LANE",
      "dst_side": "L"
    },
    {
      "id": "TO",
      "src": "TMO",
      "src_side": "T",
      "dst": "FSM",
      "dst_side": "B"
    }
  ],
  "externals": [
    {
      "id": "SBAC",
      "block": "FSM",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "SBAC",
        "SBA command"
      ]
    },
    {
      "id": "AXIM",
      "block": "FSM",
      "side": "T",
      "dir": "out",
      "pos": 0,
      "text": [
        "AXIM",
        "AXI4 handshakes"
      ]
    },
    {
      "id": "AXID",
      "block": "LANE",
      "side": "R",
      "dir": "out",
      "pos": 0,
      "text": [
        "AXID",
        "AXI4 data"
      ]
    },
    {
      "id": "i_sba_timeout",
      "block": "TMO",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "i_sba_timeout"
      ]
    }
  ],
  "nets": [],
  "interfaces": [
    {
      "id": "SBAC",
      "name": "SBA command and result",
      "category": "internal handshake",
      "active": "u_dm_ctrl -> SBA FSM",
      "signals": "i_sba_start, i_sba_wr, i_sba_size, i_sba_addr, i_sba_abort; o_sba_done, o_sba_err, o_sba_busy; clock and reset of every block (tree not drawn): i_clk_dm, i_rst_n_dm"
    },
    {
      "id": "AXIM",
      "name": "AXI4 address, handshake and response signals",
      "category": "standard protocol (AXI4)",
      "active": "SBA FSM -> interconnect",
      "signals": "o_axi_sba_awid, o_axi_sba_awaddr, o_axi_sba_awlen, o_axi_sba_awsize, o_axi_sba_awburst, o_axi_sba_awlock, o_axi_sba_awcache, o_axi_sba_awprot, o_axi_sba_awqos, o_axi_sba_awregion, o_axi_sba_awvalid, i_axi_sba_awready, o_axi_sba_wlast, o_axi_sba_wvalid, i_axi_sba_wready, i_axi_sba_bid, i_axi_sba_bresp, i_axi_sba_bvalid, o_axi_sba_bready, o_axi_sba_arid, o_axi_sba_araddr, o_axi_sba_arlen, o_axi_sba_arsize, o_axi_sba_arburst, o_axi_sba_arlock, o_axi_sba_arcache, o_axi_sba_arprot, o_axi_sba_arqos, o_axi_sba_arregion, o_axi_sba_arvalid, i_axi_sba_arready, i_axi_sba_rid, i_axi_sba_rresp, i_axi_sba_rlast, i_axi_sba_rvalid, o_axi_sba_rready"
    },
    {
      "id": "AXID",
      "name": "AXI4 data lanes",
      "category": "standard protocol (AXI4)",
      "active": "Byte lane alignment -> interconnect",
      "signals": "o_axi_sba_wdata, o_axi_sba_wstrb; i_axi_sba_rdata"
    },
    {
      "id": "LN",
      "name": "Lane control and data",
      "category": "internal data",
      "active": "SBA FSM -> Byte lane alignment",
      "signals": "i_sba_addr low bits, i_sba_size, i_sba_wdata, rd_capture; o_sba_rdata"
    },
    {
      "id": "TO",
      "name": "Timeout",
      "category": "internal control",
      "active": "Timeout counter -> SBA FSM",
      "signals": "tmo_load, tmo_expired"
    },
    {
      "id": "i_sba_timeout",
      "name": "Timeout value",
      "category": "internal register",
      "active": "u_dm_ctrl -> Timeout counter",
      "signals": "i_sba_timeout"
    }
  ],
  "legend_note": "The enclosing frame is m_rvdbg_sba. Dashed blocks are function blocks of its own RTL; solid blocks are child instances. Clock and reset trees are not drawn.",
  "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-2. Block diagram of m_rvdbg_sba: dashed blocks are function blocks, solid blocks are child instances. Source: `figures/bd_sba/m_rvdbg_sba_block_diagram.drawio` (draw.io, VLSIT library, drawn by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| `i_clk_dm` | input | 1 | clock | CLK-DM | N/A: a clock has no qualifier | DM clock: clock of the DM, both AXI4 ports, the APB port, the hart signals and the interrupt | TOP port of the same name |
| `i_rst_n_dm` | input | 1 | reset | CLK-DM | N/A: an input has no reset value | RST-DM from `u_rst_ctrl` | `u_rst_ctrl` |
| `o_axi_sba_awid` | output | `PARA_SBA_ID_W` | data (valid with awvalid) | CLK-DM | 0 | Write address ID of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_awaddr` | output | `PARA_AXI_ADDR_W` | data (valid with awvalid) | CLK-DM | 0 | Write address of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_sba_awlen` | output | 8 | data (valid with awvalid) | CLK-DM | 0 | Burst length minus one of the SBA manager. Constant 0 (single beat) | TOP port of the same name |
| `o_axi_sba_awsize` | output | 3 | data (valid with awvalid) | CLK-DM | 0 | Bytes per beat, encoded of the SBA manager. `sbaccess` of `sbcs` | TOP port of the same name |
| `o_axi_sba_awburst` | output | 2 | data (valid with awvalid) | CLK-DM | 0b01 (constant) | Burst type of the SBA manager. Constant INCR (0b01) | TOP port of the same name |
| `o_axi_sba_awlock` | output | 1 | data (valid with awvalid) | CLK-DM | 0 | Exclusive access of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_awcache` | output | 4 | data (valid with awvalid) | CLK-DM | 0 | Memory attributes of the SBA manager. Constant 0b0000 (Device non-bufferable) | TOP port of the same name |
| `o_axi_sba_awprot` | output | 3 | data (valid with awvalid) | CLK-DM | `PARA_SBA_AXPROT` (constant) | Protection attributes of the SBA manager. Constant `PARA_SBA_AXPROT` | TOP port of the same name |
| `o_axi_sba_awqos` | output | 4 | data (valid with awvalid) | CLK-DM | 0 | Quality of service of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_awregion` | output | 4 | data (valid with awvalid) | CLK-DM | 0 | Region identifier of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_awvalid` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Write address valid of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_sba_awready` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Write address ready of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_sba_wdata` | output | `PARA_AXI_DATA_W` | data (valid with wvalid) | CLK-DM | 0 | Write data of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_sba_wstrb` | output | `PARA_AXI_DATA_W`/8 | data (valid with wvalid) | CLK-DM | 0 | Write byte strobes of the SBA manager. Lanes of the addressed bytes only | TOP port of the same name |
| `o_axi_sba_wlast` | output | 1 | data (valid with wvalid) | CLK-DM | 1 (constant) | Last beat of the burst of the SBA manager. Constant 1 | TOP port of the same name |
| `o_axi_sba_wvalid` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Write data valid of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_sba_wready` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Write data ready of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_sba_bid` | input | `PARA_SBA_ID_W` | data (valid with bvalid) | CLK-DM | N/A (input) | Write response ID of the SBA manager. Ignored | TOP port of the same name |
| `i_axi_sba_bresp` | input | 2 | data (valid with bvalid) | CLK-DM | N/A (input) | Write response of the SBA manager. OKAY, EXOKAY: success; SLVERR: `sberror` 7; DECERR: `sberror` 2 | TOP port of the same name |
| `i_axi_sba_bvalid` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Write response valid of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_sba_bready` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Write response ready of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_sba_arid` | output | `PARA_SBA_ID_W` | data (valid with arvalid) | CLK-DM | 0 | Read address ID of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_araddr` | output | `PARA_AXI_ADDR_W` | data (valid with arvalid) | CLK-DM | 0 | Read address of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_sba_arlen` | output | 8 | data (valid with arvalid) | CLK-DM | 0 | Burst length minus one of the SBA manager. Constant 0 (single beat) | TOP port of the same name |
| `o_axi_sba_arsize` | output | 3 | data (valid with arvalid) | CLK-DM | 0 | Bytes per beat, encoded of the SBA manager. `sbaccess` of `sbcs` | TOP port of the same name |
| `o_axi_sba_arburst` | output | 2 | data (valid with arvalid) | CLK-DM | 0b01 (constant) | Burst type of the SBA manager. Constant INCR (0b01) | TOP port of the same name |
| `o_axi_sba_arlock` | output | 1 | data (valid with arvalid) | CLK-DM | 0 | Exclusive access of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_arcache` | output | 4 | data (valid with arvalid) | CLK-DM | 0 | Memory attributes of the SBA manager. Constant 0b0000 (Device non-bufferable) | TOP port of the same name |
| `o_axi_sba_arprot` | output | 3 | data (valid with arvalid) | CLK-DM | `PARA_SBA_AXPROT` (constant) | Protection attributes of the SBA manager. Constant `PARA_SBA_AXPROT` | TOP port of the same name |
| `o_axi_sba_arqos` | output | 4 | data (valid with arvalid) | CLK-DM | 0 | Quality of service of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_arregion` | output | 4 | data (valid with arvalid) | CLK-DM | 0 | Region identifier of the SBA manager. Constant 0 | TOP port of the same name |
| `o_axi_sba_arvalid` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Read address valid of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_sba_arready` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Read address ready of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_sba_rid` | input | `PARA_SBA_ID_W` | data (valid with rvalid) | CLK-DM | N/A (input) | Read data ID of the SBA manager. Ignored | TOP port of the same name |
| `i_axi_sba_rdata` | input | `PARA_AXI_DATA_W` | data (valid with rvalid) | CLK-DM | N/A (input) | Read data of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_sba_rresp` | input | 2 | data (valid with rvalid) | CLK-DM | N/A (input) | Read response of the SBA manager. OKAY, EXOKAY: success; SLVERR: `sberror` 7; DECERR: `sberror` 2 | TOP port of the same name |
| `i_axi_sba_rlast` | input | 1 | data (valid with rvalid) | CLK-DM | N/A (input) | Last beat of the burst of the SBA manager. Ignored (single beat) | TOP port of the same name |
| `i_axi_sba_rvalid` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Read data valid of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_sba_rready` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Read data ready of the SBA manager. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_sba_start` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | Start of one access | `u_dm_ctrl` |
| `i_sba_wr` | input | 1 | data (valid with `i_sba_start`) | CLK-DM | N/A: an input has no reset value | 1: write | `u_dm_ctrl` |
| `i_sba_size` | input | 3 | data (valid with `i_sba_start`) | CLK-DM | N/A: an input has no reset value | Access size code | `u_dm_ctrl` |
| `i_sba_addr` | input | `PARA_AXI_ADDR_W` | data (valid with `i_sba_start`) | CLK-DM | N/A: an input has no reset value | Address | `u_dm_ctrl` |
| `i_sba_wdata` | input | 64 | data (valid with `i_sba_start`) | CLK-DM | N/A: an input has no reset value | Write data, right-aligned | `u_dm_ctrl` |
| `i_sba_timeout` | input | 32 | static | CLK-DM | N/A: an input has no reset value | Timeout in cycles, 0 disables | `u_dm_ctrl` |
| `i_sba_abort` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `dmactive` = 0: drain and report nothing | `u_dm_ctrl` |
| `o_sba_done` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Access finished | `u_dm_ctrl` |
| `o_sba_rdata` | output | 64 | data (valid with `o_sba_done`) | CLK-DM | N/A: combinational from `i_axi_sba_rdata` | Read data, right-aligned, zero-extended | `u_dm_ctrl` |
| `o_sba_err` | output | 3 | data (valid with `o_sba_done`) | CLK-DM | N/A: combinational (timeout or response code) | 0 OK, 1 timeout, 2 DECERR, 7 SLVERR | `u_dm_ctrl` |
| `o_sba_busy` | output | 1 | level | CLK-DM | 0 | FSM `sba` not IDLE | `u_dm_ctrl` |

### 5.2 Interface groups and protocol

- **AXI4 manager** (`o_axi_sba_*`, `i_axi_sba_*`): REF-007; single beat, one outstanding transaction; valid held until ready even in DRAIN (TOP 6.3 IF-003).
- **Command** (`i_sba_*`, `o_sba_*`): `i_sba_start` only when `o_sba_busy` = 0.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| `PARA_SBA_AXPROT` | 1 | 0 to 7 | AxPROT value |
| `PARA_AXI_ADDR_W` | 64 | 32 to 64 | Address width |
| `PARA_AXI_DATA_W` | 64 | 32, 64 | Lanes; 64-bit access only with 64 |
| `PARA_SBA_ID_W` | 1 | 1 to 16 | ID width (ID 0 used) |

## 7. FSMs

### 7.1 FSM sba

| State | Function |
|---|---|
| `ENUM_ST_SBA_IDLE` | Waits for an access request |
| `ENUM_ST_SBA_RD_ADDR` | Drives AR |
| `ENUM_ST_SBA_RD_DATA` | Waits for R |
| `ENUM_ST_SBA_WR_REQ` | Drives AW and W |
| `ENUM_ST_SBA_WR_RESP` | Waits for B |
| `ENUM_ST_SBA_DRAIN` | Completes the AXI handshakes and discards the result |

Transitions, exact conditions and priorities: TOP section 10.1 "FSM sba"; this file does not repeat them.

![FSM sba](../figures/fsm_sba/rvdbg_fsm_sba.svg)

Figure 7-1. FSM sba. Source: [draw.io](../figures/fsm_sba/rvdbg_fsm_sba.drawio), [JSON](../figures/fsm_sba/rvdbg_fsm_sba.json).

## 8. Waveforms

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| WF-011 | MFN-01 | Success: read | AR, R | ![WF-011](../figures/wf_011_sba_read.svg) |
| WF-012 | MFN-02 | Success: writes | AW, W, B | ![WF-012](../figures/wf_012_sba_write_inc.svg) |
| WF-013 | MFN-03 | Error: DECERR | RRESP | ![WF-013](../figures/wf_013_sba_axi_err.svg) |
| WF-014 | MFN-04 | Error: timeout and drain | Counter, DRAIN | ![WF-014](../figures/wf_014_sba_timeout.svg) |
| WF-028 | MFN-01 | Corner: byte lanes | ARSIZE, RDATA lane | ![WF-028](../figures/wf_028_sba_byte.svg) |

WF-xxx figures are the TOP waveforms of section 10.3; MWF figures are drawn for this module only.

## 9. Registers used

None: the module uses no register field; the SBA registers are in `u_dm_ctrl`.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-DM | 800 MHz | 20 FO4 | Lane selection about 8 FO4 (DP-006); counter about 14 FO4 (DP-005) | Within target |

Area and power estimate: About 156 flops (counter 32, no read data register, address and data registers for the channels, control). Power: idle except during debugger accesses.

## 11. Reset, errors and corner cases

RST-DM puts FSM `sba` in IDLE with all valids 0. `i_sba_abort` during a transaction moves the FSM to DRAIN; the result is discarded. A response that never comes keeps `o_sba_busy` = 1 until RST-DM (ERR-011).

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01, MFN-02 | Simulation with an AXI4 checker | TEST-011, TEST-012, TEST-028, SVA-007 |
| MFN-03, MFN-04 | Simulation | TEST-013, TEST-014 |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| MOI-04-01 | None beyond TOP section 20 | — | Closed |
