# Evidence — the acceptance case walked through the UI (gate `acceptance-case-ui`) — AGENT walk

Candidate: 7529e670028b5cf8ecb43ea6eaa93fb161d55090
Walked by: AGENT (Claude), not a person — the automatic GUI walk `scripts/gui-walk-l1.sh` (owner rule 2026-11-01: agents
replace human review and are labelled as the agent). Date: 2026-12-09, 01:21–01:29 IST (run 7; runs 5 and 6 the same night
gave the same results). Build: Debug, development-signed, built from the tree committed as 7529e670 (044d6a20 + accessibility
identifiers only; nothing else in Kalsmritikosh/ differs) to `/tmp/dd-walk`. Launched with `--ui-test --acceptance-case
--ui-walk-simulated-plan=aiIncluded`: the throwaway ledger holding the supplier-payment acceptance case
(Resources/Fixtures/AcceptanceSupplierPayment: invoice INV-2041 and two e-mail copies, a bank debit of ₹10,000 and a refund
of ₹2,000, two witness statements that disagree about approval, an unrelated memo, two service reports, an unreadable scan,
and a later note); a simulated AI plan that sends and buys nothing; Online mode off throughout (no AI read anything).
Driven through System Events and the AX API, no XCTest Automation Mode. Evidence: `docs/evidence/gui-walk-2026-12-08/l1-and-routes/`
(README, walk-output.txt, exports-sha256.txt, 24 window-only screenshots).

Re-walk needed at re-freeze: this record names the commit walked. When the candidate is frozen on a later commit, run
`APP=<Debug build of the candidate> bash scripts/gui-walk-l1.sh` again and update the Candidate line.

## Steps

| Step | Result | Evidence |
|---|---|---|
| A1 First launch: the profession chooser; Investigator chosen | PASS | walk-output.txt |
| A2 Evidence ▸ Read all folders: 10 added, 9 ready to cite, "Ready"; the unreadable scan named under Needs attention | PASS | l1-01-read-all.png |
| A3 New case from the question "Was the supplier paid twice, and who approved it?"; the case opens under it, on its map | PASS | l1-02-case-with-documents.png |
| A4 Add documents… (the acceptance folder, every file): "10 document(s) added to the case … 1 not read: scan-receipt-unreadable.pdf"; "Read: 9 · Partly read: 0 · Not read: 1" | PASS | l1-02-case-with-documents.png |
| A5 Ask about this case, "Was invoice INV-2041 paid twice?": answered from the case's documents by fixed rules (Online off), sources cited (invoice-INV-2041.md, both e-mail copies, both statements …), one next step "Set up AI … in Settings ▸ Online" | PASS | l1-03-answer.png |
| A6 Case file report as PDF… → preview → Save…: the file written, read back and recorded ("Exported … (SHA-256 …), recorded. Coverage at export: Read: 9 · Partly read: 0 · Not read: 1") — 83 s from launch | PASS | l1-04-report-preview.png, l1-05-report-saved.png |
| A7 The case report names the unreadable scan as not read | PASS | exports (case file report .md) |
| A8 Auto-fill this case: 3 chronology entries, 1 money record, 10 exhibits, each "not reviewed" | PASS | a-00-auto-fill.png |
| A9 "How much was paid to Dalmia Traders and was any of it refunded?" cites bank-statement-7718-march.md | PASS | a-01-ask-payment.png |
| A10 "Who approved the payment to Dalmia Traders?" cites both witness statements (statement-asha-rao.md, statement-vikram-rao.md) | PASS | a-02-ask-approval.png |
| A11 The later document (Vikram Rao's note) added to the open case: "Read: 10 · Partly read: 0 · Not read: 1" | PASS | a-04-later-document.png |
| A12 "Was the second copy of invoice INV-2041 a second bill?" cites note-innocent-explanation.md | PASS | a-05-ask-later.png |
| A13 Money report after Auto-fill | LIMIT (no AI) | The amount found is kept as "not yet classified: 1"; no paid/refunded figure until AI or a person classifies it. Said plainly; nothing invented |
| A14 Find contradictions | LIMIT (no AI) | The rules found no pair and say "That does not prove the documents agree." The witnesses disagree in sentences, which only the AI look compares — a-03-contradictions.png |

Result: all twelve steps PASS; two stated limits of the AI-off path (owner decision 2026-11-18: AI-off analysis gaps are
disclosed, not fixed).

## Defects seen on the way (not fixed in this walk; identifiers only were in scope)

1. The rules answer (Online off) carries the badge "Unverified — AI reading; evidence check failed" and "no source is
   attached" directly above its source chips, while its footer says "no AI involved" (l1-03-answer.png, a-01-ask-payment.png).
2. The case file report's "Summary of findings" prints the template's starter allegation with its brackets:
   "A1. Unresolved — [Person] [did what] between [date] and [date]" (l1-04-report-preview.png).
3. The AI-off answer is a list of matching passages, some cut mid-word ("This m”").

## Limits of this evidence

- Debug development build on the owner's Mac, not the Distribution build; Online mode off — the AI paths (consent sheet,
  whole-case read) are gate `ui-consent-and-plans`, and no AI read was possible under the walk simulation.
- Citations are checked by document name in the answer sheet, not by opening each cited passage.
- An agent's walk, labelled as such; not a person's approval.
