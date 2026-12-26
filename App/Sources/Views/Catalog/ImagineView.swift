import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// "Imagine the original" for one tape, made in your own ChatGPT: one button copies the
/// prompt (and the cover, unless it came with Apple Music songs) and opens ChatGPT; ChatGPT hands back one zip; open it with
/// Spindle (or import it here) and the tape is dressed.
struct ImagineView: View {
    let tape: Tape
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @Environment(\.dismiss) var dismiss
    @AppStorage("imagineInsert") private var withInsert = false
    /// What ChatGPT makes: a design for this tape's music (the default) or the original release.
    @AppStorage(ImagineStyle.storageKey) private var style: ImagineStyle = .designed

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
                        .frame(minHeight: ChromeMetrics.hit)
                }
                Section {
                    ForEach(ImagineStyle.allCases) { s in
                        Button { style = s } label: {
                            HStack(spacing: ChromeSpace.m) {
                                Text(s.title).foregroundStyle(.primary)
                                Spacer()
                                if style == s {
                                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
                                }
                            }
                            .frame(minHeight: ChromeMetrics.hit)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(style == s ? .isSelected : [])
                    }
                } header: {
                    Text("What ChatGPT makes")
                } footer: {
                    Text(style.note + " Made in your own ChatGPT.")
                }
                ChatGPTImagine(tape: tape, withInsert: withInsert, style: style, onDone: finish)
            }
            .navigationTitle("Design with ChatGPT")
            .navigationBarTitleDisplayMode(.inline)
            .sheetBottom { dismiss() }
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
    /// Copies art and prompt, opens ChatGPT.
    static func send(_ tape: Tape, insert: Bool, library: TapeLibrary) async {
        let facts = Imagine.knownFacts(for: tape)
        Imagine.willSend(tape, library: library)
        var items: [[String: Any]] = []
        if Imagine.sendsArtwork(tape), let art = library.artwork(for: tape), let jpg = art.jpegData(compressionQuality: 0.9) {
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
    let style: ImagineStyle
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @State private var sent = false
    @State private var sending = false
    @State private var importing = false
    /// What happened last: copied, or why a file couldn't be used.
    @State private var result: StatusRow.Status?
    @State private var picks: [PhotosPickerItem] = []
    @State private var more = false

    private var prompt: String { Imagine.chatGPTPrompt(tape, insert: withInsert, style: style) }

    var body: some View {
        Section {
            step(1, "Copy and open ChatGPT", Imagine.sendsArtwork(tape)
                 ? "The cover and a prompt go on the clipboard, then the ChatGPT app opens. Your tape is saved first."
                 : "A prompt goes on the clipboard, then the ChatGPT app opens. It looks up the album's cover itself. Your tape is saved first.") {
                ActionButton(title: sent ? "Copied. Open ChatGPT again" : "Generate with ChatGPT",
                             symbol: sent ? "checkmark.circle" : "sparkles", kind: .primary, busy: sending, action: send)
            }
            step(2, "Paste in a new chat", style == .designed
                 ? "ChatGPT reads the songs, weighs three directions and designs the J-card, spine, shell label and the cassette itself to match. It gives you \(Imagine.packageName(tape))."
                 : "ChatGPT looks up the original cassette, writes the details and prints the artwork. It gives you \(Imagine.packageName(tape)).") {
                EmptyView()
            }
            step(3, "Bring it back", "Import the zip here, or in ChatGPT tap the zip, then Share › Spindle.") {
                ActionButton(title: "Import from ChatGPT", symbol: "square.and.arrow.down", kind: .secondary) { importing = true }
            }
            if let result {
                StatusRow(state: result)
            }
        } header: {
            Text("Three steps")
        }

        Section {
            DisclosureGroup("More ways", isExpanded: $more) {
                Button(action: shareBoth) {
                    Label(Imagine.sendsArtwork(tape) ? "Share cover & prompt to the ChatGPT app" : "Share the prompt to the ChatGPT app", systemImage: ChromeSymbol.share)
                }
                .frame(minHeight: ChromeMetrics.hit)
                PhotosPicker(selection: $picks, maxSelectionCount: 4, matching: .images) {
                    Label("ChatGPT gave separate pictures: pick them from Photos", systemImage: "photo.on.rectangle.angled")
                }
                .frame(minHeight: ChromeMetrics.hit)
                Button {
                    UIPasteboard.general.string = prompt
                    result = .done("Prompt copied (text only).")
                } label: {
                    Label("Copy the prompt only", systemImage: ChromeSymbol.copy)
                }
                .frame(minHeight: ChromeMetrics.hit)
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

    /// One numbered step: what to do, a line on what happens, and its button if it has one.
    private func step<Action: View>(_ n: Int, _ title: String, _ detail: String,
                                    @ViewBuilder action: () -> Action) -> some View {
        HStack(alignment: .top, spacing: ChromeSpace.m) {
            Text("\(n)")
                .font(ChromeType.control.monospacedDigit())
                .frame(width: 26, height: 26)
                .background(Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 1))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ChromeSpace.s) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(ChromeType.secondary).foregroundStyle(.secondary)
                action()
            }
        }
        .padding(.vertical, ChromeSpace.xs)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Step \(n): \(title)")
    }

    private func send() {
        guard !sending else { return }
        sending = true
        Task {
            await ChatGPTApp.send(tape, insert: withInsert, library: library)
            sending = false
            sent = true
            result = .done("Copied. Paste it in a new ChatGPT chat.")
        }
    }

    /// The system share sheet with the art and the prompt together (pick ChatGPT in it).
    private func shareBoth() {
        Imagine.willSend(tape, library: library)
        var items: [Any] = [prompt]
        if Imagine.sendsArtwork(tape), let art = library.artwork(for: tape) { items.insert(art, at: 0) }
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
        guard !files.isEmpty else {
            result = .problem("Couldn't read that file.", remedy: "Pick the zip ChatGPT gave you, or its pictures.")
            return
        }
        let owner = Imagine.owner(of: files, library: library, fallback: library.tape(tape.id) ?? tape)
        guard let base = owner, let t = Imagine.apply(files, to: base, library: library) else {
            result = .problem("Nothing Spindle can use in there.", remedy: "It needs details.json or the pictures from ChatGPT.")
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
                                .clipShape(RoundedRectangle(cornerRadius: ChromeMetrics.tileRadius))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tape.title).foregroundStyle(.primary)
                                    Text(tape.id == Imagine.pendingTape ? "Waiting for ChatGPT · \(tape.artist)" : tape.artist)
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: ChromeMetrics.row)
                            .contentShape(Rectangle())
                        }
                        .accessibilityHint("Dresses this tape with the zip")
                    }
                } footer: {
                    Text("This zip doesn't say which tape it's for. Pick the tape to dress with it.")
                }
            }
            .overlay {
                if tapes.isEmpty {
                    EmptyStateView(symbol: "magnifyingglass", title: library.tapes.isEmpty ? "No tapes yet" : "No tapes match",
                                   message: library.tapes.isEmpty ? "Make a tape first, then open the zip again." : "Try another title or artist.")
                }
            }
            .searchable(text: $query, prompt: "Title or artist")
            .navigationTitle("Which tape?")
            .navigationBarTitleDisplayMode(.inline)
            .sheetBottom(close: "Cancel") { onPick(nil) }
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
