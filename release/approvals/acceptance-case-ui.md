# Evidence — the acceptance case walked through the UI (gate `acceptance-case-ui`) — AGENT walk

Candidate: 887765f2b0a8fc6f9ca4bbeae3f2a3838a2de683
Branch and version: `ios-universal`, 3.1 (4), one universal app — the Mac and the iPhone/iPad release candidates are this one commit, archived twice
Walked by: AGENT (Claude), not a person, 2026-12-30 — the Mac walk on a signed Debug build (Apple Development, team 6TPTCJD42Q, sandboxed) made by xcodebuild from the tree at 887765f2 (the candidate itself) on this Mac (macOS 27.3.1); throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Platform: both
Script: `scripts/gui-walk-l1.sh`. Evidence: `docs/evidence/gui-walk-2026-12-30/l1/l1-output.txt`.
Counts: 47/47

**Result (Mac): 47 passed, 0 failed, 2 stated limits** (money without AI keeps the found amount "not yet classified";
contradictions without AI: "No automatic comparison ran"); its file routes each produced a non-empty file. iPhone and iPad: the
candidate's changes since the 2026-12-29 iPhone walk (below) are the studios' "Fill from case" and the jobs' studio links, run on
the iPhone simulator in their suites (78/78, the nine-persona simulation among them) — not walked on the screen again.


## Record on 8bada503 (previous candidate, kept)

Earlier candidate line: 8bada503e432705e61c409afe29f065b44949a46
Branch and version: `ios-universal`, 3.1 (4), one universal app
Walked by: AGENT (Claude), not a person, 2026-12-29 — the Mac walk on a signed Debug build (Apple Development, team 6TPTCJD42Q, sandboxed) made from the tree at 969145d2 on this Mac (macOS 27.3.1); the candidate's Mac app code differs from it only in how the AI stamp's receipt line spells "macOS" (written in LegalNotice.swift instead of a helper, same text on the Mac) — the rest of the difference is tests, CI and documents. The iPhone walk on the iOS simulator (iPhone 6.9-inch, iOS 27) with a Debug simulator build of the same tree. Throwaway ledger on the Mac (`--ui-test --acceptance-case`), the built-in fictional sample on iPhone, simulated or no AI plan, nothing sent or bought.
Earlier platform: both
Script: `scripts/gui-walk-l1.sh` (Mac). Evidence: `docs/evidence/gui-walk-2026-12-29/l1/l1-output.txt`.
Earlier counts: 47/47

**Result (Mac): 47 passed, 0 failed, 2 stated limits** (money without AI keeps the found amount "not yet classified";
contradictions without AI: "No automatic comparison ran"). The blank-scan check that failed on this Mac on 2026-12-28 (in the
candidate and the shipped build alike) passes today. The walk's file routes each produced a non-empty file (ROUTE 1–4, 19
with signed receipts, 42–47, 49, 50, 53, 54; ROUTE 48 not driven: it needs a drawn map item selected).

**iPhone (agent walk on the simulator, 2026-12-29, fresh install):** "Before you start" → Agree and continue → welcome →
"Try a sample case" → Evidence ▸ Sources "8 files · 8 read · Ready" → the tutorial (13 steps) → Cases ▸ New case: the workspace
"Project Delta (sample)" preselected with "Bring the workspace's documents into the case" on → the case's Evidence "8 documents
in scope" → Search "Amendment 7" (passages) and a search with no match ("No match among the 8 documents searched") → Settings ▸
Modules without the Mac-only modules → Help → Outputs ▸ Export: "Exported 17 of 17 rows to Timeline.csv", its receipt beside it.
Findings of that walk fixed before the candidate: where the export went is now said; reading counts in two columns; the
purchase strip's sentence whole; module notes in the device's words. The 2026-12-27/28 iPhone and iPad walks of every area
stand (no freeze; store screenshots from them).

## Record on 82c40e33 (previous candidate, kept)

Earlier candidate line: 82c40e33b5412fa6f5efe89f0d273a090e3e96d1
Walked by: AGENT (Claude), not a person, 2026-12-24, Debug build made by Xcode from the tree at c9da04f1. The candidate's Mac app code differs from it only in the EvidenceStore re-read check (a ledger it cannot read fails closed); the rest of the difference is the phone app, tests and website. Throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Earlier platform: macOS
Script: `scripts/gui-walk-l1.sh`; the first-launch agreement: `scripts/gui-walk-agreement.sh` (8/8). Evidence: `docs/evidence/gui-walk-2026-12-24/l1/l1-output.txt`, `docs/evidence/gui-walk-2026-12-24/agreement/`.
Earlier counts: 47/47

**Result on 82c40e33: 47 passed, 0 failed, 2 stated limits** (money without AI keeps the found amount "not yet classified"; contradictions without AI: "No automatic comparison ran"). The walks skip the agreement (`--ui-test`); the agreement walk shows it first, refuses Agree until the box is ticked, then opens the app.

## Record on 2dd810d8 (previous candidate, kept)

Earlier candidate line: 2dd810d8ada23f1d7713ea63cbf19892f03d3fb3
Walked by: AGENT (Claude), not a person, 2026-12-19, Debug build made by Xcode from the tree at 2dd810d8 (the candidate
itself), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Earlier platform: macOS
Script: `scripts/gui-walk-l1.sh`. Evidence: `docs/evidence/gui-walk-2026-12-19/l1/l1-output.txt`.
Earlier counts: 47/47

**Result on 2dd810d8: 47 passed, 0 failed, 2 stated limits** (money without AI keeps the found amount "not yet classified";
contradictions without AI: "No automatic comparison ran" — the new conflict-check state; it no longer reads as a check made).

## Record on 67bf9f87 (previous candidate, kept)

Earlier candidate line: 67bf9f871f18817f77386ad1d20874ab822b245c
Walked by: AGENT (Claude), not a person, 2026-12-18, Debug build made by Xcode from the tree at e5192073 (the candidate
67bf9f87 adds only a test file and documents to it — the app, extension and viewer code walked are the candidate's), throwaway
ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Script: `scripts/gui-walk-l1.sh`. Evidence: `docs/evidence/gui-walk-2026-12-18/l1/l1-output.txt`.

**Result on 67bf9f87: 47 passed, 0 failed, 2 stated limits** (money without AI keeps the found amount "not yet classified";
the rules find no contradiction pair and say that this does not prove the documents agree).

## Record on 71139602 (previous candidate, kept)

Earlier candidate line: 7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7
Walked by: AGENT (Claude), not a person, 2026-12-17/18, Debug build made by Xcode from the committed tree at 71139602 (the
working tree held only evidence files), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing
sent or bought.
Script: `scripts/gui-walk-l1.sh`. Evidence: `docs/evidence/gui-walk-2026-12-17b/l1/l1-output.txt` (and `l1-output-run1.txt`).

**Result on 71139602: 48 passed, 0 failed, 1 stated limit** (money without AI keeps the found amount "not yet classified").
A first run passed 46 with route 46 (print the relationship table: no PDF saved from the print preview) failing; the re-run
passed it — the print panel's timing, no change to printing in this candidate.

## Record on 6245396c (previous candidate, kept)

Earlier candidate line: 6245396cd2befe13cbd9e5f59096d3909ccf0e89
Walked by: AGENT (Claude), not a person, 2026-12-17, Debug build made by Xcode from the committed tree at 8d53f136
(no local changes) (walked on 8d53f136; the candidate 6245396c differs from it only in two test files — SettlementRuleTests and CaseWorkspacePackageATests — so the app, extension, viewer and relay code walked are the candidate's), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Script: `scripts/gui-walk-l1.sh`, 10:30–10:40 IST, window 1440 × 846. Evidence: `docs/evidence/gui-walk-2026-12-17/l1/l1-output.txt`.

**Result on 8d53f136: 47 passed, 0 failed, 2 stated limits** — the same steps and the same two limits as on b58b8755
(money without AI keeps the found amount "not yet classified"; the rules find no contradiction pair and say that this does
not prove the documents agree). Routes 1–4, 19, 42–47, 49, 50, 53 and 54 passed in the same walk.

## Record on b58b8755 (previous candidate, kept)

Earlier candidate line: b58b8755049014b5ec36616cb1c9772920887b45
Walked by: AGENT (Claude), not a person — `scripts/gui-walk-l1.sh`, 2026-12-15 15:55–16:15 IST. Build: Debug, made by
Xcode from the working tree at b58b8755 (only the two walk-script fixes of `scripts/gui-walk-routes.sh` uncommitted; no
app code differs), launched by the script with `--ui-test --acceptance-case --ui-walk-simulated-plan=aiIncluded`
(throwaway ledger; nothing sent or bought; Online off), window sized to 1440 × 846. Evidence:
`docs/evidence/gui-walk-2026-12-15-fix/l1-output.txt`.

**Result on b58b8755: 47 passed, 0 failed, 2 stated limits** — the same steps and limits as the 47-pass run on 6985bbe0
(below): money without AI keeps the found amount "not yet classified" and shows no paid/refunded figure; the rules find no
contradiction pair (the witnesses disagree in sentences) and say that this does not prove the documents agree. Routes 1–4,
19, 42–47, 49, 50, 53 and 54 passed in the same walk.

## Record on 5964fbd6 (candidate withdrawn 2026-12-15, kept)

Earlier candidate line: 5964fbd6b11ce08d399b93c8cc07aa7065621c5e
Re-pointed by: agent (Claude), 2026-12-15 14:45 IST.

**Status on 5964fbd6 (at the time): not complete** — `scripts/gui-walk-l1.sh` has not been run on this commit: the Mac's screen was
locked all session (`IOConsoleLocked = Yes` at 08:13, 13:00 and 14:39 IST). App code changed since 6985bbe0 only in UI
presentation: the AI permission sheets are hosted by the sheets that can ask for them (8a6fda26, after 9844803d), two
sheets start their AI work after closing, and the library's empty Search screen names the open case (cd3c939c); CI run
49483491569 on 5964fbd6 is green. The 47-pass walk on 6985bbe0 (below) is the latest walk. Next step: run the L1 walk on
a Debug build of 5964fbd6 and replace this status with its result.

## Record on the previous candidate 6985bbe0 (kept)

Earlier candidate line: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd
Walked by: AGENT (Claude), not a person — the automatic GUI walk `scripts/gui-walk-l1.sh` (owner rule 2026-11-01: agents
replace human review and are labelled as the agent). Date: 2026-12-14, 23:51–00:00 IST (run 2; run 1 at 23:36). Build:
Debug, development-signed, made by Xcode from the working tree at 44110af3 (6985bbe0 + release records + the CI
workflow; no app, extension or project file differs from 6985bbe0). Launched by the script with `--ui-test
--acceptance-case --ui-walk-simulated-plan=aiIncluded` (the throwaway ledger of the supplier-payment acceptance case;
nothing sent or bought; Online off). Evidence: `docs/evidence/gui-walk-2026-12-15/` (README, both runs' output, the
routes table, SHA-256 of every export, two screenshots).

Run 1 had 5 failures, all from the walk script being older than the app: since CS5 (46b2362c, 2026-12-11) a case report
opens "Issue this report" (recipient, language, template, paper) before its preview; the map header says "10 document(s)
added to the case · 1 not read" instead of the coverage line; the scan's "could not be read" line appears seconds after
"Ready". The script now presses Preview… on that dialog (defaults kept), accepts the map header's count and waits up to
90 s for the scan's line. Run 2 with the updated script: **47 passed, 0 failed, 2 stated limits.**

| Step | Result (run 2) |
|---|---|
| A1 First launch: the profession chooser; Investigator chosen | PASS |
| A2 Evidence ▸ Read all folders: "Ready", 9 ready to cite; the unreadable scan under Needs attention | PASS |
| A3 New case from the question; the case opens under it, on its map | PASS |
| A4 Add documents… (every file): "10 document(s) added to the case · 1 not read" | PASS (l1-02-case-with-documents.png) |
| A5 Ask about this case, "Was invoice INV-2041 paid twice?": answered from the case's documents, Online off, 8 case documents cited, one next step "Set up AI … in Settings ▸ Online" | PASS (l1-03-answer.png) |
| A6 Case file report as PDF… → Issue this report → Preview… → Save…: the PDF written (52,428 bytes, begins %PDF); L1 path in 121 s | PASS |
| A7 The case report names the unreadable scan as not read | PASS |
| A8 Auto-fill this case: 3 chronology entries, 1 money record, 10 exhibits, each "not reviewed" | PASS |
| A9 "How much was paid to Dalmia Traders and was any of it refunded?" cites bank-statement-7718-march.md | PASS |
| A10 "Who approved the payment to Dalmia Traders?" cites both witness statements | PASS |
| A11 The later document added: "Read: 10 · Partly read: 0 · Not read: 1" | PASS |
| A12 "Was the second copy of invoice INV-2041 a second bill?" cites note-innocent-explanation.md | PASS |
| A13 Money report after Auto-fill | LIMIT (no AI): "not yet classified: 1", no paid/refunded figure; said plainly |
| A14 Find contradictions | LIMIT (no AI): "No contradictions found by the checks run. That does not prove the documents agree." |

The walk also exported routes 1–4, 19 (CSV, Word, PDF, entities, each with its receipt line), 42–47, 49, 50, 53 and 54:
all PASS (see gate `output-routes`).

Limits: Debug development build, not the Distribution build; Online off (the AI paths are gate `ui-consent-and-plans`);
citations checked by document name; an agent's walk, labelled as such. The exported report names the Mac account's full
name as the case owner (the throwaway ledger takes it from macOS), so the exports are recorded by digest only.

## Earlier record (candidate 7529e670, kept)

Earlier candidate: 7529e670028b5cf8ecb43ea6eaa93fb161d55090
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
