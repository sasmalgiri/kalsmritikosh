//
//  ScanRescue.swift
//  Kalsmritikosh
//
//  A4 (completion mandate 2026-11-01) — “Read with AI” for a scanned PDF or image that the Mac's own
//  text recognition could not read (Sources ▸ Needs attention). The pages are rendered here, read by
//  the Online provider the person chose (their own key, or AI Included) through the usual consent and
//  outbound record, and the transcription is added as its own document:
//
//    “<original name> — AI transcription.txt”, headed with what it is, which file and pages it came
//    from, which model read it and when, and that it must be checked against the original.
//
//  The original file is never changed, and the transcription never stands in for it silently: it is a
//  separate, clearly named source that cites the original, so every answer built on it says where its
//  text came from.
//

import Foundation
import AppKit
import PDFKit
import CryptoKit
import os

nonisolated enum ScanRescue {
    /// Pages read per request (keeps each reply within AI Included's output ceiling).
    static let pagesPerRequest = 4
    /// The longest file read this way; longer ones are read up to here and say so.
    static let maxPages = 40
    /// Long side of a page image: Claude reads text well at this size without resampling it.
    static let maxPixels: CGFloat = 1568

    enum RescueError: Error, LocalizedError, Equatable {
        case notReadable(String), nothingReturned
        var errorDescription: String? {
            switch self {
            case .notReadable(let name): return "\(name) could not be opened as a PDF or an image, so there is nothing to send."
            case .nothingReturned: return "The AI returned no text for these pages. Nothing was added."
            }
        }
    }

    /// The pages of `url` as JPEG images (at most `maxPages`), plus how many pages the file has.
    /// Speed PERF-24 (owner 2026-11-23) — not tested yet: the file is read ONCE (mapped); the pages render from those bytes and the
    /// digest is of the same bytes — no second read for the hash.
    static func pageImages(of url: URL) throws -> (images: [OutboundImage], totalPages: Int, sha256: String) {
        let bytes: Data
        do { bytes = try Data(contentsOf: url, options: .mappedIfSafe) } catch {
            KalsmritikoshLog.app.error("Scan rescue: \(url.lastPathComponent, privacy: .private) not readable — \(error.localizedDescription, privacy: .private)")
            throw RescueError.notReadable(url.lastPathComponent)
        }
        let digest = sha256(bytes)
        if url.pathExtension.lowercased() == "pdf" {
            guard let doc = PDFDocument(data: bytes) else { throw RescueError.notReadable(url.lastPathComponent) }
            var out: [OutboundImage] = []
            for i in 0..<min(doc.pageCount, maxPages) {
                guard let page = doc.page(at: i) else { continue }
                let bounds = page.bounds(for: .mediaBox)
                let scale = min(maxPixels / max(bounds.width, bounds.height), 4)
                let image = page.thumbnail(of: NSSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
                if let jpeg = jpeg(image) { out.append(OutboundImage(mediaType: "image/jpeg", data: jpeg, label: "page \(i + 1)")) }
            }
            return (out, doc.pageCount, digest)
        }
        guard let image = NSImage(data: bytes), let jpeg = jpeg(image, fit: maxPixels) else {
            throw RescueError.notReadable(url.lastPathComponent)
        }
        return ([OutboundImage(mediaType: "image/jpeg", data: jpeg, label: "page 1")], 1, digest)
    }

    /// Owner decision 2026-11-30 — only the chosen pages (1-based) of a PDF or an image, from its bytes, each labelled
    /// "page N" with the digest of its image (the AI page reading records it). An image file is page 1.
    static func pageImages(bytes: Data, isPDF: Bool, pages: [Int]) -> [(page: Int, image: OutboundImage, sha256: String)] {
        var out: [(Int, OutboundImage, String)] = []
        if isPDF {
            guard let doc = PDFDocument(data: bytes) else { return [] }
            for n in pages where n >= 1 && n <= doc.pageCount {
                guard let page = doc.page(at: n - 1) else { continue }
                let bounds = page.bounds(for: .mediaBox)
                let scale = min(maxPixels / max(bounds.width, bounds.height), 4)
                let image = page.thumbnail(of: NSSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
                if let jpeg = jpeg(image) { out.append((n, OutboundImage(mediaType: "image/jpeg", data: jpeg, label: "page \(n)"), sha256(jpeg))) }
            }
            return out
        }
        guard pages.contains(1), let image = NSImage(data: bytes), let jpeg = jpeg(image, fit: maxPixels) else { return [] }
        return [(1, OutboundImage(mediaType: "image/jpeg", data: jpeg, label: "page 1"), sha256(jpeg))]
    }

    // MARK: - W3 (owner 2026-12-18): a chosen page range, exact omissions, counts kept apart

    /// The pages one rescue sends: the chosen range (default: from page 1) less pages already read, at most `maxPages`;
    /// every other page is listed with why it is left out, and `continuesAt` names where the next request starts. A
    /// request for page 41 sends page 41 only — never pages 1–40 again.
    struct RescuePlan: Equatable, Sendable {
        let totalPages: Int
        let pages: [Int]
        let omitted: [AIPageReadingPlan.Omission]
        let continuesAt: Int?
    }

    static func plan(totalPages: Int, range: ClosedRange<Int>? = nil, alreadyRead: Set<Int> = [], limit: Int = maxPages) -> RescuePlan {
        guard totalPages > 0 else { return RescuePlan(totalPages: 0, pages: [], omitted: [], continuesAt: nil) }
        var pages: [Int] = []
        var omitted: [AIPageReadingPlan.Omission] = []
        var continuesAt: Int?
        for page in 1...totalPages {
            if let range, !range.contains(page) { omitted.append(.init(page: page, reason: .outsideRange)); continue }
            if alreadyRead.contains(page) { omitted.append(.init(page: page, reason: .alreadyRead)); continue }
            if pages.count >= limit {
                omitted.append(.init(page: page, reason: .nextPass))
                if continuesAt == nil { continuesAt = page }
                continue
            }
            pages.append(page)
        }
        return RescuePlan(totalPages: totalPages, pages: pages, omitted: omitted, continuesAt: continuesAt)
    }

    /// How many pages a file has (an image is one page), from its bytes.
    static func pageCount(bytes: Data, isPDF: Bool) -> Int {
        isPDF ? (PDFDocument(data: bytes)?.pageCount ?? 0) : (NSImage(data: bytes) == nil ? 0 : 1)
    }

    /// What one rescue run produced: each returned page's text, the counts kept apart, and the pages a failed request
    /// left unread (retried by asking for them again — the pages that came back are not resent).
    struct RescueRun: Sendable, Equatable {
        var texts: [Int: String] = [:]
        var counts = AIPageReadingPlan.ReadingCounts()
        var failedPages: [Int] = []
    }

    /// Send the planned page images in batches of `pagesPerRequest` through `send` (the provider; tests pass a mock) and
    /// split each reply by its "=== page N ===" markers. Only the planned pages are ever sent.
    static func run(images: [(page: Int, image: OutboundImage)],
                    send: @Sendable ([OutboundImage]) async throws -> String) async -> RescueRun {
        var run = RescueRun()
        var sent: [Int] = []
        for start in stride(from: 0, to: images.count, by: pagesPerRequest) {
            if Task.isCancelled { break }
            let batch = Array(images[start..<min(start + pagesPerRequest, images.count)])
            let pages = batch.map(\.page)
            sent += pages
            do {
                let reply = try await send(batch.map(\.image))
                for (page, text) in AIPageReadingPlan.split(reply, pages: pages) { run.texts[page] = text }
                run.failedPages += pages.filter { run.texts[$0] == nil }
            } catch {
                KalsmritikoshLog.app.error("Read with AI: a batch failed (its pages can be asked for again): \(OnlineFailure.scrubbed(String(describing: error)), privacy: .public)")
                run.failedPages += pages
            }
        }
        run.counts = .of(sent: sent, replies: run.texts)
        return run
    }

    /// The transcription text for a page-range rescue: the header names exactly which pages were read, which were left
    /// out and why, and the counts; then each returned page under its own marker.
    static func document(original: URL, originalSHA256: String, provider: String, model: String,
                         plan: RescuePlan, run: RescueRun, at date: Date) -> String {
        let df = ISO8601DateFormatter()
        var head = """
        AI TRANSCRIPTION — NOT THE ORIGINAL DOCUMENT
        Original file: \(original.lastPathComponent)
        Original SHA-256: \(originalSHA256)
        Read by: \(provider), model \(model), on \(df.string(from: date))
        Pages sent: \(plan.pages.isEmpty ? "none" : AIPageReadingPlan.rangeText(plan.pages)) of \(plan.totalPages)
        Counts: \(run.counts.summary)
        """
        let byReason = AIPageReadingPlan.Selection(pages: plan.pages, omitted: plan.omitted, continuesAt: plan.continuesAt).omissionSummary
        for line in byReason { head += "\nNot sent — \(line)" }
        if !run.failedPages.isEmpty { head += "\nNo usable reply for \(AIPageReadingPlan.rangeText(run.failedPages)); ask for those pages again." }
        if let next = plan.continuesAt { head += "\nThe next request continues at page \(next)." }
        head += "\nThis text was produced by an AI model from page images; check every quotation, name, number and date against the original before relying on it. [illegible] and [uncertain: …] mark what the model could not read with confidence.\n\n"
        let body = run.texts.keys.sorted().map { "=== page \($0) ===\n\(run.texts[$0] ?? "")" }.joined(separator: "\n\n")
        return head + body + "\n"
    }

    static func jpeg(_ image: NSImage, fit: CGFloat? = nil) -> Data? {
        guard var cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        if let fit, CGFloat(max(cg.width, cg.height)) > fit {
            let s = fit / CGFloat(max(cg.width, cg.height))
            let w = Int(CGFloat(cg.width) * s), h = Int(CGFloat(cg.height) * s)
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            guard let scaled = ctx.makeImage() else { return nil }
            cg = scaled
        }
        return NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }

    /// The transcription document's text: a header that says exactly what it is, then the pages.
    static func document(original: URL, originalSHA256: String, provider: String, model: String,
                         pagesRead: Int, totalPages: Int, at date: Date, body: String) -> String {
        let df = ISO8601DateFormatter()
        var head = """
        AI TRANSCRIPTION — NOT THE ORIGINAL DOCUMENT
        Original file: \(original.lastPathComponent)
        Original SHA-256: \(originalSHA256)
        Read by: \(provider), model \(model), on \(df.string(from: date))
        Pages read: \(pagesRead) of \(totalPages)
        """
        if pagesRead < totalPages {
            head += "\nPages \(pagesRead + 1)–\(totalPages) were not read (limit \(maxPages) pages per file)."
        }
        head += "\nThe Mac's own text recognition could not read this file. This text was produced by an AI model from page images; check every quotation, name, number and date against the original before relying on it. [illegible] and [uncertain: …] mark what the model could not read with confidence.\n\n"
        return head + body.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    /// Where transcriptions are kept (inside the app's own container).
    static func folder() throws -> URL {
        // S18 (QA-14): the test host's own folder, never the owner's transcriptions.
        let base = TestHost.isActive ? TestHost.scratchSupport
            : try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = base.appendingPathComponent("AI transcriptions", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func fileName(for original: URL) -> String {
        "\(original.deletingPathExtension().lastPathComponent) — AI transcription.txt"
    }

    /// Speed PERF-24 (owner 2026-11-23) — not tested yet: the digest of bytes already in hand.
    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(of url: URL) -> String {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return "unavailable" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
