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
| 2 · Reference renderer | camera, meshes, tubes, lighting, depth; 15 poses | **done on the Mac (offscreen, fixture)**; iOS compiles (default.metallib in the simulator and device builds), iOS renders unverified (no simulator runtime here, no device); live visual sign-off by the owner open |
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

## Stage 2 — reference renderer (§4.1, §4.2) — `SyncCore/SpatialMapUI/`

| File | What |
|---|---|
| `SpatialShaders.metal` | compiled into the default Metal library of BOTH apps (Mac `Contents/Resources/default.metallib`; iOS simulator and Release device builds carry `default.metallib`). Instanced mesh vertex shader; reference Phong lighting (three.js r160 units, linear): hemisphere #e6f6ff/#687cca ×1.45, directional (−3,5,3) #fffaf2 ×2.8, (2,2,−4) #98e4ff ×3.2, (3,−1,2) #90b7ff ×0.72, Blinn-Phong shininess 42, specular #657896, emissive ×0.06; unlit trim; double-sided; pick fragment (r32Uint); background glow; floor grid |
| `SpatialMeshes.swift` | canonical cached meshes (sphere, cylinders, cones, box, tori per radius pair) and the §4.2 recipes ported from the HTML's makeNode (account globe + rings + belt + satellite; 3 coins r34 h9 with rims and ₹ mark for INR only; violet 58×70×3 and mint 43×57×3 sheets with offset edges and raised bars; teal drums; coral wire box 44×51×39 and wire octahedron r37 with centre sphere; mint open torus 26/6 arc 5.03 with cone); person bust, organisation building, event marker, location pin, document stack, neutral solid for unknown kinds; link tube 32×7 (part-indexed, one draw), 18 dashes, arrow cones |
| `SpatialScene.swift` | per snapshot/width class/spread: instances batched by mesh (one instanced draw per mesh), tubes, frame-local pick table; rebuilt only when those change |
| `SpatialRenderer.swift` | device/queue/pipelines/depth states/mesh cache made once; sRGB `bgra8Unorm_srgb`, `depth32Float` clear 1 less-than with writes for opaque, 4× MSAA; grid depth-tested without writes; on-demand pick pass into `r32Uint` cleared to 0; offscreen image; every failure typed → host fallback with Retry |
| `SpatialLabels.swift` | overlay labels with the same camera/viewport: occlusion (hidden behind a nearer glyph except the selected callout), priority selection → warnings → neighbours → rest, the reference's deterministic candidate placement and costs, no label over another, leader lines, selection bracket, selected link verb, compass |
| `OrbitSurface.swift`, `SpatialMapView.swift` | MTKView per window, on-demand drawing, explicit drawable-size handling, teardown on dismiss; shell with overlay, drag-to-orbit (§5 rates), fallback + Retry |

Tests (Mac): `SpatialSceneTests` 6/6 (layouts match the shader structs; every fixture glyph has thickness on all three
axes in both width classes and states; instancing; tubes/arrows vs 18 dashes; pick table; flat depth keeps meshes;
other kinds are solids) — also compiled for iOS and in `ci/ios-viewer-tests.sh`. `SpatialRenderTests` 5/5 (pipelines
from the app's default library; fixture at yaw 0/90/180/270/360° 1036×615 @2×, not blank, 360° identical to 0°, 90°
different, labels on/off; empty stage; GPU picking returns each of the 9 glyphs at its projected centre and 0 on empty
space; compact received state).

Evidence (fixture only): `docs/3d/evidence/orbit-{0,90,180,270,360}-labels-{on,off}.png`, `iphone-home-received.png`,
rebuilt from the test console with `scripts/3d/pngs-from-console.py` (the sandboxed test host cannot write to the repo).
Agent review of the PNGs: real thickness and perspective at 90°, reverse faces (sheet backs without text bars) at 180°,
depth-tested tubes passing behind glyphs, dashed unresolved links without arrowheads, ₹ marks on the coins. This is an
agent's look, not the owner's visual sign-off against the HTML at matched sizes.

CI: `ci/ensure-metal-toolchain.sh` (new step in every macOS build job) installs Apple's Metal toolchain component when
the runner's Xcode lacks it (Xcode 26+ ships it separately; this Mac needed it too).

## Acceptance items (spec §1, §4, §5, §7)

| Item | Status |
|---|---|
| Flag off: both apps build, no route/saved-map change | done (stage 1) |
| 15 mathematical poses within 2 pt / 3 pt (kit checker) | **done** — checker passes on the native capture |
| Front, side, back, close views, labels on and off | partial — offscreen PNGs at 0/90/180/270/360° labels on/off; close view and owner review open |
| sRGB, depth32Float, MSAA, depth-tested tubes and dashes, r32Uint pick | done (Mac offscreen); iOS on device open |
| Default Metal library in both targets | done for Debug/Release builds; "loads in an archived build for each platform" open (no signed archive here) |
| Device/shader/pipeline failure → 2D/List with Retry | built (`SpatialMapView`); no automated failure-injection test yet |
| Every visible node/link individually reachable; occluded item cannot steal a tap; neighbourhood sampling for thin links; candidate list | open (stage 3; the single-point pick pass exists and is tested for nodes) |
| Gesture state machine, pan/zoom/keys, Fit, Focus/Back, trace isolate, spread slider, auto-orbit, Reduce Motion | open (stage 3; camera math done and tested; drag-orbit only) |
| First acceptance journey (§1) steps 1–5 | open (stages 3–6) |
| Live Mac map from displayed projection/result, history revision, selection round-trip | open (stage 4) |
| Live mobile map from the authorised board, typed links, full-screen route, deep links | open (stage 5) |
| §6.2 shared settlement resolver: money matrix (refund without target, other account, other currency, partial, duplicate import, duplicate debit ID, receipt, missing invoice, incomplete statement, conflicting credit) | done (2bf9854f; 13/13 matrix, INV-2041 missing/received/altered 3/3) |
| §6.2 items 5–6 in every consumer (map, inspector, outputs; dependency invalidation on basis/access change) | open (stage 6) |
| Accessibility list equivalent, VoiceOver, Dynamic Type, localisation of new 3D text, RTL | partial — shell strings in 11 languages; the rest stage 3/7 |
| Performance (100/200 … 2,000/4,000), offline/privacy, recovery, export | open (stage 7) |
| Visual sign-off vs HTML on each platform; physical devices | open (owner / stage 7) |

Next: stage 3 (interaction) — gesture state machine, neighbourhood picking with the candidate list, inspector intents,
Fit/Focus/Back, trace isolation, spread and labels controls, auto-orbit with Reduce Motion, keyboard and list
equivalents, a debug host showing the fixture.
