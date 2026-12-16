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
                    Toggle("Include a paper insert too", isOn: $withInsert)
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

/// Hands a tape over to the user's ChatGPT: the album art and the prompt on the
/// clipboard, then the ChatGPT app itself (the browser only if the app isn't there).
@MainActor
enum ChatGPTApp {
    /// Looks the album up on MusicBrainz, copies art and prompt, opens ChatGPT.
    static func send(_ tape: Tape, insert: Bool, library: TapeLibrary) async {
        let facts = await Imagine.knownFacts(for: tape)
        Imagine.willSend(tape, library: library)
        var items: [[String: Any]] = []
        if let art = library.artwork(for: tape), let jpg = art.jpegData(compressionQuality: 0.9) {
            items.append([UTType.jpeg.identifier: jpg])
        }
        items.append([UTType.utf8PlainText.identifier: Imagine.chatGPTPrompt(tape, insert: insert, facts: facts)])
        UIPasteboard.general.setItems(items)
        open()
    }

    /// The installed app: chatgpt.com as a universal link only (which the app claims),
    /// then its own URL scheme, and only then Safari.
    static func open() {
        guard let web = URL(string: "https://chatgpt.com/") else { return }
        UIApplication.shared.open(web, options: [.universalLinksOnly: true]) { inApp in
            guard !inApp else { return }
            guard let scheme = URL(string: "chatgpt://") else { return }
            UIApplication.shared.open(scheme, options: [:]) { opened in
                if !opened { UIApplication.shared.open(web) }
            }
        }
    }
}

private struct ChatGPTImagine: View {
    let tape: Tape
    let withInsert: Bool
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @State private var sent = false
    @State private var sending = false
    @State private var importing = false
    @State private var note: String?
    @State private var picks: [PhotosPickerItem] = []
    @State private var more = false

    private var prompt: String { Imagine.chatGPTPrompt(tape, insert: withInsert) }

    var body: some View {
        Section {
            Button(action: send) {
                HStack {
                    Label(sent ? "Copied. Paste it in a new ChatGPT chat" : "Generate with ChatGPT",
                          systemImage: sent ? "checkmark.circle.fill" : "sparkles")
                        .font(.headline)
                    if sending { Spacer(); ProgressView() }
                }
            }
            .disabled(sending)
            Button { importing = true } label: {
                Label("Import from ChatGPT", systemImage: "square.and.arrow.down.fill")
                    .font(.headline)
            }
            if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
        } footer: {
            Text("Generate copies the album art and a prompt (with what MusicBrainz knows about the original cassette) and opens the ChatGPT app: start a new chat and paste. It writes the details and the notes, prints the J-card, spine and label from the real artwork, and gives you \(Imagine.packageName(tape)). Import it here, or in ChatGPT tap the zip, then Share › Spindle. Your tape is saved first, so nothing is lost while you're away.")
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
        guard !sending else { return }
        sending = true
        Task {
            await ChatGPTApp.send(tape, insert: withInsert, library: library)
            sending = false
            sent = true
        }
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

// MARK: - A package that doesn't say whose it is

/// ChatGPT's files waiting for a tape.
struct UnclaimedPackage: Identifiable {
    let id = UUID()
    let files: [String: Data]
}

/// Asks which tape an imagined original shared in from ChatGPT is for, when nothing in
/// the zip (or its name) says so.
struct PackageTapePicker: View {
    let files: [String: Data]
    /// The tape chosen, or nil when cancelled.
    let onPick: (Tape?) -> Void
    @Environment(TapeLibrary.self) var library
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(tapes) { tape in
                        Button { onPick(tape) } label: {
                            HStack(spacing: 12) {
                                Group {
                                    if let art = library.artwork(for: tape) {
                                        Image(uiImage: art).resizable().scaledToFill()
                                    } else {
                                        tape.shell.color
                                    }
                                }
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tape.title).foregroundStyle(.primary)
                                    Text(tape.artist).font(.subheadline).foregroundStyle(.secondary)
                                }
                                .lineLimit(1)
                            }
                        }
                    }
                } footer: {
                    Text("This zip from ChatGPT doesn't say which tape it's for. Pick the tape to dress with it.")
                }
            }
            .searchable(text: $query, prompt: "Title or artist")
            .navigationTitle("Which tape?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { onPick(nil) } }
            }
        }
    }

    /// Matching the search, the one waiting for ChatGPT first.
    private var tapes: [Tape] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var list = library.tapes.filter { t in
            q.isEmpty || t.title.lowercased().contains(q) || t.artist.lowercased().contains(q)
        }
        if let id = Imagine.pendingTape, let i = list.firstIndex(where: { $0.id == id }) {
            list.insert(list.remove(at: i), at: 0)
        }
        return list
    }
}
