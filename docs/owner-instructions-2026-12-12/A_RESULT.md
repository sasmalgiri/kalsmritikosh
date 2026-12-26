# Form Standards Gap Audit §A: correctness defects (result)

Owner instructions of 12 December 2026, `Kalsmritikosh_Form_Standards_Gap_Audit_2026-12-12.md`, section A. Base: `db6215b4` on `investigations-next`.

Method: for each finding, the audit's regression test was written first against the code as it stood and run (`FormStandardsAReproTests`, 6 tests). All six failed, so every finding reproduced. Each finding was then fixed, and the test was extended to the final behaviour and now passes (`KalsmritikoshTests/FormStandardsATests.swift`).

| # | Finding | Reproduced on db6215b4 | Commit |
|---|---|---|---|
| A1 | P0: a changed issue can look like a retry | Yes. The B/Letter issue returned `reused`, wrote no file and made no record. | `8d643209` |
| A2 | P0: schedule banner and totals disagree | Yes. A verified 100 plus an unpaired 25 gave `totals["USD"] == 125` under "totals exclude them". | `f9c173f4` (with A3) |
| A3 | P0: reversals can remove unequal movements | Yes. 100 − 30 gave a nil total, and a self-reference and a EUR reversal of a USD payment were both accepted. | `f9c173f4` (with A2) |
| A4 | P0: every value and total printed at two decimals | Yes. KWD 1.001 + 2.002 printed as "KWD: 3.00". | `5834b69b` |
| A5 | P0: a render failure could produce a document holding only issuance information | Yes. An empty render (what the screen's `?? ""` produced) was issued without any error. | `e3b09d1f` |
| A6 | P1: source references not round-tripped | Yes. A source restricted after the preview did not stop the issue, because no citations were passed. | `06e17b23` |

A2 and A3 share one commit. One classification of the schedule's lines (`statuses`) drives both the totals (A2) and reversal netting (A3), so the two cannot be separated without a commit that is wrong in between.

## A1: Reissue identity

- **Fix.** `PersonaWorkStore.issue` now takes `requestID`, which the screen creates for each deliberate issue. It only reuses an ID to retry an unfinished attempt of the same output and format. The lookup key is the request ID plus `CaseOutputService.issueConfiguration`, a digest of the following:
  - content, template and template version
  - audience and named recipient
  - language, paper and the reason for any deviation
  - the case's context revision, country and pinned pack
  - the original of a translation
  - format
  - the cited source set
  - the redactions in force (the protected-identity register, read fail-closed)

  If any of these differ, the request is a new issue with its own file, manifest and record.
- **Retries.** A retry that finds its earlier issue rechecks eligibility (`recheckIssueEligibility`: export role, case present, sources still cleared). A refusal is recorded and the earlier receipt is left untouched.
- **New action: Save a verified copy again….** In `CaseOutputService.saveVerifiedCopy`, the person picks the issued file and its bytes are checked against the receipt. Eligibility is rechecked, then the bytes are written, read back and recorded with `manifest.copyOf`. A copy is never treated as a new issue and is not counted as a case-report version.
- **Tests.** `FormStandardsATests.a1`:
  - A on A4, then B on Letter: two files and two manifests.
  - The identical request retried under the same ID: one logical issue and no new file.
  - The same ID with a changed paper: a new issue.
  - After the source is restricted, both the retry and the copy are refused, and B's receipt still verifies.
  - A wrong file is refused for copying.
  - A copy is byte-identical and recorded as a copy.

  `PersonaSliceTests.retryIsIdempotent` now retries under one request ID.

## A2: Schedule banner versus totals

- **Fix.** `ForensicScheduleRecord.statuses` puts every line in one of four classes, each with a reason:
  - **included**
  - **reversedOut**: a movement and its full reversal
  - **unresolved**: unpaired, or a reversal that does not reconcile
  - **excluded**: unreadable, unstated or ambiguous currency

  Everything is read from this one classification:
  - `totals` adds the included lines only.
  - `unresolvedTotals` is a separate subtotal.
  - the banner
  - the new "In selected total" column (Yes/No with the reason)
  - the "Unresolved subtotal (not in the selected totals)" section
  - a per-currency "Reconciliation" line, e.g. "USD: selected 100.00 + unresolved 25.00 = 125.00"

  This holds in the Markdown, PDF and Word schedule and in the editor.
- **Tests.** `FormStandardsATests.a2`.

## A3: Reversals

- **Fix.** `reversalProblems` checks the lines in schedule order. A reversal is accepted only if all of the following hold:
  - it is not a self-reference
  - its original is present and is distinct from it
  - both lines are readable in a stated currency
  - the original is not itself a reversal, and the reversal has not itself been reversed
  - the reversal is not also paired
  - its sign is opposite to the original's
  - it is no larger than what earlier valid reversals left outstanding
  - it is in the same currency as the original, unless an explicit `crossCurrencyTreatment` is recorded (in that case it cancels nothing and each line stays in its own currency)

  In addition:
  - A line that already reverses one movement cannot reverse a second.
  - A partial reversal counts against its original, and the outstanding amount is printed.
  - A stored reversal that does not reconcile (from an older record) is flagged, and its original stays counted.
  - An accepted resolution invalidates the approval (returned for revision) and clears `reviewedTotals`. A refused resolution changes nothing.
  - The editor has a field for the currency treatment.
- **Tests.** `FormStandardsATests.a3` covers 100 − 30 = 70, self-reference, USD versus EUR with and without a treatment, same direction, a second use, pairing a reversal, an over-reversal and a full reversal.

## A4: Currency precision

- **Fix.** `ForensicScheduleRecord.format(_:currency:locale:)` takes the minimum number of decimals from `FAMoney.minorUnits` (the shared money reader's ISO 4217 table). It shows more digits only when the interpreted value has them, so nothing is ever rounded. Grouping and the decimal mark follow the locale. It is used for line values, totals, the unresolved subtotal and reconciliation, in the issued schedule (which the PDF and Word drawings are made from) and in the editor. The schedule states its rounding policy. The amount as written and the exact `Decimal` are unchanged.
- **Tests.** `FormStandardsATests.a4` checks KWD 3.003, JPY 1,500, INR 1,234,567.50 and USD 0.125, each read back from the issued Markdown, PDF and Word files, plus locale checks for de_DE and en_IN.

## A5: Final render failure

- **Fix.** `prepareIssuedDocument` and `PersonaWorkStore.issue` now take a throwing render. The body is rendered first and validated before the issuance block is appended or anything is drawn or written:
  - A render that throws is refused with `CaseOutputError.renderFailed(reason)`.
  - A body that is empty or whitespace is refused with `CaseOutputError.emptyBusinessContent`.

  Either refusal is recorded with its reason; no file is written and no receipt is made. The screen passes `{ try render(w) }` and shows the error. The draft, which is saved before the issue, is kept.
- **Tests.** `FormStandardsATests.a5`:
  - A preview passes, then the final render throws: refused with the reason.
  - A whitespace-only render: refused.
  - No file and no written output; two refusals recorded.
  - The draft is unchanged.
  - Once the content renders, the issue succeeds.
  - The screen source contains no `?? ""` fallback.

## A6: Source-reference round trip

- **Fix.** `PersonaCaseWork.sourceReferences` (`CaseOutputSourceReference`, either version + locator or manual) is declared by `ForensicScheduleRecord`, one reference per line.
  - The issue cites every linked reference, so prepare, write, retry and verified copy all recheck those sources.
  - The manifest records `sourceLocators` (version → locators) and `manualReferences`.
  - `ProcedureOutputService` composes its text together with the references it prints. In the four pack templates every printed source is a reference the person recorded, so they are recorded as manual.
  - Older manifests decode unchanged (the new fields are optional and omitted when nil), and earlier receipts verify.
- **Tests.** `FormStandardsATests.a6`:
  - The manifest holds the versions, locators and the manual reference.
  - A source restricted after the preview refuses the issue, with its reason and no file.
  - Once the line is unlinked, the schedule is reissued.
  - The first receipt still verifies.

  `ProcedureOutputTests.indiaOutputs` checks that the dates schedule records "Order sheet p.1" as manual.

## Verification

- **Touching suites, all passed:**
  - FormStandardsATests 6
  - PersonaSliceTests 9
  - PersonaSliceScreenTests 11
  - CS5FollowUpTests 4
  - CaseIssuanceTests 4
  - CaseOutputServiceTests 4
  - ProcedureOutputTests 2
  - ProcedurePilotTests 12
  - SmartMapS11Tests 18
  - EaseFixesBTests 10
  - LovableReportTests 8
  - CaseHistoryTests 6
  - JobCompletionTests 4
  - ForensicEngagementTests 10
  - LanguageScreensRenderTests 3
  - LocalizationCatalogueTests 5
  - LocalizationConceptTests 6
  - PersonaJobsModelTests 5
- **Localisation.** 35 new CaseContext strings, translated into the ten languages as machine drafts marked `needs_review`. Two keys that are no longer used were removed (`slice.fa.openExceptions`, `slice.ui.reused`). `l10n.py check` reports 0 problems, and `ci/guards/localization-catalogues.sh` passes.
- **Guards.** `ci/guards/run-all.sh` is clean. The model-name grep over Experts/Brain/Knowledge/Retrieval/Ingestion stays at 25. No schema change, and no change to conformance sources, so kalverify is unchanged.

## Not done / for the owner

1. **Privilege review references (A6).** Items carry a document version, but a privilege log describes withheld documents by design. Treating them as cited content would refuse every log whose documents are labelled privileged. Should they be recorded as locators that are not rechecked, or cited? This needs a ruling. The other seven slices hold typed references only, and do not yet declare them as manual references.
2. **Case-file report route (A5).** `prepareReportDocument` still inserts the issuance block into whatever the snapshot renderer returns. That renderer cannot throw and always produces the report body, but the same empty-body guard is not yet applied there.
3. **Verified copy of a conclusion output (A1).** A verified copy of a case-file report goes through the release-time revision check, so it is refused once the case has changed since the issue. Persona and pack outputs, which do not present conclusions, are not affected.
4. **Screen behaviour.** The new controls (the "In selected total" column, the unresolved subtotal, the currency-treatment field and "Save a verified copy again…") are covered by unit and source tests only. No GUI walk was run.
