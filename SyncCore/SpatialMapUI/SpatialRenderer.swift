//
//  SpatialRenderer.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.1 — made once per surface: the device and command queue. Stage 1 clears the
//  viewport to midnight navy (#080F1E) in an sRGB colour attachment with a depth32Float attachment (clear depth 1).
//

import Foundation
import MetalKit

@MainActor
final class SpatialRenderer {
    let device: MTLDevice
    let queue: MTLCommandQueue

    /// Midnight navy #080F1E (sRGB), as a linear clear colour for the sRGB attachment.
    static let clear: MTLClearColor = {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return MTLClearColor(red: linear(8 / 255), green: linear(15 / 255), blue: linear(30 / 255), alpha: 1)
    }()

    private init(device: MTLDevice, queue: MTLCommandQueue) {
        self.device = device; self.queue = queue
    }

    static func make(for view: MTKView) -> Result<SpatialRenderer, SpatialRenderFailure> {
        guard let device = MTLCreateSystemDefaultDevice() else { return .failure(.noDevice) }
        guard let queue = device.makeCommandQueue() else { return .failure(.noQueue) }
        view.device = device
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = .depth32Float
        view.clearDepth = 1
        view.clearColor = clear
        return .success(SpatialRenderer(device: device, queue: queue))
    }

    func draw(in view: MTKView, content: OrbitSurfaceContent) {
        guard view.drawableSize.width >= 1, view.drawableSize.height >= 1,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}
