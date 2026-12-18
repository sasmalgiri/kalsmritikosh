# Adaptive high-detail 3D — implementation record

Governing: owner 2026-12-17 `Kalsmritikosh_Adaptive_3D_Agent.md` (copy: `docs/owner-instructions-2026-12-17-adaptive-3d/`)
and owner 2026-12-18 "complete all and that will be our release candidate". Kit: `~/Downloads/Map3D.zip`, SHA-256
`df1b2dfd…fe4b8`, `Tools/build_studio.py --verify` → 7 LOD0 models, 169,992 triangles. The kit's HTML, GLB, PNG and test
JSON are **not** in either app bundle; only the generated mesh files below are.

## Switch

`spatialMapEnhanced` — **off by default** (`SpatialMapFeature.defaultEnhanced = false`). The instruction holds the rollout
until device coverage exists; only this Mac's rows of `Device_results.csv` are filled. In the map itself (owner 2026-12-18): the **High detail** switch
(sparkles) in the Mac map's control panel beside Labels, and in the iPhone/iPad View menu; also Mac: Settings ▸ Modules ▸ 3D
map ▸ High-detail 3D models; iPhone/iPad: Settings ▸ 3D map; for a run: `-spatialMapEnhanced YES`. On-screen check:
`docs/evidence/adaptive-3d-2026-12-18/mac-in-map/` (11/11: offered, on changes the stage, off again). Off = exactly the existing
scene (`SpatialStudioSceneTests.offIdentical`: same instances, batches, tubes, no studio items). Rollback: `ROLLBACK.md`.

## Item by item

| Instruction | Where | Status |
|---|---|---|
| Seven packed models, LOD1–3 offline, deterministic | `scripts/3d/build_studio_lods.py` (vertex clustering per material group, bisection to ≤ 8,000 / 2,000 / 300 triangles); output `SyncCore/SpatialMapUI/StudioMeshes/` (57 files, 6.8 MB) + `spatial-studio-manifest.json`; `--verify` rebuilds byte-identically | **done** |
| Checked loader, per-asset fallback | `SpatialStudio.swift` `SpatialStudioLibrary.load`: schema 1, layout, permitted names, LOD 0–3 once each, lengths, SHA-256, finite, `part == 0`, index bounds, group ranges/materials; a failing model keeps the glyph, a bad manifest disables the path | **done** — `SpatialStudioLoaderTests` (4) |
| Typed, conservative assignment | `SpatialDetail.swift` `SpatialStudioAsset.of`: Debit_INR only for an established INR debit; Reversal only with the host's `supportedReversal` (phone: the settlement rule's **full reversal**; never from amount, colour or proximity); Statement_Page / Statement_Set only when typed; Account; Invoice_Reference; everything else the existing glyph. Mac: account, INR debit, caution (no typed pages or rule reversals in its projection — glyphs stay) | **done** — `SpatialStudioAssignmentTests`, journey test (R-19 reversal → caution after the altered copy) |
| Mac/mobile parity of the typed hints (external review 2026-12-18 §1.3) | **Reversal:** the Mac's projection records no credit's explicit original transaction (`CaseMoneyRecord.settlesRecordID` names an invoice or claim; a refund or reversal linked to one "names no original transaction it returns"), and the Mac never runs `CaseSettlementRule.resolve`; so no Mac credit is a rule-supported full reversal and none gets `.supportedReversal` — it keeps the credit glyph. **Statement page / set:** the Mac projection types no document as a bank statement or a page (a recorded `CaseMoneyStatement`'s source version stays in the money ledger and is not carried onto the document node; a Mac document is one whole-file record; `DocumentRole.bankStatement` is a file-name guess and is not used). The phone also sets no statement type in production (only the kit fixture does). **Caution:** a Mac money record whose status is stale/failed (amended) or unavailable is held/missing → no model, caution marker, reason kept. A Mac money record recorded from a document version that has since been superseded stays *established* (the projection does not compare its source version with the document's current one) — disclosed, not changed here. **Open source:** Mac — a pick selects through the model, and `MacSpatialAdapter.source` opens that record's own version and block (P-42 → page 2's passage, R-19 → page 3's; another record's key never opens it). Phone — a chronology record's *citation link* offers Open source → the statement evidence (part named in the basis), resolved with the role; the record node itself offers Open record, not Open source | **Mac: hints not set (no authoritative basis); tests** — `MacSpatialAdapterTests` `noReversalWithoutTheRule`, `changedOrMissingSourceCaution`, `noStatementTypingFromNames`, `openSourceLandsOnTheRecordsOwnSource`; phone `ViewerSpatialJourneyTests.journey` (R-19 / P-42 Open source) |
| Review_Required beside missing / held / disputed, text kept | caution marker item next to the record's own glyph, same pick number; Mac disputed = a note's "challenges" line | **done** |
| Rotations, one normalisation | kit README Euler orders (YXZ / XYZ) and bounding radius → glyph radius × compact mesh scale (`SpatialStudioPose`) | **done** |
| Dashed unresolved edges, no arrowheads | links unchanged by the path | **done** — `kitScenarios` (kit `INV-2041.json` states) |
| Linear-light materials | `SpatialShaders.metal` flags bit 1: metallic/roughness Blinn-Phong in linear light, sky/ground reflection for metals, one sRGB encode | **done** (pictures below; no person's visual sign-off) |
| LOD selection | `SpatialLODSelector`: 160/72/28 native px, promote > 115 %, demote < 85 %, 150 ms while moving, focus at once, ≤ 4 full detail (focus first, larger, stable ID), 600k-triangle budget reducing the least important first; off-screen items culled | **done** — `SpatialDetailRulesTests` |
| Per-view draw plan | `SpatialStudioPlan`: one instanced draw per (model, level, material group); rebuilt only when the levels change | **done** |
| Adaptive quality | `SpatialQualityController` (injected clock): 2-s windows of GPU time while moving, p95 vs 16.7 ms (33.3 ms Low Power / heat), one step per 4 s: 1 full-detail record → coarser bias → 85 % → 70 % render scale; back after 10 calm s; serious heat ≥ step 2, critical last step at once. Render scale sets the drawable explicitly; at 1 the view sizes itself as before | **done** (rules tested; the on-screen loop not measured on a device) |
| MSAA tiers | not changed: 4× everywhere (pipelines fixed); the render-scale steps carry the reduction | **not done** (disclosed) |
| Small-patch async picking | `SpatialRenderer.pickPatch` renders only the (2r+1)² patch through an exact patch projection into kept targets; `pickPatchAsync` + surface stale guards (scene identity, camera) + shell tap generation | **done** — `picks` at 1×/2×/3×/85 %/70 %, `asyncAndImage`, `patchMatchesFull`, all earlier picking suites |
| Label measurement cache | `SpatialTextWidths` (stage 7, 2026-12-16) | **done earlier** |
| Device_results.csv real devices only | `docs/3d/Device_results.csv`: 7 M4 Mac rows **PARTIAL** (offscreen Debug test host, see notes); 66 rows **NOT RUN** (iPhone floor, base/M-series iPad, M1 Air, Intel, and the M4 rows the harness does not cover) | **partial** — owner devices |

## Pictures (iPhone simulator renderer, offscreen 2×, INV-2041)

`docs/evidence/adaptive-3d-2026-12-18/`: `inv2041-received-glyphs.png` / `-high-detail.png`, `inv2041-missing-glyphs.png`
/ `-high-detail.png`. Received: rupee coins, bank-statement pages, the statement set, the violet reference, the globe and
the return arrow on R-19. Missing: page 3 stays the unresolved wire box with the caution marker beside it, R-19 stays an
open question, e8–e10 dashed without arrowheads.

## Not done / owner side

Physical-device rows; an on-screen visual check by a person; MSAA tiers; energy and thermal runs; VoiceOver with the path on.
