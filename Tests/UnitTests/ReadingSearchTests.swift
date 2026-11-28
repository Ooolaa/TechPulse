import Testing
@testable import TechPulse

/// "Ask what I've read" answers only from passages this search hands the
/// model, so what it finds — and what it refuses to find — is the feature.
@Suite("Reading search")
struct ReadingSearchTests {

    private let library: [ReadingSearch.Document] = [
        .init(title: "Quantization on a budget",
              text: "Smaller weights mean more requests per GPU. The quality loss is measured, not assumed."),
        .init(title: "How RAG grounds answers",
              text: "<p>Retrieval puts your documents in the prompt.</p><p>Chunking decides what the model sees.</p>"),
        .init(title: "Robots in the warehouse",
              text: "Pick-and-place arms learned from simulation before touching a real shelf."),
    ]

    @Test("finds the article a question is about, by its body or its title")
    func findsTheRightArticle() {
        let byBody = ReadingSearch.search("what did I read about GPU requests?", in: library)
        #expect(byBody.first?.document == 0)

        let byTitle = ReadingSearch.search("how does rag work", in: library)
        #expect(byTitle.first?.document == 1)
        #expect(byTitle.allSatisfy { !$0.passage.contains("<p>") }, "HTML reached the model")
    }

    @Test("a plural in the question still finds the singular in the text")
    func pluralsFold() {
        #expect(ReadingSearch.search("robot arms", in: library).first?.document == 2)
    }

    @Test("a question about nothing you've read finds nothing, rather than the nearest noise")
    func nothingMatches() {
        #expect(ReadingSearch.search("quantum chemistry", in: library).isEmpty)
        #expect(ReadingSearch.search("what did I read about it?", in: library).isEmpty,
                "a question made only of filler words matched something")
        #expect(ReadingSearch.search("   ", in: library).isEmpty)
    }

    @Test("passages stay short enough for the on-device model, however long the article")
    func passagesAreBounded() {
        let sentence = "Attention weighs which inputs matter for each output token. "
        let long = ReadingSearch.Document(title: "Attention", text: String(repeating: sentence, count: 200))
        let hits = ReadingSearch.search("attention inputs", in: [long], limit: 10)
        #expect(!hits.isEmpty)
        #expect(hits.allSatisfy { $0.passage.count <= ReadingSearch.passageLimit })
        #expect(hits.count <= 10)
    }

    @Test("the passages the model cites are trusted only when they were offered")
    func citationsAreChecked() {
        let hits = [ReadingSearch.Hit(document: 2, passage: "a"),
                    ReadingSearch.Hit(document: 0, passage: "b"),
                    ReadingSearch.Hit(document: 2, passage: "c")]
        // 1-based, as the prompt numbers them. 0, 9 and -1 were never offered;
        // passages 1 and 3 are the same article, which is listed once.
        #expect(ReadingSearch.cited([3, 0, 9, 1, -1, 2], of: hits) == [2, 0])
    }

    @Test("the prompt numbers each passage and names its article")
    func promptNumbersPassages() {
        let hits = ReadingSearch.search("GPU chunking", in: library)
        let prompt = ReadingSearch.prompt(question: "GPU chunking", hits: hits, titles: library.map(\.title))
        #expect(prompt.contains("[1]"))
        #expect(prompt.contains("[\(hits.count)]"))
        for hit in hits { #expect(prompt.contains(library[hit.document].title)) }
        #expect(prompt.hasSuffix("Question: GPU chunking"))
    }
}
