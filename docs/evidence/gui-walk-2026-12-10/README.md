# GUI walk 2026-12-10: map story routes (P9), on screen

**What was walked:** the Debug build of the working tree after commit 1f203510, plus the fixes below. It ran on the throwaway
acceptance-case ledger (`--ui-test --acceptance-case --ui-walk-simulated-plan=aiIncluded`) in a window of 1,100 × 720 pt.

**How:**
`ONLY=mapstory-hover,mapstory-link,mapstory-draw,mapstory-replay APP=<Debug app> bash scripts/gui-walk-routes.sh`
(System Events and the AX API; pictures are of the window only).

**Result of the final run: 10 passed, 0 failed** (`run.log`). Pictures:

| File | What it shows |
|---|---|
| `ms01-hover-card.png` | The pointer resting on a document card opens its hover card. |
| `ms02-quick-look.png` | Space opens the same card for the selected item. |
| `ms03-link-editor.png` | A drag from a document card's link handle to A1 opens "Link to another item". It offers the kinds of line allowed between these two items, "Where is this said?" and "None — my own judgement". |
| `ms04-line-drawn.png` | "Link recorded as your own judgement (no source cited). Undo withdraws it." A1's card now lists "1 evidence" line. Undo then withdrew it. |
| `ms05-what-was-drawn.png` | Draw the story's "What was drawn" sheet. |
| `ms06-replay.png` | After Auto-fill, Replay steps through dated items: "Step 3 of 4 — 6 Mar 2026 — Event: Invoice INV-2041 Dalvoria Traders". |

## Defects the first runs found, fixed before the final run

1. **The map had about 250 pt.** The map's header, two rows of buttons, the first-use card and up to six notes took the
   window. Now, when the map workspace is shorter than 900 pt:
   - The header folds to one row: title, Draw the story, Case tools, "Case details", Refresh.
   - "Case details" opens the rest.
   - The first-use card waits until there is room.
   - The Story layout's explanation is one line.
2. **The map opened at outline zoom**, showing shapes and "×17" bundles with no titles. It now opens no smaller than the
   zoom where cards show their titles and lines are drawn one by one (scale 0.45), centred across the top. Fit all still
   shows everything.
3. **Notes stacked over the cards.** Two or more notes about the view now fold into one line, "N notes about this view".
4. **Replay of a case with nothing dated** played one step, "Items with no date — 19", and Next did nothing. Now Replay
   is unavailable in that case and says why. The walk runs Auto-fill first, which puts the documents' dates and money into
   the case.
5. **A template's unwritten issue** was drawn as a real question ("A1 — [Person] [did what] between [date…"). It is now
   drawn as "A1 — not written yet", and its card says to write it under Plan.
6. **One name read twice** (once as a person, once as an organisation) drew two "Asha Rao" cards. It is now one card,
   counted once.
7. **Narrow lanes' titles printed over each other.** Each title is now kept inside its own lane.
8. **The link handle accepted presses only within 12 pt of its centre.** It now accepts them within 16 pt.

## Not fixed, recorded

- **The hover card can be taller than the map.** In this window it runs over the footer (`ms04`). It is placed so it does
  not leave the bottom of the map, but nothing limits its height.
- **Drag-to-link through synthetic events is unreliable.** Over the runs of this walk it passed 2 of 9 times, and in the
  failing runs no drag event reached the map at all. The route now waits for the map to settle. The model path is covered
  by `CaseMapUndoTests`.
- **Some "found in documents" names are not names:** "Bank transfer" and "Bill". They come from the rules' name reading in
  the document text, not from the map.
- **The case's own header above the map** ("Add documents…", Auto-fill and the documents-added note) is outside the map
  workspace and is not folded.
