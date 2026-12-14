import UIKit

// Theme data for the Mihon v0.21.2 appearance settings.
// Values are copied from app/src/main/java/eu/kanade/presentation/theme/colorscheme/*ColorScheme.kt.
// Missing roles use the Material 3 defaults that Compose applies for an omitted darkColorScheme/lightColorScheme argument.
// Catppuccin keeps the extra Catppuccin palette shades that design/INDEX.md names (m-subtext, m-muted, m-faint, m-raised, m-yellow, m-peach).

/// Mihon `AppTheme`. Raw values match the Android enum names, so a backup value maps one to one.
enum YKTheme: String, CaseIterable, Sendable {
    case defaultTheme = "DEFAULT"
    case monet = "MONET"
    case catppuccin = "CATPPUCCIN"
    case greenApple = "GREEN_APPLE"
    case lavender = "LAVENDER"
    case midnightDusk = "MIDNIGHT_DUSK"
    case nord = "NORD"
    case strawberryDaiquiri = "STRAWBERRY_DAIQUIRI"
    case tako = "TAKO"
    case tealTurquoise = "TEALTURQUOISE"
    case tidalWave = "TIDAL_WAVE"
    case yinYang = "YINYANG"
    case yotsuba = "YOTSUBA"
    case tokyoNight = "TOKYONIGHT"
    case monochrome = "MONOCHROME"

    /// The Mihon label (i18n base strings), in the app language.
    @MainActor var label: String {
        switch self {
        case .defaultTheme: return YKText("Default", key: "label_default")
        case .monet: return YKText("Dynamic", key: "theme_monet")
        case .catppuccin: return YKText("Catppuccin", key: "theme_catppuccin")
        case .greenApple: return YKText("Green Apple", key: "theme_greenapple")
        case .lavender: return YKText("Lavender", key: "theme_lavender")
        case .midnightDusk: return YKText("Midnight Dusk", key: "theme_midnightdusk")
        case .nord: return YKText("Nord", key: "theme_nord")
        case .strawberryDaiquiri: return YKText("Strawberry Daiquiri", key: "theme_strawberrydaiquiri")
        case .tako: return YKText("Tako", key: "theme_tako")
        case .tealTurquoise: return YKText("Teal & Turquoise", key: "theme_tealturquoise")
        case .tidalWave: return YKText("Tidal Wave", key: "theme_tidalwave")
        case .yinYang: return YKText("Yin & Yang", key: "theme_yinyang")
        case .yotsuba: return YKText("Yotsuba", key: "theme_yotsuba")
        case .tokyoNight: return YKText("Tokyo Night", key: "theme_tokyonight")
        case .monochrome: return YKText("Monochrome", key: "theme_monochrome")
        }
    }
}

/// Mihon `ThemeMode`. Raw values match the Android enum names.
enum YKAppearanceMode: String, CaseIterable, Sendable {
    case system = "SYSTEM"
    case light = "LIGHT"
    case dark = "DARK"

    @MainActor var label: String {
        switch self {
        case .system: return YKText("System", key: "theme_system")
        case .light: return YKText("Light", key: "theme_light")
        case .dark: return YKText("Dark", key: "theme_dark")
        }
    }
}

/// The selected palette, carried in the trait collection so UIKit re-resolves every dynamic color on a change.
enum YKThemeTrait: UITraitDefinition {
    static let defaultValue = "CATPPUCCIN"
}

/// Mihon `themeDarkAmoled`: black background and white text in the dark scheme.
enum YKTrueBlackTrait: UITraitDefinition {
    static let defaultValue = false
}

/// Every color a screen may use. One palette, built from the Mihon scheme of the selected theme.
struct YKPalette {
    enum Scheme: Sendable { case dark, light }

    let background: UIColor
    let mantle: UIColor
    let crust: UIColor
    let surface: UIColor
    let surfaceRaised: UIColor
    let raised: UIColor
    let border: UIColor
    let borderStrong: UIColor
    let text: UIColor
    let subtext: UIColor
    let muted: UIColor
    let faint: UIColor
    let accent: UIColor
    let accentInk: UIColor
    let accentSoft: UIColor
    let unread: UIColor
    let unreadInk: UIColor
    let downloaded: UIColor
    let downloadedInk: UIColor
    let download: UIColor
    let downloadInk: UIColor
    let warning: UIColor
    let destructive: UIColor
    let scrim: UIColor
    let reader: UIColor
    let shadow: UIColor

    /// The palette of a named theme. `.monet` has no fixed table; `YKTokens.palette(for:)` builds it from system colors.
    static func base(_ theme: YKTheme, _ scheme: Scheme) -> YKPalette {
        switch scheme {
        case .dark:
            switch theme {
            case .defaultTheme:
                return YKPalette(
                    background: YKHex.color(0x1B1B1F),
                    mantle: YKHex.color(0x1B1B1F),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x211F26),
                    surfaceRaised: YKHex.color(0x292730),
                    raised: YKHex.color(0x44464F),
                    border: YKHex.color(0x302E38),
                    borderStrong: YKHex.color(0x44464F),
                    text: YKHex.color(0xE3E2E6),
                    subtext: YKHex.color(0xC5C6D0),
                    muted: YKHex.color(0xC5C6D0),
                    faint: YKHex.color(0xC5C6D0, alpha: 0.62),
                    accent: YKHex.color(0xB0C6FF),
                    accentInk: YKHex.color(0x002D6E),
                    accentSoft: YKHex.color(0x00429B),
                    unread: YKHex.color(0xB0C6FF),
                    unreadInk: YKHex.color(0x002D6E),
                    downloaded: YKHex.color(0x7ADC77),
                    downloadedInk: YKHex.color(0x003909),
                    download: YKHex.color(0xB0C6FF),
                    downloadInk: YKHex.color(0x002D6E),
                    warning: YKHex.color(0x7ADC77),
                    destructive: YKHex.color(0xFFB4AB),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .catppuccin:
                return YKPalette(
                    background: YKHex.color(0x181825),
                    mantle: YKHex.color(0x181825),
                    crust: YKHex.color(0x11111B),
                    surface: YKHex.color(0x1E1E2E),
                    surfaceRaised: YKHex.color(0x1E1E2E),
                    raised: YKHex.color(0x45475A),
                    border: YKHex.color(0x313244),
                    borderStrong: YKHex.color(0x585B70),
                    text: YKHex.color(0xCDD6F4),
                    subtext: YKHex.color(0xBAC2DE),
                    muted: YKHex.color(0xA6ADC8),
                    faint: YKHex.color(0x7F849C),
                    accent: YKHex.color(0xCBA6F7),
                    accentInk: YKHex.color(0x11111B),
                    accentSoft: YKHex.color(0x313244),
                    unread: YKHex.color(0xB4BEFE),
                    unreadInk: YKHex.color(0x11111B),
                    downloaded: YKHex.color(0xA6E3A1),
                    downloadedInk: YKHex.color(0x11111B),
                    download: YKHex.color(0xFAB387),
                    downloadInk: YKHex.color(0x11111B),
                    warning: YKHex.color(0xF9E2AF),
                    destructive: YKHex.color(0xF38BA8),
                    scrim: YKHex.color(0x0B0B12, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .greenApple:
                return YKPalette(
                    background: YKHex.color(0x0F1510),
                    mantle: YKHex.color(0x0F1510),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x3F493F),
                    surfaceRaised: YKHex.color(0x262B26),
                    raised: YKHex.color(0x3F493F),
                    border: YKHex.color(0x313630),
                    borderStrong: YKHex.color(0x3F493F),
                    text: YKHex.color(0xDFE4DB),
                    subtext: YKHex.color(0xBECABC),
                    muted: YKHex.color(0xBECABC),
                    faint: YKHex.color(0xBECABC, alpha: 0.62),
                    accent: YKHex.color(0x7ADB8F),
                    accentInk: YKHex.color(0x003917),
                    accentSoft: YKHex.color(0x017737),
                    unread: YKHex.color(0x7ADB8F),
                    unreadInk: YKHex.color(0x003917),
                    downloaded: YKHex.color(0xFFB3AC),
                    downloadedInk: YKHex.color(0x680008),
                    download: YKHex.color(0x7ADB8F),
                    downloadInk: YKHex.color(0x003917),
                    warning: YKHex.color(0xFFB3AC),
                    destructive: YKHex.color(0xFFB4AB),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .lavender:
                return YKPalette(
                    background: YKHex.color(0x111129),
                    mantle: YKHex.color(0x111129),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x3D2F6B),
                    surfaceRaised: YKHex.color(0x241F41),
                    raised: YKHex.color(0x4A4453),
                    border: YKHex.color(0x282446),
                    borderStrong: YKHex.color(0x4A4453),
                    text: YKHex.color(0xE7E0EC),
                    subtext: YKHex.color(0xCBC3D6),
                    muted: YKHex.color(0xCBC3D6),
                    faint: YKHex.color(0xCBC3D6, alpha: 0.62),
                    accent: YKHex.color(0xA177FF),
                    accentInk: YKHex.color(0x3D0090),
                    accentSoft: YKHex.color(0x423271),
                    unread: YKHex.color(0xA177FF),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0xCDBDFF),
                    downloadedInk: YKHex.color(0x360096),
                    download: YKHex.color(0xA177FF),
                    downloadInk: YKHex.color(0x3D0090),
                    warning: YKHex.color(0xCDBDFF),
                    destructive: YKHex.color(0xFFB4AB),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .midnightDusk:
                return YKPalette(
                    background: YKHex.color(0x16151D),
                    mantle: YKHex.color(0x16151D),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x281624),
                    surfaceRaised: YKHex.color(0x2D1C2A),
                    raised: YKHex.color(0x49454F),
                    border: YKHex.color(0x2F1F2C),
                    borderStrong: YKHex.color(0x49454F),
                    text: YKHex.color(0xE5E1E5),
                    subtext: YKHex.color(0xD6C1C4),
                    muted: YKHex.color(0xD6C1C4),
                    faint: YKHex.color(0xD6C1C4, alpha: 0.62),
                    accent: YKHex.color(0xF02475),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0x66183C),
                    unread: YKHex.color(0xF02475),
                    unreadInk: YKHex.color(0x16151D),
                    downloaded: YKHex.color(0x55971C),
                    downloadedInk: YKHex.color(0x16151D),
                    download: YKHex.color(0xF02475),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x55971C),
                    destructive: YKHex.color(0xF2B8B5),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .nord:
                return YKPalette(
                    background: YKHex.color(0x2E3440),
                    mantle: YKHex.color(0x2E3440),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x414C5C),
                    surfaceRaised: YKHex.color(0x4E5766),
                    raised: YKHex.color(0x90939A),
                    border: YKHex.color(0x505968),
                    borderStrong: YKHex.color(0x90939A),
                    text: YKHex.color(0xECEFF4),
                    subtext: YKHex.color(0xECEFF4),
                    muted: YKHex.color(0xECEFF4),
                    faint: YKHex.color(0xECEFF4, alpha: 0.62),
                    accent: YKHex.color(0x88C0D0),
                    accentInk: YKHex.color(0x2E3440),
                    accentSoft: YKHex.color(0x506275),
                    unread: YKHex.color(0x81A1C1),
                    unreadInk: YKHex.color(0x2E3440),
                    downloaded: YKHex.color(0x5E81AC),
                    downloadedInk: YKHex.color(0x000000),
                    download: YKHex.color(0x88C0D0),
                    downloadInk: YKHex.color(0x2E3440),
                    warning: YKHex.color(0x5E81AC),
                    destructive: YKHex.color(0xF2B8B5),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .strawberryDaiquiri:
                return YKPalette(
                    background: YKHex.color(0x201A1A),
                    mantle: YKHex.color(0x201A1A),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x322727),
                    surfaceRaised: YKHex.color(0x3C2F2F),
                    raised: YKHex.color(0x594042),
                    border: YKHex.color(0x463737),
                    borderStrong: YKHex.color(0x594042),
                    text: YKHex.color(0xF7DCDD),
                    subtext: YKHex.color(0xE1BEC0),
                    muted: YKHex.color(0xE1BEC0),
                    faint: YKHex.color(0xE1BEC0, alpha: 0.62),
                    accent: YKHex.color(0xFFB2B8),
                    accentInk: YKHex.color(0x67001D),
                    accentSoft: YKHex.color(0x91002A),
                    unread: YKHex.color(0xED4A65),
                    unreadInk: YKHex.color(0x201A1A),
                    downloaded: YKHex.color(0xE8C08E),
                    downloadedInk: YKHex.color(0x201A1A),
                    download: YKHex.color(0xFFB2B8),
                    downloadInk: YKHex.color(0x67001D),
                    warning: YKHex.color(0xE8C08E),
                    destructive: YKHex.color(0xFFB4AB),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tako:
                return YKPalette(
                    background: YKHex.color(0x21212E),
                    mantle: YKHex.color(0x21212E),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x2A2A3C),
                    surfaceRaised: YKHex.color(0x303044),
                    raised: YKHex.color(0x49454F),
                    border: YKHex.color(0x36364D),
                    borderStrong: YKHex.color(0x49454F),
                    text: YKHex.color(0xE3E0F2),
                    subtext: YKHex.color(0xCBC4CE),
                    muted: YKHex.color(0xCBC4CE),
                    faint: YKHex.color(0xCBC4CE, alpha: 0.62),
                    accent: YKHex.color(0xF3B375),
                    accentInk: YKHex.color(0x38294E),
                    accentSoft: YKHex.color(0x5C4D4B),
                    unread: YKHex.color(0xF3B375),
                    unreadInk: YKHex.color(0x38294E),
                    downloaded: YKHex.color(0x66577E),
                    downloadedInk: YKHex.color(0xF3B375),
                    download: YKHex.color(0xF3B375),
                    downloadInk: YKHex.color(0x38294E),
                    warning: YKHex.color(0x66577E),
                    destructive: YKHex.color(0xF2B8B5),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tealTurquoise:
                return YKPalette(
                    background: YKHex.color(0x202125),
                    mantle: YKHex.color(0x202125),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x233133),
                    surfaceRaised: YKHex.color(0x28383A),
                    raised: YKHex.color(0x49454F),
                    border: YKHex.color(0x2F4244),
                    borderStrong: YKHex.color(0x49454F),
                    text: YKHex.color(0xDFDEDA),
                    subtext: YKHex.color(0xDFDEDA),
                    muted: YKHex.color(0xDFDEDA),
                    faint: YKHex.color(0xDFDEDA, alpha: 0.62),
                    accent: YKHex.color(0x40E0D0),
                    accentInk: YKHex.color(0x000000),
                    accentSoft: YKHex.color(0x18544E),
                    unread: YKHex.color(0x40E0D0),
                    unreadInk: YKHex.color(0x000000),
                    downloaded: YKHex.color(0xBF1F2F),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0x40E0D0),
                    downloadInk: YKHex.color(0x000000),
                    warning: YKHex.color(0xBF1F2F),
                    destructive: YKHex.color(0xF2B8B5),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tidalWave:
                return YKPalette(
                    background: YKHex.color(0x001C3B),
                    mantle: YKHex.color(0x001C3B),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x082B4B),
                    surfaceRaised: YKHex.color(0x093257),
                    raised: YKHex.color(0x49454F),
                    border: YKHex.color(0x0A3861),
                    borderStrong: YKHex.color(0x49454F),
                    text: YKHex.color(0xD5E3FF),
                    subtext: YKHex.color(0xBFC8CC),
                    muted: YKHex.color(0xBFC8CC),
                    faint: YKHex.color(0xBFC8CC, alpha: 0.62),
                    accent: YKHex.color(0x5ED4FC),
                    accentInk: YKHex.color(0x003544),
                    accentSoft: YKHex.color(0x004D61),
                    unread: YKHex.color(0x5ED4FC),
                    unreadInk: YKHex.color(0x003544),
                    downloaded: YKHex.color(0x92F7BC),
                    downloadedInk: YKHex.color(0x001C3B),
                    download: YKHex.color(0x5ED4FC),
                    downloadInk: YKHex.color(0x003544),
                    warning: YKHex.color(0x92F7BC),
                    destructive: YKHex.color(0xF2B8B5),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .yinYang:
                return YKPalette(
                    background: YKHex.color(0x1E1E1E),
                    mantle: YKHex.color(0x1E1E1E),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x313131),
                    surfaceRaised: YKHex.color(0x383838),
                    raised: YKHex.color(0x49454F),
                    border: YKHex.color(0x3F3F3F),
                    borderStrong: YKHex.color(0x49454F),
                    text: YKHex.color(0xE6E6E6),
                    subtext: YKHex.color(0xD1D1D1),
                    muted: YKHex.color(0xD1D1D1),
                    faint: YKHex.color(0xD1D1D1, alpha: 0.62),
                    accent: YKHex.color(0xFFFFFF),
                    accentInk: YKHex.color(0x5A5A5A),
                    accentSoft: YKHex.color(0x717171),
                    unread: YKHex.color(0xFFFFFF),
                    unreadInk: YKHex.color(0x5A5A5A),
                    downloaded: YKHex.color(0x000000),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0xFFFFFF),
                    downloadInk: YKHex.color(0x5A5A5A),
                    warning: YKHex.color(0x000000),
                    destructive: YKHex.color(0xF2B8B5),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .yotsuba:
                return YKPalette(
                    background: YKHex.color(0x211A18),
                    mantle: YKHex.color(0x211A18),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x332723),
                    surfaceRaised: YKHex.color(0x413531),
                    raised: YKHex.color(0x49454F),
                    border: YKHex.color(0x4C403D),
                    borderStrong: YKHex.color(0x49454F),
                    text: YKHex.color(0xEDE0DD),
                    subtext: YKHex.color(0xD8C2BC),
                    muted: YKHex.color(0xD8C2BC),
                    faint: YKHex.color(0xD8C2BC, alpha: 0.62),
                    accent: YKHex.color(0xFFB59D),
                    accentInk: YKHex.color(0x5F1600),
                    accentSoft: YKHex.color(0x862200),
                    unread: YKHex.color(0xFFB59D),
                    unreadInk: YKHex.color(0x5F1600),
                    downloaded: YKHex.color(0xD7C68D),
                    downloadedInk: YKHex.color(0x3A2F05),
                    download: YKHex.color(0xFFB59D),
                    downloadInk: YKHex.color(0x5F1600),
                    warning: YKHex.color(0xD7C68D),
                    destructive: YKHex.color(0xF2B8B5),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tokyoNight:
                return YKPalette(
                    background: YKHex.color(0x222436),
                    mantle: YKHex.color(0x222436),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x444A73),
                    surfaceRaised: YKHex.color(0x363B5D),
                    raised: YKHex.color(0x444A73),
                    border: YKHex.color(0x3F466F),
                    borderStrong: YKHex.color(0x444A73),
                    text: YKHex.color(0xC8D3F5),
                    subtext: YKHex.color(0x828BB8),
                    muted: YKHex.color(0x828BB8),
                    faint: YKHex.color(0x828BB8, alpha: 0.62),
                    accent: YKHex.color(0x82AAFF),
                    accentInk: YKHex.color(0x1B1D2B),
                    accentSoft: YKHex.color(0x444A73),
                    unread: YKHex.color(0x86E1FC),
                    unreadInk: YKHex.color(0x1B1D2B),
                    downloaded: YKHex.color(0xC099FF),
                    downloadedInk: YKHex.color(0x1B1D2B),
                    download: YKHex.color(0x82AAFF),
                    downloadInk: YKHex.color(0x1B1D2B),
                    warning: YKHex.color(0xC099FF),
                    destructive: YKHex.color(0xFF757F),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .monochrome:
                return YKPalette(
                    background: YKHex.color(0x000000),
                    mantle: YKHex.color(0x000000),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0x000000),
                    surfaceRaised: YKHex.color(0x000000),
                    raised: YKHex.color(0xFFFFFF),
                    border: YKHex.color(0x000000),
                    borderStrong: YKHex.color(0xFFFFFF),
                    text: YKHex.color(0xFFFFFF),
                    subtext: YKHex.color(0xFFFFFF),
                    muted: YKHex.color(0xFFFFFF),
                    faint: YKHex.color(0xFFFFFF, alpha: 0.62),
                    accent: YKHex.color(0xFFFFFF),
                    accentInk: YKHex.color(0x000000),
                    accentSoft: YKHex.color(0x777777),
                    unread: YKHex.color(0xFFFFFF),
                    unreadInk: YKHex.color(0x000000),
                    downloaded: YKHex.color(0x777777),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0xFFFFFF),
                    downloadInk: YKHex.color(0x000000),
                    warning: YKHex.color(0x777777),
                    destructive: YKHex.color(0xFFFFFF),
                    scrim: YKHex.color(0x000000, alpha: 0.8),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .monet:
                return base(.defaultTheme, .dark)
            }
        case .light:
            switch theme {
            case .defaultTheme:
                return YKPalette(
                    background: YKHex.color(0xFEFBFF),
                    mantle: YKHex.color(0xFEFBFF),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xF3EDF7),
                    surfaceRaised: YKHex.color(0xFCF7FF),
                    raised: YKHex.color(0xC5C6D0),
                    border: YKHex.color(0xFCF7FF),
                    borderStrong: YKHex.color(0xC5C6D0),
                    text: YKHex.color(0x1B1B1F),
                    subtext: YKHex.color(0x44464F),
                    muted: YKHex.color(0x44464F),
                    faint: YKHex.color(0x44464F, alpha: 0.62),
                    accent: YKHex.color(0x0058CA),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xD9E2FF),
                    unread: YKHex.color(0x0058CA),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x006E1B),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0x0058CA),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x006E1B),
                    destructive: YKHex.color(0xBA1A1A),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .catppuccin:
                return YKPalette(
                    background: YKHex.color(0xE6E9EF),
                    mantle: YKHex.color(0xE6E9EF),
                    crust: YKHex.color(0xDCE0E8),
                    surface: YKHex.color(0xEFF1F5),
                    surfaceRaised: YKHex.color(0xEFF1F5),
                    raised: YKHex.color(0xBCC0CC),
                    border: YKHex.color(0xCDD0DA),
                    borderStrong: YKHex.color(0xACB0BE),
                    text: YKHex.color(0x4C4F69),
                    subtext: YKHex.color(0x5C5F77),
                    muted: YKHex.color(0x6C6F85),
                    faint: YKHex.color(0x8C8FA1),
                    accent: YKHex.color(0x8839EF),
                    accentInk: YKHex.color(0xDCE0E8),
                    accentSoft: YKHex.color(0xCDD0DA),
                    unread: YKHex.color(0x7287FD),
                    unreadInk: YKHex.color(0xDCE0E8),
                    downloaded: YKHex.color(0x40A02B),
                    downloadedInk: YKHex.color(0xDCE0E8),
                    download: YKHex.color(0xFE640B),
                    downloadInk: YKHex.color(0xDCE0E8),
                    warning: YKHex.color(0xDF8E1D),
                    destructive: YKHex.color(0xD20F39),
                    scrim: YKHex.color(0x3C3F51, alpha: 0.67),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .greenApple:
                return YKPalette(
                    background: YKHex.color(0xF6FBF2),
                    mantle: YKHex.color(0xF6FBF2),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xDAE6D7),
                    surfaceRaised: YKHex.color(0xE4EAE1),
                    raised: YKHex.color(0xBECABC),
                    border: YKHex.color(0xDFE4DB),
                    borderStrong: YKHex.color(0xBECABC),
                    text: YKHex.color(0x181D18),
                    subtext: YKHex.color(0x3F493F),
                    muted: YKHex.color(0x3F493F),
                    faint: YKHex.color(0x3F493F, alpha: 0.62),
                    accent: YKHex.color(0x005927),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0x97F7A9),
                    unread: YKHex.color(0x005927),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x9D0012),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0x005927),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x9D0012),
                    destructive: YKHex.color(0xBA1A1A),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .lavender:
                return YKPalette(
                    background: YKHex.color(0xEDE2FF),
                    mantle: YKHex.color(0xEDE2FF),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xE4D5F8),
                    surfaceRaised: YKHex.color(0xEADCFD),
                    raised: YKHex.color(0xCBC3D6),
                    border: YKHex.color(0xEEE2FF),
                    borderStrong: YKHex.color(0xCBC3D6),
                    text: YKHex.color(0x1D1A22),
                    subtext: YKHex.color(0x4A4453),
                    muted: YKHex.color(0x4A4453),
                    faint: YKHex.color(0x4A4453, alpha: 0.62),
                    accent: YKHex.color(0x6D41C8),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xC9B0E6),
                    unread: YKHex.color(0x7B46AF),
                    unreadInk: YKHex.color(0xEDE2FF),
                    downloaded: YKHex.color(0xEDE2FF),
                    downloadedInk: YKHex.color(0x7B46AF),
                    download: YKHex.color(0x6D41C8),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0xEDE2FF),
                    destructive: YKHex.color(0xBA1A1A),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .midnightDusk:
                return YKPalette(
                    background: YKHex.color(0xFFFBFF),
                    mantle: YKHex.color(0xFFFBFF),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xF9E6F1),
                    surfaceRaised: YKHex.color(0xFCF3F8),
                    raised: YKHex.color(0xCAC4D0),
                    border: YKHex.color(0xFEF9FC),
                    borderStrong: YKHex.color(0xCAC4D0),
                    text: YKHex.color(0x1C1B1F),
                    subtext: YKHex.color(0x524346),
                    muted: YKHex.color(0x524346),
                    faint: YKHex.color(0x524346, alpha: 0.62),
                    accent: YKHex.color(0xBB0054),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xEFBAD4),
                    unread: YKHex.color(0xBB0054),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x006638),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0xBB0054),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x006638),
                    destructive: YKHex.color(0xB3261E),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .nord:
                return YKPalette(
                    background: YKHex.color(0xECEFF4),
                    mantle: YKHex.color(0xECEFF4),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xDAE0EA),
                    surfaceRaised: YKHex.color(0xE9EDF3),
                    raised: YKHex.color(0xD8DEE9),
                    border: YKHex.color(0xF2F4F8),
                    borderStrong: YKHex.color(0xD8DEE9),
                    text: YKHex.color(0x2E3440),
                    subtext: YKHex.color(0x2E3440),
                    muted: YKHex.color(0x2E3440),
                    faint: YKHex.color(0x2E3440, alpha: 0.62),
                    accent: YKHex.color(0x5E81AC),
                    accentInk: YKHex.color(0x000000),
                    accentSoft: YKHex.color(0x91B4D7),
                    unread: YKHex.color(0x81A1C1),
                    unreadInk: YKHex.color(0x2E3440),
                    downloaded: YKHex.color(0x88C0D0),
                    downloadedInk: YKHex.color(0x2E3440),
                    download: YKHex.color(0x5E81AC),
                    downloadInk: YKHex.color(0x000000),
                    warning: YKHex.color(0x88C0D0),
                    destructive: YKHex.color(0xB3261E),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .strawberryDaiquiri:
                return YKPalette(
                    background: YKHex.color(0xFAFAFA),
                    mantle: YKHex.color(0xFAFAFA),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xF6EAED),
                    surfaceRaised: YKHex.color(0xFFF0F0),
                    raised: YKHex.color(0xE1BEC0),
                    border: YKHex.color(0xFFFFFF),
                    borderStrong: YKHex.color(0xE1BEC0),
                    text: YKHex.color(0x261819),
                    subtext: YKHex.color(0x594042),
                    muted: YKHex.color(0x594042),
                    faint: YKHex.color(0x594042, alpha: 0.62),
                    accent: YKHex.color(0xA10833),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xD53855),
                    unread: YKHex.color(0xA10833),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x5F441D),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0xA10833),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x5F441D),
                    destructive: YKHex.color(0xBA1A1A),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tako:
                return YKPalette(
                    background: YKHex.color(0xF7F5FF),
                    mantle: YKHex.color(0xF7F5FF),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xE8E0EB),
                    surfaceRaised: YKHex.color(0xEEE6F1),
                    raised: YKHex.color(0xCAC4D0),
                    border: YKHex.color(0xF7EEFA),
                    borderStrong: YKHex.color(0xCAC4D0),
                    text: YKHex.color(0x1B1B22),
                    subtext: YKHex.color(0x49454E),
                    muted: YKHex.color(0x49454E),
                    faint: YKHex.color(0x49454E, alpha: 0.62),
                    accent: YKHex.color(0x66577E),
                    accentInk: YKHex.color(0xF3B375),
                    accentSoft: YKHex.color(0xC8BED0),
                    unread: YKHex.color(0x66577E),
                    unreadInk: YKHex.color(0xF3B375),
                    downloaded: YKHex.color(0xF3B375),
                    downloadedInk: YKHex.color(0x574360),
                    download: YKHex.color(0x66577E),
                    downloadInk: YKHex.color(0xF3B375),
                    warning: YKHex.color(0xF3B375),
                    destructive: YKHex.color(0xB3261E),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tealTurquoise:
                return YKPalette(
                    background: YKHex.color(0xFAFAFA),
                    mantle: YKHex.color(0xFAFAFA),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xEBF3F1),
                    surfaceRaised: YKHex.color(0xF0F8F6),
                    raised: YKHex.color(0xCAC4D0),
                    border: YKHex.color(0xF7FFFD),
                    borderStrong: YKHex.color(0xCAC4D0),
                    text: YKHex.color(0x050505),
                    subtext: YKHex.color(0x050505),
                    muted: YKHex.color(0x050505),
                    faint: YKHex.color(0x050505, alpha: 0.62),
                    accent: YKHex.color(0x008080),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xCFE5E4),
                    unread: YKHex.color(0x008080),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0xFF7F7F),
                    downloadedInk: YKHex.color(0x000000),
                    download: YKHex.color(0x008080),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0xFF7F7F),
                    destructive: YKHex.color(0xB3261E),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tidalWave:
                return YKPalette(
                    background: YKHex.color(0xFDFBFF),
                    mantle: YKHex.color(0xFDFBFF),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xE8EFF5),
                    surfaceRaised: YKHex.color(0xEDF4FA),
                    raised: YKHex.color(0xCAC4D0),
                    border: YKHex.color(0xF5FAFF),
                    borderStrong: YKHex.color(0xCAC4D0),
                    text: YKHex.color(0x001C3B),
                    subtext: YKHex.color(0x40484C),
                    muted: YKHex.color(0x40484C),
                    faint: YKHex.color(0x40484C, alpha: 0.62),
                    accent: YKHex.color(0x006780),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0x9AE1FF),
                    unread: YKHex.color(0x006780),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x92F7BC),
                    downloadedInk: YKHex.color(0x001C3B),
                    download: YKHex.color(0x006780),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x92F7BC),
                    destructive: YKHex.color(0xB3261E),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .yinYang:
                return YKPalette(
                    background: YKHex.color(0xFDFDFD),
                    mantle: YKHex.color(0xFDFDFD),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xE8E8E8),
                    surfaceRaised: YKHex.color(0xECECEC),
                    raised: YKHex.color(0xCAC4D0),
                    border: YKHex.color(0xEFEFEF),
                    borderStrong: YKHex.color(0xCAC4D0),
                    text: YKHex.color(0x222222),
                    subtext: YKHex.color(0x515151),
                    muted: YKHex.color(0x515151),
                    faint: YKHex.color(0x515151, alpha: 0.62),
                    accent: YKHex.color(0x000000),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xDDDDDD),
                    unread: YKHex.color(0x000000),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0xFFFFFF),
                    downloadedInk: YKHex.color(0x000000),
                    download: YKHex.color(0x000000),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0xFFFFFF),
                    destructive: YKHex.color(0xB3261E),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .yotsuba:
                return YKPalette(
                    background: YKHex.color(0xFCFCFC),
                    mantle: YKHex.color(0xFCFCFC),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xF6EBE7),
                    surfaceRaised: YKHex.color(0xFAF4F2),
                    raised: YKHex.color(0xCAC4D0),
                    border: YKHex.color(0xFBF6F4),
                    borderStrong: YKHex.color(0xCAC4D0),
                    text: YKHex.color(0x211A18),
                    subtext: YKHex.color(0x53433F),
                    muted: YKHex.color(0x53433F),
                    faint: YKHex.color(0x53433F, alpha: 0.62),
                    accent: YKHex.color(0xAE3200),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xEBCDC2),
                    unread: YKHex.color(0xAE3200),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x6B5E2F),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0xAE3200),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x6B5E2F),
                    destructive: YKHex.color(0xB3261E),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .tokyoNight:
                return YKPalette(
                    background: YKHex.color(0xE1E2E7),
                    mantle: YKHex.color(0xE1E2E7),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xC4C8DA),
                    surfaceRaised: YKHex.color(0xC4C8DA),
                    raised: YKHex.color(0xA8AECB),
                    border: YKHex.color(0xA1A6C5),
                    borderStrong: YKHex.color(0xA8AECB),
                    text: YKHex.color(0x3760BF),
                    subtext: YKHex.color(0x6172B0),
                    muted: YKHex.color(0x6172B0),
                    faint: YKHex.color(0x6172B0, alpha: 0.62),
                    accent: YKHex.color(0x2E7DE9),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0xA9C6D3),
                    unread: YKHex.color(0x007197),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x9854F1),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0x2E7DE9),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x9854F1),
                    destructive: YKHex.color(0xF52A65),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .monochrome:
                return YKPalette(
                    background: YKHex.color(0xFFFFFF),
                    mantle: YKHex.color(0xFFFFFF),
                    crust: YKHex.color(0x000000),
                    surface: YKHex.color(0xFFFFFF),
                    surfaceRaised: YKHex.color(0xFFFFFF),
                    raised: YKHex.color(0x000000),
                    border: YKHex.color(0xFFFFFF),
                    borderStrong: YKHex.color(0x000000),
                    text: YKHex.color(0x000000),
                    subtext: YKHex.color(0x000000),
                    muted: YKHex.color(0x000000),
                    faint: YKHex.color(0x000000, alpha: 0.62),
                    accent: YKHex.color(0x000000),
                    accentInk: YKHex.color(0xFFFFFF),
                    accentSoft: YKHex.color(0x888888),
                    unread: YKHex.color(0x000000),
                    unreadInk: YKHex.color(0xFFFFFF),
                    downloaded: YKHex.color(0x888888),
                    downloadedInk: YKHex.color(0xFFFFFF),
                    download: YKHex.color(0x000000),
                    downloadInk: YKHex.color(0xFFFFFF),
                    warning: YKHex.color(0x888888),
                    destructive: YKHex.color(0x000000),
                    scrim: YKHex.color(0x000000, alpha: 0.7),
                    reader: .black,
                    shadow: YKHex.color(0x000000, alpha: 0.5))
            case .monet:
                return base(.defaultTheme, .light)
            }
        }
    }

    /// The dark scheme with the Mihon truth-black overlay (`BaseColorScheme.getColorScheme`).
    var trueBlack: YKPalette {
        YKPalette(
            background: .black,
            mantle: .black,
            crust: YKHex.color(0x0C0C0C),
            surface: YKHex.color(0x0C0C0C),
            surfaceRaised: YKHex.color(0x131313),
            raised: raised,
            border: YKHex.color(0x1B1B1B),
            borderStrong: borderStrong,
            text: .white,
            subtext: subtext,
            muted: muted,
            faint: faint,
            accent: accent,
            accentInk: accentInk,
            accentSoft: accentSoft,
            unread: unread,
            unreadInk: unreadInk,
            downloaded: downloaded,
            downloadedInk: downloadedInk,
            download: download,
            downloadInk: downloadInk,
            warning: warning,
            destructive: destructive,
            scrim: scrim,
            reader: reader,
            shadow: shadow)
    }
}

/// Builds one fixed color from a `0xRRGGBB` value. The palette tables use it; screens use `YKTokens`.
enum YKHex {
    static func color(_ value: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: alpha)
    }
}

