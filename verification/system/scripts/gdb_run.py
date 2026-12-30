"""GDB and OpenOCD against the system model (TEST-034 stage 2, dv_spec.md Appendix G).

GDB (real program) -> OpenOCD (real program) -> TCP -> JTAG pins of the simulated debug module -> two CVA6 harts.
Usage (build first with sys_run.py build; get the programs with tools/setup_env.py install):
  python gdb_run.py run [GDB01 ... | ALL] [--jobs N] [--tag TEXT]
  python gdb_run.py faults         # negative runs: GDB02 with +FAULT=1 and 2, each must fail
Outputs in runs/<test>/: gdb.log, openocd.log, sim.log, ocd_trace.txt, listing.txt, program.elf. A test passes when GDB and
OpenOCD end with code 0, gdb.log has "GDB_RESULT PASS", openocd.log has no "Error:" line, no assertion failed and
the simulation ends with "RESULT: PASS". GDB03 and GDB04 need hardware triggers: SKIP when Sdtrig = 0.
"""
import argparse
import concurrent.futures
import os
from pathlib import Path
import socket
import struct
import subprocess
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import ocd_run as oc                               # noqa: E402
import sys_run as sr                               # noqa: E402

TESTS = [f'GDB{i:02d}' for i in range(1, 6)]
GDB_DIR = sr.SYS / 'gdb'


def write_elf(run_dir):
    """program.elf: the program image with its symbols, as a compiler would deliver it. Without symbols GDB
    searches the start of a function from address 0."""
    text = b''.join(int(w, 16).to_bytes(8, 'little') for w in (run_dir / 'program.hex').read_text().split())
    base = sr.BASE
    names, syms = b'\0', [struct.pack('<IIIBBH', 0, 0, 0, 0, 0, 0)]
    funcs = [('_start', base)] + [(n, int(v, 16)) for _, n, v in
                                  (l.split() for l in (run_dir / 'sym.txt').read_text().splitlines())]
    for name, val in funcs:
        if base <= val < base + len(text):         # global function symbols of .text
            syms.append(struct.pack('<IIIBBH', len(names), val, 0, 0x12, 0, 1))
            names += name.encode() + b'\0'
    shn = b'\0.text\0.symtab\0.strtab\0.shstrtab\0'
    parts = [text, b''.join(syms), names, shn]
    off, pos = [], 0x1000
    for x in parts:
        off.append(pos)
        pos = (pos + len(x) + 15) & ~15
    rows = [(0,) * 10,
            (shn.index(b'.text'), 1, 6, base, off[0], len(text), 0, 0, 4, 0),
            (shn.index(b'.symtab'), 2, 0, 0, off[1], len(parts[1]), 3, 1, 4, 16),
            (shn.index(b'.strtab'), 3, 0, 0, off[2], len(names), 0, 0, 1, 0),
            (shn.index(b'.shstrtab'), 3, 0, 0, off[3], len(shn), 0, 0, 1, 0)]
    head = b'\x7fELF\x01\x01\x01' + bytes(9) + struct.pack('<HHIIIIIHHHHHH', 2, 243, 1, base, 52, pos, 0,
                                                            52, 32, 1, 40, len(rows), 4)
    head += struct.pack('<8I', 1, off[0], base, base, len(text), len(text), 5, 0x1000)
    out = bytearray(pos)
    out[:len(head)] = head
    for o, x in zip(off, parts):
        out[o:o + len(x)] = x
    (run_dir / 'program.elf').write_bytes(bytes(out) + b''.join(struct.pack('<10I', *r) for r in rows))


def tcl(sock, text):
    """One command on the Tcl port of OpenOCD; the answer ends with 0x1A."""
    sock.sendall(text.encode() + b'\x1a')
    ans = b''
    while not ans.endswith(b'\x1a'):
        part = sock.recv(4096)
        if not part:
            break
        ans += part
    return ans.rstrip(b'\x1a').decode(errors='replace')


def free_port():
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        return s.getsockname()[1]


def run(test, plus=(), tag='', wall=oc.WALL):
    openocd, gdb = sr.rvdbg_tools.find('openocd'), sr.rvdbg_tools.find('gdb')
    run_dir = sr.RUNS / (test + tag)
    oc.prepare(test, run_dir)
    write_elf(run_dir)
    t0 = time.monotonic()
    ocd = dbg = None
    rc, why = (None, None), ''
    with (run_dir / 'sim.log').open('w') as slog, (run_dir / 'openocd.log').open('w') as olog, \
            (run_dir / 'gdb.log').open('w') as glog:
        sim = oc.start_sim('OCD_' + test, run_dir, list(plus), slog)
        try:
            port = run_dir / 'port.txt'
            while not (port.exists() and port.read_text().endswith('\n')):
                if sim.poll() is not None or time.monotonic() - t0 > 100:
                    raise RuntimeError('the simulation opened no port')
                time.sleep(0.1)
            smp = '1' if test == 'GDB05' else '0'
            env = os.environ.copy()
            env.update(OCD_PORT=port.read_text().strip(), OCD_RUN=run_dir.as_posix(), OCD_DIR=oc.OCD_DIR.as_posix(),
                       OCD_SMP=smp, OCD_IDCODE='0x12345A1F', GDB_SMP=smp, GDB_PORT=str(free_port()),
                       GDB_TCL_PORT=str(free_port()),
                       GDB_RUN=str(run_dir), GDB_DIR=str(GDB_DIR), PYTHONDONTWRITEBYTECODE='1')
            env.pop('PYTHONHOME', None)            # a Python of the host must not replace the one of GDB
            env.pop('PYTHONPATH', None)
            env['PATH'] = os.pathsep.join([str(Path(openocd).parent), str(sr.GXX.parent), env.get('PATH', '')])
            ocd = subprocess.Popen([str(openocd), '-f', (oc.OCD_DIR / 'rvdbg_sys.cfg').as_posix(),
                                    '-f', (GDB_DIR / 'rvdbg_gdb.cfg').as_posix()],
                                   cwd=run_dir, env=env, stdout=olog, stderr=subprocess.STDOUT)
            while 'GDB_READY' not in (run_dir / 'openocd.log').read_text(errors='replace'):
                if ocd.poll() is not None or time.monotonic() - t0 > wall:
                    raise RuntimeError('OpenOCD did not examine the harts')
                time.sleep(0.2)
            genv = dict(env, PATH=str(Path(gdb).parent) + os.pathsep + env['PATH'])
            dbg = subprocess.Popen([str(gdb), '-nx', '-batch', '-x', (GDB_DIR / f'{test.lower()}.py').as_posix()],
                                   cwd=run_dir, env=genv, stdin=subprocess.DEVNULL, stdout=glog, stderr=subprocess.STDOUT)
            grc = dbg.wait(timeout=wall)
            rc = (grc, None)
            if grc == 0:
                with socket.create_connection(('127.0.0.1', int(env['GDB_TCL_PORT'])), 60) as s:
                    s.settimeout(200)
                    for h in ('rv.h0', 'rv.h1'):   # GDB leaves the harts halted
                        tcl(s, f'if {{[{h} curstate] eq "halted"}} {{targets {h}; resume}}')
                    try:
                        tcl(s, 'shutdown')
                    except OSError:
                        pass
                rc = (grc, ocd.wait(timeout=200))
                sim.wait(timeout=200)              # the application ends; its checks are in sim.log
        except (RuntimeError, OSError, subprocess.TimeoutExpired) as e:
            why = f' [{type(e).__name__}: {e}]'[:120]
        finally:
            for p in (dbg, ocd, sim):
                oc.stop(p)
    sr.rvdbg_tools.relative_paths(run_dir / 'sim.log')
    g, o, s = ((run_dir / f).read_text(errors='replace') for f in ('gdb.log', 'openocd.log', 'sim.log'))
    hits = [l for l in s.splitlines() if 'Assertion failed' in l]
    bad = [l for l in o.splitlines() if l.startswith('Error:')]
    if hits:
        why += f' [assertions: {len(hits)}, first: {hits[0][:160]}]'
    if bad:
        why += f' [OpenOCD errors: {len(bad)}, first: {bad[0][:90]}]'
    ok = not hits and not bad and rc == (0, 0) and 'GDB_RESULT PASS' in g and 'RESULT: PASS' in s
    print(f'{test + tag}: {"PASS" if ok else "FAIL"} gdb, openocd rc={rc} | {oc.last(g, "GDB_RESULT")} | '
          f'{oc.last(s, "RESULT")}{why} ({time.monotonic() - t0:.0f}s)', flush=True)
    return ok


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('cmd', choices=['run', 'faults'])
    ap.add_argument('tests', nargs='*')
    ap.add_argument('--jobs', type=int, default=3)
    ap.add_argument('--tag', default='')
    a = ap.parse_args()
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as ex:
        if a.cmd == 'faults':
            cases = [1, 2]
            ok = list(ex.map(lambda f: run('GDB02', [f'+FAULT={f}'], f'_f{f}', 300), cases))
            for f, r in zip(cases, ok):
                print(f'GDB02_f{f}: {"MISSED" if r else "DETECTED"}')
            return 1 if any(ok) else 0
        tests = TESTS if not a.tests or a.tests == ['ALL'] else a.tests
        todo = [t for t in tests if not sr.skipped(t)]
        ok = list(ex.map(lambda t: run(t, tag=a.tag), todo))
        print(f'PASS {sum(ok)} / {len(ok)}, SKIP {len(tests) - len(todo)}')
        return 0 if all(ok) else 1


if __name__ == '__main__':
    sys.exit(main())
