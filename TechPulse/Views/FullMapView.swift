import SwiftUI
import SwiftData

struct FullMapRoute: Hashable {}

/// The whole net in one view: every concept connected across all clusters —
/// co-occurrence links plus dependency edges, no topic walls.
struct FullMapView: View {
    @Query(sort: \Concept.masteryLevel, order: .reverse) private var stored: [Concept]
    /// Only what the active Pack's map draws (ADR-0015).
    private var concepts: [Concept] { stored.filter(ActivePack.inUse.maps) }
    @Query private var links: [ConceptLink]
    @Query private var semanticLinks: [SemanticLink]
    @Query private var dependencies: [ConceptDependency]
    @State private var selectedConcept: Concept?   // drives the panel
    @State private var detailConcept: Concept?     // drives the full sheet
    @State private var graphReset = UUID()
    @State private var showingLegend = false
    /// What the model wrote about each dot tapped this visit, by name. Not
    /// stored: it describes the map as it is now, which reading changes.
    @State private var written: [String: MapInsightText] = [:]
    @State private var writing: String?

    private var frontierNames: Set<String> {
        KnowledgePathEngine.frontier(concepts: concepts, dependencies: dependencies)
    }

    /// Dots that arrived in the last 24 h — reading visibly grows the net.
    /// The initial seeding batch is excluded (on a fresh install everything
    /// is "new", and 73 pulsing rings mean nothing).
    private var recentNames: Set<String> {
        guard let epoch = concepts.map(\.firstSeen).min() else { return [] }
        let cutoff = Date.now.addingTimeInterval(-86_400)
        return Set(concepts
            .filter { $0.firstSeen > cutoff && $0.firstSeen > epoch.addingTimeInterval(3_600) }
            .map(\.name))
    }

    private var litCount: Int {
        concepts.filter(KnowledgePathEngine.isLit).count
    }

    var body: some View {
        // Nothing is pinned over the map any more: the key sits behind (i) and
        // a tapped dot's details slide up as a panel, so the whole card is the
        // map. The bottom used to hold the key, the details strip and the
        // recentre button at once, over the dots they were about.
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 22)
                .fill(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.cardBorder, lineWidth: 1))
            ForceGraphView(concepts: concepts, links: links,
                           semanticLinks: semanticLinks,
                           dependencies: dependencies,
                           frontier: frontierNames,
                           recent: recentNames,
                           clusterAnchored: true,
                           clusterOrder: ActivePack.inUse.clusterOrder,
                           selected: selectedConcept?.name,
                           onSelect: { name in
                               selectedConcept = concepts.first { $0.name == name }
                           },
                           onDeselect: { selectedConcept = nil })
            .id(graphReset)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            mapControls
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .navigationTitle("Full map")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(litCount) of \(concepts.count) lit")
                    .scaledFont(11, weight: .semibold)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .sheet(isPresented: panelShown) { panel }
        .task(id: selectedConcept?.name) {
            guard let concept = selectedConcept, written[concept.name] == nil,
                  IntelligenceService.isModelAvailable else { return }
            writing = concept.name
            let known = MapInsight.known(around: concept, concepts: concepts,
                                         dependencies: dependencies,
                                         coread: links, semantic: semanticLinks)
            let articles = concept.articles.filter(\.isRead).prefix(2).map(\.title)
            if let text = await IntelligenceService.mapInsight(
                for: concept, known: known, articles: Array(articles),
                suggestions: suggestions(for: concept)) {
                written[concept.name] = text
            }
            if writing == concept.name { writing = nil }
        }
    }

    private func suggestions(for concept: Concept) -> [MapInsight.Suggestion] {
        MapInsight.suggestions(for: concept, concepts: concepts,
                               dependencies: dependencies, semanticLinks: semanticLinks)
    }

    /// The model's reason when it has written one for this slot, else the
    /// one the edge itself gives.
    private func reason(_ index: Int, _ suggestion: MapInsight.Suggestion,
                        about concept: Concept) -> String {
        if let reasons = written[concept.name]?.reasons, reasons.indices.contains(index),
           !reasons[index].isEmpty {
            return reasons[index]
        }
        return MapInsight.fallbackReason(suggestion, about: concept.name)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .scaledFont(10.5, weight: .bold)
            .foregroundStyle(Theme.textTertiary)
            .textCase(.uppercase)
            .kerning(0.5)
            .padding(.top, 4)
    }

    private func kindBadge(_ kind: MapInsight.Kind) -> some View {
        Text(kind == .foundation ? "Foundation" : "Goes further")
            .scaledFont(10, weight: .bold)
            .foregroundStyle(kind == .foundation ? Theme.textSecondary : Theme.stateLearningText)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(kind == .foundation ? Theme.newTint : Theme.learningTint, in: Capsule())
    }

    /// How the dot connects to what the reader knows, and what to learn next
    /// with the reason for each: underneath it (a foundation) or past it.
    @ViewBuilder private func insight(_ concept: Concept) -> some View {
        if written[concept.name] != nil || writing == concept.name {
            sectionLabel("How it connects · written on this phone")
            if let connection = written[concept.name]?.connection {
                Text(connection)
                    .scaledFont(12.5)
                    .foregroundStyle(Theme.textStrong)
                    .lineSpacing(3)
            } else if writing == concept.name {
                HStack(spacing: 7) {
                    ProgressView().controlSize(.small)
                    Text("Connecting it to what you know…")
                        .scaledFont(12)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        let next = suggestions(for: concept)
        if !next.isEmpty {
            sectionLabel("Next, and why")
            ForEach(Array(next.enumerated()), id: \.element.concept.name) { index, suggestion in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { selectedConcept = suggestion.concept }
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(suggestion.concept.name)
                                    .scaledFont(12.5, weight: .bold)
                                    .foregroundStyle(Theme.textPrimary)
                                kindBadge(suggestion.kind)
                            }
                            Text(reason(index, suggestion, about: concept))
                                .scaledFont(12)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .badgeGlyph(10, weight: .semibold)
                            .foregroundStyle(Theme.textTertiary)
                            .padding(.top, 3)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mapSuggestion")
            }
        }
    }

    /// Open while a dot is tapped; swiping it away lets the dot go.
    private var panelShown: Binding<Bool> {
        Binding(get: { selectedConcept != nil },
                set: { if !$0 { selectedConcept = nil } })
    }

    /// A tapped dot's details, sliding up over the map. The map stays live
    /// behind it at the lower height, so another dot can be tapped without
    /// closing it.
    @ViewBuilder private var panel: some View {
        if let concept = selectedConcept {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Circle().fill(stripColor(concept)).frame(width: 10, height: 10)
                        Text(concept.name)
                            .scaledFont(17, weight: .heavy)
                            .foregroundStyle(Theme.textPrimary)
                        ConceptChip(concept: concept, detailed: true)
                        Spacer()
                    }
                    Text(concept.conceptDefinition.isEmpty
                         ? "No definition yet — reading tagged articles fills this in."
                         : concept.conceptDefinition)
                        .scaledFont(13.5)
                        .foregroundStyle(Theme.textSecondary)
                        .lineSpacing(3)
                    insight(concept)
                    Button { detailConcept = concept } label: {
                        Text("Details ›")
                            .scaledFont(13.5, weight: .bold)
                            .foregroundStyle(Theme.stateLearningText)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                    .accessibilityIdentifier("glossaryDetails")
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 16)
            }
            .accessibilityIdentifier("glossaryStrip")
            .presentationDetents([.fraction(0.45), .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.45)))
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.card)
            .sheet(item: $detailConcept) { concept in
                ConceptSheetView(concept: concept)
            }
        }
    }

    private func stripColor(_ concept: Concept) -> Color {
        switch concept.masteryState {
        case .new: Theme.stateNew
        case .learning: Theme.stateLearning
        case .known: Theme.stateKnown
        }
    }

    /// The map's key, behind the (i) button.
    private var legendContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                legendDot(Theme.stateNew, "New")
                legendDot(Theme.stateLearning, "Learning")
                legendDot(Theme.stateKnown, "Known")
            }
            // Three kinds of connection (ADR-0002), keyed so the map can
            // actually be read rather than merely looked at.
            HStack(spacing: 12) {
                legendEdge(.dependency, "Learn first")
                legendEdge(.semantic, "Related")
                legendEdge(.coread, "Read together")
            }
            Text("Dashed ring: ready to learn. Tap a dot to see how it connects; pinch to zoom.")
                .scaledFont(11)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .accessibilityIdentifier("mapLegend")
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .scaledFont(11, weight: .semibold)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    /// A sample of the real line, drawn from the same colour the map uses —
    /// the key and the map cannot drift apart.
    private func legendEdge(_ kind: GraphSimulation.Edge.Kind, _ label: String) -> some View {
        let color = ForceGraphView.edgeColor(kind)
        return HStack(spacing: 5) {
            HStack(spacing: kind == .semantic ? 2 : 0) {
                if kind == .semantic {
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule().fill(color).frame(width: 4, height: 2)
                    }
                } else {
                    Capsule().fill(color).frame(width: 16, height: 2)
                }
                if kind == .dependency {
                    Image(systemName: "arrowtriangle.right.fill")
                        .badgeGlyph(7)
                        .foregroundStyle(Theme.graphArrow)
                }
            }
            .frame(width: 22, alignment: .leading)
            Text(label)
                .scaledFont(11, weight: .semibold)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    /// Key and recentre, bottom right: the panel covers them while a dot is
    /// open, when neither is wanted, and up top they sat on island names.
    private var mapControls: some View {
        VStack(spacing: 10) {
            roundButton("info", label: "Map key") { showingLegend = true }
                .accessibilityIdentifier("mapLegendButton")
                .popover(isPresented: $showingLegend) {
                    legendContent.presentationCompactAdaptation(.popover)
                }
            roundButton("scope", label: "Recentre map") {
                selectedConcept = nil
                graphReset = UUID()
            }
        }
        .padding(12)
    }

    private func roundButton(_ symbol: String, label: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .badgeGlyph(15, weight: .semibold)
                .foregroundStyle(Theme.textLabel)
                .frame(width: 38, height: 38)
                .background(Theme.card.opacity(0.94), in: Circle())
                .overlay(Circle().strokeBorder(Theme.cardBorder, lineWidth: 1))
                .shadow(color: Theme.shadow.opacity(0.1), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
