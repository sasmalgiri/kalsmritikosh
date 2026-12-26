//
//  AnswerCheck.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — the second check on an AI answer: an INDEPENDENT second AI reading of the same question
//  (it never sees the first answer), compared with the first; where the two differ, an AI DECISION with both readings and
//  the documents in front of it. Every reading — first, second and decided — passes the same quote and number checks
//  (VerifiedAnswerComposer); the decision never replaces the first answer, it is shown beside it, labelled.
//
//  It runs in the BACKGROUND after the first answer is shown (the person keeps working), in steps that report their status
//  (AnswerCheck.Status), and resumes from the kept part replies (CasePartReplies) after a stop.
//
//  Owner decision 2026-12-12: on Highest Precision a TEXT-ONLY reading runs as well — the documents' own text without the AI
//  page readings the other readings see — so readings with different inputs are compared; where any differs, the decision
//  gets all three.
//
//  When it runs (PrecisionChecks.level):
//  • full (Highest Precision): every answer.
//  • standard: only a RISKY answer — the AI found no statement, its conclusion was withheld, statements were dropped, the
//    answer's own statements conflict (owner 2026-12-04; not a picture conflict about a cited document), the question compares or adds figures, or the second look corrected it.
//

import Foundation

public nonisolated enum AnswerCheck {

    // MARK: - Status (shown under the answer and in the activity list)

    public enum Outcome: String, Sendable, Equatable, Codable {
        /// The second reading gives the same answer.
        case agrees
        /// The readings differed; the AI decision gave an answer that passed the checks.
        case decided
        /// The readings differed and no decision passed the checks: both are to be checked by the person.
        case differs
        /// The check could not finish (a reading failed or was refused).
        case failed
    }

    public enum Step: Sendable, Equatable {
        case queued(reason: String)
        case secondReading
        case comparing
        case deciding
        case finished(Outcome, summary: String, decided: String?)
    }

    /// One answer's check, as the person sees it.
    public struct Status: Sendable, Equatable {
        public let answerID: UUID
        /// The case asked in (nil for a check read back from the ledger).
        public let caseID: UUID?
        public let question: String
        public var step: Step
        public var level: PrecisionChecks.Level
        public var reason: String
        public var startedAt: Date
        public init(answerID: UUID, caseID: UUID?, question: String, step: Step, level: PrecisionChecks.Level, reason: String, startedAt: Date = Date()) {
            self.answerID = answerID; self.caseID = caseID; self.question = question; self.step = step; self.level = level
            self.reason = reason; self.startedAt = startedAt
        }
        /// The one line shown under the answer.
        public var line: String {
            switch step {
            case .queued: return "Second AI check: waiting to start (\(reason))."
            case .secondReading: return "Second AI check: a separate AI reading of the case is under way (\(reason))…"
            case .comparing: return "Second AI check: comparing the two readings…"
            case .deciding: return "Second AI check: the readings differ — an AI is deciding from the documents…"
            case .finished(let o, let summary, _):
                switch o {
                case .agrees: return "Second AI check: an independent second reading agrees. \(summary)"
                case .decided: return "Second AI check: the two readings differed; an AI decided from the documents (checked against every quote). \(summary)"
                case .differs: return "Second AI check: the two readings differ and no decision checked out — check both against the sources. \(summary)"
                case .failed: return "Second AI check: could not finish (\(summary))."
                }
            }
        }
        /// Steps done of the most this check can take (second reading, compare, decide).
        public var progress: (done: Int, total: Int) {
            switch step {
            case .queued: return (0, 3)
            case .secondReading: return (0, 3)
            case .comparing: return (1, 3)
            case .deciding: return (2, 3)
            case .finished: return (3, 3)
            }
        }
        public var isFinished: Bool { if case .finished = step { return true }; return false }
        /// A finished check read back from the ledger (v223).
        public init(record: AnswerCheckRecord, question: String) {
            self.init(answerID: record.answerID, caseID: nil, question: question,
                      step: .finished(record.outcome, summary: record.summary, decided: record.decidedBody),
                      level: record.level, reason: record.reason, startedAt: record.createdAt)
        }
    }

    // MARK: - When it runs

    /// What the first answer looked like, for the standard level's risk rule.
    public struct FirstAnswer: Sendable {
        public var notStated: Bool
        public var conclusionWithheld: Bool
        public var droppedStatements: Bool
        public var conflicts: Bool
        public var secondLookCorrected: Bool
        public init(notStated: Bool = false, conclusionWithheld: Bool = false, droppedStatements: Bool = false,
                    conflicts: Bool = false, secondLookCorrected: Bool = false) {
            self.notStated = notStated; self.conclusionWithheld = conclusionWithheld; self.droppedStatements = droppedStatements
            self.conflicts = conflicts; self.secondLookCorrected = secondLookCorrected
        }
        /// Read from the answer as shown. `ownConflicts`: whether the conflicts belong to THIS answer (its own statements
        /// disagree, or the AI recorded a conflict while answering) — nil = any conflict the answer shows.
        /// Cost (owner 2026-12-04, FAIR12-LIVE): the answer also shows the case picture's conflicts about every document it
        /// cites; counting those fired the check on 63 of 106 live answers whatever the question. Only the answer's own
        /// conflicts make it risky.
        public init(shown: VerifiedAnswer, notStated: Bool, ownConflicts: Bool? = nil) {
            let b = shown.body
            self.init(notStated: notStated,
                      conclusionWithheld: b.contains("(The AI's conclusion is not shown") || b.contains(VerifiedAnswerComposer.uncheckedConclusionLabel),
                      droppedStatements: b.range(of: #"\d+ statements? the AI proposed did not check out"#, options: .regularExpression) != nil,
                      conflicts: ownConflicts ?? !shown.contradictions.isEmpty,
                      secondLookCorrected: b.contains("Corrections from the second look"))
        }
    }

    /// The question compares, adds or matches figures (a risky question at the standard level).
    /// Deep-dive fix (2026-12-02): "left" ("who left the company") and "how many" ("how many times") are not figure questions.
    static let comparesFigures = #"(?i)\b(total|in all|altogether|add(?:s|ed)?\s+up|sum|combined|match(?:es)?|agree|compare[sd]?|differ|equal|short(?:fall)?|less than|more than|exceed|net|kept|balance|how much)\b"#

    /// Why this answer gets the second check, or nil (no check). Full: always ("Highest Precision"). Standard: the first risk.
    public static func reason(level: PrecisionChecks.Level, question: String, first: FirstAnswer) -> String? {
        if level == .full { return "Highest Precision checks every answer" }
        if first.notStated { return "the first reading found no statement" }
        if first.conclusionWithheld { return "the first conclusion was withheld" }
        if first.conflicts { return "the answer carries a conflict" }
        if first.secondLookCorrected { return "the second look corrected the first reading" }
        if first.droppedStatements { return "statements of the first reading did not check out" }
        if question.range(of: comparesFigures, options: .regularExpression) != nil { return "the question compares figures" }
        return nil
    }

    // MARK: - The tasks (question-specific notes; the case prefix is unchanged, so the provider's cache holds)

    /// The second reader's note: a fresh reading, never shown the first answer. Its own wording also gives the second
    /// reading its own kept part replies (a retry resumes it; it never reuses the first reading's).
    public static let secondReadingNote = """
    Independent second reading: answer this question afresh from the documents, as if no one had answered it before. \
    Read every relevant document again yourself; check every date, amount and name against its document; work out sums and \
    relative dates with the app's tools. Do not rely on the case briefing's summaries where a document says otherwise.
    """

    /// The decider's note: both checked readings, and what to do with them.
    public static func decisionNote(first: String, second: String) -> String {
        """
        Decision between two independent readings of this question. Each reading below was already checked against its quotes; \
        they give different answers. Decide from the documents which is right — the first, the second, parts of both, or neither — \
        using the rest of each document and what the question asks. Then answer the question yourself in the usual reply format \
        (claims with exact quotes, a conclusion), and add "decision": "first" | "second" | "both" | "neither" and "why": one \
        sentence. Never copy a claim from a reading without its quote; never record what the documents do not state.
        First reading: \(String(first.prefix(2_500)))
        Second reading: \(String(second.prefix(2_500)))
        """
    }

    /// Owner decision 2026-12-12 — on Highest Precision a further reading with DIFFERENT input: the documents' own text only,
    /// without the AI's page readings (the text the AI read from page pictures). The second reading sees the case with those
    /// page readings attached; this one does not, so the comparison sets readings of different inputs against each other. Its
    /// own wording gives it its own kept part replies.
    public static let textOnlyReadingNote = """
    Text-only reading: answer this question afresh from the documents' own text only, as if no one had answered it before. \
    This copy of the case carries no AI page readings (no text read from page pictures); rely only on what each document's \
    own text states. Check every date, amount and name against its document; work out sums and relative dates with the \
    app's tools. Do not rely on the case briefing's summaries where a document says otherwise.
    """

    /// The decider's note with the text-only reading as a third (Highest Precision). nil text-only: the two-reading note.
    public static func decisionNote(first: String, second: String, textOnly: String?) -> String {
        guard let textOnly else { return decisionNote(first: first, second: second) }
        return """
        Decision between three readings of this question. Each reading below was already checked against its quotes; they do \
        not all give the same answer. The third was read from the documents' own text only, without the AI page readings (text \
        read from page pictures) the first two had. Decide from the documents which is right — the first, the second, the third, \
        parts of several, or none — using the rest of each document and what the question asks; where a page reading and the \
        document's own text differ, say which one the document's page supports. Then answer the question yourself in the usual \
        reply format (claims with exact quotes, a conclusion), and add "decision": "first" | "second" | "third" | "several" | \
        "neither" and "why": one sentence. Never copy a claim from a reading without its quote; never record what the documents \
        do not state.
        First reading: \(String(first.prefix(2_500)))
        Second reading: \(String(second.prefix(2_500)))
        Third reading (documents' own text only): \(String(textOnly.prefix(2_500)))
        """
    }

    /// The summary's sentence about the text-only reading (Highest Precision), from its comparison with the first answer.
    public static func textOnlySummary(_ result: TextOnlyResult) -> String {
        switch result {
        case .agrees:
            return " The text-only reading (the documents' own text, without page readings) agrees too."
        case .differs(let note):
            let n = note.replacingOccurrences(of: "The second reading", with: "The text-only reading")
            return " The text-only reading (the documents' own text, without page readings) differs: \(n)"
        case .failed(let why):
            return " The text-only reading could not finish (\(why))."
        case .notNeeded:
            return " No separate text-only reading: no page of the case had been read from its picture, so the second reading already had the documents' own text only."
        }
    }

    /// How the text-only reading ended.
    public enum TextOnlyResult: Sendable, Equatable {
        case agrees
        case differs(note: String)
        case failed(String)
        /// No document carried a page reading: the second reading's input was already the documents' own text.
        case notNeeded
    }

    /// The decider's choice in its reply, if it gave one.
    public static func decision(in reply: String) -> String? {
        // The JSON object of the reply (a reply may carry text or fences around it).
        guard let open = reply.firstIndex(of: "{"), let close = reply.lastIndex(of: "}"), open < close,
              let o = (try? JSONSerialization.jsonObject(with: Data(reply[open...close].utf8))) as? [String: Any],
              let d = o["decision"] as? String else { return nil }
        let k = d.lowercased().trimmingCharacters(in: .whitespaces)
        return ["first", "second", "third", "both", "several", "neither"].contains(k) ? k : nil
    }

    // MARK: - Comparing two checked readings (mechanical: values and yes/no, never meaning)

    public enum Reading: Sendable {
        case answered(VerifiedAnswer)
        case notStated
        case none
    }

    /// Whether the two readings agree, and a short note. Two answers agree when neither says yes where the other says no,
    /// and every date and amount of each one's lead (conclusion, else its statements) appears somewhere in the other's shown
    /// answer (its statements, quotes or the app's arithmetic). Two "the documents don't say" agree. Anything else differs.
    public static func compare(_ first: Reading, _ second: Reading, question: String = "") -> (agree: Bool, note: String) {
        switch (first, second) {
        case (.notStated, .notStated): return (true, "Both readings found no statement of the answer.")
        case (.answered, .notStated): return (false, "The second reading found no statement of the answer.")
        case (.notStated, .answered): return (false, "The second reading found an answer the first did not.")
        case (.answered(let a), .answered(let b)):
            let la = lead(a), lb = lead(b)
            if let x = polarity(la), let y = polarity(lb), x != y { return (false, "One reading says yes, the other no.") }
            // Deep-dive fix (2026-12-02): a who-question answered with different people is a difference (no figure to compare).
            if EvidenceOnTarget.asked(question).contains(.person) {
                func surnames(_ t: String) -> Set<String> {
                    Set(VerifiedAnswerComposer.names(in: t).map { NameParts.parse($0).surnameKey }.filter { !$0.isEmpty })
                }
                let x = surnames(la), y = surnames(lb)
                if !x.isEmpty, !y.isEmpty, x.isDisjoint(with: y) { return (false, "The readings name different people.") }
            }
            // fair11 (stoddard q3/q4, 4x q2): a total or gap the app computed is not a reading — the two readings only differ
            // when a figure one of them READ is missing from the other.
            let missingInB = missingValues(of: la, in: b.body, computed: arithmetic(a.body))
            let missingInA = missingValues(of: lb, in: a.body, computed: arithmetic(b.body))
            if missingInB.isEmpty && missingInA.isEmpty { return (true, "Both readings give the same dates and amounts.") }
            let shown = (missingInB + missingInA).prefix(3).joined(separator: ", ")
            return (false, "The readings differ on \(shown).")
        default: return (false, "A reading did not finish.")
        }
    }

    /// The part of an answer that answers: its conclusion when shown, else its statements.
    /// Deep-dive fix (2026-12-02): the conclusion line wherever it starts a line — a warning or "stopped early" note may come
    /// first (exactly the risky answers the check is for).
    static func lead(_ a: VerifiedAnswer) -> String {
        let label = VerifiedAnswerComposer.conclusionLabel
        var from = a.body.startIndex
        while let r = a.body.range(of: label, range: from..<a.body.endIndex) {
            if r.lowerBound == a.body.startIndex || a.body[a.body.index(before: r.lowerBound)] == "\n" {
                return String(a.body[r.upperBound...].prefix { $0 != "\n" })
            }
            from = r.upperBound
        }
        return a.answerText ?? a.body
    }

    static func polarity(_ text: String) -> Bool? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t.hasPrefix("yes") { return true }
        if t.hasPrefix("no ") || t.hasPrefix("no,") || t.hasPrefix("no —") || t.hasPrefix("no.") || t.hasPrefix("no -") || t == "no" { return false }
        return nil
    }

    /// The results the app's arithmetic lines of an answer show (after "="/"differ by"/"kept"…), "" when it has none.
    static func arithmetic(_ body: String) -> String {
        guard let r = body.range(of: VerifiedAnswerComposer.arithmeticLabel) else { return "" }
        let rest = body[r.upperBound...]
        let end = rest.range(of: "\n\n")?.lowerBound ?? rest.endIndex
        let section = String(rest[..<end]) as NSString
        // Only the results: the figure after "=", "differ by", "kept", "left", "is". The inputs are read figures and stay checked.
        // Deep-dive fix (2026-12-02): whole words only ("this", "analysis" are not "is"), an optional currency code before the
        // figure ("= USD 127,196"), and no "money in/out" (those are read figures, which stay checked).
        guard let re = try? NSRegularExpression(pattern: #"(?i)(?:=|\bdiffer by\b|\bkept\b|\bleft\b|\bis\b)\s*(?-i:[A-Z]{3}\s+)?([^\s;,()]*\d[\d,.]*(?:\s*(?:million|billion|thousand|lakh|crore))?)"#) else { return "" }
        return re.matches(in: section as String, range: NSRange(location: 0, length: section.length))
            .map { section.substring(with: $0.range(at: 1)) }.joined(separator: " ")
    }

    /// The dates and amounts of `text` that `other` does not hold (as values, any writing). Values in `computed` (the
    /// text's own answer's app arithmetic) are the app's results, not a reading, and never count as missing.
    static func missingValues(of text: String, in other: String, computed: String = "") -> [String] {
        let v = VerifiedAnswerComposer.values(in: text, role: .claim), o = VerifiedAnswerComposer.values(in: other + "\n" + computed)
        var out: [String] = []
        for d in v.dates where !o.dates.contains(where: { od in d.matches(od) { y in od.year == y || od.year == nil } }) {
            out.append([d.year.map(String.init), String(format: "%02d", d.month), d.day.map { String(format: "%02d", $0) }].compactMap { $0 }.joined(separator: "-"))
        }
        out.sort()
        let held = o.money.union(o.numbers)
        // Sorted: the note reads the same on every run.
        for m in v.money.union(v.numbers.filter { $0 >= 100 && !($0 == $0.rounded() && (1900...2100).contains(Int($0))) }).sorted()
            where !held.contains(where: { abs($0 - m) < 0.005 }) {
            out.append(m == m.rounded() ? String(Int(m)) : String(format: "%.2f", m))
        }
        return out
    }
}
