# OCD06: reset halt and reset run through ndmreset
main OCD06 {
    foreach h {0 1} { hlt $h; run $h }
    reset halt
    foreach h {0 1} {
        sel $h
        check "hart $h halted after reset halt" [expr {[st $h] eq "halted"}]
        expect "hart $h pc after reset halt" [rg pc] 0x80000000
        expect "dmactive kept" [expr {[riscv dmi_read 0x10] & 1}] 1
    }
    foreach h {0 1} { run $h }
    hlt 0
    lassign [counts 1 0] a b
    check "application runs after reset halt ($a -> $b)" [expr {$b > $a}]
    run 0
    reset run
    hlt 0
    lassign [counts 1 0] a b
    check "application runs after reset run ($a -> $b)" [expr {$b > $a}]
    finish
}
