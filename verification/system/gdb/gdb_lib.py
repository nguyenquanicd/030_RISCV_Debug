"""Helpers of the GDB tests; runs inside GDB (its Python). A failed check raises and ends the test with FAIL."""
import os
import traceback

import gdb

SYM = {}
with open(os.path.join(os.environ["GDB_RUN"], "sym.txt")) as f:
    for line in f:
        _, name, val = line.split()
        SYM[name] = int(val, 16)
FLD = {"CNT": 0, "POKE": 4, "ECHO": 8, "GO": 12, "MISA": 16, "MHARTID": 20}
checks = 0


def cmd(text):
    out = gdb.execute(text, to_string=True)
    print(f"(gdb) {text}\n{out.rstrip()}", flush=True)
    return out


stops = []                                          # stops since the last cont(): types of the breakpoints that hit


def on_stop(event):                                 # a temporary breakpoint exists only until the event is over
    stops.append({b.type for b in event.breakpoints} if isinstance(event, gdb.BreakpointEvent) else set())


gdb.events.stop.connect(on_stop)


def cont(kind=None):
    """Continue until the next stop. kind: the type of breakpoint (gdb.BP_...) that must be the reason."""
    stops.clear()
    cmd("continue")
    check("the target stopped once", len(stops) == 1)
    if kind is not None:
        check(f"breakpoint types {stops[0]}, expected {kind}", stops[0] == {kind})


def check(what, cond):
    global checks
    if not cond:
        raise RuntimeError(what)
    checks += 1


def expect(what, got, want):
    check(f"{what}: got 0x{got:x}, expected 0x{want:x}", got == want)


def reg(name):
    return int(gdb.parse_and_eval(f"(unsigned int)${name}"))


def fld(h, name):
    return SYM[f"D{h}"] + FLD[name]


def rd(addr):
    return int(gdb.parse_and_eval(f"*(unsigned int *)0x{addr:x}"))


def wr(addr, val):
    gdb.execute(f"set var *(unsigned int *)0x{addr:x} = 0x{val:x}")


def connect():
    for c in ("set pagination off", "set confirm off", "set architecture riscv:rv32", "set remotetimeout 600",
              "set tcp connect-timeout 120", "set breakpoint auto-hw off"):
        gdb.execute(c)
    cmd("file program.elf")
    cmd(f"target extended-remote 127.0.0.1:{os.environ['GDB_PORT']}")


def finish():
    """Ends the application of both harts; its own checks prove that no register or instruction was damaged."""
    gdb.execute("delete")
    for h in (0, 1):
        wr(fld(h, "GO"), 0xC0DE0000 + h)
    cmd("detach")


def main(name, body):
    try:
        connect()
        body()
        finish()
        print(f"GDB_RESULT PASS {name}: {checks} checks", flush=True)
        gdb.execute("quit 0")
    except (RuntimeError, gdb.error, ValueError) as e:
        traceback.print_exc()
        print(f"GDB_RESULT FAIL {name}: {e}", flush=True)
        gdb.execute("quit 1")
