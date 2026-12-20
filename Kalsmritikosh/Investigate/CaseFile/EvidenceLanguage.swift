//
//  EvidenceLanguage.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E08 — which languages the evidence tools can actually handle, said beside each source. The facts are
//  those of docs/localization/LANGUAGE_SUPPORT.md: exact search splits on spaces and stems English only, and (D4, 2026-12-21)
//  finds a word inside continuous Japanese, Chinese or Korean text by its characters; meaning search is English only; names,
//  dates and amounts are read with English rules; a scan is read in the case's country language first (D2), then English,
//  this Mac's languages and a language the person confirmed for a source, where Vision has them; a recording is transcribed
//  in one language, the first of the case's language and then this Mac's that can be transcribed on it (D8). The interface
//  language changes none of this. Pure: detection is NLLanguageRecognizer over a sample, never a guess
//  below its confidence; the person's confirmation wins.
//

import Foundation
import NaturalLanguage

public nonisolated enum EvidenceSourceKind: String, Sendable, Equatable { case text, scan, recording }

/// One source's language status.
public nonisolated struct SourceLanguageStatus: Sendable, Equatable, Identifiable {
    public let name: String
    public let sourceVersionID: UUID
    public let kind: EvidenceSourceKind
    /// Language codes, the main one first (empty: not detected and not confirmed).
    public let languages: [String]
    /// The main language is the person's confirmation.
    public let confirmed: Bool
    /// A run of Japanese or Chinese characters without spaces is in the text.
    public let hasCJKRun: Bool
    /// Search reaches this source less than an English one (another language, a CJK run, or a scan/recording not in its language).
    public let searchLimited: Bool
    /// The short status, line by line.
    public let lines: [String]
    /// Reading again in a confirmed language can help (a scan; Vision reads the language).
    public let canRetryInLanguage: Bool
    public var id: UUID { sourceVersionID }
}

public nonisolated enum EvidenceLanguage {

    /// The languages a sample is in: the dominant one (when the recogniser is confident) and others it finds clearly.
    public static func detect(_ sample: String) -> [String] {
        let text = sample.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 40 else { return cjkLanguages(text) }
        let r = NLLanguageRecognizer()
        r.processString(text)
        let hyps = r.languageHypotheses(withMaximum: 4).filter { $0.value >= 0.15 }.sorted { $0.value > $1.value }
        var out: [String] = []
        if let top = hyps.first, top.value >= 0.5 { out.append(base(top.key.rawValue)) }
        for (lang, _) in hyps.dropFirst() where !out.contains(base(lang.rawValue)) { out.append(base(lang.rawValue)) }
        for c in cjkLanguages(text) where !out.contains(c) { out.append(c) }
        return out
    }

    static func base(_ code: String) -> String {
        if code.hasPrefix("zh") { return code }
        return code.split(separator: "-").first.map(String.init) ?? code
    }

    /// "ja" when kana appear, "zh" for Han characters alone — only when they form a run of two or more.
    static func cjkLanguages(_ s: String) -> [String] {
        guard containsCJKRun(s) else { return [] }
        let kana = s.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
        return [kana ? "ja" : "zh"]
    }

    /// Two or more Japanese or Chinese characters together (no spaces between words).
    public static func containsCJKRun(_ s: String) -> Bool {
        var run = 0
        for u in s.unicodeScalars {
            let v = u.value
            let cjk = (0x4E00...0x9FFF).contains(v) || (0x3040...0x30FF).contains(v) || (0x3400...0x4DBF).contains(v)
            run = cjk ? run + 1 : 0
            if run >= 2 { return true }
        }
        return false
    }

    /// A language's name in the interface language ("Hindi", "Hindi" in German as "Hindi", "ヒンディー語").
    public static func languageName(_ code: String) -> String {
        let shown = Locale(identifier: (L10n.overrideLanguage ?? InterfaceLanguage.running).rawValue)
        return shown.localizedString(forIdentifier: code) ?? shown.localizedString(forLanguageCode: code) ?? code
    }

    static func matches(_ code: String, _ list: [String]) -> Bool {
        let b = base(code).split(separator: "-").first.map(String.init) ?? code
        return list.contains { ($0.split(separator: "-").first.map(String.init) ?? $0) == b }
    }

    /// The status of one source.
    public static func status(name: String, sourceVersionID: UUID, sample: String, kind: EvidenceSourceKind,
                              ocrLanguages: [String], speechLanguage: String, confirmed: String? = nil,
                              notReadReason: String? = nil) -> SourceLanguageStatus {
        let detected = detect(sample)
        var langs = detected
        if let confirmed { langs = [confirmed] + detected.filter { $0 != confirmed } }
        let cjk = containsCJKRun(sample) || langs.contains { $0 == "ja" || $0.hasPrefix("zh") }
        var lines: [String] = []
        // D4 — a word inside a Japanese, Chinese or Korean run is found by exact search; meaning search and the extraction
        // rules still reach other languages less (below).
        var limited = notReadReason != nil || langs.count > 1
        if let main = langs.first {
            let others = langs.dropFirst().map(languageName)
            let head = confirmed != nil
                ? String(format: CaseContextText.text("lang.src.confirmed", "%@ (confirmed by you)"), languageName(main))
                : String(format: CaseContextText.text("lang.src.detected", "%@ (detected)"), languageName(main))
            lines.append(others.isEmpty ? head : head + " · " + String(format: CaseContextText.text("lang.src.also", "also %@"), others.joined(separator: ", ")))
            if base(main) != "en" { limited = true }
        } else {
            lines.append(CaseContextText.text("lang.src.unknown", "Language not detected — confirm it if you know it"))
        }
        let english = langs.first.map { base($0) == "en" } ?? true
        if cjk {
            lines.append(CaseContextText.text("lang.src.cjkFound", "Exact search: words inside Japanese, Chinese or Korean text are found by their characters"))
        } else if english {
            lines.append(CaseContextText.text("lang.src.exactEn", "Exact search: words and their forms"))
        } else {
            lines.append(CaseContextText.text("lang.src.exactWhole", "Exact search: whole words only (no word forms)"))
        }
        if !english || langs.count > 1 {
            lines.append(CaseContextText.text("lang.src.meaning", "Meaning search: English only — not used for this language"))
            lines.append(CaseContextText.text("lang.src.extract", "Names, dates and amounts: read with English rules — may be missed"))
        }
        var retry = false
        switch kind {
        case .scan:
            let readIn = ocrLanguages.map(languageName).joined(separator: ", ")
            lines.append(String(format: CaseContextText.text("lang.src.scan", "Scan read in: %@"), readIn))
            if let main = langs.first, !matches(main, ocrLanguages) {
                lines.append(String(format: CaseContextText.text("lang.src.scanMissing", "%@ is not among the languages this Mac read the scan in — pages may be unread. Confirm the language, then Retry reading."), languageName(main)))
                limited = true
                retry = true
            }
        case .recording:
            lines.append(String(format: CaseContextText.text("lang.src.speech", "Transcribed in: %@ (one language per recording)"), languageName(speechLanguage)))
            if let main = langs.first, !matches(main, [speechLanguage]) {
                lines.append(String(format: CaseContextText.text("lang.src.speechOtherCase", "The recording may be in %@; it was transcribed in the case's language first, then this Mac's. Check it in Scan readings to check, where it can be read again in its language."), languageName(main)))
                limited = true
            }
        case .text: break
        }
        if let notReadReason {
            lines.append(String(format: CaseContextText.text("lang.src.notRead", "Not searchable: %@"), notReadReason))
        }
        return SourceLanguageStatus(name: name, sourceVersionID: sourceVersionID, kind: kind, languages: langs, confirmed: confirmed != nil,
                                    hasCJKRun: cjk, searchLimited: limited, lines: lines, canRetryInLanguage: retry || (kind == .scan && confirmed != nil))
    }

    /// The case's four language lines: the menus, the evidence, the reports, the procedure — each separate.
    public static func caseLines(interface: AppLanguage, output: AppLanguage, procedure: String, sources: [SourceLanguageStatus]) -> [String] {
        var tally: [String: Int] = [:]
        for s in sources { tally[s.languages.first ?? "", default: 0] += 1 }
        let parts = tally.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map { code, n in
            (code.isEmpty ? CaseContextText.text("lang.case.undetected", "not detected") : languageName(code)) + " " + String(n)
        }
        let evidence = parts.isEmpty ? CaseContextText.text("lang.case.noSources", "no documents yet") : parts.joined(separator: ", ")
        return [
            String(format: CaseContextText.text("lang.case.menus", "Menus: %@ (changing it changes no evidence, decision or procedure)"), interface.nativeName),
            String(format: CaseContextText.text("lang.case.evidence", "Evidence: %@"), evidence),
            String(format: CaseContextText.text("lang.case.output", "Reports: %@"), output.nativeName),
            String(format: CaseContextText.text("lang.case.procedure", "Procedure: %@"), procedure),
        ]
    }

    /// Said before a negative result is relied on: each source search reaches less than an English one, and why.
    public static func negativeResultLimits(_ sources: [SourceLanguageStatus]) -> [String] {
        sources.filter(\.searchLimited).map { s in
            let why = s.lines.dropFirst().first ?? s.lines.first ?? ""
            return s.name + " — " + (s.languages.first.map(languageName) ?? CaseContextText.text("lang.case.undetected", "not detected")) + ": " + why
        }
    }

    /// The kind of a source from its file name (a scan, a recording, else text).
    public static func kind(forName name: String) -> EvidenceSourceKind {
        let ext = (name as NSString).pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "tif", "tiff", "heic", "bmp", "gif"].contains(ext) { return .scan }
        if ["m4a", "mp3", "wav", "aif", "aiff", "caf", "mp4", "mov", "m4v"].contains(ext) { return .recording }
        return .text
    }
}

/// The person's confirmation of a source's language: identifiers and a language code only (a UI preference; no content).
public nonisolated enum EvidenceLanguageStore {
    static let key = "kalsmritikosh.evidence.language.confirmed"

    public static func all(_ d: UserDefaults = AppDefaults.store) -> [String: String] {
        (d.dictionary(forKey: key) as? [String: String]) ?? [:]
    }

    public static func confirmed(_ version: UUID, _ d: UserDefaults = AppDefaults.store) -> String? { all(d)[version.uuidString] }

    /// Confirm (or, with nil, withdraw) a source's language.
    public static func confirm(_ code: String?, for version: UUID, _ d: UserDefaults = AppDefaults.store) {
        var m = all(d)
        m[version.uuidString] = code
        d.set(m, forKey: key)
    }

    /// Every language confirmed for some source (scan reading adds those Vision has).
    public static func confirmedLanguages(_ d: UserDefaults = AppDefaults.store) -> [String] { Array(Set(all(d).values)).sorted() }
}
