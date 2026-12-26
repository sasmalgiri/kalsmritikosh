#!/usr/bin/env bash
# iOS completion instructions 2026-12-13, §5 item 4 — the built iPhone/iPad app carries what it claims: all 11
# languages (the viewer's words and the permission strings), the privacy manifest, the fictional sample, the icon, the
# kept bundle identifier, a version and build number, both device families and the SQLCipher framework.
# Usage: ci/ios-bundle-check.sh <path to KalsmritikoshViewer.app>
set -euo pipefail
APP="$1"; PL="$APP/Info.plist"; fail=0
need() { if [ ! -e "$APP/$1" ]; then echo "::error::missing $1 in the built app"; fail=1; fi; }
need en.lproj/Viewer.strings   # English permission strings are the Info.plist values themselves
for l in de es fr hi it ja ko pt-BR zh-Hans zh-Hant; do need "$l.lproj/Viewer.strings"; need "$l.lproj/InfoPlist.strings"; done
need PrivacyInfo.xcprivacy; need SampleArchive.json; need Assets.car; need Frameworks/SQLCipher.framework
plutil -lint "$APP/PrivacyInfo.xcprivacy" >/dev/null || { echo "::error::privacy manifest does not parse"; fail=1; }
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PL")" = "ecosanskritiinnovation.KalsmritikoshViewer" ] || { echo "::error::bundle identifier changed"; fail=1; }
for k in CFBundleShortVersionString CFBundleVersion NSFaceIDUsageDescription NSCameraUsageDescription NSMicrophoneUsageDescription NSSpeechRecognitionUsageDescription; do
  /usr/libexec/PlistBuddy -c "Print :$k" "$PL" >/dev/null 2>&1 || { echo "::error::Info.plist has no $k"; fail=1; }
done
plutil -extract CFBundleIcons xml1 -o - "$PL" | grep -q "<string>AppIcon</string>" || { echo "::error::no AppIcon"; fail=1; }
FAM=$(plutil -extract UIDeviceFamily json -o - "$PL"); [ "$FAM" = "[1,2]" ] || { echo "::error::device families $FAM, expected iPhone and iPad"; fail=1; }
for l in de ja zh-Hant; do
  plutil -convert json -o - "$APP/$l.lproj/InfoPlist.strings" | grep -q NSFaceIDUsageDescription || { echo "::error::$l has no Face ID purpose string"; fail=1; }
done
[ $fail -eq 0 ] && echo "iOS bundle check: 11 languages, privacy manifest, sample, icon, identity, families, SQLCipher — OK"
exit $fail
