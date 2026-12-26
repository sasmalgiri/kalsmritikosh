//
//  ParserCapabilityManifest.swift
//  Kalsmritikosh
//
//  PAR-001 — the parser capability manifest. Generated FROM CODE (the parser
//  registry), never hand-maintained, so the advertised format matrix cannot drift
//  from what the app can actually do. Each SourceType is classified per the locked
//  product contract's support states:
//
//    FULL           — a structural parser recovers structure + exact locators.
//    PARTIAL        — recovered, but with disclosed limits (here: OCR-dependent formats,
//                     whose fidelity depends on image quality).
//    PRESERVED-ONLY — no parser; identity/metadata retained, content not interpretable.
//    DEFERRED       — recognized but processing intentionally postponed (audio/video).
//
//  Marketing/UX must read coverage from this manifest, not from prose (GOV / §5 of the
//  locked contract). A format may only be advertised "Supported" once it is FULL *and*
//  release-verified by fixtures (PAR-010).
//

import Foundation

public enum ParserCoverage: String, Codable, Sendable {
    case full = "FULL"
    case partial = "PARTIAL"
    case preservedOnly = "PRESERVED-ONLY"
    case deferred = "DEFERRED"
}

public struct ParserCapabilityEntry: Codable, Sendable, Hashable {
    public let sourceType: String
    public let category: String
    public let coverage: ParserCoverage
    public let parserName: String?
    public let parserVersion: String?
}

public nonisolated struct ParserCapabilityManifest: Sendable {

    /// Build the manifest from a registry. Types the registry parses are FULL (or
    /// PARTIAL when OCR-dependent); media types are DEFERRED; everything else the app
    /// recognizes is PRESERVED-ONLY.
    public nonisolated static func generate(registry: StructuralParserRegistry) -> [ParserCapabilityEntry] {
        // Which parser (if any) handles each type, read from code.
        var byType: [SourceType: (name: String, version: String)] = [:]
        for cap in registry.capabilities {
            for t in cap.types { byType[t] = (cap.name, cap.version) }
        }

        return SourceType.allCases
            .filter { $0 != .unknown }
            .sorted { $0.rawValue < $1.rawValue }
            .map { type in
                let category = String(describing: type.category)
                if let p = byType[type] {
                    return ParserCapabilityEntry(
                        sourceType: type.rawValue,
                        category: category,
                        coverage: (Self.isOCRDependent(type) || Self.isContentUninterpreted(type))
                            ? .partial : .full,
                        parserName: p.name,
                        parserVersion: p.version)
                }
                let coverage: ParserCoverage = Self.isMedia(type) ? .deferred : .preservedOnly
                return ParserCapabilityEntry(
                    sourceType: type.rawValue,
                    category: category,
                    coverage: coverage,
                    parserName: nil,
                    parserVersion: nil)
            }
    }

    // MARK: - USF-M1 — derived from the ONE universal parser registry

    /// A richer manifest entry generated from the universal parser platform (USF-M1 §14).
    public struct UniversalEntry: Codable, Sendable, Hashable {
        public let sourceType: String
        public let category: String
        public let pluginID: String
        public let pluginVersion: String
        public let executionMode: String
        public let coverage: ParserCoverage
        public let producesStructure: Bool
        public let requiresOCR: Bool
        public let declaredSurfaces: [String]
    }

    /// Generate the capability matrix from the UniversalParserRegistry — the single routing
    /// authority — so marketing/support coverage cannot drift from what actually routes.
    public nonisolated static func generate(registry: UniversalParserRegistry) -> [UniversalEntry] {
        SourceType.allCases
            .filter { $0 != .unknown }
            .sorted { $0.rawValue < $1.rawValue }
            .compactMap { type in
                guard let p = registry.plugin(for: type) else { return nil }
                let coverage: ParserCoverage
                switch p.executionMode {
                case .deferred: coverage = .deferred
                case .container, .preservedOnly: coverage = .preservedOnly
                case .immediate:
                    if Self.isMedia(type) {
                        // Transcription is ON for this type: speech becomes citable text, but a
                        // recording has no document structure and ASR is approximate — PARTIAL is
                        // the honest word. (OFF, the plugin is deferred and reported as such.)
                        coverage = p.capabilities.declaredSurfaces.contains(.text) ? .partial : .preservedOnly
                    } else if Self.isContentUninterpreted(type) {
                        // Structure IS produced (dated, citable records), but the
                        // record content is not interpreted — see the helper.
                        coverage = .partial
                    } else {
                        coverage = p.capabilities.producesStructure ? (p.capabilities.requiresOCR ? .partial : .full) : .preservedOnly
                    }
                }
                return UniversalEntry(
                    sourceType: type.rawValue, category: String(describing: type.category),
                    pluginID: p.pluginID, pluginVersion: p.pluginVersion, executionMode: p.executionMode.rawValue,
                    coverage: coverage, producesStructure: p.capabilities.producesStructure,
                    requiresOCR: p.capabilities.requiresOCR,
                    declaredSurfaces: p.capabilities.declaredSurfaces.map(\.rawValue).sorted())
            }
    }

    /// Human-readable coverage matrix generated from the universal registry (SUPPORTED_SOURCES.md).
    public nonisolated static func renderMarkdown(registry: UniversalParserRegistry) -> String {
        let entries = generate(registry: registry)
        var out = "| Format | Category | Coverage | Plugin | Version | Mode |\n|---|---|---|---|---|---|\n"
        for e in entries {
            out += "| \(e.sourceType) | \(e.category) | \(e.coverage.rawValue) | \(e.pluginID) | \(e.pluginVersion) | \(e.executionMode) |\n"
        }
        let full = entries.filter { $0.coverage == .full }.count
        let partial = entries.filter { $0.coverage == .partial }.count
        let deferred = entries.filter { $0.coverage == .deferred }.count
        let preserved = entries.filter { $0.coverage == .preservedOnly }.count
        out += "\n_Generated from the universal parser registry: \(full) FULL, \(partial) PARTIAL, "
            + "\(deferred) DEFERRED, \(preserved) PRESERVED-ONLY._\n"
        return out
    }

    // MARK: - IN-04 — the processing matrix (native parsing · preview · OCR · original · processing)

    /// How the source inspector shows a file inline. Mirrors `SourceViewer`'s modes exactly: PDFKit for PDF, a
    /// text view for the plain-text-like extensions, otherwise the file opens in another app (no in-app preview).
    public nonisolated enum PreviewRendering: String, Sendable, Codable, Hashable {
        case pdfPages = "PDF pages in the app"
        case text = "text in the app"
        case externalApp = "opens in another app"
    }

    /// The extensions `SourceViewer` renders as text (its `isPlainTextLike` list).
    public nonisolated static let textPreviewExtensions: Set<String> = ["txt", "md", "markdown", "csv", "log", "json", "xml", "html", "eml"]

    /// The inline preview for a file extension (SourceViewer should read this rather than keep its own list).
    public nonisolated static func inlinePreview(pathExtension: String) -> PreviewRendering {
        let ext = pathExtension.lowercased()
        if ext == "pdf" { return .pdfPages }
        return textPreviewExtensions.contains(ext) ? .text : .externalApp
    }

    /// One row of the processing matrix: what the app does with a file, column by column.
    public nonisolated struct ProcessingRow: Codable, Sendable, Hashable {
        public let format: String
        /// "structured (exact locators)", "text only" or "none".
        public let nativeParsing: String
        public let preview: PreviewRendering
        /// "scanned pages", "images", "speech (on-device)" or "none".
        public let recognition: String
        /// The original is always accounted for: hash, size and type are recorded at intake before any reading.
        public let original: String
        /// FULL · PARTIAL · TEXT-ONLY · CONTAINER · DEFERRED · PRESERVED-ONLY · UNSUPPORTED.
        public let processing: String
    }

    /// The wording of the "original" column — the same for every row, because intake records custody before
    /// any reader runs (a parse failure never loses the original's identity).
    public nonisolated static let originalAccounting = "hash + size + type recorded; copy kept in managed mode"

    /// The processing matrix generated from the ONE routing registry, plus a final row for any file the app
    /// does not recognise (an arbitrary attachment): it is accounted for and kept, never claimed as read.
    public nonisolated static func processingMatrix(registry: UniversalParserRegistry) -> [ProcessingRow] {
        var rows: [ProcessingRow] = SourceType.allCases
            .filter { $0 != .unknown }
            .sorted { $0.rawValue < $1.rawValue }
            .compactMap { type in
                guard let p = registry.plugin(for: type) else { return nil }
                let caps = p.capabilities
                let speech = Self.isMedia(type) && caps.declaredSurfaces.contains(.text)
                let processing: String
                switch p.executionMode {
                case .deferred: processing = "DEFERRED"
                case .preservedOnly: processing = "PRESERVED-ONLY"
                case .container:
                    // A recognised archive with no decoder (RAR always; 7z unless "More file types" is on) is kept
                    // with custody but its members are NOT read.
                    // Unified path IN-24 (owner 2026-11-22, round 2) — not tested yet: RAR/7z via the system libarchive.
                    let native = type == .zip || ((type == .rar || type == .sevenZip) && SystemArchiveLibrary.isAvailable)
                        || (type == .sevenZip && ProductModuleFlags.isEnabled(.extraParsers))
                    processing = native ? "CONTAINER" : "UNSUPPORTED"
                case .immediate:
                    if speech || caps.requiresOCR || Self.isContentUninterpreted(type) { processing = "PARTIAL" }
                    else { processing = caps.producesStructure ? "FULL" : "TEXT-ONLY" }
                }
                let parsing = p.executionMode != .immediate ? "none"
                    : (caps.producesStructure ? "structured (exact locators)" : "text only")
                let recognition: String
                if speech { recognition = "speech (on-device)" }
                else if caps.requiresOCR && p.executionMode == .immediate { recognition = type.category == .image ? "images" : "scanned pages" }
                else { recognition = "none" }
                return ProcessingRow(format: type.rawValue, nativeParsing: parsing,
                                     preview: Self.inlinePreview(pathExtension: Self.previewExtension(type)),
                                     recognition: recognition, original: Self.originalAccounting, processing: processing)
            }
        rows.append(ProcessingRow(format: "any other file (unrecognised, e.g. an arbitrary attachment)",
                                  nativeParsing: "text only, when the bytes are text",
                                  preview: .externalApp, recognition: "none", original: Self.originalAccounting,
                                  processing: "UNSUPPORTED — kept and listed; read only if it is plain text"))
        return rows
    }

    /// The extension SourceViewer would see for a type's file.
    nonisolated static func previewExtension(_ type: SourceType) -> String {
        switch type {
        case .markdown: return "md"
        case .appleMail: return "emlx"
        default: return type.rawValue
        }
    }

    /// The processing matrix as markdown (SUPPORTED_SOURCES.md, between the processing-matrix markers).
    public nonisolated static func renderProcessingMarkdown(registry: UniversalParserRegistry) -> String {
        let rows = processingMatrix(registry: registry)
        var out = "| Format | Native parsing | Preview | Text recognition | Original | Processing |\n|---|---|---|---|---|---|\n"
        for r in rows {
            out += "| \(r.format) | \(r.nativeParsing) | \(r.preview.rawValue) | \(r.recognition) | \(r.original) | \(r.processing) |\n"
        }
        var totals: [String: Int] = [:]
        for r in rows { totals[r.processing.components(separatedBy: " ").first ?? r.processing, default: 0] += 1 }
        out += "\n_Generated from the universal parser registry: "
            + totals.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: " · ") + "._\n"
        return out
    }

    /// OCR-dependent formats: fidelity varies with scan/image quality → PARTIAL, not FULL.
    nonisolated static func isOCRDependent(_ t: SourceType) -> Bool {
        switch t {
        case .pdf, .png, .jpg, .heic, .tiff, .webp: return true
        default: return false
        }
    }

    /// Formats whose CONTAINER is read exactly but whose record content is not
    /// interpreted → PARTIAL, not FULL, regardless of the plugin producing
    /// structure. `.eventLog` reads every record's id and written time but does
    /// not resolve BinXML templates, so field names like EventID are absent
    /// (HOST-3). Without this the generated matrix would report EVTX as FULL and
    /// the advertising rule below would then permit calling it "Supported",
    /// which the parser itself contradicts by always returning `.partial`.
    nonisolated static func isContentUninterpreted(_ t: SourceType) -> Bool {
        switch t {
        case .eventLog: return true
        default: return false
        }
    }

    nonisolated static func isMedia(_ t: SourceType) -> Bool {
        switch t {
        case .mp3, .wav, .m4a, .aac, .aiff, .caf, .flac, .threegp, .mp4, .mov, .avi, .mkv, .webm: return true
        default: return false
        }
    }

    /// Human-readable coverage matrix for docs/UX (SUPPORTED_SOURCES.md).
    public nonisolated static func renderMarkdown(registry: StructuralParserRegistry) -> String {
        let entries = generate(registry: registry)
        var out = "| Format | Category | Coverage | Parser | Version |\n"
        out += "|---|---|---|---|---|\n"
        for e in entries {
            out += "| \(e.sourceType) | \(e.category) | \(e.coverage.rawValue) | "
                + "\(e.parserName ?? "—") | \(e.parserVersion ?? "—") |\n"
        }
        let full = entries.filter { $0.coverage == .full }.count
        let partial = entries.filter { $0.coverage == .partial }.count
        let deferred = entries.filter { $0.coverage == .deferred }.count
        let preserved = entries.filter { $0.coverage == .preservedOnly }.count
        out += "\n_Generated from code: \(full) FULL, \(partial) PARTIAL, "
            + "\(deferred) DEFERRED, \(preserved) PRESERVED-ONLY._\n"
        return out
    }
}
