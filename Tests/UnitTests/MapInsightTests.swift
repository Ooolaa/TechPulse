import Testing
import Foundation
@testable import TechPulse

@MainActor
@Suite("Map insight: how a dot connects, and what next")
struct MapInsightTests {

    private func concept(_ name: String, lit: Bool) -> Concept {
        let concept = Concept(name: name, category: "AI", definition: "about \(name)")
        concept.masteryLevel = lit ? 0.5 : 0.0
        return concept
    }

    private func pack(_ names: [String], stage: [String]) -> ActivePack {
        ActivePack(field: "AI", specialtyCluster: nil, clusterOrder: ["AI"],
                   stages: [.init(title: "S1", subtitle: "", concepts: stage)],
                   suggestedSources: [], conceptNames: names, sideQuestConcepts: [],
                   origin: .imported)
    }

    private func dep(_ prerequisite: String, _ dependent: String) -> ConceptDependency {
        ConceptDependency(prerequisite: prerequisite, dependent: dependent)
    }

    @Test("unlit foundations come first, in path order, then what builds on it")
    func foundationsFirst() {
        let all = ["Vectors", "Embeddings", "RAG", "Agents"].map { concept($0, lit: false) }
        let suggestions = MapInsight.suggestions(
            for: all[2], concepts: all,
            dependencies: [dep("Embeddings", "RAG"), dep("Vectors", "RAG"), dep("RAG", "Agents")],
            semanticLinks: [], pack: pack(all.map(\.name), stage: ["Vectors", "Embeddings"]))
        #expect(suggestions.map(\.concept.name) == ["Vectors", "Embeddings", "Agents"])
        #expect(suggestions.map(\.kind) == [.foundation, .foundation, .further])
    }

    @Test("a lit foundation is not suggested, and a ready next step beats one that is not")
    func skipsLitAndPrefersReady() {
        let rag = concept("RAG", lit: true), embeddings = concept("Embeddings", lit: true)
        let agents = concept("Agents", lit: false), evals = concept("Evals", lit: false)
        let tools = concept("Tools", lit: false)
        let all = [rag, embeddings, agents, evals, tools]
        let suggestions = MapInsight.suggestions(
            for: rag, concepts: all,
            dependencies: [dep("Embeddings", "RAG"), dep("RAG", "Agents"), dep("RAG", "Evals"),
                           dep("Tools", "Agents")],
            semanticLinks: [], pack: pack(all.map(\.name), stage: ["Agents", "Evals"]))
        // Agents is earlier on the path but still needs Tools; Evals is ready now.
        #expect(suggestions.map(\.concept.name) == ["Evals", "Agents"])
        #expect(suggestions.allSatisfy { $0.kind == .further })
    }

    @Test("related Concepts fill the rest, strongest first, never twice and at most three")
    func relatedFills() {
        let rag = concept("RAG", lit: false)
        let others = ["A", "B", "C", "D"].map { concept($0, lit: false) }
        let lit = concept("Known", lit: true)
        let all = [rag, lit] + others
        let suggestions = MapInsight.suggestions(
            for: rag, concepts: all, dependencies: [dep("RAG", "A")],
            semanticLinks: [SemanticLink(conceptA: "A", conceptB: "RAG", strength: 0.9),
                            SemanticLink(conceptA: "B", conceptB: "RAG", strength: 0.4),
                            SemanticLink(conceptA: "C", conceptB: "RAG", strength: 0.7),
                            SemanticLink(conceptA: "Known", conceptB: "RAG", strength: 0.95)],
            pack: pack(all.map(\.name), stage: []))
        #expect(suggestions.map(\.concept.name) == ["A", "C", "B"])
    }

    @Test("what the reader already knows around a dot comes from every kind of edge")
    func knownNeighbours() {
        let rag = concept("RAG", lit: false)
        let pre = concept("Embeddings", lit: true), read = concept("Search", lit: true)
        let means = concept("Retrieval", lit: true), dim = concept("Agents", lit: false)
        let known = MapInsight.known(
            around: rag, concepts: [rag, pre, read, means, dim],
            dependencies: [dep("Embeddings", "RAG"), dep("RAG", "Agents")],
            coread: [ConceptLink(conceptA: "RAG", conceptB: "Search", strength: 0.5)],
            semantic: [SemanticLink(conceptA: "RAG", conceptB: "Retrieval", strength: 0.5),
                       SemanticLink(conceptA: "Agents", conceptB: "RAG", strength: 0.9)])
        #expect(known.map(\.name) == ["Embeddings", "Search", "Retrieval"])
    }

    @Test("the prompt names what is known and why each suggestion is there")
    func promptCarriesTheGraph() {
        let rag = concept("RAG", lit: false)
        let prompt = MapInsight.prompt(
            for: rag, known: [concept("Embeddings", lit: true)], articles: ["Search, rebuilt"],
            suggestions: [.init(concept: concept("Vectors", lit: false), kind: .foundation),
                          .init(concept: concept("Agents", lit: false), kind: .further)])
        #expect(prompt.contains("Embeddings"))
        #expect(prompt.contains("Search, rebuilt"))
        #expect(prompt.contains("1. Vectors — foundation"))
        #expect(prompt.contains("2. Agents — goes further"))
    }

    @Test("without a model each suggestion still says why, from the edge itself")
    func fallbackReasons() {
        let vectors = MapInsight.Suggestion(concept: concept("Vectors", lit: false), kind: .foundation)
        let agents = MapInsight.Suggestion(concept: concept("Agents", lit: false), kind: .further)
        #expect(MapInsight.fallbackReason(vectors, about: "RAG").contains("RAG"))
        #expect(MapInsight.fallbackReason(vectors, about: "RAG")
                != MapInsight.fallbackReason(agents, about: "RAG"))
    }
}
