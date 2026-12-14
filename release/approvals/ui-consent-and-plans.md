# Evidence — permission sheet, plan picker, credit meter, offline search results walked in the GUI (gate `ui-consent-and-plans`)

Candidate: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd
Walked by: agent (Claude), 2026-12-15 00:35–01:20 IST, Debug build made by Xcode from the working tree at 44110af3 (no
app, extension or project file differs from 6985bbe0); an ad-hoc walk on `scripts/gui-walk/lib.sh`
(`docs/evidence/gui-walk-2026-12-15/walk-consent.sh`): throwaway ledger (`--ui-test --acceptance-case`), simulated AI
Included plan (or no plan for the picker), nothing bought, no key, nothing sent.

**Status: INCOMPLETE** — the permission sheet did not appear on this candidate (below), and the TestFlight part is
still the owner's.

| Part | Result on 6985bbe0 | Evidence |
|---|---|---|
| Plan picker (no plan) | PASS — now with every plan offered (the relay host is configured): Workbench monthly $4.99 / yearly $39.99 with the 14-day trial; pay as you go 500 credits $9.99 / 2,000 $34.99; AI Included $39.00 / $389.99; AI Pro $99.00 / $989.99; Highest Precision $249.00 / $2,489.99; the renewal disclosure; Restore purchases, Manage subscription, Terms, Privacy | plan-picker.png, plan-picker-texts.txt |
| Offline search results (Online off) | PASS — "Search results for … the 8 best matching passages. Online mode is off, so the AI is not used, so no answer is written" with the passages and sources | (gate acceptance-case-ui, l1-03-answer.png) |
| Turn on AI… (one step) | PASS — the sheet names Anthropic (Claude Opus 5.5) through the publisher's relay, the attestation, the accuracy notice, Privacy policy and Terms; "Allow AI to read case documents you permit" turns Online on | ai-setup-sheet-texts.txt |
| Credit meter | PASS — the Online bar: "Online — answers may use AI Included, AI Pro or Highest Precision (Claude Opus 5.5) · 1,650 of 2,000 credits left this month · resets 14 Jan 2027" | online-bar-credit-meter.png |
| Once-per-case permission sheet, Not now, Allow for this case | **FAIL — not reached**: after AI was turned on, "Was invoice INV-2041 paid twice?" in Ask about this case stayed at "Reconstructing from your archive…" for more than 3 minutes and no permission sheet appeared (two runs, 30 s and 180 s waits). On e61f9002 the sheet appeared after about 2 s. Not fixed (the candidate is frozen) and not yet diagnosed: it may be a product defect on the case Ask path with AI on under the walk simulation, or a walk condition | case-ask-no-permission-sheet.png, consent-walk-output.txt |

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
