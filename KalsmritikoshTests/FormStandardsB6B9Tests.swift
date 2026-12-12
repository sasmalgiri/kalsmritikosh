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
}
