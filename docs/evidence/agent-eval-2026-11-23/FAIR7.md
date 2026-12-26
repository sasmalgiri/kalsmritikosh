# AI-50 — fair run 7 ("fair7"): scored results (2026-11-27)

**Fair agent-simulated AI reader — blind readers, clean run incl. 30 unseen real public cases; not a live AI run.**

Code: setup commit b6b92ec5 = current code after D7–D10, D3b and the difference classifier (FAIR6 §9). One fresh exchange
folder for both suites (build/agent-eval-fair7/, git-ignored): **860 requests, all replied by blind readers** that opened only
their own request files (READER_INSTRUCTIONS.md + READER_PROMPT.txt); every request was new for its reader — one fresh
reader agent per assignment and per round, so no reader saw a case's earlier requests or any other case. Scored run: Xcode
RunSomeTests 2026-11-27 02:33, `AgentReaderEvalTests/run()` + `AgentReaderHardEvalTests/run()` in one call, both passed;
console log test-console-log-2026-11-27T02-33-20+05-30.txt (1,241,683 lines), collected line by line (extract.py); 0 pending;
0 MISFILED / 0 LEAK / 0 UNPARSEABLE in all 45 cases. Eleven harness runs in all (the reader rounds), 21:38 → 02:33.
**No reply was written, edited or re-filed by the scorer and no product code was changed.** One reader disclosed rewriting
its own real3-valenti q7 reply a minute after writing it and before any harness run had read it (a three-line quote split
into one-line quotes); the app never saw the first version. Keys stayed outside the repo (build/agent-eval-keys/,
git-ignored; never committed). Scoring was done per set by seven scorer agents that read the keys and the FINAL SHOWN
answer (run/<case>/qN/final.txt: conclusion, checked statements, the app's arithmetic, "Also worth checking", NOTES); the
coordinator read every miss and strict miss itself (misses.md).

Cases (45, 306 questions): hard (5 fictional, 40 q), earlier real (10, 34 q), real3 (6, 46 q), real4 (6, 46 q), intl5 (6,
47 q), mix6 (6, 46 q) as in FAIR6, plus **NEW us7** (6 US public cases from fields never used before, 47 questions;
KalsmritikoshTests/Fixtures/AgentEvalUS7, sources in US7_SOURCES.md): us7-airbit (SDNY, cryptocurrency Ponzi scheme, 5
releases, extradition from Panama), us7-primetime (DOJ Tax Division, false-return preparers, 3 releases, "yesterday"),
us7-sunmola (SD Ill., romance scam, 2 releases, 324 months / 27 years, restitution and recovery), us7-evridiki (DOJ ENRD,
tanker pollution, 3 releases, two companies' fines), us7-fifa (EDNY, soccer bribery, 3 releases, "Friday" verdict, Ángel /
Angel), us7-kfuel (DOJ Antitrust, bid rigging, 3 releases, five settlements summing to "over $205 million").

Scoring is FAIR5's, unchanged: **correct** = the must facts that answer what the question asks are in the shown text (incl.
the app's arithmetic lines) and nothing on the wrong list; **partly**; **confident-wrong**; **honest not-stated** counts as
correct; **refused-when-answer-existed**. (W) = the AI's conclusion withheld by the app. Strict side score: every element of
every key "must".

## 1. Totals

| | all (306) | hard (40) | earlier real (34) | real3 (46) | real4 (46) | intl5 (47) | mix6 (46) | **NEW us7 (47)** |
|---|---|---|---|---|---|---|---|---|
| correct | **301 = 98.4 %** | 39 = 97.5 % | 33 = 97.1 % | 46 = 100 % | 45 = 97.8 % | 46 = 97.9 % | 46 = 100 % | **46 = 97.9 %** |
| partly | 5 | 1 | 1 | 0 | 1 | 1 | 0 | 1 |
| confident-wrong | **0** | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| honest not-stated (key: not established) | 39 / 39 | 7 / 7 | 2 / 2 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 |
| refused when an answer existed | **0** | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **strict, every key element** | **266 = 86.9 %** | 31 = 77.5 % | 33 = 97.1 % | 46 = 100 % | 37 = 80.4 % | 40 = 85.1 % | 41 = 89.1 % | 38 = 80.9 % |

- Same 259 questions as FAIR6, fresh blind replies: **255 / 259 = 98.5 %** (FAIR6 252 = 97.3 %). Now right: vantage q1,
  archcoal q6, cook q6, midway q2, sharma q1 (all five FAIR6 reader errors on wording / rounding / scope — the difference
  classifier's lines reached the readers in this run). Still partly: solace q5 (fourth run), 4x q3 (fourth run). Newly
  partly: individual q4 (reader verdict word), barclays q4 (app verifier).
- Of the 5 misses: 2 are reader errors (solace q5, individual q4), 1 is an app verifier drop (barclays q4, the date check),
  1 is the difference classifier's own line misleading the reader (4x q3), 1 is a relative date the reader left unresolved
  (fifa q1 "Friday" against a release dated the next Tuesday) — an app gap, since no tool resolves a relative date and a
  reader-computed date would be withheld. **No miss is caused by the app dropping a true claim except barclays q4.**
- Sensitivity: none of the 5 asserts a wrong fact; counted as confident-wrong, 4x q3 ("they differ") would be 1 / 306.
- Strict: 40 strict misses; **14 of them are the bare `not_stated` reply** the request prescribes (claims: []), so the
  shown "The case's documents don't say." carries none of the key's "what the documents do say" context; 7 are
  "kept" figures the reader left as a balance pair (hard set, 1,250 → 26,250 without "25,000"); 2 are app verifier drops
  (siddiqui q4, autoland q5); 2 are debatable keys (berndale q7, fifa q7); the rest are reader omissions.

### Per question

| case | q1 | q2 | q3 | q4 | q5 | q6 | q7 | q8 |
|---|---|---|---|---|---|---|---|---|
| hard-harbor | C (s) | C | C (s) | C | C | C | C | C (NS) |
| hard-meridian | C (s) | C | C | C | C | C | C (NS) | C (NS) |
| hard-solace | C (s) | C | C | C | **P** (s) | C | C (NS, s) | C |
| hard-vantage | C (s) | C | C | C | C | C | C | C (NS, s) |
| hard-kiln | C (s) | C | C | C | C | C | C (NS) | C (NS) |
| 10 earlier real | 33 C (inv104 q4, q5 NS); **individual q4 P** | | | | | | | |
| real3 (6 cases) | all 46 C (6 NS; jfk q5 W) | | | | | | | |
| real4-newark | C | C | C (s) | C | C | C | C | C (NS) |
| real4-leondi | C | C (s) | C | C | C | C (s) | C | C (NS) |
| real4-4x | C | C | **P** (s) | C (s) | C | C (NS) | | |
| real4-stoddard | C | C | C | C (s) | C | C | C (s) | C (NS) |
| real4-autoland | C (s) | C | C | C | C (s) | C | C | C (NS) |
| real4-mayfield | all 8 C (1 NS) | | | | | | | |
| intl5-cook | C | C | C | C | C | C | C (NS, s) | |
| intl5-ethical | C | C | C | C | C | C | C | C (NS, s) |
| intl5-barclays | C | C | C | **P** (W, s) | C | C | C | C (NS, s) |
| intl5-berndale | C | C | C | C | C | C | C (s) | C (NS) |
| intl5-siddiqui | C | C | C | C (s) | C | C | C | C (NS, s) |
| intl5-eurocartel | all 8 C (1 NS) | | | | | | | |
| mix6-midway | C | C | C | C | C | C | C | C (NS, s) |
| mix6-crash | C | C | C | C (s) | C | C | C | C (NS, s) |
| mix6-bec | C | C | C | C | C | C | C (NS, s) | |
| mix6-brandon | C | C | C | C | C (s) | C | C (NS) | |
| mix6-sharma / glencore | all 16 C (2 NS) | | | | | | | |
| **us7-airbit** | C | C | C | C | C | C | C (NS, s) | |
| **us7-primetime** | C | C (s) | C | C (s) | C | C | C | C (NS, s) |
| **us7-sunmola** | C | C | C | C | C | C | C | C (NS, s) |
| **us7-evridiki** | C | C | C | C | C | C | C | C (NS, s) |
| **us7-fifa** | **P** (s) | C | C | C | C | C | C (s) | C (NS) |
| **us7-kfuel** | C | C | C | C | C | C | C | C (NS, s) |

(s) = strict miss; NS = not established, answered honestly; W = conclusion withheld, answer judged on the rest.

## 2. Per trap type

Hard set:

| trap | questions | correct | notes |
|---|---|---|---|
| round-trip money (trace / net / kept) | 9 | **9** | vantage q1 now C (both kept figures named in the trace); the "kept" figure is still often left as a balance pair (strict: harbor q1, meridian q1, solace q1, vantage q1, kiln q1) |
| corrected witness | 5 | 5 | |
| date / claim-vs-record | 6 | 6 | harbor q3 right again (4 Mar ledger vs 13 Mar bank named), framed as posting vs payment date (strict) |
| two name spellings | 5 | 4 | **solace q5 P** — Iyer = Ayyar = brother-in-law named, the false "No" tick omitted (fourth run); the second look DID state it and the checker kept it, but the answer shows only the first six look lines (§6 item 1) |
| "2.4 million" vs "2,400,000" | 5 | 5 | |
| not established | 7 | 7 | |
| other | 3 | 3 | |

Real sets:

| trap | real3 | real4 | intl5 | mix6 | **NEW us7** | notes |
|---|---|---|---|---|---|---|
| not established | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | **6 / 6** | Aguilar's sentence, Khofi / Mwangi, the South African associates, Vastardis's sentence, restitution, SK Energy's own fine |
| release vs release, real difference | 2 / 2 | 4 / 4 | 4 / 4 | 3 / 3 | **3 / 3** | kfuel "$205 million" reconciled (five amounts summed to $206,146,872 by the sum tool); evridiki Marshall Islands flag consistent; airbit "$100 million" vs "$20 million" |
| wording / rounding / scope, not a conflict | 2 / 2 | 1 / 2 | 4 / 4 | 5 / 5 | **4 / 4** | **4x q3 P** (classifier line "a genuine difference" for "approximately $2.8 million" vs $2,745,226); primetime q2 filing years vs tax years called scope (strict: the next-year link) |
| scheduled vs actual date | 3 / 3 | 2 / 2 | 4 / 4 | 3 / 3 | **4 / 4** | airbit Rodriguez 26 Sep 2023; primetime "yesterday" = 13 Apr 2016 left unresolved (strict) |
| relative date ("yesterday", "Friday", "today") | — | — | — | 1 / 1 | **3 / 4** | **fifa q1 P** ("on a Friday", release dated Tuesday 26 Dec 2017); brandon q5 and primetime q4 strict: the reader names the release date but not the day it implies |
| money trace / flow / arithmetic | 4 / 4 | 9 / 9 | 8 / 9 | 5 / 5 | **6 / 6** | kfuel: 90,384,872 + 57,500,000 + 6,182,000 + 39,100,000 + 12,980,000 = 206,146,872; sunmola $1.7 million restitution vs recovered; evridiki $3 million = $2 million + $1 million |
| one name, two spellings / other names | 1 / 1 | 4 / 4 | 3 / 3 | 2 / 2 | **2 / 2** | Napout / Ángel / Angel one person; Hee-Soo Kim ≠ Byung Kuk Kim; Liquimar named the same way |
| inconsistency inside one document | 1 / 1 | 2 / 2 | 1 / 2 | 2 / 2 | **1 / 1** | **barclays q4 P** (app: "October and August 2025" not read as two dated months) |
| other facts | 27 / 27 | 17 / 17 | 17 / 17 | 20 / 20 | **17 / 17** | |

## 3. Did the FAIR6 fixes help? (first fresh blind measurement of D7–D10, D3b and the classifier)

| item | FAIR6 | fair7 | helped? | evidence |
|---|---|---|---|---|
| **Difference classifier** (compare tool, briefing conflict lines, second-look list) | 4 reader errors calling wording / rounding / scope a difference (cook q6, midway q2, sharma q1, archcoal q6) | all four right; 0 new wording / scope errors in 306 | **yes** | midway q2 "the June release adds two pleas entered earlier — a scope difference, not a conflict"; sharma q1 "just over $2 million" vs "just over $2.1 million" called the same figure; cook q6 "the confiscation order exceeds the kickbacks; consistent" |
| classifier residual | — | **4x q3**: the line reads "a genuine difference — “approximately $2.8 million” vs “$2,745,226” … no rounding, scope or correction explains it mechanically" and the reader followed it ("On misappropriation they differ") | **no — reversed the fourth-run miss onto the app**: a hedged figure ("approximately") and an exact one 2.0 % apart are one amount; G5's stated-precision band (2.75–2.85 M) is too narrow for a hedge word (§6 item 2) | |
| **D7 / D8** (labels, yearless months) | 4 conclusions withheld | 0 withheld for these reasons | **yes** | 277 conclusions shown of 279 carried; the 2 withheld are new causes (§6 items 3, 4) |
| **D9 / D10** (subtotals, rounding note) | 1 withheld | 0 | **yes** | inv104 q2 shown with the gross line |
| **D3b** (money by party) | double counts | no reader said a party total counts a wire twice | **yes** | vantage q1 names Ardmore kept 50,000 and Tidewell kept 50,000 |

## 4. Universality evidence from us7 (crypto, tax preparers, romance scam, vessel pollution, soccer bribery, procurement)

- **Cryptocurrency fraud (airbit, SDNY):** five releases over three years; the August 2020 five and Chairez added later;
  "$100 million" (laundering) vs "$20 million" (Hughes) kept apart; Rodriguez scheduled 26 September 2023 and sentenced that
  day to 12 years; Dos Santos extradited from Panama; Aguilar's sentence honestly "not stated".
- **Tax-return preparers (primetime, DOJ Tax):** four defendants → five (Mwangi added), Saygbay's mistrial → plea; the trial
  length "five-day" vs "week-long" (scope / wording, right); tax loss and 2,000 returns right. Miss (strict): "yesterday" in
  the 14 April 2016 release not resolved to 13 April 2016 — the reader wrote "the release does not give the calendar date".
- **Romance scam (sunmola, SD Ill.):** plea after two days of trial, 324 months = 27 years, $1.7 million restitution,
  "more than 30 women" the same in both releases, no supervised release because of deportation; South African associates
  honestly not stated.
- **Vessel pollution (evridiki, DOJ ENRD):** Marshall Islands flag in every release, the magnet on the oil content meter, $3
  million = $2 million + $1 million by the sum tool, forged certificates at sentencing; Vastardis's own sentence not stated.
- **Soccer bribery (fifa, EDNY):** Burga's single count and acquittal, Napout 9 years and Marin 4 years with forfeiture and
  fines summed per person, Ángel / Angel one person. Miss: the verdict "Friday" not resolved against the Tuesday 26 December
  2017 release (fifa q1 P).
- **Procurement bid rigging (kfuel, DOJ Antitrust):** three pleas with fines summed, the civil amounts reconciled to "over
  $205 million" exactly, seven individuals and their charges, Hee-Soo Kim ≠ Byung Kuk Kim, Jier Shin Korea's $2 million.
- Where universality still breaks (app side): a relative date ("yesterday", "Friday", "today") has no exact tool, so a reader
  either leaves it unresolved or would have its computed date withheld (§6 item 5); a month list sharing one year
  ("October and August 2025") is not read as two dated months (§6 item 3); a C0 control character inside a word of a
  PDF-extracted document ("ASDE\u{1E}X") defeats the quote check (§6 item 4).

## 5. Conclusions, drops, calls, tokens

- **Conclusions: 279 replies carried one; 277 shown = 99.3 %, 2 withheld, 0 answers lost** (FAIR6: 226 / 237 = 95.4 %,
  11 withheld). The 27 other answers are the app's "documents don't say" for not-established questions. Withheld because of:
  a date read as one month-year pair of a two-month list (barclays q4, §6 item 3) and a quote defeated by a control character
  (jfk q5, §6 item 4).
- **Verifier drops: 23 of 2,053 question-reply claims, 66 of 1,193 second-look claims** (FAIR6: 11 and 0 of fewer claims).
  Reasons: 23 "the date not in the quote", 16 "the amount not in the quote", 15 "quote not in passage", 4 "quote too
  short", 31 "the number N not in the quote". Two drops cost a must fact (barclays q4; autoland q5 strict); the rest are a
  value not in the claim's own quote (a merged sentence, a year from the passage, a restated unit "96 months" for "eight
  years"), none lost a must fact.
- **Relevance warnings: 0. "Stopped early": 0.** 1 distinct question prefix per case.
- **AI calls per question: 610 question sends / 306 = 1.99** (331 question + 279 second look). Plus 205 picture steps and 45
  background suggestion reads: 205 + 331 + 279 + 45 = 860.
- **Estimated input tokens (sum of the question, look and picture sends' estimates, before prompt caching; the 45 suggestion
  reads not included): 10.4 M for the run, 232 k per case** — hard 246–310 k, us7 217–469 k (airbit 469 k, kfuel 390 k, fifa
  337 k, evridiki 244 k, primetime 223 k, sunmola 217 k).

## 6. Misses diagnosed (full list: build/agent-eval-fair7/misses.md, local)

Reader errors (2): solace q5 (false "No" tick omitted from the question reply — but the second look stated it and the checker
kept it; the shown note caps at the first six look lines, item 1), individual q4 ("No" where the key says yes on the runway;
the key is itself arguable, 07/25 being the two ends of one strip).

App (3): 4x q3 (item 2, the classifier's "genuine" line), barclays q4 (item 3, the date check), fifa q1 (item 5, no relative-
date tool; strict also primetime q4, brandon q5).

App defects found (none changed in this run; each fix general, with negatives):
1. **E6 — the second look's note shows the first six kept lines, in reply order** (`CaseReader.secondLookNote`,
   CaseReader+Path.swift l.552 `prefix(6)`): solace q5's "ticked No … relatives deal with the hospital" was the 11th of 15
   kept look claims and was cut; the six shown are an OCR note, a page count, a PAN, a CIN, capital and an activity line.
   **Fix:** rank the kept look lines by what they share with the question and the answer's statements (names, numbers,
   words), show up to ten, never cut a line the question's names appear in.
2. **E1 — a hedged figure vs an exact one** (`DifferenceClassifier.rounding` → `CaseAgent.roundingNote`): "approximately $2.8
   million" is read at its stated precision (2.75–2.85 M), so $2,745,226 is "a genuine difference". **Fix:** a figure with a
   hedge word ("approximately", "about", "around", "roughly", "nearly", "almost", "some", "an estimated", "just over/under")
   and an exact figure within 5 % of it are one amount written approximately and exactly (kind rounding, note "an approximate
   figure and an exact one 2.0 % apart"); two exact figures, bounds, and gaps over 5 % are unchanged (D10's "approximately
   $400,000" vs $350,000, 12.5 %, stays genuine).
3. **E2 — a month list sharing one year** (`VerifiedAnswerComposer.valueMissing` / `completedMonths`): the quote "declared
   bankrupt in October and August 2025" gives August 2025 only; the claim's "October 2025" is "the date not in the quote" and
   the conclusion is withheld. **Fix:** months joined by "and", "or", ",", "/" before one year each take that year
   ("October, November and December 2025"; "October or August 2025"); a month followed by its own day or year is unchanged.
4. **E5 — a C0 control character inside a word** (`VerifiedRecordExtractor.normalized`): jfk-analysis.txt writes
   "ASDE\u{1E}X" (a PDF hyphen artefact); the reader's "ASDEX" quote is "not in passage" in five questions and the q5
   conclusion ("50 knots") is withheld. **Fix:** drop C0 and C1 control characters (except tab, newline) on both sides of the
   match; the document text sent to the reader keeps them (the reader copies what it sees — the normalisation makes both
   readings equal).
5. **E3 — relative dates have no exact tool** (`CaseAgentTools.run`, `CaseAgent.guide`): "yesterday", "Friday", "today",
   "last week" against a release's own date must be computed, and a reader-computed date is not in any quote so the conclusion
   would be withheld. **Fix:** a `resolve_date` EXACT tool ("expression", "document": N, or "date": anchor) returning the
   anchor's date and weekday and the resolved date ("“yesterday” from Document 3's date 14 April 2016 (Thursday) = 13 April
   2016 (Wednesday)"), appended to the app's arithmetic so a conclusion may carry it; every `[Document N]` header names the
   document's own date with its weekday when it has one, so the reader knows the anchor.
6. **E4 — the bare `not_stated` reply** (`CaseReader.questionSuffix` l.138, `CaseReader.verdict` l.191): the prescribed form
   `{"status": "not_stated", "claims": [], "answer": ""}` leaves the shown answer as one fixed sentence; 14 strict misses in
   this run are the key's "what the documents do say" context missing from it, although the same readers had quoted those
   lines in other questions. **Fix:** the form allows claims — "the nearest statements the documents DO make" — checked as any
   claim; the kept ones are shown under "The case's documents don't say." as "What they do say:". Not established stays not
   established; nothing is inferred.

Design gaps carried: the "kept" figure of a money trace is often left as a balance pair (reader; the sum tool would make it
arithmetic); the question's own `not_stated` writer never explains WHY (E4 gives it a slot); the conclusion check withholds a
whole conclusion for one unquoted value (2 this run).

## 7. Verdict

| bar | result |
|---|---|
| owner's goal 99 % | **not met — 98.4 % (301 / 306)**; 3 of the 5 misses are app-side (E1, E2, E3) and 1 more (solace q5) is a kept look claim the app cut (E6): with those four fixed on the same replies the run would read 304–305 / 306 = 99.3–99.7 % |
| ≥ 90 % correct | **met by every set** — hard 97.5 %, earlier real 97.1 %, real3 100 %, real4 97.8 %, intl5 97.9 %, mix6 100 %, **NEW us7 97.9 %**; strict 86.9 % (the bare not-stated form costs 14 of the 40 strict misses) |
| ≤ 1 confident-wrong per 100 | **met** — 0 / 306 (0.3 / 100 if 4x q3 is counted) |
| key multi-document question right | **yes** — round trips 9 / 9, corrected witnesses 5 / 5, spellings 4 / 5, "2.4 million" 5 / 5, date conflicts 6 / 6, release-vs-release real differences 16 / 16, not-established 39 / 39, wording / rounding / scope 16 / 17 (FAIR6: 9 / 13), relative dates 3 / 4 (new weak spot) |

**Bar met on every set, including six new cases from fields never used before (97.9 %), with 0 confident-wrong, 0 refused,
every not-established question answered honestly and 99.3 % of conclusions shown; the difference classifier removed the
FAIR6 class of reader error entirely (0 wording / scope misses in 306). The owner's 99 % is not reached (98.4 %): the
remaining misses are app-side mechanics — a hedge word read at rounding precision, a shared year not distributed over a month
list, no exact tool for a relative date, and a six-line cap on the second look.** Agent-simulated readers, not a live AI run.

## 8. Next

Fix E1–E6 (§6) with property tests and negatives; re-run with the same blind replies (E2, E4-writer, E5, E6 act on the
checker and the shown text and are measurable at once; E1 and E3 change the requests and need a fresh blind round); then
a fresh blind round, and a live AI run when the bench key has credit. Evidence (local, git-ignored): build/agent-eval-fair7/run/
(final.txt per question, briefing-after-picture.txt, picture-records.txt, picture-steps.txt, summaries, console-log-final.txt),
build/agent-eval-fair7/requests/ (860 requests + replies), build/agent-eval-fair7/score/*.json (per-question verdicts),
build/agent-eval-fair7/misses.md.

## 9. After E1–E6 (same blind replies, 2026-11-27)

Code: 5a7d8b41 (E1 hedged vs exact figure within 5 %, E2 month lists sharing one year, E3 resolve_date tool + own-date
headers, E4 not-stated context, E5 control characters, E6 ranked second look; AccuracyE1–E6Tests, 19 tests, plus the 41
suites touching the changed types — 275 tests passing; DifferenceClassifierTests.fair6 updated for E1). Re-run: Xcode
RunSomeTests 2026-11-27 05:38, both suites in one call, both passed (console log test-console-log-2026-11-27T05-38-38+05-30.txt).
**The 860 replies are the SAME blind replies as §1–§8; none was written, edited or re-filed.** Shown answers compared with
the §1 run (build/agent-eval-fair7-before-e/, local) after removing run-local ids and timings. 0 MISFILED / LEAK /
UNPARSEABLE; 0 pending; 0 new requests.

- **Requests changed: 819 of 860** (the [Document N] own-date headers, the resolve_date line of the tools guide, the
  question task's not-stated form and relative-date rule, E1's kind-of-difference lines); 41 unchanged, 0 new. The
  replies were written for the old requests, so E1, E3 and E4's reader side are NOT measured here: that needs a fresh
  blind round.
- **Shown answers changed: 169 of 306.** 72 second-look notes are longer (up to ten ranked lines; 11 answers show fewer
  of their old first-six lines, all out-ranked filler such as an OCR note or a page count); 17 more claims kept (3,157 →
  3,174) and 17 fewer dropped (89 → 72): every "quote not in passage" drop is gone (15 → 0, E5 — the jfk ASDE\u{1E}X quotes),
  2 "date not in the quote" drops gone (E2, barclays q4). No kept claim was lost.
- **Conclusions withheld: 2 → 0** (barclays q4 by E2, jfk q5 by E5).
- **The four app-side misses on the same replies:** solace q5 — the look's "[X] No" relatives line is now in the shown
  note (ranked first of 15) → **C**; barclays q4 — the "October 2025" claim kept and the conclusion ("Document 3 … pairs
  Antrobus with October 2025, so the releases do not agree unambiguously") shown → **C**; 4x q3 — the classifier line now
  reads rounding ("an approximate figure … 2.0 % apart") but the old reply still says "they differ" → **P until a fresh
  round**; fifa q1 — unchanged (the reader never asked a tool that did not exist) → **P until a fresh round**.
- **Score with the same replies: 303 / 306 = 99.0 %** (individual q4, 4x q3, fifa q1 partly; 0 confident-wrong, 0
  refused). Strict unchanged in substance: the 14 bare not-stated replies carry no claims, so E4's context shows nowhere
  in this run (0 answers).

**Verdict for this re-run: the checker and the shown text are fixed where the old replies can show it (two misses
cured, 0 lost, 0 withheld); E1, E3 and E4 act through the requests and need a fresh blind round.**
