//
//  OrbitSurface.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.1 — one MTKView in an NSViewRepresentable (Mac) or UIViewRepresentable
//  (iPhone/iPad), with a strong coordinator per window implementing MTKViewDelegate. The device, queue and pipelines are
//  made once (SpatialRenderer); drawable-size changes are handled explicitly; drawing is on demand (no free-running loop);
//  when the view is dismissed the coordinator stops drawing and late callbacks are ignored. A missing device, library or
//  pipeline is reported once through `onFailure` so the host shows its existing map or list with a retry.
//

import Foundation
import MetalKit
import SwiftUI

/// Why the 3D surface could not be made.
public nonisolated enum SpatialRenderFailure: String, Error, Sendable, Equatable {
    case noDevice, noLibrary, noPipeline, noQueue
}

/// What the surface draws: the scene (rebuilt only when its generation changes) and the camera (uniforms only).
/// Without a scene the surface shows the empty midnight-navy stage with its floor grid.
public struct OrbitSurfaceContent: Equatable {
    public var scene: SpatialScene?
    public var camera: OrbitCamera
    public init(scene: SpatialScene? = nil, camera: OrbitCamera = .home) { self.scene = scene; self.camera = camera }
    public static func == (a: OrbitSurfaceContent, b: OrbitSurfaceContent) -> Bool {
        a.scene?.generation == b.scene?.generation && a.camera == b.camera
    }
}

@MainActor
public final class OrbitSurfaceCoordinator: NSObject, MTKViewDelegate {
    var renderer: SpatialRenderer?
    var content: OrbitSurfaceContent
    var onFailure: (SpatialRenderFailure) -> Void
    private(set) var active = true

    init(content: OrbitSurfaceContent, onFailure: @escaping (SpatialRenderFailure) -> Void) {
        self.content = content
        self.onFailure = onFailure
    }

    func makeView() -> MTKView {
        let view = MTKView(frame: .zero)
        switch SpatialRenderer.make(for: view) {
        case .success(let r): renderer = r
        case .failure(let f): reportLater(f)
        }
        view.delegate = self
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        return view
    }

    private func reportLater(_ f: SpatialRenderFailure) {
        // Reported after the current SwiftUI update (never mutate state while a view is being made).
        Task { @MainActor [weak self] in self?.onFailure(f) }
    }

    func update(_ view: MTKView, content new: OrbitSurfaceContent) {
        guard active else { return }
        let changed = new != content
        content = new
        if changed { redraw(view) }
    }

    func redraw(_ view: MTKView) {
        #if os(macOS)
        view.needsDisplay = true
        #else
        view.setNeedsDisplay()
        #endif
    }

    func stop(_ view: MTKView) {
        active = false
        view.isPaused = true
        view.delegate = nil
        renderer = nil
    }

    public nonisolated func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        MainActor.assumeIsolated { if active { redraw(view) } }
    }

    public nonisolated func draw(in view: MTKView) {
        MainActor.assumeIsolated {
            guard active, let renderer else { return }
            renderer.draw(in: view, scene: content.scene, camera: content.camera)
        }
    }
}

#if os(macOS)
public struct OrbitSurface: NSViewRepresentable {
    let content: OrbitSurfaceContent
    let onFailure: (SpatialRenderFailure) -> Void

    public init(content: OrbitSurfaceContent, onFailure: @escaping (SpatialRenderFailure) -> Void) {
        self.content = content; self.onFailure = onFailure
    }
    public func makeCoordinator() -> OrbitSurfaceCoordinator { OrbitSurfaceCoordinator(content: content, onFailure: onFailure) }
    public func makeNSView(context: Context) -> MTKView { context.coordinator.makeView() }
    public func updateNSView(_ view: MTKView, context: Context) {
        context.coordinator.onFailure = onFailure
        context.coordinator.update(view, content: content)
    }
    public static func dismantleNSView(_ view: MTKView, coordinator: OrbitSurfaceCoordinator) { coordinator.stop(view) }
}
#else
public struct OrbitSurface: UIViewRepresentable {
    let content: OrbitSurfaceContent
    let onFailure: (SpatialRenderFailure) -> Void

    public init(content: OrbitSurfaceContent, onFailure: @escaping (SpatialRenderFailure) -> Void) {
        self.content = content; self.onFailure = onFailure
    }
    public func makeCoordinator() -> OrbitSurfaceCoordinator { OrbitSurfaceCoordinator(content: content, onFailure: onFailure) }
    public func makeUIView(context: Context) -> MTKView { context.coordinator.makeView() }
    public func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.onFailure = onFailure
        context.coordinator.update(view, content: content)
    }
    public static func dismantleUIView(_ view: MTKView, coordinator: OrbitSurfaceCoordinator) { coordinator.stop(view) }
}
#endif
