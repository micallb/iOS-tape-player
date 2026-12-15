#!/usr/bin/env bash
# Marketing screenshots: launches a Debug simulator build of Spindle on several
# simulators, once per scene, with the screenshot-mode launch arguments
# (see App/Sources/Model/MarketingSeed.swift), and saves a PNG of each.
#
#   scripts/marketing_screenshots.sh <Spindle.app> <out dir>
#
# Each scene starts from a fresh install, so nothing one scene sets leaks into the next.
set -uo pipefail

APP="$1"
OUT="$2"
BUNDLE=com.micallb.spindle
WAIT=${WAIT:-14}
mkdir -p "$OUT"

# The newest iOS runtime that supports a device type (the Duo may need a different
# runtime from the other phones).
runtime_for() {
  xcrun simctl list runtimes -j | python3 -c '
import json,sys
want=sys.argv[1]
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable") and r["identifier"].split(".")[-1].startswith("iOS")
    and any(t.get("identifier")==want for t in r.get("supportedDeviceTypes",[]))]
rs.sort(key=lambda r: tuple(int(x) for x in r["version"].split(".")))
print(rs[-1]["identifier"] if rs else "")' "$1"
}
xcrun simctl list runtimes | sed 's/^/  /'
echo "Device types:"; xcrun simctl list devicetypes | grep -E "iPhone|iPad" | sed 's/^/  /'

# First device type whose name matches one of the patterns, in order.
pick_type() {
  xcrun simctl list devicetypes -j | python3 -c '
import json,sys,re
types=json.load(sys.stdin)["devicetypes"]
for pat in sys.argv[1:]:
    hits=[t for t in types if re.search(pat, t["name"])]
    if hits:
        hits.sort(key=lambda t: t["name"])
        print(hits[-1]["identifier"] + "\t" + hits[-1]["name"]); break' "$@"
}

COMMON=(-marketingSeed YES -motionLighting NO -haptics NO -mechanicalSounds 0)

# name | launch arguments
PHONE_SCENES=(
  "01-hotline-playing|-screenshotTape 0 -screenshotPlay YES"
  "02-street-boombox|-playerID street85 -screenshotTape 7 -screenshotPlay YES"
  "03-sports|-playerID sports84 -screenshotTape 1 -screenshotPlay YES"
  "04-translucent|-playerID clear98 -screenshotTape 9 -screenshotPlay YES"
  "05-azimuth-deck|-playerID dragon82 -screenshotTape 3 -screenshotPlay YES"
  "06-gold-drive|-playerID gold83 -screenshotTape 2 -screenshotPlay YES"
  "07-first|-playerID first87 -screenshotTape 11 -screenshotPlay YES"
  "08-titanium|-playerID titanium89 -screenshotTape 13 -screenshotPlay YES"
  "09-chrome-blaster|-playerID chrome80 -screenshotTape 4 -screenshotPlay YES"
  "10-reference|-playerID es88 -screenshotTape 12 -screenshotPlay YES"
  "11-mirror|-playerID mirror85 -screenshotTape 5 -screenshotPlay YES"
  "12-slim|-playerID slim91 -screenshotTape 8 -screenshotPlay YES"
  "13-bass|-playerID bass93 -screenshotTape 6 -screenshotPlay YES"
  "14-playroom|-playerID playroom80 -screenshotTape 10 -screenshotPlay YES"
  "15-hotline-3d|-playerStyle threeD -screenshotTape 0 -screenshotPlay YES"
  "16-boombox-3d|-playerStyle threeD -playerID chrome80 -screenshotTape 7 -screenshotPlay YES"
  "17-shelf-rack|-screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf"
  "18-shelf-half|-screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf -screenshotDetent medium"
  "19-crate-3d|-crateStyle threeD -screenshotTape 3 -screenshotPlay YES -screenshotScreen shelf"
  "20-crate-3d-half|-crateStyle threeD -playerID sports84 -screenshotTape 1 -screenshotPlay YES -screenshotScreen shelf -screenshotDetent medium"
  "21-jcard-tracklist|-browserMode now -screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf"
  "22-booklet|-browserMode booklet -screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf"
  "23-list|-browserMode list -screenshotTape 0 -screenshotScreen shelf"
  "24-tape-editor|-screenshotTape 1 -screenshotScreen editor"
  "25-liner-notes|-screenshotTape 3 -screenshotScreen liner"
  "26-player-picker|-screenshotScreen players"
  "27-settings|-screenshotScreen settings"
)

TABLET_SCENES=(
  "01-studio-playing|-screenshotTape 0 -screenshotPlay YES"
  "02-studio-boombox-crate3d|-playerID street85 -crateStyle threeD -screenshotTape 7 -screenshotPlay YES"
  "03-studio-deck-jcard|-playerID es88 -browserMode now -screenshotTape 3 -screenshotPlay YES"
  "04-studio-booklet|-playerID silver79 -browserMode booklet -screenshotTape 0 -screenshotPlay YES"
  "05-studio-3d-player|-playerStyle threeD -playerID chrome80 -screenshotTape 9 -screenshotPlay YES"
  "06-studio-sports|-playerID sports84 -screenshotTape 1 -screenshotPlay YES"
  "07-studio-list|-playerID gold83 -browserMode list -screenshotTape 2 -screenshotPlay YES"
  "08-tape-editor|-screenshotTape 1 -screenshotScreen editor"
  "09-player-picker|-screenshotScreen players"
  "10-studio-titanium|-playerID titanium89 -screenshotTape 13 -screenshotPlay YES"
  "11-studio-azimuth|-playerID dragon82 -screenshotTape 5 -screenshotPlay YES"
)

# The Duo as the simulator first shows it, whichever screen that is.
DUO_SCENES=(
  "01-playing|-screenshotTape 0 -screenshotPlay YES"
  "02-boombox-crate3d|-playerID street85 -crateStyle threeD -screenshotTape 7 -screenshotPlay YES"
  "03-deck-jcard|-playerID es88 -browserMode now -screenshotTape 3 -screenshotPlay YES"
  "04-sports|-playerID sports84 -screenshotTape 1 -screenshotPlay YES"
  "05-gold-list|-playerID gold83 -browserMode list -screenshotTape 2 -screenshotPlay YES"
  "06-chrome-blaster|-playerID chrome80 -screenshotTape 4 -screenshotPlay YES"
  "07-studio-forced|-layoutMode studio -playerID dragon82 -screenshotTape 5 -screenshotPlay YES"
  "08-pocket-forced|-layoutMode portable -screenshotTape 0 -screenshotPlay YES"
  "09-shelf-sheet|-layoutMode portable -screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf -screenshotDetent medium"
  "10-tape-editor|-screenshotTape 1 -screenshotScreen editor"
  "11-settings|-screenshotScreen settings"
)

shoot_device() {
  local label="$1"; shift
  local scenes_name="$1"; shift
  local found; found=$(pick_type "$@")
  if [ -z "$found" ]; then echo "No device type for $label ($*), skipped"; return; fi
  local type="${found%%$'\t'*}" tname="${found#*$'\t'}"
  echo "== $label: $tname"
  local runtime; runtime=$(runtime_for "$type")
  if [ -z "$runtime" ]; then echo "No runtime supports $tname, skipped"; return; fi
  echo "   runtime $runtime"
  local udid; udid=$(xcrun simctl create "shots-$label" "$type" "$runtime") || { echo "create failed for $tname"; return; }
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance dark || true
  xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 \
    --cellularBars 4 --wifiBars 3 --dataNetwork wifi || true
  # Warm up: the first launch after a boot is slow to draw (shaders, caches).
  xcrun simctl install "$udid" "$APP" && xcrun simctl launch "$udid" "$BUNDLE" "${COMMON[@]}" -screenshotPlay YES >/dev/null
  sleep 45
  xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
  mkdir -p "$OUT/$label"
  echo "$tname" > "$OUT/$label/DEVICE.txt"
  echo "   displays:"; xcrun simctl io "$udid" enumerate 2>&1 | sed 's/^/     /' | head -40
  # (macOS bash 3.2 has no namerefs)
  eval 'local scenes=("${'"$scenes_name"'[@]}")'
  for entry in "${scenes[@]}"; do
    local name="${entry%%|*}" args="${entry#*|}"
    xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
    xcrun simctl uninstall "$udid" "$BUNDLE" >/dev/null 2>&1 || true
    xcrun simctl install "$udid" "$APP" || { echo "install failed"; continue; }
    # shellcheck disable=SC2086
    xcrun simctl launch "$udid" "$BUNDLE" "${COMMON[@]}" $args >/dev/null || { echo "  $name: launch failed"; continue; }
    sleep "$WAIT"
    if xcrun simctl io "$udid" screenshot --type=png "$OUT/$label/$name.png" >/dev/null 2>"$OUT/err.txt"; then
      echo "  $name"
    else
      # A device with two screens (the Duo): simctl names them in its refusal, as
      # "--display=3  LCD-1 (primary-1) 2007x2853". Shoot each, named by its size.
      local got=""
      for disp in $(grep -oE -- '--display=[0-9]+ +[^ ]+ +\([^)]*\) +[0-9]+x[0-9]+' "$OUT/err.txt" | awk '{sub("--display=","",$1); print $1 ":" $NF}' | sort -u); do
        local n="${disp%%:*}" size="${disp#*:}"
        xcrun simctl io "$udid" screenshot --type=png --display="$n" "$OUT/$label/$name-$size.png" >/dev/null 2>&1 && got="$got $size"
      done
      [ -n "$got" ] && echo "  $name (displays:$got)" || { echo "  $name: screenshot failed: $(tr '\n' ' ' < "$OUT/err.txt" | cut -c1-400)"; }
    fi
    rm -f "$OUT/err.txt"
  done
  xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl shutdown "$udid" || true
  xcrun simctl delete "$udid" || true
}

# Any fold / posture controls this simctl has, for the record.
xcrun simctl help 2>&1 | grep -iE "fold|hinge|posture|display" | sed 's/^/  simctl: /' || true

# ONLY=<label> shoots just that device (e.g. ONLY=iphone-duo).
want() { [ -z "${ONLY:-}" ] || [ "$ONLY" = "$1" ]; }
want iphone-6.9 && shoot_device "iphone-6.9" PHONE_SCENES "^iPhone 1[7-9] Pro Max$" "^iPhone 1[6-9] Pro Max$" "Pro Max"
want ipad-13 && shoot_device "ipad-13" TABLET_SCENES "^iPad Pro 13-inch" "^iPad Pro \(12.9-inch\)" "^iPad Air 13"
# The foldable, if this Xcode has a simulator for it: its inner screen is the studio deck.
want iphone-duo && shoot_device "iphone-duo" DUO_SCENES "Duo" "Fold"
