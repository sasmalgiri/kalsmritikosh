//
//  CaseContextTests.swift
//  KalsmritikoshTests
//
//  CS2 (owner instructions 2026-12-10, Deep Engineering §2 "Pass") — each case's professional context lives in the ledger:
//  cases A and B with different assignments and countries keep their own context when windows alternate, when the person's
//  global default changes, when B is opened by a link, after a restart (a new app state on the same ledger), after a restore
//  on a clean profile with no remembered per-case profession, and through an exchange export of A — with the same evidence,
//  ownership, authorised scope and context. A failed creation leaves nothing; two changes from one revision give one
//  conflict; a legacy case is neutral, never gets the device's country, and is confirmed once; unknown stored ids survive a
//  round trip; a context change never widens access or touches evidence; v233 → v234; erasure; seal and tamper; a Work
//  Center run is bound to its case and context revision. Synthetic throwaway ledgers and preference suites only.
//

import Foundation
import CryptoKit
import Testing
@testable import Kalsmritikosh

private func ccCount(_ db: Database, _ sql: String, _ binds: [SQLValue] = []) async throws -> Int {
    Int(try await db.query(sql, binds).first?.int(0) ?? -1)
}

@Suite("CS2 — each case's professional context in the ledger", .serialized)
@MainActor
struct CaseContextTests {

    struct Rig {
        let db: Database
        let url: URL
        let cases: InvestigationCaseRepository
        let contexts: CaseContextService
        let book: CaseContextBook
        let workspaceID: UUID
    }

    /// A ledger at the latest schema in a file (so it can be reopened), with a private book and no remembered professions.
    static func rig(earlierChoice: @escaping @Sendable (UUID) -> String? = { _ in nil }) async throws -> Rig {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cs2-\(UUID().uuidString).sqlite")
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion, at: url)
        let ws = Workspace(title: "WS")
        try await WorkspaceRepository(database: db).upsert(ws)
        let book = CaseContextBook()
        return Rig(db: db, url: url, cases: InvestigationCaseRepository(database: db),
                   contexts: CaseContextService(database: db, book: book, earlierChoice: earlierChoice), book: book, workspaceID: ws.id)
    }

    static let contextA = CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "in",
                                              jurisdictions: [CaseJurisdictionRef(id: "iso3166-2:IN-DL", kind: "subdivision", label: "IN-DL"),
                                                              CaseJurisdictionRef(id: "text:High Court of Delhi", kind: "forum", label: "High Court of Delhi")])
    static let contextB = CaseContextProposal(personaID: "compliance", assignmentID: "compliance.complaintInvestigation", country: "GB")

    /// A private preference suite (never the test host's shared one).
    static func suite() -> UserDefaults {
        let name = "cs2.tests.\(UUID().uuidString)"
        return UserDefaults(suiteName: name) ?? .standard
    }

    // MARK: Creation boundary

    @Test("Cases A and B are created with different assignments and countries; each context is written with the header and the opening event, and logged")
    func createsWithContext() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Harbour v Wells", context: Self.contextA, actor: "Ada", at: Date())
        let b = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Night-shift complaint", context: Self.contextB, actor: "Ada", at: Date())
        let ca = try #require(try await r.contexts.resolve(caseID: a.id).context)
        let cb = try #require(try await r.contexts.resolve(caseID: b.id).context)
        #expect(ca.revision == 1 && ca.origin == "created" && ca.personaID == "lawyer" && ca.assignmentID == "lawyer.litigation" && ca.country == "IN")
        #expect(ca.jurisdictions.map(\.id) == ["iso3166-2:IN-DL", "text:High Court of Delhi"] && ca.isGeneralWorkflow && ca.actor == "Ada")
        #expect(cb.persona == .compliance && cb.country == "GB" && cb.jurisdictions.isEmpty)
        for c in [a.id, b.id] {
            #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM investigation_case_events WHERE case_id = ? AND action = 'created';", [.uuid(c)]) == 1)
            #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM case_actions WHERE case_id = ? AND action = 'contextSet';", [.uuid(c)]) == 1)
        }
        #expect(ca.summary.contains("Litigation") && ca.summary.contains("General workflow"), "\(ca.summary)")
    }

    @Test("A failed creation leaves neither an orphan context nor an incomplete opening event — whichever write fails")
    func failedCreationLeavesNothing() async throws {
        let r = try await Self.rig()
        func nothing() async throws {
            for t in ["investigation_cases", "investigation_case_events", "case_context_revisions", "case_actions"] {
                #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM \(t);") == 0, "\(t) kept a row of a failed creation")
            }
        }
        // The context write fails after the header and the opening event were written.
        try await r.db.exec("CREATE TRIGGER cs2_fail_context BEFORE INSERT ON case_context_revisions BEGIN SELECT RAISE(ABORT, 'forced'); END;")
        await #expect(throws: (any Error).self) {
            _ = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        }
        try await nothing()
        try await r.db.exec("DROP TRIGGER cs2_fail_context;")
        // The opening event fails: no context is left behind either.
        try await r.db.exec("CREATE TRIGGER cs2_fail_event BEFORE INSERT ON investigation_case_events BEGIN SELECT RAISE(ABORT, 'forced'); END;")
        await #expect(throws: (any Error).self) {
            _ = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        }
        try await nothing()
        try await r.db.exec("DROP TRIGGER cs2_fail_event;")
        // A blank actor is refused before anything is written.
        await #expect(throws: (any Error).self) {
            _ = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "  ", at: Date())
        }
        try await nothing()
        // And then it works.
        _ = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM case_context_revisions;") == 1)
    }

    @Test("Every way the app makes a case passes a context: New case, Professional Jobs (its intake job), onboarding's first case")
    func everyCreationPathPassesContext() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var calls = 0
        for dir in ["Kalsmritikosh"] {
            guard let en = FileManager.default.enumerator(at: root.appendingPathComponent(dir), includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in en where url.pathExtension == "swift" {
                let text = try String(contentsOf: url, encoding: .utf8)
                var rest = Substring(text)
                while let range = rest.range(of: ".createCase(workspaceID:") {
                    let tail = rest[range.upperBound...].prefix(400)
                    if let close = tail.range(of: "at:") {
                        let call = tail[..<close.lowerBound]
                        #expect(call.contains("context:"), "\(url.lastPathComponent): a case is made without its professional context")
                        calls += 1
                    }
                    rest = rest[range.upperBound...]
                }
            }
        }
        #expect(calls >= 2, "the scan sees the creation paths (\(calls))")
        let starter = try String(contentsOf: root.appendingPathComponent("Kalsmritikosh/App/AppState+StudioCase.swift"), encoding: .utf8)
        #expect(starter.contains("caseContext: CaseContextProposal.forNewWork"))
        let jobs = try String(contentsOf: root.appendingPathComponent("Kalsmritikosh/UI/PersonaJobsView.swift"), encoding: .utf8)
        #expect(jobs.contains("caseContext: context"))
    }

    @Test("The Professional Jobs intake job writes the context with the case: the confirmed one, else its own profession pre-filled")
    func intakeJobWritesContext() async throws {
        let r = try await Self.rig()
        let service = PersonaJobService(catalog: try PersonaJobCatalogComposer.composeProduction(), cases: r.cases, answers: nil, subjectDossier: nil,
                                        identityResolution: nil, analysis: nil, reliability: nil, contradictionGap: nil, custody: nil, closure: nil,
                                        findings: nil, dataLab: nil)
        let intake = try #require(await service.jobs(forPersona: SIUPersonaPackage.applicationID).first { $0.kind == .caseIntake })
        let confirmed = CaseContextProposal(personaID: "siu", assignmentID: "siu.formalExamination", country: "US",
                                            jurisdictions: [CaseJurisdictionRef(id: "iso3166-2:US-CA", kind: "subdivision")])
        let out = try await service.launch(intake, context: PersonaJobLaunchContext(workspaceID: r.workspaceID, title: "Claim 4471", actor: "Ada", at: Date(),
                                                                                    caseContext: confirmed))
        let outID = try #require(out.producedID)
        let c = try #require(try await r.contexts.resolve(caseID: outID).context)
        #expect(c.proposal.sameContext(as: confirmed) && c.origin == "created")
        let plain = try await service.launch(intake, context: PersonaJobLaunchContext(workspaceID: r.workspaceID, title: "Claim 4472", actor: "Ada", at: Date()))
        let plainID = try #require(plain.producedID)
        let p = try #require(try await r.contexts.resolve(caseID: plainID).context)
        #expect(p.personaID == "siu" && p.assignmentID?.hasPrefix("siu.") == true)
    }

    // MARK: Readers — windows, the global default, links, restart, restore, export

    @Test("Alternating A and B, changing the person's global profession and default country, and opening B by a link: each case keeps its own context")
    func alternateDefaultsAndLink() async throws {
        let r = try await Self.rig()
        let d = Self.suite()
        WorkProfile.choose(persona: .lawyer, subject: nil, d)
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        let b = try await r.cases.createCase(workspaceID: r.workspaceID, title: "B", context: Self.contextB, actor: "Ada", at: Date())
        // The shared book the screens read is filled from the ledger at creation; two windows read their own case.
        for _ in 0..<3 {
            #expect(WorkProfile.persona(forCase: a.id, d) == .lawyer)
            #expect(WorkProfile.persona(forCase: b.id, d) == .compliance)
        }
        // The person's global default changes (profession and working country): existing cases do not move.
        WorkProfile.choose(persona: .journalist, subject: nil, d)
        WorkingCountry.confirm("FR", d)
        #expect(WorkProfile.persona(forCase: a.id, d) == .lawyer && WorkProfile.persona(forCase: b.id, d) == .compliance)
        #expect(try await r.contexts.resolve(caseID: a.id).context?.country == "IN")
        #expect(try await r.contexts.resolve(caseID: b.id).context?.country == "GB")
        // …and only pre-fills new work.
        let fresh = CaseContextProposal.forNewWork(persona: nil, d)
        #expect(fresh.personaID == "journalist" && fresh.country == "FR" && fresh.assignmentID == "journalist.investigativeReporting")
        // B by a link: the link names the case only; its context comes from the ledger.
        let link = try #require(DeepLink.caseFile(id: b.id).url)
        #expect(link.absoluteString == "kalsmritikosh://case/\(b.id.uuidString)")
        guard case .caseFile(let id)? = DeepLink(url: link) else { Issue.record("the case link did not parse"); return }
        let fromLink = try await CaseContextService(database: r.db, book: CaseContextBook()).resolve(caseID: id)
        #expect(fromLink.context?.proposal.sameContext(as: Self.contextB) == true)
        #expect(DeepLink(url: URL(string: "kalsmritikosh://case/not-a-case")!) == nil)
    }

    @Test("A restart (a new app state on the same ledger) and a link both recover each case's context from the ledger")
    func restartAndLinkThroughAppState() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cs2-boot-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let url = temp.appendingPathComponent("case.sqlite")
        let first = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await first.boot(databaseURL: url)
        let ws = Workspace(title: "WS")
        try await #require(first.workspaces).upsert(ws)
        let cases = try #require(first.investigationCases)
        let a = try await cases.createCase(workspaceID: ws.id, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        let b = try await cases.createCase(workspaceID: ws.id, title: "B", context: Self.contextB, actor: "Ada", at: Date())
        await first.shutdown()
        CaseContextBook.shared.forget(a.id); CaseContextBook.shared.forget(b.id)
        #expect(CaseContextBook.shared.resolution(for: a.id) == nil)
        let second = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await second.boot(databaseURL: url)
        let contexts = try #require(second.caseContexts)
        #expect(try await contexts.resolve(caseID: a.id).context?.proposal.sameContext(as: Self.contextA) == true)
        // The link path of the app: B's context is resolved before the case opens.
        CaseContextBook.shared.forget(b.id)
        await second.openCaseLink(b.id)
        #expect(second.deepLinkCaseID == b.id && second.deepLinkMessage == nil)
        #expect(CaseContextBook.shared.resolution(for: b.id)?.context?.proposal.sameContext(as: Self.contextB) == true)
        await second.openCaseLink(UUID())
        #expect(second.deepLinkMessage?.contains("not in this library") == true)
        // A new library makes no pre-update copy.
        #expect(!FileManager.default.fileExists(atPath: PreUpgradeBackup.folder(besideLedgerAt: url).path))
        await second.shutdown()
    }

    @Test("A restore on a clean profile (no remembered per-case profession, other preferences) and an exchange export of A keep evidence, ownership, scope and context")
    func restoreAndExport() async throws {
        let r = try await Self.rig(earlierChoice: { _ in "journalist" })   // a stale remembered profession on the old Mac
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        let a2 = try await r.cases.includeSource(caseID: a.id, expectedRevision: a.revision, sourceRef: UUID().uuidString, sourceKind: .sourceVersion,
                                                 actor: "Ada", at: Date())
        let files = CaseFileRepository(database: r.db)
        var profile = try await files.profile(caseID: a.id)
        profile.owner = "Ada"
        try await files.saveProfile(profile, actor: "Ada")
        _ = try await files.addAllegation(caseID: a.id, text: "Was the delivery late?", actor: "Ada")
        // Restore: the ledger snapshot (what every backup holds), opened on a "clean profile".
        let snapshotURL = FileManager.default.temporaryDirectory.appendingPathComponent("cs2-restore-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: snapshotURL) }
        try await r.db.backupSnapshot(to: snapshotURL)
        let restored = try MigrationFixtureBuilder.reopen(at: snapshotURL)
        try await SchemaMigrations.migrate(restored)
        let clean = CaseContextService(database: restored, book: CaseContextBook(), earlierChoice: { _ in nil })
        let ctx = try #require(try await clean.resolve(caseID: a.id).context)
        #expect(ctx.proposal.sameContext(as: Self.contextA), "the restored case keeps its own context, not the preferences of the Mac it lands on")
        let restoredCases = InvestigationCaseRepository(database: restored)
        #expect(try await restoredCases.authorizedSourceRefs(caseID: a.id) == (try await r.cases.authorizedSourceRefs(caseID: a.id)))
        #expect(try await restoredCases.fetch(caseID: a.id)?.caseHeader.revision == a2.revision)
        #expect(try await CaseFileRepository(database: restored).profile(caseID: a.id).owner == "Ada")
        #expect(try await CaseFileRepository(database: restored).allegations(caseID: a.id).map(\.text) == ["Was the delivery late?"])
        // Export A (the exchange file): its context travels by stable ids; imported into a case with none, it is recorded with
        // where it came from; a case with its own keeps it and the receipt says the file's differs.
        let doc = try await files.exchangeDocument(caseID: a.id)
        #expect(doc.professionalContext?.personaID == "lawyer" && doc.professionalContext?.country == "IN" && doc.professionalContext?.jurisdictions.count == 2)
        let data = try CaseExchange.encode(doc)
        let target = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Imported", actor: "Ada", at: Date())
        let receipt = try await files.importExchange(caseID: target.id, data: data, actor: "Ada")
        #expect(receipt.unsupportedFields.isEmpty, "\(receipt.unsupportedFields)")
        let imported = try #require(try await r.contexts.resolve(caseID: target.id).context)
        #expect(imported.proposal.sameContext(as: Self.contextA) && imported.origin == "imported" && imported.provenance?.contains("exchange file") == true)
        #expect(try await r.contexts.resolve(caseID: target.id).context?.revision == 1)
        let b = try await r.cases.createCase(workspaceID: r.workspaceID, title: "B", context: Self.contextB, actor: "Ada", at: Date())
        let kept = try await files.importExchange(caseID: b.id, data: data, actor: "Ada")
        #expect(kept.limitations.contains { $0.contains("keeps its own") })
        #expect(try await r.contexts.resolve(caseID: b.id).context?.proposal.sameContext(as: Self.contextB) == true)
    }

    // MARK: Changing a live case

    @Test("A change is previewed (jobs, outputs, words, steps; evidence, scope and access unchanged), recorded with a reason as the next revision, logged and in What changed")
    func previewAndChange() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        var to = Self.contextA
        to.personaID = "forensicAccountant"; to.assignmentID = "forensicAccountant.expertEngagement"; to.country = "GB"; to.jurisdictions = []
        let preview = try await r.contexts.preview(caseID: a.id, to: to)
        let areas = Set(preview.lines.map(\.area))
        #expect(areas.isSuperset(of: ["Jobs", "Outputs", "Words", "Steps", "Country", CaseContextPreview.unchangedArea]), "\(preview.lines)")
        #expect(preview.lines.contains { $0.text.contains("who may open it do not change") })
        await #expect(throws: CaseContextError.blankReason) {
            try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: to, reason: " ", actor: "Ada")
        }
        await #expect(throws: CaseContextError.unchanged) {
            try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: Self.contextA, reason: "Same", actor: "Ada")
        }
        let c = try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: to, reason: "Instructed as an expert", actor: "Ada")
        #expect(c.revision == 2 && c.origin == "changed" && c.reason == "Instructed as an expert")
        #expect(try await r.contexts.history(caseID: a.id).map(\.revision) == [1, 2], "every earlier context is kept")
        #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM case_actions WHERE case_id = ? AND action = 'contextChanged';", [.uuid(a.id)]) == 1)
        // Append-only.
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE case_context_revisions SET country = 'US';", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE case_context_revisions SET reason = 'x';", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM case_context_revisions;", []) }
        // The ledger itself refuses a revision that does not follow the newest by one.
        await #expect(throws: (any Error).self) {
            try await r.db.withSavepoint("cs2_skip") { db in
                try db.exec("""
                    INSERT INTO case_context_revisions (id, case_id, revision, origin, country, reason, reason_sha256, actor, recorded_at)
                    VALUES (?,?,5,'changed','US','x',?, 'Ada', 1);
                    """, [.uuid(UUID()), .uuid(a.id), .text(String(repeating: "0", count: 64))])
            }
        }
    }

    @Test("The case log and What changed list the context set, confirmed and changed, each with its words")
    func whatChangedAndCaseLog() async throws {
        let f = try await CaseFileTests.fixture()
        let contexts = CaseContextService(database: f.db, book: CaseContextBook(), earlierChoice: { _ in nil })
        _ = try await contexts.confirmLegacy(caseID: f.caseID, proposal: Self.contextB, actor: "Ada")
        _ = try await contexts.change(caseID: f.caseID, expectedRevision: 1, to: Self.contextA, reason: "Now a litigation matter", actor: "Ada")
        let actions = try await f.file.actions(caseID: f.caseID).map(\.action)
        #expect(actions.contains("contextConfirmed") && actions.contains("contextChanged"))
        let projection = try #require(await caseMapLoad(f).projection)
        let load = await CaseChangeFeedService(database: f.db).load(caseID: f.caseID, projection: projection, now: Date().addingTimeInterval(1))
        let ours = load.newChanges.filter { $0.kind == .contextChanged }
        #expect(ours.contains { $0.summary.hasPrefix("Professional context confirmed") }, "\(load.newChanges.map(\.summary))")
        #expect(ours.contains { $0.summary.hasPrefix("Professional context changed") && $0.summary.contains("Now a litigation matter") })
        #expect(CaseChangeKind.contextChanged.category == .amendment && !CaseChangeKind.contextChanged.label.isEmpty)
    }

    @Test("Two changes from the same revision: one commits, the other gets a conflict naming the context now in force; re-read, it can be made")
    func concurrentEdits() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        var one = Self.contextA; one.assignmentID = "lawyer.advisory"
        var two = Self.contextA; two.country = "SG"; two.jurisdictions = []
        let contexts = r.contexts
        async let x: Result<CaseProfessionalContext, Error> = { do { return .success(try await contexts.change(caseID: a.id, expectedRevision: 1, to: one, reason: "Advice only", actor: "Ada")) } catch { return .failure(error) } }()
        async let y: Result<CaseProfessionalContext, Error> = { do { return .success(try await contexts.change(caseID: a.id, expectedRevision: 1, to: two, reason: "Singapore seat", actor: "Ben")) } catch { return .failure(error) } }()
        let results = await [x, y]
        let wins = results.compactMap { try? $0.get() }
        let conflicts = results.compactMap { r -> CaseProfessionalContext?? in
            if case .failure(let e) = r, case CaseContextError.conflict(let expected, let current)? = e as? CaseContextError, expected == 1 { return current }
            return nil
        }
        #expect(wins.count == 1 && conflicts.count == 1, "\(results)")
        #expect(conflicts.first??.revision == 2 && conflicts.first??.id == wins.first?.id, "the conflict carries the context now in force")
        let message = CaseContextError.conflict(expected: 1, current: wins.first).localizedDescription
        #expect(message.contains("change 2") && message.contains("Look at it again"))
        // Re-read and decide again: it records as revision 3.
        let now = try await r.contexts.resolve(caseID: a.id)
        let loser = wins.first?.assignmentID == "lawyer.advisory" ? two : one
        let again = try await r.contexts.change(caseID: a.id, expectedRevision: now.revision, to: loser, reason: "After re-reading", actor: "Ben")
        #expect(again.revision == 3)
    }

    @Test("A context change never widens access or touches evidence: a viewer is refused, the scope and the documents are unchanged")
    func neverBroadensAccess() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        let src = UUID().uuidString
        _ = try await r.cases.includeSource(caseID: a.id, expectedRevision: 1, sourceRef: src, sourceKind: .sourceVersion, actor: "Ada", at: Date())
        let files = CaseFileRepository(database: r.db)
        _ = try await files.grantAccess(caseID: a.id, to: "Vera", role: .viewer, reason: "Reads only", actor: "Ada")
        let before = try await ccCount(r.db, "SELECT COUNT(*) FROM case_access_grants WHERE case_id = ?;", [.uuid(a.id)])
        var to = Self.contextA; to.personaID = "journalist"; to.assignmentID = "journalist.factChecking"
        await #expect(throws: CaseAccessError.self) {
            try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: to, reason: "x", actor: "Vera")
        }
        await #expect(throws: CaseAccessError.self) { try await r.contexts.confirmLegacy(caseID: a.id, proposal: to, actor: "Vera") }
        _ = try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: to, reason: "Now a fact-check", actor: "Ada")
        #expect(try await r.cases.authorizedSourceRefs(caseID: a.id) == [src])
        #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM case_access_grants WHERE case_id = ?;", [.uuid(a.id)]) == before)
        #expect(try await r.cases.fetch(caseID: a.id)?.caseHeader.revision == 2, "the case header's own revision is not touched by a context change")
        // Reading is allowed for the viewer.
        _ = try await CaseAccessContext.$principal.withValue(.local("Vera")) { try await r.contexts.resolve(caseID: a.id) }
    }

    // MARK: Legacy cases and unknown ids

    @Test("A legacy case is neutral, never gets the device's country, suggests only from its own records (with where from), and is confirmed once — only when a local procedure needs it")
    func legacyCase() async throws {
        let remembered = UUID()
        let r = try await Self.rig(earlierChoice: { $0 == remembered ? "lawyer" : nil })
        // Legacy cases: created without a context (as before v234).
        let plain = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Old", actor: "Ada", at: Date())
        let res = try await r.contexts.resolve(caseID: plain.id)
        #expect(res == .legacy(suggestion: nil, contradictory: false) && res.persona == nil && res.revision == 0)
        #expect(res.summary.contains("not confirmed yet"))
        // A remembered profession for THIS case suggests it, with its provenance. (The remembered map is keyed by the case.)
        let r2 = try await Self.rig(earlierChoice: { _ in "lawyer" })
        let old = try await r2.cases.createCase(workspaceID: r2.workspaceID, title: "Old matter", actor: "Ada", at: Date())
        guard case .legacy(let s?, false) = try await r2.contexts.resolve(caseID: old.id) else { Issue.record("no suggestion"); return }
        #expect(s.personaID == "lawyer" && s.provenance == CaseContextSuggestion.fromEarlierChoice)
        // Contradictory records (a remembered lawyer, but an SIU job's result recorded in the case) → neutral.
        try await JobResultRepository(database: r2.db).save(caseID: old.id, jobID: try #require(SIUPersonaPackage.jobs.first { $0.kind != .caseIntake }).id,
                                                           family: .chronologyLinkage, state: .draft, content: JobResultContent(rows: [JobResultRow(title: "x")]), actor: "Ada")
        #expect(try await r2.contexts.resolve(caseID: old.id) == .legacy(suggestion: nil, contradictory: true))
        // The general workflow needs no confirmation; a local procedure asks once.
        #expect(try await r.contexts.procedureContext(caseID: plain.id, needsLocalProcedure: false) == .ready(revision: 0, resolution: res))
        #expect(try await r.contexts.procedureContext(caseID: plain.id, needsLocalProcedure: true) == .needsConfirmation(suggestion: nil))
        // The device's region is never assigned: nothing was written, and the confirmation sheet starts from "not stated".
        #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM case_context_revisions;") == 0)
        let confirmed = try await r.contexts.confirmLegacy(caseID: plain.id, proposal: CaseContextProposal(personaID: "investigator", assignmentID: "investigator.internal",
                                                                                                          country: "unspecified"), actor: "Ada")
        #expect(confirmed.revision == 1 && confirmed.origin == "legacyConfirmed" && confirmed.country == CaseCountry.unspecified)
        #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM case_actions WHERE case_id = ? AND action = 'contextConfirmed';", [.uuid(plain.id)]) == 1)
        do { _ = try await r.contexts.confirmLegacy(caseID: plain.id, proposal: CaseContextProposal(personaID: "lawyer", assignmentID: nil, country: "US"), actor: "Ada")
            Issue.record("confirmed twice")
        } catch let e as CaseContextError {
            guard case .conflict(0, let current?) = e else { Issue.record("\(e)"); return }
            #expect(current.id == confirmed.id)
        }
        #expect(try await r.contexts.procedureContext(caseID: plain.id, needsLocalProcedure: true) == .ready(revision: 1, resolution: .recorded(confirmed)))
        // Pre-fill for new work uses only a CONFIRMED default country — the device's region is a suggestion, never stored.
        let d = Self.suite()
        #expect(CaseContextProposal.forNewWork(persona: .lawyer, d).country == CaseCountry.unspecified)
        #expect(WorkingCountry.confirmed(d) == nil)
    }

    @Test("Unknown stored ids survive a round trip: a profession, assignment, country, jurisdiction kind, extra field and pack this build does not know are kept and written back unchanged")
    func unknownIDsRoundTrip() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", actor: "Ada", at: Date())
        let future = CaseJurisdictionRef(id: "pack:in-civil/forum/dl-hc", kind: "tribunalBench", secondary: true, label: "Bench 4",
                                         extra: ["packRef": "in-civil@3", "seat": "New Delhi"])
        let p = CaseContextProposal(personaID: "auditor", assignmentID: "auditor.statutory", country: "XK", jurisdictions: [future],
                                    packID: "in-civil-procedure", packVersion: "2027.1", terminologyID: "term.formal")
        let c = try await r.contexts.confirmLegacy(caseID: a.id, proposal: p, actor: "Ada")
        #expect(c.personaID == "auditor" && c.persona == nil && c.assignmentID == "auditor.statutory" && c.country == "XK")
        #expect(c.jurisdictions == [future] && c.packID == "in-civil-procedure" && c.packVersion == "2027.1" && c.terminologyID == "term.formal")
        #expect(CaseAssignmentCatalog.label("auditor.statutory") == "auditor.statutory")
        // A change of one field carries every other stored id unchanged.
        var next = c.proposal
        next.country = "IN"
        let c2 = try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: next, reason: "Seat moved", actor: "Ada")
        #expect(c2.personaID == "auditor" && c2.assignmentID == "auditor.statutory" && c2.jurisdictions == [future] && c2.packVersion == "2027.1")
        let raw = try #require(try await r.db.query("SELECT jurisdictions_json FROM case_context_revisions WHERE revision = 2 AND case_id = ?;", [.uuid(a.id)]).first?.string(0))
        #expect(raw.contains("\"seat\":\"New Delhi\"") && raw.contains("\"kind\":\"tribunalBench\""), "\(raw)")
        // A stored list this build cannot read at all is kept as its raw text, never dropped.
        #expect(CaseJurisdictionRef.decodeList("{not json").first?.extra["raw"] == "{not json")
        #expect(CaseCountry.normalized(" gb ") == "GB" && CaseCountry.normalized("International") == "international" && CaseCountry.normalized("") == "unspecified")
        #expect(CaseJurisdictionRef.typed("in-mh", kind: "subdivision")?.id == "iso3166-2:IN-MH")
        #expect(CaseJurisdictionRef.typed("Employment Tribunal", kind: "forum")?.id == "text:Employment Tribunal")
    }

    @Test("Assignment types: every profession has a stable, unique list with translation keys and English labels; the first is the default")
    func assignmentCatalog() {
        let ids = CaseAssignmentCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for p in WorkPersona.allCases {
            let types = CaseAssignmentCatalog.types(forPersona: p.rawValue)
            #expect(types.count >= 2, "\(p.rawValue)")
            #expect(types.allSatisfy { $0.id.hasPrefix(p.rawValue + ".") && $0.labelKey == "context.assignment.\($0.id)" && !$0.english.isEmpty })
            #expect(CaseAssignmentCatalog.defaultID(forPersona: p.rawValue) == types.first?.id)
        }
        #expect(CaseAssignmentCatalog.defaultID(forPersona: "investigator") == "investigator.internal", "internal investigation by default; policing only when chosen")
        #expect(CaseAssignmentCatalog.type("investigator.policing")?.asksFor == "forum")
        #expect(CaseAssignmentCatalog.type("compliance.endorsementReview")?.asksFor == "regulator")
        #expect(CaseAssignmentCatalog.type("journalist.factChecking")?.asksFor == nil)
        #expect(CaseCountry.allCodes().count > 200 && CaseCountry.allCodes().contains("IN") && !CaseCountry.allCodes().contains("001"))
    }

    // MARK: Schema, audit, erasure, Work Center, team

    @Test("v233 → v234: existing cases get no context (neutral, never the device's country), every seal kept, caseContext admitted, guards and tombstone triggers made again, registered")
    func migrationV234() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 233)
        let ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,1,1);", [.uuid(ws), .text("WS")])
        let old = UUID()
        try await db.exec("""
            INSERT INTO investigation_cases (id, workspace_id, title, status, revision, actor, created_at, updated_at) VALUES (?,?,'Old','open',1,'Ada',1,1);
            """, [.uuid(old), .uuid(ws)])
        try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at, key_id) VALUES (1,'workflowTemplate',?,1,'p','g','e',1,'k');",
                          [.uuid(UUID())])
        await #expect(throws: (any Error).self, "v233 does not admit the new source") {
            try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at) VALUES (2,'caseContext',?,1,'p','e','f',1);", [.uuid(UUID())])
        }
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        let kept = try #require(try await db.query("SELECT entry_hash, key_id FROM audit_chain WHERE seq = 1;").first)
        #expect(kept.string(0) == "e" && kept.string(1) == "k")
        try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at) VALUES (2,'caseContext',?,1,'p','e','f',1);", [.uuid(UUID())])
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE audit_chain SET entry_hash = 'x';", []) }
        #expect(try await ccCount(db, "SELECT COUNT(*) FROM case_context_revisions;") == 0, "the migration assigns nothing to an existing case")
        let r = try await CaseContextService(database: db, book: CaseContextBook(), earlierChoice: { _ in nil }).resolve(caseID: old)
        #expect(r == .legacy(suggestion: nil, contradictory: false))
        let triggers = Set(try await db.query("SELECT name FROM sqlite_master WHERE type = 'trigger' AND name LIKE 'audit_seal_tombstone_%';").compactMap { $0.string(0) })
        for t in ["case_context_revisions", "case_workflow_template_uses", "case_map_layout_events", "case_actions"] {
            #expect(triggers.contains("audit_seal_tombstone_\(t)"), "\(t)")
        }
        #expect(try await ccCount(db, "SELECT COUNT(*) FROM append_only_logs WHERE table_name = 'case_context_revisions';") == 1)
        #expect(CaseDataInventory.entry("case_context_revisions")?.lifecycle == .caseID)
        #expect(try await db.withSavepoint("inv") { d in try CaseDataInventory.unregistered(d) }.isEmpty)
        #expect(SchemaMigrations.createdTables(inMigration: 234) == ["case_context_revisions"])
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }

    @Test("Before an upgrade a recoverable copy of the library is kept (old schema, manifest, restorable); a current or new library makes none; only the newest copy is kept")
    func preUpgradeBackup() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cs2-pre-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("ledger.sqlite")
        let db = try await MigrationFixtureBuilder.database(atVersion: 233, at: url)
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,1,1);", [.uuid(UUID()), .text("Kept")])
        #expect(await PreUpgradeBackup.makeIfUpgrading(database: db, ledgerURL: url, signingKey: nil, latest: 233) == nil)
        #expect(!FileManager.default.fileExists(atPath: PreUpgradeBackup.folder(besideLedgerAt: url).path), "a current library makes no copy")
        let made = await PreUpgradeBackup.makeIfUpgrading(database: db, ledgerURL: url, signingKey: nil)
        #expect(made == nil, "the pre-update copy failed: \(made ?? "")")   // CI run 48664620737 failed here without saying why
        let folder = PreUpgradeBackup.folder(besideLedgerAt: url)
        let copies = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        #expect(copies.count == 1)
        let copy = try #require(copies.first)
        let (manifest, verdict) = try BackupService().inspect(backupFolder: copy)
        #expect(manifest.schemaVersion == 233 && manifest.coverage == .ledgerOnly && verdict.ok, "\(verdict)")
        // The copy is the library as it was: it opens at v233 with its rows, and migrates forward on restore.
        let reopened = try MigrationFixtureBuilder.reopen(at: copy.appendingPathComponent("ledger.sqlite"))
        #expect(try await reopened.currentUserVersion() == 233)
        #expect(try await ccCount(reopened, "SELECT COUNT(*) FROM workspaces WHERE title = 'Kept';") == 1)
        // Upgrade, then a later upgrade: the older copy is replaced by the newer one.
        try await SchemaMigrations.migrate(db)
        #expect(await PreUpgradeBackup.makeIfUpgrading(database: db, ledgerURL: url, signingKey: nil, latest: SchemaMigrations.latestVersion + 1) == nil)
        let after = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        #expect(after.count == 1 && after.first?.lastPathComponent.contains("schema \(SchemaMigrations.latestVersion)") == true, "\(after.map(\.lastPathComponent))")
        // A new library (schema 0) makes none.
        let fresh = try Database(url: dir.appendingPathComponent("new.sqlite"))
        #expect(await PreUpgradeBackup.makeIfUpgrading(database: fresh, ledgerURL: dir.appendingPathComponent("new.sqlite"), signingKey: nil) == nil)
        #expect(try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).count == 1)
    }

    @Test("Each context revision is sealed as 'caseContext'; the case's record check counts it; an edit breaks verify()")
    func sealedAndTamper() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        var to = Self.contextA; to.country = "GB"; to.jurisdictions = []
        _ = try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: to, reason: "Moved to London", actor: "Ada")
        let chain = AuditChainService(database: r.db, secret: Data("cs2-test".utf8), eventProvider: { try await CaseAuditSources.events(r.db) })
        #expect(try await chain.seal() > 0)
        #expect(try await chain.verify().isIntact)
        #expect(try await ccCount(r.db, "SELECT COUNT(*) FROM audit_chain WHERE source = 'caseContext';") == 2)
        let check = try await chain.checkCase { AuditChainService.names(case: a.id, $0) }
        #expect(check.isIntact && check.waiting == 0)
        try await r.db.exec("DROP TRIGGER IF EXISTS case_context_revisions_fixed;")
        try await r.db.exec("UPDATE case_context_revisions SET country = 'US' WHERE revision = 2 AND case_id = ?;", [.uuid(a.id)])
        #expect(try await !chain.verify().isIntact)
    }

    @Test("Erasure: a case erasure removes its contexts (tombstoned, the chain still verifies); a person erasure clears a reason naming them and keeps the seal; a full erase empties them")
    func erasure() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        let contexts = try #require(f.state.caseContexts)
        let chain = try #require(f.state.auditChain)
        let p = try await SEC07ErasureReachTests.person(f)
        // Case A: confirmed, then changed. Case B: confirmed, then changed with a reason naming the person.
        _ = try await contexts.confirmLegacy(caseID: f.caseA, proposal: Self.contextA, actor: "Tester")
        _ = try await contexts.change(caseID: f.caseA, expectedRevision: 1, to: Self.contextB, reason: "Reassigned", actor: "Tester")
        _ = try await contexts.confirmLegacy(caseID: f.caseB, proposal: Self.contextB, actor: "Tester")
        _ = try await contexts.change(caseID: f.caseB, expectedRevision: 1, to: Self.contextA, reason: "Asked by \(p.name) in writing", actor: "Tester")
        #expect(try await chain.seal() > 0)
        let out = try await f.state.eraseCase(f.caseA, eraseExclusiveSources: false, reason: "Client request", legalBasis: nil, actor: "Tester")
        #expect(out.report.refused == nil, "\(out.report.refused ?? "")")
        #expect(try await ccCount(f.db, "SELECT COUNT(*) FROM case_context_revisions WHERE case_id = ?;", [.uuid(f.caseA)]) == 0)
        #expect(try await ccCount(f.db, "SELECT COUNT(*) FROM audit_chain_tombstones WHERE tbl = 'case_context_revisions';") == 2)
        #expect(try await chain.verify().isIntact)
        let personOut = try await f.state.erasePerson(p.id, reason: "Subject request", legalBasis: nil, actor: "Tester")
        #expect(personOut.report.refused == nil, "\(personOut.report.refused ?? "")")
        let rows = try await f.db.query("SELECT reason, reason_erased_at, country FROM case_context_revisions WHERE case_id = ? ORDER BY revision;", [.uuid(f.caseB)])
        #expect(rows.count == 2 && rows[1].string(0) == "" && rows[1].double(1) != nil && rows[1].string(2) == "IN", "the context is kept, the reason naming them cleared")
        #expect(rows[0].string(0) != "", "a reason that does not name them stays")
        #expect(try await contexts.history(caseID: f.caseB).last?.reason == nil)
        #expect(try await chain.seal() >= 0)
        #expect(try await chain.verify().isIntact, "the seal uses the reason's digest, which the erasure keeps")
        _ = await f.state.deleteAllData()
        #expect(try await ccCount(f.db, "SELECT COUNT(*) FROM case_context_revisions;") == 0)
        await f.state.shutdown()
    }

    @Test("Work Center: a case-originated run records its case and the context revision in force; a standalone run stays unbound; a later change leaves the run's revision")
    func workCenterRunBinding() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        let legacy = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Old", actor: "Ada", at: Date())
        let repo = WorkCenterRepository(database: r.db)
        let def = try #require(WCCatalog.all.first)
        let binding = try await r.contexts.runBinding(caseID: a.id, actor: "Ada")
        #expect(binding.caseID == a.id && binding.contextRevision == 1)
        let run = try await repo.createRun(defID: def.defID, title: "Bound", actor: "Ada", at: Date(), caseID: binding.caseID, caseContextRevision: binding.contextRevision)
        #expect(run.caseID == a.id && run.caseContextRevision == 1)
        var to = Self.contextA; to.assignmentID = "lawyer.advisory"
        _ = try await r.contexts.change(caseID: a.id, expectedRevision: 1, to: to, reason: "Advice", actor: "Ada")
        #expect(try await repo.run(run.id)?.caseContextRevision == 1, "a run keeps the context it was started under")
        let preview = try await r.contexts.preview(caseID: a.id, to: Self.contextA)
        #expect(preview.lines.contains { $0.text.contains("1 Work Center run(s) of this case keep") })
        let second = try await r.contexts.runBinding(caseID: a.id, actor: "Ada")
        #expect(second.contextRevision == 2)
        // A legacy case runs the general workflow without being interrupted (revision 0 = not yet confirmed).
        #expect(try await r.contexts.runBinding(caseID: legacy.id, actor: "Ada").contextRevision == 0)
        let standalone = try await repo.createRun(defID: def.defID, title: "Standalone", actor: "Ada", at: Date())
        #expect(standalone.caseID == nil && standalone.caseContextRevision == nil)
        // The Work Center screen binds a job handed off from a case.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let view = try String(contentsOf: root.appendingPathComponent("Kalsmritikosh/UI/WorkCenterView.swift"), encoding: .utf8)
        #expect(view.contains("contexts.runBinding(caseID: caseID") && view.contains("caseContextRevision: binding.map"))
    }

    @Test("Team folder: the case's context is published (team folders only), another member's copy sees it, and taking it is a recorded decision")
    func teamExchange() async throws {
        let r = try await Self.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "A", context: Self.contextA, actor: "Ada", at: Date())
        let ctx = try #require(try await r.contexts.resolve(caseID: a.id).context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cs2-team-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try TeamCase.create(at: root, name: "Team", purpose: .team)
        let key = Curve25519.Signing.PrivateKey()
        let member = try folder.join(displayName: "Ada", key: key)
        try folder.publishContext(CaseTeamContextRecord(ctx), member: member, key: key)
        try folder.publishContext(CaseTeamContextRecord(ctx), member: member, key: key)   // idempotent
        let entries = folder.verifiedEntries().entries
        #expect(entries.filter { $0.entry.action == "context" }.count == 1)
        let seen = try #require(folder.latestContext(in: entries))
        #expect(seen.value.proposal.sameContext(as: Self.contextA) && seen.value.sourceRevision == 1 && seen.value.recordedBy == "Ada")
        // A contribution folder never receives the case's work.
        let contribution = try TeamCase.create(at: root.appendingPathComponent("c", isDirectory: true), name: "C", purpose: .contribution)
        let m2 = try contribution.join(displayName: "Ada", key: key)
        try contribution.publishContext(CaseTeamContextRecord(ctx), member: m2, key: key)
        #expect(contribution.latestContext(in: contribution.verifiedEntries().entries) == nil)
        // Another member's local copy (a case with a different context) takes it only by a recorded decision.
        let mine = try await r.cases.createCase(workspaceID: r.workspaceID, title: "My copy", context: Self.contextB, actor: "Ben", at: Date())
        let taken = try await r.contexts.adoptTeamContext(caseID: mine.id, expectedRevision: 1, team: seen.value, actor: "Ben")
        #expect(taken.revision == 2 && taken.origin == "team" && taken.proposal.sameContext(as: Self.contextA) && taken.reason?.contains("team folder") == true)
    }
}
