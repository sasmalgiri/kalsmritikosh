# Kalsmritikosh · Case map UI
18 December 2026 · Reviewed against [investigations-next at 67bf9f87](https://github.com/sasmalgiri/kalsmritikosh/tree/67bf9f871f18817f77386ad1d20874ab822b245c)

## Assignment

Improve the native investigation map on macOS, iPadOS and iOS. Work on a separate branch. Apply and review the supplied presentation patch first. Preserve the investigator's current case, access, timeline, saved camera, evidence identifiers and actions. Keep the previous release candidate intact. Any accepted product-code change requires a fresh candidate and verification.

1. Open CaseMap.html locally. It contains a fictional transaction trace, renderer and embedded Three.js licence. No build step. Drag, pinch, focus, use Show all, search and change between 3D, 2D and List. Open the statement line for R-19, then change All pages to Page 3 missing or Altered copy. The reversal must become unresolved and the net amount must be withdrawn. The sample state switch is solely a teaching aid.
2. CaseMap-Mac.png and CaseMap-iPhone.png are design renderings assembled using the demonstration's software-rendered scene and a separate drawing of the interface. They illustrate layout and hierarchy. They are not captures of a running Apple build. Compare at normal size, then check text at larger accessibility sizes.
3. CaseMap.patch is a five-file SwiftUI starting implementation. Unzip the kit outside the repository. In a clean checkout on a new branch, set PATCH to the absolute path of the extracted patch. Run the following commands.

```sh
git status --short
git rev-parse HEAD
git apply --check "$PATCH"
git apply "$PATCH"
git diff --check
git diff --stat
xcodebuild -list -project Kalsmritikosh.xcodeproj
```

If the checkout has moved, review the intervening UI changes and port the relevant hunks. Never force the patch or discard existing edits. Before committing, the inverse can be checked using `git apply --reverse --check "$PATCH"` and applied with `git apply --reverse "$PATCH"` on the unchanged patched files.

## What the patch does

| File | Change |
|---|---|
| SyncCore/SpatialMapUI/SpatialMapView.swift | Moves Mac controls out of the rendered surface into a grouped command strip. Moves depth, labels, rotation and help into a popover. Groups touch controls with 44-point targets. Keeps scope and subset messages separate from the scene. Uses system glass with compiler and OS guards, material and reduced-transparency fallbacks. |
| SyncCore/SpatialMapUI/SpatialMapList.swift | Prioritises Open source when an origin or basis exists, lets controls stack for longer text and removes the four-line cap on facts. |
| SyncCore/SpatialMapUI/SpatialLabels.swift | Reserves space in placement scoring for the compass and touch controls. Increases edge insets, rounds label corners and uses high-contrast title ink. This scoring reduces conflicts but cannot guarantee a fit on every dense graph. |
| Kalsmritikosh/UI/MacSpatialAdapter.swift | Tells the shared map when it owns a full window. Uses a side inspector for selected items when at least 940 points wide. Keeps the full-screen exit action and keyboard shortcut. |
| KalsmritikoshViewer/ViewerSpatialAdapter.swift | Hides the empty iPad inspector, measures the available scene, limits the collapsed bottom panel height and adapts the source, trace and focus actions to the available width. |

## Remaining work to match the references

- Finish the host toolbar grouping. Use the existing case title and display modes. Connect search, saved views and inspector visibility to the real host where available. Avoid a second set of navigation controls or duplicate selection cards inside the Mac case window. Preserve focus, keyboard navigation, Back, current zoom and scope when a panel opens or a window resizes. Keep List usable with missing Metal support.
- On iPhone keep tapping the compact selection summary a one-step route to full detail. Preserve the map Back gesture and avoid covering the selected record with a menu. On iPad verify split view and the width transition with an item selected. On desktop align the embedded and full-screen inspectors without losing access to the link editor, carry, Undo or source selection.
- The example inspector has two source rows, an account total and a next enquiry. These are fictional design examples. Implement equivalent sections only if the authorised model provides them. Never copy sample labels, infer a reversal from matching amounts, hard-code a country or show a balance for incomplete input. Use the existing role-checked source navigation, scope and historical revision. Expose source links for each authorised basis where possible. Port the visual style, never the sample conclusions. Never bundle the HTML or PNGs with the app.
- Confirm dense and narrow layouts in the native build. For oversized filenames and translated statuses, preserve full names in the inspector and accessible list. Reserve actual control frames in collision testing. Reconcile any exact-placement baseline tests with deliberate changes after visual review. Do not obscure a disputed, missing or held state. Retain full list access, subset indicators and Show more.
- Verify the latest [adaptive 3D status](https://github.com/sasmalgiri/kalsmritikosh/blob/67bf9f871f18817f77386ad1d20874ab822b245c/docs/3d/ADAPTIVE_3D.md). Test with High-detail 3D models both off and on. The setting is off by default at the reviewed commit. On Mac it is under Settings → Modules → 3D map. The Mac mapping only supplies selected typed assets. Do not relax semantic typing to imitate the preview. Keep the release switch unchanged pending device verification.

## Acceptance checks

1. Build both schemes with the project's supported Xcode. Run existing spatial, label, picking, editing, accessibility, localisation and permission tests. Re-run the Mac editing walkthrough, adapting the driving script to open the new settings popover before looking for Labels or Depth. Exercise the old OS material fallback and the new glass path.
2. Capture actual app screenshots with identical case, filters, camera, dimensions and scale before and after. Include 4-record trace, 9/11 full graph, a dense case and the 150-record subset. Test Fit and Focus at 0°, 90°, 180° and 270°. Confirm no clipping, stale tap targets or edge labels under the compass. Test the 939/940-point transition, phone portrait and landscape, iPad split view and external display changes.
3. With VoiceOver and keyboard, reach every control and each permitted record. Check light and dark appearances, increased contrast, reduced transparency, reduced motion, large type and long translations in every supported locale. Validate both standalone and embedded presentation. Check that an inspector closes or clears immediately when access changes.
4. Verify P-42 and R-19 source jumps, held and missing evidence, read-only history, closed cases, denied writes, 2D/3D position consistency and Undo. Confirm no export, source, ledger or audit semantics changed. No customer data in shared screenshots.
5. Profile sustained movement, p95 tap latency, idle rendering and memory under device pressure. Compare against the same unpatched build. Preserve the existing rollout gates. Return actual screenshots, test commands, results, remaining gaps and any compatibility fixes. Distinguish simulator runs from hardware runs.

## Verification here

The five-file patch applied and reversed in checks against the retrieved source at the pinned commit. The offline scene and sample actions ran in a Node canvas harness for two viewport sizes. Tested complete, missing and altered evidence, source text, Show all, List, 2D, 3D, trace isolation and search. Browser layout, GPU rendering, native compilation, accessibility and physical-device performance remain unverified. This is a design and implementation handoff. No commit or push was made.

Apple references • [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars) · [SwiftUI inspectors](https://developer.apple.com/videos/play/wwdc2023/10161/) · [SwiftUI with the new design](https://developer.apple.com/videos/play/wwdc2025/323/) · [Custom glass effects](https://developer.apple.com/documentation/SwiftUI/Applying-Liquid-Glass-to-custom-views)
