import SwiftUI
import SwiftData

struct FeedView: View {
    /// Grows with the "3/5" inside it, for the same reason the quiz's score
    /// ring does.
    @ScaledMetric private var goalRingSize: CGFloat = 40

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Article.publishedAt, order: .reverse) private var articles: [Article]
    @Query private var sources: [FeedSource]
    @Query private var allConcepts: [Concept]
    @Query private var dependencies: [ConceptDependency]
    @State private var selectedCategory: String?
    @State private var showHotOnly = false
    /// Observed once per change rather than per render: `HotTopics.rising`
    /// tokenises every recent Article, and `filteredArticles` is recomputed
    /// whenever this view's body is. Same reason `ActivePack` caches.
    @State private var hotTerms: [String] = []
    /// Rising terms with nothing on the map that already means them (#13).
    /// Offered in the 🔥 lane, where the reader is already looking at what the
    /// terms came from.
    @State private var candidates: [HotTerm] = []
    /// The pass that fills `candidates`, kept so the next one can cancel it.
    @State private var hotObservation: Task<Void, Never>?
    @State private var isSyncing = false
    @State private var searchText = ""
    // Atomic Habits: start tiny (3/day), make progress visible, reward completion.
    @AppStorage("dailyReadingGoal") private var dailyGoal = 3

    private var categories: [String] {
        Array(Set(sources.map(\.category))).sorted()
    }

    /// source name → category, for chip filtering
    private var sourceCategory: [String: String] {
        Dictionary(sources.map { ($0.name, $0.category) }, uniquingKeysWith: { first, _ in first })
    }

    private var filteredArticles: [Article] {
        var result = articles
        if showHotOnly {
            result = result.filter(isHot)
        }
        if let selectedCategory {
            result = result.filter { sourceCategory[$0.sourceName] == selectedCategory }
        }
        if !searchText.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(searchText)
                    || ($0.summary ?? "").localizedCaseInsensitiveContains(searchText)
            }
        }
        return result
    }

    // MARK: 🔥 Hot-topics filter — the "what is the world doing right now" lens

    /// Hot if the Article carries a term the reader's own Sources have started
    /// using (ADR-0003).
    ///
    /// The Concept side of this is gone deliberately. It read the names of
    /// Concepts in a Cluster called "Hot Topics", which exists only in the
    /// flagship Pack and was written by hand in 2025 — the same declared list
    /// ADR-0003 rejects, wearing the store's clothes. Keeping it would have
    /// left the lane working for one Pack and empty for every other, which is
    /// the failure the ADR opens with.
    private func isHot(_ article: Article) -> Bool {
        let text = "\(article.title) \(article.summary ?? "")".lowercased()
        return hotTerms.contains(where: text.contains)
    }

    /// The lane's vocabulary, and the offers that go beside it.
    ///
    /// Split across a suspension on purpose. `rising` tokenises Articles
    /// already in memory and stays here, so the 🔥 filter has its terms the
    /// moment the feed changes. `candidates` weighs each of them against the
    /// whole map by meaning, which is two seconds of embedding on a large one —
    /// and both of this method's callers hold the main actor: `task`, which
    /// reaches here with nothing awaited in front of it on a launch where no
    /// Article is pending analysis, and `onChange`, which cannot await at all.
    /// So it is awaited in a `Task` rather than run here (#49).
    ///
    /// The strip is filled only when the whole pass has run. Showing what the
    /// spelling check alone admits would put chips in front of the reader that
    /// the meaning check is about to withdraw — the suppression is the point of
    /// the offer, not a refinement of it. The offer already on screen is left
    /// standing meanwhile rather than cleared: a sync arrives while the reader
    /// is looking at the lane, and collapsing the strip on every one of them
    /// would move the article list under their thumb to say nothing. What is
    /// shown for that second is what a feed one sync older was rising toward,
    /// which is where it came from anyway.
    ///
    /// A pass still in flight is cancelled, which drops its *result* rather
    /// than its work — `HotTopics.candidates` has no cancellation check in it,
    /// and the batch it is inside is one call. That is the whole of what the
    /// cancellation is for: a sync landing mid-pass would otherwise race it,
    /// and the older one finishing last would offer terms from a feed that has
    /// moved on. The work it finishes anyway costs the next pass nothing, since
    /// `SemanticLinker.embed` memoises across the launch.
    private func observeHotTerms() {
        let rising = HotTopics.rising(in: articles)
        hotTerms = rising.map(\.text)

        let concepts = allConcepts
        hotObservation?.cancel()
        hotObservation = Task {
            let offered = await HotTopics.candidates(from: rising, concepts: concepts)
            guard !Task.isCancelled else { return }
            candidates = offered
        }
    }

    /// Day sections (design 2a): TODAY / YESTERDAY / explicit date.
    private var dayGroups: [(label: String, articles: [Article])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredArticles) { calendar.startOfDay(for: $0.publishedAt) }
        return grouped.keys.sorted(by: >).map { day in
            let label = calendar.isDateInToday(day) ? "Today"
                : calendar.isDateInYesterday(day) ? "Yesterday"
                : day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
            return (label, grouped[day]!.sorted { $0.publishedAt > $1.publishedAt })
        }
    }

    private var lastSynced: Date? {
        sources.compactMap(\.lastFetched).max()
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                header
                categoryChips
                if showHotOnly && !candidates.isEmpty { candidateStrip }
                if filteredArticles.isEmpty {
                    // "No articles yet" is about an empty feed. A feed with
                    // plenty in it and nothing rising is a different sentence,
                    // and telling that reader to check their connection would
                    // be false.
                    if showHotOnly && !articles.contains(where: isHot) {
                        nothingRisingState
                    } else {
                        emptyState
                    }
                } else {
                    articleList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Article.self) { article in
                ArticleView(article: article)
            }
            .searchable(text: $searchText, prompt: "Search articles")
        }
        .task {
            // What is already in the store is analyzed before the network is
            // touched. Analysis is local and fast, so a reader opening a cached
            // article should not wait on a sync to see its Concepts — and an
            // article that arrived before this launch should not have to win a
            // place in `analyzePending`'s newest-first batch against thirty
            // articles the sync has just brought in.
            await IntelligenceService.analyzePending(context: modelContext)
            observeHotTerms()
            // Sync on launch when cache is empty or stale (>30 min); never blocks reading.
            let stale = lastSynced.map { Date.now.timeIntervalSince($0) > 1800 } ?? true
            if stale { await sync() }   // and `sync` analyzes what it brought in
        }
        // Not `articles.count`: a sync that prunes as many as it adds leaves the
        // count alone and the terms stale. The newest arrival moving is what
        // says the feed changed.
        .onChange(of: articles.first?.guid) { observeHotTerms() }
    }

    private func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        await FeedSyncService.syncAll(context: modelContext)
        isSyncing = false
        await IntelligenceService.analyzePending(context: modelContext)
    }

    private var header: some View {
        HStack {
            Text("TechPulse")
                .scaledFont(30, weight: .heavy, relativeTo: .title2)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(isSyncing ? Theme.stateLearning : (lastSynced == nil ? Theme.stateNew : Theme.stateKnown))
                    .frame(width: 6, height: 6)
                if isSyncing {
                    Text("Syncing…")
                } else if let lastSynced {
                    Text("Synced \(lastSynced.formatted(.relative(presentation: .named)))")
                } else {
                    Text("Not synced yet")
                }
            }
            .scaledFont(11.5)
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 1))
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", isSelected: selectedCategory == nil && !showHotOnly) {
                    selectedCategory = nil
                    showHotOnly = false
                }
                hotTopicsChip
                ForEach(categories, id: \.self) { category in
                    chip(category, isSelected: selectedCategory == category) {
                        selectedCategory = category
                        showHotOnly = false
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var hotTopicsChip: some View {
        Button {
            showHotOnly.toggle()
            selectedCategory = nil
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "flame.fill")
                    .scaledFont(11, weight: .semibold)
                    .foregroundStyle(showHotOnly ? Theme.card : .orange)
                Text("Hot topics")
                    .scaledFont(13, weight: showHotOnly ? .semibold : .regular)
                    .foregroundStyle(showHotOnly ? Theme.card : Theme.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(showHotOnly ? Theme.textPrimary : Theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(showHotOnly ? .clear : Theme.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("hotChip")
    }

    private func chip(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .scaledFont(13, weight: isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? Theme.card : Theme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? Theme.textPrimary : Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(isSelected ? .clear : Theme.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var nextDot: KnowledgePathEngine.Recommendation? {
        KnowledgePathEngine.nextDot(concepts: allConcepts, dependencies: dependencies,
                                    articles: articles)
    }

    private var frontierNames: Set<String> {
        KnowledgePathEngine.frontier(concepts: allConcepts, dependencies: dependencies)
    }

    private var gapClusterName: String? {
        KnowledgePathEngine.gapCluster(concepts: allConcepts)
    }

    /// "YOUR NEXT DOT" gap-detector banner (design 4c).
    private func nextDotBanner(_ rec: KnowledgePathEngine.Recommendation) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: "smallcircle.filled.circle")
                    .scaledFont(12)
                Text("Your next dot")
                    .kerning(0.5)
                    .textCase(.uppercase)
            }
            .scaledFont(11, weight: .bold)
            .foregroundStyle(Theme.stateLearningText)

            Text(rec.litPrerequisites.isEmpty
                 ? "\(rec.concept.name) is ready to learn"
                 : "\(rec.concept.name) is ready to learn — prerequisites are lit")
                .scaledFont(15, weight: .bold)
                .foregroundStyle(Theme.textPrimary)

            Text(bannerSubtitle(rec))
                .scaledFont(12)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(3)

            if let first = rec.articles.first {
                NavigationLink(value: first) {
                    Text("Start with an article")
                        .scaledFont(12.5, weight: .bold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Theme.stateLearningText, in: Capsule())  // white needs the darker blue at this size: 4.98:1, not 4.11:1
                }
                .buttonStyle(.plain)
                .padding(.top, 3)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Theme.learningTint, Theme.card],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: Theme.cardRadius)
        )
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .strokeBorder(Theme.learningBorder, lineWidth: 1))
        .accessibilityIdentifier("nextDotBanner")
    }

    private func bannerSubtitle(_ rec: KnowledgePathEngine.Recommendation) -> String {
        var parts: [String] = []
        if !rec.articles.isEmpty {
            parts.append("\(rec.articles.count) cached article\(rec.articles.count == 1 ? "" : "s") mention it.")
        } else {
            parts.append("New articles about it will be tagged below.")
        }
        if let gap = rec.followUpGap, gap != rec.concept.category {
            parts.append("\(gap) is your biggest gap after that.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: Daily goal (Atomic Habits loop: cue → tiny action → visible reward)

    private var readToday: Int { HabitEngine.readToday(articles: articles) }

    private var streakDays: Int { HabitEngine.streakDays(articles: articles) }

    private var dailyGoalCard: some View {
        let done = readToday
        let met = done >= dailyGoal
        return HStack(spacing: 12) {
            ZStack {
                Circle().stroke(met ? Theme.knownTint : Theme.learningTint, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: min(1, CGFloat(done) / CGFloat(max(1, dailyGoal))))
                    .stroke(met ? Theme.stateKnown : Theme.stateLearning,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if met {
                    Image(systemName: "checkmark")
                        .scaledFont(13, weight: .heavy)
                        .foregroundStyle(Theme.stateKnownText)
                } else {
                    Text("\(done)/\(dailyGoal)")
                        .scaledFont(11, weight: .heavy)
                        .foregroundStyle(Theme.stateLearningText)
                }
            }
            .frame(width: goalRingSize, height: goalRingSize)

            VStack(alignment: .leading, spacing: 2) {
                Text(met ? "Daily goal met 🎉" : "Today's goal: read \(dailyGoal) article\(dailyGoal == 1 ? "" : "s")")
                    .scaledFont(13.5, weight: .bold)
                    .foregroundStyle(Theme.textPrimary)
                Text(met
                     ? "Streak: \(streakDays) day\(streakDays == 1 ? "" : "s"). Come back tomorrow — don't break the chain."
                     : done == 0
                        ? "Just one article counts — two minutes is a win."
                        : "\(dailyGoal - done) to go. You've already shown up.")
                    .scaledFont(12)
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(2)
            }
            Spacer()
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background(met
                    ? AnyShapeStyle(LinearGradient(colors: [Theme.knownTint, Theme.card],
                                                   startPoint: .top, endPoint: .bottom))
                    : AnyShapeStyle(Theme.card),
                    in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .strokeBorder(met ? Theme.knownBorder : Theme.cardBorder, lineWidth: 1))
        .sensoryFeedback(.success, trigger: met)
        .accessibilityIdentifier("dailyGoalCard")
    }

    private var articleList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                dailyGoalCard
                if let nextDot {
                    nextDotBanner(nextDot)
                }
                ForEach(dayGroups, id: \.label) { group in
                    Text(group.label)
                        .scaledFont(11, weight: .bold)
                        .foregroundStyle(Theme.textTertiary)
                        .textCase(.uppercase)
                        .kerning(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .padding(.top, 2)
                    ForEach(group.articles) { article in
                        NavigationLink(value: article) {
                            ArticleCard(article: article,
                                        gapTag: KnowledgePathEngine.gapTag(
                                            for: article,
                                            frontierNames: frontierNames,
                                            gapClusterName: gapClusterName))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("articleCard")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .refreshable { await sync() }
    }

    /// Terms the reader's Sources keep using that their map has no dot for.
    ///
    /// An offer, never an addition: ADR-0001 makes the map the reader's, and a
    /// Concept that appeared because an article said something twice would not
    /// be. Tapping one puts it on the map; ignoring it is an answer too, and
    /// costs nothing.
    private var candidateStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keeps coming up — add to your map?")
                .scaledFont(12, weight: .bold)
                .kerning(0.8)
                .textCase(.uppercase)
                .foregroundStyle(Theme.textTertiary)
            FlowLayout(spacing: 7) {
                ForEach(candidates, id: \.text) { candidate in
                    Button {
                        // `adopt` is a de-duplication pass, and #42 moved the
                        // embedding those cost off the main actor — so the same
                        // three steps, in the same order, now happen in a Task.
                        // The offer that drew this chip has already embedded
                        // every name on the map, so the pass finds the memo warm
                        // and the chip goes as promptly as it did when this was
                        // synchronous.
                        Task {
                            await HotTopics.adopt(candidate, context: modelContext)
                            try? modelContext.save()
                            // Dropped here rather than by recomputing:
                            // `allConcepts` is the array this body pass
                            // captured, and it does not refresh in time —
                            // asking again would offer the term just accepted.
                            //
                            // Any observation still in flight was started from
                            // a map without this Concept on it, so letting it
                            // land would put the chip back after the reader
                            // took it. Cancelled for the same reason the line
                            // below does not recompute.
                            hotObservation?.cancel()
                            candidates.removeAll { $0.text == candidate.text }
                        }
                    } label: {
                        // Named as it will be created, so the offer and the dot
                        // it makes are the same words.
                        Text("+ \(HotTopics.adoptedName(candidate))")
                            .scaledFont(13.5, weight: .semibold)
                            .foregroundStyle(Theme.textLabel)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Theme.card, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("candidateConceptChip")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    /// The 🔥 lane with nothing in it, which is a normal state rather than a
    /// fault: Hot Topics are observed from the reader's own Sources (ADR-0003),
    /// so a reader who has just arrived has nothing to compare this week
    /// against and the honest answer is to say so.
    private var nothingRisingState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "flame")
                .scaledFont(34, relativeTo: .title2)
                .foregroundStyle(Theme.stateNewText)
            Text("Nothing rising yet")
                .scaledFont(16.5, weight: .bold)
                .foregroundStyle(Theme.textPrimary)
            Text("Hot topics are whatever your own sources have started talking about.\nA few days of reading is what gives this something to compare against.")
                .scaledFont(13)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .accessibilityIdentifier("nothingRisingState")
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            if isSyncing {
                Text("Fetching your feeds…")
                    .scaledFont(14)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .scaledFont(34, relativeTo: .title2)
                    .foregroundStyle(Theme.stateNewText)
                Text("No articles yet")
                    .scaledFont(16.5, weight: .bold)
                    .foregroundStyle(Theme.textPrimary)
                Text("Connect to the internet and pull to refresh.\nEverything fetched stays readable offline.")
                    .scaledFont(13)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Sync now") { Task { await sync() } }
                    .scaledFont(13, weight: .semibold)
                    .foregroundStyle(Theme.stateLearningText)
                    .padding(.top, 4)
            }
            Spacer()
        }
    }
}

struct ArticleCard: View {
    let article: Article
    var gapTag: String?

    private var preview: String {
        // Claim a summary only when a model wrote one; the extractive path is
        // the opening lines, which is what a preview is anyway (as ArticleView).
        if let summary = article.summary, !summary.isEmpty {
            return article.summaryIsModelWritten ? "On-device summary — \(summary)" : summary
        }
        return article.content.strippingHTML
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 7) {
                    if !article.isRead {
                        Circle().fill(Theme.stateLearning).frame(width: 7, height: 7)
                    }
                    Text(article.sourceName)
                        .scaledFont(11.5, weight: .semibold)
                        .foregroundStyle(article.isRead ? Theme.textTertiary : Theme.textSecondary)
                }
                Spacer()
                if article.isRead {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .scaledFont(9, weight: .bold)
                        Text("Read")
                    }
                    .scaledFont(11.5, weight: .semibold)
                    .foregroundStyle(Theme.stateKnownText)
                } else {
                    Text(article.publishedAt, format: .relative(presentation: .named))
                        .scaledFont(11.5)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Text(article.title)
                .scaledFont(16.5, weight: .bold)
                .foregroundStyle(article.isRead ? Theme.textSecondary : Theme.textPrimary)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
            if !preview.isEmpty {
                Text(preview)
                    .scaledFont(13)
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(3)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            if !article.concepts.isEmpty {
                HStack(spacing: 6) {
                    ForEach(article.concepts.prefix(3)) { concept in
                        ConceptChip(concept: concept)
                    }
                }
            }
            if let gapTag {
                HStack(spacing: 6) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .scaledFont(10)
                    Text(gapTag)
                }
                .scaledFont(11, weight: .semibold)
                .foregroundStyle(Theme.stateLearningText)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.learningTint, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .techPulseCard()
    }
}

struct ConceptChip: View {
    let concept: Concept
    /// Design 2b unified chip states: "+ Name" new · "Name 62%" learning · "✓ Name" known.
    var detailed = false

    private var label: String {
        guard detailed else { return concept.name }
        switch concept.masteryState {
        case .new: return "+ \(concept.name)"
        case .learning: return "\(concept.name) \(Int(concept.masteryLevel * 100))%"
        case .known: return "✓ \(concept.name)"
        }
    }

    var body: some View {
        Text(label)
            .scaledFont(detailed ? 13 : 11, weight: .semibold)
            .foregroundStyle(foreground)
            .padding(.horizontal, detailed ? 14 : 9)
            .padding(.vertical, detailed ? 9 : 4)
            .background(background, in: Capsule())
    }

    private var foreground: Color {
        switch concept.masteryState {
        case .new: Theme.textSecondary
        case .learning: Theme.stateLearning
        case .known: Theme.stateKnown
        }
    }

    private var background: Color {
        switch concept.masteryState {
        case .new: Theme.newTint
        case .learning: Theme.learningTint
        case .known: Theme.knownTint
        }
    }
}

#Preview {
    FeedView()
        .modelContainer(PreviewData.container)
}
