//
//  CaseIssuanceTests.swift
//  KalsmritikoshTests
//
//  CS5 §7 — frozen exports. On a Mac configured for the US, an Indian matter opened in Hindi issues a French report on A4,
//  keeping an original Hindi quotation and its source reference: the PDF's page geometry and the DOCX's section size are
//  A4, Indic and CJK samples render and extract, intended redactions hold, the receipt is compared, the original bytes
//  still verify after the region and export language change, and a later translation is a new recorded artifact.
//

import Foundation
import PDFKit
import Testing
@testable import Kalsmritikosh

extension CaseIssuanceContext {
    /// A neutral issuance for tests that are not about issuance (English, A4, internal file).
    static let testDefault = CaseIssuanceContext(templateID: "caseFileReport", templateVersion: "1", recipient: CaseOutputRecipient(kind: .internalFile),
                                                 language: "en", languageSource: .interface, interfaceLanguage: "en", paper: "a4",
                                                 paperSource: .deliverable, defaultPaper: "a4", deviationReason: nil)
}

@Suite("CS5 §7 — frozen exports: recipient, language, template and paper bound to issuance", .serialized)
struct CaseIssuanceTests {

    static let hindiQuote = "आदेश की प्रमाणित प्रति 3 दिसंबर 2026 को दी गई"
    static let cjkSample = "証拠書類の写し"
    static let protectedName = "Meera Sharma"

    static func outputs(_ r: ProcedurePilotTests.Rig) throws -> (CaseOutputService, URL) {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cs5-out-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        return (CaseOutputService(database: r.db, caseFiles: r.files, custody: { _ in [] }, pendingDirectory: temp.appendingPathComponent("pending", isDirectory: true)), temp)
    }

    @Test("Defaults come from the deliverable and the case, never from the Mac's region; a paper deviation needs its reason")
    func defaults() throws {
        let india = try #require(ProcedurePackLibrary.bundled.versions(ProcedurePacksBundled.indiaCourtLinkedID).first)
        let ctxIN = CaseProfessionalContext(id: UUID(), caseID: UUID(), revision: 2, origin: "created", personaID: "lawyer", assignmentID: "lawyer.litigation",
                                            country: "IN", jurisdictions: [], packID: india.packID, packVersion: india.version, terminologyID: nil,
                                            provenance: nil, reason: nil, actor: "A", recordedAt: Date())
        let choice = CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .court, name: "City Civil Court"), language: .fr)
        let i = try CaseIssuanceDefaults.resolve(deliverable: .caseFileReport, context: ctxIN, pack: nil, interface: .hi, exportPreference: nil,
                                                 choice: choice, macRegion: "US")
        #expect(i.paper == "a4" && i.paperSource == .caseCountry && i.language == "fr" && i.languageSource == .chosen)
        #expect(i.caseContextRevision == 2 && i.country == "IN" && i.packID == india.packID && i.macRegion == "US")
        // A US case on the same Mac gets Letter; an international case falls back to its pack, then the template.
        let ctxUS = CaseProfessionalContext(id: UUID(), caseID: UUID(), revision: 1, origin: "created", personaID: nil, assignmentID: nil, country: "US",
                                            jurisdictions: [], packID: nil, packVersion: nil, terminologyID: nil, provenance: nil, reason: nil, actor: "A", recordedAt: Date())
        #expect(CaseIssuanceDefaults.paper(deliverable: .caseFileReport, context: ctxUS, pack: nil) == (.letter, .caseCountry))
        #expect(CaseIssuanceDefaults.paper(deliverable: .caseFileReport, context: nil, pack: india) == (.a4, .procedurePack))
        #expect(CaseIssuanceDefaults.paper(deliverable: .caseFileReport, context: nil, pack: nil) == (.a4, .deliverable))
        // The export-language preference is the default; otherwise the interface.
        #expect(CaseIssuanceDefaults.language(exportPreference: .de, interface: .hi) == (.de, .exportPreference))
        #expect(CaseIssuanceDefaults.language(exportPreference: nil, interface: .hi) == (.hi, .interface))
        // Letter for an Indian matter is a deviation: refused without a reason, recorded with one.
        #expect(throws: CaseIssuanceError.self) {
            _ = try CaseIssuanceDefaults.resolve(deliverable: .caseFileReport, context: ctxIN, pack: nil, interface: .en, exportPreference: nil,
                                                 choice: CaseIssuanceChoice(recipient: .init(kind: .client), paper: .letter))
        }
        let dev = try CaseIssuanceDefaults.resolve(deliverable: .caseFileReport, context: ctxIN, pack: nil, interface: .en, exportPreference: nil,
                                                   choice: CaseIssuanceChoice(recipient: .init(kind: .client), paper: .letter, deviationReason: "Client's US office files on Letter"))
        #expect(dev.paper == "letter" && dev.paperSource == .chosen && dev.defaultPaper == "a4" && dev.deviationReason == "Client's US office files on Letter")
    }

    @Test("§7 fixture: Indian matter in Hindi on a US Mac → French report on A4 keeping the Hindi quotation; PDF and DOCX geometry, Indic/CJK, redaction, receipt, reverify after switches, later translation is a new artifact")
    func sectionSevenFixture() async throws {
        let r = try await ProcedurePilotTests.rig()
        let matter = try await ProcedurePilotTests.indianMatter(r)
        let (outputs, temp) = try Self.outputs(r)
        defer { try? FileManager.default.removeItem(at: temp) }
        // A protected identity (a confidential source) must never leave.
        try await JobResultRepository(database: r.db).save(caseID: matter, jobID: "jrn.source-vault", family: .controlledDisclosure, state: .draft,
            content: JobResultContent(rows: [JobResultRow(title: "Source A", fields: ["protected": "yes", "identity": Self.protectedName])]), actor: "Adv. Rao")
        let quote = CaseIssuedText.quotation(original: Self.hindiQuote, sourceReference: "Order of 03.12.2026, p. 2", originalLanguage: "hi")
        let name = Self.protectedName, cjk = Self.cjkSample
        let render: @Sendable (CaseFileSnapshot) -> String = { s in
            "# \(s.caseHeader.title)\n\n" + CaseContextText.text("issue.block.recipient", "Recipient") + "\n\n" + quote
                + "\nSample: \(cjk)\nTold to us by \(name).\n"
        }
        // The interface is Hindi; the Mac is configured for the US; the report is French.
        let issuance = try await L10n.withLanguage(.hi) {
            try await outputs.resolveIssuance(caseID: matter, deliverable: .caseFileReport,
                                              choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .court, name: "City Civil Court, Mumbai"), language: .fr),
                                              interface: .hi, exportPreference: nil)
        }
        #expect(issuance.paper == "a4" && issuance.language == "fr" && issuance.packID == ProcedurePacksBundled.indiaCourtLinkedID)
        let pdfPkg = try await outputs.prepareReportDocument(caseID: matter, format: .pdf, actor: "Adv. Rao", issuance: issuance, render: render)
        let docxPkg = try await outputs.prepareReportDocument(caseID: matter, format: .docx, actor: "Adv. Rao", issuance: issuance, render: render)
        // The authored fixed text is French; the quotation, its reference and the court's name are as written.
        let frRecipient = L10n.withLanguage(.fr) { CaseContextText.text("issue.block.recipient", "Recipient") }
        #expect(frRecipient != "Recipient", "the French catalogue is in the build")
        #expect(pdfPkg.text.contains(frRecipient) && pdfPkg.text.contains(Self.hindiQuote) && pdfPkg.text.contains("Order of 03.12.2026, p. 2"))
        #expect(pdfPkg.text.contains("City Civil Court, Mumbai"))
        #expect(!pdfPkg.text.contains(Self.protectedName) && pdfPkg.text.contains("[PROTECTED SOURCE]"))
        // PDF page geometry is A4 although the Mac is a US one.
        let doc = try #require(PDFDocument(data: pdfPkg.data))
        let box = try #require(doc.page(at: 0)).bounds(for: .mediaBox)
        #expect(abs(box.width - 595.28) < 0.5 && abs(box.height - 841.89) < 0.5)
        // DOCX section size is A4, and the package says French.
        let docXML = String(decoding: try ZIPReader(data: docxPkg.data).read("word/document.xml"), as: UTF8.self)
        #expect(docXML.contains("<w:pgSz w:w=\"11906\" w:h=\"16838\"/>"))
        let core = String(decoding: try ZIPReader(data: docxPkg.data).read("docProps/core.xml"), as: UTF8.self)
        #expect(core.contains("<dc:language>fr</dc:language>"))
        // Indic and CJK samples render and extract from both files.
        let pdfText = try #require(CaseReportDocumentRenderer.pdfText(pdfPkg.data))
        let compact = pdfText.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
        // PDFKit's plain text layer reads glyphs: Devanagari's shaped clusters (conjuncts, vowel signs) are not in it. Core Text
        // writes each shaped cluster's exact characters as ActualText, which an ActualText-aware reader returns; the
        // unshaped letters and digits are in the plain layer.
        let clusters = Set(Self.actualTexts(pdfPkg.data))
        #expect(["की", "प्र", "णि", "ति", "दि", "दी"].allSatisfy(clusters.contains), "shaped clusters carried as ActualText: \(clusters)")
        #expect(compact.contains("आदेश") && compact.contains("2026को"))
        #expect(compact.contains(Self.cjkSample))
        #expect(!pdfText.contains(Self.protectedName))
        let docxText = try #require(CaseReportDocumentRenderer.docxText(docxPkg.data))
        #expect(docxText.contains(Self.hindiQuote) && docxText.contains(Self.cjkSample) && !docxText.contains(Self.protectedName))
        // Issue (write) and compare the protected receipt.
        let url = temp.appendingPathComponent("Rapport.pdf")
        let receipt = await outputs.writeRechecked(pdfPkg, to: url)
        #expect(receipt.status == .written && receipt.recorded, "\(receipt.summary)")
        let bytes = try Data(contentsOf: url)
        #expect(StudioRecordRepository.sha256(bytes) == receipt.fileSHA256)
        let recorded = try #require(try await outputs.outputs(caseID: matter).first { $0.status == .written })
        #expect(recorded.fileSHA256 == receipt.fileSHA256)
        #expect(try await outputs.issuance(outputID: recorded.id) == issuance)
        // Switch the region and the export language: verifying the original bytes still succeeds (no re-render).
        InterfaceLanguage.setExportLanguage(.de, UserDefaults(suiteName: "cs5-\(UUID().uuidString)") ?? .standard)
        let again = try await L10n.withLanguage(.de) { try await outputs.verifyIssued(outputID: recorded.id, bytes: bytes) }
        #expect(again == .matches(outputID: recorded.id, issuance: issuance))
        var tampered = bytes; tampered.append(0x20)
        guard case .differs = try await outputs.verifyIssued(outputID: recorded.id, bytes: tampered) else { Issue.record("a changed file must not verify"); return }
        // A later translation is a new recorded artifact naming the original.
        let german = try await outputs.resolveIssuance(caseID: matter, deliverable: .caseFileReport,
                                                       choice: CaseIssuanceChoice(recipient: issuance.recipient, language: .de, translationOf: recorded.id),
                                                       interface: .hi, exportPreference: nil)
        let dePkg = try await outputs.prepareReportDocument(caseID: matter, format: .pdf, actor: "Adv. Rao", issuance: german, render: render)
        let deReceipt = await outputs.writeRechecked(dePkg, to: temp.appendingPathComponent("Bericht.pdf"))
        #expect(deReceipt.status == .written && deReceipt.id != recorded.id)
        let issued = try await outputs.issuedOutputs(caseID: matter)
        #expect(issued.count == 2 && issued.contains { $0.issuance?.translationOf == recorded.id && $0.issuance?.language == "de" })
        // The original still verifies, unchanged.
        #expect(try await outputs.verifyIssued(outputID: recorded.id, bytes: bytes) == .matches(outputID: recorded.id, issuance: issuance))
    }

    /// Every ActualText string of a PDF's marked-content spans (BDC with an inline property list), page by page.
    static func actualTexts(_ data: Data) -> [String] {
        guard let provider = CGDataProvider(data: data as CFData), let doc = CGPDFDocument(provider) else { return [] }
        final class Box { var out: [String] = [] }
        let box = Box()
        let table = CGPDFOperatorTableCreate()
        CGPDFOperatorTableSetCallback(table!, "BDC") { scanner, info in
            var dict: CGPDFDictionaryRef?
            guard CGPDFScannerPopDictionary(scanner, &dict), let d = dict, let info else { return }
            var str: CGPDFStringRef?
            if CGPDFDictionaryGetString(d, "ActualText", &str), let s = str, let text = CGPDFStringCopyTextString(s) {
                Unmanaged<Box>.fromOpaque(info).takeUnretainedValue().out.append(text as String)
            }
        }
        guard let table else { return [] }
        for i in 1...max(1, doc.numberOfPages) {
            guard let page = doc.page(at: i) else { continue }
            let stream = CGPDFContentStreamCreateWithPage(page)
            let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(box).toOpaque())
            CGPDFScannerScan(scanner)
        }
        return box.out
    }

    @Test("An authored persona output goes through the same frozen path: language, paper and template recorded; redaction holds")
    func authoredOutput() async throws {
        let r = try await ProcedurePilotTests.rig()
        let matter = try await ProcedurePilotTests.indianMatter(r)
        let (outputs, temp) = try Self.outputs(r)
        defer { try? FileManager.default.removeItem(at: temp) }
        let issuance = try await outputs.resolveIssuance(caseID: matter, deliverable: CaseDeliverable(templateID: "test.schedule", version: "2"),
                                                         choice: CaseIssuanceChoice(recipient: .init(kind: .client), language: .ja),
                                                         interface: .en, exportPreference: nil)
        let pkg = try await outputs.prepareIssuedDocument(caseID: matter, kind: .studioReport, format: .docx, issuance: issuance, actor: "Adv. Rao",
                                                          citations: [], selection: "Test schedule") { "# Schedule\n\n- " + Self.cjkSample }
        #expect(pkg.manifest?.issuance?.templateID == "test.schedule" && pkg.manifest?.issuance?.language == "ja" && pkg.manifest?.format == "docx")
        let receipt = await outputs.writeRechecked(pkg, to: temp.appendingPathComponent("schedule.docx"))
        #expect(receipt.status == .written, "\(receipt.summary)")
        let rec = try #require(try await outputs.outputs(caseID: matter).first { $0.status == .written })
        #expect(try await outputs.issuance(outputID: rec.id)?.templateVersion == "2")
    }

    @Test("A report received as evidence keeps its text, heading hierarchy and bytes; the app does not re-render it")
    func receivedReport() throws {
        let text = "# Expert report\n\n1. Instructions\nI was asked to examine the ledger.\n2. Findings\n2.1 Cash book\nThe entries differ.\n2.2 Bank statements\nThey agree.\n3. Opinion\n"
        let bytes = Data(text.utf8)
        let received = CaseReceivedReport(sourceVersionID: UUID(), artifact: bytes, text: text)
        #expect(received.headings == [.init(level: 1, text: "Expert report"), .init(level: 1, text: "Instructions"), .init(level: 1, text: "Findings"),
                                      .init(level: 2, text: "Cash book"), .init(level: 2, text: "Bank statements"), .init(level: 1, text: "Opinion")])
        #expect(received.text == text && received.isUnchanged(bytes) && !received.isUnchanged(Data((text + " ").utf8)))
    }
}
