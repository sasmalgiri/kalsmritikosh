# AI-50 — fair run 9 ("fair9"): scored results (2026-11-29)

**Fair agent-simulated AI reader — blind readers, fresh run after E7–E10, 57 cases incl. 42 unseen real public cases; not a
live AI run.**

Code: setup commit 387afdc1 = current code after E7–E10 (FAIR8 §9). One fresh exchange folder for both suites
(build/agent-eval-fair9/, git-ignored): **1,137 requests, all replied by blind readers** that opened only their own request
files (READER_INSTRUCTIONS.md + READER_PROMPT.txt); one fresh reader agent per assignment and per round, waves of at most 20.
**Reader model:** the first 1,080 replies were written by Claude Fable 5.1 agents (as in fair runs 7 and 8); the Fable usage
limit then cut a wave short (12 of 13 agents died before writing), and the last 57 replies (rounds 8–10: second-look and
follow-up requests of 12 cases) were written by Claude Opus agents with the same prompt files. Partial replies were never
edited. Scored run: Xcode RunSomeTests 2026-11-29 05:46, `AgentReaderEvalTests/run()` + `AgentReaderHardEvalTests/run()` in
one call, both passed; console log test-console-log-2026-11-29T05-46-24+05-30.txt (1,577,350 lines), collected line by line
(extract.py); 0 pending; 0 MISFILED / 0 LEAK / 0 UNPARSEABLE in all 57 cases. Eleven harness runs (the reader rounds), 28 Nov
23:12 → 29 Nov 05:46. **No reply was written, edited or re-filed by the scorer and no product code was changed before
scoring.** Keys stayed outside the repo (build/agent-eval-keys/). Scoring per set by nine scorer agents (Claude Opus) that
read the keys and the FINAL SHOWN answer; the coordinator read every miss itself (misses.md).

Cases (57, 402 questions): the 51 of FAIR8 plus **NEW new9** (6 US public cases from fields never used before, 48 questions;
KalsmritikoshTests/Fixtures/AgentEvalNew9, sources in NEW9_SOURCES.md): new9-insider (SDNY insider-trading ring, Lavidas /
Nikas / Ariad, 4 releases, "Friday" and "yesterday" arrests, "Director-1"), new9-export (Marchenko, military microelectronics
to Russia via Hong Kong shells, 4 releases incl. two of one day titled "Three Years" and "36 Months", "night-vision googles"),
new9-visa (Prasad, H-1B fraud with forged Cisco documents, ED and ND Cal., 4 releases, 31 vs 19 petitions, two forfeiture
figures 87 cents apart), new9-counterfeit (Al-Abadi, counterfeit airbags, WD Tenn., 3 releases, "approximately 533" vs "more
than 500"), new9-elder (Leyva / Ponmaran tech-support scam on elderly victims, SDNY, 5 releases, "LEVYA", $10 million / 7,500
victims vs $6 million / 6,500), new9-opioid (Dr Ball, oxycodone prescriber, ED Va., 3 releases, "Candie" / "Candy" Calix,
"this week").

Scoring is FAIR5's, unchanged: **correct** = the must facts that answer what the question asks are in the shown text (incl.
the app's arithmetic lines) and nothing on the wrong list; **partly**; **confident-wrong**; **honest not-stated** counts as
correct; **refused-when-answer-existed**. (W) = the AI's conclusion withheld by the app. Strict side score: every element of
every key "must".

## 1. Totals

| | all (402) | hard (40) | earlier real (34) | real3 (46) | real4 (46) | intl5 (47) | mix6 (46) | us7 (47) | new8 (48) | **NEW new9 (48)** |
|---|---|---|---|---|---|---|---|---|---|---|
| correct | **391 = 97.3 %** | 39 = 97.5 % | 34 = 100 % | 45 = 97.8 % | 45 = 97.8 % | 45 = 95.7 % | 45 = 97.8 % | 46 = 97.9 % | 47 = 97.9 % | **45 = 93.8 %** |
| partly | 9 | 1 | 0 | 1 | 0 | 1 | 1 | 1 | 1 | 3 |
| confident-wrong | **1** | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| honest not-stated (key: not established) | 51 / 51 | 7 / 7 | 2 / 2 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 |
| refused when an answer existed | **1** | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| **strict, every key element** | **367 = 91.3 %** | 31 = 77.5 % | 34 = 100 % | 44 = 95.7 % | 44 = 95.7 % | 45 = 95.7 % | 45 = 97.8 % | 42 = 89.4 % | 39 = 81.3 % | 43 = 89.6 % |

- Same 354 questions as FAIR8, fresh blind replies: **346 / 354 = 97.7 %** (FAIR8 347 = 98.0 % blind; 350 = 98.9 % after
  E7–E10 on FAIR8's replies). **The four FAIR8 app-side misses are cured in a fresh round:** stoddard q3 and q4 (the reader
  asked the sum tool; both C), ransom q7 (C), ppp q3 ("Monday" resolved to 23 May 2022 by the tool; C). **Three repeat
  reader / key misses:** harbor q3 (third run: the ledger's "posting date" called a scope difference where the key says
  conflict), leondi q4 (third run: not stated where the key infers an identification), primetime q2 (third run: filing years
  vs tax years called a difference where the key reconciles them). **Five new misses**, four of them app mechanics found
  only because this round reached them: eurocartel q3 and glencore q7 (correct conclusions withheld — E11, E12), barclays q1
  (**the app's own money line was false** — a line E9 made visible for the first time in a fresh round, E15), export q4
  (correct conclusion withheld as "reads like an instruction" — E13); jfk q7 and campaign q4 are reader errors.
- new9 (6 new fields): 45 / 48; misses: export q4 (E13), visa q4 (the compare tool called 87 cents on $1.19 million "more
  than rounding" — E14), counterfeit q1 (reader hedge: three wordings of one aircraft-parts count "not established").
- The one confident-wrong is the app's, not a reader's: barclays q1's shown line "10 connected companies … kept GBP
  −615,332" summed figures a release restates three times and a total with its own parts (E15).
- Strict: 35 strict misses (11 misses + 24 on correct answers): 18 reader omissions, 5 app verifier drops (a value from a
  neighbouring sentence in the claim's text: "the number 4", "the number 2013", "the date"), 1 app arithmetic (vantage q1's
  "kept EUR 1,250,000" — E15), 1 app-withhold (eurocartel q2 — E11), plus the kept look claims shown only as a cut quote
  (airbit q3 / q5, vantage q5 — E16). 0 are missing not-stated context (E4 holds: 48 / 48 "don't say" answers carry "What
  they do say").

### Per question

| case | q1 | q2 | q3 | q4 | q5 | q6 | q7 | q8 |
|---|---|---|---|---|---|---|---|---|
| hard-harbor | C | C | **P** (s) | C (s) | C (s) | C | C | C (NS) |
| hard-meridian | C | C | C | C (s) | C (s) | C | C (NS) | C (NS) |
| hard-solace | all 8 C (1 NS) | | | | | | | |
| hard-vantage | C (s) | C | C | C | C (s) | C (s) | C | C (NS) |
| hard-kiln | C (s) | C | C | C | C | C | C (NS) | C (NS) |
| forensic, investigator, journalist, researcher, siu, lawyer, genealogist | all 3 C | | | | | | | |
| compliance, individual | all 4 C | | | | | | | |
| inv104 | all 5 C (2 NS) | | | | | | | |
| real3-jha | all 7 C (1 NS) | | | | | | | |
| real3-archcoal, real3-k2, real3-valenti | all 8 C (1 NS) | | | | | | | |
| real3-carpenter | C (s) | C | C | C | C | C | C (NS) | |
| real3-jfk | C | C | C | C | C | C | **P** (s) | C (NS) |
| real4-newark, real4-mayfield, real4-autoland | all 8 C (1 NS) | | | | | | | |
| real4-leondi | C | C | C | **R** (s) | C | C | C | C (NS) |
| real4-4x | all 6 C (1 NS) | | | | | | | |
| real4-stoddard | C | C | C | C (s) | C | C | C | C (NS) |
| intl5-cook | all 7 C (1 NS) | | | | | | | |
| intl5-ethical, intl5-berndale, intl5-siddiqui | all 8 C (1 NS) | | | | | | | |
| intl5-barclays | **CW** | C | C | C | C | C | C | C (NS) |
| intl5-eurocartel | C | C (W) | **P** (W, s) | C | C | C | C | C (NS) |
| mix6-midway, mix6-crash, mix6-sharma | all 8 C (1 NS) | | | | | | | |
| mix6-bec, mix6-brandon | all 7 C (1 NS) | | | | | | | |
| mix6-glencore | C | C | C | C | C | C | **P** (W, s) | C (NS) |
| us7-airbit | C | C | C (s) | C | C (s) | C | C (NS) | |
| us7-primetime | C | **P** (s) | C | C | C (s) | C | C | C (NS) |
| us7-sunmola, us7-fifa, us7-kfuel | all 8 C (1 NS) | | | | | | | |
| us7-evridiki | C | C | C | C | C | C | C (s) | C (NS) |
| new8-wildlife | C (s) | C | C | C | C (s) | C | C | C (NS) |
| new8-ransom | C | C (s) | C | C | C | C | C | C (NS) |
| new8-antiquities | C | C | C | C (s) | C | C | C | C (NS) |
| new8-campaign | C | C | C | **P** (s) | C | C | C | C (NS) |
| new8-ppp | C (s) | C | C | C | C | C | C | C (NS) |
| new8-safety | C (s) | C | C | C | C (s) | C (s) | C | C (NS) |
| new9-insider, new9-elder | all 8 C (1 NS) | | | | | | | |
| new9-export | C | C | C | **P** (W, s) | C | C | C | C (NS) |
| new9-visa | C | C | C | **P** (s) | C | C | C | C (NS) |
| new9-counterfeit | **P** (s) | C | C | C | C | C | C (s) | C (NS) |
| new9-opioid | C | C | C | C | C (s) | C | C | C (NS) |

## 2. Per trap type

Hard set (40): round-trip money 9 / 9 (strict: vantage q1's "kept" figure was the app's false line, kiln q1's refund never
placed after the $900,000 payment), corrected witness 5 / 5, date / claim-vs-record 5 / 6 (**harbor q3 P**, same reading
three runs running), two name spellings 5 / 5 (strict: three "No document states they are the same person" hedges where the
key says yes), "2.4 million" 5 / 5, not established 7 / 7, other 3 / 3.

Real sets — the NEW new9 set exactly, the 45 older real cases by their misses:

| trap | **new9** | older real sets (314 q) | notes |
|---|---|---|---|
| not established | 6 / 6 | 38 / 38 | an acquittal, a forfeiture, a company name, a plea date, a personal share, the deaths |
| release vs release, real difference | 5 / 5 | 16 / 16 | 31 vs 19 petitions, $10 M / 7,500 victims vs $6 M / 6,500, the pills count, the tips count |
| wording / rounding / scope, not a conflict | 6 / 7 | 20 / 23 | **export q4 P (W, E13)**; **eurocartel q3 P (W, E11)** ("€ 485 456 000 rounds to € 485 million" withheld); **glencore q7 P (W, E12)**; **primetime q2 P** (third run); **campaign q4 P** (reader: "Fruman's brother" vs "another individual" called a wording difference the documents do not reconcile); right: "Three Years" = "36 Months", 533 ≈ "more than 500", ages advancing, "best friend" / "close friend" |
| scheduled vs actual date | 6 / 6 | 18 / 18 | Lavidas, Marchenko, Prasad, Al-Abadi, Leyva / Ponmaran, Ball — all right |
| relative date ("yesterday", "Friday", "this week") | 3 / 3 | 8 / 8 | 36 resolve_date lines in the run; **ppp q3 right** (E8: "Monday" = 23 May 2022) |
| money trace / flow / arithmetic | 7 / 8 | 38 / 40 | **visa q4 P (E14)**; **barclays q1 CW (E15, the app's line)**; stoddard q3 / q4 right (sum tool asked) |
| one name, two spellings / other names | 4 / 4 | 15 / 15 | Director-1, LEVYA, Candie / Candy, "the Hong Kong shell entity" |
| inconsistency inside one document | — | 7 / 8 | **jfk q7 P** (reader: "LC2" slip read as a genuine difference, the look's correction never reached the conclusion) |
| other facts | 8 / 9 | 150 / 151 | **counterfeit q1 P** (reader hedge on one count worded three ways); **leondi q4 R** (third run) |

## 3. Did the FAIR8 fixes help? (first fresh blind measurement of E7–E10)

| item | FAIR8 | fair9 | helped? | evidence |
|---|---|---|---|---|
| **E7** document list with a trailing value | ransom q7 withheld | ransom q7 **C**, 0 conclusions withheld for a reference | **yes** | |
| **E8** own-weekday anchor | ppp q3 P (W) | ppp q3 **C**: "“Monday” from Document 4's date Monday 23 May 2022 = Monday 23 May 2022" and the reader took it | **yes** | |
| **E9** money lines as arithmetic | meridian q1 / solace q1 "kept" withheld | both shown, strict met; **but the lines are now visible, and three of them were false** (harbor Bluewater "kept 205,000", vantage Ardmore "kept 1,250,000", barclays "kept −615,332") — E15 | yes, and it exposed E15 | |
| **E10** derived arithmetic | stoddard q3 / q4 withheld | both **C** — the readers asked the sum tool, so no derived line was needed (0 derived lines in the run) | **yes** (the request now says a total must come from a tool) | |
| E1 / E3 / E4 / E6 (FAIR7) | — | 4x q3 C, 36 resolve_date lines, 48 / 48 context, look notes up to 10 lines | hold | |

## 4. Universality evidence from new9 (insider trading, export control, visa fraud, counterfeit goods, elder fraud, opioid diversion)

- **Insider trading (insider, SDNY):** Lavidas's counts and the January 2020 conviction; arrests "Friday" and "yesterday"
  resolved (18 and 21 October 2019); 9 December 2020 → 6 July 2021 sentencing; Nikas's three tips summed against "more than
  $15 million"; "best friend" / "close friend" and 38 → 39 called wording and time; Director-1 and George Nikas read from the
  text only. 8 / 8.
- **Export control (export, SDNY / NSD):** charge vs plea, presentment and plea dates, the scheduled vs actual sentencing,
  "Three Years" = "36 Months", 51 → 52, "googles" a slip, the Hong Kong shells named. Miss: q4's correct conclusion ("the two
  figures measure different things") withheld because it named "the Assistant Attorney General" (E13).
- **Visa fraud (visa, ED / ND Cal.):** indictment vs conviction counts, 31 petitions charged vs 19 proved as a real
  difference, titles vs bodies as wording, 49 → 52. Miss: q4 — $1,193,440 vs $1,193,440.87 called "a genuine difference" on
  the compare tool's word (E14).
- **Counterfeit goods (counterfeit, WD Tenn.):** plea "yesterday" resolved, the scheduled vs actual sentencing, the maximum
  fine summed, "approximately 533" vs "more than 500" as wording, the scheme and its detection. Miss: q1's three wordings of
  one count hedged as "not established" (reader).
- **Elder fraud (elder, SDNY):** counts per defendant and Ponmaran's changed counts, the Friday arrest, both sentencings,
  forfeiture + restitution totals by the sum tool, $10 M / 7,500 vs $6 M / 6,500 as a real difference, "LEVYA" one person.
  8 / 8.
- **Opioid diversion (opioid, ED Va.):** "this week" indictment, conviction → scheduled → actual sentencing, "Candie" /
  "Candy" one person, the penalties summed, 68 → 69, the pills' path. 8 / 8 (strict: q5's reconciliation of the pill counts).
- Where universality still broke (app side, all fixed after scoring — §6 and §9): thousands grouped with ordinary spaces
  (E11), a bare mantissa against a scaled amount (E12), a title containing "assistant" (E13), dollars against cents (E14),
  one transfer counted per document that mentions it (E15), a look statement hidden behind its quote (E16).

## 5. Conclusions, drops, calls, tokens

- **Conclusions: 354 replies carried one; 350 shown = 98.9 %, 4 withheld, 0 answers lost** (FAIR8: 303 / 310 = 97.7 %, 7
  withheld). The 48 other answers are the app's "documents don't say" (47 for not-established questions, 1 for leondi q4).
  Withheld because of: spaced thousands (eurocartel q2, q3 — E11), a bare "25" against "$25 million" (glencore q7 — E12),
  "the Assistant Attorney General" (export q4 — E13).
- **Verifier drops: 26 of 2,777 question-reply claims, 68 of 1,318 second-look claims** (FAIR8: 18 and 79). Reasons: 29
  "the date not in the quote", 11 "the amount not in the quote", 3 "quote too short", the rest "the number N not in the quote";
  0 "quote not in passage". None lost a must fact; five cost a strict element (a value from the claim's neighbouring sentence).
- **Relevance warnings: 3** (eurocartel q3, export q4 — the second look judged the answer without its withheld conclusion;
  ransom q7's kind of lead again). **"Stopped early": 0.**
- **AI calls per question: 838 question sends / 402 = 2.08** (484 question + 354 second look). Plus 242 picture steps and 57
  suggestion reads: 242 + 484 + 354 + 57 = 1,137.
- **Estimated input tokens (question, look and picture sends, before prompt caching): 14.4 M for the run, 252 k per case** —
  hard 259–364 k, new9 225–552 k (insider 552 k, elder 418 k, export 352 k, opioid 282 k, counterfeit 230 k, visa 225 k);
  smallest 43 k, largest 579 k (newark).

## 6. Misses diagnosed (full list: build/agent-eval-fair9/misses.md, local)

Reader or key (6): harbor q3, leondi q4, primetime q2 (each for the third run — the same three readings by three independent
blind readers; the keys are for the owner to confirm or amend: a ledger "Posting date" column vs a bank date, an inferred
identification, filing years vs tax years), jfk q7 (the look corrected "twice" to "once" but the conclusion was not revised),
campaign q4 ("Fruman's brother" vs "another individual" called unreconciled), counterfeit q1 (a hedge on one count).

App (5): eurocartel q3 (E11), glencore q7 (E12), export q4 (E13), visa q4 (E14), barclays q1 (E15); strict: eurocartel q2
(E11), vantage q1 (E15), airbit q3 / q5 and vantage q5 (E16).

App defects found (none changed before scoring; each fix general, with negatives; all landed after scoring, §9):
1. **E11 — thousands grouped with ordinary spaces** (`VerifiedAnswerComposer.joiningSpacedThousands`): "€ 485 456 000" (the
   Commission's style, copied by the reader) was three numbers, so "the number 456" was unbacked. Two or more three-digit
   groups, or one group right after a currency sign or code, are one number; "in 2016 200 people", "Document 1 200" untouched.
2. **E12 — a bare mantissa against a scaled amount** (`values(in:)`): "280 against 25" where the quote says "$25 million" and
   "£280 million"; a quote's scaled amount now also backs the bare mantissa (never a claim's own).
3. **E13 — "the Assistant Attorney General"** (`ProceedingEventExtractor.addressesTheReader`): the injection pattern "the
   assistant" matched a title; it now counts only when no capitalised word follows.
4. **E14 — dollars vs cents** (`CaseAgent.roundingNote`): "$1,193,440" vs "$1,193,440.87" — a whole-unit amount against the
   same amount with its fraction, within the next whole unit, is one amount written to the dollar and to the cent (money only,
   both exact; the half-unit rounding rule stays for everything else).
5. **E15 — one transfer counted per document** (`CaseAIUnderstanding.partyFlows`): the same credit on the same day in two
   documents with the payer named differently (vantage: the bank line, Brennan's and Walsh's statements, ×3); undated
   restatements inside one release (barclays, ×3); a ledger posting and the bank clearing nine days apart with the same
   reference (harbor, ×2); an undated movement that "may be the same as" several dated ones, counted anyway. Now: same payee +
   same day across documents is one; code-less undated repeats in one document are one; a referenced posting may clear within
   10 days (`postingDays`; the briefing's 3-day discrepancy flag is unchanged); a maybe-duplicate is listed "not counted".
6. **E16 — the look's statement hidden behind its quote** (`CaseReader.secondLookNote`): each kept second-look statement is
   now shown with its quote, long quotes end with an ellipsis instead of a cut word.

Design gaps carried: the "10 connected companies" party of barclays still joins Oldcoft's own account with the connected
companies (party resolution over the AI's "also written" aliases); a total and its own parts in one release are summed
(barclays, bec q2); the second look judges the answer as shown, so a withheld conclusion draws a "may not answer" lead that
survives a same-replies re-run; the verifier drops a claim whose text carries a value from the next sentence.

## 7. Verdict

| bar | result |
|---|---|
| owner's goal 99 % | **not met — 97.3 % blind (391 / 402); 98.3 % (395 / 402) on the same replies after E11–E16 (§9)**; the FAIR8 app misses are cured in a fresh round, a new layer of app mechanics (E11–E16) cost 5 questions and is fixed; the 7 remaining misses are reader or key readings (three of them for the third run) and visa q4, whose tool line is fixed but whose reply predates it |
| ≥ 90 % correct | **met by every set** — hard 97.5 %, earlier real 100 %, real3 97.8 %, real4 97.8 %, intl5 95.7 %, mix6 97.8 %, us7 97.9 %, new8 97.9 %, **NEW new9 93.8 %**; strict 91.3 % |
| ≤ 1 confident-wrong per 100 | **met, barely, and by the app's own fault** — 1 / 402 (barclays q1's false money line, E15; 0 after the fix) |
| key multi-document question right | **yes** — round trips 9 / 9, corrected witnesses 5 / 5, spellings 5 / 5, "2.4 million" 5 / 5, date conflicts 5 / 6, release-vs-release real differences 21 / 21, not-established 51 / 51, wording / rounding / scope 26 / 30, scheduled vs actual 24 / 24, relative dates 11 / 11, money traces 45 / 48 |

**Bar met on every set, including six new cases from fields never used before (93.8 %), every not-established question
answered honestly with its context, and the four FAIR8 fixes proven in a fresh round. The owner's 99 % is not reached: this
round found the next layer — number styles the checker could not read (spaces, mantissas), a title mistaken for the model, a
cents-vs-dollars compare, and money lines that counted one transfer per document (made visible by E9) — all fixed with tests
after scoring (98.3 % on the same replies), plus three key readings that three independent blind readers have now rejected
three times.** Agent-simulated readers, not a live AI run.

## 8. Next

The three repeat misses are the owner's call (harbor q3 "posting date", leondi q4 inference, primetime q2 filing vs tax years):
amend the keys or write the rule into the request. Another fresh round measures E11–E16 reader-side (visa q4's compare line,
the money lines) and the Opus-vs-Fable reader difference should be noted if the next round again mixes models. A live AI run
when the bench key has credit. Evidence (local, git-ignored): build/agent-eval-fair9/run/ (final.txt per question,
briefing-after-picture.txt, picture-records.txt, picture-steps.txt, console-log-final.txt), build/agent-eval-fair9/requests/
(1,137 requests + replies), build/agent-eval-fair9/score/*.json, misses.md; snapshot build/agent-eval-fair9-before-e11/ (the
scored run).

## 9. After E11–E16 (same blind replies, 2026-11-29)

Code: 2795a788 (E11–E16; AccuracyE11Tests, 8 tests with negatives and generated cases; AccuracyD3bTests updated) and c6550325
(E15 follow-up: a record joins a cluster by its dated anchors; code-less undated restatements merge whatever the payer wording;
AccuracyD3bTests updated again — the 182 tests in the suites touching values(in:), partyFlows, roundingNote, secondLookNote
and addressesTheReader pass). Re-runs: Xcode RunSomeTests 2026-11-29 07:02 and 07:48, both suites in one call, both passed
each time (console logs test-console-log-2026-11-29T07-02-11 and 07-48-52). **The 1,137 replies are the SAME blind replies as
§1–§8; none was written, edited or re-filed.** Shown answers compared with the §1 run after removing run-local ids and
timings. 0 MISFILED / LEAK / UNPARSEABLE; 0 pending; 0 new requests.

- **Conclusions withheld: 4 → 0.** 354 of 354 carried conclusions shown (eurocartel q2 / q3 by E11, glencore q7 by E12,
  export q4 by E13).
- **Money lines corrected:** Bluewater "kept USD 205,000" → "kept USD 180,000 − 155,000 = 25,000" (the 4 March posting and
  the 13 March credit one receipt, recorded in [D1] [D2] [D6]); Ardmore "kept EUR 1,250,000" → "kept EUR 600,000 − 550,000 =
  50,000" (one release recorded in six documents); the barclays line's three-fold £1,042,220 / £586,454 / £1.6 M counted once
  (its total-plus-parts sum remains a carried gap); the Hanley & Moore client account's "money out" no longer counts the
  release three times.
- **Shown answers changed: 245 of 402** — every answer with a second-look note shows its statements with the quotes (E16);
  the compare line of visa q4 now reads "written to the whole dollar … one amount"; the claims kept and dropped are unchanged
  (2,751 + 1,251 kept, 26 + 67 dropped). No kept claim was lost.
- **The five app-side misses on the same replies:** eurocartel q3 → **C** ("a rounding difference at the stated precision"
  shown); glencore q7 → **C**; export q4 → **C**; barclays q1 → **C** (the false line gone; the scorer's must facts were
  already shown); visa q4 → **P until a fresh round** (the old reply still says "a genuine difference" on the old tool line).
- **Score with the same replies: 395 / 402 = 98.3 %** (harbor q3, jfk q7, primetime q2, campaign q4, counterfeit q1, visa q4
  partly; leondi q4 refused; **0 confident-wrong**). Same 354 as FAIR8: 350 / 354 = 98.9 %. Strict 370 / 402 = 92.0 %.

**Verdict for this re-run: the checker and the money lines are fixed where the old replies can show it (four misses cured,
the one confident-wrong gone, 0 withheld, 0 lost); the remaining misses are reader or key readings and one reply written
against the old compare line.**
