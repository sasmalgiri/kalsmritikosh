# CS3 part A · Language machinery and the core screens — result

Owner instructions of 10 December 2026: Language and Country §1, §2 and §5.5; Deep Engineering §3, §8.4 and §9 row 3.
Branch `investigations-next`, starting from `0787f979` (CS2). Part B (the bulk translation of every remaining string)
follows separately, on the catalogue layout described below.

## What changed

### 1. The new scope is recorded
- **SHIP_DECISIONS.md.** §0 now says 11 selectable interface variants:
  - English (en), German (de), Spanish (es), French (fr), Hindi (hi), Italian (it), Japanese (ja), Korean (ko), Brazilian Portuguese (pt-BR), Simplified Chinese (zh-Hans) and Traditional Chinese (zh-Hant).
  - Interface languages and validated country workflows are published as **separate** coverage lists.
  - Machine translations are drafts (`needs_review`) until a native professional reviewer signs them off. That is an owner task.
  - A dated change-control entry (2026-12-10) supersedes 2026-10-23 (2) "English only".
- **Other release documents.**
  - `PRODUCTION_STATUS.md` marks "English only" as superseded.
  - In `CLAIMS_APP.md`, the `asc.english-only` row now says the listing sentence stays until reviewed languages ship.
- **The Xcode project.** `knownRegions` lists en, Base and the ten other variants. The project builds; the app, Share, network helper and Viewer catalogues compile `<lang>.lproj` for all eleven.

### 2. The language chooser
`Kalsmritikosh/Localization/InterfaceLanguage.swift` and `Kalsmritikosh/UI/LanguageChooser.swift`.

- **Where.** On the first setup screen it comes before anything else, so it is usable before choosing a profession. In Settings it is at the top of Your work.
- **What it offers.** Native names, never translated (English, Deutsch, Español, Français, हिन्दी, Italiano, 日本語, 한국어, Português (Brasil), 简体中文, 繁體中文). "Same as this Mac" comes first and names the language it resolves to.
- **How it is stored.** At user level: `AppleLanguages` in the app's own domain, which is the standard mechanism, plus the record `kalsmritikosh.interface.language`.
- **Independent of country and profession.** Choosing a language writes neither the working country nor the profession (tested).
- **When it applies.** After a relaunch. The chooser says so and offers "Relaunch now"; every change is already saved.
- **Export language.** `InterfaceLanguage.exportLanguage` and `setExportLanguage` are the CS5 hook. They only store the preference; nothing reads it yet.
- **Renders and tests.** `L10n.withLanguage(_:)` makes a task-local lookup in any language. It never touches a preference, and parallel tests do not see each other's language.

### 3. Stable concepts instead of English grammar
- **ShellWords** (`UI/ShellWords.swift`) and the new `Localization/CaseNoun.swift`. What a profession calls a case is a concept: `case`, `matter`, `story`, `project`, `claim`, `engagement`, `researchCase` or `ownFile`. Every phrase is its own complete key `noun.<concept>.<phrase>` in the new `Shell` table:
  - column, sidebar plural, New…, **Open …**, **Resume …**, Start …, the noun with its article, "this …";
  - the case's search, ask and auto-fill buttons, the map's search and tools menus, Draw the story;
  - **command aliases** for ⌘K and the **spoken VoiceOver row label** ("Matter: Harbour v Wells"), now on the Cases list;
  - the count, with **catalogue plural variations**;
  - the Professional Jobs heading, "at a glance", the Stage subtitle, the Ask placeholder, the Your work summary;
  - Home's tooltips, Everything else's lead, the New case sheet's lines and the map's found-name button, tooltip and status.
- **Removed from ShellWords.** Every `caseWord == "…"` test, the `a`/`an` article logic, the `+ "s"` plural and the `dropFirst("Resume ")` and `dropFirst("Start ")` derivations. A source-scan test keeps them out.
- **Persona text** (`App/WorkProfile.swift`).
  - Profession titles, everyday lines and report names are keyed `persona.<id>.*`.
  - `PersonaLanguage` is keyed `issue.<concept>.*` and includes complete "an allegation" / "Allegations" phrases instead of a derived article and capital. Two `PersonaLanguage` values are equal when they speak for the same concept, whatever the language.
- **PersonaEveryday.** Ask prompt, Settings lead, Jobs lead and "one case" are complete phrases per concept. Help personalisation reads the English phrases, because the Help registry text is English until part B.
- **Literal values.** Identifiers, names, case numbers and source quotations pass through unchanged (tested in every language): `spoken(title)`, `addFoundName(name:)`, `askPrompt(example:)`, the context line's `IN-DL` and `High Court of Delhi`.
- **Glossary.**
  - `docs/localization/glossary.json` (machine-readable) and `docs/localization/GLOSSARY.md` (generated).
  - 46 concept IDs, each with its catalogue keys, and the job IDs for the persona concepts. Every concept has a term and accepted synonyms in each of the ten languages.
  - Acronyms kept in the original everywhere: SIU, CNR, FRCP, PDF, Bates, SOP, FOIA, GRADE, PRISMA…
  - Also never translated: names, identifiers, quotations, issued reports, shortcuts and links.

### 4. Core surfaces through the catalogue
- **Sidebar, toolbar and palette.**
  - Screen names (`dest.*`), their purposes (`dest.blurb.*`), the screens' everyday names, group names and captions.
  - Area, Evidence, Outputs and Search tab names, and merged-screen names and parts.
  - Case tabs and stage names on screen.
  - Every ⌘K palette entry's title and subtitle.
- **Case map.**
  - Kinds, link types, states, certainty and review words (`CaseMapProjection`).
  - View strip (`CaseMapViewFilter`), story layouts, lanes and empty slots (`CaseMapStoryLayout`).
  - Card kind words (`CaseMapStyle`), presentation picker, tool names and brief panel words.
  - Footer count line, hover-card line names, inspector section titles, and the "changed while read" state.
- **Professional context.** The `CaseContext` table now exists, with 56 keys: every assignment type, country words, jurisdiction kinds and errors. Country names come from Foundation in the interface language.
- **Work Center.** The `WorkCenterJobs` table now exists with all 4,441 English keys (CS1's 4,417 plus 24 screen and document-type keys). Its translation is part B.
- **⌘K matching.** The palette matches the translated name, the English name and the translated plus English aliases. For example, typing "settings" still finds Einstellungen, and "SIU" works in every language.
- **Literal UI text** on the core screens was already extracted by Xcode into `Localizable`. The core subset was translated; see §5.
- **Exports stay English.** Reports, the claim table and case-map exports are written in English until CS5 freezes an export language:
  - `PersonaLanguage.for(_, bundle: L10n.englishBundle)` and `reportName(L10n.englishBundle)`;
  - `CaseMapExport.freeze` under `L10n.withLanguage(.en)`, and the frozen link-type comparison too.

  A German interface therefore never produces a half-German report.
- **OCR and speech.** Their language lists read the Mac's own languages (`InterfaceLanguage.systemLanguages`, from the global domain). Before this, `Locale.preferredLanguages` would have followed the app's new `AppleLanguages`, so choosing French menus would have changed which scripts a scan is read in.

### 5. Translations (machine drafts, `needs_review`)
- **Who translated.** Ten translator subagents, one per language, working from the glossary they wrote first. They were checked by `l10n.py validate` (placeholders, plurals, links). I wrote the last 18 map strings myself.
- **Core scope**, in every language:
  - the language chooser and onboarding;
  - the shell: sidebar, toolbar, Home, palette, Everything else;
  - the Cases list, the case header, context line and New case sheet;
  - the case map: toolbar, view strip, footer, hover-card line names, story layouts, lanes, kinds, states, the inspector and its blocks, the map commands;
  - the persona, assignment and country labels from CS2;
  - common buttons;
  - permission-purpose strings and target names in every InfoPlist catalogue (app, Share, Viewer; the network helper has no user-visible string);
  - the App Shortcuts phrases.
- **Placeholders and plurals.** Placeholders are positional where word order changes. Plural forms follow each language (one/other; other only for ja, ko, zh).

### 6. CI checks
- **Script.** `scripts/l10n/l10n.py check` and the guard `ci/guards/localization-catalogues.sh`, which is in `run-all.sh`. For every catalogue and each of the 11 locales it checks:
  - missing keys and broken substitutions (placeholder count, position and type);
  - plural forms where the source has them;
  - help links (`kalsmritikosh://help/<id>` must name a topic, and URLs must survive);
  - generated template coverage (every key the generators emit is in its table).
- **What fails.** Broken substitutions and missing core-surface keys fail the check, and so does a stale `COVERAGE.md`. The remaining coverage per language is only reported, in `docs/localization/COVERAGE.md` (generated).
- **Fallbacks vs. missing.** Valid source-language fallbacks are told apart from missing translations. They are the `l10n/do-not-translate.json` keys (bundle and product names, marked `shouldTranslate: false`) and keys with no words (`%@ · %@`, `—`).
- **Tests.** The same rules run as Swift tests in `LocalizationCatalogueTests`.

### 7. Resolution is language-independent
`LocaleIndependentResolutionTests` runs with each of the 11 locales active (task-local bundle override):
- every Work Center job and every revision resolves to CS1's signature: operation IDs, fields, types, choice IDs, gates, destinations, completion;
- every choice gate opens on its stored ID and never on the displayed word;
- an Indian court-linked matter (IN, IN-DL, High Court of Delhi) and an England-and-Wales compliance case resolve to the same stored context. Only the summary's words change; the test requires at least 10 different summaries across the 11 languages. The assignment catalogue, its defaults and `forNewWork` are identical in every language.

### 8. Layout under long German, Devanagari and CJK
`LocalizationLayoutRenderTests` draws 30 pictures: en, de, hi, zh-Hans, zh-Hant × default, larger and narrow × the case window and the map with its inspector. They are kept with an honest README in `docs/evidence/localization-2026-12-10/`.
- **What I fixed.** A German toolbar label was cut mid-word ("Geschichte des Mandat…"). The folded header buttons now keep whole words or fall back to icons (`ViewThatFits`), and the case title shows the full text on hover. About 430 map and inspector strings that the first renders showed in English were routed through the catalogue.
- **What I saw remaining.** The footer count line is cut at 900 points in every language (CS6). Some record-built card lines are still English (part B).

### 9. Separate support declarations
`docs/localization/LANGUAGE_SUPPORT.md` declares each capability on its own:
- **Interface:** 11 variants, drafts.
- **Exports:** English for now.
- **OCR and speech:** the Mac's languages, independent of the interface, accuracy not measured.
- **Search:** FTS `porter unicode61` stems English only. CJK without spaces is not reliably found by a word inside a run. Meaning search is English only.
- **AI:** prompts and checks are measured in English only.
- **Content translation:** none.
- **Country workflows:** a separate list (CS4); all general today.

### 10. Help
- **New topic.** `task-interface-language` covers how to choose the language, what it does not change (country, procedure, evidence, issued documents, names and quotations), the relaunch, the palette in both languages, the draft status, what is still English, English exports, and the separate reading languages.
- **Generated docs.** `docs/USER_MANUAL.md` and `docs/HELP_COVERAGE_MATRIX.md` were regenerated with `scripts/help-docs-from-console.py` from the test console.

## Catalogue layout chosen for part B (no merge conflicts per language)

```
Kalsmritikosh/Localizable.xcstrings            literal UI text (Xcode extraction)
Kalsmritikosh/Localization/Shell.xcstrings     concept phrases, screen names, map words (Xcode extraction, explicit keys)
Kalsmritikosh/Localization/CaseContext.xcstrings     generated from CaseProfessionalContext.swift  (l10n.py sources)
Kalsmritikosh/Localization/WorkCenterJobs.xcstrings  generated from WCJobDefinitionsData.swift      (l10n.py sources)
*/InfoPlist.xcstrings, AppShortcuts.xcstrings  per target
l10n/translations/<Catalogue>/<lang>.json      THE SOURCE OF TRUTH for translations — one flat file per catalogue per language
l10n/glossary/<lang>.json                      per-language terms  →  docs/localization/glossary.json + GLOSSARY.md (l10n.py glossary)
l10n/core-surfaces.json                        the keys that must be translated (l10n.py core-keys)
l10n/do-not-translate.json                     valid source-language fallbacks
```

- **How catalogues are produced.** The `.xcstrings` files are build artefacts. `l10n.py merge` writes every translation file into its catalogue deterministically, in Xcode's own byte layout. I verified that the serializer re-emits the existing catalogues byte for byte.
- **Adding a language or a batch.** Part B adds `l10n/translations/WorkCenterJobs/<lang>.json`, more keys in `Localizable/<lang>.json`, and so on. Two languages are two files, so they never conflict.
- **If two branches both changed a catalogue.** Take either side and re-run `merge`. The catalogue is regenerated, never hand-merged.
- **Exporting work.** `l10n.py export <lang> [--all]` writes the untranslated rows (English, comment, plural forms needed) for a translator. `l10n.py validate <lang>` checks one language's files without writing anything, so it is safe to run in parallel.

## Coverage after part A (from `docs/localization/COVERAGE.md`)

| Language | Core surfaces | Every key in every catalogue |
|---|---:|---:|
| de, es, fr, hi, it, ja, ko, pt-BR, zh-Hans, zh-Hant (each) | 1,832 / 1,832 = 100 % | 1,832 / 9,727 = 18.8 % |

- **Per catalogue, each language:**
  - Shell: 905/905 = 100 %.
  - CaseContext: 56/56 = 100 %.
  - InfoPlist (app, Share, Viewer) and AppShortcuts: 100 %.
  - Localizable: 20.0 % (the 888 core keys of 4,398).
  - WorkCenterJobs: 0 % (part B).
- **Fallbacks.** 89 keys are valid fallbacks: 82 in Localizable with no words, plus 7 bundle and product names.
- **Generated template coverage.** CaseContext 56/56; WorkCenterJobs 4,441/4,441.

## Decisions where the code and the brief disagreed

- **Live re-render vs. relaunch.** The owner wants "changing language re-renders the current work". On macOS the app's language is read at launch: AppKit menus, alerts, the Open panel and every string a model builds stay in the old language. A live SwiftUI-only switch would mix two languages on one screen. So the language applies after a relaunch. "Relaunch now" is offered, every change is already saved, and the case reopens where it was. Recorded in SHIP_DECISIONS and Help.
- **Exports in English.** CS5 owns the export language, so reports and map exports are frozen in English rather than following the interface. Otherwise a German interface would produce a half-German report out of English templates.
- **Model labels for exports.** `CaseStage.label`, severities and similar model words stay English because reports use them. Screens use the localized `ShellWords.stageLabel` and others.
- **Profession card words on the map** (CaseMapPersonaLabels) are English-only data. In another language the card shows the translated kind word instead (part B adds per-profession keys).
- **OCR and speech languages** now come from the Mac's global language list instead of `Locale.preferredLanguages`, so the interface language cannot change reading behaviour. This goes slightly beyond "the core screens" but follows the owner's "declared separately".
- **Dynamic Type.** On macOS the `dynamicTypeSize` environment did not change SwiftUI text in the renders. I kept the "larger" pictures as evidence of that, and added a narrower window as the real pressure test.
- **The Viewer catalogue** carried a stale display name ("Kalsmritikosh Viewer"). I updated it to the build setting's "Investigations Made Easy" and added its camera purpose string. This is what Xcode's extraction yields from the target's build settings.

## Tests (Swift Testing, main checkout, Xcode's test host)

**New suites.** All passed:
- LocalizationCatalogueTests: 4
- InterfaceLanguageTests: 3
- LocalizationConceptTests: 4
- LocaleIndependentResolutionTests: 3
- LocalizationLayoutRenderTests: 1 (30 pictures)

**Required suites.** All passed in the final runs:

| Suite | Passed |
|---|---:|
| LovableProgramTests | 31 |
| HelpRegistryTests | 13 |
| WCJobDefinitionTests | 175 |
| CaseContextTests | 20 |
| WorkProfileTests | 7 |
| PersonaWalkCaseTests | 11 |
| PersonaWalkEverydayTests | 14 |
| GUIWalkFixes20261209Tests | 9 |
| GUIWalkFixes20261210Tests | 5 |
| NavigationMergeTests | 13 |
| CaseMapStoryRenderTests | 5 |
| SmartMapS9Tests | 13 |

**Every suite touching the changed types.** About 120 suites, 947 tests passed, 1 failed, 3 skipped. They include:
- the case map suites (CaseMap*: Projection 12, StoryLayout 13, Accessibility 9, Recovery 9, Workspace 5, VersionHistory 6, Frames 7, Style 4…);
- the smart map suites (SmartMapS3–S18: S10 16, S11 18, S12 19, S15 11, S16 11…);
- PaletteCatalogTests 13, SimpleModeSidebarTests 4;
- the Scope suites, CaseFileTests 16, CasePartialRowsTests 15, CustodyManifestTests 18;
- PersonaWalkShellTests 14, PersonaWalkEvidenceTests 6, EaseFixesBTests 10, AutoFillTests 5;
- WCCompatibilityFixtureTests 3, WCRunBindingTests 4;
- SpeechTranscriberMessageTests 2, OCROrientationTests 2.

**The failure** is `SmartMapS17Tests.truncationPointsAreInventoried`. It is pre-existing and not caused by CS3: it names `LIMIT 20000` in `CaseWorkflowLibrary.swift` and `LIMIT 5000` in `CaseWorkflowService.swift`. Both files come from commit 2e3025d2 ("Case workflow 1"), and CS3 does not touch them.

**Fixed along the way:**
- `HelpRegistryTests.generatedDocsMatch`: docs regenerated.
- `LovableProgramTests.l8PlainWordsEverywhere`: a comment carried the tool id "enrichment"; it was reworded and waived.
- Two long journeys hit their time limit under parallel load (`BaseCaseJourneyTests` and `ScopeCoreTests`); both passed when rerun on their own, as did every test the time-out had left unrun.

**Other checks:**
- `bash ci/guards/run-all.sh` ends "All architecture guards clean", including the new localization guard.
- The model-name grep over Experts/Brain/Knowledge/Retrieval/Ingestion still finds the 25 pre-existing hits and no new ones.
- `TestScratchSweep` ran last.

## Honest limits

- **Machine drafts.** Every non-English string is a machine draft (`needs_review`). No native professional has reviewed any of them; that is an owner task. The translators' own notes on uncertain terms (for example "privilege", "red flag", "engagement", "Story" vs "History") are in the glossary.
- **Part A covers the core screens only.**
  - Still English in other languages: the rest of `Localizable` (≈3,500 keys), all Work Center job text, Help and the manual, Search/Ask/Settings beyond their titles, the Evidence and Outputs screens, studios, and the profession examples and tools lists in PersonaEveryday and EvidenceWords.
  - Also still English: errors raised as `LocalizedError` strings in services, notifications, record-built card lines on the map, and the Safari Clipper extension (it has no `_locales`).
- **Relaunch required.** There is no live language switch (see the decisions above).
- **Exports stay English** until CS5 implements the export language.
- **Layout.**
  - Checked only in off-screen renders. The case window's map in those renders was still loading (explained in the README).
  - Larger Dynamic Type had no effect on macOS in the renders. Real text-size, VoiceOver and real-pointer checks belong to CS6's signed-build walk.
  - The footer count line truncates at 900 points.
- **Search.** CJK search inside unspaced runs and non-English stemming are not supported. Meaning search is English only. OCR, speech and AI accuracy per language is not measured.
- **No country packs.** Every case runs the general workflow (CS4).
- **Validation level.** Unit and integration tests in the test host, and off-screen renders. No signed build, no launched app, no GUI walk, no practitioner review.

## Commits

See `git log` (commits starting "CS3a").
