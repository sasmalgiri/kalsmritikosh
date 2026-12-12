# FAIR12-LIVE — the first fair evaluation with the LIVE models (2026-12-04)

Owner request (2026-12-04): "test it and check if it consumes more context without any reason". Budget agreed: about US$40,
automatic stop at US$50. Spent: **US$33.14** (480 live calls, owner's promotional credit, a separate test key).

Model evaluated: claude-opus-5-5
Model evaluated: claude-opus-5

## Protocol

- The app's real harness (`AgentReaderEvalTests` + `AgentReaderHardEvalTests`, the fair11 layout and filing checks) built
  each case on a throwaway ledger and dumped every request the app would send. A script (`build/agent-eval-fair11/live_send.py`,
  git-ignored) sent each one to the Anthropic API **exactly as the app does** (`CaseReadRequest.buildCaseReading`): the case
  blocks with a 1-hour cache breakpoint, the standing rules as a second cached block, max_tokens = reply budget + 8,000
  thinking allowance, effort high, server-side fallbacks. Every request was answered by the model independently (blind by
  construction: no reader saw another reply, an answer key, or another case). 12 harness rounds until nothing was pending.
- Cases (a varied subset of the 57 fair cases — the full set would have cost about US$230 for both models):
  - **claude-opus-5-5** (the AI plans' model): compliance, inv104, intl5-cook, intl5-barclays, mix6-glencore, mix6-bec,
    real4-4x, us7-evridiki, new9-visa, real3-carpenter, hard-vantage, hard-kiln — 12 cases, 84 questions.
  - **claude-opus-5** (the own-key default): forensic, siu, mix6-crash, hard-harbor — 4 cases, 22 questions.
  - intl5-siddiqui and us7-sunmola were started and then dropped after round 1 to stay inside the budget (not scored).
- Scoring: four independent scorer agents, the FAIR5/FAIR6 rules and the git-ignored keys (`build/agent-eval-keys`),
  `score` and `checked_score`; the coordinator read every miss. Fallback model served: none.

## Result

| | Questions | Correct (C + honest not-stated) | Partly | Confident-wrong |
|---|---|---|---|---|
| **Blind (as answered)** | 106 | **101 (95.3 %)** | 4 | 1 |
| Opus 5.5 | 84 | 80 (95.2 %) | 3 | 1 |
| Opus 5 | 22 | 21 (95.5 %) | 1 | 0 |
| **Same replies, after the money fix below** | 106 | **102 (96.2 %)** | 3 | 1 |

After the second AI check: unchanged (it agreed wherever it ran; 4 AI decisions, all correct).

Misses (blind):
- **hard-vantage q1 P → C after the fix** — app arithmetic: the ledger named its own account ("VQ-ESCROW client account") as
  the payee of Tidewell's €500,000 (ref VQ-TOP-01), so money-by-party counted it twice (Tidewell kept −€450,000; key €50,000).
- **hard-harbor q1 P (Opus 5) → still P, smaller** — the same defect for the $60,000 credit note (bank "CN-01", ledger
  "BMC-CN-01" under "6420 Consulting fees") is fixed (Bluewater kept $25,000 as the key says); a leftover split remains: the
  ledger's uncurrencied 180,000 posting (2026-03-04) and the bank's "$180,000 … 13 Mar" (no year) are not merged. Open.
- hard-vantage q2 CW — reader (both readings): "the real gap in deposit money is EUR 600,000" (the key's wrong list).
- mix6-glencore q7 P — reader declined a rough cross-currency comparison the key expects (debatable).
- new9-visa q7 P — reader (and second reading, and decider) declined the key's inferential link (debatable).
- Strict misses (answer still C): real3-carpenter q1, real4-4x q4, hard-vantage q4, hard-harbor q3, mix6-crash q4,
  us7-evridiki q4, new9-visa q6 — a date, full name or caveat the key lists but the answer leaves out.

## Context and cost — what the live calls show

| Request kind | Calls | Cost | Per call |
|---|---|---|---|
| Case picture (set-up) | 72 | $11.02 | $0.153 |
| Question | 123 | $6.04 | $0.049 |
| Second look | 91 | $5.60 | $0.062 |
| Second AI check | 93 | $4.19 | $0.045 |
| AI decision | 83 | $4.13 | $0.050 |
| Suggestions | 16 | $1.35 | $0.084 |

- **Input is cached as intended:** 84 % of all input tokens were read from the cache, 6 % written, 11 % uncached. Question-type
  requests now send on average **415 uncached tokens** (before the standing-rules cache, 246ff05e: ~2,000+ every request).
- **Output (the model's thinking + reply) is 80 % of the cost**; cache writes 8 %, uncached input 8 %, cache reads 4 %.
- Per question (all its requests): **$0.19 ≈ 19 credits**; per case set-up: **$0.77 ≈ 77 credits** — inside the "5–30 credits a
  question" the app tells the person.
- The 83 "decision" requests are mostly a harness artefact: on early rounds a missing second reply is an honest not-stated
  placeholder, so the harness dumps a decision the real app would not make. The final answers carried an AI decision on
  **4 of 106** questions; in the app a decision runs only when the readings differ (≈ $4 of this run, not a product cost).
- The second AI check ran on **77 of 106** shown answers (standard plans: risky answers only) — 63 of them because "the answer
  carries a conflict". The eval cases are conflict-heavy by design; if real cases show the same rate, limiting the trigger to
  genuine conflicts (not rounding or scope differences) would save about 15 % of a question's cost. Owner decision; not changed.

## App fixes from this run

1. **Picture step cut off** (Opus 5, hard-harbor and us7-sunmola): the 16,000-token ceiling (8,000 reply + 8,000 thinking)
   was spent on thinking — an empty reply or broken JSON, paid for and unusable. `CaseAgent.pictureReplyTokens` 8,000 →
   16,000 (24,000 total, the relay's ceiling); the retried hard-harbor step finished at 13,998 tokens.
2. **Ledger account as payee** (money by party): records of different documents with the same payer, amount, currency and
   reference code within the settlement window are one movement, however each names the receiving account; a code with a
   prefix ("BMC-CN-01") is the same code ("CN-01"). Two payments with different codes stay two
   (`SecondReviewFixesTests.ledgerAccountAsPayee`).
3. (Before the run, 246ff05e) the standing rules cached; the case picture ordered by content so a rebuilt picture keeps the
   cached prefix.

Not product defects: ```json fences around replies (the harness's strict check flags them; the app reads the JSON between
the first "{" and the last "}").

## Addendum 2026-12-05 — the second look by plan (owner decision)

Owner: "second look only on risky answers, only if the user is Pro; for the rest no second look". Measured on the same live
replies with the second look switched off (two independent scorer agents, `build/agent-eval-fair11/score-nolook/`):

| | Correct | Partly | Confident-wrong | Strict misses (answer still C) |
|---|---|---|---|---|
| With the second look (same replies, after the money fix) | 102 / 106 | 3 | 1 | 7 |
| **Without the second look** | **104 / 106 (98.1 %)** | 1 | 1 | 13 |

The difference in correct answers is inside scorer variation (two debatable questions judged differently) — correctness is
unchanged; the second look adds DETAIL (a date or full name the key lists: 13 strict misses without it against 7 with it).
Shipped as `SecondLookPolicy`: Highest Precision every answer, AI Pro risky answers only (dropped statements, differing
statements, or a figure question), AI Included / pay as you go / own key none. Saves the second look's ≈ $0.05 a question
(≈ 37 % of a question's cost) on the plans without it.

## Addendum 2026-12-05 — cheaper models (owner: "check Haiku and Sonnet; at least 98 % correct for a lower-price option")

Same 16 cases / 106 questions, same harness and settings, the live model for every request, scored blind by two scorer
agents per model (`build/agent-eval-fair11-{haiku55,sonnet55}/score/`). Prices from platform.claude.com/docs/en/about-claude/pricing
(2026-12-05), per million tokens: Opus 5.5 $4 in / $20 out; Sonnet 5.5 $2 / $10; Haiku 5.5 $0.10 / $0.50 (prompts ≤ 100k tokens).

| Model | Correct (C + honest NS) | Partly | Confident-wrong | Lost replies (refused) | Run cost |
|---|---|---|---|---|---|
| Opus 5.5 | 102–104 / 106 (96–98 %) | 1–3 | 1 | 0 | ≈ $33 (incl. 2 Opus 5 cases) |
| Sonnet 5.5 (effort high) | 97 / 106 (91.5 %) | 7 | 1 | 1 | $9.64 |
| Haiku 5.5 (effort medium*) | 86 / 106 (81.1 %) | 9 | 4 | 7 | $0.93 |

\* Haiku at effort high used the whole 24,000-token ceiling on 6 of 16 picture steps (empty or cut-off replies); medium
finished them. Haiku also returned malformed JSON (a stray "]") or cut-off replies on 7 questions.

**Verdict: neither cheaper model meets the owner's 98 % bar** (Sonnet −5 to −6 points, Haiku −15 to −17 and four times the
confident-wrong answers). The AI plans stay on Opus 5.5. Not changed.

Found along the way (all models, open): the checker drops some true statements — "the date not in the quote" when a claim
cites two dates, a figure printed "£1,042220", "seven-and-a-half" against "7.5" — and a money line "kept GBP 13,900,000 …
money out none recorded" (intl5-barclays q1) that contradicts the shown outflow. Each is a strict miss or a withheld
conclusion, not a wrong answer; fixing them helps Opus too.
