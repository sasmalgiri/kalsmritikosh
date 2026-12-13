//
//  FormStandardsB6B9Tests.swift
//  KalsmritikoshTests
//
//  Owner instructions 2026-12-12, Form Standards Gap Audit §B items 6–9: for each persona, the audit's Test as a
//  regression test (each first confirmed failing on 924c19a6).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Form standards §B6–B9 — what each recipient needs", .serialized)
struct FormStandardsB6B9Tests {

    static func repo(_ path: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(path)
    }

    // MARK: B6 Journalist

    static func approve(_ s: inout FactCheckStory, _ why: String) {
        s.record(PersonaDecision(kind: .approved, decidedBy: "Editor Rita", recordedBy: "Editor Rita", reason: why))
    }

    @Test("B6: a late reply reverses one claim — reopened, prior publication history kept, a corrected story and a public notice issued, linked to the exact revision; permissions kept apart; attribution as the editor places it; body, title, file name, attachments and metadata checked for protected identities")
    func b6() throws {
        let src = try String(contentsOf: Self.repo("Kalsmritikosh/UI/PersonaSliceViews.swift"), encoding: .utf8)
        #expect(src.contains("\"jrn.correction\""), "a corrections document is offered")
        let conf = StorySource(identity: "Jane Roe", publicAttribution: "a former finance officer", permission: .confidential)
        let rec = StorySource(identity: "City Treasurer", publicAttribution: "City Treasurer", permission: .onRecord)
        let c1 = StoryClaim(wording: "The contract was signed on 3 May", status: .verified, sourceIDs: [rec.id])
        let c2 = StoryClaim(wording: "The bidder was paid twice", status: .verified, sourceIDs: [conf.id])
        let p1 = StoryParagraph(text: "The contract was signed on 3 May, records show.", claimIDs: [c1.id])
        let p2 = StoryParagraph(text: "The bidder was paid twice for the same work.", claimIDs: [c2.id])
        var story = FactCheckStory(caseID: UUID(), title: "Council contracts", paragraphs: [p1, p2], claims: [c1, c2], sources: [conf, rec])
        // Three separate permissions.
        var perms = StoryPermissions()
        perms.identityKnownTo[conf.id] = ["Editor Rita"]
        perms.publishable[p1.id] = StoryGrant(grantedBy: "Editor Rita", basis: "Legal read")
        story.permissions = perms
        Self.approve(&story, "Ready")
        #expect(throws: PersonaWorkError.self) { _ = try story.publicCopy() }   // paragraph 2 and the attribution not cleared
        #expect(story.openItems.contains("Paragraph 2 is not cleared for publication"))
        story.permissions?.publishable[p2.id] = StoryGrant(grantedBy: "Editor Rita", basis: "Legal read")
        #expect(story.permissionGaps == ["The attribution “a former finance officer” is not cleared"])
        story.permissions?.attribution[conf.id] = StoryGrant(grantedBy: "Editor Rita", basis: "Source agreed the wording")
        // The editor's phrasing and placement.
        var style = StoryAttributionStyle(); style.placement = .endOfStory; style.phrasing[conf.id] = "said a person who worked in the finance office"
        story.attributionStyle = style
        story.attachments = [StoryAttachment(filename: "invoice-scan.jpg", caption: "The second invoice", metadata: ["Author": "Newsroom"])]
        let first = try story.publicCopy()
        #expect(first.contains("## Sources\n\n1. According to City Treasurer\n2. said a person who worked in the finance office"))
        #expect(!first.contains("Jane Roe") && story.internalMemo().contains("Jane Roe · Confidential source — identity protected · identity known to Editor Rita"))
        try story.recordPublication(outlet: "Harbour Post", location: "https://harbourpost.example/council-contracts", publishedAt: "2026-12-01 07:00",
                                    channels: ["web", "newsletter"], by: "Editor Rita")
        let rev1 = try #require(story.publicationHistory.first)
        #expect(rev1.revision == 1 && rev1.text == first)
        // A late reply reverses claim 2.
        story.replies.append(StoryReply(from: "Bidder's lawyer", verbatim: "The second payment was returned on 4 June.", claimIDs: [c2.id], receivedOn: "2026-12-02"))
        try story.setStatus(claim: c2.id, .disputed)
        // Correcting needs a reopened story and the outlet's policy.
        #expect(throws: PersonaWorkError.self) {
            try story.addCorrection(.correction, publication: rev1.id, claim: c2.id, original: "The bidder was paid twice", corrected: "x", grounds: "g",
                                    approvedBy: "Editor Rita", correctedAt: "t", channels: ["web"], by: "Editor Rita")
        }
        try story.reopen(reason: "Late reply reverses the double-payment claim", by: "Editor Rita")
        #expect(!story.isApproved && story.publicationHistory.count == 1, "reopening keeps the publication history")
        #expect(throws: PersonaWorkError.self) {
            try story.addCorrection(.correction, publication: rev1.id, claim: c2.id, original: "The bidder was paid twice", corrected: "x", grounds: "g",
                                    approvedBy: "Editor Rita", correctedAt: "t", channels: ["web"], by: "Editor Rita")
        }
        story.outletPolicy = StoryOutletPolicy(name: "Harbour Post corrections policy", version: "2025-1", kinds: [.correction, .clarification])
        #expect(throws: PersonaWorkError.self) {   // the outlet does not use withdrawals
            try story.addCorrection(.withdrawal, publication: rev1.id, claim: nil, original: "The bidder was paid twice", corrected: nil, grounds: "g",
                                    approvedBy: "Editor Rita", correctedAt: "t", channels: ["web"], by: "Editor Rita")
        }
        #expect(throws: PersonaWorkError.self) {   // wording not in that revision
            try story.addCorrection(.correction, publication: rev1.id, claim: c2.id, original: "never published words", corrected: "x", grounds: "g",
                                    approvedBy: "Editor Rita", correctedAt: "t", channels: ["web"], by: "Editor Rita")
        }
        try story.addCorrection(.correction, publication: rev1.id, claim: c2.id, original: "The bidder was paid twice",
                                corrected: "The bidder was paid twice, and the second payment was returned", grounds: "Bank record supplied with the bidder's reply",
                                approvedBy: "Editor Rita", correctedAt: "2026-12-03 09:30", channels: ["web", "newsletter"], by: "Desk Sam")
        Self.approve(&story, "Corrected")
        let corrected = try story.publicCopy()
        #expect(corrected.contains("the second payment was returned for the same work") && corrected.contains("_Correction, 2026-12-03 09:30: It said “The bidder was paid twice”"))
        try story.recordPublication(outlet: "Harbour Post", location: "https://harbourpost.example/council-contracts", publishedAt: "2026-12-03 09:35",
                                    channels: ["web"], by: "Editor Rita")
        #expect(story.publicationHistory.count == 2 && story.publicationHistory[0].text == first && story.publicationHistory[0].sha256 != story.publicationHistory[1].sha256)
        let notice = try story.correctionNotice()
        for words in ["# Corrections and clarifications — Council contracts", "Under the outlet's policy: Harbour Post corrections policy (version 2025-1).",
                      "## Correction — 2026-12-03 09:30", "Of: Harbour Post, https://harbourpost.example/council-contracts, published 2026-12-01 07:00 (revision 1)",
                      "It said: “The bidder was paid twice”", "It now says: “The bidder was paid twice, and the second payment was returned”",
                      "Grounds: Bank record supplied", "Approved by the editor: Editor Rita", "Channels: web, newsletter"] {
            #expect(notice.contains(words), "the notice holds “\(words)”")
        }
        #expect(story.publicationRecord().contains("Correction (of revision 1)"))
        // The whole package is checked for protected identities.
        #expect(story.packageLeaks(body: corrected, filename: "Council contracts.pdf", metadata: ["Title": "Council contracts", "Author": "Newsroom"]).isEmpty)
        #expect(story.packageLeaks(body: corrected, filename: "Jane Roe interview.pdf", metadata: [:]) == ["file name"])
        #expect(story.packageLeaks(body: corrected, filename: nil, metadata: ["Author": "jane roe"]) == ["metadata Author"])
        var leaky = story
        leaky.attachments = [StoryAttachment(filename: "scan.jpg", caption: "c", metadata: ["Artist": "Jane Roe"])]
        #expect(leaky.packageLeaks(body: corrected, filename: nil, metadata: [:]) == ["attachment scan.jpg · Artist"])
        #expect(throws: PersonaWorkError.self) { _ = try leaky.publicCopy() }
        leaky = story; leaky.title = "What Jane Roe saw"
        #expect(throws: PersonaWorkError.self) { _ = try leaky.publicCopy() }
        #expect(src.contains("protectedTerms: w.protectedTerms, artifact: \"file name\""), "the issue screen checks the chosen file name")
        // A story saved before §B6 still decodes.
        let old = try JSONEncoder().encode(FactCheckStory(caseID: UUID(), title: "t", paragraphs: [], claims: [], sources: []))
        #expect(try JSONDecoder().decode(FactCheckStory.self, from: old).publications == nil)
    }

    // MARK: B7 Researcher

    @Test("B7: a second researcher locates the folio from the export — structured locator, verbatim text apart from the editor's interventions; a review with a completed flow diagram but missing disclosures still shows its PRISMA 2020 gaps; no PRISMA duty on archival work")
    func b7() throws {
        var r = ArchivalResearch(caseID: UUID(), title: "Consular letters")
        var item = ArchivalItem(repository: "National Archives at College Park", shelfMark: "RG 59", folio: "12r", transcription: "Recd yr lettr of the 3d inst.",
                                uncertain: [], citation: "c", interpretation: "The consul acknowledges the March letter")
        item.locator = ArchivalLocator(collection: "General Records of the Department of State", series: "Despatches from U.S. Consuls in Bombay",
                                       box: "Box 4", folder: "Folder 1898", item: "Despatch no. 57", creator: "U.S. Consul, Bombay", date: "1898-04-03",
                                       digitalLocator: "https://catalog.archives.gov/id/0000000", accessConditions: "Unrestricted; originals by appointment")
        item.interventions = [EditorialIntervention(kind: .expansion, asInSource: "Recd yr lettr", reading: "Received your letter", note: ""),
                              EditorialIntervention(kind: .expansion, asInSource: "3d inst.", reading: "third instant", note: "this month")]
        r.items = [item]
        let md = r.markdown()
        let found = try #require(md.components(separatedBy: "**Where to find it**").last)
        for words in ["Repository: National Archives at College Park", "Collection: General Records of the Department of State",
                      "Series: Despatches from U.S. Consuls in Bombay", "Box: Box 4", "Folder: Folder 1898", "Item: Despatch no. 57", "Folio: 12r",
                      "Creator: U.S. Consul, Bombay", "Date: 1898-04-03", "Digital locator: https://catalog.archives.gov/id/0000000",
                      "Access conditions: Unrestricted"] {
            #expect(found.contains(words), "the export locates the folio: “\(words)”")
        }
        #expect(md.contains("> Recd yr lettr of the 3d inst."), "the transcription stays verbatim")
        #expect(md.contains("Editorial interventions (the editor's, not in the source)") && md.contains("“Recd yr lettr” → [Received your letter]"))
        #expect(!md.contains("Received your letter of"), "an intervention is never written into the transcription")
        r.items[0].interventions?.append(EditorialIntervention(kind: .sic, asInSource: "not there", reading: "x", note: ""))
        #expect(r.openItems.contains("Intervention on “not there” does not match the transcription"))
        // Archival work: no systematic-review obligation.
        #expect(!md.contains("PRISMA") && !ResearchRoute.archival.obligations.contains { $0.lowercased().contains("prisma") })
        // A systematic review with a completed flow diagram but missing support, competing interests and data availability.
        var review = ResearchReview(title: "Remote work", now: Date())
        var a = RSRecord(); a.citation = "A 2021"; a.decision = .included
        var b = RSRecord(); b.citation = "B 2022"; b.decision = .excludedOnTitle
        review.records = [a, b]
        var entries: [String: PRISMAEntry] = [:]
        for i in PRISMA2020.items where !["16a", "25", "26", "27"].contains(i.id) { entries[i.id] = PRISMAEntry(location: "Methods, p.\(i.id)") }
        entries["13e"] = PRISMAEntry(notApplicable: "No meta-analysis")
        review.prismaChecklist = entries
        #expect(PRISMA2020.items.count == 42)
        #expect(review.prismaLocation("16a") != nil, "the completed flow diagram reports item 16a")
        #expect(review.prismaGaps.map(\.id) == ["25", "26", "27"])
        let rmd = ResearchReviewRenderer.markdown(review, generatedAt: Date())
        #expect(rmd.contains("PRISMA 2020 checklist") && rmd.contains("3 applicable item(s) not yet reported:** 25 Support; 26 Competing interests; 27 Availability of data, code and other materials"))
        #expect(rmd.contains("| 13e | Methods: Synthesis methods — heterogeneity | Not applicable — No meta-analysis |") && rmd.contains("| 26 | Other information: Competing interests | NOT REPORTED |"))
        #expect(rmd.contains("BMJ 2021;372:n71") && rmd.contains("Not reviewed by a practitioner"))
    }

    // MARK: B8 Genealogist

    @Test("B8: a new empty case stays a draft; a Hindi negative search is classified by its code, not its words; an unresolved parentage conflict yields a progress report; a final proof holds its conclusion and every citation needed to reconstruct it; the editor, status summary and output read the same gaps")
    func b8() throws {
        let empty = GenealogyProofFile(caseID: UUID(), title: "Rao family", question: "Who were Lakshmi's parents?")
        #expect(empty.outstanding.isEmpty && empty.conflicts.isEmpty)
        #expect(empty.markdown().hasPrefix("# Progress report"), "nothing written yet is not a proof argument")
        #expect(empty.openItems == empty.proofGaps && empty.openItems.contains("No written conclusion"))
        var f = empty
        var hindi = GNSearch(); hindi.date = "2026-11-02"; hindi.repository = "जिला अभिलेखागार, गुंटूर"; hindi.source = "जन्म रजिस्टर 1901–1910"
        hindi.result = "कोई प्रविष्टि नहीं मिली"; hindi.outcome = .negative; hindi.coverage = "1901–1910, सभी गाँव"
        var english = GNSearch(); english.date = "2026-11-03"; english.repository = "Church register"; english.source = "Baptisms 1905"
        english.result = "No luck in the index, but see page 4"
        f.log = [hindi, english]
        let md = f.markdown()
        #expect(md.contains("जन्म रजिस्टर 1901–1910 — no result (कोई प्रविष्टि नहीं मिली) · coverage: 1901–1910, सभी गाँव"), "the negative search in Hindi is a negative search")
        #expect(md.contains("Baptisms 1905 — result not classified (No luck in the index, but see page 4)"), "words starting with “No” are not read as a negative")
        #expect(f.proofGaps.contains("1 search result(s) not classified"))
        f.log[1].outcome = .found
        // A complete work product with an unresolved parentage conflict: a progress report.
        var p = GenealogyProofElements()
        p.researchScope = "All Guntur birth registers 1901–1910 and the 1911 census for the three villages; adequate because Lakshmi's birth (c.1905) falls inside both"
        p.correlation = "The census household and the school admission register agree on the father's name and village; they are independent sources"
        p.conclusion = "Lakshmi was the daughter of Venkata Rao and Seetha of Pedakakani"
        p.assertions = [GenealogyAssertion(statement: "Lakshmi lived with Venkata Rao in 1911", citation: "Census of India 1911, Pedakakani, household 42"),
                        GenealogyAssertion(statement: "Her father is named as Venkata Rao", citation: "School admission register 1912, entry 17")]
        f.proof = p
        f.conflicts = [ParentageConflict(child: "Lakshmi", candidates: ["Venkata Rao", "Ramaiah"], evidence: "A family letter names Ramaiah")]
        #expect(f.markdown().hasPrefix("# Progress report") && f.proofGaps == ["1 unresolved parentage conflict(s)"])
        // Resolved: the proof argument, with the conclusion and every citation.
        f.conflicts[0].resolution = "The letter is a 1960 recollection; the two 1911–12 records are contemporary and independent"
        #expect(f.isProofArgument)
        let proof = f.markdown()
        for words in ["# Proof argument — Rao family", "## Scope and adequacy of the research", "## Material assertions and their citations",
                      "Lakshmi lived with Venkata Rao in 1911 — Census of India 1911, Pedakakani, household 42",
                      "Her father is named as Venkata Rao — School admission register 1912, entry 17", "## Correlation of the evidence",
                      "## Conflicts resolved", "## Conclusion\n\nLakshmi was the daughter of Venkata Rao and Seetha of Pedakakani"] {
            #expect(proof.contains(words), "the proof holds “\(words)”")
        }
        #expect(!proof.contains("still needed"))
        // An uncited assertion takes the heading away again.
        f.proof?.assertions.append(GenealogyAssertion(statement: "Seetha came from Pedakakani", citation: ""))
        #expect(!f.isProofArgument && f.openItems == ["1 material assertion(s) without a citation"])
        // The editor reads the same gaps; nothing parses an English “no ” prefix any more.
        let editor = try String(contentsOf: Self.repo("Kalsmritikosh/UI/PersonaSliceEditors.swift"), encoding: .utf8)
        let routes = try String(contentsOf: Self.repo("Kalsmritikosh/Investigate/PersonaSlices/ResearchRoutes.swift"), encoding: .utf8)
        #expect(!editor.contains("hasPrefix(\"no \")") && !routes.contains("hasPrefix(\"no \")"))
        let forms = try String(contentsOf: Self.repo("Kalsmritikosh/UI/PersonaSliceEditorsForms.swift"), encoding: .utf8)
        #expect(forms.contains("file.proofGaps"))
    }

    // MARK: B9 Individual

    @Test("B9: a refund letter with two selected enclosures, one missing — the missing item is flagged and the final index reconciled; the private tracking record is separate; a portal's closure leaves the unpaid refund outstanding; the family binder carries review date, recipient, emergency contact and pointers to originals; the recipient preview is explicit; unrelated family documents are excluded")
    func b9() async throws {
        let src = try String(contentsOf: Self.repo("Kalsmritikosh/UI/PersonaSliceViews.swift"), encoding: .utf8)
        #expect(src.contains("\"ind.letter\"") && src.contains("\"ind.tracking\"") && src.contains("\"ind.binder\""))
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let receipt = try await CaseFileTestSources.seedPassage(s.f.db, cases: s.f.cases, caseID: s.caseID, name: "receipt.pdf", text: "Kettle, 49.99, 2 Nov 2026")
        var d = PersonalDisputeRecord(caseID: s.caseID, title: "Kettle refund", counterparty: "ShopCo", remedyRequested: "A full refund of GBP 49.99")
        var r1 = HouseholdDocument(name: "Receipt", member: "Asha", linkedToDispute: true); r1.sourceVersionID = receipt.version
        var r2 = HouseholdDocument(name: "Photo of the fault", member: "Asha", linkedToDispute: true); r2.sourceVersionID = UUID()   // not in the case
        var passport = HouseholdDocument(name: "Ravi's passport", member: "Ravi", linkedToDispute: false)
        passport.inBinder = true; passport.originalLocation = "Fire safe, top shelf"
        var will = HouseholdDocument(name: "Mother's will", member: "Meena", linkedToDispute: false); will.inBinder = false
        d.documents = [r1, r2, passport, will]
        #expect(throws: PersonaWorkError.self) { try d.enclose(passport.id) }   // an unrelated family document is never enclosed
        try d.enclose(r1.id); try d.enclose(r2.id)
        var l = d.letter ?? ComplaintLetter()
        l.senderName = "Asha Rao"; l.senderContact = "12 Hill Road, Leeds · asha@example.com"; l.recipientName = "ShopCo Customer Relations"
        l.recipientAddress = "1 Market St, Leeds"; l.date = "2026-12-01"; l.reference = "Order 77812"; l.product = "Kettle KX-2"
        l.purchaseDate = "2026-11-02"; l.amount = "GBP 49.99"; l.issue = "The kettle stopped heating after three days."; l.replyBy = "2026-12-15"
        d.letter = l
        #expect(throws: PersonaWorkError.self) { _ = try d.readyToSendLetter() }   // enclosures not yet checked
        d = try await s.store.verifyEnclosures(d, actor: "Asha")
        #expect(d.verifiedEnclosures.count == 1 && d.missingEnclosures.count == 1)
        #expect(d.openItems.contains("Not enclosed: Photo of the fault — not found in the case"))
        let letter = try d.readyToSendLetter()
        for words in ["Asha Rao", "12 Hill Road, Leeds", "2026-12-01", "ShopCo Customer Relations", "Order or policy number:** Order 77812",
                      "Product or service: Kettle KX-2", "Bought on: 2026-11-02", "Amount: GBP 49.99", "The kettle stopped heating",
                      "A full refund of GBP 49.99", "Please reply by 2026-12-15.", "## Enclosures (1)\n1. Receipt"] {
            #expect(letter.contains(words), "the letter holds “\(words)”")
        }
        #expect(!letter.contains("Photo of the fault") && !letter.contains("passport") && !letter.contains("will"))
        let preview = d.recipientPreview()
        #expect(preview.contains("Goes to: ShopCo Customer Relations, 1 Market St, Leeds") && preview.contains("Encloses: Receipt")
                && preview.contains("Not enclosed: Photo of the fault — not found in the case") && preview.contains("2 family document(s) not linked to this matter are left out"))
        // Issued through the frozen path: the verified enclosure is cited at its version in the manifest.
        let (issued, text) = try await s.issue(d, template: "ind.letter") { [d] in (try? d.readyToSendLetter()) ?? "" }
        #expect(text.contains("Enclosures (1)") && !issued.reused)
        let row = try await s.f.db.query("SELECT manifest_json FROM case_document_outputs WHERE id = ?;", [.uuid(issued.outputID)])
        let manifest = try #require(row.first?.string(0).flatMap(CaseOutputManifest.decode))
        #expect(manifest.sourceVersions == [receipt.version.uuidString])
        // The portal closes the case; the refund is still unpaid.
        d.acknowledged(reference: "T-1", replyPromisedBy: "2026-12-10")
        d.externalState = .closedByThem
        d.refund = RefundTracking(currency: "GBP", requested: Decimal(string: "49.99")!, paid: 0)
        #expect(d.openItems.contains("Refund outstanding: GBP 49.99"))
        let tracking = d.trackingRecord()
        #expect(tracking.contains("Private tracking record — not for sending") && tracking.contains("Closed by them") && tracking.contains("Refund outstanding: GBP 49.99"))
        #expect(!letter.contains("not for sending") && !letter.contains("Their status"))
        d.refund?.paid = Decimal(string: "49.99")!
        #expect(d.refundLine == nil)
        // The family binder: its own recipient, review date, emergency contact, pointers to originals; only binder documents.
        #expect(throws: PersonaWorkError.self) { _ = try d.binderDocument() }
        var b = FamilyBinder(); b.intendedRecipient = "Ravi (son)"; b.lastReviewed = "2026-10-01"; b.emergencyContact = "Dr Mehta, 0113 555 0100"
        d.binder = b
        let binder = try d.binderDocument()
        #expect(binder.contains("Family binder — for Ravi (son)") && binder.contains("Last reviewed: 2026-10-01") && binder.contains("Emergency contact: Dr Mehta")
                && binder.contains("Ravi's passport (Ravi) — Fire safe, top shelf"))
        #expect(!binder.contains("Mother's will") && !binder.contains("Receipt"))
    }
}
