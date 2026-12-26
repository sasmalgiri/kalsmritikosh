//
//  AccuracyE3Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E3 (FAIR7 §6 item 5, 2026-11-27): a relative date as a document writes it ("yesterday", "Friday", "today",
//  "two days ago", "last month") is resolved by the resolve_date EXACT tool against the document's own date (or a date a
//  document writes) — the result names the anchor with its weekday and the resolved day with its weekday and is the app's
//  arithmetic, so a conclusion may carry the day. FAIR7: fifa q1 ("Friday" in a release dated Tuesday 26 December 2017),
//  primetime q4 ("yesterday" in the 14 April 2016 release), brandon q5 ("Yesterday", 6 February 2025). Every [Document N]
//  line names the document's own date with its weekday. Property-style over weekdays and anchors, plus negatives.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E3 — relative dates resolved against a document's own date")
struct AccuracyE3Tests {
    typealias Day = VerifiedAnswerComposer.Day

    @Test("FAIR7 fifa, primetime, brandon: Friday before Tuesday 26 Dec 2017; yesterday of 14 Apr 2016 and of 6 Feb 2025")
    func fair7Cases() {
        #expect(CaseAgent.resolveRelative("Friday", from: Day(year: 2017, month: 12, day: 26)) == .day(Day(year: 2017, month: 12, day: 22)))
        #expect(CaseAgent.resolveRelative("on Friday", from: Day(year: 2017, month: 12, day: 26)) == .day(Day(year: 2017, month: 12, day: 22)))
        #expect(CaseAgent.resolveRelative("yesterday", from: Day(year: 2016, month: 4, day: 14)) == .day(Day(year: 2016, month: 4, day: 13)))
        #expect(CaseAgent.resolveRelative("Yesterday", from: Day(year: 2025, month: 2, day: 6)) == .day(Day(year: 2025, month: 2, day: 5)))
        #expect(CaseAgent.resolveRelative("today", from: Day(year: 2017, month: 12, day: 26)) == .day(Day(year: 2017, month: 12, day: 26)))
        #expect(CaseAgent.longDate(Day(year: 2017, month: 12, day: 26)) == "Tuesday 26 December 2017")
        #expect(CaseAgent.longDate(Day(year: 2016, month: 4, day: 13)) == "Wednesday 13 April 2016")
    }

    @Test("The tool: anchored on a document's own date, the result is an arithmetic line a conclusion may carry")
    func tool() async {
        let text = "Department of Justice\nU.S. Attorney's Office, Eastern District of New York\nTuesday, December 26, 2017\n\nTwo former soccer officials were convicted on Friday by a federal jury in Brooklyn."
        let doc = CaseReader.Document(objectID: UUID(), fileName: "fifa-2017-12-26-doj-press-release.txt", text: text)
        let agent = CaseAgentTools(documents: [doc], writesAllowed: false)
        let call = CaseAgent.Call(tool: "resolve_date", fields: ["expression": .string("Friday"), "document": .number(1)])
        let out = await agent.run([call])
        #expect(out.contains("= Friday 22 December 2017"), Comment(rawValue: out))
        #expect(out.contains("Document 1's date Tuesday 26 December 2017"), Comment(rawValue: out))
        #expect(agent.arithmetic.count == 1 && agent.arithmetic.first?.contains("Friday 22 December 2017") == true)
        // The conclusion check accepts the resolved day from the arithmetic.
        let claim = VerifiedAnswerComposer.VerifiedClaim(text: "They were convicted on Friday.", quote: "were convicted on Friday by a federal jury in Brooklyn", passage: 1)
        let p = CaseReader.passages([doc])
        #expect(VerifiedAnswerComposer.conclusionWithheld("Napout and Marin were convicted on 22 December 2017.", claims: [claim], arithmetic: agent.arithmetic, passages: p) == nil)
        #expect(VerifiedAnswerComposer.conclusionWithheld("Napout and Marin were convicted on 22 December 2017.", claims: [claim], arithmetic: [], passages: p) != nil, "without the tool the day is unbacked")
        // An explicit anchor that a document writes; one no document writes is refused.
        let given = CaseAgent.Call(tool: "resolve_date", fields: ["expression": .string("yesterday"), "date": .string("December 26, 2017")])
        #expect((await agent.run([given])).contains("= Monday 25 December 2017"))
        let foreign = CaseAgent.Call(tool: "resolve_date", fields: ["expression": .string("yesterday"), "date": .string("3 March 2001")])
        #expect((await agent.run([foreign])).contains("not a date any document of this case writes"))
        #expect(agent.arithmetic.count == 2)
        // The [Document N] line names the own date with its weekday, as a note that is not part of the text.
        let block = CaseReader.prefix([doc])[1]
        #expect(block.hasPrefix("[Document 1] file: fifa-2017-12-26-doj-press-release.txt (own date, read by the app: Tuesday 26 December 2017 — not part of the text)\n"), Comment(rawValue: String(block.prefix(200))))
        #expect(CaseReader.ownDateNote(CaseReader.Document(objectID: UUID(), fileName: "notes.txt", text: "No date here at all.")).isEmpty)
        #expect(CaseAgent.guide(write: false).contains("resolve_date"))
    }

    @Test("Generated: every weekday name against 14 anchors — strictly before, within a week, the right weekday; next is after")
    func generatedWeekdays() {
        let cal = CaseAgent.utcGregorian
        let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        for offset in 0..<14 {
            let anchor = Day(year: 2026, month: 3, day: 1 + offset)
            let base = CaseAgent.date(anchor)!
            for name in names {
                let target = CaseAgent.weekdayNames[name.lowercased()]!
                let own = cal.component(.weekday, from: base)
                switch CaseAgent.resolveRelative(name, from: anchor) {
                case .day(let d):
                    let date = CaseAgent.date(d)!
                    let back = cal.dateComponents([.day], from: date, to: base).day!
                    #expect((0...6).contains(back) && cal.component(.weekday, from: date) == target, "\(name) from \(anchor)")
                    #expect((back == 0) == (own == target), "the anchor's own weekday is that day, every other weekday is strictly before")
                default: Issue.record("\(name) from \(anchor) not resolved")
                }
                if case .day(let d) = CaseAgent.resolveRelative("last " + name, from: anchor) {
                    let back = cal.dateComponents([.day], from: CaseAgent.date(d)!, to: base).day!
                    #expect((1...7).contains(back) && cal.component(.weekday, from: CaseAgent.date(d)!) == target)
                } else { Issue.record("last \(name) from \(anchor) not resolved") }
                if case .day(let d) = CaseAgent.resolveRelative("next " + name, from: anchor) {
                    let ahead = cal.dateComponents([.day], from: base, to: CaseAgent.date(d)!).day!
                    #expect((1...7).contains(ahead) && cal.component(.weekday, from: CaseAgent.date(d)!) == target)
                } else { Issue.record("next \(name) from \(anchor) not resolved") }
            }
            for (expr, delta) in [("yesterday", -1), ("tomorrow", 1), ("the day before yesterday", -2), ("two days ago", -2), ("3 days earlier", -3),
                                  ("a week ago", -7), ("in 10 days", 10), ("five days later", 5), ("2 weeks before", -14)] {
                let expected = CaseAgent.day(cal.date(byAdding: .day, value: delta, to: base)!)
                #expect(CaseAgent.resolveRelative(expr, from: anchor) == .day(expected), "\(expr) from \(anchor)")
            }
        }
        #expect(CaseAgent.resolveRelative("last month", from: Day(year: 2018, month: 1, day: 15)) == .month(Day(year: 2017, month: 12, day: nil)))
        #expect(CaseAgent.resolveRelative("next month", from: Day(year: 2017, month: 12, day: 15)) == .month(Day(year: 2018, month: 1, day: nil)))
    }

    @Test("Negatives: the anchor's own weekday is ambiguous, a week is not a day, unknown words, no anchor, two own dates")
    func negatives() async {
        // Accuracy E8: the anchor's own weekday is that day ("sentenced Monday" in a Monday release); "last" goes a week back.
        #expect(CaseAgent.resolveRelative("Tuesday", from: Day(year: 2017, month: 12, day: 26)) == .day(Day(year: 2017, month: 12, day: 26)))
        #expect(CaseAgent.resolveRelative("Monday", from: Day(year: 2022, month: 5, day: 23)) == .day(Day(year: 2022, month: 5, day: 23)))
        #expect(CaseAgent.resolveRelative("last Monday", from: Day(year: 2022, month: 5, day: 23)) == .day(Day(year: 2022, month: 5, day: 16)))
        let monday = CaseReader.Document(objectID: UUID(), fileName: "etuk-2022-05-23-doj-press-release.txt", text: "U.S. Attorney's Office\nMay 23, 2022\n\nOjo was sentenced Monday in federal court.")
        let agentM = CaseAgentTools(documents: [monday], writesAllowed: false)
        let outM = await agentM.run([CaseAgent.Call(tool: "resolve_date", fields: ["expression": .string("Monday"), "document": .number(1)])])
        #expect(outM.contains("= Monday 23 May 2022 (the document's own day; \u{201C}last Monday\u{201D} would be Monday 16 May 2022)"), Comment(rawValue: outM))
        #expect(agentM.arithmetic == ["\u{201C}Monday\u{201D} from Document 1's date Monday 23 May 2022 = Monday 23 May 2022"])
        #expect(CaseAgent.resolveRelative("last week", from: Day(year: 2017, month: 12, day: 26)) == .ambiguous("a week, not one day — give the day the document names, or the weekday"))
        #expect(CaseAgent.resolveRelative("soon", from: Day(year: 2017, month: 12, day: 26)) == .unknown)
        #expect(CaseAgent.resolveRelative("yesterday", from: Day(year: nil, month: 12, day: 26)) == .unknown)
        let undated = CaseReader.Document(objectID: UUID(), fileName: "notes.txt", text: "Yesterday it rained.")
        let agent = CaseAgentTools(documents: [undated], writesAllowed: false)
        let out = await agent.run([CaseAgent.Call(tool: "resolve_date", fields: ["expression": .string("yesterday"), "document": .number(1)])])
        #expect(out.contains("no own full date"), Comment(rawValue: out))
        #expect(agent.arithmetic.isEmpty)
        let two = CaseReader.Document(objectID: UUID(), fileName: "a.txt", text: "Minutes\n3 March 2026 and 5 March 2026\n\nYesterday.")
        let agent2 = CaseAgentTools(documents: [two], writesAllowed: false)
        #expect((await agent2.run([CaseAgent.Call(tool: "resolve_date", fields: ["expression": .string("yesterday"), "document": .number(1)])])).contains("2 own dates"))
        #expect(CaseReader.ownDateNote(two).isEmpty, "two own dates: no note")
        #expect((await agent.run([CaseAgent.Call(tool: "resolve_date", fields: ["expression": .string("yesterday")])])).contains("give the anchor"))
    }
}
