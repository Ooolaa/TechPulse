import Foundation

/// Minimal Anthropic Messages API client — plain URLSession, no SDK, no
/// third-party code. The user's own key authorizes requests that go directly
/// to api.anthropic.com; nothing passes through any server of ours.
struct AnthropicClient {
    enum ClientError: LocalizedError {
        case badStatus(Int, String)
        case emptyResponse
        case oversizedResponse

        var errorDescription: String? {
            switch self {
            case .badStatus(let code, let body):
                code == 401 ? "The API key was rejected — check it in Settings."
                            : "Anthropic API error \(code): \(body.prefix(160))"
            case .emptyResponse: "The model returned an empty response."
            case .oversizedResponse: "The model's reply was too large to read."
            }
        }
    }

    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let model = "claude-sonnet-5"

    /// Load-bearing for the tests, not for production: every caller takes the
    /// default, and `AnthropicClientTests` replaces it to assert what reaches
    /// Anthropic — the key and version headers, the destination, and the body,
    /// which is the check ADR-0006 exists to keep possible. It reads as an
    /// unused seam and is not one; deleting it takes those five tests with it.
    var session: URLSession = .shared

    private struct RequestBody: Encodable {
        let model: String
        let max_tokens: Int
        let system: String
        let messages: [Message]
        struct Message: Encodable {
            let role: String
            let content: String
        }
    }

    private struct ResponseBody: Decodable {
        struct Content: Decodable { let type: String; let text: String? }
        let content: [Content]
    }

    /// Reads one JSON object out of a model's reply, tolerating ```json fences
    /// and prose either side. The reply is untrusted — feed text reaches the
    /// prompt that produces it — so a reply like `"} … {"` must read as `nil`,
    /// not build a range whose start is past its end (the trap P4 removed).
    nonisolated static func decodeObject<T: Decodable>(_: T.Type, from text: String) -> T? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"), start < end else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(String(text[start...end]).utf8))
    }

    /// One-shot completion; returns the model's text.
    func complete(system: String, user: String, maxTokens: Int = 4096,
                  apiKey: String) async throws -> String {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONEncoder().encode(RequestBody(
            model: Self.model, max_tokens: maxTokens, system: system,
            messages: [.init(role: "user", content: user)]
        ))

        let (data, response) = try await session.data(for: request)
        // Before the status check, because the error path renders the body as a
        // message: an over-cap reply must not be worked on to be complained
        // about. `ResponseLimit.accepts` is not used here — that predicate folds
        // in a status test this call site needs to answer for itself, so what is
        // shared is the number, which is the thing `PRIVACY.md` promises (#28).
        guard data.count <= ResponseLimit.maxBytes else { throw ClientError.oversizedResponse }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw ClientError.badStatus(status, String(data: data, encoding: .utf8) ?? "")
        }
        let decoded = try JSONDecoder().decode(ResponseBody.self, from: data)
        guard let text = decoded.content.first(where: { $0.type == "text" })?.text,
              !text.isEmpty else { throw ClientError.emptyResponse }
        return text
    }
}
