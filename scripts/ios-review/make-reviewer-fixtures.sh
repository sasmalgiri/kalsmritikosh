#!/usr/bin/env bash
# iOS completion instructions 2026-12-13 §6 — make the App Review fixtures for one submission.
#
#   scripts/ios-review/make-reviewer-fixtures.sh <output folder>
#
# Asks for the reviewer passphrase (the owner's choice for this submission; typed twice, never echoed). It is written to a
# private temporary file (0600) that only the generator test reads, and the file is deleted when the script ends. The
# fixtures are signed with THROWAWAY keys made during generation (never this Mac's device key), so the snapshot's
# fingerprint changes every time the fixtures are made: give the reviewer the fingerprint from the record printed here.
#
# Output: <output folder>/Kalsmritikosh-Review-Sample.kalsnapshot, <output folder>/Kalsmritikosh-Review-Sync and
# <output folder>/fixture-record.json (fingerprints and expected results; no passphrase). The record is also copied to
# release/ios-review/fixture-record.json for the submission's commit. Put the passphrase only in App Store Connect's review
# notes. Derived data goes to a temporary folder that is removed afterwards.
set -euo pipefail
cd "$(dirname "$0")/../.."
out="${1:?usage: $0 <output folder>}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
if [ -e "$out/Kalsmritikosh-Review-Sample.kalsnapshot" ] || [ -e "$out/Kalsmritikosh-Review-Sync" ]; then
  echo "The output folder already holds review fixtures; choose an empty folder." >&2; exit 1
fi
read -r -s -p "Reviewer passphrase (at least 8 characters): " p1; echo
read -r -s -p "Again: " p2; echo
[ "$p1" = "$p2" ] || { echo "The two entries differ." >&2; exit 1; }
[ "${#p1}" -ge 8 ] || { echo "At least 8 characters." >&2; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
umask 077
printf '%s' "$p1" > "$work/passphrase"
unset p1 p2
export TEST_RUNNER_KALS_REVIEW_OUT="$out"
export TEST_RUNNER_KALS_REVIEW_PASSPHRASE_FILE="$work/passphrase"
DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" xcodebuild test \
  -project Kalsmritikosh.xcodeproj -scheme Kalsmritikosh -destination 'platform=macOS' \
  -derivedDataPath "$work/derived" \
  -only-testing:KalsmritikoshTests/ReviewerFixtureTests/generateForSubmission -quiet
rm -f "$work/passphrase"
[ -f "$out/fixture-record.json" ] || { echo "The generator did not write a record (see the test log)." >&2; exit 1; }
cp "$out/fixture-record.json" release/ios-review/fixture-record.json
echo "Fixtures in $out. Snapshot fingerprint:"
/usr/bin/python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); f=r["snapshotFingerprint"]; print(" ".join(f[i:i+4] for i in range(0,len(f),4)))' "$out/fixture-record.json"
