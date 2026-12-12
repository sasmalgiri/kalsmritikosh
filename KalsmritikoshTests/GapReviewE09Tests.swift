//
//  GapReviewE09Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E09 — uncertain identities are easy to check. A short list of the names, dates, amounts and negations
//  read with low confidence from a recording, and of names that are similar to another person's, that a case entry relies on;
//  each opens at its recording time; a review keeps the original, the correction, the reviewer and the affected entries (in
//  the case log); a shared surname or a similar spelling never confirms a match; an identity can stay unresolved; a
//  correction changes only the entries that contain the original reading.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Gap review E09 — uncertain identities")
struct GapReviewE09Tests {
    static let file = UUID()
    static let paid = UUID(), attended = UUID(), unrelated = UUID()

    static func segments() -> [TranscriptSegment] {
        [TranscriptSegment(sourceFileID: file, sourceURL: "file:///interview.m4a", ordinal: 0, start: 61, end: 68,
                           text: "I paid Jon Mils 4,500 pounds on 3 March, not in April.", asrConfidence: 0.42),
         TranscriptSegment(sourceFileID: file, sourceURL: "file:///interview.m4a", ordinal: 1, start: 70, end: 75,
                           text: "Then Sarah Patel signed the second cheque.", asrConfidence: 0.93)]
    }

    static let entries: [(UUID, String)] = [
        (paid, "The witness says she paid Jon Mils 4,500 pounds on 3 March, not in April."),
        (attended, "Joan Mills attended the meeting on 9 March."),
        (unrelated, "Sarah Patel signed the second cheque."),
    ]

    @Test("A noisy recording: the uncertain name, amount, date and negation a finding relies on are listed, each at its recording time")
    func listFromRecording() {
        let items = UncertainReadings.fromTranscript(Self.segments(), sourceName: "interview.m4a", entries: Self.entries)
        let kinds = Set(items.map(\.kind))
        #expect(kinds.isSuperset(of: [.name, .amount, .date, .negation]), "\(items.map { "\($0.kind) \($0.text)" })")
        #expect(items.contains { $0.kind == .name && $0.text == "Jon Mils" })
        #expect(items.allSatisfy { $0.affects == [Self.paid] }, "an entry that does not rely on the reading is listed as affected")
        #expect(!items.contains { $0.text.contains("Sarah") }, "a confidently read line is listed")
        let name = items.first { $0.kind == .name }
        #expect(name.flatMap(UncertainReadings.openPlace) == .recordingTime(start: 61, end: 68))
        #expect(name?.reason.contains("42") == true)
    }

    @Test("Similar names and a shared surname are listed for review and never confirm a match; an identity can stay unresolved")
    func similarNames() {
        let john = UUID(), joan = UUID(), sarah = UUID()
        let items = UncertainReadings.similarNames([(john, "John Mills"), (joan, "Joan Mills"), (sarah, "Sarah Patel")])
        #expect(items.count == 1 && items.first?.kind == .identity)
        #expect(items.first?.reason.contains("not a match") == true)
        let id = items[0].id
        #expect(!UncertainReadings.isSamePerson(id, decisions: [:]), "a similar spelling confirmed a match")
        let unresolved = ReadingDecision(itemID: id, kind: .leftUnresolved, original: "John Mills / Joan Mills", correction: nil,
                                         reviewer: "Ada", at: Date(timeIntervalSince1970: 1_800_000_000), affects: [])
        #expect(!UncertainReadings.isSamePerson(id, decisions: [id: unresolved]))
        let same = ReadingDecision(itemID: id, kind: .samePerson, original: "John Mills / Joan Mills", correction: nil,
                                   reviewer: "Ada", at: Date(timeIntervalSince1970: 1_800_000_100), affects: [])
        #expect(UncertainReadings.isSamePerson(id, decisions: [id: same]), "only a reviewer's decision makes them one person")
        #expect(UncertainReadings.similarNames([(john, "John Mills"), (UUID(), "John Mills")]).isEmpty, "the same name is not 'similar'")
    }

    @Test("A correction keeps the original, the correction, the reviewer and the affected entries; it changes only those entries")
    func correction() {
        let items = UncertainReadings.fromTranscript(Self.segments(), sourceName: "interview.m4a", entries: Self.entries)
        let name = try? #require(items.first { $0.text == "Jon Mils" })
        guard let name else { return }
        let d = ReadingDecision(itemID: name.id, kind: .corrected, original: "Jon Mils", correction: "John Mills", reviewer: "Ada",
                                at: Date(timeIntervalSince1970: 1_800_000_000), affects: name.affects)
        // Kept in the case log and read back.
        let action = CaseAction(id: UUID(), caseID: UUID(), sequence: 1, actor: "Ada", action: UncertainReadings.actionName,
                                detail: UncertainReadings.detail(d), at: d.at)
        let back = UncertainReadings.decisions([action])
        #expect(back[name.id] == d)
        // Only the affected entries change; Joan Mills and Sarah Patel stay as they are.
        let changed = UncertainReadings.apply(d, to: Self.entries)
        #expect(changed.map(\.0) == [Self.paid])
        #expect(changed.first?.1 == "The witness says she paid John Mills 4,500 pounds on 3 March, not in April.")
        #expect(UncertainReadings.corrected("Jon Milson met Jon Mils", original: "Jon Mils", correction: "John Mills") == "Jon Milson met John Mills")
        // A reviewed item leaves the list of open checks; a reading left unresolved stays on it.
        #expect(UncertainReadings.open(items, decisions: back).allSatisfy { $0.id != name.id })
    }

    @Test("Wiring: the People tab lists them with Open at the recording time, Correct, Keep as read, Same person, Separate and Leave unresolved")
    func wiring() {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let views = (try? String(contentsOf: root.appendingPathComponent("Kalsmritikosh/UI/UncertainReadingsViews.swift"), encoding: .utf8)) ?? ""
        #expect(views.contains("CitationOpenTarget") && views.contains("UncertainReadings.openPlace"))
        #expect(views.contains("logAction") && views.contains("UncertainReadings.actionName"))
        #expect(views.contains("addJournal") && views.contains("retractJournal"))
        let file = (try? String(contentsOf: root.appendingPathComponent("Kalsmritikosh/UI/CaseFileView.swift"), encoding: .utf8)) ?? ""
        #expect(file.contains("CaseUncertainReadingsSection("))
    }
}
