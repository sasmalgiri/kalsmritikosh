# Map story P6–P7: evidence (2026-12-10)

Spec: `docs/MAP_STORY_DESIGN_2026-12-09.md` P6 (story layouts and the timeline spine) and P7 (animation and "Replay the
story"), plus the owner's decisions of 2026-12-09: the Story opens first, each profession gets its own layout, Apple symbols
are the default, and a money line's thickness shows the amount.

## How these pictures were made

They are **off-screen renders** of the real `CaseMapCanvas`, made by `CaseMapStoryRenderTests` (`storyPerProfession`,
`replayMidpoint`). The test boots the app's state on a temporary ledger, builds the persona walk's case
(`PersonaWalkCaseTests.makeCase`) with people read from the documents and an approval, and reads it through the live map
service in the view the case opens on (the Story). Each picture is 860 × 700 px on white. They are not on-screen
screenshots.

**Regenerated 2026-12-10, about 03:20**, on merge commit af928df0, after the last layout changes. Source:
`xcodebuild test-without-building … -only-testing:KalsmritikoshTests/CaseMapStoryRenderTests -resultBundlePath …`, then
`xcresulttool export attachments`. All 5 tests passed. Each `.txt` beside a picture holds that run's counts.

The layout changes are now visible in the pictures:

- Documents and work share the right-hand column.
- Story cards are two lines high.
- The question card sits clear of the notes at the top.
- All three money amounts are written on their lines. The lawyer's layout has no money lane, so its count is 0 of 3.
- "No date to place" sits under the Timeline.
- The Replay bar has room below the map.

**Still weak (recorded, not fixed):** in the genealogist's Timeline, the seven items not tied to a person share one lane.
Their money lines cross that lane to the account in the "No date to place" tray, so the lower half reads busy. The family
tree is P8; this lane's arrangement is noted for it.

| File | What it shows |
|---|---|
| `map-story-p6-investigator.png` | The investigator's **Story**. The question is on top with A1 beneath it. Below sit the lanes "People and organisations", "Money — who paid, the payment, who received it (left to right)", "Documents and evidence" and "Work". Then "Events, in date order", above the **Timeline** spine with dated marks, a "≈ 9 months" break and the date ticks. Money reads left to right: receipt → account → payments. The approval sits above the payment it approves, and one amount is written on two short lines ("INR 10,000.00 / 12 Mar 2026"). |
| `map-story-p6-lawyer.png` | The lawyer's **Issues and proof**: the question, then A1 with dashed slots ("Nothing recorded in support yet" / "Nothing recorded against it yet"; this matter has no evidence rows yet), then "Not tied to an issue yet", then the timeline. |
| `map-story-p6-forensicAccountant.png` | The forensic accountant's **Money trail**: receipt → INR 2,000 → account → INR 10,000 payments, with the approval above the second payment and the amounts on the lines. "Also in this case" is on the right, and the timeline is below. |
| `map-story-p6-genealogist.png` | The genealogist's **Timeline** (one lane per person; the family tree is P8). Lanes are Asha Rao, Vikram Rao (with the approval event on his lane), Dalvoria Traders (found in documents, faded) and "Not tied to a person". The timeline spine has the "≈ 9 months" break, and "No date to place" is underneath. The cards are readable; the lower half is busy (see above). |
| `map-story-p7-replay-midpoint.png` | **Replay the story**, step 4 of 7 (19 Mar 2026), with Reduce Motion on, so it is a step-through. Only the stage (question, issues, people, the account) and items dated on or before 19 Mar are drawn. The step's receipt is lit, and the blue playhead stands on its date. The bar shows Previous, Next, the scrubber and the caption "Step 4 of 7 — 19 Mar 2026 — Money: INR 2,000.00 — Receipt (money in)". The view did not move. |

Counts from this run (the test's attachments, the `.txt` files):

- investigator: layout Story; 18 items. Lanes: People and organisations (3), Money (5), Documents and evidence (4), Work (1), Events, in date order (3). Money amounts with room: 3 of 3. 8 timeline marks.
- forensicAccountant: layout Money trail; 18 items. Lanes: Money trail (5), Also in this case (12). Money amounts with room: 3 of 3.
- lawyer: layout Issues and proof; 18 items. Lanes: Supports (left) and challenges (right) (1), Not tied to an issue yet (16).
- genealogist: layout Timeline; 18 items. Lanes: Asha Rao (1), Vikram Rao (2), Dalvoria Traders (1), Not tied to a person (7), No date to place (6).
