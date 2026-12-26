//
//  NinePersonaRunFixesTests.swift
//  KalsmritikoshTests
//
//  Nine-persona live run 2026-12-19 (docs/evidence/nine-personas-2026-12-19/README.md), defects fixed with the owner's
//  approval of 2026-12-20:
//  D3 — auto-filled chronology rows carry the date their quote states (the quotes below are the nine cases' own);
//  D4 — a template's unfilled starter wording is never printed as an allegation or red flag, even with passages linked;
//  D9 — a new case does not take this Mac's region as its country; an e-mail's header date keeps its sender's day;
//  D8 — a refund credit is not classified by another record of the same amount.
//  Expected values written by hand. AI off: no model, no network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Nine-persona run fixes — D3 dates, D4 template wording, D9 country and zone, D8 refund", .serialized)
struct NinePersonaRunFixesTests {

    static let kolkata = TimeZone(identifier: "Asia/Kolkata")!

    /// "yyyy-MM-dd" of a stated date in `zone`, with its precision.
    static func ymd(_ s: CaseQuoteDate.Stated?, zone: TimeZone = kolkata) -> String? {
        guard let s else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = s.timeZoneID.flatMap(TimeZone.init(identifier:)) ?? zone
        let c = cal.dateComponents([.year, .month, .day], from: s.date)
        switch s.precision {
        case .year: return String(format: "%04d", c.year ?? 0)
        case .month: return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
        default: return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
    }

    static func read(_ quote: String, _ hint: String?, _ order: CaseQuoteDate.NumericOrder? = nil) -> String? {
        ymd(CaseQuoteDate.stated(quote: quote, hint: hint, order: order, timeZone: kolkata))
    }

    // MARK: - D3

    @Test("D3: the nine cases' quotes — DD/MM/YYYY, DD.MM.YYYY, MM/DD/YYYY, month names, month and year, year alone; the AI's wording picks among several dates")
    func quotesOfTheNineCases() {
        // p1 Singapore — the log's own "13/03/2026" makes it day first.
        #expect(Self.read("05/03/2026 Mandate agreed with the COO: establish whether the Tuas warehouse manager received money.", "05/03/2026", .dayFirst) == "2026-03-05")
        #expect(Self.read("13/03/2026 Procurement extract received: three Tan Brothers orders dated 10/02/2026, each S$4,950.00, all approved by RKPILLAI.", "13/03/2026") == "2026-03-13")
        #expect(Self.read("03/03/2026 Ethics Line report EL-2026-031 received from the Ethics Line Administrator. Acknowledged 04/03/2026.", "03/03/2026", .dayFirst) == "2026-03-03")
        #expect(Self.read("Signed: R. K. Pillai Date: 14/02/2026 Witness: none EXHIBIT MG/3", "14/02/2026") == "2026-02-14")
        #expect(Self.read("Mr Tan stated that he saw Mr Pillai meet Tan Wei Jie at the Pioneer Mall coffee shop on Saturday 21/02/2026 at about 11 am.", "Saturday 21/02/2026") == "2026-02-21")
        // p2 England — month names, a range picked by the AI's wording, month and year.
        #expect(Self.read("1 April 2024 to 31 March 2027", "1 April 2024") == "2024-04-01")
        #expect(Self.read("Please treat this email as our notice of termination; we would like supplies to stop at the end of April 2026.", "end of April 2026") == "2026-04")
        #expect(Self.read("who signed three-year supply agreements in January 2026.", "January 2026") == "2026-01")
        // p3 Germany — DD.MM.YYYY.
        #expect(Self.read("13.01.2026 | Plant manager Thomas Brandt informed by me in person. Terms of reference issued.", "13.01.2026") == "2026-01-13")
        #expect(Self.read("On 15.01.2026 Herr Krämer called me \"the complainer's friend\" and refused my request to swap the shift on 17.01.2026.", "15.01.2026") == "2026-01-15")
        #expect(Self.read("14.01.2026 | Works council (Betriebsrat) informed by telephone.", nil) == "2026-01-14", "no AI wording: the quote's one date")
        // p4 India CSV rows: the AI's wording picks the row's date.
        #expect(Self.read("SGT/105,02/04/2025,Freight Pune-JNPT 15 trips,150000.00,27000.00,177000.00,10/04/2025,PV-0412", "10/04/2025", .dayFirst) == "2025-04-10")
        #expect(Self.read("20/09/2025,NEFT CR/SHREE GANESH TRANSPORT/REFUND SGT-118,,118000.00,2473350.00", "20/09/2025") == "2025-09-20")
        // p5 United States — month first from the document or the country; "March 11, 2019" style.
        #expect(Self.read("Date of incident: 01/30/2026 Alarm time: 19:42 Arrival: 19:49", "01/30/2026") == "2026-01-30")
        #expect(Self.read("Date of loss (per caller): 02/03/2026, approx. 7:40 p.m. (Tuesday)", "02/03/2026", .monthFirst) == "2026-02-03")
        #expect(Self.read("Policy period: 02/01/2026 to 02/01/2027, 12:01 a.m. standard time", "02/01/2026", .monthFirst) == "2026-02-01")
        #expect(Self.read("The policy was bound on March 11, 2019 at the agent's office.", "March 11, 2019") == "2019-03-11")
        #expect(Self.read("Contents were valued on 12 March 2026.", "12 March 2026") == "2026-03-12")
        // p7 India historian — a month and year; a year alone (only as the AI's wording, held by the quote).
        #expect(Self.read("and that the said press has been worked by me since January 1887.", "January 1887") == "1887-01")
        #expect(Self.read("The press was founded in 1891, the declaration says.", "1891") == "1891")
        #expect(CaseQuoteDate.stated(quote: "The press was founded in 1891.", hint: "c. 1891")?.qualifier == .approximate)
        #expect(Self.read("Note 2 (07/07/2026): Souvenir colophon read as 1978.", "07/07/2026") == "2026-07-07", "both parts equal: one reading")
        // p8 Scotland, p9 Australia — day first from the quote's own other date.
        #expect(Self.read("| 21/11/2026 | Correction to the entry of 18/11/2026 | The census reference is page 21.", "21/11/2026") == "2026-11-21")
        #expect(Self.read("Agreement start: 01/02/2025. Fixed term ends: 31/01/2026.", "01/02/2025") == "2025-02-01", "31/01 in the same quote makes it day first")
    }

    @Test("D3: never invented — an ambiguous numeric date with no order, a day without a year, a year the quote lacks, a date the quote does not state, 30 February")
    func neverInvented() {
        #expect(Self.read("Date of loss (per caller): 02/03/2026, approx. 7:40 p.m.", "02/03/2026") == nil, "no order known: 2 March or 3 February")
        #expect(Self.read("Firefighters were called at about 8:15 p.m. on Tuesday, February 3, to a detached garage fire.", "Tuesday, February 3") == nil, "no year is supplied")
        #expect(Self.read("a delivery of 50 tonnes on 27 February was missed", "27 February") == nil)
        #expect(Self.read("Says he gave the tally sheets to the councillor's office in February.", "February") == nil)
        #expect(Self.read("The press was founded in 1891.", "1887") == nil, "the AI's year must be the quote's")
        #expect(Self.read("Paid on 4 March 2026.", "9 March 2026") == nil, "the AI's wording never adds a date")
        #expect(Self.read("Dated 30/02/2026.", "30/02/2026") == nil)
        #expect(Self.read("Between 3 March 2026 and 5 March 2026 the goods were held.", nil) == nil, "two dates and no wording to choose")
        #expect(Self.read("Order of 1500 units.", nil) == nil, "a number is not a year")
    }

    @Test("D3: the numeric order of a country and of a document's own dates")
    func numericOrders() {
        for c in ["IN", "SG", "GB", "AU", "DE"] { #expect(CaseQuoteDate.numericOrder(country: c) == .dayFirst, "\(c)") }
        #expect(CaseQuoteDate.numericOrder(country: "US") == .monthFirst)
        #expect(CaseQuoteDate.numericOrder(country: CaseCountry.unspecified) == nil)
        #expect(CaseQuoteDate.numericOrder(country: CaseCountry.international) == nil)
        #expect(CaseQuoteDate.numericOrder(evidence: "Date of incident: 01/30/2026\nApplication signed: 01/31/2026") == .monthFirst)
        #expect(CaseQuoteDate.numericOrder(evidence: "SGT/105,02/04/2025,Freight,177000.00,10/04/2025\nSGT/118,28/07/2025,Freight") == .dayFirst)
        #expect(CaseQuoteDate.numericOrder(evidence: "02/03/2026 and 04/05/2026") == nil)
        #expect(CaseQuoteDate.numericOrder(evidence: "13/03/2026 and 03/13/2026") == nil, "both orders: none")
    }

    @Test("D3/D9: an e-mail header date keeps its sender's offset — 12 Feb 2026 14:30 -0500 is 12 Feb, not 13 Feb in Asia/Kolkata")
    func headerDateKeepsTheSendersDay() throws {
        let s = try #require(CaseQuoteDate.stated(quote: "Date: Thu, 12 Feb 2026 14:30:00 -0500", hint: "Thu, 12 Feb 2026 14:30:00 -0500", timeZone: Self.kolkata))
        #expect(s.precision == .minute)
        let zone = try #require(s.timeZoneID.flatMap(TimeZone.init(identifier:)))
        #expect(zone.secondsFromGMT(for: s.date) == -5 * 3600)
        #expect(ExportDateStyle.day(s.date, zone: zone) == "12 Feb 2026")
        #expect(ExportDateStyle.day(s.date, zone: Self.kolkata) == "13 Feb 2026", "the Mac's zone would have moved it")
        #expect(Self.ymd(CaseQuoteDate.stated(quote: "Date: Tue, 03 Mar 2026 10:12:00 +0800", hint: "03 Mar 2026")) == "2026-03-03")
        // The rule-found e-mail event carries the zone too, so the report's "Dates the documents state" prints the sender's day.
        let e = StudioCaseEvent(date: s.date, title: "SIU referral", refs: [], precision: .instant, timeZoneID: s.timeZoneID)
        #expect(ExportDateStyle.day(e.date, zone: e.zone(assuming: Self.kolkata)) == "12 Feb 2026")
        #expect(CaseChronologyTab.eventDate(e).hasPrefix("12 Feb 2026"))
    }

    @Test("D3 end to end: Auto-fill dates each AI event from its quote — numeric dates in the document's order, a month, an e-mail header with its zone; an ambiguous one stays undated", .timeLimit(.minutes(10)))
    func autoFillDatesTheChronology() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("np-autofill-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let state = await AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("af.sqlite"))
        guard case .ready = await state.phase, let ingest = await state.ingest, let db = await state.database,
              let sources = await state.workspaceSourceCoordinator, let cases = await state.investigationCases,
              let intake = await state.investigationWorkspaceIntake, let files = await state.caseFiles else {
            Issue.record("AppState did not boot"); await state.shutdown(); return
        }
        let log = temp.appendingPathComponent("05_investigation_log.txt")
        try """
        Investigation log

        03/03/2026 Ethics Line report EL-2026-031 received from the Ethics Line Administrator. Acknowledged 04/03/2026.
        05/03/2026 Mandate agreed with the COO.
        13/03/2026 Procurement extract received: three orders dated 10/02/2026.
        The supplier said the goods would come in April 2026.
        Firefighters were called on Tuesday, February 3, to a garage fire.
        """.write(to: log, atomically: true, encoding: .utf8)
        let mail = temp.appendingPathComponent("referral-note.txt")
        try """
        Forwarded referral
        Date: Thu, 12 Feb 2026 14:30:00 -0500
        Marcus Bell referred claim HO-26-004417 to the SIU.
        The claimant called on 02/03/2026 about the loss.
        """.write(to: mail, atomically: true, encoding: .utf8)
        let logFile = try await ingest.ingest(fileAt: log).fileRecord.id
        let mailFile = try await ingest.ingest(fileAt: mail).fileRecord.id
        let now = Date(), ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);",
                          [.uuid(ws), .text("Dates"), .real(now.timeIntervalSince1970), .real(now.timeIntervalSince1970)])
        try await sources.addSources([logFile, mailFile], to: ws, at: now)
        let c = try await cases.createCase(workspaceID: ws, title: "Dates", actor: "Ada", at: now)
        _ = try await intake.includeWorkspaceSources(caseID: c.id, actor: "Ada", at: now)
        let logObject = try #require(try await db.query("SELECT id FROM knowledge_objects WHERE file_id = ?;", [.uuid(logFile)]).first?.uuid(0))
        let mailObject = try #require(try await db.query("SELECT id FROM knowledge_objects WHERE file_id = ?;", [.uuid(mailFile)]).first?.uuid(0))
        func event(_ text: String, _ date: String, _ quote: String, _ doc: UUID) -> CaseAIRecord {
            CaseAIRecord(kind: .event, text: text, dateText: date, quote: quote, document: doc, origin: "picture")
        }
        try await CaseAIRecordRepository(database: db).record(caseID: c.id, [
            event("Report received", "03/03/2026", "03/03/2026 Ethics Line report EL-2026-031 received from the Ethics Line Administrator. Acknowledged 04/03/2026.", logObject),
            event("Mandate agreed", "05/03/2026", "05/03/2026 Mandate agreed with the COO.", logObject),
            event("Procurement extract received", "13/03/2026", "13/03/2026 Procurement extract received: three orders dated 10/02/2026.", logObject),
            event("Goods expected", "April 2026", "The supplier said the goods would come in April 2026.", logObject),
            event("Garage fire", "Tuesday, February 3", "Firefighters were called on Tuesday, February 3, to a garage fire.", logObject),
            event("Referral e-mailed", "Thu, 12 Feb 2026 14:30:00 -0500", "Date: Thu, 12 Feb 2026 14:30:00 -0500", mailObject),
            event("Claimant called", "02/03/2026", "The claimant called on 02/03/2026 about the loss.", mailObject),
        ])
        let run = try await state.autoFillCase(caseID: c.id, actor: "Ada").get()
        #expect(run.chronology == 7, "\(run.summary)")
        let journal = try await files.file.journal(caseID: c.id, kind: .chronology)
        func entry(_ text: String) -> CaseJournalEntry? { journal.first { $0.text == text } }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        func day(_ text: String) -> String? {
            guard let e = entry(text), let d = e.eventDate else { return nil }
            var c = cal
            if let z = e.dateTimeZone.flatMap(TimeZone.init(identifier:)) { c.timeZone = z }
            let x = c.dateComponents([.year, .month, .day], from: d)
            return String(format: "%04d-%02d-%02d", x.year ?? 0, x.month ?? 0, x.day ?? 0)
        }
        #expect(day("Report received") == "2026-03-03", "the log's 13/03/2026 makes it day first")
        #expect(day("Mandate agreed") == "2026-03-05")
        #expect(day("Procurement extract received") == "2026-03-13")
        #expect(entry("Goods expected")?.datePrecision == .month && day("Goods expected") == "2026-04-01")
        #expect(entry("Garage fire")?.eventDate == nil, "no year stated: left for the person")
        #expect(entry("Claimant called")?.eventDate == nil, "the note gives no order for 02/03 and the case names no country")
        let mailEntry = try #require(entry("Referral e-mailed"))
        #expect(mailEntry.dateTimeZone == "GMT-0500" && mailEntry.datePrecision == .minute, "\(String(describing: mailEntry.dateTimeZone))")
        #expect(day("Referral e-mailed") == "2026-02-12")
        #expect(mailEntry.dateLabel?.contains("2026-02-12") == true, "\(mailEntry.dateLabel ?? "")")
        await state.shutdown()
    }

    // MARK: - D4

    @Test("D4: a template's starter wording — whole or with a placeholder left — is an unfilled prompt; [sic] and written issues are not")
    func unfilledPrompts() {
        #expect(CaseTemplate.isUnfilledPrompt("[Respondent] [conduct] towards [complainant] on or about [date] at [place]."))
        #expect(CaseTemplate.isUnfilledPrompt("The loss claimed on [date] [did not happen as described / was exaggerated]."))
        #expect(CaseTemplate.isUnfilledPrompt("Jürgen Krämer [conduct] towards Lena Hoffmann on or about [date] at Halle 3."))
        #expect(!CaseTemplate.isUnfilledPrompt("Jürgen Krämer shouted at Lena Hoffmann on 12.01.2026 in Halle 3."))
        #expect(!CaseTemplate.isUnfilledPrompt("The claimant wrote \"I seen [sic] the fire\" on the form."))
        let template = CaseAllegation.testValue(text: "[Person] [did what] between [date] and [date].")
        #expect(!AppState.autoFillLinksIssue(template), "Auto-fill does not ask the AI to link passages to a template prompt")
        #expect(AppState.autoFillLinksIssue(CaseAllegation.testValue(text: "Pillai received cash from Tan Brothers.")))
    }

    @Test("D4: a template prompt with passages linked to it (supporting and contrary) is still left out of every report section and the claim table")
    func linkedTemplatePromptLeftOut() async throws {
        let rig = try await CaseMapRig.make()
        let f = rig.f
        let prompt = "The loss claimed on [date] [did not happen as described / was exaggerated]."
        let a = try await f.file.addAllegation(caseID: f.caseID, text: prompt, actor: "Ada")
        _ = try await f.svc.linkEvidence(caseID: f.caseID, allegationID: a, evidenceRef: rig.a.version.uuidString, label: "Invoice A", stance: .supports, note: nil,
                                         passage: StudioEvidenceRef(sourceVersionID: rig.a.version, objectID: rig.a.object, blockID: rig.a.blocks[0],
                                                                    quote: "The invoice total was 500 dollars."), actor: "Ada")
        _ = try await f.svc.linkEvidence(caseID: f.caseID, allegationID: a, evidenceRef: rig.b.version.uuidString, label: "Invoice B", stance: .contradicts, note: nil,
                                         passage: StudioEvidenceRef(sourceVersionID: rig.b.version, objectID: rig.b.object, blockID: rig.b.blocks[0],
                                                                    quote: "The invoice total was 650 dollars."), actor: "Ada")
        let written = try await f.file.addAllegation(caseID: f.caseID, text: "The supplier was paid twice", actor: "Ada")
        _ = try await f.svc.linkEvidence(caseID: f.caseID, allegationID: written, evidenceRef: rig.a.version.uuidString, label: "Invoice A", stance: .supports, note: nil,
                                         passage: StudioEvidenceRef(sourceVersionID: rig.a.version, objectID: rig.a.object, blockID: rig.a.blocks[0],
                                                                    quote: "The invoice total was 500 dollars."), actor: "Ada")
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let report = CaseFileDocuments.caseFileReport(snap, by: "Ada")
        #expect(!report.contains("[date]") && !report.contains("did not happen as described"), "\(report.prefix(1500))")
        #expect(report.contains("from the template not yet written"))
        #expect(report.contains("The supplier was paid twice"), "a written issue is still reported")
        let csv = CaseFileDocuments.claimTableCSV(snap)
        #expect(!csv.contains("[date]") && csv.contains("The supplier was paid twice"))
    }

    // MARK: - D9

    @Test("D9: New case (⇧⌘N, a title only) does not take this Mac's region — the country is the confirmed one, else not stated; the region is only offered")
    func newCaseCountry() {
        let d = UserDefaults(suiteName: "NinePersonaD9-\(UUID().uuidString)") ?? .standard
        let draft = NewCaseDraft.start(defaults: d)
        #expect(draft.context.country == CaseCountry.unspecified)
        #expect(NewCaseDraft.offeredCountry(for: draft.context, defaults: d, locale: Locale(identifier: "en_IN")) == "IN")
        WorkingCountry.confirm("GB", d)
        let confirmed = NewCaseDraft.start(defaults: d)
        #expect(confirmed.context.country == "GB")
        #expect(NewCaseDraft.offeredCountry(for: confirmed.context, defaults: d, locale: Locale(identifier: "en_IN")) == nil)
        // No country: no country's procedure, and money in its own currency with neutral grouping (never "21,00,000").
        #expect(CaseConventions.caseLocale(language: "en", country: draft.context.country) == nil)
        #expect(FAMoney.format(2_100_000, currency: "", locale: nil).contains("2,100,000"))
        #expect(!FAMoney.format(2_100_000, currency: "", locale: nil).contains("21,00,000"))
    }

    // MARK: - D8

    @Test("D8: the p4 statement's refund credit of 118,000 takes the AI's refund kind, not a payment of the same amount")
    func refundIsNotMoneyOut() {
        let doc = UUID()
        func money(_ kind: String, _ quote: String) -> CaseAIRecord {
            CaseAIRecord(kind: .fact, text: "118000.00 (\(kind))", entityType: CaseAIRecord.moneyType, role: kind, relation: "118000.00",
                         quote: quote, document: doc, origin: "picture")
        }
        let records = [
            money("payment", "02/08/2025,NEFT/SHREE GANESH TRANSPORT/SGT-118,118000.00,,1850350.00"),
            money("payment", "05/08/2025,NEFT/SGT/SGT-118,118000.00,,1732350.00"),
            money("refund", "20/09/2025,NEFT CR/SHREE GANESH TRANSPORT/REFUND SGT-118,,118000.00,2473350.00"),
        ]
        #expect(CaseAIUnderstanding.classification(amount: "118000.00", document: doc,
                                                   quote: "20/09/2025,NEFT CR/SHREE GANESH TRANSPORT/REFUND SGT-118,,118000.00,2473350.00", in: records) == "refund")
        #expect(CaseAIUnderstanding.classification(amount: "118000.00", document: doc,
                                                   quote: "05/08/2025,NEFT/SGT/SGT-118,118000.00,,1732350.00", in: records) == "payment")
        #expect(CaseAIUnderstanding.classification(amount: "118000.00", document: doc, in: records) == nil, "the amount alone does not decide")
        #expect(CaseAIUnderstanding.classification(amount: "118000.00", document: doc, in: Array(records.prefix(2))) == "payment", "records that agree still decide")
    }
}

private extension CaseAllegation {
    static func testValue(text: String) -> CaseAllegation {
        CaseAllegation(id: UUID(), caseID: UUID(), sequence: 1, text: text, disposition: .pending, rationale: nil, decidedBy: nil, decidedAt: nil,
                       createdAt: Date())
    }
}
