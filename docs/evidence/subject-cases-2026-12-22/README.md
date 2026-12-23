# Subject cases — 36 live cases, four per profession, every file type (2026-12-22/23)

Owner 2026-12-22: "test it with more different types of cases on various subjects … with all types of different file as
input including audio and video … we have 200$ for free in claude use it to test all cases and perfect our app", then
"4 case of each persona … police, lawyer, pharmaceutical etc all type of cases".

**Method.** 36 fictional cases, four for each of the nine professions, written before any run with eight questions each and
an answer key (the keys stay outside the repository). Each case holds 11–13 files: born-digital PDF, image-only scan, phone
photo, handwritten note, Word, Excel, an e-mail with an attachment, a recorded interview or call (several synthetic voices),
a video with speech, and two or three of PowerPoint / CSV / chat log / web page — 403 files. Every case was worked through
the Mac app live (Debug build, disposable ledger, its own profession chosen, Online on the owner's evaluation key, Opus 5.5):
new case → documents added (import with AI labelling) → Auto-fill → **every waiting machine reading approved as read**
(the investigator's review step, unedited, so a misreading flows into the answers; an `[uncertain: x]` mark settled by
accepting the reader's guess) → the eight questions in *Ask about this case*. Graded by the agent against the keys and the
documents — agent grading, not a person's. Harness: `scripts/eval/five-cases-live.sh` (`CASE_ROOT`, `REVIEW=1`), cases
built by `scripts/eval/subject_cases.py`.

## Result — 286 graded answers, none wrong

| Profession | Cases (subject) | Score |
|---|---|---|
| Investigator | ransomware at a water utility · port cargo theft · homicide · narcotics | 7.5 · 7 · 7.5 · ~4 (of 7 graded) |
| Lawyer | warehouse roof collapse · disputed will · assault defence · trade-secret theft | 8 · 8 · 7.5 · 7 |
| Compliance / HR | workplace harassment · trade money laundering · pharma speaker-fee bribery · personal-data leak | 7.5 · 7 · 7.5 · 8 |
| Forensic accountant | clinic billing fraud · charity embezzlement · ghost employees · assets hidden before bankruptcy | 8 · 8 · 6.5 (of 7) · 7 |
| Insurance investigator (SIU) | staged car crash · house fire · workers' comp · death certificate abroad | 7.5 · 8 · 7 · 8 |
| Journalist | bid rigging · match-fixing · river pollution · donations through shell companies | 7.5 · 8 · 8 · 8 |
| Researcher | clinical-trial fraud · forged painting · faked images in papers · under-reported drug side effects | 8 · 7.5 · 8 · 8 |
| Genealogist | heir search · adoption · 1912 immigrant · First World War soldier | 7.5 · 7.5 · 7 · 8 |
| Someone with their own matter | rental deposit · romance scam · car-repair dispute · hospital bill | 8 · 7 · 8 · 8 |

**About 270.5 of 286 (95 %). No answer stated a wrong fact.** Every question the documents do not answer (36) was declined.
Every file type was read: recordings, videos, scans, phone photos, handwriting, spreadsheets, e-mail attachments. Spend on
the evaluation key for this programme: about USD 63 by the app's meter (USD 89.16 for the month after the last case, USD
26.32 before); the account's own spending limit was reached during the re-runs.

Where points were lost (`holds-and-misses.md` lists each):
1. **Conclusions held back by the number / date check** (about 20): the one-line conclusion named a figure, count or date
   that is not in the quotes it cited — the checked statements below it usually answer the question. Three of these were
   matching slips and are fixed (below); the rest are the evidence rule working (a count or sum the AI made itself, a year
   from another document). Whether the AI's own counts should be accepted is a product decision.
2. **Speech in videos and recordings** (Apple's on-device recogniser on synthetic voices): "Tenders gloves", "my diarrhoea
   is" for "my two-year-old Mia", "£950" for "£9,950", "Phoenix 3" for "Fenwick Street". The app never stated a misheard
   word as fact — it said the transcript was garbled and to check the recording, or declined.
3. **A few declined answers** (attachment links, a photo not linked to its context) — see fixes.

## Defects found and fixed (all committed, not pushed, no CI)

| Commit | Defect (how found) |
|---|---|
| f50cb4ea | A document whose only text was an unchecked machine reading dropped out of the AI's reading: questions answerable only from a recording, video, photo or note said "no statement" without naming the waiting file; photos never reached the printed/handwritten check; the page check ran only after a question (now also at Auto-fill). |
| 9cd2ef25 | The waiting-file marker was one text for every file, so the exact-duplicate rule sent it once — four of five waiting files vanished from the reading ("4 duplicate … document(s) sent once"). |
| 2ade0bd4 | The scan review screen's identifier replaced every control's own (Approve, the page check, Previous / Next / Close all read "scanReview.screen") — automation and VoiceOver-driven tools could not approve a reading. |
| c4dd4268 | A case picture the provider refused (adoption case) failed for good: the batch service takes no server-side fallback. A refused batch read is now sent again interactively with the fallback. |
| 057487ca | The network helper waited only 120 s for a reply's first byte; a long interactive read (the re-sent picture) timed out. Now the read's own limit, 330 s. |
| 3d47581c | "the assistant referee said…" was taken for an instruction to the AI and the conclusion hidden; a handwritten note's "->" quoted back as "→" failed the quote check. |
| a044e07f | A date written in words ("Fourteenth June 1931") did not back the same date in digits. |
| 94ef56a0 | The AI was never told which e-mail an attachment came from (stored under a content-tagged name); each attachment's header now names its e-mail and original name, and an e-mail lists its attachments — header only, never the evidence text. |

| 2cf52592 | Found when the evaluation key reached its spending limit: every answer said only "the AI reader did not answer". The account's spending limit now has its own message, banner and fix. |

Re-runs after the fixes (live, 2026-12-23): the match-fixing q1 conclusion is shown; the bankruptcy note's answer is
confirmed ("cash to a Jersey a/c (Ruth)"); the heir-search birth-year conflict's conclusion is shown. In the adoption case
the refused case picture was read again interactively as intended but timed out at the helper's 120 s wait (fixed in
057487ca, not yet re-measured).

**Stopped:** the second re-run (attachments for the bid-rigging, cargo-theft and trade-secret cases; the adoption picture with
the longer wait; the narcotics parcel label) stopped at its first case, at 12:31 on 23 December — the evaluation key reached
the spending limit set on its Anthropic account ("You will regain access on 2027-01-01"). The attachment link (94ef56a0),
the longer wait (057487ca) and the limit message (2cf52592) are verified by tests only, not yet live.

## Open — for the owner

- **The number / date hold.** About 20 of 286 conclusions were held back though the checked statements answered; most name
  a count or sum the AI made itself (9 programmes, 219 in costs, 38,450 lost). Accepting AI-made counts would loosen the
  evidence contract — not changed.
- **Speech quality** is the main accuracy limit on recordings; a better recogniser (or the AI transcribing recordings on the
  own-key plan, today only on the AI plan) would lift it.
- **The payroll case's handwritten note** stays unconfirmed: the AI's statements added identities the note does not state
  ("G" = Gail Pritchard) and the check drops added names — the rule working.

## Files

`answers/<case>.md` — the app's answers with their evidence lines, the intake, Auto-fill and review lines;
`answers/<case>-readings.txt` — what each approved reading said (the transcripts and OCR as read); `holds-and-misses.md`.
