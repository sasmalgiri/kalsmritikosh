//
//  StandaloneSliceTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  iOS completion instructions 2026-12-13 §7 S3–S6 pass tests and §8's worked standalone test, at shared-logic level, on the
//  phone's encrypted case store, offline, with readers scripted (synthetic text for synthetic page images and recordings —
//  Vision and Speech themselves need a device) and every other step real: storage, coverage, search, citations, review
//  flags, roles, closure, custody, the PDF (Core Text) and its read-back with PDFKit. No AI anywhere.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Field app's case store: run by the Field app's own tests, not in the app's iOS test bundle
import CryptoKit
import Foundation
import PDFKit
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

/// A page recognizer that "reads" a synthetic page by its SHA-256 (nil: the language is not available on the device).
nonisolated struct ScriptedPages: CasePageRecognizer {
    let lines: [String: [String]]
    func recognize(_ image: URL, language: String) async -> CaseReadResult {
        guard let d = try? Data(contentsOf: image), let text = lines[SyncCrypto.sha256Hex(d)] else { return .notRead("ocr", .languageUnavailable) }
        return CaseReadResult(method: "ocr", status: .read, reason: nil, segments: text.map { CaseReadSegment(locator: .page, start: 1, end: 1, text: $0) })
    }
}

nonisolated struct ScriptedSpeech: CaseSpeechTranscriber {
    let segments: [CaseReadSegment]
    func transcribe(_ audio: URL, language: String) async -> CaseReadResult {
        CaseReadResult(method: "speech", status: .read, reason: nil, segments: segments)
    }
}

nonisolated enum SliceFixture {
    static func store(_ label: String) async throws -> (CaseStore, URL, MemoryCaseKeyring) {
        let root = try CaseStoreFixture.root(label)
        let keyring = MemoryCaseKeyring()
        let store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        return (store, root, keyring)
    }

    /// Format coverage D15: a page or photo read by recognition on the device is a draft; a person approves every
    /// transcription of the source that waits (checked against the page).
    static func approveDrafts(_ store: CaseStore, _ evidenceID: UUID, as actor: CaseActor) async {
        for d in await store.readingDrafts(of: evidenceID, as: actor).value ?? [] {
            _ = await store.approveReading(d.id, digest: d.digest, operation: UUID(), as: actor)
        }
    }

    static func text(_ s: String, _ dir: URL) throws -> URL { try CaseStoreFixture.file(s, in: dir, UUID().uuidString + ".txt") }

    static func data(_ d: Data, _ dir: URL, _ ext: String) throws -> URL {
        let u = dir.appendingPathComponent(UUID().uuidString + "." + ext)
        try d.write(to: u)
        return u
    }

    static func setup(owner: String = "Asha") -> CaseSetup {
        var s = CaseStoreFixture.setup("Harbour Lane payments", persona: .investigator, country: "GB", owner: owner)
        s.question = "Was invoice INV-77 paid twice?"
        s.recipients = ["Audit committee", "Finance director"]
        return s
    }
}

@Suite("Standalone slice — §7 S3–S6, inv pilot jobs, §8 worked test", .serialized)
struct StandaloneSliceTests {
    let asha = CaseActor(name: "Asha")
    let ravi = CaseActor(name: "Ravi")
    let mina = CaseActor(name: "Mina")
    let joe = CaseActor(name: "Joe")

    @Test("S3 pass (inv.ask): a mixed-language scan read on the device opens at its page; coverage per revision says read / partly read / inaccessible / outside scope with reasons; limits come before a negative result; the manual route finishes without any reader or AI; replacing a page flags only the work that cites it, both versions kept; a missing case never widens")
    func findAndVerify() async throws {
        let (store, root, _) = try await SliceFixture.store("s3"); defer { try? FileManager.default.removeItem(at: root) }
        let dir = try CaseStoreFixture.root("s3-in"); defer { try? FileManager.default.removeItem(at: dir) }
        let c = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        let pages = try (1...4).map(P0Fixture.page)
        let ocr = ScriptedPages(lines: [
            SyncCrypto.sha256Hex(pages[0]): ["Kontoauszug März 2026 — Page 1 of 3", "Opening balance EUR 1,000,000.00"],
            SyncCrypto.sha256Hex(pages[1]): ["Seite 2 von 3", "02.03.2026 Überweisung an Lieferant INV-77 EUR 600.000,00"],
            SyncCrypto.sha256Hex(pages[2]): ["Page 3 of 3", "Closing balance EUR 400,000.00"],
            SyncCrypto.sha256Hex(pages[3]): ["Seite 2 von 3 (berichtigt)", "02.03.2026 Überweisung an Lieferant INV-77 EUR 600.000,00 — storniert 06.03.2026"],
        ])
        let reader = CaseLocalReader(pages: ocr, speech: ScriptedSpeech(segments: [
            CaseReadSegment(locator: .time, start: 12, end: 19.5, text: "I approved one payment to the supplier."),
            CaseReadSegment(locator: .time, start: 72, end: 80, text: "The second invoice was a copy."),
        ]))
        var scanInput = CaseStoreFixture.input(.scan, "Bank statement March 2026", parts: try pages.prefix(3).map { try SliceFixture.data($0, dir, "jpg") })
        scanInput.pageCount = 3
        let scan = try #require(try await store.admit(scanInput, to: c.id, as: asha).value)
        var iv = CaseStoreFixture.input(.audio, "Interview — treasurer", parts: [try SliceFixture.data(Data("RIFF-fake-audio".utf8), dir, "m4a")])
        iv.origin = "interview"; iv.consent = "Agreed on the recording."; iv.durationSeconds = 95
        let interview = try #require(try await store.admit(iv, to: c.id, as: asha).value)
        let photo = try #require(try await store.admit(CaseStoreFixture.input(.photo, "Receipt (Hindi)", parts: [try SliceFixture.data(try P0Fixture.page(9), dir, "jpg")]), to: c.id, as: asha).value)
        let memo = try #require(try await store.admit(CaseStoreFixture.input(.file, "Unrelated memo", parts: [try SliceFixture.text("Canteen menu", dir)]), to: c.id, as: asha).value)

        // Evidence language per source (apart from the interface and report languages).
        #expect(await store.setEvidenceLanguage(scan.id, "de", as: asha).value != nil)
        #expect(await store.setEvidenceLanguage(interview.id, "en-GB", as: asha).value != nil)
        #expect(await store.setEvidenceLanguage(photo.id, "hi", as: asha).value != nil)
        #expect(await store.setEvidenceScope(memo.id, inScope: false, reason: "", as: asha).unavailable?.reason == .incomplete, "a reason is required")
        #expect(await store.setEvidenceScope(memo.id, inScope: false, reason: "Not about payments", as: asha).value != nil)
        for id in [scan.id, interview.id, photo.id] { _ = await store.readEvidence(id, with: reader, as: asha) }
        // D15: the scan's pages read on the device wait for a person's check before they are case text.
        #expect(await store.readingDrafts(of: scan.id, as: asha).value?.count == 3)
        #expect(await store.findPassages("überweisung", in: c.id, as: asha).value?.hits.isEmpty == true, "a draft is never case text")
        await SliceFixture.approveDrafts(store, scan.id, as: asha)

        let cov = try #require(await store.coverage(of: c.id, as: asha).value)
        let status = Dictionary(uniqueKeysWithValues: cov.entries.map { ($0.evidenceID, $0.status) })
        #expect(status[scan.id] == .read && status[interview.id] == .read && status[photo.id] == .inaccessible && status[memo.id] == .outOfScope)
        #expect(cov.entries.first { $0.evidenceID == photo.id }?.reason == CaseReadReason.languageUnavailable.rawValue)
        #expect(cov.entries.first { $0.evidenceID == scan.id }?.language == "de")
        let revisionBeforeManual = cov.indexRevision
        #expect(revisionBeforeManual >= 4, "a coverage record per index revision")

        // A result in the German page, opened at its page; the interview at its time.
        let hit = try #require(await store.findPassages("überweisung", in: c.id, as: asha).value)
        #expect(hit.answer == .found(1))
        let first = try #require(hit.hits.first)
        #expect(first.evidenceID == scan.id && first.part == 2 && first.locator == .page && first.language == "de" && first.method == "ocr")
        #expect(await store.passage(first.id, as: asha).value?.text.contains("INV-77") == true)
        let said = try #require(await store.findPassages("one payment", in: c.id, as: asha).value?.hits.first)
        #expect(said.locator == .time && said.start == 12 && said.end == 19.5)
        #expect(try #require(await store.evidence(scan.id, as: asha).value).derivatives.filter { $0.kind == "ocrText" }.count == 3, "OCR text kept as derivatives")
        // Nothing from the out-of-scope memo is searched; the limits are stated before "not found".
        let none = try #require(await store.findPassages("canteen", in: c.id, as: asha).value)
        #expect(none.answer == .noneWithinLimits)
        #expect(Set(none.coverage.limits.map(\.evidenceID)) == [photo.id, memo.id])
        // inv.ask: the no-result search is kept as a documented record with what it did not cover.
        #expect(await store.recordSearch(none, in: c.id, as: asha).value != nil)
        let recorded = try #require(await store.log(c.id, as: asha).value?.last)
        #expect(recorded.action == "searchRecorded" && recorded.detail.contains("none within limits") && recorded.detail.contains(photo.id.uuidString))
        // A missing case: unavailable, the words kept, nothing else searched. Someone without a role: refused.
        #expect(await store.findPassages("INV-77", in: UUID(), as: asha).unavailable == CaseUnavailable(reason: .caseMissing, intended: "INV-77"))
        #expect(await store.findPassages("INV-77", in: c.id, as: ravi).unavailable?.reason == .notPermitted)

        // Manual route (no reader, no AI): type the receipt.
        // W1: typed at its real page, a draft until a person approves it.
        #expect(await store.addManualText(photo.id, part: 1, place: nil, text: "रसीद INV-77 ₹ 5,000", language: "hi", as: asha).unavailable?.reason == .incomplete,
                "the real page is required")
        let typed = try #require(await store.addManualText(photo.id, part: 1, place: .page(1), text: "रसीद INV-77 ₹ 5,000", language: "hi", as: asha).value)
        #expect(await store.findPassages("रसीद", in: c.id, as: asha).value?.hits.isEmpty == true, "a draft is never case text")
        #expect(await store.approveReading(typed.id, digest: typed.digest, operation: UUID(), as: asha).value != nil)
        #expect(await store.findPassages("रसीद", in: c.id, as: asha).value?.hits.first?.method == "manual")
        #expect(await store.recordedCoverage(of: c.id, revision: revisionBeforeManual, as: asha).value?.contains(.inaccessible) == true, "the earlier coverage record stays")

        // Work that cites page 2, page 1 and the interview.
        let p1 = try #require(await store.findPassages("opening balance", in: c.id, as: asha).value?.hits.first)
        let fA = try #require(await store.draftFinding(question: "Was INV-77 paid on 2 March?", text: "One transfer of EUR 600,000.00 on 2 March.", limits: "Statement only.",
                                                       citing: [.init(passageID: first.id, stance: .supports)], in: c.id, as: asha).value)
        let fB = try #require(await store.draftFinding(question: "Opening balance", text: "EUR 1,000,000.00.", limits: "",
                                                       citing: [.init(passageID: p1.id, stance: .supports)], in: c.id, as: asha).value)
        let conflict = try #require(await store.openConflict("How many payments?", accountA: first.id, accountB: said.id, in: c.id, as: asha).value)

        // Replace page 2: a new version; only A and the conflict are flagged; B (page 1) is not.
        let rev = try #require(await store.reviseSource(scan.id, [.keep(part: 1), .add(try SliceFixture.data(pages[3], dir, "jpg")), .keep(part: 3)],
                                                        reason: "Bank sent a corrected page 2", as: asha).value)
        #expect(rev.version == 2 && rev.flagged.count == 2)
        _ = await store.readEvidence(scan.id, with: reader, as: asha)
        await SliceFixture.approveDrafts(store, scan.id, as: asha)
        let flags = try #require(await store.reviewFlags(in: c.id, as: asha).value)
        #expect(Set(flags.map(\.ownerID)) == [fA, conflict])
        let flagA = try #require(flags.first { $0.ownerID == fA })
        #expect(flagA.oldText.contains("600.000,00") && flagA.newText?.contains("storniert") == true, "both versions visible")
        let findings = try #require(await store.findings(in: c.id, as: asha).value)
        #expect(findings.first { $0.id == fA }?.status == .needsReview && findings.first { $0.id == fB }?.status == .draft)
        #expect(await store.conflicts(in: c.id, as: asha).value?.first?.status == .revisit)
        // The earlier version's passage still opens; search sees only the newest version.
        #expect(await store.passage(first.id, as: asha).value?.text.contains("storniert") == false)
        #expect(await store.findPassages("storniert", in: c.id, as: asha).value?.hits.map(\.part) == [2])
        #expect(await store.evidence(scan.id, as: asha).value?.version == 2)
        #expect(await store.verifyOriginal(scan.id, as: asha).value == [])
    }

    @Test("S4 pass: question, position, missing proof and one next action; from 25 similar requests the one overdue opens its missing item in one action and returns to the same place; several overdue use the Mac's order; a person decides identity; the map focuses; a missing case or another case's record opens nothing")
    func decideNext() async throws {
        let (store, root, _) = try await SliceFixture.store("s4"); defer { try? FileManager.default.removeItem(at: root) }
        let c = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        let other = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        var ids: [UUID] = []
        for n in 1...25 {
            let due = n == 17 ? now.addingTimeInterval(-86_400) : now.addingTimeInterval(86_400 * Double(n))
            let r = try #require(await store.createRequest("Bank statement — branch \(n)", items: ["Statement March 2026", "Statement April 2026"],
                                                           recipient: "Harbour Bank", owner: "Asha", dueAt: due, in: c.id, as: asha, at: now).value)
            ids.append(r.id)
            #expect(r.letter.contains("Statement March 2026") && r.letter.contains("Harbour Bank"))
        }
        let board = try #require(await store.board(c.id, as: asha, now: now).value)
        #expect(board.question == "Was invoice INV-77 paid twice?" && board.position == "No finding yet.")
        #expect(board.next.kind == .overdueRequest && board.next.links.count == 1)
        let link = try #require(board.next.links.first)
        let target = try #require(await store.resolve(link, as: asha).value)
        guard case .request(let r, let item) = target.target else { Issue.record("not a request"); return }
        #expect(r.id == ids[16] && item?.label == "Statement March 2026", "the correct missing item in one action")
        #expect(target.returnTo == CaseReturnLocation(screen: "board", recordID: nil) && !target.caseChanged)
        #expect(board.missingProof.count == 50)
        // A second overdue request, earlier due: the shared order puts it first, with the reason.
        _ = await store.createRequest("Card statement", items: ["March"], recipient: "Card issuer", owner: "Asha", dueAt: now.addingTimeInterval(-3 * 86_400), in: c.id, as: asha)
        let two = try #require(await store.board(c.id, as: asha, now: now).value)
        #expect(two.next.kind == .overdueRequests && two.next.links.count == 2 && two.next.links.last?.recordID == ids[16] && two.next.orderReason != nil)
        // A changed context is said on arrival.
        var changed = c.setup; changed.scope = "March–April"
        _ = await store.reviseCase(c.id, changed, by: asha, reason: "second month")
        #expect(await store.resolve(link, as: asha).value?.caseChanged == true)
        // Never another case's record, never a missing case.
        let wrong = CaseDeepLink(caseID: other.id, kind: link.kind, recordID: link.recordID, itemID: link.itemID, caseRevision: 1)
        #expect(await store.resolve(wrong, as: asha).unavailable?.reason == .recordMissing)
        let gone = CaseDeepLink(caseID: UUID(), kind: .request, recordID: ids[0], caseRevision: 1)
        #expect(await store.resolve(gone, as: asha).unavailable?.reason == .caseMissing)
        #expect(await store.board(UUID(), as: asha).unavailable?.reason == .caseMissing)

        // Identity: a suggestion until a person with review rights decides.
        let a = try #require(await store.addPerson("Asha Rao", description: "treasurer", to: c.id, as: asha).value)
        let b = try #require(await store.addPerson("RAO, asha", description: "signatory on the debit", to: c.id, as: asha).value)
        #expect(await store.board(c.id, as: asha, now: now).value?.possibleSamePeople == [[a, b]])
        #expect(await store.grantRole(.viewer, to: "Mina", in: c.id, as: asha).value != nil)
        #expect(await store.decideIdentity(a, b, same: true, basis: "x", in: c.id, as: mina).unavailable?.reason == .notPermitted)
        #expect(await store.decideIdentity(a, b, same: true, basis: "Same signature and employee number on both", in: c.id, as: asha).value != nil)
        #expect(await store.board(c.id, as: asha, now: now).value?.possibleSamePeople.isEmpty == true)
    }

    @Test("S5 pass (inv.contradiction-gap, inv.findings): two contradictory statements linked to their passages, an enquiry assigned to a member, revisited when a correction arrives with both versions kept; a finding linked to exact passages approved only by another person with review rights; roles granted on the phone decide every step; work-product states; the last owner stays")
    func contradictionAndFindings() async throws {
        let (store, root, _) = try await SliceFixture.store("s5"); defer { try? FileManager.default.removeItem(at: root) }
        let dir = try CaseStoreFixture.root("s5-in"); defer { try? FileManager.default.removeItem(at: dir) }
        let c = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        #expect(await store.grantRole(.reviewer, to: "Ravi", in: c.id, as: asha).value != nil)
        #expect(await store.grantRole(.viewer, to: "Mina", in: c.id, as: asha).value != nil)
        #expect(await store.grantRole(.investigator, to: "Joe", in: c.id, as: asha).value != nil)
        #expect(await store.grantRole(.owner, to: "Mina", in: c.id, as: joe).unavailable?.reason == .notPermitted, "only an administrator grants roles")
        let reader = CaseLocalReader()
        let wa = try #require(try await store.admit(CaseStoreFixture.input(.file, "Statement of the treasurer", parts: [try SliceFixture.text("I paid the supplier once, on 2 March.", dir)]), to: c.id, as: asha).value)
        let wb = try #require(try await store.admit(CaseStoreFixture.input(.file, "Statement of the clerk", parts: [try SliceFixture.text("Two payments left the account in March.", dir)]), to: c.id, as: joe).value)
        for id in [wa.id, wb.id] { _ = await store.readEvidence(id, with: reader, as: joe) }
        let ledger = try #require(try await store.admit(CaseStoreFixture.input(.file, "Ledger extract", parts: [try SliceFixture.text("Ledger: two debits to the supplier in March.", dir)]), to: c.id, as: asha).value)
        _ = await store.readEvidence(ledger.id, with: reader, as: asha)
        let pa = try #require(await store.findPassages("once", in: c.id, as: asha).value?.hits.first)
        let pb = try #require(await store.findPassages("two payments", in: c.id, as: asha).value?.hits.first)
        #expect(pa.locator == .row && pa.start == 1)

        #expect(await store.openConflict("One payment or two?", accountA: pa.id, accountB: pb.id, in: c.id, as: mina).unavailable?.reason == .notPermitted)
        let conflict = try #require(await store.openConflict("One payment or two?", accountA: pa.id, accountB: pb.id, in: c.id, as: joe).value)
        #expect(await store.assignEnquiry("Ask for the bank's debit list", owner: "Stranger", dueAt: nil, conflict: conflict, in: c.id, as: joe).unavailable?.reason == .notPermitted)
        let enquiry = try #require(await store.assignEnquiry("Re-interview the clerk", owner: "Joe", dueAt: Date().addingTimeInterval(86_400), conflict: conflict, in: c.id, as: asha).value)
        #expect(await store.conflicts(in: c.id, as: mina).value?.first?.status == .enquiryOpen, "a viewer reads it")
        // The correction arrives: a new version of the clerk's statement; the contradiction is revisited with both versions.
        _ = await store.reviseSource(wb.id, [.add(try SliceFixture.text("Correction: one payment left the account; the second was reversed.", dir))], reason: "Clerk's corrected statement", as: joe)
        _ = await store.readEvidence(wb.id, with: reader, as: joe)
        let flag = try #require(await store.reviewFlags(in: c.id, as: asha).value?.first)
        #expect(flag.ownerID == conflict && flag.oldText.contains("Two payments") && flag.newText?.contains("reversed") == true)
        #expect(await store.decideConflict(conflict, resolved: true, reasoning: "x", as: joe).unavailable?.reason == .incomplete, "review the change first")
        #expect(await store.closeReviewFlag(flag.id, outcome: "changed", note: "The clerk corrected the count", as: joe).value != nil)
        #expect(await store.completeEnquiry(enquiry, done: true, disposition: "Clerk confirmed one payment and a reversal", as: joe).value != nil)
        #expect(await store.decideConflict(conflict, resolved: true, reasoning: "Corrected statement and bank reversal agree", as: joe).value != nil)
        let resolved = try #require(await store.conflicts(in: c.id, as: asha).value?.first)
        #expect(resolved.status == .resolved && resolved.accounts.count == 2 && resolved.accounts.contains { $0.quote.contains("Two payments") }, "both versions kept")
        #expect(resolved.enquiries.first?.disposition?.contains("reversal") == true)

        // inv.findings: exact passages, a different reviewer approves.
        let pc = try #require(await store.findPassages("reversed", in: c.id, as: asha).value?.hits.first)
        let px = try #require(await store.findPassages("two debits", in: c.id, as: asha).value?.hits.first)
        #expect(await store.draftFinding(question: "Q", text: "T", limits: "", citing: [.init(passageID: pb.id, stance: .contradicts)], in: c.id, as: asha).unavailable?.reason == .recordMissing, "a passage no longer in the newest version is not cited as current")
        #expect(await store.draftFinding(question: "Q", text: "T", limits: "", citing: [], in: c.id, as: ravi).unavailable?.reason == .notPermitted, "a reviewer does not write the work")
        let f = try #require(await store.draftFinding(question: "Was INV-77 paid twice?", text: "Paid once; the second debit was reversed.", limits: "Bank list not yet received.",
                                                      citing: [.init(passageID: pa.id, stance: .supports), .init(passageID: pc.id, stance: .supports)], in: c.id, as: asha).value)
        #expect(await store.findings(in: c.id, as: asha).value?.first?.balance == .onlySupporting)
        #expect(await store.decideFinding(f, approve: true, note: "", as: asha).unavailable?.reason == .notPermitted, "the author cannot approve while another reviewer exists")
        #expect(await store.decideFinding(f, approve: false, note: "", as: ravi).unavailable?.reason == .incomplete, "returning needs a note")
        #expect(await store.decideFinding(f, approve: true, note: "", as: mina).unavailable?.reason == .notPermitted)
        _ = await store.reviseFinding(f, question: "Was INV-77 paid twice?", text: "Paid once; the second debit was reversed.", limits: "Bank list not yet received.",
                                      citing: [.init(passageID: pa.id, stance: .supports), .init(passageID: pc.id, stance: .supports), .init(passageID: px.id, stance: .contradicts)], as: asha)
        #expect(await store.decideFinding(f, approve: true, note: "Checked both statements", as: ravi).value != nil)
        let approved = try #require(await store.finding(f, as: mina).value)
        #expect(approved.status == .approved && approved.revision == 2 && approved.balance == .contraryConsidered && approved.citations.count == 3)
        _ = await store.reviseFinding(f, question: approved.question, text: approved.text + " Confirmed by the clerk.", limits: approved.limits,
                                      citing: [.init(passageID: pc.id, stance: .supports), .init(passageID: px.id, stance: .contradicts)], as: asha)
        #expect(await store.finding(f, as: asha).value?.status == .draft, "a new revision needs a new decision")
        #expect(await store.finding(f, revision: 2, as: asha).value?.status == .approved, "the approved revision stays as it was")

        // Work-product states (the Mac's completion rule).
        #expect(await store.setWorkProduct("inv.contradiction-gap.RPT", .draft, note: "", in: c.id, as: joe).value != nil)
        #expect(await store.setWorkProduct("inv.contradiction-gap.RPT", .reviewed, note: "", in: c.id, as: joe).unavailable?.reason == .notPermitted)
        #expect(await store.setWorkProduct("inv.contradiction-gap.RPT", .reviewed, note: "Both accounts linked; enquiry disposed", in: c.id, as: ravi).value != nil)
        #expect(await store.workProducts(in: c.id, as: mina).value?.first?.state == .reviewed)
        #expect(await store.workProducts(in: c.id, history: true, as: mina).value?.map(\.state) == [.draft, .reviewed])
        // The last owner stays; a revoked role ends access.
        #expect(await store.revokeRole(.owner, from: "Asha", in: c.id, as: asha).unavailable?.reason == .notPermitted)
        #expect(await store.revokeRole(.viewer, from: "Mina", in: c.id, as: asha).value != nil)
        #expect(await store.findings(in: c.id, as: mina).unavailable?.reason == .notPermitted)
        #expect(await store.members(of: c.id, as: asha).value?.contains(CaseMember(name: "Ravi", role: .reviewer)) == true)
    }

    @Test("inv.case-intake / inv.evidence-custody / inv.closure: work-product states per job; custody handed over between people with purpose, the holder known after a restart; a closed case refuses work and material, keeps its reason, unresolved items, recipient and conditions, reopens only by an administrator with a reason, and the saved stage survives a relaunch")
    func closureCustodyIntake() async throws {
        let (store0, root, keyring) = try await SliceFixture.store("close"); defer { try? FileManager.default.removeItem(at: root) }
        var store = store0
        let dir = try CaseStoreFixture.root("close-in"); defer { try? FileManager.default.removeItem(at: dir) }
        let c = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        _ = await store.grantRole(.investigator, to: "Joe", in: c.id, as: asha)
        for s in [CaseWorkProductState.readyToPrepare, .draft] { #expect(await store.setWorkProduct("inv.case-intake.IMP", s, note: "", in: c.id, as: joe).value != nil) }
        #expect(await store.setWorkProduct("inv.case-intake.IMP", .reviewed, note: "Scope agreed with the audit committee", in: c.id, as: asha).value != nil)
        let item = try #require(try await store.admit(CaseStoreFixture.input(.file, "Invoice INV-77 (copy 1)", parts: [try SliceFixture.text("INV-77 EUR 600,000.00", dir)]), to: c.id, as: asha).value)
        #expect(await store.handOver(item.id, to: "Stranger", purpose: "x", as: asha).unavailable?.reason == .notPermitted)
        #expect(await store.handOver(item.id, to: "Joe", purpose: "", as: asha).unavailable?.reason == .incomplete)
        let h = try #require(await store.handOver(item.id, to: "Joe", purpose: "Comparison with the ledger", as: asha).value)
        #expect(h.from == "Asha" && h.holder == "Joe" && !h.timeZone.isEmpty)
        _ = await store.setWorkProduct("inv.evidence-custody.PRS", .draft, note: "", in: c.id, as: joe)
        _ = await store.createRequest("Bank statement", items: ["Page 2 of 3"], recipient: "Harbour Bank", owner: "Joe", dueAt: nil, in: c.id, as: joe)

        #expect(await store.closeCase(c.id, reason: "", recipient: "Audit committee", reopenConditions: "", as: asha).unavailable?.reason == .incomplete)
        #expect(await store.closeCase(c.id, reason: "x", recipient: "", reopenConditions: "", as: joe).unavailable?.reason == .notPermitted)
        let closed = try #require(await store.closeCase(c.id, reason: "Referred to the auditors", recipient: "Audit committee",
                                                        reopenConditions: "The bank's page 2 arrives", alsoUnresolved: ["Supplier not interviewed"], as: asha).value)
        #expect(closed.unresolved.contains("request: Bank statement") && closed.unresolved.contains("Supplier not interviewed"))
        #expect(await store.addTask("x", to: c.id, as: joe).unavailable?.reason == .caseClosed)
        #expect(try await store.admit(CaseStoreFixture.input(.file, "late", parts: [try SliceFixture.text("late", dir)]), to: c.id, as: asha).unavailable?.reason == .caseClosed)
        #expect(await store.handOver(item.id, to: "Asha", purpose: "back", as: joe).unavailable?.reason == .caseClosed)
        #expect(await store.board(c.id, as: asha).value?.next.kind == CaseNextAction.Kind.none, "a closed case can still be read")

        // Relaunch: the case is still closed; the holder and the handover are kept.
        await store.close()
        store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        #expect(await store.stageHistory(of: c.id, as: joe).value?.last?.closed == true)
        let holders = try #require(await store.holders(of: item.id, as: joe).value)
        #expect(holders.current == "Joe" && holders.history.first?.purpose == "Comparison with the ledger")
        #expect(await store.evidence(item.id, as: joe).value?.custody.map(\.action) == ["received", "handedOver"])
        #expect(await store.reopenCase(c.id, reason: "x", as: joe).unavailable?.reason == .notPermitted)
        #expect(await store.reopenCase(c.id, reason: "Page 2 arrived", as: asha).value?.closed == false)
        #expect(await store.addTask("Read page 2", to: c.id, as: joe).value != nil)
        let history = try #require(await store.stageHistory(of: c.id, as: asha).value)
        #expect(history.map(\.closed) == [true, false] && history[0].reopenConditions == "The bank's page 2 arrives")
        #expect(await store.workProducts(in: c.id, as: asha).value?.first { $0.jobID == "inv.case-intake.IMP" }?.state == .reviewed)
        let db = try #require(await store.database)
        #expect(throws: (any Error).self) { try db.exec("DELETE FROM case_stages;") }
        #expect(throws: (any Error).self) { try db.exec("UPDATE custody_holders SET holder = 'x';") }
    }

    @Test("S6 pass: review is separate from issue; a recipient outside the case, an unapproved finding and withheld words are shown first; the issued PDF has page x of y, the references with their digests and no withheld word; its receipt covers the actual bytes; a failed export leaves no receipt; a reissue keeps the earlier copy; a tampered copy fails the check")
    func produceReport() async throws {
        let (store, root, _) = try await SliceFixture.store("s6"); defer { try? FileManager.default.removeItem(at: root) }
        let dir = try CaseStoreFixture.root("s6-in"); defer { try? FileManager.default.removeItem(at: dir) }
        let c = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        _ = await store.grantRole(.reviewer, to: "Ravi", in: c.id, as: asha)
        _ = await store.grantRole(.viewer, to: "Mina", in: c.id, as: asha)
        let longText = (1...90).map { "Line \($0): the debit of EUR 600,000.00 on 2 March was made by Asha Rao from account 4410." }.joined(separator: "\n")
        let doc = try #require(try await store.admit(CaseStoreFixture.input(.file, "Bank debit advice", parts: [try SliceFixture.text(longText, dir)]), to: c.id, as: asha).value)
        _ = await store.readEvidence(doc.id, with: CaseLocalReader(), as: asha)
        let hits = try #require(await store.findPassages("account 4410", in: c.id, as: asha).value?.hits)
        let f = try #require(await store.draftFinding(question: "Who made the debit?", text: "Asha Rao made the debit from account 4410.", limits: "One advice only.",
                                                      citing: Array(hits.prefix(40)).map { .init(passageID: $0.id, stance: .supports) }, in: c.id, as: asha).value)
        var draft = CaseReportDraft(recipient: "Press office", language: "en", findingIDs: [f], exhibitIDs: [doc.id], redactions: ["Asha Rao", "account 4410"])
        let first = try #require(await store.previewReport(draft, in: c.id, as: asha).value)
        #expect(first.problems.contains(.recipientNotInCase("Press office")) && first.problems.contains(.findingNotApproved(f)))
        #expect(!first.withheld.isEmpty && first.withheld.allSatisfy { ["Asha Rao", "account 4410"].contains($0.term) }, "withheld material shown before issue")
        #expect(await store.issueReport(draft, in: c.id, as: asha).unavailable?.reason == .incomplete)
        draft.recipient = "Audit committee"
        _ = await store.decideFinding(f, approve: true, note: "", as: ravi)
        #expect(await store.issueReport(draft, in: c.id, as: mina).unavailable?.reason == .notPermitted)

        // A failed export: recorded as failed, no receipt, no file.
        let failed = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.reportWrite)) { await store.issueReport(draft, in: c.id, as: asha) }
        #expect(failed.unavailable?.reason == .interrupted)
        let afterFail = try #require(await store.reportIssues(in: c.id, as: asha).value)
        #expect(afterFail.count == 1 && !afterFail[0].issued && afterFail[0].receipt == nil && afterFail[0].sha256 == nil)

        let v1 = try #require(await store.issueReport(draft, in: c.id, as: asha).value)
        #expect(v1.issued && v1.version == 1 && v1.receipt?.isIntact == true && (v1.pageCount ?? 0) >= 2 && v1.references.count == 40)
        let out = dir.appendingPathComponent("report-v1.pdf")
        let check = try #require(await store.exportIssued(v1.id, to: out, as: asha).value)
        #expect(check.passed, "pagination, references, withheld words absent, bytes = receipt")
        // Outside the app: the file alone.
        let pdf = try #require(PDFDocument(url: out))
        let text = (0..<pdf.pageCount).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
        #expect(pdf.pageCount == v1.pageCount && text.contains("Page 1 of \(pdf.pageCount)") && text.contains("Page \(pdf.pageCount) of \(pdf.pageCount)"))
        #expect(!text.contains("Asha Rao") && !text.contains("account 4410") && text.contains("[withheld]") && text.contains("[R1]"))
        #expect(try Data(contentsOf: out).range(of: Data("Asha Rao".utf8)) == nil, "the withheld words are not in the bytes")
        // A tampered copy fails; the receipt's digest covers its record.
        var bytes = try Data(contentsOf: out); bytes.append(0x20)
        let tampered = dir.appendingPathComponent("tampered.pdf"); try bytes.write(to: tampered)
        #expect(await store.checkIssued(v1.id, file: tampered, as: mina).value?.bytesMatchReceipt == false)
        var forged = try #require(v1.receipt); forged = CaseReportReceipt(issueID: forged.issueID, caseID: forged.caseID, version: 9, recipient: forged.recipient,
            language: forged.language, template: forged.template, sha256: forged.sha256, byteSize: forged.byteSize, pageCount: forged.pageCount,
            redactionDigests: forged.redactionDigests, findings: forged.findings, references: forged.references, supersedes: nil, issuedBy: forged.issuedBy,
            issuedAt: forged.issuedAt, digest: forged.digest)
        #expect(!forged.isIntact)
        #expect(!(v1.receipt?.redactionDigests.joined().contains("Asha") ?? true))

        // Reissue in another output language: a new version; the first copy is unchanged and still checks.
        draft.language = "de"
        let v2 = try #require(await store.issueReport(draft, in: c.id, as: asha).value)
        #expect(v2.version == 2 && v2.supersedes == v1.id && v2.language == "de")
        #expect(await store.exportIssued(v1.id, to: dir.appendingPathComponent("again.pdf"), as: asha).value?.passed == true)
        #expect(try Data(contentsOf: dir.appendingPathComponent("again.pdf")) == Data(contentsOf: out))
        let db = try #require(await store.database)
        #expect(throws: (any Error).self) { try db.exec("UPDATE report_issues SET recipient = 'x';") }
    }

    @Test("§8 worked standalone test: duplicate invoice, one bank debit, a statement missing page 2 → the second payment is unconfirmed; the matching debit opens; the gap is named and a request prepared; offline after a relaunch the page is added; the revised conclusion is compared with the previous one; a reversal is checked before a second debit counts as a second settlement; the arithmetic is exact; a person approves; the PDF's references verify; a new version keeps the earlier record")
    func workedStandaloneTest() async throws {
        let (store0, root, keyring) = try await SliceFixture.store("worked"); defer { try? FileManager.default.removeItem(at: root) }
        var store = store0
        let dir = try CaseStoreFixture.root("worked-in"); defer { try? FileManager.default.removeItem(at: dir) }
        let reader = CaseLocalReader()
        let c = try #require(await store.createCase(SliceFixture.setup(), by: asha).value)
        _ = await store.grantRole(.reviewer, to: "Ravi", in: c.id, as: asha)
        func admit(_ kind: EvidenceKind, _ title: String, _ parts: [String]) async throws -> EvidenceRecord {
            var input = CaseStoreFixture.input(kind, title, parts: try parts.map { try SliceFixture.text($0, dir) })
            if kind == .scan { input.pageCount = parts.count }
            let r = try #require(try await store.admit(input, to: c.id, as: asha).value)
            _ = await store.readEvidence(r.id, with: reader, as: asha)
            return r
        }
        let inv1 = try await admit(.file, "Invoice INV-77 (email)", ["Invoice INV-77 Supplier ABC EUR 600,000.00 due 2026-03-01"])
        let inv2 = try await admit(.file, "Invoice INV-77 (post)", ["Invoice INV-77 Supplier ABC EUR 600,000.00 due 2026-03-01"])
        let debit = try await admit(.file, "Debit advice 2 March", ["2026-03-02 Debit to Supplier ABC ref INV-77 EUR 600,000.00"])
        let statement = try await admit(.scan, "Bank statement March 2026", [
            "Page 1 of 3\nOpening balance 2026-03-01 EUR 1,000,000.00\n2026-03-02 Debit Supplier ABC INV-77 EUR 600,000.00",
            "Page 3 of 3\nClosing balance 2026-03-31 EUR 400,000.00",
        ])
        func passage(_ words: String) async throws -> CasePassageHit { try #require(await store.findPassages(words, in: c.id, as: asha).value?.hits.first) }
        let pDebit = try await passage("Debit to Supplier ABC")
        #expect(pDebit.evidenceID == debit.id, "the matching debit opens")
        _ = await store.addChronology("2026-02-20", "Invoice INV-77 (email copy)", kind: .invoice, amount: "EUR 600,000.00", reference: "INV-77",
                                      citing: [.init(passageID: try await passage("Invoice INV-77").id, stance: .supports)], to: c.id, as: asha)
        let inv2Passage = try #require(await store.findPassages("Invoice INV-77", in: c.id, as: asha).value?.hits.first { $0.evidenceID == inv2.id })
        _ = await store.addChronology("2026-02-24", "Invoice INV-77 (posted copy)", kind: .invoice, amount: "EUR 600,000.00", reference: "INV-77",
                                      citing: [.init(passageID: inv2Passage.id, stance: .supports)], to: c.id, as: asha)
        _ = await store.addChronology("2026-03-02", "Debit to Supplier ABC", kind: .payment, amount: "EUR 600,000.00", reference: "INV-77",
                                      citing: [.init(passageID: pDebit.id, stance: .supports)], to: c.id, as: asha)
        #expect(await store.addChronology("2026-03-02", "x", amount: "1,085", to: c.id, as: asha).unavailable?.reason == .incomplete, "no currency, no amount")
        #expect(inv1.id != inv2.id)

        let before = try #require(await store.board(c.id, as: asha).value)
        let s1 = try #require(before.settlement.first)
        #expect(s1.invoiceCopies == 2 && s1.debits == 1 && s1.conclusion == .secondPaymentUnconfirmed, "a duplicate invoice is not a duplicate payment")
        #expect(before.pageGaps == [CasePageGap(evidenceID: statement.id, title: "Bank statement March 2026", page: 2, of: 3)], "the coverage gap")
        #expect(before.missingProof.contains("Bank statement March 2026: page 2 of 3 is not in the case"))
        let request = try #require(await store.createRequest("Bank statement March 2026", items: ["Statement page 2 of 3"], recipient: "Harbour Bank",
                                                             owner: "Asha", dueAt: Date().addingTimeInterval(7 * 86_400), in: c.id, as: asha).value)
        #expect(request.letter.contains("Statement page 2 of 3"))
        let f = try #require(await store.draftFinding(
            question: "Was INV-77 paid twice?", text: "One payment of EUR 600,000.00 is confirmed (2 March). A second payment is unconfirmed: page 2 of the March statement is missing.",
            limits: "Statement page 2 of 3 not received.", citing: [.init(passageID: pDebit.id, stance: .supports),
                                                                    .init(passageID: try await passage("Closing balance").id, stance: .context)],
            in: c.id, as: asha).value)

        // Offline, after a relaunch: the missing page arrives and is added in its place.
        await store.close()
        store = CaseStore(root: root, keyring: keyring)
        #expect(await store.open() == .ready)
        let page2 = try SliceFixture.text("Page 2 of 3\n2026-03-05 Debit Supplier ABC INV-77 EUR 600,000.00\n2026-03-06 Credit reversal Supplier ABC INV-77 EUR 600,000.00", dir)
        let revised = try #require(await store.reviseSource(statement.id, [.keep(part: 1), .add(page2), .keep(part: 2)], reason: "Bank sent page 2", as: asha).value)
        #expect(revised.version == 2 && revised.flagged.isEmpty, "pages 1 and 3 are unchanged: nothing that cites them needs review")
        _ = await store.readEvidence(statement.id, with: reader, as: asha)
        _ = await store.recordRequestItemReceived(request.id, item: request.items[0].id, evidence: statement.id, as: asha)
        _ = await store.closeRequest(request.id, fulfilled: true, note: "Page 2 received", as: asha)
        let p2debit = try await passage("2026-03-05 Debit")
        let p2credit = try await passage("Credit reversal")
        #expect(p2debit.part == 2 && p2credit.part == 2 && p2debit.version == 2)
        _ = await store.addChronology("2026-03-05", "Second debit to Supplier ABC", kind: .payment, amount: "EUR 600,000.00", reference: "INV-77",
                                      citing: [.init(passageID: p2debit.id, stance: .supports)], to: c.id, as: asha)
        // The credit's purpose is unresolved until established: unclassified first.
        let credit = try #require(await store.addChronology("2026-03-06", "Credit from Supplier ABC", kind: .unclassified, amount: "EUR 600,000.00", reference: "INV-77",
                                                            citing: [.init(passageID: p2credit.id, stance: .supports)], to: c.id, as: asha).value)
        #expect(await store.board(c.id, as: asha).value?.settlement.first?.conclusion == .creditUnresolved, "a second debit is not counted before the credit is classified")
        _ = await store.addChronology("2026-03-06", "Reversal of the second debit (bank's narrative: credit reversal)", kind: .reversal, amount: "EUR 600,000.00",
                                      reference: "INV-77", citing: [.init(passageID: p2credit.id, stance: .supports)], to: c.id, as: asha)
        let after = try #require(await store.board(c.id, as: asha).value)
        let s2 = try #require(after.settlement.first)
        // 3D kit §6.2 (shared resolver): the bank's line says "Credit reversal … INV-77" but names no original transaction, so it
        // reverses neither debit as far as the evidence goes — the credit stays unresolved and no "settled once" is drawn.
        #expect(after.pageGaps.isEmpty && s2.debits == 2 && s2.reversals == 0 && s2.unclassifiedCredits == 1 && s2.conclusion == .creditUnresolved)
        #expect(credit != UUID())
        // Exact arithmetic, independent of AI: opening 1,000,000.00 − 600,000.00 − 600,000.00 + 600,000.00 = stated closing 400,000.00.
        func d(_ s: String) throws -> Decimal { try #require(FAMoney.value(of: s, currency: "EUR")) }
        #expect(CaseSettlementCheck.difference(opening: try d("1,000,000.00"), movements: [-(try d("600,000.00")), -(try d("600,000.00")), try d("600,000.00")],
                                               statedClosing: try d("400,000.00")) == 0)
        // §7's example: a €600,000 outflow followed by a €500,000 credit leaves €100,000 against the same opening balance.
        #expect(CaseSettlementCheck.difference(opening: 0, movements: [-(try d("600,000.00")), try d("500,000.00")], statedClosing: 0) == 100_000)

        // Compare the revised conclusion with the previous one, then a person approves.
        let r2 = try #require(await store.reviseFinding(f, question: "Was INV-77 paid twice?",
            text: "Paid once. A second debit of EUR 600,000.00 on 5 March was reversed on 6 March; the posted invoice is a copy of the emailed one.",
            limits: "The supplier's account of the reversal is not yet obtained.",
            citing: [.init(passageID: pDebit.id, stance: .supports), .init(passageID: p2credit.id, stance: .supports), .init(passageID: p2debit.id, stance: .contradicts)],
            as: asha).value)
        let previous = try #require(await store.finding(f, revision: 1, as: asha).value)
        let current = try #require(await store.finding(f, as: asha).value)
        #expect(r2 == 2 && previous.text.contains("unconfirmed") && current.text.contains("reversed") && current.balance == .contraryConsidered)
        #expect(await store.decideFinding(f, approve: true, note: "Statement complete; reversal on the bank's page 2", as: ravi).value != nil)
        // The focused map around the finding: the finding and the sources it cites (the phone's one step).
        let mapped = try #require(await store.board(c.id, as: asha).value).map.local(around: f, depth: 1)
        #expect(Set(mapped.nodes.map(\.id)).isSuperset(of: [f, statement.id, debit.id]) && mapped.nodes.allSatisfy { $0.id == f || $0.kind == .evidence })

        // Issue, verify, issue again: the earlier record and copy stay.
        let draft = CaseReportDraft(recipient: "Audit committee", language: "en", findingIDs: [f], exhibitIDs: [statement.id, debit.id])
        let v1 = try #require(await store.issueReport(draft, in: c.id, as: asha).value)
        let file = dir.appendingPathComponent("worked-v1.pdf")
        #expect(await store.exportIssued(v1.id, to: file, as: asha).value?.passed == true)
        #expect(v1.references.contains { $0.evidenceID == statement.id && $0.version == 2 && $0.part == 2 }, "the reference names the page in its version")
        let v2 = try #require(await store.issueReport(draft, in: c.id, as: asha).value)
        let issues = try #require(await store.reportIssues(in: c.id, as: asha).value)
        #expect(issues.map(\.version) == [1, 2] && v2.supersedes == v1.id && issues[0].sha256 == v1.sha256)
        #expect(await store.checkIssued(v1.id, file: file, as: asha).value?.passed == true)
    }
}
#endif
