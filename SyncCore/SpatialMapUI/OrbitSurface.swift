//
//  OrbitSurface.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.1 — one MTKView in an NSViewRepresentable (Mac) or UIViewRepresentable
//  (iPhone/iPad), with a strong coordinator per window implementing MTKViewDelegate. The device, queue and pipelines are
//  made once (SpatialRenderer); drawable-size changes are handled explicitly; drawing is on demand (no free-running loop);
//  when the view is dismissed the coordinator stops drawing and late callbacks are ignored. A missing device, library or
//  pipeline is reported once through `onFailure` so the host shows its existing map or list with a retry.
//  Stage 3: the platform gesture bridges. The MTKView subclass turns Mac mouse / right mouse / scroll wheel / trackpad
//  magnify and iPhone/iPad one-finger pan, two-finger pan, pinch and tap into `SpatialGestureEvent`s for the ONE state
//  machine (SpatialGesture.swift); the shell decides what they mean. Owner 2026-12-17: a press held in place for
//  `holdDelay` is reported as `.hold` (Mac: a timer on the mouse press, cancelled by moving beyond the slop or letting go;
//  iPhone/iPad: a long-press recognizer, whose movement and release then carry and drop); a right or Control-click is a
//  `.secondary` press (a click in place opens the menu, a drag pans). `SpatialSurfaceLink` lets the shell ask the
//  coordinator for a pick patch of the frame it last drew (never another frame's).
//

import Foundation
import MetalKit
import SwiftUI

/// Why the 3D surface could not be made.
public nonisolated enum SpatialRenderFailure: String, Error, Sendable, Equatable {
    case noDevice, noLibrary, noPipeline, noQueue
}

/// The shell's handle on its surface: a pick patch around a point in the scene and camera last drawn. Weak, so a dismissed
/// surface answers nothing.
@MainActor
public final class SpatialSurfaceLink {
    weak var coordinator: OrbitSurfaceCoordinator?
    public init() {}

    /// The pick patch at `point` (viewport points) in what is on screen now; nil when nothing is drawn.
    public func pickPatch(at point: CGPoint) -> SpatialPickPatch? {
        coordinator?.pickPatch(at: point)
    }

    /// The same, without blocking: nil when nothing is drawn or when the camera or scene changed before the GPU answered
    /// (a stale patch is never returned).
    public func pickPatchAsync(at point: CGPoint) async -> SpatialPickPatch? {
        await coordinator?.pickPatchAsync(at: point)
    }
}

/// What the surface draws: the scene (uploaded only when its unique identity changes) and the camera (uniforms only).
/// Without a scene the surface shows the empty midnight-navy stage with its floor grid.
public struct OrbitSurfaceContent: Equatable {
    public var scene: SpatialScene?
    public var camera: OrbitCamera
    /// The record in focus and whether the camera is moving (the high-detail path's level choice; unused without it).
    public var focus: SpatialID?
    public var moving: Bool
    /// The app's appearance (the stage of an empty map; a scene carries its own).
    public var appearance: SpatialAppearance
    public init(scene: SpatialScene? = nil, camera: OrbitCamera = .home, focus: SpatialID? = nil, moving: Bool = false,
                appearance: SpatialAppearance = .dark) {
        self.scene = scene; self.camera = camera; self.focus = focus; self.moving = moving; self.appearance = appearance
    }
    public static func == (a: OrbitSurfaceContent, b: OrbitSurfaceContent) -> Bool {
        a.scene?.identity == b.scene?.identity && a.camera == b.camera && a.focus == b.focus && a.moving == b.moving
            && a.appearance == b.appearance
    }
}

@MainActor
public final class OrbitSurfaceCoordinator: NSObject, MTKViewDelegate {
    var renderer: SpatialRenderer?
    var content: OrbitSurfaceContent
    var onFailure: (SpatialRenderFailure) -> Void
    var onEvent: (SpatialGestureEvent) -> Void
    private(set) var active = true
    private weak var view: OrbitMTKView?
    /// The shell's pick handle. A touch or click claims it for THIS surface before the event goes on, so a pick is always
    /// asked of the surface that was touched (simulator walk 2026-12-17: during a navigation push SwiftUI kept a second,
    /// zero-sized copy of the surface whose update had taken the handle; every glyph tap on the iPhone then picked nothing).
    weak var link: SpatialSurfaceLink?

    init(content: OrbitSurfaceContent, onFailure: @escaping (SpatialRenderFailure) -> Void,
         onEvent: @escaping (SpatialGestureEvent) -> Void) {
        self.content = content
        self.onFailure = onFailure
        self.onEvent = onEvent
    }

    func makeView() -> MTKView {
        let view = OrbitMTKView(frame: .zero)
        self.view = view
        view.onLayout = { [weak self, weak view] in
            guard let self, let view, self.active else { return }
            self.applyRenderScale(view)
        }
        view.onEvent = { [weak self] e in
            guard let self, self.active else { return }
            self.link?.coordinator = self
            self.onEvent(e)
        }
        #if os(iOS)
        view.installGestures()
        #endif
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

    /// A pick patch around `point` in the scene and camera last handed to the surface, at the drawable's pixel scale.
    func pickPatch(at point: CGPoint) -> SpatialPickPatch? {
        guard active, let renderer, let scene = content.scene, let view else { return nil }
        let w = Double(view.bounds.width)
        guard w >= 1 else { return nil }
        let vp = SpatialViewport(width: w, height: Double(view.bounds.height))
        let scale = max(1, Double(view.drawableSize.width) / w)
        return renderer.pickPatch(scene: scene, camera: content.camera, viewport: vp, at: point, scale: scale)
    }

    func pickPatchAsync(at point: CGPoint) async -> SpatialPickPatch? {
        guard active, let renderer, let scene = content.scene, let view else { return nil }
        let w = Double(view.bounds.width)
        guard w >= 1 else { return nil }
        let vp = SpatialViewport(width: w, height: Double(view.bounds.height))
        let scale = max(1, Double(view.drawableSize.width) / w)
        let camera = content.camera
        let patch = await renderer.pickPatchAsync(scene: scene, camera: camera, viewport: vp, at: point, scale: scale)
        // Stale guard: the surface still shows the same scene. The camera may have moved on meanwhile (an easing Fit, a
        // focus travel, auto-orbit) — the patch was drawn from the camera the person saw when they tapped, so it is kept
        // (iPhone check 2026-12-18: requiring the same camera dropped every tap on a shape while the view was easing).
        guard active, content.scene?.identity == scene.identity else { return nil }
        return patch
    }

    /// The point-to-pixel scale of the screen the view is on.
    private func nativeScale(_ view: MTKView) -> Double {
        #if os(macOS)
        return Double(view.window?.backingScaleFactor ?? 2)
        #else
        return Double(view.traitCollection.displayScale > 0 ? view.traitCollection.displayScale : 2)
        #endif
    }

    /// The adaptive render scale (high-detail path only): below 1 the drawable is set explicitly to the reduced size;
    /// at 1 the view sizes its drawable itself again, exactly as without the path.
    func applyRenderScale(_ view: MTKView) {
        guard let renderer else { return }
        let r = renderer.renderScale
        if r >= 1 {
            if !view.autoResizeDrawable {
                view.autoResizeDrawable = true
                let s = nativeScale(view)
                view.drawableSize = CGSize(width: view.bounds.width * s, height: view.bounds.height * s)
            }
            return
        }
        let s = nativeScale(view) * r
        let want = CGSize(width: max(1, (view.bounds.width * s).rounded()), height: max(1, (view.bounds.height * s).rounded()))
        view.autoResizeDrawable = false
        if view.drawableSize != want { view.drawableSize = want }
    }

    func stop(_ view: MTKView) {
        (view as? OrbitMTKView)?.onEvent = nil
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
            renderer.focus = content.focus
            renderer.moving = content.moving
            renderer.appearance = content.appearance
            let scaleBefore = renderer.renderScale
            renderer.draw(in: view, scene: content.scene, camera: content.camera)
            if renderer.renderScale != scaleBefore || (renderer.renderScale < 1) != !view.autoResizeDrawable {
                applyRenderScale(view)
                redraw(view)
            }
            // A level change waits for the camera to settle: draw once more after the stability period.
            if renderer.needsFollowUp {
                Task { @MainActor [weak self, weak view] in
                    try? await Task.sleep(for: .milliseconds(Int(SpatialLODSelector.stability * 1000) + 20))
                    guard let self, let view, self.active else { return }
                    self.redraw(view)
                }
            }
        }
    }
}

#if os(macOS)
public struct OrbitSurface: NSViewRepresentable {
    let content: OrbitSurfaceContent
    let link: SpatialSurfaceLink?
    let onFailure: (SpatialRenderFailure) -> Void
    let onEvent: (SpatialGestureEvent) -> Void

    public init(content: OrbitSurfaceContent, link: SpatialSurfaceLink? = nil, onFailure: @escaping (SpatialRenderFailure) -> Void,
                onEvent: @escaping (SpatialGestureEvent) -> Void = { _ in }) {
        self.content = content; self.link = link; self.onFailure = onFailure; self.onEvent = onEvent
    }
    public func makeCoordinator() -> OrbitSurfaceCoordinator {
        OrbitSurfaceCoordinator(content: content, onFailure: onFailure, onEvent: onEvent)
    }
    public func makeNSView(context: Context) -> MTKView {
        link?.coordinator = context.coordinator
        context.coordinator.link = link
        return context.coordinator.makeView()
    }
    public func updateNSView(_ view: MTKView, context: Context) {
        context.coordinator.onFailure = onFailure
        context.coordinator.onEvent = onEvent
        link?.coordinator = context.coordinator
        context.coordinator.link = link
        context.coordinator.update(view, content: content)
    }
    public static func dismantleNSView(_ view: MTKView, coordinator: OrbitSurfaceCoordinator) { coordinator.stop(view) }
}
#else
public struct OrbitSurface: UIViewRepresentable {
    let content: OrbitSurfaceContent
    let link: SpatialSurfaceLink?
    let onFailure: (SpatialRenderFailure) -> Void
    let onEvent: (SpatialGestureEvent) -> Void

    public init(content: OrbitSurfaceContent, link: SpatialSurfaceLink? = nil, onFailure: @escaping (SpatialRenderFailure) -> Void,
                onEvent: @escaping (SpatialGestureEvent) -> Void = { _ in }) {
        self.content = content; self.link = link; self.onFailure = onFailure; self.onEvent = onEvent
    }
    public func makeCoordinator() -> OrbitSurfaceCoordinator {
        OrbitSurfaceCoordinator(content: content, onFailure: onFailure, onEvent: onEvent)
    }
    public func makeUIView(context: Context) -> MTKView {
        link?.coordinator = context.coordinator
        context.coordinator.link = link
        return context.coordinator.makeView()
    }
    public func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.onFailure = onFailure
        context.coordinator.onEvent = onEvent
        link?.coordinator = context.coordinator
        context.coordinator.link = link
        context.coordinator.update(view, content: content)
    }
    public static func dismantleUIView(_ view: MTKView, coordinator: OrbitSurfaceCoordinator) { coordinator.stop(view) }
}
#endif

// MARK: - Platform gesture bridges

/// The MTKView that reports pointer and touch input as `SpatialGestureEvent`s (viewport points, top left).
final class OrbitMTKView: MTKView {
    var onEvent: ((SpatialGestureEvent) -> Void)?
    /// Called after the view is laid out (the reduced render scale keeps its drawable in step with the bounds).
    var onLayout: (() -> Void)?
    #if os(macOS)
    override func layout() { super.layout(); onLayout?() }
    #else
    override func layoutSubviews() { super.layoutSubviews(); onLayout?() }
    #endif
    /// How long a press must stay in place to pick up what is under it.
    static let holdDelay: TimeInterval = 0.5

    #if os(macOS)
    // Keyboard goes to the SwiftUI shell's focus (arrow keys only while the map owns focus), not to this view.
    override var acceptsFirstResponder: Bool { false }

    /// Viewport points from the top left (the view itself stays unflipped so the drawable is untouched).
    private func point(_ e: NSEvent) -> (Double, Double) {
        let p = convert(e.locationInWindow, from: nil)
        return (Double(p.x), Double(bounds.height - p.y))
    }
    private var holdTimer: Timer?
    private var pressStart: (Double, Double)?

    override func mouseDown(with e: NSEvent) {
        let (x, y) = point(e)
        if e.modifierFlags.contains(.control) { onEvent?(.down(x: x, y: y, mode: .secondary)); return }
        let pan = e.modifierFlags.contains(.shift)
        onEvent?(.down(x: x, y: y, mode: pan ? .pan : .orbit))
        guard !pan else { return }
        pressStart = (x, y)
        holdTimer?.invalidate()
        holdTimer = Timer.scheduledTimer(withTimeInterval: Self.holdDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let (sx, sy) = self.pressStart else { return }
                self.pressStart = nil
                self.onEvent?(.hold(x: sx, y: sy))
            }
        }
    }
    override func mouseDragged(with e: NSEvent) {
        let (x, y) = point(e)
        if let (sx, sy) = pressStart, hypot(x - sx, y - sy) >= SpatialGestureMachine.tapSlop { cancelHold() }
        onEvent?(.moved(x: x, y: y))
    }
    override func mouseUp(with e: NSEvent) { cancelHold(); let (x, y) = point(e); onEvent?(.up(x: x, y: y)) }
    private func cancelHold() { holdTimer?.invalidate(); holdTimer = nil; pressStart = nil }
    override func rightMouseDown(with e: NSEvent) { let (x, y) = point(e); onEvent?(.down(x: x, y: y, mode: .secondary)) }
    override func rightMouseDragged(with e: NSEvent) { let (x, y) = point(e); onEvent?(.moved(x: x, y: y)) }
    override func rightMouseUp(with e: NSEvent) { let (x, y) = point(e); onEvent?(.up(x: x, y: y)) }
    override func otherMouseDown(with e: NSEvent) { let (x, y) = point(e); onEvent?(.down(x: x, y: y, mode: .pan)) }
    override func otherMouseDragged(with e: NSEvent) { let (x, y) = point(e); onEvent?(.moved(x: x, y: y)) }
    override func otherMouseUp(with e: NSEvent) { let (x, y) = point(e); onEvent?(.up(x: x, y: y)) }
    override func scrollWheel(with e: NSEvent) {
        // The browser convention of the reference (positive: away); a mouse wheel's line steps are made points.
        let d = Double(e.scrollingDeltaY) * (e.hasPreciseScrollingDeltas ? 1 : 40)
        if d != 0 { onEvent?(.scroll(delta: -d)) }
    }
    override func magnify(with e: NSEvent) {
        onEvent?(.pinch(scale: 1 + Double(e.magnification)))
        if e.phase == .ended || e.phase == .cancelled { onEvent?(.multiTouchEnded) }
    }
    #else
    private var lastTwo = CGPoint.zero
    /// Points at the leading edge left to the system back gesture.
    static let edgeReserve: CGFloat = 24

    func installGestures() {
        isMultipleTouchEnabled = true
        let one = UIPanGestureRecognizer(target: self, action: #selector(onePan(_:)))
        one.maximumNumberOfTouches = 1
        let two = UIPanGestureRecognizer(target: self, action: #selector(twoPan(_:)))
        two.minimumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:)))
        let tap = UITapGestureRecognizer(target: self, action: #selector(tap(_:)))
        tap.require(toFail: one)
        // A finger held in place picks the record up; it then carries it (the one-finger orbit cannot start meanwhile:
        // the recognizers are not simultaneous) and lifting the finger drops it — or opens the menu if it never moved.
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(hold(_:)))
        hold.minimumPressDuration = Self.holdDelay
        hold.allowableMovement = 8
        for g in [one, two, pinch, tap, hold] as [UIGestureRecognizer] { g.delegate = self; addGestureRecognizer(g) }
    }

    @objc private func hold(_ g: UILongPressGestureRecognizer) {
        let p = g.location(in: self)
        switch g.state {
        case .began: onEvent?(.hold(x: Double(p.x), y: Double(p.y)))
        case .changed: onEvent?(.moved(x: Double(p.x), y: Double(p.y)))
        case .ended: onEvent?(.up(x: Double(p.x), y: Double(p.y)))
        default: onEvent?(.cancelled)
        }
    }

    @objc private func onePan(_ g: UIPanGestureRecognizer) {
        let p = g.location(in: self), t = g.translation(in: self)
        switch g.state {
        case .began:
            onEvent?(.down(x: Double(p.x - t.x), y: Double(p.y - t.y), mode: .orbit))
            onEvent?(.moved(x: Double(p.x), y: Double(p.y)))
        case .changed: onEvent?(.moved(x: Double(p.x), y: Double(p.y)))
        case .ended: onEvent?(.up(x: Double(p.x), y: Double(p.y)))
        default: onEvent?(.cancelled)
        }
    }

    @objc private func twoPan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: self)
        switch g.state {
        case .began: lastTwo = t
        case .changed:
            onEvent?(.twoFingerPan(dx: Double(t.x - lastTwo.x), dy: Double(t.y - lastTwo.y)))
            lastTwo = t
        default: onEvent?(.multiTouchEnded)
        }
    }

    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began, .changed:
            onEvent?(.pinch(scale: Double(g.scale)))
            g.scale = 1
        default: onEvent?(.multiTouchEnded)
        }
    }

    @objc private func tap(_ g: UITapGestureRecognizer) {
        guard g.state == .ended else { return }
        let p = g.location(in: self)
        onEvent?(.down(x: Double(p.x), y: Double(p.y), mode: .orbit))
        onEvent?(.up(x: Double(p.x), y: Double(p.y)))
    }
    #endif
}

#if os(iOS)
extension OrbitMTKView: UIGestureRecognizerDelegate {
    /// Pinch and two-finger pan run together (zoom while panning); the one-finger orbit and the tap stay exclusive.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        let multi = { (r: UIGestureRecognizer) in
            r is UIPinchGestureRecognizer || ((r as? UIPanGestureRecognizer)?.minimumNumberOfTouches ?? 0) >= 2
        }
        return multi(g) && multi(other)
    }

    /// The one-finger orbit never starts at the screen's leading edge, so the system back gesture keeps working there.
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer, pan.maximumNumberOfTouches == 1 else { return true }
        let p = pan.location(in: self)
        let leading = effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.width - p.x : p.x
        return leading > Self.edgeReserve
    }
}
#endif
