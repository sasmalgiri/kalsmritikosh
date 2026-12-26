#!/bin/bash
# Run the whole KalsmritikoshTests target as BATCHES of suites, each in a fresh test host,
# then merge the result bundles into one .xcresult for ci/verify-xcresult-tests.sh.
#
# Why batches: Swift Testing starts every test in the host at once. With ~5,000 tests on a
# 3-core runner, wall-clock time per test stretches until a test with a `.timeLimit` expires;
# xcodebuild then kills the host and every test still in flight in it is recorded as failed
# (832 at once on 2026-10-17). A batch keeps contention bounded, and a host restart costs
# only that batch. Every test still runs; nothing is skipped.
#
# usage (one machine, every batch in turn — local runs):
#   ci/run-tests-batched.sh <derivedDataPath> <output.xcresult> [batches]
# usage (split across machines — the hosted CI matrix, 2026-12-14, see docs/ci/CI_MODES.md):
#   ci/run-tests-batched.sh --prepare   <derivedDataPath> <workDir> [batches]
#       build-for-testing, enumerate, write <workDir>/batch-1.txt … batch-N.txt (deterministic: the
#       sorted suite list dealt by estimated minutes — ci/test-suite-weights.json names the measured heavy
#       suites, every other suite counts the same small default, so they are dealt round-robin among the
#       batches the heavy ones leave room in) and <workDir>/batches.json (N, suite and test counts, estimates).
#   ci/run-tests-batched.sh --run-batch <derivedDataPath> <workDir> <n>
#       run batch n from the prepared lists with test-without-building against the .xctestrun in
#       <derivedDataPath>/Build/Products (the products may come from another machine).
#   ci/run-tests-batched.sh --merge     <workDir> <output.xcresult>
#       check every batch bundle named by batches.json is present and executed tests, then merge.
set -uo pipefail

MODE=all
case "${1:-}" in
  --prepare|--run-batch|--merge) MODE="${1#--}"; shift ;;
esac

COMMON_FOR() {
  COMMON=(-project Kalsmritikosh.xcodeproj -scheme Kalsmritikosh -configuration Debug
          -destination 'platform=macOS' -derivedDataPath "$1" -skipMacroValidation)
  # CI builds unsigned. KALS_SIGNED=1 keeps the project's signing for a local run (an unsigned host
  # cannot read a repository kept under ~/Downloads, which privacy protection guards).
  [ "${KALS_SIGNED:-0}" = 1 ] || COMMON+=(CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO)
}

prepare() {  # <derived> <work> <batches>
  local derived="$1" work="$2" batches="$3"
  COMMON_FOR "$derived"
  rm -rf "$work"
  mkdir -p "$work"
  echo "== build-for-testing"
  xcodebuild "${COMMON[@]}" build-for-testing > "$work/build-for-testing.log" 2>&1 \
    || { tail -50 "$work/build-for-testing.log"; echo "::error::build-for-testing failed"; return 1; }
  echo "== enumerate"
  xcodebuild "${COMMON[@]}" test-without-building -enumerate-tests \
    -test-enumeration-style flat -test-enumeration-format json \
    -test-enumeration-output-path "$work/tests.json" > "$work/enumerate.log" 2>&1 \
    || { tail -50 "$work/enumerate.log"; echo "::error::test enumeration failed"; return 1; }
  python3 - "$work/tests.json" "$work" "$batches" "$(dirname "$0")/test-suite-weights.json" <<'PY'
import json, os, sys
path, work, n, weights_path = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
d = json.load(open(path))
ids = [t["identifier"] for v in d["values"] for t in v["enabledTests"] + v.get("disabledTests", [])]
suites = sorted({"/".join(i.split("/")[:2]) for i in ids if i.count("/") >= 2})
if not suites:
    sys.exit("no suites enumerated")
# Dealt by estimated minutes (2026-12-15): a round-robin deal gave batch 9 the persona walk (one test, 29-36 min on a
# hosted runner) plus a tenth of everything else, 45-50 min against the 50-minute step limit (runs 49388527998,
# 49449199973). The heavy suites go first, each to the least-loaded batch; every other suite counts the same default,
# so they are dealt in sorted order to the least-loaded batch (lowest number on a tie) — round-robin among the batches
# the heavy ones leave room in, which keeps related (alphabetically adjacent) suites apart. Deterministic.
w = json.load(open(weights_path)) if os.path.exists(weights_path) else {}
heavy = {k: float(v) for k, v in w.get("minutes", {}).items() if k in suites}
default = float(w.get("defaultMinutes", 0.15))
load = [0.0] * n
parts = [[] for _ in range(n)]
order = sorted(heavy, key=lambda s: (-heavy[s], s)) + [s for s in suites if s not in heavy]
for s in order:
    b = min(range(n), key=lambda i: (load[i], i))
    parts[b].append(s)
    load[b] += heavy.get(s, default)
counts = []
for b in range(n):
    part = sorted(parts[b])
    counts.append(len(part))
    with open(f"{work}/batch-{b + 1}.txt", "w") as f:
        f.write("\n".join(part) + "\n")
json.dump({"batches": n, "suites": len(suites), "tests": len(ids), "suitesPerBatch": counts,
           "estimatedMinutes": [round(x, 1) for x in load], "heavySuites": heavy},
          open(f"{work}/batches.json", "w"), indent=1)
print(f"{len(ids)} tests in {len(suites)} suites -> {n} batches (estimated minutes {[round(x) for x in load]})")
PY
  [ $? -eq 0 ] || { echo "::error::could not split the suites into batches"; return 1; }
}

# run_batch <work> <n> <xcodebuild destination/target args...>
run_batch() {
  local work="$1" n="$2"; shift 2
  local b="batch-$n" list="$work/batch-$n.txt"
  [ -s "$list" ] || { echo "::error::$b: no suite list at $list"; return 1; }
  local args=()
  while IFS= read -r s; do [ -n "$s" ] && args+=("-only-testing:$s"); done < "$list"
  [ "${#args[@]}" -gt 0 ] || { echo "::error::$b: the suite list is empty"; return 1; }
  rm -rf "$work/$b.xcresult"
  echo "== $b (${#args[@]} suites) $(date +%H:%M:%S)"
  # -parallel-testing-enabled NO: the scheme marks the target parallelizable, and on the hosted runner
  # Xcode then starts two test-host clones that EACH ran the whole batch of Swift Testing suites — every
  # test executed twice (2026-11-07: 1,226 runs of 594 tests in batch 8), doubling the time until the
  # step's 75-minute limit cut batch 10 off, and two copies racing on one machine made tests flaky.
  # Swift Testing still runs the batch's tests concurrently inside the one host.
  local rc=0
  if xcodebuild "$@" -parallel-testing-enabled NO "${args[@]}" \
       -resultBundlePath "$work/$b.xcresult" > "$work/$b.log" 2>&1; then
    echo "   passed"
  else
    rc=1
    echo "::error::$b failed"
    grep -E "Test case .*' failed|hung before|Restarting after" "$work/$b.log" | sort -u | head -40
  fi
  # The console log of every batch is uploaded as one test.log.
  cat "$work/$b.log" >> test.log
  return $rc
}

merge() {  # <work> <out>
  local work="$1" out="$2"
  [ -s "$work/batches.json" ] || { echo "::error::no batches.json in $work — the batches were never prepared"; return 1; }
  local n missing=0
  n="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['batches'])" "$work/batches.json")" \
    || { echo "::error::unreadable batches.json"; return 1; }
  local bundles=()
  for i in $(seq 1 "$n"); do
    local bundle="$work/batch-$i.xcresult"
    if [ ! -d "$bundle" ]; then
      echo "::error::batch-$i: no result bundle (the batch did not run, was cancelled or timed out)"; missing=1; continue
    fi
    # A bundle with no executed test (a host that never started, a cancelled run) is not a batch.
    local line
    line="$(xcrun xcresulttool get test-results summary --path "$bundle" --format json 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    print("UNREADABLE"); sys.exit(0)
ex = int(d.get("passedTests", 0)) + int(d.get("failedTests", 0)) + int(d.get("expectedFailures", 0))
print("%d %s total=%s failed=%s skipped=%s" % (ex, d.get("result", "Unknown"), d.get("totalTestCount", 0),
                                               d.get("failedTests", 0), d.get("skippedTests", 0)))
')"
    echo "batch-$i: ${line:-UNREADABLE}"
    case "$line" in
      ""|UNREADABLE|"0 "*) echo "::error::batch-$i: the result bundle records no executed test"; missing=1; continue ;;
    esac
    bundles+=("$bundle")
  done
  [ "$missing" = 0 ] || { echo "::error::one or more batches are missing, empty or cancelled — the full suite did not run"; return 1; }
  echo "== merge (${#bundles[@]} bundles)"
  rm -rf "$out"
  xcrun xcresulttool merge "${bundles[@]}" --output-path "$out" \
    || { echo "::error::could not merge the batch result bundles"; return 1; }
}

case "$MODE" in
  prepare)
    prepare "$1" "$2" "${3:-10}"; exit $? ;;
  run-batch)
    DERIVED="$1"; WORK="$2"; N="$3"
    XCTESTRUN="$(ls "$DERIVED"/Build/Products/*.xctestrun 2>/dev/null | head -1)"
    [ -n "$XCTESTRUN" ] || { echo "::error::no .xctestrun under $DERIVED/Build/Products — the built products are missing"; exit 1; }
    echo "xctestrun: $XCTESTRUN"
    run_batch "$WORK" "$N" test-without-building -xctestrun "$XCTESTRUN" -destination 'platform=macOS'
    exit $? ;;
  merge)
    merge "$1" "$2"; exit $? ;;
  all)
    DERIVED="$1"; OUT="$2"; BATCHES="${3:-10}"
    WORK="$(dirname "$OUT")/batches"
    rm -rf "$OUT"
    prepare "$DERIVED" "$WORK" "$BATCHES" || exit 1
    COMMON_FOR "$DERIVED"
    failed=0
    for n in $(seq 1 "$BATCHES"); do
      run_batch "$WORK" "$n" "${COMMON[@]}" test-without-building || failed=1
    done
    merge "$WORK" "$OUT" || exit 1
    exit $failed ;;
esac
