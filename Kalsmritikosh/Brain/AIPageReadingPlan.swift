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
        select(report: report, level: level, alreadyRead: alreadyRead).pages
    }

    // MARK: - W3 (owner 2026-12-18): a chosen page range, exact omissions, continuation

    /// Why a page of the document is not in this pass.
    public enum OmissionReason: String, Sendable, Equatable, CaseIterable {
        /// Outside the page range the person chose.
        case outsideRange
        /// Already read from its image (not sent and paid for again).
        case alreadyRead
        /// Read well from the document's own text (Standard reads only the pages the Mac read poorly).
        case readWell
        /// Sent too often in this launch without coming back marked (L4).
        case sentTooOften
        /// Over the per-pass limit: the next pass starts here.
        case nextPass

        public var label: String {
            switch self {
            case .outsideRange: return "outside the chosen pages"
            case .alreadyRead: return "already read by the AI"
            case .readWell: return "read well from the document's own text"
            case .sentTooOften: return "sent twice already in this session — waits until the app is next opened"
            case .nextPass: return "over the limit for one pass — read in the next pass"
            }
        }
    }

    public struct Omission: Sendable, Equatable {
        public let page: Int
        public let reason: OmissionReason
        public init(page: Int, reason: OmissionReason) { self.page = page; self.reason = reason }
    }

    /// One pass: the pages to send, every other page of the document with the reason it is left out, and where the next
    /// pass continues (nil when nothing is left).
    public struct Selection: Sendable, Equatable {
        public let pages: [Int]
        public let omitted: [Omission]
        public let continuesAt: Int?

        /// The omissions as page ranges per reason, e.g. "pages 1–40: outside the chosen pages".
        public var omissionSummary: [String] {
            OmissionReason.allCases.compactMap { reason in
                let list = omitted.filter { $0.reason == reason }.map(\.page)
                guard !list.isEmpty else { return nil }
                return "\(AIPageReadingPlan.rangeText(list)): \(reason.label)"
            }
        }
    }

    /// The pass for a document: the candidates of the level (Standard: pages that may hold unread material; Highest
    /// Precision: every page), only inside `range` when one is chosen, leaving out pages already read and pages sent too
    /// often, at most `limit` pages. A request for page 41 sends page 41 only — never pages 1–40 again.
    public static func select(report: SourceReadingReport, level: PrecisionChecks.Level, alreadyRead: Set<Int>,
                              range: ClosedRange<Int>? = nil, exhausted: Set<Int> = [],
                              limit: Int = maxPagesPerDocument) -> Selection {
        let count = max(report.pageCount ?? 0, report.pages.map(\.page).max() ?? 0)
        guard count > 0 else { return Selection(pages: [], omitted: [], continuesAt: nil) }
        let poorlyRead = Set(report.pages.filter(\.mayHoldUnreadMaterial).map(\.page))
        var pages: [Int] = []
        var omitted: [Omission] = []
        var continuesAt: Int?
        for page in 1...count {
            if let range, !range.contains(page) { omitted.append(Omission(page: page, reason: .outsideRange)); continue }
            if alreadyRead.contains(page) { omitted.append(Omission(page: page, reason: .alreadyRead)); continue }
            if level == .standard, !poorlyRead.contains(page) { omitted.append(Omission(page: page, reason: .readWell)); continue }
            if exhausted.contains(page) { omitted.append(Omission(page: page, reason: .sentTooOften)); continue }
            if pages.count >= limit {
                omitted.append(Omission(page: page, reason: .nextPass))
                if continuesAt == nil { continuesAt = page }
                continue
            }
            pages.append(page)
        }
        return Selection(pages: pages, omitted: omitted, continuesAt: continuesAt)
    }

    /// Pages kept apart from what came back: sent, returned (the reply marked them), usable (with text) and reviewed
    /// (a person approved the reading — never counted here; the review records it).
    public struct ReadingCounts: Sendable, Equatable {
        public var sent: Int
        public var returned: Int
        public var usable: Int
        public var reviewed: Int
        public init(sent: Int = 0, returned: Int = 0, usable: Int = 0, reviewed: Int = 0) {
            self.sent = sent; self.returned = returned; self.usable = usable; self.reviewed = reviewed
        }

        public static func of(sent: [Int], replies: [Int: String], reviewed: Set<Int> = []) -> ReadingCounts {
            let sentSet = Set(sent)
            let returned = replies.keys.filter(sentSet.contains)
            let usable = returned.filter { !(replies[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return ReadingCounts(sent: sentSet.count, returned: returned.count, usable: usable.count,
                                 reviewed: reviewed.intersection(usable).count)
        }

        public var summary: String {
            "\(sent) page\(sent == 1 ? "" : "s") sent · \(returned) returned · \(usable) usable · \(reviewed) reviewed"
        }
    }

    /// "page 4", "pages 1–40", "pages 1–3, 7, 9–12".
    public static func rangeText(_ pages: [Int]) -> String {
        let sorted = Array(Set(pages)).sorted()
        guard !sorted.isEmpty else { return "no pages" }
        var parts: [String] = []
        var start = sorted[0], previous = sorted[0]
        for p in sorted.dropFirst() + [Int.max] {
            if p == previous + 1 { previous = p; continue }
            parts.append(start == previous ? "\(start)" : "\(start)–\(previous)")
            start = p; previous = p
        }
        return (sorted.count == 1 ? "page " : "pages ") + parts.joined(separator: ", ")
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
