# The Listening Room

A free room (stored as `listeningRoom`) with an optional matching look: the Spindle
website's warm walnut listening lounge in late afternoon light, Cormorant Garamond
headings, DM Sans for functional text and IBM Plex Mono for numbers. No Studio item, no
purchase, no hidden prerequisite: it's chosen in Settings › Look › Room like Analog
Studio, and it stays chosen offline, after relaunch and whatever Studio's state.

`scripts/check_listening_room.py` checks the source (free, listed, plates and fonts in
the app with the sizes and names the code uses, the reference pictures left out, the
setting stored, colour contrast); the Build IPA workflow runs it.

## Where it lives

| Part | Source |
| --- | --- |
| The room (name, subtitle, table, plates, crate wood, light, new mixtape shell) | `SpindleEnvironment.listeningRoom` (Model/SpindleEnvironment.swift) |
| Free | `SpindleEnvironment.studioItem` returns nil (Studio/StudioCatalog.swift) |
| Plates | `App/Resources/Skin/listening_room_portrait.webp` (1024 × 1536) and `listening_room_landscape.webp` (1448 × 1086), `RoomPlates.listeningRoomSizes`; picked by the space's aspect (`RoomPlates.shape(for:)`), decoded at the drawn size (`Skin.plate`) |
| Thumbnail | `RoomThumb.image(_:)`, 240 px from the wide plate |
| Crate | `crate_walnut` (Spindle's own walnut grain, a match for the website's) |
| Light | `StageLighting` for `.listeningRoom`: warm key from the right, amber fill, soft shadows |
| Look (type, colours) | `RoomAppearance.listeningRoom` (Model/RoomAppearance.swift), handed down as `\.roomAppearance` by `onTable(_:matched:)` |
| Match room appearance | `AppSettings.matchRoomAppearance` (UserDefaults `matchRoomAppearance`, default on), shown in Settings › Look › Room when the chosen room has a look |
| Fonts | `App/Resources/Fonts` (`CormorantGaramond-Regular/Italic`, `DMSans-Regular/Bold`, `IBMPlexMono-Regular`, SIL OFL 1.1 licences beside them), registered in `UIAppFonts` |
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
| `NowPlayingButton` NOW / HIDE | Software drawer key | 2D with the bar in the drawer | DM Sans Bold, parchment, sage-light when open. |
| Folded portable with no bar showing | E: no bar | P-100, P-180 folded, etc. | No bar added; the drawer key and model label take the look. |
| `RunningText` | Marquee in digital readouts | B-330 radio | Reduce Motion now stands it still with an ellipsis (VoiceOver reads it whole). |

Shelf (`CatalogView`): the selected tape's name as a Cormorant heading (27 pt, scales
with Dynamic Type), the dense row in DM Sans Bold, details in DM Sans, the TAPES /
PODCASTS tabs in DM Sans Bold with a sage-light mark. Settings, the editor and other
system sheets keep iOS's own type and controls.

Not changed by the look: Lock Screen and Dynamic Island, the machines' faceplate
printing, tape labels and their lettering, cover art, track names (never re-cased by the
look), J-cards and exports.

## Known exceptions

- Navigation titles in sheets (Settings, the tape editor) stay in the system font: they're
  standard iOS bars, and changing them would mean a global appearance override.
- Window type sizes are fixed, as before (the windows are a fixed height); the shelf's
  heading and rows scale with Dynamic Type.
- The lettering preset is one serif (Cormorant Garamond) for the title; a paired serif
  and sans would need the label renderer to take two fonts per line.
