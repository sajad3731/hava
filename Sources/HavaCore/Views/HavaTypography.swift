import AppKit
import SwiftUI

/// Fonts for Hava. Persian UI uses IRANYekanX FaNum (Persian digit shapes built in) when the app
/// bundle ships it in `Contents/Resources/Fonts` (registered via `ATSApplicationFontsPath`);
/// otherwise, and for every other language, it uses the system font.
public enum HavaTypography {
    public static let persianFamilyPrefix = "IRANYekanXFaNum"

    public static let isPersianFontAvailable: Bool =
        NSFont(name: "\(persianFamilyPrefix)-Regular", size: 12) != nil

    public static func font(_ style: Font.TextStyle, weight: Font.Weight? = nil, persian: Bool) -> Font {
        let resolvedWeight = weight ?? defaultWeight(for: style)
        guard persian, isPersianFontAvailable else {
            return .system(style, weight: resolvedWeight)
        }
        return .custom(persianFontName(for: resolvedWeight), size: pointSize(for: style), relativeTo: style)
    }

    public static func font(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default, persian: Bool) -> Font {
        guard persian, isPersianFontAvailable else {
            return .system(size: size, weight: weight, design: design)
        }
        return .custom(persianFontName(for: weight), fixedSize: size)
    }

    public static func nsFont(size: CGFloat, weight: NSFont.Weight, rounded: Bool, persian: Bool) -> NSFont {
        if persian, isPersianFontAvailable,
           let font = NSFont(name: persianFontName(for: Font.Weight(weight)), size: size) {
            return font
        }
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        guard rounded, let descriptor = system.fontDescriptor.withDesign(.rounded) else { return system }
        return NSFont(descriptor: descriptor, size: size) ?? system
    }

    static func persianFontName(for weight: Font.Weight) -> String {
        let suffix: String = switch weight {
        case .ultraLight: "UltraLight"
        case .thin: "Thin"
        case .light: "Light"
        case .medium: "Medium"
        case .semibold: "DemiBold"
        case .bold: "Bold"
        case .heavy: "Heavy"
        case .black: "Black"
        default: "Regular"
        }
        return "\(persianFamilyPrefix)-\(suffix)"
    }

    /// macOS default point sizes for the text styles.
    static func pointSize(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 26
        case .title: 22
        case .title2: 17
        case .title3: 15
        case .headline, .body: 13
        case .callout: 12
        case .subheadline: 11
        case .footnote, .caption, .caption2: 10
        @unknown default: 13
        }
    }

    static func defaultWeight(for style: Font.TextStyle) -> Font.Weight {
        style == .headline ? .bold : .regular
    }
}

private extension Font.Weight {
    init(_ weight: NSFont.Weight) {
        switch weight {
        case .ultraLight: self = .ultraLight
        case .thin: self = .thin
        case .light: self = .light
        case .medium: self = .medium
        case .semibold: self = .semibold
        case .bold: self = .bold
        case .heavy: self = .heavy
        case .black: self = .black
        default: self = .regular
        }
    }
}

private struct HavaFontModifier: ViewModifier {
    @Environment(\.locale) private var locale
    let make: (_ persian: Bool) -> Font

    func body(content: Content) -> some View {
        content.font(make(locale.language.languageCode?.identifier == "fa"))
    }
}

public extension View {
    /// Text-style font that switches to the bundled Persian font when the view's locale is Persian.
    func havaFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> some View {
        modifier(HavaFontModifier { HavaTypography.font(style, weight: weight, persian: $0) })
    }

    /// Fixed-size font that switches to the bundled Persian font when the view's locale is Persian.
    func havaFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(HavaFontModifier { HavaTypography.font(size: size, weight: weight, design: design, persian: $0) })
    }
}
