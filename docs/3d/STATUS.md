# 3D Orbit map — implementation status

Governing spec: `docs/owner-instructions-2026-12-15/3d-kit/Kalsmritikosh_3D_Implementation.md` (owner, 2026-12-15:
"release with 3D; fix the settlement/source rule (§6.2) too"). The HTML, MP4 and `INV-2041-reference.json` are reference
and test oracle only — none is in either app bundle; the JSON is read by tests from the repository path.

Status words: **done** (built and its listed tests pass on this Mac), **done, iOS on CI** (compiles for iOS; its iOS run
is in `ci/ios-viewer-tests.sh` and waits for CI), **partial**, **open**.

## Baseline (stage 1)

| Item | Record |
|---|---|
| Spec reviewed revision | `ddb3c8d0` (investigations-next) |
| Working baseline | `2bf9854f` (investigations-next; ddb3c8d0 + kit commit 83d35d98 + §6.2 resolver ad83bc4b/2bf9854f) |
| Schemes | `Kalsmritikosh` (macOS app, tests `KalsmritikoshTests`), `KalsmritikoshViewer` (iPhone/iPad app, tests `KalsmritikoshViewerTests`) |
| Shared code | `SyncCore/` is a synchronised group in both app targets; `KalsmritikoshViewerTests/` is compiled into both test targets |
| Existing map tests on the baseline working tree, flag off | 112/112 pass (Mac, 2026-12-15): CaseMapProjection, CaseMapWorkspace, CaseMapAccessibility, CaseMapFitAll, CaseMapEdgeGeometry, CaseMapCluster, CaseMapRepository, CaseMapLinkRules, CaseMapVersionHistory, CaseMapStyle, SmartMapContracts, SmartMapS9, SmartMapS4Path, SmartMapAcceptanceJourney + the four §6.2 settlement suites |
| Current 2D map pictures | existing evidence, unchanged by this work (the flag is off): `docs/evidence/map-story-2026-12-09/`, `docs/evidence/map-history-2026-12-10/`, `docs/evidence/gui-walk-2026-12-15/` |
| Builds with the flag off | Mac `Kalsmritikosh` Debug: succeeded. iOS `KalsmritikoshViewer` Debug, generic iOS Simulator: succeeded |

## The flag

`spatialMapEnabled` (UserDefaults, per user on this device; `SyncCore/SpatialMapUI/SpatialMapFeature.swift`), **off by
default**. Turn on for a test run: `defaults write <bundle id> spatialMapEnabled -bool YES` or launch argument
`-spatialMapEnabled YES`. The chosen mode (`spatialMapMode`: `2d` / `3d`) is also a local preference. No database row,
migration, sync event or custody entry for the flag, the mode or the camera.

- Mac: with the flag on, a 2D / 3D Orbit switch appears inside the existing map presentation
  (`Kalsmritikosh/UI/MacSpatialAdapter.swift`, branched in `CaseMapWorkspaceView` only for `.map`); the list, table,
  timeline, search, toolbar, inspector and saved presentation values are unchanged (Presentation stays `.map`).
- iPhone/iPad: with the flag on, "Open 3D map" appears under the one-/two-hop summary
  (`KalsmritikoshViewer/ViewerSpatialAdapter.swift`); summary, list and deep linking unchanged.
- Failure of device / library / pipeline: the host's existing map (Mac) or list (mobile) with a short explanation and
  Retry (`SpatialMapView`).

## Stages

| Stage | Deliverable | Status |
|---|---|---|
| 1 · Baseline | baseline record, disabled flag, empty native surface | **done** (Mac tests; iOS build; iOS flag test on CI) |
| 2 · Reference renderer | camera, meshes, tubes, lighting, depth; 15 poses | see below |
| 3 · Interaction | picking, inspection, gestures, Fit, trace, motion, keyboard/list | **open** |
| 4 · Live Mac map | displayed projection + filtered result, selection, inspector, history | **open** |
| 5 · Live mobile map | typed board links, full-screen route, permission-checked deep links | **open** |
| 6 · Evidence rules | shared financial interpretation in all consumers, source checks, invalidation, export gates | **partial** (§6.2 resolver) |
| 7 · Qualification | devices, accessibility, localisation, offline, scale, rollback, review packet | **open** |

## Shared core (§3, §4.3, §4.4) — `SyncCore/CaseDomain/SpatialMap/`

| File | What | Status |
|---|---|---|
| `SpatialSnapshot.swift` | SpatialID (escaped compound key case/origin type/record/sub), OriginKey, ScopeToken, kinds, states, nodes, links, SpatialIntent; duplicate IDs, dangling endpoints and unknown selections refused; stable ID order; `restricted(to:)` keeps only links with both endpoints | **done** |
| `OrbitCamera.swift` | §4.3 projection in viewport points, Metal clip matrix (same math), near 3 / far 6000, §5 orbit/keys/pan/pinch/wheel/buttons with clamps, 675 ms smoothstep travel on the shortest yaw arc, Home keeping whole turns | **done** |
| `SpatialCurve.swift` | control point, 0.005-step trim to margins (0.35/0.65 stops), exact reparameterised sub-curve, lift 58/18, tube 32×7 r 1.85/2.8, arrow at 61 %, 18 dashes at 52 %, self-link loops, near-zero cross fallback axis, parallel-transport frames | **done** |
| `SpatialLayout.swift` | world placement P=(u,0,0)+vertical·v+basis·1000·z·spread, reference tuple conversion (tests only), planar normalisation (Mac), radial hops + components (mobile), depth lanes ±0.24 per source family, collision pass, signed parallel lanes, scene radius | **done** (unit level; live hosts connect in stages 4–5) |

Tests: `KalsmritikoshViewerTests/SpatialMapCoreTests.swift` (compiled into both test targets; fixture helper
`SpatialFixture.swift` reads the JSON from the repository path — never bundled): **13/13 pass on the Mac**; iOS: test
build succeeded for generic iOS Simulator, run in `ci/ios-viewer-tests.sh` (focused list).

### Native capture and the kit's checker

`SpatialMapCoreTests/nativeCapture()` loads each pose's inputs (viewport, yaw, tilt, distance, target, spread — no
expected field is copied), runs the production `SpatialLayout`/`OrbitCamera`/`SpatialCurve` code at 1036×615, 810×444 and
380×410, records `native-capture.json` (test attachment + one console line), and compares it with the reference at the
spec's tolerances in the test itself, so the check repeats on every Mac and iOS test run.

`scripts/3d/native-capture-check.sh [result.xcresult | console.txt]` (no argument: runs the test with xcodebuild) extracts
the capture and runs `python3 check_reference.py native-capture.json`. Result on 2026-12-15 (Mac):

```
Reference OK. 3 source lines, 15 poses, 135 node positions, 165 curve midpoints.
Native capture file matches reference tolerances. Still check rendered output and data behaviour.
```

Worst error: nodes 3.4e-13 pt, curve midpoints 2.8e-13 pt. Capture and log: `docs/3d/evidence/native-capture.json`,
`docs/3d/evidence/native-capture-checker.txt` (synthetic fixture data only).

## Acceptance items

(filled in per stage below)
