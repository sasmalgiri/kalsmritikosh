# Map story P4–P5: evidence (2026-12-10)

Spec: `docs/MAP_STORY_DESIGN_2026-12-09.md` P4 (draw, edit, withdraw and undo links by hand, with a source) and P5 ("Draw
the story": rules + AI suggestions shown on the map), with the owner's decision 5 of 2026-12-09 (the rules pass also runs
after Auto-fill and after documents are added).

## How these pictures were made

They are **off-screen renders** of the real `CaseMapCanvas` (and of the real "What was drawn" sheet), made by
`CaseMapStoryRenderP45Tests` in the same way `CaseMapStoryRenderTests` makes the P1–P3 and P6–P7 pictures: the app's state is
booted on a temporary ledger, the persona walk's investigator case is built (`PersonaWalkCaseTests.makeCase`), and the case is
read through the live map service in the Overview with its groups open. 860 × 620 px on white (the sheet 520 × 300). They are
not on-screen screenshots, and the app was not launched.

The AI in P5 is a **scripted reader** (the `SmartMapS10Tests` pattern): no network, no key, no model. It returns three link
proposals, two citing an exact passage of the case and one with no citation. They go through the case's real AI assistant
(`CaseAIAssistService.run`, its verifier and its proposal store) and the real map read (`CaseAIAssistService.proposals`).

Run: `xcodebuild test-without-building … -only-testing:KalsmritikoshTests/CaseMapStoryRenderP45Tests` (with
CaseMapDrawStoryTests, HelpRegistryTests and SmartMapS9Tests in the same run: 33 passed, 0 failed), then
`xcrun xcresulttool export attachments`. Each `.txt` holds that run's counts.

## The pictures

| File | What it shows |
|---|---|
| `map-story-p4-hand-drawn.png` | Vikram Rao's card selected, with the **link handle** (the small ○ with a link symbol) on its right edge — drag from it to another card to open the link editor. A purple **"approved" line drawn by hand** from Vikram Rao to the second payment, resting on the passage "Vikram Rao approved the second payment" in Asha Rao's statement. A hand-drawn "related" line from Asha Rao to Vikram Rao saved as **"None — my own judgement"** (drawn dotted, "Your link — no source cited"). Top left: **"1 automatic line you dismissed"** — the case's "belongs to the case" line to the task was dismissed ("This automatic line is wrong…"); the task itself is still on the map. Counts: 15 items, 9 lines. |
| `map-story-p5-suggested.png` | After "Draw the story": the AI's two cited suggestions drawn **violet and dashed** — Vikram Rao → second payment ("approved"), and the bank statement → allegation A1 ("supports", its **sparkle** marker visible at the line's middle). The third suggestion (Asha Rao "related" Vikram Rao, no passage verified) is **not drawn**, because "Show unsupported suggestions" is off. |
| `map-story-p5-what-was-drawn.png` | The sheet: "From your records: 8 lines (2 belong to the case, 3 money, 3 evidence). Suggested by the AI: 3 lines waiting for you (2 cite a passage, 1 do not). The AI read 2 of the 2 documents of this case… 3 of these lines are new since you pressed the button." with "Review them one by one" and Done. |
| `map-story-p5-accepted.png` | The same map after **Accept** on the approval suggestion: it is now the person's line, **solid purple** (the "approved" colour) with the same passage; the other suggestion stays violet and dashed. |

What the tests check besides the pictures: the hand-drawn line carries its passage (`sources[0].quote`) and is solid purple; the
own-judgement line is dotted; the dismissed line is gone from the map and counted; the suggestions are violet, dashed, with a
sparkle, asserted by the AI, pending review, with the verified passage as their source; the hypothesis is not in the shown
lines; after Accept the line is an investigator link, solid purple, with the same quote. Ink was found along the hand-drawn,
suggested and accepted lines (pixel probes along each line).

## Weak points (recorded, not fixed)

- **Lines through cards.** In this Overview layout the person sits directly above the payment, so the "approved" line runs
  straight down behind an event card and a document card. In `map-story-p5-accepted.png` the ✓ marker at the line's middle
  falls under the bank-statement card and cannot be seen. The Story layouts (P6) place people, money and documents in
  separate lanes; these pictures use the Overview so they compare with the P1–P3 pictures.
- **The own-judgement line is very short.** Asha Rao's and Vikram Rao's cards sit side by side, so the dotted line between
  them is only a few points long: its arrowhead shows, its dots barely do. The test checks the style (`dotted`), not pixels.
- **No words on the lines at this zoom.** The whole case is fitted into 860 px, below the zoom at which line words are
  written, and the selected card's lines found no free place for their words; the words are in each line's card and the list.
- **Toolbar over a card (P4 picture).** With a card selected, the map's own buttons (pin, hide, Quick look) widen and sit
  over the task card at the top left.
- **"New lines" counts the hidden one.** The sheet says "3 of these lines are new"; one of the three is the hypothesis that is
  not drawn until "Show unsupported suggestions" is ticked.

## Notes on choices made where the spec left room

- **Label column.** P4's spec lists the passage columns for v229; the link editor also has "words on the line (≤ 80
  characters)", so v229 adds a nullable `label` column too (fixed once written, like the rest of a link).
- **Dismissals can be undone.** `case_map_link_dismissals` is append-only; "Show again" writes a `restored` row, and the latest
  row for a line holds. Nothing is deleted.
- **Accepting a link proposal draws the link.** Before P5, accepting an *interpretive* link proposal recorded only the decision.
  P5 makes Accept (and Correct) on any link proposal draw the person's link with the passage it cites — the spec's
  "Accept turns the line solid … with the same passage". Same-person and decision-only proposals are still refused and are
  not drawn on the map as suggestions (they are decided in People and on the question).
- **Passage picker.** "Where is this said?" searches the case with the case search service: its documents (each match's words,
  with the page when known) and its own records through `CaseRecordSearch` (a record's cited passage). A document match
  stores the version, the document and the words; the case search's passage id is a reading chunk, not an evidence block,
  so it is not stored as the block (the page goes into the document's name instead).
- **The link editor is a popover** beside where a line was dropped (or beside the selected card for L); when correcting a
  suggestion from the details, the list or the one-by-one review, it opens as a sheet.
- **Rules pass after Auto-fill / new documents** (owner decision 5): the rules are part of the map's projection, so the pass
  is "read the case again and draw the new lines the records prove in". `AppState.autoFillCase` and
  `AppState.addDocumentsToCase` ask for it on `CaseMapRulesPass`; an open map of that case does it. No AI, nothing sent.
