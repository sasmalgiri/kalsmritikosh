//
//  CaseStoreReport.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S6 · Produce and verify a report (inv.findings) — review is separate from
//  issue:
//    • review: the approved findings with their passages for and against, limits, coverage limits and exhibits, for a
//      recipient chosen from the case's recipients, in a chosen output language (apart from the interface language and
//      the evidence languages); the preview lists every occurrence of withheld material before anything is made;
//    • issue: references and permissions are checked again; withheld words are removed from a redacted derivative (never
//      drawn), the PDF is made on this device (Core Text, so the same code runs on iPhone, iPad and in the Mac tests) with
//      "Page x of y" on every page and source references (title, version, page/time/row, SHA-256); the PDF is read back
//      (page count, pagination, references, withheld words absent) BEFORE it is kept; then an immutable issue record tied
//      to the actual bytes, recipient, version, language, template and redactions, and a receipt whose digest covers it;
//    • a failed export is recorded as failed with no receipt; a reissue is a new version and the earlier copy stays;
//    • a shared copy is checked against its receipt after export.
//

import Foundation
import CoreGraphics
import CoreText
import CryptoKit
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated struct CaseReportDraft: Sendable, Equatable {
    var recipient: String
    /// The output language (BCP-47), apart from the interface language and each source's evidence language.
    var language: String
    var template: String = "inv.findings"
    var findingIDs: [UUID]
    var exhibitIDs: [UUID] = []
    /// Words or phrases withheld from this recipient (names, account numbers …): removed from the issued copy.
    var redactions: [String] = []
    /// Professional job records (§8: a memo, a production set, a referral, a copy for editing …), each accepted at its
    /// newest revision; the template is the job's ID.
    var jobRecordIDs: [UUID] = []
}

nonisolated struct CaseReportReference: Sendable, Equatable, Codable {
    let label: String
    let evidenceID: UUID
    let title: String
    let version: Int
    let part: Int
    let sha256: String
    let locator: String
    let start: Double
    let end: Double
}

nonisolated enum CaseReportProblem: Sendable, Equatable {
    case noFindings
    case findingNotApproved(UUID)
    case findingNeedsReview(UUID)
    case recipientNotInCase(String)
    case referenceNotCurrent(UUID)
    /// W1: a reference quotes text that a person's later approval corrected (the page itself unchanged).
    case referenceTextChanged(UUID)
    case exhibitNotInCase(UUID)
    /// S7: decisions made on two devices while apart wait for a person's choice before anything is issued.
    case competingDecisions(Int)
    /// A job record not accepted by a reviewer at its newest revision (or not in this case).
    case recordNotAccepted(UUID)
    /// A restricted record never leaves the case.
    case restrictedRecord(UUID)
    /// A restricted item (a health paper, a sensitive family paper, a restricted record's evidence) or text read from it:
    /// out of the case only when included on purpose for a recipient allowed to see it — and never by someone who may
    /// not open it.
    case restrictedEvidence(UUID)
    /// A profession's rule (CaseProfessionRules / the store's rules across records), by its stable rule ID.
    case professional(String)
}

nonisolated struct CaseWithheldMatch: Sendable, Equatable { let term: String; let excerpt: String }

nonisolated struct CaseIssuePreview: Sendable, Equatable {
    let lines: [CaseReportLine]
    let references: [CaseReportReference]
    let withheld: [CaseWithheldMatch]
    let problems: [CaseReportProblem]
    let findings: [CaseReportFindingRef]
}

nonisolated struct CaseReportFindingRef: Sendable, Equatable, Codable { let id: UUID; let revision: Int }

nonisolated struct CaseReportLine: Sendable, Equatable {
    enum Style: Sendable, Equatable { case title, heading, body, small }
    let style: Style
    let text: String
}

/// The record kept for each issue (and each failed attempt); never changed.
nonisolated struct CaseReportIssue: Sendable, Equatable, Identifiable {
    let id: UUID
    let caseID: UUID
    let version: Int
    let issued: Bool
    let failure: String?
    let recipient: String
    let language: String
    let template: String
    let sha256: String?
    let byteSize: Int?
    let pageCount: Int?
    let redactionCount: Int
    let findings: [CaseReportFindingRef]
    let references: [CaseReportReference]
    let supersedes: UUID?
    let receipt: CaseReportReceipt?
    let actor: String
    let at: Date
}

/// The receipt: what was issued, to whom, from which findings and sources, in which bytes — and its own digest.
/// Withheld words are represented by their SHA-256, never written.
nonisolated struct CaseReportReceipt: Sendable, Equatable, Codable {
    let issueID: UUID
    let caseID: UUID
    let version: Int
    let recipient: String
    let language: String
    let template: String
    let sha256: String
    let byteSize: Int
    let pageCount: Int
    let redactionDigests: [String]
    let findings: [CaseReportFindingRef]
    let references: [CaseReportReference]
    let supersedes: UUID?
    let issuedBy: String
    let issuedAt: Double
    var digest: String = ""

    func computedDigest() -> String {
        var copy = self; copy.digest = ""
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        let data = (try? e.encode(copy)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    var isIntact: Bool { digest == computedDigest() }
}

/// What reading the exported copy back found.
nonisolated struct CaseReportCheck: Sendable, Equatable {
    let bytesMatchReceipt: Bool
    let receiptIntact: Bool
    let pageCount: Int
    let paginationOK: Bool
    let referencesFound: Bool
    let withheldAbsent: Bool
    var passed: Bool { bytesMatchReceipt && receiptIntact && paginationOK && referencesFound && withheldAbsent }
}

// MARK: - Review (preview)

extension CaseStore {

    func previewReport(_ draft: CaseReportDraft, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseIssuePreview> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            return try buildPreview(try expandedDraft(draft, caseID), caseID, actor, version: try nextReportVersion(try ledger(), caseID), date)
        }
    }

    func nextReportVersion(_ db: CaseSQL, _ caseID: UUID) throws -> Int {
        (try db.query("SELECT COALESCE(MAX(version), 0) FROM report_issues WHERE case_id = ? AND status = 'issued';", [.text(caseID.uuidString)]).first?.i(0) ?? 0) + 1
    }

    private func buildPreview(_ d: CaseReportDraft, _ caseID: UUID, _ actor: CaseActor, version: Int, _ date: Date) throws -> CaseIssuePreview {
        let db = try ledger()
        let c = try openCase(caseID, as: actor).get()
        let lang = d.language
        func t(_ k: String, _ e: String) -> String { ViewerText.text(k, e, language: lang) }
        var problems: [CaseReportProblem] = []
        // Restricted items this output may not carry (and items this person may not open): never written into it.
        let blocked = try blockedInOutput(db, d, caseID, actor)
        hidingEvidence = blocked
        defer { hidingEvidence = [] }
        func isBlocked(_ id: UUID) -> Bool { blocked.contains(id.uuidString.uppercased()) }
        if !c.setup.recipients.contains(d.recipient) { problems.append(.recipientNotInCase(d.recipient)) }
        if d.findingIDs.isEmpty && d.jobRecordIDs.isEmpty { problems.append(.noFindings) }
        var findings: [CaseFindingRecord] = []
        for id in d.findingIDs {
            guard let f = try findingRecord(db, id, revision: nil), try findingCase(id) == caseID else { problems.append(.findingNotApproved(id)); continue }
            if f.status == .needsReview { problems.append(.findingNeedsReview(id)) } else if f.status != .approved { problems.append(.findingNotApproved(id)) }
            findings.append(f)
        }
        var lines: [CaseReportLine] = [
            .init(style: .title, text: (CaseJobCatalog.definition(d.template) != nil && d.template != "inv.findings"
                                        ? ProfessionalJobWords.title(d.template, language: lang) : t("report.title", "Investigation report")) + " — " + c.setup.title),
            .init(style: .small, text: ViewerText.format("report.meta", "Version %1$@ · for %2$@ · prepared by %3$@ on %4$@", language: lang,
                                                       String(version), d.recipient, actor.name, Self.isoDay(date))),
            .init(style: .small, text: t("report.noAI", "Prepared on this device from the case's own records; no AI was used.")),
            .init(style: .heading, text: t("report.question", "Question")),
            .init(style: .body, text: c.setup.question.isEmpty ? c.setup.title : c.setup.question),
        ]
        var refs: [CaseReportReference] = []
        func ref(_ x: CaseCitation) throws -> String {
            // The cited part by its own occurrence (never another part with the same bytes); then — for a citation pinned to
            // an approved text version — that text still current with the same digest (a correction of the text, the scan
            // unchanged byte for byte, makes it stale).
            if try newestPart(db, x.evidenceID, version: x.version, part: x.part) == nil { problems.append(.referenceNotCurrent(x.id)) }
            else if try !citationTextIsCurrent(db, caseID, x) { problems.append(.referenceTextChanged(x.id)) }
            let title = try db.query("SELECT title FROM evidence WHERE id = ?;", [.text(x.evidenceID.uuidString)]).first?.s(0) ?? ""
            let label = "R\(refs.count + 1)"
            refs.append(CaseReportReference(label: label, evidenceID: x.evidenceID, title: title, version: x.version, part: x.part, sha256: x.partSHA,
                                            locator: x.locator.rawValue, start: x.start, end: x.end))
            return "[\(label)]"
        }
        for (n, f) in findings.enumerated() {
            lines.append(.init(style: .heading, text: ViewerText.format("report.finding", "Finding %1$@: %2$@", language: lang, String(n + 1), f.question)))
            lines.append(.init(style: .body, text: f.text))
            let approval = f.decisions.last { $0.revision == f.revision && $0.decision == "approved" }
            if let a = approval {
                let line = ViewerText.format("report.approved", "Revision %1$@, approved by %2$@ on %3$@", language: lang, String(f.revision), a.actor, Self.isoDay(a.at))
                lines.append(.init(style: .small, text: line + (a.solo ? " " + t("report.solo", "(solo review: no other reviewer in the case)") : "")))
            }
            let groups: [(String, [CaseCitation])] = [
                (t("report.for", "Evidence for"), f.citations.filter { $0.stance == .supports }),
                (t("report.against", "Evidence against or checked against"), f.citations.filter { $0.stance == .contradicts }),
                (t("report.context", "Context"), f.citations.filter { $0.stance == .context || $0.stance == .accountA || $0.stance == .accountB }),
            ]
            for (label, cites) in groups where !cites.isEmpty {
                lines.append(.init(style: .body, text: label + ":"))
                for x in cites {
                    if isBlocked(x.evidenceID) { problems.append(.restrictedEvidence(x.evidenceID)); continue }
                    lines.append(.init(style: .body, text: "\(try ref(x)) “\(x.quote)”"))
                }
            }
            if f.balance == .onlySupporting { lines.append(.init(style: .small, text: t("report.noContrary", "No contrary evidence is linked to this finding."))) }
            if !f.limits.isEmpty { lines.append(.init(style: .body, text: t("report.limits", "Limits") + ": " + f.limits)) }
        }
        let jobPart = try jobSections(d, caseID, lang, ref)
        lines += jobPart.lines; problems += jobPart.problems
        let jobRefs = jobPart.refs
        lines.append(.init(style: .heading, text: t("report.limitations", "What the case could not read")))
        let allLimits = try computeCoverage(db, caseID).filter { $0.status != .read }
        let limits = allLimits.filter { !isBlocked($0.evidenceID) }
        if allLimits.isEmpty { lines.append(.init(style: .body, text: t("report.allRead", "Every source in the case was read."))) }
        if limits.count < allLimits.count {
            lines.append(.init(style: .body, text: ViewerText.format("report.restrictedLimits", "%1$@ restricted item(s) are not described in this report.",
                                                                   language: lang, String(allLimits.count - limits.count))))
        }
        for e in limits {
            let parts = e.unreadParts.map(String.init).joined(separator: ", ")
            lines.append(.init(style: .body, text: "\(e.title) — \(Self.coverageWord(e.status, lang))" + (parts.isEmpty ? "" : " (\(parts))")))
        }
        for g in try pageGaps(db, caseID, hiding: blocked) {
            lines.append(.init(style: .body, text: ViewerText.format("report.gap", "%1$@: page %2$@ of %3$@ is not in the case", language: lang, g.title, String(g.page), String(g.of))))
        }
        if !c.setup.exclusions.isEmpty { lines.append(.init(style: .body, text: t("report.exclusions", "Excluded from the case") + ": " + c.setup.exclusions)) }
        if !d.exhibitIDs.isEmpty {
            lines.append(.init(style: .heading, text: t("report.exhibits", "Exhibits")))
            for (i, id) in d.exhibitIDs.enumerated() {
                guard try caseOf(evidence: id) == caseID else { problems.append(.exhibitNotInCase(id)); continue }
                if isBlocked(id) { problems.append(.restrictedEvidence(id)); continue }
                let newest = try newestParts(db, id)
                let title = try db.query("SELECT title FROM evidence WHERE id = ?;", [.text(id.uuidString)]).first?.s(0) ?? ""
                let digests = newest.parts.map { String($0.sha.prefix(16)) }.joined(separator: ", ")
                lines.append(.init(style: .body, text: "E\(i + 1). \(title) — v\(newest.version), SHA-256 \(digests)"))
            }
        }
        lines.append(.init(style: .heading, text: t("report.references", "Source references")))
        for r in refs {
            lines.append(.init(style: .small, text: "[\(r.label)] \(r.title) — v\(r.version), \(Self.place(r, lang)) — SHA-256 \(r.sha256)"))
        }
        var withheld: [CaseWithheldMatch] = []
        for term in d.redactions.map({ $0.trimmingCharacters(in: .whitespaces) }) where !term.isEmpty {
            for l in lines where l.text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                withheld.append(CaseWithheldMatch(term: term, excerpt: String(l.text.prefix(160))))
            }
        }
        let competing = try openSyncConflictCount(db, caseID)
        if competing > 0 { problems.append(.competingDecisions(competing)) }
        lines.append(.init(style: .heading, text: t("report.signoff", "Sign-off")))
        lines.append(.init(style: .body, text: ViewerText.format("report.signoff.issuer", "Issued by %1$@ on %2$@", language: lang, actor.name, Self.isoDay(date))))
        var seen: [CaseReportProblem] = []
        for p in problems where !seen.contains(p) { seen.append(p) }
        return CaseIssuePreview(lines: lines, references: refs, withheld: withheld, problems: seen,
                                 findings: findings.map { CaseReportFindingRef(id: $0.id, revision: $0.revision) } + jobRefs)
    }

    private func findingCase(_ id: UUID) throws -> UUID? {
        try ledger().query("SELECT case_id FROM findings WHERE id = ?;", [.text(id.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:))
    }

    nonisolated static func isoDay(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    nonisolated static func coverageWord(_ s: CaseCoverageStatus, _ lang: String) -> String {
        switch s {
        case .read: return ViewerText.text("coverage.read", "read", language: lang)
        case .partlyRead: return ViewerText.text("coverage.partly", "partly read", language: lang)
        case .inaccessible: return ViewerText.text("coverage.inaccessible", "not read", language: lang)
        case .outOfScope: return ViewerText.text("coverage.outOfScope", "outside the case's scope", language: lang)
        }
    }

    /// "page 2", "01:12–01:20", "rows 4–6" in the output language.
    nonisolated static func place(_ r: CaseReportReference, _ lang: String) -> String {
        switch CaseLocatorKind(rawValue: r.locator) ?? .page {
        case .page: return ViewerText.format("place.page", "page %1$@", language: lang, String(r.locator == "page" && r.start > 1 ? Int(r.start) : r.part))
        case .time: return ViewerText.format("place.time", "part %1$@, %2$@–%3$@", language: lang, String(r.part), clock(r.start), clock(r.end))
        case .row: return ViewerText.format("place.row", "row %1$@", language: lang, String(Int(r.start)))
        }
    }

    nonisolated static func clock(_ s: Double) -> String {
        let t = Int(s.rounded(.down))
        return String(format: "%02d:%02d", t / 60, t % 60)
    }
}

// MARK: - Issue, export, check

extension CaseStore {

    /// Issue the reviewed report: refuses while the preview has a problem; renders, reads back, records, seals.
    func issueReport(_ given: CaseReportDraft, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseReportIssue> {
        let draft = (try? expandedDraft(given, caseID)) ?? given
        let staged: CaseOutcome<(CaseIssuePreview, Int, CaseAccessRole, UUID?, String)> = outcome(caseID.uuidString) {
            let role = try require(.export, actor, caseID)
            let db = try ledger()
            let version = try nextReportVersion(db, caseID)
            let preview = try buildPreview(try expandedDraft(draft, caseID), caseID, actor, version: version, date)
            guard preview.problems.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "report review") }
            let previous = try db.query("SELECT id FROM report_issues WHERE case_id = ? AND status = 'issued' ORDER BY version DESC LIMIT 1;",
                                        [.text(caseID.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:))
            let title = try openCase(caseID, as: actor).get().setup.title
            return (preview, version, role, previous, title)
        }
        guard case .available(let (preview, version, role, previous, title)) = staged else {
            return .unavailable(staged.unavailable ?? CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
        let id = UUID()
        let redacted = preview.lines.map { CaseReportLine(style: $0.style, text: Self.redact($0.text, draft.redactions, draft.language)) }
        let footer = { (page: Int, of: Int) -> String in
            "\(title) · v\(version) · " + ViewerText.format("report.page", "Page %1$@ of %2$@", language: draft.language, String(page), String(of))
        }
        let pdf = CaseReportPDF.render(redacted, title: title, footer: footer)
        let check = Self.checkPDF(pdf, references: preview.references, redactions: draft.redactions, language: draft.language)
        let failure: String?
        if CaseStoreFaults.hit(.reportWrite) { failure = "write" }
        else if !(check.paginationOK && check.referencesFound && check.withheldAbsent) { failure = "readBack" }
        else { failure = nil }
        if let failure {
            _ = recordIssue(id, caseID, version, draft, preview, failure: failure, object: nil, pdf: nil, pages: nil, previous: previous, role, actor, date)
            return .unavailable(CaseUnavailable(reason: .interrupted, intended: "report"))
        }
        let name = "report-\(id.uuidString.lowercased()).kenc"
        let plain = FileManager.default.temporaryDirectory.appendingPathComponent("case-report-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: plain) }
        do {
            try pdf.write(to: plain)
            _ = try encryptedObject(from: plain, name: name)
        } catch {
            _ = recordIssue(id, caseID, version, draft, preview, failure: "write", object: nil, pdf: nil, pages: nil, previous: previous, role, actor, date)
            return .unavailable(CaseUnavailable(reason: .interrupted, intended: "report"))
        }
        return recordIssue(id, caseID, version, draft, preview, failure: nil, object: name, pdf: pdf, pages: check.pageCount, previous: previous, role, actor, date)
    }

    static func redact(_ text: String, _ terms: [String], _ lang: String) -> String {
        var out = text
        let mark = ViewerText.text("report.withheld", "[withheld]", language: lang)
        for term in terms.map({ $0.trimmingCharacters(in: .whitespaces) }) where !term.isEmpty {
            while let r = out.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) { out.replaceSubrange(r, with: mark) }
        }
        return out
    }

    private func recordIssue(_ id: UUID, _ caseID: UUID, _ version: Int, _ d: CaseReportDraft, _ p: CaseIssuePreview, failure: String?, object: String?,
                             pdf: Data?, pages: Int?, previous: UUID?, _ role: CaseAccessRole, _ actor: CaseActor, _ date: Date) -> CaseOutcome<CaseReportIssue> {
        outcome(id.uuidString) {
            let db = try ledger()
            var receipt: CaseReportReceipt?
            let sha = pdf.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
            if let pdf, let sha, let pages {
                var r = CaseReportReceipt(issueID: id, caseID: caseID, version: version, recipient: d.recipient, language: d.language, template: d.template,
                                          sha256: sha, byteSize: pdf.count, pageCount: pages,
                                          redactionDigests: d.redactions.map { SHA256.hash(data: Data($0.utf8)).map { String(format: "%02x", $0) }.joined() },
                                          findings: p.findings, references: p.references, supersedes: previous, issuedBy: actor.name,
                                          issuedAt: date.timeIntervalSince1970)
                r.digest = r.computedDigest()
                receipt = r
            }
            try transaction(db) {
                try db.exec("""
                    INSERT INTO report_issues (id, case_id, version, status, failure, recipient, language, template, object_file, sha256, byte_size, page_count,
                        redactions_json, findings_json, references_json, supersedes, receipt_json, actor, role, at, tz) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                    """, [.text(id.uuidString), .text(caseID.uuidString), .int(Int64(version)), .text(failure == nil ? "issued" : "failed"),
                          failure.map { .text($0) } ?? .null, .text(d.recipient), .text(d.language), .text(d.template), object.map { .text($0) } ?? .null,
                          sha.map { .text($0) } ?? .null, pdf.map { .int(Int64($0.count)) } ?? .null, pages.map { .int(Int64($0)) } ?? .null,
                          .text(Self.encode(d.redactions)), .text(Self.encode(p.findings)), .text(Self.encode(p.references)),
                          previous.map { .text($0.uuidString) } ?? .null, receipt.map { .text(Self.encode($0)) } ?? .null,
                          .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970), .text(Self.zone())])
                let what = failure == nil ? "reportIssued" : "reportFailed"
                try log(db, caseID, what, actor, role, "v\(version) to \(d.recipient) (\(d.language))" + (failure.map { ": " + $0 } ?? ""), date)
            }
            guard let issue = try issueRecords(db, caseID).first(where: { $0.id == id }) else { throw CaseUnavailable(reason: .recordMissing, intended: nil) }
            return issue
        }
    }

    func issueRecords(_ db: CaseSQL, _ caseID: UUID) throws -> [CaseReportIssue] {
        let rows = try db.query("""
            SELECT id, version, status, failure, recipient, language, template, sha256, byte_size, page_count, redactions_json, findings_json,
                   references_json, supersedes, receipt_json, actor, at FROM report_issues WHERE case_id = ? ORDER BY at, rowid;
            """, [.text(caseID.uuidString)])
        let dec = JSONDecoder()
        return rows.compactMap { (r: [CaseSQL.Value]) -> CaseReportIssue? in
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
            let redactions = (try? dec.decode([String].self, from: Data((r.s(10) ?? "[]").utf8))) ?? []
            let findings = (try? dec.decode([CaseReportFindingRef].self, from: Data((r.s(11) ?? "[]").utf8))) ?? []
            let refs = (try? dec.decode([CaseReportReference].self, from: Data((r.s(12) ?? "[]").utf8))) ?? []
            let receipt = r.s(14).flatMap { try? dec.decode(CaseReportReceipt.self, from: Data($0.utf8)) }
            return CaseReportIssue(id: id, caseID: caseID, version: r.i(1) ?? 0, issued: r.s(2) == "issued", failure: r.s(3), recipient: r.s(4) ?? "",
                                   language: r.s(5) ?? "", template: r.s(6) ?? "", sha256: r.s(7), byteSize: r.i(8), pageCount: r.i(9),
                                   redactionCount: redactions.count, findings: findings, references: refs,
                                   supersedes: r.s(13).flatMap(UUID.init(uuidString:)), receipt: receipt, actor: r.s(15) ?? "", at: r.date(16) ?? Date())
        }
    }

    func reportIssues(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseReportIssue]> {
        outcome(caseID.uuidString) { _ = try require(.read, actor, caseID); return try issueRecords(try ledger(), caseID) }
    }

    /// Write the issued copy to `destination` (for sharing) and check it there against its receipt. Export rights, and
    /// an open case, are needed now (a revoked role cannot make a new copy).
    func exportIssued(_ issueID: UUID, to destination: URL, as actor: CaseActor) -> CaseOutcome<CaseReportCheck> {
        outcome(issueID.uuidString) {
            let db = try ledger()
            guard let r = try db.query("SELECT case_id, object_file, redactions_json, language FROM report_issues WHERE id = ? AND status = 'issued';",
                                       [.text(issueID.uuidString)]).first,
                  let caseID = r.s(0).flatMap(UUID.init(uuidString:)), let object = r.s(1) else {
                throw CaseUnavailable(reason: .recordMissing, intended: issueID.uuidString)
            }
            _ = try require(.export, actor, caseID)
            try decryptObject(object, to: destination)
            return try check(issueID, file: destination, caseID: caseID)
        }
    }

    /// Check a copy (an exported file, one sent back) against the issue's receipt.
    func checkIssued(_ issueID: UUID, file: URL, as actor: CaseActor) -> CaseOutcome<CaseReportCheck> {
        outcome(issueID.uuidString) {
            guard let caseID = try ledger().query("SELECT case_id FROM report_issues WHERE id = ?;", [.text(issueID.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: issueID.uuidString)
            }
            _ = try require(.read, actor, caseID)
            return try check(issueID, file: file, caseID: caseID)
        }
    }

    private func check(_ issueID: UUID, file: URL, caseID: UUID) throws -> CaseReportCheck {
        guard let issue = try issueRecords(try ledger(), caseID).first(where: { $0.id == issueID }), let receipt = issue.receipt else {
            throw CaseUnavailable(reason: .recordMissing, intended: issueID.uuidString)
        }
        let data = try Data(contentsOf: file)
        let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let redactions = try ledger().query("SELECT redactions_json FROM report_issues WHERE id = ?;", [.text(issueID.uuidString)]).first?.s(0)
            .flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) } ?? []
        let read = Self.checkPDF(data, references: receipt.references, redactions: redactions, language: receipt.language)
        return CaseReportCheck(bytesMatchReceipt: sha == receipt.sha256 && data.count == receipt.byteSize, receiptIntact: receipt.isIntact,
                               pageCount: read.pageCount, paginationOK: read.paginationOK && read.pageCount == receipt.pageCount,
                               referencesFound: read.referencesFound, withheldAbsent: read.withheldAbsent)
    }

    /// Read a PDF back: its pages say "Page x of y" in order, every reference label and digest is in it, no withheld word.
    nonisolated static func checkPDF(_ data: Data, references: [CaseReportReference], redactions: [String], language: String) -> CaseReportCheck {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(data: data) else {
            return CaseReportCheck(bytesMatchReceipt: true, receiptIntact: true, pageCount: 0, paginationOK: false, referencesFound: false, withheldAbsent: false)
        }
        let n = doc.pageCount
        var paginated = n > 0
        var all = ""
        for i in 0..<n {
            let s = doc.page(at: i)?.string ?? ""
            all += s + "\n"
            let footer = ViewerText.format("report.page", "Page %1$@ of %2$@", language: language, String(i + 1), String(n))
            if !s.contains(footer) { paginated = false }
        }
        let flat = all.components(separatedBy: .whitespacesAndNewlines).joined()
        let refsOK = references.allSatisfy { flat.contains("[\($0.label)]") && flat.contains($0.sha256) }
        let folded = CaseStore.fold(flat)
        let clean = redactions.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.allSatisfy {
            !folded.contains(CaseStore.fold($0.components(separatedBy: .whitespacesAndNewlines).joined()))
        }
        return CaseReportCheck(bytesMatchReceipt: true, receiptIntact: true, pageCount: n, paginationOK: paginated, referencesFound: refsOK, withheldAbsent: clean)
        #else
        return CaseReportCheck(bytesMatchReceipt: true, receiptIntact: true, pageCount: 0, paginationOK: false, referencesFound: false, withheldAbsent: false)
        #endif
    }
}

// MARK: - PDF (Core Text: the same on iPhone, iPad and the Mac tests)

nonisolated enum CaseReportPDF {
    static let page = CGRect(x: 0, y: 0, width: 595, height: 842)      // A4 in points
    static let body = CGRect(x: 56, y: 72, width: 483, height: 714)

    static func attributed(_ lines: [CaseReportLine]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let black = CGColor(gray: 0, alpha: 1)
        for l in lines {
            let size: CGFloat
            switch l.style { case .title: size = 18; case .heading: size = 13; case .body: size = 11; case .small: size = 9 }
            let name = l.style == .title || l.style == .heading ? "Helvetica-Bold" : "Helvetica"
            let font = CTFontCreateWithName(name as CFString, size, nil)
            // Report theme (owner 2026-12-20, ReportTheme in SyncCore) — the title white on a blue band (18 pt bold), headings
            // blue, body text black.
            let colour: CGColor = l.style == .title ? ReportTheme.onPrimary.cgColor : (l.style == .heading ? ReportTheme.primary.cgColor : black)
            var attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                        NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour]
            if l.style == .title {
                attrs[ReportTheme.bandKey] = ReportTheme.Band.title.rawValue
                var before: CGFloat = 6, after: CGFloat = 10
                attrs[NSAttributedString.Key(kCTParagraphStyleAttributeName as String)] = withUnsafePointer(to: &before) { b in
                    withUnsafePointer(to: &after) { a in
                        let settings = [CTParagraphStyleSetting(spec: .paragraphSpacingBefore, valueSize: MemoryLayout<CGFloat>.size, value: b),
                                        CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: a)]
                        return CTParagraphStyleCreate(settings, settings.count)
                    }
                }
            }
            out.append(NSAttributedString(string: l.text + "\n" + (l.style == .heading || l.style == .title ? "" : "\n"), attributes: attrs))
        }
        return out
    }

    static func render(_ lines: [CaseReportLine], title: String, footer: (Int, Int) -> String) -> Data {
        let text = attributed(lines)
        let setter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
        // First pass: the page breaks.
        var ranges: [CFRange] = []
        var start = 0
        let length = text.length
        while start < length {
            let path = CGPath(rect: body, transform: nil)
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else { break }
            ranges.append(CFRange(location: start, length: visible.length))
            start += visible.length
        }
        if ranges.isEmpty { ranges = [CFRange(location: 0, length: 0)] }
        let data = NSMutableData()
        var box = page
        let info = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Investigations Made Easy"] as CFDictionary
        guard let consumer = CGDataConsumer(data: data as CFMutableData), let ctx = CGContext(consumer: consumer, mediaBox: &box, info) else { return Data() }
        let small = CTFontCreateWithName("Helvetica" as CFString, 8, nil)
        for (i, r) in ranges.enumerated() {
            ctx.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(setter, r, CGPath(rect: body, transform: nil), nil)
            ReportTheme.drawBands(frame, text: text, left: body.minX - 6, right: body.maxX + 6, in: ctx)
            CTFrameDraw(frame, ctx)
            let foot = NSAttributedString(string: footer(i + 1, ranges.count),
                                          attributes: [NSAttributedString.Key(kCTFontAttributeName as String): small,
                                                       NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.3, alpha: 1)])
            let line = CTLineCreateWithAttributedString(foot)
            ctx.textPosition = CGPoint(x: body.minX, y: 40)
            CTLineDraw(line, ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }
}
