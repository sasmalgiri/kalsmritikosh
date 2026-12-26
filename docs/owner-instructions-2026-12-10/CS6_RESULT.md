# CS6 — the visible workspace, fixed and drawn at real window sizes (Deep Engineering §8)

Branch `investigations-next`, 2026-12-11. Commits: 395d17a9, 7ae4ef59, 6caa5c92, 147243b0, c149b7f7 and this file. Not pushed.

**Status words used here:**
- **built** — code and tests are in the branch.
- **render-tested** — drawn off-screen and looked at by the agent.
- **not walked** — no person has used it on screen, and no signed build has run it.

## What changed

### 8.1 One case title and status (built, render-tested)
- **Where the title is.** The case header holds the case's title, as a VoiceOver heading (id `case.title`), and its stage. The map's header no longer repeats either: it reads "Case map" and holds the map's commands. In the walk, the title appeared three times and the stage twice.
- **The window title** is unchanged: the case title, so you can tell windows apart.
- **Context and procedure.** They share one line. The context names the procedure ("… · General workflow"). Beside it is a compact `CaseProcedureLine` with an icon, "Decision needed" when there is one, and "Procedure…". The full statement is in its help and is read by VoiceOver.
- **"Preview".** This explanatory badge now shows only with the case details (the unfolded header). It no longer sits in the folded row.

### 8.2 Two searches told apart; the unreadable files behind one action (built, render-tested)
- **"Find on this map":**
  - has its own icon, a scope rather than the page magnifier;
  - sits in the map's strip;
  - has its own VoiceOver hint ("… It does not search inside the documents; '<Search case evidence>' does.") and id `case.map.find`.
- **The case's search button** (in the profession's word, for example "Search case evidence") gets a hint: it searches inside the documents, and "Find on this map" finds only drawn items.
- **The "Add documents…" notice** now keeps the counts in view, for example "10 document(s) added to the case · 1 not read".
  - **"Which files, and why…"** beside it is one button. Its popover lists each file not read, not taken in or already decided, each with its reason (`CaseWorkspaceChrome.swift`).
  - **The receipt's full text** (`summary`) is unchanged for logs and tests.

### 8.3 The details (inspector) anchored, with a keyboard footer; one link path (built, render-tested)
- **The details' body scrolls** inside the height it is given. A footer below it stays in view:
  - Close (⌃⌘W);
  - Open source (⌃⌘O) — the item's first source that has a document;
  - Link to another item… (⌃⌘L).
- **The footer's buttons** keep their words and wrap onto a second line in a narrow column. The first renders showed German and Hindi falling back to icons, which led to this fix.
- **One link path.** There are four ways to start a link:
  - the explicit command — L on the map, ⌃⌘L, or the actions' "Link to another item…";
  - dragging the ○.

  All four go through `CaseMapWorkspaceModel.startLinkFromCommand` / `startLinkFromDrag` into the same editor and the same save (`saveFromEditor(… .new)` → `recordLink`). The inspector's separate link sheet is gone.
- **Both paths are tested** (`CaseWorkspaceLinkPathTests/bothPaths`, drag and command): each records the same line with its passage, and Undo withdraws it.
- **The hover card** measures its forms and shows the longest one that fits the map's height. When lines are left out it says "N more — select the item to see them all in its details." In the walk it ran over the footer.

### Map footer at 900 pt; long German, Devanagari and CJK (built, render-tested)
- **The count line.** It sits beside the commands when both fit. Otherwise it gets its own line above them, wrapping if it must. Coverage and Legend fall back to icons last. (CS3A: cut at 900 pt in every language.)
- **The popovers.** Each now has one anchor for whichever arrangement is shown.
- **What the pictures still show.** No CS6 label is cut. The view strip scrolls sideways at 900 pt in German, as designed. English inside translated screens comes from records and part-B strings; it is listed in the evidence README.

### 8.5 Found names are candidates (built; tested on synthetic ledgers)
- **Where the walk's "names" came from.** The rules read names from the document text: `CaseMapLedgerRepository` reads entity mentions, and `CaseMapStoryRules.applyLedgerRules` draws up to 12 faded cards. Entity extraction took "Bank transfer" and "Bill" for names.
- **A conservative filter** (`CaseMapFoundNameReview.isOrdinaryWords`):
  - **Set aside:** a "name" made only of transaction, document or calendar words, or one with no capital letter in a script that has capitals. It is counted in a view note ("2 word(s) the document reader took for names are set aside… “Bank transfer”, “Bill”") and not drawn.
  - **Kept:** a name with one ordinary-looking word, such as "City Bank" or "Bill Evans".
  - **Known trade-off:** a lone first name that is also a month or a common word ("May", "Bill") is set aside. Help says to add it by hand.
- **"Not a name"** is offered on the card's bar, in the details, in the list's menu and as a VoiceOver action.
  - **Recorded append-only** in `case_map_link_dismissals`, with link id `notAName|<entity>`, who, when and why. It passes `CaseAccessPolicy.requireChange` and is refused in a closed case. No migration was needed: the v229 table has no type CHECK.
  - **The ledger's entity and its mentions** are never changed or deleted.
  - **Undoing it.** "Words marked not a name" lists the marked names. "Show again" writes a restoring row.
- **Never shown as confirmed.** The details now say "A name read from the documents — a candidate, not a confirmed person or organisation. It joins the case only when you add it." Only "Add to the case" makes a person of the case.

### 7. The procedure panel's picture (done)
- **Re-made** by `PersonaSliceScreenTests/investigator()` acting as "Ada". It is restored as `docs/evidence/persona-slices-2026-12-11/slice-investigator-procedure-panel.png`, and that README says so.
- **Checked by looking:** the agent found no name from this Mac in it.

### 8. Keyboard-only link, undo and replay (built, source- and model-tested)
- **Link:** L on the map; ⌃⌘L in the details. Both go through the same model path, tested end to end.
- **Undo:** ⌃⌘Z.
- **Replay:** ⌃⌘R to start and to stop. Stepping uses ⌥⌘← and ⌥⌘→.
- **Details drawer:** ⌃⌘I.
- **Each new key** (L, O and W with ⌃⌘) is bound exactly once in the UI.

### 9. Help (done)
- **New topic `task-case-found-names`:** candidates, Not a name, words set aside, Show again, and "Which files, and why…".
- **The keyboard topic** gains the details' ⌃⌘L, ⌃⌘O and ⌃⌘W.
- **The manual and the coverage matrix** were regenerated from the test console (`scripts/help-docs-from-console.py`).

### Translations
- **New strings:** 26 CaseContext strings with stable `workspace.*` keys. Machine drafts are in de, es, fr, hi, it, ja, ko, pt-BR, zh-Hans and zh-Hant, marked needs_review.
- **Checks:** `l10n.py merge` and `check` report 0 problems. No new Localizable keys were added: the new labels reuse existing ones ("Close", "Open source", "Link to another item…", "Add to the case").

## Pictures (before → after)

**Before:**
- `docs/evidence/gui-walk-2026-12-10/ms04-line-drawn.png` — title ×3, stage ×2, the hover card over the footer, the long notice, "Bank transfer" and "Bill" as names;
- `docs/evidence/localization-2026-12-10/cs3-inspector-*-narrow.png` — the count line cut at 900 pt.

**After:** `docs/evidence/workspace-layout-2026-12-11/`, 20 pictures with a README:
- `cs6-workspace-{en,de,hi,zh-Hans,zh-Hant}-{default,larger,narrow}.png`;
- `cs6-hovercard-{lang}.png`.

## Tests (all passed, run through Xcode)

| Run | Suites (tests) | Result |
|---|---|---|
| New suites | CaseWorkspaceChromeTests 4, CaseWorkspaceLinkPathTests 5, CaseWorkspaceHoverCardTests 1, CaseFoundNameReviewTests 16, CaseWorkspaceRenderTests 1 | all passed |
| Touching suites 1 | GUIWalkFixes20261209Tests 9, GUIWalkFixes20261210Tests 5, LocalizationCatalogueTests 4, LocalizationConceptTests 5, CaseMapStoryRulesTests 7, CaseMapUndoTests 2, CaseMapAccessibilityTests 9, LovableProgramTests 31, NavigationMergeTests 14 (+ the new suites) | 111 / 111 |
| Touching suites 2 | CaseMapStoryRenderTests 9, CaseMapWorkspaceTests 5, CaseMapProjectionTests 12, CaseMapRepositoryTests 6, CaseMapLinkTests 2, CaseMapDrawStoryTests 5, CaseContextTests 23, ProcedurePilotTests 12, SmartMapS9Tests 13, SmartMapS12Tests 19, DeepDiveBatch5Tests 14, GUIWalkLayoutTests 3, EaseFixesBTests 10, HelpRegistryTests 13, CaseMapAccessibilityTests 9, LovableProgramTests 31, CaseFoundNameReviewTests 16, CaseWorkspaceHoverCardTests 1 | 196 / 196 |
| Renders | LocalizationLayoutRenderTests 1, PersonaSliceScreenTests 11, PersonaWalkCaseTests 11, CaseWorkspaceRenderTests 1 | 24 / 24 |

- **Guards:** `bash ci/guards/run-all.sh` reports "All architecture guards clean".
- **Model-name grep:** the same 25 hits as before; none added.
- **Not run as part of CS6:** the full suite, and AcceptanceLedgerBootTests.

## What remains (owner and practitioner steps)

1. **The on-screen walk.** Use the Debug build at 1,100 × 720 pt in English, German, Hindi and both Chinese scripts. Do these things there (Deep Engineering §8.4):
   - Run `scripts/gui-walk-routes.sh` on the map routes.
   - Link with L or ⌃⌘L and with a real pointer drag.
   - Undo with ⌃⌘Z.
   - Replay with ⌃⌘R.
   - Open "Which files, and why…" and the details' footer with VoiceOver.
   - Mark a found name "Not a name" and show it again.
   - Keep screenshots, accessibility ids and failing traces.

   The synthetic drag passed 2 of 9 times in the 2026-12-10 walk. The command path now does the same thing without a drag, but human drag failure rates are still unmeasured.
2. **A real larger-text check.** Set the system text size in System Settings, or Accessibility ▸ Display ▸ Text size. The test's Dynamic Type environment does not change macOS text styles.
3. **The signed build** (Deep Engineering §9 row 6). On a signed build, go through the actual UI entry points with the keyboard and the pointer. Record:
   - the build, fixture, window size, locale, country and assignment;
   - the reviewer and the observed result.
4. **Translation review.** A native reviewer checks the 26 new strings in each language (needs_review). The English still showing inside translated screens — record-built card values, the context provenance, some map notes — is CS3 part B / CS3c.
5. **A practitioner on found names.** Check the filter on real archives. It is English-only: transaction words in other languages are not filtered, and "Not a name" covers them. Adjust the word list if it sets aside real names.
