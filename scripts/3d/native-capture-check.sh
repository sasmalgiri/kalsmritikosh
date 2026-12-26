#!/usr/bin/env bash
# 3D kit (owner instructions 2026-12-15) §7 "Run the comparison" — run the kit's own checker on the app's native capture.
#   scripts/3d/native-capture-check.sh                 run SpatialMapCoreTests/nativeCapture on this Mac (xcodebuild,
#                                                      derived data under /tmp, deleted after), then check
#   scripts/3d/native-capture-check.sh RESULT.xcresult  check the native-capture.json attachment of an existing run
#   scripts/3d/native-capture-check.sh CONSOLE.txt      check the NATIVE-CAPTURE-JSON line of a test console log
# Writes build/3d/native-capture.json and build/3d/checker.log; exits non-zero when the checker fails.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
KIT="$ROOT/docs/owner-instructions-2026-12-15/3d-kit"
OUT="$ROOT/build/3d"; mkdir -p "$OUT"
CAP="$OUT/native-capture.json"
SRC="${1:-}"
CLEAN=""
if [ -z "$SRC" ]; then
  DD="$(mktemp -d /tmp/3d-capture-dd.XXXXXX)"; CLEAN="$DD"
  trap '[ -n "$CLEAN" ] && rm -rf "$CLEAN"' EXIT
  SRC="$DD/capture.xcresult"
  xcodebuild -project "$ROOT/Kalsmritikosh.xcodeproj" -scheme Kalsmritikosh -destination 'platform=macOS' \
    -derivedDataPath "$DD/dd" -resultBundlePath "$SRC" -skipMacroValidation \
    "-only-testing:KalsmritikoshTests/SpatialMapCoreTests/nativeCapture()" test > "$OUT/xcodebuild.log" 2>&1 || true
fi
rm -f "$CAP"
if [ -d "$SRC" ]; then
  EXP="$(mktemp -d /tmp/3d-capture-att.XXXXXX)"
  xcrun xcresulttool export attachments --path "$SRC" --output-path "$EXP" >/dev/null
  FOUND="$(python3 - "$EXP" <<'PY'
import json, sys, os
d = sys.argv[1]
for t in json.load(open(os.path.join(d, "manifest.json"))):
    for a in t.get("attachments", []):
        if a.get("suggestedHumanReadableName", "").startswith("native-capture"):
            print(os.path.join(d, a["exportedFileName"])); sys.exit(0)
PY
)"
  [ -n "$FOUND" ] && cp "$FOUND" "$CAP"
  rm -rf "$EXP"
else
  grep -h -o 'NATIVE-CAPTURE-JSON {.*' "$SRC" | head -1 | sed 's/^NATIVE-CAPTURE-JSON //' > "$CAP" || true
fi
[ -s "$CAP" ] || { echo "no native capture found in $SRC" >&2; exit 1; }
cd "$KIT"
python3 check_reference.py "$CAP" 2>&1 | tee "$OUT/checker.log"
