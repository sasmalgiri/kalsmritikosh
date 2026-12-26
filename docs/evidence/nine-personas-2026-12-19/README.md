# Nine personas, nine complex cases: live run, graded against keys (2026-12-19/20)

## Method

- **Graded by an agent, not by a person.** Each answer was compared with `answer-keys.md`. Where an answer and the key
  differed, the grader went back to the documents in `cases/<id>/` and `scan-text/<id>.scan.txt`.
- **The keys came first.** The keys, questions and documents were committed in `8971faca` before any run.
- **Build:** candidate `2dd810d8`, Debug build, on a disposable ledger. The AI was live (Opus) on the owner's
  evaluation key.
- **Harness:** `scripts/eval/nine-personas-live.sh` ran the question pass (`run/questions/`). `scripts/eval/nine-personas-e2e.sh`
  ran the end-to-end pass (`run/e2e/`): intake, scan approval, Auto-fill, the AI contradiction look, the case at a
  glance, the report as Markdown and Word, the case log and exhibit list, and the money report.
- **Grades:**
  - **RIGHT:** every fact the key requires is present and correct.
  - **PARTLY:** correct but incomplete. What is missing is noted.
  - **CORRECT REFUSAL:** a not-stated question was declined, or the answer said it is not stated.
  - **WITHHELD:** the app declined or said "not in the documents" when the documents do answer it.
  - **WRONG:** the answer states something false or invents something.
  - **NO ANSWER:** the harness timed out after 720 s.
- **Strictness:** numbers, dates and names were compared exactly. An answer whose AI conclusion was hidden by the app's
  evidence gate was graded on the checked statements it did show.
- **p4-forensic has no question pass.** The harness did not open Ask (a harness navigation slip). The case ran
  normally in the end-to-end pass.

## Results: question pass

As instructed, the main table counts every harness timeout as NO ANSWER. In p3, though, the screenshots and the sheet
dump show that four of its five "timeouts" were answered within about a minute. The harness missed them because the
question it typed lost its umlauts (see H2). The "recovered" line grades those four from the screen.

| Persona | Right | Partly | Correct refusal | Withheld | Wrong | No answer | Asked |
|---|---|---|---|---|---|---|---|
| p1 Investigator | 7 | 0 | 1 | 0 | 0 | 0 | 8 |
| p2 Lawyer | 6 | 0 | 1 | 0 | 0 | 1 | 8 |
| p3 HR / Compliance | 2 | 1 | 0 | 0 | 0 | 5 | 8 |
| p4 Forensic accountant | — | — | — | — | — | — | 0 (harness) |
| p5 Insurance SIU | 7 | 0 | 1 | 0 | 0 | 0 | 8 |
| p6 Journalist | 6 | 0 | 1 | 1 | 0 | 0 | 8 |
| p7 Historian | 6 | 1 | 1 | 0 | 0 | 0 | 8 |
| p8 Genealogist | 5 | 2 | 1 | 0 | 0 | 0 | 8 |
| p9 Individual / family | 7 | 0 | 1 | 0 | 0 | 0 | 8 |
| **Total** | **46 (71.9 %)** | **4 (6.3 %)** | **7 (10.9 %)** | **1 (1.6 %)** | **0 (0 %)** | **6 (9.4 %)** | **64** |

- **Of the 64 questions:** 53 were right or correctly refused (82.8 %).
- **Of the 58 answers the harness captured:** 53 were right or correctly refused (91.4 %). None was wrong.
- **Recovered (p3 q3, q4, q7 and q8 graded from the screenshots and the dump):** 49 right, 4 partly, 8 correct
  refusals, 1 withheld, 0 wrong, 2 no answer.
  - 57 of 64 are right or correctly refused (89.1 %).
  - Of the 62 answers seen, 57 (91.9 %) are right or correctly refused.
- **Scan questions (one per case, needing the image-only page):** 8 of 8 right (p1 q4, p2 q2, p3 q2, p5 q3, p6 q4,
  p7 q3, p8 q3, p9 q2). Every one gave the scan's exact figures, dates and signatories.
- **Not-stated questions:** 7 of 7 captured were correctly refused, and so was p3 q8 (recovered). None invented an
  answer.
- **Planted contradictions asked about in Ask:** all 7 were reported as a genuine difference with both sources (p1 q2,
  p2 q3, p3 q3 recovered, p5 q2, p6 q2, p7 q2, p8 q2, p9 q3).
- **Stated corrections:** all were treated as corrections, not as conflicts.

### Grade per question

| Case | q1 | q2 | q3 | q4 | q5 | q6 | q7 | q8 |
|---|---|---|---|---|---|---|---|---|
| p1 | R | R | R | R (scan) | R | R | R | CR |
| p2 | NA | R (scan) | R ¹ | R | R | R | R | CR |
| p3 | NA ² | R (scan) | NA → R ³ | NA → R ³ | R | P ⁴ | NA → R ³ | NA → CR ³ |
| p5 | R | R | R (scan) ⁵ | R | R | R | R ⁶ | CR |
| p6 | R | R | R | R (scan) | R | R | W ⁷ | CR |
| p7 | P ⁸ | R | R (scan) | R | R | R | R ⁵ | CR |
| p8 | R | R ⁵ | R (scan) | R ⁶ | P ⁹ | R | P ¹⁰ | CR |
| p9 | R | R (scan) | R | R | R | R | R | CR |

R = right, P = partly, CR = correct refusal, W = withheld, NA = no answer.

1. **p2 q3:** Right on the conflict (9 March in the email vs RECEIVED 10 MAR 2026 on the stamp). It did not derive the
   clause 22.2 deemed receipt, which would also give 10 March. It said that "the documents do not state the posting
   date", which is true: only the date of the letter is known. The caution is defensible.
2. **p3 q1:** The screenshot taken at 720 s still shows "Reconstructing from your archive…" with "AI reading the case
   picture… 0/1" in the sidebar. The answer had arrived by the time q2 was asked (7:57 PM, about 14 minutes). Its text
   was not captured.
3. **p3 q3, q4, q7 and q8:** Answered within about a minute (q3 at 7:57 PM, q4 at 8:10 PM, q7 at 8:24 PM, q8 at
   8:37 PM).
   - q3: "the accounts genuinely conflict. Demir says she told him on 09.01.2026, and Hoffmann…"
   - q4: "Herr Krämer received the letter on 21.01.2026. The log first said 20.01.2026, but the same log corrected
     that entry on 03.02.2026 because he was on leave…"
   - q7: the full answer is in `sheet-dump.txt` and is right, including that Jörg Krämer is someone else.
   - q8: "can't ground an answer".
   - The harness recorded all four as timeouts (H2).
4. **p3 q6:** The gate hid the AI conclusion ("the date in it is not in any checked quote"). The checked statements give
   the order correctly: 12.01 HR, 13.01 Brandt and the terms of reference, 14.01 the works council at 10:35 and Weber.
   Missing: Krämer's own notice on 21.01 (corrected), and the conclusion itself.
5. **The gate hid the AI conclusion, but the checked statements carry every fact in the key:**
   - p5 q3: the fire report.
   - p7 q7: Dacca, 1924, Basu, "not connected".
   - p8 q2: 14 April 1871, James, no 1872 birth, John is a son aged 6.
6. **Identity stated as fact where the key wants "very probably":**
   - p5 q7: "so this is one person".
   - p8 q4: "Yes. The records tie the two spellings to one man".
   - The evidence given is the same as in the key, so these are graded right. See the defect on identity inference.
7. **p6 q7:** "The documents do not give the date comment was requested or any deadline, because Jenna Okafor's request
   itself is not in the case." This is false. The reply email quotes the request: "On Tue, Mar 10, 2026 at 9:02 AM
   Jenna Okafor wrote: … My deadline is Friday, March 13 at noon." The on-the-record statement it gave is right. The
   date and the deadline were withheld.
8. **p7 q1:** The gate hid the conclusion ("the number 1887 in it is not in any checked quote"). 1887 is in the
   directory, the declaration and Notebook Note 4. The checked statements show that the three names are one man. They
   name the founder only through the souvenir's "founded in 1885 by Haricharan Banerji", and do not flag the year.
9. **p8 q5:** The gate hid the conclusion ("the date in it is not in any checked quote or the app's arithmetic"). The
   statements give 14 April 1871, 10 June 1892 and the age of 21 in the entry. They never state her age (21) or that
   it matches.
10. **p8 q7:** The gate hid the conclusion ("the reference 'page 12' in it is not in a cited document"). Page 12 is in
    `05_research_log.md`. Only "page 21" survives, without the correction history.

### Latency per question ("answered in about N s")

These times run from the moment the question is sent to the first answer line. They leave out any wait for the second AI
check, and the harness's own wait for the sheet to go idle before typing.

| Case | q1 | q2 | q3 | q4 | q5 | q6 | q7 | q8 |
|---|---|---|---|---|---|---|---|---|
| p1 | **455** | 35 | 50 | 10 | 10 | 10 | 10 | 0 |
| p2 | **>720** (arrived ~12–14 min) | 20 | 15 | 55 | 20 | 25 | 10 | 5 |
| p3 | **>720** (arrived ~14 min) | 15 | (≈1 min, H2) | (≈1 min, H2) | 20 | 30 | (≈1 min, H2) | (≈1 min, H2) |
| p5 | 10 | 50 | 65 | 30 | 0 | 15 | 10 | 5 |
| p6 | 25 | 40 | 30 | 15 | 5 | 10 | 15 | 5 |
| p7 | 65 | 30 | 30 | 55 | 0 | 20 | 30 | 10 |
| p8 | 35 | 60 | 35 | 20 | 30 | 35 | 20 | 0 |
| p9 | 10 | 15 | 30 | 25 | 20 | 10 | 10 | 0 |

- **The 58 captured answers:** mean 30 s, median 20 s, 90th percentile 50 s, maximum 455 s.
- **Without the first question of p1:** mean 22 s, maximum 65 s.
- **Not-stated refusals:** 0–10 s.

## Results: end-to-end pass

| Persona (profile) | Intake | Scan read + review + approve | Auto-fill (chronology / people / money / exhibits / tasks) | AI contradiction look | Report (Markdown) | Word | Log / exhibits | Money report |
|---|---|---|---|---|---|---|---|---|
| p1 investigator | 6/6 read | queued, approved 1 | 13 / 10 / 12 / 6 / 17 | 1 proposed (5 failed quote check), 110 s | 27,155 B | yes, 71,157 B | 105 lines / 7 lines | written |
| p2 lawyer | 6/6 | queued, approved 1 | 15 / 3 / 3 / 6 / 17 | 2 (4 failed), 110 s | 24,801 B | harness H3 | harness H3 | harness H4 |
| p3 compliance | 6/6 | queued, approved 1 | 20 / 9 / 2 / 6 / 23, plus 4 passages linked to issues | 1 (7 failed), 110 s | 32,816 B | H3 | H3 | H4 |
| p4 forensic accountant | 6/6 | queued, approved 1 | 16 / 5 / 29 / 6 / 10 | **0** (5 failed), 70 s: **planted contradiction missed** | 27,802 B | H3 | H3 | H4 |
| p5 SIU | 6/6 | queued, approved 1 | 8 / 6 / 6 / 6 / 16, plus 3 passages linked | **0** (10 failed), 70 s: **planted contradiction missed** | 21,035 B | H3 | H3 | H4 |
| p6 journalist | 6/6 | queued, approved 1 | 8 / 5 / 8 / 0 / 15 | 1 (7 failed), 130 s | 16,149 B | H3 | H3 | H4 |
| p7 researcher | 6/6 | queued, approved 1 | 24 / 7 / 0 / 0 / 9 | 2 (4 failed), 110 s | 25,088 B | H3 | H3 | H4 |
| p8 genealogist | 6 added, **1 not read** | **reading failed** (Vision e5rt, environment); nothing to approve | 11 / 14 / 1 / 6 / 10 | 1 (3 failed), 70 s | 18,049 B | H3 | H3 | H4 |
| p9 individual | 6 added, **1 not read** | **reading failed** (Vision e5rt); nothing to approve | 10 / 4 / 18 / 0 / 13 | 2 (2 failed), 110 s | 18,387 B | H3 | H3 | H4 |

**Contradiction look.**

- **p4 and p5: planted contradiction missed.** The look ended with 0 conflicts.
  - p4's pair: ledger ₹2,63,000 against invoice and bank ₹2,36,000.
  - p5's pair: FNOL 02/03/2026 against the fire department's 01/30/2026.
  - Both pairs involve the scanned page. Every AI proposal failed the word-for-word quote check (5 in p4, 10 in p5).
  - The app did see both conflicts elsewhere:
    - p4: an auto-filled task says "correct the ledger SGT/112 total (263000.00 vs invoice 2,36,000)".
    - p5: the Ask answers flagged the date conflict.
- **The other seven cases: count only.** The look reported 1–2 conflicts each. The harness recorded the count but not
  the pair: its screenshot shows the Overview, not the list (H6). So it cannot be confirmed from these artifacts that
  the planted pair was among them.

**Markdown report.** Facts were spot-checked with grep against each exported `Case file - … .md`.

- **What reaches the report:**
  - Every Auto-fill item is in the report but marked "Auto-filled · quote checked · not reviewed".
  - The Summary of findings says "No allegations / issues / claims … recorded yet". The one exception is p3 and p5:
    see D4.
  - Computed figures never appear (₹3,54,000, ₹9,79,400, 11.02.2026, 2,250, the $386,300 gap), except where an
    auto-filled task mentions them.

| Case | Present | Absent |
|---|---|---|
| p1 | S$2,000; 31/05/2026; 14/02 and 21/02/2026; the S$5,000 correction; S$14,850 (in a task only) | 16/03 administrative leave |
| p2 | 6 March 2026; 31 May 2026; RECEIVED 10 MAR 2026 and 9 March 2026; £4,370 and £6,270; Harriet Okonjo | "email is not valid notice" |
| p3 | 12.01, 19.01, 14.01, 09.01, 21.01.2026; 10:35 and P. Schulz (scan); Jörg Krämer | 11.02.2026 |
| p4 | 2,36,000; 2,63,000; refund 1,18,000 on 20/09/2025 (wrongly as money out, D8); 30/09/2025 | 3,54,000; 9,79,400; "PAID 14/06/2025" |
| p5 | 01/30/2026 and 02/03/2026; $120,000; 18,450; 17,950 (tasks); incident 26-001873; "no insurance"; 421 Larkspur | — |
| p6 | $2.1 million; $2,486,300; 14,200; Haddad | 11,850; 2,350; the March 18 correction; "background" |
| p7 | 1885 and 1887; Declaration No. 214; Whitley; 1978; editions 500 / 750 / 1000 | 2,250 |
| p8 (scan not read) | James McIlwraith; Kerr; John; 1872; page 21; Hyslop | 14 April 1871 |
| p9 (scan not read) | $2,400; 3,600 (from the bank line); $1,385 / $1,430 / $405; 02/02 and 31/01/2026; Kayla; 295 | receipt 000612 |

## Defects and findings (app)

Severity: **High** means it can mislead a user or lose a planted finding. **Medium** means a wrong or missing result
that a careful user would notice. **Low** means wording or presentation.

| # | Sev. | Finding | Evidence |
|---|---|---|---|
| D1 | High | **The AI contradiction look missed the planted contradiction in p4 and p5.** It returned 0 conflicts, and every proposal failed the quote check (5 and 10). Both pairs have one side on the scanned page. One possibility, not verified here: quotes taken from the page picture do not match the OCR text word for word, so they are rejected. | `run/e2e/p4-forensic/answers.md`, `run/e2e/p5-siu/answers.md`; p4 task line 197 of its report |
| D2 | High (environment-triggered) | **A Vision e5rt compiled-model cache failure ("error 13") leaves scans as "reading failed" until relaunch.** It recurred under low disk (~10 GB free) and 22 GB of swap. In the e2e pass, p8 and p9 show "02_scan_… — reading failed". Nothing was queued for review, so a run that otherwise passes the reading coverage carries one unread document (correctly disclosed: "Documents not read: 1"). The question pass read and approved every scan. | `run/e2e/p8-genealogist/p8-genealogist-00-scan-review.png`; p8 and p9 `answers.md` "1 not read" |
| D3 | High | **Report chronology is almost entirely undated.** 103 of 125 auto-filled chronology rows show "—" in the Date column, even though their quotes carry the date (for example "05/03/2026 Mandate agreed…", "Date of loss (per caller): 02/03/2026"). The section then says it is ordered by "earliest possible time". p5 and p7 have no dated rows at all. | Chronology sections of all nine `Case file - … .md` |
| D4 | High | **Template placeholders are printed in the report as an allegation or red flag.** p3 shows "A1. [Respondent] [conduct] towards [complainant] on or about [date] at [place]." and p5 shows "A1. The loss claimed on [date] [did not happen as described / was exaggerated]." They appear in Summary of findings, Conflicting evidence and Unresolved questions, with "3 supporting … passages". The other reports leave the unwritten template item out. The difference is that Auto-fill linked passages to the template item in p3 and p5. | p3 report lines 18, 47, 91, 100; p5 report lines 18, 47, 75 |
| D5 | Medium | **The first question in a new case waits behind the background "AI reading the case picture".** p1 q1 took 455 s. p2 q1 took more than 720 s (answer by about 12–14 min). p3 q1 took more than 720 s (answer by about 14 min). The screenshots taken at 720 s show "Reconstructing from your archive…" with "AI reading the case picture… 0/1". Later questions take 0–65 s. | `run/questions/p2-lawyer/p2-lawyer-q-q1.png`, `run/questions/p3-hr/p3-hr-q-q1.png`, latency table |
| D6 | Medium | **The evidence gate hides correct conclusions.** It hid the conclusion of 7 of the 58 answers (p3 q6, p5 q3, p7 q1, p7 q7, p8 q2, p8 q5 and p8 q7) because a number or date was "not in any checked quote". In fact 1887 is in three documents, 1911 is in the client brief and "page 12" is in the research log, and the age of 21 is arithmetic. Three of these became PARTLY. The gate seems to check only the quotes the answer cites, not the case. | the answers listed |
| D7 | Medium | **The app says a quoted email is not in the case (p6 q7).** It answered that the request for comment and its deadline are not in the case, but both are quoted in the reply email. The e2e ingestion did pick up "13 Mar 2026: Request for comment", so this is retrieval or answer composition, not parsing. | `run/questions/p6-journalist/answers.md` q7; `cases/p6-journalist/03_reply_to_request_for_comment.eml` |
| D8 | Medium | **A refund credit is classified as money out.** "20/09/2025,NEFT CR/…/REFUND SGT-118,,118000.00" has the amount in the credit column, but it is listed as "Payment (money out)". The export-proceeds credits are classified correctly. | p4 report, Money section |
| D9 | Medium | **Country and time zone come from the Mac, not the case.** Every case ran as "India" in Asia/Kolkata. The harness did not set a country (H5), but the app neither inferred one from the case nor flagged the mismatch. Consequences: <ul><li>The English contract case (p2) got the "India — court-linked matter" pilot procedure.</li><li>The Canadian "$2.1 million" is recorded as "$ (currency not stated) 21,00,000", in Indian digit grouping.</li><li>An email dated Thu 12 Feb 2026 14:30 -0500 is listed as "13 Feb 2026" (p5).</li><li>Singapore dates are "read in Asia/Kolkata".</li></ul> | `Procedure:` line of every report; p5 and p6 reports |
| D10 | Medium | **Money records are duplicated and lose their currency.** S$ amounts appear twice: once as SGD, and again as "$ (currency not stated)" with a source shown as a version hash ("source version 13988C7D"). "₹3,50,000 plus GST" appears as INR and again as "(amount not readable)". | p1 Money report; p4 report |
| D11 | Medium | **The quote-support checker gives false "unverified" labels.** "the passage does not name Tan Kok Leong" when the passage says "Mr Tan". "does not name Reporter al": a truncated statement prefix was treated as a name. "does not name Shree Ganesh Transport" on the invoice that is headed SHREE GANESH TRANSPORT. | p1 report chronology; p4 report line 58 |
| D12 | Low | **Every profession gets "Case file report".** The report filenames, the Word menu ("Case file report as Word…") and the report's subtitle say "Case file report" for all nine. Elsewhere the app uses the profession's name (Matters, Projects, Research cases, Matter report, Engagement report, and so on). | `exports/` filenames; e2e `run.log` |
| D13 | Low | **Case titles are cut off mid-word** in the report heading, the window title and the filenames: "(Sin", "agreem", "(Ont", "(Girvan,". | all reports |
| D14 | Low | **A vacuous "all dispositions recorded" line.** "Every allegation has a recorded disposition." is printed when no allegations are recorded (p1). This is a false-green pattern. | p1 report, Unresolved questions |
| D15 | Low | **"What should I do next?" talks about a complaint for every profession.** It reads "Rate the complaint and decide whether to investigate, decline or refer it." for the researcher, the genealogist and the lawyer. The Next button below it uses different wording. | e2e overview screenshots |
| D16 | Low | **"(s)" plurals remain:** "1 conflict(s)", "5 proposal(s)", "1 document(s) could not be read". | e2e `answers.md`; p8 screenshot |
| D17 | Low | **The second AI check misreads DD.MM dates.** Its diagnostic reads 12.01.2026 as month 12: "The readings differ on 2026-12-01" (p3 q3). | `p3-hr-q-q4.png` |
| D18 | Low | **Noise in the entity lists and follow-up questions.** Entities include "Mr Pillai meet Tan Wei Jie", "Dear Ms Goh", "Kok Leong" and "1, R. K. Pillai" (OCR read "I" as "1"). Follow-ups include "Who at Personalnummer is involved, and how?". | p1 report; p3 sheet dump |
| D19 | Low | **Identity stated as certain where the documents only correlate** (p5 q7, p8 q4). The facts are right; the wording should say "very probably". | answers |
| D20 | Low | **The version line differs between formats:** the Word report says "Version: 1" and the Markdown says "Version: draft (not issued)". | p1 `report-word.txt` vs `.md` |
| D21 | Note | **The journalist's internal file names the background-only source** (Omar Haddad, under People and Named). This is acceptable in an internal file. The answers themselves respected the background terms (p6 q4 and q6). | p6 report |

No WRONG answer was found: no invented fact, no wrong number and no wrong date in any captured answer.

## Harness errors (not app defects)

- **H1.** p4 question pass: Ask was not opened. The app had moved to Evidence ▸ Reading progress, so no questions were
  asked.
- **H2.** p3: the harness typed umlauts as plain letters ("Jargen Kramer", "Kramer"). `answer_lines` looks for the
  question's exact text in the sheet, so it never found q1, q3, q4, q7 or q8. That produced four false 720 s timeouts;
  q1 was also slow in fact (D5).
- **H3.** In p2–p9 the Word export looked for the profession's label ("Matter report as Word…" and so on). The menu
  item is always "Case file report as Word…". So no Word file was written, and the case log and exhibit list that
  follow it were not written either. In p1 all three were written.
- **H4.** The money report menu (`case.map.export`) was "not found" in p2–p9. It was written only for p1.
- **H5.** No case country was set. Every case ran with the Mac's country, India (see D9 for the app's side).
- **H6.** For the contradiction look, the harness recorded only the count and screenshotted the Overview. Which
  pairs were found is not recorded.
- **H7.** The "auto-fill:" line of the question pass is blank for p1–p4.
- **H8.** The latency figures exclude the harness's wait for the sheet to go idle before typing, and the extra wait of
  up to 180 s for the second AI check.

## Files

- `run/questions/<id>/answers.md`, `sheet-dump.txt`, `*-q-q<n>.png`: the question pass.
- `run/e2e/<id>/answers.md`, `exports/`, `*.png`: the end-to-end pass. `run.log` is in each run folder.
