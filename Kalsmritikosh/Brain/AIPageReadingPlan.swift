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

    /// The document's text with its AI page readings after it, in page order (unchanged when there are none).
    /// A page read as empty (stored so it is not sent again) adds nothing.
    public static func attaching(_ readings: [Int: String], to text: String) -> String {
        let read = readings.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !read.isEmpty else { return text }
        let pages = read.keys.sorted().map { heading(page: $0) + "\n" + (read[$0] ?? "") }
        return (text.isEmpty ? "" : text + "\n\n") + pages.joined(separator: "\n\n")
    }
}
