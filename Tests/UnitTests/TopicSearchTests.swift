import Testing
import Foundation
import SwiftData
@testable import TechPulse

@Suite("Topic search")
struct TopicSearchTests {
    @Test("arXiv query: https, phrase-quoted, separator-safe, capped results")
    func queryURL() throws {
        let url = try #require(TopicSearchService.queryURL(for: "LoRA / QLoRA"))
        let string = url.absoluteString
        #expect(string.hasPrefix("https://export.arxiv.org/api/query?"))
        #expect(string.contains("%22LoRA%20QLoRA%22"))   // slash dropped, phrase quoted
        #expect(string.contains("max_results=\(TopicSearchService.defaultLimit)"))
        #expect(string.contains("sortBy=submittedDate"))
    }

    @Test("query with nothing alphanumeric → nil, not a garbage request")
    func emptyQuery() {
        #expect(TopicSearchService.queryURL(for: " /·— ") == nil)
    }
}

// MARK: - Driving the service against a stubbed arXiv

/// Every test that stubs arXiv lives here, in one `.serialized` suite.
///
/// `StubTransport.Route` is keyed by host and path, deliberately not by
/// query, so two suites stubbing `export.arxiv.org/api/query` are stubbing
/// the *same* route — and Swift Testing runs suites in parallel, so the one
/// that served last wins whichever request lands next. A second suite doing
/// this would not fail loudly; it would hand a test the other's reply, which
/// is the shape of green-for-the-wrong-reason #26 and #30 were about. Adding
/// arXiv tests here rather than beside them is what keeps that impossible.

@MainActor
@Suite("Topic search against a stubbed arXiv", .serialized)
struct TopicSearchStubbedTests {

    /// Stubs the arXiv host only, so nothing else a parallel test does is
    /// affected. Registered globally rather than through an injected
    /// `URLSession`, because `TopicSearchService` has no session to inject and
    /// adding one would be production surface bought for a test — the trade
    /// ADR-0006 weighed for `AnthropicClient` ("transport is not what anyone
    /// got wrong"). `AnthropicClient` does carry a `session`, which
    /// `ByoKeyTests` stubs through `StubTransport.session()`; that is the
    /// scoped form of the same technique.
    private static let queryURL = URL(string: "https://export.arxiv.org/api/query")!

    /// Registers the stub for this suite's host and serves `body` from the
    /// arXiv query endpoint. Undone by the caller's `defer`.
    private func stubArxiv(_ body: Data, status: Int = 200) {
        StubTransport.registerGlobally()
        StubTransport.serve(Self.queryURL, status: status, body: body)
    }

    private func stopStubbingArxiv() {
        StubTransport.unregisterGlobally()
        StubTransport.stopServing(host: Self.queryURL.host()!)
    }

    private static let store = TestStore()
    private func makeContext() throws -> ModelContext { try Self.store.makeContext() }

    /// A valid Atom entry, padded past the cap by a comment the parser would
    /// otherwise skip — so the *only* reason to refuse it is its size.
    private func atomFeed(id: String, padding: Int) -> Data {
        let filler = String(repeating: "x", count: padding)
        return Data("""
        <?xml version="1.0"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
          <entry>
            <title>A survey of sparse attention</title>
            <id>\(id)</id>
            <link href="https://arxiv.org/abs/2608.00001"/>
            <summary>Short summary.</summary>
            <updated>2026-08-01T08:30:00Z</updated>
          </entry>
          <!-- \(filler) -->
        </feed>
        """.utf8)
    }

    @Test("an over-cap search response is refused before it is parsed")
    func overCapIsNotParsed() async throws {
        let context = try makeContext()
        let concept = Concept(name: "Sparse Attention", category: "LLMs", definition: "d")
        context.insert(concept)

        stubArxiv(atomFeed(id: "arxiv:over-cap", padding: ResponseLimit.maxBytes))
        defer { stopStubbingArxiv() }

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        // Not `.found(0)`: an over-cap response was never parsed, so nothing is
        // known about what arXiv sent back (#63).
        #expect(outcome == .nothingLearned)
        #expect(try context.fetch(FetchDescriptor<Article>()).isEmpty,
                "an over-cap response must leave nothing behind, not a partly filed Article")
    }

    /// The control. Without it, the test above passes just as well when the
    /// stub never intercepts and the fetch simply fails — which is exactly the
    /// green-for-the-wrong-reason #26 and #30 were about.
    @Test("the same feed under the cap is parsed, so the refusal is the cap and not the stub")
    func underCapIsParsed() async throws {
        let context = try makeContext()
        let concept = Concept(name: "Rotary Embeddings", category: "LLMs", definition: "d")
        context.insert(concept)

        stubArxiv(atomFeed(id: "arxiv:under-cap", padding: 0))
        defer { stopStubbingArxiv() }

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        #expect(outcome == .found(1))
        #expect(try context.fetch(FetchDescriptor<Article>()).count == 1)
    }

    // MARK: - What the reader is told (#63)

    private func concept(_ name: String, in context: ModelContext) -> Concept {
        let concept = Concept(name: name, category: "Foundations", definition: "d")
        context.insert(concept)
        return concept
    }

    /// An arXiv-shaped Atom reply carrying `count` distinct papers.
    private func atomFeed(count: Int) -> Data {
        let entries = (0..<count).map { number in
            """
            <entry>
              <title>A paper about diffusion, number \(number)</title>
              <id>http://arxiv.org/abs/2608.1\(number)</id>
              <link href="http://arxiv.org/abs/2608.1\(number)"/>
              <summary>Some abstract.</summary>
              <updated>2026-08-2\(number % 10)T00:00:00Z</updated>
            </entry>
            """
        }.joined(separator: "\n")
        return Data("""
        <?xml version="1.0"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
        \(entries)
        </feed>
        """.utf8)
    }

    @Test("A host that refused has said nothing about what it holds")
    func refusalIsNotAnEmptyResult() async throws {
        let context = try makeContext()
        let concept = concept("Diffusion Model", in: context)
        stubArxiv(Data("Rate exceeded.".utf8), status: 429)
        defer { stopStubbingArxiv() }

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        // The reader was told "No new matches right now" for this — a claim
        // about arXiv's contents that nothing supports (#63).
        #expect(outcome == .nothingLearned)
    }

    @Test("A 200 that is not a feed is not an empty feed")
    func aPageThatIsNotAFeedIsNotAnAnswer() async throws {
        let context = try makeContext()
        let concept = concept("Diffusion Model", in: context)
        // An interstitial, a captive portal, an error page: 200, parseable as
        // XML, and carrying no entries. Counting its zero entries as "arXiv has
        // nothing" is the same untrue claim by a different route — which is why
        // `RSSParser.read` reports `isFeedDocument` at all (#58).
        stubArxiv(Data("<html><body>Please try again later.</body></html>".utf8))
        defer { stopStubbingArxiv() }

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        #expect(outcome == .nothingLearned)
    }

    @Test("An arXiv error document is not an article")
    func anErrorDocumentIsNotAnArticle() async throws {
        let context = try makeContext()
        let concept = concept("Diffusion Model", in: context)
        // arXiv answers a malformed query with HTTP 200 and a valid Atom feed
        // whose one entry *is* the error. Filed as-is it becomes an Article
        // titled "Error" and reported as "Added 1 fresh article ✓".
        stubArxiv(Data("""
        <?xml version="1.0"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
          <entry>
            <title>Error</title>
            <id>http://arxiv.org/api/errors#incorrect_id_format_for_bogus</id>
            <link href="http://arxiv.org/api/errors"/>
            <summary>incorrect id format for bogus</summary>
            <updated>2026-08-31T00:00:00Z</updated>
          </entry>
        </feed>
        """.utf8))
        defer { stopStubbingArxiv() }

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        #expect(outcome == .nothingLearned)
        #expect(try context.fetch(FetchDescriptor<Article>()).isEmpty,
                "an error document must not be filed as something to read")
    }

    @Test("A search files every paper arXiv returned, past the old ceiling of three")
    func filesMoreThanTheOldLimit() async throws {
        let context = try makeContext()
        let concept = concept("Diffusion Model", in: context)
        stubArxiv(atomFeed(count: TopicSearchService.defaultLimit))
        defer { stopStubbingArxiv() }

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        // The button only appears below three Articles and stops offering after
        // one answer, so a limit of three capped this at "two Articles become
        // five, once, ever" (#63).
        #expect(outcome == .found(TopicSearchService.defaultLimit))
        #expect(concept.articles.count == TopicSearchService.defaultLimit)
    }

    @Test("arXiv answering with nothing is a real answer, not a failure")
    func anEmptyAnswerIsStillAnAnswer() async throws {
        let context = try makeContext()
        let concept = concept("Diffusion Model", in: context)
        stubArxiv(atomFeed(count: 0))
        defer { stopStubbingArxiv() }

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        // The one case where "No new matches right now" is true. Keeping it
        // distinct from `.nothingLearned` is the whole point.
        #expect(outcome == .found(0))
    }
}
