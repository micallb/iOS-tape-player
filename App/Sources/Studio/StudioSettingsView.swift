import SwiftUI

/// Settings › Spindle Studio: one entry for where Studio stands, the sheet, and Restore.
struct StudioSettingsSection: View {
    @State private var studio = Studio.shared

    var body: some View {
        Section {
            NavigationLink {
                StudioSettingsView()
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
    @State private var message: String?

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
                Button("Restore Purchases") {
                    Task { @MainActor in
                        switch await studio.restore() {
                        case .restored: message = "Spindle Studio is restored."
                        case .nothingToRestore: message = "There's no Spindle Studio purchase to restore for this Apple Account."
                        case .failed(let why): message = why
                        }
                    }
                }
                .disabled(studio.busy)
            } footer: {
                Text("A one-time purchase, kept for good. Restore Purchases brings it to a new iPhone or back after a reinstall. Tips are separate and never unlock Studio.")
            }

            Section("Included") {
                ForEach(StudioFeatureGroup.allCases) { g in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: g.symbol).frame(width: 26).foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.title)
                            Text(g.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                NavigationLink("Listening journal") {
                    ListeningJournalView()
                }
            } footer: {
                Text("Rooms, lighting and crates are in Settings › Look; cassettes in each tape's editor; players in Settings › Player; exports in a tape's menu on the shelf.")
            }
        }
        .navigationTitle("Spindle Studio")
        .navigationBarTitleDisplayMode(.inline)
        .task { await studio.refresh() }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }
}
