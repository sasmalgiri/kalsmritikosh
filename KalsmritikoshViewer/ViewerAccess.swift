//
//  ViewerAccess.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13, P0-03 — one access decision for the archive and snapshots. With locking on,
//  protected material is locked from the first presentation (cold start included). Only a successful authentication in
//  the current session unlocks: unavailable authentication, no device passcode, cancellation, lockout, a system error and
//  a stale answer (one that arrives after the app left the foreground) all leave it locked. Locking cannot be turned
//  off from a locked session. The Start tab, help and the fictional sample stay usable without unlocking.
//
//  No UIKit here, so the Mac test target compiles it too and runs the same acceptance tests.
//

import Foundation
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

/// The result of one authentication attempt.
nonisolated enum ViewerAuthOutcome: Equatable, Sendable {
    case success
    /// No usable authentication on this device (no biometry and no passcode policy available).
    case unavailable
    /// The device has no passcode set.
    case noPasscode
    case cancelled
    case lockout
    case failed
    /// The answer arrived after the app had locked again (it is ignored).
    case stale
}

/// The test-only boundary: the app uses `DeviceOwnerAuthenticator`; tests inject outcomes.
nonisolated protocol ViewerAuthenticating: Sendable {
    func authenticate(reason: String) async -> ViewerAuthOutcome
}

/// Face ID, Touch ID or the device passcode (LocalAuthentication's device-owner policy).
nonisolated struct DeviceOwnerAuthenticator: ViewerAuthenticating {
    func authenticate(reason: String) async -> ViewerAuthOutcome {
        #if canImport(LocalAuthentication)
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return Self.map(error) }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .success : .failed
        } catch {
            return Self.map(error as NSError)
        }
        #else
        return .unavailable
        #endif
    }

    /// Every error is a non-success outcome; none of them unlocks.
    static func map(_ error: NSError?) -> ViewerAuthOutcome {
        #if canImport(LocalAuthentication)
        guard let error, error.domain == LAErrorDomain else { return .unavailable }
        switch LAError.Code(rawValue: error.code) {
        case .passcodeNotSet: return .noPasscode
        case .userCancel, .appCancel, .systemCancel, .userFallback: return .cancelled
        case .biometryLockout: return .lockout
        case .biometryNotAvailable, .biometryNotEnrolled: return .unavailable
        default: return .failed
        }
        #else
        return .unavailable
        #endif
    }
}

/// The single access decision. Every screen, import, preview and late callback asks `mayShowProtected`.
@MainActor
@Observable
final class ViewerAccessGate {
    static let lockKey = "kalsmritikosh.viewer.lockOnLeave"

    private(set) var locked: Bool
    private(set) var lockEnabled: Bool
    private(set) var lastOutcome: ViewerAuthOutcome?
    private(set) var unlocking = false
    /// Bumped on every lock: an authentication answer from an earlier generation is stale and ignored.
    private(set) var generation = 0
    private let authenticator: any ViewerAuthenticating
    private let defaults: UserDefaults

    /// `protectedAtStart`: this device holds archive material that would open by itself (a saved folder and key).
    init(authenticator: any ViewerAuthenticating = DeviceOwnerAuthenticator(), defaults: UserDefaults = .standard,
         protectedAtStart: Bool) {
        self.authenticator = authenticator
        self.defaults = defaults
        let enabled = defaults.object(forKey: Self.lockKey) as? Bool ?? true
        lockEnabled = enabled
        // Protected before the first presentation (cold start, restoration, deep links).
        locked = enabled && protectedAtStart
    }

    /// May archive or snapshot contents be presented (visually or to accessibility) right now?
    var mayShowProtected: Bool { !locked }

    /// The app left the foreground (or a scene went inactive with locking on): lock and invalidate pending answers.
    /// `protectedNow`: archive or snapshot material is on this device or open (nothing to protect otherwise).
    func lock(protectedNow: Bool = true) {
        generation += 1
        unlocking = false
        if lockEnabled && protectedNow { locked = true }
    }

    /// Ask for authentication once. Only `.success` for the current generation unlocks.
    @discardableResult
    func unlock(reason: String) async -> ViewerAuthOutcome {
        guard locked else { return .success }
        guard !unlocking else { return .stale }   // one prompt at a time: the sheet's own lifecycle never re-prompts
        unlocking = true
        let asked = generation
        let outcome = await authenticator.authenticate(reason: reason)
        guard asked == generation else { return .stale }   // locked again meanwhile: the answer is ignored
        unlocking = false
        lastOutcome = outcome
        if outcome == .success { locked = false }
        return outcome
    }

    /// The alternate route when device authentication is unavailable: the archive owner proved themselves independently
    /// (the caller re-opened the archive with its own sync passphrase and the same store ID). Never called otherwise.
    func unlockWithOwnerProof() {
        generation += 1
        unlocking = false
        lastOutcome = .success
        locked = false
    }

    /// Nothing protected remains (no saved archive; the open snapshot was closed and discarded): there is nothing to
    /// unlock. The caller checks that; it never applies while an archive is saved on this device.
    func releaseNothingProtected() {
        generation += 1
        unlocking = false
        locked = false
    }

    /// Turn locking on or off. Turning it off is refused while locked (a locked session cannot weaken the lock).
    @discardableResult
    func setLockEnabled(_ on: Bool) -> Bool {
        if !on && locked { return false }
        lockEnabled = on
        defaults.set(on, forKey: Self.lockKey)
        return true
    }
}
