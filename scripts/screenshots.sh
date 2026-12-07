#!/usr/bin/env bash
# Screenshots of every flow on iPhone and iPad, light and dark, plus the game at the largest
# accessibility text size, into docs/verification/screenshots (UITests/Verification/ScreenshotTour),
# as half-size JPEGs.
#   scripts/screenshots.sh [iphone|ipad …]      default: both
# With --store, the App Store set instead: full size, from a 6.9" iPhone and a 13" iPad, light, into
# build/app-store-screenshots (git-ignored).
#   scripts/screenshots.sh --store [iphone|ipad …]
set -euo pipefail
source "$(dirname "$0")/env.sh"
store=false
if [ "${1:-}" = "--store" ]; then store=true; shift; fi
out="$REPO_ROOT/docs/verification/screenshots"
appearances="light dark"
if $store; then
  out="$REPO_ROOT/build/app-store-screenshots"
  appearances="light"
  IPHONE="${STORE_IPHONE:-iPhone 17 Pro Max}"
fi
mkdir -p "$out"
devices=("$@")
[ ${#devices[@]} -gt 0 ] || devices=(iphone ipad)
# set_language udid locale language… (the simulator needs a restart to apply it)
set_language() {
  local udid=$1 locale=$2
  shift 2
  xcrun simctl spawn "$udid" defaults write -g AppleLocale "$locale"
  xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array "$@"
  xcrun simctl shutdown "$udid"
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b >/dev/null
}
for kind in "${devices[@]}"; do
  case "$kind" in
    iphone) name="$IPHONE" ;;
    ipad) name="$IPAD" ;;
    *) echo "unknown device $kind" >&2; exit 2 ;;
  esac
  udid=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
d = json.load(sys.stdin)['devices']
print(next(x['udid'] for rt, xs in d.items() if rt.endswith('iOS-${IOS_VERSION//./-}') for x in xs if x['name'] == '''$name'''))")
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  if $store; then
    # Spanish system language (the iPad status bar shows the date), put back at the end.
    languages=$(xcrun simctl spawn "$udid" defaults read -g AppleLanguages | tr -d '()" \n' | tr ',' ' ')
    locale=$(xcrun simctl spawn "$udid" defaults read -g AppleLocale)
    set_language "$udid" es_ES es-ES
  fi
  # Fixed status bar, like App Store screenshots.
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  for appearance in $appearances; do
    xcrun simctl ui "$udid" appearance "$appearance"
    if $store; then
      tests=(-only-testing:ContrarrelojUITests/ScreenshotTour/testStoreShots)
      prefix="$kind-"
    else
      tests=(-only-testing:ContrarrelojUITests/ScreenshotTour/testTour)
      [ "$appearance" = light ] && tests+=(-only-testing:ContrarrelojUITests/ScreenshotTour/testGameAtLargestText)
      prefix="$kind-$appearance-"
    fi
    TEST_RUNNER_SCREENSHOTS_DIR="$out" TEST_RUNNER_SCREENSHOTS_PREFIX="$prefix" \
      xcodebuild test -quiet -project "$REPO_ROOT/Contrarreloj.xcodeproj" -scheme Contrarreloj \
      -destination "id=$udid" -derivedDataPath "$DERIVED" "${tests[@]}"
  done
  xcrun simctl ui "$udid" appearance light
  xcrun simctl status_bar "$udid" clear
  # shellcheck disable=SC2086 # one argument per language
  if $store; then set_language "$udid" "$locale" $languages; fi
done
# JPEG. For review, half resolution: enough to check text and colours without bloating the
# repository. For the store, the device's own size (App Store Connect rejects any other).
for f in "$out"/*.png; do
  [ -e "$f" ] || continue
  quality=95
  if ! $store; then
    quality=80
    w=$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')
    h=$(sips -g pixelHeight "$f" | awk '/pixelHeight/{print $2}')
    sips -Z $(( (w > h ? w : h) / 2 )) "$f" >/dev/null
  fi
  sips -s format jpeg -s formatOptions "$quality" "$f" --out "${f%.png}.jpg" >/dev/null && rm "$f"
done
ls "$out" | wc -l | xargs echo "screenshots:"
