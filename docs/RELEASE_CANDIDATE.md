# Release candidate — Investigations Made Easy v1 (candidate packet, not a release)

One current section, then the historical candidates. A product-code change after a packet makes a new candidate (§5).
Unsigned digests identify compiled code and are supporting evidence only; the submitted artifact is the signed, uploaded
build, whose identifiers the *owner* records in `release/approvals/distribution-archive.md`. Release status is the output of
`bash scripts/release-check.sh` — currently **BLOCKED**.

## Current candidates (2026-12-30; one universal app — version 3.1 (4), schema v241): the Mac release candidate and the iPhone/iPad release candidate, both commit 887765f2 — agent-prepared; unit, local Release builds and agent GUI-walk tested; no hosted CI on this commit (owner: "dont run ci")

Candidate: 887765f2b0a8fc6f9ca4bbeae3f2a3838a2de683
Platform: both
Counts: 2/2

Owner 2026-12-30: "fix all" (the nine-persona audit, re-checked on the code) and "in the end ready two release candidate". The two
candidates are one commit of the one universal app: archive it once for "Any Mac" and once for "Any iOS Device" and upload both to
the same App Store record (universal purchase).

| Candidate | Built from 887765f2, Release, Xcode 27.0, this Mac | Walked / tested |
|---|---|---|
| **Mac 3.1 (4)** | succeeds — arm64 + x86_64, macOS 15.6+, with its network helper, Share and clipper extensions | acceptance walk 47/47 (2 stated limits); permission sheet 8/8; export routes 82/83 (the one failure the known synthetic-pointer drag); the suites touching the day's changes 215/215 and 41/41 |
| **iPhone/iPad 3.1 (4)** | succeeds — generic iOS device, iOS 18.0+, `ci/ios-universal-bundle-check.sh` OK (identity, version, families, icon, privacy manifest, SQLCipher, Files keys, 11 languages, no Mac extensions) | the suites touching the day's changes 78/78 on the iPhone simulator (the nine-persona simulation among them); the whole suite on 969145d2, 7,561/7,563 (both failures test-side, fixed); the 2026-12-27/29 iPhone and iPad walks |

### What 887765f2 adds since 8bada503 (the nine-persona audit, 2026-12-30)

- **Studios' "Fill from case"** (bb03e4fd): documents matched by the document a row came from, not its file name (privilege log,
  HR evidence, forensic materials, researcher studies, genealogist searches — a same-named document and every unnamed "Document"
  after the first were skipped); journalist claims and the SIU chronology matched by their document and passage; the 40/20/60
  batches say what they left and the next fill adds it, with the case reader's limits; the SIU claimed amount only from the claim;
  field labels looked up without spaces or punctuation ("Claimed amount", "Date of loss" now match).
- **Persona simulation** (3c1325a9): what reaches the deliverable itself is measured and held at today's levels.
- **Professional Jobs** (887765f2): the 20 jobs whose work product is made in a studio show "Open <studio>" (reply log, screening,
  tracing schedule, privilege log, proof argument …); the Lawyer's production set opens Legal production.

The audit's money findings ("$0.00" for rupee rows, `$` printed, unreadable amounts dropped, equal amounts skipped) and five of its
eight "generic job" examples described `main` at aea1addb (8 December), not this branch; they were already fixed here.

### Open on these candidates

- Hosted CI on 887765f2 — not run at the owner's word (the last full run, on 8bada503, was green 22/22) — `release/approvals/ci.md`.
- The owner-side gates: distribution archive, TestFlight, StoreKit sandbox, legal-privacy, the publisher decision, persona
  journeys on the distribution build; for iOS also the platform added in App Store Connect with its listing and privacy label, a
  sandbox purchase on iPhone and Online AI on a device; merge to main so the site's updated Privacy Policy is live first.
- Not code: a timed practitioner benchmark of the 168 jobs (the pilot and practitioner review were waived 2026-12-12).

## Candidate 8bada503 (2026-12-29, superseded) — kept

Earlier candidate line: 8bada503e432705e61c409afe29f065b44949a46
Earlier platform: both

Owner 2026-12-26, "make both same": the Mac app itself runs on iPhone and iPad (one App Store record, universal purchase);
the separate iPhone/iPad Field app is not submitted. Owner 2026-12-29: "new release candidate for both — find more problems
if they exist, fix all". Supersedes 82c40e33 and the Mac 3.0 (3) upload build (f762372a, merged into this branch).

| Field | Value |
|---|---|
| Commit | `8bada503` on `ios-universal` (pushed), 39 commits after `investigations-next` f762372a |
| Version | **3.1 (4)** for every target (Mac 3.0 (3) is uploaded); the Safari clipper manifest 3.1 |
| Schema | **v241**, unchanged |
| Apps | One app on Mac, iPhone and iPad (`ecosanskritiinnovation.Kalsmritikosh`); the Mac's network helper, Share and clipper extensions stay Mac-only; relay unchanged |
| CI | full run 52583697783 on 8bada503 — `release/approvals/ci.md` |
| Tests on this Mac | iPhone simulator, the whole suite on 969145d2: 7,563 tests, 7,561 passed (both failures test-side, fixed in c70e4d1c; the 212 suites touching the day's changes then 1,574/1,574); Mac, the 271 suites touching the changes: 1,806 tests, 1,802 passed (3 StoreKit renewal tests fail the same way on the shipped f762372a tree on this Mac — `simulation-journeys.md`) |
| Release builds | Local, Xcode 27.0: iPhone/iPad Release (generic iOS device) succeeds and passes `ci/ios-universal-bundle-check.sh` (3.1 (4), iOS 18.0, Face ID and camera purposes, Files sharing); Mac Release succeeds (arm64 + x86_64, 3.1 (4), macOS 15.6). Hosted Xcode 26.6: both in run 52550574915 |
| Acceptance walk | Mac 47/47 with 2 stated limits; iPhone sample path walked — `release/approvals/acceptance-case-ui.md` |
| Store assets | 10 iPhone 6.9" and 10 iPad 13" captioned screenshots plus plain copies in `~/Downloads/InvestigationsMadeEasy-AppStore/universal-*`; the listing's iOS platform section in `release/APP_STORE_LISTING.md` |

### What 8bada503 adds since f762372a

- **iPhone and iPad** (the port's phases P1–P6, `docs/ios-universal/PLAN.md`): the whole app builds and runs on iOS 18+
  (Online AI on iOS 26+, the approved requests carried by the app itself in Routing/Providers, same allowlist and permission
  sheet); every screen walked on the iPhone and iPad simulators; exports to the Files app; the document camera; the Mac's open
  panels and alerts shown as the system's document picker and alert; phone layouts; no freeze.
- **Found and fixed on 2026-12-29 (audit of the Mac diff, iOS wording and dead controls, and App Review's path; an iPhone walk):**
  - the sample: every new case brings in the sample's eight documents (workspace made right after reading, by the address its
    files were stored under, not after a stopped read; a half-read sample read again; New case and Professional Jobs start in the
    sample's workspace) — walked: "8 documents in scope";
  - iPhone and iPad: about forty export, save, copy, backup, open-original and reveal buttons that were compiled out did their
    work (or are hidden where iOS cannot: Print, intake folder, DEVONthink, Relaunch); "Open original" logs only an actual open;
  - iPhone and iPad words: one rule list for the runtime and the catalogue (this Mac → this device, Finder → Files, Right-click
    → Touch and hold, Touch ID or your Mac password → Face ID, Touch ID or the device passcode …), Help and the tutorial included;
    Mac-only modules left out of Settings ▸ Modules; the app lock on return; the Face ID purpose string; receipts name iOS;
  - purchases on iOS confirmed in the active window scene (the simulated plan journeys had waited for good);
  - Mac and both: Esc closes the Export Center again; Search's "nothing matches" only for the search in the field; the Sources
    drop target; "Try a sample case" not offered inside the sample; the tutorial starts afresh after leaving the sample;
  - review notes match the app (welcome screen, sample questions, Highest Precision in the 3.1.2 disclosure); the website and
    the Privacy Policy describe the universal app (published when merged to main).
- **CI:** the universal app built for the iOS Simulator and a device (Release, 170 minutes) and the bundle checked; a Swift 6.3.3
  optimiser crash worked around; the standalone kalverify keeps compiling.

### Open on this candidate

- The owner-side gates as before (distribution archive, TestFlight, StoreKit, legal-privacy, publisher decision, persona
  journeys on the distribution build). New for iOS: add the iOS platform to the app's record in App Store Connect, its
  privacy label (the same answers as the Mac) and the iOS listing text; a sandbox purchase on iPhone; Online AI live on a
  device (not run: the eval key's limit resets 2027-01-01); merge to main so the site's new policy is published before the
  iOS submission.
- Agent GUI walks of the permission sheet and the full output-route list on 8bada503 (they need the screen unlocked).

## Upload builds after the candidate (2026-12-25/26) — what App Store Connect receives

The upload is candidate 82c40e33 plus these changes, each made for the upload:

| Build | Change | Why |
|---|---|---|
| Mac 1.1 → 2.0 → 3.0 (026ef95e, acb90ad6, 64b5b7cd) | The version (owner's choice: 3.0 for both apps); the Safari clipper manifest description cut to 109 characters | App Store Connect refused 1.0 (an approved Mac 1.0 already exists) and the 207-character description (limit 112) |
| 3.0 (2) (64b5b7cd) | Build number 2 | App Store Connect refused build 1 (already uploaded) |
| **3.0 (3)** (this commit) | **The sample archive reads its bundled documents** (`SampleReading.mayAutoRead`, used by `autoReingestEmptyRoots`), build number 3 | Found while porting to iPhone/iPad (2026-12-26): in the sample the background first read was refused like an import, so the bundled ProjectDelta folder was never read and "Try a sample case" — App Review's first step — showed an empty sample. Owner: fix before submitting ("yes to all", 2026-12-26) |

Verified for 3.0 (3): SampleReadingTests 3/3; SampleArchiveMode, Purchase, LovableProgram, SmartMapS18, HelpRegistry 71/71;
the Mac app builds; guards and check-claims pass. The same fix was verified live on the iPhone simulator (the 8 sample
documents read, topics built).

## Previous candidate (2026-12-24; combined macOS + iOS, the release on the recorded evidence, schema v241) — agent-frozen; unit, full CI (run 51621227329, every job green) and agent GUI-walk tested

Candidate: 82c40e33b5412fa6f5efe89f0d273a090e3e96d1
Platform: both

Supersedes 2dd810d8 (below), whose sections carry over unless stated here. Owner 2026-12-24: release on the evidence
already measured (the 98 % bar waived for this candidate), no more live testing, an agreement click and world-compliant
terms, the website published, and "no need to run ci".
Later the same day the owner asked for CI after all ("do all with ci as well"): the full run passed — see the CI row.

| Field | Value |
|---|---|
| Commit | `82c40e33` on `investigations-next` (8d590385 + one Support-page line), pushed 2026-12-24 |
| Schema | **v241** (Mac ledger: machine-reading checks, page kinds); phone case store unchanged |
| Apps | Mac app and iPhone/iPad app; relay unchanged |
| Local changes not in the candidate | none at freeze (the release records are committed after it) |

### What 82c40e33 adds since 2dd810d8 (all committed on `investigations-next`)

- **Release list A1–A10 of 2026-12-21**: e-mail formats from mailin (OST, TNEF, S/MIME with .p12 import, OLM), the
  format-coverage fixes D1–D17, reader honesty, the risk-based reading review (A3/A4: the online AI checks the Mac's reading
  of each scanned page, v240/v241), English only (the language chooser hidden, translations kept).
- **From 60 live cases** (22–24 December): a waiting machine reading is named and sent once per file; the scan review's
  controls keep their identifiers; a refused batch read is re-sent; longer network wait; e-mail attachments named; dates in
  words; the account's spending limit has its own message; counts, products, averages and divisions are the app's exact
  arithmetic; IP addresses, patent short forms, lot numbers and page ranges are labels.
- **Answers**: a conclusion whose only gap is a figure is shown as "AI's conclusion, not fully checked:" naming the figure.
- **Cost**: the own-key meter prices at the model that answered and counts refused replies (reconciled with Anthropic's bill).
- **Legal**: the first-launch agreement (Mac and iPhone/iPad), Terms 1.17, the Privacy Policy of 24 December, no on-device
  AI in any copy; the website published from `main`.
- **The bench** (`docs/BENCH.md`): the standing test loop, simulated before release (quick 12/12, full 60/60 steps pass).

### Evidence

| Item | Result |
|---|---|
| Live AI cases | 60 fictional cases, nine professions, every file type: about 95 % and 92 % fully right, no wrong fact (agent-graded; `docs/evidence/subject-cases-2026-12-22`, `niche-cases-2026-12-24`) |
| CI | **PASS** (`release/approvals/ci.md`): full run 51621227329 (head 381ac6fb = the candidate + records + a one-line fix to the CI script `ci/ios-viewer-tests.sh`; no app or test code differs), every job success — all ten Mac batches, the Release build, the iPhone/iPad tests 181/181 with the agreement test. The earlier partial, owner-waived record is kept below it |
| Acceptance walk | 47/47 + 2 stated limits; agreement walk 8/8 |
| Plan journeys | 27/28 (the StoreKit grace case, accepted as before) |
| Release check (2026-12-24, after these records) | `bash scripts/release-check.sh --candidate 82c40e33…`: **BLOCKED**, 11 PASS, 0 FAIL, 7 OPEN — the owner's gates: ui-consent-and-plans, output-routes, persona-journeys-distribution, distribution-archive, testflight, storekit, publisher-decision |
| Known, not blocking | text recognition in Hindi, Japanese and Arabic fails three format tests on the agent's Mac (English-only release); the live bench waits on the evaluation key's spending limit |

## Candidate 2dd810d8 (2026-12-19; combined macOS + iOS, scan review and OCR coverage, schema v237) — agent-frozen; unit, CI and agent GUI-walk tested (history)

Earlier candidate line: 2dd810d8ada23f1d7713ea63cbf19892f03d3fb3
Earlier platform: both · counts 22/22

Supersedes 67bf9f87 (below), whose sections carry over unless stated here. Owner 2026-12-18: "Do not freeze now; put the
scan-review, OCR and conflict-state work into this release, then re-run all verification"; Astra "behind an off-by-default
switch, tested only with mock replies"; DEVONthink switched off; 2026-12-19: keep the current report look (black on white).

| Field | Value |
|---|---|
| Commit | `2dd810d8` on `investigations-next`, pushed 2026-12-19 |
| Schema | **v237** (Mac ledger: transcription occurrences, revisions, decisions, current pointer, rebuild work, legacy marks); phone case store **v6** |
| Apps | Mac app and iPhone/iPad app; project file and relay unchanged |
| Local changes not in the candidate | none at freeze (the release records are committed after it) |

### What 2dd810d8 adds since 67bf9f87

- **UI review, appearance, country conventions** (6f492926 and before): Dark mode followed; 3D map in the app's colours with
  a High detail switch (off); each case's dates, numbers, money and paper in its country's conventions, professional terms
  for 12 countries; page titles, one search field, plural forms.
- **DEVONthink switched off** for this release (`17bd9656`).
- **Scan review (W2, W7)**: scanned, photographed, OCR, AI-read and typed text is used in the AI case reading only after a
  person compares it with the original and approves it — case Overview › "Scan readings to check" and "Check a scan
  reading" (original left, reading right, whole-page check, Approve / Hold / Withdraw). Decisions are append-only and
  generation-checked; a failed write publishes nothing; existing transcriptions are marked legacy, unverified.
- **Phone (W1)**: text found by case/evidence/version/part/page, never by part bytes; typed text needs its real page or time
  range and becomes case text only by approval; citations pinned to the approved text; image-only PDF pages read on the
  device as drafts; retry of unread pages.
- **OCR coverage (W3)**: picture areas under native text are read; per-page outcomes; narrow images "Read anyway"; TIFF
  frames; Office pictures listed unexamined; fixed confidence values never shown as accuracy; AI rescue page ranges.
- **Conflict-check states and import receipt (W4, W5)**: "No automatic comparison ran" unless a comparison actually ran;
  a scoped negative result; a per-import receipt with one outcome per file that persists until dismissed.
- **Astra (W6)**: Responses-API adapter with a mock transport only, behind a switch that is constant off in release builds.

### Verification on this commit

| What | Result |
|---|---|
| Hosted CI, full run on `2dd810d8` (run 50441338753) | **success, every job** — Mac batches and build-and-test first attempt; ios-viewer-tests 123/123 on attempt 2 (one UI-timing flake on attempt 1) (`release/approvals/ci.md`) |
| New suites (Mac host) | TranscriptionReview 9, ScanReadingReview 6, OCRCoverageW3 23, ConflictCheckStates 14, ImportReceipt 5, AstraResponsesAdapter 11, EvidenceReading 7 (phone store, run in the Mac host) |
| Agent GUI walks | `docs/evidence/gui-walk-2026-12-19/`: consent **8/8**; L1 **47/0**, 2 stated limits; routes **80/3** (the 2D map's synthetic-pointer checks, as before). `docs/evidence/gui-walk-2026-12-18e/` (54b5e207, no 3D or map change since): High detail **12/12**; 3D editing **25/25** |
| Simulation journeys | **25/26**, the StoreKit grace case accepted (as on candidates before 67bf9f87) |
| Guards, l10n | `bash ci/guards/run-all.sh` clean; `scripts/l10n/l10n.py check` 0 problems (154 new strings in ten languages) |
| Release check (2026-12-19, after these records) | `bash scripts/release-check.sh --candidate 2dd810d8…`: **BLOCKED**, 11 PASS, 0 FAIL, 7 OPEN — the same seven owner and person gates as 67bf9f87 |

### Known limits on this commit (disclosed)

- On the Mac, unapproved OCR text still reaches search, exports and extracted records; only the AI case reading is limited
  to approved text.
- Page-reading outcome labels ("No text detected", "Blank page", …) are English only.
- The review screen has no region marking, "request a better copy" or "no readable text" decision yet.
- The phone's own tests did not run on the local simulator (it refuses protected storage since it was erased); they pass in
  CI's iPhone job and inside the Mac test host.
- Case-status questions (status, responsible, overdue, next step) are answered on screens, not in Ask — planned for the
  first update.

### Not done on this commit — owner steps before release

As for 67bf9f87.

## Candidate 67bf9f87 (2026-12-18; combined macOS + iOS, the adaptive high-detail 3D path off by default and the gap fixes, schema v236) — agent-frozen; unit, simulator, CI and agent GUI-walk tested (history)

Candidate line at the time: 67bf9f871f18817f77386ad1d20874ab822b245c

Supersedes 71139602 (below), whose sections carry over unless stated here. Owner 2026-12-18: "complete all and that will be
our release candidate".

| Field | Value |
|---|---|
| Commit | `67bf9f87` on `investigations-next` (PR #169), pushed 2026-12-18 |
| Schema | **v236** (unchanged — no migration; the phone's case store unchanged) |
| Apps | as 71139602; project file and relay unchanged; new bundled resource set `SyncCore/SpatialMapUI/StudioMeshes/` (57 files, 6.8 MB, in both apps) |
| Local changes not in the candidate | none at freeze (the release records are committed after it) |

### What 67bf9f87 adds since 71139602

- **Adaptive high-detail 3D** (`36b6e73c`, owner 2026-12-17 `Kalsmritikosh_Adaptive_3D_Agent.md`): the kit's seven studio
  models with offline LOD1–3 and a checked loader; typed conservative assignment (rupee coins only for a confirmed INR
  debit, the return arrow only for the settlement rule's full reversal); a caution marker beside missing, held or disputed
  records; studio materials in linear light; per-frame detail levels with hysteresis, a full-detail cap and a triangle
  budget; adaptive quality (render scale, Low Power, heat). **The switch `spatialMapEnhanced` is OFF by default** — the
  instruction holds the rollout until device coverage; with it off the scene is exactly the existing one. Record:
  `docs/3d/ADAPTIVE_3D.md`, `docs/3d/PERFORMANCE.md`, `docs/3d/Device_results.csv`.
- **Picking for both paths**: only the tapped patch is rendered (kept patch-sized targets); a tap is picked without blocking,
  and a stale answer (another scene, a moved camera, a later tap) is dropped.
- **Gap fixes** (`e5192073`, gap assessment 2026-12-18 and the 2026-12-17 walks): the phone's request sheet names each empty
  field and says nothing was saved; Save cannot be sent twice; a recipient of spaces is no recipient; the request list says
  when it could not be read; New case says a country and a question are needed; the iPad compass sits below Back/Fit/View;
  the record menu opens off its own label.

### Verification on this commit

| What | Result |
|---|---|
| Hosted CI, full run on `67bf9f87` (run 50202178841) | **success, every job, first attempt** (`release/approvals/ci.md`) |
| New and touching suites (Mac host) | SpatialStudioTests 17 (loader corruption cases, assignment, detail and quality rules, switch-off identical, kit scenarios, GPU picking at 1×/2×/3× and 85/70 % render scale, async = blocking pick, patch = full-frame pixels); the 3D suites 98/98; SpatialPerformanceTests 5/5 (enhanced path included); RequestPersistence, ViewerSpatialJourney |
| iOS 27 simulator (iPhone) | SpatialStudio, SpatialGlyphPick (menu placement), RequestPersistence (sheet fields), ViewerSpatialJourney: 15/15 |
| Agent GUI walks (`docs/evidence/gui-walk-2026-12-18/`) | consent **8/8**; L1 **47/0**, 2 stated limits; routes **82/2** (route 40 DEVONthink; the 2D drag-to-link under the synthetic pointer — as before); 3D editing **24/24** (earlier runs' walk-check flakiness recorded) |
| Simulation journeys | **26/26** (the StoreKit grace-period case passed too) |
| Guards, l10n | `bash ci/guards/run-all.sh` clean; `scripts/l10n/l10n.py check` 0 problems (10 new strings in ten languages) |
| Release check (2026-12-18, after these records) | `bash scripts/release-check.sh --candidate 67bf9f87…`: **BLOCKED**, 11 PASS, 0 FAIL, 7 OPEN — the same seven owner and person gates as 71139602 |

### Not done on this commit — owner steps before release

As for 71139602, plus: the high-detail path on real devices (the device rows of `Device_results.csv` are not yet measured) before it is turned on by
default; a person's visual check of the studio models; MSAA tiers (not changed — 4× everywhere).

## Previous candidate (2026-12-18; combined macOS + iOS, the 3D map with its record menu, carrying and full screen, schema v236) — agent-frozen; unit, simulator, CI and agent GUI-walk tested (history)

Candidate line at the time: 7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7

Supersedes 6245396c (below), whose sections carry over unless stated here.

| Field | Value |
|---|---|
| Commit | `71139602` on `investigations-next` (PR #169), pushed 2026-12-17 |
| Schema | **v236** (unchanged — no migration) |
| Apps | as 6245396c; project file and relay unchanged |
| Local changes not in the candidate | none at freeze (the release records are committed after it) |

### What 71139602 adds since 6245396c

- **3D map editing and full screen** (owner 2026-12-17, "before release"): Mac — own full-screen window (Esc), the record
  menu (right-click, Control-click or hold: Focus, Trace, Open source, Pin, Hide from this view, Add note…, Mark disputed…,
  Link to…), hold-and-drag to move (the 2D map moves too; Undo), drop on another to open the link editor; notes and
  disputes as case notes naming the record, a hand-drawn line revised to doubtful; refusals in a recorded state or a closed
  case. iPhone/iPad — full screen (iPad with Done; the iPhone page hides the tab bar), long-press menu with Focus, Trace,
  Open source, Open record; the map opens framed on every record. Evidence: `docs/evidence/3d-editing-2026-12-17/`.
- **iPhone fixes found on the simulator** (older than this work): Back inside a case skipped the case (each case now has its
  own navigation stack); a tap on a record's picture never selected it (the touched 3D surface now answers the pick).
- CI: the release-build limit 150 → 210 minutes; the iOS background-state UI test accepts either background state (573e0dba).

### Verification on this commit

| What | Result |
|---|---|
| Hosted CI, full run on `71139602` (run 50113275021) | **success, every job, first attempt** (`release/approvals/ci.md`) |
| Touching suites (Mac host) | the 91 suites touching the changed types 638 passed, 0 failed; the 3D suites 61/61; new SpatialArrange 7, MacSpatialEditing 4, SpatialGlyphPick 2 (also on the iOS 27 simulator) |
| Agent GUI walks on a Debug build of 71139602 (`docs/evidence/gui-walk-2026-12-17b/`) | consent **8/8**; L1 acceptance **48 passed, 0 failed**, 1 stated limit; routes **82 passed, 2 failed** (route 40: DEVONthink not installed; the 2D map's drag-to-link under the synthetic pointer) — the hover card and Space Quick look now pass |
| 3D editing walks | Mac `scripts/3d/mac-edit-walk.sh` 23 passed, 1 walk-check artefact explained; iPhone 18 Pro and iPad Pro 13 simulators (iOS 27): every check passed (`docs/evidence/3d-editing-2026-12-17/README.md`) |
| Simulation journeys | all six plan journeys pass; the known StoreKit test-environment failure `billingRetryWithGrace…` |
| Guards, l10n | `bash ci/guards/run-all.sh` clean; `scripts/l10n/l10n.py check` 0 problems |
| Release check (2026-12-18, after these records) | `bash scripts/release-check.sh --candidate 71139602…`: **BLOCKED**, 11 PASS, 0 FAIL, 7 OPEN — the same seven owner and person gates as 6245396c |

### Not done on this commit — owner steps before release

As for 6245396c (devices D01–D08, signing/archive/TestFlight, encryption questionnaire, privacy pages, App Privacy, App Store
Connect products, relay sandbox check, SHIP-13, routes 18/24/25/41 and the 2D drag-to-link by a person, the binding decision
to submit), plus real iPhone/iPad/Mac checks of the 3D editing. The owner's adaptive high-detail 3D assignment of
2026-12-17 (`Kalsmritikosh_Adaptive_3D_Agent.md`) is NOT in this candidate: it asks for its own feature branch with the
enhanced path off for release, and its asset kit is not yet available here.

## Previous candidate (2026-12-17; combined macOS + iOS with the 3D map, schema v236) — agent-frozen; unit, simulator, CI, agent GUI-walk and live-AI tested (history)

Candidate line at the time: 6245396cd2befe13cbd9e5f59096d3909ccf0e89

Supersedes b58b8755 (below). Everything in that section and the ones it refers to (bundle identifiers, versions,
toolchain, models, relay, owner decisions) carries over unless stated here.

| Field | Value |
|---|---|
| Commit | `6245396c` on `investigations-next` (PR #169), pushed 2026-12-17 |
| Schema | **v236** (unchanged) |
| Apps | as b58b8755: Mac `ecosanskritiinnovation.Kalsmritikosh` 1.0 (1), iPhone/iPad `ecosanskritiinnovation.KalsmritikoshViewer` 1.0 (1). Project file and relay unchanged since b58b8755; the CI workflow gained the Metal toolchain step (3D shaders) |
| Local changes not in the candidate | none at freeze (the release records below are committed after it) |

### What 6245396c adds since b58b8755 (32 commits)

- **3D Orbit map** (owner 2026-12-15: "with 3d we will release it"): stages 1–7 of the 3D kit — Metal renderer in both
  apps (MetalKit, shared `SyncCore/SpatialMapUI`), interaction, live Mac and iPhone/iPad maps from the authorised
  projection/board, one shared settlement rule (§6.2) for the phone board and the Mac, recovery to 2D/List, auto-orbit off
  under Low Power Mode or heat, flag on by default (the map opens in 2D until the person picks 3D Orbit). Record:
  `docs/3d/STATUS.md`, `docs/3d/REVIEW_PACKET.md`; on-screen Mac walk 57/57 (`docs/3d/evidence/mac-live/`).
- **Investigator runs with the AI** (owner's key): INV-104 7/7 (`docs/evidence/investigator-run-2026-12-16/`), then five
  solved cases in five subjects — **38 of 40 correct, none confidently wrong**
  (`docs/evidence/five-cases-2026-12-17/README.md`). Fixes from them: auto-filled money stays out of the figures until
  accepted; AI kinds for hinted statement rows by reference; slash-joined identifiers; the "may contradict" search kept
  inside the case; no time estimate from a coarse job's first step (dee10e04); quote-checked answers no longer say their
  confidence details are missing; follow-up questions not wrapped in questions (830da72c).
- **CI repairs**: the test target's type-check timeout (b6d546cf), the "(s)" plural and a missing English plural
  (3f3badd1), the paravirtual-GPU recovery test (8d53f136), two tests (6245396c: the English singular; a UUID-flaky check).

### Verification on this commit

| What | Result |
|---|---|
| Hosted CI, full run on `6245396c` (run 49999230092) | attempt 1: guards, build-for-testing, **test-batch 1–10 and build-and-test success (7,674 tests, 7,625 executed, 0 failed, 49 skipped, floor 3,836)**, ios-app-build, migration-matrix, parser-fixtures, report-receipt-integrity, sensitive-export success; ios-viewer-tests failed one UI test (`testLeavingAndReturningKeepsTheAppUsable`: the app reached the background suspended state, not `.runningBackground`, within 10 s — viewer code unchanged since it passed on the two runs before); release-build cancelled at its 150-minute limit inside the whole-module optimizer (`BottomUpFunctionOrder`, RELEASE-WATCH sample at 1 h; earlier Release builds 1 h 57 – 2 h 05). Attempt 2 (failed jobs re-run): ios-viewer-tests **success** (123 tests); release-build **success** in 2 h 27 min (`release/approvals/ci.md`) |
| Agent GUI walks on a Debug build of 8d53f136 (= the candidate's app code; 6245396c adds two test files) — `docs/evidence/gui-walk-2026-12-17/` | consent walk **8/8**; L1 acceptance walk **47 passed, 0 failed**, 2 stated limits; routes walk **80 passed, 4 failed** — the same four as on b58b8755 (route 40: DEVONthink not installed; the map story's hover card, Space Quick look and drag-to-link did not respond to the synthetic pointer) |
| Live AI (owner's evaluation key, Opus 5.5) | five solved cases, 40 questions: 38 correct, 1 partly, 1 correct conclusion withheld, 0 wrong; 5–65 s per question (`docs/evidence/five-cases-2026-12-17/README.md`) |
| Simulation journeys | all six plan journeys pass on 8d53f136; the known StoreKit test-environment failure `billingRetryWithGrace…`; relay unchanged (58/58 as recorded on b58b8755) |
| Touching suites (Mac host) | SettlementRule (3 suites), SpatialPerformance, ViewerSpatialJourney, SpatialEvidenceJourney, ChronologyOriginal 38/38; AnswerPresentation + UnifiedPathNewFeature 15/15; LocalizationCatalogue + LocalizationConcept + MoneyAwaitingReview 13/13; SpatialRecovery 3/3; SettlementRule + MoneyAwaitingReview 21/21; CaseWorkspace 7/7 |
| Guards, l10n | `bash ci/guards/run-all.sh` clean; `scripts/l10n/l10n.py check` 0 problems |
| Release check (2026-12-17, after these records) | `bash scripts/release-check.sh --candidate 6245396c…`: **BLOCKED**, 11 PASS, 0 FAIL, 7 OPEN, exit 1. PASS: guards, claims, schema-pin, fair-eval, no-debug-boot-args-in-release, ci, candidate-packet, acceptance-case-ui, simulation-journeys, relay-host-configured, legal-privacy. OPEN: ui-consent-and-plans (SHIP-13, owner, TestFlight), output-routes (routes 18, 24, 25, 41 not walked; 40 container limit; the map pointer checks), persona-journeys-distribution, distribution-archive, testflight, storekit (signed builds), publisher-decision (owner) |

### Not done on this commit — owner steps before release

As for b58b8755 (items 1–7 of 6985bbe0: device runs D01–D08, signing/archive/upload/TestFlight for both apps, the
encryption questionnaire, publishing the privacy and support pages, the App Privacy answer, App Store Connect products,
the relay sandbox check), SHIP-13, routes 18, 24, 25 and 41 and the map story pointer checks by a person, the owner's
binding decision to submit (`release/approvals/publisher-decision.md`), and for the 3D map: iPhone/iPad and older-Mac
recordings, the Release Metal library in a signed archive for each platform, and the visual sign-off against the HTML
reference (waived checks stay disclosed as not done — owner 2026-12-12).

Open findings recorded, not changed (product decisions): the case-wide "Conflicts: N" under every answer; "may
contradict" counts saturating at 5; duplicate rule/AI money records awaiting review; one correct date conclusion withheld
by the verifier (`docs/evidence/five-cases-2026-12-17/README.md`).

## Previous candidate (2026-12-15, evening; combined macOS + iOS, schema v236) — agent-frozen; unit, simulator, CI and agent GUI-walk tested (history)

Candidate line at the time: b58b8755049014b5ec36616cb1c9772920887b45

Supersedes 5964fbd6 (below, withdrawn the same day) and 6985bbe0. Everything in those sections (bundle identifiers,
versions, toolchain, models, relay, owner decisions) carries over unless stated here.

| Field | Value |
|---|---|
| Commit | `b58b8755049014b5ec36616cb1c9772920887b45` on `investigations-next` (PR #169), pushed 2026-12-15 |
| Schema | **v236** (unchanged) |
| Apps | as 6985bbe0: Mac `ecosanskritiinnovation.Kalsmritikosh` 1.0 (1), macOS 15.6+; iPhone/iPad `ecosanskritiinnovation.KalsmritikoshViewer` 1.0 (1), iOS/iPadOS 18.0+. No iOS, extension, relay or project file changed since 6985bbe0 |
| Local changes not in the candidate | none at freeze (the walk-script fixes used by the walks are committed with the records; they are not app code) |

### What b58b8755 adds

Everything listed for 5964fbd6 below (the permission sheets hosted by every sheet that can ask for them, the Search
wording, the hosted-runner perf ceilings and batch dealing, the sized walk window), and:
- **Consent fix** (b58b8755, P0, found by the agent's consent walk on 5964fbd6): 8a6fda26 let only the innermost open
  host present the permission sheets; on the running app no "Let the AI read this case?" sheet appeared over the Ask
  panel and the case read was declined without the person. Now every open nested host presents them (as walked on
  9844803d) and only the innermost copy, or the root with none open, may decline on dismiss.

### Verification on this commit

| What | Result |
|---|---|
| Hosted CI, full run on `b58b8755` (run 49512679592, 2026-12-15 09:54–12:43 UTC) | **success, every job**: guards, build-for-testing, test-batch 1–10, build-and-test (7,555 tests, 7,506 executed, 0 failed, 49 skipped, floor 3,836; verifier attack matrix), ios-app-build, ios-viewer-tests, release-build, migration-matrix, parser-fixtures, report-receipt-integrity, sensitive-export |
| Agent GUI walks on a Debug build of b58b8755 (`docs/evidence/gui-walk-2026-12-15-fix/`, `…-consent-recheck/`) | consent walk **8/8**; L1 acceptance walk **47 passed, 0 failed**, 2 stated limits; routes walk **80 passed, 4 failed** — every route it reaches passes except 40 (DEVONthink not installed; container limit); routes 12 and 16 now pass; the map story's hover card, Space Quick look and drag-to-link did not respond to the walk's synthetic pointer (open, not classified) |
| Simulation journeys | all six plan journeys pass on b58b8755; the known StoreKit test-environment failure `billingRetryWithGrace…`; relay 58/58 |
| Touching suites | LovableProgramTests 34/34, AgentSplitX4, PersonaWalkShell, CaseWorkspaceChrome (61/61 together) after the fix; earlier on 8a6fda26..cd3c939c the 36 suites referencing the changed views 296/296 |
| Guards, l10n | `bash ci/guards/run-all.sh` clean; `scripts/l10n/l10n.py check` 0 problems; model-name grep 25 lines as before |
| Release check (2026-12-15, after these records) | `bash scripts/release-check.sh --candidate b58b8755…`: **BLOCKED**, 11 PASS, 0 FAIL, 7 OPEN, exit 1. PASS: guards, claims, schema-pin, fair-eval, no-debug-boot-args-in-release, ci, candidate-packet, acceptance-case-ui, simulation-journeys, relay-host-configured, legal-privacy. OPEN: ui-consent-and-plans (SHIP-13, owner, TestFlight), output-routes (routes 18, 24, 25, 41 not walked; 40 container limit; the map pointer checks), persona-journeys-distribution, distribution-archive, testflight, storekit (signed builds), publisher-decision (owner) |

### Not done on this commit — owner steps before release

As listed for 6985bbe0 below (items 1–7: device runs D01–D08, signing/archive/upload/TestFlight for both apps, the
encryption questionnaire, publishing the privacy and support pages, the App Privacy answer, App Store Connect products,
the relay sandbox check), SHIP-13 (the credit meter on a real AI plan in TestFlight), routes 18, 24, 25 and 41 and the
map story pointer checks (hover, Space Quick look, drag-to-link) by a person, and the owner's binding decision to submit
(`release/approvals/publisher-decision.md`).

## Withdrawn candidate (2026-12-15, morning) — 5964fbd6, withdrawn the same day: the consent walk on it failed (history)

Candidate line at the time: 5964fbd6b11ce08d399b93c8cc07aa7065621c5e

Supersedes 6985bbe0 (below). One candidate for both apps, as decided by the owner on 2026-12-14. Everything in the
6985bbe0 section (bundle identifiers, versions, toolchain, models, relay, owner decisions) carries over unchanged unless
stated here.

| Field | Value |
|---|---|
| Commit | `5964fbd6b11ce08d399b93c8cc07aa7065621c5e` on `investigations-next` (PR #169), pushed 2026-12-15 |
| Schema | **v236** (unchanged) |
| Mac app / iPhone and iPad app | as 6985bbe0: `ecosanskritiinnovation.Kalsmritikosh` (+ Share, Clipper, NetworkHelper) 1.0 (1), macOS 15.6+; `ecosanskritiinnovation.KalsmritikoshViewer` 1.0 (1), iOS/iPadOS 18.0+. No iOS, extension, relay or project file changed since 6985bbe0 |
| Relay | unchanged (deployed 2026-12-13, version `83f45627`) |
| Local changes not in the candidate | none at freeze (`git status` clean) |

### What 5964fbd6 adds since 6985bbe0

- **The case's AI permission sheet over "Ask about this case"** (9844803d, P0, regression since L2 43d84a66): the
  permission was asked of the window root, which cannot show a sheet while the Ask panel (a sheet) is up, so a case
  question waited forever at "Reconstructing from your archive…". The panel now hosts the permission sheets.
- **Every sheet that can ask for an AI permission hosts them** (8a6fda26, the audit after 9844803d): the story of a topic
  (Library), Investigate (Ask, also inside the case Ask panel) and Saved questions' re-investigate, Online tools, the tool
  hub, the import queue (two places), the case map's method review (two places), Draw the story, the tools panel (case
  assistant) and a job's result; only the innermost open host presents them; "Run job now" and "Look for conflicts with
  AI" start their work after their sheet has closed. Test: LovableProgramTests/everyAIStartingSheetHostsThePermissionSheets.
- **Search wording** (cd3c939c, E01 follow-up): with a case open, the library's empty Search screen says the box at the
  top searches that case and that the examples below search every document (ten machine-draft translations,
  needs_review).
- **Test and CI only**: the map story's per-frame budgets get a 2× ceiling on hosted runners only (c31703f0; strict 4 ms /
  2 ms on real hardware); CI deals suites into batches by estimated minutes and gives a batch 60 minutes (5964fbd6); the
  walk scripts size the app's window to the screen (4b2a20a5).

### Verification on this commit

| What | Result |
|---|---|
| Hosted CI, full run on `5964fbd6` (run 49483491569, 2026-12-15 06:56–09:00 UTC) | **success, every job**: architecture-guards, build-for-testing, test-batch 1–10, build-and-test (7,555 tests, 7,506 executed, 0 failed, 49 skipped, floor 3,836; verifier attack matrix), ios-app-build, ios-viewer-tests, release-build, migration-matrix, parser-fixtures, report-receipt-integrity, sensitive-export (`release/approvals/ci.md`) |
| Runs between 6985bbe0 and 5964fbd6 | 49388527998 (d89cd613) failed on the motion-frame budget on a shared runner → c31703f0; 49449199973 (4b2a20a5) failed on batch 9's 50-minute step limit (persona walk dealt with a tenth of the rest; every test that ran passed) → 5964fbd6 |
| Touching suites (Xcode MCP, this Mac) | LovableProgramTests 34/34; the 36 suites that reference the changed views 296/296; GapReviewE01 8/8 with Navigation, Interface language, Localization catalogue and Report suites 37/37; CaseMapPerfHarnessTests/mapStoryBudgets (strict budgets: first paint 31.8 ms, hover 0.337 ms, motion 1.20 ms) |
| Simulation journeys (`release/approvals/simulation-journeys.md`) | all six plan journeys pass on 4b2a20a5 (= the candidate's app code); the known StoreKit test-environment failure `billingRetryWithGrace…` as on every recent candidate; relay `npm test` 58/58 |
| Guards, l10n | `bash ci/guards/run-all.sh` clean; `scripts/l10n/l10n.py check` 0 problems; the model-name grep finds the same 25 lines as before |
| GUI walks on this commit | **not run** — the Mac's screen was locked all session (`IOConsoleLocked = Yes`). The consent walk passed 8/8 on 9844803d before 8a6fda26 changed the presentation; the L1 walk (47 passed) and the routes walk are on 6985bbe0/9844803d. Gates acceptance-case-ui, ui-consent-and-plans and output-routes name 5964fbd6 and stay open until these walks run |
| Release check (2026-12-15, after these records) | `bash scripts/release-check.sh --candidate 5964fbd6…`: **BLOCKED**, 10 PASS, 0 FAIL, 8 OPEN, exit 1. PASS: guards, claims, schema-pin, fair-eval, no-debug-boot-args-in-release, ci, candidate-packet, simulation-journeys, relay-host-configured, legal-privacy. OPEN: acceptance-case-ui, ui-consent-and-plans, output-routes (the GUI walks on this commit, screen locked), persona-journeys-distribution, distribution-archive, testflight, storekit (need signed builds), publisher-decision (owner) |

### Not done on this commit — owner-only steps before release

As listed for 6985bbe0 below (items 1–7: device runs D01–D08, signing/archive/upload/TestFlight for both apps, the
encryption questionnaire, publishing the privacy and support pages, the App Privacy answer, App Store Connect products,
the relay sandbox check), plus: the GUI walks on 5964fbd6 on an unlocked screen (the agent can run them:
`scripts/gui-walk-l1.sh`, `docs/evidence/gui-walk-2026-12-15/walk-consent.sh`, `scripts/gui-walk-routes.sh`), and the
owner's binding decision to submit (`release/approvals/publisher-decision.md`).

## Previous candidate (2026-12-14, combined macOS + iOS, schema v236) — agent-frozen, unit, simulator and CI tested only (history)

Candidate line at the time: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd

One candidate for both apps: the owner decided on 2026-12-14 to release the Mac app and the iPhone/iPad app together
(decision relayed to the agent). Both are built from this one commit; the Mac app and the iOS app are uploaded as two
App Store Connect apps (or one app record per platform as the owner sets it up), each with its own signed build.

| Field | Value |
|---|---|
| Commit | `6985bbe0650bacc6a9ee9cdc02075256d06d85fd` on `investigations-next` (PR #169), pushed 2026-12-14 |
| Schema | **v236** (`SchemaMigrations.latestVersion`; v236 = C03 `case_disclosure_events`) |
| Mac app | `ecosanskritiinnovation.Kalsmritikosh` (with `…Kalsmritikosh.KalsmritikoshShare`, `…Kalsmritikosh.KalsmritikoshClipper`, `…Kalsmritikosh.KalsmritikoshNetworkHelper`), `MARKETING_VERSION` 1.0, `CURRENT_PROJECT_VERSION` 1; macOS 15.6 or later |
| iPhone and iPad app | `ecosanskritiinnovation.KalsmritikoshViewer`, `MARKETING_VERSION` 1.0, `CURRENT_PROJECT_VERSION` 1; iOS/iPadOS 18.0 or later (`TARGETED_DEVICE_FAMILY` 1,2) |
| Toolchain | Xcode 27, Swift 6 language mode |
| Models | unchanged: AI plans and the own Anthropic key on Claude Opus 5.5 (`claude-opus-5-5`) through the relay or the person's key; the iOS app offers no AI answers (deterministic search only) |
| Relay | deployed 2026-12-13, Cloudflare version `83f45627-24e5-4076-897e-938f7ebe83ae` (rollback `35fda726`), from the relay source of CI-green `970528c2`, unchanged at this commit; `npm test` 58/58 before deploy; `/v1/sellable` true, transcription false; unauthenticated `/v1/messages` 402 (`release/RELAY_DEPLOY_PLAN.md`) |
| Local changes not in the candidate | none at freeze (`git status` clean) |

### What 6985bbe0 adds since the previous candidate 992afe17 (306 commits)

- **Lovable programme** (owner 2026-12-06, `docs/LOVABLE_PROGRAM.md`): first run with value before the plan sheet, the
  report as a signable document, auto-fill of a case with undo (schema v225), "This answer is wrong" reports (v226), case
  reference numbers (v227), who approved a payment or decision (v228); recordings transcribed on the Mac only (LS33, terms
  1.15); a privilege mark carried across a document's versions (LN29, 7a7f24b3).
- **Map story and map history** (2026-12-10): wider drawable links and the family tree (v229, v230), every card move and
  map version kept (v231).
- **Language and country** (owner 2026-12-10, CS1–CS6, `docs/owner-instructions-2026-12-10/CS*_RESULT.md`): stable job
  definitions and operation ids for the 168+16 jobs (v233), case workflow templates (v232), per-case professional context
  as append-only revisions (v234), **11 interface languages** (machine-translated drafts, `needs_review`, English
  governing), two pilot procedure packs (India court-linked matter; England and Wales investigation; not
  practitioner-reviewed) with procedure records and dates (v235), the nine persona routes with ran/produced/reviewed
  completion, and the visible workspace fixes at real window sizes.
- **Form standards** (owner 2026-12-12, `docs/owner-instructions-2026-12-12/A_RESULT.md`, `B1_B5_RESULT.md`,
  `B6_B9_C_RESULT.md`): six correctness defects A1–A6 (issue retry, schedule totals, reversals, currency precision,
  empty renders, source references),
  the nine personas' professional outputs B1–B9, and the template registry and page design (C).
- **Gap review** (owner 2026-12-12, `E01_E04_RESULT.md`, `E05_E09_RESULT.md`): case searches stay inside the case (E01),
  current people, dates and drafts with visible read states (E02/E03), the calculation behind a money answer (E04), the
  next action opens the exact record (E05), import repair where it is shown (E06), the assignment drives setup (E07),
  evidence-language status (E08), uncertain identities (E09), and the daily view (§3).
- **iPhone and iPad app** (`docs/owner-instructions-2026-12-12/IOS_COMPANION_RESULT.md`, `docs/ios-release/STATUS.md`):
  the companion checks C01–C12 (package format 2 with encrypted originals and sender recognition, sync states and
  conflicts, private previews, search to document 5,001, signer recognition), the case package disclosure history (C03,
  v236), the critical fixes P0-01–P0-04 (partial scans, unsaved work per archive, stays locked without authentication,
  "Keep both" keeps both); the standalone phone cases S1–S7 (encrypted case store, offline capture with custody, find
  and verify, case board, professional work, reports with receipts, continuing between devices with signed packages);
  **all 168 Appendix A jobs** (65 pilot + 103 expansion) on one shared engine; the restriction of health papers,
  sensitive family papers, restricted records' evidence and protected sources (2fc51349, P0 privacy); privacy and support
  copy for the phone (not published).
- **Test-only** (6985bbe0): the map story motion budget is measured over 60 frames after 5 warm-up frames (median); the
  4 ms budget is unchanged.

### Verification on this commit

| What | Result |
|---|---|
| Hosted CI, full run on `2fc51349` (run 49284699132, 2026-12-14 12:19–16:28 UTC) | ios-viewer-tests, architecture-guards, parser-fixtures, sensitive-export, migration-matrix, release-build, report-receipt-integrity **success**. build-and-test **failure**: 7,552 tests in 1,164 suites ran in 10 batches; batches 1–7, 9, 10 passed, batch 8 failed on one test — `CaseMapPerfHarnessTests/mapStoryBudgets()` "motion frame at 60 money lines: 4.045875 ms" against a 4 ms budget on a shared runner |
| 6985bbe0 vs 2fc51349 | `git diff --stat 2fc51349 6985bbe0`: 1 file, `KalsmritikoshTests/CaseMapPerfHarnessTests.swift` (test-only, 8+/3−). App, extension, viewer and relay code identical. Locally the changed test passes (motion frame 1.36 ms) |
| Hosted CI on the candidate itself (run 49344624509, head `6985bbe0`) | success, all eight jobs (2026-12-14 17:12–20:40 UTC) |
| Earlier fully green runs | `38d84999` run 49173494935 (all eight jobs, Mac + iOS); `970528c2` run 49071777098 (all seven Mac jobs) |
| Accuracy | offline replay 104/106 with 0 confidently wrong after E04 (the agent's own rescoring, not blind); the owner accepted the offline accuracy against the 98 % bar (2026-12-12); no live blind run on this candidate (waived by the owner) |
| Release check (2026-12-14, after these records) | `bash scripts/release-check.sh`: **BLOCKED**, 8 PASS, 0 FAIL, 10 OPEN, exit 1. PASS: guards, claims, schema-pin, fair-eval, no-debug-boot-args-in-release, candidate-packet, relay-host-configured, legal-privacy (owner acceptance, see its provenance note). OPEN: ci (the confirmation run is pending), acceptance-case-ui, simulation-journeys, ui-consent-and-plans, output-routes (records name earlier candidates), persona-journeys-distribution, distribution-archive, testflight, storekit (need signed builds), publisher-decision (owner) |

### Owner decisions this candidate relies on

- 2026-12-14: release macOS and iOS together, from one candidate.
- 2026-12-12 (`SHIP_DECISIONS.md`): ship without counsel (LN21 accepted); owner-side checking waived — pilot,
  native/practitioner review, VoiceOver person check, 8 GB Mac, live blind run; the disclosures stay (translations are
  unreviewed machine drafts; procedure packs are not practitioner-checked); the accuracy bar stays 98 %.
- 2026-12-12: offline accuracy accepted (104/106, 0 confidently wrong, agent rescoring).

### Not done on this commit — owner-only steps before release

1. **Device runs D01–D08** for the iPhone/iPad app (`docs/ios-release/STATUS.md` §5): small iPhone at iOS 18, current
   iPhone, iPad, phone + Mac over iCloud Drive and over another Files provider, oldest device timings, recipient package,
   upgrade and recovery. No iOS test has run on a device; the viewer tests ran on the CI simulator only.
2. **Signing, archive, validation, upload and TestFlight for both apps** (Mac App Store archive and iOS archive from this
   commit; the gates `distribution-archive`, `testflight`, `storekit` and `persona-journeys-distribution` need these).
3. **Apple encryption questionnaire** (export compliance) for the iOS app — `ITSAppUsesNonExemptEncryption = NO` is set,
   pending the decision L-5, which now names the case packages — and for the Mac app.
4. **Publish the privacy and support pages** (`docs/privacy.html`, `docs/support.html`, terms 1.15 and the ten
   translated terms pages), including the phone's standalone cases, camera and microphone.
5. **Confirm the iOS App Privacy answer "Data Not Collected"** in App Store Connect (`release/APP_PRIVACY_LABEL.md`).
6. **App Store Connect**: the subscription and pack products (including Highest Precision), the App Store Server
   Notifications URL, and the 16-day billing grace period.
7. **Relay sandbox check, step 4** of `release/RELAY_DEPLOY_PLAN.md` (a Sandbox/TestFlight AI plan on a test Mac: one
   English question, one long Hindi passage, a pay-as-you-go pack after the day's allowance), then step 5 (the next-day
   cron check).
8. The owner's binding decision to submit this candidate (`release/approvals/publisher-decision.md`), and the GUI-walk
   and simulation evidence gates, which name earlier candidates (`acceptance-case-ui` 7529e670, `output-routes` ccbb008b,
   `ui-consent-and-plans` e61f9002, `simulation-journeys` 992afe17) and are not re-pointed without a re-run on this commit.

## Previous candidate (2026-12-05, relay live + cost cuts + pre-freeze check-up + legal/privacy review fixes, schema v224) — agent-frozen, simulation and unit tested only (history)

Candidate line at the time: 992afe17cab83edc0bc9a60126615e3afc6e5c19

992afe17 = ea0cc7fa + the work of 2026-12-02 → 12-05 (owner requests), product code and its tests:
- **Legal position** (52984693): terms 1.14 (2 December 2026: your responsibilities, severability, Highest Precision), privacy policy, the report disclaimer, "a separate AI reading" wording.
- **Second debug pass** (52e5d809): background AI work never asks (BackgroundAIWork); cancellable send dialogs; erasure cancels a case's background AI work; page-reading permission re-checked per document.
- **Relay deployed** (f0acc29f, adf60a6d, 6f16550a): `kals-ai-relay.kalsmritikosh-ai-relay.workers.dev` (Cloudflare, D1 `kals-relay`), live holds settled by the request or the daily job, per-script request sizing, `GLOBAL_CAP_USD` 100 during review (300 at the public release). Redeployed 2026-12-05 with the 86d3c600 hold fixes (version 0004f73b), `/v1/sellable` true.
- **Context and cost** (246ff05e, 92e05a44, 431aa564, 43f96616, 4c425a14): the standing rules cached as their own block; the own Anthropic key defaults to **Claude Opus 5.5** (as the AI plans); the second AI check triggers only on the answer's own conflicts; the second look by plan (`SecondLookPolicy`: Highest Precision every answer, AI Pro risky answers, the rest none). First LIVE fair evaluation FAIR12-LIVE (`docs/evidence/agent-eval-2026-11-23/FAIR12-LIVE.md`): Opus 5.5 blind 96–98 % correct, 1 confident-wrong in 106; Sonnet 5.5 91.5 %, Haiku 5.5 81.1 % (below the owner's 98 % bar, plans stay on Opus 5.5); about $0.08 a question on AI Included after the cuts.
- **Checker fixes** (75babd5f) and the **pre-freeze check-up** (86d3c600, four independent reviews): a comparison claim takes another document's value only inside its comparison clause; a stated day gap must match its dates; equal payments to two named payees under one batch code stay two; credit-note prefixes are not the code; the erasure wait is really bounded and an answer for a case erased during its read is refused; relay hold-write failures release the reservation.
- **Legal/privacy review fixes** (0024686d, e914d961, d46c67d0, 992afe17): the case map assistant previews the case text it sends; an import's AI permission covers that import only (in memory; post-import checks and later imports outside it); DATA_FLOW v12, THREAT_MODEL v6, privacy policy (5 December 2026), listing and IAP setup with Highest Precision (US$249 / US$2,489.99; India ₹22,999 / ₹2,29,999).

Frozen by the agent (Claude) so the gates can be checked against one commit. It is the code to build and upload only if the
owner accepts it. Commits after it that change only docs, evidence or approvals do not change the candidate (§5).

| Field | Value |
|---|---|
| Branch | `investigations-next`, PR #169 |
| Local changes not in the candidate | Xcode user metadata (`xcschememanagement.plist`), Xcode-extracted entries in `InfoPlist.xcstrings` (app and share extension) and `Localizable.xcstrings`, and the git-ignored relay deploy cache (`relay/.wrangler/`). These are not product code |
| App version | `MARKETING_VERSION` 1.0, `CURRENT_PROJECT_VERSION` 1 |
| Schema | **v224** (`SchemaMigrations.latestVersion`; `MigrationMatrixTests` pin; `scripts/release-check-schema-pin.sh`) |
| Platforms / toolchain | macOS 15.6 or later; Xcode 27, Swift 6 language mode |
| Models | AI plans and the own Anthropic key: Claude Opus 5.5 (`claude-opus-5-5`; server-side fallbacks Opus 5 / Opus 4.8 at their own rates) |
| Verification on this commit (agent, this Mac, Xcode MCP `RunSomeTests`, Debug test host, no network) | `PurchaseStoreKitTests` + `CaseReadBudgetTests` 26/26 with all six plan journeys (`release/approvals/simulation-journeys.md`); relay `npm test` 50/50. Over 86d3c600..992afe17 (same day): the suites touching each changed type — the checker and money suites (Accuracy D1–G4, E20–E23, VerifiedAnswerComposer, ALCOA groups, DeepDive batches) 267/267 after the test-wording fix; the AI-path, plan, help and case-map suites 342/346 then the four fixed (HelpRegistry manual regenerated; two journeys on the explicit second look; one StoreKit timing flake passed alone); SmartMap S10/S15/S18, Help, Purchase and budget suites 182/183 then the manual regenerated; the import-permission, post-import and queue suites 96/96 (2 opt-in performance tests skipped) and 5/5. `bash scripts/release-check.sh`: 0 FAIL. Architecture guards clean |
| Not done on this commit | hosted CI (after the push); interactive GUI walks (acceptance case, consent and plans, output routes); unsigned and signed digests; everything owner-only (App Store Server Notifications URL, the Highest Precision products in App Store Connect, LS33 the transcription key (closed by the owner's decision of 2026-12-07 — recordings transcribed on the Mac only, no key; texts changed after this candidate), publishing terms and privacy pages, counsel LN21, TestFlight, the distribution archive) |

## Previous candidate (2026-12-01, legal hygiene on top of: AI agent split + ALCOA++ + precision tiers + second AI check + fair11 fixes, schema v224) — agent-frozen, simulation and unit tested only (history)

Candidate line at the time: ea0cc7fa9480727422738525d1835360aee4ce4d

ea0cc7fa = 024fc302 (frozen earlier the same day) + legal hygiene (owner 2026-12-01): the History suggestion and the entity search hint named a real law firm and are now generic; test data with real people's addresses and real company names replaced by fictional ones. Journeys re-run on ea0cc7fa (`release/approvals/simulation-journeys.md`).

Frozen by the agent (Claude) so the gates can be checked against one commit. It is the code to build and upload only if the
owner accepts it. Commits after it that change only docs, evidence or approvals do not change the candidate (§5).

| Field | Value |
|---|---|
| Branch | `investigations-next`, PR #169 |
| Contents since 56b9e08c (283 commits) | the AI-agent split (AI-41..50: the AI does the thinking through the agent loop and the app's tools; rule answers retired, `RetiredPaths`), the unified path for every case size (memory-sized shard workers), the ALCOA++ programme (12 principles; key rotation and audit-chain keys), the Highest Precision plan (`PlanTier.precision`, products `*.precision.monthly/.annual`, relay tier `precision`), the background second AI check (v223 `answer_checks`), AI page reading (v224 `ai_page_readings`), the background activity list, accuracy fixes E1–E26 measured by the fair agent-reader runs (FAIR7–FAIR11, `docs/evidence/agent-eval-2026-11-23/`), and the CI time limit for the 40-minute jobs (8cd1ec24) |
| Local changes not in the candidate | Xcode user metadata (`xcschememanagement.plist`) and Xcode-extracted entries in `InfoPlist.xcstrings` (app and share extension) and `Localizable.xcstrings`. These are not product code |
| App version | `MARKETING_VERSION` 1.0, `CURRENT_PROJECT_VERSION` 1 |
| Schema | **v224** (`SchemaMigrations.latestVersion`; `MigrationMatrixTests` pin; `scripts/release-check-schema-pin.sh`) |
| Platforms / toolchain | macOS 15.6 or later; Xcode 27, Swift 6 language mode |
| Verification on this commit (agent, this Mac, Xcode MCP `RunSomeTests`, Debug test host, no network) | `PurchaseStoreKitTests` + `CaseReadBudgetTests` 26/26 with all six plan journeys (`release/approvals/simulation-journeys.md`); relay `npm test` 46/46. On 25ecd2f6 (same product code): AccuracyE23 and the 13 suites touching the changed functions 75/75 and 17/17; the fair11 agent-reader eval — blind 394/402 (98.0 %), 395 after the second check; same replies after E23–E26: 397 (98.8 %) / 398 (99.0 %) (`docs/evidence/agent-eval-2026-11-23/FAIR11.md`). Architecture guards clean. CI run 46659706071 on 8cd1ec24 (same product code): migration-matrix, sensitive-export, parser-fixtures, report-receipt-integrity, architecture-guards green; build-and-test and release-build were still running when this packet was written |
| Not done on this commit | hosted CI on 024fc302 itself (needs the push); a live fair evaluation of the model (gate `fair-eval`: the fair runs are agent-simulated, not a live model run); interactive GUI walks (acceptance case, consent and plans, output routes); unsigned and signed digests; everything owner-only (relay host, legal/privacy, publisher, TestFlight, StoreKit and the Highest Precision products in App Store Connect, distribution archive) |

## Previous candidate (2026-11-18, smart map + case methods + team folders, schema v198) — agent-frozen, simulation and unit tested only (history)

Candidate line at the time: 56b9e08cfc75d3c37b7c65a145733a2915a8e72a

Frozen by the agent (Claude) so the gates can be checked against one commit. It is the code to build and upload only if the
owner accepts it. Commits after it that change only docs, evidence or approvals do not change the candidate (§5).

| Field | Value |
|---|---|
| Branch | `investigations-next`, PR #169 (pushed 2026-11-18; the first CI run, on `38bdd759`, failed to compile on CI's Xcode 26, which `32f5bd75` fixes; the CI result on the fix is recorded in `release/approvals/ci.md`) |
| Contents since the 2026-11-08 record | smart-map M1–M9 and slices S1–S17 (v177 → v194), then the case-methods plan (`docs/CASE_METHODS_IMPLEMENTATION_TODO_2026-11-16.md`): Stage 0 defects D1–D4, method review (v195), document attribution and brief hand-over (v196), the continuable AI conflict look (v197), screens for the 26 rows that had no entry point, the release-sweep fixes in `accd8d67` (access checks on seven entry points, private log text, backup round-trip of v196), `32f5bd75` (six string expressions split so CI's Xcode 26 type checker finishes; CI run 44246334157 on `7b330af9` then passed), and team work over a shared folder (owner decision 2026-11-18; `2a86d55d` v198 engine, `59874d58` Case tools ▸ Team folder, Cases ▸ Contribute; docs/TEAM_SHARED_FOLDER_DESIGN.md), and `5fd9e79f` (one case of each type solved with AI off; fix: Quote book crashed the app on a name inside a longer name — docs/evidence/case-types-solve-2026-11-18.md), and `56b9e08c` (AI-first, owner decision 2026-11-18: one sentence says what the app does not do without AI — offline Ask, onboarding, Workbench plan, AI-off contradiction run, Help; App Store description leads with AI and is back under 4,000 characters) |
| Local changes not in the candidate | Xcode user metadata (`xcschememanagement.plist`) and Xcode-extracted entries in `InfoPlist.xcstrings` (app and share extension) and `Localizable.xcstrings`. These are not product code |
| App version | `MARKETING_VERSION` 1.0, `CURRENT_PROJECT_VERSION` 1 |
| Schema | **v198** (`SchemaMigrations.latestVersion`; `MigrationMatrixTests` pin; `scripts/release-check-schema-pin.sh`) |
| Platforms / toolchain | macOS 15.6 or later; Xcode 27.0 (27A266a), Swift 6 language mode |
| Verification on this commit (agent, this Mac, Xcode MCP `RunSomeTests`, Debug test host, no network) | release sweep: SmartMapS3/S6/S7/S8/S10/S12/S15/S17, acceptance journey, CaseMap projection/workspace/accessibility/result review, CaseEntryPointsTests, HelpRegistryTests: 153 tests, 150 passed, 2 skipped (CASE_MAP_PERF only), 1 failed under load (`parseRunsOffTheMainThread` timing, which passed when re-run alone). After the fixes: SmartMapS9/S11/S16, CaseRequestDelivery, CasePartialRows, IntakeContract, CaseInvestigationJourney, CapturePending: 54/54. `PurchaseStoreKitTests` + `CaseReadBudgetTests`: 25/26, all six plan journeys pass (`release/approvals/simulation-journeys.md`). Off-screen renders of the new case screens: `docs/evidence/case-screens-2026-11-18/`. Suites above ran on `accd8d67`. On `56b9e08c`: HelpRegistry, AIIncluded, CandidateReviewFixes, AIConflictConsolidation, CaseWholeReading, Purchase 62/62; PurchaseStoreKit 17/17 (all six journeys) + CaseTypesSolve 5 passed, 5 recorded gaps. On `5fd9e79f`: CaseTypesSolveTests 10 (5 passed, 5 recorded gaps as expected failures), AcceptanceCase + JobDeliverable passed; PurchaseStoreKit + CaseReadBudget + JobAcceptanceScenario (97 jobs) + AIConflictScaffolding + SmartMapS7Money 145/146 (billingRetryWithGrace, the StoreKit environment failure). On `59874d58`: CaseTeamFolderTests 6/6, HelpRegistry/SmartMapS12/CaseEntryPoints/CaseScreensRender teamFolder 38/38, and a sweep of 131 (PurchaseStoreKit + CaseReadBudget 26/26 with all six journeys, CaseTeamFolder, IntakeContract, journeys, EaseFixesB, PersonaJobsModel, SmartMapS9/S11/S16, MigrationMatrix) 131/131. Earlier: after `32f5bd75` the suites touching its six files (AIConflictScaffolding, CaseClaimCheck, CaseInvestigationJourney, CasePartialRows, CaseScreensRender, SmartMapS6Change/People, CaseEntryPoints, SmartMapS12, S17 truncation inventory): 75/75, and `PurchaseStoreKitTests` + `CaseReadBudgetTests` again 25/26 with all six journeys passing |
| Not done on this commit | hosted CI (needs a push); interactive GUI walks (acceptance case, consent and plans, output routes); unsigned and signed digests; everything owner-only (relay host, legal/privacy, publisher, TestFlight, StoreKit in App Store Connect, distribution archive) |

## Previous source state (2026-11-08, smart-map M0 slice S1): not a candidate (history)

This records the source an engineer must reproduce; it is NOT a release candidate. The 2026-11-06 section below is kept as
history: its schema line (v170) describes that tree, not this one.

| Field | Value |
|---|---|
| Branch | `investigations-next` (PR #169, open; `main` is the PR base) |
| Base commit | `dd44c70e19030959367acaa7a2f41ebba1f3bc5c` (smart-map M1 core; schema v176) |
| Local changes at packet time | **uncommitted** smart-map S1 work on top of `dd44c70e`: schema v177 (`case_frame_members`, `case_actors`, `case_reports.received_at/received_text`, `case_action_contracts.submitted_by/submitted_at`, endpoint indexes), `CaseRecordContracts.swift`, `CaseDataInventory.swift`, case erasure of the case's own tasks, the INV-104 acceptance fixture and its answer key, `SmartMapContractsTests`, `SupplierINV104AcceptanceTests`, docs. Plus, as before, Xcode user metadata (`xcschememanagement.plist`) and Xcode-extracted `InfoPlist.xcstrings` entries (app and share extension) — not product code |
| Candidate commit | none; this tree was never frozen (superseded by the 2026-11-18 candidate above) |
| App version | `MARKETING_VERSION` 1.0, `CURRENT_PROJECT_VERSION` 1 (project file) |
| Schema | **v177** (`SchemaMigrations.latestVersion`; `MigrationMatrixTests` pin; `scripts/release-check-schema-pin.sh`) |
| Platforms | macOS 15.6 or later (`MACOSX_DEPLOYMENT_TARGET` 15.6, all targets); architectures as set in the project (not re-checked for this record) |
| Toolchain used for this record | Xcode 27.0 (27A266a), Swift 6 language mode |
| Build | open `Kalsmritikosh.xcodeproj`, scheme `Kalsmritikosh`, Debug for tests / Release for digests; `bash scripts/release-check.sh` for the gates; no third-party package beyond those already in the project (SQLCipher) |
| Verification on this tree | targeted suites only (agent, this Mac): see the smart-map matrix `docs/SMART_MAP_COMPLETION_MATRIX.md` rows BASE / ARCH / DATA for the test names and counts. Hosted CI not run. No unsigned digests, no signed build |

Later code changes make this record stale; the next packet re-runs the relevant suites instead of inheriting these results.

## Owner gate decision (2026-11-04) and the fixes of the AGENT candidate reviews of 7d720fe1

**Owner decided to ship without live accuracy measurement; agent reviews kept as evidence, not as gates.** (The decision was
recorded as "ship with Opus 5". Owner decision 2026-11-06: the AI plans — AI Included and AI Pro, through the relay on the
owner's key — answer with **Claude Opus 5.5**; an own Anthropic key stays on **Claude Opus 5**. `SHIP_DECISIONS.md` §5.)
The gates `accuracy-adjudication`, `practitioner-review` and `user-evaluation` are removed from `ci/release-gates.json`;
`legal-privacy` stays a gate. The four reviews (`docs/agent-reviews/candidate-review-7d720fe1-*.md`) stay as evidence.

Fixed on the working tree after `d0d6638a` (uncommitted at the time of writing; the Candidate line below is updated by the
owner's session once committed): UB1/PB3 (one-step AI setup after a verified AI purchase, restore or a saved key; the six
causes of "no AI" named with their action), LB1/PB2 (case erasure removes the case's text from the outbound record and its
AI permission), LB2 (public site qualified: the app has no network; a case you allow goes to Anthropic, recordings to Google),
PB1 (an unverified reading is "could not be confirmed", never "the documents don't say"), AI Pro yearly 5,400 credits a month,
LS1–LS9 (permission sheet names Anthropic and the relay and shows the terms; permission tied to its destination and withdrawable
per case; privacy policy wording; `GLOBAL_CAP_USD` in one place, raised before release; review notes' setup steps).

## Previous candidate (2026-11-06, packages A and B, Opus 5.5 on the AI plans) — simulation-tested only (history; schema v170 at that time)

Candidate line at the time: never set (the 2026-11-06 fixes were committed and then superseded by later work).

Contains, on top of the 2026-11-04 candidate below (`c30d2191`): `9da8a81d` (candidate-review blockers: AI setup after a
purchase, public-site wording, erasure of a case's outbound text, unconfirmed readings), **package A** `8a1a23cc`
(contradictions reviewed in place, persistent case workspace, evidence requests followed through — schema **v170**),
**package B** `572b5893` (the AI plans on **Claude Opus 5.5** through the relay, own key stays Opus 5; coverage shown as read /
partly read / not read; report coverage and evidence-request sections; cost and recovery wording; LN1–LN3), and the
2026-11-06 fixes of the AGENT legal re-review and the GUI walk (LB3 workspace preference erased with everything and no longer
holding document text; LS11–LS16; review keys, overview counts and layout). Earlier candidate line, kept for the record:
`c30d21916fbc030ea5b16dc33045273d0587c96e` (2026-11-04).

| Field | Value |
|---|---|
| Branch / PR | `investigations-next`, PR #169 (open) |
| Code commits since the 2026-10-31 packet | … `67ba9bfb` (plans, AI credits, relay metering) · `7bb6323b` (whole-case reader, consent once per case, offline search results) · `b66cf7a9` (case analysis on the whole case, outbound log keeps the case text once, no second preview) · `70897448` (release package) · `c30d2191` (AI Pro limit from the plan, one size estimator, own-key limit on case reads, local credit pre-check, no public accuracy figures) |
| Working tree at packet time | clean apart from Xcode user metadata (`xcschememanagement.plist`) and Xcode-extracted `InfoPlist.xcstrings` entries — no product code uncommitted |
| Schema | v170 on that tree (now v177 — see the current source state above) — v169 on the 2026-11-04 tree |
| Testing mode | **Simulation only** (owner decision 2026-11-04: no paid live testing). StoreKit in-process (SKTestSession), fake relay mirroring `relay/src`, fake Anthropic API, no-network replay reader. The owner funds US$20 on the relay's Anthropic key for App Review only |
| Hosted CI | **not run** on `67ba9bfb` … `c30d2191` (Actions budget; last green head `4147e106`) |
| Unsigned Release digests | not built for this tree |
| Signed Distribution build | none — *owner* (`release/OWNER_LAUNCH_CHECKLIST.md` §8) |
| Relay | not deployed; `AIIncludedRelay.host` empty → gate `relay-host-configured` FAIL until the owner deploys (§5–§6 of the checklist) |
| Release package | `release/APP_STORE_LISTING.md`, `release/APP_PRIVACY_LABEL.md`, `release/IAP_SETUP.md`, `release/OWNER_LAUNCH_CHECKLIST.md`; policy and terms `docs/privacy.html`, `docs/terms.html` (terms 15 November 2026; notices version 1.13 — pay as you go) |

### Simulation evidence on this tree (agent run, 2026-11-04, this Mac — not hosted CI)

| Suite | Result | What it covers |
|---|---|---|
| `PlanJourneySimulationTests` (new) | pass (the AI Pro size-limit known issue fixed in `c30d2191`) | one end-to-end journey per plan: Workbench trial → own-key case read; AI Included purchase → consent once per case → metered whole-case read → allowance out → pack → refusal codes; AI Pro large case; offline search results. Details `release/approvals/simulation-journeys.md` |
| `CaseWholeReadingTests` | 14/14 | one call per question, cached prefix, verifier, too-large fallback, consent once per document set, privileged excluded, offline search, masking, replay simulation |
| `AICreditsTests` / `AIIncludedTests` / `PurchaseTests` | 8/8 · 7/7 · 11/11 | credit meter, relay request shapes, region switch, entitlement states |
| `PurchaseStoreKitTests` (own tests) + `CaseReadBudgetTests` | 25/25 on `c30d2191` | `billingRetryWithGraceKeepsAccessUntilGraceEnds` passed this run; it has failed intermittently on this Mac (StoreKit environment, also with the old .storekit) |
| Relay `npm test` | 19/19 | reservation, refunds, ceilings, daily limit, packs, global cap and the 90 % stop, retention, nothing stored |
| Guards / claims / schema pin / debug args | PASS | `bash scripts/release-check.sh` |

The commit messages of `67ba9bfb` and `7bb6323b` record wider agent runs (104/104; 250/252 with 2 explained; 188/189 — one
sandbox CSV-write test); those were not re-run for this packet.

### Accuracy — the bar was NOT measured live on this candidate (owner decision)

- Held-out bench ho22 (public DOJ releases, agent adjudication) on `e49783fd` — **before** the whole-case reader: rules 0.00 %,
  Opus 5 0.22 % wrong; ≤3 % met there. Not repeated on `7bb6323b`, whose answer path changed.
- Real solved cases (agent judge, `docs/agent-reviews/real-case-*.md`): AI off 14 % correct per question; Opus 5 everywhere
  (`14e0708b`, round 1 of five tuned cases) 44 % correct, 2.5 wrong-at-confidence per 100 questions; the six new cases are
  incomplete (bench key out of credit) — **not a result**, and **not** a pass of the ≤3 % wrong / ≥90 % bar. The whole-case
  reader (`7bb6323b`) has not been evaluated on real cases at all.

### Known limits carried by this candidate

1–4. **Fixed in the working tree (2026-11-04, uncommitted; not yet on a bound candidate commit)** — the four limits the plan
   journeys found: (1) the whole-case limit is derived from the verified plan (`CaseReadLimits.limit`, AIPricing
   `caseReadTokens`, mirrored from `PLANS` in relay/src/policy.ts: own key 300k setting, AI Included 300k, AI Pro 800k), capped
   so the worst-case reservation always fits the plan's case-read credits and the relay's size limit; (2) one size estimator
   (3 characters a token + 64, images 1,600) in policy.ts and AIPricing, checked by `ci/guards/relay-host-match.sh`, golden
   numbers in relay/test and `CaseReadBudgetTests`; (3) the own-key monthly dollar limit is checked against the worst case and
   tallied on whole-case reads too; (4) the credit meter refuses locally (credits-used / daily-limit / too-costly, the relay's
   words, Buy credits / Upgrade) when a fresh receipt shows the relay would; unknown or stale → sent, the relay decides.
   `PlanJourneySimulationTests` 5/5 with no known-issue marker; `CaseReadBudgetTests` 9/9; relay 19/19.
5. StoreKit `billingRetryWithGrace` test fails in this Mac's StoreKit environment; real grace behaviour unverified until Sandbox.
6. GUI not re-walked for the once-per-case permission sheet, the plan picker, the credit meter or offline search results (gate
   `ui-consent-and-plans`).
7. Hosted CI not run; relay not deployed; no Sandbox/TestFlight purchase matrix; no signed build.
8. Carried from earlier packets: first screen restores the last visited screen; UI export not exercised in a journey; archive Q&A
   copy-answer does not scrub protected identities (route 20).

### Status

`bash scripts/release-check.sh` → **BLOCKED** (see the output recorded with this packet).

## Historical candidates (superseded — digests and defects kept for the record)

### 1b. The 2026-10-31 candidate (after §2–§5 and §11 subscriptions)

Commits `60c7421e` · `a738c56b` · `7647249e` · `12aa3c71` · `933cedb3` · `0d1ef99a` · the §11 subscription commit; schema v168;
hosted CI not run; no digests. Superseded by the 2026-11-04 plans/credits and whole-case-reader commits.

### 1a. The superseding candidate (after the workflow review)

| Field | Value |
|---|---|
| Commits | `db5d75d5` (I3) · `0a741ac7` (I6, I7) · `585bb2a4` (I1) · `00590051` (I2) · `22f8d9d9` (I4, I5) · `9aa8f479` (I8) · `25091949` (I9) · `bcb9af60` (acceptance case) · `517e9ae5` (UI-journey fixes) · `4ca1e1a3` (run c records) · `d014d2e7` (amount pattern, ingest indicator) — last code change `d014d2e7`; records commits follow it |
| Schema | v167 (`SchemaMigrations.latestVersion`; `MigrationMatrixTests` pin) — v166 ACH unassessed cells + citations, v167 passage-level case evidence, allegation response/exception, report items |
| Unsigned Release digests | §2a below, built from the working tree at `d014d2e7` |
| Hosted CI | **all seven jobs green on `4147e106`** (run 41051769092, 2026-10-30: architecture-guards, migration-matrix, parser-fixtures, sensitive-export, report-receipt-integrity, release-build, build-and-test) |

### 2a. Build digests of the superseding candidate (unsigned Release, this Mac, tree at `d014d2e7`)

| Artifact | SHA-256 |
|---|---|
| `Kalsmritikosh.app/Contents/MacOS/Kalsmritikosh` | `002ecb1c43b183f1c193a6ea15d6ea01d6ade0fe52a9ea72bf203d905fa83531` |
| `…/Extensions/KalsmritikoshNetworkHelper.appex/Contents/MacOS/KalsmritikoshNetworkHelper` | `6de4964778762a62395e3533fb526ac05d9f04ad1ff4e6fa4c0117026db0b33d` (unchanged) |
| `…/PlugIns/KalsmritikoshClipper.appex/Contents/MacOS/KalsmritikoshClipper` | `cd5b1da0f30dcddd96176b034b0cd816de5fda305cff14d1d4a2d4ff58a72ab3` (unchanged) |
| `…/PlugIns/KalsmritikoshShare.appex/Contents/MacOS/KalsmritikoshShare` | `ac960b529c43f2c769f4beccfb7a9bb9142ce21ffca5b36db71663cc19a61b53` (unchanged) |

Same command as §6. The *owner* records the signed Distribution build's digests beside these.

### 1. The candidate (da42fb08, 2026-10-30 morning)

| Field | Value |
|---|---|
| Branch / PR | `investigations-next`, PR #169 |
| Commit (code) | `460ae308` — last code change (held-out chronology 13 fixes); records and evidence commits follow it |
| Commit (packet) | the commit that adds this file (see `git log -1 -- docs/RELEASE_CANDIDATE.md`) |
| Hosted CI | all seven jobs green on `da42fb08`, the packet commit (run 41002107045, 2026-10-30) |
| Unsigned Release build | built from this working tree with `xcodebuild -configuration Release CODE_SIGNING_ALLOWED=NO` into `build/dd-release`; digests in §2 |
| Signed Distribution build | *owner*: archive from the same commit in Xcode; record the archive's SHA-256 of `Kalsmritikosh.app/Contents/MacOS/Kalsmritikosh` and the notarisation ticket here |
| Schema | v165 (`SchemaMigrations.latestVersion`; `MigrationMatrixTests` pin) |
| Contracts | 168 jobs: 20 studio, 97 executor, 51 service, 0 preparation, 0 gap (`docs/JOB_CONTRACTS.md`) |

### 2. Build digests (unsigned Release, this Mac)

| Artifact | SHA-256 |
|---|---|
| `Kalsmritikosh.app/Contents/MacOS/Kalsmritikosh` | `ded3689c2742812e37e3f1794ba324dd4240314b344d1f2c70d6e9487e01b999` |
| `Kalsmritikosh.app/Contents/Extensions/KalsmritikoshNetworkHelper.appex/Contents/MacOS/KalsmritikoshNetworkHelper` (ExtensionKit extension) | `6de4964778762a62395e3533fb526ac05d9f04ad1ff4e6fa4c0117026db0b33d` |
| `Kalsmritikosh.app/Contents/PlugIns/KalsmritikoshClipper.appex/Contents/MacOS/KalsmritikoshClipper` | `cd5b1da0f30dcddd96176b034b0cd816de5fda305cff14d1d4a2d4ff58a72ab3` |
| `Kalsmritikosh.app/Contents/PlugIns/KalsmritikoshShare.appex/Contents/MacOS/KalsmritikoshShare` | `ac960b529c43f2c769f4beccfb7a9bb9142ce21ffca5b36db71663cc19a61b53` |

An unsigned digest identifies the compiled code, not the shipped artifact: signing and notarisation change
the bundle. The *owner* records the signed digests beside these.

## 3. Evidence index

| Gate | Evidence | State |
|---|---|---|
| Engineering CI | `.github/workflows/build-and-guard.yml` | green on `4147e106` (run 41051769092); **not yet run on the current candidate's commits** |
| Advertised functionality | `docs/JOB_CONTRACTS.md`, `docs/JOB_OUTCOME_MATRIX.md`, `JobAcceptanceScenarioTests` (97 scenarios), `JobDeliverableTests` | met to integration level |
| Accuracy | `docs/FINAL_BRIEF_EXECUTION.md` §E3; `~/CaseBench/ho{9..13}-chron/MEASUREMENT-rules.txt`, `score-rules*.txt`; adjudication packs `~/CaseBench/adjudication/ho{9..13}-rules-*` | **not met by the automatic scorer** (fresh sets 1.1 %–1.7 % wrong); *people*: adjudicate; one more fresh draw after the ho13 fixes |
| Signed-build checks | `docs/evidence/ui-journeys-2026-10-30/JOURNEYS.md`, `…-2026-10-30b/JOURNEYS.md` (development build) | journeys and the acceptance case done on the development build **before §2–§4**; *agent*: re-check on the current code; *owner*: the Distribution build, install/upgrade/restore, exports through the UI, StoreKit, accessibility |
| Legal / distribution | `docs/DISTRIBUTION_PACK.md`, `docs/LEGAL_REVIEW_PACK.md`, `docs/legal/SUPPLEMENTAL_TERMS_DRAFT.md`, `docs/legal/DECISION_MEMO.md` | prepared with recommended defaults; *counsel + owner* decide and record in `SHIP_DECISIONS.md` |
| Practitioner / pilot | `docs/PRACTITIONER_REVIEW_AGENT.md` | agent pass only; *people*: one practitioner per persona, pilot users |
| Records | `docs/FINAL_BRIEF_EXECUTION.md` §E6 (the one current table), `docs/RELEASE_READINESS.md`, `SHIP_DECISIONS.md`, `PRODUCTION_STATUS.md` | reconciled 2026-10-30 |
| Output routes | `docs/OUTPUT_ROUTES_INVENTORY.md`, `CaseOutputServiceTests` | 24 routes inventoried; case routes through one service; two recorded gaps |

## 4. Known open defects carried by the current candidate

- First screen restores the last visited screen, so a fresh launch may open on Cases (journey D-5; Home is one toolbar press away).
- Export through the UI not yet exercised in a journey on the current code (save panel); covered by `CaseOutputServiceTests`.
- Ask's copy-answer button (archive Q&A, outside cases) does not scrub protected source identities (`docs/OUTPUT_ROUTES_INVENTORY.md` route 20).
- Historical (fixed): launch window taller than the screen (D1, fitted); palette "Home" row (D2, rows keyed by entry id); Data Lab three fields on every row (I8).

## 5. Freeze rule

A change to product code after this packet is a new candidate: new commit, new digests, re-run of the
acceptance suites and a fresh held-out draw if the change touches the answer path.

## 6. How the digests were produced

```
xcodebuild -project Kalsmritikosh.xcodeproj -scheme Kalsmritikosh -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd-release CODE_SIGNING_ALLOWED=NO build
shasum -a 256 build/dd-release/Build/Products/Release/Kalsmritikosh.app/Contents/MacOS/Kalsmritikosh
```
