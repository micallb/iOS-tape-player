import AVFoundation
import MediaPlayer
import StoreKit
import UIKit

/// A station on the dial: one of Apple Music's live stations, or any internet radio
/// stream by its address.
struct RadioStation: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case appleMusic, stream }
    var id = UUID()
    var name: String
    var kind: Kind
    /// The Apple Music station ID (ra.…), or the stream's web address.
    var address: String
    /// Where it sits on the dial, in MHz.
    var frequency: Double
    var slogan: String = ""

    /// Short call letters for a printed dial: "AM1", "HITS", "KEXP"…
    var callSign: String {
        if kind == .appleMusic {
            let tail = name.replacingOccurrences(of: "Apple Music ", with: "").replacingOccurrences(of: "Apple Música ", with: "")
            return tail == "1" ? "AM1" : tail.uppercased()
        }
        let words = name.split(separator: " ").filter { !$0.isEmpty }
        if words.count == 1 { return String(words[0].prefix(6)).uppercased() }
        return String(words.prefix(4).compactMap { $0.first }).uppercased()
    }
}

/// Apple Music's six live radio stations.
enum AppleMusicRadio {
    struct Live: Identifiable {
        /// The slug in the station's web address.
        let id: String
        let name: String
        let slogan: String
        /// The keyword that singles its address out on the radio page.
        let key: String
        let knownID: String?
    }

    static let live: [Live] = [
        Live(id: "apple-music-1", name: "Apple Music 1", slogan: "The new music that matters, hosted live", key: "music-1", knownID: "ra.978194965"),
        Live(id: "apple-music-hits", name: "Apple Music Hits", slogan: "The biggest songs of the '80s, '90s and 2000s", key: "hits", knownID: "ra.1498155548"),
        Live(id: "apple-music-country", name: "Apple Music Country", slogan: "Every lane of country music", key: "country", knownID: "ra.1498157166"),
        Live(id: "apple-musica-uno", name: "Apple Música Uno", slogan: "Latin music, in Spanish and English", key: "uno", knownID: nil),
        Live(id: "apple-music-club", name: "Apple Music Club", slogan: "Dance and electronic, mixed live", key: "club", knownID: nil),
        Live(id: "apple-music-chill", name: "Apple Music Chill", slogan: "Calm, all day and all night", key: "chill", knownID: nil),
    ]

    private static var resolved: [String: String] = [:]

    /// The stations' IDs as Apple Music's radio page gives them today.
    static func resolveIDs() async -> [String: String] {
        if !resolved.isEmpty { return resolved }
        var out: [String: String] = [:]
        for page in ["https://music.apple.com/us/radio", "https://music.apple.com/us/browse"] {
            guard let url = URL(string: page) else { continue }
            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
            guard let reply = try? await URLSession.shared.data(for: req),
                  let html = String(data: reply.0, encoding: .utf8),
                  let re = try? NSRegularExpression(pattern: #"station/([^/"\\\s]+)/(ra\.\d+)"#) else { continue }
            let ns = html as NSString
            for m in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                let slug = (ns.substring(with: m.range(at: 1)).removingPercentEncoding ?? "")
                    .folding(options: .diacriticInsensitive, locale: nil).lowercased()
                let id = ns.substring(with: m.range(at: 2))
                guard slug.hasPrefix("apple-music") else { continue }
                for s in live where out[s.id] == nil && slug.hasSuffix(s.key) { out[s.id] = id }
            }
            if out.count == live.count { break }
        }
        if !out.isEmpty { resolved = out }
        return out
    }

    /// The station ID in an Apple Music link (Share › Copy Link in the Music app).
    static func stationID(in text: String) -> String? {
        guard let r = text.range(of: #"ra\.\d+"#, options: .regularExpression) else { return nil }
        return String(text[r])
    }

    static func link(_ id: String) -> URL? { URL(string: "https://music.apple.com/station/\(id)") }

    // MARK: live streams

    /// Apple's own live audio for a station (its HLS stream on Apple's servers), so it
    /// plays like any internet station: Apple's player for other apps takes catalogue
    /// songs but not live radio.
    @MainActor
    static func liveStream(for station: RadioStation) async -> URL? {
        if let u = liveCache[station.address] { return u }
        var candidates = known[station.address] ?? []
        candidates += await directory(station.name)
        for c in candidates where await isLive(c) {
            liveCache[station.address] = c
            return c
        }
        return nil
    }

    @MainActor private static var liveCache: [String: URL] = [:]

    /// Where Apple has long served Apple Music 1 (Beats 1 as was).
    private static let known: [String: [URL]] = [
        "ra.978194965": [URL(string: "https://itsliveradio.apple.com/streams/hub02/session02/256k/prog.m3u8")!,
                         URL(string: "https://itsliveradio.apple.com/streams/hub02/session02/64k/prog.m3u8")!],
    ]

    /// The public radio directory (radio-browser.info): stations named like this one whose
    /// stream is Apple's own.
    private static func directory(_ name: String) async -> [URL] {
        for host in ["de1", "nl1", "at1"] {
            var c = URLComponents(string: "https://\(host).api.radio-browser.info/json/stations/search")
            c?.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "limit", value: "20"),
                             URLQueryItem(name: "hidebroken", value: "true")]
            guard let url = c?.url else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("Spindle/1.0", forHTTPHeaderField: "User-Agent")
            guard let reply = try? await URLSession.shared.data(for: req),
                  let list = try? JSONSerialization.jsonObject(with: reply.0) as? [[String: Any]] else { continue }
            return list.compactMap { item -> URL? in
                guard let s = (item["url_resolved"] as? String) ?? (item["url"] as? String),
                      let u = URL(string: s), u.host?.hasSuffix("apple.com") == true else { return nil }
                return u
            }
        }
        return []
    }

    /// A live HLS playlist that answers.
    private static func isLive(_ url: URL) async -> Bool {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        guard let reply = try? await URLSession.shared.data(for: req),
              (reply.1 as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: reply.0.prefix(64), encoding: .utf8) else { return false }
        return text.hasPrefix("#EXTM3U")
    }
}

/// What a station says is on: the song (artist and title) or the show.
struct OnAir: Equatable, Identifiable {
    var id = UUID()
    var title: String
    var artist: String?
    var artwork: UIImage?
    /// The song's page in Apple Music, once it's been found there.
    var link: URL?
    var at = Date()

    /// One line, the way a radio's text display runs it.
    var line: String { artist.map { "\($0) — \(title)" } ?? title }

    /// "Artist - Title" as Icecast and Shoutcast send it.
    init?(raw: String, station: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Some servers wrap it in quotes or send StreamTitle='…';
        if let r = text.range(of: #"StreamTitle='(.*?)';"#, options: .regularExpression) {
            text = String(text[r]).replacingOccurrences(of: "StreamTitle='", with: "").replacingOccurrences(of: "';", with: "")
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"' ").union(.whitespacesAndNewlines))
        let junk = ["", "-", "unknown", "untitled", "n/a", "live", "on air", station.lowercased()]
        guard !junk.contains(text.lowercased()) else { return nil }
        if let dash = text.range(of: " - ") {
            let a = text[..<dash.lowerBound].trimmingCharacters(in: .whitespaces)
            let t = text[dash.upperBound...].trimmingCharacters(in: .whitespaces)
            if !a.isEmpty && !t.isEmpty {
                artist = a
                title = t
                return
            }
        }
        title = text
        artist = nil
    }

    init(title: String, artist: String?, artwork: UIImage?) {
        self.title = title
        self.artist = artist
        self.artwork = artwork
    }

    static func == (a: OnAir, b: OnAir) -> Bool { a.title == b.title && a.artist == b.artist && a.artwork === b.artwork && a.link == b.link }
}

/// The radio in every player: a band of stations on a dial, static between them.
/// Turning the dial fades the static against the station as it comes into tune, the
/// way a real tuner's capture does.
@Observable
final class RadioTuner {
    static let band: ClosedRange<Double> = 87.5...108.0

    private(set) var stations: [RadioStation] = []
    private(set) var isOn = false
    private(set) var frequency: Double = 98.1
    /// How well the nearest station is coming in (0...1).
    private(set) var signal: Double = 0
    /// The station the dial is on, once it is coming in at all.
    private(set) var tuned: RadioStation?
    /// The song or show the station says is on (streams that send titles, Apple Music).
    private(set) var onAir: OnAir?
    /// What it played before, newest first, since you tuned in.
    private(set) var earlier: [OnAir] = []
    var nowPlaying: String? { onAir?.line }
    /// A word on trouble tuning in.
    private(set) var problem: String?
    private(set) var buffering = false

    /// Called as the radio comes on, so the tape can stop.
    @ObservationIgnored var onTurnOn: (() -> Void)?
    @ObservationIgnored var fx: SoundFX?
    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var playerStation: UUID?
    @ObservationIgnored private var metadata: MetadataTap?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var musicStation: UUID?
    @ObservationIgnored private var musicStarted = false
    /// Whichever player took the Apple Music station (Spindle's own, or the Music app's).
    @ObservationIgnored private var musicPlayer: MPMusicPlayerController?
    @ObservationIgnored private var musicObserver: NSObjectProtocol?
    @ObservationIgnored private var request = 0
    @ObservationIgnored private var titlesSeen = false
    /// Apple Music stations whose live stream couldn't be found or played: they go
    /// through Apple's player instead.
    @ObservationIgnored private var noLiveStream: Set<UUID> = []

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "radioStations"),
           let list = try? JSONDecoder().decode([RadioStation].self, from: data) {
            stations = list
        }
        if d.object(forKey: "radioFrequency") != nil {
            frequency = min(Self.band.upperBound, max(Self.band.lowerBound, d.double(forKey: "radioFrequency")))
        }
    }

    // MARK: stations

    private func saveStations() {
        if let data = try? JSONEncoder().encode(stations) {
            UserDefaults.standard.set(data, forKey: "radioStations")
        }
    }

    /// A free spot on the dial, as far as possible from the stations already on it.
    func freeFrequency() -> Double {
        var best = 98.1, bestGap = -1.0
        var f = 88.1
        while f <= 107.9 {
            let gap = stations.map { abs($0.frequency - f) }.min() ?? -abs(f - 98.1)
            if gap > bestGap + 0.001 { best = f; bestGap = gap }
            f += 0.2
        }
        return (best * 10).rounded() / 10
    }

    @discardableResult
    func add(_ station: RadioStation) -> RadioStation {
        var s = station
        if stations.contains(where: { abs($0.frequency - s.frequency) < 0.6 }) { s.frequency = freeFrequency() }
        stations.append(s)
        stations.sort { $0.frequency < $1.frequency }
        saveStations()
        refresh()
        return s
    }

    func remove(_ id: UUID) {
        stations.removeAll { $0.id == id }
        saveStations()
        refresh()
    }

    func update(_ station: RadioStation) {
        guard let i = stations.firstIndex(where: { $0.id == station.id }) else { return }
        stations[i] = station
        stations.sort { $0.frequency < $1.frequency }
        saveStations()
        refresh()
    }

    // MARK: power and tuning

    func turnOn() {
        guard !isOn else { return }
        isOn = true
        onTurnOn?()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        refresh()
    }

    func turnOff() {
        guard isOn else { return }
        isOn = false
        stopStream()
        stopMusic()
        fx?.setStatic(0)
        tuned = nil
        onAir = nil
        earlier = []
        problem = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func toggle() { isOn ? turnOff() : turnOn() }

    /// Turning the dial. A station holds the pointer a little either side of it (a
    /// detent), so it's easy to land on and takes a deliberate push to leave.
    func tune(to f: Double) {
        let raw = min(Self.band.upperBound, max(Self.band.lowerBound, f))
        if let s = nearest(to: raw), abs(s.frequency - raw) <= 0.22 {
            frequency = s.frequency
        } else {
            frequency = raw
        }
        refresh()
    }

    /// Let go of the dial: a station within a couple of ticks pulls the pointer onto it
    /// (further still when nothing else is near), else it rests on the nearest tenth.
    func settle() {
        if let s = nearest(), abs(s.frequency - frequency) <= reach(of: s) {
            frequency = s.frequency
        } else {
            frequency = (frequency * 10).rounded() / 10
        }
        UserDefaults.standard.set(frequency, forKey: "radioFrequency")
        refresh()
    }

    /// Straight to a station, as a preset button would.
    func jump(to station: RadioStation) {
        frequency = station.frequency
        UserDefaults.standard.set(frequency, forKey: "radioFrequency")
        if !isOn { turnOn() } else { refresh() }
    }

    func nearest() -> RadioStation? { nearest(to: frequency) }

    private func nearest(to f: Double) -> RadioStation? {
        stations.min { abs($0.frequency - f) < abs($1.frequency - f) }
    }

    /// How far a station pulls the pointer when the dial is let go.
    private func reach(of s: RadioStation) -> Double {
        let neighbour = stations.filter { $0.id != s.id }.map { abs($0.frequency - s.frequency) }.min() ?? 99
        return neighbour > 2 ? 0.7 : min(0.45, neighbour / 2 - 0.05)
    }

    /// Re-read the dial: how strong the nearest station is, what to play and how loud.
    private func refresh() {
        guard isOn else { return }
        let near = nearest()
        let d = near.map { abs($0.frequency - frequency) } ?? 10
        // Capture is sharp: full a whisker either side, gone by about 0.35 MHz.
        let s = exp(-pow(d / 0.17, 2))
        signal = s
        let station = s > 0.08 ? near : nil
        if station?.id != tuned?.id {
            tuned = station
            onAir = nil
            earlier = []
            problem = nil
        }
        // Between stations there's only static; as one comes in it gives way.
        let carrier = (buffering || problem != nil) ? 0 : s
        fx?.setStatic(Float(0.15 + 0.85 * pow(1 - carrier, 1.4)) * (station == nil ? 1 : 0.9))

        guard let station else {
            stopStream()
            stopMusic()
            return
        }
        // Apple Music stations play from their live stream when it can be found.
        let path: RadioStation.Kind = station.kind == .appleMusic && !noLiveStream.contains(station.id) ? .stream : station.kind
        switch path {
        case .stream:
            stopMusic()
            if playerStation != station.id { startStream(station) }
            player?.volume = Float(pow(s, 0.8))
        case .appleMusic:
            stopStream()
            // The system player has no volume of its own: it comes on once the station is in.
            if s > 0.5 {
                if musicStation != station.id { startMusic(station) }
            } else if s < 0.25 {
                stopMusic()
            }
        }
        updateNowPlaying()
    }

    // MARK: streams

    private func startStream(_ station: RadioStation) {
        stopStream()
        playerStation = station.id
        buffering = true
        request += 1
        let token = request
        Task { @MainActor [weak self] in
            let url = station.kind == .appleMusic
                ? await AppleMusicRadio.liveStream(for: station)
                : await Self.resolveStream(station.address)
            guard let self, self.request == token, self.playerStation == station.id else { return }
            if url == nil, station.kind == .appleMusic {
                self.liveFailed(station)
                return
            }
            guard let url else {
                self.buffering = false
                self.problem = "That address isn't a stream"
                self.refresh()
                return
            }
            let item = AVPlayerItem(url: url)
            self.titlesSeen = false
            let tap = MetadataTap { [weak self] title in
                guard let self, self.playerStation == station.id else { return }
                self.titlesSeen = true
                self.heard(title, on: station)
            }
            let output = AVPlayerItemMetadataOutput(identifiers: nil)
            output.setDelegate(tap, queue: .main)
            item.add(output)
            self.metadata = tap
            let p = AVPlayer(playerItem: item)
            p.automaticallyWaitsToMinimizeStalling = true
            p.volume = Float(self.signal)
            self.statusObservation = p.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
                DispatchQueue.main.async {
                    guard let self, self.player === p else { return }
                    let wasBuffering = self.buffering
                    self.buffering = p.timeControlStatus != .playing
                    if let e = p.currentItem?.error {
                        if station.kind == .appleMusic { self.liveFailed(station); return }
                        self.problem = "No signal (\(e.localizedDescription))"
                    }
                    if wasBuffering != self.buffering { self.refresh() }
                }
            }
            self.player = p
            p.play()
            if station.kind == .appleMusic {
                // Not coming in after a while: try Apple's player instead.
                DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                    guard let self, self.request == token, self.playerStation == station.id, self.buffering else { return }
                    self.liveFailed(station)
                }
            } else {
                self.askServer(url, station: station, token: token)
            }
        }
    }

    private func liveFailed(_ station: RadioStation) {
        noLiveStream.insert(station.id)
        stopStream()
        refresh()
    }

    /// A new title from the station: it goes up on the display, what was on goes on the
    /// list of what it played, and its record sleeve is looked for.
    private func heard(_ raw: String, on station: RadioStation) {
        guard let now = OnAir(raw: raw, station: station.name) else { return }
        if let on = onAir, on.title == now.title, on.artist == now.artist { return }
        setOnAir(now, station: station)
    }

    private func setOnAir(_ now: OnAir, station: RadioStation) {
        if let on = onAir {
            earlier.insert(on, at: 0)
            if earlier.count > 15 { earlier.removeLast() }
        }
        onAir = now
        updateNowPlaying()
        let id = now.id
        Task { @MainActor [weak self] in
            guard let found = await Self.sleeve(for: now) else { return }
            guard let self, self.onAir?.id == id else { return }
            if self.onAir?.artwork == nil { self.onAir?.artwork = found.artwork }
            self.onAir?.link = found.link
            self.updateNowPlaying()
        }
    }

    /// The song in Apple's catalogue: its artwork and its page.
    private static func sleeve(for song: OnAir) async -> (artwork: UIImage?, link: URL?)? {
        let term = [song.artist, song.title].compactMap { $0 }.joined(separator: " ")
        var c = URLComponents(string: "https://itunes.apple.com/search")
        c?.queryItems = [URLQueryItem(name: "term", value: term), URLQueryItem(name: "media", value: "music"),
                         URLQueryItem(name: "entity", value: "song"), URLQueryItem(name: "limit", value: "1")]
        guard song.artist != nil, let url = c?.url,
              let reply = try? await URLSession.shared.data(from: url),
              let obj = try? JSONSerialization.jsonObject(with: reply.0) as? [String: Any],
              let first = (obj["results"] as? [[String: Any]])?.first else { return nil }
        let link = (first["trackViewUrl"] as? String).flatMap(URL.init(string:))
        var art: UIImage?
        if let small = first["artworkUrl100"] as? String,
           let big = URL(string: small.replacingOccurrences(of: "100x100", with: "600x600")),
           let img = try? await URLSession.shared.data(from: big) {
            art = UIImage(data: img.0)
        }
        return (art, link)
    }

    /// Streams that don't send titles in the stream itself often say what's on to anyone
    /// who asks the server (Icecast's status page, Shoutcast's current song).
    private func askServer(_ url: URL, station: RadioStation, token: Int) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            while let self, self.request == token, self.playerStation == station.id, !self.titlesSeen {
                if let title = await Self.serverTitle(for: url) {
                    guard self.request == token, !self.titlesSeen else { return }
                    self.heard(title, on: station)
                }
                try? await Task.sleep(nanoseconds: 20_000_000_000)
            }
        }
    }

    static func serverTitle(for stream: URL) async -> String? {
        guard var c = URLComponents(url: stream, resolvingAgainstBaseURL: false) else { return nil }
        let mount = c.path
        c.query = nil
        func fetch(_ u: URL?) async -> Data? {
            guard let u else { return nil }
            var req = URLRequest(url: u)
            req.timeoutInterval = 8
            guard let reply = try? await URLSession.shared.data(for: req),
                  (reply.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return reply.0
        }
        // Icecast.
        c.path = "/status-json.xsl"
        if let data = await fetch(c.url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let stats = obj["icestats"] as? [String: Any] {
            var sources: [[String: Any]] = []
            if let a = stats["source"] as? [[String: Any]] { sources = a }
            else if let o = stats["source"] as? [String: Any] { sources = [o] }
            let mine = sources.first { ($0["listenurl"] as? String).flatMap(URL.init(string:))?.path == mount }
                ?? (sources.count == 1 ? sources.first : nil)
            if let m = mine {
                let title = m["title"].map { "\($0)" } ?? ""
                let artist = m["artist"].map { "\($0)" } ?? ""
                if !title.isEmpty { return artist.isEmpty ? title : "\(artist) - \(title)" }
            }
        }
        // Shoutcast 2, then 1.
        c.path = "/currentsong"
        c.queryItems = [URLQueryItem(name: "sid", value: "1")]
        if let data = await fetch(c.url), let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !text.isEmpty, !text.contains("<"), text.count < 300 {
            return text
        }
        c.queryItems = nil
        c.path = "/7.html"
        if let data = await fetch(c.url), let html = String(data: data, encoding: .utf8) {
            let body = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            let parts = body.components(separatedBy: ",")
            if parts.count >= 7 {
                let title = parts[6...].joined(separator: ",").trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty { return title }
            }
        }
        return nil
    }

    private func stopStream() {
        guard player != nil || playerStation != nil else { return }
        request += 1
        statusObservation = nil
        player?.pause()
        player = nil
        metadata = nil
        playerStation = nil
        buffering = false
    }

    /// The playable address in a station link: playlists (.pls, .m3u) give it inside.
    static func resolveStream(_ text: String) async -> URL? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.contains("://") { trimmed = "https://" + trimmed }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return nil }
        let ext = url.pathExtension.lowercased()
        guard ext == "pls" || ext == "m3u" else { return url }
        guard let reply = try? await URLSession.shared.data(from: url),
              let body = String(data: reply.0, encoding: .utf8) ?? String(data: reply.0, encoding: .isoLatin1) else { return nil }
        for raw in body.components(separatedBy: .newlines) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if let eq = line.firstIndex(of: "="), line.lowercased().hasPrefix("file") { line = String(line[line.index(after: eq)...]) }
            if line.lowercased().hasPrefix("http"), let u = URL(string: line) { return u }
        }
        return nil
    }

    // MARK: Apple Music

    /// Play an Apple Music station: in Spindle's own player if Apple Music lets it, else
    /// through the Music app's player (which takes live stations more readily).
    private func startMusic(_ station: RadioStation) {
        musicStation = station.id
        musicStarted = false
        buffering = true
        request += 1
        let token = request
        Task { @MainActor [weak self] in
            let blocker = await Self.appleMusicBlocker()
            guard let self, self.request == token, self.musicStation == station.id else { return }
            if let blocker {
                self.buffering = false
                self.problem = blocker
                self.refresh()
                return
            }
            let players: [MPMusicPlayerController] = [MPMusicPlayerController.applicationQueuePlayer, MPMusicPlayerController.systemMusicPlayer]
            for player in players {
                let ok = await Self.prepare(player, station.address)
                guard self.request == token, self.musicStation == station.id else { return }
                if ok {
                    player.play()
                    self.musicPlayer = player
                    self.musicStarted = true
                    self.buffering = false
                    self.watch(player, station: station)
                    self.refresh()
                    return
                }
            }
            self.buffering = false
            self.problem = "Apple Music won't play this station here · open it in Music"
            self.refresh()
        }
    }

    /// Why Apple Music can't play here, if it can't: permission, or no subscription.
    private static func appleMusicBlocker() async -> String? {
        guard MusicLibrary.isUsable else { return "Apple Music isn't available to this copy of Spindle" }
        var status = SKCloudServiceController.authorizationStatus()
        if status == .notDetermined {
            status = await withCheckedContinuation { c in
                SKCloudServiceController.requestAuthorization { c.resume(returning: $0) }
            }
        }
        guard status == .authorized else { return "Allow Spindle to use Apple Music, in Settings › Spindle" }
        let controller = SKCloudServiceController()
        let caps: SKCloudServiceCapability? = await withCheckedContinuation { c in
            controller.requestCapabilities { caps, error in c.resume(returning: error == nil ? caps : nil) }
        }
        if let caps, !caps.contains(.musicCatalogPlayback) { return "Apple Music radio needs an Apple Music subscription" }
        return nil
    }

    /// Queue the station and wait (not forever) for the player to say it's ready.
    private static func prepare(_ player: MPMusicPlayerController, _ id: String) async -> Bool {
        player.setQueue(with: MPMusicPlayerStoreQueueDescriptor(storeIDs: [id]))
        return await withCheckedContinuation { c in
            let once = Once()
            player.prepareToPlay { error in once.run { c.resume(returning: error == nil) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { once.run { c.resume(returning: false) } }
        }
    }

    /// What the station is playing, as the player reports it.
    private func watch(_ player: MPMusicPlayerController, station: RadioStation) {
        if let musicObserver { NotificationCenter.default.removeObserver(musicObserver) }
        player.beginGeneratingPlaybackNotifications()
        let read: () -> Void = { [weak self] in
            guard let self, self.musicStation == station.id, let item = player.nowPlayingItem,
                  let title = item.title, !title.isEmpty else { return }
            let art = item.artwork?.image(at: CGSize(width: 600, height: 600))
            let now = OnAir(title: title, artist: item.artist, artwork: art)
            if let on = self.onAir, on.title == now.title, on.artist == now.artist { return }
            self.setOnAir(now, station: station)
        }
        musicObserver = NotificationCenter.default.addObserver(forName: .MPMusicPlayerControllerNowPlayingItemDidChange,
                                                               object: player, queue: .main) { _ in read() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { read() }
    }

    private func stopMusic() {
        guard musicStation != nil else { return }
        if musicStarted { musicPlayer?.pause() }
        musicPlayer?.endGeneratingPlaybackNotifications()
        if let musicObserver { NotificationCenter.default.removeObserver(musicObserver) }
        musicObserver = nil
        musicPlayer = nil
        musicStation = nil
        musicStarted = false
        buffering = false
    }

    /// The tuned Apple Music station, in the Music app.
    @MainActor func openInMusic() {
        guard let tuned, tuned.kind == .appleMusic, let url = AppleMusicRadio.link(tuned.address) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: Lock Screen

    private func updateNowPlaying() {
        guard isOn, let tuned, tuned.kind == .stream || playerStation == tuned.id else { return }
        var info: [String: Any] = [:]
        info[MPMediaItemPropertyTitle] = onAir?.title ?? tuned.name
        info[MPMediaItemPropertyArtist] = onAir.map { [$0.artist, tuned.name].compactMap { $0 }.joined(separator: " · ") }
            ?? String(format: "FM %.1f", tuned.frequency)
        if let art = onAir?.artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: art.size) { _ in art }
        }
        info[MPNowPlayingInfoPropertyIsLiveStream] = true
        info[MPNowPlayingInfoPropertyPlaybackRate] = 1.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

/// Hands on the titles a stream sends (Icecast/Shoutcast StreamTitle, HLS ID3).
final class MetadataTap: NSObject, AVPlayerItemMetadataOutputPushDelegate {
    let onTitle: (String) -> Void
    init(_ onTitle: @escaping (String) -> Void) { self.onTitle = onTitle }

    func metadataOutput(_ output: AVPlayerItemMetadataOutput, didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup],
                        from track: AVPlayerItemTrack?) {
        for item in groups.flatMap(\.items) {
            let key = (item.identifier?.rawValue ?? "").lowercased()
            guard item.commonKey == .commonKeyTitle || key.contains("streamtitle") || key.contains("title"),
                  let text = item.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { continue }
            onTitle(text)
            return
        }
    }
}

/// Runs its work the first time only (a callback racing a timeout).
private final class Once {
    private var done = false
    func run(_ work: () -> Void) {
        guard !done else { return }
        done = true
        work()
    }
}
