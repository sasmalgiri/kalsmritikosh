//
//  AIPageReadingPlan.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — the AI reads page IMAGES as a second reader of the page: which pages, how its reply is split
//  into pages, and how its reading is put beside the document's own text for the case reader, labelled, so the case AI
//  sees both and decides with the rest of the document (its quotes from either are checked like any other text).
//
//  • standard: the pages the Mac read poorly — text recognised from an image, garbled text, or no text found.
//  • full (Highest Precision): every page.
//

import Foundation
import os

public nonisolated enum AIPageReadingPlan {
    /// The most pages of one document read as images in one go (a longer document continues on the next pass).
    public static let maxPagesPerDocument = 60
    /// Pages per request (the provider's reply holds four pages well).
    public static let pagesPerRequest = 4

    /// The pages (1-based) to read from images, in order, leaving out pages already read.
    public static func pages(report: SourceReadingReport, level: PrecisionChecks.Level, alreadyRead: Set<Int>) -> [Int] {
        let candidates: [Int]
        switch level {
        case .full:
            let count = max(report.pageCount ?? 0, report.pages.map(\.page).max() ?? 0)
            candidates = count > 0 ? Array(1...count) : []
        case .standard:
            candidates = report.pages.filter { $0.state != .read }.map(\.page)
        }
        return Array(candidates.filter { $0 >= 1 && !alreadyRead.contains($0) }.sorted().prefix(maxPagesPerDocument))
    }

    // MARK: - L4: the page re-send loop

    /// L4 (2026-12-07) — the most times one page is sent in one launch of the app without coming back marked. A page the
    /// reply leaves unmarked (or a request that fails) is not stored and was sent again after EVERY answer of the case, paid
    /// each time; after this many sends it waits until the app is next opened.
    public static let maxSendsPerLaunch = 2
    private static let sends = OSAllocatedUnfairLock<[String: Int]>(initialState: [:])
    private static func key(_ version: UUID, _ page: Int) -> String { "\(version.uuidString)#\(page)" }

    /// Count one send of these pages of a document version.
    public static func noteSent(version: UUID, pages: [Int]) {
        sends.withLock { s in for p in pages { s[key(version, p), default: 0] += 1 } }
    }

    /// The pages of a document version sent `maxSendsPerLaunch` times in this launch (left out of the plan until relaunch).
    public static func exhausted(version: UUID, pages: [Int]) -> Set<Int> {
        sends.withLock { s in Set(pages.filter { (s[key(version, $0)] ?? 0) >= maxSendsPerLaunch }) }
    }

    /// The reply split into pages by its "=== page N ===" lines; a reply for one page without a marker is that page.
    public static func split(_ reply: String, pages: [Int]) -> [Int: String] {
        let pattern = #"(?m)^\s*===\s*page\s+(\d+)\s*===\s*$"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [:] }
        let ns = reply as NSString
        let marks = re.matches(in: reply, range: NSRange(location: 0, length: ns.length))
        if marks.isEmpty {
            let t = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            return pages.count == 1 && !t.isEmpty ? [pages[0]: t] : [:]
        }
        var out: [Int: String] = [:]
        for (i, m) in marks.enumerated() {
            guard let n = Int(ns.substring(with: m.range(at: 1))), pages.contains(n) else { continue }
            let start = m.range.location + m.range.length
            let end = i + 1 < marks.count ? marks[i + 1].range.location : ns.length
            let text = ns.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: .whitespacesAndNewlines)
            // Second review (2026-12-02): a page whose marker is there with nothing under it is a page the AI read as blank
            // (kept as "", so it is not sent again); a page with no marker at all is absent (a cut-off or unmarked reply) and
            // is retried on the next pass.
            out[n] = text
        }
        return out
    }

    /// The heading of one page's AI reading inside the case text.
    public static func heading(page: Int) -> String {
        "[AI page reading — page \(page), read by the AI from the page image; the document's own text above may differ: compare them]"
    }

    /// The fixed start of every page reading's heading.
    static let headingStart = "[AI page reading — page "

    /// Owner 2026-12-12 — the document's own text, without the AI page readings `attaching` put after it (unchanged when
    /// there are none). The text-only reading of Highest Precision reads this.
    public static func ownText(_ text: String) -> String {
        let marker = text.hasPrefix(headingStart) ? text.range(of: headingStart) : text.range(of: "\n\n" + headingStart)
        guard let marker else { return text }
        return String(text[..<marker.lowerBound])
    }

    /// The document's text with its AI page readings after it, in page order (unchanged when there are none).
    /// A page read as empty (stored so it is not sent again) adds nothing.
    public static func attaching(_ readings: [Int: String], to text: String) -> String {
        let read = readings.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !read.isEmpty else { return text }
        let pages = read.keys.sorted().map { heading(page: $0) + "\n" + (read[$0] ?? "") }
        return (text.isEmpty ? "" : text + "\n\n") + pages.joined(separator: "\n\n")
    }
}
