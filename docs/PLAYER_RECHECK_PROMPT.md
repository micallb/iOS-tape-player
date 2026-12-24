# ChatGPT prompt: recheck every player

Paste the block below into a fresh ChatGPT chat (a model that can browse and make images).
Attach a screenshot of each player in Spindle, 2D and 3D, where you have one, starting with
the Hotline's side. ChatGPT ends by handing back a prompt for Claude Code.

```
I'm building Spindle, an iPhone cassette-player app. It shows 23 portable players, boomboxes and home decks you can play tapes on, in 2D and in 3D. I need you to recheck every one of them properly: what each machine really is, how it's built and works, and whether the pictures and numbers the app uses are right. Then give me a prompt for Claude Code that fixes every player.

HOW A PLAYER IS BUILT IN THE APP (so you know what can be wrong)
- 2D: face_<id>.png is a straight-on studio photo of the front with the cassette window (and any front key row) in flat #FF00FF, which the app cuts out and fills with a live cassette and working keys. keys_<id>.png is the transport keys on their own.
- 3D: the front photo's outline is extruded to the machine's depth. The sides, top, bottom and back are NOT photographed yet: they are plain material in the body colour, so any machine whose sides or top carry keys, wheels, jacks, a hotline button or a two-tone finish looks wrong from those angles. The keys are placed from a table: in a slot on the front, along the top, or on "bumps" down one side. The cassette door hinges from one edge and opens to an angle; the tape rides in the door or stays on the spindles. Depth is a fraction of the machine's width or height.
- Example of what's wrong: the Hotline (based on the 1979 Sony TPS-L2) seen from its right side in 3D shows four huge blocky keys sticking far out of a flat grey slab. The real machine's keys, their size, how far they stand proud and the finish of that side look nothing like that.

THE 23 PLAYERS, AND WHAT THE APP HAS FOR THEM NOW
Spindle copies each real machine's shape, materials, colours and layout, never its brand names or logos. The last three are Spindle's own original designs (no real machine): judge them from my screenshots and make them consistent and believable.
Columns: id · name in the app · year · type · real machine it's based on · door hinge · tape carried by · transport keys in order · keys on · depth
- hotline79 · Hotline · 1979 · portable · Sony Walkman TPS-L2 · right · transport · play, ff, rew, stop · right side · 0.33
- pocket81 · Pocket II · 1981 · portable · Sony Walkman WM-2 (silver) · bottom · transport · rew, ff, play, stop · front slot · default
- ten83 · Ten · 1983 · portable · Sony Walkman WM-10 · bottom · transport · stop, rew, play, ff · front slot · 0.24
- gold83 · Gold Drive · 1983 · portable · Sony Walkman WM-DD · bottom · transport · stop, rew, play, ff · front slot · 0.40
- sports84 · Sports · 1984 · portable · Sony Sports Walkman WM-F5 · left · transport · stop, rew, play, ff · front slot · default
- fieldpro84 · Field Pro · 1984 · portable · Sony Walkman Professional WM-D6C · top · transport · rew, play, ff, stop, pause · front · 0.42
- mirror85 · Mirror · 1985 · portable · Aiwa HS-P02 · bottom · transport · stop, rew, play, ff · front slot · default
- reporter80 · Reporter · 1980 · portable · Sony TC-D5M · top · transport · rew, ff, play, stop, pause · front slot · 0.29
- titanium89 · Titanium · 1989 · portable · Sony Walkman WM-DD9 · bottom · door · rew, play, ff, stop · front slot · 0.40
- slim91 · Slim · 1991 · portable · Panasonic RQ-S series · bottom · door · rew, play, ff, stop · front slot · 0.19
- clear98 · Translucent · 1998 · portable · Sony Walkman WM-EX series (translucent blue) · top · transport · stop, rew, play, ff · top edge · default
- first87 · First · 1987 · portable · My First Sony cassette player · bottom · door · (drawn keys) · front · default
- playroom80 · Playroom · 1980 · portable · Fisher-Price 826 tape recorder · top · transport · stop, eject, play, rew, ff · front slot · default
- chrome80 · Chrome Blaster · 1980 · boombox · JVC RC-M90 · bottom · door · (front row) · front · default
- giant83 · Twin Giant · 1983 · boombox · Sharp GF-777 · bottom · door · (front row) · front · default
- street85 · Street · 1985 · boombox · Lasonic TRC-931 · bottom · door · (front row) · front · default
- bass93 · Bass · 1993 · boombox · Aiwa CA-series · bottom · door · (front row) · front · default
- dragon82 · Azimuth · 1982 · home deck · Nakamichi Dragon · bottom · door · (front row) · front · 0.67
- silver79 · Silver Deck · 1979 · home deck · Technics RS-M85 · bottom · door · rew, play, ff, pause, stop · front slot · default
- es88 · Reference · 1988 · home deck · Sony TC-K ES-series · bottom · door · rew, play, ff, stop, pause · front slot · 0.75
- s85 · S-85 Silver · 1985 · portable · Spindle original · left · door · play, stop, rew, ff · front · 0.27
- d82 · D-82 Component · 1982 · home deck · Spindle original · bottom · door · rew, play, ff, stop · front · 0.6
- t94 · T-94 Smoked Teal · 1994 · portable · Spindle original · bottom · transport · play, stop, rew, ff · front · 0.3

WHAT I NEED, ONE MACHINE AT A TIME (start with hotline79, wait for me to say "next")
1. Research. Look the real machine up (manuals, service manuals, museum and auction photos from several angles). Tell me your sources. Say plainly when something is a guess.
2. Spec sheet. Real outside size in mm (width × height × depth). The finish of every face: front, back, top, bottom, left, right (material, colour, texture, two-tone splits and where they fall). Every control and where it is: transport keys (count, order, legends or symbols, shape, size in mm, how far they stand proud, whether they latch), volume and tone wheels or sliders, jacks, switches, the hotline button, meters, handles, speaker grilles, belt clip, battery door. The cassette door: which panel opens, which edge it hinges on, how far it opens, and whether the tape lifts out with the door or stays on the spindles.
3. Audit. Compare your spec with the row above and with my screenshots. List every mismatch: the wrong hinge, key order or key side, wrong depth (as a fraction of width for portables, height for boomboxes, width for decks), keys too big or sticking out too far, missing side or top details, wrong colours.
4. Images, only where they're needed to fix a mismatch, each a separate image, using the same rules as the face photos: a museum-quality studio photo of a mint original, perfectly orthographic and straight on, soft light from the upper left, real materials (not CGI), flat pure #FF00FF background with no shadow, every brand name, logo, model number and trademark removed (keep functional markings like arrows, PLAY, VOLUME numbers, NORMAL/CrO2/METAL). Name them exactly:
   - side_right_<id>.png and side_left_<id>.png: the whole side face, height to match the front.
   - top_<id>.png, bottom_<id>.png, back_<id>.png: the same for those faces.
   - Any key that sits on a side or the top: paint the key itself #FF00FF on that face (as the front photos do with the window) and make sidekeys_<id>.png showing just those keys, straight on, in order, with #FF00FF gaps.
   - face_<id>.png or keys_<id>.png again, only if the existing one is wrong (say what was wrong).
5. Tell me anything you weren't sure about.

WHEN ALL 23 ARE DONE
Give me ONE prompt for Claude Code, in a single code block, that it can follow without seeing this chat. It should include:
- Repo micallb/iOS-tape-player, branch claude/project-thread-x3zhc6. The player data is in App/Sources/Model/PlayerModel.swift and PlayerMechanics.swift (door rect, hinge, angle, carry, key order, side key spots, spotSide, depth). The 3D build is App/Sources/Views/Deck/PlayerObject3D.swift. Images go in App/Resources/Skin, imported as the existing face_/keys_ files are (scripts and ASSETS.md say how).
- Each player's corrected values from your audit, as a table, with the evidence in a few words.
- Which new images exist, their names, and that the 3D body must use them on the right faces (side, top, bottom, back), with any side or top keys cut from them and made pressable the way the front keys are, sized and standing proud by the real millimetres, not the current oversized blocks.
- That every player is then checked in 2D and 3D from the front, each side, the top and the back, with the door opening and the keys pressing, and anything still off is listed rather than guessed at.
- That Claude Code must not run any GitHub Actions build without asking me first, because Mac minutes are metered.
```
