# OCD07: both harts as one SMP group
main OCD07 {
    foreach i {1 2 3} {
        sel 0; halt 60000
        foreach h {0 1} { check "round $i: hart $h halted by one command" [expr {[st $h] eq "halted"}] }
        foreach h {0 1} { lassign [counts $h $h] a$h b$h; expect "round $i: hart $h stands" [set b$h] [set a$h] }
        resume
        foreach h {0 1} { check "round $i: hart $h resumed by one command" [expr {[st $h] eq "running"}] }
        sel 1; halt 60000
        foreach h {0 1} {
            lassign [counts $h $h] c d
            check "round $i: hart $h ran ([set b$h] -> $c)" [expr {$c > [set b$h]}]
        }
        sel 1; resume
    }
    sel 0; halt 60000
    foreach h {0 1} { sel $h; mww [fld $h GO] [expr {0xC0DE0000 + $h}] }
    sel 0; resume
}
