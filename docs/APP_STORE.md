# Spindle on the App Store

This branch (`claude/loving-faraday-qrd8gw`) is the **App Store edition** of Spindle. The
development branch (`claude/sharp-ptolemy-miu2v8`) stays the sideloaded SideStore build,
and its work comes into this branch by merging. Nothing about the SideStore build changes.

## How the two builds stay one app

| | SideStore build | App Store build |
|---|---|---|
| Project | `xcodegen generate` (`project.yml`) | `xcodegen generate --spec appstore.yml` (`project.yml` plus the App Store settings on top) |
| Code | the same | the same, compiled with `APPSTORE` set (the share extension and reading a shared playlist differ) |
| App ID | `com.micallb.spindle` | `com.chariotventures.spindle` (set in `appstore.yml`), and `.share` for the share extension |
| Devices | iPhone and iPad | **iPhone only** (`TARGETED_DEVICE_FAMILY` 1, set in `appstore.yml`) |
| CarPlay | the player picture in Now Playing | the same, and Spindle's own CarPlay screens with `carplay.yml` (see [CARPLAY.md](CARPLAY.md)) |
| Only in this build | – | `appstore.yml`, `AppStore/` (privacy manifest, export options), the `appstore.yml` workflow |
| CI | `build.yml`: unsigned IPA, SideStore source | `appstore.yml`: compile check and unsigned IPA on every push; TestFlight upload from this branch once the keys are set |

The Swift code is identical on both branches, and `project.yml` is never edited here.
Merging the development branch in therefore can't conflict.

### Bringing in the latest SideStore work

```
scripts/sync_from_main.sh
git push origin claude/loving-faraday-qrd8gw
```

The script merges the development branch, then lists anything the merge **added** that
the App Store won't take: runtime tricks such as `NSSelectorFromString`, posing as a
browser, Apple's undocumented services, new required-reason APIs, and new extensions,
entitlements or `project.yml` settings that need App Store setup. Fix those on the
development branch, so both builds keep the same code. If a feature really must differ,
put it inside `#if APPSTORE` / `#if !APPSTORE`. The push runs the App Store build, which
fails if the known-bad code ends up in the App Store binary.

## What was in the way, and what happened to it

The audit for this branch found two things App Review would reject. Both were taken
out of **both** builds (development-branch commit "Take out Apple Music radio and the
share extension"):

1. **Apple Music radio.** It read the station IDs out of `music.apple.com`'s HTML while
   posing as Safari, and played Apple's undocumented live streams. That breaks the App
   Review Guidelines (2.5.1) and the Apple Music rules (4.5.2). It never worked
   reliably, either. The radio is internet radio by stream address.
2. **The share extension.** It opened Spindle by looking up `UIApplication`'s `openURL:`
   by name, an API app extensions aren't allowed. It has since come back for Apple Music
   links. The SideStore build still opens Spindle that way; with `APPSTORE` set that code
   is left out, and the extension copies the link for *Paste a link* instead. The App
   Store workflow fails if the code turns up in the built extension.

A licensing pass then cleared everything shown in the app (development-branch commit
"Spindle's own decks: no real makers' names, model numbers or trademarks"):

* The decks no longer say which real machine they're modelled on, print Spindle series
  numbers instead of real model numbers, and lost trademarked words (MEGA BASS, SUPER
  T-BASS, CASSETTE-CORDER, AMS). "Dragon" is now *Azimuth* and "ES" is *Reference*.
* "Dolby NR" was retouched out of the four photographed decks that printed it.
* The bundled sounds were checked at their sources: both recordings are CC0, and
  everything else (other sounds, the demo tape, the icon) is generated for Spindle.
* Settings › About & support links to the privacy policy and carries the trademark line.
  The fonts' licences (SIL OFL) ship as text files in the app.

What this branch adds:

* **A privacy manifest** (`PrivacyInfo.xcprivacy`), which Apple requires: no tracking and
  no collected data. Required-reason APIs: UserDefaults (`CA92.1`) and a file-size read
  in the app's own container (`C617.1`).
* **Automatic signing** with your team, and the TestFlight upload.

### Checked and fine as they are

* Apple Music tapes and the music library: `MPMusicPlayerController` with store IDs and
  persistent IDs, `MPMediaLibrary.addItem`, `SKCloudServiceController`. These are all
  public APIs. Playback always starts from a key you press.
* Search through the iTunes Search API (`itunes.apple.com/search` and `/lookup`). It's
  public and needs no key.
* Recording podcast episodes from their public RSS feeds, internet radio, the ChatGPT
  hand-off by clipboard (ChatGPT itself researches the original cassette edition),
  alternate icons, background audio, file sharing.
* No third-party SDKs, no accounts, no tracking. The only in-app purchases are the optional
  consumable tips described below.

### Judgement calls to know about

* **The decks' looks** are still in the spirit of famous real machines, but carry no
  names, logos or model numbers. Keep new decks the same way, and make anything you
  sell an original design.
* **Album art and cassette photos** shown on tapes come from Apple or
  from the listener, as in any music player. Don't put them in anything Spindle exports for
  sharing or printing. `Tape.forExport` sees to it: Studio's
  J-card, artwork and reel loop exports use Spindle's own design unless the cover is the
  listener's (their files, a photo they picked, or a Spindle cover). Guideline 4.5.2.
  The ChatGPT hand-off leaves the cover out
  of any tape with Apple Music, library songs or a podcast (`Imagine.sendsArtwork`): the prompt asks
  ChatGPT to look the cover up itself.
* **Shared Apple Music playlists** are read with MusicKit in this build
  (`AppleMusicPlaylist`). The sideloaded build can't sign in to MusicKit, so it still reads
  the playlist's public page, behind `#if !APPSTORE`; the workflow fails if that code turns
  up in the App Store binary. **MusicKit must be switched on for the App ID** (one-time
  setup, step 1), or playlist links won't open. An old podcast episode's title still comes
  from its Apple Podcasts page.
* **New Apple Music tapes add their songs to the listener's library**
  (`TapeLibrary.add`). The permission prompt and Settings say so; keep them saying so.
* **`NSAllowsArbitraryLoads`** stays on, because internet radio and many podcast feeds
  are still plain `http://`. App Review accepts this for user-chosen streams. The review
  notes below explain it.
* **The name "Spindle"** must be free on the App Store. App Store Connect tells you when
  you create the app record.
* **App Store builds need a released Xcode/SDK**, not a beta. The workflow takes the
  newest Xcode 27 on the runner that isn't a beta or release candidate, insists on the
  iOS 27.1 SDK or newer (the iPhone Duo's full inner screen needs it), and checks the
  built app says so.
* **The ChatGPT "Imagine" hand-off** asks for an *original* cassette design in the style
  of the album's year, genre and scene: no real label, band or Dolby logos or marks, and
  no copy of an existing cassette's artwork. The album's cover, which ChatGPT looks up
  (or is given, for the listener's own files), is the only picture on it.

## Devices: iPhone only, made for the iPhone Duo

Apple has no way to offer an app on one iPhone model only: there's no device capability
for a foldable or for the Duo, and a Duo app is "still an iPhone app". So the App Store
build is **iPhone only** and runs on every iPhone with iOS 17 or later: the cover
screen and ordinary iPhones get the pocket player, the Duo's inner screen gets the
studio deck. iPads can still run it as an iPhone app, as with any iPhone-only app.
Choose this before the first release: an update can't take away a device family the
app already shipped for. The SideStore build stays universal.

In the store listing, say Spindle is *designed for* iPhone Duo, not that it's only for
it. Screenshots: the 6.9" iPhone size is required. No iPad screenshots are needed.

On the closed Duo, the front camera covers part of the cover screen. The player is drawn
edge to edge there, so its header reads the system's occlusion regions (iOS 27.1) and
steps its buttons clear of the camera. Pocket mode dims the screen the player is on,
never "the main screen", which is ambiguous on a phone with two displays.

## Testing: what you can do for free and what needs the $99

**You don't have to pay to start.** Every push to this branch (and to a release-candidate
branch listed in the workflow) builds the App Store edition unsigned, and the run keeps
it for 14 days as an artifact (`Spindle-AppStore-unsigned`, on the run's page under
Actions; you need to be signed in to GitHub to download it). Unzip it and install the `.ipa` with SideStore as you do
now. Since the code is the same as the SideStore build, though, your normal SideStore
copy already tests nearly everything.

**What needs the paid Apple Developer Program ($99/year):**
* **TestFlight**, which runs the real App Store binary, signed with Apple's
  distribution certificate, on your phone. Builds you upload are installable through
  the TestFlight app once processing finishes, usually within minutes. Internal testers
  (you) don't need Beta App Review. The TestFlight copy installs alongside your SideStore
  copy, because SideStore gives its copy a different bundle ID.
* Submitting for review.

So: develop and test for free as now. Pay when you're ready for TestFlight, and test the
release candidate there before you submit. You don't need a Mac: CI signs and uploads.

## One-time setup after joining the Developer Program

1. **appstoreconnect.apple.com › Apps › +** › New App: iOS, name *Spindle* (or what's
   free), SKU `spindle`, bundle ID `com.chariotventures.spindle`. If the bundle ID isn't in the
   list, first register it at developer.apple.com › Certificates, Identifiers & Profiles
   › Identifiers › **+** › App IDs › App. No extra capabilities, but on the **App
   Services** tab tick **MusicKit**. An App ID that already exists: open it and tick it there.
2. **Users and Access › Integrations › App Store Connect API › +**: a key with the
   **Admin** role. Admin lets CI make the signing certificates (cloud signing). Download
   the `.p8`; it can only be downloaded once.
3. **GitHub › Settings › Secrets and variables › Actions** › New repository secret:
   * `APPLE_TEAM_ID`: developer.apple.com › Account › Membership details › Team ID
   * `ASC_KEY_ID`: the key's ID
   * `ASC_ISSUER_ID`: shown above the keys list
   * `ASC_KEY_P8`: open the `.p8` in a text editor and paste all of it
4. Push to this branch, or run **App Store build** from the Actions tab. The build goes
   to App Store Connect, and once it's processed it's in **TestFlight**. Add yourself
   as an internal tester and install it with the TestFlight app.

Raise `VERSION` in `.github/workflows/appstore.yml` for each new version you submit.
Builds within a version are numbered by the workflow run. Each CI run may add an "Apple
Development … Created via API" certificate to your account. That's expected with cloud
signing; revoke old ones now and then.

## The tip jar (in-app purchases)

Settings › *Keep the reels turning* shows four **consumable** tips once App Store Connect
has them. A tip unlocks nothing: every feature is free whether you tip or not, and the
section says so. Until the products exist (and in the SideStore build, which has no App
Store) the section stays hidden, so nothing breaks before you set it up.

How it works: StoreKit 2. Each purchase is verified and finished at once; a tip that
completes later (Ask to Buy, an interrupted purchase) is picked up and finished at the
next launch. Consumables need no "Restore Purchases" button. The only thing kept is a
count of tips given on this iPhone, for the thank-you line.

1. **App Store Connect › Business** (Agreements, Tax and Banking): accept the **Paid
   Apps Agreement** and fill in bank and tax details. In-app purchases don't work, not
   even in TestFlight, until it's active.
2. **Your app › Monetization › In-App Purchases › +**, type **Consumable**, for each:

   | Product ID | Reference name | Suggested price |
   |---|---|---|
   | `com.chariotventures.spindle.tip.blank` | A blank tape | $0.99 |
   | `com.chariotventures.spindle.tip.c90` | A C90 | $2.99 |
   | `com.chariotventures.spindle.tip.box` | A box of blanks | $9.99 |
   | `com.chariotventures.spindle.tip.deck` | The next deck | $24.99 |

   Each needs a display name, a short description ("A tip for Spindle's developer.
   Unlocks nothing; thank you!"), a price and a review screenshot of the tip jar.
   Then, type **Non-Consumable**: `com.chariotventures.spindle.studio.lifetime`, *Spindle Studio*
   (suggested $19.99), with a review screenshot of the Studio sheet. Without it the sheet
   says Studio isn't available, which App Review treats as a broken purchase.
3. Submit them **with the app version** the first time (the version page has an
   In-App Purchases section to add them to).

In TestFlight, purchases go through Apple's sandbox and you aren't charged, so you can
try every tip on your phone.

## Moving your tapes from the SideStore copy

The SideStore copy and the TestFlight/App Store copy are separate apps with separate
storage. In the SideStore copy: Settings › Your tapes › **Back up to Files**. Then open
that file in Files and pick Spindle (the TestFlight copy), or use **Restore from a
backup** there. Apple Music tapes, your imported songs, recordings, covers and settings
all come across.

## Submitting

Everything to enter is in [APP_STORE_LISTING.md](APP_STORE_LISTING.md). App Store Connect needs, besides the build: screenshots (from the Duo or the
simulator), a description, a support URL, a **privacy policy URL**, and the age rating
questionnaire. Under App Privacy, answer **"No, we do not collect data"**
(tips are processed by Apple; Spindle never sees payment details).

Spindle Studio changes nothing here:

* **Listening journal**: time listened per day and per tape, kept in a file on the device
  only (capped at 400 days, cleared from the journal screen). It is never sent anywhere, so
  it isn't "collected" in Apple's sense.
* **Personal rooms**: the listener picks a photo with the system photo picker or Files.
  Spindle gets only that one picture, copies it into its own Artwork folder (which backups
  carry) and asks for **no photo library permission**, so no `NSPhotoLibraryUsageDescription`
  is needed.
* **The Studio purchase** is processed by Apple, like the tips. The privacy policy should
  mention the journal and personal-room photos as on-device data; keep it in step.

**Privacy policy**: goes at https://chariot.ventures/spindle/privacy, which Settings › About
& support links to. It went live on December 24, 2026, from [PRIVACY_POLICY.md](PRIVACY_POLICY.md)
(the chariot-ventures-landing-page repo, `public/spindle`); support is at
https://chariot.ventures/spindle/support. It lists every outside service the app contacts (Apple's search and Apple Music, podcast
publishers, radio stations) and the ChatGPT hand-off; keep it in step with the code.

**Notes for App Review** (App Store Connect › the version › App Review Information):

> Spindle is a cassette-deck player. It plays the user's own audio files, songs from their
> music library and Apple Music (through MPMusicPlayerController, with the user's own
> subscription; playback always starts from a key the user presses), podcast episodes
> recorded from public RSS feeds, and internet radio stations the user adds by address.
> NSAllowsArbitraryLoads is set because many internet radio streams and podcast feeds
> are served over plain HTTP. "Record a tape" is the app's cassette theme: nothing from
> Apple Music is ever recorded, copied, downloaded or exported as audio; a tape made from
> Apple Music is a list of songs that Apple's player plays. Only podcast episodes, from
> their publishers' own feeds, are saved as files. Background audio keeps the tape or radio playing with the
> screen off. Spindle Studio is a one-time, non-consumable purchase (Settings › Spindle
> Studio, with Restore Purchases) that adds rooms, players, cassette styles and exports;
> playing music never needs it. The tips in Settings (Keep the reels turning) are optional
> consumable purchases that unlock nothing. "Design with ChatGPT" copies a prompt to
> the clipboard and opens the user's own ChatGPT, only when they tap it. Apple Music artwork
> is never included; a cover goes along only for tapes made of the user's own files.
> To try it without signing in to anything: open the tape shelf, insert the demo tape and
> press PLAY.

## Release 1.0: what's left for 1.1

Deliberately not in 1.0, to keep the release small: resuming the tape by itself after an
interruption ends (a call, Siri), rebuilding audio after a media-services reset, and
refusing links inside a backup file when restoring it. None of these is a crash or a
review problem.
