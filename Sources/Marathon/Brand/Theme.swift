import CoreText
import SwiftUI
import UIKit

// The dateo Design System (shared by every dateo product), applied natively:
// colour tokens with their light and dark values, IBM Plex type, radii and
// spacing. Never hard-code a colour; take it from here.

extension Color {
    /// A token with its light and dark value (tokens.json).
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Theme {
    // Surfaces
    static let bgPage = Color(light: 0xF4F6F9, dark: 0x0D121C)
    static let bgSurface = Color(light: 0xFFFFFF, dark: 0x141A26)
    static let bgSubtle = Color(light: 0xEEF1F5, dark: 0x1A2130)
    static let bgSunken = Color(light: 0xE6EAF0, dark: 0x0A0E16)
    static let bgHover = Color(light: 0xEAF0F8, dark: 0x1E2738)
    static let bgSelected = Color(light: 0xE2ECFC, dark: 0x1B2C4B)
    static let border = Color(light: 0xDBE0E7, dark: 0x283143)
    static let borderStrong = Color(light: 0xAEB7C4, dark: 0x3E4A60)
    static let controlBorder = Color(light: 0x7C8696, dark: 0x6A778E)

    // Text
    static let fg = Color(light: 0x121823, dark: 0xE8ECF2)
    static let fgMuted = Color(light: 0x465163, dark: 0xB3BDCB)
    static let fgSubtle = Color(light: 0x5F6A7B, dark: 0x8D98AA)

    // Brand
    static let brand = Color(light: 0x1F5FD1, dark: 0x5C95F2)
    static let brandHover = Color(light: 0x184EA9, dark: 0x7EABF5)
    static let brandInk = Color(light: 0xFFFFFF, dark: 0x0A1222)
    static let brandSoft = Color(light: 0xE5EEFC, dark: 0x18294A)

    // State
    static let success = Color(light: 0x1B7A44, dark: 0x4CC27F)
    static let successSoft = Color(light: 0xE4F4EA, dark: 0x123222)
    static let warning = Color(light: 0x9A5800, dark: 0xE5A740)
    static let warningSoft = Color(light: 0xFCF1DD, dark: 0x3A2A10)
    static let danger = Color(light: 0xC0302A, dark: 0xF2726A)
    static let dangerSoft = Color(light: 0xFCE9E7, dark: 0x3D1816)

    // The frame (top bar), dark in both themes
    static let navBg = Color(light: 0x0F1724, dark: 0x090D15)
    static let navFg = Color(light: 0xC5CEDB, dark: 0xC5CEDB)
    static let navFgActive = Color(light: 0xFFFFFF, dark: 0xFFFFFF)

    // Charts: agents use chart-1 … chart-5 as their identity colours everywhere.
    static let chart: [Color] = [
        Color(light: 0x1F5FD1, dark: 0x5C95F2), Color(light: 0x0F9384, dark: 0x3CC7B4),
        Color(light: 0xD17B00, dark: 0xF0A536), Color(light: 0xB83D84, dark: 0xE27AB8),
        Color(light: 0x5A6FD6, dark: 0x8FA0F0), Color(light: 0x5C8A22, dark: 0x93C45A),
        Color(light: 0xC4573A, dark: 0xEE8C70), Color(light: 0x7B8798, dark: 0x9AA6B8),
    ]
    static let chartGrid = Color(light: 0xE6EAF0, dark: 0x222B3B)

    /// The agent's identity colour: agent N is `chart-N` (web UI, TUI and tmux do the same).
    static func agentColor(_ agent: String) -> Color {
        chart[agentIndex(agent) - 1]
    }

    /// 1…8, as the web UI counts: ((trailing number − 1) mod 8) + 1, or 8 without a number.
    static func agentIndex(_ agent: String) -> Int {
        let digits = agent.reversed().prefix { $0.isNumber }
        guard let n = Int(String(digits.reversed())), n > 0 else { return 8 }
        return ((n - 1) % 8) + 1
    }

    // Radii and spacing (4 px steps)
    static let radiusSm: CGFloat = 4
    static let radiusMd: CGFloat = 6
    static let radiusLg: CGFloat = 10
    static func space(_ n: Int) -> CGFloat { CGFloat(n) * 4 }
    /// Smallest hit area on touch screens (`target-touch`).
    static let targetTouch: CGFloat = 44
}

// MARK: - Tone (StatusBadge)

/// State colours; colour is never the only signal, every badge has a word.
enum Tone {
    case neutral, info, success, warning, danger

    var fg: Color {
        switch self {
        case .neutral: return Theme.fgMuted
        case .info: return Theme.brand
        case .success: return Theme.success
        case .warning: return Theme.warning
        case .danger: return Theme.danger
        }
    }

    var soft: Color {
        switch self {
        case .neutral: return Theme.bgSubtle
        case .info: return Theme.brandSoft
        case .success: return Theme.successSoft
        case .warning: return Theme.warningSoft
        case .danger: return Theme.dangerSoft
        }
    }
}

// MARK: - Type: IBM Plex Sans for the interface, IBM Plex Mono for data

enum Plex {
    static let regular = "IBMPlexSans"
    static let medium = "IBMPlexSans-Medm"
    static let semibold = "IBMPlexSans-SmBld"
    static let mono = "IBMPlexMono"
    static let monoMedium = "IBMPlexMono-Medm"

    /// Registers the bundled fonts once, at launch.
    static func register() {
        let files = ["IBMPlexSans-Regular", "IBMPlexSans-Medium", "IBMPlexSans-SemiBold", "IBMPlexMono-Regular", "IBMPlexMono-Medium"]
        for f in files {
            guard let url = Bundle.module.url(forResource: f, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.module.url(forResource: f, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static func uiFont(_ name: String, _ size: CGFloat, relativeTo style: UIFont.TextStyle = .body) -> UIFont {
        let base = UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}

extension Font {
    /// The dateo text styles, scaled for the phone (touch type is a step larger
    /// than the desktop console's) and with Dynamic Type.
    static let pageTitle = Font.custom(Plex.semibold, size: 22, relativeTo: .title2)
    static let sectionTitle = Font.custom(Plex.semibold, size: 17, relativeTo: .headline)
    static let objectTitle = Font.custom(Plex.semibold, size: 18, relativeTo: .title3)
    static let bodyText = Font.custom(Plex.regular, size: 16, relativeTo: .body)
    static let tableText = Font.custom(Plex.regular, size: 15, relativeTo: .subheadline)
    static let labelText = Font.custom(Plex.medium, size: 14, relativeTo: .subheadline)
    static let tableMedium = Font.custom(Plex.medium, size: 15, relativeTo: .subheadline)
    static let captionText = Font.custom(Plex.regular, size: 13, relativeTo: .caption)
    static let kpi = Font.custom(Plex.semibold, size: 28, relativeTo: .title)
    static let data = Font.custom(Plex.mono, size: 13.5, relativeTo: .footnote)
    static let dataSmall = Font.custom(Plex.mono, size: 12, relativeTo: .caption)
}

// MARK: - Appearance of the UIKit parts SwiftUI uses

enum Appearance {
    static func apply() {
        Plex.register()

        // The top bar is the frame: `nav-bg` in both themes, as on the web.
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(Theme.navBg)
        bar.shadowColor = .clear
        bar.titleTextAttributes = [.foregroundColor: UIColor.white, .font: Plex.uiFont(Plex.semibold, 17, relativeTo: .headline)]
        bar.largeTitleTextAttributes = [.foregroundColor: UIColor.white, .font: Plex.uiFont(Plex.semibold, 28, relativeTo: .largeTitle)]
        let button = UIBarButtonItemAppearance()
        button.normal.titleTextAttributes = [.foregroundColor: UIColor(Theme.navFg), .font: Plex.uiFont(Plex.medium, 16)]
        bar.buttonAppearance = button
        bar.backButtonAppearance = button
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar
        UINavigationBar.appearance().tintColor = UIColor(Theme.navFg)

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(Theme.bgSurface)
        for layout in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            layout.normal.titleTextAttributes = [.font: Plex.uiFont(Plex.medium, 11), .foregroundColor: UIColor(Theme.fgMuted)]
            layout.normal.iconColor = UIColor(Theme.fgMuted)
            layout.selected.titleTextAttributes = [.font: Plex.uiFont(Plex.medium, 11), .foregroundColor: UIColor(Theme.brand)]
            layout.selected.iconColor = UIColor(Theme.brand)
            layout.normal.badgeBackgroundColor = UIColor(Theme.warning)
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        UISegmentedControl.appearance().setTitleTextAttributes([.font: Plex.uiFont(Plex.medium, 14)], for: .normal)
    }
}

extension View {
    /// Every screen: page ground, Plex body text, the brand tint, and the dark
    /// frame bar with light status bar text.
    func dateoScreen() -> some View {
        self
            .font(.bodyText)
            .foregroundStyle(Theme.fg)
            .tint(Theme.brand)
            .toolbarBackground(Theme.navBg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }

    /// A List on the page ground (rows: `.dateoRow()`).
    func dateoList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.bgPage)
    }

    /// A list row or section on the working surface.
    func dateoRow() -> some View {
        listRowBackground(Theme.bgSurface)
    }
}
