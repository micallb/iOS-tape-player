import AVFoundation
import MediaPlayer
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
    /// The song or show the station says is on (streams that send titles).
    private(set) var nowPlaying: String?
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
    @ObservationIgnored private var request = 0
    private let music = MPMusicPlayerController.applicationQueuePlayer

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
        nowPlaying = nil
        problem = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func toggle() { isOn ? turnOff() : turnOn() }

    func tune(to f: Double) {
        frequency = min(Self.band.upperBound, max(Self.band.lowerBound, f))
        refresh()
    }

    /// Let go of the dial: settle on the station if it is close, else on the nearest tenth.
    func settle() {
        if let s = nearest(), abs(s.frequency - frequency) < 0.3 {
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

    func nearest() -> RadioStation? {
        stations.min { abs($0.frequency - frequency) < abs($1.frequency - frequency) }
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
            nowPlaying = nil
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
        switch station.kind {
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
            let url = await Self.resolveStream(station.address)
            guard let self, self.request == token, self.playerStation == station.id else { return }
            guard let url else {
                self.buffering = false
                self.problem = "That address isn't a stream"
                self.refresh()
                return
            }
            let item = AVPlayerItem(url: url)
            let tap = MetadataTap { [weak self] title in
                guard let self, self.playerStation == station.id else { return }
                self.nowPlaying = title
                self.updateNowPlaying()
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
                        self.problem = "No signal (\(e.localizedDescription))"
                    }
                    if wasBuffering != self.buffering { self.refresh() }
                }
            }
            self.player = p
            p.play()
        }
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

    private func startMusic(_ station: RadioStation) {
        musicStation = station.id
        musicStarted = false
        buffering = true
        request += 1
        let token = request
        music.setQueue(with: MPMusicPlayerStoreQueueDescriptor(storeIDs: [station.address]))
        music.prepareToPlay { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.request == token, self.musicStation == station.id else { return }
                self.buffering = false
                if error != nil {
                    self.problem = "Apple Music wouldn't play it here"
                } else {
                    self.music.play()
                    self.musicStarted = true
                }
                self.refresh()
            }
        }
    }

    private func stopMusic() {
        guard musicStation != nil else { return }
        if musicStarted { music.pause() }
        musicStation = nil
        musicStarted = false
        buffering = false
    }

    // MARK: Lock Screen

    private func updateNowPlaying() {
        guard isOn, let tuned, tuned.kind == .stream else { return }
        var info: [String: Any] = [:]
        info[MPMediaItemPropertyTitle] = nowPlaying ?? tuned.name
        info[MPMediaItemPropertyArtist] = nowPlaying == nil ? String(format: "FM %.1f", tuned.frequency) : tuned.name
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
