import SwiftUI
import SwiftData

/// Concept detail sheet, per mockup 1d: name + cluster, mastery ring,
/// definition card, related articles, "I know this" / "Quiz me".
///
/// The sheet hosts its own NavigationStack: tapping a related-concept chip
/// pushes that concept's page (jump across the map without leaving the
/// sheet), and tapping an article row pushes the full ArticleView. Drilling
/// in expands the sheet to full height so pushed pages get real estate.
struct ConceptSheetView: View {
    let concept: Concept
    @State private var path = NavigationPath()
    @State private var detent: PresentationDetent = .fraction(0.67)

    var body: some View {
        NavigationStack(path: $path) {
            ConceptDetail(concept: concept, isSheetRoot: true)
                .navigationDestination(for: Concept.self) { pushed in
                    ConceptDetail(concept: pushed)
                }
                .navigationDestination(for: Article.self) { article in
                    ArticleView(article: article)
                }
        }
        .onChange(of: path.count) { _, depth in
            if depth > 0 { detent = .large }
        }
        .presentationDetents([.fraction(0.67), .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.card)
    }
}

/// One concept page — the sheet root (custom ✕, hidden nav bar) or a pushed
/// sibling (system back button).
private struct ConceptDetail: View {
    /// Grows with the percentage inside it — "100%" at an accessibility size
    /// does not fit a fixed 56pt ring.
    @ScaledMetric private var masteryRingSize: CGFloat = 56

    @Bindable var concept: Concept
    var isSheetRoot = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allLinks: [ConceptLink]
    @Query private var semanticLinks: [SemanticLink]
    @Query private var allConcepts: [Concept]
    @State private var quizzing = false
    @State private var deepening = false
    @State private var deepenedNames: [String] = []
    @State private var findingArticles = false
    /// What the last arXiv search came to, or nil before one is run.
    @State private var searchOutcome: TopicSearchService.Outcome?
    /// False while a refused search is cooling off. Inviting a retry from a
    /// host that just refused, with nothing between the taps, would make this
    /// the one fetcher in the app with its own answer to how fast it asks —
    /// `HostPacing` exists to be that answer once (#63).
    @State private var retryReady = true

    /// Concepts to jump to, grouped by what joins them and most strongly
    /// associated first (design 2d). Ordered by strength of association rather
    /// than raw co-occurrence, so a Concept that merely turns up everywhere
    /// doesn't head every list.
    private var neighbours: ConceptNeighbours {
        ConceptNeighbours.around(concept.name, concepts: allConcepts,
                                 coread: allLinks, semantic: semanticLinks)
    }

    /// The ring itself — a graphical object, so the mode-constant fill.
    private var stateColor: Color {
        switch concept.masteryState {
        case .new: Theme.stateNew
        case .learning: Theme.stateLearning
        case .known: Theme.stateKnown
        }
    }

    /// The percentage inside the ring. Same hue, readable weight: as a fill
    /// `stateNew` measures 2.26:1 on a white card, so "0%" drawn in it was the
    /// least legible text in the app (#77).
    private var stateTextColor: Color {
        switch concept.masteryState {
        case .new: Theme.stateNewText
        case .learning: Theme.stateLearningText
        case .known: Theme.stateKnownText
        }
    }

    private var recentArticles: [Article] {
        concept.articles.sorted { $0.publishedAt > $1.publishedAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSheetRoot {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Text("✕")
                            .badgeGlyph(14, weight: .bold)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 32, height: 32)
                            .background(Theme.newTint, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("closeSheet")
                }
                .padding(.top, 12)
            }

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(concept.name)
                        .scaledFont(23, weight: .heavy, relativeTo: .title2)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(concept.category) cluster · first seen \(concept.firstSeen.formatted(.dateTime.month(.abbreviated).day()))")
                        .scaledFont(12, weight: .semibold)
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer()
                masteryRing
            }
            .padding(.top, isSheetRoot ? 2 : 14)

            if !concept.conceptDefinition.isEmpty {
                Text(concept.conceptDefinition)
                    .scaledFont(14)
                    .foregroundStyle(Theme.textStrong)
                    .lineSpacing(5)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.top, 14)
            }

            if !neighbours.isEmpty {
                Text("Related concepts — tap to jump")
                    .scaledFont(12, weight: .bold)
                    .foregroundStyle(Theme.textTertiary)
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .padding(.top, 16)
                chipRow("Read together", neighbours.readTogether)
                chipRow("Related in meaning", neighbours.related)
            }

            Text("Appears in \(concept.articles.count) article\(concept.articles.count == 1 ? "" : "s")")
                .scaledFont(12, weight: .bold)
                .foregroundStyle(Theme.textTertiary)
                .textCase(.uppercase)
                .kerning(0.6)
                .padding(.top, 16)

            // Topics the feeds haven't covered yet can pull fresh matching
            // papers on demand — the content twin of "Go deeper".
            //
            // Kept on screen once it has something to report. The offer stands
            // below three Articles, so a search that added three or more used to
            // delete the button — and its "Added N ✓" and its haptic with it —
            // at the exact moment it succeeded. The reader saw the control
            // vanish and was told nothing (#63).
            if concept.articles.count < 3 || searchOutcome != nil {
                findArticlesButton
                    .padding(.top, 8)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(recentArticles.prefix(10)) { article in
                        NavigationLink(value: article) {
                            articleRow(article)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("conceptArticleRow")
                    }
                }
                .padding(.top, 10)
            }

            Spacer(minLength: 0)
            goDeeperButton
                .padding(.top, 12)
            actionButtons
                .padding(.top, 10)
                .padding(.bottom, 10)
        }
        .padding(.horizontal, 22)
        .background(Theme.card)
        .sensoryFeedback(.success, trigger: concept.isMarkedKnown)
        .toolbar(isSheetRoot ? .hidden : .visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// One claim's worth of chips, under a heading naming the edge kind it came
    /// from. The map's legend calls them "Read together" and "Related"
    /// (`FullMapView.legendEdge`); inside a section already headed "Related
    /// concepts" the second needs its extra word to say anything. An empty
    /// group draws nothing: a heading over no chips would promise a jump the
    /// sheet cannot offer.
    @ViewBuilder
    private func chipRow(_ claim: String, _ concepts: [Concept]) -> some View {
        if !concepts.isEmpty {
            Text(claim)
                .scaledFont(11, weight: .semibold)
                .foregroundStyle(Theme.textTertiary)
                .padding(.top, 9)
            FlowLayout(spacing: 7) {
                ForEach(concepts) { related in
                    NavigationLink(value: related) {
                        ConceptChip(concept: related, detailed: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("relatedConceptChip")
                }
            }
            .padding(.top, 6)
        }
    }

    private var masteryRing: some View {
        ZStack {
            Circle()
                .stroke(stateColor.opacity(0.15), lineWidth: 6)
            Circle()
                .trim(from: 0, to: concept.masteryLevel)
                .stroke(stateColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(concept.masteryLevel * 100))%")
                .scaledFont(13, weight: .bold)
                .foregroundStyle(stateTextColor)
        }
        .frame(width: masteryRingSize, height: masteryRingSize)
    }

    private func articleRow(_ article: Article) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(article.title)
                    .scaledFont(13.5, weight: .semibold)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(article.sourceName) · \(article.publishedAt.formatted(.relative(presentation: .named)))")
                    .scaledFont(11)
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .scaledFont(11, weight: .semibold)
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.cardBorder, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 13))
    }

    private var findArticlesButton: some View {
        Button {
            findingArticles = true
            Task {
                searchOutcome = await TopicSearchService.findArticles(for: concept,
                                                                      context: modelContext)
                findingArticles = false
                if searchOutcome == .nothingLearned {
                    retryReady = false
                    try? await Task.sleep(for: HostPacing.betweenRequests)
                    retryReady = true
                }
            }
        } label: {
            HStack(spacing: 6) {
                if findingArticles {
                    ProgressView().controlSize(.mini)
                    Text("Searching arXiv…")
                } else if let searchOutcome {
                    switch searchOutcome {
                    case .found(let count) where count > 0:
                        Text("Added \(count) fresh article\(count == 1 ? "" : "s") ✓")
                    case .found:
                        // arXiv answered and had nothing new. A real answer.
                        Text("No new matches right now")
                    case .nothingLearned:
                        // arXiv said nothing about what it holds, so neither
                        // does this. The remedy is to try again, which is why
                        // this outcome leaves the button enabled (#63).
                        Text("arXiv didn't answer — tap to try again")
                    }
                } else {
                    Image(systemName: "magnifyingglass")
                        .scaledFont(11.5, weight: .semibold)
                    Text("Find fresh articles on arXiv")
                }
            }
            .scaledFont(12.5, weight: .semibold)
            .foregroundStyle(Theme.stateLearningText)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(Theme.learningTint, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        // A search that got an answer is done; one that did not is worth
        // repeating, and used to strand the reader until they closed the sheet.
        .disabled(findingArticles || !retryReady
                  || searchOutcome.map { $0 != .nothingLearned } ?? false)
        .accessibilityIdentifier("findArticles")
        .sensoryFeedback(.success, trigger: { if case .found(let n) = searchOutcome { n } else { 0 } }())
    }

    /// The pull direction of learning: expand this concept into 3–5 related
    /// sub-concepts on the map, instead of waiting for the feed to bring them.
    private var goDeeperButton: some View {
        VStack(alignment: .leading, spacing: 7) {
            Button {
                deepening = true
                Task {
                    let added = await IntelligenceService.deepen(concept, context: modelContext)
                    deepenedNames = added.map(\.name)
                    deepening = false
                }
            } label: {
                HStack(spacing: 8) {
                    if deepening {
                        ProgressView().controlSize(.small)
                        Text("Growing the map…")
                    } else {
                        Image(systemName: "sparkles")
                            .scaledFont(13, weight: .semibold)
                        Text(deepenedNames.isEmpty ? "Go deeper — grow related dots"
                                                   : "Added \(deepenedNames.count) dots ✓")
                    }
                }
                .scaledFont(14, weight: .bold)
                .foregroundStyle(IntelligenceService.canDeepen ? Theme.stateLearning : Theme.textTertiary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Theme.learningTint.opacity(IntelligenceService.canDeepen ? 1 : 0.4),
                            in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(deepening || !IntelligenceService.canDeepen || !deepenedNames.isEmpty)
            .accessibilityIdentifier("goDeeper")
            .sensoryFeedback(.success, trigger: deepenedNames.count)

            if !IntelligenceService.canDeepen {
                Text("Needs Apple Intelligence — or add your Claude API key in Settings → AI engine.")
                    .scaledFont(10.5)
                    .foregroundStyle(Theme.textTertiary)
            } else if !deepenedNames.isEmpty {
                Text(deepenedNames.joined(separator: " · "))
                    .scaledFont(11)
                    .foregroundStyle(Theme.stateLearningText)
                    .lineLimit(2)
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 10) {
            // A toggle, so a mis-tap on the sheet's biggest button can be taken back.
            Button {
                if concept.isMarkedKnown {
                    KnowledgeEngine.unmarkKnown(concept, context: modelContext)
                } else {
                    KnowledgeEngine.markKnown(concept, context: modelContext)
                }
            } label: {
                Text(concept.isMarkedKnown ? "Known ✓ · Undo" : "✓ I know this")
                    .scaledFont(15, weight: .bold)
                    .foregroundStyle(concept.isMarkedKnown ? Theme.stateKnownText : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(concept.isMarkedKnown ? Theme.knownTint : Theme.stateKnown,
                                in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("knowButton")

            Button { quizzing = true } label: {
                Text("Quiz me")
                    .scaledFont(15, weight: .semibold)
                    .foregroundStyle(concept.conceptDefinition.isEmpty ? Theme.textTertiary : Theme.textLabel)
                    .padding(.vertical, 15)
                    .padding(.horizontal, 18)
                    .background(Theme.newTint, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(concept.conceptDefinition.isEmpty)   // template questions need a definition
            .fullScreenCover(isPresented: $quizzing) {
                QuizView(concepts: [concept])
            }
        }
    }
}
