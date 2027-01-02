import AsBuiltCore
import SwiftUI

// The Siris family look, as in the Engineering Archive's web app: an ice-blue accent, "Liquid Glass" cards over a
// faint two-pool wallpaper, and chart series picked for colour-blind separation.

extension Color {
    /// SirisOS's accent (#0a84c6 light, #5fd3ff dark), the Engineering Archive's brand-700/400.
    static let brand = Color(light: (0.039, 0.518, 0.776), dark: (0.373, 0.827, 1.0))
    static let series1 = Color(light: (0.145, 0.490, 0.878), dark: (0.2, 0.549, 0.929))      // photos & videos
    static let series2 = Color(light: (0.957, 0.447, 0.188), dark: (0.906, 0.4, 0.141))      // files
    static let series3 = Color(light: (0.0, 0.722, 0.580), dark: (0.0, 0.659, 0.533))        // drawings
    static let slate = Color(red: 0.392, green: 0.455, blue: 0.545)
    /// The accent as a fill behind white text: deeper in dark mode so the label stays readable.
    static let brandFill = Color(light: (0.039, 0.518, 0.776), dark: (0.075, 0.490, 0.769))

    init(light: (Double, Double, Double), dark: (Double, Double, Double)) {
        #if os(iOS)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1)
            : UIColor(red: light.0, green: light.1, blue: light.2, alpha: 1) })
        #else
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .vibrantDark]) != nil
            ? NSColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1)
            : NSColor(red: light.0, green: light.1, blue: light.2, alpha: 1) })
        #endif
    }
}

/// A faint fixed wallpaper behind the glass cards: two soft blue pools, deeper in dark mode.
struct ArchiveWallpaper: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            // The web app's own values: #f7fbfd and #0b0f14, with its two wallpaper tints.
            (scheme == .dark ? Color(red: 0.043, green: 0.059, blue: 0.078) : Color(red: 0.969, green: 0.984, blue: 0.992))
            RadialGradient(colors: [scheme == .dark ? Color(red: 0.043, green: 0.227, blue: 0.361).opacity(0.5)
                                                    : Color(red: 0.373, green: 0.827, blue: 1).opacity(0.10), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 700)
            RadialGradient(colors: [scheme == .dark ? Color(red: 0.051, green: 0.341, blue: 0.439).opacity(0.35)
                                                    : Color(red: 0.373, green: 0.827, blue: 1).opacity(0.07), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 800)
        }
        .ignoresSafeArea()
    }
}

/// A glass card: translucent fill, blur, a light-catching rim and a soft shadow.
struct GlassCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .background { GlassFill().clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)) }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.brand.opacity(scheme == .dark ? 0.14 : 0.16), lineWidth: 1)
            }
            .shadow(color: scheme == .dark ? .black.opacity(0.45) : Color(red: 0.04, green: 0.16, blue: 0.24).opacity(0.08), radius: 14, y: 8)
    }
}

extension View {
    func glassCard(radius: CGFloat = 20) -> some View { modifier(GlassCard(radius: radius)) }
}

/// A dashboard widget: a titled glass card with an optional action on the right.
struct Widget<Content: View, Action: View>: View {
    let title: String
    @ViewBuilder var action: Action
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder action: () -> Action = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title; self.action = action(); self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                action.font(.caption).foregroundStyle(Color.brand)
            }
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard()
    }
}

/// A coloured pill: an attention item on the dashboard, a status on a row.
/// Side by side, or one under another at the accessibility text sizes, where a row's width is a word or two.
struct RowStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    var spacing: CGFloat = 12
    @ViewBuilder let content: Content
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: min(spacing, 8))) : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
    }
}

struct Chip: View {
    @Environment(\.dynamicTypeSize) private var size
    enum Tone { case warn, bad, info, good }
    let text: String
    let symbol: String
    let tone: Tone

    var body: some View {
        // An HStack rather than a Label: inside a list row a Label takes the row's icon-and-title style.
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(text).lineLimit(size.isAccessibilitySize ? 3 : 1)
        }
            .font(.caption.weight(.medium))
            .fixedSize(horizontal: !size.isAccessibilitySize, vertical: true)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var color: Color {
        switch tone {
        case .warn: .orange
        case .bad: .red
        case .info: .brand
        case .good: .green
        }
    }
}

// MARK: Appearance

/// Light, dark, or as the device is set. Kept on this device (it's a preference, not part of the archive).
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "appearance"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon.stars"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The three appearances as a menu, for a toolbar.
struct AppearanceMenu: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    var body: some View {
        Menu {
            Picker("Appearance", selection: $appearance) {
                ForEach(Appearance.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
            }
        } label: {
            Label("Appearance", systemImage: appearance.symbol)
        }
    }
}

// MARK: Colour for screens and rows

extension Color {
    // Section colours, in the Engineering Archive's palette.
    static let violet = Color(light: (0.486, 0.361, 0.878), dark: (0.604, 0.494, 0.976))
    static let rose = Color(light: (0.890, 0.282, 0.420), dark: (0.976, 0.427, 0.541))
    static let amber = Color(light: (0.910, 0.600, 0.090), dark: (0.980, 0.722, 0.247))
    static let teal = Color(light: (0.051, 0.580, 0.596), dark: (0.180, 0.749, 0.761))
}

/// As-Built's logo, the same mark as the app icon (docs/brand/render_app_icon.py draws both).
struct LogoMark: View {
    var size: CGFloat = 28

    var body: some View {
        Image(decorative: "Logo").resizable().interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension Image {
    /// A symbol by name: one of As-Built's own ("asset.dam", see `TypeSymbol`) or an SF Symbol.
    init(glyph: String) {
        if TypeSymbol.isOwn(glyph) { self.init(glyph) } else { self.init(systemName: glyph) }
    }
}

extension Label where Title == Text, Icon == Image {
    init(_ title: String, glyph: String) {
        self.init { Text(title) } icon: { Image(glyph: glyph) }
    }

    /// Something As-Built Assistant does, with its mark.
    init(assistant title: LocalizedStringKey) {
        self.init { Text(title) } icon: { Image(glyph: TypeSymbol.assistant) }
    }
}

/// A symbol on a rounded square of colour (as in Settings), with a faint top light so it reads as glass.
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 30

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(color.gradient)
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center))
            }
            .overlay {
                Image(glyph: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
            }
            .frame(width: size, height: size)
    }
}

/// A status as a coloured capsule: green for as built, blue for issued, grey for superseded, orange for drafts.
struct StatusPill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: Capsule())
            .overlay { Capsule().strokeBorder(color.opacity(0.25), lineWidth: 0.5) }
    }
    private var color: Color {
        let s = text.lowercased()
        if s.contains("supersed") || s.contains("void") || s.contains("archiv") { return .secondary }
        if s.contains("as built") || s.contains("as-built") || s.contains("approved") || s.contains("current") { return .green }
        if s.contains("construction") || s.contains("issued") || s.contains("tender") { return .brand }
        if s.contains("draft") || s.contains("prelim") || s.contains("review") { return .orange }
        return .slate
    }
}

/// A discipline's colour, so a register reads at a glance.
extension Color {
    static func discipline(_ name: String?) -> Color {
        switch name?.lowercased() ?? "" {
        case let s where s.hasPrefix("elec"): .amber
        case let s where s.hasPrefix("mech"): .series1
        case let s where s.hasPrefix("civil"): .teal
        case let s where s.hasPrefix("struct"): .violet
        case let s where s.hasPrefix("proc"): .series3
        case let s where s.hasPrefix("arch"): .rose
        default: .slate
        }
    }
}

extension View {
    /// The archive's wallpaper behind a list or form, so every screen sits in the same light as the dashboard.
    func archiveBackground() -> some View {
        scrollContentBackground(.hidden).background { ArchiveWallpaper() }
    }
}

// MARK: 0.16: Apple's Liquid Glass

extension View {
    /// Apple's own glass on iOS 26 and macOS 26, and `otherwise` as the background before that. For controls that float
    /// over content: pills, round buttons on pictures, the visit bar. Not for rows and cards, which stay flat so long
    /// lists scroll smoothly. The system makes it solid by itself for Reduce Transparency.
    @ViewBuilder func liquidGlass(in shape: some InsettableShape, tint: Color? = nil, interactive: Bool = true, otherwise: some View) -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background { otherwise.clipShape(shape) }
                .overlay { shape.strokeBorder(Color.brand.opacity(tint == nil ? 0.28 : 0), lineWidth: 1) }
        }
    }

    /// Glass beside glass is drawn together, so it blends and costs less.
    @ViewBuilder func glassGroup(spacing: CGFloat) -> some View {
        if #available(iOS 26, macOS 26, *) { GlassEffectContainer(spacing: spacing) { self } } else { self }
    }
}

// MARK: 0.9: the web app's controls and surfaces, shared by every screen

/// The Engineering Archive's main button: a filled pill with a soft glow.
struct PrimaryPillStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var size
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, size == .large ? 22 : 16)
            .padding(.vertical, size == .large ? 13 : 9)
            .liquidGlass(in: Capsule(), tint: .brandFill, otherwise: Color.brandFill)
            .shadow(color: Color(red: 0.373, green: 0.827, blue: 1).opacity(enabled ? 0.35 : 0), radius: 9)
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
            .contentShape(Capsule())
    }
}

/// The second button: a glass pill with a rim.
struct SecondaryPillStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var size
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, size == .large ? 22 : 16)
            .padding(.vertical, size == .large ? 13 : 9)
            .liquidGlass(in: Capsule(), otherwise: GlassFill())
            .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.5)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PrimaryPillStyle {
    static var primaryPill: PrimaryPillStyle { PrimaryPillStyle() }
}

extension ButtonStyle where Self == SecondaryPillStyle {
    static var secondaryPill: SecondaryPillStyle { SecondaryPillStyle() }
}

/// The glass itself: nearly white over the light wallpaper, nearly black over the dark one, solid when the device asks
/// for less transparency.
struct GlassFill: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    var body: some View {
        if solid {
            Rectangle().fill(scheme == .dark ? Color(red: 0.067, green: 0.086, blue: 0.114) : Color.white)
        } else {
            Rectangle().fill(.ultraThinMaterial)
                .overlay { scheme == .dark ? Color(red: 0.051, green: 0.075, blue: 0.102).opacity(0.66) : Color.white.opacity(0.6) }
        }
    }
}

/// A list row's surface. Flat colour rather than a blur, so long lists scroll smoothly.
struct GlassRow: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Rectangle().fill(scheme == .dark ? Color(red: 0.067, green: 0.086, blue: 0.114) : Color.white.opacity(0.85))
    }
}

/// A list on the archive's wallpaper, its rows in the archive's glass.
struct GlassList<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        List { Group { content }.listRowBackground(GlassRow()) }
            .archiveBackground()
    }
}

/// The same for a form.
struct GlassForm<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Form { Group { content }.listRowBackground(GlassRow()) }
            .formStyle(.grouped)
            .archiveBackground()
    }
}

/// An asset type as the web app shows it: a pill filled with the type's colour.
struct TypePill: View {
    let type: AssetType
    var body: some View {
        Text(type.label)
            .font(.caption2.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(Format.needsDarkText(hex: type.color) ? Color.black.opacity(0.8) : Color.white)
            .background(Color(hex: type.color, fallback: .slate), in: Capsule())
    }
}

/// The filters in view above a list or grid, in one line that scrolls sideways when it doesn't fit.
struct FilterBar<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) { content }.glassGroup(spacing: 4).padding(.horizontal, 2).padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
    }
}

extension View {
    /// A filter bar as a list's first row: no card behind it.
    func filterRow() -> some View {
        listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
    }
}

/// How a filter pill looks, on or off.
struct FilterPillLabel: View {
    let text: String
    var symbol: String?
    let on: Bool
    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(glyph: symbol).font(.caption) }
            Text(text).lineLimit(1)
        }
        .font(.subheadline.weight(.medium))
        .fixedSize()
        .foregroundStyle(on ? Color.white : Color.primary)
        .padding(.horizontal, 13).padding(.vertical, 7)
        .liquidGlass(in: Capsule(), tint: on ? .brandFill : nil, otherwise: FilterPillFill(on: on))
        .contentShape(Capsule())
    }
}

private struct FilterPillFill: View {
    let on: Bool
    var body: some View { if on { Color.brandFill } else { GlassRow() } }
}

/// A filter that's on or off.
struct FilterPill: View {
    let text: String
    var symbol: String?
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) { FilterPillLabel(text: text, symbol: symbol, on: on) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A filter chosen from a menu: the pill shows the choice.
struct FilterMenu: View {
    struct Option: Identifiable {
        let id: String
        let label: String
    }
    let all: String
    @Binding var selection: String?
    let options: [Option]

    var body: some View {
        Menu {
            Picker(all, selection: $selection) {
                Text(all).tag(String?.none)
                ForEach(options) { Text($0.label).tag(String?.some($0.id)) }
            }
            .pickerStyle(.inline)
        } label: {
            FilterPillLabel(text: options.first { $0.id == selection }?.label ?? all, symbol: "chevron.down", on: selection != nil)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}
