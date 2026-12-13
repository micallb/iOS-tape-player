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
                    NavigationLink {
                        GeminiSettings()
                    } label: {
                        LabeledContent("Imagined originals", value: Gemini.apiKey == nil ? "ChatGPT" : "ChatGPT · Gemini")
                    }
                } footer: {
                    Text("When no real cassette edition can be found, Spindle can have the original that would have been designed: J-card, inside spread, label and notes. Free through your own ChatGPT (copy a prompt, bring back the pictures), or automatic with a Gemini API key. Start it from a tape's menu: Imagine the original.")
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


/// The Gemini key and options for imagined originals.
struct GeminiSettings: View {
    @State private var key = Gemini.apiKey ?? ""
    @AppStorage("imagineInsert") private var insert = false
    @AppStorage("imagineAuto") private var auto = false
    @AppStorage("geminiTextModel") private var textModel = ""
    @AppStorage("geminiImageModel") private var imageModel = ""
    @State private var found: String?
    @State private var checking = false

    var body: some View {
        Form {
            Section {
                SecureField("Gemini API key", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: key) { _, v in Keychain.set(Gemini.keyAccount, v.trimmingCharacters(in: .whitespacesAndNewlines)) }
                Link("Get a key at Google AI Studio", destination: URL(string: "https://aistudio.google.com/apikey")!)
                Button {
                    Task { await check() }
                } label: {
                    if checking { ProgressView() } else { Text("Check key and models") }
                }
                .disabled(key.isEmpty || checking)
                if let found { Text(found).font(.footnote).foregroundStyle(.secondary) }
            } header: {
                Text("Key")
            } footer: {
                Text("Kept in this phone's Keychain. The album's title, songs and artwork are sent to Google to make the pictures.")
            }
            Section {
                Toggle("Add an insert (4th picture)", isOn: $insert)
                Toggle("Imagine automatically for new album tapes", isOn: $auto)
            } footer: {
                Text("Each tape takes one short text request and \(insert ? 4 : 3) pictures. Google charges for image generation per picture (a few cents each, depending on the model; see your AI Studio billing). The text part normally fits in the free tier. \"Automatically\" only runs when no real cassette edition is found.")
            }
            Section {
                TextField("Text model (automatic)", text: $textModel)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Image model (automatic)", text: $imageModel)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            } header: {
                Text("Models")
            } footer: {
                Text("Leave empty to use the newest fast text model and the newest non-Pro image model your key can use.")
            }
        }
        .navigationTitle("Imagined originals")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func check() async {
        checking = true
        defer { checking = false }
        do {
            let m = try await Gemini.models()
            found = "Text: \(m.text)\nImages: \(m.image)"
        } catch {
            found = error.localizedDescription
        }
    }
}
