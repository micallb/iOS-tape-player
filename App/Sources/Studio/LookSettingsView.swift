import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ImageIO

/// Settings › Look › Room: every room (Studio ones marked), the listener's own rooms,
/// the crate's material and the Studio lighting.
struct RoomPicker: View {
    @Environment(AppSettings.self) private var settings
    @State private var studio = Studio.shared
    @State private var personal = PersonalRooms.shared
    @State private var look = StudioLook.shared
    @State private var adding = false

    var body: some View {
        List {
            Section {
                ForEach(SpindleEnvironment.curated) { env in
                    Button {
                        studio.gate(env.studioItem) { choose(env) }
                    } label: {
                        RoomRow(title: env.name, subtitle: env.subtitle, thumbnail: RoomThumb.image(env),
                                chosen: settings.environment == env, item: env.studioItem)
                    }
                    .buttonStyle(PressDim())
                }
            } header: {
                Text("Rooms")
            } footer: {
                Text("A room is the table, its light, the crate's wood and the ink of the words on it, folded or open, 2D or 3D.")
            }

            // A room with its own type and colours: keep them, or keep the room with
            // Spindle's usual look. Stored on its own, so it stays as left.
            if settings.environment.appearance != nil {
                Section {
                    Toggle("Match room appearance", isOn: Binding(
                        get: { settings.matchRoomAppearance },
                        set: { on in
                            withAnimation(.easeInOut(duration: 0.25)) { settings.matchRoomAppearance = on }
                            settings.save()
                        }))
                } footer: {
                    Text("\(settings.environment.name) brings its own type and colours to the now playing window, the player's label and the shelf's headings. Off keeps the room with Spindle's usual look. The players' own printing and your tapes' lettering never change.")
                }
            }

            Section {
                ForEach(personal.rooms) { room in
                    HStack {
                        Button {
                            studio.gate(.personalEnvironment) {
                                personal.choose(room.id)
                                choose(.personal)
                            }
                        } label: {
                            RoomRow(title: room.name, subtitle: nil, thumbnail: RoomThumb.image(room),
                                    chosen: settings.environment == .personal && personal.activeID == room.id,
                                    item: .personalEnvironment)
                        }
                        .buttonStyle(PressDim())
                        NavigationLink {
                            PersonalRoomEditor(roomID: room.id).pushedPage()
                        } label: {
                            EmptyView()
                        }
                        .frame(width: 20)
                    }
                }
                Button {
                    studio.gate(.personalEnvironment) { adding = true }
                } label: {
                    HStack {
                        Label("Make a room from a photo", systemImage: "photo.badge.plus")
                        Spacer()
                        if !studio.allows(.personalEnvironment) { StudioMark() }
                    }
                }
            } header: {
                Text("Your rooms")
            } footer: {
                Text("Your photo is copied into Spindle and stays on this iPhone (and in your backups). Frame it for the closed and open screens.")
            }

            Section {
                NavigationLink {
                    CrateMaterialPicker().pushedPage()
                } label: {
                    LabeledContent("Crate material", value: look.crate.name)
                }
                NavigationLink {
                    StudioLightingView().pushedPage()
                } label: {
                    HStack {
                        Text("Studio lighting")
                        Spacer()
                        if !studio.allows(.advancedLighting) {
                            StudioMark()
                        } else {
                            Text(look.lighting.isNeutral ? "As the room" : "Adjusted").foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Crate and light")
            }
        }
        .navigationTitle("Room")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $adding) {
            NewPersonalRoomSheet { room in
                personal.choose(room.id)
                choose(.personal)
            }
        }
    }

    private func choose(_ env: SpindleEnvironment) {
        withAnimation(.easeInOut(duration: 0.25)) { settings.environment = env }
        settings.save()
    }
}

private struct RoomRow: View {
    let title: String
    var subtitle: String? = nil
    let thumbnail: UIImage?
    let chosen: Bool
    let item: StudioItem?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().scaledToFill()
                } else {
                    Color.gray.opacity(0.3)
                }
            }
            .frame(width: 72, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !Studio.shared.allows(item) { StudioMark() }
            if chosen { Image(systemName: "checkmark").foregroundStyle(.tint) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Small pictures of the rooms for the lists.
@MainActor
enum RoomThumb {
    static func image(_ env: SpindleEnvironment) -> UIImage? {
        let s = env.surface
        if let plates = s.plates, plates.file == nil {
            let shape: RoomPlates.Shape = plates.sizes[.landscape] != nil ? .landscape : .portrait
            return Skin.thumbnail(plates.file(shape), maxPixels: 240)
        }
        if let t = s.texture { return Skin.thumbnail(t, maxPixels: 240) }
        return nil
    }

    private static var personal: [String: UIImage] = [:]

    static func image(_ room: PersonalRoom) -> UIImage? {
        if let hit = personal[room.imageFile] { return hit }
        let url = PersonalRooms.folder.appendingPathComponent(room.imageFile)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 240,
              ] as CFDictionary) else { return nil }
        let img = UIImage(cgImage: cg)
        personal[room.imageFile] = img
        return img
    }
}

// MARK: - Crate material

struct CrateMaterialPicker: View {
    @Environment(AppSettings.self) private var settings
    @State private var look = StudioLook.shared
    @State private var studio = Studio.shared

    var body: some View {
        List {
            Section {
                ForEach(CrateMaterial.allCases) { m in
                    Button {
                        studio.gate(m.studioItem) {
                            look.crate = m
                            look.save()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CrateSwatch(texture: m.texture ?? settings.activeEnvironment.crateWood, metal: m == .brushedAluminum)
                                .frame(width: 72, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).foregroundStyle(.primary)
                                if m == .room {
                                    Text(CrateMaterial.forTexture(settings.activeEnvironment.crateWood).name)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if !studio.allows(m.studioItem) { StudioMark() }
                            if look.crate == m { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressDim())
                }
            } footer: {
                Text("For the crate in 3D and the shelf's boards, in every room. The room's own wood follows the room.")
            }
            if look.crate != .room {
                Section {
                    Button("Back to the room's own wood") {
                        look.crate = .room
                        look.save()
                    }
                }
            }
        }
        .navigationTitle("Crate material")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A board of the material, as the shelf draws it.
struct CrateSwatch: View {
    let texture: String
    var metal = false

    var body: some View {
        ZStack {
            if let img = Skin.thumbnail(texture, maxPixels: 200) {
                Image(uiImage: img).resizable(resizingMode: .tile)
            } else {
                Color.brown
            }
            LinearGradient(colors: [.white.opacity(metal ? 0.25 : 0.12), .clear, .black.opacity(0.25)],
                           startPoint: .top, endPoint: .bottom)
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.black.opacity(0.35), lineWidth: 0.8))
    }
}

// MARK: - Studio lighting

struct StudioLightingView: View {
    @Environment(AppSettings.self) private var settings
    @State private var look = StudioLook.shared
    @State private var studio = Studio.shared
    /// Edits while a slider is held; saved once it settles.
    @State private var draft = LightingAdjust.neutral

    var body: some View {
        let unlocked = studio.allows(.advancedLighting)
        Form {
            Section {
                PlayerObjectPreview()
                    .frame(height: 220)
                    .listRowInsets(EdgeInsets())
            } footer: {
                Text("Lighting changes the 3D stage: the solid player, cassettes and crate. The flat 2D player and shelf are drawn, not lit, so they look the same either way.")
            }

            Section("Presets") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(LightingAdjust.presets) { p in
                            Button(p.name) { set(p.value) }
                                .buttonStyle(.bordered)
                                .tint(draft == p.value ? Color.accentColor : Color.secondary)
                        }
                    }
                }
            }

            Section {
                slider("Brightness", \.intensity, LightingAdjust.ranges.intensity)
                slider("Warmth", \.warmth, LightingAdjust.ranges.warmth, low: "Cooler", high: "Warmer")
                slider("Fill", \.fill, LightingAdjust.ranges.fill, low: "Directional", high: "Soft")
                slider("Direction", \.direction, LightingAdjust.ranges.direction, low: "Left", high: "Right")
                slider("Shadows", \.shadow, LightingAdjust.ranges.shadow, low: "Lighter", high: "Deeper")
            } header: {
                Text("Adjust")
            }
            .disabled(!unlocked)

            Section {
                Button("Reset to the room's lighting") { set(.neutral) }
                    .disabled(draft.isNeutral)
                if !unlocked {
                    Button {
                        StudioUpsell.present(for: .advancedLighting)
                    } label: {
                        HStack { Text("Unlock Studio lighting"); Spacer(); StudioMark() }
                    }
                }
            }
        }
        .navigationTitle("Studio lighting")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { draft = look.lighting }
        .onDisappear { commit() }
    }

    private func slider(_ title: String, _ path: WritableKeyPath<LightingAdjust, Double>, _ range: ClosedRange<Double>,
                        low: String? = nil, high: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Slider(value: Binding(get: { draft[keyPath: path] }, set: { v in
                draft[keyPath: path] = v
                // Live on the stage; written to storage only when the finger lifts.
                look.lighting = draft.clamped
            }), in: range) {
                Text(title)
            } minimumValueLabel: {
                Text(low ?? "").font(.caption2).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text(high ?? "").font(.caption2).foregroundStyle(.secondary)
            } onEditingChanged: { editing in
                if !editing { commit() }
            }
        }
    }

    private func set(_ v: LightingAdjust) {
        studio.gate(.advancedLighting) {
            draft = v
            look.lighting = v
            commit()
        }
    }

    private func commit() {
        guard studio.allows(.advancedLighting) else { return }
        look.save()
    }
}

/// The chosen player, solid and lit for the room, to see the lighting on.
private struct PlayerObjectPreview: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let env = settings.activeEnvironment
        let surface = env.tableSurface(matched: settings.matchRoomAppearance)
        ZStack {
            surface.base
            if let plates = surface.plates {
                RoomPlateView(plates: plates, surface: surface)
            }
            PlayerObjectSnapshot(model: settings.player)
                .padding(16)
        }
        .onTable(env, matched: settings.matchRoomAppearance)
        .clipped()
    }
}

/// The solid player, still, for previews.
private struct PlayerObjectSnapshot: View {
    let model: PlayerModel
    @Environment(TapeLibrary.self) private var library
    @State private var rig: PlayerRig?

    var body: some View {
        Group {
            if let rig {
                PlayerStage(rig: rig, tapeID: nil, tape: nil, side: .a, resets: 0, onWindow: {})
            } else {
                ProgressView()
            }
        }
        .task(id: model.id) {
            await PlateRelief.prepare(model.id)
            rig = await PlayerRig(model: model, tape: nil, side: .a, library: library)
        }
    }
}
