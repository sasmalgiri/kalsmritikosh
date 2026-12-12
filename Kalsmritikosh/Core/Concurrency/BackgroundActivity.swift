//
//  BackgroundActivity.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — every background process shows its status at the front of the app. Work that runs in an
//  actor or a detached task (the case picture, the AI suggestions, the second AI check, AI page reading) reports here,
//  from any thread; the app forwards each event to its activity list (AppState.activeProcesses, shown by the live panel
//  at the bottom of the sidebar and the Live dashboard). With no handler installed (tests, tools) nothing happens.
//

import Foundation
import os

public nonisolated enum BackgroundActivity {
    public enum Event: Sendable, Equatable {
        case begin(id: UUID, title: String, total: Int?)
        case update(id: UUID, done: Int, total: Int?)
        case finish(id: UUID)
    }
    public typealias Handler = @Sendable (Event) -> Void

    private static let handler = OSAllocatedUnfairLock<Handler?>(initialState: nil)

    /// The app's forwarder (AppState, at launch). nil removes it.
    public static func install(_ h: Handler?) { handler.withLock { $0 = h } }

    @discardableResult
    public static func begin(_ title: String, total: Int? = nil) -> UUID {
        let id = UUID()
        send(.begin(id: id, title: title, total: total))
        return id
    }
    public static func update(_ id: UUID, done: Int, total: Int? = nil) { send(.update(id: id, done: done, total: total)) }
    public static func finish(_ id: UUID) { send(.finish(id: id)) }

    /// Run `body` as one listed process: begun before, finished after (also when it throws or is cancelled).
    public static func run<T: Sendable>(_ title: String, total: Int? = nil, _ body: (UUID) async throws -> T) async rethrows -> T {
        let id = begin(title, total: total)
        defer { finish(id) }
        return try await body(id)
    }

    private static func send(_ e: Event) { handler.withLock { $0 }?(e) }
}
