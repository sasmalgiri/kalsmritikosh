#!/usr/bin/env bash
#
# CI-001B — run one specialized test group defined by a manifest, into isolated build paths, then
# verify its .xcresult. Each group gets its own DerivedData / result bundle / logs so the jobs are
# independent and parallelizable.
#
# Usage: ci/run-xcode-test-group.sh ci/test-groups/<group>.json
#
set -euo pipefail   # pipefail => every `| tee` pipeline propagates the real exit code

GROUP_JSON="${1:?group manifest required}"
GROUP="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['group'])" "$GROUP_JSON")"
OUT="build/${GROUP}"
rm -rf "$OUT"; mkdir -p "$OUT"

# Build the -only-testing arguments from the manifest selectors (bash 3.2-safe: no mapfile).
ONLY=()
while IFS= read -r sel; do
  [ -n "$sel" ] && ONLY+=("-only-testing:${sel}")
done < <(python3 -c "import json,sys; [print(s) for s in json.load(open(sys.argv[1]))['selectors']]" "$GROUP_JSON")

# Same labelled runner-OS deployment-target compatibility override as the full-suite job: the hosted
# macOS 26 runner can be a point release below the pinned test deployment target, which blocks test
# EXECUTION. This is a compatibility override within the macOS 26 floor, NOT proof the pinned point
# release passed.
DEPLOY="$(sw_vers -productVersion | cut -d. -f1-2)"
echo "[${GROUP}] runner macOS $(sw_vers -productVersion) — MACOSX_DEPLOYMENT_TARGET=${DEPLOY}; ${#ONLY[@]} selectors"

# Compile watch (2026-12-07): two runs stalled inside one compiler batch for an hour with no output. A compiler process
# alive for 8 minutes is sampled once — its primary files and the top of its stack are printed as COMPILE-WATCH lines —
# so the job log names the hung code and the compiler phase. Diagnostic only; it never stops the build.
(
  seen=" "
  while sleep 60; do
    for pid in $(pgrep -x swift-frontend || true); do
      case "$seen" in *" $pid "*) continue ;; esac
      secs=$(ps -o etime= -p "$pid" 2>/dev/null | awk -F'[-:]' '{ n=NF; s=$n+($(n-1))*60; if (n>=3) s+=$(n-2)*3600; if (n>=4) s+=$(n-3)*86400; print s }')
      [ -n "$secs" ] && [ "$secs" -ge 480 ] || continue
      seen="$seen$pid "
      echo "COMPILE-WATCH pid $pid running ${secs}s; primary files:"
      ps -o command= -p "$pid" | tr ' ' '\n' | grep -A1 -- '-primary-file' | grep '\.swift$' | sed 's#.*/#COMPILE-WATCH   #'
      sample "$pid" 5 -file "/tmp/compile-watch-$pid.txt" >/dev/null 2>&1 || true
      grep -E '^ +[+!:| ]*[0-9]+ ' "/tmp/compile-watch-$pid.txt" 2>/dev/null | head -80 | sed 's/^/COMPILE-WATCH /'
    done
  done
) &
WATCH_PID=$!
trap 'kill "$WATCH_PID" 2>/dev/null || true' EXIT

xcodebuild \
  -project Kalsmritikosh.xcodeproj \
  -scheme Kalsmritikosh \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "${OUT}/DerivedData" \
  -resultBundlePath "${OUT}/Results.xcresult" \
  -skipMacroValidation \
  MACOSX_DEPLOYMENT_TARGET="${DEPLOY}" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_ALLOWED=NO \
  "${ONLY[@]}" \
  test 2>&1 | tee "${OUT}/test.log"

bash ci/verify-xcresult-group.sh "$GROUP_JSON" "${OUT}/Results.xcresult" 2>&1 | tee "${OUT}/verify.log"
