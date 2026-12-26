# Form Standards Gap Audit §B items 6–9 and §C (result)

These are the owner instructions of 12 December 2026, from `Kalsmritikosh_Form_Standards_Gap_Audit_2026-12-12.md`, §B items 6 to 9 and §C. The base is `924c19a6` on `investigations-next`.

**Method.** For each item, the audit's Test was written first as a regression test against the code as it stood, and run:
- `FormStandardsB6B9Tests`: `b6Repro`, `b7Repro`, `b8Repro`, `b9Repro`.
- `FormStandardsCTests`: `cRepro`.
- All five failed on `924c19a6`, so every gap reproduced.

Each gap was then built on the existing slice, studio or shared issue path. The test was extended to the audit's full Test and now passes. There is one commit per item.

| # | Persona / area | Reproduced on 924c19a6 | Commit |
|---|---|---|---|
| B6 | Journalist | Yes. No corrections document was offered, and the story kept no publication history. | `62b7ab2d` |
| B7 | Researcher / Historian | Yes. There was no box, series or folder, and no PRISMA 2020 checklist. | `9d68b475` |
| B8 | Genealogist | Yes. An empty case was headed "Proof argument", and a Hindi negative search was not recognised as negative. | `3a4230c2` |
| B9 | Individual / Family | Yes. There was no ready-to-send letter, and a portal's closure hid the unpaid refund. | `a4657819` |
| C | All nine | Yes. The issue block did not name the form's kind, the PDF did not repeat a table's header row, and Word had no keep-with-next. | `c09713b2` |

**Sources.** The table below lists the public sources read for these items. None of the outputs has been reviewed by a practitioner, and each is labelled as not reviewed.

| Source | Read on 2026-12-13 | Used for |
|---|---|---|
| PRISMA 2020 checklist | prisma-statement.org was reachable, but it links the checklist only as a PDF or Word file. The 42 items were read from Table 1 of Page MJ et al., "The PRISMA 2020 statement", BMJ 2021;372:n71, on PubMed Central (PMC8005924; bmj.com returned HTTP 403). The licence is CC BY 4.0. | Item numbers and topic names, kept in English as the checklist's own language. The item wording is not reproduced. |
| Reuters standards (journalist) | Not fetched. | Nothing. The outlet's own corrections policy is recorded by the user: its name, its version and the kinds of notice it uses. The app supplies no policy text. |
| NARA citation leaflet, BCG Genealogical Proof Standard, FTC sample letter | Not fetched. | Nothing was copied. The locator fields, the proof elements and the letter fields are the ones the audit itself names. The letter is a house format. |

## B6 Journalist: corrections, permissions, attribution, protected identities

**What changed** (`FactCheckCorrections.swift`).

- **Publication history.** Each publication is kept as an exact revision. It records:
  - the outlet
  - the URL or edition
  - the publication time
  - the channels
  - the published text and its SHA-256
- **Reopening.** Reopening a story returns its approval. No publication is removed.
- **Corrections.** A correction, clarification, update or withdrawal is linked to the published revision it corrects. It records:
  - the claim affected
  - the original wording, which must appear in that revision
  - the corrected wording
  - the grounds
  - the editor who approved it
  - the time of the correction
  - the channels

  A notice is accepted only if the outlet's recorded policy uses that kind of notice.
- **New outputs:**
  - `jrn.correction`, the public notice
  - `jrn.history`, the internal publication history

  The corrected story carries its correction notes. A withdrawn story issues only the notice.
- **Three separate permissions:**
  - who may know a private source's identity (shown in the internal memo)
  - the public attribution the editor cleared
  - each paragraph cleared for publication

  Anything not cleared blocks the public copy and is listed as an open item.
- **Attribution.** The editor sets the wording for each source and its placement: after each paragraph or at the end of the story.
- **Protected identities.** The package is checked in the title, the body, the attachments (name, caption, metadata), the document metadata and the chosen file name. The issue screen refuses a file name that names a protected source.

**Test.** `b6`:
- a late reply reverses a claim
- correcting is refused until the story is reopened and the outlet's policy is recorded
- a withdrawal is refused because the policy does not use withdrawals
- wording that is not in revision 1 is refused
- the corrected story and the notice link to revision 1, and the history keeps both revisions with different digests
- leaks are found in the file name, the metadata, an attachment's metadata and the title

## B7 Researcher / Historian: archival locator, interventions, PRISMA 2020

**What changed** (`ResearchReporting.swift`).

- **Archival locator.** An archival item can record any of these that are relevant:
  - collection
  - series
  - box
  - folder
  - item
  - creator
  - date
  - digital locator
  - access conditions

  They are printed under "Where to find it", together with the repository, shelf mark and folio.
- **Verbatim text and interventions.** The transcription is printed verbatim. The editor's interventions are printed apart and never written into it. An intervention that does not match the transcription is an open item.
- **PRISMA 2020 checklist.** A systematic review records, for each item, where it is reported or why it does not apply. The review studio shows it, and it is printed as section 5 of the review.
  - A completed flow diagram covers item 16a only.
  - Any other applicable item without a location is shown as a gap.
- **Historians.** Archival work carries no PRISMA obligation.

**Test.** `b7`:
- the export locates folio 12r through every locator part
- the transcription stays verbatim
- a mismatched intervention is flagged
- a review with a complete flow and no entries for items 25–27 shows exactly those three as gaps
- an item marked not applicable keeps its reason

## B8 Genealogist: the proof heading is earned

**What changed** (`GenealogyProofStandard.swift`).

- **When the heading is "Proof argument".** Only when all of the following hold:
  - there is a written conclusion
  - the scope and adequacy of the research are documented
  - every material assertion has a citation, and every event has its source
  - the correlation of the evidence is written out
  - every parentage conflict is resolved
  - every search is classified
  - no search is outstanding

  Otherwise the document is a progress report that lists what is still needed.
- **Search results.** A search's result is a structured code (found, negative or partly searched) with the collection coverage. The English "no " prefix check is gone from both the output and the editor. An unclassified result is an open item.
- **One logic everywhere.** The editor, the job's status summary (`openItems`) and the output all read the same `proofGaps`.
- **Existing fixtures.** The genealogist tests in `PersonaSliceTests` and `PersonaSliceScreenTests` now record their negative search with the structured code.

**Test.** `b8`:
- a new empty case stays a draft
- a Hindi negative search is classified as negative
- an English sentence beginning "No" is not
- an unresolved parentage conflict produces a progress report
- once resolved, the proof contains the conclusion and every citation
- an uncited assertion removes the heading again

## B9 Individual / Family: letter, enclosures, tracking, binder

**What changed** (`PersonalLetter.swift`).

- **Ready-to-send letter (`ind.letter`).** It contains:
  - the sender's name and contact details
  - the date
  - the recipient and address
  - the order or policy number
  - the product, purchase date and amount
  - the issue
  - the remedy asked for
  - the date a reply is expected
- **Enclosures.**
  - Only documents linked to the matter can be enclosed.
  - Each is checked against the case now, through `PersonaWorkStore.verifyEnclosures` and `CaseOutputService.releasableVersions`. Both check read access themselves.
  - An enclosure that is present and releasable is listed in the index and cited at its version, so the issue rechecks it.
  - A missing one is flagged, left out of the numbered index, and listed as an open item.
- **Recipient preview.** It states who receives the letter, what is enclosed, what is not, and how many unrelated family documents are left out.
- **Private tracking record (`ind.tracking`).** It is a separate output, marked "not for sending".
- **Refund.** An unpaid refund stays outstanding whatever the portal's status says.
- **Family binder (`ind.binder`).** It records:
  - the recipient it is for
  - the last review date
  - the emergency contact
  - only the documents placed in the binder, each with where its original is kept

**Test.** `b9`:
- the letter is issued through the real store with one enclosure present and one missing; the manifest cites only the present one
- an unrelated family document is refused as an enclosure
- after the portal closes the case, the refund is still outstanding
- the binder excludes a document that was not placed in it

## C Document design and acceptance

**Form identity** (`CaseTemplateRegistry.swift`).

- Every output the app issues has an entry. There are 50 entries:
  - the 21 slice outputs
  - the 4 pack templates
  - the case report, case map, claim table and integrity report
  - one entry for each other output kind
- Each entry records:
  - stable ID and purpose
  - recipient types
  - edition
  - country and subdivision
  - authority
  - effective period
  - review status
  - controlling source
  - kind: house format, pilot template, or worksheet based on a prescribed external form (India s.63, PD 35 for England and Wales, California eFD-1)
- The issue block and the manifest carry the entry's stamp.
- `FORM_SCORECARD.md` in this folder is generated from the registry, and a test checks that it matches. It has one row per template × jurisdiction × edition × audience, 101 rows in all. The signed-build evidence and professional acceptance columns read "not done", as the owner waived checking on 2026-12-12.

**Field handling** (`CaseIssuedFields.swift`, in the shared issue layer).

- A `CaseFieldRecord` holds a field's:
  - source
  - locator
  - author
  - uncertainty
  - origin: supplied, derived, translated or approved
- When there is no value, it says which absence it is. Unknown, unavailable, withheld and not applicable are kept apart.
- An official term is kept beside its translation.
- A work declares its fields once (`PersonaCaseWork.fieldRecords`). `PersonaWorkStore.issue` records them in every issue's manifest.

**Draft, review and issue.**
- **Roles.** The issue records, each kept apart:
  - the author
  - the reviewer
  - the person who recorded a decision made elsewhere
  - the signer and the evidence of signing; a typed name alone reads "not signed (typed name only)"
  - the recipient
- **Amendments.** An amendment names the exact earlier output of the same case and template, with that output's file digest. Any other target is refused.
- **Events.** `PersonaWorkStore.documentEvents` keeps these as separate events: drafts, reviews, external decisions, generated files and acknowledgments (the SIU filing and the journalist's publications).

**Page design.**
- **PDF.** A table repeats its header row on every page it continues onto. A heading is never left alone at the foot of a page.
- **Word.** A heading stays with the next paragraph, and a table row never splits across pages.
- **Tested:** page x of y, long names, a signature block, and an attachment index.

**Multilingual output.** Each issue records which reader its text was verified with and the known extraction limits of its language. This is documented in `docs/localization/LANGUAGE_SUPPORT.md` §10, including that PDFKit loses Devanagari conjuncts and vowel signs.

**Audience controls.**
- `PersonaWorkStore.preview` prepares the actual outgoing package. It reads back:
  - the file name
  - the document properties
  - the headers and footers
  - any hidden text
  - any attachments
  - any protected identity found
- The issue screen shows this preview before anything is written:
  - **Release** is blocked while a protected identity appears.
  - **Reject** is recorded with its reason, and the saved draft stays recoverable.

**Tests.** `FormStandardsCTests`, 7 tests: `pageDesign`, `registry`, `scorecardIsCurrent`, `fields`, `events`, `multilingual`, `audiencePreview`.

## Verification

- **New tests:**
  - `FormStandardsB6B9Tests`: 4 tests
  - `FormStandardsCTests`: 7 tests
  - all pass
- **Touching suites.** The final runs passed 152 of 153, then 61 of 61 after one fix:
  - **The fix.** `FormStandardsATests.a6` now expects the issuance to be recorded with its roles. The earlier receipt's bytes still verify.
  - **Suites in the runs:**
    - FormStandards A, ALeftover, B, B6B9 and C
    - PersonaSlice and PersonaSliceScreen
    - CaseIssuance, CaseOutputService, ProcedureOutput and ProcedurePilot (including `issuedReportStillVerifies`)
    - SmartMapS9 (including `everyEntryPointIsGuarded`) and SmartMapS11
    - LovableReport, CS5FollowUp, ExportLanguage and ExportLanguageSections
    - LanguageScreensRender, LocalizationCatalogue and LocalizationConcept
    - JobCompletion, PersonaDeliverables2, EaseFixesB and PersonaJobsModel
    - PrivilegeLog, WorkplaceInvestigation, ForensicEngagement and SIUReferral
    - CaseHistory and ALCOAGroup4
  - `PersonaJobCoverageMeasuredTests.measured` was not run; it cannot pass in the sandbox.
- **Guards.**
  - `bash ci/guards/run-all.sh` is clean.
  - The model-name grep stays at 25.
  - `TestScratchSweep` was run when free disk space fell below 8 GB.
- **Localisation.**
  - 203 new CaseContext strings: B6 63, B7 30, B8 21, B9 41, C 48.
  - Each was translated into the ten languages as a machine draft marked `needs_review`.
  - `l10n.py sources / merge / check` reports 0 problems.
  - The Xcode stale-key churn in `Localizable.xcstrings` was not committed.
- **Schema and conformance.**
  - No schema change: everything is optional Codable fields on the slice records, the issuance context and the manifest.
  - Older records and manifests still decode; this is tested.
  - No conformance source changed, so `verifier/kalverify.swift` is unchanged.

## Not done / for the owner

1. **Form stamp by subdivision.** The issuance knows only the case's country, not its subdivision.
   - **Affected:** the England and Wales expert report and the California eFD-1 worksheet. They are stamped with the general house-format entry.
   - **Still correct:**
     - the worksheets carry their own "based on … not reviewed" label
     - the registry and scorecard list the prescribed entries
     - pack templates resolve correctly
   - **Fix:** passing the work's form variant to the issuance would close this.
2. **Field records.** So far only the complaint letter declares its fields. The other slices declare none. Each slice should list its own material fields.
3. **Field table in documents.** Fields are recorded in the manifest and in the private tracking record. They are not printed in recipient-facing documents; a complaint letter should not carry a provenance table.
4. **Signature blocks.** A heading is kept with its first line. A signature block longer than that can still split after its first line.
5. **PDF hidden text.** The preview reads Word hidden text (`w:vanish`). It does not analyse PDF text colour or layers. The app's PDFs draw only visible text.
6. **Unregistered versions.** Studio drafts exported through the older studios are covered only by the `kind.studioReport` entry, not one entry per studio. The template version stays "1" although the issue block gained lines. A version bump would be a template-governance decision.
7. **Draft authors.** `documentEvents` lists a draft's revision without its author, because the studio record row keeps the actor in its revision history, which this does not read.
8. **No GUI walk.** These controls are covered by unit, render and source tests only:
   - the correction, permission and attribution controls
   - the locator and PRISMA editors
   - the proof elements
   - the letter, refund and binder
   - the Release/Reject preview sheet
9. **Practitioner review.** No practitioner has reviewed any template. The PRISMA item list comes from the published statement and its wording is not reproduced.

## Follow-ups (2026-12-13)

Items 1, 2, 4, 5, 6 and 7 of "Not done" above are now built on `ef2b7888`. Tests: `FormStandardsCFollowUpTests`, 6 tests, all pass.

| # | Item | Commit |
|---|---|---|
| 4, 5 | Signature blocks kept whole; hidden text in a PDF | `356e7d48` |
| 1, 6 | Form stamp by subdivision; studio registry entries and template versions | `1dfe45e8` |
| 2, 7 | Field declarations for every slice output; draft authors | `7ae07ae0` |

**1. Form stamp by subdivision.**
- No schema change was needed. The case context (CS2) already stores its jurisdictions. A subdivision the person chose is stored with its ISO 3166-2 code (`iso3166-2:GB-ENG`).
- The issuance now records the subdivisions the case's context names explicitly (`CaseIssuanceContext.subdivisions`). The registry entry is chosen by country and subdivision. "England and Wales" covers GB-ENG and GB-WLS.
- **Stamped as prescribed:** an expert report in an England or Wales case (PD 35), and an SIU submission in a California case (eFD-1).
- **Stays general:** a case that names no subdivision, a legacy case, a subdivision typed as text (kept as written, never matched to a code), Scotland, Texas.
- **Nothing is inferred** from the Mac's region, the language, the currency or the work.
- **The work's own choice still counts.** An engagement for a forum other than Part 35, or a submission to the generic structure, is stamped general even in England or California. A work written to the prescribed form in a case that does not name that jurisdiction also stays general: the case's recorded context establishes the jurisdiction. The worksheet keeps its own "based on … not reviewed" label either way.

**2. Field records for every slice.**
- Each output declares its own material fields (`PersonaCaseWork.fieldRecords(for:)`), and the issue records them in its manifest. All 21 slice outputs declare fields.
- Each field has its value, its source and locator, its author where the record holds one, and its uncertainty, for example:
  - "Flagged for further review"
  - "No currency stated in the source"
  - "As reported, not verified"
  - "Typed name only — not signed"
  - "Not verified as worded"
  - uncertain readings
  - "Conflict not resolved"
  - "Normalised from the record as written"
- Each field also says whether it was supplied, derived or approved. An empty field says which absence it is, for example: the court of a non-Part-35 expert report is "not applicable"; a story not yet published has no publication ("not applicable").
- The journalist's fields carry the public attribution of a source, never its identity.
- Fields are still not printed in recipient-facing documents (item 3 above is unchanged).

**4. Signature blocks.**
- A block can be kept together with a pair of layout marks (an HTML comment). The marks are drawn as nothing, and a Markdown issue carries none.
- **PDF:** a page break that would split a marked block moves the whole block to the next page. A block longer than a page still splits. A heading left last on a page still moves.
- **Word:** every paragraph in the block keeps its lines and stays with the next, except the last.
- **Marked:**
  - the issue details of every issued document and of the case report (prepared, reviewed and signed by)
  - the forensic sign-off block
  - the PD 35 statement of truth with the expert's signature
  - the letter's closing with the sender's name
- **Tested:** a 12-line signature block placed across a page boundary at 21 filler lengths. Unmarked, it splits. Marked, it never does.

**5. PDF hidden text.**
- The preview now walks each PDF page's content stream (CGPDFScanner) and reads the words back with PDFKit. It reports text that is:
  - drawn invisibly (render mode 3 or 7)
  - under one point in size
  - the colour of what lies behind it (white paper, or a filled rectangle drawn beneath)
  - outside its clipping area or off the page
- Each finding is listed as hidden text and checked for protected identities.
- **Tested** with a PDF holding all four kinds next to visible text. The app's own PDFs show none.
- **Not covered:** form XObjects, optional-content layers, and text hidden behind an image. The app's PDFs draw none of these.

**6. Registry entries and versions.**
- Each of the eleven older studios has its own entry, `studio.<key>`. The studio export is prepared under that entry, and the case log records the release with "form studio.siu v1".
- Template versions now go through the registry (`CaseTemplateEntry.versions`). The templates whose issue details gained lines in §C are at version 2, with version 1 still listed. These are:
  - the 21 slice outputs
  - the three worksheets based on a prescribed external form
  - the four pack templates (the packs' own template version was raised to agree)
  - the case report
- The case map, claim table, integrity report, studio exports and other kinds print no issue details, so they stay at version 1.
- A registered template is issued at the registry's current version, and the stamp records it.
- An output issued at version 1 still verifies byte for byte against its receipt (tested), and `CaseTemplateRegistry.knows(id, version: "1")` holds.
- `FORM_SCORECARD.md` was regenerated: 61 entries, 122 rows, a Version column and a table of template versions.

**7. Draft authors.**
- `documentEvents` lists every saved revision (from `studio_record_revisions`) with the person who saved it and the reason. An edit saved since the last revision is listed with its editor.
- The revision a decision writes is the review event, not a second draft.

**Verification.**
- **New tests:** `FormStandardsCFollowUpTests`, 6 tests, all pass.
- **Touching suites:** 108 + 161 + 92 tests passed, plus one re-run. The runs covered:
  - FormStandards A, ALeftover, B, B6B9, C and CFollowUp
  - PersonaSlice and PersonaSliceScreen
  - CaseIssuance, CaseOutputService, ProcedureOutput, ProcedurePilot and ProcedurePack
  - SmartMapS9 (including `everyEntryPointIsGuarded`), S11, S16, S18QA and the acceptance journey
  - AIConflictConsolidation, ALCOAGroup4 and CaseErasure
  - EaseFixesB, GUIWalkFixes20261209, DiagnosticEndToEnd, JobOutcomeMatrix and LovableProgram
  - LocalizationConcept, LocalizationCatalogue, LanguageScreensRender, ExportLanguage and ExportLanguageSections
  - LovableReport, CS5FollowUp, JobCompletion, PersonaDeliverables2 and PersonaJobsModel
  - PrivilegeLog, WorkplaceInvestigation, ForensicEngagement and SIUReferral
  - CaseHistory, CaseContext and StudioRecordRepository
- **One flaky failure.** `DiagnosticEndToEndTests.eraseFilesPreferencesAndWriters` failed once inside the large batch and passed when re-run alone. It does not touch the changed code.
- **Guards:** `bash ci/guards/run-all.sh` is clean, and the model-name grep stays at 25.
- **Localisation:**
  - 17 new CaseContext strings, each machine-drafted in ten languages and marked `needs_review`.
  - `l10n.py sources / merge / check` reports 0 problems.
  - The Xcode stale-key churn in `Localizable.xcstrings` was not committed.
- **No schema change.** The new fields are optional Codable fields (`subdivisions`, `form.version`), so an older issuance decodes; this is tested. No conformance source changed, so `verifier/kalverify.swift` is unchanged.

**Still open.**
- Item 3 (fields are not printed in recipient-facing documents) is unchanged by design.
- Items 8 (no GUI walk) and 9 (no practitioner review) remain. The new controls have no new screens: the subdivision comes from the existing context sheet, and the preview's hidden-text line appears in the existing preview.
- Each studio export now has a registry entry and its release is logged under it, but the studio document still prints no issue block (it never had one). Adding one would change those outputs and would need version 2 of each studio entry.
- PDF hidden-text detection does not enter form XObjects or optional-content layers, and does not detect text covered by an image.
