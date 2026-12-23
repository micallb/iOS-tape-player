# App-wide UX: the designer, Settings and one software language

Builds on the Listening Room work (1.29.88). `scripts/check_appwide_ux.py` checks the
source: every Settings preference still reachable and applied live, every designer
control in a workspace, a canvas that moves only on purpose, Expanded by default, 44-point
shared controls. The Build IPA workflow runs it.

## Design layer (Views/Support/DesignSystem.swift)

- `ChromeSpace` 4/8/12/16/24/32, margins 16 compact and 24 regular.
- `ChromeMetrics`: 44-point hit area, 48-point rows, 10 and 7 point corners, an 0.18 s
  ease-out for software transitions.
- `ChromeSymbol`: one symbol per meaning (undo, redo, designs, workspaces, Settings pages).
- `ChromeAccent`: the room's olive on paper or pale sage on dark where a room look is on,
  the app's accent otherwise.
- `IconButton` (labelled, 44 × 44, selected and disabled states, dims on press),
  `PressDim`, `SettingsNavRow`, `PercentSlider` (value read out as a percentage),
  `SettingsTile` (the real room or player picture with its name).
- RoomAppearance stays the authority for a room's colours and type; nothing overrides
  UIKit appearance globally, and machines, tape art and system sheets never use this.

## Now playing

`AppSettings.nowPlayingRibbon` starts as Expanded. A stored Compact or Expanded is read
back as before. Every earlier version saved all preferences on leaving Settings, so an
existing install's stored Compact can't be told apart from a choice and is kept. The
drawer stays as set; Expanded is how the bar looks when it slides out. The size control
now shows whether the bar is in the drawer or not.

## Settings

Root: the room and the player as picture tiles (each opens its picker), then six pages.

| Page | Holds |
| --- | --- |
| Your listening space | Room, Player, Match room appearance, crate and player shown 2D or 3D, crate material, Studio lighting, app icon |
| Display & controls | Now playing size, in the side drawer, drag to scrub, side keys in a drawer, layout, fold to play, unfold to pause, crate buttons when closed, light follows tilt |
| Playback & sound | Tape volume, auto reverse, mechanical sounds level, sound effects, key sounds suit the player, haptics, tape character, keep screen on, pocket mode |
| Music & library | Apple Music access, recording versions, backups |
| Spindle Studio | Studio's own page, as before |
| About & support | Version, tip jar |

The developer section stays compiled into the phone-test build only. The live effects
(deck, sound, light) stay on the root, which lives while Settings is open; values save
when Settings closes, as before. The player picker still applies with one tap and closes
Settings.

## Tape designer

A workbench: the canvas (`TapeCanvas`, Views/Editor/TapeWorkbench.swift) beside the
inspector when the open Duo is wide (about 58% of the width, at least 300 points each),
above it otherwise (42% of the height, 64% with Larger preview). One bar holds the
workspaces, Undo, Redo and Designs.

| Workspace | Canvas views | Inspector |
| --- | --- | --- |
| Cassette | Whole, Label, Window; side A or B | Title and artist; label and lettering (same label both sides, side, label, lettering, paper, lettering colour, palettes, readability, backing, side name and line, copy between sides); shell and hardware (shell, finish, condition, hubs, tape, window frame, screws, formulation name) |
| Case | Case, Front, Spine | Cover (designs, photo, crop, remove); case plastic, tint, tray, tray colour, spine text and colour |
| J-card | Front, Inside, Back | J-card design, accent, printed card, inside layout, dedication, liner notes; back panel layout, recorded, year, imprint, catalogue number |
| Contents | Songs, Cassette | Title and artist; length, side split, balance, original release and ChatGPT, each side's songs (delete, reorder); deck sounds |
| Designs (sheet) | | Use a saved look, save this one, copy another tape's, update, default, rename, delete |

- The canvas changes only when you pick a view, a side or a workspace. Edits, undo and
  redo never move it, and nothing flashes or is named on the canvas.
- The back panel fits the canvas rather than scrolling at full height.
- Cancel asks "Discard your changes to this tape?" only when something changed.
- Choosing a label brings its lettering but never changes the shell or case; a saved
  Design can still dress everything at once, as one undo step.
- Palettes say what they set (this side's paper and lettering, the J-card accent, spine).
- Undo keeps the earlier grouping (one drag or run of typing is one step).

## Elsewhere

- Tape menu, one order: play or load, put in or take out, Edit tape, Liner notes, the
  tape's extras, Export, Rewind, Delete (which asks first).
- The table's round keys keep their 38-point look with a 44-point place to tap; the sound
  preview key in Sound effects too.

## Known gaps

- Not reworked in this pass: the record-a-tape flow, Apple Music search, mixtape builder,
  podcasts, radio stations, cover cropper, Studio upsell, exports, journal and tip jar
  keep their existing screens; they already use native lists and sheets.
- The designer has no pinch-to-zoom on the canvas; Label and Window are the close views.
  There's no "View spine" hint when a field changes a face not on show.
- Undo is not yet split into named transactions per control.
- Nothing here has been tried on a phone or simulator; the build is the first compile.
