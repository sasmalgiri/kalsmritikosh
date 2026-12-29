//
//  SharedTestHelpers.swift
//  KalsmritikoshTests
//
//  Helpers used by tests on the Mac and on the iOS simulator (2026-12-29: moved out of files that are Mac-only because they
//  render with AppKit).
//

import Foundation
@testable import Kalsmritikosh

extension CaseMapWorkspaceModel {
    /// Tests that exercise the hand layout open the case on the Overview (the Story is the default since map story P6),
    /// without a Back step.
    func startOnOverview() {
        var m = memory
        m.view = CaseMapViewKind.overview.rawValue
        memory = m
        syncStory()
    }
}

/// Forgets what the app remembers about a test case (its persona and its workspace memory).
enum TestCaseMemory {
    @MainActor static func forget(_ caseID: UUID) {
        var map = AppDefaults.store.dictionary(forKey: "kalsmritikosh.matterPersona") as? [String: String] ?? [:]
        map[caseID.uuidString] = nil
        AppDefaults.store.set(map, forKey: "kalsmritikosh.matterPersona")
        CaseWorkspaceStore.forget(caseID: caseID, defaults: AppDefaults.store)
    }
}
