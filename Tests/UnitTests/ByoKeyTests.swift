import Testing
import Foundation
import SwiftData
@testable import TechPulse

// Coverage for the BYO-key path — the one place anything leaves the device
// besides a feed fetch and the arXiv topic search. `KeychainStore` and
// `AnthropicClient` were back-ported from CareerPulse on 2026-07-14 without
// their tests; these are those tests, brought across as CareerPulse retires
// (#16).

// MARK: - Keychain

@Suite("Keychain store", .serialized)
struct KeychainStoreTests {
    /// Not the real account name: a failed cleanup must never be able to delete
    /// the key the app is actually using on this simulator.
    private let account = "unit-test-key"

    @Test("save → read → update → delete round trip")
    func roundTrip() {
        KeychainStore.delete(account: account)

        // Unsigned simulator test hosts can't reach the Keychain at all
        // (errSecMissingEntitlement, -34018) — an environment limit, not a code
        // bug, since the real app runs signed. Bail on exactly that status, but
        // assert the one thing that must hold when we do: an unreachable
        // Keychain reads as empty. Otherwise this early return would be a way
        // for the whole test to pass having checked nothing, which is the
        // failure mode #16 found in the XXE test next door.
        let status = KeychainStore.saveStatus("sk-ant-test-1", account: account)
        guard status != errSecMissingEntitlement else {
            #expect(KeychainStore.read(account: account) == nil,
                    "Keychain unreachable here, so the round trip did not run")
            return
        }
        #expect(status == errSecSuccess)
        #expect(KeychainStore.read(account: account) == "sk-ant-test-1")

        // Saving twice must update in place. `saveStatus` calls `SecItemUpdate`
        // first and only adds on `errSecItemNotFound`; get that order wrong and
        // the second save fails as a duplicate item.
        #expect(KeychainStore.save("sk-ant-test-2", account: account))
        #expect(KeychainStore.read(account: account) == "sk-ant-test-2")

        #expect(KeychainStore.delete(account: account))
        #expect(KeychainStore.read(account: account) == nil)
    }

    /// Whether this process can reach the Keychain at all. Asked as a trait, so
    /// an unsigned test host records a skip rather than a pass that checked
    /// nothing.
    private static var keychainReachable: Bool {
        let probe = "unit-test-probe"
        defer { KeychainStore.delete(account: probe) }
        return KeychainStore.saveStatus("probe", account: probe) != errSecMissingEntitlement
    }

    /// The protection class is the whole promise of storing the key here:
    /// readable only after first unlock, on this device, and never synced.
    @Test("the saved key stays on this device and is never synced",
          .enabled(if: keychainReachable, "Keychain unreachable here (errSecMissingEntitlement)"))
    func protectionClass() throws {
        let account = "unit-test-protection"
        defer { KeychainStore.delete(account: account) }
        #expect(KeychainStore.saveStatus("sk-ant-test-3", account: account) == errSecSuccess)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.johnchen.TechPulse",
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        let attributes = try #require(result as? [String: Any])
        #expect(attributes[kSecAttrAccessible as String] as? String
                == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect((attributes[kSecAttrSynchronizable as String] as? Bool ?? false) == false)
    }
}

// MARK: - Anthropic client

/// One serialized parent for the two suites that share the Anthropic host stub
/// and the live `anthropic-api-key` Keychain item. `.serialized` orders only
/// within a suite and the suites nested in it, so sharing a parent is what
/// stops a path test's `"}{"` reply or dummy key leaking into the other.
@Suite("Anthropic host and live key", .serialized) struct AnthropicHostAndKey {}

extension AnthropicHostAndKey {
@Suite("Anthropic client", .serialized)
struct AnthropicClientTests {

    /// Replays a canned response for Anthropic's endpoint, so the request shape
    /// can be asserted without a key or a network call. Installed on the
    /// session `AnthropicClient` takes rather than process-wide — the scoped
    /// form, which needs no global registration to undo.
    ///
    /// The seam this uses is the one ADR-0006 was corrected to describe (#34):
    /// the *call site* takes no injected client, and the type does take a
    /// session — which is what makes the destination and the headers assertable
    /// at all, and the reason `AnthropicClient.session` is not dead code.
    private func stub(status: Int, body: String) -> AnthropicClient {
        StubTransport.stopServing(host: AnthropicClient.endpoint.host()!)
        StubTransport.serve(AnthropicClient.endpoint, status: status, body: body)
        return AnthropicClient(session: StubTransport.session())
    }

    @Test("sends the key and version headers to Anthropic, and extracts the text")
    func requestShape() async throws {
        let client = stub(status: 200, body: #"{"content":[{"type":"text","text":"hello"}]}"#)

        let text = try await client.complete(system: "sys", user: "usr", apiKey: "sk-ant-unit")
        #expect(text == "hello")

        let request = try #require(StubTransport.lastRequest(to: AnthropicClient.endpoint.host()!))
        // The destination is part of the privacy claim: the key goes to
        // Anthropic directly and through no server of ours.
        #expect(request.url == AnthropicClient.endpoint)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-ant-unit")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")

        let body = try #require(Self.body(of: request))
        let decoded = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(decoded["model"] as? String == AnthropicClient.model)
        #expect(decoded["system"] as? String == "sys")
        let messages = try #require(decoded["messages"] as? [[String: Any]])
        #expect(messages.count == 1)
        #expect(messages.first?["role"] as? String == "user")
        #expect(messages.first?["content"] as? String == "usr")
    }

    @Test("a rejected key surfaces the status and a message naming the key")
    func unauthorized() async throws {
        let client = stub(status: 401, body: #"{"error":{"message":"invalid x-api-key"}}"#)

        let error = try #require(await #expect(throws: AnthropicClient.ClientError.self) {
            _ = try await client.complete(system: "s", user: "u", apiKey: "bad")
        })
        guard case .badStatus(let code, _) = error else {
            Issue.record("expected badStatus, got \(error)")
            return
        }
        #expect(code == 401)
        // The reader has to be told to go fix the key, not shown a raw 401.
        #expect(error.errorDescription?.contains("key") == true)
    }

    @Test("a 200 carrying no text block is an error, not an empty answer")
    func emptyResponse() async throws {
        // Anthropic answers 200 with a `content` array that need not hold a
        // text block. Returning "" here would render as a blank explanation
        // rather than as the failure it is.
        let client = stub(status: 200, body: #"{"content":[]}"#)

        let error = try #require(await #expect(throws: AnthropicClient.ClientError.self) {
            _ = try await client.complete(system: "s", user: "u", apiKey: "sk-ant-unit")
        })
        guard case .emptyResponse = error else {
            Issue.record("expected emptyResponse, got \(error)")
            return
        }
    }

    /// The fourth fetcher. `PRIVACY.md` claims the 5 MB cap for every response
    /// the app fetches, and the model's reply is one of them — a claim that was
    /// false the moment it was widened for #28 unless this path is bounded too.
    @Test("an over-cap reply is refused before it is decoded")
    func oversizedResponse() async throws {
        // Valid JSON that would parse to "hello", padded past the cap. The only
        // reason to refuse it is its size.
        let padding = String(repeating: "x", count: ResponseLimit.maxBytes)
        let client = stub(status: 200,
                          body: #"{"content":[{"type":"text","text":"hello"}],"pad":"\#(padding)"}"#)

        let error = try #require(await #expect(throws: AnthropicClient.ClientError.self) {
            _ = try await client.complete(system: "s", user: "u", apiKey: "sk-ant-unit")
        })
        guard case .oversizedResponse = error else {
            Issue.record("expected oversizedResponse, got \(error)")
            return
        }
    }

    @Test("the same reply under the cap is decoded, so the refusal is the cap")
    func underCapResponseIsDecoded() async throws {
        let client = stub(status: 200, body: #"{"content":[{"type":"text","text":"hello"}]}"#)
        let text = try await client.complete(system: "s", user: "u", apiKey: "sk-ant-unit")
        #expect(text == "hello")
    }

    // MARK: Reading a JSON object out of a reply (P4, abuse case A1)

    private struct Probe: Decodable, Equatable { let name: String }

    @Test("a reply with no well-ordered object in it reads as nothing, not a crash",
          arguments: ["}{", "} x {", "no braces", "", "{", "}"])
    func decodeObjectRejects(_ reply: String) {
        #expect(AnthropicClient.decodeObject(Probe.self, from: reply) == nil)
    }

    @Test("a fenced object with prose around it decodes")
    func decodeObjectReadsFenced() {
        let reply = "Here you go:\n```json\n{\"name\": \"LoRA\"}\n```\nHope that helps."
        #expect(AnthropicClient.decodeObject(Probe.self, from: reply) == Probe(name: "LoRA"))
    }

    // The two call sites, driven with a model reply of "}{". Before P4 each
    // built `text[start...end]` with start after end and trapped.

    private static let dummyKey = "sk-ant-test-p4"

    /// The opt-in path is reachable only with no on-device model and a
    /// Keychain this process can write. Anywhere else this is a recorded skip.
    private static let optInReachable: @Sendable () async -> Bool = {
        guard await !IntelligenceService.isModelAvailable else { return false }
        let probe = "unit-test-probe-p4"
        defer { KeychainStore.delete(account: probe) }
        return KeychainStore.saveStatus("probe", account: probe) != errSecMissingEntitlement
    }

    /// Serves a 200 whose text block is "}{" on the shared session, with the
    /// dummy key in the live account, and puts back whatever key was there.
    /// A real key is never deleted; a dummy left by a killed run is stale.
    @MainActor
    private func withBrokenReply(_ body: @MainActor () async throws -> Void) async rethrows {
        var original = KeychainStore.read()
        if original == Self.dummyKey { KeychainStore.delete(); original = nil }
        defer {
            if let original { KeychainStore.save(original) } else { KeychainStore.delete() }
        }
        #expect(KeychainStore.save(Self.dummyKey))

        let host = AnthropicClient.endpoint.host()!
        StubTransport.stopServing(host: host)
        StubTransport.serve(AnthropicClient.endpoint,
                            body: #"{"content":[{"type":"text","text":"}{"}]}"#)
        StubTransport.registerGlobally()
        defer { StubTransport.unregisterGlobally() }

        try await body()
        // Without this an early return before the parse would pass for the
        // wrong reason.
        #expect(StubTransport.lastRequest(to: host) != nil)
    }

    @MainActor
    @Test("Go deeper with a \"}{\" reply adds nothing and does not crash",
          .enabled("needs the opt-in path: no on-device model, reachable Keychain", optInReachable))
    func deepenSurvivesBrokenReply() async throws {
        let context = try Self.store.makeContext()
        let parent = Concept(name: "Fine-tuning", category: "LLMs",
                             definition: "Adapting a trained model.")
        context.insert(parent)
        try context.save()

        try await withBrokenReply {
            #expect(await IntelligenceService.deepen(parent, context: context).isEmpty)
        }
        #expect(try context.fetch(FetchDescriptor<Concept>()).count == 1)
    }

    @MainActor
    @Test("Explain with a \"}{\" reply defines nothing and does not crash",
          .enabled("needs the opt-in path: no on-device model, reachable Keychain", optInReachable))
    func defineSurvivesBrokenReply() async throws {
        let context = try Self.store.makeContext()
        try await withBrokenReply {
            #expect(await IntelligenceService.define(
                term: "LoRA", excerpt: "Fine-tuning with LoRA adapters.", context: context) == nil)
        }
        #expect(try context.fetch(FetchDescriptor<Concept>()).isEmpty)
    }

    @MainActor private static let store = TestStore()

    /// `URLProtocol` may deliver a body as a stream rather than as `httpBody`.
    private static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}
}
