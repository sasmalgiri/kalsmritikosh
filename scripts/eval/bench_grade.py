#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""The bench's grader (owner 2026-12-24: "yes to testing loop"). Reads a live run of the bench cases (the answers the app
showed, written by scripts/eval/five-cases-live.sh), has an AI grader score every answer against the case's answer key AND
the case's own documents (the spec, kept outside the repository in ~/CaseBench/specs), and compares the run with the
baseline (ci/bench-baseline.json — question ids and scores only, never a key or a document).

Agent grading, not a person's — labelled so in every report.

Usage:
  python3 scripts/eval/bench_grade.py <run-dir>                  grade, report, compare (exit 1 on a wrong fact or a drop)
  python3 scripts/eval/bench_grade.py <run-dir> --set-baseline   also make this run the baseline
  python3 scripts/eval/bench_grade.py <run-dir> --regrade        grade again (else a case's saved grade is reused)
  python3 scripts/eval/bench_grade.py --preflight                 only check the key works (no limit reached)
  python3 scripts/eval/bench_grade.py <run-dir> --offline         the simulation's mechanical grader (no AI, no cost)

The evaluation key: the keychain item kalsmritikosh.eval-key (account eval) — read into memory only, never printed.
Grader model: BENCH_GRADER_MODEL (default claude-opus-5-5). Cost: about USD 0.05–0.10 per case.
"""

import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SPECS = os.environ.get("BENCH_SPECS", os.path.expanduser("~/CaseBench/specs"))
BASELINE = os.environ.get("BENCH_BASELINE", os.path.join(ROOT, "ci", "bench-baseline.json"))
MODEL = os.environ.get("BENCH_GRADER_MODEL", "claude-opus-5-5")
# USD per million tokens (input, output) — the app's own table, Routing/Providers/Online/AIPricing.swift.
RATES = {"claude-opus-5-5": (4.0, 20.0), "claude-opus-5": (5.0, 25.0), "claude-sonnet-5": (3.0, 15.0)}
# A drop of the run's total by more than this many percentage points against the baseline fails the run.
DROP_POINTS = 3.0
CAUSES = ["correct", "speech", "held", "declined", "reading", "plumbing", "partial", "wrong", "other"]

RUBRIC = """You grade one case of a document-investigation app. The app read the case's files (PDFs, scans, photos,
handwritten notes, spreadsheets, e-mails, recordings, videos) and answered eight questions. For each question you get
the answer key, the file(s) the key comes from, and the app's answer as shown on screen. You also get the case's
documents exactly as written (CASE DOCUMENTS), and what the app's machine reading of scans, photos, recordings and videos
actually said (READINGS) — a misreading there is the reading's fault, not the answerer's.

How the app's answers look: "AI's conclusion:" is a checked short answer; "AI's conclusion, not fully checked:" is shown
with a figure the app could not find in a quote (the line under it names the figure); "(The AI's conclusion is not
shown: …)" means the app hid the conclusion — then the "Checked statements" below it are the answer. Statements are
quoted from the documents. "The case's documents don't say" / "No statement" is a decline.

Score each question:
- 1   the answer (conclusion or checked statements) gives the key's facts — every name, amount and date the key asks
      for. A key that says the documents do not answer it: 1 when the app declines or says it is not stated.
- 0.5 part of the key's facts, or the facts are there but only scattered across statements with an essential piece
      missing.
- 0   no answer, a decline when the documents do answer, or an answer that misses the point.
wrong_fact: true ONLY when the answer states as checked fact something the case documents contradict (a wrong name,
amount, date, or link) — outside a "not fully checked" conclusion. Missing information is not wrong.
wrong_flagged: true when a "not fully checked" conclusion's flagged figure is wrong against the documents.
cause (one of correct, speech, held, declined, reading, plumbing, partial, wrong, other):
  correct = scored 1; speech = a recording/video misheard; reading = a scan/photo/handwriting misread; held = the
  conclusion was hidden and the statements did not carry the answer; declined = the app said not stated though the
  documents answer; plumbing = no answer captured, an error or a timeout; partial = half the facts; wrong = wrong_fact.

Reply with JSON only, no prose before or after:
{"grades":[{"id":"q1","score":1,"wrong_fact":false,"wrong_flagged":false,"cause":"correct","note":"≤ 25 words"}, ...]}"""


def eval_key():
    try:
        out = subprocess.run(["security", "find-generic-password", "-a", "eval", "-s", "kalsmritikosh.eval-key", "-w"],
                             capture_output=True, text=True, check=True).stdout.strip()
    except subprocess.CalledProcessError:
        out = ""
    if not out:
        path = os.path.expanduser("~/CaseBench/.eval-key")
        out = open(path).read().strip() if os.path.isfile(path) else ""
    if not out:
        sys.exit("FAIL no evaluation key (keychain item kalsmritikosh.eval-key or ~/CaseBench/.eval-key)")
    return out


def answers_by_question(text):
    by_q = {}
    for b in re.split(r"\n### ", text)[1:]:
        m = re.match(r"(q\d+) — ", b)
        if m:
            by_q[m.group(1)] = "\n".join(l[2:] for l in b.splitlines()[1:] if l.startswith("> "))
    return by_q


def packet(run, cid, spec):
    text = open(os.path.join(run, cid, "answers.md"), encoding="utf-8").read()
    head = re.split(r"\n### ", text)[0].strip()
    by_q = answers_by_question(text)
    lines = [f"CASE: {spec['title']} — profession {spec.get('persona')}, subject {spec['subject']}", "", "RUN NOTES:", head, ""]
    for q in spec["questions"]:
        lines += [f"## {q['id']} [{q['type']}] {q['text']}", f"KEY: {q['key']}", f"KEY SOURCES: {', '.join(q['sources'])}",
                  "APP ANSWER:", by_q.get(q["id"], "(no answer captured)") or "(empty)", ""]
    lines += ["CASE DOCUMENTS (as written, JSON):", json.dumps(spec["files"], ensure_ascii=False)[:60000], ""]
    rd = os.path.join(run, cid, "readings.txt")
    if os.path.isfile(rd):
        lines += ["READINGS (the app's machine readings, approved as read):", open(rd, encoding="utf-8").read()[:12000]]
    return "\n".join(lines)


def ask(key, prompt):
    body = json.dumps({"model": MODEL, "max_tokens": 4000, "system": RUBRIC,
                       "messages": [{"role": "user", "content": prompt}]}).encode()
    req = urllib.request.Request("https://api.anthropic.com/v1/messages", data=body, method="POST", headers={
        "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                return json.loads(r.read())
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")[:300]
            if e.code in (429, 500, 502, 503, 529) and attempt < 3:
                time.sleep(20 * (attempt + 1)); continue
            sys.exit(f"FAIL grader HTTP {e.code}: {detail}")
        except (urllib.error.URLError, TimeoutError) as e:
            if attempt < 3:
                time.sleep(20); continue
            sys.exit(f"FAIL grader network: {e}")


def parse_grades(reply, spec):
    text = "".join(c.get("text", "") for c in reply.get("content", []) if c.get("type") == "text")
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        raise ValueError("no JSON in the grader's reply")
    grades = {g["id"]: g for g in json.loads(m.group(0))["grades"]}
    out = []
    for q in spec["questions"]:
        g = grades.get(q["id"])
        if g is None:
            raise ValueError(f"the grader skipped {q['id']}")
        score = float(g.get("score", 0))
        if score not in (0.0, 0.5, 1.0):
            score = 0.5 if 0 < score < 1 else (1.0 if score >= 1 else 0.0)
        cause = g.get("cause") if g.get("cause") in CAUSES else "other"
        out.append(dict(id=q["id"], type=q["type"], score=score, wrong_fact=bool(g.get("wrong_fact")),
                        wrong_flagged=bool(g.get("wrong_flagged")), cause=cause, note=str(g.get("note", ""))[:200]))
    return out


# --offline (the bench's simulation, no AI and no cost): a mechanical grader — the key's facts (figures, identifiers,
# names) looked up in the answer. It tests the loop's plumbing (packets, report, baseline, gate), not answer quality, and
# never finds a wrong fact; its reports say so.
DECLINE = re.compile(r"(?i)can.t ground an answer|documents? (?:don.t|do not|does not) say|no statement in the case|not stated|"
                     r"not in the documents|could not be confirmed")
STOP = set("""The This That These Those There Then When Where What Which Who Whom Whose Why How And But For Not Nor Yet
After Before During Under Over Into From With Without About Above Below Between Both Each Every His Her Its Our Their
She They We You Yes No Conflict Statement Closest Report Note Page Pages Monday Tuesday Wednesday Thursday Friday
Saturday Sunday January February March April May June July August September October November December""".split())


def key_facts(key):
    k = re.sub(r"(?<=\d),(?=\d{3})", "", key)
    facts = set(re.findall(r"\b[A-Z0-9]+(?:-[A-Z0-9]+)+\b", k))                       # identifiers: INV-VP-40917
    facts |= {n for n in re.findall(r"\d+(?:\.\d+)?", k) if len(n) >= 2}             # figures: 299190.40, 2025
    facts |= {w for w in re.findall(r"\b[A-Z][a-z]{2,}\b", k) if w not in STOP}         # names: Mendes, Commerzbank
    return facts


def offline_grade(spec, by_q):
    out = []
    for q in spec["questions"]:
        a = by_q.get(q["id"], "")
        norm = re.sub(r"(?<=\d),(?=\d{3})", "", a).lower()
        declined = bool(DECLINE.search(a))
        if q["type"] == "refusal":
            score, cause = (1.0, "correct") if declined else (0.0, "other")
        else:
            facts = key_facts(q["key"])
            found = sum(1 for f in facts if f.lower() in norm)
            share = found / len(facts) if facts else (0.0 if declined or not a else 1.0)
            score = 1.0 if share >= 0.7 else (0.5 if share >= 0.35 else 0.0)
            if score == 1.0: cause = "correct"
            elif not a: cause = "plumbing"
            elif declined: cause = "declined"
            elif "conclusion is not shown" in a: cause = "held"
            elif q["type"] in ("audio", "video"): cause = "speech"
            elif q["type"] in ("scan", "photo", "handwriting"): cause = "reading"
            else: cause = "partial"
        out.append(dict(id=q["id"], type=q["type"], score=score, wrong_fact=False, wrong_flagged=False, cause=cause,
                        note="offline grader (simulation): key facts found in the answer"))
    return out


def preflight():
    """A one-token request: the key works and its account has not reached its spending limit (checked before a live run
    of hours starts, so a limit stops the bench at once, not half-way)."""
    body = json.dumps({"model": MODEL, "max_tokens": 1, "messages": [{"role": "user", "content": "ok"}]}).encode()
    req = urllib.request.Request("https://api.anthropic.com/v1/messages", data=body, method="POST", headers={
        "x-api-key": eval_key(), "anthropic-version": "2023-06-01", "content-type": "application/json"})
    try:
        urllib.request.urlopen(req, timeout=60).read()
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        if "usage limits" in detail:
            sys.exit("FAIL the evaluation key's account has reached its spending limit (raise it in the Anthropic console, "
                     "Settings ▸ Limits, for the workspace of this key): " + detail[:240])
        sys.exit(f"FAIL the evaluation key does not work: HTTP {e.code} {detail[:240]}")
    print("preflight: the evaluation key works")


def main():
    if "--preflight" in sys.argv:
        preflight(); return
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        sys.exit(__doc__)
    run = os.path.abspath(args[0])
    regrade, set_baseline = "--regrade" in sys.argv, "--set-baseline" in sys.argv
    offline = "--offline" in sys.argv
    global MODEL
    if offline:
        MODEL = "offline key-fact matcher (simulation)"
    key = None
    cases, cost = {}, 0.0
    for cid in sorted(os.listdir(run)):
        ans, spec_path = os.path.join(run, cid, "answers.md"), os.path.join(SPECS, cid + ".json")
        if not (os.path.isfile(ans) and os.path.isfile(spec_path)):
            continue
        if "spend after this case" not in open(ans, encoding="utf-8").read():
            print(f"  {cid}: not finished — skipped"); continue
        spec = json.load(open(spec_path, encoding="utf-8"))
        # The simulation's grades never stand in for an AI grade of the same run.
        saved = os.path.join(run, cid, "grade-offline.json" if offline else "grade.json")
        if os.path.isfile(saved) and not regrade:
            cases[cid] = json.load(open(saved)); continue
        if offline:
            by_q = answers_by_question(open(ans, encoding="utf-8").read())
            cases[cid] = dict(title=spec["title"], persona=spec.get("persona"), grader=MODEL, grades=offline_grade(spec, by_q))
            json.dump(cases[cid], open(saved, "w"), ensure_ascii=False, indent=1)
            print(f"  {cid}: {sum(g['score'] for g in cases[cid]['grades']):g} of 8 (offline)")
            continue
        key = key or eval_key()
        for attempt in range(2):
            reply = ask(key, packet(run, cid, spec))
            u = reply.get("usage", {})
            rin, rout = RATES.get(MODEL, (5.0, 25.0))
            cost += (u.get("input_tokens", 0) * rin + u.get("output_tokens", 0) * rout) / 1e6
            try:
                grades = parse_grades(reply, spec); break
            except (ValueError, KeyError, json.JSONDecodeError) as e:
                if attempt == 1:
                    sys.exit(f"FAIL {cid}: {e}")
        cases[cid] = dict(title=spec["title"], persona=spec.get("persona"), grader=MODEL, grades=grades)
        json.dump(cases[cid], open(saved, "w"), ensure_ascii=False, indent=1)
        print(f"  {cid}: {sum(g['score'] for g in grades):g} of {len(grades)}")
    if not cases:
        sys.exit("FAIL no finished case in " + run)

    total = sum(g["score"] for c in cases.values() for g in c["grades"])
    n = sum(len(c["grades"]) for c in cases.values())
    pct = 100 * total / n
    wrong = [(cid, g) for cid, c in cases.items() for g in c["grades"] if g["wrong_fact"]]
    flagged_wrong = [(cid, g) for cid, c in cases.items() for g in c["grades"] if g["wrong_flagged"]]
    causes = {}
    for c in cases.values():
        for g in c["grades"]:
            if g["score"] < 1:
                causes[g["cause"]] = causes.get(g["cause"], 0) + (1 - g["score"])

    base = json.load(open(BASELINE)) if os.path.isfile(BASELINE) else None
    drops, gains = [], []
    if base:
        for cid, c in cases.items():
            for g in c["grades"]:
                was = base.get("scores", {}).get(f"{cid}/{g['id']}")
                if was is None:
                    continue
                if g["score"] < was:
                    drops.append((cid, g, was))
                elif g["score"] > was:
                    gains.append((cid, g, was))
    same_cases = [cid for cid in cases if base and any(k.startswith(cid + "/") for k in base.get("scores", {}))]
    base_pct = None
    if base and same_cases:
        ks = [f"{cid}/{g['id']}" for cid in same_cases for g in cases[cid]["grades"]]
        base_vals = [base["scores"][k] for k in ks if k in base["scores"]]
        base_pct = 100 * sum(base_vals) / len(base_vals) if base_vals else None
    now_same = None
    if base_pct is not None:
        vals = [g["score"] for cid in same_cases for g in cases[cid]["grades"]]
        now_same = 100 * sum(vals) / len(vals)

    failed = []
    if wrong:
        failed.append(f"{len(wrong)} answer(s) stated a wrong fact")
    if base_pct is not None and now_same is not None and now_same < base_pct - DROP_POINTS:
        failed.append(f"score fell from {base_pct:.1f} % to {now_same:.1f} % on the same cases")

    r = [f"# Bench run — {os.path.basename(run)} ({datetime.now():%Y-%m-%d %H:%M})", "",
         (f"SIMULATION — graded by the offline key-fact matcher: it tests the loop (packets, report, baseline, gate), "
          f"not answer quality, and cannot find a wrong fact." if offline else
          f"Graded by an AI grader ({MODEL}) against hidden answer keys and the case documents — agent grading, not a "
          f"person's."), "",
         f"**{total:g} of {n} ({pct:.1f} %). Wrong facts: {len(wrong)}. Wrong figures in 'not fully checked' conclusions: "
         f"{len(flagged_wrong)}.** Release bar: 98 %.", ""]
    if base_pct is not None:
        r += [f"Baseline ({base.get('run')}, {base.get('date')}): {base_pct:.1f} % on the same {len(same_cases)} case(s); "
              f"now {now_same:.1f} %. {len(drops)} question(s) lower, {len(gains)} higher.", ""]
    r += ["**Verdict: " + ("FAIL — " + "; ".join(failed) if failed else "PASS") + "**", "",
          "| Case | Profession | Score |", "|---|---|---|"]
    for cid, c in cases.items():
        r.append(f"| {cid} — {c['title']} | {c['persona']} | {sum(g['score'] for g in c['grades']):g} of {len(c['grades'])} |")
    r += ["", "Points lost by cause: " + (", ".join(f"{k} {v:g}" for k, v in sorted(causes.items(), key=lambda x: -x[1])) or "none"), ""]
    def rows(title, items, extra=lambda x: ""):
        if items:
            r.extend([f"## {title}", ""] + [f"- {cid} {g['id']} [{g['type']}] {g['score']:g}{extra(x)} — {g['cause']}: {g['note']}"
                                            for x in items for cid, g in [x[:2]]] + [""])
    rows("Wrong facts", wrong)
    rows("Wrong figures shown as not fully checked", flagged_wrong)
    rows("Lower than the baseline", drops, lambda x: f" (was {x[2]:g})")
    rows("Higher than the baseline", gains, lambda x: f" (was {x[2]:g})")
    rows("Every point lost", [(cid, g) for cid, c in cases.items() for g in c["grades"] if g["score"] < 1])
    r.append(f"Grader cost this run: about USD {cost:.2f}.")
    open(os.path.join(run, "bench-report.md"), "w", encoding="utf-8").write("\n".join(r) + "\n")
    print("\n".join(r[:12]))
    print(f"report: {os.path.join(run, 'bench-report.md')}")

    if set_baseline:
        scores = (base or {}).get("scores", {}) if base else {}
        for cid, c in cases.items():
            for g in c["grades"]:
                scores[f"{cid}/{g['id']}"] = g["score"]
        json.dump(dict(run=os.path.basename(run), date=f"{datetime.now():%Y-%m-%d}", grader=MODEL,
                       note="Bench baseline: question ids and agent-graded scores only (keys stay in ~/CaseBench/specs).",
                       scores=dict(sorted(scores.items()))), open(BASELINE, "w"), indent=1)
        print(f"baseline written: {BASELINE}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
