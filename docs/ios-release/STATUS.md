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
| C03 | Prove what left the case (disclosure history) | part: `f81aeb7e` (versioned review, re-check at export, digest-checked originals, sheet clears permission, late previews discarded) | Mac: disclosureBoundToReview, casePackage — pass | — (D07) | — | NOT DONE: pending→final case-log event with stable issue ID, prepared/exported/sent/received states, crash reconciliation, failed-encryption/interrupted-write/failed-audit-insert tests — needs a new schema migration (investigation_case_events CHECK does not allow a disclosure action) |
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
| S1 | Create a case on the phone | — | — | — | — | writable iOS case store not built |
| S2 | Capture evidence offline | — | — | — | — | S1 |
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
| Privacy and support copy (HTML + release sources) | engineering | done `293cc6ff` | publishing the pages needs the owner; phone privacy label answer to confirm |
| Reviewer fixtures under `release/ios-review/` | engineering | walkthrough, reset route and expected results written | signed snapshot, fingerprint and sync fixture need a disposable-key generator (not built); reviewer passphrase is the owner's choice at submission |
| Release summary template | engineering | done (`docs/ios-release/RELEASE_SUMMARY.md`) | — |
| Encryption decision (L-5, including case packages) | counsel + owner | open | counsel |
| Signed archive, Organizer validation | owner | open | signing identity |
| Upload, internal TestFlight | owner | open | release authority |
| External pilot, beta review | owner | open | P0 + device evidence |
| Public submission | owner | open | all of the above |

## Jobs (Appendix A)

168 jobs, 65 pilot and 103 expansion, in `JOBS.csv`. iOS implemented: 0. Device verified: 0. Practitioner reviewed: 0.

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

Baseline failures were not recorded before the fixes: the acceptance tests were written together with the new APIs they
call (on the baseline they do not compile). The one behavioural proof of the old defect is C08's earlier assertion that an
ordinary edit on top of one version closes a conflict (P0-04), now inverted.
