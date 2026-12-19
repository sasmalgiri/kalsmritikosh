# Kalsmritikosh | Investigations Made Easy

**Product and engineering review · 12 December 2026**  
Reviewed [investigations-next at a8855e3c](https://github.com/sasmalgiri/kalsmritikosh/tree/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d) for macOS. This is a standalone review of day-to-day investigative work. It covers the experience beyond professional forms. It makes no changes to the app.

**Decision** — Put the next release effort into keeping the user in the right case, keeping the evidence current and taking the user directly to the next useful check. A new user should be able to explain what they know, show the source, name what could change their mind and act on it without learning the navigation structure.

The current build already has question-first intake, case-scoped Ask, a map, lines of enquiry, requests, changed evidence, return briefings, review and report previews. Reuse these. The recommendations below come from the current source, repository evaluations and saved UI renders. I did not run the Mac app. A code path establishes what the implementation does. A risk needs a reproduction test. The targets below are proposals unless identified as existing project targets.

## 1. Start with the failures that can change the answer

### E01 · P0 · Keep case searches inside the case

**Observed in code.** The embedded question sheet passes an explicit case. Its “Open in Search” button opens the full Search area. If an active case is missing or unreadable, that area can reset to the whole library and hand a pending search to it. An error label can warn the user. A person following a case question could still get material from elsewhere. This is a scope change in the interface. No actual disclosure or upload was demonstrated.

**Change.** Carry the intended case ID and query through navigation. On failure, retain the query without submitting it, show the case name if safe and offer **Retry**, **Choose case** or **Search whole library**. Require an explicit choice before widening. Preserve normal library search when deliberately launched without a case.

**Pass.** Put the same supplier in cases A and B, with a unique amount only in B. Start in A. Simulate a failed read, missing case and case switch during loading. Neither Find nor Ask may show B’s amount, prior answers or suggestions until the person deliberately changes scope. Cover keyboard and menu routes.

[Case handoff](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L820-L835) · [Search fallback and pending query](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/NavigationAreas.swift#L249-L312) · [Intended scope behavior](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/NavigationMap.swift#L395-L421)

### E02 · P0 · Keep people, dates and draft reports current

**Static risk.** Adding documents calls the case reload routine. That routine reads extracted names and events only when the stored facts are empty. The People list, document dates and report can reuse an earlier result in the same window. A later privilege change also calls reload. The app has separate export checks. This finding does not establish that protected material was exported.

**Change.** Associate derived facts with the case’s permitted source versions, reading revisions and access decisions. Discard outdated asynchronous results. Refresh affected records on add, replacement, exclusion, correction and privilege change. Immediately hide any material that is no longer permitted. Show **Updating** or **Couldn’t refresh** until fresh data is available. Keep the prior issued copy unchanged.

**Pass.** Open a case with one named person. Add a document naming a second person and a new date. Without reopening the case, compare People, chronology and report preview. Restrict the second source and repeat. Repeat with an earlier slow read finishing last. Check the exported artifact against the current permitted sources.

[Load condition](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L166-L185) · [Import reload](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L424-L446) · [People](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L1782-L1799) · [Chronology](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L2430-L2436) · [Report composition](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseFileDocuments.swift#L508-L518)

### E03 · P0 · Distinguish “nothing outstanding” from “couldn’t check”

**Observed in code.** Requests and undecided results start as empty or zero. Several refresh failures, including the reference check, are logged without changing the corresponding displayed data to unavailable. The overview can therefore retain a default or an earlier count. The custody and return-brief paths already handle failure more explicitly.

**Change.** Use the same visible states across requests, results, references and money. Distinguish loading, current, incomplete, unavailable and previous data with its timestamp. Show **Retry** beside the affected count. Allow drafting with a clear limitation. Require a successful check before stating that all relevant work is complete.

**Pass.** Force each read to fail first on launch and then after a successful read. No false zero, no old count presented as current, no unqualified all-clear. Recovery must update the overview and any draft based on it.

[Counts and refresh](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L114-L148) · [Custody, references and money](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L154-L185) · [Existing return-brief pattern](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseBriefs.swift#L866-L888)

### E04 · P0 · Show the calculation behind a consequential answer

**Measured in a stored evaluation.** The offline replay after fixes scored **103 of 106** correct, including appropriate “not stated” answers. Two were partial and one confidently wrong. The remaining error was the Vantage Quay deposit balance. This small replay cannot establish current live accuracy across professions or languages.

| Date in the fictional test case | What the statement shows | Difference from €2.4 million in deposits |
|---|---|---|
| 1 September | €2,400,000 opening balance | €0 |
| 30 September | €1,800,000 after a €600,000 payment | €600,000 |
| 31 October | €2,300,000 after a €500,000 receipt on 2 October | €100,000 |

**What the user should see.** “At 31 October the account was €100,000 below the original deposit total. At 30 September it was €600,000 below. The later receipt needs separate verification.” Open each line in the original statement. Keep the source and purpose of the incoming money separate from the balance calculation. A balance difference alone does not establish ultimate loss or culpability.

**Change.** Require an account, currency, comparison basis, date and supported entries before presenting a definitive shortfall. Show separate periods where the question is ambiguous. Where the model conflicts with the arithmetic, withhold its conclusion, show the conflict and let the user inspect the records.

**Pass.** Vary the date, remove October, duplicate the statement, insert an unrelated account and add a reversal. Test on unseen cases as well. Keep the project’s existing blind-run target of at least 98% correct with zero confidently wrong answers.

[Evaluation result](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/evidence/L4_CHECKER_FIXES.md#L31-L36) · [Questions](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/KalsmritikoshTests/AgentReaderEvalTests.swift#L666-L675) · [Statement](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/KalsmritikoshTests/Fixtures/AgentEvalHard/hard-vantage/vantage-bank-statement-client-account-5150.txt) · [Ledger](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/KalsmritikoshTests/Fixtures/AgentEvalHard/hard-vantage/vantage-client-account-ledger.csv)

## 2. Remove the work between finding a problem and fixing it

### E05 · P1 · Make “Next action” open the precise record

The map’s action switches to case sections. Most steps lead to a tab, with special handling for the contradictions list. Some steps already identify the individual request, interview or allegation. The map folds key actions under **Case details** when the workspace is under 900 points high. Users on smaller screens can lose the most useful instruction first.

Keep one compact action visible at every size. Example wording is **Review the missing March statement** with a short reason underneath. Carry the case, record ID, missing item, relevant passage and return location. Open that row and focus the first necessary control. For multiple overdue tasks show a filtered list with the reason for ordering. If another window resolved the issue, say so and refresh. After action, preserve map position and offer the next unresolved item.

**Pass.** In 25 requests with similar titles, one activation from the recommendation selects the correct request and missing item. Repeat at 900 × 720 and 1,100 × 720 using keyboard only and VoiceOver. Back returns to the same context.

[Step generation](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseNextSteps.swift#L40-L84) · [Follow action](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L1363-L1367) · [Compact header](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseMapWorkspaceView.swift#L322-L373) · [Map routing](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseMapWorkspaceView.swift#L489-L496) · [Saved narrow render](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/evidence/workspace-layout-2026-12-11/cs6-workspace-en-narrow.png)

### E06 · P1 · Repair a failed import where the user sees it

The receipt lists files and reasons, then directs people elsewhere for some retries. The overview also lists limitations. Put a remedy beside each file, matched to the actual reason. Offer **Retry reading**, **Choose a clearer copy**, **Request the missing page** or **Record limitation** where appropriate. Preserve the original and distinguish a deliberate exclusion from a technical failure. Never retry an excluded record silently.

**Pass.** Import a duplicate, an unreadable scan and a readable document. Repair only the scan. Update the counts, identify affected answers and offer to recheck them. Keep unrelated decisions intact. Distinguish “no match in the readable material” from “the event did not happen.”

[Import details](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseWorkspaceChrome.swift#L35-L73) · [Overview](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L1385-L1408) · [Existing change-aware enquiries](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Investigate/CaseFile/CaseInquiry.swift#L5-L10)

### E07 · P1 · Let the current assignment drive setup and guidance

The new-case sheet permits a different profession. The picker updates the assignment, while examples, reference labels, initial subject and parts of the intake still read the usual profile. The ordinary next-step generator uses shared rules and a wording layer. Specialist procedures and task screens exist elsewhere. The empty-case prompt promises setup even though a user can select **None — start empty**.

Use a single draft case context throughout setup. Show the question first, then a compact confirmation of profession, assignment, jurisdiction and template. Preview what will be created. When a user changes profession, flag incompatible fields and ask before dropping entered values. Show a relevant professional next check from the live case, with its reason and source. Keep the existing shared checks for access, evidence integrity and deadlines.

**Pass.** With Lawyer as the usual profile, switch a new case to Insurance SIU. The prompt, reference fields, template suggestions and saved record should consistently reflect the claim. Choosing no template must accurately describe the empty start. Existing matters keep their settings.

[Setup](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CasesView.swift#L337-L416) · [Record creation](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CasesView.swift#L505-L535) · [Profession picker](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseContextViews.swift#L38-L54) · [Reference labels](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/App/WorkProfile.swift#L122-L130) · [Next-step wording](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/CaseFileView.swift#L1222-L1239)

### E08 · P1 · Tell users which languages the evidence tools can actually handle

The project lists English plus ten interface variants, with machine-drafted translations pending professional review. Its support matrix describes English-only meaning search, limits on Japanese and Chinese word matching, and extraction tuned for English. The default scan and speech readers use supported Mac preferences. The profession and country matrix lists pilots for Indian litigation and policing or internal investigations in England and Wales. Other combinations use general workflows.

Separate the interface language, evidence language, output language and procedure. Show these as a short status beside the source. Let the user confirm the source language and retry where supported. For a mixed-language case, report which pages and recordings were searchable and provide a route to the original. Preserve source wording and distinguish a translation from a quote.

**Pass.** Use the same Hindi scan and English attachment under two interface languages, plus Japanese and Chinese phrases inside continuous text. Record whether each expected passage was found. A search limitation must be visible before anyone relies on a negative result. Changing menus must leave the case jurisdiction, evidence and decisions untouched.

[Language matrix](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/localization/LANGUAGE_SUPPORT.md#L31-L57) · [Scan defaults](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Ingestion/OCR/VisionOCR.swift#L59-L76) · [Speech defaults](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/Ingestion/ASR/SpeechTranscriber.swift#L129-L136) · [Translation review](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/localization/COVERAGE.md#L1-L7) · [Country coverage](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/localization/COUNTRY_WORKFLOW_COVERAGE.md#L9-L25)

### E09 · P1 · Make uncertain identities easy to check

The project’s four synthetic English recordings yielded only 9 correct name readings out of 16 opportunities with the retained transcriber. That is a small diagnostic sample. The app already provides timecoded replay, speaker assignment and candidate-name review. The map can also set aside a genuine name such as May or Bill.

Offer a short review list for uncertain names, dates, amounts and negations that affect a finding. Jump to the recording or original page. Keep the original, correction, reviewer and affected claims. A shared surname or a similar spelling alone should never confirm a match. Let the reviewer leave an identity unresolved.

**Pass.** Use two people with similar names, a noisy recording and a corrected witness account. Verify that a correction changes the relevant draft and leaves unrelated people separate. Include real, consented recordings before making reliability claims.

[Name measurements](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/evidence/TRANSCRIPTION_L9.md#L51-L75) · [Transcript tools](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/Kalsmritikosh/UI/TranscriptsView.swift#L5-L12) · [Map name handling](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/owner-instructions-2026-12-10/CS6_RESULT.md#L48-L57)

## 3. What the daily experience should feel like

Use the existing map, overview and return brief. Put these four lines where a person starts or resumes work. This proposed example extends the supplier-invoice sample with fictional evidence.

| Prompt | Example visible to the user |
|---|---|
| What am I trying to establish? | Was invoice INV-2041 paid twice? |
| What can I show? | Two copies of the invoice. One matching bank debit on the pages read. Open the debit. |
| What could change the answer? | The March statement is missing a page. A second settlement or a reversal remains possible. |
| What should I do next? | Request page 3 from Accounts. Review the draft request and choose a follow-up date. |

When page 3 arrives, connect it to the existing request. Highlight the new entry, compare the previous and current positions and reopen only affected checks. Let the person decide whether it is a second settled payment, a reversal or still unresolved. A reviewer should be able to open the exact supporting record from the draft. Keep issued versions and the reason for any revision. Never send a request or approve a finding automatically.

## 4. One acceptance journey per persona

The current project records inspected outputs for nine selected jobs. The other 159 received completion-rule checks in CS5. That leaves their professional execution unverified in that pass. These are proposed end-to-end tests of how existing features work together.

| Persona | Give the participant this problem | What demonstrates success |
|---|---|---|
| Investigator | A witness corrects an earlier account. | Open both passages from the contradiction, record the competing explanation and assign the precise check. Preserve the earlier statement. |
| Lawyer | An email is releasable but one attachment is disputed. | Reach the attachment directly, record a separate decision and verify the recipient preview and withheld-item record. |
| HR / Compliance | A respondent answers only one of two allegations. | See which point remains unanswered. Record the response against the right allegation and preserve the other as open. |
| Forensic accountant | A transfer leaves in September and a smaller receipt arrives in October. | Explain both balances by date, open the bank rows and distinguish reconciliation from attribution. |
| Insurance SIU | A supplied report suggests an earlier loss involving a similar name. | Identify the report’s origin and authority, keep identity tentative and request the missing confirmation. |
| Journalist | A subject’s reply challenges one sentence of a draft. | Jump from reply to affected claim and paragraph, preserve the original quote and review the change before publication. |
| Researcher / historian | Two transcriptions disagree on a date. | Open the exact folio, retain both readings, distinguish interpretation and qualify the chronology. |
| Genealogist | Two people share a name and one register is incomplete. | Keep the identities separate, record the search scope and gap, and explain what record would resolve the relationship. |
| Individual / family | A company acknowledges a complaint and promises a refund. | Distinguish acknowledgement from money received, surface the promised date and open a follow-up with the correct reference. |

[Coverage of 168 jobs](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/owner-instructions-2026-12-10/CS5_RESULT.md#L94-L99) · [Existing professional tools](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/owner-instructions-2026-12-10/CS5_RESULT.md#L215-L227) · [Known limits](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/owner-instructions-2026-12-10/CS5_RESULT.md#L320-L331)

## 5. How to decide whether it is easy

**First engineering pass** — Reproduce E01–E04 with failing tests before making changes. Fix search scope, stale evidence, unknown counts and date-sensitive answers. Add tests for interruptions, more than one open case and delayed reads.

**Second pass** — Deliver E05–E07 on the existing screens. Test E08–E09 on real material before advertising any particular evidence-language capability. Run the invoice example in private mode first. Where optional online assistance is enabled, repeat with the same evidence and record differences.

**Observed pilot** — The project already proposes 3–5 investigators. Start there. Use fresh profiles, no coaching, and a small prepared case. Repeat later with each profession before claiming that profession is easy to use. Record actual participant counts, time, mistakes, help needed and whether the final answer is justified. Keep technical failures separate from usability failures. No customer case contents are required in the observations.

| Proposed pilot check | Suggested threshold for the prepared exercise |
|---|---|
| First useful result | Within 5 minutes, open the source for one relevant fact and explain what remains unknown. |
| Next action | One activation to reach the specified record. No manual search for a record the app already identified. |
| Return after interruption | Within 30 seconds, identify what changed and which check still needs a decision. |
| Finish | Within 15 minutes, produce a short draft that another person can verify from the citations. |
| Critical errors | Zero unintended scope changes, unsupported definitive conclusions or unavailable checks shown as complete in the observed journeys. |

These times are proposed trial targets for a small case. The recorded 5,000-document benchmark used text files on a 16 GB Mac. Measure time to first useful result separately on mixed scans, mail, spreadsheets and recordings, including interrupted imports. The December 12 GUI walk was blocked by a locked Mac, so saved renders cannot establish live keyboard, VoiceOver or task completion performance.

[Current release criteria and status](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/LOVABLE_PROGRAM.md#L39-L55) · [GUI walk record](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/evidence/gui-walk-2026-12-12/RESULT.md#L1-L31) · [Scale benchmark](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/evidence/SCALE_5000.md) · [Workspace render conditions](https://github.com/sasmalgiri/kalsmritikosh/blob/a8855e3ca5ba2105cae18f12a140eeb15cc2e26d/docs/evidence/workspace-layout-2026-12-11/README.md#L1-L22)

**Bottom line** — Measure how often a person reaches a justified answer or a precise request for missing evidence without help. That is the most useful test of the product promise.
