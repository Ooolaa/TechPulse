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

    @Test("every Dynamic Type size maps to the right content size category")
    func everyTypeSizeMapsCorrectly() {
        // The mapping is written out by hand because no public bridge exists,
        // so it is pinned pair by pair. Checking only that the twelve results
        // are distinct would pass a whole-ladder off-by-one — xSmall→.small,
        // small→.medium, and so on — which is distinct, monotonic, and hands
        // every reader the size above the one they asked for.
        let expected: [(DynamicTypeSize, UIContentSizeCategory)] = [
            (.xSmall, .extraSmall),
            (.small, .small),
            (.medium, .medium),
            (.large, .large),
            (.xLarge, .extraLarge),
            (.xxLarge, .extraExtraLarge),
            (.xxxLarge, .extraExtraExtraLarge),
            (.accessibility1, .accessibilityMedium),
            (.accessibility2, .accessibilityLarge),
            (.accessibility3, .accessibilityExtraLarge),
            (.accessibility4, .accessibilityExtraExtraLarge),
            (.accessibility5, .accessibilityExtraExtraExtraLarge),
        ]
        for (size, category) in expected {
            #expect(size.contentSizeCategory == category,
                    "\(size) mapped to \(size.contentSizeCategory), expected \(category)")
        }
    }

    // MARK: - Article prose

    @Test("article prose and the rest of the app scale to the same number")
    func articleBodyAgreesWithTheRestOfTheApp() {
        // Two scaling paths exist — SwiftUI views go through `.scaledFont`,
        // article prose goes through UIKit in `SelectableText` — and the risk
        // is that they drift while both look plausible. The body is the surface
        // #67 calls the priority, so it is the one that must not be the odd
        // answer out.
        // Within a point, not equal: `SelectableText` must hand UIKit a
        // `UIFont`, and a UIFont's size is a whole number, so prose lands on
        // the nearest point while the SwiftUI sites keep the fraction. That
        // gap is structural. What this guards is the gap *widening* — the two
        // reading the reader's setting differently, which is what happens the
        // moment one of them loses its `compatibleWith:` and starts consulting
        // the device instead.
        for typeSize in [DynamicTypeSize.large, .xxxLarge, .accessibility5] {
            let uikit = SelectableText.bodyFont(size: 15, at: typeSize).pointSize
            let swiftUI = ScaledType.size(15, at: typeSize)
            #expect(abs(uikit - swiftUI) <= 1,
                    "at \(typeSize) prose is \(uikit)pt and the app is \(swiftUI)pt")
        }
    }

    @Test("article prose honours the setting it is handed, not the device's")
    func articleBodyHonoursTheEnvironment() {
        // The regression this guards: dropping `compatibleWith:` makes the
        // scaling read the app-wide category, at which point every size below
        // returns the same number and prose silently stops scaling.
        let sizes = [DynamicTypeSize.xSmall, .large, .accessibility5]
            .map { SelectableText.bodyFont(size: 15, at: $0).pointSize }
        #expect(Set(sizes).count == 3, "prose ignored the setting: \(sizes)")
        #expect(sizes[0] < sizes[1] && sizes[1] < sizes[2])
    }

    @Test("the in-app text size stays a base the system setting scales")
    func inAppTextSizeSurvivesDynamicType() {
        // ArticleView's Small/Medium/Large picker feeds 14/15/17.5 in as the
        // base. The fix for #67 must not flatten those into one size — the
        // reader's own choice has to still mean something at every setting.
        for typeSize in [DynamicTypeSize.large, .accessibility3] {
            let small = SelectableText.bodyFont(size: 14, at: typeSize).pointSize
            let medium = SelectableText.bodyFont(size: 15, at: typeSize).pointSize
            let large = SelectableText.bodyFont(size: 17.5, at: typeSize).pointSize
            #expect(small < medium && medium < large,
                    "the picker stopped mattering at \(typeSize)")
        }
    }

    @Test("a zero base size cannot produce a NaN leading")
    func zeroBaseSizeIsGuarded() {
        // `fontSize` is a var on the view with no validation at the call site;
        // the leading is computed as a ratio against it.
        let point = SelectableText.bodyFont(size: 0, at: .large).pointSize
        #expect(point > 0 && point.isFinite)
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
        //
        // Asserting "a further step moves nothing" alone would be a tautology —
        // settle() exhausts step()'s 240-frame cap, after which step() is a
        // no-op by construction, so it would hold even if the layout had not
        // converged. So this checks the thing the reader actually sees: that
        // the net was *already* at rest before the cap could have saved it.
        let sim = GraphSimulation()
        sim.configure(concepts: concepts(12), links: [], semanticLinks: [],
                      dependencies: [], clusterAnchored: true, in: size)
        sim.settle(in: size)

        let before = sim.nodes.map(\.position)
        sim.step(in: size)
        let moved = zip(before, sim.nodes)
            .map { hypot($0.x - $1.position.x, $0.y - $1.position.y) }.max() ?? 0
        #expect(moved == 0, "a settled net still moved by \(moved)")

        // The real check: motion has decayed to something invisible by the time
        // settle returns, so the frame it freezes is the one the reader would
        // have seen anyway.
        //
        // This asked, at first, that the net reach an exact fixed point before
        // the 240-frame cap. That was a stronger claim than the physics makes —
        // damping is asymptotic — and, because `configure` seeds positions with
        // `.random(in: -60...60)`, not a stable one: it passed for several runs
        // and then failed on a seed that happened to settle more slowly.
        // Sub-pixel motion is the property that actually matters here, and it
        // does not depend on the draw.
        let independent = GraphSimulation()
        independent.configure(concepts: concepts(12), links: [], semanticLinks: [],
                              dependencies: [], clusterAnchored: true, in: size)
        var early: CGFloat = 0
        var late: CGFloat = 0
        for frame in 1...220 {
            let previous = independent.nodes.map(\.position)
            independent.step(in: size)
            let delta = zip(previous, independent.nodes)
                .map { hypot($0.x - $1.position.x, $0.y - $1.position.y) }.max() ?? 0
            if frame == 10 { early = delta }
            if frame == 220 { late = delta }
        }
        #expect(early > 0, "the net never moved at all, so nothing was being tested")
        #expect(late < 0.5,
                "still moving \(late)pt per frame at frame 220 — a frozen frame would visibly lie")
        #expect(late < early, "the net is not settling: \(early)pt/frame → \(late)pt/frame")
    }

    @Test("the ripple keeps its ring when motion is reduced")
    func reducedMotionKeepsTheRecencyRing() {
        // #66 takes the animation, not the fact. The drawing code reads a nil
        // pulse phase as "hold at 0.35", and the spoken label carries the same
        // cue for the reader who cannot see either — that pairing is the whole
        // argument, so it is pinned here rather than left to the screenshot.
        let label = GraphAccessibility.label(name: "Quantization", state: .new,
                                             isFrontier: false, isRecent: true)
        #expect(label.lowercased().contains("new today"))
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

    // MARK: - Contrast (#84)

    /// WCAG 2.1 relative luminance, then the ratio. Written out rather than
    /// eyeballed because the bug this guards shipped for months looking fine —
    /// in the mode whoever wrote it happened to be using.
    private func contrast(_ foreground: Color, on background: Color,
                          style: UIUserInterfaceStyle) -> Double {
        let traits = UITraitCollection(userInterfaceStyle: style)

        func luminance(_ color: Color) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            func channel(_ value: CGFloat) -> Double {
                let v = Double(value)
                return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
        }

        let (first, second) = (luminance(foreground), luminance(background))
        let (lighter, darker) = (max(first, second), min(first, second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    @Test("the quiz's Done button is legible in both appearances")
    func doneButtonIsLegibleInBothModes() {
        // It was `.white` over `Theme.textPrimary`. That token is adaptive and
        // inverts to near-white in dark, so the label sat at about 1.1:1 on its
        // own pill — an invisible button, on the one screen where it is the
        // only way out. It survived since Milestone 6 because the journey
        // screenshot of that screen had never once been taken in dark (#83).
        for style in [UIUserInterfaceStyle.light, .dark] {
            let ratio = contrast(Theme.card, on: Theme.textPrimary, style: style)
            #expect(ratio >= 4.5,
                    "Done label is \(String(format: "%.2f", ratio)):1 in \(style == .dark ? "dark" : "light")")
        }
    }

    @Test("every text token clears WCAG AA on every surface it is drawn on")
    func everyTextTokenPassesAA() {
        // The sweep that did not exist. #77 was found by measuring pixels in a
        // screenshot, months after the tokens shipped, because nothing here
        // ever asked. Reading a hex pair and believing it is legible is exactly
        // the mistake — `textTertiary` looked like a reasonable grey and was
        // 2.96:1.
        let surfaces: [(name: String, color: Color)] = [
            ("background", Theme.background),
            ("card", Theme.card),
        ]
        let text: [(name: String, color: Color)] = [
            ("textPrimary", Theme.textPrimary),
            ("textSecondary", Theme.textSecondary),
            ("textTertiary", Theme.textTertiary),
            ("textLabel", Theme.textLabel),
            ("textStrong", Theme.textStrong),
            ("textBody", Theme.textBody),
            ("danger", Theme.danger),
            ("stateNewText", Theme.stateNewText),
            ("stateLearningText", Theme.stateLearningText),
            ("stateKnownText", Theme.stateKnownText),
        ]

        for style in [UIUserInterfaceStyle.light, .dark] {
            for surface in surfaces {
                for token in text {
                    let ratio = contrast(token.color, on: surface.color, style: style)
                    let mode: String = style == .dark ? "dark" : "light"
                    let measured: String = String(format: "%.2f", ratio)
                    let note: Comment = "\(token.name) on \(surface.name), \(mode): \(measured):1"
                    #expect(ratio >= 4.5, note)
                }
            }
        }
    }

    @Test("the ink ladder is still a ladder")
    func inkLadderKeepsItsRungs() {
        // Passing AA is not the whole job. The first contrast pass lifted every
        // rung over 4.5:1 and landed tertiary at 4.94 and secondary at 4.98 —
        // legible, compliant, and the same colour, so tertiary stopped reading
        // as tertiary. It was reported as "too strong", which it was, relative
        // to the thing it is supposed to sit under.
        //
        // The floor cannot move: 4.5:1 is what text this size needs, and the
        // old hierarchy was bought by putting tertiary below it. So the
        // separation has to live above, and this is what holds it there.
        let ladder: [(name: String, color: Color)] = [
            ("textTertiary", Theme.textTertiary),
            ("textSecondary", Theme.textSecondary),
            ("textLabel", Theme.textLabel),
            ("textStrong", Theme.textStrong),
            ("textBody", Theme.textBody),
        ]
        for style in [UIUserInterfaceStyle.light, .dark] {
            let steps = ladder.map { contrast($0.color, on: Theme.background, style: style) }
            for index in steps.indices.dropLast() {
                let gap = steps[index + 1] - steps[index]
                let mode: String = style == .dark ? "dark" : "light"
                let note: Comment = "\(ladder[index].name) → \(ladder[index + 1].name) in \(mode): \(String(format: "%.2f", gap))"
                #expect(gap > 0.6, note)
            }
        }
    }

    @Test("a text token keeps the hue of the fill it stands in for")
    func textVariantsKeepTheirMeaning() {
        // The point of a separate text token is legibility, not a new palette:
        // blue still has to mean learning. If a variant drifted to another hue
        // the semantic link the map teaches would quietly break.
        func hue(_ color: Color, _ style: UIUserInterfaceStyle) -> CGFloat {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
                .getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            return h
        }
        for style in [UIUserInterfaceStyle.light, .dark] {
            for (fill, variant, name) in [
                (Theme.stateLearning, Theme.stateLearningText, "learning"),
                (Theme.stateKnown, Theme.stateKnownText, "known"),
                (Theme.stateNew, Theme.stateNewText, "new"),
            ] {
                let drift = abs(hue(fill, style) - hue(variant, style))
                #expect(min(drift, 1 - drift) < 0.05,
                        "the \(name) text colour drifted off its fill's hue")
            }
        }
    }

    @Test("the mastery fills still read as marks on both chassis")
    func masteryFillsMeetNonTextContrast() {
        // WCAG 1.4.11 wants 3:1 for a graphical object carrying meaning, and
        // the dot's colour *is* the mastery state. `stateNew` in light is the
        // known exception at 2.26:1 — recorded in Theme's note as a design
        // decision rather than patched, because the fix makes "not started"
        // dots louder than the map wants them. This pins the other five so the
        // exception stays one exception.
        for style in [UIUserInterfaceStyle.light, .dark] {
            for (fill, name) in [(Theme.stateLearning, "learning"),
                                 (Theme.stateKnown, "known")] {
                let ratio = contrast(fill, on: Theme.card, style: style)
                #expect(ratio >= 3,
                        "the \(name) dot is \(String(format: "%.2f", ratio)):1 on its card")
            }
        }
        // And the exception is still exactly where the note says it is.
        #expect(contrast(Theme.stateNew, on: Theme.card, style: .light) < 3)
        #expect(contrast(Theme.stateNew, on: Theme.card, style: .dark) >= 3)
    }

    @Test("a literal white label would have failed this")
    func literalWhiteOnAdaptiveFails() {
        // Guards the guard: if the helper above were wrong, the test before it
        // would pass for the wrong reason. This pins that it can actually fail,
        // and records what the shipped bug measured.
        let broken = contrast(.white, on: Theme.textPrimary, style: .dark)
        #expect(broken < 1.5, "the original defect measured \(broken):1")
    }

    // MARK: - Label placement (#78)

    /// A 390×600 card at 1×, no pan: the visible region is the card itself.
    private var unzoomed: CGRect {
        GraphLabelLayout.visibleRegion(size: size, scale: 1, offset: .zero, margin: 4)
    }

    @Test("a label near the edge is slid inside rather than cut by it")
    func labelNearTheEdgeIsBroughtBack() {
        // The bug: a dot close to the right edge drew its name straight off the
        // card and the name was cut mid-glyph, so "Benchmark" read as
        // "Benchmarl". A clipped label is worse than an absent one, because it
        // is still read — as a different word.
        let visible = unzoomed
        let nearEdge = CGPoint(x: visible.maxX - 6, y: visible.midY)
        let placed = GraphLabelLayout.place(under: nearEdge, radius: 7,
                                            labelSize: CGSize(width: 74, height: 14),
                                            in: visible, gap: 3)

        let rect = try! #require(placed)
        #expect(visible.contains(rect), "label still runs outside the card: \(rect)")
        #expect(rect.maxX <= visible.maxX)
    }

    @Test("no label is placed outside the card, wherever its dot is")
    func noLabelEverLeavesTheCard() {
        // Swept rather than spot-checked: the old pass was correct for most
        // dots and wrong only near an edge, which is exactly the shape of bug
        // a single example misses.
        let visible = unzoomed
        for x in stride(from: visible.minX, through: visible.maxX, by: 13) {
            for y in stride(from: visible.minY, through: visible.maxY, by: 13) {
                let placed = GraphLabelLayout.place(under: CGPoint(x: x, y: y), radius: 9,
                                                    labelSize: CGSize(width: 80, height: 14),
                                                    in: visible, gap: 3)
                if let rect = placed {
                    #expect(visible.contains(rect),
                            "label for a dot at (\(x), \(y)) escaped the card: \(rect)")
                }
            }
        }
    }

    @Test("a dot off screen is not captioned")
    func offscreenDotsGetNoLabel() {
        // Clamping a label back into view would caption a dot the reader
        // cannot see, which is worse than saying nothing.
        let visible = unzoomed
        let offscreen = CGPoint(x: visible.maxX + 200, y: visible.midY)
        #expect(GraphLabelLayout.place(under: offscreen, radius: 7,
                                       labelSize: CGSize(width: 60, height: 14),
                                       in: visible, gap: 3) == nil)
    }

    @Test("a name too wide for the card is dropped, not squeezed")
    func labelWiderThanTheCardIsDropped() {
        let visible = unzoomed
        #expect(GraphLabelLayout.place(under: CGPoint(x: visible.midX, y: visible.midY),
                                       radius: 7,
                                       labelSize: CGSize(width: visible.width + 40, height: 14),
                                       in: visible, gap: 3) == nil)
    }

    @Test("a label sits under its own dot when there is room")
    func labelStaysWithItsDotAwayFromTheEdge() {
        // The clamp must not move labels that never needed moving — otherwise
        // it would decouple names from dots across the whole middle of the map.
        let visible = unzoomed
        let middle = CGPoint(x: visible.midX, y: visible.midY)
        let rect = try! #require(GraphLabelLayout.place(under: middle, radius: 9,
                                                        labelSize: CGSize(width: 60, height: 14),
                                                        in: visible, gap: 3))
        #expect(rect.midX == middle.x, "a label with room to spare was moved sideways")
        #expect(rect.minY > middle.y, "the label is not below its dot")
    }

    @Test("two island names at the same height are pulled apart")
    func headingsDoNotCollide() {
        // The regression this exists for: lifting each island's name above its
        // own dots put DATA SCIENCE exactly on top of DEV TOOLS, and neither
        // was readable. DATA SCIENCE had been fine before that change — fixing
        // one overlap created another.
        let visible = unzoomed
        let a = CGRect(x: 100, y: 300, width: 90, height: 14)
        let b = CGRect(x: 120, y: 302, width: 80, height: 14)   // almost exactly on a

        let out = GraphLabelLayout.separate([a, b], gap: 3, within: visible)
        #expect(out.count == 2)
        #expect(!out[0].intersects(out[1]), "names still overlap: \(out)")
    }

    @Test("separating names lifts them up, not down into the dots")
    func headingsAreLiftedNotLowered() {
        // Down is where the dots are — the direction the name was just moved
        // out of. A separator that pushed downwards would undo the fix it is
        // there to protect.
        let visible = unzoomed
        let lower = CGRect(x: 100, y: 300, width: 90, height: 14)
        let upper = CGRect(x: 110, y: 298, width: 90, height: 14)

        let out = GraphLabelLayout.separate([lower, upper], gap: 3, within: visible)
        // The lower one keeps its place; the higher one goes higher still.
        #expect(out[0].minY == lower.minY)
        #expect(out[1].maxY <= lower.minY)
    }

    @Test("names that do not collide are left exactly where they were")
    func separateLeavesClearNamesAlone() {
        let visible = unzoomed
        let rects = [
            CGRect(x: 40, y: 100, width: 70, height: 14),
            CGRect(x: 250, y: 400, width: 70, height: 14),
        ]
        #expect(GraphLabelLayout.separate(rects, gap: 3, within: visible) == rects)
    }

    @Test("a pile of names all resolves, and none leaves the card")
    func separateHandlesAPile() {
        // Every island's name landing on the same spot is the degenerate case;
        // it must terminate, and it must not push anything off the top.
        let visible = unzoomed
        let pile = (0..<8).map { _ in CGRect(x: 120, y: 200, width: 90, height: 14) }
        let out = GraphLabelLayout.separate(pile, gap: 3, within: visible)

        for (index, rect) in out.enumerated() {
            #expect(rect.minY >= visible.minY, "name \(index) was pushed off the top")
            for other in out[(index + 1)...] where !(rect.minY == visible.minY
                                                     && other.minY == visible.minY) {
                #expect(!rect.intersects(other), "names \(index) still collide")
            }
        }
    }

    @Test("the visible region follows pan and zoom")
    func visibleRegionTracksTheTransform() {
        // The region is screen space in simulation coordinates. If it did not
        // track the transform, the edge cull would clamp against the wrong
        // rectangle — and would be worst exactly where the reader has zoomed in
        // to read something.
        let plain = GraphLabelLayout.visibleRegion(size: size, scale: 1,
                                                   offset: .zero, margin: 0)
        #expect(plain == CGRect(origin: .zero, size: size))

        // Zooming in shows less of the simulation, not more.
        let zoomed = GraphLabelLayout.visibleRegion(size: size, scale: 3,
                                                    offset: .zero, margin: 0)
        #expect(zoomed.width < plain.width)
        #expect(abs(zoomed.midX - plain.midX) < 0.001, "zoom moved the centre")

        // Panning right shows what was off to the left.
        let panned = GraphLabelLayout.visibleRegion(size: size, scale: 1,
                                                    offset: CGSize(width: 100, height: 0),
                                                    margin: 0)
        #expect(panned.minX == plain.minX - 100)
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

    // MARK: - The shape VoiceOver meets

    private func pack() -> [Concept] {
        // Seven clusters, 89 concepts: the shipped Pack's shape.
        let clusters = ["Foundations", "LLMs", "Agents", "Vision",
                        "Open Source", "Hardware", "Safety"]
        return (0..<89).map { index in
            Concept(name: "C\(index)", category: clusters[index % clusters.count],
                    definition: "d")
        }
    }

    @Test("the map is not one flat list of every dot")
    func mapIsGroupedNotFlat() {
        // The finding that caused this: a flat list of 89 buttons passed every
        // test I had written and was unusable in the hand — 89 swipes to cross
        // a map, with no way past an area you do not care about. The tests
        // asked whether every dot was reachable, never whether reaching it was
        // bearable. This is the missing assertion.
        let islands = GraphAccessibility.islands(concepts: pack(),
                                                 frontier: [], recent: [])
        #expect(islands.count == 7)
        #expect(islands.count < 15, "too many containers to cross at the top level")
        #expect(islands.allSatisfy { !$0.elements.isEmpty })
    }

    @Test("no concept is lost in the grouping")
    func groupingDropsNothing() {
        // The structure changed; the guarantee from #65 did not. Every dot the
        // map draws is still reachable, it just is not all at one level.
        let all = pack()
        let islands = GraphAccessibility.islands(concepts: all, frontier: [], recent: [])
        let reachable = islands.flatMap(\.elements).map(\.name)
        #expect(reachable.count == all.count)
        #expect(Set(reachable) == Set(all.map(\.name)))
    }

    @Test("an island says what is inside before you enter it")
    func islandSummarisesItself() {
        // The point of the container is deciding whether to open it, which
        // needs the counts on the outside.
        let concepts = [
            Concept(name: "A", category: "Foundations", definition: "d"),
            Concept(name: "B", category: "Foundations", definition: "d"),
            Concept(name: "C", category: "Foundations", definition: "d"),
        ]
        concepts[0].isMarkedKnown = true

        let island = try! #require(GraphAccessibility.islands(
            concepts: concepts, frontier: ["C"], recent: []).first)

        #expect(island.name == "Foundations")
        #expect(island.summary.contains("3 concepts"))
        #expect(island.summary.contains("1 known"))
        #expect(island.summary.contains("1 ready to learn"))
        #expect(island.label.hasPrefix("Foundations, "))
    }

    @Test("an island with nothing ready does not claim any")
    func islandOmitsAnEmptyFrontier() {
        let island = try! #require(GraphAccessibility.islands(
            concepts: [Concept(name: "A", category: "Foundations", definition: "d")],
            frontier: [], recent: []).first)
        #expect(island.summary.contains("1 concept"))
        #expect(!island.summary.contains("ready to learn"))
        #expect(!island.summary.contains("1 concepts"), "pluralised a single concept")
    }

    @Test("what is ready to learn comes first inside an island")
    func frontierLeadsTheIsland() {
        // Making someone wade through what they already know to reach the one
        // thing they can act on is the same mistake as the flat list, at a
        // smaller scale.
        let concepts = (0..<6).map {
            Concept(name: "C\($0)", category: "Foundations", definition: "d")
        }
        let island = try! #require(GraphAccessibility.islands(
            concepts: concepts, frontier: ["C4", "C5"], recent: []).first)

        #expect(Array(island.elements.prefix(2)).map(\.name).sorted() == ["C4", "C5"])
        #expect(island.elements.allSatisfy { element in
            element.name == "C4" || element.name == "C5"
                ? element.state.contains("ready to learn")
                : !element.state.contains("ready to learn")
        })
    }

    @Test("crossing the map costs a swipe per island, not per dot")
    func topLevelCostIsTheNumberOfIslands() {
        // The number that was 89 and made it unusable. Stated as a test so the
        // next change to this structure has to argue with it.
        let islands = GraphAccessibility.islands(concepts: pack(),
                                                 frontier: [], recent: [])
        let deepest = islands.map(\.elements.count).max() ?? 0
        #expect(islands.count <= 15, "crossing the map costs \(islands.count) swipes")
        #expect(deepest <= 25, "the largest island still costs \(deepest) swipes to cross")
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
        #expect(summary == "6 concepts: 0 known, 0 learning, 6 not started")
    }

    @Test("the summary counts each state, not just the total")
    func summaryBreaksDownByState() {
        // A summary that dropped the breakdown and said only "6 concepts"
        // would satisfy a contains("6") check and tell the reader nothing
        // about where they are.
        let mixed = [
            Concept(name: "K1", category: "Alpha", definition: "d"),
            Concept(name: "K2", category: "Alpha", definition: "d"),
            Concept(name: "L1", category: "Alpha", definition: "d"),
            Concept(name: "N1", category: "Alpha", definition: "d"),
        ]
        mixed[0].isMarkedKnown = true
        mixed[1].isMarkedKnown = true
        mixed[2].masteryLevel = 0.5

        let sim = GraphSimulation()
        sim.configure(concepts: mixed, links: [], semanticLinks: [],
                      dependencies: [], clusterAnchored: false, in: size)
        let counted = GraphAccessibility.summary(nodes: sim.nodes)

        // Whatever the model's thresholds are, the three counts must sum to
        // the total and the sentence must name all three states.
        #expect(counted.hasPrefix("4 concepts:"))
        for word in ["known", "learning", "not started"] {
            #expect(counted.contains(word), "summary omitted \(word): \(counted)")
        }
    }

    @Test("each mastery state has its own word")
    func everyStateIsSpoken() {
        // `.new` reads as "not started" rather than "new", because "new" beside
        // "new today" would be two different facts wearing one word.
        let words = [Concept.MasteryState.new, .learning, .known].map {
            GraphAccessibility.value(state: $0, isFrontier: false, isRecent: false)
        }
        #expect(words == ["not started", "learning", "known"])
    }

    @Test("the overload the view actually calls carries state and cluster across")
    func conceptsOverloadCarriesStateAndCluster() {
        // `ForceGraphView` calls elements(concepts:) — the nodes: overload the
        // other tests use is the one it delegates to. The copy across
        // (masteryState → Node.state, category → cluster) is the part only this
        // path exercises.
        let concepts = [
            Concept(name: "A1", category: "Alpha", definition: "d"),
            Concept(name: "B1", category: "Beta", definition: "d"),
            Concept(name: "A2", category: "Alpha", definition: "d"),
        ]
        concepts[0].isMarkedKnown = true

        let elements = GraphAccessibility.elements(concepts: concepts,
                                                   frontier: ["B1"], recent: [])
        #expect(elements.count == 3)
        #expect(elements.map(\.name) == ["A1", "A2", "B1"])   // regrouped by cluster

        let a1 = elements.first { $0.name == "A1" }
        #expect(a1?.state == "known", "mastery did not survive the copy")

        let b1 = elements.first { $0.name == "B1" }
        #expect(b1?.state.contains("ready to learn") == true)
        #expect(b1?.label == "B1, \(b1!.state)")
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
