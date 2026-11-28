#!/bin/zsh
# Build the app and open it, without opening Xcode.
#   ./run.sh         on the iPhone simulator
#   ./run.sh phone   on your iPhone (plugged in, or on the same Wi-Fi)
set -e
cd "$(dirname "$0")"

BUNDLE=com.mmmarieee.flashcards
SIM="iPhone 18 Pro"

if [[ "$1" == "phone" ]]; then
  # the first real iPhone that's connected
  JSON=$(mktemp)
  xcrun devicectl list devices --json-output "$JSON" >/dev/null
  PHONE=$(python3 -I -c '
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    if d.get("hardwareProperties", {}).get("reality") == "physical" and d.get("connectionProperties", {}).get("tunnelState") != "unavailable":
        print(d["hardwareProperties"]["udid"]); break
' "$JSON")
  rm -f "$JSON"
  if [[ -z "$PHONE" ]]; then echo "No iPhone found. Plug it in and unlock it."; exit 1; fi

  echo "Building for your iPhone…"
  xcodebuild -project Flashcards.xcodeproj -scheme Flashcards \
    -destination "id=$PHONE" -allowProvisioningUpdates \
    -derivedDataPath build -quiet build
  echo "Installing…"
  xcrun devicectl device install app --device "$PHONE" build/Build/Products/Debug-iphoneos/Flashcards.app >/dev/null
  xcrun devicectl device process launch --terminate-existing --device "$PHONE" "$BUNDLE" >/dev/null
  echo "Running on your iPhone."
else
  echo "Building for the simulator…"
  xcodebuild -project Flashcards.xcodeproj -scheme Flashcards \
    -destination "platform=iOS Simulator,name=$SIM" \
    -derivedDataPath build -quiet build
  xcrun simctl boot "$SIM" 2>/dev/null || true
  open -a Simulator
  xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Flashcards.app
  xcrun simctl terminate booted "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch booted "$BUNDLE" >/dev/null
  echo "Running in the simulator."
fi
