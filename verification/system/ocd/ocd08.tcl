# OCD08: refused requests; the debugger must stay usable
proc usable {h} { hlt $h; set v [rg s3]; expect "hart $h s3" $v [expr {0x5EED0000 + $h}]; run $h; hlt $h }
main OCD08 {
    hlt 0
    must_fail "hardware breakpoint without triggers" { bp $SYM(fn_h0) 4 hw }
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
