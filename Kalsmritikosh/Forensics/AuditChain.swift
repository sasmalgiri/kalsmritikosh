//
//  AuditChain.swift
//  Kalsmritikosh
//
//  AUD-CHAIN (SAP-inspired change-document audit trail) — a tamper-EVIDENT hash
//  chain that SEALS the app's existing append-only audit ledgers
//  (custody_events + fact_reviews). It introduces NO second source of truth:
//  each seal is a hash over one already-recorded, immutable audit event.
//
//  Chain rule (identical shape to the forensic-industry / SAP change-document
//  pattern): events are ordered deterministically by (occurredAt, source,
//  eventID); each seal stores entry_hash = HMAC(payload_hash || prev_hash),
//  where prev_hash is the previous seal's entry_hash (a fixed genesis for the
//  first). Any insertion, edit, deletion or reordering of a sealed event
//  breaks the chain at that point, and `verify()` reports the first broken seq.
//
//  Sealing is append-only and idempotent (a seen event is never re-sealed);
//  it runs off the query path on a background schedule and can be triggered
//  after a recordable operation. Verification is a user-facing action
//  ("Verify integrity" in the Audit view).
//
//  Threat model (honest): the HMAC secret lives in the Keychain (see
//  AuditChainSecret), separate from the SQLite ledger, so an actor who edits
//  the database file cannot forge a valid chain without also extracting the
//  Keychain secret. When no Keychain is available (some test/headless
//  contexts) a per-database secret is used instead — that still detects
//  accidental corruption and non-malicious tampering, which is the claim the
//  UI makes.
//

import Foundation
import CryptoKit
import os

/// One already-recorded audit event, reduced to the stable fields the chain
/// seals. Each source ledger produces these in deterministic order.
public struct AuditChainEvent: Sendable, Equatable {
    public enum Source: String, Sendable, CaseIterable {
        case custody, review, governance, caseAction, caseEvent, findingsApproval, hypothesisDecision
        /// S5 (TIME-07, v181): investigator-drawn map links, case review decisions and produced outputs.
        case mapLink, reviewDecision, caseOutput
        /// ALCOA ALC-07 (v212): AI records and runs, AI-record decisions, the outbound record, source versions, erasure
        /// registers and case record revisions (AuditChainLedgerSources).
        case aiRecord, aiRun, aiDecision, outbound, sourceVersion, erasure, recordRevision
        /// ALCOA ALC-11 (v216): who opened a case, an original or an export, made an export, reviewed AI findings (CaseAccessLog).
        case accessEvent
        /// ALCOA ALC-12 (admitted by v216): the wall clock moved over two minutes against the monotonic clock (ClockMonitor).
        case clockEvent
        /// ALCOA ALC-21 (v222): a "Rotate keys" (KeyRotation).
        case keyRotation
        /// Map history (v231): a recorded version of a case map (its digest, parent and trigger), each card's layout change,
        /// an automatic line dismissed or shown again, and a finished Auto-fill run (its undo is its own event)
        /// (CaseAuditSources.mapEvents).
        case mapVersion, mapLayout, mapLineDismissal, autofillRun
        /// Case workflow (v232): a version of the person's own template, a template withdrawn or brought back, and a case's
        /// use of a template (CaseAuditSources.workflowEvents).
        case workflowTemplate
        /// CS2 (v234): each revision of a case's professional context (CaseAuditSources.contextEvents).
        case caseContext
    }
    public let source: Source
    public let eventID: UUID
    public let occurredAt: Date
    /// Canonical, deterministic string of the event's immutable fields. Sorted
    /// `key=value;` pairs (never JSON — key order must be stable across runs).
    public let canonicalPayload: String

    public nonisolated init(source: Source, eventID: UUID, occurredAt: Date, canonicalPayload: String) {
        self.source = source
        self.eventID = eventID
        self.occurredAt = occurredAt
        self.canonicalPayload = canonicalPayload
    }
}

public struct AuditChainVerification: Sendable, Equatable {
    public let sealedCount: Int
    /// nil when the chain is intact end-to-end.
    public let firstBrokenSeq: Int?
    /// A sealed event that no longer exists in the source ledgers (a deletion —
    /// tamper). Reported as a break.
    public let missingEventSeq: Int?
    /// Recorded audit events not yet sealed (informational, NOT tamper — the
    /// next seal pass covers them).
    public let unsealedCount: Int
    /// ALCOA ALC-06 — sealed events whose HMAC key is not on this Mac (e.g. seals made with an older device-only secret,
    /// read after a restore or on a new Mac): their order, links and keyless public chain are checked, their HMAC is not.
    public var keyUnavailableCount: Int = 0
    /// ALCOA fix (v215) — sealed events whose rows a RECORDED erasure removed (each matched by a content-free tombstone that
    /// the erasure's sealed register binds). Not a break; reported with the count.
    public var erasedRecordedCount: Int = 0
    public var isIntact: Bool { firstBrokenSeq == nil && missingEventSeq == nil }
    /// S5 (TIME-07) — the result in words with what the check cannot show (tamper-evident, not tamper-proof).
    /// As recorded (reports, the integrity report): English. On screen: `shownStatusLine` (CS3c).
    public var statusLine: String { statusText(L10n.englishBundle) }
    public var shownStatusLine: String { statusText(L10n.bundle) }

    public func statusText(_ b: Bundle) -> String {
        var s: String
        if let seq = missingEventSeq { s = String(localized: "BROKEN — a sealed event (position \(seq)) is missing from the ledger. The record was changed or damaged after it was sealed.", bundle: b) }
        else if let seq = firstBrokenSeq { s = String(localized: "BROKEN — the chain fails at position \(seq). An event was altered or reordered after it was sealed.", bundle: b) }
        else {
            if unsealedCount > 0 {
                s = String(localized: "No change detected in \(sealedCount) sealed events (just recorded, pending the next seal: \(unsealedCount)).", bundle: b)
            } else {
                s = String(localized: "No change detected in \(sealedCount) sealed events.", bundle: b)
            }
            if erasedRecordedCount > 0 {
                s += " " + String(localized: "\(erasedRecordedCount) rows erased (recorded): removed by a recorded erasure, each matched by its seal tombstone.", bundle: b)
            }
            if keyUnavailableCount > 0 {
                s += " " + String(localized: "\(keyUnavailableCount) older seals were made with a key kept only on the Mac that sealed them; here only their order and public links could be checked.", bundle: b)
            }
        }
        return s + " " + CaseAuditSources.trustText(b)
    }
}

public actor AuditChainService {
    public struct Row: Sendable {
        public let seq: Int
        public let source: String
        public let eventID: UUID
        public let occurredAt: Date
        public let payloadHash: String
        public let prevHash: String
        public let entryHash: String
        public let publicPrev: String?
        public let publicHash: String?
        /// ALCOA ALC-06 — the key that sealed the row (nil: before key ids — the device-only secret).
        public var keyID: String? = nil
    }

    static let genesis = "GENESIS-audit-chain-v1"
    /// Genesis of the PUBLIC (keyless SHA-256) chain — Phase D. The public
    /// chain lets an OUTSIDE verifier replay the ledger from exported event
    /// payloads to the head SIGNED in the conformance envelope; the HMAC
    /// chain remains the local tamper-evidence (its key never leaves the
    /// Keychain). Rule v2 (eighth audit) binds seq/source/eventID/occurredAt
    /// into every link, not just the payload; rows sealed under earlier rules
    /// carry no public hash (reset by migration v116) — the public chain
    /// starts at the first post-v116 seal, stated on the wire.
    public static let publicGenesis = PublicAuditChain.genesis

    private let database: Database
    private let secret: SymmetricKey
    /// ALCOA ALC-06 — the id stored on new seals, and every key this Mac holds by id (old seals keep verifying).
    private let sealingKeyID: String
    private let keys: [String: SymmetricKey]
    /// Ordered-event providers for each source ledger (injected so the service
    /// stays free of repository-specific decode logic and is trivially
    /// testable). THROWING (eighth audit): a provider that cannot read its
    /// ledger must fail the whole seal/verify — a partial event set would
    /// otherwise let a truncated chain report intact.
    private let eventProvider: @Sendable () async throws -> [AuditChainEvent]

    public init(database: Database,
                secret: Data,
                eventProvider: @escaping @Sendable () async throws -> [AuditChainEvent]) {
        self.database = database
        self.secret = SymmetricKey(data: secret)
        self.sealingKeyID = AuditChainSecret.deviceKeyID
        self.keys = [AuditChainSecret.deviceKeyID: SymmetricKey(data: secret)]
        self.eventProvider = eventProvider
    }

    /// ALCOA ALC-06 — seal with `keys[sealingKeyID]` (stored on each seal) and verify each seal with the key it names.
    /// Never rewrites an earlier seal.
    public init(database: Database, keys: [String: Data], sealingKeyID: String,
                eventProvider: @escaping @Sendable () async throws -> [AuditChainEvent]) {
        self.database = database
        let all = keys.mapValues { SymmetricKey(data: $0) }
        self.keys = all
        self.sealingKeyID = all[sealingKeyID] == nil ? (all.keys.sorted().first ?? sealingKeyID) : sealingKeyID
        self.secret = all[self.sealingKeyID] ?? SymmetricKey(data: Data(repeating: 0, count: 32))
        self.eventProvider = eventProvider
    }

    /// The id written on new seals.
    public var currentKeyID: String { sealingKeyID }

    // MARK: - HMAC

    private func hmac(_ message: String) -> String {
        Self.hmac(message, key: secret)
    }

    /// Speed PERF-27 (owner 2026-11-23) — not tested yet: the same HMAC, callable off the actor (parallel
    /// verify); hex via a lookup table instead of one String(format:) per byte.
    private nonisolated static func hmac(_ message: String, key: SymmetricKey) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: key)
        let digits: [UInt8] = Array("0123456789abcdef".utf8)
        var out = [UInt8](); out.reserveCapacity(64)
        for b in mac { out.append(digits[Int(b >> 4)]); out.append(digits[Int(b & 0x0f)]) }
        return String(decoding: out, as: UTF8.self)
    }

    private static func order(_ a: AuditChainEvent, _ b: AuditChainEvent) -> Bool {
        if a.occurredAt != b.occurredAt { return a.occurredAt < b.occurredAt }
        if a.source != b.source { return a.source.rawValue < b.source.rawValue }
        return a.eventID.uuidString < b.eventID.uuidString
    }

    // MARK: - Seal (append-only, idempotent)

    /// Append seals for every recorded audit event not yet sealed, in canonical
    /// order, continuing the existing chain. Returns the number newly sealed.
    @discardableResult
    public func seal(now: Date = Date()) async throws -> Int {
        let events = try await eventProvider().sorted(by: Self.order)
        let sealedIDs = try await sealedEventKeys()
        var (lastSeq, prevHash) = try await tail()
        var publicPrev = try await publicTailHash()

        var appended = 0
        // Speed PERF-27 (owner 2026-11-23) — not tested yet: every new seal is computed first and written
        // in ONE savepoint (one transaction instead of one per event); the links are computed exactly as
        // before, continuing from the stored tail.
        var inserts: [[SQLValue]] = []
        for e in events {
            let key = e.source.rawValue + ":" + e.eventID.uuidString
            if sealedIDs.contains(key) { continue }
            let payloadHash = hmac(e.canonicalPayload)
            let entryHash = hmac(payloadHash + prevHash)
            let seq = lastSeq + 1
            // Phase D — the parallel PUBLIC chain. Rule v2: the link binds the
            // FULL entry (seq/source/eventID/occurredAt/payload), the same
            // canonical string an outside verifier recomputes from the trail.
            let publicHash = PublicAuditChain.link(
                entry: PublicAuditChain.canonicalEntry(seq: seq, source: e.source.rawValue,
                                                       eventID: e.eventID, occurredAt: e.occurredAt,
                                                       payload: e.canonicalPayload),
                prev: publicPrev)
            inserts.append([.integer(Int64(seq)), .text(e.source.rawValue), .uuid(e.eventID),
                            .date(e.occurredAt), .text(payloadHash), .text(prevHash), .text(entryHash), .date(now),
                            .text(publicPrev), .text(publicHash), .text(sealingKeyID)])
            lastSeq = seq
            prevHash = entryHash
            publicPrev = publicHash
            appended += 1
        }
        guard !inserts.isEmpty else { return 0 }
        let rows = inserts
        try await database.withSavepoint("audit_chain_seal") { db in
            for binds in rows {
                try db.exec("""
                INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at, public_prev, public_hash, key_id)
                VALUES (?,?,?,?,?,?,?,?,?,?,?);
                """, binds)
            }
        }
        return appended
    }

    /// Head of the PUBLIC chain (last non-null public hash; genesis before
    /// the first post-v114 seal). This is what the conformance envelope signs.
    public func publicHead() async throws -> String {
        try await publicTailHash()
    }

    private func publicTailHash() async throws -> String {
        let rows = try await database.query(
            "SELECT public_hash FROM audit_chain WHERE public_hash IS NOT NULL ORDER BY seq DESC LIMIT 1;", [])
        return rows.first?.string(0) ?? Self.publicGenesis
    }

    /// The exportable public trail (Phase D): every sealed event that carries
    /// a public hash, with its canonical payload — METADATA ONLY, never
    /// document content. An outside verifier folds SHA-256 over these to the
    /// signed head. Rows sealed pre-v114 are not exportable (no public link).
    public func publicTrail() async throws -> [AuditTrailEntry] {
        let rows = try await database.query("""
        SELECT seq, source, event_id, public_prev, public_hash
        FROM audit_chain WHERE public_hash IS NOT NULL ORDER BY seq ASC;
        """, [])
        // Payload AND occurrence time come from the AUTHORITATIVE source
        // events, never from audit_chain's stored copies (ninth audit) —
        // the exported trail is exactly what replays to the sealed links.
        var eventByKey: [String: (payload: String, occurredAt: Date)] = [:]
        for e in try await eventProvider() {
            eventByKey[e.source.rawValue + ":" + e.eventID.uuidString] = (e.canonicalPayload, e.occurredAt)
        }
        return rows.compactMap { r in
            guard let seq = r.int(0), let source = r.string(1), let id = r.uuid(2),
                  let prev = r.string(3), let hash = r.string(4),
                  let event = eventByKey[source + ":" + id.uuidString] else { return nil }
            return AuditTrailEntry(seq: Int(seq), source: source, eventID: id, occurredAt: event.occurredAt,
                                   canonicalPayload: event.payload, publicPrev: prev, publicHash: hash)
        }
    }

    // MARK: - Verify

    /// Recompute the chain over the sealed events (re-deriving each payload hash
    /// from the CURRENT source ledgers) and confirm every link. Reports the
    /// first broken seq, any deleted sealed event, and the count of recorded
    /// events not yet sealed.
    public func verify() async throws -> AuditChainVerification {
        let rows = try await allSeals()
        // Current source events, keyed for re-derivation. The provider is
        // the AUTHORITY for payload and occurrence time — stored copies in
        // audit_chain are convenience, never trusted.
        var eventByKey: [String: (payload: String, occurredAt: Date)] = [:]
        for e in try await eventProvider() {
            eventByKey[e.source.rawValue + ":" + e.eventID.uuidString] = (e.canonicalPayload, e.occurredAt)
        }

        // Speed PERF-27 (owner 2026-11-23) — not tested yet: the rows are checked in parallel ranges. A
        // range starts from the STORED entry hash (and last stored public hash) of the row before it —
        // exactly what the serial walk would carry there, since it only gets that far when every earlier
        // row matched. The earliest failing row across ranges is reported, as before.
        // ALCOA fix (v215) — the seals of rows recorded erasures removed (content-free tombstones bound by the sealed register).
        let tombstones = try await AuditChainTombstones.recorded(database)
        let issue = Self.firstIssue(rows: rows, events: eventByKey, keys: keys, tombstones: tombstones)
        let keyless = rows.filter { keys[$0.keyID ?? AuditChainSecret.deviceKeyID] == nil }.count
        let erased = rows.filter { eventByKey[$0.source + ":" + $0.eventID.uuidString] == nil && tombstones[$0.source + ":" + $0.eventID.uuidString] != nil }.count
        if let issue {
            var v = issue.missing
                ? AuditChainVerification(sealedCount: rows.count, firstBrokenSeq: nil, missingEventSeq: issue.seq, unsealedCount: 0)
                : AuditChainVerification(sealedCount: rows.count, firstBrokenSeq: issue.seq, missingEventSeq: nil, unsealedCount: 0)
            v.keyUnavailableCount = keyless
            v.erasedRecordedCount = erased
            return v
        }

        let sealedKeys = Set(rows.map { $0.source + ":" + $0.eventID.uuidString })
        let unsealed = eventByKey.keys.filter { !sealedKeys.contains($0) }.count
        var v = AuditChainVerification(sealedCount: rows.count, firstBrokenSeq: nil,
                                       missingEventSeq: nil, unsealedCount: unsealed)
        v.keyUnavailableCount = keyless
        v.erasedRecordedCount = erased
        return v
    }

    private nonisolated static func firstIssue(rows: [Row], events: [String: (payload: String, occurredAt: Date)],
                                               keys: [String: SymmetricKey],
                                               tombstones: [String: String] = [:]) -> (index: Int, seq: Int, missing: Bool)? {
        guard !rows.isEmpty else { return nil }
        // The public prev at each row's start: the last stored public hash before it (genesis if none).
        var publicStart = [String](repeating: publicGenesis, count: rows.count)
        var lastPublic = publicGenesis
        for i in rows.indices {
            publicStart[i] = lastPublic
            if let h = rows[i].publicHash { lastPublic = h }
        }
        let workers = max(1, min(ProcessInfo.processInfo.activeProcessorCount, rows.count / 256))
        let size = (rows.count + workers - 1) / workers
        let results = UnsafeMutableBufferPointer<(index: Int, seq: Int, missing: Bool)?>.allocate(capacity: workers)
        results.initialize(repeating: nil)
        defer { results.deallocate() }
        nonisolated(unsafe) let out = results
        DispatchQueue.concurrentPerform(iterations: workers) { w in
            let lo = w * size, hi = min(rows.count, lo + size)
            guard lo < hi else { return }
            var prev = lo == 0 ? genesis : rows[lo - 1].entryHash
            var publicPrev = publicStart[lo]
            for i in lo..<hi {
                let row = rows[i]
                guard let event = events[row.source + ":" + row.eventID.uuidString] else {
                    // ALCOA fix (v215) — removed by a recorded erasure: its tombstone carries the seal's payload digest. The
                    // link is still checked (its stored digest + the previous entry → its entry hash); its payload cannot be.
                    guard let sealDigest = tombstones[row.source + ":" + row.eventID.uuidString], sealDigest == row.payloadHash,
                          row.prevHash == prev else {
                        out[w] = (i, row.seq, true); return
                    }
                    if let key = keys[row.keyID ?? AuditChainSecret.deviceKeyID], row.entryHash != hmac(row.payloadHash + prev, key: key) {
                        out[w] = (i, row.seq, false); return
                    }
                    if let storedPublicHash = row.publicHash {
                        if row.publicPrev != publicPrev { out[w] = (i, row.seq, false); return }
                        publicPrev = storedPublicHash
                    }
                    prev = row.entryHash
                    continue
                }
                // ALCOA ALC-06 — each seal is checked with the key it names; a key not on this Mac leaves the link order
                // and the keyless public chain to check (counted as keyUnavailableCount, never reported intact by HMAC).
                if let key = keys[row.keyID ?? AuditChainSecret.deviceKeyID] {
                    let expectedPayloadHash = hmac(event.payload, key: key)
                    let expectedEntryHash = hmac(row.payloadHash + prev, key: key)
                    if row.payloadHash != expectedPayloadHash || row.prevHash != prev || row.entryHash != expectedEntryHash {
                        out[w] = (i, row.seq, false); return
                    }
                } else if row.prevHash != prev {
                    out[w] = (i, row.seq, false); return
                }
                // NINTH AUDIT — stored occurred_at and public links are re-derived from the source event.
                if abs(row.occurredAt.timeIntervalSince1970 - event.occurredAt.timeIntervalSince1970) > 0.0005 {
                    out[w] = (i, row.seq, false); return
                }
                if let storedPublicHash = row.publicHash {
                    let expectedPublicHash = PublicAuditChain.link(
                        entry: PublicAuditChain.canonicalEntry(seq: row.seq, source: row.source,
                                                               eventID: row.eventID, occurredAt: event.occurredAt,
                                                               payload: event.payload),
                        prev: publicPrev)
                    if storedPublicHash != expectedPublicHash || row.publicPrev != publicPrev {
                        out[w] = (i, row.seq, false); return
                    }
                    publicPrev = expectedPublicHash
                }
                prev = row.entryHash
            }
        }
        return results.compactMap { $0 }.min { $0.index < $1.index }
    }

    // MARK: - Seal soon (map history, owner 2026-12-10)

    private var pendingSeal: Task<Void, Never>?

    /// After a case write: seal within `delay` instead of waiting for the ten-minute pass. Debounced — a burst of writes makes
    /// one seal. A failed seal is logged; the background pass tries again.
    public func sealSoon(after delay: Duration = .seconds(5)) {
        pendingSeal?.cancel()
        pendingSeal = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }   // cancelled: a newer write rescheduled it
            await self?.sealNowLogged()
        }
    }

    private func sealNowLogged() async {
        do { _ = try await seal() } catch {
            KalsmritikoshLog.storage.error("Audit chain: the seal after a case change failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - One case's record (map history, owner 2026-12-10: "check if audit trail is working or not")

    /// What "Check this case's record" found.
    public struct CaseRecordCheck: Sendable, Equatable {
        /// The whole chain's result (a case's events are links in the one chain).
        public let chain: AuditChainVerification
        /// This case's recorded events that are sealed.
        public let sealed: Int
        /// This case's recorded events not sealed yet (waiting for the next seal; not a fault).
        public let waiting: Int
        /// This case's sealed events whose recorded content no longer matches its seal (changed after it was sealed).
        public let changed: Int
        /// Where the whole chain is broken, when it is: whether that position is one of this case's events (nil: unknown —
        /// a removed event no longer says which case it belonged to).
        public let breakIsThisCase: Bool?

        /// The result in plain words.
        public var lines: [String] {
            var out: [String] = []
            let b = L10n.bundle
            out.append(String(localized: "\(sealed) of this case's recorded events are sealed.", bundle: b))
            if waiting > 0 { out.append(String(localized: "\(waiting) are waiting for the next seal (recorded just now; this is not a fault).", bundle: b)) }
            if changed > 0 {
                out.append(String(localized: "\(changed) sealed events were changed after they were sealed: the record no longer matches its seal.", bundle: b))
            } else {
                out.append(String(localized: "None of this case's sealed events was changed.", bundle: b))
            }
            if chain.erasedRecordedCount > 0 {
                out.append(String(localized: "\(chain.erasedRecordedCount) sealed events were removed by a recorded erasure in this library, each matched by its tombstone (not a fault).", bundle: b))
            }
            if let seq = chain.missingEventSeq {
                if breakIsThisCase == true {
                    out.append(String(localized: "A sealed event is missing from the record (position \(seq)), and it is one of this case's.", bundle: b))
                } else {
                    out.append(String(localized: "A sealed event is missing from the record (position \(seq)). It may belong to this case or another one; a removed event no longer says which.", bundle: b))
                }
            } else if let seq = chain.firstBrokenSeq {
                switch breakIsThisCase {
                case true: out.append(String(localized: "The chain fails at position \(seq), one of this case's events.", bundle: b))
                case false: out.append(String(localized: "The chain fails at position \(seq), which is not one of this case's events.", bundle: b))
                default: out.append(String(localized: "The chain fails at position \(seq).", bundle: b))
                }
            } else {
                out.append(String(localized: "Nothing was removed: the whole chain checks out from the first seal to the last.", bundle: b))
            }
            return out
        }
        public var isIntact: Bool { chain.isIntact && changed == 0 }
    }

    /// Check one case's part of the record: verify the whole chain (a case's events are links in it), then count this case's
    /// recorded events — sealed, waiting for the next seal, changed since sealed — by `belongs` (true for the case's events).
    public func checkCase(belongs: @Sendable (AuditChainEvent) -> Bool) async throws -> CaseRecordCheck {
        let chain = try await verify()
        let rows = try await allSeals()
        var byKey: [String: Row] = [:]
        for r in rows { byKey[r.source + ":" + r.eventID.uuidString] = r }
        let mine = try await eventProvider().filter(belongs)
        var sealed = 0, waiting = 0, changed = 0
        var mineKeys = Set<String>()
        for e in mine {
            let key = e.source.rawValue + ":" + e.eventID.uuidString
            mineKeys.insert(key)
            guard let row = byKey[key] else { waiting += 1; continue }
            sealed += 1
            if let k = keys[row.keyID ?? AuditChainSecret.deviceKeyID], Self.hmac(e.canonicalPayload, key: k) != row.payloadHash { changed += 1 }
        }
        // A removed event is no longer in the providers and its seal does not name the case: a missing event is "this case or
        // another one" (nil), never guessed.
        var breakIsThisCase: Bool?
        if let seq = chain.firstBrokenSeq ?? chain.missingEventSeq, let row = rows.first(where: { $0.seq == seq }) {
            let key = row.source + ":" + row.eventID.uuidString
            breakIsThisCase = mineKeys.contains(key) ? true : (chain.missingEventSeq == nil ? false : nil)
        }
        return CaseRecordCheck(chain: chain, sealed: sealed, waiting: waiting, changed: changed, breakIsThisCase: breakIsThisCase)
    }

    /// Whether an event belongs to `caseID`: its sealed fields name the case (every case source carries "caseID=").
    public nonisolated static func names(case caseID: UUID, _ e: AuditChainEvent) -> Bool {
        let p = e.canonicalPayload.lowercased()
        return p.contains("caseid=\(caseID.uuidString.lowercased())")
    }

    public func sealedCount() async throws -> Int {
        let rows = try await database.query("SELECT COUNT(*) FROM audit_chain;", [])
        return Int(rows.first?.int(0) ?? 0)
    }

    /// The chain's current head — the last sealed entry hash and its sequence.
    /// This is what a conformance seal binds to (roadmap 1.0.x-B): the signed
    /// certificate then attests over a specific, tamper-evident ledger state.
    /// Returns (0, genesis) before anything is sealed.
    public func head() async throws -> (sealedSeq: Int, hash: String) {
        let t = try await tail()
        return (t.seq, t.hash)
    }

    // MARK: - Reads

    private func tail() async throws -> (seq: Int, hash: String) {
        let rows = try await database.query(
            "SELECT seq, entry_hash FROM audit_chain ORDER BY seq DESC LIMIT 1;", [])
        guard let r = rows.first, let seq = r.int(0), let hash = r.string(1) else {
            return (0, Self.genesis)
        }
        return (Int(seq), hash)
    }

    private func sealedEventKeys() async throws -> Set<String> {
        let rows = try await database.query("SELECT source, event_id FROM audit_chain;", [])
        var out = Set<String>()
        for r in rows {
            if let s = r.string(0), let id = r.uuid(1) { out.insert(s + ":" + id.uuidString) }
        }
        return out
    }

    private func allSeals() async throws -> [Row] {
        let rows = try await database.query("""
        SELECT seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, public_prev, public_hash, key_id
        FROM audit_chain ORDER BY seq;
        """, [])
        return rows.compactMap { r in
            guard let seq = r.int(0), let source = r.string(1), let id = r.uuid(2),
                  let at = r.date(3),
                  let ph = r.string(4), let prev = r.string(5), let eh = r.string(6) else { return nil }
            return Row(seq: Int(seq), source: source, eventID: id, occurredAt: at,
                       payloadHash: ph, prevHash: prev, entryHash: eh,
                       publicPrev: r.string(7), publicHash: r.string(8), keyID: r.string(9))
        }
    }
}
