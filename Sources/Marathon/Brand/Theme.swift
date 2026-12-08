import CoreText
@_exported import DateoTokens
import SwiftUI
import UIKit

// The dateo Design System (shared by every dateo product), applied natively:
// colour tokens with their light and dark values, IBM Plex type, radii and
// spacing, all from the DateoTokens package (generated from the guide's tokens.json).
// Never hard-code a colour, a size or a duration; take it from here or from `Dateo`.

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

    // The frame (bottom navigation and the More menu), dark in both themes
    static let navBg = Dateo.navBg
    static let navFg = Dateo.navFg
    static let navFgActive = Dateo.navFgActive
    static let navHover = Dateo.navHover
    static let navSection = Dateo.navSection

    // Charts: agents use chart-1 … chart-8 as their identity colours everywhere.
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

    // Radii and sizes
    static let radiusSm = Dateo.radiusSm
    static let radiusMd = Dateo.radiusMd
    static let radiusLg = Dateo.radiusLg
    /// Smallest hit area on touch screens (`target-touch`).
    static let targetTouch = Dateo.targetTouch
    /// Smallest list row on touch screens (`row-h-touch`).
    static let rowHTouch = Dateo.rowHTouch
    /// StatusBadge height (the guide's literal 22 px; a `badge-h` token is proposed).
    static let badgeH: CGFloat = 22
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

    /// The Sans face for a CSS weight (400, 500, 600).
    static func face(_ weight: Int) -> String {
        weight >= 600 ? semibold : weight >= 500 ? medium : regular
    }

    /// A dateo text style at another of the three weights (a Panel title is `body` 600,
    /// a StatusBadge `caption` 500), scaled with Dynamic Type.
    static func uiFont(_ style: DateoTextStyle, weight: Int? = nil) -> UIFont {
        guard let weight else { return UIFont.dateo(style) }
        let base = UIFont(name: face(weight), size: style.size) ?? .systemFont(ofSize: style.size)
        return UIFontMetrics(forTextStyle: style.uiTextStyleForMetrics).scaledFont(for: base)
    }
}

extension DateoTextStyle {
    var uiTextStyleForMetrics: UIFont.TextStyle {
        switch textStyle {
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .caption: return .caption1
        default: return .body
        }
    }
}

extension Font {
    /// A dateo text style at one of the three weights, in IBM Plex Sans, scaled with Dynamic Type.
    static func dateo(_ style: DateoTextStyle, weight: Int) -> Font {
        .custom(Plex.face(weight), size: style.size, relativeTo: style.textStyle)
    }

    /// Text inputs: `font-size-input-touch` (16 pt), so typing is never smaller than the label.
    static let input = Font.custom(Plex.regular, size: Dateo.fontSizeInputTouch, relativeTo: .body)
    /// Inputs that take a technical value (an address, a token): IBM Plex Mono at 16 pt.
    static let inputMono = Font.custom(Plex.mono, size: Dateo.fontSizeInputTouch, relativeTo: .body)
}

extension View {
    /// A dateo text style at another weight, with its line height.
    func dateoText(_ style: DateoTextStyle, weight: Int) -> some View {
        font(.dateo(style, weight: weight)).lineSpacing(max(0, style.lineHeight - style.size))
    }

    /// A Panel (Card) title: `body` at 600 (Panel card, decided 2026-12-08).
    func panelTitle() -> some View {
        dateoText(.body, weight: 600).foregroundStyle(Theme.fg)
    }

    /// An input's text: 16 pt, Sans or (for technical values) Mono.
    func inputText(mono: Bool = false) -> some View {
        font(mono ? .inputMono : .input)
    }
}

// MARK: - Motion

enum Motion {
    /// An ease-ui animation of a token duration, or none under reduced motion.
    static func ui(_ duration: TimeInterval, reduce: Bool) -> Animation? {
        reduce ? nil : Dateo.easeUI(duration: duration)
    }
}

// MARK: - Appearance of the UIKit parts SwiftUI uses

enum Appearance {
    static func apply() {
        Plex.register()

        // The top bar (Mobile 3.1): `bg-surface`, a 1 px `border` below, the title in
        // `section-title` and `fg`; never large titles.
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(Theme.bgSurface)
        bar.shadowColor = UIColor(Theme.border)
        bar.titleTextAttributes = [.foregroundColor: UIColor(Theme.fg), .font: UIFont.dateo(.sectionTitle)]
        bar.largeTitleTextAttributes = [.foregroundColor: UIColor(Theme.fg), .font: UIFont.dateo(.pageTitle)]
        let button = UIBarButtonItemAppearance()
        button.normal.titleTextAttributes = [.foregroundColor: UIColor(Theme.brand), .font: UIFont.dateo(.label)]
        bar.buttonAppearance = button
        bar.backButtonAppearance = button
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar
        UINavigationBar.appearance().tintColor = UIColor(Theme.brand)

        UISegmentedControl.appearance().setTitleTextAttributes([.font: UIFont.dateo(.label)], for: .normal)
    }
}

extension View {
    /// Every screen: page ground, Plex body text, the brand tint, and the top bar on
    /// `bg-surface` with its title inline in `section-title`.
    func dateoScreen() -> some View {
        self
            .dateoText(.body)
            .foregroundStyle(Theme.fg)
            .tint(Theme.brand)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bgSurface, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }

    /// A List on the page ground (rows: `.dateoRow()`).
    /// Plain style: the system's inset-grouped sections take a ~26 pt radius on iOS 26
    /// that no setting changes; rows run full width on `bg-surface` with `border` lines.
    func dateoList() -> some View {
        self
            .listStyle(.plain)
            .listSectionSeparator(.hidden)
            .scrollContentBackground(.hidden)
            .background(Theme.bgPage)
            .environment(\.defaultMinListRowHeight, Theme.rowHTouch)
    }

    /// A list row or section on the working surface.
    func dateoRow() -> some View {
        listRowBackground(Theme.bgSurface)
            .listRowInsets(EdgeInsets(top: Dateo.space1, leading: Dateo.space4, bottom: Dateo.space1, trailing: Dateo.space4))
            .listRowSeparatorTint(Theme.border)
            .listSectionSeparator(.hidden)
    }

    /// A list section's header: sentence case, full width on the given ground, so a
    /// pinned header covers the rows under it.
    func dateoHeader(ground: Color = Theme.bgPage) -> some View {
        self
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Dateo.space4)
            .padding(.top, Dateo.space4)
            .padding(.bottom, Dateo.space2)
            .background(ground)
            .listRowInsets(EdgeInsets())
    }

    /// Full-screen phone tasks (a conversation, the terminal, a request) hide the bottom navigation.
    func hidesBottomNavigation() -> some View {
        modifier(FullScreenTask())
    }
}

private struct FullScreenTask: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.tab) private var tab
    @State private var counted = false

    func body(content: Content) -> some View {
        content
            .onAppear { if !counted { counted = true; model.fullScreenTasks[tab, default: 0] += 1 } }
            .onDisappear {
                if counted { counted = false; model.fullScreenTasks[tab] = max(0, model.fullScreenTasks[tab, default: 0] - 1) }
            }
    }
}

extension EnvironmentValues {
    /// The bottom-navigation destination a view belongs to.
    @Entry var tab: Tab = .inbox
}

extension ToolbarContent {
    /// Toolbar items without the iOS 26 glass capsule: icons stand on the top bar.
    /// Older SDKs (Xcode 16, Swift 6.1) have no glass and no such modifier.
    @ToolbarContentBuilder func noGlass() -> some ToolbarContent {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
