import SwiftUI
import UIKit

/// The one Studio sheet: what Studio is, its one-time price from the App Store, Unlock,
/// Restore Purchases and a way out. Shown only when the listener asks for something in
/// Studio or opens it in Settings; never at launch, never over playback on its own.
@MainActor
enum StudioUpsell {
    /// Offer Studio for `item`. If it gets unlocked here, `then` runs once, so the choice
    /// that led here is made after all; cancelling leaves everything as it was.
    static func present(for item: StudioItem?, then action: (() -> Void)? = nil) {
        guard let top = topController(), !(top is StudioSheetHost) else { return }
        let host = StudioSheetHost(rootView: AnyView(EmptyView()))
        var closed = false
        host.rootView = AnyView(
            StudioUpsellView(item: item, close: { [weak host] unlocked in
                guard !closed else { return }
                closed = true
                host?.dismiss(animated: true) {
                    // The choice that led here, made once now that it's allowed.
                    if unlocked { action?() }
                }
            })
            .preferredColorScheme(.dark)
        )
        host.modalPresentationStyle = .pageSheet
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
        }
        top.present(host, animated: true)
    }

    private static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}

final class StudioSheetHost: UIHostingController<AnyView> {}

extension Studio {
    /// Do `action` if `item` may be used; otherwise offer Studio, and do it once unlocked.
    @MainActor
    func gate(_ item: StudioItem?, then action: @escaping () -> Void) {
        if allows(item) {
            action()
        } else {
            StudioUpsell.present(for: item, then: action)
        }
    }
}

struct StudioUpsellView: View {
    let item: StudioItem?
    let close: (_ unlocked: Bool) -> Void
    @State private var studio = Studio.shared
    /// How the last purchase or restore went, shown in place under the buttons.
    @State private var outcome: StatusRow.Status?
    @State private var unlockedHere = false

    private let gold = Color(red: 0.86, green: 0.72, blue: 0.46)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: ChromeSpace.xl) {
                    header
                    if let item {
                        Label("\(item.title) is part of Spindle Studio.", systemImage: item.symbol)
                            .font(ChromeType.control)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(ChromeSpace.m)
                            .background(RoundedRectangle(cornerRadius: ChromeMetrics.groupRadius).fill(Color.primary.opacity(0.06)))
                    }
                    StudioPreviewStrip()
                    VStack(alignment: .leading, spacing: ChromeSpace.l) {
                        ForEach(StudioFeatureGroup.allCases) { g in
                            HStack(alignment: .top, spacing: ChromeSpace.m) {
                                // The gold stays a small accent: the mark and the one button.
                                Image(systemName: g.symbol)
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(g.title).font(.body.weight(.semibold))
                                    Text(g.detail).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Text("Everything you have now stays free: all twenty players, the rooms, labels, tapes, editing, 2D and 3D, backups. Studio adds to it.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    actions
                }
                .padding(ChromeSpace.xl - 4)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { close(false) }
                        .disabled(studio.busy)
                }
            }
            .task { await studio.loadProduct() }
            .onChange(of: studio.access) { _, now in
                // Unlocked from elsewhere while this was open (an Ask to Buy approval).
                if now == .unlocked, !unlockedHere { unlockedHere = true; close(true) }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            if let label = studio.testBuildLabel {
                Text(label.uppercased())
                    .font(.caption2.weight(.heavy))
                    .tracking(1)
                    .foregroundStyle(.orange)
            }
            Image(systemName: "recordingtape")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(gold)
            Text("Spindle Studio")
                .font(.largeTitle.weight(.semibold))
            Text("One purchase, yours for good. No subscription, no account.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: ChromeSpace.m) {
            switch studio.access {
            case .unlocked:
                Label("Studio is unlocked. Thank you!", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(gold)
                Button("Done") { close(true) }
                    .buttonStyle(.borderedProminent)
                    .tint(gold)
            case .pending:
                Label("Waiting for approval. Studio unlocks as soon as it's approved.", systemImage: "hourglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            case .unknown, .free:
                unlockButton
            }
            if let outcome { StatusRow(state: outcome) }
            Button {
                outcome = nil
                Task { @MainActor in
                    switch await studio.restore() {
                    case .restored:
                        unlockedHere = true
                        close(true)
                    case .nothingToRestore:
                        outcome = .info("There's no Spindle Studio purchase to restore for this Apple Account.")
                    case .failed(let why):
                        outcome = .problem("Couldn't restore", remedy: why)
                    }
                }
            } label: {
                Text("Restore Purchases").font(.subheadline).frame(minHeight: ChromeMetrics.hit)
            }
            .disabled(studio.busy)
            Text("A one-time, non-consumable in-app purchase. Tips in Settings are separate and don't unlock Studio.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var unlockButton: some View {
        switch studio.product {
        case .loading:
            StatusRow(state: .working("Getting the price from the App Store…")).frame(minHeight: 50)
        case .unavailable:
            StatusRow(state: .problem("Spindle Studio isn't available from the App Store right now.",
                                      remedy: "Check the connection; nothing has been charged."),
                      retry: { Task { @MainActor in await studio.loadProduct() } })
        case .ready(let price):
            Button {
                outcome = nil
                Task { @MainActor in
                    switch await studio.purchase() {
                    case .unlocked:
                        unlockedHere = true
                        close(true)
                    case .pending:
                        outcome = .info("Your purchase is waiting for approval. Studio unlocks as soon as it's approved.")
                    case .cancelled:
                        break
                    case .failed(let why):
                        outcome = .problem("The purchase didn't go through", remedy: why)
                    }
                }
            } label: {
                HStack {
                    if studio.busy { ProgressView().tint(.black) }
                    Text("Unlock Studio · \(price)").font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(gold)
            .foregroundStyle(.black)
            .disabled(studio.busy)
        }
    }
}

/// A row of small, real previews of Studio content: the two rooms and the three players.
private struct StudioPreviewStrip: View {
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(["japanese_electronics_landscape", "record_shop_landscape"], id: \.self) { name in
                    if let img = Skin.thumbnail(name, maxPixels: 360) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: 150, height: 100)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                ForEach(PlayerModel.studio) { m in
                    if let img = Skin.thumbnail("face_\(m.id)", maxPixels: 300) {
                        Image(uiImage: img).resizable().scaledToFit()
                            .frame(width: 110, height: 100)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
