//
//  WCCompatibilityFixture.swift
//  KalsmritikoshTests
//
//  CS1 (owner instructions 2026-12-10, Deep Engineering §1) — the ENGLISH
//  COMPATIBILITY FIXTURE for the Work Center's per-job workflows: a canonical,
//  order-stable serialization of every generated job definition exactly as the
//  app resolved it before stable IDs were introduced (pin 1db4bcef). Captured
//  once from the running code by `WCCompatibilityFixtureCaptureTests` and
//  checked in under docs/owner-instructions-2026-12-10/data/, so the explicit
//  definitions can be proven to reproduce today's English behaviour.
//

import Foundation
import Testing
@testable import Kalsmritikosh

/// Canonical English shape of one generated job workflow (display strings
/// included, because the fixture records what an English user saw).
nonisolated struct WCFixtureJob: Codable, Equatable {
    struct Field: Codable, Equatable {
        let key: String
        let label: String
        let kind: String
        let help: String
        let placeholder: String
        let required: Bool
        let options: [String]
        let mustEqual: String?
    }
    struct Gate: Codable, Equatable {
        /// "operationConfirmed" | "fieldPresent" | "fieldEquals"
        let rule: String
        let seq: Int
        let key: String?
        let value: String?
        let reason: String
    }
    struct Operation: Codable, Equatable {
        let seq: Int
        let key: String
        let title: String
        let hint: String
        let postsDocType: String?
        let launchesSurface: String?
        let fields: [Field]
        let gates: [Gate]
    }
    let jobID: String
    let persona: String
    let defID: String
    let name: String
    let definitionPersona: String
    let purpose: String
    /// How the definition was produced: "authored" | "documentation" | "capability".
    let source: String
    /// The JobDocumentation row the UI joined by (persona label, job title), or nil.
    let documentationIDByTitle: String?
    let operations: [Operation]

    static func gate(_ g: WCGate) -> Gate {
        switch g.rule {
        case .operationConfirmed(let seq):
            return Gate(rule: "operationConfirmed", seq: seq, key: nil, value: nil, reason: g.reason)
        case .fieldPresent(let seq, let key):
            return Gate(rule: "fieldPresent", seq: seq, key: key, value: nil, reason: g.reason)
        case .fieldEquals(let seq, let key, let value):
            return Gate(rule: "fieldEquals", seq: seq, key: key, value: value, reason: g.reason)
        }
    }
}

nonisolated enum WCFixtureIO {
    static func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }
    static var baselineURL: URL {
        repoRoot().appendingPathComponent("docs/owner-instructions-2026-12-10/data/wc-job-workflows-en-baseline-1db4bcef.json")
    }
    static func encode(_ jobs: [WCFixtureJob]) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try enc.encode(jobs)
    }
    static func loadBaseline() throws -> [WCFixtureJob] {
        try JSONDecoder().decode([WCFixtureJob].self, from: Data(contentsOf: baselineURL))
    }

    /// Application label per persona application id (what Professional Jobs shows).
    static let personaLabels: [String: String] = {
        let apps = [InvestigatorPersonaPackage.application, ResearcherPersonaPackage.application,
                    JournalistPersonaPackage.application, IndividualPersonaPackage.application,
                    LawyerPersonaPackage.application, SIUPersonaPackage.application,
                    ForensicAccountantPersonaPackage.application, CompliancePersonaPackage.application,
                    GenealogistPersonaPackage.application, ContentCreatorPersonaPackage.application]
        return Dictionary(uniqueKeysWithValues: apps.map { ($0.id.rawValue, $0.label) })
    }()
}
