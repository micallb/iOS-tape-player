# Spindle Studio

One permanent, non-consumable in-app purchase that adds creative extras to Spindle.
Everything that was free stays free. Access only ever changes what can be newly chosen,
never what is already stored.

## The product

| | |
|---|---|
| Product ID | `com.chariotventures.spindle.studio.lifetime` |
| Type | Non-consumable |
| Reference name | Spindle Studio |
| Local test price | 19.99 (in `StoreKit/Spindle.storekit` only; the real price is set in App Store Connect) |

The four tips (`com.chariotventures.spindle.tip.blank`, `.tip.c90`, `.tip.box`, `.tip.deck`) are
separate consumables. They never unlock Studio, and Studio never touches them.

### Registering it in App Store Connect

1. App Store Connect › Spindle › Monetization › In-App Purchases › **+** › Non-Consumable.
2. Reference name `Spindle Studio`, product ID exactly `com.chariotventures.spindle.studio.lifetime`.
3. Set the price, add a display name and description, and a review screenshot of the
   upgrade sheet (Settings › Spindle Studio › See Spindle Studio).
4. Attach it to the app version you submit, so App Review sees it with the build.
5. Family Sharing: on or off, as you prefer. The code reads verified entitlements either way.

Until the product exists and is approved, the upgrade sheet says Studio isn't available from
the App Store right now, and nothing is locked that was free.

## What it covers

Each Studio entry in the catalogues names one `StudioItem`; free entries name none. The raw
values below are stable IDs used in the code.

| ID | What |
|---|---|
| `env.japanese_electronics` | Japanese Electronics room |
| `env.record_shop` | Record Shop room |
| `env.personal` | Rooms made from the listener's own photos |
| `lighting.advanced` | Studio lighting (intensity, warmth, fill, direction, presets; 3D only) |
| `crate.materials` | Dark walnut, pale ash, black ash and brushed aluminium crates |
| `cassette.shells` | Smoked graphite, teal tint, satin champagne and matte charcoal shells |
| `cassette.label_families` | Archive, Index, Meridian and Vector labels (with matching spines) |
| `cassette.jcards` | Archive, Index, Meridian and Vector J-cards (`Tape.jcard`) |
| `cassette.cover_designs` | Eight cover designs drawn on the phone for a tape's art (`CoverDesign`, Tape editor › Cover) |
| `cassette.details` | Every part of a tape: hub colours (`Tape.hubs`), liner notes in the booklet (`Tape.linerNotes`, paged when long), and `Tape.look` (`TapeLook`): label paper, lettering and J-card accent colours, case tray, spine text and colour, J-card inside layout and dedication, tape colour, window frame, screws, the formulation's printed name and the deck's sound character. Since 1.29.81 also: side B's own label when the sides are unlinked (`TapeLook.sideB`, drawn through `Tape.dressed(for:)` everywhere a side is drawn), side names and lines, a soft backing behind the lettering, palettes and a readability check (`LabelReadability`), the shell's finish and condition, the case plastic, the back panel's details and layout, standard or fold-out printed cards, and saved appearances with a default for new tapes (`AppearancePresets`, kept in UserDefaults so backups carry them). The Tape editor's preview follows or stays locked, with undo and redo (`LookPreview`). Print exports follow docs/PRINT_TEMPLATE.md. |
| `player.collection` | S-85 Silver, D-82 Component, T-94 Smoked Teal |
| `export.jcard_pdf` | Print-ready J-card PDF at real size |
| `export.artwork_png` | High-resolution PNG of the cassette, spine or J-card front |
| `export.loop_video` | 5 to 10 second silent H.264 loop of the reels turning |
| `journal` | Listening journal, kept on the device only |

## How access works

* `Studio.shared` (App/Sources/Studio/Studio.swift) holds `access`: `unknown` until the
  first check at launch, then `free`, `unlocked` or `pending`.
* The check reads StoreKit 2's `Transaction.currentEntitlements`: verified transactions
  only, revoked or refunded ones ignored. It works offline from StoreKit's local record and
  never asks to sign in. `Transaction.updates` is watched for the app's life (Ask to Buy
  approvals, purchases on another device, refunds), and the check runs again on returning
  to the app.
* Purchases happen only from a button the listener presses on the upgrade sheet. Restore
  Purchases (the sheet and Settings › Spindle Studio) calls `AppStore.sync()`, which may
  ask to sign in, and is therefore only ever on a tap.
* There is one rule: `Studio.allows(item)` is true for free things always and for Studio
  things once unlocked. `Studio.keeps(item)` decides whether a saved Studio choice still
  shows; it is also true while the first check is still running, so an owner's room never
  flickers to the free one at launch.
* `Studio.gate(item) { action }` runs the action at once if allowed. Otherwise it presents
  the upgrade sheet (from any screen), and runs the action once if Studio gets unlocked
  there. Cancelling leaves everything as it was.
* The entitlement comes through `StudioEntitlementProvider`. Real builds use
  `StoreKitStudioProvider`. The phone-test build swaps in `PhoneTestStudioProvider`
  through the same door: always unlocked, as there is no App Store to buy from. Test
  buying, restoring and refunds with TestFlight.

### What happens after a refund or revoke

Nothing stored is deleted or changed.

* A saved Studio room or player falls back to the standard free one on screen. The saved
  choice is kept and comes back when Studio does.
* Tapes already dressed in a Studio shell, label or J-card keep their look. Their data is
  the listener's. Choosing a Studio look again, for that tape or another, is gated.
* Personal rooms stay in the Artwork folder and in backups.
* The listening journal keeps its history, on the device only. It goes on counting, and
  viewing it needs Studio again.

## Studio for yourself, free

Once Spindle and Studio are approved: App Store Connect › Spindle › In-App Purchases ›
Spindle Studio › offer codes, a **free** offer, then redeem one code in the App Store on
your iPhone (iOS 16.3 or later). It's a real purchase at no charge on your Apple Account,
so Restore Purchases brings it back on a new phone. Spindle needs no code for it: it
already watches `Transaction.updates` and reads `currentEntitlements`.

## Build isolation of the test unlock

* The unlock lives only in `StudioPhoneTest.swift`, entirely inside
  `#if SPINDLE_STUDIO_PHONE_TEST`.
* That flag is defined only in the `StudioPhoneTest` configuration of `project.yml`.
  `appstore.yml` adds `APPSTORE` to that configuration, and the pre-build script fails the
  build if both are set, or if the flag appears in any other configuration.
* `scripts/check_studio_isolation.py` runs in the Build IPA and App Store workflows, and
  checks the sources and project files for the same rules.
* Two workflows build `StudioPhoneTest`: `Studio phone-test IPA` (an artifact, on request)
  and, **until Spindle is on the App Store**, the sideloaded release, `Build IPA`
  (build.yml). Without an App Store there is no way to buy Studio, so the sideloaded app
  has Studio unlocked from the start, with no switch or developer screen.
* The App Store build can't carry the unlock in any case: it builds from `appstore.yml`
  with `APPSTORE`, and both the pre-build script and the check fail if the flag is there.

### Before the first App Store release

Change `build.yml` back: `-configuration StudioPhoneTest` to `Release`, and the two
`StudioPhoneTest-iphoneos` paths to `Release-iphoneos`. In
`scripts/check_studio_isolation.py`, take `build.yml` out of the workflows allowed to name
StudioPhoneTest. From then on the sideloaded build buys Studio like the App Store one.

## The cassette families

Drawn natively in `App/Sources/Studio/StudioCassettes.swift` from the design board in
`design/studio-sources/assets/reference` (a reference only; nothing is copied from it as a
picture). Title, artist, side and length are always live.

* **Shells** are existing shell photographs with a material drawn over them in
  `CassetteShell`: a tint laid only where the plastic is (so the window stays clear), and a
  satin sheen or a matte grain. The 3D cassette draws through the same code.
* **Labels** lay out their lettering like the curated designs (`LabelDesign`), with an
  artist line. Choosing one sets the lettering to Precision print. It never changes the shell.
* **Spines** follow the J-card's family, or the label's when the tape has the usual J-card.
* **J-cards** are `Tape.jcard`, an optional, so libraries and backups from before decode
  as they were. A Studio J-card shows in the case, on the 3D J-card and on the opened
  insert, ahead of any scanned original.
* Imports from ChatGPT never set a Studio shell, and its prompt lists only the free ones.

## Exports

From a tape's menu: **Export**. Each kind is gated on its own.

* **J-card PDF**: one A4 page, or US Letter in the US, Canada, Mexico and the Philippines.
  The back flap is 25.4 mm, the spine 12.7 mm and the front 63.5 mm, all 101.6 mm tall.
  Panels are drawn at 600 dpi, with corner cut marks, dashed fold marks and a 50 mm check bar.
  The page says to print at 100%. **Check the layout against a real J-card template
  before relying on it**: flap widths vary between makers.
* **PNG**: the cassette (3012 px wide, transparent around it), the spine or the J-card
  front, at three times screen size.
* **Loop video**: 1280 × 816, 30 fps, H.264, no audio. The reels turn at playback speed
  by whole sixths of a turn, so the clip loops without a jump. Shows progress, with Cancel.

Files are made in a temporary folder (`tmp/SpindleExports`) that is emptied before each
export, after the share sheet closes and after a cancel.

## Migration notes

* New enum cases: `ShellStyle` `.graphite`, `.tealTint` (`teal_tint`), `.champagne`,
  `.charcoalMatte` (`charcoal_matte`); `LabelStyle` `.archive`, `.index`, `.meridian`,
  `.vector`. An older version of Spindle can't read a library that uses them, so a backup
  made with Studio looks restores only into this version or later.
* New optional field `Tape.jcard`. Old data decodes with it unset.
* New settings: the chosen room may be `.japaneseElectronics`, `.recordShop` or a personal
  room; crate material and lighting live in `StudioLook`; the journal is its own file. All
  fall back to free defaults when absent.
