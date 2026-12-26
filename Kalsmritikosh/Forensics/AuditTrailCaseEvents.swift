//
//  AuditTrailCaseEvents.swift
//  Kalsmritikosh
//
//  Map history (owner 2026-12-10: "also check if audit trail is working or not") — what the Audit screen lists besides custody
//  events and fact reviews: the case log (every case's actions) and the case maps' own events — links drawn and withdrawn,
//  cards moved (one entry per gesture), automatic lines dismissed or shown again, versions recorded. Read-only, newest first,
//  each with its case's title. A part that cannot be read is named, never shown as empty.
//

import Foundation
import os

public nonisolated enum AuditTrailCaseEvents {
    public struct Entry: Identifiable, Sendable, Equatable {
        public enum Kind: String, Sendable { case caseAction, linkDrawn, linkWithdrawn, cardsMoved, lineDismissed, versionRecorded }
        public let id: String
        public let kind: Kind
        public let date: Date
        public let actor: String
        public let title: String
        public let detail: String?
        public let caseTitle: String?
    }

    /// The newest `limit` entries of each part, merged newest first; and the parts that could not be read.
    public static func recent(_ database: Database, limit: Int = 300) async -> (entries: [Entry], problems: [String]) {
        var out: [Entry] = []
        var problems: [String] = []
        func part(_ name: String, _ body: () async throws -> [Entry]) async {
            do { let got = try await body(); out += got } catch {
                KalsmritikoshLog.app.error("Audit: \(name, privacy: .public) unreadable: \(error.localizedDescription, privacy: .public)")
                problems.append("\(name) could not be read (\(error.localizedDescription))")
            }
        }
        let n = SQLValue.integer(Int64(limit))
        let caseTitle = "(SELECT title FROM investigation_cases c WHERE c.id IN (x.case_id, upper(x.case_id), lower(x.case_id)))"
        await part("The case log") {
            try await database.query("""
                SELECT x.id, x.action, x.actor, x.at, x.detail, \(caseTitle) FROM case_actions x ORDER BY x.at DESC LIMIT ?;
                """, [n]).compactMap { r in
                guard let id = r.string(0), let at = r.date(3) else { return nil }
                return Entry(id: "action:" + id, kind: .caseAction, date: at, actor: r.string(2) ?? "", title: CaseActionWords.title(r.string(1) ?? ""),
                             detail: r.string(4).map { String($0.prefix(200)) }, caseTitle: r.string(5))
            }
        }
        await part("Map links") {
            var list: [Entry] = []
            for r in try await database.query("""
                SELECT x.id, x.link_type, x.created_by, x.created_at, x.withdrawn_by, x.withdrawn_at, x.withdrawn_reason, \(caseTitle)
                FROM case_map_links x ORDER BY max(x.created_at, coalesce(x.withdrawn_at, 0)) DESC LIMIT ?;
                """, [n]) {
                guard let id = r.string(0), let at = r.date(3) else { continue }
                let type = r.string(1).flatMap(CaseMapLinkType.init(rawValue:))?.label ?? (r.string(1) ?? "link")
                list.append(Entry(id: "link:" + id, kind: .linkDrawn, date: at, actor: r.string(2) ?? "", title: "Map link drawn: \(type)", detail: nil, caseTitle: r.string(7)))
                if let w = r.date(5) {
                    list.append(Entry(id: "linkwd:" + id, kind: .linkWithdrawn, date: w, actor: r.string(4) ?? "", title: "Map link withdrawn: \(type)",
                                      detail: r.string(6), caseTitle: r.string(7)))
                }
            }
            return list
        }
        await part("Card moves") {
            guard !(try await database.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'case_map_layout_events';", []).isEmpty) else { return [] }
            return try await database.query("""
                SELECT x.batch_id, x.kind, x.recorded_by, MAX(x.recorded_at), COUNT(*), \(caseTitle) FROM case_map_layout_events x
                GROUP BY x.batch_id, x.kind, x.recorded_by ORDER BY 4 DESC LIMIT ?;
                """, [n]).compactMap { r in
                guard let b = r.string(0), let at = r.date(3), let kind = r.string(1).flatMap(CaseMapLayoutChange.init(rawValue:)) else { return nil }
                let count = Int(r.int(4) ?? 0)
                return Entry(id: "layout:\(b):\(kind.rawValue)", kind: .cardsMoved, date: at, actor: r.string(2) ?? "",
                             title: "\(count) card\(count == 1 ? "" : "s") \(kind.label)", detail: "Only places on the map; no record changed.", caseTitle: r.string(5))
            }
        }
        await part("Dismissed lines") {
            guard !(try await database.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'case_map_link_dismissals';", []).isEmpty) else { return [] }
            return try await database.query("""
                SELECT x.id, x.action, x.described, x.reason, x.recorded_by, x.recorded_at, \(caseTitle) FROM case_map_link_dismissals x ORDER BY x.recorded_at DESC LIMIT ?;
                """, [n]).compactMap { r in
                guard let id = r.string(0), let at = r.date(5) else { return nil }
                return Entry(id: "dismissal:" + id, kind: .lineDismissed, date: at, actor: r.string(4) ?? "",
                             title: r.string(1) == "restored" ? "Automatic line shown again" : "Automatic line dismissed",
                             detail: [r.string(2), r.string(3)].compactMap { $0 }.joined(separator: " — "), caseTitle: r.string(6))
            }
        }
        await part("Map versions") {
            try await database.query("""
                SELECT x.id, x.kind, x.name, x.recorded_by, x.recorded_at, \(caseTitle) FROM case_checkpoints x ORDER BY x.recorded_at DESC LIMIT ?;
                """, [n]).compactMap { r in
                guard let id = r.string(0), let at = r.date(4) else { return nil }
                let kind = r.string(1).flatMap(CaseCheckpointKind.init(rawValue:))?.label ?? "Version"
                return Entry(id: "version:" + id, kind: .versionRecorded, date: at, actor: r.string(3) ?? "",
                             title: "Map version recorded (\(kind.lowercased()))", detail: r.string(2), caseTitle: r.string(5))
            }
        }
        return (out.sorted { $0.date > $1.date }, problems)
    }

    /// The cases the per-case check can choose from (id, title), newest first.
    public static func cases(_ database: Database) async throws -> [(id: UUID, title: String)] {
        try await database.query("SELECT id, title FROM investigation_cases ORDER BY created_at DESC;", []).compactMap { r in
            guard let id = r.uuid(0) else { return nil }
            return (id, r.string(1) ?? "Untitled case")
        }
    }

    /// The hypothesis ids of a case (their decisions name the hypothesis, not the case).
    public static func hypotheses(_ database: Database, caseID: UUID) async throws -> Set<String> {
        Set(try await database.query("SELECT id FROM investigation_hypotheses WHERE case_id = ?;", [.uuid(caseID)]).compactMap { $0.string(0)?.lowercased() })
    }
}

/// A case-log action's name in words ("allegationDecided" → "Allegation decided").
public nonisolated enum CaseActionWords {
    public static func title(_ action: String) -> String {
        guard !action.isEmpty, action.range(of: " ") == nil else { return action }
        var words: [String] = []
        var current = ""
        for ch in action {
            if ch.isUppercase, !current.isEmpty { words.append(current); current = "" }
            current.append(ch)
        }
        if !current.isEmpty { words.append(current) }
        let s = words.joined(separator: " ").lowercased()
        return s.prefix(1).uppercased() + String(s.dropFirst())
    }
}
