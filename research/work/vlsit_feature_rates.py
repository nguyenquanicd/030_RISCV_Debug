"""Compute corpus occurrence rates per feature from the evidence CSVs.

Rules (vlsit_research_method.md, R-010, R-011):
- product families D01..D10: n = P, N = P + A (NR/AMB/na are not assessable)
- papers: unique works only (P10 is a duplicate of P07); n = P, N = papers analysed
- RTL repositories: own implementation only; rows whose notes say "inherited" are
  excluded from n and N so a reused Debug Module is counted once (R-006)
Usage: python vlsit_feature_rates.py  (run from this folder)
"""
import csv
import collections
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
FEATS = [f"F{i:02d}" for i in range(1, 30)]
DUP_PAPERS = {"P10"}


def load(name):
    with open(HERE / name, encoding="utf-8", newline="") as fh:
        return list(csv.DictReader(fh))


def main():
    ds = load("evidence_ds_a.csv") + load("evidence_ds_b.csv")
    papers = [r for r in load("evidence_papers.csv") if r["source_id"] not in DUP_PAPERS]
    repos = load("evidence_repos.csv")
    n_papers = len({r["source_id"] for r in papers})

    out = []
    for f in FEATS:
        row = {"feature_id": f}
        c = collections.Counter(r["status"].strip() for r in ds if r["feature_id"] == f)
        row["prod_n"], row["prod_N"] = c["P"], c["P"] + c["A"]
        row["prod_unassessable"] = sum(v for k, v in c.items() if k not in ("P", "A"))
        pc = collections.Counter(r["status"].strip() for r in papers if r["feature_id"] == f)
        row["paper_n"], row["paper_N"], row["paper_amb"] = pc["P"], n_papers, pc["AMB"]
        own = [r for r in repos if r["feature_id"] == f and "inherit" not in r["notes"].lower()]
        rc = collections.Counter(r["status"].strip() for r in own)
        row["repo_n"], row["repo_N"] = rc["P"], rc["P"] + rc["A"]
        row["repo_inherited"] = sum(1 for r in repos if r["feature_id"] == f and "inherit" in r["notes"].lower())
        row["repo_unassessable"] = sum(v for k, v in rc.items() if k not in ("P", "A"))
        out.append(row)

    def pct(n, d):
        return f"{n}/{d} ({round(100 * n / d)}%)" if d else f"{n}/0 (n/a)"

    out.sort(key=lambda r: (-(r["prod_n"] / r["prod_N"] if r["prod_N"] else -1), -r["prod_N"], r["feature_id"]))
    with open(HERE / "feature_rates.csv", "w", encoding="utf-8", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=list(out[0].keys()))
        w.writeheader()
        w.writerows(out)
    for r in out:
        print(r["feature_id"], pct(r["prod_n"], r["prod_N"]), "unass", r["prod_unassessable"], "|",
              pct(r["paper_n"], r["paper_N"]), "amb", r["paper_amb"], "|",
              pct(r["repo_n"], r["repo_N"]), "inh", r["repo_inherited"], "unass", r["repo_unassessable"])


if __name__ == "__main__":
    main()
