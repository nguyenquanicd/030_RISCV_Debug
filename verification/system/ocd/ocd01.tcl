# OCD01: connection, IDCODE, examination of both harts
main OCD01 {
    set sc [capture scan_chain]; echo $sc
    check "IDCODE in the scan chain" [string match -nocase "*0x12345a1f*" $sc]
    echo [capture targets]
    set s [expr {[riscv dmi_read 0x11]}]
    expect "dmstatus.version" [expr {$s & 0xF}] 3
    expect "dmstatus.authenticated" [expr {($s >> 7) & 1}] 1
    expect "dmstatus.hasresethaltreq" [expr {($s >> 5) & 1}] 1
    foreach h {0 1} {
        check "hart $h examined" [rv.h$h was_examined]
        hlt $h
        set m [rg misa]
        say "hart $h misa [format 0x%08x $m]"
        expect "hart $h misa.MXL (XLEN 32)" [expr {($m >> 30) & 3}] 1
        expect "hart $h misa seen by the application" [rd [fld $h MISA]] $m
        expect "hart $h mhartid" [rg mhartid] $h
        expect "hart $h mhartid seen by the application" [rd [fld $h MHARTID]] $h
        run $h
    }
    finish
}
