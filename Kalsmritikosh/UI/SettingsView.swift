//
//  SettingsView.swift
//  Kalsmritikosh
//
//  Lets the user see which providers the CapabilityRegistry currently
//  knows about, pin a specific provider per capability tier (reasoning,
//  summarization, embedding, etc.), and toggle the PrivacyGate that
//  decides whether cloud providers are eligible.
//

import SwiftUI
import OSLog
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public struct SettingsView: View {
    @Environment(AppState.self) private var appState
    /// Persona walk 2026-12-07 — the lead line names the person's own kind of case.
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var settingsPersonaRaw = ""
    @Environment(\.personaOverride) private var personaOverride
    @State private var providerIDs: [String] = []
    @State private var manifests: [ModelManifest] = []
    @State private var pins: [ModelCapability: String] = [:]
    // Unified path IN-22 (owner 2026-11-22) — not tested yet: on by default, the same store and default as EmailLoader.
    @State private var threadCoalescing: Bool = EmailLoader.threadCoalescingEnabled
    @State private var showIngestGuide = false
    /// Owner 2026-12-12: the legal notices show in the interface language (machine translation); this shows the governing English.
    @State private var legalInEnglish = false
    /// SURFACE STYLE switch — classic vs catalog-driven analytic launchers.
    @AppStorage(FeatureFlags.preferClassicSurfacesKey) private var preferClassicSurfaces = false
    /// CONFORMANCE STYLE switch — classic checklist readout vs strict per-rule assessment.
    @AppStorage(FeatureFlags.classicConformanceKey) private var classicConformance = false
    /// CUSTOM PROTOCOL STUDIO (roadmap 2.0) — on by default since AUTO-14 (2026-11-22).
    // Unified path AUTO-14 (owner 2026-11-22) — not tested yet: on by default.
    @AppStorage(FeatureFlags.customProtocolStudioKey) private var customProtocolStudio = true
    @State private var showT3InResults: Bool = UserDefaults.standard.object(forKey: "kalsmritikosh.history.showT3InResults") as? Bool ?? false
    @State private var baselineRunning = false
    @State private var baselineStatus: String?
    @State private var baselineReportURL: URL?
    @State private var smokeRunning = false
    @State private var smokeStatus: String?
    @State private var smokeFailures: [String] = []
    @State private var fastEvalRunning = false
    @State private var fastEvalStatus: String?
    @State private var fastEvalReportURL: URL?
    @State private var gate3Running = false
    @State private var gate3Status: String?
    @State private var gate3ReportURL: URL?
    @State private var allDiagnosticsRunning = false
    @State private var allDiagnosticsStatus: String?
    @State private var allDiagnosticsURL: URL?
    @State private var releaseReadinessRunning = false
    @State private var releaseReadinessReport: ReleaseReadiness.Report?
    @State private var releaseReadinessStatus: String?
    @State private var realDataProbeRunning = false
    @State private var realDataProbeStatus: String?
    @State private var realDataProbeURL: URL?
    @State private var selfEvalRunning = false
    @State private var selfEvalStatus: String?
    @State private var milestoneRunning = false
    @State private var milestoneStatus: String?
    @State private var legacyRecoveryRunning = false
    @State private var legacyRecoveryStatus: String?
    @State private var wipeReingestRunning = false
    @State private var wipeReingestStatus: String?
    @State private var rebuildBondsRunning = false
    @State private var rebuildBondsStatus: String?
    @State private var rebuildSynthQRunning = false
    @State private var rebuildSynthQStatus: String?
    @State private var healthCheckRunning = false
    @State private var healthCheckStatus: String?
    @State private var healthCheckURL: URL?
    @State private var goldenThreadRunning = false
    @State private var goldenThreadStatus: String?
    @State private var goldenThreadURL: URL?
    @State private var goldenThreadMatch = ""
    @State private var answerHarnessRunning = false
    @State private var answerHarnessStatus: String?
    @State private var answerHarnessURL: URL?
    @State private var fixedPointRunning = false
    @State private var fixedPointStatus: String?
    @State private var fixedPointURL: URL?
    @State private var confirmFixedPoint = false
    @State private var inventoryRunning = false
    @State private var inventoryStatus: String?
    @State private var inventoryURL: URL?
    @State private var modelAdviceExpanded: Bool = false
    @State private var ollamaPullRunning: Bool = false
    @State private var ollamaPullStatus: String?
    @State private var ollamaPullFraction: Double = 0

    // G2-3 BYO — bring-your-own model registries surfaced in Settings.
    @State private var ggufEntries: [GGUFRegistry.Entry] = []
    @State private var cloudEntries: [CloudEndpointRegistry.Endpoint] = []
    @State private var mlxModels: [MLXDiscovery.UserMLXModel] = []
    @State private var ggufImporterPresented: Bool = false
    // Cloud endpoint form fields.
    @State private var newCloudName: String = ""
    @State private var newCloudBaseURL: String = "https://api.openai.com/v1"
    @State private var newCloudModelName: String = "gpt-4o-mini"
    @State private var newCloudAPIKey: String = ""
    @State private var newCloudContextWindow: String = "128000"
    @State private var newCloudFamily: String = "openai"
    @State private var newCloudTier: ModelManifest.Tier = .large
    @State private var cloudFormError: String?

    private let surfacedCapabilities: [ModelCapability] = [
        .reasoning, .summarization, .extraction,
        .classification, .routing, .embedding
    ]

    /// Everyday users never need the model/provider/diagnostics machinery —
    /// the app auto-selects the best model for the device. Those sections live
    /// under a collapsed "Advanced" disclosure, off by default.
    @AppStorage(FeatureFlags.aiModeKey) private var aiModeRaw = AIMode.guided.rawValue
    // Collapsed every time Settings opens (user evaluation 2026-11-02, M4: a remembered expansion put
    // "RELEASE READY: NO" and "Wipe & re-ingest everything" in front of a first-time user).
    @State private var showAdvanced = false
    /// IN-02 — disk used by kept (sealed) copies of originals, shown under the managed-copies toggle.
    @State private var vaultBytes: Int64?
    /// 2026-11-06 scope: the engine (KnowledgeModule) switchboard is for troubleshooting, collapsed by default.
    @State private var showEngineComponents = false
    @State private var showRetiredStudio = false
    /// Collapses the many individual diagnostic tools so only the single
    /// "release readiness" check is prominent. Off by default.
    @AppStorage("kalsmritikosh.settings.showMoreDiagnostics") private var showMoreDiagnostics = false

    /// D-10 — anchor requested by the ⌘K palette / menu bar. When set, the
    /// matching group is expanded, scrolled into view, and flashed twice.
    @Binding private var anchor: SettingsAnchor?
    @State private var flashedAnchor: SettingsAnchor?

    public init(anchor: Binding<SettingsAnchor?> = .constant(nil)) {
        self._anchor = anchor
    }

    public var body: some View {
        ScrollViewReader { proxy in
            settingsScroll
                .onChange(of: anchor) { _, new in
                    if let new { reveal(new, proxy: proxy) }
                }
                .task {
                    if let a = anchor { reveal(a, proxy: proxy) }
                }
        }
    }

    private var settingsScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Settings").font(Theme.display(28, .bold))
                    // Persona walk 2026-12-07: what is set here in plain words (the old line named an on-device model the
                    // release does not offer, AI-42).
                    Text(PersonaEveryday.settingsLead(personaOverride ?? { _ = settingsPersonaRaw; return PersonaEveryday.resolve() }()))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    // Usability evaluation 2026-11-02 (M4): a red developer self-check at the top of Settings
                    // alarmed first-time users; the full self-test stays under Advanced ▸ Diagnostics.
                    #if DEBUG
                    selfCheckChip
                    #endif
                }
                InvestigatorProfileSection()

                // ── Everyday settings — each category collapsed behind its
                //    header so Settings opens minimal. Click a header to expand.
                // M4: with AI off (the evidence-only default) no model is needed, so a red "Model won't run
                // well" is a false alarm.
                // AI-42 (owner 2026-11-23): local generative models are not offered, so no model advice or setup.
                if RetiredPaths.isOn(.localGenerativeProviders), !EvidenceOnlyRelease.enforced, let advice = appState.modelChoiceAdvice, advice.severity != .ok {
                    modelChoiceBanner(advice)
                }
                #if DEBUG
                if RetiredPaths.isOn(.localGenerativeProviders), let setup = appState.ollamaSetupSuggestion {
                    settingsGroup("Local model setup", "cpu", anchor: .localModelSetup) { ollamaSetupSection(setup) }
                }
                #endif
                // Owner 2026-12-06: the persona and subject (one chooser for both; the older focus settings follow it).
                settingsGroup("Your work", "person.crop.rectangle", anchor: .yourWork) { YourWorkSection() }
                settingsGroup("Answering & modes", "slider.horizontal.3", anchor: .answeringModes) { systemModeSection }
                // Love programme L1 (2026-12-06): "Settings ▸ Online" is a real group (the help and the app's own hints
                // name it): the Private / Online choice, the AI plan or own key, and the usage.
                settingsGroup("Online", "network", anchor: .online) {
                    VStack(alignment: .leading, spacing: 16) {
                        connectivitySection
                        if ProductModuleFlags.isEnabled(.onlineAnswers) || ConnectivityMode.stored == .online {
                            OnlineSettingsSection()
                        }
                    }
                }
                settingsGroup("Modules", "switch.2", anchor: .modules) { modulesSection }
                settingsGroup("Privacy", "hand.raised", anchor: .privacy) { privacySection }
                settingsGroup("Background maintenance", "moon.zzz", anchor: .backgroundMaintenance) { maintenanceSection }
                settingsGroup("Document reading", "tray.and.arrow.down", anchor: .ingestOptions) { optionalIngestSection }
                settingsGroup("Subscription", "creditcard", anchor: .subscription) { subscriptionSection }
                settingsGroup("Your data", "trash", anchor: .yourData) { dataSection }
                settingsGroup("Retention", "archivebox", anchor: .retention) { RetentionSettingsSection() }   // ALCOA ALC-20
                settingsGroup("Help & feedback", "envelope", anchor: .helpFeedback) { feedbackSection }
                settingsGroup("Legal & privacy", "checkmark.shield", anchor: .legalPrivacy) { legalSection }

                // ── Advanced (collapsed by default) ───────────────────────
                Divider()
                DisclosureGroup(isExpanded: $showAdvanced) {
                    VStack(alignment: .leading, spacing: 24) {
                        intelligenceSection
                        Divider()
                        diagnosticsSection
                        // P2.6/P8.7 — model picker, provider list, BYO models,
                        // per-tier pinning and the evaluation runner are
                        // developer/internal tools, not consumer settings.
                        // SIXTEENTH REVIEW: the picker moved here too — the
                        // Release build registers only Apple Foundation Models
                        // + the bundled BGE models, so there is nothing to
                        // pick, and its copy referenced cloud/LAN/BYO models
                        // that do not exist in Release. DEBUG/internal only.
                        #if DEBUG
                        if RetiredPaths.isOn(.localGenerativeProviders) {   // AI-42: local models not offered
                            Divider()
                            modelPickerSection
                        }
                        Divider()
                        providersSection
                        if RetiredPaths.isOn(.localGenerativeProviders) {
                            Divider()
                            userModelsSection
                        }
                        Divider()
                        pinningSection
                        Divider()
                        narrativeEvalSection
                        #endif
                    }
                    .padding(.top, 12)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "wrench.and.screwdriver")
                            .foregroundStyle(Theme.brand)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Advanced").font(.title3.bold())
                            Text("Answering depth and diagnostics — power users only. The app works fully without touching these.")
                                .font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .scrollContentBackground(.hidden)
        .background(AuroraBackdrop(intensity: 0.5))
        .task {
            await reload()
            // Zero-touch: run the fast self-check automatically the first
            // time Settings opens (no LLM, seconds) so the verdict is shown
            // without the user hunting for a button. Cached on AppState, so
            // navigating away and back does not re-run it.
            await appState.runFastSelfCheckIfNeeded()
        }
    }

    /// Compact, always-visible self-check verdict at the very top of
    /// Settings. Auto-populated — the user never clicks to see it. Tapping
    /// re-runs the fast checks on demand.
    @ViewBuilder
    private var selfCheckChip: some View {
        if let r = appState.selfCheckReport {
            let passed = r.checks.filter(\.passed).count
            let ok = r.checks.allSatisfy { $0.passed || !$0.blocker }
            Button {
                Task { await runReleaseReadiness(mode: .fast) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: ok ? "checkmark.seal.fill" : "exclamationmark.octagon.fill")
                        .foregroundStyle(ok ? .green : .red)
                    // GUI walk 2026-12-08: "Self-check passed 13/16" read as a contradiction — say that nothing blocking
                    // failed and how many minor checks did not pass.
                    let minor = r.checks.count - passed
                    Text(!ok ? "Self-check found issues" : minor == 0 ? "Self-check passed" : "No blocking problem")
                        .font(.caption.weight(.semibold))
                    Text(verbatim: minor == 0 || !ok ? String(localized: "\(passed) of \(r.checks.count) checks · all formats")
                                           : String(localized: "\(minor) minor checks to look at") + " · " + String(localized: "\(passed) of \(r.checks.count) passed"))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                    if releaseReadinessRunning {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background((ok ? Color.green : Color.red).opacity(0.10), in: Capsule())
                .overlay(Capsule().stroke((ok ? Color.green : Color.red).opacity(0.30), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Re-run the fast self-check (deterministic logic + all Convert formats). No LLM, a few seconds.")  // jargon-ok: developer diagnostics
        } else {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Running self-check…")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    /// HISTORY Phase F.4 — narrative-eval history. The
    /// EvalDashboardView reads NarrativeEvalReportStore for past runs
    /// (persisted by SmokeTest when KALSMRITIKOSH_NARRATIVE_EVAL=1) and
    /// renders each with delta arrows vs the previous run.
    private var narrativeEvalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Narrative Eval History").font(.title3.bold())
            Text("Each run of the in-app SmokeTest with `KALSMRITIKOSH_NARRATIVE_EVAL=1` lands here. Coverage / citation density / contradiction recall / confidence RMSE — arrows show movement vs the previous run.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            EvalDashboardView()
                .frame(minHeight: 300)
        }
    }

    private var diagnosticsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Diagnostics").font(.title3.bold())

            // THE one check to run before shipping — a single verdict banner
            // with a Fast (seconds) and Deep (full) button. Everything else is
            // tucked into the collapsed "More tools" group below so there is no
            // wall of buttons to choose between.
            // Release-readiness + eval/smoke harnesses are developer tools —
            // they speak in Gates, fixtures, and ship checks. DEBUG only.
            #if DEBUG
            releaseReadinessBanner
            #endif

            DisclosureGroup(isExpanded: $showMoreDiagnostics) {
              VStack(alignment: .leading, spacing: 8) {
            // Unified path QA-20 (owner 2026-11-22) — not tested yet.
            LocalMeasurementsPanel()
            #if DEBUG
            Text("**Run Full Diagnostics** — one-button orchestrator. Runs the smoke test + Fast Eval + Gate 3 Multi-hop in sequence and writes a single unified `diagnostics-summary.md` you can share. ~10–12 minutes end-to-end.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runAllDiagnostics() }
                } label: {
                    if allDiagnosticsRunning {
                        Label("Running…", systemImage: "hourglass")
                    } else {
                        Label("Run Full Diagnostics", systemImage: "play.circle.fill")
                    }
                }
                .disabled(allDiagnosticsRunning)
                if let url = allDiagnosticsURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Reveal summary", systemImage: "doc.text")
                    }
                }
            }
            if let status = allDiagnosticsStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            Text("Generate the Gate 1 baseline. Boots an isolated copy of Investigations Made Easy into a temp directory, ingests the bundled ProjectDelta fixture, runs the EvalKit harness through the freshly-booted brain, and writes `eval-report.md` to the app container's Documents folder. Your real database is untouched.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runBaseline() }
                } label: {
                    if baselineRunning {
                        Label("Running…", systemImage: "hourglass")
                    } else {
                        Label("Generate Gate 1 Baseline", systemImage: "checkmark.seal")
                    }
                }
                .disabled(baselineRunning)
                if let url = baselineReportURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                }
            }
            if let status = baselineStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            Text("Fast Eval — runs only 4 representative questions (1 per class). ~5 minutes vs ~20. Directional signal only; not a Gate 1 verdict.")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runFastEval() }
                } label: {
                    if fastEvalRunning {
                        Label("Running…", systemImage: "hourglass")
                    } else {
                        Label("Run Fast Eval (4 questions)", systemImage: "bolt.fill")
                    }
                }
                .disabled(fastEvalRunning)
                if let url = fastEvalReportURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                }
            }
            if let status = fastEvalStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)
            #endif

            Text("Generate Knowledge Inventory — per-file readout of EVERYTHING Investigations Made Easy extracted from your archive: source path, content preview, entities, events, bonds. Pair against your originals to spot ingest gaps. Writes `knowledge-inventory.md` to ~/Documents/EvalBaselines/.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runInventory() }
                } label: {
                    if inventoryRunning {
                        Label("Generating…", systemImage: "hourglass")
                    } else {
                        Label("Generate Knowledge Inventory", systemImage: "list.bullet.rectangle")
                    }
                }
                .disabled(inventoryRunning)
                if let url = inventoryURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Open inventory", systemImage: "doc.text")
                    }
                }
            }
            if let status = inventoryStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            Text("Check Data Health — read-only audit of your LIVE database. Counts every layer (files, KOs, chunks, entities, events, vectors, bonds, memory) and flags incomplete ingestion (KOs without chunks, entities without fact_type, etc.). Writes data-health-report.md to ~/Documents/EvalBaselines/. Safe to run anytime.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runHealthCheck() }
                } label: {
                    if healthCheckRunning {
                        Label("Auditing…", systemImage: "hourglass")
                    } else {
                        Label("Check Data Health", systemImage: "stethoscope")
                    }
                }
                .disabled(healthCheckRunning)
                if let url = healthCheckURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Open report", systemImage: "doc.text")
                    }
                }
            }
            if let status = healthCheckStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            // A-1 — the Golden Thread. Separate control from the health check on
            // purpose: that one answers "is the archive healthy?" in aggregate,
            // this one answers "where did THIS document stop?". Aggregates
            // cannot localise a break, because a single document failing early
            // leaves every total looking healthy.
            Text("Trace One Document — follows a single document through every stage in order (file → version → blocks → derivation → chunks → vectors → keyword → entities → events → facts → retrieval → citation) and reports where the chain breaks. Ends with a LIVE search and citation check, so it proves the document is actually findable and quotable, not merely stored. Leave the box empty to trace the most recent document. Writes golden-thread.md to ~/Documents/EvalBaselines/.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                TextField("part of a filename (optional)", text: $goldenThreadMatch)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 240)
                Button {
                    Task { await runGoldenThread() }
                } label: {
                    if goldenThreadRunning {
                        Label("Tracing…", systemImage: "hourglass")
                    } else {
                        Label("Trace One Document", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    }
                }
                .disabled(goldenThreadRunning)
                if let url = goldenThreadURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Open trace", systemImage: "doc.text")
                    }
                }
            }
            if let status = goldenThreadStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            // C-1 — the answer side. Costs real model calls, so it is a
            // deliberate action rather than anything automatic.
            Text("Check Answering — builds a handful of questions FROM your own ledger (a subject it knows, a value it holds, a year it has events for), asks them, and checks each answer carries citations. Then it asks one question about a randomly generated reference that cannot exist, and checks the app REFUSES to answer it. Answering that one would mean the evidence gate is not holding, which is reported above everything else. Uses the on-device model, so it takes a minute. Writes answer-harness.md to ~/Documents/EvalBaselines/.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runAnswerHarness() }
                } label: {
                    if answerHarnessRunning {
                        Label("Asking…", systemImage: "hourglass")
                    } else {
                        Label("Check Answering", systemImage: "checkmark.bubble")
                    }
                }
                .disabled(answerHarnessRunning)
                if let url = answerHarnessURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Open results", systemImage: "doc.text")
                    }
                }
            }
            if let status = answerHarnessStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            // I-7 — the archive self-test, a diagnostic (owner decision 2026-11-06: INTERNAL, not an accuracy claim).
            Divider().padding(.vertical, 4)
            moduleToggle(.archiveSelfScore)
            if ProductModuleFlags.isEnabled(.archiveSelfScore) {
                Divider().padding(.vertical, 4)
                Text("Archive self-test (troubleshooting) — asks up to 20 questions whose answers your ledger already states, plus 3 that have no answer, and counts the results. The questions come from the same archive, so this is a consistency check, not a measure of real-world accuracy; nothing is shown with answers. Uses the on-device model, so it takes a few minutes.")  // jargon-ok: developer diagnostics
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await runSelfScore() }
                } label: {
                    Label(selfScoreRunning ? "Running…" : "Run the archive self-test",
                          systemImage: selfScoreRunning ? "hourglass" : "target")
                }
                .disabled(selfScoreRunning)
                if let card = selfScoreCard ?? ArchiveSelfScore.latest() {
                    Text(card.summary)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            Divider().padding(.vertical, 4)

            // W0-1 — scale-run recorder: memory footprint + documents read, for SHIP_DECISIONS.
            Text("Scale run recorder — start it, then add a large folder in Sources. It samples this app's memory footprint and documents read every 10 seconds; stop it when reading ends to get a summary (baseline, peak, whether memory stayed flat) to record in SHIP_DECISIONS.md. Saved to Application Support/Kalsmritikosh/ScaleRuns.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if ScaleRunRecorder.shared.running {
                    Button("Stop and summarise (\(ScaleRunRecorder.shared.samples.count) samples)") {
                        scaleRunSummary = ScaleRunRecorder.shared.stop()
                    }
                } else {
                    Button("Start scale run recorder") { ScaleRunRecorder.shared.start(appState: appState); scaleRunSummary = nil }
                }
            }
            if let scaleRunSummary {
                Text(scaleRunSummary).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            // D-1 — the only diagnostic here that WRITES, so it is confirmed
            // first. Every other one is read-only and needs no permission.
            Text("Check For Drift — runs every background pass three times and checks that the second and third runs change nothing. If they do, some part of your ledger is being rewritten on every launch, which is how counts grow without new documents. UNLIKE THE OTHER CHECKS, THIS ONE WRITES: the property being tested is a property of writing, so it cannot be done read-only. Your original files and stored evidence are never touched. Takes a few minutes on a large archive. Writes fixed-point-check.md to ~/Documents/EvalBaselines/.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    confirmFixedPoint = true
                } label: {
                    if fixedPointRunning {
                        Label("Checking…", systemImage: "hourglass")
                    } else {
                        Label("Check For Drift", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(fixedPointRunning)
                if let url = fixedPointURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Open result", systemImage: "doc.text")
                    }
                }
            }
            if let status = fixedPointStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            // A4 — synthetic questions are internal/debug-only; the rebuild
            // control is not shown in consumer release.
            #if DEBUG
            Divider().padding(.vertical, 4)

            Text("Rebuild synthetic questions — runs the heuristic generator over chunks of KOs ingested BEFORE the G2 wiring landed. Populates synthetic_questions + its FTS index so the question-shaped retrieval layer can match. No LLM calls; runs in seconds. Idempotent — KOs that already have questions are skipped.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await rebuildSyntheticQuestions() }
                } label: {
                    if rebuildSynthQRunning {
                        Label("Rebuilding…", systemImage: "hourglass")
                    } else {
                        Label("Rebuild Synthetic Questions", systemImage: "questionmark.bubble")
                    }
                }
                .disabled(rebuildSynthQRunning)
            }
            if let status = rebuildSynthQStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            // (DEBUG block continues: bond rebuild, Gate 3, and the smoke test
            // are developer/maintenance harnesses, not consumer settings.)

            Divider().padding(.vertical, 4)

            Text("Rebuild typed bonds — walks your existing knowledge_objects and re-runs BondConstructor against the already-extracted entities + events. Use this once after upgrading to a build that ships the fact_bonds table (v13) so your production archive picks up bonds without forcing a full re-ingest. Idempotent — safe to re-run.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await rebuildBonds() }
                } label: {
                    if rebuildBondsRunning {
                        Label("Rebuilding…", systemImage: "hourglass")
                    } else {
                        Label("Rebuild Typed Bonds", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(rebuildBondsRunning)
            }
            if let status = rebuildBondsStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            Text("Gate 3 Multi-hop — runs only M1..M4, the typed-multihop subset the bond engine is designed to answer. Watch the Walk cov. / Walk steps/Q columns in the report to verify the schema-aware retrieval layer is firing.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runGate3Multihop() }
                } label: {
                    if gate3Running {
                        Label("Running…", systemImage: "hourglass")
                    } else {
                        Label("Run Gate 3 Multi-hop (M1–M4)", systemImage: "point.3.connected.trianglepath.dotted")  // jargon-ok: developer diagnostics
                    }
                }
                .disabled(gate3Running)
                if let url = gate3ReportURL {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                }
            }
            if let status = gate3Status {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider().padding(.vertical, 4)

            Text("Run the in-process smoke test. Boots an isolated AppState into a temp directory, ingests the bundled ProjectDelta fixture, runs every T1–T13 + G2-TEMPORAL + G2-1.5 assertion, and reports pass/fail counts. Your real database is untouched.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button {
                    Task { await runSmokeTest() }
                } label: {
                    if smokeRunning {
                        Label("Running…", systemImage: "hourglass")
                    } else {
                        Label("Run Smoke Test", systemImage: "checkmark.circle")
                    }
                }
                .disabled(smokeRunning)
            }
            if let status = smokeStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if !smokeFailures.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(smokeFailures.enumerated()), id: \.offset) { _, line in
                        Text("• \(line)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }
                .padding(.leading, 8)
            }
            #endif
              }
            } label: {
                Label("More diagnostic tools (advanced)", systemImage: "wrench.and.screwdriver")
                    .font(.callout.weight(.medium))
            }
        }
    }

    /// One-button release gate. Visually distinct from the other
    /// diagnostics buttons so the user knows this is THE check to
    /// run before public distribution. PASS → safe to ship without
    /// TestFlight; FAIL → see report for blockers.
    @ViewBuilder
    private var releaseReadinessBanner: some View {
        // Prefer a run started here; otherwise show the auto self-check that
        // ran when Settings first opened — so the verdict + per-check list is
        // visible with zero clicks.
        let displayed = releaseReadinessReport ?? appState.selfCheckReport
        let verdictColor: Color = {
            guard let r = displayed else { return .blue }
            return r.releaseReady ? .green : .red
        }()
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: displayed.map { $0.releaseReady ? "checkmark.seal.fill" : "exclamationmark.octagon.fill" } ?? "shippingbox.fill")
                    .font(.title)
                    .foregroundStyle(verdictColor)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Release Readiness")
                        .font(.title3.bold())
                    Text("One button checks whether the app is ready to share. It runs the built-in tests and audits, then shows a single verdict — **green means ready**. Takes a couple of minutes; no internet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // THE single action. Runs the fast gate (no LLM, ~2–5 min) — the
            // right default for "is it ready". The slower/real-data variants are
            // small secondary links below so they don't compete for the click.
            Button {
                Task { await runReleaseReadiness(mode: .fast) }
            } label: {
                if releaseReadinessRunning {
                    Label("Checking…", systemImage: "hourglass")
                } else {
                    Label("Check if ready to ship", systemImage: "checkmark.seal.fill")
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(verdictColor)
            .disabled(releaseReadinessRunning || realDataProbeRunning)

            // Secondary, de-emphasized options.
            HStack(spacing: 16) {
                Button("Full deep check (slow)") {
                    Task { await runReleaseReadiness(mode: .deep) }
                }
                .disabled(releaseReadinessRunning)
                Button("Test on my real files") {
                    Task { await runRealDataProbe() }
                }
                .disabled(realDataProbeRunning)
                if realDataProbeRunning { ProgressView().controlSize(.mini) }
                Button("Retrieval self-check") {
                    Task { await runRetrievalSelfEval() }
                }
                .disabled(selfEvalRunning)
                if selfEvalRunning { ProgressView().controlSize(.mini) }
                Button("Rebuild legal milestones") {
                    Task { await runMilestoneBackfill() }
                }
                .disabled(milestoneRunning)
                .help("Scan ingested documents for legal/patent milestones (filed, hearing, objection, granted) and add them as dated events — the story spine.")  // jargon-ok: developer diagnostics
                if milestoneRunning { ProgressView().controlSize(.mini) }
                Button("Recover legacy .doc/.xls") {
                    Task { await runLegacyRecovery() }
                }
                .disabled(legacyRecoveryRunning)
                .help("Re-ingest legacy Word/Excel (.doc/.xls) files that failed before the real OLE2 parsers landed. Idempotent.")  // jargon-ok: developer diagnostics
                if legacyRecoveryRunning { ProgressView().controlSize(.mini) }
                Button(role: .destructive) {
                    Task { await runWipeReingest() }
                } label: { Text("Wipe & re-ingest everything") }  // jargon-ok: developer diagnostics
                .disabled(wipeReingestRunning)
                .help("Start fresh: erase all ingested data and re-ingest every source folder through the current pipeline. Destructive — clears the library (workspaces/reviews too). Runs in place; no relaunch needed.")  // jargon-ok: developer diagnostics
                if wipeReingestRunning { ProgressView().controlSize(.mini) }
                if let url = realDataProbeURL {
                    Button("Reveal probe") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
                if let report = releaseReadinessReport {
                    Button("Reveal report") {
                        NSWorkspace.shared.activateFileViewerSelecting([report.reportURL])
                    }
                }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .buttonStyle(.borderless)
            if let report = displayed {
                HStack(spacing: 6) {
                    Image(systemName: report.releaseReady ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(verdictColor)
                    Text(report.releaseReady ? "RELEASE READY: YES" : "RELEASE READY: NO")
                        .font(.headline)
                        .foregroundStyle(verdictColor)
                    Text(String(format: "· %.1fs · %d checks", report.totalSeconds, report.checks.count))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(report.checks.enumerated()), id: \.offset) { _, check in
                        HStack(alignment: .top, spacing: 6) {
                            Text(check.passed ? "✓" : (check.blocker ? "✗" : "⚠"))
                                .foregroundStyle(check.passed ? .green : (check.blocker ? .red : .orange))
                                .frame(width: 14, alignment: .leading)
                            Text(check.name).font(.caption.monospaced())
                            Spacer()
                            Text(check.detail)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
                .padding(.leading, 4)
                .padding(.top, 4)
            } else if let status = releaseReadinessStatus {
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            if let status = realDataProbeStatus {
                Divider().padding(.vertical, 2)
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let status = selfEvalStatus {
                Divider().padding(.vertical, 2)
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let status = milestoneStatus {
                Divider().padding(.vertical, 2)
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let status = legacyRecoveryStatus {
                Divider().padding(.vertical, 2)
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let status = wipeReingestStatus {
                Divider().padding(.vertical, 2)
                Text(status)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(verdictColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(verdictColor.opacity(0.35), lineWidth: 1)
        )
    }

    private func runReleaseReadiness(mode: ReleaseReadiness.Mode) async {
        releaseReadinessRunning = true
        releaseReadinessReport = nil
        releaseReadinessStatus = mode == .fast
            ? "Fast gate — schema → deterministic logic → convert exporters → engine/MoE → bundle → capability → live health (no LLM)…"  // jargon-ok: developer diagnostics
            : "Deep eval — everything in Fast PLUS smoke + Fast Eval + Gate 3 (LLM-heavy, may take hours)…"  // jargon-ok: developer diagnostics
        defer { releaseReadinessRunning = false }
        let result = await ReleaseReadiness.run(appState, mode: mode)
        releaseReadinessReport = result
        appState.recordSelfCheck(result)
        releaseReadinessStatus = nil
    }

    /// Runs a handful of questions against the user's LIVE archive (read-only)
    /// and reports LLM calls + latency + which real files got cited — the
    /// real-data complement to the fixture-based Fast/Deep evals.
    private func runRealDataProbe() async {
        realDataProbeRunning = true
        realDataProbeURL = nil
        realDataProbeStatus = String(localized: "Probing your archive (read-only) — asking questions about your real entities…", bundle: L10n.bundle)
        defer { realDataProbeRunning = false }
        let result = await RealDataProbe.run(appState)
        realDataProbeURL = result.reportURL
        if result.results.isEmpty {
            realDataProbeStatus = String(localized: "No questions could be built — is anything ingested yet?", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
            return
        }
        let probeHeader = "✓ Real-data probe: \(result.questionCount) question(s)"  // l10n-exempt: developer diagnostics
        let avgCalls = String(format: "%.1f", result.avgCallsPerQuestion)
        let avgLatency = String(format: "%.1f", result.avgLatencySeconds)
        let totalSeconds = String(format: "%.1f", result.totalSeconds)
        let probeStats = "avg \(avgCalls) LLM call(s)/question · avg \(avgLatency)s/question · \(totalSeconds)s total"  // jargon-ok: developer diagnostics — l10n-exempt: developer diagnostics
        let probeReport = "Report: \(result.reportURL?.lastPathComponent ?? "—")"  // l10n-exempt: developer diagnostics
        realDataProbeStatus = [probeHeader, probeStats, probeReport].joined(separator: "\n")
    }

    /// Label-free retrieval quality on the user's own data: recall@k for whether
    /// the index returns a chunk when queried with text drawn from it. Read-only.
    private func runRetrievalSelfEval() async {
        selfEvalRunning = true
        selfEvalStatus = String(localized: "Sampling your chunks and measuring retrieval recall (read-only)…", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
        defer { selfEvalRunning = false }
        guard let report = await appState.runRetrievalSelfEval() else {
            selfEvalStatus = String(localized: "Retrieval self-check unavailable — the vector layer isn't ready yet.", bundle: L10n.bundle)
            return
        }
        selfEvalStatus = """
        ✓ Retrieval self-check: \(report.summary)
        Measures whether the index finds what it stored — a real quality signal, but NOT the human-labelled answer-accuracy benchmark.
        """
    }

    /// Rebuild the legal/patent milestone events over already-ingested documents
    /// (new ingests get them automatically). Additive — inserts dated events; it
    /// never deletes.
    private func runMilestoneBackfill() async {
        milestoneRunning = true
        milestoneStatus = String(localized: "Scanning documents for filed / hearing / objection / grant milestones…", bundle: L10n.bundle)
        defer { milestoneRunning = false }
        let n = await appState.backfillLegalMilestones()
        milestoneStatus = n > 0
            ? "✓ Added \(n) milestone event(s). Open Timeline or ask about the matter to see the full story."  // l10n-exempt: developer maintenance tool (Advanced ▸ Diagnostics)
            : "No legal/patent milestones found in the current documents."
    }

    /// Re-ingest legacy .doc/.xls files that failed before the real OLE2 parsers
    /// landed. Idempotent + per-document atomic.
    private func runLegacyRecovery() async {
        legacyRecoveryRunning = true
        legacyRecoveryStatus = String(localized: "Re-ingesting legacy .doc / .xls files that failed before…", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
        defer { legacyRecoveryRunning = false }
        legacyRecoveryStatus = await appState.recoverLegacyDocuments()
    }

    /// Start fresh: erase all ingested data + force a full re-ingest.
    private func runWipeReingest() async {
        wipeReingestRunning = true
        wipeReingestStatus = String(localized: "Erasing all data, then re-ingesting every source folder…", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
        defer { wipeReingestRunning = false }
        wipeReingestStatus = await appState.wipeAndReingestEverything()
    }

    private func runFastEval() async {
        fastEvalRunning = true
        fastEvalStatus = String(localized: "Booting isolated AppState + running 4 questions…", bundle: L10n.bundle)
        defer { fastEvalRunning = false }
        do {
            let result = try await Gate1Baseline.generateFast()
            fastEvalReportURL = result.reportURL
            let providerLine = result.reasoningProviderID.map {
                "Reasoning provider: \($0)"
            } ?? "Reasoning provider: none (heuristic floor)"
            fastEvalStatus = """
            ✓ Report written
            \(result.reportURL.path)
            \(providerLine)
            ingested fixtures: \(result.ingestedFixtureFiles) in \(String(format: "%.1f", result.ingestSeconds))s
            questions evaluated: \(result.questionCount) in \(String(format: "%.1f", result.querySeconds))s
            """
        } catch {
            fastEvalReportURL = nil
            fastEvalStatus = "✗ Failed: \(error)"
        }
    }

    private func runAllDiagnostics() async {
        allDiagnosticsRunning = true
        allDiagnosticsStatus = String(localized: "Running smoke + Fast Eval + Gate 3 Multi-hop… (~10–12 min)", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
        defer { allDiagnosticsRunning = false }
        do {
            let result = try await Gate1Baseline.generateAllDiagnostics()
            allDiagnosticsURL = result.summaryURL
            let smokeLine: String
            if let smoke = result.smoke {
                // "verified" rather than "passed": the count excludes checks
                // that could not run, which it silently included before.
                smokeLine = "Smoke: \(smoke.ok ? (smoke.fullyVerified ? "✓" : "⚠️") : "✗") "
                    + "\(smoke.assertionsPassed.count) verified, \(smoke.assertionsFailed.count) failed"
                    + (smoke.assertionsNotVerified.isEmpty ? "" : ", \(smoke.assertionsNotVerified.count) not verified")
            } else {
                smokeLine = "Smoke: ⚠️ \(result.smokeError ?? "no result")"
            }
            let fastLine = result.fastEval != nil ? "Fast Eval: ✓ \(result.fastEval!.questionCount)Q" : "Fast Eval: ⚠️ \(result.fastEvalError ?? "no result")"
            let gate3Line = result.gate3 != nil ? "Gate 3: ✓ \(result.gate3!.questionCount)Q" : "Gate 3: ⚠️ \(result.gate3Error ?? "no result")"
            allDiagnosticsStatus = """
            \(result.allPassed ? "✓ ALL PASSED" : "⚠️ PARTIAL/FAILED") · \(String(format: "%.1f", result.totalSeconds))s total
            \(smokeLine)
            \(fastLine)
            \(gate3Line)
            Unified summary: \(result.summaryURL.path)
            """
        } catch {
            allDiagnosticsURL = nil
            allDiagnosticsStatus = "✗ Orchestrator failed: \(error)"
        }
    }

    private func runInventory() async {
        inventoryRunning = true
        inventoryStatus = String(localized: "Reading every KO and dumping extracted facts…", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
        defer { inventoryRunning = false }
        do {
            let result = try await KnowledgeInventory.generate(appState)
            inventoryURL = result.reportURL
            inventoryStatus = """
            ✓ Inventory written
            \(result.reportURL.path)
            Files audited: \(result.filesAudited)
            Entities listed: \(result.totalEntities)
            Events listed: \(result.totalEvents)
            Bonds emitted from these KOs: \(result.totalBonds)
            """
        } catch {
            inventoryURL = nil
            inventoryStatus = "✗ Failed: \(error)"
        }
    }

    private func runFixedPointCheck() async {
        fixedPointRunning = true
        fixedPointStatus = String(localized: "Running every pass three times…", bundle: L10n.bundle)
        defer { fixedPointRunning = false }
        do {
            let result = try await FixedPointCheck.run(appState)
            fixedPointURL = result.reportURL
            fixedPointStatus = """
            \(result.summary)
            Result: \(result.reportURL.path)
            """
        } catch {
            fixedPointURL = nil
            fixedPointStatus = "✗ Could not run: \(error.localizedDescription)"
        }
    }

    private func runSelfScore() async {
        selfScoreRunning = true
        defer { selfScoreRunning = false }
        do {
            selfScoreCard = try await ArchiveSelfScore.run(appState)
        } catch {
            KalsmritikoshLog.app.error("Self-score failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func runAnswerHarness() async {
        answerHarnessRunning = true
        answerHarnessStatus = "Asking…"
        defer { answerHarnessRunning = false }
        do {
            let result = try await AnswerHarness.run(appState)
            answerHarnessURL = result.reportURL
            answerHarnessStatus = """
            \(result.summary)
            Results: \(result.reportURL.path)
            """
        } catch {
            answerHarnessURL = nil
            answerHarnessStatus = "✗ Could not run: \(error.localizedDescription)"
        }
    }

    private func runGoldenThread() async {
        goldenThreadRunning = true
        goldenThreadStatus = "Tracing…"
        defer { goldenThreadRunning = false }
        do {
            let match = goldenThreadMatch.trimmingCharacters(in: .whitespacesAndNewlines)
            let result = try await GoldenThread.trace(appState, matching: match.isEmpty ? nil : match)
            goldenThreadURL = result.reportURL
            goldenThreadStatus = """
            \(result.documentPath)
            \(result.summary)
            Trace: \(result.reportURL.path)
            """
        } catch {
            goldenThreadURL = nil
            // A failed trace is NOT a clean document — it means the trace could
            // not be run, which says nothing about the document either way.
            goldenThreadStatus = "✗ Could not trace: \(error.localizedDescription)"
        }
    }

    private func runHealthCheck() async {
        healthCheckRunning = true
        healthCheckStatus = String(localized: "Auditing live database…", bundle: L10n.bundle)
        defer { healthCheckRunning = false }
        do {
            let result = try await DataHealthCheck.run(appState)
            healthCheckURL = result.reportURL
            // NOT "Clean". This audit counts rows and reports gaps; it does not
            // check a single extracted value against its document, and it
            // cannot see files that were never added. "Clean" invited reading
            // the absence of detected problems as proof of correct ingestion —
            // the exact confusion the report's own "What this does NOT tell
            // you" section exists to prevent, and it should not be undone by
            // one reassuring word in the UI.
            let verdict = result.issuesFound == 0
                ? "✓ No problems found in what this checks — see the report's limits section for what it does not cover"
                : "⚠️ \(result.issuesFound) issue(s) flagged — see report"  // l10n-exempt: developer diagnostics (Check Data Health)
            healthCheckStatus = """
            \(verdict)
            \(result.summary)
            Report: \(result.reportURL.path)
            """
        } catch {
            healthCheckURL = nil
            healthCheckStatus = "✗ Failed: \(error)"
        }
    }

    private func rebuildSyntheticQuestions() async {
        rebuildSynthQRunning = true
        rebuildSynthQStatus = String(localized: "Generating synthetic questions for existing chunks…", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
        defer { rebuildSynthQRunning = false }
        guard let objects = appState.objects,
              let chunks = appState.chunks,
              let synthRepo = appState.syntheticQuestions else {
            rebuildSynthQStatus = "✗ AppState not booted — cannot reach repositories."
            return
        }
        let started = Date()
        let backfill = SyntheticQuestionsBackfill(
            knowledgeObjects: objects,
            chunks: chunks,
            syntheticQuestions: synthRepo
        )
        let stats = await backfill.run()
        let elapsed = Date().timeIntervalSince(started)
        let total = (try? await synthRepo.count()) ?? 0
        rebuildSynthQStatus = """
        ✓ Rebuild complete in \(String(format: "%.1f", elapsed))s
        KOs scanned: \(stats.knowledgeObjects)
        Questions written: \(stats.questionsWritten)
        Skipped (already had questions or no chunks): \(stats.skipped)
        Failed: \(stats.failed)
        Total synthetic questions in ledger now: \(total)
        """
    }

    private func rebuildBonds() async {
        rebuildBondsRunning = true
        rebuildBondsStatus = String(localized: "Walking knowledge_objects + writing bonds…", bundle: L10n.bundle)
        defer { rebuildBondsRunning = false }
        guard let objects = appState.objects,
              let entities = appState.entities,
              let events = appState.events,
              let factBonds = appState.factBonds else {
            rebuildBondsStatus = "✗ AppState not booted — cannot reach repositories."
            return
        }
        let started = Date()
        let constructor = BondConstructor(repository: factBonds)
        let backfill = BondBackfill(
            knowledgeObjects: objects,
            entities: entities,
            events: events,
            constructor: constructor
        )
        let stats = await backfill.run()
        let elapsed = Date().timeIntervalSince(started)
        let total = (try? await factBonds.count()) ?? 0
        rebuildBondsStatus = """
        ✓ Rebuild complete in \(String(format: "%.1f", elapsed))s
        KOs scanned: \(stats.knowledgeObjects)
        Bonds written / upserted: \(stats.bondsWritten)
        Skipped (no entities or events): \(stats.skipped)
        Failed: \(stats.failed)
        Total bonds in ledger now: \(total)
        """
    }

    private func runGate3Multihop() async {
        gate3Running = true
        gate3Status = String(localized: "Booting isolated AppState + running M1..M4…", bundle: L10n.bundle)
        defer { gate3Running = false }
        do {
            let result = try await Gate1Baseline.generateGate3Multihop()
            gate3ReportURL = result.reportURL
            let providerLine = result.reasoningProviderID.map {
                "Reasoning provider: \($0)"
            } ?? "Reasoning provider: none (heuristic floor)"
            gate3Status = """
            ✓ Report written
            \(result.reportURL.path)
            \(providerLine)
            ingested fixtures: \(result.ingestedFixtureFiles) in \(String(format: "%.1f", result.ingestSeconds))s
            questions evaluated: \(result.questionCount) in \(String(format: "%.1f", result.querySeconds))s
            """
        } catch {
            gate3ReportURL = nil
            gate3Status = "✗ Failed: \(error)"
        }
    }

    private func runSmokeTest() async {
        smokeRunning = true
        smokeStatus = String(localized: "Booting isolated AppState + ingesting fixture…", bundle: L10n.bundle)  // jargon-ok: developer diagnostics
        smokeFailures = []
        defer { smokeRunning = false }
        do {
            let result = try await runProjectDeltaSmokeTest()
            smokeFailures = result.assertionsFailed
            smokeStatus = """
            \(result.ok ? (result.fullyVerified ? "✓ PASSED" : "⚠️ PASSED with gaps") : "✗ FAILED") — \(result.assertionsPassed.count) verified, \(result.assertionsFailed.count) failures, \(result.assertionsNotVerified.count) not verified
            ingested: \(result.ingested) files · entities: \(result.entityCount) · events: \(result.eventCount) · memory: \(result.memoryObjectCount)
            answer refused: \(result.answer.refused) · citations: \(result.answer.citations.count) · confidence: \(String(format: "%.2f", result.answer.confidence.value))
            """
        } catch {
            smokeStatus = "✗ Threw: \(error)"
        }
    }

    private func runBaseline() async {
        baselineRunning = true
        baselineStatus = String(localized: "Booting isolated AppState…", bundle: L10n.bundle)
        defer { baselineRunning = false }
        do {
            let result = try await Gate1Baseline.generate()
            baselineReportURL = result.reportURL
            let probeLine = result.retrievalProbeURL.map { "L1 retrieval probe: \($0.path)" } ?? "L1 retrieval probe: (not written)"
            let coverageLine = result.coverageProbeURL.map { "Ingest coverage: \($0.path)" } ?? "Ingest coverage: (not written)"  // jargon-ok: developer diagnostics
            let reasoningLine = result.reasoningProviderID.map {
                "Reasoning provider: \($0) (LLM-on baseline)"  // jargon-ok: developer diagnostics
            } ?? "Reasoning provider: none (HEURISTIC FLOOR baseline)"
            baselineStatus = """
            ✓ Report written
            \(result.reportURL.path)
            \(reasoningLine)
            ingested fixtures: \(result.ingestedFixtureFiles) in \(String(format: "%.1f", result.ingestSeconds))s
            questions evaluated: \(result.questionCount) in \(String(format: "%.1f", result.querySeconds))s
            \(coverageLine)
            \(probeLine)
            """
        } catch {
            baselineReportURL = nil
            baselineStatus = "✗ Failed: \(error)"
        }
    }

    /// Phase L — App Store readiness. The chat + browser loaders
    /// read SQLite files that, on a non-sandboxed install, live in
    /// other apps' containers (`~/Library/Messages/chat.db`,
    /// `~/Library/Safari/History.db`, browser profile dirs).
    ///
    /// **App Store builds**: the sandbox blocks direct reads of
    /// those paths regardless of the flag. The user has to manually
    /// export / copy the file to a folder they've already granted
    /// the app access to (via the "Add folder" picker in Sources).
    ///
    /// **Developer ID / outside-the-store builds**: same flag, same
    /// UI — but the user can also point the picker at the real
    /// container path after granting Full Disk Access in System
    /// Settings.
    ///
    /// All three flags default OFF (except plain-text chat exports,
    /// which default ON because they're file-system-only and pose no
    /// other-app-data risk).
    private var optionalIngestSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Optional reading").font(.title3.bold())
            Text("These loaders read external chat + browser data that requires explicit user authorization. Off by default. **App Store**: the sandbox enforces this regardless of toggle.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 4)
            Toggle("Read text in images and scans", isOn: Binding(
                get: { FeatureFlags.shared.ocrDuringIngest },
                set: { FeatureFlags.shared.ocrDuringIngest = $0 }
            ))
            Text("Reads text out of images and scanned pages. This is the **slowest part of reading documents** — Apple Vision processes one image at a time, so archives with many images (e.g. email attachments) take much longer. Turn OFF for much faster reading when you don't need to search text inside images. Applies to files read from now on.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 4)
            Toggle("Managed evidence copies (keep originals reopenable)", isOn: Binding(
                get: { FeatureFlags.shared.managedEvidenceMode },
                set: { FeatureFlags.shared.managedEvidenceMode = $0 }
            ))
            Text("Default ON: Investigations Made Easy keeps a private copy of each file it reads, so a citation always opens the exact version it cites — even after the file is moved, edited or replaced. The copies are encrypted with a key derived from your library key and kept beside the library on this Mac. They take about as much disk space as the files themselves (identical files are stored once). Turn OFF to keep only a link, a fingerprint and the extracted text: a moved or changed file may then no longer open as cited. Applies to files read from now on; existing copies stay until erased. “Stop and forget” on a folder in Sources removes the copies of its files that no other source or case uses.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(vaultBytes.map { "Kept copies use \(ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)) on this Mac." } ?? "Measuring the space kept copies use…")
                .font(.caption).foregroundStyle(.secondary)
                .task { vaultBytes = await appState.evidenceVault?.totalBytes() ?? 0 }
            Divider().padding(.vertical, 4)
            // E-mail and attachments (2026-12-21): the S/MIME keys encrypted e-mail is opened with, and their import.
            SMIMEKeysSection()
            Divider().padding(.vertical, 4)
            // Mac-only sources: both read a file from the Mac's own Library (Messages, a browser profile).
            #if os(macOS)
            Toggle("iMessage (chat.db)", isOn: Binding(
                get: { FeatureFlags.shared.iMessageLoaderEnabled },
                set: { FeatureFlags.shared.iMessageLoaderEnabled = $0 }
            ))
            Text("Reads ~/Library/Messages/chat.db when it appears in a watched folder. Requires Full Disk Access for the original path; in the App Store build, copy chat.db to an Investigations Made Easy-watched folder first. Takes effect on next app launch.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 4)
            Toggle("Browser history (Safari, Chrome, Brave, Edge, Arc)", isOn: Binding(
                get: { FeatureFlags.shared.browserHistoryLoaderEnabled },
                set: { FeatureFlags.shared.browserHistoryLoaderEnabled = $0 }
            ))
            Text("Reads Safari History.db or Chromium History when copied into a watched folder. Both browsers lock the file while running — Investigations Made Easy reads a copy. Takes effect on next app launch.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 4)
            #endif
            Toggle("Chat exports (WhatsApp, Signal, Slack TXT)", isOn: Binding(
                get: { FeatureFlags.shared.chatExportLoaderEnabled },
                set: { FeatureFlags.shared.chatExportLoaderEnabled = $0 }
            ))
            Text("Plain-text exports — no system access required. Recognized by filename prefix (WhatsApp Chat …, _chat …, signal-…, slack-export…). Default on. Takes effect on next app launch.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Background maintenance controls. Idle-driven summarization /
    /// distillation runs only while the Mac is idle; the user chooses
    /// how it behaves (Off / Ask first / Automatic+notify / silent) and
    /// how long the machine must be idle first.
    @State private var maintenanceMode: MaintenanceMode = FeatureFlags.shared.maintenanceMode
    @State private var maintenanceIdleMinutes: Int = FeatureFlags.shared.maintenanceIdleMinutes
    /// Status line for the on-demand "Distill memory now" button.
    @State private var distillStatus: String?
    /// "Delete all my data" confirmation + status.
    @State private var confirmDeleteAll = false
    @State private var deleteAllStatus: String?
    @State private var backupStatus: String?
    /// Deep dive batch 5 — the latest erasure's backups-made-before choice, read from the register beside the ledger.
    @State private var erasureBackups: AppState.PendingErasureBackups?
    @State private var showCompanionExport = false
    @State private var backingUp = false
    @State private var cleanupStatus: String?
    @State private var cleaningUp = false
    @State private var topicsStatus: String?
    @State private var buildingTopics = false
    /// Which everyday Settings categories are expanded. Empty = all collapsed,
    /// so Settings shows a minimal list of category headers by default.
    @State private var openSettingsGroups: Set<String> = []
    // Module toggles read/write UserDefaults through KnowledgeModuleFlags, which
    // SwiftUI does not observe. Bumping this token in each setter forces the
    // modules section to recompute so the switch reflects its new state.
    @State private var moduleFlagsVersion = 0
    // I-7 — accuracy on your archive.
    @State private var selfScoreRunning = false
    @State private var scaleRunSummary: String?
    @State private var selfScoreCard: ArchiveScorecard?
    // True while a regime change is rebuilding the topic layer in the background.
    @State private var regimeRebuildRunning = false

    /// Ledger-first LLM budget. Kalsmritikosh is a ledger-based
    /// historical AI, not a RAG chatbot — it spends its LLM budget on
    /// durable ledger objects, not on generating data for every chunk.
    /// These toggles control the expensive optional enrichment passes;
    /// all default OFF so ingest is fast and the app is usable while the
    /// ledger fills.
    /// Master architecture selector — the three systems we're comparing.
    /// Switching presets the whole enrichment pipeline; the RAG + expert
    /// + ledger answer stack is identical across modes.
    private var systemModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "bolt")
                    .foregroundStyle(Theme.brand)
                Text("Engine").font(.title3.bold())
            }
            Text("This build runs a single pipeline: the minimum-AI, ledger-first engine. Ingestion uses no generative AI — rules, semantic indexing and a full-text index only. The model is used only at question time, to explain the evidence it retrieves.")  // jargon-ok: the reading mode, named
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Label("Ledger event-driven · minimum AI", systemImage: "checkmark.seal.fill")  // jargon-ok: the reading mode, named
                .font(.callout.weight(.medium))
                .foregroundStyle(Theme.brand)

            Label("Ingest: AI off · Semantic index on · Full-text on · Ledger on",  // jargon-ok: the reading mode, named
                  systemImage: "gauge.with.dots.needle.33percent")
                .font(.caption2).foregroundStyle(.secondary)

            Button("File-type reading guide") { showIngestGuide = true }
                .font(.caption)
                .buttonStyle(.borderless)

            Divider().padding(.vertical, 4)

            // Track B (owner 2026-12-06): compatibility switches folded away; they work as before when opened.
            DisclosureGroup("Older behaviour (for compatibility)") {
            Toggle(isOn: $preferClassicSurfaces) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Prefer classic surfaces").font(.callout.weight(.medium))
                    Text("Use the previous fixed Analyze launchers instead of the newer catalog-driven studio launchers. Both surfaces stay available; this only changes which the profession hub offers by default.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)

            Toggle(isOn: $classicConformance) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Classic conformance mode (disables enforcement)").font(.callout.weight(.medium))
                    Text("Restores the previous behavior IN FULL: the legacy checklist readout, AND findings approval is no longer blocked by the per-rule conformance gate, AND assessments are not recorded or sealed. Deliverables produced in classic mode carry no conformance certificate. Switching back to strict never deletes recorded assessments.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            }
            .font(.callout)

            Toggle(isOn: $customProtocolStudio) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Custom protocol studio").font(.callout.weight(.medium))
                    Text("Author your organization's own constitution on the Compliance Board: AI drafts from your SOP text, you structure and test every rule, then sign it as an offline pack. On by default; the built-in doctrines still govern until you sign and register a pack of your own.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
        }
        .sheet(isPresented: $showIngestGuide) { IngestGuideView() }
    }


    /// Collapsible wrapper so each Settings category is hidden behind a click —
    /// Settings opens as a short list of headers, expand only what you need.
    /// D-10: every group carries a SettingsAnchor (palette-coverage.sh fails
    /// CI if one is missing) so ⌘K can expand, scroll to, and flash it.
    /// Modules — one on/off switch per knowledge-synthesis / answer-quality
    /// capability, grouped and described. Each reads/writes its own persisted
    /// flag via KnowledgeModuleFlags, so a capability can be tracked and toggled
    /// in isolation. Only implemented modules are shown.
    @ViewBuilder
    private var modulesSection: some View {
        let groups = Dictionary(grouping: KnowledgeModule.allCases.filter(\.offered), by: \.group)   // AI-42: switched-off modules not offered
        // Reading the token here ties this view's identity to it, so a setter
        // bump re-evaluates the body and every toggle re-reads its flag.
        let _ = moduleFlagsVersion
        VStack(alignment: .leading, spacing: 16) {
            // 3D kit stage 7 (2026-12-16): the 3D map is on for the release; this person may turn it off on this Mac.
            Map3DSettingToggle()
            // The SINGLE AI posture control (owner request 2026-09-21) — supersedes
            // the old "Fully private" privacy toggle + guided/unconstrained picker.
            // One choice, three options, with a full explanation of each. Changing it
            // re-evaluates every module's availability below (the token bump).
            let regime = FeatureFlags.aiRegimeValue()
            VStack(alignment: .leading, spacing: 6) {
                Text("Answers").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Toggle("Use AI to write answers", isOn: Binding(
                    get: { EvidenceOnlyRelease.aiEnabled },
                    set: { EvidenceOnlyRelease.aiEnabled = $0; moduleFlagsVersion &+= 1 }
                ))
                Text(EvidenceOnlyRelease.aiEnabled
                     ? "AI may write answers from your evidence: with an AI plan (AI Included, AI Pro or Highest Precision) or your own Anthropic key under Online mode, a case's documents are read by the AI once you allow that case (asked once per case); questions in an allowed case are then sent without a further prompt. Apple's on-device model can be chosen below."
                     : "Off — evidence only. Every answer is a value or passage your documents state, with its source, or an honest \u{201C}the documents don't say\u{201D}. No AI model is used.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if EvidenceOnlyRelease.aiEnabled {
            VStack(alignment: .leading, spacing: 6) {
                Text("AI").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Picker("AI", selection: Binding(
                    get: { FeatureFlags.aiRegimeValue() },
                    set: { newRegime in
                        FeatureFlags.setAIRegime(newRegime)
                        moduleFlagsVersion &+= 1
                        // The existing topic layer was built under the PREVIOUS
                        // regime (e.g. raw spines under Fully-private). Rebuild it
                        // now so switching to AI takes effect immediately instead
                        // of silently waiting for the next ingest. Skipped mid-
                        // ingest (that rebuilds at completion); a no-op with no facts.
                        if !appState.isBulkIngestActive {
                            regimeRebuildRunning = true
                            Task {
                                await appState.autoBuildTopicsAfterIngest()
                                await MainActor.run { regimeRebuildRunning = false }
                            }
                        }
                    }
                )) {
                    ForEach(AIRegime.offered) { Text($0.label).tag($0) }   // AI-42: "AI · free" not offered
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(regime.summary)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if regimeRebuildRunning {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("Rebuilding topics for the new AI setting…")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            }
            Divider()
            DisclosureGroup(isExpanded: $showEngineComponents) {
                VStack(alignment: .leading, spacing: 16) {
                Text("Turn individual capabilities on or off. Modules that need AI or another module are greyed with the reason when unavailable. Changes to how documents are read take effect on the next idle pass or the next documents read; changes to how answers are found apply to your next question.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(groups.keys.sorted(), id: \.self) { groupName in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(groupName).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach((groups[groupName] ?? []).sorted { $0.title < $1.title }) { module in
                            let reason = KnowledgeModuleFlags.disabledReason(module)
                            Toggle(isOn: Binding(
                                get: { KnowledgeModuleFlags.isEnabled(module) },
                                set: {
                                    KnowledgeModuleFlags.setEnabled(module, $0)
                                    moduleFlagsVersion &+= 1
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(module.title)
                                    Text(module.detail)
                                        .font(.caption).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let reason {
                                        Label(reason, systemImage: "lock.fill")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.orange)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .disabled(reason != nil)
                        }
                    }
                }
                }
                .padding(.top, 6)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show engine components").font(.subheadline.weight(.semibold))
                    Text("For troubleshooting with support. The app does not need you to change these to run a case; coverage, citation checks and other safeguards stay enforced whatever is set here.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
            productModulesSection
        }
    }

    /// O-3 — Private (default) or Online (the user's own cloud AI key). The
    /// choice is kept even when this build cannot go online, and takes effect
    /// once the network helper is bundled.
    @ViewBuilder
    private var connectivitySection: some View {
        let _ = moduleFlagsVersion
        VStack(alignment: .leading, spacing: 6) {
            Text("Connection").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Picker("Connection", selection: Binding(
                get: { ConnectivityMode.stored },
                set: { ConnectivityMode.set($0); moduleFlagsVersion &+= 1 }
            )) {
                ForEach(ConnectivityMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(ConnectivityMode.stored.summary)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            // W0-C — the offline claim, read from this app's own signature.
            Label(NoNetworkAttestation.verdict().summary, systemImage: "lock.shield")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if ConnectivityMode.stored == .online && !ConnectivityMode.onlineAvailableInThisBuild {
                Label("Online mode is not available in this build, so the app stays Private. Your choice is kept.",
                      systemImage: "lock.fill")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// W0-M — product modules as a small capability catalog (owner decision 2026-11-06, scope §9.6):
    /// the core workflow first, then each optional family with the investigative task it supports,
    /// then retired features (kept so earlier work stays reachable). Diagnostics live under Advanced;
    /// deferred modules (team review) are not listed.
    @ViewBuilder
    private var productModulesSection: some View {
        let _ = moduleFlagsVersion
        let built = ProductModule.allCases.filter { $0.implemented && $0.offeredOnThisDevice }
        let families: [CapabilityFamily] = [.core, .professional, .analysis, .media, .connections, .ai, .presentation]
        VStack(alignment: .leading, spacing: 10) {
            Text("Features").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            // Owner instruction 2026-11-15: every built feature is on; the few that stay off say why (docs/FEATURE_SWITCHES.md).
            Text("Every feature is on except a few that send or copy your data out of the app, read other apps' data, lock the app, connect to DEVONthink or were retired — each of those says why it is off. The core workflow — bring records in, search them exactly, review, track what is open and export a cited report — works with every optional tool off; turning one off hides it and keeps everything it made.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            // Unified path ARCH-12 (owner 2026-11-22) — not tested yet: the machine-readable feature list.
            Button("Copy the feature inventory") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(CapabilityInventoryDocument.render(), forType: .string)
            }
            .controlSize(.small)
            .help("Copies every feature, its plan and whether it is on, as a JSON list (no documents, no personal data).")
            ForEach(families, id: \.self) { family in
                let members = built.filter { $0.family == family }.sorted { $0.title < $1.title }
                if !members.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(family.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(family.task).font(.caption2).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if family == .connections {
                            Button("Use on its own: turn on the organising tools") {
                                ModulePreset.applyStandalone(); moduleFlagsVersion &+= 1
                            }
                            .controlSize(.small)
                            .help("For using Investigations Made Easy without DEVONthink: switches on tags, highlights, rules, capture and the other organising tools. Spotlight and folder sync stay as they are; you can turn any of them off again.")
                        }
                        ForEach(members) { module in moduleToggle(module) }
                    }
                }
            }
            let retired = built.filter { $0.family == .retired }.sorted { $0.title < $1.title }
            if !retired.isEmpty {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(CapabilityFamily.retired.task).font(.caption2).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(retired) { module in moduleToggle(module) }
                        if ProductModuleFlags.isEnabled(.contentCreatorPersona) {
                            Button("Open saved publish packages") {
                                NotificationCenter.default.post(name: .kalsmritikoshPaletteEntry, object: "go.\(Destination.ccStudio.rawValue)")
                            }
                            .controlSize(.small)
                        }
                        if ProductModuleFlags.isEnabled(.studioOutputs) {
                            Button("Open briefings, FAQs and mind maps") { showRetiredStudio = true }
                                .controlSize(.small)
                                .sheet(isPresented: $showRetiredStudio) { StudioOutputsView().environment(appState) }
                        }
                    }
                    .padding(.top, 4)
                } label: {
                    Text(CapabilityFamily.retired.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            let coming = ProductModule.allCases.count - built.count
            if coming > 0 {
                Text("\(coming) more features are planned and will appear here as they are built.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    /// One product-module switch, with what it does, what stays when it is off, and why it is greyed.
    @ViewBuilder
    private func moduleToggle(_ module: ProductModule) -> some View {
        let reason = ProductModuleFlags.disabledReason(module)
        Toggle(isOn: Binding(
            get: { ProductModuleFlags.isEnabled(module) },
            set: {
                ProductModuleFlags.setEnabled(module, $0); moduleFlagsVersion &+= 1
                // W3-7 — adding or removing Spotlight entries follows the switch at once.
                if module == .spotlightIndex { Task { await appState.syncSpotlight() } }
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(module.title)
                if !ProductModuleFlags.isEnabled(module), let off = ProductModule.offByDefault[module] {
                    Text("Off until you turn it on. \(PlatformWording.device(off.why))")
                        .font(.caption2).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(module.detail)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Off: \(PlatformWording.device(module.spec.whenOff))")
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                if let reason {
                    Label(reason, systemImage: "lock.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .disabled(reason != nil)
    }

    @ViewBuilder
    private func settingsGroup<Content: View>(_ title: String, _ icon: String, anchor: SettingsAnchor, @ViewBuilder _ content: @escaping () -> Content) -> some View {
        DisclosureGroup(isExpanded: Binding(
            get: { openSettingsGroups.contains(title) },
            set: { open in
                if open { openSettingsGroups.insert(title) } else { openSettingsGroups.remove(title) }
            }
        )) {
            content().padding(.top, 6).padding(.leading, 2)
        } label: {
            // GUI walk 2026-12-08: the group headers reached macOS's accessibility as unnamed elements — VoiceOver could
            // not say "Online" or "Privacy". Named, and identified for the automatic GUI walk.
            Label(title, systemImage: icon).font(.headline)
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isHeader)
        }
        .accessibilityIdentifier("settings.group.\(anchor)")
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.brand.opacity(flashedAnchor == anchor ? 0.18 : 0))
        )
        .padding(.horizontal, -6)
        .id(anchor)
    }

    /// D-10 — expand the anchored group, scroll it to the top, and flash it
    /// twice so the eye lands on the right place; then clear the request so
    /// the same anchor can fire again later.
    private func reveal(_ a: SettingsAnchor, proxy: ScrollViewProxy) {
        openSettingsGroups.insert(groupTitle(for: a))
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))   // let the group expand first
            withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(a, anchor: .top) }
            for _ in 0..<2 {
                withAnimation(.easeIn(duration: 0.18)) { flashedAnchor = a }
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(.easeOut(duration: 0.18)) { flashedAnchor = nil }
                try? await Task.sleep(for: .milliseconds(200))
            }
            anchor = nil
        }
    }

    private func groupTitle(for a: SettingsAnchor) -> String {
        switch a {
        case .localModelSetup:       return "Local model setup"
        case .answeringModes:        return "Answering & modes"
        case .online:                return "Online"
        case .yourWork:              return "Your work"
        case .modules:               return "Modules"
        case .privacy:               return "Privacy"
        case .backgroundMaintenance: return "Background maintenance"
        case .ingestOptions:         return "Document reading"
        case .subscription:          return "Subscription"
        case .yourData:              return "Your data"
        case .retention:             return "Retention"
        case .helpFeedback:          return "Help & feedback"
        case .legalPrivacy:          return "Legal & privacy"
        }
    }

    /// Back up / restore — a SAFE, read-only copy of the extracted ledger to a
    /// folder the user picks. It never touches originals and never overwrites the
    /// live database; restore is verified against the manifest (an incomplete
    /// backup is refused, not partially restored) via BackupService.
    private var backupSubsection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "externaldrive.badge.timemachine").foregroundStyle(Theme.brand)
                Text("Back up your knowledge base").font(.title3.bold())
            }
            Text("Save a copy of everything the app has read and recorded (your library) to a folder you choose — e.g. an external drive. Your original documents stay where they are. A manifest records each file's size and SHA-256, so a restore can be verified and an incomplete backup is refused.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            PlatformButtonRow(spacing: 12) {
                Button {
                    backUpNow()
                } label: {
                    if backingUp {
                        Label("Backing up…", systemImage: "hourglass")
                    } else {
                        Label("Back up now…", systemImage: "externaldrive.badge.plus")
                    }
                }
                .disabled(backingUp)
                Button {
                    backUpEverything()
                } label: {
                    Label("Back up everything…", systemImage: "externaldrive.fill.badge.plus")
                }
                .disabled(backingUp)
                .help("The library and a copy of every original file it can read, so the whole archive can be restored on another Mac.")
                Button {
                    inspectBackup()
                } label: {
                    Label("Check a backup…", systemImage: "checkmark.seal")
                }
                Button {
                    restoreFromBackup()
                } label: {
                    Label("Restore from a backup…", systemImage: "arrow.counterclockwise.circle")
                }
                .disabled(backingUp)
                .help("Replace this library with a verified backup. The app quits and restores it when it opens again; the current library is kept in a “Before restore” folder.")
                #if os(macOS)
                MoveToNewMacButton()   // a guide to the Mac's own migration
                #endif
                // The snapshot for the iPhone/iPad viewer is made on the Mac; the universal app on iPhone/iPad opens the
                // library itself (in a narrow column its two buttons were squeezed to 32 pt, 2026-12-27).
                #if os(macOS)
                // W4-6 — signed read-only snapshot for the iPhone/iPad viewer (shown to everyone since 2026-11-15). iOS gap C03:
                // the export sheet asks first what travels — one case for a recipient, or the whole library for your own devices.
                HStack {
                    Button {
                        showCompanionExport = true
                    } label: {
                        Label("Export signed snapshot…", systemImage: "ipad.and.iphone")
                    }
                    .disabled(backingUp)
                    .sheet(isPresented: $showCompanionExport) {
                        CompanionExportSheet(onExport: { scope, originals in
                            showCompanionExport = false
                            exportSnapshot(scope, includeOriginals: originals)
                        }, onCancel: { showCompanionExport = false })
                        .environment(appState)
                    }
                    Button {
                        checkSnapshot()
                    } label: {
                        Label("Check a snapshot…", systemImage: "checkmark.shield")
                    }
                }
                #endif
                if let s = backupStatus {
                    Text(s).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let note = appState.restoreNotice {
                Label(note, systemImage: "arrow.counterclockwise.circle").font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            erasureBackupsRow
            PracticeRestoreRow()   // ALCOA ALC-16 — monthly and on-demand practice restore, its result kept
        }
        .onAppear { erasureBackups = appState.pendingErasureBackups() }
    }

    /// Deep dive batch 5 — the erasure receipt's "Delete backups made before this erasure", reachable after a relaunch or a
    /// tab switch (it lived only on the screen that erased).
    @ViewBuilder private var erasureBackupsRow: some View {
        if let pending = erasureBackups {
            if let problem = pending.problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !pending.backups.isEmpty {
                Text("Backups this Mac made before the latest erasure (\(BackupLog.stamp(pending.erasedAt))) still hold what was erased: \(pending.backups.map(BackupLog.line).joined(separator: "; ")).")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ErasureBackupsChoice(pending: pending)
            }
        }
    }

    /// Brief §11 — choose a backup, verify it, confirm, and quit; the next launch restores it before
    /// the ledger opens (a live ledger is never replaced).
    private func restoreFromBackup() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.prompt = "Restore This Backup"
        panel.message = String(localized: "Choose a backup folder made by “Back up now…” or “Back up everything…”.", bundle: L10n.bundle)
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        let scoped = dir.startAccessingSecurityScopedResource()
        defer { if scoped { dir.stopAccessingSecurityScopedResource() } }
        if let problem = PendingRestore.schedule(backupFolder: dir) { backupStatus = problem; return }
        #if canImport(AppKit)
        let alert = NSAlert()
        alert.messageText = "Restore “\(dir.lastPathComponent)”?"
        alert.informativeText = "Investigations Made Easy will quit. When you open it again, it replaces this library with the backup (checked file by file), and keeps the current library in a “Before restore” folder beside it. If anything fails, the current library is left as it is."
        alert.addButton(withTitle: "Quit and Restore")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { PendingRestore.cancel(); return }
        NSApp.terminate(nil)
        #else
        // iOS: an app may not quit itself, so the person closes it; the scheduled restore runs at the next launch as on the Mac.
        let alert = NSAlert()
        alert.messageText = "Restore “\(dir.lastPathComponent)”?"
        alert.informativeText = "Close Investigations Made Easy (swipe it away in the app switcher) and open it again. It then replaces this library with the backup (checked file by file), and keeps the current library in a “Before restore” folder beside it. If anything fails, the current library is left as it is."
        alert.addButton(withTitle: "Restore When Reopened")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { PendingRestore.cancel(); return }
        backupStatus = String(localized: "Restore scheduled: close the app and open it again to restore “\(dir.lastPathComponent)”.", bundle: L10n.bundle)
        #endif
    }

    /// Copy the live database (+ its -wal/-shm sidecars, if present) into a
    /// timestamped backup folder the user selects. Read-only w.r.t. the app's
    /// own data; failures are surfaced, never swallowed.
    /// Brief §11 — a complete backup: the ledger snapshot plus every readable original, with the map
    /// that relinks them on restore. Originals that cannot be read are listed in the backup, not hidden.
    private func backUpEverything() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.prompt = "Back Up Here"
        panel.message = String(localized: "Choose a folder for a complete backup: the library and a copy of every original file.", bundle: L10n.bundle)
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        backingUp = true; backupStatus = nil
        Task {
            let stamp = Int(Date().timeIntervalSince1970)
            let dest = dir.appendingPathComponent("Investigations Made Easy-Complete-Backup-\(stamp)")
            // Review R5: every open studio's pending writes land in the ledger first; a change that
            // failed to save would be missing from the backup, so the backup waits for it.
            guard await StudioStorage.flushAll() else {
                await MainActor.run {
                    backingUp = false
                    backupStatus = String(localized: "Backup not made: a studio change has not been saved yet. Choose Retry in that studio, then back up again.", bundle: L10n.bundle)
                }
                return
            }
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kalsmritikosh-cbackup-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: scratch) }
            var opened: [URL] = []
            defer { for u in opened { appState.bookmarks.stopAccessing(u) } }
            do {
                guard let database = appState.database else { throw BackupService.BackupError.notADatabaseBackup }
                try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
                let snapshot = scratch.appendingPathComponent(DatabaseLocations.defaultDatabaseURL.lastPathComponent)
                // Deep dive 2 (#10) — the backup's time is taken BEFORE its snapshot: an erasure made while it is written is
                // then counted as after it (the receipt names this backup as still holding what was erased).
                let backupStartedAt = Date().timeIntervalSince1970
                try await database.backupSnapshot(to: snapshot)
                for root in appState.bookmarks.roots { if let u = try? appState.bookmarks.resolve(root) { opened.append(u) } }
                var originals: [(fileID: UUID, url: URL)] = [], missing: [String] = []
                var hashes: [UUID: String] = [:]
                for r in try await database.query("SELECT id, url, content_hash FROM files;", []) {
                    guard let id = r.uuid(0), let url = r.string(1).flatMap(URL.init(string:)) else { continue }
                    if let h = r.string(2) { hashes[id] = h }
                    if FileManager.default.isReadableFile(atPath: url.path) { originals.append((id, url)) } else { missing.append(url.path) }
                }
                // S11 (RECOVERY-01/02/07) — the stores beside the ledger, originals reconciled with their recorded hashes, signed.
                let manifest = try BackupService().createCompleteBackup(
                    databaseSnapshot: snapshot, originals: originals, notIncluded: missing, destination: dest,
                    schemaVersion: SchemaMigrations.latestVersion, nowEpoch: backupStartedAt,
                    besideLedger: LedgerRelocation.bootURL().url.deletingLastPathComponent(), expectedHashes: hashes, signingKey: LedgerKeychain.load())
                let copied = manifest.entries.filter { $0.kind == .originalSource }.count
                // SEC-07 — listed, so a later erasure can name this backup as still holding what it erased.
                let unlisted = appState.recordBackup(folder: dest, kind: .complete, createdAt: manifest.createdAtEpoch)
                await MainActor.run {
                    backingUp = false
                    // Final brief §3.8: "complete" only when every original is in it.
                    let left = (try? BackupService.sourcesMap(in: dest).notIncluded.count) ?? missing.count
                    let short = (manifest.inventory ?? []).filter { !$0.included && !$0.byDesign }.map { "\($0.store): \($0.note)" }
                    let folderName = dest.lastPathComponent
                    var sentences: [String] = []
                    if manifest.coverage == .complete {
                        sentences.append(String(localized: "Complete backup “\(folderName)”: the library, all \(copied) original files, the evidence vault and the erasure register, each with its SHA-256, signed.", bundle: L10n.bundle, comment: "Settings ▸ Backups; the backup folder name and a count"))
                    } else {
                        sentences.append(String(localized: "Backup “\(folderName)” is NOT complete: the library and \(copied) original files.", bundle: L10n.bundle, comment: "Settings ▸ Backups; the backup folder name and a count"))
                        sentences.append(String(localized: "\(left) originals could not be read and are listed in the backup as not included — keep those files yourself.", bundle: L10n.bundle, comment: "Settings ▸ Backups; a count"))
                        if !short.isEmpty {
                            let shortList = short.joined(separator: " ")
                            sentences.append(String(localized: "Also: \(shortList)", bundle: L10n.bundle, comment: "Settings ▸ Backups; the stores not included, each with its note"))
                        }
                    }
                    sentences.append(String(localized: "AI permissions, keys and sign-ins are never in a backup (asked again after a restore).", bundle: L10n.bundle))
                    sentences.append(String(localized: "The library stays encrypted; keep the recovery key (Settings ▸ Data ▸ Encryption) separately.", bundle: L10n.bundle))
                    if let unlisted { sentences.append(unlisted) }
                    backupStatus = sentences.joined(separator: " ")
                }
            } catch {
                await MainActor.run { backingUp = false; backupStatus = String(localized: "Complete backup failed: \(error.localizedDescription)", bundle: L10n.bundle) }
            }
        }
    }

    private func backUpNow() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Back Up Here"
        panel.message = String(localized: "Choose a folder to save your Investigations Made Easy backup into.", bundle: L10n.bundle)
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        backingUp = true
        backupStatus = nil
        Task {
            let dbURL = DatabaseLocations.defaultDatabaseURL
            let stamp = Int(Date().timeIntervalSince1970)
            let dest = dir.appendingPathComponent("Investigations Made Easy-Backup-\(stamp)")
            // Review R5: every open studio's pending writes land in the ledger first; a change that
            // failed to save would be missing from the backup, so the backup waits for it.
            guard await StudioStorage.flushAll() else {
                await MainActor.run {
                    backingUp = false
                    backupStatus = String(localized: "Backup not made: a studio change has not been saved yet. Choose Retry in that studio, then back up again.", bundle: L10n.bundle)
                }
                return
            }
            // F18 — a CONSISTENT live snapshot via SQLite's Online Backup API, taken inside the
            // Database actor, instead of "checkpoint, then copy the files": nothing stopped writes
            // between those copies, so a busy ledger could be captured torn. The snapshot is one
            // self-contained, integrity-checked file (the log is folded in; no sidecars to carry).
            let scratch = FileManager.default.temporaryDirectory
                .appendingPathComponent("kalsmritikosh-backup-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: scratch) }
            do {
                guard let database = appState.database else { throw BackupService.BackupError.notADatabaseBackup }
                try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
                let snapshot = scratch.appendingPathComponent(dbURL.lastPathComponent)
                // Deep dive 2 (#10) — stamped before the snapshot (see the complete backup above).
                let backupStartedAt = Date().timeIntervalSince1970
                try await database.backupSnapshot(to: snapshot)
                let manifest = try BackupService().createBackup(
                    databaseURL: snapshot, originalURLs: [], destination: dest,
                    schemaVersion: SchemaMigrations.latestVersion,
                    nowEpoch: backupStartedAt, signingKey: LedgerKeychain.load())
                // SEC-07 — listed, so a later erasure can name this backup as still holding what it erased.
                let unlisted = appState.recordBackup(folder: dest, kind: .ledger, createdAt: manifest.createdAtEpoch)
                await MainActor.run {
                    backingUp = false
                    backupStatus = String(localized: "Backed up the library to “\(dest.lastPathComponent)” (a consistent, verified snapshot). Original files and the evidence vault are not included.", bundle: L10n.bundle)
                        + (unlisted.map { " " + $0 } ?? "")
                }
            } catch {
                await MainActor.run {
                    backingUp = false
                    backupStatus = String(localized: "Backup failed: \(error.localizedDescription)", bundle: L10n.bundle)
                }
            }
        }
    }

    /// W4-6 — write a signed snapshot folder (ledger + optional originals). iOS gap C03: `scope` was chosen in the export
    /// sheet (a case package for a recipient, or the personal archive).
    private func exportSnapshot(_ scope: CompanionExportScope, includeOriginals include: Bool) {
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.prompt = "Save Snapshot Here"
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        guard let passphrase = askSnapshotPassphrase() else { return }
        backingUp = true; backupStatus = nil
        Task {
            let scoped = dir.startAccessingSecurityScopedResource()
            defer { if scoped { dir.stopAccessingSecurityScopedResource() } }
            do {
                let summary = try await appState.exportCompanionPackage(to: dir, scope: scope, includeOriginals: include, passphrase: passphrase)
                backupStatus = summary
            } catch {
                backupStatus = String(localized: "Snapshot failed: \(error.localizedDescription)", bundle: L10n.bundle)
            }
            backingUp = false
        }
        #endif
    }

    #if canImport(AppKit)
    /// W2-7 — the passphrase that encrypts the snapshot's ledger copy (asked twice). nil = cancelled.
    private func askSnapshotPassphrase() -> String? {
        var note = ""
        while true {
            let alert = NSAlert()
            alert.messageText = "Set a passphrase for this snapshot"
            alert.informativeText = "The library in the snapshot is encrypted with this passphrase. The iPhone or iPad viewer asks for it. It is not stored anywhere — if it is forgotten, the snapshot cannot be opened."
                + (note.isEmpty ? "" : "\n\n" + note)
            let first = NSSecureTextField(frame: NSRect(x: 0, y: 30, width: 280, height: 24))
            first.placeholderString = "Passphrase (at least \(AppState.minimumSnapshotPassphrase) characters)"
            let second = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            second.placeholderString = "Repeat the passphrase"
            let box = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 56))
            box.addSubview(first); box.addSubview(second)
            alert.accessoryView = box
            alert.addButton(withTitle: "Export")
            alert.addButton(withTitle: "Cancel")
            alert.window.initialFirstResponder = first
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }
            if first.stringValue.count < AppState.minimumSnapshotPassphrase {
                note = String(localized: "The passphrase is too short.", bundle: L10n.bundle)
            } else if first.stringValue != second.stringValue {
                note = String(localized: "The two passphrases do not match.", bundle: L10n.bundle)
            } else {
                return first.stringValue
            }
        }
    }
    #endif

    /// W4-6 — verify a snapshot's signature and every file against its manifest.
    private func checkSnapshot() {
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = "Check Snapshot"
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        switch CompanionSnapshot.verify(folder: dir) {
        case .valid(let fp, let store, let files):
            backupStatus = String(localized: "Snapshot OK — signed by key \(fp) (\(store)); all \(files) files match.", bundle: L10n.bundle)
        case .unsigned: backupStatus = String(localized: "This snapshot is not signed.", bundle: L10n.bundle)
        case .badSignature: backupStatus = String(localized: "Signature check FAILED — the snapshot was changed or signed by a different key.", bundle: L10n.bundle)
        case .damaged(let why): backupStatus = String(localized: "Snapshot damaged — \(why).", bundle: L10n.bundle)
        }
        #endif
    }

    /// Validate a chosen backup folder against its manifest WITHOUT copying — the
    /// honest pre-restore check (present/missing files, schema version).
    private func inspectBackup() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Check Backup"
        panel.message = String(localized: "Choose a backup folder to verify.", bundle: L10n.bundle)
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        Task {
            do {
                let (manifest, verdict) = try BackupService().inspect(backupFolder: dir)
                await MainActor.run {
                    // F17 — the verdict now checks every file's size + checksum; say exactly what failed.
                    if verdict.ok {
                        backupStatus = String(localized: "Backup OK — format \(manifest.schemaVersion). \(verdict.note)", bundle: L10n.bundle)
                    } else if !verdict.unsafe.isEmpty {
                        let unsafeList = verdict.unsafe.joined(separator: ", ")
                        backupStatus = String(localized: "Backup refused — unsafe paths in its manifest: \(unsafeList).", bundle: L10n.bundle, comment: "Settings ▸ Check Backup; the list of paths")
                    } else if !verdict.corrupt.isEmpty {
                        let corruptList = verdict.corrupt.joined(separator: ", ")
                        backupStatus = String(localized: "Damaged backup — these files don't match their checksum: \(corruptList).", bundle: L10n.bundle, comment: "Settings ▸ Check Backup; the list of files")
                    } else {
                        let missingList = verdict.missing.joined(separator: ", ")
                        backupStatus = String(localized: "Incomplete backup — missing: \(missingList).", bundle: L10n.bundle, comment: "Settings ▸ Check Backup; the list of files")
                    }
                }
            } catch {
                await MainActor.run {
                    backupStatus = String(localized: "That folder isn't a valid backup (no manifest.json).", bundle: L10n.bundle)
                }
            }
        }
    }

    /// Clean up the ledger — collapse duplicate facts to one canonical row each
    /// and drop extraction junk (Topic-Ledger U3). Safe: facts are derived, so
    /// this never touches your original documents or evidence; it only tidies the
    /// derived index. Idempotent — running it twice does nothing the second time.
    private var ledgerCleanupSubsection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "wand.and.sparkles").foregroundStyle(Theme.brand)
                Text("Tidy up the knowledge index").font(.title3.bold())
            }
            Text("Merge duplicate facts into one entry each (keeping every source) and remove extraction noise. Your original documents and evidence are untouched — this only cleans the derived index. Safe to run any time.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button {
                    cleaningUp = true
                    cleanupStatus = nil
                    Task {
                        let result = await appState.cleanUpLedger()
                        await MainActor.run {
                            cleaningUp = false
                            if let r = result {
                                cleanupStatus = String(localized: "Tidied — \(r.before) → \(r.after) facts.", bundle: L10n.bundle)
                            } else {
                                cleanupStatus = String(localized: "Nothing to tidy yet.", bundle: L10n.bundle)
                            }
                        }
                    }
                } label: {
                    if cleaningUp {
                        Label("Tidying…", systemImage: "hourglass")
                    } else {
                        Label("Tidy up now", systemImage: "wand.and.sparkles")
                    }
                }
                .disabled(cleaningUp)
                if let s = cleanupStatus {
                    Text(s).font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 12) {
                Button {
                    buildingTopics = true
                    topicsStatus = nil
                    Task {
                        let n = await appState.buildTopics()
                        await MainActor.run {
                            buildingTopics = false
                            if let n {
                                // M3 — show how many topics the AI actually polished.
                                let polished = appState.lastTopicBuild?.polished ?? 0
                                topicsStatus = polished > 0
                                    ? String(localized: "Topics built from your facts: \(n) · polished by the AI: \(polished).", bundle: L10n.bundle)
                                    : String(localized: "Topics built from your facts: \(n) · none polished by the AI (is the AI off?).", bundle: L10n.bundle)
                            } else {
                                topicsStatus = String(localized: "Nothing to build yet.", bundle: L10n.bundle)
                            }
                        }
                    }
                } label: {
                    if buildingTopics {
                        Label("Building topics…", systemImage: "hourglass")
                    } else {
                        Label("Build topics", systemImage: "square.stack.3d.up")
                    }
                }
                .disabled(buildingTopics)
                if let s = topicsStatus {
                    Text(s).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Your data — the global "erase everything" control. Always visible so it's
    /// easy to find (the app previously only had a per-folder forget in Sources).
    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            LedgerEncryptionSubsection()
            Divider().padding(.vertical, 4)
            if ProductModuleFlags.isEnabled(.folderSync) {
                SyncSettingsSection()
                Divider().padding(.vertical, 4)
            }
            backupSubsection
            Divider().padding(.vertical, 4)
            if ProductModuleFlags.isEnabled(.ledgerRelocation) || appState.ledgerLocationNotice != nil {
                #if os(macOS)
                LedgerRelocationSection()   // another disk: a Mac's
                #endif
                Divider().padding(.vertical, 4)
            }
            ledgerCleanupSubsection
            Divider().padding(.vertical, 4)
            HStack(spacing: 6) {
                Image(systemName: "trash").foregroundStyle(.red)
                Text("Your data").font(.title3.bold())
                InfoPopoverButton(topic: "task-keys-backup-erase")   // §6.8 — backup, recovery, erasure
            }
            Text("Erase everything Investigations Made Easy has learned — all documents read, everything recorded from them, timeline, entities, and search index. **Your original files on disk are not touched**; you can re-add them any time. This cannot be undone.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button(role: .destructive) {
                    confirmDeleteAll = true
                } label: {
                    if appState.deletingAllData {
                        Label("Erasing…", systemImage: "hourglass")
                    } else {
                        Label("Delete all my data", systemImage: "trash")
                    }
                }
                .disabled(appState.deletingAllData)
                if let s = deleteAllStatus {
                    Text(s).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .alert("Run the drift check?", isPresented: $confirmFixedPoint) {
            Button("Cancel", role: .cancel) {}
            Button("Run it") {
                Task { await runFixedPointCheck() }
            }
        } message: {
            Text("This runs every background pass three times over your library. It is the one check that WRITES — a pass that isn't repeatable will have changed your derived data, and that is inseparable from finding out. Your original files and the stored evidence behind every answer are not touched. It can take several minutes on a large archive.")
        }
        .alert("Delete all your data?", isPresented: $confirmDeleteAll) {
            Button("Cancel", role: .cancel) {}
            Button("Delete everything", role: .destructive) {
                Task {
                    deleteAllStatus = "Erasing…"
                    let n = await appState.deleteAllData()
                    if let block = appState.legalHoldBlock {
                        deleteAllStatus = block
                        appState.legalHoldBlock = nil
                        return
                    }
                    // P4.3 — the erase is VERIFIED, and a failure to verify is
                    // shown here rather than only logged. "Erased" is a claim
                    // the user cannot check for themselves and cannot undo, so
                    // it is only made when the rows were counted back to zero.
                    let residue = appState.eraseResidue
                    if residue.isEmpty {
                        deleteAllStatus = String(localized: "Erased and verified — \(n) tables cleared, all confirmed empty. Re-add folders in Sources to start fresh.", bundle: L10n.bundle)
                    } else {
                        let worst = residue.prefix(4)
                            .map { "\($0.table) (\($0.rows < 0 ? "unreadable" : "\($0.rows) rows")" + ")" }
                            .joined(separator: ", ")
                        deleteAllStatus = String(localized: "⚠️ ERASE INCOMPLETE — \(residue.count) of \(n) tables still hold data: \(worst)", bundle: L10n.bundle)
                            + (residue.count > 4 ? " and \(residue.count - 4) more." : ".")
                            + " Do NOT add documents again yet: new data would be added on top of rows that survived. Try the erase again, and if it keeps failing, quit the app first so nothing is writing during the wipe."
                    }
                }
            }
        } message: {
            Text("This permanently erases the library (documents, timeline, entities, search index). Your original files on disk are NOT affected. This cannot be undone.")
        }
    }

    /// Help & feedback — a privacy-safe "Report a problem": composes a draft in
    /// the USER'S OWN mail app (mailto:). Kalsmritikosh itself sends nothing and
    /// collects nothing; the user sees and can edit every character before
    /// deciding to send. Keeps "Data Not Collected" truthful.
    private func exportAnswerReports() {
        guard let ledger = appState.answerLedger else { return }
        Task {
            let items: [AnswerFeedback]
            do { items = try await ledger.feedback() } catch {
                KalsmritikoshLog.ui.error("Answer reports unreadable: \(String(describing: error), privacy: .public)")
                return
            }
            let panel = NSSavePanel.makeForSaving()
            panel.nameFieldStringValue = "Answer reports.csv"
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do { try Data(AnswerLedgerRepository.feedbackCSV(items).utf8).write(to: url, options: .atomic) } catch {
                KalsmritikoshLog.ui.error("Answer reports not written: \(String(describing: error), privacy: .private)")
            }
        }
    }

    private var feedbackSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "envelope")
                    .foregroundStyle(Theme.brand)
                Text("Help & feedback").font(.title3.bold())
            }
            Text("Found a problem or have an idea? Tell us — early feedback shapes what gets built next. The button below opens a draft in your own Mail app: Investigations Made Easy itself sends nothing, and you see and can edit everything (including the app/system version lines) before you choose to send.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                let v = FeedbackMail.currentVersions()
                if let url = FeedbackMail.reportProblemURL(appVersion: v.app, osVersion: v.os) {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label("Report a problem / send feedback", systemImage: "paperplane")
            }
            .buttonStyle(.borderedProminent)
            .guidance(GuidanceTip("Report a problem",
                                  what: "Opens a pre-filled draft in your own Mail app addressed to support. The app makes no network call and attaches none of your documents — only the visible text you choose to send."))
            DiagnosticsSendButton()
            // Love programme L5 (owner 2026-12-07): the answers you reported as wrong, exported by you.
            Button { exportAnswerReports() } label: { Label("Export my “This answer is wrong” reports…", systemImage: "square.and.arrow.up") }
                .help("Saves every answer you reported as wrong — question, answer, what is wrong, what the documents say — as a CSV file you choose. Read it before you share it: it contains your case's words.")
                .accessibilityIdentifier("settings.exportAnswerReports")
            Text("Or email \(FeedbackMail.supportAddress) directly. Never include privileged or confidential case material in a report.")
                .font(.caption2).foregroundStyle(.tertiary)
                .textSelection(.enabled)
        }
    }

    /// Legal & Privacy — accuracy disclaimer, privacy posture, terms, and
    /// third-party notices. Always visible (not hidden under Advanced) so the
    /// declarations are easy to find.
    /// §11 — the verified subscription state, from StoreKit; management happens in the Apple Account.
    private var subscriptionSection: some View {
        let store = PurchaseCenter.shared
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "creditcard").foregroundStyle(Theme.brand)
                Text("Subscription").font(.title3.bold())
                InfoPopoverButton(topic: "subscription-plans")   // §6.8 — purchases
            }
            Text(store.statusText).font(.callout).accessibilityIdentifier("settings.subscription.status")
            Text("Four plans with all nine professions, each monthly or yearly: Workbench (Online AI with your own Anthropic key; 14-day free trial for eligible new subscribers), AI Included (2,000 AI credits a month), AI Pro (6,000 a month; 5,400 a month on the yearly plan) and Highest Precision (15,000 a month; 13,500 a month on the yearly plan; every answer read a second time). They are one subscription — change plan in your Apple Account. Plans renew automatically unless cancelled at least a day before. Your cases stay readable and exportable whatever the subscription state; backup, recovery, Help, privacy and erasure never need one.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if !store.entitlement.allowsPaidUse || store.entitlement.hadAccessBefore {
                    Button("See plans") { store.paywallRequested = "subscribe" }.buttonStyle(.borderedProminent).controlSize(.small)
                }
                Button("Restore purchases") { Task { await store.restore() } }.controlSize(.small).disabled(store.busy)
                Button("Manage subscription") { NSWorkspace.shared.open(PurchaseProducts.manageSubscriptionsURL) }.controlSize(.small)
                    .help("Opens your Apple Account's subscription page to change the plan or cancel. Cancel at least a day before the period ends to avoid the next charge.")
                Link("How to cancel (Apple)", destination: PurchaseProducts.cancelInstructionsURL).font(.caption)
            }
            if let m = store.message { Text(m).font(.caption).foregroundStyle(.secondary) }
            Text("Payment, renewal, refunds and restore are handled by Apple; the app never sees payment details and subscribing turns nothing else on (not Online mode). The subscription applies on the Macs signed in with your Apple account; your archive is not copied between them.")
                .font(.caption2).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var legalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield")
                    .foregroundStyle(Theme.brand)
                Text("Legal & Privacy").font(.title3.bold())
            }
            Text(LegalNoticeText.headline(inEnglish: legalInEnglish))
                .font(.callout.weight(.semibold))
                .foregroundStyle(.orange)
            if LegalNoticeText.isTranslated {
                legalTranslationNote
            }

            ForEach(LegalNoticeText.sections(inEnglish: legalInEnglish)) { item in
                legalItem(item.title, item.body, item.icon)
            }

            Text("Notices version \(LegalNotice.termsVersion) · \(BuildIdentity.displayLine)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
                .accessibilityLabel("Notices version \(LegalNotice.termsVersion). \(BuildIdentity.displayLine)")
            // Owner 2026-12-24: the agreement given at first launch (AgreementGate).
            if let at = AgreementGate.acceptedAt() {
                Text("You agreed to the Terms of Use and the Privacy Policy (version \(AgreementGate.currentVersion)) on \(at.formatted(date: .long, time: .shortened)).")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            // The counsel note is an owner/developer reminder, not a user
            // notice — kept in LegalNotice for the repo, not shown in the app.
        }
    }

    /// Shown with translated notices: the translation is a machine translation and the English text governs.
    private var legalTranslationNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LegalNoticeText.machineTranslationNote())
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(legalInEnglish ? LegalNoticeText.showTranslationLabel() : LegalNoticeText.showEnglishLabel()) {
                legalInEnglish.toggle()
            }
            .controlSize(.small)
        }
    }

    private func legalItem(_ title: String, _ body: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: icon)
                .font(.callout.weight(.medium))
            Text(body)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }

    /// Answering intelligence — the on-device MoE reasoning dials + the
    /// fully-private switch. All read/write FeatureFlags / PrivacyGate live;
    /// they take effect on the next question (no relaunch needed).
    private var intelligenceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("Answering intelligence").font(.title3.bold())
                InfoPopoverButton(
                    title: "Speed vs. depth",
                    message: "Each option below adds on-device model passes: better, more faithful answers but slower replies. Turn them off for speed — answers stay grounded in your evidence either way.",  // jargon-ok: developer diagnostics
                    systemImage: "brain.head.profile",
                    bullets: [
                        "Fully private (no AI) — fastest, rule-based only",
                        "Parallel expert council + Self-critique — deepest, slowest",
                        "Off ⇒ ~1 pass · All on ⇒ several passes per answer"
                    ]
                )
            }
            Text("How the on-device brain composes answers. The deeper options give better, more faithful answers but run more model passes, so replies take longer. Turn them off for speed. All answers stay grounded in your evidence either way.")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().padding(.vertical, 2)

            // Consolidation (owner request 2026-09-21): the AI posture — Fully
            // private / AI gated / AI free — now lives in ONE place, Modules → AI,
            // so it can never drift out of sync with a second toggle here.
            Label(EvidenceOnlyRelease.enforced
                  ? "Answers come from your evidence only — no AI model is used. Turn on \u{201C}Use AI to write answers\u{201D} under Modules to choose on-device or your own cloud AI."
                  : "Choose Fully private · AI gated · AI free under Modules → AI. That one control turns AI on or off everywhere.", systemImage: "switch.2")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().padding(.vertical, 2)

            // GK (owner decision) — the General-Knowledge Lane. Not offered in the evidence-only release.
            if !EvidenceOnlyRelease.enforced {
            Toggle("Answer general questions too (clearly marked)", isOn: Binding(
                get: { FeatureFlags.shared.generalKnowledgeLane },
                set: { FeatureFlags.shared.generalKnowledgeLane = $0 }
            ))
            Text("When your documents don't hold the answer, the on-device AI may add a separate block marked \u{201C}Not from your documents\u{201D}. It may be wrong, carries no sources, and never enters your evidence, exports, or receipts. On by default; turn it off for legal, compliance, or HR work.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Divider().padding(.vertical, 2)

            // U-1 — the Unverified policy: show-badged vs abstain when the
            // evidence check cannot confirm an AI reading. Off by default
            // (abstain), which preserves the sealed answer behavior.
            Toggle("Show unconfirmed AI readings (marked)", isOn: Binding(
                get: { UserDefaults.standard.bool(forKey: UnverifiedAnswerPolicy.defaultsKey) },
                set: { UserDefaults.standard.set($0, forKey: UnverifiedAnswerPolicy.defaultsKey) }
            ))
            Text("When the evidence check cannot confirm what the AI read, show it anyway with the badge \u{201C}Unverified — AI reading; evidence check failed\u{201D} and no sources. Off = such readings are withheld and the answer falls back to checked material only. Keep this off for legal, compliance, or HR work.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().padding(.vertical, 2)

            // M4: these shape what an AI model writes; with no model in use they were a contradiction
            // ("Apple AI writes the final answer" ticked under "no AI model is used").
            if !EvidenceOnlyRelease.enforced {
            Toggle("Apple AI writes the final answer", isOn: Binding(
                get: { FeatureFlags.shared.llmAnswerSynthesis },
                set: { FeatureFlags.shared.llmAnswerSynthesis = $0 }
            ))
            Text("The on-device model composes the answer prose from the experts' verified findings. Off = deterministic bullet answer from the ledger (fast).")  // jargon-ok: developer diagnostics
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            }
            // AI-42 (owner 2026-11-23): the old on-device answer stack is switched off and not offered.
            if !EvidenceOnlyRelease.enforced, RetiredPaths.isOn(.onDeviceAnswerStack) {
            Toggle("Parallel expert council (MoE)", isOn: Binding(
                get: { FeatureFlags.shared.moeCouncil },
                set: { FeatureFlags.shared.moeCouncil = $0 }
            ))
            Text("A top-k gate runs specialist \u{201C}super-experts\u{201D} (Analyst, Skeptic, Historian, Connector, Quant) in parallel and folds their perspectives into the answer. Highest quality; adds several model passes (slower).")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Self-critique + refine", isOn: Binding(
                get: { FeatureFlags.shared.llmSelfCritique },
                set: { FeatureFlags.shared.llmSelfCritique = $0 }
            ))
            Text("After drafting, the model fact-checks itself against the findings and revises. Improves faithfulness; adds ~2 model passes.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Relevance-gated experts", isOn: Binding(
                get: { FeatureFlags.shared.expertRelevanceGating },
                set: { FeatureFlags.shared.expertRelevanceGating = $0 }
            ))
            Text("Only runs the experts that have supporting evidence for the question instead of all of them. Recommended on — faster with no quality loss.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var maintenanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Background maintenance").font(.title3.bold())
            Text("Investigations Made Easy keeps your knowledge base tidy (summaries + distilled memories) while your Mac is idle, and stops the moment you come back. Choose how it behaves.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Mode", selection: $maintenanceMode) {
                ForEach(MaintenanceMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: maintenanceMode) { _, newValue in
                FeatureFlags.shared.maintenanceMode = newValue
            }
            Text(maintenanceMode.detail)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if maintenanceMode != .off {
                Divider().padding(.vertical, 2)
                HStack {
                    Text("Start after idle for")
                        .font(.callout)
                    Picker("", selection: $maintenanceIdleMinutes) {
                        Text("1 min").tag(1)
                        Text("2 min").tag(2)
                        Text("5 min").tag(5)
                        Text("10 min").tag(10)
                        Text("15 min").tag(15)
                        Text("30 min").tag(30)
                    }
                    .pickerStyle(.menu)
                    .fixedSize()
                    .onChange(of: maintenanceIdleMinutes) { _, newValue in
                        FeatureFlags.shared.maintenanceIdleMinutes = newValue
                    }
                    Spacer()
                }
                Text("Takes effect immediately — no relaunch needed.")
                    .font(.caption2).foregroundStyle(.secondary)
            }

            Divider().padding(.vertical, 2)

            // On-demand distillation — the manual half of the distill pair
            // (the background pass above is the idle half). Always available,
            // independent of the maintenance mode: builds distilled memories
            // for the top subjects right now. The ledger-first engine does no
            // distillation at ingest, so this is how a user warms memory
            // without waiting for idle time or asking a question first.
            HStack {
                Button {
                    Task {
                        distillStatus = String(localized: "Distilling memory…", bundle: L10n.bundle)
                        let count = await appState.distillMemory()
                        distillStatus = String(localized: "Distilled \(count) subjects.", bundle: L10n.bundle, comment: "Settings ▸ memory; a count")
                    }
                } label: {
                    Label("Distill memory now", systemImage: "brain.head.profile")
                }
                .disabled(appState.isDistillingMemory)
                if let distillStatus {
                    Text(distillStatus)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text("Builds distilled memories for the top people and organizations in your library right now. Runs on demand; also happens automatically during idle maintenance when enabled above.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var privacySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Privacy").font(.title3.bold())
            // U-0 (privacy invariant closure): the old dev-only cloud toggle
            // was a false affordance — the product has no network entitlement
            // in any build, so there is nothing a switch could enable.
            // Usability evaluation 2026-11-02: the statement must stay true with Online mode in the product.
            Label("The app itself has no network permission. In Private mode — the default — nothing leaves this Mac.", systemImage: "lock.shield")
            Text("Text recognition, speech recognition and search run on this Mac; there is no on-device AI. Only if you turn on Online mode (Settings ▸ Modules ▸ Connection) can a request you approve be sent, through a separate sandboxed helper — to AI Included, your own AI provider, or a public-record lookup. Each send is shown to you first and recorded.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().padding(.vertical, 4)
            TrustedTimestampSection()   // ALCOA ALC-12 — off by default
            Divider().padding(.vertical, 4)

            Toggle("Keep each email thread as one document", isOn: $threadCoalescing)
                .onChange(of: threadCoalescing) { _, newValue in
                    AppDefaults.store.set(newValue, forKey: "kalsmritikosh.moveA.threadCoalescing")   // IN-22: the loader's store
                }
            Text("When on, a whole reply chain is read as one document instead of one document per message — summaries see the whole conversation, and busy mailboxes take less space. **Mailboxes already added must be added again** for this to apply.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider().padding(.vertical, 4)

            Toggle("Show low-quality names in results", isOn: $showT3InResults)
                .onChange(of: showT3InResults) { _, newValue in
                    UserDefaults.standard.set(newValue, forKey: "kalsmritikosh.history.showT3InResults")
                }
            Text("When off, names that are almost certainly not people or organisations — mail-server names like `Tyzpr01mb4530`, weekday words, long random IDs — are left out of results. They are kept, not deleted. Turn on to see everything that was read.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// G2-3 onboarding — first-launch flow when the user has no
    /// reasoning model yet. Walks them through installing Ollama
    /// and pulling the recommended model. The pull runs in-app
    /// with a live progress bar; the user can also reveal the
    /// terminal command if they prefer to do it themselves.
    @ViewBuilder
    private func ollamaSetupSection(_ setup: OllamaSetupAdvisor.SetupSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: setup.action == .installOllama ? "arrow.down.app" : "square.and.arrow.down")
                    .font(.title2)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text(setup.action == .installOllama
                         ? "Install a local model to enable answers"
                         : "Download a reasoning model")
                        .font(.headline)
                    Text(setup.summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // When is this actually needed? Only as a FALLBACK/dev path — the
            // shipping engine is Apple Intelligence (on-device) + the bundled
            // embedder, and this whole section is hidden in release. Say so plainly
            // so a Debug user with Apple Intelligence available doesn't think they
            // must install anything.
            Label {
                Text("You only need a local model if **Apple Intelligence isn't available** on this Mac (older hardware, macOS earlier than 26, or Apple Intelligence turned off), or for developer model comparisons. If the Live “Apple Intelligence” chip is green, AI already works — you can ignore this. It’s a fallback/developer option and is hidden in the shipping app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
            }
            .padding(8)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))

            switch setup.action {
            case .installOllama:
                Text("Step 1 — install Ollama")
                    .font(.callout.weight(.medium))
                Text(setup.ollamaInstallInstructions)
                    .font(.caption.monospaced())
                    .padding(8)
                    .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                    .textSelection(.enabled)
                if let url = URL(string: "https://ollama.com/download") {
                    Link("Open ollama.com/download", destination: url)
                        .font(.callout)
                }
                if let model = setup.recommendedModel {
                    Divider().padding(.vertical, 4)
                    Text("Step 2 — pull \(model.displayName)")
                        .font(.callout.weight(.medium))
                    Text("After Ollama is running, return to Investigations Made Easy and Settings will offer a one-tap download.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

            case .pullRecommendedModel:
                if let model = setup.recommendedModel {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Ollama is running")
                            .font(.callout)
                    }
                    Divider().padding(.vertical, 4)
                    Text("Recommended model: \(model.displayName)")
                        .font(.callout.weight(.medium))
                    Text(model.reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Download size: \(formatBytes(model.approxDiskBytes))  •  context: \(model.contextWindow) tokens")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        Button {
                            Task { await pullModel(modelTag: model.modelTag) }
                        } label: {
                            if ollamaPullRunning {
                                Label("Downloading…", systemImage: "hourglass")
                            } else {
                                Label("Download with Ollama", systemImage: "arrow.down.circle.fill")
                            }
                        }
                        .disabled(ollamaPullRunning)
                        Text("or run:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("ollama pull \(model.modelTag)")
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                    if ollamaPullRunning {
                        ProgressView(value: ollamaPullFraction)
                            .progressViewStyle(.linear)
                    }
                    if let status = ollamaPullStatus {
                        Text(status)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

            case .nothingNeeded:
                EmptyView()
            }
        }
        .padding(12)
        .background(Color.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.blue.opacity(0.30), lineWidth: 1)
        )
    }

    private func pullModel(modelTag: String) async {
        ollamaPullRunning = true
        ollamaPullStatus = "Connecting…"
        ollamaPullFraction = 0
        defer { ollamaPullRunning = false }
        let installer = OllamaInstaller()
        let stream = await installer.pull(modelTag: modelTag)
        for await event in stream {
            switch event {
            case .success(let progress):
                ollamaPullStatus = progress.status
                ollamaPullFraction = progress.fractionComplete
                if progress.isComplete {
                    ollamaPullStatus = String(localized: "Downloaded \(modelTag). Relaunch Investigations Made Easy to start using it.", bundle: L10n.bundle)
                }
            case .failure(let err):
                ollamaPullStatus = String(localized: "Download failed: \(err)", bundle: L10n.bundle)
            }
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_073_741_824
        if gb >= 1 { return String(format: "%.1f GB", gb) }
        let mb = Double(bytes) / 1_048_576
        return String(format: "%.0f MB", mb)
    }

    /// G2-3 — surfaces ModelChoiceAdvisor's output to the user.
    /// Hidden when severity is `.ok` (current model is the best fit).
    /// Expandable on tap to show the detail bullets (RAM math etc.).
    @ViewBuilder
    private func modelChoiceBanner(_ advice: ModelChoiceRecommendation) -> some View {
        let palette = bannerPalette(for: advice.severity)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: palette.icon)
                    .foregroundStyle(palette.foreground)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(palette.title)
                        .font(.headline)
                        .foregroundStyle(palette.foreground)
                    Text(advice.summary)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button {
                    withAnimation { modelAdviceExpanded.toggle() }
                } label: {
                    Image(systemName: modelAdviceExpanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(modelAdviceExpanded ? "Hide details" : "Show details")
            }
            if modelAdviceExpanded {
                Divider()
                ForEach(advice.details, id: \.self) { line in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•").foregroundStyle(.secondary)
                        Text(line)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let name = advice.recommendedProviderName {
                    Text("Recommended: \(name)")
                        .font(.caption.monospaced())
                        .padding(.top, 2)
                        .foregroundStyle(palette.foreground)
                }
            }
        }
        .padding(12)
        .background(palette.background.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(palette.background.opacity(0.35), lineWidth: 1)
        )
    }

    private struct BannerPalette {
        let icon: String
        let title: String
        let foreground: Color
        let background: Color
    }

    private func bannerPalette(for severity: ModelChoiceRecommendation.Severity) -> BannerPalette {
        switch severity {
        case .ok:
            return .init(icon: "checkmark.seal.fill", title: "Model fits your device",
                        foreground: .green, background: .green)
        case .suggestion:
            return .init(icon: "lightbulb", title: "Upgrade available",
                        foreground: .blue, background: .blue)
        case .warning:
            return .init(icon: "exclamationmark.triangle", title: "Tight fit",
                        foreground: .orange, background: .orange)
        case .critical:
            return .init(icon: "exclamationmark.octagon.fill", title: "Model won't run well",
                        foreground: .red, background: .red)
        }
    }

    /// G2-3 BYO — three subsections so the user can bring their own
    /// MLX checkpoints, GGUF files, and cloud endpoints. Each subsection
    /// surfaces what's currently registered + actions to add / remove.
    private var userModelsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your models").font(.title3.bold())
            Text("Investigations Made Easy auto-detects models you've already installed (Ollama, MLX). You can also add `.gguf` files or your own cloud endpoint below.")
                .font(.caption).foregroundStyle(.secondary)

            mlxSubsection
            Divider().padding(.vertical, 4)
            ggufSubsection
            Divider().padding(.vertical, 4)
            cloudSubsection
        }
        .task { await reloadUserModels() }
    }

    // MARK: - MLX

    private var mlxSubsection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "cpu").foregroundStyle(.purple)
                Text("MLX checkpoints").font(.body.weight(.medium))
                Spacer()
                Text("\(mlxModels.count) detected").font(.caption).foregroundStyle(.secondary)
            }
            Text("Drop an MLX model directory into the folder below; Investigations Made Easy reads its `config.json` and registers it at the next launch.")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button {
                    revealMLXFolder()
                } label: {
                    Label("Open MLX Models folder", systemImage: "folder")
                }
                Button {
                    Task { mlxModels = MLXDiscovery.list() }
                } label: {
                    Label("Rescan", systemImage: "arrow.clockwise")
                }
            }
            if mlxModels.isEmpty {
                Text("No MLX checkpoints registered.")
                    .font(.caption.italic()).foregroundStyle(.secondary)
            } else {
                ForEach(mlxModels, id: \.id) { m in
                    HStack {
                        Text(m.displayName).font(.callout)
                        Spacer()
                        Text("\(formatBytes(m.sizeBytes)) · ctx \(m.contextWindow) · \(m.tier.rawValue)")
                            .font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func revealMLXFolder() {
        let dir = MLXDiscovery.defaultUserModelsDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #if canImport(AppKit)
        NSWorkspace.shared.open(dir)
        #endif
    }

    // MARK: - GGUF

    private var ggufSubsection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "doc.badge.plus").foregroundStyle(.indigo)
                Text("GGUF files").font(.body.weight(.medium))
                Spacer()
                Text("\(ggufEntries.count) added").font(.caption).foregroundStyle(.secondary)
            }
            Text("Add any `.gguf` file (Hugging Face, TheBloke, custom builds). Investigations Made Easy parses its header for context-length + family.")
                .font(.caption).foregroundStyle(.secondary)
            Button {
                ggufImporterPresented = true
            } label: {
                Label("Add .gguf file…", systemImage: "plus.circle")
            }
            .fileImporter(
                isPresented: $ggufImporterPresented,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false
            ) { result in
                Task { await handleGGUFImport(result) }
            }
            if ggufEntries.isEmpty {
                Text("No GGUF files added.")
                    .font(.caption.italic()).foregroundStyle(.secondary)
            } else {
                ForEach(ggufEntries, id: \.id) { e in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(e.displayName).font(.callout)
                            Text(e.filePath).font(.caption2.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(formatBytes(e.sizeBytes)) · ctx \(e.contextWindow)")
                            .font(.caption.monospaced()).foregroundStyle(.secondary)
                        Button {
                            Task {
                                if let reg = appState.ggufRegistry {
                                    await reg.remove(id: e.id)
                                    ggufEntries = await reg.load()
                                }
                            }
                        } label: { Label("Delete", systemImage: "trash").labelStyle(.iconOnly) }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
    }

    private func handleGGUFImport(_ result: Result<[URL], Error>) async {
        guard let reg = appState.ggufRegistry else { return }
        switch result {
        case .success(let urls):
            for url in urls {
                guard url.startAccessingSecurityScopedResource() else { continue }
                defer { url.stopAccessingSecurityScopedResource() }
                _ = try? await reg.add(fileURL: url)
            }
            ggufEntries = await reg.load()
        case .failure(let err):
            KalsmritikoshLog.app.error("GGUF import failed: \(String(describing: err), privacy: .public)")
        }
    }

    // MARK: - Cloud

    private var cloudSubsection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "cloud").foregroundStyle(.blue)
                Text("Cloud endpoints").font(.body.weight(.medium))
                Spacer()
                Text("\(cloudEntries.count) added").font(.caption).foregroundStyle(.secondary)
            }
            Text("Bring your own OpenAI / Anthropic / Azure / custom endpoint. API keys are stored in macOS Keychain. PrivacyGate still gates whether cloud calls are made.")
                .font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    TextField("Display name (e.g. \"OpenAI 4o-mini\")", text: $newCloudName)
                    TextField("Base URL", text: $newCloudBaseURL)
                    TextField("Model name", text: $newCloudModelName)
                    SecureField("API key (stored in Keychain)", text: $newCloudAPIKey)
                    HStack {
                        TextField("Context window (tokens)", text: $newCloudContextWindow)
                        TextField("Family", text: $newCloudFamily)
                        Picker("Tier", selection: $newCloudTier) {
                            Text("small").tag(ModelManifest.Tier.small)
                            Text("medium").tag(ModelManifest.Tier.medium)
                            Text("large").tag(ModelManifest.Tier.large)
                        }
                        .pickerStyle(.menu)
                    }
                }
                .textFieldStyle(.roundedBorder)
                .font(.caption)
                HStack {
                    Button {
                        Task { await addCloudEndpoint() }
                    } label: {
                        Label("Add endpoint", systemImage: "plus.circle.fill")
                    }
                    if let err = cloudFormError {
                        Text(err).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .padding(8)
            .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))

            if cloudEntries.isEmpty {
                Text("No cloud endpoints added.")
                    .font(.caption.italic()).foregroundStyle(.secondary)
            } else {
                ForEach(cloudEntries, id: \.id) { e in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(e.displayName).font(.callout)
                            Text("\(e.baseURL) · \(e.modelName)").font(.caption2.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("ctx \(e.contextWindow) · \(e.tier.rawValue)")
                            .font(.caption.monospaced()).foregroundStyle(.secondary)
                        Button {
                            Task {
                                if let reg = appState.cloudEndpointRegistry {
                                    await reg.remove(id: e.id)
                                    cloudEntries = await reg.load()
                                }
                            }
                        } label: { Label("Delete", systemImage: "trash").labelStyle(.iconOnly) }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
    }

    private func addCloudEndpoint() async {
        guard let reg = appState.cloudEndpointRegistry else { return }
        guard !newCloudName.isEmpty, !newCloudBaseURL.isEmpty,
              !newCloudModelName.isEmpty, !newCloudAPIKey.isEmpty
        else {
            cloudFormError = String(localized: "All fields are required.", bundle: L10n.bundle)
            return
        }
        guard let ctx = Int(newCloudContextWindow), ctx > 0 else {
            cloudFormError = String(localized: "Context window must be a positive integer.", bundle: L10n.bundle)
            return
        }
        let id = "provider.cloud.byo.\(newCloudName.replacingOccurrences(of: " ", with: "_").lowercased())"
        let endpoint = CloudEndpointRegistry.Endpoint(
            id: id,
            displayName: newCloudName,
            baseURL: newCloudBaseURL,
            modelName: newCloudModelName,
            contextWindow: ctx,
            tier: newCloudTier,
            family: newCloudFamily
        )
        do {
            try await reg.add(endpoint, apiKey: newCloudAPIKey)
            cloudEntries = await reg.load()
            cloudFormError = nil
            // Clear the API key only — keep the URL+model so the user
            // can quickly add a sibling endpoint variant.
            newCloudAPIKey = ""
            newCloudName = ""
        } catch {
            cloudFormError = String(localized: "Save failed: \(error)", bundle: L10n.bundle)
        }
    }

    // MARK: - Reload helpers

    private func reloadUserModels() async {
        mlxModels = MLXDiscovery.list()
        if let g = appState.ggufRegistry { ggufEntries = await g.load() }
        if let c = appState.cloudEndpointRegistry { cloudEntries = await c.load() }
    }

    // MARK: - Device-aware model chooser

    /// How well a model fits THIS device, from hardware RAM vs the model's
    /// minimum. Built-in Apple / cloud models (minRAM == 0) always fit.
    private nonisolated enum DeviceFit {
        case fits, tight, tooBig
        var label: String {
            switch self {
            case .fits:   return "Fits your device"
            case .tight:  return "Tight on this device"
            case .tooBig: return "Too big for this device"
            }
        }
        var symbol: String {
            switch self {
            case .fits:   return "checkmark.circle.fill"
            case .tight:  return "exclamationmark.triangle.fill"
            case .tooBig: return "xmark.octagon.fill"
            }
        }
        var color: Color {
            switch self {
            case .fits:   return .green
            case .tight:  return .orange
            case .tooBig: return .red
            }
        }
    }

    private func deviceFit(_ m: ModelManifest) -> DeviceFit {
        let ram = appState.hardware?.totalRAMBytes ?? 0
        guard m.minRAMBytes > 0, ram > 0 else { return .fits }
        if Double(m.minRAMBytes) <= Double(ram) * 0.7 { return .fits }
        if m.minRAMBytes <= ram { return .tight }
        return .tooBig
    }

    /// Reasoning-capable models the user can actually pin (manifest id is a
    /// live provider id), sorted best-fit-first then by tier.
    private var reasoningModels: [ModelManifest] {
        manifests
            .filter { $0.capabilities.contains(.reasoning) && providerIDs.contains($0.id) }
            .sorted { a, b in
                let fa = deviceFit(a), fb = deviceFit(b)
                if fa != fb {
                    // fits < tight < tooBig
                    func rank(_ f: DeviceFit) -> Int { f == .fits ? 0 : (f == .tight ? 1 : 2) }
                    return rank(fa) < rank(fb)
                }
                // bigger (more capable) tier first within a fit class
                let order = ModelManifest.Tier.allCases
                return (order.firstIndex(of: a.tier) ?? 0) > (order.firstIndex(of: b.tier) ?? 0)
            }
    }

    private func manifestSubtitle(_ m: ModelManifest) -> String {
        var parts: [String] = ["\(m.tier.rawValue) tier"]
        if m.minRAMBytes > 0 {
            parts.append("\(m.minRAMBytes / 1_073_741_824) GB RAM")
        }
        parts.append("\(max(1, m.contextWindow / 1000))K context")
        parts.append(m.privacyLevel.rawValue)
        return parts.joined(separator: " · ")
    }

    private func privacySymbol(_ p: PrivacyLevel) -> String {
        switch p {
        case .onDevice:     return "lock.fill"
        case .localNetwork: return "network"
        case .cloud:        return "cloud"
        }
    }

    /// The primary "which model does the thinking" chooser. Selecting a model
    /// pins the `.reasoning` capability (ModelUserPreferences), which
    /// CapabilityRegistry honours first when resolving. "Auto" clears the pin.
    private var modelPickerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Your AI model").font(.title3.bold())
                InfoPopoverButton(
                    title: "Pick the model that fits your Mac",
                    message: "This is the model the brain uses to reason over your archive. Bigger models are smarter but need more memory.",
                    systemImage: "cpu",
                    bullets: [
                        "“Auto” picks the best fit for your hardware automatically",
                        "Each option shows whether it fits your device’s memory",
                        "On-device models keep everything private; cloud/LAN models leave your Mac"
                    ]
                )
            }

            if let hw = appState.hardware {
                let gb = Double(hw.totalRAMBytes) / 1_073_741_824
                HStack(spacing: 8) {
                    Image(systemName: hw.isAppleSilicon ? "cpu.fill" : "cpu")
                        .foregroundStyle(Theme.brand)
                    Text("This Mac: \(hw.chipName) · \(String(format: "%.0f", gb)) GB RAM · \(hw.tier.rawValue) tier")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Text("Choose which model reasons over your archive. Auto adapts to your device; pick one to override.")
                .font(.caption).foregroundStyle(.secondary)

            // Auto (clears the reasoning pin)
            modelRow(
                title: "Auto — best fit for your device",
                subtitle: appState.modelChoiceAdvice?.recommendedProviderName.map { "Currently favours: \($0)" }
                    ?? "Ranks every model by your hardware + measured speed",
                selected: pins[.reasoning] == nil,
                fit: nil,
                recommended: false,
                symbol: "wand.and.stars"
            ) {
                ModelUserPreferences.shared.clearPin(for: .reasoning)
                pins[.reasoning] = nil
            }

            ForEach(reasoningModels, id: \.id) { m in
                modelRow(
                    title: m.displayName,
                    subtitle: manifestSubtitle(m),
                    selected: pins[.reasoning] == m.id,
                    fit: deviceFit(m),
                    recommended: appState.modelChoiceAdvice?.recommendedProviderID == m.id,
                    symbol: privacySymbol(m.privacyLevel)
                ) {
                    ModelUserPreferences.shared.setPin(m.id, for: .reasoning)
                    pins[.reasoning] = m.id
                }
            }

            if reasoningModels.isEmpty {
                Text("Only the built-in Apple model is available right now. Add local models (Ollama / MLX / GGUF) or a cloud endpoint below to unlock more choices.")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func modelRow(
        title: String,
        subtitle: String,
        selected: Bool,
        fit: DeviceFit?,
        recommended: Bool,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Theme.brand : .secondary)
                Image(systemName: symbol)
                    .foregroundStyle(Theme.brand)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title).font(.body.weight(.medium))
                        if recommended {
                            Text("Recommended")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Theme.brand.opacity(0.15), in: Capsule())
                                .foregroundStyle(Theme.brand)
                        }
                    }
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if let fit {
                    HStack(spacing: 4) {
                        Image(systemName: fit.symbol)
                        Text(fit.label)
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(fit.color)
                }
            }
            .padding(10)
            .background(
                selected ? Theme.brand.opacity(0.08) : Color.primary.opacity(0.03),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? Theme.brand.opacity(0.40) : Color.primary.opacity(0.08), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var providersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Registered providers").font(.title3.bold())
            if manifests.isEmpty {
                Text("No providers registered.").foregroundStyle(.secondary)
            } else {
                ForEach(manifests, id: \.id) { manifest in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(manifest.displayName).font(.body.weight(.medium))
                            Spacer()
                            Text(manifest.privacyLevel.rawValue)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Text(manifest.capabilities.map(\.rawValue).sorted().joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("tier=\(manifest.tier.rawValue) · context=\(manifest.contextWindow)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary.opacity(0.7))
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private var pinningSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pin a provider per capability").font(.title3.bold())
            Text("Overrides the auto-recommendation. Choose \"Auto\" to let the registry rank by hardware + benchmark.")
                .font(.caption).foregroundStyle(.secondary)

            ForEach(surfacedCapabilities, id: \.self) { capability in
                HStack {
                    Text(capability.rawValue)
                        .font(.callout.monospaced())
                        .frame(width: 180, alignment: .leading)
                    Picker("", selection: Binding(
                        get: { pins[capability] ?? "" },
                        set: { newValue in
                            if newValue.isEmpty {
                                ModelUserPreferences.shared.clearPin(for: capability)
                                pins[capability] = nil
                            } else {
                                ModelUserPreferences.shared.setPin(newValue, for: capability)
                                pins[capability] = newValue
                            }
                        }
                    )) {
                        Text("Auto").tag("")
                        ForEach(providerIDs, id: \.self) { id in
                            Text(id).tag(id)
                        }
                    }
                    .labelsHidden()
                }
            }
        }
    }

    private func reload() async {
        guard let registry = appState.capabilities else { return }
        let mans = await registry.allManifests().sorted { $0.displayName < $1.displayName }
        let providers = await registry.allProviders().map(\.id).sorted()
        await MainActor.run {
            self.manifests = mans
            self.providerIDs = providers
            var dict: [ModelCapability: String] = [:]
            for cap in surfacedCapabilities {
                if let id = ModelUserPreferences.shared.pinnedProvider(for: cap) {
                    dict[cap] = id
                }
            }
            self.pins = dict
        }
    }
}


/// W2-7 — encryption status and the recovery key (shown only after Touch ID / the Mac password).
private struct LedgerEncryptionSubsection: View {
    @Environment(AppState.self) private var appState
    @State private var revealed: String?
    @State private var problem: String?

    private var encrypted: Bool { appState.database?.key != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: encrypted ? "lock.shield.fill" : "lock.open").foregroundStyle(Theme.brand)
                Text("Encryption").font(.title3.bold())
            }
            if !appState.schemaUnrepaired.isEmpty {
                // Brief §11: a repair that could not finish is shown before anyone relies on the ledger.
                Label(String(localized: "This library is missing \(appState.schemaUnrepaired.count) parts of its structure that could not be added automatically: \(appState.schemaUnrepaired.prefix(3).joined(separator: "; ")). Back it up and contact support before approving findings or exporting.", bundle: L10n.bundle, comment: "Settings ▸ Encryption warning; a count and up to three part names"),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !appState.pendingErasureWork.isEmpty {
                // B1 — an erasure whose file steps did not finish is named, never shown as done.
                Label("An erasure is not finished: \(appState.pendingErasureWork.values.flatMap { $0 }.prefix(3).joined(separator: "; ")). Its files are kept and it is retried the next time the app opens.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(encrypted
                 ? "Your library is encrypted on disk (AES-256, SQLCipher \(AppState.cipherVersion ?? "?")). The key is kept in this Mac's Keychain. Copies of your original files kept in the evidence vault are encrypted with a key derived from the library key (copies kept by older versions are not). Notes, items waiting in Intake, AI transcriptions and files you export are not encrypted by the app; FileVault protects them when it is on."
                 : "The library is not open yet.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if encrypted {
                Text("Write down the recovery key and keep it somewhere safe. It is the only way to open this library on another Mac (for example, from a backup) or if this Mac's Keychain is reset. Investigations Made Easy cannot recover it for you.")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(revealed == nil ? "Show recovery key…" : "Hide recovery key") {
                        if revealed != nil { revealed = nil; return }
                        Task {
                            switch await appState.revealRecoveryKey() {
                            case .success(let text): revealed = text; problem = nil
                            case .failure(let error): problem = String(localized: "The recovery key was not shown: \(error.localizedDescription)", bundle: L10n.bundle, comment: "Settings ▸ Encryption; the system's error text")
                            }
                        }
                    }
                    if let revealed {
                        Button("Copy") {
                            NSPasteboard.general.copySecret(revealed)
                        }
                    }
                }
                if let revealed {
                    Text(revealed).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        .padding(8).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                }
                if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
                RotateKeysRow()   // ALCOA ALC-21
            }
        }
    }
}

/// S-3 — the investigator on this Mac: the name written on every case action, task, note, decision
/// and export. v1 is single-user; there are no accounts or roles.
struct InvestigatorProfileSection: View {
    @AppStorage(InvestigatorProfile.nameKey) private var name = ""
    @AppStorage(InvestigatorProfile.organisationKey) private var organisation = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("You").font(.headline)
            HStack {
                TextField("Your name", text: $name, prompt: Text(NSFullUserName().isEmpty ? NSUserName() : NSFullUserName()))
                TextField("Organisation (optional)", text: $organisation)
            }
            .textFieldStyle(.roundedBorder)
            Text("Recorded on every change, decision and export in your cases, and printed on notices and reports.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

#if canImport(AppKit)
extension NSPasteboard {
    /// The recovery key on the clipboard: this Mac only (never Universal Clipboard), and marked
    /// concealed + transient so clipboard managers do not record it.
    func copySecret(_ secret: String) {
        prepareForNewContents(with: .currentHostOnly)
        setString(secret, forType: .string)
        setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
    }
}
#endif
