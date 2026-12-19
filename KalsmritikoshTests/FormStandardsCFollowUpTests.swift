//
//  FormStandardsCFollowUpTests.swift
//  KalsmritikoshTests
//
//  Form standards §C follow-ups (B6_B9_C_RESULT "Not done" items 1, 2, 4, 5, 6 and 7, owner instructions 2026-12-12):
//  the subdivision stamp, field declarations for every slice output, signature blocks kept whole, hidden text in a PDF,
//  the older studios' registry entries with template versions, and the draft events' authors.
//

import CoreText
import Foundation
import PDFKit
import Testing
@testable import Kalsmritikosh

@Suite("Form standards §C — follow-ups", .serialized)
struct FormStandardsCFollowUpTests {

    static func context(country: String, _ subdivisions: [String], typed: String? = nil) -> CaseProfessionalContext {
        var refs = subdivisions.compactMap { CaseJurisdictionRef.typed($0, kind: "subdivision") }
        if let typed { refs.append(CaseJurisdictionRef(id: "text:" + typed, kind: "subdivision", label: typed)) }
        return CaseProfessionalContext(id: UUID(), caseID: UUID(), revision: 1, origin: "created", personaID: nil, assignmentID: nil, country: country,
                                       jurisdictions: refs, packID: nil, packVersion: nil, terminologyID: nil, provenance: nil, reason: nil,
                                       actor: "Ada", recordedAt: Date())
    }

    static func resolve(_ id: String, _ ctx: CaseProfessionalContext?) throws -> CaseIssuanceContext {
        try CaseIssuanceDefaults.resolve(deliverable: CaseDeliverable(templateID: id, version: "1"), context: ctx, pack: nil, interface: .en,
                                         exportPreference: nil, choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .court)), macRegion: "US")
    }

    @Test("1: the case's explicit subdivision selects the prescribed entry (England and Wales, California); none stated, a legacy case, a typed name or a work written to the generic structure stays general")
    func subdivisionStamp() async throws {
        let ew = try Self.resolve("fa.expertReport", Self.context(country: "GB", ["GB-ENG"]))
        #expect(ew.subdivisions == ["GB-ENG"] && ew.form?.kind == .prescribedExternalForm && ew.form?.jurisdiction == "GB — England and Wales")
        #expect(try Self.resolve("fa.expertReport", Self.context(country: "GB", ["GB-WLS"])).form?.kind == .prescribedExternalForm)
        #expect(try Self.resolve("fa.expertReport", Self.context(country: "GB", ["GB-SCT"])).form?.kind == .houseFormat)
        #expect(try Self.resolve("fa.expertReport", Self.context(country: "GB", [])).form?.kind == .houseFormat, "no subdivision stated: never inferred")
        #expect(try Self.resolve("fa.expertReport", nil).form?.kind == .houseFormat, "a legacy case stays general")
        let ca = try Self.resolve("siu.submission", Self.context(country: "US", ["US-CA"]))
        #expect(ca.form?.kind == .prescribedExternalForm && ca.form?.id == "siu.submission" && ca.form?.jurisdiction == "US — US-CA")
        #expect(try Self.resolve("siu.submission", Self.context(country: "US", [], typed: "California")).form?.kind == .houseFormat,
                "a typed name is kept as written, never matched to a code")
        #expect(try Self.resolve("siu.submission", Self.context(country: "US", ["US-TX"])).form?.kind == .houseFormat)
        // The work's own choice: the generic structure is stamped general even in California.
        #expect(CaseIssuanceDefaults.stamped(ca, followsPrescribed: false).form?.kind == .houseFormat)
        #expect(CaseIssuanceDefaults.stamped(ca, followsPrescribed: true).form?.kind == .prescribedExternalForm)
        let us = try Self.resolve("siu.submission", Self.context(country: "US", []))
        #expect(CaseIssuanceDefaults.stamped(us, followsPrescribed: true).form?.kind == .houseFormat, "the case, not the work, establishes the jurisdiction")
        // An issuance recorded before still decodes (no subdivisions).
        let old = try JSONEncoder().encode(CaseIssuanceContext.testDefault)
        #expect(try JSONDecoder().decode(CaseIssuanceContext.self, from: old).subdivisions == nil)

        // End to end: a case confirmed for England with an expert commissioned under CPR Part 35.
        let s = try await SliceRig.make(); defer { s.cleanup() }
        var fa = ForensicScheduleRecord(caseID: s.caseID, title: "Acme tracing", lines: [])
        try fa.commissionExpert(forum: .englandWalesPart35, instructedBy: "Mays & Kerr LLP", instructionsReference: "Letter 2 Dec 2026")
        let general = try await s.issue(fa, template: "fa.expertReport", format: .markdown) { [fa] in (try? fa.expertReport(locale: Locale(identifier: "en_US"))) ?? "" }
        #expect(general.1.contains("- Form: House format · fa.expertReport"), "before the case names its jurisdiction: general")
        let contexts = CaseContextService(database: s.f.db, book: CaseContextBook(), earlierChoice: { _ in nil })
        let proposal = CaseContextProposal(personaID: WorkPersona.forensicAccountant.rawValue, assignmentID: nil, country: "GB",
                                           jurisdictions: [CaseJurisdictionRef.typed("GB-ENG", kind: "subdivision")].compactMap { $0 })
        try await contexts.confirmLegacy(caseID: s.caseID, proposal: proposal, actor: "Ada")
        let (issued, text) = try await s.issue(fa, template: "fa.expertReport", format: .markdown) { [fa] in (try? fa.expertReport(locale: Locale(identifier: "en_US"))) ?? "" }
        #expect(text.contains("- Form: Worksheet based on a prescribed external form · fa.expertReport · edition PD 35 as read 2026-12-13"))
        #expect(text.contains("GB — England and Wales"))
        let issuance = try #require(try await s.outputs.issuance(outputID: issued.outputID))
        #expect(issuance.subdivisions == ["GB-ENG"] && issuance.form?.kind == .prescribedExternalForm && issuance.form?.version == "2")
        // The same case, an engagement for another forum: the generic structure, stamped general.
        fa.expertEngagement?.forum = .other
        let other = try await s.issue(fa, template: "fa.expertReport", format: .markdown) { [fa] in (try? fa.expertReport(locale: Locale(identifier: "en_US"))) ?? "" }
        #expect(other.1.contains("- Form: House format · fa.expertReport"))
    }

    @Test("1b: picking Part 35 or the eFD-1 in a case whose region does not match prompts to set the region (never set automatically); the prompt goes exactly when the stamp would be prescribed")
    func regionPrompt() throws {
        let ew = Self.context(country: "GB", ["GB-ENG"]), wales = Self.context(country: "GB", ["GB-WLS"])
        let scot = Self.context(country: "GB", ["GB-SCT"]), gbNone = Self.context(country: "GB", [])
        let ca = Self.context(country: "US", ["US-CA"]), tx = Self.context(country: "US", ["US-TX"])
        let typed = Self.context(country: "US", [], typed: "California")
        let p35 = try #require(PrescribedFormRegion.prompt(templateID: "fa.expertReport", followsPrescribed: true, context: scot))
        #expect(p35.contains("England and Wales") && p35.contains("Part 35"))
        for c in [gbNone, ca, nil] as [CaseProfessionalContext?] {
            #expect(PrescribedFormRegion.prompt(templateID: "fa.expertReport", followsPrescribed: true, context: c) == p35)
        }
        #expect(PrescribedFormRegion.prompt(templateID: "fa.expertReport", followsPrescribed: true, context: ew) == nil)
        #expect(PrescribedFormRegion.prompt(templateID: "fa.expertReport", followsPrescribed: true, context: wales) == nil)
        #expect(PrescribedFormRegion.prompt(templateID: "fa.expertReport", followsPrescribed: false, context: scot) == nil, "another forum: no prompt")
        #expect(PrescribedFormRegion.prompt(templateID: "fa.expertReport", followsPrescribed: nil, context: scot) == nil, "not commissioned: no prompt")
        let efd = try #require(PrescribedFormRegion.prompt(templateID: "siu.submission", followsPrescribed: true, context: tx))
        #expect(efd.contains("California") && efd.contains("eFD-1"))
        #expect(PrescribedFormRegion.prompt(templateID: "siu.submission", followsPrescribed: true, context: typed) == efd, "a typed name is not a code")
        #expect(PrescribedFormRegion.prompt(templateID: "siu.submission", followsPrescribed: true, context: ca) == nil)
        #expect(PrescribedFormRegion.prompt(templateID: "siu.submission", followsPrescribed: false, context: tx) == nil)
        #expect(PrescribedFormRegion.prompt(templateID: "privilege.log", followsPrescribed: true, context: tx) == nil, "not a prescribed form")
        #expect(PrescribedFormRegion.hint("fa.expertReport")?.contains("GB-ENG") == true && PrescribedFormRegion.hint("siu.submission")?.contains("US-CA") == true)
        #expect(!PrescribedFormRegion.actionLabel.isEmpty)
        // Agreement with the stamp: no prompt ⇔ the issue would be stamped with the prescribed entry.
        for (id, c) in [("fa.expertReport", ew), ("fa.expertReport", scot), ("siu.submission", ca), ("siu.submission", tx)] {
            let stamped = try Self.resolve(id, c).form?.kind == .prescribedExternalForm
            #expect(stamped == (PrescribedFormRegion.prompt(templateID: id, followsPrescribed: true, context: c) == nil))
        }
        // The records' own choice drives it.
        var fa = ForensicScheduleRecord(caseID: UUID(), title: "t", lines: [])
        try fa.commissionExpert(forum: .englandWalesPart35, instructedBy: "Mays & Kerr LLP", instructionsReference: "Letter")
        #expect(PrescribedFormRegion.prompt(templateID: "fa.expertReport", followsPrescribed: fa.followsPrescribedForm("fa.expertReport"), context: gbNone) == p35)
    }

    @Test("2: every slice output declares its material fields (source, locator, author, uncertainty, origin, kind of absence); recorded in the manifest; no protected identity among them")
    func fieldDeclarations() async throws {
        let c = UUID()
        var law = PrivilegeReview(caseID: c, title: "Matter", scheme: .usFRCP, items: [PrivilegeReviewItem(documentName: "Email 4", preview: "Re: advice")])
        law.items[0].classification = "AC"; law.items[0].reviewedBy = "Adv. Rao"; law.items[0].furtherReview = true
        law.certificates = [BSAElectronicRecordCertificate(record: "WhatsApp export")]
        var hr = WorkplaceProcessRecord(caseID: c, title: "Night shift", standard: .balanceOfProbabilities, allegations: [WIAllegationResult(allegation: "Shouted at staff")])
        hr.allegations[0].outcome = .substantiated
        var fa = ForensicScheduleRecord(caseID: c, title: "Tracing", lines: [FAScheduleLine(date: "2026-03-04", payee: "Acme", amountAsWritten: "100.00", sourceRef: "Bank statement")])
        try fa.commissionExpert(forum: .other, instructedBy: "Client", instructionsReference: "Letter")
        var siu = SIUReferralRecord(caseID: c, title: "Claim", claimNumber: "C-1",
                                    origin: SIUReferralOrigin(originatingHandler: "M. Lopez", externalReportSource: nil, referredOn: "2026-11-01", scope: "Invoices", response: nil),
                                    scheme: .us, claimStatusAsReported: "Open")
        siu.submission = SIUSubmission(form: .californiaEFD1)
        let conf = StorySource(identity: "Jane Roe", publicAttribution: "a former finance officer", permission: .confidential)
        let claim = StoryClaim(wording: "Paid twice", status: .unverified, sourceIDs: [conf.id])
        let jrn = FactCheckStory(caseID: c, title: "Council", paragraphs: [], claims: [claim], sources: [conf])
        let res = ArchivalResearch(caseID: c, title: "Consul", items: [ArchivalItem(repository: "NARA", shelfMark: "RG 59", folio: "12r", transcription: "Recd yr lettr",
                                                                                   uncertain: [], citation: "RG 59, 12r", interpretation: "Acknowledges")])
        let gen = GenealogyProofFile(caseID: c, title: "Smyth", question: "Who were John's parents?")
        var ind = PersonalDisputeRecord(caseID: c, title: "Kettle", counterparty: "ShopCo", remedyRequested: "Refund")
        ind.letter = ComplaintLetter(); ind.binder = FamilyBinder()
        let outputs: [(String, [CaseFieldRecord])] = [
            ("law.privilegeReview", law.fieldRecords(for: "law.privilegeReview")), ("law.bsa63", law.fieldRecords(for: "law.bsa63")),
            ("hr.outcome", hr.fieldRecords(for: "hr.outcome")), ("hr.report", hr.fieldRecords(for: "hr.report")),
            ("hr.summary", hr.fieldRecords(for: "hr.summary")), ("hr.process", hr.fieldRecords(for: "hr.process")),
            ("fa.schedule", fa.fieldRecords(for: "fa.schedule")), ("fa.expertReport", fa.fieldRecords(for: "fa.expertReport")),
            ("siu.referral", siu.fieldRecords(for: "siu.referral")), ("siu.return", siu.fieldRecords(for: "siu.return")),
            ("siu.submission", siu.fieldRecords(for: "siu.submission")),
            ("jrn.memo", jrn.fieldRecords(for: "jrn.memo")), ("jrn.public", jrn.fieldRecords(for: "jrn.public")),
            ("jrn.correction", jrn.fieldRecords(for: "jrn.correction")), ("jrn.history", jrn.fieldRecords(for: "jrn.history")),
            ("res.archival", res.fieldRecords(for: "res.archival")), ("gen.proof", gen.fieldRecords(for: "gen.proof")),
            ("ind.packet", ind.fieldRecords(for: "ind.packet")), ("ind.letter", ind.fieldRecords(for: "ind.letter")),
            ("ind.tracking", ind.fieldRecords(for: "ind.tracking")), ("ind.binder", ind.fieldRecords(for: "ind.binder"))]
        #expect(outputs.count == 21)
        for (id, f) in outputs { #expect(!f.isEmpty, "\(id) declares its fields") }
        let byKey = Dictionary(outputs.flatMap { o in o.1.map { ("\(o.0) \($0.field)", $0) } }, uniquingKeysWith: { a, _ in a })
        #expect(byKey["law.privilegeReview log.1.classification"]?.author == "Adv. Rao" && byKey["law.privilegeReview log.1.classification"]?.uncertainty == "Flagged for further review")
        #expect(byKey["law.privilegeReview log.1.date"]?.availability == .unknown)
        #expect(byKey["fa.schedule line.1.amount"]?.uncertainty == "No currency stated in the source" && byKey["fa.schedule line.1.amount"]?.source?.contains("Bank statement") == true)
        #expect(byKey["fa.expertReport expert.court"]?.availability == .inapplicable, "no court for a forum other than Part 35")
        #expect(byKey["hr.outcome allegation.1.outcome"]?.uncertainty == "No response from the respondent recorded")
        #expect(byKey["siu.referral claim.statusAsReported"]?.uncertainty == "As reported, not verified")
        #expect(byKey["siu.submission submission.deadline"]?.availability == .unknown)
        #expect(byKey["jrn.memo claim.1"]?.source == "a former finance officer" && byKey["jrn.memo claim.1"]?.uncertainty == "Not verified as worded")
        #expect(byKey["res.archival item.1.transcription"]?.locator == "RG 59, 12r" && byKey["res.archival item.1.interpretation"]?.origin == .derived)
        for (_, f) in outputs { for r in f { #expect(![r.value, r.source, r.locator, r.author].compactMap { $0 }.contains { $0.contains("Jane Roe") }) } }
        // Recorded in the manifest of the output issued.
        let s = try await SliceRig.make(); defer { s.cleanup() }
        var rec = siu; rec = SIUReferralRecord(caseID: s.caseID, title: rec.title, claimNumber: rec.claimNumber, origin: rec.origin, scheme: .us, claimStatusAsReported: "Open")
        let (issued, _) = try await s.issue(rec, template: "siu.referral", format: .markdown) { [rec] in rec.markdown() }
        let row = try await s.f.db.query("SELECT manifest_json FROM case_document_outputs WHERE id = ?;", [.uuid(issued.outputID)])
        let manifest = try #require(row.first?.string(0).flatMap(CaseOutputManifest.decode))
        #expect(manifest.fields?.contains { $0.field == "claim.number" && $0.value == "C-1" && $0.author == "M. Lopez" } == true)
    }

    /// Filler that pushes `block` towards a page boundary, then the block itself.
    static func document(filler: Int, keep: Bool) -> String {
        var md = "# Signature test\n\n"
        for i in 0..<filler { md += "Filler paragraph \(i) that takes one line of the page.\n\n" }
        var block = "## Signature\n\n"
        for i in 1...12 { block += "Signature block line \(i)\n\n" }
        return md + (keep ? CaseReportDocumentRenderer.keptTogether(block) : block)
    }

    static func pageOf(_ doc: PDFDocument, _ words: String) -> Int? {
        (0..<doc.pageCount).first { (doc.page(at: $0)?.string ?? "").contains(words) }
    }

    @Test("3: a signature block is kept whole across pages in the PDF and in Word (every line, not only its first); a long block at a page boundary moves whole")
    func signatureBlocks() throws {
        var splitWithout = 0
        for filler in stride(from: 30, through: 70, by: 2) {
            let plainData = try #require(CaseReportDocumentRenderer.pdf(Self.document(filler: filler, keep: false), paper: .a4))
            let plain = try #require(PDFDocument(data: plainData))
            if Self.pageOf(plain, "Signature block line 1") != Self.pageOf(plain, "Signature block line 12") { splitWithout += 1 }
            let keptData = try #require(CaseReportDocumentRenderer.pdf(Self.document(filler: filler, keep: true), paper: .a4))
            let kept = try #require(PDFDocument(data: keptData))
            let head = Self.pageOf(kept, "Signature\n") ?? Self.pageOf(kept, "Signature block line 1")
            let first = Self.pageOf(kept, "Signature block line 1"), last = Self.pageOf(kept, "Signature block line 12")
            #expect(first != nil && first == last && head == first, "filler \(filler): the whole block is on one page")
            #expect(!(kept.string ?? "").contains("keep-together"), "the layout mark is never drawn")
        }
        #expect(splitWithout > 0, "the fillers cross a page boundary (the test exercises a split)")
        let docx = CaseReportDocumentRenderer.docx(Self.document(filler: 5, keep: true), paper: .a4)
        let xml = String(decoding: try ZIPReader(data: docx).read("word/document.xml"), as: UTF8.self)
        let paragraphs = xml.components(separatedBy: "<w:p>").filter { $0.contains("Signature block line") }
        #expect(paragraphs.count == 12)
        #expect(paragraphs.dropLast().allSatisfy { $0.contains("<w:keepNext/><w:keepLines/>") }, "every line but the last stays with the next")
        #expect(paragraphs.last?.contains("<w:keepLines/>") == true && paragraphs.last?.contains("<w:keepNext/>") == false)
        #expect(CaseReportDocumentRenderer.docxText(docx)?.contains("keep-together") == false)
        #expect(CaseReportDocumentRenderer.stripLayoutMarks(Self.document(filler: 1, keep: true)) .contains("keep-together") == false)
        // The issue details travel as one block too; a Markdown issue carries no layout mark.
        let s = CaseReportDocumentRenderer.keptTogether(CaseIssuedText.block(CaseIssuanceContext.testDefault))
        #expect(CaseReportDocumentRenderer.blocks(s).first == .keep(true) && CaseReportDocumentRenderer.blocks(s).last == .keep(false))
    }

    /// A one-page PDF drawn directly: visible words, white words on white, tiny words, invisible words and clipped words.
    static func trickPDF() -> Data {
        let out = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let ctx = CGContext(consumer: CGDataConsumer(data: out)!, mediaBox: &box, nil)!
        ctx.beginPDFPage(nil)
        func draw(_ s: String, at p: CGPoint, size: CGFloat, color: CGColor, mode: CGTextDrawingMode = .fill) {
            let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
            let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
            ctx.setTextDrawingMode(mode)
            ctx.textPosition = p
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs)), ctx)
        }
        let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1), white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        draw("Visible words", at: CGPoint(x: 72, y: 760), size: 12, color: black)
        draw("White secret", at: CGPoint(x: 72, y: 700), size: 12, color: white)
        draw("Tiny secret", at: CGPoint(x: 72, y: 640), size: 0.4, color: black)
        draw("Ghost secret", at: CGPoint(x: 72, y: 580), size: 12, color: black, mode: .invisible)
        ctx.setFillColor(CGColor(red: 0.2, green: 0.2, blue: 0.6, alpha: 1))
        ctx.fill(CGRect(x: 60, y: 500, width: 300, height: 40))
        draw("Blue on blue", at: CGPoint(x: 72, y: 515), size: 12, color: CGColor(red: 0.2, green: 0.2, blue: 0.6, alpha: 1))
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        draw("Clipped secret", at: CGPoint(x: 300, y: 400), size: 12, color: black)
        ctx.restoreGState()
        ctx.setTextDrawingMode(.fill)
        ctx.endPDFPage()
        ctx.closePDF()
        return out as Data
    }

    @Test("4: the audience preview finds hidden text in a PDF — the background's colour, zero size, invisible, clipped — and checks it for protected identities; the app's own PDFs have none")
    func pdfHiddenText() throws {
        let data = Self.trickPDF()
        let found = CaseOutgoingPDFHiddenText.findings(data)
        let reasons = Dictionary(found.map { ($0.reason, $0.text) }, uniquingKeysWith: { a, b in a + " " + b })
        #expect(reasons[.sameColour]?.contains("White secret") == true && reasons[.sameColour]?.contains("Blue on blue") == true)
        #expect(reasons[.tiny] != nil && reasons[.invisible]?.contains("Ghost secret") == true && reasons[.clipped]?.contains("Clipped secret") == true)
        #expect(!found.contains { $0.text.contains("Visible words") }, "visible text is not hidden text")
        let p = CaseOutgoingInspector.inspect(data, format: .pdf, fileName: "story.pdf", text: "Visible words", protectedTerms: ["Ghost secret"],
                                              issuance: CaseIssuanceContext.testDefault)
        #expect(p.hiddenText.count >= 4 && p.protectedFindings.contains("Hidden text"))
        let own = try #require(CaseReportDocumentRenderer.pdf(FormStandardsCTests.longDocument(), paper: .a4))
        #expect(CaseOutgoingPDFHiddenText.findings(own).isEmpty, "the app's own PDF draws only visible text")
    }

    @Test("5: the older studios' exports have their own registry entries; templates whose issue details changed are at version 2 with version 1 still known; an output issued at version 1 still verifies")
    @MainActor
    func studiosAndVersions() async throws {
        for key in StudioStorage.identities.keys {
            let e = CaseTemplateRegistry.entry("studio." + key, country: nil)
            #expect(e != nil && e?.kind == .houseFormat, "studio \(key) has its own entry")
        }
        let views = try String(contentsOf: FormStandardsCTests.repo("Kalsmritikosh/UI/StudioStorage.swift"), encoding: .utf8)
        #expect(views.contains("templateID: \"studio.\" + studio"))
        for id in ["jrn.public", "caseFileReport", "in.cl.dates", "fa.expertReport", "law.bsa63"] {
            #expect(CaseTemplateRegistry.currentVersion(id) == "2" && CaseTemplateRegistry.knows(id, version: "1"), "\(id)")
        }
        #expect(CaseTemplateRegistry.currentVersion("caseMap") == "1" && CaseTemplateRegistry.currentVersion("studio.siu") == "1")
        for p in ProcedurePackLibrary.bundled.packs { for a in p.assignments { for o in a.outputs {
            #expect(CaseTemplateRegistry.currentVersion(o.id) == o.version, "the pack and the registry agree on \(o.id)")
        } } }
        #expect(try Self.resolve("jrn.memo", nil).templateVersion == "2", "a registered template issues at its current version")
        #expect(CaseDeliverable.caseFileReport.version == "2")
        #expect(CaseTemplateRegistry.scorecardMarkdown().contains("| jrn.public | 1 | — | First issued layout |"))
        // A studio export is recorded under its entry.
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let pkg = try await s.outputs.prepareText(caseID: s.caseID, kind: .studioReport, route: .file, actor: "Ada", citations: [], text: "# SIU studio report\n",
                                                  templateID: "studio.siu")
        #expect(pkg.form?.id == "studio.siu" && pkg.form?.version == "1")
        _ = await s.outputs.recordExternalRelease(pkg, route: .clipboard, writtenTo: nil)
        let log = try await s.f.db.query("SELECT detail FROM case_actions WHERE case_id = ? AND action = 'exported';", [.uuid(s.caseID)])
        #expect(log.contains { ($0.string(0) ?? "").contains("form studio.siu v1") })
        // An output issued under version 1 (before the bump) still verifies byte for byte against its receipt.
        var v1 = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: CaseDeliverable(templateID: "siu.referral", version: "1"),
                                                     choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .insurer)), interface: .en, exportPreference: nil)
        v1.templateVersion = "1"
        let rec = SIUReferralRecord(caseID: s.caseID, title: "Claim 9", claimNumber: "C-9",
                                    origin: SIUReferralOrigin(originatingHandler: "M. Lopez", externalReportSource: nil, referredOn: "2026-11-01", scope: "Invoices", response: nil),
                                    scheme: .us, claimStatusAsReported: nil)
        let url = s.temp.appendingPathComponent("v1.md")
        let issued = try await s.store.issue(rec, format: .markdown, issuance: v1, to: url, actor: "Ada", requestID: UUID()) { [rec] in rec.markdown() }
        let bytes = try Data(contentsOf: url)
        let verdict = try await s.outputs.verifyIssued(outputID: issued.outputID, bytes: bytes)
        if case .matches(_, let i) = verdict { #expect(i?.templateVersion == "1" && CaseTemplateRegistry.knows("siu.referral", version: "1")) }
        else { Issue.record("the version-1 output no longer verifies: \(verdict)") }
    }

    @Test("6: every draft saved is an event with the person who saved it")
    func draftAuthors() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        var rec = SIUReferralRecord(caseID: s.caseID, title: "Claim 5", claimNumber: "C-5",
                                    origin: SIUReferralOrigin(originatingHandler: "M. Lopez", externalReportSource: nil, referredOn: "2026-11-01", scope: "Invoices", response: nil),
                                    scheme: .us, claimStatusAsReported: nil)
        try await s.store.save(rec, actor: "Ada")
        rec.title = "Claim 5 — invoices"
        try await s.store.save(rec, actor: "Ben", reason: "Retitled")
        rec = try await s.store.decide(rec, PersonaDecision(kind: .approved, decidedBy: "Rita", recordedBy: "Rita", reason: "Ready"), actor: "Rita")
        let drafts = try await s.store.documentEvents(rec).filter { $0.kind == .drafted }
        #expect(drafts.map(\.by) == ["Ada", "Ben"], "each draft names who saved it; the decision is a review, not a draft")
        #expect(drafts.last?.detail == "revision 2 — Retitled")
    }
}
