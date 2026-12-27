# Helpers of the OpenOCD tests. A wrong value raises a Tcl error, which ends the test with FAIL.
set checks 0
proc say {msg} { echo "TEST $msg" }
proc expect {what got want} {
    global checks
    if {$got != $want} { error "$what: got [format 0x%x $got], expected [format 0x%x $want]" }
    incr checks
}
proc check {what cond} {
    global checks
    if {!$cond} { error "$what" }
    incr checks
}
proc must_fail {what script} {
    global checks
    if {![catch {uplevel 1 $script} msg]} { error "$what: no error reported" }
    say "$what: refused as expected ($msg)"
    incr checks
}
proc sel {h} { targets rv.h$h }
# Background polling is off, so every state is read from the hart, not from the memory of OpenOCD.
proc st {h} { rv.h$h arp_poll; return [rv.h$h curstate] }
# OpenOCD 0.12.0 lists x1-x31 under their ABI names only.
set ABI {zero ra sp gp tp t0 t1 t2 fp s1 a0 a1 a2 a3 a4 a5 a6 a7 s2 s3 s4 s5 s6 s7 s8 s9 s10 s11 t3 t4 t5 t6}
proc xn {i} { global ABI; return [lindex $ABI $i] }
proc hlt {h} { sel $h; halt 60000; check "hart $h is halted" [expr {[st $h] eq "halted"}] }
proc run {h} { sel $h; resume; check "hart $h is running" [expr {[st $h] eq "running"}] }
proc rg {n} { return [expr {[dict get [get_reg -force $n] $n]}] }
proc wg {n v} { set_reg [dict create $n $v] }
proc rd {a {w 32}} { return [expr {[lindex [read_memory $a $w 1] 0]}] }
proc fld {h name} {
    global SYM
    set off [dict get {CNT 0 POKE 4 ECHO 8 GO 12 MISA 16 MHARTID 20} $name]
    return [expr {$SYM(D$h) + $off}]
}
# Both harts halted: a counter of a running hart is read through the other hart.
proc counts {h via} { sel $via; set a [rd [fld $h CNT]]; set b [rd [fld $h CNT]]; return [list $a $b] }
# Ends the application: its own checks prove that no register or instruction was damaged.
proc finish {} {
    foreach h {0 1} {
        sel $h
        if {[st $h] ne "halted"} { hlt $h }
        mww [fld $h GO] [expr {0xC0DE0000 + $h}]
        run $h
    }
}
proc main {name body} {
    global checks
    if {[catch {init; poll off; uplevel #0 $body} msg]} {
        echo "OCD_RESULT FAIL $name: $msg"
        shutdown error
    } else {
        echo "OCD_RESULT PASS $name: $checks checks"
        shutdown
    }
}
