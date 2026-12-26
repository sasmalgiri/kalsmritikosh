//
//  JobCompletion.swift
//  Kalsmritikosh
//
//  CS5 (owner instructions 2026-12-10, Deep Engineering §6) — "ran", "produced", "reviewed" and "issued" are four
//  different facts. Launching a job is ACTIVITY (PersonaJobsModel's ran marker, the service's eligible-source list).
//  A job whose purpose is a work product is resolved against that specific product — its result id, its revision
//  number and its case:
//
//      Ready to prepare <product>   the case holds eligible evidence, nothing is saved yet
//      Draft <product>              a saved result row exists
//      Needs reconciliation         exceptions remain (or the product's own blocking state)
//      Reviewed                     only after the applicable decision (a completed review)
//
//  A pure lookup job (a case-scoped search) can finish with a scoped answer or a documented no-result search; it is
//  never asked for a document.
//
//  Which rule applies to each job is DECLARED, from CS1's explicit definitions (`WCCompletionEvidence`) and the job's
//  kind — never inferred from its title. Every one of the 168 matrix jobs (and the content-creator jobs) has one.
//

import Foundation

/// The work product a job must produce: the numbered document its completing step posts (CS1's completion evidence).
public nonisolated struct JobWorkProduct: Equatable, Sendable, Hashable {
    /// Stable product id: "<job>.<document type>" ("fa.reconcile.RPT").
    public let productID: String
    public let jobID: String
    /// The document-type code (`WCDocType`), e.g. "RPT", "IMP", "PRS".
    public let docType: String
    /// The Work Center operation whose confirmation posts it (CS1 `WCCompletionEvidence.operation`).
    public let operation: String

    /// The product's name for the person: the job's own work-product name (Work Center job name), translated.
    public var name: String {
        if let rev = WCJobDefinitions.spec(forJobID: jobID)?.revisions.last { return WCTextSource.bundle(rev.name) }
        return WCDocType.displayName(docType)
    }
}

/// What finishes a job.
public nonisolated enum JobCompletionRule: Equatable, Sendable {
    /// A case-scoped search: a scoped answer, or a documented no-result search (the question and what was covered).
    case lookup
    /// A job that must produce this work product.
    case workProduct(JobWorkProduct)
    /// A job whose completion is a recorded decision, not a document (CS1 `.decision` evidence).
    case decision(operation: String)

    public var isLookup: Bool { if case .lookup = self { return true }; return false }
}

public nonisolated enum JobCompletionRules {
    /// Jobs of the `ask` kind whose purpose is nevertheless a work product (declared, not inferred).
    /// `hr.disclosure-review` preserves content and produces a disclosure review (CS1 correction, matrix HR 12).
    public static let askKindWithProduct: Set<String> = ["hr.disclosure-review"]

    /// The declared rule for a job id; nil for an id with no explicit definition (logged by CS1's resolver).
    public static func rule(forJob jobID: String) -> JobCompletionRule? {
        let job = PersonaJobCatalogComposer.allJobs.first { $0.id == jobID }
        if job?.kind == .ask, !askKindWithProduct.contains(jobID) { return .lookup }
        guard let spec = WCJobDefinitions.spec(forJobID: jobID),
              let rev = spec.revision(spec.currentRevision) ?? spec.revisions.last else { return nil }
        switch rev.completion.kind {
        case .document:
            let doc = rev.completion.docType ?? "RPT"
            return .workProduct(JobWorkProduct(productID: "\(jobID).\(doc)", jobID: jobID, docType: doc, operation: rev.completion.operation))
        case .decision:
            return .decision(operation: rev.completion.operation)
        }
    }

    /// Every declared rule, by job id (all launchable jobs).
    public static var all: [String: JobCompletionRule] {
        var out: [String: JobCompletionRule] = [:]
        for j in PersonaJobCatalogComposer.allJobs { if let r = rule(forJob: j.id) { out[j.id] = r } }
        return out
    }

    /// Row flags that mark an exception still open on a saved result (a disputed date, an unpaired movement, an
    /// unstated currency, a failed redaction …). A result carrying one cannot be shown as plainly "Draft": it needs
    /// reconciliation first.
    public static let exceptionFlagPrefixes = [
        "open", "undecided", "disputed", "gap", "query", "redaction failed", "unconfirmed", "unpaired",
        "unstated currency", "ambiguous", "reversal", "exception", "needs review", "inconsistent",
    ]

    public static func isException(_ flag: String) -> Bool {
        let f = flag.lowercased()
        return exceptionFlagPrefixes.contains { f.hasPrefix($0) }
    }
}

/// The completion state of one job in one case.
public nonisolated enum JobCompletionStatus: Equatable, Sendable {
    case notStarted
    /// Activity only: the job ran, nothing it must produce exists.
    case ran
    case notApplicable(reason: String)
    // Lookup jobs.
    case answered(resultID: UUID, revision: Int)
    case noResultDocumented(resultID: UUID, revision: Int)
    // Work-product jobs.
    case waitingForEvidence(product: JobWorkProduct)
    case readyToPrepare(product: JobWorkProduct)
    case draft(product: JobWorkProduct, resultID: UUID, revision: Int)
    case needsReconciliation(product: JobWorkProduct, resultID: UUID, revision: Int, exceptions: [String])
    /// CS5b — a saved slice work with steps still open (a reply awaited, an allegation not yet decided …), in its words.
    case needs(product: JobWorkProduct, resultID: UUID, revision: Int, items: [String])
    /// The product's own blocking state (the result names what is missing).
    case blocked(product: JobWorkProduct, resultID: UUID, revision: Int, reason: String)
    case reviewed(product: JobWorkProduct, resultID: UUID, revision: Int, by: String)
    // Decision jobs.
    case decisionPending
    case decided(resultID: UUID, revision: Int, by: String)

    /// The job's purpose is met (a reviewed product, a scoped answer or documented no-result search, a decision, or a
    /// reasoned not-applicable). Activity never counts.
    public var isFinished: Bool {
        switch self {
        case .answered, .noResultDocumented, .reviewed, .decided, .notApplicable: return true
        default: return false
        }
    }

    public var label: String {
        switch self {
        case .notStarted: return CaseContextText.text("completion.notStarted", "Not started")
        case .ran: return CaseContextText.text("completion.ran", "Ran — nothing produced yet")
        case .notApplicable(let r): return String(format: CaseContextText.text("completion.notApplicable", "Not applicable — %@"), r)
        case .answered(_, let v): return String(format: CaseContextText.text("completion.answered", "Answered over the case's scope (revision %lld)"), v)
        case .noResultDocumented(_, let v): return String(format: CaseContextText.text("completion.noResult", "Searched — no result, search documented (revision %lld)"), v)
        case .waitingForEvidence(let p): return String(format: CaseContextText.text("completion.waiting", "Waiting for evidence to prepare %@"), p.name)
        case .readyToPrepare(let p): return String(format: CaseContextText.text("completion.ready", "Ready to prepare %@"), p.name)
        case .draft(let p, _, let v): return String(format: CaseContextText.text("completion.draft", "Draft %@ (revision %lld)"), p.name, v)
        case .needsReconciliation(_, _, _, let e): return String(format: CaseContextText.text("completion.reconcile", "Needs reconciliation — %lld open exception(s)"), e.count)
        case .needs(_, _, _, let items):
            let first = items.first ?? ""
            return items.count > 1
                ? String(format: CaseContextText.text("completion.needsMore", "Needs: %1$@ (and %2$lld more)"), first, items.count - 1)
                : String(format: CaseContextText.text("completion.needs", "Needs: %@"), first)
        case .blocked(_, _, _, let r): return String(format: CaseContextText.text("completion.blocked", "Blocked — %@"), r)
        case .reviewed(let p, _, let v, let by): return String(format: CaseContextText.text("completion.reviewed", "Reviewed %@ (revision %lld) by %@"), p.name, v, by)
        case .decisionPending: return CaseContextText.text("completion.decisionPending", "Decision not yet recorded")
        case .decided(_, _, let by): return String(format: CaseContextText.text("completion.decided", "Decided by %@"), by)
        }
    }
}

public nonisolated enum JobCompletionResolver {
    /// Resolve one job's completion in `caseID` from what the ledger holds.
    /// - `current`: the job's current saved result; it counts only if it belongs to THIS job and THIS case.
    /// - `revision`: its revision number (1-based position in the job's history in the case).
    /// - `ran`: the activity marker. `eligibleSources`: how many source versions the case may use (nil: unknown).
    public static func resolve(jobID: String, caseID: UUID, rule: JobCompletionRule, current: JobResultRecord?, revision: Int,
                               ran: Bool, eligibleSources: Int?, notApplicable: String?) -> JobCompletionStatus {
        if let r = notApplicable?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty { return .notApplicable(reason: r) }
        // A result of another job or another case is never this job's product.
        let result = current.flatMap { $0.jobID == jobID && $0.caseID == caseID && $0.state != .superseded ? $0 : nil }
        let rev = max(1, revision)
        switch rule {
        case .lookup:
            guard let r = result else { return ran ? .ran : .notStarted }
            let refused = r.state == .blocked || r.content.rows.contains { $0.flags.contains("refused") }
            // A documented no-result search records the question and what it covered.
            if refused { return r.content.rows.isEmpty && r.content.limitations.isEmpty ? .ran : .noResultDocumented(resultID: r.id, revision: rev) }
            return r.content.rows.isEmpty ? .ran : .answered(resultID: r.id, revision: rev)
        case .decision:
            guard let r = result else { return .decisionPending }
            if r.state == .completed, let review = r.content.review, review.completed { return .decided(resultID: r.id, revision: rev, by: review.by) }
            return .decisionPending
        case .workProduct(let p):
            guard let r = result else {
                if let n = eligibleSources { return n > 0 ? .readyToPrepare(product: p) : .waitingForEvidence(product: p) }
                return ran ? .readyToPrepare(product: p) : .notStarted
            }
            switch r.state {
            case .completed:
                return .reviewed(product: p, resultID: r.id, revision: rev, by: r.content.review?.by ?? r.createdBy)
            case .blocked:
                return .blocked(product: p, resultID: r.id, revision: rev,
                                reason: r.content.limitations.first ?? CaseContextText.text("completion.blockedDefault", "the case gave this job nothing to work from"))
            case .draft, .superseded:
                let exceptions = exceptions(in: r)
                if !exceptions.isEmpty { return .needsReconciliation(product: p, resultID: r.id, revision: rev, exceptions: exceptions) }
                return .draft(product: p, resultID: r.id, revision: rev)
            }
        }
    }

    /// CS5b — a job whose product is a persona slice's saved work (the work's id, revision and case): Draft while nothing
    /// holds it open; "Needs reconciliation" for a schedule's exceptions; "Needs: …" for steps still open; Blocked while
    /// the latest decision returns or refuses it; Reviewed only after an approving decision with nothing left open. Nil
    /// when the case holds no such work (the job's results decide) or the work is another job's or another case's.
    public static func resolveSlice(jobID: String, caseID: UUID, rule: JobCompletionRule, work: PersonaWorkSnapshot?,
                                    notApplicable: String?) -> JobCompletionStatus? {
        guard case .workProduct(let p) = rule, let w = work, w.jobID == jobID, w.caseID == caseID else { return nil }
        if let r = notApplicable?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty { return .notApplicable(reason: r) }
        let rev = max(1, w.revision)
        if let d = w.latestDecision {
            switch d.kind {
            case .returnedForRevision, .refused:
                return .blocked(product: p, resultID: w.workID, revision: rev, reason: PersonaSliceText.kind(d.kind) + " — " + d.reason)
            case .approved, .decided:
                if w.openItems.isEmpty { return .reviewed(product: p, resultID: w.workID, revision: rev, by: d.decidedBy) }
            }
        }
        if !w.openItems.isEmpty {
            return w.openItemsAreExceptions ? .needsReconciliation(product: p, resultID: w.workID, revision: rev, exceptions: w.openItems)
                                            : .needs(product: p, resultID: w.workID, revision: rev, items: w.openItems)
        }
        return .draft(product: p, resultID: w.workID, revision: rev)
    }

    /// The open exceptions of a saved result: rows carrying an exception flag the person has not accepted, and (in a
    /// saved review) rows still undecided.
    public static func exceptions(in r: JobResultRecord) -> [String] {
        var out: [String] = []
        for (i, row) in r.content.rows.enumerated() {
            if row.decision == .accepted { continue }
            if let f = row.flags.first(where: JobCompletionRules.isException) { out.append("row \(i + 1): \(f)") }
            else if r.content.review != nil && row.decision == nil { out.append("row \(i + 1): undecided") }
        }
        return out
    }
}
