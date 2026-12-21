import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Write the label, choose the shell and formulation, and decide where side A ends.
struct TapeEditor: View {
    @State var draft: Tape
    let isNew: Bool
    var onDone: (() -> Void)?

    @Environment(\.dismiss) var dismiss
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    @State var previewSide: Side = .a
    /// The part of the tape the preview shows, and what just changed (for a moment).
    @State private var previewPart: LookPart = .cassette
    @State private var justChanged: String?
    @State private var changeToken = 0
    @State private var sending = false
    @State private var sentToChatGPT = false
    @AppStorage("imagineInsert") private var withInsert = false
    @State private var importingZip = false
    @State private var zipNote: String?
    @State private var coverPick: PhotosPickerItem?

    init(draft: Tape, isNew: Bool, onDone: (() -> Void)? = nil) {
        _draft = State(initialValue: draft)
        self.isNew = isNew
        self.onDone = onDone
    }

    private var allTracks: [TrackRef] { draft.sideA + draft.sideB }
    private var longestSide: Double { max(draft.musicLength(.a), draft.musicLength(.b)) }
    private var neededMinutes: Double { Tape.standardMinutes(fitting: longestSide) }

    private var lengthOptions: [Double] {
        var opts = Set([23.0, 30, 45, 60].filter { $0 >= neededMinutes })
        opts.insert(neededMinutes)
        opts.insert(draft.minutesPerSide)
        return opts.sorted()
    }

    private var splitBinding: Binding<Int> {
        Binding(get: { draft.sideA.count }, set: { n in
            let all = allTracks
            let k = min(max(0, n), all.count)
            draft.sideA = Array(all.prefix(k))
            draft.sideB = Array(all.dropFirst(k))
            fitLength()
        })
    }

    /// Choosing a curated design brings its shell and lettering with it, as a starting
    /// point: both can still be changed on their own afterwards.
    private var labelBinding: Binding<LabelStyle> {
        Binding(get: { draft.label }, set: { new in
            let old = draft.label
            guard new != old else { return }
            if Studio.shared.allows(new.studioItem) {
                applyLabel(new)
            } else {
                // A Studio label while Studio isn't unlocked: offer it, and make the choice
                // once it is. The picker stays on the label the tape has meanwhile.
                Task { @MainActor in Studio.shared.gate(new.studioItem) { applyLabel(new) } }
            }
        })
    }

    private func applyLabel(_ new: LabelStyle) {
        draft.label = new
        if let design = new.design {
            draft.shell = design.shell
            draft.ink = design.ink
        } else if new.isStudio {
            // A Studio family brings its lettering, never a shell: the shell stays yours.
            draft.ink = StudioFamily.defaultInk
        }
    }

    /// The J-card: the usual one, or a Studio family's.
    private var jcardBinding: Binding<JCardStyle?> {
        Binding(get: { draft.jcard }, set: { new in
            guard new != draft.jcard else { return }
            if new == nil || Studio.shared.allows(.jcards) {
                draft.jcard = new
            } else {
                Task { @MainActor in Studio.shared.gate(.jcards) { draft.jcard = new } }
            }
        })
    }

    private func chooseShell(_ s: ShellStyle) {
        if Studio.shared.allows(s.studioItem) {
            draft.shell = s
        } else {
            Studio.shared.gate(s.studioItem) { draft.shell = s }
        }
    }

    /// A label's name in the menu, marked while it's a locked Studio one.
    private func labelName(_ style: LabelStyle) -> String {
        style.isStudio && !Studio.shared.allows(style.studioItem) ? "\(style.name) · Studio" : style.name
    }

    var body: some View {
        Form {
            Section("Label") {
                TextField("Title", text: $draft.title)
                TextField("Artist", text: $draft.artist)
                Picker("Lettering", selection: $draft.ink) {
                    ForEach(InkStyle.allCases) { Text($0.name).tag($0) }
                }
                Picker("Label", selection: labelBinding) {
                    ForEach(LabelStyle.allCases) { style in
                        if let thumb = LabelThumbnail.image(style) {
                            Label { Text(labelName(style)) } icon: { Image(uiImage: thumb).renderingMode(.original) }.tag(style)
                        } else {
                            Text(labelName(style)).tag(style)
                        }
                    }
                }
                Picker("J-card", selection: jcardBinding) {
                    Text("Standard").tag(JCardStyle?.none)
                    ForEach(JCardStyle.allCases) { f in
                        Text(Studio.shared.allows(.jcards) ? f.name : "\(f.name) · Studio").tag(JCardStyle?.some(f))
                    }
                }
            }

            coverSection
            detailsSection

            Section {
                if let o = draft.original {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(o.artist) — \(o.title)").font(.subheadline.weight(.semibold))
                        Text(o.summary).font(.caption).foregroundStyle(.secondary)
                        if o.sideTitles != nil {
                            Text("Songs follow the original side A / side B order.").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                Button { Task { await generate() } } label: {
                    HStack {
                        Label(sentToChatGPT ? "Copied. Paste it in a new ChatGPT chat" : "Generate with ChatGPT",
                              systemImage: sentToChatGPT ? "checkmark.circle.fill" : "sparkles")
                        if sending { Spacer(); ProgressView() }
                    }
                }
                .disabled(sending || allTracks.isEmpty)
                Button { importingZip = true } label: {
                    Label("Import from ChatGPT", systemImage: "square.and.arrow.down")
                }
                if let zipNote { Text(zipNote).font(.footnote).foregroundStyle(.secondary) }
                if draft.original != nil {
                    Button("Forget the original", role: .destructive) {
                        draft.original = nil
                        if draft.label == .photo { draft.label = .original }
                    }
                }
            } header: {
                Text("Original release")
            } footer: {
                Text("Generate copies the album art and a prompt and opens the ChatGPT app: start a new chat and paste. It looks up the original cassette and prints its J-card and label. Then import the zip it gives you, \(Imagine.packageName(draft)), or open it with Spindle straight from ChatGPT.")
            }

            Section("Cassette") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(ShellStyle.allCases) { s in
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(s.color.opacity(max(0.45, s.opacity)))
                                    .frame(width: 44, height: 28)
                                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(draft.shell == s ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: draft.shell == s ? 3 : 1))
                                Text(s.name).font(.caption2)
                            }
                            .studioLocked(s.studioItem)
                            .onTapGesture { chooseShell(s) }
                        }
                    }
                    .padding(.vertical, 4)
                }
                LabeledContent("Formulation", value: "Type IV · Metal")
                Picker("Length", selection: $draft.minutesPerSide) {
                    ForEach(lengthOptions, id: \.self) { m in
                        Text("C\(Int((m * 2).rounded())) · \(Int(m)) min a side").tag(m)
                    }
                }
            }

            Section {
                Stepper("Side A ends after song \(draft.sideA.count)", value: splitBinding, in: 0...allTracks.count)
                Button("Balance the two sides") { splitBinding.wrappedValue = Tape.balancedSplit(allTracks) }
            } header: {
                Text("Sides")
            } footer: {
                Text("Side A \(draft.musicLength(.a).mmss) · Side B \(draft.musicLength(.b).mmss). Anything left over at the end of a side is blank tape, just like a real recording.")
            }

            trackSection(.a)
            trackSection(.b)
        }
        // The tape stays in view while everything below it scrolls.
        .safeAreaInset(edge: .top, spacing: 0) {
            LookPreview(tape: draft, part: $previewPart, changed: justChanged)
        }
        // Whatever you change, the preview turns to that part and names it for a moment.
        .onChange(of: draft) { old, new in
            // A new sound character: hear it at once (it changes no picture, so it comes
            // before looking for the part to show).
            if old.look?.sounds != new.look?.sounds {
                deck.fx.character = new.look?.sounds ?? .standard
                deck.fx.play(.keyDown)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { deck.fx.play(.keyUp) }
            }
            guard let hit = LookPart.changed(from: old, to: new) else { return }
            previewPart = hit.0
            justChanged = hit.1
            changeToken += 1
            let token = changeToken
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                if changeToken == token { justChanged = nil }
            }
        }
        // The sounds heard while choosing were this tape's: back to the loaded tape's.
        .onDisappear { deck.fx.character = deck.tape?.look?.sounds ?? .standard }
        .navigationTitle(isNew ? "Label your tape" : "Edit tape")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { finish() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isNew ? "Save" : "Done") { save() }
                    .disabled(allTracks.isEmpty)
            }
        }
        .onAppear {
            if draft.minutesPerSide < neededMinutes { fitLength() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .imaginedOriginalArrived)) { n in
            // ChatGPT's zip was opened with Spindle while this tape was open here.
            guard let t = n.object as? Tape, t.id == draft.id else { return }
            take(t)
        }
        .fileImporter(isPresented: $importingZip, allowedContentTypes: [.zip, .image, .json],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            let files = Imagine.files(from: urls)
            if let t = Imagine.apply(files, to: draft, library: library) {
                take(t)
                zipNote = nil
            } else {
                zipNote = "Nothing Spindle can use in there: it needs details.json or the pictures."
            }
        }
    }

    /// The tape's cover art: one of the Studio designs drawn here, or any photo.
    private var coverSection: some View {
        Section {
            HStack(spacing: 12) {
                Group {
                    if let art = library.artwork(for: draft) {
                        Image(uiImage: art).resizable().scaledToFill()
                    } else {
                        ZStack {
                            Color.secondary.opacity(0.15)
                            Image(systemName: "photo").foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.artworkFile == nil ? "No cover" : "Cover").font(.subheadline.weight(.semibold))
                    Text("On the case, the J-card and an Artwork label").font(.caption).foregroundStyle(.secondary)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(CoverDesign.allCases) { d in
                        Button { chooseDesign(d) } label: {
                            VStack(spacing: 4) {
                                Image(uiImage: CoverDesignThumbnail.image(d))
                                    .resizable()
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                Text(d.name).font(.caption2).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .studioLocked(.coverDesigns)
                        .accessibilityLabel("\(d.name) cover")
                    }
                }
                .padding(.vertical, 4)
            }
            PhotosPicker(selection: $coverPick, matching: .images) {
                Label("Choose a photo", systemImage: "photo.on.rectangle")
            }
            if draft.artworkFile != nil {
                Button("Remove the cover", role: .destructive) { draft.artworkFile = nil }
            }
        } header: {
            Text("Cover")
        } footer: {
            Text("A Studio design drawn for this tape, or a photo of your own. Pick the Artwork label to show it on the cassette as well.")
        }
        .onChange(of: coverPick) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
                   let name = library.saveArtwork(img) {
                    draft.artworkFile = name
                }
                coverPick = nil
            }
        }
    }

    /// Whether the finer Studio dressing may be changed.
    private var lookAllowed: Bool { Studio.shared.allows(.tapeDetails) }

    /// A colour of the tape's own, as text in its look; empty for the usual colour.
    private func colour(_ key: WritableKeyPath<TapeLook, String?>, default fallback: Color) -> Binding<Color> {
        Binding(get: { Color(hexString: draft.studioLook[keyPath: key]) ?? fallback },
                set: { new in draft.studioLook[keyPath: key] = new.hexString })
    }

    private func text(_ key: WritableKeyPath<TapeLook, String?>) -> Binding<String> {
        Binding(get: { draft.studioLook[keyPath: key] ?? "" },
                set: { new in draft.studioLook[keyPath: key] = new.isEmpty ? nil : new })
    }

    private func choice<T>(_ key: WritableKeyPath<TapeLook, T?>, default fallback: T) -> Binding<T> {
        Binding(get: { draft.studioLook[keyPath: key] ?? fallback },
                set: { new in draft.studioLook[keyPath: key] = new })
    }

    /// One colour row: the picker, and a way back to the usual colour once one is set.
    private func colourRow(_ title: String, _ key: WritableKeyPath<TapeLook, String?>, default fallback: Color) -> some View {
        HStack {
            ColorPicker(title, selection: colour(key, default: fallback), supportsOpacity: false)
            if draft.studioLook[keyPath: key] != nil {
                Button("Reset") { draft.studioLook[keyPath: key] = nil }
                    .buttonStyle(.borderless)
                    .font(.footnote)
            }
        }
    }

    /// Studio: every part of the tape, a section each, the preview following along.
    @ViewBuilder private var detailsSection: some View {
        if !lookAllowed {
            Section {
                Button {
                    Studio.shared.gate(.tapeDetails) {}
                } label: {
                    Label("Customise every part of this tape", systemImage: "paintbrush.pointed")
                }
                .studioLocked(.tapeDetails, alignment: .trailing)
            } footer: {
                Text("With Studio: your own colours for the label, lettering and J-card, the case tray, the spine, the inside of the J-card and a dedication, the hubs, the tape and window, the formulation's name, the deck's sounds and liner notes.")
            }
        }
        Group {
            Section {
                colourRow("Label paper", \.labelPaper, default: .white)
                colourRow("Lettering", \.lettering, default: draft.ink.color)
                colourRow("J-card accent", \.jcardAccent, default: Color(hex: 0xC8452B))
            } header: {
                Text("Colours")
            } footer: {
                Text("The label's paper takes the colour under its print, so its pattern still shows.")
            }

            Section("Case and spine") {
                Picker("Tray", selection: choice(\.tray, default: CaseTray.clear)) {
                    ForEach(CaseTray.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                if draft.look?.tray == .colour {
                    colourRow("Tray colour", \.trayColor, default: Color(red: 0.85, green: 0.25, blue: 0.2))
                }
                TextField("Spine text (the title if empty)", text: text(\.spineText))
                colourRow("Spine colour", \.spineColor, default: Color(hex: 0xF4F1EA))
            }

            Section {
                Picker("Layout", selection: choice(\.inside, default: InsideLayout.stacked)) {
                    ForEach(InsideLayout.allCases) { Text($0.name).tag($0) }
                }
                TextField("A dedication, printed inside", text: text(\.dedication), axis: .vertical)
                    .lineLimit(2...6)
                TextField("Liner notes, a page of the booklet",
                          text: Binding(get: { draft.linerNotes ?? "" },
                                        set: { draft.linerNotes = $0.isEmpty ? nil : $0 }),
                          axis: .vertical)
                    .lineLimit(3...10)
            } header: {
                Text("J-card inside and booklet")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hubs").font(.subheadline)
                    HStack(spacing: 12) {
                        ForEach(HubColor.allCases) { h in
                            let on = (draft.hubs ?? .white) == h
                            Button {
                                draft.hubs = h == .white ? nil : h
                            } label: {
                                Circle()
                                    .fill(h.tint)
                                    .overlay(Circle().fill(Color.black.opacity(0.85)).padding(9))
                                    .overlay(Circle().strokeBorder(on ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: on ? 3 : 1))
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(h.name) hubs")
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                .padding(.vertical, 4)
                Picker("Tape", selection: choice(\.ribbon, default: RibbonColor.brown)) {
                    ForEach(RibbonColor.allCases) { Text($0.name).tag($0) }
                }
                colourRow("Window frame", \.windowFrame, default: Color(white: 0.2))
                Picker("Screws", selection: choice(\.screws, default: ScrewFinish.silver)) {
                    ForEach(ScrewFinish.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                TextField("Formulation name (TYPE IV if empty)", text: text(\.typeName))
                    .textInputAutocapitalization(.characters)
            } header: {
                Text("Tape and window")
            }

            Section {
                Picker("Deck sounds", selection: choice(\.sounds, default: SoundCharacter.standard)) {
                    ForEach(SoundCharacter.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Sounds")
            } footer: {
                Text("How the keys and door sound while this tape is in the deck. You'll hear it as you choose.")
            }
        }
        .disabled(!lookAllowed)
    }

    private func chooseDesign(_ d: CoverDesign) {
        Studio.shared.gate(.coverDesigns) {
            if let name = library.saveArtwork(d.render()) { draft.artworkFile = name }
        }
    }

    /// Take an imagined original's dressing, keeping the label you've written.
    private func take(_ t: Tape) {
        draft.original = t.original
        draft.originalChecked = t.originalChecked
        draft.label = t.label
        draft.shell = t.shell
        draft.jcard = nil
        draft.sideA = t.sideA
        draft.sideB = t.sideB
        fitLength()
        sentToChatGPT = false
    }

    /// Copy the art and the prompt and open the ChatGPT app.
    private func generate() async {
        guard !sending else { return }
        sending = true
        await ChatGPTApp.send(draft, insert: withInsert, library: library)
        sending = false
        sentToChatGPT = true
    }

    private func trackSection(_ side: Side) -> some View {
        Section("Side \(side.letter)") {
            let tracks = draft.tracks(side)
            if tracks.isEmpty {
                Text("Blank").foregroundStyle(.secondary)
            }
            ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                HStack {
                    Text("\(i + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 22, alignment: .leading)
                    VStack(alignment: .leading) {
                        Text(t.title).lineLimit(1)
                        if !t.artist.isEmpty { Text(t.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer()
                    Text(t.duration.mmss).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .onDelete { idx in
                if side == .a { draft.sideA.remove(atOffsets: idx) } else { draft.sideB.remove(atOffsets: idx) }
                fitLength()
            }
            .onMove { from, to in
                if side == .a { draft.sideA.move(fromOffsets: from, toOffset: to) } else { draft.sideB.move(fromOffsets: from, toOffset: to) }
            }
        }
    }

    private func fitLength() {
        if draft.minutesPerSide < neededMinutes || isNew {
            draft.minutesPerSide = neededMinutes
        }
    }

    private func save() {
        if draft.title.trimmingCharacters(in: .whitespaces).isEmpty { draft.title = "Untitled" }
        draft.wound = min(draft.wound, draft.sideLength)
        if Imagine.reopenDraft == draft.id { Imagine.reopenDraft = nil }
        if isNew {
            // Already on the shelf if it was sent to ChatGPT while being recorded.
            if library.tape(draft.id) != nil { library.update(draft) } else { library.add(draft) }
            if deck.transport == .stopped { deck.insert(draft) }
        } else {
            library.update(draft)
            deck.tapeEdited(draft)
        }
        finish()
    }

    private func finish() {
        if Imagine.reopenDraft == draft.id { Imagine.reopenDraft = nil }
        if let onDone { onDone() } else { dismiss() }
    }
}

/// A small picture of a curated label on its shell, for the label menu.
enum LabelThumbnail {
    private static var cache: [LabelStyle: UIImage] = [:]

    static func image(_ style: LabelStyle) -> UIImage? {
        if let family = style.studioFamily { return StudioLabelThumbnail.image(family) }
        guard let design = style.design else { return nil }
        if let hit = cache[style] { return hit }
        guard let art = Skin.image(design.asset) else { return nil }
        let size = CGSize(width: 40, height: 25)
        let img = UIGraphicsImageRenderer(size: size).image { _ in
            let body = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 3)
            UIColor(design.shell.color).setFill()
            body.fill()
            // The label area, scaled from the cassette's 100.4 x 63.8 mm.
            let k = size.width / CassetteGeometry.width
            let lr = CassettePaths.labelRect()
            art.draw(in: CGRect(x: lr.minX * k, y: lr.minY * k, width: lr.width * k, height: lr.height * k))
        }.withRenderingMode(.alwaysOriginal)
        cache[style] = img
        return img
    }
}
