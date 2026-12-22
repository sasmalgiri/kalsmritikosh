//
//  MachineReadingRiskTests.swift
//  KalsmritikoshTests
//
//  Release list A3 (owner 2026-12-21): risk-based review of machine readings. A reading needs a person when it is risky;
//  otherwise it is used at once, labelled "Machine read, not checked". A picture counts as safe only when the online AI
//  judged it PRINTED (Apple's recogniser cannot tell handwriting from print); a case can check every machine reading.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("A3 risk-based review of machine readings", .serialized)
struct MachineReadingRiskTests {

    typealias T = TranscriptionReviewTests

    // MARK: The rule

    @Test("The rule: a printed picture or a confident recording in a known language is usable; every risk is a reason")
    func rules() {
        func reasons(_ i: MachineReadingRisk.Inputs) -> [MachineReadingRisk.Reason] { MachineReadingRisk.assess(i).reasons }
        #expect(reasons(.init(method: "ocr", pageKind: .printed)).isEmpty)
        #expect(reasons(.init(method: "vision", pageKind: .printed)).isEmpty)
        #expect(reasons(.init(method: "ocr", pageKind: .handwritten)) == [.handwritten])
        #expect(reasons(.init(method: "ocr", pageKind: .mixed)) == [.mixedHandwriting])
        #expect(reasons(.init(method: "ocr", pageKind: .unsure)) == [.kindUnsure])
        #expect(reasons(.init(method: "ocr")) == [.notClassified], "no Online: a picture stays to check")
        var speech = MachineReadingRisk.Inputs(method: "asr")
        #expect(reasons(speech) == [.lowSpeechConfidence], "not measured is not confident")
        speech.speechConfidence = 0.9; speech.speechLanguageKnown = true
        #expect(reasons(speech).isEmpty)
        speech.speechConfidence = 0.74
        #expect(reasons(speech) == [.lowSpeechConfidence])
        speech.speechConfidence = 0.9; speech.speechLanguageKnown = false
        #expect(reasons(speech) == [.speechLanguageUnknown])
        #expect(reasons(.init(method: "ai")) == [.otherReading], "an AI's transcription is always checked")
        var all = MachineReadingRisk.Inputs(method: "ocr", pageKind: .printed)
        all.strict = true; all.usedInFinding = true; all.uncertainMarks = true; all.languageSuspect = true; all.textLayerDisagrees = true
        #expect(reasons(all) == [.strictCase, .usedInFinding, .uncertainMarks, .wrongLanguage, .textLayerDisagrees])
        #expect(MachineReadingRisk.assess(all).needsPerson && !MachineReadingRisk.Assessment.usable.needsPerson)
    }

    @Test("The AI's reply: one line per label; an unknown or double answer is unsure; an unanswered label is left out")
    func parse() {
        let labels = ["page 1", "page 2", "page 3", "page 4", "page 5"]
        let reply = """
        page 1: printed
        **page 2**: Handwritten.
        - page 3: mixed (a form filled in by hand)
        page 4: printed or handwritten
        page 9: printed
        """
        let kinds = MachineReadingRisk.parseKinds(reply, labels: labels)
        #expect(kinds == ["page 1": .printed, "page 2": .handwritten, "page 3": .mixed, "page 4": .unsure])
        #expect(MachineReadingRisk.parseKinds("I cannot tell.", labels: labels).isEmpty)
        #expect(MachineReadingRisk.parseKinds("page 1: a typed letter", labels: labels) == ["page 1": .unsure])
    }

    // MARK: The ledger

    @Test("A printed OCR page is case text at once, labelled; handwritten, unjudged, marked or strict — withheld")
    func resolverApplies() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "Cover note\n\nReceived 12,950.00 from R. Sen",
                                       blocks: [("Cover note", "native", 1), ("Received 12,950.00 from R. Sen", "ocr", 2)])
        let risk = MachineReadingRiskRepository(database: r.db)
        #expect(try await risk.pagesToJudge(objectID: scan.object, sourceVersionID: scan.version) == [2])
        #expect(!(try await T.caseText(r, caseID, scan)).contains("12,950.00"), "not judged: withheld")

        try await risk.recordKind(sourceVersionID: scan.version, partKey: scan.object.uuidString, page: 2, kind: .printed,
                                  model: "test-model", imageSHA256: T.hex("page 2"))
        #expect(try await risk.pagesToJudge(objectID: scan.object, sourceVersionID: scan.version).isEmpty)
        let printed = try await T.caseText(r, caseID, scan)
        #expect(printed.contains("Cover note") && printed.contains("12,950.00"))
        #expect(printed.contains(MachineReadingRisk.uncheckedLabel))

        try await risk.setChecksEveryReading(caseID: caseID, true, actor: "Ada")
        #expect(try await risk.checksEveryReading(caseID: caseID))
        #expect(!(try await T.caseText(r, caseID, scan)).contains("12,950.00"), "the case checks every reading")
        try await risk.setChecksEveryReading(caseID: caseID, false, actor: "Ada")
        #expect(try await T.caseText(r, caseID, scan).contains("12,950.00"))

        // The newest judgement speaks: handwritten after printed withholds the page again.
        try await risk.recordKind(sourceVersionID: scan.version, partKey: scan.object.uuidString, page: 2, kind: .handwritten,
                                  model: "test-model", imageSHA256: T.hex("page 2"), at: Date().addingTimeInterval(1))
        #expect(!(try await T.caseText(r, caseID, scan)).contains("12,950.00"))
    }

    @Test("A printed page whose reading marks what it could not read still waits for a person")
    func uncertainMarks() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Paid [illegible] to the agent", "ocr", 1)])
        let risk = MachineReadingRiskRepository(database: r.db)
        try await risk.recordKind(sourceVersionID: scan.version, partKey: scan.object.uuidString, page: 1, kind: .printed,
                                  model: "test-model", imageSHA256: T.hex("p1"))
        let a = try await risk.assess(caseID: caseID, objectID: scan.object, sourceVersionID: scan.version, span: .page(1),
                                      text: "Paid [illegible] to the agent", method: "ocr")
        #expect(a.reasons == [.uncertainMarks])
        #expect(!(try await T.caseText(r, caseID, scan)).contains("agent"))
    }

    @Test("A PDF page whose own text layer is broken waits for a person even when the AI judged it printed (A6 finding)")
    func brokenTextLayer() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await T.makeDoc(r.db, content: "", blocks: [("Statement S-77829 विवरण", "ocr", 1), ("garbled layer", "native", 1)])
        try await r.db.exec("""
            UPDATE evidence_blocks SET attributes = '{"readingRole":"brokenTextLayer"}' WHERE raw_text = 'garbled layer';
            """, [])
        let risk = MachineReadingRiskRepository(database: r.db)
        try await risk.recordKind(sourceVersionID: doc.version, partKey: doc.object.uuidString, page: 1, kind: .printed,
                                  model: "test-model", imageSHA256: T.hex("p1"))
        let a = try await risk.assess(caseID: caseID, objectID: doc.object, sourceVersionID: doc.version, span: .page(1),
                                      text: "Statement S-77829 विवरण", method: nil)
        #expect(a.reasons == [.textLayerDisagrees], "\(a.reasons)")
        #expect(!(try await T.caseText(r, caseID, doc)).contains("S-77829"))
    }

    @Test("The judgements and the case rule are fixed once written; the rule is not deleted outside an erasure")
    func appendOnly() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let risk = MachineReadingRiskRepository(database: r.db)
        try await risk.recordKind(sourceVersionID: UUID(), partKey: "", page: 1, kind: .printed, model: "m", imageSHA256: T.hex("x"))
        try await risk.setChecksEveryReading(caseID: caseID, true, actor: "Ada")
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE machine_reading_kinds SET kind = 'handwritten';", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE case_reading_policies SET check_every_reading = 0;", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM case_reading_policies;", []) }
        await #expect(throws: (any Error).self) {
            try await r.db.exec("INSERT INTO machine_reading_kinds (id, source_version_id, part_key, page, kind, model, image_sha256, created_at) VALUES (?,?,'',1,'typed','m',?,0);",
                                [.uuid(UUID()), .uuid(UUID()), .text(T.hex("y"))])
        }
        #expect(try await risk.checksEveryReading(caseID: caseID))
    }
}
