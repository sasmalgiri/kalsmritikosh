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
//  Region marking (owner 2026-12-20): the machine-read lines whose places the reader recorded are shown on the page and
//  linked both ways with the reading (select a line box → its text is selected; put the caret in a line → its box lights);
//  the reviewer draws a region (or picks a line) and marks it "missed text" (the words are added), "spurious text" (the
//  words are removed, with a reason), "crossed out" or "unclear". The marks are saved with the reviewer's revision and
//  recorded, as digests, in the approval; an unresolved crossed-out or unclear mark blocks approval (re-counted by the
//  repository), like the reading's own bracketed marks ([illegible], [uncertain …], [inaudible]). Where no line places are
//  known the page is shown whole and the reviewer locates the text — no highlight is invented.
//  "Request a better copy" makes the case evidence request (prefilled) and holds the page in one transaction; a copy
//  received against it is offered for review. "No readable text on this page" records the page as checked with no text.
//

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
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
        case unverified, legacyUnverified, approved, onHold(reason: String), noReadableText

        var label: String {
            switch self {
            case .unverified: return String(localized: "Unverified", bundle: L10n.bundle)
            case .legacyUnverified: return String(localized: "Legacy, unverified", bundle: L10n.bundle)
            case .approved: return String(localized: "Approved", bundle: L10n.bundle)
            case .onHold: return String(localized: "On hold", bundle: L10n.bundle)
            case .noReadableText: return String(localized: "Checked: no readable text", bundle: L10n.bundle)
            }
        }
        var symbol: String {
            switch self {
            case .unverified: return "questionmark.circle"
            case .legacyUnverified: return "clock.badge.questionmark"
            case .approved: return "checkmark.seal"
            case .onHold: return "pause.circle"
            case .noReadableText: return "text.badge.xmark"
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
        /// What the page's current hold recorded (no readable text, or a better copy requested).
        var outcome: TranscriptionPageOutcome? = nil
        /// Copies received against the page's better-copy request (newest first).
        var receivedCopies: [TranscriptionDraftReader.ReceivedCopy] = []
        /// D2 / D8 — what the reading was made in (nil: not recorded).
        var languageNote: TranscriptionLanguageNote? = nil
        var id: UUID { occurrence.id }
        /// A recording's transcript piece (else a page).
        var isRecording: Bool { occurrence.span.kind == .time }
        /// D2 / D8 — "Possibly read in the wrong language": the wrong-language re-read ran, the reading still looks wrong,
        /// a recording was transcribed in a language nobody stated, or the text holds a script none of its languages writes.
        var possiblyWrongLanguage: Bool {
            if languageNote?.possiblyWrong == true { return true }
            guard let note = languageNote, !note.languages.isEmpty, let text = revision?.text,
                  let script = ReadingLanguages.scriptLanguage(of: text) else { return false }
            return !note.languages.contains { ScanReadingReviewModel.sameLanguage($0, script) }
        }

        /// Release list A3 (owner 2026-12-21): why a person checks this reading (empty: the risk rule lets it be used now,
        /// labelled "Machine read, not checked"). Not yet assessed: it waits, as before.
        var reasons: [MachineReadingRisk.Reason] = []
        var assessed = false
        var needsPerson: Bool { !assessed || !reasons.isEmpty }
        /// Unapproved but usable now under the risk rule — still offered for a check.
        var usableUnchecked: Bool { state.awaiting && !needsPerson }
        var displayLabel: String {
            usableUnchecked ? String(localized: "Machine read, not checked", bundle: L10n.bundle) : state.label
        }
        var displaySymbol: String { usableUnchecked ? "text.viewfinder" : state.symbol }

        var pageLabel: String { ScanReadingReviewModel.spanLabel(occurrence.span) }
        var methodLabel: String { ScanReadingReviewModel.methodLabel(revision?.method) }
    }

    let caseID: UUID
    let actor: String
    private let review: TranscriptionReviewRepository
    private let drafts: TranscriptionDraftReader
    private let risk: MachineReadingRiskRepository
    /// The case's rule: every machine reading waits for a person (true) or only risky ones (false, the default).
    private(set) var checksEveryReading = false
    private let objects: KnowledgeObjectRepository
    /// The case's authorised source versions (nil: read nothing new for the queue, list what is registered).
    private let scope: (@Sendable (UUID) async throws -> Set<UUID>)?
    /// The exact bytes of an original (nil: the page picture cannot be shown).
    private let original: (@Sendable (UUID) async throws -> ScanReviewOriginal)?
    /// Called once per original shown (the case's access log).
    var onOriginalShown: ((UUID) async -> Void)?
    /// D2 / D8 — the case's reading languages (its country's), offered first by "Read again in …".
    private let caseLanguages: (@Sendable (UUID) async -> [String])?
    /// D2 / D8 — read a source version again with a language first; returns why not (nil: read again).
    private let readAgainAction: (@Sendable (UUID, String) async -> String?)?
    private(set) var caseReadingLanguages: [String] = []
    /// "Read again in …" is offered (the screen was given a way to read again).
    var canReadAgain: Bool { readAgainAction != nil }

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

    // Region marking.
    /// The machine-read lines of the page with a recorded place (empty: the places are not known).
    private(set) var lineRegions: [TranscriptionLineRegion] = []
    /// The page's size in points (a PDF page), for line boxes kept in page space.
    private(set) var pageSize: CGSize?
    /// The reviewer's marks on this page (saved with the revision when the page is approved).
    private(set) var marks: [TranscriptionRegionMark] = []
    /// The region the reviewer drew and has not marked yet.
    private(set) var pendingRegion: TranscriptionRegion?
    private(set) var selectedLineID: String?
    private(set) var selectedMarkID: UUID?
    /// The editor's selection (the caret when empty), as the editor reports it.
    var editorSelection = NSRange(location: 0, length: 0)
    /// A request for the editor to select and show a range (a new token each time).
    private(set) var editorFocus: (range: NSRange, token: UUID)?
    /// The words of a mark being made (missed text: the words to add; spurious / crossed out / unclear: optional when a
    /// line or the editor's selection gives them) and its reason.
    var markText = ""
    var markReason = ""
    /// The words a crossed-out or unclear mark resolves to.
    var resolutionText = ""
    /// The better-copy request's description (prefilled, editable).
    var copyRequestText = ""
    var noTextReason = ""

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
    /// One no-readable-text / better-copy attempt, reused for a retry of the same request.
    private var outcomeAttempt: (operationID: UUID, occurrenceID: UUID, kind: TranscriptionPageOutcomeKind, base: Int)?
    @ObservationIgnored private var cachedOriginal: (version: UUID, file: ScanReviewOriginal)?
    @ObservationIgnored private var shownOriginals: Set<UUID> = []

    init(caseID: UUID, actor: String, database: Database,
         scope: (@Sendable (UUID) async throws -> Set<UUID>)? = nil,
         original: (@Sendable (UUID) async throws -> ScanReviewOriginal)? = nil,
         caseLanguages: (@Sendable (UUID) async -> [String])? = nil,
         readAgain: (@Sendable (UUID, String) async -> String?)? = nil) {
        self.caseLanguages = caseLanguages
        self.readAgainAction = readAgain
        self.caseID = caseID
        self.actor = actor
        self.review = TranscriptionReviewRepository(database: database)
        self.drafts = TranscriptionDraftReader(database: database)
        self.risk = MachineReadingRiskRepository(database: database)
        self.objects = KnowledgeObjectRepository(database: database)
        self.scope = scope
        self.original = original
    }

    // MARK: The queue

    /// Pages waiting for a person's check: unverified or legacy unverified, and risky under the case's rule (release list
    /// A3: a reading the rule lets through is usable now, labelled, and still offered — it is not counted as waiting).
    var pendingCount: Int { rows.filter { $0.state.awaiting && $0.needsPerson }.count }
    /// Readings in use without a check (the risk rule let them through).
    var uncheckedCount: Int { rows.filter(\.usableUnchecked).count }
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
            var outcomes: [UUID: TranscriptionPageOutcome] = [:]
            var copies: [UUID: [TranscriptionDraftReader.ReceivedCopy]] = [:]
            do {
                outcomes = try await review.pageOutcomes(caseID: caseID)
                copies = try await drafts.receivedCopies(caseID: caseID, actor: actor)
            } catch {
                KalsmritikoshLog.ui.error("Scan review: page outcomes unreadable: \(String(describing: error), privacy: .public)")
            }
            let names: [UUID: String]
            do { names = try await objects.sourceFilenames(for: Set(items.compactMap(\.occurrence.objectID))) } catch {
                KalsmritikoshLog.ui.error("Scan review: document names unreadable: \(String(describing: error), privacy: .public)")
                names = [:]
            }
            var out: [Row] = []
            for item in items {
                var state: State = item.newestRevision?.state == .legacyUnverified ? .legacyUnverified : .unverified
                var outcome: TranscriptionPageOutcome?
                if item.isApproved {
                    state = .approved
                } else if item.occurrence.generation > 0,
                          let last = try await review.decisions(occurrenceID: item.occurrence.id).last, last.action == .hold {
                    outcome = outcomes[last.id]
                    state = outcome?.kind == .noReadableText ? .noReadableText : .onHold(reason: last.reason)
                }
                let name = item.occurrence.objectID.flatMap { names[$0] }
                    ?? String(localized: "A document", bundle: L10n.bundle)
                out.append(Row(occurrence: item.occurrence, revision: item.newestRevision, state: state, documentName: name, outcome: outcome,
                               receivedCopies: outcome?.kind == .betterCopyRequested ? copies[item.occurrence.id] ?? [] : []))
            }
            do {
                let notes = try await drafts.languageNotes(caseID: caseID, occurrences: out.map(\.occurrence), actor: actor)
                for i in out.indices { out[i].languageNote = notes[out[i].id] }
            } catch {
                KalsmritikoshLog.ui.error("Scan review: reading languages unreadable: \(String(describing: error), privacy: .public)")
            }
            if let caseLanguages { caseReadingLanguages = await caseLanguages(caseID) }
            await assessRisk(&out)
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
        outcomeAttempt = nil
        editorText = selected?.revision?.text ?? ""
        marks = selected?.revision?.regions ?? []
        pendingRegion = nil
        selectedLineID = nil
        selectedMarkID = nil
        markText = ""; markReason = ""; resolutionText = ""; noTextReason = ""
        editorSelection = NSRange(location: 0, length: 0)
        editorFocus = nil
        copyRequestText = selected.map(Self.copyRequestDescription) ?? ""
        await loadPage()
        await loadLines()
    }

    /// The first page waiting for review (or the first page).
    func reviewNext() async {
        await select((rows.first { $0.state.awaiting && $0.needsPerson } ?? rows.first { $0.state.awaiting } ?? rows.first)?.id)
    }

    // MARK: The risk rule (release list A3)

    /// Each reading still waiting is assessed under the case's rule; an unreadable assessment leaves it waiting.
    private func assessRisk(_ out: inout [Row]) async {
        do { checksEveryReading = try await risk.checksEveryReading(caseID: caseID) } catch {
            KalsmritikoshLog.ui.error("Scan review: the case's review rule is unreadable: \(String(describing: error), privacy: .public)")
            checksEveryReading = true
        }
        var kindsByVersion: [UUID: [String: MachineReadingRisk.PageKind]] = [:]
        var checksByVersion: [UUID: [String: MachineReadingRisk.ReadingVerdict]] = [:]
        for i in out.indices where out[i].state.awaiting {
            guard let object = out[i].occurrence.objectID else { continue }
            let version = out[i].occurrence.sourceVersionID
            do {
                if kindsByVersion[version] == nil { kindsByVersion[version] = try await risk.kinds(sourceVersionID: version) }
                if checksByVersion[version] == nil { checksByVersion[version] = try await risk.checks(sourceVersionID: version) }
                let a = try await risk.assess(caseID: caseID, objectID: object, sourceVersionID: version, span: out[i].occurrence.span,
                                              text: out[i].revision?.text, method: out[i].revision?.method.rawValue,
                                              strict: checksEveryReading, kinds: kindsByVersion[version],
                                              checks: checksByVersion[version])
                out[i].reasons = a.reasons
                out[i].assessed = true
            } catch {
                KalsmritikoshLog.ui.error("Scan review: a reading's risk is unreadable (it waits): \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Switch the case between checking every machine reading and the risk-based rule; the queue is read again.
    func setChecksEveryReading(_ on: Bool) async {
        do {
            try await risk.setChecksEveryReading(caseID: caseID, on, actor: actor)
            await load(register: false)
        } catch {
            KalsmritikoshLog.ui.error("Scan review: the case's review rule was not changed: \(String(describing: error), privacy: .public)")
            self.error = Self.message(error)
        }
    }

    /// Why a person checks a reading, in the reviewer's words.
    nonisolated static func reasonText(_ r: MachineReadingRisk.Reason) -> String {
        switch r {
        case .strictCase: return String(localized: "This case checks every machine reading.", bundle: L10n.bundle)
        case .usedInFinding: return String(localized: "A finding cites this reading.", bundle: L10n.bundle)
        case .uncertainMarks: return String(localized: "The reader marked words it could not read.", bundle: L10n.bundle)
        case .wrongLanguage: return String(localized: "It may have been read in the wrong language.", bundle: L10n.bundle)
        case .textLayerDisagrees: return String(localized: "The PDF's own text disagrees with what was recognised.", bundle: L10n.bundle)
        case .handwritten: return String(localized: "The AI judged the page handwritten.", bundle: L10n.bundle)
        case .mixedHandwriting: return String(localized: "The AI judged the page partly handwritten.", bundle: L10n.bundle)
        case .kindUnsure: return String(localized: "The AI could not tell whether the page is printed or handwritten.", bundle: L10n.bundle)
        case .notClassified: return String(localized: "Not judged printed or handwritten yet (this needs Online with your own key or plan).", bundle: L10n.bundle)
        case .aiFoundGarbled: return String(localized: "The AI found the Mac's reading garbled.", bundle: L10n.bundle)
        case .aiFoundWrongLanguage: return String(localized: "The AI found the Mac's reading in the wrong language.", bundle: L10n.bundle)
        case .aiReadingUnsure: return String(localized: "The AI could not tell whether the Mac's reading is right.", bundle: L10n.bundle)
        case .readingNotChecked: return String(localized: "The Mac's reading has not been checked against the page yet (this needs Online with your own key or plan).", bundle: L10n.bundle)
        case .lowSpeechConfidence: return String(localized: "The recording was not recognised clearly.", bundle: L10n.bundle)
        case .speechLanguageUnknown: return String(localized: "The recording's language was not known.", bundle: L10n.bundle)
        case .otherReading: return String(localized: "An AI's or a typed reading is always checked by a person.", bundle: L10n.bundle)
        }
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

    /// The editor holds text other than the reading shown (or the reviewer marked regions).
    var edited: Bool { editorText != (selected?.revision?.text ?? "") || marks != (selected?.revision?.regions ?? []) }
    /// The reading's own unresolved marks left in the editor's text, and the reviewer's unresolved crossed-out or unclear marks.
    var unresolvedMarks: Int { Self.unresolvedMarks(in: editorText) + marks.filter(\.blocksApproval).count }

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
            let regions = marks
            if let a = attempt, a.occurrenceID == row.id, a.revision.text == text, a.revision.regions == regions,
               a.baseGeneration == row.occurrence.generation {
                current = a
            } else {
                let shown = row.revision?.text ?? ""
                let reason = editReason.trimmingCharacters(in: .whitespacesAndNewlines)
                let edits = text == shown ? [] : [TranscriptionEdit(
                    original: shown, replacement: text,
                    reason: reason.isEmpty ? String(localized: "Corrected against the original page", bundle: L10n.bundle) : reason)]
                let saved = try await review.saveRevision(caseID: caseID, occurrenceID: row.id, text: text, parentRevisionID: row.revision?.id,
                                                          language: row.revision?.language, method: .reviewer, edits: edits, regions: regions,
                                                          pageChecked: true,
                                                          unresolvedCount: Self.unresolvedMarks(in: text) + regions.filter(\.blocksApproval).count,
                                                          actor: actor)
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

    /// "No readable text on this page": the page was checked (the whole-page check is required) and holds no readable
    /// text. Not an approval of text — the page stays out of the case's text, shown as "Checked: no readable text".
    var canRecordNoText: Bool {
        guard let row = selected, !busy, confirmed else { return false }
        return row.state != .approved && row.state != .noReadableText
    }

    func recordNoReadableText() async {
        guard let row = selected, canRecordNoText else { return }
        let typed = noTextReason.trimmingCharacters(in: .whitespacesAndNewlines)
        let reason = typed.isEmpty ? String(localized: "No readable text on this page", bundle: L10n.bundle) : typed
        await decideOutcome(row, kind: .noReadableText) { [review, caseID, actor] op in
            _ = try await review.recordNoReadableText(TranscriptionWithdrawalRequest(
                operationID: op, caseID: caseID, occurrenceID: row.id, action: .hold, baseGeneration: row.occurrence.generation,
                actor: actor, role: Self.role, reason: reason))
        }
        if error == nil { notice = String(localized: "Recorded: checked, no readable text. This page adds no text to the case.", bundle: L10n.bundle) }
    }

    /// "Request a better copy": the case's evidence request for this page (the description prefilled, editable) and the
    /// page put on hold until a better copy arrives — one transaction.
    var canRequestBetterCopy: Bool {
        guard let row = selected, !busy else { return false }
        return row.state != .approved && row.outcome?.kind != .betterCopyRequested
            && !copyRequestText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func requestBetterCopy() async {
        guard let row = selected, canRequestBetterCopy else { return }
        let description = copyRequestText.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = String(localized: "\(row.documentName), \(row.pageLabel)", bundle: L10n.bundle)
        let reason = String(localized: "Waiting for a better copy — the scan is unreadable", bundle: L10n.bundle)
        await decideOutcome(row, kind: .betterCopyRequested) { [review, caseID, actor] op in
            _ = try await review.requestBetterCopy(
                TranscriptionWithdrawalRequest(operationID: op, caseID: caseID, occurrenceID: row.id, action: .hold,
                                               baseGeneration: row.occurrence.generation, actor: actor, role: Self.role, reason: reason),
                details: EvidenceRequestDetails(description: description, items: [EvidenceRequestItemSpec(label: item)]))
        }
        if error == nil {
            notice = String(localized: "Better copy requested — the request is in the case's evidence requests; this page is on hold until a copy arrives.", bundle: L10n.bundle)
        }
    }

    private func decideOutcome(_ row: Row, kind: TranscriptionPageOutcomeKind, _ write: (UUID) async throws -> Void) async {
        busy = true
        error = nil
        notice = nil
        defer { busy = false }
        let op: UUID
        if let d = outcomeAttempt, d.occurrenceID == row.id, d.kind == kind, d.base == row.occurrence.generation {
            op = d.operationID
        } else {
            op = UUID()
            outcomeAttempt = (op, row.id, kind, row.occurrence.generation)
        }
        do {
            try await write(op)
            let text = editorText
            await load(register: false)
            await select(row.id)
            editorText = text
        } catch {
            KalsmritikoshLog.ui.error("Scan review: \(kind.rawValue, privacy: .public) not saved: \(String(describing: error), privacy: .public)")
            self.error = Self.message(error)
        }
    }

    /// "Review the new copy": the copy received against the page's request is offered to the case's reviewers (its
    /// machine readings registered) and its page with the same number — or its first page waiting — is opened.
    func reviewReceivedCopy() async {
        guard let row = selected, let copy = row.receivedCopies.first else { return }
        busy = true
        error = nil
        notice = nil
        var objectsOfCopy: [UUID] = copy.objectID.map { [$0] } ?? []
        do {
            if objectsOfCopy.isEmpty {
                objectsOfCopy = try await objects.sourceVersionsByObject(inSourceVersionIDs: [copy.sourceVersionID]).keys.sorted { $0.uuidString < $1.uuidString }
            }
            for object in objectsOfCopy {
                try await review.registerPendingReadings(caseID: caseID, objectID: object, sourceVersionID: copy.sourceVersionID)
            }
        } catch {
            KalsmritikoshLog.ui.error("Scan review: received copy not registered: \(String(describing: error), privacy: .public)")
            self.error = Self.message(error)
        }
        busy = false
        await load(register: false)
        let ofCopy = rows.filter { $0.occurrence.sourceVersionID == copy.sourceVersionID }
        if let target = ofCopy.first(where: { $0.occurrence.span == row.occurrence.span }) ?? ofCopy.first(where: { $0.state.awaiting }) ?? ofCopy.first {
            await select(target.id)
            notice = String(localized: "The new copy — compare it with the reading and approve it. The earlier page stays on hold.", bundle: L10n.bundle)
        } else if error == nil {
            notice = String(localized: "The new copy has no page waiting for a check: its text may need no check, or it has not been read yet. Open it from the case's documents.", bundle: L10n.bundle)
        }
    }

    static func copyRequestDescription(_ row: Row) -> String {
        let span = row.occurrence.span
        if span.kind == .page, span.end <= span.start {
            return String(localized: "Better copy of \(row.documentName), page \(Int(span.start)) — the scan is unreadable", bundle: L10n.bundle)
        }
        return String(localized: "Better copy of \(row.documentName), \(row.pageLabel) — the scan is unreadable", bundle: L10n.bundle)
    }

    // MARK: Reading language (D2 / D8)

    /// Two language codes name the same language ("hi-IN" and "hi"; "zh-Hans" and "zh-Hant" differ).
    nonisolated static func sameLanguage(_ a: String, _ b: String) -> Bool {
        let ba = ReadingLanguages.base(a), bb = ReadingLanguages.base(b)
        guard ba == bb else { return false }
        guard ba == "zh" else { return true }
        return (ReadingLanguages.scriptCode(a) ?? "Hans") == (ReadingLanguages.scriptCode(b) ?? "Hans")
    }

    /// A reading language as a person's choice ("hi-Deva-IN" → "hi"; "zh-Hant-TW" → "zh-Hant").
    nonisolated static func choiceCode(_ code: String) -> String {
        let b = ReadingLanguages.base(code)
        return b == "zh" ? "zh-" + (ReadingLanguages.scriptCode(code) ?? "Hans") : b
    }

    /// The languages "Read again in …" offers for a row: the one its text's script suggests, the case's, then the common
    /// ones — never one it was already read in.
    func readAgainLanguages(_ row: Row) -> [String] {
        var out: [String] = []
        let used = row.languageNote?.languages ?? []
        func add(_ code: String) {
            let c = Self.choiceCode(code)
            guard !out.contains(c), !used.contains(where: { Self.sameLanguage($0, c) }) else { return }
            out.append(c)
        }
        if let text = row.revision?.text, let s = ReadingLanguages.scriptLanguage(of: text) { add(s) }
        for l in caseReadingLanguages { add(l) }
        for l in CaseEvidenceLanguageSection.offered { add(l) }
        return out
    }

    /// The languages a row was read in, by name ("Hindi, English").
    static func languageNames(_ codes: [String]) -> String {
        codes.map(EvidenceLanguage.languageName).joined(separator: ", ")
    }

    /// The row's language line: what it was read in and why it may be wrong.
    static func languageLine(_ row: Row) -> String? {
        guard let note = row.languageNote else { return nil }
        let names = languageNames(note.languages)
        if note.recording {
            return note.languageKnown
                ? String(localized: "Transcribed in \(names).", bundle: L10n.bundle)
                : String(localized: "The recording's language was not stated, so it was transcribed in \(names) (this Mac's language). If it is in another language, read it again in that language.", bundle: L10n.bundle)
        }
        if note.retried && !note.suspect {
            return String(localized: "The first reading looked like the wrong language, so the page was read again; it was read in \(names). Compare it with the original.", bundle: L10n.bundle)
        }
        return names.isEmpty ? nil : String(localized: "Read in: \(names)", bundle: L10n.bundle)
    }

    /// "Read again in …": the source read again on this Mac with `language` first (the language is also confirmed for the
    /// source), then the queue is read again; the new reading is a new draft of the same page or piece.
    func readAgain(in language: String) async {
        guard let row = selected, let readAgainAction else { return }
        busy = true
        error = nil
        notice = nil
        let why = await readAgainAction(row.occurrence.sourceVersionID, language)
        busy = false
        if let why {
            error = why
            return
        }
        await load(register: true)
        await select(row.id)
        notice = String(localized: "Read again in \(EvidenceLanguage.languageName(language)). Compare the new reading with the original before you approve it.", bundle: L10n.bundle)
    }

    // MARK: Region marking

    /// One line the machine read, with its region on the page as shown.
    struct LineBox: Identifiable, Hashable {
        let id: String
        let text: String
        let region: TranscriptionRegion
    }

    /// The page's machine-read lines with a known place (empty: no place recorded — the reviewer locates the text).
    var lineBoxes: [LineBox] {
        lineRegions.compactMap { l in l.region(pageSize: pageSize).map { LineBox(id: l.id, text: l.text, region: $0) } }
    }

    private func loadLines() async {
        lineRegions = []
        guard let row = selected else { return }
        do {
            let lines = try await drafts.lineRegions(caseID: caseID, occurrence: row.occurrence, actor: actor)
            guard selectedID == row.id else { return }
            lineRegions = lines
        } catch {
            KalsmritikoshLog.ui.error("Scan review: line places unreadable: \(String(describing: error), privacy: .public)")
        }
    }

    /// The reviewer drew a rectangle (normalised, top-left). A tap (an empty rectangle) selects the line or mark under it.
    func drewRegion(_ region: TranscriptionRegion) {
        if region.isEmpty {
            let px = region.x, py = region.y
            if let mark = marks.last(where: { $0.region?.contains(x: px, y: py) == true }) {
                selectMark(mark.id)
            } else if let line = lineBoxes.first(where: { $0.region.contains(x: px, y: py) }) {
                selectLine(line.id)
            } else {
                pendingRegion = nil; selectedLineID = nil; selectedMarkID = nil
            }
            return
        }
        pendingRegion = region
        selectedLineID = nil
        selectedMarkID = nil
    }

    func clearPendingRegion() { pendingRegion = nil }

    /// A line box chosen: its text is selected in the reading (when the reading holds it).
    func selectLine(_ id: String) {
        selectedLineID = id
        selectedMarkID = nil
        pendingRegion = nil
        guard let line = lineBoxes.first(where: { $0.id == id }) else { return }
        let range = (editorText as NSString).range(of: line.text.trimmingCharacters(in: .whitespacesAndNewlines))
        if range.location != NSNotFound { editorFocus = (range, UUID()) }
    }

    func selectMark(_ id: UUID) {
        selectedMarkID = id
        selectedLineID = nil
        pendingRegion = nil
        resolutionText = ""
        guard let mark = marks.first(where: { $0.id == id }) else { return }
        let words = mark.resolution.flatMap { $0.isEmpty ? nil : $0 } ?? mark.text
        let range = words.isEmpty ? NSRange(location: NSNotFound, length: 0) : (editorText as NSString).range(of: words)
        if range.location != NSNotFound { editorFocus = (range, UUID()) }
    }

    /// The editor's selection moved: the line (or mark) whose words hold the caret lights on the page.
    func editorSelectionChanged(_ range: NSRange) {
        editorSelection = range
        let ns = editorText as NSString
        guard range.location != NSNotFound, range.location <= ns.length else { return }
        let paragraph = ns.paragraphRange(for: NSRange(location: min(range.location, max(ns.length - 1, 0)), length: 0))
        let lineText = ns.substring(with: paragraph).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lineText.isEmpty else { return }
        if let mark = marks.last(where: { m in
            let w = m.resolution.flatMap { $0.isEmpty ? nil : $0 } ?? m.text
            return !w.isEmpty && lineText.contains(w) && m.region != nil
        }) {
            selectedMarkID = mark.id; selectedLineID = nil
        } else if let line = lineBoxes.first(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == lineText })
                    ?? lineBoxes.first(where: { lineText.contains($0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }) {
            selectedLineID = line.id; selectedMarkID = nil
        }
    }

    /// The region a new mark is about: the drawn rectangle, else the chosen line's box (nil: the whole page).
    var markRegion: TranscriptionRegion? {
        pendingRegion ?? selectedLineID.flatMap { id in lineBoxes.first { $0.id == id }?.region }
    }

    /// The words a new mark is about: typed, else the editor's selection, else the chosen line's words.
    private var markWords: String {
        let typed = markText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { return typed }
        let ns = editorText as NSString
        if editorSelection.location != NSNotFound, editorSelection.length > 0, NSMaxRange(editorSelection) <= ns.length {
            return ns.substring(with: editorSelection)
        }
        return selectedLineID.flatMap { id in lineBoxes.first { $0.id == id }?.text.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
    }

    /// Whether the reviewer has chosen something to mark (a drawn region, a line, or words in the reading).
    var canMark: Bool { !busy && (pendingRegion != nil || selectedLineID != nil || editorSelection.length > 0) }

    /// Make a mark of `kind` on the chosen region. "Missed text" adds its words at the caret (or at the end);
    /// "Spurious text" removes its words from the reading and needs a reason; "Crossed out" and "Unclear" stay unresolved
    /// (blocking approval) until resolved. Returns why it could not be made (nil: made).
    @discardableResult
    func addMark(_ kind: TranscriptionRegionMark.Kind) -> String? {
        guard canMark || kind == .missedText else { return fail(String(localized: "Draw a region on the page, choose a line or select words in the reading first.", bundle: L10n.bundle)) }
        let words = markWords
        let reason = markReason.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = editorText as NSString
        switch kind {
        case .missedText:
            let typed = markText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !typed.isEmpty else { return fail(String(localized: "Type the words the reading left out.", bundle: L10n.bundle)) }
            let at = editorSelection.location != NSNotFound && editorSelection.location <= ns.length && editorSelection.length == 0
                ? editorSelection.location : ns.length
            let before = at > 0 ? ns.substring(with: NSRange(location: at - 1, length: 1)) : "\n"
            let insert = (before == "\n" ? "" : "\n") + typed + (at < ns.length ? "\n" : "")
            editorText = ns.replacingCharacters(in: NSRange(location: at, length: 0), with: insert)
            marks.append(TranscriptionRegionMark(kind: .missedText, region: markRegion, text: typed, reason: reason, lineID: selectedLineID))
        case .spuriousText:
            guard !words.isEmpty else { return fail(String(localized: "Select the words to remove in the reading, or choose their line.", bundle: L10n.bundle)) }
            guard !reason.isEmpty else { return fail(String(localized: "Give the reason these words are not on the page.", bundle: L10n.bundle)) }
            let range = editorSelection.length > 0 && ns.substring(with: editorSelection) == words ? editorSelection : ns.range(of: words)
            guard range.location != NSNotFound else { return fail(String(localized: "Those words are not in the reading.", bundle: L10n.bundle)) }
            var out = ns.replacingCharacters(in: range, with: "")
            out = out.replacingOccurrences(of: "\n\n\n", with: "\n\n")
            editorText = out
            marks.append(TranscriptionRegionMark(kind: .spuriousText, region: markRegion, text: words, reason: reason, lineID: selectedLineID))
        case .crossedOut, .unclear:
            marks.append(TranscriptionRegionMark(kind: kind, region: markRegion, text: words, reason: reason, lineID: selectedLineID))
        }
        selectedMarkID = marks.last?.id
        pendingRegion = nil
        markText = ""; markReason = ""
        error = nil
        return nil
    }

    /// Resolve a crossed-out or unclear mark. Crossed out: the struck words as read (empty: they cannot be read) are kept
    /// visible in the reading as "[crossed out: …]" in place of the words the machine read there. Unclear: the words on the
    /// original replace the unclear words (required — a part that cannot be read keeps the page on hold).
    @discardableResult
    func resolveMark(_ id: UUID) -> String? {
        guard let i = marks.firstIndex(where: { $0.id == id }), marks[i].blocksApproval else { return nil }
        let mark = marks[i]
        let words = resolutionText.trimmingCharacters(in: .whitespacesAndNewlines)
        let replacement: String
        switch mark.kind {
        case .crossedOut:
            // A transcription convention kept in the source's text, like [illegible] — not translated.
            replacement = words.isEmpty ? "[crossed out]" : "[crossed out: \(words)]"
        case .unclear:
            guard !words.isEmpty else {
                return fail(String(localized: "Type the words the original shows. If they cannot be read, hold the page or request a better copy.", bundle: L10n.bundle))
            }
            replacement = words
        case .missedText, .spuriousText:
            return nil
        }
        let ns = editorText as NSString
        let range = mark.text.isEmpty ? NSRange(location: NSNotFound, length: 0) : ns.range(of: mark.text)
        if range.location != NSNotFound {
            editorText = ns.replacingCharacters(in: range, with: replacement)
        } else {
            editorText = editorText.isEmpty || editorText.hasSuffix("\n") ? editorText + replacement : editorText + "\n" + replacement
        }
        marks[i] = mark.resolved(replacement)
        resolutionText = ""
        error = nil
        return nil
    }

    /// Take a mark off (its change to the text stays — edit the text if it should go too).
    func removeMark(_ id: UUID) {
        marks.removeAll { $0.id == id }
        if selectedMarkID == id { selectedMarkID = nil }
    }

    private func fail(_ message: String) -> String {
        error = message
        return message
    }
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
        pageSize = nil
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
        pageSize = Self.pageSize(file, page: page)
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

    /// A PDF page's size in points (its media box) — the space its recorded line boxes are in. Nil for a picture.
    static func pageSize(_ file: ScanReviewOriginal, page: Int) -> CGSize? {
        guard file.type == .pdf, let doc = PDFDocument(data: file.data), page >= 1, page <= doc.pageCount, let p = doc.page(at: page - 1) else { return nil }
        let b = p.bounds(for: .mediaBox)
        return b.width > 0 && b.height > 0 ? b.size : nil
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
    static func unresolvedMarks(in text: String) -> Int { TranscriptionReviewPolicy.unresolvedMarks(in: text) }

    static func markLabel(_ kind: TranscriptionRegionMark.Kind) -> String {
        switch kind {
        case .missedText: return String(localized: "Missed text", bundle: L10n.bundle)
        case .spuriousText: return String(localized: "Spurious text", bundle: L10n.bundle)
        case .crossedOut: return String(localized: "Crossed out", bundle: L10n.bundle)
        case .unclear: return String(localized: "Unclear", bundle: L10n.bundle)
        }
    }

    static func markSymbol(_ kind: TranscriptionRegionMark.Kind) -> String {
        switch kind {
        case .missedText: return "text.badge.plus"
        case .spuriousText: return "text.badge.minus"
        case .crossedOut: return "strikethrough"
        case .unclear: return "questionmark.square.dashed"
        }
    }

    static func message(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
