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
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(Vision)
import Vision
#endif
#if os(iOS)
import Speech
#endif

nonisolated enum CaseLocatorKind: String, Sendable, Codable, Equatable { case page, time, row }

nonisolated enum CaseReadStatus: String, Sendable, Codable, Equatable { case read, partlyRead, notRead }

/// Why a part was partly or not read (stable codes; the screens choose the words).
nonisolated enum CaseReadReason: String, Sendable, Codable, Equatable {
    case readerUnavailable, languageUnavailable, languageNotChosen, noTextFound, notPermitted, unsupportedType, failed, notYetRead, lowConfidence
}

/// One passage as read: where it is (page, time or row) and its text.
nonisolated struct CaseReadSegment: Sendable, Equatable {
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

    static func notRead(_ method: String, _ reason: CaseReadReason) -> CaseReadResult {
        CaseReadResult(method: method, status: .notRead, reason: reason, segments: [])
    }
}

nonisolated protocol CaseTextReader: Sendable {
    /// Read one received part (a decrypted private copy). `language` is the source's evidence language ("und": not chosen).
    func read(_ file: URL, kind: EvidenceKind, language: String) async -> CaseReadResult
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
            return .notRead("speech", .readerUnavailable)
        default: break
        }
        if Self.isImage(data) {
            guard let pages else { return .notRead("ocr", .readerUnavailable) }
            return await pages.recognize(file, language: language)
        }
        if !data.contains(0), let text = String(data: data, encoding: .utf8) { return Self.rows(text) }
        return .notRead("plainText", .unsupportedType)
    }

    static func isImage(_ d: Data) -> Bool {
        let jpeg = d.starts(with: [0xFF, 0xD8, 0xFF])
        let png = d.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let heic = d.count > 12 && d.subdata(in: 4..<8) == Data("ftyp".utf8) && d.subdata(in: 8..<12) != Data("M4A ".utf8)
        return jpeg || png || heic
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

    /// A PDF's own text, page by page. Pages without text are named (partly read) — they may need a scan reading.
    static func pdfText(_ data: Data) -> CaseReadResult {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(data: data) else { return .notRead("pdfText", .failed) }
        var out: [CaseReadSegment] = []
        var empty = 0
        for i in 0..<doc.pageCount {
            let text = (doc.page(at: i)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { empty += 1; continue }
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
        var weak = 0
        for obs in request.results ?? [] {
            guard let best = obs.topCandidates(1).first else { continue }
            if best.confidence < 0.5 { weak += 1 }
            out.append(CaseReadSegment(locator: .page, start: 1, end: 1, text: best.string))
        }
        if out.isEmpty { return .notRead("ocr", .noTextFound) }
        let partly = weak * 4 > out.count
        return CaseReadResult(method: "ocr", status: partly ? .partlyRead : .read, reason: partly ? .lowConfidence : nil, segments: out)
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
