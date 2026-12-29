//
//  CaseContradictionsSection.swift
//  Kalsmritikosh
//
//  P3 — the case file's contradictions: "Find contradictions" compares this case's own documents by the
//  rules on the Mac, then — when AI is set up — opens the one AI entry, "Look for conflicts with AI…" (owner
//  request 2026-11-16: one AI conflict path; every quote it gives checked against the documents). Each
//  contradiction shows its statements verbatim, each with "Open source" at its words — never averaged,
//  never resolved.
//
//  P0-C 3–4 / P1-A (owner's implementation plan 2026-11-04): the review happens HERE — a list of the
//  case's contradictions beside the selected one's detail; Confirm, Dismiss (with a reason) or Defer,
//  recorded through InvestigationContradictionGapService against the version of both documents. An
//  unchanged rerun keeps the decision; a revised document reopens it and says which. The history stays.
//  A confirmed item can be added to the chronology or the report without retyping (JobResultHandoff).
//  The selection, filter and search come back when the case is reopened (CaseWorkspaceState).
//

import SwiftUI
import os

/// The case's shared workspace preferences (one per open case file); every change is saved at once.
@MainActor @Observable
final class CaseWorkspaceHolder {
    let caseID: UUID
    @ObservationIgnored private let defaults: UserDefaults
    var state: CaseWorkspaceState {
        didSet { if state != oldValue { CaseWorkspaceStore.save(state, caseID: caseID, defaults: defaults) } }
    }
    init(caseID: UUID, defaults: UserDefaults) {
        self.caseID = caseID; self.defaults = defaults
        self.state = CaseWorkspaceStore.load(caseID: caseID, defaults: defaults)
    }
}

/// The contradiction review list and its decision draft (testable without a view).
@MainActor @Observable
final class CaseContradictionReviewModel {
    let caseID: UUID
    let workspace: CaseWorkspaceHolder
    private(set) var items: [CaseContradictionReviewItem] = []
    /// Document names (knowledge object → file name).
    var names: [UUID: String] = [:]
    var loaded = false
    var busy = false
    var lastRun: String?
    /// Whether the last "Find contradictions" could not run (then it is not recorded as a check made).
    var lastCheckFailed = false
    /// SEARCH-13 — where "Compare the next documents" continues from (nil: nothing left, or not known).
    var continuation: Int?
    /// The rules' run of the last "Find contradictions", handed to the AI look that follows it (the service reuses it only
    /// while the case's documents are unchanged) and then cleared.
    private var lastRulesRun: CaseContradictionRun?
    /// SEARCH-13: the structured receipt of the last run, logged beside its line.
    private(set) var lastReceipt: CaseContradictionReceipt?
    var error: String?
    var notice: String?
    /// The decision draft for the selected item.
    var draftReason: CaseReviewReason?
    var draftNote = ""
    /// Owner request 2026-11-16 — each conflict's detail (open kind, who found it, every side, the AI's explanation).
    var details: [UUID: CaseConflictDetail] = [:]
    /// The kind shown (nil: every kind), by its stored value.
    var kindFilter: String?
    /// What "Look for conflicts with AI…" would do now (read before it runs; nil until read).
    var aiPreview: AIConflictScanPreview?
    /// Why reading that preview failed (nil: it was read, or not yet tried). A failure is never shown as "AI is off".
    var aiPreviewFailure: String?
    /// What the last AI look did, and what it checked.
    var aiRunText: String?
    var aiCoverage: String?
    /// W4 (owner 2026-12-18) — where the case's automatic comparison stands, and the receipt of the last check (restored
    /// from the case log when the case is opened). Only a completed comparison may state a negative result.
    private(set) var checkState: AIConflictCheckState?
    private(set) var checkRecord: AIConflictCheckRecord?
    /// A check outcome waiting to be written to the case log (taken once by the view, which owns the log).
    private var pendingCheckRecord: AIConflictCheckRecord?
    /// Whether the last "Find contradictions" ran the (retired) rules — only then is it a comparison by the rules.
    private(set) var rulesRan = false

    init(caseID: UUID, workspace: CaseWorkspaceHolder) { self.caseID = caseID; self.workspace = workspace }

    // MARK: W4 — the comparison's states

    func apply(_ event: AIConflictCheckState.Event) { checkState = AIConflictCheckState.next(checkState, event) }

    /// The check outcome to log, once.
    func takePendingCheckRecord() -> AIConflictCheckRecord? {
        defer { pendingCheckRecord = nil }
        return pendingCheckRecord
    }

    private func settle(_ record: AIConflictCheckRecord) {
        checkRecord = record
        pendingCheckRecord = record
    }

    /// The sheet was closed without "Run the look": declined, recorded as such (never as a check made).
    func declineAILook(at date: Date = Date()) {
        guard checkState == .awaitingConsent else { return }
        apply(.declined)
        settle(AIConflictCheckRecord(state: .declined, outcome: AIConflictScanRun.Outcome.declined.rawValue, at: date,
                                     reason: String(localized: "You closed the look without running it. Nothing was sent.", bundle: L10n.bundle),
                                     documentsInCase: aiPreview?.documentsInCase))
    }

    /// The case log's last check, then whether the case's documents still are the set it compared.
    func restoreCheck(from actions: [CaseAction]) {
        guard checkState != .running, let record = AIConflictCheckRecord.latest(in: actions) else { return }
        checkRecord = record
        checkState = record.state
        markStaleIfDocumentsChanged()
    }

    /// A completed or partial comparison over another document set than the case's now is out of date.
    func markStaleIfDocumentsChanged() {
        guard let record = checkRecord, record.state == .completed || record.state == .partial,
              let now = aiPreview?.fingerprint, let then = record.fingerprint, now != then else { return }
        checkRecord = record.markedStale()
        apply(.documentsChanged)
    }

    /// What the empty list says: a negative result only after a real, complete comparison; otherwise that none ran.
    var emptyListText: String {
        if rulesRan, checkState?.compared != true {
            return String(localized: "No contradictions found by the checks run. That does not prove the documents agree.", bundle: L10n.bundle)
        }
        // D1 (nine-persona run 2026-12-19, owner 2026-12-20): a comparison whose every proposal was rejected found nothing it
        // could confirm — never "no conflict identified", which reads as a clean result.
        let unconfirmed = checkRecord.flatMap { $0.state == checkState ? Self.unconfirmedText($0) : nil }
        switch checkState {
        case .completed?:
            if let unconfirmed { return unconfirmed }
            return String(localized: "No conflict identified in the reviewed material.", bundle: L10n.bundle,
                          comment: "After a completed automatic comparison found nothing; the scope (what was and was not compared) follows.")
        case .partial?:
            if let unconfirmed {
                return Self.sentences(unconfirmed, String(localized: "The comparison did not finish, so this is not a result for the whole case.", bundle: L10n.bundle))
            }
            return String(localized: "No conflict identified in the part that was compared — the comparison did not finish, so this is not a result for the whole case.", bundle: L10n.bundle)
        case .stale?:
            return String(localized: "No automatic comparison covers the documents as they are now: they changed after the last comparison.", bundle: L10n.bundle)
        default:
            return String(localized: "No automatic comparison ran.", bundle: L10n.bundle,
                          comment: "The case's documents have not been compared for conflicts (AI unavailable, declined, failed or not run yet).")
        }
    }

    /// One line naming where the comparison stands (nil before anything happened).
    var checkStateLine: String? {
        guard let state = checkState else { return nil }
        let why = checkRecord?.state == state ? checkRecord?.reason : nil
        let head: String
        switch state {
        case .unavailable: head = String(localized: "Automatic comparison: not available — nothing was sent.", bundle: L10n.bundle)
        case .awaitingConsent: head = String(localized: "Automatic comparison: waiting for you to check what would be sent and choose “Run the look”.", bundle: L10n.bundle)
        case .declined: head = String(localized: "Automatic comparison: declined — nothing was sent.", bundle: L10n.bundle)
        case .running: head = String(localized: "Automatic comparison: running…", bundle: L10n.bundle)
        case .interrupted: head = String(localized: "Automatic comparison: stopped before it finished — what came back is kept; the next look continues.", bundle: L10n.bundle)
        case .failed:
            head = checkRecord?.outcome == AIConflictScanRun.Outcome.refused.rawValue
                ? String(localized: "Automatic comparison: blocked — nothing from the AI was stored.", bundle: L10n.bundle)
                : String(localized: "Automatic comparison: failed — nothing from the AI was stored.", bundle: L10n.bundle)
        case .partial: head = String(localized: "Automatic comparison: incomplete — not every part was compared.", bundle: L10n.bundle)
        case .completed: head = String(localized: "Automatic comparison: completed.", bundle: L10n.bundle)
        case .stale: head = String(localized: "Automatic comparison: out of date — the case's documents changed since.", bundle: L10n.bundle)
        }
        guard state != .completed, let why, !why.isEmpty else { return head }
        return Self.sentences(head, why)
    }

    /// The comparison's scope: what was compared and what was not, by name (empty when nothing was compared).
    var scopeLines: [String] {
        guard let r = checkRecord, r.state.compared else { return [] }
        var lines: [String] = []
        let total = r.documentsInCase.map(String.init) ?? "?"
        lines.append(String(localized: "Documents compared: \(r.compared.count) of \(total) — \(Self.names(r.compared)).", bundle: L10n.bundle,
                            comment: "Scope of a conflict comparison: documents compared, the case's document count, their names."))
        if !r.withheld.isEmpty {
            lines.append(String(localized: "Not compared (withheld, never sent): \(Self.excluded(r.withheld)).", bundle: L10n.bundle))
        }
        if !r.notReadable.isEmpty {
            lines.append(String(localized: "Not compared (not readable on this Mac, or pages with no text): \(Self.excluded(r.notReadable)).", bundle: L10n.bundle))
        }
        if r.rejected > 0 {
            let reasons = r.rejectionReasons.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
                .prefix(4).map { "\($0.key) (\($0.value))" }.joined(separator: "; ")
            lines.append(String(localized: "AI proposals: \(r.proposed); kept with their quotes located: \(r.stored); not kept: \(r.rejected) — \(reasons).", bundle: L10n.bundle,
                                comment: "Counts of the AI's proposals, then the reasons the rejected ones were not kept, each with its count."))
        }
        return lines
    }

    /// D1 — the empty list's headline when the AI proposed conflicts and none was kept (every one rejected by the check against
    /// its document); nil when nothing was rejected or something was kept. When every rejection is a quote not found word for
    /// word, it says so; otherwise the reasons are in the scope lines below.
    nonisolated static func unconfirmedText(_ r: AIConflictCheckRecord) -> String? {
        guard r.rejected > 0, r.stored == 0 else { return nil }
        let quoteKeys = r.rejectionReasons.keys.filter { $0.hasPrefix("quote not found word for word") }
        let allQuotes = !r.rejectionReasons.isEmpty && quoteKeys.count == r.rejectionReasons.count
        switch (r.rejected == 1, allQuotes) {
        case (true, true):
            return String(localized: "No conflict could be confirmed: the AI's one proposal did not match its documents word for word. This does not show that the documents agree.", bundle: L10n.bundle)
        case (false, true):
            return String(localized: "No conflict could be confirmed: \(r.rejected) proposals did not match their documents word for word. This does not show that the documents agree.", bundle: L10n.bundle,
                          comment: "After an automatic comparison in which every AI proposal (two or more) was rejected because its quotes were not found in the documents.")
        case (true, false):
            return String(localized: "No conflict could be confirmed: the AI's one proposal did not pass the check against its documents (the reason is below). This does not show that the documents agree.", bundle: L10n.bundle)
        case (false, false):
            return String(localized: "No conflict could be confirmed: \(r.rejected) proposals did not pass the check against their documents (the reasons are below). This does not show that the documents agree.", bundle: L10n.bundle,
                          comment: "After an automatic comparison in which every AI proposal (two or more) was rejected; the reasons follow in the scope lines.")
        }
    }

    nonisolated static func names(_ list: [String]) -> String {
        list.isEmpty ? "—" : list.prefix(8).joined(separator: ", ") + (list.count > 8 ? " …" : "")
    }

    nonisolated static func excluded(_ list: [AIConflictCheckRecord.Excluded]) -> String {
        list.prefix(8).map { "\($0.name) — \($0.reason)" }.joined(separator: "; ") + (list.count > 8 ? " …" : "")
    }

    var selectedID: UUID? {
        get { workspace.state.selectedContradictionID }
        set {
            guard newValue != workspace.state.selectedContradictionID else { return }
            workspace.state.selectedContradictionID = newValue
            draftReason = nil; draftNote = ""
        }
    }
    var filter: CaseReviewFilter {
        get { workspace.state.contradictionFilter }
        set { workspace.state.contradictionFilter = newValue }
    }
    var search: String {
        get { workspace.state.contradictionSearch }
        set { workspace.state.contradictionSearch = newValue }
    }

    /// The listed items: the filter, then the search words (summary, both quotes, document names).
    var visible: [CaseContradictionReviewItem] {
        let words = search.lowercased().split(separator: " ").map(String.init)
        return items.filter { item in
            if let k = kindFilter, kind(of: item).storageValue != k { return false }
            switch filter {
            case .awaiting: if !item.status.awaitingReview { return false }
            case .decided: if item.status.awaitingReview { return false }
            case .all: break
            }
            guard !words.isEmpty else { return true }
            let c = item.contradiction
            let hay = ([JobResultHandoff.reviewText(c), c.claimA, c.claimB]
                       + [c.evidenceA, c.evidenceB].compactMap { $0.flatMap { names[$0] } }).joined(separator: " ").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }
    var selected: CaseContradictionReviewItem? { items.first { $0.id == selectedID } }

    /// The item's kind: its detail's open kind, else what the check or the scan recorded.
    func kind(of item: CaseContradictionReviewItem) -> ConflictKind {
        details[item.id]?.kind ?? ConflictKind.of(item.contradiction)
    }
    /// The kinds the case's items have, for the filter.
    var kindsPresent: [ConflictKind] {
        var seen = Set<String>(), out: [ConflictKind] = []
        for item in items {
            let k = kind(of: item)
            if seen.insert(k.storageValue).inserted { out.append(k) }
        }
        return out.sorted { $0.displayName < $1.displayName }
    }
    /// Who found the item, as the label shown (AI-49: "Found by AI · quote checked", or "Hint (rule-made, not checked)").
    func foundByLabel(_ item: CaseContradictionReviewItem) -> String {
        InvestigationContradictionGapService.foundBy(item.contradiction, detail: details[item.id])?.label ?? AIFindingLabels.hint
    }
    /// An AI finding not yet confirmed is a proposal, never a finding of fact.
    func isAIProposal(_ item: CaseContradictionReviewItem) -> Bool {
        InvestigationContradictionGapService.foundBy(item.contradiction, detail: details[item.id]) == .ai && item.status.current != .confirmed
    }
    /// W4 — how far the item has been checked (nil: a rule hint, which is not an AI conflict).
    func evidenceLevel(_ item: CaseContradictionReviewItem) -> ConflictEvidenceLevel? {
        ConflictEvidenceLevel.of(foundBy: InvestigationContradictionGapService.foundBy(item.contradiction, detail: details[item.id]),
                                 confirmed: item.status.current == .confirmed)
    }
    var awaitingCount: Int { items.filter { $0.status.awaitingReview }.count }
    var reopenedCount: Int { items.filter { $0.status.isReopened }.count }

    /// Move the selection through the listed items (keyboard review).
    func move(_ step: Int) {
        let list = visible
        guard !list.isEmpty else { return }
        guard let i = list.firstIndex(where: { $0.id == selectedID }) else { selectedID = list.first?.id; return }
        selectedID = list[max(0, min(list.count - 1, i + step))].id
    }

    /// One review key (⌥⌘↓ ⌥⌘↑ ⌥⌘Y ⌥⌘N ⌥⌘L), from the Contradictions menu. The menu carries the keys so
    /// they work while the note field is being typed in (UI walk 2026-11-06: a button's key inside the
    /// page did not fire with the note field focused). A decision goes through `decide`, so a missing
    /// reason is said, never skipped; the note typed so far is kept with it.
    func perform(_ key: CaseReviewKey, desk: InvestigationContradictionGapService, objects: KnowledgeObjectRepository?,
                 actor: String, at date: Date = Date()) async {
        switch key {
        case .next: move(1)
        case .previous: move(-1)
        case .confirm, .dismiss, .deferIt:
            guard let decision = key.decision, !busy else { return }
            await decide(decision, desk: desk, objects: objects, actor: actor, at: date)
        }
    }

    /// Why the decision cannot be recorded yet (nil: it can).
    func problem(for decision: CaseReviewDecision) -> String? {
        if selected == nil { return String(localized: "Choose a contradiction in the list first.", bundle: L10n.bundle) }
        if decision == .dismissed, draftReason == nil { return String(localized: "Choose why you are dismissing it.", bundle: L10n.bundle) }
        if draftReason == .other, draftNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return String(localized: "Say why in the note.", bundle: L10n.bundle) }
        return nil
    }

    func load(desk: InvestigationContradictionGapService, objects: KnowledgeObjectRepository?) async {
        do {
            items = try await desk.contradictionReviewItems(caseID: caseID)
            do { details = try await desk.conflictDetails(caseID: caseID) } catch {
                KalsmritikoshLog.ui.error("Case conflict details load failed: \(String(describing: error), privacy: .public)")
                details = [:]
            }
            var ids = Set(items.flatMap { [$0.contradiction.evidenceA, $0.contradiction.evidenceB].compactMap { $0 } })
            for d in details.values { ids.formUnion(d.sides.map(\.objectID)) }
            if !ids.isEmpty, let objects { names = try await objects.sourceFilenames(for: ids) }
            loaded = true
            // Keep the remembered selection if it still exists; otherwise the first listed item.
            if selected == nil { workspace.state.selectedContradictionID = visible.first?.id }
        } catch {
            KalsmritikoshLog.ui.error("Case contradictions load failed: \(String(describing: error), privacy: .public)")
            self.error = String(localized: "The contradictions could not be read: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// Record the decision on the selected item, then reload. Returns the record (nil: refused).
    @discardableResult
    func decide(_ decision: CaseReviewDecision, desk: InvestigationContradictionGapService, objects: KnowledgeObjectRepository?,
                actor: String, at date: Date = Date()) async -> CaseReviewDecisionRecord? {
        if let why = problem(for: decision) { error = why; return nil }
        guard let item = selected else { return nil }
        busy = true; defer { busy = false }
        do {
            let record = try await desk.reviewContradiction(caseID: caseID, contradictionID: item.id, decision: decision, reason: draftReason,
                                                            note: draftNote, actor: actor, at: date)
            error = nil
            notice = String(localized: "\(decision.label): \(JobResultHandoff.reviewText(item.contradiction))", bundle: L10n.bundle)
            draftReason = nil; draftNote = ""
            let next = visible.first { $0.id != item.id && $0.status.awaitingReview }?.id
            await load(desk: desk, objects: objects)
            // Keyboard review: move on to the next item waiting for a decision.
            if filter == .awaiting, let next { workspace.state.selectedContradictionID = next }
            return record
        } catch {
            KalsmritikoshLog.ui.error("Contradiction decision failed: \(String(describing: error), privacy: .public)")
            self.error = String(localized: "Not recorded: \(error.localizedDescription)", bundle: L10n.bundle)
            return nil
        }
    }

    enum Destination { case chronology, report }

    /// Carry the selected confirmed item into the chronology or the report (both passages, the decision).
    func carry(_ to: Destination, caseFiles: CaseFileService, actor: String) async {
        guard let item = selected else { return }
        do {
            switch to {
            case .chronology: try await JobResultHandoff.addReviewedToChronology(item, caseFiles: caseFiles, actor: actor)
            case .report: try await JobResultHandoff.addReviewedToReport(item, caseFiles: caseFiles, actor: actor)
            }
            error = nil
            notice = to == .chronology ? "Added to the chronology with every side\u{2019}s passage." : "Selected for the report with every side\u{2019}s passage."
        } catch {
            KalsmritikoshLog.ui.error("Contradiction carry failed: \(String(describing: error), privacy: .public)")
            self.error = error.localizedDescription
        }
    }

    func setLastRun(_ text: String) { lastRun = text }

    /// "Find contradictions" (owner request 2026-11-16, one AI conflict path): the rules on this Mac, always; then, when
    /// AI is set up for this case, the same "Look for conflicts with AI…" sheet (what would be sent, the estimate) — nothing
    /// is sent until "Run the look". AI off: rules only, and the screen says so. Returns whether to show that sheet.
    @discardableResult
    func findContradictions(desk: InvestigationContradictionGapService, objects: KnowledgeObjectRepository?, startingAt: Int = 0) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            let run = try await desk.findContradictions(caseID: caseID, startingAt: startingAt)
            lastRun = Self.rulesRunText(run)
            // W4: with the rule finder switched off (the default) nothing was compared here — no rules receipt is kept.
            rulesRan = run.available && !run.rulesSwitchedOff
            lastRulesRun = run
            lastReceipt = rulesRan ? CaseContradictionReceipt(run, at: Date()) : nil
            continuation = run.continuation
            lastCheckFailed = false
            error = nil
        } catch {
            KalsmritikoshLog.ui.error("Find contradictions failed: \(String(describing: error), privacy: .public)")
            lastRun = String(localized: "The check could not run: \(error.localizedDescription)", bundle: L10n.bundle)
            lastRulesRun = nil
            lastReceipt = nil
            lastCheckFailed = true
            rulesRan = false
            await load(desk: desk, objects: objects)
            return false
        }
        await load(desk: desk, objects: objects)
        await loadAIPreview(desk: desk)
        let before: String = lastRun ?? ""
        if let failure = aiPreviewFailure {
            let after = String(localized: "The AI look could not be prepared — nothing was sent (\(failure))", bundle: L10n.bundle,
                               comment: "After the rules ran; the argument is why the AI look could not be prepared.")
            lastRun = Self.sentences(before, after)
            noteUnavailable(after)
            return false
        }
        guard let preview = aiPreview, preview.aiAvailable else {
            let off = aiPreview?.offReason ?? String(localized: "AI is off or not set up.", bundle: L10n.bundle)
            let after = rulesRan
                ? String(localized: "AI is off — nothing was sent (\(off)). The rules compare only labelled values; a conflict written in sentences needs AI.", bundle: L10n.bundle,
                         comment: "After the rules ran; the argument is why AI is off.")
                : String(localized: "AI is off — nothing was sent (\(off)). No automatic comparison ran.", bundle: L10n.bundle,
                         comment: "The rule finder is switched off and AI is off; the argument is why AI is off.")
            lastRun = Self.sentences(before, after)
            noteUnavailable(after)
            return false
        }
        let after = String(localized: "To look for conflicts of any kind with AI, check what would be sent and the estimate, then choose “Run the look”.", bundle: L10n.bundle)
        lastRun = Self.sentences(before, after)
        apply(.consentRequested)
        return true
    }

    /// W4 — AI cannot read the case now: recorded as "not available", never as a check made.
    private func noteUnavailable(_ why: String, at date: Date = Date()) {
        let before = checkState
        apply(.aiUnavailable)
        // A completed or partial comparison still stands; only a fresh "not available" is recorded.
        guard checkState == .unavailable, before != .unavailable || checkRecord?.reason != why else { return }
        settle(AIConflictCheckRecord(state: .unavailable, outcome: AIConflictScanRun.Outcome.aiOff.rawValue, at: date, reason: why,
                                     documentsInCase: aiPreview?.documentsInCase))
    }

    /// Complete sentences, one after another (each already in the interface language).
    nonisolated static func sentences(_ parts: String...) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// What the rules did, in plain words: complete sentences, each its own catalogue phrase.
    nonisolated static func rulesRunText(_ run: CaseContradictionRun) -> String {
        // AI-43 (owner 2026-11-23): the rules finder is switched off — the AI's look finds conflicts.
        if run.rulesSwitchedOff {
            return String(localized: "The rules no longer decide what is a conflict: use “Look for conflicts with AI…” — the AI finds conflicts and every quote is checked against its document.", bundle: L10n.bundle)
        }
        var parts: [String] = []
        let found = run.ruleFindings.count
        // Case plan 2026-11-16 (SEARCH-13): a run that compared fewer documents than the case holds says so.
        if run.startingAt > 0, let total = run.documentsInCase {
            let first = run.startingAt + 1
            let last = run.startingAt + run.documents
            parts.append(String(localized: "Compared documents \(first)–\(last) of this case's \(total) on this Mac: \(found) found by the rules.", bundle: L10n.bundle,
                                comment: "First and last document compared, the case's document count, and how many conflicts the rules found."))
            // SEARCH-14: earlier documents are compared with the page only where they share a subject with it.
            if run.carried == 0 {
                parts.append(String(localized: "No earlier document shares a name, record identifier or reference with this page, so no pair across pages was compared.", bundle: L10n.bundle))
            } else {
                parts.append(String(localized: "\(run.carried) earlier documents sharing a name, record identifier or reference with this page were compared with it (\(run.crossPageFindings) found that way); other pairs across pages are not compared.", bundle: L10n.bundle,
                                    comment: "First argument: earlier documents compared (plural forms); second: conflicts found that way."))
            }
        } else if let total = run.documentsInCase, total > run.documents {
            let other = total - run.documents
            parts.append(String(localized: "Compared \(run.documents) of this case's \(total) documents on this Mac (the other \(other) were not compared in this run): \(found) found by the rules.", bundle: L10n.bundle,
                                comment: "Documents compared, the case's document count, documents not compared, conflicts the rules found."))
        } else {
            parts.append(String(localized: "Compared \(run.documents) documents on this Mac: \(found) found by the rules.", bundle: L10n.bundle,
                                comment: "Documents compared (plural forms), then how many conflicts the rules found."))
        }
        if let q = run.orderedBy {
            let question = String(q.prefix(80))
            parts.append(String(localized: "Read in the order of the case question “\(question)” (documents matching its words first).", bundle: L10n.bundle))
        }
        if let compared = run.moneyMovementsCompared {
            parts.append(String(localized: "Against the case's money records (\(compared) money movements compared): \(run.moneyFindings) found.", bundle: L10n.bundle,
                                comment: "Money movements compared (plural forms), then how many conflicts were found against them."))
        } else {
            parts.append(String(localized: "The case's money records could not be read, so they were not compared.", bundle: L10n.bundle))
        }
        parts.append(String(localized: "Decisions already made are kept unless a document changed.", bundle: L10n.bundle))
        return PlatformWording.device(parts.joined(separator: " "))   // iPhone/iPad: "this device" (plural strings are not varied per device in the catalogue)
    }

    /// Read what "Look for conflicts with AI…" would do now (nothing is sent).
    func loadAIPreview(desk: InvestigationContradictionGapService) async {
        do {
            aiPreview = try await desk.aiConflictPreview(caseID: caseID)
            aiPreviewFailure = nil
            markStaleIfDocumentsChanged()
        } catch {
            KalsmritikoshLog.ui.error("AI conflict preview failed: \(String(describing: error), privacy: .public)")
            aiPreview = nil
            aiPreviewFailure = error.localizedDescription
        }
    }

    /// Run the look the person saw the estimate for, then reload.
    func runAILook(desk: InvestigationContradictionGapService, objects: KnowledgeObjectRepository?) async {
        guard let preview = aiPreview else { return }
        busy = true; defer { busy = false }
        let rulesRun = lastRulesRun
        lastRulesRun = nil
        apply(.started)
        do {
            let run = try await desk.lookForConflictsWithAI(caseID: caseID, preview: preview, rulesRun: rulesRun)
            aiRunText = run.message
            aiCoverage = run.coverage.isEmpty ? nil : run.coverage
            error = nil
            // W4: the run's own outcome decides the state; only a complete comparison is "completed".
            let record = AIConflictCheckRecord(run: run, documentsInCase: preview.documentsInCase, at: Date())
            apply(.finished(record.state))
            settle(record)
        } catch {
            KalsmritikoshLog.ui.error("AI conflict look failed: \(String(describing: error), privacy: .public)")
            aiRunText = String(localized: "The look could not run: \(error.localizedDescription)", bundle: L10n.bundle)
            apply(.finished(.failed))
            settle(AIConflictCheckRecord(state: .failed, outcome: AIConflictScanRun.Outcome.failed.rawValue, at: Date(),
                                         reason: aiRunText, documentsInCase: preview.documentsInCase))
        }
        await load(desk: desk, objects: objects)
        await loadAIPreview(desk: desk)
    }
}

struct CaseContradictionsSection: View {
    @Environment(AppState.self) private var appState
    @Environment(CaseFileModel.self) private var caseModel
    let caseID: UUID
    let closed: Bool
    @State private var running = false
    @State private var openSource: CitationOpenTarget?
    @State private var openedPassage: OpenedSource?
    @State private var showingAILook = false
    /// "Look" closes the sheet; the look starts once it has gone, so the case's AI permission is shown by the window
    /// (a window shows one sheet at a time). Audit 2026-12-15.
    @State private var runAILookAfterSheet = false

    private var model: CaseContradictionReviewModel { caseModel.review }

    var body: some View {
        @Bindable var model = model
        CaseSection(title: "Contradictions",
                    subtitle: "Statements in this case's documents that may not both be true — check each pair. Both sides are shown with their sources; nothing is averaged or decided for you.") {
            HStack {
                Button {
                    Task { await find() }
                } label: {
                    Label("Find contradictions", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                }
                .disabled(running || closed || appState.investigationContradictionGap == nil)
                .accessibilityIdentifier("case.contradictions.find")
                if let next = model.continuation {
                    Button("Compare the next documents") { Task { await find(startingAt: next) } }
                        .disabled(running || closed)
                        .caseMapControlHelp("Compare the next documents")
                        .accessibilityIdentifier("case.contradictions.next")
                }
                aiLookButton
                if running || model.busy { ProgressView().controlSize(.small) }
                Spacer()
                kindPicker
                Picker("Show", selection: $model.filter) {
                    ForEach(CaseReviewFilter.allCases) { Text($0.label).tag($0) }
                }
                .frame(maxWidth: 260)
                .accessibilityIdentifier("case.contradictions.filter")
                TextField("Search contradictions", text: $model.search)
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 200)
                    .accessibilityIdentifier("case.contradictions.search")
            }
            Text("Compares this case's documents with each other — never with documents outside the case. Choose an item, then Confirm, Dismiss (with a reason) or Defer; the decision is kept until one of its documents changes. Keys: ⌥⌘↓ and ⌥⌘↑ move through the list; ⌥⌘Y confirms, ⌥⌘N dismisses, ⌥⌘L defers.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            // Ease fixes A — what the rules look for, and what they do not, stated plainly.
            Text(rulesCoverageText)
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("case.contradictions.coverage")
            aiStatusLines
            if let lastRun = model.lastRun { Text(lastRun).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if let e = model.error { Text(e).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            else if let n = model.notice { Text(n).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if model.items.isEmpty {
                // W4: a negative result only after a real, complete comparison, with its scope; otherwise "No automatic
                // comparison ran".
                Text(model.emptyListText)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("case.contradictions.empty")
                ForEach(model.scopeLines, id: \.self) { line in
                    Text(line).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else if model.visible.isEmpty {
                Text(model.filter == .awaiting ? "Nothing is waiting for a decision. Choose “All” to see the decided items." : "No contradiction matches.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    list
                        .frame(width: 300, alignment: .topLeading)
                    Divider()
                    if let item = model.selected {
                        detail(item).frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading).layoutPriority(1)
                    } else {
                        Text("Choose a contradiction in the list.").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }
        // Keyboard review: the Contradictions menu's keys act on this section while it is on screen, also
        // while the note field has focus (a menu key equivalent is not taken by the text field).
        .focusedSceneValue(\.caseReview, CaseReviewCommandTarget { key in Task { await perform(key) } })
        .task(id: caseID) { await reload() }
        .sheet(isPresented: $showingAILook, onDismiss: {
            guard runAILookAfterSheet else {
                // W4: closed without "Run the look" — declined, recorded as such (never as a check made).
                model.declineAILook()
                Task { await logCheckOutcome() }
                return
            }
            runAILookAfterSheet = false
            Task { await runAILook() }
        }) { aiLookSheet }
        .sheet(item: $openSource) { target in CitationSourceSheet(target: target) { openSource = nil } }
        .sheet(item: $openedPassage) { opened in CitedPassageSheet(opened: opened) { openedPassage = nil } }
    }

    // MARK: AI look (owner request 2026-11-16)

    private var aiLookDisabledReason: String? {
        if closed { return String(localized: "The case is closed.", bundle: L10n.bundle) }
        if running || model.busy { return String(localized: "A check is running.", bundle: L10n.bundle) }
        if let failure = model.aiPreviewFailure { return String(localized: "Could not read whether AI is set up: \(failure)", bundle: L10n.bundle) }
        guard let p = model.aiPreview else { return String(localized: "Reading whether AI is set up…", bundle: L10n.bundle) }
        if p.aiAvailable { return nil }
        return p.offReason ?? String(localized: "AI is off.", bundle: L10n.bundle)
    }

    /// What the rules compare; with AI off it says so first ("AI is off; rules checked: …").
    private var rulesCoverageText: String {
        // W4: with the retired rule finder off (the default) the rules compare nothing — the caption never says they do.
        guard RetiredPaths.isOn(.ruleContradictions) else {
            if let p = model.aiPreview, p.aiOff { return p.coverageLine }
            return String(localized: "The rule finder is switched off: conflicts are proposed only by “Look for conflicts with AI…”, and every quote it gives is checked against its document.", bundle: L10n.bundle)
        }
        guard let p = model.aiPreview, p.aiOff else { return CaseContradictionFinder.ruleCoverage }
        return p.coverageLine
    }

    private var aiLookButton: some View {
        Button {
            Task {
                guard let desk = appState.investigationContradictionGap else { return }
                await model.loadAIPreview(desk: desk)
                showingAILook = model.aiPreview?.aiAvailable == true
                if showingAILook { model.apply(.consentRequested) }
            }
        } label: {
            Label("Look for conflicts with AI…", systemImage: "sparkle.magnifyingglass")
        }
        .disabled(reason: aiLookDisabledReason, remedy: "Set up AI in Settings ▸ Online (a plan or your own key), then allow it for this case. The rules work without it.")
        .accessibilityIdentifier("case.contradictions.ai")
        .caseMapControlHelp("Look for conflicts with AI…")
    }

    @ViewBuilder private var aiLookSheet: some View {
        if let preview = model.aiPreview {
            AIConflictLookSheet(preview: preview, onRun: {
                runAILookAfterSheet = true
                showingAILook = false
            }, onCancel: { showingAILook = false })
        }
    }

    private var kindPicker: some View {
        @Bindable var model = model
        return Picker("Kind", selection: $model.kindFilter) {
            Text("All kinds").tag(String?.none)
            ForEach(model.kindsPresent) { k in Text(k.displayName).tag(Optional(k.storageValue)) }
        }
        .frame(maxWidth: 240)
        .accessibilityIdentifier("case.contradictions.kind")
        .caseMapControlHelp("Kind")
    }

    @ViewBuilder private var aiStatusLines: some View {
        if let line = model.checkStateLine {
            Text(line).font(.caption.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("case.contradictions.ai.state")
        }
        if let p = model.aiPreview, !p.aiAvailable, let why = p.offReason {
            Text(why).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("case.contradictions.ai.off")
        }
        if let text = model.aiRunText {
            Text(text).font(.caption).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("case.contradictions.ai.result")
        }
        if let coverage = model.aiCoverage {
            Text(coverage).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func runAILook() async {
        guard let desk = appState.investigationContradictionGap else { return }
        await model.runAILook(desk: desk, objects: appState.objects)
        // W4: the look's own outcome is logged — "contradictions checked" (the completion receipt) only for a complete
        // comparison; declined, blocked, failed, interrupted and incomplete looks each under their own action.
        await logCheckOutcome()
        await caseModel.refreshGlance(appState)
    }

    /// Write the check outcome waiting in the model (if any) to the case log, with its receipt as the detail.
    private func logCheckOutcome() async {
        guard let record = model.takePendingCheckRecord(), let action = record.logAction else { return }
        do {
            try await appState.caseFiles?.file.logAction(caseID: caseID, action: action, detail: record.json, actor: InvestigatorProfile.name)
        } catch {
            KalsmritikoshLog.ui.error("Conflict check log failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(model.visible.count) listed · \(model.awaitingCount) waiting for a decision" + (model.reopenedCount > 0 ? " · \(model.reopenedCount) reopened" : ""))
                .font(.caption2).foregroundStyle(.secondary)
            ForEach(model.visible) { item in
                let isSelected = item.id == model.selectedID
                Button { model.selectedID = item.id } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(model.kind(of: item).displayName)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.tint.opacity(0.15), in: .capsule)
                            statusBadge(item.status)
                            Spacer(minLength: 0)
                        }
                        Text(Self.summary(item.contradiction)).font(.callout).lineLimit(3).multilineTextAlignment(.leading)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(isSelected ? Color.accentColor : .clear, lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(Self.summary(item.contradiction)). \(item.status.label(names: model.names))")
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier("case.contradictions.row")
            }
        }
    }

    private func statusBadge(_ status: CaseItemReviewStatus) -> some View {
        let (text, color): (String, Color) = status.isReopened ? ("Reopened", .orange)
            : status.current.map { ($0.label, $0 == .confirmed ? Color.green : $0 == .dismissed ? Color.secondary : Color.orange) } ?? ("Not reviewed", .blue)
        return Text(text).font(.caption2.weight(.medium)).foregroundStyle(color)
    }

    @ViewBuilder private func detail(_ item: CaseContradictionReviewItem) -> some View {
        @Bindable var model = model
        let c = item.contradiction
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(model.kind(of: item).displayName)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.tint.opacity(0.15), in: .capsule)
                Text(model.foundByLabel(item)).font(.caption2).foregroundStyle(.secondary)
                    .accessibilityIdentifier("case.contradictions.foundBy")
                Spacer()
            }
            if model.isAIProposal(item) {
                Label("Proposal from AI — not a finding until you confirm it.", systemImage: "sparkles")
                    .font(.caption).foregroundStyle(.orange)
                    .accessibilityIdentifier("case.contradictions.proposal")
            }
            if let level = model.evidenceLevel(item) {
                // W4 — how far it has been checked: quotes located in the extracted text is not a check against the original.
                Label(Self.levelText(level), systemImage: level == .confirmedByInvestigator ? "checkmark.seal" : "text.magnifyingglass")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("case.contradictions.level")
            }
            Text(Self.summary(c)).font(.callout.weight(.medium)).textSelection(.enabled)
            HStack(alignment: .top, spacing: 10) {
                side("A", quote: c.claimA, object: c.evidenceA, item: item, which: .a)
                side("B", quote: c.claimB, object: c.evidenceB, item: item, which: .b)
            }
            if let d = model.details[item.id] {
                ConflictDetailExtras(detail: d, extraSides: item.extraSides, names: model.names) { object, quote, version in
                    open(object, quote: quote, position: CaseSourcePosition(objectID: object, origin: .contradiction(id: item.id, side: .b), revision: version))
                }
            }
            Label(item.status.label(names: model.names), systemImage: item.status.isReopened ? "arrow.triangle.2.circlepath" : "checkmark.seal")
                .font(.caption).foregroundStyle(item.status.isReopened ? .orange : .secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("case.contradictions.status")
            Divider()
            Picker("Reason", selection: $model.draftReason) {
                Text("No reason chosen").tag(CaseReviewReason?.none)
                ForEach(CaseReviewReason.allCases) { Text($0.label).tag(Optional($0)) }
            }
            .frame(maxWidth: 380)
            .accessibilityHint("Needed to dismiss: why the two statements do not conflict, or why you cannot decide yet.")
            // UI walk 2026-11-06: typing a long note widened the page past the window. The field has a
            // fixed largest width and grows downwards (wraps) instead.
            TextField("Note (optional; needed for “Other”)", text: $model.draftNote, axis: .vertical)
                .lineLimit(1...4)
                .frame(maxWidth: 480, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("case.contradictions.note")
            HStack(spacing: 8) {
                decisionButton(.confirmed, ActionWords.confirmFinding,
                               hint: String(localized: "Records that these two statements conflict in this case — check both against their originals first. Key: ⌥⌘Y.", bundle: L10n.bundle))
                decisionButton(.dismissed, ActionWords.dismissFinding,   // "Dismiss" — the control name Help quotes
                               hint: String(localized: "Sets it aside for this case with the reason chosen. Neither document is changed. Key: ⌥⌘N.", bundle: L10n.bundle))
                decisionButton(.deferred, ActionWords.deferFinding,
                               hint: String(localized: "Keeps it waiting for a decision, with your note. Key: ⌥⌘L.", bundle: L10n.bundle))
                needMoreEvidenceButton
                Spacer()
            }
            Text("Dismissing needs a reason. A dismissal changes neither document; it is kept until one of them changes, then the item reopens.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if item.status.current == .confirmed, let caseFiles = appState.caseFiles {
                HStack(spacing: 8) {
                    Button("Add to chronology") { Task { await model.carry(.chronology, caseFiles: caseFiles, actor: caseModel.actor); await caseModel.load(appState) } }
                        .accessibilityHint("Adds this contradiction with both passages to the case chronology; nothing to retype.")
                    Button("Include in report") { Task { await model.carry(.report, caseFiles: caseFiles, actor: caseModel.actor); await caseModel.load(appState) } }
                        .accessibilityHint("Selects this contradiction, with both passages, for the case report.")
                    Spacer()
                }
                .disabled(closed)
            }
            if !item.status.history.isEmpty {
                DisclosureGroup("Decision history (\(item.status.history.count))") {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(item.status.history.reversed()) { d in
                            Text(d.summary).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.caption)
                .accessibilityIdentifier("case.contradictions.history")
            }
        }
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private func decisionButton(_ decision: CaseReviewDecision, _ title: String, hint: String) -> some View {
        Button(title) {
            guard let desk = appState.investigationContradictionGap else { return }
            Task {
                await model.decide(decision, desk: desk, objects: appState.objects, actor: caseModel.actor)
                await caseModel.refreshGlance(appState)
            }
        }
        .disabled(reason: closed ? "The case is closed." : model.busy ? "A decision is being recorded." : model.problem(for: decision),
                  remedy: closed ? "Reopen the case to record decisions." : nil)
        .accessibilityHint(hint)
        .accessibilityIdentifier("case.contradictions.\(decision.rawValue)")
    }

    /// Examined, and it cannot be settled on what is in the case yet: recorded as unresolved, with the note.
    private var needMoreEvidenceButton: some View {
        Button("Need more evidence") {
            guard let desk = appState.investigationContradictionGap else { return }
            if model.draftNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { model.draftNote = String(localized: "Needs more evidence.", bundle: L10n.bundle) }
            Task {
                await model.decide(.unresolved, desk: desk, objects: appState.objects, actor: caseModel.actor)
                await caseModel.refreshGlance(appState)
            }
        }
        .disabled(reason: closed ? "The case is closed." : model.busy ? "A decision is being recorded." : (model.selected == nil ? "Choose a contradiction in the list first." : nil),
                  remedy: closed ? "Reopen the case to record decisions." : nil)
        .accessibilityIdentifier("case.contradictions.unresolved")
        .caseMapControlHelp("Need more evidence")
    }

    private func side(_ title: String, quote: String, object: UUID?, item: CaseContradictionReviewItem,
                      which: CaseSourcePosition.Side) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            Text("\u{201C}\(quote)\u{201D}").font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if let object {
                Button {
                    open(object, quote: quote, position: CaseSourcePosition(objectID: object, origin: .contradiction(id: item.id, side: which),
                                                                           revision: item.currentVersions[object] ?? nil))
                } label: {
                    Label(model.names[object].map { "Open source — \($0)" } ?? "Open source", systemImage: "doc.text.magnifyingglass").font(.caption)
                }
                .buttonStyle(.platformLink)
                .accessibilityIdentifier("case.contradictions.open")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    nonisolated static func levelText(_ level: ConflictEvidenceLevel) -> String {
        switch level {
        case .aiProposal:
            return String(localized: "As the AI proposed it — not checked.", bundle: L10n.bundle)
        case .quoteLocatedInExtractedText:
            return String(localized: "Each quote was found word for word in the text read from its document — not yet checked against the original page. The text read may itself be a misreading: open each source to compare.", bundle: L10n.bundle)
        case .confirmedByInvestigator:
            return String(localized: "Confirmed by the investigator in review.", bundle: L10n.bundle)
        }
    }

    /// The description without the check's provenance marker (shown separately).
    nonisolated static func summary(_ c: Contradiction) -> String { JobResultHandoff.reviewText(c) }

    nonisolated static func provenanceText(_ c: Contradiction) -> String {
        switch CaseContradictionFinder.provenance(of: c) {
        case .rules?: return AIFindingLabels.hint
        case .aiRead?: return AIFindingLabels.ai
        case nil: return AIFindingLabels.hint
        }
    }

    private func perform(_ key: CaseReviewKey) async {
        guard let desk = appState.investigationContradictionGap else { return }
        if key.decision != nil, closed { model.error = String(localized: "The case is closed. Reopen the case to record decisions.", bundle: L10n.bundle); return }
        await model.perform(key, desk: desk, objects: appState.objects, actor: caseModel.actor)
        if key.decision != nil { await caseModel.refreshGlance(appState) }
    }

    private func reload() async {
        guard let desk = appState.investigationContradictionGap else { return }
        await model.load(desk: desk, objects: appState.objects)
        await model.loadAIPreview(desk: desk)
        // W4: the last check's receipt from the case log (and whether the documents changed since).
        do {
            if let actions = try await appState.caseFiles?.file.actions(caseID: caseID) { model.restoreCheck(from: actions) }
        } catch {
            KalsmritikoshLog.ui.error("Conflict check state not read: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func find(startingAt: Int = 0) async {
        guard let desk = appState.investigationContradictionGap else { return }
        running = true
        defer { running = false }
        let showAI = await model.findContradictions(desk: desk, objects: appState.objects, startingAt: startingAt)
        // A check that could not run is recorded as such, never as "contradictions checked" (which tells the overview the
        // case's documents were compared). W4 (owner 2026-12-18): with the rule finder switched off (the default) "Find
        // contradictions" compares nothing itself, so it writes no completion line — only the AI look's outcome is logged.
        do {
            if model.lastCheckFailed {
                try await appState.caseFiles?.file.logAction(caseID: caseID, action: "contradiction check failed", detail: model.lastRun, actor: InvestigatorProfile.name)
            } else if model.rulesRan {
                try await appState.caseFiles?.file.logAction(caseID: caseID, action: "contradictions checked", detail: model.lastRun, actor: InvestigatorProfile.name)
            }
            // SEARCH-13: the run's structured receipt beside its line (what was compared, in which order, which versions).
            if let receipt = model.lastReceipt {
                try await appState.caseFiles?.file.logAction(caseID: caseID, action: CaseContradictionReceipt.action, detail: receipt.json, actor: InvestigatorProfile.name)
            }
        }
        catch { KalsmritikoshLog.ui.error("Contradiction check log failed: \(error.localizedDescription, privacy: .public)") }
        await logCheckOutcome()
        await caseModel.refreshGlance(appState)
        if showAI { showingAILook = true }
    }

    private func open(_ objectID: UUID, quote: String, position: CaseSourcePosition) {
        // LB3 — only identifiers are remembered; the passage is read again from the ledger on return.
        caseModel.workspace.state.lastSource = position
        // SRC-01/SRC-08 — the version the side was read from (position.revision), or its passage labelled.
        Task { @MainActor in
            switch await CitedSourceOpening.resolve(appState, objectID: objectID, sourceVersionID: position.revision, quote: quote) {
            case .viewer(let target): openSource = target
            case .passage(let opened): openedPassage = opened
            }
        }
    }
}

// MARK: - Keyboard review from the menu bar

/// The contradiction review keys — one table for the Contradictions menu, its titles and the help text.
enum CaseReviewKey: String, CaseIterable, Identifiable {
    case next, previous, confirm, dismiss, deferIt
    var id: String { rawValue }
    var title: String {
        switch self {
        // GUI walk 2026-12-12: the menu showed these in English under a translated "Contradictions" menu — through the Shell
        // catalogue with stable keys, as the other menu words are.
        case .next: return String(localized: "menu.contradictions.next", defaultValue: "Next Contradiction", table: "Shell", bundle: L10n.bundle, comment: "Contradictions menu item.")
        case .previous: return String(localized: "menu.contradictions.previous", defaultValue: "Previous Contradiction", table: "Shell", bundle: L10n.bundle, comment: "Contradictions menu item.")
        case .confirm: return String(localized: "menu.contradictions.confirm", defaultValue: "Confirm Contradiction", table: "Shell", bundle: L10n.bundle, comment: "Contradictions menu item: mark the selected contradiction as confirmed.")
        case .dismiss: return String(localized: "menu.contradictions.dismiss", defaultValue: "Dismiss Contradiction", table: "Shell", bundle: L10n.bundle, comment: "Contradictions menu item: dismiss the selected contradiction as not a real conflict.")
        case .deferIt: return String(localized: "menu.contradictions.defer", defaultValue: "Defer Contradiction", table: "Shell", bundle: L10n.bundle, comment: "Contradictions menu item: decide the selected contradiction later.")
        }
    }
    var key: KeyEquivalent {
        switch self {
        case .next: return .downArrow
        case .previous: return .upArrow
        case .confirm: return "y"
        case .dismiss: return "n"
        case .deferIt: return "l"
        }
    }
    /// Always ⌥⌘.
    static let modifiers: EventModifiers = [.command, .option]
    var decision: CaseReviewDecision? {
        switch self {
        case .next, .previous: return nil
        case .confirm: return .confirmed
        case .dismiss: return .dismissed
        case .deferIt: return .deferred
        }
    }
}

/// What the open case's contradiction section offers the menu (nil when no such section is on screen).
struct CaseReviewCommandTarget {
    let perform: @MainActor (CaseReviewKey) -> Void
}

struct CaseReviewFocusKey: FocusedValueKey {
    typealias Value = CaseReviewCommandTarget
}

extension FocusedValues {
    var caseReview: CaseReviewCommandTarget? {
        get { self[CaseReviewFocusKey.self] }
        set { self[CaseReviewFocusKey.self] = newValue }
    }
}

/// The Contradictions menu (was "Case Review"; persona walk 2026-12-07 — it only acts on a case's contradictions): the review keys as menu key equivalents, so they work whichever control in the
/// window has focus — the note field included. Disabled when no case contradiction list is on screen.
struct CaseReviewCommands: Commands {
    @FocusedValue(\.caseReview) private var review

    var body: some Commands {
        CommandMenu("Contradictions") {
            ForEach(CaseReviewKey.allCases) { key in
                Button(key.title) { review?.perform(key) }
                    .keyboardShortcut(key.key, modifiers: CaseReviewKey.modifiers)
                    .disabled(review == nil)
            }
        }
    }
}
