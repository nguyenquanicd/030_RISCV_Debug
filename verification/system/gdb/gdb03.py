# GDB03: hardware breakpoints (Sdtrig)
import os, sys
sys.path.insert(0, os.environ["GDB_DIR"])
from gdb_lib import *


def body():
    fn, ret = SYM["fn_h0"], SYM["ret_h0"]
    word = rd(fn)
    cmd(f"hbreak *0x{fn:x}")
    cmd(f"hbreak *0x{ret:x}")
    last = reg("s2")
    for i in range(3):
        cont(gdb.BP_HARDWARE_BREAKPOINT)
        if i == 0 and reg("pc") == ret:            # the attach halted the hart between the two addresses
            cont(gdb.BP_HARDWARE_BREAKPOINT)
        expect("pc at the first breakpoint", reg("pc"), fn)
        s2, s5 = reg("s2"), reg("s5")
        expect("s5 = s2 - 1: the instruction has not run", s5, s2 - 1)
        expect("dcsr.cause = 2 (trigger)", (reg("dcsr") >> 6) & 7, 2)
        if i:
            expect("one pass of the loop between two hits", s2, last + 1)
        last = s2
        cont(gdb.BP_HARDWARE_BREAKPOINT)
        expect("pc at the second breakpoint", reg("pc"), ret)
        expect("s5 = s2: the function ran once", reg("s5"), s2)
    expect("no instruction was replaced in memory", rd(fn), word)
    cmd("delete")
    cmd("stepi")
    expect("dcsr.cause = 4 (step)", (reg("dcsr") >> 6) & 7, 4)


main("GDB03", body)
