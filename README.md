# Spindle

A lifelike cassette player for the **iPhone Duo** (and any iPhone or iPad running iOS 17+).

* **Open:** a studio deck. Your tape shelf sits beside a full-size player and the J-card
  tracklist, and every key works right there. Tap a song on the J-card and the deck winds to it.
* **Closed:** the cover screen turns into a pocket tape player. *Fold to play* is optional:
  insert a tape on the inner screen, shut the phone and it starts, if you like that ritual.
  It's never required.
* Real reel physics: packs grow and shrink by area, reels change speed across the side, and
  a mechanical counter counts reel turns. Latching piano keys, auto-reverse, cue and review,
  blank tape at the end of a side, tapes that remember where you left them, and flipping
  sides by hand.
* Tape character on your own files: hiss, wow & flutter, Type I/II/IV EQ, capstan spin-up,
  and fast cue (hold FF while playing).
* Plays imported audio files (Files app, "Open in…", or drop them in *On My iPhone › Spindle*)
  and songs downloaded to your music library.
* Mechanical sounds and haptics. Light on the plastic, glass and metal follows how you tilt
  the phone.

## Install with SideStore

1. In SideStore open **Sources → +** and paste:

   ```
   https://github.com/micallb/iOS-tape-player/releases/latest/download/source.json
   ```

2. Tap **Spindle → Get**. Updates show up in SideStore whenever a new build is published.

Prefer the IPA itself (LiveContainer, AltStore, etc.)?
`https://github.com/micallb/iOS-tape-player/releases/latest/download/Spindle.ipa`

> The repository has to be **public** for these links to work without a GitHub login.

## How builds happen

Every push triggers `.github/workflows/build.yml` on a macOS runner. It generates the Xcode
project with XcodeGen and builds an **unsigned** IPA (SideStore signs it with your own Apple
ID). Pushes to the default branch publish a GitHub Release containing `Spindle.ipa`,
`source.json` and the icon, so the source URL above always points at the newest build.

To build locally on a Mac: `brew install xcodegen && xcodegen generate && open Spindle.xcodeproj`.

## Photoreal skin

Every visual part can be replaced by a photo-quality image. See **[ASSETS.md](ASSETS.md)** for
ready-to-paste ChatGPT prompts and layout guides, and run
`python3 scripts/import_skin.py <zip>` to bring them in.

## Regenerating built-in assets

All bundled sounds, the demo tape music and the icon are generated, with no third-party
recordings:

```
pip install numpy scipy pillow
python3 scripts/gen_sounds.py   # mechanical sound effects
python3 scripts/gen_demo.py     # demo tape (needs ffmpeg)
python3 scripts/gen_icon.py     # app icon
python3 scripts/make_guides.py  # ChatGPT layout guides
```
