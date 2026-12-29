//
//  StandaloneContinuityTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  iOS completion instructions 2026-12-13 §7 S7 pass test, at shared-logic level: a case completed on the phone with no
//  sync service; transferred to a Mac and an iPad (each a separate encrypted case store, as on those devices); competing
//  decisions made offline on two devices; restored on a replacement device from a backup — and no duplicate evidence, no
//  silently lost decision, no invisible partial transfer. Also: role checks on arrival (time-aware), colleague copies
//  apart from the person's own devices, a lost device taken off the list, interrupted transfers, and key rotation with a
//  crash at every step. Synthetic fixtures only; no network; no AI.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Field app's case store: run by the Field app's own tests, not in the app's iOS test bundle
import CryptoKit
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

nonisolated enum ContinuityFixture {
    static let rounds = 1_000
    static let pass = "harbour lane copper kettle"

    /// A case completed on the phone, offline: two items read on the device, a finding citing a passage, approved by the
    /// reviewer, a report issued (its PDF is an object too).
    static func completedCase(_ store: CaseStore, _ dir: URL) async throws -> (caseID: UUID, finding: UUID, items: [UUID]) {
        let asha = CaseActor(name: "Asha"), ravi = CaseActor(name: "Ravi")
        let c = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        #expect(await store.grantRole(.reviewer, to: "Ravi", in: c.id, as: asha).value != nil)
        let reader = CaseLocalReader()
        let invoice = try #require(try await store.admit(CaseStoreFixture.input(.file, "Invoice INV-77 (copy 1)",
                                                                              parts: [try SliceFixture.text("Invoice INV-77 EUR 600,000.00 due 1 March 2026.", dir)]), to: c.id, as: asha).value)
        let bank = try #require(try await store.admit(CaseStoreFixture.input(.file, "Bank statement March 2026",
                                                                           parts: [try SliceFixture.text("02.03.2026 debit to supplier INV-77 EUR 600,000.00", dir)]), to: c.id, as: asha).value)
        for id in [invoice.id, bank.id] { _ = await store.readEvidence(id, with: reader, as: asha) }
        let p = try #require(await store.findPassages("debit", in: c.id, as: asha).value?.hits.first)
        let f = try #require(await store.draftFinding(question: "Was INV-77 paid twice?", text: "One debit is recorded.", limits: "Statement page 2 only.",
                                                      citing: [.init(passageID: p.id, stance: .supports)], in: c.id, as: asha).value)
        #expect(await store.decideFinding(f, approve: true, note: "Checked against the statement", as: ravi).value != nil)
        let draft = CaseReportDraft(recipient: "Audit committee", language: "en", findingIDs: [f], exhibitIDs: [bank.id])
        #expect(await store.issueReport(draft, in: c.id, as: asha).value != nil)
        return (c.id, f, [invoice.id, bank.id])
    }

    static func evidenceIDs(_ store: CaseStore, _ caseID: UUID, as actor: CaseActor = CaseActor(name: "Asha")) async -> [UUID] {
        (await store.evidenceList(in: caseID, as: actor).value ?? []).map(\.id)
    }

    /// Send, receive, and bring the receipt back: one confirmed delivery.
    @discardableResult
    static func deliver(_ from: CaseStore, _ caseID: UUID, to: CaseStore, _ dir: URL, purpose: CaseTransferPurpose = .ownDevice, colleague: String? = nil,
                        sender: CaseActor = CaseActor(name: "Asha"), receiver: CaseActor = CaseActor(name: "Asha"), at date: Date = Date()) async throws -> CaseTransferReceived {
        let folder = dir.appendingPathComponent(UUID().uuidString + ".kcase")
        _ = try #require(await from.sendCase(caseID, purpose: purpose, colleague: colleague, passphrase: pass, to: folder, as: sender, rounds: rounds, at: date).value)
        let got = try #require(await to.receive(folder, passphrase: pass, as: receiver, at: date).value)
        if let receipt = got.receipt {
            let url = dir.appendingPathComponent(UUID().uuidString + ".kreceipt")
            try CaseTransferPackage.writeReceipt(receipt, to: url)
            #expect(await from.acceptReceipt(url).value != nil)
        }
        return got
    }
}

@Suite("Standalone continuity — §7 S7 between devices", .serialized)
struct StandaloneContinuityTests {
    let asha = CaseActor(name: "Asha")
    let ravi = CaseActor(name: "Ravi")
    let mina = CaseActor(name: "Mina")

    @Test("S7 pass: a case completed with no sync service moves to a Mac and an iPad; competing decisions made offline are both kept, shown and chosen between, and the choice reaches every copy; restore on a replacement device; no duplicate evidence, no silently lost decision, no invisible partial transfer")
    func continueBetweenDevices() async throws {
        let (phone, pr, _) = try await SliceFixture.store("s7-phone"); defer { try? FileManager.default.removeItem(at: pr) }
        let (mac, mr, _) = try await SliceFixture.store("s7-mac"); defer { try? FileManager.default.removeItem(at: mr) }
        let (pad, ar, _) = try await SliceFixture.store("s7-ipad"); defer { try? FileManager.default.removeItem(at: ar) }
        let dir = try CaseStoreFixture.root("s7-files"); defer { try? FileManager.default.removeItem(at: dir) }
        _ = await phone.setDeviceName("Asha's iPhone"); _ = await mac.setDeviceName("Asha's Mac"); _ = await pad.setDeviceName("Asha's iPad")

        // 1. Completed on the phone alone: nothing anywhere else.
        let (caseID, finding, items) = try await ContinuityFixture.completedCase(phone, dir)
        let alone = try #require(await phone.continuity(of: caseID, as: asha).value)
        #expect(alone.onlyOnThisDevice && alone.peers.isEmpty && alone.events > 20)

        // 2. To the Mac and the iPad: everything arrives, originals verified, receipts confirm delivery.
        let toMac = try await ContinuityFixture.deliver(phone, caseID, to: mac, dir)
        #expect(toMac.refusal == nil && toMac.applied == alone.events + 1 && toMac.duplicates == 0 && toMac.conflicts == 0, "every event, with the line recording the sending")
        #expect(Set(await ContinuityFixture.evidenceIDs(mac, caseID)) == Set(items))
        for id in items { #expect(await mac.verifyOriginal(id, as: asha).value == [], "the original's bytes match the SHA-256 recorded at receipt") }
        #expect(await mac.reportIssues(in: caseID, as: asha).value?.count == 1)
        #expect(await mac.finding(finding, as: asha).value?.status == .approved)
        try await ContinuityFixture.deliver(phone, caseID, to: pad, dir)
        let both = try #require(await phone.continuity(of: caseID, as: asha).value)
        #expect(!both.onlyOnThisDevice && both.peers.count == 2 && both.peers.allSatisfy { $0.kind == .own && $0.lastConfirmed != nil })
        #expect(both.peers.first { $0.name == "Asha's Mac" }?.pending == 1, "only the line recording the second sending is not on the Mac")
        #expect(both.peers.first { $0.name == "Asha's iPad" }?.pending == 0)
        #expect(both.awaitingReceipt.isEmpty)

        // The same package delivered twice: nothing new, no duplicate evidence.
        let again = dir.appendingPathComponent("again.kcase")
        _ = await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: again, as: asha, rounds: ContinuityFixture.rounds)
        let first = try #require(await pad.receive(again, passphrase: ContinuityFixture.pass, as: asha).value)
        let second = try #require(await pad.receive(again, passphrase: ContinuityFixture.pass, as: asha).value)
        #expect(first.applied >= 1 && second.applied == 0 && second.duplicates == first.applied + first.duplicates)
        #expect(await ContinuityFixture.evidenceIDs(pad, caseID).count == 2)

        // 3. Offline on both: the finding revised differently, the work product set differently, one new item each.
        let reader = CaseLocalReader()
        let p = try #require(await phone.findPassages("debit", in: caseID, as: asha).value?.hits.first)
        let q = try #require(await pad.findPassages("debit", in: caseID, as: asha).value?.hits.first)
        #expect(await phone.reviseFinding(finding, question: "Was INV-77 paid twice?", text: "One debit; the duplicate invoice was not paid.", limits: "Statement page 2 only.",
                                          citing: [.init(passageID: p.id, stance: .supports)], as: asha).value != nil)
        #expect(await pad.reviseFinding(finding, question: "Was INV-77 paid twice?", text: "One debit so far; page 3 is missing.", limits: "Page 3 not received.",
                                        citing: [.init(passageID: q.id, stance: .supports)], as: asha).value != nil)
        #expect(await phone.decideFinding(finding, approve: true, note: "Agreed on the phone", as: ravi).value != nil)
        #expect(await phone.setWorkProduct("inv.findings.RPT", .draft, note: "phone", in: caseID, as: asha).value != nil)
        #expect(await pad.setWorkProduct("inv.findings.RPT", .needsReconciliation, note: "iPad", in: caseID, as: asha).value != nil)
        let phoneItem = try #require(try await phone.admit(CaseStoreFixture.input(.file, "Invoice INV-77 (copy 2)", parts: [try SliceFixture.text("Invoice INV-77 duplicate copy", dir)]), to: caseID, as: asha).value)
        let padItem = try #require(try await pad.admit(CaseStoreFixture.input(.file, "Remittance advice", parts: [try SliceFixture.text("Remittance INV-77 one payment", dir)]), to: caseID, as: asha).value)
        _ = await pad.readEvidence(padItem.id, with: reader, as: asha)

        // 4. iPad → phone: both decisions kept; two conflicts shown; a report waits.
        let back = try await ContinuityFixture.deliver(pad, caseID, to: phone, dir)
        #expect(back.refusal == nil && back.conflicts == 2 && back.held >= 1, "the iPad's revision 2 is kept aside with the passages it cites")
        let open = try #require(await phone.continuity(of: caseID, as: asha).value?.openConflicts)
        #expect(Set(open.map(\.table)) == ["finding_revisions", "work_products"])
        #expect(open.allSatisfy { $0.sides.count == 2 && $0.sides.contains { $0.origin == .local } && $0.sides.contains { $0.origin == .incoming } })
        #expect(Set(await ContinuityFixture.evidenceIDs(phone, caseID)) == Set(items + [phoneItem.id, padItem.id]), "each item once")
        let blocked = try #require(await phone.previewReport(CaseReportDraft(recipient: "Audit committee", language: "en", findingIDs: [finding]), in: caseID, as: asha).value)
        #expect(blocked.problems.contains(.competingDecisions(2)))

        // 5. A person chooses: the iPad's wording of the finding, the phone's work-product state. Both versions stay.
        let revConflict = try #require(open.first { $0.table == "finding_revisions" })
        let padSide = try #require(revConflict.sides.first { $0.origin == .incoming })
        #expect(padSide.held && padSide.value.contains("page 3"))
        #expect(await phone.resolveSyncConflict(revConflict.key, in: caseID, keep: padSide.op, note: "", as: asha).unavailable?.reason == .incomplete, "a note is required")
        #expect(await phone.resolveSyncConflict(revConflict.key, in: caseID, keep: padSide.op, note: "Page 3 is indeed missing", as: CaseActor(name: "Stranger")).unavailable?.reason == .notPermitted)
        #expect(await phone.resolveSyncConflict(revConflict.key, in: caseID, keep: padSide.op, note: "Page 3 is indeed missing", as: asha).value != nil)
        let wpConflict = try #require(open.first { $0.table == "work_products" })
        let phoneSide = try #require(wpConflict.sides.first { $0.origin == .local })
        #expect(await phone.resolveSyncConflict(wpConflict.key, in: caseID, keep: phoneSide.op, note: "Draft until page 3 arrives", as: asha).value != nil)
        let resolved = try #require(await phone.finding(finding, as: asha).value)
        #expect(resolved.revision == 3 && resolved.text.contains("page 3") && resolved.citations.count == 1 && resolved.status == .draft)
        #expect(await phone.finding(finding, revision: 2, as: asha).value?.text.contains("duplicate invoice") == true, "the phone's own revision 2 stays as it was")
        #expect(await phone.workProducts(in: caseID, as: asha).value?.first { $0.jobID == "inv.findings.RPT" }?.state == .draft)
        #expect(await phone.continuity(of: caseID, as: asha).value?.openConflicts.isEmpty == true)
        let clear = try #require(await phone.previewReport(CaseReportDraft(recipient: "Audit committee", language: "en", findingIDs: [finding]), in: caseID, as: asha).value)
        #expect(!clear.problems.contains { if case .competingDecisions = $0 { return true }; return false })

        // 6. Phone → iPad: the choice arrives with the rows; the iPad shows the same conflict already resolved.
        try await ContinuityFixture.deliver(phone, caseID, to: pad, dir)
        let padView = try #require(await pad.continuity(of: caseID, as: asha).value)
        #expect(padView.openConflicts.isEmpty && padView.conflicts.count == 1, "the iPad saw the phone's revision 2 against its own and the resolution that settled it")
        let padFinding = try #require(await pad.finding(finding, as: asha).value)
        #expect(padFinding.revision == 3 && padFinding.text.contains("page 3"))
        #expect(await pad.finding(finding, revision: 2, as: asha).value?.text.contains("so far") == true, "the iPad's own revision 2 is kept")
        #expect(await pad.workProducts(in: caseID, as: asha).value?.first { $0.jobID == "inv.findings.RPT" }?.state == .draft)
        #expect(Set(await ContinuityFixture.evidenceIDs(pad, caseID)) == Set(items + [phoneItem.id, padItem.id]))

        // 7. Partial transfers are never invisible: a missing original, a changed original, a wrong passphrase.
        let (fresh, fr, _) = try await SliceFixture.store("s7-fresh"); defer { try? FileManager.default.removeItem(at: fr) }
        let cut = dir.appendingPathComponent("cut.kcase")
        _ = await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: cut, as: asha, rounds: ContinuityFixture.rounds)
        let objects = cut.appendingPathComponent(CaseTransferFormat.objectsFolder)
        let names = try FileManager.default.contentsOfDirectory(atPath: objects.path).sorted()
        try FileManager.default.removeItem(at: objects.appendingPathComponent(names[0]))
        let refused = try #require(await fresh.receive(cut, passphrase: ContinuityFixture.pass, as: asha).value)
        #expect(refused.refusal == .objectMissing && refused.applied == 0 && refused.receipt?.outcome == .refused)
        #expect(await fresh.openCase(caseID, as: asha).unavailable?.reason == .caseMissing, "nothing of the case was applied")
        let rURL = dir.appendingPathComponent("refused.kreceipt")
        try CaseTransferPackage.writeReceipt(try #require(refused.receipt), to: rURL)
        #expect(await phone.acceptReceipt(rURL).value?.outcome == .refused)
        let shown = try #require(await phone.continuity(of: caseID, as: asha).value)
        #expect(shown.transfers.contains { $0.receiptOutcome == "refused" && $0.receiptReason == "objectMissing" }, "the sender sees the refusal and why")
        let bent = dir.appendingPathComponent("bent.kcase")
        _ = await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: bent, as: asha, rounds: ContinuityFixture.rounds)
        let bentObject = bent.appendingPathComponent(CaseTransferFormat.objectsFolder).appendingPathComponent(names[0])
        var bytes = try Data(contentsOf: bentObject); bytes[bytes.count - 1] ^= 0xFF; try bytes.write(to: bentObject)
        #expect(await fresh.receive(bent, passphrase: ContinuityFixture.pass, as: asha).value?.refusal == .objectChanged)
        #expect(await fresh.receive(cut, passphrase: "not it", as: asha).value?.refusal == .wrongPassphrase)
        #expect(await fresh.openCase(caseID, as: asha).unavailable?.reason == .caseMissing)

        // 8. The phone is lost. A backup made earlier restores on a replacement; the lost phone is taken off the list.
        let backup = dir.appendingPathComponent("backup.kcase")
        let made = try #require(await phone.backup(passphrase: ContinuityFixture.pass, to: backup, as: asha, rounds: ContinuityFixture.rounds).value)
        #expect(made.cases == [caseID])
        let late = dir.appendingPathComponent("late.kcase")   // made on the phone after it was lost (by whoever has it)
        _ = await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: late, as: asha, rounds: ContinuityFixture.rounds)
        let (replacement, rr, _) = try await SliceFixture.store("s7-replacement"); defer { try? FileManager.default.removeItem(at: rr) }
        let restored = try #require(await replacement.receive(backup, passphrase: ContinuityFixture.pass, as: asha).value)
        #expect(restored.refusal == nil && restored.duplicates == 0)
        #expect(Set(await ContinuityFixture.evidenceIDs(replacement, caseID)) == Set(items + [phoneItem.id, padItem.id]))
        for id in items + [phoneItem.id, padItem.id] { #expect(await replacement.verifyOriginal(id, as: asha).value == []) }
        #expect(await replacement.finding(finding, as: asha).value?.revision == 3)
        #expect(await replacement.reportIssues(in: caseID, as: asha).value?.count == 1, "the issued report and its bytes come back")
        let phoneID = try #require(await replacement.continuity(of: caseID, as: asha).value?.peers.first { $0.name == "Asha's iPhone" }?.deviceID)
        #expect(await replacement.revokeDevice(phoneID, reason: "Phone lost on 10 December", as: asha).value != nil)
        #expect(await replacement.receive(late, passphrase: ContinuityFixture.pass, as: asha).value?.refusal == .revokedDevice)
        // The iPad's copy arrives: nothing doubled.
        let fromPad = try await ContinuityFixture.deliver(pad, caseID, to: replacement, dir)
        #expect(fromPad.refusal == nil && fromPad.conflicts == 0)
        #expect(await ContinuityFixture.evidenceIDs(replacement, caseID).count == 4)
        // The replacement tells the iPad; the iPad refuses the lost phone's later package too.
        try await ContinuityFixture.deliver(replacement, caseID, to: pad, dir)
        #expect(await pad.receive(late, passphrase: ContinuityFixture.pass, as: asha).value?.refusal == .revokedDevice)
        let padPeers = try #require(await pad.continuity(of: caseID, as: asha).value?.peers)
        #expect(padPeers.contains { $0.deviceID == phoneID && $0.revokedAt != nil })
    }

    @Test("S7 roles: a colleague's copy is apart from the person's own devices; a contributor gets no copy; on arrival each new row's author must have held a role allowing it at that time — a decision made after the role was taken away is kept aside and shown, never applied")
    func colleagueCopiesAndRoleChecks() async throws {
        let (phone, pr, _) = try await SliceFixture.store("s7r-phone"); defer { try? FileManager.default.removeItem(at: pr) }
        let (raviDevice, rr, _) = try await SliceFixture.store("s7r-ravi"); defer { try? FileManager.default.removeItem(at: rr) }
        let dir = try CaseStoreFixture.root("s7r-files"); defer { try? FileManager.default.removeItem(at: dir) }
        let (caseID, finding, _) = try await ContinuityFixture.completedCase(phone, dir)
        #expect(await phone.grantRole(.contributor, to: "Mina", in: caseID, as: asha).value != nil)
        let refusedCopy = await phone.sendCase(caseID, purpose: .colleague, colleague: "Mina", passphrase: ContinuityFixture.pass,
                                               to: dir.appendingPathComponent("mina.kcase"), as: asha, rounds: ContinuityFixture.rounds)
        #expect(refusedCopy.unavailable?.reason == .notPermitted, "a contributor receives the request, never the case")
        let t0 = Date()
        let toRavi = try await ContinuityFixture.deliver(phone, caseID, to: raviDevice, dir, purpose: .colleague, colleague: "Ravi", receiver: ravi, at: t0)
        #expect(toRavi.refusal == nil)
        let peer = try #require(await phone.continuity(of: caseID, as: asha).value?.peers.first)
        #expect(peer.kind == .colleague && peer.person == "Ravi", "a colleague's device, apart from Asha's own")
        // Someone else on that device cannot open Ravi's package.
        let other = dir.appendingPathComponent("other.kcase")
        _ = await phone.sendCase(caseID, purpose: .colleague, colleague: "Ravi", passphrase: ContinuityFixture.pass, to: other, as: asha, rounds: ContinuityFixture.rounds)
        let (minaDevice, mr, _) = try await SliceFixture.store("s7r-mina"); defer { try? FileManager.default.removeItem(at: mr) }
        #expect(await minaDevice.receive(other, passphrase: ContinuityFixture.pass, as: mina).value?.refusal == .notForYou)

        // Ravi revises nothing (a reviewer), but returns the finding on his device AFTER Asha took his role away.
        let t1 = t0.addingTimeInterval(60), t2 = t0.addingTimeInterval(120)
        #expect(await phone.revokeRole(.reviewer, from: "Ravi", in: caseID, as: asha, at: t1).value != nil)
        #expect(await raviDevice.decideFinding(finding, approve: false, note: "Page 3 missing", as: ravi, at: t2).value != nil)
        let back = try await ContinuityFixture.deliver(raviDevice, caseID, to: phone, dir, purpose: .colleague, colleague: "Asha", sender: ravi, receiver: asha, at: t2)
        #expect(back.refusal == nil && back.refused >= 1)
        #expect(await phone.finding(finding, as: asha).value?.status == .approved, "the late decision is not in force")
        let held = try #require(await phone.heldRows(in: caseID, as: asha).value)
        #expect(held.contains { $0.table == "finding_decisions" && $0.reason == "role" && $0.actor == "Ravi" }, "kept and shown")
        #expect(await phone.members(of: caseID, as: asha).value?.contains { $0.name == "Ravi" } == false, "the removal is not undone by Ravi's older copy")
    }

    @Test("A7 locked device: an original whose protected copy is refused while the device is locked says so — not 'changed' — records no refusal, and imports once unlocked")
    func lockedDevice() async throws {
        let (phone, pr, _) = try await SliceFixture.store("a7-locked-phone"); defer { try? FileManager.default.removeItem(at: pr) }
        let (pad, ar, _) = try await SliceFixture.store("a7-locked-ipad"); defer { try? FileManager.default.removeItem(at: ar) }
        let dir = try CaseStoreFixture.root("a7-locked-files"); defer { try? FileManager.default.removeItem(at: dir) }
        let (caseID, _, items) = try await ContinuityFixture.completedCase(phone, dir)
        let folder = dir.appendingPathComponent("p.kcase")
        _ = await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: folder, as: asha, rounds: ContinuityFixture.rounds)
        // The receiving store's staging folder refuses the write, as complete file protection does on a locked device.
        let staging = ar.appendingPathComponent("staging", isDirectory: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: staging.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staging.path) }
        let locked = try #require(await CompanionPackage.$lockedForTest.withValue(true) {
            await pad.receive(folder, passphrase: ContinuityFixture.pass, as: asha)
        }.value)
        #expect(locked.refusal == .deviceLocked && locked.receipt == nil && locked.applied == 0)
        #if os(iOS) && !KALS_APP_TESTS
        let lockedWords: String = ContinuityWords.refusal(locked.refusal.map(\.rawValue))
        #expect(lockedWords.contains("locked"))
        #endif
        #expect(await pad.continuity(of: caseID, as: asha).value?.transfers.isEmpty ?? true, "no refusal recorded")
        // Not locked: the same refused write is not called a lock (another package: a refusal is recorded for it).
        let other = dir.appendingPathComponent("q.kcase")
        _ = await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: other, as: asha, rounds: ContinuityFixture.rounds)
        let unlockedRefusal = await CompanionPackage.$lockedForTest.withValue(false) {
            await pad.receive(other, passphrase: ContinuityFixture.pass, as: asha)
        }.value?.refusal
        #expect(unlockedRefusal != .deviceLocked)
        // Unlocked and writable: the same package imports.
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staging.path)
        let done = try #require(await pad.receive(folder, passphrase: ContinuityFixture.pass, as: asha).value)
        #expect(done.refusal == nil)
        #expect(Set(await ContinuityFixture.evidenceIDs(pad, caseID)) == Set(items))
    }

    @Test("S7 interrupted: a transfer stopped after its originals were stored applies once when received again; a newer device's unknown table refuses the whole package")
    func interruptedTransfer() async throws {
        let (phone, pr, _) = try await SliceFixture.store("s7i-phone"); defer { try? FileManager.default.removeItem(at: pr) }
        let (pad, ar, _) = try await SliceFixture.store("s7i-ipad"); defer { try? FileManager.default.removeItem(at: ar) }
        let dir = try CaseStoreFixture.root("s7i-files"); defer { try? FileManager.default.removeItem(at: dir) }
        let (caseID, _, items) = try await ContinuityFixture.completedCase(phone, dir)
        let folder = dir.appendingPathComponent("p.kcase")
        _ = await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: folder, as: asha, rounds: ContinuityFixture.rounds)
        let stopped = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.transferAfterObjects)) {
            await pad.receive(folder, passphrase: ContinuityFixture.pass, as: asha)
        }
        #expect(stopped.unavailable?.reason == .interrupted)
        #expect(await pad.openCase(caseID, as: asha).unavailable?.reason == .caseMissing, "rows not applied")
        let done = try #require(await pad.receive(folder, passphrase: ContinuityFixture.pass, as: asha).value)
        #expect(done.refusal == nil && done.duplicates == 0)
        #expect(Set(await ContinuityFixture.evidenceIDs(pad, caseID)) == Set(items))
        for id in items { #expect(await pad.verifyOriginal(id, as: asha).value == []) }
        #expect(await pad.continuity(of: caseID, as: asha).value?.transfers.filter { $0.status == "applied" }.count == 1)

        // A package from a newer version, with a table this one does not know: refused whole, never partly applied.
        let key = Curve25519.Signing.PrivateKey()
        let device = SyncDeviceInfo(id: "newer-device", name: "Newer iPad", publicKey: key.publicKey.rawRepresentation.base64EncodedString(), platform: "iOS")
        let other = UUID()
        let rows = [CaseTransferRow(op: "future_table:1", table: "future_table", columns: ["id": .text("1"), "case_id": .text(other.uuidString)])]
        let manifest = CaseTransferManifest(packageID: UUID(), purpose: .ownDevice, audience: "Asha", audienceRole: nil, senderDevice: device.id, sentBy: "Asha",
                                            createdAt: Date(), cases: [CaseTransferCase(caseID: other, title: "x", rows: rows, objects: [])], revokedDevices: [])
        let newer = dir.appendingPathComponent("newer.kcase")
        try CaseTransferPackage.write(manifest, sender: device, signingKey: key, passphrase: ContinuityFixture.pass, rounds: ContinuityFixture.rounds, to: newer) { _, _ in }
        #expect(await pad.receive(newer, passphrase: ContinuityFixture.pass, as: asha).value?.refusal == .unknownColumns)
        #expect(await pad.openCase(other, as: asha).unavailable?.reason == .caseMissing)
    }

    @Test("S7 keys: the store key rotates (database and every object); an old recovery kit stops working and the store asks for a new one; a crash after any step finishes or abandons the rotation at the next open with nothing lost")
    func keyRotation() async throws {
        for fault in [CaseStoreFaults.Point.rotationAfterObjects, .rotationAfterRekey, .rotationAfterKeySaved] {
            let root = try CaseStoreFixture.root("s7k"); defer { try? FileManager.default.removeItem(at: root) }
            let dir = try CaseStoreFixture.root("s7k-files"); defer { try? FileManager.default.removeItem(at: dir) }
            let keyring = MemoryCaseKeyring()
            let store = CaseStore(root: root, keyring: keyring)
            #expect(await store.open() == .ready)
            let (caseID, _, items) = try await ContinuityFixture.completedCase(store, dir)
            let before = try #require(try keyring.load())
            _ = await CaseStoreFaults.$current.withValue(CaseStoreFaults(fault)) { await store.rotateKey() }
            let reopened = CaseStore(root: root, keyring: keyring)
            #expect(await reopened.open() == .ready, "reopens after a crash at \(fault)")
            #expect(Set(await ContinuityFixture.evidenceIDs(reopened, caseID)) == Set(items))
            for id in items { #expect(await reopened.verifyOriginal(id, as: asha).value == [], "every object opens after \(fault)") }
            #expect(await reopened.reportIssues(in: caseID, as: asha).value?.count == 1)
            let after = try #require(try keyring.load())
            #expect((fault == .rotationAfterObjects) == (after == before), "abandoned before the rekey, finished after it")
            for leftover in ["rotation.pending", "objects-next", "objects-old"] {
                #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent(leftover).path))
            }
        }
        // A completed rotation: the old kit no longer opens; a new kit does.
        let root = try CaseStoreFixture.root("s7k-full"); defer { try? FileManager.default.removeItem(at: root) }
        let dir = try CaseStoreFixture.root("s7k-full-files"); defer { try? FileManager.default.removeItem(at: dir) }
        let keyring = MemoryCaseKeyring()
        let store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let (caseID, _, items) = try await ContinuityFixture.completedCase(store, dir)
        let oldKit = try await store.recoveryKit(passphrase: "kit one")
        #expect(await store.rotateKey().value != nil)
        #expect(await store.recoveryKitOutdated(), "the screen asks for a new kit")
        for id in items { #expect(await store.verifyOriginal(id, as: asha).value == []) }
        let newKit = try await store.recoveryKit(passphrase: "kit two")
        #expect(await store.recoveryKitOutdated() == false)
        let lostKeychain = MemoryCaseKeyring()
        let clean = CaseStore(root: root, keyring: lostKeychain)
        #expect(await clean.open() == .unavailable(.keyMissing))
        #expect(await clean.installRecoveryKit(oldKit, passphrase: "kit one") == .unavailable(.keyMissing), "the old kit opens nothing")
        #expect(await clean.installRecoveryKit(newKit, passphrase: "kit two") == .ready)
        #expect(Set(await ContinuityFixture.evidenceIDs(clean, caseID)) == Set(items))
    }

    @Test("S7 Mac reading: a phone package opens read-only from SyncCore alone — title, question, members, items with SHA-256, findings with their decisions, chronology — and every carried original is extracted byte for byte; a changed manifest signature is refused")
    func macReadsPhoneCase() async throws {
        let (phone, pr, _) = try await SliceFixture.store("s7m-phone"); defer { try? FileManager.default.removeItem(at: pr) }
        let dir = try CaseStoreFixture.root("s7m-files"); defer { try? FileManager.default.removeItem(at: dir) }
        let (caseID, finding, items) = try await ContinuityFixture.completedCase(phone, dir)
        #expect(await phone.addChronology("2026-03-02", "Debit to supplier", kind: .payment, amount: "600000.00", currency: "EUR", reference: "INV-77", to: caseID, as: asha).value != nil)
        let folder = dir.appendingPathComponent("for-mac.kcase")
        _ = try #require(await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: folder, as: asha, rounds: ContinuityFixture.rounds).value)
        let opened = try CaseTransferPackage.open(folder, passphrase: ContinuityFixture.pass)
        let summary = CaseTransferSummary(try #require(opened.manifest.cases.first))
        #expect(summary.caseID == caseID && summary.title == "Harbour Lane payments" && summary.question == "Was invoice INV-77 paid twice?")
        #expect(summary.members.contains("Ravi (reviewer)") && Set(summary.evidence.map(\.id)) == Set(items.map(\.uuidString)))
        #expect(summary.findings.first { $0.id == finding.uuidString }?.decision == "approved")
        #expect(summary.chronology.first?.amount?.hasPrefix("600000") == true && summary.chronology.first?.currency == "EUR")
        for c in opened.manifest.cases {
            for o in c.objects {
                let out = dir.appendingPathComponent("out-" + o.file)
                try CaseTransferPackage.extract(o, from: folder, key: opened.key, to: out)
                #expect(try CaseTransferPackage.sha256(of: out) == o.sha256)
            }
        }
        // A changed header signature: refused before anything is read.
        let headerURL = folder.appendingPathComponent(CaseTransferFormat.headerFile)
        var header = try CaseTransferPackage.header(at: folder)
        header.signature = try Curve25519.Signing.PrivateKey().signature(for: Data("x".utf8)).base64EncodedString()
        try CaseTransferPackage.encoder().encode(header).write(to: headerURL)
        #expect(throws: CaseTransferError.badSignature) { _ = try CaseTransferPackage.open(folder, passphrase: ContinuityFixture.pass) }
    }
}
#endif
