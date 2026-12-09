import Foundation

/// The Easy version of an article: a story of its core idea, and the body
/// retold in plain words (docs/superpowers/specs/2026-12-09-easy-version-design.md).
/// The pure half — the parts, the prompts, and reading the model's markdown.
/// `RetellingService` runs the model.
enum EasyRetelling {
    struct Term: Equatable {
        let name: String
        let definition: String
    }

    /// Characters per part. The on-device model's context is about 4,096
    /// tokens and has to hold the instructions, the part and its retelling; at
    /// roughly four characters a token, 2,400 leaves room for all three.
    static let chunkLimit = 2400

    /// The body in parts of at most `limit` characters: whole paragraphs where
    /// they fit, a long paragraph split between sentences.
    static func chunks(_ text: String, limit: Int = chunkLimit) -> [String] {
        var parts: [String] = []
        var current = ""
        func add(_ piece: String, joiner: String) {
            if current.isEmpty {
                current = piece
            } else if current.count + joiner.count + piece.count <= limit {
                current += joiner + piece
            } else {
                parts.append(current)
                current = piece
            }
        }
        let paragraphs = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for paragraph in paragraphs {
            if paragraph.count <= limit {
                add(paragraph, joiner: "\n\n")
                continue
            }
            for (i, sentence) in sentences(paragraph, limit: limit).enumerated() {
                add(sentence, joiner: i == 0 ? "\n\n" : " ")
            }
        }
        if !current.isEmpty { parts.append(current) }
        return parts
    }

    /// A sentence longer than the limit — a code dump, a table flattened to
    /// one line — is cut into slices: rare, and a part the model can't hold is
    /// worse than one cut mid-word.
    private static func sentences(_ paragraph: String, limit: Int) -> [String] {
        var result: [String] = []
        paragraph.enumerateSubstrings(in: paragraph.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard var rest = sentence?.trimmingCharacters(in: .whitespaces)[...], !rest.isEmpty else { return }
            while rest.count > limit {
                result.append(String(rest.prefix(limit)))
                rest = rest.dropFirst(limit)
            }
            result.append(String(rest))
        }
        return result
    }

    /// The reader's unlit Concepts in this article: the terms the retelling
    /// keeps in bold and explains. Lit ones they already know.
    @MainActor static func glossary(for concepts: [Concept]) -> [Term] {
        concepts.filter { !KnowledgePathEngine.isLit($0) }
            .map { Term(name: $0.name, definition: $0.conceptDefinition) }
    }

    static func retellInstructions(glossary: [Term]) -> String {
        var text = """
        You retell one part of a technical article for a beginner. Keep every \
        fact, in the same order, and add none: no opinions and no examples the \
        article does not give. Use short sentences and everyday words, and \
        explain other jargon in passing. Write plain paragraphs with no \
        headings or lists. Reply with the retold text only.
        """
        guard !glossary.isEmpty else { return text }
        text += """
        \n\nThese terms are new to this reader. Where one appears, keep the term, \
        write it in bold like **Term**, and the first time follow it with a \
        short explanation in parentheses:
        """
        for term in glossary {
            text += term.definition.isEmpty ? "\n- \(term.name)" : "\n- \(term.name): \(term.definition)"
        }
        return text
    }

    static let storyInstructions = """
    You explain the core idea of a technical article to a beginner as a short \
    story: 4 to 6 sentences about an everyday situation that works the way the \
    idea does. Then one plain sentence saying what the article is about. Use \
    only ideas from the article. Plain text, no headings.
    """

    static let conceptScheme = "techpulse-concept"

    /// The model's markdown as display text. A bold glossary term links to its
    /// Concept by the Concept's own name, whatever case the model wrote it in.
    /// Every other link is dropped: the article text reaches the prompt, so a
    /// link the model writes may be one the feed planted.
    static func attributed(_ markdown: String, linking names: [String]) -> AttributedString {
        var text = (try? AttributedString(
            markdown: markdown,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(markdown)
        text.link = nil
        text.imageURL = nil

        let byKey = Dictionary(names.map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        let bold = text.runs.filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
            .map(\.range)
        for range in bold {
            let key = String(text[range].characters).trimmingCharacters(in: .whitespaces).lowercased()
            if let name = byKey[key], let url = link(to: name) {
                text[range].link = url
            }
        }
        return text
    }

    private static func link(to name: String) -> URL? {
        var components = URLComponents()
        components.scheme = conceptScheme
        components.path = name
        return components.url
    }

    /// The Concept name a retelling link points at; nil for any other URL.
    static func conceptName(in url: URL) -> String? {
        guard url.scheme == conceptScheme else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.path
    }
}
