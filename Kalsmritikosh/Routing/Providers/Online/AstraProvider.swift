//
//  AstraProvider.swift
//  Kalsmritikosh
//
//  W6 (owner 2026-12-18, evidence-reading work order; OCR and Astra brief §4) — the GPT-6.3 Astra provider choice,
//  MOCK ONLY. Owner decision, verbatim: "Build the Astra provider choice and Responses-API adapter behind an
//  off-by-default switch, tested only with mock replies on the Mac. No network calls, no case data sent, no disclosure
//  changes until you approve a pilot."
//
//  Why a separate type and not a fifth `OnlineProviderKind` case: `OnlineProviderKind` is the stored Online choice
//  (OnlineSettings.kind, Codable by raw value) and every live send path, consent sheet and estimate switches on it —
//  several with a `default:` branch outside Routing that would silently treat an Astra choice as an own Claude key. A
//  distinct type cannot be stored as the Online provider, cannot reach OnlineCloudProvider, the legacy request builder or
//  the network helper, and so cannot reactivate the retired OpenAI choice (OnlineSettings.migrateRetiredProvider still
//  moves a stored `openai` away). Model names live here by the capability-discipline rule (Routing/Providers).
//
//  Nothing in this file touches the network. The network helper's allow-list is unchanged (api.openai.com stays closed).
//

import Foundation

// MARK: - The switch

/// The off-by-default switch for the Astra mock adapter. Not shown in Settings. In a release build it is a constant
/// `false` (compiled out); in a debug build it is read from a local default that nothing in the app sets (tests pass
/// their own value or a scratch defaults suite).
public nonisolated enum AstraPilotSwitch {
    static let defaultsKey = "kalsmritikosh.online.astraMockPilot"

    public static var isOn: Bool { isOn(in: .standard) }

    static func isOn(in defaults: UserDefaults) -> Bool {
        #if DEBUG
        return defaults.bool(forKey: defaultsKey)
        #else
        return false
        #endif
    }
}

// MARK: - The provider choice

public nonisolated enum AstraProvider {
    /// The one model this choice asks for. A reply naming another model is refused (AstraResponseParser).
    public static let modelID = "gpt-6.3-astra"
    /// The provider's API host. NOT in `OnlineProviderKind.allowedHosts` nor the network helper's list: nothing is sent.
    public static let host = "api.openai.com"
    /// Responses API (not Chat Completions, not the Claude Messages API).
    public static let path = "/v1/responses"
    /// The provider name carried in usage and provenance records.
    public static let providerName = "openai"
    /// The destination a case permission is bound to (CaseReadPermissionStore's `destination`): distinct from every
    /// `OnlineProviderKind.rawValue`, so a permission given for Claude (own key or AI plan) never covers Astra.
    public static let consentDestination = "openai-astra"
    /// Its own Keychain account name, if a key is ever stored: never the Anthropic account, so a Claude key is never
    /// read, copied or sent for Astra. (No key is stored or read in this build: the adapter takes the key it is given.)
    public static let keychainAccount = "openai-astra"
    /// The version of the request this adapter builds; part of every reading's provenance.
    public static let requestVersion = "astra-responses-v1"

    /// The model ID asked for must be exactly `modelID` (trimmed); anything else is refused before a request exists.
    public static func isValidRequestedModel(_ model: String) -> Bool {
        model.trimmingCharacters(in: .whitespacesAndNewlines) == modelID
    }

    /// The model the reply names must be `modelID` or one of its dated snapshots ("gpt-6.3-astra-2026-12-01").
    public static func isValidAnsweringModel(_ model: String) -> Bool {
        if model == modelID { return true }
        guard model.hasPrefix(modelID + "-") else { return false }
        let suffix = model.dropFirst(modelID.count + 1)
        return suffix.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }

    /// Offered only when the switch is on and the App Store country does not block Online AI. Never offered in a
    /// release build (the switch is compiled out), never in Settings' provider picker (it is not an OnlineProviderKind),
    /// and offering it changes no default.
    public static func isOffered(switchOn: Bool = AstraPilotSwitch.isOn) -> Bool {
        switchOn && !AIRegion.isBlocked
    }
}

// MARK: - Which transports exist, and document eligibility

/// The transports the Astra adapter can be given. Only the offline mock exists: there is no HTTP transport in this
/// build (not implemented — the owner approves a pilot first). A future real transport would be a new case here, and
/// `AstraDocumentEligibility` refuses every case but `.mockOffline` until then.
public nonisolated enum AstraTransportKind: String, Sendable, Equatable {
    case mockOffline
}

public nonisolated enum AstraDocumentEligibility {
    /// nil when case material may be handed to the Astra adapter: only with the switch on AND the offline mock
    /// transport (nothing leaves the Mac). `OnlineProviderKind.openai.mayReceiveDocuments` stays false regardless.
    public static func refusal(switchOn: Bool = AstraPilotSwitch.isOn, transport: AstraTransportKind) -> String? {
        guard switchOn else { return "GPT-6.3 Astra is not offered in this release — no document text was sent." }
        guard transport == .mockOffline else { return "GPT-6.3 Astra is approved only for offline mock replies — no document text was sent." }
        return nil
    }
}

// MARK: - Consent binding

/// What a case permission is bound to when Astra would read the documents (CaseReadPermissionStore's destination and
/// account closures). Changing provider (Claude ↔ Astra), model, or key asks again — the store's own semantics.
public nonisolated enum AstraConsentIdentity {
    public static var destination: String { AstraProvider.consentDestination }
    public static func account(model: String, apiKey: String?) -> (model: String?, credentialDigest: String?) {
        (model, CaseReadPermission.credentialDigest(apiKey))
    }
}

// MARK: - Provenance

/// Who produced a reading or answer through the Astra adapter. Recorded by the adapter itself from the request it built
/// and the reply it parsed — never copied from an earlier reading.
public nonisolated struct AstraProvenance: Sendable, Equatable, Codable {
    public let provider: String          // "openai"
    public let requestedModel: String    // always AstraProvider.modelID
    public let answeringModel: String    // the reply's own `model` field (validated)
    public let responseID: String        // the reply's `id`
    public let requestVersion: String    // AstraProvider.requestVersion
    public let transport: String         // AstraTransportKind.rawValue
    public let imageLabels: [String]     // the labelled page images the request carried, in order
    public let imageSHA256: [String]     // their digests, same order
    public let receivedAt: Date

    /// The value to store in a reading's `model` column (AIPageReadingRepository.record(model:)): provider-qualified so
    /// it can never be confused with a Claude model name ("openai/gpt-6.3-astra-2026-12-01").
    public var storedModelLabel: String { provider + "/" + answeringModel }

    /// Whether a stored reading may be reused as Astra output: only a reading whose recorded model is an Astra label.
    /// An earlier Claude (Opus) transcription is never relabelled or reused as Astra output.
    public static func mayReuseAsAstra(storedModel: String) -> Bool {
        let prefix = AstraProvider.providerName + "/"
        guard storedModel.hasPrefix(prefix) else { return false }
        return AstraProvider.isValidAnsweringModel(String(storedModel.dropFirst(prefix.count)))
    }
}

// MARK: - Cost estimate (tests and mocks only for now)

/// The model's list prices and token facts. Deliberately has NO built-in values: the owner confirms the published
/// prices before a pilot (no invented numbers). Tests pass their own table; with no table there is no estimate.
public nonisolated struct AstraPriceTable: Sendable, Equatable {
    public let inputPerMillionUSD: Double
    public let cachedInputPerMillionUSD: Double
    public let outputPerMillionUSD: Double
    /// Tokens one page image costs at the detail level sent (the provider's figure, not Claude's AIPricing.imageTokens).
    public let tokensPerImage: Int
    /// Characters per token for the estimate (the provider's tokenizer, not the Claude assumption).
    public let charactersPerToken: Double
    public init(inputPerMillionUSD: Double, cachedInputPerMillionUSD: Double, outputPerMillionUSD: Double,
                tokensPerImage: Int, charactersPerToken: Double) {
        self.inputPerMillionUSD = inputPerMillionUSD; self.cachedInputPerMillionUSD = cachedInputPerMillionUSD
        self.outputPerMillionUSD = outputPerMillionUSD; self.tokensPerImage = tokensPerImage; self.charactersPerToken = charactersPerToken
    }
}

/// The app's own hard limits on one Astra request (policy, not model facts).
public nonisolated enum AstraLimits {
    /// The most reply tokens one request may ask for (the same ceiling the other builders use).
    public static let maxOutputTokens = 16_000
    /// The fewest reply tokens a request asks for.
    public static let minOutputTokens = 256
    /// The most page images in one request (the same 40-page ceiling as the page-picture reader).
    public static let maxImages = 40
    /// The most a single request's "at most" estimate may come to; above it the request is not built.
    public static let maxEstimatedUSDPerRequest = 5.0
}

public nonisolated enum AstraCostEstimate {

    public struct Estimate: Sendable, Equatable {
        public let inputTokens: Int
        public let maxOutputTokens: Int
        public let atMostUSD: Double
    }

    public enum LimitError: Error, Equatable, LocalizedError {
        case tooManyImages(Int), overCeiling(Double)
        public var errorDescription: String? {
            switch self {
            case .tooManyImages(let n): return "Too many page images for one request (\(n); at most \(AstraLimits.maxImages)) — nothing was sent."
            case .overCeiling(let usd): return String(format: "The request could cost up to $%.2f, above the $%.2f limit per request — nothing was sent.", usd, AstraLimits.maxEstimatedUSDPerRequest)
            }
        }
    }

    /// The "at most" estimate of one request, or a limit error. nil when no price table is given (the app has none yet).
    public static func estimate(prices: AstraPriceTable?, instructions: String?, text: String, imageCount: Int,
                                maxOutputTokens: Int, ceilingUSD: Double = AstraLimits.maxEstimatedUSDPerRequest) throws -> Estimate? {
        guard imageCount <= AstraLimits.maxImages else { throw LimitError.tooManyImages(imageCount) }
        guard let prices, prices.charactersPerToken > 0 else { return nil }
        let chars = (instructions?.count ?? 0) + text.count
        let input = Int((Double(chars) / prices.charactersPerToken).rounded(.up)) + imageCount * prices.tokensPerImage
        let out = AstraRequestBuilder.clampedOutputTokens(maxOutputTokens)
        let usd = Double(input) * prices.inputPerMillionUSD / 1_000_000 + Double(out) * prices.outputPerMillionUSD / 1_000_000
        guard usd <= ceilingUSD else { throw LimitError.overCeiling(usd) }
        return Estimate(inputTokens: input, maxOutputTokens: out, atMostUSD: usd)
    }

    /// What the reply's own usage actually cost (cached input at its own rate; reasoning tokens are output tokens).
    public static func actualUSD(_ usage: AstraUsage, prices: AstraPriceTable) -> Double {
        let uncached = max(0, usage.inputTokens - usage.cachedInputTokens)
        return Double(uncached) * prices.inputPerMillionUSD / 1_000_000
            + Double(usage.cachedInputTokens) * prices.cachedInputPerMillionUSD / 1_000_000
            + Double(usage.outputTokens) * prices.outputPerMillionUSD / 1_000_000
    }

    public struct Reconciliation: Sendable, Equatable {
        public let estimatedUSD: Double
        public let actualUSD: Double
        /// The reply cost more than the "at most" estimate — a defect in the estimate, recorded, never hidden.
        public let exceededEstimate: Bool
        /// The reply's totals do not add up (total ≠ input + output) — the usage is not trusted for billing.
        public let usageInconsistent: Bool
    }

    public static func reconcile(_ estimate: Estimate, usage: AstraUsage, prices: AstraPriceTable) -> Reconciliation {
        let actual = actualUSD(usage, prices: prices)
        return Reconciliation(estimatedUSD: estimate.atMostUSD, actualUSD: actual,
                              exceededEstimate: actual > estimate.atMostUSD + 1e-9,
                              usageInconsistent: !usage.isConsistent || usage.outputTokens > estimate.maxOutputTokens)
    }
}
