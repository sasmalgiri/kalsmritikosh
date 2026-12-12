//
//  ContainerProcessingCoordinator.swift
//  Kalsmritikosh
//
//  USF-M2 (USF-006 §13/§14/§15) — orchestrates safe container expansion. It inspects a container,
//  streams each surviving candidate to a temp file within the SHARED root budget, hands admitted
//  members to the full ingest pipeline (via a closure — intake managed custody + UniversalParserRegistry,
//  never a bypass path), records the container manifest + every member disposition, and recurses into
//  nested ZIP children within the shared depth / cycle / nested-container limits. Blocked / encrypted /
//  unsupported / failed members remain VISIBLE; none is silently dropped.
//

import Foundation
import OSLog
import CryptoKit

public nonisolated struct ContainerProcessingCoordinator: Sendable {

    private let repository: ContainerInspectionRepository?
    private let policy: ContainerSafetyPolicy

    public init(repository: ContainerInspectionRepository?, policy: ContainerSafetyPolicy = .standard) {
        self.repository = repository
        self.policy = policy
    }

    /// The identity of a fully-ingested member, returned by the ingest closure.
    public struct MemberIngestOutcome: Sendable {
        public let childSourceVersionID: UUID?
        public let contentHash: String?
        public let detectedType: SourceType?
        public var succeeded: Bool { childSourceVersionID != nil && contentHash != nil }
        public init(childSourceVersionID: UUID?, contentHash: String?, detectedType: SourceType?) {
            self.childSourceVersionID = childSourceVersionID; self.contentHash = contentHash; self.detectedType = detectedType
        }
    }

    public typealias IngestMember = @Sendable (_ byteURL: URL, _ origin: URL, _ parent: SourceParentReference) async -> MemberIngestOutcome

    /// Expand ONE container SourceVersion whose bytes are at `byteURL`. Records the manifest + members.
    public func expand(containerVersionID: UUID, containerType: SourceType, byteURL: URL,
                       context: ContainerTraversalContext, now: Date, ingestMember: @escaping IngestMember) async {
        // Recognized-but-undecodable containers (RAR/7z): custody preserved, contents not enumerated.
        // "Unsupported with unknown contents" ≠ "empty container" — the manifest EXISTS to say so.
        // Unified path IN-24 (owner 2026-11-22, round 2) — not tested yet. RAR4/RAR5 and 7z through the system libarchive.
        if containerType == .rar || containerType == .sevenZip, SystemArchiveLibrary.isAvailable {
            await expandWithSystemArchive(containerVersionID: containerVersionID, containerType: containerType,
                                          byteURL: byteURL, context: context, now: now, ingestMember: ingestMember)
            return
        }
        // W4-2 — 7z is read natively while "More file types" is on (Copy/LZMA/LZMA2).
        if containerType == .sevenZip, ProductModuleFlags.isEnabled(.extraParsers) {
            await expandSevenZip(containerVersionID: containerVersionID, byteURL: byteURL, context: context,
                                 now: now, ingestMember: ingestMember)
            return
        }
        // Without the system library (not expected on macOS 26) RAR stays recognised-not-expanded;
        // 7z without the switch stays the same.
        if containerType == .rar || containerType == .sevenZip {
            do {
                _ = try await repository?.record(sourceVersionID: containerVersionID, containerType: containerType,
                                          status: .unsupported, members: [], at: now)
            } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: manifest record failed — \(String(describing: error), privacy: .public)")
            }
            return
        }
        let enumeration = ZIPContainerInspector.inspect(url: byteURL, containerType: containerType, policy: policy)
        guard !enumeration.unreadable, let reader = enumeration.reader else {
            do {
                _ = try await repository?.record(sourceVersionID: containerVersionID, containerType: containerType,
                                          status: .failed, members: [], at: now)
            } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: manifest record failed — \(String(describing: error), privacy: .public)")
            }
            return
        }

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("usfm2-expand-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        var sawProblem = false
        // Speed PERF-24 (rest) + PERF-26 (owner 2026-11-23) — not tested yet. Pass 1 (archive order): decide, extract and
        // hash each member IN ONE PASS (the hash is taken from the bytes as they are written; before, the extracted file
        // was read again), and run the nesting checks. Pass 2: plain members are ingested CONCURRENTLY (the read stage's
        // live width, as RAR/7z members are); nested containers one after another (they share depth and budget). The
        // manifest keeps archive order.
        struct ZipJob: Sendable { let slot: Int; let insp: ContainerMemberInspection; let dest: URL; let origin: URL; let parent: SourceParentReference; let expandable: Bool }
        var slots: [ContainerMember?] = Array(repeating: nil, count: enumeration.members.count)
        var leafJobs: [ZipJob] = [], nestedJobs: [ZipJob] = []

        for (slot, insp) in enumeration.members.enumerated() {
            // Cheap dispositions decided by the inspector pass straight through, VISIBLE.
            if insp.disposition != .admitted {
                if insp.disposition != .directory { sawProblem = true }
                slots[slot] = finalize(insp, parent: containerVersionID, disposition: insp.disposition); continue
            }
            guard let entry = insp.entry else { sawProblem = true; slots[slot] = finalize(insp, parent: containerVersionID, disposition: .failedExtraction); continue }

            // CI fix (2026-11-23): every member is extracted before any is ingested (PERF-24/26 two passes), so each gets
            // its own folder (its ordinal): two members with the same name no longer overwrite each other's bytes.
            let memberRoot = root.appendingPathComponent(String(insp.ordinal), isDirectory: true)
            let dest = memberRoot.appendingPathComponent(insp.normalizedMemberPath)
            guard ZIPContainerExtractor.isContained(dest, inRoot: memberRoot) else {
                sawProblem = true; slots[slot] = finalize(insp, parent: containerVersionID, disposition: .blockedUnsafePath, detail: "escapes extraction root"); continue
            }
            // Reserve the SHARED root budget BEFORE extracting.
            let verdict = context.budget.reserveMember(uncompressedBytes: insp.uncompressedSize)
            if verdict != .ok {
                sawProblem = true; slots[slot] = finalize(insp, parent: containerVersionID, disposition: .blockedRootBudget, detail: "\(verdict)"); continue
            }
            // S17 (PERF-08): the member's temporary copy must fit on the disk; a refusal is recorded on the member, visibly,
            // and the container's own custody is untouched (the member can be processed again once space is freed).
            // Deep dive 2026-11-14 batch 1 — the space is reserved while the member is extracted.
            let scratch: DiskSpaceCheck.ScratchReservation
            do { scratch = try DiskSpaceCheck.reserveScratch(Int64(insp.uncompressedSize), for: "an archive member") } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: member not extracted — \(error.localizedDescription, privacy: .public)")
                sawProblem = true
                slots[slot] = finalize(insp, parent: containerVersionID, disposition: .failedExtraction, detail: "not enough free disk space for the temporary copy")
                continue
            }
            // Stream-extract to the temp file (bounded), hashing the same bytes.
            var hasher = SHA256()
            do {
                defer { scratch.release() }
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                _ = try ZIPContainerExtractor.streamExtract(reader: reader, entry: entry, to: dest, maxMemberBytes: policy.maxSingleMemberBytes,
                                                            observe: { hasher.update(data: $0) })
            } catch let f as ZIPContainerExtractor.ExtractionFailure {
                sawProblem = true
                let d: ContainerMemberDisposition = f == .exceededCap ? .blockedSizeLimit : (f == .unsupportedCompression ? .unsupported : .failedExtraction)
                slots[slot] = finalize(insp, parent: containerVersionID, disposition: d, detail: "\(f)"); continue
            } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: member extraction failed — \(error.localizedDescription, privacy: .public)")
                sawProblem = true; slots[slot] = finalize(insp, parent: containerVersionID, disposition: .failedExtraction); continue
            }

            // Decide recursion BEFORE ingesting so a cycle/too-deep nested container is BLOCKED (fail
            // closed), never admitted or expanded. Its bytes still live inside the parent's custody.
            let childHash = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            let expandable = Self.isExpandableZip(fileURL: dest, originName: insp.normalizedMemberPath)
            if expandable {
                if context.isCycle(childHash: childHash) {
                    sawProblem = true; slots[slot] = finalize(insp, parent: containerVersionID, disposition: .blockedCycle, detail: "cycle with ancestor container"); continue
                }
                if context.wouldExceedDepth {
                    sawProblem = true; slots[slot] = finalize(insp, parent: containerVersionID, disposition: .blockedDepth, detail: "nesting depth exceeded"); continue
                }
                if context.budget.registerNestedContainer() != .ok {
                    sawProblem = true; slots[slot] = finalize(insp, parent: containerVersionID, disposition: .blockedRootBudget, detail: "nested container limit"); continue
                }
            }
            let origin = Self.origin(parent: containerVersionID, ordinal: insp.ordinal, name: insp.normalizedMemberPath)
            let parentRef = SourceParentReference(parentSourceVersionID: containerVersionID, relation: .archiveMember, ordinal: insp.ordinal)
            let job = ZipJob(slot: slot, insp: insp, dest: dest, origin: origin, parent: parentRef, expandable: expandable)
            // A member whose type the intake may still call ZIP is treated as nested (it may recurse).
            if expandable || insp.detectedType == .zip { nestedJobs.append(job) } else { leafJobs.append(job) }
        }

        func admitted(_ insp: ContainerMemberInspection, _ outcome: MemberIngestOutcome) -> ContainerMember? {
            guard outcome.succeeded, let childID = outcome.childSourceVersionID, let ch = outcome.contentHash else { return nil }
            return ContainerMember(
                parentSourceVersionID: containerVersionID, ordinal: insp.ordinal, memberPath: insp.memberPath,
                normalizedMemberPath: insp.normalizedMemberPath, entryKind: .file, compressedSize: insp.compressedSize,
                uncompressedSize: insp.uncompressedSize, detectedType: outcome.detectedType ?? insp.detectedType,
                disposition: .admitted, childSourceVersionID: childID, contentHash: ch)
        }
        // Full ingest through the real pipeline (managed custody + universal parser).
        let width = max(1, await PipelineStages.currentWidth(.read))
        // Speed PERF-38 torrent (owner 2026-11-23) — not tested yet: each member read in its disk's lane (the archive's own
        // slot is reused when the same disk's lane is already held, so a full lane never deadlocks).
        let leafOutcomes = await WorkStealingQueue.map(count: leafJobs.count, workers: width) { i in
            await VolumeReadLanes.withRead(leafJobs[i].dest) { await ingestMember(leafJobs[i].dest, leafJobs[i].origin, leafJobs[i].parent) }
        }
        var lateNested: [(ZipJob, UUID, String)] = []
        for (i, job) in leafJobs.enumerated() {
            guard let outcome = leafOutcomes[i], let a = admitted(job.insp, outcome) else {
                sawProblem = true; slots[job.slot] = finalize(job.insp, parent: containerVersionID, disposition: .failedExtraction, detail: "member ingest failed"); continue
            }
            slots[job.slot] = a
            // Recurse into a child the intake found to be a ZIP after all.
            if (outcome.detectedType ?? .unknown) == .zip, let childID = a.childSourceVersionID, let ch = a.contentHash { lateNested.append((job, childID, ch)) }
        }
        for job in nestedJobs {
            let outcome = await ingestMember(job.dest, job.origin, job.parent)
            guard let a = admitted(job.insp, outcome), let childID = a.childSourceVersionID, let ch = a.contentHash else {
                sawProblem = true; slots[job.slot] = finalize(job.insp, parent: containerVersionID, disposition: .failedExtraction, detail: "member ingest failed"); continue
            }
            slots[job.slot] = a
            // Recurse into a nested ZIP child, sharing the SAME root budget + ancestor chain.
            if (outcome.detectedType ?? .unknown) == .zip || job.expandable {
                await expand(containerVersionID: childID, containerType: .zip, byteURL: job.dest,
                             context: context.descending(intoContainerHash: ch), now: now, ingestMember: ingestMember)
            }
        }
        for (job, childID, ch) in lateNested {
            await expand(containerVersionID: childID, containerType: .zip, byteURL: job.dest,
                         context: context.descending(intoContainerHash: ch), now: now, ingestMember: ingestMember)
        }
        let members = slots.compactMap { $0 }

        let status: ContainerManifestStatus = sawProblem ? .partial : .complete
        do {
            _ = try await repository?.record(sourceVersionID: containerVersionID, containerType: containerType,
                                      status: status, members: members, at: now)
        } catch {
            KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: manifest record failed — \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Helpers

    private func finalize(_ insp: ContainerMemberInspection, parent: UUID, disposition: ContainerMemberDisposition, detail: String? = nil) -> ContainerMember {
        ContainerMember(parentSourceVersionID: parent, ordinal: insp.ordinal, memberPath: insp.memberPath,
                        normalizedMemberPath: insp.normalizedMemberPath, entryKind: insp.entryKind,
                        compressedSize: insp.compressedSize, uncompressedSize: insp.uncompressedSize,
                        detectedType: insp.entryKind == .file ? insp.detectedType : nil, disposition: disposition,
                        childSourceVersionID: nil, contentHash: nil, detail: detail ?? insp.detail)
    }

    static func origin(parent: UUID, ordinal: Int, name: String) -> URL {
        URL(string: "kalsmritikosh-container://\(parent.uuidString)/\(ordinal)/\(name)")
            ?? URL(fileURLWithPath: "/container/\(parent.uuidString)/\(ordinal)/\(name)")
    }

    static func hashFile(_ url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Whether an extracted file is an EXPANDABLE ZIP (a plain zip, not a docx/xlsx/… compound subtype).
    static func isExpandableZip(fileURL: URL, originName: String) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return false }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 4096)) ?? Data()
        guard SourceType.sniffMagicBytes(head) == .zip else { return false }
        let ext = (originName as NSString).pathExtension
        return SourceType.zipSubtype(forDeclaredExtension: ext) == .zip
    }

    // MARK: - 7z (W4-2)

    /// Expand a .7z the same way as a ZIP: safe paths, per-member and ratio caps, the SHARED root
    /// budget, recursion limits, full ingest per member, and a manifest where nothing is dropped silently.
    private func expandSevenZip(containerVersionID: UUID, byteURL: URL, context: ContainerTraversalContext,
                                now: Date, ingestMember: @escaping IngestMember) async {
        func record(_ status: ContainerManifestStatus, _ members: [ContainerMember]) async {
            do {
                _ = try await repository?.record(sourceVersionID: containerVersionID, containerType: .sevenZip,
                                                 status: status, members: members, at: now)
            } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: 7z manifest record failed — \(String(describing: error), privacy: .public)")
            }
        }
        let maxFolder = Int(min(policy.maxSingleMemberBytes * 4, Int64(Int32.max)))
        guard let bytes = try? Data(contentsOf: byteURL, options: .mappedIfSafe),
              let reader = try? SevenZipReader(data: bytes, maxFolderBytes: maxFolder) else {
            await record(.failed, []); return
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("usfm2-7z-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        var members: [ContainerMember] = []
        var sawProblem = false
        for (ordinal, e) in reader.entries.enumerated() {
            func member(_ normalized: String, _ disp: ContainerMemberDisposition, _ kind: ContainerEntryKind = .file,
                        detail: String? = nil, child: UUID? = nil, hash: String? = nil, type: SourceType? = nil) -> ContainerMember {
                ContainerMember(parentSourceVersionID: containerVersionID, ordinal: ordinal, memberPath: e.name,
                                normalizedMemberPath: normalized, entryKind: kind,
                                compressedSize: e.folder.map { reader.packedSize(folder: $0) } ?? 0, uncompressedSize: e.size,
                                detectedType: kind == .file ? (type ?? SourceType.detect(from: URL(fileURLWithPath: normalized))) : nil,
                                disposition: disp, childSourceVersionID: child, contentHash: hash, detail: detail)
            }
            if e.isDirectory { members.append(member(e.name, .directory, .directory)); continue }
            let normalized: String
            switch ZIPContainerExtractor.classifyPath(e.name) {
            case .directory: members.append(member(e.name, .directory, .directory)); continue
            case .unsafe(let reason): sawProblem = true; members.append(member(e.name, .blockedUnsafePath, detail: reason)); continue
            case .file(let n): normalized = n
            }
            if ordinal >= policy.maxEntriesPerContainer {
                sawProblem = true; members.append(member(normalized, .blockedEntryLimit, detail: "beyond per-container entry limit")); continue
            }
            if let f = e.folder, let why = reader.unsupportedReason(folder: f) {
                sawProblem = true
                members.append(member(normalized, why.hasPrefix("encrypted") ? .encrypted : .unsupported, detail: why)); continue
            }
            if e.size > policy.maxSingleMemberBytes {
                sawProblem = true; members.append(member(normalized, .blockedSizeLimit, detail: "size exceeds per-member cap")); continue
            }
            if let f = e.folder, reader.packedSize(folder: f) > 0, e.size / max(1, reader.packedSize(folder: f)) > Int64(policy.maxCompressionRatio) {
                sawProblem = true; members.append(member(normalized, .blockedCompressionRatio, detail: "compression ratio exceeds cap")); continue
            }
            let dest = root.appendingPathComponent(normalized)
            guard ZIPContainerExtractor.isContained(dest, inRoot: root) else {
                sawProblem = true; members.append(member(normalized, .blockedUnsafePath, detail: "escapes extraction root")); continue
            }
            let verdict = context.budget.reserveMember(uncompressedBytes: e.size)
            if verdict != .ok {
                sawProblem = true; members.append(member(normalized, .blockedRootBudget, detail: "\(verdict)")); continue
            }
            var extractedHash = ""
            do {
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                let bytes = try reader.extract(e)
                try bytes.write(to: dest)
                // Speed PERF-24 (rest) (owner 2026-11-23) — not tested yet: hashed from the bytes in hand, not read back.
                extractedHash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            } catch {
                sawProblem = true; members.append(member(normalized, .failedExtraction, detail: "\(error)")); continue
            }
            let childHash = extractedHash
            let expandable = Self.isExpandableZip(fileURL: dest, originName: normalized)
            if expandable {
                if context.isCycle(childHash: childHash) {
                    sawProblem = true; members.append(member(normalized, .blockedCycle, detail: "cycle with ancestor container")); continue
                }
                if context.wouldExceedDepth {
                    sawProblem = true; members.append(member(normalized, .blockedDepth, detail: "nesting depth exceeded")); continue
                }
                if context.budget.registerNestedContainer() != .ok {
                    sawProblem = true; members.append(member(normalized, .blockedRootBudget, detail: "nested container limit")); continue
                }
            }
            let origin = Self.origin(parent: containerVersionID, ordinal: ordinal, name: normalized)
            let parentRef = SourceParentReference(parentSourceVersionID: containerVersionID, relation: .archiveMember, ordinal: ordinal)
            let outcome = await ingestMember(dest, origin, parentRef)
            guard outcome.succeeded, let childID = outcome.childSourceVersionID, let ch = outcome.contentHash else {
                sawProblem = true; members.append(member(normalized, .failedExtraction, detail: "member ingest failed")); continue
            }
            members.append(member(normalized, .admitted, child: childID, hash: ch, type: outcome.detectedType))
            if (outcome.detectedType ?? .unknown) == .zip || expandable {
                await expand(containerVersionID: childID, containerType: .zip, byteURL: dest,
                             context: context.descending(intoContainerHash: ch), now: now, ingestMember: ingestMember)
            }
        }
        await record(sawProblem ? .partial : .complete, members)
    }

    // MARK: - RAR / 7z through the system libarchive (IN-24)

    /// One member decided during the synchronous libarchive pass: either final (blocked / encrypted / failed /
    /// directory) or extracted to `dest` and waiting for the ingest pass.
    /// Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. A member that was not admitted, with why.
    private static func blockedMember(_ m: ContainerMember, _ containerVersionID: UUID, _ d: ContainerMemberDisposition, _ detail: String) -> ContainerMember {
        ContainerMember(parentSourceVersionID: containerVersionID, ordinal: m.ordinal, memberPath: m.memberPath,
                        normalizedMemberPath: m.normalizedMemberPath, entryKind: .file, compressedSize: m.compressedSize,
                        uncompressedSize: m.uncompressedSize, detectedType: m.detectedType, disposition: d,
                        childSourceVersionID: nil, contentHash: nil, detail: detail)
    }

    private struct SystemArchivePending {
        let member: ContainerMember
        let dest: URL?
    }

    /// Unified path IN-24 (owner 2026-11-22, round 2) — not tested yet.
    /// Expands a RAR (RAR4/RAR5) or 7z with the SAME limits as a ZIP: safe paths, per-container entry and byte caps,
    /// per-member cap (enforced while streaming), a compression-ratio cap, the shared root budget, free-disk reserve,
    /// encrypted members reported, nesting/cycle limits, full ingest per member, and a manifest where nothing is dropped.
    private func expandWithSystemArchive(containerVersionID: UUID, containerType: SourceType, byteURL: URL,
                                         context: ContainerTraversalContext, now: Date, ingestMember: @escaping IngestMember) async {
        func record(_ status: ContainerManifestStatus, _ members: [ContainerMember]) async {
            do {
                _ = try await repository?.record(sourceVersionID: containerVersionID, containerType: containerType,
                                                 status: status, members: members, at: now)
            } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: archive manifest record failed — \(String(describing: error), privacy: .public)")
            }
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("usfm2-la-\(UUID().uuidString)", isDirectory: true)
        do { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) } catch {
            KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: archive scratch folder failed — \(error.localizedDescription, privacy: .public)")
            await record(.failed, []); return
        }
        defer { try? FileManager.default.removeItem(at: root) }

        // Pass 1 (synchronous; the libarchive handle never crosses a suspension point).
        let pass = systemArchivePass(containerVersionID: containerVersionID, containerType: containerType,
                                     byteURL: byteURL, root: root, context: context)
        // Housekeeping 2026-12-08: an archive whose list of files is password-protected is BLOCKED (named as such),
        // not "failed".
        if pass.blocked, pass.pending?.isEmpty ?? true { await record(.blocked, []); return }
        guard let pending = pass.pending else { await record(.failed, []); return }
        var sawProblem = pass.sawProblem
        var members: [ContainerMember] = []

        // Pass 2: recursion checks, full ingest, nested containers.
        // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. The checks run in archive order; plain members
        // (not containers) are then ingested CONCURRENTLY (bounded by the read stage's live width); nested containers are
        // ingested and expanded one after another (their budget and depth are shared). The manifest keeps archive order.
        struct Job: Sendable { let index: Int; let member: ContainerMember; let dest: URL; let origin: URL; let parent: SourceParentReference; let nested: SourceType? }
        var slots: [ContainerMember?] = Array(repeating: nil, count: pending.count)
        var leafJobs: [Job] = [], nestedJobs: [Job] = []
        for (index, p) in pending.enumerated() {
            guard let dest = p.dest else { slots[index] = p.member; continue }
            let m = p.member
            let nestedType = Self.nestedContainerType(fileURL: dest, originName: m.normalizedMemberPath)
            if nestedType != nil {
                // Speed PERF-24 (rest) (owner 2026-11-23) — not tested yet: only a nested container is hashed here (for the
                // cycle check); a plain member is hashed once, by intake.
                let childHash = Self.hashFile(dest)
                if context.isCycle(childHash: childHash) { sawProblem = true; slots[index] = Self.blockedMember(m, containerVersionID, .blockedCycle, "cycle with ancestor container"); continue }
                if context.wouldExceedDepth { sawProblem = true; slots[index] = Self.blockedMember(m, containerVersionID, .blockedDepth, "nesting depth exceeded"); continue }
                if context.budget.registerNestedContainer() != .ok { sawProblem = true; slots[index] = Self.blockedMember(m, containerVersionID, .blockedRootBudget, "nested container limit"); continue }
            }
            let origin = Self.origin(parent: containerVersionID, ordinal: m.ordinal, name: m.normalizedMemberPath)
            let parentRef = SourceParentReference(parentSourceVersionID: containerVersionID, relation: .archiveMember, ordinal: m.ordinal)
            let job = Job(index: index, member: m, dest: dest, origin: origin, parent: parentRef, nested: nestedType)
            if nestedType == nil { leafJobs.append(job) } else { nestedJobs.append(job) }
        }
        func admitted(_ m: ContainerMember, _ outcome: MemberIngestOutcome) -> ContainerMember? {
            guard outcome.succeeded, let childID = outcome.childSourceVersionID, let ch = outcome.contentHash else { return nil }
            return ContainerMember(
                parentSourceVersionID: containerVersionID, ordinal: m.ordinal, memberPath: m.memberPath,
                normalizedMemberPath: m.normalizedMemberPath, entryKind: .file, compressedSize: m.compressedSize,
                uncompressedSize: m.uncompressedSize, detectedType: outcome.detectedType ?? m.detectedType,
                disposition: .admitted, childSourceVersionID: childID, contentHash: ch)
        }
        let width = max(1, await PipelineStages.currentWidth(.read))
        let leafOutcomes: [(Int, MemberIngestOutcome)] = await withTaskGroup(of: (Int, MemberIngestOutcome).self) { group in
            var out: [(Int, MemberIngestOutcome)] = []
            var running = 0
            for job in leafJobs {
                if running >= width, let r = await group.next() { out.append(r); running -= 1 }
                // Speed PERF-38 torrent (owner 2026-11-23) — not tested yet: each member read in its disk's lane.
                group.addTask { (job.index, await VolumeReadLanes.withRead(job.dest) { await ingestMember(job.dest, job.origin, job.parent) }) }
                running += 1
            }
            for await r in group { out.append(r) }
            return out
        }
        let byIndex = Dictionary(uniqueKeysWithValues: leafJobs.map { ($0.index, $0) })
        for (index, outcome) in leafOutcomes {
            guard let job = byIndex[index] else { continue }
            if let a = admitted(job.member, outcome) { slots[index] = a } else {
                sawProblem = true; slots[index] = Self.blockedMember(job.member, containerVersionID, .failedExtraction, "member ingest failed")
            }
        }
        for job in nestedJobs {
            let outcome = await ingestMember(job.dest, job.origin, job.parent)
            guard let a = admitted(job.member, outcome), let childID = a.childSourceVersionID, let ch = a.contentHash, let nested = job.nested else {
                sawProblem = true; slots[job.index] = Self.blockedMember(job.member, containerVersionID, .failedExtraction, "member ingest failed"); continue
            }
            slots[job.index] = a
            await expand(containerVersionID: childID, containerType: nested, byteURL: job.dest,
                         context: context.descending(intoContainerHash: ch), now: now, ingestMember: ingestMember)
        }
        members += slots.compactMap { $0 }
        await record(sawProblem ? .partial : .complete, members)
    }

    /// The synchronous libarchive walk. `pending == nil` means the archive could not be opened at all; `blocked` means
    /// its list of files is password-protected (nothing in it can be listed or read).
    private func systemArchivePass(containerVersionID: UUID, containerType: SourceType, byteURL: URL, root: URL,
                                   context: ContainerTraversalContext) -> (pending: [SystemArchivePending]?, sawProblem: Bool, blocked: Bool) {
        // Unified path IN-24 (owner 2026-11-22, round 2). Later volumes only for the root archive (a nested
        // member's siblings are not its volumes). Encrypted members are opened through the password-unlock flow instead.
        let later = context.currentDepth == 0 ? (SystemArchiveReader.originalLocation.map(SystemArchiveReader.laterVolumes(of:)) ?? []) : []
        // Housekeeping 2026-12-08 (owner audit: RAR coverage). A RAR5's headers are read first (RAR5HeaderScanner): the
        // system library neither flags RAR5 password-protected members nor reads past one, so they are named here and
        // never handed to it; and every member the headers declare is accounted for below, read or not.
        let rar5 = containerType == .rar ? RAR5HeaderScanner.scan(volumes: [byteURL] + later) : nil
        if let rar5, rar5.headersEncrypted {
            KalsmritikoshLog.ingestion.info("ContainerProcessingCoordinator: RAR5 list of files is password-protected — not read")
            return ([], true, true)
        }
        let protectedPaths = rar5?.encryptedPaths ?? []
        let reader: SystemArchiveReader
        do { reader = try SystemArchiveReader(url: byteURL, volumes: later) } catch {
            KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: archive not opened — \(String(describing: error), privacy: .public)")
            let passwordProblem = (error as? SystemArchiveError)?.isPasswordProblem ?? false
            return (nil, true, passwordProblem)
        }
        let archiveBytes = max(Int64(1), (try? FileManager.default.attributesOfItem(atPath: byteURL.path)[.size] as? Int64) ?? 1)
        var out: [SystemArchivePending] = []
        var sawProblem = false
        var stopReason: String?
        var seenPaths = Set<String>()
        var expandedTotal: Int64 = 0
        var lastCompressed = reader.compressedBytesRead ?? 0
        while true {
            let header: SystemArchiveMember?
            do { header = try reader.next() } catch {
                // A damaged header ends the walk; everything read so far stays, the manifest is partial.
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: archive header failed — \(String(describing: error), privacy: .public)")
                stopReason = (error as? SystemArchiveError)?.plainReason ?? "the archive reader stopped, not read"
                sawProblem = true; break
            }
            guard let e = header else { break }
            seenPaths.insert(e.path)
            let declared = e.size ?? 0
            func member(_ normalized: String, _ disp: ContainerMemberDisposition, _ kind: ContainerEntryKind = .file,
                        size: Int64? = nil, compressed: Int64 = 0, detail: String? = nil) -> SystemArchivePending {
                SystemArchivePending(member: ContainerMember(
                    parentSourceVersionID: containerVersionID, ordinal: e.ordinal, memberPath: e.path,
                    normalizedMemberPath: normalized, entryKind: kind, compressedSize: compressed,
                    uncompressedSize: size ?? declared,
                    detectedType: kind == .file ? SourceType.detect(from: URL(fileURLWithPath: normalized)) : nil,
                    disposition: disp, childSourceVersionID: nil, contentHash: nil, detail: detail), dest: nil)
            }
            if e.isDirectory { out.append(member(e.path, .directory, .directory)); continue }
            let normalized: String
            switch ZIPContainerExtractor.classifyPath(e.path) {
            case .directory: out.append(member(e.path, .directory, .directory)); continue
            case .unsafe(let reason): sawProblem = true; out.append(member(e.path, .blockedUnsafePath, detail: reason)); continue
            case .file(let n): normalized = n
            }
            if e.ordinal >= policy.maxEntriesPerContainer {
                sawProblem = true; out.append(member(normalized, .blockedEntryLimit, detail: "beyond per-container entry limit")); continue
            }
            if e.isEncrypted || protectedPaths.contains(e.path) {
                sawProblem = true; out.append(member(normalized, .encrypted, detail: RAR5HeaderScanner.protectedReason)); continue
            }
            if declared > policy.maxSingleMemberBytes {
                sawProblem = true; out.append(member(normalized, .blockedSizeLimit, detail: "size exceeds per-member cap")); continue
            }
            if expandedTotal + declared > policy.maxExpandedBytesPerContainer {
                sawProblem = true; out.append(member(normalized, .blockedSizeLimit, detail: "archive's expanded size exceeds per-container cap")); continue
            }
            // CI fix (2026-11-23): one folder per member (its ordinal) — the whole archive is extracted before ingest.
            let memberRoot = root.appendingPathComponent(String(e.ordinal), isDirectory: true)
            let dest = memberRoot.appendingPathComponent(normalized)
            guard ZIPContainerExtractor.isContained(dest, inRoot: memberRoot) else {
                sawProblem = true; out.append(member(normalized, .blockedUnsafePath, detail: "escapes extraction root")); continue
            }
            let verdict = context.budget.reserveMember(uncompressedBytes: declared)
            if verdict != .ok {
                sawProblem = true; out.append(member(normalized, .blockedRootBudget, detail: "\(verdict)")); continue
            }
            let scratch: DiskSpaceCheck.ScratchReservation
            do { scratch = try DiskSpaceCheck.reserveScratch(max(declared, 1), for: "an archive member") } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: archive member not extracted — \(error.localizedDescription, privacy: .public)")
                sawProblem = true; out.append(member(normalized, .failedExtraction, detail: "not enough free disk space for the temporary copy")); continue
            }
            // Never write more than the per-member cap, nor more than the ratio cap allows for the whole archive so far.
            let ratioRoom = archiveBytes * Int64(policy.maxCompressionRatio) - expandedTotal
            let cap = min(policy.maxSingleMemberBytes, max(0, ratioRoom))
            let written: Int64
            do {
                defer { scratch.release() }
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                written = try reader.extractCurrent(to: dest, maxBytes: cap)
            } catch SystemArchiveError.exceededCap {
                sawProblem = true
                let ratioHit = cap < policy.maxSingleMemberBytes
                out.append(member(normalized, ratioHit ? .blockedCompressionRatio : .blockedSizeLimit,
                                  detail: ratioHit ? "compression ratio exceeds cap" : "size exceeds per-member cap")); continue
            } catch SystemArchiveError.encrypted(let why) {
                KalsmritikoshLog.ingestion.info("ContainerProcessingCoordinator: archive member password-protected — \(why, privacy: .public)")
                sawProblem = true; out.append(member(normalized, .encrypted, detail: RAR5HeaderScanner.protectedReason)); continue
            } catch {
                KalsmritikoshLog.ingestion.error("ContainerProcessingCoordinator: archive member read failed — \(String(describing: error), privacy: .public)")
                let reason = (error as? SystemArchiveError)?.plainReason ?? "\(error)"
                sawProblem = true; out.append(member(normalized, .failedExtraction, detail: reason)); continue
            }
            expandedTotal += written
            let compressedNow = reader.compressedBytesRead ?? lastCompressed
            let compressed = max(0, compressedNow - lastCompressed)
            lastCompressed = compressedNow
            let done = member(normalized, .admitted, size: written, compressed: compressed)
            out.append(SystemArchivePending(member: done.member, dest: dest))
        }
        // Housekeeping 2026-12-08: a RAR5 member the walk never reached (the reader stopped at a damaged or
        // password-protected member before it) stays visible with its reason — never silently missing.
        if let rar5 {
            var ordinal = (out.map(\.member.ordinal).max() ?? -1) + 1
            for entry in rar5.files where !seenPaths.contains(entry.path) {
                seenPaths.insert(entry.path)
                let normalized: String
                var disposition: ContainerMemberDisposition = entry.isEncrypted ? .encrypted : .failedExtraction
                var detail = entry.isEncrypted ? RAR5HeaderScanner.protectedReason
                    : "not reached: the archive reader stopped before this file — \(stopReason ?? rar5.problem ?? "the archive ended early")"
                switch ZIPContainerExtractor.classifyPath(entry.path) {
                case .file(let n): normalized = n
                case .directory: continue
                case .unsafe(let why): normalized = entry.path; disposition = .blockedUnsafePath; detail = why
                }
                sawProblem = true
                out.append(SystemArchivePending(member: ContainerMember(
                    parentSourceVersionID: containerVersionID, ordinal: ordinal, memberPath: entry.path,
                    normalizedMemberPath: normalized, entryKind: .file, compressedSize: entry.packedSize,
                    uncompressedSize: entry.unpackedSize ?? 0,
                    detectedType: SourceType.detect(from: URL(fileURLWithPath: normalized)),
                    disposition: disposition, childSourceVersionID: nil, contentHash: nil, detail: detail), dest: nil))
                ordinal += 1
            }
        }
        return (out, sawProblem, false)
    }

    /// The container type to recurse into for an extracted member: a plain ZIP, a RAR or a 7z; nil otherwise.
    static func nestedContainerType(fileURL: URL, originName: String) -> SourceType? {
        if isExpandableZip(fileURL: fileURL, originName: originName) { return .zip }
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 64)) ?? Data()
        let sniffed = SourceType.sniffMagicBytes(head)
        return sniffed == .rar || sniffed == .sevenZip ? sniffed : nil
    }
}
