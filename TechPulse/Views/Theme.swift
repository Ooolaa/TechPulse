import SwiftUI
import UIKit

/// Design tokens lifted from design/TechPulse_Screens.dc.html.
/// One type family (system/SF); mastery states carry the only color:
/// gray = new, blue = learning, green = known.
///
/// Every surface/text token is adaptive (light / dark). The three mastery
/// state *fills* are deliberately mode-constant: they are the app's semantic
/// vocabulary, and keeping them identical holds their lightness order — new
/// lighter than known lighter than learning — which is the colour-blind-safe
/// cue, in both modes.
///
/// That claim used to end "mid-tone enough to read on both chassis", and the
/// measurements do not support it. Their order *relative to each other* is
/// constant, as promised. Their contrast *against the chassis* is not, and
/// inverts: `stateNew` is 2.26:1 on a light card and 7.55:1 on a dark one. So
/// in light the green "known" dots dominate and the grey "new" ones recede,
/// which is the intended reading — progress is what stands out — and in dark
/// the grey ones become the brightest thing on screen and shout louder than
/// "known". The map tells a different story depending on the reader's
/// appearance setting, and nothing here was ever going to catch that, because
/// it is a property of the pair and the tokens were only ever read one at a
/// time.
///
/// What that settles: these are **fills**, and text needs its own tokens. See
/// `stateNewText` and friends. What it does not settle, and is left open
/// deliberately (#77): `stateNew` at 2.26:1 also misses WCAG's 3:1 for a
/// graphical object that carries meaning. A mid-tone grey clearing 3:1 on both
/// chassis does exist — the window is a relative luminance of roughly
/// 0.13…0.30 — but taking it makes "not started" dots more prominent than the
/// design wants them, and that is a decision about what the map should
/// emphasise rather than a contrast bug to be patched.
enum Theme {
    static let background = Color(light: 0xF6F7F9, dark: 0x0F1013)
    static let card = Color(light: 0xFFFFFF, dark: 0x1A1C20)
    static let cardBorder = Color(light: 0xE4E8ED, dark: 0x2A2E35)
    static let textPrimary = Color(light: 0x17181A, dark: 0xF0F1F3)
    /// Was #6B7280 in light, which measured 4.51:1 — passing WCAG AA by one
    /// hundredth, which is not passing so much as not yet failing.
    ///
    /// Darker than that floor needs to be, and deliberately: once `tertiary`
    /// had to clear 4.5:1 too, the two landed 0.04 apart and tertiary stopped
    /// reading as tertiary. The first fix made every rung legible and left the
    /// bottom two the same colour, which is how legible text can still be the
    /// wrong answer. 5.80 : 7.05 : 9.62 : 12.54 puts even steps back under
    /// `label`, `strong` and `body`.
    static let textSecondary = Color(light: 0x5B616D, dark: 0x9CA3AF)
    /// Was #8A919C light / #7B838F dark, measuring **2.96:1** and **4.46:1**.
    /// Both failed AA, and the light one failed it badly — this is the token
    /// under "tap for detail", "TODAY", "pinch to zoom" and the onboarding
    /// privacy footer.
    ///
    /// It sits on the AA floor and stays there. Reported as looking too strong
    /// after the first pass, and the honest answer was that it was not too
    /// dark, it was too close to `secondary` — 4.61 against 4.64. There is no
    /// room underneath: 4.5:1 is the floor for text this size, and the old
    /// hierarchy was bought by putting this rung below it, which is to say by
    /// making it hard to read. Quietness that costs legibility is not a style
    /// choice this token gets to make; the separation lives above it now.
    static let textTertiary = Color(light: 0x69717C, dark: 0x7E8691)

    /// The mastery vocabulary, as **fills**: the dots on the map, the ring
    /// segments, the chips. Mode-constant on purpose — see the note above.
    static let stateNew = Color(hex: 0xA6ADB8)
    static let stateLearning = Color(hex: 0x3D7BE0)
    static let stateKnown = Color(hex: 0x2FA46B)

    /// The same vocabulary, as **text**.
    ///
    /// A colour that reads well as a 16pt dot does not read well as 11pt type,
    /// and the fills were being used for both: `stateLearning` is this app's
    /// accent for interactive text — "Details ›", "Save key", "Go deeper" —
    /// and measured **3.84:1** in light and **4.15:1** in dark. It failed AA
    /// for small text in *both* modes, everywhere it was tapped.
    ///
    /// These are the same hues walked to 4.6:1 against both surfaces, so the
    /// semantic link survives — blue still means learning — while the text is
    /// actually readable. They carry light/dark pairs because text sits on a
    /// chassis and fills sit in a vocabulary; that is the distinction the one
    /// token was quietly serving both sides of.
    static let stateNewText = Color(light: 0x677181, dark: 0xA7AEB8)
    static let stateLearningText = Color(light: 0x266BDC, dark: 0x4A84E2)
    static let stateKnownText = Color(light: 0x247F53, dark: 0x2FA56C)

    static let learningTint = Color(light: 0xEEF4FD, dark: 0x1A2433)
    static let knownTint = Color(light: 0xEAF6F0, dark: 0x172A1F)
    static let newTint = Color(light: 0xF1F3F6, dark: 0x24272C)
    static let learningBorder = Color(light: 0xDCE7F8, dark: 0x2E3D54)
    static let knownBorder = Color(light: 0xD3EBDD, dark: 0x2A4A37)

    /// Was mode-constant #D9534F, measuring 3.96:1 in light and 4.31:1 in dark
    /// — failing AA in both. It is nearly all text: "Likely dead · nothing
    /// since September 2021", "Throttled · 2 articles". A Source's health is
    /// something the reader is meant to act on, so it has to be readable before
    /// it is red. A pair rather than a text variant, because its one non-text
    /// use — the wrong-answer border in the quiz — clears 3:1 on both of these.
    static let danger = Color(light: 0xD2332E, dark: 0xDB5C58)
    static let dangerTint = Color(light: 0xFDF0EF, dark: 0x3A2321)

    /// Neutral inset fill: progress-bar tracks, image placeholders.
    static let track = Color(light: 0xEDF0F3, dark: 0x2A2E35)

    /// Ink scale for text ON cards, between textPrimary and textSecondary:
    /// body (article text) > strong (summaries, quiz stems) > label (captions, icons).
    static let textBody = Color(light: 0x2B2F36, dark: 0xD5D9DE)
    static let textStrong = Color(light: 0x374151, dark: 0xC6CDD6)
    static let textLabel = Color(light: 0x4B5563, dark: 0xAEB6C1)

    /// Knowledge-graph strokes (drawn in Canvas on Theme.card).
    ///
    /// The map draws three kinds of connection (ADR-0002) and they have to be
    /// told apart at a glance, so each carries two cues rather than one: a
    /// Co-read Link is a plain line, a Semantic Link is dashed and cooler, a
    /// Dependency is warmer and carries an arrowhead. The dash and the arrow
    /// survive both themes — and colour blindness — on their own.
    static let graphEdge = Color(light: 0xC8D1DC, dark: 0x3C4450)
    static let graphEdgeSemantic = Color(light: 0xB6C6DD, dark: 0x41506A)
    static let graphEdgeDirected = Color(light: 0xC6C2D6, dark: 0x4A4560)
    static let graphArrow = Color(light: 0xA9A3C2, dark: 0x6C6490)

    /// Drop shadows stay dark in both modes (a light shadow reads as a glow).
    static let shadow = Color(hex: 0x17181A)

    static let cardRadius: CGFloat = 18
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// Trait-adaptive color from a light- and dark-mode hex pair.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

/// White card with hairline border — the base surface for every screen.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius)
                    .strokeBorder(Theme.cardBorder, lineWidth: 1)
            )
    }
}

extension View {
    func techPulseCard() -> some View { modifier(CardBackground()) }
}

// MARK: - Dynamic Type

/// How large the reader has asked text to be, as UIKit spells it.
///
/// `UIFontMetrics` scales against a `UIContentSizeCategory`, and SwiftUI hands
/// views a `DynamicTypeSize`. There is no public bridge between the two, so the
/// mapping is written out here rather than inferred — which also makes it
/// testable, and makes the scaling work under an overridden
/// `.dynamicTypeSize()` in a preview or a test, where reading the app-wide
/// category would quietly report the device's setting instead.
extension DynamicTypeSize {
    var contentSizeCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}

/// Dynamic Type for a design that specifies type in exact points.
///
/// `design/TechPulse_Screens.dc.html` draws text at 11.5, 13.5, 23… and
/// `Font.system(size:)` pins those numbers: a reader who has raised the system
/// text size gets the same 13.5pt back. SwiftUI's `relativeTo:` escape hatch is
/// on `Font.custom(_:size:relativeTo:)`, which wants a font family name and so
/// does not apply to the system face. So the scaling is done here instead,
/// through the same `UIFontMetrics` curve the built-in text styles ride.
///
/// The design's number stays the number at the default setting, which is why
/// this is a scaling layer over the existing scale rather than a rewrite of it
/// onto `.body`/`.caption`: every screen keeps the proportions it was drawn
/// with, and only the reader's setting moves them. "Stays" to within
/// `UIFontMetrics`' ⅓-point grid — whole sizes come back untouched and the
/// half-point ones round up by 1/6pt, which is Apple's arithmetic and below
/// the threshold of anything visible.
private struct ScaledSystemFont: ViewModifier {
    /// Read so the body re-renders when the reader changes the setting, and so
    /// the scaling honours an override rather than the device-wide category.
    @Environment(\.dynamicTypeSize) private var typeSize
    let size: CGFloat
    let weight: Font.Weight
    let style: UIFont.TextStyle

    func body(content: Content) -> some View {
        content.font(.system(size: ScaledType.size(size, relativeTo: style, at: typeSize),
                             weight: weight))
    }
}

extension View {
    /// The design's point size, scaled to the reader's Dynamic Type setting.
    ///
    /// Drop-in for `.font(.system(size:weight:))` on prose. `relativeTo` picks
    /// the curve: `.body` for running text, `.title2`/`.headline` for display
    /// type, which flatten out at the accessibility sizes so a headline does
    /// not consume the screen before the paragraph under it has grown.
    func scaledFont(_ size: CGFloat,
                    weight: Font.Weight = .regular,
                    relativeTo style: UIFont.TextStyle = .body) -> some View {
        modifier(ScaledSystemFont(size: size, weight: weight, style: style))
    }

    /// A glyph inside a frame that does not grow.
    ///
    /// Checkmarks, ✕ buttons, the recenter target, a stage number in a 26pt
    /// bullet, the legend's arrowhead: chrome drawn inside hard-coded circles
    /// whose size *is* the hit target. Scaling the glyph without the circle
    /// makes it spill out of its own background; scaling the circle would
    /// relayout toolbars and legends positioned against fixed geometry. None of
    /// them carries anything a reader has to read — the meaning is in the shape
    /// and in the label beside it — so they stay put.
    ///
    /// This is the "any remaining fixed size has a reason that holds" half of
    /// #67, and it is a named modifier rather than a bare `.font(.system(…))`
    /// so the reason is stated once and the exceptions stay greppable.
    ///
    /// Not for prose, and not for numbers that answer something: a score, a
    /// percentage, a progress count are all read, so they scale and their
    /// container scales with them.
    func badgeGlyph(_ size: CGFloat, weight: Font.Weight = .regular) -> some View {
        font(.system(size: size, weight: weight))
    }
}

/// The point size a design number becomes at a given setting.
///
/// The modifier above is a `View`, so it cannot be asserted on directly; this
/// is the same arithmetic, exposed so the scaling itself can be tested.
enum ScaledType {
    /// `scaledValue(for:)`, deliberately, and not `scaledFont(for:).pointSize`.
    ///
    /// The two are not interchangeable and the difference is not rounding
    /// noise. `scaledFont` has to return a `UIFont`, so it quantizes to whole
    /// points: at the default setting it turns the design's 11.5 into 12.0, and
    /// at the larger settings two adjacent Dynamic Type steps can land on the
    /// same point size. Routing SwiftUI through it to make the two paths
    /// identical — which was tried — costs the reader a step that does nothing
    /// when they turn type up, to buy an agreement that only ever mattered to a
    /// test.
    ///
    /// So the app scales in fractions and article prose, which must hand UIKit
    /// a `UIFont`, lands on the nearest whole point. They agree to within a
    /// point, by construction rather than by luck, and that is what the test
    /// asserts.
    static func size(_ size: CGFloat,
                     relativeTo style: UIFont.TextStyle = .body,
                     at typeSize: DynamicTypeSize) -> CGFloat {
        UIFontMetrics(forTextStyle: style).scaledValue(
            for: size,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: typeSize.contentSizeCategory)
        )
    }
}
