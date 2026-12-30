import AsBuiltCore
import StoreKit
import SwiftUI

/// As-Built Pro: what it adds, the two ways to get it, Restore, and the terms (App Review 3.1.2). SETSTRA's paywall.
struct PaywallView: View {
    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss
    var reason: Pro.Feature?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("As-Built Pro").font(.largeTitle.weight(.bold)).foregroundStyle(Color.accentColor)
                        Text("Your whole archive stays free, and yours. Pro adds the field and power tools: As-Built Assistant with your own AI, inspection checklists, drafted reports, asset dossiers and a watched folder.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(features, id: \.self) { f in
                            HStack(alignment: .top, spacing: 12) {
                                Image(glyph: f.symbol).font(.title3).foregroundStyle(Color.accentColor).frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.title).font(.headline)
                                    Text(f.detail).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .card()

                    if pro.purchased {
                        Label("Pro is unlocked. Thank you!", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(.green).card()
                    } else if pro.products.isEmpty && pro.productsMissing {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Pro can't be bought right now", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange)
                            Text(pro.testBuild
                                 ? "The App Store has no As-Built Pro to sell this test build yet. Try again later."
                                 : "The App Store couldn't be reached. Check your connection and try again.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Button("Try again") { Task { await pro.load() } }.disabled(pro.working)
                        }
                        .card()
                    } else if pro.products.isEmpty {
                        HStack { ProgressView(); Text("Asking the App Store…").foregroundStyle(.secondary) }
                            .card()
                            .task { await pro.load() }
                    } else {
                        ForEach(pro.products, id: \.id) { product in
                            Button { Task { await pro.buy(product) } } label: { option(product) }
                                .buttonStyle(.plain)
                                .disabled(pro.working)
                        }
                    }

                    if let message = pro.message { Text(message).font(.footnote).foregroundStyle(.orange) }
                    if pro.canTestUnlock { ProTestSwitch() }

                    Button("Restore purchases") { Task { await pro.restore() } }
                        .disabled(pro.working)
                        .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Monthly renews automatically each month at the price shown until you cancel, at least 24 hours before the end of the month, in your Apple Account's Subscriptions. Payment is charged to your Apple Account. Lifetime is paid once. With Family Sharing, your family gets Pro too. One purchase covers iPhone, iPad and Mac.")
                        Link("Terms of use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onChange(of: pro.isPro) { _, unlocked in if unlocked { dismiss() } }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 600)
        #endif
    }

    private var features: [Pro.Feature] {
        guard let reason else { return Pro.Feature.allCases }
        return [reason] + Pro.Feature.allCases.filter { $0 != reason }
    }

    private func option(_ product: Product) -> some View {
        let monthly = product.id == Pro.monthly
        return HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(monthly ? "Monthly" : "Lifetime").font(.headline)
                Text(monthly ? introLine(product) ?? "Cancel any time" : "Pay once, Pro for good").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(product.displayPrice).font(.title3.weight(.bold).monospacedDigit())
                Text(monthly ? "a month" : "once").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(monthly ? Color.secondary.opacity(0.08) : Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(monthly ? Color.secondary.opacity(0.3) : Color.accentColor))
        .accessibilityElement(children: .combine)
    }

    private func introLine(_ product: Product) -> String? {
        guard pro.introEligible, let offer = product.subscription?.introductoryOffer else { return nil }
        let n = offer.period.value * max(1, offer.periodCount)
        let unit: String
        switch offer.period.unit {
        case .day: unit = n == 1 ? "day" : "days"
        case .week: unit = n == 1 ? "week" : "weeks"
        case .month: unit = n == 1 ? "month" : "months"
        case .year: unit = n == 1 ? "year" : "years"
        default: unit = "periods"
        }
        switch offer.paymentMode {
        case .freeTrial: return "Free for \(n) \(unit), then \(product.displayPrice) a month"
        case .payAsYouGo: return "\(offer.displayPrice) a month for \(n) \(unit), then \(product.displayPrice)"
        case .payUpFront: return "\(offer.displayPrice) for \(n) \(unit), then \(product.displayPrice) a month"
        default: return nil
        }
    }
}

/// A Pro feature you don't have yet: what it does, and the way to it.
struct ProLock: View {
    let feature: Pro.Feature
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(glyph: feature.symbol).font(.title3).foregroundStyle(Color.accentColor).frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(feature.title).font(.headline)
                        ProBadge()
                    }
                    Text(feature.detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .card()
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showing) { PaywallView(reason: feature) }
    }
}

struct ProBadge: View {
    var body: some View {
        Text("PRO").font(.caption2.weight(.heavy)).foregroundStyle(.black)
            .padding(.horizontal, 5).background(Color.accentColor, in: Capsule())
    }
}

/// Unlock Pro for testing: TestFlight and Xcode builds made with TESTERS_GET_PRO only, never the App Store version.
struct ProTestSwitch: View {
    @Environment(ProStore.self) private var pro

    var body: some View {
        @Bindable var pro = pro
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $pro.testUnlock) {
                Label("Unlock Pro for testing", systemImage: "hammer.fill").font(.subheadline.weight(.semibold))
            }
            Text("For testing only, free. This switch is only in TestFlight builds; the App Store version doesn't have it.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }
}

extension View {
    func card() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
