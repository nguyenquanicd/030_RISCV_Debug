# GDB05: two harts as two threads, breakpoint on hart 1, monitor reset halt
import os, sys
sys.path.insert(0, os.environ["GDB_DIR"])
from gdb_lib import *


def threads():
    return {int(t.ptid[1] or t.ptid[2]): t for t in gdb.selected_inferior().threads()}


def body():
    out = cmd("info threads")
    t = sorted(threads().items())
    expect("number of threads", len(t), 2)
    for h, (_, th) in enumerate(t):
        th.switch()
        expect(f"mhartid of thread {h}", reg("mhartid"), h)
        expect(f"s3 of thread {h}", reg("s3"), 0x5EED0000 + h)
    fn1 = SYM["fn_h1"]
    cmd(f"break *0x{fn1:x}")
    cont(gdb.BP_BREAKPOINT)
    expect("the stopped thread is hart 1", reg("mhartid"), 1)
    expect("pc of hart 1", reg("pc"), fn1)
    cmd("delete")
    cmd("monitor reset halt")
    gdb.execute("maintenance flush register-cache")
    for h, (_, th) in enumerate(sorted(threads().items())):
        th.switch()
        expect(f"pc of hart {h} after reset halt", reg("pc"), 0x80000000)
    # The program starts again; it clears GO, so GO is written after both harts passed the start.
    cmd(f"tbreak *0x{SYM['ret_h0']:x}")
    cont(gdb.BP_BREAKPOINT)
    expect("hart 0 runs the program after reset", reg("pc"), SYM["ret_h0"])
    cmd(f"tbreak *0x{SYM['ret_h1']:x}")
    cont(gdb.BP_BREAKPOINT)
    expect("hart 1 runs the program after reset", reg("pc"), SYM["ret_h1"])


main("GDB05", body)
