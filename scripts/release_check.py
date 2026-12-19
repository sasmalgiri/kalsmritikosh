#!/usr/bin/env python3
"""Release-gate checker (autonomous completion mandate 2026-11-01, N1).

Reads the gate manifest and reports every gate as PASS, FAIL or OPEN. Exit 0 only when the manifest is
valid, names at least one gate, the candidate resolves to a real commit, and every required gate is PASS.
Any error — unreadable or malformed manifest, unknown kind, duplicate id, unreadable record, failed
subprocess launch — is a failure, never a silent success.

Gate kinds
  command   `run` is executed with bash from the repository root; exit 0 is PASS.
  evidence  `evidence` names a file whose CURRENT section has a line `Candidate: <full 40-hex commit>` equal to the
            candidate, no placeholder ("[owner:", TODO, TBD, INCOMPLETE, NOT RUN) and no failing status line
            ("Status: FAIL", "Status on <x>: FAILED", "Status: BLOCKED"), which is a FAIL. The current section is
            everything before the first level-2 heading that opens a history ("## Record on …", "## Previous …",
            "## Earlier …", "## Withdrawn …", "## History …"): history keeps its old words without blocking or
            passing today's candidate (gap assessment 2026-12-18 §1C).
            Result lines of the current section (external review 2026-12-18) — only labelled lines (`Status:`,
            `Result:`, `Results:`, `Summary:`, `Outcome:`, `Verdict:`, `Agent part:`, each optionally "… on <x>:" and
            bold), bold spans ("**82 passed, 2 failed**") and cells of a table column headed Result/Status are read;
            prose is not:
              - a labelled value starting FAIL/FAILED/NOT APPROVED/NOT ACCEPTED/NOT PASSED/REJECTED/BLOCKED → FAIL;
              - "M failed" with M > 0, a Result/Status cell starting FAIL/REJECTED, or `Counts: p/t` with p < t → OPEN,
                unless one line `Accepted failures: <n> — <reason>` states exactly the reported count (every
                reported M, and t − p, must equal n); an Accepted failures line with nothing reported is OPEN.
            Optional scope lines: `Platform: macOS|iOS|both` and `Counts: <passed>/<total>` (at most one each;
            passed > total is a FAIL). Missing ones are not blocking yet; the PASS detail shows a WARN.
  artifact  release/artifacts/<id>.json: {"gate", "candidate" (full commit), "result": "pass", "artifacts":
            [{"path", "sha256"}], optional "external_ids"}. Every listed file must exist and match its digest.
            For results an automated run produces (archive, TestFlight install, StoreKit run): the record binds
            the result to files, not to prose that mentions a commit.
  human     release/approvals/<id>.md with exactly one each of `Decision:`, `By:`, `Role:`, `Date:` (YYYY-MM-DD)
            and `Commit:` (the full candidate). Decision must be exactly APPROVED, ACCEPTED or PASS — "NOT
            APPROVED", "FAILED", blanks and duplicates fail. Exact parsing does not authenticate a person; the
            record's provenance is reviewed separately. The checker never writes a record.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys

KINDS = {"command", "evidence", "artifact", "human"}
ID_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
SHA_RE = re.compile(r"^[0-9a-f]{40}$")
PLACEHOLDER_RE = re.compile(r"\[owner:|\bTODO\b|\bTBD\b|\bINCOMPLETE\b|\bNOT RUN\b")
DECISIONS = {"APPROVED", "ACCEPTED", "PASS"}
HUMAN_FIELDS = ("Decision", "By", "Role", "Date", "Commit")


class ManifestError(Exception):
    pass


def resolve_candidate(root, candidate):
    ref = candidate or "HEAD"
    try:
        out = subprocess.run(["git", "-C", root, "rev-parse", "--verify", "--quiet", ref + "^{commit}"],
                             capture_output=True, text=True, check=False)
    except OSError as e:
        raise ManifestError(f"git could not run: {e}")
    sha = out.stdout.strip()
    if out.returncode != 0 or not SHA_RE.match(sha):
        raise ManifestError(f"candidate {ref!r} does not resolve to a commit")
    return sha


def load_manifest(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, UnicodeDecodeError) as e:
        raise ManifestError(f"cannot read manifest {path}: {e}")
    except json.JSONDecodeError as e:
        raise ManifestError(f"manifest {path} is not valid JSON: {e}")
    if not isinstance(data, dict):
        raise ManifestError("manifest must be a JSON object")
    gates = data.get("gates")
    if not isinstance(gates, list) or not gates:
        raise ManifestError("manifest must have a non-empty \"gates\" list")
    seen = set()
    for i, g in enumerate(gates):
        if not isinstance(g, dict):
            raise ManifestError(f"gate #{i} is not an object")
        gid = g.get("id")
        if not isinstance(gid, str) or not ID_RE.match(gid):
            raise ManifestError(f"gate #{i} has no valid id")
        if gid in seen:
            raise ManifestError(f"duplicate gate id {gid}")
        seen.add(gid)
        kind = g.get("kind")
        if kind not in KINDS:
            raise ManifestError(f"gate {gid} has unknown kind {kind!r}")
        if not isinstance(g.get("title"), str) or not g["title"].strip():
            raise ManifestError(f"gate {gid} has no title")
        if "required" in g and not isinstance(g["required"], bool):
            raise ManifestError(f"gate {gid}: required must be true or false")
        if kind == "command" and (not isinstance(g.get("run"), str) or not g["run"].strip()):
            raise ManifestError(f"command gate {gid} has no run")
        if kind == "evidence" and (not isinstance(g.get("evidence"), str) or not g["evidence"].strip()):
            raise ManifestError(f"evidence gate {gid} names no file")
    required_ids = data.get("required_gate_ids", [])
    if not isinstance(required_ids, list) or not all(isinstance(x, str) for x in required_ids):
        raise ManifestError("required_gate_ids must be a list of ids")
    missing = [x for x in required_ids if x not in seen]
    if missing:
        raise ManifestError(f"manifest lacks required gates: {', '.join(missing)}")
    return gates


def read_text(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def check_command(root, g):
    try:
        out = subprocess.run(["bash", "-c", g["run"]], cwd=root, capture_output=True, text=True, check=False)
    except OSError as e:
        return "FAIL", f"{g['run']} — could not run: {e}"
    if out.returncode == 0:
        return "PASS", g["run"]
    tail = ((out.stdout or "") + (out.stderr or "")).strip().splitlines()
    return "FAIL", f"{g['run']} — exit {out.returncode}: {(tail[-1] if tail else '')[:120]}"


def field_values(text, field):
    return [m.group(1).strip() for m in re.finditer(r"(?im)^\**" + re.escape(field) + r"\**\s*:\s*(.*)$", text)]


HISTORY_HEADING_RE = re.compile(r"(?im)^##\s+(record on|previous|earlier|withdrawn|history)\b")

# Result/status lines of an evidence record (external review 2026-12-18: "Result: 82 passed, 2 failed" and
# "Status: NOT APPROVED" passed). Only these lines are read for outcomes — ordinary prose ("a failed request costs
# nothing") is never parsed. A labelled line is `Status:`, `Result:`, `Results:`, `Summary:`, `Outcome:`, `Verdict:` or
# `Agent part:`, each optionally "… on <x>:", optionally bold ("**Status: FAIL**" or "**Status:** FAIL") and optionally
# a "- " list item.
RESULT_LABEL_RE = re.compile(
    r"(?i)^\s*(?:[-+]\s+)?(?P<bold>\*\*)?\s*(?:status|results?|summary|outcome|verdict|agent\s+part)"
    r"(?:\s+on\s+[^:\n*]+)?\s*:\s*(?P<close>\*\*)?(?P<rest>.*)$")
# An explicit failing status at the start of a labelled line's value → FAIL.
FAIL_STATUS_VALUE_RE = re.compile(
    r"(?i)^(?:fail(?:ed|s|ing|ure)?|not\s+(?:approved|accepted|passed)|rejected|blocked|did\s+not\s+pass)\b")
# A failing result cell in a Result/Status table column (BLOCKED is left out: in tables it summarises gates, e.g. the
# packet's "Release check | BLOCKED, 11 PASS, 0 FAIL, 7 OPEN" row, not a test result).
FAIL_CELL_RE = re.compile(r"(?i)^(?:fail(?:ed|s|ing|ure)?|not\s+(?:approved|accepted|passed)|rejected)\b")
# "M failed", "M failures", "M tests failed", "0 FAIL" — the failure count of a result line.
FAILED_COUNT_RE = re.compile(r"(?i)\b(\d[\d,]*)\s+(?:tests?\s+|checks?\s+|steps?\s+|routes?\s+)?(?:fail(?:ed|s|ures?)?)\b")
BOLD_SPAN_RE = re.compile(r"\*\*(.+?)\*\*")
ACCEPTED_RE = re.compile(r"^(\d+)\s*(?:—|–|-|:)\s*(\S.*)$")
COUNTS_RE = re.compile(r"^(\d+)\s*/\s*(\d+)(?:\s.*)?$")
PLATFORMS = {"macos": "macOS", "ios": "iOS", "both": "both"}


def current_section(text):
    """The record's current part: everything before the first heading that opens its history."""
    m = HISTORY_HEADING_RE.search(text)
    return text[:m.start()] if m else text


def _clean(value):
    return value.strip().strip("*`").strip()


def _failed_count(text):
    return sum(int(m.group(1).replace(",", "")) for m in FAILED_COUNT_RE.finditer(text))


def _table_cells(line):
    s = line.strip()
    if not s.startswith("|"):
        return None
    return [c.strip() for c in s.strip("|").split("|")]


def result_reports(text):
    """Reads the result/status lines of a current section.

    Returns (explicit_failures, counted_failures, failing_table_rows):
      explicit_failures   labelled lines whose value starts with a failing status (FAIL, NOT APPROVED, BLOCKED …);
      counted_failures    one entry (line, M) per result line or bold span reporting "M failed" with M > 0;
      failing_table_rows  rows of a Result/Status table column whose cell starts with FAIL/FAILED/REJECTED ….
    """
    explicit, counted, rows = [], [], []
    result_cols = None  # indices of Result/Status columns of the table being read
    for line in text.splitlines():
        cells = _table_cells(line)
        if cells is None:
            result_cols = None
        elif result_cols is None:
            result_cols = [i for i, c in enumerate(cells) if re.match(r"(?i)^(?:result|status)", _clean(c))]
            continue  # the header row
        elif all(re.match(r"^:?-{2,}:?$", c) for c in cells if c):
            continue  # the separator row
        else:
            for i in result_cols:
                if i < len(cells):
                    cell = _clean(cells[i])
                    if FAIL_CELL_RE.match(cell):
                        rows.append(line.strip())
                    elif _failed_count(cell) > 0:
                        counted.append((line.strip(), _failed_count(cell)))
            continue
        m = RESULT_LABEL_RE.match(line)
        if m:
            rest = m.group("rest")
            if m.group("bold") and not m.group("close"):
                # "**Status on x: … **" — the bold span is the result; prose after it is not read.
                value = rest.split("**", 1)[0]
            else:
                value = rest
            if FAIL_STATUS_VALUE_RE.match(_clean(value)):
                explicit.append(line.strip())
                continue
            n = _failed_count(value)
            if n > 0:
                counted.append((line.strip(), n))
            continue
        # A bold result anywhere in a line: "**82 passed, 2 failed**".
        for span in BOLD_SPAN_RE.findall(line):
            n = _failed_count(span)
            if n > 0:
                counted.append((line.strip(), n))
    return explicit, counted, rows


def check_evidence(root, g, sha):
    ev = g["evidence"]
    path = os.path.join(root, ev)
    if not os.path.isfile(path):
        return "OPEN", f"missing: {ev}"
    try:
        text = current_section(read_text(path))
    except (OSError, UnicodeDecodeError) as e:
        return "FAIL", f"{ev} unreadable: {e}"
    explicit, counted, fail_rows = result_reports(text)
    if explicit:
        return "FAIL", f"{ev} records a failing status for the current candidate: {explicit[0][:80]}"
    counts = field_values(text, "Counts")
    passed = total = None
    if len(counts) > 1:
        return "OPEN", f"{ev} has {len(counts)} 'Counts:' lines (at most one)"
    if counts:
        cm = COUNTS_RE.match(_clean(counts[0]))
        if not cm or int(cm.group(2)) == 0:
            return "OPEN", f"{ev}: 'Counts:' must read <passed>/<total> (found {counts[0][:40]!r})"
        passed, total = int(cm.group(1)), int(cm.group(2))
        if passed > total:
            return "FAIL", f"{ev}: Counts {passed}/{total} — passed exceeds total"
    if PLACEHOLDER_RE.search(text):
        return "OPEN", f"{ev} has placeholders"
    cands = field_values(text, "Candidate")
    if len(cands) != 1:
        return "OPEN", f"{ev} needs exactly one 'Candidate: <full commit>' line (found {len(cands)})"
    if cands[0].strip("`").lower() != sha:
        return "OPEN", f"{ev} is for {cands[0][:12]}, not candidate {sha[:12]}"

    # Failures reported for the current candidate pass only under one exact, structured waiver.
    accepted_lines = field_values(text, "Accepted failures")
    if len(accepted_lines) > 1:
        return "OPEN", f"{ev} has {len(accepted_lines)} 'Accepted failures:' lines (at most one)"
    accepted = reason = None
    if accepted_lines:
        am = ACCEPTED_RE.match(_clean(accepted_lines[0]))
        if not am or int(am.group(1)) == 0:
            return "OPEN", f"{ev}: 'Accepted failures:' must read <n> — <reason> with n ≥ 1"
        accepted, reason = int(am.group(1)), am.group(2).strip()
    reported = [n for _, n in counted]
    if total is not None and passed < total:
        reported.append(total - passed)
    if reported or fail_rows:
        what = (f"{counted[0][1]} failed ({counted[0][0][:60]})" if counted
                else f"Counts {passed}/{total}" if total is not None and passed < total
                else f"a failing result row ({fail_rows[0][:60]})")
        if accepted is None:
            return "OPEN", f"{ev} reports failures for the current candidate: {what}; no 'Accepted failures:' line"
        mismatched = sorted({n for n in reported if n != accepted})
        if mismatched:
            return "OPEN", (f"{ev}: 'Accepted failures: {accepted}' does not match the {mismatched[0]} failure(s) "
                            f"reported ({what})")
    elif accepted is not None:
        return "OPEN", f"{ev}: 'Accepted failures: {accepted}' but the record reports no failures"

    platforms = field_values(text, "Platform")
    if len(platforms) > 1:
        return "OPEN", f"{ev} has {len(platforms)} 'Platform:' lines (at most one)"
    if platforms and _clean(platforms[0]).lower() not in PLATFORMS:
        return "OPEN", f"{ev}: 'Platform:' must be macOS, iOS or both (found {platforms[0][:30]!r})"

    notes = []
    if accepted is not None:
        notes.append(f"accepted {accepted} failure(s): {reason[:60]}")
    if total is not None:
        notes.append(f"{passed}/{total}")
    if platforms:
        notes.append(PLATFORMS[_clean(platforms[0]).lower()])
    else:
        notes.append("WARN no Platform: line")
    if total is None:
        notes.append("WARN no Counts: line")
    return "PASS", f"{ev} candidate {sha[:12]} ({'; '.join(notes)})"


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def check_artifact(root, g, sha):
    rel = os.path.join("release", "artifacts", g["id"] + ".json")
    path = os.path.join(root, rel)
    if not os.path.isfile(path):
        return "OPEN", f"no artifact record: {rel}"
    try:
        rec = json.loads(read_text(path))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as e:
        return "FAIL", f"{rel} unreadable: {e}"
    if not isinstance(rec, dict):
        return "FAIL", f"{rel} is not an object"
    if rec.get("gate") != g["id"]:
        return "FAIL", f"{rel} is for gate {rec.get('gate')!r}"
    if rec.get("candidate") != sha:
        return "OPEN", f"{rel} is for {str(rec.get('candidate'))[:12]}, not candidate {sha[:12]}"
    if rec.get("result") != "pass":
        return "FAIL", f"{rel} records result {rec.get('result')!r}"
    arts = rec.get("artifacts")
    if not isinstance(arts, list) or not arts:
        return "FAIL", f"{rel} lists no artifacts"
    for a in arts:
        if not isinstance(a, dict) or not isinstance(a.get("path"), str) or not isinstance(a.get("sha256"), str):
            return "FAIL", f"{rel} has a malformed artifact entry"
        apath = os.path.expanduser(a["path"])
        if not os.path.isabs(apath):
            apath = os.path.join(root, apath)
        if not os.path.isfile(apath):
            return "OPEN", f"{rel}: artifact not present here: {a['path']}"
        try:
            digest = sha256_file(apath)
        except OSError as e:
            return "FAIL", f"{rel}: cannot read {a['path']}: {e}"
        if digest != a["sha256"].lower():
            return "FAIL", f"{rel}: {a['path']} digest does not match the record"
    return "PASS", f"{rel} ({len(arts)} artifact(s) verified)"


def check_human(root, g, sha):
    rel = os.path.join("release", "approvals", g["id"] + ".md")
    path = os.path.join(root, rel)
    if not os.path.isfile(path):
        return "OPEN", f"no approval record: {rel}"
    try:
        text = read_text(path)
    except (OSError, UnicodeDecodeError) as e:
        return "FAIL", f"{rel} unreadable: {e}"
    if PLACEHOLDER_RE.search(text):
        return "OPEN", f"{rel} has placeholders"
    values = {}
    for f in HUMAN_FIELDS:
        v = field_values(text, f)
        if len(v) != 1:
            return "FAIL" if len(v) > 1 else "OPEN", f"{rel}: {f} appears {len(v)} times (exactly one required)"
        if not v[0].strip("*` "):
            return "OPEN", f"{rel}: {f} is blank"
        values[f] = v[0].strip("*` ")
    if values["Commit"].lower() != sha:
        return "OPEN", f"{rel} is for {values['Commit'][:12]}, not candidate {sha[:12]}"
    if not re.match(r"^\d{4}-\d{2}-\d{2}$", values["Date"]):
        return "FAIL", f"{rel}: Date must be YYYY-MM-DD"
    if values["Decision"].upper() not in DECISIONS:
        return "FAIL", f"{rel} records no approval: Decision: {values['Decision'][:60]}"
    return "PASS", f"{rel} ({values['Decision'].upper()} by {values['By'][:40]})"


def main(argv=None):
    ap = argparse.ArgumentParser(description="Release-gate checker")
    ap.add_argument("--candidate", default="")
    ap.add_argument("--manifest", default="ci/release-gates.json")
    ap.add_argument("--root", default=os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
    args = ap.parse_args(argv)
    root = os.path.abspath(args.root)
    try:
        sha = resolve_candidate(root, args.candidate)
        gates = load_manifest(os.path.join(root, args.manifest))
    except ManifestError as e:
        print(f"RELEASE CHECK: ERROR — {e}. Nothing was checked; this is not a pass.")
        return 2
    checks = {"command": check_command, "evidence": check_evidence, "artifact": check_artifact, "human": check_human}
    counts = {"PASS": 0, "FAIL": 0, "OPEN": 0}
    blocking = 0
    print(f"{'GATE':36} {'RESULT':8} {'REQ':6} DETAIL")
    print(f"{'----':36} {'------':8} {'---':6} ------")
    for g in gates:
        kind = g["kind"]
        try:
            result, detail = checks[kind](root, g) if kind == "command" else checks[kind](root, g, sha)
        except Exception as e:  # any unexpected error is a failure of that gate, never a pass
            result, detail = "FAIL", f"checker error: {e}"
        required = g.get("required", True)
        counts[result] += 1
        if required and result != "PASS":
            blocking += 1
        print(f"{g['id']:36} {result:8} {str(required).lower():6} {detail}")
    print()
    print(f"candidate {sha} — {counts['PASS']} PASS, {counts['FAIL']} FAIL, {counts['OPEN']} OPEN")
    if blocking == 0 and counts["PASS"] > 0:
        print(f"RELEASE CHECK: every required gate passes for {sha[:12]}. READY FOR APP REVIEW only once the "
              "distribution-archive gate's build is the one uploaded.")
        return 0
    print(f"RELEASE CHECK: BLOCKED — {blocking} required gate(s) not passing. Each line names the remaining action.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
