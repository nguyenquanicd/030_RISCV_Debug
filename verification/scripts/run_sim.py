"""Build and run the 030 RISC-V debug testbench with Verilator (Windows MSYS2 UCRT64 or Linux).

Usage:
  python run_sim.py build <config> [--branch syn|meta]
  python run_sim.py run   <config> <TEST|ALL> [--branch syn|meta] [--seed N] [--wave] [--fault N]
  python run_sim.py regress [--configs base,alt,rv32,min] [--meta base,alt] [--seeds 1,2,3] [--jobs 4]
  python run_sim.py faults [1,2,...] [--jobs 4]   (negative runs, R-096: each must be DETECTED)
  python run_sim.py ratios [--configs base] [--jobs 4]  (TEST-002: TC14 and TC15 at clock ratios 1, 2, 4, 8, 16)
  python run_sim.py dtm     (unit test of m_rvdbg_dtm with a failing DMI response, DEC-040)

Configurations (section 8 of the TOP specification plus the DEC-025/026 options):
  base  defaults (CFG-BASE)
  alt   ABS_MEM, AUTH, GATE_HARDEN, WR_SPLIT, EVENT_DUAL, PROGBUF 4
  rv32  CFG-RV32 (1 hart, XLEN 32, AXI 32/32, no external triggers)
  min   CFG-MIN (SBA, groups and triggers off)
  dmi   defaults, DUT = m_rvdbg_dtm and m_rvdbg_dm_top connected by the DMI port (DEC-040)
Branches: syn = -DVLSIT_SYNTHESIS with the library cell models (SIM-BRANCH: synthesis);
          meta = simulation models with the metastability window (+AFIFO_MSYNC_EN=1).
Build trees go to verification/build/<config>_<branch>; logs to verification/sim/.
Tools: found by tools/rvdbg_tools.py; "python tools/setup_env.py check" shows which ones are used.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

VER = Path(__file__).resolve().parents[1]
IP = VER.parent
RTL = IP / "rtl"
TB = VER / "tb"
CELLS = IP.parent / "000_Common" / "rtl_cells"
sys.path.insert(0, str(IP / "tools"))
import rvdbg_tools                                 # noqa: E402

EXE = rvdbg_tools.EXE
VERILATOR, GXX = rvdbg_tools.find("verilator"), rvdbg_tools.find("gxx")
VROOT = rvdbg_tools.verilator_root(VERILATOR)
INC = VROOT / "include"

CONFIGS = {
    "base": [],
    "alt": ["CFG_ABS_MEM=1", "CFG_AUTH_EN=1", "CFG_GATE_HARDEN=1", "CFG_WR_SPLIT=1",
            "CFG_EVENT_DUAL=1", "CFG_PROGBUF=4", 'CFG_NAME="CFG-ALT"'],
    "rv32": ["CFG_HART_NUM=1", "CFG_XLEN=32", "CFG_AXI_ADDR_W=32", "CFG_AXI_DATA_W=32", "CFG_ABS_MEM=1",
             "CFG_EXT_TRIG=0",
             'CFG_NAME="CFG-RV32"'],
    "min": ["CFG_HART_NUM=1", "CFG_XLEN=32", "CFG_PROGBUF=1", "CFG_SBA_EN=0", "CFG_HALT_GROUP=0",
            "CFG_EXT_TRIG=0", "CFG_AXI_ADDR_W=32", "CFG_AXI_DATA_W=32", 'CFG_NAME="CFG-MIN"'],
}
# Configurations with the asynchronous wrapper (HDS 6.6): the same parameters, the bus models on
# CLK-NOC. They also run TC31. +NOCPS=<ps> sets the CLK-NOC half period.
CONFIGS.update({c + "_async": d + ["CFG_ASYNC=1"] for c, d in list(CONFIGS.items())})
CONFIGS["dmi"] = ['CFG_NAME="CFG-DMI"']
TESTS = ["TC%02d" % i for i in range(1, 31)] + ["TC32"]


def tests_of(cfg):
    return TESTS + (["TC31"] if cfg.endswith("_async") else [])


def env():
    e = rvdbg_tools.child_env(GXX, VERILATOR)
    e["VERILATOR_ROOT"] = str(VROOT).replace("\\", "/")
    return e


def sh(args, cwd, log):
    with open(log, "ab") as f:
        r = subprocess.run([str(a).replace("\\", "/") for a in args], cwd=cwd, env=env(),
                           stdout=f, stderr=subprocess.STDOUT)
    return r.returncode


def rtl_files(branch, wrapper=False):
    files = []
    for flist in ["filelist.f"] + (["filelist_async.f"] if wrapper else []):
        for line in (RTL / flist).read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("//"):
                files.append((RTL / line).resolve())
    if branch == "syn":
        have = {f.name for f in files}
        files = [c for c in sorted(CELLS.glob("VLSIT_CELL_*.sv")) if c.name not in have] + files
    return files


def tb_files(cfg, out):
    """Testbench folder and extra files. "dmi": a copy in the build folder that uses the DUT with the
    DMI port; everything below the DM is one hierarchy level deeper there."""
    if cfg != "dmi":
        return TB, []
    d = out / "tb"
    d.mkdir()
    for f in ("tb_rvdbg_top.sv", "tb_rvdbg_tests.svh"):
        t = (TB / f).read_text(encoding="utf-8")
        t = re.sub(r"\bdut\.(u_dm_ctrl|u_dm_mem|u_sec|u_csr|gen_sba|w_rst_n_dm\b|w_dmi_req_data_dm|w_dmi_resp_req|"
                   r"w_dmi_resp_data_dm)", r"dut.u_dm.\1", t)
        t = re.sub(r"\bm_rvdbg_top #\(", "tb_rvdbg_dmi_dut #(", t)
        (d / f).write_text(t, encoding="utf-8")
    return d, [RTL / "m_rvdbg_dm_top.sv", TB / "tb_rvdbg_dmi_dut.sv"]


def bdir(cfg, branch, coverage=False, fault=0):
    return VER / "build" / ("%s_%s%s%s" % (cfg, branch, "_cov" if coverage else "", "_f%d" % fault if fault else ""))


def build(cfg, branch, coverage=False, fault=0):
    out = bdir(cfg, branch, coverage, fault)
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    log = out / "build.log"
    top, extra = tb_files(cfg, out)
    defs = ["-D" + d for d in CONFIGS[cfg]] + (["-DVLSIT_SYNTHESIS"] if branch == "syn" else []) + (["-DTB_FAULT=%d" % fault] if fault else [])
    # -fno-gate: the V3Gate pass takes most of the Verilator time on this testbench (BUG-011).
    args = [VERILATOR, "--cc", "--main", "--timing", "--trace", "-fno-gate",
            "-Wno-fatal", "-Wno-lint", "-Wno-style", "-Wno-TIMESCALEMOD", "-Wno-MULTIDRIVEN",
            "--top-module", "tb_rvdbg_top", "-I" + str(top), "-I" + str(TB), *defs,
            *(["--coverage-line"] if coverage else []),
            *rtl_files(branch, cfg.endswith("_async")), *extra, TB / "tb_rvdbg_hart.sv", TB / "tb_rvdbg_dmem_mgr.sv",
            TB / "tb_rvdbg_checkers.sv", top / "tb_rvdbg_top.sv", "--Mdir", out]
    if sh(args, out, log):
        print("BUILD-FAIL %s (verilator), see %s" % (out.name, log))
        return None
    srcs = sorted(out.glob("Vtb*.cpp")) + [INC / n for n in (
        "verilated.cpp", "verilated_threads.cpp", "verilated_timing.cpp", "verilated_vcd_c.cpp")]
    srcs += [p for p in [INC / "verilated_rtmd.cpp"] if p.exists()]  # trace run time of Verilator 5.055 and later
    if coverage:
        srcs.append(INC / "verilated_cov.cpp")
    exe = out / ("sim" + EXE)
    gpp = [GXX, "-std=c++20", "-O1", "-DVL_TIME_CONTEXT", "-DVM_TIMING=1", "-DVM_TRACE=1",
           "-DVM_TRACE_VCD=1", *(["-DVM_COVERAGE=1"] if coverage else []),
           "-I" + str(INC), "-I" + str(INC / "vltstd"), "-I" + str(out), *srcs, "-o", exe]
    if sh(gpp, out, log):
        print("BUILD-FAIL %s (g++), see %s" % (out.name, log))
        return None
    print("BUILD-OK %s" % out.name)
    return exe


def unit_dtm():
    """Build and run tb_rvdbg_dtm_err; the log goes to verification/sim/unit_dtm/sim.log."""
    out, d = VER / "build" / "unit_dtm", VER / "sim" / "unit_dtm"
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    d.mkdir(parents=True, exist_ok=True)
    log = out / "build.log"
    args = [VERILATOR, "--cc", "--main", "--timing", "-Wno-fatal", "-Wno-lint", "-Wno-style",
            "--top-module", "tb_rvdbg_dtm_err", "--prefix", "Vtb", IP.parent / "000_Common/rtl_lib/m_vlsit_tie.sv",
            RTL / "m_rvdbg_dtm.sv", TB / "tb_rvdbg_dtm_err.sv", "--Mdir", out]
    exe = out / ("sim" + EXE)
    if sh(args, out, log) or sh([GXX, "-std=c++20", "-O1", "-DVL_TIME_CONTEXT", "-DVM_TIMING=1",
                                 "-I" + str(INC), "-I" + str(INC / "vltstd"), "-I" + str(out), *sorted(out.glob("Vtb*.cpp")),
                                 *[INC / n for n in ("verilated.cpp", "verilated_threads.cpp", "verilated_timing.cpp")],
                                 "-o", exe], out, log):
        print("BUILD-FAIL unit_dtm, see %s" % log)
        return False
    (d / "sim.log").write_bytes(b"")
    rc = sh([exe], d, d / "sim.log")
    rvdbg_tools.relative_paths(d / "sim.log")
    text = (d / "sim.log").read_text(errors="replace")
    print("\n".join(x for x in text.splitlines() if "CHECK-FAIL" in x or "checks" in x or "RESULT" in x))
    return rc == 0 and "RESULT: PASS" in text


def run(cfg, test, branch="syn", seed=1, wave=False, fault=0, tag=None, coverage=False, extra=None):
    exe = bdir(cfg, branch, coverage, fault) / ("sim" + EXE)
    tag = tag or "%s_%s_%s_s%d%s%s" % (cfg, branch, test, seed, "_f%d" % fault if fault else "", "_cov" if coverage else "")
    d = VER / "sim" / tag
    d.mkdir(parents=True, exist_ok=True)
    log = d / "sim.log"
    log.write_bytes(b"")
    args = [exe, "+TEST=" + test, "+SEED=%d" % seed]
    if wave:
        args.append("+wave")
    if branch == "meta":
        args += ["+AFIFO_MSYNC_EN=1", "+AFIFO_MSYNC_SEED=%d" % seed, "+AFIFO_MSYNC_WIN_PCT=50"]
    args += extra or []
    rc = sh(args, d, log)
    rvdbg_tools.relative_paths(log)
    text = log.read_text(errors="replace")
    ok = rc == 0 and "RESULT: PASS" in text
    return ok, d


FAULT_TEST = {n: ("TC%02d" % n, "alt" if n in (12, 13) else "base") for n in range(1, 16)}


def fault_one(n):
    test, cfg = FAULT_TEST[n]
    if not build(cfg, "syn", fault=n):
        return n, test, "BUILD-FAIL"
    ok, d = run(cfg, test, "syn", 1, fault=n)
    shutil.rmtree(bdir(cfg, "syn", fault=n), ignore_errors=True)
    # The negative run must fail: the fault has to be detected by a check or an assertion.
    return n, test, "DETECTED" if not ok else "MISSED"


def regress(configs, seeds, jobs, meta_cfgs):
    jobs_list = [(c, "syn", t, 1) for c in configs for t in tests_of(c)]
    jobs_list += [(c, "meta", t, s) for c in meta_cfgs for s in seeds for t in tests_of(c)]
    res = []
    with ThreadPoolExecutor(max_workers=jobs) as ex:
        futs = [ex.submit(run, c, t, b, s) for c, b, t, s in jobs_list]
        for (c, b, t, s), f in zip(jobs_list, futs):
            ok, d = f.result()
            res.append((c, b, t, s, ok, d))
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd")
    ap.add_argument("args", nargs="*")
    ap.add_argument("--branch", default="syn")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--wave", action="store_true")
    ap.add_argument("--fault", type=int, default=0)
    ap.add_argument("--coverage", action="store_true")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--configs", default="base,alt,rv32,min")
    ap.add_argument("--seeds", default="1,2,3")
    ap.add_argument("--meta", default="base,alt")
    a = ap.parse_args()
    if a.cmd == "build":
        sys.exit(0 if build(a.args[0], a.branch, a.coverage, a.fault) else 1)
    if a.cmd == "dtm":
        sys.exit(0 if unit_dtm() else 1)
    if a.cmd == "run":
        ok, d = run(a.args[0], a.args[1], a.branch, a.seed, a.wave, a.fault, coverage=a.coverage)
        print("%s %s" % ("PASS" if ok else "FAIL", d))
        sys.exit(0 if ok else 1)
    if a.cmd == "faults":
        ids = [int(x) for x in a.args[0].split(",")] if a.args else list(range(1, 16))
        with ThreadPoolExecutor(max_workers=a.jobs) as ex:
            out = list(ex.map(fault_one, ids))
        lines = ["| Fault | Testcase | Result |", "|---|---|---|"]
        lines += ["| %d | %s | %s |" % r for r in out]
        (VER / "sim" / "faults_summary.md").write_text("\n".join(lines) + "\n")
        print("\n".join(lines))
        sys.exit(0 if all(r[2] == "DETECTED" for r in out) else 1)
    if a.cmd == "ratios":
        jobs_list = [(c, t, r) for c in a.configs.split(",") for t in ("TC14", "TC15") for r in (1, 2, 4, 8, 16)]
        def one(j):
            c, t, r = j
            ok, d = run(c, t, "syn", 1, tag="%s_syn_%s_r%d" % (c, t, r), extra=["+DMRATIO=%d" % r])
            return c, t, r, ok, d
        with ThreadPoolExecutor(max_workers=a.jobs) as ex:
            res = list(ex.map(one, jobs_list))
        for c, t, r, ok, d in res:
            print("%s %s ratio %d: %s sim/%s/sim.log" % (c, t, r, "PASS" if ok else "FAIL", d.name))
        print("PASS %d / %d" % (sum(r[3] for r in res), len(res)))
        sys.exit(0 if all(r[3] for r in res) else 1)
    if a.cmd == "regress":
        res = regress(a.configs.split(","), [int(s) for s in a.seeds.split(",")], a.jobs,
                      [c for c in a.meta.split(",") if c])
        lines = ["| Config | Branch | Test | Seed | Result | Log |", "|---|---|---|---|---|---|"]
        for c, b, t, s, ok, d in res:
            lines.append("| %s | %s | %s | %d | %s | sim/%s/sim.log |" % (c, b, t, s, "PASS" if ok else "FAIL", d.name))
        (VER / "sim" / "regression_summary.md").write_text("\n".join(lines) + "\n")
        print("\n".join(lines))
        print("PASS %d / %d" % (sum(r[4] for r in res), len(res)))
        sys.exit(0 if all(r[4] for r in res) else 1)
    sys.exit("unknown command")


if __name__ == "__main__":
    main()
