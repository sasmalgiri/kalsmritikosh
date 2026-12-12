# CS2 · Durable context and recovery — result

Owner instructions of 10 December 2026: Deep Engineering §2 and §9 row 2; Language and Country §2–§3; Professional Workspace "Persist professional context" and "Engineering details". Branch `investigations-next`, starting from `2510e81c` (CS1).

## What changed

1. **The context lives in the ledger (migration v234).** New table `case_context_revisions`. Each row is one numbered revision of a case's professional context:
   - case ID, revision number, actor, time, origin (`created`, `changed`, `legacyConfirmed`, `team`, `imported`);
   - profession (`persona_id`, the `WorkPersona` raw value), assignment ID;
   - primary country: an ISO 3166-1 code, or `international`, or `unspecified`;
   - jurisdictions as stable IDs: subdivision (`iso3166-2:IN-DL`), forum, regulator, institution or office, each optionally marked as a secondary obligation. A value typed by the person is kept as `text:<words>`;
   - procedure pack ID and version (both empty = "General workflow"), terminology choice;
   - provenance (what suggested it), reason, and the SHA-256 of the reason.

   The current context is the newest revision. A database trigger refuses a revision that does not follow the newest one by exactly one. Updates are refused, with one exception: a person erasure may clear a reason that names the person. Deletes happen only in a full erase or the case's erasure. The table is registered in `append_only_logs` and `CaseDataInventory` (`.caseID`).

   `audit_chain` is rebuilt verbatim to admit `caseContext`, as v232 did, with a tombstone trigger for the new table. `latestVersion` is 234. MigrationMatrixTests, the self-heal sentinel (derived from v234's created table) and WCJobDefinitionTests' version check are updated.

   Stored IDs this build does not know survive a round trip. That covers a profession, assignment, country, jurisdiction kind, extra jurisdiction fields or a pack. They are kept as stored, shown as stored, and carried unchanged into the next revision.

2. **Written at the creation boundary.** `InvestigationCaseRepository.createCase(…, context:)` writes the first revision inside the case's own savepoint, together with the header, the opening `created` event and a `contextSet` line in the case log. If any of those writes fails, nothing is left: no case, no context, no event, no log line (tested both ways with forced trigger failures). Every place the app makes a case passes a context, and a source-scan test enforces it:
   - the New case sheet, including a built-in template or your own template on a new case (both are applied after the case exists, on the same path);
   - Professional Jobs: the intake job via `PersonaJobLaunchContext.caseContext`, and its "New case…" through `ProfessionCaseStart`;
   - onboarding's first case (`createStarterCase`).

   Older callers and tests that pass no context leave the case "not yet confirmed", the same state as a case recorded before v234.

3. **Readers resolve by case ID from the ledger.** `CaseContextService` (`AppState.caseContexts`) resolves a case's context from the ledger. `CaseContextBook` is an observable cache of those results, keyed by case ID, which the synchronous screens read:
   - `WorkProfile.persona(forCase:)` reads the book first. So every case window, the map, Ask, case search, auto-fill and the report words follow the case's own context.
   - Professional Jobs' `openMatter` takes the profession from the ledger context. The remembered matter dictionary and the profession inferred from earlier jobs are only a fallback for legacy matters.
   - The case list loads every listed case's context in one query.
   - A case deep link (`kalsmritikosh://case/<id>`) resolves the context before the case opens.
   - Work Center runs handed off from a case are bound to the case and its context revision (`runBinding`).

   The global profession and the default working country only pre-fill new work (`CaseContextProposal.forNewWork`). The user owns display language and default working country (preferences). The case owns profession, assignment, country, jurisdictions and pack version. For exports, `CaseExportContextHook` is the CS5 hook for language, paper and template version.

4. **Existing cases (migration behaviour).** v234 writes nothing for existing cases: no context and never the device's country. Such a case resolves to a neutral legacy state:
   - **Suggestion with provenance.** A profession is suggested only from records specific to that case, and the source is named. The sources are the remembered per-case profession ("from your earlier choice for this case") or the professions of the professional jobs whose results are recorded in the case ("from the professional jobs already done in this case").
   - **Contradictions.** If these records disagree, nothing is suggested.
   - **Words.** The case's wording follows the suggestion, which keeps the existing behaviour. Without a suggestion the wording is neutral.
   - **Confirmation.** `procedureContext(caseID:needsLocalProcedure:)` asks for a confirmation only when a local procedure is needed. In CS2 every job is the general workflow, so nobody is interrupted; CS4 will set the flag. The person can also confirm from the case's context line ("Confirm…"). The confirmation is recorded once, as revision 1 with origin `legacyConfirmed`; a second one is a conflict.
   - **Pre-upgrade copy.** `PreUpgradeBackup` runs at boot before migrating an existing ledger to a newer schema. It keeps a consistent snapshot of the library as it was, encrypted with the same key, in "Before update" beside the ledger:
     - it is an ordinary ledger backup: a manifest at the old schema version, with size and SHA-256, signed when a key is available;
     - it restores in Settings ▸ Backup like any backup, and is listed with this Mac's backups so an erasure can name it;
     - only the newest copy is kept, and a new or current library makes none;
     - if the copy cannot be made, the update still runs (the migration is atomic) and the person is told.
   - **Backup inventory.** The complete-backup inventory now names "Each case's professional context".

5. **Changing a live case.**
   - **Preview.** `preview(caseID:to:)` lists what the change affects. Today that means the professional jobs that become available or stop being offered, the outputs, and the case's words. It also gives a line for the assignment, country or procedure saying the general workflow stays until a verified pack exists; CS4 adds procedure-specific forms, requirements and dates. It also lists what stays the same: the evidence, documents, scope and access, documents already issued, and Work Center runs already started.
   - **Recording.** `change(caseID:expectedRevision:to:reason:actor:)` needs `.administer` and a reason, and refuses a change to the same context. It records the next revision with a `contextChanged` line in the case log.
   - **Conflicts.** Two changes from the same revision: one commits, and the other gets `CaseContextError.conflict` carrying the context now in force. The sheet re-reads and keeps the person's choices on screen.
   - **What it never does.** A context change never widens access, never touches the case header's revision, its scope or its evidence (tested).

6. **On screen.**
   - **Case header.** Each case shows its context line under its name, for example "Lawyer or litigation support · Litigation · India, IN-DL, High Court of Delhi · General workflow". Next to it are the change number, "Change…" (or "Confirm…" for a legacy case) and "History". "Change…" opens the preview sheet: fields, "What this changes", a reason, then "Record the change".
   - **New case.** The sheet has "How this case is worked": profession, assignment, country. These are pre-filled from preferences and the last assignment used for that profession. If no default country is confirmed, the device region is suggested and labelled as such. A court, state, regulator or institution field appears only when the assignment needs one. For "International or several countries" there is a field for secondary obligations. Every case is told plainly that it runs the general workflow.
   - **Settings ▸ Your work and onboarding.** Both have "Where you mostly work": the default working country. It is suggested from this Mac's region setting, confirmed by the person, editable, and works offline. Nothing is inferred from IP, GPS, language, currency or nationality.
   - **Wording.** No screen uses the word "persona". The UI and Help say "profession".
7. **Recovery paths.**
   - **Backup/restore.** The context is in the ledger, so the restored case keeps it whatever the preferences on the Mac it lands on.
   - **Exchange export.** `CaseExchange.Document.professionalContext` carries the context as stable IDs. Files written before CS2, which have no context, are unchanged byte for byte. On import:
     - a case with no context records the file's context, with origin `imported` and provenance "from the exchange file from …";
     - a case with its own context keeps it, and the receipt says the file's context differs.
   - **Team folders.** A team folder (never a contribution folder) carries a signed "context" entry, published when a case links the folder and on every read. When the folder's context differs from the case's, the reading says so and the team folder tool offers "Use the team's context". Taking it is a recorded revision with origin `team`.
   - **Two windows and deep links** resolve by case ID.
8. **Audit and logs.**
   - Each revision is sealed as `caseContext` (`CaseAuditSources.contextEvents`). Only fixed fields go into the seal, with the reason as its stored SHA-256, so a person erasure that clears the reason's text keeps the seal valid.
   - The case log records `contextSet`, `contextConfirmed` and `contextChanged`.
   - What changed has a new kind, `contextChanged` ("Professional context set or changed …", category amendment).
   - Case erasure deletes the case's revisions and leaves tombstones; full erase empties the table.
9. **Help.** New topic `task-case-professional-context`. `docs/USER_MANUAL.md` and `docs/HELP_COVERAGE_MATRIX.md` were regenerated from the test console.

## Assignment types (stable IDs; English label behind `context.assignment.<id>` in the `CaseContext` table)

The first type listed for each profession is its default. "Asks" means the New case sheet asks for that jurisdiction.

| Profession | Assignment types |
|---|---|
| investigator | `investigator.internal` Internal investigation (default)<br>`investigator.incident` Internal incident with remediation<br>`investigator.policing` Policing investigation (asks: forum) |
| lawyer | `lawyer.litigation` Litigation (asks: forum)<br>`lawyer.documentReview` Document review<br>`lawyer.contractReview` Contract review<br>`lawyer.advisory` Advice |
| compliance (HR / Compliance) | `compliance.complaintInvestigation` Complaint or grievance investigation<br>`compliance.disciplinary` Disciplinary investigation<br>`compliance.policyBreach` Policy breach<br>`compliance.hearing` Hearing<br>`compliance.appeal` Appeal<br>`compliance.complianceReview` Specialist compliance review (asks: regulator)<br>`compliance.endorsementReview` Endorsement and disclosure review (asks: regulator) |
| forensicAccountant | `forensicAccountant.investigativeAccounting` Investigative accounting<br>`forensicAccountant.damagesAnalysis` Damages analysis<br>`forensicAccountant.expertEngagement` Expert engagement (asks: forum) |
| siu | `siu.referralTriage` Referral triage<br>`siu.investigation` SIU investigation<br>`siu.formalExamination` Formal examination (asks: subdivision) |
| journalist | `journalist.investigativeReporting` Investigative reporting<br>`journalist.factChecking` Fact-checking<br>`journalist.dataReporting` Data reporting |
| researcher | `researcher.archival` Archival or historical research<br>`researcher.reproducibility` Reproducibility study<br>`researcher.researchIntegrity` Research integrity proceeding (asks: institution) |
| genealogist | `genealogist.identity` Identity question<br>`genealogist.relationship` Relationship question<br>`genealogist.event` Event question |
| individual | `individual.dispute` My own dispute<br>`individual.refund` Get a refund<br>`individual.application` Track an application<br>`individual.propertyPapers` Organise property papers<br>`individual.emergencyBinder` Prepare an emergency binder |
| contentCreator (module) | `contentCreator.researchPiece` Research for a piece<br>`contentCreator.factCheck` Fact-check a piece |

These are derived from the Professional Workspace Specification's nine environments and the Deep Engineering brief. Practitioners have not reviewed them.

## Decisions where the code and the brief disagreed

- **A case deep link does navigate.** `NavigationMergeTests.deepLinksKeepTheContext` requires that `DeepLink.swift` never navigates, because passage links open over the current screen. A case link exists to open the case, so the handler only resolves the context and sets `AppState.deepLinkCaseID`. RootView then takes the person to Cases, and Cases opens the case. Passage links are unchanged.
- **Legacy wording.** The brief says both "preserve existing behaviour" and "show neutral language" for an older file. Where there is a documented per-case suggestion, the wording follows it. Without one, the wording is neutral; the person's global profession is never used for an existing case. One exception: until the case's context has been read (the moment a window opens, before the case list or window loads it), the old compatibility path answers.
- **Importing an exchange file into a case with no context** records the file's context as revision 1, origin `imported`, with its provenance. This is part of the person's deliberate import, not a silent change. A case with its own context is never changed by an import.
- **Work Center runs on a legacy case** store `case_context_revision = 0`, meaning not yet confirmed. `NULL` still means a standalone run.
- **Person erasure.** Actor names are local names of the people working the case, not subjects, so they stay, as everywhere else in the ledger. A reason that names the erased person is cleared; its seal digest is kept.
- **The pre-upgrade copy** is kept beside the ledger, newest only, because of the disk constraints on the owner's Mac. It is not kept in a user-chosen backup folder.

## Tests (Swift Testing, main checkout, Xcode's own test host)

New suite **CaseContextTests: 20 passed, 0 failed, 0 skipped.** It covers:
- creation with context;
- failed creation in both directions;
- the source scan of every creation path;
- the intake job;
- alternating cases with a changed global default and a deep link;
- restart through a new AppState plus `openCaseLink`;
- clean-profile restore plus exchange export and import (evidence, owner, scope and context kept);
- preview and change;
- What changed and the case log;
- concurrent edits (one conflict, then re-read and record);
- access never widened;
- the legacy case (neutral, no device country, suggestion with provenance, contradiction gives neutral, confirmed once, only when a local procedure needs it);
- unknown IDs round trip;
- the assignment catalogue;
- migration v233 → v234;
- the pre-upgrade copy;
- seal and tamper;
- erasure (case, person, full);
- Work Center run binding;
- team folder exchange.

Existing suites run after the change, all passed, 0 skipped:

| Suite | Passed | Suite | Passed |
|---|---|---|---|
| MigrationMatrixTests | 34 | SchemaRepairTests | 7 |
| AuditChainTests | 8 | ALCOAGroup1Tests | 13 |
| ALCOAGroup2Tests | 9 | ALCOAGroup3Tests | 17 |
| CaseActionSealTests | 2 | CaseMapAuditTrailTests | 4 |
| CaseWorkflowTests | 13 | CaseChangeFeedTests | 4 |
| CaseMapRecoveryTests | 9 | CaseHistoryTests | 7 |
| WorkProfileTests | 7 | PersonaWalkCaseTests | 11 |
| PersonaWalkEverydayTests | 14 | WCRunBindingTests | 4 |
| WCJobDefinitionTests | 175 | SmartMapS9Tests | 13 |
| LovableProgramTests | 31 | HelpRegistryTests | 13 |
| ConformancePersistenceTests | 2 | BackupManifestTests | 5 |
| BackupIntegrityTests | 4 | BackupRestoreSafetyTests | 4 |
| BackupServiceTests | 2 | CompleteBackupTests | 6 |
| NewerSchemaRefusalTests | 4 | CaseTeamFolderTests | 6 |
| SEC07ErasureReachTests | 5 | CaseErasureTests | 33 |
| SmartMapContractsTests | 11 | SmartMapS16Tests | 11 |
| DeepDiveBatch3Tests | 13 | SmartMapS12Tests | 19 |
| SmartMapS15Tests | 11 | AutoFillTests | 5 |
| CaseMapStoryRenderTests | 5 | CaseMapStoryModelTests | 2 |
| CaseMapStoryRenderP8Tests | 2 | PersonaJobsModelTests | 5 |
| EaseFixesBTests | 10 | UnifiedPathWiringTests | 10 |
| NavigationMergeTests | 13 | SmartMapS11Tests | 18 |
| SmartMapS14bTests | 8 | SmartMapS14cTests | 9 |
| DeepDiveBatch5Tests | 14 | SmartMapS3LedgerTests | 11 |
| SmartMapS6ChangeTests | 8 | CaseChangeNewKindsTests | 1 |
| CaseMapRepositoryTests | 6 | SmartMapS5ReasonTests | 9 |
| IntakeContractTests | 9 | AcceptanceCaseTests | 1 |
| JobResultWorkflowTests | 4 | PersonaJobCatalogProductionTests | 4 |

Three failures appeared along the way and were fixed before these counts. Each passed on a rerun:
- **HelpRegistryTests.generatedDocsMatch:** the docs were regenerated.
- **SmartMapS16Tests.noPublicFileNamesInLogs:** the pre-upgrade copy's error logs became private.
- **NavigationMergeTests.deepLinksKeepTheContext:** case-link navigation moved to RootView.

`bash ci/guards/run-all.sh` ends with "All architecture guards clean". The model-name grep over Experts/Brain/Knowledge/Retrieval/Ingestion still finds the 25 earlier hits; none were added.

## Honest limits

- **No procedure packs yet.** Every case runs the general workflow. The assignment, country and jurisdiction are recorded and shown but change no steps, forms or dates; that is CS4. The preview says so instead of inventing differences. `needsLocalProcedure` is always false today, so a legacy case is never prompted except by its own "Confirm…".
- **The jurisdiction field is simple free text.** An ISO 3166-2 code becomes a code ID; anything else is kept as `text:<words>`. Packs will supply real IDs.
- **No translations yet.** Labels sit behind `context.*` keys in a `CaseContext` table that doesn't exist yet, so English defaults show (CS3). Profession titles still come from `WorkPersona.title`.
- **The Work Center screen** binds runs handed off from a case (Professional Jobs ▸ Run workflow). A run started directly in the Work Center stays standalone; there is no picker to choose a case there yet.
- **Not walked in the app.** The UI was not run or rendered in this change set: no GUI walk, no signed build. The New case sheet, the context line, the change sheet, the Settings country picker and the team folder button are built and type-checked, but not observed on screen.
- **Team folders.** Taking a team's context is offered after a read that finds it different. The case does not follow other members' later changes on its own; each one is a decision.
- **Pre-upgrade copy.** Its first real use will be the owner's ledger going from v233 to v234. It needs room for one more copy of the ledger; with too little room it is skipped and the person is told.
- **Validation level.** Unit and integration tests in the test host. No practitioner review.

## Commits

See `git log` (commits starting "CS2").
