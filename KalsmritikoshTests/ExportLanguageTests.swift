//
//  ExportLanguageTests.swift
//  KalsmritikoshTests
//
//  Export language (CS5 follow-up): the case report's body, the claim table and the case-map export are written in the
//  export language through the frozen issuance path — the fixed words from the catalogue in that language; quotations,
//  names, document names and identifiers as written — and an issued report still verifies against its receipt (never
//  re-rendered). The interface stays English throughout. Throwaway ledgers; AI off.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Export language — report body, claim table and map export through the issuance", .serialized)
@MainActor
struct ExportLanguageTests {

    static func french() -> CaseIssuanceContext {
        var i = CaseIssuanceContext.testDefault
        i.language = AppLanguage.fr.rawValue
        i.languageSource = .chosen
        return i
    }

    static func fr(_ key: String, _ english: String) -> String {
        L10n.withLanguage(.fr) { CaseReportText.text(key, english) }
    }

    @Test("The case report issued in French on an English interface: fixed headings French, quotations and names as written; the issued bytes verify against the receipt, before and after a language switch")
    func caseReportInFrench() async throws {
        let r = try await SmartMapS11Tests().rig()
        let f = r.f
        _ = try await f.file.addJournal(caseID: f.caseID, kind: .chronology, text: "Second payment approved", eventDate: SmartMapS11Tests.day(2026, 3, 3),
                                        evidenceRef: nil, quote: "Paid again on 3 March", actor: "Ada")
        let (out, temp) = try s11Outputs(f)
        defer { try? FileManager.default.removeItem(at: temp) }
        let render: @Sendable (CaseFileSnapshot) -> String = { CaseFileDocuments.caseFileReport($0, by: "Ada") }
        let pkg = try await L10n.withLanguage(.en) {
            try await out.prepareReportDocument(caseID: f.caseID, format: .docx, actor: "Ada", issuance: Self.french(), render: render)
        }
        let headings = [("report.summary.heading", "Summary of findings"), ("report.prep.heading", "How this report was prepared"),
                        ("report.chronology.heading", "Chronology (investigator entries)"), ("report.limits.heading", "Unresolved questions and limitations"),
                        ("report.scope.heading", "Scope and plan")]
        for (key, english) in headings {
            let french = Self.fr(key, english)
            #expect(french != english, "the French catalogue has \(key)")
            #expect(pkg.text.contains("## " + french), "\(key) in French")
            #expect(!pkg.text.contains("## " + english), "\(key) not in English")
        }
        #expect(pkg.text.contains(Self.fr("report.cover.clientNotRecorded", "Client not recorded")))
        #expect(pkg.text.contains(Self.fr("report.chronology.what", "What happened")))
        // What the documents and the investigator wrote stays as written.
        #expect(pkg.text.contains("The supplier was paid twice") && pkg.text.contains("“The invoice total was 500 dollars.”"))
        #expect(pkg.text.contains("“Paid again on 3 March”") && pkg.text.contains("Second payment approved") && pkg.text.contains("invoice-a.txt"))
        #expect(pkg.manifest?.issuance?.language == "fr")
        // Issued, then verified against the receipt; a later switch of language changes nothing (no re-render).
        let url = temp.appendingPathComponent("rapport.docx")
        let receipt = await out.writeRechecked(pkg, to: url)
        #expect(receipt.status == .written && receipt.recorded, "\(receipt.summary)")
        let bytes = try Data(contentsOf: url)
        let issued = try #require(try await out.issuedOutputs(caseID: f.caseID).first)
        #expect(try await out.verifyIssued(outputID: issued.id, bytes: bytes) == .matches(outputID: issued.id, issuance: Self.french()))
        let later = try await L10n.withLanguage(.de) { try await out.verifyIssued(outputID: issued.id, bytes: bytes) }
        #expect(later == .matches(outputID: issued.id, issuance: Self.french()))
        // Not issued, the same report stays English.
        let plain = try await out.prepare(caseID: f.caseID, kind: .caseFileReport, route: .file, actor: "Ada", render: render)
        #expect(plain.text.contains("## Summary of findings"))
    }

    @Test("The claim table and the case-map export follow the export language; the wording, titles and quotes stay as written; the issuance is recorded")
    func claimTableAndMapInFrench() async throws {
        let r = try await SmartMapS11Tests().rig()
        let f = r.f
        let (out, temp) = try s11Outputs(f)
        defer { try? FileManager.default.removeItem(at: temp) }
        let claims = try await out.prepareClaimTable(caseID: f.caseID, persona: .journalist, actor: "Ada", issuance: Self.french())
        #expect(claims.text.contains(Self.fr("report.claims.wording", "Wording")) && !claims.text.contains("\"Wording\""), "\(claims.text.prefix(600))")
        #expect(claims.text.contains("The supplier was paid twice") && claims.text.contains("The invoice total was 500 dollars."))
        #expect(claims.manifest?.issuance?.language == "fr")
        // With no issuance given, the default is resolved for the claim table's own template (English interface here).
        let byDefault = try await L10n.withLanguage(.en) { try await out.prepareClaimTable(caseID: f.caseID, persona: .journalist, actor: "Ada") }
        #expect(byDefault.manifest?.issuance?.templateID == "claimTable" && byDefault.manifest?.issuance?.recipient.kind == .internalFile)

        let load = await r.map.load(caseID: f.caseID, generation: 1)
        let projection = try #require(load.projection)
        let view = CaseMapViewFilter.apply(projection, view: .overview, filter: CaseMapFilter(collapsed: []))
        let req = CaseMapExportRequest(projection: projection, placements: load.placements, shown: view.shown, links: view.links, selection: nil,
                                       viewTitle: "Overview", state: .current(Date()), scopeFingerprint: "fp")
        let french = try await out.prepareMap(req, format: .csv, route: .file, actor: "Ada", issuance: Self.french())
        let frText = String(decoding: french.data, as: UTF8.self)
        let frTitle = L10n.withLanguage(.fr) { CaseReportText.format("report.map.title", "Case map — %@", projection.title) }
        #expect(frText.contains("# " + frTitle) && !frText.contains("# Case map — "), "\(frText.prefix(400))")
        #expect(frText.contains(projection.title) && frText.contains("The supplier was paid twice"))
        #expect(french.manifest?.issuance?.language == "fr")
        #expect(CaseOutputArtifactCheck.problem(french.data, manifest: try #require(french.manifest)) == nil, "the French export still reconciles")
        // With no export language chosen and an English interface, the export is English.
        let english = try await L10n.withLanguage(.en) {
            try await out.prepareMap(req, format: .csv, route: .file, actor: "Ada", issuance: .testDefault)
        }
        #expect(String(decoding: english.data, as: UTF8.self).contains("# Case map — "))
    }
}

@Suite("Export language, part 2 — the report's remaining sections under the issuance language", .serialized)
@MainActor
struct ExportLanguageSectionsTests {

    static func issuance(_ lang: AppLanguage) -> CaseIssuanceContext {
        var i = CaseIssuanceContext.testDefault
        i.language = lang.rawValue
        i.languageSource = .chosen
        return i
    }

    static func word(_ lang: AppLanguage, _ key: String, _ english: String) -> String {
        L10n.withLanguage(lang) { CaseReportText.text(key, english) }
    }

    @Test("Issued in German: coverage, chronology notes, the zone line and the identifiers appendix are German; names, documents and identifiers as written; the bytes verify against the receipt; not issued, English as before")
    func caseReportSectionsInGerman() async throws {
        let r = try await SmartMapS11Tests().rig()
        let f = r.f
        _ = try await f.file.addJournal(caseID: f.caseID, kind: .chronology, text: "Second payment approved", eventDate: SmartMapS11Tests.day(2026, 3, 3),
                                        evidenceRef: nil, quote: "Paid again on 3 March", actor: "Ada")
        let (out, temp) = try s11Outputs(f)
        defer { try? FileManager.default.removeItem(at: temp) }
        let coverage = CaseCoverageReadout(read: 2, entries: [CaseCoverageReadout.Entry(name: "scan-07.pdf", status: .notRead, reason: "password-protected")],
                                           notes: ["The archive box.zip has not been opened yet, so what it holds is not counted."])
        let render: @Sendable (CaseFileSnapshot) -> String = { CaseFileDocuments.caseFileReport($0, coverage: coverage, by: "Ada") }
        let pkg = try await L10n.withLanguage(.en) {
            try await out.prepareReportDocument(caseID: f.caseID, format: .docx, actor: "Ada", issuance: Self.issuance(.de), render: render)
        }
        let de = { (key: String, english: String) in Self.word(.de, key, english) }
        for (key, english) in [("report.coverage.heading", "What the app could read"), ("report.appendixRefs.heading", "Appendix — machine-readable references")] {
            #expect(de(key, english) != english, "the German catalogue has \(key)")
            #expect(pkg.text.contains("## " + de(key, english)) && !pkg.text.contains("## " + english), "\(key)")
        }
        #expect(pkg.text.contains(de("report.coverage.reason.password", "password-protected")) && !pkg.text.contains("not read: password-protected"))
        #expect(pkg.text.contains("scan-07.pdf") && pkg.text.contains("box.zip"), "document names as written")
        #expect(pkg.text.contains(de("report.chronology.orderAid", "The list is in order of each entry's earliest possible time. That is a reading aid, not evidence of the sequence.")))
        #expect(!pkg.text.contains("Dates and times are ISO 8601") && pkg.text.contains("ISO 8601"), "the footer's zone line in German")
        #expect(!pkg.text.contains("source version ") && pkg.text.contains(de("report.appendixRefs.version", "source version %@").replacingOccurrences(of: " %@", with: "")),
                "the appendix's identifier words in German, the identifiers as recorded")
        #expect(pkg.text.contains("“Paid again on 3 March”") && pkg.text.contains("Second payment approved"), "quotations and entries as written")
        // The human text ends at the German appendix heading, and the issue block sits before it.
        let body = CaseCitationText.visibleBody(pkg.text)
        #expect(body.count < pkg.text.count && !body.contains(de("report.appendixRefs.heading", "Appendix — machine-readable references")))
        // Issued, written and verified against its receipt; a later language switch changes nothing.
        let url = temp.appendingPathComponent("bericht.docx")
        let receipt = await out.writeRechecked(pkg, to: url)
        #expect(receipt.status == .written && receipt.recorded, "\(receipt.summary)")
        let bytes = try Data(contentsOf: url)
        let issued = try #require(try await out.issuedOutputs(caseID: f.caseID).first)
        #expect(try await out.verifyIssued(outputID: issued.id, bytes: bytes) == .matches(outputID: issued.id, issuance: Self.issuance(.de)))
        let later = try await L10n.withLanguage(.hi) { try await out.verifyIssued(outputID: issued.id, bytes: bytes) }
        #expect(later == .matches(outputID: issued.id, issuance: Self.issuance(.de)))
        // Not issued: English, exactly the English sentences.
        let plain = try await out.prepare(caseID: f.caseID, kind: .caseFileReport, route: .file, actor: "Ada", render: render)
        #expect(plain.text.contains("## What the app could read") && plain.text.contains("scan-07.pdf — not read: password-protected"))
        #expect(plain.text.contains("Dates and times are ISO 8601") && plain.text.contains(CaseCitationText.appendixHeading))
    }

    @Test("Each section's fixed words in German, Hindi and Chinese — money, approvals, supplied-report points, names found, coverage, chronology, enum labels; English unchanged; records as written")
    func sectionWordsInThreeLanguages() {
        let caseID = UUID()
        let approval = CaseApproval(id: UUID(), subjectKind: .decision, moneyRecordID: nil, subject: "Close the Leeds office", approver: "Vikram Rao",
                                    approverRole: "director", approvedText: "9 March 2026", sourceVersionID: UUID(), sourceName: "minutes.txt", blockID: nil,
                                    quote: "Vikram Rao approved the closure", recordedBy: "Ada", recordedAt: Date(), withdrawnAt: nil, withdrawnBy: nil, withdrawReason: nil)
        var ledger = CaseMoneyLedger(caseID: caseID)
        ledger.approvals = [approval]
        let arranged = CaseChronologyOrder.arrange([], assuming: TimeZone(identifier: "Asia/Kolkata") ?? .current)
        let englishApprovals = L10n.withLanguage(.en) { CaseApprovals.reportSection(ledger) }
        #expect(englishApprovals.contains("## Who approved") && englishApprovals.contains("| Decision: Close the Leeds office | Vikram Rao (director), 9 March 2026 |"))
        #expect(L10n.withLanguage(.en) { CaseReportWords.personRole(.subject) } == CasePersonRole.subject.label)
        #expect(L10n.withLanguage(.en) { CaseReportWords.autoFillPending } == CaseAutoFillMark.pending)
        #expect(L10n.withLanguage(.en) { CaseReportWords.factMark(.none) } == CaseFactMark.none.reportLabel)
        #expect(L10n.withLanguage(.en) { CaseReportWords.zoneStatement(at: Date(timeIntervalSince1970: 0), zone: TimeZone(identifier: "UTC") ?? .current) }
                == ExportDateStyle.zoneStatement(zone: TimeZone(identifier: "UTC") ?? .current, at: Date(timeIntervalSince1970: 0)))
        #expect(L10n.withLanguage(.en) { CaseReportWords.chronologyNotes(arranged) } == arranged.notes)
        #expect(L10n.withLanguage(.en) { CaseMoneyReport.markdown(CaseMoneyLedger(caseID: caseID)) }.hasPrefix("## Money\n\n_No classified money movement is recorded in this case._"))
        for lang in [AppLanguage.de, .hi, .zhHans] {
            let money = L10n.withLanguage(lang) { CaseMoneyReport.markdown(CaseMoneyLedger(caseID: caseID)) }
            #expect(!money.contains("Money") && !money.contains("No classified money"), "\(lang.rawValue): \(money)")
            let approvals = L10n.withLanguage(lang) { CaseApprovals.reportSection(ledger) }
            #expect(!approvals.contains("Who approved") && !approvals.contains("What was approved") && !approvals.contains("Decision:"), "\(lang.rawValue): \(approvals)")
            #expect(approvals.contains("Close the Leeds office") && approvals.contains("Vikram Rao") && approvals.contains("minutes.txt") && approvals.contains("“Vikram Rao approved the closure”"))
            let words: [String] = L10n.withLanguage(lang) {
                [CaseReportWords.personRole(.witness), CaseReportWords.interviewStatus(.held), CaseReportWords.credibilityFactor(.corroboration),
                 CaseReportWords.credibilityAssessment(.undermines), CaseReportWords.autoFillPending, CaseReportWords.factMark(.none),
                 CaseReportWords.factMark(.verified(by: "Ada", at: Date())), CaseReportWords.requestStatus(.partial), CaseReportWords.conflictResult(.waived),
                 CaseSuppliedReportWords.pointKind(.finding), CaseSuppliedReportWords.review(.accepted), CaseSuppliedReportWords.reportKind(.amendment),
                 CaseSuppliedReportWords.qualificationKind(.condition), CaseReportWords.coverageReason("unsupported file type"),
                 CaseReportText.text("report.named.heading", "Named in the case documents"), CaseReportText.text("report.points.heading", "Supplied reports and their points")]
            }
            let english: [String] = L10n.withLanguage(.en) {
                [CasePersonRole.witness.label, InterviewStatus.held.label, CredibilityFactor.corroboration.label, CredibilityAssessment.undermines.label,
                 CaseAutoFillMark.pending, CaseFactMark.none.reportLabel, "", EvidenceRequestStatus.partial.label, "waived", CaseReportPointKind.finding.label,
                 CaseReportPointReview.accepted.label, CaseReportKind.amendment.label, CaseQualificationKind.condition.label, "unsupported file type",
                 "Named in the case documents", "Supplied reports and their points"]
            }
            for (w, e) in zip(words, english) where !e.isEmpty { #expect(w != e, "\(lang.rawValue): \(e) stayed English") }
            #expect(words[6].contains("Ada"), "the person's name as recorded")
            let notes = L10n.withLanguage(lang) { CaseReportWords.chronologyNotes(arranged) }
            #expect(notes.count == arranged.notes.count && zip(notes, arranged.notes).allSatisfy { $0 != $1 }, "\(lang.rawValue): \(notes)")
            let zone = L10n.withLanguage(lang) { CaseReportWords.zoneStatement(at: Date(), zone: TimeZone(identifier: "Asia/Kolkata") ?? .current) }
            #expect(zone.contains("Asia/Kolkata") && zone.contains("ISO 8601") && !zone.contains("Dates and times"), "\(lang.rawValue): \(zone)")
            var refs = CaseReportReferences(places: CaseCitationPlaces())
            let v = UUID()
            _ = L10n.withLanguage(lang) { refs.cite(version: v, object: nil, block: nil) }
            let appendix = L10n.withLanguage(lang) { refs.appendix }
            #expect(appendix.contains(v.uuidString) && !appendix.contains("source version") && !appendix.contains("machine-readable"), "\(lang.rawValue): \(appendix)")
            let cov = L10n.withLanguage(lang) {
                CaseCoverageReadout(read: 1, entries: [CaseCoverageReadout.Entry(name: "a.pdf", status: .partlyRead, reason: "too large to read in full")], notes: []).reportSection
            }
            #expect(cov.contains("a.pdf") && !cov.contains("partly read") && !cov.contains("too large") && !cov.contains("What the app could read"), "\(lang.rawValue): \(cov)")
        }
    }
}

@Suite("Module names and the Tools menu in the interface language")
struct ModuleNamesLanguageTests {
    @Test("Settings ▸ Modules names every feature and group, and the Tools menu names its groups, in the interface language; English stays the source")
    func moduleAndToolNamesTranslated() {
        #expect(ProductModule.timeTravel.title == "Filter by document date")
        for lang in AppLanguage.allCases where lang != .en {
            let modules = L10n.withLanguage(lang) { ProductModule.allCases.map(\.title) }
            let english = L10n.withLanguage(.en) { ProductModule.allCases.map(\.title) }
            let same = zip(modules, english).filter { $0.0 == $0.1 }.map(\.0)
            // Product names kept as they are (DEVONthink, Spotlight …) may match; nothing else does.
            #expect(same.count <= 6, "\(lang): untranslated module names \(same)")
            let families = L10n.withLanguage(lang) { CapabilityFamily.allCases.map(\.title) }
            let englishFamilies = L10n.withLanguage(.en) { CapabilityFamily.allCases.map(\.title) }
            #expect(zip(families, englishFamilies).filter { $0.0 == $0.1 }.count <= 1, "\(lang): \(families)")
            let hubs = L10n.withLanguage(lang) { ToolHub.allCases.map(\.title) }
            let englishHubs = L10n.withLanguage(.en) { ToolHub.allCases.map(\.title) }
            #expect(zip(hubs, englishHubs).filter { $0.0 == $0.1 }.count <= 2, "\(lang): \(hubs)")   // "Documents", "Export" can be the same word
        }
        // "How an account changed" is a person's account of events, translated on its own key.
        let german = L10n.withLanguage(.de) { ProductModule.statementDrift.title }
        #expect(!german.contains("Konto"), "\(german)")
    }
}
