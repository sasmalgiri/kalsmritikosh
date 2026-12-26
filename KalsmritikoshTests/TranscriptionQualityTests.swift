//
//  TranscriptionQualityTests.swift
//  KalsmritikoshTests
//
//  Love programme L9 (owner 2026-12-06: "recordings are transcribed well on the Mac, without Google") — a measured run:
//  interview-like scripts (names, dates, amounts, references) are spoken by the Mac's own voices into audio files, then
//  transcribed on this Mac by the app's transcriber (the same pieced path a long recording takes), and the word error rate
//  against the script is printed as L9 lines (recorded in docs/evidence/TRANSCRIPTION_L9.md). Synthetic speech is clean;
//  real recordings (phones, rooms, overlapping speakers) score worse — this measures the floor, not a promise. Switched on
//  only when `TranscriptionQuality.requested` is true for a run; never on hosted CI.
//

import AVFoundation
import Foundation
import Speech
import Testing
@testable import Kalsmritikosh

enum TranscriptionQuality {
    /// Set to true for a measured run; committed false.
    static let requested = false
}

@Suite("L9 on-device transcription quality", .serialized)
struct TranscriptionQualityTests {

    static let script = """
    This is the interview of Asha Rao on the fourth of March twenty twenty six. Asha Rao is the accounts payable manager at \
    Harbour Supplies. She says the invoice from Northside Roofing for one thousand dollars was paid on the fourth of March and \
    again on the ninth of March. The second payment used the same invoice number, seven seven. Daniel Okafor approved both \
    payments. The finance team noticed the second payment on the twelfth of March and asked the bank to recall it. \
    Asha Rao says she did not know the invoice had already been paid.
    """

    /// The same interview as documents write it — the fair reference for a transcript ("4th of March 2026", "$1000", "77").
    static let writtenScript = """
    This is the interview of Asha Rao on the 4th of March 2026. Asha Rao is the accounts payable manager at Harbour Supplies. \
    She says the invoice from Northside Roofing for $1000 was paid on the 4th of March and again on the 9th of March. The 2nd \
    payment used the same invoice number, 77. Daniel Okafor approved both payments. The finance team noticed the 2nd payment on \
    the 12th of March and asked the bank to recall it. Asha Rao says she did not know the invoice had already been paid.
    """

    /// The names the case knows (what the app gives the recogniser from the ledger).
    static let caseNames = ["Asha Rao", "Daniel Okafor", "Okafor", "Northside Roofing", "Harbour Supplies"]

    /// Words for a fair comparison: apostrophes dropped ("account's" = "accounts"), ordinal endings dropped ("4th" = "4"),
    /// UK and US spellings joined (harbour = harbor), thousands separators dropped ("1,000" = "1000").
    static func normalizedWords(_ s: String) -> [String] {
        let joined = s.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
            .replacingOccurrences(of: #"(\d),(\d{3})"#, with: "$1$2", options: .regularExpression)
            .replacingOccurrences(of: #"(\d) (\d{3})\b"#, with: "$1$2", options: .regularExpression)
        return words(joined).map { w in
            var w = w
            if let r = w.range(of: #"^(\d+)(st|nd|rd|th)$"#, options: .regularExpression), r.lowerBound == w.startIndex {
                w = String(w.prefix { $0.isNumber })
            }
            return w == "harbour" ? "harbor" : w
        }
    }

    /// How many of the case's names come back exactly as written.
    static func namesHeard(_ text: String) -> Int {
        ["Asha Rao", "Daniel Okafor", "Northside Roofing", "Harbour Supplies"].filter {
            text.lowercased().replacingOccurrences(of: "harbor", with: "harbour").contains($0.lowercased())
        }.count
    }

    /// Words, lower-cased, without punctuation (numbers kept as written).
    static func words(_ s: String) -> [String] {
        s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// Word error rate: (substitutions + deletions + insertions) / reference words.
    static func wordErrorRate(reference: [String], hypothesis: [String]) -> Double {
        guard !reference.isEmpty else { return hypothesis.isEmpty ? 0 : 1 }
        var prev = Array(0...hypothesis.count)
        for (i, r) in reference.enumerated() {
            var cur = [i + 1] + Array(repeating: 0, count: hypothesis.count)
            for (j, h) in hypothesis.enumerated() {
                cur[j + 1] = min(prev[j + 1] + 1, cur[j] + 1, prev[j] + (r == h ? 0 : 1))
            }
            prev = cur
        }
        return Double(prev[hypothesis.count]) / Double(reference.count)
    }

    @Test("Word error rate is the edit distance over reference words")
    func werArithmetic() {
        #expect(Self.wordErrorRate(reference: ["a", "b", "c", "d"], hypothesis: ["a", "x", "c", "d"]) == 0.25)
        #expect(Self.wordErrorRate(reference: ["a", "b"], hypothesis: ["a", "b"]) == 0)
        #expect(Self.wordErrorRate(reference: ["a", "b"], hypothesis: []) == 1)
        // The fair scorer: the same thing written two ways is the same words; a different name is still an error.
        #expect(Self.normalizedWords("the 4th of March, $1,000 at Harbor, the account's payable") == Self.normalizedWords("the 4 of march 1000 at harbour the accounts payable"))
        #expect(Self.normalizedWords("Daniel Okafor") != Self.normalizedWords("Daniel oka for"))
    }

    /// Speak `text` with `voice` into one audio file, sentence by sentence (the synthesizer ends a buffer stream at a sentence).
    static func speak(_ text: String, voice: AVSpeechSynthesisVoice?, to url: URL) async throws {
        final class Writer: @unchecked Sendable {
            let lock = NSLock(); var file: AVAudioFile?; var error: Error?
        }
        let w = Writer()
        let sentences = text.components(separatedBy: ". ").map { $0.hasSuffix(".") ? $0 : $0 + "." }.filter { $0.count > 1 }
        for sentence in sentences {
            let synth = AVSpeechSynthesizer()
            let utterance = AVSpeechUtterance(string: sentence)
            utterance.voice = voice
            final class Once: @unchecked Sendable { let lock = NSLock(); var done = false }
            let once = Once()
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                synth.write(utterance) { buffer in
                    guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                    if pcm.frameLength == 0 {
                        once.lock.lock(); let first = !once.done; once.done = true; once.lock.unlock()
                        if first { w.lock.lock(); let e = w.error; w.lock.unlock(); if let e { c.resume(throwing: e) } else { c.resume() } }
                        return
                    }
                    w.lock.lock(); defer { w.lock.unlock() }
                    do {
                        if w.file == nil {
                            w.file = try AVAudioFile(forWriting: url, settings: pcm.format.settings, commonFormat: pcm.format.commonFormat,
                                                     interleaved: pcm.format.isInterleaved)
                        }
                        try w.file?.write(from: pcm)
                    } catch { w.error = error }
                }
            }
            _ = synth
        }
    }

    /// Apple's newer on-device recogniser (SpeechAnalyzer with the SpeechTranscriber module, macOS 26) on the same file.
    @available(macOS 26, *)
    static func analyzerTranscribe(_ url: URL) async throws -> String {
        guard let locale = await Speech.SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) else {
            throw ASRError("SpeechAnalyzer has no English model on this Mac")
        }
        let module = Speech.SpeechTranscriber(locale: locale, preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) { try await request.downloadAndInstall() }
        let file = try AVAudioFile(forReading: url)
        let analyzer = SpeechAnalyzer(modules: [module])
        let collector = Task { () -> String in
            var out: [String] = []
            for try await r in module.results { out.append(String(r.text.characters)) }
            return out.joined(separator: " ")
        }
        if let last = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collector.value
    }

    /// Experiment: Apple's dictation recogniser (DictationTranscriber), with or without the case's names as contextual strings.
    @available(macOS 26, *)
    static func dictation(_ url: URL, names: [String]) async throws -> String {
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) else {
            throw ASRError("no dictation model")
        }
        let module = DictationTranscriber(locale: locale, preset: .longDictation)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) { try await request.downloadAndInstall() }
        let analyzer = SpeechAnalyzer(modules: [module])
        if !names.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = names
            try await analyzer.setContext(context)
        }
        let collector = Task { () -> String in
            var out: [String] = []
            for try await r in module.results where r.isFinal { out.append(String(r.text.characters)) }
            return out.joined(separator: " ")
        }
        if let last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: url)) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collector.value
    }

    @Test(.enabled(if: TranscriptionQuality.requested && ProcessInfo.processInfo.environment["KALS_HOSTED_CI"] == nil),
          .timeLimit(.minutes(60)))
    func measureOnDevice() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("l9-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let english = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        var voices: [AVSpeechSynthesisVoice] = []
        for lang in ["en-US", "en-GB", "en-IN", "en-AU"] {
            if let v = english.first(where: { $0.language == lang }) { voices.append(v) }
        }
        let transcriber = PiecedTranscriber(base: SpeechTranscriber())
        let reference = Self.words(Self.script)
        var total = 0.0
        let fair = Self.normalizedWords(Self.writtenScript)
        var plainFair = 0.0, namedFair = 0.0
        for v in voices {
            let url = temp.appendingPathComponent("interview-\(v.language).caf")
            try await Self.speak(Self.script, voice: v, to: url)
            let seconds = await PiecedTranscriber.duration(url) ?? 0
            SpeechVocabulary.use([])
            let plain = try await transcriber.transcribe(audioAt: url)
            SpeechVocabulary.use(Self.caseNames)
            let named = try await transcriber.transcribe(audioAt: url)
            SpeechVocabulary.use(nil)
            let raw = Self.wordErrorRate(reference: reference, hypothesis: Self.words(plain))
            let f1 = Self.wordErrorRate(reference: fair, hypothesis: Self.normalizedWords(plain))
            let f2 = Self.wordErrorRate(reference: fair, hypothesis: Self.normalizedWords(named))
            total += raw; plainFair += f1; namedFair += f2
            print("L9 voice=\(v.language) (\(v.name)) seconds=\(Int(seconds)) raw=\(String(format: "%.1f%%", raw * 100)) fair=\(String(format: "%.1f%%", f1 * 100)) fairWithNames=\(String(format: "%.1f%%", f2 * 100)) namesHeard=\(Self.namesHeard(plain))/4→\(Self.namesHeard(named))/4")
            print("L9 text \(v.language): \(plain)")
            print("L9 named \(v.language): \(named)")
            if #available(macOS 26, *) {
                do {
                    let d0 = try await Self.dictation(url, names: [])
                    let d1 = try await Self.dictation(url, names: Self.caseNames)
                    print("L9 dictation voice=\(v.language) fair=\(String(format: "%.1f%%", Self.wordErrorRate(reference: fair, hypothesis: Self.normalizedWords(d0)) * 100)) fairWithNames=\(String(format: "%.1f%%", Self.wordErrorRate(reference: fair, hypothesis: Self.normalizedWords(d1)) * 100)) namesHeard=\(Self.namesHeard(d0))/4→\(Self.namesHeard(d1))/4")
                    print("L9 dictation named \(v.language): \(d1.prefix(300))")
                } catch { print("L9 dictation voice=\(v.language) unavailable: \(error)") }
            }
        }
        if !voices.isEmpty {
            let n = Double(voices.count)
            print("L9 mean fair=\(String(format: "%.1f%%", plainFair / n * 100)) fairWithNames=\(String(format: "%.1f%%", namedFair / n * 100))")
        }
        // A long recording (over 7 minutes): the pieced path — overlapping 5-minute pieces, each word kept once.
        if let v = voices.first {
            let long = Array(repeating: Self.script, count: 18).joined(separator: " ")
            let url = temp.appendingPathComponent("long-\(v.language).caf")
            try await Self.speak(long, voice: v, to: url)
            let seconds = await PiecedTranscriber.duration(url) ?? 0
            let clock = ContinuousClock(), t = clock.now
            let text = try await transcriber.transcribe(audioAt: url)
            let took = clock.now - t
            let wer = Self.wordErrorRate(reference: Self.words(long), hypothesis: Self.words(text))
            print("L9 long voice=\(v.language) seconds=\(Int(seconds)) pieces=\(PiecedTranscriber.pieces(duration: seconds).count) wer=\(String(format: "%.1f%%", wer * 100)) took=\(took.components.seconds) s")
        }
        if !voices.isEmpty { print("L9 mean wer=\(String(format: "%.1f%%", total / Double(voices.count) * 100)) voices=\(voices.count)") }
        #expect(!voices.isEmpty, "the Mac has English voices to speak the script")
    }
}
