# Map story P1–P3: evidence (2026-12-09/10)

Spec: `docs/MAP_STORY_DESIGN_2026-12-09.md` (P1 lines the records prove, P2 people from the documents, P3 hover).

## How these pictures were made

They are **off-screen renders** of the real `CaseMapCanvas`. The app's own state is booted on a temporary ledger, the
cases are read through the live map service, and the picture is drawn in a borderless window that is never shown.
The pictures were taken from the test results (`CaseMapStoryRenderTests` and `PersonaWalkCaseTests`, run of
2026-12-10 00:45). Each is 860 px wide and composited on white.

They are **not** on-screen screenshots. The short on-screen look on the Debug build (`--ui-test --acceptance-case`,
throwaway ledger) was tried at 00:33 and again at 00:40. Both times the app never opened a window within 90 s. Each
copy was quit by its path. The likely cause is a system prompt the app was waiting for while the Mac was unattended:
a CoreAuthentication agent was running, but no prompt was answered. This was not investigated further. The on-screen
walk of hover, Space and the emoji setting is still to do (`/tmp/map-gui.sh` holds the steps).

| File | What it shows |
|---|---|
| `map-story-p1-walked-matter.png` | The walked matter (lawyer): the question, A1 (the template placeholder) and five template tasks, with no documents. It now draws **6 lines**: question → A1 and question → each task. They are faint dotted "belongs to this matter" lines, the case's structure. Cards carry their kind's colour, shape and symbol. The question is the title card. Tasks have the blue status bar. |
| `map-story-p1-lawyer.png` | The persona walk's matter (lawyer), with an approval and people read from the documents. It shows the purple approval line with its ✓ to the second payment, and teal capsules for Vikram Rao and Asha Rao. Between them are the "manages" line (from the document) and the cyan dotted "emailed · 1" line. A dotted "same name only" pairing runs from the approver to Vikram Rao; it is never an approval of him. The heavy mint money lines run between the account and the payments. "Dalvoria Traders" appears as a faded dashed "Found in documents" card, with the count line top-left. |
| `map-story-p1-investigator.png` | The same case under the investigator. It has the same lines; the words are the investigator's ("this case"). |
| `map-story-p3-hover.png` | The hover card for the approval: kind, summary, state, review, date as written, the source with its document and words, who recorded it and when, and its line counts. Everything not connected to the approval is dimmed to 35 %. |
| `case-investigator-map-persona-walk.png` | The whole case screen of the persona walk (`PersonaWalkCaseTests`, investigator), with the new map inside it. |

Line counts from the render run, for the lawyer's and the investigator's case alike:

- 18 items and 17 lines in total.
- By kind: approved 1, communicated 1, derivedFrom 4, involvedIn 1, mentions 3, moneyFrom 2, moneyTo 1, partOfCase 2,
  possibleSamePerson 1, relatedAs 1.
- The Overview collapses Events, Evidence and Unlinked material by default, so their lines are drawn only when those
  groups are opened.

## Limits seen in the pictures (left for P6, the story layout)

- The layout is still the old ring-and-band layout (`CaseMapLayout`). The money cards sit side by side, so the amount
  labels on money lines have no room. A label that would cover a card waits for hover or selection; the line's width
  still shows the amount. P6's money-flow column layout gives these labels their room.
- At the Overview's fitted zoom, card titles are cut short. The hover card, the list and VoiceOver carry the full words.
