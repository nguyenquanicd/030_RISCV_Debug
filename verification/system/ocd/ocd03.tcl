# OCD03: memory access with both methods and all sizes
main OCD03 {
    set buf 0x80030000
    hlt 0
    set k 0
    foreach w {abstract progbuf} {
        foreach r {abstract progbuf} {
            incr k
            set a [expr {$buf + 0x100 * $k}]
            riscv set_mem_access $w
            mww $a 0x11223344
            mww [expr {$a + 4}] [expr {0xA5A50000 + $k}]
            mwh [expr {$a + 2}] 0xBEEF
            mwb [expr {$a + 1}] 0x5A
            set d {}
            for {set i 0} {$i < 16} {incr i} { lappend d [expr {(0x01010101 * $i + 0xF0E0D0C0 * $k) & 0xFFFFFFFF}] }
            write_memory [expr {$a + 0x20}] 32 $d
            riscv set_mem_access $r
            expect "$w/$r word" [rd $a] 0xBEEF5A44
            expect "$w/$r next word" [rd [expr {$a + 4}]] [expr {0xA5A50000 + $k}]
            expect "$w/$r half 0" [rd $a 16] 0x5A44
            expect "$w/$r half 2" [rd [expr {$a + 2}] 16] 0xBEEF
            foreach {off v} {0 0x44 1 0x5A 2 0xEF 3 0xBE} { expect "$w/$r byte $off" [rd [expr {$a + $off}] 8] $v }
            set i 0
            foreach v [read_memory [expr {$a + 0x20}] 32 16] { expect "$w/$r block word $i" [expr {$v}] [lindex $d $i]; incr i }
        }
    }
    echo [capture "mdw $a 4"]; echo [capture "mdh $a 4"]; echo [capture "mdb $a 8"]
    foreach w {abstract progbuf} v {0x12345678 0xCAFE0BAD} {
        riscv set_mem_access $w
        mww [fld 0 POKE] $v
        run 0; hlt 1
        lassign [counts 0 1] c0 c1
        while {$c1 < $c0 + 3} { set c1 [rd [fld 0 CNT]] }
        expect "application answer to $w write" [rd [fld 0 ECHO]] [expr {~$v & 0xFFFFFFFF}]
        run 1; hlt 0
    }
    finish
}
