import Foundation
import NaturalLanguage

/// Finds the passages in what you've read that bear on a question, so the
/// on-device model answers from your reading rather than from its own memory.
/// Plain strings in, ranked passages out: the model, SwiftData and the view
/// stay outside, which is what lets the tests hold it to its word.
enum ReadingSearch {
    struct Document: Sendable {
        let title: String
        let text: String
    }

    struct Hit: Equatable, Sendable {
        /// Index into the documents searched.
        let document: Int
        let passage: String
    }

    /// Four passages this long fit the on-device model's context with room
    /// left for the question, the instructions and the answer.
    static let passageLimit = 600

    // ponytail: keyword overlap misses synonyms ("LLM" vs "language model");
    // move to NLEmbedding sentence vectors if answers miss obvious articles.
    static func search(_ question: String, in documents: [Document], limit: Int = 4) -> [Hit] {
        let terms = Set(words(question))
        guard !terms.isEmpty else { return [] }

        // A passage is found by its own words and by its article's title.
        let candidates = documents.enumerated().flatMap { index, document in
            let title = Set(words(document.title))
            return passages(of: document.text).map { passage in
                (document: index, passage: passage, words: title.union(words(passage)))
            }
        }
        // Rarer terms count for more: "rag" says more than "model" does.
        let total = Double(candidates.count)
        var weight: [String: Double] = [:]
        for term in terms {
            let containing = candidates.filter { $0.words.contains(term) }.count
            weight[term] = log(1 + total / Double(1 + containing))
        }

        var scored: [(order: Int, score: Double)] = []
        for (order, candidate) in candidates.enumerated() {
            let score = terms.intersection(candidate.words).reduce(0.0) { $0 + weight[$1, default: 0] }
            if score > 0 { scored.append((order, score)) }
        }
        // Ties keep reading order, so the same question finds the same passages.
        scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
        return scored.prefix(limit).map {
            Hit(document: candidates[$0.order].document, passage: candidates[$0.order].passage)
        }
    }

    /// The prompt that goes with the hits. Passages are numbered from 1 so the
    /// model can say which it used.
    static func prompt(question: String, hits: [Hit], titles: [String]) -> String {
        let numbered = hits.enumerated().map { index, hit in
            "[\(index + 1)] From “\(titles[hit.document])”: \(hit.passage)"
        }
        return (numbered + ["", "Question: \(question)"]).joined(separator: "\n")
    }

    /// The documents behind the passage numbers the model cited, in the order
    /// cited, each once. Model output is not trusted: a number that was never
    /// offered is dropped rather than looked up.
    static func cited(_ numbers: [Int], of hits: [Hit]) -> [Int] {
        var seen = Set<Int>()
        return numbers
            .filter { hits.indices.contains($0 - 1) }
            .map { hits[$0 - 1].document }
            .filter { seen.insert($0).inserted }
    }

    /// Runs of whole sentences up to `passageLimit` characters. A single
    /// sentence longer than that is cut, not dropped.
    static func passages(of text: String) -> [String] {
        let plain = text.strippingHTML.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = plain
        var passages: [String] = []
        var current = ""
        tokenizer.enumerateTokens(in: plain.startIndex..<plain.endIndex) { range, _ in
            let sentence = String(plain[range].prefix(passageLimit)).trimmingCharacters(in: .whitespaces)
            if current.count + sentence.count + 1 > passageLimit, !current.isEmpty {
                passages.append(current)
                current = ""
            }
            current += current.isEmpty ? sentence : " " + sentence
            return true
        }
        if !current.isEmpty { passages.append(current) }
        return passages
    }

    /// Lowercased content words, with a trailing plural "s" folded away
    /// ("agents" finds "agent") and the filler a question is made of dropped.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 1 && !fillers.contains($0) }
            .map { $0.count > 3 && $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : $0 }
    }

    private static let fillers: Set<String> = [
        "a", "about", "an", "and", "any", "are", "as", "at", "be", "by", "can",
        "did", "do", "does", "explain", "for", "from", "had", "has", "have", "how",
        "in", "is", "it", "its", "me", "my", "of", "on", "or", "read", "say",
        "said", "tell", "that", "the", "their", "there", "this", "to", "was",
        "were", "what", "when", "where", "which", "who", "why", "with", "you",
        "your",
    ]
}
