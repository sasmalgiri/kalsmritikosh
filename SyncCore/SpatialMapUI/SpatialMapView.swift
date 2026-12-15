//
//  SpatialMapView.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §3/§4.1 — the SwiftUI shell around the 3D surface. The host supplies its words
//  (each app localises them through its own catalogue) and its existing map or list as the fallback: if the device, shader
//  library or pipeline cannot be made, the fallback is shown with a brief explanation and a Retry action, never a blank.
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
    let content: OrbitSurfaceContent
    let fallback: Fallback
    @State private var failure: SpatialRenderFailure?
    @State private var attempt = 0

    public init(strings: SpatialMapStrings, content: OrbitSurfaceContent = OrbitSurfaceContent(), @ViewBuilder fallback: () -> Fallback) {
        self.strings = strings; self.content = content; self.fallback = fallback()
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
            OrbitSurface(content: content) { f in failure = f }
                .id(attempt)
                .accessibilityLabel(strings.surfaceLabel)
        }
    }
}
