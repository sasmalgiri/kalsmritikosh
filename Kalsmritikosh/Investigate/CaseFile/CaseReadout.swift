//
//  CaseReadout.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E02/E03 (P0) — one visible state for every count and derived fact a case shows: loading, updating
//  (the previous value, shown as such), current, incomplete, unavailable, or the previous value with when it was read
//  because the refresh failed. "Nothing outstanding" is said only after a successful check; "couldn't check" is never a zero.
//  Derived facts (the names and dates the documents state) belong to the case's permitted source versions, readings and
//  access decisions (`CaseDerivedKey`); a read for an older key, or one finishing after a later read, is discarded.
//

import Foundation

/// The state of one read the case shows (a count or a derived list).
public nonisolated enum CaseReadState: Sendable, Equatable {
    /// Never read yet.
    case loading
    /// Read again now; the value shown is the one read at `previousAt`.
    case updating(previousAt: Date)
    /// Read successfully at `at`.
    case current(at: Date)
    /// Read at `at`, but only partly (the reason says what is missing).
    case incomplete(at: Date, reason: String)
    /// Could not be read, and there is no earlier value.
    case unavailable(reason: String)
    /// The refresh failed; the value shown is the one read at `at`.
    case previous(at: Date, reason: String)

    public var isCurrent: Bool { if case .current = self { return true } else { return false } }

    /// When the value shown was last read successfully (nil: never).
    public var lastGood: Date? {
        switch self {
        case .updating(let d), .current(let d), .incomplete(let d, _), .previous(let d, _): return d
        case .loading, .unavailable: return nil
        }
    }

    /// A refresh starts: an earlier value stays, marked as being updated; none: loading.
    public func refreshing() -> CaseReadState {
        lastGood.map { .updating(previousAt: $0) } ?? .loading
    }

    /// The refresh failed: the earlier value, with its time; none: unavailable.
    public func failed(_ reason: String) -> CaseReadState {
        lastGood.map { .previous(at: $0, reason: reason) } ?? .unavailable(reason: reason)
    }

    /// The count as shown: a number only when there is a value to show; "—" when it could not be checked; "…" while first read.
    public func countText(_ n: Int) -> String {
        switch self {
        case .loading: return "…"
        case .unavailable: return "—"
        default: return "\(n)"
        }
    }

    /// The line under a count that is not current (nil: current).
    public func qualifier(at time: (Date) -> String = CaseReadState.time) -> String? {
        switch self {
        case .current: return nil
        case .loading: return CaseContextText.text("case.read.loading", "Checking…")
        case .updating(let d): return String(format: CaseContextText.text("case.read.updating", "Updating… (shown: as read at %@)"), time(d))
        case .incomplete(_, let why): return String(format: CaseContextText.text("case.read.incomplete", "Incomplete: %@"), why)
        case .unavailable(let why): return String(format: CaseContextText.text("case.read.unavailable", "Couldn't check: %@"), why)
        case .previous(let d, let why):
            return String(format: CaseContextText.text("case.read.previous", "Couldn't refresh (%@). Shown: as read at %@."), why, time(d))
        }
    }

    public static func time(_ d: Date) -> String {
        d.formatted(date: .abbreviated, time: .shortened)
    }
}

/// The reads behind the case overview's counts (gap review E03): evidence requests, undecided results, the reference check
/// and the case's money. The overview states "nothing waiting" only when every one of them is current.
public nonisolated struct CaseGlanceReads: Sendable, Equatable {
    public var requests: CaseReadState
    public var results: CaseReadState
    public var references: CaseReadState
    public var money: CaseReadState

    public init(requests: CaseReadState, results: CaseReadState, references: CaseReadState, money: CaseReadState) {
        self.requests = requests; self.results = results; self.references = references; self.money = money
    }

    /// Every read current (as when a caller has nothing to report).
    public static func allCurrent(at d: Date) -> CaseGlanceReads {
        CaseGlanceReads(requests: .current(at: d), results: .current(at: d), references: .current(at: d), money: .current(at: d))
    }

    public var allCurrent: Bool { requests.isCurrent && results.isCurrent && references.isCurrent && money.isCurrent }

    /// The names of the checks that are not current, in the interface language.
    public var unchecked: [String] {
        var out: [String] = []
        if !requests.isCurrent { out.append(CaseContextText.text("case.read.name.requests", "evidence requests")) }
        if !results.isCurrent { out.append(CaseContextText.text("case.read.name.results", "results waiting for review")) }
        if !references.isCurrent { out.append(CaseContextText.text("case.read.name.references", "the evidence-reference check")) }
        if !money.isCurrent { out.append(CaseContextText.text("case.read.name.money", "the case's money records")) }
        return out
    }

    /// One reading-limit line per check that is not current (shown on the overview, never a silent zero).
    public var limitations: [String] {
        var out: [String] = []
        func add(_ name: String, _ s: CaseReadState) {
            guard let q = s.qualifier() else { return }
            out.append(String(format: CaseContextText.text("case.read.limit", "%@ — %@"), name, q))
        }
        add(CaseContextText.text("case.read.title.requests", "Evidence requests"), requests)
        add(CaseContextText.text("case.read.title.results", "Results waiting for review"), results)
        add(CaseContextText.text("case.read.title.references", "Evidence-reference check"), references)
        add(CaseContextText.text("case.read.title.money", "Money records"), money)
        return out
    }
}

/// Gap review E02/E03 — what the case report says about the reads behind it, in the REPORT's language (CaseReportText): a
/// count or a list that could not be checked when the report was drawn is named, never printed as an all-clear.
public nonisolated struct CaseReportReads: Sendable, Equatable {
    public var glance: CaseGlanceReads
    public var named: CaseReadState
    public init(glance: CaseGlanceReads, named: CaseReadState) { self.glance = glance; self.named = named }

    public var allCurrent: Bool { glance.allCurrent && named.isCurrent }

    /// One line per read that was not current (empty: everything was checked).
    public var lines: [String] {
        var out: [String] = []
        func add(_ name: String, _ s: CaseReadState) {
            let t = CaseReadState.time
            switch s {
            case .current: return
            case .loading:
                out.append(CaseReportText.format("report.reads.loading", "%@: not read yet when this report was drawn.", name))
            case .updating(let d):
                out.append(CaseReportText.format("report.reads.updating", "%@: being read again; this report shows what was read at %@.", name, t(d)))
            case .incomplete(_, let why):
                out.append(CaseReportText.format("report.reads.incomplete", "%@: incomplete (%@).", name, why))
            case .unavailable(let why):
                out.append(CaseReportText.format("report.reads.unavailable", "%@: could not be checked (%@). This report does not say that nothing is outstanding.", name, why))
            case .previous(let d, let why):
                out.append(CaseReportText.format("report.reads.previous", "%@: could not be refreshed (%@); this report shows what was read at %@.", name, why, t(d)))
            }
        }
        add(CaseReportText.text("report.reads.name.requests", "Evidence requests"), glance.requests)
        add(CaseReportText.text("report.reads.name.results", "Results waiting for review"), glance.results)
        add(CaseReportText.text("report.reads.name.references", "Evidence-reference check"), glance.references)
        add(CaseReportText.text("report.reads.name.money", "Money records"), glance.money)
        add(CaseReportText.text("report.reads.name.named", "Names and dates in the documents"), named)
        return out
    }

    /// The report's section (empty when everything was checked).
    public var section: String {
        let l = lines
        guard !l.isEmpty else { return "" }
        return "\n## " + CaseReportText.text("report.reads.heading", "Not checked when this report was drawn") + "\n\n"
            + l.map { "- " + $0 }.joined(separator: "\n") + "\n"
    }
}

/// Gap review E02 — what the case's derived facts (the names and dates the documents state) were read from: the permitted
/// source versions, the documents they were read into, and the privileged ones now. A different key means they must be read
/// again; a key losing a version or gaining a privileged one means what was read must be hidden at once.
public nonisolated struct CaseDerivedKey: Sendable, Equatable {
    public let versions: Set<UUID>
    public let objects: Set<UUID>
    public let privileged: Set<UUID>

    public init(versions: Set<UUID>, objects: Set<UUID>, privileged: Set<UUID>) {
        self.versions = versions; self.objects = objects; self.privileged = privileged
    }

    /// Something read for `old` may no longer be permitted under `self`: a version left, or a version became privileged.
    public func restricts(_ old: CaseDerivedKey) -> Bool {
        !old.versions.isSubset(of: versions) || !privileged.isSubset(of: old.privileged)
    }
}

/// Gap review E02 — numbers each refresh; a result whose number is not the latest is out of date and dropped.
public nonisolated struct CaseReadGeneration: Sendable, Equatable {
    public private(set) var latest = 0
    public init() {}
    public mutating func next() -> Int { latest += 1; return latest }
    public func isLatest(_ n: Int) -> Bool { n == latest }
}
