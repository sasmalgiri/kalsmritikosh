//
//  SpatialRecoveryModelTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §7 stage 7 — recovery and scale rules that need no GPU:
//    • a render failure always shows the host's fallback with Retry (never a blank); the List is the person's choice;
//    • access revoked mid-load: a scene laid out before a scope change is never published; on the phone, a map read
//      while the role is being revoked is either refused or followed by a read that is refused, and the earlier map's
//      scope differs from anything read after (the shell clears frame, labels, picks and trace);
//    • the feature switched off by the person: 2D only, whatever mode was remembered;
//    • the focused subset (SpatialMapBudget): explicit counts, deterministic, centred on the focus, links only between
//      kept records, nothing invented, Show more grows it, the whole snapshot when it fits.
//  Synthetic data only.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map recovery and scale rules (no GPU)")
struct SpatialRecoveryModelTests {

    static let scope = ScopeToken(caseID: "rec", revision: "r1", permissionEpoch: 1, filterGeneration: 1)

    static func id(_ i: Int) -> SpatialID { SpatialID(caseID: "rec", originType: "t", recordID: String(format: "n%04d", i)) }

    static func snapshot(_ n: Int, chain: Bool = true, selected: SpatialID? = nil) throws -> SpatialSnapshot {
        let nodes = (0..<n).map { i in
            SpatialNode(id: id(i), kind: .document, title: "N\(i)", subtitle: "", state: .established,
                        origins: [OriginKey(type: "t", recordID: "n\(i)")], placement: SpatialPlacement(u: Double(i), v: 0, depth: 0), radius: 30)
        }
        let links = chain ? (1..<max(n, 1)).map { i in
            SpatialLink(id: SpatialID(caseID: "rec", originType: "link", recordID: "l\(i)"), from: id(i - 1), to: id(i), relation: "Records",
                        directed: true, state: .established, basis: [])
        } : []
        return try SpatialSnapshot(scope: scope, nodes: nodes, links: links, selected: selected)
    }

    @Test("A render failure always shows the fallback with Retry; otherwise the stage or the List the person chose")
    func presentation() {
        for f in [SpatialRenderFailure.noDevice, .noLibrary, .noPipeline, .noQueue] {
            #expect(SpatialMapPresentation.of(failure: f, showList: false) == .fallbackWithRetry)
            #expect(SpatialMapPresentation.of(failure: f, showList: true) == .fallbackWithRetry)
        }
        #expect(SpatialMapPresentation.of(failure: nil, showList: false) == .stage)
        #expect(SpatialMapPresentation.of(failure: nil, showList: true) == .list)
    }

    @Test("A scene laid out before a scope change (another case, a lost permission) or a newer layout is never published")
    func latePublicationDropped() throws {
        let before = try Self.snapshot(3)
        let revoked = SpatialSnapshot.empty(ScopeToken(caseID: "rec", revision: "r1", permissionEpoch: 2, filterGeneration: 1))
        #expect(SpatialScenePublication.accepts(cancelled: false, built: 7, current: 7, requested: before, shown: before))
        #expect(!SpatialScenePublication.accepts(cancelled: false, built: 7, current: 8, requested: before, shown: before), "a scope change bumped the generation")
        #expect(!SpatialScenePublication.accepts(cancelled: false, built: 7, current: 7, requested: before, shown: revoked), "what is shown changed")
        #expect(!SpatialScenePublication.accepts(cancelled: false, built: 7, current: 7, requested: before, shown: nil), "access gone: nothing shown")
        #expect(!SpatialScenePublication.accepts(cancelled: true, built: 7, current: 7, requested: before, shown: before))
        #expect(SpatialScopeChange.of(before.scope, revoked.scope) == .clear, "another permission epoch clears frame, labels, picks and trace")
    }

    @Test("Access revoked while the phone map loads: the read is refused, or the next read is — never a later map with the old scope")
    func revokedMidLoad() async throws {
        let f = try await PilotFixture.make("map3d-revoke-midload"); defer { f.cleanUp() }
        let s = f.store
        let c = try await ViewerSpatialAdapterTests.hr(f)
        _ = try await f.source("Statement of A", ["A says the manager shouted at 9."], in: c.id)
        let cite = try await f.cite("shouted at 9", in: c.id)
        let finding = try #require(await s.draftFinding(question: "Shouted?", text: "A says so.", limits: "One account.", citing: [cite], in: c.id, as: f.worker).value)
        async let read = s.spatialMap(c.id, as: f.viewer, focus: finding)
        async let revoke = s.revokeRole(.viewer, from: f.viewer.name, in: c.id, as: f.owner)
        let (loaded, _) = await (read, revoke)
        let after = await s.spatialMap(c.id, as: f.viewer, focus: finding)
        #expect(after.unavailable?.reason == .notPermitted, "after the revoke nothing is drawn")
        if let m = loaded.value {
            // The read finished first: its map is of the earlier scope; the screen's next read is refused and clears it.
            #expect(SpatialScopeChange.of(m.snapshot.scope, nil) != .none && SpatialScopeChange.of(m.snapshot.scope, nil) != .rebuild)
        } else {
            #expect(loaded.unavailable?.reason == .notPermitted)
        }
    }

    @Test("Auto-orbit stops under Low Power Mode or serious / critical thermal pressure; nominal and fair allow it")
    func motionPolicy() {
        #expect(SpatialMotionPolicy.allowsAutoOrbit(lowPower: false, thermal: .nominal))
        #expect(SpatialMotionPolicy.allowsAutoOrbit(lowPower: false, thermal: .fair))
        #expect(!SpatialMotionPolicy.allowsAutoOrbit(lowPower: true, thermal: .nominal))
        #expect(!SpatialMotionPolicy.allowsAutoOrbit(lowPower: false, thermal: .serious))
        #expect(!SpatialMotionPolicy.allowsAutoOrbit(lowPower: false, thermal: .critical))
    }

    @Test("Turned off by the person: 2D only, whatever mode was remembered")
    func disabledByPerson() {
        let name = "spatial-off-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        d.set(SpatialMapFeature.Mode.orbit.rawValue, forKey: SpatialMapFeature.modeKey)
        #expect(SpatialMapFeature.mode(d) == .orbit)
        d.set(false, forKey: SpatialMapFeature.enabledKey)
        #expect(!SpatialMapFeature.isEnabled(d) && SpatialMapFeature.mode(d) == .flat)
    }

    @Test("Focused subset: whole when it fits; else the focus's neighbourhood with explicit counts, links only between kept records, deterministic; Show more grows it")
    func focusedSubset() throws {
        let small = try Self.snapshot(SpatialMapBudget.initialLimit)
        let whole = SpatialMapBudget.shown(small, focus: nil, limit: SpatialMapBudget.initialLimit)
        #expect(!whole.isPartial && whole.snapshot == small)

        let big = try Self.snapshot(1_000, selected: Self.id(500))
        let a = SpatialMapBudget.shown(big, focus: Self.id(500), limit: 10)
        #expect(a.isPartial && a.totalNodes == 1_000 && a.totalLinks == 999)
        #expect(a.snapshot.nodes.count == 10 && Set(a.snapshot.nodes.map(\.id)) == Set((495...504).map(Self.id)), "the focus and its nearest neighbours")
        #expect(a.snapshot.selected == Self.id(500))
        let kept = Set(a.snapshot.nodes.map(\.id))
        #expect(a.snapshot.links.allSatisfy { kept.contains($0.from) && kept.contains($0.to) } && a.snapshot.links.count == 9)
        #expect(Set(a.snapshot.links.map(\.id)).isSubset(of: Set(big.links.map(\.id))), "nothing invented")
        #expect(SpatialMapBudget.shown(big, focus: Self.id(500), limit: 10) == a, "deterministic")
        let more = SpatialMapBudget.shown(big, focus: Self.id(500), limit: 10 + SpatialMapBudget.step)
        #expect(more.snapshot.nodes.count == 10 + SpatialMapBudget.step && kept.isSubset(of: Set(more.snapshot.nodes.map(\.id))))

        // Disconnected records: further groups in ID order fill the rest; no focus starts at the first ID.
        let loose = try Self.snapshot(50, chain: false)
        let l = SpatialMapBudget.shown(loose, focus: nil, limit: 5)
        #expect(Set(l.snapshot.nodes.map(\.id)) == Set((0..<5).map(Self.id)) && l.snapshot.links.isEmpty)
    }
}
#endif
