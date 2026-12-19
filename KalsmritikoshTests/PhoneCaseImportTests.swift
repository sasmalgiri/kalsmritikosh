//
//  PhoneCaseImportTests.swift
//  KalsmritikoshTests (Mac only)
//
//  iOS completion instructions 2026-12-13 §7 S7 — the Mac receives a phone case: read-only from the package, or by an
//  explicit, authorised import into a Mac case that keeps every original byte for byte and brings the question, people and
//  dated events in through the documented exchange without doubling them on a second import. The phone side is the real
//  standalone case store (compiled into this target); the Mac side is a real ledger at the latest schema.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("S7 — a phone case on the Mac", .serialized)
struct PhoneCaseImportTests {
    let asha = CaseActor(name: "Asha")

    @Test("The Mac reads a phone package as it is, then imports it on request: originals kept byte for byte (named by SHA-256, never overwritten), question, people and dated events through the exchange; a second import matches instead of doubling; a wrong passphrase or another case is refused")
    func readThenImport() async throws {
        let (phone, pr, _) = try await SliceFixture.store("mac-import-phone"); defer { try? FileManager.default.removeItem(at: pr) }
        let dir = try CaseStoreFixture.root("mac-import-files"); defer { try? FileManager.default.removeItem(at: dir) }
        let (caseID, _, items) = try await ContinuityFixture.completedCase(phone, dir)
        #expect(await phone.addPerson("R. Mehta", description: "Supplier's accounts clerk", to: caseID, as: asha).value != nil)
        #expect(await phone.addChronology("2026-03-02", "Debit to supplier", kind: .payment, amount: "600000.00", currency: "EUR", reference: "INV-77", to: caseID, as: asha).value != nil)
        let folder = dir.appendingPathComponent("phone.kcase")
        _ = try #require(await phone.sendCase(caseID, purpose: .ownDevice, passphrase: ContinuityFixture.pass, to: folder, as: asha, rounds: ContinuityFixture.rounds).value)
        let before = try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(CaseTransferFormat.objectsFolder).path).sorted()

        // Read only.
        let read = try CaseFileRepository.readPhoneCases(folder, passphrase: ContinuityFixture.pass)
        let summary = try #require(read.cases.first)
        #expect(summary.caseID == caseID && summary.evidence.count == items.count && summary.people.first?.name == "R. Mehta")
        #expect(throws: PhoneCaseImportError.self) { _ = try CaseFileRepository.readPhoneCases(folder, passphrase: "wrong") }

        // Import into a Mac case.
        let f = try await CaseFileTests.fixture(title: "Harbour Lane (from the phone)")
        let originals = dir.appendingPathComponent("originals")
        let r = try await f.file.importPhoneCase(caseID: f.caseID, package: folder, passphrase: ContinuityFixture.pass, phoneCaseID: caseID,
                                                 originalsFolder: originals, actor: "Ada")
        #expect(r.originals.count == 2 && r.originals.allSatisfy { !$0.alreadyPresent })
        for o in r.originals { #expect(try CaseTransferPackage.sha256(of: o.file) == o.sha256, "byte for byte") }
        #expect(r.exchange.created.count == 3 && r.exchange.skipped.isEmpty, "question, person, dated event")
        #expect(r.findingsListed.first?.contains("approved") == true, "the phone's decision is listed, not made on the Mac")
        #expect(try await f.file.allegations(caseID: f.caseID).contains { $0.text == "Was invoice INV-77 paid twice?" })
        #expect(try await f.file.journal(caseID: f.caseID, kind: .chronology).contains { $0.text.contains("Debit to supplier") && $0.text.contains("EUR") })

        // Again: nothing doubled, nothing overwritten.
        let again = try await f.file.importPhoneCase(caseID: f.caseID, package: folder, passphrase: ContinuityFixture.pass, phoneCaseID: caseID,
                                                     originalsFolder: originals, actor: "Ada")
        #expect(again.originals.allSatisfy(\.alreadyPresent) && again.exchange.created.isEmpty && again.exchange.matched.count == 3)
        #expect(try await f.file.allegations(caseID: f.caseID).filter { $0.text == "Was invoice INV-77 paid twice?" }.count == 1)
        // A file in the folder that is not the original is never overwritten: the import stops and says so.
        try Data("changed".utf8).write(to: r.originals[0].file)
        await #expect(throws: PhoneCaseImportError.self) {
            _ = try await f.file.importPhoneCase(caseID: f.caseID, package: folder, passphrase: ContinuityFixture.pass, phoneCaseID: caseID,
                                                 originalsFolder: originals, actor: "Ada")
        }
        await #expect(throws: PhoneCaseImportError.caseNotInPackage) {
            _ = try await f.file.importPhoneCase(caseID: f.caseID, package: folder, passphrase: ContinuityFixture.pass, phoneCaseID: UUID(),
                                                 originalsFolder: originals, actor: "Ada")
        }
        // The package itself is unchanged.
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(CaseTransferFormat.objectsFolder).path).sorted() == before)
    }
}
