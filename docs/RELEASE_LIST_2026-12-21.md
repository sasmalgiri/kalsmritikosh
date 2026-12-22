# Release list A1–A10 (owner 2026-12-21) — execution record

Each item names its commit and what was verified. "Done" means done on the agent's side; nothing here was pushed or run
on CI until A10.

| Item | State | Commit | Verified |
|---|---|---|---|
| A1 E-mail, all formats and attachments, Mac and phone | Done | 50a6607f (+ mail ports ca98a6cf, 4d5e4f97) | PhoneMailAttachmentTests, EmailPersonaCasesTests (18 cases, nine personas) |
| A2 Claim-list check: every claimed format read from a real sample | Done | 0849d23a, b96517da | ClaimListCheckTests (NSF 45 notes, PST 1,000, Keynote/Pages/Numbers, ics, vcf, mp3) |
| A3 Risk-based review of machine readings | Done | 36ffb41b, 33eb0147 (disclosures), a2d71ed7 (broken text layer, found by A6) | MachineReadingRiskTests (6), review suites |
| A4 Online AI check of machine readings | Done agent-side: printed / handwritten judgement (A3) plus the AI's verdict on the Mac's reading (good / garbled / wrong language / unsure, v241); only printed + good is used unchecked; flagged pages get the AI's reading as a reviewer draft | 36ffb41b, ddda906f | MachineReadingRiskTests 8/8 + review suites (191 passed); the live send needs Online with a key (owner run) |
| A5 Real handwritten scans | Done | this record | HandwritingScanTests (below) |
| A6 36 world cases | Done | 9918cbf5 | WorldCasesTests 37/37 on round 3 (round 1: test/generator fixes; round 2: one app defect → a2d71ed7; round 3: nothing new) |
| A7 SVG, EMF/WMF wording, phone locked message, CJK advanced search | Done | 194f3b16, 5ff0a579, f383fe27 (+ 81907fe2 OLM entity fix) | ReleaseListA7Tests 5/5, StandaloneContinuityTests.lockedDevice, CJKSearchTests |
| A8 Disclosures | Done in English — owner 2026-12-22: this release ships English only (other languages kept, switched off) | 4ccf9e8e | InterfaceLanguageReleaseTests, Help/localization suites |
| A9 Release checker: "82 passed, 2 failed" must not pass | Done earlier | c64004ab (2026-12-18) | scripts/tests/test_release_check.py 25/25 on 2026-12-22: OPEN, exit 1 |
| A10 Push, CI, walks, OCR pack, persona rerun, freeze | Agent-side walks done: acceptance walk L1 47 passed / 0 failed / 2 stated limits (b1a60ff3); reader honesty on the 131-file corpus, five false "read" claims fixed (228486f4). Open: push and CI (owner's go), live persona rerun (Online key), freeze | 228486f4, b1a60ff3 | docs/evidence/gui-walk-2026-12-22/l1/l1-output.txt |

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

## A6 — world cases (2026-12-22)

`scripts/eval/world_cases.py` → /tmp/kals-world-cases; `KalsmritikoshTests/WorldCasesTests.swift`. 36 cases: nine persona
domains × four countries each (IN, DE, JP, BR, SA, CN — six cases per country), 232 files: Word letter, image-only receipt
scan, e-mail with a statement PDF and a phone photo attached, spreadsheet, a lawyer's ZIP with a nested ZIP and Word annex,
a password-protected PDF, handwriting (DE, BR), recorded interviews (journalist cases). Each case end to end through the
real intake on this Mac (Apple Vision): read → Needs attention → Scan readings to check → a person approves the receipt →
what Ask sends to the AI (the case reader's input).

| Round | Result | Found | Done |
|---|---|---|---|
| 1 | 23/37 | 13 statement PDFs (all IN and SA, 2 CN) not in what Ask sends: their Devanagari/Arabic/CJK text layer is broken, so the page is read from its picture and waits for a person — correct; the generator's country balance was 7/5 | test approves held pages as a person would; generator rebalanced |
| 2 | 37/37 | the held pages carried only "not judged printed", never "text layer disagrees": the risk check missed the broken-layer mark (kept on a native block) — with Online, such a page judged printed would have been used unchecked | a2d71ed7 |
| 3 | 37/37 | nothing new; 12 pages "text layer disagrees", 102 review rows, 99 waiting for a person; 4 interviews transcribed | — |

Not run here: the answer and the report themselves (they need Online; the test host has no network) — the A10 persona
re-run runs them live.
