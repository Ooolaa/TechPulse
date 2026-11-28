import SwiftUI
import SwiftData

/// Knowledge tab (design 4a): the active Pack's field as cluster cards —
/// lit vs dim — with a GAP badge and the specialty lane.
struct KnowledgeMapView: View {
    @Query private var stored: [Concept]
    @State private var searchText = ""
    @State private var selectedConcept: Concept?
    @State private var showingOutside = false

    /// What the active Pack's map draws; everything else is `outside` (ADR-0015).
    private var concepts: [Concept] { stored.filter(ActivePack.inUse.maps) }
    private var outside: [Concept] {
        stored.filter { !ActivePack.inUse.maps($0) }.sorted { $0.name < $1.name }
    }

    /// Search still reaches every Concept, on the map or not.
    private var searchResults: [Concept] {
        guard !searchText.isEmpty else { return [] }
        return stored
            .filter { $0.name.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.masteryLevel > $1.masteryLevel }
    }

    private var stats: [KnowledgePathEngine.ClusterStats] {
        KnowledgePathEngine.clusterStats(concepts: concepts)
    }

    private var gapCluster: String? {
        KnowledgePathEngine.gapCluster(concepts: concepts)
    }

    private var totalLit: (lit: Int, total: Int) {
        (concepts.filter(KnowledgePathEngine.isLit).count, concepts.count)
    }

    private var gridStats: [KnowledgePathEngine.ClusterStats] {
        stats.filter { $0.name != ActivePack.inUse.specialtyCluster }
    }

    private var specialty: KnowledgePathEngine.ClusterStats? {
        stats.first { $0.name == ActivePack.inUse.specialtyCluster }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Knowledge")
                            .scaledFont(24, weight: .heavy, relativeTo: .title2)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text("\(totalLit.lit) of \(totalLit.total) lit")
                            .scaledFont(11.5, weight: .semibold)
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background(Theme.card, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.cardBorder, lineWidth: 1))
                    }
                    // Named from the active Pack: the reader can switch fields,
                    // and the map must say which one it is drawing.
                    Text("The map of \(ActivePack.inUse.field). Light it up.")
                        .scaledFont(12.5)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.top, 4)

                    if !searchText.isEmpty {
                        searchResultsList
                    } else {
                    NavigationLink(value: FullMapRoute()) {
                        fullMapCard
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("fullMapCard")
                    .padding(.top, 12)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())],
                              spacing: 10) {
                        ForEach(gridStats, id: \.name) { cluster in
                            NavigationLink(value: cluster.name) {
                                ClusterCard(stats: cluster, isGap: cluster.name == gapCluster)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("clusterCard")
                        }
                    }
                    .padding(.top, 12)

                    if let specialty {
                        NavigationLink(value: specialty.name) {
                            specialtyBanner(specialty)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("clusterCard")
                        .padding(.top, 10)
                    }

                    if !outside.isEmpty {
                        outsideSection
                            .padding(.top, 10)
                    }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { clusterName in
                ClusterDetailView(clusterName: clusterName)
            }
            .navigationDestination(for: FullMapRoute.self) { _ in
                FullMapView()
            }
            .searchable(text: $searchText, prompt: "Search concepts")
            .sheet(item: $selectedConcept) { concept in
                ConceptSheetView(concept: concept)
            }
        }
    }

    /// Design 2c/4a: search across every concept, tap → detail sheet.
    private var searchResultsList: some View {
        VStack(spacing: 8) {
            ForEach(searchResults.prefix(12)) { concept in
                conceptRow(concept)
            }
            if searchResults.isEmpty {
                Text("No concepts match “\(searchText)”")
                    .scaledFont(13)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 30)
            }
        }
        .padding(.top, 12)
    }

    private func conceptRow(_ concept: Concept) -> some View {
        Button { selectedConcept = concept } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(concept.name)
                        .scaledFont(14.5, weight: .bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text(concept.category)
                        .scaledFont(11.5)
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer()
                ConceptChip(concept: concept, detailed: true)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .techPulseCard()
        }
        .buttonStyle(.plain)
    }

    /// Concepts this Pack's map does not draw: from other Packs, looked-up
    /// words, adopted Rising terms. Collapsed, because they are kept, not lost (ADR-0015).
    private var outsideSection: some View {
        VStack(spacing: 8) {
            Button { withAnimation { showingOutside.toggle() } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Outside this map · \(outside.count)")
                            .scaledFont(13.5, weight: .bold)
                            .foregroundStyle(Theme.textPrimary)
                        Text("From other Packs and your own reading. Progress is kept.")
                            .scaledFont(11.5)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .scaledFont(12, weight: .bold)
                        .foregroundStyle(Theme.stateLearningText)
                        .rotationEffect(.degrees(showingOutside ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .techPulseCard()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("outsideMap")
            .accessibilityValue(showingOutside ? "Expanded" : "Collapsed")

            if showingOutside {
                ForEach(outside) { concept in
                    conceptRow(concept)
                }
            }
        }
    }

    /// One net, no topic walls — every dot connected (design request).
    private var fullMapCard: some View {
        HStack {
            HStack(spacing: 11) {
                Image(systemName: "circle.hexagongrid.fill")
                    .scaledFont(18, relativeTo: .title3)
                    .foregroundStyle(Theme.stateLearningText)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Full map — one net")
                        .scaledFont(13.5, weight: .bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text("All \(concepts.count) concepts connected, no sections")
                        .scaledFont(11.5)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .scaledFont(12, weight: .bold)
                .foregroundStyle(Theme.stateLearningText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .strokeBorder(Theme.cardBorder, lineWidth: 1))
    }

    private func specialtyBanner(_ stats: KnowledgePathEngine.ClusterStats) -> some View {
        HStack {
            HStack(spacing: 11) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .scaledFont(18, relativeTo: .title3)
                    .foregroundStyle(Theme.stateLearningText)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(stats.name) — your specialty lane")
                        .scaledFont(13.5, weight: .bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(stats.lit) of \(stats.total) lit")
                        .scaledFont(11.5)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .scaledFont(12, weight: .bold)
                .foregroundStyle(Theme.stateLearningText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            LinearGradient(colors: [Theme.learningTint, Theme.card],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: Theme.cardRadius)
        )
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .strokeBorder(Theme.learningBorder, lineWidth: 1))
    }
}

/// One cluster tile: mini-net preview, "N of M lit", progress bar, GAP badge.
struct ClusterCard: View {
    let stats: KnowledgePathEngine.ClusterStats
    let isGap: Bool

    private var barColor: Color {
        if stats.lit == 0 { return Theme.stateNew }
        return stats.ratio >= 0.7 ? Theme.stateKnown : Theme.stateLearning
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                miniNet
                Spacer()
                if isGap {
                    Text("GAP")
                        .scaledFont(9.5, weight: .bold)
                        .kerning(0.3)
                        .foregroundStyle(Theme.stateLearningText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.learningTint, in: Capsule())
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(stats.name)
                    .scaledFont(14.5, weight: .bold)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(stats.lit) of \(stats.total) lit")
                    .scaledFont(11)
                    .foregroundStyle(Theme.textTertiary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule().fill(barColor)
                        .frame(width: max(4, geo.size.width * stats.ratio))
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .strokeBorder(isGap ? Theme.learningBorder : Theme.cardBorder,
                          lineWidth: isGap ? 1.5 : 1))
    }

    /// Tiny abstract net whose dot colors reflect the cluster's completion.
    private var miniNet: some View {
        let dotColors: [Color] = (0..<4).map { index in
            Double(index) / 4 < stats.ratio ? (stats.ratio >= 0.7 ? Theme.stateKnown : Theme.stateLearning) : Theme.stateNew
        }
        return Canvas { ctx, _ in
            let points = [CGPoint(x: 8, y: 9), CGPoint(x: 24, y: 6),
                          CGPoint(x: 22, y: 21), CGPoint(x: 37, y: 10)]
            for (a, b) in [(0, 1), (0, 2), (2, 3)] {
                var path = Path()
                path.move(to: points[a])
                path.addLine(to: points[b])
                ctx.stroke(path, with: .color(Theme.graphEdge), lineWidth: 1.2)
            }
            for (index, point) in points.enumerated() {
                let radius: CGFloat = [4.5, 3.5, 4, 3][index]
                ctx.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                width: radius * 2, height: radius * 2)),
                         with: .color(dotColors[index]))
            }
        }
        .frame(width: 44, height: 28)
    }
}

#Preview {
    KnowledgeMapView()
        .modelContainer(PreviewData.container)
}
