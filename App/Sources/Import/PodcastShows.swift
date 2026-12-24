import Foundation
import MediaPlayer
import UIKit

/// A show with episodes downloaded in Apple's Podcasts app. That's all iOS tells other
/// apps: not the shows followed, and not a show's feed, which is looked up by its name.
struct DownloadedShow: Hashable, Identifiable {
    let title: String
    let author: String
    let count: Int
    let picture: UIImage?
    var id: String { title + "|" + author }
}

extension MusicLibrary {
    /// Read off the main thread: the system can take a moment over a big library.
    static func downloadedShows() async -> [DownloadedShow] {
        guard isUsable, MPMediaLibrary.authorizationStatus() == .authorized else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let query = MPMediaQuery.podcasts()
            query.groupingType = .podcastTitle
            var seen = Set<String>()
            var out: [DownloadedShow] = []
            for c in query.collections ?? [] {
                guard let item = c.representativeItem, let title = item.podcastTitle ?? item.albumTitle,
                      !title.isEmpty else { continue }
                let show = DownloadedShow(title: title, author: item.artist ?? "", count: c.count,
                                          picture: item.artwork?.image(at: CGSize(width: 104, height: 104)))
                if seen.insert(show.id).inserted { out.append(show) }
            }
            return out
        }.value
    }
}

extension Podcasts {
    /// Names compared by their letters and numbers alone.
    static func plainName(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// The one show in a search's results that is surely this one: the same name, and the
    /// same author if several have it. Nil when that isn't clear, to let the listener pick.
    static func match(title: String, author: String, in shows: [Show]) -> Show? {
        let name = plainName(title)
        guard !name.isEmpty else { return nil }
        let named = shows.filter { plainName($0.title) == name }
        if named.count == 1 { return named[0] }
        let by = plainName(author)
        let exact = by.isEmpty ? [] : named.filter { plainName($0.author) == by }
        return exact.count == 1 ? exact[0] : nil
    }

    /// The shows recorded from, kept after their tapes are gone so each is only searched
    /// for once.
    enum Remembered {
        private static let key = "podcastShows"

        static func all(_ d: UserDefaults = .standard) -> [Show] {
            d.data(forKey: key).flatMap { try? JSONDecoder().decode([Show].self, from: $0) } ?? []
        }

        /// Put a show first, in place of what was known of it.
        static func add(_ show: Show, _ d: UserDefaults = .standard) {
            var list = all(d)
            var show = show
            // One rebuilt from a tape doesn't know its author: keep the fuller one.
            if show.author.isEmpty, let known = list.first(where: { $0.feedURL == show.feedURL }) { show = known }
            list.removeAll { $0.feedURL == show.feedURL }
            list.insert(show, at: 0)
            save(list, d)
        }

        static func forget(_ show: Show, _ d: UserDefaults = .standard) {
            save(all(d).filter { $0.feedURL != show.feedURL }, d)
        }

        /// Tapes recorded before shows were remembered.
        static func adopt(_ tapes: [Tape], _ d: UserDefaults = .standard) {
            var known = Set(all(d).map(\.feedURL))
            for t in tapes.sorted(by: { $0.created < $1.created }) {
                guard let show = t.podcast.flatMap({ Show($0) }), known.insert(show.feedURL).inserted else { continue }
                add(show, d)
            }
        }

        private static func save(_ list: [Show], _ d: UserDefaults) {
            if let data = try? JSONEncoder().encode(list) { d.set(data, forKey: key) }
        }
    }
}
