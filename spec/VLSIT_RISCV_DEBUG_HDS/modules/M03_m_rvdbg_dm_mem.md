---
module: "m_rvdbg_dm_mem"
top_specification: "../VLSIT_RISCV_DEBUG_HDS.md"
revision: "0.1"
---

# M03. m_rvdbg_dm_mem module specification

This file is one section of the IP specification (rules R-081 to R-084). The TOP specification `../VLSIT_RISCV_DEBUG_HDS.md` holds the IP-level requirements, interfaces, registers and PPA targets; this file narrows them to one module and adds only what the module needs. Refer to the TOP specification instead of copying it. Every behavior traces to a requirement of the TOP specification (`REQ-...`).

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_rvdbg_dm_mem` |
| Parent and instance names | `m_rvdbg_top/u_dm_mem` |
| Purpose | AXI4 subordinate that serves the 4 KiB debug memory window of TOP section 9 to the harts: the debug ROM, the flags, WHERETO, the abstract-command words, the program buffer with IMPEBREAK and the data words; it turns hart writes into events for `u_dm_ctrl`. |
| TOP requirements implemented | REQ-IF-008 to REQ-IF-010, REQ-FUNC-002, REQ-FUNC-012, REQ-FUNC-015, REQ-FUNC-017, REQ-FUNC-019, REQ-RESET-002 |
| Clock and reset domains | CLK-DM with RST-DM (not reset by RST-SOFT-DM, RDC-002) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | AXI4 subordinate with FIXED, INCR and WRAP bursts of 1 to 256 beats, round-robin AR/AW | Always | REQ-IF-008 |
| MF-02 | Debug ROM and memory map of TOP section 9 | Always | REQ-IF-010 |
| MF-03 | Event and data write decoding; ignored writes with OKAY | Always | REQ-IF-009 (DEC-004) |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Read burst | AR handshake | AxLEN + 1 beats from the decoded word; RLAST on the last | First beat 2 cycles after the AR handshake (one cycle loads the R register) | REQ-IF-008 |
| MFN-02 | Write burst | AW handshake | One write per beat; B after the last beat; OKAY | B 1 cycle after the last beat | REQ-IF-008 |
| MFN-03 | Hart events | Write beat to 0x100 to 0x10C with byte 0 of the word strobed (BUG-037) | One `o_mem_*` event pulse with the hart index | 1 after the W handshake; 0 for lane 0 of a split beat (`PARA_DMEM_WR_SPLIT` = 1, strobes in both lanes, DEC-025) | REQ-IF-010 |
| MFN-04 | Data write | Write beat to DATA | `o_mem_data_we` with lane and strobes | 1 after the W handshake; 0 for lane 0 of a split beat (`PARA_DMEM_WR_SPLIT` = 1, strobes in both lanes, DEC-025) | REQ-FUNC-012 |
| MFN-05 | Ignored write | Write beat to ROM, abstract words, progbuf or an unmapped offset | No change; BRESP OKAY | — | REQ-IF-009 |

## 4. Architecture

### 4.1 Function blocks and child instances

Function blocks are logic written directly in the RTL of this module (dashed outline in 4.2); child instances have a solid outline.

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| AXI control | function | FSM `mem`, round-robin pointer, burst address generation (DP-009), ID and response | 2-bit state, address 12 bits, beat count 8 bits, ID | AXI request channels | AXI response channels, read decode, write decode |
| Read decode and ROM | function | Address decode and read multiplexer of ROM, flags, WHERETO, abstract words, program buffer with IMPEBREAK and data (DP-003) | R data register | AXI control, `i_mem_*` images | `o_axi_dmem_rdata` |
| Write decode and events | function | Address decode of write beats; event pulses and data write strobes | Event pulse flops, two 5-bit hart-index registers, data-word write registers (`o_mem_data_we`/`wdata`/`wstrb`), split-phase flop when `PARA_DMEM_WR_SPLIT` = 1 and the bus is 64 bits (DEC-025) | AXI control, W data | `o_mem_*` events and data writes |

### 4.2 Block diagram

![Block diagram of m_rvdbg_dm_mem: dashed blocks are function blocks, solid blocks are child instances](figures/bd_dm_mem/m_rvdbg_dm_mem_block_diagram.svg)

```json
{
  "page_name": "BLOCK_DIAGRAM",
  "out_name": "m_rvdbg_dm_mem_block_diagram.drawio",
  "table_suffix": "",
  "layout": {
    "gap_h": 100,
    "gap_v": 90,
    "margin": 40,
    "block_h": 60
  },
  "top": {
    "frame_label": [
      "m_rvdbg_dm_mem",
      "(module)"
    ],
    "block_label": [
      "m_rvdbg_dm_mem",
      "(module)"
    ],
    "block_row": [
      "m_rvdbg_dm_mem (module)",
      "AXI4 subordinate that serves the 4 KiB debug memory window of TOP section 9 to the harts",
      "Section 1"
    ]
  },
  "frame_row": [
    "m_rvdbg_dm_mem frame",
    "AXI4 subordinate that serves the 4 KiB debug memory window of TOP section 9 to the harts: the debug ROM, the flags, WHERETO, the abstract-command words, the program buffer with IMPEBREAK and the data words; it turns hart writes into events for `u_dm_ctrl`",
    "Section 1"
  ],
  "frame_interfaces": [],
  "blocks": [
    {
      "key": "AXC",
      "label": [
        "AXI control",
        "(function)"
      ],
      "width": 140,
      "row": 0,
      "col": 0,
      "row_name": "AXI control (function)",
      "function": "FSM mem, round-robin pointer, burst address generation (DP-009), ID and response",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "RDD",
      "label": [
        "Read decode and ROM",
        "(function)"
      ],
      "width": 220,
      "row": 0,
      "col": 1,
      "row_name": "Read decode and ROM (function)",
      "function": "Address decode and read multiplexer of ROM, flags, WHERETO, abstract words, program buffer with IMPEBREAK and data (DP-003)",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "WRD",
      "label": [
        "Write decode and events",
        "(function)"
      ],
      "width": 280,
      "row": 1,
      "col": 0,
      "row_name": "Write decode and events (function)",
      "function": "Address decode of write beats; event pulses and data write strobes",
      "source": "Section 4.1",
      "block_type": "function"
    }
  ],
  "connectors": [
    {
      "id": "RADDR",
      "src": "AXC",
      "src_side": "R",
      "dst": "RDD",
      "dst_side": "L"
    },
    {
      "id": "WBEAT",
      "src": "AXC",
      "src_side": "B",
      "dst": "WRD",
      "dst_side": "T"
    }
  ],
  "externals": [
    {
      "id": "AXREQ",
      "block": "AXC",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "AXREQ",
        "AW, W, AR"
      ]
    },
    {
      "id": "AXRSP",
      "block": "AXC",
      "side": "T",
      "dir": "out",
      "pos": 0,
      "text": [
        "AXRSP",
        "B, R control"
      ]
    },
    {
      "id": "RDATA",
      "block": "RDD",
      "side": "B",
      "dir": "out",
      "pos": 0,
      "text": [
        "RDATA",
        "R data"
      ]
    },
    {
      "id": "IMG",
      "block": "RDD",
      "side": "R",
      "dir": "in",
      "pos": 0,
      "text": [
        "IMG",
        "images"
      ]
    },
    {
      "id": "EVT",
      "block": "WRD",
      "side": "B",
      "dir": "out",
      "pos": 0,
      "text": [
        "EVT",
        "events, data writes"
      ]
    }
  ],
  "nets": [],
  "interfaces": [
    {
      "id": "AXREQ",
      "name": "AXI4 request channels",
      "category": "standard protocol (AXI4)",
      "active": "harts -> AXI control",
      "signals": "i_axi_dmem_awid, i_axi_dmem_awaddr, i_axi_dmem_awlen, i_axi_dmem_awsize, i_axi_dmem_awburst, i_axi_dmem_awlock, i_axi_dmem_awcache, i_axi_dmem_awprot, i_axi_dmem_awqos, i_axi_dmem_awregion, i_axi_dmem_awvalid, i_axi_dmem_wdata, i_axi_dmem_wstrb, i_axi_dmem_wlast, i_axi_dmem_wvalid, i_axi_dmem_bready, i_axi_dmem_arid, i_axi_dmem_araddr, i_axi_dmem_arlen, i_axi_dmem_arsize, i_axi_dmem_arburst, i_axi_dmem_arlock, i_axi_dmem_arcache, i_axi_dmem_arprot, i_axi_dmem_arqos, i_axi_dmem_arregion, i_axi_dmem_arvalid, i_axi_dmem_rready; clock and reset of every block (tree not drawn): i_clk_dm, i_rst_n_dm"
    },
    {
      "id": "AXRSP",
      "name": "AXI4 response control",
      "category": "standard protocol (AXI4)",
      "active": "AXI control -> harts",
      "signals": "o_axi_dmem_awready, o_axi_dmem_wready, o_axi_dmem_bid, o_axi_dmem_bresp, o_axi_dmem_bvalid, o_axi_dmem_arready, o_axi_dmem_rid, o_axi_dmem_rresp, o_axi_dmem_rlast, o_axi_dmem_rvalid"
    },
    {
      "id": "RDATA",
      "name": "AXI4 read data",
      "category": "standard protocol (AXI4)",
      "active": "Read decode and ROM -> harts",
      "signals": "o_axi_dmem_rdata"
    },
    {
      "id": "RADDR",
      "name": "Read address and beat",
      "category": "internal control",
      "active": "AXI control -> Read decode and ROM",
      "signals": "rd_addr[11:0], rd_beat_en"
    },
    {
      "id": "WBEAT",
      "name": "Write beat",
      "category": "internal control",
      "active": "AXI control -> Write decode and events",
      "signals": "wr_addr[11:0], wr_beat_en, i_axi_dmem_wdata, i_axi_dmem_wstrb"
    },
    {
      "id": "IMG",
      "name": "Debug memory images",
      "category": "internal data",
      "active": "u_dm_ctrl -> Read decode and ROM",
      "signals": "i_mem_flag_go, i_mem_flag_resume, i_mem_whereto, i_mem_abscmd, i_mem_progbuf, i_mem_data"
    },
    {
      "id": "EVT",
      "name": "Events and data writes",
      "category": "internal control",
      "active": "Write decode and events -> u_dm_ctrl",
      "signals": "o_mem_halted, o_mem_going, o_mem_resuming, o_mem_exception, o_mem_hart_idx, o_mem_hart_idx_hi, o_mem_data_we, o_mem_data_wdata, o_mem_data_wstrb"
    }
  ],
  "legend_note": "The enclosing frame is m_rvdbg_dm_mem. Dashed blocks are function blocks of its own RTL; solid blocks are child instances. Clock and reset trees are not drawn.",
  "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-2. Block diagram of m_rvdbg_dm_mem: dashed blocks are function blocks, solid blocks are child instances. Source: `figures/bd_dm_mem/m_rvdbg_dm_mem_block_diagram.drawio` (draw.io, VLSIT library, drawn by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| `i_clk_dm` | input | 1 | clock | CLK-DM | N/A: a clock has no qualifier | DM clock: clock of the DM, both AXI4 ports, the APB port, the hart signals and the interrupt | TOP port of the same name |
| `i_rst_n_dm` | input | 1 | reset | CLK-DM | N/A: an input has no reset value | RST-DM from `u_rst_ctrl` | `u_rst_ctrl` |
| `i_axi_dmem_awid` | input | `PARA_DMEM_ID_W` | data (valid with awvalid) | CLK-DM | N/A (input) | Write address ID of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_awaddr` | input | `PARA_AXI_ADDR_W` | data (valid with awvalid) | CLK-DM | N/A (input) | Write address of the debug memory subordinate. Bits [11:0] decoded; upper bits ignored (the interconnect routes only the debug window) | TOP port of the same name |
| `i_axi_dmem_awlen` | input | 8 | data (valid with awvalid) | CLK-DM | N/A (input) | Burst length minus one of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_awsize` | input | 3 | data (valid with awvalid) | CLK-DM | N/A (input) | Bytes per beat, encoded of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_awburst` | input | 2 | data (valid with awvalid) | CLK-DM | N/A (input) | Burst type of the debug memory subordinate. FIXED, INCR and WRAP accepted; the reserved value 0b11 is treated as INCR | TOP port of the same name |
| `i_axi_dmem_awlock` | input | 1 | data (valid with awvalid) | CLK-DM | N/A (input) | Exclusive access of the debug memory subordinate. Ignored (exclusive access not supported, OKAY) | TOP port of the same name |
| `i_axi_dmem_awcache` | input | 4 | data (valid with awvalid) | CLK-DM | N/A (input) | Memory attributes of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_awprot` | input | 3 | data (valid with awvalid) | CLK-DM | N/A (input) | Protection attributes of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_awqos` | input | 4 | data (valid with awvalid) | CLK-DM | N/A (input) | Quality of service of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_awregion` | input | 4 | data (valid with awvalid) | CLK-DM | N/A (input) | Region identifier of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_awvalid` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Write address valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_dmem_awready` | output | 1 | level (valid/ready handshake) | CLK-DM | Combinational: NOT `i_axi_dmem_arvalid` after reset (FSM `mem` IDLE, pointer on the read) | Write address ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_wdata` | input | `PARA_AXI_DATA_W` | data (valid with wvalid) | CLK-DM | N/A (input) | Write data of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_wstrb` | input | `PARA_AXI_DATA_W`/8 | data (valid with wvalid) | CLK-DM | N/A (input) | Write byte strobes of the debug memory subordinate. Honoured per byte for writable words | TOP port of the same name |
| `i_axi_dmem_wlast` | input | 1 | data (valid with wvalid) | CLK-DM | N/A (input) | Last beat of the burst of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_wvalid` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Write data valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_dmem_wready` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Write data ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_dmem_bid` | output | `PARA_DMEM_ID_W` | data (valid with bvalid) | CLK-DM | 0 | Write response ID of the debug memory subordinate. Echoes the accepted AWID | TOP port of the same name |
| `o_axi_dmem_bresp` | output | 2 | data (valid with bvalid) | CLK-DM | 0 | Write response of the debug memory subordinate. Always OKAY (0b00) | TOP port of the same name |
| `o_axi_dmem_bvalid` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Write response valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_bready` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Write response ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_arid` | input | `PARA_DMEM_ID_W` | data (valid with arvalid) | CLK-DM | N/A (input) | Read address ID of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_araddr` | input | `PARA_AXI_ADDR_W` | data (valid with arvalid) | CLK-DM | N/A (input) | Read address of the debug memory subordinate. Bits [11:0] decoded; upper bits ignored (the interconnect routes only the debug window) | TOP port of the same name |
| `i_axi_dmem_arlen` | input | 8 | data (valid with arvalid) | CLK-DM | N/A (input) | Burst length minus one of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_arsize` | input | 3 | data (valid with arvalid) | CLK-DM | N/A (input) | Bytes per beat, encoded of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_arburst` | input | 2 | data (valid with arvalid) | CLK-DM | N/A (input) | Burst type of the debug memory subordinate. FIXED, INCR and WRAP accepted; the reserved value 0b11 is treated as INCR | TOP port of the same name |
| `i_axi_dmem_arlock` | input | 1 | data (valid with arvalid) | CLK-DM | N/A (input) | Exclusive access of the debug memory subordinate. Ignored (exclusive access not supported, OKAY) | TOP port of the same name |
| `i_axi_dmem_arcache` | input | 4 | data (valid with arvalid) | CLK-DM | N/A (input) | Memory attributes of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_arprot` | input | 3 | data (valid with arvalid) | CLK-DM | N/A (input) | Protection attributes of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_arqos` | input | 4 | data (valid with arvalid) | CLK-DM | N/A (input) | Quality of service of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_arregion` | input | 4 | data (valid with arvalid) | CLK-DM | N/A (input) | Region identifier of the debug memory subordinate. Ignored | TOP port of the same name |
| `i_axi_dmem_arvalid` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Read address valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_dmem_arready` | output | 1 | level (valid/ready handshake) | CLK-DM | Combinational: 1 after reset (FSM `mem` IDLE, round-robin pointer on the read) | Read address ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_dmem_rid` | output | `PARA_DMEM_ID_W` | data (valid with rvalid) | CLK-DM | 0 | Read data ID of the debug memory subordinate. Echoes the accepted ARID | TOP port of the same name |
| `o_axi_dmem_rdata` | output | `PARA_AXI_DATA_W` | data (valid with rvalid) | CLK-DM | 0 | Read data of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_dmem_rresp` | output | 2 | data (valid with rvalid) | CLK-DM | 0 | Read response of the debug memory subordinate. Always OKAY (0b00) | TOP port of the same name |
| `o_axi_dmem_rlast` | output | 1 | data (valid with rvalid) | CLK-DM | 0 | Last beat of the burst of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `o_axi_dmem_rvalid` | output | 1 | level (valid/ready handshake) | CLK-DM | 0 | Read data valid of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_axi_dmem_rready` | input | 1 | level (valid/ready handshake) | CLK-DM | N/A (input) | Read data ready of the debug memory subordinate. Per REF-007 A3.2 to A3.4 | TOP port of the same name |
| `i_mem_flag_go` | input | `PARA_HART_NUM` | level | CLK-DM | N/A: an input has no reset value | GO flags | `u_dm_ctrl` |
| `i_mem_flag_resume` | input | `PARA_HART_NUM` | level | CLK-DM | N/A: an input has no reset value | RESUME flags | `u_dm_ctrl` |
| `i_mem_whereto` | input | 32 | data | CLK-DM | N/A: an input has no reset value | WHERETO word | `u_dm_ctrl` |
| `i_mem_abscmd` | input | 256 | data | CLK-DM | N/A: an input has no reset value | Abstract-command words | `u_dm_ctrl` |
| `i_mem_progbuf` | input | 32 × `PARA_PROGBUF_SIZE` | data | CLK-DM | N/A: an input has no reset value | Program buffer | `u_dm_ctrl` |
| `i_mem_data` | input | 32 × `LPARA_DATACOUNT` | data | CLK-DM | N/A: an input has no reset value | Data words | `u_dm_ctrl` |
| `o_mem_halted` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Write beat to HALTED (0x100) | `u_dm_ctrl` |
| `o_mem_going` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Write beat to GOING (0x104) | `u_dm_ctrl` |
| `o_mem_resuming` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Write beat to RESUMING (0x108) | `u_dm_ctrl` |
| `o_mem_exception` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | Write beat to EXCEPTION (0x10C) | `u_dm_ctrl` |
| `o_mem_hart_idx` | output | 5 | data (valid with an event) | CLK-DM | 0 | Low 5 bits of the written word (lane 0 first) | `u_dm_ctrl` |
| `o_mem_hart_idx_hi` | output | 5 | data (valid with an event) | CLK-DM | 0 | Index of the GOING or EXCEPTION event when `PARA_DMEM_EVENT_DUAL` = 1, otherwise the same as `o_mem_hart_idx` (DEC-026) | `u_dm_ctrl` |
| `o_mem_data_we` | output | `LPARA_DATACOUNT` | pulse (1 cycle per word) | CLK-DM | 0 | Write beat to a DATA word | `u_dm_ctrl` |
| `o_mem_data_wdata` | output | 32 × `LPARA_DATACOUNT`, or 32 when `PARA_DMEM_WR_SPLIT` = 1 (DEC-025) | data (valid with `o_mem_data_we`) | CLK-DM | 0 | Written 32-bit lane | `u_dm_ctrl` |
| `o_mem_data_wstrb` | output | 4 × `LPARA_DATACOUNT`, or 4 when `PARA_DMEM_WR_SPLIT` = 1 | data (valid with `o_mem_data_we`) | CLK-DM | 0 | Byte strobes of the lane | `u_dm_ctrl` |

### 5.2 Interface groups and protocol

- **AXI4 subordinate** (`i_axi_dmem_*`, `o_axi_dmem_*`): REF-007; one transaction at a time; no exclusive support (AxLOCK ignored, OKAY); responses OKAY only (TOP 6.3 IF-002).
- **Images** (`i_mem_*` from `u_dm_ctrl`): flop outputs, read combinationally into the R register.
- **Events** (`o_mem_*`): one-cycle pulses in the cycle after the W beat.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| `PARA_HART_NUM` | 4 | 1 to 32 | Flag words |
| `PARA_HARTID_BASE` | 0 | TOP section 8 | ROM constant (DEC-010) |
| `PARA_PROGBUF_SIZE` | 2 | 1 to 16 | Program buffer range, IMPEBREAK address |
| `PARA_ABS_MEM_EN` | 0 | 0, 1 | `LPARA_DATACOUNT` (number of data words, width of `i_mem_data` and `o_mem_data_we`) |
| `PARA_XLEN` | 64 | 32, 64 | Number of data words at 0x3C0, `LPARA_DATACOUNT` = (`PARA_XLEN` / 32) × (1 + `PARA_ABS_MEM_EN`), and with it the width of `i_mem_data`, `o_mem_data_we` and, with `PARA_DMEM_WR_SPLIT` = 0, `o_mem_data_wdata`/`o_mem_data_wstrb`. The debug ROM does not depend on `PARA_XLEN` (DEC-024) |
| `PARA_AXI_ADDR_W` | 64 | 32 to 64 | Address port width; only bits 11:0 decoded |
| `PARA_AXI_DATA_W` | 64 | 32, 64 | Lanes |
| `PARA_DMEM_ID_W` | 4 | 1 to 16 | ID width |
| `PARA_DMEM_WR_SPLIT` | 0 | 0, 1 | Data-word write port (DEC-025) |
| `PARA_DMEM_EVENT_DUAL` | 0 | 0, 1 | Two events in one 64-bit beat (DEC-026) |

## 7. FSMs

### 7.1 FSM mem

| State | Function |
|---|---|
| `ENUM_ST_MEM_IDLE` | Arbitrates AR against AW (round robin) |
| `ENUM_ST_MEM_RD` | Returns AxLEN + 1 beats |
| `ENUM_ST_MEM_WR` | Accepts AxLEN + 1 write beats |
| `ENUM_ST_MEM_BRESP` | Returns the write response |

Transitions, exact conditions and priorities: TOP section 10.1 "FSM mem"; this file does not repeat them.

![FSM mem](../figures/fsm_mem/rvdbg_fsm_mem.svg)

Figure 7-1. FSM mem. Source: [draw.io](../figures/fsm_mem/rvdbg_fsm_mem.drawio), [JSON](../figures/fsm_mem/rvdbg_fsm_mem.json).

## 8. Waveforms

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| WF-019 | MFN-01 | Success: INCR burst of 4 | AR, R | ![WF-019](../figures/wf_019_dmem_burst.svg) |
| WF-005 | MFN-02, MFN-03 | Success: HALTED write | AW, W, B, event | ![WF-005](../figures/wf_005_halt.svg) |
| WF-007 | MFN-04 | Success: data write by the hart | AW 0x3C0 | ![WF-007](../figures/wf_007_abs_read.svg) |
| WF-020 | MFN-05 | Error case without error response: ignored write | AW, W, B OKAY | ![WF-020](../figures/wf_020_dmem_ignored.svg) |

WF-xxx figures are the TOP waveforms of section 10.3; MWF figures are drawn for this module only.

## 9. Registers used

None: the module uses no register field.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-DM | 800 MHz | 20 FO4 | Read decode and 72-word multiplexer, about 18 FO4 (DP-003) | Within target; R data registered |

Area and power estimate: About 60 flops plus the ROM logic (about 30 words). Power: active only when a hart is in Debug Mode.

## 11. Reset, errors and corner cases

RST-DM only; a beat in flight at `dmactive` = 0 completes (RDC-002). A WLAST that disagrees with the beat count is ignored and the count ends the burst (TOP 10.1). Reads and writes outside the window cannot occur: only bits 11:0 are decoded (ASM-002).

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01, MFN-02 | Simulation with an AXI4 checker | TEST-019, SVA-006, COV-005 |
| MFN-03 to MFN-05 | Simulation | TEST-005, TEST-020 |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| MOI-03-01 | Final ROM instruction listing per `PARA_XLEN` (RTL step, from REF-001 A.2) | Designer | Closed: one listing for RV32 and RV64 (TOP DEC-024 and section 9) |
