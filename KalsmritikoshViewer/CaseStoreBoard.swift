//
//  CaseStoreBoard.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S4 — the case board read from the store (one case, the actor's role checked)
//  and deep links resolved against what the case holds now: the exact request and missing item, finding, contradiction,
//  source or review flag; a missing case is unavailable (nothing else is opened instead); a later case revision is said.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

extension CaseStore {

    func pageGaps(_ db: CaseSQL, _ caseID: UUID, hiding: Set<String> = []) throws -> [CasePageGap] {
        let passages = try currentPassages(db, caseID, matching: nil, hiding: hiding)
        var byEvidence: [UUID: [String: String]] = [:]
        var titles: [UUID: String] = [:]
        for p in passages {
            let page = p.locator == .page && p.kind != .scan && p.kind != .photo ? "\(p.part)-\(Int(p.start))" : "\(p.part)"
            byEvidence[p.evidenceID, default: [:]][page, default: ""] += p.text + "\n"
            titles[p.evidenceID] = p.title
        }
        var out: [CasePageGap] = []
        for (id, pages) in byEvidence.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            out += CasePageSequence.gaps(evidenceID: id, title: titles[id] ?? "", pageTexts: pages.keys.sorted().compactMap { pages[$0] })
        }
        return out
    }

    func board(_ caseID: UUID, as actor: CaseActor, now: Date = Date()) -> CaseOutcome<CaseBoard> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID, intended: caseID.uuidString)
            let db = try ledger()
            guard let c = openCase(caseID, as: actor).value else { throw CaseUnavailable(reason: .caseMissing, intended: caseID.uuidString) }
            let flags = try reviewFlags(in: caseID, as: actor).get()
            let issued = try db.query("SELECT COUNT(*) FROM report_issues WHERE case_id = ? AND status = 'issued';", [.text(caseID.uuidString)]).first?.i(0) ?? 0
            let rev = try db.query("SELECT COALESCE(MAX(index_revision), 0) FROM coverage_index WHERE case_id = ?;", [.text(caseID.uuidString)]).first?.i(0) ?? 0
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            let input = CaseBoardInput(
                caseID: caseID, caseRevision: c.revision, question: c.setup.question.isEmpty ? c.setup.title : c.setup.question, closed: try isClosed(caseID),
                chronology: try chronology(in: caseID, as: actor).get(), people: try people(in: caseID, as: actor).get(),
                identity: try identityDecisions(in: caseID, as: actor).get(), findings: try findingRecords(db, caseID).map { $0.hiding(hidden) },
                conflicts: try conflicts(in: caseID, as: actor).get(), requests: try requestRecords(db, caseID), enquiries: try enquiryRecords(db, caseID),
                flags: flags, coverage: CaseCoverage(indexRevision: rev, entries: try computeCoverage(db, caseID, hiding: hidden)),
                pageGaps: try pageGaps(db, caseID, hiding: hidden),
                issuedReports: issued)
            return CaseBoardProjection.make(input, now: now)
        }
    }

    /// Open what a link names, as it is now. The case must exist and be readable by the actor; the record must be in
    /// that case. Nothing else is opened in its place.
    func resolve(_ link: CaseDeepLink, as actor: CaseActor) -> CaseOutcome<CaseLinkArrival> {
        outcome(link.recordID.uuidString) {
            let c = try openCase(link.caseID, as: actor).get()
            let db = try ledger()
            let missing = CaseUnavailable(reason: .recordMissing, intended: link.recordID.uuidString)
            let target: CaseLinkTarget
            switch link.kind {
            case .request, .requestItem:
                guard let r = try requestRecords(db, link.caseID).first(where: { $0.id == link.recordID }) else { throw missing }
                let item = link.itemID.flatMap { id in r.items.first { $0.id == id } }
                if link.itemID != nil && item == nil { throw missing }
                target = .request(r, item: item)
            case .finding:
                guard let f = try findingRecords(db, link.caseID).first(where: { $0.id == link.recordID }) else { throw missing }
                target = .finding(f.hiding(try hiddenEvidence(db, link.caseID, from: actor)))
            case .conflict:
                guard let x = try conflicts(in: link.caseID, as: actor).get().first(where: { $0.id == link.recordID }) else { throw missing }
                target = .conflict(x)
            case .enquiry:
                guard let x = try enquiryRecords(db, link.caseID).first(where: { $0.id == link.recordID }) else { throw missing }
                target = .enquiry(x)
            case .evidence:
                guard try caseOf(evidence: link.recordID) == link.caseID else { throw missing }
                target = .evidence(try evidence(link.recordID, as: actor).get())
            case .flag:
                guard let x = try reviewFlags(in: link.caseID, includeClosed: true, as: actor).get().first(where: { $0.id == link.recordID }) else { throw missing }
                target = .flag(x)
            case .chronology:
                guard let x = try chronology(in: link.caseID, as: actor).get().first(where: { $0.id == link.recordID }) else { throw missing }
                target = .chronology(x)
            }
            return CaseLinkArrival(target: target, caseChanged: c.revision != link.caseRevision, returnTo: link.returnTo)
        }
    }
}

nonisolated extension CaseOutcome {
    /// The value, or the unavailable reason thrown (inside a store call that turns it back into an outcome).
    func get() throws -> T {
        switch self {
        case .available(let v): return v
        case .unavailable(let u): throw u
        }
    }
}
