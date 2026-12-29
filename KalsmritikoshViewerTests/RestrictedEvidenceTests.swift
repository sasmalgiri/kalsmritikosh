//
//  RestrictedEvidenceTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Privacy fix 2026-12-14 — a restricted record restricts the evidence it names (CaseStoreRestricted.swift). A scanned
//  health paper selected in ind.health-scope (and a family paper marked sensitive) is visible only to the people the
//  record names and the case owner: a viewer — or an investigator not on the list — cannot find or open the scan, its
//  page text, its search hit, its thumbnail, a passage another record cites from it, or receive it in a colleague's copy;
//  a person on the list can. A colleague's copy leaves it out and lists the omission; including it on purpose works only
//  for a colleague who may see it. The person's own backup keeps it. The same holds after a relaunch, for a restricted
//  record's evidence (a privileged document, an HR witness note) and for a protected journalist source's material.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import CoreGraphics
import ImageIO
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("Restricted evidence — health papers, sensitive papers and restricted records on the phone", .serialized)
struct RestrictedEvidenceTests {

    /// Everything a person might use to reach an item: the item, the list, a title search, a passage search and the hit
    /// itself, coverage, a part, a derivative, the thumbnail, the passages a finding cites from it.
    func reaches(_ store: CaseStore, _ item: EvidenceRecord, _ caseID: UUID, as actor: CaseActor, words: String, finding: UUID?,
                 dir: URL) async -> [String: Bool] {
        var out: [String: Bool] = [:]
        out["item"] = await store.evidence(item.id, as: actor).value != nil
        out["list"] = (await store.evidenceList(in: caseID, as: actor).value ?? []).contains { $0.id == item.id }
        out["title"] = (await store.search(item.title, in: caseID, as: actor).value ?? []).contains(item.title)
        let found = await store.findPassages(words, in: caseID, as: actor).value
        out["hit"] = found?.hits.contains { $0.evidenceID == item.id } == true
        out["coverage"] = (await store.coverage(of: caseID, as: actor).value?.entries ?? []).contains { $0.evidenceID == item.id }
        out["part"] = await store.openPart(item.id, part: 1, to: dir.appendingPathComponent(UUID().uuidString), as: actor).value != nil
        if let d = item.derivatives.first {
            out["derivative"] = await store.openDerivative(d.id, to: dir.appendingPathComponent(UUID().uuidString), as: actor).value != nil
        }
        if item.kind == .scan || item.kind == .photo { out["thumbnail"] = await store.thumbnail(item.id, as: actor).value != nil }
        if let finding {
            out["cited"] = await store.finding(finding, as: actor).value?.citations.contains { $0.evidenceID == item.id } == true
        }
        return out
    }

    func none(_ r: [String: Bool]) -> Bool { !r.isEmpty && r.values.allSatisfy { !$0 } }
    func all(_ r: [String: Bool]) -> Bool { !r.isEmpty && r.values.allSatisfy { $0 } }

    @Test("A scanned health paper and a sensitive family paper: only the people the record names and the owner find or open the scan, its text, its hit, its thumbnail or a passage cited from it; a colleague's copy leaves them out and lists it; included on purpose only for an allowed colleague; the own backup keeps them; the same after a relaunch")
    func healthAndSensitivePapers() async throws {
        let f = try await PilotFixture.make("rstr"); defer { f.cleanUp() }
        let c = try await f.openCase("Deposit kept after the damp flat", .individual, country: "IN", assignment: "individual.refund", jurisdiction: "IN-KA",
                                     recipients: ["Rent authority", "Priya Rao"])
        let store = f.store
        // The clinic letter is scanned with the document camera and its page read on the device (scripted page text).
        let page = try P0Fixture.page(3)
        let pageFile = try SliceFixture.data(page, f.dir, "jpg")
        let scanned = try #require(try await store.admit(CaseStoreFixture.input(.scan, "Clinic letter — asthma", parts: [pageFile]), to: c.id, as: f.owner).value)
        _ = await store.setEvidenceLanguage(scanned.id, "en", as: f.owner)
        let reader = CaseLocalReader(pages: ScriptedPages(lines: [SyncCrypto.sha256Hex(page): ["Dr Iyer: Meera's asthma worsened by damp at home"]]), speech: nil)
        _ = await store.readEvidence(scanned.id, with: reader, as: f.owner)
        await SliceFixture.approveDrafts(store, scanned.id, as: f.owner)   // D15: a page read on the device is checked first
        let scan = try #require(await store.evidence(scanned.id, as: f.owner).value)
        #expect(scan.derivatives.contains { $0.kind == "ocrText" }, "the page text is kept as a derivative")
        let birth = try await f.source("Birth certificate — Meera", ["Meera Rao born 2015-08-12, daughter of Asha Rao"], in: c.id)
        let receipt = try await f.source("Deposit receipt", ["Received INR 45,000 deposit for Flat 4B"], in: c.id)
        let asthma = try await f.cite("asthma worsened", in: c.id)
        let finding = try #require(await store.draftFinding(question: "Did the damp harm Meera's health?", text: "The clinic letter says so.", limits: "One letter.",
                                                            citing: [asthma], in: c.id, as: f.owner).value)
        #expect(await store.decideFinding(finding, approve: true, note: "Read the letter", as: f.reviewer).value != nil)

        // Before the health record, the scan follows the case's ordinary access (this is the gap being closed).
        #expect(all(await reaches(store, scan, c.id, as: f.viewer, words: "asthma", finding: finding, dir: f.dir)))

        // The health record names Ravi (a reviewer) and the rent authority; the family paper names the school office.
        _ = try #require(await store.saveJobRecord("ind.health-scope", fields: ["person": "Meera Rao", "whyNeeded": "Shows the damp harmed her health",
            "periodFrom": "2026-03-01", "periodTo": "2026-04-30", "healthDocuments": scan.id.uuidString, "whoMaySee": "Ravi\nRent authority",
            "accessAuthority": "I am her parent; she agreed"], in: c.id, as: f.owner).value)
        _ = try #require(await store.saveJobRecord("ind.family-records", fields: ["person": "Meera Rao", "relationship": "Daughter", "item": birth.id.uuidString,
            "recordKind": "birthRecord", "sensitive": "yes", "authorisedRecipients": "School office", "authorityBasis": "Needed for admission"],
            in: c.id, as: f.owner).value)

        func check(_ s: CaseStore, _ when: String) async throws {
            let viewer = await reaches(s, scan, c.id, as: f.viewer, words: "asthma", finding: finding, dir: f.dir)
            #expect(none(viewer), "\(when): a viewer reaches nothing of the scan — \(viewer)")
            let worker = await reaches(s, scan, c.id, as: f.worker, words: "asthma", finding: finding, dir: f.dir)
            #expect(none(worker), "\(when): an investigator not on the list reaches nothing — \(worker)")
            let allowed = await reaches(s, scan, c.id, as: f.reviewer, words: "asthma", finding: finding, dir: f.dir)
            #expect(all(allowed), "\(when): the person the record names reaches everything — \(allowed)")
            #expect(all(await reaches(s, scan, c.id, as: f.owner, words: "asthma", finding: finding, dir: f.dir)), "\(when): the owner reaches everything")
            #expect(none(await reaches(s, birth, c.id, as: f.reviewer, words: "daughter of", finding: nil, dir: f.dir)), "\(when): the sensitive paper is not Ravi's")
            #expect(all(await reaches(s, birth, c.id, as: f.owner, words: "daughter of", finding: nil, dir: f.dir)))
            #expect(all(await reaches(s, receipt, c.id, as: f.viewer, words: "deposit for", finding: nil, dir: f.dir)), "\(when): ordinary papers stay open")
            // The exact passage, the thumbnail's bytes and the page text, for the allowed person; a coded refusal for the viewer.
            let hit = await s.findPassages("asthma", in: c.id, as: f.owner).value?.hits.first
            #expect(await s.passage(try #require(hit).id, as: f.viewer).unavailable?.reason == .notPermitted)
            #expect(await s.thumbnail(scan.id, as: f.viewer).unavailable?.reason == .notPermitted)
            let png = await s.thumbnail(scan.id, as: f.reviewer).value ?? Data()
            #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]), "a PNG thumbnail for the allowed person")
            let text = f.dir.appendingPathComponent(UUID().uuidString)
            if let ocr = scan.derivatives.first(where: { $0.kind == "ocrText" }) {
                _ = await s.openDerivative(ocr.id, to: text, as: f.reviewer)
                #expect((try? String(contentsOf: text, encoding: .utf8))?.contains("asthma") == true)
            }
            let board = await s.board(c.id, as: f.viewer).value
            #expect(board?.findings.first?.citations.isEmpty == true, "the board opens for the viewer without the cited passage")
        }
        try await check(store, "now")

        // A report citing the scan is refused for an ordinary recipient, and the quote is not written.
        let draft = CaseReportDraft(recipient: "Priya Rao", language: "en", findingIDs: [finding])
        let preview = try #require(await store.previewReport(draft, in: c.id, as: f.owner).value)
        #expect(preview.problems.contains(.restrictedEvidence(scan.id)))
        #expect(!preview.lines.contains { $0.text.contains("asthma") })

        // A colleague's copy: the restricted papers and records are left out and listed; nothing of them arrives.
        let (vicStore, vicRoot, _) = try await SliceFixture.store("rstr-vic"); defer { try? FileManager.default.removeItem(at: vicRoot) }
        let folder = f.dir.appendingPathComponent(UUID().uuidString + ".kcase")
        let sent = try #require(await store.sendCase(c.id, purpose: .colleague, colleague: f.viewer.name, passphrase: ContinuityFixture.pass, to: folder,
                                                     as: f.owner, rounds: ContinuityFixture.rounds).value)
        let leftOut = Set(sent.omitted.filter { $0.kind == .evidence }.map(\.id))
        #expect(leftOut == [scan.id.uuidString, birth.id.uuidString], "both papers listed as left out: \(sent.omitted)")
        #expect(sent.omitted.filter { $0.kind == .jobRecord }.count == 2, "the two restricted records the viewer may not see are listed")
        let opened = try CaseTransferPackage.open(folder, passphrase: ContinuityFixture.pass)
        let carried = try #require(opened.manifest.cases.first)
        #expect(carried.omissions?.count == sent.omitted.count, "the omission travels in the package")
        #expect(!carried.rows.contains { r in r.columns.values.contains { v in [scan.id, birth.id].contains { v.text?.uppercased().contains($0.uuidString) == true } } },
                "no row of the package names a left-out paper")
        #expect(!carried.rows.contains { r in r.columns.values.contains { v in v.text?.contains("asthma") == true } }, "no page text of it")
        let got = try #require(await vicStore.receive(folder, passphrase: ContinuityFixture.pass, as: f.viewer).value)
        #expect(got.refusal == nil, "the colleague's copy applies: \(String(describing: got.refusal)) \(got.detail)")
        let vicItems = await ContinuityFixture.evidenceIDs(vicStore, c.id)
        #expect(vicItems.contains(receipt.id) && !vicItems.contains(scan.id) && !vicItems.contains(birth.id))
        #expect(await vicStore.findPassages("asthma", in: c.id, as: f.owner).value?.hits.isEmpty == true)

        // Included on purpose: refused for a colleague the record does not name; carried for the one it does — and still
        // restricted on arrival.
        let refused = await store.sendCase(c.id, purpose: .colleague, colleague: f.viewer.name, including: [scan.id], passphrase: ContinuityFixture.pass,
                                           to: f.dir.appendingPathComponent(UUID().uuidString + ".kcase"), as: f.owner, rounds: ContinuityFixture.rounds)
        #expect(refused.unavailable?.reason == .notPermitted)
        let forBirth = await store.sendCase(c.id, purpose: .colleague, colleague: f.reviewer.name, including: [birth.id], passphrase: ContinuityFixture.pass,
                                            to: f.dir.appendingPathComponent(UUID().uuidString + ".kcase"), as: f.owner, rounds: ContinuityFixture.rounds)
        #expect(forBirth.unavailable?.reason == .notPermitted, "the sensitive paper is not Ravi's to receive")
        let (raviStore, raviRoot, _) = try await SliceFixture.store("rstr-ravi"); defer { try? FileManager.default.removeItem(at: raviRoot) }
        let withScan = f.dir.appendingPathComponent(UUID().uuidString + ".kcase")
        let sent2 = try #require(await store.sendCase(c.id, purpose: .colleague, colleague: f.reviewer.name, including: [scan.id], passphrase: ContinuityFixture.pass,
                                                      to: withScan, as: f.owner, rounds: ContinuityFixture.rounds).value)
        #expect(sent2.omitted.map(\.id) == [birth.id.uuidString], "only the sensitive paper is left out: \(sent2.omitted)")
        #expect(try #require(await raviStore.receive(withScan, passphrase: ContinuityFixture.pass, as: f.reviewer).value).refusal == nil)
        #expect(await raviStore.evidence(scan.id, as: f.reviewer).value != nil)
        #expect(await raviStore.verifyOriginal(scan.id, as: f.reviewer).value == [], "the original arrived byte for byte")
        #expect(await raviStore.evidence(scan.id, as: f.viewer).unavailable?.reason == .notPermitted, "still restricted on the colleague's device")
        #expect(await raviStore.evidence(birth.id, as: f.owner).unavailable?.reason == .recordMissing)

        // The person's own backup keeps everything, encrypted, and the restriction holds where it is restored.
        let (newStore, newRoot, _) = try await SliceFixture.store("rstr-new"); defer { try? FileManager.default.removeItem(at: newRoot) }
        let backup = f.dir.appendingPathComponent(UUID().uuidString + ".kcase")
        _ = try #require(await store.backup(passphrase: ContinuityFixture.pass, to: backup, as: f.owner, rounds: ContinuityFixture.rounds).value)
        #expect(try #require(await newStore.receive(backup, passphrase: ContinuityFixture.pass, as: f.owner).value).refusal == nil)
        #expect(await newStore.evidence(scan.id, as: f.owner).value != nil)
        #expect(await newStore.evidence(birth.id, as: f.owner).value != nil)
        #expect(await newStore.evidence(scan.id, as: f.viewer).unavailable?.reason == .notPermitted)

        // After a relaunch.
        let again = await f.relaunch()
        try await check(again, "after a relaunch")
    }

    @Test("Other restricted categories: a restricted record's evidence (an HR witness note, a privileged document) and a protected journalist source's material are not opened, found or shared by a viewer; people with work or review rights and the owner open them; an output does not carry a restricted record's item")
    func restrictedRecordsAndProtectedSources() async throws {
        let f = try await PilotFixture.make("rstr2"); defer { f.cleanUp() }
        let store = f.store
        // HR: the witness note kept restricted in the evidence register.
        let hr = try await f.openCase("Complaint about the shift manager", .compliance, country: "GB", assignment: "compliance.complaintInvestigation", jurisdiction: nil,
                                      recipients: ["Head of People"])
        let witness = try await f.source("Witness note — confidential", ["Witness W1 heard the word useless shouted."], in: hr.id)
        let policy = try await f.source("Dignity at work policy", ["Shouting at colleagues is misconduct."], in: hr.id)
        #expect(all(await reaches(store, witness, hr.id, as: f.viewer, words: "Witness W1", finding: nil, dir: f.dir)))
        _ = try #require(await store.saveJobRecord("hr.evidence-custody", fields: ["item": witness.id.uuidString, "source": "W1 (identity withheld)",
            "receivedDay": "2026-03-06", "access": "Investigator and reviewer only"], restricted: true, in: hr.id, as: f.owner).value)
        #expect(none(await reaches(store, witness, hr.id, as: f.viewer, words: "Witness W1", finding: nil, dir: f.dir)), "a viewer: nothing of the witness note")
        #expect(all(await reaches(store, witness, hr.id, as: f.worker, words: "Witness W1", finding: nil, dir: f.dir)), "the investigator opens it")
        #expect(all(await reaches(store, witness, hr.id, as: f.reviewer, words: "Witness W1", finding: nil, dir: f.dir)), "the reviewer opens it")
        #expect(all(await reaches(store, policy, hr.id, as: f.viewer, words: "misconduct", finding: nil, dir: f.dir)))
        let cite = try await f.cite("Witness W1", in: hr.id)
        let finding = try #require(await store.draftFinding(question: "Was 'useless' shouted?", text: "W1 heard it.", limits: "One witness.", citing: [cite],
                                                            in: hr.id, as: f.worker).value)
        _ = await store.decideFinding(finding, approve: true, note: "Checked", as: f.reviewer)
        let memo = try #require(await store.previewReport(CaseReportDraft(recipient: "Head of People", language: "en", findingIDs: [finding]), in: hr.id, as: f.owner).value)
        #expect(memo.problems.contains(.restrictedEvidence(witness.id)), "a restricted record's item never goes into an output")
        let sent = try #require(await store.sendCase(hr.id, purpose: .colleague, colleague: f.worker.name, passphrase: ContinuityFixture.pass,
                                                     to: f.dir.appendingPathComponent(UUID().uuidString + ".kcase"), as: f.owner, rounds: ContinuityFixture.rounds).value)
        #expect(sent.omitted.map(\.id) == [witness.id.uuidString], "left out of a colleague's copy unless included on purpose")
        #expect(await store.sendCase(hr.id, purpose: .colleague, colleague: f.worker.name, including: [witness.id], passphrase: ContinuityFixture.pass,
                                     to: f.dir.appendingPathComponent(UUID().uuidString + ".kcase"), as: f.owner, rounds: ContinuityFixture.rounds).value?.omitted.isEmpty == true)
        #expect(await store.sendCase(hr.id, purpose: .colleague, colleague: f.viewer.name, including: [witness.id], passphrase: ContinuityFixture.pass,
                                     to: f.dir.appendingPathComponent(UUID().uuidString + ".kcase"), as: f.owner, rounds: ContinuityFixture.rounds).unavailable?.reason == .notPermitted)

        // Journalist: a confidential source's interview; an on-the-record source's stays open.
        let jrn = try await f.openCase("Harbour contracts", .journalist, country: "GB", assignment: "journalist.investigativeReporting", jurisdiction: nil,
                                       recipients: ["Night editor"])
        let secret = try await f.source("Interview transcript — source A", ["00:01 I saw the director sign the contract himself."], in: jrn.id)
        let open = try await f.source("Interview transcript — press officer", ["00:02 The authority has no comment."], in: jrn.id)
        _ = try #require(await store.saveJobRecord("jrn.source-vault", fields: ["item": secret.id.uuidString, "identity": "Meera Iyer", "permission": "confidential",
            "publicAttribution": "a former finance officer", "attributionAgreement": "Not to be named."], in: jrn.id, as: f.worker).value)
        _ = try #require(await store.saveJobRecord("jrn.source-vault", fields: ["item": open.id.uuidString, "identity": "Sam Patel", "permission": "onRecord",
            "publicAttribution": "Sam Patel, press officer", "attributionAgreement": "On the record."], in: jrn.id, as: f.worker).value)
        #expect(none(await reaches(store, secret, jrn.id, as: f.viewer, words: "sign the contract", finding: nil, dir: f.dir)), "a viewer: nothing of the protected source")
        #expect(all(await reaches(store, secret, jrn.id, as: f.reviewer, words: "sign the contract", finding: nil, dir: f.dir)))
        #expect(all(await reaches(store, open, jrn.id, as: f.viewer, words: "no comment", finding: nil, dir: f.dir)), "an on-the-record source stays open")

        // After a relaunch.
        let again = await f.relaunch()
        #expect(none(await reaches(again, witness, hr.id, as: f.viewer, words: "Witness W1", finding: nil, dir: f.dir)))
        #expect(none(await reaches(again, secret, jrn.id, as: f.viewer, words: "sign the contract", finding: nil, dir: f.dir)))
        #expect(all(await reaches(again, witness, hr.id, as: f.worker, words: "Witness W1", finding: nil, dir: f.dir)))
    }
}
#endif
