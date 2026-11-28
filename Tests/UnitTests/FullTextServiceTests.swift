import Testing
import Foundation
import SwiftData
@testable import TechPulse

@Suite("Full-text extraction")
struct FullTextServiceTests {

    private func paragraph(_ index: Int) -> String {
        "<p>Paragraph \(index): " + String(repeating: "meaningful readable sentence content ", count: 3) + "</p>"
    }

    @Test("prefers the <article> region and drops script/style/nav crumbs")
    func articleRegion() throws {
        let html = """
        <html><head><style>body { color: red }</style>
        <script>var tracking = "junk that must not appear";</script></head>
        <body>
        <nav><p>Home News About Subscribe Cookie settings</p></nav>
        <article>
        \((1...6).map(paragraph).joined())
        <p>Share</p>
        </article>
        <footer><p>All rights reserved worldwide by the publisher corporation.</p></footer>
        </body></html>
        """
        let text = try #require(FullTextService.extractReadableText(html: html))
        #expect(text.contains("Paragraph 1"))
        #expect(text.contains("Paragraph 6"))
        #expect(!text.contains("tracking"))
        #expect(!text.contains("Share"))                 // < 60-char crumb dropped
        #expect(!text.contains("rights reserved"))       // outside <article>
    }

    @Test("falls back to whole-page paragraphs without <article>")
    func wholePage() throws {
        let html = "<html><body><div>" + (1...6).map(paragraph).joined() + "</div></body></html>"
        let text = try #require(FullTextService.extractReadableText(html: html))
        #expect(text.contains("Paragraph 3"))
    }

    @Test("too little text → nil (paywall / JS-rendered page)")
    func tooShort() {
        let html = "<html><body><article><p>Please enable JavaScript to continue reading this content here.</p></article></body></html>"
        #expect(FullTextService.extractReadableText(html: html) == nil)
    }

    @Test("entities decoded via strippingHTML")
    func entities() throws {
        let body = "<p>" + String(repeating: "Research &amp; development matters greatly in modern systems engineering. ", count: 8) + "</p>"
        let html = "<article>\(body)</article>"
        let text = try #require(FullTextService.extractReadableText(html: html))
        #expect(text.contains("Research & development"))
    }
}

/// What the fetch refuses before it reads anything: a link that is not https,
/// and a reply over `ResponseLimit.maxBytes`. Either way the reader keeps the
/// snippet they had.
@MainActor
@Suite("Full-text fetching", .serialized)
struct FullTextFetchTests {

    private static let store = TestStore()
    private static let host = "fulltext.test"
    private static let snippet = "A short teaser."

    private func article(link: String, in context: ModelContext) -> Article {
        let article = Article(guid: link, title: "t", content: Self.snippet,
                              publishedAt: .now, sourceName: "s")
        article.link = link
        context.insert(article)
        return article
    }

    private func fetch(_ article: Article, _ context: ModelContext) async {
        StubTransport.registerGlobally()
        defer { StubTransport.unregisterGlobally() }
        await FullTextService.fetchIfNeeded(article, context: context)
    }

    @Test("an http link is never requested, and the snippet stays")
    func anHTTPLinkIsNeverFetched() async throws {
        let context = try Self.store.makeContext()
        StubTransport.stopServing(host: Self.host)
        defer { StubTransport.stopServing(host: Self.host) }
        let link = "http://\(Self.host)/plain"
        StubTransport.serve(URL(string: link)!, body: "<article><p>" + String(repeating: "x", count: 800) + "</p></article>")
        let article = article(link: link, in: context)

        await fetch(article, context)

        #expect(StubTransport.requests(to: Self.host).isEmpty)
        #expect(article.content == Self.snippet)
    }

    @Test("a reply one byte over the cap leaves the snippet as it was")
    func anOversizedReplyIsNotRead() async throws {
        let context = try Self.store.makeContext()
        StubTransport.stopServing(host: Self.host)
        defer { StubTransport.stopServing(host: Self.host) }
        let link = "https://\(Self.host)/huge"
        // A page that would be read, were it not too big: only the cap stops it.
        let paragraphs = (1...8).map {
            "<p>Paragraph \($0): " + String(repeating: "meaningful readable sentence content ", count: 3) + "</p>"
        }.joined()
        let page = "<html><body><article>\(paragraphs)</article></body></html>"
        let body = page + String(repeating: " ", count: ResponseLimit.maxBytes + 1 - page.utf8.count)
        #expect(body.utf8.count == ResponseLimit.maxBytes + 1)
        StubTransport.serve(URL(string: link)!, body: body)
        let article = article(link: link, in: context)

        await fetch(article, context)

        #expect(StubTransport.requests(to: Self.host).count == 1, "the request went out")
        #expect(article.content == Self.snippet)
    }
}
