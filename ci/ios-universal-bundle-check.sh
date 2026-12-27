#!/usr/bin/env bash
# One universal app (owner 2026-12-26) — the Mac app's own target built for iPhone/iPad carries what the iOS release
# needs: the kept bundle identifier (universal purchase), a version and build, both device families, the icon, the
# privacy manifest, SQLCipher, the Files-app keys its exports rely on, the camera purpose string, all 11 languages of
# its catalogues, and none of the Mac-only extensions (network helper, Share, Safari clipper).
# Usage: ci/ios-universal-bundle-check.sh <path to Kalsmritikosh.app built for iOS>
set -euo pipefail
APP="$1"; PL="$APP/Info.plist"; fail=0
need() { if [ ! -e "$APP/$1" ]; then echo "::error::missing $1 in the built app"; fail=1; fi; }
need PrivacyInfo.xcprivacy; need Assets.car; need Frameworks/SQLCipher.framework
for l in en de es fr hi it ja ko pt-BR zh-Hans zh-Hant; do need "$l.lproj/Localizable.strings"; need "$l.lproj/Shell.strings"; done
plutil -lint "$APP/PrivacyInfo.xcprivacy" >/dev/null || { echo "::error::privacy manifest does not parse"; fail=1; }
[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PL")" = "ecosanskritiinnovation.Kalsmritikosh" ] || { echo "::error::bundle identifier changed"; fail=1; }
for k in CFBundleShortVersionString CFBundleVersion NSCameraUsageDescription; do
  /usr/libexec/PlistBuddy -c "Print :$k" "$PL" >/dev/null 2>&1 || { echo "::error::Info.plist has no $k"; fail=1; }
done
for k in UIFileSharingEnabled LSSupportsOpeningDocumentsInPlace; do
  [ "$(/usr/libexec/PlistBuddy -c "Print :$k" "$PL" 2>/dev/null)" = "true" ] || { echo "::error::$k is not true (exports would not show in Files)"; fail=1; }
done
plutil -extract CFBundleIcons xml1 -o - "$PL" | grep -q "<string>AppIcon</string>" || { echo "::error::no AppIcon"; fail=1; }
FAM=$(plutil -extract UIDeviceFamily json -o - "$PL"); [ "$FAM" = "[1,2]" ] || { echo "::error::device families $FAM, expected iPhone and iPad"; fail=1; }
for d in PlugIns Extensions; do
  if [ -d "$APP/$d" ] && ls "$APP/$d" | grep -qiE "NetworkHelper|Share|Clipper"; then echo "::error::a Mac-only extension is embedded in $d"; fail=1; fi
done
[ $fail -eq 0 ] && echo "iOS universal bundle check: identity, version, families, icon, privacy manifest, SQLCipher, Files keys, 11 languages, no Mac extensions — OK"
exit $fail
