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
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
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
