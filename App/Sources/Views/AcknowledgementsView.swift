import SwiftUI

/// Where what's in Spindle comes from, and whose it is.
struct AcknowledgementsView: View {
    var body: some View {
        Form {
            Section {
                credit("Apple", "Music and podcast search through Apple's iTunes Search service. Album artwork is from Apple and belongs to its owners. Apple Music is a trademark of Apple Inc.")
            } header: {
                Text("Music information")
            }
            Section {
                credit("Joao_Janz", "Cassette player key snaps, from Freesound (freesound.org). Public domain (CC0).")
                credit("Joseph Sardin", "Cassette door, insert and eject sounds, from BigSoundBank (bigsoundbank.com). Public domain (CC0).")
                credit("Spindle", "The motor, wind, static and other sounds, and the songs on the demo tape, are made for Spindle.")
            } header: {
                Text("Sounds")
            }
            Section {
                credit("Barlow Condensed", "© 2017 The Barlow Project Authors. SIL Open Font License 1.1.")
                credit("Caveat", "© 2014 The Caveat Project Authors. SIL Open Font License 1.1.")
            } header: {
                Text("Fonts")
            } footer: {
                Text("The lettering on the Hi-Fi, Personal, Analog and Studio Take labels. The licences are included in the app.")
            }
            Section {
                Text("The players, tapes and labels in Spindle are its own designs, in the spirit of the cassette era. Spindle isn't affiliated with, or endorsed by, any maker of cassette equipment or tape.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Designs")
            }
        }
        .navigationTitle("Acknowledgements")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func credit(_ who: String, _ what: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(who).font(.body.weight(.semibold))
            Text(what).font(.callout).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
