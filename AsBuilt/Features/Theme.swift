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
            (scheme == .dark ? Color(red: 0.04, green: 0.06, blue: 0.08) : Color(red: 0.95, green: 0.97, blue: 0.98))
            RadialGradient(colors: [Color(red: 0.37, green: 0.83, blue: 1).opacity(scheme == .dark ? 0.22 : 0.16), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 700)
            RadialGradient(colors: [Color(red: 0.05, green: 0.34, blue: 0.44).opacity(scheme == .dark ? 0.35 : 0.06), .clear],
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
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.brand.opacity(scheme == .dark ? 0.16 : 0.14), lineWidth: 1)
            }
            .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.07), radius: 14, y: 6)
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
struct Chip: View {
    enum Tone { case warn, bad, info, good }
    let text: String
    let symbol: String
    let tone: Tone

    var body: some View {
        // An HStack rather than a Label: inside a list row a Label takes the row's icon-and-title style.
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(text).lineLimit(1)
        }
            .font(.caption.weight(.medium))
            .fixedSize()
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
                Image(systemName: symbol)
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
