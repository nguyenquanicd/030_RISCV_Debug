# OCD05: load_image, verify_image, start of a loaded program
main OCD05 {
    set img 0x80040000; set prog 0x80050000
    hlt 0
    load_image $::env(OCD_RUN)/random.bin $img bin
    verify_image $::env(OCD_RUN)/random.bin $img bin
    incr checks
    set a [expr {$img + 1337}]
    mwb $a [expr {[rd $a 8] ^ 0x10}]
    must_fail "verify_image with one changed byte" { verify_image $::env(OCD_RUN)/random.bin $img bin }
    load_image $::env(OCD_RUN)/prog.bin $prog bin
    verify_image $::env(OCD_RUN)/prog.bin $prog bin
    incr checks
    foreach r {pc a0 a1 a2} { set old($r) [rg $r] }
    resume $prog
    wait_halt 60000
    expect "loaded program stops at its ebreak" [rg pc] [expr {$prog + $SYM(prog_ebreak)}]
    expect "result of the loaded program" [rd [expr {$prog + 0x400}]] $SYM(prog_result)
    foreach r {pc a0 a1 a2} { wg $r $old($r) }
    finish
}
