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
    @State private var selectedConcept: Concept?   // drives the glossary strip
    @State private var detailConcept: Concept?     // drives the full sheet
    @State private var graphReset = UUID()
    /// Height of whichever card is pinned over the bottom of the map — the
    /// legend, or the glossary strip once a dot is chosen. Measured rather
    /// than assumed, because both grew with Dynamic Type in #67 and a constant
    /// would under-reserve at exactly the settings where reserving matters.
    @State private var overlayHeight: CGFloat = 0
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
        ZStack {
            RoundedRectangle(cornerRadius: 22)
                .fill(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.cardBorder, lineWidth: 1))
            ForceGraphView(concepts: concepts, links: links,
                           semanticLinks: semanticLinks,
                           dependencies: dependencies,
                           frontier: frontierNames,
                           recent: recentNames,
                           clusterAnchored: true) { name in
                selectedConcept = concepts.first { $0.name == name }
            }
            .id(graphReset)
            // Keep the net out from under the legend. The overlay is a
            // sibling in the ZStack, so the simulation used to lay dots out
            // across the full card and put them where nothing could read them
            // — "Few-Shot Learning" and "Distillation" sat underneath it
            // (#78). Shrinking the graph's frame rather than insetting the
            // simulation keeps configure, step, the draw transform and the
            // label pass's edge culling all working from one rectangle.
            .padding(.bottom, overlayHeight)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            if let selectedConcept {
                glossaryStrip(selectedConcept)
            } else {
                legend
            }
            recenterButton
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
        .sheet(item: $detailConcept) { concept in
            ConceptSheetView(concept: concept)
        }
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
        if IntelligenceService.isModelAvailable {
            sectionLabel("How it connects · written on this phone")
            if let connection = written[concept.name]?.connection {
                Text(connection)
                    .scaledFont(12.5)
                    .foregroundStyle(Theme.textStrong)
                    .lineSpacing(3)
                    .lineLimit(4)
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
                                .lineLimit(2)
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

    /// Tap a dot → brief review of what the keyword means, right under the map.
    private func glossaryStrip(_ concept: Concept) -> some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Circle().fill(stripColor(concept)).frame(width: 9, height: 9)
                    Text(concept.name)
                        .scaledFont(14.5, weight: .heavy)
                        .foregroundStyle(Theme.textPrimary)
                    ConceptChip(concept: concept, detailed: true)
                    Spacer()
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { selectedConcept = nil }
                    } label: {
                        Image(systemName: "xmark")
                            .badgeGlyph(11, weight: .bold)
                            .foregroundStyle(Theme.textTertiary)
                            .frame(width: 26, height: 26)
                            .background(Theme.newTint, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                Text(concept.conceptDefinition.isEmpty
                     ? "No definition yet — reading tagged articles fills this in."
                     : concept.conceptDefinition)
                    .scaledFont(12.5)
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(3)
                    .lineLimit(2)
                insight(concept)
                Button { detailConcept = concept } label: {
                    Text("Details ›")
                        .scaledFont(12.5, weight: .bold)
                        .foregroundStyle(Theme.stateLearningText)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("glossaryDetails")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Theme.card.opacity(0.96), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.learningBorder, lineWidth: 1))
            .shadow(color: Theme.shadow.opacity(0.08), radius: 10, y: 5)
            .padding(12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { overlayHeight = $0 }
        }
        .accessibilityIdentifier("glossaryStrip")
    }

    private func stripColor(_ concept: Concept) -> Color {
        switch concept.masteryState {
        case .new: Theme.stateNew
        case .learning: Theme.stateLearning
        case .known: Theme.stateKnown
        }
    }

    private var legend: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 12) {
                    legendDot(Theme.stateNew, "New")
                    legendDot(Theme.stateLearning, "Learning")
                    legendDot(Theme.stateKnown, "Known")
                    Spacer()
                    Text("pinch to zoom")
                        .scaledFont(11)
                        .foregroundStyle(Theme.textTertiary)
                }
                // Three kinds of connection (ADR-0002), keyed so the map can
                // actually be read rather than merely looked at.
                HStack(spacing: 12) {
                    legendEdge(.dependency, "Learn first")
                    legendEdge(.semantic, "Related")
                    legendEdge(.coread, "Read together")
                    Spacer()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Theme.card.opacity(0.92), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.cardBorder, lineWidth: 1))
            .padding(12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { overlayHeight = $0 }
        }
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

    private var recenterButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button { graphReset = UUID() } label: {
                    Image(systemName: "scope")
                        .badgeGlyph(16, weight: .semibold)
                        .foregroundStyle(Theme.textLabel)
                        .frame(width: 42, height: 42)
                        .background(Theme.card.opacity(0.94), in: Circle())
                        .overlay(Circle().strokeBorder(Theme.cardBorder, lineWidth: 1))
                        .shadow(color: Theme.shadow.opacity(0.1), radius: 7, y: 4)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 14)
                .padding(.bottom, 64)
            }
        }
    }
}
