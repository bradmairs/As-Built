import Foundation
import Observation
import StoreKit
import AsBuiltCore

/// As-Built Pro, bought and checked with StoreKit 2 on the device : no server, no third-party SDK, so the
/// privacy label stays "Data Not Collected". Prices come from the App Store, in the buyer's currency.
///
/// Ported from SETSTRA's ProStore. Unlock Pro for testing: Pro starts locked; a tester opens Pro and turns on the
/// switch. Only in TestFlight and Xcode builds made with TESTERS_GET_PRO, never in an App Store copy.
@MainActor @Observable
final class ProStore {
    /// Pro is unlocked: a lifetime purchase, a monthly plan that's current, or unlocked for testing.
    private(set) var isPro: Bool
    /// Pro was bought (in TestFlight, a free sandbox purchase), as opposed to unlocked for testing.
    private(set) var purchased = false
    /// Pro is on only because a tester unlocked it for testing.
    var forTesters: Bool { isPro && !purchased }
    /// This build may unlock Pro for testing: TestFlight or Xcode, made with TESTERS_GET_PRO.
    var canTestUnlock: Bool { Self.testersGetPro && testBuild }
    /// Pro unlocked for testing, off until a tester turns it on, and honoured only where `canTestUnlock`.
    var testUnlock = UserDefaults.standard.bool(forKey: ProStore.testKey) {
        didSet {
            defaults.set(testUnlock, forKey: Self.testKey)
            Task { await refresh() }
        }
    }
    /// The monthly plan first, then lifetime.
    private(set) var products: [Product] = []
    /// The monthly plan's introductory offer, if Apple says you can have it.
    private(set) var introEligible = false
    private(set) var working = false
    var message: String?
    /// The App Store was asked for the products and gave none (they aren't set up, or it couldn't be reached).
    private(set) var productsMissing = false
    /// A TestFlight or Xcode build, where purchases are free sandbox ones.
    private(set) var testBuild = false

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private let defaults = UserDefaults.standard
    private static let cacheKey = "pro.unlocked"
    private static let testKey = "pro.testerUnlock"

    init() {
        // The last answer, until StoreKit gives a fresh one a moment after launch.
        isPro = defaults.bool(forKey: Self.cacheKey)
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task { [weak self] in
            let test = await Self.isTestBuild()
            self?.testBuild = test
            await self?.load()
            await self?.refresh()
        }
    }

    /// Unlock Pro for testing (SETSTRA's rule): every TestFlight and Xcode build made with TESTERS_GET_PRO
    /// (set in project.yml) shows a switch that unlocks Pro without buying it. App Review installs the same kind of build and Apple can't tell it from a
    /// tester's, so a free unlock it can see risks a rejection (guideline 3.1.1): TESTERS_GET_PRO is turned off for the
    /// build that's submitted (docs/xcode-cloud.md). App Store copies never get it.
    static var testersGetPro: Bool {
        #if TESTERS_GET_PRO
        return true
        #else
        return false
        #endif
    }

    /// Whether this copy came from TestFlight or Xcode rather than the App Store.
    ///
    /// Apple's record of the app (`AppTransaction`) is asked first, verified or not: the switch is only for
    /// testing, so its environment is enough. Where that can't be had (no App Store account on the phone, no network
    /// at launch, which kept the switch from other testers), TestFlight's own sign is used: its receipt is a sandbox
    /// one. A copy from the App Store has neither, so it never gets the switch.
    private static func isTestBuild() async -> Bool {
        #if DEBUG
        return true
        #else
        if let result = try? await AppTransaction.shared {
            switch result {
            case .verified(let app), .unverified(let app, _):
                if app.environment != .production { return true }
            }
        }
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    /// Asks again whether this is a test build, if it wasn't known to be one (the app coming back to the front).
    func checkTestBuild() async {
        guard !testBuild else { return }
        if await Self.isTestBuild() {
            testBuild = true
            await refresh()
        }
    }

    func load() async {
        productsMissing = false
        guard let found = try? await Product.products(for: Pro.products), !found.isEmpty else {
            productsMissing = true
            return
        }
        products = found.sorted { Pro.products.firstIndex(of: $0.id) ?? 9 < Pro.products.firstIndex(of: $1.id) ?? 9 }
        if let monthly = products.first(where: { $0.id == Pro.monthly }), let sub = monthly.subscription {
            introEligible = await sub.isEligibleForIntroOffer
        }
    }

    /// Ask StoreKit what's unlocked now.
    func refresh() async {
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Pro.products.contains(t.productID), t.revocationDate == nil {
                unlocked = true
            }
        }
        purchased = unlocked
        isPro = unlocked || (canTestUnlock && testUnlock)
        defaults.set(isPro, forKey: Self.cacheKey)
    }

    func buy(_ product: Product) async {
        guard !working else { return }
        working = true
        defer { working = false }
        message = nil
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)):
                await t.finish()
                await refresh()
            case .success(.unverified):
                message = "The App Store couldn't confirm that purchase. Try Restore purchases in a moment."
            case .pending:
                message = "Waiting for approval (Ask to Buy, or the bank). Pro unlocks as soon as it's through."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "The purchase didn't go through: \(error.localizedDescription)"
        }
    }

    /// Restore purchases: ask the App Store to sync, then check again.
    func restore() async {
        working = true
        defer { working = false }
        message = nil
        do {
            try await StoreKit.AppStore.sync()
        } catch {
            message = "Couldn't reach the App Store: \(error.localizedDescription)"
        }
        await refresh()
        if !isPro && message == nil { message = "No Pro purchase found for this Apple Account." }
    }
}
