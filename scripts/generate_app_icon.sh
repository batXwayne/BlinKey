#!/usr/bin/env bash
# Generates Assets/AppIcon.icns and Assets/AppIcon.icon from a 1024x1024 PNG or SVG.
# Usage:
#   ./scripts/generate_app_icon.sh [input.png|input.svg] [--keep-iconset]
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
input="${root}/Assets/app_icon.png"
keep_iconset=0

for arg in "$@"; do
  case "$arg" in
    --keep-iconset) keep_iconset=1 ;;
    -h|--help)
      echo "Usage: $0 [input.png|input.svg] [--keep-iconset]"
      exit 0
      ;;
    *) input="$arg" ;;
  esac
done

if [[ ! -f "$input" ]]; then
  echo "Input file not found: $input" >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

master="$tmp/master.png"
bleed="$tmp/bleed.png"

render_svg() {
  local svg="$1" out="$2" size="$3"
  if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert -w "$size" -h "$size" "$svg" -o "$out"
  elif command -v magick >/dev/null 2>&1; then
    magick -background none -density 144 "$svg" -resize "${size}x${size}!" -depth 8 "PNG32:$out"
  else
    echo "Need rsvg-convert or ImageMagick (magick) to rasterize SVG on this machine." >&2
    echo "Tip: export a 1024x1024 PNG and pass it to $0 path/to/icon.png" >&2
    exit 1
  fi
}

if [[ "$input" == *.svg ]]; then
  render_svg "$input" "$master" 1024
else
  if command -v sips >/dev/null 2>&1; then
    sips -z 1024 1024 "$input" --out "$master" >/dev/null
  elif command -v magick >/dev/null 2>&1; then
    magick "$input" -resize 1024x1024! -depth 8 "PNG32:$master"
  else
    cp "$input" "$master"
  fi
fi

# For AppIcon.icon (macOS 26+ Liquid Glass), crop outer transparent margin if present
# so the keycap fills the system squircle edge-to-edge without an extra border.
if python3 -c "import PIL" >/dev/null 2>&1; then
  python3 - "$master" "$bleed" << 'PY'
import sys
from PIL import Image

im = Image.open(sys.argv[1]).convert("RGBA")
bbox = im.getbbox()
if bbox and bbox != (0, 0, im.width, im.height):
    cropped = im.crop(bbox).resize((1024, 1024), Image.Resampling.LANCZOS)
    # Sample midpoint along top/bottom/side inner pixels for corner fill
    c = cropped.getpixel((512, 10))[:3]
    bg = Image.new("RGBA", (1024, 1024), (*c, 255))
    bg.alpha_composite(cropped)
    bg.save(sys.argv[2], format="PNG", optimize=True)
else:
    im.save(sys.argv[2], format="PNG", optimize=True)
PY
elif command -v magick >/dev/null 2>&1; then
  magick "$master" -trim +repage -resize 1024x1024! -background "#1C1C1C" -alpha remove -alpha off -depth 8 "PNG32:$bleed"
else
  cp "$master" "$bleed"
fi

# Update Assets/AppIcon.icon
mkdir -p "$root/Assets/AppIcon.icon/Assets"
cp "$bleed" "$root/Assets/AppIcon.icon/Assets/keycap.png"
cat > "$root/Assets/AppIcon.icon/icon.json" << 'JSON'
{
  "fill": "automatic",
  "groups": [
    {
      "layers": [
        {
          "glass": false,
          "image-name": "keycap.png",
          "name": "keycap",
          "position": {
            "scale": 1,
            "translation-in-points": [0, 0]
          }
        }
      ],
      "shadow": {
        "kind": "neutral",
        "opacity": 0
      },
      "translucency": {
        "enabled": false,
        "value": 0
      }
    }
  ],
  "supported-platforms": {
    "squares": "shared"
  }
}
JSON

# Generate Assets/AppIcon.icns
if [[ "$(uname -s)" == "Darwin" ]]; then
  iconset="$tmp/AppIcon.iconset"
  if [[ "$keep_iconset" -eq 1 ]]; then
    iconset="$root/Assets/AppIcon.iconset"
    rm -rf "$iconset"
  fi
  mkdir -p "$iconset"
  for pair in \
    "16 icon_16x16.png" \
    "32 icon_16x16@2x.png" \
    "32 icon_32x32.png" \
    "64 icon_32x32@2x.png" \
    "128 icon_128x128.png" \
    "256 icon_128x128@2x.png" \
    "256 icon_256x256.png" \
    "512 icon_256x256@2x.png" \
    "512 icon_512x512.png" \
    "1024 icon_512x512@2x.png"; do
    px="${pair%% *}"
    name="${pair#* }"
    sips -z "$px" "$px" "$master" --out "$iconset/$name" >/dev/null
  done
  iconutil -c icns "$iconset" -o "$root/Assets/AppIcon.icns"
else
  python3 - "$master" "$root/Assets/AppIcon.icns" << 'PY'
import io, struct, sys
from PIL import Image

master = Image.open(sys.argv[1]).convert("RGBA")
entries = [
    (b"icp4", 16),
    (b"ic11", 32),
    (b"icp5", 32),
    (b"ic12", 64),
    (b"icp6", 64),
    (b"ic07", 128),
    (b"ic13", 256),
    (b"ic08", 256),
    (b"ic14", 512),
    (b"ic09", 512),
    (b"ic10", 1024),
]
pngs = {}
for sz in sorted({s for _, s in entries}):
    im = master if master.size == (sz, sz) else master.resize((sz, sz), Image.Resampling.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, format="PNG", optimize=True)
    pngs[sz] = buf.getvalue()

chunks = [(t, 8 + len(pngs[s]), pngs[s]) for t, s in entries]
total = 8 + (8 + 8 * len(chunks)) + sum(c[1] for c in chunks)
with open(sys.argv[2], "wb") as f:
    f.write(b"icns")
    f.write(struct.pack(">I", total))
    f.write(b"TOC ")
    f.write(struct.pack(">I", 8 + 8 * len(chunks)))
    for t, l, _ in chunks:
        f.write(t)
        f.write(struct.pack(">I", l))
    for t, l, p in chunks:
        f.write(t)
        f.write(struct.pack(">I", l))
        f.write(p)
PY
fi

echo "Generated $root/Assets/AppIcon.icns and $root/Assets/AppIcon.icon"
