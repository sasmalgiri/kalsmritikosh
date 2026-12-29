//
//  FormatCoverageProtectedMemberTests.swift
//  KalsmritikoshTests
//
//  Format coverage D13 (2026-12-21): a password-protected file inside a ZIP was recorded (container_members
//  `secret.txt: encrypted`) but no person was told — the receipt said "unreadable", the case list "Partly read" and
//  Needs attention had no line. Now the case list names it with the password remedy, and Sources ▸ Needs attention lists
//  it with what can be done: a ZIP's encrypted files are not opened by this app, so it says so and offers "Request a
//  copy" (an evidence request in the case holding the archive); a RAR / 7z is opened with "Enter password…".
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Format coverage D13 — a password-protected file inside an archive is shown to a person", .serialized)
struct FormatCoverageProtectedMemberTests {

    @Test("The ZIP with secret.txt: the case list names it, Needs attention lists it, a copy can be requested")
    func protectedMemberInZip() async throws {
        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("US-encrypted-member.zip")
        try FileManager.default.copyItem(at: FormatCorpus.folder.appendingPathComponent("US-encrypted-member.zip"), to: url)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let root = try #require(try await r.db.query("SELECT id FROM source_versions WHERE filename = ? LIMIT 1;",
                                                     [.text("US-encrypted-member.zip")]).first?.uuid(0))

        // The summary.
        let summary = try #require(await ContainerReadingSummary.load(database: r.db, sourceVersionID: root))
        #expect(summary.protected == ["secret.txt"])
        #expect(summary.read >= 1, "the readable file beside it was read")

        // The case list: the archive's line names the protected file and offers the password remedy.
        let intake = InvestigationWorkspaceIntake(cases: r.cases, workspaces: WorkspaceRepository(database: r.db),
                                                  coverage: CaseCoverageRepository(database: r.db))
        let entry = try #require(try await intake.intakeList(caseID: r.caseID).first { $0.sourceVersionID == root })
        #expect(entry.stageDetail?.hasPrefix("1 file inside is password-protected: secret.txt") == true, "\(entry.stageDetail ?? "nil")")
        #expect(entry.remedies.contains(.providePassword))

        // Sources ▸ Needs attention.
        let members = await ContainerReadingSummary.protectedMembers(database: r.db)
        let m = try #require(members.first)
        #expect(members.count == 1 && m.memberName == "secret.txt" && m.containerName == "US-encrypted-member.zip")
        #expect(!m.passwordOpensIt, "a ZIP's encrypted files are not opened by this app")
        #expect(SourcesView.protectedMemberNote(m).contains("cannot open password-protected files inside a ZIP"))

        // Request a copy: made in the case that holds the archive.
        let made = try await UnreadSourceCopyRequest(database: r.db)
            .request(sourceVersionID: m.containerVersionID, filename: m.memberName, reason: "it is password-protected inside \(m.containerName)", actor: "Ada")
        #expect(made == [r.caseID])
        let requests = try await InvestigationAnalysisRepository(database: r.db).requests(caseID: r.caseID)
        #expect(requests.first?.description.contains("secret.txt") == true)
    }

    @Test("A RAR or 7z member is opened with the archive's password")
    func archiveKinds() {
        let v = UUID()
        #expect(ContainerReadingSummary.ProtectedMember(containerVersionID: v, containerName: "a.7z", containerType: .sevenZip, memberPath: "x/y.txt").passwordOpensIt)
        #expect(ContainerReadingSummary.ProtectedMember(containerVersionID: v, containerName: "a.rar", containerType: .rar, memberPath: "y.txt").passwordOpensIt)
        #expect(!ContainerReadingSummary.ProtectedMember(containerVersionID: v, containerName: "a.zip", containerType: .zip, memberPath: "y.txt").passwordOpensIt)
        #expect(ContainerReadingSummary.ProtectedMember(containerVersionID: v, containerName: "a.7z", containerType: .sevenZip, memberPath: "x/y.txt").memberName == "y.txt")
    }
}
#endif
