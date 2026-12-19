//
//  ScanReadingReviewModel.swift
//  Kalsmritikosh
//
//  Evidence reading W7 (owner 2026-12-18; docs/owner-instructions-2026-12-18-evidence-reading/Kalsmritikosh_Human_Review.md
//  §3) — the Mac review queue and review screen's state, over the W2 approval core (TranscriptionReviewRepository and the
//  reviewer-only TranscriptionDraftReader). Scanned, OCR, AI-read and typed pages are not case text until a person approves
//  the exact transcription here; this model is how they get approved, held or withdrawn.
//
//  Approving always saves the reviewer's own revision first (its parent the reading shown, the page checked, any edit with
//  its reason), then approves that exact revision with a fresh operation id kept across retries of the same attempt — a
//  double click or a retry after a failure never decides twice, and a failure keeps the typed text.
//
//  Not built here because the repository has no record for them (W2): region ↔ text links, "Add missed text", "Remove
//  spurious text", crossed-out / unclear marks as records, "Request better copy" and "No readable text". The unresolved
//  marks counted are the reading's own bracketed marks ([illegible], [uncertain …], [inaudible]) left in the text.
//

import AppKit
import Foundation
import Observation
import PDFKit
import os

/// The bytes of one original, as the ledger holds them (exact bytes, verified by the resolver).
nonisolated struct ScanReviewOriginal: Sendable {
    let data: Data
    let type: SourceType
    let fileName: String
}

@MainActor @Observable
final class ScanReadingReviewModel {

    /// Where a page stands in review.
    enum State: Hashable {
        case unverified, legacyUnverified, approved, onHold(reason: String)

        var label: String {
            switch self {
            case .unverified: return String(localized: "Unverified", bundle: L10n.bundle)
            case .legacyUnverified: return String(localized: "Legacy, unverified", bundle: L10n.bundle)
            case .approved: return String(localized: "Approved", bundle: L10n.bundle)
            case .onHold: return String(localized: "On hold", bundle: L10n.bundle)
            }
        }
        var symbol: String {
            switch self {
            case .unverified: return "questionmark.circle"
            case .legacyUnverified: return "clock.badge.questionmark"
            case .approved: return "checkmark.seal"
            case .onHold: return "pause.circle"
            }
        }
        /// Waiting for a person's check (not approved and not held).
        var awaiting: Bool { self == .unverified || self == .legacyUnverified }
    }

    struct Row: Identifiable, Hashable {
        let occurrence: TranscriptionOccurrence
        /// The newest revision of the page (the reading shown); nil when the reader returned no text.
        let revision: TranscriptionRevision?
        let state: State
        let documentName: String
        var id: UUID { occurrence.id }

        var pageLabel: String { ScanReadingReviewModel.spanLabel(occurrence.span) }
        var methodLabel: String { ScanReadingReviewModel.methodLabel(revision?.method) }
    }

    let caseID: UUID
    let actor: String
    private let review: TranscriptionReviewRepository
    private let drafts: TranscriptionDraftReader
    private let objects: KnowledgeObjectRepository
    /// The case's authorised source versions (nil: read nothing new for the queue, list what is registered).
    private let scope: (@Sendable (UUID) async throws -> Set<UUID>)?
    /// The exact bytes of an original (nil: the page picture cannot be shown).
    private let original: (@Sendable (UUID) async throws -> ScanReviewOriginal)?
    /// Called once per original shown (the case's access log).
    var onOriginalShown: ((UUID) async -> Void)?

    private(set) var rows: [Row] = []
    private(set) var loaded = false
    private(set) var loading = false
    /// Why the queue could not be read (nil: it was read, or not yet tried).
    private(set) var loadError: String?

    // The review screen.
    private(set) var selectedID: UUID?
    var editorText = ""
    var editReason = ""
    var confirmed = false
    var holdReason = ""
    var withdrawReason = ""
    private(set) var busy = false
    private(set) var error: String?
    private(set) var notice: String?
    private(set) var pageImage: NSImage?
    private(set) var pageNote: String?

    /// One approval attempt: the reviewer's saved revision and the operation id, reused while the text is unchanged.
    struct Attempt: Equatable {
        let operationID: UUID
        let occurrenceID: UUID
        let revision: TranscriptionRevision
        let baseGeneration: Int
    }
    private(set) var attempt: Attempt?
    /// One hold / withdraw attempt, reused for a retry of the same request.
    private var decisionAttempt: (operationID: UUID, occurrenceID: UUID, action: TranscriptionDecisionAction, reason: String, base: Int)?
    @ObservationIgnored private var cachedOriginal: (version: UUID, file: ScanReviewOriginal)?
    @ObservationIgnored private var shownOriginals: Set<UUID> = []

    init(caseID: UUID, actor: String, database: Database,
         scope: (@Sendable (UUID) async throws -> Set<UUID>)? = nil,
         original: (@Sendable (UUID) async throws -> ScanReviewOriginal)? = nil) {
        self.caseID = caseID
        self.actor = actor
        self.review = TranscriptionReviewRepository(database: database)
        self.drafts = TranscriptionDraftReader(database: database)
        self.objects = KnowledgeObjectRepository(database: database)
        self.scope = scope
        self.original = original
    }

    // MARK: The queue

    /// Pages waiting for a person's check (unverified or legacy unverified).
    var pendingCount: Int { rows.filter { $0.state.awaiting }.count }
    var selected: Row? { rows.first { $0.id == selectedID } }
    private var selectedIndex: Int? { rows.firstIndex { $0.id == selectedID } }
    var hasPrevious: Bool { (selectedIndex ?? 0) > 0 }
    var hasNext: Bool { selectedIndex.map { $0 + 1 < rows.count } ?? false }

    /// Read the queue. With `register`, the machine readings of the case's documents are first offered to its reviewers
    /// (the same registration the case reader does), so the queue is complete before any question was asked.
    func load(register: Bool = true) async {
        loading = true
        defer { loading = false; loaded = true }
        if register, let scope {
            do {
                let versions = try await scope(caseID)
                let byObject = try await objects.sourceVersionsByObject(inSourceVersionIDs: versions)
                for (object, objectVersions) in byObject.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
                    for version in objectVersions.sorted(by: { $0.uuidString < $1.uuidString }) {
                        do { try await review.registerPendingReadings(caseID: caseID, objectID: object, sourceVersionID: version) } catch {
                            KalsmritikoshLog.ui.error("Scan review: readings not registered: \(String(describing: error), privacy: .public)")
                        }
                    }
                }
            } catch {
                KalsmritikoshLog.ui.error("Scan review: the case's documents are unreadable: \(String(describing: error), privacy: .public)")
            }
        }
        do {
            let items = try await drafts.queue(caseID: caseID, actor: actor)
            let names: [UUID: String]
            do { names = try await objects.sourceFilenames(for: Set(items.compactMap(\.occurrence.objectID))) } catch {
                KalsmritikoshLog.ui.error("Scan review: document names unreadable: \(String(describing: error), privacy: .public)")
                names = [:]
            }
            var out: [Row] = []
            for item in items {
                var state: State = item.newestRevision?.state == .legacyUnverified ? .legacyUnverified : .unverified
                if item.isApproved {
                    state = .approved
                } else if item.occurrence.generation > 0,
                          let last = try await review.decisions(occurrenceID: item.occurrence.id).last, last.action == .hold {
                    state = .onHold(reason: last.reason)
                }
                let name = item.occurrence.objectID.flatMap { names[$0] }
                    ?? String(localized: "A document", bundle: L10n.bundle)
                out.append(Row(occurrence: item.occurrence, revision: item.newestRevision, state: state, documentName: name))
            }
            rows = out
            loadError = nil
        } catch {
            KalsmritikoshLog.ui.error("Scan review: queue unreadable: \(String(describing: error), privacy: .public)")
            loadError = Self.message(error)
        }
    }

    // MARK: Selection

    func select(_ id: UUID?) async {
        let changed = id != selectedID
        selectedID = id
        if changed { notice = nil }
        error = nil
        confirmed = false
        editReason = ""
        holdReason = ""
        withdrawReason = ""
        attempt = nil
        decisionAttempt = nil
        editorText = selected?.revision?.text ?? ""
        await loadPage()
    }

    /// The first page waiting for review (or the first page).
    func reviewNext() async {
        await select((rows.first { $0.state.awaiting } ?? rows.first)?.id)
    }

    func previous() async {
        guard let i = selectedIndex, i > 0 else { return }
        await select(rows[i - 1].id)
    }

    func next() async {
        guard let i = selectedIndex, i + 1 < rows.count else { return }
        await select(rows[i + 1].id)
    }

    // MARK: Decisions

    /// The editor holds text other than the reading shown.
    var edited: Bool { editorText != (selected?.revision?.text ?? "") }
    /// The reading's own unresolved marks left in the editor's text.
    var unresolvedMarks: Int { Self.unresolvedMarks(in: editorText) }

    var canApprove: Bool {
        guard let row = selected, !busy, confirmed,
              !editorText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        // An approved page is approved again only with a correction.
        return row.state != .approved || edited
    }

    /// Save the reviewer's revision (when this attempt has none for this text) and approve it.
    func approve() async {
        guard let row = selected, canApprove else { return }
        busy = true
        error = nil
        notice = nil
        defer { busy = false }
        let text = editorText
        do {
            let current: Attempt
            if let a = attempt, a.occurrenceID == row.id, a.revision.text == text, a.baseGeneration == row.occurrence.generation {
                current = a
            } else {
                let shown = row.revision?.text ?? ""
                let reason = editReason.trimmingCharacters(in: .whitespacesAndNewlines)
                let edits = text == shown ? [] : [TranscriptionEdit(
                    original: shown, replacement: text,
                    reason: reason.isEmpty ? String(localized: "Corrected against the original page", bundle: L10n.bundle) : reason)]
                let saved = try await review.saveRevision(caseID: caseID, occurrenceID: row.id, text: text, parentRevisionID: row.revision?.id,
                                                          language: row.revision?.language, method: .reviewer, edits: edits,
                                                          pageChecked: true, unresolvedCount: Self.unresolvedMarks(in: text), actor: actor)
                current = Attempt(operationID: UUID(), occurrenceID: row.id, revision: saved, baseGeneration: row.occurrence.generation)
                attempt = current
            }
            _ = try await review.approve(TranscriptionApprovalRequest(
                operationID: current.operationID, caseID: caseID, occurrenceID: row.id, revisionID: current.revision.id,
                revisionSHA256: current.revision.textSHA256, sourceSHA256: row.occurrence.originalSHA256,
                baseGeneration: current.baseGeneration, pageConfirmed: confirmed, actor: actor, role: Self.role))
            attempt = nil
            await load(register: false)
            await select(row.id)
            notice = String(localized: "Approved — this page's text is now used in the case.", bundle: L10n.bundle)
        } catch {
            KalsmritikoshLog.ui.error("Scan review: approval not saved: \(String(describing: error), privacy: .public)")
            self.error = Self.message(error)   // the typed text stays in the editor
        }
    }

    func hold() async { await decide(.hold, reason: holdReason) }
    func withdraw() async { await decide(.withdraw, reason: withdrawReason) }

    private func decide(_ action: TranscriptionDecisionAction, reason raw: String) async {
        guard let row = selected, !busy else { return }
        let reason = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        busy = true
        error = nil
        notice = nil
        defer { busy = false }
        let op: UUID
        if let d = decisionAttempt, d.occurrenceID == row.id, d.action == action, d.reason == reason, d.base == row.occurrence.generation {
            op = d.operationID
        } else {
            op = UUID()
            decisionAttempt = (op, row.id, action, reason, row.occurrence.generation)
        }
        do {
            _ = try await review.withdraw(TranscriptionWithdrawalRequest(operationID: op, caseID: caseID, occurrenceID: row.id, action: action,
                                                                         baseGeneration: row.occurrence.generation, actor: actor,
                                                                         role: Self.role, reason: reason))
            let text = editorText
            await load(register: false)
            await select(row.id)
            editorText = text
            notice = action == .hold
                ? String(localized: "On hold — this page's text is not used in the case.", bundle: L10n.bundle)
                : String(localized: "Withdrawn — this page's text is no longer used in the case.", bundle: L10n.bundle)
        } catch {
            KalsmritikoshLog.ui.error("Scan review: \(action.rawValue, privacy: .public) not saved: \(String(describing: error), privacy: .public)")
            self.error = Self.message(error)
        }
    }

    // MARK: The original page

    private func loadPage() async {
        pageImage = nil
        pageNote = nil
        guard let row = selected else { return }
        let version = row.occurrence.sourceVersionID
        if row.occurrence.span.kind == .time {
            pageNote = String(localized: "This reading is of a recording. Play it with Open original and compare what you hear.", bundle: L10n.bundle)
            return
        }
        guard let original else {
            pageNote = String(localized: "The original cannot be shown here. Open it with Open original and compare the whole page.", bundle: L10n.bundle)
            return
        }
        let file: ScanReviewOriginal
        if let cached = cachedOriginal, cached.version == version {
            file = cached.file
        } else {
            do {
                file = try await original(version)
                cachedOriginal = (version, file)
            } catch {
                KalsmritikoshLog.ui.error("Scan review: original not opened: \(String(describing: error), privacy: .public)")
                pageNote = String(localized: "The original could not be opened (\(Self.message(error))). Do not approve this page until you can compare it with the original.", bundle: L10n.bundle)
                return
            }
        }
        guard selectedID == row.id else { return }
        if !shownOriginals.contains(version) {
            shownOriginals.insert(version)
            await onOriginalShown?(version)
        }
        let page = Int(row.occurrence.span.start)
        if let image = Self.render(file, page: page) {
            pageImage = image
            if row.occurrence.span.end > row.occurrence.span.start {
                pageNote = String(localized: "This reading covers pages \(Int(row.occurrence.span.start))–\(Int(row.occurrence.span.end)); the first is shown. Compare every page with Open original.", bundle: L10n.bundle)
            }
        } else if file.type == .pdf {
            pageNote = String(localized: "Page \(page) could not be drawn from the original PDF. Open it with Open original and compare the whole page.", bundle: L10n.bundle)
        } else {
            pageNote = String(localized: "This original is not a PDF or a picture, so its page cannot be drawn here. Open it with Open original and compare the whole page.", bundle: L10n.bundle)
        }
    }

    /// The page as a picture: a PDF page (1-based) or the picture itself (page 1). Nil when it cannot be drawn.
    static func render(_ file: ScanReviewOriginal, page: Int) -> NSImage? {
        if file.type == .pdf {
            guard let doc = PDFDocument(data: file.data), page >= 1, page <= doc.pageCount, let p = doc.page(at: page - 1) else { return nil }
            let bounds = p.bounds(for: .mediaBox)
            let longest = max(bounds.width, bounds.height)
            guard longest > 0 else { return nil }
            let scale = 2000 / longest
            return p.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
        }
        guard file.type.category == .image, page == 1, let image = NSImage(data: file.data), image.isValid else { return nil }
        return image
    }

    // MARK: Wording

    /// The decision's recorded role: the person reviewing the transcription.
    static let role = "reviewer"

    static func spanLabel(_ span: TranscriptionSpan) -> String {
        switch span.kind {
        case .page:
            let first = Int(span.start), last = Int(span.end)
            return last > first ? String(localized: "Pages \(first)–\(last)", bundle: L10n.bundle)
                                : String(localized: "Page \(first)", bundle: L10n.bundle)
        case .time:
            let f = Duration.seconds(span.start).formatted(.time(pattern: .minuteSecond))
            let t = Duration.seconds(span.end).formatted(.time(pattern: .minuteSecond))
            return "\(f)–\(t)"
        }
    }

    static func methodLabel(_ method: TranscriptionMethod?) -> String {
        switch method {
        case .ocr?, .vision?, .embeddedLayer?: return String(localized: "OCR", bundle: L10n.bundle)
        case .ai?: return String(localized: "AI reading", bundle: L10n.bundle)
        case .asr?: return String(localized: "Speech transcript", bundle: L10n.bundle)
        case .manual?, .reviewer?: return String(localized: "Typed", bundle: L10n.bundle)
        case nil: return String(localized: "No text read", bundle: L10n.bundle)
        }
    }

    /// The method and engine line of the reading shown.
    var engineLine: String? {
        guard let rev = selected?.revision else { return nil }
        let engine = [rev.engine, rev.engineVersion].filter { !$0.isEmpty }.joined(separator: " ")
        let saved = rev.savedAt.formatted(date: .abbreviated, time: .shortened)
        return engine.isEmpty
            ? String(localized: "\(Self.methodLabel(rev.method)) · saved \(saved) by \(rev.actor)", bundle: L10n.bundle)
            : String(localized: "\(Self.methodLabel(rev.method)) · \(engine) · saved \(saved)", bundle: L10n.bundle)
    }

    /// The reader's own marks of what it could not read, left in the text.
    static func unresolvedMarks(in text: String) -> Int {
        let lower = text.lowercased()
        return ["[illegible", "[uncertain", "[inaudible"].reduce(0) { $0 + lower.components(separatedBy: $1).count - 1 }
    }

    static func message(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
