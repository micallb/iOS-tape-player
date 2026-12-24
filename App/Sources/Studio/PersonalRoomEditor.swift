import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Pick a photo (Photos picker or Files: no library access asked for), name it, and it
/// becomes a room. Framing follows in the editor.
struct NewPersonalRoomSheet: View {
    var onMade: (PersonalRoom) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var fromFiles = false
    @State private var working = false
    @State private var failure: String?
    @State private var made: PersonalRoom?

    var body: some View {
        NavigationStack {
            Group {
                if let made {
                    PersonalRoomEditor(roomID: made.id, isNew: true) {
                        onMade(made)
                        dismiss()
                    }
                } else {
                    Form {
                        Section {
                            PhotosPicker(selection: $pick, matching: .images) {
                                Label("Choose from Photos", systemImage: "photo.on.rectangle")
                            }
                            Button {
                                fromFiles = true
                            } label: {
                                Label("Choose from Files", systemImage: "folder")
                            }
                            if working {
                                HStack { ProgressView(); Text("Bringing it in…").foregroundStyle(.secondary) }
                            }
                        } footer: {
                            Text("A photo of a desk, a table or a shelf works best: something to stand the player on, with room above it. Spindle keeps its own copy, sized for the screen.")
                        }
                    }
                    .navigationTitle("New room")
                    .navigationBarTitleDisplayMode(.inline)
                    .sheetBottom(close: "Cancel") { dismiss() }
                }
            }
        }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task { @MainActor in
                working = true
                defer { working = false; pick = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        failure = PersonalRooms.ImportError.notAPicture.localizedDescription
                        return
                    }
                    made = try await PersonalRooms.shared.makeRoom(from: data, name: nextName())
                } catch {
                    failure = (error as? LocalizedError)?.errorDescription ?? "That photo couldn't be used."
                }
            }
        }
        .fileImporter(isPresented: $fromFiles, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            Task { @MainActor in
                working = true
                defer { working = false }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    guard size <= 80 << 20 else { throw PersonalRooms.ImportError.tooLarge }
                    let data = try Data(contentsOf: url, options: .mappedIfSafe)
                    made = try await PersonalRooms.shared.makeRoom(from: data, name: nextName())
                } catch {
                    failure = (error as? LocalizedError)?.errorDescription ?? "That file couldn't be used."
                }
            }
        }
        .alert(failure ?? "", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func nextName() -> String {
        let n = PersonalRooms.shared.rooms.count + 1
        return n == 1 ? "My room" : "My room \(n)"
    }
}

/// One personal room: its name, how it's framed on each screen, its words and light.
struct PersonalRoomEditor: View {
    let roomID: UUID
    var isNew = false
    var onDone: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var rooms = PersonalRooms.shared
    @State private var room: PersonalRoom?
    @State private var shape: RoomPlates.Shape = .portrait
    @State private var confirmDelete = false
    @State private var image: UIImage?

    var body: some View {
        Form {
            if let binding = roomBinding {
                Section {
                    TextField("Name", text: binding.name)
                        .onChange(of: binding.wrappedValue.name) { _, new in
                            if new.count > 40 { binding.wrappedValue.name = String(new.prefix(40)) }
                        }
                }

                Section {
                    Picker("Screen", selection: $shape) {
                        ForEach(RoomPlates.Shape.allCases, id: \.self) { s in
                            Text(s == .cover ? "Closed" : (s == .portrait ? "Upright" : "Wide")).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    FramingCanvas(image: image, shape: shape, framing: framingBinding(binding))
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                    // The same zoom and reset as the cover crop and the designer's canvas.
                    HStack(spacing: ChromeSpace.m) {
                        Image(systemName: "minus.magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                        Slider(value: zoomBinding(binding), in: 1...3)
                            .accessibilityLabel("Zoom for the \(shape.name.lowercased()) screen")
                        Image(systemName: "plus.magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                        IconButton(symbol: ChromeSymbol.reset, label: "Centre and fill") {
                            binding.wrappedValue.framing[shape.rawValue] = .standard
                        }
                    }
                } header: {
                    Text("Framing")
                } footer: {
                    Text("Drag the picture to move it; pinch or use the slider to zoom. Each screen keeps its own framing: \(shape.name.lowercased()).")
                }

                Section {
                    Picker("Words", selection: binding.tone) {
                        ForEach(PersonalRoom.Tone.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Light like", selection: binding.lightFromRaw) {
                        ForEach(lightChoices(current: binding.wrappedValue.lightFromRaw)) { e in Text(e.name).tag(e.rawValue) }
                    }
                } header: {
                    Text("Words and light")
                } footer: {
                    Text("The 3D light and the crate's own wood are borrowed from the room you pick. Crate material and Studio lighting can still be changed on their own.")
                }

                Section {
                    Button("Duplicate this room") {
                        if let copy = rooms.duplicate(binding.wrappedValue) { room = copy }
                    }
                    Button("Delete this room", role: .destructive) { confirmDelete = true }
                }
            } else {
                Text("This room is no longer here.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(isNew ? "Frame your room" : (room?.name ?? "Room"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isNew {
                ActionButton(title: "Use this room", symbol: "checkmark", kind: .primary) { save(); onDone?() }
                    .frame(height: ChromeMetrics.pairedHeight)
                    .padding(.horizontal, ChromeSpace.l)
                    .padding(.vertical, ChromeSpace.s)
            }
        }
        .onAppear {
            room = rooms.rooms.first { $0.id == roomID }
            loadImage()
        }
        .onDisappear { save() }
        .confirmationDialog("Delete this room?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete room", role: .destructive) {
                rooms.delete(room?.id ?? roomID)
                room = nil
                if isNew { onDone?() } else { dismiss() }
            }
        } message: {
            Text("Spindle's copy of the picture is removed. The photo in Photos or Files isn't touched.")
        }
    }

    /// The rooms a personal room can borrow its light from: the ones offered, plus a
    /// retired one this room already borrows from, so its choice still shows.
    private func lightChoices(current: String) -> [SpindleEnvironment] {
        var list = SpindleEnvironment.curated
        if let e = SpindleEnvironment(rawValue: current), SpindleEnvironment.retired.contains(e) { list.append(e) }
        return list
    }

    private var roomBinding: Binding<PersonalRoom>? {
        guard room != nil else { return nil }
        let fallback = PersonalRoom(name: "", imageFile: "", pixelWidth: 1, pixelHeight: 1)
        return Binding(get: { room ?? fallback }, set: { room = $0 })
    }

    private func framingBinding(_ b: Binding<PersonalRoom>) -> Binding<PlateFraming> {
        Binding(get: { b.wrappedValue.framing(shape) },
                set: { b.wrappedValue.framing[shape.rawValue] = $0 })
    }

    private func zoomBinding(_ b: Binding<PersonalRoom>) -> Binding<CGFloat> {
        Binding(get: { b.wrappedValue.framing(shape).zoom },
                set: { z in
                    var f = b.wrappedValue.framing(shape)
                    f.zoom = z
                    b.wrappedValue.framing[shape.rawValue] = f
                })
    }

    /// Written once, when the editor closes (or Use is tapped), never while dragging.
    private func save() {
        guard let room, rooms.rooms.contains(where: { $0.id == room.id }) else { return }
        var r = room
        if r.name.trimmingCharacters(in: .whitespaces).isEmpty { r.name = "My room" }
        rooms.update(r)
    }

    private func loadImage() {
        guard let room else { return }
        let url = PersonalRooms.folder.appendingPathComponent(room.imageFile)
        Task { @MainActor in image = await Skin.plate(at: url, maxPixels: 1400) }
    }
}

/// The picture inside a frame the shape of the chosen screen, to drag and pinch.
private struct FramingCanvas: View {
    let image: UIImage?
    let shape: RoomPlates.Shape
    @Binding var framing: PlateFraming
    @State private var dragStart: PlateFraming?
    @State private var pinchStart: CGFloat?

    var body: some View {
        GeometryReader { geo in
            let a = shape.aspect
            let k = min(geo.size.width / a.width, geo.size.height / a.height)
            let frame = CGSize(width: a.width * k, height: a.height * k)
            ZStack(alignment: .topLeading) {
                Color.black
                if let image {
                    let r = framing.rect(image: image.size, in: frame)
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
                // Where the player usually stands, as a guide.
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(width: frame.width * 0.7, height: frame.height * (shape == .landscape ? 0.5 : 0.32))
                    .offset(x: frame.width * 0.15, y: frame.height * (shape == .landscape ? 0.36 : 0.48))
            }
            // Top-leading, so a picture larger than the frame sits at its framed offset.
            .frame(width: frame.width, height: frame.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            .gesture(drag(frame))
            .simultaneousGesture(pinch)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityLabel("Framing preview for \(shape.name)")
    }

    private func drag(_ frame: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { v in
                guard let image else { return }
                let start = dragStart ?? framing
                if dragStart == nil { dragStart = framing }
                let r = start.rect(image: image.size, in: frame)
                var f = start
                f.focusX = min(1, max(0, start.focusX - v.translation.width / max(1, r.width)))
                f.focusY = min(1, max(0, start.focusY - v.translation.height / max(1, r.height)))
                framing = f
            }
            .onEnded { _ in dragStart = nil }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { v in
                let start = pinchStart ?? framing.zoom
                if pinchStart == nil { pinchStart = framing.zoom }
                framing.zoom = min(3, max(1, start * v.magnification))
            }
            .onEnded { _ in pinchStart = nil }
    }
}
