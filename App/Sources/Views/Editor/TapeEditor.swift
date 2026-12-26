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
    /// A photo the listener just picked, rather than the cover already on the tape.
    var picked = false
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
    @AppStorage("editor.workspace") var workspaceRaw = EditorWorkspace.cassette.rawValue
    @State var canvasView: LookPart = .cassette
    @State var canvasLarge = false
    /// The finer label and shell controls, folded under the essentials until opened.
    @AppStorage("editor.labelMore") var labelMore = false
    @AppStorage("editor.shellMore") var shellMore = false
    @Environment(\.dynamicTypeSize) var dynamicType
    @State var showingDesigns = false
    @State var confirmDiscard = false
    /// The tape as it was when the editor opened (after its length is fitted), to tell
    /// whether anything changed.
    @State var opened: Tape
    @State var openedFitted = false
    // Undo and redo, for this visit to the editor.
    @State var history = EditorHistory<Tape>()
    @State var restoring = false
    /// The name of the action about to change the draft (a reset, a Design, a label), so
    /// it's one step under its own name.
    @State var nextEditName: String?
    /// A face of the tape that just changed and isn't on show, offered as "View spine".
    @State var hiddenChange: (face: LookPart, name: String)?
    // Sides, presets, readability and the cover crop.
    @State var relinkAsk = false
    @State var savingPreset = false
    @State var presetName = ""
    @State var renaming: AppearancePreset?
    @State var renameText = ""
    @State var readability: LabelReadability?
    @State var cropping: CoverCropJob?
    @State var sending = false
    @State var sentToChatGPT = false
    @AppStorage("imagineInsert") var withInsert = false
    @State var importingZip = false
    @State var zipNote: String?
    @State var coverPick: PhotosPickerItem?
    @Environment(\.scenePhase) var scenePhase
    /// The keyboard is up: the editor's own bar steps aside, so each control shows once
    /// and nothing sits half under the keyboard (MB's review of the J-card tab).
    @State var keyboardUp = false
    /// Where to pick up from, if iOS ended Spindle with this tape open in the designer,
    /// or a fold or unfold rebuilt the screens under it.
    var restore: EditorRestore?
    /// Saved or cancelled: nothing to keep for later.
    @State var finished = false
    /// This draft counts as open while the designer exists.
    @State var liveToken: EditorLiveToken?

    init(draft: Tape, isNew: Bool, onDone: (() -> Void)? = nil, restore: EditorRestore? = nil) {
        _draft = State(initialValue: restore?.draft ?? draft)
        _opened = State(initialValue: restore?.opened ?? draft)
        _openedFitted = State(initialValue: restore != nil)
        if let restore {
            _canvasView = State(initialValue: LookPart(rawValue: restore.canvasView) ?? .cassette)
            _previewSide = State(initialValue: restore.side)
        }
        self.isNew = restore?.isNew ?? isNew
        self.onDone = onDone
        self.restore = restore
    }

    /// Keep the designer's place for when Spindle comes back (see EditorRestore).
    func keepPlace() {
        EditorRestore.save(EditorRestore(draft: draft, opened: opened, isNew: isNew, workspace: workspaceRaw,
                                         canvasView: canvasView.rawValue, side: previewSide,
                                         labelMore: labelMore, shellMore: shellMore))
    }

    var allTracks: [TrackRef] { draft.sideA + draft.sideB }
    var longestSide: Double { max(draft.musicLength(.a), draft.musicLength(.b)) }
    var neededMinutes: Double { Tape.standardMinutes(fitting: longestSide) }
    var presets: AppearancePresets { AppearancePresets.shared }

    var lengthOptions: [Double] {
        var opts = Set([23.0, 30, 45, 60].filter { $0 >= neededMinutes })
        opts.insert(neededMinutes)
        opts.insert(draft.minutesPerSide)
        return opts.sorted()
    }

    var splitBinding: Binding<Int> {
        Binding(get: { draft.sideA.count }, set: { n in
            let all = allTracks
            let k = min(max(0, n), all.count)
            draft.sideA = Array(all.prefix(k))
            draft.sideB = Array(all.dropFirst(k))
            fitLength()
        })
    }

    // MARK: Workspaces

    var workspace: EditorWorkspace { EditorWorkspace(rawValue: workspaceRaw) ?? .cassette }

    /// A group is shown when its workspace is (saved looks have their own sheet).
    func isOpen(_ g: EditorGroup) -> Bool { g == .presets || workspace.groups.contains(g) }

    /// Another workspace, picked: its controls, and the canvas on its whole object.
    func selectWorkspace(_ w: EditorWorkspace) {
        guard w != workspace else { return }
        workspaceRaw = w.rawValue
        canvasView = EditorViewpoint.start(of: w)
        hiddenChange = nil
    }

    /// A group's heading, with its reset.
    func header(_ g: EditorGroup, reset: (() -> Void)? = nil) -> some View {
        HStack {
            Text(g.title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let reset {
                Button("Reset", action: reset)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(RowAction())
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
    func sideField<T>(_ key: WritableKeyPath<SideDesign, T>) -> Binding<T> {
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
    var labelBinding: Binding<LabelStyle> {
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

    func applyLabel(_ new: LabelStyle, side: Side) {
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
    var linkedBinding: Binding<Bool> {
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
    var jcardBinding: Binding<JCardStyle?> {
        Binding(get: { draft.jcard }, set: { new in
            guard new != draft.jcard else { return }
            if new == nil || Studio.shared.allows(.jcards) {
                draft.jcard = new
            } else {
                Task { @MainActor in Studio.shared.gate(.jcards) { draft.jcard = new } }
            }
        })
    }

    func chooseShell(_ s: ShellStyle) {
        if Studio.shared.allows(s.studioItem) {
            draft.shell = s
        } else {
            Studio.shared.gate(s.studioItem) { draft.shell = s }
        }
    }

    /// A label's name in the menu, marked while it's a locked Studio one.
    func labelName(_ style: LabelStyle) -> String {
        style.isStudio && !Studio.shared.allows(style.studioItem) ? "\(style.name) · Studio" : style.name
    }

    // MARK: Body

    var body: some View {
        withPrompts
            .navigationTitle(isNew ? "Label your tape" : "Customize tape")
            .navigationBarTitleDisplayMode(.inline)
            // In a room with its own look: the editor as a calm paper workbench.
            .roomStationery(title: isNew ? "Label your tape" : "Customize tape")
            // No bar along the top and nothing to drag: Cancel and Done sit in the bar at
            // the bottom, pinned outside the scrolling, in reach of the hand (MB's review:
            // the bar scrolled away, the sheet could be dragged half shut, and the
            // controls belong at the bottom and the right, not the top).
            .toolbar(.hidden, for: .navigationBar)
            .interactiveDismissDisabled()
            .toolbar {
                // While typing, the editor's bar steps aside and these two sit on the
                // keyboard instead: once each, as real buttons, never over another.
                ToolbarItemGroup(placement: .keyboard) {
                    Button {
                        endTyping()
                        canvasLarge = true
                    } label: {
                        Label("View preview", systemImage: "eye").labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    Button("Done typing") { endTyping() }
                        .fontWeight(.semibold)
                        .buttonStyle(.borderedProminent)
                }
            }
            .onChange(of: scenePhase) { _, p in
                switch p {
                case .background, .inactive: keepPlace()
                // Still open in memory: nothing to restore on a later launch.
                case .active: EditorRestore.clear()
                @unknown default: break
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardUp = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardUp = false
            }
            .onAppear {
                if liveToken == nil { liveToken = EditorLiveToken(draft.id) }
                // On screen (or back on screen after a cover over it closed): it's open,
                // so there's nothing to reopen.
                if EditorRestore.pending()?.draft.id == draft.id { EditorRestore.clear() }
                if let restore {
                    workspaceRaw = restore.workspace
                    if let m = restore.labelMore { labelMore = m }
                    if let m = restore.shellMore { shellMore = m }
                    EditorRestore.clear()
                }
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
            .fullScreenCover(isPresented: $showingDesigns) { designsSheet }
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
            .onDisappear {
                deck.fx.character = deck.soundCharacter(for: deck.tape)
                // Folding or unfolding the Duo rebuilds the screens for the other one, which
                // closes whatever was open on them. Keep the design, its tab and its edits,
                // so it opens again as it was on the new screen (MB: unfolding after an
                // Apple Music import lost the whole design).
                if !finished { keepPlace() }
            }
    }

    /// The workbench: the canvas beside the inspector when the open Duo is wide, above it
    /// otherwise, with the workspaces, undo and redo and Designs in one bar over both.
    var editor: some View {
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
                // The workspaces sit between the tape and its controls (in the middle of
                // the screen, not at the top), then the one scrolling list of controls.
                VStack(spacing: 0) {
                    workspacePicker
                    Divider()
                    form
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !keyboardUp { bottomBar(width: geo.size.width) }
            }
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

    var readabilityKey: String? {
        guard lookAllowed, isOpen(.label) else { return nil }
        return "\(previewSide.rawValue)|\(draft.dressed(for: previewSide).lookKey)"
    }

    /// The editor with its questions: which label to keep, naming a look, and the crop.
    var withPrompts: some View {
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
            .fullScreenCover(item: $cropping) { job in
                CoverCropper(image: job.image, onUse: { img in
                    useCover(img, job: job)
                    cropping = nil
                }, onCancel: { cropping = nil })
            }
    }

    /// The inspector: the controls of the workspace on show, scrolling on their own.
    var form: some View {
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
    /// Cassette, Case, J-card, Contents: the four workspaces, just above the controls.
    var workspacePicker: some View {
        Picker("Workspace", selection: Binding(get: { workspace }, set: { selectWorkspace($0) })) {
            ForEach(EditorWorkspace.allCases) { w in
                Text(w.title).tag(w)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Workspace")
        .padding(.horizontal, ChromeSpace.l)
        .padding(.vertical, ChromeSpace.s)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    /// The one bar of the editor, pinned at the bottom: Cancel, Undo, Redo, Designs, the two
    /// steps with ChatGPT (copy and open it, then import what it made) and Done (or Save),
    /// the same in every layout and never scrolled away. Words where there's room for them.
    func bottomBar(width: CGFloat) -> some View {
        let words = width >= 900, chatWords = width >= 720
        return VStack(spacing: 0) {
            if let note = chatNote {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, ChromeSpace.s)
            }
            HStack(spacing: chatWords ? ChromeSpace.s : 3) {
                Button {
                    if draft != opened { confirmDiscard = true } else { finish() }
                } label: {
                    Group {
                        if chatWords { Text("Cancel") } else { Image(systemName: "xmark").fontWeight(.semibold) }
                    }
                    .frame(minWidth: ChromeMetrics.hit, minHeight: ChromeMetrics.hit)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressDim())
                .accessibilityLabel("Cancel")
                .accessibilityHint(draft != opened ? "Asks before discarding your changes" : "")
                Spacer(minLength: 0)
                IconButton(symbol: ChromeSymbol.undo, label: history.undoName.map { "Undo \($0)" } ?? "Undo",
                           showsLabel: words, action: undo)
                    .disabled(!history.canUndo)
                IconButton(symbol: ChromeSymbol.redo, label: history.redoName.map { "Redo \($0)" } ?? "Redo",
                           showsLabel: words, action: redo)
                    .disabled(!history.canRedo)
                IconButton(symbol: ChromeSymbol.designs, label: "Designs", showsLabel: words) { showingDesigns = true }
                IconButton(symbol: sentToChatGPT ? "checkmark.circle" : "sparkles", label: "Make with ChatGPT",
                           showsLabel: chatWords) { Task { await generate() } }
                    .disabled(sending || allTracks.isEmpty)
                    .accessibilityHint("Copies a prompt for this tape, and opens ChatGPT")
                    .layoutPriority(1)
                IconButton(symbol: "square.and.arrow.down", label: "Import from ChatGPT", showsLabel: chatWords) { importingZip = true }
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Button {
                    save()
                } label: {
                    Text(isNew ? "Save" : "Done")
                        .fontWeight(.semibold)
                        .fixedSize()
                        .padding(.horizontal, chatWords ? ChromeSpace.m : 2)
                        .frame(minHeight: ChromeMetrics.hit)
                }
                .buttonStyle(.borderedProminent)
                .disabled(allTracks.isEmpty)
            }
            .padding(.vertical, ChromeSpace.s)
        }
        .padding(.horizontal, chatWords ? ChromeSpace.l : ChromeSpace.s)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    /// What to do next with ChatGPT, or why a file couldn't be used, over the bar.
    var chatNote: String? {
        zipNote ?? (sentToChatGPT ? "Copied. Paste it in a new ChatGPT chat, then import the file it gives you." : nil)
    }

    /// Saved looks: use one, save this tape's, copy another tape's, and manage them.
    var designsSheet: some View {
        NavigationStack {
            Form { presetsGroup }
                .navigationTitle("Designs")
                .navigationBarTitleDisplayMode(.inline)
                .sheetBottom(close: "Done") { showingDesigns = false }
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
    func remember(_ old: Tape, _ new: Tape) {
        let edit = nextEditName.map { TapeEdit.pick($0, $0, LookPart.changed(from: old, to: new)?.0) }
            ?? TapeEdit.between(old, new)
        nextEditName = nil
        guard let edit else { return }
        history.record(from: old, name: edit.name, field: edit.field, continuous: edit.continuous)
        offerView(of: edit)
    }

    /// Put the keyboard away; the field's run of typing ends as one step.
    func endTyping() {
        history.endRun()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// One action as one step under its own name. Nothing is recorded if it changed nothing.
    func step(_ name: String, _ change: () -> Void) {
        let before = draft
        history.endRun()
        nextEditName = name
        change()
        if draft == before { nextEditName = nil }
    }

    /// When an edit changes a face of the tape this workspace has but isn't showing, offer
    /// to show it ("View spine"). The canvas itself never moves for an edit.
    func offerView(of edit: TapeEdit) {
        guard let face = EditorViewpoint.offer(for: edit, showing: canvasView, in: workspace) else {
            if edit.face == canvasView { hiddenChange = nil }
            return
        }
        hiddenChange = (face, edit.name)
    }

    /// The hint over the canvas: what changed, and a key to look at it.
    @ViewBuilder var hiddenChangeHint: some View {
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
    func showFace(_ face: LookPart) {
        canvasView = face
        hiddenChange = nil
    }

    func undo() {
        guard let previous = history.undo(current: draft) else { return }
        hiddenChange = nil
        if previous != draft {
            restoring = true
            draft = previous
        }
    }

    func redo() {
        guard let next = history.redo(current: draft) else { return }
        hiddenChange = nil
        if next != draft {
            restoring = true
            draft = next
        }
    }

    // MARK: Design presets

    /// Whether the finer Studio dressing may be changed.
    var lookAllowed: Bool { Studio.shared.allows(.tapeDetails) }

    func applied(_ p: AppearancePreset) -> Tape {
        var t = draft
        p.apply(to: &t)
        return t
    }

    @ViewBuilder var presetsGroup: some View {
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

    func presetRow(_ p: AppearancePreset) -> some View {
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
                    .buttonStyle(RowAction())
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
    /// Said where Studio's options are, while Studio isn't unlocked: what needs it and how
    /// to get it, so greyed-out controls never look broken. Tapping it opens Studio.
    @ViewBuilder func studioNote(_ what: String) -> some View {
        if !lookAllowed {
            Button {
                Studio.shared.gate(.tapeDetails) {}
            } label: {
                HStack(alignment: .top, spacing: ChromeSpace.m) {
                    StudioMark()
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(what) need Spindle Studio").foregroundStyle(.primary)
                        Text("A one-time purchase. Tap here, or any greyed-out option, to see what it adds.")
                            .font(ChromeType.secondary)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .frame(minHeight: ChromeMetrics.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressDim())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Spindle Studio")
        }
    }

    func lockedRow(_ title: String) -> some View {
        Button {
            Studio.shared.gate(.tapeDetails) {}
        } label: {
            Label(title, systemImage: "paintbrush.pointed")
        }
        .studioLocked(.tapeDetails, alignment: .trailing)
    }

    // MARK: Look helpers

    /// A colour of the tape's own, as text in its look; empty for the usual colour.
    func colour(_ key: WritableKeyPath<TapeLook, String?>, default fallback: Color) -> Binding<Color> {
        Binding(get: { Color(hexString: draft.studioLook[keyPath: key]) ?? fallback },
                set: { new in draft.studioLook[keyPath: key] = new.hexString })
    }

    func text(_ key: WritableKeyPath<TapeLook, String?>) -> Binding<String> {
        Binding(get: { draft.studioLook[keyPath: key] ?? "" },
                set: { new in draft.studioLook[keyPath: key] = new.isEmpty ? nil : new })
    }

    func choice<T>(_ key: WritableKeyPath<TapeLook, T?>, default fallback: T) -> Binding<T> {
        Binding(get: { draft.studioLook[keyPath: key] ?? fallback },
                set: { new in draft.studioLook[keyPath: key] = new })
    }

    /// One colour row: the picker, and a way back to the usual colour once one is set.
    func colourRow(_ title: String, _ key: WritableKeyPath<TapeLook, String?>, default fallback: Color) -> some View {
        HStack {
            ColorPicker(title, selection: colour(key, default: fallback), supportsOpacity: false)
            if draft.studioLook[keyPath: key] != nil {
                Button("Reset") { step("Reset \(title.lowercased())") { draft.studioLook[keyPath: key] = nil } }
                    .buttonStyle(RowAction())
                    .font(.footnote)
                    .frame(minHeight: ChromeMetrics.hit)
            }
        }
    }

    func chooseDesign(_ d: CoverDesign) {
        Studio.shared.gate(.coverDesigns) {
            if let name = library.saveArtwork(d.render()) {
                draft.artworkFile = name
                draft.ownCover = true
                draft.studioLook.coverSource = nil
            }
        }
    }

    /// Take an imagined original's dressing, keeping the label you've written.
    func take(_ t: Tape) {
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

    /// Copy the prompt (and the cover, where it may go) and open the ChatGPT app.
    func generate() async {
        guard !sending else { return }
        sending = true
        zipNote = nil
        await ChatGPTApp.send(draft, insert: withInsert, library: library)
        sending = false
        sentToChatGPT = true
    }

    func trackSection(_ side: Side) -> some View {
        let total = draft.tracks(side).reduce(0) { $0 + $1.duration }
        return Section {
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
                    Text(t.duration.mmss).font(.caption.monospacedDigit()).fixedSize().foregroundStyle(.secondary)
                }
            }
            .onDelete { idx in
                step(idx.count == 1 ? "Delete a song" : "Delete songs") {
                    if side == .a { draft.sideA.remove(atOffsets: idx) } else { draft.sideB.remove(atOffsets: idx) }
                    fitLength()
                }
            }
            .onMove { from, to in
                step("Move a song") {
                    if side == .a { draft.sideA.move(fromOffsets: from, toOffset: to) } else { draft.sideB.move(fromOffsets: from, toOffset: to) }
                }
            }
        } header: {
            // The side's real running time against the room the tape gives it.
            HStack {
                Text("Side \(side.letter)")
                Spacer()
                Text("\(total.mmss) of \(draft.sideLength.mmss)")
                    .monospacedDigit()
                    .foregroundStyle(total > draft.sideLength + 0.5 ? ChromeRole.warning.color(nil) : Color.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    func fitLength() {
        if draft.minutesPerSide < neededMinutes || isNew {
            draft.minutesPerSide = neededMinutes
        }
    }

    func save() {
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

    func finish() {
        finished = true
        EditorRestore.clear()
        if Imagine.reopenDraft == draft.id { Imagine.reopenDraft = nil }
        if let onDone { onDone() } else { dismiss() }
    }
}

/// A small picture of a curated label on its shell, for the label menu.
enum LabelThumbnail {
    static var cache: [LabelStyle: UIImage] = [:]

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
