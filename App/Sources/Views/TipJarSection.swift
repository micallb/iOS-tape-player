import StoreKit
import SwiftUI

/// Settings › Keep the reels turning: the tip jar. Hidden until the App Store has the
/// tips to offer.
struct TipJarSection: View {
    @State private var jar = TipJar.shared
    @State private var message: String?

    var body: some View {
        Group {
            if !jar.products.isEmpty {
                Section {
                    ForEach(jar.products, id: \.id) { p in
                        Button {
                            Task { @MainActor in message = await jar.tip(p) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: jar.symbol(of: p))
                                    .frame(width: 26)
                                    .foregroundStyle(.tint)
                                Text(jar.name(of: p)).foregroundStyle(.primary)
                                Spacer()
                                if jar.buying == p.id {
                                    ProgressView()
                                } else {
                                    Text(p.displayPrice)
                                        .font(.callout.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(jar.buying != nil)
                    }
                } header: {
                    Text("Keep the reels turning")
                } footer: {
                    Text(footer)
                }
            }
        }
        .task { await jar.load() }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private var footer: String {
        let base = "Enjoying Spindle? A tip helps an independent developer keep making it. It's entirely optional: everything in Spindle is yours whether you tip or not."
        guard jar.given > 0 else { return base }
        return base + " You've tipped \(jar.given) time\(jar.given == 1 ? "" : "s") — thank you."
    }
}
