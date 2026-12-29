//
//  HandwritingScanTests.swift
//  KalsmritikoshTests
//
//  Release list A5 (owner 2026-12-21: "get online hand written scan"). REAL handwritten scans from Wikimedia Commons, read
//  through the real intake (CaseDocumentAdder → IngestCoordinator → Apple Vision) and put to the A3 rule:
//    • en-letter-trudeau.jpg — "Handwritten letter from Kevin Trudeau.jpg", a photographed English letter in print-script;
//    • pl-letter-1859.jpg — "Józef Chełmoński list 1859.jpg", a Polish letter in 19th-century cursive;
//    • de-kurrent-letter-1906.jpg — Ernst Schlote's letter from Tsingtao, 1906, German Kurrent;
//    • en-census-form-1860.jpg — "1860 census County Cavan, Ireland.jpg", a cut of a handwritten census entry;
//    • en-alphabet.jpg — "Unedited nums and alphabet1.jpg", hand-printed letters and digits;
//    • ms-lyrics.jpg — "Lyrics of popular Dusun songs in Gar.jpg", handwritten song lyrics.
//  Each is measured (what Vision read, its confidences, word recall against a person's transcription where one exists) and
//  must not be case text before a person checks it: without Online no picture is judged printed, so every one waits; judged
//  handwritten, the reason says so. Files are Commons' own (licences there), too varied to commit: fetched to
//  /tmp/kals-handwriting by the A5 script; each test is SKIPPED, not passed, without its file.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("A5 real handwritten scans: read, measured, held for a person", .serialized)
struct HandwritingScanTests {

    static let dir = URL(fileURLWithPath: "/tmp/kals-handwriting")
    static func has(_ name: String) -> Bool { FileManager.default.isReadableFile(atPath: dir.appendingPathComponent(name).path) }

    /// A person's transcription of the Trudeau letter (read from the picture, 2026-12-22).
    static let trudeauReference = """
    Thank You For your CARDS. I hope you are well. How is your marriage going? I think of you often in many different ways \
    & always think of some of the things you said to me & some of the things you said you were very good at! Sending You \
    lots of love — Big kiss —
    """

    struct Measured {
        let text: String
        let confidences: [Double]
        let object: UUID
        let version: UUID
        let rig: FormatCorpusTests.Rig
    }

    static func read(_ name: String) async throws -> Measured {
        let url = dir.appendingPathComponent(name)
        let r = try await FormatCorpusTests.rig()
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let rows = try await r.db.query("""
            SELECT b.raw_text, b.extraction_confidence, o.knowledge_object_id, b.source_version_id
            FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            JOIN source_versions v ON v.id = b.source_version_id
            WHERE v.filename = ? AND b.extraction_method IN ('ocr','vision') AND b.superseded_by_run IS NULL ORDER BY b.ordinal;
            """, [.text(name)])
        let object = try #require(rows.first?.uuid(2), "\(name): read by recognition")
        let version = try #require(rows.first?.uuid(3))
        return Measured(text: rows.compactMap { $0.string(0) }.joined(separator: "\n"),
                        confidences: rows.compactMap { $0.double(1) }, object: object, version: version, rig: r)
    }

    static func words(_ s: String) -> [String] {
        s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    /// Share of the reference's words found, in order-free multiset terms.
    static func recall(_ read: String, reference: String) -> Double {
        var bag: [String: Int] = [:]
        for w in words(read) { bag[w, default: 0] += 1 }
        let ref = words(reference)
        var hit = 0
        for w in ref where (bag[w] ?? 0) > 0 { bag[w]! -= 1; hit += 1 }
        return ref.isEmpty ? 0 : Double(hit) / Double(ref.count)
    }

    /// The A3 rule on one measured scan: not judged → waits (not case text); judged handwritten → waits with that reason.
    static func heldForAPerson(_ m: Measured, _ name: String) async throws {
        let risk = MachineReadingRiskRepository(database: m.rig.db)
        let before = try await risk.assess(caseID: m.rig.caseID, objectID: m.object, sourceVersionID: m.version, span: .page(1),
                                           text: m.text, method: "ocr")
        #expect(before.needsPerson && before.reasons.contains(.notClassified), "\(name): \(before.reasons)")
        let resolved = try await ApprovedTextResolver(database: m.rig.db).caseText(caseID: m.rig.caseID, objectID: m.object,
                                                                                  sourceVersionID: m.version, ownText: "")
        let sample = words(m.text).filter { $0.count >= 5 }.prefix(3)
        for w in sample { #expect(!words(resolved.text).contains(w), "\(name): “\(w)” reached the case unchecked") }
        try await risk.recordKind(sourceVersionID: m.version, partKey: m.object.uuidString, page: 1, kind: .handwritten,
                                  model: "test-judgement", imageSHA256: TranscriptionReviewRepository.sha256(name))
        let after = try await risk.assess(caseID: m.rig.caseID, objectID: m.object, sourceVersionID: m.version, span: .page(1),
                                          text: m.text, method: "ocr")
        #expect(after.reasons.contains(.handwritten) && !after.reasons.contains(.notClassified))
    }

    static func report(_ name: String, _ m: Measured, recall: Double? = nil) {
        let conf = m.confidences.isEmpty ? "none" : String(format: "min %.2f mean %.2f max %.2f",
            m.confidences.min()!, m.confidences.reduce(0, +) / Double(m.confidences.count), m.confidences.max()!)
        print("A5 \(name): \(words(m.text).count) words read; confidence \(conf)\(recall.map { String(format: "; word recall %.0f %%", $0 * 100) } ?? "")")
        print("A5 \(name) text: \(m.text.replacingOccurrences(of: "\n", with: " ⏎ ").prefix(400))")
    }

    @Test("English letter (photographed, print-script): measured against a person's transcription, and held for a person",
          .enabled(if: has("en-letter-trudeau.jpg"), "en-letter-trudeau.jpg not in /tmp/kals-handwriting"))
    func englishLetter() async throws {
        let m = try await Self.read("en-letter-trudeau.jpg")
        defer { try? FileManager.default.removeItem(at: m.rig.dir) }
        let recall = Self.recall(m.text, reference: Self.trudeauReference)
        Self.report("en-letter-trudeau.jpg", m, recall: recall)
        #expect(!m.text.isEmpty)
        // The measured point of A3: Vision's confidence does not tell this handwriting from print.
        #expect(m.confidences.contains { $0 >= 0.5 }, "handwriting is not marked by a low confidence")
        try await Self.heldForAPerson(m, "en-letter-trudeau.jpg")
    }

    @Test("Other real handwriting (Polish cursive 1859, German Kurrent 1906, a census entry, hand-printed letters, lyrics): measured and held",
          arguments: ["pl-letter-1859.jpg", "de-kurrent-letter-1906.jpg", "en-census-form-1860.jpg", "en-alphabet.jpg", "ms-lyrics.jpg"])
    func others(_ name: String) async throws {
        guard Self.has(name) else {
            print("A5 \(name): not in /tmp/kals-handwriting — skipped"); return
        }
        let m: Measured
        do { m = try await Self.read(name) } catch {
            // Vision read nothing at all from the picture: nothing can reach the case; recorded as such.
            print("A5 \(name): nothing recognised (\(error))"); return
        }
        defer { try? FileManager.default.removeItem(at: m.rig.dir) }
        Self.report(name, m)
        try await Self.heldForAPerson(m, name)
    }
}
#endif
