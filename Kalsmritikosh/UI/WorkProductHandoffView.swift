//
//  WorkProductHandoffView.swift
//  Kalsmritikosh
//
//  #146 (Handoff / Review) — the production surface where a reviewer reviews a matter's work products and
//  exercises the HUMAN-ONLY decisions that hand a matter off: build the findings work product, approve or
//  withdraw findings, and close or reopen the matter. It consumes the SHARED case authorities through the
//  persona-neutral WorkProductHandoffService (read) + InvestigationFindingsService / InvestigationClosureService
//  (the recorded human decisions) — the same production path the acceptance suites drive.
//
//  Truth boundaries surfaced, never bypassed: approval is never inferred (findings stay "not approved" until a
//  human approves), closure is never inferred and is honest (unresolved items entered at closure are retained),
//  and reopening preserves the prior decision. Nothing here auto-approves or auto-closes.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import OSLog
import CryptoKit

/// Approval+assessment atomicity by recorded compensation: when the assessment
/// cannot be persisted, the approval is withdrawn and this error surfaces.
public nonisolated enum ConformanceGateError: Error, CustomStringConvertible {
    case assessmentNotRecorded(String)
    /// PHASE C — strict mode refuses the approval outright when no seal can
    /// be produced. No seal means no approval; nothing was written.
    case sealingRefused(String)
    /// PHASE C — the audit chain could not be sealed/verified, or verified as
    /// BROKEN. Strict mode never approves over an unknown or tampered ledger.
    case auditChainUnavailable(String)
    public var description: String {
        switch self {
        case .assessmentNotRecorded(let reason):
            return String(localized: "Approval withdrawn: \(reason)", bundle: L10n.bundle, comment: "Approval gate error; the argument is the technical reason")
        case .sealingRefused(let reason):
            return String(localized: "Approval refused — the conformance certificate could not be sealed (nothing was recorded): \(reason)", bundle: L10n.bundle, comment: "Approval gate error; the argument is the technical reason")
        case .auditChainUnavailable(let reason):
            return String(localized: "Approval refused — the tamper-evident audit chain is unavailable or broken (nothing was recorded): \(reason)", bundle: L10n.bundle, comment: "Approval gate error; the argument is the technical reason")
        }
    }
}

// MARK: - Model (testable, @Observable)

@MainActor
@Observable
public final class WorkProductHandoffModel {
    private let handoff: WorkProductHandoffService
    private let findings: InvestigationFindingsService
    private let closure: InvestigationClosureService
    /// INV-12 desk — used only to SURFACE undecided contradictions/gaps at report time (read-only here).
    private let contradictionGap: InvestigationContradictionGapService?
    /// Level-1 persistence (v107). nil = preview-only (tests without a DB).
    private let assessments: ConformanceAssessmentRepository?
    /// The v104 HMAC audit chain — sealed and bound into the conformance seal
    /// at approval so the certificate attests over a specific ledger state.
    private let auditChain: AuditChainService?
    /// The protocol registry (v108) — new runs freeze the ACTIVE imported
    /// constitution when one exists; the built-in doctrine is the fallback.
    private let protocols: ProtocolRegistryRepository?
    /// The governance ledger (v111) — approval/withdrawal/assessment/export
    /// acts recorded append-only and sealed by the audit chain. On the
    /// APPROVAL path (Phase C) the event is written inside the same atomic
    /// transaction; elsewhere recording is best-effort (logged on failure).
    private let governance: GovernanceEventsRepository?
    /// PHASE C — the atomic approval composer: approval decision + sealed
    /// assessment + governance event committed in ONE savepoint. An approval
    /// structurally cannot exist without its recorded assessment.
    private let approvalTxn: ApprovalTransactionRepository?
    /// Test hook: an injected software signing key so the atomic approval is
    /// deterministic on Keychain-less runners. nil = the installation key.
    public var sealingKeyOverride: P256.Signing.PrivateKey?
    /// PHASE B — machine observation of SOP phases from the case's own
    /// ledgers; refreshed with the snapshot. nil = the four snapshot-derived
    /// phases only (previews / tests without repositories).
    private let phaseObservation: PhaseObservationService?
    /// The observed phases for the loaded matter (phase → artifact counts).
    public private(set) var observedPhases: [PersonaJobKind: PhaseObservationRecord] = [:]

    /// The matter currently under review.
    public private(set) var caseID: UUID?
    public private(set) var snapshot: CaseHandoffSnapshot?
    /// The most recently built (immutable) findings run — the thing approve / close reference.
    public private(set) var built: InvestigationFindings?

    /// Reviewer inputs.
    public var rationale: String = ""
    /// The standard of proof these findings are declared to meet. Required before
    /// approval — findings can't be approved without a declared evidentiary bar.
    public var proofStandard: EvidentiaryStandard?

    /// Undecided (open) in-scope contradictions/gaps at report time — surfaced so findings are never approved
    /// while tensions remain quietly unresolved. Populated on load from the INV-12 desk.
    public private(set) var openContradictionCount = 0
    public private(set) var openGapCount = 0
    /// The approver's explicit acknowledgment they've seen the open items — required to approve when any exist.
    public var acknowledgedOpenItems = false
    /// Level-1 conformance: PER-RULE, actor-bound attestations (audit item 1 —
    /// no blanket toggle). A rule the app cannot check deterministically stays
    /// `notEvaluated` until the reviewer attests it individually with a
    /// rationale; conformance is indeterminate until every rule is resolved.
    public var ruleAttestations: [String: RuleAttestation] = [:]
    /// The constitution FROZEN when this matter's findings were first built in
    /// this session — the assessment never chases the live compiler value mid-run.
    public private(set) var frozenSutra: Sutra?
    /// Which registered protocol GOVERNS this matter's new runs (audit item 6 —
    /// custom protocols wired into run creation). nil = the built-in doctrine.
    /// Persisted per case; locked once the run's constitution is frozen.
    public private(set) var selectedProtocolID: String?
    /// The ACTIVE registered protocols selectable for new runs.
    public private(set) var activeProtocols: [RegisteredProtocol] = []

    private nonisolated static func protocolChoiceKey(_ caseID: UUID) -> String {
        "kalsmritikosh.case.protocol.\(caseID.uuidString)"
    }

    /// Choose the governing protocol for this matter's NEXT run. Refused once
    /// the current run's constitution is frozen — a protocol never changes
    /// mid-run; a new choice governs the next build.
    public func selectProtocol(sutraID: String?) {
        guard frozenSutra == nil else {
            lastError = String(localized: "This run's constitution is already frozen — the choice applies from the next build.", bundle: L10n.bundle)
            return
        }
        selectedProtocolID = sutraID
        guard let caseID else { return }
        if let sutraID { UserDefaults.standard.set(sutraID, forKey: Self.protocolChoiceKey(caseID)) }
        else { UserDefaults.standard.removeObject(forKey: Self.protocolChoiceKey(caseID)) }
    }
    /// The most recently RECORDED assessment for this matter (v107 row). An old
    /// run reopens against this — its own stored snapshot, not today's Sutra.
    public private(set) var storedAssessment: StoredConformanceAssessment?

    /// Authorized deviations recorded by the reviewer this session: rule ID →
    /// justification. Visible on the certificate, never hidden.
    public var approvedDeviations: [String: DeviationAuthorization] = [:]

    /// Surface an export failure raised by the view layer (save panels live there).
    public func noteExportFailure(_ message: String) { lastError = message }

    /// The recorded facts the assessor consults — derived in the model from
    /// service-backed state, not assembled by the view. Multi-phase: findings
    /// always; chain-of-custody when the case holds custody entries; closure
    /// when a close/reopen decision was recorded.
    public func conformanceFacts(assumingApproval: Bool = false) -> ConformanceFacts {
        // Intake is reached the moment a matter exists; its reserved decision
        // ("Authorize the scope") is recorded when the scope was confirmed.
        var reached: Set<PersonaJobKind> = [.caseIntake, .findings]
        if !(snapshot?.custody.isEmpty ?? true) { reached.insert(.evidenceCustody) }
        if snapshot?.latestClosure != nil { reached.insert(.closure) }
        var decisions: Set<PersonaJobKind> = []
        if let status = snapshot?.status, status != .open { decisions.insert(.caseIntake) }
        if assumingApproval || (snapshot?.isApproved ?? false) { decisions.insert(.findings) }
        if snapshot?.latestClosure != nil { decisions.insert(.closure) }
        // PHASE B — every phase the observation service derived from the
        // case's OWN ledgers joins the reached set, and its reserved decision
        // is recorded when the ledger holds the decided artifacts (each
        // contradiction/gap must be individually reconciled; elsewhere one
        // decided artifact carries the phase's call).
        for (phase, obs) in observedPhases {
            reached.insert(phase)
            let decided = phase == .contradictionGap
                ? (obs.artifactCount > 0 && obs.decidedCount == obs.artifactCount)
                : obs.decidedCount > 0
            if decided { decisions.insert(phase) }
        }
        // Evidence kinds actually bound to this run (custody manifest).
        var evidence: Set<String> = []
        if let custody = snapshot?.custody, !custody.isEmpty {
            evidence.insert("custody.record")
            if custody.allSatisfy({ $0.contentHash != nil }) { evidence.insert("custody.hash") }
        }
        var facts = ConformanceFacts(
            completedPhaseKinds: reached,
            standardOfProofDeclared: proofStandard != nil,
            openItemsAcknowledged: !hasOpenItems || acknowledgedOpenItems,
            humanDecisionsMade: decisions,
            approvedDeviations: approvedDeviations,
            presentEvidenceKinds: evidence,
            attestations: ruleAttestations)
        // Everything above was DERIVED from the case's ledgers — record the
        // observed set so the certificate can print the observed/attested
        // split (hand-built facts in tests carry nil and read as attested).
        facts.observedPhaseKinds = reached
        return facts
    }

    /// The custody manifest embedded into assessments (its hash is signed).
    private func currentEvidenceManifest() -> [EvidenceManifestEntry]? {
        guard let custody = snapshot?.custody, !custody.isEmpty else { return nil }
        return custody
            .map { EvidenceManifestEntry(sourceVersionID: $0.sourceVersionID.uuidString,
                                         contentHash: $0.contentHash) }
            .sorted { $0.sourceVersionID < $1.sourceVersionID }
    }

    /// The REAL run this assessment binds to (audit item 2): the built findings
    /// run's ID + a hash over its immutable identifying state. Uses the PUBLIC
    /// ConformanceRunBinding so outside verifiers recompute identical bytes.
    public func runBinding() -> (runID: UUID?, runStateSHA256: String?) {
        guard let run = built?.run else { return (nil, nil) }
        let binding = ConformanceRunBinding(runID: run.id,
                                            receiptSeal: built?.receipt.seal ?? "",
                                            caseRevision: snapshot?.revision ?? 0)
        return (run.id, try? ConformanceCanonical.sha256(of: binding))
    }

    /// Live (unrecorded) assessment against the frozen constitution.
    public func currentAssessment(at now: Date = Date(),
                                  assumingApproval: Bool = false) -> ConformanceAssessment {
        let binding = runBinding()
        var facts = conformanceFacts(assumingApproval: assumingApproval)
        // Carry the binding COMPONENTS inside the signed facts (sixth audit):
        // with the envelope's runID they recompute runStateSHA256, so the run
        // binding is verifiable outside the app, not merely asserted.
        if built?.run != nil {
            facts.runReceiptSeal = built?.receipt.seal ?? ""
            facts.runCaseRevision = snapshot?.revision ?? 0
        }
        var assessment = SutraConformance.assess(
            facts: facts,
            against: frozenSutra ?? SutraCompiler.shared(), at: now,
            runID: binding.runID,
            runStateSHA256: binding.runStateSHA256)
        assessment.evidenceManifest = currentEvidenceManifest()
        return assessment
    }

    // recordAssessment (compensation era) is GONE — Phase C commits the
    // approval decision, the sealed assessment, and the governance event in
    // ONE savepoint via ApprovalTransactionRepository.approveAtomically.
    public var hasOpenItems: Bool { openContradictionCount + openGapCount > 0 }
    /// One accepted unresolved-limitation per line, recorded honestly at closure.
    public var unresolvedText: String = ""

    public private(set) var lastOutcome: String?
    public private(set) var lastError: String?
    public private(set) var busy = false

    public init(handoff: WorkProductHandoffService, findings: InvestigationFindingsService,
                closure: InvestigationClosureService,
                contradictionGap: InvestigationContradictionGapService? = nil,
                assessments: ConformanceAssessmentRepository? = nil,
                auditChain: AuditChainService? = nil,
                protocols: ProtocolRegistryRepository? = nil,
                governance: GovernanceEventsRepository? = nil,
                approvalTxn: ApprovalTransactionRepository? = nil,
                phaseObservation: PhaseObservationService? = nil) {
        self.handoff = handoff; self.findings = findings; self.closure = closure
        self.contradictionGap = contradictionGap
        self.assessments = assessments
        self.auditChain = auditChain
        self.protocols = protocols
        self.governance = governance
        self.approvalTxn = approvalTxn
        self.phaseObservation = phaseObservation
    }

    /// A verification bundle left the app — record the export act (v111).
    public func noteBundleExported(revision: Int, at date: Date) async {
        await recordGovernance(.bundleExported, actor: InvestigatorProfile.name,
                               detail: "revision=\(revision)", at: date)
    }

    /// Phase D — the exportable PUBLIC audit trail (metadata payloads only)
    /// for bundle export; nil when no chain is wired.
    public func currentAuditTrail() async -> [AuditTrailEntry]? {
        guard let chain = auditChain else { return nil }
        return try? await chain.publicTrail()
    }

    /// Append a governance act to the v111 ledger (best-effort, logged).
    /// Called BEFORE the assessment seals so the sealed audit-chain head
    /// covers the act it certifies.
    private func recordGovernance(_ kind: GovernanceEventKind, actor: String,
                                  detail: String, at date: Date) async {
        guard let governance, let caseID else { return }
        do { _ = try await governance.record(kind: kind, caseID: caseID, actor: actor, detail: detail, at: date) }
        catch {
            KalsmritikoshLog.ui.error("governance event \(kind.rawValue, privacy: .public) not recorded: \(String(describing: error), privacy: .public)")
        }
    }

    /// Load (or reload) the handoff snapshot for a matter. Switching matters starts a CLEAN slate: reviewer
    /// inputs (rationale, unresolved items, export choices) and the last built findings never carry across
    /// matters — a rationale typed for one matter can never be reused to approve/close/export another.
    public func load(caseID: UUID) async {
        if self.caseID != caseID {
            built = nil
            rationale = ""
            proofStandard = nil
            openContradictionCount = 0
            openGapCount = 0
            acknowledgedOpenItems = false
            unresolvedText = ""
            exportRedactionTerms = ""
            exportFormat = .pdf
            lastOutcome = nil
            lastError = nil
            ruleAttestations = [:]
            frozenSutra = nil
            storedAssessment = nil
            approvedDeviations = [:]
        }
        self.caseID = caseID
        selectedProtocolID = UserDefaults.standard.string(forKey: Self.protocolChoiceKey(caseID))
        await refresh()
    }

    private func refresh() async {
        guard let caseID else { return }
        do { snapshot = try await handoff.snapshot(caseID: caseID) }
        catch { lastError = "\(error)"; snapshot = nil }
        // Surface undecided in-scope contradictions/gaps (review == nil = no case disposition yet).
        if let desk = contradictionGap {
            let cs = (try? await desk.contradictions(caseID: caseID)) ?? []
            let gs = (try? await desk.gaps(caseID: caseID)) ?? []
            openContradictionCount = cs.filter { $0.review == nil }.count
            openGapCount = gs.filter { $0.review == nil }.count
        }
        // PHASE B — machine observations from the case's own ledgers.
        if let phaseObservation {
            observedPhases = await phaseObservation.observations(caseID: caseID)
        }
        // Reopen path: the matter's recorded assessment, frozen snapshot and all.
        if let repo = assessments {
            storedAssessment = try? await repo.latest(caseID: caseID)
        }
        // The active registered protocols selectable for new runs.
        if let protocols {
            activeProtocols = ((try? await protocols.list()) ?? []).filter { $0.status == .active }
        }
    }

    /// Build the case's findings work product over the shared assembly engine (does not approve or close).
    public func buildFindings(actor: String, at date: Date) async {
        guard let snap = snapshot else { lastError = String(localized: "Load a matter first.", bundle: L10n.bundle); return }
        let access = exportAccess(workspaceID: snap.workspaceID)
        // Run-start freeze: the constitution this run will be assessed against is
        // fixed the moment findings are first built — never a live value. The
        // matter's SELECTED protocol wins (custom or built-in id); otherwise the
        // ACTIVE imported version of the built-in doctrine; built-in as fallback.
        if frozenSutra == nil {
            var resolved: Sutra? = nil
            if let protocols {
                let governingID = selectedProtocolID ?? SutraCompiler.shared().id
                resolved = try? await protocols.activeSutra(id: governingID)
                if resolved == nil && selectedProtocolID != nil {
                    lastError = String(localized: "The selected protocol '\(governingID)' has no active version — the built-in doctrine governs this run.", bundle: L10n.bundle)
                }
            }
            let candidate = resolved ?? SutraCompiler.shared()
            // PHASE B — refuse at run start (never silently never-conform): a
            // governing protocol requiring a phase this build cannot
            // machine-observe would make every run notConformant with no way
            // out. Say so NOW, with the phases named.
            if let required = candidate.requiredPhaseKinds {
                let unobservable = Set(required).subtracting(PhaseObservationService.observableKinds)
                if !unobservable.isEmpty {
                    let citation = candidate.citation
                    let phaseList = unobservable.map(\.rawValue).sorted().joined(separator: ", ")
                    if unobservable.count == 1 {
                        lastError = String(localized: "The governing protocol '\(citation)' requires a phase this app cannot machine-observe yet: \(phaseList). A run under it could never conform — choose a different protocol or amend it.", bundle: L10n.bundle, comment: "Handoff: protocol refused; the protocol's citation and the phase name")
                    } else {
                        lastError = String(localized: "The governing protocol '\(citation)' requires phases this app cannot machine-observe yet: \(phaseList). A run under it could never conform — choose a different protocol or amend it.", bundle: L10n.bundle, comment: "Handoff: protocol refused; the protocol's citation and the phase names")
                    }
                    return
                }
            }
            frozenSutra = candidate
        }
        await perform {
            let f = try await self.findings.buildFindings(caseID: snap.caseID, access: access, actor: actor, at: date)
            self.built = f
            let findingCount = f.run.findingCount
            return String(localized: "Built findings: \(findingCount) findings, receipt sealed.", bundle: L10n.bundle, comment: "Handoff outcome; a count")
        }
    }

    /// Record the human approval of the built findings run as the matter's findings.
    public func approve(actor: String, at date: Date) async {
        do { try PaidUse.require("approve findings") } catch { lastError = error.localizedDescription; return }   // N4
        guard let snap = snapshot, let f = built else { lastError = String(localized: "Build findings first.", bundle: L10n.bundle); return }
        let why = trimmed(rationale)
        guard !why.isEmpty else { lastError = String(localized: "Give a rationale for approval.", bundle: L10n.bundle); return }
        guard let std = proofStandard else {
            lastError = String(localized: "Choose the standard of proof these findings meet before approving.", bundle: L10n.bundle); return
        }
        if hasOpenItems && !acknowledgedOpenItems {
            lastError = String(localized: "Still undecided in scope — open contradictions: \(openContradictionCount), open gaps: \(openGapCount). Review them, then tick the acknowledgment before approving.", bundle: L10n.bundle)
            return
        }
        let awareness = hasOpenItems
            ? " Open items at approval: \(openContradictionCount) contradiction(s), \(openGapCount) gap(s) — acknowledged by approver." // l10n-exempt: stored in the approval record's rationale
            : " No open contradictions or gaps at approval."
        // CONFORMANCE GATE (audit item 1): in strict mode with persistence wired,
        // approval is REFUSED unless the run — assessed as if this approval were
        // recorded — is conformant (deviations allowed, each on the certificate).
        // Indeterminate (unattested rules) or failed (unreached required phase,
        // asserted prohibition, non-waivable deviation) blocks the approval
        // itself; conformance is a precondition, not an afterthought.
        if assessments != nil && !FeatureFlags.classicConformanceValue() {
            let projected = currentAssessment(at: date, assumingApproval: true)
            switch projected.status {
            case .conformant, .conformantWithDeviations:
                break
            case .indeterminate:
                let unevaluatedCount = projected.unevaluated.count
                lastError = String(localized: "Approval blocked — \(unevaluatedCount) rules await attestation or an authorized deviation. Resolve each in the conformance panel, then approve.", bundle: L10n.bundle, comment: "Handoff approval refused; a count")
                return
            case .notConformant:
                let failed = projected.evaluations.filter { $0.outcome == .failed }
                let rules = failed.map(\.rule.text).prefix(2).joined(separator: "; ")
                if failed.count > 2 {
                    lastError = String(localized: "Approval blocked — the run is not conformant: \(rules) (+\(failed.count - 2) more).", bundle: L10n.bundle)
                } else {
                    lastError = String(localized: "Approval blocked — the run is not conformant: \(rules).", bundle: L10n.bundle)
                }
                return
            }
        }
        await perform {
            // PHASE C — STRICT MODE (the default): the approval decision, the
            // SEALED assessment, and the governance event are committed in ONE
            // savepoint. Sealing happens BEFORE the transaction; if the seal or
            // the audit chain refuses, the approval is refused and NOTHING is
            // written. The pending → assessed → sealed → approved machine
            // collapses into a single transition — compensation no longer
            // exists because no partial state can ever be observed.
            if !FeatureFlags.classicConformanceValue(), let txn = self.approvalTxn, self.assessments != nil {
                // Same currency checks as the service path: this case's findings, unchanged scope, intact receipt.
                try await self.findings.requireCurrent(f, caseID: snap.caseID)
                let projected = self.currentAssessment(at: date, assumingApproval: true)
                let nextRevision = try await txn.nextRevision(caseID: snap.caseID)
                var linkage = ConformanceSealLinkage(caseID: snap.caseID,
                                                     runRevision: nextRevision,
                                                     assessedRunRevision: nextRevision,
                                                     receiptSeal: f.receipt.seal,
                                                     databaseSchemaVersion: SchemaMigrations.latestVersion)
                // EIGHTH AUDIT — the chain is REQUIRED in strict mode: an
                // absent chain (key creation failed, wiring missing) must
                // refuse the approval, never silently produce a certificate
                // without ledger binding. Fail-open here was the finding.
                guard let chain = self.auditChain else {
                    throw ConformanceGateError.auditChainUnavailable(
                        "the audit record is not open — strict approval does not seal a work product it cannot record")
                }
                do {
                    _ = try await chain.seal(now: date)
                    let v = try await chain.verify()
                    guard v.isIntact else {
                        throw ConformanceGateError.auditChainUnavailable(
                            "broken link at seq \(v.firstBrokenSeq ?? v.missingEventSeq ?? -1)")
                    }
                    linkage.unsealedAuditEvents = v.unsealedCount
                    let h = try await chain.head()
                    linkage.auditChainHead = h.hash
                    linkage.auditEventCount = h.sealedSeq
                    // Phase D — the PUBLIC chain head is signed too, so
                    // outsiders can replay the exported trail to it.
                    linkage.publicAuditChainHead = try await chain.publicHead()
                } catch let gateError as ConformanceGateError {
                    throw gateError
                } catch {
                    throw ConformanceGateError.auditChainUnavailable(String(describing: error))
                }
                let sealed: SealedConformance
                do { sealed = try ConformanceSeal.seal(assessment: projected, key: self.sealingKeyOverride, linkage: linkage) }
                catch { throw ConformanceGateError.sealingRefused(String(describing: error)) }
                // Compose the rationale exactly as the legacy recorder did.
                let composedRationale = "\(std.rationaleLine) \(why + awareness)"
                let stored = try await txn.approveAtomically(
                    write: AtomicApprovalWrite(caseID: snap.caseID,
                                               workProductRunID: f.run.id,
                                               receiptSeal: f.receipt.seal,
                                               scopeFingerprint: f.scopeFingerprint.value,
                                               rationale: composedRationale,
                                               actor: actor),
                    assessment: projected, seal: sealed, sealedForRevision: nextRevision,
                    governanceDetail: "standard=\(std.label);receipt=\(f.receipt.seal.prefix(16))",
                    at: date)
                self.storedAssessment = stored
                await self.refresh()
                let standard = std.label
                let revision = stored.runRevision
                return String(localized: "Findings approved under \(standard) — sealed certificate recorded (revision \(revision)).", bundle: L10n.bundle, comment: "Handoff outcome; the standard of proof and a revision number")
            }
            // CLASSIC mode (owner switch), or preview construction without the
            // conformance repositories: the legacy approval path, unchanged.
            _ = try await self.findings.approveFindings(caseID: snap.caseID, findings: f, proofStandard: std,
                                                        rationale: why + awareness, actor: actor, at: date)
            await self.recordGovernance(.findingsApproved, actor: actor,
                                        detail: "standard=\(std.label);receipt=\(f.receipt.seal.prefix(16))",
                                        at: date)
            await self.refresh()
            let standard = std.label
            return String(localized: "Findings approved under \(standard).", bundle: L10n.bundle, comment: "Handoff outcome; the standard of proof")
        }
    }

    /// Withdraw a prior approval (a new recorded decision; the prior approval is preserved).
    public func withdraw(actor: String, at date: Date) async {
        do { try PaidUse.require("withdraw findings") } catch { lastError = error.localizedDescription; return }   // N4
        guard let snap = snapshot, let f = built else { lastError = String(localized: "Build findings first.", bundle: L10n.bundle); return }
        let why = trimmed(rationale)
        guard !why.isEmpty else { lastError = String(localized: "Give a rationale for withdrawal.", bundle: L10n.bundle); return }
        await perform {
            // PHASE C — the withdrawal decision and its governance event are
            // one atom when the composer is wired; otherwise the legacy path.
            if let txn = self.approvalTxn {
                try await txn.withdrawAtomically(
                    write: AtomicApprovalWrite(caseID: snap.caseID,
                                               workProductRunID: f.run.id,
                                               receiptSeal: f.receipt.seal,
                                               scopeFingerprint: f.scopeFingerprint.value,
                                               rationale: why,
                                               actor: actor),
                    governanceDetail: "receipt=\(f.receipt.seal.prefix(16))",
                    at: date)
            } else {
                _ = try await self.findings.withdrawApproval(caseID: snap.caseID, findings: f, rationale: why, actor: actor, at: date)
                await self.recordGovernance(.approvalWithdrawn, actor: actor,
                                            detail: "receipt=\(f.receipt.seal.prefix(16))", at: date)
            }
            await self.refresh()
            return String(localized: "Approval withdrawn.", bundle: L10n.bundle)
        }
    }

    /// Close the matter by a recorded human decision. Accepted unresolved items are retained (honest closure).
    /// Optionally pins the built findings run + its receipt seal.
    public func close(actor: String, at date: Date) async {
        do { try PaidUse.require("close a matter") } catch { lastError = error.localizedDescription; return }   // N4
        guard let snap = snapshot else { lastError = String(localized: "Load a matter first.", bundle: L10n.bundle); return }
        let why = trimmed(rationale)
        guard !why.isEmpty else { lastError = String(localized: "Give a rationale for closure.", bundle: L10n.bundle); return }
        let unresolved = unresolvedText.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        // Only APPROVED findings are pinned to the closure (brief §6); built-but-unapproved findings are
        // not, and the outcome says the matter closed without approved findings.
        let approved = snap.latestApproval.flatMap { $0.decision == .approved ? $0 : nil }
        let pinned = approved.flatMap { a in self.built.flatMap { $0.run.id == a.workProductRunID ? $0 : nil } }
        await perform {
            _ = try await self.closure.closeCase(
                caseID: snap.caseID, expectedRevision: snap.revision, rationale: why, unresolvedItems: unresolved,
                workProductRunID: pinned?.run.id, receiptSeal: pinned?.receipt.seal, actor: actor, at: date)
            await self.refresh()
            let unresolvedCount = unresolved.count
            var sentences: [String] = []
            if unresolvedCount == 0 {
                sentences.append(String(localized: "Matter closed.", bundle: L10n.bundle))
            } else {
                sentences.append(String(localized: "Matter closed with \(unresolvedCount) recorded unresolved items.", bundle: L10n.bundle, comment: "Handoff outcome; a count"))
            }
            if pinned == nil { sentences.append(String(localized: "No approved findings were attached.", bundle: L10n.bundle)) }
            return sentences.joined(separator: " ")
        }
    }

    /// Reopen a closed matter by a recorded human decision; the prior closure is preserved.
    public func reopen(actor: String, at date: Date) async {
        do { try PaidUse.require("reopen a matter") } catch { lastError = error.localizedDescription; return }   // N4
        guard let snap = snapshot else { lastError = String(localized: "Load a matter first.", bundle: L10n.bundle); return }
        let why = trimmed(rationale)
        guard !why.isEmpty else { lastError = String(localized: "Give a rationale for reopening.", bundle: L10n.bundle); return }
        await perform {
            _ = try await self.closure.reopenCase(caseID: snap.caseID, expectedRevision: snap.revision, rationale: why, actor: actor, at: date)
            await self.refresh()
            return String(localized: "Matter reopened.", bundle: L10n.bundle)
        }
    }

    // MARK: - Export (#147)

    /// The chosen deliverable format and optional redaction terms for exporting the built findings.
    public var exportFormat: ExportDeliverableFormat = .pdf
    public var exportRedactionTerms: String = ""

    private let exporter = WorkProductExportService()

    /// Map the built findings work product into the neutral export document (reuses the ONE composer).
    private func exportableDocument() -> ExportableDocument? {
        guard let f = built else { return nil }
        return WorkProductComposer.exportable(f.assembled.workProduct, citationStyle: .footnote, manifest: f.manifest)
    }

    private var redactionPolicy: RedactionPolicy? {
        let terms = exportRedactionTerms
            .split(whereSeparator: { $0 == "," || $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return terms.isEmpty ? nil : RedactionPolicy(customTerms: terms)
    }

    /// Render the built findings to bytes in the chosen format (fail-closed if redaction would leak).
    public func exportData() throws -> Data {
        guard let doc = exportableDocument() else { throw WorkProductExportError.writeFailed("Build findings first.") }
        return try exporter.data(for: doc, format: exportFormat, redaction: redactionPolicy)
    }

    /// K5 — the check run immediately before a case report leaves the app (set by the app): the
    /// findings are still this case's, its scope is unchanged, the receipt is intact, and every source
    /// they use is still cleared for export. Nil only where no ledger is wired (previews).
    public var exportCheck: (@Sendable (InvestigationFindings) async throws -> Void)?
    /// S11 (OUTPUT-01, route 14) — the one output door: the findings file is released through it (protected, re-checked at
    /// the moment of release, read back and recorded in the case's outputs). Nil only where no ledger is wired (previews).
    public var outputs: CaseOutputService?

    /// Render the built findings and write them to a user-chosen file — after the export check.
    public func export(to url: URL) async {
        guard let f = built, let doc = exportableDocument() else { lastError = String(localized: "Build findings first.", bundle: L10n.bundle); return }
        if let exportCheck {
            do { try await exportCheck(f) } catch {
                lastError = String(localized: "Not exported: \(error.localizedDescription) Rebuild the findings to export the case as it is now.", bundle: L10n.bundle)
                lastOutcome = nil
                return
            }
        }
        if let outputs, let snap = snapshot {
            do {
                let data = try exporter.data(for: doc, format: exportFormat, redaction: redactionPolicy)
                let text = String(decoding: try exporter.data(for: doc, format: .markdown, redaction: redactionPolicy), as: UTF8.self)
                let pkg = try await outputs.prepareData(caseID: snap.caseID, kind: .findingsReport, route: .file, actor: InvestigatorProfile.name,
                                                        citations: [], texts: [text], data: data)
                let receipt = await outputs.write(pkg, to: url)
                if receipt.status == .written || receipt.status == .recordPending { lastOutcome = receipt.summary; lastError = nil }
                else { lastError = receipt.summary; lastOutcome = nil }
            } catch {
                KalsmritikoshLog.ui.error("Findings export refused: \(error.localizedDescription, privacy: .public)")
                lastError = String(localized: "Not exported: \(error.localizedDescription)", bundle: L10n.bundle); lastOutcome = nil
            }
            return
        }
        do {
            _ = try exporter.write(doc, format: exportFormat, to: url, redaction: redactionPolicy)
            let formatName = exportFormat.displayName
            let fileName = url.lastPathComponent
            lastOutcome = String(localized: "Exported \(formatName) → \(fileName)", bundle: L10n.bundle, comment: "Handoff outcome; the export format and the file name"); lastError = nil
        } catch { lastError = String(localized: "Export failed: \(error)", bundle: L10n.bundle); lastOutcome = nil }
    }

    // MARK: - Internals

    private func perform(_ work: @escaping () async throws -> String) async {
        busy = true; defer { busy = false }
        do { lastOutcome = try await work(); lastError = nil }
        catch { lastError = "\(error)"; lastOutcome = nil }
    }

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func exportAccess(workspaceID: UUID) -> SensitiveAccessContext {
        SensitiveAccessContext(scope: SensitiveScope(
            workspaceID: workspaceID, maximumSensitivity: .restricted, permitsPrivilegedMaterial: false, purpose: .export))
    }
}

// MARK: - View

public struct WorkProductHandoffView: View {
    @Environment(AppState.self) private var appState
    /// CONFORMANCE STYLE switch — classic summary label vs strict per-rule assessment.
    @AppStorage(FeatureFlags.classicConformanceKey) private var classicConformance = false
    /// D-8 — the SOP board's owner-review overrides (same key + format as
    /// ComplianceBoardView: JSON, SOP id → yyyy-MM-dd of manual verification).
    /// Surfaced read-only at approval time; NEVER written into the sealed
    /// assessment or certificate.
    @AppStorage("kalsmritikosh.sopboard.reviews") private var sopReviewBlob = ""
    /// Deviation recording (strict mode): the rule being deviated + its typed authorization.
    @State private var deviationRule: SutraRule?
    @State private var deviationAuthorizer = ""
    @State private var deviationRole = ""
    @State private var deviationJustification = ""
    /// Per-rule attestation capture (strict mode): actor, role, rationale.
    @State private var attestRule: SutraRule?
    @State private var attestActor = ""
    @State private var attestRole = ""
    @State private var attestRationale = ""
    @State private var model: WorkProductHandoffModel?
    /// Unified path MAP-14 (owner 2026-11-22) — not tested yet: the report editor over the built work product.
    @State private var reviewingWorkProduct: WorkProduct?
    /// Unified path ARCH-12 (owner 2026-11-22) — not tested yet: the built run's sources re-checked.
    @State private var custodyLine: String?
    @State private var selectedWorkspace: Workspace.ID?
    @State private var workspaceList: [Workspace] = []
    @State private var caseList: [InvestigationCase] = []
    @State private var selectedCase: UUID?
    /// CS4 — the matter's procedure (the live gate's line; the certificate prints the English one).
    @State private var procedure: CaseProcedureState?

    public init() {}

    public var body: some View {
        Group {
            if let handoff = appState.workProductHandoff, appState.investigationFindings != nil, appState.investigationClosure != nil {
                content(handoff)
            } else {
                ContentUnavailableView("Handoff & Review is still starting…", systemImage: "checkmark.seal")
            }
        }
        .task { await loadWorkspaces() }
        .task(id: model?.caseID) { await loadProcedure() }
    }

    private func loadProcedure() async {
        guard let id = model?.caseID, let procedures = appState.caseProcedures else { procedure = nil; return }
        do { procedure = try await procedures.state(caseID: id) } catch {
            KalsmritikoshLog.app.error("Handoff: the matter's procedure was not read: \(error.localizedDescription, privacy: .public)")
            procedure = nil
        }
    }

    @ViewBuilder
    private func content(_ handoff: WorkProductHandoffService) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Handoff & Review").font(.title2.weight(.semibold))
                Text("Review a matter's findings and evidence, then record the human decisions that hand it off — approve findings, close, or reopen. Nothing is approved or closed automatically.")
                    .font(.callout).foregroundStyle(.secondary)
                matterPicker
                Divider()
                if let model, let snap = model.snapshot {
                    matterSummary(snap)
                    // CS4 — the procedure this matter is worked under, in the same words as its report and certificate.
                    if let procedure {
                        Label(procedure.statement, systemImage: procedure.resolution.isGeneral ? "list.bullet.rectangle" : "building.columns")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(CaseContextText.text("procedure.gate.a11y", "Procedure: %@").replacingOccurrences(of: "%@", with: procedure.statement))
                            .accessibilityIdentifier("handoff.procedure")
                    }
                    findingsSection(model, snap)
                    if model.built != nil { exportSection(model, snap) }
                    closureSection(model, snap)
                    custodySection(snap)
                    if let outcome = model.lastOutcome {
                        Label(outcome, systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                    }
                    if let err = model.lastError {
                        Label(err, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.callout)
                    }
                } else {
                    Text("Pick a workspace and a matter to review.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
    }

    private var matterPicker: some View {
        HStack(spacing: 10) {
            Picker("Workspace", selection: $selectedWorkspace) {
                Text("Choose…").tag(Optional<Workspace.ID>.none)
                ForEach(workspaceList, id: \.id) { ws in Text(ws.title).tag(Optional(ws.id)) }
            }
            .frame(maxWidth: 220)
            .onChange(of: selectedWorkspace) { _, _ in Task { await loadCases() } }
            Picker("Matter", selection: $selectedCase) {
                Text("Choose…").tag(Optional<UUID>.none)
                ForEach(caseList, id: \.id) { c in Text(c.title).tag(Optional(c.id)) }
            }
            .frame(maxWidth: 260)
            .onChange(of: selectedCase) { _, id in if let id { Task { await openMatter(id) } } }
        }
    }

    private func matterSummary(_ snap: CaseHandoffSnapshot) -> some View {
        HStack(spacing: 12) {
            Label(snap.title, systemImage: "folder.fill").font(.headline)
            statusChip(snap.isClosed ? "Closed" : "Open", closed: snap.isClosed)
            statusChip(snap.isApproved ? "Findings approved" : "Findings not approved", closed: !snap.isApproved)
        }
    }

    private func statusChip(_ text: String, closed: Bool) -> some View {
        Text(text).font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 3)
            .background((closed ? Color.orange : Color.green).opacity(0.15), in: Capsule())
            .foregroundStyle(closed ? Color.orange : Color.green)
    }

    /// D-8 — SOP edition review state at approval time, from the board's own
    /// records + the owner's review overrides. Read-only surfacing.
    @ViewBuilder private var sopReviewStatus: some View {
        let overrides = (try? JSONDecoder().decode([String: String].self, from: Data(sopReviewBlob.utf8))) ?? [:]
        let now = Date()
        let latestVerified = ComplianceBoard.records
            .map { overrides[$0.id] ?? $0.verifiedOn }
            .max() ?? "—"
        VStack(alignment: .leading, spacing: 4) {
            if let next = ComplianceBoard.nextDue(now: now, overrides: overrides) {
                Text("SOP editions verified \(latestVerified) · next periodic review \(next.date.formatted(date: .abbreviated, time: .omitted)) — \(next.record.title)")
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let due = ComplianceBoard.due(now: now, overrides: overrides)
            if !due.isEmpty {
                Label(String(localized: "\(due.count) SOP editions due for re-verification — open Compliance Board", bundle: L10n.bundle, comment: "Handoff; a count"),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func findingsSection(_ model: WorkProductHandoffModel, _ snap: CaseHandoffSnapshot) -> some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
            Text("Findings").font(.headline)
            // Standard of proof — findings can't be approved without a declared bar.
            HStack(spacing: 8) {
                Text("Standard of proof").font(.caption).foregroundStyle(.secondary)
                Picker("Standard of proof", selection: $model.proofStandard) {
                    Text("Choose…").tag(Optional<EvidentiaryStandard>.none)
                    ForEach(EvidentiaryStandard.allCases, id: \.self) { s in Text(s.label).tag(Optional(s)) }
                }
                .labelsHidden().frame(maxWidth: 300)
                .guidance(GuidanceTip("Standard of proof",
                                      what: "The evidentiary bar these findings are declared to meet (e.g. balance of probabilities, clear and convincing, beyond reasonable doubt). It is stamped into the approval record so the report states the threshold it was tested against.",
                                      enabledWhen: nil))
            }
            if let s = model.proofStandard {
                Text(s.detail).font(.caption2).foregroundStyle(.secondary)
            }
            // D-8 — the review-due state of the encoded SOP editions, visible at
            // the moment of approval. UI only: board state is never written into
            // the sealed assessment or certificate.
            sopReviewStatus
            HStack(spacing: 10) {
                Button { Task { await model.buildFindings(actor: InvestigatorProfile.name, at: Date()) } } label: {
                    Label("Build findings", systemImage: "doc.badge.gearshape")
                }.buttonStyle(.bordered).disabled(model.busy)
                Button { Task { await model.approve(actor: InvestigatorProfile.name, at: Date()) } } label: {
                    Label("Approve", systemImage: "checkmark.seal.fill")
                }.buttonStyle(.borderedProminent).disabled(model.busy || model.built == nil)
                    .guidance(GuidanceTip("Approve findings",
                                          what: "Records your human approval of the built findings under the chosen standard of proof. Approval authorizes the report — it does not verify the world or close the matter.",
                                          enabledWhen: "Build findings, choose a standard of proof, and enter a rationale (below) first."),
                              enabled: !(model.busy || model.built == nil))
                Button { Task { await model.withdraw(actor: InvestigatorProfile.name, at: Date()) } } label: {
                    Label("Withdraw", systemImage: "xmark.seal")
                }.buttonStyle(.bordered).disabled(model.busy || model.built == nil || !snap.isApproved)
            }
            // Open items at report time — findings can't be approved while these are undecided
            // unless the approver explicitly acknowledges them.
            if model.hasOpenItems {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Still undecided in this case's scope — open contradictions: \(model.openContradictionCount), open gaps: \(model.openGapCount).",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Resolve them on the Contradiction & Gap desk, or acknowledge that you're approving with them open.")
                        .font(.caption2).foregroundStyle(.secondary)
                    Toggle("I've reviewed the open items and am approving with them recorded as open",
                           isOn: $model.acknowledgedOpenItems)
                        .font(.caption)
                }
                .padding(10)
                .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }
            if !snap.approvalHistory.isEmpty {
                ForEach(snap.approvalHistory) { a in
                    Text("• \(a.decision.rawValue) — \(a.rationale) (\(a.actor)) · \(a.reviewLabel)").font(.caption).foregroundStyle(.secondary)
                }
            }
            conformanceReadout(model, snap)
        }
    }

    /// Conformance readout — two styles behind the Settings switch. Classic is
    /// the previous recorded-gates summary, verbatim; strict is the Level-1
    /// per-rule assessment (fail-closed, attestation, frozen snapshot, seal).
    /// The flip is instant and lossless: neither style deletes the other's records.
    @ViewBuilder
    private func conformanceReadout(_ model: WorkProductHandoffModel, _ snap: CaseHandoffSnapshot) -> some View {
        if classicConformance {
            classicConformanceReadout(model, snap)
        } else {
            strictConformanceReadout(model, snap)
        }
    }

    /// The previous app's conformance summary, exactly as it shipped — but
    /// labelled for what it is: a legacy checklist over the recorded gates,
    /// NOT a per-rule conformance determination (audit 2026-08-25 item 7).
    private func classicConformanceReadout(_ model: WorkProductHandoffModel, _ snap: CaseHandoffSnapshot) -> some View {
        let record = RunRecord(
            completedPhaseKinds: [.findings],
            standardOfProofDeclared: model.proofStandard != nil,
            openItemsAcknowledged: !model.hasOpenItems || model.acknowledgedOpenItems,
            humanDecisionsMade: snap.isApproved ? [.findings] : [])
        let report = SutraConformance.verify(run: record, against: SutraCompiler.shared())
        return VStack(alignment: .leading, spacing: 3) {
            Label(report.summaryLine, systemImage: report.isConformant ? "checkmark.seal.fill" : "seal")
                .font(.caption)
                .foregroundStyle(report.isConformant ? Color.green : Color.orange)
                .help("Sūtra conformance — whether this run met its constitution (standard of proof declared, open items surfaced, approval recorded).")
            Text("Legacy checklist over the recorded gates — not a per-rule conformance determination. Turn off “Classic conformance readout” in Settings for the assessed, sealed certificate.")
                .font(.caption2).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Level-1 strict assessment: one outcome per rule of the frozen constitution.
    /// A RECORDED assessment (this matter was approved) shows the stored row —
    /// its own snapshot, its own seal — never today's live Sutra.
    private func strictConformanceReadout(_ model: WorkProductHandoffModel, _ snap: CaseHandoffSnapshot) -> some View {
        @Bindable var model = model
        let stored = model.storedAssessment
        let assessment = stored?.assessment ?? model.currentAssessment()
        let (icon, color): (String, Color) = switch assessment.status {
        case .conformant:               ("checkmark.seal.fill", .green)
        case .conformantWithDeviations: ("checkmark.seal", .teal)
        case .notConformant:            ("xmark.seal.fill", .red)
        case .indeterminate:            ("seal", .orange)
        }
        return VStack(alignment: .leading, spacing: 6) {
            // Which constitution governs this matter's NEW runs — locked once frozen.
            if model.frozenSutra == nil && !model.activeProtocols.isEmpty {
                Picker("Governing protocol", selection: Binding(
                    get: { model.selectedProtocolID ?? "" },
                    set: { model.selectProtocol(sutraID: $0.isEmpty ? nil : $0) })) {
                    Text("Built-in doctrine").tag("")
                    ForEach(model.activeProtocols) { p in
                        Text("\(p.sutraID) v\(p.version) · \(p.publisher)").tag(p.sutraID)
                    }
                }
                .font(.caption).frame(maxWidth: 420)
                .help("The constitution the next findings build will freeze and be assessed against. A protocol never changes mid-run.")
            } else if let frozen = model.frozenSutra {
                Text("Constitution frozen for this run: \(frozen.citation)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Label(assessment.displaySummaryLine, systemImage: icon)
                .font(.caption).foregroundStyle(color)
                .help("Sūtra conformance — every rule of the frozen constitution is evaluated individually; unevaluated mandatory rules block conformance instead of passing silently.")
            if let stored {
                Text("Recorded assessment · revision \(stored.runRevision) · \(stored.assessment.sutraCitation) · constitution sha256 \(stored.assessment.sutraSHA256.prefix(12))…")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            if stored == nil && !assessment.unevaluated.isEmpty {
                Text(String(localized: "\(assessment.unevaluated.count) rules await your individual attestation — each is recorded under your name with a rationale and sealed with the assessment. There is no attest-all shortcut.", bundle: L10n.bundle, comment: "Handoff conformance panel; a count"))
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                DisclosureGroup("Unevaluated rules (\(assessment.unevaluated.count))") {
                    ForEach(assessment.unevaluated) { e in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(e.rule.id) — \(e.rule.text)").font(.caption2).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Button("Attest…") {
                                attestRule = e.rule
                                attestRationale = ""
                            }
                            .font(.caption2).buttonStyle(.borderless)
                            Button("Record deviation…") {
                                deviationRule = e.rule
                                deviationJustification = ""
                            }
                            .font(.caption2).buttonStyle(.borderless)
                        }
                    }
                }
                .font(.caption)
                .alert("Attest rule", isPresented: Binding(
                    get: { attestRule != nil },
                    set: { if !$0 { attestRule = nil } })) {
                    TextField("Your name (required)", text: $attestActor)
                    TextField("Role (optional)", text: $attestRole)
                    TextField("Rationale — how you verified this rule was met", text: $attestRationale)
                    Button("Attest") {
                        let actor = attestActor.trimmingCharacters(in: .whitespaces)
                        let why = attestRationale.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let rule = attestRule, !actor.isEmpty, !why.isEmpty {
                            model.ruleAttestations[rule.id] = RuleAttestation(
                                actor: actor,
                                role: attestRole.isEmpty ? nil : attestRole,
                                rationale: why, at: Date())
                        }
                        attestRule = nil
                    }
                    Button("Cancel", role: .cancel) { attestRule = nil }
                } message: {
                    Text("Your name, role, rationale and timestamp are recorded on this rule's evaluation and sealed with the assessment when you approve.")
                }
                .alert("Record authorized deviation", isPresented: Binding(
                    get: { deviationRule != nil },
                    set: { if !$0 { deviationRule = nil } })) {
                    TextField("Authorized by (required)", text: $deviationAuthorizer)
                    TextField("Role (optional)", text: $deviationRole)
                    TextField("Justification — why this departure is authorized", text: $deviationJustification)
                    Button("Record deviation") {
                        let who = deviationAuthorizer.trimmingCharacters(in: .whitespaces)
                        let why = deviationJustification.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let rule = deviationRule, !who.isEmpty, !why.isEmpty {
                            model.approvedDeviations[rule.id] = DeviationAuthorization(
                                authorizedBy: who,
                                role: deviationRole.isEmpty ? nil : deviationRole,
                                justification: why, at: Date())
                        }
                        deviationRule = nil
                    }
                    Button("Cancel", role: .cancel) { deviationRule = nil }
                } message: {
                    Text("A deviation resolves the rule as an authorized departure and downgrades the sealed status to 'conformant with deviations'. Prohibitions are non-waivable — a deviation on one fails the run. Every departure stays on the certificate with who authorized it and why.")
                }
            }
            if assessment.status != .indeterminate {
                HStack(spacing: 10) {
                    Button {
                        var text = assessment.certificate(procedure: procedure?.englishStatement)
                        // A stored seal is RE-VERIFIED before it is handed out —
                        // a tampered row must not leave the app looking signed.
                        // An unverifiable stored seal is replaced by a fresh one;
                        // if sealing is impossible the copy says so explicitly.
                        let storedSeal = stored?.seal.flatMap { ConformanceSeal.verify($0) ? $0 : nil }
                        if let sealed = storedSeal ?? (try? ConformanceSeal.seal(assessment: assessment)) {
                            text += "\n" + ConformanceSeal.markdown(for: sealed)
                        } else {
                            text += "\n\n> UNSEALED — no verifiable signature could be produced for this certificate."
                        }
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    } label: { Label("Copy sealed conformance certificate", systemImage: "signature") }
                    .buttonStyle(.bordered).controlSize(.small)
                    .help("Per-rule certificate with the constitution's SHA-256 and an ECDSA P-256 signature — verifiable outside this app.")
                    if let stored, stored.seal != nil {
                        Button {
                            exportBundle(stored, title: snap.title)
                        } label: { Label("Export verification bundle…", systemImage: "shippingbox") }
                        .buttonStyle(.bordered).controlSize(.small)
                        .help("A folder anyone can verify without Investigations Made Easy — integrity, authenticity and conformance replay (spec: BUNDLE_FORMAT.md; CLI: kalverify).")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func exportSection(_ model: WorkProductHandoffModel, _ snap: CaseHandoffSnapshot) -> some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
            Text("Export").font(.headline)
            Text("Export the built findings as a file. Optional redaction removes the terms below and refuses the export if any would leak.")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Picker("Format", selection: $model.exportFormat) {
                    ForEach(ExportDeliverableFormat.allCases, id: \.self) { f in Text(f.displayName).tag(f) }
                }.frame(maxWidth: 220)
                TextField("Redact terms (comma-separated, optional)", text: $model.exportRedactionTerms)
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 280)
                Button {
                    presentSavePanel(model: model, title: snap.title)
                } label: { Label("Export…", systemImage: "square.and.arrow.up") }
                .buttonStyle(.borderedProminent).disabled(model.busy)
                // Unified path MAP-14 (owner 2026-11-22) — not tested yet.
                Button("Review sections…") { reviewingWorkProduct = model.built?.assembled.workProduct }
                    .disabled(model.built == nil)
                    .help("Open the built findings section by section; a section without evidence is flagged.")
                Button("Check sources") { Task { await checkCustody(model.built?.run.id) } }
                    .disabled(model.built == nil)
                    .help("Re-checks that every source the findings stand on is still in the library, unchanged.")
            }
            if let custodyLine { Text(custodyLine).font(.caption).foregroundStyle(.secondary) }
        }
        .sheet(item: $reviewingWorkProduct) { wp in
            VStack(spacing: 0) {
                HStack { Spacer(); Button("Done") { reviewingWorkProduct = nil }.keyboardShortcut(.cancelAction) }.padding(8)
                ReportEditorView(workProduct: wp)
            }
            .platformFrame(minWidth: 720, minHeight: 520)
        }
    }

    private func checkCustody(_ runID: UUID?) async {
        guard let runID, let db = appState.database else { return }
        do {
            let r = try await WorkProductRunRepository(database: db).validate(runID: runID)
            if r.isValid {
                let matched = r.hashMatchCount
                custodyLine = String(localized: "Sources check out: \(matched) recorded fingerprints match; no source is missing.", bundle: L10n.bundle, comment: "Handoff custody check; a count")
            } else {
                let mismatched = r.hashMismatchCount
                let missing = r.missingVersionCount
                custodyLine = String(localized: "Sources changed: fingerprints that no longer match: \(mismatched), source versions missing: \(missing). Rebuild before relying on these findings.", bundle: L10n.bundle, comment: "Handoff custody check; two counts")
            }
        } catch {
            KalsmritikoshLog.ui.error("Custody check failed: \(error.localizedDescription, privacy: .public)")
            custodyLine = String(localized: "The sources could not be checked: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Handoff custody check; the system's error text")
        }
    }

    /// Export a sealed assessment as a verification-bundle folder (1.0.x-C).
    private func exportBundle(_ stored: StoredConformanceAssessment, title: String) {
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(title) — conformance bundle"
        panel.canCreateDirectories = true
        panel.prompt = "Export Bundle"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let m = model
        Task {
            do {
                // Phase D — export the public audit trail alongside; write()
                // refuses a v2 bundle without it.
                let trail = await m?.currentAuditTrail()
                try ConformanceBundle.write(stored: stored, to: url, auditTrail: trail)
                await m?.noteBundleExported(revision: stored.runRevision, at: Date())
            } catch {
                m?.noteExportFailure("Verification bundle export failed: \(error)")
            }
        }
    }

    /// Present a save panel and, on confirmation, write the export to the chosen location.
    private func presentSavePanel(model: WorkProductHandoffModel, title: String) {
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(title).\(model.exportFormat.fileExtension)"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { Task { await model.export(to: url) } }
    }

    @ViewBuilder
    private func closureSection(_ model: WorkProductHandoffModel, _ snap: CaseHandoffSnapshot) -> some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
            Text("Closure").font(.headline)
            TextField("Rationale (required for approve / close / reopen)", text: $model.rationale).textFieldStyle(.roundedBorder)
            if !snap.isClosed {
                TextField("Accepted unresolved items (one per line)", text: $model.unresolvedText, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(2...4)
            }
            HStack(spacing: 10) {
                if snap.isClosed {
                    Button { Task { await model.reopen(actor: InvestigatorProfile.name, at: Date()) } } label: {
                        Label("Reopen matter", systemImage: "lock.open")
                    }.buttonStyle(.bordered).disabled(model.busy)
                } else {
                    Button { Task { await model.close(actor: InvestigatorProfile.name, at: Date()) } } label: {
                        Label("Close matter", systemImage: "lock")
                    }.buttonStyle(.borderedProminent).disabled(model.busy)
                }
            }
            ForEach(snap.closureHistory) { c in
                VStack(alignment: .leading, spacing: 2) {
                    Text("• \(c.decision.rawValue) — \(c.rationale) (\(c.actor))").font(.caption).foregroundStyle(.secondary)
                    if !c.unresolvedItems.isEmpty {
                        Text("   unresolved: \(c.unresolvedItems.joined(separator: "; "))").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func custodySection(_ snap: CaseHandoffSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Evidence & custody (\(snap.custody.count))").font(.headline)
            ForEach(snap.custody, id: \.sourceVersionID) { entry in
                HStack(spacing: 8) {
                    Image(systemName: entry.contentHash == nil ? "questionmark.circle" : "checkmark.shield")
                        .foregroundStyle(entry.contentHash == nil ? .orange : .green)
                        .accessibilityLabel(entry.contentHash == nil ? "Evidence not yet verified" : "Evidence verified with content hash")
                    Text(entry.sourceVersionID.uuidString).font(.caption.monospaced()).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(String(localized: "\(entry.custodyEvents.count) custody events", bundle: L10n.bundle, comment: "Handoff evidence row; a count")).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Data loading

    private func loadWorkspaces() async {
        guard let ws = appState.workspaces else { return }
        workspaceList = (try? await ws.all(includeArchived: false)) ?? []
    }

    private func loadCases() async {
        guard let cases = appState.investigationCases, let wsID = selectedWorkspace else { caseList = []; return }
        caseList = (try? await cases.listCases(workspaceID: wsID)) ?? []
        selectedCase = nil
    }

    private func openMatter(_ id: UUID) async {
        guard let handoff = appState.workProductHandoff,
              let findings = appState.investigationFindings,
              let closure = appState.investigationClosure else { return }
        let m = model ?? WorkProductHandoffModel(handoff: handoff, findings: findings, closure: closure,
                                                 contradictionGap: appState.investigationContradictionGap,
                                                 assessments: appState.conformanceAssessments,
                                                 auditChain: appState.auditChain,
                                                 protocols: appState.protocolRegistry,
                                                 governance: appState.governanceEvents,
                                                 approvalTxn: appState.approvalTransactions,
                                                 phaseObservation: appState.phaseObservation)
        m.exportCheck = appState.findingsExportCheck()
        m.outputs = appState.caseOutputs
        await m.load(caseID: id)
        model = m
    }
}
