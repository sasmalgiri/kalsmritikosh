//
//  ImportRepair.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E06 — repair a failed import where the person sees it. Each file not read is classified from the
//  reason the app recorded for it (CaseCoverageReadout / UnreadSourceReason vocabulary) and offered only the remedies that
//  reason allows: Retry reading (the reader again, on the same original), Choose a clearer copy (another file joins the case;
//  the original stays as received), Request the missing page (an evidence request the person sends — nothing is sent) or
//  Record limitation (in the case log). A deliberate decision — a duplicate, a document already decided for or excluded from
//  the case — is not a technical failure and is never read again on its own. Pure: it decides nothing and writes nothing.
//

import Foundation

/// What went wrong with a file, as far as a remedy is concerned.
public nonisolated enum ImportProblem: String, Sendable, Equatable {
    /// A person's decision: a duplicate, already in the case, or excluded from it. Not a failure; not retried.
    case deliberate
    /// No text could be read (a scan whose recognition failed, a damaged file, nothing readable).
    case unreadable
    /// Only part was read (some pages, part of a recording).
    case partial
    case protected
    case unsupported
    /// The reading did not finish or never ran (waiting, failed, no reading record): reading again may work.
    case transient
    case tooLarge
    /// Skipped for safety or beyond the archive limits: only the limitation can be recorded.
    case safety
    /// Format coverage D7: a picture not read because a policy skipped it (very small, or recognition off for imports):
    /// "Read anyway" reads it.
    case skippedByPolicy
}

/// A remedy offered beside a file.
public nonisolated enum ImportRemedy: String, Sendable, Equatable, CaseIterable {
    case retryReading, clearerCopy, requestMissingPage, recordLimitation
    /// Format coverage D7: read a picture a policy skipped (ImageOCRForceRead for its content), then read it again.
    case readAnyway

    public var label: String {
        switch self {
        case .retryReading: return CaseContextText.text("repair.retry", "Retry reading")
        case .clearerCopy: return CaseContextText.text("repair.copy", "Choose a clearer copy…")
        case .requestMissingPage: return CaseContextText.text("repair.request", "Request the missing page")
        case .recordLimitation: return CaseContextText.text("repair.limit", "Record limitation")
        case .readAnyway: return CaseContextText.text("repair.readAnyway", "Read anyway")
        }
    }

    public var help: String {
        switch self {
        case .retryReading: return CaseContextText.text("repair.retry.help", "Reads the same original again on this Mac. The original and anything read before are kept.")
        case .clearerCopy: return CaseContextText.text("repair.copy.help", "Adds another copy of this document to the case. The original stays in the case as received.")
        case .requestMissingPage: return CaseContextText.text("repair.request.help", "Creates an evidence request for a complete, readable copy. The app sends nothing; you send it.")
        case .recordLimitation: return CaseContextText.text("repair.limit.help", "Records in the case log that this document could not be read and why, so the report and answers state it.")
        case .readAnyway: return CaseContextText.text("repair.readAnyway.help", "Reads this picture with text recognition although it was skipped (it is very small, or recognition is off for imports). The original is kept.")
        }
    }
}

/// One file that may need repair: its name, the recorded reason, the problem and the remedies.
public nonisolated struct ImportRepairItem: Sendable, Equatable, Identifiable {
    public let name: String
    public let reason: String
    public let sourceVersionID: UUID?
    public let problem: ImportProblem
    public let remedies: [ImportRemedy]
    public var id: String { (sourceVersionID?.uuidString ?? "-") + "|" + name }
    /// A technical failure (something the reader could not do), as opposed to a person's decision.
    public var isTechnicalFailure: Bool { problem != .deliberate }
    /// What is said instead of remedies for a decision.
    public var note: String? {
        problem == .deliberate
            ? CaseContextText.text("repair.deliberate", "Decided for this case before (a duplicate, already in it, or excluded). Left as it is — it is not read again unless you choose to.")
            : nil
    }
}

/// What a repair changed.
public nonisolated struct ImportRepairOutcome: Sendable, Equatable {
    /// The document is no longer listed as partly or not read.
    public let repaired: Bool
    /// "Read: 2 → 3 · Not read: 2 → 1".
    public let countsLine: String
    /// The questions answered in this case while the document could not be read (to ask again).
    public let affectedQuestions: [String]
    /// The other documents still not read (unchanged by the repair).
    public let stillNotRead: [String]
}

public nonisolated enum ImportRepair {

    /// The problem behind a recorded reason.
    public static func classify(_ reason: String) -> ImportProblem {
        let r = reason.lowercased()
        if r.contains("duplicate") || r.contains("already") || r.contains("excluded") { return .deliberate }
        if r.contains("read anyway") { return .skippedByPolicy }
        if r.contains("password") || r.contains("encrypted") { return .protected }
        if r.contains("unsupported") { return .unsupported }
        if r.contains("too large") { return .tooLarge }
        if r.contains("safety") || r.contains("limits") { return .safety }
        if r.contains("some pages") || r.contains("part of") || r.contains("only part") { return .partial }
        if r.contains("waiting") || r.contains("no reading record") || r.contains("timed out") || r.contains("could not be taken out") { return .transient }
        if r.contains("recognition") || r.contains("damaged") || r.contains("no text") || r.contains("transcri") { return .unreadable }
        return .transient
    }

    /// The remedies a problem allows, most useful first.
    public static func remedies(_ p: ImportProblem) -> [ImportRemedy] {
        switch p {
        case .deliberate: return []
        case .unreadable: return [.retryReading, .clearerCopy, .recordLimitation]
        case .partial: return [.requestMissingPage, .retryReading, .clearerCopy, .recordLimitation]
        case .protected, .unsupported, .tooLarge: return [.clearerCopy, .recordLimitation]
        case .transient: return [.retryReading, .clearerCopy, .recordLimitation]
        case .safety: return [.recordLimitation]
        case .skippedByPolicy: return [.readAnyway, .clearerCopy, .recordLimitation]
        }
    }

    /// One file of a receipt or the overview. A file whose version is excluded from the case is a decision, never retried.
    static func make(name: String, reason: String, version: UUID?, excluded: Set<UUID>) -> ImportRepairItem {
        var problem = classify(reason)
        if let version, excluded.contains(version) { problem = .deliberate }
        var offered = remedies(problem)
        if version == nil { offered.removeAll { $0 == .retryReading || $0 == .readAnyway } }   // nothing held to read again
        return ImportRepairItem(name: name, reason: reason, sourceVersionID: version, problem: problem, remedies: offered)
    }

    /// The receipt's files that need a remedy or a word: not read, not taken in, and those already decided.
    public static func items(receipt r: CaseDocumentsAddReceipt, excluded: Set<UUID>) -> [ImportRepairItem] {
        var out = r.notRead.map { make(name: $0.name, reason: $0.reason, version: $0.sourceVersionID, excluded: excluded) }
        out += r.notTakenIn.map { make(name: $0.name, reason: $0.reason, version: nil, excluded: excluded) }
        out += r.alreadyDecided.map {
            ImportRepairItem(name: $0, reason: CaseContextText.text("repair.decided.reason", "already decided for this case"), sourceVersionID: nil,
                             problem: .deliberate, remedies: [])
        }
        return out
    }

    /// The overview's coverage line for one document (nil for a read document).
    public static func item(_ e: CaseCoverageReadout.Entry, excluded: Set<UUID>) -> ImportRepairItem? {
        guard e.status != .read else { return nil }
        return make(name: e.name, reason: e.reason ?? "", version: e.sourceVersionID, excluded: excluded)
    }

    /// Whether reading again may run: only a version that is in the case now (never an excluded one).
    public static func mayRetry(_ version: UUID, inCase: Set<UUID>) -> Bool { inCase.contains(version) }

    /// What a repair changed, from the coverage before and after and the case's conversations.
    public static func outcome(name: String, before: CaseCoverageReadout, after: CaseCoverageReadout,
                               turns: [ConversationTurn], repairedAt: Date) -> ImportRepairOutcome {
        let repaired = before.entries.contains { $0.name == name } && !after.entries.contains { $0.name == name }
        let counts = String(format: CaseContextText.text("repair.counts", "Read: %@ → %@ · Not read: %@ → %@"),
                            String(before.read), String(after.read), String(before.notRead.count), String(after.notRead.count))
        var questions: [String] = []
        if repaired {
            let ordered = turns.sorted { ($0.conversationID.uuidString, $0.ordinal) < ($1.conversationID.uuidString, $1.ordinal) }
            for (i, t) in ordered.enumerated() where t.role == .assistant && t.createdAt < repairedAt && i > 0 {
                let q = ordered[i - 1]
                if q.role == .user, q.conversationID == t.conversationID, !questions.contains(q.body) { questions.append(q.body) }
            }
        }
        let others = after.entries.filter { $0.name != name }.map(\.name)
        return ImportRepairOutcome(repaired: repaired, countsLine: counts, affectedQuestions: questions, stillNotRead: others)
    }

    /// Said beside the documents not read: a search that finds nothing covers only what was read.
    public static func negativeScope(notRead: Int) -> String? {
        guard notRead > 0 else { return nil }
        return String(format: CaseContextText.text("repair.negative", "%@ document(s) could not be read. “Nothing found” means no match in the readable material — not that it did not happen."),
                      String(notRead))
    }
}
