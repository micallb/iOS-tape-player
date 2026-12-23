import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// The groups of the tape editor, each folding away under its heading.
enum EditorGroup: String, CaseIterable {
    case presets, label, shell, packaging, sound, details

    var title: String {
        switch self {
        case .presets: "Design presets"
        case .label: "Label and lettering"
        case .shell: "Shell and hardware"
        case .packaging: "Cover and packaging"
        case .sound: "Sound"
        case .details: "Tape details"
        }
    }
}

/// A photo waiting to be cropped into a cover, and the whole photo's file if it's kept.
struct CoverCropJob: Identifiable {
    let id = UUID()
    let image: UIImage
    let sourceName: String?
}

/// The tape designer: a workbench with the real tape on a large canvas and an inspector
/// beside it (open, wide) or under it, in four workspaces (Cassette, Case, J-card,
/// Contents). The canvas shows only the view you pick; edits never move it. Designs
/// (saved looks) open on their own. One draft, saved once with Save or Done.
struct TapeEditor: View {
    @State var draft: Tape
    let isNew: Bool
    var onDone: (() -> Void)?

    @Environment(\.dismiss) var dismiss
    @Environment(TapeLibrary.self) var library
    @Environment(DeckController.self) var deck
    /// The side the preview shows and the label settings change.
    @State var previewSide: Side = .a
    /// The workspace on show (kept for the next visit) and the canvas's view of it, which
    /// changes only when you pick another.
    @AppStorage("editor.workspace") private var workspaceRaw = EditorWorkspace.cassette.rawValue
    @State private var canvasView: LookPart = .cassette
    @State private var canvasLarge = false
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var showingDesigns = false
    @State private var confirmDiscard = false
    /// The tape as it was when the editor opened (after its length is fitted), to tell
    /// whether anything changed.
    @State private var opened: Tape
    @State private var openedFitted = false
    // Undo and redo, for this visit to the editor.
    @State private var history = EditorHistory<Tape>()
    @State private var restoring = false
    /// The name of the action about to change the draft (a reset, a Design, a label), so
    /// it's one step under its own name.
    @State private var nextEditName: String?
    /// A face of the tape that just changed and isn't on show, offered as "View spine".
    @State private var hiddenChange: (face: LookPart, name: String)?
    // Sides, presets, readability and the cover crop.
    @State private var relinkAsk = false
    @State private var savingPreset = false
    @State private var presetName = ""
    @State private var renaming: AppearancePreset?
    @State private var renameText = ""
    @State private var readability: LabelReadability?
    @State private var cropping: CoverCropJob?
    @State private var sending = false
    @State private var sentToChatGPT = false
    @AppStorage("imagineInsert") private var withInsert = false
    @State private var importingZip = false
    @State private var zipNote: String?
    @State private var coverPick: PhotosPickerItem?

    init(draft: Tape, isNew: Bool, onDone: (() -> Void)? = nil) {
        _draft = State(initialValue: draft)
        _opened = State(initialValue: draft)
        self.isNew = isNew
        self.onDone = onDone
    }

    private var allTracks: [TrackRef] { draft.sideA + draft.sideB }
    private var longestSide: Double { max(draft.musicLength(.a), draft.musicLength(.b)) }
    private var neededMinutes: Double { Tape.standardMinutes(fitting: longestSide) }
    private var presets: AppearancePresets { AppearancePresets.shared }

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

    // MARK: Workspaces

    private var workspace: EditorWorkspace { EditorWorkspace(rawValue: workspaceRaw) ?? .cassette }

    /// A group is shown when its workspace is (saved looks have their own sheet).
    private func isOpen(_ g: EditorGroup) -> Bool { g == .presets || workspace.groups.contains(g) }

    /// Another workspace, picked: its controls, and the canvas on its whole object.
    private func selectWorkspace(_ w: EditorWorkspace) {
        guard w != workspace else { return }
        workspaceRaw = w.rawValue
        canvasView = EditorViewpoint.start(of: w)
        hiddenChange = nil
    }

    /// A group's heading, with its reset.
    private func header(_ g: EditorGroup, reset: (() -> Void)? = nil) -> some View {
        HStack {
            Text(g.title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let reset {
                Button("Reset", action: reset)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
                    .frame(minHeight: ChromeMetrics.hit)
                    .accessibilityLabel("Reset \(g.title.lowercased())")
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.primary)
        .textCase(nil)
    }

    // MARK: Sides

    /// One field of the label on the side being edited (both sides while they're linked).
    private func sideField<T>(_ key: WritableKeyPath<SideDesign, T>) -> Binding<T> {
        Binding(get: { draft.sideDesign(previewSide)[keyPath: key] },
                set: { v in
                    var d = draft.sideDesign(previewSide)
                    d[keyPath: key] = v
                    draft.setSideDesign(d, for: previewSide)
                })
    }

    /// Choosing a label brings its own lettering as a starting point. It never changes the
    /// shell or the case: those are chosen on their own (a saved Design can dress them all
    /// at once, as one step you can undo).
    private var labelBinding: Binding<LabelStyle> {
        Binding(get: { draft.sideDesign(previewSide).label }, set: { new in
            let side = previewSide
            guard new != draft.sideDesign(side).label else { return }
            if Studio.shared.allows(new.studioItem) {
                step("Label design") { applyLabel(new, side: side) }
            } else {
                // A Studio label while Studio isn't unlocked: offer it, and make the choice
                // once it is. The picker stays on the label the tape has meanwhile.
                Task { @MainActor in Studio.shared.gate(new.studioItem) { step("Label design") { applyLabel(new, side: side) } } }
            }
        })
    }

    private func applyLabel(_ new: LabelStyle, side: Side) {
        var d = draft.sideDesign(side)
        d.label = new
        if let design = new.design {
            d.ink = design.ink
        } else if new.isStudio {
            // A Studio family brings its lettering, never a shell: the shell stays yours.
            d.ink = StudioFamily.defaultInk
        }
        draft.setSideDesign(d, for: side)
    }

    /// Both sides wearing one label, or each its own (Studio).
    private var linkedBinding: Binding<Bool> {
        Binding(get: { draft.sidesLinked }, set: { linked in
            if linked {
                guard let b = draft.look?.sideB else { return }
                if b == draft.sideDesign(.a) {
                    step("One label on both sides") { draft.studioLook.sideB = nil }
                } else {
                    // Two different labels: ask which to keep rather than lose one quietly.
                    relinkAsk = true
                }
            } else {
                Studio.shared.gate(.tapeDetails) {
                    step("A label for each side") { draft.studioLook.sideB = draft.sideDesign(.a) }
                    previewSide = .b
                }
            }
        })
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

    // MARK: Body

    var body: some View {
        withPrompts
            .navigationTitle(isNew ? "Label your tape" : "Edit tape")
            .navigationBarTitleDisplayMode(.inline)
            // In a room with its own look: the editor as a calm paper workbench.
            .roomStationery(title: isNew ? "Label your tape" : "Edit tape")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if draft != opened { confirmDiscard = true } else { finish() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Save" : "Done") { save() }
                        .disabled(allTracks.isEmpty)
                }
                // While typing: put the keyboard away to see the whole tape, or just finish.
                ToolbarItemGroup(placement: .keyboard) {
                    Button("View preview") {
                        endTyping()
                        canvasLarge = true
                    }
                    Spacer()
                    Button("Done") { endTyping() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                if draft.minutesPerSide < neededMinutes {
                    // Fitting the length on opening isn't an edit you'd undo.
                    let before = draft
                    fitLength()
                    if draft != before { restoring = true }
                }
                if !openedFitted {
                    opened = draft
                    openedFitted = true
                }
                canvasView = EditorViewpoint.view(canvasView, keptIn: workspace)
            }
            .confirmationDialog("Discard your changes to this tape?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { finish() }
                Button("Keep editing", role: .cancel) {}
            }
            .sheet(isPresented: $showingDesigns) { designsSheet }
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
            // The sounds heard while choosing were this tape's: back to the loaded tape's.
            .onDisappear { deck.fx.character = deck.soundCharacter(for: deck.tape) }
    }

    /// The workbench: the canvas beside the inspector when the open Duo is wide, above it
    /// otherwise, with the workspaces, undo and redo and Designs in one bar over both.
    private var editor: some View {
        GeometryReader { geo in
            let fit = EditorLayout.fit(geo.size, largeCanvas: canvasLarge, largeText: dynamicType.isAccessibilitySize)
            let wide = fit.wide
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                TapeCanvas(tape: draft, workspace: workspace, view: $canvasView, side: $previewSide,
                           canExpand: !wide, large: $canvasLarge)
                    .frame(width: wide ? fit.canvas : nil, height: wide ? nil : fit.canvas)
                    .overlay(alignment: .top) { hiddenChangeHint }
                    .animation(ChromeMetrics.transition, value: hiddenChange?.face)
                    .onChange(of: canvasView) { _, v in if hiddenChange?.face == v { hiddenChange = nil } }
                Divider()
                form
            }
            .safeAreaInset(edge: .top, spacing: 0) { workbenchBar(compact: geo.size.width < 560) }
        }
        .onChange(of: draft) { old, new in
            // A new sound character you picked: hear it at once, without changing the deck's
            // own voicing or the music. Not for an undo or redo, only for the control itself.
            if old.look?.sounds != new.look?.sounds, !restoring {
                deck.fx.preview(character: deck.soundCharacter(for: new))
            }
            if restoring {
                restoring = false
            } else {
                remember(old, new)
            }
        }
        // Whether the lettering reads on this side, a moment after the label settles.
        // Only while the label settings are open and can be changed: no drawing otherwise.
        .task(id: readabilityKey) {
            guard readabilityKey != nil else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            readability = await LabelReadability.check(draft, side: previewSide, library: library)
        }
    }

    private var readabilityKey: String? {
        guard lookAllowed, isOpen(.label) else { return nil }
        return "\(previewSide.rawValue)|\(draft.dressed(for: previewSide).lookKey)"
    }

    /// The editor with its questions: which label to keep, naming a look, and the crop.
    private var withPrompts: some View {
        editor
            .confirmationDialog("Use one label on both sides?", isPresented: $relinkAsk, titleVisibility: .visible) {
                Button("Keep side A's label") { step("Side A's label on both sides") { draft.studioLook.sideB = nil } }
                Button("Keep side B's label") {
                    if let b = draft.look?.sideB {
                        step("Side B's label on both sides") {
                            draft.studioLook.sideB = nil
                            draft.setSideDesign(b, for: .a)
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The two sides have different labels. The one you keep goes on both sides, and Undo brings the other back.")
            }
            .sheet(item: $cropping) { job in
                CoverCropper(image: job.image, onUse: { img in
                    useCover(img, job: job)
                    cropping = nil
                }, onCancel: { cropping = nil })
            }
    }

    /// The inspector: the controls of the workspace on show, scrolling on their own.
    private var form: some View {
        Form {
            if workspace == .cassette || workspace == .contents {
                Section("Title and artist") {
                    TextField("Title", text: $draft.title)
                    TextField("Artist", text: $draft.artist)
                }
            }
            if isOpen(.label) { labelGroup }
            if isOpen(.shell) { shellGroup }
            if isOpen(.packaging) { packagingGroup }
            if isOpen(.details) { detailsGroup }
            if isOpen(.sound) { soundGroup }
        }
    }

    /// The workspaces, undo and redo, and Designs: one bar, the same in every layout.
    private func workbenchBar(compact: Bool) -> some View {
        let picker = Picker("Workspace", selection: Binding(get: { workspace }, set: { selectWorkspace($0) })) {
            ForEach(EditorWorkspace.allCases) { w in
                Text(w.title).tag(w)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Workspace")
        let tools = HStack(spacing: ChromeSpace.s) {
            IconButton(symbol: ChromeSymbol.undo, label: history.undoName.map { "Undo \($0)" } ?? "Undo", action: undo)
                .disabled(!history.canUndo)
            IconButton(symbol: ChromeSymbol.redo, label: history.redoName.map { "Redo \($0)" } ?? "Redo", action: redo)
                .disabled(!history.canRedo)
            IconButton(symbol: ChromeSymbol.designs, label: "Designs", showsLabel: true) { showingDesigns = true }
        }
        return Group {
            if compact {
                VStack(spacing: ChromeSpace.s) {
                    picker
                    HStack { Spacer(); tools }
                }
            } else {
                HStack(spacing: ChromeSpace.m) {
                    picker.frame(maxWidth: 460)
                    Spacer(minLength: 0)
                    tools
                }
            }
        }
        .padding(.horizontal, ChromeSpace.l)
        .padding(.vertical, ChromeSpace.s)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// Saved looks: use one, save this tape's, copy another tape's, and manage them.
    private var designsSheet: some View {
        NavigationStack {
            Form { presetsGroup }
                .navigationTitle("Designs")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { showingDesigns = false } }
                }
                .alert("Save this look", isPresented: $savingPreset) {
                    TextField("Name", text: $presetName)
                    Button("Save") { _ = presets.add(presetName, from: draft) }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("The shell, finish, labels, lettering, colours, hubs, J-card, case, condition and sounds, to use on other tapes.")
                }
                .alert("Rename this look", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                    TextField("Name", text: $renameText)
                    Button("Save") {
                        if let r = renaming { presets.rename(r.id, to: renameText) }
                        renaming = nil
                    }
                    Button("Cancel", role: .cancel) { renaming = nil }
                }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Following edits, undo and redo

    /// Keep the tape as it was before this change, so Undo can go back to it, as a named
    /// step: one pick, or one run of typing or dragging in one field (see EditorHistory).
    private func remember(_ old: Tape, _ new: Tape) {
        let edit = nextEditName.map { TapeEdit.pick($0, $0, LookPart.changed(from: old, to: new)?.0) }
            ?? TapeEdit.between(old, new)
        nextEditName = nil
        guard let edit else { return }
        history.record(from: old, name: edit.name, field: edit.field, continuous: edit.continuous)
        offerView(of: edit)
    }

    /// Put the keyboard away; the field's run of typing ends as one step.
    private func endTyping() {
        history.endRun()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// One action as one step under its own name. Nothing is recorded if it changed nothing.
    private func step(_ name: String, _ change: () -> Void) {
        let before = draft
        history.endRun()
        nextEditName = name
        change()
        if draft == before { nextEditName = nil }
    }

    /// When an edit changes a face of the tape this workspace has but isn't showing, offer
    /// to show it ("View spine"). The canvas itself never moves for an edit.
    private func offerView(of edit: TapeEdit) {
        guard let face = EditorViewpoint.offer(for: edit, showing: canvasView, in: workspace) else {
            if edit.face == canvasView { hiddenChange = nil }
            return
        }
        hiddenChange = (face, edit.name)
    }

    /// The hint over the canvas: what changed, and a key to look at it.
    @ViewBuilder private var hiddenChangeHint: some View {
        if let change = hiddenChange {
            HStack(spacing: ChromeSpace.s) {
                Text("\(change.name) changed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Button("View \(workspace.name(change.face).lowercased())") { showFace(change.face) }
                    .font(.caption.weight(.semibold))
                    .frame(minHeight: ChromeMetrics.hit)
                    .contentShape(Rectangle())
                IconButton(symbol: "xmark", label: "Dismiss") { hiddenChange = nil }
            }
            .padding(.horizontal, ChromeSpace.m)
            .background(.regularMaterial, in: Capsule())
            .padding(.top, ChromeSpace.s)
            .transition(.opacity)
            .accessibilityElement(children: .contain)
        }
    }

    /// Show a face because you asked to (the hint's key).
    private func showFace(_ face: LookPart) {
        canvasView = face
        hiddenChange = nil
    }

    private func undo() {
        guard let previous = history.undo(current: draft) else { return }
        hiddenChange = nil
        if previous != draft {
            restoring = true
            draft = previous
        }
    }

    private func redo() {
        guard let next = history.redo(current: draft) else { return }
        hiddenChange = nil
        if next != draft {
            restoring = true
            draft = next
        }
    }

    // MARK: Design presets

    /// Whether the finer Studio dressing may be changed.
    private var lookAllowed: Bool { Studio.shared.allows(.tapeDetails) }

    private func applied(_ p: AppearancePreset) -> Tape {
        var t = draft
        p.apply(to: &t)
        return t
    }

    @ViewBuilder private var presetsGroup: some View {
        Section {
            if isOpen(.presets) {
                if !lookAllowed {
                    lockedRow("Save a look and use it on any tape")
                } else {
                    if presets.presets.isEmpty {
                        Text("Save this tape's look to dress other tapes the same way.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(presets.presets) { p in
                        presetRow(p)
                    }
                    Button {
                        presetName = ""
                        savingPreset = true
                    } label: {
                        Label("Save this look", systemImage: "square.and.arrow.down")
                    }
                    let others = library.tapes.filter { $0.id != draft.id }
                    if !others.isEmpty {
                        Menu {
                            ForEach(others) { t in
                                Button(t.title.isEmpty ? "Untitled" : t.title) {
                                    step("Look of \u{201C}\(t.title.isEmpty ? "Untitled" : t.title)\u{201D}") {
                                        AppearancePreset(name: "", from: t).apply(to: &draft)
                                    }
                                }
                            }
                        } label: {
                            Label("Copy the look of another tape", systemImage: "doc.on.doc")
                        }
                    }
                }
            }
        } header: {
            header(.presets)
        } footer: {
            if isOpen(.presets) {
                Text("A look keeps the shell and its finish, the labels, lettering and colours, hubs, tape, screws, J-card, case, condition and sounds. Using one never changes a tape's title, artist, music, sides, length, cover, dedication, notes or side names.")
            }
        }
    }

    private func presetRow(_ p: AppearancePreset) -> some View {
        let isDefault = presets.defaultID == p.id
        return HStack(spacing: ChromeSpace.m) {
            // The look on this tape, drawn live: what Use would give it.
            CassetteView(tape: applied(p), side: .a)
                .aspectRatio(CassetteGeometry.width / CassetteGeometry.height, contentMode: .fit)
                .frame(width: 64)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name)
                if isDefault {
                    Text("New tapes start with this").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if AppearancePreset.same(applied(p), draft) {
                Text("In use").font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Use") { step("Design \u{201C}\(p.name)\u{201D}") { p.apply(to: &draft) } }
                    .buttonStyle(.borderless)
            }
            Menu {
                Button {
                    presets.update(p.id, from: draft)
                } label: {
                    Label("Save this tape's look here", systemImage: "arrow.down.doc")
                }
                Button {
                    presets.setDefault(isDefault ? nil : p.id)
                } label: {
                    Label(isDefault ? "Stop using for new tapes" : "Use for new tapes", systemImage: "star")
                }
                Button {
                    renameText = p.name
                    renaming = p
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    presets.delete(p.id)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("More for \(p.name)")
        }
    }

    /// A row that offers Studio for a locked group.
    private func lockedRow(_ title: String) -> some View {
        Button {
            Studio.shared.gate(.tapeDetails) {}
        } label: {
            Label(title, systemImage: "paintbrush.pointed")
        }
        .studioLocked(.tapeDetails, alignment: .trailing)
    }

    // MARK: Label and lettering

    @ViewBuilder private var labelGroup: some View {
        Section {
            if isOpen(.label) {
                Toggle("Same label on both sides", isOn: linkedBinding)
                    .studioLocked(lookAllowed ? nil : .tapeDetails, alignment: .trailing)
                Picker("Side", selection: $previewSide) {
                    Text("Side A").tag(Side.a)
                    Text("Side B").tag(Side.b)
                }
                .pickerStyle(.segmented)
                Picker("Label", selection: labelBinding) {
                    ForEach(LabelStyle.allCases) { style in
                        if let thumb = LabelThumbnail.image(style) {
                            Label { Text(labelName(style)) } icon: { Image(uiImage: thumb).renderingMode(.original) }.tag(style)
                        } else {
                            Text(labelName(style)).tag(style)
                        }
                    }
                }
                Picker("Lettering", selection: sideField(\.ink)) {
                    ForEach(InkStyle.allCases) { Text($0.name).tag($0) }
                }
                Group {
                    sideColourRow("Label paper", \.labelPaper, default: .white)
                    sideColourRow("Lettering colour", \.lettering, default: draft.sideDesign(previewSide).ink.color)
                    palettes
                    if lookAllowed { readabilityRow }
                    Toggle("Soft backing behind the words", isOn: Binding(
                        get: { draft.sideDesign(previewSide).textBacking == true },
                        set: { on in sideField(\.textBacking).wrappedValue = on ? true : nil }))
                    TextField("Side \(previewSide.letter) name, lettered on its label", text: sideText(\.sideTitleA, \.sideTitleB))
                    TextField("A line about side \(previewSide.letter), printed on the J-card",
                              text: sideText(\.sideNoteA, \.sideNoteB), axis: .vertical)
                        .lineLimit(1...3)
                    if !draft.sidesLinked {
                        Button("Copy side A's label to side B") { step("Copy side A's label") { draft.studioLook.sideB = draft.sideDesign(.a) } }
                        Button("Copy side B's label to side A") {
                            if let b = draft.look?.sideB { draft.setSideDesign(b, for: .a) }
                        }
                    }
                }
                .disabled(!lookAllowed)
            }
        } header: {
            header(.label, reset: lookAllowed ? { step("Reset label") { resetLabel() } } : nil)
        } footer: {
            if isOpen(.label) {
                Text(draft.sidesLinked
                     ? "Both sides wear this label. Turn off Same label on both sides to dress side B its own way; the shell, hubs, tape and case stay the cassette's own. Side names and lines are each side's."
                     : "Each side has its own label. The shell, hubs, tape, screws, window and case are shared by both sides.")
            }
        }
    }

    private func resetLabel() {
        var d = draft.sideDesign(previewSide)
        d.labelPaper = nil
        d.lettering = nil
        d.textBacking = nil
        draft.setSideDesign(d, for: previewSide)
        if previewSide == .a {
            draft.studioLook.sideTitleA = nil
            draft.studioLook.sideNoteA = nil
        } else {
            draft.studioLook.sideTitleB = nil
            draft.studioLook.sideNoteB = nil
        }
    }

    /// One colour of the side being edited, with a way back to the usual colour.
    private func sideColourRow(_ title: String, _ key: WritableKeyPath<SideDesign, String?>, default fallback: Color) -> some View {
        let field = sideField(key)
        return HStack {
            ColorPicker(title, selection: Binding(get: { Color(hexString: field.wrappedValue) ?? fallback },
                                                  set: { field.wrappedValue = $0.hexString }),
                        supportsOpacity: false)
            if field.wrappedValue != nil {
                Button("Reset") { field.wrappedValue = nil }
                    .buttonStyle(.borderless)
                    .font(.footnote)
            }
        }
    }

    /// A side's own words: the key for side A or side B, whichever is being edited.
    private func sideText(_ a: WritableKeyPath<TapeLook, String?>, _ b: WritableKeyPath<TapeLook, String?>) -> Binding<String> {
        text(previewSide == .a ? a : b)
    }

    /// Colours that go together: a tap sets this side's paper and lettering and the
    /// J-card's accent and spine. Every colour can still be changed on its own after.
    private var palettes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Palettes").font(.subheadline)
            // Say once what a palette touches, so it never surprises.
            Text("Sets side \(previewSide.letter)'s paper and lettering, the J-card's accent and the spine.")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(LabelPalette.all) { p in
                        Button {
                            applyPalette(p)
                        } label: {
                            VStack(spacing: 4) {
                                HStack(spacing: 0) {
                                    Color(hex: p.paper)
                                    Color(hex: p.lettering)
                                    Color(hex: p.accent)
                                }
                                .frame(width: 54, height: 22)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1))
                                Text(p.name).font(.caption2).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(p.name) palette")
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.vertical, 4)
    }

    private func applyPalette(_ p: LabelPalette) {
        var d = draft.sideDesign(previewSide)
        d.labelPaper = Color.hexText(p.paper)
        d.lettering = Color.hexText(p.lettering)
        draft.setSideDesign(d, for: previewSide)
        draft.studioLook.jcardAccent = Color.hexText(p.accent)
        draft.studioLook.spineColor = Color.hexText(p.spine)
    }

    /// A note when the words may be hard to read on this side, with one-tap help that
    /// changes nothing until it's tapped.
    @ViewBuilder private var readabilityRow: some View {
        if let r = readability, !r.readable {
            VStack(alignment: .leading, spacing: 8) {
                Label(r.lowContrast ? "The words may be hard to read on this label"
                                    : "The pattern is busy behind the words",
                      systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(ChromeRole.warning.color(nil))
                HStack(spacing: 8) {
                    if let s = r.suggestion {
                        Button("Use readable lettering") { sideField(\.lettering).wrappedValue = s }
                    }
                    if draft.sideDesign(previewSide).textBacking != true {
                        Button("Add a soft backing") { sideField(\.textBacking).wrappedValue = true }
                    }
                }
                .buttonStyle(.bordered)
                .font(.footnote)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: Shell and hardware

    @ViewBuilder private var shellGroup: some View {
        Section {
            if isOpen(.shell) {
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
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(s.name) shell")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAddTraits(draft.shell == s ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                Group {
                    Picker("Finish", selection: Binding(get: { draft.shellFinish }, set: { draft.studioLook.finish = $0 })) {
                        Text("As made").tag(ShellFinish?.none)
                        ForEach(ShellFinish.options(for: draft.shell)) { Text($0.name).tag(ShellFinish?.some($0)) }
                    }
                    Picker("Condition", selection: Binding(get: { draft.look?.condition ?? .fresh },
                                                           set: { draft.studioLook.condition = $0 == .fresh ? nil : $0 })) {
                        ForEach(TapeCondition.allCases) { Text($0.name).tag($0) }
                    }
                    hubsRow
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
                }
                .disabled(!lookAllowed)
                LabeledContent("Formulation", value: "Type IV · Metal")
            }
        } header: {
            header(.shell, reset: lookAllowed ? { step("Reset shell") { resetShell() } } : nil)
        } footer: {
            if isOpen(.shell) {
                Text("Finishes that see through (frosted, smoked) are offered only on a shell you can see through. Condition adds a little wear to the plastic and the label's paper, never over the words.")
            }
        }
    }

    private func resetShell() {
        var l = draft.studioLook
        l.finish = nil
        l.condition = nil
        l.ribbon = nil
        l.windowFrame = nil
        l.screws = nil
        l.typeName = nil
        draft.studioLook = l
        draft.hubs = nil
    }

    private var hubsRow: some View {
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
    }

    // MARK: Cover and packaging

    @ViewBuilder private var packagingGroup: some View {
        if workspace == .tapeCase {
            Section {
                coverRows
            } header: {
                header(.packaging, reset: lookAllowed ? { step("Reset packaging") { resetPackaging() } } : nil)
            } footer: {
                Text("One cover for the case and the J-card's front: a Studio design drawn for this tape, or a photo of your own, cropped to the square. Pick the Album art label to show it on the cassette as well.")
            }
        }
        if workspace == .jcard {
            Section("J-card") {
                Picker("J-card", selection: jcardBinding) {
                    Text("Standard").tag(JCardStyle?.none)
                    ForEach(JCardStyle.allCases) { f in
                        Text(Studio.shared.allows(.jcards) ? f.name : "\(f.name) · Studio").tag(JCardStyle?.some(f))
                    }
                }
                Group {
                    colourRow("J-card accent", \.jcardAccent, default: Color(hex: 0xC8452B))
                    Picker("Printed card", selection: choice(\.jcardFormat, default: JCardFormat.standard)) {
                        ForEach(JCardFormat.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Inside", selection: choice(\.inside, default: InsideLayout.stacked)) {
                        ForEach(InsideLayout.allCases) { Text($0.name).tag($0) }
                    }
                    TextField("A dedication, printed inside", text: text(\.dedication), axis: .vertical)
                        .lineLimit(2...6)
                    TextField("Liner notes, pages of the booklet",
                              text: Binding(get: { draft.linerNotes ?? "" },
                                            set: { draft.linerNotes = $0.isEmpty ? nil : $0 }),
                              axis: .vertical)
                        .lineLimit(3...10)
                }
                .disabled(!lookAllowed)
            }
            Section {
                Group {
                    Picker("Layout", selection: choice(\.backLayout, default: BackPanelLayout.songs)) {
                        ForEach(BackPanelLayout.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField("Recorded (a date or a place)", text: text(\.recorded))
                    TextField("Year", text: text(\.releaseYear))
                        .keyboardType(.numberPad)
                    TextField("Your label or imprint", text: text(\.imprint))
                    TextField("Catalogue number", text: text(\.catalogNumber))
                        .textInputAutocapitalization(.characters)
                }
                .disabled(!lookAllowed)
            } header: {
                Text("Back panel")
            } footer: {
                Text("Each side's songs and total are added for you. Details left empty aren't printed. The front shows the cover chosen under Case.")
            }
        }
        if workspace == .tapeCase {
            Section("Case and spine") {
                Group {
                    Picker("Case", selection: choice(\.casePlastic, default: CasePlastic.clear)) {
                        ForEach(CasePlastic.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if draft.look?.casePlastic == .tinted {
                        colourRow("Case tint", \.caseTint, default: Color(red: 0.25, green: 0.45, blue: 0.8))
                    }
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
                .disabled(!lookAllowed)
            }
        }
    }

    private func resetPackaging() {
        var l = draft.studioLook
        l.jcardAccent = nil
        l.jcardFormat = nil
        l.inside = nil
        l.backLayout = nil
        l.casePlastic = nil
        l.caseTint = nil
        l.tray = nil
        l.trayColor = nil
        l.spineColor = nil
        draft.studioLook = l
    }

    /// The tape's cover art: one of the Studio designs drawn here, or any photo, cropped.
    @ViewBuilder private var coverRows: some View {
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
                Text("On the case, the J-card and an Album art label").font(.caption).foregroundStyle(.secondary)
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
        .onChange(of: coverPick) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self), let img = await CoverCropper.downsampled(data) {
                    cropping = CoverCropJob(image: img, sourceName: nil)
                }
                coverPick = nil
            }
        }
        if draft.artworkFile != nil {
            Button {
                let source = draft.look?.coverSource
                if let img = source.flatMap({ library.image(named: $0) }) ?? library.artwork(for: draft) {
                    cropping = CoverCropJob(image: img, sourceName: source)
                }
            } label: {
                Label("Crop and position", systemImage: "crop")
            }
            Button("Remove the cover", role: .destructive) {
                draft.artworkFile = nil
                draft.studioLook.coverSource = nil
            }
        }
    }

    /// The crop chosen: the square as the cover, and the whole photo kept to crop again.
    private func useCover(_ img: UIImage, job: CoverCropJob) {
        guard let name = library.saveArtwork(img) else { return }
        let source = job.sourceName ?? library.saveImage(job.image, name: UUID().uuidString + ".jpg", maxSide: 1600)
        draft.artworkFile = name
        draft.studioLook.coverSource = source
    }

    // MARK: Sound

    @ViewBuilder private var soundGroup: some View {
        Section {
            if isOpen(.sound) {
                Picker("Deck sounds", selection: Binding(get: { draft.look?.sounds }, set: { draft.studioLook.sounds = $0 })) {
                    Text("Default").tag(SoundCharacter?.none)
                    ForEach(SoundCharacter.allCases) { Text($0.name).tag(SoundCharacter?.some($0)) }
                }
                .pickerStyle(.segmented)
                .disabled(!lookAllowed)
            }
        } header: {
            header(.sound, reset: lookAllowed ? { step("Reset sound") { resetSound() } } : nil)
        } footer: {
            if isOpen(.sound) {
                Text("How the keys and door sound while this tape is in the deck. Default is as recorded, or suits the player when Key sounds suit the player is on in Settings. You'll hear each as you choose it, and music keeps playing.")
            }
        }
    }

    private func resetSound() { draft.studioLook.sounds = nil }

    // MARK: Tape details

    @ViewBuilder private var detailsGroup: some View {
        Section {
            if isOpen(.details) {
                Picker("Length", selection: $draft.minutesPerSide) {
                    ForEach(lengthOptions, id: \.self) { m in
                        Text("C\(Int((m * 2).rounded())) · \(Int(m)) min a side").tag(m)
                    }
                }
                Stepper("Side A ends after song \(draft.sideA.count)", value: splitBinding, in: 0...allTracks.count)
                Button("Balance the two sides") { splitBinding.wrappedValue = Tape.balancedSplit(allTracks) }
            }
        } header: {
            header(.details)
        } footer: {
            if isOpen(.details) {
                Text("Side A \(draft.musicLength(.a).mmss) · Side B \(draft.musicLength(.b).mmss). Anything left over at the end of a side is blank tape, just like a real recording.")
            }
        }
        if isOpen(.details) {
            originalSection
            trackSection(.a)
            trackSection(.b)
        }
    }

    private var originalSection: some View {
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
    }

    // MARK: Look helpers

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

    private func chooseDesign(_ d: CoverDesign) {
        Studio.shared.gate(.coverDesigns) {
            if let name = library.saveArtwork(d.render()) {
                draft.artworkFile = name
                draft.studioLook.coverSource = nil
            }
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
