# L7 scale run — 5,000 documents in one case (2026-12-07)

Love programme L7: "A 5,000-document case imports and answers within stated times on a base Mac, without hangs."

## How it was measured

`KalsmritikoshTests/Scale5000Tests.swift` (switched on only for a measured run; `Scale5000.requested` is committed false
and hosted CI never runs it). 5,000 text documents of five everyday shapes — emails, memos, invoices, bank-statement pages,
interview notes, with varied people, organisations, amounts, dates and references — were added to one new case through the
real **Add documents…** path (`AppState.addDocumentsToCase`, a folder chosen, the parallel readers), on a fresh encrypted
ledger. Then the case file was read, the case report written, and a question asked inside the case. A sampler read the
process's physical memory footprint every 2 seconds.

## Result

| Step | Result |
|---|---|
| Documents added to the case | 5,000 of 5,000 (0 not read, 0 not taken in) |
| Import (read, ledger, case intake) | 454.6 s — 7 min 35 s, 91 ms per document |
| Open the case file | under 0.1 s |
| Case report written | under 0.1 s |
| A question asked in the case | 1.9 s, 8 citations (no AI: the search path) |
| Peak memory footprint | 516 MiB |
| Hangs | none (the run finished in 460 s) |

Machine: the development Mac — 10 cores, 16 GB. **Not yet measured on a base Mac (8 GB).** The run is set up to repeat there:
set `Scale5000.requested = true`, run `Scale5000Tests`, copy the SCALE5000 lines here.

## What it does not cover

- AI reading time: with AI the case picture reads every document once (in parallel parts, at the batch price) — that time
  depends on the provider and is measured in the live evaluation, not here.
- Scans and recordings: OCR and on-device transcription are much slower per document than text; a case of 5,000 scans is
  not this measurement.
- The case's own records were empty (no chronology, people or money yet), so opening the case and writing the report were
  fast; a fully worked case is larger.
