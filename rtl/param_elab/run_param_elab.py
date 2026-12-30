#!/usr/bin/env python3
"""Elaborate m_rvdbg_top with legal and illegal parameter sets (REQ-PARAM-001, TEST-033).

usage: python rtl/param_elab/run_param_elab.py [--verilator <path>]

Legal sets must elaborate without an error; illegal sets must stop with the $fatal message of the
top. The sets of m_rvdbg_dm_top and m_rvdbg_dtm (DEC-040) are named dm_* and dtm_*. One log per set and param_elab_summary.md are written next to this script. Exit code 1 when a
set does not give the expected result. Icarus Verilog is not used: version 14 stops on
m_rvdbg_dm_ctrl.sv with an internal assertion (elab_lval.cc), a tool limit.
"""
import argparse
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
MSG = "illegal parameter configuration (REQ-PARAM-001)"
ON = {"PARA_ABS_MEM_EN": 1, "PARA_AUTH_EN": 1, "PARA_GATE_HARDEN": 1, "PARA_SBA_EN": 1,
      "PARA_DMEM_WR_SPLIT": 1, "PARA_DMEM_EVENT_DUAL": 1}
LEGAL = {
    "default": {},
    "all_off": {k: 0 for k in ON},
    "all_on": ON,
    **{f"flip_{k}": {k: 0 if k == "PARA_SBA_EN" else 1} for k in ON},
    "cfg_rv32": {"PARA_HART_NUM": 1, "PARA_XLEN": 32, "PARA_AXI_ADDR_W": 32, "PARA_AXI_DATA_W": 32},
    "cfg_max": {"PARA_HART_NUM": 32, "PARA_PROGBUF_SIZE": 16, "PARA_ABS_MEM_EN": 1, "PARA_AUTH_EN": 1,
                "PARA_GATE_HARDEN": 1, "PARA_HALT_GROUP_NUM": 31, "PARA_EXT_TRIGGER_NUM": 16},
    "cfg_min": {"PARA_HART_NUM": 1, "PARA_XLEN": 32, "PARA_PROGBUF_SIZE": 1, "PARA_SBA_EN": 0,
                "PARA_HALT_GROUP_NUM": 0, "PARA_EXT_TRIGGER_NUM": 0, "PARA_AXI_DATA_W": 32,
                "PARA_AXI_ADDR_W": 32},
    "hartid_base_max": {"PARA_HART_NUM": 32, "PARA_HARTID_BASE": 0xFFFE0},
    "dm_default": {}, "dm_all_on": ON,
    "dm_rv32_2h": {"PARA_HART_NUM": 2, "PARA_XLEN": 32, "PARA_AXI_ADDR_W": 32, "PARA_AXI_DATA_W": 32},
    "dtm_default": {}, "dtm_net": {"PARA_DMI_ABITS": 12, "PARA_DMI_ERR_EN": 1},
    "dtm_abits_32": {"PARA_DMI_ABITS": 32, "PARA_DMI_ERR_EN": 1},
}
ILLEGAL = {
    "bad_hart_num_0": {"PARA_HART_NUM": 0}, "bad_hart_num_33": {"PARA_HART_NUM": 33},
    "bad_xlen_48": {"PARA_XLEN": 48}, "bad_progbuf_0": {"PARA_PROGBUF_SIZE": 0},
    "bad_progbuf_17": {"PARA_PROGBUF_SIZE": 17}, "bad_abs_mem_2": {"PARA_ABS_MEM_EN": 2},
    "bad_sba_en_2": {"PARA_SBA_EN": 2}, "bad_axprot_8": {"PARA_SBA_AXPROT": 8},
    "bad_auth_2": {"PARA_AUTH_EN": 2}, "bad_harden_2": {"PARA_GATE_HARDEN": 2},
    "bad_group_32": {"PARA_HALT_GROUP_NUM": 32}, "bad_trigger_17": {"PARA_EXT_TRIGGER_NUM": 17},
    "bad_addr_w_31": {"PARA_AXI_ADDR_W": 31}, "bad_addr_w_65": {"PARA_AXI_ADDR_W": 65},
    "bad_data_w_128": {"PARA_AXI_DATA_W": 128}, "bad_dmem_id_0": {"PARA_DMEM_ID_W": 0},
    "bad_dmem_id_17": {"PARA_DMEM_ID_W": 17}, "bad_sba_id_0": {"PARA_SBA_ID_W": 0},
    "bad_sba_id_17": {"PARA_SBA_ID_W": 17}, "bad_split_2": {"PARA_DMEM_WR_SPLIT": 2},
    "bad_dual_2": {"PARA_DMEM_EVENT_DUAL": 2}, "bad_idcode_bit0": {"PARA_IDCODE": 2},
    "bad_trigger_no_group": {"PARA_HALT_GROUP_NUM": 0, "PARA_EXT_TRIGGER_NUM": 1},
    "bad_base_range": {"PARA_HART_NUM": 1, "PARA_HARTID_BASE": 0xFFFE1},
    "bad_base_wrap": {"PARA_HARTID_BASE": 0xFFFFFFFF},
    "bad_dm_hart_num_0": {"PARA_HART_NUM": 0}, "bad_dm_base_wrap": {"PARA_HARTID_BASE": 0xFFFFFFFF},
    "bad_dtm_abits_6": {"PARA_DMI_ABITS": 6}, "bad_dtm_abits_33": {"PARA_DMI_ABITS": 33},
    "bad_dtm_err_2": {"PARA_DMI_ERR_EN": 2},
}


def top_of(name):
    """Top module of a set: the part of its name after an optional bad_ (default m_rvdbg_top)."""
    return {"dm": "m_rvdbg_dm_top", "dtm": "m_rvdbg_dtm"}.get(name.removeprefix("bad_").split("_")[0], "m_rvdbg_top")


def run(cmd):
    r = subprocess.run(cmd, cwd=HERE.parent, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, errors="replace")
    return f"command (in rtl/): {' '.join([Path(cmd[0]).stem, *cmd[1:]])}\n{r.stdout}exit code {r.returncode}\n", r


def verilator(tool, par, top):
    text, r = run([tool, "--lint-only", "-Wno-lint", "-Wno-style", "--top-module", top,
                   *[f"-G{k}={v}" for k, v in par.items()], "-F", "filelist.f",
                   *(["-F", "filelist_dm.f"] if top == "m_rvdbg_dm_top" else [])])
    return text, r.returncode == 0 and "%Error" not in r.stdout, MSG in r.stdout


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--verilator", help="default: the program found by tools/rvdbg_tools.py")
    a = ap.parse_args()
    if not a.verilator:
        sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
        import rvdbg_tools
        a.verilator = str(rvdbg_tools.find("verilator"))
        os.environ.update(rvdbg_tools.child_env(a.verilator), VERILATOR_ROOT=str(rvdbg_tools.verilator_root(a.verilator)))
    tools = [("Verilator", verilator, a.verilator)]

    def one(item):
        name, par = item
        legal, text, ok = name in LEGAL, "", []
        for label, fn, tool in tools:
            t, clean, fatal = fn(tool, par, top_of(name))
            text += f"== {label}, expected: {'elaborates' if legal else 'stops with $fatal'}\n{t}"
            ok.append((clean and not fatal) if legal else (fatal and not clean))
        (HERE / f"{name}.log").write_text(text, encoding="utf-8")
        return name, par, legal, ok

    with ThreadPoolExecutor(min(4, os.cpu_count() or 1)) as p:
        res = list(p.map(one, {**LEGAL, **ILLEGAL}.items()))
    head = " | ".join(t[0] for t in tools)
    out = ["# Parameter elaboration of m_rvdbg_top (REQ-PARAM-001, TEST-033)", "",
           "Written by `rtl/param_elab/run_param_elab.py`. Sets named dm_* and bad_dm_*: top `m_rvdbg_dm_top`; "
           "dtm_* and bad_dtm_*: top `m_rvdbg_dtm` (DEC-040).", "",
           f"| Set | Parameters | Expected | {head} |", "|---|---|---|" + "---|" * len(tools)]
    for name, par, legal, ok in res:
        out.append(f"| {name} | {', '.join(f'`{k}` {v}' for k, v in par.items()) or 'defaults'} | "
                   f"{'elaborates' if legal else 'stops with `$fatal`'} | "
                   + " | ".join("pass" if x else "FAIL" for x in ok) + " |")
    (HERE / "param_elab_summary.md").write_text("\n".join(out) + "\n", encoding="utf-8")
    bad = [r[0] for r in res if not all(r[3])]
    print(f"{len(res) - len(bad)} of {len(res)} sets as expected", *bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
