//
//  EmailPersonaCasesTests.swift
//  KalsmritikoshTests
//
//  E-mail and attachments (owner 2026-12-21: "complete all fix and test with different cases of each persona") — the
//  e-mail reading (mailin's readers: OST/PST, TNEF, S/MIME signatures and decryption, Outlook for Mac .olm; and the
//  MIME path: forwarded messages, uuencode, RFC 2231/2047 names, invitations, single-part files) run END TO END for each
//  of the nine personas of docs/owner-instructions-2026-12-10/Kalsmritikosh_Nine_Persona_Workflows.md, each case in a
//  case of its own with that persona's assignment confirmed and a country of its own, through the real intake
//  (CaseDocumentAdder → IngestCoordinator → ledger): what each persona's mail holds is found by search, and what could
//  not be read is said on the import receipt — never silently missing.
//
//  1 Investigator           Outlook 2013 offline store (.ost, real file); a tip-off with a uuencoded note
//  2 Lawyer                  S/MIME signed approval — valid; a copy altered after signing — invalid, said
//  3 HR / Compliance         S/MIME encrypted complaint opened with the recipient's key; one for someone else — locked
//  4 Forensic accountant     winmail.dat (TNEF) with the remittance file; an invoice PDF sent as the whole body
//  5 Insurance SIU           Outlook for Mac archive (.olm) of a claim with the adjuster's note attached
//  6 Journalist              real Outlook for Mac export (.olm, Polish/Japanese); Japanese and German file names
//  7 Researcher / Historian  Apple Mail export (Name.mbox/mbox) of two letters; an iCalendar invitation
//  8 Genealogist             a forwarded family letter carrying a register scan (read by recognition) and a PDF
//  9 Individual / Family     a refund thread: forwarded receipt; an opaque-signed bank notice (smime.p7m)
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import CoreGraphics
import Testing
@testable import Kalsmritikosh

/// A recogniser that "reads" every picture as the given lines.
private final class PersonaLinesOCR: OCREngine, @unchecked Sendable {
    nonisolated var engineID: String { "persona-lines-stub" }
    let lines: [String]
    init(_ lines: [String]) { self.lines = lines }
    func recognizePrinted(at url: URL) async -> [String] { lines }
    func recognizeHandwritten(at url: URL) async -> [String] { [] }
    func recognizeTable(at url: URL) async -> [[String]] { [] }
    func recognizeRegion(at url: URL) async -> OCRRegionReading {
        OCRRegionReading(lines: lines.map { OCRLine(text: $0, confidence: -1, boundingBox: .zero) }, boxesKnown: false)
    }
}

/// Serialized: the encrypted cases set SMIMEReading.testKeys (the keychain seam), which is process-wide.
@Suite("E-mail for each of the nine personas, end to end", .serialized)
struct EmailPersonaCasesTests {

    struct Run {
        let rig: FormatCorpusTests.Rig
        /// filename → source version id of each file added.
        let roots: [String: UUID]
    }

    /// A case for `persona` / `assignment` in `country`, the files added to it as a person adds them, each ingested.
    static func run(_ persona: String, _ assignment: String, country: String, files: [(name: String, data: Data)],
                    ocr: (any OCREngine)? = nil) async throws -> Run {
        let r = try await FormatCorpusTests.rig(ocr: ocr)
        _ = try await CaseContextService(database: r.db).confirmLegacy(
            caseID: r.caseID, proposal: CaseContextProposal(personaID: persona, assignmentID: assignment, country: country), actor: "Ada")
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        var urls: [URL] = []
        for f in files {
            let url = input.appendingPathComponent(f.name)
            try f.data.write(to: url)
            urls.append(url)
        }
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: urls, actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        var roots: [String: UUID] = [:]
        for f in files {
            roots[f.name] = try await r.db.query("SELECT id FROM source_versions WHERE filename = ? LIMIT 1;", [.text(f.name)]).first?.uuid(0)
        }
        return Run(rig: r, roots: roots)
    }

    static func found(_ run: Run, _ keys: [String], sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let chunks = ChunksRepository(database: run.rig.db)
        for key in keys {
            let hits = try await chunks.searchFTSPhrase(key, limit: 3)
            #expect(!hits.isEmpty, "\(key) found by search", sourceLocation: sourceLocation)
        }
    }

    static func reading(_ run: Run, _ name: String) async throws -> ImportVersionReading {
        let root = try #require(run.roots[name] ?? nil, "\(name) was added")
        return try #require(await ImportReceiptLoader(database: run.rig.db).versionReading(root))
    }

    static func parse(_ eml: Data, _ name: String = "m.eml") async throws -> ParsedDocument {
        try await EmailStructuralParser().parse(data: eml, filename: name, type: .eml, logicalSourceID: UUID(), sourceVersionID: UUID())
    }

    /// An Outlook for Mac archive with one message record and one attachment (the shape Outlook writes).
    static func olm(subject: String, from: (name: String, address: String), body: String,
                    attachment: (name: String, text: String)?) -> Data {
        var z = ZIPArchiveWriter()
        var attachmentXML = ""
        if let attachment {
            let member = "Local/com.microsoft.__Messages/Inbox/com.microsoft.__Attachments/a_0000"
            z.addFile(path: member, text: attachment.text)
            attachmentXML = "<OPFMessageCopyAttachmentList><messageAttachment OPFAttachmentName=\"\(attachment.name)\" "
                + "OPFAttachmentContentType=\"text/plain\" OPFAttachmentURL=\"\(member)\"/></OPFMessageCopyAttachmentList>"
        }
        z.addFile(path: "Local/com.microsoft.__Messages/Inbox/message_00000.xml", text: """
        <?xml version="1.0" encoding="UTF-8"?><emails><email>\
        <OPFMessageCopySubject>\(subject)</OPFMessageCopySubject>\
        <OPFMessageCopyFromAddresses><emailAddress OPFContactEmailAddressAddress="\(from.address)" \
        OPFContactEmailAddressName="\(from.name)"/></OPFMessageCopyFromAddresses>\
        <OPFMessageCopySentTime>2026-02-11T09:30:00</OPFMessageCopySentTime>\
        <OPFMessageCopyBody>\(body)</OPFMessageCopyBody>\(attachmentXML)</email></emails>
        """)
        z.addFile(path: "Local/Contacts/Contacts.xml", text: "<contacts><contact/><contact/></contacts>")
        return z.build()
    }

    // MARK: 1 Investigator

    @Test("Investigator: the Outlook 2013 offline store (.ost) — its three messages found by search",
          .enabled(if: FileManager.default.isReadableFile(atPath: MailinPortedReaderTests.ost2013.path), "example-2013.ost not in /tmp/kals-mail-fixtures"))
    func investigatorOST() async throws {
        let run = try await Self.run("investigator", "investigator.internal", country: "IN",
                                     files: [("custodian.ost", try Data(contentsOf: MailinPortedReaderTests.ost2013))])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["Microsoft Outlook Test Message", "Test 2"])
        let reading = try await Self.reading(run, "custodian.ost")
        #expect(reading.encryptedMessages == 0 && reading.attachmentsNotRead == 0, "\(reading)")
    }

    @Test("Investigator: a tip-off whose note is uuencoded in the text — the note is its own document, found by search")
    func investigatorUuencodedTip() async throws {
        let run = try await Self.run("investigator", "investigator.policing", country: "UK",
                                     files: [("tipoff.eml", MailFixtureBytes.withUuencode(fileName: "ledger.txt", fileText: "Cash ledger TIP-6120 Harbour Road"))])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["TIP-6120", "the note follows"])
    }

    // MARK: 2 Lawyer

    @Test("Lawyer: an S/MIME signed approval — the signature checked (valid), its text found; the altered copy is invalid and said")
    func lawyerSignedApproval() async throws {
        let signer = try SMIMEPortableTests.rsaIdentity("Bernard Chung", email: "bernard@example.invalid")
        let good = try SMIMEPortableTests.multipartSigned(signer, from: "Bernard Chung <bernard@example.invalid>")
        let altered = try SMIMEPortableTests.multipartSigned(signer, from: "Bernard Chung <bernard@example.invalid>", tamper: true)
        let run = try await Self.run("lawyer", "lawyer.contractReview", country: "UK",
                                     files: [("approval.eml", good), ("approval-copy.eml", altered)])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["SIG-2207", "4,750.00", "7,450.00"])
        let goodDoc = try await Self.parse(good)
        #expect(goodDoc.warnings.contains { $0.code == "eml.signed" && $0.message.contains("Valid Signature") && $0.message.contains("Bernard Chung") },
                "\(goodDoc.warnings.map(\.message))")
        let badDoc = try await Self.parse(altered)
        #expect(badDoc.warnings.contains { $0.code == EmailStructuralParser.signatureInvalidCode && $0.message.contains("changed after signing") },
                "\(badDoc.warnings.map(\.message))")
    }

    @Test("Lawyer: a signer who is not the sender is said (signer does not match sender)")
    func lawyerSignerMismatch() async throws {
        let signer = try SMIMEPortableTests.rsaIdentity("Bernard Chung", email: "bernard@example.invalid")
        let doc = try await Self.parse(try SMIMEPortableTests.multipartSigned(signer, from: "Counsel <counsel@example.invalid>"))
        #expect(doc.warnings.contains { $0.message.contains(SMIMEReading.Verdict.validSignerMismatch.rawValue) }, "\(doc.warnings.map(\.message))")
    }

    // MARK: 3 HR / Compliance

    @Test("HR / Compliance: an encrypted complaint is opened with the recipient's key — its text and attachment found; the receipt counts nothing encrypted")
    func complianceEncryptedOpened() async throws {
        let recipient = try SMIMEPortableTests.rsaIdentity("HR Desk", email: "hr@example.invalid")
        SMIMEReading.testKeys = [(recipient.privateKey, recipient.certificate)]
        defer { SMIMEReading.testKeys = nil }
        let run = try await Self.run("compliance", "compliance.complaintInvestigation", country: "DE",
                                     files: [("complaint.eml", try SMIMEPortableTests.encryptedMessage(for: recipient))])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["ENC-5521", "TRM-8812"])
        let reading = try await Self.reading(run, "complaint.eml")
        #expect(reading.encryptedMessages == 0, "\(reading)")
    }

    @Test("HR / Compliance: a complaint encrypted for someone else stays locked — kept, and the receipt says it is encrypted")
    func complianceEncryptedLocked() async throws {
        let recipient = try SMIMEPortableTests.rsaIdentity("Board", email: "board@example.invalid")
        let other = try SMIMEPortableTests.rsaIdentity("HR Desk", email: "hr@example.invalid")
        SMIMEReading.testKeys = [(other.privateKey, other.certificate)]
        defer { SMIMEReading.testKeys = nil }
        let run = try await Self.run("compliance", "compliance.disciplinary", country: "FR",
                                     files: [("board-only.eml", try SMIMEPortableTests.encryptedMessage(for: recipient))])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        let reading = try await Self.reading(run, "board-only.eml")
        #expect(reading.encryptedMessages == 1, "\(reading)")
        #expect(reading.partsNotReadLine?.contains("Encrypted e-mail") == true, "\(reading.partsNotReadLine ?? "nil")")
        let doc = try await Self.parse(try SMIMEPortableTests.encryptedMessage(for: recipient))
        #expect(doc.warnings.contains { $0.code == EmailStructuralParser.encryptedCode && $0.message.contains("no matching private key") },
                "\(doc.warnings.map(\.message))")
    }

    // MARK: 4 Forensic accountant

    @Test("Forensic accountant: winmail.dat (TNEF) — the remittance file inside it is read and found")
    func accountantWinmail() async throws {
        let run = try await Self.run("forensicAccountant", "forensicAccountant.investigativeAccounting", country: "US",
                                     files: [("remittance.eml", MailFixtureBytes.withWinmail(tnefBody: "Payment run PRN-3302", fileName: "remittance.txt",
                                                                                            fileText: "Remittance RA-8841 to Harbour Supplies 12,400.00"))])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["PRN-3302", "RA-8841"])
        let reading = try await Self.reading(run, "remittance.eml")
        #expect(reading.attachmentsNotRead == 0, "\(reading)")
    }

    @Test("Forensic accountant: an invoice sent as the whole body (application/pdf) is read as a file, not as base64 text")
    func accountantSinglePartInvoice() async throws {
        let eml = MailFixtureBytes.single(["Subject: Invoice INV-7720"], contentType: "application/pdf; name=\"invoice.pdf\"", encoding: "base64",
                                          body: MailFixtureBytes.base64Lines(MailFixtureBytes.pdf("Invoice INV-7720 total 9,860.00")))
        let run = try await Self.run("forensicAccountant", "forensicAccountant.damagesAnalysis", country: "IN", files: [("invoice.eml", eml)])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["9,860.00"])
    }

    // MARK: 5 Insurance SIU

    @Test("Insurance SIU: an Outlook for Mac archive of a claim — the message and the adjuster's note found; contacts counted out")
    func siuOLMClaim() async throws {
        let archive = Self.olm(subject: "Sinistro SIN-4410", from: ("Ana Souza", "ana@example.invalid"),
                               body: "Relato do sinistro em Campinas, veículo ABC-1234.",
                               attachment: ("vistoria.txt", "Vistoria VST-2290 danos no para-choque"))
        let run = try await Self.run("siu", "siu.investigation", country: "BR", files: [("claims.olm", archive)])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["SIN-4410", "ABC-1234", "VST-2290"])
        let doc = try await OLMStructuralParser().parse(data: archive, filename: "claims.olm", type: .olm, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.extractionStatus == .complete && doc.warnings.contains { $0.code == "olm.not_mail" && $0.message.contains("2 contact") },
                "\(doc.warnings.map(\.message))")
    }

    @Test("Insurance SIU: a damaged archive is said, never an empty success")
    func siuDamagedOLM() async throws {
        var bytes = [UInt8](Self.olm(subject: "S", from: ("A", "a@example.invalid"), body: "B", attachment: nil))
        bytes.removeLast(30)   // the end of the central directory gone
        let doc = try await OLMStructuralParser().parse(data: Data(bytes), filename: "cut.olm", type: .olm, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.extractionStatus == .corrupt && doc.warnings.contains { $0.code == "olm.unreadable" })
    }

    // MARK: 6 Journalist

    @Test("Journalist: a real Outlook for Mac export — the Polish/Japanese subject and both attachments are in the ledger")
    func journalistRealOLM() async throws {
        let run = try await Self.run("journalist", "journalist.investigativeReporting", country: "JP",
                                     files: [("source.olm", try Data(contentsOf: MailinOLMReaderTests.fixture))])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["OfficeIMO", "Offline synthetic message"])
        let root = try #require(run.roots["source.olm"] ?? nil)
        let names = try await run.rig.db.query("""
            SELECT sv.filename FROM source_version_relations r JOIN source_versions sv ON upper(sv.id) = upper(r.child_source_version_id)
             WHERE r.parent_source_version_id = ?;
            """, [.uuid(root)]).compactMap { $0.string(0) }
        #expect(names.contains { $0.hasPrefix("pixel") } && names.contains { $0.precomposedStringWithCanonicalMapping.hasPrefix("zażółć") }, "\(names)")
    }

    @Test("Journalist: Japanese (RFC 2231) and German (RFC 2047) file names arrive as written and their text is found")
    func journalistEncodedNames() async throws {
        let run = try await Self.run("journalist", "journalist.factChecking", country: "DE", files: [("names.eml", MailFixtureBytes.withEncodedNames())])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["JP-6613", "DE-5582"])
    }

    // MARK: 7 Researcher / Historian

    @Test("Researcher / Historian: an Apple Mail export (Name.mbox/mbox) — both letters found")
    func researcherAppleMailExport() async throws {
        let mbox = """
        From archive@example.invalid Mon Mar 02 09:00:00 1998
        From: Archive Office <archive@example.invalid>
        Subject: Letter of 1998
        Date: Mon, 02 Mar 1998 09:00:00 +0000

        The parish ledger ARC-1998 was transferred to the county.

        From archive@example.invalid Tue Mar 03 09:00:00 1998
        From: Archive Office <archive@example.invalid>
        Subject: Second letter
        Date: Tue, 03 Mar 1998 09:00:00 +0000

        Box ARC-2210 holds the minute books.

        """
        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        _ = try await CaseContextService(database: r.db).confirmLegacy(
            caseID: r.caseID, proposal: CaseContextProposal(personaID: "researcher", assignmentID: "researcher.archival", country: "UK"), actor: "Ada")
        let folder = r.dir.appendingPathComponent("in/Letters.mbox", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("mbox")
        try Data(mbox.utf8).write(to: url)
        #expect(SourceType.detect(from: url) == .mbox)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        try await Self.found(Run(rig: r, roots: [:]), ["ARC-1998", "ARC-2210"])
    }

    @Test("Researcher / Historian: an iCalendar invitation attached to a message is read as text and found")
    func researcherInvitation() async throws {
        let run = try await Self.run("researcher", "researcher.reproducibility", country: "US",
                                     files: [("invite.eml", MailFixtureBytes.withInvite(summary: "Seminar SEM-4471 on the 1871 census"))])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["SEM-4471"])
    }

    // MARK: 8 Genealogist

    @Test("Genealogist: a forwarded family letter — its text, its PDF and the register scan (read by recognition) are found")
    func genealogistForwardedLetter() async throws {
        let eml = MailFixtureBytes.forwarded(outerText: "Forwarding grandmother's letter.", innerSubject: "Letter from Calcutta",
                                             innerText: "Your grandfather was born in 1907, see GEN-1907.",
                                             pdfText: "Baptism register BAP-1907 St Andrew's", zipText: "Family tree notes FAM-0042")
        let run = try await Self.run("genealogist", "genealogist.relationship", country: "IN", files: [("letter.eml", eml)],
                                     ocr: PersonaLinesOCR(["Birth register entry BRN-1907 Sasmal"]))
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["GEN-1907", "BAP-1907", "FAM-0042", "BRN-1907"])
    }

    @Test("Genealogist: a message attached inside winmail.dat is read as an e-mail of its own")
    func genealogistNestedTNEF() async throws {
        let inner = MailFixtureBytes.tnef(subject: "Cousin's reply", body: "The marriage was in 1932, record MAR-1932.", files: [])
        let outer = MailFixtureBytes.tnef(subject: "Family records", body: "Records attached.", files: [("winmail.dat", inner)])
        let eml = MailFixtureBytes.multipart(["Subject: Family records"], parts: [
            MailFixtureBytes.textPart("See the attachment."),
            MailFixtureBytes.filePart("winmail.dat", type: "application/ms-tnef", outer),
        ])
        let run = try await Self.run("genealogist", "genealogist.event", country: "UK", files: [("family.eml", eml)])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["MAR-1932"])
    }

    // MARK: 9 Individual / Family

    @Test("Individual / Family: a refund thread — the forwarded receipt PDF and the zipped note are found")
    func individualRefund() async throws {
        let eml = MailFixtureBytes.forwarded(outerText: "Please refund order ORD-5521.", innerSubject: "Your order",
                                             innerText: "Order ORD-5521 shipped.", pdfText: "Receipt RCP-5521 total 89.99",
                                             zipText: "Warranty WTY-0099")
        let run = try await Self.run("individual", "individual.refund", country: "US", files: [("refund.eml", eml)],
                                     ocr: PersonaLinesOCR(["Delivery photo DLV-5521"]))
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["ORD-5521", "RCP-5521", "WTY-0099"])
    }

    @Test("Individual / Family: an opaque-signed bank notice (smime.p7m) — read, and its signature checked")
    func individualSignedNotice() async throws {
        let bank = try SMIMEPortableTests.rsaIdentity("Example Bank", email: "notices@bank.example.invalid")
        let entity = "Content-Type: text/plain; charset=utf-8\r\n\r\nYour account notice BNK-3390: the deposit was returned.\r\n"
        let p7m = try CMSBuilder.signed(Data(entity.utf8), detached: false, certificate: bank.certificate, signatureAlgorithmOID: CMSOID.sha256WithRSA,
                                        sign: SMIMEPortableTests.sign(bank, .rsaSignatureMessagePKCS1v15SHA256))
        let eml = MailFixtureBytes.single(["From: Example Bank <notices@bank.example.invalid>", "Subject: Account notice"],
                                          contentType: "application/pkcs7-mime; smime-type=signed-data; name=\"smime.p7m\"",
                                          encoding: "base64", body: MailFixtureBytes.base64Lines(p7m))
        let run = try await Self.run("individual", "individual.dispute", country: "IN", files: [("notice.eml", eml)])
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        try await Self.found(run, ["BNK-3390"])
        let doc = try await Self.parse(eml)
        #expect(doc.warnings.contains { $0.code == "eml.signed" && $0.message.contains("Valid Signature") && $0.message.contains("Example Bank") },
                "\(doc.warnings.map(\.message))")
    }
}
#endif
