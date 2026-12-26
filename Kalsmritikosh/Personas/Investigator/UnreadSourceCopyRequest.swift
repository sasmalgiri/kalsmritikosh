//
//  UnreadSourceCopyRequest.swift
//  Kalsmritikosh
//
//  Format coverage D5 / D13 (2026-12-21) — "Request a copy" from Sources ▸ Needs attention: a file that cannot be read
//  (password-protected in a way the app cannot open, damaged, empty, a kind the app does not read, or a protected file
//  inside an archive) becomes an evidence request in each open case that holds it, through the same request plumbing
//  "Request a better copy" uses in scan review (InvestigationAnalysisRepository). The original is kept unchanged; when the
//  copy arrives it is added like any document.
//

import Foundation
import os

public nonisolated struct UnreadSourceCopyRequest: Sendable {
    private let database: Database
    public init(database: Database) { self.database = database }

    /// The open cases that hold `sourceVersionID`: decided or offered for the case, in the case's workspace, or inside an
    /// archive that is.
    public func openCases(holding sourceVersionID: UUID) async throws -> [(id: UUID, title: String)] {
        try await database.query("""
            SELECT c.id, c.title FROM investigation_cases c
             WHERE c.status <> 'closed' AND (
                   upper(c.id) IN (SELECT upper(case_id) FROM case_intake_items WHERE upper(source_version_id) = upper(?1))
                OR upper(c.workspace_id) IN (
                   SELECT upper(ws.workspace_id) FROM workspace_sources ws JOIN source_versions sv
                       ON upper(sv.logical_source_id) = upper(ws.file_id)
                    WHERE upper(sv.id) = upper(?1)
                       OR upper(sv.id) IN (SELECT upper(parent_source_version_id) FROM container_members
                                            WHERE upper(child_source_version_id) = upper(?1))))
             ORDER BY c.created_at;
            """, [.uuid(sourceVersionID)]).compactMap { r in r.uuid(0).map { ($0, r.string(1) ?? "") } }
    }

    /// The prefilled request text for a file and why it could not be read (plain words).
    public static func description(filename: String, reason: String) -> String {
        String(localized: "Please supply a readable copy of “\(filename)”: \(reason). The copy we hold is kept unchanged.",
               bundle: L10n.bundle,
               comment: "Text of an evidence request made from Sources ▸ Needs attention. First argument: the file name. Second: why it could not be read, in plain words (for example: the file is damaged).")
    }

    /// Make the request in every open case that holds the version. Returns the cases it was made in (none: the file is in
    /// no open case — nothing is written).
    @discardableResult
    public func request(sourceVersionID: UUID, filename: String, reason: String, actor: String, at date: Date = Date()) async throws -> [UUID] {
        let cases = try await openCases(holding: sourceVersionID)
        guard !cases.isEmpty else { return [] }
        let analysis = InvestigationAnalysisRepository(database: database)
        var made: [UUID] = []
        for c in cases {
            do {
                _ = try await analysis.createRequest(
                    caseID: c.id,
                    details: EvidenceRequestDetails(description: Self.description(filename: filename, reason: reason),
                                                    items: [EvidenceRequestItemSpec(label: filename)]),
                    actor: actor, at: date)
                made.append(c.id)
            } catch {
                KalsmritikoshLog.app.error("Copy request not made in a case: \(String(describing: error), privacy: .public)")
                throw error
            }
        }
        return made
    }
}
