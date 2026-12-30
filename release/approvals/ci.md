# Evidence — hosted CI on the candidate (gate `ci`)

Candidate: 887765f2b0a8fc6f9ca4bbeae3f2a3838a2de683
Recorded by: agent (Claude), 2026-12-30. The owner's word the same day: "dont run ci just fix all" — run 52691014155 on 3c1325a9 was cancelled at the owner's word before it finished, and no hosted run was made on this candidate.
Platform: both
Counts: 22/22
Result: 0 failed (the last full hosted run, on 8bada503)

**Status: ACCEPTED by the owner — not a hosted run on this candidate.** The last full run, 52583697783 on 8bada503, had every
job green (22/22, record below). This candidate differs from 8bada503 in four commits, all tested locally instead (Xcode 27.0,
this Mac and the iPhone simulator):

- bb03e4fd — studios' "Fill from case": documents and events matched by their source, batch shortfalls said, the SIU claimed
  amount only from the claim, field labels without spaces or punctuation (StudioPrefillIdentityTests);
- 3c1325a9 — the persona simulation holds what reaches the deliverable (InvestigationCaseSimulationTests);
- 887765f2 — every studio job leads to its studio from Professional Jobs;
- records only (docs, release/approvals).

Local results on this candidate's code: the Mac, the 29 suites touching the studios and jobs 215/215 and the job and navigation
suites 41/41; the iPhone simulator, the 16 suites touching the changes 78/78 (the nine-persona simulation among them); the
architecture guards clean; the Release builds of both apps (see docs/RELEASE_CANDIDATE.md). What a hosted run would add — the
older hosted Xcode 26.6 compiling these files, the ten Mac test batches on a clean runner — is not shown for this candidate.

## Record on 8bada503 (previous candidate, kept)

Earlier candidate line: 8bada503e432705e61c409afe29f065b44949a46
Recorded by: agent (Claude), 2026-12-30, from `gh run view 52583697783` (read from GitHub through `gh api`), run for the owner's new candidate for both platforms (2026-12-29, "new release candidate for both").
Earlier platform: both
Earlier counts: 22/22
Earlier result: 0 failed

**Earlier status: PASS** — every job of the full run (manual dispatch, `test_mode=full`, head 8bada503 = the candidate itself) concluded
success, 2026-12-29 18:16–20:40 UTC: architecture-guards, ci-mode, build-for-testing, all ten Mac test batches and build-and-test
(8,029 tests executed, 0 failed, 79 skipped; the kalverify attack matrix), migration-matrix, parser-fixtures,
report-receipt-integrity, sensitive-export, **release-build** (the Mac, Release), ios-app-build, **ios-viewer-tests** (181/181)
and **ios-universal-build** — the universal app built for the iOS Simulator and for a device in Release (generic iOS device),
then `ci/ios-universal-bundle-check.sh` (`targeted-tests` is skipped by design in full mode). Hosted Xcode 26.6.

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/52583697783. The run before it on c70e4d1c (52550574915) had two
non-green jobs, both fixed or external before this run: build-and-test's kalverify step ("cannot find 'PlatformOS'", fixed in
8bada503; its tests had passed, 8,029, 0 failed) and parser-fixtures (the runner could not download the SQLCipher package);
its iOS and Mac Release builds succeeded. The run before that (52535731500, on 969145d2) stopped the iOS Release build at its
40-minute limit; the limit is 170 minutes since c70e4d1c.

## Record on 82c40e33 (previous candidate, kept)

Earlier candidate line: 82c40e33b5412fa6f5efe89f0d273a090e3e96d1
Recorded by: agent (Claude), 2026-12-24, from `gh run view 51621227329` (read from GitHub through `gh api`), run at the owner's word ("do all with ci as well", 2026-12-24).
Earlier platform: both
Earlier counts: 21/21
Earlier result: 0 failed

**Earlier status: PASS** — every job of the full run (manual dispatch, `test_mode=full`) concluded success: architecture-guards,
build-for-testing, all ten Mac test batches and build-and-test, migration-matrix, parser-fixtures, report-receipt-integrity,
sensitive-export, **release-build**, ios-app-build and **ios-viewer-tests: 181/181 passed, 0 failed, 0 skipped** on an iOS 26.5
simulator, `ViewerUITests.testAgreementIsAskedFirst` among them (`targeted-tests` is skipped by design in full mode).

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/51621227329 — head 381ac6fb. Its difference from the
candidate is records only (104599b7: docs/RELEASE_CANDIDATE.md and release/approvals/) and one line of the CI script
`ci/ios-viewer-tests.sh` (381ac6fb): full mode stopped at "ONLY[@]: unbound variable" under the runner's bash 3.2 before any
iPhone/iPad test ran (run 51619776195, cancelled) — no app, extension, viewer or test code differs from 82c40e33.
Also run by the agent, locally: the whole KalsmritikoshViewer test plan through Xcode on an iOS 27 simulator, 181 of 183 passed,
0 failed, the 2 not run Mac-only by design (`#if !os(iOS)`).

## Earlier record on 82c40e33 (owner-waived partial CI, superseded by run 51621227329, kept)

Earlier recording: agent (Claude), 2026-12-24, from runs 51528892591, 51576535815 and 51591981229.
Earlier result: 1 failed (ViewerUITests.testAgreementIsAskedFirst on ccd4a3d4), accepted at the owner's word ("no need to run ci").

**Earlier status: ACCEPTED — not a fully green run on the candidate.** The owner waived the full run on 2026-12-24. The evidence there was:

| Run | Head | What finished |
|---|---|---|
| 51528892591 | c9da04f1 | architecture-guards, build-for-testing, **release-build**, ios-app-build, migration-matrix, parser-fixtures, report-receipt-integrity, sensitive-export and test batches 1, 3, 4, 5, 6, 8, 9 success; batches 2, 7, 10 and iOS had 5 failing tests, all test or fixture faults (fixed in 303db611) |
| 51576535815 | ccd4a3d4 | guards, build-for-testing, ios-app-build, migration-matrix, parser-fixtures, receipt integrity, sensitive-export and test batches 3, 4, 6, 7, 8, 9, 10 success (7 and 10 are the batches that failed before); batches 1, 2, 5 and the release build cancelled by the next push; iOS: the agreement test failed |
| 51591981229 | 8d590385 | cancelled at the owner's word before its jobs finished |

The candidate differs from ccd4a3d4 by the Support page (two edits) and the phone agreement's layout (tick box and Agree pinned in view); the iPhone/iPad app and its test target build for the simulator (agent, local). Batch 2's fixed tests (USF001, IOSCompanion C11) pass locally. Not verified in CI: the phone agreement test, batches 1, 2 and 5 on the final code, and the Release build after c9da04f1 (the code since then: the EvidenceStore re-read check fails closed, viewer layout, website and tests).

## Record on 2dd810d8 (previous candidate, kept)

Earlier candidate line: 2dd810d8ada23f1d7713ea63cbf19892f03d3fb3
Recorded by: agent (Claude), 2026-12-19, from `gh run view 50441338753` (read from GitHub through `gh api`).
Earlier platform: both
Earlier counts: 22/22

**Status: PASS** — every job of the full run on the candidate commit itself concluded success. Mac `build-and-test` and all
ten test batches passed on the first attempt; `ios-viewer-tests` passed on the second attempt (123/123). Its first attempt
failed one interface-timing test (`ViewerUITests.testLeavingAndReturningKeepsTheAppUsable`: the app did not report
returning from the background within the wait); the phone app's code is identical to 54b5e207, where the same job passed
on the first attempt.

### Full run on 2dd810d8 — run 50441338753

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/50441338753 — workflow "Build + Guards", head SHA
2dd810d8ada23f1d7713ea63cbf19892f03d3fb3, full mode, concluded **success**: architecture-guards, ci-mode, build-for-testing,
test-batch (1) … (10), build-and-test, ios-app-build, ios-viewer-tests (attempt 2), release-build, migration-matrix,
parser-fixtures, report-receipt-integrity, sensitive-export (targeted-tests skipped in full mode).

Earlier runs of this round, kept: 50357806294 on 1df6b7d3 (a type-check timeout in PDFPageInspector, fixed in 54b5e207);
50423503432 on 54b5e207 (2 of 7,758 tests failed — the blank-page listing and the backup round-trip filler, fixed in
50785315 and 2dd810d8).

## Record on 67bf9f87 (previous candidate, kept)

Earlier candidate line: 67bf9f871f18817f77386ad1d20874ab822b245c
Recorded by: agent (Claude), 2026-12-18, from `gh run view 50202178841` (read from GitHub through `gh api`).

**Status: PASS** — every job of the full run on the candidate commit itself concluded success, all on the first attempt.

### Full run on 67bf9f87 — run 50202178841

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/50202178841 — workflow "Build + Guards", head SHA 67bf9f871f18817f77386ad1d20874ab822b245c,
full mode, concluded **success**: architecture-guards, ci-mode, build-for-testing, test-batch (1) … (10), build-and-test,
ios-app-build, ios-viewer-tests, release-build, migration-matrix, parser-fixtures, report-receipt-integrity,
sensitive-export (targeted-tests skipped in full mode).

## Record on 71139602 (previous candidate, kept)

Earlier candidate line: 7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7
Recorded by: agent (Claude), 2026-12-18, from `gh run view 50113275021` (read from GitHub through `gh api`).

**Status: PASS** — every job of the full run on the candidate commit itself concluded success, all on the first attempt.

### Full run on 71139602 — run 50113275021

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/50113275021 — workflow "Build + Guards", head SHA 7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7,
full mode, concluded **success**: architecture-guards, ci-mode, build-for-testing, test-batch (1) … (10), build-and-test,
ios-app-build, ios-viewer-tests, release-build (within the 210-minute limit set in 573e0dba), migration-matrix,
parser-fixtures, report-receipt-integrity, sensitive-export.

## Record on 6245396c (previous candidate, kept)

Earlier candidate line: 6245396cd2befe13cbd9e5f59096d3909ccf0e89
Recorded by: agent (Claude), 2026-12-17, from `gh run view 49999230092` and the build-and-test, ios-viewer-tests and
release-build job logs (read from GitHub through `gh api`, not from console text).

**Status: PASS** — every job of the full run on the candidate commit itself concluded success; two jobs on their second
attempt (failed jobs re-run in the same run), as below.

### Full run on 6245396c — run 49999230092

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/49999230092 — workflow "Build + Guards", head SHA
6245396cd2befe13cbd9e5f59096d3909ccf0e89, full mode, 2026-12-17 07:16 → 12:17 UTC (attempt 2), concluded **success**.

| Job | Conclusion |
|---|---|
| ci-mode, architecture-guards, build-for-testing | success (attempt 1) |
| test-batch (1) … test-batch (10) | success, all ten (attempt 1, 08:05–09:15) |
| build-and-test | success (attempt 1) — "result=Passed total=7674 executed=7625 passed=7620 failed=0 skipped=49 (floor=3836)" |
| ios-app-build, migration-matrix, parser-fixtures, report-receipt-integrity, sensitive-export | success (attempt 1) |
| ios-viewer-tests | attempt 1 **failure**: 122 of 123 — `ViewerUITests.testLeavingAndReturningKeepsTheAppUsable` waited 10 s for `.runningBackground` after Home; the simulator can go straight to background-suspended. Viewer code unchanged since the two runs before, where it passed. Attempt 2: **success**, "total=123 passed=123 failed=0" |
| release-build | attempt 1 **cancelled** at its 150-minute limit inside the whole-module optimizer (RELEASE-WATCH sample at 1 h: `SILPassManager::runFunctionPasses` → `BottomUpFunctionOrder::DFS`, a slow optimise, not a known hang). Attempt 2: **success** in 2 h 27 min (09:49–12:17) — earlier Release builds 1 h 57 (f52bd9bc) and 2 h 05 (b58b8755); the margin under the limit is thin |

Follow-ups committed after the candidate (CI and test only, no app code): the UI test accepts either background state;
the release-build limit raised so a slow runner does not cancel a good build.

## Record on b58b8755 (previous candidate, kept)

Earlier candidate line: b58b8755049014b5ec36616cb1c9772920887b45
Recorded by: agent (Claude), 2026-12-15, from `gh run view 49512679592` and the build-and-test job log (read from GitHub
through `gh api`, not from console text).

**Status: PASS** — every job of the full run on the candidate commit itself concluded success.

### Full run on b58b8755 — run 49512679592

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/49512679592 — workflow "Build + Guards", head SHA
b58b8755049014b5ec36616cb1c9772920887b45, full mode, 2026-12-15 09:54 → 12:43 UTC, concluded **success**.

| Job | Conclusion |
|---|---|
| ci-mode, architecture-guards, build-for-testing | success |
| test-batch (1) … test-batch (10) | success, all ten (batch 1, the persona walk alone, 10:48–11:20; the others 15–25 min) |
| build-and-test | success — "result=Passed total=7555 executed=7506 passed=7501 failed=0 skipped=49 (floor=3836)"; verifier attack matrix "all attacks refused, clean bundle verified" |
| ios-app-build, ios-viewer-tests, release-build, migration-matrix, parser-fixtures, report-receipt-integrity, sensitive-export | success |

b58b8755 = 5964fbd6 + 0ace1688 (records) + the consent fix (Kalsmritikosh/UI/ConsentSheets.swift, its test, walk evidence).
5964fbd6 was frozen and recorded (run 49483491569 green, below) and then withdrawn the same day: the consent walk on it
failed (`docs/evidence/gui-walk-2026-12-15-consent-recheck/`).

## Earlier record (candidate 5964fbd6, withdrawn 2026-12-15, kept)

Earlier candidate line: 5964fbd6b11ce08d399b93c8cc07aa7065621c5e
Recorded by: agent (Claude), 2026-12-15, from `gh run view 49483491569` and the build-and-test / build-for-testing job
logs (read from GitHub through `gh api`, not from console text).

**Status: PASS** — every job of the full run on the candidate commit itself concluded success.

### Full run on 5964fbd6 — run 49483491569

Run: https://github.com/sasmalgiri/kalsmritikosh/actions/runs/49483491569 — workflow "Build + Guards", head SHA
5964fbd6b11ce08d399b93c8cc07aa7065621c5e, full mode (pull request from `investigations-next`), 2026-12-15 06:56 → 09:00
UTC, concluded **success**.

| Job | Conclusion |
|---|---|
| ci-mode, architecture-guards | success |
| build-for-testing | success — "7555 tests in 1164 suites -> 10 batches (estimated minutes [36, 20, 20, 20, 20, 20, 20, 19, 19, 19])" |
| test-batch (1) … test-batch (10) | success, all ten (batch 1 = `PersonaWalkCaseTests` alone, 07:52–08:28; the others 17–28 min) |
| build-and-test | success — merged bundle "result=Passed total=7555 executed=7506 passed=7501 failed=0 skipped=49 (floor=3836)"; standalone verifier and its attack matrix: "all attacks refused, clean bundle verified" |
| ios-app-build, ios-viewer-tests | success |
| release-build, migration-matrix, parser-fixtures, report-receipt-integrity, sensitive-export | success |
| targeted-tests | skipped (full mode) |

### The runs between 6985bbe0 and this candidate

| Run | Head | Result | Cause and fix |
|---|---|---|---|
| 49344624509 | 6985bbe0 | success, all eight jobs (2026-12-14 17:12–20:40 UTC) | — (the previous candidate's confirmation run) |
| 49388527998 | d89cd613 (records only) | failure: test-batch (8), one test | `CaseMapPerfHarnessTests/mapStoryBudgets()` motion frame 4.38 ms on a shared runner against 4 ms (1.20–1.36 ms on a Mac). Fixed in c31703f0: on a hosted runner (`KALS_HOSTED_CI`) the per-frame budgets get a 2× ceiling (motion 8 ms, hover 4 ms); the strict budgets stay on real hardware; the log line names the budget that applied |
| 49449199973 | 4b2a20a5 | failure: test-batch (9) — its step hit the 50-minute limit while still running; every test that ran passed | The round-robin deal put `PersonaWalkCaseTests` (one parameterised test, 29.5 min on the run before, 36 min here) with a tenth of all other suites. Fixed in 5964fbd6: suites are dealt by estimated minutes (`ci/test-suite-weights.json`), that suite runs alone, the step limit is 60 min (`docs/ci/CI_MODES.md`) |
| 49483491569 | 5964fbd6 | **success** | this candidate |

5964fbd6 differs from 4b2a20a5 only in CI files (`ci/run-tests-batched.sh`, `ci/test-suite-weights.json`, the workflow,
`docs/ci/CI_MODES.md`).

## Earlier record (candidate 6985bbe0, kept)

Earlier candidate line: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd
Recorded by: agent (Claude), 2026-12-14, from `gh run view` (job conclusions and the build-and-test job log read from
GitHub, not from console text).

Status at the time: open until its confirmation run finished; run 49344624509 on 6985bbe0 then concluded success (all
eight jobs), recorded above.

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
6985bbe0650bacc6a9ee9cdc02075256d06d85fd, created 2026-12-14T17:12:07Z, concluded **success** at 20:40 UTC (all eight jobs).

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
