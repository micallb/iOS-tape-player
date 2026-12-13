import SwiftUI
import PhotosUI

/// "Imagine the original" for one tape: copy a prompt into your own ChatGPT, save the
/// pictures it makes to Photos, pick them here and paste its details.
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
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tape.title).font(.headline)
                            Text(tape.artist).foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Include an insert (4th picture)", isOn: $withInsert)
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
