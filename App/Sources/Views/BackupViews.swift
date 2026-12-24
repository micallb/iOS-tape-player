import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Settings › Your tapes: back the whole collection up to Files, or restore it.
struct BackupSection: View {
    @Environment(TapeLibrary.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(DeckController.self) private var deck
    @State private var busy: String?
    @State private var picking = false
    @State private var opened: (manifest: Backup.Manifest, folder: URL)?
    /// How the last backup or restore went, shown in place (not as an alert).
    @State private var outcome: StatusRow.Status?

    var body: some View {
        Section {
            // The dialogs hang off this first row, which never goes away. Put on the
            // section, a Form hands them to every row, and the "Backing up…" row
            // vanishing as one opened took it straight back down.
            withDialogs(Button { backUp() } label: {
                FlowRow(symbol: "externaldrive.badge.timemachine", title: "Back up to Files…",
                        subtitle: "Every tape, recording, cover and setting in one file")
            })
            Button { picking = true } label: {
                FlowRow(symbol: "clock.arrow.circlepath", title: "Restore from a backup…",
                        subtitle: "Replaces the tapes on this iPhone, after you confirm")
            }
            if let busy {
                StatusRow(state: .working(busy))
            } else if let outcome {
                StatusRow(state: outcome)
            }
        } header: {
            Text("Your tapes")
        } footer: {
            Text("Keep the file in iCloud Drive or on a computer, and open it on any iPhone with Spindle to bring everything back.")
        }
        .disabled(busy != nil)
    }

    private func withDialogs(_ content: some View) -> some View {
        content
        .fileImporter(isPresented: $picking, allowedContentTypes: [.spindleBackup, .zip, .data]) { result in
            guard case .success(let url) = result else { return }
            check(url)
        }
        .confirmationDialog(opened.map(Self.question) ?? "", isPresented: Binding(
            get: { opened != nil },
            set: { if !$0, let o = opened { try? FileManager.default.removeItem(at: o.folder); opened = nil } }
        ), titleVisibility: .visible) {
            Button("Replace with the backup", role: .destructive) { restore() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The tapes on this iPhone now are replaced, and that can't be undone. Back up first if you want to keep them.")
        }
    }

    static func question(_ o: (manifest: Backup.Manifest, folder: URL)) -> String {
        let n = o.manifest.tapes
        let when = o.manifest.created.formatted(date: .abbreviated, time: .shortened)
        return "Replace everything on this iPhone with the backup from \(when) (\(n) tape\(n == 1 ? "" : "s"))?"
    }

    private func backUp() {
        busy = "Backing up…"
        outcome = nil
        Task { @MainActor in
            defer { busy = nil }
            do {
                let file = try await Backup.make(library: library, settings: settings)
                SaveToFiles.present(file) { saved in
                    try? FileManager.default.removeItem(at: file)
                    if saved { outcome = .done("Backed up. Keep the file somewhere safe, like iCloud Drive.") }
                }
            } catch {
                outcome = .problem("Couldn't make the backup", remedy: error.localizedDescription)
            }
        }
    }

    private func check(_ url: URL) {
        busy = "Opening the backup…"
        outcome = nil
        Task { @MainActor in
            defer { busy = nil }
            do {
                let (manifest, folder) = try await Backup.open(url)
                opened = (manifest, folder)
            } catch {
                outcome = .problem("Couldn't open that backup", remedy: error.localizedDescription)
            }
        }
    }

    private func restore() {
        guard let o = opened else { return }
        opened = nil
        do {
            try Backup.replace(with: o.folder, library: library, settings: settings, deck: deck)
            outcome = .done("Restored \(o.manifest.tapes) tape\(o.manifest.tapes == 1 ? "" : "s").")
        } catch {
            outcome = .problem("Couldn't restore the backup", remedy: error.localizedDescription)
        }
    }
}

/// "Save to Files" for a file Spindle made, shown straight from UIKit over whatever is
/// on screen, so no SwiftUI redraw underneath can close it.
@MainActor
final class SaveToFiles: NSObject, UIDocumentPickerDelegate {
    /// The picker holds its delegate weakly: keep it alive until the picker is done.
    private static var showing: SaveToFiles?
    private let done: (Bool) -> Void

    private init(_ done: @escaping (Bool) -> Void) { self.done = done }

    static func present(_ file: URL, done: @escaping (Bool) -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first,
              var top = scene.keyWindow?.rootViewController else { done(false); return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let me = SaveToFiles(done)
        showing = me
        let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
        picker.delegate = me
        top.present(picker, animated: true)
    }

    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        MainActor.assumeIsolated { finish(true) }
    }

    nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        MainActor.assumeIsolated { finish(false) }
    }

    private func finish(_ saved: Bool) {
        done(saved)
        Self.showing = nil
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

#if SPINDLE_STUDIO_PHONE_TEST
/// Settings › Developer (test build only): swap the shelf for the demo tapes, with no
/// file to import. DemoTapes.zip is a backup made by scripts/make_demo_backup.py
/// --no-music; the three songs come from the app's own demo tracks. Restores like a
/// backup, so it asks first, and as the zip has no settings, settings stay as they are.
struct DemoTapesRow: View {
    @Environment(TapeLibrary.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(DeckController.self) private var deck
    @State private var busy = false
    @State private var opened: (manifest: Backup.Manifest, folder: URL)?
    @State private var message: String?

    var body: some View {
        Button { load() } label: {
            HStack {
                Label("Load demo tapes", systemImage: "square.stack.3d.down.right")
                if busy {
                    Spacer()
                    ProgressView()
                }
            }
        }
        .disabled(busy)
        .confirmationDialog(opened.map(Self.question) ?? "", isPresented: Binding(
            get: { opened != nil },
            set: { if !$0, let o = opened { try? FileManager.default.removeItem(at: o.folder); opened = nil } }
        ), titleVisibility: .visible) {
            Button("Replace with the demo tapes", role: .destructive) { replace() }
            Button("Cancel", role: .cancel) {}
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    static func question(_ o: (manifest: Backup.Manifest, folder: URL)) -> String {
        "Replace the tapes on this iPhone with the \(o.manifest.tapes) demo tapes? Your settings stay as they are."
    }

    private func load() {
        guard let zip = Bundle.main.url(forResource: "DemoTapes", withExtension: "zip") else {
            message = "The demo tapes aren't in this build."
            return
        }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let (manifest, folder) = try await Backup.open(zip)
                do {
                    try Self.addSongs(to: folder)
                } catch {
                    try? FileManager.default.removeItem(at: folder)
                    throw error
                }
                opened = (manifest, folder)
            } catch {
                message = error.localizedDescription
            }
        }
    }

    /// The demo tracks the app ships (App/Resources/Demo), under the names the tapes use.
    private static func addSongs(to folder: URL) throws {
        let fm = FileManager.default
        let music = folder.appendingPathComponent("Music", isDirectory: true)
        try fm.createDirectory(at: music, withIntermediateDirectories: true)
        let songs = (Bundle.main.urls(forResourcesWithExtension: "m4a", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("demo_") }
        for song in songs {
            let to = music.appendingPathComponent(song.lastPathComponent)
            if !fm.fileExists(atPath: to.path) { try fm.copyItem(at: song, to: to) }
        }
    }

    private func replace() {
        guard let o = opened else { return }
        opened = nil
        do {
            try Backup.replace(with: o.folder, library: library, settings: settings, deck: deck)
            message = "Loaded \(o.manifest.tapes) demo tapes."
        } catch {
            message = error.localizedDescription
        }
    }
}
#endif
