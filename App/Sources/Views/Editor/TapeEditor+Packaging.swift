import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// The Case and J-card workspaces' inspector: the cover, the J-card, its inside and back,
// the case and the spine. Part of TapeEditor; it shares the editor's one draft and undo.
extension TapeEditor {
    // MARK: Cover and packaging

    @ViewBuilder var packagingGroup: some View {
        if workspace == .tapeCase {
            Section {
                coverRows
            } header: {
                header(.packaging, reset: lookAllowed ? resetPackagingStep : nil)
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
                studioNote("The J-card's accent, card, inside, dedication and liner notes")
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
                .studioOnly(!lookAllowed)
            }
            Section {
                studioNote("The back panel's layout and details")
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
                .studioOnly(!lookAllowed)
            } header: {
                Text("Back panel")
            } footer: {
                Text("Each side's songs and total are added for you. Details left empty aren't printed. The front shows the cover chosen under Case.")
            }
        }
        if workspace == .tapeCase {
            Section("Case and spine") {
                studioNote("The case, its tray and the spine")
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
                .studioOnly(!lookAllowed)
            }
        }
    }

    /// Reset packaging, as one named undo step.
    func resetPackagingStep() { step("Reset packaging") { resetPackaging() } }

    func resetPackaging() {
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
    @ViewBuilder var coverRows: some View {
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
                    .buttonStyle(PressDim())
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
                    cropping = CoverCropJob(image: img, sourceName: nil, picked: true)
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
                draft.ownCover = nil
                draft.studioLook.coverSource = nil
            }
        }
    }

    /// The crop chosen: the square as the cover, and the whole photo kept to crop again.
    func useCover(_ img: UIImage, job: CoverCropJob) {
        guard let name = library.saveArtwork(img) else { return }
        let source = job.sourceName ?? library.saveImage(job.image, name: UUID().uuidString + ".jpg", maxSide: 1600)
        draft.artworkFile = name
        // Cropping the cover that came with the music doesn't make it the listener's.
        if job.picked { draft.ownCover = true }
        draft.studioLook.coverSource = source
    }
}
