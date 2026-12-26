//
//  ReaderHonestyTests.swift
//  KalsmritikoshTests
//
//  2026-12-22 (owner: "is all reader working properly with a file test, as they are falsely positive?"). The format
//  corpus (131 real files) found three import receipts saying "fully read" while the words were not there: the Hindi voice
//  note (transcribed in Latin letters), the Arabic voice note (no Arabic recogniser on this Mac: transcribed in English)
//  and a workbook whose formula results were not saved. Each now says "needs review" with its reason.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Reader honesty: no 'fully read' where the words were not read")
struct ReaderHonestyTests {

    @Test("A transcript not in its language's script is caught; the right script, Latin languages and no language are not")
    func wrongScript() {
        #expect(ReadingLanguages.writtenInAnotherScript(lines: ["mamla sankhya char char ek saat", "bhugtan kiya"], language: "hi-IN"))
        #expect(!ReadingLanguages.writtenInAnotherScript(lines: ["मामला संख्या IN-4417", "भुगतान किया"], language: "hi-IN"))
        #expect(ReadingLanguages.writtenInAnotherScript(lines: ["case number SA nine two four one"], language: "ar-SA"))
        #expect(!ReadingLanguages.writtenInAnotherScript(lines: ["Herr Müller überwies"], language: "de-DE"))
        #expect(!ReadingLanguages.writtenInAnotherScript(lines: ["anything"], language: nil))
        #expect(!ReadingLanguages.writtenInAnotherScript(lines: ["山田"], language: "ja-JP"))
    }

    static func line(_ path: String) -> IntakeBatchLine {
        IntakeBatchLine(path: path, state: "done", outcome: .received, channel: .fileImport, sourceVersionID: UUID(), intakeOutcome: nil, error: nil)
    }

    @Test("The receipt: a doubtful transcript or formulas without results put the file in 'needs review', named")
    func receipt() {
        var r = ImportVersionReading(pageCount: 1)
        #expect(ImportReceipt.classify(Self.line("/a/voice.m4a"), reading: r, active: false).outcome == .fullyRead)
        r.transcriptWrongScript = true
        let hindi = ImportReceipt.classify(Self.line("/a/voice.m4a"), reading: r, active: false)
        #expect(hindi.outcome == .needsReview && (hindi.reason ?? "").contains("not written in its language's script"))
        r = ImportVersionReading(pageCount: 1); r.transcriptLanguageUnknown = true
        #expect(ImportReceipt.classify(Self.line("/a/v.m4a"), reading: r, active: false).reason?.contains("may not be its own") == true)
        r = ImportVersionReading(); r.formulasWithoutValue = 1
        #expect(ImportReceipt.classify(Self.line("/a/b.xlsx"), reading: r, active: false).reason == "1 formula result is not saved in the file and was not read")
    }
}
