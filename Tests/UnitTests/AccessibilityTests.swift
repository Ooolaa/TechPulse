import Testing
import Foundation
import SwiftUI
@testable import TechPulse

/// The three accessibility guarantees, tested where they can be tested without
/// a screen: what a design point size becomes at the reader's setting, that a
/// map asked to hold still is actually finished moving, and that the Canvas
/// hands VoiceOver every dot it drew.
///
/// The journeys screenshot what these look like; these say what they are doing.
@MainActor
@Suite("Accessibility")
struct AccessibilityTests {

    // MARK: - Dynamic Type

    @Test("the default setting gives the design's own number back")
    func defaultSizeIsUnchanged() {
        // The whole point of scaling the design's point sizes rather than
        // rewriting them onto .body/.caption: at the default setting every
        // screen keeps the proportions design/ was drawn with. If this fails by
        // any margin worth seeing, the accessibility pass has quietly restyled
        // the app.
        //
        // Not an equality check, because UIFontMetrics quantizes to a ⅓-point
        // grid: the whole-number sizes come back untouched, and the half-point
        // ones (11.5, 13.5) round up by exactly 1/6pt to land on it. That is
        // Apple's arithmetic, it is well under a quarter of a point, and
        // reimplementing the scale by hand to dodge it would trade an invisible
        // rounding for a curve that is no longer the system's.
        for design in [CGFloat(11.5), 13.5, 15, 23] {
            let scaled = ScaledType.size(design, at: .large)
            #expect(abs(scaled - design) < 0.25,
                    "\(design)pt became \(scaled)pt at the default setting")
        }
    }

    @Test("a larger setting returns a larger size, at every step")
    func sizeGrowsMonotonically() {
        let steps: [DynamicTypeSize] = [
            .xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge,
            .accessibility1, .accessibility2, .accessibility3,
            .accessibility4, .accessibility5,
        ]
        let sizes = steps.map { ScaledType.size(15, at: $0) }
        for (smaller, larger) in zip(sizes, sizes.dropFirst()) {
            #expect(larger > smaller,
                    "type stopped growing: \(smaller) → \(larger)")
        }
    }

    @Test("the accessibility sizes actually move body text, not just nudge it")
    func accessibilitySizesAreSubstantial() {
        // A reader on AX5 has asked for roughly three times the default. The
        // exact multiplier is Apple's curve and not ours to assert, but a
        // "supported" Dynamic Type that delivered 16pt to that reader would
        // pass a monotonicity test and fail the reader, so pin a floor.
        let base = ScaledType.size(15, at: .large)
        let biggest = ScaledType.size(15, at: .accessibility5)
        #expect(biggest > base * 2)
    }

    @Test("display type rides a flatter curve than body")
    func headlinesScaleMoreGentlyThanBody() {
        // Title and body scaled on the same curve means the 23pt title eats the
        // screen before the paragraph under it has grown usefully. UIFontMetrics
        // gives the large text styles a flatter curve; this checks the app is
        // actually asking for it rather than passing .body everywhere.
        let bodyGrowth = ScaledType.size(23, relativeTo: .body, at: .accessibility5)
            / ScaledType.size(23, relativeTo: .body, at: .large)
        let titleGrowth = ScaledType.size(23, relativeTo: .title2, at: .accessibility5)
            / ScaledType.size(23, relativeTo: .title2, at: .large)
        #expect(titleGrowth < bodyGrowth)
    }

    @Test("every Dynamic Type size maps to its own content size category")
    func everyTypeSizeMapsDistinctly() {
        // The mapping is written out by hand because no public bridge exists.
        // A copy-paste slip in it would silently pin two adjacent settings to
        // the same size, which monotonicity above would then catch as a
        // failure somewhere unrelated — catch it here instead, where it reads.
        let all: [DynamicTypeSize] = [
            .xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge,
            .accessibility1, .accessibility2, .accessibility3,
            .accessibility4, .accessibility5,
        ]
        let categories = all.map(\.contentSizeCategory)
        #expect(Set(categories).count == all.count)
    }

    // MARK: - Reduce Motion

    private let size = CGSize(width: 390, height: 600)

    /// `mastery` drives `Node.radius` (6 + level × 10), which is what the label
    /// pass thresholds on — so a test about label culling has to set it.
    private func concepts(_ count: Int, mastery: (Int) -> Double = { _ in 0.1 }) -> [Concept] {
        (0..<count).map {
            let concept = Concept(name: "C\($0)", category: "Foundations", definition: "d")
            concept.masteryLevel = mastery($0)
            return concept
        }
    }

    @Test("a settled map is finished moving, so the first frame is the last one")
    func settleLeavesTheNetAtRest() {
        // Reduce Motion renders the map once, without a TimelineView to advance
        // it. That is only honest if settle() has run the simulation all the way
        // out: freezing frame 1 of a force layout shows the reader a random
        // scatter, which is worse than the animation it replaced.
        let sim = GraphSimulation()
        sim.configure(concepts: concepts(12), links: [], semanticLinks: [],
                      dependencies: [], clusterAnchored: true, in: size)
        sim.settle(in: size)

        let before = sim.nodes.map(\.position)
        sim.step(in: size)
        let after = sim.nodes.map(\.position)

        let moved = zip(before, after).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
        #expect(moved == 0, "a settled net still moved by \(moved)")
    }

    @Test("settling spreads the dots out rather than leaving them stacked")
    func settleActuallyLaysOut() {
        // Guards the degenerate pass: a settle() that returned immediately
        // would also satisfy "finished moving".
        let sim = GraphSimulation()
        sim.configure(concepts: concepts(10), links: [], semanticLinks: [],
                      dependencies: [], clusterAnchored: false, in: size)
        sim.settle(in: size)

        var closest = CGFloat.infinity
        for i in sim.nodes.indices {
            for j in sim.nodes.indices where j > i {
                closest = min(closest, hypot(sim.nodes[i].position.x - sim.nodes[j].position.x,
                                             sim.nodes[i].position.y - sim.nodes[j].position.y))
            }
        }
        // Repulsion is 1400/d², so unconnected dots should end up well clear of
        // each other's radius (6…16pt) rather than piled at the anchor.
        #expect(closest > 20, "dots settled \(closest)pt apart")
    }

    // MARK: - VoiceOver

    @Test("a dot says its name and its mastery state")
    func labelCarriesNameAndState() {
        let label = GraphAccessibility.label(name: "RAG", state: .learning,
                                             isFrontier: false, isRecent: false)
        #expect(label.contains("RAG"))
        #expect(label.lowercased().contains("learning"))
    }

    @Test("the dashed ring and the pulse are said, not only drawn")
    func visualCuesAreSpoken() {
        // Frontier is a dashed ring and recency is a pulsing ripple. Both carry
        // information, and both are invisible to a reader using VoiceOver — and
        // to a reader with Reduce Motion on, who loses the pulse's animation.
        // So the label has to carry them.
        let frontier = GraphAccessibility.label(name: "Quantization", state: .new,
                                                isFrontier: true, isRecent: false)
        #expect(frontier.lowercased().contains("ready to learn"))

        let recent = GraphAccessibility.label(name: "Quantization", state: .new,
                                              isFrontier: false, isRecent: true)
        #expect(recent.lowercased().contains("new today"))
    }

    @Test("VoiceOver is offered every dot, including the ones the map could not label")
    func everyNodeIsReachable() {
        // The visual label pass is collision-culled: at overview zoom most dots
        // are drawn with no text next to them. That is a legitimate answer to
        // crowding on a screen and a wrong answer for VoiceOver, where there is
        // no crowding to resolve. This is the test that keeps the two apart.
        let sim = GraphSimulation()
        // Half the dots big enough to clear the label pass's radius > 9
        // threshold, half below it, so the cull being tested is a real one.
        let all = concepts(40) { $0 < 20 ? 0.8 : 0.1 }
        sim.configure(concepts: all, links: [], semanticLinks: [],
                      dependencies: [], clusterAnchored: true, in: size)
        sim.settle(in: size)

        let drawn = sim.labelPriority(frontier: []).filter { sim.nodes[$0].radius > 9 }
        #expect(!drawn.isEmpty && drawn.count < all.count,
                "test is not exercising culling: \(drawn.count) of \(all.count) labelled")

        let spoken = GraphAccessibility.elements(nodes: sim.nodes, frontier: [], recent: [])
        #expect(spoken.count == all.count)
        #expect(Set(spoken.map(\.name)) == Set(all.map(\.name)))
    }

    @Test("the map summarises itself before the reader walks 40 dots")
    func summaryCountsTheStates() {
        // Landing on a bare list of 40 concepts tells a VoiceOver reader nothing
        // about shape. The container's value is the overview the sighted reader
        // gets for free from the colours.
        let sim = GraphSimulation()
        sim.configure(concepts: concepts(6), links: [], semanticLinks: [],
                      dependencies: [], clusterAnchored: false, in: size)

        let summary = GraphAccessibility.summary(nodes: sim.nodes)
        #expect(summary.contains("6"))
    }

    @Test("walking order follows the islands, so a cluster is heard as a cluster")
    func elementsAreGroupedByCluster() {
        // The issue's acceptance is that VoiceOver can walk *a cluster*. Nodes
        // come out of configure() in the order the Concepts arrived, which
        // interleaves clusters; the a11y order has to regroup them or the
        // reader hears the archipelago shuffled.
        let mixed = [
            Concept(name: "A1", category: "Alpha", definition: "d"),
            Concept(name: "B1", category: "Beta", definition: "d"),
            Concept(name: "A2", category: "Alpha", definition: "d"),
            Concept(name: "B2", category: "Beta", definition: "d"),
        ]
        let sim = GraphSimulation()
        sim.configure(concepts: mixed, links: [], semanticLinks: [],
                      dependencies: [], clusterAnchored: true, in: size)

        let order = GraphAccessibility.elements(nodes: sim.nodes, frontier: [], recent: [],
                                                clusterOf: { name in
                                                    mixed.first { $0.name == name }?.category ?? ""
                                                }).map(\.name)

        let alphaPositions = order.enumerated().filter { $0.element.hasPrefix("A") }.map(\.offset)
        let betaPositions = order.enumerated().filter { $0.element.hasPrefix("B") }.map(\.offset)
        // Each cluster occupies a contiguous run.
        #expect(alphaPositions.max()! < betaPositions.min()!
                || betaPositions.max()! < alphaPositions.min()!)
    }
}
