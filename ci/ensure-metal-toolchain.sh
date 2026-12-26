#!/usr/bin/env bash
# 3D kit (owner instructions 2026-12-15): SyncCore/SpatialMapUI/SpatialShaders.metal is compiled into the default Metal
# library of both apps. Since Xcode 26 the Metal compiler is a separate Xcode component; install it when the selected
# Xcode lacks it (Apple's own component, no third-party dependency). Fails the job if it still cannot compile a shader.
set -euo pipefail
probe() {
  local d; d="$(mktemp -d)"
  printf '#include <metal_stdlib>\nusing namespace metal;\nkernel void k(device float *x [[buffer(0)]]) { x[0] = 1; }\n' > "$d/p.metal"
  xcrun -sdk macosx metal -fmodules-cache-path="$d/mc" -c "$d/p.metal" -o "$d/p.air" >/dev/null 2>&1; local rc=$?
  rm -rf "$d"; return $rc
}
if probe; then echo "Metal toolchain present"; exit 0; fi
echo "Installing the Metal toolchain component"
xcodebuild -downloadComponent MetalToolchain
probe || { echo "::error::the Metal toolchain is still unavailable — the 3D map's shaders cannot be compiled"; exit 1; }
echo "Metal toolchain installed"
