// The Studio phone-test switch. Compiled ONLY in the StudioPhoneTest configuration
// (SPINDLE_STUDIO_PHONE_TEST, set in project.yml for that configuration alone): Debug,
// Release and the App Store flavour never contain a line of it. scripts/check_studio_isolation.py
// and the guards below fail the build if that ever changes.
//
// It is not a purchase, a receipt or a release behaviour. It stands in for the App Store
// behind the same StudioEntitlementProvider door, so every gate the real purchase passes
// through is the one being tested.

#if SPINDLE_STUDIO_PHONE_TEST && APPSTORE
#error("The Studio phone-test switch must never be built into the App Store flavour.")
#endif

#if SPINDLE_STUDIO_PHONE_TEST
import StoreKit
import SwiftUI

/// What the test switch makes the entitlement report.
enum StudioTestMode: String, CaseIterable, Identifiable {
    /// Not unlocked: the upgrade sheet and every lock to try. A test "purchase" from the
    /// sheet unlocks with no transaction at all.
    case free
    /// Unlocked, as if bought.
    case unlocked
    /// The product loads, but buying it waits for approval (Ask to Buy).
    case pending
    /// The App Store has no product to offer (offline, not set up).
    case unavailable
    /// Was unlocked, then refunded or revoked: back to free, nothing stored touched.
    case revoked
    /// The real App Store through StoreKit (a sideloaded copy normally finds no product).
    case storeKit

    var id: String { rawValue }

    var name: String {
        switch self {
        case .free: "Free"
        case .unlocked: "Studio unlocked"
        case .pending: "Purchase pending"
        case .unavailable: "Store unavailable"
        case .revoked: "Revoked (refund)"
        case .storeKit: "Real StoreKit"
        }
    }
}

@MainActor
final class PhoneTestStudioProvider: StudioEntitlementProvider {
    let testBuildLabel: String? = "Studio phone-test build"
    private let real: StoreKitStudioProvider
    private let d = UserDefaults.standard
    private var onChange: (@MainActor (StudioAccess) -> Void)?

    static let modeKey = "studioTest.mode"
    /// A test purchase was made (so Restore finds it, and Revoke takes it away).
    static let ownedKey = "studioTest.owned"

    init(real: StoreKitStudioProvider) { self.real = real }

    var mode: StudioTestMode {
        get { d.string(forKey: Self.modeKey).flatMap(StudioTestMode.init(rawValue:)) ?? .free }
        set { d.set(newValue.rawValue, forKey: Self.modeKey) }
    }

    private var owned: Bool {
        get { d.bool(forKey: Self.ownedKey) }
        set { d.set(newValue, forKey: Self.ownedKey) }
    }

    func start(onChange: @escaping @MainActor (StudioAccess) -> Void) {
        self.onChange = onChange
        real.start(onChange: { [weak self] state in
            guard let self, self.mode == .storeKit else { return }
            onChange(state)
        })
    }

    func loadProduct() async -> StudioProductState {
        switch mode {
        case .storeKit: return await real.loadProduct()
        case .unavailable: return .unavailable
        case .free, .unlocked, .pending, .revoked: return .ready(displayPrice: "Test · no charge")
        }
    }

    func currentAccess() async -> StudioAccess {
        switch mode {
        case .storeKit: return await real.currentAccess()
        case .unlocked: return .unlocked
        case .free, .pending, .unavailable, .revoked: return .free
        }
    }

    func purchase() async -> StudioPurchaseOutcome {
        switch mode {
        case .storeKit:
            return await real.purchase()
        case .unavailable:
            return .failed("Spindle Studio isn't available from the App Store right now. Try again later. (Test: store unavailable.)")
        case .pending:
            return .pending
        case .free, .revoked, .unlocked:
            // A short pause, like the real sheet, then unlocked. No transaction exists.
            try? await Task.sleep(for: .milliseconds(600))
            owned = true
            mode = .unlocked
            return .unlocked
        }
    }

    func restore() async -> StudioRestoreOutcome {
        switch mode {
        case .storeKit:
            return await real.restore()
        case .unavailable:
            return .failed("The App Store couldn't be reached. Check the connection and try again. (Test: store unavailable.)")
        case .free, .pending, .revoked, .unlocked:
            try? await Task.sleep(for: .milliseconds(400))
            if owned || mode == .unlocked {
                owned = true
                mode = .unlocked
                return .restored
            }
            return .nothingToRestore
        }
    }

    // MARK: the switch

    func set(_ new: StudioTestMode) {
        switch new {
        case .unlocked: owned = true
        case .revoked: owned = false
        case .free, .pending, .unavailable, .storeKit: break
        }
        mode = new
    }

    /// Back to a fresh install's Studio state: free, nothing owned.
    func reset() {
        d.removeObject(forKey: Self.modeKey)
        d.removeObject(forKey: Self.ownedKey)
    }

    /// A pending test purchase approved (as a parent would with Ask to Buy).
    func approvePending() {
        owned = true
        mode = .unlocked
        onChange?(.unlocked)
    }

    /// A pending test purchase declined.
    func declinePending() {
        mode = .free
        onChange?(.free)
    }
}

/// Settings › Developer › Studio Testing (phone-test build only).
struct StudioTestingView: View {
    @State private var studio = Studio.shared
    @State private var mode: StudioTestMode = .free
    @State private var note: String?

    private var provider: PhoneTestStudioProvider? { StudioTestingView.provider }

    /// The provider Studio is using in this build.
    @MainActor static var provider: PhoneTestStudioProvider? {
        Studio.shared.phoneTestProvider
    }

    var body: some View {
        Form {
            Section {
                Label("TEST BUILD · NOT A PURCHASE", systemImage: "testtube.2")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(.orange)
                Text("This switch exists only in the Studio phone-test build. It changes what the Studio entitlement reports, through the same code the App Store purchase uses. No money moves and no receipt is made. Release and App Store builds don't contain it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Studio access", selection: $mode) {
                    ForEach(StudioTestMode.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Studio access")
            } footer: {
                Text("Changes apply at once and are kept across launches, so you can relaunch to check persistence. \"Real StoreKit\" asks the App Store, which normally has no product for a sideloaded copy.")
            }

            Section("Now") {
                LabeledContent("Entitlement", value: describe(studio.access))
                LabeledContent("Product", value: describe(studio.product))
            }

            Section("Playing") {
                NavigationLink("Car and Lock Screen log") { ControlsLogView() }
            }

            if mode == .pending {
                Section("Pending purchase") {
                    Button("Approve it (as Ask to Buy would)") {
                        provider?.approvePending()
                        mode = .unlocked
                    }
                    Button("Decline it", role: .destructive) {
                        provider?.declinePending()
                        mode = .free
                    }
                }
            }

            Section {
                Button("Revoke Studio (simulate a refund)") { mode = .revoked }
                    .disabled(mode != .unlocked)
                Button("Restore Purchases") {
                    Task { @MainActor in
                        switch await studio.restore() {
                        case .restored: note = "Restored: Studio is unlocked."
                        case .nothingToRestore: note = "Nothing to restore: no test purchase on record."
                        case .failed(let why): note = why
                        }
                        mode = provider?.mode ?? mode
                    }
                }
                Button("Reset Studio test state", role: .destructive) {
                    provider?.reset()
                    mode = .free
                    note = "Reset: free, no test purchase on record. Your tapes and settings were not touched."
                }
            } footer: {
                Text("Revoking or resetting never deletes anything: Studio choices you made are kept and come back when Studio does.")
            }
        }
        .navigationTitle("Studio Testing")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { mode = provider?.mode ?? .free }
        .onChange(of: mode) { _, new in
            guard provider?.mode != new else { return }
            provider?.set(new)
            Task { @MainActor in await studio.testSwitchChanged() }
        }
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func describe(_ a: StudioAccess) -> String {
        switch a {
        case .unknown: "Checking…"
        case .free: "Free"
        case .unlocked: "Unlocked"
        case .pending: "Pending approval"
        }
    }

    private func describe(_ p: StudioProductState) -> String {
        switch p {
        case .loading: "Loading…"
        case .ready(let price): price
        case .unavailable: "Unavailable"
        }
    }
}

extension Studio {
    /// The test provider, in the phone-test build.
    @MainActor var phoneTestProvider: PhoneTestStudioProvider? { currentProvider as? PhoneTestStudioProvider }
}
#endif
