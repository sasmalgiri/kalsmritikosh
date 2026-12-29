//
//  PersonaWalkEvidenceTests.swift
//  KalsmritikoshTests
//
//  Persona walk 2026-12-07 (owner: "think yourself as each persona … check each page and each ui and fix it"): the
//  Evidence area drawn off-screen for each persona on a temporary ledger with a few documents read and one that could not
//  be read. The pictures go to the test log as base64 lines (CaseScreensRenderTests.render) and are rebuilt into
//  docs/evidence/persona-walk-2026-12-07/evidence/. The persona is chosen in the test host's own preference suite
//  (AppDefaults.store), never the person's preferences, and removed again at the end.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Persona walk: the Evidence area as each persona sees it", .serialized)
struct PersonaWalkEvidenceTests {

    static let personas: [WorkPersona] = [.investigator, .lawyer, .forensicAccountant, .journalist, .genealogist, .individual,
                                          .siu, .compliance, .researcher]
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    // MARK: - Words

    @Test("The tab names are everyday words; the engine dashboard is not a tab name")
    func tabNames() {
        #expect(EvidenceSection.allCases.map(\.title) == ["Sources", "Subjects", "Reading quality", "Reading progress"])
        for s in EvidenceSection.allCases { #expect(EvidenceWords.engineWordsIn(s.title).isEmpty, "\(s.title)") }
        #expect(Destination.live.title == "Reading progress" && Destination.live.breadcrumb == "Evidence ▸ Reading progress")
        // ⌘K and the sidebar use the same names as the tabs.
        for s in EvidenceSection.allCases { #expect(s.destination.title == s.title, "\(s)") }
    }

    @Test("Each persona's Evidence words are their own, plain, and say where their per-case work is kept")
    func personaWords() {
        for p in WorkPersona.allCases {
            let w = EvidenceWords.for(p)
            for text in [w.item, w.items, w.sourcesHeading, w.sourcesLead, w.caseWork, w.subjectsLead] {
                #expect(!text.isEmpty, "\(p)")
                #expect(EvidenceWords.engineWordsIn(text).isEmpty, "\(p): \(text)")
            }
            #expect(w.caseWork.contains(p.caseWord) && w.caseWork.hasSuffix("▸ Evidence."), "\(p): \(w.caseWork)")
            #expect(w.caseWord == p.caseWord)
        }
        let lawyer = EvidenceWords.for(.lawyer), accountant = EvidenceWords.for(.forensicAccountant)
        #expect(lawyer.caseWork.contains("privilege") && lawyer.caseWork.contains("Bates"))
        #expect(accountant.caseWork.contains("by account and period") && accountant.items == "records")
        #expect(EvidenceWords.for(.genealogist).sourcesLead.contains("census"))
        #expect(EvidenceWords.for(.individual).sourcesHeading == "My papers")
        #expect(EvidenceWords.for(.investigator).caseWork.contains("custody") && EvidenceWords.for(.siu).caseWork.contains("custody"))
        #expect(EvidenceWords.for(.journalist).caseWork.contains("claim"))
        #expect(EvidenceWords.for(nil) == EvidenceWords.for(.investigator))
        #expect(EvidenceWords.for(.lawyer).count(1) == "1 document" && EvidenceWords.for(.individual).count(3) == "3 papers")
    }

    @Test("Reading progress: every state says what happened in plain words and names one next step")
    func readingProgressStates() {
        let w = EvidenceWords.for(.lawyer)
        let empty = ReadingProgressSummary.make(read: 0, reading: 0, unread: 0, preparing: false, words: w)
        #expect(empty.next == .addFolder && empty.nextLabel.contains("Sources"))
        let reading = ReadingProgressSummary.make(read: 3, reading: 7, unread: 0, preparing: true, words: w)
        #expect(reading.next == .keepWorking && reading.headline.contains("3 of 10 documents"))
        let unread = ReadingProgressSummary.make(read: 9, reading: 0, unread: 1, preparing: false, words: w)
        #expect(unread.next == .seeUnread && unread.headline == "9 documents read · 1 could not be read")
        let done = ReadingProgressSummary.make(read: 1, reading: 0, unread: 0, preparing: false, words: EvidenceWords.for(.genealogist))
        #expect(done.next == .openCases && done.headline == "All 1 record read")
        for s in [empty, reading, unread, done] {
            #expect(!s.nextLabel.isEmpty)
            #expect(EvidenceWords.engineWordsIn(s.headline + " " + s.detail + " " + s.nextLabel).isEmpty, "\(s.headline)")
        }
        #expect(EvidenceWords.engineWordsIn(ReadingProgressSummary.maintenanceLine).isEmpty)
        #expect(!ReadingProgressSummary.maintenanceLine.lowercased().contains("fail"), "a failed internal check is a calm line")
    }

    @Test("The everyday Reading progress tab shows no engine word; the engine dashboard opens from Technical details")
    func readingProgressSource() throws {
        let src = try String(contentsOf: Self.repoRoot.appendingPathComponent("Kalsmritikosh/UI/ReadingProgressView.swift"), encoding: .utf8)
        let literals = Self.stringLiterals(src)
        #expect(!literals.isEmpty)
        for l in literals { #expect(EvidenceWords.engineWordsIn(l).isEmpty, "“\(l)” on the everyday tab") }
        #expect(src.contains("Button(\"Technical details…\")") && src.contains("LiveDashboardView()"))
        let areas = try String(contentsOf: Self.repoRoot.appendingPathComponent("Kalsmritikosh/UI/NavigationAreas.swift"), encoding: .utf8)
        #expect(areas.contains("case .live: ReadingProgressView(onNavigate: onNavigate)"))
        #expect(!areas.contains("case .live: LiveDashboardView()"))
    }

    @Test("Reading quality speaks plainly; the reader's own terms stay in the row's tooltip")
    func readingQualityWords() throws {
        let src = try String(contentsOf: Self.repoRoot.appendingPathComponent("Kalsmritikosh/UI/CompletenessView.swift"), encoding: .utf8)
        for gone in ["\"STUB\"", "\"Stubs\"", "\"Low confidence\"", "\"OCR used\"", "Text(\"loader: ", "\"Completeness\""] {
            #expect(!src.contains(gone), "\(gone) still on the everyday screen")
        }
        #expect(src.contains("static func technicalDetails"))
    }

    /// The contents of the string literals in Swift source (single-line literals only).
    static func stringLiterals(_ src: String) -> [String] {
        var out: [String] = []
        for line in src.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
            let parts = line.split(separator: "\"", omittingEmptySubsequences: false)
            guard parts.count >= 3 else { continue }
            for i in stride(from: 1, to: parts.count - 1, by: 2) { out.append(String(parts[i])) }
        }
        return out
    }

    // MARK: - Pictures

    /// Kept few: Reading progress for every persona; Sources where the words differ most; Subjects and Reading quality once.
    static func drawn(_ p: WorkPersona) -> [EvidenceSection] {
        switch p {
        case .investigator: return [.live, .sources, .library, .completeness]
        case .lawyer, .forensicAccountant, .genealogist, .individual: return [.live, .sources]
        default: return [.live]
        }
    }

    @Test("Each Evidence tab drawn for each persona, with documents read and one that could not be read", .timeLimit(.minutes(20)))
    func walk() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("pw-evidence-\(UUID().uuidString)", isDirectory: true)
        let folder = temp.appendingPathComponent("Supplier payments", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let state = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("ledger.sqlite"))
        guard case .ready = state.phase, let ingest = state.ingest else {
            Issue.record("AppState did not boot"); await state.shutdown(); return
        }
        let docs: [(String, String)] = [
            ("payments-memo.txt", "Payments memo\n\nOn 4 March 2026 Harbour Supplies Ltd paid Northside Roofing Ltd USD 1,000 for invoice INV-77.\nOn 9 March 2026 Harbour Supplies Ltd paid Northside Roofing Ltd USD 1,000 again for invoice INV-77.\nOn 12 March 2026 Asha Rao in finance noticed the second payment."),
            ("bank-statement-7718-march.csv", "Date,Description,Reference,Debit,Credit\n2026-03-04,Northside Roofing Ltd,INV-77,1000.00,\n2026-03-09,Northside Roofing Ltd,INV-77,1000.00,\n2026-03-19,Refund,INV-77,,200.00\n"),
            ("interview-notes-asha-rao.md", "# Interview with Asha Rao, 14 March 2026\n\nAsha Rao said Vikram Rao approved the second payment on 9 March 2026 without the purchase order."),
        ]
        for (name, text) in docs {
            let url = folder.appendingPathComponent(name)
            try text.write(to: url, atomically: true, encoding: .utf8)
            _ = try await ingest.ingest(fileAt: url)
        }
        // A file that cannot be read: a PDF that is not a PDF.
        let broken = folder.appendingPathComponent("scanned-receipt.pdf")
        try Data("not a pdf at all".utf8).write(to: broken)
        _ = try? await ingest.ingest(fileAt: broken)
        try? state.bookmarks.register(url: folder)

        let prefs = AppDefaults.store
        #expect(AppDefaults.testSuiteName != nil, "the persona is chosen in the test host's own preferences only")
        defer {
            for key in [WorkProfile.personaKey, WorkProfile.subjectKey, "kalsmritikosh.persona", "kalsmritikosh.investigationPersona",
                        "kalsmritikosh.jobs.lastPersona"] { prefs.removeObject(forKey: key) }
        }
        var ink: [String: Int] = [:]
        for p in Self.personas {
            WorkProfile.choose(persona: p, subject: nil, prefs)
            #expect(EvidenceWords.current() == EvidenceWords.for(p))
            for s in Self.drawn(p) {
                let name = "\(p.rawValue)-\(s.rawValue)"
                ink[name] = try await CaseScreensRenderTests.render(name, EvidenceAreaView(section: s, onNavigate: { _ in }), state: state, height: 1000)
            }
        }
        ink["technical-details"] = try await CaseScreensRenderTests.render("technical-details", LiveDashboardView(), state: state, width: 900, height: 1400)
        for (name, n) in ink.sorted(by: { $0.key < $1.key }) { #expect(n > 2_000, "\(name) drew almost nothing (\(n))") }
        await state.shutdown()
    }
}
#endif
