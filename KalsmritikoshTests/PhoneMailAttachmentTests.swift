//
//  PhoneMailAttachmentTests.swift
//  KalsmritikoshTests
//
//  Release list A1 (owner 2026-12-21: "e-mail all formats and attachments, Mac and phone") — the PHONE reader
//  (KalsmritikoshViewer CaseLocalReader + CaseMailText, compiled into this Mac host) reads an e-mail's attached files on
//  the device: each at the place the message gave it, as the kind of file it is; a picture read by recognition is a
//  draft for a person; a file this device does not read keeps its place unread with its reason; winmail.dat and S/MIME
//  signed content are read with the shared readers (SyncCore); the detached signature is not a document; RFC 2231 names
//  are decoded; a retry reads only the attachments still unread.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

/// A recogniser that "reads" every picture as the given lines.
private nonisolated final class PhoneLines: CasePageRecognizer, @unchecked Sendable {
    let lines: [String]
    init(_ lines: [String]) { self.lines = lines }
    func recognize(_ image: URL, language: String) async -> CaseReadResult {
        CaseReadResult(method: "ocr", status: .read, reason: nil, segments: lines.map { CaseReadSegment(locator: .page, start: 1, end: 1, text: $0) })
    }
}

@Suite("Phone: an e-mail's attached files are read on the device")
struct PhoneMailAttachmentTests {

    static func readings(_ eml: Data, pages: (any CasePageRecognizer)? = PhoneLines(["Scan line SCN-7731"]),
                         only: [Int]? = nil) async throws -> [CaseReadResult] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("phone-mail-\(UUID().uuidString).eml")
        try eml.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return await CaseLocalReader(pages: pages, speech: nil).readings(url, kind: .file, language: "und", pages: only)
    }

    static func text(_ r: CaseReadResult) -> String { r.segments.map(\.text).joined(separator: "\n") }

    @Test("A forwarded message: its PDF read, its picture a draft, the outer ZIP kept unread with its reason; each at its own place")
    func forwarded() async throws {
        let results = try await Self.readings(MailFixtureBytes.forwarded())
        let base = try #require(results.first)
        #expect(base.reason == .attachmentsNotRead && base.unreadPages.count == base.unreadAttachments.count, "\(base.unreadAttachments)")
        #expect(results.count == 1 + base.unreadAttachments.count)
        // Every attachment reading speaks only for its own place, in the order the message lists them.
        for (i, r) in results.dropFirst().enumerated() {
            #expect(r.pages == [base.unreadPages[i]])
            #expect(r.segments.allSatisfy { $0.locator == .row && Int($0.start) == base.unreadPages[i] })
        }
        let all = results.dropFirst().map(Self.text).joined(separator: "\n")
        // The forwarded message is read as a message, with its own PDF and picture.
        #expect(all.contains("PEN-9981") && all.contains("PDF-4471"), "\(all)")
        // The outer inline picture: recognition makes it a draft.
        let logo = try #require(results.dropFirst().first { $0.segments.first?.text == "logo.png" })
        #expect(logo.needsReview && Self.text(logo).contains("SCN-7731"))
        // The ZIP is not read on this device: its place stays unread, with the reason.
        let zip = try #require(results.dropFirst().first { $0.pages == [base.unreadPages[base.unreadAttachments.firstIndex(of: "notes.zip") ?? 0]] })
        #expect(zip.status == .notRead && zip.reason == .readOnMac && zip.unreadPages == zip.pages ?? [])
    }

    @Test("winmail.dat: its text joins the message and the file inside it is read at its own place")
    func winmail() async throws {
        let results = try await Self.readings(MailFixtureBytes.withWinmail())
        let base = try #require(results.first)
        #expect(Self.text(base).contains("TNB-7310"), "\(Self.text(base))")
        #expect(base.unreadAttachments.count == 1 && base.unreadAttachments[0].hasPrefix("advice"))
        let file = try #require(results.dropFirst().first)
        #expect(file.status == .read && Self.text(file).contains("RA-6652") && !file.needsReview)
    }

    @Test("S/MIME: the signed message's text and file are read; the detached signature is not listed as a file")
    func smime() async throws {
        let opaque = try await Self.readings(MailFixtureBytes.signedMessage(text: "Signed body SGN-1180", file: ("terms.txt", "text/plain", Data("Terms TRM-4402".utf8))))
        #expect(Self.text(try #require(opaque.first)).contains("SGN-1180"))
        #expect(opaque.dropFirst().map(Self.text).joined().contains("TRM-4402"))
        let signer = try SMIMEPortableTests.rsaIdentity("Bernard Chung", email: "bernard@example.invalid")
        let detached = try await Self.readings(try SMIMEPortableTests.multipartSigned(signer, from: "bernard@example.invalid"))
        let base = try #require(detached.first)
        #expect(Self.text(base).contains("SIG-2207") && base.unreadAttachments.isEmpty && base.reason == nil, "\(base.unreadAttachments)")
    }

    @Test("RFC 2231 and 2047 names arrive as written and both files are read")
    func encodedNames() async throws {
        let results = try await Self.readings(MailFixtureBytes.withEncodedNames())
        let base = try #require(results.first)
        #expect(base.unreadAttachments == ["請求書.txt", "Überweisung.txt"], "\(base.unreadAttachments)")
        let all = results.dropFirst().map(Self.text).joined(separator: "\n")
        #expect(all.contains("JP-6613") && all.contains("DE-5582"), "\(all)")
        #expect(results.dropFirst().allSatisfy { $0.status == .read })
    }

    @Test("A retry reads only the attachments asked for, never the message again")
    func retry() async throws {
        let eml = MailFixtureBytes.withEncodedNames()
        let base = try #require(try await Self.readings(eml).first)
        let second = try #require(base.unreadPages.last)
        let again = try await Self.readings(eml, only: [second])
        #expect(again.count == 1 && again[0].pages == [second] && Self.text(again[0]).contains("DE-5582"))
    }

    @Test("The corpus message with a scanned PDF, a Word letter and a photo: every attachment is read here (scans and the photo as drafts)")
    func corpusMessage() async throws {
        let url = FormatCorpus.folder.appendingPathComponent("IN-mail-with-attachments.eml")
        let results = try await Self.readings(try Data(contentsOf: url), pages: PhoneLines(["भुगतान IN-4417 सुनीता"]))
        let base = try #require(results.first)
        #expect(results.count == 1 + base.unreadAttachments.count && base.unreadAttachments.count >= 3, "\(base.unreadAttachments)")
        #expect(results.dropFirst().allSatisfy { $0.status != .notRead }, "\(results.dropFirst().map { ($0.segments.first?.text ?? "", $0.status, $0.reason) })")
        #expect(results.dropFirst().contains { $0.needsReview }, "a scan or the photo is a draft for a person")
    }

    // MARK: Through the phone's case store

    static func mail(_ parts: [MailFixtureBytes.Part]) -> Data {
        MailFixtureBytes.multipart(["Subject: Harbour Lane"], parts: [MailFixtureBytes.textPart("Message body MSG-3301.")] + parts)
    }

    @Test("Phone case store: a message whose attachments are all read counts as read, and the attachment's text is found at its place")
    func storeAllRead() async throws {
        let f = try await PilotFixture.make("a1-mail-read"); defer { f.cleanUp() }
        let c = try await f.openCase("Harbour Lane mail", .investigator, country: "GB", assignment: "investigator.internal",
                                     jurisdiction: "GB-ENG", recipients: ["Audit committee"])
        let eml = Self.mail([MailFixtureBytes.filePart("note.txt", type: "text/plain", Data("Ledger note NOTE-7701".utf8))])
        let ev = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Mail", parts: [try SliceFixture.data(eml, f.dir, "eml")]),
                                                      to: c.id, as: f.owner).value)
        _ = await f.store.setEvidenceLanguage(ev.id, "en", as: f.owner)
        let entry = try #require(await f.store.readEvidence(ev.id, with: CaseLocalReader(pages: nil, speech: nil), as: f.owner).value)
        #expect(entry.status == .read, "\(entry)")
        let hit = try #require(await f.store.findPassages("NOTE-7701", in: c.id, as: f.owner).value?.hits.first)
        #expect(hit.locator == .row)
        #expect(await f.store.findPassages("MSG-3301", in: c.id, as: f.owner).value?.hits.isEmpty == false)
    }

    @Test("Phone case store: an attached photo is a draft — the message waits for review, the photo's text is not case text until approved")
    func storePhotoDraft() async throws {
        let f = try await PilotFixture.make("a1-mail-photo"); defer { f.cleanUp() }
        let c = try await f.openCase("Harbour Lane mail", .investigator, country: "GB", assignment: "investigator.internal",
                                     jurisdiction: "GB-ENG", recipients: ["Audit committee"])
        let eml = Self.mail([MailFixtureBytes.filePart("note.txt", type: "text/plain", Data("Ledger note NOTE-7701".utf8)),
                             MailFixtureBytes.filePart("receipt.png", type: "image/png", MailFixtureBytes.png(seed: 3))])
        let ev = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Mail", parts: [try SliceFixture.data(eml, f.dir, "eml")]),
                                                      to: c.id, as: f.owner).value)
        _ = await f.store.setEvidenceLanguage(ev.id, "en", as: f.owner)
        let entry = try #require(await f.store.readEvidence(ev.id, with: CaseLocalReader(pages: PhoneLines(["Received from A. Rao RCP-5521"]), speech: nil),
                                                            as: f.owner).value)
        #expect(entry.status != .read && entry.reason == CaseReadReason.awaitingReview.rawValue, "\(entry)")
        #expect(await f.store.findPassages("NOTE-7701", in: c.id, as: f.owner).value?.hits.isEmpty == false, "the text attachment is case text at once")
        #expect(await f.store.findPassages("RCP-5521", in: c.id, as: f.owner).value?.hits.isEmpty == true, "a draft is never case text")
        let drafts = try #require(await f.store.readingDrafts(of: ev.id, as: f.owner).value)
        try #require(drafts.count == 1)
        #expect(await f.store.approveReading(drafts[0].id, digest: drafts[0].digest, operation: UUID(), as: f.owner).value != nil)
        #expect(await f.store.findPassages("RCP-5521", in: c.id, as: f.owner).value?.hits.isEmpty == false)
        #expect(await f.store.coverage(of: c.id, as: f.owner).value?.entries.first?.status == .read)
    }

    @Test("Phone case store: an attachment this device does not read (a ZIP) leaves the message partly read")
    func storeZipPartly() async throws {
        let f = try await PilotFixture.make("a1-mail-zip"); defer { f.cleanUp() }
        let c = try await f.openCase("Harbour Lane mail", .investigator, country: "GB", assignment: "investigator.internal",
                                     jurisdiction: "GB-ENG", recipients: ["Audit committee"])
        let eml = Self.mail([MailFixtureBytes.filePart("notes.zip", type: "application/zip", MailFixtureBytes.zip("n.txt", Data("ZIP-5520".utf8)))])
        let ev = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Mail", parts: [try SliceFixture.data(eml, f.dir, "eml")]),
                                                      to: c.id, as: f.owner).value)
        _ = await f.store.setEvidenceLanguage(ev.id, "en", as: f.owner)
        let entry = try #require(await f.store.readEvidence(ev.id, with: CaseLocalReader(pages: nil, speech: nil), as: f.owner).value)
        #expect(entry.status == .partlyRead, "\(entry)")
        #expect(await f.store.findPassages("MSG-3301", in: c.id, as: f.owner).value?.hits.isEmpty == false)
    }
}
#endif
