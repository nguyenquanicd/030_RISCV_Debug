"""Location of the host tools for all scripts of this IP. No path of one computer is written here.

Order of the search for each tool:
  1. its environment variable (table TOOLS below), a program or a folder that holds it
  2. tools/host/ucrt64/bin, filled by setup_env.py install (OpenOCD and GDB)
  3. the folders below VLSIT_TOOLS, C:/Tools and C:/ : oss-cad-suite, msys64/ucrt64, ucrt64
  4. PATH
"""
import os
import re
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOST = HERE / "host" / "ucrt64"
EXE = ".exe" if os.name == "nt" else ""
# name: (environment variable, program names)
TOOLS = {
    "verilator": ("VLSIT_VERILATOR", ("verilator_bin",)),
    "gxx": ("VLSIT_GXX", ("g++",)),
    "openocd": ("VLSIT_OPENOCD", ("openocd",)),
    "gdb": ("VLSIT_GDB", ("gdb-multiarch", "riscv32-unknown-elf-gdb", "riscv64-unknown-elf-gdb",
                          "riscv-none-elf-gdb")),
}


def _roots():
    roots = [HOST]
    base = [os.environ[v] for v in ("VLSIT_VERILATOR_TOOL", "VLSIT_TOOLS") if os.environ.get(v)]
    for b in base + (["C:/Tools", "C:/"] if os.name == "nt" else []):
        roots += [Path(b), Path(b) / "oss-cad-suite", Path(b) / "msys64/ucrt64", Path(b) / "ucrt64"]
    return roots


def find(name, required=True):
    """Path of the program, or None (SystemExit when required)."""
    var, progs = TOOLS[name]
    given = os.environ.get(var)
    if given:
        for p in [Path(given)] + [Path(given) / f"{x}{EXE}" for x in progs]:
            if p.is_file():
                return p
        hit = shutil.which(given)
        if hit:
            return Path(hit)
        raise SystemExit(f"{var} = {given}: no such program")
    for r in _roots():
        for x in progs:
            if (r / "bin" / f"{x}{EXE}").is_file():
                return r / "bin" / f"{x}{EXE}"
    for x in progs:
        hit = shutil.which(x)
        if hit:
            return Path(hit)
    if required:
        raise SystemExit(f"{name} not found: run 'python tools/setup_env.py check' or set {var}")
    return None


def verilator_root(verilator=None):
    """Folder with include/verilated.cpp that belongs to the program."""
    v = Path(verilator or find("verilator")).resolve()
    env = os.environ.get("VERILATOR_ROOT")
    for d in ([Path(env)] if env else []) + [v.parents[1] / "share/verilator", v.parents[1]]:
        if (d / "include/verilated.cpp").is_file():
            return d
    raise SystemExit(f"include/verilated.cpp not found for {v}: set VERILATOR_ROOT")


def child_env(*programs):
    """Environment for a child process: the folders of the programs come first in PATH. OSS CAD Suite keeps
    its libraries in lib."""
    e = dict(os.environ)
    e["PATH"] = os.pathsep.join([str(d) for p in programs for d in (Path(p).parent, Path(p).parents[1] / "lib")] + [e.get("PATH", "")])
    return e


def relative_paths(log):
    """Write the paths below the IP folder relative to it, so that a log does not depend on the machine."""
    root = Path(__file__).resolve().parents[1]
    data = Path(log).read_bytes()
    for r in (root.as_posix(), str(root)):
        data = re.sub(re.escape(r.encode()) + rb"[\\/]([^\s:]*)", lambda m: m[1].replace(b"\\", b"/"), data)
    Path(log).write_bytes(data)
