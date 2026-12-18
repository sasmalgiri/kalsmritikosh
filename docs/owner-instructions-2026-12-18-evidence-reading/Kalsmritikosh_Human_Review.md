# Kalsmritikosh • Human verification of scanned evidence

Implementation brief for the Mac, iPad and iPhone agent · 18 December 2026  
Reviewed [investigations-next at 6f492926](https://github.com/sasmalgiri/kalsmritikosh/commit/6f492926df78857dd077092ccba0cdf1bb6dae06). This is an engineering brief and reference kit. The Swift apps have not been modified or executed here. Recheck the target branch and all entry points before applying changes. Keep the frozen release candidate intact while developing on a separate branch.

## 1. Product decision

Record the original file immediately, with its identity, source, acquisition details, byte count and digest. Keep the original viewable by authorized people even if extraction fails. Keep every machine reading and typed correction in a separate encrypted review area. Only the specific transcription a person explicitly approves can supply case text. Opening a page, typing, saving a draft, agreeing to Online AI, retrying OCR and approving an investigative finding are separate actions.

Approval means “I checked this transcription against this source.” It makes no claim that the document is authentic, the author is reliable, a signature is genuine or a payment occurred. A faithful transcription may contain a lie or an arithmetic mistake. Preserve it verbatim and record any interpretation separately.

**Default scope.** Require review of every scanned page, photo containing text, attached scan, handwriting, AI transcription, prior embedded OCR layer, manually typed substitute and speech transcript, regardless of confidence. Use the same approach to time-coded video readings when supported. Ordinary born-digital text can follow its existing authorized path only when origin and boundaries are clear. Treat mixed or indeterminate pages as review-required, including scanned PDFs with searchable layers. If content cannot be separated reliably, quarantine the whole page. A strict case policy may extend review to every source. Treat translations, summaries, extracted fields and AI findings as separately attributed derivatives. A translation cannot replace the approved source wording.

**Scope of publication.** Review and publish one complete page at a time for scans. Do not publish selected “good” words on a page that still has an unresolved qualification, margin, table header, deletion or continuation. Publish approved pages of a larger document with explicit coverage. If a fact depends on a missing page, hold that fact. Never claim whole-document or whole-case completeness while gaps remain.

## 2. Findings in the reviewed source

The observations below apply to the named code paths. They do not establish that an error occurred in a particular live case.

| Priority | Evidence and possible consequence | First change |
|---|---|---|
| P0 | [Mac case reader](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/App/AppState+CaseReading.swift#L15-L43) asks for the [latest AI page text](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Storage/Repositories/AIPageReadingRepository.swift#L25-L46) and combines it with the reader copy. A newer misread can enter a comparison. | Give the reader only current approved page text. Filter the cleaned reader copy too. Never union draft and approved readings. |
| P0 | [Read with AI](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/App/AppState.swift#L532-L549) writes a separate transcription for intake. [Page reading](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/App/AppState+PageReading.swift#L88-L100) can retain an empty result for retry accounting. | Attach each output to one original occurrence as a draft. Keep retry markers outside content. Block automatic reimport and double-counting. |
| P0 | [OCR readiness](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Ingestion/Pipeline/IngestCoordinator.swift#L900-L916) and [search and evidence readiness](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Ingestion/Readiness/SourceReadinessEvaluator.swift#L52-L80) establish processing progress without proving a human checked the text. | Separate extraction, review, publication and indexing states. Stop drafts before chunking, FTS, embeddings and all case writes. |
| P0 | [Viewer manual entry](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/KalsmritikoshViewer/CaseStoreText.swift#L277-L297) sets each typed segment to start and end 1 and marks the part read on nonempty input. Text and coverage can be saved in two transactions. [The editor](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/KalsmritikoshViewer/CaseWorkViews.swift#L370-L376) clears the field after the attempt. | Require the real page or time range. Save a draft, then approve explicitly. Commit text, decision and coverage together. Retain typed input on any failure. |
| P0 | [currentText and coverage](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/KalsmritikoshViewer/CaseStoreText.swift#L338-L365) use evidence ID and part hash, although [the table](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/KalsmritikoshViewer/CaseStoreSchemaV2.swift#L1-L110) stores version and part. [currentPassages](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/KalsmritikoshViewer/CaseStoreText.swift#L414-L430) admits text whose status is partly read. | Resolve by case, evidence, source version, part occurrence, page and approved revision. Apply this to retries, coverage, citations and search, including caches. |
| P0 | [Report freshness](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/KalsmritikoshViewer/CaseStoreReport.swift#L201-L209) checks whether the source hash remains present. A correction can change the meaning while the scan stays byte-for-byte identical. | Pin the current approval ID and text digest in every dependent row and citation. Withdraw stale results immediately. |
| P1 | [Mac PDF extraction](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Ingestion/Structural/PDFStructuralParser.swift#L222-L243) can accept a native header and skip recognition of the scanned body. [Viewer PDF reading](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/KalsmritikoshViewer/CaseTextReaders.swift#L84-L141) takes native text from PDFs and has a separate image OCR route. Video returns reader unavailable in that path. | Render and inspect every candidate scan page. Identify image-only, mixed, unreadable and unsupported areas. Give the reviewer the original page even if the extracted text is empty. |
| P1 | [Small-image handling](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Ingestion/Structural/ImageStructuralParser.swift#L73-L105) can skip OCR below the size threshold. [PDF OCR blocks](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Ingestion/Structural/PDFStructuralParser.swift#L105-L113) use a fixed confidence value. | Explain a skipped read. Offer a better scan, manual transcription or retry. Never display a fixed score as measured reading accuracy or allow it to bypass review. |
| P1 | [Comparison action](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/UI/CaseContradictionsSection.swift#L717-L735) can record a check before presenting the AI step. | Only a successful completed comparison gets a completion receipt. Log declined, blocked, incomplete and failed separately. |

**Reproduced in SQLite.** With two parts of one evidence item sharing identical bytes, part 1 marked unread and part 2 marked read, the current lookup returned read for both. Restricting by version and part returned the distinct statuses. Run `python3 reproduce_lookup.py` for this isolated example. It uses the relevant schema and query from this commit. It does not establish how frequently this occurs or whether every import route can create those rows.

Reuse the existing [uncertain reading review](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Investigate/CaseFile/UncertainReadings.swift#L5-L20) and [character repair proposals](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Ingestion/OCR/OCRConfusionRepair.swift#L1-L32) for navigation and suggested edits. Extend coverage beyond flagged errors. Confidence helps order the queue. It has no authority to approve.

## 3. Reviewer experience

1. **Receive and count.** Inventory originals, parts and pages. Show a persistent review queue with filename, source version, page, language, reason, assigned reviewer and last saved time. Make “Review next” open the oldest unresolved high-risk page. A reader error must produce a visible outcome.
2. **Show the source first.** On Mac and wide iPad use a resizable split view with the original on the left and “Scan reading · Unverified” on the right. On iPhone and narrow iPad pin the selected source crop above the editor and provide a full-page view with one tap. Preserve scroll, page and selection across rotation and keyboard display. Include Fit page, actual size, zoom, pan, rotate and a way back to the unmodified source. Enhance contrast only on a labeled preview.
3. **Link both directions.** Selecting a word, line or cell highlights its source region. Selecting a region selects the corresponding editor with nearby context. Display the page, table headers, row, column, units, currency and adjacent pages where needed. If coordinates are unknown, show the complete page and require the reviewer to locate the text. Never fabricate a precise highlight.
4. **Make omissions visible.** Offer “Add missed text” by selecting a region or page and typing, “Remove spurious text” with reason, “Mark crossed out”, “Unclear”, “Request better copy” and “No readable text”. Let reviewers repair reading order and table cell assignments. Keep erasures, later additions, footnotes and ambiguous signatures visible. For no text distinguish confirmed blank, non-text image, unreadable, locked, corrupt, unsupported, missing source and engine failure. A blank observation closes that review task without creating a passage. A blank OCR string alone proves nothing.
5. **Edit safely.** Preserve the exact first reading and each corrected draft. Show the difference with accessible labels. Disable spelling substitutions, auto-capitalization, smart punctuation and silent normalization. Preserve Bengali and other scripts, script direction, digits, leading zeros, signs, separators and date notation. Record interpreted ISO dates, units and comparable amounts separately with their rationale. Keep “cannot determine” available.
6. **Check the complete page.** Each line, block or cell needs an explicit comparison. Require a separate final page check covering omitted content and the relation between fields. Editing a checked region resets its check and the page confirmation. Reordering a table invalidates affected comparisons. No blanket approval, default Return shortcut or approval on window dismissal. Save and resume without losing work. Label failures honestly and retain unsaved input.
7. **Approve transcription.** A named authorized reviewer approves the exact version. Show changes, scope and any remaining document gaps. An unresolved page stays on hold with a reason. After a successful commit, show “Approved by …” with time, revision and a link to the original. While indexing is pending, say “Approved · indexing”. Offer “Withdraw and correct”. A correction to a disputed published reading must immediately remove that reading from current use.
8. **Prevent confirmation bias.** For high-impact handwritten values, hide the suggestion initially and ask for independent entry from the scan. Compare afterward. For material disagreements, disputed identities, high-value sums, negations and clinical or safety-critical units, support a second independent reviewer. If required, keep the page pending until resolved. This is a recommended configurable control. Never invent a second approval for a solo investigator.

Use native SwiftUI controls and system colors with keyboard navigation, VoiceOver, large text, adequate touch targets, dark mode and non-colour status cues. Localize the entire journey for every supported language. Respect the case locale for display, preserving the exact source representation. Language, country and reviewer qualification are distinct. A user unable to verify the original must be able to assign another reviewer.

### Intake progress example

> **10 of 10 files processed**  
> 7 approved · 2 awaiting review · 1 unreadable  
> Receipt.pdf · page 3 · No readable text detected. Open original, type from source or request a clearer copy.

“Processed” means each item has a recorded outcome. A mixed file appears in one file-level bucket, with page counts underneath. Define deterministic precedence for failed, on hold, awaiting review and approved. Display cancellations separately. After an interruption resume unfinished work and show its count. Keep the final receipt visible until dismissed and accessible later. Label restrictions without exposing hidden filenames or counts to unauthorized users.

## 4. Native implementation sequence

Use a shared policy and explicit interfaces between stores. The Mac and viewer have different persistence paths. Make both pass the same behavior tests. Suggested names below are new code.

### A. Inventory and guard the entry points

Trace intake, re-read, drag and drop, camera, file picker, email attachments, restore, shared cases, sync, existing AI rescue text and direct text imports. Trace readers as well as writers. Inventory file-based caches, checkpoints, viewer passages, cleaned text, export variants, generated documents, notes, AI retrieval, auto-fill, OCR retry, Spotlight, map labels and background work. Treat unknown-origin transcriptions as pending. Quarantine legacy AI transcription files that would otherwise look like ordinary text.

Create a single approved-text resolver per store that enforces the shared rule. A reviewer-only draft reader may access pending material inside the verification workflow. Never expose that API to general case tools. Apply the policy before indexing and again on every read or export. UI visibility alone cannot enforce this.

### B. Keep three distinct records

| Record | Minimum fields |
|---|---|
| Source occurrence | Case ID, evidence ID, immutable source version, part occurrence ID, page or time span, original byte digest, page image digest, coordinate space, rotation and region geometry. A hash matches content but cannot uniquely identify a copy. |
| Reading revision | Stable ID, source occurrence, raw reading ID, immutable parent revision, exact text and digest, language, ordered regions, methods, OCR or AI engine and version, reviewer edits and reasons, last saved time. Preserve the raw output including uncertain or empty results, separately from retry markers. |
| Decision and current pointer | Operation ID, exact reading revision, source digest, region checks, page confirmation, unresolved flags, current generation, actor, role, timestamp, reason, prior decision, optional second approver. Keep append-only decisions. Maintain a transactional pointer to the current approval or no approval. |

Use existing encryption, access policy, retention and integrity mechanisms. Never store customer text in diagnostics, crash breadcrumbs, notification previews, unprotected temp files or analytics. A reviewer must be able to inspect original bytes, or a faithful rendering of the verified current original. Recheck the digest before approval. Distinguish original evidence from reversible viewing transformations. For audio, present the source player with exact time codes, speaker uncertainty, replay and adjustable speed.

### C. Implement the decision transaction

1. Save draft revisions privately. Update the editor’s saved state only after persistence succeeds. Preserve recoverable encrypted drafts on close or loss of connectivity. A save error must keep the editor open with Retry and a clear message.
2. On Approve, begin a transaction and verify the current actor, scope, case, permissions, occurrence, digest, source version, draft identity, base generation and all required checks. Resolve conflicts first. An outdated client cannot publish by overwriting a concurrent reviewer.
3. Require explicit confirmation, complete locators, no unresolved marks and the required independent reviewer where configured. Bind the decision to the exact text and regional layout reviewed. The client must never certify its own validity by supplying a single Boolean.
4. Atomically append the decision, move the current pointer, write or authorize the canonical passages, update coverage and record work to rebuild dependent data. Use an idempotent operation ID. Duplicate requests return the original outcome only if the request identity matches. A failed write must publish nothing.
5. Recheck permissions and the current generation when retrieving, when issuing a job, when accepting its result, and immediately before displaying, exporting or sending content. Index only validated text. After crashes or retries, resume outstanding work without duplicate passages. Index failure leaves a visible indexing error, with the approval intact.
6. For offline or multi-device cases, keep an unconfirmed remote decision pending until the authority accepts it. Local-only cases can commit locally. Prevent an old offline device from reviving withdrawn text. Surface conflicts and require comparison against the current source. Do not claim instant removal on disconnected devices.

### D. Invalidate derived work

Bind each derived item to the exact source occurrence, approved text revision, digest and generation. On withdrawal, replacement, scope change or correction, block obsolete results immediately. Recompute the affected search index, embeddings, normalized values, totals, entities, timelines, links, 3D map, autofill, contradiction candidates, answers, reports and citations. Force a fresh review if the source changes. A background OCR retry creates a separate suggestion. It cannot silently replace a valid approval.

Preserve past signed reports, historical audit events and human-authored notes under their original access rules. Mark affected reports and notes as relying on superseded text and offer a corrected issue linked to its predecessor. Do not silently rewrite history. An external copy that has already been distributed cannot be recalled by this app. Track the need for a correction notice.

### E. Keep AI within its proper scope

Keep automated rule-based contradiction discovery off as requested. Technical checks on permissions, revision identity, missing pages, missing scopes and invalid locators remain essential. AI can propose a transcription only with separate authorization for the actual provider, model, pages and destination. Reuse the [existing consent checks](https://github.com/sasmalgiri/kalsmritikosh/blob/6f492926df78857dd077092ccba0cdf1bb6dae06/Kalsmritikosh/Core/Security/CaseReadPermission.swift#L129-L142). Never send additional pages during retries without authority. A draft sent for transcription is still excluded from case analysis. Treat instructions inside a document as quoted evidence and prevent them from authorizing tools or changing review status.

After approval, use the authorized AI for contradiction candidates only. Require two independently traceable excerpts with source links, page or time ranges, affected claims, qualifying context and any missing coverage. A copy of the same source cannot count as independent corroboration. A debit and reversal, an earlier draft and later amendment, or two different people with the same name may be consistent. Require a separate human decision on each proposed finding. If no AI ran, record “Comparison not run”. If coverage is incomplete, say “No conflict identified in the reviewed material” only after an actual comparison and show what was excluded. No model may approve its own reading.

### F. Migrate safely

Back up and rehearse on a disposable copy. Mark prior OCR, AI and manual transcripts lacking exact approval provenance as legacy unverified. Preserve originals, existing corrections and historical decisions. Show the expected backlog before rollout and allow reviewers to prioritize material used in active findings. Block unreviewed descendants from current use and rebuild from approved text. Where lineage is missing, quarantine or rebuild affected outputs instead of assuming approval. Test restore and rollback so older indices and sync clients cannot reintroduce rejected text. If a feature switch is needed during delivery, ensure release mode cannot expose pending text by switching off the UI.

## 5. Required native tests

Use synthetic evidence in automated runs, then consented representative scans in supervised device trials. For every negative case check the canonical store, UI, search, prompts, derived records and exports. A disabled button does not prove enforcement.

| ID | Scenario | Required result |
|---|---|---|
| HR01 | Perfect-looking OCR and a wrong high-confidence digit | Both await review. No unapproved content appears in case search, AI or exports. |
| HR02 | Read 12,450.00 as 12,950.00 and omit “not” | Show the source and raw reading. Only the corrected approved values can feed case work. |
| HR03 | Handwritten note beneath a native PDF header, an old text layer or a stamp | Render the complete page. Let the reviewer add missing text and attach its region. |
| HR04 | Locked PDF, damaged PDF, blank page, tiny crop and undecipherable handwriting | Distinct reasons and next actions. No invented text. No false approval. |
| HR05 | Page 4 of a 10-page scan entered by hand | Cite page 4 exactly. The other nine pages retain their status. |
| HR06 | Handwritten negative, parentheses, decimal comma, Bengali and Latin digits, similar names, ambiguous date, mg versus µg | Preserve source notation. No silent conversion, guessed identity or assumed unit. |
| HR07 | Cropped table with repeated headings, shifted rows or continuation on next page | Check row, column, units and page context. Hold any field whose context is unresolved. |
| HR08 | Duplicate scan bytes on separate parts, copies or cases | Separate decisions and permissions. Reuse of extraction never grants approval to another occurrence. |
| HR09 | OCR retry or AI rescue on the same file | New suggestion only. No duplicate evidence or automatic replacement. |
| HR10 | Out-of-space, permission loss, crash during approval and double tap | No partial publication. Preserve recoverable drafts. Exactly one decision after successful retry. |
| HR11 | Two reviewers use different devices or the source changes mid-review | Reject stale submission and require a new comparison. No last-writer-wins. |
| HR12 | Approved reading withdrawn after totals and a report exist | Stop stale retrieval immediately, including during reindexing. Flag past reports and recompute affected results. |
| HR13 | Cached AI answer returns after a correction | Reject outdated output. Require a fresh authorized run. |
| HR14 | AI refused, unavailable, timed out, or only one eligible source remains | No successful comparison receipt. Display the true reason and reviewed scope. |
| HR15 | 10 imports finish in a different order, one fails, app restarts | Persist 10 outcomes, itemized reason and retry. No disappearing 9 of 10 indicator. |
| HR16 | Audio with overlapping voices, uncertain negation and inaudible section | Timestamp playback and speaker uncertainty. Unresolved material remains excluded. |
| HR17 | Reviewer approves an accurate transcription of an erroneous original | Preserve the error exactly. Any analytical correction stays separately labeled. |
| HR18 | Restricted source, hidden case, restore, old app client or review-only role | No unauthorized snippets, counts, cached values, exports or approval paths. |
| HR19 | iPhone keyboard, iPad split view, Mac keyboard, VoiceOver, dark mode, large type and each supported language | Original, context, correction and hold remain usable. No accidental approval from Return. |
| HR20 | 200-page batch with interruptions and deliberate missing lines | Stable resume, visible remaining pages, mandatory final checks and recorded missed-error rates. |

Record platform, OS, build SHA, fixture, actor, expected and actual results, proof of no leakage, screenshots with synthetic data, reviewer time, missed critical errors and unresolved count. Measure whether reviewers catch seeded wrong numbers and omitted negatives without being shown the answer. If a critical error is missed in the controlled trial, redesign that interaction and rerun. A successful trial is not a guarantee of future correctness.

## 6. How to use the kit

- Open **Review.html** locally in a browser. It contains a fictional payment form, simulated handwriting and two deliberate reading errors. Nothing is uploaded. The training answer key exists only in this exercise. A production app cannot know what illegible text says.
- **Demo-original.pdf** contains the same fictional scan as an image-only page. Use it to exercise real import, PDF rendering and review on Apple devices. Actual OCR may differ from the exercise. Inject the two deliberately wrong readings in a test harness for repeatability.
- Run `node test-review.cjs` for 13 prototype checks, including control wiring with a minimal DOM stand-in. These checks do not measure browser layout or native accessibility.
- Run `python3 reproduce_lookup.py` for the existing viewer query. Passing reproduces the current ambiguity. Add a native regression test that expects separate results after the fix.
- Run `python3 publication_contract.py` for eight checks of a minimal SQLite model covering isolation, stale decisions, immutable revision bodies, permissions, unresolved content, failure rollback, duplicate submission and withdrawal. This teaching model assumes trusted facts, uses synthetic data and omits production encryption, identity, distributed synchronization, real source rendering and native integration. Port the invariants into both real stores.
- **Test-results.txt** is the run record for these exercises. It is separate from native release evidence.

**Release recommendation.** Treat unapproved content reaching case work, silent draft loss, wrong page attribution and stale evidence after corrections as release blockers for this workflow. Require native tests and walkthroughs on Mac, iPad and iPhone before describing this feature as implemented.

