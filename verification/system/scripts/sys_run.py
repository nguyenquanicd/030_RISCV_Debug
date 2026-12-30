"""System test of the 030 RISC-V debug module with the VLSIT RV32 CVA6 cluster (2 harts).

Usage:
  python sys_run.py build [--jobs 4]
  python sys_run.py run SYS01 [SYS02 SYS03 | ALL] [--timeout CYCLES] [--wave]
  python sys_run.py faults         # negative runs: FAULT 1 and 2 on every test, each must fail
  python sys_run.py clean          # remove the build tree, keep run logs
A test of hardware triggers is reported as SKIP when the CPU configuration has no triggers (Sdtrig = 0).
Outputs: verification/system/build/ (model), verification/system/runs/<test>/ (program, sym.txt, sim.log,
wave.vcd). The CPU repository (VLSIT_RV32_CPU, environment variable, default ../../VLSIT_RISCV_CPU next to
VLSIT_OPEN_IP_CORE) is only read: its RTL filelist, testbench port lists and RV32 instruction encoder.
"""
from pathlib import Path
import argparse
import concurrent.futures
import os
import re
import shutil
import subprocess
import sys
import time

sys.dont_write_bytecode = True                     # never write __pycache__ into the CPU repository
HERE = Path(__file__).resolve().parent
SYS = HERE.parent                                  # verification/system
VER = SYS.parent                                   # verification
IP = VER.parent                                    # 030_RISCV_Debug
RTL = IP / 'rtl'
CELLS = IP.parent / '000_Common' / 'rtl_cells'
CPU = Path(os.environ.get('VLSIT_RV32_CPU', str(IP.parents[1] / 'VLSIT_RISCV_CPU')))
CPU_TB = CPU / 'verification/rv32_profile'
sys.path.insert(0, str(IP / 'tools'))
import rvdbg_tools                                 # noqa: E402

VERILATOR, GXX = rvdbg_tools.find('verilator'), rvdbg_tools.find('gxx')
VROOT = rvdbg_tools.verilator_root(VERILATOR)
BUILD = Path(os.environ.get('VLSIT_SYS_BUILD', str(SYS / 'build')))   # a second model, for example of another CPU
RUNS = Path(os.environ.get('VLSIT_SYS_RUNS', str(SYS / 'runs')))
FAULT_TESTS = ['SYS01', 'SYS02', 'SYS03']          # tests of the negative runs
TESTS = FAULT_TESTS + ['SYS03W', 'SYS04', 'SYS05'] # ALL; the last three need the CPU fixes of BUG-014 and BUG-043
TRIGGER_TESTS = ['SYS03', 'SYS03W', 'SYS04', 'SYS05', 'OCD10', 'GDB03', 'GDB04']   # use the hardware triggers of the CPU
CPU_CFG = CPU / 'rtl/rv32_profile/cva6/cv32a6_imafc_sv32_hpdcache_wb_config_pkg.sv'
WAVE = False                                       # --wave: write wave.vcd (large: about 30 kB per cycle)

sys.path.insert(0, str(CPU_TB))
import asm_rv32                                    # noqa: E402  (RV32 encoder of the CPU testbench)
from asm_rv32 import Prog, BASE, MMIO_BASE, u32   # noqa: E402
asm_rv32.CSR.update({'tselect': 0x7A0, 'tdata1': 0x7A1, 'tdata2': 0x7A2})

DATA = BASE + 0x10000


# ============================================================================ application programs
def prologue(p):
    """s10 = signature port of this hart; unexpected traps report mcause and stop the hart."""
    p.csrr('t0', 'mhartid')
    p.li('s10', MMIO_BASE)
    p.slli('t1', 't0', 8)
    p.add('s10', 's10', 't1')
    p.la('t2', 'trap')
    p.csrw('mtvec', 't2')
    p.li('t1', 1)
    p.beq('t0', 't1', 'main_h1')
    p.j('main_h0')
    p.align(4)
    p.label('trap')
    p.csrr('t5', 'mcause')
    p.sw('t5', 's10', 0)
    p.label('trap_spin')
    p.j('trap_spin')


def sys01(p):
    cnt = [DATA + 0x100 * h for h in range(2)]
    for h in range(2):
        p.label(f'main_h{h}')
        p.li('a0', cnt[h])
        p.li('s2', 0)
        p.li('s3', 0x1111 * (h + 1))
        p.label(f'loop_h{h}')
        p.addi('s2', 's2', 1)
        p.sw('s2', 'a0', 0)
        p.lw('t0', 'a0', 4)                       # POKE(h), written by the debugger
        p.beqz('t0', f'loop_h{h}')
        p.label(f'loop_end_h{h}')
        p.check(h, 'poke', 't0', 0xC0DE_0000 + h)
        p.check(h, 's3', 's3', 0x5EED_0000 + h)
        p.done()
    return [('loop_h0', p.addr('loop_h0')), ('loop_end_h0', p.addr('loop_end_h0')),
            ('loop_h1', p.addr('loop_h1')), ('loop_end_h1', p.addr('loop_end_h1')),
            ('CNT0', cnt[0]), ('CNT1', cnt[1])]


def sys02(p):
    go0 = DATA + 0x200
    p.label('main_h0')
    p.li('a0', go0)
    p.label('wait_h0')
    p.lw('t0', 'a0', 0)
    p.beqz('t0', 'wait_h0')
    p.label('wait_end_h0')
    p.li('a2', 0x100)
    p.li('s4', 3)
    p.li('a5', 0)
    p.label('iter_h0')
    p.label('bp_h0')
    p.addi('a2', 'a2', 1)                         # software breakpoint target
    p.addi('a3', 'a2', 0x10)
    p.addi('s4', 's4', -1)
    p.bnez('s4', 'iter_h0')
    p.check(0, 'a2', 'a2', 0x103)
    p.check(0, 'a3', 'a3', 0x113)
    p.check(0, 'a5', 'a5', 0xA5A5_0001)
    p.done()
    p.label('main_h1')
    p.li('s2', 0)
    p.li('t1', 10)
    p.label('sum_h1')
    p.add('s2', 's2', 't1')
    p.addi('t1', 't1', -1)
    p.bnez('t1', 'sum_h1')
    p.check(1, 'sum', 's2', 55)
    p.done()
    return [('wait_h0', p.addr('wait_h0')), ('wait_end_h0', p.addr('wait_end_h0')),
            ('bp_h0', p.addr('bp_h0')), ('bp_word', None), ('GO0', go0)]


def sys03(p):
    watch, go1, go0 = DATA + 0x300, DATA + 0x340, DATA + 0x380
    p.label('main_h0')
    p.li('a0', go0)
    p.li('s2', 0)
    p.label('loop_h0')
    p.addi('s2', 's2', 1)
    p.lw('t0', 'a0', 0)
    p.beqz('t0', 'loop_h0')
    p.check(0, 'go', 't0', 1)
    p.done()
    p.label('main_h1')
    p.li('a1', watch)
    p.li('t0', 0x5A5A)
    p.sw('t0', 'a1', 0)
    if os.environ.get('SYS_APP_TRIG'):            # experiment: M-mode code sets load trigger 1 (as CPU TC-13)
        p.li('t0', 1)
        p.csrw('tselect', 't0')
        p.csrw('tdata2', 'a1')
        p.li('t2', int(os.environ['SYS_APP_TRIG'], 16))
        p.csrw('tdata1', 't2')
    p.li('a0', go1)
    p.label('wait_h1')
    p.lw('t0', 'a0', 0)
    p.beqz('t0', 'wait_h1')
    p.li('s5', 0)
    p.li('s6', 4)
    p.li('a4', 0)
    p.label('pass_h1')
    p.j('fn_h1', rd='ra')
    if os.environ.get('SYS_LD_NOP'):              # experiment: the load is not the jalr target
        p.nop()
    p.label('ld_h1')
    p.lw('a4', 'a1', 0)                           # load watchpoint target
    p.addi('s6', 's6', -1)
    p.bnez('s6', 'pass_h1')
    p.check(1, 'calls', 's5', 4)
    p.check(1, 'a4', 'a4', 0x5A5A)
    p.done()
    p.label('fn_h1')
    p.addi('s5', 's5', 1)                         # execute trigger target
    p.jalr('zero', 'ra', 0)
    return [('fn_h1', p.addr('fn_h1')), ('ld_h1', p.addr('ld_h1')), ('WATCH', watch), ('GO1', go1), ('GO0', go0)]


def arm_trigger(p, addr, access):
    """mcontrol6, action 0, m, match equal. The handler counts in s7 and collects differences in s9."""
    p.la('t2', 'trap_bp')
    p.csrw('mtvec', 't2')
    for x in ('s7', 's9'):
        p.li(x, 0)
    p.li('a1', addr)
    p.csrw('tselect', 'zero')
    p.csrw('tdata2', 'a1')
    p.li('t2', 0x6000_0040 | access)              # access: 1 = load, 2 = store
    p.csrw('tdata1', 't2')


def trap_bp(p):
    """Breakpoint handler: mcause 3, mtval = a1, mepc = s11; skips the instruction."""
    p.align(4)
    p.label('trap_bp')
    p.addi('s7', 's7', 1)
    p.csrr('t5', 'mcause')
    p.xori('t5', 't5', 3)
    p.or_('s9', 's9', 't5')
    p.csrr('t5', 'mtval')
    p.xor('t5', 't5', 'a1')
    p.or_('s9', 's9', 't5')
    p.csrr('t5', 'mepc')
    p.xor('t6', 't5', 's11')
    p.or_('s9', 's9', 't6')
    p.addi('t5', 't5', 4)
    p.csrw('mepc', 't5')
    p.mret()


def sys04(p):
    """Load-address trigger with action 0 (breakpoint exception), armed by the application (BUG-014).
    The handler counts the traps in s7, collects differences in s9 and skips the load."""
    warm, cold = DATA + 0x400, DATA + 0x2000

    def watched(name, base):
        p.label(name)
        p.lw('a4', base, 0)                       # must trap before the access
        p.xori('t4', 'a4', 0x777)
        p.or_('s9', 's9', 't4')                   # a4 unchanged

    p.label('main_h0')                            # hart 0: a watched device read must not reach the bus
    arm_trigger(p, MMIO_BASE + 0x40, 1)
    for k in range(9):
        p.la('s11', f'mm{k}')
        p.li('a4', 0x777)
        for _ in range(k):
            p.nop()
        watched(f'mm{k}', 'a1')
    p.check(0, 'mmio_traps', 's7', 9)
    p.check(0, 'mmio_diff', 's9', 0)
    p.done()

    p.label('main_h1')
    p.li('a1', warm)
    p.li('t0', 0x5A5A)
    p.sw('t0', 'a1', 0)
    p.lw('t0', 'a1', 0)
    p.fence()
    arm_trigger(p, warm, 1)
    for k in range(9):                            # the load in every scoreboard entry, cache hit
        p.la('s11', f'hit{k}')
        p.li('a4', 0x777)
        for _ in range(k):
            p.nop()
        watched(f'hit{k}', 'a1')
    p.li('s4', cold)
    p.li('s6', 1)
    for n in (1, 2):                              # an older load misses; its response sweeps over the trigger
        p.la('s11', f'miss{n}')
        p.li('s3', 0)
        p.label(f'sweep{n}')
        p.li('a4', 0x777)
        p.li('a5', 0x123)
        p.sll('t1', 's6', 's3')
        p.lw('a5', 's4', 0)                       # cold line, value 0
        for _ in range(n):
            p.divu('t1', 't1', 's6')              # latency depends on s3
        p.and_('t1', 't1', 'zero')
        p.add('t1', 't1', 'a1')
        watched(f'miss{n}', 't1')
        p.or_('s9', 's9', 'a5')                   # the older load delivers its value
        p.addi('s4', 's4', 64)
        p.addi('s3', 's3', 1)
        p.slti('t4', 's3', 32)
        p.bnez('t4', f'sweep{n}')
    p.li('t2', 0x6000_0040)                       # load = 0; a write of type 0 does not flush in the CVA6 module
    p.csrw('tdata1', 't2')
    p.lw('a4', 'a1', 0)
    p.check(1, 'traps', 's7', 9 + 64)
    p.check(1, 'diff', 's9', 0)
    p.check(1, 'disarmed', 'a4', 0x5A5A)
    p.done()

    trap_bp(p)
    return [('warm', warm)]


def sys05(p):
    """Store-address trigger with action 0, armed by the application (BUG-043). A watched store or AMO must trap and
    must not write; the older stores, loads and AMOs just before it must complete."""
    addr, older, cold = DATA + 0x400, DATA + 0x500, DATA + 0x2000
    n = [0]

    def watched(op, val='t0'):
        p.label(f'w{n[0]}')
        n[0] += 1
        op(val)

    def case(j, value):
        p.la('s11', f'w{n[0]}')
        p.li('t0', value)
        for _ in range(j):
            p.nop()

    def diff(reg, off, base):                     # the older store at base + off holds t0
        p.lw(reg, base, off)
        p.xor(reg, reg, 't0')
        p.or_('s9', 's9', reg)

    p.label('main_h0')                            # hart 0: a watched device write must not reach the bus. The address
    arm_trigger(p, MMIO_BASE, 2)                  # is the signature port: a write that leaks is an extra signature
    p.li('a2', older + 0x80)
    for k in range(3):
        for j in range(3):
            case(j, 0x100 * n[0] + 0x11)
            for i in range(k):
                p.sw('t0', 'a2', 4 * i)
            watched(lambda v: p.sw(v, 'a1', 0))
            for i in range(k):
                diff('t4', 4 * i, 'a2')
    p.li('t2', 0x6000_0040)
    p.csrw('tdata1', 't2')
    p.check(0, 'mmio_traps', 's7', n[0])
    p.check(0, 'mmio_diff', 's9', 0)
    p.done()

    first = n[0]
    p.label('main_h1')
    p.li('a1', addr)
    p.li('t0', 0x5A5A)
    p.sw('t0', 'a1', 0)
    p.fence()
    arm_trigger(p, addr, 2)
    p.li('a2', older)
    for k in range(5):                            # k older stores back to back, all alignments
        for j in range(4):
            case(j, 0x100 * n[0] + 0x22)
            for i in range(k):
                p.sw('t0', 'a2', 4 * i)
            watched(lambda v: p.sw(v, 'a1', 0))
            for i in range(k):
                diff('t4', 4 * i, 'a2')
    p.li('s4', cold)
    for j in range(4):                            # store queue full: 12 older stores, each to a cold line
        case(j, 0x100 * n[0] + 0x33)
        for i in range(12):
            p.sw('t0', 's4', 64 * i)
        watched(lambda v: p.sw(v, 'a1', 0))
        for i in range(12):
            diff('t4', 64 * i, 's4')
        p.addi('s4', 's4', 12 * 64)
    for j in range(4):                            # older load that misses (value 0), older AMO, then the store
        case(j, 0x100 * n[0] + 0x44)
        p.li('a5', 0x123)
        p.lw('a5', 's4', 0)
        watched(lambda v: p.sw(v, 'a1', 0))
        p.or_('s9', 's9', 'a5')
        p.addi('s4', 's4', 64)
        case(j, 0x100 * n[0] + 0x55)
        p.amoswap_w('zero', 't0', 'a2')
        watched(lambda v: p.sw(v, 'a1', 0))
        diff('t4', 0, 'a2')
    for k in range(2):                            # watched AMO: memory and destination unchanged
        for j in range(3):
            case(j, 0x100 * n[0] + 0x66)
            p.li('a4', 0x777)
            for i in range(k):
                p.sw('t0', 'a2', 4 * i)
            watched(lambda v: p.amoadd_w('a4', v, 'a1'))
            p.xori('a4', 'a4', 0x777)
            p.or_('s9', 's9', 'a4')
            for i in range(k):
                diff('t4', 4 * i, 'a2')
    p.sw('t0', 'a1', 4)                           # the next word is not watched
    diff('t4', 4, 'a1')
    p.lw('a4', 'a1', 0)                           # a load is not watched
    p.li('t2', 0x6000_0040)
    p.csrw('tdata1', 't2')
    p.sw('t0', 'a1', 0)
    diff('t4', 0, 'a1')
    p.check(1, 'traps', 's7', n[0] - first)
    p.check(1, 'diff', 's9', 0)
    p.check(1, 'kept', 'a4', 0x5A5A)
    p.done()
    trap_bp(p)
    return [('addr', addr)]


def ocd(p):
    """Application of the OpenOCD tests (ocd_run.py). Each hart loops until the debugger writes GO(h). In each
    pass s2 += 1, s4 += 3, s5 += 1 (in fn), ECHO = ~POKE, CNT = s2. At the end the program checks
    s5 = s2 and s4 = 3 * s2: a lost, repeated or corrupted instruction or register changes them."""
    for h in range(2):
        d = DATA + 0x100 * h
        p.label(f'main_h{h}')
        p.li('a0', d)                             # +0 CNT, +4 POKE, +8 ECHO, +12 GO, +16 MISA, +20 MHARTID
        p.csrr('t0', 'misa')
        p.sw('t0', 'a0', 16)
        p.csrr('t0', 'mhartid')
        p.sw('t0', 'a0', 20)
        for x in ('s2', 's4', 's5'):
            p.li(x, 0)
        p.sw('zero', 'a0', 0)
        p.sw('zero', 'a0', 4)
        p.sw('zero', 'a0', 12)
        p.li('s3', 0x5EED_0000 + h)
        p.label(f'loop_h{h}')
        p.addi('s2', 's2', 1)
        p.addi('s4', 's4', 3)
        p.j(f'fn_h{h}', rd='ra')
        p.label(f'ret_h{h}')
        p.lw('t1', 'a0', 4)
        p.xori('t1', 't1', -1)
        p.sw('t1', 'a0', 8)
        p.sw('s2', 'a0', 0)
        p.lw('t0', 'a0', 12)
        p.beqz('t0', f'loop_h{h}')
        p.label(f'end_h{h}')
        p.sub('t1', 's5', 's2')
        p.check(h, 's5-s2', 't1', 0)
        p.sub('t1', 's4', 's2')
        p.sub('t1', 't1', 's2')
        p.sub('t1', 't1', 's2')
        p.check(h, 's4-3*s2', 't1', 0)
        p.check(h, 's3', 's3', 0x5EED_0000 + h)
        p.check(h, 'go', 't0', 0xC0DE_0000 + h)
        p.done()
        p.align(4)
        p.label(f'fn_h{h}')
        p.addi('s5', 's5', 1)
        p.jalr('zero', 'ra', 0)
        p.align(4)
        p.label(f'stp_h{h}')                      # OCD09 sets pc here and steps to stpend
        p.li('a6', d + 0x40)
        p.li('a7', d + 0x80)
        p.li('t3', 5)
        p.sw('t3', 'a6', 0)
        p.label(f'amo_h{h}')
        p.amoadd_w('t4', 't3', 'a6')              # t4 = 5, memory 10
        p.lr_w('t5', 'a6')
        p.sc_w('t6', 't3', 'a6')                  # may fail: Debug Mode between lr.w and sc.w
        p.label(f'cbo_h{h}')
        p.sw('t3', 'a7', 0)
        p.cbo_clean('a7')
        p.lw('t4', 'a7', 0)
        p.sw('a6', 'a7', 0)
        p.cbo_flush('a7')
        p.lw('t5', 'a7', 0)
        p.cbo_inval('a7')                         # the line is clean: the value stays
        p.lw('t0', 'a7', 0)
        p.label(f'stpend_h{h}')
        p.j(f'stpend_h{h}')
    names = [f'{n}_h{h}' for h in range(2) for n in ('loop', 'ret', 'fn', 'end', 'stp', 'amo', 'cbo', 'stpend')]
    return [(n, p.addr(n)) for n in names] + [('D0', DATA), ('D1', DATA + 0x100)]


PROGRAMS = {'OCD': ocd, 'GDB': ocd, 'SYS01': sys01, 'SYS02': sys02, 'SYS03': sys03, 'SYS03W': sys03, 'SYS04': sys04,
            'SYS05': sys05}


def write_case(test, run_dir):
    p = Prog()
    prologue(p)
    syms = PROGRAMS[test if test in PROGRAMS else test[:3]](p)
    img = p.image64(131072)                       # resolves the labels
    for i, (name, val) in enumerate(syms):
        if name == 'bp_word':                     # instruction word at bp_h0
            off = p.labels['bp_h0']
            syms[i] = (name, p.hw[off // 2] | (p.hw[off // 2 + 1] << 16))
    last = max(i for i, v in enumerate(img) if v) + 1
    (run_dir / 'program.hex').write_text('\n'.join('%016x' % v for v in img[:last]) + '\n')
    meta = [0] * 8
    for h in range(2):
        vals = [u32(v) for _, v in p.expect.get(h, [])]
        meta[h] = len(vals)
        (run_dir / f'exp_h{h}.hex').write_text('\n'.join('%08x' % v for v in vals) + '\n')
    (run_dir / 'meta.hex').write_text('\n'.join('%08x' % v for v in meta) + '\n')
    (run_dir / 'sym.hex').write_text(''.join('%08x\n' % u32(v) for _, v in syms))
    (run_dir / 'sym.txt').write_text(''.join(f'{i:2d} {n:12s} {u32(v):08x}\n' for i, (n, v) in enumerate(syms)))
    names = [f'h{h}#{i} {n} {u32(v):08x}' for h in range(2) for i, (n, v) in enumerate(p.expect.get(h, []))]
    (run_dir / 'checks.txt').write_text('\n'.join(names) + '\n')
    (run_dir / 'listing.txt').write_text('\n'.join(p.listing) + '\n')


# ============================================================================ build and run
def sdtrig():
    """Sdtrig of the CPU, read from its configuration package and never from the behaviour of a test."""
    hit = re.findall(r"^\s*Sdtrig:\s*bit'\(([01])\)", CPU_CFG.read_text(errors='replace'), re.M)
    if len(hit) != 1:
        raise SystemExit(f'{CPU_CFG}: {len(hit)} Sdtrig settings found, expected 1')
    return int(hit[0])


def built_sdtrig():
    """Sdtrig of the built model."""
    built = BUILD / 'sdtrig.txt'
    return int(built.read_text()) if built.exists() else sdtrig()


def skipped(test):
    """True for a trigger test on a CPU without triggers. The value is the one of the built model."""
    if test not in TRIGGER_TESTS:
        return False
    if built_sdtrig():
        return False
    print(f'{test}: SKIP (the CPU is built without hardware triggers, Sdtrig = 0)', flush=True)
    return True


def dm_files():
    files = []
    for line in (RTL / 'filelist.f').read_text().splitlines():
        line = line.strip()
        if line and not line.startswith('//'):
            files.append((RTL / line).resolve())
    have = {f.name for f in files}
    return [c for c in sorted(CELLS.glob('VLSIT_CELL_*.sv')) if c.name not in have] + files


def build(jobs):
    if BUILD.exists():
        shutil.rmtree(BUILD)
    mdir = BUILD / 'obj'
    mdir.mkdir(parents=True)
    (BUILD / 'sdtrig.txt').write_text(f'{sdtrig()}\n')
    env = rvdbg_tools.child_env(GXX, VERILATOR)
    env['VERILATOR_ROOT'] = str(VROOT)
    env['VLSIT_RISCV_ROOT'] = CPU.as_posix()      # used by the file lists of the CPU
    inc = [CPU / p for p in (
        'rtl/common/third_party/axi_llc_locked/common_cells/include', 'rtl/common/third_party/axi_llc_locked/axi/include',
        'rtl/common/third_party/apb/include', 'rtl/common/third_party/register_interface/include',
        'rtl/common/third_party/tech_cells_generic/include', 'rtl/common/third_party/axi_llc/include')]
    cmd = [str(VERILATOR), '--cc', '--exe', '--main', '--timing', '--assert', '--trace', '--trace-depth', '2',
           '--timescale', '1ns/1ps', '--top-module', 'tb_rvdbg_sys', '-Wno-fatal', '-Wno-lint', '-Wno-style',
           '-Wno-TIMESCALEMOD', '-Wno-MULTIDRIVEN', '--output-split', '10000', '--Mdir', str(mdir),
           '-DVLSIT_SYNTHESIS', str(CPU / 'rtl/rv32_profile/lint/rv32_upstream_waivers.vlt')]
    if os.environ.get('SYS_PROBE'):                # +PROBE aid: only for a CPU built with Sdtrig = 1
        cmd.append('+define+RVDBG_SYS_PROBE')
    cmd += [f'+incdir+{p.as_posix()}' for p in inc + [CPU_TB / 'tb', SYS / 'tb']]
    cmd += ['-f', str(CPU / 'rtl/rv32_profile/filelist_rv32.f')] + [str(f) for f in dm_files()]
    cmd += [str(SYS / 'tb/tb_rvdbg_sys.sv')]
    t0 = time.monotonic()
    log = BUILD / 'verilate.log'
    with log.open('w') as f:
        res = subprocess.run(cmd, cwd=BUILD, env=env, stdout=f, stderr=subprocess.STDOUT)
    print(f'verilate rc={res.returncode} ({time.monotonic() - t0:.0f}s) {log}', flush=True)
    if res.returncode:
        print(log.read_text(errors='replace')[-5000:])
        return 1
    rt = VROOT / 'include'
    srcs = sorted(mdir.glob('*.cpp')) + [rt / x for x in ('verilated.cpp', 'verilated_timing.cpp', 'verilated_threads.cpp',
                                                          'verilated_dpi.cpp', 'verilated_vcd_c.cpp')]
    # Verilator 5.055 and later: trace run time and DPI calls from timed processes
    srcs += [p for p in [rt / 'verilated_rtmd.cpp', rt / 'verilated_dpi_call.cpp'] if p.exists()]
    srcs.append(SYS / 'tb/rvdbg_ocd_dpi.cpp')     # socket server of the OpenOCD tests

    def cc(s):
        o = mdir / (s.stem + '.o')
        c = [str(GXX), '-std=gnu++20', '-fcoroutines', '-O1', '-DVL_TIME_CONTEXT', '-DVM_TIMING=1', '-DVM_TRACE=1',
             '-DVM_TRACE_VCD=1', '-DVM_SC=0', '-DVM_COVERAGE=0', '-DVM_VPI=0', '-DVM_DPI=1', '-Wno-attributes', f'-I{mdir}', f'-I{rt}',
             f'-I{rt / "vltstd"}', '-c', str(s), '-o', str(o)]
        r = subprocess.run(c, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, text=True)
        if r.returncode:
            raise RuntimeError(f'{s}: {r.stdout[-3000:]}')
        return o
    objs = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        for fut in concurrent.futures.as_completed([pool.submit(cc, s) for s in srcs]):
            objs.append(fut.result())
    rsp = mdir / 'link.rsp'
    rsp.write_text(''.join(o.as_posix() + '\n' for o in objs))
    exe = BUILD / 'Vtb_rvdbg_sys.exe'
    r = subprocess.run([str(GXX), f'@{rsp.as_posix()}', '-pthread', '-latomic'] + (['-lws2_32'] if os.name == 'nt' else []) + ['-o', str(exe)],
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env)
    if r.returncode:
        print(r.stdout[-4000:])
        return 1
    print(f'built {exe} in {time.monotonic() - t0:.0f}s', flush=True)
    return 0


def run(test, timeout):
    run_dir = RUNS / (test + os.environ.get('SYS_TAG', ''))
    if run_dir.exists():
        shutil.rmtree(run_dir)
    run_dir.mkdir(parents=True)
    write_case(test, run_dir)
    exe = BUILD / 'Vtb_rvdbg_sys.exe'
    env = os.environ.copy()
    env['PATH'] = str(GXX.parent) + os.pathsep + env.get('PATH', '')
    t0 = time.monotonic()
    with (run_dir / 'sim.log').open('w') as f:
        subprocess.run([str(exe), f"+RUN={run_dir.as_posix()}", f"+TEST={test}", f"+TIMEOUT={timeout}"] + (["+WAVE"] if WAVE else []) + os.environ.get("SYS_PLUSARGS", "").split(),
                       cwd=run_dir, env=env, stdout=f, stderr=subprocess.STDOUT)
    rvdbg_tools.relative_paths(run_dir / 'sim.log')
    text = (run_dir / 'sim.log').read_text(errors='replace')
    res = [l for l in text.splitlines() if l.startswith('RESULT')]
    print(f'{test}: {res[-1] if res else "RESULT: none (crash)"} ({time.monotonic() - t0:.0f}s)', flush=True)
    return bool(res) and 'PASS' in res[-1]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd')
    ap.add_argument('tests', nargs='*')
    ap.add_argument('--jobs', type=int, default=4)
    ap.add_argument('--timeout', type=int, default=400_000)
    ap.add_argument('--wave', action='store_true')
    a = ap.parse_args()
    global WAVE
    WAVE = a.wave
    if a.cmd == 'build':
        return build(a.jobs)
    if a.cmd == 'run':
        tests = TESTS if not a.tests or a.tests == ['ALL'] else a.tests
        todo = [t for t in tests if not skipped(t)]
        ok = [run(t, a.timeout) for t in todo]
        print(f'PASS {sum(ok)} / {len(ok)}, SKIP {len(tests) - len(todo)}')
        return 0 if all(ok) else 1
    if a.cmd == 'faults':                         # R-096: every fault must make every test fail
        rows = []
        todo = [t for t in FAULT_TESTS if not skipped(t)]
        for f in (1, 2):
            for t in todo:
                os.environ['SYS_TAG'] = f'_f{f}'
                os.environ['SYS_PLUSARGS'] = f'+FAULT={f}'
                rows.append((f, t, 'DETECTED' if not run(t, 150_000) else 'MISSED'))
        os.environ.pop('SYS_TAG'); os.environ.pop('SYS_PLUSARGS')
        table = '| Fault | Test | Result |\n|---|---|---|\n' + ''.join(f'| {f} | {t} | {r} |\n' for f, t, r in rows)
        (RUNS / 'faults_summary.md').write_text(table)
        print(table)
        return 0 if all(r == 'DETECTED' for *_, r in rows) else 1
    if a.cmd == 'clean':
        shutil.rmtree(BUILD, ignore_errors=True)
        for v in RUNS.glob('*/wave.vcd'):
            v.unlink()
        return 0
    ap.error('unknown command')


if __name__ == '__main__':
    sys.exit(main())
