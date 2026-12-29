//
//  SpatialEvidenceJourneyTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §6.1–§6.3 and §7 stage 6 gate, at the SHARED level — the INV-2041 journey with
//  every state derived by the production rules (no hard-coded verbs or states): the three source lines are checked
//  against their expected SHA-256 digests (the file check), read as ledger observations, resolved by the shared
//  settlement rule (CaseSettlementRule), and drawn through SpatialEvidenceRules:
//    • missing page 3 — e8/e9/e10 unresolved (dashed, no arrowheads), gross ₹20,000, no net, no credit invented;
//    • received — Contains / Records / Reverses established, R-19 → P-42 supported by the line that names it, net ₹10,000
//      over the three lines;
//    • altered copy ("Reverses P-41", digest unchanged) — page 3 on hold, reliance withdrawn, net invalidated, nothing
//      reassigned to P-41, the earlier assessment and line kept;
//    • the six-item trace acct, b, inv, r, s3, s2 with only its in-trace edges;
//    • integrity, relationship basis and human review kept apart; ALCOA++ rows testable here; a scope change clears or
//      rebuilds as it must; no live simulation control or fixture in the shipped map code; no export from the 3D map.
//  The fixture JSON is a TEST resource (read from the repository; in neither app bundle).
//

import CryptoKit
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

/// The INV-2041 journey through the production rules.
nonisolated enum INV2041Journey {

    struct Outcome {
        let snapshot: SpatialSnapshot
        let result: CaseSettlementResult
        let pageCheck: CaseSourceCheck
        let observations: [CaseLedgerObservation]
    }

    static func sha(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }

    /// A statement line as held now, read as a ledger observation; the check compares the held bytes with the expected digest.
    static func observation(_ l: SpatialFixture.SourceLine, held: String) -> CaseLedgerObservation {
        let f = held.components(separatedBy: " | ")
        let check: CaseSourceCheck = sha(held) == l.sha256 ? .current : .failed
        let credit = f[2].hasPrefix("Credit")
        let parts = f[2].split(separator: " ")
        let amount = Decimal(string: String(parts.last ?? ""), locale: Locale(identifier: "en_US_POSIX"))
        let account = String(f[1].split(separator: " ").last ?? "")
        var original: CaseOriginalClaim?
        if credit, let named = f.first(where: { $0.hasPrefix("Reverses ") }) {
            original = CaseOriginalClaim(transactionID: String(named.dropFirst("Reverses ".count)), citationID: "B-01 p\(l.page) v1",
                                         evidenceVersion: 1, authorised: true, check: check, quote: held)
        }
        return CaseLedgerObservation(id: f[3], lineage: "B-01|page \(l.page)|line 1", account: account, statement: "B-01",
                                     transactionID: f[3], day: f[0], kind: credit ? .reversal : .payment, amount: amount,
                                     currency: String(parts[1]), reference: "INV-2041", check: check, original: original)
    }

    static let altered = "Reverses P-41"

    /// The journey's state from the rules: what page 3 holds, its check, the settlement result, and the map drawn from them.
    static func outcome(_ file: SpatialFixture.File, _ state: SpatialFixture.CaseState, compact: Bool = false) throws -> Outcome {
        let lines = file.sourceLines.sorted { $0.page < $1.page }
        var held = lines.prefix(2).map { ($0, $0.line) }
        switch state {
        case .missing: break
        case .received: held.append((lines[2], lines[2].line))
        case .altered: held.append((lines[2], lines[2].line.replacingOccurrences(of: "Reverses P-42", with: altered)))
        }
        let obs = held.map { observation($0.0, held: $0.1) }
        let page3: CaseSourceCheck = state == .missing ? .missing : (obs.last?.check ?? .missing)
        let gaps: [CaseMoneyBlocker] = state == .missing ? [.missingPart("B-01 page 3")] : []
        let result = CaseSettlementRule.resolve(obs, statementComplete: state != .missing, gaps: gaps)
        return Outcome(snapshot: try draw(file, page3: page3, result: result, compact: compact), result: result, pageCheck: page3, observations: obs)
    }

    /// The fixture's geometry with every state and verb decided by SpatialEvidenceRules.
    static func draw(_ file: SpatialFixture.File, page3: CaseSourceCheck, result: CaseSettlementResult, compact: Bool) throws -> SpatialSnapshot {
        let base = try SpatialFixture.snapshot(file, compact: compact, state: .received, selected: nil)
        let credit = result.credit("R-19")
        let link = credit.flatMap(SpatialEvidenceRules.creditLink)
        let pageState = SpatialEvidenceRules.nodeState(page3)
        let nodes = base.nodes.map { n -> SpatialNode in
            let fid = n.id.rawValue.components(separatedBy: "/").last ?? ""
            var st = n.state
            if fid == "s3" { st = pageState }
            if fid == "r" { st = page3 == .missing ? .open : (link == nil ? .held : .established) }
            return SpatialNode(id: n.id, kind: n.kind, title: n.title, subtitle: n.subtitle, state: st, origins: n.origins,
                               placement: n.placement, radius: n.radius, sourceGroup: n.sourceGroup, parent: n.parent,
                               currency: n.currency, reason: n.reason)
        }
        let links = base.links.map { l -> SpatialLink in
            let fid = l.id.rawValue.components(separatedBy: "/").last ?? ""
            var state = l.state, relation = l.relation, basis = l.basis
            switch fid {
            case "e8", "e9":
                state = SpatialEvidenceRules.linkState([page3])
            case "e10":
                // Only the rule's own link to P-42's observation, and only while the line's check is current.
                let toB = link?.original == "P-42" && link?.verb == .reverses
                state = toB ? SpatialEvidenceRules.linkState([page3]) : .unresolved
                if toB { basis += (credit?.basisIDs ?? []).map { OriginKey(type: "settlementRule", recordID: $0, version: "rule v\(CaseSettlementRule.version)") } }
            default: break
            }
            if state != .established { relation = "Unresolved" }
            return SpatialLink(id: l.id, from: l.from, to: l.to, relation: relation, directed: l.directed, state: state, basis: basis,
                               reason: l.reason, featured: l.featured, bend: l.bend, basisText: l.basisText)
        }
        return try SpatialSnapshot(scope: base.scope, nodes: nodes, links: links, selected: nil)
    }

    /// The reference's expected per-state table (unresolved edges, net debit, absent pages).
    static func expected(_ state: String) throws -> [String: Any] {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: SpatialFixture.jsonURL)) as? [String: Any]
        return ((json?["states"] as? [String: Any])?[state] as? [String: Any]) ?? [:]
    }

    static func fid(_ id: SpatialID) -> String { id.rawValue.components(separatedBy: "/").last ?? "" }
}

@Suite("3D map evidence rules — the INV-2041 journey at shared level (fixture only)")
struct SpatialEvidenceJourneyTests {

    func unresolved(_ s: SpatialSnapshot) -> Set<String> { Set(s.links.filter { $0.state != .established }.map { INV2041Journey.fid($0.id) }) }

    /// Pick numbers of the scene's arrowheads (cones drawn for links).
    func arrowPicks(_ scene: SpatialScene) -> Set<UInt32> {
        var out = Set<UInt32>()
        for b in scene.batches where b.mesh == .cone(segments: 10) { for i in b.range { out.insert(scene.instances[i].pick) } }
        return out
    }

    @Test("Missing page 3: e8, e9, e10 unresolved — dashed, no arrowheads; gross ₹20,000; no net; no credit or reversal invented")
    func missing() throws {
        let file = try SpatialFixture.load()
        let o = try INV2041Journey.outcome(file, .missing)
        let exp = try INV2041Journey.expected("missing")
        #expect(unresolved(o.snapshot) == Set(exp["unresolvedEdges"] as? [String] ?? []))
        #expect(exp["netDebitINR"] is NSNull && o.result.movement(account: "7718", currency: "INR")?.netDebit == nil)
        #expect((exp["absentPages"] as? [Int]) == [3] && o.pageCheck == .missing)
        let m = try #require(o.result.movement(account: "7718", currency: "INR"))
        #expect(m.grossDebit == 20_000 && m.blockers.contains(.missingPart("B-01 page 3")))
        #expect(o.result.credits.isEmpty, "no credit is invented to complete the picture")
        let scene = SpatialScene.build(o.snapshot, compact: false, spread: 1, generation: 1)
        let picks = Set(["e8", "e9", "e10"].compactMap { scene.pick(for: SpatialFixture.id($0)) })
        #expect(picks.count == 3 && arrowPicks(scene).isDisjoint(with: picks), "unresolved links have no definitive arrowhead")
        #expect(o.snapshot.node(SpatialFixture.id("s3"))?.state == .missing && o.snapshot.node(SpatialFixture.id("r"))?.state == .open)
    }

    @Test("Received: Contains / Records / Reverses established; R-19 → P-42 supported by the line naming it; net ₹10,000 over the three lines")
    func received() throws {
        let file = try SpatialFixture.load()
        let o = try INV2041Journey.outcome(file, .received)
        let exp = try INV2041Journey.expected("received")
        #expect(unresolved(o.snapshot).isEmpty && (exp["unresolvedEdges"] as? [String]) == [])
        #expect(o.snapshot.link(SpatialFixture.id("e8"))?.relation == "Contains" && o.snapshot.link(SpatialFixture.id("e9"))?.relation == "Records")
        let e10 = try #require(o.snapshot.link(SpatialFixture.id("e10")))
        #expect(e10.relation == "Reverses" && e10.from == SpatialFixture.id("r") && e10.to == SpatialFixture.id("b") && e10.directed)
        #expect(e10.basis.contains { $0.recordID == "B-01 p3 v1" }, "the supporting line is the basis")
        let c = try #require(o.result.credit("R-19"))
        #expect(c.state == .fullReversal && c.originalTransactionID == "P-42")
        let line = try #require(o.observations.last?.original?.quote)
        #expect(CaseSettlementRule.names(line, "P-42") && !CaseSettlementRule.names(line, "P-41"))
        let m = try #require(o.result.movement(account: "7718", currency: "INR"))
        #expect(m.netDebit == 10_000 && "\(m.netDebit ?? 0)" == (exp["netDebitINR"] as? String))
        #expect(m.population.sorted() == ["P-41", "P-42", "R-19"])
        let scene = SpatialScene.build(o.snapshot, compact: false, spread: 1, generation: 2)
        let e10pick = try #require(scene.pick(for: e10.id))
        #expect(arrowPicks(scene).contains(e10pick), "an established directed link has its arrowhead")
    }

    @Test("Altered copy: 'Reverses P-41' under the unchanged digest — page 3 on hold, reliance withdrawn, net invalidated, no reassignment to P-41, the earlier assessment kept")
    func altered() throws {
        let file = try SpatialFixture.load()
        let before = try INV2041Journey.outcome(file, .received)
        let o = try INV2041Journey.outcome(file, .altered)
        #expect(o.pageCheck == .failed, "the expected digest is unchanged; the held bytes fail it")
        let exp = try INV2041Journey.expected("altered")
        #expect(unresolved(o.snapshot) == Set(exp["unresolvedEdges"] as? [String] ?? []))
        #expect(o.snapshot.node(SpatialFixture.id("s3"))?.state == .held && o.snapshot.node(SpatialFixture.id("r"))?.state == .held)
        let c = try #require(o.result.credit("R-19"))
        #expect(c.state == .unresolved && c.reason == .sourceNotCurrent && c.originalObservationID == nil, "never reassigned to P-41")
        #expect(!o.snapshot.links.contains { $0.from == SpatialFixture.id("r") && $0.to == SpatialFixture.id("a") })
        let m = try #require(o.result.movement(account: "7718", currency: "INR"))
        #expect(m.netDebit == nil && m.linkedCredits == 0 && m.blockers.contains(.sourceNotCurrent("R-19")), "calculations invalidated")
        // The earlier assessment and the expected line stay as they were (nothing overwritten by the recheck).
        #expect(before.result.credit("R-19")?.originalTransactionID == "P-42" && before.snapshot.link(SpatialFixture.id("e10"))?.state == .established)
        #expect(INV2041Journey.sha(file.sourceLines[2].line) == file.sourceLines[2].sha256, "the expected digest is never replaced by the altered copy's")
        // Reliance is withdrawn on the map AND in its dependency digest (a host's scope token changes).
        #expect(SpatialEvidenceRules.dependencyDigest(nodes: o.snapshot.nodes, links: o.snapshot.links)
                != SpatialEvidenceRules.dependencyDigest(nodes: before.snapshot.nodes, links: before.snapshot.links))
    }

    @Test("The six-item trace acct, b, inv, r, s3, s2 keeps only the edges whose two ends are in it, in every state")
    func trace() throws {
        let file = try SpatialFixture.load()
        #expect(file.traceIDs == ["acct", "b", "inv", "r", "s3", "s2"])
        let inTrace = Set(file.traceIDs)
        let expected = Set(file.links.filter { inTrace.contains($0.from) && inTrace.contains($0.to) }.map(\.id))
        #expect(expected == ["e1", "e3", "e5", "e9", "e10"])
        for state in [SpatialFixture.CaseState.missing, .received, .altered] {
            let o = try INV2041Journey.outcome(file, state)
            let t = o.snapshot.restricted(to: Set(file.traceIDs.map(SpatialFixture.id)))
            #expect(Set(t.nodes.map { INV2041Journey.fid($0.id) }) == inTrace)
            #expect(Set(t.links.map { INV2041Journey.fid($0.id) }) == expected)
        }
    }

    @Test("Integrity, relationship basis and human review stay separate; a matching digest alone relies on nothing")
    func integritySeparate() {
        typealias I = SpatialEvidenceRules.Integrity
        #expect(!I(file: .current, relationshipBasis: false, humanReview: true).reliable, "a digest and a review are not a basis")
        #expect(!I(file: .failed, relationshipBasis: true, humanReview: true).reliable, "a failed file check withdraws reliance")
        #expect(I(file: .current, relationshipBasis: true, humanReview: false).reliable, "review is reported, never implied")
        #expect(SpatialEvidenceRules.nodeState(.pending) == .held && SpatialEvidenceRules.nodeState(.stale) == .held)
        #expect(SpatialEvidenceRules.linkState([.current, .stale]) == .unresolved && SpatialEvidenceRules.linkState([]) == .established)
    }

    @Test("ALCOA++ rows testable here: Accurate, Complete, Consistent, Original, Traceable, Verifiable, Reliable")
    func alcoa() throws {
        let file = try SpatialFixture.load()
        let r = try INV2041Journey.outcome(file, .received)
        // Accurate: typed amounts at the currency's minor units; currency kept, never converted.
        #expect(r.observations.allSatisfy { $0.currency == "INR" && $0.amount == 10_000 })
        // Complete: the missing page is shown with its basis and nothing is invented for it.
        let m = try INV2041Journey.outcome(file, .missing)
        #expect(m.snapshot.node(SpatialFixture.id("s3"))?.state == .missing && m.result.credits.isEmpty)
        // Consistent: the same lines in any order give the same resolution (map, board and outputs share it).
        let shuffled = CaseSettlementRule.resolve(r.observations.reversed(), statementComplete: true)
        #expect(shuffled == r.result)
        // Original and Traceable: the edge rests on the exact versioned citation that names the original.
        let basis = try #require(r.snapshot.link(SpatialFixture.id("e10"))?.basis)
        #expect(basis.contains { $0.recordID == "B-01 p3 v1" } && basis.contains { $0.version == "rule v\(CaseSettlementRule.version)" })
        // Verifiable: expected and observed digests compared by one method (SHA-256 of the exact UTF-8 line).
        for l in file.sourceLines { #expect(INV2041Journey.sha(l.line) == l.sha256) }
        // Reliable: repeatable — the same inputs give the same snapshot.
        #expect(try INV2041Journey.outcome(file, .received).snapshot == r.snapshot)
    }

    @Test("Scope change: another case resets, another permission epoch or no snapshot clears, a changed basis rebuilds")
    func scopeChanges() {
        let a = ScopeToken(caseID: "A", revision: "r1", permissionEpoch: 1, filterGeneration: 1)
        #expect(SpatialScopeChange.of(a, a) == SpatialScopeChange.none)
        #expect(SpatialScopeChange.of(a, ScopeToken(caseID: "B", revision: "r1", permissionEpoch: 1, filterGeneration: 1)) == .reset)
        #expect(SpatialScopeChange.of(a, ScopeToken(caseID: "A", revision: "r1", permissionEpoch: 2, filterGeneration: 1)) == .clear)
        #expect(SpatialScopeChange.of(a, nil) == .clear)
        #expect(SpatialScopeChange.of(nil, a) == .reset)
        #expect(SpatialScopeChange.of(a, ScopeToken(caseID: "A", revision: "r2", permissionEpoch: 1, filterGeneration: 1)) == .rebuild)
        #expect(SpatialScopeChange.of(a, ScopeToken(caseID: "A", revision: "r1", permissionEpoch: 1, filterGeneration: 9)) == .rebuild)
    }

    /// Every intent the 3D map can raise; a new case (an export, a simulation) would fail to compile here.
    static func describe(_ i: SpatialIntent) -> String {
        switch i {
        case .select: return "select"
        case .trace: return "trace"
        case .inspectSource: return "inspectSource"
        case .clearSelection: return "clear"
        case .restorePreviousView: return "restore"
        // Owner 2026-12-17 (3D editing): the host's menu entry, a carried record's move, a record dropped on another — each
        // decided and written by the host through its audited paths; still no export and no simulation.
        case .menu: return "menu"
        case .move: return "move"
        case .link: return "link"
        }
    }

    static func describe(_ c: SpatialMapCommand) -> String {
        switch c {
        case .focus: return "focus"
        case .trace: return "trace"
        case .restore: return "restore"
        case .fit: return "fit"
        case .back: return "back"
        }
    }

    @Test("No live simulation control, fixture or export in the shipped 3D map code; the export stays the existing frozen map + evidence table")
    func shippedCodeHasNoHarness() throws {
        let root = SpatialFixture.repoRoot
        var files = ["Kalsmritikosh/UI/MacSpatialAdapter.swift", "KalsmritikoshViewer/ViewerSpatialAdapter.swift"]
        for dir in ["SyncCore/SpatialMapUI", "SyncCore/CaseDomain/SpatialMap"] {
            let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(dir).path)
            files += names.filter { $0.hasSuffix(".swift") }.map { dir + "/" + $0 }
        }
        #expect(files.count >= 15)
        for f in files {
            let code = try String(contentsOf: root.appendingPathComponent(f), encoding: .utf8)
                .components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for banned in ["INV-2041", "SpatialFixture", "reference.json", "simulat", "harness", "receivePage", "alterPage", "export", "Export"] {
                #expect(!code.contains(banned), "\(f) contains \(banned)")
            }
        }
        #expect(Self.describe(.select(SpatialID("x"))) == "select" && Self.describe(.fit) == "fit")
    }
}
