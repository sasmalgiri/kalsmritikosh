//
//  SIUStudioView.swift
//  Kalsmritikosh
//
//  The SIU studio (persona studio #3). Walks the real-life stages — Claim →
//  Red flags (from the recognized indicator taxonomy) → Investigation →
//  Discrepancies → Disposition — and produces the exact SIU investigation /
//  referral report a unit files, with the regulatory disciplines enforced:
//  indicators are never proof, external referral requires the good-faith
//  confirmation, and returning to claims still shows the work.
//

import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

public struct SIUStudioView: View {
    /// Final brief §3.1 — drafts live in the encrypted ledger, bound to their case.
    @State private var storage = StudioStorage(studio: "siu", legacyKey: "kalsmritikosh.siu.store")
    @Environment(AppState.self) private var appState
    @State private var referrals: [SIUReferral] = []
    @State private var loaded = false
    @State private var activeID: UUID?
    @State private var stage: SIUReferral.Stage = .claim
    @State private var showExporter = false
    /// Review R2: the one rendering of the report being exported — its bytes go to the file and the record.
    @State private var exportPackage: StudioExportPackage?
    @State private var gate = StudioProvenanceGate()
    @State private var fillMessage: String?

    public init() {}

    public var body: some View {
        Group {
            if let binding = activeBinding { studio(binding) } else { listScreen }
        }
        .onAppear(perform: load)
        .studioStorageBanner(storage)
        .studioProvenanceGate(gate)
        .fileExporter(isPresented: $showExporter,
                      document: RCAMarkdownDocument(text: exportPackage?.text ?? ""),
                      contentType: .plainText,
                      defaultFilename: exportFilename) { result in
            // Recorded only after the file was written (final brief §3.1 / §4 artifact pipeline).
            if case .success(let url) = result, let pkg = exportPackage {
                storage.exported(pkg, format: "markdown", writtenTo: url, app: appState)
            }
            exportPackage = nil
        }
    }

    // MARK: Persistence

    private func load() {
        guard !loaded else { return }
        loaded = true
        // Final brief §3.2: references resolve against the draft's own case at preview and export.
        gate.resolve = { [storage, appState] id, values, provenance, privileged in
            let context = await appState.studioEvidenceContext(caseID: storage.caseOf[id], workspaceID: nil, includePrivileged: privileged)
            return await StudioEvidenceResolver.unresolved(values: values, provenance: provenance, context: context)
        }
        Task { referrals = await storage.load(SIUReferral.self, app: appState) }
    }
    private func persist() { storage.persist(referrals, app: appState) }
    private var activeBinding: Binding<SIUReferral>? {
        guard let id = activeID, let idx = referrals.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(get: { referrals[idx] },
                       set: { referrals[idx] = $0; referrals[idx].updatedAt = Date(); persist() })
    }

    // MARK: List

    private var listScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("SIU Studio", systemImage: "shield.lefthalf.filled")
                        .font(.largeTitle.weight(.bold))
                    Text("Work a referred claim the way an SIU really does: record red flags against objective criteria (indicators, never proof), build the loss chronology, document the investigation, preserve discrepancies, and file the exact report — whether it returns to claims or refers out.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text(JurisdictionNotice.studio(instrument: "the NAIC Insurance Fraud Prevention Model Act (Model 680; adoption varies by state) and NICB indicators (US)"))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 10) {
                    Button { newReferral() } label: { Label("New claim file", systemImage: "plus.circle.fill") }
                        .buttonStyle(.borderedProminent)
                        .guidance(GuidanceTip("New claim file",
                                              what: "Starts an SIU file: claim identification, red flags against written criteria, chronology, investigation steps, discrepancies, and the disposition report."))
                    Button { loadSample() } label: { Label("Load a worked example", systemImage: "wand.and.stars") }
                }
                if referrals.isEmpty {
                    ContentUnavailableView("No claim files yet", systemImage: "shield.lefthalf.filled",
                                           description: Text("Create one, or load the worked example to see the finished report."))
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                        ForEach(referrals.sorted { $0.updatedAt > $1.updatedAt }) { r in card(r) }
                    }
                }
            }
            .padding(24).frame(maxWidth: 940, alignment: .leading).frame(maxWidth: .infinity)
        }
        .navigationTitle("SIU")
    }

    /// CS3c: the claim number (or that there is none), the red flags and the disposition, in the interface language.
    static func claimLine(_ r: SIUReferral) -> String {
        let number = r.claimNumber.isEmpty ? String(localized: "No claim no.", bundle: L10n.bundle) : r.claimNumber
        let disposition = r.disposition?.label ?? String(localized: "no disposition", bundle: L10n.bundle)
        return String(localized: "\(number) · red flags: \(r.redFlags.count) · \(disposition)", bundle: L10n.bundle)
    }

    private func card(_ r: SIUReferral) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(r.title.trimmed.isEmpty ? String(localized: "Untitled", bundle: L10n.bundle) : r.title).font(.headline).lineLimit(1)
            Text(Self.claimLine(r))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            ProgressView(value: r.completionFraction).tint(.green)
            HStack {
                Text("Updated \(r.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                Button(role: .destructive) { referrals.removeAll { $0.id == r.id }; persist() } label: { Label("Remove", systemImage: "trash").labelStyle(.iconOnly) }
                    .help(StudioEraseButton.removeHelp)
                StudioEraseButton(storage: storage, id: r.id) { referrals.removeAll { $0.id == r.id }; persist() }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Button("Open") { activeID = r.id; stage = firstIncomplete(r) }
                    .buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(16).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private func newReferral() {
        var r = SIUReferral(title: "New claim file", now: Date())
        r.investigator = PlatformAccount.fullName
        StudioAudit.record(&r.history, "Created")
        referrals.append(r); persist(); activeID = r.id; stage = .claim
    }
    private func loadSample() {
        let r = SIUReferral.sample(now: Date())
        referrals.append(r); persist(); activeID = r.id; stage = .disposition
    }
    private func firstIncomplete(_ r: SIUReferral) -> SIUReferral.Stage {
        SIUReferral.Stage.allCases.first { !r.isComplete($0) } ?? .disposition
    }

    // MARK: Studio

    private func studio(_ r: Binding<SIUReferral>) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { activeID = nil } label: { Label("All claim files", systemImage: "chevron.left").font(.caption) }
                    .buttonStyle(.plain).foregroundStyle(.tint)
                TextField("File title", text: r.title).textFieldStyle(.plain).font(.headline).frame(maxWidth: 360)
                Spacer()
                StudioFillFromCaseMenu(model: r, message: $fillMessage, bind: { await storage.bind(r.wrappedValue.id, to: $0, app: appState) })
                // CS5b — the case's own working record of this profession, starting from this draft when it is new there.
                PersonaSliceLaunchMenu(prior: .siu(r.wrappedValue), boundCaseID: storage.caseOf[r.wrappedValue.id])
                Button { approveNow(r.wrappedValue) } label: {
                    Label(storage.approvedIDs.contains(r.wrappedValue.id) ? "Approved" : "Approve", systemImage: storage.approvedIDs.contains(r.wrappedValue.id) ? "checkmark.seal.fill" : "checkmark.seal")
                }.controlSize(.small)
                .help("Approve exactly this version. Reports carry a DRAFT banner until a current approval covers them; any change returns the draft to draft.")
                .task(id: r.wrappedValue.id) { await storage.refreshApproval(r.wrappedValue.id, app: appState) }
                Button { gate.run(r) { exportNow($0) } } label: { Label("Export", systemImage: "square.and.arrow.up") }.controlSize(.small)
                #if os(macOS)
                Button { gate.run(r) { printNow($0) } } label: { Label("Print", systemImage: "printer") }.controlSize(.small)
                #endif
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            if let fillMessage {
                Text(fillMessage).font(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.bottom, 6).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            stepper(r.wrappedValue)
            Divider()
            ScrollView {
                stageContent(r)
                    .padding(24).frame(maxWidth: 980, alignment: .leading).frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }

    private func stepper(_ r: SIUReferral) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(SIUReferral.Stage.allCases.enumerated()), id: \.element) { idx, s in
                Button { stage = s } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(stage == s ? AnyShapeStyle(.tint) : (r.isComplete(s) ? AnyShapeStyle(.green.opacity(0.9)) : AnyShapeStyle(.quaternary)))
                                .frame(width: 30, height: 30)
                            Image(systemName: r.isComplete(s) && stage != s ? "checkmark" : s.systemImage)
                                .scaledFont(13, weight: .semibold, relativeTo: .body)
                                .foregroundStyle(stage == s || r.isComplete(s) ? Color.white : Color.secondary)
                        }
                        Text(s.title).font(.caption2.weight(stage == s ? .bold : .regular))
                            .foregroundStyle(stage == s ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                if idx < SIUReferral.Stage.allCases.count - 1 {
                    Rectangle().fill(.quaternary).frame(height: 2).frame(maxWidth: 40)
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder
    private func stageContent(_ r: Binding<SIUReferral>) -> some View {
        switch stage {
        case .claim: claimStage(r)
        case .redFlags: redFlagsStage(r)
        case .investigation: investigationStage(r)
        case .discrepancies: discrepanciesStage(r)
        case .disposition: dispositionStage(r)
        }
    }

    private func claimStage(_ r: Binding<SIUReferral>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Claim identification", "The block that heads every SIU report.")
            HStack(spacing: 12) {
                field("Claim number", r.claimNumber)
                field("Insured / claimant", r.insured)
                field("Policy number", r.policyNumber)
            }
            HStack(spacing: 12) {
                field("Loss date", r.lossDate)
                field("Loss type", r.lossType)
                field("Claimed amount", r.claimedAmount)
            }
            field("Investigator", r.investigator)
            next(.redFlags)
        }
    }

    private func redFlagsStage(_ r: Binding<SIUReferral>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Red flags — against objective criteria",
                   "Pick each indicator from the recognized taxonomy and record the case-specific observation. \(SIUFraudIndicators.disciplineNote)")
            ForEach(r.redFlags) { $f in
                VStack(alignment: .leading, spacing: 6) {
                    Picker("Indicator", selection: $f.indicatorID) {
                        Text("Custom…").tag("")
                        ForEach(SIUFraudIndicators.categories) { c in
                            Text("\(c.group) — \(c.title)").tag(c.id)
                        }
                    }
                    .frame(maxWidth: 480)
                    TextField("What was observed in THIS claim", text: $f.note, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(1...2)
                    HStack { Spacer()
                        Button { r.wrappedValue.redFlags.removeAll { $0.id == f.id } } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }
                .padding(10).background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
            }
            Button { r.wrappedValue.redFlags.append(SIURedFlag()) } label: { Label("Add red flag", systemImage: "plus") }
            Text("Which written criteria do these flags meet?").font(.callout.weight(.semibold))
            TextField("e.g. Meets referral criteria §2(b): two or more recognized indicators…", text: r.criteriaNote, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(1...2)
            next(.investigation)
        }
    }

    private func investigationStage(_ r: Binding<SIUReferral>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Chronology & investigation",
                   "The loss chronology (every line sourced) and each investigative step with its result — the examiner wants to see the work.")
            Text("Loss chronology").font(.callout.weight(.semibold))
            ForEach(r.chronology) { $c in
                HStack(spacing: 8) {
                    TextField("yyyy-mm-dd", text: $c.date).textFieldStyle(.roundedBorder).frame(width: 110)
                    TextField("Event", text: $c.event).textFieldStyle(.roundedBorder)
                    TextField("Source", text: $c.source).textFieldStyle(.roundedBorder).frame(width: 180)
                    Button { r.wrappedValue.chronology.removeAll { $0.id == c.id } } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            Button { r.wrappedValue.chronology.append(SIUChronologyEvent()) } label: { Label("Add event", systemImage: "plus") }
                .controlSize(.small)
            Text("Investigation steps").font(.callout.weight(.semibold))
            ForEach(r.steps) { $t in
                HStack(spacing: 8) {
                    TextField("yyyy-mm-dd", text: $t.date).textFieldStyle(.roundedBorder).frame(width: 110)
                    TextField("Action (statement / EUO / records / ISO…)", text: $t.action).textFieldStyle(.roundedBorder)
                    TextField("Result", text: $t.result).textFieldStyle(.roundedBorder).frame(width: 220)
                    Button { r.wrappedValue.steps.removeAll { $0.id == t.id } } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            Button { r.wrappedValue.steps.append(SIUStep()) } label: { Label("Add step", systemImage: "plus") }
                .controlSize(.small)
            next(.discrepancies)
        }
    }

    private func discrepanciesStage(_ r: Binding<SIUReferral>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Discrepancies & findings of fact",
                   "Preserve BOTH accounts of every conflict — never average them — and state the findings the developed facts support.")
            ForEach(r.discrepancies) { $d in
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Account A", text: $d.accountA).textFieldStyle(.roundedBorder)
                    TextField("Account B (the conflicting account)", text: $d.accountB).textFieldStyle(.roundedBorder)
                    TextField("Why it matters (materiality)", text: $d.materiality).textFieldStyle(.roundedBorder)
                    HStack { Spacer()
                        Button { r.wrappedValue.discrepancies.removeAll { $0.id == d.id } } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }
                .padding(10).background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
            }
            Button { r.wrappedValue.discrepancies.append(SIUDiscrepancy()) } label: { Label("Add discrepancy", systemImage: "plus") }
            Text("Findings of fact").font(.callout.weight(.semibold))
            TextEditor(text: r.findingsOfFact).font(.body).frame(minHeight: 90)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            Text("Contrary facts and innocent explanations considered").font(.callout.weight(.semibold))
            Text("What cuts against the suspicion, and the innocent explanations for each red flag (see the red-flag worksheet's “innocent explanation” column). Required before an external referral.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: Binding(get: { r.wrappedValue.contraryFacts ?? "" }, set: { r.wrappedValue.contraryFacts = $0 }))
                .font(.body).frame(minHeight: 70)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            next(.disposition)
        }
    }

    private func dispositionStage(_ r: Binding<SIUReferral>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Disposition & report",
                   "Return to claims when suspicion isn't substantiated — that's a good outcome when the file shows the work. External referral demands reasonable suspicion, reported in good faith.")
            Picker("Disposition", selection: r.disposition) {
                Text("Not yet decided").tag(Optional<SIUDisposition>.none)
                ForEach(SIUDisposition.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
            }
            .frame(maxWidth: 460)
            TextField("Rationale", text: r.dispositionRationale, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(2...4)
            Toggle("I acknowledge the red flags are indicators — not, on their own, proof of fraud", isOn: r.indicatorsNotProofAcknowledged)
            if r.wrappedValue.disposition?.isExternalReferral == true {
                Toggle("This external referral is made in good faith under the applicable reporting statute", isOn: r.goodFaithConfirmed)
                    .tint(.orange)
            }
            if !r.wrappedValue.isComplete(.disposition) {
                Label(r.wrappedValue.disposition?.isExternalReferral == true && (r.wrappedValue.contraryFacts ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      ? "An external referral needs the contrary facts and innocent explanations considered (Discrepancies stage), as well as the rationale and acknowledgments."
                      : "The report unlocks when a disposition, its rationale, and the acknowledgments are recorded.",
                      systemImage: "lock.fill")
                    .font(.caption).foregroundStyle(.orange)
            }
            Text("Report preview").font(.callout.weight(.semibold))
            ScrollView([.horizontal, .vertical]) {
                Text(SIUReportRenderer.markdown(r.wrappedValue, generatedAt: Date()))
                    .font(.callout.monospaced()).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .frame(maxHeight: 360)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))
            HStack(spacing: 10) {
                Button { gate.run(r) { copyNow($0) } } label: { Label("Copy", systemImage: "doc.on.doc") }
                Button { gate.run(r) { exportNow($0) } } label: { Label("Export Markdown", systemImage: "square.and.arrow.up") }
                #if os(macOS)
                Button { gate.run(r) { printNow($0) } } label: { Label("Print / Save as PDF", systemImage: "printer") }
                #endif
            }
        }
    }

    // MARK: Small pieces

    private func header(_ title: String, _ blurb: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title2.weight(.bold))
            Text(blurb).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func field(_ label: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            TextField(label, text: text).textFieldStyle(.roundedBorder)
        }
    }
    private func next(_ s: SIUReferral.Stage) -> some View {
        HStack { Spacer(); Button { stage = s } label: { Label("Next: \(s.title)", systemImage: "arrow.right") }.buttonStyle(.borderedProminent) }
    }

    /// Every deliverable that LEAVES the studio (copy/print/export) carries a
    /// signed seal — content hash, honest stage completion, signer key.
    private func sealed(_ r: SIUReferral, approved: Bool = false) -> String {
        let stages = SIUReferral.Stage.allCases
        return StudioDeliverableSeal.sealedReport(
            studio: "SIU Investigation", title: r.title,
            report: (approved ? "" : StudioStorage.draftBanner) + SIUReportRenderer.markdown(r, generatedAt: Date()),
            stagesComplete: stages.filter { r.isComplete($0) }.count,
            stagesTotal: stages.count, at: Date())
    }

    // MARK: Export package (review R2) — rendered and sealed once; the same bytes are written and recorded

    private func exportNow(_ v: SIUReferral) {
        Task {
            guard let pkg = await storage.package(v, app: appState, authorise: .init(provenance: v.provenance, values: v.gateValues, privileged: SIUReferral.needsPrivilegedSources), render: { sealed(v, approved: $0) }) else { return }
            exportPackage = pkg
            showExporter = true
        }
    }
    private func copyNow(_ v: SIUReferral) {
        Task {
            guard let pkg = await storage.package(v, app: appState, authorise: .init(provenance: v.provenance, values: v.gateValues, privileged: SIUReferral.needsPrivilegedSources), render: { sealed(v, approved: $0) }) else { return }
            #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(pkg.text, forType: .string)
            #endif
            storage.exported(pkg, format: "clipboard", writtenTo: nil, app: appState)
        }
    }
    private func printNow(_ v: SIUReferral) {
        Task {
            guard let pkg = await storage.package(v, app: appState, authorise: .init(provenance: v.provenance, values: v.gateValues, privileged: SIUReferral.needsPrivilegedSources), render: { sealed(v, approved: $0) }) else { return }
            #if os(macOS)
            // Recorded only when the print job completed — a cancelled dialog, or a build that cannot print, records nothing.
            if AppPrinting.run(text: pkg.text, jobTitle: "SIU Report — \(v.title)").released { storage.exported(pkg, format: "print", writtenTo: nil, app: appState) }
            #endif
        }
    }
    /// Approve exactly this version (every stage complete, every source resolved, nothing waived).
    private func approveNow(_ v: SIUReferral) {
        Task {
            let why = await storage.approve(v, provenance: v.provenance, values: v.gateValues, privileged: SIUReferral.needsPrivilegedSources, mandatory: SIUReferral.mandatoryEvidence, app: appState)
            storage.notice = why ?? "Approved — this exact version. Any change returns it to draft."
        }
    }
    private var activeReport: String {
        guard let b = activeBinding else { return "" }
        return sealed(b.wrappedValue)
    }
    private var exportFilename: String {
        "siu-report-\((activeBinding?.wrappedValue.claimNumber ?? "claim").replacingOccurrences(of: " ", with: "-").lowercased())"
    }
}

#if DEBUG
#Preview("SIU Studio") {
    SIUStudioView().platformFrame(width: 1040, height: 760)

}
#endif
