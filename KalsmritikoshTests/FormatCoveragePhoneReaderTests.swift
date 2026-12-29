//
//  FormatCoveragePhoneReaderTests.swift
//  KalsmritikoshTests
//
//  Format coverage D15 (2026-12-21) — the phone reader (KalsmritikoshViewer CaseLocalReader, compiled into this Mac host)
//  on the corpus files it used to call "unsupportedType" or read as raw source: WebP/GIF/BMP pictures, text in Shift_JIS,
//  Windows-1252 and UTF-16, e-mail messages (MIME decoded, attachments listed), RTF, Excel and PowerPoint; the kinds read
//  only on the Mac said plainly; a single photo's recognition a draft for a person, like a scanned page. No Vision here: a
//  scripted recogniser stands in (Vision stalls CI runners).
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import ImageIO
import Testing
@testable import Kalsmritikosh

/// Answers fixed lines for any picture it is given, and counts the pictures.
private nonisolated final class FixedPages: CasePageRecognizer, @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    let lines: [String]
    init(_ lines: [String]) { self.lines = lines }
    var calls: Int { lock.withLock { n } }
    func recognize(_ image: URL, language: String) async -> CaseReadResult {
        lock.withLock { n += 1 }
        return CaseReadResult(method: "ocr", status: .read, reason: nil, segments: lines.map { CaseReadSegment(locator: .page, start: 1, end: 1, text: $0) })
    }
}

@Suite("Format coverage D15 — the phone reader", .serialized)
struct FormatCoveragePhoneReaderTests {

    static func url(_ name: String) -> URL { FormatCorpus.folder.appendingPathComponent(name) }

    static func read(_ name: String, kind: EvidenceKind = .file, pages: (any CasePageRecognizer)? = nil) async -> CaseReadResult {
        await CaseLocalReader(pages: pages, speech: nil).read(url(name), kind: kind, language: "und")
    }

    static func text(_ r: CaseReadResult) -> String { r.segments.map(\.text).joined(separator: "\n") }

    static func keys(_ name: String) -> [String] { FormatCorpus.entries.first { $0.file == name }?.expectedKeys ?? [] }

    static func expectKeys(_ name: String, in r: CaseReadResult, sourceLocation: SourceLocation = #_sourceLocation) {
        // The ledger's total is a formula written without a cached value (RESULTS.md: expected; Excel stores the value).
        let keys = Self.keys(name).filter { !(name == "BR-ledger-formulas.xlsx" && $0 == "15550.5") }
        #expect(!keys.isEmpty, "\(name) has keys", sourceLocation: sourceLocation)
        for key in keys {
            #expect(FormatCorpus.contains(text(r), key), "\(name): \(key) in \(text(r).prefix(400))", sourceLocation: sourceLocation)
        }
    }

    @Test("WebP, GIF and BMP are pictures: decoded by ImageIO and read by recognition, as a draft for a person")
    func morePictureKinds() async throws {
        for name in ["JP-page.webp", "CN-page.gif", "BR-page.bmp"] {
            let data = try Data(contentsOf: Self.url(name))
            #expect(CaseLocalReader.isImage(data), "\(name)")
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            #expect(CGImageSourceCreateImageAtIndex(source, 0, nil) != nil, "\(name) decodes")
            let pages = FixedPages(["Line of \(name)"])
            let r = await Self.read(name, kind: .photo, pages: pages)
            #expect(pages.calls == 1 && r.method == "ocr" && r.partPages == 1 && r.needsReview, "\(name): \(r)")
        }
        #expect(!CaseLocalReader.isImage(Data("GIF is a word, not a picture".utf8)))
        #expect(!CaseLocalReader.isImage(Data("BM plain text that starts like a bitmap".utf8)))
    }

    @Test("A single photo's recognition is a draft (not case text until approved), as a scanned page is; a picture with no text is not")
    func photoReadingNeedsReview() async throws {
        let r = await Self.read("US-handwriting.png", kind: .photo, pages: FixedPages(["Paid 40 to Thornbury"]))
        #expect(r.needsReview && r.partPages == 1)
        let none = await Self.read("US-blank-page.png", kind: .photo, pages: SequencedPages([.notRead("ocr", .noTextFound)]))
        #expect(!none.needsReview && none.status == .notRead)
        // Through the phone's case store: a draft at page 1, never searched until a person approves it.
        let f = try await PilotFixture.make("d15-photo"); defer { f.cleanUp() }
        let c = try await f.openCase("Harbour Lane receipts", .investigator, country: "GB", assignment: "investigator.internal",
                                     jurisdiction: "GB-ENG", recipients: ["Audit committee"])
        let photo = try #require(try await f.store.admit(CaseStoreFixture.input(.photo, "Receipt photo",
                                                                                parts: [try SliceFixture.data(try P0Fixture.page(2), f.dir, "jpg")]),
                                                         to: c.id, as: f.owner).value)
        _ = await f.store.setEvidenceLanguage(photo.id, "en", as: f.owner)
        let pages = FixedPages(["Received from A. Rao", "Rs 5,000"])
        let entry = try #require(await f.store.readEvidence(photo.id, with: CaseLocalReader(pages: pages, speech: nil), as: f.owner).value)
        #expect(entry.status != .read && entry.reason == CaseReadReason.awaitingReview.rawValue && entry.awaitingReview == [1], "\(entry)")
        #expect(await f.store.findPassages("Rao", in: c.id, as: f.owner).value?.hits.isEmpty == true, "a draft is never case text")
        let drafts = try #require(await f.store.readingDrafts(of: photo.id, as: f.owner).value)
        #expect(drafts.count == 1 && drafts[0].pages == [1] && drafts[0].method == "ocr")
        // Not read again while the draft waits.
        _ = await f.store.readEvidence(photo.id, with: CaseLocalReader(pages: pages, speech: nil), as: f.owner)
        #expect(pages.calls == 1)
        #expect(await f.store.approveReading(drafts[0].id, digest: drafts[0].digest, operation: UUID(), as: f.owner).value != nil)
        #expect(await f.store.findPassages("Rao", in: c.id, as: f.owner).value?.hits.first?.locator == .page)
        #expect(await f.store.coverage(of: c.id, as: f.owner).value?.entries.first?.status == .read)
    }

    @Test("Text in Shift_JIS, Windows-1252 and UTF-16 is decoded; a guessed encoding is said and its non-ASCII rows left to check")
    func legacyEncodings() async {
        for name in ["JP-register-shiftjis.csv", "DE-buchung-cp1252.csv", "SA-note-utf16.txt"] {
            let r = await Self.read(name)
            #expect(r.status == .read && r.method == "plainText", "\(name): \(r.status) \(String(describing: r.reason))")
            Self.expectKeys(name, in: r)
        }
        let sjis = await Self.read("JP-register-shiftjis.csv")
        #expect(sjis.reason == .encodingGuessed && !sjis.unreadPages.isEmpty)
        #expect(sjis.unreadPages.allSatisfy { n in sjis.segments.first { Int($0.start) == n }?.text.unicodeScalars.contains { !$0.isASCII } == true })
        let utf8 = await Self.read("US-note.txt")
        #expect(utf8.reason == nil && utf8.unreadPages.isEmpty, "UTF-8 is certain")
        #expect(CaseLocalReader.plainText(Data([0x00, 0xFF, 0x00, 0x13, 0x88, 0x00, 0x01])).reason == .unsupportedType, "binary bytes are not text")
    }

    @Test("An e-mail is read as a message: headers and body decoded (base64, quoted-printable, encoded words, charset); attachments listed, not read")
    func mailMessages() async {
        for name in ["IN-mail.eml", "DE-mail.eml", "JP-mail.eml", "BR-mail.eml", "CN-mail.eml", "SA-mail.eml", "US-mail.eml", "DE-message.emlx"] {
            let r = await Self.read(name)
            #expect(r.method == "plainText" && r.status == .read, "\(name)")
            if name.hasSuffix(".eml") { Self.expectKeys(name, in: r) }
            #expect(!Self.text(r).contains("=?utf-8?") && !Self.text(r).contains("Content-Transfer-Encoding"), "\(name): not the raw source")
            #expect(r.segments.contains { $0.text.hasPrefix("From: ") }, "\(name)")
        }
        let jp = await Self.read("JP-mail.eml")
        #expect(jp.segments.contains { $0.text.hasPrefix("Subject: 請求書") }, "the encoded subject is decoded")
        for name in ["IN-mail-with-attachments.eml", "SA-mail-with-attachments.eml"] {
            let r = await Self.read(name)
            Self.expectKeys(name, in: r)
            #expect(r.reason == .attachmentsNotRead && r.unreadAttachments.contains { $0.hasSuffix("-scan.pdf") }, "\(name): \(r.unreadAttachments)")
            #expect(r.unreadPages.count == r.unreadAttachments.count && !Self.text(r).contains("JVBERi0"), "\(name)")
        }
        // Quoted-printable in Latin-1 and an HTML-only body.
        let qp = """
            From: a@example.org\r
            To: b@example.org\r
            Subject: =?iso-8859-1?q?R=FCckzahlung?=\r
            Content-Type: text/html; charset=iso-8859-1\r
            Content-Transfer-Encoding: quoted-printable\r
            \r
            <html><body><p>Herr M=FCller zahlte 4.750,00 &euro;</p><p>an Schr=F6der &amp; Co.</p></body></html>\r

            """
        let m = CaseMailText.read(Data(qp.utf8))
        #expect(m?.segments.map(\.text) == ["From: a@example.org", "To: b@example.org", "Subject: Rückzahlung", "Herr Müller zahlte 4.750,00 €", "an Schröder & Co."])
        #expect(CaseMailText.read(Data("Dear diary\nFrom: me".utf8)) == nil, "a note is not a message")
    }

    @Test("RTF is read as text, not as control words")
    func richText() async {
        for name in ["DE-textutil.rtf", "JP-textutil.rtf"] {
            let r = await Self.read(name)
            #expect(r.status == .read && !Self.text(r).contains("\\rtf"), "\(name)")
            Self.expectKeys(name, in: r)
        }
    }

    @Test("Excel and PowerPoint are read on the phone: cells and slide text; pictures listed, not read")
    func workbooksAndDecks() async {
        for name in ["BR-ledger-formulas.xlsx", "JP-slides.pptx", "SA-slides.pptx"] {
            let r = await Self.read(name)
            // Reader honesty (228486f4): the ledger's formulas have no saved results, and the reader says so.
            let expected: CaseReadReason? = name.hasSuffix(".xlsx") ? .formulaResultsNotSaved : nil
            #expect(r.status == .read && r.reason == expected && r.segments.allSatisfy { $0.locator == .row }, "\(name): \(r.status) \(String(describing: r.reason))")
            Self.expectKeys(name, in: r)
        }
        let sheet = await Self.read("DE-sheet-with-picture.xlsx")
        #expect(sheet.reason == .picturesNotRead && sheet.unexaminedPictures.map(\.target) == ["xl/media/image1.png"], "\(sheet.unexaminedPictures)")
        #expect(FormatCorpus.contains(Self.text(sheet), "DE-5582") && !FormatCorpus.contains(Self.text(sheet), "PIC-4040"), "the picture is not read or invented")
        let deck = await Self.read("JP-slides-with-picture.pptx")
        #expect(deck.reason == .picturesNotRead && deck.unexaminedPictures.map(\.target) == ["ppt/media/image1.png"], "\(deck.unexaminedPictures)")
        #expect(FormatCorpus.contains(Self.text(deck), "JP-6613") && deck.unreadPages == deck.unexaminedPictures.map(\.paragraph))
        #expect(CaseOfficeText.resolve("../media/image1.png", base: "xl/drawings") == "xl/media/image1.png")
        #expect(CaseOfficeText.relsPath(of: "ppt/slides/slide1.xml") == "ppt/slides/_rels/slide1.xml.rels")
    }

    @Test("The kinds read only on the Mac are said plainly; an unknown binary is 'cannot be read here'")
    func macOnlyKinds() async {
        for name in ["DE-legacy.xls", "US-legacy.xls", "US-legacy.ppt", "DE-textutil.doc", "BR-textutil.odt", "BR-planilha.ods", "CN-book.epub",
                     "US-outlook.msg", "MIX-nested.zip", "JP-archive.7z", "IN-ledger.sqlite", "US-encrypted-member.zip", "US-password.docx"] {
            let r = await Self.read(name)
            #expect(r.status == .notRead && r.reason == .readOnMac, "\(name): \(r.status) \(String(describing: r.reason))")
        }
        let unknown = await Self.read("MIX-unknown.xyz")
        #expect(unknown.status == .notRead && unknown.reason == .unsupportedType)
    }
}
#endif
