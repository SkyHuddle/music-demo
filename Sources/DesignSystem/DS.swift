import SwiftUI
import UIKit

/// "Graphite & Capri" (direction E) design tokens. Source of truth: the `.theme-e` block in the
/// approved mockups.html. Content sits on opaque graphite surfaces; Liquid Glass is used only on
/// the control layer (tab bar, mini-player, floating buttons, sheets). Capri is for state only
/// (playing, selected, on), always with dark ink on capri fills.
enum DS {

    // MARK: Colour

    static let base = Color(hex: 0x0C0C0E)
    static let raised = Color(hex: 0x16161A)
    static let raised2 = Color(hex: 0x1F1F24)
    /// Solid stand-in for glass under Reduce Transparency / "Reduce glass".
    static let solidGlass = Color(hex: 0x1C1C20)

    static let accent = Color(hex: 0x46A8D6)
    static let accentInk = Color(hex: 0x03131D)
    static let accentSoft = Color(hex: 0x46A8D6, opacity: 0.13)
    static let danger = Color(hex: 0xFF6B60)
    /// Selected chip fill and its ink.
    static let chipOn = Color(white: 1, opacity: 0.92)
    static let chipOnInk = Color(hex: 0x111111)

    // Text and hairlines adapt to Increase Contrast through a dynamic UIColor.
    static let text1 = adaptive(white: 0.92, highContrast: 1.0)
    static let text2 = adaptive(white: 0.60, highContrast: 0.82)
    static let text3 = adaptive(white: 0.38, highContrast: 0.62)
    static let hairline = adaptive(white: 0.08, highContrast: 0.24)
    /// Secondary text on glass is lifted (mockups: --t-glass2).
    static let textOnGlass2 = adaptive(white: 0.80, highContrast: 0.92)

    private static func adaptive(white standard: CGFloat, highContrast: CGFloat) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(white: 1, alpha: traits.accessibilityContrast == .high ? highContrast : standard)
        })
    }

    // MARK: Spacing and shape

    /// The one horizontal gutter used by every screen.
    static let gutter: CGFloat = 16

    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let thumb: CGFloat = 6
        static let field: CGFloat = 12
        static let tile: CGFloat = 12
        static let card: CGFloat = 16
        static let hero: CGFloat = 20
    }

    enum Size {
        static let minTap: CGFloat = 44
        static let rowArt: CGFloat = 48
        static let listArt: CGFloat = 56
    }

    // MARK: Type (SF Pro text styles, so Dynamic Type applies)

    enum Typo {
        static let screenTitle = Font.system(.largeTitle, weight: .bold).width(.expanded)
        static let heroTitle = Font.system(.title, weight: .bold).width(.expanded)
        static let playerTitle = Font.system(.title2, weight: .bold).width(.expanded)
        static let sectionTitle = Font.system(.title3, weight: .bold)
        static let rowTitle = Font.system(.body, weight: .semibold)
        static let rowSubtitle = Font.system(.subheadline)
        static let tileTitle = Font.system(.subheadline, weight: .semibold)
        static let eyebrow = Font.system(.caption, weight: .semibold)
        static let badge = Font.system(.caption2, weight: .semibold)
        static let time = Font.system(.footnote, weight: .medium).monospacedDigit()
        static let button = Font.system(.body, weight: .bold)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

// MARK: - Environment

extension EnvironmentValues {
    /// True when glass must give way to solid surfaces (system Reduce Transparency, or the app's
    /// "Reduce glass" setting). Set once at the root.
    @Entry var dsSolidSurfaces: Bool = false
}

// MARK: - Glass (control layer only)

struct DSGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    var interactive = false
    var tint: Color?

    @Environment(\.dsSolidSurfaces) private var solid

    func body(content: Content) -> some View {
        if solid {
            content
                .background(shape.fill(DS.solidGlass))
                .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 0.5))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }

    private var glass: Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

extension View {
    /// Liquid Glass on a control, or a solid surface + hairline when transparency is reduced.
    func dsGlass<S: Shape>(_ shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        modifier(DSGlassModifier(shape: shape, interactive: interactive, tint: tint))
    }

    /// Opaque content card: raised surface, continuous corners, hairline.
    func dsCard(cornerRadius: CGFloat = DS.Radius.card, fill: Color = DS.raised) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(DS.hairline, lineWidth: 0.5)
            )
    }

    /// Small uppercase label above a title ("TOP RESULT", "FROM LATE DRIVES").
    func dsEyebrow(_ color: Color = DS.text2) -> some View {
        font(DS.Typo.eyebrow)
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundStyle(color)
    }
}

// MARK: - Buttons

/// Capri fill, dark ink, 50 pt tall. One per screen at most (the main action).
struct DSPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Typo.button)
            .foregroundStyle(DS.accentInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, DS.Space.l)
            .background(DS.accent, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}

/// Raised graphite capsule with a hairline.
struct DSSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.Typo.button)
            .foregroundStyle(DS.text1)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, DS.Space.l)
            .background(DS.raised2, in: Capsule())
            .overlay(Capsule().strokeBorder(DS.hairline, lineWidth: 0.5))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == DSPrimaryButtonStyle {
    static var dsPrimary: DSPrimaryButtonStyle { DSPrimaryButtonStyle() }
}

extension ButtonStyle where Self == DSSecondaryButtonStyle {
    static var dsSecondary: DSSecondaryButtonStyle { DSSecondaryButtonStyle() }
}

/// A 44 pt circular glass button for floating controls (Now Playing, toasts).
struct GlassIconButton: View {
    let systemImage: String
    let label: String
    var tint: Color = DS.text1
    var size: CGFloat = DS.Size.minTap
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .dsGlass(Circle(), interactive: true)
        .accessibilityLabel(label)
    }
}
