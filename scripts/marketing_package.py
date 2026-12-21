#!/usr/bin/env python3
"""Validate and package the marketing capture: python3 scripts/marketing_package.py <out dir> <sha> <build> <sdk>
Never edits an original capture. Files that fail validation are moved to rejected/ and reported."""
import csv, hashlib, json, os, shutil, subprocess, sys, zipfile
from PIL import Image, ImageStat

OUT, SHA, BUILD, SDK = sys.argv[1:5]
ROOT = os.path.join(OUT, "Spindle_Marketing_Capture")
for d in ("stills/native", "stills/viewport_web_only", "clips/source", "selected", "rejected"):
    os.makedirs(os.path.join(ROOT, d), exist_ok=True)
for kind in ("stills/native", "stills/viewport_web_only", "clips/source"):
    src = os.path.join(OUT, kind)
    if os.path.isdir(src):
        for f in os.listdir(src):
            shutil.move(os.path.join(src, f), os.path.join(ROOT, kind, f))

INFO = {  # id: (actual app view, Free/Studio, visual notes, targets)
 "01_HERO_INNER_WIDE_ANALOG": ("Studio layout, wide: 3D Reference deck with Sunday Morning loaded and playing, 3D crate, Analog Studio room", "Free", "Website hero candidate", "website hero; App Store; press"),
 "02_HERO_OUTER_PORTABLE": ("Pocket player (folded layout), Hotline, Sunday Morning playing, Analog Studio", "Free", "Portable experience", "website hero; App Store; social"),
 "03_INNER_PORTRAIT_SHELF": ("Studio layout, upright: horizontal 3D shelf of cases over the player", "Free", "Implemented portrait shelf", "website; App Store"),
 "04_INNER_WIDE_LIBRARY": ("Studio layout, wide: 3D crate with the 15-tape demo collection beside Silver Deck", "Free", "Collection overview", "website; App Store; press"),
 "05_MIDNIGHT_HIFI_PLAYBACK": ("Midnight Hi-Fi room, Reference deck playing After Hours", "Free", "Dark Free environment", "website; App Store"),
 "06_PLAYER_2D_CLOSE": ("Pocket layout, Titanium 2D face with Soft Focus playing", "Free", "2D player close", "website; App Store"),
 "07_PLAYER_3D_ANGLE": ("Pocket layout, Chrome Blaster in 3D at the app's default angle, The Long Way Home playing", "Free", "Default 3D angle (not rotated)", "website; App Store"),
 "08_PLAYER_CATALOG": ("Player picker: Studio section (S-85, D-82, T-94) and the free portables, boomboxes and home decks", "Free + Studio markers", "Catalog list", "website; App Store"),
 "09_STUDIO_JAPANESE_ELECTRONICS": ("Japanese Electronics room (Studio) with S-85 Silver (Studio) playing Night Train", "Studio", "Studio room + player", "website; App Store; press"),
 "10_STUDIO_RECORD_SHOP": ("Record Shop room (Studio) with D-82 Component (Studio) and the 3D crate", "Studio", "Studio room + crate", "website; App Store; press"),
 "11_STUDIO_CASSETTE_EDITOR": ("Tape editor, Label and lettering open, label preview of Sunday Morning", "Studio", "Final editor", "website; App Store"),
 "12_STUDIO_HARDWARE_EDITOR": ("Tape editor, Shell and hardware open, window preview of After Hours", "Studio", "Hubs/shell finish", "website; App Store"),
 "13_STUDIO_PACKAGING": ("Tape editor, Cover and packaging open, case preview", "Studio", "Case and J-card", "website; App Store"),
 "14_STUDIO_TWO_SIDES": ("Tape editor, Two Sides tape, side B's own label previewed", "Studio", "Side A and B dressed apart", "website; App Store"),
 "15_STUDIO_PRESETS": ("Tape editor, Design presets open with three saved looks", "Studio", "Saved appearance presets", "website; App Store"),
 "V01_NATIVE_PORTABLE_PLAY": ("Pocket player: tape in, reels turning", "Free", "", "website; social"),
 "V03_NATIVE_LOAD_TAPE": ("Tape loaded through the deck's own mechanics, then Play", "Free", "", "website; social"),
 "V05_NATIVE_STUDIO_CUSTOMIZE": ("Tape editor live preview: shell, hubs and label changed in turn", "Studio", "", "website; social"),
 "V06_NATIVE_ENVIRONMENT": ("Studio layout: room changes Analog Studio / Japanese Electronics / Record Shop / Midnight Hi-Fi while a tape plays", "Free + Studio rooms", "", "website; social"),
}
SKIPPED = {
 "V02_NATIVE_LIBRARY_BROWSE": "needs touch input (scroll the crate and pick a tape); the simulator harness here has no gestures",
 "V04_NATIVE_3D_ROTATE": "needs a drag to orbit the 3D player; no gestures in this harness",
}

def sha256(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""): h.update(b)
    return h.hexdigest()

def probe(p):
    try:
        j = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-count_frames", "-select_streams", "v:0",
            "-show_entries", "stream=width,height,avg_frame_rate,nb_read_frames,codec_name:format=duration", "-of", "json", p]))
        s = j["streams"][0]; n, d = s["avg_frame_rate"].split("/")
        return int(s["width"]), int(s["height"]), float(j["format"]["duration"]), int(s.get("nb_read_frames") or 0), round(int(n) / max(int(d), 1), 1), s["codec_name"]
    except Exception as e:
        return None

def frame(p, t, out):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(t), "-i", p, "-frames:v", "1", out], check=False)

def key_of(f): return f.split("__")[0]
rows, problems, seen = [], [], {}
for kind in ("stills/native", "stills/viewport_web_only"):
    d = os.path.join(ROOT, kind)
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        try:
            im = Image.open(p); im.load()
        except Exception as e:
            problems.append(f"{f}: cannot open ({e})"); shutil.move(p, os.path.join(ROOT, "rejected", f)); continue
        flat = im.convert("RGB"); sd = max(ImageStat.Stat(flat).stddev)
        digest = sha256(p)
        why = None
        if sd < 6: why = "blank or near-blank"
        elif digest in seen: why = f"duplicate of {seen[digest]}"
        if why:
            problems.append(f"{f}: {why}"); shutil.move(p, os.path.join(ROOT, "rejected", f)); continue
        seen[digest] = f
        alpha = im.mode in ("RGBA", "LA") and im.getchannel("A").getextrema()[0] < 255
        rows.append([key_of(f), f, kind, im.size, alpha, digest])
clips = []
cdir = os.path.join(ROOT, "clips/source")
for f in sorted(os.listdir(cdir)):
    p = os.path.join(cdir, f); pr = probe(p)
    if not pr or pr[2] < 4 or pr[3] < 30:
        problems.append(f"{f}: unreadable or too short ({pr})"); shutil.move(p, os.path.join(ROOT, "rejected", f)); continue
    a, b = f"/tmp/_a_{f}.png", f"/tmp/_b_{f}.png"
    frame(p, 1.0, a); frame(p, max(pr[2] - 1.5, 2), b)
    moved = os.path.exists(a) and os.path.exists(b) and sha256(a) != sha256(b)
    if not moved:
        problems.append(f"{f}: no visible motion between first and last second"); shutil.move(p, os.path.join(ROOT, "rejected", f)); continue
    clips.append([key_of(f), f, pr, sha256(p)])

with open(os.path.join(ROOT, "SHOT_MANIFEST.csv"), "w", newline="") as fh:
    w = csv.writer(fh)
    w.writerow(["id", "filename", "actual app view", "Free/Studio", "device/config", "orientation", "px width", "px height", "build SHA",
                "source type", "visual notes", "shortcomings", "target"])
    for id_, f, kind, (pw, ph), alpha, dg in rows:
        info = INFO.get(id_, ("", "", "", ""))
        native = kind.endswith("native")
        dev = ("Duo simulator, inner display (2007x2853 native)" if "duo-inner" in f else
               "Duo simulator, OUTER display with the studio layout forced (stand-in, not the real inner screen)" if "forced" in f else
               "Duo simulator, outer display (1398x2034 native)" if "duo-outer" in f else
               "iPhone simulator" if "iphone" in f else "iPad Pro 13 simulator (inner-screen stand-in)")
        short = []
        if not native: short.append("STAND-IN: the Duo simulator's inner display stayed blank, so this is the OUTER display with the studio layout forced; not a native inner-screen capture")
        if alpha: short.append("has alpha channel")
        w.writerow([id_, f"{kind}/{f}", info[0], info[1], dev, "landscape" if pw > ph else "portrait", pw, ph, SHA,
                    "native simulator" if native else "viewport", info[2], "; ".join(short), info[3]])
    for id_, f, (cw, ch, dur, frames, fps, codec), dg in clips:
        info = INFO.get(id_, ("", "", "", ""))
        w.writerow([id_, f"clips/source/{f}", info[0], info[1], "Duo simulator, outer display" + (", studio layout forced" if id_ in ("V05_NATIVE_STUDIO_CUSTOMIZE", "V06_NATIVE_ENVIRONMENT") else ""), "landscape" if cw > ch else "portrait",
                    cw, ch, SHA, "native simulator", f"{dur:.1f}s, {frames} frames, {fps}fps, {codec}", "", info[3]])

done = {r[0] for r in rows} | {c[0] for c in clips}
missing = [k for k in INFO if k not in done]
with open(os.path.join(ROOT, "physical_capture_needed.txt"), "w") as fh:
    fh.write("PHYSICAL CAPTURE NEEDED\n\n")
    fh.write("1. Duo hinge hero (one clip, ~10-15 s): put the phone on a clean neutral wood or sage surface in a well-lit room. With a second phone\n"
             "   film one continuous take at a slight angle: the folded Spindle portable player visible, then open the Duo to show the studio, then\n"
             "   close it or pull back to a wide view. Keep fingers off the screens, steady exposure, no personal notifications, 4K if possible,\n"
             "   no music, a few seconds of stillness before and after the motion.\n\n")
    fh.write("2. Native Duo screenshots: this run's simulator may not simulate the Duo; any file under stills/viewport_web_only is a stand-in. For App\n"
             "   Store Duo categories (outer 1398x2034 / 2034x1398, inner 2007x2853 / 2853x2007) take the shots on the device (Side + Volume Up)\n"
             "   with Settings > Developer > Studio Testing set to 'Studio unlocked', after loading the demo tapes.\n\n")
    for k, v in SKIPPED.items(): fh.write(f"3. {k}: not captured, {v}. Record it on the device with Control Center screen recording.\n")
    for k in missing:
        if k not in SKIPPED: fh.write(f"4. {k}: no valid file this run (see README problems).\n")

try:
    from PIL import ImageDraw
    thumbs = [os.path.join(ROOT, r[2], r[1]) for r in rows if r[2].endswith("native")][:15] or [os.path.join(ROOT, r[2], r[1]) for r in rows][:15]
    if thumbs:
        tw = 260; ims = []
        for t in thumbs:
            im = Image.open(t).convert("RGB"); im.thumbnail((tw, tw * 2)); ims.append(im)
        cols = 5; rows_n = (len(ims) + cols - 1) // cols; h = max(i.height for i in ims)
        sheet = Image.new("RGB", (cols * (tw + 8) + 8, rows_n * (h + 8) + 8), (20, 20, 20))
        for i, im in enumerate(ims): sheet.paste(im, (8 + (i % cols) * (tw + 8), 8 + (i // cols) * (h + 8)))
        sheet.save(os.path.join(ROOT, "optional_contact_sheet.jpg"), quality=82)
except Exception as e:
    problems.append(f"contact sheet: {e}")

with open(os.path.join(ROOT, "README_CAPTURE.txt"), "w") as fh:
    fh.write(f"SPINDLE MARKETING CAPTURE\nBuild SHA: {SHA}\nBuild/version: {BUILD}\nSDK: {SDK}\n"
             "Build: one iOS Simulator build of the StudioPhoneTest configuration with SPINDLE_MARKETING_CAPTURE (compiled into no other build),\n"
             "Studio unlocked through the existing test provider (-studioTest.mode unlocked). The shipping UI is shown; no overlays, captions or frames.\n"
             "Collection: 15 original fictional tapes with generated cover art, playing the app's own demo songs (no commercial art or music).\n"
             "All files are raw simulator captures, unedited. stills/viewport_web_only (if present) are stand-ins and are labelled in the manifest.\n"
             f"\nStills validated: {len(rows)}. Clips validated: {len(clips)}.\n")
    if problems: fh.write("\nREMOVED / PROBLEMS:\n" + "\n".join(" - " + p for p in problems) + "\n")
    if missing: fh.write("\nNOT CAPTURED: " + ", ".join(missing) + "\n")

# checksums of the final files
with open(os.path.join(ROOT, "checksums.txt"), "w") as fh:
    for dp, _, fs in os.walk(ROOT):
        for f in sorted(fs):
            p = os.path.join(dp, f)
            if "rejected" in dp or f == "checksums.txt": continue
            fh.write(f"{sha256(p)}  {os.path.relpath(p, ROOT)}\n")

# zips: stills (with README/manifest) and clips, each <= 28 MB where possible
def zipit(name, files):
    with zipfile.ZipFile(os.path.join(OUT, name), "w", zipfile.ZIP_STORED) as z:
        for rel in files: z.write(os.path.join(ROOT, rel), "Spindle_Marketing_Capture/" + rel)
    return os.path.getsize(os.path.join(OUT, name))
top = [f for f in ("README_CAPTURE.txt", "SHOT_MANIFEST.csv", "physical_capture_needed.txt", "optional_contact_sheet.jpg", "checksums.txt") if os.path.exists(os.path.join(ROOT, f))]
def rel(kind): return [os.path.join(kind, f) for f in sorted(os.listdir(os.path.join(ROOT, kind)))]
groups, cur, size, n = [], [], 0, 1
def flush(prefix):
    global cur, size, n
    if cur: groups.append((f"{prefix}_{n}.zip", cur)); n += 1; cur, size = [], 0
first = True
for kind, prefix in (("stills/native", "Spindle_stills"), ("stills/viewport_web_only", "Spindle_stills_viewport"), ("clips/source", "Spindle_clips")):
    cur, size, n = (list(top) if first and kind == "stills/native" else []), 0, 1
    for r in rel(kind):
        s = os.path.getsize(os.path.join(ROOT, r))
        if cur and size + s > 28 * 1024 * 1024: flush(prefix)
        cur.append(r); size += s
    flush(prefix)
    if kind == "stills/native": first = False
sizes = {}
for name, files in groups: sizes[name] = zipit(name, files)
for name in sizes:
    with zipfile.ZipFile(os.path.join(OUT, name)) as z:
        assert z.testzip() is None, name
print(json.dumps({"stills": len(rows), "clips": len(clips), "problems": problems, "missing": missing, "zips": sizes}, indent=1))
