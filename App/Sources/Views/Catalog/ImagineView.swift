import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// "Imagine the original" for one tape, made in your own ChatGPT: one button copies the
/// album art and the prompt and opens ChatGPT; ChatGPT hands back one zip; open it with
/// Spindle (or import it here) and the tape is dressed.
struct ImagineView: View {
    let tape: Tape
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @Environment(\.dismiss) var dismiss
    @AppStorage("imagineInsert") private var withInsert = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Group {
                            if let art = library.artwork(for: tape) {
                                Image(uiImage: art).resizable().scaledToFill()
                            } else {
                                tape.shell.color
                            }
                        }
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .allowsHitTesting(false)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tape.title).font(.headline)
                            Text(tape.artist).foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Include a poster insert too", isOn: $withInsert)
                } footer: {
                    Text("The original cassette release of this album as it was, or would have been: label, catalogue number, year, side split, the shell and the look of its time, and what the record went on to mean. Its J-card, inside spread and shell label are printed for you to explore in Liner notes.")
                }
                ChatGPTImagine(tape: tape, withInsert: withInsert, onDone: finish)
            }
            .navigationTitle("Imagined original")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }

    private func finish(_ t: Tape) {
        onDone(t)
        dismiss()
    }
}

// MARK: - ChatGPT

private struct ChatGPTImagine: View {
    let tape: Tape
    let withInsert: Bool
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @Environment(\.openURL) var openURL
    @State private var sent = false
    @State private var importing = false
    @State private var note: String?
    @State private var picks: [PhotosPickerItem] = []
    @State private var more = false

    private var prompt: String { Imagine.chatGPTPrompt(tape, insert: withInsert) }

    var body: some View {
        Section {
            Button(action: send) {
                Label(sent ? "Copied. Paste it in a new ChatGPT chat" : "Copy art & prompt, open ChatGPT",
                      systemImage: sent ? "checkmark.circle.fill" : "paperplane.fill")
                    .font(.headline)
            }
        } header: {
            Text("1 · Send to ChatGPT")
        } footer: {
            Text("Copies the album art and the prompt together and opens ChatGPT. Start a new chat and paste: it writes the details, the recording story and a note on every song, paints \(withInsert ? 6 : 5) pictures (J-card, inside, label, a band photo, the studio) and gives you \(Imagine.packageName(tape)) to download. Your tape is saved first, so nothing is lost while you're away.")
        }

        Section {
            Button { importing = true } label: {
                Label("Import ChatGPT's zip", systemImage: "square.and.arrow.down.fill")
                    .font(.headline)
            }
            if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("2 · Bring it back")
        } footer: {
            Text("Or skip this: in ChatGPT tap the zip, then Share › Spindle (or save it to Files and open it from there). Spindle finds this tape and dresses it by itself.")
        }

        Section {
            DisclosureGroup("More ways", isExpanded: $more) {
                Button(action: shareBoth) {
                    Label("Share art & prompt to the ChatGPT app", systemImage: "square.and.arrow.up")
                }
                PhotosPicker(selection: $picks, maxSelectionCount: 4, matching: .images) {
                    Label("ChatGPT gave separate pictures: pick them from Photos", systemImage: "photo.on.rectangle.angled")
                }
                Button {
                    UIPasteboard.general.string = prompt
                    note = "Prompt copied (text only)."
                } label: {
                    Label("Copy the prompt only", systemImage: "doc.on.doc")
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.zip, .image, .json, .plainText],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            use(Imagine.files(from: urls))
        }
        .onChange(of: picks) { _, items in Task { await loadPhotos(items) } }
        .onReceive(NotificationCenter.default.publisher(for: .imaginedOriginalArrived)) { n in
            // The zip was opened with Spindle from outside while this was showing.
            if let t = n.object as? Tape, t.id == tape.id { onDone(t) }
        }
    }

    private func send() {
        Imagine.willSend(tape, library: library)
        var items: [[String: Any]] = []
        if let art = library.artwork(for: tape), let jpg = art.jpegData(compressionQuality: 0.9) {
            items.append([UTType.jpeg.identifier: jpg])
        }
        items.append([UTType.utf8PlainText.identifier: prompt])
        UIPasteboard.general.setItems(items)
        sent = true
        if let url = URL(string: "https://chatgpt.com/") { openURL(url) }
    }

    /// The system share sheet with the art and the prompt together (pick ChatGPT in it).
    private func shareBoth() {
        Imagine.willSend(tape, library: library)
        var items: [Any] = [prompt]
        if let art = library.artwork(for: tape) { items.insert(art, at: 0) }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first,
              var top = scene.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        top.present(sheet, animated: true)
    }

    private func use(_ files: [String: Data]) {
        guard !files.isEmpty else { note = "Couldn't read that file."; return }
        let owner = Imagine.owner(of: files, library: library, fallback: library.tape(tape.id) ?? tape)
        guard let base = owner, let t = Imagine.apply(files, to: base, library: library) else {
            note = "Nothing Spindle can use in there: it needs details.json or the pictures."
            return
        }
        onDone(t)
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        var files: [String: Data] = [:]
        for (i, item) in items.enumerated() {
            if let data = try? await item.loadTransferable(type: Data.self) { files["photo-\(i).img"] = data }
        }
        picks = []
        // ChatGPT's JSON, if it was copied, comes along from the clipboard.
        if let text = UIPasteboard.general.string, Imagine.parseDetails(text) != nil {
            files["details.json"] = Data(text.utf8)
        }
        use(files)
    }
}
