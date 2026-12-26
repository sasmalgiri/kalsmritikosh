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
| P0-01 | A partial scan never looks complete | `7c775c93`, `8b93475a` | Mac: scanMiddlePageFailure, scanInterruptionRecovery, publicationReconciles, noteDraftWriteFailure — pass (2026-12-13). iOS: same + scanThroughLibrary, noteDraftWriteFailure (screen model) — compiled, not run | — (D02) | — | iOS Simulator: CI run 49142612885 on `cfea88a7` ran the focused suites (this one included) — 31/31 pass (27 unit, 4 UI); full disk, denied camera and forced quit need D02 |
| P0-02 | Unsaved work isolated by archive | `7c775c93`, `8b93475a` | Mac: draftIsolationAcrossArchives, switchDuringSaveShared — pass. iOS: draftIsolationAcrossArchives, switchDuringSave (SyncLibrary) — compiled, not run | — (D04, D05) | — | iOS Simulator: CI run 49142612885 on `cfea88a7` ran the focused suites (this one included) — 31/31 pass (27 unit, 4 UI); renamed/revoked folders on real providers need D04/D05 |
| P0-03 | Stay locked when authentication is unavailable | `8b93475a` | Mac: authenticationUnavailableRemainsLocked, errorMapping — pass. iOS: scenePrivacy (unit), UI smoke — compiled, not run | — (D01–D03) | — | iOS Simulator: CI run 49142612885 on `cfea88a7` ran the focused suites (this one included) — 31/31 pass (27 unit, 4 UI); real lock, passcode, app switcher, two iPad windows need devices |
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
| S1 | Create a case on the phone | `c254ec59` (shared domain), `9ef307ae` (store), `3f796af4` (Cases screens), `d1ef2093` + `b316a84a` (roles given and taken away on the phone; work-product states) | Mac host: twoCasesOfflineNoLeakage, closureCustodyIntake (IMP states), contradictionAndFindings (roles decide each step) — pass. iOS: compiled for the simulator, not run; UI testCasesTabOffersANewCaseWithoutAMac compiled, not run | — (D02 airplane mode) | — | iOS Simulator: CI run 49142612885 on `cfea88a7` ran StandaloneSliceTests and StandaloneCaseStoreTests in the focused set — 31/31 pass |
| S2 | Capture evidence offline | `9ef307ae` (admission, custody, recovery), `3f796af4` (Capture, Review screens; camera/microphone purposes), `d1ef2093` (OCR text and transcripts now made on the device and kept as derivatives; custody handover) | Mac host: captureOffline, restartDuringWrite, missingKeyRecoveryAndCleanProfileRestore, interruptedMigration, closureCustodyIntake (handover) — pass. iOS: compiled, not run | — (D02) | — | camera, microphone, Files, lock and call interruptions need a device; location is never recorded (no location permission in the build) |
| S3 | Find and verify evidence | `d1ef2093` (store: text versions and passages at page/time/row from plain text, PDF text, Vision OCR, on-device Speech — injectable readers; evidence language and scope per source; coverage record per index revision; scoped deterministic search, limits before a negative result; manual typed text; page replace/add as a new source version flagging only dependent work), `b316a84a` (Search, Coverage, Passage and source screens), `bc0bbd71` (search recorded as an answer or no-result record) | Mac host: findAndVerify (mixed-language scan opened at its page, interview at its time, inaccessible/out-of-scope named before 'not found', recorded no-result, manual route, a missing case never widens, replacing page 2 flags only the finding and contradiction that cite it, both versions kept), workedStandaloneTest — pass (readers scripted: Vision/Speech need a device). iOS: compiled, not run | — (D02/D03: real OCR and speech per language) | — | iOS Simulator: CI run 49142612885 on `cfea88a7` ran StandaloneSliceTests and StandaloneCaseStoreTests in the focused set — 31/31 pass; AI answers are not offered on the phone (deterministic search only) |
| S4 | Decide what to check next | `1a4cbb33` (the Mac's request order and evidence balance moved into SyncCore and used by both), `d1ef2093` (case board: question, position, missing proof, one next action as a deep link by case/record/item/revision with its return location; chronology, people with identity decided by a person, findings for/against, contradictions, requests with owners and deadlines, page-sequence gaps, settlement check, focused map), `b316a84a` (above-the-fold section; small local map on iPhone, larger on iPad, same as a list; link destination focuses the record) | Mac host: decideNext (25 similar requests → the overdue one's missing item in one action, return location kept; several overdue in the shared order; changed case said on arrival; another case's record and a missing case open nothing; identity suggestion until a reviewer decides), findAndVerify (changed source with both versions), workedStandaloneTest (map focus) — pass. iOS: compiled, not run | — (D02/D03 narrow and wide layouts) | — | iOS Simulator: CI run 49142612885 on `cfea88a7` ran StandaloneSliceTests and StandaloneCaseStoreTests in the focused set — 31/31 pass; CaseMapProjection itself is not portable (depends on the Mac ledger) — the phone has its own small projection |
| S5 | Complete professional work | `d1ef2093` + `b316a84a` for the investigator pilot only: inv.contradiction-gap (two accounts, line of enquiry with member owner and due date, disposition, revisit on correction, both versions kept), inv.findings (passages for/against, limits, revisions, reviewer decision), roles on the phone, work-product states, inv.closure | Mac host: contradictionAndFindings, closureCustodyIntake, workedStandaloneTest — pass. iOS: compiled, not run | — | practitioner review | since 2026-12-14 all 168 Appendix A jobs of the nine professions are built on the same engine (see Jobs); general workflow only (no validated local procedure); D02/D03 |
| S6 | Produce and verify a report | `d1ef2093` (review separate from issue; Core Text PDF with page x of y and source references; read back before it is kept; immutable issue record; receipt with its own digest; failed export → failed record, no receipt; reissue keeps the earlier copy), `b316a84a` (Reports tab) | Mac host: produceReport (recipient outside the case, unapproved finding and withheld words shown first; withheld words absent from text and bytes; tampered copy fails; v1 unchanged after v2), workedStandaloneTest — pass. iOS: compiled, not run | — (D02: open the shared PDF in another app) | — | Word / structured schedules / media packages not built; iOS Simulator: CI run 49142612885 on `cfea88a7` ran StandaloneSliceTests and StandaloneCaseStoreTests in the focused set — 31/31 pass |
| S7 | Continue safely between devices | `10cee624` (store: SyncCore/CaseTransfer.swift — the archive sync format extended with versioned case events, unique operation IDs, signed encrypted `.kcase` packages and signed receipts; case store schema v3; all-or-nothing receive; role check per row at the time it was made; competing decisions kept both ways and opened as conflicts under a key both devices compute alike; the choice travels as a case row; own devices apart from colleagues'; continuity status; backup; lost-device revocation that spreads to own devices; crash-safe key rotation), `a79334be` (Mac: read a phone package, or the explicit authorised import into a Mac case — originals byte for byte, question/people/dated events through `ime-case-exchange`), `0e7097f7` (screens: Devices and copies on the phone; A case from an iPhone or iPad on the Mac) | Mac host: StandaloneContinuityTests 5/5 — continueBetweenDevices (the §7 pass test: a case completed on the phone with no sync service; to a Mac and an iPad store with every original verified and receipts confirming delivery; a repeated delivery adds nothing; the finding revised differently and the work product set differently offline on two devices → both kept, two conflicts shown, the report blocked; a person chooses with a note; the choice reaches the iPad, which shows the conflict already settled; a package with a missing or changed original or a wrong passphrase applies nothing and the refusal reaches the sender; restore from a backup on a replacement device with every original verified and the issued report back; the lost phone taken off the list is refused there and, once told, on the iPad; the iPad's copy then adds no duplicate), colleagueCopiesAndRoleChecks, interruptedTransfer (incl. a newer version's unknown table refused whole), keyRotation (crash after each of three steps), macReadsPhoneCase; PhoneCaseImportTests 1/1 (Mac import) — pass 2026-12-14. iOS: compiled for the simulator (with the tests) and for devices; StandaloneContinuityTests added to the CI focused set, not yet run on a simulator | — (D04/D05 with real devices and routes: AirDrop/Files sharing of a `.kcase` folder, receipts back) | — | not run on a simulator yet (next CI); sharing a package folder through the share sheet and the Files picker needs a device run; the recovery kit is made on the phone but restoring one has no screen yet (the store API `installRecoveryKit` exists); a colleague's own package is checked by role, not by a separate per-colleague key (the passphrase and the sending device's signature protect it); the Mac imports the question, people, dated events and originals — phone findings and decisions are listed, not recreated as Mac decisions; the privacy pages must describe packages, receipts, backups, device fingerprints and key change |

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
| Privacy and support copy (HTML + release sources) | engineering | done `293cc6ff` for the companion; the standalone cases added 2026-12-14 (docs/privacy.html "Cases on the iPhone and iPad" + Permissions, docs/support.html "Cases on the phone", release/PRIVACY_POLICY.md, release/SUPPORT.md, release/APP_PRIVACY_LABEL.md re-check): own encrypted cases, camera photo/video and scans, microphone interviews, on-device text and speech recognition, reports shared from the phone, roles (names, not sign-ins), restricted and health papers, case packages and receipts, backups and the recovery kit, device names and fingerprints, key change, devices taken off the list | not published: publishing the pages and confirming the phone's App Privacy answer ("Data Not Collected") are the owner's; re-check the menu paths on a device run (D02) |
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

Second move, commit `1a4cbb33` (Mac suites CaseFile, CaseNextSteps, ContradictionReviewInPlace, DeepDiveBatch3, EaseFixesA,
ForensicEngagement, FundsTrace, GapReviewE05, SmartMapS7Money 76/76 pass after it):

| Type | From | Used by |
|---|---|---|
| `FAKind`, `FAMoney` (exact Decimal amounts with an explicit currency; display at the currency's precision) — `CaseMoney.swift` | `Kalsmritikosh/Investigate/FAMoney.swift` | Mac schedule, reconciliation and reports; phone chronology amounts and settlement check |
| `CaseRequestOrder` (overdue request order; overdue rule), `CaseEvidenceBalance` (nothing linked / only supporting / contrary considered) — `CaseNextRules.swift` | `CaseNextSteps.swift`, `InvestigationHypothesis.swift` | Mac next steps and evidence requests; phone case board and findings |

Not ported, with the reason: `CaseMapProjection` (1,693 lines over the Mac case snapshot and ledger) — the phone builds its own
small projection (`CaseBoard.swift`); `WorkProductReceiptBuilder` (needs the Mac `AssembledWorkProduct`/`SealedReceipt`) — the
phone's issue receipt follows the same fail-closed idea (every reference pinned to a source-part SHA-256) in `CaseStoreReport.swift`.

Not extracted (the Mac versions depend on the ledger actor and many repositories): CaseContextService, CaseFileService,
the custody/evidence repositories. The phone's store (`KalsmritikoshViewer/CaseStore*.swift`) is its own SQLCipher
ledger with the §7 contract; a phone case reaches the Mac as a package (S7: read-only, or an explicit authorised import, `PhoneCaseImport.swift`).

## Jobs (Appendix A)

168 jobs, 65 pilot and 103 expansion, in `JOBS.csv`. iOS implemented (shared logic + screens, Mac-host tests pass): all 65 pilot jobs — inv 6 (iOS Simulator pass in CI 49142612885), law 7, hr 7, fa 7, siu 7, jrn 8, res 8, gen 8, ind 7 (compiled for iOS, not yet run on a simulator). None is accepted: no device run, no practitioner review. The 103 expansion jobs: implemented on iOS (shared logic + screens, Mac-host tests pass) — inv 10, law 15, hr 10, fa 9, siu 9, jrn 14, res 12, gen 8, ind 16 — all 103. Implemented: 168 of 168 (see the final reconciliation below). Device verified: 0. Practitioner reviewed: 0.

### Professional pilot journeys (§8, fifth session 2026-12-14)

One engine for every profession: `SyncCore/CaseDomain/CaseJobRules.swift` + `CaseJobCatalog.swift` (stable job and field IDs,
the Mac's completion rule, required/conditional fields, restricted fields, linked sources, field-level checks, the pilot-pack
scope rule shared with the Mac's ProcedurePacksBundled) and `CaseProfessionRules.swift` (the professions' rule types moved
from the Mac slices). Phone store schema v4 (`job_records`, revisions, reviewer decisions; citations rebuilt to admit job
records), `CaseStoreJobs.swift`, `CaseStoreJobReport.swift` (outputs through the S6 issue path), screens in
`ProfessionalJobViews.swift`. A general workflow unless the case's explicit country, assignment and jurisdiction fit a
bundled pilot pack (India court-linked litigation; England and Wales investigation); no statutory deadline, form number or
practitioner approval is claimed.

| Persona | Pilot jobs | Implemented | Automated test (Mac host) | iOS | Device verified | Practitioner reviewed |
|---|---:|---:|---|---|---:|---:|
| inv | 6 | 6 | StandaloneSliceTests (earlier sessions) | CI 49142612885 pass | 0 | 0 |
| law | 7 | 7 | ProfessionalPilotTests/lawyerPilot + sharedRules, migrationV4, reconcilesWithWorkCenter — pass | compiled (build-for-testing), not run | 0 | 0 |
| hr | 7 | 7 | ProfessionalPilotTests/hrPilot — pass | compiled (build-for-testing), not run | 0 | 0 |
| fa | 7 | 7 | ProfessionalPilotTests/forensicPilot — pass | compiled (build-for-testing), not run | 0 | 0 |
| siu | 7 | 7 | ProfessionalPilotTests/siuPilot — pass | compiled (build-for-testing), not run | 0 | 0 |
| jrn | 8 | 8 | ProfessionalPilotTests/journalistPilot — pass | compiled (build-for-testing), not run | 0 | 0 |
| res | 8 | 8 | ProfessionalPilotTests/researcherPilot — pass | compiled (build-for-testing), not run | 0 | 0 |
| gen | 8 | 8 | ProfessionalPilotTests/genealogistPilot — pass | compiled (build-for-testing), not run | 0 | 0 |
| ind | 7 | 7 | ProfessionalPilotTests/individualPilot — pass | compiled (build-for-testing), not run | 0 | 0 |
| **Total** | **65** | **65** | 12 tests in ProfessionalPilotTests + the earlier standalone suites | iOS: compiled for the simulator and devices; CI run pending | **0** | **0** |

Also in ProfessionalPilotTests: `sharedRules` (pilot-pack scope, catalogue of 65 in the §8 order, field checks), `migrationV4`
(v3 store with a citation and its review flag migrated, both kept), `reconcilesWithWorkCenter` (Mac only: every pilot job's
document type and posting operation equal WCJobDefinitionsData), `jobRecordsTravel` (S7: a job record, its decision and
citation reach another device once; competing revision 2 made on two devices is kept as a conflict).

What the 59 new jobs do not have yet (recorded per row in JOBS.csv): no simulator or device run (narrow and iPad layouts
are built — record beside its passages on iPad — but not seen); no practitioner review; general workflow except where an
explicit IN + lawyer.litigation (India pilot) or GB-ENG/GB-WLS + investigator.policing/internal (England and Wales pilot)
case fits — the phone only labels the pilot, it adds no pilot-specific steps; reminders are kept and listed, no
notification is scheduled; SIU disposition words are the general scheme's (no US bodies named). Every expansion job is now
implemented (table below).

### Expansion jobs (Appendix A phase "expansion", sixth session 2026-12-14)

The same engine. Catalogue per profession in `SyncCore/CaseDomain/CaseJobExpansion<Profession>.swift` (Appendix A's
professional order, the Mac's completion rule; checked by `ProfessionalExpansionTests/expansionReconcilesWithWorkCenter`);
field-meaning rules in `CaseJobExpansion.swift`; cross-record rules, worked-out notes and output checks in
`KalsmritikoshViewer/CaseStoreJobsExpansion.swift`; words in `ProfessionalJobWordsExpansion.swift`. On a case they are listed
under "Further professional work" after the pilot jobs. Rule types moved from the Mac (one version, used by both):
`SourceReliabilityGrade`/`InformationCredibilityGrade` (AdmiraltyCode.swift; the stored-rating down-map stays on the Mac),
`WorkflowEffectivenessAssessment` (EffectivenessReviewStepExecutor.swift), `IdentityDecisionKind` (InvestigationSubject.swift).

| Persona | Expansion jobs | Implemented | Automated test (Mac host) | iOS | Device verified | Practitioner reviewed |
|---|---:|---:|---|---|---:|---:|
| inv | 10 | 10 | ProfessionalExpansionTests/investigatorExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| law | 15 | 15 | ProfessionalExpansionTests/lawyerExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| hr | 10 | 10 | ProfessionalExpansionTests/complianceExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| fa | 9 | 9 | ProfessionalExpansionTests/forensicExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| siu | 9 | 9 | ProfessionalExpansionTests/siuExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| jrn | 14 | 14 | ProfessionalExpansionTests/journalistExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| res | 12 | 12 | ProfessionalExpansionTests/researcherExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| gen | 8 | 8 | ProfessionalExpansionTests/genealogistExpansion — pass | compiled (build-for-testing), not run | 0 | 0 |
| ind | 16 | 16 | ProfessionalExpansionTests/individualExpansion — pass | compiled (build-for-testing and generic device build), not run | 0 | 0 |
<!-- expansion-rows -->

Each job's test covers §8 "Job completion evidence" on the store: a viewer refused, the job's broken rules refused with
their field and rule, the exact values saved and reopened after a relaunch, a reviewer's decision, the interrupted entry
kept as a draft over a relaunch, an amended source marking the records that cite it (first version's passage kept, not
accepted until looked at again), open records listed on closing, and the job's local result (a worked-out note or an
issued output) compared to the character. Not covered: no simulator or device run (the narrow iPhone and wide iPad
layouts are built — record beside its passages on iPad — but not seen); no practitioner review; general workflow.

Health papers (`ind.health-scope`) and family papers marked sensitive (`ind.family-records`) are restricted whatever the
form says (`CaseExpansionRules.alwaysRestricted`, shared): only people with work or review rights in the case see the record,
it never goes into an output, and a paper selected in a health scope goes into a shared copy, emergency binder or handover
binder only when the person ticks "Include selected health or sensitive family papers on purpose" and the recipient is one
of the people the record allows. Since the 2026-12-14 privacy fix (CaseStoreRestricted.swift, RestrictedEvidenceTests) the
restriction also covers the evidence item and everything made from it: a health paper or sensitive family paper is
visible only to the people its record names and the case owner — the item, its parts, page text, scan PDF, thumbnail,
passages and search hits, its place in coverage and page gaps, passages other records cite from it, review flags and its
title in notes — and stays so after a relaunch. A colleague's copy leaves it out (with everything made from it) and lists
the omission in the package and on screen, unless the sender includes it on purpose for a colleague the record names
(refused otherwise); restricted records the colleague may not see are left out too. The person's own devices and backups
keep everything (encrypted). The same gap existed for other restricted categories and is closed the same way: the
evidence of any record kept restricted (an HR witness note, a privileged document in a restricted privilege-log entry)
and a protected journalist source's material (permission not on the record) are visible only to people with work or
review rights and the owner; a restricted record's item never goes into an output; a protected source's material is
still quoted under the journalist's rule with the identity withheld.

### Final reconciliation (2026-12-14): 65 pilot + 103 expansion = 168

| Persona | Pilot | Expansion | Total | Implemented on iOS | Mac-host test | iOS Simulator | Device verified | Practitioner reviewed |
|---|---:|---:|---:|---:|---|---|---:|---:|
| Investigator (inv) | 6 | 10 | 16 | 16 | StandaloneSlice + investigatorExpansion — pass | pilot run in CI 49142612885; expansion compiled, not run | 0 | 0 |
| Lawyer / litigation (law) | 7 | 15 | 22 | 22 | lawyerPilot + lawyerExpansion — pass | compiled, not run | 0 | 0 |
| HR / compliance (hr) | 7 | 10 | 17 | 17 | hrPilot + complianceExpansion — pass | compiled, not run | 0 | 0 |
| Forensic accountant (fa) | 7 | 9 | 16 | 16 | forensicPilot + forensicExpansion — pass | compiled, not run | 0 | 0 |
| Insurance SIU (siu) | 7 | 9 | 16 | 16 | siuPilot + siuExpansion — pass | compiled, not run | 0 | 0 |
| Journalist (jrn) | 8 | 14 | 22 | 22 | journalistPilot + journalistExpansion — pass | compiled, not run | 0 | 0 |
| Researcher / historian (res) | 8 | 12 | 20 | 20 | researcherPilot + researcherExpansion — pass | compiled, not run | 0 | 0 |
| Genealogist (gen) | 8 | 8 | 16 | 16 | genealogistPilot + genealogistExpansion — pass | compiled, not run | 0 | 0 |
| Individual / family (ind) | 7 | 16 | 23 | 23 | individualPilot + individualExpansion — pass | compiled, not run | 0 | 0 |
| **Total** | **65** | **103** | **168** | **168** | ProfessionalPilotTests + ProfessionalExpansionTests 23/23 (Mac host, 2026-12-14) | | **0** | **0** |

`JOBS.csv`: 168 rows, `implemented` = yes on all 168; `accepted` and `release_approved` = no on all 168 (no device run, no
practitioner review). `CaseJobCatalog.all.count == 168` is asserted by `ProfessionalExpansionTests/catalogue`.

What remains for release (none of it can be done by the agent):

- Physical-device runs D01–D08 (§5): small iPhone at the iOS 18 floor, current iPhone, iPad, phone + Mac over iCloud Drive and
  over another Files provider, oldest device timings, recipient package, upgrade and recovery. Until then no job is
  "device verified" and the narrow iPhone and wide iPad layouts of the job screens are built but not seen.
- An iOS Simulator run of the professional suites (they are in the CI iOS focused set; the local Mac has no simulator runtime).
- Signing, archive and Organizer validation, upload to internal TestFlight (owner, release authority).
- Native review of the ten machine-draft translations (needs_review) and practitioner review of each profession's jobs
  (none claims a statutory deadline, an official form or a practitioner's approval; general workflow except the two
  labelled pilot packs).
- The encryption decision (L-5, including case packages) — counsel + owner.
- Privacy and support pages: the phone's standalone features are described in the repository copy (see Distribution,
  2026-12-14); publishing the pages and confirming the App Privacy answers are the owner's.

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


### Runs on 2026-12-13 (third session: S3–S6, investigator pilot)

| Destination | Command | Discovered / executed | Result |
|---|---|---|---|
| macOS (My Mac) | after the shared-rules move: CaseFile, CaseNextSteps, ContradictionReviewInPlace, DeepDiveBatch3, EaseFixesA, ForensicEngagement, FundsTrace, GapReviewE05, SmartMapS7Money | 76 / 76 | pass |
| macOS (My Mac) | StandaloneSliceTests (6) + StandaloneCaseStoreTests (5) | 11 / 11 | pass on the first run and on two reruns |
| macOS (My Mac) | + LocalizationCatalogue, LocalizationConcept, LocaleIndependentResolution, IOSCompanion, ScanCompleteness, ArchiveIsolation, KeepBoth, AccessGate | 47 / 47 | 41 pass, 6 fail — IOSCompanion drafts/previews/casePackage/disclosureHistory, ScanCompleteness scanInterruptionRecovery, ArchiveIsolation draftIsolationAcrossArchives — all with `NSCocoaErrorDomain 513 / EPERM` (or `.writeFailed`) writing files with complete file protection in the test host's container. Reproduced twice. The code they exercise (SyncCore drafts/previews, SnapshotLedger) is not changed by these commits, and the same tests passed earlier today; cause not established (suspected: data-protection class A refused while this Mac's session was locked). Must be rerun before relying on them |
| iOS Simulator (generic) | `xcodebuild -scheme KalsmritikoshViewer -destination 'generic/platform=iOS Simulator' build-for-testing` | compiled / 0 executed | TEST BUILD SUCCEEDED, no warnings in viewer, SyncCore or test files; not executed (no runtime) |
| iOS device (generic) | Release build, `CODE_SIGNING_ALLOWED=NO` + `ci/ios-bundle-check.sh` | — | BUILD SUCCEEDED; bundle check OK (now also requires the speech recognition purpose, present in 11 languages) |

The new tests were written with the APIs they call; on the earlier code they do not compile, so no behavioural failing run of
the old code exists. Readers are scripted in tests for page images and audio (Vision and Speech need a device; Vision is known to
stall GitHub runners); plain-text and PDF reading, storage, coverage, search, flags, roles, closure, custody, the PDF and its
PDFKit read-back run for real.


### Runs on 2026-12-14 (fourth session: Mac CI failure, S7)

Mac CI run 49094677998 (commit `ed8f9656`, build-and-test): from its `build-and-test-logs` artifact (`build/TestResults.xcresult`
summary: 8,136 run, 1 failed, 5 expected failures, 49 skipped; all ten batches completed) the one failure was
`SEC07ErasureReachTests/keychainHoldsNothingCaseScoped` — the source audit found a new Keychain user,
`KalsmritikoshViewer/CaseStore.swift` (the standalone store key, S1/S2), not yet classified. Already fixed by `978401e0`
(classified in the test and as ST-29); rerun here: SEC07ErasureReachTests 5/5 pass. iOS CI run 49142612885 (`cfea88a7`)
job ios-viewer-tests: 31 discovered / 31 executed / 0 failed.

| Destination | Command | Discovered / executed | Result |
|---|---|---|---|
| macOS (My Mac) | Xcode RunSomeTests: SEC07ErasureReachTests | 5 / 5 | pass |
| macOS (My Mac) | StandaloneContinuityTests, StandaloneCaseStoreTests, StandaloneSliceTests, SEC07ErasureReachTests | 21 / 21 | pass (StandaloneContinuityTests failed on its first two runs — a package's operations were recorded before the package row (foreign key), and two expectations of the test itself; fixed, then pass) |
| macOS (My Mac) | PhoneCaseImportTests, SmartMapS9Tests, SmartMapS12Tests, LocalizationCatalogueTests, LocalizationConceptTests, StandaloneContinuityTests, IOSCompanionTests | 61 / 61 | pass |
| macOS (My Mac) | `bash ci/guards/run-all.sh`; `python3 scripts/l10n/l10n.py check`; model-name grep | — | all guards clean; l10n 0 problems; grep count 25 (unchanged, none in new files) |
| iOS Simulator (generic) | `xcodebuild -scheme KalsmritikoshViewer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build-for-testing` | compiled / 0 executed | TEST BUILD SUCCEEDED (the first attempt failed: the store's `CaseRow` alias collided with an iOS-only view; renamed) |
| iOS device (generic) | `xcodebuild -scheme KalsmritikoshViewer -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build` | — | BUILD SUCCEEDED |

JOBS.csv is unchanged by S7: continuing between devices is not one of the 168 job rows; it applies to every job's records.


### Runs on 2026-12-14 (fifth session: §8 professional pilots)

| Destination | Command | Discovered / executed | Result |
|---|---|---|---|
| macOS (My Mac) | Xcode RunSomeTests: ProfessionalPilotTests | 12 / 12 | pass (lawyer, HR, forensic, SIU, journalist, researcher, genealogist, individual, sharedRules, migrationV4, reconcilesWithWorkCenter, jobRecordsTravel); earlier failing runs fixed: forensic report re-checked its own row as a new one (exceedsOutstanding), two test expectations (a repeated send carries the sender's new log rows; "Llanover" also appears in the namesake comparison) |
| macOS (My Mac) | ProfessionalPilotTests + StandaloneCaseStore, StandaloneSlice, PhoneCaseImport, SEC07ErasureReach, SmartMapS9, LocalizationCatalogue, PersonaSlice | 56 / 56 | pass |
| macOS (My Mac) | suites touching the moved rules: CaseIssuance, FormStandardsA/B/C/CFollowUp/B6B9, GapReviewE08, PersonaSlice, PersonaSliceScreen, PrivilegeLog, ProcedureOutput, ProcedurePack, ProcedurePilot, StandaloneContinuity, JobOutcomeMatrix, ALCOAGroup4, InvestigationCaseSimulation, WorkplaceInvestigation, GUIWalkFixes20261209, SmartMapS11, SIUReferral, StudioRecordRepository, PractitionerFixes, CaseErasure, FactCheckMemo, PersonaDeliverables2 | ~330 | pass; twice a multi-suite run lost one test host at launch ("crashed with signal kill before establishing connection", tests "no result") — rerun alone, pass |
| iOS Simulator (generic) | `xcodebuild -scheme KalsmritikoshViewer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build-for-testing` | compiled / 0 executed | TEST BUILD SUCCEEDED |
| iOS device (generic) | `xcodebuild -scheme KalsmritikoshViewer -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build` | — | BUILD SUCCEEDED |
| macOS (My Mac) | `bash ci/guards/run-all.sh`; `python3 scripts/l10n/l10n.py check`; model-name grep | — | guards clean; l10n 0 problems (≈500 new viewer strings, ten machine-draft translations each); grep count 25 (unchanged) |
