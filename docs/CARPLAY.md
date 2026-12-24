# Spindle in the car

Two parts, and only the second needs Apple's permission.

## 1. Now Playing shows the player (every build)

While the sound goes to a car over CarPlay, a tape made of audio files or podcast
episodes sends a picture of the chosen player, with the tape in its window, as its
artwork (`App/Sources/Car/PlayerPicture.swift`). It appears in CarPlay's own Now Playing
app, and on the Lock Screen while connected. Elsewhere the artwork is still the cover.

Apple Music and music library tapes play through Apple's player, which sends its own
cover. Plain Bluetooth or a cable, without CarPlay, shows the cover too.

## 2. Spindle's own CarPlay screens (needs the entitlement)

`App/Sources/Car/CarPlaySceneDelegate.swift`:

- **Tapes:** every tape with its cassette; tap one to play it. It starts at side A, or
  where it stopped if "Pick up where the tape stopped" is on.
- **Radio:** the saved stations.
- **Now Playing:** turn the tape over, eject, and Songs (both sides).

The code is in every build but does nothing until the app is built from `carplay.yml`,
which adds the CarPlay scene and the `com.apple.developer.carplay-audio` entitlement.

### Turning it on

1. Join the Apple Developer Program, then ask for the **CarPlay audio** entitlement at
   https://developer.apple.com/contact/carplay. The Account Holder should ask. Suggested text:

   > Spindle is a music player that presents a person's own audio files, Apple Music,
   > podcasts and internet radio stations as cassette tapes. In CarPlay it uses only the
   > audio templates: a list of tapes, a list of saved radio stations, and Now Playing
   > with controls to turn the tape over, eject it and choose a song.

2. When Apple grants it, turn it on for the App ID `com.chariotventures.spindle`.
3. In `.github/workflows/appstore.yml`, change `--spec appstore.yml` to `--spec carplay.yml`.
4. Test in a car from TestFlight, and with the CarPlay Simulator.

### Check before release

- Start Spindle from the car with the phone locked and the app not running.
- Let a side end with the phone locked: the tape should turn over or stop as usual.
- Apple Music tapes: the title, cover and skip buttons.
- `UIApplicationSupportsMultipleScenes` is on in `carplay.yml`. Check that the iPhone Duo
  doesn't offer a second Spindle window because of it.
