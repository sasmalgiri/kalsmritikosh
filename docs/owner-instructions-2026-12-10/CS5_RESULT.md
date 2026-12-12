# CS5 · Nine persona routes and outputs — result

Owner instructions of 10 December 2026: Deep Engineering §5, §6, §7 and §9 row 5; the Professional Workspace Specification; the Nine Persona Workflows; the Persona Job Change Matrix. Branch `investigations-next`, starting from `9fde88bf` (CS4 result).

## What changed

### A · Ran, produced, reviewed (§6) — `661eeebb`

- **Activity stays activity.** The "ran" marker on Professional Jobs and the service's eligible-source list are unchanged.
- **Every job declares what finishes it** (`Personas/JobCompletion.swift`, `JobCompletionRules`). The rule comes from CS1's explicit completion evidence and the job's kind, never from its title:
  - **Lookup.** The nine case-scoped searches (`inv.ask` … `ind.ask`). A lookup finishes with an answer inside the case's documents, or with a documented search that found nothing (the question and the coverage are saved). No document is required.
  - **Work product.** Every other matrix job. The product is `"<job>.<document type>"` (for example `fa.analysis.RPT`), posted by the CS1 completing operation.
  - **Exception.** `hr.disclosure-review` is of the ask kind, but it is declared a work product (CS1 correction, matrix HR 12).
- **The resolver** (`JobCompletionResolver`) works against the specific product: its result id, its revision number in the job's history, and its case. A result from another job or another case never counts. The states are:
  - "Ready to prepare <product>" (or "Waiting for evidence" when the case has none eligible);
  - "Draft <product> (revision n)";
  - "Needs reconciliation — n open exception(s)": exception flags on rows not yet accepted, or undecided rows in a saved review;
  - the product's own blocking state;
  - "Reviewed <product> (revision n) by <name>", only after the completed review.
- **Professional Jobs** shows this line on every job card.
- **Coverage.** All 168 matrix rows have a rule. The tracked matrix lists each row's rule, persisted work product, test and status (see F).

### C · Frozen exports (§7) — `46b2362c`

- **Defaults no longer come from the Mac.** `CaseReportPaper.current` (the Mac's region) is gone. The PDF and Word renderers take the paper with no default. The integrity report gets its paper from the case.
- **Defaults** (`CaseIssuanceDefaults`):
  - **Paper:** the deliverable's own paper, else the case's country, else the pinned procedure pack's country, else A4. The Mac's region is recorded with the output but never used to choose.
  - **Language:** the export-language preference (the CS3 hook, now read), else the interface language. A language chosen in the dialog is recorded as chosen.
  - **Deviation:** a paper other than the default needs a reason. Without one the issue is refused; with one, the reason is printed and recorded.
- **The output dialog** (`UI/CaseIssueSheet.swift`) asks for recipient (kind and name), language, template (id and version) and paper, says where the default paper comes from, and asks for the reason when the paper deviates. All four report entry points go through it (Case file Export, Outputs row, map toolbar, persona outputs): `CaseFileModel.exportReportDocument` opens the dialog, then the preview.
- **Every authored report** goes through `prepareReportDocument(issuance:)` or the new `prepareIssuedDocument`:
  - the text is rendered inside the export language (`L10n.withLanguage`);
  - an "Issue details" block is added;
  - the document is drawn on the frozen paper (Word also records `dc:language`; the page footer is in the export language);
  - the issuance is recorded in the output's manifest (`CaseOutputManifest.issuance`).
- **The issuance record holds:** template id and version, recipient, language and its source, interface language, paper and its source, default paper, deviation reason, case context revision, country, pack id and edition, the output a translation translates, and the Mac's region. The existing receipt identity (output id, file SHA-256, snapshot digest, source manifest) is unchanged.
- **Verification never re-renders.** `verifyIssued(outputID:bytes:)` compares the bytes against the digest recorded at issue. A later translation is a new recorded output naming the one it translates (`translationOf`). `issuedOutputs` lists them all.
- **Quotations stay as written.** `CaseIssuedText.quotation` keeps the original passage and its source reference. A translated excerpt is marked as a translation and printed beside its original.
- **Received reports.** `CaseReceivedReport` keeps a report received as evidence exactly as received: its text, its heading hierarchy (Markdown and numbered headings, with levels) and its artifact digest. The app never redraws it.

### B · Nine persona slices (§5) — `182cad24`

- **One store for all nine.** `PersonaWorkStore` saves each slice's work product as one versioned row per work id in `studio_records` (studio keys `cs5.*`), bound to its case.
  - **Interrupted save.** Retrying returns to the same draft.
  - **Rights.** Saving needs **work** rights; deciding needs **review** rights. Issuing needs **export** rights.
  - **Decisions** are kept once by id. Each records decided-by, recorded-by and evidence of authority separately.
  - **Issuing** goes through the frozen path. The same saved content in the same template, language and format returns the output already recorded (`CaseOutputService.writtenOutput`), so a retry never makes a second report.
- **Prior files** open through adapters from the existing studio models.

| Slice | Code | Proof (test) |
|---|---|---|
| 1 Investigator | `CaseProcedureService.openEnquiry(fromContradiction:)` plus CS4's enquiry, actions, request link, return and review | `PersonaSliceTests/investigator`. From a contradiction: an enquiry, two child actions, a request with two expected items, one received. The return is sent back, then accepted by DS Hart. The enquiry stays open. The register's ids and open counts agree after a restart, and the map shows the enquiry open under the same id. |
| 2 Lawyer | `PrivilegeReview` (`PersonaSlices/LawyerPrivilegeReview.swift`) | `…/lawyer`. Scheme by country: US → FRCP, IN → India pilot, else general. A saved FRCP log keeps AC/WP. A code from another scheme is refused, and so is a withheld item without a reason. Classify, reason, further-review flag, then save-and-advance. The email has a withheld attachment and a restricted recipient; the redacted copy is validated. The issued Word log contains neither name. |
| 3 HR / Compliance | `WorkplaceProcessRecord` | `…/hr`. Two allegations: substantiated and not substantiated. Deciding before the allegation was put to the respondent is refused. Recipient, decision-maker and appeal reviewer must be different people. A decision recorded by Ben for the Plant Director needs, and prints, the evidence of authority. Local terms bind only when the meanings match. |
| 4 Forensic accountant | `ForensicScheduleRecord` | `…/forensic`. One engagement with INR "₹12,34,567.50", EUR "1.234,56" and an unstated "5,000.00", plus a bare "$900". Values are exact Decimals. Unstated currency, bare dollar and unpaired are exceptions. Resolving the reversal and the pairing recalculates and invalidates the earlier approval. Totals are per currency (EUR 2,469.12; INR nets to nothing). The German display "2.469,12" formats only. The amount as written is kept in the issued file. |
| 5 Insurance SIU | `SIUReferralRecord` | `…/siu`. The referral records handler, external match report, date, scope and response. An external search without an authority is refused. The three kinds of search are listed apart. An unexplained prior claim is "an indicator for review, not a finding". Closing SIU leaves "Open — reserve held". The Indian case prints the general scheme ("industry fraud bureau", no NICB). |
| 6 Journalist | `FactCheckStory` | `…/journalist`. A reply leads to the affected paragraph, and each claim keeps its own state. Replies are kept verbatim. The public copy is refused before approval. The internal memo names the confidential source; the approved public copy uses "a former finance employee". A public copy naming her is refused. |
| 7 Researcher / Historian | `ArchivalResearch`, `ResearchRoute` | `…/researcher`. The systematic-review records still read (PRISMA flow) and the route keeps GRADE. The archival route has no screening or GRADE obligation. It records shelf mark, folio, transcription, uncertain reading, citation and interpretation. The missing folio is reported as partial. |
| 8 Genealogist | `GenealogyProofFile` | `…/genealogist`. The log includes a no-result search. Outstanding searches are linked from a candidate, an event and a source. "xiv Mar 1841" [1841-03-14] and "Kingstown" (Co. Dublin, …) [Dún Laoghaire] are kept as transcribed. An unresolved parentage conflict makes the export a progress report that shows it. A reviewer refuses it as a proof. |
| 9 Individual / Family | `PersonalDisputeRecord` | `…/individual`. A short intake (who, what was asked for). The portal acknowledgment SR-88231 sets "Waiting for their reply" with the date promised. "Closed by them" is recorded with "Not received". The packet carries the booking confirmation and not the son's school-fee receipt. |

Each of the nine tests also covers:
- **return or refusal:** a decision that sends the work back, or a refused input;
- **partial evidence:** the partial line, missing items, or a waiting state;
- **interrupted save:** one draft, one decision, one report;
- **role switching:** a viewer cannot save, an investigator cannot decide, a reviewer decides;
- **prior-file compatibility;**
- **an issued Word file read back from disk:** its SHA-256 equals the receipt, and it is inspected for what must and must not be in it.

### D · Pack output templates (CS4 declared, now produced) — `fd88d684`

- `ProcedureOutputService` offers only the templates the case's pinned pack declares; the general workflow gets none.
- **India court-linked matter:**
  - `in.cl.chronology`: hearings and orders with dates as written and their source;
  - `in.cl.dates`: supplied, calculated and confirmed dates kept apart, with basis, reason, confirmer and authority.
- **England and Wales investigation:**
  - `gb-ew.register`: enquiries, actions, stages and missing items;
  - `gb-ew.decisionLog`: decided-by, recorded-by and source.
- **Issue** resolves the issuance from the case (template id and pack version, language, paper) and uses the frozen path.
- **Tests:** ProcedureOutputTests. The dates schedule is issued in Hindi on A4 with `in.cl.dates` v1 and the pack recorded. The decision log is issued as a French PDF. A French general-workflow case is offered nothing and is refused.

### E · Help — `da46bce0`

- New topic `task-issue-report`.
- The language topic no longer says exports are English-only.
- `docs/USER_MANUAL.md` and `docs/HELP_COVERAGE_MATRIX.md` were regenerated from the test console.

### F · Matrix and this result

`Persona_Job_Change_Matrix_tracked.csv` gains four columns:
- CS5 completion rule;
- CS5 persisted work product;
- CS5 test;
- CS5 status.

All 168 rows are filled:
- **Nine rows are CS5 slice jobs** (`law.privilege`, `hr.findings-memo`, `fa.tracing-schedule`, `siu.referral-report`, `jrn.fact-verification`, `res.transcription`, `gen.proof-argument`, `ind.fix-it`, `inv.contradiction-gap`). Their status is "implemented (CS5 vertical slice + completion rule) · automated test passed · issued output inspected · no practitioner review, no signed build".
- **The other 159 rows** have status "implemented (completion rule) · automated test passed · the professional task itself not re-verified in CS5 · no practitioner review".

## Translations

- **New strings.** 200 new strings in the `CaseContext` table (14 for A, 37 for C, 135 for B, 14 for D) are translated into de, es, fr, hi, it, ja, ko, pt-BR, zh-Hans and zh-Hant.
- **Status.** All are machine drafts marked `needs_review`. `l10n.py merge` and `check` report 0 problems.
- **Keys to review first:** "decided by" / "recorded by" (nouns in hi/ja/ko/zh); "under" and "raised from" (fragments); SIU "Disposition"; "Department of Insurance" (kept in English); "without prejudice" (kept in brackets in hi/ja/ko).

## Decisions where the code and the brief disagreed

- **Where the issued-output context is recorded.** It goes in the output's existing manifest (`case_document_outputs.manifest_json`, a new optional `issuance` field), not in a new table. The manifest already holds the revision fence, selection, counts, source versions and approval of the same row, so no migration was needed; schema stays at v235. Outputs recorded before CS5 decode with no issuance.
- **Slice work products live in `studio_records`.** This is the one studio store, keyed by id and bound to a case, so a retry hits the same row; it needs no new table. The existing studio drafts (PrivilegeLog, WorkplaceInvestigation …) are untouched and open in the slices through adapters.
- **"Deviation" means the paper.** A language chosen in the dialog is an explicit choice, recorded as such ("chosen"). It is not refused without a reason, because the owner's fixture issues a French report from a Hindi interface as a normal action.
- **Indic text in the PDF.** Core Text already writes each shaped Devanagari cluster's characters as ActualText. PDFKit's plain text layer ignores ActualText and drops the conjuncts and vowel signs. The test therefore checks:
  - the clusters as ActualText;
  - the plain letters and digits in the text layer;
  - the full quotation in the Word file and in the protected text.

  An attempt to wrap whole lines in our own ActualText spans was not picked up by PDFKit and was removed.
- **"Received" vs "authored".** Incoming reports were already source versions with their own bytes. CS5 adds the explicit `CaseReceivedReport` (text, headings, digest) and keeps it apart from outputs. It does not change ingestion.
- **India privilege scheme.** No statute section numbers are cited. It is a pilot list of plain categories, marked "not yet reviewed by a practitioner", following CS4's rule of no unverified legal citations.

## Tests (Swift Testing, main checkout, Xcode's own test host)

**New suites (all passed):**
- JobCompletionTests: 4
- CaseIssuanceTests: 4
- PersonaSliceTests: 9
- ProcedureOutputTests: 2

**Final runs of required and touched suites (all passed):**

| Suite | Passed | Suite | Passed |
|---|---:|---|---:|
| MigrationMatrixTests | 34 | SchemaRepairTests | 7 |
| CaseContextTests | 20 | ProcedurePackTests | 10 |
| ProcedurePilotTests | 12 | WCJobDefinitionTests | 175 |
| LocalizationCatalogueTests | 4 | LocalizationConceptTests | 5 |
| SmartMapS9Tests | 13 | LovableProgramTests | 31 |
| HelpRegistryTests | 13 | PersonaWalkCaseTests | 11 |
| PersonaWalkEverydayTests | 14 | PersonaWalkEvidenceTests | 6 |
| PersonaWalkShellTests | 14 | LawyerPersonaAcceptanceTests | 7 |
| JournalistPersonaAcceptanceTests | 6 | IndividualPersonaAcceptanceTests | 7 |
| ResearcherPersonaAcceptanceTests | 7 | PersonaAcceptanceInvestigatorTests | 6 |
| PrivilegeLogTests | 3 | WorkplaceInvestigationTests | 4 |
| ForensicEngagementTests | 10 | SIUReferralTests | 4 |
| FactCheckMemoTests | 4 | PersonaDeliverables2Tests | 11 |
| StudioRecordRepositoryTests | 9 | WorkProductReceiptCustodyTests | 5 |
| CaseOutputServiceTests | 4 | EaseFixesBTests | 10 |
| AIConflictConsolidationTests | 4 | ALCOAGroup4Tests | 16 |
| JobProgressTests | 4 | PersonaJobsModelTests | 5 |
| JobResultWorkflowTests | (in the 330-test run, passed) | TestScratchSweep | 1 |

**Fixed along the way:**
- **Guard.** SmartMapS9Tests.everyEntryPointIsGuarded flagged `resolveIssuance` and `prepareIssuedDocument`; both now call the access policy.
- **Renderer callers.** The renderers' new mandatory paper broke four test call sites, which now pass A4.
- **Type check.** One slow-to-type-check expectation was split.
- **Help docs.** HelpRegistryTests.generatedDocsMatch failed until the docs were regenerated from the console.

**Other checks:**
- `bash ci/guards/run-all.sh` ends "All architecture guards clean".
- The model-name grep over Experts/Brain/Knowledge/Retrieval/Ingestion finds the 25 earlier hits and no new ones.
- `l10n.py check`: 0 problems.
- TestScratchSweep ran.

## Honest limits

- **No signed build, no GUI walk, no practitioner review.** Everything is unit or integration level in the test host. The issue dialog was type-checked and wired, but not seen on screen or with VoiceOver.
- **Machine translations.** All 200 new strings are drafts (`needs_review`). Help is English.
- **The general case-file report's body is still English.** Its fixed frame (issue details, page numbers, footer) and every new CS5 document (the nine slice outputs, the four pack outputs) use the export language. Translating the long case-file report template into keys is a separate piece of work.
- **Slice screens.**
  - **What exists:** the slices are services, records and issued documents. Their existing studios are the entry points (sidebar, Professional Jobs, case tools, ⌘K via `StudioCaseLaunch`).
  - **What is missing:** none of the studios yet has controls for the new fields:
    - scheme picker and save-and-advance form;
    - process events;
    - pairing and reversal from an exception row;
    - referral origin and search kinds;
    - reply → paragraph view;
    - archival form;
    - outstanding-search links;
    - waiting state and packet.
  - **Also missing:**
    - Professional Jobs' completion line reads job results, not these slice records;
    - the CS4 procedure panel has no "Issue…" button for the pack outputs yet.
- **Investigator slice.** The enquiry stores the contradiction's id; it does not check that the id exists in the contradiction table.
- **Indic PDF text.** PDFKit-based copy, search and Preview text drop Devanagari conjuncts and vowel signs. The characters are present only as Core Text's ActualText; readers that honour ActualText, such as Acrobat, return them. CJK extracts correctly.
- **Re-running `scripts/generate_wc_job_definitions.py`** rewrites the tracked matrix from scratch and drops the four CS5 columns. Re-add them, or teach the generator to keep extra columns.
- **Earlier runs.** Outputs recorded before CS5 have no issuance record. They still verify by digest.

## Commits

- `661eeebb` CS5 §6 ran / produced / reviewed
- `46b2362c` CS5 §7 frozen exports
- `182cad24` CS5 §5 nine persona slices
- `fd88d684` CS5 D procedure-pack outputs
- `da46bce0` CS5 help
- this result and the tracked matrix

## CS5b — on screen (2026-12-11)

CS5's "Not done" list, made reachable and usable on screen. Branch `investigations-next`, from `f3ccfdda`.

### What is on screen now, per persona

All nine open from the case's **"Your outputs"** row. That row appears in Found in the documents and in Log & exports; the profession's own record is listed first. Each one also opens from its job card on **Professional Jobs** ("Open the case's work").

The eight slice sheets are also reached from the studio's header (**PersonaSliceLaunchMenu**). It lists the open cases. A studio draft opens as the case's record through its CS5 adapter. The researcher and genealogist studios also show it on their list screen.

Each slice sheet (`UI/PersonaSliceViews.swift`, `UI/PersonaSliceEditors.swift`) has the same frame:
- the case's saved works of that kind, with **New**;
- the slice editor;
- **Still open** or **Exceptions to reconcile**: what holds the work open;
- **Decisions**: decided by, recorded by and evidence of authority, kept apart;
- **Save**: needs work rights;
- **Record decision**: needs review rights;
- **Issue…**: Word or PDF through `CaseIssueSheet`, then `PersonaWorkStore.issue`. It needs export rights. It saves first, so the issued file is of the saved content. A retry returns the output already recorded.

| Persona | Where | What the screen holds and does |
|---|---|---|
| Investigator | Procedure panel ("Investigation plan…" in Your outputs; the `inv.contradiction-gap` job card) | Open a line of enquiry **from a contradiction** of the case (both accounts prefill the question and the competing account), marked "Opened from a contradiction". Child actions as before. **Request a record** on each action: link an existing request, or make one with its expected items and link it. A partial return shows the items still missing. Accept / Send back with a review note. |
| Lawyer | Privilege review | The review scheme comes from the case's country. The review queue sits on the left. The document's excerpt sits beside classification, reason and "Flag for further review". Each attachment has its own classification and reason. "Withhold … from the outgoing copy" applies per recipient. "Check the outgoing redacted copy" (validated / FAILED). **Save and next** calls `classifyAndAdvance` and saves. |
| HR / Compliance | Workplace process | Standard of proof. Each allegation has its response state and its own outcome and reasons; it cannot be decided before it is put to the respondent. Report recipient, hearing decision and appeal review are **separate events** with "Recorded by" and evidence of authority. Distinct people and authority are refused by the record's own rules. Local terms are bound only when the meanings match. |
| Forensic accountant | Tracing schedule | Amount as written, exact value per currency, source, a "Paired or reversed" column, and "Pairing expected". **Exception rows** (unreadable, unstated currency, bare dollar, unpaired) offer: **Open source** (the case document when the line cites one, otherwise the recorded reference), **Pair with…**, **Reversal of…**, and the currency the source states. Totals by currency are recalculated after each step. An approved review is invalidated by a change, and the screen says so. |
| Insurance SIU | SIU referral file | Labelled referral fields: claim, date, handler, external report, scope, response. Searches by kind: local records; supplied external report; authorised external search, which needs its authority. Prior claims show as indicators for review until explained. Disposition uses the scheme's own words. **Close the SIU investigation** leaves the claim status, recorded once as the claims system reports it, untouched. |
| Journalist | Story fact-check | Replies quoted word for word. **Choose a reply → the paragraphs it affects**, each claim with its own verification state; the answered claim is marked. Story paragraphs with their claims and sources. Sources with agreed attribution and how print may name them. Issue… offers the internal memo and the **approved public copy**. The public copy is refused before approval, and refused if it would name a protected source. |
| Researcher / historian | Archival sources | Repository, shelf mark and folio. The transcription sits beside the interpretation. Uncertain readings with alternatives and a note. Citation. The note says there is no screening or GRADE duty. The systematic-review studio is untouched. |
| Genealogist | Research question and proof | Research question. Research log with **Found nothing**: a negative search is logged with its scope. Events as transcribed (date and place as written, jurisdiction at the time, reading). **Outstanding searches raised from a candidate, an event (picked) or a source (picked)**, with done ticks. Parentage conflicts with their resolution. |
| Individual / family | My file | Organisation and what I asked for. **Record what I sent**. **They acknowledged it**: the reference and promised date put the file in "Waiting for their reply". Their status is kept apart from **what actually happened for me**. Papers, with "In this packet" ticks; only ticked papers go into the shared packet. |

### Professional Jobs reads the slice records

- **Standing.** `PersonaWorkStanding` (`PersonaSlices/PersonaSliceStanding.swift`) states what holds each slice open, in its own words.
- **Snapshot.** `PersonaWorkStore.snapshots(caseID:)` reads the newest saved work of each slice: work id, revision, open items and latest decision. It calls the read policy.
- **Investigator.** `PersonaWorkSnapshot.investigator` reads the newest enquiry in the register that was opened from a contradiction.
- **Resolver.** `JobCompletionResolver.resolveSlice` gives one of these states:
  - **Draft …** (revision n);
  - **Needs: …**, a new state, while steps are open (a reply awaited, an allegation not decided, outstanding searches …);
  - **Needs reconciliation**, for a schedule's exceptions;
  - **Blocked**, while the latest decision returns or refuses the work;
  - **Reviewed … by …**, only after an approving decision with nothing left open.
  
  Work belonging to another job or another case never counts.
- **Fallback.** `PersonaJobsModel.completion` uses this first and falls back to the job results ("Ready to prepare …" when nothing is saved).

### Procedure panel (CS4)

- **Documents of this procedure.** The pack's declared outputs (India: chronology and dates schedule; England and Wales: enquiry register and decision log) each have **Issue…** (Word or PDF). Issue goes through `CaseIssueSheet`, a save panel and `ProcedureOutputService.issue`, the frozen path. The receipt summary is shown.
- **Withdraw…** and **Reopen enquiry…** open a sheet that asks for the reason. No fixed reason is recorded any more; the keys `procedure.withdraw.reason` and `procedure.ew.reopen.reason` were retired.

### Generator

- `scripts/generate_wc_job_definitions.py` now keeps the tracked matrix's later columns, the four CS5 columns, by stable job id.
- Re-running it left `WCJobDefinitionsData.swift` and the tracked CSV byte-identical. It also preserved the edits below.

### Tracked matrix

- **Nine slice rows** (the eight slice jobs and `inv.contradiction-gap`):
  - **CS5 status:** "implemented (CS5 vertical slice + completion rule), on screen (render-tested, CS5b) · automated test passed · issued output inspected · not UI verified (nobody has walked it) · no practitioner review, no signed build".
  - **CS5 test:** gains `PersonaSliceScreenTests`.
- **The other 159 rows** are unchanged.

### Tests

**New suite:** PersonaSliceScreenTests, 11 tests, all passed:
- eight slice pictures;
- the procedure panel picture;
- completion read from the slice record (Ready, Needs, Draft, Blocked, Reviewed; reconciliation; another case; the investigator);
- the entry points.

**Final runs (all passed):**

| Suite | Passed | Suite | Passed |
|---|---:|---|---:|
| PersonaSliceTests | 9 | PersonaSliceScreenTests | 11 |
| JobCompletionTests | 4 | CaseIssuanceTests | 4 |
| ProcedureOutputTests | 2 | ProcedurePilotTests | 12 |
| ProcedurePackTests | 10 | CaseContextTests | 20 |
| LocalizationCatalogueTests | 4 | LocalizationConceptTests | 5 |
| SmartMapS9Tests | 13 | LovableProgramTests | 31 |
| HelpRegistryTests | 13 | PersonaWalkCaseTests | 11 |
| PersonaWalkEverydayTests | 14 | PersonaWalkEvidenceTests | 6 |
| PersonaWalkShellTests | 14 | LawyerPersonaAcceptanceTests | 7 |
| JournalistPersonaAcceptanceTests | 6 | IndividualPersonaAcceptanceTests | 7 |
| ResearcherPersonaAcceptanceTests | 7 | PersonaAcceptanceInvestigatorTests | 6 |
| CustomProtocolStudioTests | 4 | StudioRecordRepositoryTests | 9 |
| StudioEvidenceResolverTests | 5 | EaseFixesBTests | 10 |
| PersonaJobsModelTests | 5 | JobResultWorkflowTests | 4 |
| JobProgressTests | 4 | WCJobDefinitionTests | 175 |

**Other checks:**
- `bash ci/guards/run-all.sh` ends "All architecture guards clean".
- The model-name grep finds the 25 earlier hits and no new ones.
- `l10n.py merge` and `check`: 0 problems.

### Translations

- **New strings.** 251 new `CaseContext` strings, all machine drafts in de, es, fr, hi, it, ja, ko, pt-BR, zh-Hans and zh-Hant. The files' `_meta` says `needs_review`.
- **Screen labels.** Strings made only of data use `Text(verbatim:)`, so Xcode adds no format-only keys to `Localizable`.

### Help

- New topic `task-profession-work`.
- `docs/USER_MANUAL.md` and `docs/HELP_COVERAGE_MATRIX.md` were regenerated from the test console.

### Evidence

- The pictures and an honest README are in `docs/evidence/persona-slices-2026-12-11/`.
- The agent looked at each picture. Seven layout problems were fixed:
  - labels for filled fields;
  - HR's outcome shown before an allegation was put;
  - "Recorded by" and "Decided by" labels;
  - reversals invisible in the schedule;
  - a cut-off placeholder;
  - the journalist's reply form placed before the affected paragraphs.

### Decisions

- **Placement.** The slices open as a sheet from existing places: Your outputs, the job card and the studio header. They are not new sidebar destinations, so the surface counts are unchanged (LovableProgramTests.l2SurfaceCounts passes).
- **Investigator.** The investigator's slice stays in the procedure panel and gains the missing controls there, rather than getting a second screen.
- **Claim status.** The SIU claim status is the record's read-only `let`. If it is empty, the screen records it once ("Record as reported") by remaking the record with the same id.
- **Revision numbers.** A quick second save is merged into the same revision by the studio store's interval rule, so the revision number shown is the store's, not a per-click count.

### Honest limits (CS5b)

- **Nobody has walked these screens.**
  - No GUI walk, VoiceOver pass, larger text sizes or other languages on screen.
  - No practitioner review.
  - No signed build.
  - The matrix says "render-tested", never "UI verified".
- **Forensic "Open source".** It opens the case document only for a line that cites a source version. The adapter's and the hand-added lines carry a text reference, which is shown but cannot be opened. Linking a line to a case document from the schedule is not built.
- **No per-case slice links.** The studio launch menu lists every open case; it does not filter to the draft's bound case.
- **Single-sheet layout.** The slice sheets are one scrolling column per slice. The workspace spec's list / selected record / inspector layout and the narrow-width push are CS6 work.
- **Contradiction picker.** The enquiry picker lists contradictions inside the case's scope (up to 200). The enquiry still stores the id without checking it against the contradiction table, as in CS5.
- **Procedure panel default name.** The panel's "Responsible person" default still comes from Settings. In the off-screen picture that is the account name of the Mac that drew it.

### Commits

- `f8a5821e` CS5b on screen: the slice screens, the entry points, the completion line read from the slice records, and the procedure panel's Issue… and asked-for reasons; the translations; PersonaSliceScreenTests.
- `179631e6` CS5b generator.
- `17bdbaca` CS5b help.
- `117acb8c` CS5b evidence.
- This section and the tracked matrix.

## CS5 follow-ups (2026-12-12)

The CS5b limits below were closed on `investigations-next` in `d1714e99`, and the report's remaining sections in `1b7e1983`.

- **Forensic "Open source".** A schedule line with only a written reference now has **Link to a document…** (the case's
  current documents). `ForensicScheduleRecord.linkSource` ties the line to one of them and refuses any other document.
  The source as written is kept, and Open source then opens the document.
- **Per-case slice links.** `PersonaSliceLaunchMenu` takes the studio draft's bound case at all six launch sites and
  offers only that case's work. An unbound draft still lists every open case.
- **Contradiction check.** `openEnquiry(fromContradiction:)` refuses a contradiction that is not recorded, or whose
  documents are not in the case's scope. The check runs before anything is written
  (`CaseProcedureError.contradictionNotInCase`).
- **Procedure panel default name.** "Responsible person" starts from the case's recorded owner, else the name set in
  Settings, else empty. It is never the Mac's account name.
- **The general case-file report's body.** Issued in another language, its remaining sections are in that language too:
  money, approvals, what the app could read, names found, supplied-report points, the identifiers appendix, the zone
  line, the chronology notes and the enum labels. Still English: citation place words ("p. 4"), an evidence request's
  progress line, the draft/stamp banners and the latest intake batch's own line.
- **Tests:** `CS5FollowUpTests` (4) and `ExportLanguageSectionsTests` (2), plus the touching suites. Machine translations
  (`needs_review`). Nothing walked on screen.
