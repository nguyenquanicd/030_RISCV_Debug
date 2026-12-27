# OCD02: halt, registers, resume on each hart while the other hart runs
main OCD02 {
    foreach h {0 1} {
        set o [expr {1 - $h}]
        hlt $h
        lassign [counts $h $h] a b
        expect "counter of halted hart $h stops" $b $a
        lassign [counts $o $h] a b
        check "hart $o keeps running ($a -> $b)" [expr {$b > $a}]
        echo [capture reg]
        for {set i 5} {$i < 32} {incr i} { set old($i) [rg [xn $i]] }
        for {set i 5} {$i < 32} {incr i} { wg [xn $i] [expr {(0x9E3779B1 * ($i + 32 * $h)) & 0xFFFFFFFF}] }
        for {set i 5} {$i < 32} {incr i} {
            expect "hart $h x$i" [rg [xn $i]] [expr {(0x9E3779B1 * ($i + 32 * $h)) & 0xFFFFFFFF}]
        }
        for {set i 5} {$i < 32} {incr i} { wg [xn $i] $old($i) }
        set c0 [rd [fld $h CNT]]
        run $h
        hlt $o
        lassign [counts $h $o] a b
        check "hart $h counts again after resume ($c0 -> $a -> $b)" [expr {$a > $c0 && $b > $a}]
        run $o
    }
    finish
}
