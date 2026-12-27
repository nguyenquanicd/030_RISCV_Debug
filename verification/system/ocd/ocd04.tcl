# OCD04: software breakpoint and single step on each hart
main OCD04 {
    foreach h {0 1} {
        hlt $h
        set loop $SYM(loop_h$h); set fn $SYM(fn_h$h); set ret $SYM(ret_h$h)
        bp $loop 4
        resume; wait_halt 60000
        expect "hart $h stops at the loop breakpoint" [rg pc] $loop
        rbp $loop
        expect "instruction restored" [rd $loop] $SYM(ins_loop_h$h)
        set poke [expr {0x0FF1CE00 + $h}]
        mww [fld $h POKE] $poke
        set seq [list $loop [expr {$loop + 4}] [expr {$loop + 8}] $fn [expr {$fn + 4}]]
        for {set i 0} {$i < 6} {incr i} { lappend seq [expr {$ret + 4 * $i}] }
        lappend seq $loop
        for {set i 1} {$i < [llength $seq]} {incr i} {
            step
            expect "hart $h step $i" [rg pc] [lindex $seq $i]
            # A store is complete when its step ends, and the next store has not started.
            if {$i == 8} {
                expect "hart $h first store stepped" [rd [fld $h ECHO]] [expr {~$poke & 0xFFFFFFFF}]
                expect "hart $h second store not started" [rd [fld $h CNT]] [expr {[rg s2] - 1}]
            }
            if {$i == 9} { expect "hart $h second store stepped" [rd [fld $h CNT]] [rg s2] }
        }
        bp $fn 4
        set s5 [rg s5]
        for {set i 0} {$i < 4} {incr i} {
            # OpenOCD 0.12.0 does not step over a software breakpoint in "resume"; do it as GDB does.
            if {$i > 0} {
                resume; wait_halt 60000
                expect "hart $h stops again at the breakpoint it is on" [rg pc] $fn
                rbp $fn; step; bp $fn 4
                expect "hart $h step over the breakpoint" [rg pc] [expr {$fn + 4}]
            }
            resume; wait_halt 60000
            expect "hart $h breakpoint hit $i" [rg pc] $fn
            expect "hart $h passes at hit $i" [rg s5] [expr {$s5 + $i}]
            expect "hart $h dcsr.cause" [expr {([rg dcsr] >> 6) & 7}] 1
        }
        rbp $fn
        # Step over the stores to the signature device: the testbench reports a lost or repeated store.
        set end $SYM(end_h$h)
        bp $end 4
        mww [fld $h GO] [expr {0xC0DE0000 + $h}]
        resume; wait_halt 60000
        expect "hart $h leaves the loop" [rg pc] $end
        rbp $end
        for {set i 1} {$i <= 6} {incr i} { step; expect "hart $h final step $i" [rg pc] [expr {$end + 4 * $i}] }
        run $h
    }
}
