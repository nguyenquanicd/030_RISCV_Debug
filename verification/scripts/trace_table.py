#!/usr/bin/env python3
"""Print the requirement -> testcase traceability table of dv_spec.md section 2.6 from the
'// Spec   :' header lines of tb/tb_rvdbg_tests.svh. Ranges such as REQ-FUNC-005..009 are expanded.

Usage: python scripts/trace_table.py [--results dv_spec.md]  (reads the run table of Appendix B)
"""
import argparse
import re
from collections import defaultdict
from pathlib import Path

VER = Path(__file__).resolve().parents[1]


def expand(tok):
    m = re.match(r"(REQ-[A-Z]+-)(\d{3})\.\.(\d{3})$", tok)
    if m:
        return ["%s%03d" % (m.group(1), n) for n in range(int(m.group(2)), int(m.group(3)) + 1)]
    return [tok] if re.match(r"REQ-[A-Z]+-\d{3}$", tok) else []


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", default=str(VER / "dv_spec.md"))
    a = ap.parse_args()
    text = (VER / "tb" / "tb_rvdbg_tests.svh").read_text(encoding="utf-8")
    req = defaultdict(list)
    for tc, spec in re.findall(r"// (TC\d\d) .*?\n(?:.*\n)*?\s*// Spec\s*:\s*(.*)", text):
        for tok in re.split(r"[,\s()]+", spec):
            for r in expand(tok):
                if tc not in req[r]:
                    req[r].append(tc)
    res = {}
    p = Path(a.results)
    if p.exists():
        for row in p.read_text(encoding="utf-8").splitlines():
            c = [x.strip() for x in row.split("|")]
            if len(c) > 5 and c[2] in ("syn", "meta") and re.match(r"TC\d\d", c[3]):
                res.setdefault(c[3], set()).add(c[5])
    print("| Requirement | Testcases | Latest result |")
    print("|---|---|---|")
    for r in sorted(req):
        st = sorted({x for tc in req[r] for x in res.get(tc, {"not run"})})
        print("| %s | %s | %s |" % (r, ", ".join(req[r]), "/".join(st)))


if __name__ == "__main__":
    main()
