//
//  ProcedureOutputs.swift
//  Kalsmritikosh
//
//  CS5 (D) — the output templates the CS4 pilot packs declare, produced as documents through the frozen export path:
//    India court-linked matter: "in.cl.chronology" (hearings and orders) and "in.cl.dates" (supplied, calculated and
//    confirmed dates, kept apart);
//    England and Wales investigation: "gb-ew.register" (enquiries and their actions) and "gb-ew.decisionLog".
//  A template is produced only for a case whose pinned pack offers it (a general-workflow case gets none). The words are
//  the export language's; names, references, dates as written and sources stay as recorded. Each issue records the
//  template id and version with the output.
//

import Foundation
import os

public nonisolated enum ProcedureOutputError: LocalizedError, Equatable, Sendable {
    case notOffered(String)
    public var errorDescription: String? {
        switch self {
        case .notOffered(let t):
            return String(format: CaseContextText.text("procout.notOffered", "This case's procedure does not offer the output “%@”."), t)
        }
    }
}

public actor ProcedureOutputService {
    private let database: Database
    private let procedures: CaseProcedureService
    private let outputs: CaseOutputService

    public init(database: Database, procedures: CaseProcedureService, outputs: CaseOutputService) {
        self.database = database; self.procedures = procedures; self.outputs = outputs
    }

    /// The templates the case's pinned pack offers for its assignment (none on the general workflow).
    public func offered(caseID: UUID) async throws -> [ProcedureOutputTemplate] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await procedures.state(caseID: caseID).resolution.spec?.outputs ?? []
    }

    /// The template's text for the case, in the language lookups speak now.
    public func render(caseID: UUID, templateID: String) async throws -> String {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await compose(caseID: caseID, templateID: templateID).text
    }

    /// The text and the source references it prints. Form standards §A6 — the four pack templates print sources only as
    /// the person recorded them (a date's or a hearing's source reference, a decision's source): none is linked to a
    /// document of the case, so each is a manual reference, recorded as such in the issue's manifest.
    func compose(caseID: UUID, templateID: String) async throws -> (text: String, references: [CaseOutputSourceReference]) {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        var refs: [CaseOutputSourceReference] = []
        func manual(_ r: String?) { if let r, !r.isEmpty { refs.append(CaseOutputSourceReference(sourceVersionID: nil, locator: r)) } }
        // §B1 — an exhibit a return names is a document of the case at its version: cited, so the issue rechecks it.
        func exhibit(_ i: CaseExaminedInput) {
            let v = UUID(uuidString: i.id)
            guard !refs.contains(where: { $0.sourceVersionID != nil && $0.sourceVersionID == v }) else { return }
            refs.append(CaseOutputSourceReference(sourceVersionID: v, locator: i.label ?? i.id))
        }
        guard let t = try await offered(caseID: caseID).first(where: { $0.id == templateID }) else { throw ProcedureOutputError.notOffered(templateID) }
        let s = try await procedures.state(caseID: caseID)
        var o = "# \(t.label.text)\n\n" + CaseContextText.text("issue.block.procedure", "Procedure") + ": \(s.statement)\n\n"
        switch templateID {
        case "in.cl.chronology":
            let rows = try await procedures.chronology(caseID: caseID)
            if rows.isEmpty { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
            for (r, supplied) in rows {
                let kind = r.recordKind == .order ? CaseContextText.text("procout.order", "Order") : CaseContextText.text("procout.hearing", "Hearing")
                let when = supplied.map { $0.dateText ?? Self.day($0.date) } ?? "—"
                let what = r.field("summary") ?? r.field("purpose") ?? ""
                o += "- \(when) · \(kind) — \(what)" + (supplied?.sourceRef.map { " [\($0)]" } ?? "") + "\n"
                manual(supplied?.sourceRef)
            }
        case "in.cl.dates":
            let dates = try await procedures.dates(caseID: caseID)
            for kind in CaseProcedureDateKind.allCases {
                o += "\n## \(kind.label)\n"
                let ofKind = dates.filter { $0.kind == kind }
                if ofKind.isEmpty { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
                for d in ofKind {
                    var line = "- \(d.dateText ?? Self.day(d.date)) — \(d.purpose)"
                    if let src = d.sourceRef { line += " [\(src)]"; manual(src) }
                    if let b = d.basisText { line += " · " + CaseContextText.text("procout.basis", "basis") + ": \(b)" }
                    if let why = d.reason { line += " · " + CaseContextText.text("procout.reason", "reason") + ": \(why)" }
                    if let by = d.confirmedBy { line += " · " + CaseContextText.text("procout.confirmedBy", "confirmed by") + " \(by)" }
                    if let a = d.authority { line += " · " + CaseContextText.text("procout.authority", "authority") + ": \(a)" }
                    o += line + "\n"
                }
            }
        case "gb-ew.register":
            // Form standards §B1 — a compact overview (every enquiry and action under its stable reference), then the
            // detailed action-return annex; an internal investigation adds its report (mandate, evidence basis,
            // limitations, findings, remedial owner, follow-up). Management decisions stay in the decision log.
            let reg = try await procedures.register(caseID: caseID)
            if reg.isEmpty { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
            for e in reg { o += RegisterText.overview(e) }
            if !reg.isEmpty { o += RegisterText.annex(reg) }
            if s.context.context?.assignmentID == "investigator.internal" {
                let mandate = try await procedures.caseFiles.caseHeader(caseID)?.purpose
                o += RegisterText.internalReport(reg, mandate: mandate)
            }
            for e in reg {
                for a in e.actions { for res in a.returns { for i in res.inputs where i.kind == "sourceVersion" { exhibit(i) } } }
            }
        case "gb-ew.decisionLog":
            let log = try await procedures.decisionLog(caseID: caseID)
            if log.isEmpty { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
            for r in log {
                let what = r.field("decision") ?? r.field("outcome") ?? r.kind
                o += "- \(Self.day(r.recordedAt)) — \(what)"
                o += " · " + CaseContextText.text("slice.common.decidedBy", "decided by") + " \(r.decidedBy ?? r.actor)"
                if (r.decidedBy ?? r.actor) != r.actor { o += " · " + CaseContextText.text("slice.common.recordedBy", "recorded by") + " \(r.actor)" }
                if let src = r.decisionSource { o += " · " + CaseContextText.text("procout.source", "source") + ": \(src)"; manual(src) }
                if let why = r.reason { o += " — \(why)" }
                o += "\n"
            }
        default:
            throw ProcedureOutputError.notOffered(templateID)
        }
        return (o, refs)
    }

    /// Issue a pack output through the frozen path: the template's id and version, the case and pack, the language and
    /// paper are recorded with the file.
    public func issue(caseID: UUID, templateID: String, format: CaseIssuedFormat, choice: CaseIssuanceChoice, interface: AppLanguage,
                      exportPreference: AppLanguage?, actor: String, to url: URL) async throws -> CaseOutputReceipt {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .export)
        guard let t = try await offered(caseID: caseID).first(where: { $0.id == templateID }) else { throw ProcedureOutputError.notOffered(templateID) }
        let issuance = try await outputs.resolveIssuance(caseID: caseID, deliverable: CaseDeliverable(templateID: t.id, version: t.version), choice: choice,
                                                         interface: interface, exportPreference: exportPreference)
        let composed = try await L10n.withLanguage(issuance.appLanguage) { try await compose(caseID: caseID, templateID: templateID) }
        let text = composed.text
        let pkg = try await outputs.prepareIssuedDocument(caseID: caseID, kind: .studioReport, format: format, issuance: issuance, actor: actor,
                                                          citations: CaseOutputService.citations([], adding: composed.references),
                                                          selection: "procedure output \(t.id)@\(t.version)",
                                                          references: composed.references) { text }
        return await outputs.writeRechecked(pkg, to: url)
    }

    static func day(_ d: Date) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }
}
