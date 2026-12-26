#!/usr/bin/env bash
# 3D kit (owner instructions 2026-12-15) §7 stage 7 — the default Metal library ships in a Release build of BOTH apps.
# Builds the Mac app (Kalsmritikosh) and the iPhone/iPad app (KalsmritikoshViewer, generic iOS device) in Release,
# UNSIGNED, into a throwaway derived-data folder, then checks each bundle's default.metallib holds the seven functions
# SpatialRenderer asks for (metal-nm). On the Mac the library is also loaded by Metal from the built bundle and every
# function is made (MTLDevice.makeLibrary(URL:) → makeFunction) — what SpatialRenderer.make does at launch. Nothing is
# signed, installed or launched; the derived data is deleted at the end.
# usage: scripts/3d/check-release-metallib.sh [derived-data-dir]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
DD="${1:-$(mktemp -d "${TMPDIR:-/tmp}/kals-release-metal.XXXXXX")}"
mkdir -p "$DD"
MTLCACHE="$(mktemp -d "${TMPDIR:-/tmp}/kals-mtl-cache.XXXXXX")"
trap 'rm -rf "$DD" "$MTLCACHE"' EXIT
FUNCS=(spatial_vertex spatial_fragment spatial_pick_fragment spatial_background_vertex spatial_background_fragment spatial_grid_vertex spatial_grid_fragment)
UNSIGNED=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="")

check_names() {  # <metallib> <label>
  local lib="$1" label="$2" names missing=0
  [ -s "$lib" ] || { echo "FAIL $label: no default.metallib in the bundle"; return 1; }
  names="$(xcrun metal-nm "$lib" 2>/dev/null || strings "$lib")"
  for f in "${FUNCS[@]}"; do
    if ! grep -q "$f" <<<"$names"; then echo "FAIL $label: $f missing"; missing=1; fi
  done
  [ "$missing" = 0 ] && echo "ok   $label: $(basename "$lib") $(stat -f%z "$lib") bytes, all ${#FUNCS[@]} 3D functions present"
  return "$missing"
}

echo "== Release build, Mac (unsigned)"
xcodebuild -project Kalsmritikosh.xcodeproj -scheme Kalsmritikosh -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath "$DD/mac" -skipMacroValidation MTL_COMPILER_FLAGS="-fmodules-cache-path=$MTLCACHE" "${UNSIGNED[@]}" build > "$DD/mac.log" 2>&1 \
  || { grep -E "error:" "$DD/mac.log" | head -20; echo "FAIL: the Mac Release build failed"; exit 1; }
MACAPP="$(find "$DD/mac/Build/Products/Release" -maxdepth 1 -name 'Kalsmritikosh.app' | head -1)"
MACLIB="$MACAPP/Contents/Resources/default.metallib"
check_names "$MACLIB" "Mac Release bundle"
# Load it with Metal on this Mac, as the renderer does at launch.
cat > "$DD/load.swift" <<'SWIFT'
import Foundation
import Metal
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let device = MTLCreateSystemDefaultDevice() else { print("FAIL: no Metal device on this Mac"); exit(1) }
do {
    let lib = try device.makeLibrary(URL: url)
    let wanted = Array(CommandLine.arguments.dropFirst(2))
    let missing = wanted.filter { lib.makeFunction(name: $0) == nil }
    if missing.isEmpty { print("ok   Mac Release bundle: Metal loaded the library on \(device.name) and made all \(wanted.count) functions") }
    else { print("FAIL: functions not made: \(missing)"); exit(1) }
} catch { print("FAIL: Metal could not load the library: \(error)"); exit(1) }
SWIFT
xcrun swiftc -O -module-cache-path "$DD/module-cache" -o "$DD/load-metallib" "$DD/load.swift" > "$DD/swiftc.log" 2>&1 || { cat "$DD/swiftc.log"; exit 1; }
"$DD/load-metallib" "$MACLIB" "${FUNCS[@]}"
rm -rf "$DD/mac"

echo "== Release build, iPhone/iPad (generic iOS device, unsigned)"
xcodebuild -project Kalsmritikosh.xcodeproj -scheme KalsmritikoshViewer -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$DD/ios" -skipMacroValidation MTL_COMPILER_FLAGS="-fmodules-cache-path=$MTLCACHE" "${UNSIGNED[@]}" build > "$DD/ios.log" 2>&1 \
  || { grep -E "error:" "$DD/ios.log" | head -20; echo "FAIL: the iOS Release build failed"; exit 1; }
IOSAPP="$(find "$DD/ios/Build/Products/Release-iphoneos" -maxdepth 1 -name '*.app' | head -1)"
check_names "$IOSAPP/default.metallib" "iOS Release bundle ($(basename "$IOSAPP"))"
echo "Release Metal library check passed for both apps."
