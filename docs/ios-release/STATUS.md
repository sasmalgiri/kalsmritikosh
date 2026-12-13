# iPhone and iPad app — release status

Governing: `docs/owner-instructions-2026-12-13/Kalsmritikosh_iOS_Completion_Instructions_2026-12-13.md`.
Baseline in the spec: `970528c2`. Work branch: `investigations-next`.
Job register: `docs/ios-release/JOBS.csv` (168 jobs from Appendix A, stable IDs, professional order).

Three things are tracked separately and never merged:

- **Implemented** — code exists in the named commit.
- **Automated test** — the named test ran on the named destination with the recorded result. A simulator pass never signs off hardware behaviour.
- **Device verified / approval** — a person on real hardware, or the owner, counsel or Apple. The agent cannot do these.

Legend: `—` not started · `n/a` not applicable.

## Critical fixes (§3)

| ID | What | Implemented | Automated test | Device verified | Approval | Blocker |
|---|---|---|---|---|---|---|
| P0-01 | A partial scan never looks complete | `7c775c93`, `8b93475a` | Mac: scanMiddlePageFailure, scanInterruptionRecovery, publicationReconciles, noteDraftWriteFailure — pass (2026-12-13). iOS: same + scanThroughLibrary, noteDraftWriteFailure (screen model) — compiled, not run | — (D02) | — | no simulator runtime on the dev Mac; awaits CI `ios-viewer-tests`; full disk, denied camera and forced quit need D02 |
| P0-02 | Unsaved work isolated by archive | `7c775c93`, `8b93475a` | Mac: draftIsolationAcrossArchives, switchDuringSaveShared — pass. iOS: draftIsolationAcrossArchives, switchDuringSave (SyncLibrary) — compiled, not run | — (D04, D05) | — | no simulator runtime on the dev Mac; awaits CI `ios-viewer-tests`; renamed/revoked folders on real providers need D04/D05 |
| P0-03 | Stay locked when authentication is unavailable | `8b93475a` | Mac: authenticationUnavailableRemainsLocked, errorMapping — pass. iOS: scenePrivacy (unit), UI smoke — compiled, not run | — (D01–D03) | — | no simulator runtime on the dev Mac; awaits CI `ios-viewer-tests`; real lock, passcode, app switcher, two iPad windows need devices |
| P0-04 | Keep both preserves both versions | `7c775c93` (SyncCore, replay, Mac consumer), `8b93475a` (screen) | Mac: keepBothRequiresTwoReadableVersions, keepBothInterrupted, C08 updated — pass | — (D04) | — | phone + Mac exact read-back on real devices needs D04 |

## Companion checks (§4)

| ID | Required proof (§4 table) | Implemented | Automated test | Device verified | Approval | Blocker |
|---|---|---|---|---|---|---|
| C01 | Keep work after a failed save — needs P0-01/P0-02 regressions, real storage pressure and interruptions | `28c864d0` + P0-01/P0-02 | IOSCompanionTests + P0 suites (Mac host) pass | — | — | D02, D04 |
| C02 | Originals encrypted; tamper, wrong passphrase, legacy warning | `28c864d0` | IOSCompanionTests, CompanionViewerRoundTripTests (Mac host) | — | — | D07 |
| C03 | Prove what left the case (disclosure history) | `f81aeb7e` (versioned review, re-check at export, digest-checked originals) + `e0b369e8` (schema v236 `case_disclosure_events`: stable issue id; `prepared` recorded after the staged package's manifest and signature verify and before it is made available; `exported`/`failed`; `sent`/`received` recorded by a person, in order; UTC time, actor, recipient (shown only with export permission), purpose (required), approved items with object/file/source version/SHA-256, omissions, package format, approval revision, manifest digest, outcome; journal-based reconciliation once; "Exported, record pending"; append-only, sealed under caseAction; export sheet history + Record as sent/received) | Mac: disclosureHistory (two cases, restricted omission, approved vs package vs final event, failed encryption, interrupted write, failed audit insert, failed publication, failed final record, crash before/after publication, replay, order, append-only, seal), disclosureBoundToReview, casePackage — pass | — (D07) | — | D07 on a device; viewer does not show the disclosure state (it is the Mac's case history). Observed once: the first run of disclosureHistory failed at `chain.verify().isIntact`; two later runs (alone and with eight suites) passed; not reproduced, cause not found — the test now prints the verification |
| C04 | Private, correct previews; needs P0-03 | `28c864d0` | IOSCompanionTests (Mac host) | — | — | D02, D03 |
| C05 | Search to document 5,001 / passage 201 | `28c864d0` | IOSCompanionTests (Mac host) | — | — | D06 |
| C06 | Typed text stays a note; occurrence selection | `28c864d0` | IOSCompanionTests (Mac host) | — | — | — |
| C07 | Signer recognition | `28c864d0` | IOSCompanionTests (Mac host) | — | — | D07 |
| C08 | Sync states and conflicts; needs P0-04 | `28c864d0` | IOSCompanionTests (Mac host) | — | — | D04, D05 |
| C09 | Responsive search at 100 / 1,000 / 5,000 | `28c864d0` (in-memory index) | — | — | — | D06 timings on the oldest phone |
| C10 | First-time user, fictional sample | `28c864d0` | IOSCompanionTests (Mac host) | — | — | D01 |
| C11 | Language and accessibility | `28c864d0` | LocalizationCatalogue tests | — | native review ×10 | reviewers, D01 |
| C12 | Icon, pages, entitlements, signed archive | `c5199581` (icon, CI build) | CI bundle check | — | owner signing | signing identity, App Store Connect |

## Standalone (§7)

| ID | What | Implemented | Automated test | Device verified | Approval | Blocker |
|---|---|---|---|---|---|---|
| S1 | Create a case on the phone | `c254ec59` (shared domain), `9ef307ae` (store), `3f796af4` (Cases screens) | Mac host: twoCasesOfflineNoLeakage — pass. iOS: same compiled for the simulator, not run; UI testCasesTabOffersANewCaseWithoutAMac compiled, not run | — (D02 airplane mode) | — | no simulator runtime here (CI ios-viewer-tests focus now includes StandaloneCaseStoreTests); granting another person a role on the phone is not built; the case's work-product states (Ready to prepare … Reviewed) are not on iOS |
| S2 | Capture evidence offline | `9ef307ae` (admission, custody, recovery), `3f796af4` (Capture, Review screens; camera/microphone purposes) | Mac host: captureOffline, restartDuringWrite, missingKeyRecoveryAndCleanProfileRestore, interruptedMigration — pass. iOS: compiled, not run | — (D02) | — | camera, microphone, Files, lock and call interruptions need a device; OCR and transcripts are not produced (the derivative slots exist; nothing makes them yet); location is never recorded (no location permission in the build) |
| S3 | Find and verify evidence | — | — | — | — | S1, S2 |
| S4 | Decide what to check next | — | — | — | — | S3 |
| S5 | Complete professional work | — | — | — | practitioner review | S4; JOBS.csv |
| S6 | Produce and verify a report | — | — | — | — | S5 |
| S7 | Continue safely between devices | — | — | — | — | S1–S6 |

## Physical-device runs (§5)

Every row needs a person with the device; the agent has none. Record model, OS, build, commit, language, test ID, observed result, evidence link, tester.

| ID | Setup | Run | Result | Blocker |
|---|---|---|---|---|
| D01 | Small iPhone at the iOS 18 floor | — | — | device + tester |
| D02 | Current iPhone | — | — | device + tester |
| D03 | iPad | — | — | device + tester |
| D04 | Phone + Mac, iCloud Drive | — | — | devices + iCloud account |
| D05 | Phone + Mac, another Files provider | — | — | devices + provider account |
| D06 | Oldest supported device, timings | — | — | device; published budgets |
| D07 | Recipient package | — | — | device; C03 |
| D08 | Upgrade and recovery | — | — | device |

## Distribution (§6)

| Task | Who | State | Blocker |
|---|---|---|---|
| iOS unit and UI test targets, shared Test action | engineering | done `9f4c5b7c`: 16 unit tests + 2 UI tests compile for the simulator (build-for-testing succeeded) | not executed locally: no iOS simulator runtime installed (`simctl list runtimes` empty) |
| iOS CI job (focused tests, zero/skip = fail) | engineering | done `9f4c5b7c` (`ci/ios-viewer-tests.sh`) | first run happens on the next push (not pushed by the agent) |
| Bundle check: 11 languages, privacy manifest, icon, sample | engineering | done `9f4c5b7c` (`ci/ios-bundle-check.sh`); passed on the local simulator build | — |
| Privacy and support copy (HTML + release sources) | engineering | done `293cc6ff` for the companion | the standalone cases (encrypted store on the phone, camera photo/video, microphone for interviews, recovery kit) are not described yet — must be added before a build with the Cases/Capture/Review tabs is submitted; publishing needs the owner; phone privacy label answer to confirm |
| Reviewer fixtures under `release/ios-review/` | engineering | generator built `885e8124` (throwaway keys; passphrase an input only); `generatorEndToEnd` pass on the Mac; `scripts/ios-review/make-reviewer-fixtures.sh` written | the script was not executed end to end (its second full build would take the disk below 6 GB); whether the sandboxed test host may write to the chosen folder is unverified; the owner chooses the passphrase and runs it at submission |
| Release summary template | engineering | done (`docs/ios-release/RELEASE_SUMMARY.md`) | — |
| Encryption decision (L-5, including case packages) | counsel + owner | open | counsel |
| Signed archive, Organizer validation | owner | open | signing identity |
| Upload, internal TestFlight | owner | open | release authority |
| External pilot, beta review | owner | open | P0 + device evidence |
| Public submission | owner | open | all of the above |

## Shared domain (§7 reuse strategy)

Extracted into `SyncCore/CaseDomain/` (compiled by the Mac app and the viewer; one version of each rule), commit `c254ec59`,
moved without change of behaviour (Mac suites CaseContext, SmartMapS9, ProcedurePilot, ProcedurePack, PersonaSlice,
LocaleIndependentResolution, LocalizationCatalogue pass after the move):

| Type | From | What stays per app |
|---|---|---|
| `CaseAccessOperation`, `CaseAccessRole` (role → operations) | `Kalsmritikosh/Core/Security/CaseAccessPolicy.swift` | Mac: grants, principals, generations, tickets. Phone: `CaseStore.require` checks the case member's role with the same table |
| `WorkPersona` (the professions' stable ids) | `Kalsmritikosh/App/WorkProfile.swift` | titles and descriptions (Mac Shell table; phone `ViewerCaseWords`) |
| `CaseCountry` stored form, `CaseJurisdictionRef` (unknown fields kept) | `Kalsmritikosh/Investigate/CaseFile/CaseProfessionalContext.swift` | labels (Mac CaseContextText; phone CaseWords) |
| `CaseAssignmentCatalog`, `CaseAssignmentType` | same | labels; `scripts/l10n/l10n.py` reads the list from its new file |

Not extracted (the Mac versions depend on the ledger actor and many repositories): CaseContextService, CaseFileService,
the custody/evidence repositories. The phone's store (`KalsmritikoshViewer/CaseStore*.swift`) is its own SQLCipher
ledger with the §7 contract; bringing a phone case to the Mac is S7.

## Jobs (Appendix A)

168 jobs, 65 pilot and 103 expansion, in `JOBS.csv`. iOS implemented: 0 complete, 2 partial (`inv.case-intake`, `inv.evidence-custody`: store, screens and shared-logic tests; work-product states and device runs missing). Device verified: 0. Practitioner reviewed: 0.

Reconciliation with `Kalsmritikosh/WorkCenter/WCJobDefinitionsData.swift`:

- All 168 Appendix IDs exist in the Mac definitions. The Mac also has 16 `cc.*` jobs (content creator) that are not in Appendix A; they are outside this mobile register.
- 158 completion rules match (document type and posting operation).
- The nine `*.ask` jobs: the Appendix says a lookup with a scoped answer or a documented no-result and no document; the Mac's current definition also posts an `RPT` document by `<persona>.ask.record`. The newer Mac rule is kept; on mobile the job must persist the answer or the no-result record.
- `hr.disclosure-review` is at Mac revision 2 (a recorded correction after the CS1 baseline); the newer rule is kept.
- Mobile titles differ from the Mac names on purpose; both are in the CSV (`title`, `mac_name`).

## Test runs (2026-12-13, this Mac, Xcode 27.0)

| Destination | Command | Discovered / executed | Result |
|---|---|---|---|
| macOS (My Mac) | Xcode RunSomeTests: ScanCompleteness, ArchiveIsolation, AccessGate, KeepBoth, IOSCompanion, CompanionViewerRoundTrip, SyncCore, SyncEngine, SyncReplay, DeepDiveBatch2, SmartMapS9, SmartMapS18 | 74 / 74 | first run 72 pass, 2 fail (a legacy-draft fixture date format; 40 new strings untranslated) — both fixed; rerun of the affected suites + LocalizationCatalogue 38 / 38 pass; IOSCompanion + SmartMapS9 + round trip after C03 27 / 27 pass |
| iOS Simulator (generic) | `xcodebuild … -scheme KalsmritikoshViewer -destination 'generic/platform=iOS Simulator' build-for-testing` | 18 compiled (16 unit, 2 UI) / 0 executed | TEST BUILD SUCCEEDED, no warnings in viewer, SyncCore or test files; not executed: no simulator runtime installed on this Mac |
| iOS device | none | — | no device attached |

### Runs on 2026-12-13 (second session: C03, fixtures, standalone S1/S2)

| Destination | Command | Discovered / executed | Result |
|---|---|---|---|
| macOS (My Mac) | Xcode RunSomeTests: IOSCompanion, MigrationMatrix, SchemaRepair, SmartMapS16, SmartMapContracts, CaseErasure, ProcedurePilot, SmartMapS9 | 133 / 133 | 131 pass, 2 fail on the first run: SmartMapS16 noPublicFileNamesInLogs (new log lines printed errors publicly — made private) and disclosureHistory (`chain.verify().isIntact`, not reproduced since); both pass on rerun |
| macOS (My Mac) | disclosureHistory + CaseMapAuditTrail, CaseWorkflow, CaseContext, ALCOAGroup3, SmartMapS5Reason, LocalizationCatalogue, LocalizationConcept | 75 / 75 | pass |
| macOS (My Mac) | ReviewerFixtureTests | 2 / 1 (generateForSubmission skipped: gated on KALS_REVIEW_OUT) | pass |
| macOS (My Mac) | StandaloneCaseStoreTests (5) | 5 / 5 | pass |
| macOS (My Mac) | after the shared-domain move: CaseContext, SmartMapS9, LocalizationCatalogue, LocaleIndependentResolution, ProcedurePilot, ProcedurePack, PersonaSlice, ScanCompleteness, ArchiveIsolation, KeepBoth, AccessGate, ReviewerFixture | 84 / 83 (1 gated skip) | pass |
| macOS (My Mac) | after the screens: StandaloneCaseStore, IOSCompanion, LocalizationCatalogue, LocalizationConcept, ScanCompleteness | 32 / 32 | pass |
| iOS Simulator (generic) | `xcodebuild -scheme KalsmritikoshViewer -destination 'generic/platform=iOS Simulator' build-for-testing` | compiled / 0 executed | TEST BUILD SUCCEEDED; not executed (no simulator runtime) |
| iOS device (generic) | `xcodebuild -scheme KalsmritikoshViewer -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build` + `ci/ios-bundle-check.sh` | — | BUILD SUCCEEDED; bundle check OK (11 languages, camera + microphone purposes, privacy manifest with disk space E174.1) |

The C03 and standalone tests were written with the APIs they call, so they did not compile before the code existed; no
behavioural failing run of the old code was recorded (the old export made no disclosure record at all, and there was
no phone case store).

Baseline failures were not recorded before the fixes: the acceptance tests were written together with the new APIs they
call (on the baseline they do not compile). The one behavioural proof of the old defect is C08's earlier assertion that an
ordinary edit on top of one version closes a conflict (P0-04), now inverted.
