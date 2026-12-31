#!/bin/zsh
# Builds the universal app and packages build/BlinKey.dmg with the custom installer window.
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

./scripts/build.sh --universal

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
cp -R build/BlinKey.app "$staging/"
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
  --app-drop-link 542 132 \
  --overwrite \
  --format UDZO \
  "build/BlinKey.dmg" \
  "$staging"
echo "Built build/BlinKey.dmg"
