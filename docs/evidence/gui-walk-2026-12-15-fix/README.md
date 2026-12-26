# GUI walks on b58b8755 (agent, 2026-12-15 15:30–16:55 IST)

Build: Debug, made by Xcode from the working tree at b58b8755 (the consent fix) — the walk scripts' two fixes below were
uncommitted and touch no app code. Every launch through `scripts/gui-walk/lib.sh` (`--ui-test --acceptance-case
--ui-walk-simulated-plan=aiIncluded`, throwaway ledger, nothing sent or bought). Window sized by `size_window`:
1440 × 846 on a 1470 × 847 usable screen. User paths in the outputs are shortened to `~/`.

| Walk | Result |
|---|---|
| `scripts/gui-walk-l1.sh` (`l1-output.txt`) | **47 passed, 0 failed, 2 stated limits** (money and contradictions without AI); routes 1–4, 19, 42–47, 49, 50, 53, 54 pass |
| `scripts/gui-walk-routes.sh`, full (`full-output.txt`, `full-routes.tsv`, `routes-exports-sha256.txt`) | **80 passed, 4 failed.** Every route it walks passes except 40 (DEVONthink not installed: the app saved the note in its container and said where; the walk's shell cannot read the container — same as ccbb008b). Routes 12 and 16 now pass. The other three failures are the map-story pointer checks (below) |
| Subset `ONLY=mapstory-hover,mapstory-link,jobs,datalab` (`routes-output.txt`) and `ONLY=datalab` (`dl2-output.txt`) | route 12 PASS; Space Quick look PASS in this run; hover card and drag-to-link FAIL; route 16 PASS (after the palette fix) |
| Consent walk | 8 of 8 — `docs/evidence/gui-walk-2026-12-15-consent-recheck/` |

Walk-script fixes found by these runs: route 16 opened "The constitution" — ⌘K "Result tables" is not the screen's
palette name, "DataLab" is (it had been classified as walk geometry; it was the name); a missing banner frame
("not found") broke the routes walk under `set -u` after the merged-screen checks.

Map story pointer checks, still open and not classified: at 1440 × 846 the cards lie inside the map
(`ms01-hover-card-1440.png`), the selected card's Quick look (Space) opened in one run and not the other, and the pointer
moved by `axq moveto` / `axq drag` did not produce the hover card or the link editor in either run. Whether synthetic
pointer events reach the map's hover and drag handlers is not established; a person's pointer check is the remaining
evidence.
