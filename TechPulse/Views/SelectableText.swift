import SwiftUI
import UIKit

/// Word-level text selection. SwiftUI's `.textSelection(.enabled)` only
/// selects the entire Text block; UITextView gives native iOS selection —
/// long-press a single word, drag the handles, Look Up / Search Web.
///
/// Adds an **Explain** item to the selection menu, so a confusing word can be
/// looked up against the reader's own knowledge map rather than the system
/// dictionary. `onExplain` receives the selection and a window of surrounding
/// prose for disambiguation.
struct SelectableText: UIViewRepresentable {
    let text: String
    /// The reader's in-app **Text size** choice, before Dynamic Type is applied
    /// to it. It is a starting point, not the final size — see `updateUIView`.
    var fontSize: CGFloat = 15
    var lineSpacing: CGFloat = 6
    var textColor: UIColor = UIColor(Theme.textBody)
    var onExplain: ((String, String) -> Void)?

    /// Read so that changing the system text size re-runs `updateUIView`.
    /// Without it this view keeps whatever size it was built with: a
    /// `UIViewRepresentable` is only updated when something it reads changes,
    /// and the font below is otherwise a function of `fontSize` alone.
    @Environment(\.dynamicTypeSize) private var typeSize

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    /// The article body's font at a given setting.
    ///
    /// Static and separate so the one surface #67 calls the priority is
    /// testable — a `UIViewRepresentable` is not, and this was the path most
    /// likely to drift from the rest of the app while looking fine on screen.
    ///
    /// `compatibleWith:` is what makes it honour the environment rather than
    /// the device. Without it `scaledFont(for:)` reads the app-wide category,
    /// so a `.dynamicTypeSize()` override — a preview, a UI test at AX5, a
    /// future in-app cap — would move every surrounding `.scaledFont` and leave
    /// article prose exactly where it was: two code paths giving two answers,
    /// with the wrong one under the prose. `Theme`'s `ScaledType` documents
    /// this trap, and a test holds the two to the same number.
    static func bodyFont(size: CGFloat, at typeSize: DynamicTypeSize) -> UIFont {
        // `max(1,)` because `size` is a caller-supplied var and a zero would
        // otherwise reach the leading ratio as a division by zero.
        UIFontMetrics(forTextStyle: .body).scaledFont(
            for: .systemFont(ofSize: max(1, size)),
            compatibleWith: UITraitCollection(
                preferredContentSizeCategory: typeSize.contentSizeCategory)
        )
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        // No dataDetectorTypes: article bodies are attacker-controlled RSS
        // content, so auto-linking them turns hostile feed text into tappable
        // links. The canonical URL is already a toolbar button.
        view.delegate = context.coordinator
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // Deliberately NOT `adjustsFontForContentSizeCategory`. It would have
        // UIKit re-derive the font from the metrics on a category change while
        // `updateUIView` independently re-derives it from the environment —
        // two sources for one number. When UIKit wins, the glyphs grow and the
        // paragraph style's `lineSpacing`, which only `updateUIView` sets, does
        // not: the exact mismatch the scaled leading below exists to prevent.
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self

        // Article prose is the one surface where Dynamic Type is not optional,
        // and it is the one surface a `.system(size:)` audit never reaches —
        // the body is drawn by UIKit here, not by SwiftUI (#67).
        //
        // The in-app **Text size** picker keeps its meaning: `fontSize` is the
        // base the reader chose, and the system setting scales it, the way
        // Books and Safari Reader treat their own size controls. Reading the
        // system setting *instead* would throw away a preference the reader
        // set deliberately; ignoring it — which is what this did — hands a
        // reader on AX5 the same 15pt as everyone else.
        let scaled = Self.bodyFont(size: fontSize, at: typeSize)

        // Leading is part of the design at 15pt and becomes a crush at 40pt, so
        // it grows by the same ratio the glyphs did rather than staying at 6.
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing * (scaled.pointSize / max(1, fontSize))

        view.attributedText = NSAttributedString(string: text, attributes: [
            .font: scaled,
            .foregroundColor: textColor,
            .paragraphStyle: paragraph,
        ])
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: fitting.height)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: SelectableText

        init(parent: SelectableText) {
            self.parent = parent
        }

        /// Prepend "Explain" to the system selection menu, but only when the
        /// selection actually looks like a term — no point offering it for a
        /// dragged paragraph.
        func textView(_ textView: UITextView,
                      editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let full = textView.text,
                  let swiftRange = Range(range, in: full) else { return nil }

            let raw = String(full[swiftRange])
            guard let term = WordSelection.normalize(raw) else { return nil }
            let excerpt = WordSelection.context(in: full, around: swiftRange)

            let explain = UIAction(title: "Explain", image: UIImage(systemName: "sparkles")) {
                [weak self] _ in
                self?.parent.onExplain?(term, excerpt)
                textView.selectedTextRange = nil        // dismiss the selection
            }
            return UIMenu(children: [explain] + suggestedActions)
        }
    }
}
