# Five solved cases, five subjects — live run with the AI (2026-12-17)

Owner 2026-12-17: "check with more cases, each different, five different cases in different subjects". Each case was
worked through the Mac app (Debug build, disposable ledger, investigator profile, Online on the owner's evaluation key,
Opus 5.5): new case → documents added (import with AI labelling allowed) → Auto-fill → the eight questions of
`questions.json` asked in *Ask about this case*. The keys in `answer-keys.md` were written from the documents before any
run (commit f234a06d); the official keys stay outside the repository. Graded by the agent against the keys and, where
they differed, against the documents — **agent grading, not a person's**.

Runs: `new8-safety`, `real3-jfk`, `us7-evridiki` on the build of 85ec80c9 (runs 1–3); `new9-visa`, `new9-insider` on
the build of b6d546cf with the harness fixed (run 4). App code identical for the answer path (b6d546cf only changed a
test file and two settlement-rule filters split for the type checker).

## Result

| Case | Subject | Right | Partly | Correct refusal | Withheld wrongly | Wrong |
|---|---|---|---|---|---|---|
| new8-safety | food safety | 7 | 0 | 1 | 0 | 0 |
| real3-jfk | aviation | 7 | 0 | 1 | 0 | 0 |
| us7-evridiki | environmental crime | 6 | 0 | 1 | 1 | 0 |
| new9-visa | immigration fraud | 6 | 1 | 1 | 0 | 0 |
| new9-insider | securities | 7 | 0 | 1 | 0 | 0 |
| **All 40** | | **33** | **1** | **5** | **1** | **0** |

**38 of 40 correct (95 %), no confidently wrong answer.** Every answer was checked to belong to its own question.

- *Partly* — visa q7: the scheme is right; the app declines to say the name-misused person is the Cisco employee ("No
  document names that person…"). The key draws that link by inference (two visas obtained with that employee's
  signature); the caution is defensible but leaves half the question open.
- *Withheld wrongly* — Evridiki q3: "(The AI's conclusion is not shown: the date in it is not in any checked quote or the
  app's arithmetic.)" The checked statements shown are complete and right; the hidden date was most likely 11 March 2019
  ("the following day" after the 10 March arrival; "on or about March 11, 2019" in the May release — a quote not among
  q3's checked quotes). The disposable ledger is gone, so the withheld text cannot be read back; **not changed** — the
  date check is the evidence contract and is not loosened on a guess. Failure direction: an answer held back, never a
  wrong one shown.

**Latency (run 4, real):** 5–45 s per question, one at 65 s (insider q7). Auto-fill: about 6 minutes for 4 documents.
The 475–720 s figures of runs 1–3 were the harness, not the app (below).

## Defects found

Fixed (830da72c):
1. Every AI case answer said "The full confidence details were not produced for this answer." next to "Confidence:
   strong" — the quote-checked answer has no expert report; its quote check is its evidence now.
2. A follow-up suggestion wrapped a question in a question, cut inside a word: "What evidence is still missing about
   What was the name of Prasad's company, and how much did he c?" — offered as the question itself, cut at a word.

Confirmed working (fixes of dee10e04 on real cases): the insider money report lists 18 auto-filled records "awaiting your
review — not in the figures above"; nothing unreviewed enters a figure. The Auto-fill notice says so.

Open — recorded, not changed (they touch the evidence gate's design; for the owner):
3. **"Conflicts: N" is the case's count, not the answer's.** The same number stands under every answer of a case
   (Evridiki 3: the flag, Edmund/Edmond Falgowski, "Liqumar"), including answers about none of them; insider q7 shows
   "3 conflicts found by AI" beside "Searched 18 other passages in 4 sources: none contradict this answer". Showing every
   case conflict is the conservative reading of "conflicts are never averaged away"; scoping it to the answer is a
   product decision.
4. **"N passages may contradict this answer" fires on simple agreeing answers and saturates at 5** (visa q2, a one-date
   answer: 3; eleven answers show exactly 5).
5. **Duplicate money records** — the rule pass and the AI each record the same amount ($3.2M, $2M, $1.3M twice in the
   insider case). Both await review and stay out of the figures, so no figure is wrong; the list is longer than it needs to be.
6. **Refusals do not point to the near miss** — PCA q8 / Evridiki q8 / insider q8 say only "No statement in the case's
   documents answers the question" where a document says restitution or sentencing is to be set later.
7. **Entities** — PCA's map lists "COAs", "Blakely", "Georgia", "Consumer Protection" under people and organisations.

## Harness defects (fixed in scripts/eval/five-cases-live.sh)

- The Ask sheet keeps only its latest answers in the accessibility tree, so counting answers stopped rising and each
  question waited for the 540/720 s cap. Now: done when the question's own text has an answer line after it and nothing is
  busy, then up to 3 minutes for the second AI check.
- Auto-fill's line was read while "Auto-filling the case… 0/4" still showed (empty `auto-fill:` lines for PCA and
  Evridiki). Now it waits for Auto-fill's own result line.
- Earlier the same day (run 3): questions typed while an answer was still being written were not sent — the harness now
  waits for an idle sheet, clears the field and resends.

## Files

`<case>/answers.md` (answers with their evidence lines), `<case>/sheet-dump.txt` (the sheet's text, run 4 and Evridiki),
`<case>/*.png` (screens), `<case>/exports/` (the money report where the case has one). Spend: not metered here; the script's estimate is $1.5–2.5 per case on the owner's
evaluation key across the runs.
