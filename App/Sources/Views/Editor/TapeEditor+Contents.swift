import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// The Contents workspace's inspector: the deck's sounds for this tape, the title and
// artist, the songs and sides, the length and the original. Part of TapeEditor.
extension TapeEditor {
    // MARK: Sound

    @ViewBuilder var soundGroup: some View {
        Section {
            if isOpen(.sound) {
                studioNote("Deck sounds for this tape")
                Picker("Deck sounds", selection: Binding(get: { draft.look?.sounds }, set: { draft.studioLook.sounds = $0 })) {
                    Text("Default").tag(SoundCharacter?.none)
                    ForEach(SoundCharacter.allCases) { Text($0.name).tag(SoundCharacter?.some($0)) }
                }
                .pickerStyle(.segmented)
                .studioOnly(!lookAllowed)
            }
        } header: {
            header(.sound, reset: lookAllowed ? resetSoundStep : nil)
        } footer: {
            if isOpen(.sound) {
                Text("How the keys and door sound while this tape is in the deck. Default is as recorded, or suits the player when Key sounds suit the player is on in Settings. You'll hear each as you choose it, and music keeps playing.")
            }
        }
    }

    /// Reset sound, as one named undo step.
    func resetSoundStep() { step("Reset sound") { resetSound() } }

    func resetSound() { draft.studioLook.sounds = nil }

    // MARK: Tape details

    @ViewBuilder var detailsGroup: some View {
        Section {
            if isOpen(.details) {
                Picker("Length", selection: $draft.minutesPerSide) {
                    ForEach(lengthOptions, id: \.self) { m in
                        Text("C\(Int((m * 2).rounded())) · \(Int(m)) min a side").tag(m)
                    }
                }
                Stepper("Side A ends after song \(draft.sideA.count)", value: splitBinding, in: 0...allTracks.count)
                Button("Balance the two sides") { splitBinding.wrappedValue = Tape.balancedSplit(allTracks) }
            }
        } header: {
            header(.details)
        } footer: {
            if isOpen(.details) {
                Text("Side A \(draft.musicLength(.a).mmss) · Side B \(draft.musicLength(.b).mmss). Anything left over at the end of a side is blank tape, just like a real recording.")
            }
        }
        if isOpen(.details) {
            originalSection
            trackSection(.a)
            trackSection(.b)
        }
    }

    @ViewBuilder var originalSection: some View {
        if let o = draft.original {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(o.artist) — \(o.title)").font(.subheadline.weight(.semibold))
                    Text(o.summary).font(.caption).foregroundStyle(.secondary)
                    if o.sideTitles != nil {
                        Text("Songs follow the original side A / side B order.").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Button("Forget the original", role: .destructive) {
                    draft.original = nil
                    if draft.label == .photo { draft.label = .original }
                }
            } header: {
                Text("Original release")
            }
        }
    }
}
