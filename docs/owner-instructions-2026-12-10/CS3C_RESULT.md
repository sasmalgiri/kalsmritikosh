# CS3c · The English that still showed in a translated interface — result

Owner instructions of 10 December 2026, Language and Country §1 ("cover … prompts, errors, notifications, keyboard help,
VoiceOver, help, sample cases, receipts and generated report templates; localize complete phrases, plural forms …; use
stable keys"). Branch `investigations-next`, from `e9163abd`. Catalogue layout as in `CS3A_RESULT.md`.

## 1. What moved into the catalogue

### Messages built in code (135 Swift files)
- **847 new `Localizable` keys, 57 new `Shell` keys, 2 new `CaseContext` keys.** Status lines, notices, errors, counts,
  confirmations, VoiceOver labels and tooltips that were assembled as English `String`s now go through
  `String(localized:…, bundle: L10n.bundle)` (or `Text("…")`) as complete phrases. Among them, the places named in the
  instruction:
  - Ask and Answers: the evidence summary, the copied answer's confidence line, the conflicts button (QualityStrip).
  - Timeline and Export Center: the export status lines.
  - Guide: the result count and the case-template lines.
  - Knowledge, Navigation map, the case map's workspace model and tools panel: every notice.
  - Auto-fill (`AppState+AutoFill`), ACH analysis, case search (counts line, zero-match statement, receipt lines) and
    the audit chain's status lines.
  - The rules pass: "%lld new lines your records prove, after Auto-fill." and its siblings are three complete keys. The
    reason is no longer glued on in English.
  - The context line: the legacy summary with a suggestion is one key (`context.legacy.summarySuggested`). The
    conflict error's "It is now: …" is one key (`context.error.conflict.now`). The context history line ("who, when —
    reason (where the suggestion came from)") is built from complete phrases.
  - The case map's card values and notes (CS6_RESULT): card families, origins, marks, hints, "not recorded",
    "more…" (`Shell` `map.card.*`, `map.origin.*`).
  - The case file:
    - `CaseSection` titles and subtitles were plain `String`s shown verbatim. They are now `LocalizedStringResource`,
      so all 44 sections are in the catalogue.
    - The at-a-glance metrics are labelled phrases, the verification-history line is built from complete phrases, and
      the header counts ("3 open questions", …) carry real plural forms.
  - The purchase strip, including in the sample case: the sentences and the button titles were plain `String`s shown
    verbatim ("Subscribe", "Update payment").
  - The case tools' error states: the "doing …" action of `CaseToolState.from(_:doing:)` (17 sites).
  - The case map legend's keyboard lines now read the keyboard topic's translated steps (`HelpText.caseMapKeyboard`).
- **Plural forms instead of "(s)".**
  - English keys with their own singular: 77 → 269.
  - Keys still spelled with "(s)" fall from 78 to 49. All 49 now have real plural forms, so "1 field needs a decision"
    is shown, never "1 field(s)".
  - English forms are in `l10n/translations/Localizable/en.json` and `Shell/en.json`.
  - Where two counts share a sentence, the counts are labelled instead ("not searched: 7"), so no plural is chosen in
    code.

### Help (part 2)
- **The `Help` table** (`Kalsmritikosh/Localization/Help.xcstrings`, 1,901 keys) holds every topic's title, summary,
  steps and notes; the Guide's section titles; the tutorials (title, instruction, expected result, path names); each
  control's tooltip and VoiceOver hint; and the case map's explanation of every line type, state and review state.
- **Stable keys:**
  - topics: `help.<topic id>.title | .summary | .step.<n> | .note.<n>`
  - other entries: `help.kind.*`, `help.tutorial.<step>.<field>`, `help.control.<control>`,
    `help.caseMap.link|state|review.<raw>`
  - (`Kalsmritikosh/UI/Help/HelpText.swift`)
- **The English is generated** from the registry: `HelpRegistryTests.helpSourceMatches` drift-checks
  `l10n/help-source.json`, and `l10n.py sources` writes it into the table.
  - `docs/USER_MANUAL.md`, `BEGINNER_GUIDE.md` and `HELP_COVERAGE_MATRIX.md` stay English, generated from the same
    English values (`generatedDocsMatch` green, unchanged).
  - In English the registry's own words are shown, never a catalogue copy.
- **Stale translations are never shown.** `l10n/translations/Help/_english.json` records the English each translation
  was made from. `merge` drops a translation whose English has changed since, and `check` fails while the table's
  English differs from the registry.
- **Translated into the ten languages.** The Guide, search (which still matches English words), the topic popovers, the
  tutorial overlay, the control tooltips and the map legend all show the interface language.
- **Quoted control names match the controls.** Every control a topic or tutorial step quotes appears in each language
  exactly as that control's own translated label, from `Localizable` or `Shell`. `HelpRegistryTests.helpInEveryLanguage`
  checks this for all 10 languages × 1,901 fields. `controlsExist` still checks the English.

### Translations
- **Two batches** were translated:
  - the new and re-pluralised interface keys: 1,013 keys per language (954 `Localizable`, 57 `Shell`, 2 `CaseContext`),
    plus 11 written by hand for the sample-case strip and the search counts;
  - the `Help` table: 1,901 keys per language.
- **Who translated:** Claude translator subagents, one per language and part, working from the glossary and the
  existing files.
- **State:** `needs_review`, machine drafts awaiting a native professional reviewer (owner task).
- **Checks:** `l10n.py validate` (placeholders, positions, plural forms, links) and the per-language control-label
  check, both 0 problems.

## 2. What deliberately stays English, and why
- **Content, not interface.** Answers, briefs and report text generated from the documents (Brain, the job
  deliverables). Document text, names, quotations and identifiers are kept as written.
- **Records.** What is stored as written: a context's recorded provenance, history reasons, actor names, studio audit
  lines, saved-search names. The words around them are translated, the record is not.
- **Diagnostics.** `KalsmritikoshLog` messages, developer diagnostics and benchmark lines (Settings ▸ diagnostics).
- **Exports.** The case report, claim table and case-map export stay English (`reportsKeepTheirLanguage`). CS5's issued
  documents use the chosen export language.
- **The generated manuals** under `docs/` (English, by instruction).
- **The sample case's documents** (`Resources/Fixtures/ProjectDelta`) are evidence and keep their language. Tutorial
  steps that quote the sample's own words (e.g. the question about Amendment 7) keep them in English, as the documents
  are. Two tutorial lines that quote an English job summary are marked `l10n-exempt`.

## 3. Sample cases, receipts and report templates (part 3)
- **Sample case.**
  - Now translated: the banner, the "Try a sample case" buttons, the purchase strip shown in the sample case (fixed in
    CS3c), the tutorials, the replay buttons and the Help.
  - Still English: the eight ProjectDelta documents (evidence, by design) and the job summaries the sample run produces
    ("Created case … with 8 source(s) in scope", from `PersonaJobService`; listed in §4).
- **Receipts.**
  - The Verify Receipt screen is translated.
  - A receipt's own text (`VerifiableReceipt.markdown`, the sealed JSON) is the issued record. It follows the export
    language where CS5 issues it (`CaseIssuance`), and is otherwise English. It is never re-rendered.
- **Report templates.**
  - CS5's issued documents (`CaseIssueSheet`) are rendered in the chosen export language.
  - The older export paths (case report, claim table, map export, studio packages, the integrity report) are English
    templates. They stay so until each moves onto the CS5 export language. This is a CS5 follow-up, not interface text.

## 4. Limits — what is left
- **English still assembled in code outside the core screens.** A source scan (rules of the new guard plus "(s)"
  endings, applied to the whole app) still finds **~1,040 sites**.
  - Most are in report and answer content or job deliverables, which are out of scope:
    `JobDeliverableExecutors`, `InvestigationContradictionGapService+AIConflicts`, `CaseIntegrityReport`, `Brain/*`.
  - About 300 are interface text in less-used screens and models: `SettingsView`, `StudioStorage`,
    `WorkProductHandoffView`, `DossierView`, `PersonaSliceEditors`, `CaseMoneyModel` notes, `AppState+Erasure`
    messages, `PersonaJobService` summaries, and the paywall's "Subscribe to …" reason fragments.
  - These were not converted in this pass. They show English in a translated interface.
- **The guard covers the core screens only.** `LocalizationConceptTests.noEnglishBuiltOutsideTheCatalogue` covers 39
  core files: plural endings chosen in code, status/notice/error/outcome/result lines from literals, `Text(verbatim:)`,
  glued `+` fragments, and "(s)" endings even inside `String(localized:)`.
  - Extending it file by file as those screens are converted is the way to finish.
  - It is a pattern check: a plain `String` shown through `Text(_:)` without one of these shapes (as `CaseSection` was)
    is not caught.
- **Same English word, two meanings.** The translators found control labels whose single English key serves two
  meanings, so one translation is wrong in one place:
  - "Release" (a legal hold, translated as a software version);
  - "Return" (recording a returned enquiry, translated as "go back");
  - "How an account changed" (a person's account, translated as a bank account);
  - "Dismiss" and "This automatic line is wrong…".
  - The Help quotes the labels exactly as the controls show them. Fixing them needs separate keys in code first.
- **Smaller wording points.** "seal" is both मुहर and सील in Hindi, and "findings" has two Italian terms. These are
  for the native reviewer.
- **Native review.** Every translation is a machine draft until it is reviewed (owner task, unchanged).

## 5. Coverage (from `docs/localization/COVERAGE.md`, regenerated)
- **Core surfaces:** 2,720 / 2,720 in each of the ten languages (100 %).
- **Every key of every catalogue:** 13,283 / 13,283 translatable keys in each language (100 %).
  - Localizable 5,250 keys, Shell 962, CaseContext 803, WorkCenterJobs 4,441, Help 1,901, plus the Info.plist and App
    Shortcuts tables.
  - 83 keys are valid fallbacks (no words, or do-not-translate).
- **Checks:** `l10n.py check` reports 0 problems. `bash ci/guards/localization-catalogues.sh` is clean, and
  `bash ci/guards/run-all.sh` reports all guards clean.
- **Model-name grep:** 25 hits, the pre-existing 25.

## 6. Tests (Xcode, `KalsmritikoshTests`)
- **Localization:**
  - `LocalizationConceptTests` 6/6, with the guard extended;
  - `LocalizationCatalogueTests` 4/4, `InterfaceLanguageTests` 3/3, `LocaleIndependentResolutionTests` 3/3;
  - `HelpRegistryTests` 15/15, including the new `helpSourceMatches` and `helpInEveryLanguage`.
- **The suites named in the task:** 100/100.
  - `LovableProgramTests` 31, `PersonaWalkCaseTests` 11, `PersonaWalkEverydayTests` 14, `GUIWalkFixes20261209Tests` 9,
    `GUIWalkFixes20261210Tests` 5;
  - `CaseWorkspaceChromeTests` 4, `NavigationMergeTests` 13, `CaseMapStoryRenderTests` 5, `AuditChainTests` 8.
- **Suites touching the changed files (134 suites, about 880 tests):** all pass, with these exceptions.
  - Four tests asserted the old English and were updated to the new phrases:
    - `CaseAssistantRunReportTests` ("2 proposals");
    - `CaseMapAccessibilityTests` (the collapsed-group VoiceOver key);
    - `CaseMapClusterTests` (the limit "1,500" is now formatted for the language);
    - `CaseSearchTests` ("not searched: 7").
  - `SmartMapS4SearchTests` was updated too: "1 distinct text · 1 repeated copy", now with plural forms.
  - The tests that timed out under load in the big batches (`AcceptanceLedgerBootTests`,
    `DiagnosticEndToEndTests.dataHealthReportIsComplete`, `BaseCaseJourneyTests`) and those that a host restart left
    unrun all pass when re-run.
  - `BaseCaseJourneyTests` keeps its existing known issue (text recognition does not answer on this machine).
- **Not resolved:** `PurchaseStoreKitTests.billingRetryWithGraceKeepsAccessUntilGraceEnds` failed twice. The StoreKit
  test session reached `.subscribed`, not `.grace`, within its time budget. CS3c changed only message strings in
  `Purchase.swift`, not entitlement logic. Whether it also fails on the base commit was not checked.
- **Not done here:** the on-screen walk in each language and the signed-build steps (owner / CS6 list).

## CS3d · Homonyms and the less-used screens (2026-12-12)

What §4 above left open, done on `investigations-next` after `2b0def22`.

### 1. One English word, two meanings: one key per meaning
Each meaning now has its own stable catalogue key at its call site, with a translator comment saying which meaning
it is. The English is unchanged; the ten languages are translated per meaning.

| English | Meaning | Key | Where |
|---|---|---|---|
| Dismiss | reject or set aside a finding, contradiction, gap or proposal | `action.dismiss.finding` | contradictions, the map's inspector and proposals, Insights, What is missing |
| Dismiss | close a message, notice or error | `action.dismiss.notice` | the map's error line, Online, AI setup, ACH notices, sync conflicts |
| Release | lift a legal hold | `hold.release` (+ `hold.releasedOn`, `hold.line.released`) | Legal holds, the case file's holds (was translated as a software version) |
| Return | send the root-cause report back to its author | `rca.approval.return` | Reasoning studio (was "go back") |
| Return | record what came back from an enquiry | `procedure.ew.return` (CaseContext, unchanged) | Help now quotes this label, not the "go back" one |
| How an account changed | a person's account of events | `statementDrift.title` | the tool's title and its Tools menu entry (was "bank account") |
| This automatic line is wrong… | a connector line drawn on the map | `map.line.dismiss` (Shell) | the map's inspector (was "a line of text" in de, ja, ko, zh-Hans) |

- `ActionWords` (`UI/ShellWords.swift`) holds the two "Dismiss" meanings plus "Confirm" and "Defer". Those two were
  passed as plain `String`s to the decision buttons, so they showed English; they are now localized too.
- The Help translations quote each control exactly as its own meaning's label: 93 quoted labels in 10 languages were
  corrected. `HelpRegistryTests.helpInEveryLanguage` now resolves a homonym control through the key of the meaning
  Help quotes (`homonymControls`).
- The unused English keys ("Dismiss", "Release", "Return", …) stay in the catalogue with their old translations,
  because nothing reads them now.

### 2. The less-used screens through the catalogue
- **930 new `Localizable` keys** as complete phrases, 145 of them with English singular and plural forms. There is
  1 new `Shell` key.
- **Files converted (73).** The guard list `LocalizationConceptTests.lessUsedScreenFiles` has the full list. They
  include:
  - the screens named in §4: `SettingsView` (backup, Check Backup, recovery key), `StudioStorage`,
    `WorkProductHandoffView`, `DossierView`, `PersonaSliceEditors`, the `CaseMoneyModel` notes, warnings and import
    results, `AppState+Erasure` messages, `AICredits`;
  - the `PersonaJobService` summaries: "Created case … with 8 sources in scope". The Help tutorial that quotes it
    was updated in English and in es, fr, de and pt-BR;
  - the jobs and studio screens;
  - the case-map side panels: brief, changes, closing, people, unified tools, export routes;
  - Sources, Audit, Capture, Data Lab, Work Center, Workflow templates, Reference shelf, Forensic, Privilege log and
    Custom protocol studios;
  - contradictions: the rules-run report is now complete sentences.
- **The paywall.**
  - `PaywallWords` gives each paid action (48 of them) its own complete title ("Subscribe to add documents") and
    refusal sentence ("A subscription is needed to add documents."). `what` stays the action's identifier, so the
    tests and the refusal record are unchanged.
  - The paywall's title, lead, footer and VoiceOver plan label, and the purchase outcome messages ("could not
    confirm", "Waiting for approval", "Restored: …", "Credit packs are not sold here."), are localized.
- **The guard is extended.** `noEnglishBuiltOutsideTheCatalogue` now covers the 39 core files plus these 73. The
  same test checks that the two "Dismiss" meanings differ in German, that "Release" is no longer "Version", that
  the account title is no longer a bank account, and that the paywall title is translated.
- **Lines deliberately left in English** carry `// l10n-exempt: why`. These are records written to the ledger
  (audit details, draft history, approval rationale), markdown report content, and developer diagnostics in Settings.
- **English wording changed only where "(s)" became real plurals, or where a sentence with two counts now labels
  them.** Examples: "Resolved since last check: conflicts: N, gaps: M"; "In scope — contradictions: N, gaps: M"; the
  rules-run text is now separate sentences. Tests that checked the old wording were updated:
  - `AIConflictReviewFixesTests`, `CasePartialRowsTests`, `CaseErasureTests`, `DeepDiveBatch3Tests`;
  - `HistoryOutlineBuilderTests` (the count is now formatted for the language: "1,200 events");
  - `StudioRecordRepositoryTests`, `EaseFixesATests`, `SEC07ErasureReachTests`.
  - `docs/JOB_OUTCOME_MATRIX.md` was regenerated: its job summaries now say "6 rows", not "6 row(s)".

### 3. Translations
- **893 keys in a first batch, 27 in a second**, translated by one Claude subagent per language.
- They follow the glossary and the existing translations. Quoted control names match those controls' translated
  labels.
- They are `needs_review`. I wrote the homonym keys myself.
- "Where track was lost" now uses the wording the Help translations had already chosen for that tab.
- **Terms the translators flagged for the native reviewer:**
  - "Ask to Buy" in each language;
  - Debit and Credit on statement rows;
  - "hop" in money tracing;
  - "Cast of characters";
  - "slice" (ko, hi);
  - "briefing" (es, zh-Hans);
  - "studio" (fr);
  - "attestation" (hi);
  - the French "l'AI" versus "IA".

### 4. Still English, and why
- **Report and answer content, records, diagnostics and the generated manuals,** as in §2 above.
- **The subscription terms.** `PlanOffer.disclosure` and `aiTerms`, the plan status sentence (`statusText`), and the
  plan-card price lines are App Store purchase terms. Translating them needs the owner's or a reviewer's sign-off,
  because they are legal text.
- **Module titles and details** (`ProductModule`, shown in Settings ▸ Modules and as most Tools-menu titles) are an
  English data table. Only "How an account changed" was moved, because it is a homonym.
- **String-typed helpers** (`header(…)`, `field(…)`, `stat(…)`, most `GuidanceTip` arguments, studio names and
  blurbs) still take plain English `String`s. A follow-up changes the helpers to take localized text.
- **The rest of the app outside these screens.** The scan now finds 823 sites (down from ~1,040). Of the 823, only 8
  are under `UI/`, and those are Help registry and manual content, which are English by design. The others are
  report and answer content, job deliverables, `Brain/*`, parsers and services.
- **Old keys whose English is still "Release", "Return" or "Dismiss"** keep their old translations; no code reads
  them.

### 5. Coverage and checks
- **Coverage** (`docs/localization/COVERAGE.md`, regenerated):
  - every key of every catalogue: 14,206 / 14,206 translatable keys in each of the ten languages (100 %);
  - core surfaces: 2,716 / 2,716.
- **Checks:**
  - `l10n.py check`: 0 problems.
  - `bash ci/guards/localization-catalogues.sh` is clean, and `bash ci/guards/run-all.sh` ends "All architecture guards
    clean".
  - Model-name grep: 25 hits, the pre-existing 25.

### 6. Tests (Xcode, `KalsmritikoshTests`)
- **The suites named in the task: 131 / 131.**
  - Localization: `LocalizationConceptTests` 6, `LocalizationCatalogueTests` 4, `InterfaceLanguageTests` 3,
    `LocaleIndependentResolutionTests` 3, `HelpRegistryTests` 15.
  - `LovableProgramTests` 31, `SmartMapAcceptanceJourneyTests` 2, `PersonaWalkCaseTests` 11,
    `PersonaWalkEverydayTests` 14, `GUIWalkFixes20261209Tests` 9, `GUIWalkFixes20261210Tests` 5.
  - `PurchaseTests` and `PurchaseStoreKitTests`: all passed. This includes
    `billingRetryWithGraceKeepsAccessUntilGraceEnds`, which failed in CS3c.
- **Suites using a type from a changed file, plus every suite asserting changed text** (about 190 suites, about
  1,170 tests): all pass, with these notes.
  - Four timed out or were left unrun when a 5-minute limit stopped the test host, and each passed when run on its
    own:
    - `CompanionViewerRoundTripTests.viewerVerifies…`;
    - `DiagnosticEndToEndTests.dataHealthReportIsComplete`;
    - the `JobDeliverableTests` and `JobAcceptanceScenarioTests` cases.
  - `PersonaJobCoverageMeasuredTests.measured` fails with "You don't have permission to save the file
    PERSONA_JOB_COVERAGE_MEASURED.csv" in the repository root. That is the test host's sandbox, not a CS3d change.
    It was not checked on the base commit.
  - `PlanJourneySimulationTests` is not built into the test target in this configuration, so it was not run.
  - Skipped tests are the perf-only measurements (`CASE_MAP_PERF`, `SPEED_BENCH`).
- **Not done:** the on-screen walk in each language and native review (owner / CS6 list, unchanged).
