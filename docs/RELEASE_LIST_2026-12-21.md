# Release list A1–A10 (owner 2026-12-21) — execution record

Each item names its commit and what was verified. "Done" means done on the agent's side; nothing here was pushed or run
on CI until A10.

| Item | State | Commit | Verified |
|---|---|---|---|
| A1 E-mail, all formats and attachments, Mac and phone | Done | 50a6607f (+ mail ports ca98a6cf, 4d5e4f97) | PhoneMailAttachmentTests, EmailPersonaCasesTests (18 cases, nine personas) |
| A2 Claim-list check: every claimed format read from a real sample | Done | 0849d23a, b96517da | ClaimListCheckTests (NSF 45 notes, PST 1,000, Keynote/Pages/Numbers, ics, vcf, mp3) |
| A3 Risk-based review of machine readings | Done | 36ffb41b, 33eb0147 (disclosures) | MachineReadingRiskTests, review suites (118 + 10) |
| A4 Online AI check of machine readings | Partly by A3 (printed / handwritten judgement) | 36ffb41b | parse + rule tests; the live send needs Online with a key |
| A5 Real handwritten scans | Done | this record | HandwritingScanTests (below) |
| A6 36 world cases | Open | — | — |
| A7 SVG, EMF/WMF wording, phone locked message, CJK advanced search | Open | — | — |
| A8 Disclosures in 10 languages | Partly (A3 disclosures translated, 33eb0147) | — | — |
| A9 Release checker: "82 passed, 2 failed" must not pass | Done earlier | c64004ab (2026-12-18) | scripts/tests/test_release_check.py 25/25 on 2026-12-22: OPEN, exit 1 |
| A10 Push, CI, walks, OCR pack, persona rerun, freeze | Open — push to be confirmed | — | — |

## A5 — real handwritten scans (2026-12-22)

Six public scans from Wikimedia Commons (their licences there; not committed — fetched to `/tmp/kals-handwriting`, the
test is skipped without them), each added to a case through the real intake (CaseDocumentAdder → IngestCoordinator →
Apple Vision on this Mac) and put to the A3 rule. `KalsmritikoshTests/HandwritingScanTests.swift`, 6 / 6 passed.

| Scan | What it is | Vision read | Stored confidence | Held for a person |
|---|---|---|---|---|
| en-letter-trudeau.jpg | English letter, photographed, print-script | 52 words, **66 % word recall** against a person's transcription; "ane weel", "youn", "Thick of you of for in meting", "Маклідь доіну ?" (Cyrillic for "marriage going?") | 0.70 | yes — not judged (no Online) → waits; judged handwritten → "handwritten" |
| pl-letter-1859.jpg | Polish letter, 19th-century cursive | 61 words, partly right ("Kochana … Babunia"), much invented ("Baburiu Dobrnijho", "siotiten") | 0.70 | yes |
| de-kurrent-letter-1906.jpg | German Kurrent, 1906 | 145 words, almost all nonsense ("Asina miniz falikh maria!", "înš zů maina štacire") | 0.70 | yes |
| en-census-form-1860.jpg | handwritten census entry "Co Cavan Ireland" | "lerbarm Belanc" | 0.70 | yes |
| en-alphabet.jpg | hand-printed letters and digits | letters right, digits run together ("1213141516", "67891611") | 0.70 | yes |
| ms-lyrics.jpg | handwritten song lyrics | Thai characters, digits and an invented "Table: 2 rows × 2 columns" | 0.70 | yes |

What this shows:
- **Nothing in the reading itself says it is wrong.** Every line carries the same stored confidence (0.70 — the fixed value
  that the app marks as not measured), whether the reading is near-right or nonsense; Vision's own per-line confidence was
  measured on 2026-12-21 at 1.0 for handwriting. A rule based on the recogniser's confidence would have let every one of
  these through. Hence A3: a picture is used unchecked only when the online AI judged it printed; without Online it waits.
- **Wrong scripts appear** (Cyrillic in an English letter, Thai in a Malay one). The language check (OCRLanguageReport)
  flags such readings when the case has a language; here the case had none.
- All six stayed out of the case text (the resolver withheld them), each with the reason "not judged printed or
  handwritten yet", and "handwritten" once judged so.

Not measured here: the online judgement itself on these pictures (the test host has no network; it runs in the app with
Online on and the person's key). The parser of its reply and the rule are tested in MachineReadingRiskTests.
