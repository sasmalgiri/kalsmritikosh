# Response to the release gap assessment of 2026-12-18 (candidate 71139602)

Agent (Claude), 2026-12-18. The frozen candidate is unchanged: `7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7`. Everything below is
evidence, test or release-tooling work; no application code changed. Release check after this work, on the frozen candidate:
**BLOCKED, 11 PASS, 0 FAIL, 7 OPEN** (unchanged).

## §1A — the "second request missing" on iPad: classified, not a data loss

| Check | Result |
|---|---|
| Store contract (`KalsmritikoshViewerTests/RequestPersistenceTests`, Mac host) | Request A then B in one case: two records, their own items, two `requestPrepared` log entries, both listed, both read again by a fresh store over the same files. An incomplete request (no recipient; no item) writes nothing, logs nothing and returns `incomplete`. 2/2 |
| iPad Pro 13 simulator, the same case (agent-driven `DeviceInteraction`) | "Sent to" left empty → the sheet stays open with *"Something required is missing (a reason, a note, a passage or an approval). Nothing was saved."*; Cancel → still 1 request. All fields filled → saved, listed, one "Request prepared" log entry. Save tapped twice 0.1 s apart → one request (the sheet closes on the first; no duplicate). Leaving and re-entering → all three requests listed; the case says "Requests (3)" |
| Classification | The earlier run's second request had no recipient: validation refused it and said so in words that do not name the missing field. **Not a lost write.** Defect to fix (product, so a new candidate): the request sheet should name the empty field ("Add who it is sent to"). Two hardening items from the assessment, also product: the request list shows an empty list when its read fails (should say it could not be read), and Save has no in-flight guard (the double tap was harmless here because the sheet closed first; a slow write could still take two taps) |

Physical iPad: not run (owner, D03).

## §1B — output routes, route by route (54 in `docs/OUTPUT_ROUTES_INVENTORY.md`)

| Routes | Status on 71139602 | Evidence |
|---|---|---|
| 49 routes | PASS in the L1 and routes walks | `docs/evidence/gui-walk-2026-12-17b/l1/l1-output.txt`, `…/routes/routes-output.txt`; SHA-256 of every export `…/routes/routes-exports-sha256.txt` (47 files; regenerated — the first write was lost to a host timeout) |
| 40 · Send to DEVONthink | FAIL in the walk's own check (environment) | DEVONthink not installed; the app saved the note in its container and said where; the walk's shell cannot read the sandbox container. Needs an isolated profile with authorised read-back (tester) |
| 18 · Studio export, 24 · diagnostics e-mail, 25 · transcript quotes, 41 · AI review copy | NOT RUN | Need, respectively: reachability decision for the retired Studio module, a Mail draft inspected and cancelled, a fictional recording with speech permission, a consented AI review sheet. Tester/owner access for 24/41; 18 and 25 can be automated next |
| 2D drag-to-link (a map interaction, not a route) | open | The synthetic pointer does not open the 2D link editor; a person's mouse/trackpad check decides whether automation or product needs the fix |

The 82/2 count is checks, not routes — as the assessment says.

## §1C — evidence handling (release tooling)

- `scripts/release_check.py`: an evidence record is judged on its **current section** only (everything before the first
  `## Record on / Previous / Earlier / Withdrawn / History` heading); a current `Status: FAIL / FAILED / BLOCKED` line is a
  **FAIL**. Both behaviours the assessment reproduced are now regression tests (`scripts/tests/test_release_check.py`,
  25/25), plus a third: a current INCOMPLETE stays OPEN whatever the history says.
- `ci/release-gates.json`: `fair-eval` added to `required_gate_ids` (the gate was already required); the candidate note names
  71139602 and the need for distinct Mac and iOS records.
- The Mac 3D walk logs were never in Git (`*.log` is ignored): kept as `docs/evidence/3d-editing-2026-12-17/mac/walk-*-log.txt`.

Not yet done (tooling): one machine-readable current result per gate with scope and counts; artifact records naming which
app (Mac or iOS) each file covers.

## §4 — the high-detail 3D kit

`~/Downloads/Map3D.zip`: SHA-256 `df1b2dfdf7e6a98f7d62b1e5167c838a5d2b90c21c3ec716a1cb8c67006fe4b8` — matches the
assessment; `python3 Tools/build_studio.py --verify` → "Verified 7 LOD0 models, 169992 triangles." Work stays on a separate
branch with the enhanced path off, outside this candidate.

## What needs a person or an account (not coding)

Signed Mac and iOS archives and uploads; TestFlight installs; StoreKit sandbox (including the grace-period case); SHIP-13 on a
real AI plan; devices D01–D08 (D03 physical iPad repeats §1A); routes 24, 40, 41 and the 2D drag-to-link by hand; the
publisher's decision.
