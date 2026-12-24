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
                            HStack(spacing: ChromeSpace.m) {
                                Image(systemName: jar.symbol(of: p))
                                    .frame(width: 28)
                                    .foregroundStyle(.chromeAccent())
                                    .accessibilityHidden(true)
                                Text(jar.name(of: p)).foregroundStyle(.primary)
                                Spacer()
                                if jar.buying == p.id {
                                    ProgressView()
                                } else {
                                    // The App Store's own price, as it gives it.
                                    Text(p.displayPrice)
                                        .font(ChromeType.numeric.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(minHeight: ChromeMetrics.row)
                            .contentShape(Rectangle())
                        }
                        .disabled(jar.buying != nil)
                        .accessibilityLabel("\(jar.name(of: p)), \(p.displayPrice)")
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
        let base = "A tip helps an independent developer keep making Spindle. It's optional and unlocks nothing: everything in Spindle is yours whether you tip or not."
        guard jar.given > 0 else { return base }
        return base + " You've tipped \(jar.given) time\(jar.given == 1 ? "" : "s"). Thank you."
    }
}
