//
//  CSVStructuralParser.swift
//  Kalsmritikosh
//
//  A3 — CSV into structured spreadsheet EvidenceBlocks (not a flattened blob).
//  Emits one spreadsheetSheet block (headers + shape) and one spreadsheetRow
//  block per row carrying its cells (JSON) with a row/sheet locator, so exact
//  cell / row / sum / filter queries can be answered DETERMINISTICALLY (no LLM)
//  by reading the persisted cells. RFC-4180 aware: quoted fields, escaped
//  quotes, and newlines inside quotes are handled.
//

import Foundation
import CryptoKit

public nonisolated struct CSVStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> { [.csv] }
    public nonisolated var parserName: String { "csv" }
    /// "2" — F30: CRLF / CR row endings split rows (v1 collapsed a Windows CSV into one row).
    public nonisolated var parserVersion: String { "2" }

    public nonisolated init() {}

    public func parse(
        data: Data,
        filename: String,
        type: SourceType,
        logicalSourceID: UUID,
        sourceVersionID: UUID
    ) async throws -> ParsedDocument {
        let documentID = UUID()
        let hash = StructuralDigest.sha256(data)   // Speed PERF-24 (owner 2026-11-23) — not tested yet: the intake digest when these are its bytes
        // D9: the shared decoder (BOM / UTF-8 / UTF-16 / Shift_JIS / GB 18030 / EUC-KR / Windows-1252), not lossy UTF-8.
        let decoded = TextEncodingDecoder.decode(data)
        var text = decoded.text
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let rows = Self.parseCSV(text)
        let sheetName = (filename as NSString).deletingPathExtension

        guard !rows.isEmpty, rows.contains(where: { !$0.allSatisfy(\.isEmpty) }) else {
            return ParsedDocument(
                id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
                filename: filename, detectedType: .csv, mimeType: "text/csv", contentHash: hash,
                metadata: decoded.provenanceMetadata, blocks: [], extractionStatus: .empty
            )
        }

        let headers = rows[0]
        let columnCount = rows.map(\.count).max() ?? 0
        var blocks: [EvidenceBlock] = []
        var ordinal = 0

        // Sheet block: shape + headers (in attributes for the deterministic path).
        blocks.append(EvidenceBlock(
            documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
            kind: .spreadsheetSheet,
            rawText: "Sheet \"\(sheetName)\": \(rows.count) rows × \(columnCount) columns",
            locator: SourceLocator(sheet: sheetName),
            extractionMethod: .native,
            attributes: [
                "rowCount": AnyCodable(.int(Int64(rows.count))),
                "columnCount": AnyCodable(.int(Int64(columnCount))),
                "headers": AnyCodable(.array(headers.map { .string($0) }))
            ]
        ))
        ordinal += 1

        for (r, row) in rows.enumerated() {
            if row.allSatisfy(\.isEmpty) { continue }
            let padded = row + Array(repeating: "", count: max(0, columnCount - row.count))
            blocks.append(EvidenceBlock(
                documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                kind: .spreadsheetRow,
                rawText: padded.joined(separator: " | "),
                locator: SourceLocator(row: r, sheet: sheetName),
                extractionMethod: .native,
                attributes: [
                    "row": AnyCodable(.int(Int64(r))),
                    "isHeader": AnyCodable(.bool(r == 0)),
                    "cells": AnyCodable(.array(padded.map { .string($0) }))
                ]
            ))
            ordinal += 1
        }

        return ParsedDocument(
            id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
            filename: filename, detectedType: .csv, mimeType: "text/csv", contentHash: hash,
            metadata: decoded.provenanceMetadata, blocks: blocks,
            warnings: decoded.encodingWarning.map { [$0] } ?? [],
            extractionStatus: decoded.adjusted(.complete)
        )
    }

    // MARK: - RFC-4180 CSV parser (pure)

    /// Parse CSV text into rows of string cells. Handles quoted fields,
    /// escaped quotes (""), and newlines inside quotes. Accepts CRLF, LF and CR
    /// through the shared `CSVRowReader` (F30).
    static func parseCSV(_ text: String) -> [[String]] {
        CSVRowReader.rows(text)
    }
}
