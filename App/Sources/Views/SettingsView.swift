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
                } header: {
                    Text("iPhone Duo")
                } footer: {
                    Text("Open, Spindle is a studio deck with your shelf beside it and everything playable right there. Closed, the cover screen becomes a pocket player. \"Fold to play\" starts the tape when you shut the phone, if you like that ritual — it's never required.")
                }

                Section {
                    NavigationLink {
                        PlayerPicker()
                    } label: {
                        HStack(spacing: 12) {
                            PlayerSwatch(model: settings.player).frame(width: 54, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(settings.player.name)
                                Text("\(String(settings.player.year)) · modelled on the \(settings.player.inspiredBy)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Player")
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
                    labeled("Mechanical sounds", value: $s.mechanicalSounds)
                    Toggle("Haptics", isOn: $s.haptics)
                    Toggle("Light follows tilt", isOn: $s.motionLighting)
                    Toggle("Keep screen on while playing", isOn: $s.keepAwake)
                }

                Section {
                    Toggle("Tape on the Lock Screen", isOn: $s.liveActivity)
                    Toggle("Pocket mode", isOn: $s.pocketMode)
                } header: {
                    Text("Lock Screen")
                } footer: {
                    Text("Tape on the Lock Screen shows the cassette, song and side on the Lock Screen and in the Dynamic Island, with working keys (play, skip, turn over). Pocket mode keeps the phone from locking while a tape plays: after 20 seconds it fades to black, and a tap brings the player right back. It uses more battery.")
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

                Section("About") {
                    LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))")
                    Link("Source & updates", destination: URL(string: "https://github.com/micallb/iOS-tape-player")!)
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
        .onChange(of: settings.tapeEQ) { _, _ in deck.applySettings() }
        .onChange(of: settings.mechanicalSounds) { _, _ in deck.applySettings() }
        .onChange(of: settings.haptics) { _, _ in deck.applySettings() }
        .onChange(of: settings.liveActivity) { _, _ in deck.applySettings() }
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

/// Every player you can use, grouped by kind.
struct PlayerPicker: View {
    @Environment(AppSettings.self) var settings

    var body: some View {
        List {
            ForEach(PlayerFamily.allCases, id: \.self) { family in
                Section(family.name) {
                    ForEach(PlayerModel.all.filter { $0.family == family }) { m in
                        Button {
                            withAnimation(.easeInOut(duration: 0.3)) { settings.playerID = m.id }
                            settings.save()
                        } label: {
                            HStack(spacing: 14) {
                                PlayerSwatch(model: m).frame(width: 72, height: 52)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(m.name)  ·  \(String(m.year))").font(.body.weight(.semibold)).foregroundStyle(.primary)
                                    Text("Modelled on the \(m.inspiredBy)").font(.caption).foregroundStyle(.secondary)
                                    Text(features(m)).font(.caption2).foregroundStyle(.tertiary)
                                }
                                Spacer()
                                if settings.playerID == m.id {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                            .padding(.vertical, 4)
                        }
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
        if let plate = Skin.image("face_\(model.id)") {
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
    var preview: UIImage? { Skin.image("icon_\(rawValue.lowercased())") }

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
