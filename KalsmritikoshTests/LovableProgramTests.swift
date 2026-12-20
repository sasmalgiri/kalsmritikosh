//
//  LovableProgramTests.swift
//  KalsmritikoshTests
//
//  The "love it" programme (owner 2026-12-06, docs/LOVABLE_PROGRAM.md): each condition's checks.
//  L1 — the first 15 minutes: value before the plans, one way to start, honest introduction, a real "Settings ▸ Online".
//

import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@Suite("Love programme — L1 first 15 minutes")
struct LovableProgramTests {
    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test("L1: no whole-window paywall for a new person; a paid step opens the plans with its reason")
    func valueBeforePlans() {
        for e: Entitlement in [.notStarted, .unknown, .lapsed(reason: .expired)] {
            #expect(!e.leadsWithSubscriptionScreen, "\(e)")
        }
        #expect(!Entitlement.notStarted.allowsPaidUse, "paid steps still need a plan")
    }

    @Test("L1: no plan → a case opens; adding the person's own documents to it opens the plan sheet with its reason; the sample case never asks")
    @MainActor func plansOnFirstOwnDocuments() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("Matter"), .real(1), .real(1)])
        let cases = InvestigationCaseRepository(database: db)
        try await PaidUse.TestOverride.$entitlement.withValue(.notStarted) {
            try await PaidUse.TestOverride.$sample.withValue(false) {
                let c = try await cases.createCase(workspaceID: ws, title: "Was the supplier paid twice?", actor: "Ada", at: Date())
                #expect(c.status == .open, "a new person opens a case without a plan")
                #expect(PaidUse.refusal("add documents", importing: true) != nil, "their own documents are the paid step")
                #expect(PaidUse.refusal("edit the case file") != nil, "every other paid step is unchanged")
            }
        }
        // The case's "Add documents…" asks the plans first; with no plan the sheet opens with its reason.
        let center = PurchaseCenter(talksToStore: false)
        center.apply(.notStarted)
        #expect(!center.allowPaidAction("add documents", importing: true))
        #expect(center.paywallRequested == "add documents")
        #expect(PaywallWords.subscribeTitle("add documents") == "Subscribe to add documents")
        #expect(PaywallWords.neededReason("add documents").hasPrefix("A subscription is needed to add documents."))
        let adder = try Self.source("Kalsmritikosh/App/AppState+CaseDocuments.swift")
        #expect(adder.contains("allowPaidAction(\"add documents\", importing: true)"))
        let repo = try Self.source("Kalsmritikosh/Personas/Investigator/InvestigationCaseRepository.swift")
        #expect(!repo.contains("PaidUse.require(\"open a case\")"), "opening a case is free")
        // The sample case: working in it never asks for a plan.
        #expect(PaidUse.refusal("edit the case file", sample: true, entitlement: .notStarted) == nil)
        #expect(PaidUse.refusal("record money", sample: true, entitlement: .notStarted) == nil)
    }

    @Test("L1: the introduction's last page says what is really happening")
    @MainActor func honestDoneText() {
        #expect(OnboardingView.doneText(folders: 0, canRead: false).hasPrefix("You can try the sample case"))
        #expect(OnboardingView.doneText(folders: 1, canRead: true).hasPrefix("Your folder is being read"))
        let waiting = OnboardingView.doneText(folders: 1, canRead: false)
        #expect(waiting.hasPrefix("Your folder is saved") && waiting.contains("14-day free trial") && !waiting.contains("being read"))
    }

    @Test("L1: the texts that say \u{201C}Settings \u{25B8} Online\u{201D} point at a real Settings group; Home starts a new case")
    func pointersAreReal() throws {
        #expect(SettingsAnchor.allCases.contains(.online))
        let settings = try Self.source("Kalsmritikosh/UI/SettingsView.swift")
        #expect(settings.contains("settingsGroup(\"Online\", \"network\", anchor: .online)"))
        let home = try Self.source("Kalsmritikosh/UI/HomeView.swift")
        #expect(home.contains("AppDefaults.store.set(true, forKey: FirstCaseEntry.pendingKey)"), "Home's main button opens New case…")
        let intro = try Self.source("Kalsmritikosh/UI/OnboardingView.swift")
        #expect(!intro.contains("Text(\"What kalsmritikosh"), "one product name on the first screens")
    }

    @Test("L2: a case's tools list its six everyday tools first (Found in the documents leads); every other tool stays one click away under More tools")
    func everydayToolsFirst() {
        #expect(CaseMapTool.everyday == [.found, .money, .casePeople, .aiReview, .briefings, .closing])
        #expect(Set(CaseMapTool.everyday + CaseMapTool.more) == Set(CaseMapTool.listed), "nothing removed")
        #expect(CaseMapTool.allCases.allSatisfy { CaseMapTool.listed.contains($0.host) }, "a merged tool opens as a part of a listed one")
        #expect(Set(CaseMapTool.everyday).isDisjoint(with: CaseMapTool.more))
    }

    @Test("L2: the first screens speak plainly (no 'evidence-gated', 'grounded' or 'ingested' on Home and Ask)")
    func plainWordsOnTheCorePath() throws {
        for path in ["Kalsmritikosh/UI/HomeView.swift", "Kalsmritikosh/UI/AskView.swift"] {
            let text = try Self.source(path)
            for line in text.split(separator: "\n") where line.contains("Text(\"") || line.contains(".help(\"") || line.contains("Label(") {
                for word in ["evidence-gated", "Grounded", "ingested"] {
                    #expect(!line.contains(word), "\(path): \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
    }

    @Test("A1: dates found in the documents are offered in the chronology, in date order, minus those already added (matched by quote)")
    @MainActor func documentDatesOffered() {
        let v = UUID()
        func ev(_ day: Double, _ t: String, _ q: String?) -> StudioCaseEvent {
            StudioCaseEvent(date: Date(timeIntervalSince1970: day * 86_400), title: t, refs: [StudioEvidenceRef(sourceVersionID: v, quote: q)])
        }
        let events = [ev(20, "Second payment", "paid again on 21 Jan"), ev(10, "Invoice 77 issued", "Invoice 77 dated 11 Jan"), ev(15, "First payment", "paid on 16 Jan")]
        let shown = CaseChronologyTab.documentDates(events, alreadyAdded: ["paid on 16 Jan"])
        #expect(shown.map(\.title) == ["Invoice 77 issued", "Second payment"])
        let uncertain = StudioCaseEvent(date: Date(timeIntervalSince1970: 0), title: "x", refs: [], precision: .month)
        #expect(CaseChronologyTab.eventDate(uncertain).hasPrefix("about "))
    }

    @Test("A2: amounts found by the AI and by the rules are offered once, never one already recorded — for cases of any kind")
    func foundAmountsOffered() {
        let doc = UUID(), version = UUID()
        // A family-history case and an insurance claim: the same finder, nothing about the case's kind.
        let ai = CaseFoundAmounts.fromAI([SecondReviewFixesTests.rec("£250", "Mary Hale", "St Anne's Parish", "3 May 1891", ref: "Burial fee",
                                                                     quote: "paid £250 for the burial", doc: doc)],
                                         versionOf: [doc: version], names: [doc: "parish-register.pdf"])
        #expect(ai.count == 1 && ai[0].payer == "Mary Hale" && ai[0].date == "1891-05-03" && ai[0].sourceVersionID == version && ai[0].finder == .ai)
        let rules = CaseFoundAmounts.fromRules([StudioCaseValue(value: "£250", label: "amount", refs: [StudioEvidenceRef(sourceVersionID: version, quote: "paid £250 for the burial")]),
                                                StudioCaseValue(value: "$4,800", label: "amount", refs: [StudioEvidenceRef(sourceVersionID: UUID(), quote: "claim settled at $4,800")])])
        let offered = CaseFoundAmounts.offered(ai: ai, rules: rules, existing: [])
        #expect(offered.map(\.amountText) == ["£250", "$4,800"], "the rules' £250 from the same passage is not offered twice: \(offered.map(\.amountText))")
        let input = offered[0].input
        #expect(input.kind == .unclassified && input.quote == "paid £250 for the burial" && input.description?.contains("found by AI") == true)
    }

    @Test("A3: the same amount to the same payee, or under one reference, on different days is flagged; one payment in two documents on one day is not")
    func amountsThatRepeat() async throws {
        let f = try await CaseFileTests.fixture(title: "Contractor dispute")
        func add(_ amount: String, payee: String?, ref: String?, day: String) async throws {
            var i = CaseMoneyRecordInput(kind: .payment, amountText: amount); i.date = day; i.payeeName = payee; i.reference = ref
            _ = try await f.file.recordMoney(caseID: f.caseID, i, actor: "Ada")
        }
        try await add("USD 1,200", payee: "Northside Roofing", ref: "INV-77", day: "2026-02-01")
        try await add("USD 1,200", payee: "Northside Roofing", ref: "INV-77", day: "2026-02-19")   // the same invoice again
        try await add("USD 300", payee: "Lumber Co", ref: nil, day: "2026-02-03")
        try await add("USD 300", payee: "Lumber Co", ref: nil, day: "2026-02-03")                    // the same day: not a repeat
        let ledger = try await f.file.moneyLedger(caseID: f.caseID)
        let repeats = CaseFoundAmounts.repeats(ledger.records)
        #expect(repeats.count == 2, "by reference and by payee: \(repeats.map(\.basis))")
        #expect(repeats.allSatisfy { $0.days == ["2026-02-01", "2026-02-19"] && $0.records.count == 2 })
        #expect(!repeats.contains { $0.basis.contains("Lumber") })
    }

    // MARK: Readers (owner 2026-12-06: "put all readers on … whatever the user puts goes through them")

    @Test("R1: Messages and browser-history copies are read by default; this Mac's own live store never is")
    @MainActor func readersOnLiveStoresSkipped() {
        let saved = (AppDefaults.store.object(forKey: "kalsmritikosh.feature.imessageLoader.enabled"), AppDefaults.store.object(forKey: "kalsmritikosh.feature.browserHistory.enabled"))
        defer {
            AppDefaults.store.set(saved.0, forKey: "kalsmritikosh.feature.imessageLoader.enabled")
            AppDefaults.store.set(saved.1, forKey: "kalsmritikosh.feature.browserHistory.enabled")
        }
        AppDefaults.store.removeObject(forKey: "kalsmritikosh.feature.browserHistory.enabled")
        #expect(FeatureFlags.shared.browserHistoryLoaderEnabled, "on when never switched")
        let home = "/Users/ada"
        #expect(LiveSystemData.isOwnLiveStore(URL(fileURLWithPath: home + "/Library/Messages/chat.db"), home: home))
        #expect(LiveSystemData.isOwnLiveStore(URL(fileURLWithPath: home + "/Library/Application Support/Google/Chrome/Default/History"), home: home))
        #expect(!LiveSystemData.isOwnLiveStore(URL(fileURLWithPath: home + "/Cases/Laptop image/Library/Messages/chat.db"), home: home), "a copy from a device is read")
    }

    @Test("R2/R3: WhatsApp _chat.txt and Android lines are conversations; .m4v, .gif and .bmp reach their readers")
    func whatsappAndNewTypes() throws {
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/_chat.txt")) == .chatExport)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/WhatsApp Chat - Ravi.txt")) == .chatExport)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/clip.m4v")) == .mp4)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/scan.gif")) == .png && SourceType.detect(from: URL(fileURLWithPath: "/x/scan.bmp")) == .png)
        let android = """
        12/03/25, 09:12 - Messages and calls are end-to-end encrypted. Tap to learn more.
        12/03/25, 09:13 - Ravi: Did the payment go?
        12/03/25, 09:15 - Meera: Yes, sent ₹40,000 this morning
        13/03/25, 18:02 - Ravi: Thanks
        """
        let export = TextChatExportMapper().map(data: Data(android.utf8), filename: "WhatsApp Chat with Ravi.txt")
        let said = export.records.filter { $0.authorHandle != nil }
        #expect(said.map(\.authorHandle) == ["Ravi", "Meera", "Ravi"], "\(export.records.map(\.body)) \(export.warnings)")
        #expect(said.allSatisfy { $0.timestamp != nil }, "13/03 decides day-first")
        #expect(export.records.contains { $0.authorHandle == nil && $0.body.contains("end-to-end") }, "the notice is the platform's, not a person's")
    }

    @Test("R6: a chosen folder adds every file inside it (hidden files skipped), in a stable order")
    func foldersExpand() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("r6-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sub"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["b.txt", "sub/a.pdf", ".hidden"] { try Data("x".utf8).write(to: dir.appendingPathComponent(name)) }
        let single = dir.appendingPathComponent("b.txt")
        let files = AppState.expandingFolders([dir, single]).map(\.lastPathComponent)
        #expect(files == ["b.txt", "a.pdf", "b.txt"], "\(files)")
    }

    @Test("P2: a long recording is cut into overlapping 5-minute pieces; each word is kept once on the recording's clock; a failed piece is a stated gap")
    func longRecordingPieces() {
        #expect(PiecedTranscriber.pieces(duration: 300).count == 1, "short recordings go whole")
        let hour = PiecedTranscriber.pieces(duration: 3_600)
        #expect(hour.count == 12 && hour[0].keepFrom == 0 && hour.last?.keepTo == 3_600)
        #expect(hour[1].start == 297 && hour[1].keepFrom == 300 && hour[1].end == 603, "3 seconds of overlap each side")
        #expect(zip(hour, hour.dropFirst()).allSatisfy { $0.keepTo == $1.keepFrom }, "kept ranges tile the recording")
        let pieces = PiecedTranscriber.pieces(duration: 900)
        // A sentence at 299–301 s lies in the overlap: read by pieces 1 and 2, kept once (its middle is 300 → piece 2).
        let first = [ASRSegment(start: 10, end: 12, text: "Opening", confidence: 0.9), ASRSegment(start: 299, end: 301, text: "Across the cut", confidence: 0.9)]
        let second = [ASRSegment(start: 2, end: 4, text: "Across the cut", confidence: 0.9), ASRSegment(start: 100, end: 102, text: "Middle", confidence: 0.9)]
        let merged = PiecedTranscriber.merge([(pieces[0], first), (pieces[1], second), (pieces[2], nil)])
        #expect(merged.map(\.text) == ["Opening", "Across the cut", "Middle", "[not transcribed 10:00–15:00]"], "\(merged.map(\.text))")
        #expect(merged[2].start == 397, "the second piece's clock is shifted back to the recording's")
    }

    @Test("LANG: text recognition reads English first, then the Mac's own languages that Vision supports — never a guess")
    func ocrLanguages() {
        let langs = VisionOCR.defaultLanguages
        #expect(langs.first == "en-US" && Set(langs).count == langs.count, "\(langs)")
    }

    @Test("Track B: More tools lists the investigation tools; specialist and duplicate screens appear on 'Show all tools' and stay in the palette")
    @MainActor func moreToolsSimplified() {
        let all = Destination.Group.allCases.filter(\.inMoreTools).flatMap(\.items)
        let listed = MoreToolsView.listed(all, showAll: false)
        #expect(!listed.contains(.story) && !listed.contains(.sopBoard) && !listed.contains(.gnStudio))
        #expect(listed.contains(.timeline) && listed.contains(.fundFlow) && listed.contains(.hrStudio) && listed.contains(.siuStudio))
        // Track B merges (2026-12-09): a merged screen is listed once, as its host; nothing is removed — every screen is
        // listed itself or reached as a part of the listed screen it was merged into.
        let everything = Set(MoreToolsView.listed(all, showAll: true))
        for d in all { #expect(MoreToolsView.reachable(d, in: everything), "\(d.rawValue) reachable from Show all tools") }
        let palette = Set(PaletteCatalog.entries().map(\.id))
        for d in MoreToolsView.specialist { #expect(palette.contains("go.\(d.rawValue)"), "\(d.rawValue) still in the palette") }
    }

    @Test("LN29: a privileged mark on one version of a document applies to its later versions; another document is untouched; withdrawing it clears both")
    func privilegeCarriesAcrossVersions() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ln29-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = try Database(url: dir.appendingPathComponent("db.sqlite"))
        try await SchemaMigrations.migrate(db)
        let logical = UUID(), v1 = UUID(), v2 = UUID(), other = UUID()
        func version(_ id: UUID, logical: UUID, current: Bool) async throws {
            try await db.exec("INSERT INTO files (id, url, source_type, availability) VALUES (?,?,?,?);",
                              [.uuid(id), .text("file:///x/\(id.uuidString)"), .text("txt"), .text("available")])
            try await db.exec("""
                INSERT INTO source_versions (id, logical_source_id, content_hash, valid_from, is_current, created_at,
                    filename, detected_type, detection_basis, size_bytes, custody_mode, preservation_status, intake_recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(logical), .text(String(repeating: "a", count: 64)), .real(100), .integer(current ? 1 : 0), .real(100),
                      .text("memo.txt"), .text("txt"), .text("magicBytes"), .integer(1), .text("referenced"), .text("referenceRecorded"), .real(100)])
        }
        try await version(v1, logical: logical, current: false)
        try await version(v2, logical: logical, current: true)
        try await version(other, logical: other, current: true)
        let repo = SensitiveScopeRepository(database: db)
        let mark = try await SensitiveScopeMutationService(repository: repo).markPrivileged(sourceVersionID: v1, reason: "Counsel's advice", actor: "Ada", at: Date())
        func privileged(_ id: UUID) async throws -> Bool {
            if case .resolved(let l) = try await repo.effectiveLabel(for: SensitiveScopeTarget(kind: .sourceVersion, id: id)) { return l.privileged }
            return false
        }
        let p1 = try await privileged(v1), p2 = try await privileged(v2), po = try await privileged(other)
        #expect(p1 && p2, "the changed file read again keeps its privilege")
        #expect(!po)
        try await SensitiveScopeMutationService(repository: repo).revoke(assignmentID: mark.id, revokedBy: "Ada", reason: "Not privileged after all", at: Date())
        let after = try await privileged(v2)
        #expect(!after)
    }

    @Test("L3: a Markdown table is a real table in Word (header repeated) and aligned columns in the PDF; a table too wide becomes labelled rows; no cell is cut")
    func reportTables() throws {
        let md = "# Case\n\n| Day | Kind | Amount |\n|---|---|---|\n| 2026-03-04 | Payment | USD 500 |\n| 2026-03-09 | Payment | USD 500 |\n\nAfter the table.\n"
        let blocks = CaseReportDocumentRenderer.blocks(md)
        #expect(blocks.contains(.table([["Day", "Kind", "Amount"], ["2026-03-04", "Payment", "USD 500"], ["2026-03-09", "Payment", "USD 500"]])))
        let docx = CaseReportDocumentRenderer.docx(md, paper: .a4)
        let xml = String(decoding: try ZIPReader(data: docx).read("word/document.xml"), as: UTF8.self)
        #expect(xml.contains("<w:tbl>") && xml.contains("<w:tblHeader/>") && !xml.contains("|---"))
        #expect(CaseReportDocumentRenderer.activeContent(docx, format: .docx).isEmpty)
        let pdf = try #require(CaseReportDocumentRenderer.pdf(md, paper: .a4))
        let text = try #require(CaseReportDocumentRenderer.pdfText(pdf))
        #expect(text.contains("USD 500") && text.contains("After the table.") && !text.contains("|"))
        // Too wide for the page: each row becomes "Header: value" pairs, every value kept whole.
        let long = String(repeating: "Northside Roofing and Building Supplies ", count: 4)
        let wide = "| Payee | Reference | Note |\n|---|---|---|\n| \(long) | INV-77 | \(long) |\n"
        let widePDF = try #require(CaseReportDocumentRenderer.pdf(wide, paper: .a4))
        let wideText = try #require(CaseReportDocumentRenderer.pdfText(widePDF)).replacingOccurrences(of: "\n", with: " ")
        #expect(wideText.contains("Reference: INV-77"))
    }

    @Test("A11: a statement read from a PDF (columns set apart by spaces) is read by position — the blank debit or credit stays blank; a page's title and footer are not rows; a day line that does not fit is named")
    func statementFromReadText() {
        let text = """
        Harbour Bank — Statement of account                         Page 1 of 1
        Date          Description                     Reference      Debit        Credit
        2026-03-04    Payment to Northside Roofing    INV-77         1,000.00
        2026-03-06    Refund from Northside                                        250.00
        2026-03-09    Payment to Northside Roofing    INV-77         1,000.00
        Closing figures are shown on the next page    Thank you for banking with us
        """
        let rows = CaseMoneyStatementParser.rows(text)
        #expect(rows.count == 3)
        #expect(rows.first?.date == "2026-03-04" && rows.first?.debit == "1,000.00" && rows.first?.credit == nil)
        #expect(rows.first?.description == "Payment to Northside Roofing" && rows.first?.reference == "INV-77")
        #expect(rows[1].debit == nil && rows[1].credit == "250.00" && rows[1].reference == nil)
        #expect(CaseMoneyStatementParser.problems(text).isEmpty)
        // Delimited files read exactly as before (a comma inside an amount is not a column there).
        let csv = "Date,Description,Debit,Credit\n2026-03-04,Payment,\"1,000.00\",\n"
        #expect(CaseMoneyStatementParser.rows(csv).first?.debit == "1,000.00")
        // A day line with two cells under one heading is not guessed: it is named.
        let crowded = "Date      Description      Debit      Credit\n2026-03-04  A  B  C  D  E\n"
        #expect(CaseMoneyStatementParser.rows(crowded).isEmpty)
        #expect(!CaseMoneyStatementParser.problems(crowded).isEmpty)
    }

    @Test("L2: “Ask about this case” asks over the case (the case-scoped Ask in a panel), with the full screen one click away")
    func askInsideTheCase() throws {
        let view = try Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        // Persona walk follow-up 2026-12-08: in the case's own word ("Ask about this matter"); "Ask about this case" for an investigator.
        #expect(view.contains("Button { askingHere = true } label: { Label(caseWords.askCaseLabel"))
        #expect(ShellWords.for(.investigator).askCaseLabel == "Ask about this case")
        #expect(view.contains("AskView(caseScope: AskCaseScope(caseID: s.caseHeader.id, workspaceID: s.caseHeader.workspaceID, title: s.caseHeader.title),"))
        // Gap review E01: "Open in Search" carries this case and the question typed (GapReviewE01Tests).
        #expect(view.contains("Button(\"Open in Search\") {"))
        #expect(view.contains("appState.pendingSearchHandoff = SearchHandoff(caseID: s.caseHeader.id, query: askDraft, mode: .ask)"))
    }

    /// GUI walk 2026-12-15 (candidate 6985bbe0): with AI on, a question in the case's Ask panel waited forever at
    /// "Reconstructing from your archive…" — the case's permission sheet was asked of the window root, which cannot show a
    /// sheet while the Ask panel (a sheet, since L2) is up. The panel hosts the permission sheets; the root stands down.
    @Test("L2 regression: the case's permission sheet is shown over the Ask panel, not asked of the window root behind it")
    @MainActor
    func askPanelHostsThePermissionSheets() throws {
        let view = try Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        let ask = try #require(view.range(of: "AskView(caseScope: AskCaseScope(caseID: s.caseHeader.id"))
        let host = try #require(view.range(of: ".modifier(ConsentSheets(nested: true))"))
        let nextSheet = try #require(view.range(of: ".sheet(item: Binding(get: { model.issueRequest }"))
        #expect(ask.upperBound < host.lowerBound && host.upperBound < nextSheet.lowerBound, "inside the Ask panel's content")
        let app = try Self.source("Kalsmritikosh/KalsmritikoshApp.swift")
        #expect(app.contains(".modifier(ConsentSheets())"))
        // Who presents: every nested host (the walked behaviour); the root only while no nested host is open.
        #expect(ConsentSheetHosts.presents(nested: false, nestedOpen: 0))
        #expect(!ConsentSheetHosts.presents(nested: false, nestedOpen: 1))
        #expect(ConsentSheetHosts.presents(nested: true, nestedOpen: 2))
        // Who may decline on dismiss: only the innermost nested host, or the root when none is open — a copy that could
        // not be shown (its sheet slot taken) never answers "Not now" for the person.
        let outer = UUID(), inner = UUID()
        #expect(ConsentSheetHosts.declines(nested: false, host: nil, innermost: nil))
        #expect(!ConsentSheetHosts.declines(nested: false, host: nil, innermost: outer))
        #expect(ConsentSheetHosts.declines(nested: true, host: outer, innermost: outer))
        #expect(!ConsentSheetHosts.declines(nested: true, host: outer, innermost: inner))
        let hosts = ConsentSheetHosts()
        hosts.opened(outer); #expect(hosts.nestedOpen == 1 && hosts.innermost == outer)
        hosts.opened(inner); #expect(hosts.nestedOpen == 2 && hosts.innermost == inner)
        hosts.closed(inner); #expect(hosts.innermost == outer)
        hosts.closed(outer); hosts.closed(outer); #expect(hosts.nestedOpen == 0 && hosts.innermost == nil)
    }

    /// Audit 2026-12-15 (after the Ask panel fix 9844803d): every sheet of the Mac app from which an action can ask for an
    /// AI permission (outbound send, case read, import, archive question) while the sheet is up hosts the permission
    /// sheets itself — a window shows one sheet at a time, so the root's copy could never appear and the action would
    /// wait forever. Each entry: the file and the text that opens the sheet's content; the host must follow it before the
    /// file's next sheet or popover.
    @Test("Every sheet that can ask for an AI permission hosts the permission sheets; close-then-run sheets start after closing")
    func everyAIStartingSheetHostsThePermissionSheets() throws {
        let host = ".modifier(ConsentSheets(nested: true))"
        let sites: [(file: String, content: String, why: String)] = [
            ("Kalsmritikosh/UI/CaseFileView.swift", "AskView(caseScope: AskCaseScope(caseID: s.caseHeader.id", "case question → case read, outbound"),
            ("Kalsmritikosh/UI/LibraryView.swift", "TopicReconstructionSheet(topic: topic)", "story of a topic on open → archive question"),
            ("Kalsmritikosh/UI/AskView.swift", "InvestigationSheet(", "Investigate → archive question"),
            ("Kalsmritikosh/UI/SavedQueriesView.swift", "SavedQueryInvestigationSheet(", "re-investigate → archive question"),
            ("Kalsmritikosh/UI/SourcesView.swift", "OnlineToolsView()", "capture, transcription, lookups → outbound"),
            ("Kalsmritikosh/UI/RootView.swift", "ToolHubView(hub: $0)", "DEVONthink import, capture, notes → import; alerts → outbound"),
            ("Kalsmritikosh/UI/RootView.swift", "ImportQueueView(queue: appState.importQueue)", "a queued import's next round → import"),
            ("Kalsmritikosh/UI/NavigationAreas.swift", "ImportQueueView(queue: appState.importQueue)", "a queued import's next round → import"),
            ("Kalsmritikosh/UI/CaseMapWorkspaceView.swift", "CaseMethodReviewSheet(target: t", "AI method review → case read"),
            ("Kalsmritikosh/UI/CaseMapWorkCommands.swift", "CaseMethodReviewSheet(target: t", "AI method review → case read"),
            ("Kalsmritikosh/UI/CaseMapWorkspaceView.swift", "CaseMapDrawStorySheet(", "Draw the story, send and run → case read"),
            ("Kalsmritikosh/UI/CaseMapWorkspaceView.swift", "CaseMapToolsPanel(model: model", "case assistant → case read"),
            ("Kalsmritikosh/UI/PersonaJobsView.swift", "JobResultView(model: JobResultModel(", "save query and re-run → case read, outbound"),
        ]
        var perFile: [String: Int] = [:]
        for site in sites {
            let text = try Self.source(site.file)
            let start = try #require(text.range(of: site.content), "\(site.file): \(site.content)")
            let rest = text[start.upperBound...]
            let next = [rest.range(of: ".sheet("), rest.range(of: ".popover(")].compactMap { $0?.lowerBound }.min() ?? rest.endIndex
            #expect(rest[..<next].contains(host), "\(site.file): the sheet with \(site.content) (\(site.why)) does not host the permission sheets")
            perFile[site.file, default: 0] += 1
        }
        // No host outside the list (a new one must be listed here with its reason), and none removed.
        for (file, n) in perFile {
            let text = try Self.source(file)
            #expect(text.components(separatedBy: host).count - 1 == n, "\(file): hosts != listed sheets")
        }
        // Sheets that close and then start AI work start it after the sheet has gone (onDismiss), so the root presents.
        let jobs = try Self.source("Kalsmritikosh/UI/PersonaJobsView.swift")
        #expect(jobs.contains("onRun: { runAfterRunner = job }") && jobs.contains(".sheet(item: $runnerJob, onDismiss: {"))
        let conflicts = try Self.source("Kalsmritikosh/UI/CaseContradictionsSection.swift")
        #expect(conflicts.contains(".sheet(isPresented: $showingAILook, onDismiss: {") && conflicts.contains("runAILookAfterSheet = true"))
        #expect(!conflicts.contains("showingAILook = false\n                Task { await runAILook() }"))
    }

    @Test("L5: 'This answer is wrong' is kept beside the answer (fixed, removed with it), needs what is wrong, and exports as a safe CSV")
    func answerWrongReports() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let ledger = AnswerLedgerRepository(database: db)
        let answerID = UUID()
        try await db.exec("INSERT INTO answers (id, question, answer_state, body, created_at) VALUES (?, 'How much was paid?', 'verified', 'USD 1,000', 1);", [.uuid(answerID)])
        await #expect(throws: (any Error).self) {
            try await ledger.recordFeedback(answerID: answerID, question: "How much was paid?", answer: "USD 1,000", whatIsWrong: "  ", shouldSay: nil, reporter: "Ada")
        }
        try await ledger.recordFeedback(answerID: answerID, question: "How much was paid?", answer: "USD 1,000", whatIsWrong: "It was paid twice",
                                        shouldSay: "=USD 2,000 in two payments", reporter: "Ada", at: Date(timeIntervalSince1970: 100))
        let items = try await ledger.feedback()
        #expect(items.count == 1 && items.first?.whatIsWrong == "It was paid twice" && items.first?.reporter == "Ada")
        let csv = AnswerLedgerRepository.feedbackCSV(items)
        #expect(csv.hasPrefix("\"Reported\",\"By\",\"Question\"") && csv.contains("It was paid twice") && !csv.contains("\"=USD"), "a formula-like cell is written as text")
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE answer_feedback SET what_is_wrong = 'x';", []) }
        try await db.exec("DELETE FROM answers WHERE id = ?;", [.uuid(answerID)])
        #expect(try await ledger.feedback().isEmpty, "removed with its answer")
        let ask = try Self.source("Kalsmritikosh/UI/AskView.swift")
        #expect(ask.contains("Label(\"This answer is wrong…\"") && ask.contains("recordFeedback("))
    }

    @Test("Accountant: statement dates in the statement's own style become days (day-first or month-first from the statement's other dates); an ambiguous one is kept as written, not guessed")
    func statementDateStyles() {
        let dayFirst = "Date,Description,Debit,Credit\n03/04/2026,Payment A,100.00,\n13/04/2026,Payment B,200.00,\n"
        let rows = CaseMoneyStatementParser.rows(dayFirst)
        #expect(rows.map(\.date) == ["2026-04-03", "2026-04-13"], "\(rows.map(\.date))")
        let monthFirst = "Date,Description,Debit,Credit\n03/04/2026,Payment A,100.00,\n03/14/2026,Payment B,200.00,\n"
        #expect(CaseMoneyStatementParser.rows(monthFirst).map(\.date) == ["2026-03-04", "2026-03-14"])
        let named = "Date,Description,Debit,Credit\n3 Apr 2026,Payment A,100.00,\n"
        #expect(CaseMoneyStatementParser.rows(named).first?.date == "2026-04-03")
        let ambiguous = "Date,Description,Debit,Credit\n03/04/2026,Payment A,100.00,\n05/06/2026,Payment B,200.00,\n"
        let a = CaseMoneyStatementParser.rows(ambiguous)
        #expect(a.allSatisfy { $0.date == nil } && a.first?.dateText == "03/04/2026", "kept as written: \(a.map(\.date))")
        #expect(CaseMoneyStatementParser.rows("Date,Description,Debit,Credit\n2026-03-04,X,1.00,\n").first?.date == "2026-03-04")
    }
}

// MARK: - L8 "It feels finished" (2026-12-07)
//
// Source scans over Kalsmritikosh/UI (and, for names and counts, App, Core and the user documents): an icon-only button
// has a VoiceOver label; a row that opens on a click also opens from VoiceOver and the keyboard; a bare "No … yet" says
// what to do next; user-facing text has no internal word; one product name; one count of professions everywhere.
// A technical word that must stay (developer diagnostics, a mode's own name) carries `// jargon-ok: <why>` on its line,
// the waiver the RC-8 guard (ci/guards/ui-language-contract.sh) already uses.

extension LovableProgramTests {
    static let l8Root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// Every Swift file under the given source folders, as (repo-relative path, text), in path order.
    static func l8Sources(_ dirs: [String]) -> [(path: String, text: String)] {
        var out: [(path: String, text: String)] = []
        for dir in dirs {
            let base = l8Root.appendingPathComponent(dir)
            guard let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension == "swift" {
                if let s = try? String(contentsOf: url, encoding: .utf8) {
                    out.append((path: dir + "/" + String(url.path.dropFirst(base.path.count + 1)), text: s))
                }
            }
        }
        return out.sorted { $0.path < $1.path }
    }

    static let l8UI = l8Sources(["Kalsmritikosh/UI"])

    /// The line with its `\( … )` interpolations removed (balanced parentheses), so code inside a literal is not read as words.
    static func l8WithoutInterpolations(_ line: String) -> String {
        var out = ""
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            if chars[i] == "\\", i + 1 < chars.count, chars[i + 1] == "(" {
                var depth = 0
                var j = i + 1
                while j < chars.count {
                    if chars[j] == "(" { depth += 1 } else if chars[j] == ")" { depth -= 1; if depth == 0 { break } }
                    j += 1
                }
                i = j + 1
                continue
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    static func l8Matches(_ pattern: String, _ text: String, options: NSRegularExpression.Options = []) -> [NSTextCheckingResult] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    static func l8IsComment(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return t.hasPrefix("//") || t.hasPrefix("*") || t.hasPrefix("/*")
    }

    /// The sentence-like string literals on a code line (they hold a space): not comments, log lines, identifiers,
    /// preference keys, symbol names, SQL or waived lines.
    static func l8UserLiterals(_ line: String) -> [String] {
        if l8IsComment(line) { return [] }
        for skip in ["KalsmritikoshLog", "AtlasLog", "accessibilityIdentifier", "forKey", "systemName:", "UserDefaults",
                     "jargon-ok", "SELECT ", "<!--"] where line.contains(skip) { return [] }
        let code = l8WithoutInterpolations(line).components(separatedBy: " //")[0]
        let literals: [String] = l8Matches(#""((?:[^"\\]|\\.)*)""#, code).compactMap { m in
            Range(m.range(at: 1), in: code).map { String(code[$0]) }
        }
        return literals.filter { $0.trimmingCharacters(in: .whitespaces).contains(" ") }
    }

    /// The internal words a person should never have to learn to use the app.
    static let l8Jargon = #"\bledgers?\b|\bingest\w*|\bevidence-gated\b|\bgrounded\b|\bknowledge ?objects?\b|\bKOs?\b|\bchunks?\b|"#
        + #"\bembeddings?\b|\bpersonas?\b|kalsmritikosh|atlas chronica|investigator workbench|\bcanonical\b|\benrichment\b|\bschema\b"#

    @Test("L8: user-facing text in the UI uses plain words — no ledger, ingest, KO, chunk, embedding, grounded, canonical, enrichment, schema or persona (technical lines carry a visible waiver)")
    func l8PlainWordsEverywhere() {
        var hits: [String] = []
        for file in Self.l8UI {
            for (n, line) in file.text.components(separatedBy: "\n").enumerated() {
                for literal in Self.l8UserLiterals(line) where !Self.l8Matches(Self.l8Jargon, literal, options: .caseInsensitive).isEmpty {
                    hits.append("\(file.path):\(n + 1): \(literal.prefix(120))")
                }
            }
        }
        #expect(hits.isEmpty, "internal words on user screens (plain words, or `// jargon-ok: <why>` for developer diagnostics):\n\(hits.joined(separator: "\n"))")
        // The scan is live: it reads every UI file, sees the waived lines, and catches a planted word.
        #expect(Self.l8UI.count > 150)
        #expect(Self.l8UI.contains { $0.text.contains("// jargon-ok: developer diagnostics") })
        #expect(Self.l8UserLiterals("Text(\"Run \\(x) to ingest the folder\")") == ["Run  to ingest the folder"])
        #expect(Self.l8UserLiterals("Text(\"\\(count) on \\(a.b(\"c d\"))\")").allSatisfy { Self.l8Matches(Self.l8Jargon, $0).isEmpty })
    }

    /// The text inside the braces that open at `open` (an index of "{"), and the index of the closing brace.
    static func l8Closure(_ u: [UInt16], _ open: Int) -> (body: String, end: Int)? {
        var depth = 0
        for j in open..<u.count {
            if u[j] == 123 {
                depth += 1
            } else if u[j] == 125 {
                depth -= 1
                if depth == 0 { return (String(decoding: u[(open + 1)..<j], as: UTF16.self), j) }
            }
        }
        return nil
    }

    /// The buttons whose label is only an image: their line, label and what follows the button (its modifiers).
    static func l8IconOnlyButtons(_ text: String) -> [(line: Int, label: String, modifiers: String)] {
        let u = Array(text.utf16)
        func skipSpace(_ i: Int) -> Int {
            var k = i
            while k < u.count, u[k] == 32 || u[k] == 9 || u[k] == 10 { k += 1 }
            return k
        }
        func labelAfter(_ e: Int) -> (body: String, end: Int)? {
            let k = skipSpace(e + 1)
            guard k < u.count else { return nil }
            let rest = String(decoding: u[k..<min(u.count, k + 12)], as: UTF16.self)
            guard rest.hasPrefix("label:") else { return nil }
            let b = skipSpace(k + 6)
            return b < u.count && u[b] == 123 ? l8Closure(u, b) : nil
        }
        var out: [(line: Int, label: String, modifiers: String)] = []
        for m in l8Matches(#"\bButton\s*(\(|\{)"#, text) {
            let i = m.range(at: 1).location
            var label: (body: String, end: Int)?
            if u[i] == 40 {   // "("
                let head = String(decoding: u[i..<min(u.count, i + 200)], as: UTF16.self)
                if head.range(of: #"^\(\s*""#, options: .regularExpression) != nil
                    || head.range(of: #"^\(\s*(LocalizedStringKey|String)?\("#, options: .regularExpression) != nil { continue }
                let isAction = head.range(of: #"^\(\s*action:"#, options: .regularExpression) != nil
                var depth = 0
                var j = i
                while j < u.count {
                    if u[j] == 40 { depth += 1 } else if u[j] == 41 { depth -= 1; if depth == 0 { break } }
                    j += 1
                }
                let k = skipSpace(j + 1)
                guard k < u.count, u[k] == 123, let first = l8Closure(u, k) else { continue }
                label = isAction ? first : labelAfter(first.end)
            } else if let first = l8Closure(u, i) {
                label = labelAfter(first.end)
            }
            guard let l = label else { continue }
            let body = l.body.trimmingCharacters(in: .whitespacesAndNewlines)
            guard body.hasPrefix("Image("), !body.contains("Text("), !body.contains("Label(") else { continue }
            // The button's own modifiers: the rest of the closing line, then the lines that start with "." or "}" (and
            // the inside of a modifier's closure, such as a popover's content).
            let tail = String(decoding: u[(l.end + 1)..<min(u.count, l.end + 1500)], as: UTF16.self).components(separatedBy: "\n")
            var modifiers = tail.first ?? ""
            var depth = 0
            for line in tail.dropFirst() {
                let t = line.trimmingCharacters(in: .whitespaces)
                guard depth > 0 || t.hasPrefix(".") || t.hasPrefix("}") || t.hasPrefix("//") else { break }
                modifiers += "\n" + line
                depth += line.filter { $0 == "{" }.count - line.filter { $0 == "}" }.count
            }
            let lineNo = String(decoding: u[0..<m.range.location], as: UTF16.self).components(separatedBy: "\n").count
            out.append((line: lineNo, label: body, modifiers: modifiers))
        }
        return out
    }

    @Test("L8: every button whose label is only an icon has a VoiceOver label (Label(…).labelStyle(.iconOnly) or .accessibilityLabel)")
    func l8IconButtonsLabelled() {
        var missing: [String] = []
        var seen = 0
        for file in Self.l8UI {
            for b in Self.l8IconOnlyButtons(file.text) {
                seen += 1
                if !(b.label + b.modifiers).contains(".accessibilityLabel(") { missing.append("\(file.path):\(b.line): \(b.label.prefix(80))") }
            }
        }
        #expect(missing.isEmpty, "icon-only buttons without a VoiceOver label:\n\(missing.joined(separator: "\n"))")
        #expect(seen >= 4, "the scan finds the icon-only buttons (Back, Forward, the header icons, the advice chevron)")
        // The scan itself catches an unlabelled one and passes a labelled one.
        let unlabelled = Self.l8IconOnlyButtons("Button(action: go) {\n    Image(systemName: \"chevron.backward\")\n}\n.help(\"Back\")\n")
        let labelled = Self.l8IconOnlyButtons("Button { go() } label: {\n    Image(systemName: \"gear\")\n}\n.buttonStyle(.plain)\n.accessibilityLabel(\"Settings\")\n")
        #expect(unlabelled.count == 1 && unlabelled.first?.modifiers.contains(".accessibilityLabel(") == false)
        #expect(labelled.count == 1 && labelled.first?.modifiers.contains(".accessibilityLabel(\"Settings\")") == true)
    }

    @Test("L8: a row that opens on a click also opens from VoiceOver and the keyboard (an accessibility action beside every tap)")
    func l8TapRowsReachable() {
        var missing: [String] = []
        var seen = 0
        for file in Self.l8UI {
            let lines = file.text.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains(".onTapGesture") && !Self.l8IsComment(line) {
                seen += 1
                let near = lines[i..<min(lines.count, i + 9)].joined(separator: "\n")
                let before = lines[max(0, i - 3)..<i].joined(separator: "\n")
                // A dimmed backdrop that closes an overlay is not a control (the overlay has its own close button).
                if near.contains(".accessibilityAction") || before.contains("Color.black.opacity") { continue }
                missing.append("\(file.path):\(i + 1)")
            }
        }
        #expect(seen >= 8)
        #expect(missing.isEmpty, "click-only rows (add .accessibilityAction with the same effect):\n\(missing.joined(separator: "\n"))")
    }

    @Test("L8: a bare \u{201C}No … yet\u{201D} on a screen says what to do next (in its own words or in the line under it)")
    func l8EmptyStatesNameNextStep() {
        var bare: [String] = []
        var seen = 0
        for file in Self.l8UI {
            let lines = file.text.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where !Self.l8IsComment(line) {
                for m in Self.l8Matches(#"Text\("((?:No|Nothing)\b[^"]*)"\)"#, line) {
                    guard let r = Range(m.range(at: 1), in: line) else { continue }
                    let t = String(line[r])
                    seen += 1
                    guard t.range(of: #"\byet\.?$"#, options: .regularExpression) != nil else { continue }   // only the bare headline
                    let before = lines[max(0, i - 3)..<i].joined(separator: "\n")
                    if before.contains("Menu(") || before.contains("Picker(") { continue }   // a note inside a menu
                    let after = lines[(i + 1)..<min(lines.count, i + 5)].joined(separator: "\n")
                    if after.range(of: #"Text\("|Button|Label\(|description:"#, options: .regularExpression) != nil { continue }
                    bare.append("\(file.path):\(i + 1): \(t)")
                }
            }
        }
        #expect(seen >= 50)
        #expect(bare.isEmpty, "empty states with no next step:\n\(bare.joined(separator: "\n"))")
    }

    @Test("L8: one product name — no earlier name in the app's texts or in the person's documents")
    func l8OneProductName() throws {
        let old = #"atlas chronica|chronica memora|investigator workbench"#
        var hits: [String] = []
        for file in Self.l8Sources(["Kalsmritikosh/UI", "Kalsmritikosh/App", "Kalsmritikosh/Core"]) {
            for (n, line) in file.text.components(separatedBy: "\n").enumerated() where !Self.l8IsComment(line) {
                if !Self.l8Matches(old, line, options: .caseInsensitive).isEmpty { hits.append("\(file.path):\(n + 1)") }
            }
        }
        for doc in ["docs/USER_MANUAL.md", "docs/BEGINNER_GUIDE.md", "docs/index.html", "release/APP_STORE_LISTING.md", "release/SUPPORT.md"] {
            let text = try Self.source(doc)
            if !Self.l8Matches(old, text, options: .caseInsensitive).isEmpty { hits.append(doc) }
        }
        #expect(hits.isEmpty, "an earlier product name: \(hits)")
        for file in ["Kalsmritikosh/UI/HomeView.swift", "Kalsmritikosh/UI/OnboardingView.swift", "Kalsmritikosh/UI/PurchaseGate.swift"] {
            #expect(try Self.source(file).contains("Investigations Made Easy"), "\(file)")
        }
        #expect(try Self.source("docs/USER_MANUAL.md").contains("# Investigations Made Easy — user manual"))
    }

    @Test("L8: one count of professions — the chooser, the persona recipes, the plans and the documents all say the same number")
    func l8ProfessionCountsAgree() throws {
        let offered = WorkProfile.offered(contentCreator: false)
        #expect(offered.count == 9, "the retired Content creator is not offered")
        #expect(HelpRegistry.topics(of: .persona).count == offered.count)
        #expect(Set(HelpRegistry.personaOrder.map(\.applicationID)) == Set(offered.map(\.applicationID)), "one recipe per offered profession")
        let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
        let spelled = words[offered.count]
        let count = #"\b(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|\d+) (active |offered )?(professions|personas)\b"#
        var wrong: [String] = []
        var said = 0
        func check(_ place: String, _ text: String) {
            for m in Self.l8Matches(count, text, options: .caseInsensitive) {
                guard let r = Range(m.range(at: 1), in: text), let whole = Range(m.range, in: text) else { continue }
                said += 1
                let n = text[r].lowercased()
                if n != spelled && n != String(offered.count) { wrong.append("\(place): \(text[whole])") }
            }
        }
        for file in Self.l8Sources(["Kalsmritikosh/UI", "Kalsmritikosh/App", "Kalsmritikosh/Core"]) {
            for (n, line) in file.text.components(separatedBy: "\n").enumerated() where !Self.l8IsComment(line) {
                check("\(file.path):\(n + 1)", line.components(separatedBy: " //")[0])
            }
        }
        for doc in ["docs/USER_MANUAL.md", "docs/BEGINNER_GUIDE.md", "docs/index.html", "release/APP_STORE_LISTING.md", "release/SUPPORT.md"] {
            check(doc, try Self.source(doc))
        }
        #expect(said >= 6, "the plans, Home, Settings, Help and the site name the count")
        #expect(wrong.isEmpty, "a different count of professions: \(wrong)")
        // Home offers the same chooser as the introduction and Settings ▸ Your work (not the five older lens cards).
        let home = try Self.source("Kalsmritikosh/UI/HomeView.swift")
        #expect(home.contains("YourWorkSection()") && !home.contains("ForEach(GuideContent.personas)"))
        // The sidebar names the chosen profession in the chooser's words.
        // Persona walk 2026-12-07: the caption and the profession are on two lines, so a long title is not cut off.
        let root = try Self.source("Kalsmritikosh/UI/RootView.swift")
        #expect(root.contains("Text(\"YOUR WORK\")") && root.contains("Text(WorkProfile.persona(AppDefaults.store)?.title"))
    }
}

// MARK: - L2 "simple by default": how much each everyday screen shows (2026-12-08)
//
// The counts come from the structures the screens draw from (CaseMapTool, Destination, NavHome, EvidenceSection,
// MoreToolsView, PersonaEveryday, ShellWords, CaseFileTab); where a screen lists its buttons inline (Home), its source is
// read. A change to any count is a change to what a person sees first — update the number here and the L2 row in
// docs/LOVABLE_PROGRAM.md together.

extension LovableProgramTests {
    /// Every persona a case can work under today (the nine offered) and no persona chosen.
    static let l2Personas: [WorkPersona?] = [nil] + WorkProfile.offered(contentCreator: false).map { Optional($0) }

    @Test("L2: surface counts — case tools 6 + 9 for every profession (4 more as parts of two), sidebar 4 + 3 (+2 shortcuts), Home 5 buttons (one prominent), Evidence 4 tabs, Everything else 19 + 14 (4 merged screens), case 7 tabs with the intake work folded for 4 professions")
    @MainActor func l2SurfaceCounts() throws {
        // A case's tools: six everyday tools ("Found in the documents" first) for every profession, the rest one step
        // away; nothing removed. (Add documents… and Ask about this case are on the case's header; the report is under "Your outputs".)
        // Track B B6/B7 (2026-12-09): the AI assistant, AI suggestions and Study deeper are parts of Review AI findings,
        // Scope check a part of Briefings — 19 tools, 15 listed.
        // Case workflow (owner 2026-12-10): "Way of working" takes Automation's place in the list and holds it as its second
        // part — 20 tools, still 15 listed (nothing added to the surface, nothing removed).
        #expect(CaseMapTool.allCases.count == 20 && CaseMapTool.listed.count == 15)
        #expect(CaseMapTool.aiReview.sections == [.aiReview, .aiSuggestions, .assistant, .studyDeeper])
        #expect(CaseMapTool.briefings.sections == [.briefings, .scopeCheck])
        #expect(CaseMapTool.workflow.sections == [.workflow, .automation] && CaseMapTool.automation.host == .workflow)
        for t in CaseMapTool.allCases { #expect(t.host == t || t.host.sections.contains(t), "\(t)") }
        for p in Self.l2Personas {
            let everyday = CaseMapTool.everyday(for: p), more = CaseMapTool.more(for: p)
            #expect(everyday.count == 6 && Set(everyday).count == 6, "\(String(describing: p)): \(everyday)")
            #expect(more.count == 9, "\(String(describing: p))")
            #expect(everyday.first == .found, "Found in the documents (with Auto-fill) leads for \(String(describing: p))")
            #expect(Set(everyday + more) == Set(CaseMapTool.listed) && Set(everyday).isDisjoint(with: more))
        }
        let panel = try Self.source("Kalsmritikosh/UI/CaseMapToolsPanel.swift")
        #expect(panel.contains("@State private var showMore = false"), "More tools starts folded")
        let mapHeader = try Self.source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        // Case toolbar 2026-12-20: the Case tools menu is in the case header (CaseFileView), with the same split.
        let caseHeader = try Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(caseHeader.contains("ForEach(CaseMapTool.everyday(for: persona))") && caseHeader.contains("Menu(\"More tools\")"),
                "the case header's Case tools menu has the same split")
        #expect(!caseHeader.contains("ForEach(CaseMapTool.allCases)") && !mapHeader.contains("ForEach(CaseMapTool.allCases)"), "no flat menu of every tool")
        #expect(mapHeader.contains("tools = CaseMapTool.everyday(for: persona).first"), "⌃⌘T opens on an everyday tool")

        // The sidebar: four areas, then Everything else, Settings and Help; two fixed shortcuts under the profession.
        #expect(Destination.primaries.count == 4 && NavHome.primaries.count == 4)
        #expect(Destination.utilities.count == 3)
        #expect(NavigationCompat.personaShortcuts(permanent: Set(Destination.primaries + Destination.utilities)).count == 2)

        // Home: five first buttons — start, resume, add documents, ask, the guide — and only "Start" is prominent.
        let home = try Self.source("Kalsmritikosh/UI/HomeView.swift")
        let start = try #require(home.range(of: "@ViewBuilder private var heroActions"))
        let end = try #require(home.range(of: "private func promise", range: start.upperBound..<home.endIndex))
        let hero = String(home[start.upperBound..<end.lowerBound])
        #expect(Self.l8Matches(#"\bButton\s*\{"#, hero).count == 5, "Home's first buttons")
        #expect(hero.components(separatedBy: ".borderedProminent").count - 1 == 1, "one main button")
        let startAt = try #require(hero.range(of: "Label(words.startLabel")), resumeAt = try #require(hero.range(of: "Label(words.resumeLabel"))
        #expect(startAt.lowerBound < resumeAt.lowerBound, "Start comes first")

        // Evidence four tabs, Outputs four, Search two modes.
        #expect(EvidenceSection.allCases.count == 4 && OutputsSection.allCases.count == 4 && SearchMode.allCases.count == 2)

        // Everything else: 19 screens in 3 groups by default, 14 more on "Show all tools"; the profession's own 5–6 first.
        // Track B (2026-12-09): 14 former screens are parts of 4 merged screens (Timeline, People, Needs attention,
        // Professional Jobs), each listed once.
        let creator = ProductModuleFlags.isEnabled(.contentCreatorPersona) ? 1 : 0
        let short = MoreToolsView.groups(showAll: false), all = MoreToolsView.groups(showAll: true)
        #expect(short.map(\.group) == [.caseViews, .professional, .records], "\(short.map(\.group))")
        #expect(short.flatMap(\.items).count == 19 + creator, "\(short.flatMap(\.items).count)")
        #expect(MoreToolsView.hiddenCount() == 14)
        #expect(all.flatMap(\.items).count == short.flatMap(\.items).count + MoreToolsView.hiddenCount(), "nothing removed")
        let listed = Set(all.flatMap(\.items))
        for p in WorkProfile.offered(contentCreator: false) {
            let tools = PersonaEveryday.dailyTools(p)
            #expect(tools.count == ([WorkPersona.investigator, .lawyer].contains(p) ? 6 : 5), "\(p): \(tools.count)")
            for t in tools { #expect(MoreToolsView.reachable(t.destination, in: listed), "\(p): \(t.destination) is also in the full list") }
        }

        // Inside a case: seven tabs; preservation, redaction and review batches open for the five professions that take
        // in reports, folded until used for the other four.
        #expect(CaseFileTab.allCases.count == 7)
        let offered = WorkProfile.offered(contentCreator: false)
        #expect(offered.filter { ShellWords.for($0).takesInReports }.count == 5)
        #expect(offered.filter { !ShellWords.for($0).takesInReports }.count == 4)
        let caseFile = try Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(caseFile.contains("DisclosureGroup(\"Preservation notices, redaction log and review batches\")"))
    }

    @Test("L2: AI is turned on from one sheet — after Ask answers with search results, the Online bar's one button opens the same setup sheet the window presents")
    @MainActor func l2OneAISheet() throws {
        let app = try Self.source("Kalsmritikosh/KalsmritikoshApp.swift")
        // GUI walk 2026-12-09 (1): the bar is the first row of the detail's stack (as a window inset the headers were
        // drawn under it) — still above every screen, Ask included.
        let root = try Self.source("Kalsmritikosh/UI/RootView.swift")
        #expect(root.contains("OnlineStatusBar().environment(appState)") && !app.contains("OnlineStatusBar()"),
                "the Online bar sits above every screen, Ask included")
        #expect(app.contains("AISetupSheet(kind: kind).environment(appState)"))
        let online = try Self.source("Kalsmritikosh/UI/OnlineViews.swift")
        // UI review 2026-12-18: shown only while the remembered cause still holds (never under "Online — …").
        #expect(online.contains("if let cause = setup.lastOfflineCause, AISetup.currentCause() == cause { AISetupPrompt(cause: cause) }"))
        let setup = try Self.source("Kalsmritikosh/UI/AISetupViews.swift")
        #expect(setup.contains("center.offer = AISetup.target(AISetup.snapshot()) ?? .included"), "the prompt's button opens that sheet")
        // No other screen builds its own AI setup sheet (Settings ▸ Online presents the same one).
        let presenters = Set(Self.l8UI.filter { $0.text.contains("AISetupSheet(kind:") }.map(\.path))
        #expect(presenters.isSubset(of: ["Kalsmritikosh/UI/OnlineViews.swift", "Kalsmritikosh/UI/AISetupViews.swift"]), "\(presenters)")
        #expect(AISetupCause.noPlanOrKey.actionTitle == "See plans")
    }
}

// MARK: - L8 off-screen: text size, keyboard, VoiceOver on the persona-walk screens (2026-12-08)

extension LovableProgramTests {
    @Test("L8: text follows the person's text size — no fixed point size outside drawn map labels; empty states are never cut to one line; rows of buttons stack when they do not fit")
    @MainActor func l8TextFollowsTextSize() throws {
        var fixed: [String] = []
        var custom: [String] = []
        var cut: [String] = []
        for file in Self.l8UI where file.path != "Kalsmritikosh/UI/Shared/DesignSystem.swift" {
            let lines = file.text.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where !Self.l8IsComment(line) {
                // A label drawn on a zoomable canvas (the case map, the places map) follows the zoom, not the text size.
                if line.contains("system(size:") && !line.contains("ctx.draw(") { fixed.append("\(file.path):\(i + 1)") }
                if line.contains(".custom(") && line.contains("font") { custom.append("\(file.path):\(i + 1)") }
                if line.range(of: #"Text\("(No|Nothing)\b"#, options: .regularExpression) != nil {
                    var chain = line
                    for next in lines[(i + 1)..<min(lines.count, i + 3)] where next.trimmingCharacters(in: .whitespaces).hasPrefix(".") { chain += next }
                    if chain.contains(".lineLimit(1)") { cut.append("\(file.path):\(i + 1)") }
                }
            }
        }
        #expect(fixed.isEmpty, "fixed point sizes (use a text style, Theme.display or .scaledFont):\n\(fixed.joined(separator: "\n"))")
        #expect(custom.isEmpty, "custom fonts: \(custom)")
        #expect(cut.isEmpty, "empty states cut to one line: \(cut)")
        // Theme.display is a text style, so the large titles scale too.
        #expect(Theme.displayStyle(for: 28) == .largeTitle && Theme.displayStyle(for: 22) == .title && Theme.displayStyle(for: 12) == .headline)
        // The rows of buttons the persona walk added stack when they do not fit (a larger text size, a narrow window).
        #expect(try Self.source("Kalsmritikosh/UI/HomeView.swift").contains("VStack(alignment: .leading, spacing: 8) { heroActions }"))
        #expect(try Self.source("Kalsmritikosh/UI/CaseSearchPanel.swift").contains("VStack(alignment: .leading, spacing: 4) { examples(persona) }"))
        #expect(try Self.source("Kalsmritikosh/UI/CaseFileView.swift").contains("VStack(alignment: .leading, spacing: 4) { outputs(persona, s) }"))
        // The scan is live: it reads the canvas labels it excuses.
        #expect(Self.l8UI.contains { $0.text.contains("ctx.draw(Text(") && $0.text.contains("system(size:") })
    }

    @Test("L8: every everyday action is reachable from the keyboard — areas ⌘1–⌘4, New case ⇧⌘N, case tools ⌃⌘T, Esc closes the walk's sheets, nothing taken out of the focus order")
    @MainActor func l8KeyboardReach() throws {
        #expect(Destination.quickShortcuts.prefix(4).map { String($0.key.character) } == ["1", "2", "3", "4"])
        #expect(Destination.quickShortcuts.prefix(4).map(\.dest) == Destination.primaries)
        let app = try Self.source("Kalsmritikosh/KalsmritikoshApp.swift")
        #expect(app.contains("Button(\"New case…\") { FirstCaseEntry.requestNewCase() }\n                    .keyboardShortcut(\"n\", modifiers: [.command, .shift])"))
        #expect(app.contains("Button(\"Add Folder…\")") && app.contains("Button(\"Read all folders\")"))
        let map = try Self.source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        #expect(map.contains(".keyboardShortcut(\"t\", modifiers: [.command, .control])"))
        let caseFile = try Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(caseFile.contains(".keyboardShortcut(\"[\", modifiers: [.command, .option])"), "back to the list")
        #expect(caseFile.contains("Button(\"Done\") { showingProduction = false }.keyboardShortcut(.cancelAction)"))
        #expect(try Self.source("Kalsmritikosh/UI/ReadingProgressView.swift").contains("Button(\"Done\") { showTechnical = false }.keyboardShortcut(.cancelAction)"))
        #expect(try Self.source("Kalsmritikosh/UI/CaseMapToolsPanel.swift").contains("Button(\"Close\") { close() }.keyboardShortcut(.cancelAction)"))
        // Home's first actions are buttons (Tab and Space reach them), not click-only shapes.
        #expect(!(try Self.source("Kalsmritikosh/UI/HomeView.swift")).contains(".onTapGesture"))
        // Nothing on a screen is taken out of the keyboard's reach.
        let unfocusable = Self.l8UI.filter { $0.text.contains(".focusable(false)") }.map(\.path)
        #expect(unfocusable.isEmpty, "\(unfocusable)")
    }

    @Test("L8: VoiceOver on the persona-walk screens — Reading progress has its heading, a named progress and no stray icon; the example searches and the case's outputs are named groups")
    @MainActor func l8PersonaWalkVoiceOver() throws {
        let reading = try Self.source("Kalsmritikosh/UI/ReadingProgressView.swift")
        #expect(reading.contains("Text(\"Reading progress\").font(Theme.display(28, .bold))\n                .accessibilityAddTraits(.isHeader)"))
        #expect(reading.contains(".accessibilityLabel(\"Reading\")") && reading.contains(".accessibilityValue("))
        #expect(reading.contains(".accessibilityLabel(\"Counting your \\(words.items)\")"))
        #expect(reading.contains("Image(systemName: \"wrench.and.screwdriver\").foregroundStyle(.secondary).accessibilityHidden(true)"))
        #expect(reading.contains(".accessibilityElement(children: .combine)"), "each count tile is read as one: label and number")
        #expect(try Self.source("Kalsmritikosh/UI/CaseSearchPanel.swift").contains(".accessibilityLabel(\"Example searches\")"))
        #expect(try Self.source("Kalsmritikosh/UI/CaseFileView.swift").contains(".accessibilityLabel(\"Your outputs\")"))
        // Everything else's everyday rows are buttons whose words are the profession's names for the screens.
        #expect(try Self.source("Kalsmritikosh/UI/NavigationAreas.swift").contains("row(tool.destination, name: tool.name, what: tool.what"))
        // What a screen reader speaks on those rows is plain (no engine words).
        for p in WorkProfile.offered(contentCreator: false) {
            for t in PersonaEveryday.dailyTools(p) { #expect(EvidenceWords.engineWordsIn(t.name + " " + t.what).isEmpty, "\(p): \(t.name)") }
        }
    }
}
