# 3D map — rollback procedure

Governing: 3D kit §7 stage 7 ("rollback tests", "rollback procedure" in the review package). Applies to the combined
macOS + iOS release candidate that ships the 3D map on by default (stage 7, 2026-12-16).

The 3D map keeps **no data of its own**: no database table, migration, sync event, custody entry or file. It reads the
same authorised projection (Mac) or board (iPhone/iPad) the 2D map reads, and keeps only two per-person preferences on
the device (`spatialMapEnabled`, `spatialMapMode`) plus the first-use sweep marker (`spatialMapPreviewShown`). Turning it
off, at any level below, therefore loses nothing and needs no data step.

## Level 1 — one person, one device (no build)

- **Mac:** Settings ▸ Modules ▸ **3D map** off. The 2D / 3D switch disappears from the case map; the 2D map is exactly as
  before (stage 1 gate: no route or saved map changed).
- **iPhone / iPad:** Start ▸ **3D map** off. "Open 3D map" disappears under the case map summary; the summary and its
  list stay.
- If the 3D surface cannot start (no Metal device, shader library or pipeline), nothing needs turning off: the map shows
  the 2D map (Mac) or the list (iPhone/iPad) with the reason and **Retry** (`SpatialRecoveryTests`).

## Level 2 — a managed device or a support case (no build)

`defaults write ecosanskritiinnovation.Kalsmritikosh spatialMapEnabled -bool NO` (Mac), or the launch argument
`-spatialMapEnabled NO` (read as a boolean since 2026-12-16; before that fix the argument's string was ignored and the
feature stayed on — the `defaults write` form always worked). The person's own switch shows the same state.

## Level 3 — the release default (one-line build change)

In `SyncCore/SpatialMapUI/SpatialMapFeature.swift` set `defaultEnabled = false`, update
`SpatialMapFeatureTests.onByDefaultOffBySetting` to expect off, rebuild both apps, run `bash scripts/release-check.sh`.
Everyone who never touched the switch gets the 2D map only; anyone who turned it on keeps it on (their choice is stored).
This restores the pre-stage-7 behaviour (flag off by default) without removing code.

## Level 4 — a whole previous candidate

Ship the previous frozen candidate (`docs/RELEASE_CANDIDATE.md` history; before the 3D map: `b58b8755`). Consequences:

- **Mac:** none for data — no 3D-specific schema exists.
- **iPhone / iPad case store:** this candidate's store is **schema v5** (gap 1: `chronology.account`, `transaction_id`,
  `original_transaction_id`, added in place with `ALTER TABLE ADD COLUMN`). A v4 app opens a v5 store and reads it (an
  older reader's column list still works — `ChronologyOriginalTests.migration`); lines it writes leave the three fields
  empty. The v4 → v5 migration left a rollback copy `cases.sqlite.before-v5` next to the store.
- **Between devices:** a package from a v5 device that carries the new fields is **refused whole** by a v4 device ("made
  by a newer version of the app — update this device"), nothing half-applied (`ChronologyOriginalTests.travels`);
  packages from v4 devices still apply on v5. So during a rollback, update every device of a person to the same version
  before they exchange cases again.

## Verification of the disabled path on the same build

`SpatialMapFeatureTests` (off by the person → 2D only, whatever mode was remembered), `SpatialRecoveryModelTests
.disabledByPerson`, and the stage-1 gate tests run in every CI run of this candidate. The disabled path on screen (the
Mac walk with `-spatialMapEnabled NO`) is recorded in `REVIEW_PACKET.md` when the screen was available.

## The high-detail path (2026-12-18)

`spatialMapEnhanced` is **off by default**. A person who turned it on turns it off in the same Settings place (Mac:
Settings ▸ Modules ▸ 3D map ▸ High-detail 3D models; iPhone/iPad: Settings ▸ 3D map), or `defaults write
ecosanskritiinnovation.Kalsmritikosh spatialMapEnhanced -bool NO`, or the launch argument `-spatialMapEnhanced NO`. Off
gives exactly the existing glyph scene (`SpatialStudioSceneTests.offIdentical`). No data, migration or sync is involved. A
damaged mesh file disables only its model (the record keeps its glyph); a damaged manifest disables the path.
