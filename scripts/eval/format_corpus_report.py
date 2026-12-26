#!/usr/bin/env python3
"""format_corpus_report.py — builds the matrix of docs/evidence/format-coverage-2026-12-21 from FormatCorpusTests output.

Input: the test console logs (lines starting "FMTCORPUS {"), later runs winning per file, e.g.
  python3 scripts/eval/format_corpus_report.py <log> [<log> ...]
Writes docs/evidence/format-coverage-2026-12-21/rows.json (local paths removed) and matrix.md.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "docs", "evidence", "format-coverage-2026-12-21")


def clean(v):
    if isinstance(v, str):
        v = re.sub(r"file:///Users/[^\s\"',)]+/(?=[^/\s\"',)]+)", "file:///<staging>/", v)
        return re.sub(r"/Users/[^\s\"',)]+/", "<path>/", v)
    if isinstance(v, list):
        return [clean(x) for x in v]
    if isinstance(v, dict):
        return {k: clean(x) for k, x in v.items()}
    return v


def main(logs):
    rows = {}
    for log in logs:
        for line in open(log, encoding="utf-8", errors="replace"):
            s = line.strip()
            if s.startswith("FMTCORPUS {"):
                r = json.loads(s[len("FMTCORPUS "):])
                rows[r["file"]] = clean(r)
    os.makedirs(OUT, exist_ok=True)
    ordered = sorted(rows.values(), key=lambda r: (r["format"], r["country"], r["file"]))
    json.dump(ordered, open(os.path.join(OUT, "rows.json"), "w"), ensure_ascii=False, indent=1)

    def frac(d, keys):
        if not keys:
            return "—"
        return f"{sum(1 for k in keys if d.get(k))}/{len(keys)}"

    lines = ["| File | Format | Ctry | Variant | Read (status) | Keys in text | Keys by search | No case country (D2 b) | Human prompted — how | Import receipt | Phone reader |",
             "|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in ordered:
        keys = r["keys"]
        children = r.get("children") or []
        status = "FAILED" if r.get("status") == "failed" else ("timed out" if r.get("timedOut") else f"read, {r['chunks']} chunk(s)")
        if r.get("status") != "failed" and r["chunks"] == 0:
            status = "no text"
        if children:
            status += f"; {len(children)} part(s) read as own documents"
        prompts = []
        if r.get("reviewRows"):
            wrong = r.get("reviewWrongLanguage") or 0
            prompts.append(f"Scan readings to check: {len(r['reviewRows'])} row(s)" + (f", {wrong} flagged possibly wrong language" if wrong else ""))
        if r.get("protectedMembers"):
            prompts.append("Needs attention (inside the archive): " + ", ".join(r["protectedMembers"]))
        if r.get("needsAttention"):
            kind = f" ({r['failureKind']})" if r.get("failureKind") else ""
            prompts.append(f"Needs attention{kind}: “{r.get('needsAttentionReason')}” [{', '.join(r.get('needsAttentionActions', []))}]")
        stage = r.get("intakeStage") or ""
        if stage and stage != "Read":
            prompts.append(f"case list: “{stage}”")
        if not prompts:
            prompts.append("none")
        receipt = r.get("receiptOutcome") or "—"
        if r.get("receiptAttentionPages"):
            ap = r["receiptAttentionPages"]
            receipt += " (" + ", ".join(ap[:3]) + (f" +{len(ap) - 3}" if len(ap) > 3 else "") + ")"
        elif r.get("receiptReason") and receipt != "fullyRead":
            receipt += f" (“{r['receiptReason'][:60]}”)"
        # After the fixes: the same file in a case with no country (older rows: the language-set remedy).
        nc = r.get("noCountryKeyInText") or r.get("remedyKeyInText")
        remedy = frac(nc, keys) if nc else ""
        phone = "; ".join(x.split(" segs")[0] for x in r.get("phoneResults", []))[:60]
        pk = frac(r.get("phoneKeyInText", {}), keys)
        lines.append(f"| {r['file']} | {r['format']} | {r['country']} | {r['variant']} | {status} | {frac(r.get('keyInText', {}), keys)} | "
                     f"{frac(r.get('keyFTS', {}), keys)} | {remedy} | {'; '.join(prompts)} | {receipt} | {phone} ({pk}) |")
    open(os.path.join(OUT, "matrix.md"), "w").write("\n".join(lines) + "\n")
    print(f"{len(ordered)} rows -> {OUT}")


if __name__ == "__main__":
    main(sys.argv[1:])
