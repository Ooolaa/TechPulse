import SwiftUI
import SwiftData

/// Ask what you've read: the passages in your read Articles that bear on a
/// question, and, where Apple Intelligence runs, an answer written from them
/// on the device. The passages are shown on every device; only the answer
/// needs the model. No passage leaves the phone, so there is no Claude path.
struct AskView: View {
    @Query(filter: #Predicate<Article> { $0.isRead }, sort: \Article.readAt, order: .reverse)
    private var readArticles: [Article]
    @State private var question = ""
    @State private var result: AskResult?

    private struct AskResult {
        let question: String
        let hits: [(article: Article, passage: String)]
        var answering = false
        var answer: String?
        var sources: [Article] = []
        /// The model was there and wrote nothing usable.
        var answerFailed = false
    }

    var body: some View {
        NavigationStack {
            List {
                if let result {
                    if result.answering || result.answer != nil {
                        answerSection(result)
                    }
                    if !result.hits.isEmpty {
                        passagesSection(result)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .overlay {
                if let result, result.hits.isEmpty {
                    ContentUnavailableView(
                        "Nothing you've read covers that",
                        systemImage: "text.magnifyingglass",
                        description: Text("Searched the articles you've read in the last 60 days for “\(result.question)”."))
                } else if result == nil {
                    ContentUnavailableView(
                        "Ask what you've read",
                        systemImage: "text.magnifyingglass",
                        description: Text("Answers come from the articles you've read in the last 60 days, worked out on this iPhone."))
                }
            }
            .navigationTitle("Ask")
            .navigationDestination(for: Article.self) { article in
                ArticleView(article: article)
            }
            .searchable(text: $question, prompt: "Ask what you've read")
            .onSubmit(of: .search) { Task { await ask() } }
        }
    }

    private func answerSection(_ result: AskResult) -> some View {
        Section {
            if let answer = result.answer {
                Text(answer)
                    .scaledFont(15)
                    .foregroundStyle(Theme.textPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("askAnswer")
                ForEach(result.sources) { article in
                    NavigationLink(value: article) {
                        Label(article.title, systemImage: "doc.text")
                            .scaledFont(13, weight: .semibold)
                            .foregroundStyle(Theme.stateLearningText)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Writing an answer from your reading…")
                        .scaledFont(13)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        } header: {
            Text("Answer")
        } footer: {
            Text("Written on this iPhone from the passages below.")
        }
    }

    private func passagesSection(_ result: AskResult) -> some View {
        Section {
            ForEach(result.hits.indices, id: \.self) { index in
                let hit = result.hits[index]
                NavigationLink(value: hit.article) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hit.article.title)
                            .scaledFont(14, weight: .semibold)
                            .foregroundStyle(Theme.textPrimary)
                        Text(hit.passage)
                            .scaledFont(13)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(4)
                    }
                    .padding(.vertical, 2)
                }
                .accessibilityIdentifier("askPassage")
            }
        } header: {
            Text("From your reading")
        } footer: {
            if !IntelligenceService.isModelAvailable {
                Text("Written answers need Apple Intelligence. These are the passages that match.")
            } else if result.answerFailed {
                Text("No answer could be written this time. These are the passages that match.")
            }
        }
    }

    private func ask() async {
        let asked = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { return }
        let articles = readArticles
        let documents = articles.map { ReadingSearch.Document(title: $0.title, text: $0.content) }
        // ponytail: searched afresh on every question, off the main actor;
        // keep an index if 60 days of reading ever makes this slow.
        let hits = await Task.detached { ReadingSearch.search(asked, in: documents) }.value

        result = AskResult(question: asked,
                           hits: hits.map { (articles[$0.document], $0.passage) },
                           answering: IntelligenceService.isModelAvailable && !hits.isEmpty)
        guard result?.answering == true else { return }

        let reply = await IntelligenceService.answer(asked, hits: hits, titles: documents.map(\.title))
        // A newer question may have replaced this one while the model wrote.
        guard result?.question == asked else { return }
        result?.answering = false
        if let reply {
            result?.answer = reply.answer
            result?.sources = reply.documents.map { articles[$0] }
        } else {
            result?.answerFailed = true
        }
    }
}
