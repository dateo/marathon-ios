import CoreText
import DateoTokens
import SwiftUI
import UIKit

// The dateo Design System (shared by every dateo product), applied natively:
// colour tokens with their light and dark values, IBM Plex type, radii and
// spacing, all from the DateoTokens package (generated from the guide's tokens.json).
// Never hard-code a colour; take it from here.

enum Theme {
    // Surfaces
    static let bgPage = Dateo.bgPage
    static let bgSurface = Dateo.bgSurface
    static let bgSubtle = Dateo.bgSubtle
    static let bgSunken = Dateo.bgSunken
    static let bgHover = Dateo.bgHover
    static let bgSelected = Dateo.bgSelected
    static let border = Dateo.border
    static let borderStrong = Dateo.borderStrong
    static let controlBorder = Dateo.controlBorder

    // Text
    static let fg = Dateo.fg
    static let fgMuted = Dateo.fgMuted
    static let fgSubtle = Dateo.fgSubtle

    // Brand
    static let brand = Dateo.brand
    static let brandHover = Dateo.brandHover
    static let brandInk = Dateo.brandInk
    static let brandSoft = Dateo.brandSoft

    // State
    static let success = Dateo.success
    static let successSoft = Dateo.successSoft
    static let warning = Dateo.warning
    static let warningSoft = Dateo.warningSoft
    static let danger = Dateo.danger
    static let dangerSoft = Dateo.dangerSoft

    // The frame (top bar), dark in both themes
    static let navBg = Dateo.navBg
    static let navFg = Dateo.navFg
    static let navFgActive = Dateo.navFgActive

    // Charts: agents use chart-1 … chart-5 as their identity colours everywhere.
    static let chart: [Color] = Dateo.chart
    static let chartGrid = Dateo.chartGrid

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
    static let radiusSm = Dateo.radiusSm
    static let radiusMd = Dateo.radiusMd
    static let radiusLg = Dateo.radiusLg
    static func space(_ n: Int) -> CGFloat { CGFloat(n) * 4 }
    /// Smallest hit area on touch screens (`target-touch`).
    static let targetTouch = Dateo.targetTouch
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

    /// Registers IBM Plex from the DateoTokens package once, at launch.
    static func register() {
        Dateo.registerFonts()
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
