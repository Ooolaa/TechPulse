import Foundation
import SwiftData

// MARK: - Reading a stored record

extension [String] {
    /// The same names, with any later repeat of one dropped.
    ///
    /// A stored `InstalledPack` is not trusted to name each Concept once. A Pack
    /// installed before `PackValidator` compared names without case could
    /// declare both "RAG" and "rag", which resolve onto a single stored row, and
    /// the record then names that row twice. Such records exist on readers'
    /// devices and are read at every launch, so every path off one has to
    /// tolerate the repeat rather than trust a guarantee it never got.
    var namedOnce: [String] {
        var seen: Set<String> = []
        return filter { seen.insert($0).inserted }
    }
}

// MARK: - The active-Pack seam

/// What the rest of the app reads instead of a compiled-in pack: the Pack
/// currently installed, and the reading order derived from it.
///
/// One load point (`load(context:)`) so later work can run against any Pack
/// rather than only the built-in one.
@MainActor
struct ActivePack {
    let field: String
    let specialtyCluster: String?
    let clusterOrder: [String]
    let stages: [PackFile.PackStage]
    /// Sources the Pack's author suggests, for the app to offer. Subscribing is
    /// the reader's to do — a Source is chosen, not installed.
    let suggestedSources: [PackFile.PackSource]
    /// Names of this Pack's Concepts, in authored order, as they exist in the
    /// store — so every one of them resolves to a Concept that is really there.
    let conceptNames: [String]
    /// The specialty Cluster's Concepts, in authored order — the "side quest"
    /// lane, reported separately from the staged path.
    let sideQuestConcepts: [String]
    /// Where this Pack came from. The reader is told, and launch uses it to
    /// leave a Pack they chose themselves alone.
    let origin: PackOrigin
    /// Concepts that only a retired Pack names. They keep their Mastery, but
    /// this Pack's map does not draw them, even where a Cluster name such as
    /// "Foundations" is shared (ADR-0015).
    let otherPacksConceptNames: Set<String>
    private let memberNames: Set<String>

    init(field: String, specialtyCluster: String?, clusterOrder: [String],
         stages: [PackFile.PackStage], suggestedSources: [PackFile.PackSource],
         conceptNames: [String], sideQuestConcepts: [String],
         origin: PackOrigin, otherPacksConceptNames: Set<String> = []) {
        self.field = field
        self.specialtyCluster = specialtyCluster
        self.clusterOrder = clusterOrder
        self.stages = stages
        self.suggestedSources = suggestedSources
        self.conceptNames = conceptNames
        self.sideQuestConcepts = sideQuestConcepts
        self.origin = origin
        self.memberNames = Set(conceptNames)
        self.otherPacksConceptNames = otherPacksConceptNames.subtracting(conceptNames)
    }

    /// Whether this Pack's map draws a Concept (ADR-0015): one the Pack names,
    /// or one filed under its Clusters that no other installed Pack names,
    /// such as a dot grown from reading. Everything else (a retired Pack's
    /// Concepts, looked-up words, adopted Rising terms, the seeded résumé)
    /// keeps its Mastery and is listed outside the map instead.
    func maps(_ concept: Concept) -> Bool {
        memberNames.contains(concept.name)
            || (clusterOrder.contains(concept.category)
                && !otherPacksConceptNames.contains(concept.name))
    }

    /// Reads a stored record, which is not trusted to name each Concept once —
    /// see `[String].namedOnce`. Normalising here rather than at each reader
    /// keeps one dot from being counted as two everywhere downstream: the
    /// reading order, the library's Concept count, the side-quest total.
    init(record: InstalledPack, otherPacksConceptNames: Set<String> = []) {
        self.init(field: record.field,
                  specialtyCluster: record.specialtyCluster,
                  clusterOrder: record.clusterOrder,
                  stages: record.stages,
                  suggestedSources: record.suggestedSources,
                  conceptNames: record.conceptNames.namedOnce,
                  sideQuestConcepts: record.sideQuestConcepts.namedOnce,
                  origin: record.packOrigin,
                  otherPacksConceptNames: otherPacksConceptNames)
    }

    /// The order Concepts should be met in — what reduces a Frontier holding
    /// several ready Concepts to the single Next Dot.
    ///
    /// ADR-0004: authored Stages first, then whatever they leave out in
    /// Dependency order. Alphabetical is not a fallback; a Pack with no Stages
    /// still gets an order that means something.
    func pathOrder(dependencies: [ConceptDependency]) -> [String] {
        let members = Set(conceptNames)
        var order: [String] = []
        var placed: Set<String> = []

        for name in stages.flatMap(\.concepts) where members.contains(name) {
            if placed.insert(name).inserted { order.append(name) }
        }
        for name in topologicalOrder(dependencies: dependencies) where !placed.contains(name) {
            placed.insert(name)
            order.append(name)
        }
        return order
    }

    /// Kahn's algorithm over the Pack's Concepts: a Concept never appears
    /// before one it depends on. Ties break by the Pack's authored order, so
    /// the result is stable rather than arbitrary.
    ///
    /// Both indexes keep the first mention of a name and let any repeat
    /// collapse, rather than trapping on it. `init(record:)` already drops
    /// repeats, so nothing loaded from the store arrives here with one; this is
    /// the guard for an `ActivePack` built directly, and for the cost of being
    /// wrong — it runs behind the next-dot banner on every launch, where a trap
    /// is not a failed ordering but an app that cannot be opened again.
    private func topologicalOrder(dependencies: [ConceptDependency]) -> [String] {
        let members = Set(conceptNames)
        let rank = Dictionary(conceptNames.enumerated().map { ($1, $0) },
                              uniquingKeysWith: { first, _ in first })
        let edges = dependencies.filter {
            members.contains($0.prerequisite) && members.contains($0.dependent)
        }

        var remaining = Dictionary(conceptNames.map { ($0, 0) },
                                   uniquingKeysWith: { first, _ in first })
        var dependents: [String: [String]] = [:]
        for edge in edges {
            remaining[edge.dependent, default: 0] += 1
            dependents[edge.prerequisite, default: []].append(edge.dependent)
        }

        var ready = remaining.filter { $0.value == 0 }.map(\.key)
            .sorted { (rank[$0] ?? 0) < (rank[$1] ?? 0) }
        var order: [String] = []
        while !ready.isEmpty {
            let name = ready.removeFirst()
            order.append(name)
            for dependent in dependents[name] ?? [] {
                remaining[dependent]? -= 1
                if remaining[dependent] == 0 {
                    ready.append(dependent)
                    ready.sort { (rank[$0] ?? 0) < (rank[$1] ?? 0) }
                }
            }
        }
        // A cycle would strand Concepts here, but PackValidator rejects those
        // before install; append any stragglers rather than silently dropping.
        return order + conceptNames.filter { !order.contains($0) }
    }
}
