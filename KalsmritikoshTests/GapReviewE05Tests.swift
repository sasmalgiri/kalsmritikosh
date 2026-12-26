//
//  GapReviewE05Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E05 — "Next action" opens the precise record. Among 25 requests with similar titles, one activation
//  selects the right request and its missing item, with the first control to use; several overdue requests open as a filtered
//  list with the reason for the order; a step resolved elsewhere says so and offers the next unresolved one; Back returns to
//  where the person was, the map's place kept; one compact action stays visible at every workspace size.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Gap review E05 — Next action opens the precise record")
struct GapReviewE05Tests {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static func source(_ path: String) -> String {
        (try? String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let months = ["January", "February", "March", "April"]

    /// 25 requests titled almost alike ("Bank statements — account 1201" … "1225"), each expecting four monthly statements,
    /// all but March received. `overdue` lists the request numbers past their due date (due `days` before now).
    static func requests(caseID: UUID, overdue: [Int: Double]) -> [EvidenceRequestFile] {
        (1...25).map { n in
            let rid = UUID()
            let due = overdue[n].map { now.addingTimeInterval(-$0 * 86_400) } ?? now.addingTimeInterval(30 * 86_400)
            let r = EvidenceRequest(id: rid, caseID: caseID, hypothesisID: nil, description: "Bank statements — account \(1200 + n)",
                                    status: .open, revision: 1, actor: "Ada", createdAt: now, updatedAt: now, custodian: "Accounts", dueAt: due)
            let items = months.enumerated().map { i, m in
                EvidenceRequestItem(id: UUID(), requestID: rid, ordinal: i, label: "Bank statement — \(m) 2026", periodStart: nil, periodEnd: nil)
            }
            let receipts = items.filter { !$0.label.contains("March") }.map { item in
                EvidenceRequestReceipt(id: UUID(), requestID: rid, itemID: item.id, sourceVersionID: UUID(), knowledgeObjectID: nil,
                                       contentHash: nil, duplicateOf: nil, origin: .manual, note: nil, linkedBy: "Ada", linkedAt: now,
                                       withdrawnBy: nil, withdrawnAt: nil, withdrawnReason: nil)
            }
            return EvidenceRequestFile(request: r, items: items, receipts: receipts, events: [])
        }
    }

    static func defaults() -> UserDefaults {
        let name = "GapReviewE05-\(UUID().uuidString)"
        return UserDefaults(suiteName: name) ?? .standard
    }

    @Test("25 similar requests, one overdue: one activation selects that request and its missing March statement, the first control focused")
    func preciseRequest() async throws {
        let f = try await CaseFileTests.fixture()
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let files = Self.requests(caseID: f.caseID, overdue: [17: 3])
        let target = files[16]
        let march = try #require(target.items.first { $0.label.contains("March") })
        let steps = CaseNextSteps.compute(snap, evidenceRequests: files, now: Self.now)
        let step = try #require(steps.first { $0.id.hasPrefix("request-overdue-") })
        #expect(step.target == .request(id: target.id, item: march.id), "the step does not carry the request and its missing item")
        #expect(step.headline == "Review the missing Bank statement — March 2026")
        #expect(step.text.contains("account 1217"), "the reason underneath names the request")

        let model = CaseFileModel(caseID: f.caseID, workspaceID: f.workspaceID, defaults: Self.defaults())
        model.snapshot = snap
        model.requests = files
        model.tab = .overview
        CaseGlanceSection.follow(step, model: model)
        #expect(model.tab == .evidence)
        #expect(model.workspace.state.selectedRequestID == target.id, "a different request (of 25 alike) was selected")
        #expect(model.nextFocus == .request(id: target.id, item: march.id), "the missing item was not focused")
        #expect(model.scrollTarget == CaseNextTarget.anchor(target.id))
        #expect(model.nextOpened?.step.id == step.id)
        // Back returns to the same context.
        model.returnFromNext()
        #expect(model.tab == .overview && model.nextOpened == nil && model.nextFocus == nil)
    }

    @Test("Several overdue requests: a filtered list, ordered by how long overdue, with the reason for the order")
    func overdueList() async throws {
        let f = try await CaseFileTests.fixture()
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let files = Self.requests(caseID: f.caseID, overdue: [4: 2, 9: 10, 21: 5])
        let steps = CaseNextSteps.compute(snap, evidenceRequests: files, now: Self.now)
        let step = try #require(steps.first { $0.id == "requests-overdue" })
        #expect(!steps.contains { $0.id.hasPrefix("request-overdue-") }, "one step per overdue request instead of one list")
        #expect(step.target == .requests([files[8].id, files[20].id, files[3].id]), "not ordered by the earliest due date")
        #expect(step.orderReason?.isEmpty == false)
        let model = CaseFileModel(caseID: f.caseID, workspaceID: f.workspaceID, defaults: Self.defaults())
        model.snapshot = snap; model.requests = files
        CaseGlanceSection.follow(step, model: model)
        #expect(model.tab == .evidence)
        #expect(model.requestFilter?.ids == [files[8].id, files[20].id, files[3].id])
        #expect(model.requestFilter?.reason == step.orderReason)
        #expect(model.visibleRequests.map(\.id) == [files[8].id, files[20].id, files[3].id])
        #expect(model.workspace.state.selectedRequestID == files[8].id, "the first in the list is not opened")
    }

    @Test("Resolved elsewhere: the step is gone from the fresh read — said so, and the next unresolved item offered")
    func resolvedElsewhere() async throws {
        let f = try await CaseFileTests.fixture()
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let files = Self.requests(caseID: f.caseID, overdue: [17: 3])
        let step = try #require(CaseNextSteps.compute(snap, evidenceRequests: files, now: Self.now).first { $0.id.hasPrefix("request-overdue-") })
        // Another window recorded the request fulfilled: the fresh read has no such step.
        let fresh = CaseNextSteps.compute(snap, evidenceRequests: [], now: Self.now)
        let outcome = CaseNextNavigator.check(step, fresh: fresh)
        guard case .resolved(let next) = outcome else { Issue.record("not reported as resolved elsewhere"); return }
        #expect(next?.id == fresh.first?.id)
        #expect(CaseNextNavigator.resolvedNotice(step).contains("Bank statement — March 2026") || CaseNextNavigator.resolvedNotice(step).contains("account 1217"))
        #expect(CaseNextNavigator.check(step, fresh: CaseNextSteps.compute(snap, evidenceRequests: files, now: Self.now)) == .open(step))
        // After acting, the next unresolved item is offered (never the one just opened).
        let model = CaseFileModel(caseID: f.caseID, workspaceID: f.workspaceID, defaults: Self.defaults())
        model.snapshot = snap; model.requests = files
        CaseGlanceSection.follow(step, model: model)
        #expect(model.nextUnresolved(now: Self.now).map(\.id) != step.id)
    }

    @Test("From the map: the map's place is kept, and Back returns to the map with it")
    func mapPositionKept() async throws {
        let f = try await CaseFileTests.fixture()
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let files = Self.requests(caseID: f.caseID, overdue: [17: 3])
        let step = try #require(CaseNextSteps.compute(snap, evidenceRequests: files, now: Self.now).first { $0.id.hasPrefix("request-overdue-") })
        let model = CaseFileModel(caseID: f.caseID, workspaceID: f.workspaceID, defaults: Self.defaults())
        model.snapshot = snap; model.requests = files
        var memory = CaseMapWorkspaceMemory()
        memory.view = "evidence"; memory.selectedNode = nil; memory.viewports = ["evidence": CaseMapViewport(scale: 1.5, originX: 120, originY: 40)]
        model.workspace.state.map = memory
        model.tab = .plan
        CaseNextNavigator.followFromMap(step, model: model)
        #expect(model.workspace.state.map?.showsSections == true && model.tab == .evidence)
        model.returnFromNext()
        #expect(model.workspace.state.map?.showsSections != true, "Back did not return to the map")
        #expect(model.workspace.state.map?.viewports == memory.viewports && model.workspace.state.map?.view == "evidence")
        #expect(model.tab == .plan)
    }

    @Test("One compact action stays visible at every workspace size (also below 900 pt, where Case details folds); keyboard and VoiceOver reach it")
    func compactActionEverySize() {
        let map = Self.source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        // The folded row holds the compact action; the full header holds it too.
        #expect(map.contains("if compactChrome {\n                compactNextAction(compact: true)"), "the folded header has no next action")
        #expect(map.contains("fullHeaderDetails") && map.components(separatedBy: "compactNextAction").count >= 4)
        let bar = Self.source("Kalsmritikosh/UI/CaseNextActionViews.swift")
        #expect(bar.contains("case.map.nextAction"))
        #expect(bar.contains("accessibilityLabel") && bar.contains("keyboardShortcut"))
        #expect(bar.contains("returnFromNext") && bar.contains("nextUnresolved"))
    }
}
