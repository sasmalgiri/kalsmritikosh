//
//  Scale5000Tests.swift
//  KalsmritikoshTests
//
//  Love programme L7 (owner 2026-12-06: "it holds up at size") — a measured run: 5,000 documents of five everyday shapes
//  (emails, memos, invoices, bank statement pages, interview notes) are added to one case through the real "Add documents…"
//  path, then the case is opened, its report written and a question asked inside it. Times and the peak memory footprint
//  are printed as SCALE5000 lines (recorded in docs/evidence/SCALE_5000.md). It is a measurement, not a regular test: it is
//  switched on only when `Scale5000.requested` is set to true for a run, and never on hosted CI.
//

import Foundation
import Testing
@testable import Kalsmritikosh

enum Scale5000 {
    /// Set to true for a measured run; committed false so ordinary test runs and CI skip it.
    static let requested = false
    static let documents = 5_000
}

@Suite("L7 scale run — 5,000 documents in one case", .serialized)
struct Scale5000Tests {

    /// Five document shapes with varied people, organisations, amounts and dates (deterministic, so runs compare).
    static func document(_ i: Int) -> (name: String, text: String) {
        let people = ["Asha Rao", "Daniel Okafor", "Mei Chen", "Lucas Moreau", "Priya Nair", "Tomás Silva", "Hannah Weber", "Omar Haddad"]
        let orgs = ["Northside Roofing Ltd", "Harbour Supplies Ltd", "Kestrova Logistics", "Bluewater Marine", "Ardmore Services"]
        let p = people[i % people.count], q = people[(i * 7 + 3) % people.count], o = orgs[i % orgs.count]
        let day = 1 + i % 28, month = 1 + (i / 28) % 12, amount = 500 + (i * 37) % 9_500
        let date = String(format: "2026-%02d-%02d", month, day)
        switch i % 5 {
        case 0:
            return ("email-\(i).txt", "From: \(p)\nTo: \(q)\nDate: \(date)\nSubject: Invoice \(i) for \(o)\n\nHi \(q.split(separator: " ")[0]),\nplease approve invoice INV-\(i) from \(o) for USD \(amount). It is due on \(date).\nThanks, \(p)")
        case 1:
            return ("memo-\(i).txt", "MEMO \(date)\n\(p) met \(q) about the \(o) contract. They agreed a payment of USD \(amount) under reference REF-\(i). Follow-up due in two weeks.")
        case 2:
            return ("invoice-\(i).txt", "INVOICE INV-\(i)\nIssued by \(o) on \(date)\nBill to: Harbour Supplies Ltd\nServices: maintenance\nTotal due: USD \(amount)")
        case 3:
            return ("statement-\(i).txt", "Date        Description                     Reference      Debit        Credit\n\(date)  Payment to \(o)      INV-\(i)       \(amount).00\n\(date)  Refund from \(o)                      \(amount / 10).00")
        default:
            return ("interview-\(i).txt", "Interview notes, \(date). Present: \(p) (interviewer), \(q).\n\(q) said that \(o) was paid USD \(amount) and that the approval came from \(p).")
        }
    }

    @Test(.enabled(if: Scale5000.requested && ProcessInfo.processInfo.environment["KALS_HOSTED_CI"] == nil),
          .timeLimit(.minutes(120)))
    func fiveThousandDocuments() async throws {
        let n = Scale5000.documents
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("scale5000-\(UUID().uuidString)", isDirectory: true)
        let folder = temp.appendingPathComponent("documents", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        for i in 0..<n {
            let d = Self.document(i)
            try d.text.write(to: folder.appendingPathComponent(d.name), atomically: false, encoding: .utf8)
        }
        let state = await AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("scale.sqlite"))
        guard case .ready = await state.phase, let db = await state.database, let cases = await state.investigationCases,
              let files = await state.caseFiles else {
            Issue.record("AppState did not boot"); await state.shutdown(); return
        }
        var peak = ProcessFootprint.bytes()
        let sampler = Task.detached {
            var high: UInt64 = 0
            while !Task.isCancelled { high = max(high, ProcessFootprint.bytes()); try? await Task.sleep(for: .seconds(2)) }
            return high
        }
        let now = Date(), ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);",
                          [.uuid(ws), .text("Scale"), .real(now.timeIntervalSince1970), .real(now.timeIntervalSince1970)])
        let c = try await cases.createCase(workspaceID: ws, title: "Scale run", actor: "Ada", at: now)

        let clock = ContinuousClock()
        let t0 = clock.now
        let added = await state.addDocumentsToCase(caseID: c.id, urls: [folder], actor: "Ada")
        let importTime = clock.now - t0
        guard case .success(let receipt) = added else { Issue.record("Add documents failed: \(added)"); await state.shutdown(); return }

        let t1 = clock.now
        let snapshot = try await files.snapshot(caseID: c.id, custody: [])
        let openTime = clock.now - t1
        let t2 = clock.now
        let report = snapshot.map { CaseFileDocuments.caseFileReport($0, by: "Ada") } ?? ""
        let reportTime = clock.now - t2
        let t3 = clock.now
        let answer = await state.answerInCase(AskCaseScope(caseID: c.id, workspaceID: ws, title: "Scale run"),
                                              question: "Which payments were made to Northside Roofing Ltd under INV-2500?")
        let askTime = clock.now - t3
        sampler.cancel()
        peak = max(peak, await sampler.value)

        func s(_ d: Duration) -> String { String(format: "%.1f s", Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18) }
        let docs = try await db.query("SELECT COUNT(*) FROM investigation_case_sources WHERE upper(case_id) = upper(?) AND in_scope = 1;", [.uuid(c.id)]).first?.int(0) ?? 0
        print("SCALE5000 documents=\(n) inScope=\(docs) added=\(receipt.added.count) notRead=\(receipt.notRead.count) notTakenIn=\(receipt.notTakenIn.count)")
        print("SCALE5000 import=\(s(importTime)) perDocument=\(String(format: "%.0f ms", (Double(importTime.components.seconds) * 1000) / Double(max(n, 1))))")
        print("SCALE5000 openCase=\(s(openTime)) report=\(s(reportTime)) reportChars=\(report.count) ask=\(s(askTime)) answerCitations=\(answer.citations.count)")
        print("SCALE5000 peakFootprint=\(peak / 1_048_576) MiB hardware=\(ProcessInfo.processInfo.processorCount) cores, \(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB")
        #expect(docs == n, "every document is in the case")
        await state.shutdown()
    }
}
