# CI modes — full (release) and targeted (daily work)

Workflow: `.github/workflows/build-and-guard.yml` ("Build + Guards"). Owner approval 2026-12-14: the Mac test suite runs
as ten parallel jobs on GitHub; a fast targeted path exists for daily work.

## The release rule

A frozen candidate gets a **full** run. The full mode is the default and the only mode for pushes to `main` and for
pull requests from `investigations-next`. A targeted run is never release evidence (gate `ci` in
`ci/release-gates.json` needs every job of a full run green on the candidate commit).

## Full mode

| Job | What it does | Limit |
|---|---|---|
| `architecture-guards` | grep guards, claims gate and its self-test (Linux) | 5 min |
| `ci-mode` | decides full or targeted (Linux, seconds) | 5 min |
| `build-for-testing` | Debug build, then `ci/run-tests-batched.sh --prepare`: build-for-testing, enumerate, deal the sorted suite list by estimated minutes into `batch-1.txt` … `batch-10.txt` + `batches.json` (see "How the suites are dealt"); uploads the built products as one tar (`test-products`, kept 1 day) and the lists (`test-batch-lists`) | 90 min (step 60) |
| `test-batch (1)` … `test-batch (10)` | matrix, `fail-fast: false`: downloads the products and lists, checks the runner has the exact Xcode the products were built with, runs `ci/run-tests-batched.sh --run-batch` (`test-without-building -xctestrun … -only-testing:<its suites> -parallel-testing-enabled NO`), uploads its `.xcresult` (tar), log, host samples and — from the batch that ran `ConformanceBundleTests` — the `kalverify-fixture` | 75 min (step 60) |
| `build-and-test` | the named check kept: downloads the ten results, `ci/run-tests-batched.sh --merge` (fails when any batch named in `batches.json` has no bundle or a bundle with zero executed tests — a cancelled, timed-out or never-started batch), merges them, then the unchanged **Verify tests actually executed** (`ci/verify-xcresult-tests.sh` with the `ci/test-baseline.json` floor, failures, skips, staleness) and **Standalone verifier vs production-shaped bundle + attack matrix** steps; a last step fails unless `build-for-testing` and every batch job succeeded. Runs with `always()` so a failed batch still produces the merged evidence | 45 min |
| `ios-app-build` | the two iPhone/iPad builds (simulator; Release for a generic device + `ci/ios-bundle-check.sh`), moved out of the old single job unchanged | 60 min |
| `ios-viewer-tests`, `release-build`, `migration-matrix`, `parser-fixtures`, `report-receipt-integrity`, `sensitive-export` | unchanged | unchanged |

### Why one build and ten `test-without-building` jobs

Building on each of the ten runners would repeat the ~15–19-minute build ten times (about 3 runner-hours) and put
the build on every batch's critical path. Apple's split — `build-for-testing` once, then `test-without-building
-xctestrun` elsewhere — is the documented way to run built tests on other machines and works on GitHub's macOS
runners because: every `macos-26` runner checks out to the same path (so any absolute path in the `.xctestrun` still
resolves, and it mostly uses `__TESTROOT__`); the products are packed with `tar` (an artifact upload alone drops the
app bundle's symlinks and executable bits); the Debug build is unsigned exactly as before; and each test job refuses to
run when its Xcode differs from the build job's (a runner image can move on during a run). The batch lists are written
once, by the build job, from one enumeration, so every matrix job gets exactly the same deterministic list and the
merge job can tell a missing batch from an empty one.

The products tar is about 1.4 GB (mostly the bundled models); upload and each download take a minute or two. The
repository is public, so hosted minutes and artifact storage cost nothing; the products artifact is kept one day.

### Expected wall time

- Old single job: run 49284699132 (2fc51349) took 4 h 09 min end to end; build-and-test alone ~4 h.
- New critical path for `build-and-test`: build-for-testing ~25–30 min + the slowest batch ~20–25 min (with download)
  + merge and verifiers ~10 min = **about 60–70 minutes** when runners are free.
- GitHub limits a free/public account to **5 concurrent macOS jobs** (seen in run 49344624509: `ios-viewer-tests`
  started only when `parser-fixtures` finished). A full run has 19 macOS jobs and roughly 9 runner-hours of work; with
  5 slots the whole workflow is about **2 h – 2 h 15 min**, bounded by the work, not by any one job
  (`release-build` alone is 1.5–2 h). Still about half of today's run.

### How the suites are dealt

`ci/test-suite-weights.json` lists the measured heavy suites in hosted-runner minutes; every other suite counts
`defaultMinutes` (0.15, about the mean of the rest). The heavy suites go first, each to the least-loaded batch; the rest
follow in sorted order, each to the least-loaded batch (lowest number on a tie), which is a round-robin among the
batches the heavy ones leave room in. `batches.json` records the estimate per batch. Why: the earlier plain round-robin
gave batch 9 the persona walk (`PersonaWalkCaseTests`, one parameterised test, 29.5 min in run 49388527998 and 36 min
in run 49449199973) plus a tenth of everything else — 45.6 min, then over the 50-minute step limit. Now that suite runs
nearly alone (about 36 min estimated) and the others about 20 min each; the step limit is 60 min. When a batch nears
its limit, add its heavy suite to the weights file (the batch logs print each suite's time).

## Targeted mode (daily work only)

Chosen by `ci-mode` when either
- a manual run (**Run workflow**) sets `test_mode` = `targeted` (`targeted_base`, default `origin/main`, is the ref the
  changes are measured against), or
- a pull request from a branch other than `investigations-next` carries the label `ci:targeted` (base: the PR's base
  branch). A label added later applies from the next push.

It runs `architecture-guards` and `targeted-tests` only: one build for testing, then just the KalsmritikoshTests suites
that reference the changed files. Every other job is skipped. The iOS, Release and group jobs do not run.

### `scripts/ci/targeted-tests.sh`

```
scripts/ci/targeted-tests.sh [--base <ref>] [--worktree] [--files <f>...] [--run] [--derived <path>]
                             [--runsometests] [--force] [--max <n>]
```

- Changed files: `git diff --name-only <base>...HEAD` (`--worktree` adds uncommitted and untracked files; `--files`
  gives the list directly).
- Selection (grep, no compiler): a changed test file selects its suites; any other changed Swift file contributes its
  file name, its top-level types and the types it extends (common system types excepted), and every test file naming one
  of them as a whole word selects its suites; other changed files contribute their base name. With `--run` the
  selection is filtered to suites the built target really enumerates.
- **Needs the full run** (exit 3): a change to the Xcode project, an `.xcconfig`, entitlements, a test plan,
  `ci/run-tests-batched.sh` or `ci/test-baseline.json`, or more than `--max` (300) suites. `--force` runs the selection
  anyway (still not release evidence).
- No suite selected: exit 0 with a note (the guards still ran).
- Output: one `KalsmritikoshTests/<Suite>` per line (also `build/targeted/suites.txt`); `--runsometests` prints the JSON
  list for the Xcode MCP `RunSomeTests` tool (`[{"targetName": "KalsmritikoshTests", "testIdentifier": "<Suite>"}]`).
- `--run`: build-for-testing into `build/targeted/derived` (skipped when products are already there), then
  `test-without-building -only-testing:…`; the result bundle `build/targeted/Targeted.xcresult` must show executed tests,
  zero failures and result Passed. `KALS_SIGNED=1` keeps the project's signing for a local run (as for
  `ci/run-tests-batched.sh`).

Daily use on the Mac: `bash scripts/ci/targeted-tests.sh --worktree --runsometests` and pass the list to
`RunSomeTests` in Xcode (or `--run` from a terminal that can open a pseudo terminal; a sandboxed agent shell cannot
launch the test runner).

Examples (measured 2026-12-14): the candidate fix 6985bbe0 (one test file) selects `CaseMapPerfHarnessTests` only;
`Kalsmritikosh/App/Store/Purchase.swift` selects 28 suites; a project-file change exits 3.

## Running the batches on one Mac

`bash ci/run-tests-batched.sh build/derived build/TestResults.xcresult 10` still does everything in turn
(prepare, ten batches, merge), as the single CI job did before 2026-12-14.

## Real-time budgets on hosted runners

Both the batch jobs and `targeted-tests` set `TEST_RUNNER_KALS_HOSTED_CI=1`; xcodebuild forwards it to the test process
as `KALS_HOSTED_CI` (prefix stripped). Tests use it to tell a shared GitHub-hosted runner (a noisy virtual machine) from
real hardware.

`CaseMapPerfHarnessTests/mapStoryBudgets()` (map story §3.7) measures three real-time budgets. The strict budgets apply
on real hardware (any run without `KALS_HOSTED_CI`: a developer Mac, Xcode, a local `ci/run-tests-batched.sh`); on a
hosted runner the two per-frame budgets get a ceiling of twice the budget, which still catches a regression of 2× or
more:

| Budget | Strict (real hardware) | Hosted-runner ceiling | Why |
|---|---|---|---|
| First paint of the Story at 2,000 items | 500 ms | 500 ms (strict) | 32 ms locally, 134 ms on a hosted runner (run 49388527998, batch 8): wide margin |
| Hover hit-test, a query at 1,500 lines | 2 ms | 4 ms | 0.34 ms locally (2026-12-15) but 1.31 ms on the same runner (3.9×), ~65 % of the budget |
| Motion frame at 60 money lines (median of 60 after 5 warm-up) | 4 ms | 8 ms | 1.36 ms locally; 4.05 ms (run 49284699132) and 4.38 ms (run 49388527998, batch 8) on hosted runners |

The measured values and the budget set that applied ("strict (real hardware)" or "hosted-CI ceiling
(KALS_HOSTED_CI)") are in the test's `MAP-STORY-P8-BUDGETS` log line and its `map-story-p8-budgets.txt` attachment.
The strict budgets remain the release claim: they are proven on real hardware, not on a hosted runner.
