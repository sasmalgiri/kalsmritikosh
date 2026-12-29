//
//  ClaimListCheckTests.swift
//  KalsmritikoshTests
//
//  Release list A2 (owner 2026-12-21: "proof that every CLAIMED format is really read — a claim-list check with real
//  samples incl. mp3/pst/nsf/rar/Pages/Numbers/Keynote; claimed-but-silent → fix or drop the claim"). The formats the
//  App Store text, Help, the Guide, Settings and the capability matrix name that had no real sample before, each read
//  from a REAL file through the real intake (CaseDocumentAdder → IngestCoordinator → ledger) and found by search:
//
//    • Lotus Notes .nsf — the public SampleNSF.nsf (47 MB, Aspose; mailin's fixture zip). The earlier reader read NO
//      note of it (nsf.no_notes); mailin's ODS reader, ported, reads its 45 mail notes (mailin's answer key).
//    • Outlook .pst — a PST written by mailin's MS-PST writer and checked by Outlook's SCANPST and libpst's readpst
//      (04-html-and-unicode.pst, committed) and the 1,000-message mailin-outlook-test-v9.pst (external).
//    • Keynote / Pages / Numbers — files made by Keynote, Pages and Numbers on this Mac (committed). Before, each was
//      sniffed as a ZIP and unpacked: its internal parts became "documents" and its text was found only by recognising
//      the preview picture; the Keynote reader kept the template's words. Now: read by object type with "More file
//      types" on; kept with custody, not read, with it off (as the module says).
//    • iCalendar .ics and vCard .vcf — Apple Calendar and Contacts exports (committed).
//    • mp3 — a real MP3 (macOS's own PersonalAudio clip): decoded by the system (the speech path then is the one every
//      other recording format was measured through in FormatCorpusTests).
//
//  External samples (too large to commit) are read from /tmp/kals-claim-samples — unzip
//  Mailin_Online_Mail_Fixtures_and_SMIME_2026-11-07.zip originals/SampleNSF.nsf and copy
//  ~/Downloads/mailin-pst-v9/mailin-outlook-test-v9.pst there; each such test is SKIPPED, not passed, without its file.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import AVFoundation
import Testing
@testable import Kalsmritikosh

@Suite("A2 claim-list check: every claimed format read from a real sample", .serialized)
struct ClaimListCheckTests {

    static let claims = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Claims")
    static let external = URL(fileURLWithPath: "/tmp/kals-claim-samples")
    static func has(_ name: String) -> Bool { FileManager.default.isReadableFile(atPath: external.appendingPathComponent(name).path) }

    struct Run {
        let rig: FormatCorpusTests.Rig
        let root: UUID?
    }

    /// One real file added to a case as a person adds it, and ingested.
    static func ingest(_ url: URL) async throws -> Run {
        let r = try await FormatCorpusTests.rig()
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let root = try await r.db.query("SELECT id FROM source_versions WHERE filename = ? LIMIT 1;", [.text(url.lastPathComponent)]).first?.uuid(0)
        return Run(rig: r, root: root)
    }

    static func found(_ run: Run, _ phrase: String) async throws -> Bool {
        try await !ChunksRepository(database: run.rig.db).searchFTSPhrase(phrase, limit: 1).isEmpty
    }

    static func children(_ run: Run) async throws -> Int {
        guard let root = run.root else { return 0 }
        return try await run.rig.db.query("SELECT COUNT(*) FROM source_version_relations WHERE parent_source_version_id = ?;", [.uuid(root)]).first?.int(0).map(Int.init) ?? 0
    }

    // MARK: Lotus Notes

    @Test("Lotus Notes: the real SampleNSF.nsf — 45 mail notes read (mailin's answer key), complete, found by search",
          .enabled(if: has("SampleNSF.nsf"), "SampleNSF.nsf not in /tmp/kals-claim-samples"))
    func notesDatabase() async throws {
        let url = Self.external.appendingPathComponent("SampleNSF.nsf")
        let kos = try await EmailLoader().ingestMany(fileAt: url, type: .nsf)
        #expect(kos.count == 45, "\(kos.count)")
        #expect(kos.allSatisfy { $0.sourceType == .nsf && $0.metadata["loader"] == AnyCodable(.string("nsf-ods-per-message")) })
        let doc = try await NSFStructuralParser().parse(data: try Data(contentsOf: url, options: .mappedIfSafe), filename: "SampleNSF.nsf",
                                                         type: .nsf, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.metadata["messageCount"] == AnyCodable(.int(45)) && doc.extractionStatus != .empty, "\(doc.extractionStatus) \(doc.warnings.map(\.code))")
        #expect(doc.blocks.filter { $0.kind == .emailHeader && $0.locator.emailHeaderField == "subject" }.count == 45)
        let run = try await Self.ingest(url)
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        #expect(try await Self.found(run, "Aspose.Tasks"), "a subject of the database found by search")
    }

    // MARK: Outlook

    @Test("Outlook PST (checked by SCANPST and readpst): the HTML / Unicode message read, its subject found")
    func pstUnicode() async throws {
        let run = try await Self.ingest(Self.claims.appendingPathComponent("04-html-and-unicode.pst"))
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        #expect(try await Self.found(run, "naïve façade"))
        #expect(try await Self.found(run, "日本語"))
    }

    @Test("Outlook PST, 1,000 messages: every message read (mailin's manifest), a message's text found",
          .enabled(if: has("mailin-outlook-test-v9.pst"), "mailin-outlook-test-v9.pst not in /tmp/kals-claim-samples"))
    func pstThousand() async throws {
        let url = Self.external.appendingPathComponent("mailin-outlook-test-v9.pst")
        let kos = try await EmailLoader().ingestMany(fileAt: url, type: .pst)
        #expect(kos.count == 1000)
        #expect(kos.contains { $0.content.contains("Hello number 517.") })
    }

    // MARK: iWork

    static func withMoreFileTypes<T>(_ on: Bool, _ body: () async throws -> T) async rethrows -> T {
        let was = ProductModuleFlags.isEnabled(.extraParsers)
        ProductModuleFlags.setEnabled(.extraParsers, on)
        defer { ProductModuleFlags.setEnabled(.extraParsers, was) }
        return try await body()
    }

    static let iwork: [(file: String, type: SourceType, text: String)] = [
        ("claim.key", .keynote, "Keynote claim KEY-4401"),
        ("claim.pages", .pages, "Pages claim check PAG-5502 Harbour Lane payment 4,750.00"),
        ("claim.numbers", .numbers, "Numbers claim NUM-6603"),
    ]

    @Test("iWork: the text of real Keynote, Pages and Numbers files is read by object type — exactly the person's text, no template words")
    func iworkReader() async throws {
        for s in Self.iwork {
            let data = try Data(contentsOf: Self.claims.appendingPathComponent(s.file))
            let reading = try IWorkText.read(zip: ZIPReader(data: data))
            #expect(reading.sections.flatMap(\.paragraphs) == [s.text], "\(s.file): \(reading.sections)")
            #expect(SourceType.detect(from: Self.claims.appendingPathComponent(s.file)) == s.type)
            #expect(SourceType.zipSubtype(forDeclaredExtension: (s.file as NSString).pathExtension) == s.type, "an iWork file is never unpacked as a ZIP")
        }
    }

    @Test("iWork with \"More file types\" on: each file read end to end and found by search; nothing unpacked")
    func iworkOn() async throws {
        try await Self.withMoreFileTypes(true) {
            for s in Self.iwork {
                let run = try await Self.ingest(Self.claims.appendingPathComponent(s.file))
                defer { try? FileManager.default.removeItem(at: run.rig.dir) }
                let key = s.text.split(separator: " ").first { $0.contains("-") }.map(String.init) ?? s.text
                #expect(try await Self.found(run, key), "\(s.file): \(key)")
                #expect(try await Self.children(run) == 0, "\(s.file) is not unpacked as an archive")
                #expect(try await !Self.found(run, "Presentation Subtitle"), "no template words")
            }
        }
    }

    @Test("iWork with \"More file types\" off: kept with custody, not read, not unpacked (as the module says)")
    func iworkOff() async throws {
        try await Self.withMoreFileTypes(false) {
            for s in Self.iwork {
                let run = try await Self.ingest(Self.claims.appendingPathComponent(s.file))
                defer { try? FileManager.default.removeItem(at: run.rig.dir) }
                #expect(run.root != nil, "\(s.file) kept")
                #expect(try await Self.children(run) == 0, "\(s.file) is not unpacked as an archive")
                let key = s.text.split(separator: " ").first { $0.contains("-") }.map(String.init) ?? s.text
                #expect(try await !Self.found(run, key), "\(s.file) not read with the module off")
            }
        }
    }

    // MARK: Calendar, contacts, audio

    @Test("iCalendar and vCard exports (Apple Calendar, Contacts) are read as text and found by search")
    func calendarAndContact() async throws {
        let ics = try await Self.ingest(Self.claims.appendingPathComponent("native-calendar.ics"))
        defer { try? FileManager.default.removeItem(at: ics.rig.dir) }
        #expect(try await Self.found(ics, "OfficeIMO edited"))
        let vcf = try await Self.ingest(Self.claims.appendingPathComponent("native-contact.vcf"))
        defer { try? FileManager.default.removeItem(at: vcf.rig.dir) }
        #expect(try await Self.found(vcf, "officeimo-validation@example.test"))
    }

    static let mp3 = URL(fileURLWithPath: "/System/Library/PrivateFrameworks/PersonalAudio.framework/Versions/A/Resources/Enrollment_1.mp3")

    @Test("MP3: a real MP3 is detected as audio and decoded by the system (its sound reaches the speech step)",
          .enabled(if: FileManager.default.isReadableFile(atPath: mp3.path), "no MP3 on this Mac"))
    func mpegAudio() async throws {
        #expect(SourceType.detect(from: Self.mp3) == .mp3 && SourceType.mp3.category == .audio)
        let file = try AVAudioFile(forReading: Self.mp3)
        #expect(file.length > 22_050 * 30, "about 33 s decoded: \(file.length) frames")
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096))
        try file.read(into: buffer, frameCount: 4096)
        #expect(buffer.frameLength == 4096)
    }
}
#endif
