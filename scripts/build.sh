#!/bin/zsh
# Builds build/BlinKey.app for this Mac. Needs only the Xcode command line tools.
#   --universal   build for Apple silicon and Intel
#   --dmg         same, and package a plain build/BlinKey-plain.dmg
set -euo pipefail
cd "${0:A:h}/.."
app=build/BlinKey.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
binary="$app/Contents/MacOS/BlinKey"

if [[ "${1:-}" == --universal || "${1:-}" == --dmg ]]; then
  slices=()
  for arch in arm64 x86_64; do
    flags=(-c release --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch")
    swift build $flags
    slices+=("$(swift build $flags --show-bin-path)/BlinKey")
  done
  lipo -create $slices -output "$binary"
else
  swift build -c release
  cp .build/release/BlinKey "$binary"
fi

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

if [[ "${1:-}" == --dmg ]]; then
  staging=$(mktemp -d)
  trap 'rm -rf "$staging"' EXIT
  cp -R "$app" "$staging/"
  ln -s /Applications "$staging/Applications"
  hdiutil create -quiet -volname BlinKey -srcfolder "$staging" -format UDZO -ov build/BlinKey-plain.dmg
  echo "Built build/BlinKey-plain.dmg"
fi
