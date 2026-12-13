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

### `jcard_paper.png`: the tracklist card
Square 1024×1024

> Flat, face-on scan of **off-white uncoated card stock** from a cassette J-card insert, warm
> tone, visible paper fibre, one faint vertical fold crease down the middle. Blank: no lines,
> no text. Fills the frame.

---

## Players (one body surface per model)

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

## App icon

### `app_icon.png`
Square 1024×1024

> App icon: a **photoreal compact cassette** with a smoky grey shell and a cream paper label
> with a red and navy stripe, centred on a deep charcoal background with soft studio light from
> the upper left and a gentle floor shadow. The label is blank. Square image, no transparency,
> no rounded corners (iOS adds them), no text.
