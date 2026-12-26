# Gap review §1, E01–E04 (P0), and the A_RESULT leftovers (result)

Owner instructions of 12 December 2026: `Kalsmritikosh_Investigations_Made_Easy_Gap_Review_2026-12-12.md` §1, plus the two items `A_RESULT.md` left open. Base: `0d2d37e8` on `investigations-next`. Nothing pushed.

Method: for each finding, a "Pass" test was written first and run against the code as it stood (`GapReviewEReproTests`, 4 tests). All four failed, so every finding reproduced. Each finding was then fixed and its final test file passes. The reproduction file was a scaffold and is not committed. Its results are recorded below.

| # | Finding | Reproduced on 0d2d37e8 | Commit |
|---|---|---|---|
| E01 | Keep case searches inside the case | Yes. A failed case read called `caseChanged(nil)`, which widened the search to the whole library. A query handed over meanwhile went to the library search. "Open in Search" carried neither the case nor the question. | `5f61de6a` |
| E02 | Keep people, dates and draft reports current | Yes. Names and dates were read only when empty (`if named == nil`), once per window. There was no guard against an earlier slow read finishing last. | `986179f8` (with E03) |
| E03 | "Nothing outstanding" vs "couldn't check" | Yes. A failed read of requests, results or references was logged only. The count kept its default zero or its earlier value, with no state. | `986179f8` (with E02) |
| E04 | Show the calculation behind a consequential answer | Yes. The recorded Vantage Quay conclusion ("the real gap … is EUR 600,000") was shown as the answer. | `41b3223d` |
| A-(a) | Privilege-log references | Not a defect: an open design point. The test needs the new `withheldReferences` manifest field. | `d3243688` |
| A-(b) | Empty-body guard on the case-file report route | Yes. The issue details were inserted into whatever the renderer returned. | `2b987636` |

E02 and E03 share one commit. The overview's counts, the report's "not checked" section and the names-and-dates refresh all use the same read state (`CaseReadState`). Separating them would leave a commit that is wrong in between.

## E01: Case searches stay in the case

- **Fix.**
  - **Hand-off.** `SearchHandoff` (case ID, query, mode) is carried by:
    - "Open in Search" in the case's Ask sheet, with the question typed there (`AskView(onDraftChange:)`)
    - the header search box (keyboard route)
    - the menu bar's Ask and Search (menu route)
  - **Holds.** `SearchAreaState` keeps the scope on the case and holds the query, kept and not run, in three situations:
    - `.missing`: the case is not in the ledger
    - `.unreadable`: the read failed
    - `.caseSwitched(intended:)`: the query was asked in another case than the one open now, including a switch while it was on its way

    The Search area then shows `SearchHoldPanel` instead of any results, answers or suggestions. It holds the kept query and three choices:
    - **Retry** reads the case again, or reopens the case the query was asked in.
    - **Choose case…** runs the query in the next case the person opens.
    - **Search whole library** is the only way the search widens.
  - **Stale reads.** `ActiveCaseModel` numbers its reads. An earlier slow read that finishes last is discarded.
  - **Unchanged behaviour.** A plain library search launched with no case open runs as before.
- **Tests.** `GapReviewE01Tests`, 7 tests. Each held route is checked for both Find and Ask:
  - a failed read
  - a missing case
  - a case switch during loading, and a hand-off arriving for another case
  - Choose case
  - a widen followed by a route from the case

  The suite also covers:
  - the slow-read race, with stub fetches
  - failure and missing outcomes, which show no case facts
  - the keyboard, menu and Ask-sheet routes, checked in source

  `NavigationMergeTests.caseQuestionStaysInTheCase` already shows that a case-scoped answer cites only that case's documents. `LovableProgramTests.askInsideTheCase` was updated for the new button.
- **Localisation.** 10 new CaseContext strings (search.hold.\*), translated into the ten languages as machine drafts marked `needs_review`.

## E02/E03: Current facts, and counts that say when they could not be checked

- **Read states.** `CaseReadState` has six states:
  - loading
  - updating (the previous value, with its time)
  - current
  - incomplete
  - unavailable ("Couldn't check")
  - previous with its timestamp ("Couldn't refresh")

  It is used for requests, undecided results, the reference check and money (`CaseGlanceReads`), and for the documents' names and dates.
- **Overview counts.**
  - A count that could not be checked shows "—", never 0.
  - A count kept from an earlier read is shown with its time and the reason.
  - **Retry** sits beside the count.
  - A next step "Couldn't check: …" comes first, so there is no all-clear until every check has succeeded (`CaseGlance.nothingOutstanding`).
  - A references check made against a custody record that could not be read is **incomplete**, not current.
- **Names and dates (People, chronology, report).**
  - They are read again whenever `CaseDerivedKey` changes. The key covers the permitted source versions, the documents they were read into and the privileged versions.
  - This means they are re-read on add, replacement, exclusion, re-reading and privilege change, not once per window.
  - A restricting change hides the earlier list at once. "Mark privileged…" also hides it before the decision is written.
  - An addition keeps the earlier list, marked "Updating…".
  - Every load, glance refresh and names read is numbered (`CaseReadGeneration`). Out-of-date results are dropped.
- **Report.** Every report route (case screen, map and tools) passes `CaseReportReads`. The report then prints a section "Not checked when this report was drawn", in its own language, for any read that was not current. A report that was already issued is unchanged.
- **Tests.** `GapReviewE02E03Tests`, 6 tests:
  - state transitions
  - the overview's behaviour when a read fails at launch, fails after a success, and recovers
  - the report's section before and after recovery
  - a second person and a new date read without reopening, and a restriction hidden immediately
  - an earlier slow read finishing last being dropped
  - Retry after failure
  - source wiring
- **Localisation.** 31 new CaseContext strings (case.read.\*, report.reads.\*), translated into the ten languages as machine drafts marked `needs_review`.

## E04: The calculation behind a shortfall answer

- **Fix.** `BalanceShortfallCheck` is called in `VerifiedAnswerComposer.answered`. Being in the composer, it also covers the second-check readings.
  - **When it runs.** The question asks what is missing or short from an account.
  - **Reading balances.** The app reads each statement's own balance lines by date. Three layouts are read:
    - fixed columns
    - columns whose spacing collapsed to one space, as in the case path's document text, checked by a running balance that agrees
    - comma-separated
  - **Not balances.** A debit-only line is not read as a balance, and neither is a reference code or a date.
  - **Linking a figure.**
    - A figure in the conclusion is tied to an account only by exact arithmetic: another figure of the conclusion (the comparison basis) minus that line's balance.
    - The basis must be written in the case's documents.
    - A labelled account (name and currency stated) wins over an unlabelled ledger. After that, the account whose balances give more of the conclusion's figures wins, so an unrelated account cannot be mixed in by one coincidental figure.
  - **Comparison date.** This is the date the question names, else the account's last balance.
  - **Conflict.** A shortfall stated without its own date that is not the arithmetic at the comparison date is a conflict. In that case:
    - the conclusion is withheld: "(The AI's conclusion is not shown: …)"
    - confidence drops to 0.4
    - every period is shown with its statement line, and each line is cited so it opens in the original
    - money received after the earlier period is kept apart as needing its own verification, with the line "A balance difference alone does not establish a loss, or who is responsible for it."
  - **Undated question.** When an undated question spans periods that differ, the periods are shown beside the answer.
  - **Definitive figure.** A definitive shortfall needs both the account and the currency stated. Without them the conclusion is withheld with the reason.
  - **Scope.** No fixture-specific code. The evaluation key and protocol are unchanged (`evaluation-protocol-frozen` guard clean).
- **Tests.** `GapReviewE04Tests`, 11 tests, offline. The deterministic composer is used; no provider is called. They cover:
  - the recorded Vantage Quay answer over the real fixture files
  - the case path's collapsed spacing
  - a correct dated answer, which is shown with its periods
  - the audit's variations:
    - a varied date
    - October removed
    - the statement twice
    - an unrelated account, by a later date and by one matching figure
    - a reversal
  - account and currency requirements
  - an unseen GBP trust-account case in another layout
  - out-of-scope questions
- **Offline same-replies replay.** The 477 recorded FAIR12-LIVE replies in `build/agent-eval-fair11` were played through `AgentReaderEvalTests/run()` and `AgentReaderHardEvalTests/run()` in one Xcode test run, with no network. Every request was answered from a file: 477 of 477, with 0 MISFILED, 0 LEAK and 0 placeholders. The 26 UNPARSEABLE are the known ```json fences.
  - **Diff against the previous replay** (`run/` of 12 Dec 18:40, timings and citation IDs stripped): **105 of 106 answers are identical.** The one change is hard-vantage q2.
    - Before, it was the confident-wrong "real gap EUR 600,000".
    - Now the conclusion is withheld and the answer shows: "At 31/10/2026 the account was EUR 100,000 below EUR 2,400,000. At 30/09/2026 it was EUR 600,000 below. Money received after 30/09/2026 — 02/10/2026 (+EUR 500,000) — needs separate verification …". Every statement line is listed and cited. This is the review's target wording.
  - **Score.** On the 12 December scoring (103 correct, 2 partial, 1 confident-wrong), the score does not go down. The confident-wrong becomes a shown conflict with the correct calculation. Judged against the key, that is 104 correct and 0 confident-wrong (98.1 %).
    - This rescoring is mine, of the one changed answer. It is not an independent scorer's.
  - A fresh blind live run still needs the owner's key and budget.

## A_RESULT leftovers

- **(a) Privilege-review references.**
  - `CaseOutputSourceReference.withheld` marks a document the output describes without releasing it.
  - The manifest records these under `withheldReferences` (version → locators), "withheld — described, not released".
  - They are never cited, so they are not rechecked as released sources. A log of privileged documents issues.
  - In `PrivilegeReview.sourceReferences`:
    - A withheld or not-yet-classified entry with a linked document is withheld.
    - An entry classified "not withheld" is released, so it is cited and rechecked; if that document is later restricted, the log is refused with the reason.
    - An entry with no linked document is a manual reference.
  - Older references and manifests decode unchanged.
  - **Tests.** `FormStandardsALeftoverTests.privilegeLogDescribedReferences` and `.compatibility`.
- **(b) Case-file report empty-body guard.**
  - `prepareReportDocument` checks the report's own body before the issue details are inserted.
  - An empty body is refused as `emptyBusinessContent` and recorded, with no package and no file.
  - **Tests.** `FormStandardsALeftoverTests.reportEmptyBody`.

## Verification

- **New suites, all passed:**
  - GapReviewE01Tests 7
  - GapReviewE02E03Tests 6
  - GapReviewE04Tests 11
  - FormStandardsALeftoverTests 3
- **Touching suites, all passed:**

  | Run | Tests |
  |---|---|
  | NavigationMergeTests + LovableProgramTests | 45 |
  | Localization (catalogue, concept, screen renders) | 14 + 14 |
  | Case file, overview, next steps, outputs, reports, map, auto-fill, export language (25 suites) | 176 |
  | Persona walk, workspace renders and chrome, GUI-walk layout, layout renders, Smart Map S4/S5, base journey, WorkProfile (15 suites) | 82 |
  | Composer and accuracy (37 suites, including Accuracy D1–G4, AgentEval, AnswerCheck, L4, SecondReview, VerifiedAnswer) | 203 |
  | Case reading and Ask (15 suites) | 132 of 133 |
  | Re-run after the E04 parsing change | 61 |
  | Persona slices, issuance, outputs, reports, procedures, case history (15 suites) | 99 |

  The one failure was `PersonaJobCoverageMeasuredTests.measured`. It writes `PERSONA_JOB_COVERAGE_MEASURED.csv` into the repository, which the sandboxed test host is not permitted to do. This is environmental; it is unrelated and unchanged.
- **Guards.** `bash ci/guards/run-all.sh` is clean, including the localization and frozen-evaluation-protocol guards. The model-name grep stays at 25.
- **Localisation.** `l10n.py sources / merge / check` reports 0 problems.
- **Other.** No schema change. No conformance source changed, so `verifier/kalverify.swift` is unchanged.

## Not done / for the owner

1. **No GUI walk.** These are covered by model, source and render tests only:
   - the hold panel's three buttons
   - Retry beside a count
   - the "Updating…" and "Couldn't refresh" lines
   - the balance-check block in Ask
2. **Answer-body language.** E04's balance-check lines are written in the answer body in English, like the rest of the composer's body text (the conclusion label, "The app's arithmetic …"). Translating answer bodies is a separate decision.
3. **E02 scope.** The derived key covers versions, the documents they were read into and privilege. A re-reading that keeps both the same version and the same document ID is not detected until the next change. Corrections to case people are already re-read on every load, from the snapshot.
4. **E04 scope.** The check reads balance columns written in English ("Balance", "brought forward" …). A statement whose balance heading is only in another language ("Saldo") is not read, so nothing changes for it. It reads closing balances, not interest or fees.
