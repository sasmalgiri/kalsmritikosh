# CS4 · Pilot workflows — result

Owner instructions of 10 December 2026: Language and Country §2–§4, §5.3 and the Acceptance example; Deep Engineering §4 and §9 row 4; Professional Workspace "Investigator", "Lawyer", "Worked interaction" and "Engineering details". Branch `investigations-next`, starting from `fe254174` (CS3b).

## What changed

1. **Procedure packs exist.** A pack is versioned data bundled with the app (`Investigate/CaseFile/ProcedurePack.swift`, `ProcedurePacksBundled.swift`). Nothing is downloaded and nothing is looked up. Two packs ship, both marked **"Pilot — not yet reviewed by a practitioner"**:
   - **Pilot A — India, court-linked matter** (`in.court-linked-matter`, edition `2026.12-pilot.1`), for lawyer · litigation.
   - **Pilot B — England and Wales, investigation with enquiries and actions** (`gb-ew.investigation`, edition `2026.12-pilot.1`), for investigator · policing and investigator · internal.
2. **The loader decides, and says why** (`ProcedureLoader`).
   - The country must be stated.
   - A state or nation is asked only when the pack needs it. For the United Kingdom the New case sheet asks England, Wales, Scotland or Northern Ireland, because only England and Wales are covered.
   - Every other combination is the **general workflow**. The case says so: "General workflow — no country-specific procedure for France / Litigation." No neighbour's rules are borrowed; Ireland, Scotland, Northern Ireland, Nepal and Pakistan are tested.
   - A pack past its review date, not yet in force, or no longer in this build gives the general workflow. The reason is shown **before** the affected action, and the action is recorded only as general work, and only after the person ticks that they have read it.
   - A case with obligations in other places (secondary jurisdictions) shows "Decision needed". A person records how to proceed (follow the primary pack and handle the rest by hand, or use the general workflow), with a reason. Until then the general workflow applies. A new context revision needs a new decision.
3. **A case follows the edition it pinned.** The context's `pack_id` / `pack_version` (CS2) is the pin.
   - New work pins the edition that applies (the New case sheet and `forNewWork`).
   - "Change…" shows the pin in its fields and previews it.
   - An older edition stays in the library, so a case keeps the edition it pinned.
   - A context recorded without a pin (every CS2 case) stays on the general workflow, with the line "… exists for this combination, but this case was recorded without it". It is adopted only by a previewed, recorded change. `change()` never pins anything by itself (see Decisions).
4. **One statement everywhere** (`CaseProcedureStatement`, `JurisdictionNotice.caseProcedure`). The same line, from the same function, appears in:
   - the case's procedure line (under the context line);
   - the live gate (Handoff & Review shows the matter's line);
   - the SOP handbook (new section "Country procedures": each pack's statement, its rules by class, sources, effective and review dates);
   - the case report ("Procedure: …" under the case reference; PDF, Word and Markdown);
   - the conformance certificate (`ConformanceAssessment.certificate(procedure:)`, "**Procedure:** …").

   For the general workflow the general wording is kept (`hardcopy(for:)` ends with the old studio sentence). Studios that are not tied to a case keep `JurisdictionNotice.studio(instrument:)`. Documents print the English line until CS5 freezes an export language.
5. **Pilot A on screen and in the ledger** ("Procedure…" panel → Matter references; Hearings, orders and dates).
   - **CNR.** Optional, kept exactly as typed. It is checked for its usual shape (4 letters + 12 digits, spaces and dashes ignored) as a **format hint only**: a CNR of another shape is kept and flagged, never refused, never looked up.
   - **Other references.** Court case number, diary number, party names as given.
   - **Hearings and orders.** Each has its **supplied** date: as written ("03.12.2026") and where it is said.
   - **Calculated reminder.** N days after the order's supplied date, with its rule (`in.cl.reminder`, edition-stamped) and its basis shown in the interface language. It is never a deadline. A correction is a new row naming the old one, with a basis and a **required reason**; the old row stays.
   - **Confirmed deadline.** Only a person can confirm one, naming its authority (the order or the law). "The app…" as the actor is refused.
   - **Three kinds of date.** Supplied, calculated and confirmed are kept apart in the ledger by CHECKs and triggers.
   - **Hindi.** Choosing Hindi changes the labels only. "CNR (optional)" becomes "CNR (वैकल्पिक)"; the stored ids, values, dates and authority are identical (tested in English and Hindi).
6. **Pilot B on screen and over the existing records** ("Procedure…" panel → Investigation plan; Decision log).
   - **Enquiry.** An enquiry (line of enquiry; "investigative lead" for internal work) is a **parent action** of the one task engine with its action contract. The responsible person is the contract's `responsible`. Its question, why it matters and a competing account are an `enquiry` procedure record. The enquiry's id is the action's id, so the map and the register show the same id.
   - **Actions.** Several actions per enquiry, as child actions. Each is raised, then allocated (`assignActionDeliberately`), then returned with a result (`recordActionResult`), then reviewed: accepted (the action is completed) or sent back for revision.
   - **Partial return.** It names the evidence request linked to the action (`case_work_links`, request serves task), and the register lists the request's expected items still missing ("February 2026").
   - **Disposition.** Returning or accepting an action **never closes the enquiry**. Only its responsible person records a disposition (supports / challenges / unresolved, rationale, material reviewed, remaining uncertainty). Someone else may record that person's decision made elsewhere only with its source; decided-by and recorded-by stay apart. Required actions still open must be finished or given an exception. The disposition closes the parent action in the same write.
   - **Reopening.** "Reopen enquiry" keeps the earlier disposition.
   - **Decision log.** It lists dispositions, reopenings, overlap decisions and other decisions, with who decided, who recorded and the source.
7. **Switching a live case** (`CaseContextService.preview` → `procedureLines`). Before anything is recorded, the preview lists:
   - the procedure before and after;
   - fields that appear or disappear (what was recorded in them stays);
   - requirements that start or stop applying, with their class;
   - date rules that start or stop applying (recorded dates stay);
   - procedure outputs offered or no longer offered;
   - what stays unchanged: evidence, scope, access and documents already issued.

   The change is then a numbered, reasoned revision with the new pin. Earlier records keep the pack they were made under.
8. **Persisted (migration v235)**, because hearings, orders, enquiry questions, dispositions and the three date kinds had no home. The task engine's deadline candidates also allow a rule to confirm a deadline, which the owner rules out.
   - **`case_procedure_records`.** Matter reference, hearing, order, enquiry, enquiry disposition, reopening, decision, overlap decision, withdrawal with a reason. Each row has the pack id + edition and the context revision; the decision-maker and decision source are kept apart from the actor.
   - **`case_procedure_dates`.** Supplied (needs where it is said) / calculated (needs a rule or a correction, and a basis) / confirmed (needs a person). A correction needs its reason.
   - **Rules.** Both tables are append-only: no edit, and deletion only in a full erase or the case's erasure. They are registered in `append_only_logs` and `CaseDataInventory` (`.caseID`). A person erasure clears words naming the person.
   - **Writes.** Every write goes through CaseFileRepository's one savepoint, with the access check, a case-log line and a before/after copy.
   - **Sealing.** Each row is sealed in the audit chain under the existing **`caseAction`** source (`CaseAuditSources.procedureEvents`). The seal covers fixed fields plus stored digests of the words, so it still verifies after a person erasure. Tombstone triggers cover a case erasure. No new chain source, so `audit_chain` is not rebuilt.
   - `latestVersion` 235; MigrationMatrixTests and the self-heal sentinel follow it.
9. **Access.** Every new service entry point calls `CaseAccessPolicy` (SmartMapS9Tests.everyEntryPointIsGuarded passes).
   - Disposition and deadline confirmation need **review**.
   - An overlap decision needs **administer**.
   - Everything else needs **work**.
   - `enquiryDisposed`, `deadlineConfirmed` and `overlapDecided` are classified in `CaseAccessPolicy`.
10. **Coverage list.** `docs/localization/COUNTRY_WORKFLOW_COVERAGE.md` is generated by `ProcedureCoverage` and kept in step by `ProcedurePackTests.coverageDocMatches`. It lists country × jurisdiction × profession × assignment with status general / pilot / validated, and is separate from the interface-language list.
11. **Help.** New topic `task-case-procedure`; `docs/USER_MANUAL.md` and `docs/HELP_COVERAGE_MATRIX.md` were regenerated from the test console.
12. **Translations.** 271 new strings in the `CaseContext` table are translated into the ten languages as machine drafts (`needs_review`). Official terms are kept as given: CNR, eCourts, Cause list, Diary number, CPIA, SIO. `l10n.py` now collects `PackText` literals. `merge` and `check`: 0 problems.

## Pack format (per pack, then per assignment)

| Part | Field |
|---|---|
| Identity | `packID`, `version` (edition), `name` (translation key), `status` (pilot / validated) |
| Scope | `countries` (ISO 3166-1), `subdivisions` covered (ISO 3166-2; empty = whole country), `requires` (the jurisdiction kind asked) + `offered`, `assignments` (→ professions) |
| Period | `effectiveFrom`, `effectiveUntil`, `reviewDue`; past review → general workflow |
| Governance | `maintainer`, `sources` (title as published, public URL, note), `deviations` from the general workflow |
| Rules | `id`, `scope` (assignments), `sourceIDs`, `version`, `ruleClass` (official requirement / office convention / optional convenience), `authority`, `text`, `effect`, `exceptionPolicy` |
| Per assignment | `primaryScreen` + label; `terms` (explanation key + official term literal + accepted aliases); `fields` (typed: text / identifier / date / partyName / person; required; repeatable; official term; validation with `formatHintOnly`); `conventions` (dates, numbers, time zone); `transitions` (record, from, to, roles); `decisionMakers`; `handoffs`; `requiredDocuments`; `outputs` (template id + version); `dateRules` (supplied / calculated / confirmed, basis, rule); `testCases` (id, title, suite) |

## The two pilots

**Pilot A — India, court-linked matter** (lawyer · litigation; whole of India; no subdivision asked; the court is the existing optional forum field)
- **Sources:**
  - eCourts Services, Government of India — <https://services.ecourts.gov.in/> (where a CNR and orders are published; the app does not connect to it);
  - e-Committee, Supreme Court of India — <https://ecommitteesci.gov.in/>;
  - India Code — <https://www.indiacode.nic.in/> (check any statute a deadline rests on).
- **Rules:**
  - official requirement: a deadline is confirmed only by a person naming its authority;
  - office convention: keep the CNR when there is one, or use the other references;
  - office convention: dates from orders are recorded as supplied, as written;
  - optional convenience: a calculated reminder is not a deadline.
- **Limits:**
  - The app calculates no limitation period and counts no court holiday, vacation or service. The reminder says so, and the person corrects it with a reason.
  - The CNR shape check is a hint from the publicly seen 16-character pattern, not an official rule.
  - No form is named; "the order as issued by the court (a certified copy where the matter needs one)" is generic.

**Pilot B — England and Wales, investigation** (investigator · policing and investigator · internal; GB-ENG and GB-WLS; GB-SCT and GB-NIR stay general)
- **Sources:**
  - College of Policing, "Conducting effective investigations" — <https://www.college.police.uk/guidance/conducting-effective-investigations/understanding-process-your-role-and-obligations>;
  - Criminal Procedure and Investigations Act 1996 and its Code of Practice — <https://www.legislation.gov.uk/ukpga/1996/25/contents>;
  - Acas — <https://www.acas.org.uk/> (internal investigations).
- **Rules:**
  - official requirement (policing): pursue all reasonable lines of enquiry;
  - official requirement (policing) / employer's procedure (internal): record and keep material, including what was asked for and not received;
  - office conventions: the action cycle; disposition by the responsible person; the decision log;
  - optional convenience: action dates are targets.
- **Vocabulary:** "Line of enquiry" (policing) or "Investigative lead" (internal); Action, Result, Decision log ("Policy file" accepted as an alias).
- **Limits:**
  - Major-incident-room action practice (MIRSAP) is not public in full, so the cycle is described generically.
  - CPIA paragraph numbers are not cited.
  - The internal route uses Acas only as general guidance.
  - The incident-with-remediation route is not covered.

## Coverage (from `docs/localization/COUNTRY_WORKFLOW_COVERAGE.md`)

| Country | Jurisdiction | Profession · assignment | Status |
|---|---|---|---|
| IN | whole country | lawyer · litigation | pilot |
| GB | GB-ENG, GB-WLS | investigator · policing, investigator · internal | pilot |
| GB | GB-SCT, GB-NIR | investigator · policing, investigator · internal | general |
| every other country (261 ISO entries), "International", every other assignment | — | all 36 assignments | general |

Nothing is validated.

## Decisions where the code and the brief disagreed

- **The enquiry is not a new record type.** The Professional Workspace brief says to check existing records first. Parent and child actions, results with a partial outcome, reviews, closure exceptions and evidence-request work links already carry the structure. CS4 adds only what was missing: the enquiry's question record, the disposition, the reopening and the decision log. The disposition closes the parent action in the same write, so the map's open state and the register agree.
- **Dates in their own table, not the task engine's deadlines.** The task engine lets a deterministic rule confirm a deadline. The owner wants only a person to confirm, and hearings and orders had no home.
- **Sealed under `caseAction`, not a new chain source.** This reuses an existing source as asked, and avoids rebuilding `audit_chain`.
- **A case follows only the edition it pinned.** Without this, a CS2 case recorded as "General workflow" would silently have become a pilot case. An unpinned context therefore stays general and names the pack it could adopt. `change()` and `confirmLegacy()` record the pin exactly as proposed. The fields pin it visibly, and the preview shows what it changes. CS2's preview test caught the silent version.
- **"Validated assignments."** None exists, so the blanket wording is replaced for **cases** under a pilot (pack, edition, status, scope, deviations). It stays as the general wording for the general workflow and for the studios, which are not tied to a case.
- **The certificate.** The procedure line is printed on the certificate beside the sealed per-rule evaluations; the seal signs only the evaluations. Changing the sealed assessment format would have broken stored certificates.
- **"Live gate"** is taken to be Handoff & Review (the approval and conformance gate of a matter). The procedure panel also acts as the gate before each pilot action.
- **The UK asks a nation** even for the internal assignment, which CS2 does not ask anything for. This follows the rule "ask only when the pack needs it": England-and-Wales law does not apply in Scotland or Northern Ireland.

## Tests (Swift Testing, main checkout, Xcode's own test host)

**New suites: all passed.**
- **ProcedurePackTests, 10.** Format; loader; France + lawyer general; outdated, pinned and missing editions; cross-border; CNR hint; one statement across case line, gate, handbook, report and certificate; 11-language resolution; new-work pins; coverage document.
- **ProcedurePilotTests, 12.**
  - the Acceptance example;
  - three kinds of date and a reasoned correction;
  - enquiry stays open; disposition by the responsible person or with a source; reopening; decision log;
  - partial return linked to its request;
  - map and register agree after a restart;
  - a switch previewed before it is committed;
  - an issued report verifies against its receipt after language, country and pack changes;
  - unimplemented jurisdiction disclosed before the action;
  - expired pack disclosed before the action;
  - cross-border decision;
  - v234 → v235;
  - seal and tamper.

**Required and touched suites, final runs: all passed.**

| Suite | Passed | Suite | Passed |
|---|---:|---|---:|
| MigrationMatrixTests | 34 | SchemaRepairTests | 7 |
| CaseContextTests | 20 | WCJobDefinitionTests | 175 |
| WCRunBindingTests | 4 | LocaleIndependentResolutionTests | 3 |
| LocalizationCatalogueTests | 4 | LocalizationConceptTests | 5 |
| CaseWorkflowTests | 13 | CaseChangeFeedTests | 4 |
| CaseMapAuditTrailTests | 4 | SmartMapS9Tests | 13 |
| LovableProgramTests | 31 | HelpRegistryTests | 13 |
| PersonaWalkCaseTests | 11 | JurisdictionNoticeTests | 3 |
| ComplianceBoardTests | 5 | CaseOutputServiceTests | 4 |
| CaseErasureTests | 33 | SEC07ErasureReachTests | 5 |
| AuditChainTests | 8 | ALCOAGroup1Tests | 13 |
| ALCOAGroup2Tests | 9 | ALCOAGroup3Tests | 17 |
| SmartMapContractsTests | 11 | CaseFileTests | 16 |
| ConformanceLevel1Tests | 15 | ConformanceLevel2Tests | 8 |
| ConformancePersistenceTests | 2 | IntakeContractTests | 9 |
| SmartMapS8ActionTests | 7 | CaseActionSealTests | 2 |
| CaseHistoryTests | 7 | NavigationMergeTests | 13 |
| CaseMapRecoveryTests | 9 | SmartMapS16Tests | 11 |
| SmartMapS15Tests | 11 | CaseChangeNewKindsTests | 1 |
| BackupManifestTests | 5 | CompleteBackupTests | 6 |

**Fixed along the way:**
- **Missing outputs.** ProcedurePackTests.coverageDocMatches and HelpRegistryTests.generatedDocsMatch failed because the documents were not generated yet; both were written from the test console.
- **Hindi label.** The Hindi label check failed until the translations were merged.
- **CaseContextTests.previewAndChange** exposed the silent pin in `change()`, which was removed (see Decisions).
- **Timeout.** One run hit `NavigationMergeTests.caseQuestionStaysInTheCase`'s 5-minute limit under parallel load; the 7 tests it left unrun passed when rerun on their own, with NavigationMergeTests (13/13).
- **Accessibility guard.** The `ax-label-recursion` guard flagged selectable text beside an accessibility label in the new panel; the selection was removed.

**Other checks:**
- `bash ci/guards/run-all.sh` ends with "All architecture guards clean".
- The model-name grep over Experts/Brain/Knowledge/Retrieval/Ingestion finds the 25 earlier hits and no new ones.
- `l10n.py check`: 0 problems.
- `TestScratchSweep` ran.

## Honest limits

- **Pilots, not validated.** No practitioner has reviewed either pack or its vocabulary; the owner arranges that review. The sources are public home pages and statutes; no paragraph-level citation was checked by a lawyer or an investigator.
- **Machine translations.** All 271 new strings in ten languages are machine drafts (`needs_review`). The translators flagged these for review:
  - "disposition";
  - "enquiry" vs "investigation";
  - "order" (Beschluss / ordonnance / provvedimento / 裁定);
  - "authority" as legal basis.
- **Help is English.** The new Help topic is English, like the rest of Help (CS3c).
- **Not walked in the app.** The procedure line, the panel, the New case and Change sheets, and the Handoff line are built and type-checked but were not run on screen: no GUI walk, no signed build, no VoiceOver pass. The panel is a working form, not the final professional layout (CS6).
- **Fixed reasons in the panel.** "Withdraw…" and "Reopen enquiry" record a fixed reason ("Entered by mistake", "New material"); the services require a reason, but the panel does not yet ask for one.
- **Fixed scope.** Only Pilot A's calculated reminder (days after an order) exists. No other date rule, holiday calendar or service calculation exists; the general workflow offers no calculated reminders at all.
- **No pilot outputs yet.** The output templates (chronology, dates schedule, enquiry register, decision log) are declared in the packs and listed in the preview, but they are not produced as documents. CS5 owns outputs. The case report carries only the procedure line.
- **Cross-border decisions are per context revision.** An overlap decision is recorded per context revision; the app does not apply any secondary jurisdiction's own pack.
- **Older CS2 cases** stay on the general workflow until someone changes their context to adopt a pack.
- **Validation level.** Unit and integration tests in the test host. No practitioner review, no signed-build journey.

## Commits

- `b6879362` CS4 schema (v235)
- `fbeb4072` CS4 procedure packs (format, loader, pilots, service, statement, coverage, tests)
- `6da921a4` CS4 screens and help
- `87d943c1` CS4 translations
- this result
