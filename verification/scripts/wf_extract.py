"""Cut the waveform windows of a simulation run into the evidence folder (R-033).

Usage:
  python wf_extract.py <run folder with sim.log and wave.vcd> [<more run folders>] --out <folder>

For every "WF-MARK <id> begin|end <ps>" pair in sim.log the script writes, with the stem of the
specification figure (section 10.3 of the TOP specification):
  <stem>.vcd   the window of the selected signals (header, values at the start, changes),
  <stem>.json  WaveJSON sampled once per clock cycle of the window,
  <stem>.svg   rendered with vlsit_waveform_svg.py of the vlsit-asic-ip-microspec skill.
Environment: VLSIT_WAVEDROM_TOOL and VLSIT_WAVE_SVG override the two helper script paths.
"""
import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve()
SPEC = HERE.parents[2] / "spec" / "VLSIT_RISCV_DEBUG_HDS" / "VLSIT_RISCV_DEBUG_HDS.md"
HOME = Path.home() / ".claude" / "skills"
WAVEDROM = Path(os.environ.get("VLSIT_WAVEDROM_TOOL", HOME / "vlsit-wavedrom-waveform" / "scripts"
                               / "vlsit_wavedrom_waveform.py"))
WAVESVG = Path(os.environ.get("VLSIT_WAVE_SVG", HOME / "vlsit-asic-ip-microspec" / "scripts"
                              / "vlsit_waveform_svg.py"))

T = "tb_rvdbg_top."
D = T + "dut."
TCK = 20300
DM = 1250
JTAG = [T + s for s in ("clk_tck", "tms", "tdi", "tdo", "tdo_oe")] + \
       [D + "u_dtm.reg_fsm_tap_current_state", D + "u_dtm.reg_ir", D + "u_dtm.reg_dmistat",
        D + "u_dtm.w_dmi_outstanding"]
DMI = [T + "clk_dm", D + "w_dmi_req_data_dm", D + "w_dmi_resp_req", D + "w_dmi_resp_data_dm",
       D + "u_dm_ctrl.reg_dmactive"]
HART = [T + "clk_dm", T + "dbg_req", D + "u_dm_ctrl.reg_haltreq", T + "d_arvalid", T + "d_araddr",
        T + "d_rvalid", T + "d_awvalid", T + "d_awaddr", T + "d_wdata", D + "u_dm_mem.o_mem_halted",
        D + "u_dm_mem.o_mem_going", D + "u_dm_mem.o_mem_resuming", D + "u_dm_mem.o_mem_hart_idx",
        D + "u_dm_ctrl.reg_flag_resume", D + "u_dm_ctrl.reg_halted", D + "u_dm_ctrl.reg_resumeack"]
CMD = [T + "clk_dm", D + "w_dmi_req_data_dm", D + "u_dm_ctrl.reg_fsm_cmd_current_state",
       D + "u_dm_ctrl.w_busy", D + "u_dm_ctrl.reg_cmderr", D + "u_dm_ctrl.reg_flag_go",
       D + "u_dm_ctrl.reg_to_cnt", T + "d_arvalid", T + "d_araddr", T + "d_awvalid", T + "d_awaddr",
       T + "d_wdata", D + "u_dm_mem.o_mem_going", D + "u_dm_mem.o_mem_halted",
       D + "u_dm_mem.o_mem_exception"]
SBA = [T + "clk_dm", D + "w_dmi_req_data_dm", T + "s_arvalid", T + "s_arready", T + "s_araddr",
       T + "s_arsize", T + "s_rvalid", T + "s_rdata", T + "s_rresp", T + "s_awvalid", T + "s_awaddr",
       T + "s_awsize", T + "s_wvalid", T + "s_wdata", T + "s_wstrb", T + "s_bvalid", T + "s_bresp",
       D + "u_dm_ctrl.w_sbbusy", D + "u_dm_ctrl.gen_sba.reg_sberror",
       D + "u_dm_ctrl.gen_sba.reg_sbbusyerror"]
RST = [T + "clk_dm", T + "ndmreset", T + "ndmrst_pend", T + "hart_rst_req", T + "sts_in_rst",
       T + "dbg_req", D + "u_dm_ctrl.reg_havereset", D + "u_dm_ctrl.reg_halted",
       D + "u_dm_mem.o_mem_halted"]
GRP = [T + "clk_dm", T + "dbg_req", T + "trig_in", T + "trig_out", D + "u_dm_ctrl.reg_halted",
       D + "u_dm_mem.o_mem_halted", D + "u_dm_mem.o_mem_hart_idx"]
MEM = [T + "clk_dm"] + [T + "d_" + s for s in (
    "arvalid", "arready", "araddr", "arlen", "arburst", "rvalid", "rready", "rdata", "rlast", "rresp",
    "awvalid", "awready", "awaddr", "wvalid", "wready", "wdata", "wstrb", "wlast", "bvalid", "bresp")] + \
      [D + "u_dm_mem.reg_fsm_mem_current_state"]
AUTH = [T + "clk_dm", D + "w_dmi_req_data_dm", T + "auth_wr_valid", T + "auth_wr_data",
        T + "auth_busy", T + "auth_fail", T + "auth_ok", T + "int_rvdbg"]
APB = [T + "clk_dm", T + "psel", T + "penable", T + "pwrite", T + "paddr", T + "pwdata", T + "pstrb",
       T + "prdata", T + "pready", T + "pslverr", T + "int_rvdbg", T + "debug_en",
       D + "u_sec.reg_sw_lock", D + "u_sec.reg_gate"]

SETS = {"WF-001": JTAG, "WF-004": JTAG, "WF-025": JTAG, "WF-002": DMI, "WF-003": DMI,
        "WF-005": HART, "WF-006": HART, "WF-026": HART, "WF-027": HART,
        "WF-007": CMD, "WF-008": CMD, "WF-009": CMD, "WF-010": CMD, "WF-015": CMD, "WF-029": CMD,
        "WF-030": CMD, "WF-031": CMD, "WF-011": SBA, "WF-012": SBA, "WF-013": SBA, "WF-014": SBA,
        "WF-028": SBA, "WF-016": RST, "WF-017": RST, "WF-018": GRP, "WF-019": MEM, "WF-020": MEM,
        "WF-021": AUTH, "WF-022": APB, "WF-023": APB, "WF-024": APB}


def spec_stems():
    """WF ID -> figure stem, from the waveform plan table of the specification."""
    stems = {}
    for line in SPEC.read_text(encoding="utf-8").splitlines():
        m = re.match(r"\|\s*(WF-\d{3})\s*\|.*\]\(figures/(wf_\d{3}_\w+)\.svg\)", line)
        if m:
            stems[m.group(1)] = m.group(2)
    return stems


def read_vcd(path, wanted):
    """Return the header lines of the wanted signals, their ids and the change list."""
    names, ids, stack, header = {}, {}, [], []
    lines = path.read_text(errors="replace").splitlines()
    i = 0
    for i, line in enumerate(lines):
        s = line.split()
        if not s:
            continue
        if s[0] == "$timescale":
            header.append(line)
        elif s[0] == "$scope":
            stack.append(s[2])
        elif s[0] == "$upscope":
            stack.pop()
        elif s[0] == "$var":
            full = ".".join(stack + [s[4]])
            if full in wanted and full not in names:
                names[full] = s
                ids.setdefault(s[3], full)
        elif s[0] == "$enddefinitions":
            break
    changes, t = [], 0
    keep = set(ids)
    for line in lines[i + 1:]:
        if not line:
            continue
        c = line[0]
        if c == "#":
            t = int(line[1:])
        elif c in "bBrR":
            val, ident = line.split()
            if ident in keep:
                changes.append((t, ident, line))
        elif c in "01xzXZ":
            if line[1:] in keep:
                changes.append((t, line[1:], line))
    return header, names, ids, changes


def spec_ports(stem):
    """DUT port names drawn in the specification figure of one waveform (i_* and o_*)."""
    f = SPEC.parent / "figures" / (stem + ".json")
    if not f.exists():
        return []
    ports = []
    for s in json.loads(f.read_text(encoding="utf-8")).get("signal", []):
        if isinstance(s, dict) and s.get("name"):
            n = re.sub(r"\[.*\]$", "", str(s["name"]).strip())
            if re.match(r"^[io]_\w+$", n) and n not in ports:
                ports.append(n)
    return ports


def cut(run, wf, start, end, stem, out, period, cfg):
    # The ports of the specification figure first (same names), then the internal signals of the set;
    # testbench nets are left out because they are the same wires as the ports.
    wanted = [D + p for p in spec_ports(stem)] + [s for s in SETS[wf] if s.startswith(D)]
    header, names, ids, changes = read_vcd(run / "wave.vcd", set(wanted))
    # VCD window: values at the start, then the changes inside the window.
    last = {}
    for t, ident, line in changes:
        if t <= start:
            last[ident] = line
    body = ["#%d" % start, "$dumpvars"] + list(last.values()) + ["$end"]
    cur = None
    for t, ident, line in changes:
        if start < t <= end:
            if t != cur:
                body.append("#%d" % t)
                cur = t
            body.append(line)
    hdr = ["$comment %s %s window %d-%d ps from %s $end" % (wf, cfg, start, end, run.name)]
    hdr += header or ["$timescale 1ps $end"]
    hdr.append("$scope module tb $end")
    for full in wanted:
        if full in names:
            s = names[full]
            short = full.replace(D, "").replace(T, "")
            hdr.append("$var %s %s %s %s $end" % (s[1], s[2], s[3], short))
    hdr += ["$upscope $end", "$enddefinitions $end"]
    (out / (stem + ".vcd")).write_text("\n".join(hdr + body) + "\n")
    # WaveJSON sampled mid-cycle; clocks drawn as clocks.
    js = out / (stem + ".json")
    r = subprocess.run([sys.executable, str(WAVEDROM), "vcd-to-wavejson", str(out / (stem + ".vcd")),
                        "--start", str(start + period // 2), "--end", str(end), "--period", str(period),
                        "--out", str(js), "--force"], capture_output=True, text=True)
    if r.returncode:
        return "WaveJSON failed: " + (r.stderr or r.stdout).strip()[-200:]
    w = json.loads(js.read_text())
    order = [n.replace(D, "").replace(T, "") for n in wanted]
    sig = {s.get("name"): s for s in w.get("signal", []) if isinstance(s, dict)}
    n = max((len(s.get("wave", "")) for s in sig.values()), default=0)
    new = []
    for name in order:
        s = sig.get(name) or sig.get(name.split(".")[-1])
        if s is None:
            continue
        s["name"] = name
        if re.match(r"^i_clk_", name):
            s["wave"] = "p" + "." * (n - 1)
            s.pop("data", None)
        new.append(s)
    w["signal"] = new
    w["head"] = {"text": "%s simulated (%s, %s)" % (wf, cfg, run.name)}
    w["foot"] = {"text": "Window %d-%d ps; one column per %s clock cycle." %
                         (start, end, "TCK" if period == TCK else "DM")}
    w["config"] = {"hscale": 1}
    js.write_text(json.dumps(w, indent=1))
    cell = 36 if n <= 60 else (16 if n <= 200 else 8)
    r = subprocess.run([sys.executable, str(WAVESVG), "render", str(js), "--out", str(out / (stem + ".svg")),
                        "--cell", str(cell), "--force"], capture_output=True, text=True)
    if r.returncode:
        return "SVG failed: " + (r.stderr or r.stdout).strip()[-200:]
    return "ok %d cycles" % n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("runs", nargs="+")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    stems = spec_stems()
    for run in map(Path, a.runs):
        log = (run / "sim.log").read_text(errors="replace")
        cfg = (re.search(r"CONFIG: (\S+)", log) or [None, "?"])[1]
        marks = {}
        for wf, kind, ps in re.findall(r"WF-MARK (WF-\d{3}) (begin|end) (\d+)", log):
            marks.setdefault(wf, {})[kind] = int(ps)
        for wf, m in sorted(marks.items()):
            if "begin" not in m or "end" not in m or wf not in stems:
                print("%s: incomplete window or no figure" % wf)
                continue
            period = TCK if SETS[wf] is JTAG else DM
            print("%s %s: %s" % (wf, stems[wf], cut(run, wf, m["begin"], m["end"], stems[wf], out, period, cfg)))


if __name__ == "__main__":
    main()
