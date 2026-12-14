"""Assemble the 32-word debug ROM of m_rvdbg_dm_mem (DEC-024, DEC-028) and print the words.

ROM contract: at entry s0 is kept in dscratch1 and s1 in dscratch0; the exception entry saves
nothing (the copies of the last entry stay valid); the GOING and RESUMING paths restore both.
Words marked ADDI are 'addi s1, s1, -(PARA_HARTID_BASE[4:0])' and are built from the parameter.
"""
S0, S1, X0 = 8, 9, 0
DSCRATCH0, DSCRATCH1, MHARTID = 0x7B2, 0x7B3, 0xF14
def i_type(imm, rs1, f3, rd, op): return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op
def s_type(imm, rs2, rs1, f3, op): return (((imm >> 5) & 0x7F) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | op
def b_type(off, rs2, rs1, f3):
    o = off & 0x1FFF
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (((o >> 1) & 0xF) << 8) | (((o >> 11) & 1) << 7) | 0x63
def jal(off, rd=0):
    o = off & 0x1FFFFF
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3FF) << 21) | (((o >> 11) & 1) << 20) | (((o >> 12) & 0xFF) << 12) | (rd << 7) | 0x6F
csrw = lambda c, r: i_type(c, r, 1, X0, 0x73)
csrr = lambda r, c: i_type(c, X0, 2, r, 0x73)
sw = lambda r, a: s_type(a, r, X0, 2, 0x23)
idx = [csrr(S1, MHARTID), ('ADDI',), i_type(31, S1, 7, S1, 0x13)]
EBREAK = 0x00100073
prog = {}
def put(a, words):
    for w in words:
        prog[a] = w; a += 4
put(0x800, [csrw(DSCRATCH1, S0), jal(0x81C - 0x804)])                       # halt entry
put(0x808, idx + [sw(S1, 0x10C), jal(0x820 - 0x818)])                        # exception entry
put(0x81C, [csrw(DSCRATCH0, S1), 0x0FF0000F] + idx + [sw(S1, 0x100)])         # save s1, fence, HALTED
put(0x834, [i_type(0x400, S1, 4, S0, 0x03), b_type(-4, X0, S0, 0),            # park loop
            i_type(1, S0, 7, S0, 0x13), b_type(0x854 - 0x840, X0, S0, 1)])
put(0x844, [sw(S1, 0x108), csrr(S0, DSCRATCH1), csrr(S1, DSCRATCH0), 0x7B200073])  # resume
put(0x854, [sw(S1, 0x104), csrr(S0, DSCRATCH1), csrr(S1, DSCRATCH0),
            i_type(0x300, X0, 0, X0, 0x67)])                                  # going
for a in range(0x864, 0x880, 4):
    prog[a] = EBREAK
assert sorted(prog) == list(range(0x800, 0x880, 4)), sorted(prog)
if __name__ == '__main__':
    for a in sorted(prog):
        w = prog[a]
        print('%03X %s' % (a, 'ADDI' if isinstance(w, tuple) else '%08X' % w))
