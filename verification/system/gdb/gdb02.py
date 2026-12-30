# GDB02: software breakpoint, continue, stepi
import os, sys
sys.path.insert(0, os.environ["GDB_DIR"])
from gdb_lib import *


def body():
    fn, ret = SYM["fn_h0"], SYM["ret_h0"]
    word = rd(fn)
    cmd(f"break *0x{fn:x}")
    last = None
    for i in range(3):
        cont(gdb.BP_BREAKPOINT)
        expect("pc at the breakpoint", reg("pc"), fn)
        s2, s5 = reg("s2"), reg("s5")
        expect("s5 = s2 - 1: the instruction at the breakpoint has not run", s5, s2 - 1)
        if last is not None:
            expect("one pass of the loop between two hits", s2, last + 1)
        last = s2
    expect("GDB shows the original instruction", rd(fn), word)
    cmd("stepi")
    expect("pc after stepi", reg("pc"), fn + 4)
    expect("s5 after stepi", reg("s5"), last)
    cmd("stepi")
    expect("pc after stepi over the return", reg("pc"), ret)
    cmd("delete")
    gdb.execute("maintenance flush dcache")
    expect("the instruction is restored", rd(fn), word)
    cmd(f"tbreak *0x{ret:x}")
    cont(gdb.BP_BREAKPOINT)
    expect("pc at the temporary breakpoint", reg("pc"), ret)


main("GDB02", body)
