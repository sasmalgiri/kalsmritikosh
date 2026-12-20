//
//  ContainerReadingSummary.swift
//  Kalsmritikosh
//
//  Format coverage D6 / D13 (2026-12-21) — what became of the files inside an archive (a ZIP, a 7z, nested ones), from
//  the container dispositions the expansion recorded (container_members). The archive itself holds no pages, so its
//  import receipt said "unreadable — no text was read" although every member was read, and a password-protected member
//  was recorded (disposition `encrypted`) but no person was told. This summary is what the receipt, the case list and
//  Sources ▸ Needs attention say instead: n read, n not read, n password-protected, by name. Reads only.
//

import Foundation
import os

public nonisolated struct ContainerReadingSummary: Sendable, Equatable {
    /// Files inside that were read (text stored for them).
    public var read = 0
    /// Files inside that were not read (by name): taken out but with no text, or not taken out (too large, unsafe,
    /// unsupported, failed to extract).
    public var notRead: [String] = []
    /// Files inside that are password-protected (by name).
    public var protected: [String] = []

    public init(read: Int = 0, notRead: [String] = [], protected: [String] = []) {
        self.read = read; self.notRead = notRead; self.protected = protected
    }

    public var files: Int { read + notRead.count + protected.count }
    /// Whether a person must look at something inside.
    public var needsAttention: Bool { !notRead.isEmpty || !protected.isEmpty }

    /// The plain sentences, protected first ("1 file inside is password-protected: secret.txt").
    public var lines: [String] {
        let b = L10n.bundle
        var out: [String] = []
        if !protected.isEmpty {
            let names = Self.names(protected)
            out.append(protected.count == 1
                ? String(localized: "1 file inside is password-protected: \(names)", bundle: b,
                         comment: "An archive's summary: one file inside could not be read because it needs a password; the argument is its name.")
                : String(localized: "\(protected.count) files inside are password-protected: \(names)", bundle: b,
                         comment: "An archive's summary: files inside need a password; first argument the count, second their names."))
        }
        if !notRead.isEmpty {
            let names = Self.names(notRead)
            out.append(notRead.count == 1
                ? String(localized: "1 file inside was not read: \(names)", bundle: b,
                         comment: "An archive's summary: one file inside was not read; the argument is its name.")
                : String(localized: "\(notRead.count) files inside were not read: \(names)", bundle: b,
                         comment: "An archive's summary: files inside were not read; first argument the count, second their names."))
        }
        if out.isEmpty, read > 0 {
            out.append(read == 1
                ? String(localized: "the 1 file inside was read", bundle: b, comment: "An archive's summary: its only file was read.")
                : String(localized: "all \(read) files inside were read", bundle: b, comment: "An archive's summary: every file inside was read; the argument is the count."))
        }
        return out
    }

    /// One line: every sentence, joined.
    public var line: String? { lines.isEmpty ? nil : lines.joined(separator: "; ") }

    static func names(_ list: [String]) -> String {
        let shown = list.prefix(5).joined(separator: ", ")
        return list.count > 5 ? shown + " …" : shown
    }

    /// The summary for one version, walking nested archives (a nested archive counts as the files inside it). nil when
    /// the version is not an archive the app expanded (no recorded members).
    public static func load(database: Database, sourceVersionID: UUID) async -> ContainerReadingSummary? {
        do {
            var summary = ContainerReadingSummary()
            var queue = [sourceVersionID]
            var seen: Set<UUID> = []
            var any = false
            while !queue.isEmpty {
                let parent = queue.removeFirst()
                guard seen.insert(parent).inserted else { continue }
                let rows = try await database.query("""
                    SELECT cm.member_path, cm.disposition, cm.child_source_version_id,
                           (SELECT COUNT(*) FROM container_members n WHERE n.parent_source_version_id = cm.child_source_version_id),
                           (SELECT COUNT(*) FROM chunks c WHERE c.source_version_id = cm.child_source_version_id AND c.superseded_by_run IS NULL)
                      FROM container_members cm WHERE cm.parent_source_version_id = ? ORDER BY cm.ordinal;
                    """, [.uuid(parent)])
                for r in rows {
                    any = true
                    let name = ((r.string(0) ?? "?") as NSString).lastPathComponent
                    switch ContainerMemberDisposition(rawValue: r.string(1) ?? "") {
                    case .directory?:
                        continue
                    case .encrypted?:
                        summary.protected.append(name)
                    case .admitted?:
                        if let child = r.uuid(2), (r.int(3) ?? 0) > 0 {
                            queue.append(child)   // a nested archive: its files are counted, not the archive itself
                        } else if (r.int(4) ?? 0) > 0 {
                            summary.read += 1
                        } else {
                            summary.notRead.append(name)
                        }
                    default:
                        summary.notRead.append(name)
                    }
                }
            }
            return any ? summary : nil
        } catch {
            KalsmritikoshLog.ingestion.error("Archive summary unavailable: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
