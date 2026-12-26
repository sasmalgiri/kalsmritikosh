//
//  SpreadsheetLoader.swift
//  Kalsmritikosh
//
//  CSV (full), ODS (ZIP + content.xml), and XLSX (Office Open XML —
//  ZIP + `xl/sharedStrings.xml` + `xl/worksheets/sheet*.xml`).
//
//  Legacy binary .xls (BIFF) remains a metadata-only stub — proper
//  support requires an OLE2 / BIFF parser.
//

import Foundation

public nonisolated struct SpreadsheetLoader: Ingestor {
    public let supportedTypes: Set<SourceType> = [.csv, .xlsx, .xls, .ods]

    public nonisolated init() {}

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        switch type {
        case .csv:
            return try ingestCSV(at: url)
        case .xlsx:
            return try ingestXLSX(at: url)
        case .ods:
            return try ingestODS(at: url)
        case .xls:
            // Phase 2 — legacy .xls (BIFF8 / OLE2). Reconstruct real sheets/rows/
            // cells via XlsStructuralParser; the same parser runs again in the
            // structural pass to persist typed blocks that drive evidence-first
            // chunking. Never DROP an unreadable legacy file (audit: partial, not
            // dropped) — produce a KO tagged with the extraction status.
            let attrs = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
            let size = (attrs[.size] as? Int64) ?? 0
            let data = (try? Data(contentsOf: url, options: .mappedIfSafe)) ?? Data()
            let parsed = try? await XlsStructuralParser().parse(
                data: data, filename: url.lastPathComponent, type: .xls,
                logicalSourceID: UUID(), sourceVersionID: UUID())
            let text = (parsed?.blocks.map(\.rawText).joined(separator: "\n") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let statusStr = (parsed?.extractionStatus ?? .empty).rawValue
            let partial = (parsed?.extractionStatus ?? .empty) != .complete
            return KnowledgeObject(
                sourceFile: url,
                sourceType: .xls,
                content: text,
                metadata: [
                    "filename": AnyCodable(.string(url.lastPathComponent)),
                    "binarySize": AnyCodable(.int(size)),
                    "loader": AnyCodable(.string("xls-structural")),
                    "extractionStatus": AnyCodable(.string(statusStr)),
                    "extractionPartial": AnyCodable(.bool(partial))
                ],
                confidence: text.isEmpty ? .low : (partial ? .medium : .high)
            )
        default:
            throw IngestorError.unsupportedType(type)
        }
    }

    private func ingestCSV(at url: URL) throws -> KnowledgeObject {
        let data: Data
        // Unified path IN-27 (owner 2026-11-22, round 2) — not tested yet: C-6 size cap.
        try PlainTextSizeCap.check(url, kind: "csv")
        // Speed PERF-24 (owner 2026-11-23) — not tested yet: a memory-mapped read (pages in on demand), not a heap copy.
        do { data = try Data(contentsOf: url, options: .mappedIfSafe) } catch {
            throw IngestorError.unreadable(url, underlying: error)
        }
        // D9: the shared decoder (the same text the CSV structural parser reads), not lossy UTF-8.
        let decoded = TextEncodingDecoder.decode(data)
        let raw = decoded.text
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw IngestorError.empty(url)
        }
        var normalized = raw
        if normalized.hasPrefix("\u{FEFF}") { normalized.removeFirst() }
        normalized = normalized.replacingOccurrences(of: "\r\n", with: "\n")
        var metadata: [String: AnyCodable] = [
            "filename": AnyCodable(.string(url.lastPathComponent)),
            // F30 — count CSV records (CR / LF / CRLF, quoted newlines), not raw lines.
            "rowCount": AnyCodable(.int(Int64(CSVRowReader.rows(normalized)
                .filter { !($0.count == 1 && $0[0].isEmpty) }.count)))
        ]
        metadata.merge(decoded.provenanceMetadata) { _, new in new }
        if decoded.isGuessed {
            metadata["extractionStatus"] = AnyCodable(.string(ExtractionStatus.partial.rawValue))
            metadata["extractionPartial"] = AnyCodable(.bool(true))
        }
        return KnowledgeObject(
            sourceFile: url,
            sourceType: .csv,
            content: normalized,
            metadata: metadata
        )
    }

    private func ingestXLSX(at url: URL) throws -> KnowledgeObject {
        let zip = try ZIPReader(url: url)
        let entries = try zip.entries()

        // Pull shared strings (XLSX cells can reference an indexed string
        // table instead of writing the text inline).
        var sharedStrings: [String] = []
        if entries.contains(where: { $0.name == "xl/sharedStrings.xml" }) {
            let data = try zip.read("xl/sharedStrings.xml")
            sharedStrings = parseSharedStrings(data)
        }

        // Inspired by openpyxl: workbook.xml maps internal sheet ids to
        // user-visible names ("Sheet1" / "Q1 2024 numbers"). Without
        // this, headers in the KO content are useless paths like
        // "xl/worksheets/sheet1.xml". With it, downstream entity
        // extraction sees real section names.
        // F31 — the SAME workbook-order / relationship-resolved sheet list the structural
        // parser uses (the Nth <sheet> is not necessarily sheetN.xml).
        let names = entries.map(\.name)
        let sheets = XLSXStructuralParser.orderedSheets(
            workbook: names.contains("xl/workbook.xml") ? try zip.read("xl/workbook.xml") : nil,
            relationships: names.contains("xl/_rels/workbook.xml.rels") ? try zip.read("xl/_rels/workbook.xml.rels") : nil,
            entries: names)
        guard !sheets.isEmpty else {
            throw IngestorError.parseFailure(url, reason: "no worksheets in XLSX")
        }

        var lines: [String] = []
        for sheet in sheets {
            let data = try zip.read(sheet.path)
            lines.append("# \(sheet.name)")
            lines.append("")
            let tableLines = parseSheetAsMarkdownTable(data, sharedStrings: sharedStrings)
            lines.append(contentsOf: tableLines)
            lines.append("")
        }
        let content = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if content.isEmpty { throw IngestorError.empty(url) }
        return KnowledgeObject(
            sourceFile: url,
            sourceType: .xlsx,
            content: content,
            metadata: [
                "filename": AnyCodable(.string(url.lastPathComponent)),
                "loader": AnyCodable(.string("xlsx-ooxml-v3")),
                "sheetCount": AnyCodable(.int(Int64(sheets.count)))
            ].merging(OfficeEmbeddedImages.stagedMetadata(zip: zip, entries: entries, mediaPrefix: "xl/media/",
                                                          parent: url.lastPathComponent)) { a, _ in a }   // D11 — the pictures inside
        )
    }

    private func ingestODS(at url: URL) throws -> KnowledgeObject {
        let zip = try ZIPReader(url: url)
        let data = try zip.read("content.xml")
        let content = DocxLoader.stripTags(String(decoding: data, as: UTF8.self))
        if content.isEmpty { throw IngestorError.empty(url) }
        return KnowledgeObject(
            sourceFile: url,
            sourceType: .ods,
            content: content,
            metadata: [
                "filename": AnyCodable(.string(url.lastPathComponent)),
                "loader": AnyCodable(.string("ods-opendocument"))
            ]
        )
    }

    private func binaryStub(at url: URL, type: SourceType, note: String, stubTag: String) -> KnowledgeObject {
        let attrs = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
        let size = (attrs[.size] as? Int64) ?? 0
        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: note,
            metadata: [
                "filename": AnyCodable(.string(url.lastPathComponent)),
                "binarySize": AnyCodable(.int(size)),
                "loaderStub": AnyCodable(.string(stubTag))
            ],
            confidence: .low
        )
    }

    // MARK: - XLSX XML parsing

    /// Reads <si><t>...</t></si> entries from sharedStrings.xml. Cheap
    /// streaming scan; doesn't need a full XML parser.
    private func parseSharedStrings(_ data: Data) -> [String] {
        let xml = String(decoding: data, as: UTF8.self)
        var strings: [String] = []
        var cursor = xml.startIndex
        while cursor < xml.endIndex {
            guard let siOpen = xml.range(of: "<si", range: cursor..<xml.endIndex),
                  let siClose = xml.range(of: "</si>", range: siOpen.upperBound..<xml.endIndex)
            else { break }
            let block = String(xml[siOpen.upperBound..<siClose.lowerBound])
            // Strip <t> wrapping; concatenate all text runs.
            let plain = DocxLoader.stripTags(block)
            strings.append(plain)
            cursor = siClose.upperBound
        }
        return strings
    }

    /// Reads sheet rows and emits a markdown table. The first row is
    /// treated as the header. Inspired by openpyxl + markitdown: real
    /// spreadsheet ingestion preserves the table boundary so downstream
    /// NER + Chunker can treat each row as a structured record (and the
    /// brain can answer "what's in the X column?" questions). Falls
    /// back to no table when the sheet has no rows. F31 — rows come from the
    /// shared `XLSXStructuralParser.parseSheet`, so a sparse row keeps its
    /// columns and a formula cell shows its cached value, not formula + value.
    private func parseSheetAsMarkdownTable(_ data: Data, sharedStrings: [String]) -> [String] {
        let rows = XLSXStructuralParser.parseSheet(data, sharedStrings: sharedStrings, formats: [:])
            .map(\.values)
            .filter { $0.contains { !$0.isEmpty } }
        guard !rows.isEmpty else { return [] }
        let widest = rows.map(\.count).max() ?? 0
        guard widest > 0 else { return [] }
        let normalized = rows.map { row in
            row + Array(repeating: "", count: max(0, widest - row.count))
        }
        var out: [String] = []
        out.append("| " + normalized[0].joined(separator: " | ") + " |")
        out.append("|" + String(repeating: " --- |", count: widest))
        for row in normalized.dropFirst() {
            out.append("| " + row.joined(separator: " | ") + " |")
        }
        return out
    }
}
