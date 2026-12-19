//
//  SpatialRenderer.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.1 — made ONCE per surface: the device, queue, pipelines (colour, pick,
//  background, grid), depth states, the canonical mesh cache and reusable buffers. Draw order: background glow, opaque
//  meshes and tubes with depth (depth32Float, clear 1, less-than, writes on), then the floor grid depth-tested without
//  writing, so a decorative line never covers nearer evidence. sRGB colour attachment, 4× MSAA everywhere it draws.
//  Picking renders the same instances with the same transforms into an r32Uint attachment (cleared to 0) with its own
//  depth, on demand, and returns only the frame-local pick number; the caller resolves it in the matching scene.
//  Viewport math is in POINTS (OrbitCamera); the pixel scale is applied once here for attachments and pick coordinates.
//  Any device, library or pipeline failure is reported, and the host shows its existing map or list with Retry.
//

import CoreGraphics
import Foundation
import MetalKit
import simd

/// Must match `SpatialUniforms` in SpatialShaders.metal.
nonisolated struct SpatialUniforms {
    var viewProjection: simd_float4x4
    var eye: SIMD4<Float>
    var lightDirection0: SIMD4<Float>
    var lightDirection1: SIMD4<Float>
    var lightDirection2: SIMD4<Float>
    var lightColor0: SIMD4<Float>
    var lightColor1: SIMD4<Float>
    var lightColor2: SIMD4<Float>
    var sky: SIMD4<Float>
    var ground: SIMD4<Float>
    var specular: SIMD4<Float>
    var viewport: SIMD4<Float>
    var glow: SIMD4<Float>
    var stageBase: SIMD4<Float>
    var stageGlow: SIMD4<Float>
    var gridColor: SIMD4<Float>
}

/// Must match `SpatialGridVertex` in SpatialShaders.metal (16 bytes).
nonisolated struct SpatialGridVertex {
    var x, y, z, alpha: Float
}

/// Where the renderer gets its graphics device and shader library: the system default device and the app's default
/// Metal library. A recovery check replaces them for the duration of a task (no device, no library, a library whose
/// pipelines cannot be built) to prove the map falls back to its 2D map or list with Retry.
nonisolated struct SpatialRenderEnvironment: Sendable {
    var device: @Sendable () -> MTLDevice?
    var library: @Sendable (MTLDevice) -> MTLLibrary?
    static let system = SpatialRenderEnvironment(device: { MTLCreateSystemDefaultDevice() }, library: { $0.makeDefaultLibrary() })
    @TaskLocal static var current = SpatialRenderEnvironment.system
}

@MainActor
final class SpatialRenderer {
    static let sampleCount = 4
    static let colorFormat = MTLPixelFormat.bgra8Unorm_srgb
    static let depthFormat = MTLPixelFormat.depth32Float

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let colorPipeline: MTLRenderPipelineState
    private let pickPipeline: MTLRenderPipelineState
    private let backgroundPipeline: MTLRenderPipelineState
    private let gridPipeline: MTLRenderPipelineState
    private let depthWrite: MTLDepthStencilState
    private let depthTestOnly: MTLDepthStencilState
    private let depthOff: MTLDepthStencilState
    private let grid: MTLBuffer
    private let gridCount: Int

    private struct GPUMesh { let vertices: MTLBuffer; let indices: MTLBuffer; let count: Int }
    private var meshes: [SpatialMeshKey: GPUMesh] = [:]
    private var instanceBuffer: MTLBuffer?
    private var tubeMesh: GPUMesh?
    /// The identity of the scene whose buffers are uploaded (identity, not generation: a reused generation re-uploads).
    private(set) var preparedIdentity: UInt64?

    // MARK: The high-detail path (owner 2026-12-17; unused with the switch off — the scene then has no studio items)

    private struct StudioKey: Hashable { let asset: SpatialStudioAsset; let lod: Int }
    /// One GPU mesh per studio model and level, uploaded once and reused across scenes and cases.
    private var studioMeshes: [StudioKey: GPUMesh] = [:]
    /// The draw list of the levels last chosen, for the scene it was chosen for. A new list gets a new buffer (the
    /// previous one stays alive while a command buffer still uses it).
    private var studioPlan: (identity: UInt64, plan: SpatialStudioPlan, buffer: MTLBuffer?)?
    private var selector = SpatialLODSelector()
    /// Adaptive quality (two-second windows of GPU frame time while the camera moves).
    private(set) var quality = SpatialQualityController()
    /// The record in focus (its level changes at once and it is first for full detail) and whether the camera moves.
    var focus: SpatialID?
    var moving = false
    /// The clock (seconds); injected by tests.
    var clock: () -> Double = { CACurrentMediaTime() }
    /// A level change is waiting for the camera to settle: the surface draws once more after `SpatialLODSelector.stability`.
    private(set) var needsFollowUp = false
    /// The studio triangles and draws of the last frame (performance reports).
    private(set) var lastStudioTriangles = 0
    private(set) var lastStudioDraws = 0

    /// Midnight navy #080F1E (sRGB), as a linear clear colour for the sRGB attachment.
    static let clear: MTLClearColor = clear(.dark)

    /// The stage's base colour for an appearance, as a linear clear colour.
    static func clear(_ a: SpatialAppearance) -> MTLClearColor {
        let l = SpatialColor(srgb: SpatialBrand.stage(a).base).linear
        return MTLClearColor(red: l.x, green: l.y, blue: l.z, alpha: 1)
    }

    /// The appearance of an empty stage (a scene carries its own).
    var appearance: SpatialAppearance = .dark

    private init(device: MTLDevice, queue: MTLCommandQueue, pipelines: [MTLRenderPipelineState],
                 depth: [MTLDepthStencilState], grid: MTLBuffer, gridCount: Int) {
        self.device = device; self.queue = queue
        colorPipeline = pipelines[0]; pickPipeline = pipelines[1]; backgroundPipeline = pipelines[2]; gridPipeline = pipelines[3]
        depthWrite = depth[0]; depthTestOnly = depth[1]; depthOff = depth[2]
        self.grid = grid; self.gridCount = gridCount
    }

    /// Make the renderer (and configure `view` when given). Every failure is typed; nothing is half-made. The device and
    /// the shader library come from `SpatialRenderEnvironment.current` (the system's by default).
    static func make(for view: MTKView? = nil, device given: MTLDevice? = nil) -> Result<SpatialRenderer, SpatialRenderFailure> {
        let env = SpatialRenderEnvironment.current
        guard let device = given ?? env.device() else { return .failure(.noDevice) }
        guard let queue = device.makeCommandQueue() else { return .failure(.noQueue) }
        guard let library = env.library(device),
              let vertex = library.makeFunction(name: "spatial_vertex"),
              let fragment = library.makeFunction(name: "spatial_fragment"),
              let pickFragment = library.makeFunction(name: "spatial_pick_fragment"),
              let bgVertex = library.makeFunction(name: "spatial_background_vertex"),
              let bgFragment = library.makeFunction(name: "spatial_background_fragment"),
              let gridVertex = library.makeFunction(name: "spatial_grid_vertex"),
              let gridFragment = library.makeFunction(name: "spatial_grid_fragment") else { return .failure(.noLibrary) }
        func pipeline(_ v: MTLFunction, _ f: MTLFunction, color: MTLPixelFormat, samples: Int, blend: Bool) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = v; d.fragmentFunction = f
            d.colorAttachments[0].pixelFormat = color
            d.depthAttachmentPixelFormat = depthFormat
            d.rasterSampleCount = samples
            if blend {
                d.colorAttachments[0].isBlendingEnabled = true
                d.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
                d.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                d.colorAttachments[0].sourceAlphaBlendFactor = .one
                d.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        guard let color = pipeline(vertex, fragment, color: colorFormat, samples: sampleCount, blend: false),
              let pick = pipeline(vertex, pickFragment, color: .r32Uint, samples: 1, blend: false),
              let background = pipeline(bgVertex, bgFragment, color: colorFormat, samples: sampleCount, blend: false),
              let gridState = pipeline(gridVertex, gridFragment, color: colorFormat, samples: sampleCount, blend: true)
        else { return .failure(.noPipeline) }
        func depthState(_ compare: MTLCompareFunction, write: Bool) -> MTLDepthStencilState? {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare; d.isDepthWriteEnabled = write
            return device.makeDepthStencilState(descriptor: d)
        }
        let gridVertices = Self.gridVertices()
        guard let dw = depthState(.less, write: true), let dt = depthState(.less, write: false),
              let off = depthState(.always, write: false),
              let gridBuffer = device.makeBuffer(bytes: gridVertices, length: MemoryLayout<SpatialGridVertex>.stride * gridVertices.count)
        else { return .failure(.noPipeline) }
        if let view {
            view.device = device
            view.colorPixelFormat = colorFormat
            view.depthStencilPixelFormat = depthFormat
            view.sampleCount = sampleCount
            view.clearDepth = 1
            view.clearColor = clear
        }
        return .success(SpatialRenderer(device: device, queue: queue, pipelines: [color, pick, background, gridState],
                                        depth: [dw, dt, off], grid: gridBuffer, gridCount: gridVertices.count))
    }

    /// The reference's floor: world level −305, 60-unit spacing, ±16 lines each way, fading with distance from centre.
    static func gridVertices() -> [SpatialGridVertex] {
        var out: [SpatialGridVertex] = []
        let level: Float = -305
        for axis in 0..<2 {
            for i in -16...16 {
                for j in -15...16 {
                    for k in [j - 1, j] {
                        let a = Float(axis == 1 ? i : k) * 60, b = Float(axis == 1 ? k : i) * 60
                        let v = max(0, 1 - Float(hypot(Double(i), Double(j))) / 16)
                        out.append(SpatialGridVertex(x: a, y: level, z: b, alpha: v * 0.29))
                    }
                }
            }
        }
        return out
    }

    // MARK: Scene upload (only when another scene — by its unique identity — is handed over)

    func prepare(_ scene: SpatialScene) {
        guard preparedIdentity != scene.identity else { return }
        for b in scene.batches where meshes[b.mesh] == nil {
            if let m = upload(SpatialMeshes.data(b.mesh)) { meshes[b.mesh] = m }
        }
        let bytes = MemoryLayout<SpatialInstance>.stride * max(scene.instances.count, 1)
        if (instanceBuffer?.length ?? 0) < bytes { instanceBuffer = device.makeBuffer(length: bytes * 2) }
        if let buffer = instanceBuffer, !scene.instances.isEmpty {
            scene.instances.withUnsafeBytes { raw in
                if let base = raw.baseAddress { buffer.contents().copyMemory(from: base, byteCount: raw.count) }
            }
        }
        tubeMesh = scene.tubes.indices.isEmpty ? nil : upload(scene.tubes)
        preparedIdentity = scene.identity
    }

    private func upload(_ data: SpatialMeshData) -> GPUMesh? {
        guard !data.indices.isEmpty,
              let v = device.makeBuffer(bytes: data.vertices, length: MemoryLayout<SpatialVertex>.stride * data.vertices.count),
              let i = device.makeBuffer(bytes: data.indices, length: MemoryLayout<UInt32>.stride * data.indices.count)
        else { return nil }
        return GPUMesh(vertices: v, indices: i, count: data.indices.count)
    }

    // MARK: Uniforms

    static func uniforms(_ camera: OrbitCamera, _ vp: SpatialViewport, pixels: CGSize,
                         appearance: SpatialAppearance = .dark) -> SpatialUniforms {
        func lin(_ hex: UInt32, _ intensity: Double) -> SIMD4<Float> {
            let l = SpatialColor(hex: hex).linear * intensity
            return SIMD4(Float(l.x), Float(l.y), Float(l.z), 0)
        }
        func dir(_ x: Double, _ y: Double, _ z: Double) -> SIMD4<Float> {
            let d = simd_normalize(SIMD3(x, y, z))
            return SIMD4(Float(d.x), Float(d.y), Float(d.z), 0)
        }
        let eye = camera.eye(vp)
        var spec = lin(0x657896, 1)
        spec.w = 42
        let scale = vp.width > 0 ? Double(pixels.width) / vp.width : 1
        let stage = SpatialBrand.stage(appearance), grid = SpatialBrand.grid(appearance)
        let gridLinear = SpatialColor(srgb: grid.color).linear
        return SpatialUniforms(
            viewProjection: camera.clipMatrix(vp),
            eye: SIMD4(Float(eye.x), Float(eye.y), Float(eye.z), 1),
            lightDirection0: dir(-3, 5, 3), lightDirection1: dir(2, 2, -4), lightDirection2: dir(3, -1, 2),
            lightColor0: lin(0xfffaf2, 2.8), lightColor1: lin(0x98e4ff, 3.2), lightColor2: lin(0x90b7ff, 0.72),
            sky: lin(0xe6f6ff, 1.45), ground: lin(0x687cca, 1.45), specular: spec,
            viewport: SIMD4(Float(pixels.width), Float(pixels.height), 0.06, 0),
            glow: SIMD4(Float(vp.width * 0.49 * scale), Float(vp.height * 0.5 * scale),
                        Float(max(vp.width, vp.height) * 0.59 * scale), 0.66),
            stageBase: SIMD4(Float(stage.base.x), Float(stage.base.y), Float(stage.base.z), 1),
            stageGlow: SIMD4(Float(stage.glow.x), Float(stage.glow.y), Float(stage.glow.z), 1),
            gridColor: SIMD4(Float(gridLinear.x), Float(gridLinear.y), Float(gridLinear.z), Float(grid.alpha)))
    }

    // MARK: Encoding

    private func encodeScene(_ e: MTLRenderCommandEncoder, _ scene: SpatialScene, uniforms: inout SpatialUniforms, pick: Bool) {
        guard let instances = instanceBuffer, !scene.instances.isEmpty else { return }
        e.setRenderPipelineState(pick ? pickPipeline : colorPipeline)
        e.setDepthStencilState(depthWrite)
        e.setCullMode(.none)
        e.setVertexBuffer(instances, offset: 0, index: 1)
        e.setVertexBytes(&uniforms, length: MemoryLayout<SpatialUniforms>.stride, index: 2)
        if !pick { e.setFragmentBytes(&uniforms, length: MemoryLayout<SpatialUniforms>.stride, index: 2) }
        for b in scene.batches {
            guard let m = meshes[b.mesh], !b.range.isEmpty else { continue }
            e.setVertexBuffer(m.vertices, offset: 0, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: m.count, indexType: .uint32, indexBuffer: m.indices,
                                    indexBufferOffset: 0, instanceCount: b.range.count, baseVertex: 0,
                                    baseInstance: b.range.lowerBound)
        }
        if let tubes = tubeMesh {
            e.setVertexBuffer(tubes.vertices, offset: 0, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: tubes.count, indexType: .uint32, indexBuffer: tubes.indices,
                                    indexBufferOffset: 0, instanceCount: 1, baseVertex: 0, baseInstance: scene.tubeBase)
        }
        // Studio models: the same pipeline (picking writes the record's own pick number), their own instance buffer.
        if let sp = studioPlan, sp.identity == scene.identity, let buffer = sp.buffer {
            e.setVertexBuffer(buffer, offset: 0, index: 1)
            for d in sp.plan.draws {
                guard let m = studioMeshes[StudioKey(asset: d.asset, lod: d.lod)], !d.range.isEmpty else { continue }
                e.setVertexBuffer(m.vertices, offset: 0, index: 0)
                e.drawIndexedPrimitives(type: .triangle, indexCount: d.indexCount, indexType: .uint32, indexBuffer: m.indices,
                                        indexBufferOffset: d.firstIndex * 4, instanceCount: d.range.count, baseVertex: 0,
                                        baseInstance: d.range.lowerBound)
            }
        }
    }

    // MARK: Studio detail levels (per frame, from the camera)

    /// A key for the caution marker beside a record (its own level entry; never a pick identity).
    static func selectorKey(_ item: SpatialStudioItem) -> SpatialID {
        item.marker ? SpatialID(item.id.rawValue + "#caution") : item.id
    }

    /// Choose each studio item's level for this camera (culling what is off screen) and, when the choice changed, make the
    /// new draw list. `advance` false (a pick) reuses the list of the frame on screen when there is one.
    func updateStudio(_ scene: SpatialScene, camera: OrbitCamera, viewport vp: SpatialViewport, pixelScale: Double, advance: Bool = true) {
        guard let library = scene.library, !scene.studio.isEmpty else { studioPlan = nil; needsFollowUp = false; return }
        if !advance, studioPlan?.identity == scene.identity { return }
        let f = camera.focal(vp)
        var diameters: [SpatialID: Double] = [:]
        var index: [SpatialID: Int] = [:]
        for (i, item) in scene.studio.enumerated() {
            guard let p = camera.project(item.centre, in: vp) else { continue }
            let rPts = item.worldRadius * f / p.depth
            // Culled when wholly outside the viewport (links are drawn whatever the culling; they are separate meshes).
            guard p.x + rPts >= 0, p.x - rPts <= vp.width, p.y + rPts >= 0, p.y - rPts <= vp.height else { continue }
            let key = Self.selectorKey(item)
            diameters[key] = SpatialLODSelector.diameter(worldRadius: item.worldRadius, focalPoints: f, pixelScale: pixelScale, depth: p.depth)
            index[key] = i
        }
        selector.heroCap = quality.heroCap
        selector.bias = quality.detailBias
        let chosen = selector.update(diameters: diameters, now: clock(), moving: moving, focus: focus) { key, lod in
            guard let i = index[key] else { return 0 }
            return library.level(scene.studio[i].asset, min(lod, 3))?.triangles ?? 0
        }
        needsFollowUp = selector.hasPending
        var levels: [Int: Int] = [:]
        for (key, lod) in chosen { if let i = index[key] { levels[i] = lod } }
        // A marker is never finer than its record's level would be at its size; the selector already sized it.
        if let sp = studioPlan, sp.identity == scene.identity, sp.plan.levels == levels { return }
        let plan = SpatialStudioPlan.make(scene.studio, levels: levels, library: library)
        for d in plan.draws where studioMeshes[StudioKey(asset: d.asset, lod: d.lod)] == nil {
            if let level = library.level(d.asset, d.lod), let m = upload(level.mesh) { studioMeshes[StudioKey(asset: d.asset, lod: d.lod)] = m }
        }
        let buffer = plan.instances.isEmpty ? nil : plan.instances.withUnsafeBytes { raw in
            raw.baseAddress.flatMap { device.makeBuffer(bytes: $0, length: raw.count) }
        }
        studioPlan = (scene.identity, plan, buffer)
        lastStudioTriangles = plan.triangles
        lastStudioDraws = plan.draws.count
    }

    /// Low Power Mode and heat (read each frame; cheap).
    func observeConditions() {
        let info = ProcessInfo.processInfo
        quality.conditions(lowPower: info.isLowPowerModeEnabled, thermal: info.thermalState, now: clock())
    }

    /// One measured frame (GPU milliseconds). Only frames drawn while the camera moves count.
    func recordFrame(ms: Double) {
        guard moving else { return }
        quality.frame(ms: ms, now: clock())
    }

    /// The render scale the quality controller asks for (1 with the switch off: nothing is measured then).
    var renderScale: Double { quality.renderScale }

    private func encodeFrame(_ e: MTLRenderCommandEncoder, _ scene: SpatialScene?, uniforms: inout SpatialUniforms) {
        e.setRenderPipelineState(backgroundPipeline)
        e.setDepthStencilState(depthOff)
        e.setFragmentBytes(&uniforms, length: MemoryLayout<SpatialUniforms>.stride, index: 2)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if let scene { encodeScene(e, scene, uniforms: &uniforms, pick: false) }
        e.setRenderPipelineState(gridPipeline)
        e.setDepthStencilState(depthTestOnly)
        e.setVertexBuffer(grid, offset: 0, index: 0)
        e.setVertexBytes(&uniforms, length: MemoryLayout<SpatialUniforms>.stride, index: 2)
        e.setFragmentBytes(&uniforms, length: MemoryLayout<SpatialUniforms>.stride, index: 2)
        e.drawPrimitives(type: .line, vertexStart: 0, vertexCount: gridCount)
    }

    /// Draw into the view's drawable. The viewport is the view's bounds in points.
    func draw(in view: MTKView, scene: SpatialScene?, camera: OrbitCamera) {
        let vp = SpatialViewport(width: Double(view.bounds.width), height: Double(view.bounds.height))
        view.clearColor = Self.clear(scene?.appearance ?? appearance)
        guard vp.isUsable, view.drawableSize.width >= 1, view.drawableSize.height >= 1,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        if let scene {
            prepare(scene)
            if !scene.studio.isEmpty {
                observeConditions()
                updateStudio(scene, camera: camera, viewport: vp, pixelScale: Double(view.drawableSize.width) / vp.width)
                buffer.addCompletedHandler { [weak self] b in
                    let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
                    Task { @MainActor in self?.recordFrame(ms: ms) }
                }
            }
        }
        var u = Self.uniforms(camera, vp, pixels: view.drawableSize, appearance: scene?.appearance ?? appearance)
        encodeFrame(encoder, scene, uniforms: &u)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    // MARK: Offscreen (tests, snapshots of the view for review) and picking

    private func texture(_ format: MTLPixelFormat, _ w: Int, _ h: Int, samples: Int, usage: MTLTextureUsage) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
        d.textureType = samples > 1 ? .type2DMultisample : .type2D
        d.sampleCount = samples
        d.storageMode = .private
        d.usage = usage
        return device.makeTexture(descriptor: d)
    }

    /// Render one frame offscreen at `scale` pixels per point and read it back as an sRGB image.
    func image(scene: SpatialScene?, camera: OrbitCamera, viewport vp: SpatialViewport, scale: Double = 2) -> CGImage? {
        guard vp.isUsable else { return nil }
        let w = Int((vp.width * scale).rounded()), h = Int((vp.height * scale).rounded())
        guard let msaa = texture(Self.colorFormat, w, h, samples: Self.sampleCount, usage: .renderTarget),
              let resolve = texture(Self.colorFormat, w, h, samples: 1, usage: [.renderTarget, .shaderRead]),
              let depth = texture(Self.depthFormat, w, h, samples: Self.sampleCount, usage: .renderTarget),
              let out = device.makeBuffer(length: w * h * 4, options: .storageModeShared),
              let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = msaa
        pass.colorAttachments[0].resolveTexture = resolve
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = Self.clear(scene?.appearance ?? appearance)
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = depth
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        if let scene { prepare(scene); updateStudio(scene, camera: camera, viewport: vp, pixelScale: scale) }
        var u = Self.uniforms(camera, vp, pixels: CGSize(width: w, height: h), appearance: scene?.appearance ?? appearance)
        encodeFrame(e, scene, uniforms: &u)
        e.endEncoding()
        guard let blit = buffer.makeBlitCommandEncoder() else { return nil }
        blit.copy(from: resolve, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: w, height: h, depth: 1), to: out, destinationOffset: 0,
                  destinationBytesPerRow: w * 4, destinationBytesPerImage: w * h * 4)
        blit.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        guard buffer.status == .completed else { return nil }
        let data = Data(bytes: out.contents(), count: w * h * 4)
        guard let provider = CGDataProvider(data: data as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                       bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// Kept offscreen targets for `renderFrame` (one size at a time).
    private var frameTargets: (w: Int, h: Int, msaa: MTLTexture, resolve: MTLTexture, depth: MTLTexture)?

    /// Render one frame offscreen into kept targets — the same encoding as an on-screen frame, without a drawable or a
    /// read-back — and return the GPU time in milliseconds (nil when it could not be drawn). Used to measure what a frame
    /// of a scene costs at a size (3D kit §7 stage 7, performance).
    func renderFrame(scene: SpatialScene?, camera: OrbitCamera, viewport vp: SpatialViewport, scale: Double = 2) -> Double? {
        guard vp.isUsable else { return nil }
        let w = Int((vp.width * scale).rounded()), h = Int((vp.height * scale).rounded())
        if frameTargets?.w != w || frameTargets?.h != h {
            guard let msaa = texture(Self.colorFormat, w, h, samples: Self.sampleCount, usage: .renderTarget),
                  let resolve = texture(Self.colorFormat, w, h, samples: 1, usage: .renderTarget),
                  let depth = texture(Self.depthFormat, w, h, samples: Self.sampleCount, usage: .renderTarget) else { return nil }
            frameTargets = (w, h, msaa, resolve, depth)
        }
        guard let t = frameTargets, let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t.msaa
        pass.colorAttachments[0].resolveTexture = t.resolve
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = Self.clear(scene?.appearance ?? appearance)
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = t.depth
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        if let scene { prepare(scene); updateStudio(scene, camera: camera, viewport: vp, pixelScale: scale) }
        var u = Self.uniforms(camera, vp, pixels: CGSize(width: w, height: h), appearance: scene?.appearance ?? appearance)
        encodeFrame(e, scene, uniforms: &u)
        e.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        guard buffer.status == .completed else { return nil }
        return (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
    }

    /// The frame-local pick number of the nearest visible surface at `point` (viewport points), 0 when nothing is there.
    /// Rendered on demand with the same instances, transforms and depth as the picture.
    func pick(scene: SpatialScene, camera: OrbitCamera, viewport vp: SpatialViewport, at point: CGPoint, scale: Double = 2) -> UInt32 {
        guard let p = pickPatch(scene: scene, camera: camera, viewport: vp, at: point, radius: 0, scale: scale) else { return 0 }
        return p.value(p.centreX, p.centreY)
    }

    /// The pick numbers in a (2r+1)² pixel patch around `point` (r = `radius` points × scale, clipped to the viewport), with
    /// the scene generation they were drawn for — resolved by `SpatialPicking.resolve` in the matching scene only.
    /// Owner 2026-12-17 (§5 picking): only the patch is rendered — the same instances, transforms and depth, through a
    /// projection that maps the patch's pixels exactly onto a patch-sized target (kept and reused) — so a tap no longer
    /// allocates and draws two full-screen targets.
    func pickPatch(scene: SpatialScene, camera: OrbitCamera, viewport vp: SpatialViewport, at point: CGPoint,
                   radius: Double = SpatialPicking.neighbourhood, scale: Double = 2) -> SpatialPickPatch? {
        guard let job = encodePick(scene: scene, camera: camera, viewport: vp, at: point, radius: radius, scale: scale) else { return nil }
        job.buffer.commit()
        job.buffer.waitUntilCompleted()
        return job.finish()
    }

    /// The same patch without blocking the main thread: the GPU work is committed and the result arrives when it completes.
    /// The caller checks the patch's scene identity and its own camera before using it (a stale patch is dropped).
    func pickPatchAsync(scene: SpatialScene, camera: OrbitCamera, viewport vp: SpatialViewport, at point: CGPoint,
                        radius: Double = SpatialPicking.neighbourhood, scale: Double = 2) async -> SpatialPickPatch? {
        guard let job = encodePick(scene: scene, camera: camera, viewport: vp, at: point, radius: radius, scale: scale) else { return nil }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            job.buffer.addCompletedHandler { _ in c.resume() }
            job.buffer.commit()
        }
        return job.finish()
    }

    /// Kept pick targets (one patch size at a time; a patch is at most (2r+1)² pixels).
    private var pickTargets: (w: Int, h: Int, ids: MTLTexture, depth: MTLTexture)?

    private struct PickJob {
        let buffer: MTLCommandBuffer
        let out: MTLBuffer
        let width: Int, height: Int, centreX: Int, centreY: Int
        let generation: Int, identity: UInt64, scale: Double
        func finish() -> SpatialPickPatch? {
            guard buffer.status == .completed else { return nil }
            let raw = out.contents().bindMemory(to: UInt32.self, capacity: width * height)
            let values = Array(UnsafeBufferPointer(start: raw, count: width * height))
            return SpatialPickPatch(generation: generation, width: width, height: height, centreX: centreX, centreY: centreY,
                                    values: values, scale: scale, sceneIdentity: identity)
        }
    }

    /// The projection that maps the full-frame pixels x0..<x0+pw, y0..<y0+ph exactly onto a pw × ph target.
    static func patchMatrix(fullWidth w: Int, fullHeight h: Int, x0: Int, y0: Int, width pw: Int, height ph: Int) -> simd_float4x4 {
        let W = Double(w), H = Double(h), PW = Double(pw), PH = Double(ph)
        let cx = Double(x0) + PW / 2, cy = Double(y0) + PH / 2
        return simd_float4x4(rows: [SIMD4<Float>(Float(W / PW), 0, 0, Float((W - 2 * cx) / PW)),
                                    SIMD4<Float>(0, Float(H / PH), 0, Float((2 * cy - H) / PH)),
                                    SIMD4<Float>(0, 0, 1, 0),
                                    SIMD4<Float>(0, 0, 0, 1)])
    }

    private func encodePick(scene: SpatialScene, camera: OrbitCamera, viewport vp: SpatialViewport, at point: CGPoint,
                            radius: Double, scale: Double) -> PickJob? {
        guard vp.isUsable, scale > 0 else { return nil }
        let w = Int((vp.width * scale).rounded()), h = Int((vp.height * scale).rounded())
        let px = Int((Double(point.x) * scale).rounded(.down)), py = Int((Double(point.y) * scale).rounded(.down))
        guard px >= 0, py >= 0, px < w, py < h else { return nil }
        let r = Int((radius * scale).rounded())
        let x0 = max(0, px - r), y0 = max(0, py - r), x1 = min(w - 1, px + r), y1 = min(h - 1, py + r)
        let pw = x1 - x0 + 1, ph = y1 - y0 + 1
        if pickTargets?.w != pw || pickTargets?.h != ph {
            guard let ids = texture(.r32Uint, pw, ph, samples: 1, usage: .renderTarget),
                  let depth = texture(Self.depthFormat, pw, ph, samples: 1, usage: .renderTarget) else { return nil }
            pickTargets = (pw, ph, ids, depth)
        }
        guard let t = pickTargets,
              let out = device.makeBuffer(length: pw * ph * 4, options: .storageModeShared),
              let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t.ids
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = t.depth
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        prepare(scene)
        updateStudio(scene, camera: camera, viewport: vp, pixelScale: scale, advance: false)
        var u = Self.uniforms(camera, vp, pixels: CGSize(width: w, height: h))
        u.viewProjection = Self.patchMatrix(fullWidth: w, fullHeight: h, x0: x0, y0: y0, width: pw, height: ph) * u.viewProjection
        encodeScene(e, scene, uniforms: &u, pick: true)
        e.endEncoding()
        guard let blit = buffer.makeBlitCommandEncoder() else { return nil }
        blit.copy(from: t.ids, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: pw, height: ph, depth: 1), to: out, destinationOffset: 0,
                  destinationBytesPerRow: pw * 4, destinationBytesPerImage: pw * ph * 4)
        blit.endEncoding()
        return PickJob(buffer: buffer, out: out, width: pw, height: ph, centreX: px - x0, centreY: py - y0,
                       generation: scene.generation, identity: scene.identity, scale: scale)
    }
}
