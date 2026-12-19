# L8 "It feels finished" — polish pass (2026-12-07)

Programme item L8 (`docs/LOVABLE_PROGRAM.md`): accessibility (VoiceOver labels, keyboard), every empty state names one
next step, plain language everywhere, one product name, consistent persona counts. This pass is a code audit of
`Kalsmritikosh/UI/**/*.swift` (206 files) with fixes and source-scan tests; it is not a GUI walk. What a person still
has to see on the screen is listed at the end.

## What was checked, and how it stays checked

| Check | Scan (all in `KalsmritikoshTests/LovableProgramTests.swift`, extension "L8") | Result before → after |
|---|---|---|
| Icon-only buttons have a VoiceOver label | `l8IconButtonsLabelled`: every `Button` whose label closure is only an `Image(…)` must carry `.accessibilityLabel` (in the label or its modifier chain). `Label(…).labelStyle(.iconOnly)` buttons already read their text. | 4 unlabelled of 14 → 0 |
| A row that opens on a click also opens from VoiceOver and the keyboard | `l8TapRowsReachable`: every `.onTapGesture` has an `.accessibilityAction` beside it (dimmed overlay backdrops excepted — the overlay has its own close control) | 9 click-only rows → 0 |
| Empty states name the next step | `l8EmptyStatesNameNextStep`: a bare `Text("No … yet")` must say what to do, or have the next-step text/control on the lines under it (notes inside a menu or picker excepted). The case tools' empty, failed, blocked and access states keep their own check (`SmartMapS12Tests.statesNameNextAction`). | 13 bare → 0 (and a few more given a next step while there) |
| Plain words on user screens | `l8PlainWordsEverywhere`: no sentence-like literal in the UI uses ledger, ingest…, evidence-gated, grounded, knowledge object, KO, chunk, embedding, persona, kalsmritikosh, canonical, enrichment or schema. Interpolated code, log lines, identifiers, keys and SQL are not read. A line that must keep a technical word carries `// jargon-ok: <why>` — the waiver the RC-8 guard already uses. | 337 literals → 0 (40 lines newly waived, 55 in all — developer diagnostics under Settings ▸ Advanced, the Processing screen's stage names, the reading modes' own names, the retired module's name and the `kalsmritikosh://` link scheme) |
| One product name | `l8OneProductName`: no earlier name (Atlas Chronica / Chronica Memora / Investigator Workbench) in UI, App or Core code lines, the user manual, the beginner guide, the site, the App Store listing or the support page; Home, the introduction and the plans say "Investigations Made Easy". | already clean; now guarded |
| One count of professions | `l8ProfessionCountsAgree`: the chooser offers 9 (`WorkProfile.offered(contentCreator: false)`; the tenth case of `WorkPersona`, Content creator, is retired and off); the Help recipes are one per offered profession; every "N professions/personas" in code lines, the manual, the beginner guide, the site, the listing and the support page says nine. Home shows the same chooser; the sidebar names the chosen profession. | site said "10 professions" (2×), Home offered 5 older "lens" cards → nine everywhere |

The existing language checks still run: `LovableProgramTests.plainWordsOnTheCorePath`, `HelpRegistryTests.noAbsoluteClaims`,
`SmartMapS12Tests.controlHelp` / `statesNameNextAction` / `voiceOverAndTextSize`, and the guard `ci/guards/ui-language-contract.sh`.

### On "ten personas"
`WorkPersona` has ten cases, but `contentCreator` is retired (`ProductModule.contentCreatorPersona`, disposition
`.retire`, in `ProductModuleFlags.switchedOffByAISplit`) and is not offered (`WorkProfile.offered(contentCreator:)`).
So nine is the right count on every screen, in Help (`HelpRegistryTests.nineRecipes` already pins nine recipes and "no
Content Creator") and on the site; no recipe was added. The two code comments that say "all 10 personas"
(`WorkCenterView.swift:280`, `WorkCenterEngine.swift:205`) count the job catalogue, which still holds the retired
profession's jobs; they are comments, not user text.

## What was fixed (file:line after the change)

Accessibility
- Back / Forward toolbar buttons labelled — `Kalsmritikosh/UI/RootView.swift:757`, `:764`.
- The sidebar header icons read their screen's name and blurb, and say which is selected — `RootView.swift:1304`.
- The model-advice disclosure chevron says "Show details" / "Hide details" — `SettingsView.swift:2843`.
- Click-only rows now open from VoiceOver and Full Keyboard Access (an accessibility action with the same effect):
  past conversations `AskView.swift:1518`, recent documents `SourcesView.swift:302`, Work Center documents
  `WorkCenterView.swift:400`, answer evidence steps `QualityStrip.swift:440`, timeline rows `TimelineView.swift:116`,
  `:143`, `:316`, table cells `TableWorkbenchView.swift:86`, relationship-graph names `RelationshipGraphView.swift:150`.

Empty states that now say what to do next (examples): Ask's past conversations (`AskView.swift`), Processing's file and
folder panels ("add a folder in Sources", `LiveDashboardView.swift`), Completeness, Data Lab, saved views ("name one below
and choose “Save view”", `WorkspacesView.swift`), a case's tasks ("add one below", `CaseFileView.swift`), the case brief's
question and steps (`CaseMapBriefPanel.swift:134`), recorded states (`CaseMapChangesPanel.swift`), allegations in "Link to
allegation…" (`CaseMapInspector.swift:534`), "No open cases — start one in Cases" in the studios' Fill-from menus
(`StudioCaseControls.swift:39`, `PersonaStudioShell.swift:348`), email participants, AI runs, causes, the evidence chart.

Plain words
- "ledger" → "library" on every user screen (the app already calls the whole store "the library" — "Whole library",
  "Open or create a library"); a case's store is "this case's encrypted records". 60+ messages such as "The library isn't
  open yet; nothing was exported." (case tools, exports, map, search, backup, encryption, recovery key, Move to a new Mac).
- "Ingest All" → "Read all folders" (Sources `SourcesView.swift:199`, the File menu `KalsmritikoshApp.swift:143`, the
  palette `PaletteCatalog.swift:154` — "ingest" kept as a search keyword, Help); "file(s) ingested" → "file(s) read";
  "Recently Ingested" → "Recently read"; Settings group "Ingest options" → "Document reading" (`SettingsView.swift:191`,
  `:1808`, palette `PaletteCatalog.swift:126`), "OCR images during ingest" → "Read text in images and scans"
  (`SettingsView.swift:1348`), "File-type ingest guide" → "File-type reading guide" (`:1455`).
- "KO id" / "Source KO" / "chunk #" → "Document id" / "Source document" / "passage #" (`EventDetailSheet.swift:253`,
  `Shared/SourceViewer.swift`, `SearchView.swift:282`, `QualityStrip.swift`); "canonical identity" → "every spelling of its
  name brought together" (Dossier); "grounded" → "comes from" / "cites" (Ask, Answers, History, the tips); "enrichment" →
  "reading" (Processing, the sidebar's stop prompt); "schema compiles" → "rules check out" (Compliance board);
  "Backup OK — schema v…" → "Backup OK — format …".
- "persona" → "profession" / "your work" on user screens: the sidebar label "PERSONA · INVESTIGATORS" now reads
  "YOUR WORK · INSURANCE INVESTIGATOR (SIU)" — the chosen profession in the chooser's words (`RootView.swift:990`); the
  plans "all nine professions" (`PurchaseGate.swift:295-296`, `HomeView.swift:235`, `SettingsView.swift:2393`); Work
  Center search, Data Lab, workspaces' tags, the jobs screen; Help's "Your work" topic.
- The glossary in the Guide names the plain terms (Library, Document, Passage) — `GuideContent.swift:200-202`.
- Stale pointers fixed: "Settings ▸ Optional ingest ▸ Managed evidence copies" (no such group) → "Settings ▸ Document
  reading ▸ Managed evidence copies"; "resume any time from the Live panel" → "from Evidence ▸ Processing"; "File-type
  ingest guide" was said to be under Your data — it is under Answering & modes.
- An internal note removed from the saved-views text ("Filters are wired to the review model as F2 lands more targets").

Counts
- Home: until a profession is chosen it shows the one chooser of the nine professions (`YourWorkSection`, as in the
  introduction and Settings ▸ Your work) instead of five older "lens" cards — `HomeView.swift:37`.
- Home's plans card said "Three plans" over four names; Settings ▸ Subscription said three and left out Highest Precision
  — both say four now (`HomeView.swift:234`, `SettingsView.swift:2393`).
- The site said "10 professions" twice — nine (`docs/index.html:302`, `:366`).

Generated documents regenerated from the registry: `docs/USER_MANUAL.md`, `docs/HELP_COVERAGE_MATRIX.md`,
`docs/BEGINNER_GUIDE.md`; `docs/FEATURE_SWITCHES.md` rows follow the renamed Settings group and switch.

## Second pass, off-screen (2026-12-08): what a test can check without a screen

What the GUI walk checklist below asks that code can show, checked in `KalsmritikoshTests/LovableProgramTests.swift`
(extension "L8 off-screen"). The screens added by the persona walk (Reading progress, the words from ShellWords /
EvidenceWords / PersonaEveryday, "Your outputs") were read for VoiceOver, keyboard and text size.

| Check | Test | What it found, what was fixed |
|---|---|---|
| Text follows the person's text size | `l8TextFollowsTextSize`: no `.system(size:)` in `Kalsmritikosh/UI` except labels drawn on a zoomable canvas (`ctx.draw(Text(…))` in the case map and the places map, which follow the zoom) and the `.scaledFont` helper itself (a `@ScaledMetric`); no custom fonts; `Theme.display` resolves to text styles (28 pt → Large Title); no bare "No … / Nothing …" empty state is cut to one line | Already clean (the 8 fixed sizes are all canvas labels). Three rows of buttons could be cut off at a larger text size or in a narrow window — Home's five first buttons, a case search's three example searches, a case's "Your outputs" — and now stack one under the other when they do not fit (`ViewThatFits`; `HomeView.swift` `heroActions`, `CaseSearchPanel.swift` `examples(_:)`, `CaseFileView.swift` `CaseOutputsRow.outputs`) |
| Every everyday action from the keyboard | `l8KeyboardReach`: the four areas on ⌘1–⌘4; File ▸ New case… on ⇧⌘N, Add Folder… and Read all folders in the File menu; case tools on ⌃⌘T; back to the list on ⌥⌘[; Esc closes the sheets the walk added (Technical details…, Production set, Case tools); Home's first actions are buttons, not click-only shapes; nothing in the UI is `.focusable(false)` | ⌃⌘T opened the case tools on Automation, a "More tools" tool, which unfolded the whole list of 19; it now opens on the profession's first everyday tool (`CaseMapWorkspaceView.swift`). (Every screen in the ⌘K palette and every click-only row with an accessibility action stay checked by `SimpleModeSidebarTests` and `l8TapRowsReachable`.) |
| VoiceOver on the persona-walk screens | `l8PersonaWalkVoiceOver` | Reading progress: its title and the status headline are headings; the reading bar is named "Reading" with "N of M" as its value; the waiting spinner says "Counting your …"; the maintenance line's wrench icon is no longer read as a symbol name; each count tile stays one element (label and number). A case search's examples are a group named "Example searches"; a case's output buttons are a group named "Your outputs". Everything else's everyday rows are buttons whose spoken words are the profession's own names for the screens, with no engine word |

The L2 counts the same pass pinned (case tools, sidebar, Home, Evidence, Everything else, the case's tabs) are in
`LovableProgramTests.l2SurfaceCounts`, the AI sheet path in `l2OneAISheet`.

Runs (2026-12-08, this Mac, `xcodebuild test-without-building`, Debug test host): LovableProgramTests,
PersonaWalkEverydayTests, PersonaWalkEvidenceTests, PersonaWalkShellTests, PersonaWalkCaseTests (every persona's case,
Home and everyday screens drawn with the changed views), NavigationMergeTests, SimpleModeSidebarTests and SmartMapS12Tests —
80 of 82 passed; the two failures were SmartMapS12 pins on the old flat "Case tools" menu (`ForEach(CaseMapTool.allCases)`),
updated to the everyday / More tools split; then LovableProgramTests + SmartMapS12Tests 50 of 50.
`bash ci/guards/run-all.sh`: all clean.

## What still needs a person at the Mac (GUI walk checklist)

Status 2026-12-08: what the tests above cover is marked; the rest needs the walk.

1. VoiceOver (⌘F5) on Home → Cases → a case → Ask → Sources → Settings: every control is read by a name, not a symbol
   name ("chevron.backward"); the sidebar header icons read their screen; the "YOUR WORK · …" label names the profession.
   *Covered in code:* icon-only buttons carry labels (`l8IconButtonsLabelled`), the persona-walk screens' headings, groups
   and progress are named (`l8PersonaWalkVoiceOver`). *Needs the person:* hearing the order and the words VoiceOver
   actually speaks — a source scan cannot hear an SF Symbol name read out where SwiftUI chose one.
2. Full Keyboard Access (System Settings ▸ Accessibility ▸ Keyboard) and Tab: reach and open a past conversation, a recent
   document in Sources, a timeline row, an answer's evidence step, a Work Center document, a table cell — the
   accessibility actions added here are what these use; a plain Tab ring on the rows is not drawn by SwiftUI and needs
   the walk to confirm it is acceptable. *Covered in code:* the shortcuts, menu commands, Esc on the sheets and the absence
   of click-only rows and unfocusable controls (`l8KeyboardReach`, `l8TapRowsReachable`). *Needs the person:* the Tab order
   and the visible focus ring.
3. Home on a fresh install (no profession chosen): the nine-profession chooser shows, choosing one switches Home to the
   workbench at once, and the sidebar label follows. *Covered in code:* Home draws the same chooser (`l8ProfessionCountsAgree`).
   *Needs the person:* the switch happening at once.
4. Text size: the larger text sizes on the changed empty states (longer sentences) wrap and do not truncate. *Covered in
   code:* no fixed point sizes, no empty state cut to one line, the three button rows stack (`l8TextFollowsTextSize`).
   *Needs the person:* System Settings ▸ Accessibility ▸ Display ▸ Text size at its largest on Home, a case and Evidence.
5. The paywall's lead names Workbench, credit packs, AI Included and AI Pro but not Highest Precision, and its title
   says "three ways to pay": pricing copy for the owner to confirm (not changed here). **Owner.**
6. `Core/LegalNotice.swift` says "All nine personas" in the legal notice: counsel-reviewed text, left as written (the
   count is right; the word is the owner's or counsel's call). **Owner / counsel.**

Seen while checking, not changed here (owned elsewhere): the case map's keyboard help line
(`CaseMapAccessibility.swift:101`, copied into `docs/USER_MANUAL.md`) lists the case tools as "automation, AI assistant,
money, people and roles, patterns, history set, briefings, exchange files" — the S12 list, before "Found in the documents",
AI review and the persona's everyday split. The help text and the generated manual belong to the help owner.
