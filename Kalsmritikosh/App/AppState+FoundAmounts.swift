//
//  AppState+FoundAmounts.swift
//  Kalsmritikosh
//
//  Make it easy A2 (owner 2026-12-06) — the amounts already found in a case's documents (the AI's checked money records and
//  the app's own rules), not yet in the case's Money records. Any case of any type: only what the documents say.
//

import Foundation
import os

extension AppState {
    func caseFoundAmounts(caseID: UUID, existing: [CaseMoneyRecord]) async -> [CaseFoundAmount] {
        guard let db = database else { return [] }
        do {
            guard let record = try await InvestigationCaseRepository(database: db).fetch(caseID: caseID) else { return [] }
            let facts = await studioCaseFacts(StudioCaseChoice(id: caseID, workspaceID: record.caseHeader.workspaceID, title: record.caseHeader.title), includePrivileged: false)
            let docs = facts?.documents ?? []
            var versionOf: [UUID: UUID] = [:], names: [UUID: String] = [:], versionNames: [UUID: String] = [:]
            for d in docs {
                if let v = d.sourceVersionID { versionOf[d.objectID] = v; versionNames[v] = d.name }
                names[d.objectID] = d.name
            }
            let ai = CaseFoundAmounts.fromAI(await caseAIRecords(caseID: caseID), versionOf: versionOf, names: names)
            let rules = CaseFoundAmounts.fromRules(facts?.amounts ?? [], names: names, versionNames: versionNames)
            return CaseFoundAmounts.offered(ai: ai, rules: rules, existing: existing)
        } catch {
            KalsmritikoshLog.app.error("Found amounts unreadable: \(String(describing: error), privacy: .public)")
            return []
        }
    }
}
