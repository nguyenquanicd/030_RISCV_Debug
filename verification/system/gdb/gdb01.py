# GDB01: attach, registers, memory, disassembly, detach
import os, sys
sys.path.insert(0, os.environ["GDB_DIR"])
from gdb_lib import *


def body():
    out = cmd("info registers")
    check("info registers lists pc and s3", " pc " in out.replace("\n", " ") and "s3" in out)
    check("pc is inside the program", 0x80000000 <= reg("pc") < 0x80010000)
    expect("s3", reg("s3"), 0x5EED0000)
    expect("mhartid", reg("mhartid"), 0)
    expect("misa", reg("misa"), rd(fld(0, "MISA")))
    old = reg("t6")
    gdb.execute("set $t6 = 0x12345678")
    gdb.execute("maintenance flush register-cache")
    expect("t6 after a write", reg("t6"), 0x12345678)
    gdb.execute(f"set $t6 = 0x{old:x}")
    a = SYM["D0"] + 0x1000
    for i in range(8):
        wr(a + 4 * i, 0xA5A50000 + i)
    gdb.execute("maintenance flush dcache")
    for i in range(8):
        expect(f"memory word {i}", rd(a + 4 * i), 0xA5A50000 + i)
    gdb.execute(f"set var *(unsigned char *)0x{a + 1:x} = 0x5a")
    expect("byte write", rd(a), 0xA5A55A00)
    out = cmd("x/4i fn_h0")
    check("GDB shows the symbol", "<fn_h0>" in out)
    check("x/i shows addi s5,s5,1 and the return", "addi" in out and "s5" in out and "ret" in out)
    expect("mhartid of the other hart, from memory", rd(fld(1, "MHARTID")), 1)


main("GDB01", body)
