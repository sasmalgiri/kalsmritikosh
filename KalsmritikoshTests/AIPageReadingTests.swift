//
//  AIPageReadingTests.swift
//  KalsmritikoshTests
//
//  Owner decision 2026-11-30 — the AI reads page images as a second reader of the page: which pages (weak pages on the
//  standard plans, every page on Highest Precision, never a page already read), the reply split into pages, the labelled
//  reading beside the document's own text, the v224 record (newest per page), the page renderer, and person erasure.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import PDFKit
import Testing
@testable import Kalsmritikosh

@Suite("AI page reading — which pages, split, attached, recorded, rendered, erased")
struct AIPageReadingTests {
    typealias P = AIPageReadingPlan

    static func report(_ states: [PageReadingState], pageCount: Int? = nil) -> SourceReadingReport {
        SourceReadingReport(sourceVersionID: UUID(), filename: "scan.pdf", pageCount: pageCount ?? states.count,
                            pages: states.enumerated().map { PageReadingStatus(page: $0.offset + 1, state: $0.element, blockCount: 1, lowestConfidence: nil) },
                            limit: nil, structuralState: nil)
    }

    @Test("Standard: only pages the Mac read poorly; full: every page; pages already read are never sent again")
    func whichPages() {
        let r = Self.report([.read, .recognizedUncertain, .read, .garbledText, .noTextFound])
        #expect(P.pages(report: r, level: .standard, alreadyRead: []) == [2, 4, 5])
        #expect(P.pages(report: r, level: .full, alreadyRead: []) == [1, 2, 3, 4, 5])
        #expect(P.pages(report: r, level: .standard, alreadyRead: [2, 5]) == [4])
        #expect(P.pages(report: r, level: .full, alreadyRead: [1, 2, 3, 4, 5]).isEmpty)
        #expect(P.pages(report: Self.report([.read, .read]), level: .standard, alreadyRead: []).isEmpty, "a well-read document sends nothing")
        // A page count beyond the blocks (pages without any block) counts on Highest Precision.
        #expect(P.pages(report: Self.report([.read], pageCount: 3), level: .full, alreadyRead: []) == [1, 2, 3])
        // At most maxPagesPerDocument at once (the rest on the next pass).
        #expect(P.pages(report: Self.report(Array(repeating: .noTextFound, count: 90)), level: .standard, alreadyRead: []).count == P.maxPagesPerDocument)
    }

    @Test("The reply is split by its page lines; an unasked page is ignored; one page without a marker is that page")
    func split() {
        let reply = "=== page 2 ===\nInvoice 7741\nTotal Rs 41,000\n\n=== page 4 ===\n[illegible] signed J. Rao\n=== page 9 ===\nnot asked"
        let byPage = P.split(reply, pages: [2, 4])
        #expect(byPage == [2: "Invoice 7741\nTotal Rs 41,000", 4: "[illegible] signed J. Rao"])
        #expect(P.split("Only text, no marker.", pages: [7]) == [7: "Only text, no marker."])
        #expect(P.split("Only text, no marker.", pages: [7, 8]).isEmpty, "two pages need their markers")
        #expect(P.split("   ", pages: [1]).isEmpty)
    }

    @Test("Attached beside the document's own text, labelled, in page order; a fully scanned document gets the readings alone")
    func attached() {
        let text = P.attaching([4: "Second", 2: "First"], to: "Own text")
        #expect(text.hasPrefix("Own text\n\n" + P.heading(page: 2) + "\nFirst\n\n" + P.heading(page: 4) + "\nSecond"))
        #expect(P.attaching([:], to: "Own text") == "Own text")
        #expect(P.attaching([1: "Scanned"], to: "") == P.heading(page: 1) + "\nScanned")
        #expect(P.heading(page: 3).contains("read by the AI from the page image") && P.heading(page: 3).contains("compare them"))
    }

    @Test("v224: each page's newest reading wins; earlier ones stay; another version is separate")
    func recorded() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let repo = AIPageReadingRepository(database: db)
        let object = UUID(), version = UUID(), other = UUID()
        try await repo.record(objectID: object, sourceVersionID: version, page: 2, text: "old", model: "m", imageSHA256: "a", level: .standard, at: Date(timeIntervalSince1970: 1))
        try await repo.record(objectID: object, sourceVersionID: version, page: 2, text: "new", model: "m", imageSHA256: "b", level: .full, at: Date(timeIntervalSince1970: 2))
        try await repo.record(objectID: object, sourceVersionID: version, page: 5, text: "five", model: "m", imageSHA256: "c", level: .standard)
        try await repo.record(objectID: object, sourceVersionID: other, page: 2, text: "other version", model: "m", imageSHA256: "d", level: .standard)
        let latest = try await repo.latest(sourceVersionID: version)
        #expect(latest.mapValues(\.text) == [2: "new", 5: "five"])
        #expect(try await db.query("SELECT COUNT(*) FROM ai_page_readings WHERE source_version_id = ?;", [.uuid(version)]).first?.int(0) == 3, "earlier readings stay")
    }

    @Test("The renderer sends only the chosen pages of a PDF, each labelled and with its image digest; an image is page 1")
    func renderer() throws {
        let pdf = PDFDocument()
        for i in 0..<5 {
            let image = NSImage(size: NSSize(width: 200, height: 260))
            image.lockFocus(); NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 200, height: 260).fill()
            ("Page \(i + 1)" as NSString).draw(at: NSPoint(x: 20, y: 120), withAttributes: [.font: NSFont.systemFont(ofSize: 24)])
            image.unlockFocus()
            pdf.insert(try #require(PDFPage(image: image)), at: i)
        }
        let bytes = try #require(pdf.dataRepresentation())
        let pages = ScanRescue.pageImages(bytes: bytes, isPDF: true, pages: [2, 5, 9])
        #expect(pages.map(\.page) == [2, 5], "a page beyond the document is skipped")
        #expect(pages.map(\.image.label) == ["page 2", "page 5"] && pages.allSatisfy { $0.image.mediaType == "image/jpeg" && $0.sha256.count == 64 })
        #expect(pages[0].sha256 != pages[1].sha256)
        let png = try #require(NSBitmapImageRep(data: try #require(NSImage(size: NSSize(width: 10, height: 10)).tiffRepresentation ?? Data()))?.representation(using: .png, properties: [:])
            ?? { let i = NSImage(size: NSSize(width: 10, height: 10)); i.lockFocus(); NSColor.black.setFill(); NSRect(x: 0, y: 0, width: 10, height: 10).fill(); i.unlockFocus()
                 return NSBitmapImageRep(data: i.tiffRepresentation!)?.representation(using: .png, properties: [:]) }())
        #expect(ScanRescue.pageImages(bytes: png, isPDF: false, pages: [1]).map(\.page) == [1])
        #expect(ScanRescue.pageImages(bytes: png, isPDF: false, pages: [2]).isEmpty)
    }

    @Test("Person erasure removes the AI page readings naming the person and keeps the others")
    func personErasure() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        let row = try #require(try await f.db.query("SELECT id, value FROM entities WHERE kind = 'person' AND value LIKE '%Roberts%' LIMIT 1;", []).first)
        let person = try #require(row.string(0).flatMap(UUID.init(uuidString:)))
        let name = try #require(row.string(1))
        let repo = AIPageReadingRepository(database: f.db)
        let version = UUID()
        try await repo.record(objectID: UUID(), sourceVersionID: version, page: 1, text: "Signed by \(name) on 3 May.", model: "m", imageSHA256: "a", level: .standard)
        try await repo.record(objectID: UUID(), sourceVersionID: version, page: 2, text: "A page about something else.", model: "m", imageSHA256: "b", level: .standard)
        let out = try await f.state.erasePerson(person, reason: "Subject request", legalBasis: nil, actor: "Tester")
        #expect(out.report.refused == nil)
        #expect(try await repo.latest(sourceVersionID: version).mapValues(\.text) == [2: "A page about something else."])
        await f.state.shutdown()
    }
}

#endif