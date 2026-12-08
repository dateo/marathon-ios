// Generated from tokens.json by dateo-ui scripts/build.mjs. Do not edit.
// The dateo Design System tokens for SwiftUI and UIKit: colours with their light and dark
// values, spacing, radii, sizes, motion and the text styles.

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public enum Dateo {
    /// The version of the dateo packages these tokens belong to.
    public static let version = "0.1.2"

    // MARK: Colours (tokens.json › color)
    /// `bg-page`: Page background behind cards and tables.
    public static let bgPage = Color(dateoLight: 0xF4F6F9, dark: 0x0D121C)
    /// `bg-surface`: Cards, tables, side sheet, popovers: the main working surface.
    public static let bgSurface = Color(dateoLight: 0xFFFFFF, dark: 0x141A26)
    /// `bg-subtle`: Table header, toolbar, read-only fields, zebra rows.
    public static let bgSubtle = Color(dateoLight: 0xEEF1F5, dark: 0x1A2130)
    /// `bg-sunken`: Inputs on a subtle ground, code and raw values, skeletons.
    public static let bgSunken = Color(dateoLight: 0xE6EAF0, dark: 0x0A0E16)
    /// `bg-hover`: Row and menu-item hover.
    public static let bgHover = Color(dateoLight: 0xEAF0F8, dark: 0x1E2738)
    /// `bg-selected`: Selected row, active tab ground, chosen option.
    public static let bgSelected = Color(dateoLight: 0xE2ECFC, dark: 0x1B2C4B)
    /// `border`: Card, table and control borders; 1px hairlines.
    public static let border = Color(dateoLight: 0xDBE0E7, dark: 0x283143)
    /// `border-strong`: Control borders on hover, dividers that must survive zebra rows.
    public static let borderStrong = Color(dateoLight: 0xAEB7C4, dark: 0x3E4A60)
    /// `control-border`: Boundary of inputs, pickers, selects, switches, segmented controls and default buttons (CR-17). At least 3:1 on bg-page, bg-surface, bg-subtle, bg-sunken, bg-hover and bg-selected in both themes (light 3.05 to 3.68:1, dark 3.08 to 4.27:1). Hover may step to fg-subtle; error states use danger.
    public static let controlBorder = Color(dateoLight: 0x7C8696, dark: 0x6A778E)
    /// `fg`: Primary text and figures on bg-surface, bg-page and bg-subtle.
    public static let fg = Color(dateoLight: 0x121823, dark: 0xE8ECF2)
    /// `fg-muted`: Secondary text: descriptions, table meta, inactive tabs.
    public static let fgMuted = Color(dateoLight: 0x465163, dark: 0xB3BDCB)
    /// `fg-subtle`: Captions, units, placeholders, timestamps; never for content a user must read to act.
    public static let fgSubtle = Color(dateoLight: 0x5F6A7B, dark: 0x8D98AA)
    /// `brand`: Primary actions, links, focus, selection, the active navigation marker.
    public static let brand = Color(dateoLight: 0x1F5FD1, dark: 0x5C95F2)
    /// `brand-hover`: Hover and pressed state of brand surfaces.
    public static let brandHover = Color(dateoLight: 0x184EA9, dark: 0x7EABF5)
    /// `brand-ink`: Text and icons on brand.
    public static let brandInk = Color(dateoLight: 0xFFFFFF, dark: 0x0A1222)
    /// `brand-soft`: Brand-tinted grounds: selected chips, info banners, picker highlights.
    public static let brandSoft = Color(dateoLight: 0xE5EEFC, dark: 0x18294A)
    /// `success`: Healthy, up, applied; the Allow verdict.
    public static let success = Color(dateoLight: 0x1B7A44, dark: 0x4CC27F)
    /// `success-soft`: Ground of success badges and banners.
    public static let successSoft = Color(dateoLight: 0xE4F4EA, dark: 0x123222)
    /// `warning`: Degraded, expiring, pending confirmation.
    public static let warning = Color(dateoLight: 0x9A5800, dark: 0xE5A740)
    /// `warning-soft`: Ground of warning badges and banners.
    public static let warningSoft = Color(dateoLight: 0xFCF1DD, dark: 0x3A2A10)
    /// `danger`: Failed, down, destructive actions; the Block verdict.
    public static let danger = Color(dateoLight: 0xC0302A, dark: 0xF2726A)
    /// `danger-soft`: Ground of danger badges and banners.
    public static let dangerSoft = Color(dateoLight: 0xFCE9E7, dark: 0x3D1816)
    /// `verdict-allow`: Allow / Accept in rules, logs and charts.
    public static let verdictAllow = success
    /// `verdict-block`: Block / Deny / Drop in rules, logs and charts.
    public static let verdictBlock = danger
    /// `verdict-reject`: Reject (block with reply); told apart from Block by lightness and icon.
    public static let verdictReject = Color(dateoLight: 0xB5470B, dark: 0xF0915A)
    /// `verdict-inspect`: Allowed with inspection (IPS, threat prevention) in rules and logs.
    public static let verdictInspect = Color(dateoLight: 0x6A3FB8, dark: 0xA98BF0)
    /// `focus`: 2px focus ring with a 2px bg-surface gap on every focusable element.
    public static let focus = brand
    /// `nav-bg`: Sidebar ground in both themes: the console's fixed frame.
    public static let navBg = Color(dateoLight: 0x0F1724, dark: 0x090D15)
    /// `nav-fg`: Sidebar labels and icons.
    public static let navFg = Color(dateoLight: 0xC5CEDB, dark: 0xC5CEDB)
    /// `nav-fg-active`: Active sidebar entry label.
    public static let navFgActive = Color(dateoLight: 0xFFFFFF, dark: 0xFFFFFF)
    /// `nav-hover`: Sidebar entry hover and the active entry's ground.
    public static let navHover = Color(dateoLight: 0x1B2536, dark: 0x151D2B)
    /// `nav-section`: Sidebar group headings.
    public static let navSection = Color(dateoLight: 0x8794A8, dark: 0x7A879B)
    /// `chart-1`: Series 1; first zone or interface.
    public static let chart1 = Color(dateoLight: 0x1F5FD1, dark: 0x5C95F2)
    /// `chart-2`: Series 2.
    public static let chart2 = Color(dateoLight: 0x0F9384, dark: 0x3CC7B4)
    /// `chart-3`: Series 3.
    public static let chart3 = Color(dateoLight: 0xD17B00, dark: 0xF0A536)
    /// `chart-4`: Series 4.
    public static let chart4 = Color(dateoLight: 0xB83D84, dark: 0xE27AB8)
    /// `chart-5`: Series 5.
    public static let chart5 = Color(dateoLight: 0x5A6FD6, dark: 0x8FA0F0)
    /// `chart-6`: Series 6.
    public static let chart6 = Color(dateoLight: 0x5C8A22, dark: 0x93C45A)
    /// `chart-7`: Series 7.
    public static let chart7 = Color(dateoLight: 0xC4573A, dark: 0xEE8C70)
    /// `chart-8`: Series 8 and 'other'.
    public static let chart8 = Color(dateoLight: 0x7B8798, dark: 0x9AA6B8)
    /// `chart-grid`: Chart gridlines and axis rules.
    public static let chartGrid = Color(dateoLight: 0xE6EAF0, dark: 0x222B3B)
    /// `figure-ground`: Ground of figures that are only legible on white in either theme: chemical structure drawings, QR codes, scientific figures. Always with a 1px border.
    public static let figureGround = Color(dateoLight: 0xFFFFFF, dark: 0xFFFFFF)
    /// `figure-ink`: Lines and labels a product draws on figure-ground (structure bonds and atom labels); never text on page grounds.
    public static let figureInk = Color(dateoLight: 0x121823, dark: 0x121823)
    /// `qr-ground`: Alias of figure-ground for Testudo's QR codes; kept for one release (change request CR-4).
    public static let qrGround = figureGround

    // MARK: Colour values, for the places that need one theme's value (a terminal, a logo on a fixed ground)
    public enum Value {
        public static let bgPage = DateoColorValue(light: 0xF4F6F9, dark: 0x0D121C)
        public static let bgSurface = DateoColorValue(light: 0xFFFFFF, dark: 0x141A26)
        public static let bgSubtle = DateoColorValue(light: 0xEEF1F5, dark: 0x1A2130)
        public static let bgSunken = DateoColorValue(light: 0xE6EAF0, dark: 0x0A0E16)
        public static let bgHover = DateoColorValue(light: 0xEAF0F8, dark: 0x1E2738)
        public static let bgSelected = DateoColorValue(light: 0xE2ECFC, dark: 0x1B2C4B)
        public static let border = DateoColorValue(light: 0xDBE0E7, dark: 0x283143)
        public static let borderStrong = DateoColorValue(light: 0xAEB7C4, dark: 0x3E4A60)
        public static let controlBorder = DateoColorValue(light: 0x7C8696, dark: 0x6A778E)
        public static let fg = DateoColorValue(light: 0x121823, dark: 0xE8ECF2)
        public static let fgMuted = DateoColorValue(light: 0x465163, dark: 0xB3BDCB)
        public static let fgSubtle = DateoColorValue(light: 0x5F6A7B, dark: 0x8D98AA)
        public static let brand = DateoColorValue(light: 0x1F5FD1, dark: 0x5C95F2)
        public static let brandHover = DateoColorValue(light: 0x184EA9, dark: 0x7EABF5)
        public static let brandInk = DateoColorValue(light: 0xFFFFFF, dark: 0x0A1222)
        public static let brandSoft = DateoColorValue(light: 0xE5EEFC, dark: 0x18294A)
        public static let success = DateoColorValue(light: 0x1B7A44, dark: 0x4CC27F)
        public static let successSoft = DateoColorValue(light: 0xE4F4EA, dark: 0x123222)
        public static let warning = DateoColorValue(light: 0x9A5800, dark: 0xE5A740)
        public static let warningSoft = DateoColorValue(light: 0xFCF1DD, dark: 0x3A2A10)
        public static let danger = DateoColorValue(light: 0xC0302A, dark: 0xF2726A)
        public static let dangerSoft = DateoColorValue(light: 0xFCE9E7, dark: 0x3D1816)
        public static let verdictAllow = success
        public static let verdictBlock = danger
        public static let verdictReject = DateoColorValue(light: 0xB5470B, dark: 0xF0915A)
        public static let verdictInspect = DateoColorValue(light: 0x6A3FB8, dark: 0xA98BF0)
        public static let focus = brand
        public static let navBg = DateoColorValue(light: 0x0F1724, dark: 0x090D15)
        public static let navFg = DateoColorValue(light: 0xC5CEDB, dark: 0xC5CEDB)
        public static let navFgActive = DateoColorValue(light: 0xFFFFFF, dark: 0xFFFFFF)
        public static let navHover = DateoColorValue(light: 0x1B2536, dark: 0x151D2B)
        public static let navSection = DateoColorValue(light: 0x8794A8, dark: 0x7A879B)
        public static let chart1 = DateoColorValue(light: 0x1F5FD1, dark: 0x5C95F2)
        public static let chart2 = DateoColorValue(light: 0x0F9384, dark: 0x3CC7B4)
        public static let chart3 = DateoColorValue(light: 0xD17B00, dark: 0xF0A536)
        public static let chart4 = DateoColorValue(light: 0xB83D84, dark: 0xE27AB8)
        public static let chart5 = DateoColorValue(light: 0x5A6FD6, dark: 0x8FA0F0)
        public static let chart6 = DateoColorValue(light: 0x5C8A22, dark: 0x93C45A)
        public static let chart7 = DateoColorValue(light: 0xC4573A, dark: 0xEE8C70)
        public static let chart8 = DateoColorValue(light: 0x7B8798, dark: 0x9AA6B8)
        public static let chartGrid = DateoColorValue(light: 0xE6EAF0, dark: 0x222B3B)
        public static let figureGround = DateoColorValue(light: 0xFFFFFF, dark: 0xFFFFFF)
        public static let figureInk = DateoColorValue(light: 0x121823, dark: 0x121823)
        public static let qrGround = figureGround
    }

    /// The chart series in order, `chart-1` first.
    public static let chart: [Color] = [chart1, chart2, chart3, chart4, chart5, chart6, chart7, chart8]

    // MARK: spacing
    public static let space1: CGFloat = 4
    public static let space2: CGFloat = 8
    public static let space3: CGFloat = 12
    public static let space4: CGFloat = 16
    public static let space5: CGFloat = 20
    public static let space6: CGFloat = 24
    public static let space8: CGFloat = 32
    public static let space10: CGFloat = 40

    // MARK: radius
    public static let radiusSm: CGFloat = 4
    public static let radiusMd: CGFloat = 6
    public static let radiusLg: CGFloat = 10
    public static let radiusPill: CGFloat = 999

    // MARK: size
    public static let controlH: CGFloat = 32
    public static let controlHSm: CGFloat = 28
    public static let rowH: CGFloat = 40
    public static let rowHCompact: CGFloat = 32
    public static let sidebarW: CGFloat = 248
    public static let topbarH: CGFloat = 52
    public static let sheetW: CGFloat = 560
    public static let contentMax: CGFloat = 1600
    public static let targetMin: CGFloat = 24
    public static let targetTouch: CGFloat = 44
    public static let markerW: CGFloat = 3
    public static let bottomnavH: CGFloat = 56
    public static let rowHTouch: CGFloat = 48
    public static let fontSizeInputTouch: CGFloat = 16

    // MARK: duration
    public static let durationIn: TimeInterval = 0.15
    public static let durationOut: TimeInterval = 0.12
    public static let durationPress: TimeInterval = 0.09
    public static let durationPanel: TimeInterval = 0.2
    public static let durationSlide: TimeInterval = 0.24
    public static let durationChange: TimeInterval = 0.6

    // MARK: breakpoint (the width where each band starts)
    public static let bpPhone: CGFloat = 0
    public static let bpTablet: CGFloat = 640
    public static let bpCompact: CGFloat = 900
    public static let bpDesktop: CGFloat = 1100

    /// `ease-ui`: the one curve for every transition.
    public static func easeUI(duration: TimeInterval) -> Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: duration) }
}

/// The text styles of tokens.json › type. Use `Font.dateo(_:)` or `UIFont.dateo(_:)`.
public enum DateoTextStyle: String, CaseIterable, Sendable {
    case pageTitle = "page-title"
    case sectionTitle = "section-title"
    case objectTitle = "object-title"
    case body = "body"
    case table = "table"
    case label = "label"
    case caption = "caption"
    case kpi = "kpi"
    case data = "data"
    case wallCaption = "wall-caption"
    case wallBody = "wall-body"
    case wallTitle = "wall-title"
    case wallKpi = "wall-kpi"

    /// Font size in points.
    public var size: CGFloat {
        switch self {
        case .pageTitle: return 22
        case .sectionTitle: return 16
        case .objectTitle: return 18
        case .body: return 14
        case .table: return 13
        case .label: return 13
        case .caption: return 12
        case .kpi: return 28
        case .data: return 12.5
        case .wallCaption: return 18
        case .wallBody: return 20
        case .wallTitle: return 32
        case .wallKpi: return 56
        }
    }
    /// Line height in points.
    public var lineHeight: CGFloat {
        switch self {
        case .pageTitle: return 28
        case .sectionTitle: return 24
        case .objectTitle: return 24
        case .body: return 20
        case .table: return 18
        case .label: return 18
        case .caption: return 16
        case .kpi: return 32
        case .data: return 18
        case .wallCaption: return 24
        case .wallBody: return 28
        case .wallTitle: return 40
        case .wallKpi: return 60
        }
    }
    /// CSS font weight (400, 500, 600).
    public var weight: Int {
        switch self {
        case .pageTitle: return 600
        case .sectionTitle: return 600
        case .objectTitle: return 600
        case .body: return 400
        case .table: return 400
        case .label: return 500
        case .caption: return 400
        case .kpi: return 600
        case .data: return 400
        case .wallCaption: return 400
        case .wallBody: return 400
        case .wallTitle: return 600
        case .wallKpi: return 600
        }
    }
    /// IBM Plex Mono for data, IBM Plex Sans for everything else.
    public var isMono: Bool {
        switch self {
        case .pageTitle: return false
        case .sectionTitle: return false
        case .objectTitle: return false
        case .body: return false
        case .table: return false
        case .label: return false
        case .caption: return false
        case .kpi: return false
        case .data: return true
        case .wallCaption: return false
        case .wallBody: return false
        case .wallTitle: return false
        case .wallKpi: return false
        }
    }
}

/// A colour token's light and dark value as 0xRRGGBB.
public struct DateoColorValue: Sendable, Hashable {
    public let light: UInt32
    public let dark: UInt32
    public init(light: UInt32, dark: UInt32) { self.light = light; self.dark = dark }
    /// The value for one theme, as a colour that does not follow the system appearance.
    public func color(dark isDark: Bool) -> Color { Color(dateoLight: isDark ? dark : light, dark: isDark ? dark : light) }
    #if canImport(UIKit)
    public func uiColor(dark isDark: Bool) -> UIColor { UIColor(dateoHex: isDark ? dark : light) }
    #endif
}

extension Color {
    /// A colour with its light and dark value, as tokens.json gives it.
    public init(dateoLight light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dateoHex: dark) : UIColor(dateoHex: light) })
        #else
        self.init(red: Double((light >> 16) & 0xFF) / 255, green: Double((light >> 8) & 0xFF) / 255, blue: Double(light & 0xFF) / 255)
        #endif
    }
}

#if canImport(UIKit)
extension UIColor {
    public convenience init(dateoHex hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#endif
