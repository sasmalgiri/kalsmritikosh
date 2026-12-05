//
//  MigrationMatrixTests.swift
//  KalsmritikoshTests
//
//  MIG-001A — inventory and verify representative schema migrations. Builds GENUINE
//  intermediate-version databases from the committed migration history and proves that migrating
//  each material milestone to the latest schema (v67) preserves seeded rows, reaches the correct
//  version, and passes integrity + foreign-key checks — including a repeated-migration stability
//  pass, the stale-user-version self-heal, and a dedicated v66→v67 (add nullable scope) check.
//
//  This suite EXTENDS the existing migration framework; it does not add a runner. It also does not
//  duplicate the existing genuine v61→v62 preservation + interrupted-rollback + retry tests
//  (SchemaMigrationRollbackTests / equivalent) — see MIGRATION_MATRIX.md. Fault injection,
//  malformed partial schemas, low-disk failure and real-archive proof are deferred to MIG-001B.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("MIG-001A — migration matrix")
struct MigrationMatrixTests {

    /// Material schema boundaries (not every version — these are the migration milestones).
    /// 68 = OPS-001 Issue Engine; 69 = OPS-002 Task/Deadline Engine;
    /// 70 = OPS-002.1 confirmation-authority columns; 71 = OPS-003A SensitiveScope ledger.
    /// 72 = OPS-004 WorkProductRun persistence; 73 = OPS-005 email_participant_occurrences;
    /// 74 = OPS-006 source_reliability_assessments.
    /// TWELFTH AUDIT — the modern era is covered too: 106 (last version the
    /// old self-heal sentinel could distinguish), 107 (conformance ledger),
    /// 111 (governance events + chain recreate), 113 (case_method_runs),
    /// 115 (unbound case_phase_artifacts), 116 (public-chain reset) — the
    /// v116→latest step is the exact path the stale sentinel used to skip.
    /// THIRTEENTH AUDIT — 117 (case-bound phase artifacts) and 118 (recovery
    /// rebuild + answer origin) step to the v119 dataset-origin era.
    static let milestones = [1, 36, 54, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73,
                             106, 107, 111, 113, 115, 116, 117, 118]

    // MARK: - Assertions shared across cases

    private func userVersion(_ db: Database) async throws -> Int { try await db.currentUserVersion() }

    private func integrityOK(_ db: Database) async throws -> Bool {
        let rows = try await db.query("PRAGMA integrity_check;", [])
        return rows.first?.string(0) == "ok"
    }

    private func foreignKeyViolationCount(_ db: Database) async throws -> Int {
        try await db.query("PRAGMA foreign_key_check;", []).count
    }

    /// The distinguishing markers of the fully-applied latest schema.
    private func assertLatestSchemaMarkers(_ db: Database) async throws {
        let claimsCols = try await MigrationFixtureBuilder.columns(db, "claims")
        #expect(claimsCols.isSuperset(of: ["scope_kind", "scope_id"]), "v67 claims scope columns missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "evidence_block_objects"), "v66 ownership table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "claim_projection_progress"), "v65 progress table missing")
        let refCols = try await MigrationFixtureBuilder.columns(db, "claim_evidence_ref")
        #expect(refCols.contains("ordinal"), "v64 ordinal evidence identity missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "professional_issues"), "v68 issue table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "professional_tasks"), "v69 task table missing")
        let reviewCols = try await MigrationFixtureBuilder.columns(db, "professional_task_reviews")
        #expect(reviewCols.isSuperset(of: ["authority_kind", "rule_id", "rule_version"]),
                "v70 confirmation-authority columns missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "sensitive_scope_assignments"),
                "v71 sensitive_scope_assignments table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "sensitive_scope_reviews"),
                "v71 sensitive_scope_reviews table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "work_product_runs"),
                "v72 work_product_runs table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "email_participant_occurrences"),
                "v73 email_participant_occurrences table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "source_reliability_assessments"),
                "v74 source_reliability_assessments table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "workflow_provenance_snapshots"),
                "v77 workflow_provenance_snapshots table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "workflow_attachment_bindings"),
                "v77 workflow_attachment_bindings table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "workflow_automation_executions"),
                "v78 workflow_automation_executions table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "work_center_documents"),
                "v105 work_center_documents table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "work_center_counters"),
                "v105 work_center_counters table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "work_center_record_edits"),
                "v106 work_center_record_edits table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "conformance_assessments"),
                "v107 conformance_assessments table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "protocol_registry"),
                "v108 protocol_registry table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "protocol_review_records"),
                "v108 protocol_review_records table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "governance_events"),
                "v111 governance_events table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_method_runs"),
                "v113 case_method_runs table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_phase_artifacts"),
                "v115/v117 case_phase_artifacts table missing")
        // v117 — the phase-artifact ledger is case-bound: revision + scope
        // fingerprint columns must exist after a full migrate.
        let cpaCols = try await db.query("PRAGMA table_info(case_phase_artifacts);", [])
            .compactMap { $0.string(1) }
        #expect(cpaCols.contains("case_revision") && cpaCols.contains("scope_fingerprint"),
                "v117 case binding columns missing")
        // v116 resets pre-rule-v2 public links: after a full migrate, no row
        // may carry a public hash computed under the v114 payload-only rule.
        let v1Links = try await db.query(
            "SELECT COUNT(*) FROM audit_chain WHERE public_hash IS NOT NULL;", [])
        #expect((v1Links.first?.int(0) ?? -1) == 0, "v116 must reset v114-rule public links")
    }

    private func assertHealthyLatest(_ db: Database) async throws {
        #expect(try await userVersion(db) == SchemaMigrations.latestVersion)
        try await assertLatestSchemaMarkers(db)
        #expect(try await integrityOK(db), "PRAGMA integrity_check not ok")
        #expect(try await foreignKeyViolationCount(db) == 0, "PRAGMA foreign_key_check reported violations")
    }

    // MARK: - Fresh database

    @Test("The migration list is gap-free and a fresh database reaches the latest schema")
    func freshDatabaseReachesLatest() async throws {
        #expect(SchemaMigrations.migrationListIsConsistent)     // 1...latestVersion, gap-free
        #expect(SchemaMigrations.latestVersion == 224)          // v224 ai_page_readings (owner 2026-11-30: the AI reading of page images beside the Mac text; newest per page wins; removed with its document) · v223 answer_checks (owner 2026-11-30: the second AI check — independent reading, AI decision — beside a shipped answer; fixed, removed with its answer) · v222 key_rotations (sealed keyRotation) + audit_chain_keys (retired chain keys) + audit_chain rebuilt (ALCOA ALC-21) · v221 retention_rules (ALCOA ALC-20 retention register per table class; append-only; legal hold overrides) · v220 case_ai_rejected_writes (ALCOA ALC-18 refused AI writes with the checker's reason, append-only, erased with case/person) + conversations.retracted_at/by/reason (Ask transcripts retracted, not deleted) · v219 knowledge_objects.clean_cleaner_version + clean_sha256 + clean_content_versions (ALCOA ALC-17 versioned cleaned text; earlier kept by trigger) + export_certifications (certified copies, append-only, removed with the case) · v218 case_ai_run_exchanges (ALCOA ALC-14 AI reply bodies + tool calls/results per run, append-only, erased with case/person) · v217 recorded_tz + clock_source on custody_events/case_actions/case_ai_runs, clock_sessions, clock_events (sealed 'clockEvent'), trusted_timestamps (RFC 3161 tokens) — ALCOA ALC-12 · v216 case_access_events (ALCOA ALC-11 view log; append-only, removed with its case) + audit_chain rebuilt with the 'accessEvent' source · v215 audit_chain_tombstones + seal-tombstone triggers on the sealed tables + case_erasures.seal_tombstones_sha256 (ALCOA fix: a recorded erasure is not a broken chain) · v214 case_record_revisions.reason + ledger_revision_capture + revision-capture triggers (ALCOA ALC-10) · v213 outbound_log.model_served (ALCOA ALC-08 the model that answered each call) · v212 audit_chain rebuilt with the ALCOA ALC-07 sources (aiRecord, aiRun, aiDecision, outbound, sourceVersion, erasure, recordRevision) + append-only guards on custody_events, fact_reviews, outbound_log, source_versions + append_only_logs · v211 case_ai_records run/model requested+served/request SHA-256/prompt version/requester + case_ai_runs rebuilt with question/picture + case_ai_record_decisions (ALCOA ALC-02) · v210 audit_chain.key_id (ALCOA ALC-06 which key sealed each row; device-only secret or the ledger-derived key) · v209 case_ai_records + case_ai_picture_documents (AI-44/45 the AI's quote-checked case records and the case picture's per-document read state) · v208 source_piece_maps.record_digests + content_result_cache rebuilt for the mailMessage kind (PERF-35 kept mbox message decodes) · v207 case_team_swarm_optins + case_team_swarms + case_team_swarm_pieces (PERF-40 team swarm over the shared folder) · v206 source_piece_maps (PERF-35 piece map per big source version) · v205 content_result_cache + content_result_origins (PERF-34 content-addressed results) · v204 case_ai_part_replies (each finished part of an AI case read, so a retry re-reads only missing parts) · v203 dataset_transform_steps (saved data-set view steps) + extraction_telemetry_totals (extraction counters across launches) · v202 case_briefing_ai_suggestions (AI suggestions per case document set) + ai_batch_jobs (batch reads survive a quit) · v201 generic_facts.pack_id/pack_version (per-pack re-extraction) + typed_fields.repaired_value/repair_marker (OCR repair beside the raw value) + reference_shelf_folders/documents/passages/fts (the reference shelf, never archive evidence) · v200 answer_review_flags (an independent AI reading that differed marks a shipped answer Needs review; fixed) + entity_reconciliation_events (merge/split audit, append-only) · v199 knowledge_objects.clean_content (the reader's cleaned text) + ingest_shard_merges (memory-sized shard import runs, resumable merge) · v198 team work over a shared folder (case_intake_policies/items rebuilt with the teamSubmission channel, rows kept; case_team_links, case_team_requests, case_team_submissions + files, case_team_records with pending/confirmed/error, case_team_conflicts keeping both sides) · v197 case_ai_conflict_units (the kept parts of a stopped AI conflict look, per document set, so the next look resumes) · v196 case_document_attributions (who supplied a document, its claimed author and capture, append-only, apart from intake) + case_brief_handovers (which brief version was given to whom; fixed) · v195 case_ai_runs rebuilt with the methodReview task kind (rows, indexes and finished-run guard kept) + case_ai_method_reviews (what the app kept of an AI method review after checking it; fixed) · v194 case_derivation_inputs rebuilt with the new derived kinds (methodReview, inquiryLine, claimCheck, request, actionResult; rows, indexes and guard kept) + case_claim_checks (Check this claim receipts, append-only) · v193 lines of inquiry (case_inquiry_lines beside an explanation: predictions, discriminator, assumptions, originating methods; case_inquiry_decisions append-only pursued/deferred/rejected/merged/reopened with reason and evidence fingerprint) · v192 AI conflict scaffolding case_conflict_details (open conflict kind, who found it, every side, the AI's explanation labelled; case-existence key) · v191 SEC-07 case_document_outputs.file_path (where an export was written, listed by an erasure) + case_cross_references_fixed lets a case erasure blank references to the erased case · v190 smart-map S15 case-existence and same-case endpoint triggers on the v171–v176 tables and v183 history references (one permitted cross-case route: case_cross_references) + case_automation_outbox.unapplied_task_id (work refused at apply) · v189 smart-map S14 who built each findings run (investigation_findings_builds, fixed) + findings approval review kind (independent / self / not recorded) · v188 smart-map S12 carried records (job rows to money/questions, exchange imports: stable origin → target, dedupe unless distinct), supplied summaries of unread originals (withdraw-only), exchange import receipts (fixed) · v187 smart-map S11 output manifests (revision fence, selection, counts, pinned revisions) + approval on case_document_outputs, case_output_approvals (one kind at one revision fence; withdraw-only), case_closure_records (waived work, disposition + authoriser, closure checkpoint; fixed), ledger_restores (restores with signature state and paused automation / hand-overs) · v186 smart-map S10 AI runs (provenance: task, mode, policy version, provider/model + answering model, person, document set, exact input versions, coverage, app-run tool receipts, usage, scoped cache key, state; finished runs fixed) + AI proposals (never findings: cited-or-hypothesis grounding, uncertainty, structural vs interpretive vs decision-only, state, applied effect) · v185 smart-map S9 local actors (names, identity columns empty until ARCH-08), per-case access grants (owner/investigator/reviewer/contributor/viewer, revoke-only, access generation), erasure generations + content-free tombstones of erased synchronised user-layer rows (AFTER DELETE triggers during an erasure) · v184 smart-map S8 action contract type/trigger/helpers/capability/required-for-parent/closure criteria/override/state reason/supersession, action result revisions + reviews of an exact revision + returned branches, routing decisions, closure exceptions, deadline bases, idempotent template applications, reopen proposals, review-batch QC kind, automation policies (manual/suggest/execute), durable automation outbox, usage against budgets, external recipients + effects, compensations, automation receipt attempts · v183 smart-map S7 money accounts, account holder/owner/controller assertions, statements, money records (classified, exact, amended, disputed), identity confirm/split decisions, conversion rates, gap proposals, chosen overlap identifiers, history sources, cross-case references, review-of links, review findings · v182 smart-map S6 per-person seen positions, change acknowledgements, derivation inputs, impact notifications + reconciliation checkpoints, late contributions to closed cases, automated-result applications, person roles, sourced person attributes, location observations, interview questions/responses, versioned same-person assessments, work assignments, team memberships, profile restrictions, investigator capabilities + availability · v181 smart-map S5 attributions, evidence relation (qualifies / relevance not assessed), qualifies map links, source-dependence reviews, explained/unresolved review decisions with passages, conflict follow-ups, decision inputs, proposal decisions, typed time assertions + interpretations, journal date range/qualifier/time zone, action attribution + device order, audit sources for map links, review decisions and outputs · v180 smart-map S4 work links (request, compares), report sections, point proposals, point uses, report comparisons + review flags, supplied artifacts, saved-search rerun policy, saved relationship patterns · v179 smart-map S3 link certainty/validity/revision, case-person identity decisions, case briefs (versioned), brief relevance, briefings + items · v178 smart-map S2 intake + exact sources · v177 case_frame_members (investigator-placed frame membership), case_actors (stable actor ids; legacy names backfilled, never authenticated), case_reports.received_at/received_text, case_action_contracts.submitted_by/submitted_at, link/work-link/contract indexes (smart-map M0) · v176 recursive frames (case_map_layout keyed by frame), case_reports + case_report_points + case_report_qualifications, case_work_links, case_action_contracts (smart-map M1) · v175 case_journal.date_precision + date_text (TIME-02: a date-only entry is not an exact midnight) · v174 conversations.case_id (Ask conversations bound to their case, LS24) · v173 case history + changes (case_history_install baseline, case_record_revisions append-only before/after, case_change_seen per-case seen position, case_checkpoints immutable recorded map states, ledger_person_erase marker) · v172 case_saved_searches (live saved case searches + frozen result receipts, receipt update-guard) · v171 case map (case_map_views saved views, case_map_layout positions + pins, case_map_links typed investigator links, withdraw-only) · v170 investigation_review_decisions (append-only confirm/dismiss/defer with reason + source versions), evidence requests rebuilt (partial/refused/unobtainable, custodian, period, due, allegation/question) + request items, receipts and append-only events · v169 case_fact_attestations (a person's verified mark on a chronology entry, append-only) · v168 verified evidence states, handoff citations/review/digest, ach citation state, case_document_outputs · v167 passage-level case evidence (quote/block/object/origin), allegation response + exception, case_report_items · v166 ACH unassessed cells + ach_evidence.citation_json · v165 job_result_exports · v164 case/person erasure (case_erasures, ledger_case_erase) · v163 job_results · v162 legacy-store clearing by erasure · v161 full-erase marker (append-only guards stand aside) · v160 studio_erasures + governed content clearing · v159 studio_legacy_blobs + studio_legacy_outcomes · v158 studio_records (+revisions, exports, legacy imports, quarantine) · v157 case history update-guards · v156 case_statement_addenda · v155 schema_conformance_marks · v154 hypothesis decisions + evidence assessments · v153 case_actions append-only + seal boundary · v152 A-6 ACH matrices in the ledger (ach_analyses/hypotheses/evidence/cells/legacy_imports) · v151 case file (Investigations Made Easy) · v150 X-5 sync bookkeeping + user-layer change triggers · v149 X-3 pdf_marks · v148 X-1 document_vectors · v147 X-2 user_groups/user_group_members · v146 N-9 note_links · v145 annotations/near-dup/holds/bates/smart collections/rules · v144 plan tables · v143 outbound_log · v142 user tags · v141 F15 lineage lane + chunks.derivation_digest · v140 F04 stream_cursors · v139 F01 stream_record_outcomes · v138 F16 chunks.superseded_by_run · v137 F15 evidence_revisions + triggers · v136 F03 source_versions.acquisition_limitation · v135 F16 evidence_blocks.superseded_by_run · v134 F15 readiness evidence_fingerprint · v133 L1 chunk_blocks lineage · v126 TT document_terms · v127 P4-U1 story second door · v128 G2 durable conversation reopening (conversation_turns.answer_ledger_id) · v129 C-4/OCR generic_facts.derivation · v130 P1.2 derivation_failures · v131 P1.3 knowledge_objects.derivation_complete · v132 P3.3 induced_schema_attempts
        let db = try await MigrationFixtureBuilder.database(atVersion: 0)   // unmigrated
        #expect(try await userVersion(db) == 0)
        try await SchemaMigrations.migrate(db)                  // full migrate
        try await assertHealthyLatest(db)
    }

    // MARK: - Each milestone → latest, with preservation + reopen

    @Test("Every representative milestone version migrates to latest, preserving seeded rows",
          arguments: MigrationMatrixTests.milestones)
    func milestoneMigratesToLatest(_ version: Int) async throws {
        let url = MigrationFixtureBuilder.newTemporaryURL()
        let db = try await MigrationFixtureBuilder.database(atVersion: version, at: url)
        #expect(try await userVersion(db) == version)

        // Seed version-valid preservation rows (era-safe: only tables/columns that exist at `version`).
        let snap = try await MigrationFixtureBuilder.seedPreservationRows(into: db, forVersion: version)

        // Migrate to the latest schema.
        try await SchemaMigrations.migrate(db)
        try await assertHealthyLatest(db)

        // Every seeded row survived (counts unchanged).
        let failures = try await snap.failures(in: db)
        #expect(failures.isEmpty, "preservation failures after migrate: \(failures)")

        // Reopen the SAME file with a fresh Database instance and re-verify (durability).
        let reopened = try MigrationFixtureBuilder.reopen(at: url)
        #expect(try await userVersion(reopened) == SchemaMigrations.latestVersion)
        let failuresAfterReopen = try await snap.failures(in: reopened)
        #expect(failuresAfterReopen.isEmpty, "preservation failures after reopen: \(failuresAfterReopen)")
    }

    /// TWELFTH AUDIT P0 — the exact defect: a real v116 database must
    /// actually RECEIVE the case-binding rebuild (the stale-counter
    /// self-heal used to stamp v117 without running it, because the
    /// sentinel had no post-v106 markers). Unbound v115-shape rows are
    /// dropped; the bound shape + constraints exist after reopening.
    @Test("A real v116 database receives the case-binding rebuild; unbound rows are dropped")
    func v116ReceivesCaseBindingRebuild() async throws {
        let url = MigrationFixtureBuilder.newTemporaryURL()
        let db = try await MigrationFixtureBuilder.database(atVersion: 116, at: url)
        // v115 unbound shape at this point — seed an unbound row.
        try await db.exec("""
        INSERT INTO case_phase_artifacts (id, case_id, phase_kind, artifact_id, detail, created_at)
        VALUES (?, ?, 'ask', ?, 'question=dead', 1.0);
        """, [.uuid(UUID()), .uuid(UUID()), .uuid(UUID())])
        try await SchemaMigrations.migrate(db)
        try await assertHealthyLatest(db)
        // The unbound row is GONE and the bound shape + constraints exist.
        let reopened = try MigrationFixtureBuilder.reopen(at: url)
        #expect(try await userVersion(reopened) == SchemaMigrations.latestVersion)
        let count = try await reopened.query("SELECT COUNT(*) FROM case_phase_artifacts;", []).first?.int(0)
        #expect(count == 0, "pre-binding rows cannot be trusted retroactively — they must be dropped")
        let sql = try await reopened.query(
            "SELECT sql FROM sqlite_master WHERE type='table' AND name='case_phase_artifacts';", [])
            .first?.string(0) ?? ""
        #expect(sql.contains("UNIQUE(phase_kind, artifact_id)"))
        #expect(sql.contains("REFERENCES investigation_cases(id)"))
        #expect(sql.contains("scope_fingerprint"))
    }

    /// TWELFTH AUDIT P0 — field recovery: a database WRONGLY stamped v117
    /// by the old sentinel (schema still v116-shaped) must be repaired by
    /// v118's fail-closed rebuild, not skipped again.
    @Test("A database wrongly stamped v117 by the stale sentinel is repaired by v118")
    func wronglyStampedV117Recovers() async throws {
        let url = MigrationFixtureBuilder.newTemporaryURL()
        let db = try await MigrationFixtureBuilder.database(atVersion: 116, at: url)
        try await db.setUserVersion(117)   // the field state the old sentinel produced
        try await SchemaMigrations.migrate(db)
        try await assertHealthyLatest(db)
        let cols = try await db.query("PRAGMA table_info(case_phase_artifacts);", [])
            .compactMap { $0.string(1) }
        #expect(cols.contains("case_revision") && cols.contains("scope_fingerprint"),
                "v118 must rebuild the bound shape even when v117 was skipped")
    }

    // MARK: - Repeated migration is idempotent + non-destructive

    @Test("Migrating an already-current database repeatedly is stable (no dup / regression / loss)")
    func repeatedMigrationIsStable() async throws {
        let url = MigrationFixtureBuilder.newTemporaryURL()
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion, at: url)
        let snap = try await MigrationFixtureBuilder.seedPreservationRows(into: db, forVersion: SchemaMigrations.latestVersion)

        for _ in 0..<3 {
            let d = try MigrationFixtureBuilder.reopen(at: url)
            try await SchemaMigrations.migrate(d)
            #expect(try await userVersion(d) == SchemaMigrations.latestVersion)   // never regresses
        }
        // No duplication / no loss: every seeded row is still present exactly once.
        let final = try MigrationFixtureBuilder.reopen(at: url)
        let failures = try await snap.failures(in: final)
        #expect(failures.isEmpty, "repeated migration changed row counts: \(failures)")
        try await assertHealthyLatest(final)
    }

    // MARK: - Stale user_version self-heals (non-destructive)

    @Test("A stale user_version counter self-heals to latest without destructive replay")
    func staleUserVersionSelfHeals() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let snap = try await MigrationFixtureBuilder.seedPreservationRows(into: db, forVersion: SchemaMigrations.latestVersion)

        // Full v67 schema present, but the counter is stuck early (the observed field condition).
        try await db.setUserVersion(2)
        #expect(try await userVersion(db) == 2)

        try await SchemaMigrations.migrate(db)                  // self-heal path

        #expect(try await userVersion(db) == SchemaMigrations.latestVersion)   // healed
        try await assertLatestSchemaMarkers(db)
        let failures = try await snap.failures(in: db)          // rows retained, not re-applied
        #expect(failures.isEmpty, "self-heal altered seeded rows: \(failures)")
    }

    // MARK: - Previous version (v66 → v67): additive nullable scope, nothing invented

    @Test("v66→v67 preserves an existing Claim + evidence/review/usage and adds NULL scope columns")
    func v66ToV67AddsNullScope() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 66)
        #expect(try await userVersion(db) == 66)
        // At v66 the claims table has no scope columns; the seed is a plain (conceptually entity-
        // scoped) claim + its evidence ref + review + usage.
        let snap = try await MigrationFixtureBuilder.seedPreservationRows(into: db, forVersion: 66)
        #expect(try await MigrationFixtureBuilder.columns(db, "claims").isDisjoint(with: ["scope_kind", "scope_id"]))

        try await SchemaMigrations.migrate(db)                  // 66 → 67

        try await assertHealthyLatest(db)
        // Claim + evidence + review + usage all unchanged.
        let failures = try await snap.failures(in: db)
        #expect(failures.isEmpty, "v66→v67 lost a preserved row: \(failures)")
        // Scope columns now exist AND the migrated claim's scope is NULL (migration invents nothing).
        let cols = try await MigrationFixtureBuilder.columns(db, "claims")
        #expect(cols.isSuperset(of: ["scope_kind", "scope_id"]))
        let scoped = try await db.query("SELECT COUNT(*) FROM claims WHERE scope_kind IS NOT NULL OR scope_id IS NOT NULL;", [])
        #expect(Int(scoped.first?.int(0) ?? -1) == 0, "migration invented a scope value")
    }
}
