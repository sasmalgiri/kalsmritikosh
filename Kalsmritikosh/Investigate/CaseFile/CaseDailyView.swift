//
//  CaseDailyView.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 §3 — the four lines where a person starts or resumes a case, read from what the case already holds:
//    What am I trying to establish?  the case's question (its purpose, else what was reported)
//    What can I show?                the entries that cite a document, the latest one to open
//    What could change the answer?   items still missing from requests, items that arrived (with the checks they may
//                                    change — EvidenceRequestRevisit), contradictions waiting, documents not read
//    What should I do next?          the case's next step (CaseNextSteps), which opens its record
//  Pure: nothing is sent, no request is fulfilled and no finding is decided — an arrival is named, the person decides.
//

import Foundation

public nonisolated enum CaseDailyView {
    public enum Action: Sendable, Equatable {
        case openEntry(UUID)
        case openRequest(UUID)
        case openStep(CaseNextStep)
    }

    public struct Line: Sendable, Equatable {
        public let prompt: String
        public let text: String
        public let action: Action?
    }

    /// An arrival this recent (and not yet decided on) is named under "What could change the answer?".
    public static let recentArrival: TimeInterval = 14 * 86_400

    public static func lines(glance: CaseGlance?, snapshot s: CaseFileSnapshot, requests: [EvidenceRequestFile],
                             coverage: CaseCoverageReadout?, now: Date = Date()) -> [Line] {
        [establish(glance, s), show(s), change(glance, s, requests, coverage, now), next(glance)]
    }

    static func establish(_ g: CaseGlance?, _ s: CaseFileSnapshot) -> Line {
        let purpose = s.caseHeader.purpose?.trimmingCharacters(in: .whitespacesAndNewlines)
        let reported = s.profile.intake.allegationSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = g?.question ?? ((purpose?.isEmpty == false ? purpose : nil) ?? (reported?.isEmpty == false ? reported : nil))
        return Line(prompt: CaseContextText.text("daily.establish", "What am I trying to establish?"),
                    text: q ?? CaseContextText.text("daily.establish.none", "No question recorded yet — write what this case must answer."),
                    action: nil)
    }

    static func show(_ s: CaseFileSnapshot) -> Line {
        let cited = s.journal.filter { $0.evidenceRef != nil || !$0.citations.isEmpty }
        let prompt = CaseContextText.text("daily.show", "What can I show?")
        guard let latest = cited.max(by: { $0.createdAt < $1.createdAt }) else {
            return Line(prompt: prompt, text: CaseContextText.text("daily.show.none", "Nothing cited yet — add a passage from a document to the chronology."), action: nil)
        }
        let text = String(format: CaseContextText.text("daily.show.some", "Entries citing a document: %@. Latest: “%@”"), String(cited.count), latest.text)
        return Line(prompt: prompt, text: text, action: .openEntry(latest.id))
    }

    static func change(_ g: CaseGlance?, _ s: CaseFileSnapshot, _ requests: [EvidenceRequestFile], _ coverage: CaseCoverageReadout?, _ now: Date) -> Line {
        var parts: [String] = []
        var action: Action?
        for f in requests where f.request.status.isOutstanding {
            // An item that arrived recently: named against its request, with the checks it may change (never decided here).
            let recent = f.receipts.filter { $0.isActive && now.timeIntervalSince($0.linkedAt) < recentArrival }
            if !recent.isEmpty {
                let labels = recent.compactMap { r in f.items.first { $0.id == r.itemID }?.label }
                let what = labels.isEmpty ? CaseContextText.text("daily.change.document", "a document") : labels.joined(separator: "; ")
                var line = String(format: CaseContextText.text("daily.change.arrived", "Arrived for “%@”: %@ — check it and record whether the request is fulfilled"),
                                  f.request.description, what)
                let notices = EvidenceRequestRevisit.notices(f, allegations: s.allegations, hypotheses: [])
                if !notices.isEmpty { line += " (" + notices.joined(separator: " ") + ")" }
                parts.append(line)
                action = action ?? .openRequest(f.id)
            }
            let missing = f.progress.outstanding.map(\.label)
            if !missing.isEmpty {
                parts.append(String(format: CaseContextText.text("daily.change.missing", "Still missing from “%@”: %@"), f.request.description, missing.joined(separator: "; ")))
                action = action ?? .openRequest(f.id)
            }
        }
        if let g, g.contradictionsAwaiting > 0 {
            parts.append(String(format: CaseContextText.text("daily.change.contradictions", "Contradictions waiting for a decision: %@"), String(g.contradictionsAwaiting)))
        }
        if let c = coverage, !c.notRead.isEmpty {
            parts.append(String(format: CaseContextText.text("daily.change.notRead", "Documents not read: %@ — a search finds nothing in them"), String(c.notRead.count)))
        }
        let prompt = CaseContextText.text("daily.change", "What could change the answer?")
        guard !parts.isEmpty else {
            return Line(prompt: prompt, text: CaseContextText.text("daily.change.none", "Nothing recorded that could change it — note what was checked against it, even if nothing was found."), action: nil)
        }
        return Line(prompt: prompt, text: parts.joined(separator: " · "), action: action)
    }

    static func next(_ g: CaseGlance?) -> Line {
        let prompt = CaseContextText.text("daily.next", "What should I do next?")
        guard let step = g?.nextStep else {
            return Line(prompt: prompt, text: CaseContextText.text("daily.next.none", "No next step is recorded — choose what to check next."), action: nil)
        }
        let text = step.headline.map { $0 + " — " + step.text } ?? step.text
        return Line(prompt: prompt, text: text, action: .openStep(step))
    }
}
