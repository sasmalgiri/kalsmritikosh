# Automatic GUI walk — first fifteen minutes, output routes, acceptance case (AGENT, 2026-12-09)

Run by the AGENT (Claude), not a person, with `scripts/gui-walk-l1.sh` on 2026-12-09 01:21 IST (run 7; runs 5 and 6 earlier
the same night gave the same route results). The app was the Debug build of commit 7529e670 (base 044d6a20 + accessibility
identifiers only), built to `/tmp/dd-walk`, started with `--ui-test --acceptance-case --ui-walk-simulated-plan=aiIncluded`
(the throwaway ledger of the supplier-payment acceptance case; a simulated AI plan that sends and buys nothing; Online
mode stayed off). Driven through System Events and the AX API (`scripts/gui-walk/axq.swift`), no XCTest Automation Mode;
save panels driven with ⇧⌘G into a temporary folder. Pictures are the app window only, 860 px wide.

Result: **42 checks passed, 4 failed, 2 stated limits.** The 4 failures are one defect (route 19's receipt, below).

| Picture | What it shows |
|---|---|
| `l1-01-read-all.png` | Evidence ▸ Read all folders: 10 added, 9 ready to cite, "Ready"; the unreadable scan under Needs attention |
| `l1-02-case-with-documents.png` | The case made from its question; Add documents… put the 10 files in it: "Read: 9 · Partly read: 0 · Not read: 1" |
| `l1-03-answer.png` | Ask about this case: an answer from the documents by fixed rules (Online off), its sources as chips, "Set up AI … in Settings ▸ Online" as the one next step |
| `l1-04-report-preview.png` | Case file report as PDF… (the map's Export menu) opens its preview |
| `l1-05-report-saved.png` | Saved: "Exported Case file - … .pdf (SHA-256 …), recorded. Coverage at export: …" |
| `a-00-auto-fill.png` | Auto-fill this case: 3 chronology entries, 1 money record, 10 exhibits, each "not reviewed" |
| `a-01-ask-payment.png` | "How much was paid to Dalmia Traders and was any of it refunded?" — cites bank-statement-7718-march.md first |
| `a-02-ask-approval.png` | "Who approved the payment to Dalmia Traders?" — cites both witness statements |
| `a-03-contradictions.png` | Find contradictions without AI: "No contradictions found by the checks run. That does not prove the documents agree." |
| `a-04-later-document.png` | The later document (Vikram Rao's note) added: "Read: 10 · Not read: 1" |
| `a-05-ask-later.png` | "Was the second copy of invoice INV-2041 a second bill?" — cites note-innocent-explanation.md |
| `r01-report-md.png` … `r04-custody.png` | Log & exports: case file report (Markdown), case log CSV, exhibit list CSV, custody report — each "Exported …, recorded" |
| `r19-Timeline-csv.png`, `r19-Timeline-pdf.png` | Outputs ▸ Export timeline…: the file is written, then "Export failed: You don't have permission to save the file “Timeline.csv.receipt.json”" |
| `r42-map-pdf.png` … `r49-money.png` | The case map's Export menu: map PDF, PNG + table CSV (two panels), table CSV, print preview (Save as PDF…), case package HTML, money report |
| `r54-report-word.png` | Case file report as Word: preview, then saved |

## Found (not fixed here — identifiers only were in scope)

1. **Route 19 — the signed receipt is never written (sandbox).** Outputs ▸ "Export timeline, people or documents…" writes the
   chosen file, then fails to write `<file>.receipt.json` beside it ("You don't have permission to save the file … in the
   folder"): the sandbox grants only the URL the save panel returned. The sheet promises "A signed receipt (.receipt.json) is
   written beside every export" and the status line then says "Export failed" although the export file exists. Seen for
   Timeline CSV, Word, PDF and Entities CSV (`ExportCenterView.export()`).
2. **The rules answer is labelled as an AI reading.** With Online off, the answer's footer says "Read from your documents by
   fixed rules — no AI involved", but its badge says "Unverified — AI reading; evidence check failed" and the evidence line
   says "no source is attached" directly above four source chips (`l1-03-answer.png`, `a-01-ask-payment.png`).
3. **Template wording in the report.** The case file report's "Summary of findings" carries the template's starter allegation
   "A1. Unresolved — [Person] [did what] between [date] and [date]" (`l1-04-report-preview.png`); a person who exports at once
   hands over bracketed placeholders.
4. Without AI the rules answer is a list of matching passages (cut mid-word, e.g. "This m”"), not a sentence answer —
   expected under the owner's AI-first decision (2026-11-18), disclosed by the answer itself.

## Stated limits (without AI, said plainly by the app)

- Money: Auto-fill records the amount it found as "not yet classified: 1"; the money report shows no paid/refunded figure
  until AI or a person classifies it (the ₹10,000 debit and ₹2,000 refund are in the cited bank statement).
- Contradictions: the rules found no pair; the witnesses' disagreement is in sentences, which only the AI look compares.

## Not walked automatically

Route 48 (selected branch as a package) needs a map item selected on the canvas; the routes on other screens (ACH, studios,
Data Lab, Work Center, Ask's copy/save/receipt/proof bundle, transcripts, matrix, dossier, notebook, workspaces, slice,
chronology, case story, structured exchange, briefing, findings hand-off, convert, redaction) — see
`release/approvals/output-routes.md` for each and why.
