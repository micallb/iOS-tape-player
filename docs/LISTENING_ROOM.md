# The Listening Room and After Hours

Two free signature rooms with one optional matching look: the Spindle website's warm
walnut listening lounge, by day (`listeningRoom`, "Warm walnut · afternoon light") and in
the evening (`listeningRoomAfterHours`, "After Hours", "Warm walnut · evening lamp").
Libre Baskerville headings (Cormorant Garamond until 1.29.94), DM Sans for functional text, IBM Plex Mono for numbers. No
Studio item, no purchase, no hidden prerequisite: chosen by hand in Settings › Look ›
Room (never switched by the clock), first in the list, and they stay chosen offline,
after relaunch and whatever Studio's state.

## Defaults and migration

- A brand-new install opens in The Listening Room (`SpindleEnvironment.firstLaunch`),
  with Match room appearance on, and saves that at once.
- A first launch is told apart by nothing ever having been saved: no `cleanByDefault`
  mark (written at the first launch of every version since 1.2), no `playerID`, no
  `environment`. A restored backup always carries the mark.
- An old install, settings or a backup with no room saved, and a room name this version
  doesn't know all keep `SpindleEnvironment.standard` (Analog Studio), exactly as
  before. Analog Studio also stays the fallback for a Studio room that isn't unlocked.
- Nothing chosen is ever changed: rooms, personal rooms, Match room appearance,
  player, crate, tapes and appearance presets are read as stored.

`scripts/check_listening_room.py` checks the source (free, listed, plates and fonts in
the app with the sizes and names the code uses, the reference pictures left out, the
setting stored, colour contrast); the Build IPA workflow runs it.

## Where it lives

| Part | Source |
| --- | --- |
| The room (name, subtitle, table, plates, crate wood, light, new mixtape shell) | `SpindleEnvironment.listeningRoom` (Model/SpindleEnvironment.swift) |
| Free | `SpindleEnvironment.studioItem` returns nil (Studio/StudioCatalog.swift) |
| Plates, day | `listening_room_cover.webp` (941 × 1672), `listening_room_portrait.webp` (1024 × 1536), `listening_room_landscape.webp` (1448 × 1086) in `App/Resources/Skin`, `RoomPlates.listeningRoomSizes` |
| Plates, After Hours | `listening_room_after_hours_cover.webp`, `_portrait.webp`, `_landscape.webp`, same sizes (`RoomPlates.afterHoursSizes`). The upright and wide plates are framed from the bottom with a bounded 1.2 zoom (`RoomPlates.afterHoursFraming`), so the worktop edge (39% and 42% down in the pictures) lands near 27% and 30% of the screen, above the crate and machine; the cover plate fills from the top |
| Plate choice | By the space's aspect (`RoomPlates.shape(for:)`): the cover screen takes the cover plate, the open Duo upright the portrait, wide the landscape; decoded at the drawn size (`Skin.plate`) and the neighbouring plate warmed for the fold. `RoomPlateView` now honours a bundled room's own framing, as it did a personal room's |
| Stationery | `listening_room_stationery.webp` (1254 × 1254): `RoomStationery`, at 0.16 over parchment, flat parchment with Increase Contrast or Reduce Transparency |
| Thumbnail | `RoomThumb.image(_:)`, 240 px from the wide plate |
| Crate | `crate_walnut` (Spindle's own walnut grain, a match for the website's) |
| Light | `StageLighting`: day, warm key from the right (800), amber fill (150), shadow 0.40; After Hours, a lower warmer key (745), less fill (125), stronger neutral rim (255), shadow 0.47, room 0.83. Starting points for tuning on the Duo |
| Look (type, colours) | `RoomAppearance.listeningRoom` (Model/RoomAppearance.swift), handed down as `\.roomAppearance` by `onTable(_:matched:)` |
| Match room appearance | `AppSettings.matchRoomAppearance` (UserDefaults `matchRoomAppearance`, default on), shown in Settings › Look › Room when the chosen room has a look |
| Fonts | `App/Resources/Fonts` (`LibreBaskerville-Regular/Italic`, `DMSans-Regular/Bold`, `IBMPlexMono-Regular`, SIL OFL 1.1 licences beside them), registered in `UIAppFonts` |
| Lettering | `InkStyle.listeningRoom` ("Listening Room serif"): free in the tape editor's Lettering list, per side |

Off, the room keeps its photographs, light and walnut crate, with the ivory-on-wash table
ink the other photographed rooms use (`tableSurface(matched:)`), and every themed view
below falls back to exactly what it drew before.

## Now playing and model labels: source inventory

Every player has a photographed face (`face_<id>.json`), so the faces are `PhotoFace`;
`PlayerFace` (the drawn face) is the fallback if a photograph were missing and uses the
same strip views. All windows come from one place, `SourceStrip` → `TrackStrip` /
`TunerDial` / `ExpandedNowPlaying`, keyed by `PlayerModel.display`.

| Source | Kind | Players | Room look |
| --- | --- | --- | --- |
| `TrackStrip` `.maskingTape` + `IndexCardLine`, `TrackTime` | A: ivory printed card | P-100, P-110, P-120, P-130, P-140, P-150, P-160, P-170, P-180, P-210, B-300, B-310, B-320, D-410, S-85, D-82, T-94 | Cream card #F8F3EB, song DM Sans Bold in #302C24, who it's by DM Sans in #656356, number Plex Mono in deep olive, time Plex Mono, progress sage. A tape lettered by hand (ballpoint, felt-tip) keeps its hand. |
| `TrackStrip` `.vfd` | B: dark lit fluorescent | B-330, D-400, D-420 | Glass #171C17, Plex Mono in pale luminous sage #D2E0B3, less bloom, progress #B5BE90. Upper case as the source sets it. |
| `TrackStrip` `.lcd` | D: grey LCD (reflective) | P-190, P-200, B-340 | The LCD's own glass kept (the machine's), Plex Mono in #302C24, progress olive. |
| `TunerDial` digital (`.vfd`, `.lcd`) | B / D radio readout | B-330 (radio) | Frequency, station and on-air line in Plex Mono; VFD glass and glow as above. FM / ST / RDS / MHz legends kept. |
| `TunerDial` analogue | Printed dial behind glass | B-310, B-320 (radio) | Unchanged: the dial's printing is the machine's. |
| `ExpandedNowPlaying` (Settings › expanded ribbon) | Software readout on the dark plate | Any player with the expanded ribbon | Song DM Sans Bold parchment, who it's by DM Sans #D2C8B7, number sage-light Plex Mono, times Plex Mono, waveform's played part sage-light. |
| `ScrubLine` (drag across a window) | Software overlay | All windows | Progress in the window's role colour, time bubble in Plex Mono. |
| `TapeCounter` / `DigitWheel` | C: mechanical counter | P-150, P-170, D-400, D-410, D-420 (and the strip's compact counter when wide) | Protected: wheels, digits, reset and geometry unchanged. |
| `PlateInstrumentsView` | Meters and counters on the photographed plate | Players with `instruments_<id>.json` | Protected (hardware). |
| `FunctionSwitch` TAPE / RADIO, `AMSRocker` SKIP | Panel legends | All | Protected (modelled hardware printing). |
| `CassetteBay` door marker SIDE / FWD | Printed on the door | Drawn faces | Protected (printed on the machine). |
| `PhotoFace.header` model label | Printed on the table | All | "SPINDLE P-100" DM Sans Bold 13.5 pt, tracking 1.2; "Hotline · 1979" DM Sans 11.5 pt, tracking 0.5 (name no longer forced to capitals). |
| `PlayerFace.FaceHeader` | Engraved on the drawn machine | Drawn faces | Protected. |
| `PlayerObject3D` rating plate | Printed on the 3D machine's back | 3D | Protected. |
| Now playing key | Round key in the control column | 2D with the bar out of the way | Same round face as the other column keys. |
| Folded portable with no bar showing | E: no bar | P-100, P-180 folded, etc. | No bar added; the drawer key and model label take the look. |
| `RunningText` | Marquee in digital readouts | B-330 radio | Reduce Motion now stands it still with an ellipsis (VoiceOver reads it whole). |

Shelf (`CatalogView`): the selected tape's name as a Libre Baskerville heading (27 pt, scales
with Dynamic Type), the dense row in DM Sans Bold, details in DM Sans, the TAPES /
PODCASTS tabs in DM Sans Bold with a sage-light mark. Settings, the editor and other
system sheets keep iOS's own type and controls.

Not changed by the look: Lock Screen and Dynamic Island, the machines' faceplate
printing, tape labels and their lettering, cover art, track names (never re-cased by the
look), J-cards and exports.

## Creative sheets (paper)

With a room look on, `roomStationery(title:)` sets a sheet on the room's paper: parchment
page, light controls for that sheet only (`.environment(\.colorScheme, .light)`, never
the app's own setting), olive accents, the title as a Libre Baskerville heading in the bar.

- Tape editor: the page, and the live preview strip on cream with olive part chips and
  ink keys. Every option, the preview, undo and redo, the prompts, pickers and Save /
  Cancel are as they were; the tape is drawn exactly as always.
- Player catalogue (Settings › Player): each machine's name and year in DM Sans Bold, its
  features in DM Sans; the list stays iOS's own. Settings itself is unchanged.
- The booklet and liner notes stay as they are: their pages are the printed objects, on
  the dark felt they've always had.

## Just Listen

The opened Duo's header has a headphones key (Just Listen) beside Settings. It hides the
tapes' pane (kept alive, with its search and the tape it was on), leaving the room and
the same live machine; the header's keys step aside. "Your tapes" at the pane's top edge
(VoiceOver: "Leave Just Listen") or a tap on the empty table brings everything back. It
never touches playback, volume or the tape. Folding rebuilds the layout without it,
sending the app to the background ends it, and Reduce Motion takes the fade away.

## Unfolded and folded

The opened Duo already draws one backdrop behind both panes (`Backdrop` →
`CatalogBackground` → `RoomPlateView`), so the crate and the machine share one walnut
desk with no seam. The folded player takes the new cover plates. Shadows and light come
from each room's `StageLighting` once, through `StageLook`, as before.

## Known exceptions

- Navigation titles in sheets (Settings, the tape editor) stay in the system font: they're
  standard iOS bars, and changing them would mean a global appearance override.
- Window type sizes are fixed, as before (the windows are a fixed height); the shelf's
  heading and rows scale with Dynamic Type.
- The lettering preset is one serif (Libre Baskerville) for the title; a paired serif
  and sans would need the label renderer to take two fonts per line.
