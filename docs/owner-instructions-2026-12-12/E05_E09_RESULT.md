# Gap review §2 (E05–E09) and §3 (the four lines) — result

Owner instructions of 12 December 2026: `Kalsmritikosh_Investigations_Made_Easy_Gap_Review_2026-12-12.md` §2 and §3. Base: `d4a1888c` on `investigations-next`. Nothing pushed.

Method: for each item a "Pass" test was written first, at model, navigation or source level, and run against the code as it stood. None of the six test files compiled against `d4a1888c`: the types and fields they need did not exist. That is how each gap reproduced. For example, a next step carried no record, only a tab, so it could not select one request among 25. Each item was then built on the existing screens and its test passes.

| # | Item | Reproduced on d4a1888c | Commit | Tests |
|---|---|---|---|---|
| E05 | Next action opens the precise record | Yes. A step held only `place` (a tab). There was one step per overdue request. Below 900 pt the action was folded under "Case details". | `66598b68` | `GapReviewE05Tests` 5 |
| E06 | Repair a failed import where it is shown | Yes. The receipt and the overview listed names and reasons only. The repair was "Sources ▸ Needs attention". | `e3188852` | `GapReviewE06Tests` 6 |
| E07 | The assignment drives setup | Yes. Examples, reference fields, template, intake and saved references read the usual profile (`WorkProfile.persona(AppDefaults.store)`). The case list promised "the plan and tasks are set up for you". | `38c3d128` | `GapReviewE07Tests` 4 |
| E08 | Evidence-language status | Yes. No per-source language, no confirmation, no limitation beside "nothing found". | `d5b477e5` | `GapReviewE08Tests` 6 |
| E09 | Uncertain identities | Yes. No list tied names, dates, amounts or negations to the entries that rely on them. No recorded review. | `83125d7b` | `GapReviewE09Tests` 4 |
| §3 | The four lines | Yes. Not shown anywhere. | `329f4e7b` | `GapReviewDailyViewTests` 4 |

## E05: Next action opens the precise record

- **The step carries its record** (`CaseNextStep.target`). Possible records:
  - a request and its first missing item
  - several overdue requests as one list
  - the contradiction list
  - the overdue tasks
  - an interview, an allegation, or a hold
- **Short action with a reason.** Each step also carries a short action (`headline`, for example "Review the missing Bank statement — March 2026"), with the step's text underneath as the reason.
- **One activation** (`CaseNextNavigator.open`):
  - opens the tab and selects that row
  - highlights the missing item
  - chooses it in "For item"
  - focuses the "Received document" picker
- **Several overdue requests** are now one step, "Review the overdue requests (n)". It opens the Evidence tab with only those requests:
  - ordered earliest due date first
  - on the same date, the request with more items missing first
  - the reason for the order is shown, with "Show all requests"
- **Resolved elsewhere** (`openChecked`):
  - After opening, the case is read again.
  - If the step is gone, for example because another window recorded the request fulfilled, the bar says it was dealt with elsewhere.
  - The next unresolved item is offered.
- **Back.** "Back to where you were" (⌃⌘B) returns to the earlier tab. From the map, it returns to the map with its viewport, view and selection untouched. "Next unresolved: …" is offered beside it.
- **Every size.** One compact action, `CaseCompactNextAction` (⌃⌘N), with a VoiceOver label and hint, appears in:
  - the folded header below 900 pt
  - the full header
- **Tests.**
  - 25 requests with near-identical titles: the right request and the right missing item are selected
  - overdue ordering
  - resolved elsewhere
  - map position and Back
  - the compact action in the folded header (source)

## E06: Repair a failed import where it is shown

- **Classification.** `ImportRepair` classifies each file not read from its recorded reason (the coverage and reader vocabulary) and offers only matching remedies:

  | Reason | Remedies offered |
  |---|---|
  | Unreadable (OCR failed, damaged, no text) | Retry reading · Choose a clearer copy · Record limitation |
  | Partly read (some pages) | Request the missing page · Retry · Copy · Limitation |
  | Password / unsupported / too large | Copy · Limitation |
  | Waiting / no reading record | Retry · Copy · Limitation |
  | Skipped for safety | Limitation |

- **Where the remedies appear.**
  - in the "Which files, and why…" list after Add documents
  - in the overview's "What the app could read"
- **What each remedy does.**
  - **Retry reading** runs the reader again on the same original (`ensureUpgrade` + `reprocess`). It runs only on a version in the case now. An excluded document is never offered it, and is refused if asked (`mayRetry`).
  - **Choose a clearer copy** adds another file. The original stays as received.
  - **Request the missing page** creates an evidence request and opens it. The app sends nothing.
  - **Record limitation** writes "reading limitation recorded" to the case log.
- **A decision is not a failure.** A duplicate or an earlier decision is said to be a decision ("not read again unless you choose to").
- **After a repair:**
  - the case is read again
  - the counts are shown before and after
  - the questions asked in the case while the document could not be read are listed with "Ask again" (E01's case hand-off)
  - other unread documents are unchanged
- **Beside unread documents:** "“Nothing found” means no match in the readable material — not that it did not happen."
- **Coverage entries.** Receipt lines and coverage entries now carry their source version. Coverage entries compare as before.

## E07: The assignment drives setup

- **One draft.** `NewCaseDraft` is one draft case context for the whole New case sheet. The profession chosen for this case decides:
  - the examples (now catalogue strings)
  - the reference fields
  - the template suggestion (`defaultSubject`)
  - whether the intake is shown
  - the section title and the case word
  - the saved references
- **Lawyer profile, new case switched to Insurance SIU:**
  - claim and policy fields
  - the insurance template
  - the claim's examples
- **Changing profession.** A change that would leave entered values unused names them ("Client reference: CL-77") and asks "Change, and keep these values" or "Change, and drop these values". Kept values are filed under their own labels.
- **Templates.** A template the person chose stays when the profession changes.
- **Preview.** "What will be created" lists the title, the context line (profession · assignment · country · procedure), the references, and the template's tasks. With no template it says "the case starts with no tasks, no plan and no starter wording".
- **Empty case list.** The prompt no longer promises a setup.
- **Existing cases** change only through their own Change… sheet. New case never writes the usual profile.

## E08: Evidence-language status

The facts follow `docs/localization/LANGUAGE_SUPPORT.md`, with a new §8 and an amended §3.

- **Evidence ▸ Languages** has four separate lines: menus, evidence (languages of the case's sources), reports and procedure.
- **Each source then has a short status:**
  - its language: detected over a sample of its stored text (start and middle), or **confirmed by you**, which wins
  - exact search: word forms (English), whole words only, or "a word inside a longer Japanese or Chinese run may not be found"
  - meaning search: English only
  - names, dates and amounts: English rules
  - the scan languages, or the transcription language
  - why it is not searchable, when it was not read
- **"Confirm language"** keeps the language per source version, as identifiers and a code only. The source text is never changed.
- **Scans.**
  - "Retry reading" reads the original again.
  - `VisionOCR` now reads its language list at each recognition, so a confirmed language that Vision has (for example Hindi) is among the scan languages.
- **Under "nothing found",** case search lists the sources it reaches less well, and why.
- **Changing the menus' language** changes no status, confirmation, case context or procedure (tested across en, hi and ja, and after `InterfaceLanguage.choose(.fr)`).

## E09: Uncertain identities

- **People tab ▸ "Names, dates and amounts to check"** lists two kinds of item:
  - the names, dates, amounts and negations from recording lines transcribed below 60 % confidence, where an entry of the case relies on them: its text holds the reading, or for a negation it shares a 4-word run
  - pairs of case people whose names are spelled alike or share a surname
- **Opening an item.** Each opens the recording at its time, in the citation viewer.
- **Reviews:**
  - Correct…
  - Keep as read
  - Same person
  - Separate people
  - Leave unresolved
- **The record.** Each review is written to the case log ("reading reviewed") with the original, the correction, the reviewer, the time and the affected entries. It is read back from the log.
- **Identity.** A similar spelling or a shared surname never makes two people one. Only a reviewer's "Same person" does, and "unresolved" stays on the list.
- **A correction** updates only the chronology and note entries that hold the original reading, as whole words:
  - the corrected entry is added and the earlier one retracted, so it stays in the history
  - "Joan Mills" is untouched by a correction of "Jon Mils"

## §3: The four lines

`CaseDailyView` reads the four lines from what the case holds:

| Line | Taken from |
|---|---|
| **What am I trying to establish?** | the question |
| **What can I show?** | entries citing a document; Open goes to the latest one in the chronology |
| **What could change the answer?** | items still missing; recent arrivals, named against their request with the findings they may change (`EvidenceRequestRevisit`); contradictions waiting; documents not read |
| **What should I do next?** | the next step, which opens its record (E05) |

- **Where they appear:**
  - at the top of the overview
  - at the top of the map's Brief and "Since you were here"
- **New arrivals.** A recently arrived item is marked **New** in its request.
- **Nothing automatic.** Nothing sends a request, fulfils it or decides a finding. The test checks the view's source for that.

## Verification

- **New suites, all passed:**

  | Suite | Tests |
  |---|---|
  | GapReviewE05Tests | 5 |
  | GapReviewE06Tests | 6 |
  | GapReviewE07Tests | 4 |
  | GapReviewE08Tests | 6 |
  | GapReviewE09Tests | 4 |
  | GapReviewDailyViewTests | 4 |

- **Touching suites, all passed:**

  | Run | Tests |
  |---|---|
  | E05: case workspace, next steps, request follow-through, E02/E03, GUI walk 12-09 | 31 |
  | E05: Lovable, map accessibility | 48 |
  | E05: 30 suites (map, workspace renders and chrome, GUI-walk layout, localization, persona walks, navigation …) | 178 of 181, then the 3 re-run alone: 38 of 38 |
  | E06: Package B, base-case journeys, workspace chrome and renders, export language, intake contract, coverage manifest … | 49 of 50 |
  | E07: case context, Ease fixes B, language renders, persona walks, procedure packs and pilots, Smart Map S12, WorkProfile, auto-fill … | 135 |
  | E08: Lovable (OCR languages), OCR orientation, content cache, speech, interface language, locale independence, reprocessing, persona walks, Smart Map S10 | 105, 1 skipped (on-device measurement) |
  | E09 and §3: localization concept and catalogue, Lovable, persona walks, found-name review, case file, Deep dive 5, request follow-through, E01 | 84 + 9 + 94 + 52 |

  Notes on the failures:
  - The one E06 failure, `BaseCaseJourneyTests.baseCaseJourney`, is the scan-OCR known issue. Run alone it is the recorded "expected failure", and it is unrelated.
  - The 3 E05 tests that did not pass in the 30-suite run were a 5-minute timeout under load in the parallel run (`NavigationMergeTests.caseQuestionStaysInTheCase`) and the 2 persona walks it cut short.
  - `PersonaJobCoverageMeasuredTests.measured` was not run. It fails in the sandbox regardless.
- **Guards.** `bash ci/guards/run-all.sh` is clean. One I-1 hit (selectable text next to an accessibility label in the four lines) was fixed before commit. The model-name grep stays at 25.
- **Localisation.**
  - 132 new CaseContext strings (next.\*, repair.\*, new.\*, cases.empty.start, lang.\*, uncertain.\*, daily.\*), translated into the ten languages as machine drafts marked `needs_review`.
  - `l10n.py sources / merge / check` reports 0 problems.
  - The Xcode stale-key churn in `Localizable.xcstrings` was not committed.
- **Other.**
  - No schema change.
  - No conformance source changed, so `verifier/kalverify.swift` is unchanged.

## Not done / for the owner

1. **No GUI walk.** These are covered by model, source and render tests only, not by a live keyboard or VoiceOver walk at 900 × 720 and 1,100 × 720:
   - the compact action
   - the next-action bar
   - the remedies
   - the language section
   - the review list
   - the four lines
2. **E07.** "Show a relevant professional next check from the live case" is not built. Next steps remain the shared rules with the persona wording layer.
3. **E08.** The status states the tools' limits. Whether each expected passage is actually found in a real Hindi scan, a mixed English/Japanese/Chinese text or a recording is **not measured**. Note also:
   - Speech still transcribes in the Mac's language, one per recording. A confirmed language does not change it; the status says so.
   - Language detection uses a sample of the stored text, not every page.
4. **E09 — sources.** Only recordings feed the low-confidence list, because the ledger keeps the transcriber's confidence per line. OCR line confidence is not stored, so scans contribute only through similar names.
5. **E09 — other limits.**
   - Name, date and amount spotting in a line uses English patterns.
   - Allegation texts are listed as affected but are not rewritten; only chronology and note entries are.
   - The §1 pass mentions real, consented recordings; none were used.
6. **§3.** "Compare the previous and current positions" is shown as the arrival line plus the existing revisit notices. A side-by-side of the two positions is not built.
