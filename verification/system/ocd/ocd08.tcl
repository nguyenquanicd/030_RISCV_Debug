# OCD08: refused requests; the debugger must stay usable
proc usable {h} { hlt $h; set v [rg s3]; expect "hart $h s3" $v [expr {0x5EED0000 + $h}]; run $h; hlt $h }
main OCD08 {
    hlt 0
    if {$::env(OCD_SDTRIG)} {
        # The CPU has four triggers: four hardware breakpoints work, the fifth is refused.
        foreach n {fn_h0 stp_h0 amo_h0 cbo_h0} { bp $SYM($n) 4 hw }
        must_fail "fifth hardware breakpoint" { bp $SYM(stpend_h0) 4 hw }
        resume
        wait_halt 60000
        expect "pc at the hardware breakpoint" [rg pc] $SYM(fn_h0)
        expect "dcsr.cause" [expr {([rg dcsr] >> 6) & 7}] 2
        rbp all
    } else {
        must_fail "hardware breakpoint without triggers" { bp $SYM(fn_h0) 4 hw }
    }
    usable 0
    must_fail "CSR that does not exist" { rg csr2303 }
    usable 0
    foreach m {abstract progbuf} {
        riscv set_mem_access $m
        must_fail "read of an address without a device ($m)" { read_memory 0x40000000 32 1 }
        usable 0
    }
    finish
}
