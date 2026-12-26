//
//  DocxStructuralParser.swift
//  Kalsmritikosh
//
//  A3 — DOCX into typed EvidenceBlocks. Walks the OOXML parts in order
//  (header → body → footnotes → endnotes → footer) and emits headings (with a
//  live section path), list items, paragraphs and tables as distinct blocks —
//  header/footer parts as boilerplate. Reuses the ZIP reader + entity decoding
//  from the DOCX loader; deterministic, no LLM.
//

import Foundation
import CryptoKit

public nonisolated struct DocxStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> { [.docx] }
    public nonisolated var parserName: String { "docx-ooxml" }
    /// "2" — W3 (2026-12-18): embedded pictures inventoried, marked unexamined.
    /// "3" — format coverage D11 (2026-12-21): embedded pictures are read as their own documents (the loader takes them
    /// out, OfficeEmbeddedImages.plan); only those not read stay unexamined. A .docx read before is read again once.
    public nonisolated var parserVersion: String { "3" }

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

        // Read the DOCX ZIP from the in-memory bytes.
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("docx-\(UUID().uuidString).docx")
        // S17 (PERF-08); deep dive 2026-11-14 batch 1 — the space is reserved while the copy exists.
        let scratch = try DiskSpaceCheck.reserveScratch(Int64(data.count), for: "a file being read")
        defer { scratch.release() }
        try data.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var warnings: [ParserWarning] = []
        var rawBlocks: [(kind: EvidenceBlockKind, text: String, section: [String], parent: UUID?, boilerplate: Bool)] = []
        // W3 (2026-12-18) — embedded pictures: raw block index → (part, relationship id, resolved package path).
        var pictures: [Int: (part: String, relationID: String, target: String?)] = [:]
        var entryNames: [String] = []
        var picturePlan: [String: OfficeEmbeddedImages.Disposition] = [:]

        do {
            let zip = try ZIPReader(url: tmp)
            let entries = try zip.entries()
            entryNames = entries.map(\.name)
            // D11 — which pictures are read as their own documents (the same plan the content loader stages).
            let sizes = Dictionary(entries.map { ($0.name, $0.uncompressedSize) }) { a, _ in a }
            picturePlan = OfficeEmbeddedImages.plan(pictures: OfficeEmbeddedImages.mediaPictures(entries: entryNames, mediaPrefix: "word/media/"),
                                                    size: { sizes[$0] }, read: { try zip.read($0) })
            let parts = entries.map(\.name).filter { name in
                name == "word/document.xml" ||
                name.hasPrefix("word/header") || name.hasPrefix("word/footer") ||
                name == "word/endnotes.xml" || name == "word/footnotes.xml"
            }.sorted { Self.partOrder($0) < Self.partOrder($1) }

            guard !parts.isEmpty else {
                return Self.empty(documentID, logicalSourceID, sourceVersionID, filename, hash, [
                    ParserWarning(severity: .error, code: "docx.no_document",
                                  message: "No word/document.xml in DOCX.")
                ], .corrupt)
            }

            for part in parts {
                let partKind = Self.partKind(part)
                let xml = try zip.read(part)
                let delegate = OOXMLBlockDelegate(partKind: partKind)
                let parser = XMLParser(data: xml)
                parser.shouldResolveExternalEntities = false   // IN-10: never fetch or read an external entity
                parser.delegate = delegate
                if parser.parse() {
                    let offset = rawBlocks.count
                    if !delegate.pictureRelationIDs.isEmpty {
                        let relsPath = OfficeEmbeddedImages.relsPath(for: part)
                        let rels = entryNames.contains(relsPath)
                            ? OfficeEmbeddedImages.relationships(String(decoding: try zip.read(relsPath), as: UTF8.self)) : [:]
                        for (index, rid) in delegate.pictureRelationIDs {
                            let target = rels[rid].flatMap { $0.external ? nil : OfficeEmbeddedImages.resolve(target: $0.target, from: part) }
                            pictures[offset + index] = (part, rid, target)
                        }
                    }
                    rawBlocks.append(contentsOf: delegate.blocks)
                } else {
                    warnings.append(ParserWarning(code: "docx.part_parse_failed",
                                                  message: "Failed to parse \(part).", context: part))
                }
            }
        } catch {
            return Self.empty(documentID, logicalSourceID, sourceVersionID, filename, hash, [
                ParserWarning(severity: .error, code: "docx.unreadable",
                              message: "\(error)")
            ], .corrupt)
        }

        // Assemble EvidenceBlocks with ordinals + confidence (native = 1.0).
        var blocks: [EvidenceBlock] = []
        var sawTitle = false
        var bodyPictures = 0, decorativePictures = 0
        var placed: Set<String> = []
        for (i, rb) in rawBlocks.enumerated() {
            var kind = rb.kind
            if kind == .documentTitle {
                if sawTitle { kind = .sectionHeading } else { sawTitle = true }
            }
            // W3 — an embedded picture: listed where it sits; D11 — read as its own document, or marked unexamined.
            if kind == .image, let picture = pictures[i] {
                let disposition = picture.target.flatMap { picturePlan[$0] }
                if OfficeEmbeddedImages.countsAsNotRead(disposition) { if rb.boilerplate { decorativePictures += 1 } else { bodyPictures += 1 } }
                if let t = picture.target { placed.insert(t) }
                blocks.append(EvidenceBlock(
                    documentID: documentID, sourceVersionID: sourceVersionID, ordinal: i, kind: .image, rawText: "",
                    locator: SourceLocator(sectionPath: rb.section.isEmpty ? nil : rb.section, paragraphIndex: i),
                    extractionMethod: .native, extractionConfidence: 1.0,
                    attributes: OfficeEmbeddedImages.attributes(target: picture.target ?? "", part: picture.part, relationID: picture.relationID,
                                                                placement: rb.boilerplate ? "page header or footer" : "paragraph \(i)",
                                                                disposition: disposition, parent: filename)
                ))
                continue
            }
            blocks.append(EvidenceBlock(
                documentID: documentID,
                sourceVersionID: sourceVersionID,
                ordinal: i,
                kind: kind,
                rawText: rb.text,
                locator: SourceLocator(sectionPath: rb.section.isEmpty ? nil : rb.section,
                                       paragraphIndex: i),
                extractionMethod: .native,
                extractionConfidence: 1.0
            ))
        }

        // W3 — media in the package no picture places is listed too (unexamined, placement unknown).
        var ordinal = blocks.count
        for path in OfficeEmbeddedImages.unplacedMedia(entries: entryNames, mediaPrefix: "word/media/", placed: placed) {
            let disposition = picturePlan[path]
            if OfficeEmbeddedImages.countsAsNotRead(disposition) { bodyPictures += 1 }
            blocks.append(EvidenceBlock(
                documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal, kind: .image, rawText: "",
                locator: SourceLocator(archiveMemberPath: path), extractionMethod: .native,
                attributes: OfficeEmbeddedImages.attributes(target: path, part: "", relationID: nil, placement: "not placed in the document",
                                                            disposition: disposition, parent: filename)))
            ordinal += 1
        }
        if let w = OfficeEmbeddedImages.warning(prefix: "docx", bodyCount: bodyPictures, decorativeCount: decorativePictures, plan: picturePlan) { warnings.append(w) }
        let hasText = blocks.contains { $0.kind != .image }
        let degraded = warnings.contains { $0.severity != .info }
        let status: ExtractionStatus = blocks.isEmpty ? .empty
            : (!hasText ? .partial : (degraded ? .partial : .complete))
        return ParsedDocument(
            id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
            filename: filename, detectedType: .docx,
            mimeType: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            contentHash: hash,
            metadata: bodyPictures + decorativePictures > 0
                ? ["embeddedImagesUnexamined": AnyCodable(.int(Int64(bodyPictures + decorativePictures)))] : [:],
            blocks: blocks, warnings: warnings, extractionStatus: status
        )
    }

    private static func empty(_ id: UUID, _ logical: UUID, _ version: UUID, _ filename: String,
                              _ hash: String, _ warnings: [ParserWarning], _ status: ExtractionStatus) -> ParsedDocument {
        ParsedDocument(id: id, logicalSourceID: logical, sourceVersionID: version, filename: filename,
                       detectedType: .docx, contentHash: hash, blocks: [], warnings: warnings, extractionStatus: status)
    }

    static func partOrder(_ name: String) -> Int {
        if name.hasPrefix("word/header") { return 0 }
        if name == "word/document.xml" { return 1 }
        if name == "word/footnotes.xml" { return 2 }
        if name == "word/endnotes.xml" { return 3 }
        if name.hasPrefix("word/footer") { return 4 }
        return 5
    }

    static func partKind(_ name: String) -> OOXMLBlockDelegate.PartKind {
        if name.hasPrefix("word/header") { return .header }
        if name.hasPrefix("word/footer") { return .footer }
        if name == "word/footnotes.xml" { return .footnotes }
        if name == "word/endnotes.xml" { return .endnotes }
        return .body
    }
}

// MARK: - OOXMLBlockDelegate

/// XMLParser delegate that emits TYPED evidence blocks (not markdown) from a
/// DOCX part, tracking heading depth as a live section path.
// Deep dive 2026-11-14 batch 1 — nonisolated like its parser: created and driven off the main thread.
nonisolated final class OOXMLBlockDelegate: NSObject, XMLParserDelegate {
    enum PartKind { case body, header, footer, footnotes, endnotes }

    private let partKind: PartKind
    private(set) var blocks: [(kind: EvidenceBlockKind, text: String, section: [String], parent: UUID?, boilerplate: Bool)] = []
    /// W3 — block index of each embedded picture (an `.image` block) → its relationship id.
    private(set) var pictureRelationIDs: [Int: String] = [:]

    private var paragraph = ""
    private var headingLevel = 0
    private var isListItem = false
    private var section: [String] = []
    private var capturing = false
    private var stack: [String] = []
    private var tableRows: [[String]] = []
    private var tableRow: [String] = []
    private var cell = ""

    init(partKind: PartKind) { self.partKind = partKind }

    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        let local = Self.local(e)
        stack.append(local)
        switch local {
        case "p": paragraph = ""; headingLevel = 0; isListItem = false
        case "pStyle":
            if let val = a["w:val"] ?? a["val"], val.hasPrefix("Heading") {
                headingLevel = max(1, min(6, Int(val.dropFirst("Heading".count)) ?? 1))
            }
        case "numPr": isListItem = true
        case "t": capturing = true
        case "br": paragraph.append("\n")
        case "tab": paragraph.append("\t")
        case "tbl": tableRows = []
        case "tr": tableRow = []
        case "tc": cell = ""
        case "blip", "imagedata":
            // W3 — a picture: listed in place (before the paragraph that holds it), header/footer ones as boilerplate.
            if let rid = a["r:embed"] ?? a["r:id"] {
                blocks.append((.image, "", section, nil, partKind == .header || partKind == .footer))
                pictureRelationIDs[blocks.count - 1] = rid
            }
        default: break
        }
    }

    func parser(_ p: XMLParser, foundCharacters s: String) {
        guard capturing else { return }
        if stack.contains("tc") { cell.append(s) } else { paragraph.append(s) }
    }

    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
        let local = Self.local(e)
        switch local {
        case "t": capturing = false
        case "p":
            let text = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { emitParagraph(text) }
            paragraph = ""; headingLevel = 0; isListItem = false
        case "tc": tableRow.append(cell.trimmingCharacters(in: .whitespacesAndNewlines)); cell = ""
        case "tr": tableRows.append(tableRow); tableRow = []
        case "tbl": emitTable()
        default: break
        }
        if !stack.isEmpty { stack.removeLast() }
    }

    private func emitParagraph(_ text: String) {
        switch partKind {
        case .header: blocks.append((.pageHeader, text, section, nil, true)); return
        case .footer: blocks.append((.pageFooter, text, section, nil, true)); return
        case .footnotes: blocks.append((.footnote, text, section, nil, false)); return
        case .endnotes: blocks.append((.endnote, text, section, nil, false)); return
        case .body: break
        }
        if headingLevel > 0 {
            // Maintain a heading-depth section path.
            if section.count >= headingLevel { section.removeSubrange((headingLevel - 1)..<section.count) }
            while section.count < headingLevel - 1 { section.append("") }
            section.append(text)
            let kind: EvidenceBlockKind = headingLevel == 1 ? .documentTitle : .sectionHeading
            blocks.append((kind, text, section, nil, false))
        } else if isListItem {
            blocks.append((.listItem, text, section, nil, false))
        } else {
            blocks.append((.paragraph, text, section, nil, false))
        }
    }

    private func emitTable() {
        guard !tableRows.isEmpty else { return }
        let rendered = tableRows.map { $0.joined(separator: " | ") }.joined(separator: "\n")
        let tableID = UUID()
        blocks.append((.table, rendered, section, nil, false))
        for row in tableRows where !row.allSatisfy({ $0.isEmpty }) {
            blocks.append((.tableRow, row.joined(separator: " | "), section, tableID, false))
        }
        tableRows = []
    }

    static func local(_ qualified: String) -> String {
        if let i = qualified.firstIndex(of: ":") { return String(qualified[qualified.index(after: i)...]) }
        return qualified
    }
}
