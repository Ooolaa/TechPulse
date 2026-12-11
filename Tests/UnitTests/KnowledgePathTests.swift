import Testing
import Foundation
import SwiftData
@testable import TechPulse

@MainActor
@Suite("Knowledge path engine", .serialized)
struct KnowledgePathTests {

    private static let store = TestStore()
    private func makeContext() throws -> ModelContext { try Self.store.makeContext() }

    private func concept(_ name: String, _ category: String, lit: Bool) -> Concept {
        let c = Concept(name: name, category: category, definition: "d")
        c.masteryLevel = lit ? 0.5 : 0.0
        return c
    }

    @Test("frontier: ready only when every prerequisite is lit, pack concepts only")
    func frontier() {
        let linalg = concept("Linear Algebra", "Foundations", lit: true)
        let embeddings = concept("Embeddings", "Foundations", lit: false)     // LA → Emb: ready
        let attention = concept("Attention", "Foundations", lit: false)       // Emb → Att: blocked
        let tokenization = concept("Tokenization", "Foundations", lit: false) // no prereqs: ready
        let junk = concept("LiNO", "Open Source", lit: false)                 // not in pack: excluded
        let deps = [ConceptDependency(prerequisite: "Linear Algebra", dependent: "Embeddings"),
                    ConceptDependency(prerequisite: "Embeddings", dependent: "Attention")]

        let frontier = KnowledgePathEngine.frontier(
            concepts: [linalg, embeddings, attention, tokenization, junk],
            dependencies: deps)
        #expect(frontier == ["Embeddings", "Tokenization"])
    }

    @Test("gap cluster: lowest completion among pack clusters")
    func gap() {
        let concepts = [
            concept("F1", "Foundations", lit: true),
            concept("F2", "Foundations", lit: true),
            concept("E1", "Evaluation", lit: false),
            concept("E2", "Evaluation", lit: false),
            concept("L1", "LLM Engineering", lit: true),
            concept("L2", "LLM Engineering", lit: false),
        ]
        #expect(KnowledgePathEngine.gapCluster(concepts: concepts) == "Evaluation")
    }

    @Test("next dot follows learning-path order and finds matching articles")
    func nextDot() {
        // "Embeddings" (stage 1) and "Tool Use" (stage 5) both frontier →
        // recommendation must pick the stage-1 concept.
        let embeddings = concept("Embeddings", "Foundations", lit: false)
        let toolUse = concept("Tool Use", "Agents", lit: false)
        let linalg = concept("Linear Algebra", "Foundations", lit: true)
        let deps = [ConceptDependency(prerequisite: "Linear Algebra", dependent: "Embeddings")]

        let article = Article(guid: "a1", title: "Embeddings in practice", content: "",
                              publishedAt: .now, sourceName: "s")
        article.concepts = [embeddings]

        let rec = KnowledgePathEngine.nextDot(concepts: [embeddings, toolUse, linalg],
                                              dependencies: deps, articles: [article])
        #expect(rec?.concept.name == "Embeddings")
        #expect(rec?.litPrerequisites == ["Linear Algebra"])
        #expect(rec?.articles.count == 1)
    }

    // MARK: Read next — one article after this one, the next step on the map

    private func article(_ guid: String, _ concepts: [Concept], read: Bool = false,
                         daysAgo: Double = 0) -> Article {
        let a = Article(guid: guid, title: guid, content: "",
                        publishedAt: .now.addingTimeInterval(-daysAgo * 86_400), sourceName: "s")
        a.concepts = concepts
        a.isRead = read
        return a
    }

    /// Linear Algebra is lit, so Embeddings (stage 1) and Tool Use (stage 5,
    /// no prerequisites) are both on the Frontier.
    private func map() -> (linalg: Concept, embeddings: Concept, toolUse: Concept,
                           all: [Concept], deps: [ConceptDependency]) {
        let linalg = concept("Linear Algebra", "Foundations", lit: true)
        let embeddings = concept("Embeddings", "Foundations", lit: false)
        let toolUse = concept("Tool Use", "Agents", lit: false)
        return (linalg, embeddings, toolUse, [linalg, embeddings, toolUse],
                [ConceptDependency(prerequisite: "Linear Algebra", dependent: "Embeddings")])
    }

    @Test("read next is the article that teaches a Frontier Concept, over a newer one that only overlaps")
    func readNextPrefersFrontier() {
        let m = map()
        let current = article("A", [m.linalg])
        let teaches = article("B-teaches", [m.embeddings, m.linalg], daysAgo: 3)
        let overlaps = article("B-overlaps", [m.linalg], daysAgo: 0)

        let next = KnowledgePathEngine.readNext(after: current, concepts: m.all,
                                                dependencies: m.deps,
                                                articles: [current, overlaps, teaches])
        #expect(next?.article.guid == "B-teaches")
        #expect(next?.teaches == "Embeddings")
        #expect(next?.shared == ["Linear Algebra"])
    }

    @Test("among Frontier articles, one that builds on this article beats one that does not")
    func readNextPrefersConnected() {
        let m = map()
        let current = article("A", [m.linalg])
        let unconnected = article("B-embeddings", [m.embeddings])     // earlier Stage, nothing shared
        let connected = article("B-tools", [m.toolUse, m.linalg])

        let next = KnowledgePathEngine.readNext(after: current, concepts: m.all,
                                                dependencies: m.deps,
                                                articles: [unconnected, connected])
        #expect(next?.article.guid == "B-tools")
    }

    @Test("among connected Frontier articles, the earlier Stage wins, as the Next Dot does")
    func readNextFollowsStages() {
        let m = map()
        let current = article("A", [m.linalg])
        let tools = article("B-tools", [m.toolUse, m.linalg], daysAgo: 0)
        let embeddings = article("B-embeddings", [m.embeddings, m.linalg], daysAgo: 5)

        let next = KnowledgePathEngine.readNext(after: current, concepts: m.all,
                                                dependencies: m.deps,
                                                articles: [tools, embeddings])
        #expect(next?.article.guid == "B-embeddings")
    }

    @Test("with nothing on the Frontier to read, the most-shared unread article is next")
    func readNextFallsBackToOverlap() {
        let m = map()
        let rag = concept("RAG", "LLM Engineering", lit: true)
        let current = article("A", [m.linalg, rag])
        let one = article("B-one", [rag])
        let two = article("B-two", [rag, m.linalg])

        let next = KnowledgePathEngine.readNext(after: current, concepts: m.all + [rag],
                                                dependencies: m.deps,
                                                articles: [one, two])
        #expect(next?.article.guid == "B-two")
        #expect(next?.teaches == nil)
    }

    @Test("never this article, never one already read, and nothing when nothing connects")
    func readNextExclusions() {
        let m = map()
        let current = article("A", [m.linalg, m.embeddings])
        let read = article("B-read", [m.embeddings], read: true)
        let stranger = article("B-stranger", [])

        let next = KnowledgePathEngine.readNext(after: current, concepts: m.all,
                                                dependencies: m.deps,
                                                articles: [current, read, stranger])
        #expect(next == nil)
    }

    @Test("gap tag names the frontier concept an article fills")
    func gapTag() {
        let rag = concept("RAG", "LLM Engineering", lit: false)
        let article = Article(guid: "a2", title: "t", content: "", publishedAt: .now, sourceName: "s")
        article.concepts = [rag]
        let tag = KnowledgePathEngine.gapTag(for: article, frontierNames: ["RAG"],
                                             gapClusterName: nil)
        #expect(tag == "Fills your gap: RAG")
    }

    @Test("pack seed: ~68 concepts, dependencies, idempotent, keeps known green")
    func packSeed() throws {
        UserDefaults.standard.removeObject(forKey: "knowledgePackVersion")
        let context = try makeContext()

        // Pre-existing known concept (from the resume) must keep its mastery
        // and join the pack's cluster.
        let fineTuning = Concept(name: "Fine-Tuning", category: "LLMs", definition: "old")
        fineTuning.isMarkedKnown = true
        fineTuning.masteryLevel = 1.0
        context.insert(fineTuning)
        try context.save()

        KnowledgePack.seedIfNeeded(context: context)

        let concepts = try context.fetch(FetchDescriptor<Concept>())
        let deps = try context.fetch(FetchDescriptor<ConceptDependency>())
        #expect(concepts.count == KnowledgePack.concepts.count)   // merged, not duplicated
        #expect(deps.count > 40)
        #expect(fineTuning.isMarkedKnown && fineTuning.masteryLevel == 1.0)
        #expect(fineTuning.category == "Foundations")

        // Second call (as after a pack-version bump): merge again, no duplicates.
        UserDefaults.standard.set(0, forKey: "knowledgePackVersion")
        KnowledgePack.seedIfNeeded(context: context)
        #expect(try context.fetch(FetchDescriptor<Concept>()).count == concepts.count)
        UserDefaults.standard.removeObject(forKey: "knowledgePackVersion")
    }

    @Test("stage progress: current stage is first incomplete")
    func stages() {
        var concepts: [Concept] = []
        for name in KnowledgePack.stages[0].conceptNames {
            concepts.append(concept(name, "Foundations", lit: true))   // stage 1 done
        }
        for name in KnowledgePack.stages[1].conceptNames {
            concepts.append(concept(name, "Foundations", lit: false))  // stage 2 open
        }
        let progress = KnowledgePathEngine.stageProgress(concepts: concepts)
        #expect(progress[0].isComplete)
        #expect(!progress[1].isComplete)
        #expect(progress[1].lit == 0)
    }
}
