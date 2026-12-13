import SwiftUI
import PhotosUI

/// "Imagine the original" for one tape, two ways:
/// * ChatGPT: copy a prompt into your own ChatGPT (no API costs), save the pictures it
///   makes to Photos, pick them here and paste its details.
/// * Gemini: done for you with your own API key (Google charges per picture).
struct ImagineView: View {
    let tape: Tape
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @Environment(\.dismiss) var dismiss
    @AppStorage("imagineMethod") private var method = "chatgpt"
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
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tape.title).font(.headline)
                            Text(tape.artist).foregroundStyle(.secondary)
                        }
                    }
                    Picker("Made with", selection: $method) {
                        Text("ChatGPT (your plan)").tag("chatgpt")
                        Text("Gemini (API key)").tag("gemini")
                    }
                    .pickerStyle(.segmented)
                    Toggle("Include an insert (4th picture)", isOn: $withInsert)
                } footer: {
                    Text("The original cassette release of this album as it was, or would have been: label, catalogue number, year, side split, the shell and the look of its time, and what the record went on to mean. Its J-card, inside spread and shell label are printed for you to explore in Liner notes.")
                }
                if method == "gemini" {
                    GeminiImagine(tape: tape, onDone: finish)
                } else {
                    ChatGPTImagine(tape: tape, withInsert: withInsert, onDone: finish)
                }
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

// MARK: - Gemini

private struct GeminiImagine: View {
    let tape: Tape
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @State private var key = Gemini.apiKey ?? ""
    @State private var step: Imagine.Step?
    @State private var error: String?
    @State private var running = false

    var body: some View {
        if Gemini.apiKey == nil || key.isEmpty {
            Section {
                SecureField("Gemini API key", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: key) { _, v in Keychain.set(Gemini.keyAccount, v.trimmingCharacters(in: .whitespacesAndNewlines)) }
                Link("Get a key at Google AI Studio", destination: URL(string: "https://aistudio.google.com/apikey")!)
            } header: {
                Text("Your Gemini key")
            } footer: {
                Text("Kept in this phone's Keychain. Google charges for image generation per picture (a few cents each).")
            }
        }
        Section {
            if let step, running {
                VStack(alignment: .leading, spacing: 8) {
                    Text(step.text)
                    ProgressView(value: step.fraction)
                }
                .padding(.vertical, 4)
            } else {
                Button {
                    Task { await run() }
                } label: {
                    Label(tape.original?.imagined == true ? "Imagine it again" : "Imagine the original", systemImage: "wand.and.stars")
                }
                .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } footer: {
            Text("\(Imagine.imageCount) pictures, usually under a minute. Keep this screen open.")
        }
        if let error {
            Section { Text(error).foregroundStyle(.red) }
        }
    }

    private func run() async {
        running = true
        error = nil
        defer { running = false }
        do {
            let dressed = try await Imagine.run(tape, library: library) { s in step = s }
            onDone(dressed)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - ChatGPT

private struct ChatGPTImagine: View {
    let tape: Tape
    let withInsert: Bool
    let onDone: (Tape) -> Void
    @Environment(TapeLibrary.self) var library
    @State private var copied = false
    @State private var details: [String: Any]?
    @State private var detailsNote: String?
    @State private var picks: [PhotosPickerItem] = []
    @State private var front: UIImage?
    @State private var inside: UIImage?
    @State private var label: UIImage?
    @State private var insert: UIImage?

    var body: some View {
        Section {
            Button {
                UIPasteboard.general.string = Imagine.chatGPTPrompt(tape, insert: withInsert)
                copied = true
            } label: {
                Label(copied ? "Prompt copied" : "Copy the prompt", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            if let art = library.artwork(for: tape) {
                ShareLink(item: Image(uiImage: art), preview: SharePreview("\(tape.title) artwork", image: Image(uiImage: art))) {
                    Label("Share the album art to ChatGPT", systemImage: "photo")
                }
            }
            Link(destination: URL(string: "https://chatgpt.com/")!) {
                Label("Open ChatGPT", systemImage: "arrow.up.forward.app")
            }
        } header: {
            Text("1 · In ChatGPT")
        } footer: {
            Text("Paste the prompt in a new chat (attach the album art too, if you can). ChatGPT writes the details, then makes \(withInsert ? 4 : 3) pictures. Save each picture to Photos.")
        }

        Section {
            PhotosPicker(selection: $picks, maxSelectionCount: 4, matching: .images) {
                Label("Choose the pictures", systemImage: "photo.on.rectangle.angled")
            }
            slot("J-card front", front) { front = nil }
            slot("J-card unfolded", inside) { inside = nil }
            slot("Shell label", label) { label = nil }
            if withInsert || insert != nil { slot("Insert", insert) { insert = nil } }
            Button {
                if let text = UIPasteboard.general.string, let d = Imagine.parseDetails(text) {
                    details = d
                    let bits = [d["year"] as? String, d["label"] as? String, d["catalog"] as? String].compactMap { $0 }
                    detailsNote = bits.isEmpty ? "Details pasted" : bits.joined(separator: " · ")
                } else {
                    detailsNote = "Copy ChatGPT's JSON block first (the copy button on the code block), then tap again."
                }
            } label: {
                Label(details == nil ? "Paste the details" : "Details pasted", systemImage: details == nil ? "doc.on.clipboard" : "checkmark")
            }
            if let detailsNote { Text(detailsNote).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("2 · Back here")
        } footer: {
            Text("Pick all the pictures at once and Spindle sorts them by shape (tall is the front, wide is the unfolded card, square is the label). The details are optional but bring the side split, catalogue number and the notes.")
        }
        .onChange(of: picks) { _, items in Task { await load(items) } }

        Section {
            Button {
                let images = Imagine.saveImported(tape, front: front, inside: inside, label: label, insert: insert, library: library)
                onDone(Imagine.assemble(tape, details: details ?? [:], images: images, library: library))
            } label: {
                Label("Use this original", systemImage: "wand.and.stars")
            }
            .disabled(front == nil && inside == nil && label == nil && details == nil)
        }
    }

    private func slot(_ name: String, _ img: UIImage?, clear: @escaping () -> Void) -> some View {
        HStack {
            Text(name)
            Spacer()
            if let img {
                Image(uiImage: img).resizable().scaledToFit().frame(height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                Button(role: .destructive, action: clear) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            } else {
                Text("—").foregroundStyle(.tertiary)
            }
        }
    }

    /// Sort by shape: tall → front (then insert), wide → unfolded card, square → label.
    private func load(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { continue }
            let aspect = img.size.width / max(img.size.height, 1)
            if aspect < 0.85 {
                if front == nil { front = img } else { insert = img }
            } else if aspect > 1.2 {
                inside = img
            } else {
                label = img
            }
        }
        picks = []
    }
}
