//
//  SpatialViewState.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §5 — everything about HOW the case is viewed in 3D, and nothing about the case:
//  the camera, its animated travel (Focus, Back, Fit/Home: 675 ms smoothstep on the shortest yaw arc; the first-use
//  opening sweep 1.7 s), the Back stack, an isolated trace (the prior view saved and restored in one action), the depth
//  spread (0–165 %), labels on/off, the optional slow auto-orbit (0.28 rad/s) and Reduce Motion (no sweep, no animated
//  travel, no auto-orbit — every move lands at once). Any user input cancels travel, the sweep and auto-orbit
//  immediately. Time is passed in (seconds), so every rule is testable without a clock.
//
//  Camera state is view state: kept in memory per window, never written to the case, the database, a sync event or the
//  custody log. Moving the camera can never change a finding. Pure value code; no I/O.
//

import Foundation
import simd

/// The limits the camera keeps for the shown scene: the reference case's, or the scene's own bounds for live data.
public nonisolated struct SpatialBounds: Hashable, Sendable {
    public var distance: ClosedRange<Double>
    public var targetLimit: Double

    public init(distance: ClosedRange<Double>, targetLimit: Double) { self.distance = distance; self.targetLimit = targetLimit }

    public static let reference = SpatialBounds(distance: OrbitCamera.referenceDistance, targetLimit: OrbitCamera.referenceTargetLimit)

    /// Live data: the target may reach every placed object (at least the reference's 590), the distance range is the
    /// reference's widened so the whole scene still fits at the far end.
    public static func scene(radius: Double) -> SpatialBounds {
        let r = max(0, radius.isFinite ? radius : 0)
        return SpatialBounds(distance: 340...max(2120, r * 2.4), targetLimit: max(OrbitCamera.referenceTargetLimit, r))
    }
}

/// An isolated trace: the records shown, the record it was traced from, and the view to return to.
public nonisolated struct SpatialIsolation: Hashable, Sendable {
    public let root: SpatialID
    public let ids: Set<SpatialID>
    public let savedCamera: OrbitCamera
    public let savedBack: [OrbitCamera]
}

public nonisolated struct SpatialViewState: Hashable, Sendable {

    public struct Travel: Hashable, Sendable {
        public let from: OrbitCamera
        public let to: OrbitCamera
        public let start: Double
        public let duration: Double
    }

    /// Focus distance for the example (§5).
    public static let focusDistance = 590.0
    /// Auto-orbit speed, radians per second.
    public static let autoOrbitSpeed = 0.28
    /// The first-use opening sweep: from yaw −0.89, tilt 0.66, distance 1170 to Home over 1.7 s.
    public static let sweepStart = OrbitCamera(yaw: -0.89, tilt: 0.66, distance: 1170, target: .zero, spread: 1)
    public static let sweepSeconds = 1.7
    /// Depth spread 0–165 %.
    public static let spreadRange: ClosedRange<Double> = 0...1.65

    public private(set) var camera: OrbitCamera
    public private(set) var travel: Travel?
    public private(set) var back: [OrbitCamera] = []
    public private(set) var isolation: SpatialIsolation?
    public private(set) var autoOrbit = false
    public var showLabels = true
    public var bounds: SpatialBounds
    /// Where Home and Fit go: the standard Home unless the host frames its own case (owner 2026-12-17: the iPhone/iPad map
    /// is framed on its records so they are all on screen; set by the host with `frame(_:)`).
    public private(set) var home: OrbitCamera = .home
    /// Reduce Motion: travel lands at once, no sweep, no auto-orbit. Turning it on stops what moves.
    public var reduceMotion: Bool {
        didSet { if reduceMotion { finishTravel(); autoOrbit = false } }
    }

    public init(camera: OrbitCamera = .home, bounds: SpatialBounds = .reference, reduceMotion: Bool = false) {
        self.camera = camera; self.bounds = bounds; self.reduceMotion = reduceMotion
    }

    public var isMoving: Bool { travel != nil || autoOrbit }

    /// The host's own Home (a framing of its case). The camera moves there at once while the person has not moved it yet.
    public mutating func frame(_ h: OrbitCamera) {
        let untouched = camera == home && travel == nil && back.isEmpty && isolation == nil
        home = h
        if untouched { camera = h }
    }

    // MARK: Direct manipulation (every one is "the user takes control")

    /// Stop travel, the sweep and auto-orbit now (the camera stays where it is).
    public mutating func takeControl() {
        travel = nil
        autoOrbit = false
    }

    public mutating func apply(_ action: SpatialGestureAction, viewport vp: SpatialViewport) {
        switch action {
        case .began: takeControl()
        case .orbit(let dx, let dy): takeControl(); camera.orbit(dx: dx, dy: dy)
        case .pan(let dx, let dy): takeControl(); camera.pan(dx: dx, dy: dy, in: vp, limit: bounds.targetLimit)
        case .pinch(let s): takeControl(); camera.pinch(scale: s, limits: bounds.distance)
        case .wheel(let d): takeControl(); camera.wheel(delta: d, limits: bounds.distance)
        // Picks, holds, carries and menus are the shell's (they change no camera).
        case .tap, .hold, .carry, .release, .context, .carryCancelled: break
        }
    }

    /// Arrow keys: 0.47 rad yaw per left/right, 0.24 rad tilt per up/down (animated like the reference, unless Reduce
    /// Motion).
    public mutating func step(yawSteps: Int, tiltSteps: Int, now: Double) {
        var goal = travel?.to ?? camera
        goal.step(yawSteps: yawSteps, tiltSteps: tiltSteps)
        go(to: goal, now: now)
    }

    /// The + and − buttons and keys: × 0.81 or × 1.24.
    public mutating func zoom(closer: Bool) {
        takeControl()
        camera.zoomButton(closer: closer, limits: bounds.distance)
    }

    /// The depth slider: 0–165 %; 0 collapses depth while keeping the meshes.
    public mutating func setSpread(_ s: Double) {
        let v = min(Self.spreadRange.upperBound, max(Self.spreadRange.lowerBound, s.isFinite ? s : 1))
        camera.spread = v
        if let t = travel {
            var from = t.from, to = t.to
            from.spread = v; to.spread = v
            travel = Travel(from: from, to: to, start: t.start, duration: t.duration)
        }
    }

    // MARK: Focus, Back, Fit

    /// Move to an object or link centre (scene units) at the focus distance, keeping the angle; the view before it is
    /// pushed for Back. Selection alone never moves the camera — only this.
    public mutating func focus(on centre: SIMD3<Double>, now: Double, distance: Double = focusDistance) {
        back.append(travel?.to ?? camera)
        var goal = travel?.to ?? camera
        goal.target = clampTarget(centre)
        goal.distance = min(bounds.distance.upperBound, max(bounds.distance.lowerBound, distance))
        go(to: goal, now: now)
    }

    public var canGoBack: Bool { !back.isEmpty }

    /// Return to the view before the last Focus.
    public mutating func goBack(now: Double) {
        guard let prior = back.popLast() else { return }
        var goal = prior
        goal.spread = camera.spread
        go(to: goal, now: now)
    }

    /// Fit / Home: the opening framing and 100 % depth, keeping whole turns already made. The case, filters, reviews and
    /// evidence are not touched (they are not here).
    public mutating func fit(now: Double) {
        let base = travel?.to ?? camera
        var goal = home
        // Keep the whole turns already made (Fit never spins the scene round).
        goal.yaw = base.yaw - atan2(sin(base.yaw), cos(base.yaw)) + home.yaw
        setSpread(1)
        go(to: goal, now: now)
    }

    // MARK: Isolate a trace

    /// Show only `ids` (the host's permitted trace records), saving the current view; `restore` brings it back.
    public mutating func isolate(root: SpatialID, ids: Set<SpatialID>, now: Double) {
        if isolation == nil {
            isolation = SpatialIsolation(root: root, ids: ids, savedCamera: travel?.to ?? camera, savedBack: back)
        } else if let i = isolation {
            isolation = SpatialIsolation(root: root, ids: ids, savedCamera: i.savedCamera, savedBack: i.savedBack)
        }
        back = []
        let goal = (travel?.to ?? camera).homed()
        go(to: OrbitCamera(yaw: goal.yaw, tilt: goal.tilt, distance: goal.distance, target: goal.target, spread: camera.spread), now: now)
    }

    /// Return to the full map with the framing it had before the trace was isolated.
    public mutating func restore(now: Double) {
        guard let i = isolation else { return }
        isolation = nil
        back = i.savedBack
        var goal = i.savedCamera
        goal.spread = camera.spread
        go(to: goal, now: now)
    }

    /// Drop an isolated trace without travelling (its records may no longer be permitted).
    public mutating func clearIsolation() {
        guard let i = isolation else { return }
        isolation = nil
        back = i.savedBack
        takeControl()
    }

    /// Another case in this window: start again from Home (labels and Reduce Motion are the person's settings and stay).
    public mutating func reset() {
        camera = home
        travel = nil
        back = []
        isolation = nil
        autoOrbit = false
    }

    // MARK: Motion

    /// The first-use preview: sweep in from the reference's opening angle (never with Reduce Motion).
    public mutating func openingSweep(now: Double) {
        guard !reduceMotion else { return }
        let home = OrbitCamera.home
        var start = Self.sweepStart
        start.spread = camera.spread
        var end = home
        end.spread = camera.spread
        camera = start
        travel = Travel(from: start, to: end, start: now, duration: Self.sweepSeconds)
    }

    public mutating func setAutoOrbit(_ on: Bool) {
        guard !reduceMotion else { autoOrbit = false; return }
        if on { travel = nil }
        autoOrbit = on
    }

    /// Advance to `now`; `dt` is the time since the previous tick (auto-orbit). Returns whether anything still moves.
    @discardableResult
    public mutating func tick(now: Double, dt: Double) -> Bool {
        if let t = travel {
            let f = t.duration > 0 ? (now - t.start) / t.duration : 1
            if f >= 1 { camera = t.to; travel = nil } else { camera = OrbitCamera.travel(from: t.from, to: t.to, fraction: f) }
        } else if autoOrbit {
            camera.yaw += Self.autoOrbitSpeed * max(0, min(dt, 0.25))
        }
        return isMoving
    }

    private mutating func go(to goal: OrbitCamera, now: Double) {
        autoOrbit = false
        if reduceMotion {
            camera = goal; travel = nil
        } else {
            travel = Travel(from: camera, to: goal, start: now, duration: OrbitCamera.travelSeconds)
        }
    }

    private mutating func finishTravel() {
        if let t = travel { camera = t.to; travel = nil }
    }

    private func clampTarget(_ p: SIMD3<Double>) -> SIMD3<Double> {
        let len = simd_length(p)
        return len > bounds.targetLimit && len > 0 ? p * (bounds.targetLimit / len) : p
    }
}
