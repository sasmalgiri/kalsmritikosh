//
//  StudioStorage.swift
//  Kalsmritikosh
//
//  Final brief §3.1 — every studio's drafts live in the encrypted ledger (StudioRecordRepository),
//  not in app preferences. One helper per studio screen:
//    • first open: the old preference store is kept byte for byte in the ledger, then imported once,
//      record by record, every element with a recorded outcome (conflicts quarantined, never
//      skipped); the preference copy is cleared only when every element is accounted for, the kept
//      copy matches its digest and every imported record reads back intact;
//    • edits save in order (one chain per screen), so a slower earlier write can never land after a
//      later one; a failed write is shown, not swallowed;
//    • removing a draft retracts it — the record and its history stay;
//    • "Fill from case" binds the draft to that case; a draft bound to another case is refused;
//    • an export is recorded (text + SHA-256 + revision) only after the file was written.
//  Nothing is ever written back to UserDefaults.
//

import Foundation
import os

/// A studio model the ledger can hold.
public protocol StudioPersisted: Codable, Identifiable where ID == UUID {
    var title: String { get }
    var updatedAt: Date { get }
    var completionFraction: Double { get }
}

/// Review R2: what one export is — rendered and sealed ONCE, from one frozen revision. The same bytes
/// go to the file (or clipboard / printer) and into the ledger's export record.
struct StudioExportPackage: Sendable, Equatable {
    let recordID: UUID
    let revision: Int
    let payloadSHA256: String
    let approved: Bool
    let text: String
    /// K5 — digest of the case's accessible source versions at the final check (nil: not checked).
    var scopeFingerprint: String? = nil
    /// S11 (OUTPUT-01) — a draft of a case leaves through the case output door: prepared and authorised there, recorded in
    /// the case's outputs after it left (nil: not a case draft, or no ledger).
    var caseOutput: CaseOutputPackage? = nil
    var digest: String { StudioRecordRepository.sha256(Data(text.utf8)) }
}

extension SIUReferral: StudioPersisted {}
extension WorkplaceInvestigation: StudioPersisted {}
extension FactCheckMemo: StudioPersisted {}
extension ForensicEngagement: StudioPersisted {}
extension PrivilegeLog: StudioPersisted {}
extension RootCauseAnalysis: StudioPersisted {}

/// A copy of the ledger was refused because a studio change has not been saved (review R5).
struct StudioUnsavedChangesError: LocalizedError {
    var errorDescription: String? { String(localized: "A studio change has not been saved yet. Choose Retry in that studio, then try again.", bundle: L10n.bundle) }
}

@MainActor @Observable
final class StudioStorage {
    let studio: String
    let legacyKey: String
    /// Import results, quarantined records, drafts not yet assigned to a case.
    var notice: String?
    /// A failed read or write — shown on the screen.
    var problem: String?
    /// The case each draft belongs to (nil: not assigned yet).
    private(set) var caseOf: [UUID: UUID] = [:]

    /// What the ledger is KNOWN to hold (review R5): updated only after a write succeeds.
    private var committed: [UUID: Data] = [:]
    /// Writes sent and not yet confirmed, so identical edits are not queued twice.
    private var inFlight: [UUID: Data] = [:]
    /// The last full list handed to `persist`, so `retry()` can re-send what failed.
    private var lastItems: [(UUID, String, Data)] = []
    /// True while a write has failed and not yet been retried successfully.
    private(set) var hasUnsavedChanges = false
    private var chain: Task<Void, Never>?

    /// Tests: the repository to use instead of the app's, and a fault to inject before each write.
    var repositoryOverride: StudioRecordRepository?
    /// Test hook: the evidence context the final export check uses (else the app's).
    var evidenceContextOverride: ((UUID?) async -> StudioEvidenceContext?)?
    var writeFault: (@Sendable () throws -> Void)?
    /// Test hook: the case output door to use instead of the app's.
    var caseOutputsOverride: CaseOutputService?
    private func caseOutputs(_ app: AppState?) -> CaseOutputService? { caseOutputsOverride ?? app?.caseOutputs }

    /// Every open studio screen, so a backup can flush their pending writes first.
    private static var live: [WeakStorage] = []
    private struct WeakStorage { weak var storage: StudioStorage? }

    init(studio: String, legacyKey: String) {
        self.studio = studio; self.legacyKey = legacyKey
        Self.live.removeAll { $0.storage == nil }
        Self.live.append(WeakStorage(storage: self))
    }

    private var actor: String { InvestigatorProfile.name }

    /// Wait for every open studio's pending writes. False when any studio still has a change that
    /// failed to save — a backup taken then would not hold it, so the caller must say so.
    /// Throws when a studio change is still unsaved — for every path that copies the ledger.
    static func requireAllSaved() async throws {
        guard await flushAll() else { throw StudioUnsavedChangesError() }
    }

    /// K7 — the persona and catalog job each studio's drafts belong to (saved on every record).
    static let identities: [String: (persona: String, jobID: String?)] = [
        "siu": ("com.kalsmritikosh.persona.siu", "siu.referral-report"),
        "forensic": ("com.kalsmritikosh.persona.forensicaccountant", "fa.expert-report"),
        "journalist": ("com.kalsmritikosh.persona.journalist", "jrn.claim-board"),
        "workplace": ("com.kalsmritikosh.persona.compliance", "hr.findings-memo"),
        "privilegeLog": ("com.kalsmritikosh.persona.lawyer", "law.privilege"),
        "reasoning": ("com.kalsmritikosh.persona.investigator", "inv.causal-analysis"),
        "rs": ("com.kalsmritikosh.persona.researcher", "res.protocol"),
        "gn": ("com.kalsmritikosh.persona.genealogist", "gen.proof-argument"),
        "in": ("com.kalsmritikosh.persona.individual", "ind.emergency-pack"),
        "ds": ("com.kalsmritikosh.persona.individual", "ind.applications"),
        "cc": ("com.kalsmritikosh.persona.contentcreator", nil),
    ]
    private var identity: (persona: String?, jobID: String?) {
        Self.identities[studio].map { ($0.persona, $0.jobID) } ?? (nil, nil)
    }

    /// K2 writer barrier: after a full erase, every open studio drops its pending writes and writes
    /// nothing more until it is loaded again — a queued save must not recreate an erased draft.
    static func invalidateAllForErase() async {
        for w in live {
            guard let s = w.storage else { continue }
            await s.flush()
            s.erasedGeneration = true
            s.committed = [:]
            s.lastItems = []
            s.hasUnsavedChanges = false
            s.approvedIDs = []
            s.caseOf = [:]
            s.problem = nil
            s.notice = String(localized: "All data was erased. Close and reopen this studio; nothing shown here is saved any more.", bundle: L10n.bundle)
        }
    }

    /// A4 — after ONE case was erased: only the studios holding that case's drafts stop writing; every
    /// other studio, and every other case's pending save, is untouched. (Called only after the erase
    /// succeeded; a refused erase changes nothing.)
    static func invalidate(forErasedCase caseID: UUID) async {
        for w in live {
            guard let s = w.storage, s.caseOf.values.contains(caseID) else { continue }
            for (record, c) in s.caseOf where c == caseID {
                s.committed[record] = nil
                s.caseOf[record] = nil
            }
            s.erasedGeneration = true
            s.hasUnsavedChanges = false
            s.notice = String(localized: "This case was erased. Close and reopen this studio; its drafts for that case are gone.", bundle: L10n.bundle)
        }
    }

    /// Set by a full erase; cleared by the next load.
    private(set) var erasedGeneration = false

    static func flushAll() async -> Bool {
        var allSaved = true
        for w in live { if let s = w.storage { await s.flush(); if s.hasUnsavedChanges { allSaved = false } } }
        return allSaved
    }

    /// B1 — before ONE case is erased: wait for every studio's writes, then answer whether any change
    /// that may belong to that case (bound to it, or not yet bound to any case) is still unsaved.
    /// Unsaved work for other cases, or for another ledger, does not block this case's erase.
    static func flushAll(forCase caseID: UUID?, in database: Database) async -> Bool {
        var allSaved = true
        for w in live {
            guard let s = w.storage else { continue }
            if let other = s.repositoryOverride?.database, other !== database { continue }
            await s.flush()
            if s.hasUnsavedChanges, s.hasUnsavedWork(touching: caseID) { allSaved = false }
        }
        return allSaved
    }

    /// An edit or removal not yet confirmed saved, on a draft of this case or of no case yet.
    /// nil: any case.
    func hasUnsavedWork(touching caseID: UUID?) -> Bool {
        guard let caseID else { return pendingCount > 0 }
        let liveIDs = Set(lastItems.map(\.0))
        let edited = lastItems.contains { committed[$0.0] != $0.2 && (caseOf[$0.0] == nil || caseOf[$0.0] == caseID) }
        let retracted = committed.keys.contains { !liveIDs.contains($0) && (caseOf[$0] == nil || caseOf[$0] == caseID) }
        return edited || retracted
    }

    private func repository(_ app: AppState?) -> StudioRecordRepository? {
        if let repositoryOverride { return repositoryOverride }
        guard let db = app?.database else {
            problem = String(localized: "The library is not open yet, so studio work cannot be loaded or saved. Wait for the app to finish opening.", bundle: L10n.bundle)
            return nil
        }
        return StudioRecordRepository(database: db)
    }

    /// Import the old store once (if any), then read every live draft of this studio.
    func load<M: StudioPersisted>(_ type: M.Type, app: AppState?) async -> [M] {
        guard let repo = repository(app) else { return [] }
        erasedGeneration = false
        do {
            if !(try await repo.hasImportedLegacy(sourceKey: legacyKey)) {
                let blob = UserDefaults.standard.string(forKey: legacyKey) ?? ""
                let result = try await repo.importLegacy(studio: studio, sourceKey: legacyKey, blob: blob, actor: actor) { data in
                    guard let m = try? JSONDecoder().decode(M.self, from: data) else { return nil }
                    return StudioLegacyElement(id: m.id, title: m.title, updatedAt: m.updatedAt)
                }
                let intact = try await repo.verifyImported(result.importedIDs) { (try? JSONDecoder().decode(M.self, from: $0)) != nil }
                // Cleared only once every imported record reads back intact. Records that would not
                // decode are in the ledger's quarantine byte for byte, so the preference copy is then
                // no longer the only copy of anything.
                let blobKept = (try? await repo.legacyBlob(sourceKey: legacyKey))??.intact == true || blob.isEmpty
                if intact, result.everyElementAccounted, blobKept { UserDefaults.standard.removeObject(forKey: legacyKey) }
                var parts: [String] = []
                let importedCount = result.importedIDs.count
                if importedCount > 0 { parts.append(String(localized: "\(importedCount) drafts moved from this Mac's settings into the encrypted case records — assign each to its case with Fill from case", bundle: L10n.bundle, comment: "Studio notice clause (clauses are joined with “; ” and end with “.”); a count")) }
                let quarantined = result.quarantined
                if quarantined > 0 { parts.append(String(localized: "\(quarantined) saved drafts could not be read; they are kept unchanged in the library's quarantine so nothing is lost", bundle: L10n.bundle, comment: "Studio notice clause (clauses are joined with “; ” and end with “.”); a count")) }
                if !intact || !result.everyElementAccounted || !blobKept { parts.append(String(localized: "the move could not be verified, so the old copy was kept", bundle: L10n.bundle, comment: "Studio notice clause (clauses are joined with “; ” and end with “.”)")) }
                if !parts.isEmpty { notice = parts.joined(separator: "; ") + "." }
            }
            let rows = try await repo.records(studio: studio)
            var out: [M] = []
            var unreadable = 0
            for r in rows {
                do {
                    out.append(try JSONDecoder().decode(M.self, from: r.payload))
                    committed[r.id] = Self.canonical(r.payload)
                    if let c = r.caseID { caseOf[r.id] = c }
                } catch {
                    unreadable += 1
                    KalsmritikoshLog.storage.error("Studio record \(r.id.uuidString, privacy: .public) unreadable: \(error.localizedDescription, privacy: .public)")
                }
            }
            if unreadable > 0 { problem = String(localized: "\(unreadable) drafts in the library could not be read by this version; they are kept, not changed.", bundle: L10n.bundle, comment: "Studio problem; a count") }
            return out
        } catch {
            KalsmritikoshLog.storage.error("Studio load failed: \(error.localizedDescription, privacy: .public)")
            problem = String(localized: "Studio work could not be loaded: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Studio problem; the system's error text")
            return []
        }
    }

    /// Save every draft whose content differs from what the ledger is known to hold; retract the
    /// ones no longer in `items`. The known state moves only when a write succeeds (review R5), so a
    /// failed change stays pending and `retry()` (or the next edit) sends it again.
    func persist<M: StudioPersisted>(_ items: [M], app: AppState?) {
        guard !erasedGeneration else { return }   // K2: nothing erased is written back
        // §11 — editing a studio draft is a paid action; without a standing subscription the draft is
        // read-only: nothing is written, the person is told why, and the subscription screen opens.
        guard PurchaseCenter.shared.allowPaidAction("edit studio drafts") else {
            problem = String(localized: "Read-only: this draft is not saved because no subscription stands. Its last saved version is kept; subscribe to edit it.", bundle: L10n.bundle)
            return
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        var list: [(UUID, String, Data)] = []
        for m in items {
            do { list.append((m.id, m.title, try encoder.encode(m))) } catch {
                problem = String(localized: "A draft could not be prepared for saving: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Studio problem; the system's error text")
            }
        }
        lastItems = list
        send(list, app: app)
    }

    /// Send again whatever has not been confirmed saved.
    func retry(app: AppState?) { send(lastItems, app: app) }

    private func send(_ list: [(UUID, String, Data)], app: AppState?) {
        guard let repo = repository(app) else { hasUnsavedChanges = true; return }
        let changed = list.filter { committed[$0.0] != $0.2 && inFlight[$0.0] != $0.2 }
        let live = Set(list.map(\.0))
        let removed = committed.keys.filter { !live.contains($0) }
        guard !changed.isEmpty || !removed.isEmpty else { return }
        for c in changed { inFlight[c.0] = c.2 }
        let studio = self.studio, who = actor, previous = chain, fault = writeFault
        chain = Task { [weak self] in
            await previous?.value
            var failure: Error?
            for (id, title, data) in changed {
                do {
                    try fault?()
                    try await repo.save(studio: studio, id: id, title: title, payload: data, persona: identity.persona, jobID: identity.jobID, actor: who)
                    self?.committed[id] = data
                } catch { failure = error }
                if self?.inFlight[id] == data { self?.inFlight[id] = nil }
            }
            for id in removed {
                do {
                    try fault?()
                    try await repo.retract(recordID: id, actor: who)
                    self?.committed[id] = nil; self?.caseOf[id] = nil
                } catch { failure = error }
            }
            guard let self else { return }
            if let failure {
                KalsmritikoshLog.storage.error("Studio save failed: \(failure.localizedDescription, privacy: .public)")
                self.hasUnsavedChanges = true
                let why = failure.localizedDescription
                self.problem = String(localized: "A change was NOT saved (\(why)). It is kept here — choose Retry, or keep working and it will be sent again.", bundle: L10n.bundle, comment: "Studio problem; the system's error text")
            } else if self.hasUnsavedChanges, self.pendingCount == 0 {
                self.hasUnsavedChanges = false
                self.problem = nil
            }
        }
    }

    /// Drafts whose current content the ledger is not yet known to hold.
    var pendingCount: Int {
        let live = Set(lastItems.map(\.0))
        return lastItems.filter { committed[$0.0] != $0.2 }.count + committed.keys.filter { !live.contains($0) }.count
    }

    static func canonical(_ payload: Data) -> Data {
        guard let obj = try? JSONSerialization.jsonObject(with: payload),
              let d = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else { return payload }
        return d
    }

    // MARK: - Exports (review R2)

    /// The banner a report carries when no current approval covers exactly this content.
    static let draftBanner = "> **DRAFT — not approved.** This version has not been approved; it is not a final work product.\n\n"

    /// Freeze `model` (the exact value that was validated) and render it once. Pending writes land
    /// first; the draft's stored content must equal `model`, or nothing is exported.
    /// What the final check before output re-authorises: the draft's provenance and gate values.
    struct ExportAuthorisation {
        let provenance: StudioProvenance?
        let values: [String: String]
        let privileged: Bool
    }

    func package<M: StudioPersisted>(_ model: M, app: AppState?, authorise: ExportAuthorisation? = nil,
                                     render: (_ approved: Bool) -> String) async -> StudioExportPackage? {
        guard let repo = repository(app) else { return nil }
        // K5 — re-authorise immediately before output: every cited source must still resolve in the
        // draft's case under the current access policy (a source that became privileged or left the
        // case since the person pressed Export stops the export). The scope it was checked against
        // is recorded with the export.
        var fingerprint: String?
        if let authorise, app != nil || evidenceContextOverride != nil {
            let context: StudioEvidenceContext?
            if let evidenceContextOverride { context = await evidenceContextOverride(caseOf[model.id]) }
            else { context = await app?.studioEvidenceContext(caseID: caseOf[model.id], workspaceID: nil, includePrivileged: authorise.privileged) }
            let unresolved = await StudioEvidenceResolver.unresolved(values: authorise.values, provenance: authorise.provenance, context: context)
            if !unresolved.isEmpty {
                let unresolvedCount = unresolved.count
                let shown = unresolved.keys.sorted().prefix(3).joined(separator: ", ")
                problem = String(localized: "Nothing was exported: \(unresolvedCount) cited sources no longer check out (\(shown)) — the case or its access changed. Check the draft and export again.", bundle: L10n.bundle, comment: "Studio export refused; a count and up to three field names")
                return nil
            }
            if let context {
                fingerprint = StudioRecordRepository.sha256(Data(context.eligibleSourceVersions.map(\.uuidString).sorted().joined(separator: ",").utf8))
            }
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        do {
            let data = try encoder.encode(model)
            await flush()
            if committed[model.id] != data {
                // Never write a stale value over newer work: the screen moved on since validation.
                if let live = lastItems.first(where: { $0.0 == model.id })?.2, live != data {
                    throw StudioRecordError.changedSinceValidation(model.id)
                }
                try writeFault?()
                try await repo.save(studio: studio, id: model.id, title: model.title, payload: data, persona: identity.persona, jobID: identity.jobID, actor: actor)
                committed[model.id] = data
            }
            let frozen = try await repo.freezeForExport(recordID: model.id, expectedPayloadSHA256: StudioRecordRepository.sha256(data), actor: actor)
            // Release-block directive item 1 — a protected source's name (jrn.source-vault) never appears
            // in a studio export either: scrubbed and verified gone, else nothing is exported.
            var text = render(frozen.approved)
            if let db = app?.database {
                let scrubbed = ProtectedIdentities.scrub(text, names: try await JobResultRepository(database: db).protectedIdentityNames())
                guard scrubbed.leaks.isEmpty else {
                    let leakCount = scrubbed.leaks.count
                    problem = String(localized: "Nothing was exported: \(leakCount) protected source identities would remain recoverable in the file.", bundle: L10n.bundle, comment: "Studio export refused; a count")
                    return nil
                }
                text = scrubbed.text
            }
            // S11 (OUTPUT-01) — a case draft goes through the case output door: the person's role, the case, protected names and
            // credentials are checked there immediately before the bytes leave, and the release is recorded in the case's outputs.
            var caseOutput: CaseOutputPackage?
            if let caseID = caseOf[model.id], let outputs = caseOutputs(app) {
                // Follow-up 5 — recorded under the studio's own registry entry.
                let prepared = try await outputs.prepareText(caseID: caseID, kind: .studioReport, route: .file, actor: actor, citations: [], text: text,
                                                             templateID: "studio." + studio)
                try await outputs.authorizeExternalRelease(prepared)
                text = prepared.text
                caseOutput = prepared
            }
            return StudioExportPackage(recordID: model.id, revision: frozen.revision, payloadSHA256: StudioRecordRepository.sha256(data),
                                       approved: frozen.approved, text: text, scopeFingerprint: fingerprint, caseOutput: caseOutput)
        } catch {
            KalsmritikoshLog.storage.error("Studio export not prepared: \(error.localizedDescription, privacy: .public)")
            problem = String(localized: "Nothing was exported: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Studio export refused; the system's error text")
            return nil
        }
    }

    /// Record an export that completed: the file at `url` is read back and must hold exactly the
    /// package's bytes; then those bytes are recorded against the frozen revision.
    func exported(_ pkg: StudioExportPackage, format: String, writtenTo url: URL?, app: AppState?) {
        let repo = repository(app)
        guard url != nil || repo != nil else { return }
        let who = actor, previous = chain, attempts = readBackAttempts
        let outputs = pkg.caseOutput == nil ? nil : caseOutputs(app)
        let route: CaseOutputRoute = format == "clipboard" ? .clipboard : (format == "print" ? .print : .file)
        chain = Task { [weak self] in
            await previous?.value
            if let url {
                // GUI walk 2026-12-09 (5): the file exporter reports success while its write may still be landing (a
                // replaced file read back as the previous export's bytes, a new one not there yet), so the read-back
                // waits for the write (coordinated read) and looks again briefly before it says the file differs.
                let scoped = url.startAccessingSecurityScopedResource()
                let check = await Self.readBack(url, expectedSHA256: pkg.digest, attempts: attempts)
                if scoped { url.stopAccessingSecurityScopedResource() }
                switch check {
                case .matches: break
                case .differs:
                    self?.problem = String(localized: "The saved file does not match the report that was prepared (its SHA-256 differs), so it was not recorded as an export. Export again.", bundle: L10n.bundle)
                    return
                case .unreadable:
                    self?.problem = String(localized: "The saved file could not be read back to check it, so it was not recorded as an export. Export again.", bundle: L10n.bundle)
                    return
                }
            }
            guard let repo else { return }
            do { try await repo.recordExport(recordID: pkg.recordID, format: format, text: pkg.text, revision: pkg.revision, scopeFingerprint: pkg.scopeFingerprint, actor: who) } catch {
                KalsmritikoshLog.storage.error("Studio export record failed: \(error.localizedDescription, privacy: .public)")
                self?.problem = String(localized: "The export was written, but its record could not be saved: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Studio problem; the system's error text")
            }
            // S11 (OUTPUT-01) — and in the case's outputs, the file read back against the released bytes.
            if let outputs, let casePkg = pkg.caseOutput {
                let receipt = await outputs.recordExternalRelease(casePkg, route: route, writtenTo: url)
                if receipt.status == .failed || receipt.status == .refused { self?.problem = receipt.summary }
            }
        }
    }

    /// How many times the written file is read before it is called different (about 3 s in all); tests lower it.
    var readBackAttempts = 12

    enum ReadBack: Equatable, Sendable { case matches, differs, unreadable }

    /// Read `url` (coordinated — a writer that coordinates finishes first) until it holds the bytes whose SHA-256 is
    /// `expectedSHA256`, at most `attempts` times, 250 ms apart. Only a file that never held them is `.differs`.
    nonisolated static func readBack(_ url: URL, expectedSHA256: String, attempts: Int,
                                     pause: Duration = .milliseconds(250)) async -> ReadBack {
        var last = ReadBack.unreadable
        for attempt in 0..<max(1, attempts) {
            if attempt > 0 { try? await Task.sleep(for: pause) }
            var data: Data?
            var coordinationError: NSError?
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordinationError) { u in
                data = try? Data(contentsOf: u)
            }
            if let coordinationError {
                KalsmritikoshLog.storage.error("Studio export read-back: \(coordinationError.localizedDescription, privacy: .public)")
            }
            guard let data else { last = .unreadable; continue }
            if StudioRecordRepository.sha256(data) == expectedSHA256 { return .matches }
            last = .differs
        }
        return last
    }

    /// Approve the exact current content of `model`. Refused (with the reason) unless every stage is
    /// complete, every cited source resolves, and no field whose citation failed was relabelled as
    /// the investigator's own entry (mandatory documentary support cannot be waived by a label).
    func approve<M: StudioPersisted>(_ model: M, provenance: StudioProvenance?, values: [String: String],
                                     privileged: Bool, mandatory: [String] = [], app: AppState) async -> String? {
        guard model.completionFraction >= 1 else { return String(localized: "Not approved: every stage must be complete first.", bundle: L10n.bundle) }
        // K6: a field the work product must rest on a document for cannot be approved as the
        // investigator's own entry.
        let undocumented = StudioMandatoryEvidence.missing(values: values, provenance: provenance, patterns: mandatory)
        if !undocumented.isEmpty {
            let undocumentedCount = undocumented.count
            let shown = undocumented.prefix(4).joined(separator: ", ")
            return String(localized: "Not approved: \(undocumentedCount) fields must come from the case's documents, not be typed in (\(shown)).", bundle: L10n.bundle, comment: "Studio approval refused; a count and up to four field names")
        }
        let relabelled = (provenance ?? [:]).filter { $0.value.relabelledFromUnresolved == true }.map(\.key)
        if !relabelled.isEmpty {
            let relabelledCount = relabelled.count
            let shown = relabelled.sorted().prefix(4).joined(separator: ", ")
            return String(localized: "Not approved: \(relabelledCount) fields whose cited source did not check out were marked as your own entries. An approved report needs their documentary support resolved (\(shown)).", bundle: L10n.bundle, comment: "Studio approval refused; a count and up to four field names")
        }
        let context = await app.studioEvidenceContext(caseID: caseOf[model.id], workspaceID: nil, includePrivileged: privileged)
        let unresolved = await StudioEvidenceResolver.unresolved(values: values, provenance: provenance, context: context)
        let unresolvedCount = unresolved.count
        if unresolvedCount > 0 { return String(localized: "Not approved: \(unresolvedCount) fields cite a source that does not check out.", bundle: L10n.bundle, comment: "Studio approval refused; a count") }
        guard let repo = repository(app) else { return String(localized: "Not approved: the library is not open.", bundle: L10n.bundle) }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        do {
            let data = try encoder.encode(model)
            await flush()
            if committed[model.id] != data {
                if let live = lastItems.first(where: { $0.0 == model.id })?.2, live != data {
                    throw StudioRecordError.changedSinceValidation(model.id)
                }
                try await repo.save(studio: studio, id: model.id, title: model.title, payload: data, persona: identity.persona, jobID: identity.jobID, actor: actor)
                committed[model.id] = data
            }
            try await repo.setReviewState(recordID: model.id, .approved, actor: actor)
            approvedIDs.insert(model.id)
            return nil
        } catch {
            return String(localized: "Not approved: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Studio approval refused; the system's error text")
        }
    }

    /// Drafts whose current approval covers exactly their content (refreshed by `refreshApproval`).
    private(set) var approvedIDs: Set<UUID> = []

    func refreshApproval(_ id: UUID, app: AppState?) async {
        guard let repo = repository(app) else { return }
        await flush()
        if (try? await repo.approvalIsCurrent(recordID: id)) == true { approvedIDs.insert(id) } else { approvedIDs.remove(id) }
    }

    /// Bind a draft to the case it is being filled from. Returns false (and says why) when the draft
    /// belongs to another case.
    func bind(_ id: UUID, to choice: StudioCaseChoice, app: AppState) async -> Bool {
        guard let repo = repository(app) else { return false }
        await chain?.value   // the draft's first save must land first
        do {
            try await repo.bind(recordID: id, caseID: choice.id, workspaceID: choice.workspaceID, actor: actor)
            caseOf[id] = choice.id
            return true
        } catch StudioRecordError.boundToAnotherCase {
            let caseTitle = choice.title
            problem = String(localized: "This draft belongs to another case, so it was not assigned to or filled from “\(caseTitle)”. Start a new draft for that case.", bundle: L10n.bundle, comment: "Studio problem; the argument is a case title")
            return false
        } catch {
            problem = String(localized: "The draft could not be assigned to the case: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Studio problem; the system's error text")
            return false
        }
    }

    /// Review L4 — erase a draft's content (not just remove it). nil on success, else why not. The
    /// caller then drops the draft from its list; nothing more is sent for it.
    func erase(_ id: UUID, reason: String, legalBasis: String?, app: AppState?) async -> String? {
        guard let repo = repository(app) else { return String(localized: "The library is not open.", bundle: L10n.bundle) }
        await flush()
        do {
            let r = try await repo.erase(recordID: id, reason: reason, legalBasis: legalBasis, actor: actor)
            committed.removeValue(forKey: id)
            lastItems.removeAll { $0.0 == id }
            approvedIDs.remove(id)
            var note = String(localized: "Erased: the draft, its earlier versions (\(r.revisionsCleared)) and export snapshots (\(r.exportsCleared)) no longer hold its content; the erasure itself is recorded.", bundle: L10n.bundle)
            let legacyCleared = r.legacyOriginalsCleared
            if legacyCleared > 0 {
                let legacyNote = String(localized: "\(legacyCleared) captured stores from before the move into the library held a copy and were cleared too.", bundle: L10n.bundle, comment: "Studio draft erasure receipt; a count")
                note += " " + legacyNote
            }
            let outside = String(localized: "Files you exported, backups and snapshots you made, and sync folders keep their own copies; remove those yourself.", bundle: L10n.bundle, comment: "After erasing a studio draft: what the erasure cannot reach")
            notice = note + " " + outside
            return nil
        } catch {
            KalsmritikoshLog.storage.error("Studio erasure refused: \(error.localizedDescription, privacy: .public)")
            return error.localizedDescription
        }
    }

    /// Waits for every pending write (tests, and before a backup).
    func flush() async { await chain?.value }
}

import SwiftUI

extension View {
    /// The storage notice / problem, above a studio screen, with Retry when a change failed to save.
    func studioStorageBanner(_ storage: StudioStorage) -> some View {
        safeAreaInset(edge: .top, spacing: 0) { StudioStorageBanner(storage: storage) }
    }
}

private struct StudioStorageBanner: View {
    let storage: StudioStorage
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let p = storage.problem {
                HStack(spacing: 8) {
                    Label(p, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    if storage.hasUnsavedChanges {
                        Button("Retry") { storage.retry(app: appState) }.controlSize(.small)
                    }
                }
            }
            if let n = storage.notice {
                Label(n, systemImage: "lock.shield").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24).padding(.vertical, (storage.problem ?? storage.notice) == nil ? 0 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
