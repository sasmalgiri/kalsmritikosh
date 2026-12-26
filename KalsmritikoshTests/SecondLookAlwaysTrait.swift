//
//  SecondLookAlwaysTrait.swift
//  KalsmritikoshTests
//
//  Owner decision 2026-12-05 — the second look runs by plan (SecondLookPolicy). Tests that exercise the second look itself
//  run with it on for every answer (as Highest Precision does) through this trait.
//

import Testing
@testable import Kalsmritikosh

nonisolated struct SecondLookAlwaysTrait: TestTrait, TestScoping {
    @concurrent func provideScope(for test: Test, testCase: Test.Case?, performing function: @concurrent @Sendable () async throws -> Void) async throws {
        try await SecondLookPolicy.$override.withValue(.always) { try await function() }
    }
}

nonisolated extension Trait where Self == SecondLookAlwaysTrait {
    /// The second look on every answer for this test.
    static var secondLookAlways: Self { Self() }
}
