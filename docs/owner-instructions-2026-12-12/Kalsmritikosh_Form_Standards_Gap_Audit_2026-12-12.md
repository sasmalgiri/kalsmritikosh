# Kalsmritikosh • Forms and report formats across nine professions

**Review date** 12 December 2026  |  **Branch** investigations-next  |  [Source snapshot a8855e3ca](https://github.com/sasmalgiri/kalsmritikosh/commit/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d)

## Decision for the product owner

Prioritise correctness at issuance and the contents of each outgoing document. The app has specialised working records. Important details can still disappear between the full studio, the newer case-linked editor and the document sent to a recipient. A form may look complete while a reader cannot verify the total, evaluate a withheld document or follow the reasoning behind a conclusion.

Choose the output by **purpose → intended recipient → applicable jurisdiction and assignment → edition → language and paper**. Each output needs its own definition of completeness. A working note may be partial. A signed opinion, sworn certificate, public story or external referral needs its own controls and, when relevant, a recipient’s prescribed format.

### What changed since the earlier assessment

- The generated coverage register lists **34 assignment types across the nine active personas**, excluding two retired Content Creator entries. Three assignment types have a pilot pack: policing investigations and internal investigations in England and Wales, plus litigation in India. That leaves **31 assignment types on the general workflow in every country**. Form-specific choices can exist outside these packs. The country register records **zero practitioner-validated combinations**. [Coverage register](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/localization/COUNTRY_WORKFLOW_COVERAGE.md)
- The packs produce four specialised outputs: Indian hearings and orders chronology, Indian dates schedule, England-and-Wales enquiry register and decision log. The case issuance service records recipient, language, template version and paper. The source distinguishes supplied, calculated and confirmed dates. Keep those distinctions. [Procedure outputs](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/ProcedureOutputs.swift) · [Issuance settings](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseIssuance.swift)
- The project records nine principal job paths with tested work products and inspected outputs. It describes the other 159 jobs as having completion checks while their underlying professional tasks were outside that re-verification. These figures represent verification scope, not 159 missing forms. [Implementation evidence](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/owner-instructions-2026-12-10/CS5_RESULT.md)
- The current translation inventory reports 14,601 translatable keys populated in each additional locale. Non-English copy remains machine-drafted. A locked Mac prevented the recorded 12 December live walkthrough. The team reviewed 32 off-screen renders across four languages. That evidence does not establish final document accuracy or usability on a signed build. [Language inventory](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/localization/COVERAGE.md) · [GUI evidence](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/evidence/gui-walk-2026-12-12/RESULT.md)

### How to interpret the benchmarks

The comparisons use public rules and published professional guidance. A statute, court direction or regulator’s form applies within its stated scope. An Acas template, newsroom code, professional proof standard and consumer example serve different purposes. Use the jurisdiction and intended use before applying a control. A suggested field below is a product recommendation unless the linked authority requires it. This is a source audit of current renderers, models and recorded test results. I did not execute the signed Mac app, independently reproduce its automated test results, submit forms, or inspect every issued artifact. Findings about omitted fields are scoped to the named route.

## A. Correctness defects to address before expanding forms

| Priority and finding | Change to make | Regression test |
|---|---|---|
| **P0 · A changed issue can look like a retry.** The persona work store builds a lookup from work identity, content digest, template/version, language and format. The lookup omits recipient and paper. A hit returns the existing output ID before preparing a new file. | Give a deliberate new issue its own identity. Deduplicate an actual retry by request ID and immutable configuration, including audience, named recipient, procedure/context revision, paper, template, language, source set and redactions. Recheck eligibility. Offer a separate action for saving a verified copy again. | Issue one PDF to A on A4, then to B on Letter using the same saved work. Require the second file, correct manifest and a separate issuance record. Repeat the identical second request under the same retry ID. Confirm one logical second issuance. |
| **P0 · Schedule and totals disagree.** The exception banner promises all exceptions are excluded. The totals filter explicitly permits the unpaired exception. | Define which subtotal includes unmatched entries. Give every line an inclusion flag and explanation. Generate the banner and totals from the same classification. Show an unresolved subtotal separately when relevant. | Combine a verified 100 with an unpaired 25 in the same currency. The reader can tell whether the selected total is 100 or 125 and reconcile the difference exactly. |
| **P0 · Reversals can remove unequal movements.** The inspected resolver checks that the original exists. Totals drop both the reversal and original. The method does not establish equal amount, currency, direction or a full reversal. | Distinguish full and partial reversal. Require a distinct, eligible original, reconcile signed amount and currency, reject cross-currency cancellation without explicit treatment, and retain outstanding balances. Invalidate the affected approval. | A 100 payment and a 30 refund leave 70 under the fixture’s net-outflow convention. Reject a self-reference. Flag a USD payment paired with a EUR reversal. Prevent one reversal being counted twice. |
| **P0 · The schedule prints every interpreted value and total at two decimals.** The money reader already has currency-specific precision. | Use the shared currency precision at rendering. Preserve source text, exact interpreted values and declared rounding policy. | KWD 1.001 + KWD 2.002 must display as KWD 3.003 in a three-decimal schedule across Markdown, PDF and Word. Test JPY and INR too. |
| **P0 · A rendering failure could produce a document containing only issuance information.** The UI preflights a render, then suppresses a later error by supplying an empty string. The output service appends an issuance block. | Propagate final rendering errors. Validate the business content before appending metadata and writing, and preserve the draft on refusal. | Force the final render to throw after a successful preview. Expect a visible reason and no written receipt or empty-body deliverable. |
| **P1 · Source references require a round-trip test.** The pack output path supplies an empty structured citations array and the persona issue call can use an empty default. A displayed source reference alone cannot prove that every cited item is present in the release manifest. | Resolve each source-backed field to its version and locator, distinguish manually supplied references, and test the complete manifest through revocation and reissue. | Restrict one source after preview. Confirm all affected routes recheck access, explain a refusal or regenerate a permitted version, and preserve prior receipts. |

**Source locations** — [Reuse key](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/PersonaWorkStore.swift#L175) · [Receipt lookup](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseOutputService.swift#L1239) · [Totals and reversals](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/ForensicSchedule.swift#L87) · [Currency formatting](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/ForensicSchedule.swift#L137) · [Kuwaiti currency unit](https://www.cbk.gov.kw/en/legislation-and-regulation/cbk-law/chapter-one) · [Final render](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/PersonaSliceViews.swift#L537) · [Issue block](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseOutputService.swift#L1186) · [Procedure document citations](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/ProcedureOutputs.swift#L116)

## B. What each recipient still needs

### 1. Investigator — action return, exhibit schedule and decision record

**Current output.** The England-and-Wales register prints the enquiry, reason, responsible person, open count and action titles, stages, assignees and missing items. Its decision log is a separate output. That is useful for an overview. The register formatter leaves out the durable action reference on each printed action, its allocation and return history, and the actual return narrative.

**Required product change.** Offer a compact overview and a detailed action-return annex. Give every action a stable printed reference linked to its parent enquiry, dates, assigned investigator, instructions, work performed, result, exhibit references, missing material, reviewer, return for revision and final disposition. Let the user move from an annex reference back to its source. Keep management decisions and their rationale separate from individual actions. Use the major-incident benchmark only for relevant police assignments. For an internal investigation supply a mandate, evidence basis, limitations, findings, remedial owner and follow-up.

**Test.** Give two actions the same title, return one twice, and leave a requested item outstanding. A reviewer using only the PDF must identify the complete history of each action and the still-open enquiry.

[Register renderer](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/ProcedureOutputs.swift#L74) · [NPCC major incident procedures, action management](https://library.college.police.uk/docs/NPCC/MIRSAP_V1_Nov_2021.pdf#page=44) · [ISO/TS 37008 overview for internal investigations](https://www.iso.org/standard/74094.html)

### 2. Lawyer — privilege log, court record and electronic-evidence certificate

**Current output.** The full privilege studio collects document date, type, author, recipients, CC and Bates/control reference. The newer review route prints document name, classification, reason, recipients, attachment handling and redaction result. The saved-log adapter maps the Bates number or type to the document name and copies the description and recipients, but omits separate author, date and CC fields. The Indian pilot currently offers chronology and dates.

**Required product change.** Preserve original metadata through the adapter. Provide configurable columns for control number, date, document type, author and role, permitted recipient details, neutral description, basis, disposition and related documents. Support matter-specific agreed categories. The US Rule 26 benchmark requires enough information to assess the claim while protecting its substance. It does not prescribe a single universal spreadsheet.

**India-specific output.** When applicable, offer a separate, edition-controlled electronic-record certificate worksheet based on the schedule to section 63 of the Bharatiya Sakshya Adhiniyam. Respect Part A and Part B responsibilities, device/source details, prescribed declarations, hash details, enclosed hash report and signatures. Record who supplied and signed each part. An app-generated export receipt verifies a different operation. Keep a partially prepared worksheet clearly marked as a draft.

**Test.** Migrate an email and two attachments, one restricted. Reconcile every retained or suppressed field to the source log. An incomplete Indian certificate cannot be labelled executed on the strength of a checksum.

[Full privilege log](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PrivilegeLog.swift) · [Review adapter](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/LawyerPrivilegeReview.swift#L124) · [Rule 26(b)(5)](https://www.law.cornell.edu/rules/frcp/rule_26) · [India Code, section 63 and Schedule](https://www.indiacode.nic.in/indiacode/bitstream/123456789/20063/1/aa202347.pdf#page=52)

### 3. HR / Compliance — investigation report and restricted process history

**Current output.** The full workplace studio has mandate, parties, method, evidence, credibility, findings, recommendations and fairness sections. The case-linked outcome report lists allegations, outcome, reasoning, local terms and events. Its event model stores a timestamp but that event loop prints names and summaries without the event date. Its recorded standard and individual response states are not explicit fields in that shorter renderer.

**Required product change.** Provide a complete investigation report, a recipient-filtered outcome summary and a separate dated hearing/appeal record. Include established facts, facts still unestablished, mitigating circumstances, evidence references and respondent treatment. Only include recommendations when authorized. Make assignment of decision-makers configurable to procedure, with documented independence and any permitted exceptions.

**Test.** Two allegations, one unresolved fact and an appeal. The investigator’s report remains frozen when the appeal arrives. The restricted process record shows who did what and when. The employee-facing version excludes unrelated witness details.

[Full studio](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/WorkplaceInvestigation.swift) · [Outcome renderer](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/WorkplaceProcess.swift#L126) · [Acas report template](https://www.acas.org.uk/investigation-plan-and-report-templates) · [Acas report contents](https://www.acas.org.uk/investigations-for-discipline-and-grievance-step-by-step/step-6-what-happens-after-an-investigation)

### 4. Forensic Accountant — reconciled workpaper and expert opinion

**Current output.** The detailed engagement includes qualifications, materials, method, reconciliation, findings, opinion and limitations. The shorter schedule has date, payee, raw amount, value and source. Pairing and reversal references are available to the model but absent from the printed table. The author name printed after “Signed” needs a separate attestation check.

**Required product change.** Add schedule number, row ID, accounts, debit/credit direction, matching or reversal reference, inclusion basis, source page, reconciliation difference and preparer/reviewer sign-off. Tie each opinion to its exhibits. Create a separate expert-report route where commissioned. For an England-and-Wales civil Part 35 engagement, support the applicable instructions, knowledge and assumptions, contributors, range of opinions where relevant, qualifications to the opinion, duty declaration and prescribed statement of truth. Present actual signing status separately from a typed name.

**Test.** An external reviewer reconstructs each total using only the schedule and cited records. Correcting a reversal invalidates the associated review. An ordinary internal workpaper carries no automatic expert declaration.

[Expert report](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/ForensicEngagement.swift) · [Schedule](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/ForensicSchedule.swift#L113) · [England and Wales Practice Direction 35, section 3](https://www.justice.gov.uk/courts/procedure-rules/civil/rules/part35/pd_part35)

### 5. Insurance Special Investigations Unit — insurer report and regulator submission

**Current output.** The full studio has the loss chronology, actions, discrepancies and contrary facts. The newer record distinguishes local searches, supplied reports and authorized external searches. It also separates the investigation from claim disposition. The choice between a US and general scheme is too broad to establish readiness for a particular regulator.

**Required product change.** Support a distinct return-to-handler document and a jurisdiction-specific submission worksheet. In a California eFD-1 workflow map the regulator’s current questions, including alleged misrepresentation, attributed person and material effect, to supported answers. Show the source of the allegation, competing explanation, evidence index, reporting contact, review date and any electronic filing acknowledgment. Treat deadlines as jurisdiction-specific and versioned. Log filing only when its occurrence is evidenced.

**Test.** An explained duplicate invoice closes an indicator. A different unresolved indicator survives in the referral worksheet. The official submission remains pending until its confirmation is recorded.

[SIU studio](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/SIUReferral.swift) · [Referral record](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/SIUReferralRecord.swift) · [California Department of Insurance eFD-1 portal](https://cdiapps.insurance.ca.gov/crims)

### 6. Journalist — source memo, approved copy and public correction

**Current output.** The app already produces an internal memo and an editor-approved public version with protected-name checks. A reply can be traced to affected paragraphs. The public copy generator adds attribution after paragraphs. No dedicated publication correction notice or syndication follow-up appears in this reviewed pair of renderers.

**Required product change.** Add a corrections document linked to an exact published revision. Record outlet, URL or edition, original publication time, affected claim, original and corrected wording, grounds, approving editor, correction time and affected channels. Let the editor control attribution phrasing and placement. Use separate permissions for private source identity, public attribution and publishable content. Respect outlet policy for corrections, clarifications, updates and withdrawals.

**Test.** A late reply reverses one claim. Reopen it, retain prior publication history and issue a corrected story plus public notice. Verify body, title, filename, attachments and metadata for protected identities.

[Internal and public outputs](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/FactCheckStory.swift#L91) · [Reuters standards on accuracy, sourcing and corrections](https://reutersagency.com/about/standards-values/)

### 7. Researcher / Historian — archival citation and systematic-review reporting

**Current output.** The newer archival route records repository, shelf mark, folio, transcription, uncertainty, citation and interpretation. The review studio supports searches, screening, study extraction and outcome certainty. Those are separate strengths. An archive-specific locator and a complete reporting checklist have different requirements.

**Required product change.** For archival work, allow structured collection, series, box, folder, item, creator, date, repository, digital locator and access conditions when relevant. Preserve verbatim text and editorial interventions separately. For a systematic review, offer a PRISMA 2020 checklist with report locations and supporting material for applicable items, including risk of bias, synthesis, registration and amendments, competing interests, support and availability of data or code. Use reporting guidance appropriate to the study type. Do not impose systematic-review obligations on historians.

**Test.** A second researcher locates the folio from the export. A review with a completed flow diagram but missing disclosure information still shows the applicable checklist gaps.

[Archival route](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/ResearchRoutes.swift) · [Systematic review studio](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaDeliverables2.swift) · [US National Archives citation guide](https://www.archives.gov/files/publications/general-info-leaflets/17-citing-records.pdf) · [PRISMA 2020 checklist](https://www.prisma-statement.org/prisma-2020-checklist)

### 8. Genealogist — progress report versus proof argument

**Current output.** The proof studio has analysis, conflict resolution, a conclusion and a citations-complete flag. The newer case-linked file records events, historical places, searches and parentage conflicts. Its heading becomes “Proof argument” when open conflicts and pending searches are both empty. The reviewed heading condition does not require a written conclusion, adequate search rationale or citation coverage. It also identifies some unsuccessful searches by an English “no ” prefix.

**Required product change.** Base the heading on the actual work product. Require the author to document the scope and adequacy of research, source citations for material assertions, correlation, resolution of conflicts and a reasoned conclusion. Give unsuccessful searches a structured result code with collection coverage. Use the same logic in the editor, status summary and output.

**Test.** A new empty case with zero outstanding searches stays a draft. A Hindi negative search is correctly classified. An unresolved parentage conflict yields a progress report. A final proof document contains the conclusion and all citations needed to reconstruct it.

[Proof heading](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/ResearchRoutes.swift#L156) · [Open-item logic](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/PersonaSliceStanding.swift#L71) · [Board for Certification of Genealogists, Genealogical Proof Standard](https://www.bcgcertification.org/ethics-standards)

### 9. Individual / Family — complaint letter, proof of submission and family records

**Current output.** The original dispute file provides a chronology, evidence list and remedy. The newer record captures papers sent, acknowledgment, promised reply and actual outcome. Its packet renderer lists document names. A listed document needs an independently checked enclosure when the user chooses to send a complete package.

**Required product change.** Offer a ready-to-send letter with recipient, date, contact details, order or policy number, product/date/amount when relevant, issue, requested remedy, response date and verified attachment index. Provide the private tracking record separately. For family binders, show last review date, intended recipient, emergency contact and pointers to originals. Make the selected recipient’s preview explicit.

**Test.** Generate a refund letter with two selected enclosures, one missing. Flag the missing item and reconcile the final index. A portal’s closure must leave an unpaid refund outstanding. Exclude unrelated family documents.

[Dispute file](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/DisputeFile.swift) · [Personal packet](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/PersonaSlices/ResearchRoutes.swift#L260) · [FTC model complaint letter](https://consumer.ftc.gov/articles/sample-customer-complaint-letter) · [India National Consumer Helpline](https://consumerhelpline.gov.in/)

## C. Document design and acceptance across all nine

| Area | What to require at release |
|---|---|
| Form identity | The template registry carries stable ID, purpose, recipient type, edition, country/subdivision, authority, effective period, reviewed status and link to the controlling source. Clearly distinguish house format, pilot template and prescribed external form. |
| Field handling | For each material field track source, locator, author, uncertainty and whether it is supplied, derived, translated or approved. Distinguish unknown, unavailable, withheld and inapplicable. Preserve official terms and identifiers alongside translated explanations. |
| Draft, review and issue | Distinguish author, reviewer, recorder of an external decision, signer and recipient. A reviewed draft, a generated file and an acknowledged filing are separate events. Keep an amendment linked to the exact preceding version. |
| Page design | Case reports already support Word tables with repeated headers and PDF column layout with a label/value fallback. For a required fixed layout, use an approved template that preserves column order and page geometry. Test long names, tables spanning pages, repeating row IDs, page x of y, signature blocks, attachment indexes and avoiding orphan headings. |
| Multilingual output | Verify visible glyphs, copy/paste, text search, extraction and redaction separately. The project reports dropped Hindi conjuncts and vowel signs with PDFKit extraction. Compare with a second reader and the source. Record the precise supported reader and output, especially when a recipient searches PDFs. |
| Audience controls | Preview the actual outgoing package. Compare approved and public versions and inspect filenames, document properties, attachments, headers, footers and hidden text. Confirm rejected releases leave a recoverable draft. |
| Recipient acceptance | Have a practising recipient complete one representative task using only the issued file. Record template/version, jurisdiction, instrument, language, paper, reader, test date and failure details. Pilot status ends only after the relevant review is recorded. |

[PDF and Word renderer](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseReportDocuments.swift) · [Reported extraction limits](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/owner-instructions-2026-12-10/CS5_RESULT.md) · [Report cover](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseReportCover.swift)

## D. Build order

1. **Output integrity.** Resolve the reissue key, totals, reversal validation, precision and final rendering failure. Add tests that inspect the final file and manifest. Keep earlier receipts verifiable.
2. **Template parity.** Compare the same source record through the original studio, case-linked editor and print/export path. Define which fields are required, optional, restricted or deliberately omitted for each audience. Start with the privilege log, workplace report and genealogy proof.
3. **High-consequence destinations.** Add or validate prescribed outputs for actual target users. India’s electronic-record worksheet, the England-and-Wales expert report and California’s referral worksheet are jurisdiction-specific examples. The release order should follow the intended market.
4. **Professional sign-off.** Test all nine route families on the signed build. Capture the completed input, rendered file, failure scenario, reviewer’s observations and corrected reissue. Carry forward the 168-job register separately and record which jobs actually generate forms.

**Coverage judgment.** A single percentage would mix entry forms, working schedules, reports and prescribed submissions. The defensible scorecard is one row per template × jurisdiction × edition × audience, with separate columns for fields, behaviour, output fidelity, signed-build evidence and professional acceptance.
