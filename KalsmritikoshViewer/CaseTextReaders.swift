//
//  CaseTextReaders.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S3 — reading text out of received material ON THIS DEVICE, with nothing sent
//  anywhere: plain text by row, a PDF's own text by page, a scanned page or photo by on-device text recognition (Vision),
//  a consented interview by on-device speech recognition (Speech, only where the device can do it without a network).
//  Every result says what was read: read, partly read or not read — with the reason (no reader, the evidence language
//  is not available, no text found, not permitted, an unsupported type). A part that could not be read is shown with a
//  manual route (type what it says), so the job can be finished without any reader and without AI.
//
//  Readers are injected (a test uses a scripted reader; on CI text recognition can stall a runner).
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif
#if canImport(PDFKit)
import PDFKit
#endif
import CoreGraphics
import ImageIO
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#if canImport(Vision)
import Vision
#endif
#if os(iOS)
import Speech
#endif

/// Where a passage is: a page (or a picture's frame), a time range, or a row (a line of plain text; a paragraph of a Word
/// file, numbered from 1 — the phone's case store holds these three kinds).
nonisolated enum CaseLocatorKind: String, Sendable, Codable, Equatable { case page, time, row }

nonisolated enum CaseReadStatus: String, Sendable, Codable, Equatable { case read, partlyRead, notRead }

/// Why a part was partly or not read (stable codes; the screens choose the words).
nonisolated enum CaseReadReason: String, Sendable, Codable, Equatable {
    case readerUnavailable, languageUnavailable, languageNotChosen, noTextFound, notPermitted, unsupportedType, failed, notYetRead, lowConfidence
    /// W1: a locked (password-protected) PDF — nothing is rendered or read until an unlocked copy is received.
    case locked
    /// W1: a reading of this part waits for a person to check it against the page and approve it.
    case awaitingReview
    /// W1: a video is read on the Mac (its sound and the text in its frames); this device does not read it.
    case needsMac
    /// OCR pack 2026-12-20 (input 09): a Word file's text was read, but the pictures inside it were listed, not read.
    case picturesNotRead
    /// Format coverage D15: a kind of file this device does not read (an older Office file, an OpenDocument file, an
    /// e-book, an Outlook message, an archive, a database) — it is read on the Mac.
    case readOnMac
    /// Format coverage D15: a text file without a stated character set, decoded by a guess (Shift_JIS, Windows-1252,
    /// UTF-16 without a mark …): its words are read, and the lines with letters outside plain ASCII are to be checked.
    case encodingGuessed
    /// Format coverage D15: an e-mail's own text was read; some of its attached files were not read on this device (each
    /// is read at its own place when this device can — release list A1, 2026-12-21; the Mac reads every one).
    case attachmentsNotRead
    /// 2026-12-22 (format corpus): a workbook's formula cells hold no saved result (a workbook not saved by Excel): their
    /// values are not in the file and were not read; the rest of the sheet is.
    case formulaResultsNotSaved
}

/// A picture inside a document that the reader listed where it sits but did not read (its content is unexamined).
nonisolated struct CaseUnexaminedPicture: Sendable, Equatable, Codable {
    /// The paragraph that holds it (1-based, every paragraph of the document counted).
    let paragraph: Int
    /// The picture's place inside the package ("word/media/image1.png"), when the document names it.
    let target: String?
}

/// One passage as read: where it is (page, time or row) and its text.
nonisolated struct CaseReadSegment: Sendable, Equatable, Codable {
    let locator: CaseLocatorKind
    let start: Double
    let end: Double
    let text: String
}

nonisolated struct CaseReadResult: Sendable, Equatable {
    /// plainText, pdfText, ocr, speech (manual is recorded by the store).
    let method: String
    let status: CaseReadStatus
    let reason: CaseReadReason?
    let segments: [CaseReadSegment]
    /// W1: the pages of the part this result speaks for (nil: the whole part). A page read again speaks only for itself.
    var pages: [Int]? = nil
    /// W1: pages of the part this result did not read (no text, suspect text left to recognition, a page not rendered).
    var unreadPages: [Int] = []
    /// W1: the part's page count, when the reader knows it (a PDF's pages; 1 for a picture).
    var partPages: Int? = nil
    /// W1: the ordinals of segments the reader was unsure of (low recognition confidence).
    var uncertain: [Int] = []
    /// W1: a machine transcription that becomes case text only when a person approves it (a rendered PDF page read here).
    var needsReview: Bool = false
    /// Pictures inside the part that were listed where they sit but not read (a Word file's embedded pictures).
    var unexaminedPictures: [CaseUnexaminedPicture] = []
    /// Format coverage D15: the names of an e-mail's attached files, each at its place (`unreadPages`, in order) until its
    /// own reading speaks for that place.
    var unreadAttachments: [String] = []

    static func notRead(_ method: String, _ reason: CaseReadReason) -> CaseReadResult {
        CaseReadResult(method: method, status: .notRead, reason: reason, segments: [])
    }
}

nonisolated protocol CaseTextReader: Sendable {
    /// Read one received part (a decrypted private copy). `language` is the source's evidence language ("und": not chosen).
    func read(_ file: URL, kind: EvidenceKind, language: String) async -> CaseReadResult
    /// W1: every reading of one part — its own text and, where the reader can, a reading of each page that has none —
    /// optionally only `pages` (a retry of the pages still incomplete). The default is the one `read`.
    func readings(_ file: URL, kind: EvidenceKind, language: String, pages: [Int]?) async -> [CaseReadResult]
}

nonisolated extension CaseTextReader {
    func readings(_ file: URL, kind: EvidenceKind, language: String, pages: [Int]?) async -> [CaseReadResult] {
        [await read(file, kind: kind, language: language)]
    }
}

nonisolated protocol CasePageRecognizer: Sendable {
    func recognize(_ image: URL, language: String) async -> CaseReadResult
}

nonisolated protocol CaseSpeechTranscriber: Sendable {
    func transcribe(_ audio: URL, language: String) async -> CaseReadResult
}

/// The device's own readers. Without a page recognizer or a transcriber the part is "not read: no reader on this device".
nonisolated struct CaseLocalReader: CaseTextReader {
    var pages: (any CasePageRecognizer)?
    var speech: (any CaseSpeechTranscriber)?
    /// How many messages deep this reader is (an attachment of an attachment); a deeper one is listed, not read.
    var depth = 0
    static let maxAttachmentDepth = 4

    /// The readers this device has (Vision text recognition; on iPhone and iPad, on-device speech recognition).
    static func device() -> CaseLocalReader {
        #if os(iOS)
        return CaseLocalReader(pages: VisionPageRecognizer(), speech: OnDeviceSpeechTranscriber())
        #elseif canImport(Vision)
        return CaseLocalReader(pages: VisionPageRecognizer(), speech: nil)
        #else
        return CaseLocalReader(pages: nil, speech: nil)
        #endif
    }

    func read(_ file: URL, kind: EvidenceKind, language: String) async -> CaseReadResult {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return .notRead("plainText", .failed) }
        if data.starts(with: Data("%PDF".utf8)) { return Self.pdfText(data) }
        switch kind {
        case .audio:
            guard let speech else { return .notRead("speech", .readerUnavailable) }
            return await speech.transcribe(file, language: language)
        case .video:
            // Said plainly: a video is read on the Mac (W1); this device keeps it and offers typing what it says.
            return .notRead("speech", .needsMac)
        default: break
        }
        if Self.isImage(data) {
            guard let pages else { return .notRead("ocr", .readerUnavailable) }
            // OCR pack 2026-12-20 (input 08) — a picture of several frames (a two-page TIFF) is read frame by frame.
            if Self.frameCount(data) > 1 { return Self.merged(await frameReadings(data, language: language, only: nil)) }
            var r = await pages.recognize(file, language: language)
            r.partPages = 1
            // Format coverage D15 — a photo or picture read by recognition is a draft for a person to approve, exactly as a
            // scanned PDF page read here: never case text until checked against the picture.
            r.needsReview = !r.segments.isEmpty
            return r
        }
        // OCR pack 2026-12-20 (input 09) — a Word file: its paragraphs, each at its paragraph; its pictures listed, not read.
        if let word = CaseWordText.read(data) { return word }
        // Format coverage D15 — an Excel workbook and a PowerPoint deck: their cells and slide text; their pictures listed.
        if let office = CaseOfficeText.read(data) { return office }
        // The kinds read only on the Mac are said plainly (as a video is), never as an unknown type.
        if Self.readOnMac(data) { return .notRead("plainText", .readOnMac) }
        if data.starts(with: Data("{\\rtf".utf8)) { return Self.richText(data) }
        // An e-mail message: its headers and text, decoded; its attachments listed.
        if let mail = CaseMailText.read(data) { return mail }
        if let mailbox = CaseMailText.readMailbox(data) { return mailbox }
        return Self.plainText(data)
    }

    /// Format coverage D15 — plain text in any encoding the shared decoder knows (UTF-8, UTF-16, Shift_JIS, GB 18030,
    /// EUC-KR, Windows-1252, Latin-1). A guessed encoding is said (`encodingGuessed`) and the rows holding letters outside
    /// ASCII — the ones a wrong guess would change — are left to be checked (the part is partly read; its text is still
    /// case text). Bytes that decode only lossily (a binary file) are not text: "cannot be read here".
    static func plainText(_ data: Data) -> CaseReadResult {
        let decoded = TextEncodingDecoder.decode(data)
        guard !decoded.isLossy else { return .notRead("plainText", .unsupportedType) }
        let r = rows(decoded.text)
        guard decoded.isGuessed, r.status == .read else { return r }
        var guessed = CaseReadResult(method: r.method, status: .read, reason: .encodingGuessed, segments: r.segments)
        guessed.unreadPages = r.segments.filter { $0.text.unicodeScalars.contains { !$0.isASCII } }.map { Int($0.start) }
        return guessed
    }

    /// Format coverage D15 — an RTF document's text (Apple's RTF reader; RTF needs no main thread and loads nothing), one
    /// row per non-empty line.
    static func richText(_ data: Data) -> CaseReadResult {
        do {
            let text = try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                              documentAttributes: nil).string
            let r = rows(text)
            return CaseReadResult(method: "plainText", status: r.status, reason: r.reason, segments: r.segments)
        } catch {
            return .notRead("plainText", .failed)
        }
    }

    /// Format coverage D15 — the kinds this device keeps but does not read; the Mac reads them: an older Office file or an
    /// Outlook message (OLE2 compound file), any other ZIP package (OpenDocument, EPUB, a ZIP archive — a Word file,
    /// workbook or deck was tried before), 7z, RAR, gzip, an SQLite database and an Outlook data file.
    static func readOnMac(_ d: Data) -> Bool {
        let signatures: [[UInt8]] = [
            [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1],   // OLE2: .doc .xls .ppt .msg (and an encrypted Office file)
            [0x50, 0x4B, 0x03, 0x04], [0x50, 0x4B, 0x05, 0x06],    // ZIP (and an empty ZIP)
            [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C],                  // 7z
            [0x52, 0x61, 0x72, 0x21, 0x1A, 0x07],                  // RAR
            [0x1F, 0x8B],                                          // gzip
            Array("SQLite format 3".utf8) + [0],
            Array("!BDN".utf8)                                     // Outlook .pst / .ost
        ]
        return signatures.contains { d.starts(with: $0) }
    }

    /// W1: a PDF gives its own text for the pages that have it; every page with no text or suspect text is rendered here
    /// and read by on-device text recognition — a draft for a person to approve, at its original page number, with the
    /// lines the recognizer was unsure of. A locked PDF is said to be locked before anything is rendered.
    func readings(_ file: URL, kind: EvidenceKind, language: String, pages only: [Int]?) async -> [CaseReadResult] {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return [.notRead("plainText", .failed)] }
        guard data.starts(with: Data("%PDF".utf8)) else {
            if kind != .audio, kind != .video, Self.isImage(data), Self.frameCount(data) > 1 {
                return await frameReadings(data, language: language, only: only)
            }
            let base = await read(file, kind: kind, language: language)
            // An e-mail with attached files: each is read at its own place (release list A1, 2026-12-21).
            if !base.unreadAttachments.isEmpty {
                return await mailReadings(base, files: CaseMailText.attachments(data), language: language, only: only)
            }
            return [base]
        }
        return await pdfReadings(data, language: language, only: only)
    }

    /// Release list A1 (owner 2026-12-21: "e-mail all formats and attachments, Mac and phone") — the message's own reading,
    /// then one reading per attached file at the place the message gave it (after its last row): the file read as the
    /// kind it is by this same reader (a PDF with its scanned pages, a picture, a Word / Excel / PowerPoint file, text, a
    /// message with its own attachments), its name first, then its text, every passage at that place. A picture read by
    /// recognition makes that attachment a draft for a person, as a picture on its own is. One this device does not read
    /// keeps its place unread with its reason. `only` (a retry) reads only the attachments at those places.
    func mailReadings(_ base: CaseReadResult, files: [CaseMailText.Attachment], language: String, only: [Int]?) async -> [CaseReadResult] {
        var out: [CaseReadResult] = only == nil ? [base] : []
        for (i, file) in files.enumerated() where i < base.unreadPages.count {
            let slot = base.unreadPages[i]
            if let only, !only.contains(slot) { continue }
            out.append(await attachmentReading(file, slot: slot, language: language))
        }
        return out
    }

    func attachmentReading(_ file: CaseMailText.Attachment, slot: Int, language: String) async -> CaseReadResult {
        let place = Double(slot)
        let name = CaseReadSegment(locator: .row, start: place, end: place, text: file.name)
        func unread(_ reason: CaseReadReason) -> CaseReadResult {
            var r = CaseReadResult(method: "plainText", status: .notRead, reason: reason, segments: [])
            r.pages = [slot]
            r.unreadPages = [slot]
            return r
        }
        guard depth < Self.maxAttachmentDepth else { return unread(.attachmentsNotRead) }
        let ext = (file.name as NSString).pathExtension.lowercased()
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("case-attachment-\(UUID().uuidString)" + (ext.isEmpty ? "" : ".\(ext)"))
        defer { try? FileManager.default.removeItem(at: temp) }
        guard (try? file.data.write(to: temp)) != nil else { return unread(.failed) }
        var nested = self
        nested.depth += 1
        let results = await nested.readings(temp, kind: Self.kind(forExtension: ext), language: language, pages: nil)
        var segments = [name]
        var uncertain: [Int] = []
        var needsReview = false, complete = true
        var reason: CaseReadReason?
        for r in results {
            for (j, seg) in r.segments.enumerated() {
                if r.uncertain.contains(j) { uncertain.append(segments.count) }
                segments.append(CaseReadSegment(locator: .row, start: place, end: place, text: seg.text))
            }
            needsReview = needsReview || r.needsReview
            if r.status != .read || !r.unreadPages.isEmpty {
                complete = false
                reason = reason ?? r.reason ?? .failed
            }
        }
        guard segments.count > 1 else { return unread(reason ?? .noTextFound) }
        var r = CaseReadResult(method: results.first { $0.needsReview }?.method ?? results.first?.method ?? "plainText",
                               status: complete ? .read : .partlyRead, reason: complete ? nil : reason, segments: segments)
        r.pages = [slot]
        r.unreadPages = complete ? [] : [slot]
        r.uncertain = uncertain
        r.needsReview = needsReview
        return r
    }

    /// The kind an attached file is read as, from its name's extension (sound and film are transcribed or said; anything
    /// else is read as a file — its bytes decide how).
    static func kind(forExtension ext: String) -> EvidenceKind {
        switch ext {
        case "m4a", "mp3", "wav", "aac", "aif", "aiff", "caf", "flac", "3gp", "amr", "ogg", "opus": return .audio
        case "mov", "mp4", "m4v", "avi", "mkv", "webm": return .video
        default: return .file
        }
    }

    /// OCR pack 2026-12-20 (input 08) — every frame of a multi-frame picture (a two-page TIFF fax or scan), each read on
    /// this device as its own page: one result per frame, at its frame number, as the Mac's image reader does. Given the
    /// file alone, the recognizer reads only the first frame. `only` limits a retry to the frames still incomplete.
    func frameReadings(_ data: Data, language: String, only: [Int]?) async -> [CaseReadResult] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return [.notRead("ocr", .failed)] }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return [.notRead("ocr", .noTextFound)] }
        let wanted = (only.map { $0.filter { (1...count).contains($0) } } ?? Array(1...count)).sorted()
        guard let recognizer = pages else {
            var r = CaseReadResult.notRead("ocr", .readerUnavailable)
            r.partPages = count
            r.unreadPages = wanted
            return [r]
        }
        var out: [CaseReadResult] = []
        for n in wanted {
            let image = FileManager.default.temporaryDirectory.appendingPathComponent("case-frame-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: image) }
            var r: CaseReadResult
            if Self.writeFrame(source, index: n - 1, to: image) {
                let read = await recognizer.recognize(image, language: language)
                r = CaseReadResult(method: "ocr", status: read.status, reason: read.reason,
                                   segments: read.segments.map { CaseReadSegment(locator: .page, start: Double(n), end: Double(n), text: $0.text) })
                r.uncertain = read.uncertain
                // D15 — each frame read by recognition is a draft for a person, as a scanned PDF page is.
                r.needsReview = !r.segments.isEmpty
            } else {
                r = .notRead("ocr", .failed)
            }
            r.pages = [n]
            r.partPages = count
            if r.segments.isEmpty { r.unreadPages = [n] }
            out.append(r)
        }
        return out
    }

    /// The number of frames (pages) of a picture; 1 when it cannot be told.
    static func frameCount(_ data: Data) -> Int {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return 1 }
        return max(1, CGImageSourceGetCount(source))
    }

    /// One frame of a picture as a PNG file, for recognition. False when the frame cannot be decoded or written.
    static func writeFrame(_ source: CGImageSource, index: Int, to url: URL) -> Bool {
        guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, frame, nil)
        return CGImageDestinationFinalize(dest)
    }

    /// The frame readings as one result (the single-result `read`): every frame's passages at their frame, read only when
    /// every frame was read, the unread frames named.
    static func merged(_ results: [CaseReadResult]) -> CaseReadResult {
        let segments = results.flatMap(\.segments)
        let unread = results.flatMap(\.unreadPages).sorted()
        let allRead = !results.isEmpty && results.allSatisfy { $0.status == .read } && unread.isEmpty
        let status: CaseReadStatus = segments.isEmpty ? .notRead : (allRead ? .read : .partlyRead)
        let reason = allRead ? nil : (results.first { $0.status != .read }?.reason ?? .noTextFound)
        var r = CaseReadResult(method: "ocr", status: status, reason: reason, segments: segments)
        r.needsReview = results.contains { $0.needsReview } && !segments.isEmpty
        r.unreadPages = unread
        r.partPages = results.compactMap(\.partPages).max()
        var offset = 0
        for result in results {
            r.uncertain += result.uncertain.map { $0 + offset }
            offset += result.segments.count
        }
        return r
    }

    func pdfReadings(_ data: Data, language: String, only: [Int]?) async -> [CaseReadResult] {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(data: data) else { return [.notRead("pdfText", .failed)] }
        let count = doc.pageCount
        if doc.isLocked {
            var r = CaseReadResult.notRead("pdfText", .locked)
            r.partPages = count
            r.unreadPages = count > 0 ? Array(1...count) : []
            return [r]
        }
        guard count > 0 else { return [.notRead("pdfText", .noTextFound)] }
        let wanted = (only.map { $0.filter { (1...count).contains($0) } } ?? Array(1...count)).sorted()
        guard !wanted.isEmpty else { return [] }
        var native: [CaseReadSegment] = []
        var missing: [Int] = []
        // D3 — a page whose text layer is broken is read in its script's language when no evidence language was chosen.
        var scriptLanguage: [Int: String] = [:]
        for n in wanted {
            let text = (doc.page(at: n - 1)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            // A page with no text, too little text to be the whole page (a heading over a scan) or garbled text is read
            // from its picture instead — the whole page, so nothing on it is taken from two places.
            if Self.suspect(text) { missing.append(n); continue }
            if let broken = Self.brokenTextLayerLanguage(text) {
                scriptLanguage[n] = broken
                missing.append(n)
                continue
            }
            for para in text.components(separatedBy: "\n") where !para.trimmingCharacters(in: .whitespaces).isEmpty {
                native.append(CaseReadSegment(locator: .page, start: Double(n), end: Double(n), text: para))
            }
        }
        var own = CaseReadResult(method: "pdfText", status: native.isEmpty ? .notRead : .read,
                                 reason: missing.isEmpty ? nil : .noTextFound, segments: native)
        own.pages = only == nil ? nil : wanted
        own.unreadPages = missing
        own.partPages = count
        var out = [own]
        guard let recognizer = pages else { return out }
        for n in missing {
            guard let page = doc.page(at: n - 1) else { continue }
            let image = FileManager.default.temporaryDirectory.appendingPathComponent("case-page-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: image) }
            var r: CaseReadResult
            if Self.render(page, to: image) {
                let pageLanguage = language == "und" ? (scriptLanguage[n] ?? language) : language
                let read = await recognizer.recognize(image, language: pageLanguage)
                r = CaseReadResult(method: "ocr", status: read.status, reason: read.reason,
                                   segments: read.segments.map { CaseReadSegment(locator: .page, start: Double(n), end: Double(n), text: $0.text) })
                r.uncertain = read.uncertain
                r.needsReview = !r.segments.isEmpty
            } else {
                r = .notRead("ocr", .failed)
            }
            r.pages = [n]
            r.partPages = count
            if r.segments.isEmpty { r.unreadPages = [n] }
            out.append(r)
        }
        return out
        #else
        return [.notRead("pdfText", .readerUnavailable)]
        #endif
    }

    /// Text that cannot stand for a whole page: none, under 16 letters or digits, or more than a tenth unreadable characters.
    static func suspect(_ text: String) -> Bool {
        let scalars = text.unicodeScalars
        guard !scalars.isEmpty else { return true }
        let meaningful = scalars.filter { CharacterSet.alphanumerics.contains($0) }.count
        let broken = scalars.filter { $0 == "\u{FFFD}" || (CharacterSet.controlCharacters.contains($0) && $0 != "\n" && $0 != "\t" && $0 != "\r") }.count
        return meaningful < 16 || broken * 10 > scalars.count
    }

    /// Format coverage D3 (2026-12-21) — a PDF text layer extracted broken: Arabic written from shaped glyphs (presentation
    /// forms beside dotless letters whose dots came back as ASCII fragments, "ٮ(", "ڡ."), or Hindi, Bengali, Tamil … with
    /// many consonants and none of the vowel signs and viramas a broken shaping table drops. The same test as the Mac's
    /// `PDFPageInspector` (without its cross-check reading). Returns the script's language ("ar", "hi", "bn" …) to read
    /// the page in; nil when the layer is not seen as broken.
    static func brokenTextLayerLanguage(_ text: String) -> String? {
        let scalars = Array(text.unicodeScalars)
        var forms = 0, dotless = 0, fragments = 0
        var indic: [UInt32: Int] = [:]
        for i in scalars.indices {
            let v = scalars[i].value
            if v >= 0x900 && v <= 0xD7F { indic[v & ~0x7F, default: 0] += 1 }
            if (v >= 0xFB50 && v <= 0xFDFF) || (v >= 0xFE70 && v <= 0xFEFC) { forms += 1 }
            guard v == 0x66E || v == 0x66F || v == 0x6A1 else { continue }
            dotless += 1
            guard i + 1 < scalars.count else { continue }
            let next = scalars[i + 1].value
            let asciiLetter = (next >= 0x41 && next <= 0x5A) || (next >= 0x61 && next <= 0x7A)
            if next > 0x20 && next < 0x7F && !asciiLetter { fragments += 1 }
        }
        if forms >= 2 && (fragments >= 1 || dotless >= 2) { return "ar" }
        var block: UInt32 = 0, most = 0
        for (b, n) in indic where n > most { block = b; most = n }
        guard most >= 3 else { return nil }
        var consonants = 0
        for s in scalars where s.value >= block && s.value < block + 0x80 {
            let offset = s.value - block
            if [0x3F, 0x40, 0x41, 0x42, 0x4D].contains(offset) { return nil }
            if offset >= 0x15 && offset <= 0x39 { consonants += 1 }
        }
        guard consonants >= 12 else { return nil }
        let languages: [UInt32: String] = [0x900: "hi", 0x980: "bn", 0xA00: "pa", 0xA80: "gu", 0xB00: "or", 0xB80: "ta",
                                           0xC00: "te", 0xC80: "kn", 0xD00: "ml"]
        return languages[block]
    }

    #if canImport(PDFKit)
    /// One PDF page as a PNG picture (about 2,000 pixels on the long side, white behind, the page's own rotation), for
    /// recognition on this device. False when it cannot be drawn.
    static func render(_ page: PDFPage, to url: URL, longSide: CGFloat = 2000) -> Bool {
        let box = page.bounds(for: .mediaBox)
        guard box.width > 0, box.height > 0 else { return false }
        let turned = page.rotation % 180 != 0
        let size = turned ? CGSize(width: box.height, height: box.width) : box.size
        let scale = min(max(longSide / max(size.width, size.height), 1), 8)
        let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        guard width > 0, height > 0,
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.scaleBy(x: scale, y: scale)
        page.transform(ctx, for: .mediaBox)
        page.draw(with: .mediaBox, to: ctx)
        guard let image = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
    #endif

    static func isImage(_ d: Data) -> Bool {
        let jpeg = d.starts(with: [0xFF, 0xD8, 0xFF])
        let png = d.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let heic = d.count > 12 && d.subdata(in: 4..<8) == Data("ftyp".utf8) && d.subdata(in: 8..<12) != Data("M4A ".utf8)
        // OCR pack 2026-12-20 (input 08) — TIFF, little-endian "II*\0" or big-endian "MM\0*" (both hold a zero byte, so
        // never plain text).
        let tiff = d.starts(with: [0x49, 0x49, 0x2A, 0x00]) || d.starts(with: [0x4D, 0x4D, 0x00, 0x2A])
        // Format coverage D15 — WebP ("RIFF" … "WEBP"), GIF ("GIF87a"/"GIF89a") and BMP ("BM" with a known header size);
        // ImageIO decodes all three on iPhone, iPad and Mac.
        let webp = d.count > 12 && d.starts(with: Array("RIFF".utf8)) && d.subdata(in: (d.startIndex + 8)..<(d.startIndex + 12)) == Data("WEBP".utf8)
        let gif = d.starts(with: Array("GIF87a".utf8)) || d.starts(with: Array("GIF89a".utf8))
        let bmp = d.count > 18 && d.starts(with: [0x42, 0x4D]) && [12, 40, 52, 56, 64, 108, 124].contains(Int(d[d.startIndex + 14]) | Int(d[d.startIndex + 15]) << 8)
        return jpeg || png || heic || tiff || webp || gif || bmp
    }

    /// Plain text: one passage per non-empty row, located by row number.
    static func rows(_ text: String) -> CaseReadResult {
        var out: [CaseReadSegment] = []
        let lines = text.components(separatedBy: .newlines)
        for (i, line) in lines.enumerated() {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            out.append(CaseReadSegment(locator: .row, start: Double(i + 1), end: Double(i + 1), text: t))
        }
        if out.isEmpty { return .notRead("plainText", .noTextFound) }
        return CaseReadResult(method: "plainText", status: .read, reason: nil, segments: out)
    }

    /// A PDF's own text, page by page. Pages without text are named (partly read) — they may need a scan reading. A page
    /// whose text layer is broken (D3) is not taken as read either: it needs its picture read.
    static func pdfText(_ data: Data) -> CaseReadResult {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(data: data) else { return .notRead("pdfText", .failed) }
        var out: [CaseReadSegment] = []
        var empty = 0
        for i in 0..<doc.pageCount {
            let text = (doc.page(at: i)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || brokenTextLayerLanguage(text) != nil { empty += 1; continue }
            for para in text.components(separatedBy: "\n") where !para.trimmingCharacters(in: .whitespaces).isEmpty {
                out.append(CaseReadSegment(locator: .page, start: Double(i + 1), end: Double(i + 1), text: para))
            }
        }
        if out.isEmpty { return .notRead("pdfText", .noTextFound) }
        let status: CaseReadStatus = empty > 0 ? .partlyRead : .read
        return CaseReadResult(method: "pdfText", status: status, reason: empty > 0 ? .noTextFound : nil, segments: out)
        #else
        return .notRead("pdfText", .readerUnavailable)
        #endif
    }
}

#if canImport(Vision)
/// On-device text recognition of one page image (Vision, accurate level). The evidence language is used when the device
/// can read it; a language it cannot read is "not read: language not available" — never read as another language.
nonisolated struct VisionPageRecognizer: CasePageRecognizer {
    func recognize(_ image: URL, language: String) async -> CaseReadResult {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if language == "und" {
            request.automaticallyDetectsLanguage = true
        } else {
            let supported = (try? request.supportedRecognitionLanguages()) ?? []
            let base = language.split(separator: "-").first.map(String.init) ?? language
            guard let match = supported.first(where: { $0 == language }) ?? supported.first(where: { $0.hasPrefix(base) }) else {
                return .notRead("ocr", .languageUnavailable)
            }
            request.recognitionLanguages = [match]
        }
        do { try VNImageRequestHandler(url: image).perform([request]) } catch { return .notRead("ocr", .failed) }
        var out: [CaseReadSegment] = []
        var weak: [Int] = []
        for obs in request.results ?? [] {
            guard let best = obs.topCandidates(1).first else { continue }
            if best.confidence < 0.5 { weak.append(out.count) }
            out.append(CaseReadSegment(locator: .page, start: 1, end: 1, text: best.string))
        }
        if out.isEmpty { return .notRead("ocr", .noTextFound) }
        let partly = weak.count * 4 > out.count
        var r = CaseReadResult(method: "ocr", status: partly ? .partlyRead : .read, reason: partly ? .lowConfidence : nil, segments: out)
        r.uncertain = weak
        return r
    }
}
#endif

#if os(iOS)
/// On-device speech recognition of a consented recording (never the network: `requiresOnDeviceRecognition`). Needs the
/// person's permission and an evidence language the device can recognise offline; otherwise the recording is "not read"
/// with the reason, and the interview can be typed with its times.
nonisolated struct OnDeviceSpeechTranscriber: CaseSpeechTranscriber {
    func transcribe(_ audio: URL, language: String) async -> CaseReadResult {
        guard language != "und" else { return .notRead("speech", .languageNotChosen) }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else { return .notRead("speech", .notPermitted) }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)), recognizer.supportsOnDeviceRecognition else {
            return .notRead("speech", .languageUnavailable)
        }
        let request = SFSpeechURLRecognitionRequest(url: audio)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        let once = SpeechOnce()
        let segments: [CaseReadSegment]? = await withCheckedContinuation { continuation in
            once.set(continuation)
            recognizer.recognitionTask(with: request) { result, error in
                if error != nil { once.finish(nil); return }
                guard let result, result.isFinal else { return }
                once.finish(Self.passages(result.bestTranscription.segments.map {
                    (start: $0.timestamp, end: $0.timestamp + $0.duration, text: $0.substring)
                }))
            }
        }
        guard let segments else { return .notRead("speech", .failed) }
        if segments.isEmpty { return .notRead("speech", .noTextFound) }
        return CaseReadResult(method: "speech", status: .read, reason: nil, segments: segments)
    }

    /// Words joined into passages of about a sentence, each with its start and end time.
    static func passages(_ words: [(start: Double, end: Double, text: String)]) -> [CaseReadSegment] {
        var out: [CaseReadSegment] = []
        var current: [String] = []
        var start = 0.0, end = 0.0
        for w in words {
            if current.isEmpty { start = w.start }
            current.append(w.text); end = w.end
            let stop = w.text.hasSuffix(".") || w.text.hasSuffix("?") || w.text.hasSuffix("!") || current.count >= 14
            if stop { out.append(CaseReadSegment(locator: .time, start: start, end: end, text: current.joined(separator: " "))); current = [] }
        }
        if !current.isEmpty { out.append(CaseReadSegment(locator: .time, start: start, end: end, text: current.joined(separator: " "))) }
        return out
    }
}

/// Resumes the transcription's continuation exactly once.
private nonisolated final class SpeechOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<[CaseReadSegment]?, Never>?
    func set(_ c: CheckedContinuation<[CaseReadSegment]?, Never>) { lock.withLock { continuation = c } }
    func finish(_ value: [CaseReadSegment]?) {
        let c: CheckedContinuation<[CaseReadSegment]?, Never>? = lock.withLock { let c = continuation; continuation = nil; return c }
        c?.resume(returning: value)
    }
}
#endif
