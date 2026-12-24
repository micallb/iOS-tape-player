import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// The Cassette workspace's inspector: the label and its lettering (each side), the shell
// and its hardware. Part of TapeEditor; it shares the editor's one draft and undo.
extension TapeEditor {
    // MARK: Label and lettering

    @ViewBuilder var labelGroup: some View {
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
                if lookAllowed { readabilityRow }
                studioNote("Paper, colours, side words and side B's own label")
                // The essentials stay in view; the finer dressing is one tap away.
                DisclosureGroup("Paper, colours and side words", isExpanded: $labelMore) {
                    Group {
                        sideColourRow("Label paper", \.labelPaper, default: .white)
                        sideColourRow("Lettering colour", \.lettering, default: draft.sideDesign(previewSide).ink.color)
                        palettes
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
                                if let b = draft.look?.sideB { step("Copy side B's label") { draft.setSideDesign(b, for: .a) } }
                            }
                        }
                    }
                    // Free: the finer controls show what Studio adds, without changing anything.
                    .studioOnly(!lookAllowed)
                }
            }
        } header: {
            header(.label, reset: lookAllowed ? resetLabelStep : nil)
        } footer: {
            if isOpen(.label) {
                Text(draft.sidesLinked
                     ? "Both sides wear this label. Turn off Same label on both sides to dress side B its own way; the shell, hubs, tape and case stay the cassette's own. Side names and lines are each side's."
                     : "Each side has its own label. The shell, hubs, tape, screws, window and case are shared by both sides.")
            }
        }
    }

    /// Reset label, as one named undo step.
    func resetLabelStep() { step("Reset label") { resetLabel() } }

    func resetLabel() {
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
    func sideColourRow(_ title: String, _ key: WritableKeyPath<SideDesign, String?>, default fallback: Color) -> some View {
        let field = sideField(key)
        return HStack {
            ColorPicker(title, selection: Binding(get: { Color(hexString: field.wrappedValue) ?? fallback },
                                                  set: { field.wrappedValue = $0.hexString }),
                        supportsOpacity: false)
            if field.wrappedValue != nil {
                Button("Reset") { step("Reset \(title.lowercased())") { field.wrappedValue = nil } }
                    .buttonStyle(RowAction())
                    .font(.footnote)
                    .frame(minHeight: ChromeMetrics.hit)
            }
        }
    }

    /// A side's own words: the key for side A or side B, whichever is being edited.
    func sideText(_ a: WritableKeyPath<TapeLook, String?>, _ b: WritableKeyPath<TapeLook, String?>) -> Binding<String> {
        text(previewSide == .a ? a : b)
    }

    /// Colours that go together: a tap sets this side's paper and lettering and the
    /// J-card's accent and spine. Every colour can still be changed on its own after.
    var palettes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Palettes").font(.subheadline)
            // Say once what a palette touches, so it never surprises.
            Text("Sets side \(previewSide.letter)'s paper and lettering, the J-card's accent and the spine.")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(LabelPalette.all) { p in
                        Button {
                            step("Palette \u{201C}\(p.name)\u{201D}") { applyPalette(p) }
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
                        .buttonStyle(PressDim())
                        .accessibilityLabel("\(p.name) palette")
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(.vertical, 4)
    }

    func applyPalette(_ p: LabelPalette) {
        var d = draft.sideDesign(previewSide)
        d.labelPaper = Color.hexText(p.paper)
        d.lettering = Color.hexText(p.lettering)
        draft.setSideDesign(d, for: previewSide)
        draft.studioLook.jcardAccent = Color.hexText(p.accent)
        draft.studioLook.spineColor = Color.hexText(p.spine)
    }

    /// A note when the words may be hard to read on this side, with one-tap help that
    /// changes nothing until it's tapped.
    @ViewBuilder var readabilityRow: some View {
        if let r = readability, !r.readable {
            VStack(alignment: .leading, spacing: 8) {
                Label(r.lowContrast ? "The words may be hard to read on this label"
                                    : "The pattern is busy behind the words",
                      systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(ChromeRole.warning.color(nil))
                HStack(spacing: 8) {
                    if let s = r.suggestion {
                        Button("Use readable lettering") { step("Readable lettering") { sideField(\.lettering).wrappedValue = s } }
                    }
                    if draft.sideDesign(previewSide).textBacking != true {
                        Button("Add a soft backing") { step("Soft backing") { sideField(\.textBacking).wrappedValue = true } }
                    }
                }
                .buttonStyle(.bordered)
                .font(.footnote)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: Shell and hardware

    @ViewBuilder var shellGroup: some View {
        Section {
            if isOpen(.shell) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: ChromeSpace.m) {
                        ForEach(ShellStyle.allCases) { s in
                            // The shell as a swatch of its plastic: ring and check when chosen,
                            // the Studio mark where it's Studio's.
                            Swatch(name: s.name, selected: draft.shell == s, action: { chooseShell(s) }) {
                                RoundedRectangle(cornerRadius: ChromeMetrics.tileRadius - 1)
                                    .fill(s.color.opacity(max(0.45, s.opacity)))
                                    .frame(width: 44, height: 28)
                                    .overlay(RoundedRectangle(cornerRadius: ChromeMetrics.tileRadius - 1)
                                        .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1))
                            }
                            .studioLocked(s.studioItem)
                        }
                    }
                    .padding(.vertical, ChromeSpace.xs)
                }
                studioNote("Finish, condition, hubs, tape, window and screws")
                Group {
                    Picker("Finish", selection: Binding(get: { draft.shellFinish }, set: { draft.studioLook.finish = $0 })) {
                        Text("As made").tag(ShellFinish?.none)
                        ForEach(ShellFinish.options(for: draft.shell)) { Text($0.name).tag(ShellFinish?.some($0)) }
                    }
                    Picker("Condition", selection: Binding(get: { draft.look?.condition ?? .fresh },
                                                           set: { draft.studioLook.condition = $0 == .fresh ? nil : $0 })) {
                        ForEach(TapeCondition.allCases) { Text($0.name).tag($0) }
                    }
                }
                .studioOnly(!lookAllowed)
                DisclosureGroup("Hubs, tape, window and screws", isExpanded: $shellMore) {
                    Group {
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
                    .studioOnly(!lookAllowed)
                }
                LabeledContent("Formulation", value: "Type IV · Metal")
            }
        } header: {
            header(.shell, reset: lookAllowed ? resetShellStep : nil)
        } footer: {
            if isOpen(.shell) {
                Text("Finishes that see through (frosted, smoked) are offered only on a shell you can see through. Condition adds a little wear to the plastic and the label's paper, never over the words.")
            }
        }
    }

    /// Reset shell, as one named undo step.
    func resetShellStep() { step("Reset shell") { resetShell() } }

    func resetShell() {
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

    var hubsRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hubs").font(.subheadline)
            HStack(spacing: 12) {
                ForEach(HubColor.allCases) { h in
                    let on = (draft.hubs ?? .white) == h
                    Swatch(name: "\(h.name) hubs", selected: on, showsName: false, action: {
                        draft.hubs = h == .white ? nil : h
                    }) {
                        Circle()
                            .fill(h.tint)
                            .overlay(Circle().fill(Color.black.opacity(0.85)).padding(9))
                            .overlay(Circle().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1))
                            .frame(width: 34, height: 34)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
