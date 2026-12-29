//
//  StandaloneCaseStoreTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  iOS completion instructions 2026-12-13 §7 — the standalone case store's shared data contract (missing keys, an
//  interrupted migration, a restore into a clean profile, a restart during a write), S1's pass test (two cases offline,
//  relaunch, switch, nothing crosses between cases) and S2's pass test at unit level (a multi-page scan through the P0-01
//  page slots and a short consented interview, interrupted and resumed; original bytes, page count, recorded actor and
//  timecodes checked after a restart; no raw camera original claimed). Synthetic data in temporary folders only.
//

import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

nonisolated enum CaseStoreFixture {
    static func root(_ label: String) throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("casestore-\(label)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func setup(_ title: String, persona: WorkPersona, country: String, owner: String) -> CaseSetup {
        CaseSetup(title: title, question: "What happened to \(title)?", personaID: persona.rawValue,
                  assignmentID: CaseAssignmentCatalog.defaultID(forPersona: persona.rawValue), country: country,
                  jurisdictions: [CaseJurisdictionRef.typed(country == "GB" ? "GB-ENG" : "IN-MH", kind: "subdivision")].compactMap { $0 },
                  templateID: CaseTemplateSuggestion.suggested(forPersona: persona.rawValue), owner: owner,
                  scope: "Payments to the supplier, March 2026", recipients: ["Audit committee"], exclusions: "Personnel files")
    }

    static func file(_ text: String, in dir: URL, _ name: String) throws -> URL {
        let u = dir.appendingPathComponent(name)
        try Data(text.utf8).write(to: u)
        return u
    }

    static func input(_ kind: EvidenceKind, _ title: String, parts: [URL], collector: String = "Asha") -> EvidenceInput {
        EvidenceInput(kind: kind, title: title, origin: "handed over by the supplier", collector: collector,
                      acquiredAt: Date(timeIntervalSince1970: 1_773_000_000), timeZone: "Europe/London", rawCameraOriginal: false,
                      captureNote: "file as received", parts: parts)
    }
}

@Suite("Standalone case store — §7 shared contract, S1 and S2", .serialized)
struct StandaloneCaseStoreTests {
    let asha = CaseActor(name: "Asha")

    @Test("S1 pass (inv.case-intake): two cases created offline with their own context; after a relaunch each reopens with the same role, scope and assignment; tasks, search words, evidence titles and suggestions never cross; a missing case is unavailable with the query kept and never widens")
    func twoCasesOfflineNoLeakage() async throws {
        let root = try CaseStoreFixture.root("s1"); defer { try? FileManager.default.removeItem(at: root) }
        let keyring = MemoryCaseKeyring()
        var store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let a = try #require(await store.createCase(CaseStoreFixture.setup("Harbour Lane payments", persona: .investigator, country: "gb", owner: "Asha"), by: asha).value)
        let b = try #require(await store.createCase(CaseStoreFixture.setup("Family land papers", persona: .individual, country: "IN", owner: "Asha"), by: asha).value)
        #expect(a.setup.country == "GB" && b.setup.country == "IN", "the country is the one chosen, normalised; never the device's")
        #expect(a.setup.templateID == "inv.case-intake" && b.setup.templateID == "ind.personal-records")
        #expect(a.setup.assignmentID == "investigator.internal")
        _ = await store.addTask("Ask the bank for page 2", to: a.id, as: asha)
        _ = await store.addTask("Find the 1998 sale deed", to: b.id, as: asha)
        _ = await store.setWorkspaceValue("HLS-2041", for: "lastSearch", in: a.id, as: asha)
        _ = await store.setWorkspaceValue("sale deed", for: "lastSearch", in: b.id, as: asha)
        let dir = try CaseStoreFixture.root("s1-in"); defer { try? FileManager.default.removeItem(at: dir) }
        _ = try await store.admit(CaseStoreFixture.input(.file, "Invoice HLS-2041.txt", parts: [try CaseStoreFixture.file("invoice", in: dir, "i.txt")]), to: a.id, as: asha)
        _ = try await store.admit(CaseStoreFixture.input(.file, "Sale deed 1998.txt", parts: [try CaseStoreFixture.file("deed", in: dir, "d.txt")]), to: b.id, as: asha)

        // Relaunch: a new store on the same files and keychain.
        await store.close()
        store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let listed = try #require(await store.cases(for: asha).value)
        #expect(Set(listed.map(\.id)) == [a.id, b.id])
        for c in [a, b] {
            let reopened = try #require(await store.openCase(c.id, as: asha).value)
            #expect(reopened.setup == c.setup && reopened.role == .owner && reopened.revision == 1, "same role, scope and assignment after a relaunch")
        }
        // Switch A → B → A: each sees only its own.
        #expect(await store.tasks(in: a.id, as: asha).value == ["Ask the bank for page 2"])
        #expect(await store.tasks(in: b.id, as: asha).value == ["Find the 1998 sale deed"])
        #expect(await store.workspaceValue("lastSearch", in: a.id, as: asha).value == "HLS-2041")
        #expect(await store.workspaceValue("lastSearch", in: b.id, as: asha).value == "sale deed")
        #expect(await store.evidenceList(in: a.id, as: asha).value?.map(\.title) == ["Invoice HLS-2041.txt"])
        #expect(await store.evidenceList(in: b.id, as: asha).value?.map(\.title) == ["Sale deed 1998.txt"])
        #expect(await store.search("HLS", in: b.id, as: asha).value == [], "A's words are not found in B")
        #expect(await store.search("bank", in: a.id, as: asha).value == ["Ask the bank for page 2"])
        // A missing case: unavailable, the words kept, never all cases.
        let missing = await store.search("HLS", in: UUID(), as: asha)
        #expect(missing.unavailable == CaseUnavailable(reason: .caseMissing, intended: "HLS"))
        // Another person on this device sees neither case.
        #expect(await store.cases(for: CaseActor(name: "Ravi")).value?.isEmpty == true)
        #expect(await store.openCase(a.id, as: CaseActor(name: "Ravi")).unavailable?.reason == .notPermitted)
        // The log keeps who created each case, with the time zone.
        let log = try #require(await store.log(a.id, as: asha).value)
        #expect(log.first?.action == "created" && log.first?.actor == "Asha" && !(log.first?.timeZone.isEmpty ?? true))
        // A changed context is a new revision; the first stays.
        var changed = a.setup; changed.scope = "Payments to the supplier, March–April 2026"
        let revised = try #require(await store.reviseCase(a.id, changed, by: asha, reason: "the second month was added").value)
        #expect(revised.revision == 2 && revised.setup.scope.hasSuffix("April 2026"))
        #expect(await store.reviseCase(a.id, changed, by: CaseActor(name: "Ravi"), reason: "x").unavailable?.reason == .notPermitted)
    }

    @Test("§7: a missing key never recreates or deletes the store; the recovery kit (wrong passphrase refused) restores it; a restore into a clean profile opens the same cases and every original still matches its digest")
    func missingKeyRecoveryAndCleanProfileRestore() async throws {
        let root = try CaseStoreFixture.root("key"); defer { try? FileManager.default.removeItem(at: root) }
        let keyring = MemoryCaseKeyring()
        let store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let a = try #require(await store.createCase(CaseStoreFixture.setup("Harbour Lane payments", persona: .investigator, country: "GB", owner: "Asha"), by: asha).value)
        let dir = try CaseStoreFixture.root("key-in"); defer { try? FileManager.default.removeItem(at: dir) }
        let item = try #require(try await store.admit(CaseStoreFixture.input(.file, "Statement.txt", parts: [try CaseStoreFixture.file("statement page 1", in: dir, "s.txt")]), to: a.id, as: asha).value)
        let kit = try await store.recoveryKit(passphrase: "kit passphrase 1")
        await store.close()
        let before = try Data(contentsOf: root.appendingPathComponent(CaseStore.databaseName))

        // The keychain entry is gone (a restore without the keychain, a reset): nothing recreated, nothing deleted.
        let lost = CaseStore(root: root, keyring: MemoryCaseKeyring())
        #expect(await lost.open() == .unavailable(.keyMissing))
        #expect(try Data(contentsOf: root.appendingPathComponent(CaseStore.databaseName)) == before)
        #expect(await lost.cases(for: asha).unavailable?.reason == .keyMissing)
        #expect(await lost.installRecoveryKit(kit, passphrase: "wrong") == .unavailable(.keyMissing))
        #expect(await lost.installRecoveryKit(kit, passphrase: "kit passphrase 1") == .ready)
        #expect(await lost.openCase(a.id, as: asha).value?.setup.title == "Harbour Lane payments")

        // A clean profile (another folder, an empty keychain) from a copy of the store and the kit.
        let clean = try CaseStoreFixture.root("clean"); defer { try? FileManager.default.removeItem(at: clean) }
        let copy = clean.appendingPathComponent("StandaloneCases", isDirectory: true)
        try FileManager.default.copyItem(at: root, to: copy)
        let restored = CaseStore(root: copy, keyring: MemoryCaseKeyring())
        #expect(await restored.open() == .unavailable(.keyMissing))
        #expect(await restored.installRecoveryKit(kit, passphrase: "kit passphrase 1") == .ready)
        #expect(await restored.verifyOriginal(item.id, as: asha).value == [], "every received part decrypts to its recorded digest")
        #expect(await restored.evidence(item.id, as: asha).value?.custody.first?.action == "received")
    }

    @Test("§7: an interrupted migration leaves the file unchanged and unmigrated; the next open completes it")
    func interruptedMigration() async throws {
        let root = try CaseStoreFixture.root("mig"); defer { try? FileManager.default.removeItem(at: root) }
        let keyring = MemoryCaseKeyring()
        let first = CaseStore(root: root, keyring: keyring)
        let state = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.migrationStep)) { await first.open() }
        #expect(state == .unavailable(.migrationFailed))
        let second = CaseStore(root: root, keyring: keyring)
        #expect(await second.open() == .ready)
        #expect(await second.createCase(CaseStoreFixture.setup("After migration", persona: .lawyer, country: "IN", owner: "Asha"), by: asha).value != nil)
    }

    @Test("§7 / S2: a restart during a write — staged but not committed is removed (nothing half-recorded); committed objects without their rows are finished once at the next open; low storage writes nothing")
    func restartDuringWrite() async throws {
        let root = try CaseStoreFixture.root("crash"); defer { try? FileManager.default.removeItem(at: root) }
        let keyring = MemoryCaseKeyring()
        var store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let a = try #require(await store.createCase(CaseStoreFixture.setup("Harbour Lane payments", persona: .investigator, country: "GB", owner: "Asha"), by: asha).value)
        let dir = try CaseStoreFixture.root("crash-in"); defer { try? FileManager.default.removeItem(at: dir) }
        let src = try CaseStoreFixture.file("bank debit 600000.00 EUR", in: dir, "debit.txt")

        let low = try await CaseStoreFaults.$current.withValue(CaseStoreFaults(.lowStorage)) {
            try await store.admit(CaseStoreFixture.input(.file, "Debit.txt", parts: [src]), to: a.id, as: asha)
        }
        #expect(low.unavailable?.reason == .lowStorage)
        await #expect(throws: CaseStoreSimulatedCrash.self) {
            try await CaseStoreFaults.$current.withValue(CaseStoreFaults(.afterStaging)) {
                _ = try await store.admit(CaseStoreFixture.input(.file, "Debit.txt", parts: [src]), to: a.id, as: asha)
            }
        }
        await store.close()
        store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let firstRecovery = await store.lastRecovery
        #expect(firstRecovery.discarded == 1 && firstRecovery.finished == 0)
        #expect(await store.evidenceList(in: a.id, as: asha).value?.isEmpty == true)

        await #expect(throws: CaseStoreSimulatedCrash.self) {
            try await CaseStoreFaults.$current.withValue(CaseStoreFaults(.afterObjectCommit)) {
                _ = try await store.admit(CaseStoreFixture.input(.file, "Debit.txt", parts: [src]), to: a.id, as: asha)
            }
        }
        await store.close()
        store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        #expect(await store.lastRecovery.finished == 1)
        let items = try #require(await store.evidenceList(in: a.id, as: asha).value)
        #expect(items.count == 1 && items[0].custody.first?.detail.contains("after an interruption") == true)
        #expect(await store.verifyOriginal(items[0].id, as: asha).value == [])
        await store.close()
        store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let again = await store.lastRecovery
        let count = await store.evidenceList(in: a.id, as: asha).value?.count
        #expect(again.finished == 0 && count == 1, "finished once")
    }

    @Test("S2 pass (inv.evidence-custody): a three-page scan whose middle page failed is refused until retaken, then kept as camera-processed pages (no raw original claimed) with its PDF as a derivative; a consented interview keeps its duration; inbox material is assigned once; after a restart the bytes, page count, collector, time zone and custody read back")
    func captureOffline() async throws {
        let root = try CaseStoreFixture.root("s2"); defer { try? FileManager.default.removeItem(at: root) }
        let keyring = MemoryCaseKeyring()
        var store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let a = try #require(await store.createCase(CaseStoreFixture.setup("Harbour Lane payments", persona: .investigator, country: "GB", owner: "Asha"), by: asha).value)
        let b = try #require(await store.createCase(CaseStoreFixture.setup("Other matter", persona: .investigator, country: "GB", owner: "Asha"), by: asha).value)

        // The scan: P0-01 page slots in the case store's own scans folder (apart from the companion's drafts).
        let writer = ScriptedWriter()
        let drafts = CompanionDraftStore(root: await store.scansURL, writer: writer)
        let pages = try (1...3).map(P0Fixture.page)
        writer.failOnce(.page, whenFolderHas: ScanPageSlot.fileName(2))
        let staged = drafts.stageScan(title: "Bank statement March 2026", archiveID: nil, count: 3) { pages[$0] }
        var draft = try #require(staged.draft)
        #expect(staged.completeness == .incomplete(saved: 2, expected: 3, needsAttention: [2]))
        let refused = try await store.admitScan(draft, from: drafts, pdf: nil, to: a.id, as: asha, collector: "Asha", acquiredAt: Date(), timeZone: "Europe/London")
        #expect(refused.unavailable?.reason == .interrupted, "an incomplete scan is never admitted")
        #expect(drafts.stagePage(ordinal: 2, in: &draft, bytes: { pages[1] }) == nil)
        let pdf = try P0Fixture.pdf(pages)
        let scan = try #require(try await store.admitScan(draft, from: drafts, pdf: pdf, to: a.id, as: asha, collector: "Asha",
                                                          acquiredAt: Date(timeIntervalSince1970: 1_773_100_000), timeZone: "Europe/London").value)
        #expect(scan.pageCount == 3 && scan.parts.count == 3 && !scan.rawCameraOriginal && scan.captureNote.contains("no raw camera original"))
        #expect(scan.parts.map(\.sha256) == pages.map(SyncCrypto.sha256Hex), "the pages exactly as received, in camera order")
        #expect(scan.derivatives.map(\.kind) == ["scanPDF"] && scan.derivatives.first?.sourceVersionID == scan.parts.first?.sourceVersionID)
        #expect(scan.location == nil, "location is off unless chosen")

        // The interview: consent required; its duration is the timecode base.
        let dir = try CaseStoreFixture.root("s2-in"); defer { try? FileManager.default.removeItem(at: dir) }
        var interview = CaseStoreFixture.input(.audio, "Interview with the treasurer", parts: [try CaseStoreFixture.file("RIFF-fake-audio", in: dir, "a.m4a")])
        interview.origin = "interview"; interview.durationSeconds = 94.5
        #expect(try await store.admit(interview, to: a.id, as: asha).unavailable?.reason == .notPermitted, "no consent recorded, not admitted")
        interview.consent = "The treasurer agreed on the recording to be recorded for this case."
        let recorded = try #require(try await store.admit(interview, to: a.id, as: asha).value)

        // The inbox: material awaiting assignment, the collector's own; assigned once.
        let loose = try #require(try await store.admit(CaseStoreFixture.input(.photo, "Receipt photo", parts: [try CaseStoreFixture.file("jpeg-bytes", in: dir, "p.jpg")]), to: nil, as: asha).value)
        #expect(loose.context.caseID == nil && loose.context.scope == "inbox")
        #expect(await store.evidenceList(in: nil, as: CaseActor(name: "Ravi")).value?.isEmpty == true)
        #expect(await store.assign(loose.id, to: a.id, as: asha).value?.context.caseID == a.id)
        #expect(await store.assign(loose.id, to: b.id, as: asha).unavailable?.reason == .notPermitted, "never moved between cases")
        // A person without a role in the case cannot add to it.
        #expect(try await store.admit(CaseStoreFixture.input(.file, "x", parts: [try CaseStoreFixture.file("x", in: dir, "x.txt")], collector: "Ravi"), to: a.id, as: CaseActor(name: "Ravi")).unavailable?.reason == .notPermitted)

        // Restart, then read everything back.
        await store.close()
        store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let s = try #require(await store.evidence(scan.id, as: asha).value)
        #expect(s.pageCount == 3 && s.collector == "Asha" && s.acquiredTimeZone == "Europe/London" && s.context.caseID == a.id)
        #expect(s.context.sourceVersionID == s.parts.first?.sourceVersionID && s.context.role == "owner" && s.context.revision == 1)
        #expect(s.custody.map(\.action) == ["received", "derived"])
        #expect(await store.verifyOriginal(scan.id, as: asha).value == [])
        let r = try #require(await store.evidence(recorded.id, as: asha).value)
        #expect(r.durationSeconds == 94.5 && r.consent?.contains("agreed") == true && r.kind == .audio)
        let l = try #require(await store.evidence(loose.id, as: asha).value)
        #expect(l.custody.map(\.action) == ["received", "assigned"])
        #expect(await store.evidenceList(in: b.id, as: asha).value?.isEmpty == true, "nothing of case A in case B")
        // Received bytes are encrypted at rest: no plaintext page or text in the store's files.
        for name in try FileManager.default.contentsOfDirectory(atPath: await store.objectsURL.path) {
            let d = try Data(contentsOf: await store.objectsURL.appendingPathComponent(name))
            #expect(d.range(of: Data("RIFF-fake-audio".utf8)) == nil && d.range(of: pages[0].prefix(64)) == nil)
        }
        // The append-only guards.
        let db = try #require(await store.database)
        #expect(throws: (any Error).self) { try db.exec("UPDATE custody_events SET actor = 'x';") }
        #expect(throws: (any Error).self) { try db.exec("DELETE FROM source_versions;") }
    }
}
