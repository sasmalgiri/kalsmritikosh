//
//  MachineReadingRiskTests.swift
//  KalsmritikoshTests
//
//  Release list A3 (owner 2026-12-21): risk-based review of machine readings. A reading needs a person when it is risky;
//  otherwise it is used at once, labelled "Machine read, not checked". A picture counts as safe only when the online AI
//  judged it PRINTED (Apple's recogniser cannot tell handwriting from print) and — A4 (2026-12-22) — found the Mac's reading
//  of it good; a case can check every machine reading.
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
        func page(_ k: MachineReadingRisk.PageKind, _ v: MachineReadingRisk.ReadingVerdict? = .good, method: String = "ocr") -> MachineReadingRisk.Inputs {
            var i = MachineReadingRisk.Inputs(method: method, pageKind: k); i.readingVerdict = v; return i
        }
        #expect(reasons(page(.printed)).isEmpty)
        #expect(reasons(page(.printed, method: "vision")).isEmpty)
        #expect(reasons(page(.handwritten)) == [.handwritten])
        #expect(reasons(page(.mixed)) == [.mixedHandwriting])
        #expect(reasons(page(.unsure)) == [.kindUnsure])
        // A4: printed is not enough — the AI must also have found the Mac's reading good.
        #expect(reasons(page(.printed, nil)) == [.readingNotChecked])
        #expect(reasons(page(.printed, .garbled)) == [.aiFoundGarbled])
        #expect(reasons(page(.printed, .wrongLanguage)) == [.aiFoundWrongLanguage])
        #expect(reasons(page(.printed, .unsure)) == [.aiReadingUnsure])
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
        var all = page(.printed)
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

    @Test("A4 reply: kind and reading verdict on one line; 'wrong-language' is not mistaken for a kind; no verdict → not checked")
    func parseVerdicts() {
        let labels = ["page 1", "page 2", "page 3", "page 4", "page 5"]
        let reply = """
        page 1: printed; reading: good
        page 2: printed; reading: garbled
        **page 3**: printed; reading: wrong-language
        page 4: handwritten; reading: unsure
        page 5: printed
        """
        #expect(MachineReadingRisk.parseKinds(reply, labels: labels)
                == ["page 1": .printed, "page 2": .printed, "page 3": .printed, "page 4": .handwritten, "page 5": .printed])
        #expect(MachineReadingRisk.parseVerdicts(reply, labels: labels)
                == ["page 1": .good, "page 2": .garbled, "page 3": .wrongLanguage, "page 4": .unsure])
        #expect(MachineReadingRisk.parseVerdicts("page 1: printed; reading: fine", labels: labels) == ["page 1": .unsure])
    }

    /// Records the AI's judgement of a page: its kind and, unless nil, its verdict on the Mac's reading.
    static func judge(_ risk: MachineReadingRiskRepository, _ d: T.Doc, page: Int, _ kind: MachineReadingRisk.PageKind,
                      _ verdict: MachineReadingRisk.ReadingVerdict? = .good, at when: Date = Date()) async throws {
        try await risk.recordKind(sourceVersionID: d.version, partKey: d.object.uuidString, page: page, kind: kind,
                                  model: "test-model", imageSHA256: T.hex("page \(page)"), at: when)
        if let verdict {
            try await risk.recordCheck(sourceVersionID: d.version, partKey: d.object.uuidString, page: page, verdict: verdict,
                                       model: "test-model", imageSHA256: T.hex("page \(page)"), readingSHA256: T.hex("reading \(page)"), at: when)
        }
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

        // Printed, but its reading not checked (a v240-only judgement): still withheld, and asked again.
        try await Self.judge(risk, scan, page: 2, .printed, nil)
        #expect(try await risk.pagesToJudge(objectID: scan.object, sourceVersionID: scan.version) == [2])
        #expect(!(try await T.caseText(r, caseID, scan)).contains("12,950.00"), "reading not checked: withheld")
        try await Self.judge(risk, scan, page: 2, .printed, .good)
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

    @Test("A4: a printed page whose reading the AI found garbled or in the wrong language is withheld and read again by the AI")
    func aiCheckOfTheReading() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", sourceType: "png",
                                       blocks: [("Rece1ved l2,9S0 frorn R Sen", "ocr", 1), ("Invoice INV-2209", "ocr", 2), ("Signed A. Roy", "ocr", 3)])
        let risk = MachineReadingRiskRepository(database: r.db)
        #expect(try await risk.macReading(objectID: scan.object, page: 1) == "Rece1ved l2,9S0 frorn R Sen")
        try await Self.judge(risk, scan, page: 1, .printed, .garbled)
        try await Self.judge(risk, scan, page: 2, .printed, .good)
        try await Self.judge(risk, scan, page: 3, .mixed, .good)
        let a = try await risk.assess(caseID: caseID, objectID: scan.object, sourceVersionID: scan.version, span: .page(1),
                                      text: "Rece1ved l2,9S0 frorn R Sen", method: "ocr")
        #expect(a.reasons == [.aiFoundGarbled])
        let text = try await T.caseText(r, caseID, scan)
        #expect(text.contains("INV-2209") && !text.contains("frorn") && !text.contains("A. Roy"))
        #expect(try await risk.pagesForSecondReading(sourceVersionID: scan.version) == [1, 3], "garbled and mixed: the AI reads them too")
        // A later good verdict (the reading judged again) speaks.
        try await Self.judge(risk, scan, page: 1, .printed, .good, at: Date().addingTimeInterval(1))
        #expect(try await T.caseText(r, caseID, scan).contains("frorn"))
        #expect(!ScanReadingReviewModel.reasonText(.aiFoundGarbled).isEmpty)
    }

    @Test("Subject cases: a photo whose only text waits for a check stays in the reading as a marker (never its words); a refusal names it")
    func waitingFileIsNamed() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let photo = try await T.makeDoc(r.db, content: "", sourceType: "jpg", blocks: [("Sender: P. Hendry, 14 Dock Road", "ocr", 1)])
        let docs = try await AppState.caseReadableDocuments(caseID: caseID, versions: [photo.version], objects: r.objects,
                                                           resolver: r.resolver, review: r.review)
        let doc = try #require(docs.first { $0.objectID == photo.object }, "the waiting photo is still one of the case's documents")
        #expect(doc.text == CaseReader.awaitingCheckText(fileName: doc.fileName) && !doc.text.contains("Hendry"))
        // Two waiting files are two documents, not one sent twice (the case reading sends exact duplicates once).
        #expect(CaseReader.awaitingCheckText(fileName: "a.m4a") != CaseReader.awaitingCheckText(fileName: "b.mp4"))
        let named = CaseReader.filesAwaitingCheck(docs)
        #expect(named.count == 1)
        let refusal = VerifiedAnswer(body: "", answerText: "The case's documents don't say.", intentKind: VerifiedAnswerComposer.notStatedKind,
                                     citations: [], confidence: .zero, refused: true,
                                     refusalReason: "No statement in the case's documents answers the question.", source: .experts, answerState: .notFound)
        let said = CaseReader.awaitingCheck(refusal, files: ["courier-receipt.jpg", "note.png"])
        #expect(said.refusalReason?.contains("2 files (courier-receipt.jpg, note.png) are waiting for your check") == true)
        #expect(said.refusalReason?.hasPrefix("No statement in the case's documents answers the question.") == true)
        // An answer is unchanged; a judged-good printed photo is read again.
        let answered = VerifiedAnswer(body: "The sender is P. Hendry.", answerText: "P. Hendry", intentKind: "fact", citations: [],
                                      confidence: .zero, refused: false, refusalReason: nil, source: .experts, answerState: .notFound)
        #expect(CaseReader.awaitingCheck(answered, files: ["x.jpg"]).body == answered.body)
        try await Self.judge(Self.risk(r), photo, page: 1, .printed)
        #expect(try await T.caseText(r, caseID, photo).contains("Hendry"))
    }

    static func risk(_ r: T.Rig) -> MachineReadingRiskRepository { MachineReadingRiskRepository(database: r.db) }

    @Test("A printed page whose reading marks what it could not read still waits for a person")
    func uncertainMarks() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Paid [illegible] to the agent", "ocr", 1)])
        let risk = MachineReadingRiskRepository(database: r.db)
        try await Self.judge(risk, scan, page: 1, .printed)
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
        try await Self.judge(risk, doc, page: 1, .printed)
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
        try await risk.recordCheck(sourceVersionID: UUID(), partKey: "", page: 1, verdict: .good, model: "m", imageSHA256: T.hex("x"), readingSHA256: T.hex("r"))
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE machine_reading_checks SET verdict = 'garbled';", []) }
        await #expect(throws: (any Error).self) {
            try await r.db.exec("INSERT INTO machine_reading_checks (id, source_version_id, part_key, page, verdict, model, image_sha256, reading_sha256, created_at) VALUES (?,?,'',1,'fine','m',?,?,0);",
                                [.uuid(UUID()), .uuid(UUID()), .text(T.hex("y")), .text(T.hex("z"))])
        }
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE case_reading_policies SET check_every_reading = 0;", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM case_reading_policies;", []) }
        await #expect(throws: (any Error).self) {
            try await r.db.exec("INSERT INTO machine_reading_kinds (id, source_version_id, part_key, page, kind, model, image_sha256, created_at) VALUES (?,?,'',1,'typed','m',?,0);",
                                [.uuid(UUID()), .uuid(UUID()), .text(T.hex("y"))])
        }
        #expect(try await risk.checksEveryReading(caseID: caseID))
    }
}
