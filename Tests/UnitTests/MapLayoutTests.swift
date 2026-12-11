import Testing
import Foundation
@testable import TechPulse

/// The full map's layout: islands that use the whole card, in the Pack's
/// order, with no dots stacked against an edge.
@MainActor
@Suite("Full map layout")
struct MapLayoutTests {

    private let card = CGSize(width: 370, height: 560)

    private func concepts(clusters: Int, perCluster: Int) -> [Concept] {
        (0..<clusters).flatMap { c in
            (0..<perCluster).map { Concept(name: "C\(c)-\($0)", category: "Cluster \(c)") }
        }
    }

    @Test("the first frame does not throw the net across the card")
    func firstFrameStaysPut() {
        let sim = GraphSimulation()
        sim.configure(concepts: concepts(clusters: 1, perCluster: 2), links: [],
                      clusterAnchored: true, in: card)
        let before = sim.nodes.map(\.position)
        sim.step(in: card)
        for (old, node) in zip(before, sim.nodes) {
            #expect(hypot(node.position.x - old.x, node.position.y - old.y) <= 6,
                    "one frame moves a dot at most the speed cap")
        }
    }

    @Test("islands spread over the whole card, in the Pack's order, row by row")
    func islandsFillTheCard() {
        let names = (0..<12).map { "Cluster \($0)" }
        let anchors = GraphSimulation.islandAnchors(names, in: card)
        let points = names.compactMap { anchors[$0] }
        #expect(points.count == 12)
        #expect(points.allSatisfy { card.width * 0.08 < $0.x && $0.x < card.width * 0.92 })
        #expect(points.allSatisfy { card.height * 0.06 < $0.y && $0.y < card.height * 0.94 })
        #expect(((points.map(\.y).max() ?? 0) - (points.map(\.y).min() ?? 0)) > card.height * 0.6,
                "the islands use the card's height, not a ring around an empty middle")
        for (a, b) in zip(points, points.dropFirst()) {
            #expect(a.y <= b.y + 0.5, "reading order runs top to bottom")
        }
        for (i, a) in points.enumerated() {
            for b in points[(i + 1)...] {
                #expect(hypot(a.x - b.x, a.y - b.y) > 80, "two islands never share a spot")
            }
        }
    }

    @Test("a hundred dots settle with none pinned against the card's edge")
    func nothingPinnedToTheEdge() {
        let sim = GraphSimulation()
        let all = concepts(clusters: 10, perCluster: 10)
        sim.configure(concepts: all, links: [], clusterAnchored: true,
                      clusterOrder: (0..<10).map { "Cluster \($0)" }, in: card)
        sim.settle(in: card)
        let pinned = sim.nodes.filter {
            $0.position.x <= 24.5 || $0.position.x >= card.width - 24.5
                || $0.position.y <= 24.5 || $0.position.y >= card.height - 24.5
        }
        #expect(pinned.isEmpty, "pinned: \(pinned.map(\.name))")
    }

    @Test("when the card changes size the islands move with their dots")
    func resizeCarriesIslands() {
        let sim = GraphSimulation()
        let tall = CGSize(width: 370, height: 700)
        sim.configure(concepts: concepts(clusters: 4, perCluster: 3), links: [],
                      clusterAnchored: true, in: tall)
        let before = sim.anchors
        sim.step(in: card)
        for (index, old) in before {
            let new = sim.anchors[index]!
            #expect(abs(new.y - old.y * card.height / tall.height) < 0.5)
        }
        #expect(sim.nodes.allSatisfy { $0.position.y < card.height })
    }
}
