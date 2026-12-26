//
//  ProcedurePackTests.swift
//  KalsmritikoshTests
//
//  CS4 (owner instructions 2026-12-10, Deep Engineering §4; Language and Country §3, §5.3) — the pack format and the loader,
//  without a ledger: every pack and rule carries its declared parts; an explicit country is required; a subdivision is asked
//  only when the pack needs it; an unimplemented jurisdiction (France + lawyer) and the nearest country (Ireland, Scotland)
//  get the general workflow, never another country's rules; an outdated pack falls back and says why; a pinned older edition
//  is kept; a cross-border overlap waits for a decision; the CNR is a format hint only; the context line, the live gate, the
//  SOP handbook, the report and the certificate print the same statement; resolution is the same in all 11 languages; the
//  published coverage list matches the packs.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("CS4 — procedure packs: format, loader, statement, coverage")
struct ProcedurePackTests {

    static let today = ProcedurePack.day(2026, 12, 11)
    static let india = CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "IN",
                                           jurisdictions: [CaseJurisdictionRef(id: "text:High Court of Delhi", kind: "forum", label: "High Court of Delhi")])
    static func ew(_ sub: String? = "GB-ENG", assignment: String = "investigator.policing", secondary: [CaseJurisdictionRef] = []) -> CaseContextProposal {
        CaseContextProposal(personaID: "investigator", assignmentID: assignment, country: "GB",
                            jurisdictions: (sub.map { [CaseJurisdictionRef(id: "iso3166-2:\($0)", kind: "subdivision", label: $0)] } ?? []) + secondary)
    }

    @Test("Every bundled pack declares id, version, scope, effective period, sources, review date, maintainer, rules with id/scope/source/version/authority/exception/effect/class, and per assignment its terms, screen, typed fields, conventions, transitions, decision-makers, handoffs, documents, outputs and test cases; both are pilots")
    func packFormat() {
        let packs = ProcedurePackLibrary.bundled.packs
        #expect(packs.count == 2)
        #expect(Set(packs.map(\.id)).count == packs.count)
        for p in packs {
            #expect(!p.packID.isEmpty && !p.version.isEmpty && !p.maintainer.isEmpty)
            #expect(p.status == .pilot, "neither pilot is validated")
            #expect(L10n.withLanguage(.en) { p.status.label } == "Pilot — not yet reviewed by a practitioner")
            #expect(p.reviewDue > p.effectiveFrom && p.outdated(at: Self.today) == nil)
            #expect(!p.sources.isEmpty && p.sources.allSatisfy { $0.url?.hasPrefix("https://") ?? true })
            #expect(!p.scope.countries.isEmpty && p.scope.countries.allSatisfy(CaseCountry.isISOCode))
            for a in p.scope.assignments { #expect(CaseAssignmentCatalog.type(a) != nil, "\(a)"); #expect(p.spec(a) != nil, "\(a) has its spec") }
            #expect(Set(p.rules.map(\.id)).count == p.rules.count)
            let sourceIDs = Set(p.sources.map(\.id))
            for r in p.rules {
                #expect(!r.version.isEmpty && !r.scope.isEmpty && Set(r.scope).isSubset(of: Set(p.scope.assignments)), "\(r.id)")
                #expect(Set(r.sourceIDs).isSubset(of: sourceIDs), "\(r.id) cites a declared source")
                for t in [r.text, r.authority, r.effect, r.exceptionPolicy] { #expect(!t.english.isEmpty && t.key.hasPrefix("procedure."), "\(r.id)") }
            }
            #expect(Set(p.rules.map(\.ruleClass)).count >= 2, "binding requirements, office policy and optional practice are told apart")
            for s in p.assignments {
                #expect(!s.primaryScreen.isEmpty && !s.terms.isEmpty && !s.fields.isEmpty && !s.decisionMakers.isEmpty && !s.handoffs.isEmpty)
                #expect(!s.requiredDocuments.isEmpty && !s.outputs.isEmpty && !s.transitions.isEmpty && !s.testCases.isEmpty && !s.dateRules.isEmpty)
                #expect(Set(s.fields.map(\.id)).count == s.fields.count)
                let roles = Set(s.decisionMakers.map(\.id))
                for t in s.transitions { #expect(Set(t.by).isSubset(of: roles), "\(t.record) \(t.from)→\(t.to)") }
                for d in s.dateRules { #expect(p.rules.contains { $0.id == d.ruleID }, "\(d.id)") }
                for t in s.terms { #expect(!t.official.isEmpty) }
            }
        }
    }

    @Test("The loader: explicit country required; India litigation → Pilot A; England or Wales → Pilot B only once the subdivision is chosen; Scotland, Northern Ireland, Ireland, Nepal and France get the general workflow, never a neighbour's rules")
    func loaderRules() {
        let lib = ProcedurePackLibrary.bundled
        var unstated = Self.india; unstated.country = CaseCountry.unspecified
        #expect(ProcedureLoader.resolve(unstated, overlapDecision: nil, at: Self.today) == .general(.countryNotStated))
        #expect(ProcedureLoader.resolve(ProcedureLoader.pinned(Self.india, at: Self.today), overlapDecision: nil, at: Self.today).pack?.packID == ProcedurePacksBundled.indiaCourtLinkedID)
        // Only the litigation assignment: an Indian contract review is general.
        var contract = Self.india; contract.assignmentID = "lawyer.contractReview"
        #expect(ProcedureLoader.resolve(contract, overlapDecision: nil, at: Self.today).isGeneral)
        // GB asks the subdivision (and only then); England and Wales are covered, Scotland and Northern Ireland are not.
        guard case .general(.jurisdictionNeeded(_, "subdivision", let offered)) = ProcedureLoader.resolve(Self.ew(nil), overlapDecision: nil, at: Self.today) else {
            Issue.record("GB without a subdivision must ask for it"); return
        }
        #expect(offered.contains("GB-SCT") && offered.contains("GB-ENG"))
        #expect(ProcedureLoader.resolve(ProcedureLoader.pinned(Self.ew("GB-ENG"), at: Self.today), overlapDecision: nil, at: Self.today).pack?.packID == ProcedurePacksBundled.englandWalesID)
        #expect(ProcedureLoader.resolve(ProcedureLoader.pinned(Self.ew("GB-WLS", assignment: "investigator.internal"), at: Self.today), overlapDecision: nil, at: Self.today).pack != nil)
        #expect(ProcedureLoader.resolve(Self.ew("GB-SCT"), overlapDecision: nil, at: Self.today) == .general(.outOfScope(packID: ProcedurePacksBundled.englandWalesID, given: "GB-SCT")))
        #expect(ProcedureLoader.resolve(Self.ew("GB-NIR"), overlapDecision: nil, at: Self.today).isGeneral)
        // The nearest country never borrows: Ireland (next to GB), Nepal (next to IN), and the investigator incident route in England.
        var ie = Self.ew(nil); ie.country = "IE"
        #expect(ProcedureLoader.resolve(ie, overlapDecision: nil, at: Self.today) == .general(.noPack(country: "IE", assignmentID: "investigator.policing")))
        var np = Self.india; np.country = "NP"
        #expect(ProcedureLoader.resolve(np, overlapDecision: nil, at: Self.today).isGeneral)
        #expect(ProcedureLoader.resolve(Self.ew("GB-ENG", assignment: "investigator.incident"), overlapDecision: nil, at: Self.today).isGeneral)
        // A case follows only the pack it pinned: an unpinned India litigation context is general, and says the pack exists.
        let unpinned = ProcedureLoader.resolve(Self.india, overlapDecision: nil, at: Self.today)
        #expect(unpinned == .general(.packAvailable(packID: ProcedurePacksBundled.indiaCourtLinkedID, version: ProcedurePacksBundled.indiaCourtLinkedMatter.version)))
        #expect(CaseProcedureStatement.englishLine(Self.india, unpinned).contains("was recorded without it"))
        // A pinned India pack never follows the case into another country.
        var moved = ProcedureLoader.pinned(Self.india, at: Self.today); moved.country = "PK"
        #expect(ProcedureLoader.resolve(moved, overlapDecision: nil, at: Self.today, library: lib).isGeneral)
    }

    @Test("Third test: an unimplemented jurisdiction (France + lawyer) runs the general workflow, pins nothing and says so in plain words")
    func unimplementedJurisdictionIsGeneral() {
        let fr = CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "FR")
        let r = ProcedureLoader.resolve(fr, overlapDecision: nil, at: Self.today)
        #expect(r == .general(.noPack(country: "FR", assignmentID: "lawyer.litigation")))
        #expect(ProcedureLoader.pin(for: fr, at: Self.today) == nil)
        let line = CaseProcedureStatement.englishLine(fr, r)
        #expect(line.hasPrefix("General workflow — no country-specific procedure for France / Litigation."), "\(line)")
        #expect(line.contains("no other country's rules or deadlines are applied"))
    }

    @Test("An outdated pack (review overdue, expired, not yet effective) gives the general workflow and says why; a pinned older edition stays the case's; a pinned edition this build lacks is kept and disclosed")
    func outdatedAndPinnedEditions() throws {
        let later = ProcedurePack.day(2027, 7, 1)
        let r = ProcedureLoader.resolve(ProcedureLoader.pinned(Self.india, at: Self.today), overlapDecision: nil, at: later)
        guard case .general(.outdated(_, _, .reviewOverdue)) = r else { Issue.record("review overdue → general: \(r)"); return }
        #expect(CaseProcedureStatement.englishLine(Self.india, r).contains("its review was due on"))
        // Two editions of one pack: a new case pins the newest current one; a case pinned to the older keeps it.
        let v1 = ProcedurePacksBundled.indiaCourtLinkedMatter
        let v2 = ProcedurePack(packID: v1.packID, version: "2027.06-pilot.2", name: v1.name, status: .pilot, scope: v1.scope,
                               effectiveFrom: ProcedurePack.day(2027, 6, 1), effectiveUntil: nil, reviewDue: ProcedurePack.day(2028, 1, 1),
                               maintainer: v1.maintainer, sources: v1.sources, rules: v1.rules, assignments: v1.assignments, deviations: v1.deviations)
        let expiredV1 = ProcedurePack(packID: v1.packID, version: v1.version, name: v1.name, status: .pilot, scope: v1.scope,
                                      effectiveFrom: v1.effectiveFrom, effectiveUntil: ProcedurePack.day(2027, 5, 31), reviewDue: ProcedurePack.day(2027, 12, 31),
                                      maintainer: v1.maintainer, sources: v1.sources, rules: v1.rules, assignments: v1.assignments, deviations: v1.deviations)
        let lib = ProcedurePackLibrary(packs: [v1, v2])
        let june = ProcedurePack.day(2027, 6, 15)
        #expect(ProcedureLoader.pin(for: Self.india, at: june, library: lib)?.version == v2.version)
        var pinnedOld = Self.india; pinnedOld.packID = v1.packID; pinnedOld.packVersion = v1.version
        #expect(ProcedureLoader.resolve(pinnedOld, overlapDecision: nil, at: Self.today, library: lib).pack?.version == v1.version)
        let expiredLib = ProcedurePackLibrary(packs: [expiredV1])
        guard case .general(.outdated(_, _, .expired)) = ProcedureLoader.resolve(pinnedOld, overlapDecision: nil, at: june, library: expiredLib) else {
            Issue.record("an expired edition gives the general workflow"); return
        }
        var unknown = Self.india; unknown.packID = v1.packID; unknown.packVersion = "1999.01"
        #expect(ProcedureLoader.resolve(unknown, overlapDecision: nil, at: Self.today) == .general(.pinnedMissing(packID: v1.packID, version: "1999.01")))
        let notYet = ProcedureLoader.resolve(ProcedureLoader.pinned(Self.india, at: Self.today), overlapDecision: nil, at: ProcedurePack.day(2026, 1, 1))
        guard case .general(.outdated(_, _, .notYetEffective)) = notYet else { Issue.record("\(notYet)"); return }
    }

    @Test("Cross-border: an England case with obligations in India waits for a person's decision; following the primary pack lists the overlap as handled by hand; choosing general gives general")
    func crossBorderNeedsDecision() {
        let p = Self.ew("GB-ENG", secondary: [CaseJurisdictionRef(id: "iso3166-2:IN-MH", kind: "subdivision", secondary: true, label: "IN-MH")])
        let pinned = ProcedureLoader.pinned(p, at: Self.today)
        #expect(pinned.packID == ProcedurePacksBundled.englandWalesID, "the primary pack is pinned; its use waits for the decision")
        let r = ProcedureLoader.resolve(pinned, overlapDecision: nil, at: Self.today)
        #expect(r.isGeneral && r.undecidedOverlaps.map(\.country) == ["IN"])
        #expect(CaseProcedureStatement.englishLine(p, r).contains("Decide how to proceed"))
        let follow = ProcedureLoader.resolve(pinned, overlapDecision: .followPrimaryPack, at: Self.today)
        #expect(follow.pack?.packID == ProcedurePacksBundled.englandWalesID)
        #expect(CaseProcedureStatement.englishLine(p, follow).contains("Not covered, handled by hand: IN-MH"))
        #expect(ProcedureLoader.resolve(pinned, overlapDecision: .generalWorkflow, at: Self.today) == .general(.overlapDecidedGeneral(packID: ProcedurePacksBundled.englandWalesID)))
        // The India pack is never applied to the India obligation by itself.
        #expect(follow.pack?.packID != ProcedurePacksBundled.indiaCourtLinkedID)
    }

    @Test("The CNR is a format hint only: a well-formed one passes (spaces and dashes ignored), another shape is flagged, never refused")
    func cnrFormatHint() throws {
        let v = try #require(ProcedurePacksBundled.indiaCourtLinkedMatter.spec("lawyer.litigation")?.field("cnr")?.validation)
        #expect(v.formatHintOnly)
        #expect(v.check("DLHC010012342019") && v.check("dlhc-0100 1234-2019"))
        #expect(!v.check("12345") && !v.check("DLHC01001234201"))
    }

    @Test("One statement everywhere: the case line, the live gate, the SOP handbook, the case report and the certificate print the same words, pack or general")
    func statementConsistency() {
        let sutra = SutraCompiler.shared()
        let facts = ConformanceFacts(completedPhaseKinds: [.findings], standardOfProofDeclared: true, openItemsAcknowledged: true, humanDecisionsMade: [.findings])
        let assessment = SutraConformance.assess(facts: facts, against: sutra, at: Self.today)
        let handbook = SOPHandbook.markdown(now: Self.today)
        let fr = CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "FR")
        for p in [Self.india, Self.ew("GB-ENG"), fr] {
            let r = ProcedureLoader.resolve(ProcedureLoader.pinned(p, at: Self.today), overlapDecision: nil, at: Self.today)
            let line = JurisdictionNotice.caseProcedure(p, r)
            #expect(line == CaseProcedureStatement.englishLine(p, r))
            #expect(assessment.certificate(procedure: line).contains("**Procedure:** \(line)"))
            #expect(assessment.certificate(procedure: line).contains(assessment.certificate.components(separatedBy: "\n").first ?? "x"))
            if let pack = r.pack { #expect(handbook.contains(line), "the handbook carries the pack's statement: \(line)"); #expect(!line.contains("General workflow")); _ = pack }
            else { #expect(JurisdictionNotice.hardcopy(for: p, r).hasSuffix(JurisdictionNotice.hardcopy), "the general workflow keeps the general wording") }
        }
        #expect(handbook.contains("## Country procedures") && handbook.contains("Official requirement") && handbook.contains("Optional convenience"))
        // The studio wording stays for studios (not tied to a case).
        #expect(JurisdictionNotice.studio(instrument: "X").contains("adapt it to your jurisdiction"))
    }

    @Test("Choosing another interface language changes the words only: every one of the 11 languages resolves the same pack, edition, fields, rules and outputs; the CNR's official term stays literal")
    func resolutionIsLanguageIndependent() {
        let base = ProcedureLoader.resolve(ProcedureLoader.pinned(Self.india, at: Self.today), overlapDecision: nil, at: Self.today)
        let baseEW = ProcedureLoader.resolve(ProcedureLoader.pinned(Self.ew("GB-ENG"), at: Self.today), overlapDecision: nil, at: Self.today)
        var statements = Set<String>()
        for lang in AppLanguage.allCases {
            L10n.withLanguage(lang) {
                let pinned = ProcedureLoader.pinned(Self.india, at: Self.today)
                let r = ProcedureLoader.resolve(pinned, overlapDecision: nil, at: Self.today)
                #expect(r == base, "\(lang)")
                #expect(r.spec?.fields.map(\.id) == base.spec?.fields.map(\.id))
                #expect(r.spec?.field("cnr")?.officialTerm == "CNR")
                #expect(ProcedureLoader.resolve(ProcedureLoader.pinned(Self.ew("GB-ENG"), at: Self.today), overlapDecision: nil, at: Self.today) == baseEW)
                statements.insert(CaseProcedureStatement.line(pinned, r))
            }
        }
        #expect(statements.count >= 8, "the words follow the language (\(statements.count) different statements)")
    }

    @Test("New work: a France lawyer case pre-fills the general workflow; an India litigation case pins Pilot A's edition; a GB case without a subdivision pins nothing")
    func newWorkPins() {
        let d = UserDefaults(suiteName: "cs4.\(UUID().uuidString)") ?? .standard
        WorkingCountry.confirm("FR", d)
        #expect(CaseContextProposal.forNewWork(persona: .lawyer, d).packID == nil)
        WorkingCountry.confirm("IN", d)
        let inProposal = CaseContextProposal.forNewWork(persona: .lawyer, d)
        #expect(inProposal.packID == ProcedurePacksBundled.indiaCourtLinkedID && inProposal.packVersion == ProcedurePacksBundled.indiaCourtLinkedMatter.version)
        WorkingCountry.confirm("GB", d)
        #expect(CaseContextProposal.forNewWork(persona: .investigator, d).packID == nil)
    }

    static var repoRoot: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }

    @Test("The published coverage list (docs/localization/COUNTRY_WORKFLOW_COVERAGE.md) is generated from the packs and matches them")
    func coverageDocMatches() throws {
        let generated = ProcedureCoverage.markdown()
        let url = Self.repoRoot.appendingPathComponent("docs/localization/COUNTRY_WORKFLOW_COVERAGE.md")
        let onDisk = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        if onDisk != generated { print("===COVERAGE_BEGIN\n" + generated + "===COVERAGE_END") }
        #expect(onDisk == generated, "regenerate docs/localization/COUNTRY_WORKFLOW_COVERAGE.md from the console")
        let rows = ProcedureCoverage.rows()
        #expect(rows.contains { $0.country == "IN" && $0.assignmentID == "lawyer.litigation" && $0.status == "pilot" })
        #expect(rows.contains { $0.jurisdiction == "GB-ENG" && $0.status == "pilot" } && rows.contains { $0.jurisdiction == "GB-SCT" && $0.status == "general" })
        #expect(!rows.contains { $0.status == "validated" })
    }
}
