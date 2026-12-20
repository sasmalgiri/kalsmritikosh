# Case map UI 2026-12-20: result against the owner's READ-ME

Assignment: `docs/owner-instructions-2026-12-20/casemap-ui/READ-ME.md` with its `CaseMap.patch`, which was written against 67bf9f87.
The port was made on `investigations-next` in the shared working tree. Nothing was committed. Other engineers' changes in the same tree were left alone.
All runs below were on this Mac (macOS 27.2.1, Xcode 27 SDK) and the "Walk iPhone" simulator (iOS 27.0). None ran on physical iPhone or iPad hardware.

## How the patch was taken in

The patch was checked with `git apply --check CaseMap.patch`:

- Three files applied cleanly and were applied as written (`git apply --include`): `SpatialMapList.swift`, `MacSpatialAdapter.swift` and `ViewerSpatialAdapter.swift`.
- Two files did not apply, because later commits had changed them: `SpatialLabels.swift` and `SpatialMapView.swift`. The relevant commits were 686eefcb (High detail), f009b54e/45f375ee ("?" how-to popover, `.fixedSize` panel), 5ecada4e (label truncation, async tap generation) and e45871f8 (per-appearance `Ink`). Both files were ported by hand, one hunk at a time, on top of the current code.

### What was ported

| Patch intent | Where it is now |
|---|---|
| The Mac controls leave the rendered surface and become one command strip below the scene | `SpatialMapView.controls` / `commandStrip(zoom:)`: Back, Fit, Focus, **Trace** (added, see deviations), Zoom out, Zoom in, List, View options. When the strip is narrow, zoom is dropped first (`ViewThatFits`). |
| Depth, labels, rotation and help move into a popover | `displaySettings` (id `map3d.settings` on its button) holds: Depth slider + % + depth note, Labels, **High detail** (id `map3d.highDetail` and its help kept), Auto orbit (hidden under Reduce Motion), zoom, then the earlier "?" how-to (hint, arrange hint, keys; id `map3d.howTo` now on that section). This replaces the separate "?" popover. |
| Touch controls grouped, with 44-point targets | Back, Fit and View menu sit in one glass group at the top right. The View menu keeps High detail (`map3d.highDetail`). |
| Scope and subset messages separate from the scene | `scopeBar` (trace scope + Show all, 44 pt on touch) and `subsetBanner` (counts, Show more, List) are bars above the stage. They no longer sit over it. |
| System glass with compiler/OS guards, material and reduced-transparency fallbacks | `controlGroup`: `#if compiler(>=6.2)` + `if #available(macOS 26, iOS 26)` → `glassEffect(.regular, in: Capsule())`. Older systems get `.regularMaterial`. Reduce Transparency gets an opaque `.background` with an edge. The deployment target is macOS 15.6, so the fallback branch is live code. |
| List: Open source first when an origin/basis exists, controls stack, no four-line cap | Patch hunk applied as is. Open source is prominent and disabled when the record has no origin and the connection has no basis. Buttons go from `HStack` to `VStack` when they don't fit. Facts are label-over-value with no `lineLimit`. |
| Labels: reserve compass/touch-control space, larger edge insets, rounded corners, high-contrast ink | `SpatialLabelLayout.layout(… reserved:)` scores the reserved rectangles as occupied. `SpatialOverlay.reserved(_:compassDrop:)` covers the regular-width compass (88×88 at the drop) and, when dropped, the touch group (156 × drop). `edgeInset` goes from 5/4 to 10. Corner radius goes from 6 to 10. Title ink is always `ink.labelInk`; the tint stays on the edge, ring and subtitle. The per-appearance `Ink`, `maxTextWidth` and `fit` truncation are kept. |
| Mac adapter: full-window flag, side inspector at ≥ 940 pt, full-screen exit + shortcut kept | `fullWindow: fullScreen`. `SpatialMapView.showsInspectorBeside` = full window AND standard chrome AND width ≥ 940: a 320-pt inspector (`map3d.inspector`) sits beside the stage. The full-screen header gets a bar background and a divider. Exit full screen and `.cancelAction` (Esc) are unchanged. |
| Viewer: hide the empty iPad inspector, measured scene, panel height limit, adaptive actions | Patch hunk applied as is. The inspector shows only with a selection. The scene size comes from `onGeometryChange`. The collapsed panel is `min(190, 40 % of height)`. Open source (prominent) / Trace / Focus are an `HStack` or, when narrow, a `VStack` (44-pt targets). |
| Menu corner radius 16 (continuous) | Ported. |

### Deviations from the patch

1. **No duplicate selection card in the Mac case window** (README "Remaining work"). The on-screen walk (`after-mac-selected-duplicate-card-intermediate.png`) showed the patch's bottom-left card *and* the case window's own details column at the same time. This was already the case before the patch. A new `hostShowsSelection` flag (Mac embedded = `!fullScreen`) suppresses the shell's card in that case. The full-screen window keeps a card under 940 pt and the side inspector from 940 pt. Because the card carried Trace, a **Trace / Show all button** was added to the strip (existing `strings.trace` / `strings.showAll`; no new words). Trace also remains on T and in the record menu.
2. **The selection card does not scroll when it fits.** The patch wrapped it in a `ScrollView` with a fixed max height. That reserves up to 230 pt of the stage even for a short card and can take pointer events there. The port uses `ViewThatFits(in: .vertical) { card; ScrollView { card } }`.
3. **The depth percentage stays "N %".** The patch used `.percent` format. The port keeps the existing interpolation, so the spoken and visual value are unchanged.
4. **Button style `.borderless` instead of `.plain`** for the strip and the touch group, so that disabled and pressed states keep the system appearance.
5. **The merged popover** holds the "?" how-to as well as the depth note. The patch had dropped the arrange hint's place; it is kept, shown only when the host has a record menu.
6. Mac strings gain `viewMenu` (the popover button's label). Without it the Mac fell back to "3D view".

### New English strings and keys (not added to any `.xcstrings`; for the localisation owner)

| Target / table | Key | English |
|---|---|---|
| Mac, Shell table (`MacSpatialText.t`) | `map3d.viewMenu` | View options |

No other new words. The viewer already has `map3d.viewMenu` "View options", and the Trace/Show all strip button reuses `map3d.trace` / `map3d.showAll`.

### Accessibility identifiers

All identifiers that the walk scripts use are kept: `map3d.highDetail`, `map3d.menu.*`, `map3d.fullScreen`, `map3d.fullScreen.exit`, `map3d.edit.*`, `map3d.howTo`.
New identifiers: `map3d.settings` (View options button) and `map3d.inspector` (full-window side inspector).

Walk scripts updated to open View options first:

- `scripts/3d/mac-high-detail-walk.sh` opens View options before looking for High detail, closes it (Esc) before each picture, and adds the picture `03-view-options`.
- `scripts/3d/mac-orbit-walk.sh` does the same before reading or setting `Depth`. Its syntax was checked, but it was not run (see below).

## Tests (targeted suites of every changed type)

| Run | Result |
|---|---|
| Build `Kalsmritikosh` (My Mac) | green |
| Build `KalsmritikoshViewer` (Walk iPhone simulator) | green (no new warnings in the five files) |
| Mac: `SpatialRenderTests` (incl. 2 new: `labelsAvoidReservedControls`, `inspectorBesideThreshold`), `SpatialPickingTests`, `SpatialRecoveryTests`, `MacSpatialAdapterTests`, `MacSpatialEditingTests` | 30/30 passed (the 2 new tests in a separate run, 2/2) |
| Mac: `SpatialPerformanceTests` | 5/5 passed |
| Mac: localisation `LocalizationCatalogueTests`, `LocalizationConceptTests`; accessibility `CaseMapAccessibilityTests` | 21/21 passed |
| Viewer (simulator): `ViewerSpatialAdapterTests`, `ViewerSpatialJourneyTests`, `SpatialInteractionTests`, `SpatialGlyphPickTests`, `SpatialMapCoreTests` (incl. native capture), `SpatialGraphQualityTests`, `SpatialEvidenceJourneyTests`, `SpatialSceneTests`, `SpatialArrangeTests`, `SpatialMapFeatureTests`, `SpatialRecoveryModelTests` | 72/72 passed |
| Model-name grep on the touched shared files | nothing |
| `ci/guards/run-all.sh` | one failure, not from this change: `docs/localization/COVERAGE.md` out of date. Another engineer's uncommitted `Localizable.xcstrings` edits cause it; this change touches no catalogue. |

After the final change (no duplicate card, Trace in the strip), the Mac suites were re-run: `SpatialRenderTests`, `SpatialPickingTests`, `SpatialRecoveryTests`, `MacSpatialAdapterTests`, `MacSpatialEditingTests` and `CaseMapAccessibilityTests` passed 40/40.
The viewer build and its 72 tests ran before that last change. The change is an additive init parameter with a default value, plus a Mac-only strip button, and the viewer was not rebuilt afterwards.

## On-screen walks (this Mac, Debug build, throwaway acceptance ledger)

| Walk | Before (HEAD 4ae27d8c, unpatched) | After |
|---|---|---|
| `mac-high-detail-walk.sh` | 11/11 | 12/12 (now through View options) |
| `mac-edit-walk.sh` | not re-run before | run 1: 23 pass / 1 fail; run 2 (final code): 22 pass / 1 fail |
| `mac-orbit-walk.sh` | — | not run (adapted only) |

Both edit-walk failures are in step 7 (move to empty space): "the stage changed after the move" and "a record is found again for the move". This step fails the same way in the earlier unpatched logs: `docs/evidence/gui-walk-2026-12-18*/3d-edit/` record 5 "stage changed" failures and 2 "found again" failures against 4 passes. In run 1, Undo became enabled, which shows the move was written. Everything else passed: record menu, note, dispute, long press, drop-to-link editor, full screen open, Exit, Esc, and the map back in the case window. Logs: `edit-walk-1-log.txt`, `edit-walk-log.txt`.

## Screenshots (this directory; acceptance fixture only, no customer data)

- `before-mac-3d.png`, `before-mac-3d-high-detail.png`: unpatched build, case window 1440×900, Fit. The controls panel covers the lower right of the stage.
- `after-mac-3d.png`, `after-mac-3d-high-detail.png`: same case, size and Fit. The command strip is below the stage, and the whole stage is free.
- `after-mac-view-options.png`: the View options popover (Depth, Labels, High detail, Auto orbit, zoom, how-to and keys).
- `after-mac-record-menu.png`: the record menu, unchanged.
- `after-mac-selected-duplicate-card-intermediate.png`: the first port, with the patch's card duplicating the case window's details column (since fixed).
- `after-mac-selected-case-window.png`: the final code. The selection is shown once, in the host's details column, and Trace is in the strip.
- `after-mac-full-screen-inspector.png`: the full-screen window (≥ 940 pt). The selection is in the side inspector with Open source (prominent), Focus and Trace.

The before and after pictures use the same case, dimensions and scale, and both are at Fit. The case's records and layout come from that run's own reading, so labels can sit in different places. The camera is the same.

## README acceptance items

| # | Item | Status |
|---|---|---|
| 1 | Build both schemes | **done** (Mac; Viewer for the iOS simulator) |
| 1 | Spatial, label, picking, editing, accessibility, localisation tests | **done** (tables above). Permission tests: the viewer's role/restricted suites ran (`ViewerSpatialAdapterTests.roleChanges/restrictedEvidenceHidden`, `ViewerSpatialJourneyTests.deniedAndAmbiguous`). |
| 1 | Re-run the Mac editing walk, opening the new settings popover | **done**, with the pre-existing step 7 flake. The high-detail walk was adapted and passes 12/12. |
| 1 | Exercise the old OS material fallback and the new glass path | **partly done**. The glass path is what this macOS 27 Mac shows. The `.regularMaterial` and Reduce Transparency branches compile but were not seen on screen. That needs an OS < 26 machine, or the Reduce Transparency setting on. **owner/device** |
| 2 | Before/after app screenshots, same case, filters, camera, dimensions and scale | **partly done**: Mac case window at 1440×900, Fit, High detail off and on. 4-record trace, 9/11 graph, dense case and 150-record subset were **not done** as screenshots. The 9/11 fixture and 100/200, 500/1,000 and 2,000/4,000 subsets ran offscreen in `SpatialRenderTests` / `SpatialPerformanceTests`. |
| 2 | Fit and Focus at 0°, 90°, 180°, 270°; no labels under the compass | **partly done**. A unit test covers labels at 0/90/180/270° with and without the touch drop: labels stay inside a 10-pt edge, and overlap with the reserved compass/touch areas is never more than before. On screen: `mac-orbit-walk.sh` (adapted) was not run. |
| 2 | 939/940-point transition | **done in unit** (`inspectorBesideThreshold`); on screen, full screen at 1440 shows the inspector. A live resize across 939/940 was **not done**. |
| 2 | Phone portrait/landscape, iPad split view, external display | **not done**: **owner/device** (simulator unit suites only) |
| 3 | VoiceOver and keyboard reach every control; light/dark, increased contrast, reduced transparency, reduced motion, large type, long translations in every locale; standalone and embedded; the inspector clears when access changes | **not done on screen**: **owner/device**. In code, every strip button has an accessibility label and help, the popover controls are real elements, the stage keeps its record rows as accessibility children, and Reduce Motion hides Auto orbit. Access clearing is unchanged (`scopeChanged`, `SpatialRecoveryModelTests`, `ViewerSpatialAdapterTests.roleChanges` pass). |
| 4 | P-42 / R-19 source jumps, held/missing, read-only history, closed cases, denied writes, 2D/3D consistency, Undo; no export/source/ledger/audit change | **done in unit**: `MacSpatialAdapterTests.openSourceLandsOnTheRecordsOwnSource`, `historyRevision`, `sameAsTwoD`; `MacSpatialEditingTests.menuRules` (closed case / recorded state refuse), `carriedRecordMovesInTwoD` (Undo); `SpatialEvidenceJourneyTests` (missing / received / altered). No export, source, ledger or audit code was touched. |
| 5 | Profile sustained movement, p95 tap latency, idle rendering, memory under pressure, against the unpatched build | **not done** beyond `SpatialPerformanceTests` on this Mac (5/5 within the existing budgets, patched build only): **owner/device**. The rollout gates are unchanged: the enhanced switch is still off by default, and `SpatialMapFeature` is untouched. |
| — | Never bundle the HTML/PNGs; no sample conclusions copied | **done**: nothing from the kit is in any target. No sample labels, reversal inference or balances were added. |

## Remaining gaps

- The Mac host toolbar (search, saved views, inspector visibility) was not regrouped. It is outside the five patch files.
- iPhone and iPad screenshots: the viewer needs a paired case on the simulator, and this session did not set one up.
- `mac-orbit-walk.sh` was adapted but not run.
- The step 7 flake of the edit walk (pre-existing).
