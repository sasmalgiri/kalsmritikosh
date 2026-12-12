# Map story P8–P9: evidence (2026-12-10)

Spec: `docs/MAP_STORY_DESIGN_2026-12-09.md` §3.1, §3.2 (familyTree, fishbone), §3.7, "### P8", "### P9" and the owner's
decisions of 2026-12-09.

## How these pictures were made

They are **off-screen renders** of the real `CaseMapCanvas`, made by `CaseMapStoryRenderP8Tests` (and, for the persona-walk
genealogist, `CaseMapStoryRenderTests.storyPerProfession`) the same way as the P1–P7 pictures: the app's state booted on a
temporary ledger, the live map service, the canvas in a window that is never shown, 860 × 700 px on white. They are not
on-screen screenshots, and the app was not launched. Run: `xcodebuild test-without-building … -only-testing:` the 32 suites
listed in the commit message, then `xcrun xcresulttool export attachments`. Each `.txt` holds that run's counts.

The family case (`CaseMapStoryRenderP8Tests.familyCase`) is a genealogist's research case "Is John Mills the son of Ann Reid?"
with two documents (a baptism register and an 1881 census), seven people, and nine family lines drawn **through the real
repository** (`CaseMapRepository.addLink`, schema v230), each with the passage that states it: William + Mary → Thomas;
Thomas + Ann → John and Jane; and the census naming Arthur Pike as John's father.

| File | What it shows |
|---|---|
| `map-story-p8-family.png` | The genealogist opens on the **Family tree** (no layout chosen by hand). The lane is titled "Family tree — Every relationship cites its source; conflicts are shown, not resolved by the app." Three rows: Mary and William Mills; Thomas Mills, Ann Reid (side by side, joined by the "married to" line) and Arthur Pike; Jane and John Mills. Every "parent of" arrow points down to the child. John has three recorded parents, so a **red ✕** sits above his card and the card says "Parents conflict — both shown"; every parent stays in the tree. The register, the census and the dated baptism are under "Records and sources"; the baptism is on the timeline (2 Apr 1871). Counts: 11 items, 10 lines, 7 people in 3 rows, 7 parent lines (7 with ink along them), 2 spouse lines, 1 conflict. |
| `map-story-p8-family-hover.png` | The same tree with the pointer on Ann Reid → John Mills: the line's card gives "parent of (as the source states)", the reason, **Sources: 1 — baptism-register-st-marys-1871.pdf, page not recorded — "John, son of Thomas Mills and Ann Reid"**, "Recorded by Ada", and the rest of the map dimmed. |
| `map-story-p8-outline-bundles.png` | The investigator's Story (the persona-walk case) zoomed out to the outline level (scale 0.26). No single lines: 17 lines in view become 6 bundles between lanes, each with its count (×3 documents ↔ events, ×3 documents ↔ people, ×1 …). The map says "Zoomed out: the lines between areas are drawn as one line each, with how many (×n). Zoom in to see each line." |
| `map-story-p8-genealogist-no-family-lines.png` | The persona-walk supplier case opened as a genealogist: no parent or spouse lines yet, so the tree's dashed slot says how to draw one ("drag from a person's ○ … choose "parent of" or "married to", with the record that says so"); the case's people wait under "People not in the tree yet", everything else under "Records and sources". |
| `map-story-p8-budgets.txt` | The §3.7 budgets (below). |

## The §3.7 budgets (`CaseMapPerfHarnessTests.mapStoryBudgets`, always run; a Debug test build on this Mac)

| Budget | Measured | Note |
|---|---|---|
| First paint of the Story at 2,000 items ≤ 500 ms | **34.0 ms** (first run 47.6 ms) | Layout + cull + bubbles + line scene + curves + hit-test grid for a 1440 × 900 view fitted to the whole Story. Fitted, 2,000 items are past 400 in view, so they draw as 1 card and 17 bubbles, and at the outline zoom there are no single lines: this measures what the person first sees, not a close-up. |
| Hover hit-test ≤ 2 ms at 1,500 lines | **0.38 ms** a query (0.59 ms) | 500 random points over 1,500 random curves; the grid is built in 19.7 ms once per drawing. The grid's answers equal testing every line (`CaseMapClusterTests.edgeIndexMatchesBruteForce`). |
| Motion layer ≤ 4 ms a frame at 60 money lines | **1.35 ms** (2.28 ms) | The plan plus 3 particle positions on each of 60 money lines and the pulses; Core Graphics drawing itself is not timed. |
| Projection with the story rules ≤ 1.25 × without | recorded only in the full run | `measure()` now loads each case three times with the story rules' inputs (people in the documents, profiles, AI suggestions) and three times with them empty, and records the ratio as a target ("met"/"NOT MET") like the §13.3 targets. The always-run smoke case is tiny; the 50,000-item figure needs `CASE_MAP_PERF=1` (not run here). The synthetic harness case has no entity mentions, so the ratio mostly measures the case rules and the empty ledger reads. |

## Choices made where the spec left room

- **The genealogist opens on the Family tree** (was the Timeline until P8). It is their profession's shape (owner decision 3);
  a case with no family lines still opens readably (slot with instructions, people waiting below, timeline at the bottom),
  and the Timeline is one choice away under "Layout".
- **Generations**: the longest line of parents above; spouses share the lower row; a person with no parents recorded sits one
  row above their nearest child (so Arthur Pike sits with the parents, not the grandparents). AI suggestions are drawn but
  never shape the tree.
- **The red ✕** is drawn above the child whose records name more than two parents (we cannot tell which two "belong
  together"); the badge on the card and VoiceOver say "Parents conflict — both shown".
- **Money keeps its arrowheads and amounts at the compact zoom** (owner decision 1: the amount is written on the line, and
  Reduce Motion relies on arrowheads for direction). Other lines lose words at compact and arrowheads below standard, as §3.7 says.
- **Areas for bubbles and bundles**: in the Story, the lane; elsewhere a 1,200-unit square of the map (the per-kind groups of
  the other views are scattered, so a bubble at their middle would sit far from its cards). Bubbles are kept in memory only
  (`expandedClusters`), opened through `toggleCollapse`; saved views and the collapsed groups are not touched.
- **Fishbone**: an item the person dragged onto a bone (their own position under `story:fishbone`) is listed with that bone,
  the bone's "drag an item here" slot goes, and the item leaves the tray. The app still places nothing on a bone.
- **The Timeline's "Not tied to a person" lane** (the P6–P7 weak point): an undated account whose payments are tied to no
  person now heads that lane beside its payments, instead of waiting in the tray below the timeline.

## Weak points (recorded, not fixed)

- **Bundles end in the middle of a lane**, not at a card: in `map-story-p8-outline-bundles.png` two bundles meet in the empty
  middle of "Events, in date order", and lane titles overlap at this zoom (the P6 lanes' titles were never sized for 0.26).
- **First paint at 2,000 items is measured fitted**, i.e. bubbles only; a close-up of a dense area (many single lines) is not
  timed separately.
- **The tree's lines cross** when a child has parents from two places in the row (Thomas → Jane crosses Ann → John): no
  crossing reduction beyond ordering each row under its parents.
- **The ✕ sits among the arrowheads** above John's card; it is visible but small at this zoom.
- **The family case's spouse lines carry no words** in the picture: they are short and the words found no free place (their
  card and the list say "married to").

## P9 (the parts that are not screens)

- **Help** (`HelpRegistry`): three new topics — "Lines on the map: what each line says, and how a busy map stays readable"
  (kinds of line, money width and amount, merged lines, bundles, bubbles, the 1,500-line limit), "The Story view: your
  profession's layout, and the family tree" (the layouts, drawing parent and spouse lines with their source, the GPS rule,
  conflicts, the fishbone's bones) and "Replay the story". "Draw the story" and "Draw, correct and undo lines on the case map"
  were already there from P4/P5 and are not repeated; P8 added the per-type help for "parent of" and "married to".
  `docs/USER_MANUAL.md` and `docs/HELP_COVERAGE_MATRIX.md` are the test run's own renderings (attachments of
  `HelpRegistryTests.generatedDocsMatch`); `docs/BEGINNER_GUIDE.md` did not change (the new topics are not on the beginner path).
- **The count line**: "N record(s) in M store(s) the map does not draw: …" became "N administrative records (…) are listed
  under Coverage, not drawn", naming the two busiest stores in their inventory words (`CaseMapCoverage.plainName`, e.g.
  "contact details"); "N stores could not be counted — see Coverage" stays when that happens. The line from the test case is in
  `map-story-p9-coverage-line.txt`: "23 administrative records (actions, map layout…) are listed under Coverage, not drawn" (a store
  with no inventory words is named from its table, so "map layout" reads less plainly than "contact details").
- **`docs/SMART_MAP_COMPLETION_MATRIX`**: rows MAP-STORY-01 … 13 (spec ref `MS-2026-12-09`; `scripts/smart-map-matrix.py` now
  counts that ref as a supplement). P1–P8 and the P9 help and count line are AUTOMATED_VERIFIED (code-tested); the GUI walk
  routes are IMPLEMENTED (written, not run). **None is UI_VERIFIED**: nothing of the map story has been seen in the running app.
- **GUI walk** (`scripts/gui-walk-routes.sh`), four sections run right after the setup, each runnable alone:
  `ONLY=mapstory-hover,mapstory-link,mapstory-draw,mapstory-replay APP=<Debug app> bash scripts/gui-walk-routes.sh`.
  - `mapstory-hover`: rests the pointer on the first document card (new `axq moveto`) and waits for `case.map.hoverCard`;
    then selects it and presses Space (Quick look). Shots ms01, ms02.
  - `mapstory-link`: selects a document card, drags from its link handle (the card's right edge; new `axq drag`) to the
    question card, expects `case.map.linkEditor`, chooses "None — my own judgement", gives a reason, "Record link", then Undo.
    Shots ms03, ms04.
  - `mapstory-draw`: `case.map.drawStory.button`, "Only the lines my records prove" if the AI plan asks, then the "What was
    drawn" sheet and Done. Shot ms05.
  - `mapstory-replay`: `case.map.replay.start`, pause if playing, `case.map.replay.next` twice (the caption must change),
    `case.map.replay.stop`. Shot ms06.
  To make this possible each card's accessibility element now has the card's own frame (it was the whole canvas), the canvas
  is `case.map.canvas`, and the replay controls have identifiers (`case.map.replay.start/previous/playPause/next/stop`).
  **These routes were not run** (the agent cannot drive the app); `axq.swift` type-checks. Expect to adjust timings on the
  first run.
