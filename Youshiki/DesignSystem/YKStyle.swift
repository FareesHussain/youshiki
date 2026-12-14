import UIKit

// YK typography, spacing, radii, motion and haptics. Colors live in `YKTokens`.
// Metrics follow design/INDEX.md; every component keeps its own fixed numbers as `static let`.

// MARK: - Font

enum YKFont {
    enum Weight: Sendable { case regular, medium, semibold, bold }

    /// Screen titles in the top bar and sheet titles.
    static func title(
        _ size: CGFloat = 28, _ weight: Weight = .bold,
        maximumPointSize: CGFloat = .greatestFiniteMagnitude
    ) -> UIFont {
        scaled(base(size, weight.system), size: size, maximumPointSize: maximumPointSize)
    }

    /// Rows, buttons, inputs. `maximumPointSize` caps a role at accessibility sizes (audit #5).
    static func body(
        _ size: CGFloat = 16, _ weight: Weight = .regular,
        maximumPointSize: CGFloat = .greatestFiniteMagnitude
    ) -> UIFont {
        scaled(base(size, weight.system), size: size, maximumPointSize: maximumPointSize)
    }

    /// Secondary lines, tab labels, footnotes.
    /// The italic cut of the same face, so a line can carry a tone without a new size.
    static func italic(_ font: UIFont) -> UIFont {
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(.traitItalic) else { return font }
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }

    static func caption(
        _ size: CGFloat = 13, _ weight: Weight = .regular,
        maximumPointSize: CGFloat = .greatestFiniteMagnitude
    ) -> UIFont {
        scaled(base(size, weight.system), size: size, maximumPointSize: maximumPointSize)
    }

    static func preferredFont(
        forTextStyle style: UIFont.TextStyle, compatibleWith traits: UITraitCollection? = nil,
        maximumPointSize: CGFloat = .greatestFiniteMagnitude
    ) -> UIFont {
        let preferred = UIFont.preferredFont(
            forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: "Roboto",
            .traits: preferred.fontDescriptor.fontAttributes[.traits] ?? [:],
        ])
        return UIFontMetrics(forTextStyle: style).scaledFont(
            for: UIFont(descriptor: descriptor, size: preferred.pointSize),
            maximumPointSize: maximumPointSize, compatibleWith: traits)
    }

    private static func base(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        UIFont(descriptor: UIFontDescriptor(fontAttributes: [
            .family: "Roboto", .traits: [UIFontDescriptor.TraitKey.weight: weight.rawValue],
        ]), size: size)
    }

    private static func scaled(
        _ font: UIFont, size: CGFloat, maximumPointSize: CGFloat = .greatestFiniteMagnitude
    ) -> UIFont {
        let style: UIFont.TextStyle = size >= 28 ? .largeTitle : (size >= 15 ? .body : .footnote)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: font, maximumPointSize: maximumPointSize)
    }
}

private extension YKFont.Weight {
    var system: UIFont.Weight {
        switch self {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        }
    }
}

// MARK: - Image

/// Resolves one icon name: a bundled asset first (the Mihon vector sets), then an SF Symbol.
/// Kit items take one plain `symbol` string, so the parent can swap an SF Symbol for a Mihon asset
/// without a code change.
enum YKImage {
    static func named(_ name: String, configuration: UIImage.SymbolConfiguration? = nil) -> UIImage? {
        if let asset = UIImage(named: name) { return asset }
        guard let configuration else { return UIImage(systemName: name) }
        return UIImage(systemName: name, withConfiguration: configuration)
    }
}

// MARK: - Space and radius

enum YKSpace {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let base: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    /// Leading and trailing margin of screen content and of sheet content.
    static let screen: CGFloat = 20
    /// The minimum hit target for every tappable control (44 × 44 pt).
    static let hitTarget: CGFloat = 44
}

enum YKRadius {
    static let control: CGFloat = 12
    static let card: CGFloat = 16
    /// Top corners of a sheet. The bottom corners follow the screen.
    static let sheet: CGFloat = 20
}

// MARK: - Motion and haptics

enum YKMotion {
    static let quick: TimeInterval = 0.2
    static let standard: TimeInterval = 0.32

    /// Reduce Motion replaces slides and springs with short cross-fades.
    @MainActor static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    /// The spring for chrome that moves: sheets, the bottom bar, menus.
    @MainActor static func spring(duration: TimeInterval = standard) -> UIViewPropertyAnimator {
        UIViewPropertyAnimator(duration: duration, dampingRatio: 0.9)
    }

    /// Runs `changes` as a short cross-fade. Reduce Motion uses this too (a fade is RM-safe);
    /// callers that would otherwise scale/slide branch on `reduceMotion` themselves.
    @MainActor static func crossfade(duration: TimeInterval = YKMotion.quick, _ changes: @escaping () -> Void) {
        UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: changes)
    }

    /// Press feedback: a subdued scale settle (damping 0.9), or a fade under Reduce Motion.
    @MainActor static func press(_ view: UIView, pressed: Bool, scale: CGFloat = 0.94) {
        if reduceMotion {
            UIView.animate(withDuration: 0.12, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                view.alpha = pressed ? 0.85 : 1
            }
        } else {
            UIView.animate(
                withDuration: 0.18, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0,
                options: [.beginFromCurrentState, .allowUserInteraction]
            ) {
                view.transform = pressed ? CGAffineTransform(scaleX: scale, y: scale) : .identity
            }
        }
    }
}

@MainActor
enum YKHaptics {
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}
