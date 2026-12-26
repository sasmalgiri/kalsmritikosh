# GUI walks on the candidate 6985bbe0 — 2026-12-14/15 (AGENT)

Walked by the agent (Claude), not a person. Build: Debug, development-signed, made by Xcode from the working tree at
44110af3 (6985bbe0 + d07780bb release records + 44110af3 CI workflow; `git diff --stat 6985bbe0 HEAD` over the app,
extension, SyncCore and project directories is empty, and the tree had no uncommitted change). Every launch went
through `scripts/gui-walk/lib.sh` `launch_app`: `--ui-test --acceptance-case` (the throwaway ledger of the
supplier-payment acceptance case), a simulated plan that sends and buys nothing (`--ui-walk-simulated-plan=aiIncluded`,
or no plan for the plan picker). Only the walked copy was quit (by its own PIDs).

| File | What |
|---|---|
| `l1-run1-walk-output.txt` | `scripts/gui-walk-l1.sh`, first run 23:36–23:48 IST: 40 passed, 5 failed, 2 limits. The five failures were the walk script out of date, not the app: since CS5 (46b2362c, 2026-12-11) a case report opens "Issue this report" before its preview (routes 53, 54 and the L1 report step), the map header now says "10 document(s) added to the case · 1 not read", and the scan's "could not be read" line appears a few seconds after "Ready" |
| `l1-run2-walk-output.txt`, `l1-run2-routes.tsv` | the same walk after the script update (this commit): **47 passed, 0 failed, 2 stated limits** (money and contradictions without AI) |
| `l1-exports-sha256.txt` | SHA-256 of every file run 2 exported (the files are not committed: the case report names the Mac account's full name as the case owner) |
| `l1-02-case-with-documents.png`, `l1-03-answer.png` | the case with its documents; the answer with its cited passages (Online off) |
| `routes-walk-output.txt`, `routes.tsv`, `routes-exports-sha256.txt` | `scripts/gui-walk-routes.sh`, 00:00–00:35 IST: 63 checks passed, 13 failed (see release/approvals/output-routes.md) |
| `walk-consent.sh`, `consent-walk-output.txt` | an ad-hoc walk for gate ui-consent-and-plans built on `lib.sh` |
| `plan-picker.png`, `plan-picker-texts.txt` | the plan picker with no plan: Workbench, pay as you go, AI Included, AI Pro and Highest Precision with prices, the renewal disclosure, Restore / Manage / Terms / Privacy |
| `ai-setup-sheet-texts.txt`, `online-bar-credit-meter.png` | "Turn on AI…" (one step) and, after Allow, the Online bar with the credit meter "1,650 of 2,000 credits left this month · resets 14 Jan 2027" |
| `case-ask-no-permission-sheet.png` | after AI was turned on, a question in the case stayed at "Reconstructing from your archive…" for over 3 minutes with no permission sheet (two runs) |

Screenshots are window-only and were looked at one by one; the Evidence screen and the report preview are not included
because they show the account's path or full name. Text files were stripped of the account's home path.
