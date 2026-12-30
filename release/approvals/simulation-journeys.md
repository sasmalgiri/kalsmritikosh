# Evidence — simulated end-to-end journeys per plan (gate `simulation-journeys`)

Candidate: 887765f2b0a8fc6f9ca4bbeae3f2a3838a2de683
Carried from 8bada503 by: agent (Claude), 2026-12-30. No billing, metering, StoreKit or relay code differs between 8bada503 and this candidate (the difference: the studios' "Fill from case", the jobs' studio links, tests and documents), so the 2026-12-29 runs below stand for it.
Platform: both
Counts: 28/28

**All six plan journeys pass on both platforms; on iPhone all 28 tests pass** (17 PurchaseStoreKitTests with the 6 journeys,
9 CaseReadBudgetTests, 2 AIPriceReconciliationTests), run on test hosts built from 969145d2. On the Mac 14 of 17
PurchaseStoreKitTests pass — the same 3 StoreKit renewal tests fail identically on the shipped tree f762372a on this Mac (record below).


## Record on 8bada503 (previous candidate, kept)

Earlier candidate line: 8bada503e432705e61c409afe29f065b44949a46
Re-run on the candidate: agent (Claude), 2026-12-29, test hosts built from the tree at 969145d2 (no billing, metering or relay code differs between it and 8bada503 — the difference is tests, CI, documents and the AI stamp's receipt line), xcodebuild in Terminal, no network, StoreKit through the local SKTestSession: on the **iPhone simulator** (iPhone 6.9-inch, iOS 27; the whole suite, `/tmp` run 4) `PurchaseStoreKitTests` (with the nested `PlanJourneySimulationTests`), `CaseReadBudgetTests` and `AIPriceReconciliationTests`; on the **Mac** `PurchaseStoreKitTests` (with the journeys).
Earlier platform: both
Earlier counts: 28/28
Mac StoreKit environment: On the Mac 14 of 17 PurchaseStoreKitTests pass, the six plan journeys among them; the 3 that fail — billingRetryWithGraceKeepsAccessUntilGraceEnds (seen on every candidate but 67bf9f87), trialRenewsThenIsCancelledThenExpires and refundRevokesAndRestoreReportsIt ("expected paid, got .introductoryTrial" after a forced renewal) — fail the same way on the shipped Mac tree f762372a run the same evening on this Mac, so they are this Mac's StoreKit test environment, not the candidate; the real renewal, refund and grace are sandbox steps (gate storekit).

**All six plan journeys pass on both platforms; on iPhone all 28 tests pass** (17 PurchaseStoreKitTests with the 6 journeys, 9 CaseReadBudgetTests, 2 AIPriceReconciliationTests). iOS purchases are now confirmed in the app's window scene (969145d2): before it the simulated journeys waited for good on the simulator ("Could not find a UI anchor").

## Record on 82c40e33 (previous candidate, kept)

Earlier candidate line: 82c40e33b5412fa6f5efe89f0d273a090e3e96d1
Re-run on the candidate: agent (Claude), 2026-12-24 10:02 IST, Debug test host built from the tree at 6c576cb4 (no billing, metering or relay code changed between it and 82c40e33), Xcode MCP `RunSomeTests`, no network, StoreKit through the local SKTestSession: `PurchaseStoreKitTests` (with `PlanJourneySimulationTests`), `CaseReadBudgetTests` and `AIPriceReconciliationTests` (the own-key meter at the answering model's prices, the bill reconciled).
Earlier platform: macOS
Earlier counts: 27/28
Earlier accepted failures: 1 — billingRetryWithGraceKeepsAccessUntilGraceEnds, the StoreKit test-environment failure ("expected grace, got .subscribed") seen on every candidate but 67bf9f87; the real grace period is a sandbox step (gate storekit)

**All six plan journeys pass**; 27 of 28 tests pass.

## Record on 2dd810d8 (previous candidate, kept)

Earlier candidate line: 2dd810d8ada23f1d7713ea63cbf19892f03d3fb3
Re-run on the candidate: agent (Claude), 2026-12-19 08:01 IST, Debug test host built from the tree at 54b5e207 (no
billing, metering or relay code changed between it and 2dd810d8), Xcode MCP `RunSomeTests`, no network, StoreKit through
the local SKTestSession: `PurchaseStoreKitTests` (with `PlanJourneySimulationTests`) + `CaseReadBudgetTests`.
Earlier platform: macOS
Earlier counts: 25/26
Earlier accepted failures: 1 — billingRetryWithGraceKeepsAccessUntilGraceEnds, the StoreKit test-environment failure ("expected grace, got .subscribed") seen on every candidate but 67bf9f87; the real grace period is a sandbox step (gate storekit)

**All six plan journeys pass**; 25 of 26 tests pass.

## Record on 67bf9f87 (previous candidate, kept)

Earlier candidate line: 67bf9f871f18817f77386ad1d20874ab822b245c
Re-run on the candidate: agent (Claude), 2026-12-18 09:12 IST, Debug test host built from the tree at 67bf9f87's app code
(e5192073 + test/doc files), Xcode MCP `RunSomeTests`, no network, StoreKit through the local SKTestSession:
`PurchaseStoreKitTests` (with `PlanJourneySimulationTests`) + `CaseReadBudgetTests` — **26 tests, 26 passed**. All six plan
journeys pass; this time the StoreKit grace-period case `billingRetryWithGraceKeepsAccessUntilGraceEnds` passed too (it
failed in the test environment on every earlier candidate; no billing code changed). No billing, metering or relay code
changed since 71139602.

## Record on 71139602 (previous candidate, kept)

Earlier candidate line: 7113960262da87d6b9ac84d0d0d3bc88c6b0b3c7
Re-run on the candidate: agent (Claude), 2026-12-18 03:54 IST, on 71139602 (committed tree), Xcode MCP `RunSomeTests`, Debug
test host, no network, StoreKit through the local SKTestSession: `PurchaseStoreKitTests` (with `PlanJourneySimulationTests`)
+ `CaseReadBudgetTests` — 26 tests, 25 passed, 1 failed. **All six plan journeys pass**; the one failure is the StoreKit
test-environment failure `billingRetryWithGraceKeepsAccessUntilGraceEnds`, as on every candidate. No billing, metering or relay
code changed since 6245396c.

## Record on 6245396c (previous candidate, kept)

Earlier candidate line: 6245396cd2befe13cbd9e5f59096d3909ccf0e89
Re-run on the candidate: agent (Claude), 2026-12-17 11:19 IST, on 8d53f136 (committed tree, no local changes) (walked on 8d53f136; the candidate 6245396c differs from it only in two test files — SettlementRuleTests and CaseWorkspacePackageATests — so the app, extension, viewer and relay code walked are the candidate's), Xcode MCP
`RunSomeTests`, Debug test host, no network, StoreKit through the local SKTestSession: `PurchaseStoreKitTests` (with the
nested `PlanJourneySimulationTests`) + `CaseReadBudgetTests` — 26 tests, 25 passed, 1 failed. **All six plan journeys
pass** and all eight CaseReadBudgetTests pass; the one failure is the StoreKit test-environment failure
`billingRetryWithGraceKeepsAccessUntilGraceEnds` ("expected grace, got .subscribed"), as on every candidate since it was
recorded. No billing, metering or relay code changed since b58b8755 (`git diff b58b8755 8d53f136 -- relay` empty); relay
`npm test` 58/58 as recorded there.

## Record on b58b8755 (previous candidate, kept)

Earlier candidate line: b58b8755049014b5ec36616cb1c9772920887b45
Re-run on the candidate: agent (Claude), 2026-12-15 17:02 IST, on b58b8755 (committed tree; Xcode MCP `RunSomeTests`, Debug test host, no network, StoreKit through the local SKTestSession): `PurchaseStoreKitTests` (with the nested `PlanJourneySimulationTests`) + `CaseReadBudgetTests` — 26 tests, 25 passed, 1 failed. **All six plan journeys pass** and all eight CaseReadBudgetTests pass; the one failure is again the StoreKit test-environment failure `billingRetryWithGraceKeepsAccessUntilGraceEnds` ("expected grace, got .subscribed"). b58b8755 changes, since the run on 4b2a20a5 below, only which permission-sheet copy may decline on dismiss (ConsentSheets.swift) — no billing, metering or relay code. Relay unchanged since that run (`npm test` 58/58 at 08:17 IST).

## Record on 5964fbd6 (candidate withdrawn 2026-12-15, kept)

Earlier candidate line: 5964fbd6b11ce08d399b93c8cc07aa7065621c5e
Re-run on the candidate: agent (Claude), 2026-12-15 08:14 IST, on 4b2a20a5 (committed tree, clean; 5964fbd6 adds only CI files — the batch dealing, the weights file, the workflow and its doc — so the app, extension, viewer and relay code are the candidate's), Xcode MCP `RunSomeTests`, Debug test host, no network, StoreKit through the local SKTestSession: `PurchaseStoreKitTests` (with the nested `PlanJourneySimulationTests`) + `CaseReadBudgetTests` — 26 tests, 25 passed, 1 failed. **All six plan journeys pass** (workbenchJourney, aiIncludedJourney, payAsYouGoJourney, aiProJourney, proLimitMatchesRelaySizeLimit, offlineJourney) and all eight CaseReadBudgetTests pass. The one failure is again `billingRetryWithGraceKeepsAccessUntilGraceEnds` ("expected grace, got .subscribed(… plan: monthly, willRenew: true)"), the StoreKit test-environment failure on this Mac recorded since 2026-11-04; no billing code changed since 6985bbe0 (the app changes are which sheets host the AI permission sheets, two close-then-run sheets starting their work after closing, and one Search empty-screen sentence). Relay `cd relay && npm test`: tests 58, pass 58, fail 0 (2026-12-15 08:17 IST).
Earlier candidate: 6985bbe0650bacc6a9ee9cdc02075256d06d85fd
Re-run on that candidate: agent (Claude), 2026-12-14 23:30 IST, on 6985bbe0 (working tree at 44110af3 = the candidate + release records + the CI workflow; no app, extension, relay or project file differs from 6985bbe0), Xcode MCP `RunSomeTests`, Debug test host, no network, StoreKit through the local SKTestSession: `PurchaseStoreKitTests` (with the nested `PlanJourneySimulationTests`) + `CaseReadBudgetTests` — 26 tests, 25 passed, 1 failed. **All six plan journeys pass** (workbenchJourney, aiIncludedJourney, payAsYouGoJourney, aiProJourney, proLimitMatchesRelaySizeLimit, offlineJourney) and all eight CaseReadBudgetTests pass. The one failure is `billingRetryWithGraceKeepsAccessUntilGraceEnds` ("expected grace, got .subscribed(… plan: monthly, willRenew: true)"), the StoreKit test-environment failure on this Mac recorded on 2026-11-04, 2026-11-18 and 2026-12-01; re-run alone at 23:34: the same failure. It is not one of the plan journeys this gate requires (it passed on 992afe17 and 024fc302). Relay `cd relay && npm test`: tests 58, pass 58, fail 0 (2026-12-14 23:36 IST).
Earlier candidate: 992afe17cab83edc0bc9a60126615e3afc6e5c19
Re-run on the candidate: agent (Claude), 2026-12-05 23:32 IST, on 992afe17 (the pre-freeze check-up 86d3c600 and the legal/privacy review fixes 0024686d, e914d961, d46c67d0, 992afe17 on top of ea0cc7fa; committed tree, only Xcode user metadata and Xcode-extracted string catalogs differ), Xcode MCP `RunSomeTests`, Debug test host, no network: `PurchaseStoreKitTests` (with the nested `PlanJourneySimulationTests`) + `CaseReadBudgetTests` 26/26 passed — all six plan journeys and billingRetryWithGrace. The workbench and AI Included journeys run with the second look on (`.secondLookAlways`, the by-plan rule is pinned in `SecondReviewFixesTests.secondLookByPlan`); the workbench cache check is per request shape since the standing rules became their own cached block (246ff05e). Relay `npm test`: pass 50, fail 0.
Earlier candidate: ea0cc7fa9480727422738525d1835360aee4ce4d
Re-run on the candidate: agent (Claude), 2026-12-01 22:31 IST, on ea0cc7fa (024fc302 + two UI strings that named a real law firm made generic + test-data hygiene; committed tree, only Xcode user metadata differs), Xcode MCP `RunSomeTests`, Debug test host, no network: `PurchaseStoreKitTests` + `CaseReadBudgetTests` 25/26 — **all six plan journeys pass**; the one failure is `billingRetryWithGraceKeepsAccessUntilGraceEnds` ("expected grace, got .subscribed"), the StoreKit test-environment failure on this Mac recorded on 2026-11-04 and 2026-11-18 (it passed on 024fc302 at 20:57 the same day; re-run alone 22:37: same failure). It is not one of the plan journeys this gate requires, and ea0cc7fa changes no billing code.
Earlier candidate (same day): 024fc30284f6ba9d7048fbfb70dd87b2bba6c4f7 — 26/26.
Re-run on the candidate: agent (Claude), 2026-12-01 20:57 IST, on 024fc302 (committed tree; only Xcode-extracted string catalogs and user metadata differ), Xcode MCP `RunSomeTests`, Debug test host, no network: `PurchaseStoreKitTests` (with the nested `PlanJourneySimulationTests`) + `CaseReadBudgetTests` 26/26 passed, 0 failed; all six journeys pass (workbenchJourney, aiIncludedJourney, payAsYouGoJourney, aiProJourney, proLimitMatchesRelaySizeLimit, offlineJourney) and billingRetryWithGrace passed. offlineJourney's labelled-field expectation follows AI-47 (owner 2026-11-23): offline, a labelled field is a search result, not the retired 'Found in the record' rule answer (024fc302, test only). Relay `npm test`: pass 46, fail 0.
Earlier candidate: 56b9e08cfc75d3c37b7c65a145733a2915a8e72a
Re-run on the candidate: agent (Claude), 2026-11-18 23:12 IST, on 56b9e08c: PurchaseStoreKitTests 17/17, all six journeys pass. Before that, 22:08 IST on 5fd9e79f: all six PlanJourneySimulationTests pass (25/26 with the billingRetryWithGrace environment failure). Before that, 13:16 IST on 59874d58 (team folders added): PurchaseStoreKitTests + CaseReadBudgetTests 26/26, all six journeys pass and billingRetryWithGrace passed this time. Before that, 11:10 IST on 32f5bd75 (same result: 25/26, all six journeys pass, the same
billingRetryWithGrace environment failure). The first run that morning, on accd8d67, 10:08 IST, Xcode MCP `RunSomeTests` on the Debug test host, committed tree at
accd8d67 (only Xcode-extracted string catalogs and user metadata differ), no network. `PurchaseStoreKitTests` + `CaseReadBudgetTests`
26 tests: 25 passed, 1 failed. All six `PlanJourneySimulationTests` passed: workbenchJourney, aiIncludedJourney, payAsYouGoJourney,
aiProJourney, proLimitMatchesRelaySizeLimit, offlineJourney. The failure is `billingRetryWithGraceKeepsAccessUntilGraceEnds`
("expected grace, got .subscribed"). This is the StoreKit test-environment failure on this Mac recorded on 2026-11-04 below; it
passed in the same suite on 8b16ffc0 earlier the same morning (17/17). It is not one of the plan journeys this gate requires.
Earlier re-run, kept for the record (candidate 93a3870d): agent (Claude), 2026-11-07 15:21 IST, Xcode MCP `RunSomeTests` on the Debug test host, committed tree at
93a3870d, no network. `PurchaseStoreKitTests` 16/16 passed, including all five `PlanJourneySimulationTests` (workbenchJourney,
aiIncludedJourney, aiProJourney, proLimitMatchesRelaySizeLimit, offlineJourney). The 2026-11-04 record below is kept as history.
Run by: agent (Claude), 2026-11-04, Xcode MCP `RunSomeTests` on the Debug test host (this Mac), no network.
Suite: `KalsmritikoshTests/PlanJourneySimulationTests.swift` (new, test code only), nested in `PurchaseStoreKitTests` so it is
serialised with the other StoreKit sessions (it therefore inherits that suite's "disabled on hosted CI" trait).

## What is real and what is simulated

Real: the StoreKit purchase (SKTestSession with `StoreKit/Kalsmritikosh.storekit`) → entitlement → credit meter → per-case
consent and the stored permission (fingerprint) → the whole-case answer service → the real Online provider's case read →
the answer verifier. Simulated: the network (a fake Anthropic API with prompt caching and usage, and a fake relay mirroring
`relay/src/index.ts` + `policy.ts` — reservation, ceilings, daily limit, allowance before packs, rounding up, refunds, receipt,
refusal codes); the consent sheet's answer; crediting a pack (no relay host in this build); choosing the whole-case limit from
the plan (no product code does this — see limits); the own-key tally recorded into a fixed past month.

## Results (as reported by the tool)

| Test | Result |
|---|---|
| `workbenchJourney` — 14-day trial; no AI tier/no relay id; own key: sheet once (dollars), direct to Anthropic, verified; cached 2nd question, own-key tally matches usage; new document re-asks; "Not now" sends nothing → search results | pass |
| `aiIncludedJourney` — purchase → 2,000 credits; sheet once (credits); confirmed large read; charge = actual rounded up ≤ reserve; receipt drives the meter; new document re-asks; allowance out → `credits-used` 402, nothing forwarded, nothing truncated; 500-credit pack bought with the subscription's appAccountToken, credited once; allowance then pack; `credits-used` again; `daily-limit` 429 | pass |
| `payAsYouGoJourney` (2026-11-15, owner decision pay as you go) — no subscription → 500-credit pack bought with a new random AI account token (appAccountToken), credited once by the fake relay with the pack's own signed transaction → meter shows 500 in packs (no allowance, no reset date); consent once per case with the pack balance on the sheet; metered whole-case read from pack credits; balance used → `credits-used` in pay-as-you-go words, nothing forwarded; meter pre-check offers Buy credits only; a 2,000-credit pack → 2,001; a "new Mac" (token cleared) → Restore reads the token back from the packs (SKIncludeConsumableInAppPurchaseHistory) and shows the relay's balance; nothing credited twice | pass (2026-11-15, `f444ba2d` + this change) |
| `aiProJourney` — purchase → 6,000 credits, 3,000-credit read ceiling; ~600k-token case falls back under AI Included's limit, read whole under Pro's; same read to an AI Included relay → `too-costly` 413; ~820k tokens falls back ("the limit is 800,000") | pass |
| `offlineJourney` — nothing bought, no key, Online off: "Search results for …", no sheet, no send; direct case read refused | pass |
| `proLimitMatchesRelaySizeLimit` | expected failure (`withKnownIssue`) at the time — limit 3 below; **pass with no known-issue marker after the fix (see the update below)** |

New suite alone: 5 tests — 4 passed, 1 expected failure. With the neighbours in one run: 56 tests — 54 passed, 1 failed,
1 expected failure: CaseWholeReadingTests 14/14, AICreditsTests 8/8, AIIncludedTests 7/7, PurchaseTests 11/11,
PurchaseStoreKitTests 10/11 own tests. The failure (known StoreKit-environment failure on this Mac, also on the old .storekit):

`PurchaseStoreKitTests.swift:184 PurchaseStoreKitTests/billingRetryWithGraceKeepsAccessUntilGraceEnds(): Issue recorded: expected grace, got .subscribed(expiresAt: 2026-11-04 03:48:28 +0000, plan: Kalsmritikosh.SubscriptionPlan.monthly, willRenew: true)`

Relay: `npm test` inside `ci/guards/relay-host-match.sh` — pass 17, fail 0 (2026-11-04, this Mac).

## Update 2026-11-04 — the four limits fixed (working tree, uncommitted)

All four limits below are fixed in product code (see docs/RELEASE_CANDIDATE.md, known limits 1–4). Re-run by agent (Claude),
Xcode MCP `RunSomeTests`, Debug test host, no network: `PurchaseStoreKitTests` (with the nested `PlanJourneySimulationTests`)
+ `CaseReadBudgetTests` — 25 tests, 25 passed, 0 failed, 0 expected failures (the journey's plan → limit now calls the product's
`CaseReadLimits.limit`; it is no longer a simulated seam). Relay `npm test`: pass 19, fail 0. The candidate line above still
needs binding to a commit.

## Product limits the journeys found (fixed 2026-11-04 — kept for the record)

1. AI Pro never gets its larger whole-case read: `CaseReadLimits.current()` (`App/Online/CaseReadConsent.swift`) reads
   `kalsmritikosh.caseRead.planLimit`, which nothing writes, so AI Pro reads use the 300k default, not 800k. The listing's
   "larger whole-case reads" is therefore not delivered by this build.
2. The own-key monthly dollar limit is checked in `OnlineCloudProvider.generate` but not in `readCase`.
3. Near the AI Pro limit the app counts only case text (≈2.8M bytes) while the relay's large-read cap of 2,800,000 characters
   also counts the question: a case just under the app's limit is refused `too-large` by the relay.
4. `AICreditMeter.refusal(credits:largeRead:)` / `caseReadPrompt(credits:)` are used only by tests; the app relies on the relay
   to refuse (it does, and no document text reaches Claude when it refuses).
