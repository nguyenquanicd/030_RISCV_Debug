# Host tools and environment set-up

Everything that the simulations and the debugger tests of 030_RISCV_Debug need, and how to get it on a new computer. No script of this IP contains the path of one computer.

## Set-up on Windows

```powershell
python tools/setup_env.py install
python tools/setup_env.py check
```

`install` compares every archive in `tools/pkg/` with its SHA-256 in `host_packages.json` and unpacks OpenOCD and GDB into `tools/host/` (not in Git). No network and no administrator rights are needed. `check` prints the version and location of every tool and ends with code 1 when one is missing.

| Tool | Tested version | In this repository | Needed for |
|---|---|---|---|
| Python | 3.11 | No | All scripts (standard library only) |
| Verilator | 5.055 devel (OSS CAD Suite) | No | All simulations and lint |
| g++ (UCRT64) | 16.2.0 (MSYS2 `mingw-w64-ucrt-x86_64-gcc`) | No | All simulations |
| OpenOCD | 0.12.0 (MSYS2 0.12.0-4) | Yes, `tools/pkg/` | OCD and GDB tests |
| GDB with all targets | 18.1 (MSYS2 `gdb-multiarch` 18.1-5) | Yes, `tools/pkg/` | GDB tests |
| `000_Common` | Folder next to `030_RISCV_Debug` | No, a sibling IP | All simulations: synchronizer and reset cells |
| VLSIT_RISCV_CPU | Next to `VLSIT_OPEN_IP_CORE` | No, a separate repository | System, OCD and GDB tests |

## Search order

1. The environment variable of the tool: `VLSIT_VERILATOR`, `VLSIT_GXX`, `VLSIT_OPENOCD`, `VLSIT_GDB` (a program or its folder).
2. `tools/host/ucrt64/bin`.
3. `oss-cad-suite`, `msys64/ucrt64` and `ucrt64` below `VLSIT_TOOLS`, `C:/Tools` and `C:/`.
4. `PATH`.

`VLSIT_RV32_CPU` gives another location of the CPU repository. `VLSIT_SYS_BUILD` and `VLSIT_SYS_RUNS` give another folder for the system model and its results.

## Linux

The archives are Windows programs. Install `verilator`, `g++`, `openocd` (0.12.0) and `gdb-multiarch` with the package manager of the distribution, then run `python3 tools/setup_env.py check`. The tests have been run on Windows only.

## Run the tests

```powershell
python verification/scripts/run_sim.py regress --configs base,alt,rv32,min,dmi --meta base,alt,dmi --seeds 1,2,3
python verification/system/scripts/sys_run.py build
python verification/system/scripts/sys_run.py run ALL
python verification/system/scripts/ocd_run.py run ALL
python verification/system/scripts/gdb_run.py run ALL
```

## Files

| File | Content |
|---|---|
| `setup_env.py` | `check`, `install`, `fetch` (download the archives that are missing), `verify` (SHA-256 only) |
| `rvdbg_tools.py` | Tool search, used by all run scripts |
| `host_packages.json` | Name, version, size, SHA-256, licence, address and source address of every archive |
| `pkg/` | 34 unmodified MSYS2 packages, 67.4 MB |

## Licences

The archives are unmodified MSYS2 binary packages. OpenOCD (GPL-2.0-or-later) and GDB (GPL-3.0-or-later) run as separate programs; no part of them is copied into the RTL or the testbench. Most packages contain their licence text (`ucrt64/share/licenses`); for the others, such as GDB, GMP and MPFR, it is in the source package. The field `license` of `host_packages.json` names the licence of each package. Whoever passes the archives on must also offer the corresponding source: its address is in the field `source` of each entry in `host_packages.json`.
