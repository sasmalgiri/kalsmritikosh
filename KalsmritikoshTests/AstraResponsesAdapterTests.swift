//
//  AstraResponsesAdapterTests.swift
//  KalsmritikoshTests
//
//  W6 (owner 2026-12-18) — GPT-6.3 Astra provider choice and Responses-API adapter, MOCK ONLY: request shape, reply
//  parsing (completed / refusal / incomplete / failed / HTTP errors / rate limit), cancellation, deadline, usage
//  reconciliation, the off switch, document eligibility, the retired OpenAI choice, consent binding and provenance.
//  No network: every send goes through AstraMockTransport, which has no networking code (`networkCalls` is 0).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Astra Responses adapter (W6, mock only)")
struct AstraResponsesAdapterTests {

    static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02])
    static let png = Data([0x89, 0x50, 0x4E, 0x47])
    static let prices = AstraPriceTable(inputPerMillionUSD: 2, cachedInputPerMillionUSD: 0.5, outputPerMillionUSD: 10,
                                        tokensPerImage: 1_000, charactersPerToken: 4)

    static func reply(_ status: Int, _ json: String, retryAfter: Double? = nil) -> AstraHTTPReply {
        AstraHTTPReply(status: status, body: Data(json.utf8), retryAfter: retryAfter)
    }

    static func completed(_ text: String, model: String = "gpt-6.3-astra-2026-12-01", usage: String = #"{"input_tokens":1200,"input_tokens_details":{"cached_tokens":200},"output_tokens":300,"output_tokens_details":{"reasoning_tokens":100},"total_tokens":1500}"#) -> String {
        let array = String(data: (try? JSONSerialization.data(withJSONObject: [text])) ?? Data("[\"\"]".utf8), encoding: .utf8) ?? "[\"\"]"
        let escaped = array.dropFirst().dropLast()
        return #"{"id":"resp_1","object":"response","status":"completed","model":"\#(model)","output":[{"type":"reasoning","summary":[]},{"type":"message","role":"assistant","content":[{"type":"output_text","text":\#(escaped)}]}],"usage":\#(usage)}"#
    }

    static func pageInput(_ labels: [String] = ["page 1", "page 2"]) -> AstraInput {
        AstraInput(instructions: "Read each page exactly.", text: "Transcribe the labelled pages.",
                   images: labels.enumerated().map { OutboundImage(mediaType: $0.offset.isMultiple(of: 2) ? "image/jpeg" : "image/png",
                                                                   data: $0.offset.isMultiple(of: 2) ? jpeg : png, label: $0.element) },
                   schema: .pageReading, maxOutputTokens: 4_000, carriesCaseMaterial: true)
    }

    static func adapter(_ transport: AstraMockTransport, on: Bool = true, deadline: Duration = .seconds(120)) -> AstraResponsesAdapter {
        AstraResponsesAdapter(transport: transport, switchOn: { on }, deadline: deadline)
    }

    // MARK: Request shape

    @Test("Request: Responses API, the Astra model, store false, labelled image parts, JSON schema, no Claude fields")
    func requestShape() throws {
        let req = try AstraRequestBuilder.build(Self.pageInput(), model: "gpt-6.3-astra", apiKey: "sk-astra-test")
        #expect(req.url == "https://api.openai.com/v1/responses" && req.method == "POST")
        #expect(req.headers["authorization"] == "Bearer sk-astra-test")
        #expect(req.headers["x-api-key"] == nil && req.headers["anthropic-version"] == nil && req.headers["anthropic-beta"] == nil)
        let body = try #require(try JSONSerialization.jsonObject(with: req.body) as? [String: Any])
        #expect(body["model"] as? String == "gpt-6.3-astra")
        #expect(body["store"] as? Bool == false)
        #expect(body["max_output_tokens"] as? Int == 4_000)
        #expect(body["instructions"] as? String == "Read each page exactly.")
        #expect(body["truncation"] as? String == "disabled")
        #expect((body["tools"] as? [Any])?.isEmpty == true)
        for claudeField in ["max_tokens", "messages", "system", "fallbacks", "thinking", "max_completion_tokens"] {
            #expect(body[claudeField] == nil, "no \(claudeField)")
        }
        let input = try #require(body["input"] as? [[String: Any]])
        #expect(input.count == 1 && input[0]["role"] as? String == "user")
        let parts = try #require(input[0]["content"] as? [[String: Any]])
        #expect(parts.map { $0["type"] as? String } == ["input_text", "input_image", "input_text", "input_image", "input_text"])
        #expect(parts[0]["text"] as? String == "Page image label: page 1")
        #expect(parts[1]["image_url"] as? String == "data:image/jpeg;base64," + Self.jpeg.base64EncodedString())
        #expect(parts[2]["text"] as? String == "Page image label: page 2")
        #expect(parts[3]["image_url"] as? String == "data:image/png;base64," + Self.png.base64EncodedString())
        #expect(parts[4]["text"] as? String == "Transcribe the labelled pages.")
        let format = try #require((body["text"] as? [String: Any])?["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema" && format["name"] as? String == "page_reading" && format["strict"] as? Bool == true)
        #expect((format["schema"] as? [String: Any])?["required"] as? [String] == ["pages"])
    }

    @Test("Request refused before it exists: wrong model, audio, unlabelled or duplicate pages, too many pages; budget clamped")
    func requestValidation() throws {
        for bad in ["gpt-6.3", "claude-opus-5-5", "gpt-6.3-astra-mini", ""] {
            #expect(throws: AstraError.invalidModel(bad)) { try AstraRequestBuilder.build(Self.pageInput(), model: bad, apiKey: "k") }
        }
        #expect(AstraProvider.isValidRequestedModel(" gpt-6.3-astra "))
        #expect(AstraProvider.isValidAnsweringModel("gpt-6.3-astra-2026-12-01") && !AstraProvider.isValidAnsweringModel("gpt-6.3-astra-mini"))
        let audio = AstraInput(instructions: nil, text: "t", images: [OutboundImage(mediaType: "audio/m4a", data: Data([1]), label: "a")],
                               maxOutputTokens: 100, carriesCaseMaterial: true)
        #expect(throws: AstraError.unsupportedMedia("audio/m4a")) { try AstraRequestBuilder.build(audio, model: AstraProvider.modelID, apiKey: "k") }
        #expect(throws: AstraError.badImageLabel(" ")) { try AstraRequestBuilder.build(Self.pageInput(["page 1", " "]), model: AstraProvider.modelID, apiKey: "k") }
        #expect(throws: AstraError.badImageLabel("page 1")) { try AstraRequestBuilder.build(Self.pageInput(["page 1", "page 1"]), model: AstraProvider.modelID, apiKey: "k") }
        let many = Self.pageInput((1...41).map { "page \($0)" })
        #expect(throws: AstraError.limit(.tooManyImages(41))) { try AstraRequestBuilder.build(many, model: AstraProvider.modelID, apiKey: "k") }
        #expect(AstraRequestBuilder.clampedOutputTokens(1) == 256 && AstraRequestBuilder.clampedOutputTokens(99_999) == 16_000)
        let textOnly = AstraInput(instructions: nil, text: "Q", maxOutputTokens: 1_000, carriesCaseMaterial: false)
        let body = try #require(try JSONSerialization.jsonObject(with: AstraRequestBuilder.build(textOnly, model: AstraProvider.modelID, apiKey: "k").body) as? [String: Any])
        #expect(body["text"] == nil && body["instructions"] == nil && body["store"] as? Bool == false)
    }

    // MARK: Parsing

    @Test("Parse: completed with reasoning items and usage; schema checked; page labels must be ones that were sent")
    func parseCompleted() throws {
        let json = #"{"pages":[{"label":"page 1","text":"Invoice 44","unreadable":false},{"label":"page 2","text":"","unreadable":true}]}"#
        let parsed = try AstraResponseParser.parse(Self.reply(200, Self.completed(json)), schema: .pageReading)
        #expect(parsed.outcome == .completed(text: json) && parsed.id == "resp_1" && parsed.model == "gpt-6.3-astra-2026-12-01")
        #expect(parsed.usage == AstraUsage(inputTokens: 1200, cachedInputTokens: 200, outputTokens: 300, reasoningTokens: 100, totalTokens: 1500))
        let pages = try AstraPageReading.decode(json, sentLabels: ["page 1", "page 2"])
        #expect(pages.map(\.label) == ["page 1", "page 2"] && pages[1].unreadable)
        #expect(throws: AstraError.schemaViolation("a page that was not sent: page 2")) { try AstraPageReading.decode(json, sentLabels: ["page 1"]) }
        #expect(throws: AstraError.schemaViolation("the reply is not a JSON object")) {
            try AstraResponseParser.parse(Self.reply(200, Self.completed("plain words")), schema: .pageReading)
        }
        #expect(throws: AstraError.modelMismatch("gpt-5")) { try AstraResponseParser.parse(Self.reply(200, Self.completed("x", model: "gpt-5")), schema: nil) }
        #expect(throws: AstraError.unreadable) { try AstraResponseParser.parse(Self.reply(200, "not json"), schema: nil) }
        #expect(throws: AstraError.unreadable) {
            try AstraResponseParser.parse(Self.reply(200, #"{"id":"r","model":"gpt-6.3-astra","status":"in_progress","output":[]}"#), schema: nil)
        }
    }

    @Test("Parse: refusal part, content filter, incomplete at max_output_tokens (partial kept, never an answer), failed, cancelled")
    func parseRefusalIncompleteFailed() throws {
        let refusal = #"{"id":"r","model":"gpt-6.3-astra","status":"completed","output":[{"type":"message","content":[{"type":"refusal","refusal":"I can't help with that."}]}]}"#
        #expect(try AstraResponseParser.parse(Self.reply(200, refusal), schema: nil).outcome == .refused("I can't help with that."))
        let filtered = #"{"id":"r","model":"gpt-6.3-astra","status":"incomplete","incomplete_details":{"reason":"content_filter"},"output":[]}"#
        #expect(try AstraResponseParser.parse(Self.reply(200, filtered), schema: nil).outcome == .refused("content filter"))
        let cut = #"{"id":"r","model":"gpt-6.3-astra","status":"incomplete","incomplete_details":{"reason":"max_output_tokens"},"output":[{"type":"message","content":[{"type":"output_text","text":"{\"pages\":[{\"lab"}]}],"usage":{"input_tokens":10,"output_tokens":256,"total_tokens":266}}"#
        let parsed = try AstraResponseParser.parse(Self.reply(200, cut), schema: .pageReading)
        #expect(parsed.outcome == .incomplete(reason: "max_output_tokens", partialText: #"{"pages":[{"lab"#))
        #expect(parsed.outcome.stopReason == "incomplete:max_output_tokens" && parsed.usage?.outputTokens == 256)
        let failed = #"{"id":"r","model":"gpt-6.3-astra","status":"failed","error":{"code":"server_error","message":"boom"},"output":[]}"#
        #expect(throws: AstraError.failed(code: "server_error", message: "boom")) { try AstraResponseParser.parse(Self.reply(200, failed), schema: nil) }
        #expect(throws: AstraError.cancelledByProvider) {
            try AstraResponseParser.parse(Self.reply(200, #"{"id":"r","model":"gpt-6.3-astra","status":"cancelled","output":[]}"#), schema: nil)
        }
    }

    @Test("Parse: HTTP errors and rate limits (Retry-After kept; insufficient quota is not a rate limit); no key echoed")
    func parseHTTPErrors() {
        #expect(throws: AstraError.auth(401)) { try AstraResponseParser.parse(Self.reply(401, "{}"), schema: nil) }
        #expect(throws: AstraError.auth(403)) { try AstraResponseParser.parse(Self.reply(403, "{}"), schema: nil) }
        #expect(throws: AstraError.rateLimited(retryAfter: 7)) {
            try AstraResponseParser.parse(Self.reply(429, #"{"error":{"code":"rate_limit_exceeded","message":"slow down"}}"#, retryAfter: 7), schema: nil)
        }
        #expect(throws: AstraError.rateLimited(retryAfter: nil)) { try AstraResponseParser.parse(Self.reply(429, "{}"), schema: nil) }
        #expect(throws: AstraError.quotaExhausted) {
            try AstraResponseParser.parse(Self.reply(429, #"{"error":{"code":"insufficient_quota","message":"quota"}}"#), schema: nil)
        }
        #expect(throws: AstraError.server(503)) { try AstraResponseParser.parse(Self.reply(503, "<html>"), schema: nil) }
        #expect(throws: AstraError.http(400, "Bad key Bearer [key hidden]")) {
            try AstraResponseParser.parse(Self.reply(400, #"{"error":{"message":"Bad key Bearer sk-abcdefghijklmnopqrstuvwxyz"}}"#), schema: nil)
        }
    }

    // MARK: Adapter through the mock transport

    @Test("Adapter: mock reply end to end, provenance recorded by the adapter, no network")
    func adapterEndToEnd() async throws {
        let json = #"{"pages":[{"label":"page 1","text":"A","unreadable":false},{"label":"page 2","text":"B","unreadable":false}]}"#
        let mock = AstraMockTransport([.reply(Self.reply(200, Self.completed(json)))])
        let result = try await Self.adapter(mock).send(Self.pageInput(), model: AstraProvider.modelID, apiKey: "sk-astra")
        #expect(result.outcome == .completed(text: json))
        #expect(mock.received.count == 1 && mock.networkCalls == 0 && mock.kind == .mockOffline)
        let p = result.provenance
        #expect(p.provider == "openai" && p.requestedModel == "gpt-6.3-astra" && p.answeringModel == "gpt-6.3-astra-2026-12-01")
        #expect(p.responseID == "resp_1" && p.requestVersion == AstraProvider.requestVersion && p.transport == "mockOffline")
        #expect(p.imageLabels == ["page 1", "page 2"] && p.imageSHA256.count == 2 && p.imageSHA256[0].count == 64)
        #expect(p.storedModelLabel == "openai/gpt-6.3-astra-2026-12-01")
        // An earlier Claude transcription is never reused or relabelled as Astra output.
        #expect(AstraProvenance.mayReuseAsAstra(storedModel: p.storedModelLabel))
        for claude in ["claude-opus-5-5", "claude-opus-5", "gpt-6.3-astra", "openai/gpt-5", "anthropic/claude-opus-5-5"] {
            #expect(!AstraProvenance.mayReuseAsAstra(storedModel: claude), "\(claude)")
        }
    }

    @Test("Adapter: switch off refuses before anything is built or handed to the transport")
    func adapterSwitchOff() async {
        let mock = AstraMockTransport([.reply(Self.reply(200, Self.completed("x")))])
        await #expect(throws: AstraError.switchedOff) {
            _ = try await Self.adapter(mock, on: false).send(Self.pageInput(), model: AstraProvider.modelID, apiKey: "k")
        }
        await #expect(throws: AstraError.switchedOff) {
            _ = try await Self.adapter(mock, on: false).send(AstraInput(instructions: nil, text: "Q", maxOutputTokens: 300, carriesCaseMaterial: false),
                                                            model: AstraProvider.modelID, apiKey: "k")
        }
        #expect(mock.received.isEmpty && mock.networkCalls == 0)
    }

    @Test("Adapter: cancellation stops the send and yields no result; a slow reply hits the deadline")
    func adapterCancellationAndDeadline() async throws {
        let slow = AstraMockTransport([.reply(Self.reply(200, Self.completed("late")))], delay: .seconds(30))
        let adapter = Self.adapter(slow)
        let task = Task { try await adapter.send(Self.pageInput(), model: AstraProvider.modelID, apiKey: "k") }
        while slow.received.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }

        let stuck = AstraMockTransport([.reply(Self.reply(200, Self.completed("late")))], delay: .seconds(30))
        await #expect(throws: AstraError.timedOut) {
            _ = try await Self.adapter(stuck, deadline: .milliseconds(50)).send(Self.pageInput(), model: AstraProvider.modelID, apiKey: "k")
        }
        let limited = AstraMockTransport([.reply(Self.reply(429, "{}", retryAfter: 3))])
        await #expect(throws: AstraError.rateLimited(retryAfter: 3)) {
            _ = try await Self.adapter(limited).send(Self.pageInput(), model: AstraProvider.modelID, apiKey: "k")
        }
        #expect(limited.received.count == 1, "no automatic retry, no fallback to another provider")
    }

    // MARK: Usage and cost

    @Test("Usage reconciliation: actual cost from the reply's usage against the estimate; hard limits; no table → no estimate")
    func usageReconciliation() throws {
        #expect(try AstraCostEstimate.estimate(prices: nil, instructions: nil, text: "abc", imageCount: 1, maxOutputTokens: 1_000) == nil)
        let est = try #require(try AstraCostEstimate.estimate(prices: Self.prices, instructions: "1234", text: "12345678",
                                                             imageCount: 2, maxOutputTokens: 4_000))
        #expect(est.inputTokens == 3 + 2_000 && est.maxOutputTokens == 4_000)
        #expect(abs(est.atMostUSD - (2_003 * 2.0 + 4_000 * 10.0) / 1_000_000) < 1e-12)
        #expect(throws: AstraCostEstimate.LimitError.tooManyImages(41)) {
            try AstraCostEstimate.estimate(prices: Self.prices, instructions: nil, text: "", imageCount: 41, maxOutputTokens: 100)
        }
        #expect(throws: AstraCostEstimate.LimitError.self) {
            try AstraCostEstimate.estimate(prices: Self.prices, instructions: nil, text: "x", imageCount: 1, maxOutputTokens: 1_000, ceilingUSD: 0.0001)
        }
        let usage = AstraUsage(inputTokens: 1_200, cachedInputTokens: 200, outputTokens: 300, reasoningTokens: 100, totalTokens: 1_500)
        #expect(abs(AstraCostEstimate.actualUSD(usage, prices: Self.prices) - (1_000 * 2.0 + 200 * 0.5 + 300 * 10.0) / 1_000_000) < 1e-12)
        let r = AstraCostEstimate.reconcile(est, usage: usage, prices: Self.prices)
        #expect(!r.exceededEstimate && !r.usageInconsistent)
        let over = AstraUsage(inputTokens: 900_000, cachedInputTokens: 0, outputTokens: 300, reasoningTokens: 0, totalTokens: 900_300)
        #expect(AstraCostEstimate.reconcile(est, usage: over, prices: Self.prices).exceededEstimate)
        let bad = AstraUsage(inputTokens: 10, cachedInputTokens: 0, outputTokens: 5, reasoningTokens: 0, totalTokens: 99)
        #expect(AstraCostEstimate.reconcile(est, usage: bad, prices: Self.prices).usageInconsistent)
        let cloud = usage.cloudCallUsage(purpose: "case.pageReading", model: "gpt-6.3-astra-2026-12-01", stopReason: "completed")
        #expect(cloud.inputTokens == 1_000 && cloud.cacheReadTokens == 200 && cloud.cacheWriteTokens == 0 && cloud.outputTokens == 300)
        #expect(cloud.provider == "openai" && cloud.totalInputTokens == 1_200)
    }

    // MARK: Switch, offering, eligibility, retired choice, consent

    @Test("Switch off by default: Astra not offered, documents not eligible; OpenAI stays closed to documents and hosts")
    func switchAndEligibility() throws {
        let suite = "kals.test.astra.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        #expect(!AstraPilotSwitch.isOn(in: d), "off by default")
        #expect(!AstraProvider.isOffered(switchOn: false))
        let offeredWhenOn = AIRegion.TestOverride.$country.withValue("") { AstraProvider.isOffered(switchOn: true) }
        #expect(offeredWhenOn)
        #expect(AstraDocumentEligibility.refusal(switchOn: false, transport: .mockOffline) != nil)
        #expect(AstraDocumentEligibility.refusal(switchOn: true, transport: .mockOffline) == nil)
        d.set(true, forKey: AstraPilotSwitch.defaultsKey)
        #expect(AstraPilotSwitch.isOn(in: d))   // DEBUG only; a release build compiles the switch to false
        // Never in the Settings provider picker, never a stored Online choice, nothing sendable.
        #expect(OnlineProviderKind(rawValue: AstraProvider.consentDestination) == nil && OnlineProviderKind(rawValue: "astra") == nil)
        #expect(OnlineProviderKind.allCases.filter { $0.isSelectable && $0.usesOwnKey }.allSatisfy { $0 == .anthropic })
        #expect(!OnlineProviderKind.openai.mayReceiveDocuments)
        #expect(OnlineDocumentEligibility.refusal(kind: .openai, confirmedTermsVersion: OnlineProviderKind.openai.documentTermsVersion) != nil)
        #expect(!OnlineProviderKind.allowedHosts.contains(AstraProvider.host))
        #expect(!NetworkHelperClient.allows(host: AstraProvider.host, method: nil, purpose: nil))
        #expect(OnlineProviderKind.anthropic.defaultModel == "claude-opus-5-5", "defaults unchanged")
        #expect(AstraProvider.keychainAccount != OnlineProviderKind.anthropic.rawValue)
    }

    @Test("A stored OpenAI choice is still migrated away with the Astra switch on — never reactivated as Astra")
    func retiredOpenAINotReactivated() throws {
        let suite = "kals.test.astra.retired.\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        d.set(true, forKey: AstraPilotSwitch.defaultsKey)
        d.set(OnlineProviderKind.openai.rawValue, forKey: "kalsmritikosh.online.provider")
        d.set("gpt-6.3-astra", forKey: "kalsmritikosh.online.model")
        var removed: [OnlineProviderKind] = []
        #expect(OnlineSettings.migrateRetiredProvider(in: d, hasAnthropicKey: true, removeKey: { removed.append($0) }) != nil)
        #expect(d.string(forKey: "kalsmritikosh.online.provider") == "anthropic")
        #expect(d.string(forKey: "kalsmritikosh.online.model") == nil, "the old model name is dropped, not carried into Astra")
        #expect(removed == [.openai])
    }

    @Test("Consent: a permission given for Claude does not cover Astra; a changed model or key asks again")
    func consentBinding() {
        let current = AstraTestBox(("anthropic", "claude-opus-5-5", "sk-ant-key-1"))
        let store = CaseReadPermissionStore.inMemory(
            destination: { current.value.0 },
            account: { (current.value.1, CaseReadPermission.credentialDigest(current.value.2)) })
        let caseID = UUID()
        let fp = CaseReadPermission.fingerprint(caseID: caseID, versions: [UUID(): [UUID()]])
        store.grant(caseID: caseID, fingerprint: fp, documentCount: 1)
        #expect(store.isGranted(caseID: caseID, fingerprint: fp))

        let astra = AstraConsentIdentity.account(model: AstraProvider.modelID, apiKey: "sk-astra-key-1")
        current.value = (AstraConsentIdentity.destination, astra.model ?? "", "sk-astra-key-1")
        #expect(!store.isGranted(caseID: caseID, fingerprint: fp), "provider changed → fresh consent")
        #expect(store.lapsedReason(caseID: caseID, fingerprint: fp) != nil)

        store.grant(caseID: caseID, fingerprint: fp, documentCount: 1)
        #expect(store.isGranted(caseID: caseID, fingerprint: fp))
        #expect(store.permission(caseID: caseID)?.credentialDigest == astra.credentialDigest)
        current.value = (AstraConsentIdentity.destination, "gpt-6.3-astra-2026-12-01", "sk-astra-key-1")
        #expect(!store.isGranted(caseID: caseID, fingerprint: fp), "model changed → fresh consent")
        current.value = (AstraConsentIdentity.destination, AstraProvider.modelID, "sk-astra-key-2")
        #expect(store.lapsedReason(caseID: caseID, fingerprint: fp) == "the API key was replaced")
        current.value = ("anthropic", AstraProvider.modelID, "sk-astra-key-1")
        #expect(!store.isGranted(caseID: caseID, fingerprint: fp), "back to Claude → fresh consent")
    }
}

/// A tiny Sendable mutable box for the consent closures.
private final nonisolated class AstraTestBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: T
    init(_ v: T) { _value = v }
    var value: T {
        get { lock.lock(); defer { lock.unlock() }; return _value }
        set { lock.lock(); _value = newValue; lock.unlock() }
    }
}
