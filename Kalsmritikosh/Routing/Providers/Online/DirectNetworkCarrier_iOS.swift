//
//  DirectNetworkCarrier_iOS.swift
//  Kalsmritikosh
//
//  One universal app, owner decision 2026-12-26: iPhone and iPad have no helper extension, so the request that the
//  app's one door (NetworkHelperClient.send — the allowlist, the purpose checks, the observation log) has already
//  approved is carried here, directly, under the SAME rules the Mac's helper applies (KalsmritikoshNetworkHelper):
//  HTTPS only; POST only to the AI hosts (or a timestamp query of at most 256 bytes to the authority the person named);
//  GET only to the public-record hosts, an AI host's batch status, or a page the person asked to capture (from the host
//  they named, redirects held to it); an ephemeral session (no cookies, no cache); a 40 MB reply limit. Nothing is
//  stored or logged here.
//

#if !os(macOS)
import Foundation

enum DirectNetworkCarrier {
    /// The Mac helper's limits, unchanged.
    static let maxResponseBytes = 40 * 1024 * 1024

    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 330
        config.timeoutIntervalForResource = 330
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.waitsForConnectivity = false
        config.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: config)
    }()

    enum Refusal: Error, LocalizedError {
        case notAllowed, tooLarge
        var errorDescription: String? {
            switch self {
            case .notAllowed: return "Refused: not an allowed HTTPS destination."
            case .tooLarge:   return "Refused: the reply is larger than \(DirectNetworkCarrier.maxResponseBytes / 1_048_576) MB."
            }
        }
    }

    /// Carries one request the door approved; checks the helper's rules again (defence in depth, as the Mac's helper).
    static func send(_ req: OutboundHTTPRequest) async throws -> OutboundHTTPResponse {
        guard let url = URL(string: req.url), url.scheme == "https", let host = url.host else { throw Refusal.notAllowed }
        let isGet = req.method == "GET"
        guard req.method == nil || isGet,
              NetworkHelperClient.allows(host: host, method: req.method, purpose: req.purpose, namedHost: req.namedHost) else {
            throw Refusal.notAllowed
        }
        if req.purpose == "timestamp" {
            guard req.headers["Content-Type"] == "application/timestamp-query",
                  req.body.count <= NetworkHelperClient.timestampMaxBody else { throw Refusal.notAllowed }
        }
        var request = URLRequest(url: url)
        request.httpMethod = isGet ? "GET" : "POST"
        if !isGet { request.httpBody = req.body }
        for (k, v) in req.headers { request.setValue(v, forHTTPHeaderField: k) }
        let delegate = (isGet && req.purpose == "capture") ? CaptureRedirectHold(namedHost: req.namedHost) : nil
        let (data, response) = try await session.data(for: request, delegate: delegate)
        guard data.count <= maxResponseBytes else { throw Refusal.tooLarge }
        let http = response as? HTTPURLResponse
        return OutboundHTTPResponse(status: http?.statusCode ?? 0, body: data,
                                    retryAfter: retryAfter(http?.value(forHTTPHeaderField: "Retry-After")))
    }

    /// Retry-After as seconds (a number, or an HTTP date) — as the helper reads it.
    static func retryAfter(_ value: String?) -> Double? {
        guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        if let s = Double(value) { return max(0, s) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f.date(from: value).map { max(0, $0.timeIntervalSinceNow) }
    }
}

/// A capture's redirects are followed only to the host the person named, over HTTPS (as the Mac helper's guard).
final class CaptureRedirectHold: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let namedHost: String?
    init(namedHost: String?) { self.namedHost = namedHost }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        guard let url = request.url, url.scheme == "https", let host = url.host,
              CaptureHostPolicy.allows(host: host, namedHost: namedHost) else {
            completionHandler(nil)   // not followed: the reply is the redirect itself
            return
        }
        completionHandler(request)
    }
}
#endif
