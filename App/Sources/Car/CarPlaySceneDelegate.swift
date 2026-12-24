import CarPlay
import Observation
import UIKit

/// The one library and deck, for the car's screen: iOS makes that apart from the
/// phone's window, and can start Spindle for the car with no window at all.
enum SpindleCore {
    static var library: TapeLibrary?
    static var deck: DeckController?
}

/// Spindle in the car: the tapes, the radio, and Now Playing with the chosen player.
/// Apple draws the screens; an app fills in its lists. Only runs in a build signed with
/// Apple's CarPlay audio entitlement (carplay.yml, docs/CARPLAY.md).
@MainActor
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate, CPNowPlayingTemplateObserver {
    private var interface: CPInterfaceController?
    private let tapes = CPListTemplate(title: "Tapes", sections: [])
    private let radio = CPListTemplate(title: "Radio", sections: [])
    private var tapeItems: [(id: UUID, item: CPListItem)] = []
    private var stationItems: [(id: UUID, item: CPListItem)] = []
    private var pictures: [String: UIImage] = [:]
    private var drawing: Task<Void, Never>?
    private var tapesShown = ""
    private var stationsShown: [RadioStation]?
    private var buttonsForTape: Bool?

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController) {
        interface = interfaceController
        guard let library = SpindleCore.library, let deck = SpindleCore.deck else { return }
        Availability.shared.start(library)
        deck.restore()
        deck.carConnected = true

        tapes.tabTitle = "Tapes"
        tapes.tabImage = UIImage(systemName: "recordingtape")
        tapes.emptyViewTitleVariants = ["No tapes yet"]
        tapes.emptyViewSubtitleVariants = ["Record one in Spindle on your iPhone."]
        radio.tabTitle = "Radio"
        radio.tabImage = UIImage(systemName: "radio")
        radio.emptyViewTitleVariants = ["No stations yet"]
        radio.emptyViewSubtitleVariants = ["Add them in Spindle on your iPhone."]

        CPNowPlayingTemplate.shared.add(self)
        CPNowPlayingTemplate.shared.upNextTitle = "Songs"
        tapesShown = ""
        stationsShown = nil
        buttonsForTape = nil
        refresh()
        watch()
        interfaceController.setRootTemplate(CPTabBarTemplate(templates: [tapes, radio]), animated: false, completion: nil)
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        CPNowPlayingTemplate.shared.remove(self)
        drawing?.cancel()
        interface = nil
        SpindleCore.deck?.carConnected = false
    }

    // MARK: keeping up with the phone

    private func watch() {
        guard interface != nil, let library = SpindleCore.library, let deck = SpindleCore.deck else { return }
        withObservationTracking {
            _ = library.tapes
            _ = deck.tape
            _ = deck.transport
            _ = deck.isPaused
            _ = deck.radio.stations
            _ = deck.radio.isOn
            _ = deck.radio.isHeld
            _ = deck.radio.tuned
            _ = Availability.shared.online
            _ = Availability.shared.tapes
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refresh()
                self?.watch()
            }
        }
    }

    private func refresh() {
        guard interface != nil, let library = SpindleCore.library, let deck = SpindleCore.deck else { return }
        // The library is saved every few seconds as a tape winds: only rebuild the list
        // (which would jump about under the driver's finger) when what it shows changes.
        let shown = library.tapes.map { "\($0.id)|\($0.lookKey)|\($0.contentsName)" }.joined(separator: "\n")
        if shown != tapesShown {
            tapesShown = shown
            buildTapes(library)
        }
        if stationsShown != deck.radio.stations {
            stationsShown = deck.radio.stations
            buildStations(deck.radio.stations)
        }
        for (id, item) in tapeItems {
            item.isPlaying = !deck.radio.isOn && deck.isRunning && deck.tape?.id == id
            item.isEnabled = library.tape(id).map { !Availability.shared.isUnavailable($0) } ?? false
        }
        for (id, item) in stationItems { item.isPlaying = deck.radio.isOn && !deck.radio.isHeld && deck.radio.tuned?.id == id }

        let forTape = !deck.radio.isOn && deck.hasTape
        if forTape != buttonsForTape {
            buttonsForTape = forTape
            CPNowPlayingTemplate.shared.isUpNextButtonEnabled = forTape
            CPNowPlayingTemplate.shared.updateNowPlayingButtons(forTape ? deckButtons() : [])
        }
    }

    // MARK: tapes

    private func buildTapes(_ library: TapeLibrary) {
        // A car can cap how long a list is: then the tapes played last.
        var list = library.tapes
        let most = CPListTemplate.maximumItemCount
        if list.count > most {
            list = Array(list.sorted { ($0.lastPlayed ?? $0.created) > ($1.lastPlayed ?? $1.created) }.prefix(most))
        }
        tapeItems = list.map { t in
            let words = [t.artist, t.contentsName].filter { !$0.isEmpty }.joined(separator: " · ")
            let item = CPListItem(text: t.title, detailText: words, image: pictures[t.lookKey])
            let id = t.id
            item.handler = { [weak self] _, done in
                self?.play(id)
                done()
            }
            return (id, item)
        }
        tapes.updateSections([CPListSection(items: tapeItems.map { $0.item })])
        drawPictures(list, library: library)
    }

    /// The cassettes, drawn one at a time so the list is there at once.
    private func drawPictures(_ list: [Tape], library: TapeLibrary) {
        drawing?.cancel()
        let items = Dictionary(tapeItems.map { ($0.id, $0.item) }, uniquingKeysWith: { a, _ in a })
        drawing = Task { @MainActor [weak self] in
            for t in list {
                guard let self, !Task.isCancelled else { return }
                if self.pictures[t.lookKey] != nil { continue }
                if let img = Self.rowPicture(t, library: library) {
                    self.pictures[t.lookKey] = img
                    items[t.id]?.setImage(img)
                }
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
        }
    }

    private static func rowPicture(_ t: Tape, library: TapeLibrary) -> UIImage? {
        guard let cassette = PlayerPicture.cassette(t, side: .a, library: library) else { return nil }
        let most = CPListItem.maximumImageSize
        let size = CGSize(width: max(44, most.width), height: max(44, most.height))
        let k = min(size.width / cassette.size.width, size.height / cassette.size.height)
        let w = cassette.size.width * k, h = cassette.size.height * k
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            cassette.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
    }

    private func play(_ id: UUID) {
        guard let deck = SpindleCore.deck, let t = SpindleCore.library?.tape(id) else { return }
        // The tape already playing: just show it.
        if deck.radio.isOn || deck.tape?.id != id || !deck.isRunning { deck.playPicked(t) }
        showNowPlaying()
    }

    // MARK: radio

    private func buildStations(_ stations: [RadioStation]) {
        stationItems = stations.prefix(CPListTemplate.maximumItemCount).map { s in
            let item = CPListItem(text: s.name, detailText: String(format: "FM %.1f", s.frequency))
            item.handler = { [weak self] _, done in
                SpindleCore.deck?.radio.jump(to: s)
                self?.showNowPlaying()
                done()
            }
            return (s.id, item)
        }
        radio.updateSections([CPListSection(items: stationItems.map { $0.item })])
    }

    // MARK: now playing

    private func showNowPlaying() {
        guard let interface else { return }
        let now = CPNowPlayingTemplate.shared
        if interface.topTemplate === now { return }
        if interface.templates.contains(where: { $0 === now }) {
            interface.pop(to: now, animated: true, completion: nil)
        } else {
            interface.pushTemplate(now, animated: true, completion: nil)
        }
    }

    private func deckButtons() -> [CPNowPlayingButton] {
        var buttons: [CPNowPlayingButton] = []
        if let turn = UIImage(systemName: "arrow.triangle.2.circlepath") {
            buttons.append(CPNowPlayingImageButton(image: turn) { _ in SpindleCore.deck?.flip() })
        }
        if let eject = UIImage(systemName: "eject.fill") {
            buttons.append(CPNowPlayingImageButton(image: eject) { [weak self] _ in
                SpindleCore.deck?.unload()
                self?.interface?.popToRootTemplate(animated: true, completion: nil)
            })
        }
        return buttons
    }

    /// The Songs button: both sides of the tape in the deck.
    func nowPlayingTemplateUpNextButtonTapped(_ nowPlayingTemplate: CPNowPlayingTemplate) {
        guard let deck = SpindleCore.deck, let t = deck.tape else { return }
        var room = CPListTemplate.maximumItemCount
        let sections: [CPListSection] = [Side.a, Side.b].compactMap { (side: Side) -> CPListSection? in
            let songs = t.tracks(side).prefix(max(0, room))
            room -= songs.count
            guard !songs.isEmpty else { return nil }
            let items: [CPListItem] = songs.enumerated().map { i, song in
                let item = CPListItem(text: song.title, detailText: song.artist)
                item.isPlaying = deck.playingSide == side && deck.currentTrack == i
                item.handler = { [weak self] _, done in
                    // Still the same tape? The phone may have changed it meanwhile.
                    if deck.tape?.id == t.id { deck.select(side: side, track: i) }
                    self?.interface?.popTemplate(animated: true, completion: nil)
                    done()
                }
                return item
            }
            return CPListSection(items: items, header: "Side \(side.letter)", sectionIndexTitle: nil)
        }
        interface?.pushTemplate(CPListTemplate(title: t.title, sections: sections), animated: true, completion: nil)
    }

    func nowPlayingTemplateAlbumArtistButtonTapped(_ nowPlayingTemplate: CPNowPlayingTemplate) {}
}
