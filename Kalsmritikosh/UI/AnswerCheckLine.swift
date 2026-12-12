//
//  AnswerCheckLine.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — the second AI check's status under an answer, live: what it is doing while it runs in the
//  background (the person keeps working), then what it found. A decided answer is shown beside the first, labelled, and
//  can be opened; it never replaces the first answer.
//

import SwiftUI

struct AnswerCheckLine: View {
    let status: AnswerCheck.Status
    @State private var showDecided = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if status.isFinished {
                    Image(systemName: icon).foregroundStyle(tint)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(AnswerCheckText.line(status))
                    .font(.caption)
                    .foregroundStyle(status.isFinished ? tint : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !status.isFinished {
                let p = status.progress
                ProgressView(value: Double(p.done), total: Double(p.total))
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 220)
                    .accessibilityLabel("Second AI check, step \(p.done + 1) of \(p.total)")
            }
            if case .finished(_, _, let decided?) = status.step {
                DisclosureGroup(isExpanded: $showDecided) {
                    Text(AnswerCheckText.decided(decided))
                        .font(.callout)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                } label: {
                    Text("Show the decided answer (AI decision, every quote checked)").font(.caption.weight(.semibold))
                }
                .accessibilityIdentifier("ask.answerCheck.decided")
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask.answerCheck")
        // Deep-dive fix (2026-12-02): a check that finishes minutes later is announced, not changed silently.
        .onChange(of: status.isFinished) { _, finished in
            if finished { AccessibilityNotification.Announcement(AnswerCheckText.line(status)).post() }
        }
    }

    private var icon: String {
        guard case .finished(let o, _, _) = status.step else { return "hourglass" }
        switch o {
        case .agrees: return "checkmark.seal"
        case .decided: return "scale.3d"
        case .differs: return "exclamationmark.triangle"
        case .failed: return "xmark.circle"
        }
    }

    private var tint: Color {
        guard case .finished(let o, _, _) = status.step else { return .secondary }
        switch o {
        case .agrees: return .green
        case .decided: return .blue
        case .differs: return .orange
        case .failed: return .secondary
        }
    }
}

// MARK: - The line in the interface language (shown, never stored)

/// The second AI check's line under an answer, in the interface language. The check's status and its summary are kept in
/// English (AnswerCheck, the v223 record); here the fixed sentences are recognised and shown translated — the figures,
/// names and an AI's failure text inside them stay as recorded; anything not recognised is shown as recorded. English is
/// exactly `status.line`.
nonisolated enum AnswerCheckText {
    static func line(_ status: AnswerCheck.Status) -> String {
        guard (L10n.overrideLanguage ?? InterfaceLanguage.running) != .en else { return status.line }
        let reason = Self.reason(status.reason)
        switch status.step {
        case .queued: return String(localized: "Second AI check: waiting to start (\(reason)).", bundle: L10n.bundle, comment: "Under an answer. The argument is why the check runs.")
        case .secondReading: return String(localized: "Second AI check: a separate AI reading of the case is under way (\(reason))…", bundle: L10n.bundle, comment: "Under an answer. The argument is why the check runs.")
        case .comparing: return String(localized: "Second AI check: comparing the two readings…", bundle: L10n.bundle, comment: "Under an answer, while the check runs.")
        case .deciding: return String(localized: "Second AI check: the readings differ — an AI is deciding from the documents…", bundle: L10n.bundle, comment: "Under an answer, while the check runs.")
        case .finished(let o, let summary, _):
            let s = Self.summary(summary)
            switch o {
            case .agrees: return String(localized: "Second AI check: an independent second reading agrees. \(s)", bundle: L10n.bundle, comment: "Under an answer. The argument is what the check found (already in the interface language).")
            case .decided: return String(localized: "Second AI check: the two readings differed; an AI decided from the documents (checked against every quote). \(s)", bundle: L10n.bundle, comment: "Under an answer. The argument is what the check found (already in the interface language).")
            case .differs: return String(localized: "Second AI check: the two readings differ and no decision checked out — check both against the sources. \(s)", bundle: L10n.bundle, comment: "Under an answer. The argument is what the check found (already in the interface language).")
            case .failed: return String(localized: "Second AI check: could not finish (\(s)).", bundle: L10n.bundle, comment: "Under an answer. The argument is why it stopped.")
            }
        }
    }

    /// The decided answer's fixed text ("The documents do not state the answer (the AI decision after two readings).").
    static func decided(_ body: String) -> String {
        guard (L10n.overrideLanguage ?? InterfaceLanguage.running) != .en else { return body }
        switch body {
        case "The documents do not state the answer (the AI decision after two readings).":
            return String(localized: "The documents do not state the answer (the AI decision after two readings).", bundle: L10n.bundle, comment: "The decided answer of the second AI check.")
        case "The documents do not state the answer (the AI decision after three readings).":
            return String(localized: "The documents do not state the answer (the AI decision after three readings).", bundle: L10n.bundle, comment: "The decided answer of the second AI check.")
        default: return body
        }
    }

    static func reason(_ r: String) -> String {
        switch r {
        case "Highest Precision checks every answer": return String(localized: "Highest Precision checks every answer", bundle: L10n.bundle, comment: "Why the second AI check runs: the plan.")
        case "the first reading found no statement": return String(localized: "the first reading found no statement", bundle: L10n.bundle, comment: "Why the second AI check runs.")
        case "the first conclusion was withheld": return String(localized: "the first conclusion was withheld", bundle: L10n.bundle, comment: "Why the second AI check runs.")
        case "the answer carries a conflict": return String(localized: "the answer carries a conflict", bundle: L10n.bundle, comment: "Why the second AI check runs.")
        case "the second look corrected the first reading": return String(localized: "the second look corrected the first reading", bundle: L10n.bundle, comment: "Why the second AI check runs.")
        case "statements of the first reading did not check out": return String(localized: "statements of the first reading did not check out", bundle: L10n.bundle, comment: "Why the second AI check runs.")
        case "the question compares figures": return String(localized: "the question compares figures", bundle: L10n.bundle, comment: "Why the second AI check runs.")
        default: return r
        }
    }

    /// Where a new sentence of the recorded summary starts (each piece is appended with a leading space).
    static let pieceStarts = [" The text-only reading", " No separate text-only reading", " The AI chose: ", " The decision: ", " The decision could not finish: "]

    static func summary(_ s: String) -> String {
        if s == "stopped" { return String(localized: "stopped", bundle: L10n.bundle, comment: "Why the second AI check could not finish: it was stopped.") }
        var pieces: [String] = []
        var rest = Substring(s)
        while !rest.isEmpty {
            let next = pieceStarts.compactMap { rest.dropFirst().range(of: $0)?.lowerBound }.min()
            let end = next ?? rest.endIndex
            pieces.append(String(rest[rest.startIndex..<end]).trimmingCharacters(in: .whitespaces))
            rest = rest[end...]
        }
        return joined(pieces.map(piece))
    }

    static func piece(_ p: String) -> String {
        if let fixed = note(p) { return fixed }
        let tail = " (the documents' own text, without page readings) "
        if p == "The text-only reading" + tail + "agrees too." {
            return String(localized: "The text-only reading (the documents' own text, without page readings) agrees too.", bundle: L10n.bundle, comment: "What the second AI check found.")
        }
        if p.hasPrefix("The text-only reading" + tail + "differs: ") {
            let n = String(p.dropFirst(("The text-only reading" + tail + "differs: ").count))
            let shown = note(n) ?? n
            return String(localized: "The text-only reading (the documents' own text, without page readings) differs: \(shown)", bundle: L10n.bundle, comment: "What the second AI check found. The argument is how it differs (already in the interface language).")
        }
        if p.hasPrefix("The text-only reading could not finish ("), p.hasSuffix(")."), p.count > 42 {
            let why = String(p.dropFirst("The text-only reading could not finish (".count).dropLast(2))
            return String(localized: "The text-only reading could not finish (\(why)).", bundle: L10n.bundle, comment: "What the second AI check found. The argument is the reason as recorded.")
        }
        if p.hasPrefix("No separate text-only reading:") {
            return String(localized: "No separate text-only reading: no page of the case had been read from its picture, so the second reading already had the documents' own text only.", bundle: L10n.bundle, comment: "What the second AI check found.")
        }
        if p.hasPrefix("The AI chose: "), p.hasSuffix(".") {
            let k = String(p.dropFirst("The AI chose: ".count).dropLast())
            return String(localized: "The AI chose: \(choice(k)).", bundle: L10n.bundle, comment: "Which reading the deciding AI chose. The argument is first, second, third, both, several or neither (already translated).")
        }
        if p == "The decision: the documents do not state the answer." {
            return String(localized: "The decision: the documents do not state the answer.", bundle: L10n.bundle, comment: "What the second AI check decided.")
        }
        if p.hasPrefix("The decision could not finish: "), p.hasSuffix(".") {
            let why = String(p.dropFirst("The decision could not finish: ".count).dropLast())
            return String(localized: "The decision could not finish: \(why).", bundle: L10n.bundle, comment: "The argument is the reason as recorded.")
        }
        return p
    }

    /// AnswerCheck.compare's notes (also with "The text-only reading" for "The second reading").
    static func note(_ n: String) -> String? {
        switch n {
        case "Both readings found no statement of the answer.": return String(localized: "Both readings found no statement of the answer.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "The second reading found no statement of the answer.": return String(localized: "The second reading found no statement of the answer.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "The text-only reading found no statement of the answer.": return String(localized: "The text-only reading found no statement of the answer.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "The second reading found an answer the first did not.": return String(localized: "The second reading found an answer the first did not.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "The text-only reading found an answer the first did not.": return String(localized: "The text-only reading found an answer the first did not.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "One reading says yes, the other no.": return String(localized: "One reading says yes, the other no.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "The readings name different people.": return String(localized: "The readings name different people.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "Both readings give the same dates and amounts.": return String(localized: "Both readings give the same dates and amounts.", bundle: L10n.bundle, comment: "What the second AI check found.")
        case "A reading did not finish.": return String(localized: "A reading did not finish.", bundle: L10n.bundle, comment: "What the second AI check found.")
        default: break
        }
        if n.hasPrefix("The readings differ on "), n.hasSuffix("."), n.count > 24 {
            let values = String(n.dropFirst("The readings differ on ".count).dropLast())
            return String(localized: "The readings differ on \(values).", bundle: L10n.bundle, comment: "What the second AI check found. The argument is the dates or amounts as the readings write them (never translated).")
        }
        return nil
    }

    static func choice(_ k: String) -> String {
        switch k {
        case "first": return String(localized: "the first reading", bundle: L10n.bundle, comment: "Which reading the deciding AI chose.")
        case "second": return String(localized: "the second reading", bundle: L10n.bundle, comment: "Which reading the deciding AI chose.")
        case "third": return String(localized: "the third reading", bundle: L10n.bundle, comment: "Which reading the deciding AI chose.")
        case "both": return String(localized: "both readings", bundle: L10n.bundle, comment: "Which reading the deciding AI chose.")
        case "several": return String(localized: "several readings", bundle: L10n.bundle, comment: "Which reading the deciding AI chose.")
        case "neither": return String(localized: "neither reading", bundle: L10n.bundle, comment: "Which reading the deciding AI chose.")
        default: return k
        }
    }

    /// Sentences one after another: a space, except after a full-width full stop (Chinese, Japanese).
    static func joined(_ parts: [String]) -> String {
        var out = ""
        for p in parts where !p.isEmpty {
            if !out.isEmpty && !out.hasSuffix("。") { out += " " }
            out += p
        }
        return out
    }
}
