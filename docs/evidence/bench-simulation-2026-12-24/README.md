# The bench simulated before CI (2026-12-24)

Owner 2026-12-24: "also build the loop you just told me in this and simulate before ci run". The evaluation key had reached
its account's spending limit, so the loop was simulated with no AI and no cost: `bash scripts/eval/bench.sh quick|full
--simulate` (`scripts/eval/bench-simulate.sh`).

| Step | quick (12 cases) | full (60 cases) |
|---|---|---|
| build: the real generator makes every case's files (PDF, scan, photo, handwriting, Word, Excel, PowerPoint, CSV, web page, chat log, e-mail with attachments, recording, video) and questions.json | PASS 12/12 | PASS 60/60 |
| replay: the app's recorded live answers (22–24 December) stand in for the live run | PASS 12/12 | PASS 60/60 |
| grade: offline key-fact matcher, report and scratch baseline | PASS — 80 of 96 (83.3 %) | PASS — 407 of 480 (84.8 %) |
| gate: the unchanged run passes against its baseline | PASS | PASS |
| gate: a planted wrong fact and a planted drop FAIL the run, and the report lists both | PASS | PASS |

Wall time: about 2 minutes (quick) and 9 minutes (full).

The offline grader only checks that the key's figures, identifiers and names appear in the answer exactly as written. It
tests the loop, not answer quality, and it cannot find a wrong fact. It scores lower than the agent's hand grading of the
same answers (about 95 % / 92 %), because a fact written another way ("nine" for 9, "Ms Mendes" for "K. Mendes") is not
found. Its losses fall where the live runs found them: speech in recordings and videos, hidden conclusions, misread
handwriting and scans.

Not simulated: working a case through the app with the AI (the live harness `five-cases-live.sh`, used for the 60 live
cases), and the AI grader (`bench_grade.py` without `--offline`). The AI grader's calibration and the first real baseline
wait on the key's limit (`docs/BENCH.md`).

Files: `quick-report.md`, `full-report.md` (the simulation's reports) and `full-planted-report.md` (the planted failure).
They hold case titles and scores only, never a key.
