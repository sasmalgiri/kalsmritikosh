//
//  IWorkLoader.swift
//  Kalsmritikosh
//
//  Release list A2 (2026-12-21) — Keynote, Pages and Numbers documents (iWork 2013+ single files): their text, read by
//  IWorkText (the person's text objects, never the theme or a template's placeholder words), one paragraph per line,
//  under the internal file it came from. Read only with "More file types" on (Settings ▸ Modules); off, the registry
//  does not register this loader and the files are kept with custody, not read. A folder-package or pre-2013 document
//  is not a single ZIP file and is said to be unreadable, never stored as empty text.
//

import Foundation
import os

public nonisolated struct IWorkLoader: Ingestor {
    public let supportedTypes: Set<SourceType> = [.keynote, .pages, .numbers]

    public nonisolated init() {}

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        guard ProductModuleFlags.isEnabled(.extraParsers) else { throw IngestorError.unsupportedType(type) }
        let reading: IWorkText.Reading
        do {
            reading = try IWorkText.read(zip: ZIPReader(url: url))
        } catch {
            KalsmritikoshLog.ingestion.notice("iWork: not a single-file document: \(String(describing: error), privacy: .public)")
            throw IngestorError.parseFailure(url, reason: "not a single-file \(type.rawValue) document (a folder package or a pre-2013 file is not read)")
        }
        let content = reading.sections.flatMap(\.paragraphs).joined(separator: "\n")
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw IngestorError.empty(url) }
        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: content,
            metadata: [
                "filename": AnyCodable(.string(url.lastPathComponent)),
                "loader": AnyCodable(.string("iwork-text")),
                "sections": AnyCodable(.int(Int64(reading.sections.count))),
                "unreadableParts": AnyCodable(.int(Int64(reading.unreadableParts)))
            ],
            confidence: reading.unreadableParts == 0 ? .high : .medium
        )
    }
}
