# GDB04: watchpoints for write, read and access (Sdtrig)
import os, sys
sys.path.insert(0, os.environ["GDB_DIR"])
from gdb_lib import *


def body():
    cnt, poke, echo = fld(0, "CNT"), fld(0, "POKE"), fld(0, "ECHO")
    cmd(f"watch *(unsigned int *)0x{cnt:x}")
    prev = None
    for i in range(3):
        cont(gdb.BP_HARDWARE_WATCHPOINT)
        v = rd(cnt)
        # The hart stops before the store; GDB steps over it and then reads the word.
        expect("pc after the store", reg("pc"), SYM["ret_h0"] + 16)
        expect("the new value is s2", v, reg("s2"))
        if prev is not None:
            expect("the counter went up by one", v, prev + 1)
        prev = v
    cmd("delete")
    cmd(f"rwatch *(unsigned int *)0x{poke:x}")
    for i in range(2):
        cont(gdb.BP_READ_WATCHPOINT)
    cmd("delete")
    cmd(f"awatch *(unsigned int *)0x{echo:x}")
    cont(gdb.BP_ACCESS_WATCHPOINT)
    expect("ECHO = ~POKE", rd(echo), rd(poke) ^ 0xFFFFFFFF)


main("GDB04", body)
