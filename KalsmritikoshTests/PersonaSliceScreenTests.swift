//
//  PersonaSliceScreenTests.swift
//  KalsmritikoshTests
//
//  CS5b — the nine persona slices on screen. Pictures of each slice's working screen drawn off-screen with a realistic
//  saved record (as CaseWorkflowRenderTests does: the AppState the app boots on a temporary ledger, the real views in a
//  borderless window that is never shown), attached to the result; the investigator's slice in the case's procedure panel
//  (England and Wales pack: an enquiry from a contradiction, two child actions, a linked request with two expected items,
//  a partial return); the completion line of a slice job read from the slice record (Ready → Needs → Draft → Blocked →
//  Reviewed); and the entry points the screens are reached from.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("CS5b — the nine persona slices on screen", .serialized)
struct PersonaSliceScreenTests {

    static func draw<V: View>(_ name: String, _ view: V, state: AppState, width: CGFloat = 940, height: CGFloat = 1500) async throws -> NSBitmapImageRep {
        try await CaseWorkflowRenderTests.draw(name, view, state: state, width: width, height: height)
    }

    /// Save `work` in the rig's case (and record `decision` on it), then draw its slice screen.
    static func picture<M: PersonaCaseWork>(_ slice: PersonaSlice, _ work: (UUID) -> M, decision: PersonaDecision? = nil,
                                            height: CGFloat = 1500) async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(slice.persona)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        let store = try #require(rig.state.personaWorkStore)
        let m = work(rig.caseID)
        try await store.save(m, actor: "Ada")
        if let decision { _ = try await store.decide(m, decision, actor: "Ada") }
        let sheet = PersonaSliceSheet(caseID: rig.caseID, slice: slice, actorName: "Ada") {}
        let rep = try await draw("slice-\(slice.rawValue)", sheet, state: rig.state, height: height)
        #expect(CaseWorkflowRenderTests.inked(rep) > 3000, "\(slice.rawValue) was drawn")
        await rig.state.shutdown()
    }

    @Test("Lawyer: the review queue, the document's excerpt beside its classification, reason, further-review flag and Save and next; recipients withheld; the attachment's own classification")
    func lawyer() async throws {
        try await Self.picture(.lawyer) { c in
            var email = PrivilegeReviewItem(documentName: "Email 14 March — Asha to Board", preview: "From: Asha. To: Board; R. Mehta. Re: draft settlement. Please see counsel's opinion before Thursday.",
                                            recipients: [PrivilegeRecipient(name: "Board", restricted: false), PrivilegeRecipient(name: "R. Mehta", restricted: true)],
                                            attachments: [PrivilegeAttachment(name: "counsel-opinion.pdf", classification: "in.professional", reason: "Advice from counsel"),
                                                          PrivilegeAttachment(name: "invoice-22.pdf", classification: "none", reason: "")])
            email.sourceVersionID = UUID()
            var r = PrivilegeReview(caseID: c, title: "Harbour v Wells — privilege", scheme: .indiaPilot,
                                    items: [PrivilegeReviewItem(documentName: "Board minutes 2 March", preview: "Minutes of the board meeting."), email,
                                            PrivilegeReviewItem(documentName: "Letter to the auditor", preview: "Dear Sirs, we enclose…")])
            try? r.classifyAndAdvance(classification: "none", reason: "", furtherReview: false, by: "Ben")
            return r
        }
    }

    @Test("HR: two allegations with their own outcomes, the report recipient, a hearing decision recorded by someone else with its evidence of authority, an appeal reviewer, local terms")
    func hr() async throws {
        try await Self.picture(.hr, { c in
            var w = WorkplaceProcessRecord(caseID: c, title: "Night shift complaint", standard: .balanceOfProbabilities,
                                           allegations: [WIAllegationResult(allegation: "Shouted at a colleague on 4 March", response: .responded),
                                                         WIAllegationResult(allegation: "Changed the rota without notice", response: .notYetPut)])
            try? w.decide(allegation: w.allegations[0].id, outcome: .substantiated, reasoning: "Two witnesses agree; the respondent accepts raising his voice")
            w.terms = [WITermBinding(localTerm: "Abmahnung", concept: .writtenWarning, meaningsMatch: true, note: "Same step"),
                       WITermBinding(localTerm: "Disciplinary panel", concept: .decisionMaker, meaningsMatch: false, note: "A panel, not one person")]
            _ = try? w.add(.reportDelivered, person: "Head of HR", recordedBy: "Ben", summary: "Investigation report sent 20 March")
            _ = try? w.add(.hearingDecision, person: "Plant Director", recordedBy: "Ben", authorityEvidence: "Delegation letter 2026-04", summary: "Written warning")
            return w
        }, height: 1700)
    }

    @Test("Forensic accountant: amounts as written with exact values per currency, exception rows (bare dollar, unstated currency, unpaired) with open source, pairing, reversal and currency, totals per currency")
    func forensic() async throws {
        try await Self.picture(.forensic, { c in
            let p1 = FAScheduleLine(date: "2026-03-04", payee: "Northside", amountAsWritten: "₹12,34,567.50", sourceRef: "Bank stmt p.2")
            let p2 = FAScheduleLine(date: "2026-03-05", payee: "Lyon SARL", amountAsWritten: "1.234,56", statedCurrency: "EUR", sourceRef: "Invoice F-9")
            let p3 = FAScheduleLine(date: "2026-03-06", payee: "Unknown", amountAsWritten: "5,000.00", sourceRef: "Ledger row 18")
            let p4 = FAScheduleLine(date: "2026-03-07", payee: "Acme", amountAsWritten: "$900", sourceRef: "Email 7 March")
            let rev = FAScheduleLine(date: "2026-03-08", payee: "Northside", amountAsWritten: "-₹12,34,567.50", sourceRef: "Bank stmt p.3")
            var fa = ForensicScheduleRecord(caseID: c, title: "Supplier payments, March 2026", lines: [p1, p2, p3, p4, rev], expectsPairing: [p2.id])
            try? fa.resolve(lineID: rev.id, reversalOf: p1.id)
            return fa
        }, height: 1300)
    }

    @Test("SIU: the referral's handler, external report, date, scope and response; three kinds of search; an unexplained prior claim as an indicator for review; SIU still open, the claim's own status apart")
    func siu() async throws {
        try await Self.picture(.siu, { c in
            var r = SIUReferralRecord(caseID: c, title: "Water damage claim", claimNumber: "CL-2026-0441",
                                      origin: SIUReferralOrigin(originatingHandler: "Priya Nair (claims)", externalReportSource: "Industry match report MR-77",
                                                                referredOn: "2026-05-02", scope: "Prior losses and repair invoices", response: "Accepted for investigation"),
                                      scheme: .forCountry("IN"), claimStatusAsReported: "Open — reserve held")
            let local = try? r.addSearch(.localRecords, source: "Claims system", date: "2026-05-03", result: "One prior claim CL-2024-0098")
            _ = try? r.addSearch(.suppliedExternalReport, source: "MR-77", date: "2026-05-01", result: "Two matches")
            _ = try? r.addSearch(.authorizedExternalSearch, source: "Bureau database", authority: "Policy condition 14 consent", date: "2026-05-04", result: "No further match")
            if let local { r.priorClaims = [SIUPriorClaim(claimRef: "CL-2024-0098", foundBy: local.id, explanation: nil)] }
            return r
        }, height: 1500)
    }

    @Test("Journalist: a reply word for word, the paragraph it affects with each claim's own state, the story's paragraphs and the sources with how print may name them")
    func journalist() async throws {
        try await Self.picture(.journalist, { c in
            let src = StorySource(identity: "Kavita Rao", publicAttribution: "a former finance employee", permission: .confidential)
            let rec = StorySource(identity: "City Treasurer", publicAttribution: "City Treasurer", permission: .onRecord)
            let c1 = StoryClaim(wording: "The contract was signed before the tender closed.", status: .verified, sourceIDs: [rec.id])
            let c2 = StoryClaim(wording: "The bidder was told the price in advance.", status: .disputed, sourceIDs: [src.id])
            let c3 = StoryClaim(wording: "The mayor attended the dinner.", status: .unverified, sourceIDs: [])
            var s = FactCheckStory(caseID: c, title: "Tender story",
                                   paragraphs: [StoryParagraph(text: "Records show the contract predates the deadline, and a former finance employee says the bidder knew the price.", claimIDs: [c1.id, c2.id]),
                                                StoryParagraph(text: "The mayor's diary is silent about the dinner.", claimIDs: [c3.id])],
                                   claims: [c1, c2, c3], sources: [src, rec])
            s.replies = [StoryReply(from: "Bidder's lawyer", verbatim: "Our client “never received” any price before the tender closed.", claimIDs: [c2.id], receivedOn: "2026-06-01")]
            return s
        }, height: 1600)
    }

    @Test("Researcher: the archival route — repository, shelf mark and folio, the transcription beside the interpretation, an uncertain reading, the citation; the missing folio shown as still open")
    func researcher() async throws {
        try await Self.picture(.researcher, { c in
            var a = ArchivalResearch(caseID: c, title: "Parish letter, 1793")
            a.items = [ArchivalItem(repository: "County Record Office", shelfMark: "DD/X/12", folio: "", transcription: "Recd of Jno Smyth ye sum of xx s. for ye tithe of Michaelmas last.",
                                    uncertain: [UncertainReading(span: "xx s.", alternatives: ["20 s.", "xx (illegible)"], note: "ink faded")],
                                    citation: "County Record Office, DD/X/12", interpretation: "Probably a tithe payment; the sum matches the 1792 assessment.")]
            return a
        }, height: 1200)
    }

    @Test("Genealogist: the research log with a search that found nothing, events as transcribed with jurisdiction and reading, outstanding searches raised from a candidate, an event and a source, an unresolved parentage conflict")
    func genealogist() async throws {
        try await Self.picture(.genealogist, { c in
            var g = GenealogyProofFile(caseID: c, title: "Who were Mary Ann's parents?", question: "Parents of Mary Ann Doyle, born about 1841 in Kingstown")
            var none = GNSearch(); none.date = "2026-02-01"; none.repository = "GRO"; none.source = "Births 1840–42"; none.result = ""; none.outcome = .negative; none.coverage = "index searched 1840–1842, all quarters"
            var hit = GNSearch(); hit.date = "2026-02-03"; hit.repository = "Parish of St Mary"; hit.source = "Baptisms 1841"; hit.result = "Mary Ann, dau. of Patk & Bridget, p.12"; hit.outcome = .found
            g.log = [none, hit]
            let e = GenealogyEvent(kind: "Baptism", person: "Mary Ann", date: TranscribedFact(asWritten: "xiv Mar 1841", historicalJurisdiction: nil, normalized: "1841-03-14"),
                                   place: TranscribedFact(asWritten: "Kingstown", historicalJurisdiction: "Co. Dublin, Ireland (UK of GB & I)", normalized: "Dún Laoghaire"),
                                   source: "Parish register p.12")
            g.events = [e]
            g.outstanding = [OutstandingSearch(linkKind: .candidate, linkedID: "Patrick Doyle", plan: "1851 census"),
                             OutstandingSearch(linkKind: .event, linkedID: e.id.uuidString, plan: "Civil marriage index"),
                             OutstandingSearch(linkKind: .source, linkedID: "Parish register p.12", plan: "Check the bishop's transcript")]
            g.conflicts = [ParentageConflict(child: "Mary Ann", candidates: ["Patrick & Bridget Doyle", "Peter & Brigid Dowling"], evidence: "Baptism vs. 1861 census age")]
            return g
        }, decision: PersonaDecision(kind: .refused, decidedBy: "Ada", recordedBy: "Ada", reason: "Not a proof while the parentage conflict stands"), height: 1800)
    }

    @Test("Individual: what I asked for, what I sent, their reference and promised reply (waiting), their status apart from what actually happened for me, the papers in the packet")
    func individual() async throws {
        try await Self.picture(.individual, { c in
            var d = PersonalDisputeRecord(caseID: c, title: "Refund for the cancelled flight", counterparty: "SkyAir", remedyRequested: "Refund of INR 18,400")
            d.papersSent = [PaperSent(name: "Refund request letter", sentOn: "2026-04-02", via: "airline portal")]
            d.acknowledged(reference: "SR-88231", replyPromisedBy: "2026-04-30")
            d.documents = [HouseholdDocument(name: "Booking confirmation", member: "Me", linkedToDispute: true),
                           HouseholdDocument(name: "Son's school fee receipt", member: "Son", linkedToDispute: false)]
            return d
        }, height: 1300)
    }

    @Test("Investigator: the procedure panel on an England and Wales investigation — an enquiry opened from a contradiction, two child actions, a request linked with two expected items, a partial return waiting for review; the pack's documents with Issue…")
    func investigator() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        let cases = try #require(rig.state.investigationCases)
        let procedures = try #require(rig.state.caseProcedures)
        let analysis = try #require(rig.state.investigationAnalysis)
        let p = ProcedureLoader.pinned(ProcedurePackTests.ew("GB-ENG"), at: Date())
        let inv = try await cases.createCase(workspaceID: rig.workspaceID, title: "Invoice date dispute", context: p, actor: "Ada", at: Date()).id
        defer { PersonaWalkCaseTests.forget(inv) }
        let ledger = try #require(rig.state.database)
        let contradiction = try await CaseFileTestSources.seedContradiction(ledger, cases: InvestigationCaseRepository(database: ledger), caseID: inv)
        let e = try await procedures.openEnquiry(caseID: inv, question: "Which invoice date is right: 3 or 13 March?", whyItMatters: "The witness and the invoice disagree",
                                                 competingAccount: "The clerk says the invoice was issued on 13 March", responsible: "Ada", fromContradiction: contradiction, actor: "Ada")
        let a1 = try await procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain the original invoice and bank statements", purpose: "Trace",
                                                  expectedResult: "The original and two statements", allocateTo: "DC Patel", actor: "Ada")
        _ = try await procedures.raiseAction(caseID: inv, enquiryID: e, title: "Interview the clerk", purpose: "Explain the date", expectedResult: "An account", actor: "Ada")
        let req = try await analysis.createEvidenceRequest(caseID: inv, details: EvidenceRequestDetails(description: "Bank statements, Northbank", custodian: "Northbank",
                                                           items: [EvidenceRequestItemSpec(label: "January 2026"), EvidenceRequestItemSpec(label: "February 2026")]),
                                                           actor: "Ada", at: Date())
        try await procedures.linkRequest(caseID: inv, actionID: a1, requestID: req.id, actor: "Ada")
        _ = try await procedures.returnAction(caseID: inv, actionID: a1, outcome: .partial, summary: "January received; February outstanding", actor: "Ada")
        let reg = try #require(try await procedures.register(caseID: inv).first { $0.id == e })
        #expect(reg.actions.count == 2 && reg.isOpen)
        let panel = CaseProcedurePanel(caseID: inv, done: {}, startingResponsible: "Ada")   // never this Mac's account name
        let rep = try await Self.draw("slice-investigator-procedure-panel", panel, state: rig.state, width: 860, height: 2200)
        #expect(CaseWorkflowRenderTests.inked(rep) > 3000)
        await rig.state.shutdown()
    }

    @Test("A slice job's completion line reads the slice record: Ready → Needs (steps open) → Draft → Blocked (returned) → Reviewed; a schedule's exceptions read as Needs reconciliation; another case's work never counts")
    func completionReadsTheSliceRecord() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let rule = try #require(JobCompletionRules.rule(forJob: PersonalDisputeRecord.jobID))
        func line() async throws -> JobCompletionStatus? {
            let snaps = try await s.store.snapshots(caseID: s.caseID)
            return JobCompletionResolver.resolveSlice(jobID: PersonalDisputeRecord.jobID, caseID: s.caseID, rule: rule, work: snaps[PersonalDisputeRecord.jobID], notApplicable: nil)
        }
        #expect(try await line() == nil, "nothing saved: the job's results decide (Ready to prepare)")
        var d = PersonalDisputeRecord(caseID: s.caseID, title: "Refund", counterparty: "SkyAir", remedyRequested: "Refund of INR 18,400")
        d.acknowledged(reference: "SR-88231", replyPromisedBy: "2026-04-30")
        try await s.store.save(d, actor: "Ben")
        guard case .needs(_, let id, 1, let items)? = try await line() else { Issue.record("expected Needs"); return }
        #expect(id == d.id && items.first?.contains("SR") == false && items.first?.contains("2026-04-30") == true)
        d.externalState = .replied
        try await s.store.save(d, actor: "Ben")
        let afterReply = try await line()
        // (A quick second save is coalesced into the same revision by the studio store; the state is what changes.)
        guard case .draft(_, d.id, _)? = afterReply else { Issue.record("expected Draft: \(String(describing: afterReply))"); return }
        d = try await s.store.decide(d, PersonaDecision(kind: .returnedForRevision, decidedBy: "Rita", recordedBy: "Rita", reason: "Attach the receipt"), actor: "Rita")
        guard case .blocked(_, _, _, let why)? = try await line() else { Issue.record("expected Blocked"); return }
        #expect(why.contains("Attach the receipt"))
        d = try await s.store.decide(d, PersonaDecision(kind: .approved, decidedBy: "Rita", recordedBy: "Rita", reason: "Complete"), actor: "Rita")
        guard case .reviewed(_, _, _, "Rita")? = try await line() else { Issue.record("expected Reviewed by Rita"); return }
        #expect(try await line()?.isFinished == true)
        // Another case's work never counts; a schedule's exceptions are reconciliation.
        let snaps = try await s.store.snapshots(caseID: s.caseID)
        #expect(JobCompletionResolver.resolveSlice(jobID: PersonalDisputeRecord.jobID, caseID: UUID(), rule: rule, work: snaps[PersonalDisputeRecord.jobID], notApplicable: nil) == nil)
        let fa = ForensicScheduleRecord(caseID: s.caseID, title: "Schedule", lines: [FAScheduleLine(date: "2026-03-07", payee: "Acme", amountAsWritten: "$900", sourceRef: "Email")])
        try await s.store.save(fa, actor: "Ben")
        let faRule = try #require(JobCompletionRules.rule(forJob: ForensicScheduleRecord.jobID))
        let faSnap = try await s.store.snapshots(caseID: s.caseID)[ForensicScheduleRecord.jobID]
        guard case .needsReconciliation(_, _, _, let ex)? = JobCompletionResolver.resolveSlice(jobID: ForensicScheduleRecord.jobID, caseID: s.caseID, rule: faRule, work: faSnap, notApplicable: nil) else {
            Issue.record("expected reconciliation"); return
        }
        #expect(ex.count == 1 && ex[0].contains("$900"))
        // The investigator's job reads the enquiry opened from a contradiction.
        let enquiry = CaseEnquiry(id: UUID(), recordID: UUID(), question: "Which date?", whyItMatters: "x", competingAccount: nil, responsible: "Ada", isOpen: true, disposition: nil,
                                  actions: [CaseEnquiryAction(id: UUID(), title: "Obtain", assignee: nil, stage: .returned, isOpen: true, latestOutcome: .partial, latestRevision: 1,
                                                              requestIDs: [UUID()], missingItems: ["February 2026"])])
        let inv = try #require(PersonaWorkSnapshot.investigator(caseID: s.caseID, register: [enquiry], fromContradiction: [enquiry.id]))
        let invRule = try #require(JobCompletionRules.rule(forJob: PersonaWorkSnapshot.investigatorJobID))
        guard case .needs(_, _, _, let open)? = JobCompletionResolver.resolveSlice(jobID: PersonaWorkSnapshot.investigatorJobID, caseID: s.caseID, rule: invRule, work: inv, notApplicable: nil) else {
            Issue.record("expected the enquiry to need its open action"); return
        }
        #expect(open.contains { $0.contains("February 2026") })
        #expect(PersonaWorkSnapshot.investigator(caseID: s.caseID, register: [enquiry], fromContradiction: []) == nil, "an enquiry not from a contradiction is not this job's product")
    }

    @Test("The screens are reached from where a professional looks: Your outputs, the slice's job card, each studio's header; the procedure panel issues its four documents and asks for the reason to withdraw or reopen")
    func entryPoints() throws {
        func src(_ p: String) throws -> String { try LovableProgramTests.source(p) }
        let caseFile = try src("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(caseFile.contains("PersonaSliceSheet(caseID: model.caseID, slice: slice)") && caseFile.contains("CaseProcedurePanel(caseID: model.caseID)"))
        let jobs = try src("Kalsmritikosh/UI/PersonaJobsView.swift")
        #expect(jobs.contains("PersonaSlice.forJob(job.id)") && jobs.contains("resolveSlice("))
        for f in ["PrivilegeLogStudioView", "WorkplaceStudioView", "ForensicStudioView", "SIUStudioView", "JournalistStudioView"] {
            #expect(try src("Kalsmritikosh/UI/\(f).swift").contains("PersonaSliceLaunchMenu(prior:"), "\(f)")
        }
        #expect(try src("Kalsmritikosh/UI/PersonaStudioShell.swift").contains("PersonaSliceLaunchMenu(prior: .blank(slice))"))
        let panel = try src("Kalsmritikosh/UI/CaseProcedureViews.swift")
        #expect(panel.contains("appState.procedureOutputs") && panel.contains("CaseIssueSheet(request:"))
        #expect(!panel.contains("\"Entered by mistake\"),") && !panel.contains("\"New material\"),"), "no fixed reason is recorded")
        // Every slice and the investigator's job are reachable; each slice has a job with a work-product rule.
        for s in PersonaSlice.allCases {
            #expect(PersonaSlice.forPersona(s.persona) == s && PersonaSlice.forJob(s.jobID) == s)
            if case .workProduct? = JobCompletionRules.rule(forJob: s.jobID) {} else { Issue.record("\(s.jobID) has no work-product rule") }
        }
        #expect(PersonaSlice.forPersona(.investigator) == nil, "the investigator works in the procedure panel")
        // The pack offers its documents: India court-linked matter two, England and Wales investigation two.
        let india = ProcedureLoader.resolve(ProcedureLoader.pinned(ProcedurePackTests.india, at: ProcedurePackTests.today), overlapDecision: .followPrimaryPack)
        let ew = ProcedureLoader.resolve(ProcedureLoader.pinned(ProcedurePackTests.ew("GB-ENG"), at: ProcedurePackTests.today), overlapDecision: .followPrimaryPack)
        #expect(india.spec?.outputs.map(\.id) == ["in.cl.chronology", "in.cl.dates"])
        #expect(ew.spec?.outputs.map(\.id) == ["gb-ew.register", "gb-ew.decisionLog"])
    }
}

#endif