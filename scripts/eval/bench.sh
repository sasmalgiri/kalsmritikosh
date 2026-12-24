#!/bin/bash
# The bench — the app's standing test loop (owner 2026-12-24: "yes to testing loop"). Before every release (and after any
# change to reading or answering): build the bench cases' files, work each case through the Mac app live (the AI on the
# evaluation key), have the AI grader score every answer against its hidden key and the case's documents, and compare
# with the baseline. FAIL when any answer states a wrong fact or the score falls more than 3 points on the same cases.
#
# Usage: bash scripts/eval/bench.sh quick|full|<case-id ...> [--set-baseline] [--simulate]
#   --simulate  the whole loop without the app's AI or any cost (scripts/eval/bench-simulate.sh): minutes, not hours
#   quick  12 cases (every profession, every file type, three cyber cases) — about USD 18 and 3–4 hours
#   full   all 60 cases                                                     — about USD 90 and 15–18 hours
# Runs in the background (log: $OUT/bench.log); the screen must stay unlocked, and the Mac is not usable meanwhile (the
# run drives the app's window). Needs the Debug build (build the Kalsmritikosh scheme first) and the case specs with
# their keys in ~/CaseBench/specs (outside the repository; never committed). Report: $OUT/bench-report.md.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SPECS="${BENCH_SPECS:-$HOME/CaseBench/specs}"
SET="${1:-}"; shift || true
EXTRA=(); SIMULATE=0
for a in "$@"; do [ "$a" = "--set-baseline" ] && EXTRA+=("--set-baseline"); [ "$a" = "--simulate" ] && SIMULATE=1; done
QUICK=(s05-cyber s16-tradesecret s17-pharmabribery s20-bankruptcy s21-stagedcrash s10-sports s09-clinical s30-adoption
       s34-romancescam s37-simswap s44-darkwebshop s57-patentmill)
case "$SET" in
  quick) CASES=("${QUICK[@]}") ;;
  full)  CASES=($(cd "$SPECS" && ls s*.json | sed 's/\.json$//')) ;;
  ""|-h|--help) sed -n 2,13p "$0"; exit 2 ;;
  *) CASES=("$SET"); for a in "$@"; do case "$a" in --*) ;; *) CASES+=("$a") ;; esac; done ;;
esac
[ -d "$SPECS" ] || { echo "FAIL no case specs at $SPECS"; exit 2; }
for c in "${CASES[@]}"; do [ -s "$SPECS/$c.json" ] || { echo "FAIL no spec for $c"; exit 2; }; done
if [ "$SIMULATE" = 1 ]; then
  exec bash "$ROOT/scripts/eval/bench-simulate.sh" "${CASES[@]}"
fi
# One live run at a time: a second one quits the first one's app.
pgrep -f five-cases-live.sh >/dev/null && { echo "REFUSED: a live run is already going"; exit 1; }
# The key must work before hours of live run start (a spending limit reached shows here).
python3 "$ROOT/scripts/eval/bench_grade.py" --preflight || exit 2

export OUT="${OUT:-$HOME/CaseBench/runs/bench-$(date +%Y%m%d-%H%M)}"
CASE_ROOT="${CASE_ROOT:-/tmp/bench-cases}"
mkdir -p "$OUT"
(
  cd "$ROOT" || exit 1
  echo "bench $SET: ${#CASES[@]} cases → $OUT ($(date))"
  SUBJECT_SPECS="$SPECS" SUBJECT_OUT="$CASE_ROOT" python3 scripts/eval/subject_cases.py "${CASES[@]}" || { echo "FAIL building the case files"; exit 2; }
  pkill -f "MacOS/Kalsmritikosh" 2>/dev/null; sleep 2
  CASE_ROOT="$CASE_ROOT" REVIEW=1 bash scripts/eval/five-cases-live.sh "${CASES[@]}"
  echo "live run finished ($(date)); grading"
  BENCH_SPECS="$SPECS" python3 scripts/eval/bench_grade.py "$OUT" "${EXTRA[@]}"
  echo "bench exit $? ($(date))"
) > "$OUT/bench.log" 2>&1 &
pid=$!
nohup caffeinate -dimsu -w "$pid" >/dev/null 2>&1 &
echo "bench started ($pid): ${#CASES[@]} cases; log $OUT/bench.log; report $OUT/bench-report.md"
