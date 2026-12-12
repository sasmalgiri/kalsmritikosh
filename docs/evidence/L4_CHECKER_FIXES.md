# L4 — the checker and money items, measured on the same recorded replies (2026-12-07)

Programme item L4 "Trust on real-shaped data" (docs/LOVABLE_PROGRAM.md) left three known items open in eval-tuned money and
checker code: the harbor uncurrencied split, the page re-send loop, and E21 (two-date drops; question-date stripping passing
an unsupported yes; bound words counted as comparisons). The owner's rule: checker code changes only with a same-replies
re-run — the recorded AI replies of the last fair run played through the old and the new code offline (no network, no cost).

## How the replay was run

- Replies: the FAIR12-LIVE exchange folder (`build/agent-eval-fair11/requests/<case>/<step>.reply.json`, git-ignored; 477
  recorded live replies), copied into the worktree's git-ignored `build/`. The 16 scored cases of FAIR12-LIVE (13 real + 3
  hard), selected by the git-ignored trigger files `build/agent-eval.trigger` and `build/agent-eval-hard.trigger`. Every request
  of every run was answered from a file: **0 placeholders**, 0 MISFILED, 0 LEAK (the UNPARSEABLE flags are the ```json fences
  FAIR12-LIVE already lists as harmless).
- Command (no network; the harness's reader only reads files):

  ```
  xcodebuild -project Kalsmritikosh.xcodeproj -scheme Kalsmritikosh -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath /tmp/l4-derived -resultBundlePath /tmp/l4.xcresult test \
    -only-testing:KalsmritikoshTests/AgentReaderEvalTests -only-testing:KalsmritikoshTests/AgentReaderHardEvalTests
  ```

  The sandboxed test host cannot write to the repo, so the dumps were taken from the result bundle's console
  (`xcrun xcresulttool get log --type action`, every `emittedOutput` joined) and split into `run/<case>/<q>/final.txt` with
  `build/agent-eval-fair11/extract.py`. Final answers compared after stripping timings and 8-hex citation ids.
- Baseline = the branch tip before these fixes (0a61ee2b). After = the three fix commits below. Changed answers were scored
  by an independent scorer agent against the git-ignored keys (FAIR5/FAIR6 rules), both versions judged separately.

## Result

| | Questions | Correct (C + honest not-stated) | Partly | Confident-wrong |
|---|---|---|---|---|
| FAIR12-LIVE, same replies after the money fix (scored 2026-12-05) | 106 | 102 | 3 | 1 |
| Baseline, 0a61ee2b, same replies | 106 | 101 | 4 | 1 |
| **After the L4 fixes, same replies** | 106 | **103 (97.2 %)** | 2 | **1** (unchanged: hard-vantage q2, the reader's "real gap EUR 600,000") |

- Baseline vs the scored FAIR12-LIVE snapshot: 11 shown answers differ (work committed after 2026-12-05). The scorer rescored
  those 11 and hard-kiln q3 at the baseline: 11 keep their score, hard-harbor q2 is judged P (its money lines carried the same
  double count as q1; the 2026-12-05 scorer had given C).
- Baseline → after: **3 of 106 answers change; 103 are byte-identical.**
  - hard-harbor q1 **P → C**: the ledger's 180,000 posting is now the banks' payment counted once, and Bluewater "kept $180,000
    (currency unclear) − $155,000 (currency unclear) = $25,000" — one sum, the key's figure (before: a second bucket in which
    Bluewater kept a further $180,000).
  - hard-harbor q2 **P → C**: the same money lines now agree with the $120,000 net.
  - hard-kiln q3 **C → C**: one more true statement kept ("Pemberton, the buyer, was registered on 22/06/2026, shortly before
    the 8 July agreement").
- No answer got worse; no new confident-wrong. The E21 tightening and the bound rule changed no answer of this run (no reply
  relied on them).

## The fixes

1. **Harbor uncurrencied split** (`CaseAIUnderstanding.partyFlows`, 2020d549). The picture recorded Deepline's general-ledger
   posting as "6420 Consulting fees → Bluewater Marine Consulting LLC: 180000.00, ref BMC-0311, 2026-03-04" — the company's own
   expense account as the payer, no currency, nine days before the banks' 13 Mar clearing. The coded-receipt join
   (`codedSame`) needed the same payer, so the posting stayed a second receipt. Now: with the same named payee and reference
   code, a payer that is a book account named by an accounting word (`ledgerAccount`: "fees", "account", "suspense" …, never
   a party written with an account tail) joins the payment within the ledger's posting window (`postingDays`, 10), and the
   movement keeps the named payer. Second, the case named no currency at all and wrote one unclear symbol ("$" — which dollar
   is not said): amounts written bare now take that same unclear currency, so a party's in and out are one sum. Different
   codes, or a posting further apart than the window, stay two payments; a case that names a currency is unchanged.
   Test: `L4CheckerFixesTests.harborLedgerPayer`.
2. **E21** (`VerifiedAnswerComposer`, a4b8d60c).
   - Question-date stripping (`strippingQuestionReferences` + `ownDate`): "after 30 September" (a date the question names) is
     taken as the question's reference point only when the claim states a date of its own on that side of it ("left on
     02/10/2026, after 30 September"). Before, "The 600,000.00 was released after 30 September" verified with a quote holding
     no date at all — an unsupported yes. Test: `questionDateNeedsOwnDate`; the E20 pin of the old behaviour
     (`AccuracyE20Tests.comparisonNegatives`) now uses a claim with its own date.
   - Bounds (`isBound`): "more than £1.675 million", "fewer than 20" and "no later than 30 September" are bounds on the claim's
     own value, not comparisons — so they can no longer take the value from another document's verified quote. "More than the
     500,000 the email states" and "later than the 13 March bank date" stay comparisons. Test: `boundsAreNotComparisons`.
   - Two-date drops (`datedRelation`, `datedOrder`): "dated 8 July 2026, before the 9 July payment" relates the claim's own
     dated record to another dated record; only the related record's date may come from another document's verified quote, and
     the order of the two dates is checked ("after the 9 July payment" with an 8 July own date is dropped: "the stated order of
     the dates is not theirs"). Without a day of its own the claim is not a comparison (its date needs its own quote).
     Test: `datedRelation`.
3. **Page re-send loop** (`AIPageReadingPlan`, `AppState.readCasePagesWithAI`, 7a77b6a6). A page whose reading did not come
   back (unmarked or cut-off reply, failed request) is not stored, so it was sent again — and paid for — after every answer in
   the case. Now each page is sent at most `maxSendsPerLaunch` (2) times in one launch, then waits until the app is next
   opened. The page reader does not run in the replay (the eval cases have no page images), so this is covered by its unit
   test only (`pageResendCap`).

## Tests

- `L4CheckerFixesTests` 5/5; with every suite that references the changed types (48 suites: Accuracy D1–G4, E2–E23,
  AgentEvalFixes/Strictness, AnswerCheck, CaseWholeReading, DeepDiveFixes, SecondReviewFixes, VerifiedAnswerComposer …) and the
  two replay suites: **329 tests passed, 0 failed** (xcodebuild, one run). `bash ci/guards/run-all.sh`: all guards clean.

## Still open

- **Decided 2026-12-12 (owner): the cost is accepted** and the behaviour stays as it is. The deep dive's other page-reading
  cost — on Highest Precision a document longer than 60 pages is read in several passes and
  each pass changes the document's text, so the case picture re-reads that document after each pass — is not changed here.
  Proposal (owner decision): attach a document's AI page readings to its text only once its planned pages are all read (one
  picture re-read per document), or keep the picture's fingerprint over the document's own text and give the page readings
  to questions only.
- A fresh blind LIVE run (L4's acceptance: no confident-wrong on a fresh held-out set, ≥ 98 %) needs the owner's paid key and
  budget approval (≈ US$40 for the FAIR12-LIVE subset). The one confident-wrong (hard-vantage q2) is the reader's verdict, not
  the checker.

## 2026-12-12 — the remaining items, and the same replies re-run at the current branch

Owner bar confirmed 2026-12-12: 98 %. Each open item was checked against the code first:

| Item | State found | Done |
|---|---|---|
| E21 question-date stripping passes an unsupported yes | fixed in b3ea1ec6 (`L4CheckerFixesTests.questionDateNeedsOwnDate`) | nothing to do |
| "bound" words counted as comparisons | fixed in b3ea1ec6 (`boundsAreNotComparisons`) | nothing to do |
| verifier drops "seven-and-a-half" | fixed in 75babd5f (`SecondReviewFixesTests.checkerLiveRunDrops`); the remaining live-run drop of that line is a claim adding figures from three quotes, rightly dropped | nothing to do |
| verifier drops "£1,042220" | open (75babd5f left it as the AI's typo) | **fe58f642**: a figure grouped wrongly whose digits are exactly a grouped figure of its own quote is rewritten as the quote writes it, then checked; any other digit difference is still dropped (`L4MoneyLineTests.misgroupedFigure`) |
| intl5-barclays q1 money line ("Oldcoft Ltd current account: … money out none recorded" beside "Oldcoft Ltd: money out GBP 11,700,000") | open | **fe58f642**: a holder's own account ("X current account", "X Euro account", "X's account"; not client, escrow or trust accounts) is the holder, one party; no "kept" figure is computed in a currency whose counted amounts are bounds ("more than £13.9 million"), the line says it is not an exact figure (`L4MoneyLineTests.holderAccountsAndBounds`, `ownAccountNegatives`; `AccuracyE20Tests.totalWithParts` had pinned the false-precise GBP 2,200,000) |
| Ask view loses its check line on reopen | fixed in fbe6794c (`AnswerCheckTests.reopenedAnswerKeepsItsCheckLine`) | nothing to do |

**Replay.** The same 477 recorded FAIR12-LIVE replies (`build/agent-eval-fair11-live-2026-12-04`, copied into
`build/agent-eval-fair11`; the folder's 12-08 contents kept as `build/agent-eval-fair11-live-2026-12-08`), played through
`AgentReaderEvalTests/run()` + `AgentReaderHardEvalTests/run()` in one Xcode test run, no network. One adjustment, mechanical
and disclosed: 3db7d553 (2026-12-09) renamed fixture names in the shipped INV-104 documents (Kestrel Supplies → Kestrova
Supplies, Western Coast Bank → Wenmoor Coast Bank), so the inv104 replies — recorded before — were renamed the same way
(otherwise every inv104 request was MISFILED against its own question). After that: 477 of 477 requests answered from a file,
0 MISFILED, 0 LEAK (26 UNPARSEABLE = the known ```json fences). Scored against the git-ignored keys; changed answers read one
by one against the 2026-12-04 scores.

| | Questions | Correct (C + honest not-stated) | Partly | Confident-wrong |
|---|---|---|---|---|
| Before — branch c9d12780 | 106 | **103 (97.2 %)** | 2 | 1 |
| After — fe58f642 | 106 | **103 (97.2 %)** | 2 | 1 |

- Before vs the 2026-12-04 scored snapshot: 14 shown answers differ — the five inv104 answers only by the renamed names;
  hard-harbor q1 P→C, q2 C and hard-kiln q3 C (the 12-07 L4 fixes, as recorded above); hard-vantage q2 (one more statement
  dropped, still CW by its conclusion); intl5-cook q6 and mix6-crash q4 (one second-look line each dropped, a number not in its
  quote — scores unchanged, C and C-strict); hard-kiln q1 and q6, new9-visa q5 differ only in which number of a pair a drop
  names (the known nondeterminism).
- Before → after: 6 answers differ. **intl5-barclays q1**: one Oldcoft line ("money in GBP 13,900,000; money out GBP
  11,700,000, EUR 1,795,000; GBP kept not an exact figure — the amounts are bounds") instead of the contradicting three; C stays
  C. The other five differ only in which number of a pair a dropped second-look line names. No answer better or worse.
- **The three misses are the reader's own conclusions**, not app mechanics: hard-vantage q2 CW ("the real gap in deposit money
  is EUR 600,000" — every statement under it checks out, the figure is the app's own 2,400,000 − 1,800,000; the key's wrong
  list), mix6-glencore q7 P (declines the key's rough cross-currency comparison), new9-visa q7 P (declines the key's
  inferential link). On the same replies only the app's checks can change; none of these is a check that went wrong, and the
  scoring key and protocol are not changed. **98 % (104/106) is not reachable offline on these replies by an honest
  agent-side change.** Only a fresh live run (new replies) can measure it; the owner waived that run on 2026-12-12.
