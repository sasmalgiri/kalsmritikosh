//
//  AuditView.swift
//  Kalsmritikosh
//
//  The unified audit trail — a single read-only, newest-first feed of
//  everything that has happened to the data, merged from the two append-only
//  ledgers the app already keeps:
//    • chain-of-custody (custody_events): file acquired, hash computed /
//      verified / MISMATCH, exported, disclosed — tamper is surfaced, never
//      hidden;
//    • human decisions (fact_reviews): accept / reject / correct / merge /
//      split / … — every human edit is a row here (nothing is deleted, a
//      rejection is recorded as rejected).
//
//  Both substrates are append-only, so this view can never mislead: it shows
//  exactly what was recorded, in order. Human-in-loop actions taken elsewhere
//  in the app land in fact_reviews and appear here automatically.
//

import SwiftUI
import os

public struct AuditView: View {
    @Environment(AppState.self) private var appState

    @State private var entries: [AuditEntry] = []
    @State private var custodyCount = 0
    @State private var decisionCount = 0
    @State private var mismatchCount = 0
    @State private var loaded = false
    @State private var integrityStatus: String?
    @State private var integrityIntact = true
    @State private var verifying = false
    /// Map history (owner 2026-12-10) — parts of the trail that could not be read (named, never shown as empty).
    @State private var problems: [String] = []
    @State private var caseEventCount = 0
    /// "Check this case's record".
    @State private var cases: [(id: UUID, title: String)] = []
    @State private var checkCaseID: UUID?
    @State private var caseCheck: [String] = []
    @State private var caseCheckIntact = true
    @State private var checkingCase = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                integrityBar
                caseCheckBar
                summary
                ForEach(problems, id: \.self) { p in
                    Label(String(localized: "\(p). This is not an empty trail.", bundle: L10n.bundle, comment: "Audit trail: a part that could not be read; the argument names it"), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                }
                if mismatchCount > 0 { tamperBanner }
                if entries.isEmpty && loaded {
                    empty
                } else {
                    ForEach(entries) { row(for: $0) }
                }
            }
            .padding(20)
        }
        .navigationTitle("Audit")
        .task { await load() }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Audit trail")
                .font(Theme.display(24, .bold))
                .foregroundStyle(Theme.brandGradient())
            Text("A complete, append-only record of what happened to your data — every file acquisition and integrity check, and every human decision. Nothing here is editable or deletable; it is the receipt for the library.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .cardSurface(cornerRadius: 16, tint: Theme.brand)
    }

    // AUD-CHAIN — the tamper-evident integrity chain over both ledgers. The
    // button seals any new events, then re-verifies the whole chain end to end
    // and reports the first broken seal (or confirms it is intact).
    private var integrityBar: some View {
        HStack(spacing: 10) {
            Image(systemName: integrityIntact ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(integrityIntact ? .green : .red)
            VStack(alignment: .leading, spacing: 2) {
                Text("Integrity chain")
                    .font(.callout.weight(.semibold))
                Text(integrityStatus ?? "Each recorded event is linked to the one before it with a key kept in this Mac's Keychain. Verify to check whether sealed records changed since they were sealed — tamper-evident, not tamper-proof.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                Task { await verifyIntegrity() }
            } label: {
                if verifying { ProgressView().controlSize(.small) }
                else { Label("Verify integrity", systemImage: "checkmark.shield") }
            }
            .disabled(verifying)
            .guidance(GuidanceTip("Verify integrity",
                                  what: "Re-checks the library's integrity — content hashes and the custody chain — and reports any breaks.",
                                  enabledWhen: "Available when a verification isn't already running."),
                      enabled: !verifying)
        }
        .padding(12)
        .cardSurface(cornerRadius: 12, tint: integrityIntact ? Theme.brand : .red)
    }

    /// Map history — "Check this case's record": verifies the chain and says, for one case, how many of its events are sealed,
    /// waiting for the next seal, and whether anything was changed or removed.
    private var caseCheckBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: caseCheck.isEmpty ? "folder.badge.questionmark" : (caseCheckIntact ? "checkmark.seal" : "exclamationmark.triangle.fill"))
                    .foregroundStyle(caseCheck.isEmpty ? Color.secondary : (caseCheckIntact ? Color.green : Color.red))
                    .accessibilityHidden(true)
                Text("One case's record").font(.callout.weight(.semibold))
                Picker("Case", selection: $checkCaseID) {
                    Text("Choose a case").tag(UUID?.none)
                    ForEach(cases, id: \.id) { c in Text(c.title).tag(UUID?.some(c.id)) }
                }
                .frame(maxWidth: 320)
                .accessibilityIdentifier("audit.case.picker")
                Spacer(minLength: 8)
                Button {
                    Task { await checkCase() }
                } label: {
                    if checkingCase { ProgressView().controlSize(.small) } else { Label("Check this case's record", systemImage: "checkmark.shield") }
                }
                .disabled(reason: checkCaseID == nil ? "Choose a case first." : (checkingCase ? "A check is running." : nil))
                .help("Seals what was just recorded, then checks the whole chain and counts this case's events: sealed, waiting for the next seal, and any changed or removed after they were sealed.")
                .accessibilityIdentifier("audit.case.check")
            }
            ForEach(caseCheck, id: \.self) { line in
                Text(line).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .cardSurface(cornerRadius: 12, tint: caseCheckIntact ? Theme.brand : .red)
    }

    private func checkCase() async {
        guard let id = checkCaseID else { return }
        guard let chain = appState.auditChain, let db = appState.database else {
            caseCheck = [String(localized: "The integrity chain is not available, so the case's record could not be checked.", bundle: L10n.bundle)]
            caseCheckIntact = false
            return
        }
        checkingCase = true
        defer { checkingCase = false }
        var lines: [String] = []
        do { _ = try await chain.seal() } catch {
            KalsmritikoshLog.ui.error("Audit: seal before the case check failed: \(error.localizedDescription, privacy: .public)")
            lines.append(String(localized: "The newest events could not be sealed first (\(error.localizedDescription)); they are counted as waiting.", bundle: L10n.bundle, comment: "The argument is the technical reason"))
        }
        do {
            let hypotheses = try await AuditTrailCaseEvents.hypotheses(db, caseID: id)
            let result = try await chain.checkCase { e in
                if AuditChainService.names(case: id, e) { return true }
                let p = e.canonicalPayload.lowercased()
                return hypotheses.contains { p.contains("hypothesisid=\($0)") }
            }
            caseCheck = lines + result.lines + [CaseAuditSources.trustText(L10n.bundle)]
            caseCheckIntact = result.isIntact
        } catch {
            KalsmritikoshLog.ui.error("Audit: case check failed: \(error.localizedDescription, privacy: .public)")
            let failed = String(localized: "The check could not run: \(error.localizedDescription). This is not a clean result.", bundle: L10n.bundle, comment: "The argument is the technical reason")
            caseCheck = lines + [failed]
            caseCheckIntact = false
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            stat("Custody events", custodyCount, "shield.lefthalf.filled", .blue)
            stat("Human decisions", decisionCount, "person.crop.circle.badge.checkmark", Theme.brand)
            stat("Case and map events", caseEventCount, "map", .purple)
            stat("Integrity alerts", mismatchCount, "exclamationmark.shield",
                 mismatchCount > 0 ? .red : .green)
        }
    }

    private func stat(_ label: String, _ value: Int, _ icon: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).foregroundStyle(tint)
            Text("\(value)").font(.title2.weight(.bold)).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .cardSurface(cornerRadius: 12)
    }

    private var tamperBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill").foregroundStyle(.red)
            Text("\(mismatchCount) files changed on disk since they were first read. The original hashes are preserved above — review before relying on the affected sources.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.red.opacity(0.3), lineWidth: 1))
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "shield").font(.largeTitle).foregroundStyle(.tertiary)
            Text("No audit events yet").font(.headline)
            Text("Once you add files and review facts, every action is recorded here.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }

    private func row(for e: AuditEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: e.icon)
                .scaledFont(14, weight: .semibold, relativeTo: .body)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(e.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(e.title).font(.callout.weight(.semibold))
                    Text("· \(e.actor)").font(.caption2).foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                    Text(e.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                // TIME-10: older detail is shown under today's protections (a name protected since is replaced).
                if let detail = CaseHistoryAccess.visibleDetail(e.detail, protectedNames: ProtectedIdentityCache.names ?? []), !detail.isEmpty {
                    Text(detail)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .cardSurface(cornerRadius: 12)
    }

    // MARK: Load

    private func load() async {
        var merged: [AuditEntry] = []
        var problems: [String] = []
        // Map history (owner 2026-12-10) — a part that cannot be read is named, never counted as zero.
        if let custody = appState.custody {
            do {
                custodyCount = try await custody.count()
                mismatchCount = try await custody.mismatchCount()
                merged.append(contentsOf: try await custody.recent(limit: 400).map(AuditEntry.init(custody:)))
            } catch {
                KalsmritikoshLog.ui.error("Audit: custody events unreadable: \(error.localizedDescription, privacy: .public)")
                problems.append(String(localized: "Custody events could not be read (\(error.localizedDescription))", bundle: L10n.bundle, comment: "The argument is the technical reason"))
            }
        }
        if let reviews = appState.factReviews {
            do {
                decisionCount = try await reviews.count()
                merged.append(contentsOf: try await reviews.recent(limit: 400).map(AuditEntry.init(review:)))
            } catch {
                KalsmritikoshLog.ui.error("Audit: human decisions unreadable: \(error.localizedDescription, privacy: .public)")
                problems.append(String(localized: "Human decisions could not be read (\(error.localizedDescription))", bundle: L10n.bundle, comment: "The argument is the technical reason"))
            }
        }
        if let db = appState.database {
            let recent = await AuditTrailCaseEvents.recent(db)
            caseEventCount = recent.entries.count
            merged.append(contentsOf: recent.entries.map(AuditEntry.init(caseEvent:)))
            problems += recent.problems
            do { cases = try await AuditTrailCaseEvents.cases(db) } catch {
                KalsmritikoshLog.ui.error("Audit: cases unreadable: \(error.localizedDescription, privacy: .public)")
                problems.append(String(localized: "The list of cases could not be read (\(error.localizedDescription))", bundle: L10n.bundle, comment: "The argument is the technical reason"))
            }
        }
        merged.sort { $0.date > $1.date }
        entries = Array(merged.prefix(800))
        self.problems = problems
        loaded = true
    }

    private func verifyIntegrity() async {
        guard let chain = appState.auditChain else {
            integrityStatus = String(localized: "Integrity chain unavailable on this build.", bundle: L10n.bundle)
            return
        }
        verifying = true
        defer { verifying = false }
        // Map history (owner 2026-12-10) — a failed seal or check is said, never hidden behind "could not run".
        var sealProblem: String?
        do { _ = try await chain.seal() } catch {   // seal any new events first
            KalsmritikoshLog.ui.error("Audit: seal failed: \(error.localizedDescription, privacy: .public)")
            sealProblem = String(localized: "The newest events could not be sealed (\(error.localizedDescription)); they are counted as pending.", bundle: L10n.bundle, comment: "The argument is the technical reason")
        }
        do {
            let v = try await chain.verify()
            integrityIntact = v.isIntact && sealProblem == nil
            // S5 (TIME-07) — the result names the key and trust limits: tamper-evident, not tamper-proof.
            integrityStatus = [sealProblem, v.shownStatusLine].compactMap { $0 }.joined(separator: " ")
        } catch {
            KalsmritikoshLog.ui.error("Audit: verification failed: \(error.localizedDescription, privacy: .public)")
            integrityIntact = false
            let failed = String(localized: "Verification could not run: \(error.localizedDescription). This is not a clean result.", bundle: L10n.bundle, comment: "The argument is the technical reason")
            integrityStatus = [sealProblem, failed].compactMap { $0 }.joined(separator: " ")
        }
    }
}

// MARK: - Unified entry

private struct AuditEntry: Identifiable {
    let id: UUID
    let date: Date
    let icon: String
    let tint: Color
    let title: String
    let actor: String
    let detail: String?

    init(custody e: CustodyEvent) {
        id = e.id
        date = e.at
        actor = e.actor
        title = e.kind.displayName
        detail = e.detail
        switch e.kind {
        case .acquired:     icon = "tray.and.arrow.down"; tint = .blue
        case .hashComputed: icon = "number";              tint = .secondary
        case .hashVerified: icon = "checkmark.shield";    tint = .green
        case .hashMismatch: icon = "exclamationmark.shield"; tint = .red
        case .exported:     icon = "square.and.arrow.up"; tint = .orange
        case .disclosed:    icon = "person.badge.key";    tint = .purple
        }
    }

    /// Map history — a case-log action or a case map's own event, with its case.
    init(caseEvent e: AuditTrailCaseEvents.Entry) {
        // A stable id per entry (a link's drawing and its withdrawal are two entries of one row).
        id = AuditChainLedgerSources.derivedID(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)), e.id)
        date = e.date
        actor = e.actor
        title = e.title + (e.caseTitle.map { " — \($0)" } ?? "")
        detail = e.detail
        switch e.kind {
        case .caseAction:      icon = "folder";                    tint = .indigo
        case .linkDrawn:       icon = "link.badge.plus";           tint = .teal
        case .linkWithdrawn:   icon = "link";                      tint = .secondary
        case .cardsMoved:      icon = "arrow.up.and.down.and.arrow.left.and.right"; tint = .gray
        case .lineDismissed:   icon = "line.diagonal";             tint = .orange
        case .versionRecorded: icon = "clock.arrow.circlepath";    tint = .purple
        }
    }

    init(review r: FactReview) {
        id = r.id
        date = r.reviewedAt
        actor = r.reviewer
        let actionLabel = AuditEntry.label(for: r.action)
        title = String(localized: "Human: \(actionLabel)", bundle: L10n.bundle, comment: "Audit trail row: a person's decision; the argument is what they did")
        // Prefer the reason; otherwise show the before → after change.
        if let reason = r.reason, !reason.isEmpty {
            detail = reason
        } else if let prior = r.priorValue {
            detail = r.newValue.map { "\(prior) → \($0)" } ?? prior
        } else {
            detail = r.newValue
        }
        switch r.action {
        case .accept:               icon = "hand.thumbsup";       tint = .green
        case .reject:               icon = "hand.thumbsdown";     tint = .red
        case .correct:              icon = "pencil";              tint = .orange
        case .merge:                icon = "arrow.triangle.merge"; tint = .blue
        case .split:                icon = "arrow.triangle.branch"; tint = .blue
        case .precisionChange:      icon = "calendar.badge.clock"; tint = .orange
        case .resolveContradiction: icon = "checkmark.bubble";    tint = .green
        case .dismissGap:           icon = "xmark.bin";           tint = .secondary
        case .reopenGap:            icon = "arrow.uturn.backward"; tint = Theme.brand
        case .markAuthority:        icon = "star";                tint = .yellow
        case .reverse:              icon = "arrow.uturn.left";    tint = .secondary
        }
    }

    static func label(for action: FactReview.Action) -> String {
        switch action {
        case .accept:               return String(localized: "Accepted", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .reject:               return String(localized: "Rejected", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .correct:              return String(localized: "Corrected", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .merge:                return String(localized: "Merged", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .split:                return String(localized: "Split", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .precisionChange:      return String(localized: "Changed date precision", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .resolveContradiction: return String(localized: "Resolved contradiction", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .dismissGap:           return String(localized: "Dismissed gap", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .reopenGap:            return String(localized: "Reopened gap", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .markAuthority:        return String(localized: "Marked authoritative", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        case .reverse:              return String(localized: "Undid a decision", bundle: L10n.bundle, comment: "Audit trail: a person's decision on a fact")
        }
    }
}
