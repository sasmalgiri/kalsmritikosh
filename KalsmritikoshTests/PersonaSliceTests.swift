//
//  PersonaSliceTests.swift
//  KalsmritikoshTests
//
//  CS5 §5 — the nine persona slices, each with the table's fixture, and for each: refusal or return for revision, partial
//  evidence, an interrupted save (retrying returns to the same draft; no second decision or report), role switching,
//  prior-file compatibility, and an issued output whose actual exported file is inspected for omissions and redactions.
//

import Foundation
import Testing
@testable import Kalsmritikosh

struct SliceRig {
    let f: CaseFileTests.Fixture
    let store: PersonaWorkStore
    let outputs: CaseOutputService
    let temp: URL
    var caseID: UUID { f.caseID }

    static func make(title: String = "CS5 slice") async throws -> SliceRig {
        let f = try await CaseFileTests.fixture(title: title)
        for (n, r) in [("Ben", CaseAccessRole.investigator), ("Rita", .reviewer), ("Vera", .viewer)] {
            _ = try await f.file.grantAccess(caseID: f.caseID, to: n, role: r, reason: "Assigned by the lead", actor: "Ada")
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cs5-slice-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let outputs = CaseOutputService(database: f.db, caseFiles: f.svc, custody: { _ in [] }, pendingDirectory: temp.appendingPathComponent("pending", isDirectory: true))
        return SliceRig(f: f, store: PersonaWorkStore(database: f.db, outputs: outputs), outputs: outputs, temp: temp)
    }

    func cleanup() { try? FileManager.default.removeItem(at: temp) }

    /// Issue through the frozen path and return the issued record and the exported file's text, read back from disk.
    func issue<M: PersonaCaseWork>(_ m: M, template: String, language: AppLanguage = .en, format: CaseIssuedFormat = .docx,
                                   requestID: UUID = UUID(), render: @escaping @Sendable () -> String) async throws -> (PersonaIssued, String) {
        let issuance = try await outputs.resolveIssuance(caseID: caseID, deliverable: CaseDeliverable(templateID: template, version: "1"),
                                                         choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .reviewer), language: language),
                                                         interface: .en, exportPreference: nil)
        let url = temp.appendingPathComponent("\(template)-\(UUID().uuidString.prefix(6)).\(format.rawValue)")
        let issued = try await store.issue(m, format: format, issuance: issuance, to: url, actor: "Ada", requestID: requestID, render: render)
        guard !issued.reused else { return (issued, "") }
        let bytes = try Data(contentsOf: url)
        let text: String
        switch format {
        case .docx: text = CaseReportDocumentRenderer.docxText(bytes) ?? ""
        case .pdf: text = CaseReportDocumentRenderer.pdfText(bytes) ?? ""
        case .markdown: text = String(decoding: bytes, as: UTF8.self)
        }
        #expect(StudioRecordRepository.sha256(bytes) == issued.fileSHA256, "the receipt is of the bytes on disk")
        return (issued, text)
    }

    /// Role switching: a viewer cannot save, an investigator cannot decide, a reviewer can.
    func rolesHold<M: PersonaCaseWork>(_ m: M) async throws -> M {
        await #expect(throws: CaseAccessError.self) { try await store.save(m, actor: "Vera") }
        await #expect(throws: CaseAccessError.self) {
            _ = try await store.decide(m, PersonaDecision(kind: .approved, decidedBy: "Ben", recordedBy: "Ben", reason: "Looks right"), actor: "Ben")
        }
        try await store.save(m, actor: "Ben")
        return m
    }

    /// An interrupted save: the same draft saved again (and the same decision recorded again) stays one draft with one
    /// decision; retrying the same issue request (form standards §A1: same request id, same choices) returns the report
    /// already recorded.
    func retryIsIdempotent<M: PersonaCaseWork>(_ m: M, decision: PersonaDecision, template: String, render: @escaping @Sendable () -> String) async throws -> M {
        try await store.save(m, actor: "Ada")
        try await store.save(m, actor: "Ada")   // the retry
        let listed = try await store.list(M.self, caseID: caseID).filter { $0.id == m.id }
        #expect(listed.count == 1, "one draft")
        let once = try await store.decide(m, decision, actor: "Rita")
        let twice = try await store.decide(once, decision, actor: "Rita")
        #expect(twice.decisions.filter { $0.id == decision.id }.count == 1, "no second decision")
        let request = UUID()
        let (first, _) = try await issue(twice, template: template, requestID: request, render: render)
        let (again, _) = try await issue(twice, template: template, requestID: request, render: render)
        #expect(again.reused && again.outputID == first.outputID, "no second report")
        return twice
    }
}

@Suite("CS5 §5 — nine persona routes and outputs", .serialized)
struct PersonaSliceTests {

    // MARK: 1 Investigator

    @Test("Investigator: from a contradiction an enquiry, two child actions, a request with two expected items, one received and reviewed by a named person; map and register agree after restart")
    func investigator() async throws {
        let r = try await ProcedurePilotTests.rig()
        let inv = try await ProcedurePilotTests.ewInvestigation(r)
        let contradiction = try await CaseFileTestSources.seedContradiction(r.db, cases: r.cases, caseID: inv)
        let doc = try await CaseFileTestSources.seedPassage(r.db, cases: r.cases, caseID: inv, name: "statement-jan.pdf", text: "Statement for January 2026.")
        let analysis = InvestigationAnalysisRepository(database: r.db)
        let req = try await analysis.createRequest(caseID: inv, details: EvidenceRequestDetails(description: "Bank statements", custodian: "Northbank",
                                                   items: [EvidenceRequestItemSpec(label: "January 2026"), EvidenceRequestItemSpec(label: "February 2026")]),
                                                   actor: "DS Hart", at: Date())
        let e = try await r.procedures.openEnquiry(caseID: inv, question: "Which invoice date is right?", whyItMatters: "Two documents disagree",
                                                   responsible: "DS Hart", fromContradiction: contradiction, actor: "DS Hart")
        let enquiryRecord = try #require(try await r.procedures.activeRecords(caseID: inv, kind: .enquiry).first { $0.subjectID == e })
        #expect(enquiryRecord.fields["fromContradiction"] == contradiction.uuidString)
        let a1 = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain statements", purpose: "Trace", expectedResult: "Two statements", allocateTo: "DC Patel", actor: "DS Hart")
        _ = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Interview the clerk", purpose: "Explain", expectedResult: "Account", actor: "DS Hart")
        try await r.procedures.linkRequest(caseID: inv, actionID: a1, requestID: req.id, actor: "DS Hart")
        let items = try await analysis.items(requestID: req.id)
        _ = try await analysis.linkReceipt(requestID: req.id, itemID: items[0].id, sourceVersionID: doc.version, knowledgeObjectID: doc.object, origin: .manual,
                                           note: nil, actor: "DC Patel", at: Date())
        let res = try await r.procedures.returnAction(caseID: inv, actionID: a1, outcome: .partial, summary: "January received", examined: [.source(doc.version)], actor: "DC Patel")
        // Return for revision first (refusal path), then the reviewer documents the review.
        try await r.procedures.reviewReturn(caseID: inv, actionID: a1, revision: res.revision, accept: false, rationale: "Say which account", actor: "DS Hart")
        let res2 = try await r.procedures.returnAction(caseID: inv, actionID: a1, outcome: .partial, summary: "January received, account 4471", examined: [.source(doc.version)], actor: "DC Patel")
        try await r.procedures.reviewReturn(caseID: inv, actionID: a1, revision: res2.revision, accept: true, rationale: "Reviewed the January statement", actor: "DS Hart")
        let reg = try #require(try await r.procedures.register(caseID: inv).first { $0.id == e })
        #expect(reg.isOpen, "accepting an action never closes the enquiry")
        let restarted = try await ProcedurePilotTests.rig(at: r.url)
        let reg2 = try #require(try await restarted.procedures.register(caseID: inv).first { $0.id == e })
        let idsAfter: Set<UUID> = Set(reg2.actions.map(\.id)), idsBefore: Set<UUID> = Set(reg.actions.map(\.id))
        #expect(idsAfter == idsBefore)
        let openAfter: Int = reg2.actions.filter { $0.isOpen }.count, openBefore: Int = reg.actions.filter { $0.isOpen }.count
        #expect(openAfter == openBefore)
        let load = await caseMapLoad(restarted.fixture(inv), caseID: inv)
        let nodes = try #require(load.projection).nodes.filter { $0.id.kind == .task }
        #expect(nodes.contains { $0.id.recordID == e.uuidString.lowercased() && $0.workOpen == true })
    }

    // MARK: 2 Lawyer

    @Test("Lawyer: a new Indian matter gets the India pilot scheme (a saved FRCP log keeps AC/WP); preview + classification + reason + further-review + save-and-advance; an email with a withheld attachment, a restricted recipient and a validated redacted copy")
    func lawyer() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        #expect(PrivilegeReviewScheme.forNewMatter(country: "IN") == .indiaPilot && PrivilegeReviewScheme.forNewMatter(country: "US") == .usFRCP
                && PrivilegeReviewScheme.forNewMatter(country: "FR") == .general)
        // Prior file: a saved FRCP log keeps its US meanings.
        let old = PrivilegeLog.sample(now: Date())
        let decoded = try JSONDecoder().decode(PrivilegeLog.self, from: try JSONEncoder().encode(old))
        let legacy = PrivilegeReview.fromSavedLog(decoded, caseID: s.caseID)
        #expect(legacy.scheme == .usFRCP && legacy.items.first?.classification == old.entries.first?.privilege.code)
        var email = PrivilegeReviewItem(documentName: "Email 14 March", preview: "From: Asha. To: Board; R. Mehta. Re: draft settlement.",
                                        recipients: [PrivilegeRecipient(name: "Board", restricted: false), PrivilegeRecipient(name: "R. Mehta", restricted: true)],
                                        attachments: [PrivilegeAttachment(name: "counsel-opinion.pdf", classification: "in.professional", reason: "Advice from counsel"),
                                                      PrivilegeAttachment(name: "invoice-22.pdf", classification: "none", reason: "")])
        email.sourceVersionID = UUID()
        var review = PrivilegeReview(caseID: s.caseID, title: "Harbour v Wells — privilege", scheme: .indiaPilot,
                                     items: [email, PrivilegeReviewItem(documentName: "Board minutes", preview: "Minutes…")])
        // Refusals: a code of another scheme, a withheld item without its reason.
        #expect(throws: PersonaWorkError.self) { try review.classifyAndAdvance(classification: "AC", reason: "x", furtherReview: false, by: "Ben") }
        #expect(throws: PersonaWorkError.self) { try review.classifyAndAdvance(classification: "in.professional", reason: " ", furtherReview: false, by: "Ben") }
        try review.classifyAndAdvance(classification: "in.settlement", reason: "Without-prejudice settlement draft", furtherReview: true, by: "Ben")
        #expect(review.cursor == 1 && review.remaining == 1, "partial review")
        let copy = try review.redactedCopy(of: email.id, original: "To: Board; R. Mehta\nAttached: counsel-opinion.pdf, invoice-22.pdf\nPlease review.")
        #expect(copy.validated && !copy.text.contains("R. Mehta") && !copy.text.contains("counsel-opinion.pdf") && copy.text.contains("invoice-22.pdf"))
        review = try await s.rolesHold(review)
        review = try await s.retryIsIdempotent(review, decision: PersonaDecision(kind: .returnedForRevision, decidedBy: "Rita", recordedBy: "Rita", reason: "Finish the minutes"),
                                               template: "law.privilegeReview") { [review] in review.markdown() }
        #expect(review.isReturnedForRevision)
        try review.classifyAndAdvance(classification: "none", reason: "", furtherReview: false, by: "Ben")
        try await s.store.save(review, actor: "Ben")
        let (_, text) = try await s.issue(review, template: "law.privilegeReview.final") { [review] in review.markdown() }
        #expect(text.contains("Lawyer–client professional communication") && text.contains("Settlement communication"))
        #expect(!text.contains("R. Mehta") && !text.contains("counsel-opinion.pdf"), "withheld names are not in the issued log")
        #expect(text.contains("Outgoing redacted copy validated") && text.contains("flagged for further review"))
    }

    // MARK: 3 HR / Compliance

    @Test("HR: two allegations with different outcomes; recipient, decision-maker and appeal reviewer are distinct events; a hearing decision recorded by someone else keeps decision-maker, recorder and authority apart; local terms bind only when meanings match")
    func hr() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let prior = WorkplaceProcessRecord(from: WorkplaceInvestigation.sample(now: Date()), caseID: s.caseID)
        #expect(!prior.allegations.isEmpty, "a saved workplace investigation opens as the process record")
        var w = WorkplaceProcessRecord(caseID: s.caseID, title: "Night shift complaint", standard: .balanceOfProbabilities,
                                       allegations: [WIAllegationResult(allegation: "Shouted at a colleague", response: .responded),
                                                     WIAllegationResult(allegation: "Changed the rota without notice", response: .notYetPut)])
        w.terms = [WITermBinding(localTerm: "Abmahnung", concept: .writtenWarning, meaningsMatch: true, note: "Same step"),
                   WITermBinding(localTerm: "Disciplinary panel", concept: .decisionMaker, meaningsMatch: false, note: "A panel, not one person")]
        #expect(w.terms[0].isBound && !w.terms[1].isBound)
        try w.decide(allegation: w.allegations[0].id, outcome: .substantiated, reasoning: "Two witnesses agree")
        #expect(throws: PersonaWorkError.self) { try w.decide(allegation: w.allegations[1].id, outcome: .notSubstantiated, reasoning: "Rota logs") }
        w.allegations[1].response = .responded
        try w.decide(allegation: w.allegations[1].id, outcome: .notSubstantiated, reasoning: "Rota logs show notice")
        _ = try w.add(.reportDelivered, person: "Head of HR", recordedBy: "Ben", summary: "Report sent")
        #expect(throws: PersonaWorkError.self) { _ = try w.add(.hearingDecision, person: "Head of HR", recordedBy: "Head of HR", summary: "x") }
        #expect(throws: PersonaWorkError.self) { _ = try w.add(.hearingDecision, person: "Plant Director", recordedBy: "Ben", summary: "Written warning") }
        _ = try w.add(.hearingDecision, person: "Plant Director", recordedBy: "Ben", authorityEvidence: "Delegation letter 2026-04", summary: "Written warning")
        _ = try w.add(.appealReview, person: "Regional VP", recordedBy: "Regional VP", summary: "Appeal dismissed")
        w = try await s.rolesHold(w)
        w = try await s.retryIsIdempotent(w, decision: PersonaDecision(kind: .approved, decidedBy: "Rita", recordedBy: "Rita", reason: "Reasoning sound"),
                                          template: "hr.outcome") { [w] in w.markdown() }
        let (_, text) = try await s.issue(w, template: "hr.outcome.final") { [w] in w.markdown() }
        #expect(text.contains("Substantiated") && text.contains("Not substantiated"))
        #expect(text.contains("Hearing decision by Plant Director; recorded by Ben; evidence of authority: Delegation letter 2026-04"))
        #expect(text.contains("Report delivered to Head of HR") && text.contains("Appeal reviewed by Regional VP"))
        #expect(text.contains("kept as a local term"))
    }

    // MARK: 4 Forensic Accountant

    @Test("Forensic accountant: INR, EUR and an unstated currency in one engagement; exact Decimal; Indian grouping and decimal comma; bare dollar reviewable; resolve a pairing and a reversal, recalculate, invalidate the review, totals per currency")
    func forensic() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let prior = ForensicScheduleRecord(from: ForensicEngagement.sample(now: Date()), caseID: s.caseID)
        #expect(!prior.lines.isEmpty)
        let p1 = FAScheduleLine(date: "2026-03-04", payee: "Northside", amountAsWritten: "₹12,34,567.50", sourceRef: "Bank stmt p.2")
        let p2 = FAScheduleLine(date: "2026-03-05", payee: "Lyon SARL", amountAsWritten: "1.234,56", statedCurrency: "EUR", sourceRef: "Invoice F-9")
        let p3 = FAScheduleLine(date: "2026-03-06", payee: "Unknown", amountAsWritten: "5,000.00", sourceRef: "Ledger row 18")
        let p4 = FAScheduleLine(date: "2026-03-07", payee: "Acme", amountAsWritten: "$900", sourceRef: "Email")
        let rev = FAScheduleLine(date: "2026-03-08", payee: "Northside", amountAsWritten: "-₹12,34,567.50", sourceRef: "Bank stmt p.3")
        var fa = ForensicScheduleRecord(caseID: s.caseID, title: "Supplier payments", lines: [p1, p2, p3, p4, rev], expectsPairing: [p2.id])
        #expect(p1.reading?.value == Decimal(string: "1234567.50") && p2.reading?.value == Decimal(string: "1234.56"))
        #expect(fa.exceptions.contains(.unstatedCurrency(p3.id)) && fa.exceptions.contains(.ambiguousDollar(p4.id)) && fa.exceptions.contains(.unpaired(p2.id)))
        #expect(fa.totals["INR"] == Decimal(string: "0") || fa.totals["INR"] == nil || fa.totals["INR"] == Decimal(string: "1234567.50"))
        fa = try await s.rolesHold(fa)
        fa = try await s.retryIsIdempotent(fa, decision: PersonaDecision(kind: .approved, decidedBy: "Rita", recordedBy: "Rita", reason: "Figures agree"),
                                           template: "fa.schedule") { [fa] in fa.markdown(locale: Locale(identifier: "en_IN")) }
        // From the exception rows: the reversal, the pairing (with the receipt), the currency stated by the source.
        try fa.resolve(lineID: rev.id, reversalOf: p1.id)
        let receipt = FAScheduleLine(date: "2026-03-09", payee: "Lyon SARL", amountAsWritten: "1.234,56", statedCurrency: "EUR", sourceRef: "Remittance R-2")
        fa.lines.append(receipt)
        try fa.resolve(lineID: p2.id, pairWith: receipt.id)
        #expect(fa.isReturnedForRevision, "the review of the earlier figures no longer applies")
        #expect(fa.totals["EUR"] == Decimal(string: "2469.12") && fa.totals["INR"] == nil, "the reversal nets out the INR payment")
        #expect(fa.exceptions.contains(.unstatedCurrency(p3.id)) && !fa.exceptions.contains(.unpaired(p2.id)))
        try await s.store.save(fa, actor: "Ben")
        // Display locale formats interpreted values only (German shows 2.469,12; the stored value is unchanged).
        #expect(ForensicScheduleRecord.format(Decimal(string: "2469.12")!, locale: Locale(identifier: "de_DE")) == "2.469,12")
        let (_, text) = try await s.issue(fa, template: "fa.schedule.final") { [fa] in fa.markdown(locale: Locale(identifier: "en_IN")) }
        #expect(text.contains("EUR: 2,469.12") && text.contains("Unstated currency") && text.contains("Bare dollar sign"))
        #expect(text.contains("₹12,34,567.50"), "the amount as written is kept")
    }

    // MARK: 5 Insurance SIU

    @Test("SIU: referral origin, external report, date, scope and response; an unexplained prior claim is an indicator; closing SIU leaves the claim status alone; the printed report uses the selected scheme; three kinds of search")
    func siu() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let prior = SIUReferralRecord(from: SIUReferral.sample(now: Date()), caseID: s.caseID, country: "US")
        #expect(prior.scheme == .us)
        var r = SIUReferralRecord(caseID: s.caseID, title: "Water damage claim", claimNumber: "CL-2026-0441",
                                  origin: SIUReferralOrigin(originatingHandler: "Priya Nair (claims)", externalReportSource: "Industry match report MR-77",
                                                            referredOn: "2026-05-02", scope: "Prior losses and repair invoices", response: "Accepted for investigation"),
                                  scheme: .forCountry("IN"), claimStatusAsReported: "Open — reserve held")
        #expect(throws: PersonaWorkError.self) { _ = try r.addSearch(.authorizedExternalSearch, source: "Bureau DB", date: "2026-05-03", result: "x") }
        let local = try r.addSearch(.localRecords, source: "Claims system", date: "2026-05-03", result: "One prior claim CL-2024-0098")
        _ = try r.addSearch(.suppliedExternalReport, source: "MR-77", date: "2026-05-01", result: "Two matches")
        _ = try r.addSearch(.authorizedExternalSearch, source: "Bureau DB", authority: "Policy condition 14 consent", date: "2026-05-04", result: "No further match")
        r.priorClaims = [SIUPriorClaim(claimRef: "CL-2024-0098", foundBy: local.id, explanation: nil)]
        #expect(r.indicators.count == 1, "unexplained → an indicator for review")
        r = try await s.rolesHold(r)
        r = try await s.retryIsIdempotent(r, decision: PersonaDecision(kind: .returnedForRevision, decidedBy: "Rita", recordedBy: "Rita", reason: "Ask the insured about the prior claim"),
                                          template: "siu.referral") { [r] in r.markdown() }
        r.close(disposition: .referNICB)
        #expect(r.status == .closed && r.claimStatusAsReported == "Open — reserve held")
        try await s.store.save(r, actor: "Ben")
        let (_, text) = try await s.issue(r, template: "siu.referral.final") { [r] in r.markdown() }
        #expect(text.contains("Referred to the industry fraud bureau") && !text.contains("NICB"), "the general scheme names no US body")
        #expect(text.contains("Priya Nair (claims)") && text.contains("Industry match report MR-77") && text.contains("Accepted for investigation"))
        #expect(text.contains("an indicator for review, not a finding") && text.contains("Open — reserve held"))
        #expect(text.contains("Search of local claim records") && text.contains("Supplied external match report") && text.contains("Authorised external search"))
    }

    // MARK: 6 Journalist

    @Test("Journalist: a new reply leads to the affected paragraphs and each claim's own state; original wording and attribution kept; internal memo and approved public copy filed; the public file names no private source")
    func journalist() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let prior = FactCheckStory(from: FactCheckMemo.sample(now: Date()), caseID: s.caseID)
        #expect(prior.claims.count == FactCheckMemo.sample(now: Date()).claims.count)
        let src = StorySource(identity: "Kavita Rao", publicAttribution: "a former finance employee", permission: .confidential)
        let rec = StorySource(identity: "City Treasurer", publicAttribution: "City Treasurer", permission: .onRecord)
        let c1 = StoryClaim(wording: "The contract was signed before the tender closed.", status: .verified, sourceIDs: [rec.id])
        let c2 = StoryClaim(wording: "The bidder was told the price in advance.", status: .partiallyVerified, sourceIDs: [src.id])
        let c3 = StoryClaim(wording: "The mayor attended the dinner.", status: .unverified, sourceIDs: [])
        var story = FactCheckStory(caseID: s.caseID, title: "Tender story",
                                   paragraphs: [StoryParagraph(text: "Records show the contract predates the deadline.", claimIDs: [c1.id, c2.id]),
                                                StoryParagraph(text: "The mayor's diary is silent.", claimIDs: [c3.id])],
                                   claims: [c1, c2, c3], sources: [src, rec])
        let reply = StoryReply(from: "Bidder's lawyer", verbatim: "Our client “never received” any price.", claimIDs: [c2.id], receivedOn: "2026-06-01")
        story.replies.append(reply)
        let affected = story.affected(by: reply.id)
        #expect(affected.count == 1 && affected[0].claims.map(\.status) == [.verified, .partiallyVerified], "each claim keeps its own state")
        try story.setStatus(claim: c2.id, .disputed)
        #expect(throws: PersonaWorkError.self) { _ = try story.publicCopy() }   // not approved yet
        story = try await s.rolesHold(story)
        story = try await s.retryIsIdempotent(story, decision: PersonaDecision(kind: .approved, decidedBy: "Rita", recordedBy: "Rita", reason: "Editor approval"),
                                              template: "jrn.memo") { [story] in story.internalMemo() }
        let (_, memo) = try await s.issue(story, template: "jrn.memo.final") { [story] in story.internalMemo() }
        #expect(memo.contains("Kavita Rao") && memo.contains("“Our client “never received” any price.”") && memo.contains("Disputed"))
        let publicText = try story.publicCopy()
        let (_, published) = try await s.issue(story, template: "jrn.public") { publicText }
        #expect(!published.contains("Kavita Rao") && published.contains("a former finance employee") && published.contains("City Treasurer"))
        // A public copy that would name the confidential source is refused.
        var leaky = story
        leaky.paragraphs.append(StoryParagraph(text: "Kavita Rao told us so.", claimIDs: []))
        #expect(throws: PersonaWorkError.self) { _ = try leaky.publicCopy() }
    }

    // MARK: 7 Researcher / Historian

    @Test("Researcher: the systematic-review route keeps PRISMA and GRADE; the archival route records shelf mark, folio, transcription, uncertain reading, citation and interpretation; a manuscript creates no screening or GRADE obligation")
    func researcher() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let review = ResearchReview.sample(now: Date())
        let decoded = try JSONDecoder().decode(ResearchReview.self, from: try JSONEncoder().encode(review))
        #expect(decoded.flow.identified == review.flow.identified, "the systematic route's records still read")
        #expect(ResearchRoute.systematicReview.obligations.contains("gradeByOutcome"))
        var a = ArchivalResearch(caseID: s.caseID, title: "Parish letter, 1793")
        #expect(a.route == .archival && !a.route.obligations.contains("screening") && !a.route.obligations.contains("gradeByOutcome"))
        a.items = [ArchivalItem(repository: "County Record Office", shelfMark: "DD/X/12", folio: "", transcription: "Recd of Jno Smyth ye sum of xx s.",
                                uncertain: [UncertainReading(span: "xx s.", alternatives: ["20 s.", "xx (illegible)"], note: "ink faded")],
                                citation: "County Record Office, DD/X/12", interpretation: "Probably a tithe payment.")]
        #expect(a.missing == ["DD/X/12: folio"], "partial: the folio is not yet recorded")
        a = try await s.rolesHold(a)
        a = try await s.retryIsIdempotent(a, decision: PersonaDecision(kind: .returnedForRevision, decidedBy: "Rita", recordedBy: "Rita", reason: "Add the folio"),
                                          template: "res.archival") { [a] in a.markdown() }
        a.items[0].folio = "14r"
        try await s.store.save(a, actor: "Ben")
        let (_, text) = try await s.issue(a, template: "res.archival.final") { [a] in a.markdown() }
        #expect(text.contains("DD/X/12, fol. 14r") && text.contains("Recd of Jno Smyth ye sum of xx s.") && text.contains("Uncertain reading"))
        #expect(text.contains("Probably a tithe payment.") && !text.contains("PRISMA") && !text.contains("GRADE"))
    }

    // MARK: 8 Genealogist

    @Test("Genealogist: research log with no-result searches; an outstanding search linked from a candidate, event and source; dates and places as transcribed with jurisdiction and normalised reading; an unresolved parentage conflict stays in the exported report")
    func genealogist() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let prior = GenealogyProofFile(from: ProofArgument.sample(now: Date()), caseID: s.caseID)
        #expect(prior.log.count == ProofArgument.sample(now: Date()).searches.count)
        var g = GenealogyProofFile(caseID: s.caseID, title: "Who were Mary Ann's parents?", question: "Parents of Mary Ann Doyle, b. c.1841")
        var nilSearch = GNSearch(); nilSearch.date = "2026-02-01"; nilSearch.repository = "GRO"; nilSearch.source = "Births 1840–42"; nilSearch.result = "No entry found"; nilSearch.outcome = .negative; nilSearch.coverage = "Births 1840–42, all quarters"
        var hit = GNSearch(); hit.date = "2026-02-03"; hit.repository = "Parish of St Mary"; hit.source = "Baptisms 1841"; hit.result = "Mary Ann, dau. of Patk & Bridget"; hit.outcome = .found
        g.log = [nilSearch, hit]
        let event = GenealogyEvent(kind: "Baptism", person: "Mary Ann", date: TranscribedFact(asWritten: "xiv Mar 1841", historicalJurisdiction: nil, normalized: "1841-03-14"),
                                   place: TranscribedFact(asWritten: "Kingstown", historicalJurisdiction: "Co. Dublin, Ireland (UK of GB & I)", normalized: "Dún Laoghaire"),
                                   source: "Parish register p.12")
        g.events = [event]
        g.outstanding = [OutstandingSearch(linkKind: .candidate, linkedID: "Patrick Doyle", plan: "1851 census"),
                         OutstandingSearch(linkKind: .event, linkedID: event.id.uuidString, plan: "Civil marriage index"),
                         OutstandingSearch(linkKind: .source, linkedID: "Parish register p.12", plan: "Check the bishop's transcript")]
        g.conflicts = [ParentageConflict(child: "Mary Ann", candidates: ["Patrick & Bridget Doyle", "Peter & Brigid Dowling"], evidence: "Baptism vs. 1861 census age")]
        g = try await s.rolesHold(g)
        g = try await s.retryIsIdempotent(g, decision: PersonaDecision(kind: .refused, decidedBy: "Rita", recordedBy: "Rita", reason: "Not a proof while the conflict stands"),
                                          template: "gen.proof") { [g] in g.markdown() }
        let (_, text) = try await s.issue(g, template: "gen.progress") { [g] in g.markdown() }
        #expect(text.contains("Progress report") && text.contains("Unresolved parentage conflict") && text.contains("Patrick & Bridget Doyle / Peter & Brigid Dowling"))
        #expect(text.contains("“xiv Mar 1841” [1841-03-14]") && text.contains("“Kingstown” (Co. Dublin, Ireland (UK of GB & I)) [Dún Laoghaire]"))
        #expect(text.contains("no result") && text.contains("raised from candidate Patrick Doyle") && text.contains("raised from source Parish register p.12"))
    }

    // MARK: 9 Individual / Family

    @Test("Individual: short intake; remedy, papers sent, external reference, reply promised and actual result; a portal acknowledgment waits; external closure and the person's outcome are independent; a shared packet excludes unrelated household records")
    func individual() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let prior = PersonalDisputeRecord(from: DisputeFile.sample(now: Date()), caseID: s.caseID)
        #expect(prior.remedyRequested == DisputeFile.sample(now: Date()).remedy)
        var d = PersonalDisputeRecord(caseID: s.caseID, title: "Refund for the cancelled flight", counterparty: "SkyAir", remedyRequested: "Refund of INR 18,400")
        d.papersSent = [PaperSent(name: "Refund request letter", sentOn: "2026-04-02", via: "airline portal")]
        d.acknowledged(reference: "SR-88231", replyPromisedBy: "2026-04-30")
        #expect(d.externalState == .waitingForReply)
        d.documents = [HouseholdDocument(name: "Booking confirmation", member: "Me", linkedToDispute: true),
                       HouseholdDocument(name: "Son's school fee receipt", member: "Son", linkedToDispute: false)]
        d = try await s.rolesHold(d)
        d = try await s.retryIsIdempotent(d, decision: PersonaDecision(kind: .decided, decidedBy: "Ada", recordedBy: "Ada", reason: "Packet ready to share"),
                                          template: "ind.packet") { [d] in d.markdown() }
        // They close their case; the refund has not arrived.
        d.externalState = .closedByThem
        d.personalOutcome = .notReceived
        d.actualResult = "Portal says resolved; no money credited"
        try await s.store.save(d, actor: "Ada")
        let (_, text) = try await s.issue(d, template: "ind.packet.final") { [d] in d.markdown() }
        #expect(text.contains("Closed by them") && text.contains("Not received") && text.contains("SR-88231") && text.contains("2026-04-30"))
        #expect(text.contains("Booking confirmation") && !text.contains("school fee"), "unrelated household records are not in the packet")
    }
}

// MARK: - CS5 follow-ups (2026-12-12)

@Suite("CS5 follow-ups — contradiction check, default responsible name, per-case slice links, schedule Open source", .serialized)
struct CS5FollowUpTests {

    @Test("An enquiry opens only from a contradiction recorded in this case: an unknown id and another case's are refused, nothing is written; the case's own is kept")
    func enquiryContradictionMustBeTheCases() async throws {
        let r = try await ProcedurePilotTests.rig()
        let inv = try await ProcedurePilotTests.ewInvestigation(r)
        let other = try await ProcedurePilotTests.ewInvestigation(r)
        let own = try await CaseFileTestSources.seedContradiction(r.db, cases: r.cases, caseID: inv)
        let elsewhere = try await CaseFileTestSources.seedContradiction(r.db, cases: r.cases, caseID: other)
        let before = try await r.files.snapshot(caseID: inv, custody: [])?.tasks.count ?? 0
        for bad in [UUID(), elsewhere] {
            await #expect(throws: CaseProcedureError.contradictionNotInCase) {
                _ = try await r.procedures.openEnquiry(caseID: inv, question: "Which date?", whyItMatters: "They disagree", responsible: "DS Hart",
                                                       fromContradiction: bad, actor: "DS Hart")
            }
        }
        #expect(try await r.procedures.activeRecords(caseID: inv, kind: .enquiry).isEmpty, "a refused enquiry writes no record")
        #expect((try await r.files.snapshot(caseID: inv, custody: [])?.tasks.count ?? 0) == before, "and no action")
        let e = try await r.procedures.openEnquiry(caseID: inv, question: "Which date?", whyItMatters: "They disagree", responsible: "DS Hart",
                                                   fromContradiction: own, actor: "DS Hart")
        let rec = try #require(try await r.procedures.activeRecords(caseID: inv, kind: .enquiry).first { $0.subjectID == e })
        #expect(rec.fields["fromContradiction"] == own.uuidString)
        // Without a contradiction an enquiry opens as before.
        _ = try await r.procedures.openEnquiry(caseID: inv, question: "Who signed?", whyItMatters: "Authority", responsible: "DS Hart", actor: "DS Hart")
        #expect(CaseProcedureError.contradictionNotInCase.errorDescription?.isEmpty == false)
    }

    @Test("The procedure panel's Responsible person starts from the case's recorded owner, else the name set in Settings, else empty — never this Mac's account name")
    func defaultResponsibleIsNeverTheAccountName() throws {
        #expect(CaseProcedurePanel.defaultResponsible(caseOwner: " DS Hart ", profileName: "Ada") == "DS Hart")
        #expect(CaseProcedurePanel.defaultResponsible(caseOwner: "  ", profileName: "Ada") == "Ada")
        #expect(CaseProcedurePanel.defaultResponsible(caseOwner: nil, profileName: nil) == "")
        let account = NSFullUserName(), short = NSUserName()
        let empty = CaseProcedurePanel.defaultResponsible(caseOwner: nil, profileName: nil)
        #expect(empty.isEmpty || (empty != account && empty != short))   // iPhone/iPad have no account name: "" is the empty default
        // The panel no longer starts from InvestigatorProfile.name (which falls back to the account name).
        let src = try String(contentsOf: SmartMapS9Tests.repoRoot.appendingPathComponent("Kalsmritikosh/UI/CaseProcedureViews.swift"), encoding: .utf8)
        #expect(!src.contains("@State private var responsible = InvestigatorProfile.name"))
        #expect(src.contains("defaultResponsible(caseOwner: owner, profileName: InvestigatorProfile.storedName)"))
    }

    @Test("A studio draft bound to a case offers only that case's work; an unbound draft every open case; every launch site passes its draft's case")
    func sliceLinksLimitedToTheBoundCase() throws {
        let a = StudioCaseChoice(id: UUID(), workspaceID: UUID(), title: "Leeds"), b = StudioCaseChoice(id: UUID(), workspaceID: UUID(), title: "York")
        #expect(PersonaSliceLaunchMenu.offered([a, b], boundCaseID: nil) == [a, b])
        #expect(PersonaSliceLaunchMenu.offered([a, b], boundCaseID: b.id) == [b])
        #expect(PersonaSliceLaunchMenu.offered([a, b], boundCaseID: UUID()).isEmpty, "a closed or erased bound case offers no other case")
        for f in ["ForensicStudioView", "SIUStudioView", "WorkplaceStudioView", "JournalistStudioView", "PrivilegeLogStudioView"] {
            let src = try String(contentsOf: SmartMapS9Tests.repoRoot.appendingPathComponent("Kalsmritikosh/UI/\(f).swift"), encoding: .utf8)
            #expect(src.contains("boundCaseID: storage.caseOf["), "\(f)")
        }
        let shell = try String(contentsOf: SmartMapS9Tests.repoRoot.appendingPathComponent("Kalsmritikosh/UI/PersonaStudioShell.swift"), encoding: .utf8)
        #expect(shell.contains("boundCaseID: storage.caseOf[m.wrappedValue.id]"))
    }

    @Test("A schedule line with only a written reference is linked to a case document; Open source then resolves it; a document outside the case is refused; the reference as written stays")
    func scheduleLineLinksToACaseDocument() async throws {
        let r = try await ProcedurePilotTests.rig()
        let fa = try await ProcedurePilotTests.ewInvestigation(r)
        let other = try await ProcedurePilotTests.ewInvestigation(r)
        let statement = try await CaseFileTestSources.seedPassage(r.db, cases: r.cases, caseID: fa, name: "northbank-march.pdf", text: "Paid 5,000.00 to Acme.")
        let outside = try await CaseFileTestSources.seedPassage(r.db, cases: r.cases, caseID: other, name: "york.pdf", text: "Paid 900.")
        let line = FAScheduleLine(date: "2026-03-04", payee: "Acme", amountAsWritten: "5,000.00", sourceRef: "Northbank statement, March, row 7")
        var record = ForensicScheduleRecord(caseID: fa, title: "Supplier payments", lines: [line])
        let documents = try await r.files.file.moneyCaseDocuments(caseID: fa)
        #expect(documents.map(\.id).contains(statement.version) && !documents.map(\.id).contains(outside.version))
        #expect(throws: PersonaWorkError.self) { try record.linkSource(lineID: line.id, sourceVersionID: outside.version, caseDocuments: Set(documents.map(\.id))) }
        #expect(record.lines[0].sourceVersionID == nil)
        try record.linkSource(lineID: line.id, sourceVersionID: statement.version, caseDocuments: Set(documents.map(\.id)))
        #expect(record.lines[0].sourceVersionID == statement.version && record.lines[0].sourceRef == "Northbank statement, March, row 7")
        // What Open source reads: the case document's record.
        #expect(try await r.files.file.moneySourceObjectID(caseID: fa, sourceVersionID: statement.version) == statement.object)
        #expect(try await r.files.file.moneySourceObjectID(caseID: fa, sourceVersionID: outside.version) == nil)
        #expect(throws: PersonaWorkError.notFound) { try record.linkSource(lineID: UUID(), sourceVersionID: statement.version, caseDocuments: [statement.version]) }
    }
}
