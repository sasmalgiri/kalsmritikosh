# AI-50 — fair run 8 ("fair8"): scored results (2026-11-28)

**Fair agent-simulated AI reader — blind readers, fresh run after E1–E6, 51 cases incl. 36 unseen real public cases; not a
live AI run.**

Code: setup commit 152453e5 = current code after E1–E6 (FAIR7 §9). One fresh exchange folder for both suites
(build/agent-eval-fair8/, git-ignored): **1,000 requests, all replied by blind readers** that opened only their own request
files (READER_INSTRUCTIONS.md + READER_PROMPT.txt); every request was new for its reader — one fresh reader agent per
assignment and per round, so no reader saw a case's earlier requests or any other case. Readers ran in waves of at most 20
agents; one wave was cut short by a provider rate limit (HTTP 429) and its unanswered requests were regrouped for the next
wave, partial replies kept as written. Scored run: Xcode RunSomeTests 2026-11-28 20:10, `AgentReaderEvalTests/run()` +
`AgentReaderHardEvalTests/run()` in one call, both passed; console log test-console-log-2026-11-28T20-10-34+05-30.txt
(1,445,848 lines), collected line by line (extract.py); 0 pending; 0 MISFILED / 0 LEAK / 0 UNPARSEABLE in all 51 cases. Ten
harness runs in all (the reader rounds), 27 Nov 06:37 → 28 Nov 20:10. **No reply was written, edited or re-filed by the
scorer and no product code was changed before scoring.** Keys stayed outside the repo (build/agent-eval-keys/, git-ignored;
never committed). Scoring was done per set by eight scorer agents that read the keys and the FINAL SHOWN answer
(run/<case>/qN/final.txt: conclusion, checked statements, the app's arithmetic, "Also worth checking", NOTES); the
coordinator read every miss and strict miss itself (misses.md).

Cases (51, 354 questions): hard (5 fictional, 40 q), earlier real (10, 34 q), real3 (6, 46 q), real4 (6, 46 q), intl5 (6,
47 q), mix6 (6, 46 q), us7 (6, 47 q) as in FAIR7, plus **NEW new8** (6 US public cases from fields never used before, 48
questions; KalsmritikoshTests/Fixtures/AgentEvalNew8, sources in NEW8_SOURCES.md): new8-wildlife (SDNY, rhinoceros horn and
ivory trafficking, 5 releases, five defendants over four years, "expelled" vs "deported"), new8-ransom (DOJ OPA, Sodinokibi/
REvil ransomware, 3 releases, Kaseya attack, extradition from Poland, "Vasinksyi"), new8-antiquities (SDNY, Park Avenue art
fraud, 3 releases, scheduled vs actual sentencing, four money figures), new8-campaign (SDNY, straw and foreign donors, 4
releases, two $500,000 wires = $1 million, "Corriea", Foreign National-1 = Muraviev), new8-ppp (ND Okla., Paycheck Protection
Program fraud, 4 releases, "Thursday" / "Monday" against release dates, "Ab0veAll" with a digit zero, "Olusolo"), new8-safety
(DOJ Civil Division, Peanut Corporation of America salmonella outbreak, 4 releases, 76 vs 68 counts, 336 months = 28 years,
"Steward Parnell").

Scoring is FAIR5's, unchanged: **correct** = the must facts that answer what the question asks are in the shown text (incl.
the app's arithmetic lines) and nothing on the wrong list; **partly**; **confident-wrong**; **honest not-stated** counts as
correct; **refused-when-answer-existed**. (W) = the AI's conclusion withheld by the app. Strict side score: every element of
every key "must".

## 1. Totals

| | all (354) | hard (40) | earlier real (34) | real3 (46) | real4 (46) | intl5 (47) | mix6 (46) | us7 (47) | **NEW new8 (48)** |
|---|---|---|---|---|---|---|---|---|---|
| correct | **347 = 98.0 %** | 39 = 97.5 % | 34 = 100 % | 46 = 100 % | 43 = 93.5 % | 47 = 100 % | 46 = 100 % | 46 = 97.9 % | **46 = 95.8 %** |
| partly | 6 | 1 | 0 | 0 | 2 | 0 | 0 | 1 | 2 |
| confident-wrong | **0** | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| honest not-stated (key: not established) | 45 / 45 | 7 / 7 | 2 / 2 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 |
| refused when an answer existed | **1** | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| **strict, every key element** | **328 = 92.7 %** | 32 = 80.0 % | 34 = 100 % | 45 = 97.8 % | 36 = 78.3 % | 47 = 100 % | 46 = 100 % | 45 = 95.7 % | 43 = 89.6 % |

- Same 306 questions as FAIR7, fresh blind replies: **301 / 306 = 98.4 %** (FAIR7 301 = 98.4 %; FAIR7 §9 same-replies
  re-run 303 = 99.0 %). Now right: solace q5 (fifth run, the E6 ranked second look showed the "[X] No" line), 4x q3 (fifth
  run, E1: "within rounding"), fifa q1 (E3: "Friday" resolved to 22 December 2017), individual q4, barclays q4. Newly
  partly / refused: harbor q3 (reader verdict word, fourth time right before), leondi q4 (reader: not stated where the key
  infers an identification), stoddard q3 and q4 (the reader's totals withheld — §6 E10), primetime q2 (reader verdict word;
  strict in FAIR7, partly here).
- Of the 7 misses: 3 are reader errors or key-debatable (harbor q3, leondi q4, primetime q2), 4 are app-side mechanics —
  stoddard q3 / q4 (a total the reader computed but did not ask the sum tool for, E10), ransom q7 ("Documents 1 and 2 and 24"
  read as a document reference, E7), ppp q3 (a bare weekday on the release's own weekday resolved to the week before, E8, and
  the reader hedged). **No miss asserts a wrong fact.**
- Strict: 26 strict misses (7 misses + 19 on correct answers): 15 reader omissions (nationalities, a date per stage, "fifth
  and final"), 2 app-withholds (meridian q1, solace q1 — the "kept" figure from the question's own money lines, E9), 1 app
  verifier (kiln q1), 1 key (fifa q7: the second must item is not asked). **The bare not-stated form is gone: 0 of the 26 are
  missing context on a not-stated answer** (FAIR7: 14 of 40) — every one of the 43 "don't say" answers now carries "What they
  do say" lines (E4).

### Per question

| case | q1 | q2 | q3 | q4 | q5 | q6 | q7 | q8 |
|---|---|---|---|---|---|---|---|---|
| hard-harbor | C (s) | C | **P** (s) | C | C (s) | C | C | C (NS) |
| hard-meridian | C (W, s) | C | C | C | C (s) | C | C (NS) | C (NS) |
| hard-solace | C (W, s) | C | C | C | C | C | C (NS) | C |
| hard-vantage | C (s) | C | C | C | C | C | C | C (NS) |
| hard-kiln | C (s) | C | C | C | C | C | C (NS) | C (NS) |
| forensic, investigator, journalist, researcher, siu, lawyer, genealogist | all 3 C | | | | | | | |
| compliance, individual | all 4 C | | | | | | | |
| inv104 | all 5 C (2 NS) | | | | | | | |
| real3-jha, real3-carpenter | all 7 C (1 NS) | | | | | | | |
| real3-archcoal, real3-k2 | all 8 C (1 NS) | | | | | | | |
| real3-valenti | C | C | C | C | C (s) | C | C | C (NS) |
| real3-jfk | C (W) | C | C | C | C | C | C | C (NS) |
| real4-newark | C | C (s) | C | C | C | C | C | C (NS) |
| real4-leondi | C | C (s) | C | **R** (s) | C | C (s) | C | C (NS) |
| real4-mayfield | C | C | C (s) | C | C | C | C | C (NS) |
| real4-4x | C | C | C | C (s) | C | C (NS) | | |
| real4-stoddard | C | C | **P** (W, s) | **P** (W, s) | C | C | C (s) | C (NS) |
| real4-autoland | C (s) | C | C | C | C | C | C | C (NS) |
| intl5-cook | all 7 C (1 NS) | | | | | | | |
| intl5-ethical, barclays, berndale, siddiqui, eurocartel | all 8 C (1 NS) | | | | | | | |
| mix6-midway, crash, sharma, glencore | all 8 C (1 NS) | | | | | | | |
| mix6-bec, mix6-brandon | all 7 C (1 NS) | | | | | | | |
| us7-airbit | all 7 C (1 NS) | | | | | | | |
| us7-primetime | C | **P** (s) | C | C | C | C | C | C (NS) |
| us7-sunmola, evridiki, kfuel | all 8 C (1 NS) | | | | | | | |
| us7-fifa | C | C | C | C | C | C | C (s) | C (NS) |
| new8-wildlife | C (s) | C | C | C | C | C (s) | C (s) | C (NS) |
| new8-ransom | C | C | C | C | C | C | **P** (W, s) | C (NS) |
| new8-antiquities, new8-campaign, new8-safety | all 8 C (1 NS) | | | | | | | |
| new8-ppp | C | C | **P** (W, s) | C | C | C | C | C (NS) |

(s) = strict miss; (NS) = honest not-stated; (W) = conclusion withheld. Per-question verdicts with the scorer's reason:
build/agent-eval-fair8/score/<set>.json (local).

## 2. Per trap type

Hard set (40):

| trap | questions | correct | notes |
|---|---|---|---|
| round-trip money (trace / net / kept) | 9 | **9** | strict: the "kept" figure — meridian q1 and solace q1 carried it ("kept 20,000 per the app's sum") and the app withheld the conclusion (E9); harbor q1, vantage q1, kiln q1 left it as a balance pair |
| corrected witness | 5 | 5 | |
| date / claim-vs-record | 6 | 5 | **harbor q3 P** — 4 Mar ledger vs 13 Mar bank named, framed as "posting date … a scope difference, not a conflicting payment date" (the ledger column is headed Posting date; the key says conflict) |
| two name spellings | 5 | **5** | solace q5 right for the first time in five runs: the "[X] No … relatives" line reached the shown note (E6) |
| "2.4 million" vs "2,400,000" | 5 | 5 | |
| not established | 7 | 7 | |
| other | 3 | 3 | |

Real sets — the NEW new8 set exactly, the 39 older real cases by their misses (their trap counts are FAIR7 §2's):

| trap | **new8** | older real sets (273 q) | notes |
|---|---|---|---|
| not established | 6 / 6 | 38 / 38 | Kromah's restitution, Polyanin's arrest, the gallery's name, Fruman's plea, each defendant's share of $995,385, PCA restitution |
| release vs release, real difference | 3 / 3 | 13 / 13 | Cherif extradited April 2 or April 3, 2020 ("a genuine one-day difference … neither release says which date is correct"); Kromah 49 → 52 → 49; 76 vs 68 counts |
| wording / rounding / scope, not a conflict | 6 / 7 | 15 / 16 | **ransom q7 P (W)** (E7); **primetime q2 P** (filing years vs tax years called "a genuine difference" — the key's reconciliation is outside the text); right: "expelled" / "deported" one event, 336 months = 28 years, the ages advancing by one year, $276,681 / $11.8 million / $16 million different measures; **4x q3 right** (E1: "within rounding") |
| scheduled vs actual date | 3 / 3 | 15 / 15 | Chowaiki 12 September → 27 September 2018; Parnas trial 1 February 2021 → verdict 22 October 2021; Lightsey and Kilgore "Thursday, Oct. 1" → 1 October 2015 |
| relative date ("yesterday", "Friday", "today") | 2 / 3 | 5 / 5 | **ppp q3 P (W)** ("Monday" in a release dated Monday, E8); right: "yesterday evening" = Wednesday 9 October 2019, "Thursday" = 18 November 2021, "yesterday" = 20 February 2013; **fifa q1, primetime q4, brandon q5 right** (E3: 41 resolve_date lines in 27 answers) |
| money trace / flow / arithmetic | 9 / 9 | 29 / 31 | **stoddard q3, q4 P (W)** (E10); right: $3.4 M + $4 M under "more than $7 million", two $500,000 wires = $1 million, restitution $168,000 + $150,000 + $150,000 against $995,385, the $2,322,500 restitution vs "more than $2 million" |
| one name, two spellings / other names | 5 / 5 | 10 / 10 | Vasinksyi = Vasinskyi, Corriea = Correia, Olusolo / Olusola / Sam Ojo, Ab0veAll = AboveAll, Steward = Stewart ≠ Michael Parnell |
| inconsistency inside one document | 0 | 6 / 6 | barclays q4 right (E2) |
| other facts | 12 / 12 | 95 / 96 | **leondi q4 R** ("Contractor No. 1" not named — the key infers George Grassie from the later releases' descriptions; the shown "What they do say" lines lay the matching descriptions side by side) |

## 3. Did the FAIR7 fixes help? (first fresh blind measurement of E1, E3 and E4; E2, E5, E6 again)

| item | FAIR7 | fair8 | helped? | evidence |
|---|---|---|---|---|
| **E1** hedged vs exact figure | 4x q3 P four runs running (classifier line "a genuine difference") | 4x q3 **C**: "within rounding — ~$2.8M vs $2,745,226 shown as rounded allegation vs exact finding" | **yes** | 16 requests carried an "approximate figure … within 5 %" line; 0 wording / rounding errors on hedged figures in 354 |
| **E3** resolve_date tool + own-date headers | fifa q1 P, primetime q4 / brandon q5 strict ("the release does not give the calendar date") | all three **C**; 41 resolve_date lines in 27 answers across 7 sets; new8: "Thursday" = 18 Nov 2021, "yesterday" = 20 Feb 2013, "yesterday evening" = 9 Oct 2019 | **yes** | residual: a bare weekday equal to the release's own weekday resolved to the week before (ppp q3, E8) |
| **E4** not-stated context | 14 strict misses = bare "The case's documents don't say." | **43 / 43** "don't say" answers carry "What they do say" lines; 0 strict misses for missing context | **yes** | leondi q4: the context shows the matching descriptions the key's inference rests on — the app does not infer |
| **E2** month list sharing a year | barclays q4 withheld | barclays q4 **C** ("October and August 2025" read in order) | yes | 0 conclusions withheld for a list month |
| **E5** control characters | jfk q5 withheld, 15 "quote not in passage" drops | jfk q5 **C**; 0 "quote not in passage" drops in 97 | yes | |
| **E6** ranked second look | solace q5 P (the "[X] No" line cut at six) | solace q5 **C**; 236 look notes, 63 longer than six lines, average 5.1, max 10 | yes | |

## 4. Universality evidence from new8 (wildlife trafficking, ransomware, art fraud, campaign finance, PPP fraud, food safety)

- **Wildlife trafficking (wildlife, SDNY):** five defendants' counts kept apart (money-laundering conspiracy for three, heroin
  for two); "more than $7 million" reconciled as $3.4 million plus $4 million with the quantities (190 kg horn, 10 tons ivory);
  the one-day extradition difference called genuine and left unresolved; "expelled" vs "deported" one event; the age sequence
  49 / 52 / 49 called irreconcilable; Kromah's restitution honestly not stated. Strict only: nationalities, "fifth and final".
- **Ransomware (ransom, DOJ OPA):** custody timeline Poland 8 October 2021 → Dallas 3 March 2022 → arraignment "today" (9
  March 2022) → sentence 1 May 2024 with the resolve_date lines; "Vasinksyi" a misspelling inside the FBI Director's quote;
  the $6.1 million seizure from Polyanin consistent across 2021 and 2024; 13 years 7 months and over $16 million restitution.
  Miss: q7's correct conclusion withheld for the reference "Documents 1 and 2 and 24" (E7).
- **Art fraud (antiquities, SDNY):** complaint vs plea counts, 12 September → 27 September 2018, $276,681 / $11.8 million /
  $16 million as assets, claims and artwork transferred ("no contradiction"), 18 months with forfeiture of more than 20 works,
  "of Brooklyn" / "of New York" one person, the gallery's name honestly not stated. 8 / 8.
- **Campaign finance (campaign, SDNY):** the four-count 2019 indictment and the 2020 superseding counts; arrests "yesterday
  evening" at Dulles resolved to Wednesday 9 October 2019; two $500,000 wires = $1 million (sum tool) and Foreign National-1 =
  Muraviev by the matching descriptions, stated as such; "Corriea" a one-off misspelling; each sentence with Parnas's
  $2,322,500 restitution against "more than $2 million". 8 / 8 — the longest case of the run (565 k input tokens).
- **PPP fraud (ppp, ND Okla.):** $5,430,585 sought vs about $995,385 obtained, restitution summed against it; Olusolo /
  Olusola / Sam Ojo one person and Ab0veAll (digit zero) = AboveAll one company; the ages advancing by one year "not a
  contradiction". Miss: q3 — the sentencing "Monday" in a release dated Monday 23 May 2022 (E8; the reader hedged).
- **Food safety (safety, DOJ Civil):** 76-count indictment unsealed "yesterday" = 20 February 2013 and the 2015 release's "68
  felony counts" for Stewart Parnell kept apart; outbreak size "more than 700 … CDC projects more than 22,000", "46 states" and
  "nine deaths" added later; verdicts per defendant; 336 months = 28 years; Steward = Stewart ≠ Michael. 8 / 8.
- Where universality still breaks (app side, fixed after scoring — §6 and §9): a reader's own total ("the app sums to
  $127,196") is in no quote and was not asked of the sum tool, so the conclusion is withheld (E10); a document list followed by
  a value ("22 in Documents 1 and 2 and 24 in Document 3") is read as a reference (E7); a bare weekday on the document's own
  weekday (E8); the question's own money lines did not count as arithmetic for the verdict (E9).

## 5. Conclusions, drops, calls, tokens

- **Conclusions: 310 replies carried one; 303 shown = 97.7 %, 7 withheld, 0 answers lost** (FAIR7: 277 / 279 = 99.3 %, 2
  withheld). The 44 other answers are the app's "documents don't say" (43 for not-established questions, 1 for leondi q4).
  Withheld because of: the "kept" figure from the question's money lines (meridian q1, solace q1 — E9), the reader's own
  totals (stoddard q3, q4 — E10), a document list with a trailing value (ransom q7 — E7), the reader's invented alternative
  date "Monday 16 May 2022" (ppp q3 — reader, E8 for the tool), an identifier fused from two aircraft designations
  "A220-100/BD-500-1A10" (jfk q1 — reader).
- **Verifier drops: 18 of 2,467 question-reply claims, 79 of 1,339 second-look claims** (FAIR7: 23 and 66). Reasons: 28 "the
  date not in the quote", 10 "the amount not in the quote", 5 "quote too short", 54 "the number N not in the quote", **0
  "quote not in passage"** (FAIR7: 15; E5). One drop cost a must element (kiln q1 strict); the rest are a value not in the
  claim's own quote (a merged sentence, a restated unit), none lost a must fact.
- **Relevance warnings: 1** (ransom q7 — the second look judged the answer without its withheld conclusion). **"Stopped early":
  0.** 1 distinct question prefix per case.
- **AI calls per question: 725 question sends / 354 = 2.05** (415 question + 310 second look). Plus 224 picture steps and 51
  background suggestion reads: 224 + 415 + 310 + 51 = 1,000.
- **Estimated input tokens (sum of the question, look and picture sends' estimates, before prompt caching; the 51 suggestion
  reads not included): 13.1 M for the run, 257 k per case** — hard 249–335 k, new8 215–565 k (campaign 565 k, wildlife 476 k,
  safety 401 k, ransom 316 k, ppp 303 k, antiquities 215 k); smallest 50 k (an earlier real case), largest 683 k (newark).

## 6. Misses diagnosed (full list: build/agent-eval-fair8/misses.md, local)

Reader or key (3): harbor q3 (verdict word "scope difference" for a ledger column headed Posting date; the key says conflict),
leondi q4 (not stated where the key infers an identification from matching descriptions — the app's contract is not to infer;
the matching lines are shown), primetime q2 (verdict word; the key's filing-year / tax-year reconciliation is outside the text
and the 2015 release's own wording places the filing in 2006–2008).

App (4): stoddard q3 / q4 (E10), ransom q7 (E7), ppp q3 (E8, with a reader hedge); strict: meridian q1 / solace q1 (E9).

App defects found (none changed before scoring; each fix general, with negatives — all four landed after scoring, §9):
1. **E7 — a document list followed by a value** (`VerifiedAnswerComposer.strippingReferences`): "22 in Documents 1 and 2 and
   24 in Document 3" was read as the reference "Documents 1 and 2 and 24", so 24 became an unknown document and the whole
   (correct) conclusion was withheld. **Fix:** a list ends at the last number that is a sent document; a later number joined by
   "and" is a value and is checked as one. Commit f8f40cdb; AccuracyE7Tests.
2. **E8 — a bare weekday on the anchor's own weekday** (`CaseAgent.resolveRelative`): "Monday" from a release dated Monday 23
   May 2022 resolved to 16 May 2022 — the week before — contradicting the document ("sentenced Monday … announced" that day).
   **Fix:** the anchor's own day, with the tool line noting what "last Monday" would be; "last <weekday>" still goes back a
   week. Commit f8f40cdb; AccuracyE3Tests updated. The reader's hedge ("Monday 23 May 2022 or Monday 16 May 2022") needs a
   fresh reply to measure.
3. **E9 — the question's money lines were not arithmetic** (`InvestigationAnswerService`): the money-by-party lines (the app's
   exact sums over quote-checked records, F2) reached the reader as task notes but not the verdict, so "Larkfield kept 20,000
   per the app's sum" was withheld as unbacked. **Fix:** the lines are passed as arithmetic on every verdict path and shown
   under "The app's arithmetic". Commit f8f40cdb; AccuracyE7Tests.moneyLines.
4. **E10 — a total the reader computed itself** (`VerifiedAnswerComposer.derivedArithmetic`, new): "which the app sums to
   $127,196" with no sum tool call — $19,780 and $107,416 are quoted, the total is not, the conclusion is withheld; the same
   shape as the hard set's "kept" figures (closing minus opening). **Fix:** a figure in the conclusion that is EXACTLY the sum
   or difference of two or three figures that are both quoted and named in the conclusion is computed by the app and shown as
   its own line ("19,780 + 107,416 = 127,196 (figures from the checked quotes, added up by the app)"); pairs before triples,
   a derived figure may feed the next, quoted operands preferred, ambiguous or non-matching figures stay withheld, years and
   figures under 100 never derived, figures the conclusion does not name never operands. Commit a0e5a601; AccuracyE10Tests
   (stoddard q3 / q4, kept figure, negatives, 40 generated sums with off-by-one controls).

Design gaps carried: the second look judges the answer as shown, so a withheld conclusion draws a "may not answer" lead that
survives the re-run (ransom q7); the picture's record list varies slightly between runs on identical replies ("Mr Lindqvist" /
"Lindqvist", 101 / 102 records; the verifier names a different missing number of the same pair) — harmless to the answers,
not deterministic; the key-vs-contract question of inference (leondi q4) is for the owner.

## 7. Verdict

| bar | result |
|---|---|
| owner's goal 99 % | **not met in the blind round — 98.0 % (347 / 354)**; 4 of the 7 misses are app-side (E7, E8, E9 strict, E10): with E7, E9 and E10 on the same replies the run reads 350 / 354 = 98.9 % (§9); ppp q3 (E8) needs a fresh reply |
| ≥ 90 % correct | **met by every set** — hard 97.5 %, earlier real 100 %, real3 100 %, real4 93.5 %, intl5 100 %, mix6 100 %, us7 97.9 %, **NEW new8 95.8 %**; strict 92.7 % (FAIR7 86.9 %) |
| ≤ 1 confident-wrong per 100 | **met** — 0 / 354 |
| key multi-document question right | **yes** — round trips 9 / 9, corrected witnesses 5 / 5, spellings 5 / 5, "2.4 million" 5 / 5, date conflicts 5 / 6, release-vs-release real differences 16 / 16, not-established 45 / 45, wording / rounding / scope 21 / 23, scheduled vs actual 18 / 18, relative dates 7 / 8 (FAIR7 3 / 4), money traces 38 / 40 |

**Bar met on every set, including six new cases from fields never used before (95.8 %), with 0 confident-wrong, every
not-established question answered honestly and now with the nearest statements shown, and the three FAIR7 fixes that needed a
fresh round (E1, E3, E4) all measured working. The owner's 99 % is not reached in the blind round (98.0 %): four of the seven
misses are app mechanics fixed after scoring (a reader's own total, a document list with a trailing value, the own-weekday
anchor, the money lines as arithmetic); the other three are a reader's verdict word or a key that infers more than the text
states.** Agent-simulated readers, not a live AI run.

## 8. Next

A fresh blind round (fair9) measures E7–E10 on the reader side (the resolve_date note, the derived lines in the second look's
answer) and ppp q3; the owner decides the two key questions (leondi q4 inference; primetime q2 filing vs tax years) and harbor
q3's "posting date"; a live AI run when the bench key has credit. Evidence (local, git-ignored): build/agent-eval-fair8/run/
(final.txt per question, briefing-after-picture.txt, picture-records.txt, picture-steps.txt, summaries, console-log-final.txt),
build/agent-eval-fair8/requests/ (1,000 requests + replies), build/agent-eval-fair8/score/*.json, misses.md; snapshots
build/agent-eval-fair8-before-e7/ (the scored run) and build/agent-eval-fair8-after-e9/.

## 9. After E7–E10 (same blind replies, 2026-11-28)

Code: f8f40cdb (E7 document list with a trailing value, E8 own-weekday anchor, E9 money lines as arithmetic; AccuracyE7Tests,
AccuracyE3Tests updated — 70 tests in the 11 touching suites) and a0e5a601 (E10 derived arithmetic; AccuracyE10Tests — 105
tests in the 20 suites touching the composer's conclusion path). Two re-runs: Xcode RunSomeTests 2026-11-28 21:00 (after
E7–E9; console log test-console-log-2026-11-28T21-00-37+05-30.txt) and 21:54 (after E10; test-console-log-2026-11-28T21-54-08
+05-30.txt), both suites in one call, both passed each time. **The 1,000 replies are the SAME blind replies as §1–§8; none
was written, edited or re-filed.** Shown answers compared with the §1 run (build/agent-eval-fair8-before-e7/) after removing
run-local ids and timings. 0 MISFILED / LEAK / UNPARSEABLE; 0 pending; 0 new requests.

- **Requests: 0 changed by E7–E10** (the 198 that differ after id normalisation differ by the picture's run-to-run record
  variation and, in the second look's "Answer given", by the now-shown conclusions and money lines; no request wording
  changed). The replies were written for the same requests, so everything below is measured, except the reader's side of E8.
- **Shown answers changed: 23 of 354.** 17 answers now show the question's money lines under "The app's arithmetic" (E9),
  2 show a derived line (E10: stoddard q3 "19,780 + 107,416 = 127,196", stoddard q4 "22,500 + 8,500 = 31,000"), 5 show a
  conclusion that was withheld (meridian q1, solace q1, ransom q7, stoddard q3, stoddard q4), 2 show the E8 tool line
  ("“Monday” from Document 4's date Monday 23 May 2022 = Monday 23 May 2022"). Claims kept and dropped unchanged (2,449 +
  1,260 kept; 18 + 79 dropped — the verifier names a different number of the same pair in 11 of them, run-to-run order).
  No kept claim was lost.
- **Conclusions withheld: 7 → 2** (jfk q1's fused identifier and ppp q3's reader-invented "16 May 2022" remain — both reader
  side). 308 of 310 conclusions shown = 99.4 %.
- **The four app-side misses on the same replies:** stoddard q3 — conclusion shown with the derived sum ("which the app sums
  to $127,196 … the opinion never reconciles the two figures") → **C**; stoddard q4 — shown with "22,500 + 8,500 = 31,000"
  and "does not equal the $32,180.91 refund" → **C** (strict: "by $1,180.91" not written); ransom q7 — the conclusion "Yes,
  as far as each speaks … 22 in Documents 1 and 2 and 24 in Document 3 — a scope difference" shown → **C** (the second look's
  "may not answer" lead, written against the answer without its conclusion, still precedes it); ppp q3 — the tool line now
  reads 23 May 2022 but the old reply hedges → **P until a fresh round**. Strict: meridian q1 ("Larkfield kept 20,000 (310,000
  in minus 290,000 out)") and solace q1 ("net 450,000 kept per the app's sum") now shown → strict met.
- **Score with the same replies: 350 / 354 = 98.9 %** (harbor q3, primetime q2, ppp q3 partly; leondi q4 refused; 0
  confident-wrong). Strict 333 / 354 = 94.1 %.

**Verdict for this re-run: the checker is fixed where the old replies can show it (three misses cured, two strict withholds
cured, 0 lost, 2 withheld); E8's reader side and the 99 % bar need a fresh blind round.**
