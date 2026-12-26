//
//  ViewerSample.swift
//  KalsmritikoshViewer
//
//  iOS gap analysis 2026-12-13, C10 — a fictional sample archive bundled with the app (SampleArchive.json), so a person
//  with only a phone can open it, search it, select a quoted passage and remove it, without a Mac or a sync folder.
//  Read-only; it never mixes with a real archive.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh   // the test target compiles this file too; SyncCore's types come from the app module there
#endif

nonisolated struct ViewerSample: Decodable, Sendable, Hashable {
    struct Document: Decodable, Sendable, Hashable, Identifiable {
        let id: String
        let title: String
        let pages: [String]
    }
    struct Hit: Sendable, Hashable, Identifiable {
        let document: Document
        let occurrence: QuoteOccurrence
        var id: String { document.id + "#\(occurrence.index)" }
    }

    let title: String
    let notice: String
    let documents: [Document]

    static let resource = "SampleArchive"
    /// Set when the person removed the sample (it is bundled, so removing hides it and forgets anything kept about it).
    static let removedKey = "kalsmritikosh.viewer.sample.removed"

    static func load(from data: Data) throws -> ViewerSample { try JSONDecoder().decode(ViewerSample.self, from: data) }

    static func bundled(_ bundle: Bundle = .main) -> ViewerSample? {
        guard let url = bundle.url(forResource: resource, withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? load(from: data)
    }

    /// Every occurrence of the words in every sample document (exact words, line breaks ignored), in document order.
    func search(_ query: String) -> [Hit] {
        documents.flatMap { d in QuoteFinder.occurrences(of: query, in: d.pages, paged: d.pages.count > 1).map { Hit(document: d, occurrence: $0) } }
    }

    /// The sample's own digest for a document (its text), so a sample quote is anchored like a real one.
    func digest(_ d: Document) -> String { SyncCrypto.sha256Hex(Data(d.pages.joined(separator: "\u{0C}").utf8)) }
}
