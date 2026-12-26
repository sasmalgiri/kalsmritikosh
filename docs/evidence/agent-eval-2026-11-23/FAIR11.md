# AI-50 — fair run 11 ("fair11"): scored results (2026-12-01)

**Fair agent-simulated AI reader: blind readers, first fresh run after E20–E22, the second AI check (3a74e99d) and AI page
reading (045e466b), on the same 57 cases / 402 questions as FAIR10. Not a live AI run.**

Code: setup commit 499ee3c2. One fresh exchange folder for both suites (build/agent-eval-fair11/, git-ignored). Blind readers
(Claude Opus agents, READER_INSTRUCTIONS.md + READER_PROMPT.txt) opened only their own request files. There was one fresh
reader per assignment and per round, in waves of at most 20, over 12 harness rounds (30 Nov 21:59 → 1 Dec 16:54).
**Independence of the second reading:** a `second` request was never given to a reader who had that case's `q`, `look` or
`decide` requests. A `decide` request was answered only once every first-answer step and every second-reading step of its
question was answered, and only if the decide file had been written after those replies. That keeps placeholder second
readings from ever reaching a decision. 319 `decide` files left from earlier rounds were never asked for again in a later
round (stale) and were not read. Partial replies were never edited. Scored run: RunSomeTests 2026-12-01 16:54,
`AgentReaderEvalTests/run()` + `AgentReaderHardEvalTests/run()` in one call, both passed, 0 hung. **6,104 requests, every
one answered from a reply file (0 placeholders)**, 0 MISFILED / 0 LEAK / 0 UNPARSEABLE. The harness ran at the standard
check level (risk-triggered second check). Page reading is a no-op in the harness (the sandbox has no provider). **No reply
was written, edited or re-filed by the scorer or the coordinator, and no product code was changed before scoring.** Keys
stayed outside the repo. Nine scorer agents (Claude Opus), one per set, read the keys and the FINAL SHOWN answer. Each
question was scored twice: `score` for the first shown answer as before, and `checked_score` for what the person has after
the second AI check (the DECIDED ANSWER when there is one). The coordinator read every miss.

Scoring is FAIR5's, unchanged (see FAIR9 header).

## 1. Totals (blind)

| | all (402) | hard (40) | earlier real (34) | real3 (46) | real4 (46) | intl5 (47) | mix6 (46) | us7 (47) | new8 (48) | new9 (48) |
|---|---|---|---|---|---|---|---|---|---|---|
| correct, first answer | **394 = 98.0 %** | 39 | 34 | 46 | 45 | 45 | 43 | 46 | 48 | 48 |
| correct, after the second check | **395 = 98.3 %** | 39 | 34 | 46 | 45 | 45 | 44 | 46 | 48 | 48 |
| partly | 7 | 1 | 0 | 0 | 1 | 1 | 3 | 1 | 0 | 0 |
| confident-wrong | **1** | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| honest not-stated (key: not established) | 51 / 51 | 7 / 7 | 2 / 2 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 |
| refused when an answer existed | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| strict, every key element | 367 = 91.3 % | 34 | 34 | 43 | 42 | 45 | 42 | 43 | 40 | 44 |

- FAIR10 blind: 396 = 98.5 %; FAIR10 same replies after E20–E22: 400 = 99.5 %. FAIR11 blind: 394 = 98.0 % first answer,
  395 = 98.3 % after the check. This is a different blind sample, so it is within the run-to-run spread (FAIR10 §3).
  Withheld conclusions: 2 (FAIR10: 3).
- **The second AI check:** it ran on 342 of 402 answers at the standard level (the risk rule fires on most eval questions,
  which ask whether figures agree or how much). It agreed on 321 and an AI decided 21. It never ended "differs" and never
  failed. Of the 21 decided answers, 20 are C or NS and none made an answer worse. One rescued an answer: mix6-sharma q5 went
  from P (claims dropped, conclusion withheld) to C. But 4 of the 21 were set off by the app's own totals, not by a reading
  difference, and those decided answers lost the totals (real4-4x q2, stoddard q3/q4). That is the defect E26 below fixes.

## 2. Misses diagnosed (coordinator read each shown answer)

| question | first / checked | class | detail |
|---|---|---|---|
| hard-vantage q1 | P / P | **app** (money by party) | One €500,000 Tidewell transfer was counted twice: the sender's bank dates it 01-10 with no code, the receiver's bank 02-10 with ref VQ-TOP-01. So "Tidewell kept EUR −450,000" (key: €50,000). The FAIR10 E20 fix needed a ledger line to join them; this run's picture recorded only the two bank lines. → **E24** |
| mix6-bec q2 | P / P | **app** (money by party) | "money in $100,000,000 + $120,000,000 = $220,000,000": the plea release's and the sentencing release's "a total of over …" were added up as two inflows. The AI's conclusion even said not to add them. → **E23** |
| us7-evridiki q5 | P / P | **app** (compare tool) | The reader asked to compare "$3 million" with "$2 million + $1 million". The tool read only the first figure of the sum and printed "differ by 1,000,000 — more than rounding", next to the correct sum line. → **E25** |
| intl5-eurocartel q6 | **CW** / CW | picture / briefing (AI) | The answer states as fact that "the original 2013 fine for Société Générale was 227 718 000 euros, superseded by an unstated figure". The briefing line "Document 1 still shows the original 227 718 000 … so the 1 494 302 000 total may be superseded" misled the reader; the release is the amended one. This question was C in FAIR9 and FAIR10. The second check agreed, because the second reader sees the same briefing (see §3). |
| intl5-eurocartel q2 | P / P | picture / briefing (AI) | The total is right, but the answer casts doubt on it with the same briefing caveat. |
| mix6-glencore q7 | P / P | reader | It says different currencies and no exact ratio, but never says £280M is many times the over-$25M bribes. The first reading, the second look and the second reader all left this out. |
| real4-newark q1 | P / P | reader (debatable key) | $730,000 vs $956,948 called "a scope difference", where the key says the figures differ. Same miss as FAIR10. |
| mix6-sharma q5 | P / **C** | app-verifier → rescued by the check | The trial-date claims were dropped ("the date not in the quote") because they also carried context dates, and the conclusion was withheld. The decided answer restored 8 September 2025. |

The scorers also flagged harmless noise that cost no score: an odd derived line in hard-vantage q7 (see §4), and some
money-flow arithmetic lines (real4-newark q2/q6, leondi q1).

## 3. Verdict

- **The second check works as designed.** It ran in the background, came to a finished outcome every time, never made an
  answer worse and rescued one. Its blind spot: it re-reads the documents, but **with the same case briefing**. An error in
  the case picture (eurocartel q2/q6) reaches both readings, and they agree on it. On Highest Precision, the page reading
  (045e466b) re-reads pages, not the picture. Proposed for the owner, not built: on Highest Precision, give the second reader
  the documents without the picture's caveat and conflict lines. It costs one uncached prefix per checked answer.
- Three of the first-answer misses were mechanical app defects, all fixed below and confirmed on the same replies. What is
  left is AI judgement (the picture briefing, two reader verdicts), which is the irreducible part FAIR10 §3 described.

## 4. E23–E26 (fixed after scoring), same blind replies, 2026-12-01

- **E23** (`CaseAIUnderstanding.partyFlows`): if two documents each record what the same payer paid the same payee as "a
  total of …", undated and in different figures, the line lists them as one total stated differently ("never added
  together") and does not count either. It does not apply to one document holding two totals (two transactions), to dated
  lines, or to records without total wording.
- **E24** (`partyFlows`): two dated records of different documents are one movement when every pair could be the same (same
  amount, parties and currency, within the settlement window, no contradicting codes) **and each is the other's only such
  candidate in the case**. Three such lines, a gap beyond the window, or one document's two lines all stay apart.
- **E25** (`CaseAgent.compareFigures`): a side that holds two or more figures joined by "+", "plus", "−" or "minus" is not
  compared. The tool says why and points to the sum tool.
- **E26** (`AnswerCheck.compare`): the results of a reading's own "The app's arithmetic" lines (after "=", "differ by",
  "kept", …) are not readings, so they never make the two readings "differ". The inputs stay checked. The values in the note
  are also sorted now, so it reads the same on every run.
- Tried and reverted: not deriving a conclusion figure that a document states (hard-vantage q7's coincidental "200,000 +
  2,400,000 − 800,000 = 1,800,000"). It broke AccuracyE10 keptFigure: a figure stated in some document but in no checked
  quote then withheld a correct conclusion. The harmless line stays.

Tests: AccuracyE23Tests (6 tests, with negatives) plus every suite touching the changed functions: E20, E22, D3, D3b, E1,
E10, E11, F2, G1, G5, Universality, NameParts, AnswerCheck. 75 of 75 passed, then 17 of 17 after the final edit.
Build green.

**Same replies, re-run on the final code** (RunSomeTests 2026-12-01 18:31; 6,068 replies all from files, 0 placeholders,
0 hung, 0 MISFILED/LEAK/UNPARSEABLE). 13 shown answers changed, and an independent scorer (score/rerun-e23.json, no access to
the earlier scores) scored all 13 C/C:

- hard-vantage q1 P → **C** (Tidewell and Ardmore each kept €50,000; client account in 2,900,000 − out 600,000 = 2,300,000).
- mix6-bec q2 P → **C**.
- us7-evridiki q5 P → **C**.
- real4-4x q2/q3, stoddard q3/q4, ppp q2, newark q5, brandon q4, vantage q7: the check now agrees, because the triggers had
  been the app's own totals, so no decided answer drops the app's totals.
- kfuel q2 is still decided, on a figure that was actually read ($205,000,000), which is correct. barclays q2's note now
  lists its values in a stable order.

| | blind | same replies after E23–E26 |
|---|---|---|
| first answer | 394 = 98.0 % | **397 = 98.8 %** |
| after the second check | 395 = 98.3 % | **398 = 99.0 %** |
| confident-wrong | 1 | 1 (eurocartel q6, picture briefing) |

## 5. Next

- Owner decision: a picture-free second reading on Highest Precision (§3).
- The verifier's "the date not in the quote" drop on claims that carry context dates (sharma q5, and 6 strict misses). The
  check now rescues the withheld case. Loosening the gate needs the same-replies discipline (FAIR10 §6 lesson).
- A fresh blind run (fair12) to measure E23–E26.
