//
//  FeatureFlags.swift
//  Kalsmritikosh
//
//  Phase L (App Store readiness) — runtime feature gates for ingest
//  surfaces that touch other apps' data. ALL flags default OFF so a
//  vanilla Mac App Store install behaves identically to a sandboxed
//  archive reader. Users opt in via Settings.
//
//  Why this exists: iMessage, Safari, and Chromium loaders read
//  SQLite files in other apps' containers. Even though the sandbox
//  already blocks unauthorized reads (the OS denies them at the
//  syscall level), App Store reviewers flag any app that ADVERTISES
//  these capabilities by default. Defaulting OFF + an explicit
//  Settings toggle gated behind a warning satisfies the review
//  criterion ("only read other apps' data when the user explicitly
//  authorized it for this app").
//
//  Persistence: UserDefaults. Cheap, system-managed, survives app
//  updates. No Keychain needed — the flag value isn't a secret.
//

import Foundation
import Observation

/// The three architectures we're evaluating side-by-side. Selecting a
/// mode presets the whole enrichment pipeline; the retrieval/answer
/// stack (RAG + experts + verifier + ledger) is identical across all
/// three — only how much meaning we extract, and WHEN, changes.
public enum SystemMode: String, CaseIterable, Identifiable, Sendable {
    /// System 1 — the original "most diligent" pipeline: eager deep
    /// enrichment (context-prefix on every chunk + memory distillation
    /// per entity) at ingest. Deepest ledger, slowest + most expensive
    /// ingest (~10h/100MB). Full RAG + experts on top, unchanged.
    case fullLLM

    /// System 2 — importance-tiered. Cold data gets cheap rule passes;
    /// only hot/important data gets deep LLM enrichment. (Tiering engine
    /// in progress — currently behaves like ledger-first for cold.)
    case hotWarmCold

    /// System 3 — ledger-first, event-driven. Near-zero-LLM ingest
    /// (rule extraction only), memory warmed on demand, LLM reserved for
    /// query-time interpretation + narration. Gap detection +
    /// investigation templates in progress.
    case ledgerEventDriven

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .fullLLM:          return "Full LLM (deepest, slowest)"
        case .hotWarmCold:      return "Hot / Warm / Cold (tiered)"
        case .ledgerEventDriven: return "Ledger event-driven (fastest)"
        }
    }

    /// Compact label for the always-visible active-mode badge.
    public var shortLabel: String {
        switch self {
        case .fullLLM:           return "Full LLM"
        case .hotWarmCold:       return "Hot / Warm / Cold"
        case .ledgerEventDriven: return "Ledger"
        }
    }

    /// SF Symbol used by the chooser + badge.
    public var symbolName: String {
        switch self {
        case .fullLLM:           return "brain.head.profile"
        case .hotWarmCold:       return "flame"
        case .ledgerEventDriven: return "bolt"
        }
    }

    public var detail: String {
        switch self {
        case .fullLLM:
            return "Original pipeline. Eager deep extraction of every chunk + entity during ingest. Richest ledger up front; ingest can take hours. Full RAG + experts unchanged."
        case .hotWarmCold:
            return "Cheap rule passes for everything; deep LLM only for important/hot data. Balances depth and cost. (Tiering engine still being built.)"
        case .ledgerEventDriven:
            return "Rule-based ingest (near-zero LLM), memory warmed on demand, LLM only at query time. Fastest ingest; history recreated from the structured ledger."
        }
    }

    /// The enrichment policy this mode implies. AppState reads this at
    /// boot to wire the pipeline. The individual FeatureFlags toggles
    /// are advanced overrides; the mode is the master preset.
    public struct EnrichmentPolicy: Sendable {
        public let eagerMemoryDistillation: Bool
        public let contextPrefixBackfill: Bool
        /// System 3 / Stage-2 — one document-card LLM call per file (first
        /// chunk only). Mutually exclusive with `contextPrefixBackfill`
        /// (which already covers every chunk, so the card is redundant).
        public let firstChunkCard: Bool

        public nonisolated init(
            eagerMemoryDistillation: Bool,
            contextPrefixBackfill: Bool,
            firstChunkCard: Bool = false
        ) {
            self.eagerMemoryDistillation = eagerMemoryDistillation
            self.contextPrefixBackfill = contextPrefixBackfill
            self.firstChunkCard = firstChunkCard
        }
    }

    public var policy: EnrichmentPolicy {
        switch self {
        case .fullLLM:
            return .init(eagerMemoryDistillation: true, contextPrefixBackfill: true)
        case .hotWarmCold:
            // Cheap ingest + one document-card call per file; deep LLM only
            // for the hot slice (TierPromoter).
            return .init(eagerMemoryDistillation: false, contextPrefixBackfill: false, firstChunkCard: true)
        case .ledgerEventDriven:
            // SINGLE MODE — minimum LLM. Ingest runs ZERO generative LLM:
            // no per-chunk prefix, no memory distillation, and no per-file
            // document-card call. Rules + embeddings + FTS + ledger only;
            // the LLM is reserved for query-time interpretation (§ "LLM OFF
            // at ingestion" in the evidence-ledger spec).
            return .init(eagerMemoryDistillation: false, contextPrefixBackfill: false, firstChunkCard: false)
        }
    }
}

/// How idle maintenance (background summarization / distillation while
/// the Mac is idle) behaves. User-configurable in Settings.
public enum MaintenanceMode: String, CaseIterable, Identifiable, Sendable {
    /// Never run idle maintenance.
    case off
    /// Ask the user before each pass (a prompt appears when idle).
    case ask
    /// Run automatically and show a status banner on start / stop.
    case notify
    /// Run automatically and silently — no banner, fully hands-off.
    case automatic

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .off:       return "Off"
        case .ask:       return "Ask first"
        case .notify:    return "Automatic + notify"
        case .automatic: return "Automatic (silent)"
        }
    }

    public var detail: String {
        switch self {
        case .off:       return "Never run background maintenance."
        case .ask:       return PlatformWording.device("Prompt me before each pass when my Mac goes idle.")
        case .notify:    return "Run while idle and show a small banner when it starts and stops."
        case .automatic: return "Run while idle, silently — don't show me anything."
        }
    }
}

/// The AI regime the whole answer/topic stack runs under (owner A/B test,
/// 2026-09-20). Two positions plus the implicit off-when-no-model floor:
///   .guided       — AI under our guardrails: every fact cited or rejected,
///                   fact-lock blocks invented numbers, topic-first, budgeted.
///   .unconstrained— AI free: the grounding + fact-lock checks become ADVISORY
///                   (kept + logged, not rejected) so we can see the fluency
///                   ceiling. Such answers are banner-marked and never enter the
///                   verified ledger.
public enum AIMode: String, CaseIterable, Identifiable, Sendable {
    case guided
    case unconstrained

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .guided:        return "Guided (grounded)"
        case .unconstrained: return "Unconstrained (free)"
        }
    }
    public var detail: String {
        switch self {
        case .guided:        return "AI writes answers but every fact must cite a source or it is dropped — grounded and safe (recommended)."
        case .unconstrained: return "AI writes freely; grounding + fact-lock checks only WARN. Fluent but may be wrong — answers are marked and kept out of the saved record."
        }
    }
    /// Guided ENFORCES the grounding gate + fact-lock; unconstrained makes them advisory.
    public var enforcesGrounding: Bool { self == .guided }
    /// AI-42 (owner 2026-11-23): the modes offered. Only guided remains unless the retired path is switched back on.
    public nonisolated static var offered: [AIMode] {
        RetiredPaths.isOn(.unconstrainedAIMode) ? [.guided, .unconstrained] : [.guided]
    }
}

/// AI agent split (owner decision 2026-11-23, docs/AI_AGENT_SPLIT_2026-11-23.md, AI-41..43): AI is mandatory and
/// does ALL the thinking; the app does the exact work. What is no longer required is switched off HERE, reversibly:
/// every path below is OFF unless its key is set to true (`defaults write <bundle-id> kalsmritikosh.retired.<path>
/// -bool YES`). Nothing is deleted — the code stays in place and no user data is touched; an off path simply never runs
/// and never decides. Privacy, consent and erasure guarantees do not depend on any of these switches.
public nonisolated enum RetiredPaths {
    public enum Path: String, CaseIterable, Sendable {
        /// AI-42 — the "unconstrained (free)" AI mode: only guided remains.
        case unconstrainedAIMode
        /// AI-42 — the SystemMode presets (Full LLM / Hot-Warm-Cold engines, TierPromoter, ImportanceScorer).
        case systemPresets
        /// AI-42 — on-device and local generative providers (system language model generation, MLX, Ollama,
        /// LlamaCpp, GGUF files, the model downloader and the model-choice advisor). The CoreML embedder stays.
        case localGenerativeProviders
        /// AI-42 — the old answer stack: MoE council, self-critique, expert-relevance gating and the knowledge
        /// modules aiComposeEveryAnswer / topicSeededComposers / actorComposer / aiSubjectResolution.
        case onDeviceAnswerStack
        /// AI-43 — rule finders as deciders.
        case causalDiscoverer, counterfactualSimulator, ruleContradictions, ruleDrafts
        /// AI-43 — rule relationships, rule contradictions and rule entity kinds written into the case briefing as facts.
        case ruleBriefingFacts
        /// AI-43 — the product modules archiveSelfScore, studioOutputs, contentCreatorPersona.
        case retiredProductModules
        /// AI-47 — the rule answer composers and gates (Slot, Person, Event, Incident, Proceeding, State; the Count, Date,
        /// YesNo, AbsentAttribute, AbsentSubject, IssuingOffice and RecordLine gates; DeterministicEvidenceFallback,
        /// EmailHeaderAnswerer, PassageAnswerSelector, SentenceQuoteComposer) and MasterBrain's answer path that runs them.
        /// Off: Ask answers through the AI agent loop (archive and case), or — no AI set up — shows "Set up AI" and search
        /// results; MasterBrain answers with search results only (its retrieval stays, it composes nothing).
        case ruleAnswerComposers
        /// AI-47 — rule question interpretation as a decider (QuestionShapeRouter, IntentDetector, ComplexityAnalyzer,
        /// DeterministicRouter, AEE missions, LLMQueryClassifier, QueryNaturalParser): off = they refuse, route or reshape
        /// nothing (no small-talk or out-of-scope refusal, no story routing, no question rewriting); the AI interprets.
        case ruleQuestionInterpretation
        /// AI-48 — rule understanding as a decider: money classification by description words, rule method applicability,
        /// the causal-marker verdict, rule name folds (entity merges) and rule events / roles / relationships / fact status
        /// shown as truth. Off: the AI's quote-checked records decide (case_ai_records); the rule output stays a search
        /// index and hints; the app does the exact work (sums, dates, counts).
        case ruleUnderstanding
    }

    /// AI-47 / AI-48 — every retired rule-answering path at once (tests of the retired paths turn these back on).
    public static let ruleAnswering: [Path: Bool] = [.ruleAnswerComposers: true, .ruleQuestionInterpretation: true, .ruleUnderstanding: true]

    public static func key(_ p: Path) -> String { "kalsmritikosh.retired.\(p.rawValue)" }

    /// Accuracy E22 (owner 2026-11-30): inside a cross-check run (`$crossCheck.withValue(true)`), the rule answer composers
    /// run again — ONLY to produce the app's own reading that is shown next to the AI's answer where the AI may be weak (it
    /// said not stated, or the values differ). Nothing else is switched back on: no rule interpretation, refusal or routing,
    /// and the AI's answer is never replaced.
    @TaskLocal public static var crossCheck = false

    /// The switch for that cross-check — OFF unless set to true. Measured on FAIR10's 402 questions (2026-11-30): the rule
    /// composers' "on target" readings were mostly headline sentences that do not answer the question ("£123,000 confiscation
    /// order" for "how much has Cook paid?"; a release title for "who was charged?") and appeared on 32 answers, most of them
    /// questions whose documents do not establish the answer — shown to a person they mislead (the AI-41 finding again). The
    /// app's MECHANICAL fallbacks (sums, per-party money, dates, parts against a whole) stay on; this one is opt-in.
    public static let crossCheckKey = "kalsmritikosh.ruleCrossCheck"
    public static func crossCheckEnabled(defaults: UserDefaults = AppDefaults.store) -> Bool {
        defaults.object(forKey: crossCheckKey) as? Bool ?? false
    }

    /// True only when the person (or a test) explicitly turned the retired path back on.
    public static func isOn(_ p: Path, defaults: UserDefaults = AppDefaults.store) -> Bool {
        #if DEBUG
        if let o = TestOverride.paths?[p] { return o }
        #endif
        if crossCheck, p == .ruleAnswerComposers { return true }
        return defaults.bool(forKey: key(p))
    }

    #if DEBUG
    /// Per-task switches for tests (the ProductModuleFlags.TestOverride pattern): nothing global changes.
    public enum TestOverride {
        @TaskLocal public static var paths: [Path: Bool]?
    }
    #endif
}

/// The single, user-facing AI posture — ONE choice that supersedes the separate
/// "Fully private" privacy switch and the guided/unconstrained AI-mode picker.
/// It is a projection over two stored flags (PrivacyGate.offlineNoLLM + AIMode),
/// so there is exactly one place to choose how much the on-device model may do.
public enum AIRegime: String, CaseIterable, Identifiable, Sendable {
    /// No LLM at all — the capability registry refuses every generative request;
    /// answers and topics are built purely by deterministic rules.
    case fullyPrivate
    /// On-device model, evidence-gated: every AI claim must cite a source or abstain.
    case gated
    /// On-device model, unconstrained: fluent, may go beyond strict citations.
    case free

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .fullyPrivate: return "Fully private — no AI"
        case .gated:        return "AI · evidence-gated (recommended)"
        case .free:         return "AI · free"
        }
    }

    /// Long-form explanation shown under the picker so the choice is unambiguous.
    public var summary: String {
        switch self {
        case .fullyPrivate:
            return "The on-device AI model is never consulted. Everything — answers, topics, summaries — is built from your documents by deterministic rules. Fastest and lowest energy, and the most private. AI-only features below are unavailable and shown greyed."
        case .gated:
            return "Apple's on-device model is used, but only over your own evidence: every AI-written fact must cite a source in your archive or it is dropped, and the answer abstains rather than guess. Nothing is invented. The on-device model itself sends nothing; only Online mode, when you turn it on, sends a case you allow to Anthropic. Recommended."
        case .free:
            return "The on-device model may answer more fluently and reason beyond strict citations. The on-device model itself sends nothing (only Online mode, when on, sends a case you allow), but unconstrained answers are clearly marked and are NOT written into your verified ledger — use it to compare phrasing/coverage against gated mode."
        }
    }

    /// True when the model is allowed at all (gated or free).
    public var allowsAI: Bool { self != .fullyPrivate }
    /// AI-42 (owner 2026-11-23): the regimes offered in Settings — "AI · free" only when the retired unconstrained
    /// mode is switched back on.
    public nonisolated static var offered: [AIRegime] {
        RetiredPaths.isOn(.unconstrainedAIMode) ? [.fullyPrivate, .gated, .free] : [.fullyPrivate, .gated]
    }
}

@MainActor
@Observable
public final class FeatureFlags {
    public static let shared = FeatureFlags()

    /// M1 — the AI regime selector. Default `.guided` (grounded contract). The
    /// setter/getter persist to UserDefaults; a nonisolated reader lets the
    /// answer stack (off the main actor) consult it without a hop.
    public var aiMode: AIMode {
        get { Self.aiModeValue() }
        set { AppDefaults.store.set(newValue.rawValue, forKey: Self.kAIMode) }
    }
    public nonisolated static func aiModeValue() -> AIMode {
        guard let raw = AppDefaults.store.string(forKey: kAIMode),
              let m = AIMode(rawValue: raw) else { return .guided }
        // AI-42 (owner 2026-11-23): unconstrained is switched off — a stored "unconstrained" reads as guided (the
        // stored value is kept, so switching the retired path back on restores it).
        return AIMode.offered.contains(m) ? m : .guided
    }
    public nonisolated static let aiModeKey = kAIMode

    /// The unified AI posture, read from the two underlying flags. Fully-private
    /// wins (offlineNoLLM is the hard master switch); otherwise the AIMode picks
    /// gated vs free.
    public nonisolated static func aiRegimeValue() -> AIRegime {
        if PrivacyGate.shared.offlineNoLLM { return .fullyPrivate }
        return aiModeValue() == .unconstrained ? .free : .gated
    }

    /// Apply a regime by writing BOTH underlying flags atomically-enough for the
    /// UI (they are independent UserDefaults keys). This is the ONLY writer the
    /// Settings UI uses, so the two flags can never drift into a confusing combo.
    public nonisolated static func setAIRegime(_ r: AIRegime) {
        switch r {
        case .fullyPrivate:
            PrivacyGate.shared.offlineNoLLM = true
        case .gated:
            PrivacyGate.shared.offlineNoLLM = false
            AppDefaults.store.set(AIMode.guided.rawValue, forKey: kAIMode)
        case .free:
            PrivacyGate.shared.offlineNoLLM = false
            // AI-42 (owner 2026-11-23): "free" is not offered; asked for anyway, it is guided.
            let mode: AIMode = AIMode.offered.contains(.unconstrained) ? .unconstrained : .guided
            AppDefaults.store.set(mode.rawValue, forKey: kAIMode)
        }
    }

    /// Phase K — iMessage loader (reads ~/Library/Messages/chat.db
    /// when a user-selected folder contains a copy of it). Default
    /// OFF for App Store builds. When the user enables this they're
    /// asked to manually export chat.db to a watched folder first.
    /// Make it easy R1 (owner 2026-12-06: "put all readers on"): ON by default — a copy of a Messages database added to the
    /// app is read as conversations; this Mac's own live store is never read (LiveSystemData). Off only when switched off.
    public var iMessageLoaderEnabled: Bool {
        get { AppDefaults.store.object(forKey: Self.kIMessage) == nil ? true : AppDefaults.store.bool(forKey: Self.kIMessage) }
        set { AppDefaults.store.set(newValue, forKey: Self.kIMessage) }
    }

    /// Phase K — Safari and Chromium history loaders. Same shape as
    /// iMessage: OFF by default, opt-in via Settings, requires the
    /// user to have placed a copy of History.db / History in a
    /// watched folder.
    /// Make it easy R1: ON by default for copies added to the app; this Mac's own live history is never read.
    public var browserHistoryLoaderEnabled: Bool {
        get { AppDefaults.store.object(forKey: Self.kBrowserHistory) == nil ? true : AppDefaults.store.bool(forKey: Self.kBrowserHistory) }
        set { AppDefaults.store.set(newValue, forKey: Self.kBrowserHistory) }
    }

    /// Phase K — WhatsApp / Signal / Slack text-export loader. Plain-
    /// text reading — no Full Disk Access angle — but kept behind a
    /// flag for parity with the other chat-surface loaders so the
    /// Settings UI groups all three under one "personal chat" toggle.
    public var chatExportLoaderEnabled: Bool {
        get {
            // Plain-text exports are safe by default — no system access.
            // Default ON unless the user has explicitly turned them off.
            if AppDefaults.store.object(forKey: Self.kChatExport) == nil { return true }
            return AppDefaults.store.bool(forKey: Self.kChatExport)
        }
        set { AppDefaults.store.set(newValue, forKey: Self.kChatExport) }
    }

    /// SINGLE MODE (2026-07-08): the three-mode selector has been collapsed to
    /// one — the minimum-LLM, ledger-first pipeline from the evidence-ledger
    /// spec. Ingest runs zero generative LLM (rules + embeddings + FTS only);
    /// the LLM is reserved for query-time interpretation. Resolution is PINNED
    /// to `.ledgerEventDriven` regardless of any stored value, so the app can
    /// only ever run the minimum-LLM system. The setter is retained but inert.
    public var systemMode: SystemMode {
        get { .ledgerEventDriven }
        set { /* single-mode: selection is fixed to the minimum-LLM system */ }
    }

    /// Thread-safe read for non-main-actor contexts — also pinned.
    public nonisolated static func systemModeValue() -> SystemMode {
        .ledgerEventDriven
    }

    /// Mixture-of-Experts gating. When on (default), the expert executor
    /// skips domain experts with no supporting evidence for a query instead
    /// of always running all seven. Reversible; falls back to all experts
    /// whenever selection is inconclusive.
    public var expertRelevanceGating: Bool {
        get {
            if AppDefaults.store.object(forKey: Self.kExpertGating) == nil { return true }
            return AppDefaults.store.bool(forKey: Self.kExpertGating)
        }
        set { AppDefaults.store.set(newValue, forKey: Self.kExpertGating) }
    }

    /// Thread-safe read for the non-main-actor expert executor.
    public nonisolated static func expertRelevanceGatingValue() -> Bool {
        // AI-42 (owner 2026-11-23): the old on-device answer stack is switched off.
        guard RetiredPaths.isOn(.onDeviceAnswerStack) else { return false }
        if AppDefaults.store.object(forKey: kExpertGating) == nil { return true }
        return AppDefaults.store.bool(forKey: kExpertGating)
    }

    /// "Apple AI is the brain": when on (default), the resolved generative
    /// model composes the FINAL answer prose from the experts' verified
    /// findings. Auto-inert when no model resolves (offline / no-LLM), where
    /// the deterministic expert render is used instead. Switchable in code.
    public var llmAnswerSynthesis: Bool {
        get {
            if AppDefaults.store.object(forKey: Self.kLLMSynthesis) == nil { return true }
            return AppDefaults.store.bool(forKey: Self.kLLMSynthesis)
        }
        set { AppDefaults.store.set(newValue, forKey: Self.kLLMSynthesis) }
    }

    public nonisolated static func llmAnswerSynthesisValue() -> Bool {
        // AI-42 (owner 2026-11-23): AI is mandatory — Full power / Lightning no longer switches the AI off.
        if AppDefaults.store.object(forKey: kLLMSynthesis) == nil { return true }
        return AppDefaults.store.bool(forKey: kLLMSynthesis)
    }

    /// ENGINE POWER (owner request 2026-08-16). Full power (default) = the
    /// complete stack: embeddings, vector search, reranking, and on-device
    /// AI. Lightning = the deterministic layers alone (structure + FTS) —
    /// fastest, lowest energy; answers stay evidence-cited. The flip is
    /// instant and lossless: the embedding drain idles (resumes exactly
    /// where it left off when Full power returns), the vector layer skips,
    /// the reranker turns off, and every LLM value getter reads false —
    /// stored per-feature preferences are untouched.
    public var fullPowerMode: Bool {
        get { Self.fullPowerModeValue() }
        set { AppDefaults.store.set(newValue, forKey: Self.kFullPower) }
    }

    public nonisolated static func fullPowerModeValue() -> Bool {
        if AppDefaults.store.object(forKey: kFullPower) == nil { return true }
        return AppDefaults.store.bool(forKey: kFullPower)
    }

    /// GK (owner decision, pre-HOLD-2) — the General-Knowledge Lane: after
    /// the archive lane refuses, a separately BANNER-MARKED block may answer
    /// from the on-device AI's general knowledge — never entering the ledger,
    /// evidence, exports, or the sealed envelope. Default ON (owner decision
    /// 2026-09-27, replacing the earlier default-OFF self-ruling); the banner
    /// law keeps the block unmistakably separate from archive answers.
    public var generalKnowledgeLane: Bool {
        get { Self.generalKnowledgeLaneValue() }
        set { AppDefaults.store.set(newValue, forKey: Self.kGeneralKnowledgeLane) }
    }
    public nonisolated static func generalKnowledgeLaneValue(in defaults: UserDefaults = AppDefaults.store) -> Bool {
        if EvidenceOnlyRelease.enforced { return false }   // evidence-only release: no AI-written block
        if defaults.object(forKey: kGeneralKnowledgeLane) == nil { return true }
        return defaults.bool(forKey: kGeneralKnowledgeLane)
    }

    /// SURFACE STYLE (owner request 2026-08-22). When ON, analytic jobs present
    /// the previous CLASSIC launchers (the fixed Analyze-phase buttons) instead
    /// of the newer catalog-driven studio launchers. Default OFF (new studios).
    /// The switch is instant and lossless — both surfaces stay available.
    public var preferClassicSurfaces: Bool {
        get { Self.preferClassicSurfacesValue() }
        set { AppDefaults.store.set(newValue, forKey: Self.kPreferClassicSurfaces) }
    }
    public nonisolated static func preferClassicSurfacesValue() -> Bool {
        AppDefaults.store.bool(forKey: kPreferClassicSurfaces)   // default false
    }
    /// The UserDefaults key, exposed so SwiftUI views can bind it via @AppStorage
    /// (keeping the Settings toggle and the affected surfaces reactive + in sync).
    public nonisolated static var preferClassicSurfacesKey: String { kPreferClassicSurfaces }

    /// MoE depth: after the brain drafts an answer, a critic pass checks it
    /// against the experts' findings and a refine pass fixes any gaps
    /// (draft → self-critique → refine). Raises faithfulness at ~2-3× the
    /// LLM calls. Default on; auto-inert offline. Switchable in code.
    public var llmSelfCritique: Bool {
        get {
            if AppDefaults.store.object(forKey: Self.kLLMSelfCritique) == nil { return true }
            return AppDefaults.store.bool(forKey: Self.kLLMSelfCritique)
        }
        set { AppDefaults.store.set(newValue, forKey: Self.kLLMSelfCritique) }
    }

    public nonisolated static func llmSelfCritiqueValue() -> Bool {
        // AI-42 (owner 2026-11-23): the old on-device answer stack is switched off (and Lightning no longer decides).
        guard RetiredPaths.isOn(.onDeviceAnswerStack) else { return false }
        if AppDefaults.store.object(forKey: kLLMSelfCritique) == nil { return true }
        return AppDefaults.store.bool(forKey: kLLMSelfCritique)
    }

    /// CONFORMANCE STYLE (owner request 2026-08-25). When ON, the findings
    /// handoff presents the PREVIOUS classic conformance readout exactly as it
    /// shipped (recorded gates + one summary label, no attestation, no seal).
    /// Default OFF = the strict Level-1 assessment: typed fail-closed rules,
    /// reviewer attestation, frozen Sutra snapshot, signed seal, persisted per
    /// run. The flip is instant and lossless — both readouts stay available
    /// and neither deletes the other's records.
    public var classicConformance: Bool {
        get { Self.classicConformanceValue() }
        set { AppDefaults.store.set(newValue, forKey: Self.kClassicConformance) }
    }
    public nonisolated static func classicConformanceValue() -> Bool {
        AppDefaults.store.bool(forKey: kClassicConformance)   // default false = strict
    }
    /// The UserDefaults key, exposed so views can bind it via @AppStorage.
    public nonisolated static var classicConformanceKey: String { kClassicConformance }

    /// CUSTOM PROTOCOL STUDIO (roadmap 2.0, owner request 2026-08-25: build it,
    /// ship it OFF). When ON, the Compliance Board offers authoring: draft an
    /// organization's own constitution from SOP text (AI drafts only — humans
    /// structure, compile, test, sign), exported/registered as a signed offline
    /// pack with a self-authored/organization assurance label. Default ON since AUTO-14 (2026-11-22).
    public var customProtocolStudio: Bool {
        get { Self.customProtocolStudioValue() }
        set { AppDefaults.store.set(newValue, forKey: Self.kCustomProtocolStudio) }
    }
    public nonisolated static func customProtocolStudioValue() -> Bool {
        // Unified path AUTO-14 (owner 2026-11-22) — not tested yet. ON by default (was OFF); an explicit OFF is kept.
        (AppDefaults.store.object(forKey: kCustomProtocolStudio) as? Bool) ?? true
    }
    public nonisolated static var customProtocolStudioKey: String { kCustomProtocolStudio }

    /// Mixtral-style MoE emulation: a top-k gate selects specialist
    /// "super-experts" that deliberate IN PARALLEL over the evidence, and
    /// their perspectives feed the answer draft. Default on; auto-inert
    /// offline. Switchable in code.
    public var moeCouncil: Bool {
        get {
            if AppDefaults.store.object(forKey: Self.kMoECouncil) == nil { return true }
            return AppDefaults.store.bool(forKey: Self.kMoECouncil)
        }
        set { AppDefaults.store.set(newValue, forKey: Self.kMoECouncil) }
    }

    public nonisolated static func moeCouncilValue() -> Bool {
        // AI-42 (owner 2026-11-23): the MoE council (ExpertCouncil) is switched off (and Lightning no longer decides).
        guard RetiredPaths.isOn(.onDeviceAnswerStack) else { return false }
        if AppDefaults.store.object(forKey: kMoECouncil) == nil { return true }
        return AppDefaults.store.bool(forKey: kMoECouncil)
    }

    /// Whether the user has EXPLICITLY chosen a system mode. False on a
    /// fresh install, which triggers the first-run mode chooser before the
    /// engine boots. Set true the first time the user picks a mode.
    public var systemModeChosen: Bool {
        // Single-mode: there is nothing to choose, so the first-run mode
        // chooser is always considered satisfied.
        get { true }
        set { AppDefaults.store.set(newValue, forKey: Self.kSystemModeChosen) }
    }

    /// Ledger-AI v28 — global context-prefix backfill. OFF by default.
    ///
    /// When enabled, the backfiller writes `context_prefix` AND re-embeds
    /// the chunk's vector from `prefix + text`, so the LLM work improves
    /// semantic retrieval (not just a text column). It stays opt-in
    /// because it's LLM-heavy — best reserved for hot/pinned data or a
    /// deliberate overnight sweep.
    ///
    /// Default OFF means a fresh archive stays fully FTS + entity +
    /// event searchable immediately without the LLM prefix sweep on the
    /// critical path.
    public var contextPrefixBackfillEnabled: Bool {
        get { AppDefaults.store.bool(forKey: Self.kContextPrefixBackfill) }
        set { AppDefaults.store.set(newValue, forKey: Self.kContextPrefixBackfill) }
    }

    /// OCR images during ingest. Default ON. Apple Vision OCR runs on the
    /// Neural Engine and SERIALIZES, so it's the dominant ingest cost when an
    /// archive has many images (e.g. email attachments). Turning it OFF gives
    /// much faster ingest when image text isn't needed. (Spec calls for
    /// per-folder OCR opt-in; this is the global switch users can toggle.)
    public var ocrDuringIngest: Bool {
        get { (AppDefaults.store.object(forKey: Self.kOCRDuringIngest) as? Bool) ?? true }
        set { AppDefaults.store.set(newValue, forKey: Self.kOCRDuringIngest) }
    }

    /// Thread-safe read for the OCR gate from non-main-actor parser contexts.
    /// UserDefaults is thread-safe, so no actor hop is needed.
    public nonisolated static func ocrDuringIngestValue() -> Bool {
        (AppDefaults.store.object(forKey: kOCRDuringIngest) as? Bool) ?? true
    }

    /// Idle-maintenance mode. Default `.automatic` (owner decision 2026-09-20 —
    /// "put the AI on as default"): while the Mac is idle the app silently runs
    /// the derived-layer builders — dedup, minimized topics, summaries, history,
    /// gap/contradiction recalc — and, when a reasoning model is available (Apple
    /// Intelligence on), polishes topic/story prose. The builders themselves are
    /// deterministic, so this runs safely even with no model; the LLM is only an
    /// optional polish. Users can switch to Notify / Ask / Off in Settings.
    public var maintenanceMode: MaintenanceMode {
        get {
            guard let raw = AppDefaults.store.string(forKey: Self.kMaintenanceMode),
                  let mode = MaintenanceMode(rawValue: raw) else { return .automatic }
            return mode
        }
        set { AppDefaults.store.set(newValue.rawValue, forKey: Self.kMaintenanceMode) }
    }

    /// Minutes the Mac must be idle before a maintenance pass may begin.
    /// Default 2. Range enforced by the Settings picker.
    public var maintenanceIdleMinutes: Int {
        get {
            let v = AppDefaults.store.object(forKey: Self.kMaintenanceIdleMinutes) as? Int
            return v ?? 2
        }
        set { AppDefaults.store.set(newValue, forKey: Self.kMaintenanceIdleMinutes) }
    }

    /// Thread-safe read of the idle-minutes setting for use from
    /// non-main-actor contexts (the scheduler's @Sendable closure).
    /// UserDefaults is thread-safe, so this needs no actor hop.
    public nonisolated static func maintenanceIdleMinutesValue() -> Int {
        (AppDefaults.store.object(forKey: kMaintenanceIdleMinutes) as? Int) ?? 2
    }

    /// Ledger-first LLM reduction. OFF by default: no per-subject memory
    /// distillation during ingest — the single biggest ingest LLM saving
    /// (the "Distilled memory for …" storm in the logs). Answers still
    /// come from the ledger layers below memory (events, entities,
    /// timeline, FTS). Turn ON to eagerly pre-warm memory during ingest.
    /// Takes effect on next app launch.
    public var ingestTimeMemoryDistillation: Bool {
        get { AppDefaults.store.bool(forKey: Self.kIngestDistill) }
        set { AppDefaults.store.set(newValue, forKey: Self.kIngestDistill) }
    }

    /// EV-005 — managed evidence vault mode. IN-02 (smart-map S2, 2026-11-08; SHIP_DECISIONS agent decision):
    /// ON by default — each ingested file's bytes are ALSO kept in the local content-addressed vault (sealed with
    /// a key derived from the ledger key), so every cited source version can be reopened byte-for-byte even after
    /// the original is moved, edited or replaced. Identical files are stored once; Settings shows the vault's size.
    /// A person may turn it OFF (reference mode: bookmark + hash + derived evidence only); an explicit choice is
    /// kept. Takes effect for files ingested while enabled.
    public var managedEvidenceMode: Bool {
        get { Self.managedEvidenceModeValue() }
        set { AppDefaults.store.set(newValue, forKey: Self.kManagedEvidence) }
    }

    /// Thread-safe read for the non-main-actor ingest path. Unset = ON (the IN-02 default).
    public nonisolated static func managedEvidenceModeValue() -> Bool {
        (AppDefaults.store.object(forKey: kManagedEvidence) as? Bool) ?? true
    }

    // MARK: - Storage keys

    private nonisolated static let kAIMode                 = "kalsmritikosh.feature.aiMode"
    private nonisolated static let kFullPower              = "kalsmritikosh.feature.fullPower"
    private nonisolated static let kPreferClassicSurfaces  = "kalsmritikosh.feature.preferClassicSurfaces"
    private nonisolated static let kClassicConformance     = "kalsmritikosh.feature.classicConformance.enabled"
    private nonisolated static let kCustomProtocolStudio   = "kalsmritikosh.feature.customProtocolStudio.enabled"
    private nonisolated static let kSystemMode             = "kalsmritikosh.feature.systemMode"
    private nonisolated static let kSystemModeChosen       = "kalsmritikosh.feature.systemModeChosen"
    private nonisolated static let kGeneralKnowledgeLane   = "kalsmritikosh.feature.generalKnowledgeLane"
    private nonisolated static let kExpertGating           = "kalsmritikosh.feature.expertRelevanceGating"
    private nonisolated static let kLLMSynthesis           = "kalsmritikosh.feature.llmAnswerSynthesis"
    private nonisolated static let kLLMSelfCritique        = "kalsmritikosh.feature.llmSelfCritique"
    private nonisolated static let kMoECouncil             = "kalsmritikosh.feature.moeCouncil"
    private nonisolated static let kMaintenanceMode        = "kalsmritikosh.feature.maintenance.mode"
    private nonisolated static let kMaintenanceIdleMinutes = "kalsmritikosh.feature.maintenance.idleMinutes"
    private static let kIngestDistill    = "kalsmritikosh.feature.ingestTimeMemoryDistillation.enabled"
    private static let kIMessage         = "kalsmritikosh.feature.imessageLoader.enabled"
    private static let kBrowserHistory   = "kalsmritikosh.feature.browserHistory.enabled"
    private static let kChatExport       = "kalsmritikosh.feature.chatExport.enabled"
    private static let kContextPrefixBackfill = "kalsmritikosh.feature.contextPrefixBackfill.enabled"
    private nonisolated static let kOCRDuringIngest  = "kalsmritikosh.feature.ocrDuringIngest.enabled"
    private nonisolated static let kManagedEvidence  = "kalsmritikosh.feature.managedEvidenceMode.enabled"
}
