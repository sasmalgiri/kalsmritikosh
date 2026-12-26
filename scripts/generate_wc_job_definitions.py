#!/usr/bin/env python3
"""CS1 (owner instructions 2026-12-10, Deep Engineering §1) — the Work Center job
catalogue generator.

Emits Kalsmritikosh/WorkCenter/WCJobDefinitionsData.swift: one EXPLICIT definition
per launchable persona job, with its stable job ID, documentation ID, operation IDs,
typed input keys, destination raw values, allowed choice IDs (stored values; display
text separate), dependencies (gates by operation ID), completion evidence and a
translation key for every user-visible string (English values as defaults).

Inputs (all checked in):
  docs/owner-instructions-2026-12-10/data/wc-job-workflows-en-baseline-1db4bcef.json
      the English compatibility fixture captured from the running code at 1db4bcef.
      Revision 1 of every job reproduces it exactly.
  docs/owner-instructions-2026-12-10/data/wc-job-corrections.json
      recorded corrections where the baseline was demonstrably wrong; each becomes
      a NEW revision (the old revision is kept so recorded runs reopen in order).
  docs/owner-instructions-2026-12-10/Persona_Job_Change_Matrix.csv
      the owner's 168-row matrix (left unchanged); a tracked copy with the added
      columns is written beside it.

Usage:
  python3 scripts/generate_wc_job_definitions.py [--validation "text"]
"""
import csv
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DATA = os.path.join(ROOT, "docs/owner-instructions-2026-12-10/data")
BASELINE = os.path.join(DATA, "wc-job-workflows-en-baseline-1db4bcef.json")
CORRECTIONS = os.path.join(DATA, "wc-job-corrections.json")
MATRIX = os.path.join(ROOT, "docs/owner-instructions-2026-12-10/Persona_Job_Change_Matrix.csv")
TRACKED = os.path.join(ROOT, "docs/owner-instructions-2026-12-10/Persona_Job_Change_Matrix_tracked.csv")
OUT = os.path.join(ROOT, "Kalsmritikosh/WorkCenter/WCJobDefinitionsData.swift")

PREVIOUS_STEP = "Complete the previous step first."
KINDS = {"text", "longText", "number", "choice", "bool", "date", "dateRange"}

keys_seen = {}


def text(key, english):
    """A display string: [translation key, English default]. One key never has two English values."""
    if key in keys_seen and keys_seen[key] != english:
        sys.exit(f"translation key {key} has two English values: {keys_seen[key]!r} / {english!r}")
    keys_seen[key] = english
    return [key, english]


def slug(label):
    s = re.sub(r"[^a-z0-9]+", "-", label.lower()).strip("-")
    return s or "choice"


# The profession names the person sees in the profession chooser (WorkProfile.title, table Shell). The baseline's
# definitionPersona was a code name ("Forensicaccountant", "Siu"); the Work Center shows the same words as the chooser.
PERSONA_TITLES = {
    "investigator": "Investigator", "lawyer": "Lawyer or litigation support", "journalist": "Journalist or fact-checker",
    "researcher": "Researcher", "siu": "Insurance investigator (SIU)", "forensicaccountant": "Forensic accountant",
    "compliance": "Compliance or HR", "genealogist": "Genealogist", "individual": "Someone sorting out their own matter",
    "contentcreator": "Writer or content creator",
}


def persona_key(app_id):
    return app_id.split(".")[-1]


def build_fields(prefix, fields, kind_of=lambda f: f["kind"]):
    out = []
    for f in fields:
        kind = kind_of(f)
        if kind not in KINDS:
            sys.exit(f"{prefix}: unknown field kind {kind!r}")
        fp = f"{prefix}.{f['key']}"
        spec = {
            "key": f["key"],
            "type": kind,
            "label": text(f"{fp}.label", f["label"]),
            "help": text(f"{fp}.help", f["help"]),
            "required": bool(f.get("required", False)),
        }
        if f.get("placeholder"):
            spec["placeholder"] = text(f"{fp}.placeholder", f["placeholder"])
        options = f.get("options") or []
        if options and kind != "choice":
            sys.exit(f"{fp}: options on a {kind} field")
        choices = []
        ids = set()
        for o in options:
            cid = slug(o)
            if cid in ids:
                sys.exit(f"{fp}: duplicate choice id {cid}")
            ids.add(cid)
            choices.append({"id": cid, "label": text(f"{fp}.choice.{cid}", o), "legacy": [o]})
        if choices:
            spec["choices"] = choices
        must = f.get("mustEqual")
        if must is not None:
            if kind == "choice":
                match = [c["id"] for c in choices if must in c["legacy"]]
                if len(match) != 1:
                    sys.exit(f"{fp}: mustEqual {must!r} is not one of the choices")
                spec["mustEqual"] = match[0]
            elif kind == "bool":
                if must not in ("Yes", "No"):
                    sys.exit(f"{fp}: bool mustEqual {must!r}")
                spec["mustEqual"] = must
            else:
                sys.exit(f"{fp}: mustEqual on a {kind} field")
        out.append(spec)
    return out


def completion(job_id, ops):
    posting = [o for o in ops if o.get("posts")]
    if posting:
        last = posting[-1]
        return {"kind": "document", "operation": last["id"], "docType": last["posts"]}
    return {"kind": "decision", "operation": ops[-1]["id"]}


def revision_from_baseline(job):
    """Revision 1: the baseline exactly, with stable IDs attached."""
    jid = job["jobID"]
    prefix = f"wc.{jid}"
    seq_to_id = {o["seq"]: f"{jid}.{o['key']}" for o in job["operations"]}
    if len(set(seq_to_id.values())) != len(seq_to_id):
        sys.exit(f"{jid}: duplicate operation key")
    ops = []
    for o in job["operations"]:
        op_prefix = f"{prefix}.{o['key']}"
        gates = []
        for i, g in enumerate(o["gates"]):
            reason = (text("wc.gate.previousStep", PREVIOUS_STEP) if g["reason"] == PREVIOUS_STEP
                      else text(f"{op_prefix}.gate{i}.reason", g["reason"]))
            spec = {"rule": g["rule"], "operation": seq_to_id[g["seq"]], "reason": reason}
            if g.get("key") is not None:
                spec["key"] = g["key"]
            if g.get("value") is not None:
                spec["value"] = g["value"]
            gates.append(spec)
        op = {
            "id": seq_to_id[o["seq"]],
            "key": o["key"],
            "title": text(f"{op_prefix}.title", o["title"]),
            "hint": text(f"{op_prefix}.hint", o["hint"]),
            "fields": build_fields(op_prefix, o["fields"]),
            "gates": gates,
        }
        if o.get("launchesSurface"):
            op["destination"] = o["launchesSurface"]
        if o.get("postsDocType"):
            op["posts"] = o["postsDocType"]
        ops.append(op)
    pk = persona_key(job["persona"])
    return {
        "revision": 1,
        "name": text(f"{prefix}.name", job["name"]),
        "persona": text(f"wc.persona.{pk}", PERSONA_TITLES.get(pk, job["definitionPersona"])),
        "purpose": text(f"{prefix}.purpose", job["purpose"]),
        "completion": completion(jid, ops),
        "operations": ops,
    }


def revision_from_correction(job, fix, name, persona):
    """A corrected revision, authored in the same shape as the hand-authored jobs:
    sequential gates; a required checkbox is an attestation (must be Yes)."""
    jid = job["jobID"]
    rev = fix["revision"]
    prefix = f"wc.{jid}.r{rev}"
    ops = []
    prev = None
    for s in fix["steps"]:
        op_prefix = f"{prefix}.{s['key']}"
        fields = []
        for f in s.get("fields", []):
            f = dict(f)
            if f["kind"] == "bool" and f.get("required") and f.get("mustEqual") is None:
                f["mustEqual"] = "Yes"
            fields.append(f)
        op = {
            "id": f"{jid}.{s['key']}",
            "key": s["key"],
            "title": text(f"{op_prefix}.title", s["title"]),
            "hint": text(f"{op_prefix}.hint", s["hint"]),
            "fields": build_fields(op_prefix, fields),
            "gates": ([] if prev is None else
                      [{"rule": "operationConfirmed", "operation": prev,
                        "reason": text("wc.gate.previousStep", PREVIOUS_STEP)}]),
        }
        if s.get("opens"):
            op["destination"] = s["opens"]
        if s.get("posts"):
            op["posts"] = s["posts"]
        ops.append(op)
        prev = op["id"]
    if len({o["id"] for o in ops}) != len(ops):
        sys.exit(f"{jid} r{rev}: duplicate operation key")
    return {
        "revision": rev,
        "name": name,
        "persona": persona,
        "purpose": text(f"{prefix}.purpose", fix["purpose"]),
        "completion": completion(jid, ops),
        "operations": ops,
        "correction": fix["reason"],
    }


def describe(rev):
    ops = rev["operations"]
    dests = "→".join(o.get("destination", "none") for o in ops)
    posts = ",".join(o["posts"] for o in ops if o.get("posts")) or "none"
    typed = sum(len(o["fields"]) for o in ops)
    gates = sum(1 for o in ops for g in o["gates"] if g["rule"] != "operationConfirmed")
    return f"{len(ops)} steps; opens {dests}; posts {posts}; {typed} typed fields; {gates} value gates"


def main():
    validation = "CS1 unit tests: see CS1_RESULT.md"
    if "--validation" in sys.argv:
        validation = sys.argv[sys.argv.index("--validation") + 1]
    baseline = json.load(open(BASELINE, encoding="utf-8"))
    corrections = json.load(open(CORRECTIONS, encoding="utf-8"))
    jobs = []
    by_id = {}
    for job in baseline:
        r1 = revision_from_baseline(job)
        revisions = [r1]
        fix = corrections.get(job["jobID"])
        if fix:
            revisions.append(revision_from_correction(job, fix, r1["name"], r1["persona"]))
        entry = {
            "job": job["jobID"],
            "personaID": job["persona"],
            "documentationID": job.get("documentationIDByTitle"),
            "currentRevision": revisions[-1]["revision"],
            "revisions": revisions,
        }
        jobs.append(entry)
        by_id[job["jobID"]] = (job, entry)
    unknown = set(corrections) - set(by_id)
    if unknown:
        sys.exit(f"corrections for unknown jobs: {sorted(unknown)}")

    payload = json.dumps({"format": 1, "baseline": "1db4bcef", "jobs": jobs},
                         ensure_ascii=False, indent=1, sort_keys=True)
    # Readability: a [key, English] pair (and a one-value legacy list) on one line.
    string = r'"(?:[^"\\]|\\.)*"'
    payload = re.sub(r"\[\n\s+(" + string + r"),\n\s+(" + string + r")\n\s+\]", r"[\1, \2]", payload)
    payload = re.sub(r"\[\n\s+(" + string + r")\n\s+\]", r"[\1]", payload)
    if '"""#' in payload:
        sys.exit("payload would close the raw string")
    with open(OUT, "w", encoding="utf-8") as fh:
        fh.write("""//
//  WCJobDefinitionsData.swift
//  Kalsmritikosh
//
//  GENERATED by scripts/generate_wc_job_definitions.py — do not hand-edit.
//  CS1 (owner instructions 2026-12-10, Deep Engineering §1): the EXPLICIT Work
//  Center definition of every launchable persona job. Revision 1 of each job is
//  the English compatibility fixture captured at 1db4bcef; a later revision
//  exists only where a recorded correction changed the job
//  (docs/owner-instructions-2026-12-10/data/wc-job-corrections.json).
//  Every display string is [translation key, English default]; structure
//  (operation IDs, field types, choice IDs, gates, destinations) never depends
//  on display text. Parsed once at runtime (WCJobDefinitions) so the type
//  checker never walks a giant literal.
//

import Foundation

nonisolated enum WCJobDefinitionsData {
    static let json = ##\"\"\"
""")
        fh.write(payload)
        fh.write('\n"""##\n}\n')
    print(f"Wrote {os.path.relpath(OUT, ROOT)}: {len(jobs)} jobs, {len(keys_seen)} translation keys")

    # The tracked copy of the owner's matrix (§5.1 columns added; the owner's CSV is unchanged).
    with open(MATRIX, encoding="utf-8", newline="") as fh:
        rows = list(csv.reader(fh))
    header, body = rows[0], rows[1:]
    idx = header.index("Stable job ID")
    added = ["Route or job ID", "Work Center definition ID", "Definition revision", "Persona ID",
             "Assignment", "Jurisdiction", "Language key", "Documentation ID",
             "Existing behaviour (baseline 1db4bcef)", "Target behaviour (CS1)",
             "Definition source", "Required work product", "Test", "Validation status"]
    # Columns added to the tracked copy after CS1 (CS5's completion rule, product, test, status …) are kept: read the
    # current tracked file and carry every column this generator does not write, by stable job id, in its order.
    extra_header, extra = [], {}
    if os.path.exists(TRACKED):
        with open(TRACKED, encoding="utf-8", newline="") as fh:
            old_rows = list(csv.reader(fh))
        if old_rows:
            own = set(header + added)
            keep = [i for i, h in enumerate(old_rows[0]) if h not in own]
            extra_header = [old_rows[0][i] for i in keep]
            old_idx = old_rows[0].index("Stable job ID")
            for r in old_rows[1:]:
                extra[r[old_idx]] = [r[i] if i < len(r) else "" for i in keep]
    out_rows = [header + added + extra_header]
    missing = []
    for r in body:
        jid = r[idx]
        if jid not in by_id:
            missing.append(jid)
            continue
        job, entry = by_id[jid]
        cur = entry["revisions"][-1]
        base = entry["revisions"][0]
        comp = cur["completion"]
        product = (f"{comp['docType']} document posted by {comp['operation']}" if comp["kind"] == "document"
                   else f"recorded decision at {comp['operation']}")
        target = f"explicit r{cur['revision']}: {describe(cur)}"
        if cur["revision"] != 1:
            target += " — CORRECTED (see CS1_RESULT.md)"
        else:
            target += " — same as baseline"
        out_rows.append(r + [
            jid, f"job.{jid}", str(cur["revision"]), entry["personaID"],
            "general (no assignment pack until CS4)", "general — not country-specific (CS4)",
            f"wc.{jid}.name", entry["documentationID"] or "none",
            f"{job['source']}: {describe(base)}", target,
            "Kalsmritikosh/WorkCenter/WCJobDefinitionsData.swift", product,
            "WCJobDefinitionTests; WCRunBindingTests; WCCompatibilityFixtureTests",
            validation,
        ] + extra.get(jid, [""] * len(extra_header)))
    if missing:
        sys.exit(f"matrix jobs without a definition: {missing}")
    with open(TRACKED, "w", encoding="utf-8", newline="") as fh:
        csv.writer(fh, quoting=csv.QUOTE_ALL, lineterminator="\n").writerows(out_rows)
    print(f"Wrote {os.path.relpath(TRACKED, ROOT)}: {len(out_rows) - 1} rows, {len(extra_header)} later column(s) kept")


if __name__ == "__main__":
    main()
