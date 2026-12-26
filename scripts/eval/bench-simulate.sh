#!/bin/bash
# The bench's simulation (owner 2026-12-24: "build the loop … and simulate before ci run"): every step of the loop
# without the app's AI, the evaluation key or any cost, so the loop is known to work before a paid run.
#
#   1. build   the cases' files from their specs (the real generator, every file type incl. recordings and video)
#   2. replay  the app's recorded live answers for those cases (docs/evidence/subject-cases-2026-12-22 and
#              niche-cases-2026-12-24) — in place of working the case through the app with the AI
#   3. grade   with the offline key-fact matcher (bench_grade.py --offline) and write the report
#   4. gate    set a scratch baseline from the run, then plant a wrong fact and a drop and check the gate FAILS, and that
#              the unchanged run PASSES against it
#
# Usage: bash scripts/eval/bench-simulate.sh <case-id ...>  (normally through `bench.sh quick|full --simulate`)
# Prints SIM PASS/FAIL per step; exit 0 only when every step passes. Nothing is written to ci/bench-baseline.json.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SPECS="${BENCH_SPECS:-$HOME/CaseBench/specs}"
OUT="${OUT:-$HOME/CaseBench/runs/simulate-$(date +%Y%m%d-%H%M)}"
CASE_ROOT="$OUT/cases"
CASES=("$@")
[ ${#CASES[@]} -gt 0 ] || { echo "usage: bench-simulate.sh <case-id ...>"; exit 2; }
mkdir -p "$OUT"
fails=0
step() { if [ "$1" = 0 ]; then echo "SIM PASS $2"; else echo "SIM FAIL $2"; fails=$((fails + 1)); fi; }
cd "$ROOT" || exit 2

# 1. build
SUBJECT_SPECS="$SPECS" SUBJECT_OUT="$CASE_ROOT" python3 scripts/eval/subject_cases.py "${CASES[@]}" > "$OUT/build.log" 2>&1
built=0
for c in "${CASES[@]}"; do [ "$(ls "$CASE_ROOT/$c" 2>/dev/null | wc -l)" -ge 10 ] && built=$((built + 1)); done
python3 - "$CASE_ROOT/questions.json" "${CASES[@]}" <<'EOF'
import json, sys
q = json.load(open(sys.argv[1]))
sys.exit(0 if all(c in q and len(q[c]["questions"]) == 8 for c in sys.argv[2:]) else 1)
EOF
qok=$?
[ "$built" = "${#CASES[@]}" ] && [ "$qok" = 0 ]; step $? "build: ${built}/${#CASES[@]} cases with 10+ files each, questions.json for the run"

# 2. replay
replayed=0
for c in "${CASES[@]}"; do
  src=""
  for d in docs/evidence/subject-cases-2026-12-22/answers docs/evidence/niche-cases-2026-12-24/answers; do
    [ -s "$d/$c.md" ] && src="$d/$c.md" && break
  done
  [ -n "$src" ] || continue
  mkdir -p "$OUT/run/$c"; cp "$src" "$OUT/run/$c/answers.md"
  [ -s "${src%.md}-readings.txt" ] && cp "${src%.md}-readings.txt" "$OUT/run/$c/readings.txt"
  grep -q "spend after this case" "$OUT/run/$c/answers.md" || echo "spend after this case: (replayed record)" >> "$OUT/run/$c/answers.md"
  replayed=$((replayed + 1))
done
[ "$replayed" = "${#CASES[@]}" ]; step $? "replay: ${replayed}/${#CASES[@]} recorded live answer sets"

# 3. grade + report, with a scratch baseline
export BENCH_BASELINE="$OUT/sim-baseline.json" BENCH_SPECS="$SPECS"
rm -f "$BENCH_BASELINE"
python3 scripts/eval/bench_grade.py "$OUT/run" --offline --set-baseline > "$OUT/grade-1.log" 2>&1
r=$?
graded=$(ls "$OUT"/run/*/grade-offline.json 2>/dev/null | wc -l | tr -d ' ')
[ "$r" = 0 ] && [ "$graded" = "${#CASES[@]}" ] && [ -s "$OUT/run/bench-report.md" ] && [ -s "$BENCH_BASELINE" ]
step $? "grade: ${graded} cases graded, report and scratch baseline written ($(grep -o '[0-9.]* of [0-9]* ([0-9.]* %)' "$OUT/run/bench-report.md" | head -1))"

# 4. the gate — the same run against its own baseline passes …
python3 scripts/eval/bench_grade.py "$OUT/run" --offline > "$OUT/grade-2.log" 2>&1
step $? "gate: the unchanged run passes against its baseline"
# … a planted wrong fact and a planted drop fail it, and the report names both
first="${CASES[0]}"
python3 - "$OUT/run/$first/grade-offline.json" <<'EOF'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["grades"][0]["wrong_fact"] = True; d["grades"][0]["cause"] = "wrong"; d["grades"][0]["note"] = "PLANTED by the simulation"
for g in d["grades"][1:]:
    g["score"] = 0.0; g["cause"] = "plumbing"; g["note"] = "PLANTED by the simulation"
json.dump(d, open(p, "w"), indent=1)
EOF
python3 scripts/eval/bench_grade.py "$OUT/run" --offline > "$OUT/grade-3.log" 2>&1
r=$?
cp "$OUT/run/bench-report.md" "$OUT/planted-report.md"
[ "$r" = 1 ] && grep -q "stated a wrong fact" "$OUT/planted-report.md" && grep -q "Lower than the baseline" "$OUT/planted-report.md"
step $? "gate: a planted wrong fact and drop FAIL the run, and the report lists both"
# put the real grades back (the report of the run is the unplanted one)
python3 scripts/eval/bench_grade.py "$OUT/run" --offline --regrade > "$OUT/grade-4.log" 2>&1

echo "simulation: $OUT ($fails failed step(s)); report $OUT/run/bench-report.md"
[ "$fails" = 0 ]
