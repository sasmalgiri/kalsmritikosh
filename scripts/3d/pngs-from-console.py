#!/usr/bin/env python3
"""Rebuild the 3D renderer's offscreen PNGs from a test console log ("SPATIAL-PNG name n base64" lines, printed by
KalsmritikoshTests/SpatialRenderTests because the sandboxed test host cannot write into the repository).
Usage: scripts/3d/pngs-from-console.py CONSOLE.txt [OUT_DIR=docs/3d/evidence]"""
import base64, os, re, sys
log, out = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else "docs/3d/evidence")
parts = {}
for line in open(log, encoding="utf8", errors="replace"):
    m = re.search(r"SPATIAL-PNG (\S+) (\d+) (\S+)", line)
    if m:
        parts.setdefault(m.group(1), {})[int(m.group(2))] = m.group(3)   # a repeated line keeps one copy
os.makedirs(out, exist_ok=True)
for name, chunks in sorted(parts.items()):
    data = base64.b64decode("".join(chunks[i] for i in sorted(chunks)))
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        sys.exit(f"{name}: not a PNG")
    open(os.path.join(out, name + ".png"), "wb").write(data)
    print(f"{name}.png {len(data)} bytes")
