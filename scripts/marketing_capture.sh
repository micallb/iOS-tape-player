#!/usr/bin/env bash
# Marketing capture: runs ONE simulator build of Spindle (the StudioPhoneTest configuration with
# SPINDLE_MARKETING_CAPTURE, Studio unlocked through the test provider) through the shot registry
# below, saving real simulator screenshots and screen recordings. Nothing is composed or edited.
#   scripts/marketing_capture.sh <Spindle.app> <out dir>
set -uo pipefail
APP="$1"; OUT="$2"
BUNDLE=com.micallb.spindle
WAIT=${WAIT:-14}
mkdir -p "$OUT/stills/native" "$OUT/stills/viewport_web_only" "$OUT/clips/source"
REG="$OUT/captures.tsv"; : > "$REG"
xcrun simctl list devicetypes > "$OUT/devicetypes.txt" 2>&1
xcrun simctl list runtimes > "$OUT/runtimes.txt" 2>&1

pick_type() {
  xcrun simctl list devicetypes -j | python3 -c '
import json,sys,re
types=json.load(sys.stdin)["devicetypes"]
for pat in sys.argv[1:]:
    hits=[t for t in types if re.search(pat, t["name"])]
    if hits:
        hits.sort(key=lambda t: t["name"]); print(hits[-1]["identifier"]+"\t"+hits[-1]["name"]); break' "$@"
}
runtime_for() {
  xcrun simctl list runtimes -j | python3 -c '
import json,sys
want=sys.argv[1]
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable") and r["identifier"].split(".")[-1].startswith("iOS")
    and any(t.get("identifier")==want for t in r.get("supportedDeviceTypes",[]))]
rs.sort(key=lambda r: tuple(int(x) for x in r["version"].split(".")))
print((rs[-1]["identifier"]+"\t"+rs[-1]["version"]) if rs else "")' "$1"
}

# A command that hangs must not hold the whole run: every simulator call below that can stall goes through t().
t() { perl -e 'alarm shift; exec @ARGV' -- "$@" </dev/null; }

COMMON=(-marketingSeed YES -studioTest.mode unlocked -motionLighting NO -haptics NO -mechanicalSounds 0 -browserMode rack -tapeSort shelf)

# id | class (outer = folded/pocket, inner = unfolded/studio) | orientation | launch arguments
# Tape order: 0 Sunday Morning, 1 After Hours, 2 Night Train, 3 Soft Focus, 4 The Long Way Home, 14 Two Sides.
STILLS=(
"01_HERO_INNER_WIDE_ANALOG|inner|l|-environment analogStudio -playerID es88 -playerStyle threeD -crateStyle threeD -captureTape 0 -screenshotPlay YES"
"02_HERO_OUTER_PORTABLE|outer|p|-environment sundayAfternoon -playerID hotline79 -captureTape 0 -screenshotPlay YES"
"03_INNER_PORTRAIT_SHELF|inner|p|-environment bedroom96 -playerID hotline79 -crateStyle threeD -captureTape 0 -screenshotPlay YES"
"04_INNER_WIDE_LIBRARY|inner|l|-environment tokyoTapeWorkshop -playerID silver79 -crateStyle threeD -captureTape 2"
"05_MIDNIGHT_HIFI_PLAYBACK|inner|l|-environment midnightHiFi -playerID es88 -captureTape 1 -screenshotPlay YES"
"06_PLAYER_2D_CLOSE|outer|p|-environment bedroom96 -playerID titanium89 -captureTape 3 -screenshotPlay YES"
"07_PLAYER_3D_ANGLE|outer|p|-environment tokyoTapeWorkshop -playerID chrome80 -playerStyle threeD -captureTape 4 -screenshotPlay YES"
"08_PLAYER_CATALOG|outer|p|-environment midnightHiFi -captureTape 0 -captureScreen players"
"09_STUDIO_JAPANESE_ELECTRONICS|inner|l|-environment japaneseElectronics -playerID s85 -captureTape 2 -screenshotPlay YES"
"10_STUDIO_RECORD_SHOP|inner|l|-environment recordShop -playerID d82 -crateStyle threeD -captureTape 0 -screenshotPlay YES"
"11_STUDIO_CASSETTE_EDITOR|inner|p|-environment japaneseElectronics -captureTape 0 -captureScreen editor -editor.openGroups label -capturePart label"
"12_STUDIO_HARDWARE_EDITOR|inner|p|-environment recordShop -captureTape 1 -captureScreen editor -editor.openGroups shell -capturePart window"
"13_STUDIO_PACKAGING|inner|p|-environment japaneseElectronics -captureTape 0 -captureScreen editor -editor.openGroups packaging -capturePart caseTray"
"14_STUDIO_TWO_SIDES|inner|p|-environment recordShop -captureTape 14 -captureScreen editor -editor.openGroups label -capturePart label -captureSide b"
"15_STUDIO_PRESETS|inner|p|-environment japaneseElectronics -captureTape 1 -captureScreen editor -editor.openGroups presets -capturePart cassette"
)
# id | class | orientation | seconds | launch arguments
CLIPS=(
"V01_NATIVE_PORTABLE_PLAY|outer|p|9|-environment sundayAfternoon -playerID hotline79 -captureTape 0 -screenshotPlay YES"
"V03_NATIVE_LOAD_TAPE|outer|p|10|-environment analogStudio -playerID hotline79 -captureTape 0 -captureLoad YES"
"V05_NATIVE_STUDIO_CUSTOMIZE|inner|p|12|-environment japaneseElectronics -captureTape 0 -captureScreen editor -captureScript editor -editor.openGroups shell -capturePart cassette"
"V06_NATIVE_ENVIRONMENT|inner|l|12|-environment analogStudio -playerID es88 -crateStyle threeD -captureTape 0 -screenshotPlay YES -captureScript environments"
)

# Devices: the foldable if this Xcode simulates one, otherwise an iPhone (outer) and an iPad (inner, viewport only).
DUO=$(pick_type "Duo" "Fold"); IPHONE=$(pick_type "^iPhone 1[7-9] Pro Max$" "Pro Max"); IPAD=$(pick_type "^iPad Pro 13-inch" "^iPad Air 13" "iPad Pro")
echo "Duo type: ${DUO:-none}"; echo "iPhone type: ${IPHONE:-none}"; echo "iPad type: ${IPAD:-none}"

boot() { # label type_line -> sets UDID
  local label="$1" found="$2"
  local type="${found%%$'\t'*}" tname="${found#*$'\t'}"
  local rt; rt=$(runtime_for "$type"); local runtime="${rt%%$'\t'*}" rtv="${rt#*$'\t'}"
  [ -z "$runtime" ] && { echo "no runtime for $tname"; return 1; }
  UDID=$(xcrun simctl create "cap-$label" "$type" "$runtime") || return 1
  DEVNAME="$tname"; DEVRT="$rtv"
  xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b >/dev/null
  xcrun simctl ui "$UDID" appearance dark || true
  xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 --dataNetwork wifi || true
  xcrun simctl install "$UDID" "$APP" || return 1
  echo "== $label: $tname / iOS $rtv ($UDID)"; date
}

# The Duo has two displays (outer = display 1, inner = display 3). Powering the outer one off crashed the system shell in an
# earlier run, so it stays on; for inner scenes the inner display is only switched on, and shot() falls back honestly
# if it still comes out blank.
duo_screen() {
  DISP=""
  [ "$DEVTAG" = "duo" ] || return
  DISP=1
  if [ "$1" = "inner" ]; then
    t 30 xcrun simctl io "$UDID" screenConfig --display=3 power on >/dev/null 2>&1 || echo "  (power on display 3 failed)"
    sleep 3
  fi
}

grant_privacy() {
  # The Apple Music / photos permission sheets would otherwise cover every picture.
  for svc in media-library photos photos-add all; do xcrun simctl privacy "$UDID" grant "$svc" "$BUNDLE" >/dev/null 2>&1 || true; done
}

launch_scene() { # orientation args...
  local orient="$1"; shift
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl install "$UDID" "$APP" || return 1
  grant_privacy
  local extra=(); [ "$orient" = "l" ] && extra=(-captureLandscape YES)
  # shellcheck disable=SC2068
  t 90 xcrun simctl launch "$UDID" "$BUNDLE" "${COMMON[@]}" ${extra[@]+"${extra[@]}"} "$@" >/dev/null
}

shot() { # id class dir-kind
  local id="$1" cls="$2" kind="$3" dir="$OUT/stills/$3"
  local base="$dir/${id}__${DEVTAG}"
  if [ -n "${DISP:-}" ]; then
    if [ "$cls" = "inner" ]; then
      local f3="$OUT/stills/native/${id}__duo-inner.png"
      if t 60 xcrun simctl io "$UDID" screenshot --type=png --display=3 "$f3" >/dev/null 2>"$OUT/err.txt" && [ "$(wc -c < "$f3")" -gt 200000 ]; then
        echo -e "$id\t$cls\tnative\t$DEVNAME (inner display)\t$DEVRT\t$(basename "$f3")" >> "$REG"; echo "  $id -> $(basename "$f3") (native inner)"; return
      fi
      rm -f "$f3"; echo "  $id: inner display blank, using the outer display in the studio layout (viewport only)"
      local ff="$OUT/stills/viewport_web_only/${id}__duo-outer-forced-studio-layout.png"
      if t 60 xcrun simctl io "$UDID" screenshot --type=png --display=1 "$ff" >/dev/null 2>"$OUT/err.txt"; then
        echo -e "$id\t$cls\tviewport_web_only\t$DEVNAME (outer display, studio layout forced)\t$DEVRT\t$(basename "$ff")" >> "$REG"; echo "  $id -> $(basename "$ff")"
      else echo "  $id: screenshot failed: $(tr '\n' ' ' < "$OUT/err.txt" | cut -c1-200)"; fi
      return
    fi
    local fo="$OUT/stills/native/${id}__duo-outer.png"
    if t 60 xcrun simctl io "$UDID" screenshot --type=png --display=1 "$fo" >/dev/null 2>"$OUT/err.txt"; then
      echo -e "$id\t$cls\t$kind\t$DEVNAME (outer display)\t$DEVRT\t$(basename "$fo")" >> "$REG"; echo "  $id -> $(basename "$fo")"
    else echo "  $id: screenshot failed: $(tr '\n' ' ' < "$OUT/err.txt" | cut -c1-200)"; fi
    return
  fi
  if t 60 xcrun simctl io "$UDID" screenshot --type=png "$base.png" >/dev/null 2>"$OUT/err.txt"; then
    echo -e "$id\t$cls\t$kind\t$DEVNAME\t$DEVRT\t$(basename "$base.png")" >> "$REG"; echo "  $id -> $(basename "$base.png")"
  else
    local got=""
    for disp in $(grep -oE -- '--display=[0-9]+ +[^ ]+ +\([^)]*\) +[0-9]+x[0-9]+' "$OUT/err.txt" | awk '{sub("--display=","",$1); print $1 ":" $NF}' | sort -u); do
      local n="${disp%%:*}" size="${disp#*:}"
      if xcrun simctl io "$UDID" screenshot --type=png --display="$n" "${base}-display${n}-${size}.png" >/dev/null 2>&1; then
        echo -e "$id\t$cls\t$kind\t$DEVNAME (display $n)\t$DEVRT\t$(basename "${base}-display${n}-${size}.png")" >> "$REG"; got="$got $size"
      fi
    done
    [ -n "$got" ] && echo "  $id (displays:$got)" || echo "  $id: screenshot failed: $(tr '\n' ' ' < "$OUT/err.txt" | cut -c1-300)"
  fi
}

run_stills() { # class-filter  device-label  type_line  kind  tag
  local want="$1" label="$2" type="$3" kind="$4"; DEVTAG="$5"
  boot "$label" "$type" || { echo "boot failed for $label"; return; }
  # A warm-up launch, so the first scene isn't the first the simulator has seen.
  launch_scene p -captureTape 0 >/dev/null 2>&1; sleep 25
  echo "REC_DISPLAY=${REC_DISPLAY:-unset}"
  for e in "${STILLS[@]}"; do
    IFS='|' read -r id cls orient args <<<"$e"
    [ "$cls" = "$want" ] || [ "$want" = "all" ] || continue
    local layout=(-layoutMode studio); [ "$cls" = "outer" ] && layout=(-layoutMode portable)
    duo_screen "$cls"
    # shellcheck disable=SC2086
    launch_scene "$orient" "${layout[@]}" $args || { echo "  $id: launch failed"; continue; }
    sleep "$WAIT"; shot "$id" "$cls" "$kind"; date
  done
  run_clips_for "$want"
  xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true; xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
}

run_clips_for() {
  local want="$1"
  for e in "${CLIPS[@]}"; do
    IFS='|' read -r id cls orient secs args <<<"$e"
    [ "$cls" = "$want" ] || [ "$want" = "all" ] || continue
    local layout=(-layoutMode studio); [ "$cls" = "outer" ] && layout=(-layoutMode portable)
    duo_screen "$cls"; REC_DISPLAY="$DISP"
    local f="$OUT/clips/source/${id}__${DEVTAG}.mov"
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    xcrun simctl uninstall "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    xcrun simctl install "$UDID" "$APP" || continue
    grant_privacy
    xcrun simctl io "$UDID" recordVideo --codec h264 --force ${REC_DISPLAY:+--display=$REC_DISPLAY} "$f" >/dev/null 2>"$OUT/rec.txt" &
    local rec=$!; sleep 2
    local extra=(); [ "$orient" = "l" ] && extra=(-captureLandscape YES)
    # shellcheck disable=SC2086
    t 90 xcrun simctl launch "$UDID" "$BUNDLE" "${COMMON[@]}" ${extra[@]+"${extra[@]}"} "${layout[@]}" $args >/dev/null
    sleep "$secs"
    kill -INT "$rec" 2>/dev/null; wait "$rec" 2>/dev/null
    if [ -s "$f" ]; then echo -e "$id\t$cls\tclip\t$DEVNAME\t$DEVRT\t$(basename "$f")" >> "$REG"; echo "  $id -> $(basename "$f")"; else echo "  $id: recording failed: $(head -c 300 "$OUT/rec.txt")"; fi
  done
}

if [ -n "$DUO" ]; then
  run_stills all duo "$DUO" native duo
else
  [ -n "$IPHONE" ] && run_stills outer iphone "$IPHONE" native iphone
  [ -n "$IPAD" ] && run_stills inner ipad "$IPAD" viewport_web_only ipad-viewport
fi
rm -f "$OUT/err.txt" "$OUT/rec.txt"
