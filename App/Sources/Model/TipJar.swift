import Foundation
import Observation
import StoreKit

/// Optional tips for the developer, as consumable in-app purchases. A tip buys nothing:
/// every feature is the same whether you tip or not.
///
/// The products are set up in App Store Connect (Monetization › In-App Purchases), as
/// Consumable, with exactly these product IDs. Until they exist, the sideloaded build
/// shows them as placeholders; the App Store build shows only tips that can be left.
@MainActor
@Observable
final class TipJar {
    static let shared = TipJar()

    /// Product IDs, cheapest first, and what each one is in the jar. `planned` is the
    /// price meant for it, shown only on a placeholder: a real tip shows the App Store's own.
    static let tips: [(id: String, name: String, symbol: String, planned: String)] = [
        ("com.chariotventures.spindle.tip.blank", "A blank tape", "recordingtape", "$0.99"),
        ("com.chariotventures.spindle.tip.c90", "A C90", "recordingtape.circle", "$2.99"),
        ("com.chariotventures.spindle.tip.box", "A box of blanks", "shippingbox", "$9.99"),
        ("com.chariotventures.spindle.tip.deck", "The next deck", "hifispeaker", "$24.99"),
    ]

    /// Tips that can't be bought yet must never show in the App Store build.
    static var showsPlaceholders: Bool {
        #if APPSTORE
        false
        #else
        true
        #endif
    }

    private(set) var products: [Product] = []
    private(set) var buying: String?
    /// How many tips this iPhone has given, for the thank-you.
    private(set) var given = UserDefaults.standard.integer(forKey: "tipsGiven")

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var loaded = false

    /// Start at launch: a tip that finished while Spindle wasn't looking (approved by a
    /// parent with Ask to Buy, or interrupted) is counted and closed off here.
    func listen() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                guard case .verified(let t) = update else { continue }
                if Self.tips.contains(where: { $0.id == t.productID }) {
                    await t.finish()
                    self?.thank()
                }
            }
        }
    }

    func load() async {
        guard !loaded else { return }
        let found = (try? await Product.products(for: Self.tips.map(\.id))) ?? []
        products = found.sorted { $0.price < $1.price }
        loaded = !found.isEmpty
    }

    func name(of p: Product) -> String { Self.tips.first { $0.id == p.id }?.name ?? p.displayName }
    func symbol(of p: Product) -> String { Self.tips.first { $0.id == p.id }?.symbol ?? "heart" }

    /// Leave a tip. Returns a line for the listener, or nil if they changed their mind.
    func tip(_ p: Product) async -> String? {
        buying = p.id
        defer { buying = nil }
        do {
            switch try await p.purchase() {
            case .success(let result):
                guard case .verified(let t) = result else { return "That tip couldn't be confirmed, so it wasn't taken." }
                await t.finish()
                thank()
                return "Thank you! That keeps the reels turning."
            case .pending:
                return "Your tip is waiting for approval. Thank you!"
            case .userCancelled:
                return nil
            @unknown default:
                return nil
            }
        } catch {
            return "The App Store couldn't take the tip just now."
        }
    }

    private func thank() {
        given += 1
        UserDefaults.standard.set(given, forKey: "tipsGiven")
    }
}
