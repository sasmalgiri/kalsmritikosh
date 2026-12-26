# Agent GUI walks on candidate 67bf9f87 (2026-12-18)

Debug build of the tree at e5192073 (67bf9f87 adds only test files and documents), this Mac (Mac16,12, macOS 27.2.1),
throwaway ledger, nothing sent or bought. Agent-driven (System Events and real pointer events), not a person.

| Walk | Final result | Earlier runs |
|---|---|---|
| Consent and plans (`consent/walk-output.txt`) | **8 passed, 0 failed** | run 1: 1/3 — the first-launch "Your work" sheet was still open when New case was pressed (timing) |
| L1 acceptance (`l1/l1-output.txt`) | **47 passed, 0 failed, 2 stated limits** | — |
| Output routes (`routes/routes-output.txt`, export digests `routes-exports-sha256.txt`) | **82 passed, 2 failed**: route 40 (DEVONthink not installed), the 2D drag-to-link under the synthetic pointer — the same two as 71139602 | run 1: 84/2 — route 38's save panel not yet open when the folder was typed; the 2D drag-to-link passed there |
| 3D editing (`3d-edit/walk-3-log.txt`) | **24 passed, 0 failed** — menu, note, dispute, long press in place, drop on a record (link editor), drop on empty space (moves), full screen, Esc | run 1: 22/2 (long press in place; the move screenshot compare); run 2: 19/2 (the record not re-found after the note; the move compare) — the same walk-check flakiness as on 71139602 (`docs/evidence/3d-editing-2026-12-17/mac/`) |

The high-detail path is off by default; its pictures and measurements are in `docs/evidence/adaptive-3d-2026-12-18/`
and `docs/3d/PERFORMANCE.md`.
