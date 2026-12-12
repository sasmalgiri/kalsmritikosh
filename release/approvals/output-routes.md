# Evidence — output routes retested in the GUI (gate `output-routes`) — AGENT walk, partial

Candidate: ccbb008b1563eabf79df9ecea7a44ac80b40d286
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
