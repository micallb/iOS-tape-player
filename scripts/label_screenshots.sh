#!/usr/bin/env bash
# TEMPORARY (cassette-label review only; removed before integration review).
# Launches a Debug simulator build of Spindle in screenshot mode (MarketingSeed: made-up
# mixtapes, no real artists or album art) once per scene and environment, and saves PNGs.
#
#   scripts/label_screenshots.sh <Spindle.app> <out dir>
set -uo pipefail

APP="$1"
OUT="$2"
BUNDLE=com.micallb.spindle
WAIT=${WAIT:-24}
# A rerun of some scenes only: a regex over "<device>/<scene>".
ONLY_SCENES="${ONLY_SCENES:-.}"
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

# The cover screen / a phone. g-* scenes are the label gallery (room-independent: one room).
PHONE_SCENES=(
  "g-0-short|-screenshotScreen labels -screenshotPage 0"
  "g-1-long|-screenshotScreen labels -screenshotPage 1"
  "g-2-nonlatin|-screenshotScreen labels -screenshotPage 2"
  "g-3-custom-ink|-screenshotScreen labels -screenshotPage 3"
  "g-4-older-labels|-screenshotScreen labels -screenshotPage 4"
  "g-5-3d-textures|-screenshotScreen labels -screenshotPage 5"
  "01-hifi-deck-2d|-screenshotTape 0 -screenshotPlay YES"
  "02-personal-deck-2d|-screenshotTape 1 -screenshotPlay YES"
  "03-analog-deck-2d|-screenshotTape 2 -screenshotPlay YES"
  "04-studiotake-deck-2d|-screenshotTape 3 -screenshotPlay YES"
  "05-hifi-deck-3d|-playerStyle threeD -screenshotTape 0 -screenshotPlay YES"
  "06-personal-deck-3d|-playerStyle threeD -screenshotTape 1 -screenshotPlay YES"
  "07-analog-deck-3d|-playerStyle threeD -screenshotTape 2 -screenshotPlay YES"
  "08-studiotake-deck-3d|-playerStyle threeD -screenshotTape 3 -screenshotPlay YES"
  "09-studiotake-long-c100-3d|-playerStyle threeD -screenshotTape 7 -screenshotPlay YES"
  "10-hifi-editor|-screenshotTape 0 -screenshotScreen editor"
  "11-personal-editor|-screenshotTape 1 -screenshotScreen editor"
  "12-analog-editor|-screenshotTape 2 -screenshotScreen editor"
  "13-studiotake-editor|-screenshotTape 3 -screenshotScreen editor"
  "14-hifi-inspect-3d|-screenshotTape 0 -screenshotScreen inspect -screenshotOut YES"
  "15-personal-inspect-3d|-screenshotTape 1 -screenshotScreen inspect -screenshotOut YES"
  "16-analog-inspect-3d|-screenshotTape 2 -screenshotScreen inspect -screenshotOut YES"
  "17-studiotake-inspect-3d|-screenshotTape 3 -screenshotScreen inspect -screenshotOut YES"
  "18-shelf-rack|-screenshotTape 0 -screenshotScreen shelf"
  "19-crate-3d|-crateStyle threeD -screenshotTape 3 -screenshotScreen shelf"
)

# The foldable's screen the simulator draws, forced into each layout.
DUO_SCENES=(
  "01-studio-hifi|-layoutMode studio -screenshotTape 0 -screenshotPlay YES"
  "02-studio-personal|-layoutMode studio -screenshotTape 1 -screenshotPlay YES"
  "03-studio-analog|-layoutMode studio -screenshotTape 2 -screenshotPlay YES"
  "04-studio-studiotake|-layoutMode studio -screenshotTape 3 -screenshotPlay YES"
  "05-studio-3d-analog|-layoutMode studio -playerStyle threeD -screenshotTape 2 -screenshotPlay YES"
  "06-pocket-studiotake|-layoutMode portable -screenshotTape 3 -screenshotPlay YES"
  "07-pocket-hifi-3d|-layoutMode portable -playerStyle threeD -screenshotTape 0 -screenshotPlay YES"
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
      [[ "$name" == g-* && "$env" != "${ENVS[0]}" ]] && continue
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
shoot_device "iphone-duo" DUO_SCENES "Duo" "Fold"
