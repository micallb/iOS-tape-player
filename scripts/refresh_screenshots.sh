#!/usr/bin/env bash
# TEMPORARY (visual-refresh review only; removed before integration review).
# Launches a Debug simulator build of Spindle in screenshot mode (MarketingSeed: made-up
# mixtapes, no real artists or album art) once per scene and environment, and saves PNGs.
#
#   scripts/refresh_screenshots.sh <Spindle.app> <out dir>
set -uo pipefail

APP="$1"
OUT="$2"
BUNDLE=com.micallb.spindle
WAIT=${WAIT:-24}
# A rerun of some scenes only: a regex over "<device>/<scene>".
ONLY_SCENES="${ONLY_SCENES:-iphone-6.9/(01|06|07|12|15)}"
mkdir -p "$OUT"

runtime_for() {
  xcrun simctl list runtimes -j | python3 -c '
import json,sys
want=sys.argv[1]
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable") and r["identifier"].split(".")[-1].startswith("iOS")
    and any(t.get("identifier")==want for t in r.get("supportedDeviceTypes",[]))]
rs.sort(key=lambda r: tuple(int(x) for x in r["version"].split(".")))
print(rs[-1]["identifier"] if rs else "")' "$1"
}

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
ENVS=(analogStudio midnightHiFi)

# The cover screen / a phone: the pocket player.
PHONE_SCENES=(
  "01-hotline-2d|-screenshotTape 0 -screenshotPlay YES"
  "02-street-boombox-2d|-playerID street85 -screenshotTape 7 -screenshotPlay YES"
  "03-titanium-silver-2d|-playerID titanium89 -screenshotTape 13 -screenshotPlay YES"
  "04-sports-yellow-2d|-playerID sports84 -screenshotTape 1 -screenshotPlay YES"
  "05-es88-black-deck-2d|-playerID es88 -screenshotTape 12 -screenshotPlay YES"
  "06-hotline-3d|-playerStyle threeD -screenshotTape 0 -screenshotPlay YES"
  "07-chrome-boombox-3d|-playerStyle threeD -playerID chrome80 -screenshotTape 4 -screenshotPlay YES"
  "08-street-boombox-3d|-playerStyle threeD -playerID street85 -screenshotTape 7 -screenshotPlay YES"
  "09-silver-deck-3d|-playerStyle threeD -playerID silver79 -screenshotTape 3 -screenshotPlay YES"
  "10-shelf-rack|-screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf"
  "11-shelf-half|-screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf -screenshotDetent medium"
  "12-crate-3d|-crateStyle threeD -screenshotTape 3 -screenshotPlay YES -screenshotScreen shelf"
  "13-list|-browserMode list -screenshotTape 0 -screenshotScreen shelf"
  "14-jcard-tracklist|-browserMode now -screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf"
  "15-booklet|-browserMode booklet -screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf"
  "16-settings|-screenshotScreen settings"
  "17-tape-editor|-screenshotTape 1 -screenshotScreen editor"
  "18-liner-notes|-screenshotTape 3 -screenshotScreen liner"
)

# The foldable's screen the simulator draws, forced into each layout.
DUO_SCENES=(
  "01-pocket-hotline|-layoutMode portable -screenshotTape 0 -screenshotPlay YES"
  "02-pocket-shelf-half|-layoutMode portable -screenshotTape 0 -screenshotPlay YES -screenshotScreen shelf -screenshotDetent medium"
  "03-studio-rack|-layoutMode studio -playerID dragon82 -screenshotTape 5 -screenshotPlay YES"
  "04-studio-crate3d-boombox|-layoutMode studio -playerID street85 -crateStyle threeD -screenshotTape 7 -screenshotPlay YES"
  "05-studio-3d-player-list|-layoutMode studio -playerStyle threeD -playerID chrome80 -browserMode list -screenshotTape 4 -screenshotPlay YES"
  "06-studio-settings|-layoutMode studio -screenshotScreen settings"
)

# A wide inner screen: tapes beside the player.
TABLET_SCENES=(
  "01-studio-hotline-rack|-screenshotTape 0 -screenshotPlay YES"
  "02-studio-boombox-crate3d|-playerID street85 -crateStyle threeD -screenshotTape 7 -screenshotPlay YES"
  "03-studio-deck-jcard|-playerID es88 -browserMode now -screenshotTape 3 -screenshotPlay YES"
  "04-studio-3d-player|-playerStyle threeD -playerID chrome80 -screenshotTape 9 -screenshotPlay YES"
  "05-studio-booklet|-playerID silver79 -browserMode booklet -screenshotTape 0 -screenshotPlay YES"
  "06-studio-list-sports|-playerID sports84 -browserMode list -screenshotTape 1 -screenshotPlay YES"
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
  local udid; udid=$(xcrun simctl create "shots-$label" "$type" "$runtime") || { echo "create failed for $tname"; return; }
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance dark || true
  xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 \
    --cellularBars 4 --wifiBars 3 --dataNetwork wifi || true
  xcrun simctl install "$udid" "$APP" && xcrun simctl launch "$udid" "$BUNDLE" "${COMMON[@]}" -screenshotPlay YES >/dev/null
  sleep 40
  xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
  eval 'local scenes=("${'"$scenes_name"'[@]}")'
  for env in "${ENVS[@]}"; do
    local dir="$OUT/$env/$label"
    mkdir -p "$dir"
    echo "$tname" > "$dir/DEVICE.txt"
    for entry in "${scenes[@]}"; do
      local name="${entry%%|*}" args="${entry#*|}"
      [[ "$label/$name" =~ $ONLY_SCENES ]] || continue
      xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
      xcrun simctl uninstall "$udid" "$BUNDLE" >/dev/null 2>&1 || true
      xcrun simctl install "$udid" "$APP" || { echo "install failed"; continue; }
      # shellcheck disable=SC2086
      xcrun simctl launch "$udid" "$BUNDLE" "${COMMON[@]}" -environment "$env" $args >/dev/null || { echo "  $env/$name: launch failed"; continue; }
      sleep "$WAIT"
      if xcrun simctl io "$udid" screenshot --type=png "$dir/$name.png" >/dev/null 2>"$OUT/err.txt"; then
        echo "  $env/$label/$name"
      else
        # Two screens: shoot each, named by size.
        local got=""
        for disp in $(grep -oE -- '--display=[0-9]+ +[^ ]+ +\([^)]*\) +[0-9]+x[0-9]+' "$OUT/err.txt" | awk '{sub("--display=","",$1); print $1 ":" $NF}' | sort -u); do
          local n="${disp%%:*}" size="${disp#*:}"
          xcrun simctl io "$udid" screenshot --type=png --display="$n" "$dir/$name-$size.png" >/dev/null 2>&1 && got="$got $size"
        done
        [ -n "$got" ] && echo "  $env/$label/$name (displays:$got)" || echo "  $env/$label/$name: screenshot failed: $(tr '\n' ' ' < "$OUT/err.txt" | cut -c1-300)"
      fi
      rm -f "$OUT/err.txt"
    done
  done
  xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl shutdown "$udid" || true
  xcrun simctl delete "$udid" || true
}

shoot_device "iphone-6.9" PHONE_SCENES "^iPhone 1[7-9] Pro Max$" "^iPhone 1[6-9] Pro Max$" "Pro Max"
[ -z "${PHONE_ONLY:-1}" ] && shoot_device "iphone-duo" DUO_SCENES "Duo" "Fold"
[ -z "${PHONE_ONLY:-1}" ] && shoot_device "ipad-13" TABLET_SCENES "^iPad Pro 13-inch" "^iPad Pro \(12.9-inch\)" "^iPad Air 13"
