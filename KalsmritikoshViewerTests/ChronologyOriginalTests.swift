//
//  ChronologyOriginalTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §6.2 item 2 — gap 1, approved by the owner on 2026-12-16: the phone's
//  chronology records a money line's account, its own transaction ID and the original transaction a credit names
//  (case store schema v5). Proven here:
//    • the v4 → v5 migration keeps every line, makes a rollback copy, and an older reader's column list still reads the
//      table; an interrupted migration leaves the file at v4 and unchanged, and the next open completes it;
//    • the recorded original links nothing by itself: only an authorised, versioned, current citation of the line that
//      names it (not one that names another ID, not a restricted one, not none);
//    • a debit or an unclassified line cannot carry an original; a line cannot name itself;
//    • the fields travel in a package and a backup, survive a restore, and a package from an older device (rows without
//      the new columns) still applies; a newer device's package is refused by an older one, never half-applied.
//  Synthetic text only.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Field app's case store: run by the Field app's own tests, not in the app's iOS test bundle
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("Chronology original-transaction reference (case store v5)", .serialized)
struct ChronologyOriginalTests {

    static let v4Columns = "id, day, what, kind, amount, currency, reference"

    @Test("v4 → v5: every line kept, rollback copy made, an older reader's query still reads; interrupted migration leaves v4 unchanged and the next open completes")
    func migration() async throws {
        let root = try CaseStoreFixture.root("v5"); defer { try? FileManager.default.removeItem(at: root) }
        let key = Data((0..<32).map { UInt8(255 - $0) })
        let path = root.appendingPathComponent(CaseStore.databaseName).path
        let caseID = UUID().uuidString, line = UUID().uuidString
        do {
            let db = try CaseSQL(path: path, key: key)
            for (v, script) in CaseStoreSchema.migrations where v <= 4 { try db.exec(script) }
            try db.exec("PRAGMA user_version = 4;")
            try db.exec("INSERT INTO cases (id, created_at, created_by, created_tz) VALUES (?, 1, 'Asha', 'UTC');", [.text(caseID)])
            try db.exec("""
                INSERT INTO chronology (id, case_id, day, what, kind, amount, currency, reference, actor, at)
                VALUES (?, ?, '2026-03-13', 'R-19 credit', 'reversal', '10000', 'INR', 'INV-2041', 'Asha', 1);
                """, [.text(line), .text(caseID)])
        }
        let before = try Data(contentsOf: URL(fileURLWithPath: path))
        // Interrupted: nothing changes, the file stays at v4.
        let first = CaseStore(root: root, keyring: MemoryCaseKeyring(key))
        let failed = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.migrationStep)) { await first.open() }
        #expect(failed == .unavailable(.migrationFailed))
        await first.close()
        do {
            let db = try CaseSQL(path: path, key: key)
            #expect(try db.query("PRAGMA user_version;").first?.i(0) == 4)
            #expect(try db.query("PRAGMA table_info(chronology);").compactMap { $0.s(1) }.contains("original_transaction_id") == false)
            #expect(try db.query("SELECT what FROM chronology;").first?.s(0) == "R-19 credit")
        }
        // The next open completes it.
        let store = CaseStore(root: root, keyring: MemoryCaseKeyring(key))
        #expect(await store.open() == .ready)
        let copy = try #require(await store.lastRollbackCopy)
        #expect(copy.lastPathComponent == CaseStore.databaseName + ".before-v\(CaseStoreSchema.latest)")
        let db = try #require(await store.database)
        #expect(try db.query("PRAGMA user_version;").first?.i(0) == CaseStoreSchema.latest)
        let cols = try db.query("PRAGMA table_info(chronology);").compactMap { $0.s(1) }
        #expect(["account", "transaction_id", "original_transaction_id"].allSatisfy(cols.contains))
        // An older reader's column list (the v4 query) still reads the line, unchanged.
        let old = try db.query("SELECT \(Self.v4Columns) FROM chronology WHERE case_id = ?;", [.text(caseID)])
        #expect(old.count == 1 && old.first?.s(2) == "R-19 credit" && old.first?.s(4) == "10000")
        // Lines written before v5 read as "not recorded".
        let r = try db.query("SELECT account, transaction_id, original_transaction_id FROM chronology;").first
        #expect(r?.s(0) == nil && r?.s(1) == nil && r?.s(2) == nil)
        // The rollback copy is the v4 file as it was.
        let rollback = try CaseSQL(path: copy.path, key: key)
        #expect(try rollback.query("PRAGMA user_version;").first?.i(0) == 4)
        #expect(!before.isEmpty)
        await store.close()
    }

    /// A statement page, a debit P-42 and a credit R-19 recorded from it.
    struct Lines { let f: PilotFixture; let c: StandaloneCase; let debit: UUID; let credit: UUID }

    static func lines(_ label: String, creditPage: String = "2026-03-13 Account 7718 Credit INR 10,000 R-19 Reverses P-42",
                      original: String = "P-42", citeCredit: Bool = true) async throws -> Lines {
        let f = try await PilotFixture.make(label)
        let c = try await ViewerSpatialAdapterTests.hr(f)
        _ = try await f.source("Statement 7718", ["2026-03-12 Account 7718 Debit INR 10,000 P-42", creditPage], in: c.id)
        let d = try #require(await f.store.addChronology("2026-03-12", "P-42 debit", kind: .payment, amount: "INR 10,000",
                                                         money: .init(account: "7718", transactionID: "P-42"),
                                                         citing: [try await f.cite("Debit INR", in: c.id)], to: c.id, as: f.owner).value)
        let cite = citeCredit ? [try await f.cite("Credit INR", in: c.id)] : []
        let r = try #require(await f.store.addChronology("2026-03-13", "R-19 credit", kind: .reversal, amount: "INR 10,000",
                                                         money: .init(account: "7718", transactionID: "R-19", originalTransactionID: original),
                                                         citing: cite, to: c.id, as: f.owner).value)
        return Lines(f: f, c: c, debit: d, credit: r)
    }

    static func resolution(_ s: CaseStore, _ l: Lines, as actor: CaseActor) async throws -> CaseCreditResolution? {
        let b = try #require(await s.board(l.c.id, as: actor).value)
        let flagged = Set(b.flags.filter { !$0.closed }.map(\.citationID))
        let obs = CaseSettlementCheck.observations(b.chronology, flagged: flagged)
        return CaseSettlementRule.resolve(obs, statementComplete: true).credit(l.credit.uuidString)
    }

    @Test("The recorded original links only through a citation of the line that names it; a debit or unclassified line cannot carry one; a line cannot name itself")
    func onlyThroughTheCitation() async throws {
        let ok = try await Self.lines("orig-ok"); defer { ok.f.cleanUp() }
        let entry = try #require(await ok.f.store.chronology(in: ok.c.id, as: ok.f.owner).value?.first { $0.id == ok.credit })
        #expect(entry.account == "7718" && entry.transactionID == "R-19" && entry.originalTransactionID == "P-42")
        let r = try await Self.resolution(ok.f.store, ok, as: ok.f.owner)
        #expect(r?.state == .fullReversal && r?.originalObservationID == ok.debit.uuidString && r?.originalTransactionID == "P-42")

        // The cited passage names another transaction: not linked.
        let other = try await Self.lines("orig-other", creditPage: "2026-03-13 Account 7718 Credit INR 10,000 R-19 Reverses P-41")
        defer { other.f.cleanUp() }
        #expect(try await Self.resolution(other.f.store, other, as: other.f.owner)?.reason == .citationDoesNotNameOriginal)
        // No citation at all: not versioned, not linked.
        let none = try await Self.lines("orig-none", citeCredit: false); defer { none.f.cleanUp() }
        #expect(try await Self.resolution(none.f.store, none, as: none.f.owner)?.reason == .citationNotVersioned)
        // Named, but no such debit in the account: unresolved, said in words.
        let missing = try await Self.lines("orig-missing", creditPage: "2026-03-13 Account 7718 Credit INR 10,000 R-19 Reverses P-99", original: "P-99")
        defer { missing.f.cleanUp() }
        let m = try await Self.resolution(missing.f.store, missing, as: missing.f.owner)
        #expect(m?.reason == .originalNotFound && m?.originalObservationID == nil)
        #expect(ViewerSpatialWords.credit(try #require(m)).contains("same account and currency"))

        // A debit or an unclassified line cannot carry an original; a credit cannot name itself.
        let s = ok.f.store
        #expect(await s.addChronology("2026-03-14", "Debit", kind: .payment, amount: "INR 5",
                                      money: .init(account: "7718", transactionID: "P-50", originalTransactionID: "P-42"),
                                      to: ok.c.id, as: ok.f.owner).unavailable?.intended == "original")
        #expect(await s.addChronology("2026-03-14", "Credit", kind: .unclassified, amount: "INR 5",
                                      money: .init(originalTransactionID: "P-42"), to: ok.c.id, as: ok.f.owner).unavailable?.intended == "original")
        #expect(await s.addChronology("2026-03-14", "Credit", kind: .refund, amount: "INR 5",
                                      money: .init(account: "7718", transactionID: "R-20", originalTransactionID: "R-20"),
                                      to: ok.c.id, as: ok.f.owner).unavailable?.intended == "original")
    }

    @Test("A restricted statement: for a viewer the citation is withheld, so the original is not authorised and nothing links; the investigator sees the link")
    func restrictedCitation() async throws {
        let l = try await Self.lines("orig-restricted"); defer { l.f.cleanUp() }
        let s = l.f.store
        let ev = try #require(await s.evidenceList(in: l.c.id, as: l.f.owner).value?.first)
        _ = try #require(await s.saveJobRecord("hr.evidence-custody", fields: ["item": ev.id.uuidString, "source": "Bank (restricted)",
            "receivedDay": "2026-03-14", "access": "Investigator and reviewer only"], restricted: true, in: l.c.id, as: l.f.owner).value)
        let v = try await Self.resolution(s, l, as: l.f.viewer)
        #expect(v?.reason == .citationNotAuthorised && v?.originalObservationID == nil)
        let w = try await Self.resolution(s, l, as: l.f.worker)
        #expect(w?.state == .fullReversal)
    }

    @Test("S7: the fields travel in a package and a backup and survive a restore; an older device's package (no such columns) still applies; a newer package is refused by an older store, nothing applied")
    func travels() async throws {
        let l = try await Self.lines("orig-travel"); defer { l.f.cleanUp() }
        let (pad, padRoot, _) = try await SliceFixture.store("orig-pad"); defer { try? FileManager.default.removeItem(at: padRoot) }
        let got = try await ContinuityFixture.deliver(l.f.store, l.c.id, to: pad, l.f.dir)
        #expect(got.refusal == nil)
        let there = try #require(await pad.chronology(in: l.c.id, as: l.f.owner).value?.first { $0.id == l.credit })
        #expect(there.account == "7718" && there.transactionID == "R-19" && there.originalTransactionID == "P-42")
        let pr = try await Self.resolution(pad, l, as: l.f.owner)
        #expect(pr?.state == .fullReversal && pr?.originalObservationID == l.debit.uuidString, "the same answer on the other device")

        // Backup → restore on a replacement device.
        let backup = l.f.dir.appendingPathComponent(UUID().uuidString + ".kcase")
        _ = try #require(await l.f.store.backup(passphrase: ContinuityFixture.pass, to: backup, as: l.f.owner, rounds: ContinuityFixture.rounds).value)
        let (fresh, freshRoot, _) = try await SliceFixture.store("orig-restore"); defer { try? FileManager.default.removeItem(at: freshRoot) }
        #expect(try #require(await fresh.receive(backup, passphrase: ContinuityFixture.pass, as: l.f.owner).value).refusal == nil)
        let restored = try #require(await fresh.chronology(in: l.c.id, as: l.f.owner).value?.first { $0.id == l.credit })
        #expect(restored.originalTransactionID == "P-42" && restored.account == "7718")

        // An older device: its chronology has no such columns (simulated by removing them from a store's table).
        let older = try await Self.lines("orig-older"); defer { older.f.cleanUp() }
        let odb = try #require(await older.f.store.database)
        for col in ["original_transaction_id", "transaction_id", "account"] { try odb.exec("ALTER TABLE chronology DROP COLUMN \(col);") }
        let (newer, newerRoot, _) = try await SliceFixture.store("orig-newer"); defer { try? FileManager.default.removeItem(at: newerRoot) }
        let applied = try await ContinuityFixture.deliver(older.f.store, older.c.id, to: newer, older.f.dir)
        #expect(applied.refusal == nil && applied.applied > 0, "an older package without the field still applies")
        let line = try #require(await newer.chronology(in: older.c.id, as: older.f.owner).value?.first { $0.id == older.credit })
        #expect(line.originalTransactionID.isEmpty && line.account.isEmpty && line.amount == 10_000)
        #expect(try await Self.resolution(newer, older, as: older.f.owner)?.originalObservationID == nil, "nothing recorded, nothing linked")
        // A newer package to the older store: refused, nothing applied.
        let folder = l.f.dir.appendingPathComponent(UUID().uuidString + ".kcase")
        _ = try #require(await l.f.store.sendCase(l.c.id, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: folder, as: l.f.owner,
                                                   rounds: ContinuityFixture.rounds).value)
        let refused = try #require(await older.f.store.receive(folder, passphrase: ContinuityFixture.pass, as: l.f.owner).value)
        #expect(refused.refusal == .unknownColumns && refused.applied == 0)
    }
}
#endif
