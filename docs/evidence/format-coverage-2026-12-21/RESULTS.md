# Format coverage across seven countries: results (Mac, 2026-12-21)

**Owner question (2026-12-21).** Can the app read every format it claims, for cases from different countries and in
different scripts? When a file fails to parse, or is complex, a scan, a photo or handwriting, does the app actually ask a
person to check it?

This file has two parts:

- **After the fixes** (run 2026-12-21, 06:32–06:49 IST), with the **second round** (run 08:01–08:09 IST) at its top.
  This is the current state.
- **Before the fixes** (run 2026-12-21, 00:29–00:45 IST). This is the original record. It is kept unchanged below, with
  its defect list D1–D16.

## After the fixes

### Second round (2026-12-21, 08:01–08:09 IST)

The owner said "fix all" for what the first after-run left open. Five things were fixed, each in its own commit, and the
six corpus groups were run again (all 131 files, real Vision and real speech, each file in a case of its own country, the
non-Latin scans also with no country). All six groups passed with no known issue left: the D17 marker in the suite is now
a real assertion. `rows.json` and `matrix.md` are rebuilt from this run.

| Item | Commit(s) | What the run showed |
|---|---|---|
| **D17** speech language mislabel and the five-language limit | a9a8cb34, 8c1a0572 | The language is recorded only after a recogniser has produced the transcript, and it is that recogniser's language; the older recogniser's language is "known" only when it really read in the case's language. Before reserving a new speech language at the limit, the app releases reservations it no longer needs (never one in use, this Mac's languages last), logging each step. The run started with 5 of 5 reserved; en-US was released for pt-BR and de-DE for zh-CN. BR-voice.m4a was transcribed in pt-BR ("Construtora" read) and CN-voice.m4a in zh-CN ("王伟" read), both ready and unflagged. |
| Hindi scan PDF, case with no country | c5806fb8 | Root cause: the page reader renders at 300 dpi, where Vision reading the page *turned* scored best by leaving the Hindi lines out, and the text-area check found no areas in the turned frame, so the English reading passed. The turned reading is now measured against the upright text areas. The row now says "[hi-IN, en-US re-read], possibly wrong language", like the other 11 (12 of 12 flagged), and the page text itself holds the Hindi lines. A cached reading now also says the languages it was really read in. |
| Case list vs receipt | 72cb62ba | .ppt, .jsonl, the WhatsApp ZIP, the nested ZIP and the 7z now say "Read" on the case list, as the receipt says "fully read" (text and search ready, no structural reader for the type, nothing else limited). The case overview counts them as read. Real partials stay partly read: the two guessed-encoding CSVs, the sideways photo, the Arabic voice note, .mkv/.webm, and the ZIP with secret.txt ("Partly read — 1 file inside is password-protected: secret.txt"). |
| Locked Mac | ab27549e, 1bd0acc4 | File protection is unchanged. A phone-case import on a locked Mac now says "Nothing was imported: the Mac is locked, so the originals could not be written safely. Unlock the Mac and try again." (ten languages, machine drafts) instead of "an original changed". The vector index logs "not saved: the Mac is locked" (no content). The sealed-cache test is skipped with that reason on a locked Mac. |
| XML attribute values | 47999fe5 | DE-akte.xml: 3 of 3 keys stored and found by search (was 1 of 3). Each element's attribute values are one readable block at the element's path ("an: Bäckerei Schröder GmbH · betrag: 4.750,00 € · datum: 03.02.2026 · von: Jürgen Müller"). Bounded: no namespace declarations, values cut at 1,000 characters, 64 per element, 1,000,000 characters per document. HTML attributes are still treated as markup. |

Totals of this run (same counting as the table below): all keys stored **111** (was 108: BR-voice, CN-voice, DE-akte.xml);
some keys **1** (only the .xlsx formula total); no keys **3** (the Hindi and Arabic voice notes, the narrow strip); stored
but not searchable **0**; review queue **118 rows / 53 files** (unchanged); receipt unreadable **12**, fully read **86**,
needs review **33** (unchanged); phone all keys **77** (unchanged). Group times: text 26 s, office 32 s, mail 28 s,
pdf 167 s, images 87 s, media 81 s.

What this round did **not** change: the Hindi voice note is still written in Latin letters by the recogniser; the Arabic
voice note still has no Arabic transcriber on this Mac (correctly flagged); the phone app does not yet map "device locked"
to its own message when it imports a case (it still says the original changed); and the other "Still open" items below
stand. While these tests ran the Mac locked: IOSCompanionTests (drafts, previews, casePackage, disclosureHistory) and
ReviewerFixtureTests failed with Cocoa error 513 / writeFailed. These are protected writes refused by the lock, not code
changes. They were not gated in this round.

The sections below are the first after-run (06:32–06:49). Where the second round changed them, they say so.

### Short answer

- **Yes, a person is now asked to check every machine reading.** Each scan, photo, handwriting page and picture inside an
  Office file goes to "Scan readings to check". Each recording transcript and each Hindi/Arabic PDF with a broken text
  layer goes there too. Before the fixes, recordings, broken PDF layers and Office pictures were never sent.
- **Failed files now say the right thing.** Each of the 12 failed files (password, damaged, empty, unknown type) is
  listed under Needs attention with the right reason. Each gets a button that can help: "Enter password…" for a
  password PDF, "Request a copy" for the others. "Read again" is no longer offered where it cannot help.
- **Scans in Hindi, Arabic, Japanese and Chinese are now read correctly**: 12 of 12 files, all keys. This works in a case
  of that country. It also works in a case with no country on an English Mac: the app sees the wrong-language reading
  and reads the page again. That page is flagged "possibly wrong language" for the reviewer.
- **Search finds every stored key.** This includes Chinese and Japanese words inside a sentence, and UTF-16 text.
- **One new defect was found (D17); fixed in the second round (see the top).** On this Mac the newer speech recogniser refused a sixth language. Portuguese and
  Chinese voice notes were then transcribed by the English recogniser, but labelled as Portuguese and Chinese. The
  transcript is unchecked and is in the review queue. But its row does **not** say "possibly wrong language", so a
  reviewer is not warned. Details below.

### What changed in the check

- The same 131 files went through the same "Add documents…" path, on HEAD 6677f2c1 plus the suite update 008a6d19.
- **The case's country is now set to the file's country.** For example, an Indian file goes into an Indian case. The
  case's reading languages come from that country (D2/D8).
- The 12 non-Latin scans, photos and pictures are read a second time **in a case with no country**. This shows what an
  English Mac does without help (D2 b).
- The suite now **asserts each fix** where the fix should hold (`FormatCorpusExpectations` in
  `KalsmritikoshTests/FormatCorpusTests.swift`). A regression fails the group. Each row is still recorded first.
- All 7 tests passed. The media group passed with one known issue (D17, below).
- The longest file was the 62-page scan: 98 s. There were no timeouts.
- Mac language en-IN. Vision answered. No network.
- `rows.json` and `matrix.md` are rebuilt from this run.

### Totals, before and after

Both columns are counted the same way from `rows.json`. "Keys" means the expected key texts of a file.

| | Before | After |
|---|---|---|
| All keys stored | 83 | **108** |
| Some keys stored | 19 | **2** (the .xlsx formula total, which is expected; the XML attributes) |
| No keys stored | 12 | **5** (4 voice notes, see D8/D17; the narrow strip, skipped for its size, with "Read anyway") |
| Failed to read (all expected: password, damaged, empty, unknown) | 12 (incl. `_chat.txt`) | **12** (all expected; `_chat.txt` now reads) |
| Files without expected keys (blank page, cut JPEG, .mkv/.webm, …) | 5 | 4 |
| All keys stored but not all found by search | 15 | **0** |
| Review queue: rows / files | 96 / 31 | **118 / 53** |
| Needs attention: files | 12 | **13** (12 failed files + 1 protected file inside a ZIP) |
| Import receipt "unreadable" | 37 | **12** (only the 12 failed files) |
| Import receipt "fully read" / "needs review" | 63 / 31 | 86 / 33 |
| Phone reader: all keys | 59 | **77** |

The 22 new review rows are:

- 17 recordings (each transcript, as a time piece);
- 3 pictures inside Word, Excel and PowerPoint files;
- 2 Hindi/Arabic born-digital PDFs, read from the page picture;
- 1 Arabic recording among the 17 is flagged "possibly wrong language".

### Each defect after the fixes

"Held" means the suite's assertion for that defect passed on the corpus in this run.

| Defect | Status | Commit(s) | What the run showed |
|---|---|---|---|
| D1 chat exports fail | **Fixed, held** | 43005c1b | The Android export reads 3/3 keys and the receipt says fully read. |
| D2 non-Latin scans read as English | **Fixed, held** | b87316d1, 788c0ed9, 20f345d7 | (a) In a case of the file's country, all 12 files read 3/3 keys, and each page records its language (hi-IN, ja-JP, zh-Hans, ar-SA). (b) With no country, all 12 still read 3/3. 11 of them were re-read and flagged "possibly wrong language" on the review row. One exception: the Hindi scan PDF read correctly but its row says en-US with no flag (see "Still open"). *Second round: fixed (c5806fb8); 12 of 12 flagged.* |
| D3 broken Hindi/Arabic PDF text layer | **Fixed, held** | 5cdbe058 | IN-native.pdf and SA-native.pdf read 3/3 from the page picture. The native layer is kept and marked `brokenTextLayer`. Each page is in the review queue and the receipt says needs review. |
| D4 CJK words inside a sentence not searchable | **Fixed, held** | 0603e98b | Every stored key in all 131 files is found by keyword search (it was 15 files short). |
| D5 wrong failure reasons and buttons | **Fixed, held** | 35aae090, ee53f6c3 | Password PDFs: "it needs a password", with Enter password… and Request a copy. Encrypted .docx/.xlsx: "password-protected in a way this app cannot open", with Request a copy. Damaged, empty and unknown files each get their own reason and Request a copy. No file gets Read again or Read with AI where those cannot help. The case list says "Needs a password", "Damaged" or "Unsupported file type". |
| D6 read files called "unreadable" | **Fixed, held** | 607a9bf1 | Archives, .ppt, .jsonl and every recording with a transcript: the receipt says fully read. Only the 12 failed files say unreadable. |
| D7 pictures "waiting to be read" forever | **Fixed, held** | 3688b184, 6677f2c1 | The blank page says "Kept, no text read". The narrow strip says "not read: the picture was skipped …; use Read anyway", with page outcome `recognitionSkipped`. The zero-byte JPEG fails as "the file is empty". |
| D8 recordings in the wrong language, not reviewed | **Partly fixed** | 46cfd0cf, 788c0ed9 | Every recording now has `asr` blocks, a review row and transcription ready/partial, and its receipt says fully read. German, Japanese and English are right. Hindi is transcribed in hi-IN but written in Latin letters ("Maamla sankhya … bhugtan"), so the Devanagari key is missing. **Portuguese and Chinese did not hold (D17; second round: fixed, both transcribed in their language).** Arabic: this Mac has no Arabic transcriber, so it fell back to en-IN, marked partial and flagged "possibly wrong language", which is correct. |
| D9 legacy encodings | **Fixed, held** | eea00ddc | The Shift_JIS CSV, the Windows-1252 CSV and the UTF-16 note read 3/3 keys, all found by search. |
| D10 short chat exports fail | **Fixed, held** | 2d49259f | `_chat.txt` and the WhatsApp ZIP read 3/3. |
| D11 pictures in Office files not read | **Fixed, held** | ae38b5ab, 59b996a2 | In all three files, PIC-4040 is read from "<file> picture 1.png", an embedded child document, and offered for review. |
| D12 .msg attachments not read | **Fixed, held** | 3e0e1a6e | "Penhallow" from the attachment is stored and found by search. The attachment is a child document. |
| D13 protected file in a ZIP not shown | **Fixed, held** | 1ee5f392 (receipt since 607a9bf1) | Receipt: "needs review — 1 file inside is password-protected: secret.txt". The case list says the same. Needs attention lists secret.txt. |
| D14 internal step names on the case list | **Fixed, held** | 83b97ee4 | No internal names on any of the 131 lines. Example: "Partly read — text not read yet, recording not transcribed yet" for .mkv/.webm. |
| D15 phone reader coverage | **Fixed as scoped, held** | 99d9ee8c (D3 part in 5cdbe058) | Read on the phone: WebP, GIF and BMP pictures, Shift_JIS, Windows-1252 and UTF-16 text, every .eml, RTF, .xlsx and .pptx (all keys except the picture and formula keys). A photo's reading needs review. .doc, .xls, .ppt, .msg, .odt, .ods, .epub, ZIP, 7z and SQLite say "read on the Mac". |
| D16 raw errors and staging paths in reasons | **Fixed, held** | 1bd8d632 (names decoded: d1dadd23) | No receipt or Needs-attention reason holds a file URL, a path or a raw reader error. |

### New defect found by this run

*Second round: D17 is fixed (a9a8cb34, 8c1a0572); see the top. The text below is the record of the first after-run.*

**D17 — S1. After five speech languages, a recording is transcribed by the English recogniser but labelled with the
case's language, and the reviewer is not warned.**

- **Seen.** BR-voice.m4a was labelled `pt-BR`, known, with transcription "ready". Its transcript reads "Process Subah Hi
  Sach Mata rahi". CN-voice.m4a was labelled `zh-CN` and reads "MP housing Ennachi MPN". The review rows show no
  "possibly wrong language".
- **Log.** Each of those two recordings logged: `Newer speech recogniser unavailable, using the older one:
  SFSpeechErrorDomain Code=11 "Too many allocated locales, 5 maximum"`.
- **Root cause 1: the locale limit.**
  - The newer recogniser (`SpeechTranscriber.analyzerSegments`) installs a language model for each language through
    `AssetInventory`, and the app never releases those reservations.
  - Apple's documentation says an app may hold only `AssetInventory.maximumReservedLocales` reservations, and that
    `AssetInventory.release(reservedLocale:)` frees one.
  - In this run, English, Hindi, German and Japanese had already been used, so a sixth language was refused.
  - This affects the shipped app the same way, on any Mac whose user has used about five speech languages over time.
- **Root cause 2: the wrong label.**
  - `analyzerSegments` records its language in the transcript hand-off (`TranscriptHandOff.noteLanguage`, where the
    first note wins) **before** the analysis runs.
  - When the analysis then fails, the older recogniser transcribes in another language. That is `SFSpeechRecognizer` in
    this Mac's language, because no on-device pt-BR/zh-CN recogniser exists for it.
  - The block keeps the first, wrong label and "known: true". So readiness says ready, and the review row is not
    flagged.
- **Proposed fix (not made here; it is outside this task):**
  - Note the language only after a recogniser has produced the transcript, or let the fallback overwrite the note.
  - Release reservations (`AssetInventory.release(reservedLocale:)`) for languages not in use. Or check
    `AssetInventory.reservedLocales` against `maximumReservedLocales` before choosing the newer recogniser.
- **In the suite.** The suite marks the language check as a known issue (`withKnownIssue`, intermittent, since it depends
  on this Mac's reservations). It also asserts that a recording **not** labelled in the case's language is flagged. That
  check held for Arabic. It cannot catch the D17 mislabel itself, because the label is wrong.

### Still open (known limits)

- **Search.** CJK search covers keyword and phrase search. Two places still use the old index and miss a CJK word inside
  a sentence: the advanced search syntax, and the whole-document fallback (`knowledge_objects_fts`).
- **Bengali and Tamil PDFs.** A broken Bengali or Tamil text layer is marked garbled ("garbled, unresolved"), but it is
  not read from the picture and not queued. Vision on this Mac reads Devanagari but not Bengali or Tamil.
- **Phone reader.**
  - An e-mail's attachments are listed but not read ("open them on the Mac").
  - .odt, .ods and .epub are Mac-only.
  - So are .doc, .xls, .ppt, .msg, archives and SQLite.
  - The phone has no speech reader in this Mac host, so recordings were not measured on the phone.
  - In the mbox, the phone missed "Schröder".
- **.msg.** A message attached inside a .msg is recorded as not read. It is not expanded.
- **Office pictures.** EMF, WMF and SVG pictures inside Office files are recorded as "not read", and the receipt says so.
- **Speech quality per language is not measured.** The suite checks the language label, the review row and the
  readiness. It does not check accuracy. Hindi comes out in Latin letters. (Portuguese and Chinese were not right on
  this Mac because of D17; fixed in the second round.)
- ~~**XML attribute values.**~~ *Fixed in the second round (47999fe5): DE-akte.xml 3 of 3 keys, found by search.*
- ~~**Case list vs receipt.**~~ *Fixed in the second round (72cb62ba): the case list says "Read" for .ppt, .jsonl and
  the archives, as the receipt says "fully read".*
- ~~**Hindi scan PDF, no-country case.**~~ *Fixed in the second round (c5806fb8): the page reader's turned 300 dpi
  reading left the Hindi lines out and passed the check; it is now measured upright, re-read in Hindi and flagged.*
- **The formula total** of an .xlsx not saved by Excel is not computed. This is expected.
- **Real-world inputs.** The corpus is synthetic. Real cursive handwriting and real Word/Chrome Indic PDFs are not
  measured.

### Is a person really asked to check? (after the fixes)

| Situation | Asked? | How |
|---|---|---|
| Scanned PDF page, phone photo, picture, TIFF frame, handwriting; a scan or photo inside an e-mail, ZIP, .msg or Office file | **Yes**, every page with text | "Scan readings to check", one row per page, OCR, unverified. The import receipt says needs review. |
| Scan or photo read in the wrong language first (no case country) | **Yes, with a warning** | The page is read again in the script's language. The row says "possibly wrong language", with "Read again in …". |
| Born-digital PDF with a broken Hindi or Arabic text layer | **Yes** | Read from the page picture. A review row, and the receipt says needs review. |
| Picture inside a Word, Excel or PowerPoint file | **Yes** | A child document "<file> picture n", with a review row |
| Recording (audio or video) | **Yes**, every transcript | A "Check a recording transcript" row per five-minute piece. A transcript not made in the case's language is flagged. (First after-run exception D17, the label wrong and the flag missing: fixed in the second round.) |
| Password-protected, damaged, empty or unknown file | **Yes** | Sources ▸ Needs attention, with the right reason and a remedy that can help (Enter password… / Request a copy). The case list says "Needs a password", "Damaged" or "Unsupported file type". |
| Password-protected file inside a ZIP | **Yes** | Needs attention names it. The receipt and the case list say "1 file inside is password-protected: secret.txt". |
| Picture with no text, or skipped for its size | **Told, not queued** | The case list says "Kept, no text read". For a skipped picture it adds "use Read anyway". There is nothing to review. |
| Text in a guessed encoding | Told | Marked partly read, with the encoding recorded. Not queued; these 3 files read correctly. |

**Plain answer:** Yes. After the fixes, every machine reading the corpus produced goes to a person before it counts:
scans, photos, handwriting, pictures inside files, broken PDF layers and recording transcripts. Every file that could not
be read is listed with the right reason and a useful next step. The one gap found then was D17 (on a Mac that had used
five speech languages, a Portuguese or Chinese recording was queued without the "possibly wrong language" warning); the
second round fixed it.

### Files of this pass

- Suite: `KalsmritikoshTests/FormatCorpusTests.swift`. Report script: `scripts/eval/format_corpus_report.py` (both
  008a6d19).
- Evidence: this file, `matrix.md` and `rows.json` — now rebuilt from the six group logs of the second-round run
  (08:01–08:09 IST); the first after-run's numbers are kept in the text above.
- `TestScratchSweep` was run afterwards (both runs).

---

# Before the fixes (record of the 2026-12-21 morning run, 00:29–00:45 IST)

This is the original report, unchanged. Its "not committed" notes refer to that moment: D1 and the corpus were committed
in 43005c1b.

**Short answer.**

- Born-digital documents in every claimed format were read, in all seven countries.
- Scans, phone photos and handwriting **were** sent to a person. Every recognised page (96 pages in 31 files) appeared in
  "Scan readings to check", and the import receipt marked each one "needs review".
- Failed files (password-protected, damaged, empty or unknown) **were** listed under Sources ▸ Needs attention, each with a
  reason. Some of those reasons are wrong or too general, and the buttons offered are sometimes the wrong next step.
- The serious gaps are elsewhere, in places where the app reports success while the text is wrong or missing, and no
  person is asked to check:
  - scans in Hindi, Arabic, Japanese and Chinese are read as English on a Mac set to English;
  - born-digital Hindi and Arabic PDFs come out garbled;
  - Chinese and Japanese words inside a sentence cannot be found by search;
  - legacy-encoded text files (Shift_JIS, Windows-1252, UTF-16) and XML attribute values are mis-decoded or dropped;
  - recordings in other languages are transcribed as English, and no transcript goes to review;
  - pictures inside Office files are never read;
  - Outlook .msg attachments are never read.
- One defect was tiny and obviously safe, so it was fixed in this pass: every WhatsApp/Signal/Slack text export failed to
  read (D1 below).

## What ran

| | |
|---|---|
| Corpus | `KalsmritikoshTests/Fixtures/FormatCorpus/`: 131 files, 8.1 MB, plus `manifest.json` (per file: format, country/language, variant, expected key text, expected outcome). All synthetic, with fictional people. Generator: `scripts/eval/format_corpus.py` with `scripts/eval/format_corpus_render.swift` (Core Text, which shapes Devanagari and Arabic correctly). |
| Countries / scripts | India (Hindi Devanagari + English, ₹1,25,000, DD/MM/YYYY), Germany (umlauts, 4.750,00 €, DD.MM.YYYY), Japan (kana/kanji, ¥), Brazil (R$ 12.450,00), China (Simplified), Saudi Arabia/UAE (Arabic right-to-left, Eastern Arabic digits), US/UK ($, £, MM/DD/YYYY). Each document has an ASCII case number, a title word in its own script, and a name inside a running sentence. |
| Suite | `KalsmritikoshTests/FormatCorpusTests.swift` (6 groups + manifest check). Each file goes through **"Add documents…"** (`CaseDocumentAdder`: ingest run = import receipt, workspace, case inclusion). The ingest stack is the production one (`IngestStackBuilder.makeConfiguredCoordinator`, the app's registry over `VisionOCR()`, media transcription on as the app defaults it). Each file gets a fresh throwaway ledger. The suite records: keys in stored text, keys found by keyword search (`searchFTSPhrase`), the page report, readiness, the case-list stage, Needs attention (`recentFailures` and the SourcesView button rules), the import receipt (`ImportReceiptLoader`), and the review queue (`ScanReadingReviewModel.load()`, which registers the case's machine readings as the Mac review screen does). Non-Latin scans and photos are also read with the evidence language set (the remedy). The phone reader (`CaseLocalReader` + `VisionPageRecognizer`) reads every file **in this Mac host. That is iPhone code, not a device.** |
| Machine | macOS 27.2.1 (26B131), HEAD 3c762344 plus this pass's working tree. Mac language **en-IN**. The app's OCR languages resolved to **["en-US"]**. Vision on this Mac supports hi-IN, ar-SA, ja-JP, zh-Hans, de-DE, pt-BR and others. Speech recogniser: en-IN. Vision answered (`OCRPACK-VISION works=true`). No network, no cloud reading. |
| Runs | 2026-12-21 00:29–00:45 IST. All 7 tests passed. They measure and do not assert outcomes. Longest file: 62-page scan, 97 s. No timeouts. `TestScratchSweep` was run afterwards. Disk free: 54 GB. |
| Evidence | `rows.json` (every recorded field per file, local paths removed), `matrix.md` (full matrix, 131 rows). Rebuild with `python3 scripts/eval/format_corpus_report.py <test console logs…>`. |

**Not generated (said in the manifest):**

- .mp3: macOS has no MP3 encoder.
- .pst and .nsf: no writer.
- .rar: no writer. The existing licensed fixture `Fixtures/Archives/homebrew-container.rar` covers reading.
- .key / .pages / .numbers: generating them needs Keynote, Pages or Numbers driven through Automation permission. Only
  Keynote is claimed, and it is claimed as preserved only.

**Hand-built because macOS has no writer:**

- .msg, .ppt, and the password-protected .docx/.xlsx envelope (OLE2/CFB, a port of `CFBFixtureWriter`). The encrypted
  package holds random bytes: without the password the content is unreadable either way.
- .ods and .epub (ZIP packages).
- AVI (RIFF, Motion-JPEG + PCM).
- .mkv and .webm (EBML header + tracks only).

## Summary by format family

"Keys" means the expected key texts for the file. "In text" means the app stored them. "Search" means keyword search
finds them.

| Family | Files | Read? | Human asked? | Notes |
|---|---|---|---|---|
| Plain text, Markdown, JSON, JSONL, log, plist, SQLite, HTML (incl. RTL) | 21 | Yes, all keys in text, except UTF-16 (search fails) and XML (attributes lost) | n/a | Shift_JIS and Windows-1252 CSVs are **mojibake, marked "Read"** (D9). JSONL is read but the receipt says "unreadable" (D6). |
| WhatsApp exports | 3 | **Before the fix: 0/3.** After: Android export read (3/3 keys, receipt fully read). The iPhone `_chat.txt` with 2 messages, loose or zipped, still fails. | Failure listed under Needs attention ("no text could be read") | D1 fixed; D10 open |
| Word (.docx ×7, .doc ×3), .odt, .rtf ×2, .epub, .xlsx, .xls ×2, .ods, .pptx ×2, .ppt | 21 | Yes, every key in text (search misses CJK inline names, D4). The .xlsx formula result is not computed (no cached value in a file not saved by Excel; expected). | n/a | .ppt read, but the receipt says "unreadable / no text was read" (D6) |
| Office with an embedded picture (docx, xlsx, pptx) | 3 | Text read. **The picture's text (PIC-4040) is never read.** | Case list says "Partly read — parsing partial". **Receipt says fully read. No review prompt.** | D11 |
| E-mail .eml ×7, .emlx, .mbox | 9 | Yes, every key, all scripts | n/a | |
| E-mail with attachments (.eml: scan PDF + docx + photo; Arabic: scan + picture) | 2 | Yes. The attachments are expanded and read. | **Yes.** The scan and photo attachments are in "Scan readings to check" (2 pages each). | Hindi/Arabic attachment OCR is subject to D2. |
| Outlook .msg with attachment | 1 | Body read. **Attachment listed, never read** (key "Penhallow" missing). | No | D12 |
| ZIP (nested), 7z | 2 | Yes. Every member read, nested ZIP included. | The nested JPEG scan and BMP are in the review queue. | Receipt says "**unreadable — no text was read**" for the archive (D6). |
| ZIP with a ZipCrypto-protected member | 1 | Plain member read. Protected member recorded `encrypted` in `container_members`. | **No one is told.** The receipt says "unreadable" for the whole archive. No Needs-attention line. | D13 |
| Born-digital PDF ×7 | 7 | DE/JP/BR/CN/US: yes. **IN: Devanagari text layer broken** (भुगतान → भगतान, सुनीता → सनता). **SA: Arabic text layer garbled** (presentation forms + "ٮ(" fragments, "SA-9241" reversed to "9241-SA"). | **No.** Reported "native text", fully read. | D3 |
| Image-only scanned PDF ×7, handwriting scan, mixed native+scan, 62-page scan | 10 | US/DE/BR: yes. **IN/JP/CN/SA: ASCII case number only.** Native script read as English garbage ("упан", "#*#"). With the language set: 3/3 keys for all four. | **Yes, every recognised page.** Review queue: 1 row per page, 62 for the 62-page file. Receipt "needs review (low certainty)" per page. Mixed PDF: only the scanned page 2 is queued. | D2 |
| Phone photos (rotated 4°, low contrast, blur) ×7, sideways photo | 8 | US/DE/BR: yes. IN/CN: ASCII only. **JP/SA: nothing usable** ("#*#", "¿és Ja!"). With the language set: 3/3 for all. | **Yes**, review queue + receipt. | D2 |
| Handwriting (Bradley Hand / Noteworthy + wobble) PNG ×2 + PDF | 3 | Yes, all keys (synthetic handwriting fonts; real cursive will be harder) | **Yes**, review queue | |
| PNG/WEBP/GIF/BMP/HEIC page pictures; two-frame TIFF | 6 | Latin: yes, both TIFF frames. Hindi/Arabic/JP/CN: ASCII only (D2). | **Yes.** TIFF: 2 pages queued. | |
| Narrow strip (600×60) | 1 | **Not read.** Skipped by the size policy, so "Dispatch code 873142" is missing. | Receipt says "Page 1 · No text detected", which is **wrong: it was skipped, not empty.** Not in the review queue. Case list says "Being read — waiting to be read". | D7 |
| Blank page PNG | 1 | Nothing invented. | Receipt "no text detected". **Case list "Being read — waiting to be read"** (never ends). | D7 |
| JPEG cut in half | 1 | The top half is read. | Yes, queued | |
| Password PDF ×2 | 2 | Not read (correct) | Needs attention: "reading failed (**it needs a password**)", which is right. **But the buttons are "Read again" and "Read with AI…", and there is no "Enter password".** Case list: "Reading failed — no text could be read" (not "Password needed"). | D5 |
| Password .docx / .xlsx (Office encryption) | 2 | Not read | Needs attention: "**no text could be read from it**" (the reason is `notAZIP`). Not recognised as password-protected. | D5 |
| Damaged PDF / DOCX / random-bytes XLSX | 3 | Not read | Needs attention: "no text could be read from it". Not "the file is damaged". Remedy "Read again", not "replace the file". | D5 |
| Zero-byte PDF / DOCX / TXT | 3 | Not read | Needs attention, generic reason | D5 |
| Zero-byte JPG | 1 | **Treated as a picture with no text** ("[image: no text recognized]"), not as an empty or damaged file. | Case list "Being read — waiting to be read". Not under Needs attention. | D7 |
| Unknown type (.xyz) | 1 | Not read | Needs attention: "no text could be read from it". Not "this kind of file is not supported". | D5 |
| Audio m4a ×7 languages; wav, aiff, caf, flac, aac, 3gp | 13 | **English: transcribed and searchable.** Hindi, German, Japanese, Portuguese, Chinese and Arabic are **transcribed as English gibberish** ("Achten seichen die effen fünf…"). | **No.** The transcript never reaches the review queue. Receipt: "**unreadable — no text was read**" even when it was transcribed. Case list: "Partly read — metadataExtraction partial, parsing blocked, transcription blocked". | D8, D6, D14 |
| Video mov/mp4/avi (English) | 3 | Speech transcribed, including the hand-built AVI | Same as audio: no review, receipt "unreadable" | D8 |
| Video mp4 (German) | 1 | Gibberish (English recogniser) | No | D8 |
| Video mkv / webm | 2 | Kept with a plain "[Sound not read on this Mac] … macOS cannot open the Matroska format" line (as the owner decided). | Receipt "unreadable", case list "Partly read" | As designed |

**Totals (131 files, after the D1 fix).**

- Keys:
  - All expected keys stored: 83 files.
  - Some keys stored: 19.
  - No keys stored: 15.
  - Failed to read: 12, all expected (protected, damaged, empty or unknown) except `_chat.txt` (D10).
- Search: in 15 more files every key is stored but not every key is found by search. These are the CJK inline names (D4)
  and the UTF-16 file (D9).
- Prompts to a person:
  - Review queue: 96 pages in 31 files.
  - Needs attention: 12 files.
- Phone reader: all keys for 59 files.

## Is a human really asked to check? Prompt by prompt

| Situation | Asked? | How |
|---|---|---|
| Scanned PDF page, phone photo, picture, TIFF frame, handwriting, scan/photo inside an e-mail or ZIP | **Yes**, for every page with recognised text | "Scan readings to check" (one row per page: OCR, unverified). Import receipt "needs review, page n: low certainty". Page disclosure: "read with low certainty … open the original to check". |
| Mixed native + scan PDF | **Yes**, only for the scanned page | Review row for page 2 only |
| Password-protected, damaged, empty or unknown file | **Yes** (listed) | Sources ▸ Needs attention, with the plain reason. The reason is correct only for password PDFs (D5). |
| Page with no text / blank / below the size threshold | Partly | Receipt "Page 1 · No text detected". **No review row.** The case list says "Being read — waiting to be read" forever (D7). |
| Audio / video transcript (machine reading) | **No** | Not queued (D8). The receipt says "unreadable" while the transcript is searchable. |
| Wrong-language OCR (Hindi/Arabic/JP/CN scan on an English Mac) | Yes, but only as a generic low-certainty page | The page is queued, so a reviewer sees garbage beside the original. Nothing says "wrong language; set the evidence language". |
| Born-digital PDF whose text layer is broken (Hindi, Arabic) | **No** | Fully read, native text (D3) |
| Mis-decoded text, CSV or XML; Office picture; .msg attachment; encrypted ZIP member | **No** | Receipt fully read or generic (D9, D11, D12, D13) |

## Phone reader (iPhone code in the Mac host)

The phone reader reads:

- UTF-8 text, CSV, HTML, Markdown, JSON, logs and plists;
- born-digital PDFs (Latin, CJK, Brazil and Germany; the Hindi and Arabic text layers are broken here too);
- scanned PDFs, page by page with `needsReview`;
- JPEG, PNG, HEIC and TIFF photos;
- .docx paragraphs, with the picture listed as unexamined.

The phone reader reads **with the evidence language**, so Hindi, Arabic, Japanese and Chinese photos and scans came out
3/3, better than the Mac's default.

**Gaps (D15):**

- `unsupportedType` for xlsx, xls, pptx, ppt, doc, odt, ods, epub, msg, zip, 7z, sqlite, WebP, GIF and BMP pictures, and
  for text that is not UTF-8 (UTF-16, Shift_JIS, Windows-1252).
- .eml and .rtf are read as raw source (MIME/base64, RTF control words), so non-ASCII keys are missing.
- A single photo's OCR result does not set `needsReview` (only rendered PDF pages do). Whether the phone store still treats
  it as a draft was not exercised here.
- Audio: no speech reader in a Mac host (iOS only), so it was not measured.
- Video: "needsMac", as designed.

## Defects and gaps (root causes, proposed fixes)

Severity: **S1** means silent wrong or missing text with no prompt (evidence risk). **S2** means a wrong or misleading
prompt or reason. **S3** means a coverage gap that is stated honestly.

**D1 — FIXED in this pass (tiny, obviously safe). S1. Every WhatsApp/Signal/Slack text export failed to read.**

- Root cause: `Kalsmritikosh/Ingestion/Structural/DiscussionStructuralParser.swift:57` hard-coded
  `detectedType: .discussionExport`. For a `.chatExport` request the executor refuses the document
  (`UniversalParserExecutor.swift:39`, `sourceTypeMismatch`). The file failed with "no text could be read".
- Fix: `detectedType: type == .chatExport ? .chatExport : .discussionExport`.
- Verified:
  - The Android export now reads: 3/3 keys, searchable, receipt fully read.
  - These suites passed, 287/287: TextChatExportTests, DiscussionExportTests, DiscordRedditExportTests,
    TelegramExportTests, TeamsCellebriteImportTests, UniversalParserRegistryTests, XMetaExportTests,
    LovableProgramTests, and AllDomainSyntheticMatrixTests (which includes capabilityMatrixIsMeasured).
- Not committed.

**D2 — S1. Scans and photos in Hindi, Arabic, Japanese and Chinese are read as English on a Mac whose language is English.**

- Effect: the Devanagari/Arabic/CJK words become garbage, for example "упан" for भुगतान, "#*#" for 請求書, and
  "¿és Ja!" for an Arabic receipt. Files affected: 4 scan PDFs, 4 photos, 4 pictures, and the attachments.
- With the language set, `VisionOCR(recognitionLanguages: [lang, "en-US"])` read **all 12 files 3/3**. So Vision can read
  these scripts; the app does not ask it to.
- Root cause: `Ingestion/OCR/VisionOCR.swift:76-95`. `defaultLanguages` is English plus the Mac's own languages plus the
  languages a person confirmed. It is pinned, and `automaticallyDetectsLanguage = false` (`:221-223`). On an en-IN Mac
  that is `["en-US"]`. The case's country and languages are not used.
- The pages are queued for review, but nothing tells the reviewer "this looks like the wrong language; set the evidence
  language and Read again".
- Proposed fixes:
  - (a) Seed the reading languages from the case country and context (CS3 already declares reading languages separately
    from the interface).
  - (b) When a page reads with low confidence, or many lines fall outside the Latin script, re-run once with
    `automaticallyDetectsLanguage = true`, or with the languages Vision supports for the detected script.
  - (c) Show "possible wrong reading language" on the review row with a one-tap "Read again in …".

**D3 — S1. Born-digital Hindi and Arabic PDFs: the text layer is extracted broken and reported as good native text.**

- Hindi: the dependent vowels are lost (भुगतान → भगतान, सुनीता → सनता).
- Arabic: presentation forms with "ٮ(" and "ڡ." fragments, and "SA-9241" reversed.
- The receipt says fully read and there is no review prompt. The phone reader's `pdfText` shows the same.
- Root cause:
  - PDFKit `page.string` (`PDFLoader` / `PDFStructuralParser`).
  - `Ingestion/OCR/PDFPageInspector.swift:99-130`. `readableScripts` counts Arabic presentation forms
    (U+FB50–FDFF, FE70–FEFF) and Devanagari as readable, so `looksImplausible` passes.
- Caveat: the PDFs here were written by Core Text. Word- and Chrome-exported Indic and Arabic PDFs commonly have the same
  text-layer defects, but that is not measured here.
- Proposed fix:
  - Treat a page as suspect when it has (a) Arabic presentation-form characters mixed with dotless letters (U+066E, U+06A1)
    followed by ASCII punctuation, or (b) a Devanagari, Bengali or other Indic text layer. For (b), cross-check against
    one OCR pass in the script's language (`hi-IN`, `mr-IN`) and keep the OCR reading for review when they disagree.
  - Route such pages to the page-picture re-read already used for garbled pages, and register them for review.

**D4 — S1 (search). Chinese and Japanese words inside a sentence cannot be found by keyword search.**

- They are stored correctly. A title standing alone on its line is found; a name inside a sentence (佐藤花子, 李娜) is
  not. Affected: 15 files, including the mbox, 7z, docx, eml, epub, rtf, pptx and native PDFs.
- Root cause: `chunks_fts` uses `tokenize='porter unicode61'` (`Storage/Schema/SchemaMigrations.swift:1158-1162`).
  unicode61 makes a whole run of CJK characters one token, so `FTSQuerySanitizer.phrase` never matches a word inside it.
- Proposed fix:
  - Add a new versioned migration with a CJK-aware index: an FTS5 `trigram` tokenizer, or a parallel CJK-bigram column
    filled from `chunks.text`.
  - Make the query side match (split CJK query runs into bigrams).
  - Thai and Lao have the same problem and are not tested here.
  - Never edit the shipped migration.

**D5 — S2. Failure reasons and buttons are wrong for password-protected Office files and damaged or unknown files; the
password PDF gets the wrong buttons.**

- Password .docx/.xlsx shows "no text could be read from it" (`notAZIP`). Damaged and random files show the same
  sentence. An unknown type shows "no text could be read", not "this kind of file is not supported".
- The case list shows "Reading failed" with the remedy "Read again" for all of them. The `passwordNeeded` / `damaged` /
  `unsupported` stages and their remedies "provide password" and "replace file" (`InvestigationWorkspaceIntake.swift:617-620`,
  `remedies` `:645-660`) are never reached.
- Password PDF: Needs attention correctly says "it needs a password", but offers **"Read again" and "Read with AI…"**, and
  neither can open a locked file. "Enter password" exists only in the provenance-chain sheet
  (`UI/Shared/SourceProvenanceChainView.swift:71` → `ProtectedSourceUnlockSheet`).
- Root causes:
  - `Ingestion/Pipeline/IngestCoordinator.swift:1797-1803` writes every parser failure as `textExtraction failed` with no
    condition. A password failure is never `.blocked/.encrypted`; a corrupt file is never `.corrupt`.
  - `ProtectedSourceUnlockService.classify` (`Ingestion/Upgrade/ProtectedSourceUnlockService.swift:87-94`) already tells
    an Office encryption envelope from a corrupt ZIP, but it is not consulted at ingest.
  - `UnreadSourceReason.failureDetail(stage:detail:)` (`Ingestion/Coverage/UnreadSourceReason.swift:72-80`) has no
    `notAZIP` or `unreadable` mapping.
  - `UI/SourcesView.swift:415-440` offers the same buttons to every failure.
- Proposed fixes:
  - In the coordinator's catch, map `IngestorError.passwordProtected` (and an OLE2 envelope on .docx/.xlsx/.pptx, via
    `classify`) to `blocked/encrypted`, and `notAZIP`, `unreadable` or corrupt to `blocked/corrupt`. The existing evaluator
    then yields `.encrypted` / `.corrupt`, and the case list gets "Password needed" / "Damaged".
  - In Needs attention, show "Enter password…" (open `ProtectedSourceUnlockSheet`) for a password failure, and
    "Replace file…" or "Request a better copy" for a damaged one. Hide "Read with AI" for both.

**D6 — S2. The import receipt says "unreadable — no text was read" for files that were read.**

- Affected: ZIP/7z archives (every member read), .ppt, .jsonl, and every audio and video file with a transcript.
- The page disclosure says "<file> was not read (notStarted). Its contents are unknown". These are false alarms beside
  real ones.
- Root cause: `Ingestion/OCR/SourcePageReadingStatus.swift:148-153`. A version with **no evidence blocks** gets
  `limit: .notRead`, and `ImportReceiptLoader.versionReading` (`Ingestion/Intake/ImportReceipt.swift:241`) turns that
  into "unreadable". These readers produce chunks and knowledge objects but no evidence blocks: the archive root, the
  media plugin (`UniversalParserRegistryBuilder.swift:65-69`, `structural: nil`), and the .ppt/.jsonl loader paths.
- Proposed fix: in `report`, when there are no blocks but the version has chunks (or `textExtraction` is ready), return
  "read, not paged" (`limit: .pageCountUnknown` with no "no text" page). For an archive root, summarise its members
  (count read / not read / protected).

**D7 — S2. A page with no text, a picture below the size threshold, and a zero-byte picture all show "Being read — waiting
to be read" forever.**

- The narrow strip is reported "No text detected" when it was **skipped** (below the size threshold), and it gets no
  "Read anyway" prompt.
- A zero-byte .jpg is kept as "[image: no text recognized]" instead of failing as empty or damaged.
- Root causes:
  - `Personas/Investigator/InvestigationWorkspaceIntake.swift:626-628`: `preservedOnly` with `textExtraction`/`indexing`
    `notStarted` means "waiting to be read". The image path never advances those dimensions when OCR finds nothing.
  - `Ingestion/Loaders/ImageLoader.swift:95-119`: `ocrSkippedByPolicy` and an undecodable or zero-byte image both become
    the same placeholder KO.
- Proposed fixes:
  - When the reader finished with no text, advance text/indexing to a terminal state, so the case list says "Kept, but no
    text could be read" with the remedy "Read again".
  - Carry `ocrSkippedByPolicy` into the page outcome as `recognitionSkipped (belowSizeThreshold)`, which the OCR pack
    already uses in the structural parser, and offer "Read anyway".
  - Throw `IngestorError.empty` / `unreadable` for a zero-byte or undecodable image.

**D8 — S1. Recordings in other languages are transcribed as English gibberish, and no transcript goes to review.**

- Effect: the Hindi, German, Japanese, Portuguese, Chinese and Arabic voice notes and the German video produce nonsense
  ("Mamla Sankhya, Char…", "You can bango, JP…"). It is searchable as if it were text.
- The English transcripts are right.
- No transcript of any language appears in "Scan readings to check".
- Root causes:
  - `Ingestion/ASR/SpeechTranscriber.swift:138-146`: `recognizer()` takes the Mac's language, never the recording's or
    the case's.
  - Media is wired with `structural: nil` (`UniversalParserRegistryBuilder.swift:65-69`), so no `asr` evidence blocks are
    written. `TranscriptionReviewRepository.registerPendingReadings` (`Storage/Repositories/TranscriptionReviewRepository.swift:920-925`)
    registers only `ocr`/`vision`/`asr` **blocks**, so it never sees a transcript.
  - Readiness for media is bootstrapped `transcription blocked/deferred` (`Ingestion/Readiness/SourceReadinessBootstrap.swift:45-48`),
    and nothing advances it after a transcript exists.
- Proposed fixes:
  - Transcribe in the evidence or case language (with a language-ID step, or ask once per recording).
  - Write the timecoded transcript as `asr` evidence blocks (locator = time range), so it is registered for review like a
    scanned page.
  - Advance `.transcription` to ready (or partial) when segments exist.

**D9 — S1. Text in legacy encodings is decoded as lossy UTF-8 and reported "Read".**

- Effect:
  - A Shift_JIS CSV comes out "�����ԍ�" (only the ASCII case number survives).
  - A Windows-1252 CSV loses every umlaut and €.
  - A UTF-16 .txt keeps correct text in the knowledge object, but its evidence blocks and chunks are garbage, so **none
    of its keys, not even the ASCII case number, can be found by search**.
- Root causes:
  - `Ingestion/Structural/PlainTextStructuralParser.swift:29`, `CSVStructuralParser.swift:33`,
    `StructuredTextStructuralParser.swift:32` and `Ingestion/Loaders/SpreadsheetLoader.swift:69` all use
    `String(decoding:as: UTF8.self)`.
  - `TextLoader` (`Ingestion/Loaders/TextLoader.swift:141-181`) handles BOM, UTF-16 and CP1252, but not Shift_JIS, GBK
    or EUC-KR, and the structural parsers don't use it.
- Proposed fixes:
  - One shared decoder (BOM, then UTF-8 strict, then UTF-16 by NUL pattern, then `String.Encoding` detection via
    `NSString.stringEncoding(for:…)` limited to Shift_JIS/GBK/EUC-KR/CP1252/Latin-1), used by all four.
  - Record the encoding in metadata, and mark "decoded with a guessed encoding" as partial.

**D10 — S2. A WhatsApp, Signal or Slack export with fewer than 3 messages fails entirely.**

- A short iPhone `_chat.txt`, loose or inside a ZIP, is "reading failed — no text could be read". It is not read as plain
  text.
- Root cause:
  - `Ingestion/Discussion/TextChatExportMapper.swift:64-74`: `minimumMatches = 3`.
  - `Ingestion/Loaders/DiscussionExportLoader.swift:45-49` throws `unreadable` when no mapper claims the file, and does
    not fall back to plain text.
- Proposed fixes:
  - For a file matched by name as a chat export (`_chat.txt`, "WhatsApp Chat - …"), accept 1+ matching lines.
  - Otherwise fall back to `TextLoader`, so the words are at least readable and searchable.

**D11 — S1. Pictures inside Word, Excel and PowerPoint files are never read, and the import receipt says "fully read".**

- The text "PIC-4040" exists only in the picture, and it is missing in all three files.
- The case list does say "Partly read — parsing partial", but there is no review prompt and no "pictures not read" on
  the receipt.
- The structural warning (`docx.embedded_images_unexamined`) is not surfaced.
- Root cause: `ImportReceiptLoader.versionReading` (`Ingestion/Intake/ImportReceipt.swift:225-247`) reads only
  processing status and pages, not structural `partial` or parser warnings. There is no OCR of `word/media`, `xl/media`
  or `ppt/media`.
- Proposed fixes:
  - Receipt outcome "needs review — n pictures not read" from the structural warnings.
  - OCR the embedded pictures as derived parts, through `OfficeEmbeddedImages.swift`, and register them for review.

**D12 — S1. Attachments of an Outlook .msg are listed by name, never read.**

- An .eml's attachments are expanded and read; a .msg's are not ("Penhallow", which is in the attachment, is missing). No
  prompt.
- Root cause: `Ingestion/Structural/MSGStructuralParser.swift:81-94` adds an `attachment` block with the name, MIME type
  and byte count. The `attachDataBinary` bytes are never expanded as child sources (unlike the EML/MIME path).
- Proposed fix: expand `__attach_version1.0_*` `attachDataBinary` (0x3701) as child sources through the container
  coordinator, the same way the EML path does.

**D13 — S2. A password-protected member inside a ZIP is recorded, but no person is told.**

- `container_members` has `secret.txt: encrypted`. The receipt says "unreadable — no text was read" for the whole
  archive, the case list says "Partly read — metadataExtraction partial", and there is no Needs-attention line.
- Root cause: the archive root has no page or evidence report of its members (D6), and container dispositions do not
  reach `ImportReceiptLoader`, `CaseIntakeStages` or `recentFailures`.
- Proposed fix: summarise the container dispositions on the receipt and the case list ("1 member is password-protected:
  secret.txt"), with "Enter password / supply an unprotected copy".

**D14 — S2. The case list shows internal step names.**

- Example: "Partly read — **metadataExtraction partial, parsing blocked, transcription blocked**" on every audio, video,
  archive and .ppt file. The GUI walk D5 rule says internal names are never shown.
- Root cause: `InvestigationWorkspaceIntake.swift:615-616` builds the detail from `$0.state.rawValue`, and `activity()`
  falls back to `d.rawValue` (`:642`) for `metadataExtraction` and others.
- Proposed fix: plain words for each dimension and state. Leave out `metadataExtraction partial`, which is normal.

**D15 — S3. Phone reader coverage.** See the phone section above.

- Root causes:
  - `KalsmritikoshViewer/CaseTextReaders.swift:125-149`: only PDF, pictures (`isImage` `:323-331`: JPEG/PNG/HEIC/TIFF),
    Word (`CaseWordText`) and strict UTF-8 text.
  - .eml and .rtf fall into the UTF-8 `rows` path as raw source.
  - `needsReview` is set only for rendered PDF pages (`:274`).
- Proposed fixes:
  - Add WebP/GIF/BMP to `isImage`.
  - Add a non-UTF-8 text decode (shared with D9).
  - Add MIME and RTF text extraction.
  - Set `needsReview` on picture OCR.
  - Say plainly which Office and archive types are Mac-only.

**D16 — S3. Receipt and Needs-attention technical detail shows raw Swift error dumps with staging paths.**

- Example: `loaderFailure(pluginID: "format.pdf", detail: "passwordProtected(file:///…/kalsmritikosh-staging/intake-…/DE-password.pdf)")`.
  This is the receipt `reason` for failed items.
- Root cause: `ImportReceipt.swift:174` (`r.detail` = `ingest_file_attempts.detail`, raw).
- Proposed fix: run the receipt reason through `UnreadSourceReason.failureReason(stage:detail:)`, as Needs attention
  already does, and keep the raw detail for the technical tooltip only.

**Not defects (worked as intended):**

- The 62-page scan: all 62 pages were recognised and queued, each with its own register number, in 97 s.
- The mixed PDF queued only its scanned page.
- Both frames of the two-frame TIFF were read and queued.
- The truncated JPEG was read partially and queued.
- The phone reader reads TIFF and .docx (OCR pack gaps B and C are closed).
- Every e-mail attachment was expanded.
- The nested ZIP and 7z were expanded.
- The .mkv/.webm files are kept, with the plain "sound not read on this Mac" line.
- No file was dropped silently: every input has a version, a receipt line and a case-list stage.
- The formula cell of an .xlsx written without cached values shows no computed total. That is expected; a workbook saved
  by Excel carries the cached value.

## Files of this pass (uncommitted)

- Fix: `Kalsmritikosh/Ingestion/Structural/DiscussionStructuralParser.swift` (D1).
- Generator:
  - `scripts/eval/format_corpus.py`
  - `scripts/eval/format_corpus_render.swift`
  - `scripts/eval/format_corpus_report.py`
- Corpus: `KalsmritikoshTests/Fixtures/FormatCorpus/` (131 files + `manifest.json`).
- Suite: `KalsmritikoshTests/FormatCorpusTests.swift`.
- Evidence: this file, `matrix.md` and `rows.json`.
