# Format coverage across seven countries: results (Mac, 2026-12-21)

**Owner question (2026-12-21).** Can the app read every format it claims, for cases from different countries and in
different scripts? When a file fails to parse, or is complex, a scan, a photo or handwriting, does the app actually ask a
person to check it?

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
