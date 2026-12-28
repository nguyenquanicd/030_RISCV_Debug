# OCD09: single step of atomic and cache-block instructions and of the stores next to them
main OCD09 {
    foreach h {0 1} {
        hlt $h
        set back [rg pc]
        set old [rg t0]
        set a [expr {$SYM(D$h) + 0x40}]; set c [expr {$SYM(D$h) + 0x80}]
        wg pc $SYM(stp_h$h)
        for {set pc $SYM(stp_h$h)} {$pc < $SYM(stpend_h$h)} {} {
            step
            incr pc 4
            expect "hart $h step to [format 0x%x $pc]" [rg pc] $pc
            expect "hart $h dcsr.cause" [expr {([rg dcsr] >> 6) & 7}] 4
            if {$pc == $SYM(amo_h$h)} { expect "hart $h sw" [rd $a] 5 }
            if {$pc == $SYM(amo_h$h) + 4} {
                expect "hart $h amoadd.w result" [rg t4] 5
                expect "hart $h amoadd.w memory" [rd $a] 10
            }
            if {$pc == $SYM(amo_h$h) + 8} { expect "hart $h lr.w" [rg t5] 10 }
            if {$pc == $SYM(amo_h$h) + 12} {
                set f [rg t6]
                check "hart $h sc.w result is 0 or 1" [expr {$f == 0 || $f == 1}]
                expect "hart $h sc.w memory" [rd $a] [expr {$f ? 10 : 5}]
            }
            set k [expr {($pc - $SYM(cbo_h$h)) / 4}]
            if {$k == 1} { expect "hart $h sw before cbo.clean" [rd $c] 5 }
            if {$k == 3} { expect "hart $h lw after cbo.clean" [rg t4] 5 }
            if {$k == 4} { expect "hart $h sw before cbo.flush" [rd $c] $a }
            if {$k == 6} { expect "hart $h lw after cbo.flush" [rg t5] $a }
            if {$k == 8} { expect "hart $h lw after cbo.inval" [rg t0] $a }
        }
        expect "hart $h all instructions stepped" $k 8
        wg t0 $old
        wg pc $back
    }
    finish
}
