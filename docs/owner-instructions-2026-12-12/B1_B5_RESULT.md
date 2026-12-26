# Form Standards Gap Audit §B, items 1–5 (result)

These are the owner instructions of 12 December 2026, from `Kalsmritikosh_Form_Standards_Gap_Audit_2026-12-12.md`, §B items 1 to 5. The base is `9338120c` on `investigations-next`.

**Method.** For each persona, the audit's Test was written first as a regression test against the code as it stood, and run:
- `FormStandardsBTests`: `b1`, `b2`, `b3`, `b4`, `b5`.
- All five failed on `9338120c`, so every gap reproduced.

Each gap was then built on the existing studio or slice, with no parallel system. The test was extended to the audit's full Test and now passes. There is one commit per persona.

| # | Persona | Reproduced on 9338120c | Commit |
|---|---|---|---|
| B1 | Investigator | Yes. The PDF had no action reference, instructions, return narrative, review history or exhibits. | `38e261ad` |
| B2 | Lawyer | Yes. The migrated log dropped the date, type, author and CC. | `b003f8cf` |
| B3 | HR / Compliance | Yes. The process events were printed without their dates. | `b2c28c9f` |
| B4 | Forensic accountant | Yes. There was no row ID and no reversal reference. | `773dfd04` |
| B5 | Insurance SIU | Yes. Nothing said the official submission was pending. | `5c532a2a` |

**Prescribed forms.** Each form below was built only from the source text that could actually be read. Each is labelled "worksheet based on … — not reviewed by a practitioner; check the current official form before filing". Each carries the source and the date it was read, and stays a draft until execution or filing is recorded with evidence.

| Instrument | Source tried (2026-12-13) | What was built |
|---|---|---|
| India, Bharatiya Sakshya Adhiniyam 2023, s.63 Schedule certificate | Could not be read. India Code returned HTTP 403, as did a ministry copy. The e-Gazette failed its TLS check. | **Structure only**, as the audit describes it: Part A and Part B, each with who supplies it and who signs it, the device or source, the declarations, the hash, the enclosed hash report and the signature evidence. The declarations' words are not supplied by the app; the person copies them from the official form. |
| England and Wales, CPR Part 35 / PD 35 paras 3.1–3.3 | Read at justice.gov.uk. The page says "last updated 1 October 2023". | Addressed to the court (3.1). Sections for 3.2(1) to (9). The 3.3 statement of truth quoted verbatim. The 3.2(9) duty statement written in the first person from the paragraph's own words. |
| California, eFD-1 | Read on the CDI eFD-1 portal (cdiapps.insurance.ca.gov/crims). It quotes 10 CCR §2698.38(d)(9). | The five eFD-1 Summary questions as the portal words them, each mapped to its answer. The page states no filing deadline, so the deadline is the person's entry with its rule, authority and version. The portal says a case number is emailed after submission, so the submission stays pending until that acknowledgment is recorded with its evidence. |

## B1 Investigator: action return and decision record

**What changed.** The England-and-Wales register (`gb-ew.register`) is now a compact overview followed by a detailed annex (`ProcedureRegisterText.swift`).

- **References.** Every enquiry and action has a stable printed reference (`ENQ-…`, `ACT-…`), taken from the record's id. Two actions with the same title stay apart, and a reference never shifts.
- **Annex, per action:**
  - its enquiry
  - who raised it and when
  - every allocation, from the routing history
  - the instructions and the expected result
  - the reviewer
  - every return (revision): the work performed and result, and the exhibits examined
  - every review of each return: sent back for revision with the reason, or accepted
  - what is still missing
  - the final disposition
- **Decisions.** Management decisions stay only in the decision log.
- **Exhibits.** An exhibit is cited at its version, so the issue rechecks it (the A6 integrity rule).
- **Internal investigation (`investigator.internal`).** The register adds a report with:
  - the mandate, taken from the case's purpose
  - the findings
  - the evidence basis
  - the limitations: remaining uncertainty, missing items and open actions
  - the remedial owner and follow-up, now recorded with the disposition (`recordDisposition(remedialOwner:followUp:)`)
- **Procedure panel.**
  - It shows each reference.
  - "Find" takes a reference from the annex back to its row (`CaseProcedureService.resolveReference`).
  - Remedial owner and follow-up fields appear on an internal investigation.

**Tests.**
- `b1`, which issues a PDF:
  - two "Obtain statements" actions, one returned twice and sent back once
  - January and February outstanding
  - the reviewer finds each action's complete history and the still-open enquiry
  - no decision-log entry in the register
  - the reference resolves back to its record
  - the exhibit is in the manifest at its version
- `b1Internal`: the internal sections are present; a policing case gets the annex but not the internal report.

## B2 Lawyer: privilege log and India certificate

**What changed.**
- **Adapter.** `PrivilegeReview.fromSavedLog` keeps each of the following in its own field, with the entry it came from (`migratedFrom`):
  - date
  - type
  - author (and role)
  - recipients
  - CC
  - control (Bates) number
  - the description, kept as the neutral description
- **Reconciliation.** `reconcile(with:)` accounts for every source field. Each is retained, or suppressed with the reason (a person withheld from the log, or a column not printed), or changed since.
- **Printed log.** It is a table of the matter's configurable columns, followed by notes per entry (`LawyerPrivilegeLogTable.swift`). The columns:
  - No., document, control no., date, type, author (role), recipients, CC
  - description, basis, disposition, related documents
- **Agreed categories.** Categories agreed for the matter, with whom and when, are offered beside the scheme's own and printed in a legend.
- **Neutral description.** A description that names a withheld item or person is flagged.
- **India certificate** (`IndiaElectronicRecordCertificate.swift`). The section 63 certificate worksheet follows the structure described in the table above.
  - It stays a **DRAFT** until both parts are complete and signed, the hash report is enclosed, and execution is recorded with its evidence.
  - A checksum, or the app's own export receipt, is refused as that evidence. The receipt is printed separately as "a different operation".
  - It is offered as a second output (`law.bsa63`) for an Indian matter only.
- **Editor.** The editor has log details, columns and agreed categories, and the certificate worksheet.

**Tests.**
- `b2`:
  - an email and two attachments are migrated, and all 26 source fields are retained
  - one restricted person is suppressed with the reason and is absent from that row
  - without the CC column, CC is suppressed as not printed
  - an agreed category is used
  - a leaking description is flagged
- `b2Certificate`:
  - an incomplete worksheet stays a draft
  - a hash or a receipt cannot execute it
  - completed and evidenced, it is executed
  - a US matter has none

## B3 HR / Compliance: report and restricted process record

**What changed** (`WorkplaceProcessReports.swift`). There are three documents beside the shorter outcome.

- **Complete investigation report:**
  - mandate, method, and the standard of proof applied
  - per allegation:
    - the people it concerns
    - the response state
    - the respondent's treatment
    - the facts established and the facts not established
    - mitigating circumstances
    - the evidence relied on
    - the reasoning
  - witnesses
  - recommendations, only when someone authorised them
- **Outcome summary for one person.** It holds only the allegations that concern them and only those allegations' witnesses.
- **Restricted hearing and appeal record:**
  - every event, dated
  - who did it and who recorded it
  - the evidence of authority
  - each decision-maker's documented independence
  - the decision-maker rule and its permitted exception
- **Shorter outcome.** It now prints the event dates, the standard applied and each response state.
- **Appeal.** A new event, "Appeal lodged by", freezes the investigator's report (`frozenReport`, with its SHA-256). Later findings are refused and later edits never reach the report.
- **Decision-makers.** They must be different people, unless the procedure's rule permits an exception, and then only with independence documented.
- **Adapter.** The studio adapter carries mandate, method, mitigation and authorised recommendations across.

**Tests.**
- `b3`: dates, the standard and the response state are printed.
- `b3Appeal`:
  - two allegations, an unresolved fact and an appeal
  - the report is frozen and matches the earlier report
  - the restricted record lists who did what and when
  - the summary for Tom Hill excludes the other allegation's witness
  - recommendations appear only once authorised
  - the decision-maker exception is refused until it is permitted and the independence is documented
  - an older record still decodes

## B4 Forensic accountant: workpaper and expert opinion

**What changed** (`ForensicScheduleWorkpaper.swift`).

- **Schedule columns:**
  - schedule no.
  - a stable row ID, kept once assigned
  - accounts (account → counter-account)
  - Dr/Cr, from the stated sign convention only, never guessed
  - the match or reversal reference by row
  - the inclusion basis
  - the source with its page
- **Below the table:** the difference from each control total the source states, and the preparer's and reviewer's sign-off. The typed name is kept apart from the signature evidence.
- **Review invalidation.** Correcting a pairing or a reversal invalidates the reviewer's sign-off. The old sign-off is kept and printed as invalidated.
- **Conclusions.** A conclusion is refused without the rows or records it rests on.
- **Expert report** (`fa.expertReport`). It exists only once commissioned, with who instructed and the letter of instruction. The England-and-Wales version follows PD 35 as in the table above. It is a DRAFT until signed with evidence, and the typed name is never treated as a signature.
- **Ordinary workpaper.** It carries no expert declaration.
- **Editor.** The editor has the workpaper and expert-report fields.

**Tests.**
- `b4`
- `b4Workpaper`:
  - a reviewer re-adds the selected total from the printed rows alone (100 − 30 − 10 = 60)
  - the control difference is shown
  - correcting a reversal invalidates the review
  - conclusions need exhibits
  - the workpaper has no declaration
  - the expert report is refused until commissioned, then has every PD 35 section and the verbatim statement of truth
  - the status stays "not signed" until there is signature evidence
- The A4 PDF test in `FormStandardsATests` now reads a wrapped line break as a space, because the wider row uses the label/value layout. The values themselves are unchanged.

## B5 Insurance SIU: handler return and regulator worksheet

**What changed** (`SIUSubmission.swift`).

- **Return to the claims handler:**
  - the searches
  - the indicators closed, with their explanation
  - the indicators still unresolved, for review and not as findings
  - the disposition
  - the claim decision stays with the handler
- **Submission worksheet.** For California's eFD-1, it gives:
  - the five questions mapped to answers
  - the competing explanation
  - an evidence index: the searches and the unresolved indicators only, so an explained indicator stays out
  - the reporting contact and the review date
  - a versioned, person-entered deadline

  Any other jurisdiction gets the generic structure only.
- **Filing.** It is logged only with its acknowledgment and the evidence of it. Until then the referral report and the worksheet both say "Official submission: pending — no confirmation recorded".

**Tests.** `b5`:
- an explained duplicate invoice closes its indicator, and a different unresolved indicator survives into the worksheet
- the five questions are answered
- a filing without evidence is refused and the submission stays pending
- once recorded with evidence, the submission is shown as submitted, with the acknowledgment

## Verification

- **New tests.** `FormStandardsBTests`: 9 tests, all passed.
- **Touching suites.** The final run was 126 of 126 passed:
  - FormStandardsA, ALeftover and B
  - PersonaSlice and PersonaSliceScreen
  - ProcedureOutput and ProcedurePilot
  - CS5FollowUp
  - CaseIssuance and CaseOutputService
  - LanguageScreensRender
  - LocalizationCatalogue and LocalizationConcept
  - PersonaJobsModel and JobCompletion
  - PrivilegeLog, WorkplaceInvestigation, ForensicEngagement and SIUReferral
  - SmartMapS11

  `PersonaJobCoverageMeasuredTests.measured` was not run; it cannot pass in the sandbox.
- **Guards.** `bash ci/guards/run-all.sh` is clean. The model-name grep stays at 25.
- **Localisation.**
  - 278 new CaseContext strings: B1 48, B2 71, B3 50, B4 68, B5 41.
  - Each was translated into the ten languages as a machine draft marked `needs_review`.
  - `l10n.py sources / merge / check` reports 0 problems.
  - The Xcode stale-key churn in `Localizable.xcstrings` was not committed.
- **Not language-specific.** The quoted official texts stay in English, the language of the form: the PD 35 statement of truth and the eFD-1 questions.
- **Schema and conformance.**
  - No schema change: everything is optional Codable fields on the saved slice records, plus fields on existing procedure records.
  - No conformance source changed, so `verifier/kalverify.swift` is unchanged.
  - Earlier outputs still verify (`ProcedurePilotTests.issuedReportStillVerifies`).
  - New issues follow the §A issuance integrity: a request ID, content validated before metadata, and exhibits cited at their versions.

## Not done / for the owner

1. **India s.63 certificate.** The official Schedule text could not be read from here, so the worksheet carries the structure only. The device-type options and the declarations' exact wording are not reproduced. Someone who can open India Code should confirm the structure, including which fields belong to Part A and which to Part B, before this is relied on.
2. **Register template version.** `gb-ew.register` still declares version "1" in the bundled pack, although its content grew (overview plus annex). Bumping the template version means a new pack edition, which is a pack-governance change and was not made here.
3. **"Work performed" versus "result".** An action return stores one narrative, which the annex prints under "Work performed and result". Separate fields would need a schema change.
4. **California deadline.** The portal states no filing deadline, so no deadline is supplied. The person enters it from the current rule.
5. **No GUI walk.** The new editor controls are covered by unit, render and screen tests only:
   - the reference finder
   - log details, columns, agreed categories and the certificate
   - the HR report fields and witnesses
   - the workpaper and expert fields
   - the submission worksheet
6. **Practitioner review.** No practitioner has reviewed any of these worksheets. Each is labelled as such.
