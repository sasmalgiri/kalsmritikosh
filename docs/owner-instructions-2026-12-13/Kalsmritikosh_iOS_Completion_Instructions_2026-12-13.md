# Kalsmritikosh | Complete the iPhone and iPad app

**Engineering instructions · 13 December 2026**  
Repository [sasmalgiri/kalsmritikosh](https://github.com/sasmalgiri/kalsmritikosh) · [investigations-next at 970528c2](https://github.com/sasmalgiri/kalsmritikosh/tree/970528c28100bf8054e6eee87bd6a3ef833fc970) · iOS and iPadOS 18 minimum in the reviewed companion target.

## 1. Mandate for the coding agent

Implement and test the full scope in this document. Begin with the four critical follow-ups in §3. Finish the companion release work in §§4–6 and continue through standalone S1–S7 in §7, the nine professional journeys and all 168 jobs in Appendix A. The earlier C01–C12 result covers only the companion. Its scope boundary does not apply to this assignment.

The final product must let a person with only an iPhone start a real investigation offline, admit evidence, verify an observation against its source, resolve or document a gap, create a report and reopen the saved case. iPad must support the same work with an adaptive layout. Keep Mac integration optional. Keep personal archive sync, read-only snapshots and previous Mac functionality working.

**Two independent decisions.** A companion beta can test archive and snapshot work while standalone development continues. A public companion listing must explain the Mac dependency and scope of each feature. The standalone edition needs a successful phone-only journey and real acceptance evidence for every advertised capability. A companion sign-off does not finish this assignment.

### Start here

1. Read the current branch, working tree and project instructions. Compare the actual checkout with the baseline above. Preserve unrelated changes. If a defect was fixed later, verify its regression test and record the commit instead of implementing a duplicate change.
2. Inspect `docs/owner-instructions-2026-12-12/IOS_COMPANION_RESULT.md`, the current viewer scheme, the source files named below, the Mac job definitions and the CI workflow. Check the current minimum OS and both targets’ entitlements before changing anything. Use the existing viewer bundle identity unless the owner explicitly approves a separate listing or migration.
3. Create `docs/ios-release/STATUS.md` with one row for each critical fix, each companion check, S1–S7, each physical-device run and distribution task. Create `docs/ios-release/JOBS.csv` from Appendix A. Preserve the stable job IDs and professional order. Include phase, implementation paths, tests, device/build, expected outcome, observed outcome, evidence, owner and remaining blocker. Track feature implementation, acceptance and release approval separately.
4. Use small reviewable changes. For each defect, reproduce with a fixture, save the failing result, implement, rerun, then run related Mac and iOS checks. Record a precise technical blocker for anything that cannot be executed. Continue independent work while waiting for hardware, native reviewers, signing access or business decisions.
5. Use synthetic cases, temporary stores, disposable test keys and isolated provider folders. Keep sensitive content, real user data, signing credentials, private keys, passphrases and personal paths out of evidence, source control and CI logs. Work locally within the task. Uploading builds, sending invitations, publishing pages, changing live products, accepting agreements and releasing require separate authorisation from the owner.

## 2. What to keep and where to work

At the audited revision the companion already has a Start tab, a fictional sample, protected drafts, signed and encrypted version-2 packages, case-limited Mac exports, signer recognition, paged searches, source-anchored quotes, acknowledgement states, conflict controls, preview cleanup, a default icon and localised strings. Preserve this work and test the remaining failure paths.

| Area | Files or targets to inspect first |
|---|---|
| iOS screens and lifecycle | `KalsmritikoshViewer/ViewerShell.swift`, `SyncLibraryView.swift`, `ContentView.swift`, `ViewerSample.swift`, `ViewerText.swift` |
| Archive access and saving | `KalsmritikoshViewer/SyncLibrary.swift`, `SnapshotLedger.swift`, `SnapshotVerifier.swift` |
| Shared persistence and sync | `SyncCore/CompanionWork.swift`, `CompanionPackage.swift`, `SyncFormat.swift`, `SyncReplay.swift`, `SyncStore.swift`, `SyncCrypto.swift` |
| Mac partner | `Kalsmritikosh/App/CompanionPackageExport.swift`, `Kalsmritikosh/UI/CompanionExportSheet.swift`, `Kalsmritikosh/Sync/SyncEngine.swift` |
| Build and tests | `Kalsmritikosh.xcodeproj`, shared scheme `KalsmritikoshViewer`, `.github/workflows/build-and-guard.yml`, `KalsmritikoshTests/IOSCompanionTests.swift`, `SyncTests.swift` and `CompanionViewerRoundTripTests` |
| Release material | `KalsmritikoshViewer/PrivacyInfo.xcprivacy`, `Viewer.xcstrings`, viewer InfoPlist catalogue, `docs/privacy.html`, `docs/support.html`, `release/PRIVACY_POLICY.md`, `release/SUPPORT.md`, `release/APP_PRIVACY_LABEL.md` |

Use the actual identifiers in the current project. New test names and file locations below are proposed. Keep existing deployments readable. Do not overwrite an archive or recreate its key because migration failed.

## 3. Four critical fixes before using real evidence

### P0-01 · A partial scan must never look complete

**Trace.** `DocumentScanner` passes images to `stageScan`. An image conversion failure can skip a page. A local save failure can return a partially populated draft. `saveScan` compares the PDF with that smaller list. A three-page scan could therefore appear successful with two pages.

**Implement in order**

1. Capture the camera’s original page count before any conversion. Store it with a new scan ID, archive ID, ordered page slots, per-page status and a completion state. Record the expected original ordinal before encoding each page. Handle zero pages as a cancelled or failed capture.
2. Stage each page to a protected temporary file. Validate decoding, record digest and ordinal, then commit that slot atomically. Keep only a bounded number of page images in memory. Persist enough metadata to distinguish a fully staged scan from an interrupted one. Do not silently skip a conversion or write error.
3. Return an explicit complete, incomplete or failed result. The UI may automatically call final save only on complete. Show “2 of 3 pages saved. Page 2 needs attention.” Keep good pages. Offer retry, replace missing page and discard with confirmation. If the camera has not delivered pages yet, explain that they cannot be recovered. Never promise recovery for bytes that did not reach storage.
4. At retry and before publication, verify every expected ordinal exactly once, page digests, successful PDF construction and a read-back of the PDF page count. Reject incomplete output. A deliberate change of the page set creates a reviewed revision. Older drafts with no expected count require review before export.
5. Reuse the operation ID across retry. If the folder write succeeded before a crash, reconcile it before writing again. A local save, a folder write and a peer acknowledgement are separate outcomes. Keep the last recoverable copy until durable success.

**Acceptance tests**

- `scanMiddlePageFailure` supplies A, B, C and fails B separately at encoding, page write and metadata write. Assert no completed PDF, no publication and no successful receipt. After retry read back A, B, C in order, once.
- `scanInterruptionRecovery` terminates at each boundary including after the last page, after storing PDF bytes and before marking the operation complete. Relaunch and check recovery without duplicates. Include full disk, denied camera, damaged page, repeated retry and legacy draft cases.
- `noteDraftWriteFailure` makes the draft store unavailable or unwritable. A failed optional save must never claim “kept on device” without a recoverable draft. Retain editor text and warn before leaving.

### P0-02 · Isolate unsaved work by archive

**Trace.** The draft store is shared across folders. A draft carries its operation but lacks the originating store ID. Opening a different folder can expose an old draft to Retry. An asynchronous write can also complete after the active store changes.

**Implement in order**

1. Bind drafts, operation logs, cached results, conflict copies and pending work to the authenticated store identity from `store.info.storeID`. Add case ID and source revision where applicable. Use an archive-specific protected directory and a versioned record. Folder path, displayed name and device ID are insufficient identifiers.
2. Load and display only entries for the verified open archive. If a legacy record has no provable origin, place it in protected recovery. Never auto-assign it to the next folder. Allow an explicit, reviewed local recovery with destination confirmation. Preserve unreadable items for recovery.
3. Capture the store identity and session generation at the start of each operation. Pass the same store through blob write, batch write and acknowledgement handling. Recheck after suspension and before changing the UI. On mismatch stop and preserve work for its owner. Serialise sequence allocation and writes per archive and device.
4. On lock, disconnect or switch, cancel stale work and clear visible drafts, previews, queries and operation details. Allow safe disconnect with local work retained under its original identity. Provide a separate confirmed discard. Report cleanup failures.

**Acceptance tests**

- `draftIsolationAcrossArchives` creates offline drafts in A, makes A unavailable, then opens B with the same folder name. No A title, text, scan, operation or retry appears in B. Reconnect A and recover exactly once.
- `switchDuringSave` suspends after a blob write, switches to B and resumes. No B batch references A. A late acknowledgement from A cannot advance B. Include renamed folders, revoked access, new keys, interrupted migration and duplicate retries.

### P0-03 · Keep protected information locked when authentication is unavailable

**Trace.** In `PrivacyGuard.unlock()`, the current unavailable-authentication branch clears the lock. Startup also begins with an unlocked state. The cover targets the first connected window scene. Verify the full lifecycle, including cold start and iPad windows.

**Implement in order**

1. Establish a single access decision used by screens, imports, deep links, previews, restoration and background callbacks. When locking is enabled, protect existing archive contents before first presentation. Permit public setup, help and the isolated fictional sample without exposing archive data.
2. Use an injectable authentication service. Success for the current session is the only automatic unlock. Policy unavailable, no device passcode, cancellation, lockout, system error and stale responses all leave the archive protected. Offer Retry, safe exit and instructions for configuring device authentication. Any alternate recovery must independently authenticate the archive owner.
3. Protect each scene during inactivity and backgrounding. Invalidate outstanding unlock callbacks, remove decrypted previews and block late UI updates. Ensure lock settings cannot be weakened from a locked session. Avoid repeated prompts caused by the authentication sheet’s own lifecycle.
4. On a device without suitable authentication, explain the limitation before opening protected material. Preserve data. Do not erase drafts, silently turn off locking or dismiss the cover as recovery.

**Acceptance tests**

- `authenticationUnavailableRemainsLocked` covers every non-success outcome, relaunch, saved folder restoration and stale callback. No protected title, thumbnail, note or passage is presented visually or through accessibility.
- `scenePrivacy` covers two iPad windows, app-switcher snapshot, Quick Look, background during unlock and return from a permission prompt. Perform the lock and passcode checks on physical devices using test data.

### P0-04 · “Keep both” must preserve both versions

**Trace.** `resolveConflict` may continue when the other version cannot be read. The UI ignores the return value. Replay can close a conflict when a later edit is based on just one version.

**Implement in order**

1. Freeze the conflict ID, source store, note identity and competing revision hashes. A missing version is an error, never empty text. Disable resolution while loading. Make Keep this version and Keep both unambiguous.
2. Before Keep both, read and validate both versions. If either is missing, corrupt, offline or changed, keep the conflict open, identify the unavailable version and offer retry. Recheck the latest version set immediately before committing. Preserve additional concurrent versions.
3. Persist a single logical resolution with stable operation ID, both input hashes and both resulting note identities. Prefer one compatible batch. Where multiple writes are unavoidable, persist a recoverable pending transaction and close the conflict only after both outputs are durable. Never overwrite a pre-existing “other version” note. Preserve original formats or explicitly retain the original bytes with a labelled conversion.
4. Update replay and the Mac consumer together. Handle older clients safely through compatible records or an explicit format gate. Retain source history, distinguish pending from applied and display failures until recovery. Prevent an unrelated ordinary save from clearing a pending conflict.
5. Check the actual return value in the UI. Reload from the new revision by identity only after success. Retry must resume the same operation.

**Acceptance tests**

- `keepBothRequiresTwoReadableVersions` makes either blob unavailable. Assert no successful resolution and both history entries retained. Restore availability, retry and read back both exact contents on phone and Mac.
- `keepBothInterrupted` fails after the first write, restarts, retries twice and replays out of order. Include a naming collision, third edit and delayed acknowledgement. Exactly two intended outputs remain for a two-version conflict. Preserve a third concurrent edit for explicit review.

## 4. Close the remaining companion gaps

### C03 · Prove what left the case

Work in the Mac export sheet, package builder, case log and viewer together. The current backup entry is useful, but it does not give the case owner a complete disclosure history.

1. Bind the review to a versioned snapshot of case ID, recipient, actor, authority, permission, exact source revisions, intended originals, inclusions, exclusions and reasons. Clear permission when the selected case, recipient, source set or package options change. Discard late preview responses for earlier selections.
2. Check current access, privilege, restrictions and revision membership again at export. The current readable-original selection has a path that accepts a readable local URL. Verify the actual bytes being packaged against the approved revision digest, including fast local files. Use a verified immutable copy or check the digest of the same byte stream being encrypted. If the item changed, is missing or cannot be verified, require a revised preview. Never silently substitute a newer file or certify all originals included.
3. Stage the encrypted package privately, verify the manifest and signature, and record a pending event with a stable issue ID before making it available. On successful publication record a final event in the appropriate case history. Keep the backup inventory. Store UTC time, actor, recipient, case ID, purpose, source-version IDs, omissions, package format, approval revision, manifest digest and outcome. Restrict access to recipient information. Exclude passphrases, keys and source contents from logs.
4. Distinguish prepared, exported, sent and received. A file created locally proves only export. Reconcile a crash or case-log failure without duplicate issues. Show “Exported, record pending” when warranted. A personal archive export remains separate from a disclosure to another person.
5. Test two cases, a restricted attachment, a privilege change after preview, a replaced file at the same path, a failed encryption, an interrupted write, a failed audit insert and replay. Compare approved items, actual package and final event. Examine filenames, index, previews and decrypted contents of a synthetic package. No unapproved material may travel.

### Remaining regression checks

| Area | Required proof before claiming completion |
|---|---|
| C01, C04, C08 | All four P0 regressions pass. Exercise real lock, storage pressure, interruptions, two devices editing offline and provider recovery. |
| C02, C07 | New originals and sensitive names remain encrypted. Tampering, wrong passphrases, unknown or changed signers and missing files are handled visibly. Older snapshots open with an accurate warning about unprotected originals. |
| C05 | Reach document 5,001 and matching passage 201. Check stable paging, no duplicate results, failed queries, unavailable material, absent OCR and accurate coverage. |
| C06 | A typed note remains a note. Repeated text requires selecting the occurrence. Quotes reopen the correct source version. Changed evidence invalidates prior verification. |
| C09 | Measure mixed archives at 100, 1,000 and 5,000 items on the oldest supported phone. Check cancellation, pause, paging, memory pressure and relaunch. If reindexing or memory use fails the target, add a protected, revision-aware persistent index with migration and cleanup. |
| C10 | A fresh install opens the fictional sample without a Mac. Recreate the sample after removal. Test wrong passphrase, a missing folder and no network. Keep sample and real stores separate. |
| C11 | Audit all new and existing viewer, permission, error, recovery, accessibility and sharing strings. Localise the four fixes. Record reviewer and outstanding terminology by language. Test large text and VoiceOver. |
| C12 | Keep the assigned app icon and verify its appearance in the built product. Validate the privacy and support pages, entitlements, signed archive, actual installation and review materials. Dedicated dark and tinted artwork is optional. |

## 5. Automated tests and physical-device checks

### Build the missing iOS test path

1. Keep the Mac shared-logic suites. Add an iOS unit-test target and an iOS UI-test target for the viewer. Suggested names are `KalsmritikoshViewerTests` and `KalsmritikoshViewerUITests`. Configure their host, dependencies, target membership and a shared Test action in the viewer scheme. Avoid duplicate app entry points. Ensure CI discovers and executes nonzero tests for both.
2. Inject synthetic camera pages, file-write failures, authentication outcomes, a clock and sync provider through test-only boundaries. Never ship a launch argument that unlocks production data. Test actual SwiftUI screens as well as shared logic. Assert user-visible state, saved bytes and what happens after reopening.
3. Add an iOS job to CI. Run focused regressions on pull requests, then the full supported destination matrix for a release candidate. Keep Mac CI and existing unsigned iOS builds. Do not run every Mac test under an iOS destination. Save test results and sanitised failure attachments. Treat cancellation, skipped required tests, unavailable destinations and zero tests as unverified.
4. Validate all expected localisations in the built bundle, including relevant permission strings. The earlier workflow’s check of one language is insufficient to demonstrate all 11. Verify the privacy manifest, sample archive, icon, bundle ID, version and build number, device families and SQLCipher availability by opening a fixture in the installed app.

**Example commands on a Mac with Xcode, after wiring the Test action.** Run from repository root. Select a real available simulator identifier for each run. Use separate result bundles. The device build here is unsigned.

```bash
set -euo pipefail
project=Kalsmritikosh.xcodeproj
scheme=KalsmritikoshViewer
xcodebuild -version
xcodebuild -project "$project" -scheme "$scheme" -showdestinations
xcrun simctl list devices available
: "${IOS_SIMULATOR_UDID:?Set IOS_SIMULATOR_UDID from the available devices}"
out="$(mktemp -d)"
xcodebuild -project "$project" -scheme "$scheme" -configuration Debug \
  -destination "platform=iOS Simulator,id=$IOS_SIMULATOR_UDID" \
  -derivedDataPath "$out/derived" -resultBundlePath "$out/ios.xcresult" test
xcodebuild -project "$project" -scheme "$scheme" -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$out/release" \
  CODE_SIGNING_ALLOWED=NO build
printf 'Review results at %s\n' "$out"
```

### Device acceptance plan

Use the same candidate revision throughout. Record model, OS version, build number, commit, language, test ID, observed result, evidence link and tester. Repeat any affected tests after fixes. A simulator pass cannot sign off hardware behaviours.

| ID | Setup | Run and record |
|---|---|---|
| D01 | Small physical iPhone at the iOS 18 floor | Fresh install, upgrade with existing drafts, cold start, wrong passphrase, no network, largest text, VoiceOver, unlock and cancellation. |
| D02 | Current iPhone | Camera denied and accepted, three-page scan, insufficient storage, interrupted local and folder saves, preview protection, authentication unavailable, app switching and relaunch. |
| D03 | iPad | Portrait, landscape, split view, two scenes if enabled, hardware keyboard, large text, accessible map list, focus and return to the correct document. |
| D04 | Phone and Mac with iCloud Drive | Offline edits on both sides, delayed uploads, repeated batches, incoming conflict, missing second blob, Keep both, rename/revoke folder, reconnect, confirmation on each device. |
| D05 | Phone and Mac with another supported Files provider | Repeat D04 and test placeholders, lost access, unavailable data, duplicated names, replacing A with B and return to A. No cross-archive data. |
| D06 | Oldest supported device | Measure cold and warm search, time to first usable result, peak memory, storage, battery/thermal warnings and indexing time for the three C09 sizes. Record actual data and compare before/after changes. |
| D07 | Recipient package | Open a signed one-case fixture, compare fingerprint, verify permitted originals and exclusions, check the Mac case history and recover from an interrupted issue. |
| D08 | Upgrade and recovery | Migrate the last available companion data, recover old and incomplete drafts, restore a backup into an isolated device profile, then verify evidence digests and prior receipts. |

**Performance acceptance.** Before testing, publish proposed budgets per device tier and workload. At every size reject a crash, unresponsive cancellation, silent truncation, lost captured material or results belonging to another scope. Use a small prepared case for the proposed usability goals of a cited fact in five minutes, a verifiable draft in fifteen and a clear next action within thirty seconds of returning. Record failures and the actual participants tested. These are product targets.

## 6. Signed distribution, public wording and approvals

### Engineering team

- Prepare updated privacy and support copy in the repository, including the public HTML and maintained source documents. Check current URLs and actual menu paths. Explain the difference between personal sync, a read-only snapshot and a case package. Describe local scan drafts, temporary previews, lock choices, local key storage, retention, deletion, backups, shared copies, transfer by the chosen folder provider, and legacy snapshot limitations. Explain what survives disconnect and what happens if the passphrase is lost. Describe only features available in the submitted build.
- Review the final iOS archive’s privacy manifest, required-reason APIs, third-party SDKs, entitlements and app privacy answers. Keep the current store and website texts consistent with the actual iOS build. If third-party AI is added, provide clear disclosure, scope and explicit permission before sending personal data. A Mac permission does not automatically authorise a phone transfer.
- Produce a fictional signed snapshot, a known test fingerprint, a separate reviewer passphrase, a disposable sync fixture, expected results and a reset route. Check the reviewer can use them without the developer’s Mac, cloud account or real evidence. Provide a sample-only walkthrough and separate companion setup instructions. Record actual screenshots for the supported device families.
- Prepare a release summary with the exact commit, marketing version, unique build number, identifier, deployment target, changes, known limits and tested devices. Check the previous version can still read its supported package formats. Define how to stop a rollout, preserve user data and ship a corrective version. Avoid any rollback that destroys new-format records.

### Owner and authorised release team

1. Review the encryption decision with the designated qualified reviewer. Include SQLCipher, CryptoKit, key derivation, signatures, the sync store and encrypted packages sent to other people. Use Apple’s current encryption questionnaire for this exact build and territories. Document the decision and required filings. Verify the existing `ITSAppUsesNonExemptEncryption` value against that decision. Never infer the answer solely from use of Apple libraries or change the flag just to bypass prompts.
2. In Xcode select the viewer scheme, the correct team and a generic iOS device. Use Product → Archive with distribution signing configured. In Organizer validate the archive and record the outcome. Confirm the installed product uses the intended identifier, icons and entitlements. Only with explicit release authority, upload the validated build to App Store Connect.
3. After processing, verify build number and compliance status in App Store Connect. Assign the build to an authorised internal TestFlight group and record a clean install and upgrade. A build explicitly marked for internal testing only cannot be used for public distribution. Plan the appropriate distribution path when archiving.
4. For external testing, prepare beta review information and complete the required review steps before inviting participants. Start with fictional material. Obtain actual native-language and practitioner feedback for the scope claimed. Document trade-offs and unresolved issues.
5. Before public submission reconcile store description, requirements, screenshots, language claims, age rating, support and privacy links, payment model if applicable and review notes. Test the live URLs on mobile after authorised publication. Submit and release only on an explicit owner decision. Keep a record of the actual resulting status.

### Decision table

| Decision | Minimum evidence for this project |
|---|---|
| Local engineering test | Isolated fixtures and recoverable stores. Start immediately. |
| Internal companion TestFlight | Four P0 fixes and regression results, case-export safeguard, clean required CI for the candidate, validated signed archive, compliance answers and authorised upload. Use this beta to obtain remaining device evidence. |
| External companion pilot | Successful internal installation, physical privacy and data-integrity checks, provider tests, clear Mac limitations, approved beta materials and no open critical defects. |
| Public companion | All companion acceptance checks for the claimed support matrix, live accurate pages, reviewed translations, reviewer fixtures, distribution checks, owner and Apple approval. |
| Public standalone | All applicable companion checks plus S1–S7, no-Mac acceptance, all 168 professional jobs for full-scope claims, representative practitioner sign-off, restore and issued-output verification. |

A missing device, signing identity or reviewer blocks the corresponding verification only. Do not wait for these before continuing the local standalone implementation.

## 7. Standalone build order and acceptance

**Start the first vertical slice as soon as the storage boundaries are established.** Build S1 and S2 for one offline investigator case. Add a scoped S3 search and S4 enquiry. Then deliver one S5 finding with S6 verifiable PDF, closure and reopen. Complete this loop before multiplying screens across professions. Introduce S7 compatibility tests early, then implement multi-device writes after the phone-only loop works.

### Minimum shared data contract

- Carry an immutable case ID, record ID, source version, actor, scope, role, revision and timestamp through reads, writes, background tasks, sync, search, suggestions and export. Enforce access in the shared service. A missing or unreadable case returns an explicit unavailable result and retains the intended query. Never widen an existing case search automatically.
- Create a writable encrypted local case store with a deliberate recovery path. Keep personal sync, recipient package, demo and standalone data isolated. Never turn a recipient’s read-only package into editable evidence without an explicit authorised import that preserves the original. Test missing keys, interrupted migrations, restore into a clean profile and restart during a write.
- Keep source bytes, extracted text, corrections, analyst notes and decisions as distinct versions. Link findings to exact passages. Invalidate changed dependencies, remove inaccessible content immediately and retain earlier issued records under their original access controls. Counts must distinguish unavailable, incomplete, loading and confirmed zero.
- Use exact decimal amounts, recorded currencies and an explicit date or period. Check the balance arithmetic independently of AI. A €600,000 outflow followed by a €500,000 credit leaves a €100,000 difference against the same opening balance. Show both dates and sources, and leave the purpose of the credit unresolved until established. Never equate a duplicate invoice with a duplicate payment.
- Provide a local non-AI completion path for every core job. When a reader, OCR language, model or internet service is unavailable, show the affected material and a practical manual alternative. Preserve user control over sending, disclosing, resolving identities, approving findings and issuing reports.

**Suggested navigation** — Cases, Capture, Review and Reports. Inside a case, show the current question and next action first. Keep the active case visible when scanning, searching or sharing. Make the detailed Smart Map a choice within Review. On iPad, use the extra width to display a document beside its related decisions.

**Reuse strategy** — Start with SyncCore, the scanner, ledger reader and verification code. Extract one platform-independent domain service at a time. The linked Mac files are starting points for portability tests. Their presence does not prove that they compile or perform well on iOS. Avoid separate versions of the same calculation, identity decision or custody rule.

### S1 · Create a case on the phone

Start with a question or title. Select a profession, assignment, country and relevant jurisdiction. Confirm a suggested template. Record the case owner, scope, recipients and exclusions. Keep the chosen context with each case.

**Engineering.** Extract reusable case identity, scope checks and migrations from the Mac services into an iOS-compatible package. Keep the companion’s read-only snapshot importer apart from the new writable case store. Keep a rollback copy during migration.

**Pass when.** In airplane mode create two cases without a Mac. Relaunch and switch between them. No task, search term, thumbnail or suggestion crosses case boundaries.

[CaseContextService.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/CaseContextService.swift) · [CaseFileService.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/CaseFileService.swift)

### S2 · Capture evidence offline

Add camera scan, Files import and authorised photo, video or audio capture. Ask for permissions only when needed. Record acquisition time with zone, collector, origin, case and source version. Make location optional and off by default. Preserve the received file separately from a derived scan, OCR or transcript.

**Engineering.** Commit to protected local storage before offering to sync. Hash the received bytes and separately record derivatives and custody actions. Provide a safe inbox for material awaiting assignment. Handle camera denial, lock, interruption and low storage.

**Pass when.** Capture a multi-page record and a short consented interview offline. Interrupt and resume. Verify the original bytes, page count, recorded actor and accessible timecodes after restart. Never claim to possess a raw camera original when only a processed scan exists.

[SyncLibrary.swift · 232-245](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/KalsmritikoshViewer/SyncLibrary.swift#L232-L245) · [CaseCoverageReadout.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Ingestion/Coverage/CaseCoverageReadout.swift)

### S3 · Find and verify evidence

Show what was read, partly read, inaccessible and outside scope. Let users select the evidence language per source. Start with deterministic search and passage links. Offer cited answers only when the relevant reader is available. Explain limits before a negative answer.

**Engineering.** Build a scoped index and a coverage record per revision. Store exact page, time or row references. Treat AI as optional. Enforce permission before remote processing, show which content would leave the device and support a fully local manual route.

**Pass when.** Open a result from a mixed-language scan. Replace a page and check that only dependent findings are marked for review. Disable AI and finish the task using citations. A missing case never falls back to all documents.

[CaseCoverageReadout.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Ingestion/Coverage/CaseCoverageReadout.swift) · [CaseInquiry.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/CaseInquiry.swift)

### S4 · Decide what to check next

Put the question, current position, missing proof and one precise next action above the fold. Give the user a chronology, people, evidence for and against, conflicting accounts, requests, owners and deadlines. Provide a focused map and an equivalent list.

**Engineering.** Reuse pure projection and next-step rules where portable. Deep-link actions by case, record, revision and return location. Render on iPhone as list and detail with a small local map. On iPad allow split views and a larger map.

**Pass when.** From 25 similar requests, open the correct missing item in one action. On return, focus the same record. A changed source prompts re-review with both versions visible. A human confirms identity and outcome.

[CaseNextSteps.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/CaseNextSteps.swift) · [CaseMapProjection.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/CaseMapProjection.swift) · [CaseReadiness.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/CaseReadiness.swift)

### S5 · Complete professional work

Start with one representative end-to-end journey per profession. Add conditional forms, specific actions and review decisions in professional language. Permit a general workflow where no local procedure has been validated. Preserve earlier rule versions.

**Engineering.** Use stable job IDs from the existing matrix and share completion rules. Keep display language, source language, export language and country separate. Localise dates, names, currency precision, calendars and deadlines by context. Test offline. Only label a procedure validated after qualified review.

**Pass when.** Run the nine journeys below through reopen, edit, refusal and completion. Verify all relevant conditions on device before claiming individual job support. Changing language never changes jurisdiction or evidence.

[ProcedurePacksBundled.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/ProcedurePacksBundled.swift) · [COUNTRY_WORKFLOW_COVERAGE.md](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/docs/localization/COUNTRY_WORKFLOW_COVERAGE.md) · [LANGUAGE_SUPPORT.md](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/docs/localization/LANGUAGE_SUPPORT.md)

### S6 · Produce and verify a report

Let a phone-only user review findings, limitations and exhibits, choose recipient and language, preview prohibited material, redact a derivative and share a versioned PDF. Add Word, structured schedules or media packages according to the job.

**Engineering.** Separate review from issue. Verify all references and current permissions before release. Save an immutable issue record tied to the actual bytes, recipient, version, language, template and redactions. Provide a receipt and check it after export.

**Pass when.** Open the final PDF outside the app. Verify pagination, text, attachments, source references and redactions. Confirm withheld content cannot be recovered from the shared output. A failed export creates no successful receipt and a reissue preserves the previous copy.

[CaseFileDocuments.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Investigate/CaseFile/CaseFileDocuments.swift) · [WorkProductReceiptBuilder.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Export/WorkProductReceiptBuilder.swift)

### S7 · Continue safely between devices

Make Mac connection optional. Show pending changes, last confirmed delivery and conflicts. Separate a person’s own devices from access granted to colleagues. Explain revocation limits for copies already exported.

**Engineering.** Extend the current archive sync format with versioned case events and role checks. Use unique operation IDs and preserve incompatible decisions for review. Design backup, restore, lost-device recovery and key rotation. Avoid promising remote erasure of offline copies.

**Pass when.** Complete a case without any sync service. Then transfer it to a Mac and an iPad, edit competing decisions offline, and restore on a replacement device. No duplicate evidence, silently lost decision or invisible partial transfer.

[SyncTables.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Sync/SyncTables.swift) · [SyncReplay.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/SyncCore/SyncReplay.swift) · [SyncEngine.swift](https://github.com/sasmalgiri/kalsmritikosh/blob/970528c28100bf8054e6eee87bd6a3ef833fc970/Kalsmritikosh/Sync/SyncEngine.swift)

### Professional forms, jurisdiction and language

1. Use the job IDs and completion rules in Appendix A. Reconcile them with `Kalsmritikosh/WorkCenter/WCJobDefinitionsData.swift`, the latest assignment catalogue and current professional output definitions. Reuse newer Mac validation and specialist rules where portable. Document differences instead of regressing a newer rule to an earlier description.
2. Use stable field IDs, types, required conditions, permitted roles, field-level errors, linked sources, form identifier, edition, approval and expiry data. Preserve drafts on interruption. A changed workflow pack must offer a reviewed migration, keep existing issued copies intact and preserve the original case context.
3. Maintain English, German, Spanish, French, Hindi, Italian, Japanese, Korean, Brazilian Portuguese, Simplified Chinese and Traditional Chinese. Keep profession, assignment, country, jurisdiction, interface language, evidence language and output language separate. Confirm the working country explicitly. Allow regional refinement and international cases. Changing a menu language must not change a legal deadline, money, form edition or selected country.
4. Start from the current Mac procedure registry and check its latest status. The audited pilots cover Indian litigation and investigator policing or internal work in England and Wales. Never silently apply those rules to another jurisdiction. Display general, pilot or locally validated coverage honestly. No invented statutory deadlines, official form numbers or practitioner approvals. Track gaps per assignment and jurisdiction. Retain general workflows so users can continue safely where local guidance is unavailable.
5. Validate every professional output with an actual read-back. Inspect the expected fields, dates, currency precision, source links, long text, page breaks, signatures, recipient exclusions and the final saved revision. When a job is a lookup, preserve the answer or a properly scoped no-result record. Do not generate a meaningless report just to satisfy a test.

## 8. Rollout by professional workflow

The table fixes the proposed first 65 jobs and the remaining 103 jobs. Preserve the professional sequence in Appendix A. Pilot selection defines development order only. Never force a practitioner to complete an irrelevant step just to advance.

| Persona ID prefix | Pilot | Expansion | First mobile journey in order |
|---|---:|---:|---|
| inv | 6 | 10 | `inv.case-intake` → `inv.evidence-custody` → `inv.ask` → `inv.contradiction-gap` → `inv.findings` → `inv.closure` |
| law | 7 | 15 | `law.matter-intake` → `law.deadlines` → `law.privilege` → `law.ask` → `law.redaction` → `law.production` → `law.matter-closure` |
| hr | 7 | 10 | `hr.complaint-intake` → `hr.allegations` → `hr.evidence-custody` → `hr.ask` → `hr.statements` → `hr.findings-memo` → `hr.closure` |
| fa | 7 | 9 | `fa.engagement` → `fa.workpapers` → `fa.ask` → `fa.tracing-schedule` → `fa.discrepancies` → `fa.expert-report` → `fa.closure` |
| siu | 7 | 9 | `siu.claim-intake` → `siu.custody` → `siu.ask` → `siu.loss-chronology` → `siu.statements` → `siu.referral-report` → `siu.closure` |
| jrn | 8 | 14 | `jrn.story-intake` → `jrn.claim-board` → `jrn.source-vault` → `jrn.ask` → `jrn.quote-book` → `jrn.fact-verification` → `jrn.right-of-reply` → `jrn.publication-package` |
| res | 8 | 12 | `res.protocol` → `res.corpus-catalogue` → `res.metadata` → `res.transcription` → `res.ask` → `res.interpretation` → `res.bibliography` → `res.matter-closure` |
| gen | 8 | 8 | `gen.research-plan` → `gen.research-log` → `gen.originals` → `gen.ask` → `gen.same-person` → `gen.conflicts` → `gen.proof-argument` → `gen.close-question` |
| ind | 7 | 16 | `ind.personal-records` → `ind.document-vault` → `ind.reminders` → `ind.ask` → `ind.fix-it` → `ind.secure-share` → `ind.close-matter` |
| **Total** | **65** | **103** | **168 unique jobs** |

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

### Worked standalone test

A supplier sends the same invoice twice. Capture both copies, one bank debit and a statement with a missing page. The app should show that a second payment remains unconfirmed. It must open the matching debit, identify the coverage gap and prepare a request for the missing page. Reopen offline, add the missing page and compare the revised conclusion with the previous one. Check for a reversal before treating a second debit as a second settlement. A human approves the finding. Issue a PDF, verify its references and confirm a new version preserves the earlier record.

**Job completion evidence.** For each row in Appendix A, implement a real reachable screen, required operations, persistence and a test of the exact result. Include applicable negative cases, interrupted work, reopening, a disallowed role and an amended source. Exercise normal and narrow layouts. Identify the actual local output, record or decision. A route that opens, a translated label, a button that runs or a Mac-only test cannot by itself close the row. If a third-party action requires permissions or an external recipient, use a fixture during automated tests and record the separate real-world approval needed.

## 9. What to return to the owner

At each milestone report the following in plain language.

- Commit, target, build number, changed paths, feature IDs completed, changes still in progress and known failures.
- Automated results by destination with command, discovered and executed tests, failures, skips and evidence locations. Record real hardware separately. Do not infer a test count from an older summary.
- A redacted issue receipt, a sample report, a recovery result and evidence that cross-archive retry and partial scanning failed safely. Include actual UI recordings or screenshots when obtained.
- A count by persona of implemented, device-verified and practitioner-reviewed jobs. Reconcile to 65 pilot, 103 expansion and 168 total. List missing IDs explicitly.
- Separate decisions for local testing, internal TestFlight, external pilot, public companion and public standalone. For any remaining dependency, name the exact person or resource needed, what was prepared and which verification it prevents. Continue all work that can proceed independently.

**Stop conditions for release.** Any lost evidence, cross-archive disclosure, incomplete scan marked complete, authentication failure exposing content, unresolved edit silently overwritten, false successful issue or materially unsupported final conclusion requires correction and a new candidate test. If discovered after distribution, suspend further rollout where authorised, preserve affected versions and investigate before resuming.

## 10. Official references for the release team

Use the current Apple instructions at the time of distribution. The engineering acceptance tests and milestone choices above are project recommendations. They do not represent Apple certification or a legal opinion.

- [LocalAuthentication availability](https://developer.apple.com/documentation/localauthentication/lacontext/canevaluatepolicy(_:error:)) — Distinguish availability from a successful authentication result.
- [Internal TestFlight groups](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/) — Confirm the uploaded build is eligible for the intended tester group.
- [Upcoming submission requirements](https://developer.apple.com/support/upcoming-requirements/) — Confirm the upload SDK and Xcode version separately from the app’s minimum supported device OS.
- [Apple review access and completeness](https://developer.apple.com/app-store/review/guidelines/#app-completeness) — Provide full review access, clear instructions and the required sample resources. Give reviewers a fictional signed sample and passphrase, plus a working test sync folder.
- [Apple privacy rules](https://developer.apple.com/app-store/review/guidelines/#privacy) — Provide an accessible policy link in the app and store metadata. If adding third-party AI, disclose where personal data goes and obtain explicit permission before sharing it.
- [App icons](https://developer.apple.com/help/app-store-connect/manage-app-information/add-an-app-icon/) — Provide the final icon in the built target and confirm it appears after upload.
- [Distribution and beta testing](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases) — Validate the signed archive and test the uploaded build through TestFlight on real devices.
- [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) — Reconcile actual app and SDK behaviour, including user-selected file providers, with privacy disclosures. Explain who moves the files. Avoid implying that a chosen cloud folder never transfers data.
- [Privacy manifest review](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) — Audit the archive and dependency manifests for required-reason APIs when introducing local storage, media capture or other SDKs.
- [Encryption assessment](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) — The viewer declares non-exempt encryption false. Reassess that choice against the shipping SQLCipher and CryptoKit configuration using Apple’s questions. This audit does not determine exemption status.

The job register below retains the earlier professional tasks and historical CS5 status. The implementation team must record new iOS outcomes separately. The instructions above supersede earlier proposed release priorities. This file includes the full job register and needs no earlier chat attachment.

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
