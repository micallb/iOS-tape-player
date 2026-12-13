#!/usr/bin/env bash
# Boots simulators, launches the app in each layout and saves screenshots.
# Usage: ci_screens.sh <path/to/Spindle.app> <outdir>
set -u
APP="$1"; OUT="$2"
mkdir -p "$OUT"
BUNDLE=com.micallb.spindle

xcrun simctl list devicetypes > "$OUT/devicetypes.txt" 2>&1
xcrun simctl list runtimes > "$OUT/runtimes.txt" 2>&1

RUNTIME=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("platform")=="iOS" and r.get("isAvailable")]
rs.sort(key=lambda r:[int(x) for x in r["version"].split(".")])
print(rs[-1]["identifier"] if rs else "")')
echo "runtime: $RUNTIME" | tee "$OUT/log.txt"

pick() { # first device type whose name matches the regex
  xcrun simctl list devicetypes -j | python3 -c '
import json,re,sys
pat=sys.argv[1]
ts=[t for t in json.load(sys.stdin)["devicetypes"] if re.search(pat,t["name"]) and "iPhone" in t["name"]]
ts.sort(key=lambda t:t["name"])
print(ts[-1]["identifier"] if ts else "")' "$1"
}

shoot() { # name devicetype modes...
  local name="$1" type="$2"; shift 2
  [ -z "$type" ] && { echo "skip $name: no device type" | tee -a "$OUT/log.txt"; return; }
  local udid
  udid=$(xcrun simctl create "shot-$name" "$type" "$RUNTIME") || { echo "create failed $name" | tee -a "$OUT/log.txt"; return; }
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b > /dev/null 2>&1
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null || true
  xcrun simctl install "$udid" "$APP" || { echo "install failed $name" | tee -a "$OUT/log.txt"; return; }
  for mode in "$@"; do
    xcrun simctl launch "$udid" "$BUNDLE" -layoutMode "$mode" -screenshotPlay YES >> "$OUT/log.txt" 2>&1
    sleep 9
    xcrun simctl io "$udid" screenshot "$OUT/${name}_${mode}.png" >> "$OUT/log.txt" 2>&1
    xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null || true
    sleep 1
  done
  xcrun simctl shutdown "$udid" 2>/dev/null || true
}

DUO=$(pick 'Duo|Fold')
PHONE=$(pick '^iPhone 1[6-9] Pro$|^iPhone 1[6-9]$')
echo "duo: $DUO phone: $PHONE" | tee -a "$OUT/log.txt"
shoot duo "$DUO" auto portable
shoot phone "$PHONE" auto studio
ls -la "$OUT" | tee -a "$OUT/log.txt"
exit 0
