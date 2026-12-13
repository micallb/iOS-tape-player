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

                Section("Deck") {
                    Picker("Finish", selection: $s.finish) {
                        ForEach(DeckFinish.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Auto reverse", selection: $s.autoReverse) {
                        ForEach(AutoReverseMode.allCases) { Text($0.name).tag($0) }
                    }
                    labeled("Mechanical sounds", value: $s.mechanicalSounds)
                    Toggle("Haptics", isOn: $s.haptics)
                    Toggle("Light follows tilt", isOn: $s.motionLighting)
                    Toggle("Keep screen on while playing", isOn: $s.keepAwake)
                }

                Section {
                    labeled("Tape hiss", value: $s.hiss)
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
    }

    private func labeled(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Slider(value: value, in: 0...1)
        }
    }
}
