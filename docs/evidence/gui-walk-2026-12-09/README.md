# Automatic GUI walk, part 3 — output routes, new features, merged screens (AGENT, 2026-12-09)

Run by the AGENT (Claude), not a person. The app was the Debug build of commit **ccbb008b** (749d641d + accessibility
identifiers, the Debug-only `--ui-walk-seed-notebook` fixture, walk tooling), built to `/tmp/dd-walk` and started with
`--ui-test --acceptance-case --ui-walk-simulated-plan=aiIncluded` (the throwaway ledger of the supplier-payment acceptance
case; a simulated AI plan that sends and buys nothing; Online mode stayed off). Driven through System Events and the AX API
(`scripts/gui-walk/axq.swift`), no XCTest Automation Mode. Pictures are the app window only, 860 px wide.

Runs on the candidate:

| Run | Script | Result | Output |
|---|---|---|---|
| L1 + 15 routes + route 19 | `scripts/gui-walk-l1.sh` | 42 passed, 4 "failed", 2 stated limits — the 4 are route 19's receipt, now kept in the app's Export receipts folder and said so (the 3afab6cc fix); the script expected it beside the file and is updated to accept the stated fallback | `walk-l1-output.txt` |
| routes needing a work product, new features, merged screens | `scripts/gui-walk-routes.sh` | 68 passed, 10 failed (walk-side: see below) | `walk-routes-output.txt` |
| re-run of sections approval, sections, ask | `ONLY=approval,sections,ask scripts/gui-walk-routes.sh` | 16 passed, 6 failed (walk-side) | `walk-routes-rerun-output.txt` |

`exports-sha256.txt` holds the SHA-256 and size of every exported file of the three runs. `explore-routes.tsv` is the first,
interactive exploration on the 749d641d build (same feature code; only identifiers were added after it). Output routes: see
`release/approvals/output-routes.md` (50 of 54 walked and passed; 4 not walkable automatically, with reasons).

## Output routes — pictures

`l1-*` (gui-walk-l1.sh): report MD/PDF/Word, map PDF, print preview, case package, route 19 with its receipt status.
`r05`…`r52` (gui-walk-routes.sh): one picture per route family, after the file was written, e.g. `r13-studio-gate.png` (the
provenance gate before a studio export), `r22-redaction.png`, `r33-notebook.png` (the walk-fixture investigation),
`r38-proof-bundle.png`, `r48-branch.png` (the selected payment's branch package), `r51-briefing.png`, `r52-exchange.png`.

## New features (2026-12-08/09) — PASS / FAIL

| Check | Result | Evidence |
|---|---|---|
| Case tools ▸ Money ▸ "Record who approved a decision…": decision, person, role, date, document and its exact words; listed under "Who approved (1)" | PASS (candidate) | `n02-who-approved-decision-form.png`, walk-routes-output.txt |
| A payment record's "Who approved it…": recorded under the payment ("Approved by Vikram Rao (accounts manager) — statement-vikram-rao.md — …"), "Who approved (2)" | PASS (exploration, 749d641d) | `x-who-approved-payment.png` |
| People in the case lists "Who approved" | PASS (exploration) | `x-who-approved-people.png` |
| The map: the payment item's details say "Approved by Vikram Rao (accounts manager) — statement-vikram-rao.md — …" | PASS (exploration) | `x-who-approved-map.png` |
| The case file report has a "Who approved" table (both approvals, each with document and words) | PASS (exploration: report exported and read) | explore run; the candidate runs did not reach the second approval (walk-side, below) |
| Page on citation chips ("· p. 4") | NOT SEEN — the acceptance documents are Markdown/e-mail with no pages; the chips read "statement-vikram-rao.md" and the money source "page not recorded" (as designed) | `r37-case-answer-copy.png` |
| MONEY-13 "Open source" on a money record opens its document in the source viewer | PASS (exploration) | `x-money-open-source.png` |
| Briefings ▸ "Still current?" part | PASS (candidate) | `n01-briefings-still-current.png` |
| REASON-15 "Merge into…" / Reopen, REASON-13 "Request evidence…", CHANGE-11 late result | NOT WALKED — they need an alternative explanation on the map, a Reasoning Studio analysis filed under the case, and a result recorded on a case closed meanwhile; not reached in the time of this walk | — |

## Track B merged screens — every old palette entry opens its part (candidate)

14 / 14 PASS: Timeline, History, Case Story → Timeline ▸ Dated events / What happened / A subject's story; Dossier, Explore,
Connections → People ▸ One person / Who connects / Chain between two; Review, Insights, What Changed, Findings, Assertions →
Needs attention ▸ To resolve / Gaps and patterns / What changed / Facts by status / Statements found; Professional Jobs, Work
Center, Logs & Trackers → Professional Jobs ▸ Jobs / Guided workflows / Logs (`m-History.png`, `m-Review.png`,
`m-Work_Center.png`). The sidebar's "Professional Jobs" row opens Professional Jobs ▸ Jobs (exploration run). The window title keeps the
former screen's name ("History") while the header says "Timeline" — noted, not changed.

## Tracker rows moved to UI_VERIFIED

SEARCH-04 (scope banner), SEARCH-06 (what was and was not searched), SEARCH-07 (documents / occurrences / passages, pages) —
`t01-case-search.png`; SEARCH-05 (already UI_VERIFIED) re-walked on the candidate. Partial UI evidence recorded (status
unchanged): SEARCH-01 (case records counted), MONEY-13 (Open source only).

## Fixed here (identifiers only)

1. Ask's answer: Copy / Save and the answer menu's items had no identifiers (`ask.answer.copy`, `ask.answer.save`,
   `ask.answer.menu.*`).
2. Merged screens: the container's `nav.merged.<screen>` identifier overwrote the part picker's `nav.merged.<screen>.part`
   (and every child's) — the container now keeps its children's identifiers.

## Defects found (not fixed)

1. **The top of every screen is drawn under the "Online mode is off…" banner.** With the banner shown, the merged screens'
   name and part picker ("Needs attention" reads "attention"; the picker's top at y 107 is under the banner's buttons ending at
   y 114), Search's mode picker, Ask's header line and Knowledge's header sit under it (`m-needs-attention-header.png`,
   `m-Review.png`, `t01-case-search.png`). Steps: launch with Online off, open any of these. Expected: the content starts below
   the banner. Pinning the merged part to its own GeometryReader did not change it (tried and reverted): the inset itself
   overlaps.
2. **A rules answer is still badged "Unverified — AI reading; evidence check failed"** on Search ▸ Ask and Ask about this case
   with Online off, while its footer says "Read from your documents by fixed rules — no AI involved" (`l1-l1-03-answer.png`,
   `r37-case-answer-copy.png`). 3afab6cc's `.unconfirmed` badge needs `answer.reasoningTrace`; this answer ("Search results for
   … the 8 best matching passages") carries no trace, so `isRulesAnswer` returns false (`AnswerPresentation.badge`).
3. **Investigate question without AI** shows "No reasoning provider available, or the planner could not decompose the
   question." and, under it, a spinner "Planning sub-questions…" that never stops (`d-investigate-spinner.png`).
4. **Studio export gate lists raw keys**: "19 field(s) have neither a source …: evidence.2F00C625-58DB-…​.date, …" — internal
   field paths with UUIDs instead of the fields' names (`d-studio-alert-raw-keys.png`, HR Investigation worked example ▸ Copy).
   The gate also asks again on every Copy / Export / Print after "Mark as my entries and continue".
5. **Studio export read-back mismatch (intermittent).** In the exploration run, HR Investigation ▸ Export Markdown wrote the
   file (6,472 then 6,474 bytes) but said "The saved file does not match the report that was prepared (its SHA-256 differs), so
   it was not recorded as an export." twice; on the candidate run the same export passed without the message. Suspect: the
   document handed to `.fileExporter` is built from `exportPackage?.text` at view time and can differ from the package digested
   (`WorkplaceStudioView`, `StudioStorage.exported`).
6. **Knowledge ▸ People**: the entity list is squeezed into a narrow column on the right, names cut to "Asha", "Bill", "Priya"
   (`d-knowledge-layout.png`).
7. **Throwaway ledger takes the owner's old ACH analyses**: opening Weigh explanations on `--ui-test --acceptance-case` said
   "Moved 1 analysis from this Mac's old store into the library" — the legacy AppStorage blob (`ACHMatrixView.legacyStoreBlob`)
   is not part of the `--ui-test` preference isolation, so an old analysis is copied into the walk's ledger (read only; the blob
   is left untouched).
8. Review (Needs attention ▸ To resolve) says "an empty archive has nothing to disagree yet — Add your files" on a library of
   10 read documents (`m-Review.png`).

## Walk-side failures (not product defects)

- Pressing a context-menu item through the AX API runs its save panel inside the AX call; the panel then takes no keyboard or
  mouse input. Choosing the item with the keyboard (as a person would) works; the script now does that (route 32).
- The payment's "Who approved it…" form starts on the payment's own document, which varies with what Auto-fill found; the
  candidate runs did not reach the second approval (the People-list, branch-package and report-table checks depend on it) —
  shown in the exploration run instead.
- Midway through, the shell lost read access to the app's container (`Operation not permitted`), so route 40's note and route
  19's receipts were not re-read on the candidate; the app's own statements are recorded.
