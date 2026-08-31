import Foundation
import SwiftData

/// On-demand article discovery for a single topic — the "pull" direction for
/// content, like Go deeper is for concepts: when a topic has few or no
/// articles, fetch the newest matching papers from the arXiv API (Atom, the
/// same format the feed parser already speaks) and file them as articles
/// tagged to that concept. User-initiated, so results bypass the daily
/// intake cap the same way Go deeper does.
@MainActor
enum TopicSearchService {

    /// What a search came to.
    ///
    /// Three answers rather than a count, for the reason ADR-0011 gives a Probe
    /// three: a host that refused, timed out or sent nothing usable has said
    /// nothing about what it holds. Reporting that as "no matches" is the app
    /// inventing a fact about arXiv's contents (#63).
    enum Outcome: Equatable {
        /// arXiv answered, and this many Articles are newly tagged to the
        /// Concept. **Zero is a real answer** — it searched, and nothing
        /// matched that the reader did not already have.
        case found(Int)
        /// arXiv did not answer. Not a claim about arXiv's contents, because
        /// none was learned.
        case nothingLearned
    }

    /// How many papers one search asks for.
    ///
    /// Was three, which made the ceiling of this feature a Concept going from
    /// two Articles to five, once — the button only appears below three, and
    /// disables itself after a single use. Ten is what the sheet can show
    /// (`recentArticles.prefix(10)`), so it is the point past which more
    /// results stop reaching the reader anyway, and it keeps one search to one
    /// modest request of a public API the app is a guest of.
    nonisolated static let defaultLimit = 10

    /// How arXiv identifies an error it is reporting inside an Atom feed.
    /// Documented by arXiv as the id of the single entry an errored query
    /// returns, alongside HTTP 200.
    nonisolated static let errorIDPrefix = "http://arxiv.org/api/errors"

    /// The `sourceName` these Articles carry. Not a Source — nobody subscribed
    /// to it — which is exactly why `FeedSyncService` has to be able to name it:
    /// what the reader pulled by hand must not spend what their Sources are
    /// rationed by (#63).
    nonisolated static let sourceName = "arXiv topic search"
    /// arXiv search: newest submissions matching the topic as a phrase.
    /// Pack names can carry separators ("LoRA / QLoRA") that break the query —
    /// normalize to plain words first. Returns nil if nothing queryable remains.
    nonisolated static func queryURL(for topic: String, limit: Int = defaultLimit) -> URL? {
        let words = topic
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }
        var components = URLComponents(string: "https://export.arxiv.org/api/query")!
        components.queryItems = [
            .init(name: "search_query", value: "all:\"\(words.joined(separator: " "))\""),
            .init(name: "sortBy", value: "submittedDate"),
            .init(name: "sortOrder", value: "descending"),
            .init(name: "max_results", value: String(limit)),
        ]
        return components.url
    }

    /// Fetches up to `limit` fresh articles for the concept and tags them to
    /// it. Returns how many articles are newly tagged (inserted or, if the
    /// paper was already cached, linked).
    @discardableResult
    static func findArticles(for concept: Concept, context: ModelContext,
                             limit: Int = defaultLimit) async -> Outcome {
        // Nothing queryable in the name, so nothing was asked and nothing
        // learned. Not `.found(0)`: arXiv was never given the chance to answer.
        guard let url = queryURL(for: concept.name, limit: limit) else { return .nothingLearned }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(FeedSyncService.userAgent, forHTTPHeaderField: "User-Agent")
        // A refusal, a timeout, no network, or more than `ResponseLimit` will
        // carry. The reader was told "no new matches" for every one of these.
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              ResponseLimit.accepts(data: data, response: response)
        else { return .nothingLearned }

        // `read` rather than `parse`, for the reason #58 separated them: a page
        // that is not a feed parses to zero items, and counting those as "arXiv
        // has nothing" is the same untrue claim by another route. A document
        // whose root never announced itself as a feed has told us nothing.
        let parsed = RSSParser.read(data)
        guard parsed.isFeedDocument else { return .nothingLearned }

        // arXiv answers a query it cannot run with HTTP 200 and a valid Atom
        // feed whose single entry *is* the error. Filed as-is it becomes an
        // Article titled "Error", reported as "Added 1 fresh article ✓" and left
        // in the reader's map. It is a refusal wearing a feed's clothes.
        guard !parsed.items.contains(where: { $0.guid.hasPrefix(Self.errorIDPrefix) })
        else { return .nothingLearned }

        let existing = (try? context.fetch(FetchDescriptor<Article>())) ?? []
        let byGuid = Dictionary(existing.map { ($0.guid, $0) },
                                uniquingKeysWith: { first, _ in first })
        var tagged = 0
        for item in parsed.items.prefix(limit) where !item.guid.isEmpty {
            let article: Article
            if let cached = byGuid[item.guid] {
                article = cached
            } else {
                article = Article(
                    guid: item.guid,
                    title: item.title.strippingHTML,
                    content: item.content,
                    publishedAt: min(item.publishedAt ?? .now, .now),
                    sourceName: Self.sourceName,
                    link: item.link.isEmpty ? nil : item.link
                )
                context.insert(article)
            }
            if !article.concepts.contains(where: { $0.name == concept.name }) {
                article.concepts.append(concept)
                tagged += 1
            }
        }
        try? context.save()
        return .found(tagged)
    }
}
