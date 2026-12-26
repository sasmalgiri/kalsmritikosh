//
//  ExistingParserPluginAdapter.swift
//  Kalsmritikosh
//
//  USF-M1 (USF-004) — wraps an EXISTING Ingestor (+ optional StructuralParser) as a
//  UniversalParserPlugin without rewriting the parser algorithms. It reads ONLY the immutable
//  processing snapshot (USF-001.2 exact-byte binding), runs the loader ONCE via `ingestMany`
//  (never both ingest + ingestMany), runs the structural parser over the SAME snapshot bytes, and
//  projects the result into common content surfaces. Identity is validated by the executor, not here.
//

import Foundation
import os

public nonisolated struct ExistingParserPluginAdapter: UniversalParserPlugin {
    public let pluginID: String
    public let pluginVersion: String
    public let supportedTypes: Set<SourceType>
    public let capabilities: UniversalParserCapabilities
    public let executionMode: UniversalParserExecutionMode
    public let primaryLane: ResourceLane

    private let loader: any Ingestor
    private let structural: (any StructuralParser)?
    /// When true, the loader must advertise every declared type. Set false ONLY for the intentional
    /// text-fallback plugins (html/json/xml/log/sqlite read via TextLoader while their STRUCTURE
    /// comes from a structural parser) and the generic-text fallback for `.unknown`.
    private let enforceLoaderTypeSupport: Bool

    public init(pluginID: String, pluginVersion: String, supportedTypes: Set<SourceType>,
                executionMode: UniversalParserExecutionMode, loader: any Ingestor,
                structural: (any StructuralParser)? = nil, requiresOCR: Bool = false,
                enforceLoaderTypeSupport: Bool = true, declaredSurfaces: Set<ContentSurfaceKind>) {
        self.pluginID = pluginID
        self.pluginVersion = pluginVersion
        self.supportedTypes = supportedTypes
        self.executionMode = executionMode
        self.loader = loader
        self.structural = structural
        self.enforceLoaderTypeSupport = enforceLoaderTypeSupport
        self.primaryLane = loader.primaryLane
        self.capabilities = UniversalParserCapabilities(
            producesStructure: structural != nil, requiresOCR: requiresOCR, declaredSurfaces: declaredSurfaces)
    }

    /// USF-M1 §11 — a real-loader plugin's loader must advertise its declared types, and its
    /// structural parser (when present) must support them too. Validated at registry construction.
    public func validateInternalConsistency() throws {
        if enforceLoaderTypeSupport {
            guard supportedTypes.isSubset(of: loader.supportedTypes) else {
                throw UniversalParserError.loaderTypeMismatch(pluginID: pluginID, type: supportedTypes.subtracting(loader.supportedTypes).first ?? .unknown)
            }
        }
        if let structural {
            guard supportedTypes.isSubset(of: structural.supportedTypes) else {
                throw UniversalParserError.structuralParserTypeMismatch(pluginID: pluginID, type: supportedTypes.subtracting(structural.supportedTypes).first ?? .unknown)
            }
        }
    }

    /// F01 — the snapshot's bytes for the structural parser, MEMORY-MAPPED (page-cache backed, paged
    /// in on demand and evictable) rather than copied onto the heap, and read ONLY when a structural
    /// parser will actually run. The old eager `Data(contentsOf:)` held a full private copy of every
    /// file for the whole parse — even for loader-only formats that never looked at it.
    static func snapshotBytes(_ url: URL) throws -> Data {
        // A zero-length file cannot be mapped; it is also free to read plainly.
        if let mapped = try? Data(contentsOf: url, options: .alwaysMapped) { return mapped }
        return try Data(contentsOf: url)
    }

    /// F01 — this plugin's loader when it can stream records of `type` under the current
    /// configuration; nil otherwise. The coordinator uses it to ingest a large file batch by batch.
    public nonisolated func streamingLoader(for type: SourceType) -> (any StreamingIngestor)? {
        guard supportedTypes.contains(type), let streaming = loader as? any StreamingIngestor,
              streaming.streamsRecords(type: type) else { return nil }
        return streaming
    }

    /// F01 — the structural document for a file ingested batch by batch, but ONLY when this plugin's
    /// structural parser is bounded by design; nil otherwise (the caller records structure as held
    /// back by a resource limit). The parsed document's identity is checked against the request.
    public func parseBoundedStructure(_ request: UniversalParserRequest) async throws -> ParsedDocument? {
        guard let structural, structural.boundedMemory else { return nil }
        let bytes = try Self.snapshotBytes(request.processingSnapshotURL)
        // Speed PERF-24 (owner 2026-11-23) — not tested yet: the parser takes the intake digest for these snapshot bytes.
        let doc = try await StructuralDigest.withKnown(request.contentHash, for: bytes) {
            try await structural.parse(
                data: bytes, filename: request.originalURL.lastPathComponent, type: request.sourceType,
                logicalSourceID: request.logicalSourceID, sourceVersionID: request.sourceVersionID)
        }
        guard doc.logicalSourceID == request.logicalSourceID, doc.sourceVersionID == request.sourceVersionID,
              doc.contentHash.lowercased() == request.contentHash.lowercased(), doc.detectedType == request.sourceType else {
            throw UniversalParserError.contentHashMismatch(pluginID: pluginID)
        }
        return doc
    }

    /// Owner 2026-12-20 — the types whose structural parser records an outcome for every page or frame (a PDF, a
    /// picture, a multi-frame TIFF). Only these keep that account when their content loader finds no text.
    static func recordsPageOutcomes(_ type: SourceType) -> Bool { type == .pdf || type.category == .image }

    /// Whether a loader error is "this non-empty paged file holds no readable text" and the structural page account
    /// should be kept instead of failing the plugin. Pure; deterministic.
    static func keepsPageAccountWhenEmpty(error: any Error, type: SourceType, hasStructural: Bool, sizeBytes: Int64?) -> Bool {
        guard hasStructural, recordsPageOutcomes(type), let sizeBytes, sizeBytes > 0 else { return false }
        if case IngestorError.empty = error { return true }
        return false
    }

    static func fileSize(_ url: URL) -> Int64? {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value
    }

    public func execute(_ request: UniversalParserRequest) async throws -> UniversalParserResult {
        // Format coverage D8 (2026-12-21) — a recording's loader leaves its timecoded segments in a fresh hand-off and the
        // media structural parser turns the same segments into `asr` blocks (one recognition, never two).
        if request.sourceType.category == .audio || request.sourceType.category == .video {
            return try await TranscriptHandOff.around { try await executeNow(request) }
        }
        return try await executeNow(request)
    }

    private func executeNow(_ request: UniversalParserRequest) async throws -> UniversalParserResult {
        // Read ONLY the immutable snapshot — never the mutable original.
        guard FileManager.default.isReadableFile(atPath: request.processingSnapshotURL.path) else {
            throw UniversalParserError.snapshotUnreadable(pluginID: pluginID)
        }
        // Loader runs ONCE via ingestMany (single-KO formats return one; mbox/pst return many).
        let objects: [KnowledgeObject]
        var loaderFoundNoText = false
        do { objects = try await loader.ingestMany(fileAt: request.processingSnapshotURL, type: request.sourceType) }
        catch {
            // Owner 2026-12-20 (OCR pack input 04) — a NON-EMPTY page or picture file whose content loader found no
            // readable character is not a failed reading: its structural parser records what each page showed ("no text
            // detected", a failed recognition, an established blank page), and that account is kept (no knowledge object,
            // status never complete). A zero-byte file, any other type, and every other loader error still fail.
            guard Self.keepsPageAccountWhenEmpty(error: error, type: request.sourceType, hasStructural: structural != nil,
                                                 sizeBytes: Self.fileSize(request.processingSnapshotURL)) else {
                throw UniversalParserError.loaderFailure(pluginID: pluginID, detail: String(describing: error).prefix(200).description)
            }
            KalsmritikoshLog.ingestion.info("Content loader found no text in a \(request.sourceType.rawValue, privacy: .public) file; keeping its page account")
            objects = []
            loaderFoundNoText = true
        }

        // Structural parse over the SAME snapshot bytes, when this plugin has one. USF-M3 §21 — a
        // `searchCore` request may SKIP structure when the loader already produced usable searchable
        // text; evidence upgrade re-runs with `evidenceStructure`/`fullAvailable`. Same registry, one
        // flag — never an alternate parser path.
        let loaderProducedText = objects.contains { !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let skipStructureForSearchCore = request.intent == .searchCore && loaderProducedText
        var parsedDocument: ParsedDocument? = nil
        if let structural, !skipStructureForSearchCore {
            guard let snapshotData = try? Self.snapshotBytes(request.processingSnapshotURL) else {
                throw UniversalParserError.snapshotUnreadable(pluginID: pluginID)
            }
            do {
                // Speed PERF-24 (owner 2026-11-23) — not tested yet: the parser takes the intake digest for these snapshot bytes.
                parsedDocument = try await StructuralDigest.withKnown(request.contentHash, for: snapshotData) {
                    try await structural.parse(
                        data: snapshotData, filename: request.originalURL.lastPathComponent, type: request.sourceType,
                        logicalSourceID: request.logicalSourceID, sourceVersionID: request.sourceVersionID)
                }
            } catch {
                throw UniversalParserError.structuralParserFailure(pluginID: pluginID, detail: String(describing: error).prefix(200).description)
            }
        }

        let surfaces: [ContentSurfaceReceipt]
        let status: ExtractionStatus
        if let doc = parsedDocument {
            // A file whose loader read nothing is never complete, whatever the structural parser concluded.
            status = loaderFoundNoText && doc.extractionStatus == .complete ? .partial : doc.extractionStatus
            surfaces = ContentSurfaceProjector.project(blocks: doc.blocks, metadata: doc.metadata, extractionStatus: status)
        } else if loaderFoundNoText {
            // Structure was not run (cannot happen today: no text means a search-core request runs it too) — say empty.
            status = .empty
            surfaces = ContentSurfaceProjector.projectFromObjects([], extractionStatus: status)
        } else {
            let hasText = objects.contains { !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            // Owner 2026-12-12 — a video whose sound could not be read is kept with what could be read of the file: partial.
            let soundNotRead = objects.contains { MediaSoundNotRead.isMarked($0.content) }
            if soundNotRead { status = .partial } else { status = hasText ? .complete : .empty }
            surfaces = ContentSurfaceProjector.projectFromObjects(objects, extractionStatus: status)
        }

        return UniversalParserResult(
            pluginID: pluginID, pluginVersion: pluginVersion, sourceType: request.sourceType,
            logicalSourceID: request.logicalSourceID, sourceVersionID: request.sourceVersionID,
            contentHash: request.contentHash, knowledgeObjects: objects, parsedDocument: parsedDocument,
            contentSurfaces: surfaces, warnings: parsedDocument?.warnings ?? [], extractionStatus: status)
    }
}
