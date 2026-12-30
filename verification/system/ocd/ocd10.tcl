# OCD10: trigger registers (Sdtrig): legal values, ownership by the debugger, no match in Debug Mode
proc tw {i t1 t2} { wg tselect $i; wg tdata1 0; wg tdata2 $t2; wg tdata1 $t1 }
# Runs the instructions words (ending with ebreak) in M-mode at 0x80060000.
proc mcode {words} {
    write_memory 0x80060000 32 $words
    wg pc 0x80060000
    resume
    wait_halt 60000
    expect "the code ended at its ebreak" [rg pc] [expr {0x80060000 + 4 * ([llength $words] - 1)}]
}
main OCD10 {
    hlt 0
    set pc0 [rg pc]
    set t00 [rg t0]
    expect "tinfo" [rg tinfo] 0x01008040
    for {set i 0} {$i < 4} {incr i} { wg tselect $i; expect "tselect" [rg tselect] $i }
    wg tselect 4
    check "tselect of a trigger that does not exist is not kept" [expr {[rg tselect] != 4}]
    # Legal values: a type that is not built and type 0 make the trigger idle (type 6, nothing enabled: OpenOCD
    # 0.12.0 needs a known type), options that are not built read 0.
    for {set i 0} {$i < 4} {incr i} {
        wg tselect $i
        wg tdata1 0x68001044
        expect "trigger $i: execute, action 1" [rg tdata1] 0x68001044
        wg tdata1 0x28001044
        expect "trigger $i: type 2 is not built" [rg tdata1] 0x68000000
        wg tdata1 0x68001044
        wg tdata1 0
        expect "trigger $i: type 0 makes it idle" [rg tdata1] 0x60000000
        wg tdata1 0xF0001044
        expect "trigger $i: type 15 is kept" [rg tdata1] 0xF0000000
        wg tdata1 0
    }
    wg tdata1 0x68231944
    expect "select, size, chain and match read 0" [rg tdata1] 0x68001044
    # Ownership: M-mode cannot change a trigger with dmode = 1 and cannot select action 1.
    tw 1 0x68001044 $SYM(fn_h0)
    mcode {0x7a101073 0x7a201073 0x00100073}
    wg tselect 1
    expect "tdata1 of the debugger is kept" [rg tdata1] 0x68001044
    expect "tdata2 of the debugger is kept" [rg tdata2] $SYM(fn_h0)
    tw 2 0 0
    wg t0 0x68001044
    mcode {0x7a129073 0x00100073}
    expect "M-mode gets dmode 0 and action 0" [rg tdata1] 0x60000044
    # Debug Mode: the accesses of the debugger do not fire a load and store trigger.
    set a [expr {$SYM(D0) + 0x1000}]
    tw 2 0x68001043 $a
    foreach m {progbuf abstract} {
        riscv set_mem_access $m
        set v [expr {$m eq "progbuf" ? 0x11223344 : 0x55667788}]
        write_memory $a 32 $v
        expect "watched word through $m" [rd $a] $v
    }
    for {set i 0} {$i < 4} {incr i} { wg tselect $i; wg tdata1 0 }
    wg t0 $t00
    wg pc $pc0
    run 0
    finish
}
