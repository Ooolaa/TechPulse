import SwiftUI
import SwiftData
import WebKit

/// Article detail, per mockup 1b: source/date caps, title,
/// on-device summary card (M3), concept chips (M3), body text — or, with
/// Easy on, a story of the core idea and the body in plain words.
struct ArticleView: View {
    @Bindable var article: Article
    @Environment(\.modelContext) private var modelContext
    @State private var selectedConcept: Concept?
    @State private var readProgress: CGFloat = 0
    @State private var fetchingFullText = false
    @State private var explaining: String?
    @State private var explainFailed: String?
    @State private var readingOriginal = false
    @State private var readNext: KnowledgePathEngine.ReadNext?
    @State private var easyMode = false
    @State private var writingStory = false
    @State private var retelling: String?
    @State private var retellingHasGaps = false
    @AppStorage("articleTextSize") private var textSize = "Medium"

    private var bodyFontSize: CGFloat {
        switch textSize {
        case "Small": 14
        case "Large": 17.5
        default: 15
        }
    }

    var body: some View {
        articleScroll
            .safeAreaInset(edge: .top, spacing: 0) { progressBar }
            .background(Theme.card)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let link = article.link, let url = URL(string: link) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { readingOriginal = true } label: {
                            Image(systemName: "globe")
                        }
                        .accessibilityLabel("Read original article")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
            .onAppear {
                KnowledgeEngine.recordRead(article, context: modelContext)
                // After the read is recorded, so the Frontier already counts
                // what this article just lit.
                readNext = KnowledgePathEngine.readNext(
                    after: article,
                    concepts: (try? modelContext.fetch(FetchDescriptor<Concept>())) ?? [],
                    dependencies: (try? modelContext.fetch(FetchDescriptor<ConceptDependency>())) ?? [],
                    articles: (try? modelContext.fetch(FetchDescriptor<Article>())) ?? [])
            }
            .task {
                if FullTextService.needsFullText(article) {
                    fetchingFullText = true
                    await FullTextService.fetchIfNeeded(article, context: modelContext)
                    fetchingFullText = false
                }
                // After the fetch, so the story is of the full text. In the
                // background, so it is usually there by the time Easy is tapped.
                if article.easyStory == nil, RetellingService.isOffered(for: article) {
                    writingStory = true
                    await RetellingService.writeStory(for: article, context: modelContext)
                    writingStory = false
                }
            }
            .task(id: easyMode) {
                guard easyMode, article.easyBody == nil else { return }
                retelling = nil
                retellingHasGaps = false
                let kept = await RetellingService.retell(article, context: modelContext) {
                    retelling = $0
                }
                if !kept, !Task.isCancelled { retellingHasGaps = true }
            }
            .sheet(item: $selectedConcept) { concept in
                ConceptSheetView(concept: concept)
            }
            .sheet(isPresented: $readingOriginal) {
                if let link = article.link, let url = URL(string: link) {
                    OriginalArticleView(url: url)
                }
            }
            .overlay(alignment: .bottom) {
                if let explaining {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Explaining “\(explaining)”…")
                            .scaledFont(12.5, weight: .semibold)
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 1))
                    .shadow(color: Theme.shadow.opacity(0.18), radius: 10, y: 3)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: explaining)
            .alert("Couldn't explain that", isPresented: .constant(explainFailed != nil)) {
                Button("OK") { explainFailed = nil }
            } message: {
                Text(IntelligenceService.canDeepen
                     ? "The model didn't return a definition for “\(explainFailed ?? "")”. Try selecting just the term."
                     : "Needs Apple Intelligence — or add your Claude API key in Settings → AI engine.")
            }
    }

    // MARK: Explain a selected term

    /// Map first, model second. A word already on the map opens its existing
    /// sheet instantly and offline; only genuinely unknown terms cost a
    /// generation. `WordSelection.normalize` has already rejected paragraph
    /// drags before we get here.
    ///
    /// Which words that covers is `ExplainRoute`'s to decide, not this view's:
    /// ADR-0006 rests an accepted cost on it, so it is tested rather than
    /// spelled out in a `first(where:)` here (ADR-0007).
    private func explain(_ term: String, _ excerpt: String) {
        let known = (try? modelContext.fetch(FetchDescriptor<Concept>())) ?? []
        switch ExplainRoute.decide(term: term, known: known,
                                   canDeepen: IntelligenceService.canDeepen) {
        case .existing(let hit):
            selectedConcept = hit
            return
        case .unavailable:
            explainFailed = term
            return
        case .generate:
            break
        }

        explaining = term
        Task {
            let concept = await IntelligenceService.define(term: term, excerpt: excerpt,
                                                          context: modelContext)
            explaining = nil
            if let concept {
                selectedConcept = concept
            } else {
                explainFailed = term
            }
        }
    }

    /// Design 2b: thin bar under the nav showing how far you've read.
    private var progressBar: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(Theme.stateLearning)
                .frame(width: max(0, geo.size.width * readProgress))
        }
        .frame(height: 3)
        .background(Theme.track)
    }

    private var articleScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(article.sourceName.uppercased()) · \(article.publishedAt.formatted(date: .abbreviated, time: .omitted))")
                    .scaledFont(11.5, weight: .semibold)
                    .foregroundStyle(Theme.textTertiary)
                    .kerning(0.6)

                Text(article.title)
                    .scaledFont(23, weight: .heavy, relativeTo: .title2)
                    .foregroundStyle(Theme.textPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(.top, 8)

                if !fetchingFullText, RetellingService.isOffered(for: article) {
                    easySwitch
                        .padding(.top, 14)
                }

                // Know the keywords BEFORE reading — primer with definitions.
                if !article.concepts.isEmpty {
                    conceptPrimer
                        .padding(.top, 16)
                }

                // Only a model's summary earns the card: the extractive one is
                // the body's own opening lines, which start right below it.
                if easyMode {
                    // The story takes the summary's place in Easy.
                    if let story = article.easyStory {
                        modelCard("The idea, as a story", icon: "book.pages") { cardText(story) }
                            .padding(.top, 14)
                    } else if writingStory {
                        modelCard("The idea, as a story", icon: "book.pages") {
                            progressLine("Writing a story about the core idea…")
                        }
                        .padding(.top, 14)
                    }
                } else if let summary = article.summary, !summary.isEmpty, article.summaryIsModelWritten {
                    modelCard("Summary · generated on-device", icon: "smallcircle.filled.circle") {
                        cardText(summary)
                    }
                    .padding(.top, 14)
                }

                if fetchingFullText {
                    progressLine("Fetching the full article from \(article.sourceName)…")
                        .padding(.top, 16)
                }

                if easyMode {
                    easyBody
                        .padding(.top, 20)
                } else {
                    SelectableText(text: article.content.strippingHTML, fontSize: bodyFontSize,
                                   onExplain: explain)
                        .padding(.top, 20)
                }

                // Only after a fetch attempt still leaves us short.
                if !fetchingFullText,
                   article.content.strippingHTML.count < FullTextService.snippetThreshold,
                   article.fullTextAttemptedAt != nil || article.link == nil {
                    snippetFooter
                        .padding(.top, 18)
                }

                if let readNext {
                    readNextCard(readNext)
                        .padding(.top, 28)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            let scrollable = geo.contentSize.height - geo.containerSize.height
            guard scrollable > 0 else { return 1 }
            return min(1, max(0, geo.contentOffset.y / scrollable))
        } action: { _, newValue in
            readProgress = newValue
        }
    }

    /// A card for text a model wrote: the summary (shown only when a model
    /// wrote it, #86 — the extractive one is the opening sentences, which the
    /// body repeats) or, in Easy, the story.
    private func modelCard<Content: View>(_ title: String, icon: String,
                                          @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .scaledFont(12)
                Text(title)
                    .kerning(0.5)
            }
            .scaledFont(11.5, weight: .bold)
            .foregroundStyle(Theme.stateLearningText)
            .textCase(.uppercase)

            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Theme.learningTint, Theme.card],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.learningBorder, lineWidth: 1))
    }

    /// The one article to read after this one (`KnowledgePathEngine.readNext`).
    private func readNextCard(_ next: KnowledgePathEngine.ReadNext) -> some View {
        let shared = next.shared.prefix(2).joined(separator: ", ")
        let reason = switch (next.teaches, shared.isEmpty) {
        case (let teaches?, true): "Introduces \(teaches)"
        case (let teaches?, false): "Introduces \(teaches) · builds on \(shared)"
        case (nil, _): "More on \(shared)"
        }
        return NavigationLink(value: next.article) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Read next")
                    .scaledFont(11.5, weight: .bold)
                    .kerning(0.5)
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.stateLearningText)
                Text(next.article.title)
                    .scaledFont(15, weight: .bold)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                Text(reason)
                    .scaledFont(12.5)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("readNextCard")
    }

    private func cardText(_ text: String) -> some View {
        Text(text)
            .scaledFont(13.5)
            .foregroundStyle(Theme.textStrong)
            .lineSpacing(5)
    }

    private func progressLine(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text)
                .scaledFont(12.5)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    // MARK: Easy

    private var easySwitch: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Reading mode", selection: $easyMode) {
                Text("Original").tag(false)
                Text("Easy").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("easySwitch")
            if easyMode {
                Text("Retold on this phone by a model")
                    .scaledFont(11.5)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    /// The body in plain words. Bold glossary terms open their Concept sheet;
    /// `EasyRetelling.attributed` has already dropped every other link.
    @ViewBuilder private var easyBody: some View {
        let text = article.easyBody ?? retelling ?? ""
        let names = EasyRetelling.glossary(for: article.concepts).map(\.name)
        VStack(alignment: .leading, spacing: 14) {
            if text.isEmpty {
                progressLine("Retelling in plain words…")
            } else {
                Text(EasyRetelling.attributed(text, linking: names))
                    .scaledFont(bodyFontSize)
                    .foregroundStyle(Theme.textBody)
                    .lineSpacing(6)
                    .tint(Theme.stateLearningText)
                    .environment(\.openURL, OpenURLAction { url in
                        if let name = EasyRetelling.conceptName(in: url) {
                            selectedConcept = article.concepts.first { $0.name == name }
                        }
                        return .handled
                    })
                if retellingHasGaps {
                    Text("Some parts couldn't be retold and are shown as written.")
                        .scaledFont(12)
                        .foregroundStyle(Theme.textTertiary)
                } else if article.easyBody == nil {
                    progressLine("Still retelling…")
                }
            }
        }
    }

    /// "Before you read" glossary: each keyword with its one-line definition,
    /// colored by mastery. Tap a row for the full concept sheet.
    private var conceptPrimer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Key concepts — know these before you read")
                    .scaledFont(12, weight: .bold)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("tap for detail")
                    .scaledFont(10.5)
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.bottom, 4)

            ForEach(Array(article.concepts.prefix(4).enumerated()), id: \.element.name) { index, concept in
                if index > 0 { Divider().padding(.vertical, 8) }
                Button { selectedConcept = concept } label: {
                    HStack(alignment: .top, spacing: 9) {
                        Circle()
                            .fill(primerColor(concept))
                            .frame(width: 8, height: 8)
                            .padding(.top, 4.5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(concept.name)
                                .scaledFont(13.5, weight: .bold)
                                .foregroundStyle(Theme.textPrimary)
                            Text(concept.conceptDefinition.isEmpty
                                 ? "New to your map — reading this adds it."
                                 : concept.conceptDefinition)
                                .scaledFont(12.5)
                                .foregroundStyle(Theme.textSecondary)
                                .lineSpacing(3)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, index == 0 ? 8 : 0)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("conceptChip")
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.cardBorder, lineWidth: 1))
    }

    /// Some publishers (Hugging Face, OpenAI, DeepMind) only put a title or a
    /// one-liner in their RSS feed — explain that and hand over the full story.
    private var snippetFooter: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("\(article.sourceName) only shares a preview in its feed — the full article lives on their site.")
                .scaledFont(12.5)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(3)
            if let link = article.link, let url = URL(string: link) {
                Button { readingOriginal = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "globe")
                            .scaledFont(13, weight: .semibold)
                        Text("Read the full story")
                            .scaledFont(13.5, weight: .bold)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Theme.stateLearningText, in: Capsule())  // white needs the darker blue at this size: 4.98:1, not 4.11:1
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 14))
    }

    private func primerColor(_ concept: Concept) -> Color {
        switch concept.masteryState {
        case .new: Theme.stateNew
        case .learning: Theme.stateLearning
        case .known: Theme.stateKnown
        }
    }
}

/// Minimal wrapping layout for chip rows.
struct FlowLayout: Layout {
    var spacing: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, position) in zip(subviews, arrange(proposal: proposal, subviews: subviews).positions) {
            subview.place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                          proposal: .unspecified)
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight), positions)
    }
}

/// The publisher's page, read without leaving the app. A non-persistent data
/// store: no cookies or site data outlive the sheet, so each visit looks like a
/// new visitor. Safari stays one tap away for pages you're logged in to.
private struct OriginalArticleView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var page: WebPage = {
        var config = WebPage.Configuration()
        config.websiteDataStore = .nonPersistent()
        return WebPage(configuration: config)
    }()

    var body: some View {
        NavigationStack {
            WebView(page)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    if page.isLoading {
                        ProgressView(value: page.estimatedProgress)
                            .tint(Theme.stateLearning)
                            .accessibilityIdentifier("originalLoading")
                    }
                }
                .navigationTitle(page.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                            .accessibilityIdentifier("originalDone")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Link(destination: page.url ?? url) {
                            Image(systemName: "safari")
                        }
                        .accessibilityLabel("Open in Safari")
                    }
                }
        }
        .task { page.load(URLRequest(url: url)) }
    }
}
