# App-wide UX: the designer, Settings and one software language

The second-stage UX plan (`APPWIDE_DESIGN_SYSTEM_AND_UX_ARCHITECTURE_PLAN.txt`), on top
of the Listening Room work (1.29.88, 0fac8bd). Branch `claude/project-thread-x3zhc6`,
commits 5b4f48c to the latest. Nothing here has been compiled or run yet: the Build IPA
workflow is the first compile, and it runs the unit tests on a simulator.

## How it's checked

- `scripts/check_appwide_ux.py` (source, run by the build): every Settings preference on
  a page and applied live; every designer control in a workspace module; the canvas moves
  only on purpose; named undo steps with no timer; View spine hints; Expanded default and
  its responsive height; in-place status on the secondary screens; 44-point targets.
- `App/Tests` (the SpindleTests target, run by the build on the newest iPhone simulator
  before packaging):
  - `EditorHistoryTests`: picks, typing runs, field changes, undo/redo, redo cleared,
    bounded history, whole-draft restore, what each change to a tape is called.
  - `EditorViewpointTests`: the canvas invariant (no edit changes the view; offers only a
    face the workspace has and isn't showing), the workbench split (wide, upright, small,
    large text), every workspace has views and controls.
  - `SettingsTests`: Expanded with nothing stored or an unknown value, a stored Compact
    kept, a restore without the setting reads Expanded, save and reload, the first-launch
    room, six pages in order, every saved preference on exactly one page; the expanded
    bar's height.
  - `DesignSystemTests`: 44 and 48 point targets, the spacing steps, the corner radii,
    meaning never by colour alone, one symbol per action.
- `scripts/check_listening_room.py` and `scripts/check_studio_isolation.py`, unchanged.

## Design layer (Views/Support/DesignSystem.swift)

- Tokens: `ChromeSpace` 4/8/12/16/24/32 (margins 16 and 24), `ChromeMetrics` (44-point
  targets, 48-point rows, 10 and 7 point corners, 0.18 s ease-out), `ChromeType` (page,
  sheet and section titles, body, secondary, control, tabular numbers, all Dynamic Type),
  `ChromeRole` (primary, secondary, disabled, read-only, focus, selection, success,
  warning, destructive, each with a symbol so colour never carries meaning alone),
  `ChromeSymbol` (one symbol per meaning; Close, Cancel, Done and Back kept apart).
- Accents: `ChromeAccent` (room olive or sage, the app's accent otherwise) and
  `TableAccent` (the tabletop's: room sage, or the crate's orange as one token).
- Components: `IconButton`, `ActionButton` (primary, secondary, quiet, destructive; busy
  takes no second tap), `BottomActionBar`, `PressDim` (dims and 0.98 scale; dim only with
  Reduce Motion), `SettingsNavRow`, `PercentSlider`, `SettingsTile`, `FlowRow`,
  `EmptyStateView`, `StatusRow` (working with real progress and Cancel, done, info, a
  problem with what to do and Try again), `LabeledField`, `Swatch` (ring and check when
  chosen, lock where locked, name read out), `Toast`.
- RoomAppearance stays the authority for a room's colours and type. Nothing overrides
  UIKit appearance globally; machines, their printing, tape art and the system's own
  sheets (Photos, Files, share, StoreKit, permissions) never use this layer.

## Now playing

- `nowPlayingRibbon` reads Expanded whenever no size is stored or the stored value is
  unknown, at launch and after a restore. A stored Compact or Expanded is kept.
- Migration note: every earlier version saved its Compact default on leaving Settings, so
  an existing install's stored Compact can't be told from a real choice and is kept. No
  stored setting is rewritten.
- The drawer stays as the listener set it; Expanded is how the bar looks when it slides
  out, or under the machine when the keys aren't in a drawer. It keeps the full 150
  points its art, song, waveform and times need.
- Exceptions, said in Settings: with "In the side drawer" off, the bar sits under the
  machine at its compact size to leave the machine its room, and the 3D player keeps its
  own compact bar. The radio
  shows its tuner in the same bar. Just Listen keeps its minimal controls.

## Settings

The root lists six pages from one `SettingsRoute` list, under the room and player picture
tiles, with an optional search that also finds old names (Look, Deck, Tape character…).

| Page | Holds |
| --- | --- |
| Your listening space | Room, Player, Match room appearance, crate and player 2D or 3D, crate material, Studio lighting, app icon |
| Display & controls | Now playing size, in the side drawer, drag to scrub, side keys in a drawer, layout, fold to play, unfold to pause, crate buttons when closed, light follows tilt |
| Playback & sound | Tape volume, auto reverse, mechanical sounds level, sound effects, key sounds suit the player, haptics, tape character (local files only, said), keep screen on, pocket mode (battery, said) |
| Music & library | Apple Music access, recording versions, backups (in-place status, restore confirms first) |
| Spindle Studio | Access, Restore Purchases (in-place status), what's included, listening journal |
| About & support | Version, tip jar (says a tip unlocks nothing) |

The developer section stays compiled into the phone-test build only. Live effects stay
on the root while Settings is open; values save on closing, as before. The player picker
still applies with one tap and closes Settings.

## Tape designer

A workbench: the canvas (`TapeCanvas`) beside the inspector on the open Duo held wide
(about 58% of the width, 300 points or more each), above it otherwise (half the height
upright on the open Duo, about two fifths on the cover screen, 64% with Larger preview,
stacked and smaller with large text). One bar holds the workspaces, Undo and Redo (named,
with labels where there's room) and Designs. While typing, the keyboard offers View
preview and Done. The code: `TapeEditor.swift` (shell, layout, history, Designs),
`TapeEditor+Cassette`, `TapeEditor+Packaging`, `TapeEditor+Contents` (one inspector per
workspace), `TapeWorkbench.swift` (canvas), `EditorHistory.swift` (named steps),
`EditorViewpoint.swift` (canvas rules and layout).

| Workspace | Canvas views | Inspector |
| --- | --- | --- |
| Cassette | Whole, Label, Window; side A or B | Title and artist; label: same label both sides, side, label, lettering, readability, then under "Paper, colours and side words": paper, lettering colour, palettes, backing, side name and line, copy between sides; shell swatches, finish, condition, then under "Hubs, tape, window and screws": hubs, tape, window frame, screws, formulation name |
| Case | Case, Front, Spine | Cover (designs, photo, crop, remove); case plastic, tint, tray, tray colour, spine text and colour |
| J-card | Front, Inside, Back | J-card design, accent, printed card, inside layout, dedication, liner notes; back panel layout, recorded, year, imprint, catalogue number |
| Contents | Songs, Cassette | Title and artist; length, side split, balance, original release and ChatGPT, each side's songs with its running time against the side's room (delete and reorder, each one undo step); deck sounds |
| Designs (sheet) | | Each saved look drawn live on this tape; Use, save this look, copy another tape's, update, default, rename, delete |

- The canvas shows the object at about four fifths of its space and changes only when you
  pick a view, a side or a workspace. Edits, undo and redo never move it. When an edit
  changes a face this workspace has but isn't showing, a small hint offers to show it
  ("Spine changed · View spine"); nothing jumps or flashes.
- Pinch to zoom (up to 3×) and drag while zoomed on the flat views; Fit puts it back, and
  a new view starts whole. VoiceOver zoom does the same.
- Undo and redo are named steps with no timer: a pick, a Design, a palette, a reset, a
  copy or a label choice is one step under its name; a run of typing in one field, or one
  colour drag, is one step, ended by another field, an action or putting the keyboard
  away. Undo plays no sound and never changes the workspace or view.
- Cancel asks "Discard your changes to this tape?" (Discard changes or Keep editing) only
  when something changed; fitting the length on opening doesn't count.
- A label choice never changes the shell or case; a saved Design dresses everything at
  once, as one step. Palettes say what they set.

## Fixes from MB's notes on 1.29.91

- The P-140 Sports door hangs from its right edge (the hinge on the body), so it swings
  open from the left, in 2D and 3D.
- The expanded now playing bar keeps its full 150 points again: at 120 the times sat
  below the bar and spilled out of it.
- The designer's Case view gives the 3D case an upright box as tall as the canvas, so
  the whole case shows, centred, in a wide, short canvas.
- Crop the cover leaves room under the square for the zoom row and the hint.
- Settings' room and player tiles are two buttons that each open their own page (two
  links in one row opened the player for either tap).
- Analog Studio and Midnight Hi-Fi are no longer offered. A stored choice of either, an
  unknown room and the Studio fallback all read as The Listening Room, the new standard
  room. A personal room that borrows their light keeps it, and still shows it.
- In the designer, every Studio-only part says so where it is ("… need Spindle Studio, a
  one-time purchase"), with the Studio mark, and tapping that note or any greyed-out
  option opens the Studio sheet. Unlocked, none of it shows.

## Fixes from MB's screen-recording review of 1.29.92

High:
- Controls in reach: no button sits in a top bar any more. Every sheet's Cancel, Done,
  Close, Next and the like are in a bar at the bottom; Settings' Done too. The player's
  Tapes, Just Listen and Settings buttons are a rail down the right edge, below the
  camera; the side drawer's edge starts below that rail, so a swipe and a tap never
  compete. The crate has a "Back to the player" button at the foot of its rail.
- The tape card has one Play button that never wraps (Load & play and Load were two
  names for nearly the same thing; putting a tape in without playing stays in its menu).
  The page icon beside it is now "Liner notes" in words.
- The tape editor's Cancel, Undo, Redo, Designs and Done are one bar pinned at the
  bottom, outside the scrolling; the workspaces sit between the tape and its controls;
  the controls are the editor's one vertical scrolling list (the J-card inside no longer
  scrolls inside it).
- The J-card's Back is the outside unfolded (back panel, spine and front), about as wide
  as it's tall, fitted whole. Contents › Songs is the inside panel as it prints, fitted
  whole. Both are scaled to the canvas, so neither runs past the screen.
- Edit tape and making a new tape open full screen, with no drawer to drag half shut and
  no margin of the table round it (that margin was the gap on the closed Duo).

Medium:
- Match room appearance reads "Use the room's type and colours", says On or Off, and
  says it never changes the crate, the Studio light or the tapes.
- New installs: Fold to play off; Auto reverse plays side B, then stops; hiss 25%, wow
  and flutter 5%; key sounds suit the player on (it's real: each player's key sounds
  are pitched and levelled for it). Installs that already stored a value keep it.
- Moving the mechanical Level slider plays a key sound at the new level when you let go;
  switching a sound effect on plays it.
- The label maker letterings (black and red) are gone; a tape that used one reads as
  Typewriter. Typewriter, Rub-on letters, Precision print, Ballpoint and Felt tip are as
  they were.
- The Listening Room lettering is the system serif at a medium weight, slightly
  smaller, with a little more spacing.

Low:
- "Crate buttons when closed" is gone: they're always down the side.
- "Tape EQ" is gone from Settings: every tape is Type IV metal, whose curve is nearly
  flat, so the switch changed nothing you could hear. The EQ stays on underneath.

Not changed, as asked: the P-100 player after the permission prompt, and the
Typewriter, Rub-on, Precision print, Ballpoint and Felt tip letterings. The drawn
fallback face (used only when a player has no photo) still has its two buttons in its
own header.

## MB's change list for 1.29.94

1. The Listening Room serif is Libre Baskerville (SIL OFL), for the lettering and the
   room's headings, in place of Cormorant Garamond and New York.
2. Players drawn without a photo have Settings, the tapes and Just Listen in the same
   right-hand column as every other player, not in their top strip.
3. The slide-out drawer is gone. Every control is a round key in one column down the
   right edge: Settings, the tapes, Just Listen, then (opened Duo) search, record, the
   four crate views and sort, then the machine's keys when they aren't on its face, and
   the now playing key, which brings the bar up over the foot of the face.
4. Settings is the top key, the tapes below it.
5. The 3D tape. Git history shows no version that switched to it by itself: the 3D view
   of the loaded tape was the crate's "Cassette, J-card and booklet" view, and on the
   opened Duo the switcher for it sat at the top of the tapes pane, squeezed to nothing
   once the pane got narrow (layoutPriority(-1), Dec 15, f29cd92); the 3D crate also
   stopped being the default that day (b8ae522). Now, on the opened Duo, a tape put in
   and played comes up in 3D on the left screen, once per tape; the crate is a key away.
   Settings › Display › Show the playing tape in 3D turns it off.
6. Hints (take the tape out, turn the 3D player, the 3D case, crop, reorder a mix, turn
   a label) show once each. Settings › Display › Show hints again brings them back.
7. A tape played from the crate starts at the very start of side A, at once. Settings ›
   Playback › Pick up where the tape stopped restores the old way. Picking a song still
   plays that song.
8. Unfolding closes the cover screen's crate sheet, so no faded second crate is left
   over the open layout; the layout rebuilds from the open rules.
9. The J-cards (front strip, back panel, inside, liner notes) are set in the app's type:
   a semibold title, the artist in tracked capitals, side labels in the accent,
   monospaced figures, hairline rules and even margins. Studio families keep their own
   curated designs; the tape's chosen lettering still writes the words where asked.
10. More room between a pulled spine and the title under it.
11. The tape in the player has an "In player" tag on its spine (and on its case), with
    the spine's print moved over for it, in place of the orange dot.
12. Play, Liner notes and More are one height (ChromeMetrics.pairedHeight, 48), drawn
    alike.
13. A long press on a spine never moves the cover screen's crate sheet; it steps down
    only when a tape is dragged to the shelf's foot.
14. The tape menu: Play, Rewind to start of side A, Take out of the deck (or Put in the
    deck); Liner notes, Customize tape, Imagine the original; Export; Delete tape, apart.
15. A round More key beside Play and Liner notes opens the same menu.
16. On the opened Duo, sort, record and the crate views are in the control column.
17. With the keyboard up the designer's own bar steps aside; View preview and Done typing
    sit on the keyboard once each, as real buttons.
18. The designer's place is kept: switching apps no longer rebuilds the layout (the fold
    is only measured while Spindle is on screen), and on going to the background the
    draft, the tape as opened, the workspace, the view, the side and the open sections
    are saved; if iOS ends Spindle, the designer opens again as it was. Undo steps
    survive a trip away; after iOS ends Spindle the edits are kept, the steps start afresh.
19. Every sheet and pane has a round close key in its lower-right corner, and its main
    action (Add, Use this crop, Next, Use this room) as a full-width filled button.
20. Doors: the P-170 tilts down from its bottom edge; the P-190's lid hangs from the
    controls' edge. The others were checked against the hinges and latches in their
    plates and kept as they were; none of them has been seen on a phone yet.
21. What shows through a door opening is trimmed to the body's outline, so no square
    corner of the bay shows past a rounded body (the P-180, and any other).
22, 23. On every player the cassette is one whole tape seated in its well, the same size
    before, while and after the door moves; only the door moves in front of it.
24. Settings › Display › Just Listen fills the screen (off by default).
25. Settings and every other pane cover the whole screen (full-screen panes), so no room
    shows round their edges. The cover screen's crate keeps its half-height sheet, which
    it needs for carrying a tape to the player.

## After 1.29.96

- A design survives a fold or unfold. Folding rebuilds the screens for the other display,
  which closed the designer (MB lost a design after an Apple Music import). Now, when the
  designer goes off screen without Save or Cancel, it keeps its place (draft, tape as
  opened, tab, view, side, open sections), and the new screen opens it again: beside the
  player when opened, in the shelf when folded. A designer that's still open (only covered
  for a moment) is never opened twice. Undo steps start afresh after the rebuild.
- Settings › Display › Control column: drag the column's keys into any order and switch
  off the ones you don't use; "Put them back as they came" restores today's order.
  Settings always stays. Hiding the player keys puts them beside the machine, and hiding
  Now playing puts the bar under it, so nothing becomes unreachable.

- Shelf order can be set by hand: carry a tape from the crate onto another tape's spine
  and it goes there (a lit line shows where), or use Sort › Arrange the shelf for a list
  with drag handles. Either switches the crate to shelf order.
- Another app's recording (dictation, a voice memo) pauses a tape, as music apps do, and
  it carries on afterwards. File tapes already took the audio for themselves; Apple Music
  tapes took it as mixable, so iOS only turned them down. They now take it for
  themselves too; if that ever stops the Apple Music player outright on a phone, Spindle
  goes back to mixing there and keeps playing. Spindle also pauses when iOS asks mixable
  audio to fall silent. Needs a phone test.

## Route table

Surface: T tabletop, W paper workbench, S native sheet or form, H hardware (the machine
itself, left as it is). States: E empty, L loading, X error with what to do, O offline,
K locked, S selected.

| Route | Surface | Shared parts | States | Notes and exceptions |
| --- | --- | --- | --- | --- |
| Deck (2D photographed, 3D) | H, T | table keys 44 pt | O (offline mark, grows with text) | Machines, labels and mechanics unchanged |
| Control column | H, T | Round keys down the right edge | | Settings, tapes, Just Listen, crate keys (opened Duo), the machine's keys, now playing |
| Now playing (compact, expanded, radio) | H | skip keys 44 pt, function switch 44 pt | O, radio | Expanded height follows the space |
| Just Listen | T | Leave Just Listen key | | Explicit exit, nothing trapped |
| Crate: rack, cases, list, podcasts | T | rail keys 44 pt, TableAccent | E (new tape card, podcasts), no results with Clear, O (dimmed tapes) | Drag and 3D picking untouched |
| Tape menu | S | one order | | Play or load, put in or out, Edit, Liner notes, extras, Export, Rewind, Delete (asks) |
| Tape case viewer and J-card reader | T | large bordered keys, 44 pt close | L | Keeps how it's being looked at across edits; Reduce Motion turns the card over at once |
| Booklet | T | page keys, page n of N | | Swipe, tap or VoiceOver adjust to turn |
| Now playing tracklist | T | | | |
| Radio stations | S | 44 pt rows, selected read out | X (stream address) | Add and delete as before; the tuner and display untouched |
| Record a tape | S | FlowRow | | Four starts first, More ways after; every route kept |
| Imported songs picker | S | count and running time | E | |
| Music library picker | S | count, Record N tapes | L, access denied | |
| Apple Music search | S | scope chips 44 pt, CatalogRow | L, E, no results, O with Try again, X | |
| Artist albums | S | | L | |
| Shared Apple Music link | S | FlowRow, StatusRow | L, X with Try again | Share extension's own screen is native UIKit (its message updated) |
| Mixtape builder | S | side times, tape needed, one Next | | |
| Podcasts and a show | S | EmptyStateView, StatusRow | E, L, no shows found, X, recording | One recording per episode |
| Tape designer | W | IconButton, Swatch, disclosures, View spine | K (Studio marks), readability | See above |
| Designs | W | live thumbnails | E | |
| Cover crop, room framing | S | zoom and reset together | | Image pipeline unchanged |
| Imagined original | S | three steps, ActionButton, StatusRow | X | Sends nothing by itself |
| Which tape? (package picker) | S | rows 48 pt | E, no match | Marks the tape waiting for ChatGPT |
| Exports | S | live preview, ActionButton, StatusRow | working with Cancel, X with Try again | The preview is the same view the file is drawn from |
| Settings root and pages | S | SettingsTile, SettingsNavRow, PercentSlider | | Search optional |
| Room picker, player picker, sound effects, crate material, lighting, app icon | S | checkmarks, Studio marks | K, S | One-tap player apply kept |
| Spindle Studio page | S | StatusRow | K, pending, X | |
| Studio sheet | S (gold kept to the mark and the one button) | StatusRow | L, unavailable with Try again, X | Real StoreKit price; nothing on launch |
| Listening journal | S | EmptyStateView | E, K | Clear confirms and says what goes |
| Backups | S | FlowRow, StatusRow | working, done, X | Restore confirms that it can't be undone |
| Tip jar | S | rows 48 pt | busy | App Store price; unlocks nothing |
| System sheets (Photos, Files, share, StoreKit, permissions) | native | | | Untouched |

## Tested and not tested

- Run here: the three source checks pass, and every changed Swift file's braces and
  brackets balance.
- Not yet run: the compile, the unit tests and every screen. The build runs both.
- Needs a real iPhone Duo, which can't be done from here: folded and unfolded, upright
  and wide, fold and unfold mid-edit, keyboard and rotation; VoiceOver, Dynamic Type up
  to the largest sizes, Increase Contrast, Reduce Motion and Reduce Transparency;
  all twenty-odd players in 2D and 3D with drawers on and off; large libraries, memory
  and speed; real purchases, restores and Ask to Buy; offline states.
- No screenshots were made: there's no simulator or device here, and the plan asks for
  none that aren't real.

## After 1.29.96: the liner notes and booklet screens

- **Songs / Case & booklet** is Spindle's own switch (`PaneSwitch`): one capsule track,
  equal halves with the same room each side of the words, the chosen half a filled pill.
  It no longer sits in the navigation bar, where the system drew its second half without
  the track or side room.
- **No clock or Wi-Fi over a pane.** Every pane hides the status bar, as the player does.
  The camera itself is the phone's hardware and stays; nothing is drawn under it (the songs'
  J-card no longer runs into the camera's column on the closed Duo).
- **Close lives in the right-hand column.** Every pane's close key is the first key of a
  right-hand column, the same 40-point round key as the player's column, with no halo. On
  the closed Duo it sits in the camera's own column, just under the camera. A pane's main
  action, if it has one, stays a full-width button at its foot.
- **The J-card and booklet reader** lies on a stitched felt mat over the table instead of a
  see-through black box. While it is open its own row (Read the booklet / Back to the
  J-card, Put it away) is the only row: the case's buttons and hint are not left showing
  faintly beneath it. The hint under the case sits below the case, never across it.
- **The tape in the deck** wears no badge. Its case stands a little out of the row in the
  rack, as a case you took a tape from is left (MB chose this).
- **Play, Liner notes and More** are 36 points tall round their words (44-point places to
  tap), and Liner notes gives way before More is pushed past the panel's edge.

## After 1.29.96: the ChatGPT design prompt

MB: the prompt only dressed a few things and every tape came out looking alike. It now has
two modes, chosen on the ChatGPT screen ("What ChatGPT makes"), kept between launches:

- **Designed for this tape** (the default). ChatGPT reads the music first (genres, eras,
  scene, mood, what the song titles share), sketches three directions from different angles
  and keeps the one most specific to this track list, with no fallback to the generic "album
  art and a plain title strip". Spindle's base stays on every tape: card stock with a fine
  grain, about 6% margins, one strong title over small spaced capitals, tabular numbers, one
  grid and at most three typefaces across front, inside, spine and shell label. The
  flourishes come from the music: palette, display type or hand lettering, layout, patterns,
  motifs, print textures and original illustration; the album art may be used as is,
  cropped, duotoned or left out. Real logos and trademarks, fake barcodes, misspelled text,
  lyrics and likenesses of real people stay banned.
- **Original release**: the prompt from before, unchanged.

Either way ChatGPT may also fill the cassette's own settings in a `look` block: the shell
and tape formulation for everyone, and while Studio is unlocked the hubs, shell finish,
screws, tape ribbon, window frame, case plastic and tint, tray, sounds, the formulation's
printed name and each side's name and line. The prompt offers only what this listener can
use, and `Imagine.applyLook` checks every value again on the way in: an unknown value is
left as it was, a Studio setting waits for Studio, a Studio shell is never taken from an
import, colours must be `#RRGGBB`, and words are trimmed to fit where they're printed.

## After the ChatGPT prompt: MB's annotated screenshots

This replaces what earlier sections say about drawers, the bar under the machine, keys
beside or below it, the pulled-out spine and "More ways".

- **Doors** open toward you on every player (`PhotoPlate.swing`, one opening for all).
  Reporter hangs from the knuckles along its top, Pocket II from the left (latch right).
- **One short control column**, the same for every player: Settings, Tapes (closed Duo),
  PLAY (which pauses), fast forward, rewind, STOP (which ejects once stopped), record and
  one menu for the views, sort and Just Listen (opened Duo), and Now playing. Seven keys
  closed and eight open, down from as many as thirteen; two fewer with no tape in. It always
  fits: the keys close up before any is cut off.
- **The player's keys** are always in the column in 2D and off in 3D unless "Player keys
  beside the 3D player" is on. The keys on the machines still work. The floating key rows
  are gone, and the now playing bar only comes out from its button.
- **The loaded tape's case** stands under the player, spine out, and leaves an empty slot
  in the crate.
- **Back and Close** never share a place: where the close key is outside the navigation
  stack (Settings), the pane draws both itself, Back under Close (`pushedPage()`). Every
  page pushed there needs it; `scripts/check_appwide_ux.py` checks.
- **Case, J-card and booklet** have one small row of keys and the rest of the pane. Upright,
  the player takes at most 44% of the opened Duo.
- **ChatGPT**: Make and Import are in the designer's bottom bar.
- **Record a tape** offers Apple Music, Files and Apple Podcasts. Mixtapes, your library and
  pasted links are inside Apple Music; songs already imported are inside Files.
- **No iOS plain or borderless buttons**: Button Shapes underlines them. Use `PressDim` for
  rows and `RowAction` for small text actions.
