# Evidence-reading program — work order (owner 2026-12-18)

Sources: `Kalsmritikosh_Human_Review.md` (human verification of scanned evidence) and `Kalsmritikosh_OCR_and_Astra.md`
(OCR coverage, AI conflict review, Astra), both reviewed at 6f492926; kit scripts in this folder.

Owner decisions 2026-12-18:
- **In this release.** "Do not freeze now; put the scan-review, OCR and conflict-state work into this release, then re-run
  all verification." Work happens on `investigations-next`; the 67bf9f87/6f492926/b2449d1b records stay with their SHAs.
- **Astra:** "Build the Astra provider choice and Responses-API adapter behind an off-by-default switch, tested only with
  mock replies on the Mac. No network calls, no case data sent, no disclosure changes until you approve a pilot."
- DEVONthink switched off for this release (17bd9656).
- The retired rule contradiction finder stays off (as before).

## Workstreams

| ID | Scope | Brief sections | Status |
|---|---|---|---|
| W1 | Phone store: text lookup by case/evidence/version/part (not part hash); partly-read text never current; manual entry with real page/time range, draft → explicit approval, text + decision + coverage in one transaction, typed input kept on failure; report freshness pinned to the approved text digest; image-only PDF pages rendered and read locally; retry of incomplete pages | HR §2 rows 4–6, OCR §2 rows 1–2 | open |
| W2 | Mac approval core: reading revisions, append-only decisions, current pointer (migration); one approved-text resolver; drafts (OCR, AI page readings, rescue text, typed) kept out of chunks, FTS, embeddings, case reader, AI context, exports until approved; legacy transcriptions marked unverified | HR §1, §2 rows 1–3, §4 A–D, §4 F | open |
| W3 | Mac OCR coverage: scanned body under a native heading, short-text garble bypass, per-page outcomes (render failure / no text / empty / visual-only / unresolved), narrow images force-read, TIFF frames, embedded images in Word/PowerPoint/Excel marked unexamined, fixed 0.6/0.7 values never shown as accuracy, AI rescue page-range picker (no resending pages 1–40 for page 41) | HR §2 rows 7–8, OCR §2 rows 3–9 | open |
| W4 | Conflict-check states: unavailable / awaiting consent / declined / running / interrupted / failed / partial / completed / stale; "No automatic comparison ran"; no completion receipt before a real comparison; preview wording | HR §2 row 9, OCR §3 | open |
| W5 | Import receipt: per-import, original item IDs, mutually exclusive outcomes, pages and child objects counted separately, persistent until dismissed, links to failed/partial items | OCR §1, HR §3 intake example | open |
| W6 | Astra: provider choice (off), Responses-API adapter (text, labelled page images, structured output, refusals, incomplete, usage, cancellation), mock tests only; helper allow-list and disclosures unchanged | OCR §4 | open |
| W7 | Review UI: Mac/iPad split view (original left, "Scan reading · Unverified" right), iPhone pinned crop; region ↔ text links, add missed text / remove spurious / crossed out / unclear / request better copy / no readable text; per-region and page checks; approve / hold / withdraw; review queue | HR §3 | open (after W1/W2) |
| W8 | Native tests HR01–HR20 and the OCR acceptance inputs (companion ZIP not received) | HR §5, OCR §5 | open |
