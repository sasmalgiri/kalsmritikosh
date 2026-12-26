//
//  UnifiedPathS3RowTests.swift
//  KalsmritikoshTests
//
//  Audit 2026-12-08 — the unified-path rows built on 2026-11-22 "implement now, test later" and never tested: ARCH-11,
//  OUTPUT-11, ADAPT-11, MAP-14, ARCH-12, QA-21 ('Needs review' live in Ask; the Go menu), QA-22. Each test checks the
//  piece's behaviour where it is callable and pins its wiring into the screen that uses it (a later edit that drops the
//  wiring fails here). What only a person can see on screen stays for the GUI walk.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Unified path S3 rows — tested (audit 2026-12-08)")
struct UnifiedPathS3RowTests {

    static func source(_ path: String) -> String {
        (try? String(contentsOf: HelpRegistryTests.repoRoot.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    @Test("ARCH-11: the persona policy sets the export's citation style and review warnings; the router names the suggested screens")
    func personaPolicyAndRouter() {
        func labels(_ t: WorkspaceTemplate) -> [String] {
            ShellRouter.recommendedSurfaces(template: t, mode: .simple).map { ShellRouter.route(template: t, mode: .simple, surface: $0).displayLabel }
        }
        #expect(labels(.general) == ["Home", "Ask", "Sources"])
        #expect(labels(.legalMatter) == ["Matter Work"])
        #expect(labels(.investigation) == ["Investigation Work", "DataLab"])
        #expect(PersonaPolicyRegistry.policy(for: .legalMatter).citationStyle == .legalPin)
        #expect(PersonaPolicyRegistry.policy(for: .researchReview).citationStyle == .bibliographic)
        #expect(PersonaPolicyRegistry.policy(for: .investigation).reviewWarnings
                == ["A missing record is not proof of wrongdoing.", "Duplicate copies are not independent corroboration."])
        #expect(PersonaPolicyRegistry.policy(for: .general).reviewWarnings.isEmpty)
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("switch PersonaPolicyRegistry.policy(for: ws.template).citationStyle"))
        #expect(ui.contains("PersonaPolicyRegistry.policy(for: ws.template).reviewWarnings"))
        #expect(ui.contains("ShellRouter.recommendedSurfaces(template: ws.template, mode: .simple)"))
    }

    @Test("OUTPUT-11: the profession's work product is composed and validated beside the export; sections without cited material are named")
    func workProductBeside() throws {
        let bp = try #require(WorkProductBlueprintRegistry.blueprints(for: .legalMatter).first)
        #expect(bp.name == "Chronology & Memo")
        let c = PersonaWorkProductComposer().compose(blueprint: bp, facts: [], events: [])
        #expect(c.sections.count == 4 && c.sections.allSatisfy { $0.claims.isEmpty })
        let r = WorkProductValidator().validate(c)
        #expect(!r.isValid && r.violations.count == 3)
        #expect(r.violations.contains(.sectionMissingClaims(section: "Legal Memo")))
        #expect(!r.violations.contains(.sectionMissingClaims(section: "Conflicts & Gaps")), "a section that needs no evidence is not a violation")
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("PersonaWorkProductComposer().compose(blueprint: blueprint, facts: facts, events: events)"))
        #expect(ui.contains("WorkProductValidator().validate(composed)") && ui.contains("await professionOutlineNote(template: ws.template, citations: wp.allCitations)"))
    }

    @Test("ADAPT-11: the evidence projection check reads counts honestly; Data Lab export is gated by data-set and scenario sensitivity")
    func sensitivityAndProjection() {
        let gap = EvidenceProjectionInvariant(totalChunks: 10, linkedChunks: 7)
        #expect(!gap.holds && gap.unlinkedChunks == 3)
        #expect(gap.statusLine() == "Projection gap: 3 of 10 chunks (30%) have no evidence block — backfill needed.")
        #expect(EvidenceProjectionInvariant(totalChunks: 4, linkedChunks: 4).statusLine() == "Projection invariant holds: 4/4 chunks resolve to a block.")
        #expect(EvidenceProjectionInvariant(totalChunks: 0, linkedChunks: 0).statusLine() == "No chunks.")
        #expect(EvidenceProjectionInvariant(totalChunks: 3, linkedChunks: 9).unlinkedChunks == 0, "linked is clamped to the total")
        let rr = Self.source("Kalsmritikosh/EvalKit/ReleaseReadiness.swift")
        #expect(rr.contains("checks.append(await checkEvidenceProjection(state))") && rr.contains("\"evidence.projection\""))
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("WorkbenchSensitivity(datasets: datasets, scopes: scopes).isPermitted(datasetID: rec.dataset.id, under: access)"))
        #expect(ui.contains("WorkbenchScenarioSensitivity(scenarios: scenarios, scopes: scopes).isPermitted(scenarioID: scenarioID, under: access)"))
        #expect(ui.contains("WorkbenchSurfaceProjector.tableSurface(from: rec)"))
    }

    @Test("MAP-14: the claim board counts claims without evidence; the chart, link explorer, report editor and table are opened from their screens; the Go menu reaches each")
    @MainActor
    func builtScreensReachable() {
        let cards = [EvidenceCanvasView.ClaimCard(statement: "Paid 5,000", evidenceCount: 2), .init(statement: "Signed", evidenceCount: 1)]
        #expect(EvidenceCanvasView.headerSummary(cards).text == "2 of 2 cite evidence" && !EvidenceCanvasView.headerSummary(cards).warning)
        #expect(EvidenceCanvasView.headerSummary([.init(statement: "x", evidenceCount: 0)]).text == "1 need evidence or a note")
        let ids = Set(PaletteCatalog.entries().map(\.id))
        for d in [Destination.answers, .connections, .handoff, .dataLab] { #expect(ids.contains("go.\(d.rawValue)"), "\(d)") }
        let app = Self.source("Kalsmritikosh/KalsmritikoshApp.swift")
        #expect(app.contains("CommandMenu(\"Go\")") && app.contains("postPaletteEntry(\"go.\\(Destination.handoff.rawValue)\")"))
        let ui = HelpRegistryTests.uiSources
        for c in ["EvidenceBarChartView(title: \"Recorded answers by support\"", "Button(\"Show the claims as a board\")", "GraphExplorerView()",
                  "ReportEditorView(workProduct: wp)", "TableWorkbenchView(dataset: graph.apply(to: base))"] {
            #expect(ui.contains(c), "not opened: \(c)")
        }
        #expect(!FileManager.default.fileExists(atPath: HelpRegistryTests.repoRoot.appendingPathComponent("Kalsmritikosh/ContentView.swift").path))
    }

    @Test("ARCH-12: the small types are connected (validation record, export error, recipients, obligations, ordering, loop, inventory); the two removed stay removed")
    func smallTypesConnected() {
        #expect(StudioExportError.unsupportedFields(["Amount", "Date"]).localizedDescription
                == "2 field(s) have neither a source in the case nor an investigator-entry mark: Amount, Date")
        #expect(WorkProductValidationRecord(runID: UUID(), validatedAt: .now, hashMatchCount: 3, hashMismatchCount: 0, missingVersionCount: 0).isValid)
        #expect(!WorkProductValidationRecord(runID: UUID(), validatedAt: .now, hashMatchCount: 2, hashMismatchCount: 1, missingVersionCount: 0).isValid)
        #expect(!WorkProductValidationRecord(runID: UUID(), validatedAt: .now, hashMatchCount: 3, hashMismatchCount: 0, missingVersionCount: 1).isValid)
        let ui = HelpRegistryTests.uiSources
        for c in ["WorkProductRunRepository(database: db).validate(runID: runID)", "auto.externalRecipients(caseID: caseID)",
                  "CaseChangeObligations.list(feed, projection: p", "CaseAuditOrdering.arrange(s.actions, device: recordingDevice)",
                  "CaseMapSharedWork.resultsReach(n.id, in: projection)", "CooperativeBackgroundLoop.run(priority: .optionalMaintenance",
                  "CapabilityInventoryDocument.render()", "StudioExportError.unsupportedFields(plain).localizedDescription", "TypingCursor()"] {
            #expect(ui.contains(c), "not connected: \(c)")
        }
        #expect(!ui.contains("ForensicSignalsPolicy") && !ui.contains("struct FlowLayout:"))
    }

    @Test("QA-21: 'Needs review' flags are read back oldest first for the answer Ask shows (and none for another); Ask polls them live")
    func needsReviewLive() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let ledger = AnswerLedgerRepository(database: db)
        let a = UUID()
        try await db.exec("INSERT INTO answers (id, question, answer_state, body, created_at) VALUES (?, 'q', 'verified', 'x', 1);", [.uuid(a)])
        try await ledger.flagNeedsReview(answerID: a, origin: "composeTwin", detail: "second", at: Date(timeIntervalSince1970: 20))
        try await ledger.flagNeedsReview(answerID: a, origin: "composeTwin", detail: "first", at: Date(timeIntervalSince1970: 10))
        #expect(try await ledger.reviewFlags(answerID: a).map(\.detail) == ["first", "second"])
        #expect(try await ledger.reviewFlags(answerID: UUID()).isEmpty)
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("ledger.reviewFlags(answerID: flagID)") && ui.contains(".accessibilityIdentifier(\"ask.needsReview\")"))
        #expect(ui.contains("for wait in [3, 10, 30, 60, 120]"), "Ask keeps looking for a late flag after the answer is shown")
    }

    @Test("QA-22: the generated documents are checked against the code by their own tests (each named here exists)")
    func generatedDocsChecked() {
        let tests: [(file: String, function: String)] = [
            ("KalsmritikoshTests/HelpRegistryTests.swift", "func generatedDocsMatch("),
            ("KalsmritikoshTests/AllDomainSyntheticMatrixTests.swift", "func capabilityMatrixIsMeasured("),
            ("KalsmritikoshTests/ModuleMatrixDriftTests.swift", "func committedMatrixMatchesTheCode("),
            ("KalsmritikoshTests/ScopeCoreTests.swift", "func committedInventoryMatchesTheCode("),
            ("KalsmritikoshTests/FeatureSwitchDefaultsTests.swift", "func committedSwitchListMatchesTheCode("),
        ]
        for t in tests { #expect(Self.source(t.file).contains(t.function), "\(t.file): \(t.function) missing") }
        for doc in ["CAPABILITY_MATRIX.md", "docs/USER_MANUAL.md"] {
            #expect(FileManager.default.fileExists(atPath: HelpRegistryTests.repoRoot.appendingPathComponent(doc).path), "\(doc)")
        }
    }
}
