import UIKit
import Foundation

/// The one color entry point for the app. Every color is a dynamic `UIColor`: it resolves from the trait
/// collection, which carries the selected palette (`YKThemeTrait`) and the Mihon truth-black flag
/// (`YKTrueBlackTrait`). Change a trait on the window and UIKit repaints every screen with no reload.
///
/// Old names (`background`, `surface`, `raised`, `text`, `muted`, `border`, `accent`) stay for existing screens.
/// Use the semantic names in new code. Do not add a second palette.
enum YKTokens {
    // MARK: Old names

    static let background = color(\.background)
    /// Fields, buttons and containers (design `m-surface`).
    static let surface = color(\.surface)
    /// Progress tracks and disabled dots (design `m-raised`).
    static let raised = color(\.raised)
    static let text = color(\.text)
    static let muted = color(\.muted)
    static let border = color(\.border)
    static let accent = color(\.accent)

    // MARK: Kit roles

    static let textPrimary = color(\.text)
    static let textSecondary = color(\.subtext)
    static let textTertiary = color(\.faint)
    static let separator = color(\.border)
    static let onAccent = color(\.accentInk)
    /// Selected rows, pills and tabs: a soft tint, not a solid fill.
    static let accentSoft = color(\.accentSoft)
    static let destructive = color(\.destructive)
    static let grabber = color(\.muted)
    /// Dim layer behind sheets, menus and alerts.
    static let scrim = color(\.scrim)
    /// Menu and alert cards.
    static let surfaceRaised = color(\.surfaceRaised)

    // MARK: Mihon roles

    static let mantle = color(\.mantle)
    static let crust = color(\.crust)
    static let subtext = color(\.subtext)
    static let faint = color(\.faint)
    static let borderStrong = color(\.borderStrong)
    /// Unread badge and tracker blue (`secondary` in the Mihon scheme).
    static let unread = color(\.unread)
    static let unreadInk = color(\.unreadInk)
    /// Downloaded badge and completed state (`tertiary` in the Mihon scheme).
    static let downloaded = color(\.downloaded)
    static let downloadedInk = color(\.downloadedInk)
    /// Download progress and queued state.
    static let download = color(\.download)
    static let downloadInk = color(\.downloadInk)
    static let warning = color(\.warning)
    /// The reader letterbox. Mihon always uses black here.
    static let reader = color(\.reader)
    static let shadow = color(\.shadow)

    // MARK: - Resolve

    /// The palette for a trait collection. A screen never calls this; it reads the color properties.
    static func palette(for traits: UITraitCollection) -> YKPalette {
        let theme = YKTheme(rawValue: traits[YKThemeTrait.self]) ?? .catppuccin
        let dark = traits.userInterfaceStyle == .dark
        let trueBlack = dark && traits[YKTrueBlackTrait.self]
        if theme == .monet {
            return dynamicPalette(traits, trueBlack: trueBlack)
        }
        let base = YKPalette.base(theme, dark ? .dark : .light)
        return trueBlack ? base.trueBlack : base
    }

    /// A fixed color from a `0xRRGGBB` value.
    static func hex(_ value: UInt32, alpha: CGFloat = 1) -> UIColor {
        YKHex.color(value, alpha: alpha)
    }

    private static func color(_ role: KeyPath<YKPalette, UIColor>) -> UIColor {
        UIColor { palette(for: $0)[keyPath: role] }
    }

    /// Mihon `MONET` needs the Android wallpaper. iOS has no public wallpaper color API, so the honest
    /// equivalent is the public dynamic tint plus the system semantic colors. It follows the app tint,
    /// light and dark mode, and Increase Contrast.
    private static func dynamicPalette(_ traits: UITraitCollection, trueBlack: Bool) -> YKPalette {
        func system(_ color: UIColor) -> UIColor { color.resolvedColor(with: traits) }
        let tint = system(.tintColor)
        let background = trueBlack ? UIColor.black : system(.systemBackground)
        let ink: UIColor = tint.relativeLuminance > 0.55 ? .black : .white
        return YKPalette(
            background: background,
            mantle: background,
            crust: system(.secondarySystemBackground),
            surface: system(.secondarySystemBackground),
            surfaceRaised: system(.tertiarySystemBackground),
            raised: system(.systemGray4),
            border: system(.separator),
            borderStrong: system(.opaqueSeparator),
            text: trueBlack ? .white : system(.label),
            subtext: system(.secondaryLabel),
            muted: system(.secondaryLabel),
            faint: system(.tertiaryLabel),
            accent: tint,
            accentInk: ink,
            accentSoft: tint.withAlphaComponent(0.18),
            unread: system(.systemBlue),
            unreadInk: .white,
            downloaded: system(.systemGreen),
            downloadedInk: .black,
            download: system(.systemOrange),
            downloadInk: .black,
            warning: system(.systemYellow),
            destructive: system(.systemRed),
            scrim: UIColor.black.withAlphaComponent(0.45),
            reader: .black,
            shadow: UIColor.black.withAlphaComponent(0.5))
    }
}

private extension UIColor {
    /// WCAG relative luminance, for choosing readable ink on the dynamic tint.
    var relativeLuminance: CGFloat {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: nil) else { return 0 }
        func linear(_ channel: CGFloat) -> CGFloat {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

// MARK: - Appearance

/// Writes the appearance preferences into the window traits. UIKit then re-resolves every `YKTokens` color.
/// The shell applies it on launch and again after `.ykPreferencesChanged`. No restart.
@MainActor
enum YKAppearance {
    /// Passed without the `yk.` prefix, as `YKPreferences` does.
    static let themeKey = "pref_app_theme"
    static let modeKey = "pref_theme_mode_key"
    static let trueBlackKey = "pref_theme_dark_amoled_key"

    /// The owner default. Mihon itself defaults to SYSTEM and Dynamic; this clone starts on Catppuccin dark.
    static let defaultTheme = YKTheme.catppuccin
    static let defaultMode = YKAppearanceMode.dark

    static func theme(_ raw: String) -> YKTheme { YKTheme(rawValue: raw.uppercased()) ?? defaultTheme }
    static func mode(_ raw: String) -> YKAppearanceMode {
        YKAppearanceMode(rawValue: raw.uppercased()) ?? defaultMode
    }

    static func apply(theme: YKTheme, mode: YKAppearanceMode, trueBlack: Bool, to window: UIWindow) {
        window.overrideUserInterfaceStyle = mode.interfaceStyle
        window.traitOverrides[YKThemeTrait.self] = theme.rawValue
        window.traitOverrides[YKTrueBlackTrait.self] = trueBlack
    }
}

extension YKAppearanceMode {
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - Layout

/// Mihon `tablet_ui_mode`. `AUTOMATIC` follows the device; the other values force a compatibility size class on the
/// window. This override is a legacy switch only: no YK layout reads the size class. The top bar, the tab shell, the
/// sheet, the menu and the alert decide from `bounds.width` or a real safe area. The shell applies it to the window.
@MainActor
enum YKLayout {
    /// Mihon `TabletUiMode`. `AUTOMATIC` follows the device. The other values write a compatibility size class to
    /// the window. No layout in the app reads it. The switch stays for parity with Mihon; a new layout MUST use
    /// the measured width instead.
    enum Mode: String, CaseIterable, Sendable {
        case automatic = "AUTOMATIC"
        case always = "ALWAYS"
        case landscape = "LANDSCAPE"
        case never = "NEVER"

        @MainActor var label: String {
            switch self {
            case .automatic: return YKText("Auto", key: "automatic_background")
            case .always: return YKText("Always", key: "lock_always")
            case .landscape: return YKText("Landscape", key: "landscape")
            case .never: return YKText("Never", key: "lock_never")
            }
        }
    }

    static let key = "tablet_ui_mode"

    static func mode(_ raw: String) -> Mode { Mode(rawValue: raw.uppercased()) ?? .automatic }

    static func apply(_ mode: Mode, to window: UIWindow) {
        // Compatibility only. The layout of the chrome keys off a measured width, never this size class.
        let landscape = window.bounds.width > window.bounds.height
        switch mode {
        case .automatic: window.traitOverrides.horizontalSizeClass = .unspecified
        case .always: window.traitOverrides.horizontalSizeClass = .regular
        case .landscape: window.traitOverrides.horizontalSizeClass = landscape ? .regular : .compact
        case .never: window.traitOverrides.horizontalSizeClass = .compact
        }
    }
}


/// The name the Home Screen shows. One source for every user-facing mention of the app,
/// so a rename in `project.yml` never leaves a stale name in the UI.
enum YKAppName {
    static let current: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
        ?? "Komikku"
}
