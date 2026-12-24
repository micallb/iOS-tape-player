import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(AppSettings.self) var settings
    @Environment(DeckController.self) var deck
    @Environment(MotionLight.self) var light
    @State private var search = ""
    @State private var showingRooms = false
    @State private var showingPlayers = false

    // Settings as a control center: the room and the player as pictures at the top, then
    // six pages by intention, each one tap away. Every preference that was here is on
    // one of them, under the same stored key; the live effects (sound, light, the deck)
    // stay here on the root, which lives as long as Settings is open.
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // Two buttons, not two links: a Form row holding two links opens one of
                    // them for either tap, which sent a tap on the room through the player
                    // first (MB, 1.29.91). Each button opens its own page.
                    HStack(spacing: ChromeSpace.m) {
                        Button {
                            showingRooms = true
                        } label: {
                            SettingsTile(kind: "Your room", value: settings.activeEnvironment.name) {
                                if let img = RoomThumb.image(settings.activeEnvironment) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                } else {
                                    settings.activeEnvironment.surface.base
                                }
                            }
                        }
                        Button {
                            showingPlayers = true
                        } label: {
                            SettingsTile(kind: "Your player", value: "\(settings.player.name) · \(String(settings.player.year))") {
                                ZStack {
                                    Color.black.opacity(0.25)
                                    PlayerSwatch(model: settings.player).padding(ChromeSpace.s)
                                }
                            }
                        }
                    }
                    .buttonStyle(PressDim())
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(shownRoutes) { route in
                        NavigationLink { page(route).pushedPage() } label: {
                            SettingsNavRow(symbol: route.symbol, title: route.title, summary: summary(route))
                        }
                    }
                }

                #if SPINDLE_STUDIO_PHONE_TEST
                Section {
                    NavigationLink {
                        StudioTestingView().pushedPage()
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
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showingRooms) { RoomPicker().pushedPage() }
            .navigationDestination(isPresented: $showingPlayers) { PlayerPicker(onPick: { dismiss() }).pushedPage() }
            // Optional: find a page by what it holds, old names included.
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search settings")
        }
        // The round close key in the lower-right corner, in reach, on every page of
        // Settings (MB: no small centred Done at the foot).
        .sheetBottom(close: "Done") { dismiss() }
        .tint(ChromeAccent())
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

    /// The pages, or those matching the search by name, an old name or what's on them.
    private var shownRoutes: [SettingsRoute] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return SettingsRoute.allCases }
        return SettingsRoute.allCases.filter { r in
            ([r.title, summary(r)] + r.formerNames + r.searchTerms).contains { $0.lowercased().contains(q) }
        }
    }

    /// Each page, by its route.
    @ViewBuilder private func page(_ route: SettingsRoute) -> some View {
        switch route {
        case .listeningSpace: listeningSpace
        case .display: display
        case .playback: playback
        case .music: music
        case .studio: StudioSettingsView()
        case .about: about
        }
    }

    /// The current value of each page in a few words, under its name.
    private func summary(_ route: SettingsRoute) -> String {
        switch route {
        case .listeningSpace: "\(settings.crateStyle.name) crate · \(settings.playerStyle.name) player"
        case .display: "Now playing \(settings.nowPlayingRibbon.name.lowercased()) · \(settings.layoutMode == .auto ? "follows the fold" : settings.layoutMode.name.lowercased())"
        case .playback: "Volume \(Int((settings.volume * 100).rounded()))% · auto reverse \(settings.autoReverse == .off ? "off" : "on")"
        case .music: "Apple Music, versions, backups"
        case .studio: studioStatus
        case .about: "Version \(version)"
        }
    }

    private var version: String {
        "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))"
    }

    private var studioStatus: String {
        switch Studio.shared.access {
        case .unknown: "Checking…"
        case .free: "Not unlocked"
        case .unlocked: "Unlocked"
        case .pending: "Pending"
        }
    }

    // MARK: Pages

    /// The room, the player and how they're shown; the crate's finish and the light; the icon.
    private var listeningSpace: some View {
        @Bindable var s = settings
        return Form {
            Section {
                NavigationLink { RoomPicker().pushedPage() } label: {
                    LabeledContent("Room", value: settings.activeEnvironment.name)
                }
                NavigationLink { PlayerPicker(onPick: { dismiss() }).pushedPage() } label: {
                    LabeledContent("Player", value: settings.player.name)
                }
                if settings.environment.appearance != nil {
                    // Says exactly what it changes, and what it's doing now (MB's review:
                    // "a very confusing setting toggle").
                    Toggle(isOn: $s.matchRoomAppearance) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Use the room's type and colours")
                            Text(settings.matchRoomAppearance
                                 ? "On: menus, Settings and the tape editor use \(settings.environment.name)'s paper, type and colours."
                                 : "Off: menus, Settings and the tape editor keep Spindle's usual look.")
                                .font(ChromeType.secondary)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text("The room is the table, light and crate wood around the player, and how a new mixtape is dressed. Tapes you've made keep their look. The room's type and colours never change the crate material, the Studio lighting or any tape.")
            }
            Section {
                Picker("Tape crate", selection: $s.crateStyle) {
                    ForEach(CrateStyle.allCases) { Text($0.name).tag($0) }
                }
                Picker("Player", selection: $s.playerStyle) {
                    ForEach(PlayerStyle.allCases) { Text($0.name).tag($0) }
                }
            } header: {
                Text("Shown as")
            } footer: {
                Text("Top-down looks into the crate from above. 3D gives solid cases to flick through and a solid machine to turn, zoom into and press.")
            }
            Section("Crate and light") {
                NavigationLink { CrateMaterialPicker().pushedPage() } label: {
                    LabeledContent("Crate material", value: StudioLook.shared.crate.name)
                }
                NavigationLink { StudioLightingView().pushedPage() } label: {
                    Text("Studio lighting")
                }
            }
            Section("App icon") {
                AppIconPicker()
            }
        }
        .navigationTitle("Your listening space")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// How the screens are laid out and what the now playing bar does.
    private var display: some View {
        @Bindable var s = settings
        return Form {
            Section {
                Picker("Size", selection: $s.nowPlayingRibbon) {
                    ForEach(RibbonSize.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Drag the bar to scrub", isOn: $s.scrubNowPlaying)
            } header: {
                Text("Now playing")
            } footer: {
                Text("The bar comes out from its button in the control column and goes away with the same button. Expanded shows the album art and the song's waveform to drag through.")
            }
            Section {
                NavigationLink {
                    ControlColumnSettings().pushedPage()
                } label: {
                    LabeledContent("Control column", value: settings.columnHidden.isEmpty ? "All keys" : "\(settings.columnHidden.count) hidden")
                }
                Toggle("Player keys beside the 3D player", isOn: $s.columnIn3D)
            } header: {
                Text("Controls")
            } footer: {
                Text("The round keys down the right edge, the same for every player. In 2D the player's own keys are always among them; in 3D you press the machine itself, unless you switch them on here too.")
            }
            Section {
                Toggle("Show the playing tape in 3D", isOn: $s.playingTapeIn3D)
                Toggle("Just Listen fills the screen", isOn: $s.justListenFillsScreen)
            } header: {
                Text("Opened Duo")
            } footer: {
                Text("Put a tape in and play it, and the left screen shows it in 3D, to turn over and open; the crate is a tap away in the control column. Just Listen can give the player the whole unfolded screen.")
            }
            Section {
                Toggle("Show hints again", isOn: $s.showHints)
                    .onChange(of: settings.showHints) { _, on in if on { Hints.reset() } }
            } header: {
                Text("Hints")
            } footer: {
                Text("Each hint shows once, the first time it can help, and then stays out of the way. Switch this on to see them all again.")
            }
            Section {
                Picker("Layout", selection: $s.layoutMode) {
                    ForEach(LayoutMode.allCases) { Text($0.name).tag($0) }
                }
                Toggle("Fold to play", isOn: $s.foldToPlay)
                Toggle("Unfold to pause", isOn: $s.unfoldToPause)
            } header: {
                Text("iPhone Duo")
            } footer: {
                Text("Open, Spindle is a studio deck with your shelf beside it. Closed, the cover screen is a pocket player. Fold to play starts the tape when you shut the phone; it's never required.")
            }
            Section {
                Toggle("Light follows tilt", isOn: $s.motionLighting)
            }
        }
        .navigationTitle("Display & controls")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The deck's sound, its own noises and character, and the screen while it plays.
    private var playback: some View {
        @Bindable var s = settings
        return Form {
            Section {
                PercentSlider(title: "Tape volume", value: $s.volume)
                Picker("Auto reverse", selection: $s.autoReverse) {
                    ForEach(AutoReverseMode.allCases) { Text($0.name).tag($0) }
                }
                Toggle("Pick up where the tape stopped", isOn: $s.resumeTapes)
            } header: {
                Text("Deck")
            } footer: {
                Text("A tape you play from the crate starts at the beginning of side A. Switch this on to carry on from where it was last played instead. Picking a song always plays that song.")
            }
            Section("Mechanical sounds") {
                // Letting go of the slider plays a key at the new level, so you hear what
                // "mechanical sounds" are and how loud they'll be.
                PercentSlider(title: "Level", value: $s.mechanicalSounds) {
                    deck.applySettings()
                    deck.fx.preview(character: deck.soundCharacter(for: deck.tape))
                }
                NavigationLink {
                    SoundEffectsSettings().pushedPage()
                } label: {
                    LabeledContent("Sound effects", value: settings.mutedSounds.isEmpty ? "All on" : "\(SoundFX.catalogue.count - settings.mutedSounds.count) of \(SoundFX.catalogue.count) on")
                }
                Toggle("Key sounds suit the player", isOn: $s.soundsFollowPlayer)
                Toggle("Haptics", isOn: $s.haptics)
            }
            Section {
                PercentSlider(title: "Tape hiss & motor hum", value: $s.hiss)
                PercentSlider(title: "Wow & flutter", value: $s.wowFlutter)
            } header: {
                Text("Tape character")
            } footer: {
                Text("Applied to imported audio files. Songs from the music library are played by iOS itself, so they sound clean.")
            }
            Section {
                Toggle("Keep screen on while playing", isOn: $s.keepAwake)
                Toggle("Pocket mode", isOn: $s.pocketMode)
            } header: {
                Text("Screen and Lock Screen")
            } footer: {
                Text("The song and its controls are always on the Lock Screen and in the Dynamic Island. Pocket mode keeps the phone from locking while a tape plays: after 20 seconds it fades to black, and a tap brings the player back. It uses more battery.")
            }
        }
        .navigationTitle("Playback & sound")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Apple Music, which edition to record, and backups of everything.
    private var music: some View {
        @Bindable var s = settings
        return Form {
            MusicAccessSection()
            Section {
                Picker("Versions", selection: $s.versions) {
                    ForEach(VersionPreference.allCases) { Text($0.name).tag($0) }
                }
            } header: {
                Text("Tapes from Apple Music")
            } footer: {
                Text("When an album or song comes both explicit and clean, search shows the one you prefer. \"Show both\" lists each, marked E or CLEAN.")
            }
            BackupSection()
        }
        .navigationTitle("Music & library")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The version, the privacy policy, and the tip jar.
    private var about: some View {
        Form {
            Section {
                LabeledContent("Version", value: version)
                // App Review asks for the privacy policy inside the app too.
                Link("Privacy policy", destination: URL(string: "https://chariot.ventures/spindle/privacy")!)
            } footer: {
                Text("Apple Music and Apple Podcasts are trademarks of Apple Inc. ChatGPT is a trademark of OpenAI. Spindle isn't affiliated with or endorsed by either. Artwork and recordings belong to their owners.")
            }
            TipJarSection()
        }
        .navigationTitle("About & support")
        .navigationBarTitleDisplayMode(.inline)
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
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(.tint.opacity(0.12)))
                                .frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
                                .foregroundStyle(.tint)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressDim())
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
                Text("Switching a sound on plays it; tap the speaker to hear one even when it's off. The overall level is the \"Mechanical sounds\" slider.")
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
            // Switching one on plays it, so you know which sound it is.
            if on { deck.fx.preview(id) }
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
                Text("Inspired by the cassette players of the time. Spindle isn't made, approved or endorsed by any maker of cassette equipment.")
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
                            .font(room?.body(12, relativeTo: .caption2) ?? .caption2).foregroundStyle(.secondary)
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
            .buttonStyle(PressDim())
            Button { looking = m } label: {
                Image(systemName: "rotate.3d")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: ChromeMetrics.hit, height: ChromeMetrics.hit)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressDim())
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
                    .buttonStyle(PressDim())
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
        case .allowed: "Spindle can make tapes of albums and playlists from your library and Apple Music. The Apple Music songs on a new tape are added to your library, so it can play offline."
        case .notAsked: "Spindle needs access to make tapes of albums and playlists from your library and Apple Music."
        case .denied: "Tapes from your library and Apple Music are off. In Settings, turn on Media & Apple Music for Spindle."
        case .restricted: "Screen Time or a device profile keeps Spindle from your music library."
        case .unavailable: "This copy of Spindle was built without music library access."
        }
    }
}

/// The control column's keys: drag to reorder, switch off the ones you don't use, or put
/// them back as they came (MB: today's set and order stay the default).
struct ControlColumnSettings: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        List {
            Section {
                ForEach(settings.columnOrderShown) { item in
                    HStack(spacing: ChromeSpace.m) {
                        Image(systemName: item.symbol)
                            .frame(width: 28)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                            if let note = item.note {
                                Text(note).font(ChromeType.secondary).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        Toggle(item.name, isOn: Binding(
                            get: { !settings.columnHidden.contains(item) },
                            set: { on in
                                if on { settings.columnHidden.remove(item) } else { settings.columnHidden.insert(item) }
                                settings.save()
                            }))
                            .labelsHidden()
                            .disabled(!item.canHide)
                    }
                    .frame(minHeight: ChromeMetrics.row)
                }
                .onMove { from, to in
                    var order = settings.columnOrderShown
                    order.move(fromOffsets: from, toOffset: to)
                    settings.columnOrder = order
                    settings.save()
                }
            } footer: {
                Text("Drag a key by its handle to move it. Settings and the player's keys always stay. Keys only show where they work: the tapes on the closed Duo, record and the views on the opened Duo, and fast forward and rewind while a tape is in.")
            }
            Section {
                Button("Put them back as they came") {
                    settings.columnOrder = ColumnItem.allCases
                    settings.columnHidden = []
                    settings.save()
                }
                .disabled(settings.columnOrderShown == ColumnItem.allCases && settings.columnHidden.isEmpty)
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Control column")
        .navigationBarTitleDisplayMode(.inline)
    }
}
