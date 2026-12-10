import Testing
import Foundation
import SwiftData
@testable import TechPulse

// One bound, three fetchers. `FeedSyncService` and `FullTextService` each
// carried their own copy of it and `TopicSearchService` carried none, so a
// search response — a URL built from a search term rather than from a Source
// the reader enabled — was handed to `RSSParser` at whatever size arrived (#28).

@Suite("Response limit")
struct ResponseLimitTests {

    private func ok(_ bytes: Int) -> (Data, URLResponse) {
        (Data(repeating: 0x61, count: bytes),
         HTTPURLResponse(url: URL(string: "https://example.com")!, statusCode: 200,
                         httpVersion: nil, headerFields: nil)!)
    }

    @Test("a response within the cap is worth parsing")
    func underCap() {
        let (data, response) = ok(1_000)
        #expect(ResponseLimit.accepts(data: data, response: response))
    }

    /// The documented promise is that responses *over* 5 MB are discarded, so
    /// exactly 5 MB is accepted. `FullTextService` used `<` and was stricter by
    /// one byte than the sentence in `PRIVACY.md`; this is the sentence.
    @Test("a response of exactly the cap is accepted, because the claim is 'over'")
    func exactlyAtCap() {
        let (data, response) = ok(ResponseLimit.maxBytes)
        #expect(ResponseLimit.accepts(data: data, response: response))
    }

    @Test("a response over the cap is refused")
    func overCap() {
        let (data, response) = ok(ResponseLimit.maxBytes + 1)
        #expect(!ResponseLimit.accepts(data: data, response: response))
    }

    @Test("a non-2xx response is refused whatever its size")
    func badStatus() {
        let response = HTTPURLResponse(url: URL(string: "https://example.com")!,
                                       statusCode: 404, httpVersion: nil, headerFields: nil)!
        #expect(!ResponseLimit.accepts(data: Data("small".utf8), response: response))
    }

    /// Matches what all three fetchers did before: a response that isn't HTTP
    /// has no status to judge, so only the size decides.
    @Test("a non-HTTP response is judged on size alone")
    func nonHTTPResponse() {
        let response = URLResponse(url: URL(string: "https://example.com")!,
                                   mimeType: nil, expectedContentLength: 0, textEncodingName: nil)
        #expect(ResponseLimit.accepts(data: Data("small".utf8), response: response))
        #expect(!ResponseLimit.accepts(data: Data(repeating: 0x61, count: ResponseLimit.maxBytes + 1),
                                       response: response))
    }
}
