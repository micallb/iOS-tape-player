#!/usr/bin/env bash
# Bring the sideloaded app's latest work (the development branch) into the App Store
# branch, then point out anything new that the App Store won't take.
#
#   scripts/sync_from_main.sh [development-branch] [app-store-branch]
set -euo pipefail
DEV=${1:-claude/sharp-ptolemy-miu2v8}
PROD=${2:-claude/loving-faraday-qrd8gw}

git fetch origin "$DEV" "$PROD"
git checkout "$PROD"
git merge --ff-only "origin/$PROD" 2>/dev/null || true
BEFORE=$(git rev-parse HEAD)
if ! git merge --no-edit "origin/$DEV"; then
  echo
  echo "Merge conflicts. Keep the development branch's change and put the App Store"
  echo "difference back inside its '#if APPSTORE' block, then: git add -A && git commit"
  exit 1
fi

echo
echo "== Checking what the merge brought in for things the App Store build can't ship"
warn=0
check() { # pattern, why, [where]
  local hits
  # Only lines the merge added, as "file: line".
  hits=$(git diff -U0 "$BEFORE" HEAD -- ${3:-App} \
    | awk '/^\+\+\+ /{f=substr($0,7)} /^\+[^+]/{print f": "substr($0,2)}' \
    | grep -E "$1" | grep -vE '^[^:]+:\s*//' || true)
  if [ -n "$hits" ]; then
    echo; echo "!! $2"; echo "$hits" | sed 's/^/   /'; warn=1
  fi
}
check 'NSSelectorFromString|NSClassFromString|unsafeBitCast|dlopen|dlsym|method_exchange' \
      "Runtime tricks: often private API. Must be inside '#if !APPSTORE' or replaced."
check 'Mozilla/5\.0|itsliveradio|radio-browser|music\.apple\.com/[a-z]+/(radio|browse)' \
      "Pretending to be a browser, or Apple's undocumented services. Not in the App Store build."
check 'NSExtension|app-extension|com\.apple\.security|UIBackgroundModes' \
      "New extension, entitlement or background mode: it may need App Store setup (see docs/APP_STORE.md)." .
check 'systemUptime|mach_absolute_time|volumeAvailableCapacity|creationDate|modificationDate|activeInputModes' \
      "Required-reason API: add it to AppStore/Privacy/App/PrivacyInfo.xcprivacy if it's new."
if git diff --name-only "$BEFORE" HEAD | grep -qx project.yml; then
  echo; echo "!! project.yml changed: check new capabilities, entitlements or Info.plist keys"
  echo "   may need matching App Store setup (appstore.yml, the App ID's capabilities)."
  git diff "$BEFORE" HEAD -- project.yml | sed 's/^/   /'
  warn=1
fi
echo
[ $warn = 0 ] && echo "Nothing to look at." || echo "Look over the notes above. Code that's only for the sideloaded build goes inside '#if !APPSTORE'."
echo "Push with: git push origin $PROD   (the App Store build checks it compiles)"
