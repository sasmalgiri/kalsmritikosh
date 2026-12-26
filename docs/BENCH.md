# The bench — the app's standing test loop

Owner 2026-12-24: "yes to testing loop". Every release, and after any change to how the app reads or answers, the same
fictional cases are worked through the Mac app live and graded against hidden answer keys. A miss becomes a fix plus a
unit test; the bench shows that the fix holds and that nothing else got worse.

## What it is

- **60 cases** (the subject cases of 2026-12-22 and the niche cases of 2026-12-24): nine professions, every file type
  (born-digital and scanned PDF, phone photo, handwriting, Word, Excel, PowerPoint, CSV, web page, chat log, e-mail with
  attachments, recordings, videos), eight questions each, some unanswerable.
- **Specs and keys** stay outside the repository in `~/CaseBench/specs` (one JSON per case; format in `SCHEMA.md` there).
  They are never committed, and the app never sees a key.
- **The run**: `scripts/eval/subject_cases.py` builds the files; `scripts/eval/five-cases-live.sh` works each case through
  the app (new case, add documents, Auto-fill, approve every machine reading as read, ask the eight questions).
- **The grader**: `scripts/eval/bench_grade.py` has an AI grader score each answer 1 / 0.5 / 0 against the key and the
  case's documents, flag any wrong fact, and name the cause of every lost point: speech, reading, held, declined,
  plumbing or partial. This is agent grading, not a person's, and every report says so.
- **The baseline**: `ci/bench-baseline.json` holds only question ids and scores. A run **fails** when any answer states a
  wrong fact, or when the score on the same cases falls more than 3 points below the baseline. Questions that went down
  or up are listed one by one.

## How to run

```
bash scripts/eval/bench.sh quick        # 12 cases: every profession and file type, 3 cyber cases — about USD 18, 3–4 h
bash scripts/eval/bench.sh full         # all 60 — about USD 90, 15–18 h
bash scripts/eval/bench.sh s37-simswap  # named cases
bash scripts/eval/bench.sh quick --set-baseline   # after a run you accept: it becomes the baseline
bash scripts/eval/bench.sh quick --simulate      # the whole loop with no AI and no cost, in minutes
```

`--simulate` builds the cases' files with the real generator and replays the app's recorded live answers. It grades them
with an offline key-fact matcher and checks the gate: the unchanged run passes, and a planted wrong fact and drop fail
it. It shows the loop works before a paid run; it does not measure answer quality
(`docs/evidence/bench-simulation-2026-12-24/`).

It needs:
- the Debug build (build the Kalsmritikosh scheme first);
- the evaluation key in the keychain (`kalsmritikosh.eval-key`);
- an unlocked screen. The run drives the app's window, so the Mac can't be used meanwhile.

It first checks that the key works and that its account has not reached its spending limit. The report is
`~/CaseBench/runs/bench-<date>/bench-report.md`. To grade a run again: `python3 scripts/eval/bench_grade.py <run-dir> --regrade`.

## The loop

1. Run `quick` before every release, and `full` before a major one.
2. For every lost point, check its cause. Fix it when it is a defect: add a unit test with the shape that failed (see
   `SubjectCaseHoldsTests`), plus a new case if the failure was a new kind of document.
3. Run the bench again. Make the run the baseline (`--set-baseline`) when it is accepted.
4. Grow the set: when a customer-reported kind of case fails, write a fictional case like it, with its key, into
   `~/CaseBench/specs`.
