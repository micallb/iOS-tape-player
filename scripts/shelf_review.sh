#!/usr/bin/env bash
# TEMPORARY (portrait-shelf review only; removed before review).
# Runs the UI tests built by `xcodebuild build-for-testing` (derived data in ./build) on an
# iPhone Duo simulator and on a phone, saving logs and results per device (no screenshots).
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
  xcrun xcresulttool get test-results tests --path "$OUT/$label/result.xcresult" > "$OUT/$label/tests.json" 2>/dev/null || true
  xcrun simctl shutdown "$udid" || true
  xcrun simctl delete "$udid" || true
}

# The Duo simulator doesn't turn the app, so turning is tried on the iPad below.
DUO_TESTS="testSwipeTapLoadAnalogStudio testSwipeTapLoadMidnightHiFi"
run_on iphone-duo "${ONLY:-$DUO_TESTS}" "Duo" "Fold"
# A bigger portrait screen in the studio layout, about the opened Duo's inner screen.
run_on ipad-mini "testCountsAnalogStudio testSwipeTapLoadMidnightHiFi testRotationAndRelaunch testTwoDRackUnchanged" "^iPad mini \\(A17" "^iPad Air 11" "^iPad \\(A16"
# (the cover-screen crate passed on the earlier run, unchanged since)
: run_on iphone-cover "testCoverSheetCrateUnchanged" "^iPhone 1[7-9] Pro Max$" "Pro Max"
