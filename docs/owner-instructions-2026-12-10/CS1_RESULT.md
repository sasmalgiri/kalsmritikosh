# CS1 · Baseline and structured workflows — result

Owner instructions of 10 December 2026, Deep Engineering §1 and §9 row 1. Branch `investigations-next`, starting from `1db4bcef`.

## What changed

1. **Baseline captured first.** `WCCompatibilityFixtureCaptureTests` ran on the unchanged code and saved every generated job workflow as JSON. That covers the 184 launchable jobs: the 168 matrix jobs plus 16 Content Creator jobs. The file is `data/wc-job-workflows-en-baseline-1db4bcef.json`. In the baseline, 183 jobs were hand-authored JSON, `hr.disclosure-review` was built by the generic capability fallback, and 95 jobs found their documentation row by title. The capture test was removed once the fixture was committed.
2. **Explicit definitions.** `scripts/generate_wc_job_definitions.py` is the catalogue generator. It turns the fixture plus the recorded corrections (`data/wc-job-corrections.json`) into `Kalsmritikosh/WorkCenter/WCJobDefinitionsData.swift`. That file holds one definition per job:
   - the stable job ID and the persona ID;
   - the **documentation ID**;
   - a **stable operation ID** per step (`<job>.<step key>`);
   - **typed input keys**, with the type stated explicitly; an unknown type is an error, never "text";
   - the **destination** as a raw value;
   - **allowed choice IDs** as stored values, kept separate from the display text, plus the English values recorded before CS1 so old answers still count;
   - **gates written by operation ID**, which are the dependencies;
   - **completion evidence**: the numbered document and which step posts it, or the recorded decision;
   - a **translation key with an English default** for every string the person reads: 4,417 keys, string table `WorkCenterJobs`.
3. **Runtime.** `WCJobDefinitions.resolve` is the only path from a definition to a workflow. The old factory is gone: no title-based documentation join, no splitting at semicolons, no field types guessed from words like "date" or "range", no destination or document type picked by keyword, no per-capability fallback. A launchable job with no definition gets no workflow and the error is logged; tests require every job to have one. `JobDocumentationCatalog.doc(forJob:)` now finds documentation by ID. Professional Jobs (three places) and Help use it.
4. **Display text vs stored values.**
   - Choice pickers show the local label but store the choice ID.
   - Checkboxes still store `Yes`/`No` (unchanged since v105) and show local words (`wc.choice.yes` / `wc.choice.no`).
   - The gate evaluator and the step assertions compare stored values only. A value recorded before CS1 (the English option text) maps to its choice ID through `legacyValues` / `equivalentValues`. Display text never opens a gate.
   - Recorded values, the technical report and the stakeholder summary show local text.
   - The stakeholder summary now picks its intro by persona ID, not by label.
   - Document-type names go through `wc.docType.<CODE>`.
5. **Runs pinned to their revision (migration v233).**
   - `work_center_documents` gains five columns:
     - `def_revision`: every existing run, step document and variant is stamped `1`;
     - `operation_id`: on posted step documents;
     - `case_id` and `case_context_revision`: nullable; standalone runs stay possible, and CS2 fills them;
     - `continues_run_id`.
   - New table `work_center_run_steps`. It holds each run's versioned step-number-to-operation mapping, one set per revision the run has been bound to. Origin is `created`, `backfill` (a pre-v233 run, written from its pinned revision the first time it is confirmed) or `upgrade`. Updates are refused. Rows are deleted only by a full erase or by erasing the run's case. It is registered in `append_only_logs`.
   - Both tables carry `case_id` and are registered in `CaseDataInventory`, so erasing a case removes the case's runs.
6. **Repository.**
   - `createRun` pins the current revision and records the mapping in the same transaction as the WF number.
   - `confirmStep` resolves the step on the run's **pinned** revision. Inside the existing barrier it checks that the run hasn't moved to another revision and that its recorded mapping matches. The posted document records its operation and revision. Document numbering and the immutability of confirmed steps keep their existing savepoint.
   - `saveFields` and `confirmStep` accept `expectedRevision`. A caller holding step numbers from another revision is refused, so nothing is saved by step position alone.
   - `binding(runID:)` returns pinned and current definitions plus a `WCStepMapping` plan.
   - `upgradeRun` moves a run to the new revision only when every recorded step has exactly one counterpart by operation ID, no new step sits before confirmed work, confirmed steps record the same fields, and the run isn't finished. Confirmations follow the operation, never the position. Otherwise it changes nothing.
   - `startReplacementRun` records a separate new run on the current revision that names the old one. The old run stays exactly as it was.
   - Variants record their revision and are re-keyed by operation ID when used on a newer revision.
7. **Work Center screen.** A run on an earlier revision opens in its **original order**. A banner explains this and offers "Follow the new steps" only when the mapping is unambiguous. "Start a new run on the new steps" is always offered. Both buttons have help text and VoiceOver hints.

## Jobs whose inferred behaviour was corrected

| Job | Before (baseline 1db4bcef) | After (revision 2) |
|---|---|---|
| `hr.disclosure-review` · Endorsement & disclosure review (FTC) | No authored steps and no documentation row, so the **capability fallback** applied: 3 steps. (1) "Endorsement & disclosure review (FTC)" opened **Ask** with only a "What you did" note. (2) "Your decision" with the generic "Confirm the result before producing". (3) "Produce: … record" posting RPT. | 5 steps from the matrix row (HR/Compliance 12): **Preserve the content as shown** (audit; content and where it appeared, date captured). **Record the sponsorship terms** (sources). **Review what was disclosed, where and when** (review; disclosed text, placement, and an observation choice: Disclosed clearly / Disclosed but hard to notice / Not disclosed / Could not tell). **Refer the policy or legal question (your decision)** (responsible reviewer, question, "Referred to the reviewer" must be Yes). **Produce the disclosure review** (handoff, posts RPT). |

Revision 1 is kept, so runs started on it reopen in their original order. Its step `s1` has no counterpart in revision 2, so such a run is never moved. A new run is offered instead.

No other job was built by inference. The other 183 were authored data with explicit types and destinations, and their revision 1 reproduces the baseline exactly (test `baselineMatches`).

**Observations not corrected** (English behaviour kept; owner decision or CS3):
- The persona labels the baseline showed are derived from the application ID: "Siu", "Forensicaccountant", "Contentcreator", "Compliance". These are display text behind `wc.persona.*` keys, so CS3 can fix the wording without touching structure.
- 8 Investigator jobs find no documentation row, though plausible rows exist. For example, `inv.findings` might match INV-19 "Investigation findings" and `inv.closure` might match INV-20 "Closure & export". The baseline join found none. These are candidates only and the IDs were not invented.
- Some authored fields hold judgements as free text, for example a "Rating" of High/Medium/Low stored as longText. They are authored as they were, not inferred, so they are unchanged.
- The "step opened once" hints in Work Center preferences are still keyed by step number. They only control a one-time guidance prompt.

## Matrix columns added

The tracked copy is `Persona_Job_Change_Matrix_tracked.csv`. The owner's CSV is unchanged. Columns added per §5.1:
- Route or job ID
- Work Center definition ID
- Definition revision
- Persona ID
- Assignment: "general (no assignment pack until CS4)"
- Jurisdiction: "general — not country-specific (CS4)"
- Language key: `wc.<job>.name`
- Documentation ID
- Existing behaviour (baseline 1db4bcef)
- Target behaviour (CS1)
- Definition source
- Required work product (the completion evidence)
- Test
- Validation status

All 168 rows are filled by the generator.

## Verification

See the final section, filled in after the runs.

## Honest limits

- **Interface languages.** No other language exists yet. The 11-variant tests use substitution samples, not translations. The `WorkCenterJobs` string table doesn't exist yet: every key falls back to its English default until CS3 adds it. No `.xcstrings` file was changed.
- **Assignment, country and procedure.** None is resolved yet; every row is "general" (CS4). The case binding columns are present but empty until CS2.
- **Run upgrade testing.** `upgradeRun`'s success path is covered by the planner and re-keying tests with synthetic definitions. In the repository it is reachable only through a real job with two revisions where the mapping is unambiguous, and none exists yet. The repository's refuse path is tested on `hr.disclosure-review`.
- **Pre-v233 runs.** They are assumed to have been started on the baseline definitions (revision 1). A run started months earlier on an even older shape of a job can't be told apart.
- **Validation level.** Everything above is unit-level. There has been no practitioner review and no signed-build walk.

## Verification (2026-12-10, main checkout, Xcode's own build)

**Build fixes:** the build needed `import os` in four files (WorkCenterEngine, WCJobDefinitions, WorkCenterRepository, WorkCenterView).

**Two test fixes:**
- **Inventory:** `work_center_record_edits` is now registered in the case data inventory. It cascades from `work_center_documents`, which carries `case_id` since v233.
- **Documentation count:** the expected number of jobs with a documentation row is 95, as in the baseline fixture. 96 was a miscount, also corrected in the text above.

**Run 1 (13 suites):** 296 of 298 passed; both failures are fixed above. The suites were:
- WCJobDefinitionTests, WCCompatibilityFixtureTests, WCRunBindingTests;
- WorkCenterEngineTests, WorkCenterRepositoryTests, WorkCenterAssertionTests, WorkCenterImmutabilityTests;
- JobDocumentationDriftTests;
- PersonaJobCatalogTests, PersonaJobCatalogProductionTests, PersonaJobsModelTests;
- MigrationMatrixTests, SchemaRepairTests.

**Run 2 (17 suites):** 395 of 396 passed. The suites were:
- WCJobDefinitionTests, WCCompatibilityFixtureTests, WCRunBindingTests;
- JobContractTests, JobDocumentationDriftTests, JobAcceptanceScenarioTests, JobResultWorkflowTests, JobPlanningWorkflowLinkTests;
- PersonaJobCoverageMeasuredTests, PersonaJobMatrixCoverageTests;
- CaseMapRecoveryTests, ConformancePersistenceTests, LovableProgramTests, HelpRegistryTests, SmartMapS9Tests, PersonaWalkCaseTests, CaseWorkflowTests.

**The one failure in run 2:** `PersonaJobCoverageMeasuredTests.measured` rewrites `PERSONA_JOB_COVERAGE_MEASURED.csv` into the repo root. The sandboxed local test host is not allowed to write there. CI's test host is, so CI regenerates the file.

**Guards:** `ci/guards/run-all.sh` reports all architecture guards clean.

**Not run here:** the rest of the Work Center and workflow-run suites. They run on CI.
