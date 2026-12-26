//
//  ReadingLanguages.swift
//  Kalsmritikosh
//
//  Format coverage D2 / D8 (owner 2026-12-21, "fix all") — the languages a case's evidence is READ in (scans, photos and
//  recordings), apart from the interface language (CS3). A Hindi, Arabic, Japanese or Chinese scan used to be read in
//  English plus the Mac's own languages only, and came out as English garbage ("упан" for भुगतान, "#*#" for 請求書); a
//  recording was transcribed in the Mac's language whatever it was in.
//
//  • The case's reading languages come from its recorded country (CLDR likely subtags through Foundation: India → Hindi,
//    Japan → Japanese, Saudi Arabia → Arabic, China → Simplified Chinese, Taiwan → Traditional Chinese) and from a language
//    the person chose with "Read again in …". They are carried as a task-local around a case's reads ("Add documents…",
//    "Retry reading", "Read again in …"), so the shared readers (one VisionOCR, one transcriber for the whole app) read each
//    case's files in its languages without a reader per case. Nothing is guessed from the content to pick them.
//  • `looksWrong` is the check for a page read in the wrong language: many lines in a script none of the reading languages
//    writes, many lines that are mostly symbols, or a low recogniser score. Pure; no I/O.
//  • `OCRLanguageReport` collects, for one page or picture, the languages it was read in and whether the wrong-language
//    re-read ran or the reading still looks wrong — written on the page's evidence blocks for the review row.
//

import Foundation
import os

public nonisolated enum ReadingLanguages {

    /// The reading languages of the case whose files are being read (BCP-47, the main one first; empty: no case language).
    @TaskLocal public static var caseLanguages: [String] = []

    /// Run `body` reading in `languages` first (the case's languages, or the one the person chose).
    public static func reading<T: Sendable>(in languages: [String], _ body: () async throws -> T) async rethrows -> T {
        try await $caseLanguages.withValue(normalized(languages)) { try await body() }
    }

    /// The written language of a country (ISO 3166-1 alpha-2) by CLDR likely subtags ("IN" → "hi-Deva-IN", "JP" →
    /// "ja-Jpan-JP", "TW" → "zh-Hant-TW"); empty for "international", "unspecified" or anything that is not a code.
    public static func forCountry(_ code: String?) -> [String] {
        guard let raw = code?.trimmingCharacters(in: .whitespaces).uppercased(), raw.count == 2,
              raw.unicodeScalars.allSatisfy({ ("A"..."Z").contains(Character($0)) }) else { return [] }
        let maximal = Locale.Language(identifier: "und-\(raw)").maximalIdentifier
        guard let base = maximal.split(separator: "-").first.map(String.init), !base.isEmpty, base != "und" else { return [] }
        return [maximal]
    }

    /// The languages, trimmed, without repeats (first kept).
    static func normalized(_ languages: [String]) -> [String] {
        var out: [String] = []
        for l in languages.map({ $0.trimmingCharacters(in: .whitespaces) }) where !l.isEmpty && !out.contains(l) { out.append(l) }
        return out
    }

    /// A language's base code ("hi-Deva-IN" → "hi"; "zh-Hans-CN" → "zh").
    static func base(_ code: String) -> String {
        (code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? code).lowercased()
    }

    /// A language's script subtag when written ("zh-Hant-TW" → "Hant"), else the likely one for the language.
    static func scriptCode(_ code: String) -> String? {
        let lang = Locale.Language(identifier: code)
        if let s = lang.script?.identifier { return s }
        return Locale.Language(identifier: base(code)).maximalIdentifier.split(separator: "-").dropFirst().first
            .map(String.init).flatMap { $0.count == 4 ? $0 : nil }
    }

    /// The Vision language code for a reading language, among `supported` ("hi-Deva-IN" → "hi-IN"; "zh-Hant-TW" →
    /// "zh-Hant"); nil when Vision does not read it.
    public static func visionCode(_ code: String, supported: Set<String>) -> String? {
        if supported.contains(code) { return code }
        let b = base(code)
        if b == "zh" {
            let script = scriptCode(code) ?? "Hans"
            return supported.contains("zh-\(script)") ? "zh-\(script)" : nil
        }
        let region = Locale.Language(identifier: code).region?.identifier
        if let region, supported.contains("\(b)-\(region)") { return "\(b)-\(region)" }
        return supported.sorted().first { $0 == b || $0.hasPrefix(b + "-") }
    }

    /// The speech locale identifier for a reading language ("hi-Deva-IN" → "hi-IN"; "zh-Hans-CN" → "zh-CN"; "de" →
    /// "de-DE" by its likely region).
    public static func speechLocaleIdentifier(_ code: String) -> String {
        let b = base(code)
        let region = Locale.Language(identifier: code).region?.identifier
            ?? Locale.Language(identifier: b).maximalIdentifier.split(separator: "-").last.map(String.init).flatMap { $0.count == 2 ? $0 : nil }
        return region.map { "\(b)-\($0)" } ?? b
    }

    // MARK: Scripts

    /// The writing systems the check tells apart.
    public enum Script: String, Sendable, CaseIterable {
        case latin, cyrillic, greek, arabic, hebrew, devanagari, bengali, gurmukhi, gujarati, tamil, telugu, kannada, malayalam,
             thai, han, kana, hangul
    }

    /// The script of a letter (nil: not a letter of these scripts — a digit, a symbol, a mark).
    static func script(of u: Unicode.Scalar) -> Script? {
        let v = u.value
        switch v {
        case 0x41...0x5A, 0x61...0x7A, 0xC0...0x24F, 0x1E00...0x1EFF: return .latin
        case 0x370...0x3FF: return .greek
        case 0x400...0x52F: return .cyrillic
        case 0x590...0x5FF: return .hebrew
        case 0x600...0x6FF, 0x750...0x77F, 0x8A0...0x8FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF: return .arabic
        case 0x900...0x97F: return .devanagari
        case 0x980...0x9FF: return .bengali
        case 0xA00...0xA7F: return .gurmukhi
        case 0xA80...0xAFF: return .gujarati
        case 0xB80...0xBFF: return .tamil
        case 0xC00...0xC7F: return .telugu
        case 0xC80...0xCFF: return .kannada
        case 0xD00...0xD7F: return .malayalam
        case 0xE00...0xE7F: return .thai
        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9D: return .kana
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF: return .han
        case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F: return .hangul
        default: return nil
        }
    }

    /// The scripts a language is written in (Latin is always readable: case numbers, amounts and names in Latin letters
    /// sit in every country's evidence).
    static func scripts(of language: String) -> Set<Script> {
        var s: Set<Script> = [.latin]
        switch base(language) {
        case "ru", "uk", "be", "bg", "sr", "mk", "kk": s.insert(.cyrillic)
        case "el": s.insert(.greek)
        case "ar", "ars", "fa", "ur", "ps": s.insert(.arabic)
        case "he", "yi": s.insert(.hebrew)
        case "hi", "mr", "ne", "sa": s.insert(.devanagari)
        case "bn", "as": s.insert(.bengali)
        case "pa": s.insert(.gurmukhi)
        case "gu": s.insert(.gujarati)
        case "ta": s.insert(.tamil)
        case "te": s.insert(.telugu)
        case "kn": s.insert(.kannada)
        case "ml": s.insert(.malayalam)
        case "th": s.insert(.thai)
        case "ja": s.formUnion([.han, .kana])
        case "zh", "yue": s.insert(.han)
        case "ko": s.formUnion([.hangul, .han])
        default: break
        }
        return s
    }

    /// The language a text's letters most likely are, by script, when it is not Latin ("भुगतान" → "hi", "請求書" → "zh-Hans",
    /// "ご請求" → "ja"); nil for Latin text or no letters. A hint for "Read again in …", never a decision.
    public static func scriptLanguage(of text: String) -> String? {
        var counts: [Script: Int] = [:]
        for u in text.unicodeScalars { if let s = script(of: u) { counts[s, default: 0] += 1 } }
        let nonLatin = counts.filter { $0.key != .latin }
        guard let top = nonLatin.max(by: { $0.value < $1.value }), top.value >= 2 else { return nil }
        switch top.key {
        case .han, .kana: return (counts[.kana] ?? 0) > 0 ? "ja" : "zh-Hans"
        case .hangul: return "ko"
        case .arabic: return "ar"
        case .hebrew: return "he"
        case .devanagari: return "hi"
        case .bengali: return "bn"
        case .gurmukhi: return "pa"
        case .gujarati: return "gu"
        case .tamil: return "ta"
        case .telugu: return "te"
        case .kannada: return "kn"
        case .malayalam: return "ml"
        case .thai: return "th"
        case .cyrillic: return "ru"
        case .greek: return "el"
        case .latin: return nil
        }
    }

    // MARK: The wrong script (speech, 2026-12-22)

    /// Whether `lines`, said to be in `language`, are written in the wrong script: the language is written in a non-Latin
    /// script, yet fewer than a fifth of the letters are of that script — Apple's recogniser writes Hindi speech in Latin
    /// letters ("bhugtan mamla"), which no keyword in Devanagari finds (format corpus 2026-12-22: IN-voice.m4a). Nil
    /// language, a Latin-script language, or no letters: false.
    public static func writtenInAnotherScript(lines: [String], language: String?) -> Bool {
        guard let language else { return false }
        let native = scripts(of: language).subtracting([.latin])
        guard !native.isEmpty else { return false }
        var total = 0, inNative = 0
        for u in lines.joined(separator: " ").unicodeScalars {
            guard let s = script(of: u) else { continue }
            total += 1
            if native.contains(s) { inNative += 1 }
        }
        return total >= 4 && Double(inNative) / Double(total) < 0.2
    }

    // MARK: The wrong-language check

    /// A recogniser score below this, on average, is a weak reading (a fixed working value, not measured per language).
    public static let weakConfidence: Float = 0.5
    /// This share of lines in a script none of the reading languages writes, or mostly symbols, makes a page suspect.
    public static let suspectShare = 0.3

    /// Whether a reading looks read in the wrong language: lines in a script the reading languages do not write (Latin
    /// language pinned, Cyrillic or symbols came back), many lines mostly of symbols, or a weak mean score. `confidence`
    /// nil or negative: not known (a cached reading). An empty reading is not judged here (no text is its own outcome).
    public static func looksWrong(lines: [String], confidence: Float?, languages: [String]) -> Bool {
        let texts = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !texts.isEmpty else { return false }
        let allowed = languages.reduce(into: Set<Script>()) { $0.formUnion(scripts(of: $1)) }
        var suspect = 0
        for t in texts where lineLooksWrong(t, allowed: allowed) { suspect += 1 }
        if Double(suspect) / Double(texts.count) >= suspectShare { return true }
        if let confidence, confidence >= 0, confidence < weakConfidence { return true }
        return false
    }

    /// One line: a letter of a script the reading languages do not write, or at least three characters of which fewer
    /// than half are letters or digits ("#*#", "¿és Ja!" is judged by its letters).
    static func lineLooksWrong(_ line: String, allowed: Set<Script>) -> Bool {
        var letters = 0, digits = 0, other = 0
        for u in line.unicodeScalars where !CharacterSet.whitespaces.contains(u) {
            if let s = script(of: u) {
                if !allowed.contains(s) { return true }
                letters += 1
            } else if CharacterSet.decimalDigits.contains(u) {
                digits += 1
            } else if CharacterSet.letters.contains(u) {
                letters += 1
            } else {
                other += 1
            }
        }
        let total = letters + digits + other
        return total >= 3 && Double(letters + digits) / Double(total) < 0.5
    }
}

/// What one page or picture was read in, collected while it is read (VisionOCR reports into the current one).
public nonisolated final class OCRLanguageReport: @unchecked Sendable {
    @TaskLocal public static var current: OCRLanguageReport?

    private let lock = NSLock()
    private var _languages: [String] = []
    private var _retried = false
    private var _suspect = false

    public init() {}

    /// The languages the reading kept was made in ("auto" when Vision chose the language itself).
    public var languages: [String] { lock.lock(); defer { lock.unlock() }; return _languages }
    /// The wrong-language re-read ran (the first reading looked wrong).
    public var retried: Bool { lock.lock(); defer { lock.unlock() }; return _retried }
    /// The reading kept still looks read in the wrong language.
    public var suspect: Bool { lock.lock(); defer { lock.unlock() }; return _suspect }

    func note(languages: [String], retried: Bool, suspect: Bool) {
        lock.lock(); defer { lock.unlock() }
        for l in languages where !_languages.contains(l) { _languages.append(l) }
        _retried = _retried || retried
        _suspect = _suspect || suspect
    }

    /// Run `body` reporting into `report`.
    public static func collecting<T: Sendable>(_ report: OCRLanguageReport, _ body: () async -> T) async -> T {
        await $current.withValue(report) { await body() }
    }

    /// The evidence-block attributes recording it (nothing when nothing was read).
    public var attributes: [String: AnyCodable] {
        let (l, r, s) = { lock.lock(); defer { lock.unlock() }; return (_languages, _retried, _suspect) }()
        guard !l.isEmpty else { return [:] }
        var out: [String: AnyCodable] = [Self.languagesKey: AnyCodable(.array(l.map { .string($0) }))]
        if r { out[Self.retriedKey] = AnyCodable(.bool(true)) }
        if s { out[Self.suspectKey] = AnyCodable(.bool(true)) }
        return out
    }

    public static let languagesKey = "ocrLanguages"
    public static let retriedKey = "ocrLanguageRetried"
    public static let suspectKey = "ocrLanguageSuspect"
}
