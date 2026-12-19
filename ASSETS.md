# Spindle photoreal asset pack: prompts for ChatGPT

Spindle already draws every part itself, so it works with no images at all. Each image below
**replaces** one drawn part. The parts that move (reels, needles, keys, counter, door) stay
live, so the images only supply the surfaces. That's what keeps it photoreal without
looking like a dead screenshot.

## How to deliver

1. Generate each image with ChatGPT using the prompts below. Where a prompt says
   **Attach guide**, upload that file from [`docs/asset-guides/`](docs/asset-guides) with the prompt.
2. Save each result with the **exact filename** shown in the heading (PNG or JPG are both fine).
3. Zip them all and send me the zip, either attached in chat or committed to the repo as
   `skin-src/assets.zip`. I'll run `python3 scripts/import_skin.py skin-src/assets.zip`,
   which keys out the magenta, crops, resizes and lines everything up with the animated parts.

You don't need all of them. Any image you skip keeps the drawn version.
**Priority order:** `shell_smoke`, `label_classic`, `hub`, `tape_pack`, `deck_silver`,
`key_up`, `key_down`, `vu_face`, `backdrop`, then the rest.

---

## Paste this first (style lock)

Start a fresh ChatGPT chat and paste this once before the individual prompts, so every image
shares the same camera, light and level of realism:

> For every image in this conversation: real product photography of 1980s Japanese consumer
> audio hardware, shot by a professional studio photographer. **Perfectly orthographic,
> straight-on front view**, with the camera exactly perpendicular to the surface: no perspective,
> no tilt, no visible sides. Lighting is one large soft key light from the **upper left** plus a
> faint fill: soft, even and physically accurate. Materials must look real, not CGI. Plastic has
> a faint injection-mould texture, tiny sink marks and slightly rounded edges. Metal has genuine
> brushed grain and microscopic scratches. Paper has visible fibre. Add a few believable
> imperfections (a speck of dust, a faint fingerprint smudge, light edge wear) but keep the
> object clean and desirable. **No text, numbers, logos, brand names or symbols anywhere** unless I ask.
> No hands, no props, no reflections of a room or camera, no depth-of-field blur, no vignette,
> no drop shadow. Wherever I say "magenta", use flat, perfectly uniform pure magenta
> **#FF00FF** with no gradient, noise or shadow. Avoid the glossy, over-smooth "AI render" look.
> Aim for something you could mistake for a scan of the real object.

---

## Cassettes

### `shell_smoke.png`: the cassette body (most important)
**Attach guide:** `guide_shell.png` · landscape 1536×1024

> Using the attached template for exact proportions and positions, photograph the **front half
> of an empty compact audio cassette shell** in **smoky translucent grey plastic**, seen
> perfectly face-on. Match the template exactly: the outer rounded rectangle, the trapezoid
> raised area along the bottom edge, and the five Phillips screws (four corners plus bottom
> centre) in the marked spots. The large label recess (the outlined rectangle) is **plain flat
> plastic, with no label on it**. The window opening and the two round hub holes must stay
> **solid magenta #FF00FF**, as must everything outside the cassette. **No reels, tape or hubs
> inside**: the shell is empty. Tiny moulded ribs along the top edge, two small write-protect
> notches at the top corners, subtle mould parting line around the edge. Fill the frame with
> the cassette, with a thin magenta margin.

Then make variants with the same prompt, changing only the plastic. Keep identical framing:

| File | Plastic |
|---|---|
| `shell_black.png` | solid glossy black |
| `shell_clear.png` | crystal-clear transparent (render the plastic as clear with soft grey edges; inside stays empty) |
| `shell_white.png` | solid off-white, slightly warm |
| `shell_red.png` | translucent cherry red |
| `shell_cobalt.png` | translucent cobalt blue |
| `shell_amber.png` | translucent amber/orange |
| `shell_mint.png` | opaque pastel mint |
| `shell_pink.png` | opaque bubblegum pink |

### `label_classic.png`: the paper label
**Attach guide:** `guide_label.png` · landscape 1536×1024

> Using the attached template for exact proportions, photograph a **blank paper cassette label**,
> flat and face-on, centred on a solid magenta #FF00FF background. Slightly warm cream matte
> paper with visible fibre. A thin **red stripe over a thinner navy stripe** runs across the
> marked band below the window, and three faint pale-blue **ruled lines** sit in the marked
> area at the top for handwriting. The window cut-out and hub holes stay **solid magenta**.
> Absolutely no text, letters, numbers or logos. Very faint printing imperfections and a tiny
> bit of edge wear. Fill most of the frame with the label.

Same template and framing, different design:

| File | Design |
|---|---|
| `label_stripes.png` | white paper; three warm horizontal bands (orange, amber, pale yellow) across the marked band; faint ruled lines on top |
| `label_kraft.png` | brown kraft paper with natural fibres and a faint dashed border, no stripes |
| `label_minimal.png` | bright white glossy printed label with one thin black rule across the band area |

### Curated labels (finished artwork, not generated)

`label_hifi.png`, `label_personal.png`, `label_analog.png` and `label_studio_take.png` are the
approved Hi-Fi, Personal, Analog and Studio Take designs: 1154×580 RGBA, registered to
`CassettePaths.labelRect()` (9, 4.4, 82.4 × 41.4 mm), transparent where there is no label and
in the window. Drop them in as they are: don't run the skin importer over them, crop or
flatten them. Their title, side and length are set live by `LabelDesign` (Swift), in Barlow
Condensed and Caveat (`App/Resources/Fonts`, SIL Open Font License).

`shell_frosted_blue_tint.png` (1406×893) is a translucent tint laid over `shell_clear.png`
for the Frosted blue shell; the clear shell itself is unchanged.

### `hub.png`: the reel hub (spins in the app)
**Attach guide:** `guide_hub.png` · square 1024×1024

> Macro photo, perfectly top-down, of the **white plastic tape hub** from inside a compact
> cassette, exactly filling the circle in the template. Ring of slightly translucent white
> nylon with **six small inward-pointing teeth** around the central spindle hole, one small
> rectangular tape-clamp insert at the rim, and three small round lightening holes evenly
> spaced. The centre hole and everything outside the circle stay **solid magenta**. It must
> be perfectly centred and perfectly circular, with no tape wound on it.

### `tape_pack.png`: wound magnetic tape (scales with playback)
**Attach guide:** `guide_tape_pack.png` · square 1024×1024

> Macro photo, perfectly top-down, of a **tightly wound pack of brown magnetic audio tape**
> filling the circle exactly, seen from above. Fine concentric layers, slightly uneven edges,
> and the characteristic satin "bow-tie" sheen of wound tape. Dark chocolate-brown oxide.
> Outside the circle stays **solid magenta**. Perfectly centred and circular. The centre can be
> the same tape; the app covers it with the hub.

---

## The player

### `deck_silver.png`: player body surface
Portrait 1024×1536

> Seamless, perfectly flat, face-on photo of a **brushed aluminium faceplate** from a premium
> 1980s portable cassette player. Fine horizontal brushing, soft anodised satin finish, subtle
> large-scale tonal variation, a couple of microscopic scratches. **No buttons, holes, edges,
> screws or text.** The surface fills the entire frame edge to edge.

Same prompt for the other finishes (the app shows the one picked in Settings):

| File | Finish |
|---|---|
| `deck_graphite.png` | dark graphite anodised aluminium |
| `deck_sport.png` | yellow "sport" painted metal with a slight orange-peel texture |
| `deck_cobalt.png` | deep cobalt-blue anodised aluminium |
| `deck_pearl.png` | pearl-white painted metal with a faint metallic flake |

### `brushed_metal.png`
Square 1024×1024: same as `deck_silver` but square, neutral silver. Used on the keys.

### `key_up.png` and `key_down.png`: transport key cap
Square 1024×1024

> Face-on product photo of a single **blank rectangular piano-style transport key cap** from a
> 1980s cassette player: brushed aluminium top with softly radiused edges and a very slight
> concave dish, filling the frame. **No symbol or text on it.** Solid magenta background.

For `key_down.png`, use the same prompt but add: *"…the key is pressed down: slightly darker,
with the edges in a little more shadow."*

### `vu_face.png`: meter face (needle and scale are drawn by the app)
Landscape 1536×1024

> Face-on photo of the **blank face of an analogue VU meter**, lit from behind by a warm
> incandescent bulb, filling the whole frame. Warm cream/amber translucent card that glows
> slightly brighter toward the bottom centre, with gentle falloff into the corners.
> **No scale, no markings, no needle, no text.** Fine paper texture visible.

---

## Surroundings

### `backdrop.png`: what the player sits on
Portrait 1024×1536

> Top-down photo of a **dark walnut desk surface** with soft directional light from the upper
> left, fine natural grain and a gentle satin finish. Moody, warm and low-key. Nothing on the
> desk. Fills the whole frame.

### `browser_surface.png`: what the tapes sit on (replaces the old wood)
Portrait 1024×1536

> Top-down photo of **charcoal wool felt** laid flat on a studio table, the kind used to line a
> record crate or a hi-fi rack: dense matte fibres with a faint fuzzy texture you can see up
> close. One large soft light from the upper left falls off gently to near-black at the
> lower right. No folds, no creases, nothing on it. Fills the frame.

If you'd rather a different mood, use the same prompt with one of these surfaces instead:
**black smoked acrylic with a soft reflection band**, **dark grey anodised aluminium plate**,
or **worn black leather desk blotter**.

### Environments (Settings › Look › Environment)

Five rooms ship with 1.0, each a table, a light and a crate wood (see `App/Sources/Model/SpindleEnvironment.swift`):

| File | Used for | Notes |
|---|---|---|
| `env_analog_studio.jpg` | Analog Studio table (default) | From the supplied `environment_analog_studio.png`, shifted about 30% toward #E8E0D1 so it reads warm ivory rather than yellow. The original stays outside the app. |
| `env_midnight_hifi.jpg` | Midnight Hi-Fi table | Supplied `environment_midnight_hifi.png`, unchanged apart from JPEG. |
| `crate_walnut.jpg` | Crate wood in Analog Studio (3D crate and the top-down rack) | Supplied `crate_warm_walnut.png`. |
| `crate_smoked_ash.jpg` | Crate wood in Midnight Hi-Fi | Supplied `crate_smoked_ash.png`. |

All are 1254 × 1254, JPEG quality 88. Tables are aspect-filled (cropped, never stretched). `backdrop` and `browser_surface`, if present, still override the table, and `crate_front` is only used when the room woods are missing.

Three photographed rooms follow, each three plates of one table seen from a chair with the
room behind it. The plate nearest in shape to the space it fills is used (the tall cover
screen, an upright inner screen, a wide one), aspect-filled from the top so the back edge of
the table stays high, and decoded at the pixels it covers (`Skin.plate`). A soft wash down
from the top keeps the toolbar's words readable over the bright wall.

| Files | Room | Notes |
|---|---|---|
| `sunday_afternoon_{cover,portrait,landscape}.webp` | Sunday Afternoon | Walnut table by a window; crate walnut |
| `tokyo_tape_workshop_{cover,portrait,landscape}.webp` | Tokyo Tape Workshop | Sage cutting mat on a bench; crate smoked ash |
| `bedroom_96_{cover,portrait,landscape}.webp` | Bedroom ’96 | Birch desk in daylight; crate walnut |

Supplied in `Spindle_Photorealistic_Environments_Final.zip` (WebP q94 exports, 1440 × 3120,
2100 × 3000 and 3000 × 2100; checksums match its asset-manifest.json). Its unmodified native
PNGs stay outside the app. Generated for Spindle: no stock photographs.

### `jcard_blank.png`: blank J-card board (home-made tapes' cases and tracklist)
Square 1024×1024

> Flat, face-on scan of the **inside of a blank cassette J-card**: bright white coated card
> board, very faint cool-grey printed ruled lines running across it about every 12% of the
> height, and one thin dark-red printed rule along the very top edge. Clean, crisp, shop-bought
> blank-tape insert, not notebook paper: no yellowing, no handwriting, no text, no logos. Fills
> the frame edge to edge.

### `crate_front.png`: the crate you flick through your cases in
Wide 1600×400

> Straight-on, perfectly orthographic photo of the **front board of a wooden record crate**:
> one plank of sanded pine or birch plywood, warm honey-brown with a light satin oil finish,
> fine long grain running horizontally, slightly softened edges with a little honest wear. A
> rounded **hand-hold slot** routed through the middle, dark inside. The board fills the
> entire frame edge to edge: no background, no top view, no sides of the crate. No text, logos
> or stamps.

---

## Faceplates: the real machines, photographed (replaces the drawn players)

Each model gets **two images**, made from the real machine:

* `face_<id>.png`: the machine's front, as a studio product photo, with its cassette window
  (and, on decks and boomboxes, its row of transport keys) painted magenta. The app keys the
  magenta out and puts the live, spinning cassette and working keys **behind** the holes, so
  the real bezel overlaps them the way it does on the machine.
* `keys_<id>.png`: the machine's five transport keys on their own. The app cuts them apart
  and makes each one press down, and stay down when it latches.

The best results come from **attaching one or two real photos of the machine** to each request
(an eBay or museum photo taken straight on). Without a reference ChatGPT invents details.

Brand names and logos are removed. Spindle copies each machine's shape, materials, colours and
layout but not its badges. Functional markings (arrows, PLAY, VOLUME numbers, tape-type
labels) stay.

### Paste this first (once, in a fresh chat)

> I'm making a cassette-player app that shows real vintage machines, photographed. For each
> machine I name, make two images, one per message, and wait for me to say "next" before
> moving on.
>
> **Image 1, the face (`face_<id>.png`).** A museum-quality studio product photograph of a mint
> original of the machine, as it was sold. Use my attached photo as the reference for shape,
> proportions, layout, colours, materials and every control. Match it 1:1 rather than
> reinterpreting it.
> * **Perfectly orthographic straight-on front view** of the side with the cassette window:
>   no perspective, no tilt, no visible sides or top. The tape window is level.
> * The whole machine is in frame, filling about 90% of it: landscape 1536×1024 if it's wider
>   than tall, portrait 1024×1536 if taller.
> * Real materials, not CGI: true brushed-aluminium grain, anodising, ABS-plastic texture, real
>   screws, printed legends slightly raised, a speck of dust. Soft, even studio light from the
>   upper left. No props, no hands, no reflections of a room.
> * **Background: flat, uniform pure magenta #FF00FF** right up to the machine's outline, with
>   no shadow, gradient or floor.
> * **Cassette window: empty, no cassette and no glass reflections.** Fill everything you'd see
>   through the window glass with the same flat #FF00FF, keeping the real window frame or bezel
>   around it.
> * **If the transport keys (play, stop and so on) are on this front face**, remove them and fill
>   their whole row with one flat #FF00FF rectangle, keeping the slot edge around it. If the keys
>   are on the top edge, as on most Walkmans, don't do this.
> * **Remove every brand name, logo, model number and trademark** (e.g. WALKMAN, SONY, Dolby's
>   double-D). Show plain surface where they were and don't replace them with other text. Keep
>   functional markings: arrows, PLAY/STOP legends, VOLUME and TONE scales, NORMAL/CrO2/METAL,
>   counter digits, jack labels.
> * Magenta appears nowhere else on the machine.
>
> **Image 2, the keys (`keys_<id>.png`).** The same machine's transport keys, photographed straight
> on at the face you press, unpressed, in their real shape, colour, material and symbol style.
> Exactly **five keys in one row, left to right: STOP/EJECT (■), REWIND (◀◀), PLAY (▶),
> FAST-FORWARD (▶▶), PAUSE (❚❚)**. If the real machine has different keys, restyle the closest ones
> with these symbols in its own lettering. Each key stands alone with a clear **#FF00FF gap**
> between neighbours. Pure #FF00FF background, no shadows, landscape 1536×1024, and the row fills
> the width.
>
> Say which machine you're on, and after each image tell me anything you weren't sure about.

### Then, one machine at a time

Send `<machine> — attach photo — id <id>` and save the two results under the names shown:

| id | Real machine | Notes for ChatGPT |
|---|---|---|
| `hotline79` | Sony Walkman TPS-L2 (1979) | blue-and-silver metal body, orange hotline button; keys on the top edge |
| `pocket81` | Sony Walkman WM-2 (1981) | the silver version; tape window fills most of the front |
| `ten83` | Sony Walkman WM-10 (1983) | cassette-case size, shown closed |
| `gold83` | Sony Walkman WM-DD (1983) | as originally sold |
| `sports84` | Sony Sports Walkman WM-F5 (1984) | yellow, rubber-sealed door and keys |
| `fieldpro84` | Sony Walkman Professional WM-D6C (1984) | black, level meter; keys on the front |
| `mirror85` | Aiwa HS-P02 (1985) | as originally sold |
| `reporter80` | Sony TC-D5M (1980) | silver, VU meter and controls on the top face (show the top face as the "front") |
| `titanium89` | Sony Walkman WM-DD9 (1989) | titanium-and-gold finish |
| `slim91` | Panasonic RQ-S series (1991) | ultra-slim silver |
| `clear98` | Sony Walkman WM-EX series (1998) | translucent blue version |
| `first87` | My First Sony cassette player (1987) | red, blue and yellow chunky plastic |
| `playroom80` | Fisher-Price 826 tape recorder (1980) | as originally sold, big chunky keys on the front |
| `chrome80` | JVC RC-M90 (1980) | chrome boombox, both speakers in frame |
| `giant83` | Sharp GF-777 (1983) | twin-speaker giant boombox, whole front in frame |
| `street85` | Lasonic TRC-931 (1985) | whole front in frame |
| `bass93` | Aiwa CA-series boombox (1993) | dark grey, whole front in frame |
| `dragon82` | Nakamichi Dragon (1982) | hi-fi deck, full front panel |
| `silver79` | Technics RS-M85 (1979) | silver hi-fi deck, full front panel with meters |
| `es88` | Sony TC-K ES-series deck (1988) | black hi-fi deck, full front panel |

When a few are done, zip the `face_*.png` and `keys_*.png` files and send them over. The import
measures the window and key slot itself, so they don't need to line up with anything. Any
model without a faceplate keeps the drawn version.

---

## Players (one body surface per model): older, only used without a faceplate

Each player's body is drawn by the app (outline, keys, window, meters and speakers stay live).
These images only replace the **surface material** of each model's body, so they're easy for
ChatGPT to get right. Portrait 1024×1536, using this prompt with the material from the table:

> Seamless, perfectly flat, face-on photo of **[MATERIAL]**, the exterior surface of a
> [YEAR] [KIND]. Soft key light from the upper left, subtle large-scale tonal variation and a
> few microscopic signs of use. **No buttons, holes, edges, seams, screws, text or logos.** The
> surface fills the entire frame edge to edge.

| File | Year · kind | Material |
|---|---|---|
| `player_hotline79.png` | 1979 portable cassette player | satin brushed aluminium, fine horizontal grain |
| `player_pocket81.png` | 1981 portable cassette player | bright brushed aluminium, very fine grain |
| `player_ten83.png` | 1983 portable cassette player | deep red anodised aluminium |
| `player_gold83.png` | 1983 portable cassette player | champagne-gold anodised aluminium, fine brushing |
| `player_sports84.png` | 1984 sports cassette player | sunflower-yellow ABS plastic, light texture |
| `player_fieldpro84.png` | 1984 professional cassette recorder | black textured ABS plastic, fine stipple |
| `player_mirror85.png` | 1985 slim cassette player | mirror-polished chrome, soft studio reflections only |
| `player_reporter80.png` | 1980 field cassette recorder | satin brushed aluminium, slightly warm |
| `player_titanium89.png` | 1989 flagship cassette player | titanium-grey anodised aluminium |
| `player_slim91.png` | 1991 ultra-slim cassette player | pale champagne-silver anodised aluminium |
| `player_clear98.png` | 1998 cassette player | translucent cobalt-blue plastic with circuit board faintly visible behind |
| `player_first87.png` | 1987 children's cassette player | glossy primary-red ABS plastic |
| `player_playroom80.png` | 1980 children's tape recorder | cream ABS plastic, slightly glossy |
| `player_chrome80.png` | 1980 boombox | satin brushed aluminium |
| `player_giant83.png` | 1983 boombox | dark gunmetal brushed aluminium |
| `player_street85.png` | 1985 boombox | gloss black piano-finish plastic |
| `player_bass93.png` | 1993 boombox | charcoal matte plastic with a soft rubbery texture |
| `player_dragon82.png` | 1982 hi-fi cassette deck | black anodised aluminium, fine brushing |
| `player_silver79.png` | 1979 hi-fi cassette deck | silver brushed aluminium, horizontal grain |
| `player_es88.png` | 1988 hi-fi cassette deck | graphite-black anodised aluminium |

---

## App icons (picked in Settings → App icon)

The app ships with eight icons composed from the faceplate and cassette photos. Any of them
can be replaced with ChatGPT art: save it as `app_icon_<name>.png` (`app_icon.png` for Classic)
and send it with the next zip.

Paste once, then one line per icon:

> For every image in this conversation: a **square 1024×1024 iOS app icon**, opaque, square
> corners (iOS rounds them), no text, no logos, no brand names, no badges. Real studio product
> photography of one object, centred, filling about 80% of the frame, lit by one large soft
> light from the upper left with a soft contact shadow under it. The object must read clearly
> at 60 pixels: strong silhouette, simple background. Photoreal materials, not a 3D render.

| File | Icon |
|---|---|
| `app_icon.png` | A compact cassette with a smoky grey shell and a cream label with a red and navy stripe, on deep charcoal. |
| `app_icon_ruby.png` | A translucent ruby-red cassette, tilted about 8°, white label with orange-yellow stripes, on a deep oxblood background. |
| `app_icon_mint.png` | A pastel mint-green cassette with a kraft-paper label, tilted about -6°, on warm cream paper. |
| `app_icon_amber.png` | A translucent amber cassette seen straight on, cream label, on dark chocolate brown. |
| `app_icon_sport.png` | A rugged yellow 1984 sports personal cassette player with a round window and black rubber trim (debadged), on deep navy. |
| `app_icon_blue.png` | A 1979 blue-and-silver personal cassette player with a small vertical window and side keys (debadged), on burnt orange. |
| `app_icon_boombox.png` | A silver 1983 double-cassette boombox with two big speaker grilles and a carry handle (debadged), on brick red. |
| `app_icon_gold.png` | A champagne-gold 1983 slim personal cassette player with a wide window (debadged), on black. |
