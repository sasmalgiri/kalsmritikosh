# CS5b — the nine persona slices on screen (off-screen pictures, 2026-12-11)

## What these pictures are

- **How they were made.** `KalsmritikoshTests/PersonaSliceScreenTests` drew them off-screen in Xcode's test host on branch `investigations-next` (Debug build). The method is the one CaseWorkflowRenderTests uses:
  - the app's own `AppState` boots on a temporary ledger;
  - a case is made by `PersonaWalkCaseTests.makeCase(<profession>)`;
  - a realistic record is saved in it through `PersonaWorkStore`;
  - the real `PersonaSliceSheet` (or, for the investigator, `CaseProcedurePanel`) is laid out in a borderless window that is never shown, then composited on white.
- **Export.** The pictures were exported from the result bundle with `xcrun xcresulttool export attachments`.
- **The acting person.** The pictures act as "Ada", the case's lead, through the sheet's `actorName`, so no name from this Mac appears in the slice sheets.
  - The procedure panel's picture was withdrawn: its "Responsible person" field showed this Mac's account name (the default from Settings). The panel now takes a starting name and its test acts as "Ada".
  - **Re-made 2026-12-11 (CS6):** `slice-investigator-procedure-panel.png` was drawn again by `PersonaSliceScreenTests/investigator()` (result bundle exported with `xcrun xcresulttool export attachments`). It shows "Ada" as the responsible person; the agent looked at it and found no name from this Mac.
- **Who has looked at them.** The agent looked at every picture. Two rounds of layout fixes followed (listed below).

## What they are not

- No person has walked these screens.
- They have not been checked with VoiceOver, at larger text sizes or in another language.
- No practitioner has reviewed them.
- They are not a signed build.
- "Render-tested" means the layout was drawn and inspected. It does not mean "UI verified".

## The pictures

| File | Screen | Fixture |
|---|---|---|
| `slice-lawyer.png` | Privilege review | India pilot scheme (from the case's country). Three documents, one classified. The current email's excerpt sits beside the classification, the reason, "Flag for further review", each attachment's own classification and reason, the withheld recipient and "Save and next". |
| `slice-hr.png` | Workplace process | Two allegations: one substantiated with reasons; one not yet put to the respondent, which cannot be decided and says so. The report recipient and the hearing decision (by the Plant Director, recorded by Ben, with the delegation letter as evidence of authority) are separate events. Local terms: one bound, one kept as a local term. |
| `slice-forensic.png` | Tracing schedule | ₹12,34,567.50, a reversal of it, EUR 1.234,56 expecting a pairing, an unstated 5,000.00 and a bare $900. Exception rows offer "Open source", "Pair with…", "Reversal of…" and the stated currency. A "Paired or reversed" column is shown. Totals are per currency: EUR 1,234.56, with INR netted out. |
| `slice-siu.png` | SIU referral file | Labelled referral fields (handler, external report, date, scope, response). Three kinds of search, listed apart. An unexplained prior claim shown as "an indicator for review, not a finding". The SIU investigation is open, and the claim's status ("Open — reserve held") is shown apart from it. |
| `slice-journalist.png` | Story fact-check | The reply is quoted word for word. The paragraph it affects is shown with each claim's own state; the claim the reply answers is marked. Then the story's paragraphs and the sources with how print may name them. |
| `slice-researcher.png` | Archival sources | Repository, shelf mark and folio as labelled fields. The transcription sits beside the interpretation. An uncertain reading with alternatives, and the citation. The missing folio is listed under "Still open". |
| `slice-genealogist.png` | Research question and proof | The research log includes a "found nothing" search with its scope. Events are kept as transcribed, with jurisdiction and reading. Outstanding searches are raised from a candidate, an event and a source. An unresolved parentage conflict is shown. The refusal decision is recorded (decided by Ada, recorded by Ada). |
| `slice-individual.png` | My file | Organisation and what was asked for. What was sent. Their reference SR-88231 and the promised reply date, which puts the file in "Waiting for their reply". Their status is shown apart from what actually happened. Only the ticked papers go into the packet. |
| `slice-investigator-procedure-panel.png` | The case's procedure | England and Wales pilot pack. One line of enquiry opened from a contradiction ("Which invoice date is right: 3 or 13 March?"), responsible Ada; two actions — one returned partly ("Still missing from the request: January 2026, February 2026", waiting for review), one raised; the decision log; "Documents of this procedure" with Issue…. Re-made in CS6 as "Ada" (the first picture was withdrawn because it showed this Mac's account name). |

## Layout problems found in the pictures and fixed

1. **Filled fields lost their labels.**
   - **Problem:** in the SIU referral, the archival source, "My file" and the research question, a filled field showed only its value.
   - **Fix:** these fields now have a visible label beside them (`SliceField`).
2. **HR showed an outcome for an allegation not yet put.**
   - **Problem:** an allegation not yet put to the respondent offered an outcome picker that read "Substantiated".
   - **Fix:** it now says that it must be put first.
3. **HR: the recorder field had no label.**
   - **Problem:** the field for who recorded an event was unlabelled.
   - **Fix:** it is now labelled "Recorded by".
4. **The decision field had no label.**
   - **Problem:** the "Decided by" field had no label.
   - **Fix:** it is now labelled.
5. **Forensic: reversals were invisible.**
   - **Problem:** a reversal and its original were dropped from the totals with no sign on the rows.
   - **Fix:** a "Paired or reversed" column now names the other line.
6. **Forensic: placeholder cut off.**
   - **Problem:** the stated-currency field's placeholder was cut.
   - **Fix:** the field is wider.
7. **Journalist: affected paragraphs were too far down.**
   - **Problem:** the form for recording a new reply sat between the reply and the paragraphs it affects.
   - **Fix:** the form is now folded below them, and the claim the reply answers is marked.

## Known and left as is

- **Tall pictures, blank lower half.** The pictures are drawn tall (up to 1,800 points), so their lower part is empty. The sheet itself scrolls.
- **Procedure panel default name.** In the app the "Responsible person" default still comes from Settings (the person's own name, as intended); pictures and tests pass a starting name.
- **"Decision" picker width.** The "Decision" picker keeps a fixed maximum width.
