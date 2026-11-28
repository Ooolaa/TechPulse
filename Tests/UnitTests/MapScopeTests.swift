import Testing
import Foundation
import SwiftData
@testable import TechPulse

/// ADR-0015: the map is the active Pack's, and what falls outside it is kept,
/// not drawn. Plus the two recoveries the UX audit asked for.
@MainActor
@Suite("Map scope and recoveries", .serialized)
struct MapScopeTests {

    private static let store = TestStore()

    private func pack(names: [String], clusters: [String], others: Set<String> = []) -> ActivePack {
        ActivePack(field: "Security Engineering", specialtyCluster: nil, clusterOrder: clusters,
                   stages: [], suggestedSources: [], conceptNames: names, sideQuestConcepts: [],
                   origin: .builtin, otherPacksConceptNames: others)
    }

    private func concept(_ name: String, in cluster: String) -> Concept {
        Concept(name: name, category: cluster, definition: "d")
    }

    // MARK: What the map draws

    @Test("a Concept the Pack names is on its map")
    func namedIsMapped() {
        let security = pack(names: ["XSS"], clusters: ["Web & AppSec"])
        #expect(security.maps(concept("XSS", in: "Web & AppSec")))
    }

    @Test("a dot grown from reading under one of the Pack's Clusters is on its map")
    func grownIsMapped() {
        let security = pack(names: ["XSS"], clusters: ["Web & AppSec"])
        #expect(security.maps(concept("DOM Clobbering", in: "Web & AppSec")))
    }

    @Test("a retired Pack's Concept is not drawn, even under a shared Cluster name")
    func retiredSharedClusterIsNot() {
        // Both built-in Packs have a "Foundations"; the AI one's Python is not
        // part of the Security map just because the Cluster names match.
        let security = pack(names: ["Networking"], clusters: ["Foundations"], others: ["Python"])
        #expect(!security.maps(concept("Python", in: "Foundations")))
        #expect(security.maps(concept("Networking", in: "Foundations")))
    }

    @Test("a Concept both Packs name stays on the active one's map")
    func sharedNameStays() {
        let security = pack(names: ["Prompt Injection"], clusters: ["AI Security"],
                            others: ["Prompt Injection"])
        #expect(security.maps(concept("Prompt Injection", in: "AI Security")))
    }

    @Test("looked-up words, Rising terms and the résumé's own Clusters are outside")
    func readersIslandsAreOutside() {
        let ai = pack(names: ["RAG"], clusters: ["LLM Engineering"])
        #expect(!ai.maps(concept("Mutex", in: WordSelection.cluster)))
        #expect(!ai.maps(concept("Diffusion Transformers", in: HotTopics.adoptedCluster)))
        #expect(!ai.maps(concept("Terraform", in: "Dev Tools")))
    }

    @Test("Cluster progress counts only what the map draws")
    func clusterStatsAgreeWithTheMap() {
        let security = pack(names: ["Networking"], clusters: ["Foundations"], others: ["Python"])
        let stats = KnowledgePathEngine.clusterStats(
            concepts: [concept("Networking", in: "Foundations"), concept("Python", in: "Foundations"),
                       concept("Terraform", in: "Dev Tools")],
            pack: security)
        #expect(stats.map(\.name) == ["Foundations"])
        #expect(stats.first?.total == 1)
    }

    // MARK: "I know this" can be taken back

    @Test("undo restores the Mastery the mark added and drops its event")
    func unmarkRestores() throws {
        let context = try Self.store.makeContext()
        let rag = concept("RAG", in: "LLM Engineering")
        rag.masteryLevel = 0.3
        context.insert(rag)
        KnowledgeEngine.markKnown(rag, context: context)
        #expect(rag.masteryLevel == 1.0)

        KnowledgeEngine.unmarkKnown(rag, context: context)
        #expect(!rag.isMarkedKnown)
        #expect(abs(rag.masteryLevel - 0.3) < 1e-9)
        let events = try context.fetch(FetchDescriptor<LearningEvent>())
        #expect(!events.contains { $0.kind == "markedKnown" && $0.conceptName == "RAG" })
    }

    @Test("undo on a Concept marked with no event sends it back to new")
    func unmarkWithoutEvent() throws {
        let context = try Self.store.makeContext()
        let seeded = concept("Terraform", in: "Dev Tools")
        seeded.isMarkedKnown = true
        seeded.masteryLevel = 1.0
        context.insert(seeded)

        KnowledgeEngine.unmarkKnown(seeded, context: context)
        #expect(!seeded.isMarkedKnown)
        #expect(seeded.masteryLevel == 0)
    }

    // MARK: arXiv's preamble

    @Test("arXiv's announce preamble is dropped from a description")
    func arxivPreambleDropped() {
        let raw = "arXiv:2611.33197v1 Announce Type: new \nAbstract: Cognitive Load Theory shows…"
        #expect(RSSParser.droppingArxivPreamble(raw) == "Cognitive Load Theory shows…")
    }

    @Test("a description without the preamble is untouched")
    func otherDescriptionsUntouched() {
        let raw = "Abstract thinking about arXiv: an essay."
        #expect(RSSParser.droppingArxivPreamble(raw) == raw)
    }
}
