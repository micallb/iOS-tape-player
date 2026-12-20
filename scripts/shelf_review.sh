#!/usr/bin/env bash
# TEMPORARY (portrait-shelf review only; removed before review).
# Runs the UI tests built by `xcodebuild build-for-testing` (derived data in ./build) on an
# iPhone Duo simulator and on a phone, saving screenshots, logs and results per device.
#   scripts/shelf_review.sh <out dir>
set -uo pipefail
OUT="$1"
mkdir -p "$OUT"
ONLY="${ONLY:-}"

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

runtime_for() {
  xcrun simctl list runtimes -j | python3 -c '
import json,sys
want=sys.argv[1]
rs=[r for r in json.load(sys.stdin)["runtimes"] if r.get("isAvailable") and r["identifier"].split(".")[-1].startswith("iOS")
    and any(t.get("identifier")==want for t in r.get("supportedDeviceTypes",[]))]
rs.sort(key=lambda r: tuple(int(x) for x in r["version"].split(".")))
print(rs[-1]["identifier"] if rs else "")' "$1"
}

run_on() {
  local label="$1" tests="$2"; shift 2
  local found; found=$(pick_type "$@")
  if [ -z "$found" ]; then echo "== $label: no device type ($*), skipped"; return; fi
  local type="${found%%$'\t'*}" tname="${found#*$'\t'}"
  local runtime; runtime=$(runtime_for "$type")
  echo "== $label: $tname ($runtime)"
  local udid; udid=$(xcrun simctl create "shelf-$label" "$type" "$runtime") || { echo "create failed"; return; }
  xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance dark || true
  mkdir -p "$OUT/$label"
  echo "$tname / $runtime" > "$OUT/$label/DEVICE.txt"
  local only=()
  for t in $tests; do only+=("-only-testing:SpindleUITests/ShelfReviewTests/$t"); done
  TEST_RUNNER_SHOTS_DIR="$PWD/$OUT/$label" xcodebuild test-without-building -project Spindle.xcodeproj -scheme Spindle \
    -derivedDataPath build -destination "id=$udid" -resultBundlePath "$OUT/$label/result.xcresult" \
    "${only[@]}" 2>&1 | grep -E "Test Case|error:|failed|passed|\[test" | tee "$OUT/$label/xcodebuild.txt"
  mkdir -p "$OUT/$label/attachments"
  xcrun xcresulttool export attachments --path "$OUT/$label/result.xcresult" --output-path "$OUT/$label/attachments" >/dev/null 2>&1 || true
  xcrun xcresulttool get test-results tests --path "$OUT/$label/result.xcresult" > "$OUT/$label/tests.json" 2>/dev/null || true
  # Screen sizes, for the record.
  for p in "$OUT/$label"/*.png; do [ -f "$p" ] && sips -g pixelWidth -g pixelHeight "$p" | tail -2 | tr -d ' ' | tr '\n' ' ' | sed "s|^|$(basename "$p"): |" && echo; done > "$OUT/$label/sizes.txt"
  xcrun simctl shutdown "$udid" || true
  xcrun simctl delete "$udid" || true
}

DUO_TESTS="testCountsAnalogStudio testCountsMidnightHiFi testSwipeTapLoadAnalogStudio testSwipeTapLoadMidnightHiFi testRotationAndRelaunch testOffline testTwoDRackUnchanged"
run_on iphone-duo "${ONLY:-$DUO_TESTS}" "Duo" "Fold"
run_on iphone-cover "testCoverSheetCrateUnchanged" "^iPhone 1[7-9] Pro Max$" "Pro Max"
