//
//  UncertainReadings.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E09 — uncertain identities made easy to check. The short list is: the names, dates, amounts and
//  negations read with low confidence from a recording (the transcriber's own confidence, below 60 %) that an entry of the
//  case relies on (its text holds the reading, or for a negation a run of the same words), and pairs of case people whose
//  names are spelled alike or share a surname. Each item opens at its recording time. A review — corrected, kept as read,
//  the same person, separate people, or left unresolved — is recorded in the case log (who, when, the original, the
//  correction, the entries affected), never in place of the original. A similar spelling or a shared surname never makes two
//  people one: only a reviewer's "same person" does. A correction changes only the entries that hold the original reading.
//  Pure.
//

import Foundation

public nonisolated struct ReadingToCheck: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable, Codable { case name, date, amount, negation, identity }
    public let id: String
    public let kind: Kind
    /// The reading as the app has it (for an identity: both names).
    public let text: String
    public let sourceName: String
    public let sourceFileID: UUID?
    public let sourceURL: String?
    public let start: Double?
    public let end: Double?
    /// Why it is on the list ("transcribed with low confidence (42 %)", "spelled like … — not a match by itself").
    public let reason: String
    /// The case entries (or, for an identity, the case people) that rely on it.
    public let affects: [UUID]
}

/// A reviewer's decision on one item.
public nonisolated struct ReadingDecision: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable { case corrected, keptAsRead, samePerson, separatePeople, leftUnresolved }
    public let itemID: String
    public let kind: Kind
    public let original: String
    public let correction: String?
    public let reviewer: String
    public let at: Date
    public let affects: [UUID]
    public init(itemID: String, kind: Kind, original: String, correction: String?, reviewer: String, at: Date, affects: [UUID]) {
        self.itemID = itemID; self.kind = kind; self.original = original; self.correction = correction
        self.reviewer = reviewer; self.at = at; self.affects = affects
    }
}

public nonisolated enum UncertainReadings {
    /// Below this transcriber confidence a line's names, dates, amounts and negations are checked.
    public static let lowConfidence = 0.6
    /// The case-log action a review is recorded under.
    public static let actionName = "reading reviewed"

    static let months = "January|February|March|April|May|June|July|August|September|October|November|December"
    static let notNames: Set<String> = ["I", "The", "Then", "And", "But", "So", "We", "He", "She", "They", "It", "On", "In", "At",
                                        "Yes", "No", "Okay", "OK", "Well", "This", "That", "There", "When", "What", "Monday", "Tuesday",
                                        "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func matches(_ pattern: String, _ text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    /// The names, dates, amounts and negations in one line.
    static func readings(in text: String) -> [(ReadingToCheck.Kind, String)] {
        var out: [(ReadingToCheck.Kind, String)] = []
        let monthSet = Set(months.split(separator: "|").map(String.init))
        for n in matches(#"\b[A-Z][a-z]+(?:\s+[A-Z][a-z]+){0,2}\b"#, text) {
            let words = n.split(separator: " ").map(String.init).filter { !notNames.contains($0) && !monthSet.contains($0) }
            if !words.isEmpty { out.append((.name, words.joined(separator: " "))) }
        }
        let dates = #"\b\d{1,2}(?:st|nd|rd|th)?\s+(?:"# + months + #")\b|\b(?:"# + months + #")\s+\d{1,2}(?:st|nd|rd|th)?\b|\b\d{1,2}/\d{1,2}/\d{2,4}\b"#
        for d in matches(dates, text) { out.append((.date, d)) }
        let amounts = #"[£$€₹]\s?\d[\d,]*(?:\.\d+)?|\b\d[\d,]*(?:\.\d+)?\s?(?:pounds|dollars|euros|rupees|lakh|crore)\b"#
        for a in matches(amounts, text) { out.append((.amount, a)) }
        let negation = #"\b(?:not|never|no|didn't|did not|wasn't|weren't|don't|doesn't|haven't|hasn't|cannot|can't|won't|nobody|nothing)\b"#
        if matches(negation, text.lowercased()).first != nil { out.append((.negation, text)) }
        return out
    }

    /// Whether `entry` shares a run of `n` words with `line` (a negation is relied on where its words are quoted).
    static func sharesPhrase(_ entry: String, _ line: String, n: Int = 4) -> Bool {
        let words = line.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
        let hay = entry.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init).joined(separator: " ")
        guard words.count >= n else { return hay.contains(words.joined(separator: " ")) }
        for i in 0...(words.count - n) where hay.contains(words[i..<(i + n)].joined(separator: " ")) { return true }
        return false
    }

    /// The uncertain readings of a recording that an entry relies on.
    public static func fromTranscript(_ segments: [TranscriptSegment], sourceName: String, entries: [(UUID, String)]) -> [ReadingToCheck] {
        var out: [ReadingToCheck] = []
        for seg in segments where seg.asrConfidence < lowConfidence {
            let pct = String(Int((seg.asrConfidence * 100).rounded()))
            let why = String(format: CaseContextText.text("uncertain.lowConfidence", "transcribed with low confidence (%@ %%)"), pct)
            for (kind, text) in readings(in: seg.text) {
                let affects = entries.filter { e in
                    kind == .negation ? sharesPhrase(e.1, seg.text) : contains(e.1, text)
                }.map(\.0)
                guard !affects.isEmpty else { continue }
                let id = "\(seg.sourceFileID.uuidString)|\(seg.ordinal)|\(kind.rawValue)|\(text)"
                guard !out.contains(where: { $0.id == id }) else { continue }
                out.append(ReadingToCheck(id: id, kind: kind, text: text, sourceName: sourceName, sourceFileID: seg.sourceFileID,
                                            sourceURL: seg.sourceURL, start: seg.start, end: seg.end, reason: why, affects: affects))
            }
        }
        return out
    }

    /// Whole-word containment, letter case ignored.
    static func contains(_ text: String, _ word: String) -> Bool {
        let pattern = #"(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: word) + #"(?![\p{L}\p{N}])"#
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Identities

    static func normalized(_ s: String) -> String {
        s.lowercased().folding(options: [.diacriticInsensitive], locale: nil)
            .split(whereSeparator: { !$0.isLetter }).joined(separator: " ")
    }

    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        guard !x.isEmpty else { return y.count }
        guard !y.isEmpty else { return x.count }
        var prev = Array(0...y.count)
        for i in 1...x.count {
            var cur = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count { cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1)) }
            prev = cur
        }
        return prev[y.count]
    }

    /// Pairs of people whose names are spelled alike or share a surname (never the same name, which is not uncertain).
    public static func similarNames(_ people: [(UUID, String)]) -> [ReadingToCheck] {
        var out: [ReadingToCheck] = []
        for i in people.indices {
            for j in people.indices where j > i {
                let a = normalized(people[i].1), b = normalized(people[j].1)
                guard a != b, !a.isEmpty, !b.isEmpty else { continue }
                let sameSurname = a.split(separator: " ").last == b.split(separator: " ").last && a.contains(" ") && b.contains(" ")
                let alike = min(a.count, b.count) >= 4 && distance(a, b) <= 2
                guard sameSurname || alike else { continue }
                let reason = alike
                    ? String(format: CaseContextText.text("uncertain.alike", "“%@” and “%@” are spelled alike — not a match by itself"), people[i].1, people[j].1)
                    : String(format: CaseContextText.text("uncertain.surname", "“%@” and “%@” share a surname — not a match by itself"), people[i].1, people[j].1)
                let ids = [people[i].0, people[j].0].sorted { $0.uuidString < $1.uuidString }
                out.append(ReadingToCheck(id: "identity|" + ids.map(\.uuidString).joined(separator: "|"), kind: .identity,
                                            text: people[i].1 + " / " + people[j].1, sourceName: "", sourceFileID: nil, sourceURL: nil,
                                            start: nil, end: nil, reason: reason, affects: ids))
            }
        }
        return out
    }

    /// Two people are one only by a reviewer's "same person" (the latest decision); similarity alone never.
    public static func isSamePerson(_ itemID: String, decisions: [String: ReadingDecision]) -> Bool {
        decisions[itemID]?.kind == .samePerson
    }

    /// The items still to check: no decision yet, or left unresolved.
    public static func open(_ items: [ReadingToCheck], decisions: [String: ReadingDecision]) -> [ReadingToCheck] {
        items.filter { decisions[$0.id] == nil || decisions[$0.id]?.kind == .leftUnresolved }
    }

    /// Where an item opens: its recording time.
    public static func openPlace(_ item: ReadingToCheck) -> CitedSourceResolver.CitedPlace? {
        item.start.map { .recordingTime(start: $0, end: item.end) }
    }

    // MARK: Corrections

    /// `text` with the original reading replaced by the correction, whole words only.
    public static func corrected(_ text: String, original: String, correction: String) -> String {
        let pattern = #"(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: original) + #"(?![\p{L}\p{N}])"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        return re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length),
                                           withTemplate: NSRegularExpression.escapedTemplate(for: correction))
    }

    /// The entries a correction changes (only those it names as affected and that hold the original), with their new text.
    public static func apply(_ d: ReadingDecision, to entries: [(UUID, String)]) -> [(UUID, String)] {
        guard d.kind == .corrected, let c = d.correction else { return [] }
        return entries.filter { d.affects.contains($0.0) && contains($0.1, d.original) }
            .map { ($0.0, corrected($0.1, original: d.original, correction: c)) }
    }

    // MARK: The case log

    public static func detail(_ d: ReadingDecision) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        enc.dateEncodingStrategy = .secondsSince1970
        return (try? enc.encode(d)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// The latest decision per item, from the case log.
    public static func decisions(_ actions: [CaseAction]) -> [String: ReadingDecision] {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        var out: [String: ReadingDecision] = [:]
        for a in actions.sorted(by: { $0.sequence < $1.sequence }) where a.action == actionName {
            guard let data = a.detail?.data(using: .utf8), let d = try? dec.decode(ReadingDecision.self, from: data) else { continue }
            out[d.itemID] = d
        }
        return out
    }
}
