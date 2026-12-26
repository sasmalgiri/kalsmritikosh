//
//  CitationChips.swift
//  Kalsmritikosh
//
//  §1.3 (owner decision 2026-09-27) — citation chips that OPEN AT THE QUOTED
//  PASSAGE. One numbered chip per cited source under an answer; tapping it
//  opens the in-app SourceViewer with the quoted words highlighted.
//
//  Why the viewer searches for the quote instead of trusting offsets: a
//  chunk's character range points into the NORMALISED text of the knowledge
//  object, not into the raw file bytes (an .eml's headers, HTML markup, a
//  PDF's text layer all shift it). The quote is the one anchor every format
//  shares, so `CitedPassageLocator` finds it whitespace- and case-insensitively
//  in whatever text the viewer renders — universal, and it fails honestly
//  (no highlight, the whole document opens) when the quote is not present.
//

import SwiftUI

/// What the source sheet opens: a file, its knowledge object (the screen
/// authorizer's key), and the quoted words to find and highlight.
public struct CitationOpenTarget: Identifiable, Hashable {
    public let id = UUID()
    public let url: URL
    public let objectID: UUID
    public let quote: String?
    /// The exact matched words to mark inside the quoted passage (a screened name, too short to be
    /// found on its own). Nil: the whole quote is marked.
    public var focus: String? = nil
    /// SRC-08 — what this file is relative to the cited version ("A newer version exists …"); nil when it is
    /// the cited version itself.
    public var versionNote: String? = nil
    /// S14 part 3 (SRC-01) — the cited place the viewer opens at (a recording time, an image region, a PDF page).
    public var place: CitedSourceResolver.CitedPlace? = nil
}

/// One chip per distinct cited source, numbered in first-citation order.
public struct CitationChips: View {
    let citations: [VerifiedAnswer.Citation]
    let onOpen: @MainActor (VerifiedAnswer.Citation) -> Void

    @Environment(AppState.self) private var appState
    @State private var names: [UUID: String] = [:]
    /// Audit 2026-12-08 (A12) — "p. 4" per source, when the quoted passage has a recorded page.
    @State private var pages: [UUID: String] = [:]
    /// G1 — the passage being added to a case chronology from a chip's menu.
    @State private var chronologyPassage: ChronologyPassage?

    public init(citations: [VerifiedAnswer.Citation],
                onOpen: @escaping @MainActor (VerifiedAnswer.Citation) -> Void) {
        self.citations = citations
        self.onOpen = onOpen
    }

    /// The first citation of each source, in order — the chip opens at that
    /// source's first quoted passage.
    static func distinctSources(_ citations: [VerifiedAnswer.Citation]) -> [VerifiedAnswer.Citation] {
        var seen = Set<UUID>()
        return citations.filter { seen.insert($0.objectID).inserted }
    }

    /// "p. 4" when the locator records a page; nil otherwise ("page not recorded" stays out of the chip — it is kept short).
    nonisolated static func pageLabel(_ l: SourceLocator?) -> String? {
        guard let p = l?.page, p >= 1 else { return nil }
        return "p. \(p)"
    }

    /// The chip's words: the document name, and its page when known ("invoice.pdf · p. 4").
    nonisolated static func chipTitle(name: String, page: String?) -> String {
        page.map { "\(name) · \($0)" } ?? name
    }

    public var body: some View {
        let sources = Self.distinctSources(citations)
        if !sources.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(sources.enumerated()), id: \.offset) { index, citation in
                        let name = names[citation.objectID] ?? "Source"
                        let title = Self.chipTitle(name: name, page: pages[citation.objectID])
                        Button {
                            onOpen(citation)
                        } label: {
                            HStack(spacing: 4) {
                                Text("\(index + 1)")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                Text(title)
                                    .font(.caption)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.tint.opacity(0.10), in: Capsule())
                            .overlay(Capsule().stroke(.tint.opacity(0.25), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: 220)
                        .help(citation.snippet.isEmpty ? name : String(citation.snippet.prefix(200)))
                        .accessibilityLabel("Source \(index + 1): \(name)\(pages[citation.objectID].map { ", \($0)" } ?? ""). Opens at the quoted passage.")
                        .contextMenu {
                            // W1-5 — a link that reopens this exact passage from any app.
                            if ProductModuleFlags.isEnabled(.deepLinks) {
                                Button("Copy link to this passage") {
                                    appState.copyLink(objectID: citation.objectID, quote: citation.snippet)
                                }
                            }
                            // G1 — make a chronology entry from this passage, linked to it.
                            if !citation.snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button("Add to case chronology…") {
                                    chronologyPassage = ChronologyPassage(objectID: citation.objectID, quote: citation.snippet)
                                }
                                .accessibilityIdentifier("citation.chip.\(index).addToChronology")
                            }
                        }
                    }
                }
            }
            .task(id: sources.map(\.objectID)) {
                let ids = Set(sources.map(\.objectID))
                names = (try? await appState.objects?.sourceFilenames(for: ids)) ?? [:]
                pages = await appState.citationChipPages(sources)
            }
            .sheet(item: $chronologyPassage) { p in
                AddPassageToChronologySheet(passage: p) { chronologyPassage = nil }
            }
        }
    }
}

/// Finds a quoted passage inside rendered source text, tolerant of the
/// whitespace and case differences between a normalised snippet and the raw
/// file. Returns an NSRange in the haystack's UTF-16 space, or nil.
public enum CitedPassageLocator {
    /// Shortest probe worth trusting — below this a match is likely a
    /// coincidence (a common word), so the viewer opens un-highlighted.
    static let minimumProbe = 12

    public nonisolated static func locate(_ quote: String, in haystack: String) -> NSRange? {
        let (normHay, map) = normalizeWithMap(haystack)
        guard !normHay.isEmpty else { return nil }
        // A snippet may be an excerpt stitched with ellipses — try its
        // longest segment first, then shorter prefixes of it.
        let segments = quote
            .components(separatedBy: CharacterSet(charactersIn: "…"))
            .map { normalize($0).trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= minimumProbe }
            .sorted { $0.count > $1.count }
        let hayChars = Array(normHay)
        for segment in segments {
            let segChars = Array(segment)
            for length in [segment.count, 160, 80, 40, 20] where length <= segment.count && length >= minimumProbe {
                let probe = String(segment.prefix(length)).trimmingCharacters(in: .whitespaces)
                guard probe.count >= minimumProbe,
                      let r = normHay.range(of: probe) else { continue }
                let lo = normHay.distance(from: normHay.startIndex, to: r.lowerBound)
                let hi = normHay.distance(from: normHay.startIndex, to: r.upperBound)
                // GUI walk D4 — a shortened probe ended wherever its character count fell ("Invoice INV-2041 Dal").
                // The match continues while the quote and the text still agree, then widens to whole words.
                let span = wholeWords(lo: lo, hi: hi, matched: probe.count, quote: segChars, text: hayChars)
                guard span.lo < map.count, span.hi - 1 < map.count, span.hi > span.lo else { continue }
                let start = map[span.lo].lowerBound
                let end = map[span.hi - 1].upperBound
                return NSRange(location: start, length: end - start)
            }
        }
        return nil
    }

    /// D4 — `text[lo..<hi]` matched the first `matched` characters of `quote`. Extends the end while the quote and the
    /// text keep agreeing, never ends or starts inside a word, and drops trailing spaces. Offsets are in Characters.
    nonisolated static func wholeWords(lo: Int, hi: Int, matched: Int, quote: [Character], text: [Character]) -> (lo: Int, hi: Int) {
        var start = lo
        var end = hi
        var k = matched
        while end < text.count, k < quote.count, text[end] == quote[k] {
            end += 1
            k += 1
        }
        while end < text.count, end > start, isWordCharacter(text[end - 1]), isWordCharacter(text[end]) { end += 1 }
        while start > 0, start < end, isWordCharacter(text[start - 1]), isWordCharacter(text[start]) { start -= 1 }
        while end > start, text[end - 1] == " " { end -= 1 }
        return (start, end)
    }

    nonisolated static func isWordCharacter(_ c: Character) -> Bool { c.isLetter || c.isNumber }

    /// The exact words `focus` (a screened name, phone or address — often shorter than `minimumProbe`)
    /// where they occur inside the located `quote` passage; else their first occurrence in the text.
    /// Whitespace- and case-tolerant like `locate`. Nil when the words are not in the text at all.
    public nonisolated static func locate(focus: String, near quote: String?, in haystack: String) -> NSRange? {
        let probe = normalize(focus).trimmingCharacters(in: .whitespaces)
        guard !probe.isEmpty else { return nil }
        let (normHay, map) = normalizeWithMap(haystack)
        let passage = quote.flatMap { locate($0, in: haystack) }
        var first: NSRange?
        var from = normHay.startIndex
        while from < normHay.endIndex, let r = normHay.range(of: probe, range: from..<normHay.endIndex) {
            let lo = normHay.distance(from: normHay.startIndex, to: r.lowerBound)
            let hi = normHay.distance(from: normHay.startIndex, to: r.upperBound)
            guard lo < map.count, hi - 1 < map.count, hi > lo else { break }
            let found = NSRange(location: map[lo].lowerBound, length: map[hi - 1].upperBound - map[lo].lowerBound)
            guard let passage else { return found }
            if found.location >= passage.location, NSMaxRange(found) <= NSMaxRange(passage) { return found }
            if first == nil { first = found }
            from = r.upperBound
        }
        return first
    }

    /// Candidate UI run (A4) — a contradiction's claim is the ledger's phrasing ("Invoice issued on
    /// May 30, 2024"), not the source's words, so `locate` finds nothing and the source opened with
    /// nothing highlighted. This returns the SOURCE's own line that states the claim: the longest
    /// leading run of the claim's words (at least `minimumProbe` characters) found in the text, widened
    /// to its line. Nil when not even that is found — the viewer then opens un-highlighted, honestly.
    public nonisolated static func claimPassage(_ claim: String, in source: String) -> String? {
        let words = normalize(claim).split(separator: " ")
        var count = words.count
        while count > 0 {
            let probe = words.prefix(count).joined(separator: " ")
            guard probe.count >= minimumProbe else { break }
            if let r = locate(probe, in: source), let range = Range(r, in: source) {
                let start = source[..<range.lowerBound].lastIndex(where: \.isNewline).map { source.index(after: $0) } ?? source.startIndex
                let end = source[range.upperBound...].firstIndex(where: \.isNewline) ?? source.endIndex
                let line = source[start..<end].trimmingCharacters(in: .whitespaces)
                return line.isEmpty ? nil : line
            }
            count -= 1
        }
        return bestSharedLine(claim, in: source)
    }

    /// Fallback when no run of the claim's words occurs: the source line sharing the most of the claim's
    /// words and numbers (numbers compared without leading zeros, so "Apr 8, 2024" meets "08 Apr 2024"),
    /// at least two of them — "Contract modified on Apr 8, 2024" opens at the e-mail's "Date:" line
    /// (agent UI run on 82127048). Nil when no line shares two.
    nonisolated static func bestSharedLine(_ claim: String, in source: String) -> String? {
        func tokens(_ t: String) -> Set<String> {
            Set(t.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).compactMap { w -> String? in
                guard !w.isEmpty else { return nil }
                if w.allSatisfy(\.isNumber) { let n = w.drop { $0 == "0" }; return n.isEmpty ? "0" : String(n) }
                return w.count >= 3 && !["the", "and", "for", "was", "were", "with", "from"].contains(w) ? w : nil
            })
        }
        let wanted = tokens(claim)
        var best: (score: Int, line: String)?
        for raw in source.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let score = tokens(line).intersection(wanted).count
            if score >= 2, score > (best?.score ?? 0) { best = (score, line) }
        }
        return best?.line
    }

    /// Lower-cased, whitespace runs collapsed to one space.
    nonisolated static func normalize(_ s: String) -> String {
        normalizeWithMap(s).text
    }

    /// The normalised text plus, per normalised Character, the UTF-16 range
    /// it came from in the original — so a match maps back exactly.
    nonisolated static func normalizeWithMap(_ s: String) -> (text: String, map: [Range<Int>]) {
        var out = ""
        var map: [Range<Int>] = []
        var utf16Offset = 0
        var lastWasSpace = true   // drops leading whitespace
        for ch in s {
            let width = ch.utf16.count
            defer { utf16Offset += width }
            if ch.isWhitespace || ch.isNewline {
                if !lastWasSpace {
                    out.append(" ")
                    map.append(utf16Offset..<(utf16Offset + width))
                    lastWasSpace = true
                }
                continue
            }
            for lower in ch.lowercased() {
                out.append(lower)
                map.append(utf16Offset..<(utf16Offset + width))
            }
            lastWasSpace = false
        }
        return (out, map)
    }
}

/// §1.3 — the sheet a citation opens: the source in the app, at the quote.
/// Shared by Ask and Story so both open evidence the same way.
public struct CitationSourceSheet: View {
    let target: CitationOpenTarget
    let onDone: () -> Void
    /// G1 — the passage being added to a case chronology from this sheet.
    @State private var chronologyPassage: ChronologyPassage?

    public init(target: CitationOpenTarget, onDone: @escaping () -> Void) {
        self.target = target
        self.onDone = onDone
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(target.url.lastPathComponent)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if let quote = target.quote, !quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("Add to case chronology…") {
                        chronologyPassage = ChronologyPassage(objectID: target.objectID, quote: quote)
                    }
                    .help("Make a chronology entry in a case from this passage, with the passage as its citation.")
                    .accessibilityIdentifier("citation.source.addToChronology")
                }
                Button("Done", action: onDone)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(10)
            if let note = target.versionNote {
                Label(note, systemImage: "clock.arrow.circlepath")
                    .font(.callout).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.bottom, 8)
                    .accessibilityIdentifier("citation.source.versionNote")
            }
            Divider()
            // W2-1 — highlights and notes beside the source (never written into it).
            if ProductModuleFlags.isEnabled(.annotations) {
                AnnotationBar(objectID: target.objectID, sourceURL: target.url, suggestedQuote: target.focus ?? target.quote)
                Divider()
            }
            if ProductModuleFlags.isEnabled(.notesImport) {
                NoteLinksStrip(objectID: target.objectID)
            }
            SourceViewer(url: target.url, koID: target.objectID, quote: target.quote, focus: target.focus, place: target.place)
        }
        .platformFrame(minWidth: 640, minHeight: 480)
        .sheet(item: $chronologyPassage) { p in
            AddPassageToChronologySheet(passage: p) { chronologyPassage = nil }
        }
    }
}
