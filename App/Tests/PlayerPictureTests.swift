import XCTest
@testable import Spindle

/// The picture the car's Now Playing shows.
@MainActor
final class PlayerPictureTests: XCTestCase {
    private func tape() -> Tape {
        Tape(title: "Night Drive", artist: "Me", source: .files,
             sideA: [TrackRef(title: "Overpass", artist: "Me", duration: 200)],
             sideB: [TrackRef(title: "Exit", artist: "Me", duration: 200)], minutesPerSide: 30)
    }

    func testEveryPhotographedPlayerHasASquarePicture() throws {
        let library = TapeLibrary(), t = tape()
        for player in PlayerModel.all where PlateAssets.find(player) != nil {
            let img = try XCTUnwrap(PlayerPicture.image(player: player, tape: t, side: .a, library: library), player.id)
            XCTAssertEqual(img.size, CGSize(width: 1000, height: 1000), player.id)
            let shot = XCTAttachment(image: img)
            shot.name = "car-\(player.id)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    func testThePictureFollowsThePlayerAndTheSide() throws {
        let library = TapeLibrary(), t = tape()
        let a = try XCTUnwrap(PlayerPicture.image(player: .find("s85"), tape: t, side: .a, library: library)?.pngData())
        let b = try XCTUnwrap(PlayerPicture.image(player: .find("s85"), tape: t, side: .b, library: library)?.pngData())
        let other = try XCTUnwrap(PlayerPicture.image(player: .find("hotline79"), tape: t, side: .a, library: library)?.pngData())
        XCTAssertNotEqual(a, b)
        XCTAssertNotEqual(a, other)
    }
}
