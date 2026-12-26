//
//  FormStandardsCTests.swift
//  KalsmritikoshTests
//
//  Owner instructions 2026-12-12, Form Standards Gap Audit §C (document design and acceptance across all nine): the
//  regression tests, each first confirmed failing on 924c19a6.
//

import Foundation
import PDFKit
import Testing
@testable import Kalsmritikosh

@Suite("Form standards §C — document design and acceptance", .serialized)
struct FormStandardsCTests {

    static func issuance(_ template: String, _ kind: CaseOutputRecipientKind = .publicAudience) throws -> CaseIssuanceContext {
        try CaseIssuanceDefaults.resolve(deliverable: CaseDeliverable(templateID: template, version: "1"), context: nil, pack: nil, interface: .en,
                                         exportPreference: nil, choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: kind)), macRegion: nil)
    }

    /// A long document: a table of 150 rows, then 60 sections of uneven length.
    static func longDocument() -> String {
        var md = "# Long schedule\n\n## Schedule\n\n| Row | Date | Payee | Amount |\n|---|---|---|---|\n"
        for i in 1...150 { md += "| R\(i) | 2026-03-\(String(format: "%02d", i % 28 + 1)) | Acme \(i) | \(i).00 |\n" }
        md += "\n"
        for i in 1...60 {
            md += "## Section \(i)\n\n"
            md += String(repeating: "This paragraph belongs to its section and is long enough to wrap across several lines. ", count: (i * 7) % 23 + 1) + "\n\n"
        }
        return md
    }

    static func repo(_ path: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(path)
    }

    /// The lines of one PDF page, without the running title and the page footer.
    static func bodyLines(_ page: PDFPage?, title: String) -> [String] {
        (page?.string ?? "").components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("Page ") && $0 != title }
    }

    @Test("C page design: a table spanning pages repeats its header row; page x of y on every page; no heading left alone at the foot of a page; long names are never cut; a signature block keeps its heading with its first line; the attachment index prints; Word keeps headings with the next paragraph and rows whole")
    func pageDesign() throws {
        var md = Self.longDocument()
        let longName = "Dr " + String(repeating: "Alexandria-Konstantinopoulou ", count: 8) + "the Younger"
        md += "## Parties\n\n| Role | Name | Address |\n|---|---|---|\n| Claimant | \(longName) | 1 Long Road |\n\n"
        md += "## Attachments\n\n1. Receipt\n2. Photo of the fault\n\n## Signature\n\nSigned: A. Rao (typed name) · signature: not signed\n"
        let pdf = try #require(CaseReportDocumentRenderer.pdf(md, paper: .a4))
        let doc = try #require(PDFDocument(data: pdf))
        #expect(doc.pageCount > 3)
        var pagesWithRows = 0, pagesWithHeader = 0
        for i in 0..<doc.pageCount {
            let s = doc.page(at: i)?.string ?? ""
            #expect(s.contains("Page \(i + 1) of \(doc.pageCount)"), "page x of y on page \(i + 1)")
            if s.range(of: #"\bR\d+\b"#, options: .regularExpression) != nil {
                pagesWithRows += 1
                if s.contains("Payee") { pagesWithHeader += 1 }
            }
            let lines = Self.bodyLines(doc.page(at: i), title: "Long schedule")
            if i < doc.pageCount - 1, let last = lines.last {
                #expect(!(last.hasPrefix("Section ") && last.count < 12) && last != "Parties" && last != "Attachments" && last != "Signature",
                        "page \(i + 1) does not end with a heading (\(last))")
            }
        }
        #expect(pagesWithRows > 1 && pagesWithHeader == pagesWithRows, "the header row repeats on every page the table spans")
        let all = (doc.string ?? "").replacingOccurrences(of: "\n", with: " ")
        #expect(all.contains("the Younger") && all.contains("Alexandria-Konstantinopoulou Alexandria"), "a long name is printed whole")
        #expect(all.contains("Receipt") && all.contains("Photo of the fault"), "the attachment index prints")
        let sig = (0..<doc.pageCount).first { (doc.page(at: $0)?.string ?? "").contains("Signature") }
        #expect(sig != nil && (doc.page(at: sig ?? 0)?.string ?? "").contains("Signed: A. Rao"), "the signature heading stays with its first line")
        let docx = CaseReportDocumentRenderer.docx(md, paper: .a4)
        let xml = String(decoding: try ZIPReader(data: docx).read("word/document.xml"), as: UTF8.self)
        #expect(xml.contains("<w:keepNext/>") && xml.contains("<w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>") && xml.contains("<w:trPr><w:cantSplit/></w:trPr>"))
        #expect(CaseReportDocumentRenderer.docxText(docx)?.contains(longName) == true)
    }

    @Test("C form identity: every output the app issues has a registry entry with stable ID, purpose, recipient types, edition, jurisdiction, authority, effective period, review status, controlling source and kind; the issue block and manifest carry it")
    func registry() throws {
        let views = try String(contentsOf: Self.repo("Kalsmritikosh/UI/PersonaSliceViews.swift"), encoding: .utf8)
        var ids = Set<String>()
        let rx = try NSRegularExpression(pattern: #"SliceOutput\(id: "([^"]+)""#)
        for m in rx.matches(in: views, range: NSRange(views.startIndex..., in: views)) { ids.insert(String(views[Range(m.range(at: 1), in: views)!])) }
        #expect(ids.count >= 21)
        for p in ProcedurePackLibrary.bundled.packs { for a in p.assignments { for o in a.outputs { ids.insert(o.id) } } }
        ids.formUnion(["caseFileReport", "caseMap", "claimTable", "integrityReport"])
        for k in CaseOutputKind.allCases where k != .caseFileReport && k != .caseMap { ids.insert("kind." + k.rawValue) }
        let registered = Set(CaseTemplateRegistry.entries.map(\.id))
        #expect(ids.subtracting(registered).isEmpty, "unregistered: \(ids.subtracting(registered).sorted())")
        for e in CaseTemplateRegistry.entries {
            #expect(!e.purpose.isEmpty && !e.recipients.isEmpty && !e.edition.isEmpty && e.review == .notReviewed && !e.tests.isEmpty)
            if e.kind == .prescribedExternalForm { #expect(e.authority != nil && e.controllingSource != nil && e.country != nil, "\(e.id)") }
            if e.kind == .pilotTemplate { #expect(e.country != nil && e.authority?.contains("Pilot procedure pack") == true) }
        }
        #expect(CaseTemplateRegistry.entry("law.bsa63", country: "IN")?.kind == .prescribedExternalForm)
        #expect(CaseTemplateRegistry.entry("fa.expertReport", country: "GB", subdivision: "England and Wales")?.kind == .prescribedExternalForm)
        #expect(CaseTemplateRegistry.entry("fa.expertReport", country: "FR")?.kind == .houseFormat)
        #expect(CaseTemplateRegistry.entry("gb-ew.register", country: "GB")?.kind == .pilotTemplate)
        let ctx = try Self.issuance("jrn.public")
        let block = L10n.withLanguage(.en) { CaseIssuedText.block(ctx) }
        #expect(block.contains("- Form: House format · jrn.public · edition 1 · Any · Not reviewed by a practitioner"))
        #expect(ctx.form?.id == "jrn.public")
        // An output recorded before §C still decodes (no form, roles or amendment).
        let old = try JSONEncoder().encode(CaseIssuanceContext.testDefault)
        #expect(try JSONDecoder().decode(CaseIssuanceContext.self, from: old).form == nil)
    }

    @Test("C scorecard: the committed scorecard equals the one generated from the registry (template × jurisdiction × edition × audience; signed-build evidence and professional acceptance not done)")
    func scorecardIsCurrent() throws {
        let generated = CaseTemplateRegistry.scorecardMarkdown()
        let committed = (try? String(contentsOf: Self.repo("docs/owner-instructions-2026-12-12/FORM_SCORECARD.md"), encoding: .utf8)) ?? ""
        if committed != generated { Issue.record(Comment(rawValue: "FORM_SCORECARD.md is stale — replace it with:\n" + generated)) }
        #expect(generated.contains("| law.bsa63 | prescribedExternalForm | IN |") && generated.contains("| not done | not done |"))
    }

    @Test("C field handling: unknown, unavailable, withheld and inapplicable are four things; each material field keeps source, locator, author, uncertainty and whether it was supplied, derived, translated or approved; an official term stays beside its explanation; recorded in the issue's manifest")
    func fields() async throws {
        let kinds = CaseFieldAvailability.allCases.filter { $0 != .known }.map { CaseFieldRecord(field: "f", value: nil, availability: $0, origin: .supplied).display }
        #expect(Set(kinds).count == 4 && kinds == ["Unknown", "Not available", "Withheld", "Not applicable"])
        #expect(CaseFieldRecord(field: "f", value: nil, origin: .supplied).availability == .unknown, "no value and nothing said is unknown")
        let term = CaseFieldRecord(field: "court", value: "Court of first instance", origin: .translated, source: "Order sheet", locator: "p.1",
                                   author: "Adv. Rao", uncertainty: "translation not reviewed", officialTerm: "Tribunal judiciaire")
        #expect(term.display == "Court of first instance (official term: Tribunal judiciaire)")
        let table = CaseIssuedFields.table([term])
        #expect(table.contains("| court | Court of first instance (official term: Tribunal judiciaire) | Translated | Order sheet, p.1 | Adv. Rao | translation not reviewed |"))
        // Declared once by the work, recorded by the shared issue path.
        let s = try await SliceRig.make(); defer { s.cleanup() }
        var d = PersonalDisputeRecord(caseID: s.caseID, title: "Kettle", counterparty: "ShopCo", remedyRequested: "Refund")
        var l = ComplaintLetter()
        l.senderName = "Asha Rao"; l.senderContact = "asha@example.com"; l.recipientName = "ShopCo"; l.date = "2026-12-01"; l.issue = "Broken"
        l.replyBy = "2026-12-15"; l.amount = "GBP 49.99"; l.fieldAvailability = ["purchaseDate": .unavailable, "reference": .inapplicable]
        d.letter = l
        d.refund = RefundTracking(currency: "GBP", requested: Decimal(string: "49.99")!, paid: Decimal(string: "20")!)
        let (issued, _) = try await s.issue(d, template: "ind.letter") { [d] in (try? d.readyToSendLetter()) ?? "" }
        let row = try await s.f.db.query("SELECT manifest_json FROM case_document_outputs WHERE id = ?;", [.uuid(issued.outputID)])
        let manifest = try #require(row.first?.string(0).flatMap(CaseOutputManifest.decode))
        let f = Dictionary(uniqueKeysWithValues: (manifest.fields ?? []).map { ($0.field, $0) })
        #expect(f["letter.amount"]?.availability == .known && f["letter.amount"]?.origin == .supplied && f["letter.amount"]?.author == "Asha Rao")
        #expect(f["letter.purchaseDate"]?.availability == .unavailable && f["letter.reference"]?.availability == .inapplicable && f["letter.product"]?.availability == .unknown)
        #expect(f["refund.outstanding"]?.value == "GBP 29.99" && f["refund.outstanding"]?.origin == .derived)
        #expect(d.trackingRecord().contains("| letter.purchaseDate | Not available | Supplied |"))
    }

    @Test("C draft, review and issue: author, reviewer, recorder of an external decision, signer and recipient are kept apart; a reviewed draft, a generated file and an acknowledged filing are separate events; an amendment is linked to the exact preceding version")
    func events() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        var rec = SIUReferralRecord(caseID: s.caseID, title: "Claim 77", claimNumber: "C-77",
                                    origin: SIUReferralOrigin(originatingHandler: "M. Lopez", externalReportSource: nil, referredOn: "2026-11-01", scope: "Invoices", response: nil),
                                    scheme: .us, claimStatusAsReported: nil)
        try await s.store.save(rec, actor: "Ada")
        rec = try await s.store.decide(rec, PersonaDecision(kind: .approved, decidedBy: "SIU Manager K. Wu", recordedBy: "Ada", authorityEvidence: "Email 3 Dec",
                                                            reason: "Referral approved"), actor: "Ada")
        let deliverable = CaseDeliverable(templateID: "siu.referral", version: "1")
        let choice = CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .insurer, name: "Claims, Region West"), signer: "M. Lopez")
        let first = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: deliverable, choice: choice, interface: .en, exportPreference: nil)
        let url1 = s.temp.appendingPathComponent("ref1.md")
        let i1 = try await s.store.issue(rec, format: .markdown, issuance: first, to: url1, actor: "Ada", requestID: UUID()) { [rec] in rec.markdown() }
        let text1 = try String(contentsOf: url1, encoding: .utf8)
        for words in ["Prepared by: Ada", "Reviewed by: SIU Manager K. Wu", "Decision recorded by (made elsewhere): Ada",
                      "Signer: M. Lopez · not signed (typed name only)", "Recipient: Insurer or claims handler — Claims, Region West"] {
            #expect(text1.contains(words), "the issue block holds “\(words)”")
        }
        // The amendment names the exact preceding output and its digest; another template's output cannot be amended.
        var amend = choice; amend.amends = i1.outputID; amend.signatureEvidence = "Signed PDF page, scanned"
        await #expect(throws: CaseIssuanceError.self) {
            _ = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: CaseDeliverable(templateID: "siu.return", version: "1"), choice: amend,
                                                    interface: .en, exportPreference: nil)
        }
        let second = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: deliverable, choice: amend, interface: .en, exportPreference: nil)
        #expect(second.amendsSHA256 == i1.fileSHA256)
        let url2 = s.temp.appendingPathComponent("ref2.md")
        _ = try await s.store.issue(rec, format: .markdown, issuance: second, to: url2, actor: "Ada", requestID: UUID()) { [rec] in rec.markdown() }
        let text2 = try String(contentsOf: url2, encoding: .utf8)
        #expect(text2.contains("Amends the issued output: \(i1.outputID.uuidString) (SHA-256 \(i1.fileSHA256 ?? ""))") && text2.contains("signed — Signed PDF page, scanned"))
        // The acknowledged filing is its own event.
        rec.submission = SIUSubmission(form: .californiaEFD1)
        try rec.submission?.recordFiling(acknowledgment: "CDI case 2026-55871", evidence: "Portal email", by: "M. Lopez", at: ProcedurePack.day(2026, 12, 14))
        let events = try await s.store.documentEvents(rec)
        let kinds = events.map(\.kind)
        #expect(kinds.contains(.drafted) && kinds.contains(.reviewed) && kinds.contains(.externalDecisionRecorded) && kinds.contains(.acknowledged))
        #expect(kinds.filter { $0 == .generated }.count == 2)
        #expect(events.contains { $0.kind == .generated && $0.detail.contains("amends \(i1.outputID.uuidString)") })
        #expect(events.contains { $0.kind == .reviewed && $0.by == "SIU Manager K. Wu" } && events.contains { $0.kind == .externalDecisionRecorded && $0.by == "Ada" })
        #expect(events.contains { $0.kind == .acknowledged && $0.by == "M. Lopez" && $0.detail.hasPrefix("CDI case 2026-55871") })
    }

    @Test("C multilingual output: each issue records the reader its text was verified with and the known extraction limits of its language")
    func multilingual() throws {
        let hi = try CaseIssuanceDefaults.resolve(deliverable: CaseDeliverable(templateID: "jrn.memo", version: "1"), context: nil, pack: nil, interface: .hi,
                                                  exportPreference: nil, choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .reviewer), language: .hi), macRegion: nil)
        #expect(L10n.withLanguage(.en) { CaseIssuedReading.note(.hi) }.contains("ActualText") && hi.reading != nil)
        let ja = try CaseIssuanceDefaults.resolve(deliverable: CaseDeliverable(templateID: "jrn.memo", version: "1"), context: nil, pack: nil, interface: .en,
                                                  exportPreference: nil, choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .reviewer), language: .ja), macRegion: nil)
        #expect(ja.reading != nil && ja.reading != hi.reading)
        let doc = try String(contentsOf: Self.repo("docs/localization/LANGUAGE_SUPPORT.md"), encoding: .utf8)
        #expect(doc.contains("Issued-document readers"), "the supported readers are documented")
    }

    @Test("C audience controls: the preview is of the actual outgoing package (file name, properties, headers and footers, hidden text, attachments, protected identities); a rejected release leaves a recoverable draft")
    func audiencePreview() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let conf = StorySource(identity: "Jane Roe", publicAttribution: "a former finance officer", permission: .confidential)
        let c = StoryClaim(wording: "Paid twice", status: .verified, sourceIDs: [conf.id])
        var story = FactCheckStory(caseID: s.caseID, title: "Council contracts", paragraphs: [StoryParagraph(text: "The bidder was paid twice.", claimIDs: [c.id])],
                                   claims: [c], sources: [conf])
        story.record(PersonaDecision(kind: .approved, decidedBy: "Ben", recordedBy: "Ben", reason: "Ready"))
        let rev = try await s.store.save(story, actor: "Ben")
        let issuance = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: CaseDeliverable(templateID: "jrn.public", version: "1"),
                                                           choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .publicAudience, name: "Harbour Post web desk")),
                                                           interface: .en, exportPreference: nil)
        for format in [CaseIssuedFormat.pdf, .docx] {
            let p = try await s.store.preview(story, format: format, issuance: issuance, fileName: "Council contracts.\(format.rawValue)", actor: "Ben") { [story] in try story.publicCopy() }
            #expect(p.protectedFindings.isEmpty && p.hiddenText.isEmpty && p.attachments.isEmpty)
            #expect(p.properties.values.contains { $0.contains("Council contracts") }, "the title property is shown")
            #expect(p.lines.contains("Recipient: The public (publication) — Harbour Post web desk") && p.lines.contains { $0.hasPrefix("File name: Council contracts") })
            #expect(!p.text.contains("Jane Roe") && p.text.contains("a former finance officer"))
            if format == .docx { #expect(p.headersAndFooters.contains { $0.contains("Council contracts") }) }
        }
        let leaky = try await s.store.preview(story, format: .pdf, issuance: issuance, fileName: "Jane Roe interview.pdf", actor: "Ben") { [story] in try story.publicCopy() }
        #expect(leaky.protectedFindings == ["file name"])
        // Rejected: recorded with its reason; nothing written; the draft is recoverable as it was.
        let kept = try await s.store.rejectRelease(story, reason: "Legal wants another read", actor: "Ben")
        #expect(kept == rev)
        let refused = try await s.f.db.query("SELECT detail FROM case_document_outputs WHERE case_id = ? AND status = 'refused';", [.uuid(s.caseID)])
        #expect(refused.contains { ($0.string(0) ?? "").contains("Legal wants another read") })
        let written = try await s.f.db.query("SELECT id FROM case_document_outputs WHERE case_id = ? AND status = 'written';", [.uuid(s.caseID)])
        #expect(written.isEmpty)
        let back = try #require(try await s.store.load(FactCheckStory.self, id: story.id, caseID: s.caseID))
        #expect(back.title == story.title && back.paragraphs == story.paragraphs && back.decisions.count == 1 && back.isApproved)
        #expect(try await s.store.revision(of: back) == rev, "the draft is recoverable as it was")
        await #expect(throws: PersonaWorkError.self) { _ = try await s.store.rejectRelease(story, reason: " ", actor: "Ben") }
        let views = try String(contentsOf: Self.repo("Kalsmritikosh/UI/PersonaSliceViews.swift"), encoding: .utf8)
        #expect(views.contains("store.preview(") && views.contains("store.rejectRelease("), "the issue screen previews before release")
    }
}
