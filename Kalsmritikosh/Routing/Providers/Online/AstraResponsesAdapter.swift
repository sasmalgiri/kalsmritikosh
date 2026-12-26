//
//  AstraResponsesAdapter.swift
//  Kalsmritikosh
//
//  W6 (owner 2026-12-18) — the GPT-6.3 Astra adapter for the Responses API, MOCK ONLY: the request builder (text input,
//  labelled page images, structured output by JSON schema, `store: false`), the reply parser (completed / refusal /
//  incomplete / failed / HTTP errors / rate limits, usage), and the send through an injected transport with a deadline
//  and cancellation. It shares no payload field or token assumption with the Claude builders (no `max_tokens`, no
//  thinking allowance, no `messages`, no Anthropic headers).
//
//  Transport: the only implementation is `AstraMockTransport`, compiled in DEBUG builds only and offline (canned replies,
//  no URLSession). There is no HTTP transport in this build at all — not implemented until the owner approves a pilot —
//  so a release build contains the builder and parser but nothing that could send. The network helper's allow-list is
//  unchanged.
//

import Foundation
import CryptoKit
import os

// MARK: - Input

/// The JSON schema the reply must follow (Responses API `text.format` of type `json_schema`).
public nonisolated struct AstraOutputSchema: Sendable, Equatable {
    public let name: String
    /// The schema itself, as JSON (a JSON object).
    public let schemaJSON: Data
    public let strict: Bool
    public init(name: String, schemaJSON: Data, strict: Bool = true) {
        self.name = name; self.schemaJSON = schemaJSON; self.strict = strict
    }

    /// Page reading: one entry per labelled page image, its text, and whether it could not be read.
    public static let pageReading = AstraOutputSchema(name: "page_reading", schemaJSON: Data(#"""
    {"type":"object","additionalProperties":false,"required":["pages"],
     "properties":{"pages":{"type":"array","items":{"type":"object","additionalProperties":false,
       "required":["label","text","unreadable"],
       "properties":{"label":{"type":"string"},"text":{"type":"string"},"unreadable":{"type":"boolean"}}}}}}
    """#.utf8))
}

/// One request to Astra: instructions, the text, labelled page images, an optional output schema, the reply budget.
public nonisolated struct AstraInput: Sendable {
    public let instructions: String?
    public let text: String
    public let images: [OutboundImage]
    public let schema: AstraOutputSchema?
    public let maxOutputTokens: Int
    /// true when the request carries case material (document text or page images): document eligibility applies.
    public let carriesCaseMaterial: Bool
    public init(instructions: String?, text: String, images: [OutboundImage] = [], schema: AstraOutputSchema? = nil,
                maxOutputTokens: Int, carriesCaseMaterial: Bool) {
        self.instructions = instructions; self.text = text; self.images = images; self.schema = schema
        self.maxOutputTokens = maxOutputTokens; self.carriesCaseMaterial = carriesCaseMaterial || !images.isEmpty
    }
}

/// A built request (its own envelope — deliberately not `OutboundHTTPRequest`, so it cannot be handed to the network helper).
public nonisolated struct AstraHTTPRequest: Sendable, Equatable {
    public let url: String
    public let method: String
    public let headers: [String: String]
    public let body: Data
    public let timeoutSeconds: Double
}

public nonisolated struct AstraHTTPReply: Sendable, Equatable {
    public let status: Int
    public let body: Data
    /// Retry-After in seconds, when the reply gave one (429 / 503).
    public let retryAfter: Double?
    public init(status: Int, body: Data, retryAfter: Double? = nil) { self.status = status; self.body = body; self.retryAfter = retryAfter }
}

// MARK: - Errors

public nonisolated enum AstraError: Error, Equatable, LocalizedError {
    case switchedOff
    case documentsNotEligible(String)
    case invalidModel(String)
    case unsupportedMedia(String)
    case badImageLabel(String)
    case limit(AstraCostEstimate.LimitError)
    case auth(Int)
    case rateLimited(retryAfter: Double?)
    case quotaExhausted
    case server(Int)
    case http(Int, String)
    case failed(code: String, message: String)
    case cancelledByProvider
    case modelMismatch(String)
    case schemaViolation(String)
    case unreadable
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .switchedOff:                 return "GPT-6.3 Astra is not offered in this release — nothing was sent."
        case .documentsNotEligible(let w): return w
        case .invalidModel(let m):         return "“\(m)” is not the GPT-6.3 Astra model — nothing was sent."
        case .unsupportedMedia(let t):     return "\(t) cannot be sent to GPT-6.3 Astra (page images only: JPEG or PNG) — nothing was sent."
        case .badImageLabel(let l):        return "Every page image needs its own label (“\(l)”) — nothing was sent."
        case .limit(let e):                return e.errorDescription
        case .auth(let c):                 return "The provider refused the API key (HTTP \(c))."
        case .rateLimited(let after):      return "The provider is limiting requests right now (HTTP 429)" + (after.map { String(format: "; try again in %.0f s.", $0) } ?? ".")
        case .quotaExhausted:              return "The provider account has no quota left (HTTP 429, insufficient quota)."
        case .server(let c):               return "The provider had an error (HTTP \(c)). Nothing was answered."
        case .http(let c, let m):          return "The provider returned HTTP \(c): \(m)"
        case .failed(let c, let m):        return "The provider could not complete the request (\(c)): \(m)"
        case .cancelledByProvider:         return "The provider cancelled the request. Nothing was answered."
        case .modelMismatch(let m):        return "The reply came from “\(m)”, not GPT-6.3 Astra — it was not used."
        case .schemaViolation(let w):      return "The reply did not follow the requested structure (\(w)) — it was not used."
        case .unreadable:                  return "The provider's reply could not be read."
        case .timedOut:                    return "The provider did not reply in time."
        }
    }
}

// MARK: - Request builder

public nonisolated enum AstraRequestBuilder {

    /// The reply budget actually asked for: within the app's hard limits.
    public static func clampedOutputTokens(_ n: Int) -> Int { max(AstraLimits.minOutputTokens, min(n, AstraLimits.maxOutputTokens)) }

    /// The default deadline of one request (the same two minutes as the other providers' reply deadline).
    public static let timeoutSeconds: Double = 120

    /// The text placed before each page image so the reply can name it ("Page image label: page 3").
    public static func labelLine(_ label: String) -> String { "Page image label: \(label)" }

    public static func build(_ input: AstraInput, model: String, apiKey: String,
                             timeoutSeconds: Double = timeoutSeconds) throws -> AstraHTTPRequest {
        guard AstraProvider.isValidRequestedModel(model) else { throw AstraError.invalidModel(model) }
        guard input.images.count <= AstraLimits.maxImages else { throw AstraError.limit(.tooManyImages(input.images.count)) }
        var seen = Set<String>()
        var content: [[String: Any]] = []
        for image in input.images {
            guard image.mediaType == "image/jpeg" || image.mediaType == "image/png" else { throw AstraError.unsupportedMedia(image.mediaType) }
            let label = image.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty, seen.insert(label).inserted else { throw AstraError.badImageLabel(image.label) }
            content.append(["type": "input_text", "text": labelLine(label)])
            content.append(["type": "input_image", "detail": "high",
                            "image_url": "data:\(image.mediaType);base64,\(image.data.base64EncodedString())"])
        }
        content.append(["type": "input_text", "text": input.text])

        var body: [String: Any] = [
            "model": AstraProvider.modelID,
            "store": false,                       // brief §4: not stored by the provider where supported (not a zero-retention guarantee)
            "input": [["role": "user", "content": content]],
            "max_output_tokens": clampedOutputTokens(input.maxOutputTokens),
            "truncation": "disabled",             // an oversize request fails; nothing is silently dropped
            "tools": [] as [Any],                 // no tools on the reading route
            "background": false
        ]
        if let instructions = input.instructions, !instructions.isEmpty { body["instructions"] = instructions }
        if let schema = input.schema {
            guard let schemaObject = (try? JSONSerialization.jsonObject(with: schema.schemaJSON)) as? [String: Any] else {
                throw AstraError.schemaViolation("the output schema is not a JSON object")
            }
            body["text"] = ["format": ["type": "json_schema", "name": schema.name, "schema": schemaObject, "strict": schema.strict]]
        }
        return AstraHTTPRequest(
            url: "https://\(AstraProvider.host)\(AstraProvider.path)",
            method: "POST",
            headers: ["content-type": "application/json", "authorization": "Bearer \(apiKey)"],
            body: try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]),
            timeoutSeconds: timeoutSeconds)
    }
}

// MARK: - Reply

/// The reply's own usage (Responses API names).
public nonisolated struct AstraUsage: Sendable, Equatable, Codable {
    public let inputTokens: Int
    public let cachedInputTokens: Int
    public let outputTokens: Int
    public let reasoningTokens: Int
    public let totalTokens: Int?
    public init(inputTokens: Int, cachedInputTokens: Int, outputTokens: Int, reasoningTokens: Int, totalTokens: Int?) {
        self.inputTokens = inputTokens; self.cachedInputTokens = cachedInputTokens; self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens; self.totalTokens = totalTokens
    }
    /// The parts add up: cached ≤ input, reasoning ≤ output, total (when given) = input + output.
    public var isConsistent: Bool {
        cachedInputTokens <= inputTokens && reasoningTokens <= outputTokens && totalTokens.map { $0 == inputTokens + outputTokens } ?? true
    }
    /// For the billing layer's record (CloudUsageMeter) — not reported by the adapter in this build (mock only).
    public func cloudCallUsage(purpose: String, model: String, stopReason: String) -> CloudCallUsage {
        var u = CloudCallUsage(inputTokens: max(0, inputTokens - cachedInputTokens), cacheWriteTokens: 0, cacheReadTokens: cachedInputTokens,
                               outputTokens: outputTokens, purpose: purpose, provider: AstraProvider.providerName)
        u.model = model; u.stopReason = stopReason
        return u
    }
}

public nonisolated enum AstraOutcome: Sendable, Equatable {
    /// The reply is complete. `text` is the output text (the JSON when a schema was asked for).
    case completed(text: String)
    /// The model declined (a refusal item, or the content filter stopped it). Nothing is used.
    case refused(String)
    /// Stopped early (`max_output_tokens`…): the partial text is kept for the record only — never used as an answer.
    case incomplete(reason: String, partialText: String)

    public var stopReason: String {
        switch self {
        case .completed: return "completed"
        case .refused: return "refusal"
        case .incomplete(let reason, _): return "incomplete:" + reason
        }
    }
}

public nonisolated struct AstraParsedReply: Sendable, Equatable {
    public let id: String
    public let model: String
    public let outcome: AstraOutcome
    public let usage: AstraUsage?
}

public nonisolated enum AstraResponseParser {

    public static func parse(_ reply: AstraHTTPReply, schema: AstraOutputSchema?) throws -> AstraParsedReply {
        let root = (try? JSONSerialization.jsonObject(with: reply.body)) as? [String: Any]
        let error = root?["error"] as? [String: Any]
        let code = error?["code"] as? String ?? error?["type"] as? String ?? ""
        let message = OnlineFailure.scrubbed(String((error?["message"] as? String ?? String(data: reply.body.prefix(300), encoding: .utf8) ?? "").prefix(200)))
        switch reply.status {
        case 200..<300: break
        case 401, 403: throw AstraError.auth(reply.status)
        case 429: throw code == "insufficient_quota" ? AstraError.quotaExhausted : AstraError.rateLimited(retryAfter: reply.retryAfter)
        case 500...: throw AstraError.server(reply.status)
        default: throw AstraError.http(reply.status, message)
        }
        guard let root, let id = root["id"] as? String, let model = root["model"] as? String,
              let status = root["status"] as? String else { throw AstraError.unreadable }
        guard AstraProvider.isValidAnsweringModel(model) else { throw AstraError.modelMismatch(model) }
        let usage = parseUsage(root["usage"] as? [String: Any])

        // Output: message items' output_text and refusal parts (reasoning items carry no answer text).
        var text = ""
        var refusal: String?
        for item in root["output"] as? [[String: Any]] ?? [] where item["type"] as? String == "message" {
            for part in item["content"] as? [[String: Any]] ?? [] {
                switch part["type"] as? String {
                case "output_text": text += part["text"] as? String ?? ""
                case "refusal": refusal = (refusal ?? "") + (part["refusal"] as? String ?? "")
                default: continue
                }
            }
        }

        switch status {
        case "failed":
            throw AstraError.failed(code: code.isEmpty ? "failed" : code, message: message)
        case "cancelled":
            throw AstraError.cancelledByProvider
        case "incomplete":
            let reason = (root["incomplete_details"] as? [String: Any])?["reason"] as? String ?? "unknown"
            if reason == "content_filter" { return AstraParsedReply(id: id, model: model, outcome: .refused("content filter"), usage: usage) }
            return AstraParsedReply(id: id, model: model, outcome: .incomplete(reason: reason, partialText: text), usage: usage)
        case "completed":
            if let refusal { return AstraParsedReply(id: id, model: model, outcome: .refused(refusal.isEmpty ? "refusal" : refusal), usage: usage) }
            guard !text.isEmpty else { throw AstraError.unreadable }
            if schema != nil {
                guard (try? JSONSerialization.jsonObject(with: Data(text.utf8))) is [String: Any] else {
                    throw AstraError.schemaViolation("the reply is not a JSON object")
                }
            }
            return AstraParsedReply(id: id, model: model, outcome: .completed(text: text), usage: usage)
        default:
            // queued / in_progress: background mode is never asked for, so an unfinished reply is not an answer.
            throw AstraError.unreadable
        }
    }

    static func parseUsage(_ u: [String: Any]?) -> AstraUsage? {
        guard let u, let input = u["input_tokens"] as? Int, let output = u["output_tokens"] as? Int else { return nil }
        return AstraUsage(inputTokens: input,
                          cachedInputTokens: (u["input_tokens_details"] as? [String: Any])?["cached_tokens"] as? Int ?? 0,
                          outputTokens: output,
                          reasoningTokens: (u["output_tokens_details"] as? [String: Any])?["reasoning_tokens"] as? Int ?? 0,
                          totalTokens: u["total_tokens"] as? Int)
    }
}

/// The page-reading reply (AstraOutputSchema.pageReading), checked against the labels the request actually carried: a
/// page the request did not send is refused, never attached to a page.
public nonisolated struct AstraPageReading: Sendable, Equatable, Decodable {
    public let label: String
    public let text: String
    public let unreadable: Bool

    public static func decode(_ json: String, sentLabels: [String]) throws -> [AstraPageReading] {
        let root: AstraPageList
        do { root = try JSONDecoder().decode(AstraPageList.self, from: Data(json.utf8)) } catch {
            KalsmritikoshLog.routing.error("astra page reading undecodable: \(String(describing: error), privacy: .public)")
            throw AstraError.schemaViolation("the page list could not be read")
        }
        let sent = Set(sentLabels)
        var seen = Set<String>()
        for page in root.pages {
            guard sent.contains(page.label) else { throw AstraError.schemaViolation("a page that was not sent: \(page.label)") }
            guard seen.insert(page.label).inserted else { throw AstraError.schemaViolation("a page named twice: \(page.label)") }
        }
        return root.pages
    }
}

private nonisolated struct AstraPageList: Decodable { let pages: [AstraPageReading] }

// MARK: - Transport

/// How a built request reaches a reply. Injected; in this build the only implementation is the offline mock.
public nonisolated protocol AstraTransport: Sendable {
    var kind: AstraTransportKind { get }
    func send(_ request: AstraHTTPRequest) async throws -> AstraHTTPReply
}

#if DEBUG
/// The offline mock transport (DEBUG builds only): returns scripted replies, records every request it was handed, and
/// never opens a connection (no URLSession, no network helper). `networkCalls` is always 0 — tests assert it.
public final nonisolated class AstraMockTransport: AstraTransport {
    public enum Script: Sendable {
        case reply(AstraHTTPReply)
        case throwing(AstraError)
    }
    public let kind: AstraTransportKind = .mockOffline
    private let state: OSAllocatedUnfairLock<(scripts: [Script], received: [AstraHTTPRequest])>
    private let delay: Duration

    public init(_ scripts: [Script], delay: Duration = .zero) {
        state = OSAllocatedUnfairLock(initialState: (scripts, []))
        self.delay = delay
    }

    public var received: [AstraHTTPRequest] { state.withLock { $0.received } }
    /// Connections opened: none, by construction (this type has no networking code).
    public var networkCalls: Int { 0 }

    public func send(_ request: AstraHTTPRequest) async throws -> AstraHTTPReply {
        let script: Script? = state.withLock { s in
            s.received.append(request)
            return s.scripts.isEmpty ? nil : s.scripts.removeFirst()
        }
        if delay > .zero { try await Task.sleep(for: delay) }   // a cancelled task stops here (CancellationError)
        try Task.checkCancellation()
        switch script {
        case .reply(let r): return r
        case .throwing(let e): throw e
        case nil: throw AstraError.unreadable
        }
    }
}
#endif

// MARK: - The adapter

/// One result: what Astra said, what it used, and who said it (recorded here, from this request and this reply).
public nonisolated struct AstraResult: Sendable, Equatable {
    public let outcome: AstraOutcome
    public let usage: AstraUsage?
    public let provenance: AstraProvenance
}

public nonisolated struct AstraResponsesAdapter: Sendable {
    public let transport: any AstraTransport
    private let switchOn: @Sendable () -> Bool
    public let deadline: Duration

    public init(transport: any AstraTransport, switchOn: @escaping @Sendable () -> Bool = { AstraPilotSwitch.isOn },
                deadline: Duration = .seconds(AstraRequestBuilder.timeoutSeconds)) {
        self.transport = transport; self.switchOn = switchOn; self.deadline = deadline
    }

    /// Builds, sends through the injected transport within the deadline, and parses. Refuses before building when the
    /// switch is off, or when case material is carried and the document eligibility refuses (switch off, or a transport
    /// other than the offline mock). A cancelled task throws `CancellationError`; a reply that arrives after the
    /// cancellation is discarded (no result, no provenance).
    public func send(_ input: AstraInput, model: String, apiKey: String) async throws -> AstraResult {
        let on = switchOn()
        guard on else { throw AstraError.switchedOff }
        if input.carriesCaseMaterial, let why = AstraDocumentEligibility.refusal(switchOn: on, transport: transport.kind) {
            throw AstraError.documentsNotEligible(why)
        }
        let parts = deadline.components
        let request = try AstraRequestBuilder.build(input, model: model, apiKey: apiKey,
                                                    timeoutSeconds: Double(parts.seconds) + Double(parts.attoseconds) / 1e18)
        try Task.checkCancellation()
        let transport = self.transport
        let deadline = self.deadline
        let reply: AstraHTTPReply = try await withThrowingTaskGroup(of: AstraHTTPReply.self) { group in
            group.addTask { try await transport.send(request) }
            group.addTask { try await Task.sleep(for: deadline); throw AstraError.timedOut }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw AstraError.unreadable }
            return first
        }
        try Task.checkCancellation()
        let parsed = try AstraResponseParser.parse(reply, schema: input.schema)
        let provenance = AstraProvenance(
            provider: AstraProvider.providerName, requestedModel: AstraProvider.modelID, answeringModel: parsed.model,
            responseID: parsed.id, requestVersion: AstraProvider.requestVersion, transport: transport.kind.rawValue,
            imageLabels: input.images.map { $0.label.trimmingCharacters(in: .whitespacesAndNewlines) },
            imageSHA256: input.images.map { SHA256.hash(data: $0.data).map { String(format: "%02x", $0) }.joined() },
            receivedAt: Date())
        return AstraResult(outcome: parsed.outcome, usage: parsed.usage, provenance: provenance)
    }
}
