"""OpenOCD against the system model (TEST-034, dv_spec.md Appendix G). Build first with sys_run.py build.

Usage:
  python ocd_run.py run [OCD01 ... | ALL] [--openocd EXE] [--jobs N] [--rsthold CYCLES] [--tag TEXT]
  python ocd_run.py faults         # R-096: OCD02 and OCD04 with +FAULT=1 and 2, OCD01 with a wrong IDCODE
  python ocd_run.py replay OCD04   # plays runs/OCD04/ocd_trace.txt back without OpenOCD
Outputs in runs/<test>/: sim.log, openocd.log, ocd_trace.txt, listing.txt. A test passes when OpenOCD ends
with code 0, "OCD_RESULT PASS" and no unexpected "Error:" line, and the simulation ends with "RESULT: PASS".
"""
from pathlib import Path
import argparse
import concurrent.futures
import os
import random
import shutil
import subprocess
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import sys_run as sr                               # noqa: E402

TESTS = [f'OCD{i:02d}' for i in range(1, 11)]
OCD_DIR = sr.SYS / 'ocd'
SIM_CYCLES = 20_000_000
# "Error:" lines of OpenOCD that a test provokes on purpose; any other one fails the test.
EXPECTED_ERR = {'OCD05': ('checksum mismatch',),
                'OCD08': ("can't add breakpoint", "Couldn't find an available hardware trigger", 'Failed to read memory (addr=0x40000000)', 'progbuf=',
                          'read_memory: read at 0x40000000')}
WALL = 1800                                        # seconds for one test; long, for a busy machine


def prepare(test, run_dir):
    if run_dir.exists():
        shutil.rmtree(run_dir)
    run_dir.mkdir(parents=True)
    sr.write_case(test, run_dir)
    sym = {}
    for line in (run_dir / 'sym.txt').read_text().splitlines():
        _, name, val = line.split()
        sym[name] = int(val, 16)
    words = {}
    for line in (run_dir / 'listing.txt').read_text().splitlines():
        a, w = line.split()[:2]
        words[int(a.rstrip(':'), 16)] = int(w, 16)
    for h in range(2):
        sym[f'ins_loop_h{h}'] = words[sym[f'loop_h{h}']]
    (run_dir / 'random.bin').write_bytes(random.Random(34).randbytes(2048))
    p = sr.Prog(base=0x8005_0000)                  # program of OCD05: sum of 1..100, then ebreak
    p.li('a0', 100)
    p.li('a1', 0)
    p.label('l')
    p.add('a1', 'a1', 'a0')
    p.addi('a0', 'a0', -1)
    p.bnez('a0', 'l')
    p.li('a2', 0x8005_0400)
    p.sw('a1', 'a2', 0)
    sym['prog_ebreak'] = p.pc
    p.raw(0x0010_0073, 'ebreak')
    (run_dir / 'prog.bin').write_bytes(b''.join(v.to_bytes(8, 'little') for v in p.image64(16)))
    sym['prog_result'] = 5050
    (run_dir / 'sym.tcl').write_text(''.join(f'set SYM({k}) 0x{v:08x}\n' for k, v in sym.items()))


def start_sim(test, run_dir, plus, log):
    env = os.environ.copy()
    env['PATH'] = str(sr.GXX.parent) + os.pathsep + env.get('PATH', '')
    return subprocess.Popen([str(sr.BUILD / 'Vtb_rvdbg_sys.exe'), f'+RUN={run_dir.as_posix()}', f'+TEST={test}',
                             f'+TIMEOUT={SIM_CYCLES}'] + plus, cwd=run_dir, env=env, stdout=log, stderr=subprocess.STDOUT)


def last(text, key):
    hit = [l.strip() for l in text.splitlines() if key in l]
    return hit[-1] if hit else f'{key}: none'


def stop(proc):
    if proc and proc.poll() is None:
        proc.kill()
        proc.wait()


def run(test, exe, plus=(), tag='', idcode='0x12345A1F', wall=WALL):
    run_dir = sr.RUNS / (test + tag)
    prepare(test, run_dir)
    t0 = time.monotonic()
    ocd = None
    rc, why = None, ''
    with (run_dir / 'sim.log').open('w') as slog, (run_dir / 'openocd.log').open('w') as olog:
        sim = start_sim(test, run_dir, list(plus), slog)
        try:
            port = run_dir / 'port.txt'
            while not (port.exists() and port.read_text().endswith('\n')):
                if sim.poll() is not None or time.monotonic() - t0 > 100:
                    raise RuntimeError('the simulation opened no port')
                time.sleep(0.1)
            env = os.environ.copy()
            env.update(OCD_PORT=port.read_text().strip(), OCD_RUN=run_dir.as_posix(), OCD_DIR=OCD_DIR.as_posix(),
                       OCD_SMP='1' if test == 'OCD07' else '0', OCD_IDCODE=idcode)
            if test == 'OCD08':
                env['OCD_CSR'] = '2303'            # 0x8FF: not implemented by the CPU
                env['OCD_SDTRIG'] = str(sr.built_sdtrig())
            env['PATH'] = str(Path(exe).parent) + os.pathsep + str(sr.GXX.parent) + os.pathsep + env.get('PATH', '')
            ocd = subprocess.Popen([str(exe), '-f', (OCD_DIR / 'rvdbg_sys.cfg').as_posix(),
                                    '-f', (OCD_DIR / f'{test.lower()}.tcl').as_posix()],
                                   cwd=run_dir, env=env, stdout=olog, stderr=subprocess.STDOUT)
            rc = ocd.wait(timeout=wall)
            sim.wait(timeout=200)
        except (RuntimeError, subprocess.TimeoutExpired) as e:
            why = f' [{type(e).__name__}: {e}]'[:120]
        finally:
            stop(ocd)
            stop(sim)
    o = (run_dir / 'openocd.log').read_text(errors='replace')
    sr.rvdbg_tools.relative_paths(run_dir / 'sim.log')
    s = (run_dir / 'sim.log').read_text(errors='replace')
    hits = [l for l in s.splitlines() if 'Assertion failed' in l]
    if hits:
        why += f' [assertions: {len(hits)}, first: {hits[0][:160]}]'
    bad = [l for l in o.splitlines() if l.startswith('Error:') and not any(k in l for k in EXPECTED_ERR.get(test, ()))]
    if bad:
        why += f' [unexpected errors: {len(bad)}, first: {bad[0][:70]}]'
    ok = not hits and not bad and rc == 0 and 'OCD_RESULT PASS' in o and 'RESULT: PASS' in s
    print(f'{test + tag}: {"PASS" if ok else "FAIL"} openocd rc={rc} | {last(o, "OCD_RESULT")} | {last(s, "RESULT")}'
          f'{why} ({time.monotonic() - t0:.0f}s)', flush=True)
    return ok


def replay(test):
    src = sr.RUNS / test
    run_dir = sr.RUNS / (test + '_replay')
    prepare(test, run_dir)
    with (run_dir / 'sim.log').open('w') as log:
        sim = start_sim(test, run_dir, [f'+OCD_REPLAY={(src / "ocd_trace.txt").as_posix()}'], log)
        try:
            sim.wait(timeout=WALL)
        finally:
            stop(sim)
    a, b = (last((d / 'sim.log').read_text(errors='replace'), 'RESULT') for d in (src, run_dir))
    print(f'{test} replay: {"SAME" if a == b else "DIFFERENT"} | recorded {a} | replay {b}', flush=True)
    return a == b


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'faults', 'replay'])
    ap.add_argument('tests', nargs='*')
    ap.add_argument('--openocd', help='default: the program found by tools/rvdbg_tools.py')
    ap.add_argument('--jobs', type=int, default=3)
    ap.add_argument('--rsthold', type=int, default=16)
    ap.add_argument('--tag', default='')
    a = ap.parse_args()
    tests = TESTS if not a.tests or a.tests == ['ALL'] else a.tests
    exe = None
    if a.openocd:
        exe = shutil.which(a.openocd)
        if not exe:
            raise SystemExit(f'{a.openocd}: no such program')
    elif a.cmd != 'replay':
        exe = sr.rvdbg_tools.find('openocd')
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as ex:
        if a.cmd == 'run':
            todo = [t for t in tests if not sr.skipped(t)]
            ok = list(ex.map(lambda t: run(t, exe, [f'+RSTHOLD={a.rsthold}'], a.tag), todo))
            print(f'PASS {sum(ok)} / {len(ok)}, SKIP {len(tests) - len(todo)}')
            return 0 if all(ok) else 1
        if a.cmd == 'replay':
            return 0 if all(ex.map(replay, tests)) else 1
        cases = [(t, [f'+FAULT={f}'], f'_f{f}', '0x12345A1F') for f in (1, 2) for t in ('OCD02', 'OCD04')]
        cases.append(('OCD01', [], '_idcode', '0x12345A1D'))
        ok = list(ex.map(lambda c: run(c[0], exe, c[1], c[2], c[3], 300), cases))
        for c, r in zip(cases, ok):
            print(f'{c[0] + c[2]}: {"MISSED" if r else "DETECTED"}')
        return 1 if any(ok) else 0


if __name__ == '__main__':
    sys.exit(main())
