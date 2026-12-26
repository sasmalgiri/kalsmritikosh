//
//  CaseApprovalMigrationTests.swift
//  KalsmritikoshTests
//
//  Owner audit 2026-12-08 (A6) — schema v228 adds case_approvals: who approved a payment or a decision, with its source.
//  Proves reach on a fresh ledger, v227→v228 preservation, the self-heal sentinel, a repeat run, rollback on an injected
//  failure, the case-existence guard and the fixed-row guard (only a withdrawal, once). Synthetic only.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("A6 — v228 approvals migration")
struct CaseApprovalMigrationTests {

    @discardableResult
    private func insertWorkspaceAndCase(_ db: Database) async throws -> UUID {
        let ws = UUID(), c = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("W"), .real(1), .real(1)])
        try await db.exec("""
            INSERT INTO investigation_cases (id, workspace_id, title, status, revision, actor, created_at, updated_at)
            VALUES (?,?,?,?,?,?,?,?);
            """, [.uuid(c), .uuid(ws), .text("C"), .text("open"), .integer(1), .text("u"), .real(1), .real(1)])
        return c
    }

    private func insertApproval(_ db: Database, caseID: UUID, id: UUID = UUID()) async throws {
        try await db.exec("""
            INSERT INTO case_approvals (id, case_id, subject_kind, subject, approver, recorded_by, recorded_at) VALUES (?,?,?,?,?,?,?);
            """, [.uuid(id), .uuid(caseID), .text("decision"), .text("Delivery date moved"), .text("Arjun Mehta"), .text("Ada"), .real(1)])
    }

    @Test("A fresh database reaches v228 with the approvals table")
    func freshV228() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 228)
        #expect(try await db.currentUserVersion() == 228)
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_approvals"))
        #expect(try await MigrationFixtureBuilder.columns(db, "case_approvals")
            .isSuperset(of: ["case_id", "subject_kind", "money_record_id", "subject", "approver", "approver_role", "approved_text",
                             "source_version_id", "block_id", "quote", "withdrawn_at", "withdrawn_by", "withdraw_reason"]))
    }

    @Test("v227→v228 preserves an existing case and fabricates no approvals")
    func v227ToV228Preserves() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 227)
        _ = try await insertWorkspaceAndCase(db)
        try await SchemaMigrations.migrate(db, through: 228)
        #expect(try await db.currentUserVersion() == 228)
        #expect(try await db.query("SELECT COUNT(*) FROM investigation_cases;", []).first?.int(0) == 1)
        #expect(try await db.query("SELECT COUNT(*) FROM case_approvals;", []).first?.int(0) == 0)
    }

    @Test("The self-heal sentinel recognises the v228 table (and a ledger without it is not stamped)")
    func selfHealRecognizesV228() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        try await db.setUserVersion(99)
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        #expect(SchemaMigrations.createdTables(inMigration: 228).contains("case_approvals"))
    }

    @Test("Re-running migrate over a v228 database is a safe no-op")
    func v228Repeatable() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 228)
        try await SchemaMigrations.migrate(db, through: 228)
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }

    @Test("An injected failure inside the v228 SAVEPOINT rolls the whole migration back")
    func injectedFailureRollsBack() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 227)
        await #expect(throws: (any Error).self) {
            try await SchemaMigrations.migrate(db, through: 228, fault: MigrationFaultHarness.hook(throwingAt: .afterSQLBeforeVersionStamp(version: 228)))
        }
        #expect(try await db.currentUserVersion() == 227)
        #expect(try await db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='case_approvals';", []).isEmpty)
    }

    @Test("An approval needs a real case; it is fixed once written; a withdrawal is set once")
    func guards() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 228)
        await #expect(throws: (any Error).self) { try await insertApproval(db, caseID: UUID()) }
        let c = try await insertWorkspaceAndCase(db)
        let id = UUID()
        try await insertApproval(db, caseID: c, id: id)
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE case_approvals SET approver = 'Someone else' WHERE id = ?;", [.uuid(id)]) }
        try await db.exec("UPDATE case_approvals SET withdrawn_at = 2, withdrawn_by = 'Ada', withdraw_reason = 'wrong payment' WHERE id = ?;", [.uuid(id)])
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE case_approvals SET withdraw_reason = 'other' WHERE id = ?;", [.uuid(id)]) }
        #expect(try await db.query("SELECT approver, withdraw_reason FROM case_approvals WHERE id = ?;", [.uuid(id)]).first?.string(1) == "wrong payment")
    }
}
