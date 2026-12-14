import Foundation

/// An error the caller can branch on: `code` is the provider's error type (`authentication_error`,
/// `overloaded_error`, …) or one of ours (`network_error`, `stream_idle`, `stream_closed`,
/// `stream_exhausted`).
struct ProviderError: LocalizedError {
    let code: String
    let message: String
    var status: Int?
    var retryAfter: TimeInterval?

    private static let retryableStatuses: Set<Int> = [408, 409, 429, 500, 502, 503, 504, 529]
    private static let retryableCodes: Set<String> = [
        "network_error", "stream_idle", "stream_closed", "overloaded_error", "api_error", "rate_limit_error",
    ]

    /// Reconnecting past a 400 or a 401 just replays the same rejection.
    var retryable: Bool {
        if let status { return Self.retryableStatuses.contains(status) }
        return Self.retryableCodes.contains(code)
    }

    var errorDescription: String? {
        switch code {
        case "authentication_error": "The API key was rejected. Check it in Settings."
        case "permission_error": "This key can't use that model. Pick another in Settings."
        case "not_found_error": "That model isn't available with this key. Pick another in Settings."
        case "rate_limit_error": "Rate limited. Wait a moment and send again."
        default: message
        }
    }

    /// Anthropic and OpenAI send `{ error: { type, message } }`; Gemini can wrap it in an array.
    static func from(status: Int, body: Data, retryAfterHeader: String?) -> ProviderError {
        var object = try? JSONSerialization.jsonObject(with: body)
        if let array = object as? [Any] { object = array.first }
        let error = (object as? [String: Any])?["error"] as? [String: Any]
        let code: String = switch status {
        case 401: "authentication_error"
        case 403: "permission_error"
        case 404: "not_found_error"
        case 429: "rate_limit_error"
        default: error?["type"] as? String ?? "http_\(status)"
        }
        return ProviderError(
            code: code,
            message: error?["message"] as? String ?? (String(data: body, encoding: .utf8) ?? "HTTP \(status)"),
            status: status,
            retryAfter: retryAfterHeader.flatMap(TimeInterval.init))
    }

    static func wrap(_ error: Error) -> ProviderError {
        if let error = error as? ProviderError { return error }
        if let url = error as? URLError, url.code == .timedOut {
            return ProviderError(code: "stream_idle", message: "The connection went quiet.")
        }
        return ProviderError(code: "network_error", message: error.localizedDescription)
    }
}

/// Folds one provider's stream events into a finished turn.
protocol StreamFolder {
    init()
    /// Returns true on the provider's terminal event.
    mutating func apply(_ event: SSEEvent, onText: (String) -> Void) throws -> Bool
    /// Some OpenAI-compatible servers end after `finish_reason` without sending `[DONE]`.
    var completeWithoutTerminal: Bool { get }
}

/// SSE transport shared by every provider. Follows greppa's `sseIterator`:
/// - Silence means death, not slowness: the request's idle timeout (per provider) ends a dead connection.
///   URLSession restarts that timer whenever bytes arrive.
/// - A body that ends without a terminal event is an outage wearing a clean close, not a finished reply.
/// - Outages retry with jittered backoff (1s, 2s, 4s, then 5s) until `retryFor` has passed since the
///   last delivered event. A connection that merely opens does not refresh the budget.
/// - No provider here has a resume cursor, so a retry re-sends the request: `onOutage` tells the caller
///   to drop what it showed of the failed attempt.
/// - Exhaustion is a named state (`stream_exhausted`); cancellation never looks like a fault.
@MainActor
enum StreamTransport {
    static let retryFor: TimeInterval = 60
    /// Past this, honouring Retry-After would leave the learner staring at a spinner; surface it instead.
    static let maxRetryAfter: TimeInterval = 10

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 300
        config.timeoutIntervalForResource = 60 * 60
        return URLSession(configuration: config)
    }()

    static func stream<F: StreamFolder>(
        _ request: URLRequest,
        onText: (String) -> Void,
        onOutage: () -> Void
    ) async throws -> F {
        var attempt = 0
        var lastProgress = Date()

        while true {
            do {
                return try await self.attempt(request, onText: onText) {
                    attempt = 0
                    lastProgress = Date()
                }
            } catch {
                if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                    throw CancellationError()
                }
                let failure = ProviderError.wrap(error)
                guard failure.retryable else { throw failure }
                if let wait = failure.retryAfter, wait > maxRetryAfter { throw failure }

                let deadline = lastProgress.addingTimeInterval(retryFor)
                let remaining = deadline.timeIntervalSinceNow
                if remaining <= 0 {
                    throw ProviderError(
                        code: "stream_exhausted",
                        message: "No reply for \(Int(-lastProgress.timeIntervalSinceNow))s (\(failure.message)). Send again to retry.")
                }
                onOutage()
                try await Task.sleep(for: .seconds(min(failure.retryAfter ?? reconnectDelay(attempt), remaining)))
                attempt += 1
            }
        }
    }

    /// Half-to-full of the step: fixed steps would have every client that met the same outage
    /// reconnect on the same ticks.
    static func reconnectDelay(_ attempt: Int) -> TimeInterval {
        let steps: [TimeInterval] = [1, 2, 4]
        return (attempt < steps.count ? steps[attempt] : 5) * Double.random(in: 0.5...1)
    }

    private static func attempt<F: StreamFolder>(
        _ request: URLRequest,
        onText: (String) -> Void,
        onProgress: () -> Void
    ) async throws -> F {
        let (bytes, response) = try await session.bytes(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        guard status == 200 else {
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            throw ProviderError.from(status: status, body: body,
                                     retryAfterHeader: http?.value(forHTTPHeaderField: "retry-after"))
        }

        var lines = SSELineSplitter()
        var parser = SSEParser()
        var folder = F()
        for try await byte in bytes {
            guard let line = lines.feed(byte), let event = parser.feed(line: line) else { continue }
            // Only a delivered event proves progress.
            onProgress()
            if try folder.apply(event, onText: onText) { return folder }
        }
        if folder.completeWithoutTerminal { return folder }
        throw ProviderError(code: "stream_closed", message: "The connection closed mid-reply.")
    }
}
