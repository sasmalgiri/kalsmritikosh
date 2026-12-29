//
//  SpatialRecoveryTests.swift
//  KalsmritikoshTests
//
//  3D kit (owner instructions 2026-12-15) §7 stage 7 — recovery and isolation on this Mac (GPU):
//    • no graphics device, no shader library, a library whose pipelines cannot be built: the renderer reports the typed
//      failure, the surface hands it to the shell, the shell shows the host's 2D map or list with the reason and Retry,
//      and Retry with the device back draws again;
//    • the 3D path uses no network: a full fixture pass (snapshot → scene → frame → labels → pick) while every URL request
//      in the process is recorded records none; the shipped 3D code holds no network API and writes no log line, so no
//      case or fixture ID can reach a log.
//  Synthetic fixture only.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import Metal
import Testing
@testable import Kalsmritikosh

/// Records every URL request made through the URL loading system while registered.
final class SpatialNetworkRecorder: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var seen: [URL] = []
    static let lock = NSLock()
    override class func canInit(with request: URLRequest) -> Bool {
        lock.lock(); seen.append(request.url ?? URL(fileURLWithPath: "/")); lock.unlock()
        return false
    }
}

@MainActor
@Suite("3D map recovery: device, library and pipeline failures; no network; no logging", .serialized)
struct SpatialRecoveryTests {

    static let viewport = SpatialViewport(width: 1036, height: 615)

    /// A library with the renderer's function names whose fragment stages read an input the vertex stage never writes:
    /// every pipeline built from it is refused by Metal.
    static let mismatchedSource = """
    #include <metal_stdlib>
    using namespace metal;
    struct V { float4 p [[position]]; };
    struct F { float4 p [[position]]; float4 extra [[user(never_written)]]; };
    vertex V spatial_vertex(uint i [[vertex_id]]) { V v; v.p = float4(0); return v; }
    vertex V spatial_background_vertex(uint i [[vertex_id]]) { V v; v.p = float4(0); return v; }
    vertex V spatial_grid_vertex(uint i [[vertex_id]]) { V v; v.p = float4(0); return v; }
    fragment float4 spatial_fragment(F f [[stage_in]]) { return f.extra; }
    fragment uint spatial_pick_fragment(F f [[stage_in]]) { return uint(f.extra.x); }
    fragment float4 spatial_background_fragment(F f [[stage_in]]) { return f.extra; }
    fragment float4 spatial_grid_fragment(F f [[stage_in]]) { return f.extra; }
    """

    static func failure(_ env: SpatialRenderEnvironment) -> SpatialRenderFailure? {
        SpatialRenderEnvironment.$current.withValue(env) {
            if case .failure(let f) = SpatialRenderer.make() { return f }
            return nil
        }
    }

    @Test("No device, no library (absent or empty), a library whose pipelines cannot be built: each a typed failure; the system's own works")
    func typedFailures() throws {
        let system = SpatialRenderEnvironment.system
        #expect(Self.failure(SpatialRenderEnvironment(device: { nil }, library: system.library)) == .noDevice)
        #expect(Self.failure(SpatialRenderEnvironment(device: system.device, library: { _ in nil })) == .noLibrary)
        let device = try #require(MTLCreateSystemDefaultDevice())
        let empty = try device.makeLibrary(source: "#include <metal_stdlib>\n", options: nil)
        #expect(Self.failure(SpatialRenderEnvironment(device: system.device, library: { _ in empty })) == .noLibrary)
        let mismatched = try device.makeLibrary(source: Self.mismatchedSource, options: nil)
        let mismatch = Self.failure(SpatialRenderEnvironment(device: system.device, library: { _ in mismatched }))
        if device.name.localizedCaseInsensitiveContains("paravirtual") {
            // Hosted CI's paravirtual GPU links the unwritten stage input that a physical GPU rejects (run 49963395676):
            // there the mismatch may build; when it does not, it must still be the typed failure.
            #expect(mismatch == nil || mismatch == .noPipeline)
        } else {
            #expect(mismatch == .noPipeline)
        }
        #expect(Self.failure(system) == nil, "the app's own device and default library build every pipeline")
    }

    @Test("The surface reports the failure once; the shell shows the 2D map or list with Retry; Retry with the device back draws")
    func surfaceFallsBackAndRetries() async throws {
        var reported: [SpatialRenderFailure] = []
        let failing = OrbitSurfaceCoordinator(content: OrbitSurfaceContent(), onFailure: { reported.append($0) }, onEvent: { _ in })
        _ = SpatialRenderEnvironment.$current.withValue(SpatialRenderEnvironment(device: { nil }, library: { $0.makeDefaultLibrary() })) {
            failing.makeView()
        }
        #expect(failing.renderer == nil, "nothing half-made")
        for _ in 0..<50 where reported.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(reported == [.noDevice], "reported once, after the view was made")
        #expect(SpatialMapPresentation.of(failure: reported.first, showList: false) == .fallbackWithRetry)
        #expect(SpatialMapPresentation.of(failure: reported.first, showList: true) == .fallbackWithRetry, "never a blank or a broken list")
        // Retry clears the failure and makes a new surface (`.id(attempt)`): with the device back it draws.
        #expect(SpatialMapPresentation.of(failure: nil, showList: false) == .stage)
        let again = OrbitSurfaceCoordinator(content: OrbitSurfaceContent(), onFailure: { reported.append($0) }, onEvent: { _ in })
        _ = again.makeView()
        let r = try #require(again.renderer)
        let scene = SpatialScene.build(try SpatialFixture.snapshot(try SpatialFixture.load(), compact: false, state: .missing),
                                       compact: false, spread: 1, generation: 1)
        #expect(r.renderFrame(scene: scene, camera: .home, viewport: Self.viewport) != nil)
        try await Task.sleep(for: .milliseconds(50))
        #expect(reported == [.noDevice], "no further failure after Retry")
    }

    @Test("No network: a full 3D pass records no URL request; the shipped 3D code has no network API and no logging")
    func noNetworkNoLogging() throws {
        SpatialNetworkRecorder.lock.lock(); SpatialNetworkRecorder.seen = []; SpatialNetworkRecorder.lock.unlock()
        URLProtocol.registerClass(SpatialNetworkRecorder.self)
        defer { URLProtocol.unregisterClass(SpatialNetworkRecorder.self) }
        let r = try #require(try? SpatialRenderer.make().get())
        for state in [SpatialFixture.CaseState.missing, .received, .altered] {
            let snap = try SpatialFixture.snapshot(try SpatialFixture.load(), compact: false, state: state)
            let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
            #expect(r.image(scene: scene, camera: .home, viewport: Self.viewport) != nil)
            _ = SpatialLabelLayout.layout(scene: scene, camera: .home, viewport: Self.viewport, selected: snap.nodes.first?.id, showAll: true) { t, _ in Double(t.count) * 7 }
            _ = r.pickPatch(scene: scene, camera: .home, viewport: Self.viewport, at: CGPoint(x: 518, y: 300))
            _ = SpatialMapBudget.shown(snap, focus: nil, limit: 3)
        }
        SpatialNetworkRecorder.lock.lock(); let seen = SpatialNetworkRecorder.seen; SpatialNetworkRecorder.lock.unlock()
        #expect(seen.isEmpty, "the 3D map made \(seen.count) URL requests")

        let root = SpatialFixture.repoRoot
        var files = ["Kalsmritikosh/UI/MacSpatialAdapter.swift", "KalsmritikoshViewer/ViewerSpatialAdapter.swift", "SyncCore/SpatialMapUI/SpatialShaders.metal"]
        for dir in ["SyncCore/SpatialMapUI", "SyncCore/CaseDomain/SpatialMap"] {
            let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(dir).path)
            files += names.filter { $0.hasSuffix(".swift") }.map { dir + "/" + $0 }
        }
        #expect(files.count >= 18)
        let network = ["URLSession", "URLRequest", "NWConnection", "NWPathMonitor", "import Network", "CFStream", "CFSocket", "http://", "https://"]
        let logging = ["print(", "debugPrint(", "NSLog(", "os_log(", "Logger(", "AtlasLog", "dump("]
        for f in files {
            let code = try String(contentsOf: root.appendingPathComponent(f), encoding: .utf8)
                .components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for banned in network + logging { #expect(!code.contains(banned), "\(f) contains \(banned)") }
        }
    }
}

#endif