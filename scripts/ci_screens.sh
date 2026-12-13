#!/usr/bin/env bash
# Boots simulators, launches the app in each layout and saves screenshots.
# Usage: ci_screens.sh <path/to/Spindle.app> <outdir>
set -u
APP="$1"; OUT="$2"
mkdir -p "$OUT"
BUNDLE=com.micallb.spindle

xcrun simctl list devicetypes > "$OUT/devicetypes.txt" 2>&1
xcrun simctl list runtimes > "$OUT/runtimes.txt" 2>&1
xcrun simctl help > "$OUT/simctl_help.txt" 2>&1
xcrun simctl io help >> "$OUT/simctl_help.txt" 2>&1
for c in fold posture hinge display device; do xcrun simctl help $c >> "$OUT/simctl_help.txt" 2>&1; done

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
    if ! xcrun simctl io "$udid" screenshot "$OUT/${name}_${mode}.png" >> "$OUT/log.txt" 2>&1; then
      for d in 1 2 3 4; do
        xcrun simctl io "$udid" screenshot --display=$d "$OUT/${name}_${mode}_d$d.png" >> "$OUT/log.txt" 2>&1 || true
      done
    fi
    xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null || true
    sleep 1
  done
  xcrun simctl shutdown "$udid" 2>/dev/null || true
}

DUO=$(pick 'Duo|Fold')
PHONE=$(xcrun simctl list devicetypes -j | python3 -c '
import json,sys
ts=[t for t in json.load(sys.stdin)["devicetypes"] if t["name"].startswith("iPhone") and "Duo" not in t["name"] and "Pro Max" not in t["name"] and "Plus" not in t["name"] and "Air" not in t["name"]]
print("\n".join(t["identifier"] for t in ts))' | tail -4)
echo "duo: $DUO phone: $PHONE" | tee -a "$OUT/log.txt"
shoot duo "$DUO" auto portable
for t in $PHONE; do
  if xcrun simctl create probe "$t" "$RUNTIME" > /tmp/probe 2>/dev/null; then
    xcrun simctl delete "$(cat /tmp/probe)"; shoot phone "$t" auto studio; break
  fi
done
ls -la "$OUT" | tee -a "$OUT/log.txt"
exit 0
