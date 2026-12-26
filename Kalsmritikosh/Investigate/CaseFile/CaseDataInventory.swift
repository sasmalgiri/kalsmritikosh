//
//  CaseDataInventory.swift
//  Kalsmritikosh
//
//  Smart-map BASE-04 / DATA-08 (docs/IME_Full_Smart_Map_Implementation_TODO_2026-11-08.md §01, §03, §E): the
//  registered inventory of every case store in the ledger — its record family, the code that owns it, how case
//  erasure treats it, and how the map shows it. Every store lives in the ONE encrypted ledger, so a complete backup
//  carries all of them; nothing here is a second copy of any record.
//
//  The inventory is checked against the actual migrated schema (CaseDataInventoryTests): a table that carries
//  case_id, is named case_* / investigation_*, or is a declared child of a case table must be registered here with
//  its lifecycle — so a store added by a later migration without erasure handling fails the check instead of being
//  silently forgotten. Omitted classes are explicit (`lifecycle: .notCaseData(reason)`).
//

import Foundation

public nonisolated enum CaseDataInventory {

    /// How a case erasure treats a store.
    public enum Lifecycle: Sendable, Equatable {
        /// Rows carry case_id; the generic pass of a case erasure deletes them (a full erase empties the table).
        case caseID
        /// Rows belong to a parent case table through `column` with no declared foreign key (CaseErasure.undeclaredChildren).
        case undeclaredChild(column: String, parent: String)
        /// Rows cascade from a parent through a declared ON DELETE CASCADE foreign key.
        case cascade(parent: String)
        /// The task engine: a task linked to this case only is erased with the case (its children cascade).
        case taskEngine
        /// A record of erasure itself — kept by every case or person erasure (content-free by design).
        case erasureRecord
        /// S16 (SEC-07) — rows name the case only as their origin (`column`, no case_id); a case erasure deletes them.
        case originCase(column: String)
        /// Not case data; the reason it is outside a case's lifecycle.
        case notCaseData(String)
    }

    public struct Entry: Sendable, Equatable {
        public let table: String
        /// The record family of the TODO's section E.
        public let family: String
        /// The type or service that owns the store.
        public let owner: String
        public let lifecycle: Lifecycle
        /// The map kind that shows it, or why there is none ("not shown: …").
        public let map: String
    }

    static func e(_ t: String, _ family: String, _ owner: String, _ l: Lifecycle, _ map: String) -> Entry {
        Entry(table: t, family: family, owner: owner, lifecycle: l, map: map)
    }

    public static let families = [
        "Mother case and scope", "Frames and appearances", "Evidence and source occurrences", "Physical exhibits and examined material",
        "Reports, sections and key points", "People and organizations", "Witness accounts and interviews", "Events and locations",
        "Financial objects", "Reasoning records", "Work and participants", "Governance and protection", "Historical/review references",
        "Derived and operational records",
    ]

    /// Every registered store.
    public static let entries: [Entry] = [
        // Mother case and scope
        e("investigation_cases", "Mother case and scope", "InvestigationCaseRepository", .caseID, "case"),
        e("case_profiles", "Mother case and scope", "CaseFileRepository", .caseID, "case"),
        e("investigation_case_sources", "Mother case and scope", "InvestigationCaseRepository", .caseID, "document"),
        e("investigation_case_events", "Mother case and scope", "InvestigationCaseRepository", .caseID, "not shown: case event log (History)"),
        // v234 (CS2, owner 2026-12-10) — the case's professional context, every revision (append-only; removed with the case).
        e("case_context_revisions", "Mother case and scope", "CaseContextService (written with the case by InvestigationCaseRepository)", .caseID,
          "case (its professional context in the case header; every change in the case log)"),
        // v235 (CS4, owner 2026-12-10) — a procedure pack's records (matter references, hearings, orders, enquiries, dispositions,
        // the decision log) and its three kinds of date (supplied, calculated, confirmed), append-only; removed with the case.
        e("case_procedure_records", "Work and participants", "CaseProcedureService (through CaseFileRepository's write)", .caseID,
          "task (an enquiry is its parent action); otherwise the case's procedure panel"),
        e("case_procedure_dates", "Events and locations", "CaseProcedureService (through CaseFileRepository's write)", .caseID,
          "not shown: the case's procedure panel (supplied, calculated and confirmed dates)"),
        // v236 (iOS C03, owner 2026-12-13) — the case's disclosure history: each case package issued, prepared → exported or
        // failed → sent → received, append-only; removed with the case.
        e("case_disclosure_events", "Governance and protection", "CompanionDisclosureLog (AppState.exportCompanionPackage)", .caseID,
          "not shown: the export sheet's disclosure history"),
        // v237 (evidence reading W2, owner 2026-12-18) — a case's pages and time spans of transcribed sources, the reviewers'
        // revisions, the append-only approve / hold / withdraw decisions and the rebuild work they require; removed with the
        // case. The machine readings themselves and the legacy marks are not case data (a reading of the same bytes may be
        // offered in several cases; it grants nothing): they go with their documents or a full erase.
        e("transcription_occurrences", "Evidence and source occurrences", "TranscriptionReviewRepository", .caseID,
          "not shown: the case's scan review (a page's approved text reaches the case only through ApprovedTextResolver)"),
        e("transcription_revisions", "Evidence and source occurrences", "TranscriptionReviewRepository", .caseID,
          "not shown: the case's scan review (drafts and corrections, reviewer-only)"),
        e("transcription_decisions", "Evidence and source occurrences", "TranscriptionReviewRepository", .caseID,
          "not shown: the case's scan review (approved, on hold, withdrawn)"),
        // v238 (evidence reading W7, owner 2026-12-20) — what a held page's decision recorded: no readable text, or a better
        // copy requested (with the case's evidence request); removed with the case.
        e("transcription_page_outcomes", "Evidence and source occurrences", "TranscriptionReviewRepository", .caseID,
          "not shown: the case's scan review (checked: no readable text; better copy requested)"),
        // v240 (release list A3, owner 2026-12-21) — a case's "Check every machine reading" switch; removed with the case.
        e("case_reading_policies", "Governance and protection", "MachineReadingRiskRepository", .caseID,
          "not shown: the case's review rule (risk-based, or every machine reading checked)"),
        e("transcription_rebuild_work", "Derived and operational records", "TranscriptionReviewRepository", .caseID,
          "not shown: work an approval or withdrawal requires (Approved · indexing)"),
        e("transcription_raw_readings", "Evidence and source occurrences", "TranscriptionReviewRepository",
          .notCaseData("a machine reading of a document's page, kept with the document (erased with it); it grants no approval to any case"),
          "not shown: offered to a case's reviewers as a draft"),
        e("transcription_legacy_readings", "Evidence and source occurrences", "SchemaMigrations v237",
          .notCaseData("marks of earlier readings without approval provenance (legacy unverified); no text"),
          "not shown: the review queue's legacy label"),
        e("investigation_scope_artifacts", "Mother case and scope", "InvestigationCaseRepository", .caseID, "not shown: scope artifacts"),
        // v178 (IN-01 / IN-05 / IN-11) — the case-intake contract record of every item and the named trusted-source policies.
        e("case_intake_items", "Evidence and source occurrences", "CaseIntakeLedger (InvestigationWorkspaceIntake, CaseFileRepository.addJournal)", .caseID, "not shown: intake list (Review new documents)"),
        e("case_intake_policies", "Governance and protection", "CaseIntakeLedger", .caseID, "not shown: trusted-source policies (Review new documents)"),
        e("investigation_case_closures", "Mother case and scope", "InvestigationClosureRepository", .caseID, "case (closed stage)"),
        e("case_phase_artifacts", "Mother case and scope", "CasePhaseArtifactRepository", .caseID, "not shown: phase bookkeeping"),
        e("case_method_runs", "Mother case and scope", "MethodRunRepository", .caseID, "not shown: method run bookkeeping"),
        // Frames and appearances
        e("case_map_views", "Frames and appearances", "CaseMapRepository", .caseID, "saved view (strip)"),
        e("case_map_layout", "Frames and appearances", "CaseMapRepository", .caseID, "position per frame"),
        e("case_map_links", "Frames and appearances", "CaseMapRepository", .caseID, "investigatorLink"),
        // v229 (map story P4) — automatic lines a person dismissed (or restored), with the reason; append-only.
        e("case_map_link_dismissals", "Frames and appearances", "CaseMapRepository", .caseID, "not shown: dismissed automatic lines (counted under the map)"),
        // v231 (map history) — every move, pin, arrangement, reset and restore of a card, with where it was; append-only.
        e("case_map_layout_events", "Frames and appearances", "CaseMapRepository", .caseID, "Changes over time: cards moved, and the faint arrow from where they were"),
        e("case_frame_members", "Frames and appearances", "CaseFileRepository (CaseRecordContracts)", .caseID, "frameMember (placed here)"),
        // v179 (BRIEF-02/05/08) — the investigator's versioned briefs, brief relevance decisions and briefings (live or frozen).
        e("case_briefs", "Frames and appearances", "CaseFileRepository (CaseBriefs)", .caseID, "not shown as an item: case and branch brief (Brief)"),
        e("case_brief_relevance", "Frames and appearances", "CaseFileRepository (CaseBriefs)", .caseID, "not shown as an item: set aside from the brief (Brief)"),
        e("case_briefings", "Frames and appearances", "CaseFileRepository (CaseBriefs)", .caseID, "not shown as an item: briefings (Brief ▸ Briefings)"),
        e("case_briefing_items", "Frames and appearances", "CaseFileRepository (CaseBriefs)", .caseID, "not shown as an item: briefing steps (open into the map)"),
        // Evidence and source occurrences — documents themselves are library data shared across cases; erasure of the
        // case's exclusive documents is CaseErasure.eraseSources (opt-in), not this inventory.
        e("case_redaction_log", "Evidence and source occurrences", "CaseFileRepository", .caseID, "not shown: redaction log (Outputs)"),
        // Physical exhibits
        e("case_exhibits", "Physical exhibits and examined material", "CaseFileRepository", .caseID, "exhibit"),
        // Reports
        e("case_reports", "Reports, sections and key points", "CaseFileRepository (CaseReports)", .caseID, "report"),
        e("case_report_points", "Reports, sections and key points", "CaseFileRepository (CaseReports)", .caseID, "reportPoint"),
        e("case_report_qualifications", "Reports, sections and key points", "CaseFileRepository (CaseReports)", .caseID, "qualification (on its point)"),
        e("case_report_items", "Reports, sections and key points", "CaseFileRepository", .caseID, "reportItem"),
        // v180 (REPORT-02/06/07/08/09) — sections, rule-based point proposals, point uses in other branches, recorded version
        // comparisons with the review-needed flags they raised, and supplied specialist items.
        e("case_report_sections", "Reports, sections and key points", "CaseFileRepository (CaseReportStructure)", .caseID, "not shown as an item: report sections (report inspector)"),
        e("case_report_point_proposals", "Reports, sections and key points", "CaseFileRepository (CaseReportStructure)", .caseID, "not shown as an item: suggested points awaiting a decision (report inspector)"),
        e("case_report_point_uses", "Reports, sections and key points", "CaseFileRepository (CaseReportStructure)", .caseID, "not shown as an item: point uses in other branches (point inspector)"),
        e("case_report_comparisons", "Reports, sections and key points", "CaseFileRepository (CaseReportStructure)", .caseID, "not shown as an item: version comparisons (report inspector)"),
        e("case_work_review_flags", "Work and participants", "CaseFileRepository (CaseReportStructure)", .caseID, "on its work (review needed)"),
        e("case_report_artifacts", "Reports, sections and key points", "CaseFileRepository (CaseReportStructure)", .caseID, "not shown as an item: supplied tables, figures and media (report inspector)"),
        // People
        e("case_people", "People and organizations", "CaseFileRepository", .caseID, "person"),
        e("case_contacts", "People and organizations", "CaseFileRepository", .undeclaredChild(column: "person_id", parent: "case_people"), "not shown: contact details (person inspector)"),
        e("investigation_subjects", "People and organizations", "InvestigationSubjectRepository", .caseID, "person"),
        e("investigation_identity_decisions", "People and organizations", "InvestigationSubjectRepository", .caseID, "possibleSamePerson (review)"),
        e("case_person_identity_decisions", "People and organizations", "CaseFileRepository (CaseBriefs)", .caseID, "possibleSamePerson / samePersonDecided (recorded decision)"),
        // Witness accounts
        e("case_interviews", "Witness accounts and interviews", "CaseFileRepository", .caseID, "interview"),
        e("case_credibility", "Witness accounts and interviews", "CaseFileRepository", .undeclaredChild(column: "interview_id", parent: "case_interviews"), "not shown: credibility notes (interview inspector)"),
        e("case_statement_addenda", "Witness accounts and interviews", "CaseFileRepository", .caseID, "addendum"),
        // Events
        e("case_journal", "Events and locations", "CaseFileRepository", .caseID, "journal"),
        e("case_fact_attestations", "Events and locations", "CaseFileRepository (attestations)", .caseID, "on its chronology entry"),
        // Reasoning
        e("case_allegations", "Reasoning records", "CaseFileRepository", .caseID, "allegation"),
        // v192 (owner request 2026-11-16) — the detail beside a case's stored conflict: open kind, who found it, every side,
        // the AI's labelled explanation. Shown on the contradiction it belongs to.
        e("case_conflict_details", "Reasoning records", "CaseConflictDetailsRepository", .caseID, "contradiction (its sides and who found it)"),
        e("case_allegation_evidence", "Reasoning records", "CaseFileRepository", .undeclaredChild(column: "allegation_id", parent: "case_allegations"), "allegationEvidence (supports / challenges)"),
        e("investigation_hypotheses", "Reasoning records", "InvestigationAnalysisRepository", .caseID, "hypothesis"),
        // v193 (case plan 2026-11-16, REASON-15) — a line of inquiry beside its explanation, and the append-only decisions on it.
        e("case_inquiry_lines", "Reasoning records", "CaseFileRepository (CaseInquiry)", .caseID, "on its explanation (predictions, discriminator, assumptions)"),
        e("case_claim_checks", "Reasoning records", "CaseFileRepository (CaseClaimCheck)", .caseID, "on the item it checked (Check this claim receipts)"),
        e("case_document_attributions", "Evidence and source occurrences", "CaseFileRepository (CaseDocumentAttribution)", .caseID, "on the document in the map inspector (who supplied it)"),
        e("case_brief_handovers", "Reasoning records", "CaseFileRepository (CaseBriefs)", .caseID, "in the brief panel (which version was given to whom)"),
        e("case_inquiry_decisions", "Reasoning records", "CaseFileRepository (CaseInquiry)", .caseID, "on its explanation (pursued / deferred / rejected / merged / reopened)"),
        e("investigation_hypothesis_evidence", "Reasoning records", "InvestigationAnalysisRepository", .cascade(parent: "investigation_hypotheses"), "hypothesisEvidence"),
        e("investigation_hypothesis_decisions", "Reasoning records", "InvestigationAnalysisRepository", .cascade(parent: "investigation_hypotheses"), "on its hypothesis (history)"),
        e("investigation_hypothesis_evidence_assessments", "Reasoning records", "InvestigationAnalysisRepository", .cascade(parent: "investigation_hypothesis_evidence"), "on its evidence link"),
        e("ach_analyses", "Reasoning records", "ACHRepository", .caseID, "not shown: ACH matrix (Analysis)"),
        e("ach_hypotheses", "Reasoning records", "ACHRepository", .undeclaredChild(column: "analysis_id", parent: "ach_analyses"), "not shown: ACH matrix"),
        e("ach_evidence", "Reasoning records", "ACHRepository", .undeclaredChild(column: "analysis_id", parent: "ach_analyses"), "not shown: ACH matrix"),
        e("ach_cells", "Reasoning records", "ACHRepository", .undeclaredChild(column: "analysis_id", parent: "ach_analyses"), "not shown: ACH matrix"),
        e("investigation_review_decisions", "Reasoning records", "InvestigationDeskReviewRepository", .caseID, "reviewDecision (on its contradiction)"),
        e("investigation_worksheet_cells", "Reasoning records", "InvestigationAnalysisRepository", .caseID, "not shown: worksheet (Analysis)"),
        e("investigation_desk_reviews", "Reasoning records", "InvestigationDeskReviewRepository", .caseID, "not shown: desk review"),
        e("investigation_findings_approvals", "Reasoning records", "InvestigationFindingsApprovalRepository", .caseID, "not shown: findings approval (Outputs)"),
        // v189 (S14, ACCESS-10) — who built each findings run of the case (an approval by the builder is self-approval).
        e("investigation_findings_builds", "Reasoning records", "WorkProductRunRepository (FindingsBuilds)", .caseID, "not shown: builder of a findings run (Outputs, beside the approval)"),
        // v181 (REASON-01/05/07/10/12, TIME-01/03) — attributions, independence reviews, contradiction follow-ups, decision
        // inputs, proposal decisions, typed time assertions and their interpretations.
        e("case_assertion_attributions", "Witness accounts and interviews", "CaseFileRepository (CaseReasoning)", .caseID, "not shown as an item: attributions (source inspector)"),
        e("case_source_dependence_reviews", "Evidence and source occurrences", "CaseFileRepository (CaseReasoning)", .caseID, "not shown as an item: independence reviews (dependence lines)"),
        e("case_conflict_followups", "Work and participants", "CaseFileRepository (CaseReasoning)", .caseID, "on its task (contradiction follow-up)"),
        e("case_decision_inputs", "Reasoning records", "CaseFileRepository (CaseReasoning)", .caseID, "not shown as an item: decision inputs (question inspector)"),
        e("case_proposal_decisions", "Reasoning records", "CaseFileRepository (CaseReasoning)", .caseID, "not shown: proposal decisions"),
        e("case_time_assertions", "Events and locations", "CaseFileRepository (CaseTimeModel)", .caseID, "on its record (timeline)"),
        e("case_time_interpretations", "Events and locations", "CaseFileRepository (CaseTimeModel)", .caseID, "on its record (timeline)"),
        // v182 (CHANGE / PEOPLE) — personal seen positions, acknowledgements, derivation inputs, impact notifications and their
        // checkpoint, late contributions, automated-result applications; person roles, sourced attributes, location
        // observations, interview items, same-person assessments, assignments, team memberships and profile restrictions.
        e("case_change_seen_people", "Historical/review references", "CaseChangeFeedService", .caseID, "not shown: each person's seen position (What changed)"),
        e("case_change_acknowledgements", "Historical/review references", "CaseChangeFeedService", .caseID, "not shown as an item: acknowledgements (What changed)"),
        e("case_derivation_inputs", "Reasoning records", "CaseFileRepository (CaseChangeImpact)", .caseID, "not shown as an item: derivation inputs (impact and staleness)"),
        e("case_impact_notifications", "Historical/review references", "CaseChangeFeedService", .caseID, "not shown as an item: impact notifications (What changed)"),
        e("case_change_checkpoints", "Derived and operational records", "CaseChangeFeedService", .caseID, "not shown: reconciliation checkpoint"),
        e("case_late_contributions", "Mother case and scope", "CaseFileRepository (CaseChangeImpact)", .caseID, "not shown as an item: late contributions (What changed)"),
        e("case_result_applications", "Derived and operational records", "CaseFileRepository (CaseChangeImpact)", .caseID, "not shown: automated-result applications"),
        e("case_person_roles", "People and organizations", "CaseFileRepository (CasePeopleModel)", .caseID, "on its person (roles)"),
        e("case_person_attributes", "People and organizations", "CaseFileRepository (CasePeopleModel)", .caseID, "not shown as an item: the person's profile"),
        e("case_person_locations", "Events and locations", "CaseFileRepository (CasePeopleModel)", .caseID, "not shown as an item: the person's profile (past observations)"),
        e("case_interview_items", "Witness accounts and interviews", "CaseFileRepository (CasePeopleModel)", .caseID, "on its interview (questions and responses)"),
        e("case_person_match_assessments", "People and organizations", "CaseFileRepository (CasePeopleModel)", .caseID, "not shown as an item: same-person assessments"),
        e("case_work_assignments", "Work and participants", "CaseFileRepository (CasePeopleModel)", .caseID, "on its work item (assignments)"),
        e("case_team_memberships", "Work and participants", "CaseFileRepository (CasePeopleModel)", .caseID, "not shown: the case team"),
        e("case_person_restrictions", "Governance and protection", "CaseFileRepository (CasePeopleModel)", .caseID, "on its person (restricted)"),
        // v183 (MONEY / HISTORY) — accounts, account relations, statements, money records, identity decisions, conversion rates
        // and gap proposals; chosen overlap identifiers, history sources, cross-case references, review-of links and findings.
        e("case_money_accounts", "Financial objects", "CaseFileRepository (CaseMoneyModel)", .caseID, "moneyAccount"),
        e("case_money_ownership", "Financial objects", "CaseFileRepository (CaseMoneyModel)", .caseID, "on its account (held / owned / controlled by)"),
        e("case_money_statements", "Financial objects", "CaseFileRepository (CaseMoneyModel)", .caseID, "not shown as an item: statements (their rows are money records)"),
        e("case_money_records", "Financial objects", "CaseFileRepository (CaseMoneyModel)", .caseID, "moneyRecord"),
        e("case_money_identity_decisions", "Financial objects", "CaseFileRepository (CaseMoneyModel)", .caseID, "on its money records (confirmed / split)"),
        e("case_money_conversions", "Financial objects", "CaseFileRepository (CaseMoneyModel)", .caseID, "not shown as an item: recorded rates (report)"),
        e("case_money_gap_proposals", "Financial objects", "CaseFileRepository (CaseMoneyModel)", .caseID, "not shown as an item: proposed requests"),
        e("case_overlap_identifiers", "Historical/review references", "CaseHistoryReviewService", .caseID, "not shown: identifiers checked in other cases"),
        e("case_history_sources", "Historical/review references", "CaseHistoryReviewService", .caseID, "not shown: the case's history set"),
        e("case_cross_references", "Historical/review references", "CaseHistoryReviewService", .caseID, "not shown as an item: cross-case references (review)"),
        e("case_review_of", "Historical/review references", "CaseHistoryReviewService", .caseID, "not shown: the case it reviews"),
        e("case_review_findings", "Historical/review references", "CaseHistoryReviewService", .caseID, "not shown as an item: review findings (review export)"),
        // v184 (ACTION / AUTO) — results, reviews and returned branches; routing, closure exceptions, date bases, template
        // applications, reopen proposals; automation policies, outbox, usage, external recipients/effects, compensations.
        e("case_action_results", "Work and participants", "CaseFileRepository (CaseActionWork)", .caseID, "on its action (results, by revision)"),
        e("case_action_result_reviews", "Work and participants", "CaseFileRepository (CaseActionWork)", .caseID, "on its action (reviews)"),
        e("case_action_result_branches", "Work and participants", "CaseFileRepository (CaseActionWork)", .caseID, "on each branch the result returns to"),
        e("case_action_routing", "Work and participants", "CaseFileService (CaseActionWork)", .caseID, "on its action (why this owner / unassigned)"),
        e("case_action_closure_exceptions", "Work and participants", "CaseFileRepository (CaseActionWork)", .caseID, "on the parent action (exceptions)"),
        e("case_deadline_bases", "Work and participants", "CaseFileRepository (CaseActionWork)", .caseID, "on its action (target / external / reminder)"),
        e("case_template_applications", "Work and participants", "CaseFileService (templates)", .caseID, "not shown: which template items were applied"),
        // v232 (case workflow, owner 2026-12-10) — which template version a case used and what it added; the tasks' order.
        e("case_workflow_template_uses", "Work and participants", "CaseWorkflowService", .caseID, "Way of working: the templates this case used"),
        e("case_task_order", "Work and participants", "CaseWorkflowService", .caseID, "Way of working: the tasks in the order you gave them"),
        e("workflow_templates", "Work and participants", "CaseWorkflowLibrary",
          .notCaseData("the person's own templates: a way of working with every case's content stripped or refused; a case erasure leaves them, a full erase empties them"),
          "not shown on a map: Manage templates"),
        e("workflow_template_states", "Work and participants", "CaseWorkflowLibrary", .notCaseData("a template withdrawn or brought back (no case content)"),
          "not shown on a map: Manage templates"),
        e("case_action_reopen_proposals", "Work and participants", "CaseFileRepository (CaseActionWork)", .caseID, "on its action (reopen proposals)"),
        e("case_automation_policies", "Derived and operational records", "CaseAutomationService", .caseID, "not shown: automation policy versions"),
        e("case_automation_outbox", "Derived and operational records", "CaseAutomationService", .caseID, "not shown as an item: automation queue"),
        e("case_automation_usage", "Derived and operational records", "CaseAutomationService", .caseID, "not shown: budget use"),
        e("case_external_recipients", "Governance and protection", "CaseAutomationService", .caseID, "not shown: configured recipients"),
        e("case_external_effects", "Governance and protection", "CaseAutomationService", .caseID, "not shown as an item: messages and disclosures"),
        e("case_automation_compensations", "Derived and operational records", "CaseAutomationService", .caseID, "not shown: undo records"),
        // v186 (AI, S10) — the case's AI assistant: runs with their provenance, and what the AI proposed (never findings).
        e("case_ai_runs", "Derived and operational records", "CaseAIAssistService", .caseID, "not shown as an item: AI runs (provenance, coverage, usage)"),
        e("case_ai_rejected_writes", "Derived and operational records", "CaseAIRecordRepository (ALCOA ALC-18)", .caseID, "Case tools ▸ Review AI findings: writes the checker refused, with its reason"),
        e("export_certifications", "Governance and protection", "CertifiedCopy (ALCOA ALC-17)", .caseID, "Case tools ▸ Data integrity report: each exported copy's certification (SHA-256 read back, sources, producer, time + zone)"),
        e("case_ai_run_exchanges", "Derived and operational records", "CaseAIRecordRepository (ALCOA ALC-14)", .caseID, "Settings ▸ Online ▸ What was sent: each AI reply and the agent's tool calls and results, under its run"),
        e("case_access_events", "Governance and protection", "CaseAccessLog (ALCOA ALC-11)", .caseID, "Case log ▸ Access log: who opened the case, an original or an export, made an export, reviewed AI findings"),
        e("case_ai_conflict_units", "Derived and operational records", "CaseConflictDetailsRepository", .caseID, "not shown as an item: which parts of a stopped AI look are done"),
        // v198 — team work over a shared folder (no server): the folder link, published requests, what contributors
        // submitted (file by file), shared work records with their delivery state, and conflicts kept with both sides.
        e("case_team_links", "Work and participants", "CaseFileRepository (CaseTeamWork)", .caseID, "in Team folder: the shared folder and this Mac's member id"),
        e("case_team_requests", "Work and participants", "CaseFileRepository (CaseTeamWork)", .caseID, "in Team folder: contribution requests"),
        e("case_team_submissions", "Work and participants", "CaseFileRepository (CaseTeamWork)", .caseID, "in Team folder: submissions and their receipts"),
        e("case_team_submission_files", "Work and participants", "CaseFileRepository (CaseTeamWork)", .caseID, "in Team folder: each submitted file and what became of it"),
        e("case_team_records", "Work and participants", "CaseFileRepository (CaseTeamWork)", .caseID, "in Team folder: shared work (pending / confirmed / error)"),
        e("case_team_conflicts", "Work and participants", "CaseFileRepository (CaseTeamWork)", .caseID, "in Team folder: conflicting edits, both sides"),
        // Speed PERF-40 torrent (owner 2026-11-23) — not tested yet: the team swarm (shared import) state of this Mac.
        e("case_team_swarm_optins", "Work and participants", "CaseFileRepository (CaseTeamSwarmLedger)", .caseID, "in Team folder: whether this case shares the work of an import"),
        e("case_team_swarms", "Work and participants", "CaseFileRepository (CaseTeamSwarmLedger)", .caseID, "in Team folder: shared imports this case takes part in"),
        e("case_team_swarm_pieces", "Work and participants", "CaseFileRepository (CaseTeamSwarmLedger)", .caseID, "in Team folder: each piece of a shared import and who did it"),
        e("case_ai_method_reviews", "Derived and operational records", "CaseAIAssistService", .caseID, "in the method review, labelled as the AI's (checked against what was sent)"),
        e("case_ai_proposals", "Derived and operational records", "CaseAIAssistService", .caseID, "AI proposals (a separate layer; never findings)"),
        // v202 (unified path AI-37 / AI-39, owner 2026-11-22; registered in test phase T1) — the AI's labelled briefing
        // suggestions per document set, and background batch reads kept so polling resumes after a quit. Both carry
        // case_id, so the generic pass of a case erasure deletes them (a person erasure scrubs them, CaseErasure).
        e("case_briefing_ai_suggestions", "Derived and operational records", "CaseBriefingRepository", .caseID, "not shown as an item: AI suggestions in the case briefing (labelled, never evidence)"),
        e("ai_batch_jobs", "Derived and operational records", "AIBatchJobRepository", .caseID, "not shown: background AI batch reads (resume after a quit)"),
        // v204 (Speed PERF-22, owner 2026-11-23 — not tested yet) — each finished part of an AI case read, kept so a retry
        // re-reads only the missing parts. Carries case_id: the generic pass of a case erasure deletes it.
        e("case_ai_part_replies", "Derived and operational records", "CasePartReplyRepository", .caseID, "not shown: finished parts of an AI case read (a retry re-reads only the missing ones)"),
        // v205 (Speed PERF-34 torrent, owner 2026-11-23 — not tested yet) — the content-addressed result cache. Only an AI
        // reply kept in a case carries case_id (the generic pass of a case erasure deletes it); document-independent entries
        // (OCR text, typed fields) are cleared through content_result_origins when their documents are erased.
        e("content_result_cache", "Derived and operational records", "ContentResultCacheRepository", .caseID, "not shown: AI replies kept for the same request in this case (same documents and permission)"),
        // v209 (AI split AI-44 / AI-45, owner 2026-11-23) — the AI's own records of the case, each quote-checked before it was
        // stored, and which documents the case picture has read. Both carry case_id: the generic pass of a case erasure deletes
        // them; a person erasure deletes the records naming the person (CaseErasure.scrubAICaches).
        e("case_ai_records", "Derived and operational records", "CaseAIRecordRepository", .caseID, "in the case briefing as the AI case picture (found by AI, quote checked)"),
        e("case_ai_picture_documents", "Derived and operational records", "CaseAIRecordRepository", .caseID, "not shown: which documents the case picture has read"),
        // v225 (owner 2026-12-06) — "Auto-fill this case": each run and every record it added (marked until accepted;
        // undone through the records' own withdraw). Both carry case_id: the generic pass of a case erasure deletes them.
        e("case_autofill_runs", "Derived and operational records", "CaseAutoFillRepository", .caseID, "Case ▸ Auto-fill this case: each run, what it added, and its undo"),
        e("case_autofill_items", "Historical/review references", "CaseAutoFillRepository", .caseID, "beside each auto-filled record: “Auto-filled · quote checked · not reviewed” until accepted"),
        // v228 (owner audit 2026-12-08, A6) — who approved a payment or a decision, with its source. Carries case_id: the generic
        // pass of a case erasure deletes it; a person erasure lists the approvals still naming the person.
        e("case_approvals", "Financial objects", "CaseFileRepository (CaseApprovals)", .caseID, "Case tools ▸ Money: “Who approved it” on each payment and the decisions approved; in the case report"),
        e("case_ai_record_decisions", "Historical/review references", "CaseAIRecordRepository", .caseID, "Case tools ▸ Review AI findings: accept / reject / correct with approver and reason"),
        // v233 (CS1, owner 2026-12-10) — a Work Center run may name the case it was started from (case_id; NULL = a
        // standalone run). Both carry case_id: the generic pass of a case erasure deletes a case's runs, their posted
        // step documents and their step mappings (the mapping rows allow it during a case erasure).
        e("work_center_documents", "Work and participants", "WorkCenterRepository", .caseID, "not shown: Work Center runs and their numbered documents (Work Center)"),
        e("work_center_run_steps", "Work and participants", "WorkCenterRepository", .caseID, "not shown: which operation each step of a run is"),
        // The edit history of a run's step documents (doc_id → work_center_documents ON DELETE CASCADE): erased with the run's documents.
        e("work_center_record_edits", "Work and participants", "WorkCenterRepository", .cascade(parent: "work_center_documents"), "Work Center: each step document's edit history"),
        // Work and participants
        e("case_task_links", "Work and participants", "CaseFileRepository", .caseID, "task"),
        e("professional_tasks", "Work and participants", "ProfessionalTaskRepository (one task engine)", .taskEngine, "task"),
        e("professional_task_dependencies", "Work and participants", "CaseFileRepository (CaseRecordContracts)", .cascade(parent: "professional_tasks"), "actionDependency (depends on)"),
        e("professional_task_reviews", "Work and participants", "ProfessionalTaskRepository", .cascade(parent: "professional_tasks"), "on its task (history)"),
        e("professional_task_evidence_links", "Work and participants", "ProfessionalTaskRepository", .cascade(parent: "professional_tasks"), "not shown: task evidence links"),
        e("deadlines", "Work and participants", "DeadlineRepository", .cascade(parent: "professional_tasks"), "on its task (due)"),
        e("deadline_candidates", "Work and participants", "DeadlineRepository", .cascade(parent: "professional_tasks"), "not shown: proposed deadlines"),
        e("deadline_reviews", "Work and participants", "DeadlineRepository", .cascade(parent: "deadlines"), "not shown: deadline reviews"),
        e("deadline_candidate_reviews", "Work and participants", "DeadlineRepository", .cascade(parent: "deadline_candidates"), "not shown: deadline proposal reviews"),
        e("case_action_contracts", "Work and participants", "CaseFileRepository (CaseReports)", .caseID, "actionContract (on its task)"),
        e("case_work_links", "Work and participants", "CaseFileRepository (CaseReports)", .caseID, "workLink (raised from / serves)"),
        e("case_actors", "Work and participants", "CaseFileRepository (CaseRecordContracts)", .caseID, "not shown: actor identities (attribution text)"),
        e("investigation_evidence_requests", "Work and participants", "InvestigationAnalysisRepository", .caseID, "request"),
        e("investigation_evidence_request_items", "Work and participants", "InvestigationAnalysisRepository", .caseID, "on its request"),
        e("investigation_evidence_request_receipts", "Work and participants", "InvestigationAnalysisRepository", .caseID, "requestReceipt"),
        e("investigation_evidence_request_events", "Work and participants", "InvestigationAnalysisRepository", .caseID, "on its request (history)"),
        // Governance and protection
        e("case_hold_notices", "Governance and protection", "CaseFileRepository", .caseID, "not shown: hold notices (case header)"),
        e("case_review_batches", "Governance and protection", "CaseFileRepository", .caseID, "not shown: review batches"),
        e("case_conflict_checks", "Governance and protection", "CaseFileRepository", .caseID, "not shown: conflict checks (case header)"),
        e("governance_events", "Governance and protection", "GovernanceEventsRepository", .caseID, "not shown: governance log"),
        e("conformance_assessments", "Governance and protection", "ConformanceAssessmentRepository", .caseID, "not shown: SOP conformance"),
        e("case_actions", "Governance and protection", "CaseFileRepository (every write)", .caseID, "history of each item"),
        e("case_erasures", "Governance and protection", "CaseErasure", .erasureRecord, "not shown: erasure register"),
        e("studio_erasures", "Governance and protection", "CaseErasure", .erasureRecord, "not shown: erasure register"),
        e("ledger_case_erase", "Governance and protection", "CaseErasure (marker inside the erase)", .erasureRecord, "not shown: marker"),
        // v185 (SEC / ACCESS) — who may do what in the case; erasure generations and tombstones (kept by every erasure).
        e("case_access_grants", "Governance and protection", "CaseFileRepository (CaseAccessModel)", .caseID, "not shown as an item: People and roles (access history)"),
        e("local_actors", "Governance and protection", "CaseAccessPolicy", .notCaseData("names standing for people on this Mac, shared by every case they hold a role in; never accounts"), "not shown: local names"),
        e("erasure_generations", "Governance and protection", "CaseErasure (SEC-08)", .erasureRecord, "not shown: erasure generations (content-free)"),
        e("erasure_tombstones", "Governance and protection", "CaseErasure (SEC-08 triggers)", .erasureRecord, "not shown: tombstones of erased user-layer rows (identifiers only)"),
        // Historical / review references
        e("case_record_revisions", "Historical/review references", "CaseRecordRevisions", .caseID, "history of each item"),
        e("case_checkpoints", "Historical/review references", "CaseHistoryRepository", .caseID, "recorded state (History)"),
        e("case_change_seen", "Historical/review references", "CaseChangeFeed", .caseID, "What changed (seen position)"),
        // Derived and operational records
        e("case_saved_searches", "Derived and operational records", "CaseSearchRepository", .caseID, "not shown: saved searches (Search)"),
        e("case_saved_patterns", "Derived and operational records", "CaseSearchRepository (CaseMapPathSearch)", .caseID, "not shown: saved relationship patterns (Search)"),
        e("job_results", "Derived and operational records", "JobResultRepository", .caseID, "not shown: job results (Outputs)"),
        e("job_result_exports", "Derived and operational records", "JobResultRepository", .caseID, "not shown: exports (Outputs)"),
        e("case_document_outputs", "Derived and operational records", "CaseOutputService", .caseID, "not shown: produced documents (Outputs)"),
        // v187 (S11) — approvals of outputs at one revision, and the closure position.
        e("case_output_approvals", "Governance and protection", "CaseOutputService (CaseOutputProducts)", .caseID, "not shown: output approvals (Outputs)"),
        e("case_closure_records", "Mother case and scope", "CaseHistoryService (CaseOutputProducts)", .caseID, "not shown as an item: closure position (case header, History)"),
        // v188 (S12) — carried records (origin → canonical target), supplied summaries of unread originals, exchange import receipts.
        e("case_carried_records", "Derived and operational records", "CaseFileRepository (CaseInterop)", .caseID, "not shown as an item: the origin of a carried or imported record (receipts, exchange export)"),
        e("case_supplied_summaries", "Evidence and source occurrences", "CaseFileRepository (CaseInterop)", .caseID, "on the document's item (inspector), labelled supplied"),
        e("case_exchange_imports", "Derived and operational records", "CaseFileRepository (CaseInterop)", .caseID, "not shown as an item: import receipts (Case tools ▸ Exchange files)"),
        e("studio_records", "Derived and operational records", "StudioRecordRepository", .caseID, "not shown: drafts (Outputs)"),
        e("conversations", "Derived and operational records", "ConversationsRepository (Ask in a case)", .caseID, "not shown: Ask conversations"),
        e("conversation_turns", "Derived and operational records", "ConversationsRepository", .cascade(parent: "conversations"), "not shown: Ask turns (erased explicitly, CaseErasure.eraseCaseAsk)"),
        // S16 (SEC-07) — a Data Lab dataset made from a case names the case only as its origin (origin_case_id, v119); its
        // title names the case's matter. It and every row of it go with the case (the children cascade from the dataset).
        e("workbench_datasets", "Derived and operational records", "InvestigationDataLabService / WorkbenchDatasetRepository", .originCase(column: "origin_case_id"), "not shown: Data Lab datasets (Outputs)"),
        e("workbench_fields", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_rows", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_cells", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_source_bindings", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_cells"), "not shown: Data Lab dataset content"),
        e("workbench_saved_views", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_dataset_events", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_transformations", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_derivations", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_derivation_inputs", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_derivations"), "not shown: Data Lab dataset content"),
        e("workbench_scenarios", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_datasets"), "not shown: Data Lab dataset content"),
        e("workbench_scenario_operations", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_scenarios"), "not shown: Data Lab dataset content"),
        e("workbench_scenario_events", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_scenarios"), "not shown: Data Lab dataset content"),
        e("workbench_scenario_reviews", "Derived and operational records", "WorkbenchDatasetRepository", .cascade(parent: "workbench_scenarios"), "not shown: Data Lab dataset content"),
        // Named like case stores, but not case data
        e("case_history_install", "Historical/review references", "CaseHistoryRepository", .notCaseData("one ledger-wide row: when this build began recording case history"), "not shown"),
        e("case_action_seal_boundaries", "Governance and protection", "v153 migration (action-log seal)", .notCaseData("ledger-wide seal boundary of the action log"), "not shown"),
        e("ledger_recording_device", "Governance and protection", "CaseActionStamp (v181)", .notCaseData("one ledger-wide row: this ledger's recording-device id"), "not shown"),
        e("investigator_capabilities", "Work and participants", "CaseFileRepository (CasePeopleModel, v182)", .notCaseData("an investigator's declared capabilities, kept across cases; removed with their profile"), "not shown"),
        e("investigator_availability", "Work and participants", "CaseFileRepository (CasePeopleModel, v182)", .notCaseData("an investigator's declared unavailability, kept across cases; removed with their profile"), "not shown"),
        e("case_issues", "Reasoning records", "PlanFeatureRepositories", .notCaseData("workspace issue taxonomy shared by all cases"), "not shown"),
        e("case_issue_links", "Reasoning records", "PlanFeatureRepositories", .notCaseData("links of the shared issue taxonomy to library items"), "not shown"),
        e("investigation_steps", "Derived and operational records", "InvestigationsRepository (library research threads)", .notCaseData("steps of a library research thread, not of a case"), "not shown"),
    ]

    public static func entry(_ table: String) -> Entry? { entries.first { $0.table == table } }

    /// Tables of `db` that look like case data but are not registered here: carrying case_id, named case_* or
    /// investigation_*, or declaring a foreign key to a registered case table. A non-empty answer is a store that lacks
    /// declared lifecycle handling.
    static func unregistered(_ db: isolated Database) throws -> [String] {
        let registered = Set(entries.map(\.table))
        let tables = try db.query("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite\\_%' ESCAPE '\\' AND name NOT LIKE '%\\_fts%' ESCAPE '\\';", [])
            .compactMap { $0.string(0) }
        var out: [String] = []
        for t in tables where !registered.contains(t) {
            let cols = try db.query("PRAGMA table_info(\"\(t)\");", []).compactMap { $0.string(1) }
            let parents = try db.query("PRAGMA foreign_key_list(\"\(t)\");", []).compactMap { $0.string(2) }
            if cols.contains("case_id") || cols.contains("origin_case_id") || t.hasPrefix("case_") || t.hasPrefix("investigation_")
                || parents.contains(where: { p in registered.contains(p) && entry(p).map { if case .notCaseData = $0.lifecycle { return false } else { return true } } == true }) {
                out.append(t)
            }
        }
        return out.sorted()
    }
}
