import AppKit
import SwiftUI

// Every colour, size and animation of the app lives here. Values come from the Relais brand (relais-brand/DESIGN.md,
// tokens/RelaisTokens.swift): Gunmetal Night canvas, Fog Silver ink and lines, one Molten Orange action per screen
// (primary button, send, quotes, the confidence gauge). Dark first; the light theme mirrors it.

enum RelaisColor {
    // Backgrounds, from the canvas up (Gunmetal scale)
    static let canvas = dynamic(0xECEEF1, 0x121417)
    static let sidebar = dynamic(0xE4E6EA, 0x0F1113)
    static let surface = dynamic(0xF7F8F9, 0x181A1E)      // cards, quote panel
    static let raised = dynamic(0xFFFFFF, 0x1E2125)       // popovers, menus
    static let sheet = dynamic(0xF7F8F9, 0x181A1E)        // sheets, settings
    static let field = dynamic(0xFFFFFF, 0x1E2125)        // composer, inputs
    static let bubble = dynamic(0xFFFFFF, 0x1E2125)       // user message
    static let selector = dynamic(0xD9DCE1, 0x2A2E34)     // round "+" button, chips

    // Text: ink, ink-2, ink-3, ink-4
    static let ink = dynamic(0x121417, 0xECEEF1)
    static let inkSecondary = dynamic(0x2A2E34, 0xD9DCE1)
    static let inkTertiary = dynamic(0x565C65, 0xA4A9B1)
    static let caption = dynamic(0x7D838C, 0x7D838C)      // placeholders, quiet metadata

    // Lines and interaction fills: Fog Silver on dark, Gunmetal on light
    static let hairlineSoft = dynamic(0x121417, 0xD9DCE1, light: 0.06, dark: 0.06)
    static let hairline = dynamic(0x121417, 0xD9DCE1, light: 0.10, dark: 0.10)
    static let hairlineStrong = dynamic(0x121417, 0xD9DCE1, light: 0.18, dark: 0.22)
    static let hover = dynamic(0x121417, 0xD9DCE1, light: 0.05, dark: 0.06)
    static let selected = dynamic(0x121417, 0xD9DCE1, light: 0.08, dark: 0.09)
    static let pressed = dynamic(0x121417, 0xD9DCE1, light: 0.11, dark: 0.13)

    // The one primary action of a screen is Molten Orange with Gunmetal text (never white on orange)
    static let primary = dynamic(0xFF5A1F, 0xFF5A1F)
    static let primaryHover = dynamic(0xE84A12, 0xFF7A4A)
    static let primaryPressed = dynamic(0xC93E0B, 0xE84A12)
    static let onPrimary = dynamic(0x121417, 0x121417)

    // Molten Orange: send, quote markers, the gauge, focus. Orange text and links use accentText (contrast AA).
    static let accent = dynamic(0xFF5A1F, 0xFF5A1F)
    static let accentText = dynamic(0xA8360A, 0xFF7A4A)
    static let onAccent = dynamic(0x121417, 0x121417)
    static let accentTint = dynamic(0xFF5A1F, 0xFF5A1F, light: 0.10, dark: 0.12)

    static let toast = dynamic(0x121417, 0x2A2E34)
    static let onToast = Color(red: 0xEC / 255, green: 0xEE / 255, blue: 0xF1 / 255)
    static let scrim = dynamic(0x0B0C0E, 0x0B0C0E, light: 0.28, dark: 0.6)
    static let success = dynamic(0x1F9A6A, 0x3FBF8C)
    static let danger = dynamic(0xD23B3F, 0xF25C5F)
    static let caution = dynamic(0xA86F0C, 0xE9B14C)       // medium confidence, what a memo leaves out
    static let cautionTint = dynamic(0xA86F0C, 0xE9B14C, light: 0.10, dark: 0.12)

    private static func dynamic(_ light: UInt32, _ dark: UInt32, light la: CGFloat = 1, dark da: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return rgb(isDark ? dark : light, alpha: isDark ? da : la)
        })
    }

    private static func rgb(_ hex: UInt32, alpha: CGFloat) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// The three brand families (SIL OFL, bundled in Contents/Resources/Fonts, see Info.plist ATSApplicationFontsPath):
/// Funnel Display for titles, Funnel Sans for the interface and answers, Martian Mono for references, amounts and
/// scores. All three are variable fonts, set here through their axes. Falls back to SF when a font is missing.
enum BrandFont {
    static let display = "Funnel Display"
    static let sans = "Funnel Sans"
    static let mono = "Martian Mono"

    static func font(_ family: String, _ size: CGFloat, _ weight: Font.Weight, width: CGFloat? = nil) -> Font {
        if let ct = ctFont(family, size, value(weight), width: width) { return Font(ct) }
        return family == mono ? .system(size: size, weight: weight, design: .monospaced) : .system(size: size, weight: weight)
    }

    /// The CoreText font (also an NSFont), or nil when the family is not installed in the bundle.
    static func ctFont(_ family: String, _ size: CGFloat, _ weight: CGFloat, width: CGFloat? = nil) -> CTFont? {
        var axes: [NSNumber: NSNumber] = [0x7767_6874: NSNumber(value: Double(weight))]  // 'wght'
        if let width { axes[0x7764_7468] = NSNumber(value: Double(width)) }            // 'wdth'
        let attrs: [CFString: Any] = [kCTFontFamilyNameAttribute: family, kCTFontVariationAttribute: axes]
        let ct = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attrs as CFDictionary), size, nil)
        return CTFontCopyFamilyName(ct) as String == family ? ct : nil
    }

    private static func value(_ w: Font.Weight) -> CGFloat {
        switch w {
        case .ultraLight, .thin, .light: 300
        case .medium: 500
        case .semibold: 600
        case .bold: 700
        case .heavy, .black: 800
        default: 400
        }
    }
}

enum RelaisType {
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { BrandFont.font(BrandFont.sans, size, weight) }
    static func head(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { BrandFont.font(BrandFont.display, size, weight) }
    /// Martian Mono at normal width (its default instance is semi-expanded).
    static func num(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { BrandFont.font(BrandFont.mono, size, weight, width: 100) }

    static let display = head(30, .semibold)                           // empty state only
    static let title = head(16, .semibold)                             // card titles, sheet titles
    static let body = sans(15)                                         // 15/24 answer prose
    static let bodyLeading: CGFloat = 7
    static let bubbleLeading: CGFloat = 5                              // user bubble
    static let row = sans(14)                                          // sidebar rows 14/20
    static let label = sans(13, .semibold)                             // buttons, selects
    static let small = sans(13)                                        // metadata 13/20
    static let caption = sans(12)                                      // 12/16
    static let section = num(10.5, .medium)                            // overlines: Martian Mono, capitals, +14 %
    static let mono = num(11.5)                                        // refs, matter codes
    static let marker = num(9.5, .semibold)
}

enum RelaisRadius {
    static let small: CGFloat = 8      // icon buttons, chips
    static let row: CGFloat = 12       // sidebar rows, buttons, fields
    static let card: CGFloat = 16      // cards, quote panel, toast
    static let bubble: CGFloat = 20    // user message
    static let panel: CGFloat = 24     // composer, sheets
}

enum RelaisSpace {
    static let sidebar: CGFloat = 280
    static let strip: CGFloat = 52     // window chrome row (traffic lights)
    static let betweenTurns: CGFloat = 32
    static let inTurn: CGFloat = 16

    /// Conversation column: clamp(680, 64 % of the detail, 880), never wider than the space left.
    static func column(_ width: CGFloat) -> CGFloat {
        min(min(max(680, width * 0.64), 880), width - 48)
    }
}

enum RelaisMotion {
    /// Brand curve cubic-bezier(0.2, 0, 0, 1) at 140 / 220 / 360 ms; the hand-off curve at 520 ms. No bounce.
    static let fast = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.14)
    static let standard = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.22)
    static let slow = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.36)
    static let handoff = Animation.timingCurve(0.65, 0, 0.15, 1, duration: 0.52)
    static let menuIn = Animation.easeOut(duration: 0.04)
    static let menuOut = Animation.easeIn(duration: 0.08)
    static let toast = Animation.easeOut(duration: 0.16)
    static let reduced = Animation.linear(duration: 0.01)

    /// The token, or an instant change when the user asked to reduce motion.
    static func pick(_ animation: Animation, reduce: Bool) -> Animation { reduce ? reduced : animation }
}

// MARK: Hairlines

/// 0.5 pt on Retina: one physical pixel.
struct HairlineBorder<S: InsettableShape>: ViewModifier {
    let shape: S
    let color: Color
    @Environment(\.displayScale) private var scale

    func body(content: Content) -> some View {
        content.overlay(shape.strokeBorder(color, lineWidth: 1 / scale).allowsHitTesting(false))
    }
}

extension View {
    /// Overline: Martian Mono in spaced capitals (+14 %), the only place capitals are spaced.
    func overline() -> some View { font(RelaisType.section).textCase(.uppercase).tracking(1.4) }

    func hairline<S: InsettableShape>(_ shape: S, _ color: Color = RelaisColor.hairline) -> some View {
        modifier(HairlineBorder(shape: shape, color: color))
    }

    /// Filled continuous rounded rectangle with a hairline: the one card recipe.
    func card(_ fill: Color = RelaisColor.surface, radius: CGFloat = RelaisRadius.card,
              line: Color = RelaisColor.hairlineSoft) -> some View {
        background(fill, in: .rect(cornerRadius: radius, style: .continuous))
            .hairline(RoundedRectangle(cornerRadius: radius, style: .continuous), line)
    }
}

struct Hairline: View {
    var vertical = false
    var color = RelaisColor.hairline
    @Environment(\.displayScale) private var scale

    var body: some View {
        Rectangle().fill(color)
            .frame(width: vertical ? 1 / scale : nil, height: vertical ? nil : 1 / scale)
    }
}

// MARK: Buttons. Hover is a fill, pressed a stronger fill, no lift and no scale.

/// Molten Orange with Gunmetal text: the one primary action of a screen.
struct InkButtonStyle: ButtonStyle {
    var compact = false
    func makeBody(configuration: Configuration) -> some View { InkBody(configuration: configuration, compact: compact) }

    private struct InkBody: View {
        let configuration: Configuration
        let compact: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(RelaisType.label)
                .monospacedDigit()
                .foregroundStyle(RelaisColor.onPrimary)
                .padding(.horizontal, compact ? 12 : 16)
                .frame(height: compact ? 30 : 36)
                .background(configuration.isPressed ? RelaisColor.primaryPressed : hovering && enabled ? RelaisColor.primaryHover
                            : RelaisColor.primary, in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
                .opacity(enabled ? 1 : 0.35)
                .contentShape(.rect)
                .onHover { hovering = $0 }
                .animation(RelaisMotion.fast, value: hovering)
        }
    }
}

/// Text on nothing; hover adds a grey fill. `outlined` adds a hairline (secondary actions).
struct QuietButtonStyle: ButtonStyle {
    var outlined = false
    var compact = false
    var tone: Color = RelaisColor.inkSecondary
    func makeBody(configuration: Configuration) -> some View {
        QuietBody(configuration: configuration, outlined: outlined, compact: compact, tone: tone)
    }

    private struct QuietBody: View {
        let configuration: Configuration
        let outlined: Bool
        let compact: Bool
        let tone: Color
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: compact ? RelaisRadius.small : RelaisRadius.row, style: .continuous)
            configuration.label
                .font(RelaisType.label)
                .monospacedDigit()
                .foregroundStyle(hovering && enabled ? RelaisColor.ink : tone)
                .padding(.horizontal, compact ? 8 : (outlined ? 14 : 10))
                .frame(height: compact ? 28 : (outlined ? 36 : 30))
                .background(configuration.isPressed ? RelaisColor.pressed : hovering ? RelaisColor.hover : .clear, in: shape)
                .hairline(shape, outlined ? RelaisColor.hairlineStrong : .clear)
                .opacity(enabled ? 1 : 0.4)
                .contentShape(shape)
                .onHover { hovering = $0 }
                .animation(RelaisMotion.fast, value: hovering)
        }
    }
}

/// Accent text, for links inside prose and captions.
struct LinkButtonStyle: ButtonStyle {
    var font = RelaisType.label
    var tone = RelaisColor.accentText
    func makeBody(configuration: Configuration) -> some View {
        LinkBody(configuration: configuration, font: font, tone: tone)
    }

    private struct LinkBody: View {
        let configuration: Configuration
        let font: Font
        let tone: Color
        @State private var hovering = false
        var body: some View {
            configuration.label
                .font(font)
                .foregroundStyle(tone)
                .underline(hovering, pattern: .dot)
                .opacity(configuration.isPressed ? 0.7 : 1)
                .contentShape(.rect)
                .onHover { hovering = $0 }
        }
    }
}

/// Square icon button (sidebar toggle, new question, more). The glyph is the control.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 28
    func makeBody(configuration: Configuration) -> some View { IconBody(configuration: configuration, size: size) }

    private struct IconBody: View {
        let configuration: Configuration
        let size: CGFloat
        @State private var hovering = false
        var body: some View {
            configuration.label
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(hovering ? RelaisColor.ink : RelaisColor.inkTertiary)
                .frame(width: size, height: size)
                .background(configuration.isPressed ? RelaisColor.pressed : hovering ? RelaisColor.hover : .clear,
                            in: .rect(cornerRadius: RelaisRadius.small, style: .continuous))
                .contentShape(.rect)
                .onHover { hovering = $0 }
                .animation(RelaisMotion.fast, value: hovering)
        }
    }
}

// MARK: Fields

/// Single-line field on the field surface with a hairline; the hairline turns accent on focus.
struct FieldBox<Content: View>: View {
    var focused: Bool
    @ViewBuilder let content: Content

    var body: some View {
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RelaisColor.field, in: .rect(cornerRadius: RelaisRadius.row, style: .continuous))
            .hairline(RoundedRectangle(cornerRadius: RelaisRadius.row, style: .continuous),
                      focused ? RelaisColor.accent : RelaisColor.hairline)
            .animation(RelaisMotion.fast, value: focused)
    }
}

// MARK: Formatting

enum Format {
    static let fr = Locale(identifier: "fr_FR")

    static func euros(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR").locale(fr).precision(.fractionLength(0)))
    }

    /// "2026-03-12" -> "12 mars 2026"
    static func day(_ iso: String?) -> String {
        guard let iso, let d = try? Date(iso + "T12:00:00Z", strategy: .iso8601) else { return iso ?? "" }
        return d.formatted(.dateTime.day().month(.wide).year().locale(fr))
    }

    /// "2026-01-13" -> "janvier 2026"
    static func month(_ iso: String?) -> String {
        guard let iso, let d = try? Date(iso + "T12:00:00Z", strategy: .iso8601) else { return iso ?? "" }
        return d.formatted(.dateTime.month(.wide).year().locale(fr))
    }

    /// "DE" -> "KPMG Allemagne"; also accepts a ledger payee "firm:DE".
    /// `defaults write com.relais.mac neutralFirms -bool true` shows "Firme Inde" instead of the network's name
    /// (screens for the brand and the ad, which carry no third-party brand).
    static func firm(_ iso: String) -> String {
        let name = country(iso.hasPrefix("firm:") ? String(iso.dropFirst(5)) : iso)
        return UserDefaults.standard.bool(forKey: "neutralFirms") ? "Firme \(name)" : "KPMG \(name)"
    }
    static func country(_ iso: String) -> String { fr.localizedString(forRegionCode: iso) ?? iso }

    /// "en Inde", "au Japon", "aux États-Unis", "à Singapour".
    static func inCountry(_ iso: String) -> String {
        let name = country(iso)
        let plural: Set = ["US", "NL", "AE", "PH", "KM", "SC", "MV", "MH", "SB"]
        let at: Set = ["SG", "HK", "MO", "MC", "MT", "CY", "MU", "TW", "BH", "CU", "MG", "DJ"]
        let masculine: Set = ["JP", "CA", "BR", "MX", "MA", "PT", "GB", "DK", "VN", "CL", "PE", "NG", "KE", "SN", "QA",
                              "KW", "LB", "PK", "BD", "CM", "GA", "LU", "KZ", "VE", "CR", "PA", "PY", "GH", "MZ",
                              "KH", "LA", "NP", "RW", "TD", "TG", "BJ", "NE", "ML", "MW", "ZW", "BW", "SV", "HN",
                              "GT", "NI", "BF", "YE", "SD", "OM", "TM", "TJ", "KG", "LI", "CG", "BT", "MM"]
        if plural.contains(iso) { return "aux \(name)" }
        if at.contains(iso) { return "à \(name)" }
        if masculine.contains(iso) { return "au \(name)" }
        return "en \(name)"
    }

    /// "1 phrase" / "3 phrases"
    static func count(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(n) \(n > 1 ? plural ?? singular + "s" : singular)"
    }

    /// French list: "a", "a et b", "a, b et c".
    static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " et " + items.last!
    }
}

// MARK: Layout

/// Lays its children out in lines, wrapping to the next line when the width runs out (chips).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ maxWidth: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > maxWidth, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            let added = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            rows[rows.count - 1].items.append(i)
            rows[rows.count - 1].width += added
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows.filter { !$0.items.isEmpty }
    }
}

// MARK: Reveal

/// Whether the views below just arrived (a fresh result): only then do their blocks enter one after another.
private struct RevealFreshKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var revealFresh: Bool {
        get { self[RevealFreshKey.self] }
        set { self[RevealFreshKey.self] = newValue }
    }
}

/// A block that fades and rises into place, `order` steps after the first: the result reads top to bottom as it
/// appears instead of landing all at once. Still under Reduce Motion, and for a conversation reopened later.
struct Reveal: ViewModifier {
    let order: Int
    @Environment(\.revealFresh) private var fresh
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    func body(content: Content) -> some View {
        let still = !fresh || reduce || shown
        content
            .opacity(still ? 1 : 0)
            .offset(y: still ? 0 : 12)
            .blur(radius: still ? 0 : 3)
            .onAppear {
                guard fresh, !reduce else { return }
                withAnimation(.spring(response: 0.55, dampingFraction: 0.9).delay(0.12 + Double(order) * 0.11)) {
                    shown = true
                }
            }
    }
}

extension View {
    func reveal(_ order: Int) -> some View { modifier(Reveal(order: order)) }
}
