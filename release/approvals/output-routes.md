# Evidence — output routes retested in the GUI (gate `output-routes`) — AGENT walk, partial

Candidate: 887765f2b0a8fc6f9ca4bbeae3f2a3838a2de683
Walked by: AGENT (Claude), not a person, 2026-12-30, on a signed Debug build (Apple Development, team 6TPTCJD42Q, sandboxed) made by xcodebuild from the tree at 887765f2 (the candidate itself) on this Mac (macOS 27.3.1); throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Platform: macOS
Scripts: `scripts/gui-walk-l1.sh` and `scripts/gui-walk-routes.sh`. Evidence: `docs/evidence/gui-walk-2026-12-30/routes/routes-output.txt`,
`docs/evidence/gui-walk-2026-12-30/l1/l1-output.txt`, SHA-256 of every exported file in `routes/exports-sha256.txt` (66 files).
Counts: 82/83

**Status on 887765f2: INCOMPLETE — routes walk 82 passed, 1 failed; route 40 switched off; four routes not walked.**

| # | Result on 887765f2 |
|---|---|
| 1–4, 19 (with its signed receipts), 42–47, 49, 50, 53, 54 | PASS (L1 walk) |
| 5–17, 20–23, 26–39, 48, 51, 52 | PASS (routes walk) |
| 40 | not offered — Send to DEVONthink switched off for this release (owner 2026-12-18); the walk checks it is not offered |
| 18, 24, 25, 41 | not walked (as before) |

The one failure is the 2D map's synthetic-pointer drag-to-link ("no link editor"), the check that has passed and failed from run
to run since 2026-12-10 with the same map code (it was the only failure on 54b5e207, 82/1); a person's check with a mouse or
trackpad decides. The walk script's curly-quoted `“$A”` stopped bash 3.2 before its first check ("A…: unbound variable"); it
now reads `${A}` (scripts only).


## Record on 2dd810d8 (previous candidate, kept)

Earlier candidate line: 2dd810d8ada23f1d7713ea63cbf19892f03d3fb3
Walked by: AGENT (Claude), not a person, 2026-12-19, Debug build made by Xcode from the tree at 2dd810d8 (the candidate
itself), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Earlier platform: macOS
Scripts: `scripts/gui-walk-l1.sh` and `scripts/gui-walk-routes.sh`. Evidence: `docs/evidence/gui-walk-2026-12-19/routes/routes-output.txt`,
SHA-256 of every exported file in `routes-exports-sha256.txt` (40 files).
Earlier counts: 80/83

**Earlier status on 2dd810d8: INCOMPLETE — routes walk 80 passed, 3 failed; route 40 switched off; four routes not walked.**

| # | Result on 2dd810d8 |
|---|---|
| 1–4, 19, 42–47, 49, 50, 53, 54 | PASS (L1 walk) |
| 5–17, 20–23, 26–39, 48, 51, 52 | PASS (routes walk) |
| 40 | not offered — Send to DEVONthink switched off for this release (owner 2026-12-18); the walk checks it is not offered |
| 18, 24, 25, 41 | not walked (as before) |

The three failures are the 2D map's synthetic-pointer checks (hover card, Space Quick look, drag-to-link). They passed and
failed from run to run on earlier builds with the same 2D map code (on 54b5e207 the hover card and Quick look passed and
only drag-to-link failed: `docs/evidence/gui-walk-2026-12-18e/routes/routes-output.txt`, 82/1). Unclassified pointer
timing; a person's check with a mouse and trackpad decides (as before).

## Record on 67bf9f87 (previous candidate, kept)

Earlier candidate line: 67bf9f871f18817f77386ad1d20874ab822b245c
Walked by: AGENT (Claude), not a person, 2026-12-18, Debug build made by Xcode from the tree at e5192073 (the candidate
67bf9f87 adds only a test file and documents to it — the app, extension and viewer code walked are the candidate's), throwaway
ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Scripts: `scripts/gui-walk-l1.sh` and `scripts/gui-walk-routes.sh`. Evidence: `docs/evidence/gui-walk-2026-12-18/routes/routes-output.txt`,
SHA-256 of every export in `routes-exports-sha256.txt` (47 files).

**Status on 67bf9f87: INCOMPLETE — routes walk 82 passed, 2 failed; four routes not walked.**

| # | Result on 67bf9f87 |
|---|---|
| 1–4, 19, 42–47, 49, 50, 53, 54 | PASS (L1 walk) |
| 5–17, 20–23, 26–39, 48, 51, 52 | PASS (routes walk) |
| 40 | FAIL in the walk's own check, environment: DEVONthink is not installed; the app saved the note in its container and said where |
| 18, 24, 25, 41 | not walked (as before) |

Map story pointer checks: the hover card and Space Quick look PASS; the 2D drag-to-link editor did not open for the
synthetic pointer (open, unclassified, as on 71139602). A first run (`routes-output-run1.txt`) passed 84 with the 2D
drag-to-link passing and route 38 (Export proof bundle) failing because the save panel was not yet open when the walk typed
the folder (the path went into the Ask box — its screenshot shows it); the re-run passed route 38. No change to Ask or
export in this candidate.

## Record on 71139602 (previous candidate, kept)

Earlier candidate line: 7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7
Walked by: AGENT (Claude), not a person, 2026-12-17/18, Debug build made by Xcode from the committed tree at 71139602 (the
working tree held only evidence files), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing
sent or bought.
Scripts: `scripts/gui-walk-l1.sh` and `scripts/gui-walk-routes.sh`. Evidence: `docs/evidence/gui-walk-2026-12-17b/routes/routes-output.txt`,
SHA-256 of every export in `routes-exports-sha256.txt`.

**Status on 71139602: INCOMPLETE — routes walk 82 passed, 2 failed; four routes not walked.**

| # | Result on 71139602 |
|---|---|
| 1–4, 19, 42–47, 49, 50, 53, 54 | PASS (L1 walk) |
| 5–17, 20–23, 26–39, 48, 51, 52 | PASS (routes walk) |
| 40 | FAIL in the walk's own check, environment: DEVONthink is not installed; the app saved the note in its container and said where |
| 18, 24, 25, 41 | not walked (as before) |

Map story pointer checks: the hover card and Space Quick look now PASS; the 2D drag-to-link editor did not open for the
synthetic pointer (open, unclassified; the 3D map's drop-to-link opened its editor in `docs/evidence/3d-editing-2026-12-17`).
A first routes run failed 12 because an earlier editing walk had left the map on 3D Orbit (the 2D / 3D choice is remembered
on this Mac): `routes-output-run1-map-left-in-3d.txt`; the editing walk now puts it back to 2D.

## Record on 6245396c (previous candidate, kept)

Earlier candidate line: 6245396cd2befe13cbd9e5f59096d3909ccf0e89
Walked by: AGENT (Claude), not a person, 2026-12-17, Debug build made by Xcode from the committed tree at 8d53f136
(no local changes) (walked on 8d53f136; the candidate 6245396c differs from it only in two test files — SettlementRuleTests and CaseWorkspacePackageATests — so the app, extension, viewer and relay code walked are the candidate's), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Scripts: `scripts/gui-walk-l1.sh` and `scripts/gui-walk-routes.sh` (full), 10:40–11:10 IST, window 1440 × 846. Evidence:
`docs/evidence/gui-walk-2026-12-17/routes/routes-output.txt`, SHA-256 of every export in `routes-exports-sha256.txt`.

**Status on 8d53f136: INCOMPLETE — routes walk 80 passed, 4 failed; the same four as on b58b8755; four routes not walked.**

| # | Result on 8d53f136 |
|---|---|
| 1–4, 19, 42–47, 49, 50, 53, 54 | PASS (L1 walk) |
| 5–17, 20–23, 26–39, 48, 51, 52 | PASS (routes walk) |
| 40 | FAIL in the walk's own check, environment: DEVONthink is not installed; the app saved the note in its container and said where |
| 18, 24, 25, 41 | not walked (as before) |

Map story pointer checks stay open and unclassified: the hover card, Space Quick look and the drag-to-link editor did not
respond to the walk's synthetic pointer (as on b58b8755); a person's pointer check is the remaining evidence.

## Record on b58b8755 (previous candidate, kept)

Earlier candidate line: b58b8755049014b5ec36616cb1c9772920887b45
Walked by: AGENT (Claude), not a person — `scripts/gui-walk-l1.sh` and `scripts/gui-walk-routes.sh` (full, then the
subsets `mapstory-hover,mapstory-link,jobs,datalab` and `datalab`), 2026-12-15 15:30–16:55 IST, Debug build from the
working tree at b58b8755 (the two walk-script fixes below uncommitted at the time, committed with this record; no app
code differs), window 1440 × 846. Evidence: `docs/evidence/gui-walk-2026-12-15-fix/` (outputs, routes table, SHA-256 of
every export).

**Status on b58b8755: INCOMPLETE — every route the walks reach passes except 40; four routes are not walked.**

| # | Result on b58b8755 |
|---|---|
| 1–4, 19, 42–47, 49, 50, 53, 54 | PASS (L1 walk) |
| 5–17, 20–23, 26–39, 48, 51, 52 | PASS (routes walk) — including **12** (Source reliability.md, with the sized window) and **16** (CSV, XLSX, DOCX, PDF; the walk now opens the screen by its palette name "DataLab" — ⌘K "Result tables" had opened The constitution, so the earlier "walk geometry" class for 16 was wrong: it was the name), 13, 21, 23 and 29 |
| 40 | FAIL in the walk's own check, environment: DEVONthink is not installed; the app saved the note in its container and said where; the walk's shell cannot read the container (as on ccbb008b) |
| 18, 24, 25, 41 | not walked (as before) |

Feature checks: the who-approved chain and the merged screens pass. **Map story pointer checks stay open**: at 1440 × 846
the cards lie inside the map, but the hover card and the link editor did not appear for the walk's synthetic pointer
(`axq moveto` / `axq drag`) in either run, and Space Quick look passed in one run and failed in the other — not classified
(synthetic events or product); a person's pointer check is the remaining evidence. Walk-script fixes: the DataLab name,
and a missing banner frame no longer stops the walk under `set -u`.

## Record on 5964fbd6 (candidate withdrawn 2026-12-15, kept)

Earlier candidate line: 5964fbd6b11ce08d399b93c8cc07aa7065621c5e
Re-pointed by: agent (Claude), 2026-12-15 14:45 IST.

**Status on 5964fbd6 (at the time): not complete — no route was re-walked on that commit.** The walk scripts now size the window to the
screen's usable size before the routes, the map-story pointer checks and routes 12 and 16 (4b2a20a5, section "Walk window
size" below), but the Mac's screen was locked all session (`IOConsoleLocked = Yes` at 08:13, 13:00 and 14:39 IST), so
neither the sized re-walk nor a full routes walk could run. App code changed since 6985bbe0 only in which sheets host the
AI permission sheets, two close-then-run sheets, and one Search sentence (cd3c939c: with a case open, the library's
empty screen now says the box at the top searches that case — the owner note in the classification below is answered);
no export path changed. Open: routes 12 and 16 and the MAP-STORY hover / Space Quick look / drag-to-link checks (need the
sized re-walk), "Auto-fill found the payment" (walk timing), routes 18, 24, 25 and 41 (not walked), route 40 (container
limit). Next step: `ONLY=mapstory-hover,mapstory-link,jobs,datalab OUT=<dir> bash scripts/gui-walk-routes.sh` on a Debug
build of 5964fbd6, then the full routes walk.

## Record on the previous candidate 6985bbe0 (kept)

Earlier candidate line: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd
Walked by: AGENT (Claude), not a person — `scripts/gui-walk-l1.sh` (2026-12-14 23:51–00:00 IST, run 2) and
`scripts/gui-walk-routes.sh` (2026-12-15 00:00–00:35 IST). Build: Debug, development-signed, made by Xcode from the working
tree at 44110af3 (no app, extension or project file differs from 6985bbe0); `--ui-test --acceptance-case
--ui-walk-simulated-plan=aiIncluded` (throwaway ledger, nothing sent or bought, Online off). Evidence:
`docs/evidence/gui-walk-2026-12-15/` (both walks' output, routes.tsv, SHA-256 of every exported file).

**This gate stays open:** on 6985bbe0, 43 of the inventory's 54 routes passed; routes 13, 21 and 40 failed in the walk,
routes 12, 16, 23 and 29 were not reached by it, and routes 18, 24, 25 and 41 (and the parts listed as not walked on ccbb008b below) are still
not walked. The failures are not yet classified as product or walk-script faults — the walk scripts predate CS3–CS6
(2026-12-10/11), which renamed and moved screens, and one L1 step needed exactly that kind of update this session.

| # | Result on 6985bbe0 | Walk |
|---|---|---|
| 1, 2, 3, 4 | PASS (Markdown 7,975 B; case log CSV; exhibit list CSV; custody 18,610 B) | L1 |
| 5, 6, 7, 8 | PASS | routes |
| 9, 10, 11 | PASS (ACH Markdown, copy, print → PDF) | routes |
| 12 | not reached: the walk's presses in Professional Jobs ▸ Jobs did not reach "Export…" (no ROUTE line) | routes |
| 13 | **FAIL** ×3: the walk stayed on Everything else; it never opened the HR Investigation studio (`nav.moreTools.hrStudio` click), so Copy, Export Markdown and Print had nothing to act on | routes |
| 14, 15 | PASS (findings PDF 52,014 B; certificate 8,516 characters) | routes |
| 16 | not reached: "menu Build from evidence: not found" in Result tables | routes |
| 17 | PASS (copy 376 characters; print → WF-2026-0001.pdf) | routes |
| 19 | PASS — timeline CSV, Word, PDF and entities CSV, each with its receipt line | L1 |
| 20 | PASS (3,291 characters) | routes |
| 21 | **FAIL**: no "Save as…" (and no Copy) after Convert — the button shows only when the conversion has output | routes |
| 22 | PASS (query CSV; redacted PDF 97,606 B with no "Asha Rao" in its bytes) | routes |
| 23 | not reached: no "Copy link" route line | routes |
| 26, 27, 28 | PASS (receipt 10,376 B; statement of facts, deposition outline; story .md and .json) | routes |
| 29 | not reached: no "Export slice…" route line | routes |
| 30, 31, 32, 33, 34, 35, 36, 37, 38, 39 | PASS | routes |
| 40 | **FAIL** in the walk's own check: the app said "DEVONthink is not installed; the note was saved and shown in Finder (…/Data/tmp/kalsmritikosh-devonthink/…md)", but the walk's shell cannot read the app's container (the same as on ccbb008b, recorded there as a pass on the app's statement) | routes |
| 42, 43, 44, 45, 46, 47, 49, 50 | PASS (map PDF 54,725 B; PNG + CSV; CSV; copy 21,581 characters; print → PDF; package 53,386 B; money; review record) | L1 |
| 48 | PASS (selected branch, 15,760 B) | routes |
| 51, 52 | PASS | routes |
| 53, 54 | PASS (report PDF 52,428 B and Word 28,816 B, through "Issue this report" → Preview… → Save…) | L1 |

The routes walk's feature checks (not routes) also failed: MAP-STORY hover card, Space Quick look and drag-to-link; "Who
approved it…" on the payment, People listing who approved, MONEY-13 Open source, the branch package and the report
naming who approved (it could not find the field "The words that say so, exactly as the document writes them"). Same
caveat: not yet classified.

## Classification and re-walk (agent, 2026-12-15 05:25–06:30 IST, build 9844803d)

The failures above, classified from the code, `git log` and a re-walk after updating `scripts/gui-walk-routes.sh`
(evidence `docs/evidence/gui-walk-2026-12-15-consent-fix/`; full run 69 passed, 10 failed; subset run after the last fix).
No route failure is an app regression on the route itself; one product behaviour change (E01) is noted for the owner.

| Item | Class | Evidence | Re-walk |
|---|---|---|---|
| 13 HR Investigation | walk script: the row sits below the fold of Everything else (not in the AX tree) | now opened by name through ⌘K | **PASS** (copy, Export Markdown, Print) |
| 21 Convert | walk script: CS3c 7e5c6548 renamed "Add file(s)…" to "Add files…" (ConvertView.swift:174) | label updated | **PASS** |
| 23 Copy link, 29 Export slice | walk script, after a product change: since E01 5f61de6a the header box always searches the open case (RootView.swift:1392; NavigationMap.swift:474 re-narrows to the case), so "Whole library" + typing in the header ran a case search, which has no Copy link / Tag; 29 needs the tag 23 makes. The library screen's own example search works in place | walk uses "Everything that names Vikram Rao" | **PASS** both. Owner note: with a case open, the library's empty screen still says "Type in the search box at the top", and that box now searches the case — a wording/behaviour question for the owner, not fixed here |
| Who approved (payment form, People list, MONEY-13 Open source, branch package, report table) | walk script: the payment form starts on the payment's own document, the old loop missed that name and pressed Escape, which is the form's Cancel (CaseApprovalViews.swift:174), closing the form and then the tools | Escape removed; every document name tried | **PASS** (subset run: payment approval, "Who approved (2)", Open source, branch package) |
| "Auto-fill found the payment" | walk timing: the payment is on the map (the payment form opened from it; it passed in the first 6985bbe0 run), the check reads before Auto-fill finishes | — | flaky, open |
| 12 Professional Jobs ▸ Source reliability | walk geometry: the job is found ("1 of 11 jobs match") but its card is below the fold of the 556 pt-tall window, so Run is not in the AX tree | job pinned by name; still needs a scroll or a taller window | not reached |
| 16 Result tables ▸ Build from evidence | walk geometry (likely the same): the screen opens by ⌘K; the menu (DataLabView.swift:213, unchanged since ccbb008b but for wording) is not found | screenshot added for the next run | not reached |
| 40 DEVONthink | walk environment: the app wrote the note and said where; the shell cannot read the app's container | — | same as ccbb008b (pass on the app's statement) |
| MAP-STORY hover, Space Quick look, drag-to-link | walk geometry, not proven: the map has the lower third of the window (E05's next-action line and the notes above it); no document card lies wholly inside it, so the pointer rests on one under the footer | ms01-hover-card.png | open; needs a taller window |

Routes 18, 24, 25 and 41 are still not walked. This gate stays OPEN.

## Walk window size (agent, 2026-12-15 08:13 IST, 4b2a20a5)

`scripts/gui-walk/lib.sh` gained `size_window` (the main screen's usable frame, at most 1440 × 900, top-left under the
menu bar; on this Mac 1470 × 847 usable, so 1440 × 847) and `screen_usable`; `scripts/gui-walk-routes.sh` sizes the window
after launch, before the map-story hover and drag-to-link sections, and before the Professional Jobs (12) and Result
tables (16) sections, and prints the size it got. No app layout was changed.

Re-walk of those sections: **not run yet** — the Mac's screen was locked (`IOConsoleLocked = Yes`, `CGSSessionScreenIsLocked
= Yes`), so System Events cannot drive the app. Routes 12 and 16 and the MAP-STORY hover / Space Quick look / drag-to-link
checks stay open until the walk runs on an unlocked screen:
`ONLY=mapstory-hover,mapstory-link,jobs,datalab OUT=<dir> bash scripts/gui-walk-routes.sh`.

## Earlier record (candidate ccbb008b, kept)

Earlier candidate: ccbb008b1563eabf79df9ecea7a44ac80b40d286
Walked by: AGENT (Claude), not a person — the automatic GUI walks `scripts/gui-walk-l1.sh` and `scripts/gui-walk-routes.sh`
(owner rule 2026-11-01: agents replace human review and are labelled as the agent). Date: 2026-12-09, 17:40–18:50 IST. Build:
Debug, development-signed, from the tree committed as ccbb008b (749d641d + accessibility identifiers, the Debug-only
`--ui-walk-seed-notebook` walk fixture and walk tooling), launched with `--ui-test --acceptance-case
--ui-walk-simulated-plan=aiIncluded` (throwaway ledger of the supplier-payment acceptance case; nothing sent or bought; Online
off). Every work product a route needs (interview, hold notice, redaction entry, ACH analysis, job result, workflow run, studio
draft, findings, dataset, briefing, matrix, comparison, story, slice, dossier, conversion, query, redacted PDF) was made through
the GUI on that ledger; the one exception is the notebook's investigation (route 33), which only the AI planner makes — it is
saved by the Debug-only `--ui-walk-seed-notebook` argument and says it is a walk fixture. Each save panel was driven with ⇧⌘G
into a temporary folder; a route passes when a non-empty file appears there (clipboard routes: text on the clipboard; print
routes: a PDF saved from the app's print preview). Evidence: `docs/evidence/gui-walk-2026-12-09/` (README.md,
walk-l1-output.txt, walk-routes-output.txt, walk-routes-rerun-output.txt, exports-sha256.txt — SHA-256 of every exported file
—, screenshots).

**This gate stays open:** 50 of the inventory's 54 routes were walked and passed on this candidate (route 40 with the app's own
statement, see below); 4 routes and 3 parts of walked routes cannot be walked automatically and are listed with the reason.

## Walked on the candidate

| # | Route | Result | File (bytes) or clipboard |
|---|---|---|---|
| 1 | Case file ▸ Log & exports ▸ Case file report… (Markdown) | PASS | Case file - ….md (4,981) |
| 2 | Case log… (CSV) | PASS | Case log - ….csv (6,933) |
| 3 | Exhibit list… (CSV) | PASS | Exhibits - ….csv (113) |
| 4 | Custody report… | PASS | Custody - ….md (6,548) |
| 5 | Log & exports ▸ Personal data about someone ▸ (Asha Rao) ▸ Export… | PASS | Personal data - Asha Rao.md (459) |
| 6 | People & interviews ▸ Plan interview ▸ Open ▸ Export statement for signature… | PASS | Statement - Asha Rao.md (573) |
| 7 | Evidence ▸ Preservation notices ▸ Draft notice ▸ Save notice to send… | PASS | Preservation notice - Dalvoria Traders accounts.txt (804) |
| 8 | Evidence ▸ Redaction log ▸ Log ▸ Export redaction log… | PASS | Redactions - ….csv (173) |
| 9 | Weigh explanations (ACH) ▸ worked example ▸ Export Markdown | PASS | ach-why-is-the-injury-date-inconsistent?.md (3,738) |
| 10 | ACH ▸ Copy report | PASS | clipboard: 3,697 characters |
| 11 | ACH ▸ Print → print preview → Save as PDF… | PASS | ACH — Why is the injury date inconsistent?.pdf (15,623) |
| 12 | Professional Jobs ▸ Jobs ▸ Source reliability ▸ Run ▸ Open result ▸ Export… | PASS | Source reliability.md (3,291) |
| 13 | HR Investigation studio ▸ worked example ▸ Copy / Export Markdown / Print / Save as PDF | PASS | clipboard 6,426 characters; hr-investigation-complaint-2026-014-—-expense-card-misuse.txt (6,476); Workplace Investigation — ….pdf (18,622) |
| 14 | Outputs ▸ Work products ▸ Build findings ▸ Export… (PDF) | PASS | Was the supplier paid twice, and who approved it.pdf (50,504) |
| 15 | Work products ▸ Copy sealed conformance certificate | PASS | clipboard: 8,310 characters (the verification bundle: below) |
| 16 | Result tables (Data Lab) ▸ Build from evidence ▸ Timeline ▸ Export CSV / XLSX / DOCX / PDF | PASS | Timeline from evidence.csv (186), .xlsx (3,213), .docx (2,932), .pdf (18,166) |
| 17 | Professional Jobs ▸ Guided workflows ▸ Start ▸ Copy Report; Print → Save as PDF… | PASS | clipboard 374 characters; WF-2026-0001.pdf (14,293) |
| 19 | Outputs ▸ Export timeline, people or documents… — Timeline CSV, Word, PDF; Entities CSV | PASS | Timeline.csv (340), Timeline.docx (3,388), Timeline.pdf (16,634), Entities.csv (1,476); the status says "macOS lets the app write only the file you chose, so its receipt is kept in the app's Export receipts folder (… .receipt.json)" (the 3afab6cc fix; the receipt file itself is in the app's container, which the walk's shell may not read) |
| 20 | Search ▸ Ask ▸ the answer's Copy (`ask.answer.copy`) | PASS | clipboard: 3,203 characters |
| 21 | Convert ▸ Add file(s)… ▸ Convert ▸ Copy; Save as… | PASS | clipboard 386 characters; kalsmritikosh-convert.txt (450) |
| 22 | Query ▸ Documents ▸ Run ▸ Export CSV; Redact a PDF ▸ Redact ▸ Save redacted PDF… | PASS | documents-query.csv (471); statement-asha-rao-redacted.pdf (97,606; no "Asha Rao" left in its bytes) — Highlights: below |
| 23 | Search ▸ Whole library ▸ a result ▸ Copy link | PASS | clipboard: 338 characters (a link; the other copy-only targets: below) |
| 26 | Ask ▸ answer menu ▸ Export verifiable receipt (for checking later)… | PASS | Verifiable receipt — Was invoice INV-2041 paid twice?.json (10,166) |
| 27 | Tools ▸ Legal review ▸ Issues and chronology ▸ Export statement of facts… / Export deposition outline… | PASS | statement-of-facts.md (442); deposition-outline.md (622) |
| 28 | Timeline ▸ A subject's story ▸ Build the story ▸ Export ▸ Markdown / Verifiable receipt | PASS | case-story-Dalvoria Traders.md (2,974); .json (3,933) |
| 29 | Search ▸ Tag a result ▸ Tools ▸ Legal review ▸ Signed case slices ▸ Export slice… | PASS | slice-share.json (1,273) |
| 30 | One question to every document ▸ Search all ▸ Export ▸ Markdown table | PASS | matrix-invoice payment.md (2,955) |
| 31 | One question to every document ▸ Export ▸ Verifiable receipt (.json) | PASS | receipt-invoice payment.json (6,006) |
| 32 | Knowledge ▸ People ▸ right-click a person ▸ Export dossier… | PASS | Asha Rao.md (1,181) |
| 33 | Outputs ▸ Notebook ▸ the saved investigation (walk fixture) ▸ Export report… | PASS | 2026-12-09-was-invoice-inv2041-paid-twice-gui.md (1,505) |
| 34 | Compare documents ▸ select all ▸ Compare 9 documents ▸ Export | PASS | comparison-brief.md (1,667) |
| 35 | Workspaces ▸ the case's workspace ▸ Compose & Export… | PASS | Was-the-supplier-paid-twice--and-who-app-generalSummary.md (7,230) |
| 36 | Workspaces ▸ Verifiable receipt… | PASS | receipt-…-generalSummary.json (15,858) |
| 37 | Case ▸ Ask about this case ▸ the answer's Copy (`ask.answer.copy`) | PASS | clipboard: 3,215 characters |
| 38 | Ask ▸ answer menu ▸ Export proof bundle… (a folder chosen) | PASS | Proof — Was invoice INV-2041 paid twice?/bundle.json (9,708) + verify.html |
| 39 | Ask ▸ the answer's Save (`ask.answer.save`); answer menu ▸ Save answer as text… | PASS | Answer — Was invoice INV-2041 paid twice?.txt (3,325), both ways |
| 40 | Ask ▸ answer menu ▸ Send to DEVONthink (not installed on this Mac) | PASS | the app said "DEVONthink is not installed; the note was saved and shown in Finder (…/tmp/kalsmritikosh-devonthink/Was invoice INV-2041 paid twice_.md)"; in the exploration run on 749d641d the walk read that note back (10,688 bytes + .certification.txt 783); on the candidate the shell had lost read access to the app's container, so the file was not re-read |
| 42 | Case map ▸ Export ▸ map as PDF with its relationship table | PASS | Case map — ….pdf (35,601) |
| 43 | Case map ▸ Export ▸ PNG, then the table as CSV (second panel) | PASS | ….png (114,322) + … — relationships.csv |
| 44 | Case map ▸ Export ▸ relationship table (CSV) | PASS | … — relationships.csv (2,699) |
| 45 | Case map ▸ Export ▸ Copy the relationship table | PASS | clipboard: 2,673 characters |
| 46 | Case map ▸ Export ▸ Print the relationship table → print preview → Save as PDF… | PASS | ….pdf (12,489); "Printed. Released and recorded." |
| 47 | Case map ▸ Export ▸ case package (read-only, whole case) | PASS | Case package — ….html (23,783) |
| 48 | Case map ▸ select an item (List view) ▸ Export ▸ Export the selected branch as a package… | PASS | Case package — ….html (10,331) |
| 49 | Case map ▸ Export ▸ money report | PASS | Money — ….md (353) |
| 50 | Case map ▸ Export ▸ this case's review record | PASS | Review record — ….md (5,576) |
| 51 | Case tools ▸ Briefings ▸ Create briefing ▸ Export this briefing… | PASS | Briefing — For the director.md (229) |
| 52 | Case tools ▸ Exchange files ▸ Export structured exchange (JSON)… | PASS | Exchange — ….json (444) |
| 53 | Case file report as PDF… (preview, then Save…) | PASS | Case file - ….pdf (45,627), begins `%PDF` |
| 54 | Case file report as Word… (preview, then Save…) | PASS | Case file - ….docx (18,735) |

## Not walked (with the reason)

| # | Route | Status | Why |
|---|---|---|---|
| 18 | Studio outputs (briefing / FAQ / mind map) ▸ Export… | NOT RUN | a retired module: off by default and reachable only from Settings ▸ Modules ▸ Retired after a hidden switch is set; not part of the product surface walked here |
| 24 | Diagnostics: Compose e-mail | NOT RUN | opens Mail with an attachment; a walk must not send |
| 25 | Transcripts: Export quotes… | NOT RUN | needs a recording transcribed on this Mac, which asks for macOS speech-recognition permission — a system prompt the walk must not answer for the owner |
| 41 | Ask ▸ AI review sheet ▸ Copy | NOT RUN | the menu items exist only with Online AI allowed; the walk sends nothing |
| 15 (part) | Work products ▸ Export verification bundle… | NOT RUN | written only after Approve, which is blocked until the run is conformant (each unevaluated rule attested one by one) |
| 22 (part) | Highlights ▸ Export Markdown… | NOT RUN | needs a highlight made in the source viewer's annotation bar; not driven yet |
| 23 (part) | Citation builder, fund flow, compliance board, saved query, move-to-new-Mac and Settings copies | NOT RUN | copy-only targets with no document text; one copy route (Copy link) was walked |

## Limits

- Debug development build, not the Distribution build; an agent's walk, labelled as such; not a person's approval.
- Files are checked for existence, size and digest (and the redacted PDF for the removed name); their contents were not read row
  by row here (the app's own read-back and record are reported in its notice).
- Several screens' Export / Copy buttons carry no identifier; the walk finds them by their exact label (`axq press`).
