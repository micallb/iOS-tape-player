import XCTest
@testable import Spindle

/// What App Review holds Spindle to: Apple's artwork stays in the app, playlists are read
/// by their ID, and the listening journal can always be cleared.
@MainActor
final class AppStoreRulesTests: XCTestCase {
    private func tape(storeID: String? = nil, source: TapeSource = .files) -> Tape {
        var t = Tape(title: "Summer", artist: "Me", source: source,
                     sideA: [TrackRef(title: "Tidepool", artist: "Me", duration: 200, storeID: storeID)],
                     sideB: [], minutesPerSide: 30)
        t.artworkFile = "cover.jpg"
        return t
    }

    func testCoversThatCameWithTheMusicAreNotExported() {
        XCTAssertNil(tape(storeID: "1", source: .musicLibrary).forExport.artworkFile)
        XCTAssertNil(tape(storeID: "1").forExport.artworkFile)
        var episode = tape()
        episode.podcast = PodcastInfo(show: "Show", feedURL: "https://example.com/feed", episodeID: "1")
        XCTAssertNil(episode.forExport.artworkFile)
    }

    func testTheListenersOwnCoversAreExported() {
        XCTAssertEqual(tape().forExport.artworkFile, "cover.jpg", "Their own audio files")
        var own = tape(storeID: "1", source: .musicLibrary)
        own.ownCover = true
        XCTAssertEqual(own.forExport.artworkFile, "cover.jpg", "A photo they picked")
        XCTAssertFalse(own.hasSuppliedCover)
    }

    func testTapesFromBeforeOpenAsTheyWere() throws {
        var old = tape()
        old.ownCover = nil
        let data = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("ownCover"))
        XCTAssertNil(try JSONDecoder().decode(Tape.self, from: data).ownCover)
    }

    func testAPlaylistLinkGivesItsID() throws {
        let link = try XCTUnwrap(URL(string: "https://music.apple.com/us/playlist/road-trip/pl.u-8aAVZAxsvBa?l=en"))
        XCTAssertEqual(AppleMusicPlaylist.playlistID(link), "pl.u-8aAVZAxsvBa")
        XCTAssertNil(AppleMusicPlaylist.playlistID(try XCTUnwrap(URL(string: "https://music.apple.com/us/album/x/123"))))
    }
}
