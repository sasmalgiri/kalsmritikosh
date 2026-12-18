//
//  SpatialGesture.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §5 — the ONE gesture state machine of the 3D map. Every platform bridge (Mac
//  mouse, right mouse, scroll wheel, trackpad magnify; iPhone/iPad one- and two-finger pans, pinch, touch cancel) feeds
//  the same events here, and only this machine decides what they mean:
//    • a press that stays within `tapSlop` points and is released is a TAP (the only way a selection is made by pointer);
//    • a press that moves further becomes an orbit drag (or a pan, with Shift or the secondary button), and never a tap;
//    • a pinch, a two-finger pan, a scroll or a cancellation during a press means that press can no longer end as a tap;
//    • `.began` is emitted on every press, pinch, pan and scroll so the view can stop travel and auto-orbit at once
//      ("cancel immediately when the user takes control").
//  Owner 2026-12-17 (3D editing): a press HELD in place (the bridge's long press, `.hold`) picks up what is under it —
//  moving it then CARRIES it (`.carry`) and letting go RELEASES it (`.release`, `moved` says whether it travelled: a held
//  press let go in place opens the item's menu); a secondary click (right or Control-click) that stays in place is a
//  CONTEXT click (`.context`, the menu) and a secondary drag still pans; a pinch, two-finger pan or cancellation while
//  carrying drops the carry (`.carryCancelled`) — nothing is moved.
//  Pure value code; no I/O, no UIKit/AppKit.
//

import Foundation

/// What a pointer press drags when it moves (decided by the platform bridge: Shift or the secondary button pans).
public nonisolated enum SpatialDragMode: Sendable, Equatable {
    case orbit, pan
    /// The secondary button (right or Control-click): drags pan; a click in place asks for the menu.
    case secondary
}

/// An input event from a platform bridge. Points are viewport points (top left of the map area).
public nonisolated enum SpatialGestureEvent: Sendable, Equatable {
    case down(x: Double, y: Double, mode: SpatialDragMode)
    case moved(x: Double, y: Double)
    case up(x: Double, y: Double)
    /// The system took the touch or the pointer away (incoming call, system gesture, lost capture).
    case cancelled
    /// An incremental pinch scale (1 = unchanged) — trackpad magnify or two-finger pinch.
    case pinch(scale: Double)
    /// The pinch or two-finger pan finished (fingers may still be down).
    case multiTouchEnded
    /// An incremental two-finger translation in points.
    case twoFingerPan(dx: Double, dy: Double)
    /// A wheel or trackpad scroll delta in points (positive: away from the viewer).
    case scroll(delta: Double)
    /// The press at this point has been held in place long enough (the bridge's long press).
    case hold(x: Double, y: Double)
}

/// What the view does in response.
public nonisolated enum SpatialGestureAction: Sendable, Equatable {
    /// The person took control: stop any travel, sweep and auto-orbit now.
    case began
    case orbit(dx: Double, dy: Double)
    case pan(dx: Double, dy: Double)
    case pinch(scale: Double)
    case wheel(delta: Double)
    case tap(x: Double, y: Double)
    /// A press held in place: pick up what is at this point.
    case hold(x: Double, y: Double)
    /// The held item is carried to this point.
    case carry(x: Double, y: Double)
    /// The held press was let go here; `moved`: it was carried (false: let go in place — the menu).
    case release(x: Double, y: Double, moved: Bool)
    /// A secondary click in place: the menu of what is at this point.
    case context(x: Double, y: Double)
    /// The carry ended without a drop (a pinch, a two-finger pan or a cancellation): nothing moves.
    case carryCancelled
}

public nonisolated struct SpatialGestureMachine: Sendable, Equatable {

    public enum Phase: Sendable, Equatable {
        case idle
        /// Pressed, not moved beyond the slop yet: may still become a tap.
        case pressed(startX: Double, startY: Double, mode: SpatialDragMode)
        /// Dragging: `last` is the previous pointer position.
        case dragging(lastX: Double, lastY: Double, mode: SpatialDragMode)
        /// A pinch, two-finger pan or scroll is (or was, during this press) under way: nothing ends as a tap. With
        /// `pressDown` the press that it spoiled is still held (its moves are ignored until it is released).
        case multiTouch(pressDown: Bool)
        /// A press held in place picked something up; `moved` once it travelled beyond the slop.
        case held(startX: Double, startY: Double, moved: Bool)
    }

    /// The movement (points) below which a press is still a tap: the reference's 4 points.
    public static let tapSlop = 4.0

    public private(set) var phase: Phase = .idle

    public init() {}

    /// The person is moving the camera by hand (dragging, pinching or panning with two fingers).
    public var isDragging: Bool {
        switch phase {
        case .dragging, .multiTouch: return true
        default: return false
        }
    }

    /// Feed one event; returns the actions in order.
    public mutating func handle(_ event: SpatialGestureEvent) -> [SpatialGestureAction] {
        switch event {
        case .down(let x, let y, let mode):
            if case .multiTouch(true) = phase { return [] }
            phase = .pressed(startX: x, startY: y, mode: mode)
            return [.began]
        case .moved(let x, let y):
            return moved(x, y)
        case .up(let x, let y):
            let was = phase
            phase = .idle
            if case .pressed(_, _, let mode) = was { return [mode == .secondary ? .context(x: x, y: y) : .tap(x: x, y: y)] }
            if case .held(_, _, let moved) = was { return [.release(x: x, y: y, moved: moved)] }
            return []
        case .cancelled:
            let was = phase
            phase = .idle
            if case .held = was { return [.carryCancelled] }
            return []
        case .hold(let x, let y):
            // Only a press still in place (or a touch the bridge reports as held without a separate down) is picked up;
            // a secondary press, a drag or a spoiled press is not.
            switch phase {
            case .idle: break
            case .pressed(_, _, let mode) where mode != .secondary: break
            default: return []
            }
            phase = .held(startX: x, startY: y, moved: false)
            return [.began, .hold(x: x, y: y)]
        case .pinch(let scale):
            let dropped = droppedCarry()
            phase = .multiTouch(pressDown: pressDown)
            guard scale.isFinite, scale > 0 else { return dropped + [.began] }
            return dropped + [.began, .pinch(scale: scale)]
        case .multiTouchEnded:
            // A press still held stays spoiled (no tap) until its up or cancel; otherwise the machine is idle again.
            if case .multiTouch(false) = phase { phase = .idle }
            return []
        case .twoFingerPan(let dx, let dy):
            let dropped = droppedCarry()
            phase = .multiTouch(pressDown: pressDown)
            return dropped + [.began, .pan(dx: dx, dy: dy)]
        case .scroll(let delta):
            // A scroll during a press spoils the tap; on its own it is just a zoom.
            if pressDown { phase = .multiTouch(pressDown: true) }
            return [.began, .wheel(delta: delta)]
        }
    }

    /// A pointer press is held now.
    var pressDown: Bool {
        switch phase {
        case .idle: return false
        case .pressed, .dragging, .held: return true
        case .multiTouch(let down): return down
        }
    }

    /// A carry under way is dropped (a second finger or a pinch takes over): `.carryCancelled`, else nothing.
    private func droppedCarry() -> [SpatialGestureAction] {
        if case .held = phase { return [.carryCancelled] }
        return []
    }

    private mutating func moved(_ x: Double, _ y: Double) -> [SpatialGestureAction] {
        switch phase {
        case .idle, .multiTouch:
            return []
        case .pressed(let sx, let sy, let mode):
            guard hypot(x - sx, y - sy) >= Self.tapSlop else { return [] }
            phase = .dragging(lastX: x, lastY: y, mode: mode)
            return [Self.drag(mode, x - sx, y - sy)]
        case .dragging(let lx, let ly, let mode):
            phase = .dragging(lastX: x, lastY: y, mode: mode)
            return [Self.drag(mode, x - lx, y - ly)]
        case .held(let sx, let sy, let moved):
            // Within the slop the held item stays put (a finger trembles); beyond it, it is carried.
            guard moved || hypot(x - sx, y - sy) >= Self.tapSlop else { return [] }
            phase = .held(startX: sx, startY: sy, moved: true)
            return [.carry(x: x, y: y)]
        }
    }

    static func drag(_ mode: SpatialDragMode, _ dx: Double, _ dy: Double) -> SpatialGestureAction {
        mode == .orbit ? .orbit(dx: dx, dy: dy) : .pan(dx: dx, dy: dy)
    }
}
