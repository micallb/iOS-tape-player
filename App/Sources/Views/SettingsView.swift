import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck
    @Environment(MotionLight.self) var light

    var body: some View {
        @Bindable var s = settings
        NavigationStack {
            Form {
                Section {
                    Picker("Layout", selection: $s.layoutMode) {
                        ForEach(LayoutMode.allCases) { Text($0.name).tag($0) }
                    }
                    Toggle("Fold to play", isOn: $s.foldToPlay)
                    Toggle("Unfold to pause", isOn: $s.unfoldToPause)
                    Picker("Crate buttons when closed", selection: $s.crateControls) {
                        ForEach(CrateControls.allCases) { Text($0.name).tag($0) }
                    }
                } header: {
                    Text("iPhone Duo")
                } footer: {
                    Text("Open, Spindle is a studio deck with your shelf beside it and everything playable right there. Closed, the cover screen becomes a pocket player. \"Fold to play\" starts the tape when you shut the phone, if you like that ritual — it's never required. Closed, your tapes' buttons can sit down the side of the screen beside the camera, leaving the crate more room, or along the top.")
                }

                Section {
                    NavigationLink {
                        PlayerPicker(onPick: { dismiss() })
                    } label: {
                        HStack(spacing: 12) {
                            PlayerSwatch(model: settings.player).frame(width: 54, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(settings.player.name)
                                Text("\(String(settings.player.year)) · \(settings.player.family.single)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Player")
                }

                Section {
                    NavigationLink {
                        RoomPicker()
                    } label: {
                        LabeledContent("Room", value: settings.activeEnvironment.name)
                    }
                    Picker("Tape crate", selection: $s.crateStyle) {
                        ForEach(CrateStyle.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Player", selection: $s.playerStyle) {
                        ForEach(PlayerStyle.allCases) { Text($0.name).tag($0) }
                    }
                } header: {
                    Text("Look")
                } footer: {
                    Text("The room is the table, light and crate wood around the player, and how a new mixtape is dressed; tapes you've made keep their look. Top-down looks into the crate from above, spines up, mostly flat. 3D gives solid cases to flick through and a solid machine to turn round, zoom into and press. Players without a photographed face are always 2D.")
                }

                Section {
                    Toggle("Side keys in a drawer", isOn: $s.keysInDrawer)
                    Toggle("Now playing in the side drawer", isOn: $s.nowPlayingInDrawer)
                    if s.nowPlayingInDrawer {
                        Picker("Now playing bar", selection: $s.nowPlayingRibbon) {
                            ForEach(RibbonSize.allCases) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    Toggle("Drag the now playing bar to scrub", isOn: $s.scrubNowPlaying)
                } header: {
                    Text("2D player")
                } footer: {
                    Text("Drawers give the machine the whole screen. Swipe in from the right edge, or tap the grip there, for the keys and the Now Playing button; the button slides the bar out beside them. Tap the machine, or slide the bar back, to put it away. When a machine's keys sit below it instead, the bar goes under them. Expanded shows the album art and the song's waveform to drag through.")
                }

                MusicAccessSection()

                Section {
                    Picker("Versions", selection: $s.versions) {
                        ForEach(VersionPreference.allCases) { Text($0.name).tag($0) }
                    }
                } header: {
                    Text("Recording from Apple Music")
                } footer: {
                    Text("When an album or song comes in both an explicit and a clean edition, search shows the one you prefer. \"Show both\" lists each, marked E or CLEAN, so you can choose every time.")
                }

                Section {
                    AppIconPicker()
                } header: {
                    Text("App icon")
                }

                Section("Deck") {
                    Picker("Auto reverse", selection: $s.autoReverse) {
                        ForEach(AutoReverseMode.allCases) { Text($0.name).tag($0) }
                    }
                    labeled("Tape volume", value: $s.volume)
                    labeled("Mechanical sounds", value: $s.mechanicalSounds)
                    NavigationLink {
                        SoundEffectsSettings()
                    } label: {
                        LabeledContent("Sound effects", value: settings.mutedSounds.isEmpty ? "All on" : "\(SoundFX.catalogue.count - settings.mutedSounds.count) of \(SoundFX.catalogue.count) on")
                    }
                    Toggle("Key sounds suit the player", isOn: $s.soundsFollowPlayer)
                    Toggle("Haptics", isOn: $s.haptics)
                    Toggle("Light follows tilt", isOn: $s.motionLighting)
                    Toggle("Keep screen on while playing", isOn: $s.keepAwake)
                }

                Section {
                    Toggle("Pocket mode", isOn: $s.pocketMode)
                } header: {
                    Text("Lock Screen")
                } footer: {
                    Text("The song playing and its play, pause and skip controls are on the Lock Screen and in the Dynamic Island, as for any music app. Pocket mode keeps the phone from locking while a tape plays: after 20 seconds it fades to black, and a tap brings the player right back. It uses more battery.")
                }

                Section {
                    labeled("Tape hiss & motor hum", value: $s.hiss)
                    labeled("Wow & flutter", value: $s.wowFlutter)
                    Toggle("Tape EQ (formulation colour)", isOn: $s.tapeEQ)
                } header: {
                    Text("Tape character")
                } footer: {
                    Text("Applied to imported audio files. Songs from the music library are played by iOS itself, so they sound clean.")
                }

                StudioSettingsSection()

                BackupSection()

                TipJarSection()

                #if SPINDLE_STUDIO_PHONE_TEST
                Section {
                    NavigationLink {
                        StudioTestingView()
                    } label: {
                        Label("Studio Testing", systemImage: "testtube.2")
                    }
                    DemoTapesRow()
                } header: {
                    Text("Developer · test build")
                } footer: {
                    Text("Only in the Studio phone-test build: switch Studio access without a purchase, or swap your tapes for the demo tapes (19 mixtapes, no copyrighted songs).")
                }
                #endif

                Section("About") {
                    LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .onChange(of: settings.motionLighting) { _, on in if on { light.start() } else { light.stop() } }
        .onDisappear {
            settings.save()
            deck.applySettings()
        }
        .onChange(of: settings.hiss) { _, _ in deck.applySettings() }
        .onChange(of: settings.volume) { _, _ in deck.applySettings() }
        .onChange(of: settings.tapeEQ) { _, _ in deck.applySettings() }
        .onChange(of: settings.mechanicalSounds) { _, _ in deck.applySettings() }
        .onChange(of: settings.mutedSounds) { _, _ in deck.applySettings() }
        .onChange(of: settings.soundsFollowPlayer) { _, _ in deck.applySettings() }
        .onChange(of: settings.haptics) { _, _ in deck.applySettings() }
        .onChange(of: settings.pocketMode) { _, _ in deck.applySettings() }
        .onChange(of: settings.playerID) { _, _ in deck.applySettings() }
    }

    private func labeled(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Slider(value: value, in: 0...1)
        }
    }
}

/// Every mechanical sound the deck makes, each one switchable on its own.
struct SoundEffectsSettings: View {
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck

    var body: some View {
        List {
            Section {
                ForEach(SoundFX.catalogue, id: \.id) { item in
                    HStack(spacing: 12) {
                        Button {
                            deck.fx.preview(item.id)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(.tint.opacity(0.12)))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Listen to \(item.name)")
                        Toggle(isOn: binding(item.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                Text(item.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } footer: {
                Text("Tap the speaker to hear one, even when it's off. The overall level is the \"Mechanical sounds\" slider.")
            }
            Section {
                Button("Turn all on") { settings.mutedSounds = [] }
                    .disabled(settings.mutedSounds.isEmpty)
                Button("Turn all off") { settings.mutedSounds = Set(SoundFX.catalogue.map(\.id)) }
                    .disabled(settings.mutedSounds.count == SoundFX.catalogue.count)
            }
        }
        .navigationTitle("Sound effects")
        .onChange(of: settings.mutedSounds) { _, _ in
            settings.save()
            deck.applySettings()
        }
    }

    private func binding(_ id: String) -> Binding<Bool> {
        Binding {
            !settings.mutedSounds.contains(id)
        } set: { on in
            if on { settings.mutedSounds.remove(id) } else { settings.mutedSounds.insert(id) }
        }
    }
}

/// Every player you can use, grouped by kind.
struct PlayerPicker: View {
    @Environment(AppSettings.self) var settings
    /// The room's type (Match room appearance): each machine's name in its sans, like an
    /// equipment catalogue. The list itself stays iOS's own.
    @Environment(\.roomAppearance) private var room
    /// Called once a player is picked, so Settings can close and show it on the deck.
    var onPick: () -> Void = {}
    @State private var looking: PlayerModel?

    var body: some View {
        List {
            Section {
                ForEach(PlayerModel.studio) { m in
                    row(m)
                }
            } header: {
                Text("Spindle Studio")
            } footer: {
                Text("Original designs with their own doors, keys and meters, working like every other deck.")
            }
            ForEach(PlayerFamily.allCases, id: \.self) { family in
                Section(family.name) {
                    ForEach(PlayerModel.free.filter { $0.family == family }) { m in
                        row(m)
                    }
                }
            }
            Section {
                EmptyView()
            } footer: {
                Text("Colours, materials, keys and features follow the original machines. Their makers' names and logos aren't reproduced.")
            }
        }
        .navigationTitle("Player")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $looking) { m in
            PlayerObjectViewer(model: m)
        }
    }

    private func row(_ m: PlayerModel) -> some View {
        HStack(spacing: 10) {
            Button {
                Studio.shared.gate(m.studioItem) {
                    withAnimation(.easeInOut(duration: 0.3)) { settings.playerID = m.id }
                    settings.save()
                    // Close Settings so the new machine is on screen straight away.
                    onPick()
                }
            } label: {
                HStack(spacing: 14) {
                    PlayerSwatch(model: m).frame(width: 72, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(m.name)  ·  \(String(m.year))")
                            .font(room?.body(16, bold: true) ?? .body.weight(.semibold)).foregroundStyle(.primary)
                        Text(features(m))
                            .font(room?.body(12, relativeTo: .caption2) ?? .caption2).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    if !Studio.shared.allows(m.studioItem) { StudioMark() }
                    if settings.player.id == m.id {
                        Image(systemName: "checkmark").foregroundStyle(.tint)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            Button { looking = m } label: {
                Image(systemName: "rotate.3d").font(.title3)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Look at the \(m.name) in 3D")
        }
    }

    private func features(_ m: PlayerModel) -> String {
        var f: [String] = []
        switch m.meters {
        case .needles: f.append("VU meters")
        case .leds: f.append("LED meters")
        case .none: break
        }
        if m.counter { f.append("tape counter") }
        if m.hotline { f.append("hotline button") }
        if m.radio { f.append("radio dial") }
        if m.family == .boombox { f.append("speakers") }
        switch m.display {
        case .vfd: f.append("fluorescent display")
        case .lcd: f.append("LCD")
        case .maskingTape: break
        }
        return f.joined(separator: " · ")
    }
}

/// A tiny drawing of a player for lists.
struct PlayerSwatch: View {
    let model: PlayerModel

    var body: some View {
        if let plate = Skin.thumbnail("face_\(model.id)") {
            // The photographed machine itself.
            Image(uiImage: plate).resizable().scaledToFit()
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
        } else {
            drawn
        }
    }

    private var drawn: some View {
        let m = model
        return ZStack {
            BodySurface(material: m.material, color: m.body, skin: m.bodySkinName)
            VStack(spacing: 3) {
                if m.family == .boombox {
                    HStack(spacing: 4) {
                        Circle().fill(Color(white: 0.1)).overlay(Circle().strokeBorder(Color(white: 0.4), lineWidth: 1))
                        RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.06)).aspectRatio(1.5, contentMode: .fit)
                        Circle().fill(Color(white: 0.1)).overlay(Circle().strokeBorder(Color(white: 0.4), lineWidth: 1))
                    }
                } else {
                    RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.06)).aspectRatio(1.6, contentMode: .fit)
                }
                RoundedRectangle(cornerRadius: 2).fill(m.band).frame(height: 7)
                    .overlay(HStack(spacing: 2) {
                        ForEach(0..<5, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1).fill(m.keyColor)
                        }
                    }.padding(1.5))
            }
            .padding(5)
            if m.hotline {
                Circle().fill(m.accent).frame(width: 7, height: 7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(4)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.black.opacity(0.3), lineWidth: 1))
    }
}


/// The Home Screen icons Spindle ships with. Each name is an app icon set in the asset
/// catalog (AppIcon-<Name>); Settings shows Skin/icon_<name>.png as its preview.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case classic = "Classic", ruby = "Ruby", mint = "Mint", amber = "Amber",
         sport = "Sport", blue = "Blue", boombox = "Boombox", gold = "Gold"
    var id: String { rawValue }
    /// nil is the primary icon.
    var iconName: String? { self == .classic ? nil : "AppIcon-\(rawValue)" }
    var preview: UIImage? { Skin.thumbnail("icon_\(rawValue.lowercased())") }

    @MainActor static var current: AppIconChoice {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.iconName == name } ?? .classic
    }
}

private struct AppIconPicker: View {
    @State private var chosen: AppIconChoice = .classic
    @State private var failed = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(AppIconChoice.allCases) { icon in
                    Button { choose(icon) } label: {
                        VStack(spacing: 6) {
                            Group {
                                if let img = icon.preview {
                                    Image(uiImage: img).resizable()
                                } else {
                                    Color.gray.opacity(0.3)
                                }
                            }
                            .frame(width: 62, height: 62)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(chosen == icon ? Color.accentColor : .white.opacity(0.12), lineWidth: chosen == icon ? 3 : 0.5))
                            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                            Text(icon.rawValue)
                                .font(.caption2.weight(chosen == icon ? .bold : .regular))
                                .foregroundStyle(chosen == icon ? .primary : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(icon.rawValue) icon")
                    .accessibilityAddTraits(chosen == icon ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
        }
        .onAppear { chosen = .current }
        .alert("Couldn't change the icon", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("iOS didn't allow it just now. Try again in a moment.")
        }
    }

    private func choose(_ icon: AppIconChoice) {
        guard icon != chosen, UIApplication.shared.supportsAlternateIcons else { return }
        let previous = chosen
        chosen = icon
        UIApplication.shared.setAlternateIconName(icon.iconName) { error in
            if error != nil {
                DispatchQueue.main.async {
                    chosen = previous
                    failed = true
                }
            }
        }
    }
}

/// Whether Spindle may use the music library, with a way to change it: iOS asks only
/// once, so after a "Don't Allow" the switch lives in the Settings app.
private struct MusicAccessSection: View {
    @Environment(\.scenePhase) private var phase
    @State private var access = MusicLibrary.access

    var body: some View {
        Section {
            LabeledContent("Access", value: label)
            switch access {
            case .notAsked:
                Button("Allow access") {
                    Task {
                        if await MusicLibrary.requestAccess() { Availability.shared.refresh() }
                        access = MusicLibrary.access
                    }
                }
            case .unavailable:
                EmptyView()
            default:
                Button(access == .allowed ? "Manage in Settings" : "Turn on in Settings") {
                    MusicLibrary.openSystemSettings()
                }
            }
        } header: {
            Text("Apple Music")
        } footer: {
            Text(footer)
        }
        // Coming back from the Settings app shows the new answer.
        .onChange(of: phase) { _, p in
            if p == .active {
                access = MusicLibrary.access
                if access == .allowed { Availability.shared.refresh() }
            }
        }
    }

    private var label: String {
        switch access {
        case .allowed: "Allowed"
        case .notAsked: "Not asked yet"
        case .denied: "Off"
        case .restricted: "Restricted"
        case .unavailable: "Not available"
        }
    }

    private var footer: String {
        switch access {
        case .allowed: "Spindle can record albums and playlists from your library and Apple Music."
        case .notAsked: "Spindle needs your library to record albums and playlists from it and from Apple Music."
        case .denied: "Recording from your library and Apple Music is off. In Settings, turn on Media & Apple Music for Spindle."
        case .restricted: "Screen Time or a device profile keeps Spindle from your music library."
        case .unavailable: "This copy of Spindle was built without music library access."
        }
    }
}
