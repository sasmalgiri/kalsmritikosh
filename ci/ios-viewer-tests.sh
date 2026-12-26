#!/usr/bin/env bash
# iOS completion instructions 2026-12-13, §5 — run the iPhone/iPad app's own tests on a simulator and refuse anything
# that is not a real, complete run: no available simulator, zero tests, a skipped test, a failure or a missing target
# each fail this script. Usage: ci/ios-viewer-tests.sh <derived-data> <result-bundle> [focused|full]
set -euo pipefail
DERIVED="$1"; OUT="$2"; MODE="${3:-focused}"
PROJECT=Kalsmritikosh.xcodeproj; SCHEME=KalsmritikoshViewer

# A real, available iPhone simulator (created on the newest installed iOS runtime if none exists).
RUNTIME=$(xcrun simctl list runtimes available -j | python3 -c 'import json,sys; r=[x for x in json.load(sys.stdin)["runtimes"] if x["platform"]=="iOS" and x["isAvailable"]]; print(sorted(r,key=lambda x:[int(p) for p in x["version"].split(".")])[-1]["identifier"] if r else "")')
[ -n "$RUNTIME" ] || { echo "::error::no iOS simulator runtime is installed — iOS tests unverified"; exit 1; }
# The runtime id goes to python through the environment (an `RT=...` after `-c '…'` would be an argument, not a
# variable — CI 49094677998 found no device that way and fell through to creating one).
UDID=$(xcrun simctl list devices available -j | RT="$RUNTIME" python3 -c 'import json,sys,os; d=json.load(sys.stdin)["devices"].get(os.environ["RT"],[]); p=[x for x in d if x["name"].startswith("iPhone")]; print(p[0]["udid"] if p else "")')
if [ -z "$UDID" ]; then
  # Only a device type this runtime supports: the global device-type list is not ordered by age, and its last iPhone
  # (an iPhone 6s Plus) is refused by an iOS 26 runtime ("Incompatible device", simctl exit 147).
  TYPE=$(xcrun simctl list runtimes available -j | RT="$RUNTIME" python3 -c 'import json,sys,os; r=[x for x in json.load(sys.stdin)["runtimes"] if x["identifier"]==os.environ["RT"]][0]; t=[x for x in r.get("supportedDeviceTypes",[]) if x.get("productFamily")=="iPhone" or x["name"].startswith("iPhone")]; print(t[-1]["identifier"] if t else "")')
  [ -n "$TYPE" ] || { echo "::error::the iOS runtime $RUNTIME supports no iPhone device type — iOS tests unverified"; exit 1; }
  UDID=$(xcrun simctl create "ci-iphone" "$TYPE" "$RUNTIME")
fi
echo "Simulator: $UDID on $RUNTIME"

ONLY=()
if [ "$MODE" = focused ]; then
  # The four critical fixes, the standalone case store (S1/S2), the bundle check and the UI smoke tests (pull requests). `full` runs both targets whole.
  for s in KalsmritikoshViewerTests/ScanCompletenessTests KalsmritikoshViewerTests/ArchiveIsolationTests \
           KalsmritikoshViewerTests/AccessGateTests KalsmritikoshViewerTests/KeepBothTests \
           KalsmritikoshViewerTests/ViewerLibraryTests KalsmritikoshViewerTests/ViewerBundleTests \
           KalsmritikoshViewerTests/StandaloneCaseStoreTests \
           KalsmritikoshViewerTests/StandaloneSliceTests KalsmritikoshViewerTests/StandaloneContinuityTests \
           KalsmritikoshViewerTests/ProfessionalPilotTests \
           KalsmritikoshViewerTests/ProfessionalExpansionTests \
           KalsmritikoshViewerTests/SpatialMapFeatureTests KalsmritikoshViewerTests/SpatialMapCoreTests KalsmritikoshViewerTests/SpatialSceneTests KalsmritikoshViewerTests/SpatialInteractionTests KalsmritikoshViewerTests/ViewerSpatialAdapterTests KalsmritikoshViewerTests/ViewerSpatialJourneyTests KalsmritikoshViewerTests/ChronologyOriginalTests KalsmritikoshViewerTests/SpatialRecoveryModelTests KalsmritikoshViewerTests/SpatialEvidenceJourneyTests KalsmritikoshViewerTests/SpatialGraphQualityTests \
           KalsmritikoshViewerUITests; do ONLY+=("-only-testing:$s"); done
fi

rm -rf "$OUT"
# Signed to run locally (no certificate, no account), not unsigned: an unsigned simulator app has no entitlements, so
# the Keychain refuses it (errSecMissingEntitlement) and every test that opens an archive fails on saving the sync key
# (CI 49138927124: ViewerLibraryTests, library.isOpen false).
# `full` leaves ONLY empty; macOS's bash 3.2 under `set -u` calls "${ONLY[@]}" of an empty array unbound, so it is
# expanded only when set (CI 51619776195: the full run stopped here before any test ran).
set +e
xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -resultBundlePath "$OUT" \
  -skipMacroValidation CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  -parallel-testing-enabled NO ${ONLY[@]+"${ONLY[@]}"} test > ios-tests.log 2>&1
RC=$?
set -e
grep -E "error:|TEST (SUCCEEDED|FAILED)|Test run with" ios-tests.log | tail -20 || true

SUMMARY=$(xcrun xcresulttool get test-results summary --path "$OUT" --format json 2>/dev/null || true)
[ -n "$SUMMARY" ] || { echo "::error::no test results — the iOS tests did not run"; exit 1; }
echo "$SUMMARY" | python3 -c '
import json, sys
s = json.load(sys.stdin)
total, passed, failed, skipped = s.get("totalTestCount", 0), s.get("passedTests", 0), s.get("failedTests", 0), s.get("skippedTests", 0)
result = s.get("result")   # no quotes inside the f-strings: the runner Python (< 3.12) rejects them (CI 49138927124)
print(f"iOS tests: total={total} passed={passed} failed={failed} skipped={skipped} result={result}")
bad = []
if total == 0 or passed == 0: bad.append("zero tests executed")
if failed: bad.append(f"{failed} failed")
if skipped: bad.append(f"{skipped} skipped (a skipped required test is unverified)")
if result not in ("Passed",): bad.append(f"result {result}")
if bad:
    print("::error::iOS tests unverified: " + "; ".join(bad)); sys.exit(1)
'
[ $RC -eq 0 ] || { echo "::error::xcodebuild test exited $RC"; exit 1; }
