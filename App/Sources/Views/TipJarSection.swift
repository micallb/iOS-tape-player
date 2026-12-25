import StoreKit
import SwiftUI

/// Settings › Keep the reels turning: the tip jar. Until the App Store has the tips
/// to offer, the sideloaded build shows what they will be.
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
                            row(symbol: jar.symbol(of: p), name: jar.name(of: p)) {
                                if jar.buying == p.id {
                                    ProgressView()
                                } else {
                                    // The App Store's own price, as it gives it.
                                    Text(p.displayPrice)
                                        .font(ChromeType.numeric.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(jar.buying != nil)
                        .accessibilityLabel("\(jar.name(of: p)), \(p.displayPrice)")
                    }
                } header: {
                    Text("Keep the reels turning")
                } footer: {
                    Text(footer)
                }
            } else if TipJar.showsPlaceholders {
                Section {
                    ForEach(TipJar.tips, id: \.id) { t in
                        Button {
                            message = "Tips open when Spindle is on the App Store. Thank you for the thought!"
                        } label: {
                            row(symbol: t.symbol, name: t.name) {
                                Text(t.planned)
                                    .font(ChromeType.numeric.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .accessibilityLabel("\(t.name), \(t.planned), not open yet")
                    }
                } header: {
                    Text("Keep the reels turning")
                } footer: {
                    Text(footer + " Tips open when Spindle is on the App Store.")
                }
            }
        }
        .task { await jar.load() }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func row(symbol: String, name: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: ChromeSpace.m) {
            Image(systemName: symbol)
                .frame(width: 28)
                .foregroundStyle(.chromeAccent())
                .accessibilityHidden(true)
            Text(name).foregroundStyle(.primary)
            Spacer()
            trailing()
        }
        .frame(minHeight: ChromeMetrics.row)
        .contentShape(Rectangle())
    }

    private var footer: String {
        let base = "A tip helps an independent developer keep making Spindle. It's optional and unlocks nothing: Spindle works the same whether you tip or not."
        guard jar.given > 0 else { return base }
        return base + " You've tipped \(jar.given) time\(jar.given == 1 ? "" : "s"). Thank you."
    }
}
