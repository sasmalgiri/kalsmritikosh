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
        // v229 (map story P4) — hand-drawn links keep their passage; dismissed automatic lines are kept.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_map_link_dismissals"), "v229 case_map_link_dismissals table missing")
        #expect(try await MigrationFixtureBuilder.columns(db, "case_map_links").isSuperset(of: ["source_version_id", "object_id", "block_id", "quote", "label"]),
                "v229 case_map_links passage columns missing")
        // v230 (map story P8) — the family tree's lines may be drawn by hand.
        let linksSQL = try await db.query("SELECT sql FROM sqlite_master WHERE type='table' AND name='case_map_links';", []).first?.string(0) ?? ""
        #expect(linksSQL.contains("'parentOf'") && linksSQL.contains("'spouseOf'"), "v230 case_map_links family types missing")
        // v231 (map history) — the layout log, the version chain, the new chain sources and the chain's own guards.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_map_layout_events"), "v231 case_map_layout_events table missing")
        #expect(try await MigrationFixtureBuilder.columns(db, "case_checkpoints").isSuperset(of: ["parent_id", "trigger_json", "version_digest", "layout_mark"]),
                "v231 case_checkpoints version columns missing")
        let chainSQL = try await db.query("SELECT sql FROM sqlite_master WHERE type='table' AND name='audit_chain';", []).first?.string(0) ?? ""
        #expect(chainSQL.contains("'mapVersion'") && chainSQL.contains("'autofillRun'"), "v231 audit_chain sources missing")
        #expect(try await db.query("SELECT 1 FROM sqlite_master WHERE type='trigger' AND name IN ('audit_chain_fixed','audit_chain_kept');", []).count == 2,
                "v231 audit_chain guards missing")
        // v232 (case workflow) — the person's templates (versions, states), a case's template uses and task order, the new chain source.
        for t in ["workflow_templates", "workflow_template_states", "case_workflow_template_uses", "case_task_order"] {
            #expect(try await MigrationFixtureBuilder.tableExists(db, t), "v232 \(t) table missing")
        }
        #expect(chainSQL.contains("'workflowTemplate'"), "v232 audit_chain source missing")
        // v233 (CS1) — runs pinned to a definition revision, steps known by operation id, optional case binding.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "work_center_run_steps"), "v233 work_center_run_steps table missing")
        #expect(try await MigrationFixtureBuilder.columns(db, "work_center_documents").isSuperset(of:
                    ["def_revision", "operation_id", "case_id", "case_context_revision", "continues_run_id"]),
                "v233 work_center_documents binding columns missing")
        // v234 (CS2) — each case's professional context, append-only revisions; the new chain source.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_context_revisions"), "v234 case_context_revisions table missing")
        #expect(chainSQL.contains("'caseContext'"), "v234 audit_chain source missing")
        // v235 (CS4) — procedure-pack records and the three kinds of date.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_procedure_records"), "v235 case_procedure_records table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_procedure_dates"), "v235 case_procedure_dates table missing")
        // v236 (iOS C03) — the case's disclosure history.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_disclosure_events"), "v236 case_disclosure_events table missing")
        // v237 (evidence reading W2) — approved transcriptions: raw readings, occurrences, revisions, decisions, rebuild work, legacy marks.
        for t in ["transcription_raw_readings", "transcription_occurrences", "transcription_revisions", "transcription_decisions",
                  "transcription_rebuild_work", "transcription_legacy_readings"] {
            #expect(try await MigrationFixtureBuilder.tableExists(db, t), "v237 \(t) table missing")
        }
        // v238 (evidence reading W7) — a held page's outcome: no readable text, or a better copy requested.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "transcription_page_outcomes"), "v238 transcription_page_outcomes table missing")
        // v239 (format coverage D4) — the CJK character-pair search index over chunks.
        #expect(try await MigrationFixtureBuilder.tableExists(db, "chunks_cjk_fts"), "v239 chunks_cjk_fts index missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "machine_reading_kinds"), "v240 machine_reading_kinds table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_reading_policies"), "v240 case_reading_policies table missing")
        #expect(try await MigrationFixtureBuilder.tableExists(db, "machine_reading_checks"), "v241 machine_reading_checks exists")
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
        #expect(SchemaMigrations.latestVersion == 241)          // v241 machine_reading_checks (A4); v240 machine_reading_kinds + case_reading_policies (release list A3, 2026-12-21: the AI's printed/handwritten judgement of a page; a case's "Check every machine reading" switch, append-only) · v239 chunks_cjk_fts (format coverage D4, 2026-12-21: CJK words inside a sentence are found — character pairs, trigger-kept) · v238 transcription_page_outcomes (evidence reading W7, 2026-12-20: a held page's outcome — no readable text, or a better copy requested with its evidence request) · v237 transcription review (evidence reading W2, 2026-12-18: raw readings, occurrences, immutable revisions, append-only decisions, current-approval pointer, rebuild work, legacy marks) · v236 case_disclosure_events (iOS C03, 2026-12-13: a case package's disclosure history — prepared before it is made available, then exported or failed, sent, received; one stable issue id; append-only, sealed under caseAction) · v235 case_procedure_records + case_procedure_dates (CS4, 2026-12-10: procedure-pack records; supplied / calculated / confirmed dates kept apart)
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

    @Test("A mixed ledger (real schema v106 plus v115's table already there, counter at v146) recovers to the latest")
    func mixedSchemaRecovers() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 106)
        try await db.exec(try #require(SchemaMigrations.migrationSQL(for: 115)))
        try await db.setUserVersion(146)
        try await SchemaMigrations.migrate(db)
        #expect(try await userVersion(db) == SchemaMigrations.latestVersion)
        try await assertLatestSchemaMarkers(db)
    }

    @Test("A ledger stamped v146 whose real schema stopped at v106 (a table v107 creates and v110 rebuilds is missing) migrates from v106")
    func counterAheadAcrossARebuild() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 106)
        try await db.setUserVersion(146)
        #expect(try await SchemaMigrations.appliedVersionBySchema(db, claimed: 146) == 106)
        try await SchemaMigrations.migrate(db)
        #expect(try await userVersion(db) == SchemaMigrations.latestVersion)
        try await assertLatestSchemaMarkers(db)
    }

    @Test("A ledger stamped v156 whose real schema stopped at v110 (the owner's ledger: v111's tables missing) migrates from v110 to the latest")
    func counterAheadOfSchemaReplays() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 110)
        try await db.setUserVersion(156)
        #expect(try await SchemaMigrations.appliedVersionBySchema(db, claimed: 156) == 110)
        try await SchemaMigrations.migrate(db)
        #expect(try await userVersion(db) == SchemaMigrations.latestVersion)
        #expect(!(try await db.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'governance_events';", [])).isEmpty)
        try await assertLatestSchemaMarkers(db)
    }

    @Test("A ledger whose counter is past v114 but whose audit_chain lacks v114's columns (the owner's ledger, 2026-12-07) upgrades: the missing columns are added before v157 copies them")
    func skippedColumnsRepairedBeforeRebuild() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 156)
        try await db.exec("ALTER TABLE audit_chain DROP COLUMN public_hash;")
        try await db.exec("ALTER TABLE audit_chain DROP COLUMN public_prev;")
        #expect(try await MigrationFixtureBuilder.columns(db, "audit_chain").isDisjoint(with: ["public_prev", "public_hash"]))
        try await SchemaMigrations.migrate(db)
        #expect(try await userVersion(db) == SchemaMigrations.latestVersion)
        #expect(try await MigrationFixtureBuilder.columns(db, "audit_chain").isSuperset(of: ["public_prev", "public_hash"]))
        try await assertLatestSchemaMarkers(db)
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
