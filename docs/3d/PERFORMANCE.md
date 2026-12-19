# 3D map — measured performance (stage 7, agent side)

Governing: `docs/owner-instructions-2026-12-15/3d-kit/Kalsmritikosh_3D_Implementation.md` §7 "Performance and release
evidence". Measured 2026-12-16 by `KalsmritikoshTests/SpatialPerformanceTests` on **this Mac only**: Apple M4, 16 GB,
macOS 27.2.1, Debug build, the test host (offscreen). Synthetic graphs only. Older iPhone, iPad and Mac, background
energy and on-screen frame pacing were **not measured** (no device, no simulator runtime here) — owner-side items in
`REVIEW_PACKET.md`.

## How it is measured

- **Graphs:** the 9/11 INV-2041 fixture; synthetic 100/200, 500/1,000 and 2,000/4,000 records/connections (a spanning
  tree plus deterministic cross links, ten kinds, a few missing records and unresolved links), placed exactly as the
  phone places a board (`ViewerSpatialAdapter.place`: radial, separation pass, depth lanes).
- **What the shell draws:** `SpatialMapBudget.shown` — the whole snapshot up to 150 records, else a focused subset of
  150 (see "Level of detail").
- **First usable frame:** snapshot available → scene build + GPU upload + one frame + its label layout.
- **Orbit frame (p50 / p95):** per frame, the production label layout for the new camera (CPU) **plus** the encoded frame
  until the GPU finished (`SpatialRenderer.renderFrame`, kept targets, no read-back), taken in sequence — an upper bound
  of a pipelined on-screen frame. 30 s of orbit for 100/200 (the budget view); 3 s for the others.
- **Overlay draw:** the SwiftUI label overlay (`SpatialOverlay`, real fonts) rendered through `ImageRenderer` at 2×,
  12 sampled frames — measured separately; it runs beside the Metal frame on screen.
- **Selection:** a pick patch at the record nearest the middle + resolution in that scene + the next frame + the
  selection's label layout.
- **Memory:** process footprint (`phys_footprint`) and `MTLDevice.currentAllocatedSize`.
- Budgets (§7 proposed goals) are asserted on a physical GPU only; on a paravirtual GPU (hosted CI) the numbers are
  printed (`SPATIAL-PERF {json}`) without being judged.

## Results (2026-12-16, commit `ebe9c375` code)

| Graph (records/connections) | Drawn | Placement | First usable frame | Orbit frame p50 / p95 | GPU p95 | Labels p95 | Overlay draw p95 | Selection |
|---|---|---|---|---|---|---|---|---|
| 9/11 fixture | 9/11 | — | 9.6 ms | 0.9 / 1.5 ms | 0.6 ms | 0.7 ms | 1.0 ms | 2.6 ms |
| 100/200 (30 s, 2,467 frames) | 100/200 | 1.2 ms | 51.7 ms | 12.3 / **17.5 ms** | 3.3 ms | 15.0 ms | 15.0 ms | 8.2 ms |
| 500/1,000 | 150/294 (subset) | 23.3 ms | 72.3 ms | 18.9 / 25.9 ms | 4.4 ms | 23.6 ms | 21.0 ms | 12.9 ms |
| 2,000/4,000 | 150/290 (subset) | 147.6 ms | 70.7 ms | 19.5 / 24.5 ms | 5.3 ms | 21.3 ms | 22.6 ms | 9.6 ms |

Budgets for 100/200: p95 ≤ 33 ms — **17.5 ms**; first usable frame ≤ 1 s — **52 ms**; selection ≤ 100 ms — **8 ms**. All
met on this Mac. Metal allocation 107–124 MB (mostly the 2× MSAA targets at 2072 × 1230 px); footprint delta per run
60–200 MB (test host, includes ImageRenderer).

20 enter/exit cycles of 100/200 (a renderer and scene made, one frame drawn, released): every renderer released, Metal
allocation growth after warm-up 0 MB, footprint growth −10 MB.

## Before the stage-7 changes (same Mac, same tests)

| Graph | p95 frame | Labels p95 | Overlay p95 | First frame | Selection | Placement |
|---|---|---|---|---|---|---|
| 100/200 | 212.7 ms | 210.1 ms | 219.8 ms | 172.6 ms | 125.7 ms | 2.0 ms |
| 500/1,000 (all drawn) | 1,266 ms | 1,259 ms | 2,595 ms | 858 ms | 663 ms | 278 ms |
| 2,000/4,000 (all drawn) | 6,375 ms | 6,353 ms | 20,822 ms | 3,070 ms | 2,241 ms | 4,497 ms |

The GPU was never the limit (p95 5 ms at 100/200, 20 ms at 2,000/4,000 drawn whole). The CPU label layout was: every
candidate position copied the placed and occupied rectangles and tested every projected curve point.

## What changed (exact where it says so)

1. **Label layout** (`SpatialLabels.swift`) — the same costs without per-candidate copies: projected curve points and
   rectangles in coarse grids (cell 48 pt), sums taken over the same rectangles in the same order (identical placements);
   a candidate whose fixed cost already reaches the best is skipped (identical choice); measured text widths memoised
   by text, role and size (`SpatialTextWidths`, cleared on every scope change, never on disk).
2. **Label limit (level of detail)** — at most 120 labels are tried per frame, in priority order (selection, warnings,
   neighbours, nearest). A view that full could not show more without overlap; the selected record's callout always
   shows. Only views with more than 120 visible records are affected.
3. **Collision pass** (`SpatialLayout.separate`) — a grid of current positions; the result is **identical** to testing
   every pair (`SpatialPerformanceTests/separationUnchanged` compares both on crowded, coincident and spread inputs).
   2,000/4,000 placement 4.5 s → 0.15 s.
4. **Focused subset** (`SpatialMapBudget`, shared) — above **150** records the 3D surface draws 150: breadth-first from
   the selected record (or the host's focus) over the shown links, ties by ID, then further groups in ID order; links only
   between kept records; nothing merged, summarised or invented. The shell states it — "Showing 150 of 2,000 records and
   290 of 4,000 connections" — with **Show more** (+150) and **List** (every record of the snapshot, always). A record
   chosen outside the subset (List, a host panel, VoiceOver) becomes its centre. The limit is the measured one: 250
   drawn gave p95 ≈ 51 ms on this Mac, 150 gives ≈ 25 ms.
5. **Auto-orbit** stops under Low Power Mode or serious / critical thermal pressure (`SpatialMotionPolicy`).

## Regressions against 2D, not measured

The 2D map was not measured in the same harness (it is a SwiftUI canvas, not this renderer). No 2D code changed in stage
7. Background energy was not measured (Instruments on a device).

## Adaptive high-detail path (2026-12-18, `SpatialPerformanceTests.enhancedPath`)

Same Mac (Mac16,12, Apple M4, 16 GB, macOS 27.2.1, on battery), Debug, offscreen test host, typed synthetic graphs
(INR debits, statement pages, every third credit a supported reversal). "Studio" = items drawn with a studio model or
caution marker; triangles are the studio part's p95 per frame (glyphs and tubes not counted).

| Graph | Path | Drawn | First frame | Orbit p50 / p95 | GPU p95 | Labels p95 | Selection | Studio items | Studio triangles p95 | Studio draws |
|---|---|---|---|---|---|---|---|---|---|---|
| 9/11 | baseline | 9/11 | 22.3 ms | 1.0 / 3.5 ms | 0.2 ms | 0.8 ms | 5.0 ms | — | — | — |
| 9/11 (received, typed) | enhanced | 9/11 | 15.8 ms | 1.1 / 3.2 ms | 0.3 ms | 0.6 ms | 2.5 ms | 9 | 154,308 | 40 |
| 100/200 | baseline | 100/200 | 63.1 ms | 12.9 / **18.7 ms** | 4.6 ms | 15.5 ms | 8.2 ms | — | — | — |
| 100/200 typed | enhanced | 100/200 | 57.4 ms | 13.1 / **18.7 ms** | 3.6 ms | 15.3 ms | 14.0 ms | 38 | 311,414 | 32 |
| 500/1,000 | baseline | 150/294 | 81.0 ms | 20.5 / 29.0 ms | 6.4 ms | 24.9 ms | 11.1 ms | — | — | — |
| 500/1,000 typed | enhanced | 150/294 | 68.6 ms | 20.9 / 30.1 ms | 6.5 ms | 24.6 ms | 11.8 ms | 56 | 282,184 | 48 |
| 2,000/4,000 | baseline | 150/290 | 70.8 ms | 20.4 / 27.3 ms | 5.5 ms | 21.9 ms | 10.1 ms | — | — | — |

On this Mac the path costs nothing measurable: the frame is bounded by the CPU label layout, and the GPU stays under 7 ms.
All within the §7 budgets. Not measured: older Macs, any iPhone or iPad, on-screen pacing, energy, the adaptive loop in
use. Rows: `Device_results.csv`.
