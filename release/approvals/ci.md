# Evidence — hosted CI on the candidate (gate `ci`)

Candidate: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd
Recorded by: agent (Claude), 2026-12-14, from `gh run view` (job conclusions and the build-and-test job log read from
GitHub, not from console text).

**Status: INCOMPLETE** — no run on this exact commit has completed yet. The gate stays open until the confirmation run
below finishes green and is appended here (and this status line is replaced by its result).

Combined macOS + iOS candidate (owner 2026-12-14: release both together). The workflow "Build + Guards" now has eight
jobs (the seven Mac jobs plus `ios-viewer-tests`).

### Full run on 2fc51349 — run 49284699132

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/49284699132 — head SHA
2fc51349664e0ca2a8c0ffa6ff55cac467804b25, 2026-12-14 12:19 → 16:28 UTC, concluded **failure** (one test).

| Job | Conclusion |
|---|---|
| architecture-guards | success |
| ios-viewer-tests | success |
| parser-fixtures | success |
| sensitive-export | success |
| migration-matrix | success |
| release-build | success |
| report-receipt-integrity | success |
| build-and-test | **failure** |

build-and-test: the job log reads "7552 tests in 1164 suites -> 10 batches"; batches 1–7, 9 and 10 "passed", batch 8
failed. The one failing test was `CaseMapPerfHarnessTests/mapStoryBudgets()`: "motion frame at 60 money lines:
4.045875 ms" against a 4 ms budget, on a shared hosted runner (the test-result detail as read by the agent session that
made 6985bbe0; this session confirmed the batch summary and job conclusions, not the 194 MB result bundle).

### Difference between 2fc51349 and the candidate 6985bbe0

`git diff --stat 2fc51349 6985bbe0`: one file, `KalsmritikoshTests/CaseMapPerfHarnessTests.swift` (8 insertions, 3
deletions) — test-only. The motion frame is now the median over 60 frames after 5 warm-up frames that are not counted
(was 30 frames, warm-up included); the 4 ms budget is unchanged. The app, extensions, viewer and relay code of 6985bbe0
are identical to 2fc51349, so run 49284699132 tested the candidate's product code; locally the changed test passes
(motion frame 1.36 ms, agent's Mac).

### Confirmation run on 6985bbe0 — run 49344624509

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/49344624509 — head SHA
6985bbe0650bacc6a9ee9cdc02075256d06d85fd, created 2026-12-14T17:12:07Z. Pending — to be appended when it completes.

### Earlier fully green runs (supporting, not on this candidate)

- `38d84999bb7e90e54e435c3af886bfdfabf5d8e2` — run 49173494935: all eight jobs success (Mac + iOS).
- `970528c28100bf8054e6eee87bd6a3ef833fc970` — run 49071777098: all seven Mac jobs success.

## Earlier record (candidate ea0cc7fa, kept)

Earlier candidate line: ea0cc7fa9480727422738525d1835360aee4ce4d
Recorded by: agent (Claude), 2026-12-02, from `gh run view 46700194203` (read from GitHub, not from console text).

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/46700194203 — workflow "Build + Guards", head SHA
c8742eff708fb0a9a59a3ea389b5a6f3f76c4baf, completed **success** (started 2026-12-01T17:11 UTC, 2 h 32 min). The head is the
candidate plus one commit that changes only docs/RELEASE_CANDIDATE.md and release/approvals/simulation-journeys.md (no product
code), so the run tested the candidate's code. The four 40-minute jobs now have 60 minutes (8cd1ec24); the two that had timed
out mid-compile on 2026-11-30 passed.

| Job | Conclusion |
|---|---|
| build-and-test | success |
| release-build | success |
| architecture-guards | success |
| migration-matrix | success |
| sensitive-export | success |
| parser-fixtures | success |
| report-receipt-integrity | success |

Note: later commits (2026-12-02 deep-dive fixes, the internal notes moved out of the app bundle) change product code, so the
final candidate — frozen again when the relay address is set — needs its own green run recorded here.

## Earlier record (kept)

Earlier candidate line: 59874d589bcdacaffc873778cd29fe7a852c114f
Recorded by: agent (Claude), 2026-11-18, from `gh run view 44262553857` (read from GitHub, not from console text).

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/44262553857 — workflow "Build + Guards", head SHA
cae841345c4d85a6d9e2c4b7403c3809a4ebc469, completed **success** (2026-11-18T07:54:36Z → 2026-11-18T09:46:31Z UTC). The head is the candidate plus one commit that
changes only docs/RELEASE_CANDIDATE.md and release/approvals/simulation-journeys.md (no product code), so the run tested the
candidate's code.

| Job | Conclusion |
|---|---|
| build-and-test | success |
| release-build | success |
| architecture-guards | success |
| migration-matrix | success |
| parser-fixtures | success |
| report-receipt-integrity | success |
| sensitive-export | success |

All seven jobs green, including the CI type-check that failed run 44241676967 on 38bdd759 (fixed in 32f5bd75; run
44246334157 on 7b330af9 was then green).

## Earlier record (candidate 93a3870d, kept as history)

Earlier candidate line: 93a3870ddd0a6020559b038af4baf9560b51a294
Recorded by: agent (Claude), 2026-11-07, from `gh run view 42361432506` (read from GitHub, not from console text).

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/42361432506 — workflow "Build + Guards", head SHA
93a3870ddd0a6020559b038af4baf9560b51a294, completed **success** in 54 m 36 s.

| Job | Conclusion |
|---|---|
| build-and-test | success |
| release-build | success |
| architecture-guards | success |
| migration-matrix | success |
| parser-fixtures | success |
| report-receipt-integrity | success |
| sensitive-export | success |

All seven jobs green. build-and-test runs the whole KalsmritikoshTests target in 10 batches with
`-parallel-testing-enabled NO` (each test once; see 143a77b2), then verifies from the .xcresult that the executed count is
above the floor in ci/test-baseline.json, then runs the standalone verifier against a production-shaped bundle and its attack
matrix. The same seven jobs were also green on 54ed48b9 (run 42354356462, 43 m 27 s).
