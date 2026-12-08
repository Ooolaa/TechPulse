import Foundation
import SwiftData

/// Skill-tree logic over the knowledge pack: what's lit, what's ready to
/// learn next, where the gaps are, and which articles fill them.
@MainActor
enum KnowledgePathEngine {

    /// "Lit" = the user has engaged with it (learning or known), per design 4a.
    static func isLit(_ concept: Concept) -> Bool {
        concept.masteryState != .new
    }

    struct ClusterStats {
        let name: String
        let total: Int
        let lit: Int
        var ratio: Double { total == 0 ? 0 : Double(lit) / Double(total) }
    }

    /// The Pack's Clusters in reading order, counting only what its map draws
    /// (ADR-0015). Concepts outside the map are listed apart, not as extra Clusters.
    static func clusterStats(concepts: [Concept],
                             pack: ActivePack = .inUse) -> [ClusterStats] {
        let grouped = Dictionary(grouping: concepts.filter(pack.maps), by: \.category)
        return pack.clusterOrder.compactMap { name in
            guard let members = grouped[name], !members.isEmpty else { return nil }
            return ClusterStats(name: name, total: members.count,
                                lit: members.filter(isLit).count)
        }
    }

    /// The cluster holding you back: lowest completion among pack clusters.
    static func gapCluster(concepts: [Concept], pack: ActivePack = .inUse) -> String? {
        clusterStats(concepts: concepts, pack: pack)
            .filter { pack.clusterOrder.contains($0.name) && $0.ratio < 1 }
            .min { $0.ratio < $1.ratio }?.name
    }

    /// Frontier = dim concepts whose prerequisites are all lit (design 4b's
    /// dashed "ready to learn" ring). Restricted to knowledge-pack concepts:
    /// stray article-extracted concepts have no dependency structure and would
    /// otherwise all count as "ready", flooding recommendations with noise.
    static func frontier(concepts: [Concept], dependencies: [ConceptDependency],
                         pack: ActivePack = .inUse) -> Set<String> {
        let packNames = Set(pack.conceptNames)
        let litNames = Set(concepts.filter(isLit).map(\.name))
        let prereqsByDependent = Dictionary(grouping: dependencies, by: \.dependent)
        var result = Set<String>()
        for concept in concepts where !isLit(concept) && packNames.contains(concept.name) {
            let prereqs = prereqsByDependent[concept.name]?.map(\.prerequisite) ?? []
            if prereqs.allSatisfy(litNames.contains) {
                result.insert(concept.name)
            }
        }
        return result
    }

    struct Recommendation {
        let concept: Concept
        let litPrerequisites: [String]
        let articles: [Article]
        let followUpGap: String?
    }

    /// "YOUR NEXT DOT" (design 4c): the first frontier concept in learning-path
    /// order, with its lit prerequisites and the cached articles that mention it.
    static func nextDot(concepts: [Concept], dependencies: [ConceptDependency],
                        articles: [Article],
                        pack: ActivePack = .inUse) -> Recommendation? {
        let frontierNames = frontier(concepts: concepts, dependencies: dependencies, pack: pack)
        guard !frontierNames.isEmpty else { return nil }

        // ADR-0004: authored Stages first, then the rest in Dependency order.
        // Alphabetical is gone — it recommended the deepest Concept as readily
        // as the first one.
        let pathOrder = pack.pathOrder(dependencies: dependencies)
        guard let orderedName = pathOrder.first(where: frontierNames.contains),
              let concept = concepts.first(where: { $0.name == orderedName })
        else { return nil }

        let litNames = Set(concepts.filter(isLit).map(\.name))
        let prereqs = dependencies.filter { $0.dependent == concept.name }
            .map(\.prerequisite).filter(litNames.contains)
        let matching = articles.filter { article in
            article.concepts.contains { $0.name == concept.name }
                || article.title.localizedCaseInsensitiveContains(concept.name)
        }
        return Recommendation(concept: concept, litPrerequisites: prereqs,
                              articles: matching.sorted { $0.publishedAt > $1.publishedAt },
                              followUpGap: gapCluster(concepts: concepts, pack: pack))
    }

    struct ReadNext {
        let article: Article
        /// The Frontier Concept it introduces, or nil when it is only more on
        /// what this article covered.
        let teaches: String?
        /// Concepts it shares with the article just read.
        let shared: [String]
    }

    /// One article to read after `current`: the next step on the map. Like the
    /// Next Dot, one recommendation, not a list. In order of preference:
    /// introduces a Frontier Concept and builds on this article; introduces a
    /// Frontier Concept; only shares Concepts with this article. Ties go to
    /// the earlier Stage, then more shared Concepts, then the newer article.
    static func readNext(after current: Article, concepts: [Concept],
                         dependencies: [ConceptDependency], articles: [Article],
                         pack: ActivePack = .inUse) -> ReadNext? {
        let frontierNames = frontier(concepts: concepts, dependencies: dependencies, pack: pack)
        var stageRank: [String: Int] = [:]
        for (i, name) in pack.pathOrder(dependencies: dependencies).enumerated() where stageRank[name] == nil {
            stageRank[name] = i
        }
        let currentNames = Set(current.concepts.map(\.name))

        let candidates: [(next: ReadNext, key: (Int, Int, Int, Int))] = articles.compactMap { article in
            guard !article.isRead, article.guid != current.guid else { return nil }
            let names = article.concepts.map(\.name)
            let shared = names.filter(currentNames.contains)
            let teaches = names.filter(frontierNames.contains)
                .min { stageRank[$0, default: .max] < stageRank[$1, default: .max] }
            guard teaches != nil || !shared.isEmpty else { return nil }
            let key = (teaches == nil ? 1 : 0, shared.isEmpty ? 1 : 0,
                       teaches.flatMap { stageRank[$0] } ?? .max, -shared.count)
            return (ReadNext(article: article, teaches: teaches, shared: shared), key)
        }
        return candidates.min { a, b in
            a.key != b.key ? a.key < b.key : a.next.article.publishedAt > b.next.article.publishedAt
        }?.next
    }

    /// "Fills your gap: X" tag for an article (design 4c): the first frontier
    /// or gap-cluster concept this article touches.
    static func gapTag(for article: Article, frontierNames: Set<String>,
                       gapClusterName: String?) -> String? {
        if let hit = article.concepts.first(where: { frontierNames.contains($0.name) }) {
            return "Fills your gap: \(hit.name)"
        }
        if let gapClusterName,
           let hit = article.concepts.first(where: { $0.category == gapClusterName && $0.masteryState == .new }) {
            return "Fills your gap: \(gapClusterName) → \(hit.name)"
        }
        return nil
    }

    struct StageProgress {
        let title: String
        let subtitle: String
        let total: Int
        let lit: Int
        var isComplete: Bool { lit == total && total > 0 }
    }

    /// Learning path (design 4d): per-stage completion; "you are here" is the
    /// first incomplete stage.
    static func stageProgress(concepts: [Concept],
                              pack: ActivePack = .inUse) -> [StageProgress] {
        let byName = Dictionary(concepts.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        return pack.stages.map { stage in
            let members = stage.concepts.compactMap { byName[$0] }
            return StageProgress(title: stage.title, subtitle: stage.subtitle,
                                 total: stage.concepts.count,
                                 lit: members.filter(isLit).count)
        }
    }

    static func sideQuestProgress(concepts: [Concept],
                                  pack: ActivePack = .inUse) -> (lit: Int, total: Int) {
        let byName = Dictionary(concepts.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let members = pack.sideQuestConcepts.compactMap { byName[$0] }
        return (members.filter(isLit).count, pack.sideQuestConcepts.count)
    }
}
