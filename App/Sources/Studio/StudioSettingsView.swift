import SwiftUI

/// Settings › Spindle Studio: one entry for where Studio stands, the sheet, and Restore.
struct StudioSettingsSection: View {
    @State private var studio = Studio.shared

    var body: some View {
        Section {
            NavigationLink {
                StudioSettingsView().pushedPage()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "recordingtape")
                        .foregroundStyle(Color(red: 0.86, green: 0.72, blue: 0.46))
                        .frame(width: 26)
                    Text("Spindle Studio")
                    Spacer()
                    Text(status).font(.callout).foregroundStyle(.secondary)
                }
            }
        } footer: {
            if let label = studio.testBuildLabel {
                Text("\(label): Studio access is set in Developer › Studio Testing below.")
            }
        }
    }

    private var status: String {
        switch studio.access {
        case .unknown: "Checking…"
        case .free: "Not unlocked"
        case .unlocked: "Unlocked"
        case .pending: "Pending"
        }
    }
}

struct StudioSettingsView: View {
    @State private var studio = Studio.shared
    /// How Restore Purchases went, shown in place.
    @State private var restored: StatusRow.Status?

    var body: some View {
        Form {
            Section {
                switch studio.access {
                case .unlocked:
                    Label("Studio is unlocked on this Apple Account.", systemImage: "checkmark.seal.fill")
                case .pending:
                    Label("Your purchase is waiting for approval.", systemImage: "hourglass")
                case .unknown:
                    Label("Checking your purchases…", systemImage: "ellipsis")
                case .free:
                    Button {
                        StudioUpsell.present(for: nil)
                    } label: {
                        Label("See Spindle Studio", systemImage: "sparkles")
                    }
                }
                Button {
                    restored = nil
                    Task { @MainActor in
                        switch await studio.restore() {
                        case .restored: restored = .done("Spindle Studio is restored.")
                        case .nothingToRestore: restored = .info("There's no Spindle Studio purchase to restore for this Apple Account.")
                        case .failed(let why): restored = .problem("Couldn't restore", remedy: why)
                        }
                    }
                } label: {
                    Label("Restore Purchases", systemImage: ChromeSymbol.retry)
                        .frame(minHeight: ChromeMetrics.hit)
                }
                .disabled(studio.busy)
                if studio.busy {
                    StatusRow(state: .working("Checking with the App Store…"))
                } else if let restored {
                    StatusRow(state: restored)
                }
            } footer: {
                Text("A one-time purchase, kept for good. Restore Purchases brings it to a new iPhone or back after a reinstall. Tips are separate and never unlock Studio.")
            }

            Section("Included") {
                ForEach(StudioFeatureGroup.allCases) { g in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: g.symbol).frame(width: 28).foregroundStyle(.chromeAccent()).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.title)
                            Text(g.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                NavigationLink {
                    ListeningJournalView().pushedPage()
                } label: {
                    SettingsNavRow(symbol: "book.closed", title: "Listening journal", summary: "Time spent with each tape")
                }
            } footer: {
                Text("Rooms, players, lighting and crates are in Settings › Your listening space; cassettes and saved Designs in each tape's editor; exports in a tape's menu on the shelf.")
            }
        }
        .navigationTitle("Spindle Studio")
        .navigationBarTitleDisplayMode(.inline)
        .task { await studio.refresh() }
    }
}
