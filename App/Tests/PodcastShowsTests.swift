import SwiftUI
import XCTest
@testable import Spindle

@MainActor
final class PodcastShowsTests: XCTestCase {
    private func show(_ id: Int, _ title: String, by author: String = "") -> Podcasts.Show {
        Podcasts.Show(id: id, title: title, author: author, feedURL: URL(string: "https://example.com/\(id)")!,
                      artworkURL: nil, genre: nil, episodeCount: nil)
    }

    func testADownloadedShowIsMatchedOnlyWhenThereIsNoDoubt() {
        let shows = [show(1, "The Daily", by: "News Co"), show(2, "The Daily", by: "Someone"), show(3, "Tape Talk!")]
        XCTAssertEqual(Podcasts.match(title: "tape talk", author: "", in: shows)?.id, 3)
        XCTAssertEqual(Podcasts.match(title: "The Daily", author: "Someone", in: shows)?.id, 2)
        XCTAssertNil(Podcasts.match(title: "The Daily", author: "", in: shows), "Two with the name: ask")
        XCTAssertNil(Podcasts.match(title: "Daily", author: "News Co", in: shows))
    }

    func testShowsAreRememberedOnceNewestFirst() throws {
        let name = "PodcastShowsTests"
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        d.removePersistentDomain(forName: name)
        defer { d.removePersistentDomain(forName: name) }
        Podcasts.Remembered.add(show(1, "One", by: "A"), d)
        Podcasts.Remembered.add(show(2, "Two"), d)
        Podcasts.Remembered.add(show(1, "One"), d)
        XCTAssertEqual(Podcasts.Remembered.all(d).map(\.id), [1, 2])
        XCTAssertEqual(Podcasts.Remembered.all(d).first?.author, "A")
        Podcasts.Remembered.forget(show(1, "One"), d)
        XCTAssertEqual(Podcasts.Remembered.all(d).map(\.id), [2])
    }

    func testPodcastLinksAreTold() throws {
        let url = try XCTUnwrap(URL(string: "https://podcasts.apple.com/us/podcast/a-show/id123?i=456"))
        XCTAssertNil(AppleMusicLink(url))
        XCTAssertEqual(Podcasts.Link(url)?.show, 123)
        XCTAssertEqual(Podcasts.Link(url)?.episode, 456)
    }

    /// A long title once squeezed a song's length into a column of single figures, which
    /// made its row several lines tall.
    func testALongTitleLeavesTheSongsLengthWhole() throws {
        let library = TapeLibrary()
        let deck = DeckController(library: library, settings: AppSettings())
        func height(_ title: String) throws -> CGFloat {
            let t = Tape(title: "Tape", artist: "Me", source: .files,
                         sideA: [TrackRef(title: title, artist: "Me", duration: 239)], sideB: [], minutesPerSide: 30)
            let r = ImageRenderer(content: JCardInside(tape: t, twoColumns: true).frame(width: 640)
                .environment(deck).environment(library))
            return try XCTUnwrap(r.uiImage).size.height
        }
        XCTAssertEqual(try height("Verses from the Abstract (feat. Ron Carter and Vinia Mojica)"), try height("Butter"), accuracy: 1)
    }
}
