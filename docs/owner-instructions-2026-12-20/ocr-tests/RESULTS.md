# OCR acceptance pack — results (Mac reader, 2026-12-20)

**What ran.** The ten inputs (copied byte-for-byte to `KalsmritikoshTests/Fixtures/OCRAcceptance/`, SHA-256 checked against
`SHA256SUMS.txt`) went through the real Mac reading path in the test host: the structural parser for each type and its
content loader, both over Apple Vision (`VisionOCR()`, as the ingest registry builds it). The phone reader
(`KalsmritikoshViewer/CaseTextReaders.swift`: `CaseLocalReader` + `VisionPageRecognizer`) ran on the same files **in the Mac
host. That is the iPhone reader code, not a device.** iPad rows are NOT RUN because they need a device (owner). Cloud reading
was off and no provider was called. The AI page plan for input 10 is a plan only.

Suite: `KalsmritikoshTests/OCRAcceptancePackTests.swift` (`OCRAcceptancePackTests`, `OCRAcceptancePackPhoneReaderTests`,
`OCRAcceptancePackLoaderFixTests`). macOS 27.2.1 (26B131). Build 4ae27d8c plus the uncommitted working tree. Final run on
2026-12-20 at 09:28 IST: 34 passed, 2 expected failures (the known gaps below), 0 failed. Each row is in `Device-results.csv`.

| Input | Mac | iPhone reader code (Mac host) | Notes |
|---|---|---|---|
| 01 Receipt PNG | PASS | PASS | R-731, 12 March 2026 and INR 12450.00 were read. |
| 02 Same receipt, scan PDF | PASS | PASS | Page 1 was recognised. The phone marks it as a draft that waits for approval. It is a copy of 01, not corroboration. |
| 03 Heading + scan | PASS | PASS | Mac: native "Exhibit A" plus 5 recognised lines with page boxes. The outcome is `nativeAndRecognized` and the amount appears once. Phone: the heading is suspect, so the whole page is read once. |
| 04 No-text control | **PARTIAL** | PASS | The structural reader says "page 1: no text detected". Nothing is invented and the file is not "complete". **But in the app** the loader's empty error fails the plugin, so the file is listed as "reading failed (no text could be read from it)" and the page outcome is not stored (gap A). |
| 05 Native then scan | PASS | PASS | Page 1 is native R-731 and page 2 is recognised R-928. Each amount appears once. The Standard AI plan and a chosen page both send page 2 only. The phone retry of page 2 reads page 2 only. |
| 06 Password | PASS | PASS | Mac: probe says `passwordNeeded`, status `encrypted`, nothing read, and a wrong password is refused. After opening with the test password, R-731 is read from native text. The password does not appear in any record. Phone: stated as locked. |
| 07 Narrow strip 600×60 | PASS | PASS | Mac default: `recognitionSkipped (belowSizeThreshold)`, which is not reported as "no text". Read anyway reads "Dispatch code 873142" in both the parser and the loader. The phone reader has no size filter and reads it. |
| 08 Two-page TIFF | PASS (after fix) | **FAIL** | Mac parser: frame 1 R-731 and frame 2 R-928, each with its own page locator. **The loader read only frame 1** (37/40 words, R-928 missing from the searchable text) and is now fixed. Phone: a TIFF is "unsupported type" (gap B). |
| 09 Word + embedded picture | PASS | **FAIL** | Mac: the paragraph is read. The picture is listed at paragraph 1, target `word/media/image1.png`, marked `unexamined`. Status is `partial` with the warning `docx.embedded_images_unexamined`. Diagnostic: the picture holds R-928 (20/20 words when read as a picture). Phone: a .docx is "unsupported type" (gap C). |
| 10 Long scan, 61 pages | PASS | PASS | All 61 pages are `recognized` and each page carries its own register number (61/61; the loader also has 61/61). Read in 21 s. AI plan: pass 1 is pages 1–60 and continues at 61; pass 2 is page 61 only; page 41 alone sends only 41. |

## Word-level match against `Independent-checks.csv` (Tesseract control, diagnostic only)

Words are lower-cased with outer punctuation trimmed. Every Mac reading matched the control word for word:

- 01, 02, 06 after opening, and 08 frames 1 and 2: 20/20 each.
- 03 heading: 2/2.
- 03 body: 20/20.
- 05: 20/20 on each page.
- 07: 3/3.
- 09 paragraph: 3/3. The picture matched 20/20 when read as a picture, but the Word reader does not read it.
- 10 at pages 1, 40, 41, 60 and 61: 5/5 each.

The phone reader matched the same counts on every input it reads. Vision's line breaks differ from Tesseract's blank lines,
and the native text of 05 and 06 has extra spaces around "/". Neither changes the word match. Vision made no character errors
on these clean synthetic files. This is not a measure of accuracy on real scans.

## Fixed (Loaders)

- **`Kalsmritikosh/Ingestion/Loaders/ImageLoader.swift`: a multi-frame image is now read frame by frame.** The size and
  recognition policy is applied to each frame. Frames are joined in order, a blank line apart, and the KnowledgeObject records
  `frameCount`. Before the fix, Vision given the file URL read only frame 1, so frame 2 of a two-page TIFF was missing from
  the searchable text, even though the structural blocks had it.
- Regression tests that do not need Vision: `OCRAcceptancePackLoaderFixTests` checks that a two-frame TIFF gives 2 reads in
  order and that a single frame is still read once.

## Open: outside the allowed fix scope (each recorded as a known issue in the suite)

- **A. A no-text PDF fails the plugin instead of recording "no text detected".** `PDFLoader` throws `IngestorError.empty`
  when no readable character is found. `ExistingParserPluginAdapter` (in Ingestion/Parsing) turns any loader throw into
  `loaderFailure`, so the structural `noTextDetected` outcome for page 1 is never stored. The import receipt then shows a failed
  reading instead of "Page 1 • No text detected" (brief §1).
  - Suggested fix: in the adapter, when a structural parser exists and the loader's error is `.empty`, run the structural
    parse and keep its outcomes, with status `empty` and no knowledge object.
- **B. The phone reader does not open TIFF.** `CaseLocalReader.isImage` recognises only JPEG, PNG and HEIC, so input 08 is
  `unsupportedType` and its frames are not enumerated.
- **C. The phone reader has no Word reader.** In the standalone path a .docx is `unsupportedType`, so neither the paragraph
  nor the picture is read or listed.

## Vision on this Mac

The test host logs `[e5rt] Unable to find a valid E5 … TextRecognition.framework` and compiles Vision's models into its own
cache on the first recognition in each process. One run removed a cache that an earlier run had marked for rebuild
(`VisionPerform.rebuildCompiledModelCacheIfMarked`). The next process then compiled the models cleanly.

The shared 20-second `TextRecognitionProbe` sometimes expires while the models compile and other test hosts are running.
Twice it skipped every Vision test. The pack waits up to 120 s once more before skipping. `OCRCoverageW3Tests/
headingOverScanWithVision` still uses the 20-second probe and was skipped in the final run.

New user-facing English strings: none.
