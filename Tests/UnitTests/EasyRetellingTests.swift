import Testing
import Foundation
@testable import TechPulse

@Suite("Easy version")
@MainActor
struct EasyRetellingTests {

    // MARK: Parts — the model's context holds ~4k tokens, so the body goes in pieces

    @Test("an empty body has no parts, a short one is one part")
    func shortBodies() {
        #expect(EasyRetelling.chunks("  \n\n ").isEmpty)
        #expect(EasyRetelling.chunks("One paragraph.") == ["One paragraph."])
    }

    @Test("paragraphs are packed into parts without splitting one that fits")
    func packsParagraphs() {
        let a = String(repeating: "a", count: 60), b = String(repeating: "b", count: 60)
        let c = String(repeating: "c", count: 60)
        let parts = EasyRetelling.chunks("\(a)\n\n\(b)\n\n\(c)", limit: 130)
        #expect(parts == ["\(a)\n\n\(b)", c])
    }

    @Test("a paragraph over the limit splits between sentences, and nothing is lost")
    func splitsLongParagraph() {
        let sentences = (1...12).map { "Sentence number \($0) says one thing." }
        let body = sentences.joined(separator: " ")
        let parts = EasyRetelling.chunks(body, limit: 120)
        #expect(parts.count > 1)
        #expect(parts.allSatisfy { $0.count <= 120 })
        let words = { (s: String) in s.split(whereSeparator: \.isWhitespace) }
        #expect(parts.flatMap(words) == words(body))
    }

    // MARK: Glossary — only what this reader has not lit

    @Test("the glossary holds only unlit Concepts, and the prompt names them")
    func glossaryIsUnlitOnly() {
        let fresh = Concept(name: "RAG", category: "LLMs", definition: "Looking things up first")
        let known = Concept(name: "Tokenizer", category: "LLMs", definition: "Splits text")
        known.isMarkedKnown = true
        let glossary = EasyRetelling.glossary(for: [fresh, known])
        #expect(glossary.map(\.name) == ["RAG"])

        let instructions = EasyRetelling.retellInstructions(glossary: glossary)
        #expect(instructions.contains("RAG: Looking things up first"))
        #expect(!instructions.contains("Tokenizer"))
        #expect(!EasyRetelling.retellInstructions(glossary: []).contains("**"))
    }

    // MARK: Turning the model's markdown into text

    @Test("a bold glossary term links to its Concept, by its canonical name")
    func boldTermLinks() throws {
        let text = EasyRetelling.attributed("Here **rag** (looking things up) helps.",
                                            linking: ["RAG"])
        let run = try #require(text.runs.first { $0.link != nil })
        #expect(String(text[run.range].characters) == "rag")
        #expect(EasyRetelling.conceptName(in: try #require(run.link)) == "RAG")
        #expect(String(text.characters) == "Here rag (looking things up) helps.")
    }

    @Test("bold that is not a glossary term stays bold and goes nowhere")
    func otherBoldUnlinked() {
        let text = EasyRetelling.attributed("A **big** step.", linking: ["RAG"])
        #expect(text.runs.allSatisfy { $0.link == nil })
        #expect(text.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
    }

    @Test("links the model writes are removed — feed text reaches the prompt")
    func modelLinksStripped() {
        let text = EasyRetelling.attributed("Read [this](https://evil.example) now.",
                                            linking: [])
        #expect(text.runs.allSatisfy { $0.link == nil })
        #expect(String(text.characters) == "Read this now.")
    }

    @Test("a Concept name with spaces survives the round trip through a link")
    func nameRoundTrip() throws {
        let text = EasyRetelling.attributed("**Mixture of Experts**", linking: ["Mixture of Experts"])
        let link = try #require(text.runs.first?.link)
        #expect(EasyRetelling.conceptName(in: link) == "Mixture of Experts")
        #expect(EasyRetelling.conceptName(in: URL(string: "https://example.com/x")!) == nil)
    }
}
