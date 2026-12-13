# Kalsmritikosh for iPhone

**Release assessment and engineering plan · 13 December 2026 · iOS and iPadOS 18+ companion**

**Decision — Hold public release.** The current phone build is a companion for a Mac archive. Its simulator compilation succeeded. Prioritise reliable capture, confidential transfer, honest search results and device testing before handling live case material. A standalone edition needs its own writable case store and guided investigation workflow.

This review uses [investigations-next at db6215b4](https://github.com/sasmalgiri/kalsmritikosh/tree/db6215b4013c96b71b897af7c25e0b781fdb5337) and the [CI job](https://github.com/sasmalgiri/kalsmritikosh/actions/runs/48996766892/job/150703728530). I reviewed the six viewer Swift files, shared sync code, selected Mac services, Xcode configuration, workflow, test references, the professional job matrix and Apple guidance. I did not install the app, inspect App Store Connect or test live customer data. This is a source review. Risks require reproduction, and the release gates are recommendations.

## 01 · What is present today

**Your archive** opens an existing sync folder and passphrase. A user can scan paper into a PDF, edit notes, tag documents, put them in groups, add text highlights and preview locally available files. Changes use signed encrypted batches. The folder provider transports them. Some originals remain on the Mac. Case questioning is directed to the Mac.

**Snapshot** opens a signed Mac export. It validates listed files and opens the encrypted database read-only. The user can search passages, inspect document details and open included originals. Snapshot work and sync-folder edits are separate paths. The user cannot promote a snapshot into a standalone writable investigation here.

**Platform boundary** — The viewer target contains the viewer, SyncCore and SQLCipher. The main target lists iOS destinations too, but its entry point still uses the Mac application delegate and its case UI uses Mac file panels. The CI phone step builds the viewer. I found no proof of a separate working full iOS app. The mobile test that simulates a phone edit on the Mac is encouraging but does not exercise the real camera, app lifecycle or Files provider.

[project.pbxproj · 387-408](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh.xcodeproj/project.pbxproj#L387-L408) · [KalsmritikoshApp.swift · 39-43](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/KalsmritikoshApp.swift#L39-L43) · [CaseFileView.swift · 412-416](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/UI/CaseFileView.swift#L412-L416) · [SyncTests.swift · 361-385](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshTests/SyncTests.swift#L361-L385)

**Two release scopes** — Fix the companion for users who already have a Mac. For a phone-only product, use a separate release gate. A user must be able to start a case in airplane mode, record evidence, explain a finding, issue a verified report and reopen it after restart, with no Mac or subscription to a sync provider. Keep remote AI optional.

## 02 · Companion release gaps

**P0** means resolve before a professional public release. **P1** means address during pilot and before promising the affected capability. Observed refers to a code path. Risk means a live failure or performance impact remains unmeasured. Build evidence describes packaging and verification.

### C01 · P0 · Keep work after a failed save

**Observed.** Saving a note closes its editor after the async call even when the underlying method recorded a write error. If a note’s contents cannot be read, the editor can start with an empty string. Scanning dismisses the camera before the PDF has been stored. A scanner failure simply closes the camera.

**Change.** Return explicit results for local save, folder write and peer acknowledgement. Stage a protected local draft, retain it on error, block editing of unreadable notes and restore incomplete scans after interruption. Preserve the current text and offer Retry.

**Pass when.** Force a read error, a full disk and loss of folder access. Interrupt a three-page scan. After relaunch recover every locally committed page and draft, with one final copy after retry.

[SyncLibraryView.swift · 183-227](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibraryView.swift#L183-L227) · [SyncLibrary.swift · 110-116](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L110-L116) · [SyncLibrary.swift · 144-161](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L144-L161) · [SyncLibrary.swift · 217-245](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L217-L245)

### C02 · P0 · Protect optional snapshot originals

**Observed.** The Mac re-encrypts the snapshot database. The backup routine separately copies selected originals, and writes a readable file map. The phone can open included files directly. The snapshot passphrase does not extend to these separate copies. The signed manifest checks integrity.

**Change.** For a sensitive-data pilot default to a scoped export with no originals. Encrypt originals and sensitive names inside a versioned package before enabling them. Warn clearly on legacy imports and explain what is in the package. Preserve legacy read compatibility.

**Pass when.** Export a fictional sensitive case. Verify which items are accessible without the passphrase, including filenames. The protected format reveals no sensitive file contents or names. Verify wrong passphrase, missing files and changed bytes.

[CompanionSnapshot.swift · 96-145](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/App/CompanionSnapshot.swift#L96-L145) · [BackupService.swift · 172-187](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/App/BackupService.swift#L172-L187) · [SnapshotLedger.swift · 49-85](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SnapshotLedger.swift#L49-L85)

### C03 · P0 · Limit what travels to a phone

**Observed.** The snapshot path copies the ledger and can include every readable source. The viewer lists knowledge objects and shows a privilege label. It does not implement a per-recipient case review. Giving someone the snapshot can give them much more than the one matter intended.

**Change.** Separate a personal full archive from a shareable case package. Show case, recipient, permission, selected sources, exclusions and an export preview. Build the shareable package from permitted records only, including search indexes and previews. Require an explicit full-archive choice for personal transfers.

**Pass when.** Use two matters with similar names and one restricted attachment. A recipient for A cannot find B or the attachment by list, text, thumbnail, original, history or report. Check package contents as well as the UI.

[CompanionSnapshot.swift · 82-129](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/App/CompanionSnapshot.swift#L82-L129) · [SnapshotLedger.swift · 87-123](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SnapshotLedger.swift#L87-L123) · [ContentView.swift · 128-166](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/ContentView.swift#L128-L166)

### C04 · P0 · Keep previews private and correct

**Risk to reproduce.** Folder previews write decrypted data into a temporary file using the document title. Write errors are suppressed and the URL is still returned. There is no explicit removal in the preview flow. Reused titles may display the wrong bytes on a failed write. I did not observe a leak.

**Change.** Use a unique protected file per presentation tied to the source revision. Return a preview URL only after a successful write. Remove previews on dismissal, disconnect and recovery. Obscure sensitive views in the app switcher and provide local re-lock and an explicit Close Snapshot action.

**Pass when.** Open two different claim.pdf files, make the second write fail and check that the first cannot appear under the second title. Lock, background, disconnect and relaunch. Verify removal and reauthentication.

[SyncLibrary.swift · 94-125](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L94-L125) · [SyncLibraryView.swift · 116-165](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibraryView.swift#L116-L165) · [ContentView.swift · 74-101](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/ContentView.swift#L74-L101)

### C05 · P0 · Make incomplete searches unmistakable

**Observed.** The snapshot list defaults to 5,000 documents and passage search to 200 results. The interface presents returned counts without a total or continuation. SQL preparation errors return an empty array. In the sync tab some originals stay on the Mac. Search over that folder cannot establish that the whole case was checked.

**Change.** Page results with stable ordering, record which source versions were searched and show partial, unavailable, failed and zero-match results separately. Include a coverage summary with every answer. Keep the last successful search clearly marked if a new one fails.

**Pass when.** Load 5,001 documents and at least 201 matching passages. Reach the last result, simulate a query failure and an unavailable original. No artificial zero, false complete count or unsupported negative conclusion.

[SnapshotLedger.swift · 87-116](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SnapshotLedger.swift#L87-L116) · [SnapshotLedger.swift · 151-166](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SnapshotLedger.swift#L151-L166) · [ContentView.swift · 113-146](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/ContentView.swift#L113-L146) · [SyncLibraryView.swift · 85-104](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibraryView.swift#L85-L104)

### C06 · P0 · Stop unverified text becoming a quote

**Observed.** The user types an exact passage by hand. The current highlight write records the supplied text with a document reference. The phone does not check that it occurs in that revision, or specify which occurrence was intended.

**Change.** Keep typed text as an unverified note. For citations select a passage, page, region or time range, record the source digest, and show the match in context. Surface changes to the original before reusing a quote.

**Pass when.** Try an invented quote, a repeated sentence and a changed source. Require selection of the occurrence and review after change. Retain the original wording and never silently promote user text to evidence.

[SyncLibraryView.swift · 151-162](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibraryView.swift#L151-L162) · [SyncLibrary.swift · 206-215](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L206-L215)

### C07 · P1 · Explain who signed a package

**Observed.** The viewer validates a signature with the public key supplied in the package and shows a short fingerprint. That establishes consistency with the supplied key. A recipient still needs a way to confirm the expected sender.

**Change.** For professional sharing, distinguish signature validity from sender recognition. Support comparison with a separately supplied fingerprint or enrol the expected sender key. Explain unknown or changed keys before the user relies on them.

**Pass when.** Compare a known Mac, a second legitimate Mac and a rotated key. An unfamiliar signer must never appear as the previously confirmed sender. Test cancellation without opening the package.

[SnapshotVerifier.swift · 47-75](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SnapshotVerifier.swift#L47-L75) · [ContentView.swift · 29-39](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/ContentView.swift#L29-L39)

### C08 · P1 · Show sync progress and conflicting edits

**Observed.** The phone refreshes a folder and replays batches. Current notes are selected by name and clock. The Mac has conflict handling and tests. The phone lacks a comparable review for competing notes or a visible confirmation that the Mac applied a change.

**Change.** Give each operation a durable ID and track saved on phone, awaiting folder, written, applied by peer, conflict and failed. Use stable record IDs across devices. Preserve both edits and require review for competing evidence decisions. Never claim remote delivery without acknowledgement.

**Pass when.** Edit the same note offline on Mac and iPhone. Delay one provider upload, repeat a batch, reconnect in both orders and remove a device. Preserve both versions, prevent duplicate work and show actual delivery state.

[SyncReplay.swift · 42-80](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/SyncCore/SyncReplay.swift#L42-L80) · [SyncLibrary.swift · 86-101](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L86-L101) · [SyncTests.swift · 220-245](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshTests/SyncTests.swift#L220-L245) · [SyncTests.swift · 361-385](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshTests/SyncTests.swift#L361-L385)

### C09 · P1 · Keep searches responsive on large archives

**Risk to measure.** The synced list calls search from its view. It can read and decode file bytes and PDF text while filtering. Snapshot searches start independent tasks on query changes. Reading many files may stall interaction, and older results may arrive late.

**Change.** Use a local index restricted to permitted sources. Read incrementally off the main actor, cancel superseded queries and reject stale results. Generate previews lazily. Show scan progress, storage estimate and a pause control.

**Pass when.** On the oldest supported physical iPhone, time typing, search and launch with 100, 1,000 and 5,000 mixed items. Rapidly change queries and packages. Only the newest query may populate the active view.

[SyncLibraryView.swift · 73-76](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibraryView.swift#L73-L76) · [SyncLibrary.swift · 127-140](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L127-L140) · [ContentView.swift · 142-146](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/ContentView.swift#L142-L146)

### C10 · P1 · Let a first-time user try it safely

**Observed.** The two tabs expect a Mac-created sync folder or signed snapshot. Scan and New note are available after a folder is open. A person installing with only a phone has no clear first case to try.

**Change.** For the companion, add a bundled fictional archive, setup checklist and an explanation of what requires a Mac. Include missing-folder, offline and wrong-passphrase recovery. For standalone, open with New case, Continue and Try sample. Make folder connection optional.

**Pass when.** Give a new user a phone with no folder or Mac. They must be able to open the sample, find a quoted passage, explain the limits and safely delete the sample. With standalone enabled they can instead start real local work.

[KalsmritikoshViewerApp.swift · 10-21](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/KalsmritikoshViewerApp.swift#L10-L21) · [SyncLibraryView.swift · 24-69](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibraryView.swift#L24-L69) · [ContentView.swift · 74-100](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/ContentView.swift#L74-L100)

### C11 · P1 · Give iPhone its own language and accessibility checks

**Observed.** The viewer’s InfoPlist catalog covers the camera prompt in 11 variants. The two tabs contain English labels and the Mac interface catalog is outside the viewer groups. The same professional UI translation coverage is unproven on iPhone.

**Change.** Move shared terminology into resources used by both targets. Translate iOS-only actions, errors, privacy text and accessibility labels. Support Dynamic Type, VoiceOver, large controls and an equivalent list for maps. Make the app usable without drag gestures.

**Pass when.** Walk setup, scan, recovery, search, preview and sharing in all 11 interface variants. Test a small iPhone with the largest text and VoiceOver. A reviewer must reach all key actions without clipped warnings.

[project.pbxproj · 387-408](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh.xcodeproj/project.pbxproj#L387-L408) · [KalsmritikoshViewer-InfoPlist.xcstrings](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/KalsmritikoshViewer-InfoPlist.xcstrings) · [SyncLibraryView.swift · 24-104](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibraryView.swift#L24-L104)

### C12 · P0 · Prove iOS distribution readiness

**Build evidence.** CI compiled the companion for an unsigned Debug simulator destination. The app-icon catalog has unassigned image slots. The reviewed UI does not expose a privacy policy link. A privacy manifest exists. I could not verify a signed iOS distribution archive, physical-device acceptance, TestFlight, or App Store Connect status.

**Change.** Assign real artwork. Add an accessible policy link and support path. Validate the actual signed build, privacy declarations and encryption answers. Add device tests and provide App Review with sample data, passphrases and reproducible instructions. Make Mac dependency visible in the listing.

**Pass when.** Record version, commit, archive validation, TestFlight installation, device model and OS. A clean tester can open the sample, scan, retrieve and disconnect. Check the release bundle for icon, localization, links, database dependency and manifest.

[build-and-guard.yml · 128-141](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/.github/workflows/build-and-guard.yml#L128-L141) · [project.pbxproj · 979-1016](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh.xcodeproj/project.pbxproj#L979-L1016) · [Contents.json](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/Assets.xcassets/AppIcon.appiconset/Contents.json) · [PrivacyInfo.xcprivacy](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/PrivacyInfo.xcprivacy)

## 03 · Standalone iPhone implementation

**Suggested navigation** — Cases, Capture, Review and Reports. Inside a case, show the current question and next action first. Keep the active case visible when scanning, searching or sharing. Make the detailed Smart Map a choice within Review. On iPad, use the extra width to display a document beside its related decisions.

**Reuse strategy** — Start with SyncCore, the scanner, ledger reader and verification code. Extract one platform-independent domain service at a time. The linked Mac files are starting points for portability tests. Their presence does not prove that they compile or perform well on iOS. Avoid separate versions of the same calculation, identity decision or custody rule.

### S1 · Create a case on the phone

Start with a question or title. Select a profession, assignment, country and relevant jurisdiction. Confirm a suggested template. Record the case owner, scope, recipients and exclusions. Keep the chosen context with each case.

**Engineering.** Extract reusable case identity, scope checks and migrations from the Mac services into an iOS-compatible package. Keep the companion’s read-only snapshot importer apart from the new writable case store. Keep a rollback copy during migration.

**Pass when.** In airplane mode create two cases without a Mac. Relaunch and switch between them. No task, search term, thumbnail or suggestion crosses case boundaries.

[CaseContextService.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/CaseContextService.swift) · [CaseFileService.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/CaseFileService.swift)

### S2 · Capture evidence offline

Add camera scan, Files import and authorised photo, video or audio capture. Ask for permissions only when needed. Record acquisition time with zone, collector, origin, case and source version. Make location optional and off by default. Preserve the received file separately from a derived scan, OCR or transcript.

**Engineering.** Commit to protected local storage before offering to sync. Hash the received bytes and separately record derivatives and custody actions. Provide a safe inbox for material awaiting assignment. Handle camera denial, lock, interruption and low storage.

**Pass when.** Capture a multi-page record and a short consented interview offline. Interrupt and resume. Verify the original bytes, page count, recorded actor and accessible timecodes after restart. Never claim to possess a raw camera original when only a processed scan exists.

[SyncLibrary.swift · 232-245](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/KalsmritikoshViewer/SyncLibrary.swift#L232-L245) · [CaseCoverageReadout.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Ingestion/Coverage/CaseCoverageReadout.swift)

### S3 · Find and verify evidence

Show what was read, partly read, inaccessible and outside scope. Let users select the evidence language per source. Start with deterministic search and passage links. Offer cited answers only when the relevant reader is available. Explain limits before a negative answer.

**Engineering.** Build a scoped index and a coverage record per revision. Store exact page, time or row references. Treat AI as optional. Enforce permission before remote processing, show which content would leave the device and support a fully local manual route.

**Pass when.** Open a result from a mixed-language scan. Replace a page and check that only dependent findings are marked for review. Disable AI and finish the task using citations. A missing case never falls back to all documents.

[CaseCoverageReadout.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Ingestion/Coverage/CaseCoverageReadout.swift) · [CaseInquiry.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/CaseInquiry.swift)

### S4 · Decide what to check next

Put the question, current position, missing proof and one precise next action above the fold. Give the user a chronology, people, evidence for and against, conflicting accounts, requests, owners and deadlines. Provide a focused map and an equivalent list.

**Engineering.** Reuse pure projection and next-step rules where portable. Deep-link actions by case, record, revision and return location. Render on iPhone as list and detail with a small local map. On iPad allow split views and a larger map.

**Pass when.** From 25 similar requests, open the correct missing item in one action. On return, focus the same record. A changed source prompts re-review with both versions visible. A human confirms identity and outcome.

[CaseNextSteps.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/CaseNextSteps.swift) · [CaseMapProjection.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/CaseMapProjection.swift) · [CaseReadiness.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/CaseReadiness.swift)

### S5 · Complete professional work

Start with one representative end-to-end journey per profession. Add conditional forms, specific actions and review decisions in professional language. Permit a general workflow where no local procedure has been validated. Preserve earlier rule versions.

**Engineering.** Use stable job IDs from the existing matrix and share completion rules. Keep display language, source language, export language and country separate. Localise dates, names, currency precision, calendars and deadlines by context. Test offline. Only label a procedure validated after qualified review.

**Pass when.** Run the nine journeys below through reopen, edit, refusal and completion. Verify all relevant conditions on device before claiming individual job support. Changing language never changes jurisdiction or evidence.

[ProcedurePacksBundled.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/ProcedurePacksBundled.swift) · [COUNTRY_WORKFLOW_COVERAGE.md](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/docs/localization/COUNTRY_WORKFLOW_COVERAGE.md) · [LANGUAGE_SUPPORT.md](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/docs/localization/LANGUAGE_SUPPORT.md)

### S6 · Produce and verify a report

Let a phone-only user review findings, limitations and exhibits, choose recipient and language, preview prohibited material, redact a derivative and share a versioned PDF. Add Word, structured schedules or media packages according to the job.

**Engineering.** Separate review from issue. Verify all references and current permissions before release. Save an immutable issue record tied to the actual bytes, recipient, version, language, template and redactions. Provide a receipt and check it after export.

**Pass when.** Open the final PDF outside the app. Verify pagination, text, attachments, source references and redactions. Confirm withheld content cannot be recovered from the shared output. A failed export creates no successful receipt and a reissue preserves the previous copy.

[CaseFileDocuments.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Investigate/CaseFile/CaseFileDocuments.swift) · [WorkProductReceiptBuilder.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Export/WorkProductReceiptBuilder.swift)

### S7 · Continue safely between devices

Make Mac connection optional. Show pending changes, last confirmed delivery and conflicts. Separate a person’s own devices from access granted to colleagues. Explain revocation limits for copies already exported.

**Engineering.** Extend the current archive sync format with versioned case events and role checks. Use unique operation IDs and preserve incompatible decisions for review. Design backup, restore, lost-device recovery and key rotation. Avoid promising remote erasure of offline copies.

**Pass when.** Complete a case without any sync service. Then transfer it to a Mac and an iPad, edit competing decisions offline, and restore on a replacement device. No duplicate evidence, silently lost decision or invisible partial transfer.

[SyncTables.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Sync/SyncTables.swift) · [SyncReplay.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/SyncCore/SyncReplay.swift) · [SyncEngine.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/Kalsmritikosh/Sync/SyncEngine.swift)

## 04 · One professional journey per persona

I mapped all 168 existing jobs. The proposed pilot includes 65 jobs across nine personas. Begin with the six investigator jobs to prove one complete workflow, then validate the remaining eight journeys before expanding to the other 103 jobs. These are proposed build groups. The viewer includes useful archive actions, but I found no full professional job runner in its target. No mobile completion is credited here.

### Investigator · 16 jobs

**Outstanding enquiries.** Record two contradictory statements, open the passages, assign a line of enquiry and revisit it when a correction arrives. Keep both versions.

**Pilot order.** Open investigation → Exhibit register and continuity record → Search case material → Outstanding enquiries → Investigation report → Close or reopen investigation.

### Lawyer / litigation support · 22 jobs

**Privilege log.** Review an email and one disputed attachment separately. Withhold the attachment, check the recipient preview and reopen the exact log entry from the receipt.

**Pilot order.** Open matter → Key dates → Privilege log → Search matter documents → Check redactions → Production sets → Close or reopen matter.

### HR / compliance · 17 jobs

**Workplace investigation report.** Record two allegations and one response. Separate the unresolved allegation, restrict the witness note and show who made each decision.

**Pilot order.** Record complaint → Allegations and terms of reference → Evidence register → Search the investigation file → Compare accounts → Investigation report → Close complaint.

### Forensic accountant · 16 jobs

**Tracing schedule.** Reconcile a September debit with a partial October credit. Show both as-of balances, linked bank rows, currency and any unresolved difference.

**Pilot order.** Open engagement → Indexed workpapers → Search engagement records → Tracing schedules → Exceptions and document requests → Engagement report and exhibits → Close engagement.

### Insurance SIU · 16 jobs

**Referral and disposition.** Capture a loss record, distinguish a supplied report from an authorised check and keep a similar-name identity tentative before referral.

**Pilot order.** Record SIU referral → Evidence register → Search claim documents → Loss chronology → Compare accounts → SIU report and disposition → Close SIU investigation.

### Journalist · 22 jobs

**Story verification.** Link an interview excerpt to a claim. Add a reply, flag the affected paragraph and verify that the shared draft excludes protected source details.

**Pilot order.** Pitch a story → Claims to check → Source documents → Search story materials → Quotes and attribution → Verify copy → Request for comment → File copy for editing.

### Researcher / historian · 20 jobs

**Transcription and annotations.** Capture a folio, record repository and shelf mark, compare readings and keep interpretation separate from transcription in a cited extract.

**Pilot order.** Research question and plan → Source catalogue → Archival references → Transcriptions and annotations → Search the corpus → Compare interpretations → Bibliography and citation check → Archive research project.

### Genealogist · 16 jobs

**Proof argument.** Keep two namesakes distinct. Document a negative register search and its coverage. Add a later matching record and revise the proof without overwriting it.

**Pilot order.** Research question and plan → Research log → Source citations and images → Search family records → Compare same-name candidates → Resolve conflicting evidence → Write proof argument → Complete research question.

### Individual / family · 23 jobs

**Dispute follow-up.** Scan a receipt and complaint. Distinguish an acknowledgement from a refund, set a reminder and export only the selected documents.

**Pilot order.** Start my file → Original documents → Dates and reminders → Find an answer in my papers → My next steps → Share a redacted copy → Finish my file.

## 05 · Professional job register

The register retains the professional order, proposed English labels, tasks and checks from the project’s tracked matrix. The phone destination, pilot grouping and mobile changes are my recommendations. The nine selected Mac outputs inspected during CS5 and the other 159 completion-rule checks do not establish iPhone support. For every job, reopen after interruption, confirm the same case and role, try a disallowed action and check the actual saved result.

[Persona_Job_Change_Matrix_tracked.csv](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/docs/owner-instructions-2026-12-10/Persona_Job_Change_Matrix_tracked.csv) · [CS5_RESULT.md · 94-99](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/docs/owner-instructions-2026-12-10/CS5_RESULT.md#L94-L99) · [COUNTRY_WORKFLOW_COVERAGE.md · 9-25](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/docs/localization/COUNTRY_WORKFLOW_COVERAGE.md#L9-L25) · [LANGUAGE_SUPPORT.md · 31-57](https://github.com/sasmalgiri/kalsmritikosh/blob/db6215b4013c96b71b897af7c25e0b781fdb5337/docs/localization/LANGUAGE_SUPPORT.md#L31-L57)

See the full job-by-job implementation register in Appendix A.

## 06 · Device tests and release order

**A · Companion reliability** — Add an iOS unit-test target and an iOS UI-test suite. Keep the existing Mac sync tests. Run the viewer on the simulator in CI, test failures and compile a Release build for a generic iOS device. Make the signed archive and TestFlight installation separate recorded checks. Start with fictional cases only.

**B · First standalone case** — Build one complete investigator journey using the existing viewer target as the starting point if its distribution identity is appropriate. Confirm the bundle ID, purchase entitlement plan and upgrade path before committing to a separate store listing. Preserve existing import flows and device keys. Do not copy the whole Mac target into the iPhone app.

**C · Nine professional pilots** — Run the nine scenarios independently, including interrupted work, local terminology and one failed action. Each pilot needs a practitioner to review the actual output. Expand by job and assignment, using the job list for scope. Count jobs as supported only after mobile completion tests pass.

**D · Full release** — Record build, device, OS, interface language, evidence language, jurisdiction, task, expected result, observed result and reviewer. Ship only the capability claims proven on this build. Repeat after migrations and changes to storage, sync or case permissions.

### Minimum proposed physical-device runs

- **Small iPhone at the supported OS floor** — Test cold start, first use, largest text, keyboard, denied camera, low storage, forced termination, restart and offline search.
- **Current iPhone on the current OS** — Test a multi-page scan, PDF preview, a consented recording when implemented, lock, share, cancellation, network loss and restoration. Verify no sensitive text in app switcher snapshots or notifications.
- **iPad** — Check portrait, landscape, narrow multitasking, split-view selection, external keyboard, VoiceOver and return navigation. Run the same case and compare issued output with iPhone.
- **Mac plus phone** — Compare local Files with iCloud Drive and one supported third-party Files provider. Test files pending download, revoked permissions, simultaneous edits, duplicate delivery, a renamed folder, disconnect and restoration.
- **Language and country** — Exercise English, German, Spanish, French, Hindi, Italian, Japanese, Korean, Brazilian Portuguese, Simplified Chinese and Traditional Chinese. Test translated UI separately from scan recognition, retrieval, speech and issued documents. Current Mac pilots cover Indian litigation plus policing and internal investigations in England and Wales. Retain general workflow labels elsewhere.
- **Acceptance evidence** — Use the same fixture for no-Mac and connected runs. Record time to first cited fact, time to recover a draft, failed searches, unresolved conflicts, peak memory and thermal interruptions. Proposed pilot targets on a small prepared case are a cited fact in five minutes, a justified draft in fifteen, and no lost committed work, cross-case visibility or false successful exports.

### Worked standalone test

A supplier sends the same invoice twice. Capture both copies, one bank debit and a statement with a missing page. The app should show that a second payment remains unconfirmed. It must open the matching debit, identify the coverage gap and prepare a request for the missing page. Reopen offline, add the missing page and compare the revised conclusion with the previous one. Check for a reversal before treating a second debit as a second settlement. A human approves the finding. Issue a PDF, verify its references and confirm a new version preserves the earlier record.

## 07 · Apple submission checks

The Apple links below support platform requirements and distribution steps. Product priorities, proposed tests and professional workflow recommendations are my assessment. A Mac workflow marked as a pilot is not a claim of local regulatory compliance.

- [Apple review access and completeness](https://developer.apple.com/app-store/review/guidelines/#app-completeness) — Provide full review access, clear instructions and the required sample resources. Give reviewers a fictional signed sample and passphrase, plus a working test sync folder.
- [Apple privacy rules](https://developer.apple.com/app-store/review/guidelines/#privacy) — Provide an accessible policy link in the app and store metadata. If adding third-party AI, disclose where personal data goes and obtain explicit permission before sharing it.
- [Apple SDK requirements](https://developer.apple.com/support/upcoming-requirements/) — Apple’s published upload baseline since 28 April 2026 is Xcode 26 or later with the iOS 26 or iPadOS 26 SDK baseline. Recheck before upload. The viewer’s iOS 18 deployment target describes the minimum OS on the device.
- [App icons](https://developer.apple.com/help/app-store-connect/manage-app-information/add-an-app-icon/) — Provide the final icon in the built target and confirm it appears after upload.
- [Distribution and beta testing](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases) — Validate the signed archive and test the uploaded build through TestFlight on real devices.
- [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) — Reconcile actual app and SDK behaviour, including user-selected file providers, with privacy disclosures. Explain who moves the files. Avoid implying that a chosen cloud folder never transfers data.
- [Privacy manifest review](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) — Audit the archive and dependency manifests for required-reason APIs when introducing local storage, media capture or other SDKs.
- [Encryption assessment](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) — The viewer declares non-exempt encryption false. Reassess that choice against the shipping SQLCipher and CryptoKit configuration using Apple’s questions. This audit does not determine exemption status.

## Appendix A · 168 proposed mobile job routes and acceptance checks

### inv.case-intake · Open investigation

Investigator · 1 · Pilot · New case → scope and owner

**Task.** Agree with the commissioning person on the incident, decision needed, date range, evidence access and who will receive the findings. Open the case and record exclusions.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product inv.case-intake.IMP posted by inv.case-intake.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.evidence-custody · Exhibit register and continuity record

Investigator · 2 · Pilot · Evidence → add record

**Task.** On receipt, preserve each original. Record who supplied it, when it arrived, its version and subsequent transfers. Work from copies and update the manifest throughout.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product inv.evidence-custody.PRS posted by inv.evidence-custody.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.analysis · Investigation plan

Investigator · 3 · Expansion · Case → analysis

**Task.** Turn the allegation into answerable questions. For each competing explanation, write what would support it, what could disprove it and which record or witness to seek first.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product inv.analysis.RPT posted by inv.analysis.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.ask · Search case material

Investigator · 4 · Pilot · Case → search evidence

**Task.** Search the admitted material for the initial questions. Open each supporting passage and record what the search covered and what remains outside it.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.subject-dossier · People and organisations

Investigator · 5 · Expansion · People → compare records

**Task.** Build a dossier for each relevant person or organization. Cite roles, dates and reported actions separately so a witness’s description stays attributable.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product inv.subject-dossier.RPT posted by inv.subject-dossier.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.identity-resolution · Resolve a possible identity match

Investigator · 6 · Expansion · People → compare records

**Task.** Check aliases and common names against independent identifiers. Record why records belong together and leave uncertain identities separate.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product inv.identity-resolution.RPT posted by inv.identity-resolution.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.data-lab · Evidence schedules

Investigator · 7 · Expansion · Case → analysis

**Task.** Prepare tables from approved logs, invoices or messages. Preserve row-to-source references and flag missing dates, units and duplicate records.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product inv.data-lab.RPT posted by inv.data-lab.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.linkage · Chronology and links

Investigator · 8 · Expansion · Case → map or list

**Task.** Reconstruct who did what, when and where. Link transfers and communications to their records. Mark estimated times and disputed relationships.

**Mobile work.** Show the selected relationship and its supporting source. Require review for suggestions.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product inv.linkage.RPT posted by inv.linkage.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.source-reliability · Assess a source

Investigator · 9 · Expansion · Evidence → review item

**Task.** For each important source, examine authorship, access to the event, completeness and possible dependence on another account.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product inv.source-reliability.RPT posted by inv.source-reliability.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.methods · Test an explanation

Investigator · 10 · Expansion · Case → analysis

**Task.** Choose a method that serves the live question. For example, compare rival hypotheses against the same evidence and record what would change the ranking.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product inv.methods.RPT posted by inv.methods.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.contradiction-gap · Outstanding enquiries

Investigator · 11 · Pilot · Case → questions and gaps

**Task.** Isolate incompatible accounts and missing records. Request the original or interview the relevant witness, document the response and revisit the timeline.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product inv.contradiction-gap.RPT posted by inv.contradiction-gap.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### inv.causal-analysis · Assess contributing factors

Investigator · 12 · Expansion · Case → analysis

**Task.** Test the proposed immediate and underlying causes against sequence, mechanism and alternatives. Record an inconclusive result where the evidence runs out.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product inv.causal-analysis.RPT posted by inv.causal-analysis.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.findings · Investigation report

Investigator · 13 · Pilot · Report → review and share

**Task.** Write a finding for each question with supporting and contrary evidence, limits and open actions. Have the responsible reviewer sign off on the version handed over.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product inv.findings.RPT posted by inv.findings.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.capa-register · Corrective actions

Investigator · 14 · Expansion · Case → next actions

**Task.** Where action is warranted, assign a corrective or preventive measure, owner, due date and measurable test of success.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product inv.capa-register.RPT posted by inv.capa-register.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.effectiveness-review · Review action outcomes

Investigator · 15 · Expansion · Case → next actions

**Task.** After the due date, inspect fresh evidence such as a sample of later approvals. Record whether recurrence fell and whether further action is needed.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product inv.effectiveness-review.RPT posted by inv.effectiveness-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### inv.closure · Close or reopen investigation

Investigator · 16 · Pilot · Case → close or reopen

**Task.** Record the closure decision, unresolved questions, recipient and conditions for reopening. Preserve the issued report when later evidence changes a finding.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product inv.closure.EXP posted by inv.closure.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.matter-intake · Open matter

Lawyer / litigation support · 1 · Pilot · New case → scope and owner

**Task.** Open the matter with the client’s instructions, forum, work requested, authorized custodians and handling restrictions. Identify material requiring preservation.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product law.matter-intake.IMP posted by law.matter-intake.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.deadlines · Key dates

Lawyer / litigation support · 2 · Pilot · Case → next actions

**Task.** Build a deadline register from the relevant orders, agreements and correspondence. Have the responsible lawyer verify each trigger and calculation.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product law.deadlines.RPT posted by law.deadlines.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.parties-issues · Parties and issues

Lawyer / litigation support · 3 · Expansion · Case → questions and gaps

**Task.** Map clients, counterparties, witnesses, claims and disputed issues. Write what must be established for each issue.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product law.parties-issues.RPT posted by law.parties-issues.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.party-resolution · Resolve party names

Lawyer / litigation support · 4 · Expansion · People → compare records

**Task.** Resolve trading names, former names and related entities against identifying records. Record uncertain matches.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product law.party-resolution.RPT posted by law.party-resolution.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.obligations · Contract obligations

Lawyer / litigation support · 5 · Expansion · Case → next actions

**Task.** Where an agreement matters, identify the operative version, clause, obligation, trigger, exception and evidence of performance.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product law.obligations.RPT posted by law.obligations.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.document-coding · Document review

Lawyer / litigation support · 6 · Expansion · Evidence → review item

**Task.** Collect and code documents by issue, custodian, date, responsiveness and sensitivity. Keep attachments and document families connected.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product law.document-coding.RPT posted by law.document-coding.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.privilege · Privilege log

Lawyer / litigation support · 7 · Pilot · Evidence → review item

**Task.** Identify privilege candidates, segregate them and prepare the review log. Counsel decides the treatment and records the basis.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product law.privilege.RPT posted by law.privilege.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### law.ask · Search matter documents

Lawyer / litigation support · 8 · Pilot · Case → search evidence

**Task.** Question the authorized matter file on each disputed point. Save precise passages and record searches that leave the point unanswered.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.source-desk · Assess a source

Lawyer / litigation support · 9 · Expansion · Evidence → review item

**Task.** Check authorship, firsthand knowledge and consistency. Flag records whose authenticity, completeness or context needs confirmation.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product law.source-desk.RPT posted by law.source-desk.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.fact-chronology · Chronology

Lawyer / litigation support · 10 · Expansion · Case → chronology

**Task.** Build a dated chronology. Separate the event date from the date somebody later described it.

**Mobile work.** Retain original date wording, uncertainty, time zone and a source link for every event.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product law.fact-chronology.RPT posted by law.fact-chronology.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.fact-evidence · Issues and evidence

Lawyer / litigation support · 11 · Expansion · Case → map or list

**Task.** For each material proposition, list supporting exhibits, contrary passages, witness leads and gaps. Revisit the matrix when discovery changes it.

**Mobile work.** Show the selected relationship and its supporting source. Require review for suggestions.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product law.fact-evidence.RPT posted by law.fact-evidence.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.witness-profiles · Witness summaries

Lawyer / litigation support · 12 · Expansion · Capture → interview or excerpt

**Task.** Prepare a witness profile covering personal knowledge, earlier statements and the issues the witness can address.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product law.witness-profiles.RPT posted by law.witness-profiles.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.methods · Test a case theory

Lawyer / litigation support · 13 · Expansion · Case → analysis

**Task.** Use a structured comparison to test the client’s account against the strongest competing account. Give counsel the unresolved questions.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product law.methods.RPT posted by law.methods.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.causation · Causation analysis

Lawyer / litigation support · 14 · Expansion · Case → analysis

**Task.** For disputed causation, trace the alleged act to the claimed consequence and identify intervening events or missing links.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product law.causation.RPT posted by law.causation.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.damages · Schedule of damages

Lawyer / litigation support · 15 · Expansion · Case → analysis

**Task.** Where loss is claimed, calculate each component from cited records. Record periods, offsets, assumptions and disputed amounts.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product law.damages.RPT posted by law.damages.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.deposition · Examination outline

Lawyer / litigation support · 16 · Expansion · Capture → interview or excerpt

**Task.** Prepare examination or deposition topics, exhibit references and follow-up questions. After counsel conducts the examination, reconcile the testimony with the matrix.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product law.deposition.RPT posted by law.deposition.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.exhibit-binder · Exhibit index and bundle

Lawyer / litigation support · 17 · Expansion · Report → review and share

**Task.** Select exhibits, assign identifiers and build an indexed binder. Check each reference against its intended version.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product law.exhibit-binder.PRS posted by law.exhibit-binder.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.redaction · Check redactions

Lawyer / litigation support · 18 · Pilot · Report → review and share

**Task.** Apply intended redactions to a copy and independently inspect the actual output, including searchable text and attachments. Resolve failures before release.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product law.redaction.RPT posted by law.redaction.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.production · Production sets

Lawyer / litigation support · 19 · Pilot · Report → review and share

**Task.** Assemble the authorized production, check privilege dispositions and redactions, record what was released and retain the exact issued set.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product law.production.PRD posted by law.production.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.remediation · Outstanding obligations

Lawyer / litigation support · 20 · Expansion · Case → next actions

**Task.** If an order, agreement or settlement requires follow-up, assign each obligation to an owner with a due date.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product law.remediation.RPT posted by law.remediation.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.remediation-review · Verify compliance

Lawyer / litigation support · 21 · Expansion · Case → next actions

**Task.** Compare completion evidence against the required remedy and report any shortfall to counsel.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product law.remediation-review.RPT posted by law.remediation-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### law.matter-closure · Close or reopen matter

Lawyer / litigation support · 22 · Pilot · Case → close or reopen

**Task.** Deliver the final matter file, record remaining dates and handling instructions, and document why a later development would reopen it.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product law.matter-closure.EXP posted by law.matter-closure.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.complaint-intake · Record complaint

HR / compliance · 1 · Pilot · New case → scope and owner

**Task.** Receive the complaint, capture the reporter’s own account, identify immediate support needs and conflicts, and assign an impartial reviewer.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product hr.complaint-intake.IMP posted by hr.complaint-intake.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.allegations · Allegations and terms of reference

HR / compliance · 2 · Pilot · Case → questions and gaps

**Task.** Separate the complaint into specific allegations. For each, record the conduct, applicable policy version, relevant period and question to decide.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product hr.allegations.ALG posted by hr.allegations.status: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.evidence-custody · Evidence register

HR / compliance · 3 · Pilot · Evidence → add record

**Task.** Preserve permitted records and log source, date, access and transfers. Maintain appropriate confidentiality throughout the inquiry.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product hr.evidence-custody.PRS posted by hr.evidence-custody.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.parties · People involved

HR / compliance · 4 · Expansion · People → compare records

**Task.** Identify complainant, respondent, witnesses and reporting relationships. Record what each could personally know.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product hr.parties.RPT posted by hr.parties.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.name-resolution · Confirm identity

HR / compliance · 5 · Expansion · People → compare records

**Task.** Resolve names, usernames and organizational changes before attributing conduct to a person.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product hr.name-resolution.RPT posted by hr.name-resolution.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.evidence-register · Document register

HR / compliance · 6 · Expansion · Evidence → add record

**Task.** Index policies, rosters, messages, reporting records and relevant business documents. Track requests and missing periods.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product hr.evidence-register.RPT posted by hr.evidence-register.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.ask · Search the investigation file

HR / compliance · 7 · Pilot · Case → search evidence

**Task.** Search the scoped case file allegation by allegation. Capture exact passages and questions that require an interview.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.incident-timeline · Incident chronology

HR / compliance · 8 · Expansion · Case → chronology

**Task.** Construct the incident timeline, including complaints, management responses and later events. Mark reconstructed dates.

**Mobile work.** Retain original date wording, uncertainty, time zone and a source link for every event.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product hr.incident-timeline.RPT posted by hr.incident-timeline.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.interview-prep · Plan and record interviews

HR / compliance · 9 · Expansion · Capture → interview or excerpt

**Task.** Prepare neutral questions, interview the parties separately as appropriate, seek specific examples and retain their responses and corrections.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product hr.interview-prep.INT posted by hr.interview-prep.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.statements · Compare accounts

HR / compliance · 10 · Pilot · Capture → interview or excerpt

**Task.** Compare accounts point by point. Distinguish material disagreement from differences in vantage point or recollection.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product hr.statements.RPT posted by hr.statements.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.credibility · Assess an account

HR / compliance · 11 · Expansion · Evidence → review item

**Task.** Assess each material assertion against opportunity to observe, consistency and independent records. Document the reviewer’s reasoning.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product hr.credibility.RPT posted by hr.credibility.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.disclosure-review · Endorsement disclosure review

HR / compliance · 12 · Expansion · Evidence → review item

**Task.** For an endorsement matter, preserve the content as shown and the relevant sponsorship terms. Review what connection was disclosed, where and when, and refer the policy or legal question to the responsible reviewer.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** work product hr.disclosure-review.RPT posted by hr.disclosure-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.root-cause · Contributing factors

HR / compliance · 13 · Expansion · Case → analysis

**Task.** If a breach is supported, examine how supervision, incentives, reporting channels or process design contributed.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product hr.root-cause.RPT posted by hr.root-cause.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.findings-memo · Investigation report

HR / compliance · 14 · Pilot · Report → review and share

**Task.** Issue a memo with a disposition and reasons for each allegation under the applicable standard, including the respondent’s account and remaining uncertainty.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product hr.findings-memo.RPT posted by hr.findings-memo.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### hr.corrective-actions · Action plan

HR / compliance · 15 · Expansion · Case → next actions

**Task.** Send approved corrective actions to accountable owners, set due dates and define what evidence will show completion.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product hr.corrective-actions.RPT posted by hr.corrective-actions.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.action-review · Review action outcomes

HR / compliance · 16 · Expansion · Case → next actions

**Task.** Check whether the remedy worked, whether problems recurred and whether follow-up concerns were raised.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product hr.action-review.RPT posted by hr.action-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### hr.closure · Close complaint

HR / compliance · 17 · Pilot · Case → close or reopen

**Task.** Record the authorized closure, permitted communications and reopening criteria. Retain a restricted case record.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product hr.closure.EXP posted by hr.closure.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.engagement · Open engagement

Forensic accountant · 1 · Pilot · New case → scope and owner

**Task.** Agree the disputed financial question, entities, periods, permitted records, intended users and reporting assumptions.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product fa.engagement.IMP posted by fa.engagement.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.workpapers · Indexed workpapers

Forensic accountant · 2 · Pilot · Evidence → add record

**Task.** Index original statements, ledgers, invoices and contracts. Maintain versioned workpapers linking every derived schedule to its inputs.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product fa.workpapers.PRS posted by fa.workpapers.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.doc-reliability · Reconcile source records

Forensic accountant · 3 · Expansion · Evidence → review item

**Task.** Check statement continuity, completeness and provenance. Reconcile opening and closing balances to control totals before tracing transactions.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product fa.doc-reliability.RPT posted by fa.doc-reliability.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.payee-workup · Counterparty profile

Forensic accountant · 4 · Expansion · People → compare records

**Task.** Profile accounts, counterparties, signatories and beneficiaries from supporting records.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product fa.payee-workup.RPT posted by fa.payee-workup.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.entity-resolution · Match accounts and entities

Forensic accountant · 5 · Expansion · People → compare records

**Task.** Match vendor aliases and account identifiers. Record ownership changes and ambiguous matches so unrelated payments stay separate.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product fa.entity-resolution.RPT posted by fa.entity-resolution.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.ask · Search engagement records

Forensic accountant · 6 · Pilot · Case → search evidence

**Task.** Search records for the disputed transfers, invoice references and authorizations. Keep unanswered requests on the engagement log.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.tracing-schedule · Tracing schedules

Forensic accountant · 7 · Pilot · Case → analysis

**Task.** Normalize dates, currencies, signs and transaction identifiers in a tracing schedule. Record transformations, exchange-rate assumptions and exclusions.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product fa.tracing-schedule.RPT posted by fa.tracing-schedule.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### fa.funds-tracing · Trace funds

Forensic accountant · 8 · Expansion · Case → map or list

**Task.** Follow funds from origin through intermediaries to the last evidenced destination. Pair transfers between accounts and handle reversals to avoid double counting.

**Mobile work.** Show the selected relationship and its supporting source. Require review for suggestions.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product fa.funds-tracing.RPT posted by fa.funds-tracing.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.discrepancies · Exceptions and document requests

Forensic accountant · 9 · Pilot · Case → questions and gaps

**Task.** Flag broken chains, unmatched totals, duplicate invoices and missing statements. Request corroboration and revise the schedule when it arrives.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product fa.discrepancies.RPT posted by fa.discrepancies.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.analysis · Test an explanation

Forensic accountant · 10 · Expansion · Case → analysis

**Task.** Test alternative explanations for exceptions, such as timing differences, genuine refunds, posting errors or diversion.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product fa.analysis.RPT posted by fa.analysis.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.methods · Select an analysis method

Forensic accountant · 11 · Expansion · Case → analysis

**Task.** Choose the appropriate comparison or tracing method, document why it fits, and have another reviewer reproduce a sample.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product fa.methods.RPT posted by fa.methods.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.root-cause · Assess control failures

Forensic accountant · 12 · Expansion · Case → analysis

**Task.** Connect established movements or losses to control weaknesses only where evidence supports the link. Record uncertainty and sensitivity to assumptions.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product fa.root-cause.RPT posted by fa.root-cause.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.expert-report · Engagement report and exhibits

Forensic accountant · 13 · Pilot · Report → review and share

**Task.** Deliver the financial findings, reconciled schedules, exhibits and limitations. Distinguish gross flow, estimated loss, offsets and actual recoveries.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product fa.expert-report.RPT posted by fa.expert-report.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.recovery · Recovery schedule

Forensic accountant · 14 · Expansion · Case → next actions

**Task.** If recovery or remediation is in scope, track each claim, responsible party, expected amount and next action.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product fa.recovery.RPT posted by fa.recovery.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.recovery-review · Reconcile recoveries

Forensic accountant · 15 · Expansion · Case → next actions

**Task.** Reconcile actual receipts to the recovery schedule and test later transactions for recurrence of the control failure.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product fa.recovery-review.RPT posted by fa.recovery-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### fa.closure · Close engagement

Forensic accountant · 16 · Pilot · Case → close or reopen

**Task.** Obtain review sign-off, hand over the report and reproducible workpapers, and record outstanding balances or documents.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product fa.closure.EXP posted by fa.closure.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.claim-intake · Record SIU referral

Insurance SIU · 1 · Pilot · New case → scope and owner

**Task.** Log the referral, policy and claim identifiers, alleged loss, reason for referral and authorized investigative scope.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product siu.claim-intake.IMP posted by siu.claim-intake.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.custody · Evidence register

Insurance SIU · 2 · Pilot · Evidence → add record

**Task.** Preserve the claim form, photographs, statements, invoices and inspection material with their original source and receipt details.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product siu.custody.PRS posted by siu.custody.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.red-flags · Indicators and alternative explanations

Insurance SIU · 3 · Expansion · Case → questions and gaps

**Task.** List each specific indicator alongside plausible ordinary explanations and the evidence that could distinguish them.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product siu.red-flags.ALG posted by siu.red-flags.weigh: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.claimant-workup · Claimant details

Insurance SIU · 4 · Expansion · People → compare records

**Task.** Document parties, insured property, providers and each person’s connection to the loss, using permitted records.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product siu.claimant-workup.RPT posted by siu.claimant-workup.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.identity · Confirm party identity

Insurance SIU · 5 · Expansion · People → compare records

**Task.** Verify identities and aliases against independent identifiers before linking people, addresses or prior claims.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product siu.identity.RPT posted by siu.identity.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.prior-claims · Prior claims review

Insurance SIU · 6 · Expansion · Evidence → review item

**Task.** Where access is authorized, compare prior losses for dates, property and overlap. Record why a match is relevant.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product siu.prior-claims.RPT posted by siu.prior-claims.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.ask · Search claim documents

Insurance SIU · 7 · Pilot · Case → search evidence

**Task.** Search the file for first notice, policy dates, earlier descriptions and documented changes in the amount claimed.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.loss-chronology · Loss chronology

Insurance SIU · 8 · Pilot · Case → chronology

**Task.** Build the sequence before, during and after the loss. Identify which event times come from independent records.

**Mobile work.** Retain original date wording, uncertainty, time zone and a source link for every event.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product siu.loss-chronology.RPT posted by siu.loss-chronology.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.source-vetting · Verify supporting records

Insurance SIU · 9 · Expansion · Evidence → review item

**Task.** Assess whether records are original, contemporary and independent. Seek confirmation of material invoices, images or reports.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product siu.source-vetting.RPT posted by siu.source-vetting.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.statements · Compare accounts

Insurance SIU · 10 · Pilot · Capture → interview or excerpt

**Task.** Compare accounts by specific detail. Identify which differences affect the claim and allow for innocent inconsistencies.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product siu.statements.RPT posted by siu.statements.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.euo-prep · Plan interview or examination

Insurance SIU · 11 · Expansion · Capture → interview or excerpt

**Task.** Prepare neutral interview questions and exhibits. Route any examination under oath through the appropriate authorized professional and record clarifications.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product siu.euo-prep.INT posted by siu.euo-prep.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.causation · Assess cause of loss

Insurance SIU · 12 · Expansion · Case → analysis

**Task.** Test whether the proposed cause and extent of loss fit the physical, documentary and specialist evidence.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product siu.causation.RPT posted by siu.causation.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.referral-report · SIU report and disposition

Insurance SIU · 13 · Pilot · Report → review and share

**Task.** Write the SIU report with established facts, unresolved indicators and alternative explanations. Send it for an authorized referral or claims decision.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product siu.referral-report.RPT posted by siu.referral-report.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### siu.recovery-actions · Track referrals and recoveries

Insurance SIU · 14 · Expansion · Case → next actions

**Task.** Where approved, log referrals, recovery requests, owners and acknowledgments.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product siu.recovery-actions.RPT posted by siu.recovery-actions.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.action-review · Review referral outcomes

Insurance SIU · 15 · Expansion · Case → next actions

**Task.** Check the referral response and actual recovery against expectations. Update the file if new evidence changes the assessment.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product siu.action-review.RPT posted by siu.action-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### siu.closure · Close SIU investigation

Insurance SIU · 16 · Pilot · Case → close or reopen

**Task.** Record the authorized disposition and outstanding issues, retain the file, and define the trigger for reopening.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product siu.closure.EXP posted by siu.closure.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.story-intake · Pitch a story

Journalist · 1 · Pilot · New case → scope and owner

**Task.** Pitch a precise public-interest question, agree the reporting scope with the editor and identify who could be affected.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product jrn.story-intake.IMP posted by jrn.story-intake.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.claim-board · Claims to check

Journalist · 2 · Pilot · Case → questions and gaps

**Task.** Break the proposed story into checkable claims. Give each a verification status and an owner.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product jrn.claim-board.RPT posted by jrn.claim-board.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.source-map · Sources and contacts

Journalist · 3 · Expansion · Case → map or list

**Task.** Map firsthand sources, subject experts, affected people and the parties whose conduct is questioned.

**Mobile work.** Show the selected relationship and its supporting source. Require review for suggestions.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product jrn.source-map.RPT posted by jrn.source-map.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.source-vault · Source documents

Journalist · 4 · Pilot · Evidence → add record

**Task.** Preserve original recordings, records and correspondence. Record attribution agreements and restrict access to confidential material.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product jrn.source-vault.PRS posted by jrn.source-vault.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.whos-who · Verify identity and affiliation

Journalist · 5 · Expansion · People → compare records

**Task.** Verify identities and affiliations before attributing a statement or linking a person to an organization.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product jrn.whos-who.RPT posted by jrn.whos-who.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.source-reliability · Assess source knowledge

Journalist · 6 · Expansion · Evidence → review item

**Task.** Ask how each source knows the fact, what incentives are present and whether apparently independent accounts share an origin.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product jrn.source-reliability.RPT posted by jrn.source-reliability.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.ask · Search story materials

Journalist · 7 · Pilot · Case → search evidence

**Task.** Search the story file for primary records or passages that could confirm or challenge each claim.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.interview-plan · Interview plan

Journalist · 8 · Expansion · Capture → interview or excerpt

**Task.** Prepare open questions and follow-ups, interview sources on agreed terms and log unanswered points.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product jrn.interview-plan.INT posted by jrn.interview-plan.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.transcript · Check transcript against recording

Journalist · 9 · Expansion · Capture → interview or excerpt

**Task.** Compare the transcript with the recording. Correct names, numbers and speaker attribution while preserving the original.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product jrn.transcript.RPT posted by jrn.transcript.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.quote-book · Quotes and attribution

Journalist · 10 · Pilot · Capture → interview or excerpt

**Task.** Select exact quotes with timestamps, context and agreed attribution. Check cuts or translations against the speaker’s meaning.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product jrn.quote-book.RPT posted by jrn.quote-book.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.data-desk · Reporting data and calculations

Journalist · 11 · Expansion · Case → analysis

**Task.** For a data story, clean the dataset and check denominators, exclusions, definitions and totals. Keep the calculation reproducible.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product jrn.data-desk.RPT posted by jrn.data-desk.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.chronology · Story chronology

Journalist · 12 · Expansion · Case → chronology

**Task.** Build the tick-tock of events, marking disputed times and the moment each actor could have known a fact.

**Mobile work.** Retain original date wording, uncertainty, time zone and a source link for every event.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product jrn.chronology.RPT posted by jrn.chronology.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.methods · Test the reporting premise

Journalist · 13 · Expansion · Case → analysis

**Task.** Use a structured check such as comparing alternate accounts of the pivotal event. Seek evidence from outside the original source chain.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product jrn.methods.RPT posted by jrn.methods.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.causal · Check a causal claim

Journalist · 14 · Expansion · Case → analysis

**Task.** Where the draft says one event caused another, test the mechanism and competing explanations. Narrow the language if only timing is established.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product jrn.causal.RPT posted by jrn.causal.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.fact-verification · Verify copy

Journalist · 15 · Pilot · Case → questions and gaps

**Task.** Verify each publishable sentence, figure, caption and quote against its evidence. Record what is confirmed, disputed or still open.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product jrn.fact-verification.RPT posted by jrn.fact-verification.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### jrn.reporting-gap · Reporting still to do

Journalist · 16 · Expansion · Case → questions and gaps

**Task.** Assign remaining reporting questions. Follow up or remove or qualify claims that cannot be supported before deadline.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product jrn.reporting-gap.RPT posted by jrn.reporting-gap.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.right-of-reply · Request for comment

Journalist · 17 · Pilot · Capture → interview or excerpt

**Task.** Put material allegations to the affected party, allow a meaningful opportunity to respond, and record the reply or contact attempts.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product jrn.right-of-reply.RPT posted by jrn.right-of-reply.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.publication-package · File copy for editing

Journalist · 18 · Pilot · Report → review and share

**Task.** Prepare the draft, attribution notes, fact-check memo, replies and supporting exhibits for editorial review.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product jrn.publication-package.PUB posted by jrn.publication-package.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.publication · Editorial decision

Journalist · 19 · Expansion · Report → review and share

**Task.** The responsible editor weighs verification, public interest, source safety and outstanding concerns, then publishes, holds or revises the story.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product jrn.publication.EXP posted by jrn.publication.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.correction-history · Corrections log

Journalist · 20 · Expansion · Report → review and share

**Task.** After publication, log challenges and verified errors against the exact published version.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product jrn.correction-history.RPT posted by jrn.correction-history.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.correction-actions · Issue a correction

Journalist · 21 · Expansion · Case → next actions

**Task.** For a material error, agree the correction, amend affected versions and record what readers were told.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product jrn.correction-actions.RPT posted by jrn.correction-actions.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### jrn.correction-review · Check corrected versions

Journalist · 22 · Expansion · Case → next actions

**Task.** Check that corrections reached derivative stories, graphics and distribution channels, then close or reopen the issue.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product jrn.correction-review.RPT posted by jrn.correction-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.protocol · Research question and plan

Researcher / historian · 1 · Pilot · New case → scope and owner

**Task.** Define the historical or research-integrity question, unit of analysis, period, search strategy, inclusion rules and intended output.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product res.protocol.IMP posted by res.protocol.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.corpus-catalogue · Source catalogue

Researcher / historian · 2 · Pilot · Evidence → add record

**Task.** Inventory archives, collections, editions, datasets or study records. Record access limits and known gaps.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product res.corpus-catalogue.RPT posted by res.corpus-catalogue.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.metadata · Archival references

Researcher / historian · 3 · Pilot · Evidence → add record

**Task.** Capture creator, repository, shelf mark, date, language, version and provenance so another researcher can locate each item.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product res.metadata.RPT posted by res.metadata.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.screening · Selection and exclusion log

Researcher / historian · 4 · Expansion · Evidence → review item

**Task.** Apply the agreed inclusion rules, log exclusions with reasons and record inaccessible material.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product res.screening.RPT posted by res.screening.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.source-criticism · Source criticism

Researcher / historian · 5 · Expansion · Evidence → review item

**Task.** Examine who produced each source, for whom, when and for what purpose. Identify copied accounts and later revisions.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product res.source-criticism.RPT posted by res.source-criticism.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.transcription · Transcriptions and annotations

Researcher / historian · 6 · Pilot · Capture → interview or excerpt

**Task.** Transcribe or translate selected passages, preserving original wording, uncertain readings and page or image references.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product res.transcription.RPT posted by res.transcription.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### res.authority-control · Name and place authorities

Researcher / historian · 7 · Expansion · People → compare records

**Task.** Create authority records for name variants, changed place names and ambiguous identities.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product res.authority-control.RPT posted by res.authority-control.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.ask · Search the corpus

Researcher / historian · 8 · Pilot · Case → search evidence

**Task.** Query the defined corpus, record search variants and follow promising references back to the originals.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.extraction · Extract and code observations

Researcher / historian · 9 · Expansion · Case → analysis

**Task.** Extract observations into a consistent coding table. For an integrity inquiry, link each reported result to the data or method that should support it.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product res.extraction.RPT posted by res.extraction.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.methods · Research methods

Researcher / historian · 10 · Expansion · Case → analysis

**Task.** Choose a method appropriate to the question. For reproducibility work, rerun the specified analysis where inputs and permissions allow and record discrepancies.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product res.methods.RPT posted by res.methods.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.chronology · Chronology and periodisation

Researcher / historian · 11 · Expansion · Case → chronology

**Task.** Build a chronology and justify proposed period boundaries. Distinguish event dates from later descriptions.

**Mobile work.** Retain original date wording, uncertainty, time zone and a source link for every event.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product res.chronology.RPT posted by res.chronology.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.prosopography · Collective biography

Researcher / historian · 12 · Expansion · Case → map or list

**Task.** Where group patterns matter, build comparable biographies and examine relationships, gaps and selection bias across the group.

**Mobile work.** Show the selected relationship and its supporting source. Require review for suggestions.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product res.prosopography.RPT posted by res.prosopography.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.interpretation · Compare interpretations

Researcher / historian · 13 · Pilot · Case → analysis

**Task.** Compare rival interpretations against the same sources and identify what each explains poorly.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product res.interpretation.RPT posted by res.interpretation.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.alternative · Alternative reconstructions

Researcher / historian · 14 · Expansion · Case → questions and gaps

**Task.** Test plausible alternative reconstructions, documenting what evidence would distinguish them.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product res.alternative.RPT posted by res.alternative.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.causal · Assess causation

Researcher / historian · 15 · Expansion · Case → analysis

**Task.** Assess the evidence for proposed causes, contextual conditions and confounders. Describe the limits of inference.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product res.causal.RPT posted by res.causal.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.bibliography · Bibliography and citation check

Researcher / historian · 16 · Pilot · Report → review and share

**Task.** Audit every quotation, figure and key conclusion against the cited edition, page, archive item or dataset version.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product res.bibliography.PRS posted by res.bibliography.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.edition · Annotated edition or report

Researcher / historian · 17 · Expansion · Report → review and share

**Task.** Produce the annotated edition, scholarly account or integrity report. Include methods, source notes, counterevidence and unresolved questions.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product res.edition.EDN posted by res.edition.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.errata · Errata

Researcher / historian · 18 · Expansion · Case → next actions

**Task.** Log later corrections, corrected readings or changed data against the issued version.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product res.errata.RPT posted by res.errata.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.errata-review · Review effects of corrections

Researcher / historian · 19 · Expansion · Case → next actions

**Task.** Check whether each correction changes the argument, tables, chronology or annotations. Update linked passages.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product res.errata-review.RPT posted by res.errata-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### res.matter-closure · Archive research project

Researcher / historian · 20 · Pilot · Case → close or reopen

**Task.** Archive the corpus description, permitted materials, search log and issued work so another researcher can reconstruct the inquiry.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product res.matter-closure.EXP posted by res.matter-closure.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.research-plan · Research question and plan

Genealogist · 1 · Pilot · New case → scope and owner

**Task.** Frame one identifiable question about a person, relationship, place and period. List relevant jurisdictions and record types.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product gen.research-plan.IMP posted by gen.research-plan.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.research-log · Research log

Genealogist · 2 · Pilot · Evidence → add record

**Task.** Start a research log with repositories, collections, search variants, coverage and results, including unsuccessful searches.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product gen.research-log.LOG posted by gen.research-log.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.originals · Source citations and images

Genealogist · 3 · Pilot · Evidence → add record

**Task.** Capture full citations and the original image or reference for every record. Preserve collection context, page and entry number.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product gen.originals.PRS posted by gen.originals.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.ask · Search family records

Genealogist · 4 · Pilot · Case → search evidence

**Task.** Search family records and extend the search to relevant civil, religious, census, probate or land collections where available.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.ancestor-profile · Person profile

Genealogist · 5 · Expansion · People → compare records

**Task.** Build a candidate profile from dated facts, residences, occupation, associates and relatives. Mark family tradition as attributed information.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product gen.ancestor-profile.RPT posted by gen.ancestor-profile.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.source-analysis · Evaluate a source

Genealogist · 6 · Expansion · Evidence → review item

**Task.** Assess the source, informant and timing of each assertion. Identify derivative records that repeat the same underlying information.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product gen.source-analysis.RPT posted by gen.source-analysis.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.same-person · Compare same-name candidates

Genealogist · 7 · Pilot · People → compare records

**Task.** Compare same-name candidates across age, occupation, residence and associates. Keep plausible candidates distinct until evidence resolves identity.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product gen.same-person.RPT posted by gen.same-person.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.family-lines · Family relationships and timeline

Genealogist · 8 · Expansion · Case → map or list

**Task.** Lay families, places and events on a timeline. Identify impossible overlaps, missing generations and jurisdiction changes.

**Mobile work.** Show the selected relationship and its supporting source. Require review for suggestions.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product gen.family-lines.RPT posted by gen.family-lines.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.evidence-notes · Correlate evidence

Genealogist · 9 · Expansion · Capture → interview or excerpt

**Task.** Correlate independent records in a table showing how each bears on the exact relationship or identity question.

**Mobile work.** Allow reviewed manual entry, record speaker or attribution and link the underlying page or timecode.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product gen.evidence-notes.RPT posted by gen.evidence-notes.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.conflicts · Resolve conflicting evidence

Genealogist · 10 · Pilot · Case → questions and gaps

**Task.** Explain conflicting dates, names or parents by returning to the original entries and testing the informants’ knowledge.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product gen.conflicts.RPT posted by gen.conflicts.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.methods · Plan a search strategy

Genealogist · 11 · Expansion · Case → analysis

**Task.** Where direct records are sparse, investigate associates, neighbors, witnesses or collateral relatives and log the reasoning.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product gen.methods.RPT posted by gen.methods.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.migration · Investigate migration

Genealogist · 12 · Expansion · Case → chronology

**Task.** If migration matters, test suggested motives against dated local evidence and record uncertainty about personal intentions.

**Mobile work.** Retain original date wording, uncertainty, time zone and a source link for every event.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product gen.migration.RPT posted by gen.migration.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.to-do · Next searches

Genealogist · 13 · Expansion · Case → next actions

**Task.** Prioritize the next archive, missing record or candidate to test. Repeat the search and correlation until further work is unlikely to change the answer or an access limit intervenes.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product gen.to-do.RPT posted by gen.to-do.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.proof-argument · Write proof argument

Genealogist · 14 · Pilot · Report → review and share

**Task.** Write a cited proof argument explaining the search, correlation, competing candidates and resolution of material conflicts.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product gen.proof-argument.RPT posted by gen.proof-argument.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### gen.to-do-review · Review the proof conclusion

Genealogist · 15 · Expansion · Case → next actions

**Task.** Evaluate whether the work answers the original question. Label it unresolved when a material conflict or search gap remains.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product gen.to-do-review.RPT posted by gen.to-do-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### gen.close-question · Complete research question

Genealogist · 16 · Pilot · Case → close or reopen

**Task.** Deliver the conclusion, citations, research log and remaining leads. Record what new evidence would justify revision.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product gen.close-question.EXP posted by gen.close-question.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.personal-records · Start my file

Individual / family · 1 · Pilot · New case → scope and owner

**Task.** Name the immediate problem, such as a rejected reimbursement, tenancy dispute or missing certificate. Gather the records already held.

**Mobile work.** Create offline, confirm scope and assignment, then reopen under the same role.

**Acceptance check.** Reopen the newly created record with the same role, scope and assignment.

**Existing completion rule.** work product ind.personal-records.IMP posted by ind.personal-records.open: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.document-vault · Original documents

Individual / family · 2 · Pilot · Evidence → add record

**Task.** Keep the original files in a personal vault and record who sent each item and when. Use copies for annotations and sharing.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the source version, provenance, access context and handling record.

**Existing completion rule.** work product ind.document-vault.PRS posted by ind.document-vault.seal: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.document-versions · Document versions

Individual / family · 3 · Expansion · Evidence → add record

**Task.** Identify current, superseded and corrected versions of official documents. Preserve the version in force when the disputed event happened.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product ind.document-versions.RPT posted by ind.document-versions.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.career-education · Work and education

Individual / family · 4 · Expansion · Evidence → add record

**Task.** For a work or education matter, group appointment letters, payslips, qualifications and correspondence by employer or institution.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product ind.career-education.RPT posted by ind.career-education.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.family-records · Family papers

Individual / family · 5 · Expansion · Evidence → add record

**Task.** For a family matter, group records by person and relationship. Check who is authorized to receive sensitive material.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Reopen the named person's role and source-backed details within this file.

**Existing completion rule.** work product ind.family-records.RPT posted by ind.family-records.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.property · Property papers

Individual / family · 6 · Expansion · Evidence → add record

**Task.** For a property matter, connect agreements, receipts, notices, inspections and dated photographs to the correct property.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product ind.property.RPT posted by ind.property.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.insurance · Insurance papers

Individual / family · 7 · Expansion · Evidence → add record

**Task.** For an insurance matter, link the applicable policy version, claim, submitted documents, insurer replies and payment history.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save a named schedule or register and reopen a row at its original source.

**Existing completion rule.** work product ind.insurance.RPT posted by ind.insurance.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.health-scope · Health papers and access

Individual / family · 8 · Expansion · Evidence → add record

**Task.** Where health records are relevant, choose the people, dates and documents needed and restrict access to the selected material.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product ind.health-scope.RPT posted by ind.health-scope.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.applications · Applications and complaints

Individual / family · 9 · Expansion · Evidence → add record

**Task.** Create a record for each application, claim or complaint. Track the reference number, recipient, submission, acknowledgment and status.

**Mobile work.** Archive scans and notes exist. Add case selection, provenance, custody and the specified professional fields.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product ind.applications.RPT posted by ind.applications.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.reminders · Dates and reminders

Individual / family · 10 · Pilot · Case → next actions

**Task.** Record deadlines, appointments, renewals and promised responses from the source documents. Set reminders with time for follow-up.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Save the actual worksheet, issues or questions and preserve the author's reasoning.

**Existing completion rule.** work product ind.reminders.RPT posted by ind.reminders.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.name-resolution · Check names on documents

Individual / family · 11 · Expansion · People → compare records

**Task.** Reconcile spelling variations, former names and identifiers so documents are matched to the right person.

**Mobile work.** Show both source records, explain uncertainty and preserve the ability to separate mistaken matches.

**Acceptance check.** Retain candidate identities and reasons, with a reversible reviewed match.

**Existing completion rule.** work product ind.name-resolution.RPT posted by ind.name-resolution.record: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.doc-reliability · Check a document

Individual / family · 12 · Expansion · Evidence → review item

**Task.** Verify sender, date and version before relying on a scan, forwarded message or unofficial copy.

**Mobile work.** Keep each decision attached to its source revision. Require a reason and show pending review separately.

**Acceptance check.** Save an assessment tied to a particular item or assertion and its reasons.

**Existing completion rule.** work product ind.doc-reliability.RPT posted by ind.doc-reliability.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.personal-chronology · What happened when

Individual / family · 13 · Expansion · Case → chronology

**Task.** Build a simple chronology of what was requested, what was sent and what response followed. Attach a supporting record to each event.

**Mobile work.** Retain original date wording, uncertainty, time zone and a source link for every event.

**Acceptance check.** Open a dated event, relationship or transaction and reproduce the supporting link.

**Existing completion rule.** work product ind.personal-chronology.RPT posted by ind.personal-chronology.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.ask · Find an answer in my papers

Individual / family · 14 · Pilot · Case → search evidence

**Task.** Ask a specific question such as which receipt proves submission. Open the cited record and verify the answer.

**Mobile work.** Existing archive search is partial. Add scoped coverage, exact citations and a recorded no-result path.

**Acceptance check.** Open the cited passage and show the coverage or unanswered portion.

**Existing completion rule.** lookup: finishes with a scoped answer or a documented no-result search (no document required)

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.conflicts-gaps · What is missing or inconsistent?

Individual / family · 15 · Expansion · Case → questions and gaps

**Task.** List discrepancies and missing items. Request a duplicate receipt, written explanation or corrected certificate as needed.

**Mobile work.** Display conflicting passages, name the unresolved point and open the relevant follow-up from the current screen.

**Acceptance check.** Link opposing statements or missing material, a next action and its disposition.

**Existing completion rule.** work product ind.conflicts-gaps.RPT posted by ind.conflicts-gaps.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.methods · Compare requirements with what I sent

Individual / family · 16 · Expansion · Case → analysis

**Task.** Use a simple checklist or side-by-side comparison to test what the office required against what was submitted.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Persist method inputs, assumptions and result in the professional work product.

**Existing completion rule.** work product ind.methods.RPT posted by ind.methods.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.why · Why was my request declined?

Individual / family · 17 · Expansion · Case → analysis

**Task.** Compare possible reasons for the problem with the documented reason. Record what still needs confirmation.

**Mobile work.** Use a focused worksheet with source links, assumptions and a human-reviewed conclusion. Preserve incomplete results.

**Acceptance check.** Keep the proposed mechanism, alternatives and unresolved links with the reviewed conclusion.

**Existing completion rule.** work product ind.why.RPT posted by ind.why.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.fix-it · My next steps

Individual / family · 18 · Pilot · Case → next actions

**Task.** Create a fix-it list with the next action, recipient, due date and proof of submission needed.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Persist action, owner, due date and expected evidence of completion.

**Existing completion rule.** work product ind.fix-it.RPT posted by ind.fix-it.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Selected Mac output inspected in CS5. Mobile completion remains unverified.

### ind.secure-share · Share a redacted copy

Individual / family · 19 · Pilot · Report → review and share

**Task.** Prepare the minimum necessary packet, redact unrelated private details, inspect the copy and record what was shared with whom.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product ind.secure-share.EXP posted by ind.secure-share.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.fix-review · Check the outcome

Individual / family · 20 · Expansion · Case → next actions

**Task.** Check the actual result, such as money credited or a corrected certificate received. Follow up when acknowledgment alone leaves the problem open.

**Mobile work.** Record owner, due date, status and basis. Distinguish acknowledgement, resolution and independent review.

**Acceptance check.** Record actual verification evidence and the reviewer's decision including a failed outcome.

**Existing completion rule.** work product ind.fix-review.RPT posted by ind.fix-review.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.emergency-pack · Emergency binder

Individual / family · 21 · Expansion · Report → review and share

**Task.** If emergency access is a separate goal, prepare an up-to-date emergency binder with contacts and essential records for a trusted recipient.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product ind.emergency-pack.ARC posted by ind.emergency-pack.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.legacy-archive · Family handover binder

Individual / family · 22 · Expansion · Report → review and share

**Task.** If planning a family handover, index key records, their locations, update dates and intended recipients in a legacy binder.

**Mobile work.** Check audience and scope, preview redactions and preserve an issued revision with its delivery record when applicable.

**Acceptance check.** Reopen the reviewed version, its sources, decision and intended recipient.

**Existing completion rule.** work product ind.legacy-archive.ARC posted by ind.legacy-archive.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.

### ind.close-matter · Finish my file

Individual / family · 23 · Pilot · Case → close or reopen

**Task.** Record the final response or unresolved outcome, retain the issued packet and keep any future renewal or appeal reminder active.

**Mobile work.** Retain unresolved issues, basis for completion, outstanding reminders and a reversible closure record.

**Acceptance check.** Persist the closure reason, unresolved items and reopening history.

**Existing completion rule.** work product ind.close-matter.EXP posted by ind.close-matter.produce: Ready to prepare / Draft / Needs reconciliation / Reviewed

**Baseline.** Mac completion rule checked in CS5. Mobile completion remains unverified.
