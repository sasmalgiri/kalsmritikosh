//
//  AppState+CaseDocuments.swift
//  Kalsmritikosh
//
//  Ease fixes B (AI-off assessment 2026-11-15, friction point 5) — the case screen's "Add documents…" (files straight
//  into the case through the intake contracts: CaseDocumentAdder) and "Mark privileged…" (the protection register
//  through SensitiveScopeMutationService, so the export re-checks apply). Errors are logged and returned as plain words.
//

import Foundation
import os

extension AppState {
    /// "Add documents…" — read `urls` into the archive, add them to the case's workspace and include them in the case, in
    /// one step. Returns the receipt, or why nothing could be done.
    func addDocumentsToCase(caseID: UUID, urls: [URL], actor: String) async -> Result<CaseDocumentsAddReceipt, CaseDocumentsAddFailure> {
        guard !urls.isEmpty else { return .failure(.init(reason: "No file was chosen; nothing was added.")) }
        guard let db = database, let ingest, let cases = investigationCases, let intake = investigationWorkspaceIntake,
              let coordinator = workspaceSourceCoordinator else {
            return .failure(.init(reason: "The ledger isn't ready yet; nothing was added."))
        }
        guard PurchaseCenter.shared.allowPaidAction("add documents", importing: true) else {
            return .failure(.init(reason: PaidUse.refusal("add documents", importing: true)?.reason ?? "Adding documents needs a subscription."))
        }
        // R6 (owner 2026-12-06): folders are welcome — each one's files (hidden files and packages' insides skipped) are
        // added; the chosen items keep their access open for the whole add.
        let scoped = urls.map { ($0, $0.startAccessingSecurityScopedResource()) }
        defer { for (u, s) in scoped where s { u.stopAccessingSecurityScopedResource() } }
        let urls = Self.expandingFolders(urls)
        guard !urls.isEmpty else { return .failure(.init(reason: "The chosen folders hold no files; nothing was added.")) }
        // A8 (owner 2026-12-06): the import's AI question is asked once here too, as for any import (no question when AI is
        // not set up). The answer covers this add only, including its parallel readers (a task-local grant).
        if ImportAIPermission.scope == nil {
            let grant = await ImportAIConsent.decide(for: urls)
            return await ImportAIPermission.$scope.withValue(grant) { await addDocumentsToCase(caseID: caseID, urls: urls, actor: actor) }
        }
        let activity = beginProcess("Adding \(urls.count) file(s) to the case…", total: urls.count)
        defer { finishProcess(activity) }
        let adder = CaseDocumentAdder(database: db, cases: cases, intake: intake, coordinator: coordinator, runs: ingestRuns ?? IngestRunRepository(database: db))
        do {
            let receipt = try await adder.add(caseID: caseID, urls: urls, actor: actor, at: Date()) { url in
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let r = try await ingest.ingest(fileAt: url, intent: .fullAvailable)
                return (r.fileRecord.id, r.sourceVersionID, r.intakeOutcome)
            }
            if let run = receipt.runID { await afterIntakeBatch(run: run) }   // IN-06 / IN-05 — text digests, trusted-source policies
            await runPostIngestChecksSinceLast()
            // Owner decision 5 (map story, 2026-12-09) — the deterministic "Draw the story" pass after documents are added.
            CaseMapRulesPass.shared.request(caseID: caseID, after: "after documents were added")
            return .success(receipt)
        } catch {
            KalsmritikoshLog.app.error("Add documents to the case failed: \(error.localizedDescription, privacy: .public)")
            return .failure(.init(reason: "The documents could not be added to the case: \(error.localizedDescription)"))
        }
    }

    /// Format coverage D2 / D8 (2026-12-21) — "Read again in …" on a scan reading or recording transcript to check: the
    /// language is confirmed for the source (E08), then the same original is read again on this Mac with that language
    /// first (then the case's), scans and photos by Vision, recordings by transcription. The original and the earlier
    /// reading are kept; the new reading becomes a new draft. Returns why not, or nil.
    func readAgain(sourceVersionID: UUID, inLanguage language: String, caseID: UUID) async -> String? {
        guard let ingest, let db = database else { return String(localized: "The app isn't ready yet; nothing was read again.", bundle: L10n.bundle) }
        EvidenceLanguageStore.confirm(language, for: sourceVersionID)
        let languages = [language] + (await CaseDocumentAdder.readingLanguages(database: db, caseID: caseID))
        do {
            try await ReadingLanguages.reading(in: languages) {
                _ = try await ingest.ensureUpgrade(sourceVersionID: sourceVersionID, goal: .evidenceReady, execution: .foreground)
                _ = try await ingest.reprocess(sourceVersionID: sourceVersionID, force: true)
            }
            return nil
        } catch {
            KalsmritikoshLog.app.error("Read again in a language failed: \(error.localizedDescription, privacy: .public)")
            return String(localized: "Could not read it again: \(error.localizedDescription). The original and the reading shown are kept.", bundle: L10n.bundle)
        }
    }

    /// The files to read: each chosen file, and every regular file inside each chosen folder (recursively; hidden files and
    /// the insides of packages skipped), in a stable order.
    nonisolated static func expandingFolders(_ urls: [URL]) -> [URL] {
        var out: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue { out.append(url); continue }
            guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                                         options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            var found: [URL] = []
            for case let f as URL in e where (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { found.append(f) }
            out += found.sorted { $0.path < $1.path }
        }
        return out
    }

    /// "Mark privileged…" — the document's exact version is marked privileged in the protection register with the reason
    /// (its history kept), and the case log records it. Returns why not, or nil.
    func markDocumentPrivileged(caseID: UUID, sourceVersionID: UUID, documentName: String, reason: String, actor: String) async -> String? {
        guard let svc = mutationService, let caseFiles else { return "The ledger isn't ready yet; nothing was marked." }
        do {
            try await svc.markPrivileged(sourceVersionID: sourceVersionID, reason: reason, actor: actor, at: Date())
        } catch {
            KalsmritikoshLog.app.error("Mark privileged failed: \(error.localizedDescription, privacy: .public)")
            return error.localizedDescription
        }
        do {
            try await caseFiles.file.logAction(caseID: caseID, action: "documentMarkedPrivileged",
                                               detail: "\(documentName) — \(reason.trimmingCharacters(in: .whitespacesAndNewlines))", actor: actor)
        } catch {
            // The mark stands (it is in the register); only the case log line is missing, and that is said.
            KalsmritikoshLog.app.error("Mark privileged: the case log line was not written: \(error.localizedDescription, privacy: .public)")
            return "The document is marked privileged, but the case log could not record it: \(error.localizedDescription)"
        }
        return nil
    }

    /// The versions among `versions` that are privileged now (version, file, record or review code — CaseProtectionNow).
    func privilegedVersions(_ versions: Set<UUID>) async -> Set<UUID> {
        guard let db = database, !versions.isEmpty else { return [] }
        do {
            return try await db.withSavepoint("priv_now_\(UUID().uuidString.prefix(8))") { db in
                var out = Set<UUID>()
                for v in versions where try CaseProtectionNow.versionPrivileged(db, v) { out.insert(v) }
                return out
            }
        } catch {
            KalsmritikoshLog.app.error("Privilege read failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }
}

/// Why "Add documents…" did nothing.
struct CaseDocumentsAddFailure: Error, Equatable {
    let reason: String
}
