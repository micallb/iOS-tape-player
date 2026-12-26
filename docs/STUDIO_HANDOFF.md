# Spindle Studio: handoff (December 20, 2026)

The full brief is MB's `Spindle_Studio_Phone_Test_Claude_Prompt.txt` (Studio zip, 20 Dec 2026);
its assets and manifest are kept in
`design/studio-sources/`. This file says what is done on branch
`claude/project-thread-nm6vf6` and exactly what remains. Paused for compute, not blocked.

## Baseline

- Branch base: `claude/player-mechanics-on-labels` (eec4342) = the labels lineage
  (`claude/spindle-cassette-labels-acdh`, which contains every release branch and the
  visual refresh) + PR 6's per-player mechanics. Latest builds: Build IPA #74, App Store #24.
- **Nothing has been compiled.** Work was written on Linux. The first job is a compile.
- Do NOT run any GitHub Actions without MB's say-so (Mac minutes are metered).

## Done (code written, uncompiled)

| Area | Files |
|---|---|
| Runtime assets from the package (rooms, 4 crate textures, 3 plates + json + height maps, D-82 needles painted out + instruments json) | `scripts/studio_assets.py`, `App/Resources/Skin/*` |
| Entitlement: `Studio` (access/product/purchase/restore/refresh), StoreKit 2 provider, one rule `allows`/`keeps` | `App/Sources/Studio/Studio.swift`, `StudioCatalog.swift` |
| Upgrade sheet presented from anywhere (UIKit top VC), `Studio.gate(item) { action }` runs the action once after unlock | `StudioUpsell.swift` |
| Settings › Spindle Studio entry, Restore | `StudioSettingsView.swift`, `SettingsView.swift` |
| Phone-test switch (Free / Unlocked / Pending / Unavailable / Revoked / Real StoreKit, approve/decline pending, restore, reset) in Settings › Developer › Studio Testing | `StudioPhoneTest.swift` (all inside `#if SPINDLE_STUDIO_PHONE_TEST`) |
| Build isolation: `StudioPhoneTest` config in `project.yml`, removed in `appstore.yml`, pre-build script, `#error`, `scripts/check_studio_isolation.py` (added to build.yml/appstore.yml) | |
| Phone-test workflow (workflow_dispatch only, verifies bundle id/version/arm64/SDK/test string, uploads IPA + sha256 artifact; build number 100+run) | `.github/workflows/studio-phone-test.yml` |
| Local StoreKit file (Studio + the four real tip IDs/prices) wired to the scheme | `StoreKit/Spindle.storekit` |
| Rooms: `.japaneseElectronics`, `.recordShop` (Studio), `.personal`; `RoomPlates` generalised (per-room sizes, personal file + per-shape framing); `settings.activeEnvironment` falls back to the standard room only when access is definitely absent | `Model/SpindleEnvironment.swift`, `Views/Catalog/CatalogView.swift` (RoomPlateView), `Views/Support/Skin.swift` (`plate(at:)`), `Model/AppSettings.swift`, `RootView.swift`, `NewTapeFlow.swift` |
| Personal rooms: import (PhotosPicker / fileImporter, size checks, downsample, EXIF upright, alpha kept), stored in Artwork (backed up), framing editor per screen, tone, light borrowed from a room, duplicate, delete with confirm | `PersonalRooms.swift`, `PersonalRoomEditor.swift` |
| Crate materials (room / walnut / smoked ash free; dark walnut, pale ash, black ash, aluminium Studio), lighting adjust (5 clamped sliders + presets, saved on release), `StageLook` env value; 3D views now read `\.stageLook` | `StudioLook.swift`, `LookSettingsView.swift`, `Objects3D.swift`, `PlayerObject3D.swift`, `TapeCrate.swift`, `CatalogView.swift` |
| Studio players S-85, D-82, T-94 (`isStudio`), picker section with locks; mechanics entries (door, hinge, keys as printed, spots, T-94 latch = eject); `settings.player` falls back to the last free player | `PlayerModel.swift`, `PlayerMechanics.swift`, `SettingsView.swift` |
| Listening journal (confirmed playback only, flushed every 30 s / on persist, 400-day cap, clear) + view | `ListeningJournal.swift`, hook in `DeckController.tick`/`persist` |

## Update (December 20, 2026, second session)

Branch `claude/project-thread-x3zhc6`, built on this one. Still **uncompiled** (no Mac or
Swift toolchain in the session), but read through twice for build errors. Done since:

- Step 1, as far as possible without a compiler: about 15 fixes (Slider init, a captured
  var in a Sendable closure, an ImageIO import, personal-room framing offset, the stage
  look in every sheet, a safe StoreKitError match, `LabelDesign.forStyle` exhaustive).
- Step 2: the cassette families, in `Studio/StudioCassettes.swift` (+ Tape, CassetteView,
  TapeEditor, CatalogView, JCardTracklist, Imagine).
- Step 3: the exports, in `Studio/StudioExports.swift`, from a tape's menu › Export.
- Step 4: `docs/STUDIO.md`, `docs/STUDIO_TESTING.md`, the privacy note in `APP_STORE.md`.

What's left: the first real compile (it is the phone-test workflow, or Build IPA), fixing
what it finds, then MB's phone test.

## Remaining, in order (as written before the update)

1. **Compile and fix.** Likely trouble spots: `Studio` (non-isolated class calling
   `@MainActor` provider), `StudioUpsellView` button styles, `RoomPlateView` ForEach
   if/else, `PhotosPicker`, `LightingAdjust.ranges` tuple, `PersonalRooms.makeRoom`
   detached closure, `PlayerObjectSnapshot` (`PlayerRig` init / `PlateRelief.prepare`).
2. **Cassette families (brief §3E)** — `ShellStyle.isStudio` and `LabelStyle.isStudio`
   are `false` stubs in `Model/Tape.swift`; the upgrade sheet already advertises them, so
   either finish or remove `.cassettes` from `StudioFeatureGroup` before MB tests.
   - Shells: add cases `graphite` (shell_smoke skin + steel-blue tint, opacity ~0.62),
     `tealTint` (shell_clear + teal), `champagne` (shell_white + champagne tint + satin
     sheen), `charcoalMatte` (shell_white/black + charcoal, matte grain). Draw tints in
     `CassetteShell` with `sourceAtop` over the skin. Gate the shell row in `TapeEditor`.
     Keep `Imagine` prompt to free shells (`ShellStyle.allCases.filter { !$0.isStudio }`).
   - Labels: cases `archive` (terracotta/graphite fine rules; NOT Classic's red/navy),
     `index` (warm-grey, vermilion stripe, technical grid/dots), `meridian` (forest ink,
     aged-gold arcs/grid), `vector` (off-white, cobalt diagonal stripes). Draw natively in
     `CassetteShell.drawLabel` (label rect `CassettePaths.labelRect()`, mm units), live
     title/artist with `GraphicsContext.designedLine`. Selecting one may set ink like the
     curated designs, never the shell. Thumbnails in `LabelThumbnail`.
   - Spines: branch in `SpineCard` (CatalogView) per family.
   - J-cards: optional `Tape.jcard: JCardStyle?` (Optional, so old libraries decode);
     draw in `JCardFrontPrint`/`JCardDesign` and `JCardTracklist`. Add to `lookKey`.
3. **Exports (§3G)**: J-card PDF with `UIGraphicsPDFRenderer` at real size
   (standard insert ≈ 101.6 × 101.6 mm panel layout incl. spine 12.7 mm and flap;
   verify against a template), fold/cut guides, "print at 100%" warning; PNG export via
   `ImageRenderer` (cassette front/spine/J-card) with share sheet + temp cleanup; silent
   H.264 MP4 5–10 s with `AVAssetWriter` from frames rendered off-screen (cassette reels
   turning), progress + cancel. Entry: a tape's context menu (`TapeMenu`), gated with
   `Studio.shared.gate(.jcardPrint/.artworkExport/.loopVideo)`.
4. **Docs**: `docs/STUDIO.md` (IDs above, entitlement architecture, product
   registration, migration notes) and `docs/STUDIO_TESTING.md` (install steps below,
   test sequence, checklist). Update `docs/APP_STORE.md` privacy note for the journal
   (local only) and personal-room photos (picker, no library permission).
5. Open the PR into `claude/spindle-cassette-labels-acdh` (or as MB prefers), assign
   micallb. Then, only with MB's OK, run **Actions › Studio phone-test IPA** once.

## Known limits / honest notes

- D-82 LEVEL knob is decorative (plate art); its VU needles are live (same meter model
   as other decks; modelled for Apple Music, measured for files).
- New players have no photographed key strip, so their printed keys darken under the
   finger (`PlateButton`) rather than move; 3D uses the mechanics' front spots.
- Studio room plates are 1536 px on the long side; fine on the Duo, slightly soft when
   zoomed.
- Lighting affects 3D only (said in the UI).
- Tapes already dressed in Studio designs keep their look after a revoke (their data is
   the user's); new Studio selections are gated.

## Installing the phone-test IPA (for MB)

Same bundle id as the current app (`com.micallb.spindle`), so in LiveContainer it
replaces Spindle. **Make a backup first** (Settings › Your tapes › Back up). Download the
`Spindle-Studio-PhoneTest` artifact zip from the Actions run, extract the `.ipa`, and add
it through SideStore/LiveContainer from Files as usual. Then Settings › Developer ›
Studio Testing switches Free / Unlocked / Pending / Unavailable / Revoked.
