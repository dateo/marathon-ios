// IBM Plex for the dateo text styles (Typography): Sans for the interface, Mono for data.
// The TTF files are in Resources/Fonts (SIL OFL 1.1). Call `Dateo.registerFonts()` once at
// launch; until then, and if a file is missing, the styles fall back to the system font.

import CoreText
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension Dateo {
    static let fontFiles = ["IBMPlexSans-Regular", "IBMPlexSans-Medium", "IBMPlexSans-SemiBold", "IBMPlexMono-Regular", "IBMPlexMono-Medium"]

    /// Registers the bundled IBM Plex fonts for this process. Safe to call more than once.
    public static func registerFonts() {
        for name in fontFiles {
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.module.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension DateoTextStyle {
    /// The PostScript name of the IBM Plex face for this style's weight.
    public var fontName: String {
        switch (isMono, weight) {
        case (true, ..<500): return "IBMPlexMono"
        case (true, _): return "IBMPlexMono-Medm"
        case (false, ..<500): return "IBMPlexSans"
        case (false, 500): return "IBMPlexSans-Medm"
        default: return "IBMPlexSans-SmBld"
        }
    }

    /// The system text style it scales with under Dynamic Type.
    public var textStyle: Font.TextStyle {
        switch self {
        case .pageTitle: return .title2
        case .sectionTitle: return .headline
        case .objectTitle: return .title3
        case .body, .data: return .body
        case .table, .label: return .subheadline
        case .caption: return .caption
        case .kpi: return .title
        case .wallCaption, .wallBody, .wallTitle, .wallKpi: return .largeTitle
        }
    }

    #if canImport(UIKit)
    var uiTextStyle: UIFont.TextStyle {
        switch textStyle {
        case .largeTitle: return .largeTitle
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .caption: return .caption1
        default: return .body
        }
    }
    #endif
}

extension Font {
    /// A dateo text style in IBM Plex, scaled with Dynamic Type.
    public static func dateo(_ style: DateoTextStyle) -> Font {
        .custom(style.fontName, size: style.size, relativeTo: style.textStyle)
    }
}

#if canImport(UIKit)
extension UIFont {
    /// A dateo text style in IBM Plex, scaled with Dynamic Type; the system font if Plex is not registered.
    public static func dateo(_ style: DateoTextStyle) -> UIFont {
        let base = UIFont(name: style.fontName, size: style.size) ?? .systemFont(ofSize: style.size)
        return UIFontMetrics(forTextStyle: style.uiTextStyle).scaledFont(for: base)
    }
}
#endif

extension View {
    /// Font and line height of a dateo text style.
    public func dateoText(_ style: DateoTextStyle) -> some View {
        font(.dateo(style)).lineSpacing(max(0, style.lineHeight - style.size))
    }
}
