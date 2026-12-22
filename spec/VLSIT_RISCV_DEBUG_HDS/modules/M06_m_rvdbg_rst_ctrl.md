---
module: "m_rvdbg_rst_ctrl"
top_specification: "../VLSIT_RISCV_DEBUG_HDS.md"
revision: "0.2"
---

# M06. m_rvdbg_rst_ctrl module specification

This file is one section of the IP specification (rules R-081 to R-084). The TOP specification `../VLSIT_RISCV_DEBUG_HDS.md` holds the IP-level requirements, interfaces, registers and PPA targets; this file narrows them to one module and adds only what the module needs. Refer to the TOP specification instead of copying it. Every behavior traces to a requirement of the TOP specification (`REQ-...`).

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_rvdbg_rst_ctrl` |
| Parent and instance names | `m_rvdbg_top/u_rst_ctrl` |
| Purpose | Builds the three reset trees of the IP: the TCK reset is the AND of TRST* and the DM reset (RDC-001), the DMI reset is the DM reset released in CLK-TCK (DEC-035, BUG-026), each reset is asserted asynchronously and released synchronously by a reset synchronizer, and in scan mode the synchronizers are bypassed so that ATPG controls the resets directly (REF-003 RST-04). |
| TOP requirements implemented | REQ-RESET-001, REQ-DFT-001, REQ-CLK-001 |
| Clock and reset domains | CLK-TCK with RST-TCK and RST-DMI, CLK-DM with RST-DM (TOP section 7.3) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | Asynchronous assertion and 2-stage synchronized release of each reset | Always | REQ-RESET-001 |
| MF-02 | TCK reset includes the DM reset | Always | REQ-RESET-001 (RDC-001) |
| MF-03 | Scan bypass of the three synchronizers | Always | REQ-DFT-001 |
| MF-04 | DMI reset: the DM reset alone, released in CLK-TCK; TRST* does not reset the DMI path | Always | REQ-RESET-001 (RDC-001, DEC-035) |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | DM reset | `i_rst_n_dm` falls, or rises | `o_rst_n_dm_sync` falls at once; it rises on the 2nd `i_clk_dm` rising edge after `i_rst_n_dm` rises | 0 (assert), 2 (release) | REQ-RESET-001 |
| MFN-02 | TCK reset | `i_rst_n_tck` or `i_rst_n_dm` falls, or both are 1 again | `o_rst_n_tck_sync` falls at once; it rises on the 2nd `i_clk_tck` rising edge after both inputs are 1 | 0 (assert), 2 (release) | REQ-RESET-001 |
| MFN-03 | Scan bypass | `i_dft_scan_mode` = 1 | `o_rst_n_dm_sync` = `o_rst_n_dmi_sync` = `i_rst_n_dm` and `o_rst_n_tck_sync` = `i_rst_n_tck` AND `i_rst_n_dm`, without synchronizer delay | 0 | REQ-DFT-001 |
| MFN-04 | DMI reset | `i_rst_n_dm` falls, or rises | `o_rst_n_dmi_sync` falls at once; it rises on the 2nd `i_clk_tck` rising edge after `i_rst_n_dm` rises; `i_rst_n_tck` has no effect | 0 (assert), 2 (release) | REQ-RESET-001 |

## 4. Architecture

### 4.1 Function blocks and child instances

Function blocks are logic written directly in the RTL of this module (dashed outline in 4.2); child instances have a solid outline.

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| TCK reset combine | function | AND of `i_rst_n_tck` and `i_rst_n_dm`: one `VLSIT_CELL_AND2` instance (`u_dont_touch_rst_and_tck`, R-032), no flop | None | `i_rst_n_tck`, `i_rst_n_dm` | `u_rst_sync_tck`, Scan bypass |
| u_rst_sync_tck | instance (`m_vlsit_rst_sync`) | Reset synchronizer of CLK-TCK, `PARA_RST_SYNC_TYPE` = 2 | 2 synchronizer flops (see 000_Common) | TCK reset combine, `i_clk_tck` | Scan bypass |
| u_rst_sync_dmi | instance (`m_vlsit_rst_sync`) | Reset synchronizer of `i_rst_n_dm` in CLK-TCK (DMI reset, DEC-035), `PARA_RST_SYNC_TYPE` = 2 | 2 synchronizer flops | `i_rst_n_dm`, `i_clk_tck` | Scan bypass |
| u_rst_sync_dm | instance (`m_vlsit_rst_sync`) | Reset synchronizer of CLK-DM, `PARA_RST_SYNC_TYPE` = 2 | 2 synchronizer flops | `i_rst_n_dm`, `i_clk_dm` | Scan bypass |
| Scan bypass | function | Three `VLSIT_CELL_MUX2` instances (`u_dont_touch_rst_mux_tck`, `u_dont_touch_rst_mux_dmi`, `u_dont_touch_rst_mux_dm`, R-032) selecting the unsynchronized reset when `i_dft_scan_mode` = 1 | None | The three synchronizers, TCK reset combine, `i_rst_n_dm`, `i_dft_scan_mode` | `o_rst_n_tck_sync`, `o_rst_n_dmi_sync`, `o_rst_n_dm_sync` |

### 4.2 Block diagram

![Block diagram of m_rvdbg_rst_ctrl: dashed blocks are function blocks, solid blocks are child instances](figures/bd_rst_ctrl/m_rvdbg_rst_ctrl_block_diagram.svg)

```json
{
  "page_name": "BLOCK_DIAGRAM",
  "out_name": "m_rvdbg_rst_ctrl_block_diagram.drawio",
  "table_suffix": "",
  "layout": {
    "gap_h": 100,
    "gap_v": 90,
    "margin": 40,
    "block_h": 60
  },
  "top": {
    "frame_label": [
      "m_rvdbg_rst_ctrl",
      "(module)"
    ],
    "block_label": [
      "m_rvdbg_rst_ctrl",
      "(module)"
    ],
    "block_row": [
      "m_rvdbg_rst_ctrl (module)",
      "Builds the two reset trees of the IP",
      "Section 1"
    ]
  },
  "frame_row": [
    "m_rvdbg_rst_ctrl frame",
    "Builds the two reset trees of the IP: the TCK reset is the AND of TRST* and the DM reset (RDC-001), each reset is asserted asynchronously and released synchronously by a reset synchronizer, and in scan mode both synchronizers are bypassed so that ATPG controls the resets directly (REF-003 RST-04)",
    "Section 1"
  ],
  "frame_interfaces": [],
  "blocks": [
    {
      "key": "TCK_AND",
      "label": [
        "TCK reset combine",
        "(function)"
      ],
      "width": 200,
      "row": 0,
      "col": 0,
      "row_name": "TCK reset combine (function)",
      "function": "AND of the TRST* input and the DM reset input (one cell, no flop)",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "SYNC_TCK",
      "label": [
        "u_rst_sync_tck",
        "(m_vlsit_rst_sync)"
      ],
      "width": 220,
      "row": 0,
      "col": 1,
      "row_name": "u_rst_sync_tck (m_vlsit_rst_sync)",
      "function": "Reset synchronizer of CLK-TCK, PARA_RST_SYNC_TYPE = 2",
      "source": "Section 4.1"
    },
    {
      "key": "SYNC_DM",
      "label": [
        "u_rst_sync_dm",
        "(m_vlsit_rst_sync)"
      ],
      "width": 220,
      "row": 1,
      "col": 1,
      "row_name": "u_rst_sync_dm (m_vlsit_rst_sync)",
      "function": "Reset synchronizer of CLK-DM, PARA_RST_SYNC_TYPE = 2",
      "source": "Section 4.1"
    },
    {
      "key": "BYP",
      "label": [
        "Scan bypass",
        "(function)"
      ],
      "width": 140,
      "row": 0,
      "col": 2,
      "row_name": "Scan bypass (function)",
      "function": "Two 2:1 multiplexers that select the unsynchronized resets in scan mode",
      "source": "Section 4.1",
      "block_type": "function"
    }
  ],
  "connectors": [
    {
      "id": "RTA",
      "src": "TCK_AND",
      "src_side": "R",
      "dst": "SYNC_TCK",
      "dst_side": "L"
    },
    {
      "id": "RTS",
      "src": "SYNC_TCK",
      "src_side": "R",
      "dst": "BYP",
      "dst_side": "L"
    },
    {
      "id": "RDS",
      "src": "SYNC_DM",
      "src_side": "R",
      "dst": "BYP",
      "dst_side": "L"
    },
    {
      "id": "RTB",
      "src": "TCK_AND",
      "src_side": "T",
      "dst": "BYP",
      "dst_side": "T"
    }
  ],
  "externals": [
    {
      "id": "RSTI",
      "block": "TCK_AND",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "RSTI",
        "TRST*, DM reset"
      ]
    },
    {
      "id": "i_rst_n_dm",
      "block": "SYNC_DM",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "i_rst_n_dm"
      ]
    },
    {
      "id": "RSTO",
      "block": "BYP",
      "side": "R",
      "dir": "out",
      "pos": 0,
      "text": [
        "RSTO"
      ]
    },
    {
      "id": "i_dft_scan_mode",
      "block": "BYP",
      "side": "B",
      "dir": "in",
      "pos": 0,
      "text": [
        "i_dft_scan_mode"
      ]
    }
  ],
  "nets": [],
  "interfaces": [
    {
      "id": "RSTI",
      "name": "Reset inputs",
      "category": "reset",
      "active": "SoC -> TCK reset combine",
      "signals": "i_rst_n_tck, i_rst_n_dm; clock and reset of every block (tree not drawn): i_clk_tck, i_clk_dm"
    },
    {
      "id": "i_rst_n_dm",
      "name": "DM reset input",
      "category": "reset",
      "active": "SoC -> u_rst_sync_dm",
      "signals": "i_rst_n_dm"
    },
    {
      "id": "RTA",
      "name": "Combined TCK reset",
      "category": "reset",
      "active": "TCK reset combine -> u_rst_sync_tck",
      "signals": "rst_n_tck_comb -> i_rst_n_src"
    },
    {
      "id": "RTS",
      "name": "Synchronized TCK reset",
      "category": "reset",
      "active": "u_rst_sync_tck -> Scan bypass",
      "signals": "o_rst_n_dst (TCK)"
    },
    {
      "id": "RDS",
      "name": "Synchronized DM reset",
      "category": "reset",
      "active": "u_rst_sync_dm -> Scan bypass",
      "signals": "o_rst_n_dst (DM)"
    },
    {
      "id": "RTB",
      "name": "Unsynchronized resets for scan",
      "category": "reset",
      "active": "TCK reset combine -> Scan bypass",
      "signals": "rst_n_tck_comb, i_rst_n_dm"
    },
    {
      "id": "RSTO",
      "name": "Synchronized resets",
      "category": "reset",
      "active": "Scan bypass -> all blocks",
      "signals": "o_rst_n_tck_sync, o_rst_n_dm_sync"
    },
    {
      "id": "i_dft_scan_mode",
      "name": "Scan mode",
      "category": "DFT",
      "active": "tester -> Scan bypass",
      "signals": "i_dft_scan_mode"
    }
  ],
  "legend_note": "The enclosing frame is m_rvdbg_rst_ctrl. Dashed blocks are function blocks of its own RTL; solid blocks are child instances. Clock and reset trees are not drawn.",
  "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-2. Block diagram of m_rvdbg_rst_ctrl: dashed blocks are function blocks, solid blocks are child instances. Source: `figures/bd_rst_ctrl/m_rvdbg_rst_ctrl_block_diagram.drawio` (draw.io, VLSIT library, drawn by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| `i_clk_tck` | input | 1 | clock | CLK-TCK | N/A: a clock has no qualifier | JTAG test clock TCK | TOP port of the same name |
| `i_clk_dm` | input | 1 | clock | CLK-DM | N/A: a clock has no qualifier | DM clock: clock of the DM, both AXI4 ports, the APB port, the hart signals and the interrupt | TOP port of the same name |
| `i_rst_n_tck` | input | 1 | reset | Asynchronous | N/A: a reset has no qualifier | JTAG test reset TRST*, active low. Tie to 1 if the board has no TRST*; power-on reset still comes from `i_rst_n_dm` | TOP port of the same name |
| `i_rst_n_dm` | input | 1 | reset | Asynchronous | N/A: a reset has no qualifier | DM reset, active low: debug power-on or always-on reset of the SoC; never driven by `o_ctrl_ndmreset` | TOP port of the same name |
| `i_dft_scan_mode` | input | 1 | static | Asynchronous | N/A: an input has no reset value | Scan test mode: bypasses the reset synchronizers and forces the debug gate to 0 | TOP port of the same name |
| `o_rst_n_tck_sync` | output | 1 | reset | CLK-TCK | 0 while a reset input is 0 | RST-TCK: TCK-domain reset of the TAP, active low | `u_dtm` (`i_rst_n_tck`: TAP, IR, scan registers, TDO) |
| `o_rst_n_dmi_sync` | output | 1 | reset | CLK-TCK | 0 while `i_rst_n_dm` = 0 | RST-DMI: DM reset released in CLK-TCK, active low; not asserted by TRST* (DEC-035) | `u_dtm` (`i_rst_n_dmi`), source half of `u_dmi_req_cdc`, destination half of `u_dmi_resp_cdc` |
| `o_rst_n_dm_sync` | output | 1 | reset | CLK-DM | 0 while `i_rst_n_dm` = 0 | RST-DM: DM-domain reset, active low | All CLK-DM blocks and the CSR |

### 5.2 Interface groups and protocol

- **Reset inputs** (`i_rst_n_tck`, `i_rst_n_dm`): asynchronous, active low, any width (TOP section 7.3).
- **Synchronized resets** (`o_rst_n_tck_sync`, `o_rst_n_dmi_sync`, `o_rst_n_dm_sync`): asynchronous assertion, release on the 2nd rising edge of the domain clock; they drive only reset pins.
- **DFT** (`i_dft_scan_mode`): static during a test; 0 in function (EXC-006).

## 6. Parameters

The module has no parameter. The localparam `LPARA_RST_SYNC_TYPE` = 2 sets `PARA_RST_SYNC_TYPE` of the three synchronizers (2 flops).

## 7. FSMs

None: the module has no state machine; it is three reset synchronizers and combinational logic.

## 8. Waveforms

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| MWF-06-01 | MFN-01, MFN-02 | Success: DM reset asserts both resets; TRST* alone asserts only the TCK reset | `i_rst_n_dm`, `i_rst_n_tck`, `o_rst_n_dm_sync`, `o_rst_n_tck_sync` | ![MWF-06-01](figures/mwf_06_01_rst.svg) |
| MWF-06-02 | MFN-03 | Corner: scan mode bypass | `i_dft_scan_mode`, `i_rst_n_dm`, `o_rst_n_dm_sync` | ![MWF-06-02](figures/mwf_06_02_scan.svg) |

WF-xxx figures are the TOP waveforms of section 10.3; MWF figures are drawn for this module only.

**MWF-06-01 Success: DM reset asserts both resets; TRST* alone asserts only the TCK reset**

![MWF-06-01](figures/mwf_06_01_rst.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "p.........."
  },
  {
   "name": "i_rst_n_dm",
   "wave": "1.0..1....."
  },
  {
   "name": "o_rst_n_dm_sync",
   "wave": "1.0....1..."
  },
  {
   "name": "i_clk_tck",
   "wave": "P.........."
  },
  {
   "name": "i_rst_n_tck",
   "wave": "1......0.1."
  },
  {
   "name": "o_rst_n_tck_sync",
   "wave": "1.0........"
  }
 ],
 "head": {
  "text": "DM reset asserts both resets; TRST* alone asserts only the TCK reset"
 },
 "foot": {
  "text": "Release on the 2nd rising edge of the domain clock; the last release continues after the window"
 },
 "config": {
  "hscale": 2
 }
}
```

Figure 8-1. DM reset asserts both resets; TRST* alone asserts only the TCK reset. Source: [WaveJSON](figures/mwf_06_01_rst.json).

**MWF-06-02 Corner: scan mode bypass**

![MWF-06-02](figures/mwf_06_02_scan.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "p......."
  },
  {
   "name": "i_dft_scan_mode",
   "wave": "01......"
  },
  {
   "name": "i_rst_n_dm",
   "wave": "1..0.1.."
  },
  {
   "name": "o_rst_n_dm_sync",
   "wave": "1..0.1.."
  }
 ],
 "head": {
  "text": "Scan mode: the synchronizer is bypassed"
 },
 "foot": {
  "text": "o_rst_n_dm_sync follows i_rst_n_dm without delay"
 },
 "config": {
  "hscale": 2
 }
}
```

Figure 8-2. Scan mode: the synchronizer is bypassed. Source: [WaveJSON](figures/mwf_06_02_scan.json).

## 9. Registers used

None: the module uses no register field.

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-DM, CLK-TCK | 800 MHz, 50 MHz | 20 FO4, 30 FO4 | Reset tree only; data paths: AND plus 2:1 multiplexer, about 3 FO4 (count) | Within target |

Area and power estimate: 4 synchronizer flops and 3 cells. Power: only the synchronizers toggle, once per reset.

## 11. Reset, errors and corner cases

The module has no reset of its own. A glitch shorter than the reset pin minimum pulse of the library on `i_rst_n_dm` or `i_rst_n_tck` is outside the specification (TOP ASM-004 style integration check). When `i_rst_n_dm` falls during a TCK-domain transaction, the TCK reset is also asserted; this is required by RDC-001.

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01, MFN-02 | Simulation (TEST-032) and RDC analysis | Release on the 2nd clock edge; TCK reset follows the DM reset |
| MFN-03 | Simulation (TEST-035) and DFT rule check | No synchronizer delay in scan mode |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| MOI-06-01 | Confirm the library reset-pin minimum pulse width for the AND output | Integrator | Open |
