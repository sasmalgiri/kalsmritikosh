//
//  FormStandardsALeftoverTests.swift
//  KalsmritikoshTests
//
//  The two items A_RESULT.md left open (owner instructions 2026-12-12):
//  (a) a privilege log's withheld documents are recorded as described references — "withheld — described, not released" —
//      in the manifest, with their versions, and are NOT rechecked as released sources, so a log of privileged documents
//      still issues; a document the log releases is cited and rechecked like any source;
//  (b) the case-file report route refuses an empty report body (the Form standards §A5 guard): recorded, no file.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("A_RESULT leftovers — privilege-log described references; the case-file report's empty-body guard")
struct FormStandardsALeftoverTests {

    static func privileged(_ s: SliceRig, _ version: UUID) async throws {
        _ = try await SensitiveScopeRepository(database: s.f.db).assign(
            target: SensitiveScopeTarget(kind: .sourceVersion, id: version), sensitivity: .confidential,
            authority: .userConfirmed(actorID: "Ada", confirmationID: UUID(), privileged: true), reason: "legal advice")
    }

    @Test("(a) A log of privileged documents issues: withheld entries are described, not released (recorded, not rechecked); a released entry is cited and rechecked")
    func privilegeLogDescribedReferences() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let advice = try await CaseFileTestSources.seedPassage(s.f.db, cases: s.f.cases, caseID: s.caseID, name: "counsel-advice.eml",
                                                               text: "Counsel's advice on the settlement.")
        let minutes = try await CaseFileTestSources.seedPassage(s.f.db, cases: s.f.cases, caseID: s.caseID, name: "board-minutes.txt",
                                                                text: "Minutes of the board meeting.")
        var withheld = PrivilegeReviewItem(documentName: "Email 14 March (counsel)", preview: "Counsel's advice…")
        withheld.sourceVersionID = advice.version
        var released = PrivilegeReviewItem(documentName: "Board minutes 2 March", preview: "Minutes…")
        released.sourceVersionID = minutes.version
        let paper = PrivilegeReviewItem(documentName: "Handwritten note (paper file 7)", preview: "Note…")
        var review = PrivilegeReview(caseID: s.caseID, title: "Harbour v Wells — privilege", scheme: .indiaPilot, items: [withheld, released, paper])
        try review.classifyAndAdvance(classification: "in.professional", reason: "Advice from counsel", furtherReview: false, by: "Ben")
        try review.classifyAndAdvance(classification: "none", reason: "", furtherReview: false, by: "Ben")
        try review.classifyAndAdvance(classification: "none", reason: "", furtherReview: false, by: "Ben")
        let refs = review.sourceReferences
        #expect(refs.filter(\.isWithheld).map(\.sourceVersionID) == [advice.version])
        #expect(refs.filter { !$0.isWithheld && !$0.isManual }.map(\.sourceVersionID) == [minutes.version])
        #expect(refs.filter(\.isManual).map(\.locator) == ["Handwritten note (paper file 7)"])
        // The withheld document is privileged in the case: the log still issues.
        try await Self.privileged(s, advice.version)
        try await s.store.save(review, actor: "Ben")
        let (issued, text) = try await s.issue(review, template: "law.privilegeReview.final") { [review] in review.markdown() }
        #expect(!issued.reused && text.contains("Email 14 March (counsel)"))
        let m = try await FormStandardsATests.manifest(s, issued.outputID)
        #expect(m.withheldReferences?[advice.version.uuidString] == ["Email 14 March (counsel)"], "recorded as withheld — described, not released")
        #expect(m.sourceVersions == [minutes.version.uuidString], "only the released document is cited")
        #expect(m.sourceLocators?[minutes.version.uuidString] == ["Board minutes 2 March"] && m.sourceLocators?[advice.version.uuidString] == nil)
        #expect(m.manualReferences == ["Handwritten note (paper file 7)"])
        // A document the log RELEASES is rechecked: once it is restricted, the log is refused with the reason.
        try await Self.privileged(s, minutes.version)
        await #expect(throws: CaseOutputError.sourcesWithdrawn(1)) {
            _ = try await s.issue(review, template: "law.privilegeReview.final") { [review] in review.markdown() }
        }
        // Before classification an entry is described, never released.
        let fresh = PrivilegeReview(caseID: s.caseID, title: "t", scheme: .indiaPilot, items: [released])
        #expect(fresh.sourceReferences.allSatisfy { $0.isWithheld })
    }

    @Test("(a) Older references and manifests read unchanged: no withheld field means released; withheld is omitted when false")
    func compatibility() throws {
        let old = try JSONDecoder().decode(CaseOutputSourceReference.self, from: Data(#"{"locator":"Statement p.1"}"#.utf8))
        #expect(!old.isWithheld && old.isManual)
        let json = String(decoding: try JSONEncoder().encode(CaseOutputSourceReference(sourceVersionID: nil, locator: "x")), as: UTF8.self)
        #expect(!json.contains("withheld"))
        #expect(CaseOutputService.citations([], adding: [CaseOutputSourceReference(sourceVersionID: UUID(), locator: "x", withheld: true)]).isEmpty,
                "a withheld reference is never cited")
    }

    @Test("(b) The case-file report: an empty body is refused and recorded — no package, no file; a report with content still prepares")
    func reportEmptyBody() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        await #expect(throws: CaseOutputError.emptyBusinessContent) {
            _ = try await s.outputs.prepareReportDocument(caseID: s.caseID, format: .pdf, actor: "Ada", issuance: .testDefault) { _ in " \n" }
        }
        let records = try await s.outputs.outputs(caseID: s.caseID)
        #expect(records.filter { $0.status == .refused }.count == 1 && !records.contains { $0.status == .written })
        let ok = try await s.outputs.prepareReportDocument(caseID: s.caseID, format: .pdf, actor: "Ada", issuance: .testDefault) {
            CaseFileDocuments.caseFileReport($0, by: "Ada")
        }
        #expect(ok.data.starts(with: Data("%PDF".utf8)))
    }
}
