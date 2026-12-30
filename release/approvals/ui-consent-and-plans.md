# Evidence — permission sheet, plan picker, credit meter, offline search results walked in the GUI (gate `ui-consent-and-plans`)

Candidate: 887765f2b0a8fc6f9ca4bbeae3f2a3838a2de683
Walked by: AGENT (Claude), not a person, 2026-12-30, on a signed Debug build (Apple Development, team 6TPTCJD42Q, sandboxed) made by xcodebuild from the tree at 887765f2 (the candidate itself) on this Mac (macOS 27.3.1); throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Platform: macOS
Script: `docs/evidence/gui-walk-2026-12-15/walk-consent.sh` (`SKIP_PLANS=1`). Evidence: `docs/evidence/gui-walk-2026-12-30/consent/walk-output.txt`.
Counts: 8/8

**Agent part on 887765f2: 8 passed, 0 failed** — documents read; a case with its documents; "Turn on AI…" opens the setup sheet;
Allow in it; the once-per-case permission sheet appears; "Not now" gives search results with nothing sent; the sheet asks again
after "Not now"; Allow lets the send go ahead (stopped by the walk's simulation).

**Status: INCOMPLETE** until the owner step SHIP-13 (the credit meter on a real AI plan in TestFlight).


## Record on 2dd810d8 (previous candidate, kept)

Earlier candidate line: 2dd810d8ada23f1d7713ea63cbf19892f03d3fb3
Walked by: AGENT (Claude), not a person, 2026-12-19, Debug build made by Xcode from the tree at 2dd810d8 (the candidate
itself), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Earlier platform: macOS
Script: `docs/evidence/gui-walk-2026-12-15/walk-consent.sh` (`SKIP_PLANS=1`). Evidence: `docs/evidence/gui-walk-2026-12-19/consent/walk-output.txt`.
Earlier counts: 8/8

**Agent part on 2dd810d8: 8 passed, 0 failed.**

**Earlier status: INCOMPLETE** until the owner step SHIP-13 (the credit meter on a real AI plan in TestFlight).

## Record on 67bf9f87 (previous candidate, kept)

Earlier candidate line: 67bf9f871f18817f77386ad1d20874ab822b245c
Walked by: AGENT (Claude), not a person, 2026-12-18, Debug build made by Xcode from the tree at e5192073 (the candidate
67bf9f87 adds only a test file and documents to it — the app, extension and viewer code walked are the candidate's), throwaway
ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Script: `docs/evidence/gui-walk-2026-12-15/walk-consent.sh` (`SKIP_PLANS=1`). Evidence: `docs/evidence/gui-walk-2026-12-18/consent/walk-output.txt`.

**Agent part on 67bf9f87: 8 passed, 0 failed.** A first run (`walk-output-run1.txt`, 1 passed, 3 failed) found the
first-launch "Your work" sheet still open when it pressed New case (the sheet came up after the walk's first click; its
screenshot shows it) — the walk's timing; no change to that sheet, consent or plans in this candidate.

**Status: INCOMPLETE** until the owner step SHIP-13 (the credit meter on a real AI plan in TestFlight).

## Record on 71139602 (previous candidate, kept)

Earlier candidate line: 7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7
Walked by: AGENT (Claude), not a person, 2026-12-17/18, Debug build made by Xcode from the committed tree at 71139602 (the
working tree held only evidence files), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing
sent or bought.
Script: `docs/evidence/gui-walk-2026-12-15/walk-consent.sh` (`SKIP_PLANS=1`). Evidence: `docs/evidence/gui-walk-2026-12-17b/consent/walk-output.txt`.

**Agent part on 71139602: 8 passed, 0 failed.**

**Status: INCOMPLETE** until the owner step SHIP-13 (the credit meter on a real AI plan in TestFlight).

## Record on 6245396c (previous candidate, kept)

Earlier candidate line: 6245396cd2befe13cbd9e5f59096d3909ccf0e89
Walked by: AGENT (Claude), not a person, 2026-12-17, Debug build made by Xcode from the committed tree at 8d53f136
(no local changes) (walked on 8d53f136; the candidate 6245396c differs from it only in two test files — SettlementRuleTests and CaseWorkspacePackageATests — so the app, extension, viewer and relay code walked are the candidate's), throwaway ledger (`--ui-test --acceptance-case`), simulated AI Included plan, nothing sent or bought.
Script: `docs/evidence/gui-walk-2026-12-15/walk-consent.sh` (`SKIP_PLANS=1`), 10:28 IST. Evidence:
`docs/evidence/gui-walk-2026-12-17/consent/walk-output.txt`.

**Agent part on 8d53f136: 8 passed, 0 failed** — Turn on AI… and its setup sheet, the once-per-case permission sheet over
the Ask panel, Not now (search results, nothing sent), asked again after Not now, Allow (the send stopped by the walk
simulation), the credit meter ("1,650 of 2,000 credits left this month"). ConsentSheets, the plan picker and the meter are
unchanged code since b58b8755.

**Status: INCOMPLETE** until the owner step SHIP-13 (the credit meter on a real AI plan in TestFlight).

## Record on b58b8755 (previous candidate, kept)

Earlier candidate line: b58b8755049014b5ec36616cb1c9772920887b45
Walked by: agent (Claude), 2026-12-15 14:56–15:05 IST, Debug build made by Xcode from b58b8755 (committed); the same
`docs/evidence/gui-walk-2026-12-15/walk-consent.sh` (`SKIP_PLANS=1`), throwaway ledger, simulated AI Included plan,
nothing sent or bought. Evidence: `docs/evidence/gui-walk-2026-12-15-consent-recheck/`.

**Agent part on b58b8755: 8 passed, 0 failed** — the once-per-case permission sheet over the Ask panel, Not now (search
results, nothing sent), asked again after Not now, Allow for this case (the send stopped by the walk simulation), the
credit meter. The same walk on a build of 5964fbd6 passed 7 of 8 (no sheet was shown and the case read was declined
without the person) — a product defect in 8a6fda26, fixed in b58b8755 (every open nested host presents the sheets, as on
9844803d; only the innermost copy may decline on dismiss). The plan picker, Turn on AI…, the credit meter text and the
offline results are unchanged code since 6985bbe0 (walked there, below).

**Status: INCOMPLETE** until the owner step SHIP-13 (the credit meter on a real AI plan in TestFlight) is recorded.

## Record on 5964fbd6 (candidate withdrawn 2026-12-15, kept)

Earlier candidate line: 5964fbd6b11ce08d399b93c8cc07aa7065621c5e
Re-pointed by: agent (Claude), 2026-12-15 14:45 IST.

**Status on 5964fbd6 (at the time): not complete** — the permission-sheet walk has not been run on this commit. Since the 8/8 walk on
9844803d (below), 8a6fda26 changed how the permission sheets are presented: `ConsentSheetHosts` is now an ordered list
(only the innermost open host presents), eleven more sheets host them, and "Run job now" / "Look for conflicts with AI"
start their work after their sheet has closed. Covered by unit tests (LovableProgramTests
`askPanelHostsThePermissionSheets`, `everyAIStartingSheetHostsThePermissionSheets`; 296 tests of the touching suites; the
full CI run 49483491569 green), not yet by a GUI walk: the Mac's screen was locked all session (`IOConsoleLocked = Yes`
at 08:13, 13:00 and 14:39 IST), so System Events cannot drive the app. Next step: the same
`docs/evidence/gui-walk-2026-12-15/walk-consent.sh` (`SKIP_PLANS=1`) on a Debug build of 5964fbd6. The plan picker, Turn
on AI…, the credit meter and the offline results (below) are unchanged code since 6985bbe0. Owner step SHIP-13 (the
credit meter on a real AI plan in TestFlight) is still open.

## Record on the previous candidate 6985bbe0 (kept)

Earlier candidate line: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd
Walked by: agent (Claude), 2026-12-15 00:35–01:20 IST, Debug build made by Xcode from the working tree at 44110af3 (no
app, extension or project file differs from 6985bbe0); an ad-hoc walk on `scripts/gui-walk/lib.sh`
(`docs/evidence/gui-walk-2026-12-15/walk-consent.sh`): throwaway ledger (`--ui-test --acceptance-case`), simulated AI
Included plan (or no plan for the picker), nothing bought, no key, nothing sent.

**Status: INCOMPLETE** — on 6985bbe0 itself the permission sheet did not appear (a product defect, below); it is fixed in
9844803d and walked there (next section), so the candidate needs that commit; the TestFlight part is still the owner's.

## Re-walk on the fix 9844803d (agent, 2026-12-15 05:15–05:20 IST)

Root cause (product defect, regression since L2 43d84a66, 2026-12-06 — after e61f9002): "Ask about this case" became a
sheet of the case screen, while the permission sheets (case read, outbound, import, archive question) were presented
only by the window root (`ConsentSheets` in KalsmritikoshApp). A macOS window shows one sheet at a time, so the root's
"Let the AI read this case?" never appeared over the Ask panel and `CaseReadConsent.request` waited for an answer
forever — the question stayed at "Reconstructing from your archive…". On e61f9002 the case Ask was a screen, not a
sheet, so the root could present it. Proof on the build: the same walk, unchanged, passes once the Ask panel hosts the
sheets itself (`ConsentSheets(nested: true)`; the root's copies stand down while it is open). Not a walk artefact.

Build: Debug made by Xcode from 9844803d (6985bbe0 + d07780bb/44110af3/d89cd613 records and CI + the fix); the same
`walk-consent.sh` (`SKIP_PLANS=1`), throwaway ledger, simulated AI Included plan, nothing sent or bought. **8 passed, 0 failed.**
Evidence: `docs/evidence/gui-walk-2026-12-15-consent-fix/`.

| Part | Result on 9844803d | Evidence |
|---|---|---|
| Once-per-case permission sheet | PASS — over the Ask panel within seconds: Anthropic (Claude Opus 5.5) through the publisher's relay, 9 documents (7 KB, about 2,510 tokens), the unread scan named, the estimate (at most about 23 credits first read, about 21 per question) and "You have 1,650 credits left" | consent-sheet.png, c03-consent-texts.txt |
| Not now | PASS — nothing sent; "You have not allowed the AI to read this case's documents, so these are search results" | consent-not-now.png |
| Asks again after Not now; Allow for this case | PASS — the sheet came back for the next question; after Allow the send went ahead and was stopped by the walk simulation ("Walk simulation — nothing sent") | consent-allowed.png, c05-allowed-texts.txt |
| Credit meter | PASS (unchanged) — 1,650 of 2,000 credits left this month | consent-walk-output.txt |

Tests: LovableProgramTests/askPanelHostsThePermissionSheets (new) and 24 suites touching the changed files (216 tests)
pass; `bash ci/guards/run-all.sh` clean.

| Part | Result on 6985bbe0 | Evidence |
|---|---|---|
| Plan picker (no plan) | PASS — now with every plan offered (the relay host is configured): Workbench monthly $4.99 / yearly $39.99 with the 14-day trial; pay as you go 500 credits $9.99 / 2,000 $34.99; AI Included $39.00 / $389.99; AI Pro $99.00 / $989.99; Highest Precision $249.00 / $2,489.99; the renewal disclosure; Restore purchases, Manage subscription, Terms, Privacy | plan-picker.png, plan-picker-texts.txt |
| Offline search results (Online off) | PASS — "Search results for … the 8 best matching passages. Online mode is off, so the AI is not used, so no answer is written" with the passages and sources | (gate acceptance-case-ui, l1-03-answer.png) |
| Turn on AI… (one step) | PASS — the sheet names Anthropic (Claude Opus 5.5) through the publisher's relay, the attestation, the accuracy notice, Privacy policy and Terms; "Allow AI to read case documents you permit" turns Online on | ai-setup-sheet-texts.txt |
| Credit meter | PASS — the Online bar: "Online — answers may use AI Included, AI Pro or Highest Precision (Claude Opus 5.5) · 1,650 of 2,000 credits left this month · resets 14 Jan 2027" | online-bar-credit-meter.png |
| Once-per-case permission sheet, Not now, Allow for this case | **FAIL — not reached**: after AI was turned on, "Was invoice INV-2041 paid twice?" in Ask about this case stayed at "Reconstructing from your archive…" for more than 3 minutes and no permission sheet appeared (two runs, 30 s and 180 s waits). On e61f9002 the sheet appeared after about 2 s. Diagnosed and fixed in 9844803d (above): a product defect — the root cannot show the permission sheet over the Ask panel | case-ask-no-permission-sheet.png, consent-walk-output.txt |

Owner step still open (SHIP-13, unchanged): the credit meter on a real AI plan in TestFlight.

## Earlier record (candidate e61f9002, kept)

Earlier candidate: e61f9002e1c653d5377620ceb28942f72fda223f
Walked by: agent (Claude), 2026-11-18/19, Debug builds of `56b9e08c` (permission sheet) and of the tree committed as `e61f9002`
(plans, meter, offline results); disposable ledger (`--acceptance-case`), simulated AI Included plan (`--ui-walk-simulated-plan`),
nothing bought, no key, nothing sent. Screenshots: `docs/evidence/ui-walk-2026-11-18/`.

| Part | Result | Screenshot |
|---|---|---|
| Once-per-case permission sheet | Appears on the first question in the case; lists 9 documents and the 1 not read, the estimate and credits left; waits | consent-sheet.jpg |
| Not now | Nothing sent; "You have not allowed the AI to read this case's documents, so these are search results" | consent-not-now.jpg |
| Allow for this case | The send goes ahead (stopped by the walk simulation, nothing leaves) | consent-allowed.jpg |
| Credit meter | "1,650 of 2,000 credits left this month · resets …" in the Online bar | credit-meter.jpg |
| Plan picker (no plan) | Workbench monthly / yearly, 14-day trial, renewal disclosure, Restore / Manage / Terms / Privacy | plan-picker-workbench.jpg |
| Offline search results | The passage, the AI-off sentence, confidence and source; the reason named | w17.jpg, exports/ |

Owner step (after the relay is deployed — SHIP-13), as written on e61f9002: walk the plan picker again with AI Included and AI Pro offered (done by the agent on 6985bbe0, above), and the credit meter on a real AI plan in TestFlight (still open). Until then this gate stays OPEN.
