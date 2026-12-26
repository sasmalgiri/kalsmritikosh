# Kalsmritikosh | Implement high-detail 3D on iPhone, iPad and MacBook

**Coding agent assignment · 17 December 2026**

Implement this change in the existing SwiftUI and Metal case map. Keep the polished objects sharp when an investigator focuses on them and preserve smooth navigation in large cases. Work in a feature branch, test and return a reviewable diff, device results and remaining risks. Leave release submission and publisher decisions to the owner.

## 1. Establish the baseline before changing code

The reviewed application branch is [investigations-next at 0cc6ebb1](https://github.com/sasmalgiri/kalsmritikosh/tree/0cc6ebb19d42c4e70349844e6fbf728d890bab2d). Record the actual checkout, changed files, Xcode version and deployment targets. If the branch has advanced, reconcile these instructions with the current implementation. Preserve unrelated local changes, the existing 2D default, feature switch, navigation, visual accessibility, role restrictions, history, source inspector and fallback. Keep the candidate record tied to the correct build.

1. Read [the existing measurements](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/docs/3d/PERFORMANCE.md), [the review packet](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/docs/3d/REVIEW_PACKET.md) and [rollback notes](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/docs/3d/ROLLBACK.md). Capture the unmodified baseline on the devices available to you.
2. Open Reference/Kalsmritikosh_3D_Studio.html locally. Compare the enlarged objects, four-node trace and full graph in the accompanying PNGs. Use the gold reeded rims, raised ₹, folded paper, rounded edges, enamel arrow and subtle reflections as finish references. The sample is fictional. Real cases retain their own graph positions, currency, labels, permissions and conclusions.
3. Retain native rendering. Keep the HTML, GLB masters, sample records, test tools, screenshots and benchmark logs outside production bundles. Ship only validated runtime assets needed by each target. Do not request a new network service, account, paid model, data migration or external AI call for rendering.
4. Add a reversible local switch for the enhanced material/mesh path, initially off for release. Disabling it must restore the existing 3D renderer without removing the case map or changing data. Keep the existing 2D/list fallback even if the enhanced path fails.

**What is already measured.** The December 16 M4, 16 GB, Debug, offscreen test of the prior renderer recorded a 17.5 ms p95 orbit frame for 100 nodes and 200 links, including 15 ms label layout and 3.3 ms GPU p95 measured separately. Percentiles cannot be added to infer a total. In the 2,000/4,000 case only 150/290 were drawn. These are comparison data. They do not establish frame rate, thermal behaviour or RAM demand with these new assets on Apple hardware.

## 2. Use the bundled geometry safely

The ZIP contains seven GLB masters, seven converted LOD0 mesh pairs, a material manifest, reference artwork, an offline Python converter and a results template. No other kit is needed for this assignment. Packed is a proposed data format. Implement the Swift reader, simplified levels and integration in the app.

From the extracted kit root run the following with Python 3.9 or newer.

```sh
python3 Tools/build_studio.py --verify
python3 Tools/build_studio.py --output /tmp/kals-studio-rebuild
python3 Tools/build_studio.py --output /tmp/kals-studio-rebuild --verify
```

The converter handles only these seven known masters. It emits neutral, right-handed, Y-up, front +Z positions already multiplied by 100 to recover design units. Do not repeat the conversion. Input geometry has no camera tilt baked into the root. Read Reference/README.md for orientation. Apply its studio rotation once, matching the stated Euler order. Avoid composing a second legacy rotation. Normalize each object to the existing per-node radius and retain the compact multiplier once. Use the same conservative bounds for clipping, labels, hit testing and edge trimming. The studio example has a special illustrative layout. Do not copy that layout into real cases.

| Asset | LOD0 triangles | Use condition |
|---|---:|---|
| Debit_INR | 55,000 | Confirmed INR debit. Use the actual source currency for other transactions, with a neutral fallback. |
| Statement_Page | 12,880 | A statement page whose type is known. Do not turn every evidence part into a bank statement. |
| Reversal | 19,536 | Only an explicitly supported reversal. Other credits, refunds and receipts retain distinct neutral symbols. |
| Invoice_Reference | 11,948 | Reference only. An invoice document requires its own record and source. |
| Statement_Set | 34,760 | A statement family, without multiplying independent corroboration by page count. |
| Account | 27,952 | Recorded account. |
| Review_Required | 7,916 | A caution marker alongside explicit text for missing, disputed or changed support. |

Preserve existing people, organisations, locations, events and other glyphs. If the current model lacks a typed distinction, keep the conservative glyph and record the missing mapping. Never derive a reversal from amount equality, colour, proximity or a generic established credit. Preserve dashed unresolved edges and omit definitive arrowheads on them.

### Buffer contract

- Packed/manifest.json is schema 1. Each asset has a little-endian .vertices file of six Float32 values (position XYZ and normal XYZ) followed by UInt32 part, 28 bytes per vertex. Its .indices file is little-endian UInt32 with indices global to that asset. Material groups each specify firstIndex and indexCount in elements. Use firstIndex × 4 as the byte offset with the full vertex buffer bound and baseVertex zero. Do not add firstVertex again.
- **Critical** — The current [SpatialShaders.metal](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialShaders.metal#L63-L79) reads instances[iid + v.part]. The packed glyphs set part to zero. Never store a material ID there. It would select the wrong instance and could return another record’s pick ID. Preserve the existing per-tube indexing scheme separately.
- Use one cached vertex/index pair per mesh and detail level per Metal device. For the first implementation, draw one instanced range per material group across all visible instances of that kind and level. Use a group material uniform or material table without changing the meaning of part. If adding a new buffer binding, update the Swift and Metal declarations together. Preserve each node’s pick number for every submesh.
- Base colours in the manifest are linear RGBA. Avoid passing linear values through the hex-to-linear conversion again. The GLBs approximate surface properties. Port the HTML’s studio shading into a linear-light Metal path, keeping sRGB encoding at the correct boundary. Use normalised inverse-transpose normals, smooth bevels, restrained highlights and stable edges. Keep selected, held and unreviewed status obvious in text and shape. Keep readable labels in the native overlay.
- Assert matching vertex offsets and stride on both platforms. Check schema, counts, file lengths, finite values, permitted paths, expected digests, material ranges and index bounds before upload. Validate the packaged files once, outside the frame loop. A missing or invalid resource should use a simpler built-in mesh for that type. No disappearing evidence.

## 3. Implement in small, verifiable changes

| Order | Start in the current source | Required change |
|---|---|---|
| 1 | [SpatialMeshes.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialMeshes.swift#L22-L118) and [SpatialGlyphs](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialMeshes.swift#L310-L359) | Add typed asset and detail keys, checked loader, material groups, native fallbacks and geometry tests. Include resources in both app targets and verify archive contents. |
| 2 | [SpatialScene.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialScene.swift#L64-L128) | Preserve node and link ID ordering, centres, curves and scope. Separate the immutable scene from a lightweight per-view draw plan. Create batches by asset, detail and material. Do not rebuild evidence or tube geometry on camera movement. |
| 3 | [SpatialRenderer.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialRenderer.swift#L167-L239) | Extend the existing mesh cache and instancing. Pool buffers and track in-flight ownership until GPU completion. Do not mutate a shared buffer still referenced by a command buffer. Reuse the same frame plan for colour and picking. |
| 4 | [OrbitSurface.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/OrbitSurface.swift#L90-L124) and [pickPatch](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialRenderer.swift#L364-L403) | Maintain exact logical point-to-pixel transforms at the actual drawable size. Update on rotation, resize, display changes and quality changes. Reduce tap allocation and blocking as described below. |
| 5 | [SpatialMapView.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialMapView.swift#L499-L521) and [SpatialMapBudget](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/CaseDomain/SpatialMap/SpatialMapBudget.swift#L5-L23) | Add measured quality adaptation and keep the current scene privacy resets, reduced-motion behaviour and visible graph limits. |
| 6 | [SpatialLabels.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/0cc6ebb19d42c4e70349844e6fbf728d890bab2d/SyncCore/SpatialMapUI/SpatialLabels.swift#L51-L129) | Keep text crisp and prioritise selected records, warnings and immediate neighbours. Use measured text caches, screen-space collision checks and stable placement. Reuse measurements across frames. Clear private text on permission changes. |

Commit and test the loader and legacy fallback before switching the draw path. Then add adaptive performance. Save representative before/after frames at the same camera, effective viewport size, display scale and scope. Avoid unrelated case workflow or toolbar changes in this task.

## 4. Make detail follow the camera

Implement a pure, unit-tested level-of-detail (LOD) selector. Supply deterministic offline generation for the three lower levels, preserve material boundaries, and document regeneration and validation. The kit supplies full detail only. A 150-coin view using all full-detail meshes would submit 8.25 million triangles before links and extra passes, even with instancing. Treat the figures below as initial tuning values to validate in Instruments.

| Projected diameter in native pixels | Geometry | Finish |
|---|---|---|
| 160 or larger | LOD0, original, initially cap at 4 visible full-detail records | Hero view with bevels, ridges and raised markings. Give the focused record first priority. |
| 72–159 | LOD1, 3,000–8,000 triangles or fewer | Keep rim, folded corner, ring, arrow direction and currency face. Collapse repeated grooves. |
| 28–71 | LOD2, 500–2,000 or fewer | Simplify layered edges and use a stable flat or analytic mark. Remove tiny reflections. |
| Below 28 | LOD3, 64–300 or fewer | Distinct silhouette and state marker. Use the same readable identity in labels and the inspector. |

1. Calculate diameter from the node’s world-space bounding radius, camera and projection before scaling down the drawable. For perspective, approximate it as 2 × world radius × focal length in native pixels / positive view depth. Use projected bounds near the clip plane. Handle orthographic projection separately if available. Use actual display scale and avoid double multiplication.
2. Promote after crossing 115% of a boundary, demote below 85%, and require about 150 ms stability during motion. Do not delay explicit Focus. Break ties deterministically by stable record ID. At rest, draw one final frame when detail settles. No perpetual timer.
3. Reduce lesser-priority geometry first if the total measured triangle or draw-call budget is exceeded. A selection should remain legible even when too small for raised markings. If higher detail fails to load, keep the previous valid mesh. Do not change node spacing or evidence state as a side effect of zooming.
4. Cull using conservative bounding volumes. A curve can cross the viewport while both endpoints are outside it. Keep any intersecting curve and leave the full accessible list intact. Preserve the current 150-record focused subset, Show more increments, full counts and focus-on-search. Never silently remove records, contradictions or links to reach a frame target.
5. Keep light sources stable while orbiting. Avoid thick bloom, blinding white highlights, crawling grooves, ragged dashed links or overlapping arrowheads. Taper highlights with distance. For small displays, make it easy to focus one record and open its source without covering the selected node. Verify large text and one-handed touch navigation.

## 5. Protect responsiveness, battery and tap accuracy

**Proposed acceptance targets, pending measurement.** Aim for 60 fps on capable devices, with a sustainable 30 fps floor during interaction on the oldest supported devices for 100 records / 200 links. Use a 16.7 or 33.3 ms frame budget respectively. Target p95 tap-to-visible-feedback at or below 100 ms and first usable frame within 1 second from an already available case snapshot. Measure source loading separately. Retain the existing product thresholds wherever stricter.

- Default to automatic quality. Make internal overrides available for tests. Do not require a chip-name allowlist. Measure actual frame intervals, CPU layout and encoding time, GPU duration, drawable wait, peak memory and thermal state. During motion check two-second windows. If two consecutive windows exceed budget at p95, reduce one cost at a time. Wait four seconds between adjustments. Recover one step after ten continuous seconds below 80% of budget with normal temperature. Reset stale measurements on resume and resize. Inject a fake clock and frame samples for unit tests.
- **CPU pressure** — Profile labels first. Cache measured text by content, locale, font, Dynamic Type and available width. Reuse placements when safe, index occupied rectangles spatially, and refresh precise placement at rest. Preserve warnings and selected labels. Avoid rebuilding SwiftUI state for every GPU measurement.
- **GPU pressure** — Start with native resolution. Reduce distant detail and expensive surface effects first. Test multisampling at 4×, 2× and 1× using device support checks and matching sample counts for every colour, background, grid and depth attachment and pipeline. Prewarm compatible variants outside interaction. If needed, render only the moving 3D layer at 85% then 70% per dimension. Keep labels and controls at native display resolution. Restore native resolution for the settled frame when safe. Never permanently stretch a low-resolution screenshot.
- **Low Power Mode, heat or memory pressure** — Respect Reduce Motion and existing auto-orbit suppression. Aim for 30 fps on low power, disable decorative motion and trim costly effects immediately on serious heat. At critical temperature pause continuous drawing and preserve a usable static view or 2D/list option. Stop rendering offscreen and in the background. Cancel pending high-resolution work and release unused optional buffers safely after in-flight commands finish. Re-evaluate after recovery. Do not interfere with evidence processing.
- **Picking** — Replace the current full-size per-tap allocations and blocking GPU wait. Prefer a small reusable single-sample integer ID and depth patch with a correctly cropped projection, or use reusable full-size targets only if measurements justify them. A scissor alone does not shrink the texture allocation. Preserve frontmost depth, current node/link priority, blank taps and touch tolerance in logical points. Never average IDs. For a local tap, multiply X by actual pixel width / view width and Y by actual pixel height / view height, allowing factors below one. Apply the origin conversion once. Clamp edges and reject zero-size views.
- **Concurrency** — Use an asynchronous command completion handler and a bounded readback pool. Associate each pick with the displayed frame, camera, viewport, scene revision, case, role, authorisation generation and request sequence. Apply only a still-valid result on the main actor. Avoid letting automatic orbit invalidate every tap, for example by pausing it during selection. Cancel obsolete results after a later tap, history change, permission revocation or case switch. Drop private cached content before showing the next case.
- **4K** — Treat the 3840 × 2160 artwork as a finish reference. If an authorised image export exists, keep its export checks, revision, scope, restrictions, provenance and audit behaviour. Use bounded offscreen rendering and separately scaled text, tile if necessary and cancel cleanly on pressure or revoked access. Do not add a new export route or force 4K on every interactive frame.

## 6. Demonstrate correctness before enabling the new path

Use the included synthetic Tests/INV-2041.json as test input only. It has three source lines, nine records and eleven links. Map its IDs through a test adapter without embedding sample facts in production code. The four-node relationship view contains R-19, P-42 and statement pages 2 and 3.

1. Verify the complete case. Page 3 explicitly names P-42. Trace R-19 → P-42 and jump to the exact lines on pages 3 and 2. Both ₹10,000 debits exist. The one ₹10,000 credit leaves a net debit of ₹10,000 for these entries. Do not infer supplier receipt. Remove page 3 and separately change its reference to P-41 without updating the trusted digest. In both scenarios withdraw the supported reversal and leave the net result unresolved. Restore validated input and verify recovery. Change currency and verify no stray ₹ marking remains.
2. Test all seven meshes, every material range, all detail thresholds, front/back views, crossing links, occlusion, tap near the rim and at screen corners, rapid selection, scene change and stale callbacks. Require zero wrong record IDs, zero wrong source jumps and zero unauthorised content in deterministic tests. Verify picking across 1×/2×/3× display scales and 100/85/70% render scales, including nonuniform rounding and view resizing.
3. Compare 0°, 90°, 180° and 270° orbit screenshots and a close-up at identical camera settings. Inspect 100% crops for fuzzy text, broken geometry, seams, flicker, doubled highlights and tilted glyphs. Capture motion as well as stills. Check portrait, landscape, iPad split view, Mac window resizing and external displays. Test VoiceOver, Reduce Motion, increased contrast, enlarged text, keyboard and pointer, plus every shipped locale including long strings and any supported right-to-left layout.
4. Add tests for missing assets, corrupt digests, truncated vertices, out-of-range indices, unsupported sample counts and simulated memory warnings. Verify fallback remains selectable. Test switching to an earlier revision, losing access while the inspector is open, and switching cases during an in-flight pick. Rendering must never rewrite source bytes, hashes, audit history or case conclusions.

### Physical-device runs

Use Device_results.csv. The prefilled rows are planned tests only. Record actual model, chip, RAM, OS, build SHA, power conditions, screen scale, viewport, run number and configuration. Duplicate rows for baseline, enhanced and repeat runs. Leave unsupported or unavailable devices explicitly marked. Do not substitute simulator numbers.

| Platform | Minimum representative coverage |
|---|---|
| iPhone | Oldest or lowest-memory supported iPhone available, plus a recent iPhone. Confirm the app’s actual deployment target. |
| iPad | Entry-level supported iPad and an M-series iPad. Include split view. |
| MacBook | M1 MacBook Air with 8 GB if supported and available, and an M4-class Mac. Include Intel if support is claimed. |

For each target, use the same release-optimised build settings, scripted camera path and synthetic data. Warm up for 10 seconds, measure 60 seconds of pan, pinch/zoom, orbit, focus, trace and repeated picks, then idle for 30 seconds. Repeat three times and report each run. Test 9/11, 100/200, 500/1,000 and 2,000/4,000 nodes/links. Record total, in-scope, submitted and visible counts separately. Test the initial subset and successive Show more steps. Include a 150-coin stress case and dense labels. For the sustained run, exercise 15 minutes with concurrent synthetic local OCR or indexing, repeat with low power where available, and cycle the map open/closed 20 times. Record peak footprint and settled memory after each cycle. Investigate steady growth, stalls, crashes, memory termination or heat-related collapse.

Use [Apple’s Metal performance tools](https://developer.apple.com/documentation/xcode/monitoring-your-metal-apps-graphics-performance/) and [multisample documentation](https://developer.apple.com/documentation/metal/mtltexturedescriptor/samplecount). Use Instruments for Time Profiler, Metal System Trace, allocations and energy measurements. Keep validation or capture overhead separate from release timing. Record frame intervals including hitches, p50/p95/p99, CPU label time, GPU time, actual render scale, sample count, triangle count, dropped frames and idle draw activity. Compare the same workload before and after. Record p95 tap latency with enough samples and include the sample count. A CPU-bound run requires a CPU fix.

## 7. Return evidence and a rollback plan

- Discover the actual schemes and destinations. Build the existing Kalsmritikosh and KalsmritikoshViewer products for their supported targets. Verify resource membership, Metal shader compilation and valid archives. Run the existing spatial, integrity, permission and UI tests plus new coverage. Run `bash ci/guards/run-all.sh` and, for a real release candidate, `bash scripts/release-check.sh --candidate <sha>` with the actual reviewed commit. Report exact commands, failures and unavailable prerequisites.
- Return a reviewable change set, regenerated asset hashes and triangle counts by level, paired screen captures, timing traces, completed CSV, errors and remaining limitations. Keep all shared material free of customer evidence. Distinguish simulator checks, physical measurements and estimates.
- Disable the enhancement, reopen the same case and verify identical evidence, IDs, scope, list and source navigation using the original renderer. Test a failed asset load and an unavailable GPU. Confirm there is no data migration to undo.
- **Hold rollout** if supported-device coverage is missing, the minimum performance target is missed, text is illegible, or any privacy, picking, evidence or stability regression remains. Keep the enhanced path off and report the failing scenario. If a device is unavailable, finish independent work and mark the corresponding tests NOT RUN. Never mark a device as passed from a screenshot or from mesh conversion alone.

