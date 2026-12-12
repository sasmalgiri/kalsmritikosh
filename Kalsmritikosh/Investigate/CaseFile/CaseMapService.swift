//
//  CaseMapService.swift
//  Kalsmritikosh
//
//  Living case map, M1 (plan §5.3, §6.1): scoped, authorised loading of the case projection through the
//  EXISTING case services — the case file snapshot and custody manifest (CaseFileService, custody), the
//  contradiction review desk, hypotheses and evidence requests (InvestigationAnalysisService), and the map's
//  own v171 rows. Nothing here sends anything anywhere; opening or refreshing the map reads the ledger only.
//
//  • One revision boundary: the case's revision fence is read before and after; a load that saw the case
//    change is read again once, and if it changes again the result says it may mix two states.
//  • Each part loads or fails on its own; a failed part is shown as not loaded, never as empty.
//  • Every load carries the case id, a generation token and the scope fingerprint, so the screen can drop a
//    late result after a case switch, an erase or a scope change.
//  • Positions are only ever ADDED for new items (existing and pinned positions are never rewritten), and
//    never for a case that no longer exists.
//

import Foundation
import os

/// Where the map reads from: the existing services, as closures (the app passes its live services; tests
/// pass fixtures). Nil means the service is not available in this build/state — reported, not hidden.
public nonisolated struct CaseMapSources: Sendable {
    public var custody: (@Sendable (UUID) async throws -> [CustodyManifestEntry])?
    public var snapshot: @Sendable (UUID, [CustodyManifestEntry]) async throws -> CaseFileSnapshot?
    /// Source version → the document it was read into.
    public var objectsByVersion: @Sendable (Set<UUID>) async throws -> [UUID: UUID]
    public var contradictions: (@Sendable (UUID) async throws -> [CaseContradictionReviewItem])?
    public var hypotheses: (@Sendable (UUID) async throws -> [CaseMapHypothesis])?
    public var requests: (@Sendable (UUID) async throws -> [EvidenceRequestFile])?
    /// v176 — the case's supplied reports, points, qualifications, work links and action contracts.
    public var reports: (@Sendable (UUID) async throws -> CaseReportLedger)?
    /// S3 (MAP-06) — money movements read from the case's documents (the knowledge objects in scope). Nil: not available.
    public var money: (@Sendable (UUID, Set<UUID>) async throws -> [FundsTransaction])? = nil
    /// S7 (MONEY-01) — the case's canonical financial records. Nil: not available.
    public var moneyLedger: (@Sendable (UUID) async throws -> CaseMoneyLedger)? = nil
    /// Map story P2 — what the case's documents (their records in the library) say about people, for the entities the case's
    /// people are linked to; and the case people's profile lines. Nil: not available.
    public var ledger: (@Sendable (UUID, Set<UUID>, Set<UUID>) async throws -> CaseMapLedgerFacts)? = nil
    public var personAttributes: (@Sendable (UUID) async throws -> [CasePersonAttribute])? = nil
    /// Map story P5 — the case's AI proposals, read through the case's AI assistant (pending link proposals are drawn as
    /// suggestions). Nil: not available.
    public var proposals: (@Sendable (UUID) async throws -> [CaseAIProposal])? = nil
    /// Deep dive batch 5 — the stored positions of one frame ("" — the case map) and the saved views. Nil: read from `map`
    /// (tests pass a failing read to prove a failed read never overwrites what is stored).
    public var layoutRead: (@Sendable (UUID, String) async throws -> [CaseMapNodeID: CaseMapPlacement])? = nil
    public var viewsRead: (@Sendable (UUID) async throws -> [CaseMapSavedView])? = nil
    public var map: CaseMapRepository

    func readLayout(_ caseID: UUID, frame: String) async throws -> [CaseMapNodeID: CaseMapPlacement] {
        try await CaseAccessPolicy.requireRead(map.database, caseID: caseID)
        if let layoutRead { return try await layoutRead(caseID, frame) }
        return try await map.layout(caseID: caseID, frame: frame)
    }

    func readViews(_ caseID: UUID) async throws -> [CaseMapSavedView] {
        try await CaseAccessPolicy.requireRead(map.database, caseID: caseID)
        if let viewsRead { return try await viewsRead(caseID) }
        return try await map.views(caseID: caseID)
    }

    public init(custody: (@Sendable (UUID) async throws -> [CustodyManifestEntry])?,
                snapshot: @escaping @Sendable (UUID, [CustodyManifestEntry]) async throws -> CaseFileSnapshot?,
                objectsByVersion: @escaping @Sendable (Set<UUID>) async throws -> [UUID: UUID],
                contradictions: (@Sendable (UUID) async throws -> [CaseContradictionReviewItem])?,
                hypotheses: (@Sendable (UUID) async throws -> [CaseMapHypothesis])?,
                requests: (@Sendable (UUID) async throws -> [EvidenceRequestFile])?,
                reports: (@Sendable (UUID) async throws -> CaseReportLedger)? = nil,
                map: CaseMapRepository) {
        self.custody = custody; self.snapshot = snapshot; self.objectsByVersion = objectsByVersion
        self.contradictions = contradictions; self.hypotheses = hypotheses; self.requests = requests; self.reports = reports; self.map = map
    }

    /// The live sources over the app's services. The case file is read as the map shows it, with the journal
    /// read incrementally (M9 §13.3: only rows written since the last read are read again).
    public static func live(database: Database, caseFiles: CaseFileService, custody: InvestigationCustodyService?,
                            analysis: InvestigationAnalysisService?, desk: InvestigationContradictionGapService?,
                            objects: KnowledgeObjectRepository) -> CaseMapSources {
        let journal = CaseMapJournalCache(file: caseFiles.file)
        return CaseMapSources(
            custody: custody.map { c in { id in try await c.manifest(caseID: id) } },
            snapshot: { id, custody in
                // The header first: an erased case reads as "not in the ledger", and its journal is forgotten.
                guard try await caseFiles.caseHeader(id) != nil else { await journal.forget(id); return nil }
                return try await caseFiles.snapshot(caseID: id, custody: custody, journal: try await journal.journal(caseID: id), forMap: true)
            },
            objectsByVersion: { versions in
                var map: [UUID: UUID] = [:]
                for (object, vs) in try await objects.sourceVersionsByObject(inSourceVersionIDs: versions) {
                    for v in vs where map[v] == nil || object.uuidString < (map[v]?.uuidString ?? "") { map[v] = object }
                }
                return map
            },
            contradictions: desk.map { d in { id in try await d.contradictionReviewItems(caseID: id) } },
            hypotheses: analysis.map { a in { id in
                var out: [CaseMapHypothesis] = []
                for h in try await a.hypotheses(caseID: id) { out.append(CaseMapHypothesis(hypothesis: h, evidence: try await a.evidence(hypothesisID: h.id))) }
                return out
            } },
            requests: analysis.map { a in { id in try await a.requestFiles(caseID: id) } },
            reports: { [file = caseFiles.file] id in try await file.reportLedger(caseID: id) },
            map: CaseMapRepository(database: database))
            .withMoney(database: database)
            .withMoneyLedger(caseFiles.file)
            .withLedgerLinks(database: database, file: caseFiles.file)
            .withProposals(database: database)
    }

    /// Map story P5 — the case's AI proposals, as the case's AI assistant reads them.
    func withProposals(database: Database) -> CaseMapSources {
        var s = self
        s.proposals = { id in try await CaseAIAssistService.proposals(database: database, caseID: id) }
        return s
    }

    /// Map story P2 — people, events, emails and relationships read from the case's documents, and people's organisations.
    func withLedgerLinks(database: Database, file: CaseFileRepository) -> CaseMapSources {
        var s = self
        let repo = CaseMapLedgerRepository(database: database)
        s.ledger = { _, objects, persons in try await repo.facts(objectIDs: objects, personEntities: persons) }
        s.personAttributes = { id in try await file.personAttributes(caseID: id) }
        return s
    }

    /// S7 (MONEY-01) — the money source over the case's own financial records.
    func withMoneyLedger(_ file: CaseFileRepository) -> CaseMapSources {
        var s = self
        s.moneyLedger = { id in try await file.moneyLedger(caseID: id) }
        return s
    }

    /// S3 (MAP-06) — the money source over FundsTrace: the payments the ledger read, kept to those recorded in the case's
    /// OWN documents, tied to amounts only where FundsTrace can without guessing, and grouped into transactions.
    func withMoney(database: Database) -> CaseMapSources {
        var s = self
        s.money = { _, objects in
            guard !objects.isEmpty else { return [] }
            let inCase = Set(objects.map { $0.uuidString.uppercased() })
            let snap = try await FundsTraceLoader.load(database)
            let edges = snap.edges.compactMap { e -> FundsPaymentEdge? in
                let docs = e.documentIDs.filter { inCase.contains($0.uppercased()) }
                return docs.isEmpty ? nil : FundsPaymentEdge(fromID: e.fromID, fromLabel: e.fromLabel, toID: e.toID, toLabel: e.toLabel, documentIDs: docs)
            }
            let amounts = snap.amounts.filter { inCase.contains($0.documentID.uppercased()) }
            return FundsTrace.transactions(FundsTrace.attribute(edges: edges, amounts: amounts).transfers)
        }
        return s
    }
}

/// M9 (§13.3) — the case journal as the map last read it, so a refresh reads only the rows written since. The
/// rows read before are reused only while their digest (number, verification, removal, review state, citations)
/// is unchanged; any difference, or any failed read, reads the whole journal again. One case is kept at a time.
public actor CaseMapJournalCache {
    private let file: CaseFileRepository
    private var caseID: UUID?
    private var entries: [CaseJournalEntry] = []
    private var maxRowID: Int64 = 0
    private var digest = ""
    /// How the last read was made (tests and the harness read it): rows reused, rows read.
    public private(set) var lastRead: (reused: Int, read: Int) = (0, 0)

    public init(file: CaseFileRepository) { self.file = file }

    public func forget(_ id: UUID) {
        guard caseID == id else { return }
        caseID = nil; entries = []; maxRowID = 0; digest = ""
    }

    /// The case's live journal entries, in the order `CaseFileRepository.journal(caseID:)` returns them.
    public func journal(caseID id: UUID) async throws -> [CaseJournalEntry] {
        if caseID == id {
            do {
                let delta = try await file.journalSince(caseID: id, afterRowID: maxRowID, known: digest)
                if !delta.changed {
                    let reused = entries.count
                    if !delta.entries.isEmpty { entries = Self.merge(entries, Self.ordered(delta.entries)) }
                    maxRowID = delta.maxRowID
                    digest = delta.digest
                    lastRead = (reused, delta.entries.count)
                    return entries
                }
            } catch {
                KalsmritikoshLog.app.error("Case map journal: the incremental read failed, reading it whole: \(error.localizedDescription, privacy: .public)")
            }
        }
        forget(caseID ?? id)
        let all = try await file.journalSince(caseID: id, afterRowID: Int64.min, known: nil)
        caseID = id; entries = Self.ordered(all.entries); maxRowID = all.maxRowID; digest = all.digest
        lastRead = (0, all.entries.count)
        return entries
    }

    /// The order of `CaseFileRepository.journal(caseID:)`: by event date (else when it was written), then when written.
    static func precedes(_ a: CaseJournalEntry, _ b: CaseJournalEntry) -> Bool {
        let ka = a.eventDate ?? a.createdAt, kb = b.eventDate ?? b.createdAt
        if ka != kb { return ka < kb }
        return a.createdAt < b.createdAt
    }
    static func ordered(_ list: [CaseJournalEntry]) -> [CaseJournalEntry] { list.sorted(by: precedes) }

    /// Two ordered lists merged in one pass (a refresh adds a few rows to many).
    static func merge(_ a: [CaseJournalEntry], _ b: [CaseJournalEntry]) -> [CaseJournalEntry] {
        var out: [CaseJournalEntry] = []
        out.reserveCapacity(a.count + b.count)
        var i = 0, j = 0
        while i < a.count, j < b.count {
            if precedes(b[j], a[i]) { out.append(b[j]); j += 1 } else { out.append(a[i]); i += 1 }
        }
        out += a[i...]; out += b[j...]
        return out
    }
}

/// One load of the case map.
public nonisolated struct CaseMapLoad: Sendable {
    public let caseID: UUID
    public let generation: UInt64
    /// The case scope the load was made under (CaseScopeFingerprinter over the case revision and its versions).
    public let scopeFingerprint: String?
    public let fence: String?
    public let projection: CaseMapProjection?
    public let placements: [CaseMapNodeID: CaseMapPlacement]
    public let views: [CaseMapSavedView]
    public let state: CaseMapLoadState
    /// Deep dive batch 5 — set when the saved views could not be read: `views` is then NOT the case's views (the screen
    /// keeps the view it shows and says so, rather than treating a failed read as "no saved views").
    public var viewsProblem: String? = nil
    /// Case plan 2026-11-16 (PERF-13): how long each stage of this read took, in order (milliseconds) — where the time of a
    /// load goes, measured in the app rather than guessed.
    public var stageTimings: [CaseMapStageTiming] = []
}

public nonisolated struct CaseMapStageTiming: Sendable, Equatable {
    public let stage: String
    public let milliseconds: Double
}

public actor CaseMapService {
    private let sources: CaseMapSources
    /// M9 (§13.3) — what the last projection built per chronology entry (one case; memory only).
    private var memo: CaseMapProjectionMemo?
    /// How many chronology entries the last load reused from the previous projection (tests and the harness).
    public private(set) var lastReusedEntries = 0
    public init(sources: CaseMapSources) { self.sources = sources }

    public nonisolated var repository: CaseMapRepository { sources.map }

    /// Read the case map for one case. Never throws: a failure is the load's state.
    public func load(caseID: UUID, generation: UInt64) async -> CaseMapLoad {
        let read = await loadUncached(caseID: caseID, generation: generation)
        // S3 (branch read path): a load read under one consistent fence is kept for branch reads.
        // S14 part 3 (PERF-04): kept with WHO read it; a read by another person never answers from it.
        if let p = read.projection, let fence = read.fence { cached = (caseID, fence, p, CaseAccessContext.principal) } else if cached?.caseID == caseID { cached = nil }
        return read
    }

    private func loadUncached(caseID: UUID, generation: UInt64) async -> CaseMapLoad {
        var last: CaseMapLoad?
        for attempt in 0..<2 {
            let before: String?
            do { before = try await sources.map.revisionFence(caseID: caseID) } catch {
                KalsmritikoshLog.app.error("Case map fence read failed: \(error.localizedDescription, privacy: .public)")
                before = nil
            }
            let read = await readOnce(caseID: caseID, generation: generation, fence: before)
            if read.projection == nil { return read }   // the case itself could not be read
            let after: String?
            do { after = try await sources.map.revisionFence(caseID: caseID) } catch {
                KalsmritikoshLog.app.error("Case map fence read failed: \(error.localizedDescription, privacy: .public)")
                after = nil
            }
            if let before, before == after { return read }
            last = read
            if attempt == 1 { break }
        }
        guard let read = last else {
            return CaseMapLoad(caseID: caseID, generation: generation, scopeFingerprint: nil, fence: nil, projection: nil, placements: [:], views: [],
                               state: .failed("The case map could not be read."))
        }
        return CaseMapLoad(caseID: caseID, generation: generation, scopeFingerprint: read.scopeFingerprint, fence: nil, projection: read.projection,
                           placements: read.placements, views: read.views,
                           state: .stale(String(localized: "map.state.changedWhileReading", defaultValue: "The case changed while the map was being read. What is shown may mix two moments — choose Refresh.", table: "Shell", bundle: L10n.bundle, comment: "Case map: the case changed while the map was read.")),
                           viewsProblem: read.viewsProblem)
    }

    private func readOnce(caseID: UUID, generation: UInt64, fence: String?) async -> CaseMapLoad {
        func failed(_ why: String) -> CaseMapLoad {
            CaseMapLoad(caseID: caseID, generation: generation, scopeFingerprint: nil, fence: fence, projection: nil, placements: [:], views: [], state: .failed(why))
        }
        var parts: [CaseMapPart: CaseMapPartState] = [:]
        // PERF-13: each stage's elapsed time, from one clock.
        let clock = ContinuousClock()
        var mark = clock.now
        var timings: [CaseMapStageTiming] = []
        func lap(_ stage: String) {
            let now = clock.now
            let d = mark.duration(to: now)
            timings.append(CaseMapStageTiming(stage: stage, milliseconds: Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15))
            mark = now
        }
        // Custody: the case's documents. A failed read is not an empty case.
        var custody: [CustodyManifestEntry] = []
        if let read = sources.custody {
            do { custody = try await read(caseID) } catch {
                KalsmritikoshLog.app.error("Case map custody read failed: \(error.localizedDescription, privacy: .public)")
                parts[.documents] = .failed("The case's documents could not be read: \(error.localizedDescription)")
            }
        } else {
            parts[.documents] = .unavailable("The custody record is not available yet.")
        }
        let snapshot: CaseFileSnapshot
        do {
            guard let s = try await sources.snapshot(caseID, custody) else {
                if memo?.caseID == caseID { memo = nil }   // an erased case keeps nothing in memory
                return failed("This case is not in the ledger (it may have been erased).")
            }
            snapshot = s
        } catch {
            KalsmritikoshLog.app.error("Case map snapshot read failed: \(error.localizedDescription, privacy: .public)")
            return failed("The case file could not be read: \(error.localizedDescription)")
        }
        parts[.caseFile] = .loaded
        lap("custody and case file")
        let versions = Set(custody.map(\.sourceVersionID))
        var documents: [CaseMapDocument] = []
        if parts[.documents] == nil {
            do {
                let objects = try await sources.objectsByVersion(versions)
                documents = try await sources.map.documents(versionIDs: versions, objectsByVersion: objects)
                parts[.documents] = .loaded
            } catch {
                KalsmritikoshLog.app.error("Case map documents read failed: \(error.localizedDescription, privacy: .public)")
                parts[.documents] = .failed("The case's documents could not be read: \(error.localizedDescription)")
            }
        }
        lap("documents")
        func part<T: Sendable>(_ p: CaseMapPart, _ read: (@Sendable (UUID) async throws -> [T])?) async -> [T] {
            guard let read else { parts[p] = .unavailable("Not available yet."); return [] }
            do { let v = try await read(caseID); parts[p] = .loaded; return v } catch {
                KalsmritikoshLog.app.error("Case map \(p.rawValue, privacy: .public) read failed: \(error.localizedDescription, privacy: .public)")
                parts[p] = .failed(error.localizedDescription)
                return []
            }
        }
        let contradictions = await part(.contradictions, sources.contradictions)
        let hypotheses = await part(.hypotheses, sources.hypotheses)
        let requests = await part(.requests, sources.requests)
        let links = await part(.investigatorLinks, { [map = sources.map] id in try await map.links(caseID: id) })
        // Map story P4 — the automatic lines the person dismissed, read with their own links (a failed read is that part not
        // loaded: no dismissed line is drawn again as if it had never been dismissed — the part's banner says so).
        var dismissals: [CaseMapLinkDismissal] = []
        if parts[.investigatorLinks]?.isLoaded == true {
            do { dismissals = try await sources.map.dismissals(caseID: caseID) } catch {
                KalsmritikoshLog.app.error("Case map dismissed lines read failed: \(error.localizedDescription, privacy: .public)")
                parts[.investigatorLinks] = .failed("The automatic lines you dismissed could not be read: \(error.localizedDescription)")
            }
        }
        lap("contradictions, explanations, requests and links")
        // S3 (MAP-06): money movements in the case's own documents. A failed read is a part not loaded, never "no money".
        var money: [FundsTransaction] = []
        if let read = sources.money {
            if parts[.documents]?.isLoaded == true {
                do { money = try await read(caseID, Set(documents.compactMap(\.objectID))); parts[.money] = .loaded } catch {
                    KalsmritikoshLog.app.error("Case map money read failed: \(error.localizedDescription, privacy: .public)")
                    parts[.money] = .failed(error.localizedDescription)
                }
            } else {
                parts[.money] = .unavailable("The case's documents could not be read, so their money movements could not be either.")
            }
        } else {
            parts[.money] = .unavailable("Money movements are not available in this build.")
        }
        // S7 (MONEY-01): the case's canonical money records. A failed read is the money part not loaded, never "no money".
        var moneyLedger: CaseMoneyLedger? = nil
        if let read = sources.moneyLedger {
            do { moneyLedger = try await read(caseID) } catch {
                KalsmritikoshLog.app.error("Case map money records read failed: \(error.localizedDescription, privacy: .public)")
                parts[.money] = .failed(error.localizedDescription)
            }
        }
        lap("money")
        var reportLedger = CaseReportLedger()
        if let read = sources.reports {
            do { reportLedger = try await read(caseID); parts[.reports] = .loaded } catch {
                KalsmritikoshLog.app.error("Case map reports read failed: \(error.localizedDescription, privacy: .public)")
                parts[.reports] = .failed(error.localizedDescription)
            }
        } else {
            parts[.reports] = .unavailable("Not available yet.")
        }

        lap("reports")
        // Map story P2: what the case's documents say about its people. A failed read is a part not loaded, never "no links".
        var ledgerFacts: CaseMapLedgerFacts? = nil
        var attributes: [CasePersonAttribute] = []
        if let read = sources.ledger {
            if parts[.documents]?.isLoaded == true {
                do {
                    attributes = try await sources.personAttributes?(caseID) ?? []
                    ledgerFacts = try await read(caseID, Set(documents.compactMap(\.objectID)), Set(snapshot.people.compactMap(\.entityID)))
                    parts[.ledgerLinks] = .loaded
                } catch {
                    KalsmritikoshLog.app.error("Case map people-in-documents read failed: \(error.localizedDescription, privacy: .public)")
                    parts[.ledgerLinks] = .failed(error.localizedDescription)
                }
            } else {
                parts[.ledgerLinks] = .unavailable("The case's documents could not be read, so what they say about people could not be either.")
            }
        } else {
            parts[.ledgerLinks] = .unavailable("People in the documents are not available in this build.")
        }
        lap("people in the documents")
        // Map story P5 — the AI's suggestions waiting for a person. A failed read is a part not loaded, never "no suggestions".
        var proposals: [CaseAIProposal] = []
        if let read = sources.proposals {
            do { proposals = try await read(caseID); parts[.aiProposals] = .loaded } catch {
                KalsmritikoshLog.app.error("Case map AI suggestions read failed: \(error.localizedDescription, privacy: .public)")
                parts[.aiProposals] = .failed(error.localizedDescription)
            }
        } else {
            parts[.aiProposals] = .unavailable("The AI's suggestions are not available in this build.")
        }
        // M9 (§13.3): chronology entries unchanged since the last projection of this case are reused, not rebuilt.
        var input = CaseMapInput(snapshot: snapshot, documents: documents, contradictions: contradictions,
                                 hypotheses: hypotheses, requests: requests, investigatorLinks: links,
                                 reportLedger: reportLedger, parts: parts)
        input.money = money
        input.moneyLedger = moneyLedger
        input.ledger = ledgerFacts
        input.personAttributes = attributes
        input.dismissals = dismissals
        input.proposals = proposals
        let built = CaseMapProjector.project(input,
                                             reusing: memo?.caseID == caseID ? memo : nil)
        let projection = built.projection
        memo = built.memo
        lastReusedEntries = built.memo.reusedEntries
        lap("projection")
        let fingerprint = CaseScopeFingerprinter.fingerprint(caseID: caseID, caseRevision: snapshot.caseHeader.revision,
                                                             scope: .authorizing(versions)).value
        // Layout: stored positions are kept as they are; only items without one are placed and stored.
        var placements: [CaseMapNodeID: CaseMapPlacement] = [:]
        var views: [CaseMapSavedView] = []
        var viewsProblem: String?
        do {
            let stored = try await sources.readLayout(caseID, frame: "")
            placements = CaseMapLayout.placeNew(projection, existing: stored)
            let added = placements.filter { stored[$0.key] == nil }
            if !added.isEmpty {
                do { try await sources.map.savePlacements(caseID: caseID, added, kind: .placed, actor: CaseMapRepository.appActor) } catch {
                    // Not saved (e.g. the case was erased meanwhile): shown for now, placed again next time.
                    KalsmritikoshLog.app.error("Case map positions not saved: \(error.localizedDescription, privacy: .public)")
                }
            }
        } catch {
            // Placed for now and NOT saved: the stored positions and pins stay as they are for the next read.
            KalsmritikoshLog.app.error("Case map layout read failed: \(error.localizedDescription, privacy: .public)")
            placements = CaseMapLayout.placeNew(projection, existing: [:])
        }
        lap("layout (placed and stored)")
        // Deep dive batch 5 — the views are read on their own: a failed views read no longer throws the stored layout away.
        do { views = try await sources.readViews(caseID) } catch {
            KalsmritikoshLog.app.error("Case map saved views read failed: \(error.localizedDescription, privacy: .public)")
            viewsProblem = "The saved views could not be read: \(error.localizedDescription). The view you had open is kept; choose Refresh."
        }
        lap("saved views")
        var load = CaseMapLoad(caseID: caseID, generation: generation, scopeFingerprint: fingerprint, fence: fence, projection: projection,
                               placements: placements, views: views, state: projection.loadState, viewsProblem: viewsProblem)
        load.stageTimings = timings
        return load
    }

    // MARK: - S3: branch-scoped read path (plan §11; GRAPH-07, MAP-04)

    /// The last projection read under one consistent fence (one case; memory only).
    /// S14 part 3 (PERF-04) — keyed by case, revision fence AND the acting principal: the cache never answers a read by
    /// someone else, and a non-owner's branch read always re-reads (re-checking their access), so revoking a role takes
    /// effect at the next branch read even though the case's fence did not change. The owner (nil) cannot be revoked.
    private var cached: (caseID: UUID, fence: String, projection: CaseMapProjection, principal: CaseAccessPrincipal?)?
    /// How the last branch read was answered (tests and the harness).
    public private(set) var lastBranchRead: CaseMapBranchRead.Source?

    /// Unified path R2-E (PERF-04, SIMULATED reconnection; not tested yet) — after a (simulated) shared service
    /// reconnects, nothing read before it answers a branch read: the next read re-reads the case.
    public func noteReconnected() {
        cached = nil
        memo = nil
    }

    /// Read one branch: the frame over `anchor` and its records within `budget`, cycle-safe, with the continuation. When
    /// the case's revision fence is unchanged since the last full read, the branch comes from that read — only the fence's
    /// indexed counts are read, never every table (a pan or an expand does not reload the case). When it changed, or
    /// nothing was read yet, the case is read again first, and the result says so.
    public func branch(caseID: UUID, anchor: CaseMapNodeID, budget: Int = 2_000, generation: UInt64 = 0) async -> CaseMapBranchRead {
        var source: CaseMapBranchRead.Source = .cached
        var fenceNow: String?
        do { fenceNow = try await sources.map.revisionFence(caseID: caseID) } catch {
            KalsmritikoshLog.app.error("Case map branch fence read failed: \(error.localizedDescription, privacy: .public)")
        }
        let principal = CaseAccessContext.principal
        if cached?.caseID != caseID || fenceNow == nil || cached?.fence != fenceNow || cached?.principal != principal || principal != nil {
            source = .reread
            _ = await load(caseID: caseID, generation: generation)
        }
        lastBranchRead = source
        guard let c = cached, c.caseID == caseID, c.principal == principal else {
            return CaseMapBranchRead(caseID: caseID, anchor: anchor, frame: nil, traversal: nil, source: source,
                                     problem: "The case could not be read in one consistent state; choose Refresh.")
        }
        guard let frame = CaseMapFrames.frame(of: anchor, in: c.projection) else {
            return CaseMapBranchRead(caseID: caseID, anchor: anchor, frame: nil, traversal: nil, source: source,
                                     problem: "That item is not in this case's map (it may have been removed, erased or left the case scope).")
        }
        return CaseMapBranchRead(caseID: caseID, anchor: anchor, frame: frame, traversal: CaseMapFrames.traverse(from: anchor, in: c.projection, budget: budget),
                                 source: source, problem: nil)
    }

    // MARK: - Smart-map M1: open a record as a frame

    /// "Open as frame": the frame over `anchor` in `projection` (a projection — identities only, no copy of a record)
    /// with its own positions: the ones stored for this frame, and new members placed around the anchor and stored
    /// (existing and pinned positions never move). Nil when the record is not in the projection. With `store: false`
    /// (a recorded state is shown read-only) nothing is written.
    /// Deep dive batch 5 — when the frame's stored positions cannot be read, its items are placed for now and NOTHING is
    /// saved (every item looked new, so the saved positions and pins were written over); `problem` says so.
    /// Map story P6 — the person's own moves and pins in one story layout (frame key "story:<layout>"). Nothing is placed or
    /// written here: the story layout is computed from the records each time, and only the person's own changes are stored.
    public func storyLayout(caseID: UUID, frameKey: String) async throws -> [CaseMapNodeID: CaseMapPlacement] {
        try await CaseAccessPolicy.requireRead(sources.map.database, caseID: caseID)
        return try await sources.readLayout(caseID, frame: frameKey)
    }

    public func openFrame(caseID: UUID, anchor: CaseMapNodeID, in projection: CaseMapProjection,
                          store: Bool = true) async -> (frame: CaseMapFrame, placements: [CaseMapNodeID: CaseMapPlacement], problem: String?)? {
        guard projection.caseID == caseID, let frame = CaseMapFrames.frame(of: anchor, in: projection) else { return nil }
        var stored: [CaseMapNodeID: CaseMapPlacement] = [:]
        var problem: String?
        if store {
            do { stored = try await sources.readLayout(caseID, frame: frame.key) } catch {
                KalsmritikoshLog.app.error("Case map frame layout read failed: \(error.localizedDescription, privacy: .public)")
                problem = "This frame's saved positions could not be read: \(error.localizedDescription). Its items are placed for now and nothing was saved over the saved positions or pins — choose Refresh."
            }
        }
        let placements = CaseMapLayout.placeFrame(frame, existing: stored)
        let added = placements.filter { stored[$0.key] == nil }
        if store, problem == nil, !added.isEmpty {
            do { try await sources.map.savePlacements(caseID: caseID, frame: frame.key, added, kind: .placed, actor: CaseMapRepository.appActor) } catch {
                KalsmritikoshLog.app.error("Case map frame positions not saved: \(error.localizedDescription, privacy: .public)")
            }
        }
        return (frame, placements, problem)
    }
}

/// S3 — one branch read (CaseMapService.branch).
public nonisolated struct CaseMapBranchRead: Sendable {
    public enum Source: String, Sendable, Equatable {
        /// The case was unchanged since the last full read: only the revision fence was read.
        case cached
        /// The case changed (or was not read yet): it was read again first.
        case reread
    }
    public let caseID: UUID
    public let anchor: CaseMapNodeID
    public let frame: CaseMapFrame?
    public let traversal: CaseMapTraversal?
    public let source: Source
    public let problem: String?
}
