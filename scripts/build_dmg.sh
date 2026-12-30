#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."

if ! command -v create-dmg >/dev/null 2>&1; then
  echo "create-dmg not found. Install it with: brew install create-dmg" >&2
  exit 1
fi

if [[ ! -f Assets/dmg_background.tiff ]]; then
  echo "Assets/dmg_background.tiff not found. Run: ./scripts/generate_dmg_background.sh" >&2
  exit 1
fi

app=build/BlinKey.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
binary="$app/Contents/MacOS/BlinKey"

slices=()
for arch in arm64 x86_64; do
  flags=(-c release --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch")
  swift build $flags
  slices+=("$(swift build $flags --show-bin-path)/BlinKey")
done
lipo -create $slices -output "$binary"

cp Info.plist "$app/Contents/Info.plist"
cp Assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
if xcrun --find actool >/dev/null 2>&1; then
  partial=$(mktemp)
  xcrun actool Assets/AppIcon.icon \
    --compile "$app/Contents/Resources" \
    --app-icon AppIcon \
    --platform macosx \
    --minimum-deployment-target 26.0 \
    --target-device mac \
    --include-all-app-icons \
    --output-partial-info-plist "$partial" < /dev/null
  rm -f "$partial"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$app/Contents/Info.plist" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Set :CFBundleIconName AppIcon" "$app/Contents/Info.plist"
fi
codesign --force --sign - "$app"
echo "Built $app"

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
cp -R "$app" "$staging/"
rm -f build/BlinKey.dmg
create-dmg \
  --volname "BlinKey" \
  --volicon "Assets/AppIcon.icns" \
  --background "Assets/dmg_background.tiff" \
  --window-pos 200 120 \
  --window-size 760 456 \
  --icon-size 88 \
  --text-size 11 \
  --icon "BlinKey.app" 218 132 \
  --hide-extension "BlinKey.app" \
  --app-drop-link 542 132 \
  --overwrite \
  --format UDZO \
  "build/BlinKey.dmg" \
  "$staging"
echo "Built build/BlinKey.dmg"
