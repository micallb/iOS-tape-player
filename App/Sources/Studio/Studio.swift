import Foundation
import Observation
import StoreKit

/// Where Studio access stands. `unknown` only until the first check of the verified
/// entitlements finishes at launch; nothing is granted or taken away while it is.
enum StudioAccess: Equatable {
    case unknown
    case free
    case unlocked
    /// A purchase waiting for approval (Ask to Buy, a payment check).
    case pending
}

/// The Studio product as the App Store describes it.
enum StudioProductState: Equatable {
    case loading
    /// The localized price to show, straight from StoreKit.
    case ready(displayPrice: String)
    /// The App Store doesn't offer it here (offline, not yet set up, a sideloaded copy).
    case unavailable
}

enum StudioPurchaseOutcome: Equatable {
    case unlocked
    case pending
    case cancelled
    case failed(String)
}

enum StudioRestoreOutcome: Equatable {
    case restored
    case nothingToRestore
    case failed(String)
}

/// Where Studio access comes from. The App Store in every real build; the phone-test
/// build swaps in its own (StudioPhoneTest.swift) through the same door, so the test
/// switch exercises exactly the gates the real purchase does.
@MainActor
protocol StudioEntitlementProvider: AnyObject {
    /// Shown in Settings for a test provider; nil for the real one.
    var testBuildLabel: String? { get }
    /// Begin listening for changes that arrive on their own (approvals, refunds, a
    /// purchase made on another device), reporting each new state.
    func start(onChange: @escaping @MainActor (StudioAccess) -> Void)
    func loadProduct() async -> StudioProductState
    /// The access the verified entitlements give right now.
    func currentAccess() async -> StudioAccess
    func purchase() async -> StudioPurchaseOutcome
    func restore() async -> StudioRestoreOutcome
}

/// Spindle Studio: one permanent, non-consumable purchase that unlocks the creative
/// extras. Everything that was free stays free; access only ever changes what can be
/// newly chosen, never what is already stored.
@Observable
final class Studio {
    static let shared = Studio()

    /// The one product. A non-consumable; see docs/STUDIO.md.
    static let productID = "com.chariotventures.spindle.studio.lifetime"

    private(set) var access: StudioAccess = .unknown
    private(set) var product: StudioProductState = .loading
    /// A purchase or restore is under way.
    private(set) var busy = false
    /// Set only by the phone-test build.
    private(set) var testBuildLabel: String? = nil

    @ObservationIgnored private var provider: StudioEntitlementProvider?
    @ObservationIgnored private var started = false

    var isUnlocked: Bool { access == .unlocked }

    /// The access rule: free things always, Studio things once unlocked.
    func allows(_ item: StudioItem?) -> Bool {
        guard item != nil else { return true }
        return access == .unlocked
    }

    /// Whether a Studio choice already saved still shows: yes once unlocked, and while the
    /// first check at launch is still running (so an owner's room doesn't flicker to the
    /// free one for a moment). Only when access is definitely absent does the free
    /// fallback show, and the saved choice is kept for when Studio comes back.
    func keeps(_ item: StudioItem?) -> Bool {
        guard item != nil else { return true }
        return access == .unlocked || access == .unknown
    }

    /// Start at launch: check what's owned (from StoreKit's local, verified record, so it
    /// works offline) and keep listening. Never asks to sign in, never shows a sheet.
    @MainActor
    func start() {
        guard !started else { return }
        started = true
        let p = Self.makeProvider()
        provider = p
        testBuildLabel = p.testBuildLabel
        p.start { [weak self] state in self?.access = state }
        Task { @MainActor in
            await refresh()
            await loadProduct()
        }
    }

    @MainActor
    private static func makeProvider() -> StudioEntitlementProvider {
        #if SPINDLE_STUDIO_PHONE_TEST
        return PhoneTestStudioProvider(real: StoreKitStudioProvider())
        #else
        return StoreKitStudioProvider()
        #endif
    }

    /// Read the verified entitlements again (at launch, on returning to the app, after a
    /// restore). A revoked or refunded purchase drops back to free here; nothing stored is
    /// touched either way.
    @MainActor
    func refresh() async {
        guard let provider else { return }
        let now = await provider.currentAccess()
        // A purchase waiting for approval stays pending until the approval or a refusal arrives.
        if now == .free, access == .pending { return }
        access = now
    }

    @MainActor
    func loadProduct() async {
        guard let provider else { return }
        if case .ready = product { return }
        product = .loading
        product = await provider.loadProduct()
    }

    /// Buy Studio. Only ever called from a button the listener pressed.
    @MainActor
    func purchase() async -> StudioPurchaseOutcome {
        guard let provider, !busy else { return .cancelled }
        busy = true
        defer { busy = false }
        let outcome = await provider.purchase()
        switch outcome {
        case .unlocked: access = .unlocked
        case .pending: access = .pending
        case .cancelled, .failed: break
        }
        return outcome
    }

    /// Restore Purchases: syncs with the App Store (it may ask to sign in, which is why
    /// it only happens on a tap), then reads the entitlements again.
    @MainActor
    func restore() async -> StudioRestoreOutcome {
        guard let provider, !busy else { return .failed("Already working on it.") }
        busy = true
        defer { busy = false }
        let outcome = await provider.restore()
        await refresh()
        return outcome
    }

    #if SPINDLE_STUDIO_PHONE_TEST
    /// The phone-test switch changed the state: take it as the provider reports it.
    @MainActor
    func testSwitchChanged() async {
        guard let provider else { return }
        product = .loading
        access = await provider.currentAccess()
        product = await provider.loadProduct()
    }

    @MainActor var currentProvider: StudioEntitlementProvider? { provider }
    #endif
}

// MARK: - The App Store

/// Studio from the App Store with StoreKit 2: verified transactions only, finished once
/// handled, refunds and revocations honoured on every refresh.
@MainActor
final class StoreKitStudioProvider: StudioEntitlementProvider {
    let testBuildLabel: String? = nil
    private var updates: Task<Void, Never>?
    private var product: Product?

    func start(onChange: @escaping @MainActor (StudioAccess) -> Void) {
        guard updates == nil else { return }
        // For the app's whole life: approvals (Ask to Buy), purchases on another device,
        // refunds and revocations. Tips are left to the tip jar.
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                guard case .verified(let t) = update, t.productID == Studio.productID else { continue }
                await t.finish()
                guard let self else { return }
                onChange(await self.currentAccess())
            }
        }
    }

    func loadProduct() async -> StudioProductState {
        do {
            let found = try await Product.products(for: [Studio.productID])
            guard let p = found.first(where: { $0.id == Studio.productID }) else { return .unavailable }
            product = p
            return .ready(displayPrice: p.displayPrice)
        } catch {
            return .unavailable
        }
    }

    func currentAccess() async -> StudioAccess {
        // Transaction.currentEntitlements holds only verified-or-not transactions that are
        // still in force: a refunded or revoked purchase no longer appears.
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.productID == Studio.productID else { continue }
            if t.revocationDate == nil { return .unlocked }
        }
        return .free
    }

    func purchase() async -> StudioPurchaseOutcome {
        if product == nil { _ = await loadProduct() }
        guard let product else { return .failed("Spindle Studio isn't available from the App Store right now. Try again later.") }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else {
                    return .failed("The App Store couldn't confirm that purchase, so Studio wasn't unlocked. Nothing was charged twice; try Restore Purchases later.")
                }
                await t.finish()
                return t.revocationDate == nil ? .unlocked : .failed("That purchase was refunded or revoked.")
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            return .failed("The App Store couldn't complete the purchase just now. Check the connection and try again.")
        }
    }

    func restore() async -> StudioRestoreOutcome {
        do {
            try await AppStore.sync()
        } catch {
            if let e = error as? StoreKitError, case .userCancelled = e { return .failed("Restore was cancelled.") }
            return .failed("The App Store couldn't be reached. Check the connection and try again.")
        }
        return await currentAccess() == .unlocked ? .restored : .nothingToRestore
    }
}
