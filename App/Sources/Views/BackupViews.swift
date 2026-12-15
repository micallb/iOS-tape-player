import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Settings › Your tapes: back the whole collection up to Files, or restore it.
struct BackupSection: View {
    @Environment(TapeLibrary.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(DeckController.self) private var deck
    @State private var busy: String?
    @State private var made: MadeFile?
    @State private var picking = false
    @State private var opened: (manifest: Backup.Manifest, folder: URL)?
    @State private var message: String?

    var body: some View {
        Section {
            Button { backUp() } label: {
                Label("Back up to Files…", systemImage: "externaldrive.badge.timemachine")
            }
            Button { picking = true } label: {
                Label("Restore from a backup…", systemImage: "clock.arrow.circlepath")
            }
            if let busy {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(busy).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Your tapes")
        } footer: {
            Text("A backup is one file with every tape, recording, cover and setting. Keep it in iCloud Drive or on a computer, and open it on any iPhone with Spindle to bring everything back. Restoring replaces the tapes on this iPhone.")
        }
        .disabled(busy != nil)
        .sheet(item: $made, onDismiss: { if let made { try? FileManager.default.removeItem(at: made.url) }; made = nil }) { file in
            ExportPicker(file: file.url) { saved in
                if saved { message = "Backed up. Keep the file somewhere safe, like iCloud Drive." }
                try? FileManager.default.removeItem(at: file.url)
                made = nil
            }
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.spindleBackup]) { result in
            guard case .success(let url) = result else { return }
            check(url)
        }
        .confirmationDialog(opened.map(Self.question) ?? "", isPresented: Binding(
            get: { opened != nil },
            set: { if !$0, let o = opened { try? FileManager.default.removeItem(at: o.folder); opened = nil } }
        ), titleVisibility: .visible) {
            Button("Replace with the backup", role: .destructive) { restore() }
            Button("Cancel", role: .cancel) {}
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    static func question(_ o: (manifest: Backup.Manifest, folder: URL)) -> String {
        let n = o.manifest.tapes
        let when = o.manifest.created.formatted(date: .abbreviated, time: .shortened)
        return "Replace everything on this iPhone with the backup from \(when) (\(n) tape\(n == 1 ? "" : "s"))?"
    }

    private func backUp() {
        busy = "Backing up…"
        Task { @MainActor in
            defer { busy = nil }
            do {
                made = MadeFile(url: try await Backup.make(library: library, settings: settings))
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func check(_ url: URL) {
        busy = "Opening the backup…"
        Task { @MainActor in
            defer { busy = nil }
            do {
                let (manifest, folder) = try await Backup.open(url)
                opened = (manifest, folder)
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func restore() {
        guard let o = opened else { return }
        opened = nil
        do {
            try Backup.replace(with: o.folder, library: library, settings: settings, deck: deck)
            message = "Restored \(o.manifest.tapes) tape\(o.manifest.tapes == 1 ? "" : "s")."
        } catch {
            message = error.localizedDescription
        }
    }
}

/// A file Spindle made, waiting to be saved.
struct MadeFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// "Save to Files" for a file Spindle made.
struct ExportPicker: UIViewControllerRepresentable {
    let file: URL
    let done: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(done) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let done: (Bool) -> Void
        init(_ done: @escaping (Bool) -> Void) { self.done = done }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { done(true) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { done(false) }
    }
}

/// A backup opened from Files or AirDrop ("Open in Spindle"): ask, then restore.
struct OpenedBackupPrompt: ViewModifier {
    @Binding var file: URL?
    let toast: (String) -> Void
    @Environment(TapeLibrary.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(DeckController.self) private var deck
    @State private var opened: (manifest: Backup.Manifest, folder: URL)?

    func body(content: Content) -> some View {
        content
            .onChange(of: file) { _, url in
                guard let url else { return }
                Task { @MainActor in
                    defer {
                        // "Open in" leaves a copy in Documents/Inbox: it isn't needed now.
                        if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
                        file = nil
                    }
                    do {
                        let (m, folder) = try await Backup.open(url)
                        opened = (m, folder)
                    } catch {
                        toast(error.localizedDescription)
                    }
                }
            }
            .confirmationDialog(opened.map(BackupSection.question) ?? "", isPresented: Binding(
                get: { opened != nil },
                set: { if !$0, let o = opened { try? FileManager.default.removeItem(at: o.folder); opened = nil } }
            ), titleVisibility: .visible) {
                Button("Replace with the backup", role: .destructive) {
                    guard let o = opened else { return }
                    opened = nil
                    do {
                        try Backup.replace(with: o.folder, library: library, settings: settings, deck: deck)
                        toast("Restored \(o.manifest.tapes) tape\(o.manifest.tapes == 1 ? "" : "s")")
                    } catch {
                        toast(error.localizedDescription)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
    }
}
