# GUI walk 2026-12-12 — the new screens in English, German, Hindi and Simplified Chinese

Branch `investigations-next` from 6f732622. The task was to walk the LOVABLE_PROGRAM L1/L8 screens and the CS1–CS6 screens
on screen in four languages, using the throwaway sample case.

## What could and could not be done

**The on-screen walk could not run.** This Mac's screen was locked for the whole session. `ioreg` reported
`IOConsoleLocked = Yes` and `CGSSessionScreenIsLocked = Yes`.

- The Debug app was launched only through `scripts/gui-walk/lib.sh` `launch_app`: `--ui-test --acceptance-case` (the
  throwaway ledger) and `-AppleLanguages (xx)` in that launch's argument domain. No preference file was written.
- The app started, but it created no window (System Events: `count windows` = 0) and could not be brought to the front.
- `screencapture` returned only the desktop picture.
- So `gui-walk-l1.sh` and `gui-walk-routes.sh` (every `ONLY=` section) could not drive anything. Every launched copy was
  quit by its own PID.

What was done instead:

1. **The real app's menu bar, in each language** (`menu-bar-<lang>.txt`). It was read through the AX API from the app
   launched in that language. The Apple menu is left out because it holds this Mac's account name.
2. **Off-screen renders of the new screens in the four languages** (`KalsmritikoshTests/LanguageScreensRenderTests`).
   The real views run on the app's own AppState and a temporary ledger, in a borderless window that is never shown.
   The test sets SwiftUI's locale and the task-local `L10n.withLanguage` to the language. Every name in them is a fixture
   ("Ada", "Asha Rao", "Vikram Rao").
   - Screens: the profession chooser; the plan sheet; the case's professional context; the investigator's procedure
     panel; the lawyer's slice; the output dialog (Issue); the map's hover card; the map's history.
   - 32 pictures; the agent looked at every one.
   - **Measured limit of these renders.** SwiftUI lays a loaded view out from the run loop, outside the test's task. So a
     word that a view body looks up through `L10n.bundle` (Shell and CaseContext catalogue lookups) is drawn in English
     even in a German picture.
     - SwiftUI `Text("…")` literals and words made while loading do follow the language.
     - Every catalogue key is translated (`docs/localization/COVERAGE.md`, 100 % in all ten languages). So English in
       such a place is this limit, not a gap.
     - English that is in no catalogue is a real gap; those are listed below.
   - These pictures are not an on-screen walk, not VoiceOver, and not a person's check.

`scripts/gui-walk/lib.sh` now takes `WALK_LANG=de|hi|zh-Hans|…`, which launches in that interface language for one run
through the argument domain. It also takes `WALK_PLAN=`, which launches with no plan, as a new person. The default stays
`aiIncluded`. A person can run the walks on an unlocked screen like this:

```
WALK_LANG=de bash scripts/gui-walk-l1.sh
WALK_PLAN= WALK_LANG=hi bash scripts/gui-walk-l1.sh
```

The walk scripts' checks look for English words ("Ready to cite", "Record link" …). In another language most of their
PASS/FAIL lines will fail on wording, but their screenshots are still valid.

## Findings per language

| Screen | English | Deutsch | हिन्दी | 简体中文 |
|---|---|---|---|---|
| Menu bar (real app) | all items present | translated except **Contradictions menu items** (fixed) | same | same |
| First-run profession chooser | ok | subject "What it is about" was **English** (fixed) | same (fixed) | same (fixed) |
| Plan sheet on first Add documents… | **no reason shown** (fixed) | no reason (fixed); "App Store did not return…" paragraph **cut to "Es wird nic…"** (fixed) | no reason (fixed) | no reason (fixed) |
| Case's professional context (CS2) | ok | Text literals German; catalogue lookups drawn English (render limit) | same | same |
| Procedure panel (CS4) | ok | statement German; panel words drawn English (render limit) | same | same |
| Lawyer's slice (CS5) | ok | render limit as above; no clipping at 940 pt | same | same |
| Issue dialog (CS5) | Template row showed the **identifier "caseFileReport · v1"** (fixed) | same (fixed) | same (fixed) | same (fixed) |
| Map hover card | ok | kind, state and review words German; the **story's own lines English** (remaining 1); found-names line **ungrammatical** (remaining 3) | same | same, spacing around the glued noun |
| Map history (Changes over time) | ok | headings and buttons translated; **version labels and summaries English** (remaining 2) | same | same |

No crash, no layout break and no overlapping text in any picture. The four menu-bar launches started and quit cleanly.
Devanagari and CJK draw without clipped ascenders.

Not reached on screen, because a window is needed:

- the map's link, draw and replay interactions;
- Settings ▸ Modules;
- the in-window Tools menu;
- the ⌃⌘T tools line;
- the output routes.

Their words are covered at text level by `ModuleNamesLanguageTests` and `CaseMapAccessibilityTests`, and their routes by
the 2026-12-09/10 walks (English).

## Fixed (each its own commit)

| Commit | Fix |
|---|---|
| 70972be5 | The Contradictions menu's five items through the Shell catalogue (`menu.contradictions.*`), translated into the ten languages. |
| 7d046c8d | Case subjects (`CaseTemplate.displayTitle`, `caseTemplate.<id>.title`) on every screen that names one: the chooser and its summary, New case, the case list, the workflow pickers and Workflow templates. `title` stays the English record. |
| 51746162 | L1 plan sheet: a new person sees the step they tried ("A subscription is needed to add documents."). The store paragraph keeps its whole height. The render suite was added. |
| 108c7578 | The output dialog names its template (Case file report / Case map / Claim table, or the pack's or slice's own label), never the identifier. |

All translations are machine drafts (`needs_review`). Tests run:

- `LanguageScreensRenderTests`, `PersonaSliceScreenTests` and `ExportLanguageTests`;
- every suite that touches the changed types (175 tests, including the CS3 localization, Lovable, persona-walk, purchase
  and smart-map suites);
- `bash ci/guards/run-all.sh`, which was clean.

## Remaining (updated after the follow-ups)

1. **The map story's own sentences — partly fixed in 3666213e.** They stay recorded in English exactly as before, so
   map versions, the rules' comparisons and old versions are unchanged, and there is no schema change.
   - `CaseMapStoredText.display` recognises them when the map is shown and puts them in the interface language. Names,
     documents and quotations inside them stay as recorded.
   - Covered: the approval's "Approved by …", "Where it is said: …" and "Payment: …"/"Decision: …" lines; "As the source
     states it — not a finding that it was proper"; the approval line's state and why; "Read from the document — not
     checked"; "Read from the message headers — not checked"; the profile and event lines; a date kept as written.
   - Shown in: the hover card, and the inspector's state and "Why this link exists".
   - **The rest — fixed in 0af44762.** The sentences that name the case in the profession's word ("Belongs to this case —
     from the case file", "Found in the documents — not a person of this case", "Named in N document(s) of this case…",
     the approver-same-name lines, an allegation's, a hypothesis's, a lead's, a task's and an approval's belongs line,
     the mention and email lines) are one whole sentence per case noun (8 nouns, `CaseMapStoredNounText`), and the line
     that quotes a document's verb is one sentence per verb. Still recorded in English; shown in the interface language.
2. **Map history labels — fixed in df1619ff.** They are now made when shown, from the version's stored kind, counts and
   baseline date, so old versions read in the person's language too. The English `label`, `title` and `summary` stay the
   record. No schema change.
3. **The found-names line — fixed in 89f82ed3.** It is now one whole sentence per case noun (`CaseNoun.foundNames` and
   `foundNamesCapped`), translated into the ten languages with each language's own form of the noun.
4. **The application menu's title — fixed in 45689ba4.** It reads "Investigations Made Easy" (the App Store listing name)
   in every language: the localized CFBundleName in each `InfoPlist.strings`. The bundle identifier, executable, .app
   name and paths stay Kalsmritikosh. Not yet seen on screen.
5. **The second AI check's line under an answer — fixed in 3959a178** (shown in the interface language; recorded English).

## Files

| File | What |
|---|---|
| `l1-plan-sheet-de.png` | The plan sheet in German after the fix: the reason under the title, the whole store paragraph |
| `l1-chooser-hi.png` | The profession chooser in Hindi after the fix: the subject in Hindi |
| `cs5-issue-de.png` | The output dialog after the fix. The template is named "Case file report" (the English is the render limit; the app reads the German catalogue entry). The language reads English because the test host runs in English. |
| `map-hover-de.png` | The hover card in German: kind, state and review words German; the story's own sentences English (remaining 1); the found-names line (remaining 3) |
| `map-history-zh-Hans.png` | Map history in Simplified Chinese: version labels English (remaining 2) |
| `menu-bar-<lang>.txt` | The real app's menu bar in en, de, hi and zh-Hans, read before 70972be5 (the Contradictions items are English there) |

## Map weak spots (task B)

| Weak spot | State |
|---|---|
| 1. A bundle's line ended in the middle of a lane | Fixed in 5186f782. When zoomed right out, the bundle between two lanes was cut at a card's size from each lane's middle, so both ends stopped inside the lanes. Each end is now cut at its own area's border. Test: `CaseMapEdgeGeometryTests.bundleEndsAtTheLanesBorders`. |
| 2. Lines crossed in the family tree | Fixed in fba701fd. A spouse who married in was pulled beside their partner, across the partner's brothers and sisters. Each couple is now placed as one unit under the mean of its members' parents. Test: `CaseMapFamilyTreeTests.parentLinesDoNotCross` (4 crossings between lines of different families before, 0 after). Lines from one couple to their own two children still meet, which is inherent to drawing a line from each parent. |
| 3. Synthetic drag-to-link in the walk was flaky | Made steadier in 5b0dafc2: the cards' frames are now read after the selection, and the drag is one event stream with a click count. **Not verified:** the screen was locked, so no run could confirm it. The model path is covered by `CaseMapUndoTests` and `CaseWorkspaceLinkPathTests`. |
