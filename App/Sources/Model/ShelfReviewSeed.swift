#if DEBUG
import Foundation

/// TEMPORARY portrait-shelf review harness (removed before review). Debug builds only, and
/// only with `-shelfReview YES`: the collection is swapped, on every launch, for
/// `-shelfCount` made-up tapes and `-shelfPodcasts` made-up episodes (fixed ids, so a
/// relaunch finds the same tapes), all playing the demo songs.
enum ShelfReviewSeed {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "shelfReview") }

    private static let titles = [
        "Night Drive", "Summer '86", "Kitchen Radio", "Analog Hearts", "Road Trip", "Late Bloomers",
        "Paper Moons", "Slow Signal", "Harbour Lights", "Basement Tapes", "Morning Static", "Blue Hour",
        "Long Way Round", "Tin Roof Rain", "Back Seat", "Soft Focus", "Low Tide", "Porch Light",
        "Second Hand", "Quiet Storm", "Neon Rain", "Polaroid Days", "Driftwood", "Last Call",
    ]
    private static let artists = ["Neon Harbor", "Velvet Static", "Fern & Fable", "Side Quests", "Sunday Mornings", "The Reels"]
    private static let labels: [LabelStyle] = [.hifi, .personal, .analog, .studioTake, .classic, .kraft, .stripes, .minimal]
    private static let shells: [ShellStyle] = [.cobalt, .clear, .amber, .frostedBlue, .smoke, .white, .red, .black, .mint]

    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

    static func install(into library: TapeLibrary) {
        guard isOn else { return }
        let d = UserDefaults.standard
        // Each run starts on the Tapes tab, and on the first tape unless kept on purpose.
        d.removeObject(forKey: "tapeShelf")
        if d.bool(forKey: "shelfClearFocus") { d.removeObject(forKey: "catalogFocus") }
        var files = d.stringArray(forKey: "shelfReviewFiles") ?? []
        if files.isEmpty {
            files = library.tapes.flatMap(\.allTracks).compactMap(\.fileName) + library.looseTracks.compactMap(\.fileName)
            d.set(files, forKey: "shelfReviewFiles")
        }
        let count = d.integer(forKey: "shelfCount"), pods = d.integer(forKey: "shelfPodcasts")
        var n = 0
        func track(_ i: Int) -> TrackRef {
            defer { n += 1 }
            return TrackRef(title: "Song \(i + 1)", artist: "Test Band", duration: 200 + Double(i * 7),
                            fileName: files.isEmpty ? nil : files[n % files.count])
        }
        var out: [Tape] = []
        let now = Date()
        for i in 0..<count {
            let streamed = i % 7 == 3
            let a = (0..<4).map { k -> TrackRef in
                streamed ? TrackRef(title: "Song \(k + 1)", artist: "Test Band", duration: 210, storeID: "90000\(i)\(k)") : track(k)
            }
            let b = (0..<3).map { k -> TrackRef in
                streamed ? TrackRef(title: "Song \(k + 5)", artist: "Test Band", duration: 210, storeID: "91000\(i)\(k)") : track(k + 4)
            }
            var t = Tape(title: titles[i % titles.count] + (i >= titles.count ? " \(i / titles.count + 1)" : ""),
                         artist: artists[i % artists.count], source: streamed ? .musicLibrary : .files,
                         sideA: a, sideB: b, minutesPerSide: [30, 45, 23][i % 3],
                         shell: shells[i % shells.count], label: labels[i % labels.count], tapeType: .metal,
                         ink: [.precisionPrint, .ballpoint, .typewriter, .feltTip][i % 4])
            t.id = id(i + 1)
            t.created = now.addingTimeInterval(-Double(i) * 86_400)
            t.originalChecked = true
            out.append(t)
        }
        for j in 0..<pods {
            var t = Tape(title: "Episode \(j + 1): Field Notes", artist: "The Listening Post", source: .files,
                         sideA: [track(j)], sideB: [], minutesPerSide: 30, shell: .white, label: .minimal, tapeType: .metal,
                         ink: .typewriter)
            t.id = id(1000 + j)
            t.podcast = PodcastInfo(show: "The Listening Post", feedURL: "https://example.com/feed.xml", episodeID: "ep\(j)")
            t.originalChecked = true
            out.append(t)
        }
        library.replaceAll(out)
    }
}
#endif
