//
//  SpatialMapView.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §3/§4.1 — the SwiftUI shell around the 3D surface. The host supplies its words
//  (each app localises them through its own catalogue), an authorised snapshot (nil until its live adapter is connected:
//  stage 4 Mac, stage 5 mobile) and its existing map or list as the fallback: if the device, shader library or pipeline
//  cannot be made, the fallback is shown with a brief explanation and a Retry action, never a blank. The overlay labels
//  use the same camera and viewport as the meshes. Camera state is view state only (memory, per window).
//  Stage 2: drag orbits (§5 rates); picking, inspection, the gesture state machine, Fit, trace and keyboard come in
//  stage 3 (docs/3d/STATUS.md).
//

import SwiftUI

/// The host's words for the shell (localised by the host).
public struct SpatialMapStrings {
    public let surfaceLabel: String
    public let unavailable: String
    public let retry: String
    public init(surfaceLabel: String, unavailable: String, retry: String) {
        self.surfaceLabel = surfaceLabel; self.unavailable = unavailable; self.retry = retry
    }
}

public struct SpatialMapView<Fallback: View>: View {
    let strings: SpatialMapStrings
    let snapshot: SpatialSnapshot?
    let fallback: Fallback
    @State private var failure: SpatialRenderFailure?
    @State private var attempt = 0
    @State private var camera = OrbitCamera.home
    @State private var dragOrigin: OrbitCamera?
    @State private var scene: SpatialScene?
    @State private var generation = 0
    @State private var showLabels = true

    public init(strings: SpatialMapStrings, snapshot: SpatialSnapshot? = nil, @ViewBuilder fallback: () -> Fallback) {
        self.strings = strings; self.snapshot = snapshot; self.fallback = fallback()
    }

    public var body: some View {
        if failure != nil {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(strings.unavailable).font(.callout).foregroundStyle(.secondary)
                    Button(strings.retry) { failure = nil; attempt += 1 }
                }
                .padding(.horizontal, 10).padding(.top, 6)
                fallback
            }
        } else {
            GeometryReader { geo in
                let compact = geo.size.width < 620
                ZStack {
                    OrbitSurface(content: OrbitSurfaceContent(scene: scene, camera: camera)) { f in failure = f }
                        .id(attempt)
                    SpatialOverlay(scene: scene, camera: camera, selected: snapshot?.selected, showLabels: showLabels)
                }
                .contentShape(Rectangle())
                .gesture(orbitDrag)
                .onAppear { rebuild(compact: compact) }
                .onChange(of: compact) { _, c in rebuild(compact: c) }
                .onChange(of: snapshot) { _, _ in rebuild(compact: compact) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(strings.surfaceLabel)
        }
    }

    private var orbitDrag: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { v in
                let start = dragOrigin ?? camera
                if dragOrigin == nil { dragOrigin = camera }
                var c = start
                c.orbit(dx: Double(v.translation.width), dy: Double(v.translation.height))
                camera = c
            }
            .onEnded { _ in dragOrigin = nil }
    }

    /// The scene is rebuilt only when the snapshot, the width class or the spread changes; never on camera motion.
    private func rebuild(compact: Bool) {
        guard let snapshot else { scene = nil; return }
        generation += 1
        scene = SpatialScene.build(snapshot, compact: compact, spread: camera.spread, generation: generation)
    }
}
