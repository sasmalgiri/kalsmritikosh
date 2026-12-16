# 3D map — review packet (3D kit §7, stage 7)

Governing: `docs/owner-instructions-2026-12-15/3d-kit/Kalsmritikosh_3D_Implementation.md` §7 last paragraph: "a review
package containing the tested commit and schemes, Xcode test results, native capture and checker log, three platform
recordings, integrity negative tests, locale and role coverage, measured performance, known limitations and rollback
procedure. Verify the disabled path once more using the same build." Progress record: `docs/3d/STATUS.md`.

Legend: **agent — done** (built and verified by the agent, with the evidence named), **CI** (verified by the full
parallel CI run of the candidate — see `docs/RELEASE_CANDIDATE.md`), **OWNER** (needs a person, a device or the owner's
judgement; the agent cannot do it here), **not done** (with the reason).

Owner's standing decisions that bear on this packet: the release ships with the 3D map (2026-12-15); owner checking,
native/practitioner review, VoiceOver person check and the 8 GB Mac run were **waived for the release** on 2026-12-12
(`SHIP_DECISIONS.md`) with the honest disclosures kept — the OWNER items below are listed so they stay visible, not
because the release waits for them. The spec's own gate for stage 7 ("enable by default only after the product owner
reviews visual parity") is overridden by the owner's 2026-12-15 instruction to release with the 3D map; the visual
sign-off therefore remains an open owner item, disclosed here.

## 1. Tested commit and schemes

| Item | Record |
|---|---|
| Branch | `investigations-next` |
| 3D work | `ad83bc4b` … `ebe9c375` (stages 1–7, §6.2 resolver, gaps 1–2), then `bb152322` (auto-orbit power policy), `9106a559` (the three defects the on-screen walk found), `2cd9b862` (the walk, its evidence, these documents); the frozen candidate commit is in `docs/RELEASE_CANDIDATE.md` |
| Schemes | `Kalsmritikosh` (macOS app; tests `KalsmritikoshTests`), `KalsmritikoshViewer` (iPhone/iPad app; tests `KalsmritikoshViewerTests`, `KalsmritikoshViewerUITests`) |
| Shared code | `SyncCore/CaseDomain/SpatialMap/` (snapshot, camera, curves, layout, evidence rules, budget), `SyncCore/SpatialMapUI/` (Metal renderer, shaders, surface, shell, labels, list, strings) — in both apps |
| Hosts | `Kalsmritikosh/UI/MacSpatialAdapter.swift`, `KalsmritikoshViewer/ViewerSpatialAdapter.swift` |
| Default | `spatialMapEnabled` **on** (stage 7); the map opens in 2D until 3D Orbit is chosen; switch in Settings (both apps) |

## 2. Xcode test results

| Suite | What it proves | Where | Status |
|---|---|---|---|
| `SpatialMapCoreTests` 13 | snapshot validation, stable IDs, camera, clip matrix = overlay projection, gestures, travel, curves, layout, **native capture on all 15 poses** | Mac + iOS | agent — done (Mac); CI (iOS) |
| `SpatialSceneTests`, `SpatialMapFeatureTests` 3, `SpatialInteractionTests` 13, `SpatialGraphQualityTests` 5 | scene/instancing/dashes, flag (on by default, off by the person, the launch argument's string), gestures/picking/focus/trace/keyboard/list, graph quality | Mac + iOS | agent — done (Mac); CI (iOS) |
| `SpatialRenderTests` 5, `SpatialPickingTests` 4 | real Metal renderer from the default library: frames at 0/90/180/270/360°, identical after one turn, labels on/off, every item reachable by a tap, occlusion | Mac GPU | agent — done |
| `MacSpatialAdapterTests` 8 | 2D ↔ 3D same records/folds/links/versions/selection, deterministic layout, scope token, history revision, money direction | Mac | agent — done |
| `ViewerSpatialAdapterTests` 5, `ViewerSpatialJourneyTests` 3, `SpatialEvidenceJourneyTests` 8 | phone board → map, restricted evidence absent, role changes, INV-2041 missing → received → altered (R-19 → P-42 supported on receipt, withdrawn when altered, never P-41), source failures, ALCOA++ rows, no harness/export in shipped code | Mac + iOS | agent — done (Mac); CI (iOS) |
| `ChronologyOriginalTests` 4 | gap 1: phone schema v5 migration / interruption / old reader, citation-only linking, restricted, S7 package/backup/restore/older/newer | Mac + iOS | agent — done (Mac); CI (iOS) |
| `SettlementRule*`, `SettlementConsumerRegressionTests`, forensic pilot/slice/expansion suites | §6.2 money matrix and gap 2 (one rule for the schedule) | Mac | agent — done |
| `SpatialPerformanceTests` 4 | budgets, focused subset, identical collision pass, 20 enter/exit cycles | Mac GPU | agent — done; on CI recorded without budgets (paravirtual GPU) |
| `SpatialRecoveryTests` 3, `SpatialRecoveryModelTests` 6 | device/library/pipeline failure → fallback with Retry; late scene dropped; revoke mid-load; power policy; disabled; subset; no network; no logging | Mac GPU / both | agent — done (Mac); CI (iOS) |
| Whole test targets | every suite of both apps | CI | CI — run id in `docs/RELEASE_CANDIDATE.md` |

## 3. Native capture and checker log

`docs/3d/evidence/native-capture.json` (production projection and curve code, 15 poses at 1036×615, 810×444, 380×410)
and `docs/3d/evidence/native-capture-checker.txt`: "Reference OK. 3 source lines, 15 poses, 135 node positions, 165 curve
midpoints. Native capture file matches reference tolerances." — agent — done. Offscreen Metal frames of the fixture:
`docs/3d/evidence/orbit-*-labels-{on,off}.png`, `iphone-home-received.png`.

## 4. Platform recordings

| Recording | Status |
|---|---|
| Mac app, live, the acceptance case with the 3D map, frames at 0°/90°/180°/270°/360°, normal and maximum depth, from behind | **agent — done 2026-12-16**: `scripts/3d/mac-orbit-walk.sh` (throwaway acceptance ledger, Debug build, 1440 × 846 pt), 57/57 checks; frames and log in `docs/3d/evidence/mac-live/` — 2D before, 3D with the question only, 3D after the documents were added while open, 0°/90°/180°/270°/360° at 100 % and 165 % depth, 0 % flat, 180° from behind and below, 2D again, the disabled launch. Each orbit frame differs from its neighbour and shows drawn records. The walk found three defects, fixed the same day (`docs/3d/STATUS.md`, "the on-screen Mac walk and what it found"): hidden 3D controls in the accessibility tree, an empty stage after documents were added while 3D was open, the launch argument not turning the feature off. A recording as video was not made (frames only). |
| iPhone recording (portrait, landscape) | **OWNER** — no device and no simulator runtime on this Mac |
| iPad recording (split view, pointer + touch, inspector) | **OWNER** — same |
| Visual sign-off against the HTML hardware renderer at matched viewports | **OWNER** (the spec's stage-7 gate; overridden for the release by the owner's 2026-12-15 instruction — disclosed) |

## 5. Integrity negative tests

Altered page 3 under the unchanged digest → page on hold, reliance withdrawn, net invalidated, no reassignment to P-41,
earlier assessment kept (`SpatialEvidenceJourneyTests.altered`, `ViewerSpatialJourneyTests.journey`); a matching digest
alone relies on nothing (`integritySeparate`); a credit's recorded original without an authorised, versioned, current
citation naming it links nothing (`ChronologyOriginalTests.onlyThroughTheCitation`, `.restrictedCitation`); money matrix
(refund without target, other account, other currency, partial, duplicate import, duplicate debit ID, ordinary receipt,
missing invoice, incomplete statement, conflicting credit) — `SettlementRuleMoneyMatrixTests`. agent — done.

## 6. Locale and role coverage

| Item | Status |
|---|---|
| Every 3D word from the host catalogue: Mac Shell `map3d.*` (incl. stage 7 `map3d.subset`, `map3d.showMore`, `map3d.setting.*`), Viewer `map3d.*` + chronology words of gap 1 — eleven languages, the ten translations machine drafts marked `needs_review` | agent — done (`bash ci/guards/run-all.sh`: localization catalogues clean) |
| Native review of the ten machine translations | **OWNER** (waived for the release 2026-12-12; disclosed) |
| Roles: owner / investigator / reviewer / viewer / contributor; restricted evidence; revoke; role change epochs | agent — done (`ViewerSpatialAdapterTests`, `ChronologyOriginalTests.restrictedCitation`, `SpatialRecoveryModelTests.revokedMidLoad`) |
| VoiceOver, Dynamic Type, Increase Contrast with a person; RTL where supported | **OWNER** (VoiceOver person check waived 2026-12-12; disclosed). Automated: the list is the surface's accessibility children and reads every record (also outside a focused subset); label scaling and contrast styles are unit-tested |

## 7. Measured performance

`docs/3d/PERFORMANCE.md` — this Mac (Apple M4): 100/200 p95 frame 17.5 ms (30 s orbit), first usable frame 52 ms,
selection 8 ms; 500/1,000 and 2,000/4,000 shown as a 150-record focused subset with counts, Show more and List: p95
25.9 / 24.5 ms; 20 enter/exit cycles without growth. agent — done. Older iPhone, iPad and Mac, background energy:
**OWNER** (devices).

## 8. Offline, privacy and logs

No network API and no logging call in the 3D code (test + `ci/guards/no-network-evidence-layers.sh`); a full fixture
pass makes no URL request (`SpatialRecoveryTests.noNetworkNoLogging`); the fixture JSON, HTML and MP4 are in no app bundle
(`docs/3d/STATUS.md`). agent — done. An airplane-mode run with a network inspector on a device: **OWNER**.

## 9. Release builds load the default Metal library

`scripts/3d/check-release-metallib.sh` (Release, unsigned, throwaway derived data, both apps), run 2026-12-16 on the
stage-7 code — agent — done, **passed**:

```
ok   Mac Release bundle: default.metallib 38780 bytes, all 7 3D functions present
ok   Mac Release bundle: Metal loaded the library on Apple M4 and made all 7 functions
ok   iOS Release bundle (KalsmritikoshViewer.app): default.metallib 38716 bytes, all 7 3D functions present
Release Metal library check passed for both apps.
```

The iOS library is checked for its functions only; loading it on a phone or tablet is part of the OWNER device run (§4).
An archived, signed build was not made (no signing here).

## 10. Known limitations

- Graphs over 150 records are drawn as a focused subset (explicit counts, Show more, List with everything) — a measured
  level-of-detail choice, not a hidden cut; labels: at most 120 tried per frame.
- Frame times are offscreen upper bounds on one Mac; on-screen pacing, older devices and energy are not measured.
- iOS rendering, gestures and screens are compiled and unit-tested but not seen on a device or simulator here.
- The 2D map was not measured in the same harness (no 2D code changed).
- Phone packages: a v5 package carrying the new chronology fields is refused by a v4 device until it is updated.
- The chosen mode (2D / 3D Orbit) is remembered per person on the device: a person who chose 3D Orbit opens later cases in
  3D (the unit test `onUsesRememberedMode`); a fresh person opens in 2D. Adding documents while 3D is open clears and
  redraws the stage (a brief blank, then the new records; an isolated trace is not kept across that redraw).

## 11. Rollback procedure

`docs/3d/ROLLBACK.md` — per person (Settings switch), per device (`defaults`), release default (one line), previous
candidate (with the phone schema v5 consequences). agent — done.

## 12. Disabled path on the same build

`SpatialMapFeatureTests.onByDefaultOffBySetting`, `.launchArgumentString` and `SpatialRecoveryModelTests.disabledByPerson` run in
the candidate's CI run (CI). The disabled path on screen, same build, second launch with `-spatialMapEnabled NO`: **agent —
done 2026-12-16** (`mac-orbit-walk.sh`: no 2D / 3D switch, no 3D surface, the 2D map with its toolbar; frame
`docs/3d/evidence/mac-live/50-disabled-2d.png`). Before the fix of the same day the argument's string was read as "on".

## Owner-only items (summary)

1. iPhone and iPad recordings (portrait/landscape, split view, pointer + touch) and measurements on an older iPhone, iPad
   and Mac, background energy.
2. VoiceOver / Dynamic Type / Increase Contrast by a person.
3. Native review of the ten machine translations.
4. Visual sign-off of the app against the HTML reference (0°/90°/180°/270°/360°, normal and maximum depth, from behind).
5. Airplane-mode run with a network inspector on a device.

Items 2 and 3 were waived for the release by the owner on 2026-12-12; 1, 4 and 5 are disclosed as not verified.
