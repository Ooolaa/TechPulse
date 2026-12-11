import SwiftUI

/// Force simulation state. Deliberately a plain class (not @Observable):
/// TimelineView drives redraw every frame and the Canvas reads/advances the
/// simulation directly, so observation would only cause update loops.
final class GraphSimulation {
    struct Node {
        let name: String
        var position: CGPoint
        var velocity = CGVector(dx: 0, dy: 0)
        var radius: CGFloat = 5
        var state: Concept.MasteryState = .new
    }
    /// One connection between two dots. The kind says what is being claimed;
    /// the strength says how strongly, and drives the layout as well as the
    /// line — ADR-0002's complaint was that weight drove neither.
    struct Edge {
        let a: Int
        let b: Int
        let kind: Kind
        let strength: Double      // 0...1

        enum Kind {
            /// Authored: learn A before B. Drawn with an arrowhead.
            case dependency
            /// Derived from what the Concepts mean. Drawn dashed.
            case semantic
            /// Observed: you met these in the same reading. Drawn plain.
            case coread
        }

        var directed: Bool { kind == .dependency }

        /// Co-read spans the widest range: it is the one that goes on growing
        /// as you read, and the old rendering saturated it at weight ≈ 4.4.
        var width: CGFloat {
            switch kind {
            case .dependency: 1.4
            case .semantic: 0.7 + 1.1 * CGFloat(strength)
            case .coread: 0.9 + 2.6 * CGFloat(strength)
            }
        }

        /// How far apart the spring wants the two dots. Strongly connected
        /// Concepts settle closer together, so proximity on the map means
        /// something on its own — you can read the grouping without tracing
        /// individual lines.
        var restLength: CGFloat {
            switch kind {
            case .dependency: 78            // authored; strength says nothing
            case .semantic, .coread: 116 - 56 * CGFloat(strength)
            }
        }

        /// How hard it pulls. Kept within the old constant's ballpark at the
        /// top end so damping still settles the net rather than ringing.
        var stiffness: CGFloat {
            switch kind {
            case .dependency: 0.02
            case .semantic: 0.012 + 0.016 * CGFloat(strength)
            case .coread: 0.014 + 0.026 * CGFloat(strength)
            }
        }
    }

    private(set) var nodes: [Node] = []
    private(set) var edges: [Edge] = []
    /// Cluster-island mode: each node is pulled toward its cluster's anchor
    /// instead of the global center; labels name the islands.
    private(set) var anchors: [Int: CGPoint] = [:]
    private(set) var clusterLabels: [(name: String, position: CGPoint)] = []
    private var settledFrames = 0
    private var framesSinceConfigure = 0
    private var lastSize: CGSize = .zero

    // Label draw order is stable between configures / frontier changes, so cache
    // it instead of re-sorting every node on every 30fps frame.
    private var priorityCache: [Int] = []
    private var priorityCacheFrontier: Set<String> = []

    /// Measured label sizes, keyed by Concept name, at `labelReferenceSize`.
    ///
    /// `GraphicsContext.resolve` is the only honest way to size proportional
    /// text, and running it for every candidate on every one of 30 frames a
    /// second is not affordable at the full map's 141 dots. Glyph advances
    /// scale linearly with point size, so a single measurement answers every
    /// zoom level: the caller divides by the same `s` it divides the font by.
    ///
    /// Not cleared on `configure`. The mapping is name → size and nothing about
    /// a re-layout changes it, so surviving a Pack switch is the point; it is
    /// bounded by the number of distinct Concept names the session has drawn.
    private var labelMetrics: [Key: CGSize] = [:]

    /// The point size label widths are measured at. The label pass draws at
    /// `labelReferenceSize / s` and divides the measurement by the same `s`.
    static let labelReferenceSize: CGFloat = 11

    /// Where each island's name goes: clear of that island's own dots.
    ///
    /// The name used to be pinned 58pt above the cluster's anchor — but the
    /// anchor is the middle of the dot cloud, not the top of it, so on any
    /// island more than a couple of rows deep the name was drawn *inside* the
    /// island and its own dots sat on the letters. Measuring the cloud and
    /// going above it puts the name above the thing it names.
    ///
    /// The 58pt drop stays as the floor, so a sparse island's name does not
    /// drift down into it.
    func clusterHeadings() -> [(name: String, position: CGPoint)] {
        clusterLabels.map { label in
            var top = label.position.y - 58
            for (index, anchor) in anchors where anchor == label.position {
                top = min(top, nodes[index].position.y - nodes[index].radius - 20)
            }
            return (label.name, CGPoint(x: label.position.x, y: top))
        }
    }

    /// Dot labels and island names are drawn in different weights, so they are
    /// measured and cached separately — one name can be both.
    enum LabelKind: Hashable { case dot, island }

    func labelSize(for name: String, kind: LabelKind = .dot,
                   measuring: (String) -> CGSize) -> CGSize {
        if let known = labelMetrics[Key(name: name, kind: kind)] { return known }
        let measured = measuring(name)
        labelMetrics[Key(name: name, kind: kind)] = measured
        return measured
    }

    private struct Key: Hashable {
        let name: String
        let kind: LabelKind
    }

    func configure(concepts: [Concept], links: [ConceptLink],
                   semanticLinks: [SemanticLink] = [],
                   dependencies: [ConceptDependency] = [],
                   clusterAnchored: Bool = false, clusterOrder: [String] = [],
                   in size: CGSize) {
        // Keep positions of existing nodes so re-configuration doesn't scatter the net.
        let existing = Dictionary(nodes.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let center = CGPoint(x: size.width / 2, y: size.height / 2)

        // Cluster islands, one per category, in the Pack's order where it has
        // one. A grid, not the ellipse it used to be: a dozen islands on a ring
        // crowd the card's edges and leave its middle empty.
        var anchorByCategory: [String: CGPoint] = [:]
        if clusterAnchored {
            let present = Set(concepts.map(\.category))
            let ordered = clusterOrder.filter(present.contains)
            let categories = ordered + present.subtracting(ordered).sorted()
            anchorByCategory = Self.islandAnchors(categories, in: size)
            clusterLabels = anchorByCategory.map { ($0.key, $0.value) }
        } else {
            clusterLabels = []
        }

        nodes = concepts.map { concept in
            let home = anchorByCategory[concept.category] ?? center
            var node = existing[concept.name] ?? Node(
                name: concept.name,
                position: CGPoint(x: home.x + .random(in: -60...60),
                                  y: home.y + .random(in: -60...60))
            )
            node.radius = 6 + concept.masteryLevel * 10
            node.state = concept.masteryState
            return node
        }
        anchors = clusterAnchored
            ? Dictionary(uniqueKeysWithValues: nodes.enumerated().compactMap { index, node in
                concepts.first { $0.name == node.name }
                    .flatMap { anchorByCategory[$0.category] }
                    .map { (index, $0) }
            })
            : [:]
        let index = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($0.element.name, $0.offset) })

        // One line per pair, whichever kind makes the strongest claim about it.
        // Two lines between the same two dots would land exactly on top of each
        // other and read as one thicker line, not as two separate facts — so
        // the kinds are offered weakest-claim first and the last one wins:
        // what someone asserted beats what you did, which beats what the words
        // resemble.
        var byPair: [String: Edge] = [:]
        func pairKey(_ a: Int, _ b: Int) -> String { a < b ? "\(a)|\(b)" : "\(b)|\(a)" }

        for link in semanticLinks {
            guard let a = index[link.conceptA], let b = index[link.conceptB], a != b else { continue }
            byPair[pairKey(a, b)] = Edge(a: a, b: b, kind: .semantic, strength: link.strength)
        }
        for link in links {
            guard let a = index[link.conceptA], let b = index[link.conceptB], a != b else { continue }
            byPair[pairKey(a, b)] = Edge(a: a, b: b, kind: .coread, strength: link.strength)
        }
        for dependency in dependencies {
            guard let a = index[dependency.prerequisite], let b = index[dependency.dependent],
                  a != b else { continue }
            byPair[pairKey(a, b)] = Edge(a: a, b: b, kind: .dependency, strength: 1)
        }
        // Sorted: a dictionary has no order, and the draw order decides which
        // line lands on top of which.
        edges = byPair.values.sorted { ($0.a, $0.b) < ($1.a, $1.b) }
        settledFrames = 0
        framesSinceConfigure = 0
        // The size this layout was made for. Left at zero, the first `step`
        // took the card as having grown from nothing and moved every dot by
        // half the card — down and right, where the edge clamp stacked them.
        lastSize = size
        priorityCache = []      // node set / radii changed — rebuild draw order
    }

    /// Island centres on a grid shaped to the card, filled row by row in the
    /// order given, so the map reads top-left to bottom-right in Pack order.
    /// A short last row is centred.
    static func islandAnchors(_ clusters: [String], in size: CGSize) -> [String: CGPoint] {
        guard !clusters.isEmpty, size.width > 0, size.height > 0 else { return [:] }
        // Inset, so an outer island's dots and the name above them have room
        // before the edge.
        let area = CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.04, dy: size.height * 0.05)
        let n = clusters.count
        let cols = max(1, min(n, Int((Double(n) * area.width / area.height).squareRoot().rounded(.up))))
        let rows = Int((Double(n) / Double(cols)).rounded(.up))
        let cellW = area.width / CGFloat(cols), cellH = area.height / CGFloat(rows)
        var result: [String: CGPoint] = [:]
        for (i, name) in clusters.enumerated() {
            let row = i / cols, col = i % cols
            let inRow = min(cols, n - row * cols)
            let indent = CGFloat(cols - inRow) * cellW / 2
            result[name] = CGPoint(x: area.minX + indent + (CGFloat(col) + 0.5) * cellW,
                                   y: area.minY + (CGFloat(row) + 0.5) * cellH)
        }
        return result
    }

    /// Nodes in label-draw priority (frontier first, then biggest mastery),
    /// cached so a settled graph doesn't re-sort every frame.
    func labelPriority(frontier: Set<String>) -> [Int] {
        if !priorityCache.isEmpty, priorityCacheFrontier == frontier {
            return priorityCache
        }
        priorityCacheFrontier = frontier
        priorityCache = nodes.indices.sorted { a, b in
            let fa = frontier.contains(nodes[a].name)
            let fb = frontier.contains(nodes[b].name)
            if fa != fb { return fa }
            return nodes[a].radius > nodes[b].radius
        }
        return priorityCache
    }

    /// Run the simulation out to where it was going, in one call.
    ///
    /// For Reduce Motion (#66), which draws the map once instead of advancing
    /// it every frame. Freezing frame 1 of a force layout is not "the map,
    /// still" — it is the random scatter `configure` seeds, which is worse than
    /// the animation it replaces. So the frame that gets drawn has to be the
    /// last one, not the first.
    ///
    /// The bound sits just past `step`'s own hard cap of 240 frames, so this
    /// settles exactly as far as an animated map would have and no further.
    /// The early exit is not an optimisation to rely on: `step` damps
    /// asymptotically and only stops moving once it has counted 30 quiet frames
    /// and made itself a no-op, so in practice this runs the full cap. That
    /// cost is why the caller runs it outside the render pass.
    func settle(in size: CGSize) {
        for _ in 0..<260 {
            let before = nodes.map(\.position)
            step(in: size)
            if zip(before, nodes).allSatisfy({ $0 == $1.position }) { return }
        }
    }

    /// One physics tick: node repulsion + spring attraction on edges +
    /// centering force, with damping. Goes idle once motion dies down.
    func step(in size: CGSize) {
        // The view may configure before the canvas reaches its final size.
        // Scale the net to the new size — dots, island centres and names
        // together, so the islands are still where their dots are pulled.
        if lastSize.width > 0, lastSize.height > 0,
           abs(size.width - lastSize.width) > 1 || abs(size.height - lastSize.height) > 1 {
            let sx = size.width / lastSize.width, sy = size.height / lastSize.height
            func scaled(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * sx, y: p.y * sy) }
            for i in nodes.indices { nodes[i].position = scaled(nodes[i].position) }
            anchors = anchors.mapValues(scaled)
            clusterLabels = clusterLabels.map { ($0.name, scaled($0.position)) }
            lastSize = size
            settledFrames = 0
            framesSinceConfigure = 0
        }
        // Stop once the net settles (motion died down) OR after a hard cap: a
        // force-directed layout is visually done within ~3s, but residual
        // sub-pixel jitter can keep maxSpeed above the settle threshold forever,
        // pinning the O(n²) loop at 30fps. The cap guarantees it goes idle.
        framesSinceConfigure += 1
        guard nodes.count > 1, settledFrames < 30, framesSinceConfigure < 240 else { return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        var forces = [CGVector](repeating: .init(dx: 0, dy: 0), count: nodes.count)

        for i in nodes.indices {
            // Pull toward the cluster island when anchored, else the center.
            let home = anchors[i] ?? center
            let pull: CGFloat = anchors[i] != nil ? 0.05 : 0.015
            forces[i].dx += (home.x - nodes[i].position.x) * pull
            forces[i].dy += (home.y - nodes[i].position.y) * pull
            // A soft wall inside the hard clamp: dots near the edge are eased
            // back in rather than left pressed against it in a row.
            let wall: CGFloat = 40
            let p = nodes[i].position
            if p.x < wall { forces[i].dx += (wall - p.x) * 0.6 }
            if p.x > size.width - wall { forces[i].dx -= (p.x - size.width + wall) * 0.6 }
            if p.y < wall { forces[i].dy += (wall - p.y) * 0.6 }
            if p.y > size.height - wall { forces[i].dy -= (p.y - size.height + wall) * 0.6 }
            for j in nodes.indices where j > i {
                var dx = nodes[i].position.x - nodes[j].position.x
                var dy = nodes[i].position.y - nodes[j].position.y
                var d2 = dx * dx + dy * dy
                if d2 < 1 { dx = .random(in: -1...1); dy = .random(in: -1...1); d2 = dx * dx + dy * dy }
                let distance = sqrt(d2)
                let repulsion = 1400 / d2
                forces[i].dx += dx / distance * repulsion
                forces[i].dy += dy / distance * repulsion
                forces[j].dx -= dx / distance * repulsion
                forces[j].dy -= dy / distance * repulsion
            }
        }
        for edge in edges {
            let dx = nodes[edge.b].position.x - nodes[edge.a].position.x
            let dy = nodes[edge.b].position.y - nodes[edge.a].position.y
            let distance = max(1, sqrt(dx * dx + dy * dy))
            // Strength sets both how close the spring wants them and how
            // insistently it pulls, so layout distance carries the information
            // rather than line width carrying all of it.
            let attraction = (distance - edge.restLength) * edge.stiffness
            forces[edge.a].dx += dx / distance * attraction
            forces[edge.a].dy += dy / distance * attraction
            forces[edge.b].dx -= dx / distance * attraction
            forces[edge.b].dy -= dy / distance * attraction
        }

        var maxSpeed: CGFloat = 0
        for i in nodes.indices {
            var v = CGVector(dx: (nodes[i].velocity.dx + forces[i].dx) * 0.82,
                             dy: (nodes[i].velocity.dy + forces[i].dy) * 0.82)
            let speed = sqrt(v.dx * v.dx + v.dy * v.dy)
            if speed > 6 { v.dx *= 6 / speed; v.dy *= 6 / speed }
            nodes[i].velocity = v
            nodes[i].position.x = min(max(nodes[i].position.x + v.dx, 24), size.width - 24)
            nodes[i].position.y = min(max(nodes[i].position.y + v.dy, 24), size.height - 24)
            maxSpeed = max(maxSpeed, speed)
        }
        settledFrames = maxSpeed < 0.05 ? settledFrames + 1 : 0
    }

    func node(at point: CGPoint, zoom: CGFloat = 1) -> Node? {
        let s = max(1, zoom)
        return nodes.min { a, b in
            hypot(a.position.x - point.x, a.position.y - point.y) <
            hypot(b.position.x - point.x, b.position.y - point.y)
        }.flatMap { nearest in
            // Displayed radius shrinks with semantic zoom; so must the hit area,
            // or high zoom grabs neighbors.
            hypot(nearest.position.x - point.x, nearest.position.y - point.y)
                <= nearest.radius / s + 14 / s
                ? nearest : nil
        }
    }
}

/// The knowledge net (mockup 1c): concepts as dots, co-occurrence as edges.
/// Node size = mastery, color = state; pinch to zoom, drag to pan, tap a dot
/// for the concept sheet.
/// Where a dot's name goes, and whether it goes anywhere at all (#78).
///
/// Pulled out of the draw pass so the geometry can be tested: the failure it
/// exists to prevent — a label running off the card and being cut mid-glyph, so
/// that *Benchmark* reads as *Benchmarl* — is invisible to every test that does
/// not render, and was invisible to the eight journeys too, because whether a
/// given name is clipped depends on where the force layout happened to throw it.
enum GraphLabelLayout {
    /// Screen space expressed in the simulation's coordinates.
    ///
    /// The Canvas is translated and scaled before anything is drawn, so a node
    /// position cannot be compared against `size` directly. `margin` is in
    /// screen points; the caller divides it by the same `s` the labels use.
    static func visibleRegion(size: CGSize, scale: CGFloat,
                              offset: CGSize, margin: CGFloat) -> CGRect {
        let originX = offset.width + (size.width / 2) * (1 - scale)
        let originY = offset.height + (size.height / 2) * (1 - scale)
        return CGRect(x: -originX / scale, y: -originY / scale,
                      width: size.width / scale, height: size.height / scale)
            .insetBy(dx: margin, dy: margin)
    }

    /// Lift island names off each other.
    ///
    /// Placing each name above its own cluster's dots solved one problem and
    /// caused another: the cluster anchors sit on an ellipse, so two islands a
    /// few degrees apart get names at nearly the same height, and
    /// DATA SCIENCE landed exactly on DEV TOOLS. Neither was readable, and
    /// DATA SCIENCE had been fine before.
    ///
    /// This is not the cluster-separation question — two names a few degrees
    /// apart on an ellipse collide at *any* separation — it is the same
    /// collision pass the dot labels already run, which the headings were
    /// simply never given.
    ///
    /// Lowest first, and a collision pushes the higher name further up, into
    /// the empty space above the map rather than back down into the dots it
    /// was just lifted clear of.
    static func separate(_ rects: [CGRect], gap: CGFloat, within visible: CGRect) -> [CGRect] {
        let order = rects.indices.sorted { rects[$0].midY > rects[$1].midY }
        var resolved = rects
        var placed: [CGRect] = []

        for index in order {
            var rect = resolved[index]
            // Bounded: with a handful of islands this settles in one or two
            // passes, and a cap means a pathological layout cannot spin here
            // on a frame the reader is waiting for.
            for _ in 0..<8 {
                guard let hit = placed.first(where: { $0.intersects(rect) }) else { break }
                rect.origin.y = hit.minY - rect.height - gap
            }
            rect.origin.y = max(rect.origin.y, visible.minY)
            resolved[index] = rect
            placed.append(rect)
        }
        return resolved
    }

    /// The rect a label occupies under its dot, or nil if it cannot be placed
    /// inside `visible` at all — a name wider than the card, or a dot that is
    /// off screen, in which case there is nothing to caption.
    static func place(under position: CGPoint, radius: CGFloat,
                      labelSize: CGSize, in visible: CGRect, gap: CGFloat) -> CGRect? {
        guard visible.contains(position) else { return nil }
        guard labelSize.width <= visible.width, labelSize.height <= visible.height else { return nil }

        var rect = CGRect(x: position.x - labelSize.width / 2,
                          y: position.y + radius + gap,
                          width: labelSize.width, height: labelSize.height)
        // Slide back inside rather than run off. A few points of offset keeps
        // the label plainly under its own dot.
        rect.origin.x = min(max(rect.minX, visible.minX), visible.maxX - labelSize.width)
        rect.origin.y = min(rect.minY, visible.maxY - labelSize.height)
        return visible.contains(rect) ? rect : nil
    }
}

/// What the map says to a reader who cannot see it (#65).
///
/// The Canvas draws pixels, and a Canvas is a single opaque element to
/// VoiceOver — the knowledge map, which is the thing this app is *for*, has
/// been silent since it was built. These are the strings it says instead, kept
/// out of the view so they can be tested without a screen.
///
/// The governing rule: **anything the map communicates by drawing it has to be
/// said here.** Colour carries mastery, a dashed ring carries the frontier, a
/// pulsing ripple carries recency. A label that named only the Concept would
/// hand a VoiceOver reader a list of words and keep the map's actual content
/// for people who can see it.
enum GraphAccessibility {
    /// One dot, split the way VoiceOver expects to meet it.
    ///
    /// `name` is the label and `state` is the value, rather than one joined
    /// string, because that is what lets a reader skim: the rotor and typing
    /// search match on the label, so searching "RAG" finds the dot instead of
    /// having to match inside "RAG, learning, ready to learn".
    struct Element: Identifiable {
        let name: String
        let state: String
        var id: String { name }

        /// Both halves, for callers that want one string — the tests, and any
        /// surface without a separate value slot.
        var label: String { "\(name), \(state)" }
    }

    private static func stateWord(_ state: Concept.MasteryState) -> String {
        switch state {
        case .new: "not started"
        case .learning: "learning"
        case .known: "known"
        }
    }

    /// Everything the dot's appearance says, minus its name: the value half.
    static func value(state: Concept.MasteryState,
                      isFrontier: Bool, isRecent: Bool) -> String {
        var parts = [stateWord(state)]
        if isFrontier { parts.append("ready to learn") }
        // The ripple is the one cue that a reader with Reduce Motion on also
        // loses, so this carries it for two audiences, not one.
        if isRecent { parts.append("new today") }
        return parts.joined(separator: ", ")
    }

    static func label(name: String, state: Concept.MasteryState,
                      isFrontier: Bool, isRecent: Bool) -> String {
        "\(name), \(value(state: state, isFrontier: isFrontier, isRecent: isRecent))"
    }

    /// The overview a sighted reader gets from the colours at a glance, said
    /// once on the container — so landing on the map does not mean walking
    /// seventy dots to find out what shape it is in.
    static func summary(nodes: [GraphSimulation.Node]) -> String {
        let known = nodes.filter { $0.state == .known }.count
        let learning = nodes.filter { $0.state == .learning }.count
        let new = nodes.count - known - learning
        return "\(nodes.count) concepts: \(known) known, \(learning) learning, \(new) not started"
    }

    /// Every dot, in reading order — grouped so a cluster is heard as a cluster.
    ///
    /// Two things this deliberately does *not* inherit from the drawing code.
    /// It does not cull: the visual label pass drops labels that would collide,
    /// which answers crowding on a screen and answers nothing here, so a culled
    /// dot would simply cease to exist for a VoiceOver reader. And it does not
    /// order by position: the layout is a physics result, so walking it
    /// spatially means walking it in an order that changes between launches.
    static func elements(nodes: [GraphSimulation.Node],
                         frontier: Set<String>,
                         recent: Set<String>,
                         clusterOf: (String) -> String = { _ in "" }) -> [Element] {
        var order: [String] = []
        var grouped: [String: [GraphSimulation.Node]] = [:]
        for node in nodes {
            let cluster = clusterOf(node.name)
            if grouped[cluster] == nil { order.append(cluster) }
            grouped[cluster, default: []].append(node)
        }
        return order.flatMap { cluster in
            (grouped[cluster] ?? []).map { node in
                Element(name: node.name,
                        state: value(state: node.state,
                                     isFrontier: frontier.contains(node.name),
                                     isRecent: recent.contains(node.name)))
            }
        }
    }

    /// One island, and the unit a VoiceOver reader actually navigates by.
    struct Island: Identifiable {
        let name: String
        let summary: String
        let elements: [Element]
        var id: String { name }

        /// What the container says before you decide whether to enter it.
        var label: String { "\(name), \(summary)" }
    }

    /// The map as a two-level tree, which is the only shape that scales.
    ///
    /// The first version of this handed VoiceOver one flat list of every dot.
    /// Every label on it was correct and the whole thing was unusable: 89
    /// swipes to cross a map a sighted reader takes in at a glance, with no way
    /// to skip an area you do not care about. Correct labels on the wrong
    /// structure is still the wrong answer, and it took a person with the
    /// screen curtain on to say so — the unit tests all passed, because they
    /// tested whether every dot was reachable rather than whether reaching it
    /// was bearable.
    ///
    /// Islands are the level the app itself navigates by: the Knowledge tab is
    /// a list of clusters and you open one. So this mirrors the app's own shape
    /// instead of inventing a second one for VoiceOver. A reader crosses 7–13
    /// containers to find their area and enters only that.
    ///
    /// Inside an island the frontier comes first. "Ready to learn" is the small
    /// actionable set, and it is what someone opening a knowledge map is
    /// usually there for; making them wade through what they already know to
    /// reach it is the same mistake at a smaller scale.
    static func islands(concepts: [Concept],
                        frontier: Set<String>,
                        recent: Set<String>) -> [Island] {
        var order: [String] = []
        var grouped: [String: [Concept]] = [:]
        for concept in concepts {
            if grouped[concept.category] == nil { order.append(concept.category) }
            grouped[concept.category, default: []].append(concept)
        }

        return order.map { category in
            let members = grouped[category] ?? []
            let ready = members.filter { frontier.contains($0.name) }
            let rest = members.filter { !frontier.contains($0.name) }

            let known = members.filter { $0.masteryState == .known }.count
            var parts = ["\(members.count) concept\(members.count == 1 ? "" : "s")",
                         "\(known) known"]
            if !ready.isEmpty { parts.append("\(ready.count) ready to learn") }

            return Island(
                name: category,
                summary: parts.joined(separator: ", "),
                elements: (ready + rest).map { concept in
                    Element(name: concept.name,
                            state: value(state: concept.masteryState,
                                         isFrontier: frontier.contains(concept.name),
                                         isRecent: recent.contains(concept.name)))
                }
            )
        }
    }

    /// The same walk, from the Concepts the view was handed.
    ///
    /// The view builds from these rather than from `sim.nodes` because
    /// `GraphSimulation` is deliberately not `@Observable` — the Canvas reads
    /// it directly every frame — so a body that read node state would not be
    /// re-evaluated when mastery changed, and VoiceOver would go on reporting
    /// the states the map had at launch. Delegates rather than reimplements, so
    /// the ordering and labelling rules have one home.
    static func elements(concepts: [Concept],
                         frontier: Set<String>,
                         recent: Set<String>) -> [Element] {
        let category = Dictionary(concepts.map { ($0.name, $0.category) },
                                  uniquingKeysWith: { first, _ in first })
        let nodes = concepts.map { concept -> GraphSimulation.Node in
            var node = GraphSimulation.Node(name: concept.name, position: .zero)
            node.state = concept.masteryState
            return node
        }
        return elements(nodes: nodes, frontier: frontier, recent: recent,
                        clusterOf: { category[$0] ?? "" })
    }
}

struct ForceGraphView: View {
    let concepts: [Concept]
    let links: [ConceptLink]
    var semanticLinks: [SemanticLink] = []
    var dependencies: [ConceptDependency] = []
    var frontier: Set<String> = []        // dashed "ready to learn" rings
    var recent: Set<String> = []          // pulsing glow: dots added by recent reading
    var clusterAnchored = false           // archipelago layout for the full map
    var clusterOrder: [String] = []       // island order: the Pack's Clusters
    /// The tapped dot. Its connections light up and everything else fades, so
    /// the lines read only when there is a question they answer.
    var selected: String? = nil
    var onSelect: (String) -> Void
    /// A tap on empty map, which lets the selection go.
    var onDeselect: (() -> Void)? = nil

    /// Drives both halves of #66: it picks the still `Canvas` over the
    /// `TimelineView`, and it holds the ripple at a fixed phase.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sim = GraphSimulation()
    /// Bumped whenever the simulation is rebuilt, to invalidate the still
    /// Canvas that Reduce Motion draws. See `mapCanvas`.
    @State private var graphGeneration = 0
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero
    /// Where the map sat before `reveal` panned a tapped dot into view, so
    /// letting the dot go puts the map back.
    @State private var offsetBeforeReveal: CGSize?

    private func nodeColor(_ state: Concept.MasteryState) -> Color {
        switch state {
        case .new: Theme.stateNew
        case .learning: Theme.stateLearning
        case .known: Theme.stateKnown
        }
    }

    /// What the drawn edges actually depend on.
    ///
    /// Counting links is not enough: Co-read Links are rebuilt by deleting and
    /// reinserting the whole table, which routinely lands on the same count
    /// with different pairs and different strengths — so a map on screen while
    /// a background analysis pass finished would go on drawing the old edges.
    /// Semantic Links have the same problem the first time a launch backfills
    /// them. O(edges) per body evaluation, against a canvas already redrawing
    /// at 30fps.
    /// What the drawn *dots* depend on.
    ///
    /// Mastery moves without the node set or the edge set changing — reading an
    /// article is exactly that — and the dots are drawn from `sim.nodes`, whose
    /// colours and radii are only refreshed by `configure`. Neither
    /// `concepts.count` nor `edgeSignature` moves, so without this the map goes
    /// on drawing yesterday's colours.
    ///
    /// That was survivable while the map was only looked at. It stopped being
    /// survivable when it started being *spoken*: the accessibility layer reads
    /// live `Concept.masteryState`, so a dot could be announced "known" while
    /// it was still drawn grey. Two accounts of the same dot is worse than
    /// either one alone.
    private var masterySignature: Int {
        var hasher = Hasher()
        for concept in concepts {
            hasher.combine(concept.name)
            hasher.combine(concept.masteryLevel)
        }
        return hasher.finalize()
    }

    private var edgeSignature: Int {
        var hasher = Hasher()
        hasher.combine(links.count)
        for link in links {
            hasher.combine(link.conceptA); hasher.combine(link.conceptB)
            hasher.combine(link.strength)
        }
        hasher.combine(semanticLinks.count)
        for link in semanticLinks {
            hasher.combine(link.conceptA); hasher.combine(link.conceptB)
            hasher.combine(link.strength)
        }
        hasher.combine(dependencies.count)
        for dependency in dependencies {
            hasher.combine(dependency.prerequisite); hasher.combine(dependency.dependent)
        }
        return hasher.finalize()
    }

    /// Shared with the map's legend, so the key can never drift from the map.
    static func edgeColor(_ kind: GraphSimulation.Edge.Kind) -> Color {
        switch kind {
        case .dependency: Theme.graphEdgeDirected
        case .semantic: Theme.graphEdgeSemantic
        case .coread: Theme.graphEdge
        }
    }

    /// The map, drawn every frame or drawn once (#66).
    ///
    /// Reduce Motion removes the `TimelineView` rather than feeding it a frozen
    /// date, so the setting also stops the 30fps redraw and the O(n²) step loop
    /// behind it instead of merely hiding their output — a map that is still on
    /// screen should be still in the battery too.
    ///
    /// `settle` runs the layout out first, because the honest static frame is
    /// the simulation's last one, not its first: frame 1 is the random scatter
    /// `configure` seeds.
    @ViewBuilder
    private var mapCanvas: some View {
        if reduceMotion {
            Canvas { ctx, size in
                draw(&ctx, size: size, pulsePhase: nil)
            }
            // With no TimelineView there is no per-frame redraw, and
            // `GraphSimulation` is deliberately not @Observable — so nothing
            // invalidates this Canvas after `configure` rebuilds the net. The
            // three handlers that call it all run *after* the body that
            // produced this view, so the first frame would draw an empty
            // simulation and a background backfill would leave the old edges on
            // screen until an unrelated gesture happened to redraw. The 30fps
            // loop used to hide that within 33ms; the generation token is what
            // replaces it.
            .id(graphGeneration)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                Canvas { ctx, size in
                    sim.step(in: size)
                    draw(&ctx, size: size,
                         pulsePhase: timeline.date.timeIntervalSinceReferenceDate
                             .truncatingRemainder(dividingBy: 1.4) / 1.4)   // 0→1 loop
                }
            }
        }
    }

    /// One frame. `pulsePhase` is nil when motion is reduced.
    private func draw(_ ctx: inout GraphicsContext, size: CGSize, pulsePhase: Double?) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        ctx.translateBy(x: offset.width + center.x * (1 - scale),
                        y: offset.height + center.y * (1 - scale))
        ctx.scaleBy(x: scale, y: scale)

        // Semantic zoom: when zooming IN, positions spread apart but
        // dots/lines/text keep constant screen size (÷s) — so overlap
        // at overview genuinely resolves as you zoom. Zoomed out
        // (scale ≤ 1) everything behaves as before.
        let s = max(1, scale)

        // Screen space in the simulation's coordinates, used by both the
        // island names and the label pass to stay inside the card.
        let visible = GraphLabelLayout.visibleRegion(size: size, scale: scale,
                                                     offset: offset, margin: 4 / s)

        // The tapped dot and its neighbours. Nil with nothing tapped, when
        // every line is drawn faint and every dot full.
        let selectedIndex = selected.flatMap { name in sim.nodes.firstIndex { $0.name == name } }
        let focus: Set<Int>? = selectedIndex.map { i in
            Set(sim.edges.flatMap { $0.a == i ? [$0.b] : $0.b == i ? [$0.a] : [] }).union([i])
        }

        for edge in sim.edges {
            let touches = selectedIndex.map { edge.a == $0 || edge.b == $0 }
            let alpha: Double = switch touches {
            case nil: 0.45
            case true?: 1
            case false?: 0.07
            }
            let from = sim.nodes[edge.a].position
            let to = sim.nodes[edge.b].position
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)
            // Dash and arrowhead are shape cues, so the three kinds
            // stay apart in dark mode and in greyscale, not only by
            // hue.
            ctx.stroke(path, with: .color(Self.edgeColor(edge.kind).opacity(alpha)),
                       style: StrokeStyle(
                           lineWidth: edge.width * (touches == true ? 1.6 : 1) / s,
                           dash: edge.kind == .semantic ? [5 / s, 4 / s] : []))
            if edge.directed {
                // Arrowhead just outside the target node's radius.
                let angle = atan2(to.y - from.y, to.x - from.x)
                let targetR = sim.nodes[edge.b].radius / s
                let tip = CGPoint(x: to.x - cos(angle) * (targetR + 3 / s),
                                  y: to.y - sin(angle) * (targetR + 3 / s))
                var arrow = Path()
                arrow.move(to: tip)
                arrow.addLine(to: CGPoint(x: tip.x - cos(angle - 0.45) * 7 / s,
                                          y: tip.y - sin(angle - 0.45) * 7 / s))
                arrow.addLine(to: CGPoint(x: tip.x - cos(angle + 0.45) * 7 / s,
                                          y: tip.y - sin(angle + 0.45) * 7 / s))
                arrow.closeSubpath()
                ctx.fill(arrow, with: .color(Theme.graphArrow.opacity(alpha)))
            }
        }
        // Island names, drawn after the edges and before the dots.
        //
        // They used to go down first, under everything, and lost — not to the
        // dots, which are sparse, but to the edge spaghetti, which is not:
        // "POLICY/SAFETY" and "EVALUATION" were crossed out by dashed lines on
        // an ordinary map (#78). The names are what make the archipelago
        // readable, so they now sit above the lines and still below the dots,
        // which keeps them a watermark rather than making them chrome.
        // An island panned well off the top keeps its name off too: pinning
        // every such name to the top edge stacked them on one another.
        let headings = sim.clusterHeadings().filter { $0.position.y > visible.minY - 24 / s }
        var headingRects = headings.map { label -> CGRect in
            let measured = sim.labelSize(for: label.name, kind: .island) { _ in
                ctx.resolve(Text(label.name.uppercased())
                    .font(.system(size: GraphSimulation.labelReferenceSize, weight: .heavy)))
                    .measure(in: CGSize(width: 10_000, height: 10_000))
            }
            // Kept on screen: an island that has drifted up can push its own
            // name off the top of the card, and a name nobody can see names
            // nothing.
            let y = min(max(label.position.y, visible.minY + 8 / s), visible.maxY - 8 / s)
            return CGRect(x: label.position.x - measured.width / (2 * s),
                          y: y - measured.height / (2 * s),
                          width: measured.width / s, height: measured.height / s)
        }
        headingRects = GraphLabelLayout.separate(headingRects, gap: 3 / s, within: visible)

        for (label, rect) in zip(headings, headingRects) {
            ctx.draw(
                Text(label.name.uppercased())
                    .font(.system(size: 11 / s, weight: .heavy))
                    .foregroundStyle(Theme.textTertiary.opacity(0.55)),
                at: CGPoint(x: rect.midX, y: rect.midY)
            )
        }

        for (index, node) in sim.nodes.enumerated() {
            let radius = node.radius / s
            let rect = CGRect(x: node.position.x - radius,
                              y: node.position.y - radius,
                              width: radius * 2, height: radius * 2)
            var ctx = ctx
            if let focus, !focus.contains(index) { ctx.opacity = 0.25 }
            ctx.fill(Path(ellipseIn: rect), with: .color(nodeColor(node.state)))
            if index == selectedIndex {
                ctx.stroke(Path(ellipseIn: rect.insetBy(dx: -4 / s, dy: -4 / s)),
                           with: .color(Theme.textPrimary), lineWidth: 2 / s)
            }
            if frontier.contains(node.name) {
                let ring = rect.insetBy(dx: -5 / s, dy: -5 / s)
                ctx.stroke(Path(ellipseIn: ring),
                           with: .color(Theme.stateLearning),
                           style: StrokeStyle(lineWidth: 2.5 / s, dash: [4 / s, 3 / s]))
            }
            if recent.contains(node.name) {
                // Expanding, fading ripple — today's reading grew this dot.
                // Reduce Motion is handed a fixed phase rather than no ring:
                // the ripple says "today's reading grew this dot", which is
                // information. Dropping it would make the setting cost the
                // reader a fact, and settings that quietly remove content are
                // how accessibility features come to be seen as lesser modes.
                let phase = pulsePhase ?? 0.35
                let spread = (4 + 10 * phase) / s
                let ripple = rect.insetBy(dx: -spread, dy: -spread)
                ctx.stroke(Path(ellipseIn: ripple),
                           with: .color(Theme.stateLearning
                               .opacity(pulsePhase == nil ? 0.5 : 0.75 * (1 - phase))),
                           lineWidth: 2.5 / s)
            }
        }

        // Label pass: collision-culled so text never overlaps.
        // Priority: frontier dots, then biggest mastery. Zooming in
        // spreads positions while labels stay screen-sized, so more
        // and more labels fit; past 1.8× every dot is eligible.
        // The pass culls for the canvas edge as well as for collisions (#78).
        // It used to test labels only against each other, so a dot near the
        // card's edge drew its name straight off it and the name was cut
        // mid-glyph — "Benchmark" rendered as "Benchmarl". A clipped label is
        // worse than an absent one: it is still read, and read as a different
        // word.
        //
        // The region below is screen space expressed in the simulation's
        // coordinates, because the context has already been translated and
        // scaled by the time this runs.

        // Seeded with the island names, so a dot's label does not land on one.
        // The headings are drawn first and would otherwise lose to every label
        // that follows — which is how "FOUNDATIONS" ended up with "Probability
        // & Statistics" written through it.
        var occupied: [CGRect] = headingRects
        // Names on what matters to the reader: dots they have lit and dots
        // ready to learn — or, with a dot tapped, that dot and its neighbours,
        // the tapped one first. Zoomed in, everything is eligible.
        let byPriority = sim.labelPriority(frontier: frontier)
        let order = selectedIndex.map { first in [first] + byPriority.filter { $0 != first } } ?? byPriority
        for index in order {
            let node = sim.nodes[index]
            let eligible = focus.map { $0.contains(index) }
                ?? (node.state != .new || frontier.contains(node.name) || scale > 1.8)
            guard eligible else { continue }
            let radius = node.radius / s
            // Measured, not estimated. The old width was
            // `name.count * 11 * 0.62` — a monospace guess at a proportional
            // face, which under-measured wide glyph runs, so labels the
            // estimate called clear overlapped in fact. That is why the dense
            // right-hand cluster had WebSockets, SwiftUI and Docker stacked.
            let reference = GraphSimulation.labelReferenceSize
            let measured = sim.labelSize(for: node.name) { name in
                ctx.resolve(Text(name).font(.system(size: reference, weight: .semibold)))
                    .measure(in: CGSize(width: 10_000, height: 10_000))
            }
            guard let labelRect = GraphLabelLayout.place(
                under: node.position, radius: radius,
                labelSize: CGSize(width: measured.width / s, height: measured.height / s),
                in: visible, gap: 3 / s
            ) else { continue }

            guard !occupied.contains(where: { $0.intersects(labelRect) }) else { continue }
            occupied.append(labelRect.insetBy(dx: -6 / s, dy: -3 / s))
            ctx.draw(
                Text(node.name)
                    .font(.system(size: reference / s, weight: .semibold))
                    .foregroundStyle(Theme.textLabel),
                at: CGPoint(x: labelRect.midX, y: labelRect.midY)
            )
        }
    }

    var body: some View {
        GeometryReader { geo in
            mapCanvas
            .contentShape(Rectangle())
            .onTapGesture { location in
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let world = CGPoint(
                    x: (location.x - offset.width - center.x * (1 - scale)) / scale,
                    y: (location.y - offset.height - center.y * (1 - scale)) / scale
                )
                if let node = sim.node(at: world, zoom: scale) {
                    onSelect(node.name)
                } else {
                    onDeselect?()
                }
            }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        offset = CGSize(width: baseOffset.width + value.translation.width,
                                        height: baseOffset.height + value.translation.height)
                    }
                    .onEnded { _ in baseOffset = offset }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { value in scale = min(5, max(0.5, baseScale * value)) }
                    .onEnded { _ in baseScale = scale }
            )
            .onAppear { rebuild(in: geo.size) }
            .onChange(of: concepts.count) { rebuild(in: geo.size) }
            .onChange(of: edgeSignature) { rebuild(in: geo.size) }
            .onChange(of: masterySignature) { rebuild(in: geo.size) }
            .onChange(of: selected) { _, name in reveal(name, in: geo.size) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Knowledge map")
        .accessibilityValue(GraphAccessibility.summary(nodes: accessibilityNodes))
        .accessibilityChildren { accessibilityDots }
        // Last, so it lands on the element the journeys look up and pinch
        // (`TechPulseUITests` drives "knowledgeGraph"): the modifiers above turn
        // this into an accessibility container, and an identifier applied
        // before them can end up on the wrong element.
        .accessibilityIdentifier("knowledgeGraph")
    }

    /// Rebuild the net, and — when motion is reduced — run it out here.
    ///
    /// `settle` is the full 240-frame cap of an O(n²) pass; on the full map's
    /// 141 dots that is millions of square roots. Doing it inside the `Canvas`
    /// renderer, as this first did, blocked the main thread during a render and
    /// turned "hold the map still" into "hitch the map" — the opposite of what
    /// a reader turns Reduce Motion on for. Out here it happens once, off the
    /// draw path, and the generation bump then schedules the single redraw.
    /// Pans a tapped dot into the top of the map when it would sit under the
    /// panel that slides up over the bottom half, or off the card.
    private func reveal(_ name: String?, in size: CGSize) {
        guard let name else {
            if let previous = offsetBeforeReveal {
                offset = previous
                baseOffset = previous
                offsetBeforeReveal = nil
            }
            return
        }
        guard let node = sim.nodes.first(where: { $0.name == name }) else { return }
        let x = node.position.x * scale + offset.width + size.width / 2 * (1 - scale)
        let y = node.position.y * scale + offset.height + size.height / 2 * (1 - scale)
        var target = offset
        if y > size.height * 0.5 || y < 0 { target.height += size.height * 0.28 - y }
        if x < 0 || x > size.width { target.width += size.width / 2 - x }
        guard target != offset else { return }
        if offsetBeforeReveal == nil { offsetBeforeReveal = offset }
        offset = target
        baseOffset = target
    }

    private func rebuild(in size: CGSize) {
        sim.configure(concepts: concepts, links: links,
                      semanticLinks: semanticLinks,
                      dependencies: dependencies,
                      clusterAnchored: clusterAnchored, clusterOrder: clusterOrder, in: size)
        if reduceMotion { sim.settle(in: size) }
        graphGeneration += 1
    }

    /// The dots as VoiceOver meets them (#65).
    ///
    /// `accessibilityChildren` is the documented way to give a `Canvas` — which
    /// is one opaque element to VoiceOver, drawing being invisible to it — a
    /// walkable tree. These views are never rendered; only their accessibility
    /// is used, which is why a plain `VStack` of buttons is enough and no
    /// layout here has to resemble the map.
    ///
    /// They are `Button`s rather than `Text` so activating one does what
    /// tapping a dot does: `onSelect` opens the glossary strip on the name.
    /// That is the fallback path ROADMAP names — with the strip as the detail
    /// surface, a VoiceOver reader gets the same two-step the map gives
    /// everyone else, instead of a read-only list of concept names.
    @ViewBuilder
    private var accessibilityDots: some View {
        let islands = GraphAccessibility.islands(concepts: concepts,
                                                 frontier: frontier,
                                                 recent: recent)
        VStack {
            // One island is the cluster screen, where the container would be a
            // level with nothing on the other side of it — a swipe to enter a
            // group that holds everything. Flatten it.
            if islands.count <= 1 {
                ForEach(islands.flatMap(\.elements)) { element in
                    dot(element)
                }
            } else {
                ForEach(islands) { island in
                    VStack {
                        ForEach(island.elements) { element in
                            dot(element)
                        }
                    }
                    // `.contain` is what makes the island skippable: VoiceOver
                    // reads the label, and one swipe moves past the whole
                    // cluster instead of through it.
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(island.label)
                }
            }
        }
    }

    private func dot(_ element: GraphAccessibility.Element) -> some View {
        Button(element.name) { onSelect(element.name) }
            .accessibilityValue(element.state)
    }

    /// Mastery states for the container's summary, taken from the Concepts
    /// rather than `sim.nodes` for the reason `GraphAccessibility.elements`
    /// gives: the simulation is not observable, so a body reading it would
    /// report launch-time state forever.
    private var accessibilityNodes: [GraphSimulation.Node] {
        concepts.map { concept in
            var node = GraphSimulation.Node(name: concept.name, position: .zero)
            node.state = concept.masteryState
            return node
        }
    }
}
