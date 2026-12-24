---
module: "m_rvdbg_sec"
top_specification: "../VLSIT_RISCV_DEBUG_HDS.md"
revision: "0.2"
---

# M05. m_rvdbg_sec module specification

This file is one section of the IP specification (rules R-081 to R-084). The TOP specification `../VLSIT_RISCV_DEBUG_HDS.md` holds the IP-level requirements, interfaces, registers and PPA targets; this file narrows them to one module and adds only what the module needs. Refer to the TOP specification instead of copying it. Every behavior traces to a requirement of the TOP specification (`REQ-...`).

## 1. Overview

| Item | Value |
|---|---|
| Module | `m_rvdbg_sec` |
| Parent and instance names | `m_rvdbg_top/u_sec` |
| Purpose | Security and SoC status block: synchronizes the asynchronous inputs, forms the debug gate from the life-cycle enable, the sticky software lock and scan mode, decodes the authentication result, optionally hardens the gate against fault injection (`PARA_GATE_HARDEN`), counts authentication failures, builds the four debug events and the interrupt, and assembles the CSR status fields. |
| TOP requirements implemented | REQ-SEC-001, REQ-SEC-003, REQ-SEC-004 (decode), REQ-SEC-006, REQ-SEC-007, REQ-SEC-008, REQ-REG-002, REQ-REG-003, REQ-CLK-003, REQ-DFT-001 |
| Clock and reset domains | CLK-DM with RST-DM; inputs asynchronous (CDC-003) |

## 2. Features

| Feature ID | Feature | Configuration or applicability | Requirement |
|---|---|---|---|
| MF-01 | 2-flop synchronizers of all asynchronous inputs | Always | REQ-CLK-003 |
| MF-02 | Debug gate and sticky software lock | Always | REQ-SEC-001, REQ-SEC-003, REQ-DFT-001 |
| MF-03 | Failed-attempt counter | `PARA_AUTH_EN` = 1 | REQ-SEC-006 |
| MF-04 | Events, injection and interrupt | Always | REQ-REG-002, REQ-REG-003 |
| MF-05 | Fault-injection hardened gate: 4-bit enable, authentication and lock codes, complementary gate registers, sticky alarm | `PARA_GATE_HARDEN` = 1 | REQ-SEC-007, REQ-SEC-008 |

## 3. Functions

| Function ID | Function | Trigger | Observable result | Latency (cycles) | Requirement |
|---|---|---|---|---|---|
| MFN-01 | Input synchronization | Any change of an asynchronous input | Synchronized value 2 cycles later; trigger rising edge as a 1-cycle pulse | 2 (the trigger pulse is in the cycle in which the synchronized level rises) | REQ-CLK-003 |
| MFN-02 | Debug gate | `i_ctrl_debug_en`, lock, alarm, scan mode | `o_sec_gate` = (synchronized enable = `LPARA_GATE_OPEN`) AND NOT lock AND NOT alarm AND NOT scan mode; with `PARA_GATE_HARDEN` = 1 the enable must be the open code in two consecutive cycles (BUG-028) and the output is `reg_gate` AND NOT `reg_gate_n` AND NOT alarm (BUG-027) | 2 after the `o_apb_pready` cycle of the APB lock write; opening from the enable 1 cycle longer with `PARA_GATE_HARDEN` = 1 | REQ-SEC-001, REQ-SEC-007 |
| MFN-03 | Software lock | `i_lock_set` = 1 | Lock latch = 1 until RST-DM | 1 | REQ-SEC-003 |
| MFN-04 | Failure count | `i_auth_fail` pulse | `o_auth_fail_cnt` + 1, saturating at 0xFFFF | 1 | REQ-SEC-006 |
| MFN-06 | Authentication decode | `i_auth_ok` | `o_sec_auth_dec` = (`i_auth_ok` = `LPARA_GATE_OPEN`), combinational | 0 | REQ-SEC-004, REQ-SEC-007 |
| MFN-07 | Gate fault check | `PARA_GATE_HARDEN` = 1; `reg_gate` equal to `reg_gate_n`, or a lock code other than 4'b0101 and 4'b0000 | `reg_gate_alarm` = 1 until RST-DM; gate closed; `o_sec_alarm` = `o_sts_gate_alarm` = 1 | 1 | REQ-SEC-008 |
| MFN-05 | Events and interrupt | `dmactive` edges, `i_auth_fail`, `i_sec_sberr_evt`, injection rising edge | `o_irq_we_*` pulse; `o_irq_sts_*`; `o_int_rvdbg` registered OR | 1 to load, 1 to interrupt | REQ-REG-002, REQ-REG-003 |

## 4. Architecture

### 4.1 Function blocks and child instances

Function blocks are logic written directly in the RTL of this module (dashed outline in 4.2); child instances have a solid outline.

| Block | Type | Function | State elements | Inputs (from) | Outputs (to) |
|---|---|---|---|---|---|
| u_sync_* | instance (`m_vlsit_afifo_cell_sync`): `gen_sync_en[*].u_sync`, `gen_sync_hart[*].u_sync_rst`, `gen_sync_hart[*].u_sync_unavail`, `u_sync_ndmrst`, `gen_trigger.gen_sync_trig[*].u_sync` | One 2-flop synchronizer per asynchronous input bit: debug enable, hart status, ndmreset pending, triggers | 2 flops per bit | Asynchronous input pins | Trigger edge detect, Debug gate, `o_sec_*` |
| Trigger edge detect | function | Rising-edge detector of each synchronized trigger | 1 flop per trigger | u_sync_* | `o_sec_ext_trigger` |
| Debug gate and checker | function | Lock latch set by `i_lock_set`; gate = (enable = `LPARA_GATE_OPEN`) AND NOT lock AND NOT alarm AND NOT `i_dft_scan_mode`; decode of `i_auth_ok`. With `PARA_GATE_HARDEN` = 1: lock code `reg_sw_lock` (4 bits, unlocked 4'b0101, locked 4'b0000), `reg_gate` and `reg_gate_n` each fed by its own comparator, the delayed enable sample `reg_debug_en_d` read by both comparators (BUG-028), the sticky `reg_gate_alarm` (DEC-022), and the gate output AND of the pair and NOT alarm (BUG-027) | 1-bit lock and gate register; with hardening 4-bit lock code, 2 gate registers, 1 alarm register | u_sync_*, `i_lock_set`, `i_dft_scan_mode`, `i_auth_ok` | `o_sec_gate`, `o_sec_auth_dec`, `o_sec_alarm`, status assembly |
| Failure counter | function | Saturating 16-bit counter of `i_auth_fail` | 16-bit counter | `i_auth_fail` | `o_auth_fail_cnt`, event logic |
| Event and interrupt logic | function | Edge detectors of `dmactive` and injections; raw loads; status = raw AND enable; registered OR | Edge flops, 1-bit interrupt register | `i_sec_*`, `i_irq_*`, `i_auth_fail` | `o_irq_we_*`, `o_irq_sts_*`, `o_int_rvdbg` |
| Status assembly | function | Drives the seven `o_sts_*` fields | None | Debug gate and lock, `i_sec_*` | `o_sts_*` |

### 4.2 Block diagram

![Block diagram of m_rvdbg_sec: dashed blocks are function blocks, solid blocks are child instances](figures/bd_sec/m_rvdbg_sec_block_diagram.svg)

```json
{
  "page_name": "BLOCK_DIAGRAM",
  "out_name": "m_rvdbg_sec_block_diagram.drawio",
  "table_suffix": "",
  "layout": {
    "gap_h": 100,
    "gap_v": 90,
    "margin": 40,
    "block_h": 60
  },
  "top": {
    "frame_label": [
      "m_rvdbg_sec",
      "(module)"
    ],
    "block_label": [
      "m_rvdbg_sec",
      "(module)"
    ],
    "block_row": [
      "m_rvdbg_sec (module)",
      "Security and SoC status block",
      "Section 1"
    ]
  },
  "frame_row": [
    "m_rvdbg_sec frame",
    "Security and SoC status block: synchronizes the asynchronous inputs, forms the debug gate from the life-cycle enable, the sticky software lock and scan mode, counts authentication failures, builds the four debug events and the interrupt, and assembles the CSR status fields",
    "Section 1"
  ],
  "frame_interfaces": [],
  "blocks": [
    {
      "key": "SYNC",
      "label": [
        "u_sync_*",
        "(m_vlsit_afifo_cell_sync)"
      ],
      "width": 300,
      "row": 0,
      "col": 0,
      "row_name": "u_sync_* (m_vlsit_afifo_cell_sync)",
      "function": "One 2-flop synchronizer per asynchronous input bit: debug enable, hart status, ndmreset pending, triggers",
      "source": "Section 4.1"
    },
    {
      "key": "EDGE",
      "label": [
        "Trigger edge detect",
        "(function)"
      ],
      "width": 220,
      "row": 1,
      "col": 0,
      "row_name": "Trigger edge detect (function)",
      "function": "Rising-edge detector of each synchronized trigger",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "GATE",
      "label": [
        "Debug gate and checker",
        "(function)"
      ],
      "width": 240,
      "row": 0,
      "col": 1,
      "row_name": "Debug gate and checker (function)",
      "function": "Lock latch set by the CSR lock write; gate = enable AND NOT lock AND NOT alarm AND NOT scan mode; decode of the authentication result; optional 4-bit codes, complementary gate registers and sticky fault alarm",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "STS",
      "label": [
        "Status assembly",
        "(function)"
      ],
      "width": 180,
      "row": 1,
      "col": 1,
      "row_name": "Status assembly (function)",
      "function": "Drives the seven status fields of the CSR",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "CNT",
      "label": [
        "Failure counter",
        "(function)"
      ],
      "width": 180,
      "row": 2,
      "col": 0,
      "row_name": "Failure counter (function)",
      "function": "Saturating 16-bit counter of authentication failures",
      "source": "Section 4.1",
      "block_type": "function"
    },
    {
      "key": "EVT",
      "label": [
        "Event and interrupt logic",
        "(function)"
      ],
      "width": 300,
      "row": 2,
      "col": 1,
      "row_name": "Event and interrupt logic (function)",
      "function": "Edge detectors of dmactive and injections; raw loads; status = raw AND enable; registered OR",
      "source": "Section 4.1",
      "block_type": "function"
    }
  ],
  "connectors": [
    {
      "id": "SY",
      "src": "SYNC",
      "src_side": "R",
      "dst": "GATE",
      "dst_side": "L"
    },
    {
      "id": "SYT",
      "src": "SYNC",
      "src_side": "B",
      "dst": "EDGE",
      "dst_side": "T"
    },
    {
      "id": "GS",
      "src": "GATE",
      "src_side": "B",
      "dst": "STS",
      "dst_side": "T"
    },
    {
      "id": "CE",
      "src": "CNT",
      "src_side": "R",
      "dst": "EVT",
      "dst_side": "L"
    }
  ],
  "externals": [
    {
      "id": "ASYNC",
      "block": "SYNC",
      "side": "L",
      "dir": "in",
      "pos": 0,
      "text": [
        "ASYNC",
        "async inputs"
      ]
    },
    {
      "id": "SECO",
      "block": "EDGE",
      "side": "L",
      "dir": "out",
      "pos": 0,
      "text": [
        "SECO",
        "to u_dm_ctrl"
      ]
    },
    {
      "id": "LOCK",
      "block": "GATE",
      "side": "T",
      "dir": "in",
      "pos": 0,
      "text": [
        "LOCK",
        "lock, scan"
      ]
    },
    {
      "id": "STSO",
      "block": "STS",
      "side": "R",
      "dir": "out",
      "pos": 0,
      "text": [
        "STSO",
        "CSR status"
      ]
    },
    {
      "id": "i_auth_fail",
      "block": "CNT",
      "side": "B",
      "dir": "in",
      "pos": 0,
      "text": [
        "i_auth_fail"
      ]
    },
    {
      "id": "IRQ",
      "block": "EVT",
      "side": "R",
      "dir": "out",
      "pos": 0,
      "text": [
        "IRQ",
        "events, interrupt"
      ]
    },
    {
      "id": "SECI",
      "block": "EVT",
      "side": "B",
      "dir": "in",
      "pos": 0,
      "text": [
        "SECI",
        "from u_dm_ctrl"
      ]
    },
    {
      "id": "AUTHI",
      "block": "GATE",
      "side": "R",
      "dir": "in",
      "pos": -15,
      "text": [
        "AUTHI",
        "i_auth_ok"
      ]
    },
    {
      "id": "o_sec_alarm",
      "block": "GATE",
      "side": "R",
      "dir": "out",
      "pos": 15,
      "text": [
        "o_sec_alarm"
      ]
    }
  ],
  "nets": [],
  "interfaces": [
    {
      "id": "ASYNC",
      "name": "Asynchronous inputs",
      "category": "sideband",
      "active": "SoC -> u_sync_*",
      "signals": "i_ctrl_debug_en, i_sts_hart_in_rst, i_sts_hart_unavailable, i_sts_ndmreset_pending, i_ctrl_ext_trigger; clock and reset of every block (tree not drawn): i_clk_dm, i_rst_n_dm"
    },
    {
      "id": "SY",
      "name": "Synchronized enable",
      "category": "internal control",
      "active": "u_sync_* -> Debug gate and checker",
      "signals": "debug_en_sync (1 or 4 bits)"
    },
    {
      "id": "SYT",
      "name": "Synchronized status and triggers",
      "category": "internal control",
      "active": "u_sync_* -> Trigger edge detect",
      "signals": "ext_trigger_sync, hart_in_rst_sync, hart_unavail_sync, ndmrst_pending_sync"
    },
    {
      "id": "SECO",
      "name": "Outputs to u_dm_ctrl",
      "category": "internal control",
      "active": "Debug gate and checker, trigger edge detect and u_sync_* -> u_dm_ctrl",
      "signals": "o_sec_gate, o_sec_auth_dec, o_sec_hart_in_rst, o_sec_hart_unavail, o_sec_ndmrst_pending, o_sec_ext_trigger"
    },
    {
      "id": "LOCK",
      "name": "Lock and scan inputs",
      "category": "internal register",
      "active": "u_csr and tester -> Debug gate and checker",
      "signals": "i_lock_set, i_dft_scan_mode"
    },
    {
      "id": "AUTHI",
      "name": "Authentication result",
      "category": "sideband",
      "active": "authentication engine -> Debug gate and checker",
      "signals": "i_auth_ok (LPARA_GATE_W bits, CLK-DM)"
    },
    {
      "id": "o_sec_alarm",
      "name": "Gate fault alarm",
      "category": "sideband",
      "active": "Debug gate and checker -> SoC security monitor",
      "signals": "o_sec_alarm (0 when PARA_GATE_HARDEN = 0)"
    },
    {
      "id": "GS",
      "name": "Gate and lock state",
      "category": "internal control",
      "active": "Debug gate and checker -> Status assembly",
      "signals": "gate, sw_lock, debug_en decoded, gate_alarm"
    },
    {
      "id": "STSO",
      "name": "CSR status fields",
      "category": "internal register",
      "active": "Status assembly -> u_csr",
      "signals": "o_sts_dbg_en, o_sts_sw_lock, o_sts_dm_active, o_sts_auth_ok, o_sts_any_halt, o_sts_sba_busy, o_sts_gate_alarm, o_auth_fail_cnt"
    },
    {
      "id": "i_auth_fail",
      "name": "Authentication failure",
      "category": "sideband",
      "active": "engine -> Failure counter",
      "signals": "i_auth_fail"
    },
    {
      "id": "CE",
      "name": "Failure event",
      "category": "internal control",
      "active": "Failure counter -> Event and interrupt logic",
      "signals": "auth_fail_evt"
    },
    {
      "id": "SECI",
      "name": "Status from u_dm_ctrl",
      "category": "internal control",
      "active": "u_dm_ctrl -> Event and interrupt logic",
      "signals": "i_sec_dmactive, i_sec_auth_ok, i_sec_any_halt, i_sec_sba_busy, i_sec_sberr_evt"
    },
    {
      "id": "IRQ",
      "name": "Events and interrupt",
      "category": "interrupt",
      "active": "Event and interrupt logic -> u_csr and interrupt controller",
      "signals": "o_irq_we_conn, o_irq_we_disc, o_irq_we_auerr, o_irq_we_sberr, o_irq_sts_conn, o_irq_sts_disc, o_irq_sts_auerr, o_irq_sts_sberr, i_irq_raw_conn, i_irq_raw_disc, i_irq_raw_auerr, i_irq_raw_sberr, i_irq_en_conn, i_irq_en_disc, i_irq_en_auerr, i_irq_en_sberr, i_irq_inj_conn, i_irq_inj_disc, i_irq_inj_auerr, i_irq_inj_sberr, o_int_rvdbg"
    }
  ],
  "legend_note": "The enclosing frame is m_rvdbg_sec. Dashed blocks are function blocks of its own RTL; solid blocks are child instances. Clock and reset trees are not drawn.",
  "library_sha256": "15DFB183E267D2A94F8CAB316E01EB3D2E9D2F9C006DC816790A394F4123506C"
}
```

*Figure 4-2. Block diagram of m_rvdbg_sec: dashed blocks are function blocks, solid blocks are child instances. Source: `figures/bd_sec/m_rvdbg_sec_block_diagram.drawio` (draw.io, VLSIT library, drawn by `vlsit_spec_diagram.py`).*

## 5. Interface

### 5.1 Port table

| Port | Direction | Width | Signal type | Clock domain | Reset value | Function | Connected to |
|---|---|---|---|---|---|---|---|
| `i_clk_dm` | input | 1 | clock | CLK-DM | N/A: a clock has no qualifier | DM clock: clock of the DM, both AXI4 ports, the APB port, the hart signals and the interrupt | TOP port of the same name |
| `i_rst_n_dm` | input | 1 | reset | CLK-DM | N/A: an input has no reset value | RST-DM from `u_rst_ctrl` | `u_rst_ctrl` |
| `i_ctrl_debug_en` | input | `LPARA_GATE_W` | level (static during a session) | Asynchronous | N/A: an input has no reset value | Debug permission from the life-cycle controller or one-time-programmable fuses; permits debug only with the value `LPARA_GATE_OPEN` (1, or 4'b1010 when `PARA_GATE_HARDEN` = 1) | TOP port of the same name |
| `i_auth_ok` | input | `LPARA_GATE_W` | level | CLK-DM | N/A: an input has no reset value | Authentication result of the engine; authenticated only with the value `LPARA_GATE_OPEN` | TOP port of the same name |
| `i_dft_scan_mode` | input | 1 | static | Asynchronous | N/A: an input has no reset value | Scan test mode: bypasses the reset synchronizers and forces the debug gate to 0 | TOP port of the same name |
| `i_sts_hart_in_rst` | input | `PARA_HART_NUM` | level | Asynchronous | N/A: an asynchronous level has no qualifier | 1 while the hart is held in reset (any cause); sets `havereset` and `unavail` | TOP port of the same name |
| `i_sts_hart_unavailable` | input | `PARA_HART_NUM` | level | Asynchronous | N/A: an asynchronous level has no qualifier | 1 while the hart is powered down or otherwise unavailable; tie to 0 if the SoC has no such state | TOP port of the same name |
| `i_sts_ndmreset_pending` | input | 1 | level | Asynchronous | N/A: an asynchronous level has no qualifier | 1 while the system reset requested by `o_ctrl_ndmreset` is still in progress; drives `dmstatus.ndmresetpending` | TOP port of the same name |
| `i_ctrl_ext_trigger` | input | `LPARA_EXT_TRIGGER_W` | level (the rising edge is the event) | Asynchronous | N/A: an asynchronous level has no qualifier | External trigger inputs (REF-001 §3.6), for example from another DM | TOP port of the same name |
| `i_auth_fail` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | TOP port `i_auth_fail`; counted and turned into the `auerr` event only when `PARA_AUTH_EN` = 1 | TOP port |
| `o_int_rvdbg` | output | 1 | level | CLK-DM | 0 | Debug event interrupt, active high, level | TOP port of the same name |
| `o_sec_gate` | output | 1 | level | CLK-DM | 0 | Debug gate; with `PARA_GATE_HARDEN` = 1, `reg_gate` AND NOT `reg_gate_n` AND NOT alarm (BUG-027) | `u_dm_ctrl` |
| `o_sec_auth_dec` | output | 1 | level | CLK-DM | N/A: combinational, no reset value | Decoded `i_auth_ok` (combinational) | `u_dm_ctrl` (`i_sec_auth_dec`) |
| `o_sec_alarm` | output | 1 | level | CLK-DM | 0 | Gate fault alarm `reg_gate_alarm`; 0 when `PARA_GATE_HARDEN` = 0 | TOP port of the same name |
| `o_sec_hart_in_rst` | output | `PARA_HART_NUM` | level | CLK-DM | 0 | Synchronized hart reset status | `u_dm_ctrl` |
| `o_sec_hart_unavail` | output | `PARA_HART_NUM` | level | CLK-DM | 0 | Synchronized hart unavailable status | `u_dm_ctrl` |
| `o_sec_ndmrst_pending` | output | 1 | level | CLK-DM | 0 | Synchronized `i_sts_ndmreset_pending` | `u_dm_ctrl` |
| `o_sec_ext_trigger` | output | `LPARA_EXT_TRIGGER_W` | pulse (1 cycle) | CLK-DM | 0 | Rising edges of the synchronized triggers | `u_dm_ctrl` |
| `i_sec_dmactive` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `dmactive` | `u_dm_ctrl` |
| `i_sec_auth_ok` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `authenticated` | `u_dm_ctrl` |
| `i_sec_any_halt` | input | 1 | level | CLK-DM | N/A: an input has no reset value | Any hart halted | `u_dm_ctrl` |
| `i_sec_sba_busy` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `sbbusy` | `u_dm_ctrl` |
| `i_sec_sberr_evt` | input | 1 | pulse (1 cycle) | CLK-DM | N/A: an input has no reset value | `sberror` event | `u_dm_ctrl` |
| `i_lock_set` | input | 1 | level (the `wo` flop of the CSR holds the last written value; any 1 sets the lock) | CLK-DM | N/A: an input has no reset value | `o_rvdbg_lock_lock_set` of the CSR | `u_csr` |
| `i_irq_raw_conn` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_raw_conn` | `u_csr` |
| `i_irq_raw_disc` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_raw_disc` | `u_csr` |
| `i_irq_raw_auerr` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_raw_auerr` | `u_csr` |
| `i_irq_raw_sberr` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_raw_sberr` | `u_csr` |
| `i_irq_en_conn` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_en_conn` | `u_csr` |
| `i_irq_en_disc` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_en_disc` | `u_csr` |
| `i_irq_en_auerr` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_en_auerr` | `u_csr` |
| `i_irq_en_sberr` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_en_sberr` | `u_csr` |
| `i_irq_inj_conn` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_inj_conn` | `u_csr` |
| `i_irq_inj_disc` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_inj_disc` | `u_csr` |
| `i_irq_inj_auerr` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_inj_auerr` | `u_csr` |
| `i_irq_inj_sberr` | input | 1 | level | CLK-DM | N/A: an input has no reset value | `o_rvdbg_irq_inj_sberr` | `u_csr` |
| `o_irq_we_conn` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | To `i_hw_we_rvdbg_irq_raw_conn` (write data tied 1) | `u_csr` |
| `o_irq_we_disc` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | To `i_hw_we_rvdbg_irq_raw_disc` (write data tied 1) | `u_csr` |
| `o_irq_we_auerr` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | To `i_hw_we_rvdbg_irq_raw_auerr` (write data tied 1) | `u_csr` |
| `o_irq_we_sberr` | output | 1 | pulse (1 cycle) | CLK-DM | 0 | To `i_hw_we_rvdbg_irq_raw_sberr` (write data tied 1) | `u_csr` |
| `o_irq_sts_conn` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_irq_sts_conn` | `u_csr` |
| `o_irq_sts_disc` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_irq_sts_disc` | `u_csr` |
| `o_irq_sts_auerr` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_irq_sts_auerr` | `u_csr` |
| `o_irq_sts_sberr` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_irq_sts_sberr` | `u_csr` |
| `o_sts_dbg_en` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_sts_dbg_en` | `u_csr` |
| `o_sts_sw_lock` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_sts_sw_lock` | `u_csr` |
| `o_sts_dm_active` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_sts_dm_active` | `u_csr` |
| `o_sts_auth_ok` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_sts_auth_ok` | `u_csr` |
| `o_sts_any_halt` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_sts_any_halt` | `u_csr` |
| `o_sts_sba_busy` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_sts_sba_busy` | `u_csr` |
| `o_sts_gate_alarm` | output | 1 | level | CLK-DM | 0 | To `i_rvdbg_sts_gate_alarm` (same value as `o_sec_alarm`) | `u_csr` |
| `o_auth_fail_cnt` | output | 16 | level | CLK-DM | 0 | To `i_rvdbg_auth_cnt_fail_cnt` | `u_csr` |

### 5.2 Interface groups and protocol

- **Asynchronous inputs** (`i_ctrl_debug_en`, `i_sts_*`, `i_ctrl_ext_trigger`): levels from other domains; each bit has its own synchronizer (CDC-003). The 4-bit enable code is compared after synchronization; a change between two closed codes can show the open code for one cycle, so the gate opens only after the open code in two consecutive cycles (BUG-028).
- **Authentication result** (`i_auth_ok`): CLK-DM level from the engine, decoded combinationally; the engine shall drive every bit from a CLK-DM flop (TOP CDC-003).
- **Alarm** (`o_sec_alarm`): registered level to the SoC security monitor.
- **CSR field ports** (`i_lock_set`, `i_irq_*`, `o_irq_*`, `o_sts_*`, `o_auth_fail_cnt`): generator field ports in CLK-DM (TOP 11.3).
- **To and from `u_dm_ctrl`** (`o_sec_*`, `i_sec_*`): CLK-DM levels and pulses.
- **Interrupt** (`o_int_rvdbg`): level, registered.

## 6. Parameters

| Parameter | Default | Legal values | Effect on ports, logic and latency |
|---|---|---|---|
| `PARA_HART_NUM` | 4 | 1 to 32 | Number of status synchronizers |
| `PARA_EXT_TRIGGER_NUM` | 2 | 0 to 16 | Number of trigger synchronizers |
| `PARA_AUTH_EN` | 0 | 0, 1 | Failure counter built; tied 0 otherwise |
| `PARA_GATE_HARDEN` | 0 | 0, 1 | 1: `LPARA_GATE_W` = 4, `LPARA_GATE_OPEN` = 4'b1010, 4-bit lock code, complementary gate registers and alarm; 0: 1-bit ports, alarm tied 0 (DEC-022) |

## 7. FSMs

None: the module has no state machine; the lock is a set-only latch (a 4-bit code with `PARA_GATE_HARDEN` = 1), the alarm is a set-only register, and the rest is edge detection and counting.

## 8. Waveforms

| WF ID | Function | Scenario | Signals | Figure |
|---|---|---|---|---|
| WF-022 | MFN-02, MFN-03 | Error for the debugger: lock while halted | Lock, gate | ![WF-022](../figures/wf_022_lock.svg) |
| WF-021 | MFN-04 | Success after a failure: authentication | `fail_cnt`, `auerr` | ![WF-021](../figures/wf_021_auth.svg) |
| WF-023 | MFN-05 | Success: event, interrupt, clear | `irq_raw`, `o_int_rvdbg` | ![WF-023](../figures/wf_023_apb_irq.svg) |
| WF-013 | MFN-05 | Error path: `sberr` event | `irq_raw.sberr` | ![WF-013](../figures/wf_013_sba_axi_err.svg) |
| MWF-05-01 | MFN-01 | Corner: trigger input synchronization and edge | `i_ctrl_ext_trigger`, `o_sec_ext_trigger` | ![MWF-05-01](figures/mwf_05_01_sync.svg) |
| MWF-05-02 | MFN-02, MFN-07 | Error: fault on the hardened gate (`PARA_GATE_HARDEN` = 1) | enable code, delayed enable sample, lock code, `reg_gate`, `reg_gate_n`, alarm, `o_sec_gate`, `o_sec_alarm` | ![MWF-05-02](figures/mwf_05_02_harden.svg) |

WF-xxx figures are the TOP waveforms of section 10.3; MWF figures are drawn for this module only.

**MWF-05-01 Corner: trigger input synchronization and edge**

![MWF-05-01](figures/mwf_05_01_sync.svg)

```wavedrom
{
 "signal": [
  {
   "name": "i_clk_dm",
   "wave": "p........"
  },
  {
   "name": "i_ctrl_ext_trigger[0]",
   "wave": "0.1.....0"
  },
  {
   "name": "sync stage 1",
   "wave": "0..1....."
  },
  {
   "name": "sync stage 2",
   "wave": "0...1...."
  },
  {
   "name": "edge flop",
   "wave": "0....1..."
  },
  {
   "name": "o_sec_ext_trigger[0]",
   "wave": "0...10..."
  }
 ],
 "head": {
  "text": "Trigger input: 2-flop synchronizer and rising-edge pulse"
 },
 "foot": {
  "text": "One CLK-DM pulse per rising edge; the input must stay high for 2 cycles or more (TOP 6.2)"
 },
 "config": {
  "hscale": 2
 }
}
```

Figure 8-1. Trigger input: 2-flop synchronizer and rising-edge pulse. Source: [WaveJSON](figures/mwf_05_01_sync.json).

**MWF-05-02 Error: fault on the hardened gate**

![MWF-05-02](figures/mwf_05_02_harden.svg)

```wavedrom
{
 "signal": [
  {"name": "i_clk_dm", "wave": "p.........."},
  {"name": "debug_en_sync[3:0]", "wave": "=.=........", "data": ["0101", "1010"]},
  {"name": "reg_debug_en_d[3:0]", "wave": "=..=.......", "data": ["0101", "1010"]},
  {"name": "lock code[3:0]", "wave": "=..........", "data": ["0101 unlocked"]},
  {"name": "reg_gate", "wave": "0...1...0.."},
  {"name": "reg_gate_n", "wave": "1...0.101.."},
  {"name": "reg_gate_alarm", "wave": "0......1..."},
  {"name": "o_sec_gate", "wave": "0...1.0...."},
  {"name": "o_sec_alarm", "wave": "0......1..."}
 ],
 "head": {"text": "Hardened gate (PARA_GATE_HARDEN = 1): open code, then a fault on reg_gate_n"},
 "foot": {"text": "4'b1010 opens the gate only after two samples (BUG-028); o_sec_gate needs a complementary pair and no alarm, so it closes in the cycle of the fault (BUG-027); the alarm is set one cycle later and stays until RST-DM"},
 "config": {"hscale": 2}
}
```

Figure 8-2. Hardened gate: open code, then a fault on reg_gate_n. Source: [WaveJSON](figures/mwf_05_02_harden.json).

## 9. Registers used

| Register.field | Access | Use in this module |
|---|---|---|
| `rvdbg_lock.lock_set` | wo | Sets the lock latch (DEC-008) |
| `rvdbg_irq_raw.*` | w1c | Loaded by `o_irq_we_*`; read to build the status |
| `rvdbg_irq_en.*` | rw | Masks |
| `rvdbg_irq_inj.*` | rw | Rising edge injects an event |
| `rvdbg_irq_sts.*` | ro | Driven by `o_irq_sts_*` |
| `rvdbg_sts.*` | ro | Driven by `o_sts_*`, including `gate_alarm` |
| `rvdbg_auth_cnt.fail_cnt` | ro | Driven by `o_auth_fail_cnt` |

## 10. PPA

| Clock domain | Target frequency | Depth target (TOP 13.1) | Deepest path of this module (estimate and method) | Decision |
|---|---|---|---|---|
| CLK-DM | 800 MHz | 20 FO4 | 16-bit saturating increment, about 10 FO4 | Within target |

Area and power estimate: About 70 flops in CFG-BASE (synchronizers 2 × 12, counter 16, edges and events); `PARA_GATE_HARDEN` = 1 adds about 20 flops (6 more synchronizer bits for the enable code, 3 lock-code bits, the second gate register and the alarm). The duplicated gate registers and comparators need `dont_touch` (TOP 14.3). Power: synchronizers toggle only on input changes.

## 11. Reset, errors and corner cases

RST-DM clears the lock (lock code 4'b0101 with `PARA_GATE_HARDEN` = 1), the alarm, the counter, the edge detectors and the interrupt register; synchronizers reset to 0 (`PARA_AFIFO_CELL_RST_VAL` = 0), so the gate is closed for 3 cycles after reset (2 synchronizer stages and `reg_gate`). In scan mode the gate is 0. A raw load and a software clear in the same cycle: the load wins (TOP 11.3).

## 12. Verification notes

| Item | Method | Check |
|---|---|---|
| MFN-01 | CDC analysis and simulation | CDC-003, TEST-018 |
| MFN-02, MFN-03 | Simulation and formal | TEST-022, TEST-035, SVA-008, SVA-011 |
| MFN-04, MFN-05 | Simulation | TEST-021, TEST-023 |
| MFN-06, MFN-07 | Simulation with fault forcing and formal | TEST-036, TEST-037, SVA-013 |

## 13. Open items

| ID | Item | Owner | Status |
|---|---|---|---|
| MOI-05-01 | Optional multi-bit encoding of the gate against fault injection (TOP TBD-004) | Product owner | Closed: `PARA_GATE_HARDEN` (TOP DEC-022, 2026-12-13) |
