import Foundation

/// What the full map says about a tapped dot: how it connects to what the
/// reader already knows, and up to three Concepts to learn next, each with the
/// reason it is there.
///
/// The map picks; the model only explains. Which Concepts are suggested, and
/// whether each is a foundation or goes further, comes from the Pack's
/// Dependencies and Semantic Links — so the suggestions are the same with or
/// without a model, and a model can't invent a Concept the map doesn't have.
@MainActor
enum MapInsight {
    enum Kind: Equatable {
        /// An unlit prerequisite: what has to be understood underneath.
        case foundation
        /// Builds on this Concept, or sits next to it in meaning.
        case further
    }

    struct Suggestion {
        let concept: Concept
        let kind: Kind
    }

    /// Unlit foundations first, in path order: without them the rest doesn't
    /// hold. Then the Concepts that build on this one, ready ones first. Then
    /// related ones, strongest first, if there is still room.
    static func suggestions(for concept: Concept, concepts: [Concept],
                            dependencies: [ConceptDependency], semanticLinks: [SemanticLink],
                            pack: ActivePack = .inUse, limit: Int = 3) -> [Suggestion] {
        let byName = Dictionary(concepts.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        var rank: [String: Int] = [:]
        for (i, name) in pack.pathOrder(dependencies: dependencies).enumerated() where rank[name] == nil {
            rank[name] = i
        }
        let frontier = KnowledgePathEngine.frontier(concepts: concepts, dependencies: dependencies, pack: pack)
        func unlit(_ names: [String]) -> [Concept] {
            names.compactMap { byName[$0] }.filter { !KnowledgePathEngine.isLit($0) }
        }
        let byRank: (Concept, Concept) -> Bool = {
            (rank[$0.name] ?? .max, $0.name) < (rank[$1.name] ?? .max, $1.name)
        }

        let foundations = unlit(dependencies.filter { $0.dependent == concept.name }.map(\.prerequisite))
            .sorted(by: byRank)
        let builds = unlit(dependencies.filter { $0.prerequisite == concept.name }.map(\.dependent))
            .sorted { a, b in
                let (ra, rb) = (frontier.contains(a.name), frontier.contains(b.name))
                return ra != rb ? ra : byRank(a, b)
            }
        let related = ConceptNeighbours.around(concept.name, concepts: concepts,
                                               coread: [], semantic: semanticLinks)
            .related.filter { !KnowledgePathEngine.isLit($0) }

        var seen: Set<String> = [concept.name]
        let ordered = foundations.map { Suggestion(concept: $0, kind: .foundation) }
            + (builds + related).map { Suggestion(concept: $0, kind: .further) }
        return Array(ordered.filter { seen.insert($0.concept.name).inserted }.prefix(limit))
    }

    /// Lit Concepts joined to this one by any edge: what the reader already
    /// has to hang it on. Prerequisites first, then what they read with it,
    /// then what is related, then what builds on it.
    static func known(around concept: Concept, concepts: [Concept],
                      dependencies: [ConceptDependency],
                      coread: [ConceptLink], semantic: [SemanticLink]) -> [Concept] {
        let byName = Dictionary(concepts.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let neighbours = ConceptNeighbours.around(concept.name, concepts: concepts,
                                                  coread: coread, semantic: semantic)
        let candidates = dependencies.filter { $0.dependent == concept.name }.compactMap { byName[$0.prerequisite] }
            + neighbours.readTogether + neighbours.related
            + dependencies.filter { $0.prerequisite == concept.name }.compactMap { byName[$0.dependent] }
        var seen: Set<String> = []
        return Array(candidates.filter { KnowledgePathEngine.isLit($0) && seen.insert($0.name).inserted }
            .prefix(5))
    }

    static let instructions = """
    You help a learner see where a concept fits in what they already know. \
    Use only the concept names given, in everyday words. For "connection", \
    write two short sentences linking the concept to things the reader already \
    knows, by name; if they know nothing connected yet, say what it rests on. \
    For "reasons", write one sentence per suggested topic, in the order given: \
    for a foundation, what it lets the reader understand about the concept; \
    for one that goes further, what it adds beyond the concept.
    """

    static func prompt(for concept: Concept, known: [Concept], articles: [String],
                       suggestions: [Suggestion]) -> String {
        var text = "Concept: \(concept.name) — \(concept.conceptDefinition)\n\n"
        text += known.isEmpty
            ? "The reader knows nothing connected to it yet.\n"
            : "The reader already knows:\n" + known.map { "- \($0.name): \($0.conceptDefinition)\n" }.joined()
        if !articles.isEmpty {
            text += "\nArticles they read about it: " + articles.map { "\"\($0)\"" }.joined(separator: ", ") + "\n"
        }
        text += "\nSuggested next, in this order:\n"
        for (i, suggestion) in suggestions.enumerated() {
            let kind = suggestion.kind == .foundation ? "foundation" : "goes further"
            text += "\(i + 1). \(suggestion.concept.name) — \(kind)\n"
        }
        return text
    }

    /// The reason shown when there is no model, or it skipped one.
    static func fallbackReason(_ suggestion: Suggestion, about name: String) -> String {
        switch suggestion.kind {
        case .foundation: "\(name) rests on this — learn it first for a solid footing."
        case .further: "Takes you beyond \(name)."
        }
    }
}
