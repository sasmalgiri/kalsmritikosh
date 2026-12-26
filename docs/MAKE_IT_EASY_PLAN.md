# Make the investigation easy — gap plan (owner 2026-12-06)

Owner: "improve this program so that it should be lovable by users … check the gaps that exist, switch on or switch off
or combine or simplify it so that it is loved by users and truly makes the investigation easy." Part of
`docs/LOVABLE_PROGRAM.md` (L1–L9).

Source: two read-only audits of 2026-12-06 — a full feature inventory (keep / combine / more / off / retire) and a
real fraud case walked job by job ("Was Dalvoria Traders paid twice, and who approved it?").

**The finding in one line:** the app already finds most of what an investigator needs — amounts, dates, people,
duplicates — but it does not put them where the investigator works (Money, Chronology, People, the report), and it
shows the same idea in too many places.

## Track A — connect what the app already finds to where the investigator works (first)

| # | Gap | What exists | Change |
|---|---|---|---|
| A1 | Dates found in the documents never reach the case chronology (and its subtitle claimed they did) | `StudioCaseFacts.events` loaded for every case (StudioDraft.swift); AI events (CaseAIUnderstanding) | Show them in the Chronology as a labelled "found in the documents" list, each with "Add to chronology"; the subtitle says only what is true |
| A2 | Amounts in invoices, statements and emails never reach the Money tool | FundsTrace transfers on the map; AI money records; the money insert | "Bring in amounts found in the documents (N)" — added unclassified, labelled by who read them |
| A3 | No "paid twice" check — the case question itself | `FAMoney.possibleDuplicates`, invoice numbers already extracted | "Same invoice or same amount paid more than once" list in Money |
| A4 | People the AI finds cannot be added to the case | `applyAIPeopleRoles`; "Named in the case documents ▸ Add as…" | "Add as…" on AI-found people; one People list with suggestions inside it |
| A5 | AI-found dated events are read-only | `addJournal` path | "Add to chronology" on each |
| A6 | Who approved it | people roles; AI money records | an "approver" role and the approval quote on a payment |
| A7 | The report leaves out money and the documents' dates; map mode cannot export it | money report; case report | money and dated-events sections in the report; "Case file report…" in the map's Export menu |
| A8 | The case's "Add documents…" takes no folder, no drag-drop, never asks about AI | Sources' drop handling; ImportAIConsent | folders + drop on the case; ask the AI question once |
| A9 | WhatsApp exports probably missed (`_chat.txt`, Android lines) | ChatExportLoader | accept both names and line shapes |
| A10 | Marking evidence means retyping the quote | AnnotationBar, allegation link with quote check | select text in the viewer → Highlight / Tag / Link to allegation |
| A11 | PDF bank statements cannot be imported | statement parser runs on text | import from a case document's stored text |
| A12 | Misleading help (MSG "not read"), quote chips without page | — | fix the text; page on the chip |

## Track B — simplify the surface (combine, hide, switch off; nothing deleted)

| # | Move |
|---|---|
| B1 | One case layout, decided by evidence from A1–A7 (sections by default with the map as a view, or the map with the sections' content) |
| B2 | One "case type" chosen at New case… replaces four persona concepts (Home persona cards, sidebar caption, onboarding kinds, presets) |
| B3 | Professional Jobs, Work Center, Logs & Trackers reached from the case, not as separate screens |
| B4 | One timeline (Timeline, History, Case Story → the case Chronology) |
| B5 | Profession studios (HR, SIU, Expert) become report templates in the case's Report; genealogy, PRISMA, binder, dispute studios off by default |
| B6 | One AI review place (AI assistant + AI suggestions + Study deeper → Review AI findings) |
| B7 | Briefings, Work products, Scope check → Report |
| B8 | Fund Flow → case Money (whole-library view under More) |
| B9 | People: Dossier/Explore/Connections under More; "People and roles" renamed "Access" |
| B10 | Settings: engine internals and "classic" switches to Advanced; Background maintenance + Ingest options + Retention → "Documents & storage" |
| B11 | Archive internals (Knowledge, Trends, Freshness, Query), Constitution, Compliance Board, Convert, Workspaces: off by default |
| B12 | One "Needs attention" list (Review, Insights, What Changed, Findings, Assertions) |
| B13 | One Documents list in Evidence (Sources + Library + Completeness) |

Rules (owner 2026-12-06): **every change works for any case of any type or subject** — fraud, HR, insurance, a
journalist's story, a family history, a contract dispute. Nothing keys on a case type: money tools appear when the
documents hold money, dates when they hold dates, people when they name people; words stay neutral ("amounts", "payments
that repeat", "people named"), never one profession's jargon. Tests use cases of several kinds.

After Track A and B (owner 2026-12-06): **Track C — a thorough automated UI check** (XCUITest on the real app, the work
planned for the next version, done in this one): first launch, sample case, new case, add documents, ask, chronology,
money, people, report export, settings, plans — every screen opened, every primary control pressed, no dead end, no
crash, screenshots kept. **Track D — a thorough release check-up**: full CI green, release gates, legal/privacy
confirmation on the final commit, docs and listing match the app.

Rules: nothing a person made is lost; every hidden screen stays reachable from More tools or Settings; every move runs the
suites that pin it.

## Status

| # | Status |
|---|---|
| A1 | done — the Chronology lists the dates found in the documents with one-click "Add to chronology" (quote verified, duplicates refused); the false subtitle corrected |
| A2 | done (3fc266b9) — "Bring in amounts found in the documents…" in Money: AI-found and rule-found amounts, offered once, unclassified, with document, quote and finder |
| A3 | done (3fc266b9) — "Amounts that repeat": same kind and amount, same payee or reference, different days |
| R1 | done (9c29c037) — Messages and browser-history readers on by default for copies; this Mac's own live stores never read |
| R2 | done (9c29c037) — WhatsApp `_chat.txt`, "WhatsApp Chat - Name", Android lines and notices |
| R3 | done (9c29c037) — .m4v → video reader; .gif/.bmp → picture reader. .mkv/.avi/.webm stay kept-not-read (AVFoundation cannot read them). **2026-12-12 (owner):** .avi read like .mp4 (AVFoundation opens it); .mkv/.webm recognised and kept with their kind, length and tracks and the line "its sound could not be read on this Mac" |
| R5 | done (9c29c037) — Convert uses the same format readers as the pipeline |
| R6/P1 | done (9c29c037) — the case's Add documents takes folders and drops, reads several files at once |
| P2 | done (573bb9fa) — long recordings in overlapping pieces, retried alone, budget by length |
| P3 | done (c9dd7f53) — chunk and event batches in one savepoint |
| Done | Speech and OCR beyond English — the owner said yes to other languages on 2026-12-06 (replacing the English-only v1 decision); done in the LANG work and CS3a: recordings are transcribed in the first language this Mac is set to use that it can transcribe on the Mac (otherwise English), scanned pages are read in English first, then each of this Mac's preferred languages that Apple's on-device text recognition can read (accuracy per language not measured; docs/localization/LANGUAGE_SUPPORT.md §3–4), and the interface is in 11 languages (owner instructions 2026-12-10) |
| Next | P4 PST in parallel, P6 ZIP members extracted in parallel, P5 one hash per file in shard import; then A4–A12, Track B, Track C (automated UI check), Track D (release check-up) |
| A4/A5 | done (c31d1a4b) — "People the AI found" with Add as… (roles in the AI's words, kept in notes); "Events the AI found" with Add to chronology |
| A6 | done (audit 2026-12-08, v228 `case_approvals`) — “Who approved it…” on each payment in Money and “Record who approved a decision…” (Money, People in the case): the approver as the document names them, their role and the date as written, and the exact words checked in a case document (the passage kept, so its page is cited); withdraw-only. The map shows it on the payment; the case report prints a “Who approved” table |
| A7/A10/A12 | done (f82cba9d) — money and document dates in the report; report from the map; Link to allegation… in the viewer; help fixed. Page on citation chips: done (audit 2026-12-08) — a chip shows “p. 4” when the passage holding its quote records a page; “page not recorded” stays out of the chip |
| LANG | done (c31d1a4b) — OCR English + the Mac's languages Vision supports (pinned); speech in the Mac's language when on-device, else English |
| P4 | done (e354d4a1) — PST records in parallel groups |
| P5/P6 | not done on purpose — inside custody code (one hash per file; ZIP extraction order), small gain, real risk |
| B1 | decided: the case map stays the case's front, sections one click away (the map holds the Money tool; sections hold the found dates, people and events) |
| B-More | done — More tools lists the investigation tools; 23 specialist or duplicate screens under "Show all tools" (nothing removed, all in ⌘K). 2026-12-09: after the merges below, 19 listed + 14 under "Show all tools" |
| B10 | done — the two compatibility switches folded under "Older behaviour" |
| B2/B3/B4/B6/B7/B8/B9/B12/B13 | (2026-12-06) the duplicates are hidden from More tools (B-More); full merges into single screens were left for after the pilot — superseded 2026-12-09 by the per-item outcomes below (owner 12-05: "switch off, combine, simplify") |

### Track B outcomes (2026-12-09)

Merging rule: where two screens really repeat one job they are ONE screen, the former screens its parts (a picker at
the top; nothing removed — every capability stays, as a part). Each former screen keeps its `Destination` (or
`CaseMapTool`) raw value, so saved Back/Forward history, recent screens, ⌘K entries (`go.history`), `SurfaceOpener`
calls and stored tool requests open the merged screen on that part (`MergedScreen`, NavigationMap.swift;
`CaseMapTool.host`, CaseMapToolsPanel.swift). Pinned by `NavigationMergeTests.trackBMergedScreens` and
`everyOldDestinationHasAHome`, `LovableProgramTests.l2SurfaceCounts` (Everything else 19 + 14, case tools 6 + 9 listed
of 19), `PersonaWalkEverydayTests`, `AutoFillTests.everyPersonaHasAPath`.

| # | Outcome |
|---|---|
| B2 | merged earlier — PS1 (87bc348f): one persona and one subject chooser (introduction, first launch, Settings ▸ Your work) replaced the Home persona cards, sidebar caption, onboarding kinds and presets; older settings mapped. Nothing more to merge |
| B3 | **merged into Professional Jobs** — Jobs / Guided workflows (Work Center) / Logs (Logs & Trackers) are the three parts of one screen. They are the same work of a profession seen three ways (the job cards, the same jobs as a walkthrough, the registers the jobs fill). Persona shortcuts to "Interview and records-request logs" open the Logs part |
| B4 | **merged into Timeline** — Dated events (Timeline) / What happened (History) / A subject's story (Case Story). The case's own Chronology stays inside the case: it is the case's record (entries the person adds and signs), the library Timeline reads every document — kept apart on purpose |
| B5 | **kept apart** — the profession studios (HR, SIU, Expert, Privilege log, Fact-check, Evidence review, Proof argument, Emergency binder, Dispute file) each produce a different signed form with its own steps (an FRCP 26(a)(2)(B) report is not a PRISMA review); they are not one screen's parts. Each profession sees its own studio first (Your everyday tools); genealogy, evidence review, binder and dispute studios stay under "Show all tools". Turning them into templates of the case report is a redesign of the report, not a merge — left for the report work (L3) |
| B6 | **merged into Review AI findings** (case tools) — AI findings / Suggestions (AI suggestions) / Assistant (AI assistant) / Study deeper are its four parts: one place for what the AI did in the case. The case tool list shows 15 tools instead of 19; a request for one of the old tools opens its part |
| B7 | **partly merged** — Scope check is the "Still current?" part of Briefings (what goes to a reader, and whether it was made before the case changed). **Work products kept apart**: Outputs ▸ Work products is the library's sign-off record (approve, close, reopen work products under the procedures, with deviations authorised) — a decision record, not a report; the case's report stays in the case file ▸ Log & exports |
| B8 | **kept apart** — Fund Flow draws payer → payee across the whole library from what the documents say; the case's Money is the case's own record of amounts the person keeps, with kinds, approvals and repeats. Same subject, different jobs (exploring vs recording); the case's Money already imports amounts found in the documents (A2) |
| B9 | **merged into People** — One person (Dossier) / Who connects (Explore) / Chain between two (Connections). Case tools ▸ "People and roles" **renamed "Access"** (it decides who may do what; it sat beside "People in the case" and read as a second people list); help, the team-case hint and the access-denied remedy say "Case tools ▸ Access" |
| B10 | done earlier (the two compatibility switches under "Older behaviour") |
| B11 | **kept apart, hidden** — Knowledge, Trends, Freshness, Query, Constitution, Compliance Board, Convert and Workspaces each do a different specialist job (no two repeat each other); they stay under "Show all tools" and in ⌘K (B-More) |
| B12 | **merged into Needs attention** — To resolve (Review) / Gaps and patterns (Insights) / What changed / Facts by status (Findings) / Statements found (Assertions): one list of what waits for the person |
| B13 | merged earlier — Sources, Subjects (Library) and Reading quality (Completeness) are tabs of the one Evidence area (navigation merge 2026-11-07), with Reading progress |
| B1 (owner 2026-12-06) | the map is the default; "Found in the documents" is the first everyday case tool on the map: dates, AI events and AI people, each one click into the case (7a7f24b3) |
| A8 | done (0616593f) — Add documents asks the import's AI question once (none when AI is not set up) |
| A11 | done (9422f5fc) — Money ▸ "From a case document…" imports a statement already in the case (PDF, scan, Word) from the text read; space-set columns read by position; page titles and footers are not rows; a day line that does not fit is named |
| Transcription | gated on the relay (3027ad40): offered only when the relay reports it; the relay change waits for a deploy (owner's Allow) |
| Track C | target, scheme, isolation and four walks committed (b0d274a4); the run waits for the owner to allow UI automation |
| Auto-fill (owner 2026-12-06) | done (7916d873, 7dd209bd) — "Auto-fill this case": AI events → chronology, people → People, amounts → Money (+ AI kinds), AI next steps and questions → Tasks, the contradiction check run; every item marked "Auto-filled · quote checked · not reviewed" in the case and reports until accepted; undo per run; per-case "after every new document" switch (off by default); v225 run log. Without AI it finds nothing by itself (AI-first) and says so |
| Your work (owner 2026-12-06) | done (87bc348f) — one persona (10) and one subject (11) chooser in the introduction, first launch and Settings ▸ Your work; older settings mapped; each case works under its persona: its everyday tools first, its word for a case; New case starts with the subject; a lawyer's auto-fill numbers exhibits |
| Next | auto-fill: link passages to issues (from the AI's hypotheses), draft evidence requests for missing documents, flag likely privileged documents for review, fill the report draft; per-persona report forms (fact-check record, privilege log, proof summary) |

