//
//  AIConflictCheckState.swift
//  Kalsmritikosh
//
//  W4 (owner 2026-12-18; OCR and Astra §3, Human Review §2 row 9 and HR14) — the states of a case's automatic conflict
//  comparison and the receipt each one leaves in the case log. The retired rule finder stays off; the person's AI proposes
//  conflicts and the app checks them (AIConflictContract). Before this, "Find contradictions" wrote "contradictions
//  checked" — a completed check — before the AI step had even been offered, and an empty list then read as if the case's
//  documents had been compared and agreed.
//
//  Now: only a comparison that actually ran to the end over the documents it names writes the completion receipt
//  ("contradictions checked", the action the case overview reads). Unavailable, declined, blocked, failed, interrupted,
//  incomplete and out-of-date checks each leave their own line, with the reason and the counts. A negative result ("No
//  conflict identified in the reviewed material") is only ever shown from a completed comparison, with its scope: which
//  documents were compared, and which were not (withheld, not readable on this Mac, pages with no text).
//
//  Pure: no database, no network, no model names.
//

import Foundation

/// Where the case's automatic conflict comparison stands.
public nonisolated enum AIConflictCheckState: String, Sendable, Codable, CaseIterable, Equatable {
    /// AI is off, not set up, or nothing of the case may be sent — nothing was compared.
    case unavailable
    /// The person was shown what would be sent and the estimate; nothing is sent until they choose "Run the look".
    case awaitingConsent
    /// The person closed the sheet, or did not allow the AI to read the case — nothing was sent.
    case declined
    /// The look is running.
    case running
    /// The person stopped the look; what came back is kept and the next look continues.
    case interrupted
    /// The AI did not answer, or the plan, the meter or the permission blocked the look — nothing from it was stored.
    case failed
    /// The AI answered, but not over everything it was sent (a call failed, a reply was cut short or unreadable, a limit
    /// left material out). What came back is checked and kept; the comparison is not complete.
    case partial
    /// The AI compared every document it was sent, and every reply was read to the end.
    case completed
    /// A comparison ran, but the case's documents have changed since — it no longer covers them as they are.
    case stale

    /// Only a successful, complete comparison writes the completion receipt.
    public var writesCompletionReceipt: Bool { self == .completed }

    /// A comparison of the case's documents actually ran (completely, in part, or before the documents changed).
    public var compared: Bool { self == .completed || self == .partial || self == .stale }

    /// Whether a negative result ("no conflict identified") may be stated as current.
    public var mayStateNegativeResult: Bool { self == .completed }

    /// What moves the state.
    public enum Event: Sendable, Equatable {
        /// The preview says AI cannot read this case now (off, not set up, nothing may be sent, or the preview failed).
        case aiUnavailable
        /// The sheet with what would be sent and the estimate is shown.
        case consentRequested
        /// The sheet was closed without running, or the case's permission was refused.
        case declined
        /// "Run the look".
        case started
        /// The look came back; the state its run maps to (`AIConflictCheckState.state(for:)`).
        case finished(AIConflictCheckState)
        /// The case's document set is no longer the one the last comparison read.
        case documentsChanged
    }

    /// The state after `event` (`nil`: nothing has happened yet in this case). Deterministic; never skips a step that
    /// would claim a comparison: only `.finished(.completed)` from `.running` reaches `.completed`.
    public static func next(_ state: AIConflictCheckState?, _ event: Event) -> AIConflictCheckState? {
        switch (state, event) {
        case (.running?, .aiUnavailable), (.running?, .consentRequested), (.running?, .declined):
            return .running                                  // a look in flight is not overridden by a preview
        case (.completed?, .aiUnavailable), (.partial?, .aiUnavailable), (.stale?, .aiUnavailable):
            return state                                     // the last comparison still stands as what it was
        case (_, .aiUnavailable):
            return .unavailable
        case (_, .consentRequested):
            return .awaitingConsent
        case (.awaitingConsent?, .declined):
            return .declined
        case (_, .declined):
            return state
        case (_, .started):
            return .running
        case (.running?, .finished(let outcome)):
            // A look's own outcome; "awaiting consent" or "running" are not outcomes.
            return outcome == .awaitingConsent || outcome == .running ? .failed : outcome
        case (_, .finished):
            return state                                     // a result with no look running is not taken
        case (.completed?, .documentsChanged), (.partial?, .documentsChanged):
            return .stale
        case (_, .documentsChanged):
            return state
        }
    }

    /// The state one run of "Look for conflicts with AI…" ends in.
    public static func state(for run: AIConflictScanRun) -> AIConflictCheckState {
        switch run.outcome {
        case .aiOff: return .unavailable
        case .notSent: return run.documentsChanged ? .stale : .unavailable
        case .declined: return .declined
        case .cancelled: return .interrupted
        case .refused, .failed: return .failed
        case .done:
            if run.stopped { return .interrupted }
            return run.comparedCompletely ? .completed : .partial
        }
    }
}

/// How far an AI conflict has been checked (W4: never one label for all three).
public nonisolated enum ConflictEvidenceLevel: String, Sendable, Equatable {
    /// What the AI proposed, as it said it — not checked (a proposal that did not verify is never stored or shown as one).
    case aiProposal
    /// Every side's quote was found word for word in the text the app extracted from its document version. The extracted
    /// text may itself be a misreading (OCR) — this is not yet a check against the original page.
    case quoteLocatedInExtractedText
    /// A person looked at both sides and confirmed the conflict in the case's review.
    case confirmedByInvestigator

    /// The level of a stored conflict: AI-found and not confirmed → its quotes were located; confirmed → confirmed.
    public static func of(foundBy: ConflictFoundBy?, confirmed: Bool) -> ConflictEvidenceLevel? {
        if confirmed { return .confirmedByInvestigator }
        switch foundBy {
        case .ai?, .both?: return .quoteLocatedInExtractedText
        case .rule?, nil: return nil
        }
    }
}

/// The receipt one comparison (or a check that did not compare) leaves in the case log: its state, its scope and its counts.
public nonisolated struct AIConflictCheckRecord: Codable, Sendable, Equatable {
    /// A document left out of the comparison, with why.
    public struct Excluded: Codable, Sendable, Equatable, Hashable {
        public let name: String
        public let reason: String
        public init(name: String, reason: String) { self.name = name; self.reason = reason }
    }

    public var version = 1
    public let state: AIConflictCheckState
    /// The run's own outcome (`AIConflictScanRun.Outcome`), so a blocked look (refused) is told from a failed one.
    public let outcome: String?
    public let at: Date
    /// The words the person was shown.
    public let reason: String?
    /// The document set compared (nil: nothing was sent).
    public let fingerprint: String?
    public let documentsInCase: Int?
    /// The documents sent and compared, by name.
    public let compared: [String]
    /// Withheld (privileged, restricted …) — never sent.
    public let withheld: [Excluded]
    /// Not readable on this Mac (no text, locked, unsupported, pages with no text) — never sent, so never compared.
    public let notReadable: [Excluded]
    /// Proposed by the AI; stored (quote located); found by both; rejected (with the reason and count of each).
    public let proposed: Int
    public let stored: Int
    public let rejected: Int
    public let rejectionReasons: [String: Int]
    public let continuations: Int
    public let failedCalls: Int

    public init(state: AIConflictCheckState, outcome: String? = nil, at: Date, reason: String? = nil, fingerprint: String? = nil,
                documentsInCase: Int? = nil, compared: [String] = [], withheld: [Excluded] = [], notReadable: [Excluded] = [],
                proposed: Int = 0, stored: Int = 0, rejected: Int = 0, rejectionReasons: [String: Int] = [:],
                continuations: Int = 0, failedCalls: Int = 0) {
        self.state = state; self.outcome = outcome; self.at = at; self.reason = reason; self.fingerprint = fingerprint
        self.documentsInCase = documentsInCase; self.compared = compared; self.withheld = withheld; self.notReadable = notReadable
        self.proposed = proposed; self.stored = stored; self.rejected = rejected; self.rejectionReasons = rejectionReasons
        self.continuations = continuations; self.failedCalls = failedCalls
    }

    /// The receipt of one finished look.
    public init(run: AIConflictScanRun, documentsInCase: Int?, at date: Date) {
        let state = AIConflictCheckState.state(for: run)
        let nothingSent = state == .unavailable || state == .declined || (state == .stale && run.calls == 0)
        self.init(state: state, outcome: run.outcome.rawValue, at: date, reason: run.message, fingerprint: nothingSent ? nil : run.fingerprint,
                  documentsInCase: documentsInCase, compared: nothingSent ? [] : run.sentDocuments,
                  withheld: run.excludedDocuments.map { Excluded(name: $0.name, reason: $0.reason ?? "withheld") },
                  notReadable: run.notReadable.map { Excluded(name: $0.name, reason: $0.reason ?? "not readable") },
                  proposed: run.proposed, stored: run.aiFindings + run.foundByBoth, rejected: run.dropped.count,
                  rejectionReasons: run.rejectionCounts, continuations: run.continuations, failedCalls: run.failedCalls)
    }

    /// The case-log action this receipt is written under; nil for a state that is not an outcome (awaiting consent, running).
    /// Completed alone writes "contradictions checked" — the completion receipt the case overview reads.
    public var logAction: String? {
        switch state {
        case .completed: return Self.completedAction
        case .partial: return "conflict check incomplete"
        case .declined: return "conflict check declined"
        case .unavailable: return "conflict check not available"
        case .failed: return outcome == AIConflictScanRun.Outcome.refused.rawValue ? "conflict check blocked" : "conflict check failed"
        case .interrupted: return "conflict check interrupted"
        case .stale: return "conflict check not sent: documents changed"
        case .awaitingConsent, .running: return nil
        }
    }

    public static let completedAction = "contradictions checked"
    /// Every action a conflict-check receipt is written under.
    public static let actions: Set<String> = [completedAction, "conflict check incomplete", "conflict check declined", "conflict check not available",
                                               "conflict check blocked", "conflict check failed", "conflict check interrupted",
                                               "conflict check not sent: documents changed"]

    public var json: String {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]; enc.dateEncodingStrategy = .iso8601
        do { return String(decoding: try enc.encode(self), as: UTF8.self) } catch { return "{}" }
    }

    public static func decode(_ detail: String?) -> AIConflictCheckRecord? {
        guard let d = detail?.data(using: .utf8) else { return nil }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(AIConflictCheckRecord.self, from: d)
    }

    /// The newest receipt in a case log (a "contradictions checked" line from the retired rules, plain text, is not one).
    public static func latest(in actions: [CaseAction]) -> AIConflictCheckRecord? {
        actions.filter { Self.actions.contains($0.action) }
            .sorted { ($0.at, $0.sequence) > ($1.at, $1.sequence) }
            .lazy.compactMap { decode($0.detail) }.first
    }

    /// The same receipt, now out of date (the case's document set is no longer the one it compared).
    public func markedStale() -> AIConflictCheckRecord {
        guard state == .completed || state == .partial else { return self }
        return AIConflictCheckRecord(state: .stale, outcome: outcome, at: at, reason: reason, fingerprint: fingerprint,
                                     documentsInCase: documentsInCase, compared: compared, withheld: withheld, notReadable: notReadable,
                                     proposed: proposed, stored: stored, rejected: rejected, rejectionReasons: rejectionReasons,
                                     continuations: continuations, failedCalls: failedCalls)
    }
}
