#!/usr/bin/env python3
"""Set up and check the host tools of this IP (see tools/README.md).

usage: python tools/setup_env.py check     what is installed, with versions; exit code 1 when a tool is missing
       python tools/setup_env.py install   unpack tools/pkg/ into tools/host/ (Windows; no network needed)
       python tools/setup_env.py fetch     download the archives that are not in tools/pkg/
       python tools/setup_env.py verify    compare the archives in tools/pkg/ with the manifest

host_packages.json holds version, size, SHA-256, licence and source address of every archive. An archive
with another SHA-256 is never unpacked. Nothing outside tools/ is changed. Standard library only.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import rvdbg_tools as rt                           # noqa: E402

PKG, HOST = HERE / "pkg", HERE / "host"
IP = HERE.parent


def manifest():
    return json.loads((HERE / "host_packages.json").read_text(encoding="utf-8"))["packages"]


def state(p):
    f = PKG / p["file"]
    if not f.is_file():
        return "missing"
    h = hashlib.sha256()
    with f.open("rb") as s:
        while b := s.read(1 << 20):
            h.update(b)
    return "ok" if h.hexdigest() == p["sha256"] else "WRONG SHA-256"


def verify():
    bad = 0
    for p in manifest():
        s = state(p)
        bad += s != "ok"
        print(f"{s:14} {p['file']}")
    print("RESULT:", "PASS" if not bad else f"FAIL ({bad})")
    return bad


def fetch():
    curl = shutil.which("curl.exe" if os.name == "nt" else "curl")
    if not curl:
        raise SystemExit("curl not found")
    PKG.mkdir(exist_ok=True)
    for p in manifest():
        s = state(p)
        if s == "WRONG SHA-256":
            raise SystemExit(f"{p['file']}: {s}; look at the file and remove it before a new download")
        if s == "missing":
            part = PKG / (p["file"] + ".part")
            # mirror.msys2.org redirects to changing mirrors; repo.msys2.org is the server of MSYS2 itself.
            for url in (p["url"], p["url"].replace("//mirror.msys2.org/", "//repo.msys2.org/")):
                if subprocess.run([curl, "-sSfL", "--retry", "2", "-A", "curl", "-o", str(part), url]).returncode == 0:
                    break
            else:
                raise SystemExit(f"download failed: {p['url']}")
            part.replace(PKG / p["file"])
    return verify()


def untar():
    """A tar program that can read .tar.zst: the bsdtar of Windows 11 or the one of MSYS2."""
    for t in (Path(os.environ.get("SystemRoot", "C:/Windows")) / "System32/tar.exe", Path("C:/msys64/usr/bin/bsdtar.exe")):
        if t.is_file() and "zstd" in subprocess.run([str(t), "--version"], capture_output=True, text=True).stdout:
            return str(t)
    raise SystemExit("no tar program with zstd support (needs the tar.exe of Windows 11 or bsdtar of MSYS2)")


def install():
    if os.name != "nt":
        print("The archives are Windows programs. On Linux install the packages 'openocd' and 'gdb-multiarch'.")
        return 1
    if verify():
        raise SystemExit("run 'python tools/setup_env.py fetch' first")
    tar, new = untar(), HERE / "host.new"
    if new.exists():
        shutil.rmtree(new)
    new.mkdir()
    for p in manifest():                           # without the package data .PKGINFO, .MTREE, .BUILDINFO
        subprocess.run([tar, "-xf", str(PKG / p["file"]), "--exclude", ".*", "-C", str(new)], check=True)
    if HOST.exists():
        shutil.rmtree(HOST)
    new.replace(HOST)
    return check()


def first_line(cmd, env=None):
    try:
        r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
                           timeout=120, env=env)
    except (OSError, subprocess.TimeoutExpired) as e:
        return f"does not start: {e}", False
    line = next((x.strip() for x in r.stdout.splitlines() if x.strip()), "no output")
    return line, r.returncode == 0


def check():
    bad = 0
    print(f"{'python':10} {sys.version.split()[0]}  {sys.executable}")
    for name in rt.TOOLS:
        p = rt.find(name, required=False)
        if not p:
            text, ok = f"NOT FOUND (variable {rt.TOOLS[name][0]})", False
        else:
            env = rt.child_env(p)
            if name == "verilator":
                env["VERILATOR_ROOT"] = str(rt.verilator_root(p))
            text, ok = first_line([str(p), "--version"], env)
            text += f"  {p}"
        bad += not ok
        print(f"{name:10} {text}")
    common = IP.parent / "000_Common/rtl_cells"
    cpu = Path(os.environ.get("VLSIT_RV32_CPU", IP.parents[1] / "VLSIT_RISCV_CPU"))
    for name, p, need in (("000_Common", common, "all simulations"), ("RISC-V CPU", cpu / "rtl/rv32_profile", "system, OpenOCD and GDB tests")):
        ok = p.is_dir()
        bad += not ok
        print(f"{name:10} {'found' if ok else 'NOT FOUND'}  {p}  (needed for {need})")
    print("RESULT:", "PASS" if not bad else f"FAIL ({bad} missing)")
    return bad


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) == 2 else ""
    if cmd not in ("check", "install", "fetch", "verify"):
        sys.exit(__doc__)
    sys.exit(1 if globals()[cmd]() else 0)
