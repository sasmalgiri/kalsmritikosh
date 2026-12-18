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

`spatialMapEnabled` (UserDefaults, per user on this device; `SyncCore/SpatialMapUI/SpatialMapFeature.swift`). Off by
default in stages 1–6; **on by default since stage 7 (2026-12-16, `ebe9c375`) for the release** (owner 2026-12-15: the
release ships with the 3D map). The map still opens in 2D until the person chooses 3D Orbit. The person's switch: Mac
Settings ▸ Modules ▸ 3D map; iPhone/iPad Start ▸ 3D map. Turn off for a run: `defaults write <bundle id>
spatialMapEnabled -bool NO` or launch argument `-spatialMapEnabled NO`. The chosen mode (`spatialMapMode`: `2d` / `3d`)
is also a local preference. No database row, migration, sync event or custody entry for the flag, the mode or the
camera. Rollback: `docs/3d/ROLLBACK.md`.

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
| 3 · Interaction | picking, inspection, gestures, Fit, trace, motion, keyboard/list | **done on the Mac (unit + GPU tests, fixture)**; iOS compiles, iOS run on CI; live pointer/touch, VoiceOver and Dynamic Type checks by a person open (stage 7) |
| 4 · Live Mac map | displayed projection + filtered result, selection, inspector, history | **done (unit level, Mac)**; not yet walked in the running app with the flag on |
| 5 · Live mobile map | typed board links, full-screen route, permission-checked deep links | **done (logic tested on the Mac host; iOS on CI)**; the screens compile for iOS; no device, simulator run, person or recording yet |
| 6 · Evidence rules | shared financial interpretation in all consumers, source checks, invalidation, export gates | **done (automated, Mac host; iOS on CI)**, including gap 1 (the phone records the original a credit names — case store v5 — so R-19 → P-42 is confirmed on the phone, `96c115e2`) and gap 2 (the tracing schedule reads CaseSettlementRule, `b43e0411`) |
| 7 · Qualification | devices, accessibility, localisation, offline, scale, rollback, review packet | **agent side done** (performance on this Mac with a focused subset, recovery, no network, Release Metal library, rollback, review packet, default on); **owner-side open**: device recordings, VoiceOver person check, native review, visual sign-off — `REVIEW_PACKET.md` |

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
| Every visible node/link individually reachable; occluded item cannot steal a tap; neighbourhood sampling for thin links; candidate list | **done** — GPU test on the fixture (missing/received, 1036×615 and 380×410); the candidate list is built, its on-screen use not walked |
| Gesture state machine, pan/zoom/keys, Fit, Focus/Back, trace isolate, spread slider, auto-orbit, Reduce Motion | **done (unit)** — machine and view state tested; the platform bridges (mouse, scroll, magnify, touch recognisers) compile on both platforms, not yet exercised by a person or a UI test |
| First acceptance journey (§1) steps 1–5 | partial — steps 1–3 and 5 have their building blocks (selection, edge facts, trace isolate/restore, mode switch keeping state); page-3 receipt/alteration in all consumers is stage 6; no recorded run |
| Live Mac map from displayed projection/result, history revision, selection round-trip | **done (unit)** — MacSpatialAdapterTests 6/6 |
| Path search / neighbours / highlights constrained to allowed nodes AND links | **done** — CaseMapPathScope; Tools ▸ relationship patterns use the view's scope |
| Live mobile map from the authorised board, typed links, full-screen route, deep links | **done (unit/store level)** — ViewerSpatialAdapterTests 5/5 (stage 5) |
| §6.2 shared settlement resolver: money matrix (refund without target, other account, other currency, partial, duplicate import, duplicate debit ID, receipt, missing invoice, incomplete statement, conflicting credit) | done (2bf9854f; 13/13 matrix, INV-2041 missing/received/altered 3/3) |
| §6.2 items 5–6 in every consumer (map, inspector, outputs; dependency invalidation on basis/access change) | **done for map, list and inspector on both hosts** (stage 6; same snapshot feeds list and selection card); outputs: unchanged export authority (frozen map + evidence table); phone job report's tracing schedule uses FAReversalRule (see stage 6 notes) |
| §1 journey step 4 (receive page 3, inspect R-19 → P-42, change the copy, reliance withdrawn) | **automated** at shared level (fixture through the production rules) and on the phone store (as a person records it); no recorded on-screen run |
| Production matrix: Scope and history / Source failures / Graph quality | **automated** (model level; see stage 6); live on-screen check by a person open |
| Production matrix: Cross-view, Offline and privacy, Recovery, Export, Performance | open (stage 7) except the parts named under stages 4–6 |
| Accessibility list equivalent, VoiceOver, Dynamic Type, localisation of new 3D text, RTL | partial — shell strings in 11 languages; the rest stage 3/7 |
| Performance (100/200 … 2,000/4,000), offline/privacy, recovery, export | open (stage 7) |
| Visual sign-off vs HTML on each platform; physical devices | open (owner / stage 7) |

## Stage 3 — interaction (§4.5, §5) — `da359052`

| File | What |
|---|---|
| `SpatialMap/SpatialGesture.swift` | the ONE gesture state machine: only a press released within 4 pt is a tap; drag (orbit, or pan with Shift / secondary button), pinch, two-finger pan, scroll and cancel never end as a tap; `.began` on every press/pinch/pan/scroll stops travel and auto-orbit at once |
| `SpatialMap/SpatialViewState.swift` | camera + 675 ms smoothstep travel on the shortest yaw arc; Focus (target = record centre or link curve middle, distance 590, Back stack); Fit/Home keeping whole turns and 100 % depth; isolate a trace (prior camera and Back stack saved, restored in one action); spread 0–165 %; labels; auto-orbit 0.28 rad/s; Reduce Motion (every move lands at once, no sweep, no auto-orbit; turning it on stops motion); first-use sweep −0.89 / 0.66 / 1170 → Home in 1.7 s; live scene bounds |
| `SpatialMap/SpatialInteraction.swift` | pick-patch resolution (exact depth-tested pixel wins → an occluded item cannot steal a tap; neighbourhood of 6 pt only when the pixel is empty; several → nearest-first candidate list; a patch of another scene generation → nothing; labels first); stable reading order; Next/Previous; a record's connections; default trace (record + neighbours; a link's two ends); `SpatialLinkFacts` = from, verb, to, basis, source version, status, reason |
| `SpatialMapUI/OrbitSurface.swift` | MTKView subclass: Mac mouse / right / other mouse / scroll wheel / magnify; iPhone/iPad one-finger pan, two-finger pan, pinch, tap recognisers → the machine; `SpatialSurfaceLink` gives the shell a pick patch of the frame last drawn |
| `SpatialMapUI/SpatialRenderer.swift` | `pickPatch` — (2r+1)² r32Uint patch with the scene generation |
| `SpatialMapUI/SpatialMapView.swift` | label taps, candidate list, selection card, trace scope banner + Show all, control cluster (Back, Focus, Fit, zoom −/+, depth slider, Labels, Auto orbit / Pause, List), legend line (depth means no time, distance, credibility or strength), keyboard only while the map has focus (arrows, + −, ] [, L, F, H, B, T, O / Return, Esc); auto-orbit stops on input, disappearance, an inactive window and backgrounding; layout off the main actor, dropped when the request changed; case / permission change clears frame, labels, pick table, candidates, isolation |
| `SpatialMapUI/SpatialMapList.swift` | the equivalent list (same snapshot → same filters and trace; same selection; direction arrows; basis, version and status in words; Select / Focus / Trace / Open source) and the same rows as the surface's VoiceOver children; Dynamic Type text styles; selection card; candidate list |
| `SpatialMapUI/SpatialLabels.swift` | overlay labels follow Dynamic Type (×0.85–1.6) and Increase Contrast (opaque backs, light edges, heavier strokes); last label rectangles kept for label taps (same generation and camera only) |
| `SpatialMapUI/SpatialMapStrings.swift` | every shown or spoken word comes from the host's catalogue: 38 `map3d.*` keys in Shell (Mac) and Viewer (iPhone/iPad), ten languages each, `needs_review` |

Tests: `SpatialInteractionTests` 13/13 (Mac; compiled for iOS; in `ci/ios-viewer-tests.sh`) — tap vs drag, spoiled taps
(pinch, two-finger pan, scroll, cancel), §5 rates and clamps, Focus/Back/Fit math, shortest arc, input cancels travel,
isolate/restore, Reduce Motion / sweep / auto-orbit, pick resolution (exact pixel, neighbourhood, candidates, late
patch, labels), reading order and keyboard reachability, default trace, connection facts. `SpatialPickingTests` 3/3
(Mac GPU) — every fixture node and link reachable by a tap (missing and received, regular and compact); an occluded glyph
and a link passing behind a glyph cannot steal a tap; an isolated trace's pick table holds only its records.

Not verified here: the bridges with a real mouse, trackpad or touch; VoiceOver, Dynamic Type and Increase Contrast by a
person; the opening sweep and auto-orbit on screen; iOS test runs (CI).

## Stage 4 — live Mac map (§2, §3 steps 1–5) — `2af2878d`, `fcd67cfc`

`Kalsmritikosh/UI/MacSpatialAdapter.swift`: one main-actor pass reads `map.projection` (a recorded state while one is
open — never `liveProjection` over it), `map.result` (shown IDs, links, folds, collapsed groups, before 2D culling) and
`map.displayPlacements`; builds typed IDs (case / record kind / record ID; links by their stable digest per assertion;
groups by group ID), states and reasons (status, review, certainty, validity, changed-source warning, fold summary),
origin keys with the original locators (object, source version, block) and the link's basis words; places
deterministically from the displayed 2D positions (normalised, depth lanes per source document, collision pass). Scope
token = case + revision (`live:<scope fingerprint>` / `history:<checkpoint>`) + permission epoch (stable digest of the
read scope) + filter generation (stable digest of what is shown). Picks → `map.select(.node/.link)` (inspector, origins,
Back reused); a collapsed group selects nothing; Open source → the workspace's existing cited-version opening. Camera per
window and case in memory (`CaseMapWorkspaceModel.spatialView`, reset on close-out); mode per user on this Mac. No new
write path; no migration. `CaseMapPathScope` (in `CaseMapPathSearch.swift`): paths, neighbours and highlights use only
the view's records AND links, skipped before each step (no count leak); Tools ▸ relationship patterns use it.

Tests: `MacSpatialAdapterTests` 6/6 (several views, collapsed groups opened and closed, hidden record and its links,
fold; two assertions stay two links; versions and block locators; selection round-trip; List ↔ map keeps case,
revision, filters, selection; camera never changes the snapshot; deterministic layout following 2D; scope token;
excluded intermediary → no path, no count; history revision vs live). Existing map suites 123/123.

Not verified here: the running app with the flag on (no walk recorded for 3D yet); large live cases (performance is
stage 7); iOS is untouched by stage 4 (the shared code did not change).

## Scene generation guard — `60413fc7`

The renderer uploaded a scene only when the caller's generation number changed, so two different scenes built with the
same number (a careless caller, a test) could be drawn or picked against stale buffers. Now every `SpatialScene.build`
takes a unique process-wide `identity` (`SpatialSceneCounter.next()`); the renderer uploads by identity, the surface redraws
on it, the label cache is keyed by it, every pick patch carries it and `SpatialPicking.resolve(…, sceneIdentity:)` refuses
a patch of another scene even with a matching generation. The shell (used by the Mac and phone adapters) takes its
generations from `SpatialSceneCounter.nextGeneration()`. Test: `SpatialPickingTests/reusedGenerationIsGuarded` (GPU) and
`SpatialInteractionTests/lateAndLabels` (unit) — pass on the Mac.

## Stage 5 — live iPhone/iPad map (§2 Viewer rows, §3 step 1, §5) — `8ba92d75`

| Part | What |
|---|---|
| Board (`KalsmritikoshViewer/CaseBoard.swift`) | `BoardMapEdge` typed at its creation sites: relation (finding → evidence via citation, conflict → evidence via account, enquiry → conflict, request → enquiry, request → evidence via received item, chronology → evidence via citation), basis kind + ID, source version, part, locator, span, stance, status (`sourceChanged` while the cited passage has an open review flag). Keyed by relation + generating record + basis, so two citations stay two edges. Only edges whose two ends are board records are kept (a hidden item leaves no edge, ID or link count in the 2D summary either). The board carries its case revision. |
| Adapter (`ViewerSpatialAdapter.swift`, logic also compiled into the Mac test target) | `CaseStore.spatialMap` = ONE authorised `board` read + the role + the person's hidden-item set (digest only). No store enumeration by the renderer. Stable compound IDs. Records by the board's kinds (unsupported kinds: neutral solid with the translated label). Missing things only with a basis: outstanding request items ("Asks for") and pages the pages' own numbering expects ("Expects"), both unresolved. Money lines, the reference and credit → debit links only from the shared settlement rule; net movement only when the rule computes one. Scope = case + context revision + permission epoch (role + hidden set) + dependency digest. Actions by role (open record, open source, review the changed source for review/work roles) as `CaseDeepLink`s; before opening, the screen reads the map again and `permits` the link, then `CaseStore.resolve` checks the role at that moment. |
| Screen | "Open 3D map" (flag on) under the unchanged one-/two-hop summary opens the whole case map around the focus. iPhone: full-screen scene, Back, Fit and a compact View menu (zoom, labels, depth stops 0/50/100/165 %, auto orbit, List) with 44-pt targets (`SpatialMapView` chrome `.touch`); a bottom panel below the scene (title, status, reason, Trace, Focus, Open source; More: basis, versions, actions). The one-finger orbit never starts in the leading 24 pt (system back). iPad: inspector beside the scene when the map keeps ≥ 620 pt in regular width, else the panel; the selection is kept outside the layout. Authorisation loss clears the map and states the reason. 69 Viewer strings, ten languages (needs_review). |

Tests: `ViewerSpatialAdapterTests` 5/5 (Mac host) — typed links, two citations = two links, stable IDs, gap with basis,
deep links resolved by the store; restricted HR witness note absent for a viewer (no record, link end, basis, row, ID,
count or restored selection; deep link refused) and present for the investigator; role change / revoke / contributor /
reviewer epochs and review actions; unsupported kinds; phone/iPad size classes at model level. In
`ci/ios-viewer-tests.sh` (iOS run on CI, not run here — no simulator runtime).

Not verified here: the screens on an iPhone or iPad (no simulator runtime, no device): portrait/landscape, split view,
pointer + touch together, gesture conflicts with scrolling and the system back gesture, VoiceOver, Dynamic Type.

## Stage 6 — evidence rules (§6.1–§6.3) — `641235d2`

| Part | What |
|---|---|
| `SpatialEvidenceRules` (shared) | source check → record / link state; credit → original link only when the settlement rule linked it (verb from its state); `Integrity` keeps file check, relationship basis and human review apart; `moneyKind` (debit / credit / question / document from `CaseMoneyDirection`) used by BOTH adapters — the Mac map drew a refund as a debit coin before (`CaseMapMoney.kind`); `dependencyDigest` of every shown state, reason and basis in BOTH adapters' scope token |
| `SpatialScopeChange` (shared) | the shell's single rule for a new scope token: another case / from nothing → reset; another permission epoch / no snapshot → clear frame, labels, picks, candidates, trace; another revision or filter generation → rebuild |
| Export | unchanged: the frozen map + evidence table through the existing output service. The 3D map raises no export intent and has no image export; a test fails to compile if an intent or command is added, and another fails if shipped 3D code mentions the fixture, a harness, a simulation or export |

Tests (Mac host; the three shared/phone suites also in `ci/ios-viewer-tests.sh`):
- `SpatialEvidenceJourneyTests` 8/8 — INV-2041 through the production rules (SHA-256 file check → observations →
  CaseSettlementRule → SpatialEvidenceRules), compared with the JSON's own `states` table: missing (e8/e9/e10 unresolved,
  no arrowheads in the built scene, gross ₹20,000, no net, nothing invented), received (Contains / Records / Reverses,
  R-19 → P-42 on the line naming it, net ₹10,000 over P-41, P-42, R-19), altered (page 3 failed → on hold, reliance
  withdrawn, net invalidated, no P-41 link, earlier assessment and expected digest kept); the six-item trace with only
  e1, e3, e5, e9, e10 in every state; integrity apart; ALCOA++ rows; scope changes; no harness or export in shipped code.
- `ViewerSpatialJourneyTests` 3/3 — the same journey recorded on the phone's encrypted store as a person would (two
  pages, two debits, a request; page 3 received as a new version; then an altered copy): gap and request, received item,
  net ₹10,000 equal to the shared rule's figure, flag with both versions, nothing upgraded by re-reading or a relaunch;
  a restricted statement absent for a viewer; an unclassified credit without a link; source failures (pending page,
  superseded passage, requested-not-received, missing record, denied after revoke, recovered only through
  `closeReviewFlag`).
- `SpatialGraphQualityTests` 5/5 — empty, one record, disconnected, parallel (both directions), cycles, self-links,
  coincident endpoints, long names, unknown kinds, group nodes, duplicate / dangling IDs refused.
- `MacSpatialAdapterTests` +2 (8/8) — on a real case file: refund = credit, payment = debit, invoice = document, no link
  between them (the Mac's `settlesRecordID` is never drawn as a reversal); a status change with the same IDs changes the
  scope token.
- Regression: map, history, money and spatial suites 216/216 on the Mac.

ALCOA++ rows: Accurate, Complete, Consistent, Original, Traceable, Verifiable, Reliable — automated (shared level);
Available (an unavailable item says so) and Enduring (versions kept in the flag) — automated on the phone store.
Attributable (who recorded a disputed link), Legible (original passage at its locator on screen), Contemporaneous (event /
capture / review times on the map) — not automated by this work; they rely on the existing records and screens.

Differences found at stage 6 and closed afterwards (gaps 1 and 2, below): the phone's missing original-transaction
reference and the tracing schedule's separate `FAReversalRule`.

Builds on 2026-12-16 after stage 6: Mac build-for-testing; iOS build-for-testing (generic iOS Simulator); iOS Debug build
for a generic device (unsigned). Guards clean; l10n check 0; model-name grep 25.

Not verified here: any of this on screen (no recorded run of the journey on the Mac or a device); iOS test runs (CI).

## Gaps 1 and 2 — `b43e0411`, `96c115e2` (2026-12-16)

| Gap | What | Tests |
|---|---|---|
| 1 · phone original reference (owner-approved) | Case store **schema v5** (`KalsmritikoshViewer/CaseStoreSchemaV5.swift`): `chronology.account`, `transaction_id`, `original_transaction_id` added in place (rollback copy, one transaction, savepoint). Only a credit may name an original, never itself. The board turns a recorded original into a `CaseOriginalClaim` from the citation of the line that names it (version, authorised for this person, current) — the ID alone links nothing; `CaseSettlementRule` decides. Chronology screen: account / transaction ID / original + passage picker. | `ChronologyOriginalTests` 4/4 (migration v4 → v5 with rollback copy, older reader's column list, interrupted migration leaves v4 and the next open completes; links only through an authorised, versioned, current citation naming it; restricted for a viewer; S7: package, backup, restore; an older package without the fields applies; a newer package is refused by an older store, nothing applied). `ViewerSpatialJourneyTests.journey`: R-19 → P-42 **supported** on receipt (established, directed, never P-41, the board settles once), **withdrawn** when altered. |
| 2 · one settlement rule | `FAReversalRule` now forwards to `CaseSettlementRule.scheduleProblems / scheduleReversals / scheduleOutstanding`, sharing the source path's checks (`sameAccount`, `fits`, `magnitude`); the phone's tracing schedule, duplicate-payment and funds-tracing rules and job report call it directly; new shared refusal: a reversal on another account (`otherAccount`). | `ProfessionalPilotTests.forensicPilot`, `FormStandardsATests.a3`, `PersonaSlice(Screen)Tests` forensic, `ProfessionalExpansionTests` forensic, `SettlementRule*` — 132/132 with gap 1's suites (Mac host). |

## Stage 7 — qualification, agent side — `ebe9c375` and the docs commit after it (2026-12-16)

| Item | Result |
|---|---|
| (a) Performance | `docs/3d/PERFORMANCE.md`. On this Mac (Apple M4, offscreen): 100/200 p95 frame **17.5 ms** (30 s orbit), first usable frame **52 ms**, selection **8 ms** — budgets met. Before the changes 213 ms / 173 ms / 126 ms (the CPU label layout was the limit, the GPU never). Fixes: label layout without per-candidate copies (identical placements), ≤ 120 labels tried per frame, memoised text widths, grid collision pass (identical result, 2,000/4,000 placement 4.5 s → 0.15 s), focused subset above 150 records with explicit counts, Show more and List (`SpatialMapBudget`), auto-orbit off under Low Power Mode / thermal pressure. 500/1,000 and 2,000/4,000 (150 drawn): p95 25.9 / 24.5 ms. 20 enter/exit cycles: no growth. |
| (b) Recovery | `SpatialRecoveryTests` (Mac GPU) 3/3: no device / no or empty library / pipelines refused → typed failure, reported once, the 2D map or list with Retry, Retry draws. `SpatialRecoveryModelTests` (both platforms) 6/6: presentation, late scene after a scope change never published, a map read racing a role revoke, auto-orbit power policy (`SpatialMotionPolicy`, committed after `ebe9c375`), feature off by the person, focused subset. |
| (c) Network and logs | a full fixture pass with a recording URLProtocol: 0 requests; shipped 3D code: no network API and no logging call (test); `ci/guards/no-network-evidence-layers.sh` covers the 3D map. |
| (d) Release Metal library | `scripts/3d/check-release-metallib.sh` — Release, unsigned, throwaway derived data, both apps, run 2026-12-16: **passed**. Mac `Kalsmritikosh.app` default.metallib 38,780 bytes, all 7 3D functions present, loaded by Metal on the Apple M4 and all 7 functions made; iPhone/iPad `KalsmritikoshViewer.app` (generic iOS device) default.metallib 38,716 bytes, all 7 functions present (not loadable on this Mac — no device). |
| (e) On-screen frame sequence | **recorded 2026-12-16** (the screen was locked in the first session, unlocked in the second): `scripts/3d/mac-orbit-walk.sh` on the Debug build, throwaway acceptance ledger — 57/57 checks; frames in `docs/3d/evidence/mac-live/` (0°/90°/180°/270°/360° at 100 % and 165 % depth, 0 % flat, from behind and below, 2D before and after, the disabled path) and the log. The walk found three defects, fixed the same day (next section). |
| (f) Rollback | `docs/3d/ROLLBACK.md` (per person, per device, release default, previous candidate incl. phone schema v5). |
| (g) Review packet | `docs/3d/REVIEW_PACKET.md` — owner-only items marked. |
| Release default | `spatialMapEnabled` on by default; 2D opens first; switch in Settings (both apps). |

## Stage 7 — the on-screen Mac walk and what it found (2026-12-16, after `ebe9c375`)

`scripts/3d/mac-orbit-walk.sh` (System Events + the `gui-walk/axq` accessibility helper, no XCTest Automation Mode):
investigator → Read all folders → New case from the question → the 2D / 3D switch is there and the map is 2D → 3D Orbit
→ Add documents WHILE 3D is open → the stage redraws on its own → Fit → five yaw frames by real 224.4-pt drags
(= π/2 each at −0.007 rad/pt) at 100 % depth, from behind and below (three down-arrow steps), five more at 165 %, one at
0 % → back to 2D → a second launch with `-spatialMapEnabled NO` (no switch, no surface, the 2D map). Every orbit frame
is checked to differ from its neighbour and to show drawn records (the stage region of the screenshot compresses to
~260 KB empty, ~420 KB drawn). Result: **57/57**. Frames: `docs/3d/evidence/mac-live/`.

Defects the walk found (none visible to the unit, GPU or fixture tests), each fixed and re-walked the same day:

| # | Seen on screen | Cause | Fix | Proof |
|---|---|---|---|---|
| 1 | The Depth slider, Labels, Auto orbit, Fit, zoom and List were absent from the accessibility tree; the stage's accessibility frame was a 110 × 14 pt rectangle on the slider, so scripted drags and arrow keys moved the Depth slider instead of the camera | `.accessibilityChildren` (the record rows VoiceOver reads) was applied to the whole stage, replacing the overlay controls as children | the drawing alone carries the synthetic children; the controls stay real elements (`SpatialMapView.stage`) | AX dump after: `AXSlider||Depth|1|`, Fit / Zoom / Labels / Auto orbit present; stage frame 855 × 387 pt; the walk's drags orbit |
| 2 | Documents added while 3D Orbit was open: the stage stayed an empty grid (the records were in the list and in 2D) until the depth changed or 3D was re-entered | the update that brings the new scope starts the layout task before the scope-change handler runs; that handler (a changed read scope = `.clear`) bumps the generation and clears the stage, so the finished layout is rejected as stale and nothing requests another | a `clearEpoch` counter is part of the scene request: every clear re-requests the layout (`SpatialMapView`) | trace (temporary, removed): `build g=2 … scopeChanged clear … dropped g=2` before; the walk's "documents added while 3D Orbit is open: the stage redraws" check after |
| 3 | `-spatialMapEnabled NO` did not turn the feature off (the switch stayed) | the argument domain hands a String "NO"; `object(forKey:) as? Bool` is nil → the default (on) | `SpatialMapFeature.isEnabled` reads a non-Bool value with `bool(forKey:)` | `SpatialMapFeatureTests.launchArgumentString` (NO / false / 0 off; YES / true / 1 on); the walk's disabled path |

Honest limits of the walk: the first-use opening sweep and the labels are judged by eye on the frames, not measured;
the frames are of this Mac's Debug build at 1440 × 846 pt; whether the live 3D view matches the HTML reference pose for
pose is the owner's visual sign-off (the native capture of the 15 reference poses is separate evidence).

## Next

Owner-side (cannot be done by the agent here): iPhone, iPad and older-Mac recordings and measurements, VoiceOver /
Dynamic Type / Increase Contrast by a person, native review of the ten machine translations, the visual sign-off against
the HTML reference — see `REVIEW_PACKET.md`. Then re-freeze the candidate with a full green parallel CI run.

## Adaptive high-detail path (owner 2026-12-17/18)

**done agent side, switch off by default** — `ADAPTIVE_3D.md` (item-by-item), `PERFORMANCE.md` (enhanced rows),
`Device_results.csv` (M4 Mac partial, others NOT RUN). Small-patch async picking applies to both paths.
