#!/usr/bin/env bash
# Diagnostics for the iPhone Duo's cover-screen camera (marketing branch only): runs a
# Debug simulator build on the Duo with -occlusionProbe YES, shoots each display plain
# and with the hardware mask drawn in, and collects the app's occlusion log.
#
#   scripts/occlusion_probe.sh <Spindle.app> <out dir>
set -uo pipefail
APP="$1"; OUT="$2"; BUNDLE=com.micallb.spindle
mkdir -p "$OUT"
TYPE=$(xcrun simctl list devicetypes -j | python3 -c 'import json,sys; t=[d for d in json.load(sys.stdin)["devicetypes"] if "Duo" in d["name"]]; print(t[-1]["identifier"] if t else "")')
RT=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
want=sys.argv[1]
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable") and any(t.get("identifier")==want for t in r.get("supportedDeviceTypes",[]))]
rs.sort(key=lambda r: tuple(int(x) for x in r["version"].split(".")))
print(rs[-1]["identifier"] if rs else "")' "$TYPE")
echo "type $TYPE runtime $RT"
UDID=$(xcrun simctl create probe-duo "$TYPE" "$RT")
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl ui "$UDID" appearance dark || true
xcrun simctl io "$UDID" enumerate 2>&1 | head -60 > "$OUT/displays.txt"
xcrun simctl io "$UDID" screenshot --help > "$OUT/screenshot-help.txt" 2>&1 || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$BUNDLE" -marketingSeed YES -screenshotPlay YES >/dev/null; sleep 40
xcrun simctl terminate "$UDID" "$BUNDLE" || true

COMMON=(-motionLighting NO -haptics NO -mechanicalSounds 0)
SCENES=("e1-cover|-marketingSeed YES -screenshotTape 0")
for entry in "${SCENES[@]}"; do
  name="${entry%%|*}"; args="${entry#*|}"
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl install "$UDID" "$APP"
  # shellcheck disable=SC2086
  xcrun simctl launch "$UDID" "$BUNDLE" "${COMMON[@]}" $args >/dev/null
  sleep 16
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/x.png" >/dev/null 2>"$OUT/err.txt"
  for disp in $(grep -oE -- '--display=[0-9]+ +[^ ]+ +\([^)]*\) +[0-9]+x[0-9]+' "$OUT/err.txt" | awk '{sub("--display=","",$1); print $1 ":" $NF}' | sort -u); do
    n="${disp%%:*}"; size="${disp#*:}"
    xcrun simctl io "$UDID" screenshot --type=png --display="$n" "$OUT/$name-$size.png" >/dev/null 2>&1
    xcrun simctl io "$UDID" screenshot --type=png --display="$n" --mask=black "$OUT/$name-$size-mask.png" >/dev/null 2>>"$OUT/mask-err.txt"
  done
  [ -f "$OUT/x.png" ] && mv "$OUT/x.png" "$OUT/$name.png"
  DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
  { echo "== $name"; cat "$DATA/Documents/occlusion.txt" 2>/dev/null || echo "(no log)"; } >> "$OUT/occlusion-log.txt"
  echo "$name done"
done
rm -f "$OUT/err.txt"

# Auto-reverse on the demo tape with the app in the background (as with the phone
# locked) from 10 s in until well after side A ends, with and without the retry.
for variant in bg-noretry bg-retry; do
  echo "== $variant"
  EXTRA=(); [ "$variant" = bg-noretry ] && EXTRA=(-noAudioRetry YES)
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl install "$UDID" "$APP"
  xcrun simctl launch "$UDID" "$BUNDLE" "${COMMON[@]}" -deckProbe YES -autoReverse once -cleanByDefault YES -screenshotPlay YES ${EXTRA[@]+"${EXTRA[@]}"} >/dev/null
  sleep 10
  xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null 2>&1 || xcrun simctl openurl "$UDID" "https://example.com" || true
  sleep 140
  xcrun simctl launch "$UDID" "$BUNDLE" >/dev/null
  sleep 25
  DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
  { echo "== $variant"; grep "deck " "$DATA/Documents/occlusion.txt" 2>/dev/null || echo "(no log)"; } >> "$OUT/occlusion-log.txt"
done
xcrun simctl shutdown "$UDID" || true; xcrun simctl delete "$UDID" || true

# Print what was found (the run's artifact may not be reachable).
echo "===== displays"; cat "$OUT/displays.txt"
echo "===== screenshot --mask"; grep -i -A3 mask "$OUT/screenshot-help.txt" | head -12; cat "$OUT/mask-err.txt" 2>/dev/null | head -5
echo "===== occlusion log"; cat "$OUT/occlusion-log.txt"
python3 -m venv /tmp/pv >/dev/null && /tmp/pv/bin/pip -q install pillow >/dev/null
mkdir -p "$OUT/crops"
/tmp/pv/bin/python - "$OUT" <<'PY'
import sys, glob, os
from PIL import Image, ImageChops
out = sys.argv[1]
for mask in sorted(glob.glob(os.path.join(out, "*-mask.png"))):
    plain = mask.replace("-mask.png", ".png")
    if not os.path.exists(plain): continue
    a = Image.open(plain).convert("RGB"); b = Image.open(mask).convert("RGB")
    print("=====", os.path.basename(plain), a.size)
    if a.size == b.size:
        d = ImageChops.difference(a, b).convert("L").point(lambda v: 255 if v > 24 else 0)
        print("  mask differs from plain in box (px):", d.getbbox())
        # The hardware mask's pixels in the top quarter: bounding box of each blob, row by row.
        w, h = b.size
        top = b.crop((0, 0, w, h // 4)); px = top.load()
        dd = d.crop((0, 0, w, h // 4)).load()
        xs = [x for x in range(w) for y in range(0, h // 4, 2) if dd[x, y]]
        ys = [y for y in range(0, h // 4, 2) for x in range(0, w, 2) if dd[x, y]]
        if xs: print("  top-quarter masked x %d..%d  y %d..%d" % (min(xs), max(xs), min(ys), max(ys)))
    w, h = a.size
    if w < 1500:  # the cover screen: keep a small crop of its top for a look
        name = os.path.basename(plain)[:-4]
        a.crop((0, 0, w, 520)).save(os.path.join(out, "crops", name + ".jpg"), quality=80)
        b.crop((0, 0, w, 520)).save(os.path.join(out, "crops", name + "-mask.jpg"), quality=80)
PY
