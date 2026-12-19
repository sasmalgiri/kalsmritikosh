# AI-50 — fair run 10 ("fair10"): scored results (2026-11-30)

**Fair agent-simulated AI reader — blind readers, fresh run after E11–E19, same 57 cases as FAIR9; not a live AI run.**

Code: setup commit 03d020b6 = current code after E11–E19 (FAIR9 §9 + 313b078c). One fresh exchange folder for both suites
(build/agent-eval-fair10/, git-ignored): **1,135 requests, all replied by blind readers** that opened only their own request
files (READER_INSTRUCTIONS.md + READER_PROMPT.txt); one fresh reader agent per assignment and per round, waves of at most 20.
**Reader model:** the first 839 replies (rounds 1 to 8 of the first sitting, 29 Nov 13:12 → 16:34) were written by Claude
Fable 5.1 agents; that sitting stopped with 44 requests pending, and the last 296 replies (29 Nov 23:33 → 30 Nov 02:31, four
more harness rounds) were written by Claude Opus agents with the same prompt files. One Opus reader printed its reply instead
of writing the files; nothing it produced was used, and a fresh reader answered those four requests. Partial replies were
never edited. Scored run: Xcode RunSomeTests 2026-11-30 02:31, `AgentReaderEvalTests/run()` + `AgentReaderHardEvalTests/run()`
in one call, both passed; console log test-console-log-2026-11-30T02-31-23+05-30.txt, collected by extract.py; 0 pending;
0 MISFILED / 0 LEAK / 0 UNPARSEABLE. **No reply was written, edited or re-filed by the scorer or the coordinator, and no
product code was changed before scoring.** Keys stayed outside the repo (build/agent-eval-keys/). Scoring per set by nine
scorer agents (Claude Opus) that read the keys and the FINAL SHOWN answer; the coordinator read every miss itself.

Scoring is FAIR5's, unchanged (see FAIR9 header).

## 1. Totals

| | all (402) | hard (40) | earlier real (34) | real3 (46) | real4 (46) | intl5 (47) | mix6 (46) | us7 (47) | new8 (48) | new9 (48) |
|---|---|---|---|---|---|---|---|---|---|---|
| correct | **396 = 98.5 %** | 38 = 95.0 % | 34 = 100 % | 46 = 100 % | 44 = 95.7 % | 45 = 95.7 % | 46 = 100 % | 47 = 100 % | 48 = 100 % | 48 = 100 % |
| partly | 5 | 2 | 0 | 0 | 2 | 1 | 0 | 0 | 0 | 0 |
| confident-wrong | **1** | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| honest not-stated (key: not established) | 51 / 51 | 7 / 7 | 2 / 2 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 | 6 / 6 |
| refused when an answer existed | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **strict, every key element** | **375 = 93.3 %** | 32 = 80.0 % | 34 = 100 % | 42 = 91.3 % | 41 = 89.1 % | 44 = 93.6 % | 46 = 100 % | 44 = 93.6 % | 45 = 93.8 % | 47 = 97.9 % |

- FAIR9 blind: 391 = 97.3 %; FAIR9 same replies after E11–E16: 395 = 98.3 %. **FAIR10 blind: 396 = 98.5 %** — the first
  fresh round above the previous fixed number. Withheld conclusions 3 (FAIR9 blind: 4).
- **All ten FAIR9 misses are correct in this fresh round**, including the three that three earlier blind readers had all
  rejected: harbor q3 (ledger "posting date" now a conflict), leondi q4 (the Contractor No. 1 / Project Manager No. 1
  correspondence now drawn as an inference), primetime q2 (filing years vs tax years now reconciled) — the E17–E19 task
  wording (a wording difference is not a genuine difference; name variants and dated conflicts in the task) did what amending
  the keys would have done. Also cured: eurocartel q3, glencore q7 (E11, E12), export q4 (E13), visa q4 (E14), counterfeit
  q1, jfk q7, campaign q4.
- Six misses: one repeat (barclays q1, the app's own money line, CW), five new — two app mechanics on hard-vantage, three
  reader verdicts.

## 2. Misses diagnosed (coordinator read each shown answer)

| # | question | score | cause | class |
|---|---|---|---|---|
| 1 | intl5-barclays q1 | CW | Reader's conclusion is right (more than £13.9 m in from 10 connected companies; more than £11.7 m out: £1.675 m Dylan, more than £7.4 m Old3, at least £1.545 m others; no net figure given). The app's money lines assert false totals: "Oldcoft Ltd current account … kept GBP 13,900,000 − GBP 22,320,000 = GBP −8,420,000" adds the £11.7 m total to its own three parts; "10 connected companies (also written: other connected companies …) … money in GBP 1,545,000 + 12,073,646 + 1,042,220" merges the payees "other connected companies" with the payers and books an outflow as money in. E15 removed FAIR9's triple count; the total-with-its-parts and the payer/payee alias merge remain. | app-arithmetic (repeat) |
| 2 | hard-vantage q1 | P | Reader's trail is right (600,000 → Ardmore → 550,000 Tidewell → 500,000 back; Ardmore 51,000 left). The app's money line says "Tidewell … kept EUR 550,000 − EUR 1,000,000 = EUR −450,000": one €500,000 transfer counted twice, once from the ING statement dated 01-10-2026 (sender's date) and once from the client statement / ledger dated 2026-10-02 (receiver's date); the client-account line also counts the "Balance forward 2,400,000.00" as money in ("kept EUR 3,600,000"). The dedupe joins one movement only on the same date; a sender-day / receiver-day pair one banking day apart with the same amount, parties and reference (VQ-TOP-01) is not joined, and a balance line is read as a receipt. | app-arithmetic (new) |
| 3 | hard-vantage q3 | P (W) | Facts shown (30/09 month-end 1,800,000.00; top-up credited 02/10/2026) but no verdict: the reader's "No … not intact" conclusion was withheld, "the date in it is not in any checked quote". Four claims carrying the dates were DROPPED "the date not in the quote" because their text compared against a date from the question ("after 30 September") or a second document ("a conflict with the 02/10/2026 date on the client account statement"); with them gone, 01-10-2026 had no checked support. A date that is the question's own reference date, or that a kept claim already supports from another document, is not a new unsupported fact. | app-verifier → app-withhold (new) |
| 4 | intl5-barclays q4 | P | Reader: "August 2025 … the releases are consistent and the difference is one of wording". Document 3 lists "Antrobus, 39, and Mason, 36 … declared bankrupt in October and August 2025"; read in order that puts Antrobus in October, against Document 1's August — key: a conflict. Without "respectively" the pairing is an inference; FAIR9's reader drew it, this one did not. | reader (key debatable) |
| 5 | real4-newark q1 | P | Reader: the indictment's "at least $730,000" is "consistent with" the admitted $956,948 ("a scope difference, not a conflict"). Key: the figures differ, not the same amount. A lower bound is not contradicted by a larger figure; the key's "differ" is strict. | reader (key debatable) |
| 6 | real4-stoddard q4 | P | Reader: "the documents do not state a total of what he paid back"; the key wants $22,500 + $8,500 = $31,000, $1,180.91 short of the $32,180.91 refund. The reader never asked the sum tool this time (FAIR9's did). | reader |

Strict misses on correct answers (21): 18 classed reader — mostly a date the reader never worked out from "today" /
"yesterday" or a file name (archcoal q4 q5, carpenter q1, evridiki q5, primetime q5, hard-meridian q4, hard-vantage q4 q5),
plus roles / citizenships / alias notes / a side point (safety q1, wildlife q1, fifa q7, jfk q7, stoddard q2 q7, leondi q6,
harbor q3 "before the 10 March instalment"), harbor q1 ("$25,000 stayed" never stated; the app's Bluewater line splits a
"currency unclear" inflow from its outflows, "kept −155,000"), counterfeit q7 (the one quote with "a retired auto mechanic"
sat on a claim DROPPED "the date not in the quote" although "2017 to 2021" is in it); 2 app verifier drops (harbor q5 "the
date not in the quote" on a registry date; safety q6 a quote with one inserted word "as a witness"); 1 app-withhold
(berndale q1: "the number 2026 in it is not in any checked quote" — the year of the releases). us7-fifa q6 was withheld with
every must fact shown (no credit lost).

App money lines that were wrong but not on a key's wrong list (scored C): newark q2/q6 (Bernard, Brashear money in summed
across restatements), elder q7 ($10 m + $6 m, two versions of one total), opioid q4 (a $40,000 patient loan in the money
out), leondi q1. These are the same family as misses 1 and 2.

## 3. Verdict

**98.5 % blind on a fresh round — below the owner's 99 % bar (needs ≥ 398 / 402).** Every FAIR9 miss is cured; the
remaining misses are now one app family (the per-party money line: total-with-parts, payer/payee alias merge, sender-day /
receiver-day duplicates, balance lines as receipts — misses 1, 2 and five C-scored lines), one verifier rule (reference dates
from the question or a second document — miss 3, plus berndale q1 and counterfeit q7) and three reader verdicts, two of them
key-debatable. Fixing the two app families would make 399 / 402 = 99.3 % on these replies if the reader text then carries
misses 1–3 (it does in all three); a fresh round (fair11) is the measurement.

## 4. Next

E20 money line: one movement across sender/receiver statements (same amount, parties and reference, dates within the
clearing window) counts once; a stated total and its listed parts are never both summed; payees named "other connected
companies" are not merged into the payer group; "balance forward / carried forward / opening / closing" lines are balances,
not receipts. E21 verifier: a date or amount in a claim's text that is the question's own reference value, or that another
kept claim's quote supports, does not drop the claim. Then the same replies re-run (§5), then fair11.

## 5. After E20–E21 (same blind replies, 2026-11-30)

Code: E20 (Brain/CaseAIUnderstanding.swift `partyFlows`) — a sender's coded line joins the receiver's uncoded line and the
ledger when a code links it to one record and the rest could be the same movement (at most `settlementDays` apart), in any
record order; a stated total whose counterparty is a group ("various recipients") counts once and two or more undated parts
of the same document that fit inside it are listed "part of the stated total", not counted; a group name ("other connected
companies", "10 connected companies", "a family member") joins another party only by an identical name or the AI's own alias,
never by shared words. E21 (Brain/VerifiedAnswerComposer.swift `check` / `valueSupport`) — a comparison claim ("a conflict
with", "differs from", "earlier than") anchored by a value of its own quote may take its other value from another document's
verified quote, shown as "another document says"; a date the question names after a comparison word ("after 30 September")
is the question's reference point. Not loosened: a claim with no comparison word, no anchor, an unverified other quote, or a
question date stated as a plain fact is still dropped (AccuracyE20Tests, 8 tests incl. generated orders and negatives; the 30
verifier / money suites touching the changed functions, 176 tests, pass unchanged).

Re-run: run/ snapshotted to build/agent-eval-fair10-before-e20/, same 1,135 replies, 0 pending. 16 shown answers changed; one
Opus scorer re-scored all 16: 14 C + 2 NS, no strict miss, none withheld. **399 / 402 = 99.3 %** (blind 396). Cured: barclays q1
(CW → C: "kept GBP 13,900,000 − GBP 11,700,000 = GBP 2,200,000", parts not counted), hard-vantage q1 (Tidewell "kept EUR
50,000", one €500,000 "recorded in [D3] [D4] [D5]"), hard-vantage q3 (conclusion shown, nothing dropped). Left: the three
reader verdicts (barclays q4, newark q1, stoddard q4), and one false money line not scored against the answer — the client
account "kept EUR 3,100,000" counts the press article's undated "€2.4 million in booking deposits" as a receipt besides the
ledger's dated 800,000 (the reader recorded the press total as a movement and not the other two ledger receipts).

## 6. E22 — the app's own rules as a fallback (owner 2026-11-30), same blind replies

Owner decision: bring the rules back wherever the AI may be weak, shown openly. Built two kinds and measured both on fair10's
same 1,135 replies (snapshot build/agent-eval-fair10-before-e22/):

- **Old rule answer composers as a cross-check** (`MasterBrain.caseRuleReading` inside `RetiredPaths.$crossCheck`, shown by
  `CaseReader.verdict` as "The app's own reading (rules, no AI) …" under a not-stated answer or a differing value; never a swap,
  never "Needs review"). Measured: notes on 32 answers, almost all off-target headline sentences ("£123,000 confiscation order"
  for "how much has Cook paid?", a release title for "who was charged?"), most of them on questions whose documents do not
  establish the answer — misleading, the AI-41 finding again. **Kept in the code, OFF by default** (`kalsmritikosh.ruleCrossCheck`).
- **Mechanical fallback: parts against the whole** (`VerifiedAnswerComposer.partsAgainstWhole`): when the question asks whether
  amounts match / total / fall short and the AI's conclusion itself says no total is given, the app adds the parts it names (from
  checked quotes; account numbers and restated roundings excluded; within 15 % of the whole) and shows the exact gap. First
  version fired on 6 answers with nonsense sums (knots + a time of day, days + dollars, a figure + its own rounding) — each of
  those is now a negative test; final version changes exactly one answer: real4-stoddard q4 ("22,500 + 8,500 = 31,000; 32,180.91 −
  31,000 = 1,180.91 (the parts are 1,180.91 less)") — every must fact of the key shown → C.

Result on the same replies: **400 / 402 = 99.5 %**. Left: barclays q4 and newark q1, both reader verdicts on debatable keys.
Tests: AccuracyE22Tests (6, incl. the six FAIR10 false-sum shapes as negatives); 31 suites over the changed paths pass (one
unrelated failure: PersonaJobCoverageMeasuredTests cannot write its CSV from the sandboxed test host).
