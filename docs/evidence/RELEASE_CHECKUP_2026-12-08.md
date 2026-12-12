# Release check-up — 2026-12-08 (Track D)

Measured by the agent (Claude) on 2026-12-08, on this Mac, on `investigations-next` at 4d591495 (the persona-walk pictures,
head of the branch) and against the frozen candidate 992afe17 (`docs/RELEASE_CANDIDATE.md`, current section). The owner's
decision of 2026-12-06 governs: nothing is published until every condition in `docs/LOVABLE_PROGRAM.md` is met or waived,
then a new candidate is frozen (programme step 7). So this is a check-up of where each gate stands, not a request to
publish.

How it was measured:
- `bash scripts/release-check.sh` (reads `ci/release-gates.json`; runs the command gates, reads the evidence, artifact and
  approval records; no xcodebuild, no network, no App Store credentials) — run twice: on the branch head
  (`--candidate` defaulting to HEAD) and with `--candidate 992afe17`. Each run took about 45 s.
- Hosted CI read from GitHub with `gh run list` / `gh run view` (read only).
- Nothing was built for this table; the app's own tests for the L2/L8 work of the same day are in
  `docs/evidence/L8_POLISH.md` and the commit that carries this file.

## Gates

| Gate | On head 4d591495 | On candidate 992afe17 | Status today | Evidence / what is left |
|---|---|---|---|---|
| guards | PASS | PASS | **pass** | `bash ci/guards/run-all.sh`: all 20 guards clean, incl. the relay host/model match and the frozen evaluation protocol (sha256 7374029b…, 1 amendment) |
| claims | PASS | PASS | **pass** | `scripts/check-claims.sh` |
| schema-pin | PASS | PASS | **pass** | schema v224 pinned in `MigrationMatrixTests` |
| fair-eval | PASS | PASS | **pass** | a recorded fair evaluation for the pinned model; relay `policy.ts`, `wrangler.toml` and `AIPricing.relayModel` name one model |
| no-debug-boot-args-in-release | PASS | PASS | **pass** | acceptance-case and sample-archive boot arguments compiled out of Release |
| relay-host-configured | PASS | PASS | **pass** | `AIIncludedRelay.host` set; `relay-host-match.sh` agrees with the network helper |
| ci | OPEN | OPEN | **needs hosted CI** | Hosted "Build + Guards" on 4d591495 (run 47908925090, 2026-12-07): six jobs green, **build-and-test failed** (another agent is fixing it). No run of 992afe17 itself; every run on the branch from 2026-12-02 09:10 UTC on was cancelled or failed (46848246541 f0acc29f … 47908925090 4d591495; the jobs were read only for the last one). The last green runs are 46819472598 on 039a5abb (2026-12-02) and 46700194203 on c8742eff (ea0cc7fa's code, 2026-12-01, the one recorded). The record's format defect is fixed (below) — the gate now reads the one current `Candidate:` line, ea0cc7fa, and stays OPEN until a green run of the new candidate is recorded |
| candidate-packet | OPEN | PASS | **pass for 992afe17; re-freeze needed** | `docs/RELEASE_CANDIDATE.md` names 992afe17 (schema v224). Head is 72 commits further on, 52 of them changing the app, share extension or relay (the love programme); a new candidate is frozen at programme step 7, not now |
| simulation-journeys | OPEN | PASS | **pass for 992afe17; re-run at re-freeze** | `release/approvals/simulation-journeys.md`: PurchaseStoreKitTests + CaseReadBudgetTests 26/26 on 992afe17, relay `npm test` 50/50 |
| acceptance-case-ui | OPEN | OPEN | **needs a GUI walk** | `release/approvals/acceptance-case-ui.md` missing — the acceptance case walked in the GUI on the candidate's code |
| ui-consent-and-plans | OPEN | OPEN | **needs a GUI walk (after the relay, with AI plans offered)** | the record is for e61f9002 and carries the TODO "walk the plan picker again with AI Included and AI Pro offered … credit meter on a real AI plan in TestFlight" |
| output-routes | OPEN | OPEN | **needs a GUI walk** | `release/approvals/output-routes.md` missing — every route in `docs/OUTPUT_ROUTES_INVENTORY.md` retested (file, clipboard, print) |
| persona-journeys-distribution | OPEN | OPEN | **needs owner (Distribution build)** | no `release/artifacts/persona-journeys-distribution.json` (`release/artifacts/` does not exist yet) |
| distribution-archive | OPEN | OPEN | **needs owner** | signed Mac App Store archive, validated and uploaded |
| testflight | OPEN | OPEN | **needs owner** | TestFlight build installed, journeys repeated on it |
| storekit | OPEN | OPEN | **needs owner** | real StoreKit (sandbox/TestFlight) trial, purchase, restore, refund — the in-process simulation does not satisfy it |
| legal-privacy | OPEN | **FAIL** | **needs owner / counsel** | `release/approvals/legal-privacy.md` (agent review, 2026-12-05, on 992afe17): "Decision: APPROVED WITH ITEMS" — the check accepts only an approval. Open item LN21 (batch retention, counsel). LS33 closed agent-side 2026-12-07 (texts changed after 992afe17, so a re-review on the new candidate is needed anyway) |
| publisher-decision | OPEN | OPEN | **needs owner** | no `release/approvals/publisher-decision.md` |

Totals: head 4d591495 — 6 PASS, 0 FAIL, 12 OPEN; candidate 992afe17 — 8 PASS, 1 FAIL (legal-privacy), 9 OPEN.
**Release status: BLOCKED** (as the programme intends until L1–L9 are met).

## Fixed during the check-up

- `release/approvals/ci.md` carried two `Candidate:` lines (the 2026-11-18 record for 59874d58 was kept under "Earlier
  record" with its original `Candidate:` line), so the `ci` gate could never read its record ("needs exactly one
  'Candidate: <full commit>' line (found 2)"). The kept record now says "Earlier candidate line:", as the 93a3870d
  record below it already did. No result changed: the record is for ea0cc7fa, not for 992afe17 or the head, so the gate
  stays OPEN until a green hosted run of the new candidate is written there. Re-run after the fix: "release/approvals/ci.md
  is for ea0cc7fa9480, not candidate 4d591495a51e" — the gate now names the real remaining action. The guards were run
  again over this commit's own changes (the L2/L8 work below): still all clean.

## Left as they are (and why)

- **Hosted build-and-test failing** (run 47908925090 on 4d591495): owned by another agent; not touched here.
- **The candidate packet and the simulation record name 992afe17**: correct for the frozen candidate. Re-freezing on the
  head now would contradict the owner's 2026-12-06 decision (re-freeze is step 7, after L1–L9).
- **GUI walks** (acceptance case, consent and plans, output routes) and the **L8 VoiceOver / Full Keyboard Access walk**:
  need a person at the Mac (or a recorded agent GUI walk) on the re-frozen candidate; doing them on today's head would
  have to be repeated.
- **Owner-only gates** (Distribution build and its persona journeys, archive and upload, TestFlight, real StoreKit,
  legal/privacy approval with LN21, the publisher decision).

## Later on 2026-12-08 (after this check-up)

- **L1 GUI walk done** on the owner's Mac, with screenshots: `docs/evidence/gui-walk-2026-12-08/` (commits 6aa46d0f,
  b57f2311, 93569e99 — window taller than the screen, Outputs under the toolbar, Create matter hanging on the
  notification prompt, wording and cut-off controls, all fixed). The path is now also walked automatically by
  `bash scripts/gui-walk.sh` (044d6a20): 16 of 16 checks passed. This is the persona-path walk on the branch head; the
  release gates `acceptance-case-ui`, `ui-consent-and-plans` and `output-routes` still need their own records on the
  re-frozen candidate.
- **L8 owner wording items decided and done** (2d7fa870): the plans screen says "four ways to pay"; the legal notice says
  "All nine professions". What is left of L8 is a live VoiceOver / keyboard / largest-text check by a person.
- **Public site updated on `main`** (d9b40a81): privacy policy, terms 1.15, support, home, per-profession and
  verification pages as of 7 December 2026 (the live pages still said 18 October, "fully on-device, no data
  collection"). Pages only; no app code changed on `main`.

## Re-running this check-up

```
bash scripts/release-check.sh                       # against HEAD
bash scripts/release-check.sh --candidate 992afe17  # against the frozen candidate
gh run list --branch investigations-next --limit 6  # hosted CI
```
