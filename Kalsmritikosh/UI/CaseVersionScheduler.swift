//
//  CaseVersionScheduler.swift
//  Kalsmritikosh
//
//  Map history (owner 2026-12-10: "if we dont presearve all the versions like git we cant track what whappen"). Every change
//  to a case is a version — but a drag is many writes, so writes are coalesced: one version per burst, recorded after the
//  changes have been quiet for `quiet` (45 seconds), or at once when the map closes, another case opens, the screen locks or
//  the app goes to the background. A burst that changed nothing records nothing (CaseHistoryService.recordAutomaticIfChanged
//  compares the case's records and the layout log with its newest version). After a write the audit chain is also asked to
//  seal soon (five seconds, debounced) instead of at its ten-minute pass.
//

import AppKit
import Foundation
import os

@MainActor
final class CaseVersionScheduler {
    static let shared = CaseVersionScheduler()

    /// How long a case must be quiet before its burst becomes a version.
    var quiet: Duration = .seconds(45)
    private var pending: [UUID: Task<Void, Never>] = [:]
    private var recorders: [UUID: @Sendable () async -> Void] = [:]
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        for name in [NSApplication.didResignActiveNotification, NSApplication.willTerminateNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in await CaseVersionScheduler.shared.flushAll() }
            })
        }
    }

    /// A case was written to: (re)start its quiet period; `record` makes the version when it ends.
    func note(_ caseID: UUID, record: @escaping @Sendable () async -> Void) {
        recorders[caseID] = record
        pending[caseID]?.cancel()
        let wait = quiet
        pending[caseID] = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: wait) } catch { return }   // a newer write restarted the quiet period
            await self?.fire(caseID)
        }
    }

    /// The case's burst ends now (the map closed, another case opened, the screen locked).
    func flush(_ caseID: UUID) async {
        guard recorders[caseID] != nil else { return }
        pending[caseID]?.cancel()
        await fire(caseID)
    }

    /// Every case's burst ends now (the app went to the background or is quitting).
    func flushAll() async {
        for id in Array(recorders.keys) { await flush(id) }
    }

    /// Whether a burst is waiting for its quiet period (tests).
    func isPending(_ caseID: UUID) -> Bool { recorders[caseID] != nil }

    private func fire(_ caseID: UUID) async {
        pending[caseID] = nil
        guard let record = recorders.removeValue(forKey: caseID) else { return }
        await record()
    }

    /// The app's own wiring: after a write to `caseID`, a version when the burst ends (through the live map and history
    /// services) and a seal soon. Nothing when the library is not open.
    func noteChange(_ app: AppState, caseID: UUID, actor: String) {
        if let chain = app.auditChain { Task { await chain.sealSoon() } }
        guard let db = app.database, let map = CaseMapServiceFactory.map(app) else { return }
        let history = CaseHistoryService(database: db, map: map)
        let chain = app.auditChain
        note(caseID) {
            if await history.recordAutomaticIfChanged(caseID: caseID, actor: actor) != nil { await chain?.sealSoon() }
        }
    }
}
