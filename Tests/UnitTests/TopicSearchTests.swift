import Testing
import Foundation
import SwiftData
@testable import TechPulse

@MainActor
@Suite("Topic search", .serialized)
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

    // MARK: - What the reader is told (#63)

    private func conceptAndContext(_ name: String) throws -> (Concept, ModelContext) {
        let context = ModelContext(try AppSchema.inMemoryContainer())
        let concept = Concept(name: name, category: "Foundations", definition: "d")
        context.insert(concept)
        return (concept, context)
    }

    @Test("A host that refused has said nothing about what it holds")
    func refusalIsNotAnEmptyResult() async throws {
        let (concept, context) = try conceptAndContext("Diffusion Model")
        let url = try #require(TopicSearchService.queryURL(for: concept.name))
        StubTransport.registerGlobally()
        defer { StubTransport.unregisterGlobally() }
        StubTransport.serve(url, status: 429, body: "Rate exceeded.")

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        // The reader was being told "No new matches right now" for this, which
        // is a claim about arXiv's contents that nothing supports. ADR-0011's
        // Probe has the vocabulary: nothing was learned.
        #expect(outcome == .nothingLearned)
    }

    /// An arXiv-shaped Atom reply carrying `count` distinct papers.
    private func atomFeed(count: Int) -> String {
        let entries = (0..<count).map { number in
            """
            <entry>
              <id>http://arxiv.org/abs/2608.0\(number)</id>
              <title>A paper about diffusion, number \(number)</title>
              <summary>Some abstract.</summary>
              <published>2026-08-2\(number % 10)T00:00:00Z</published>
              <link href="http://arxiv.org/abs/2608.0\(number)"/>
            </entry>
            """
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
        \(entries)
        </feed>
        """
    }

    @Test("A search files every paper arXiv returned, past the old ceiling of three")
    func filesMoreThanTheOldLimit() async throws {
        let (concept, context) = try conceptAndContext("Diffusion Model")
        let url = try #require(TopicSearchService.queryURL(for: concept.name))
        StubTransport.registerGlobally()
        defer { StubTransport.unregisterGlobally() }
        StubTransport.serve(url, body: atomFeed(count: TopicSearchService.defaultLimit))

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        // The button only appears below three Articles and disables itself after
        // one answer, so a limit of three capped this feature at "two Articles
        // become five, once, ever" (#63).
        #expect(outcome == .found(TopicSearchService.defaultLimit))
        #expect(concept.articles.count == TopicSearchService.defaultLimit)
    }

    @Test("arXiv answering with nothing is a real answer, not a failure")
    func anEmptyAnswerIsStillAnAnswer() async throws {
        let (concept, context) = try conceptAndContext("Diffusion Model")
        let url = try #require(TopicSearchService.queryURL(for: concept.name))
        StubTransport.registerGlobally()
        defer { StubTransport.unregisterGlobally() }
        StubTransport.serve(url, body: atomFeed(count: 0))

        let outcome = await TopicSearchService.findArticles(for: concept, context: context)

        // This is the one case where "No new matches right now" is true, and
        // keeping it distinct from `.nothingLearned` is the whole point.
        #expect(outcome == .found(0))
    }
}
