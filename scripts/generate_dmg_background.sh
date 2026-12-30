#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
input="${root}/Assets/dmg_background.svg"
output="${root}/Assets/dmg_background.tiff"
width=760
height=428

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      echo "Usage: $0 [input.svg|input.png]"
      exit 0
      ;;
    *) input="$arg" ;;
  esac
done

if [[ ! -f "$input" ]]; then
  echo "Input file not found: $input" >&2
  exit 1
fi

if ! command -v tiffutil >/dev/null 2>&1 || ! command -v sips >/dev/null 2>&1; then
  echo "Need macOS sips and tiffutil to build $output." >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

bg_1x="$tmp/bg_1x.png"
bg_2x="$tmp/bg_2x.png"

render_png() {
  local src="$1" out="$2" w="$3" h="$4"
  if [[ "$src" == *.svg ]]; then
    if command -v rsvg-convert >/dev/null 2>&1; then
      rsvg-convert -w "$w" -h "$h" "$src" -o "$out"
    elif command -v magick >/dev/null 2>&1; then
      magick -background none -density 144 "$src" -resize "${w}x${h}!" -depth 8 "PNG32:$out"
    else
      echo "Need rsvg-convert or ImageMagick (magick) to rasterize SVG." >&2
      exit 1
    fi
  else
    sips -z "$h" "$w" "$src" --out "$out" >/dev/null
  fi
}

render_png "$input" "$bg_1x" "$width" "$height"
render_png "$input" "$bg_2x" "$((width * 2))" "$((height * 2))"

sips -s dpiWidth 72 -s dpiHeight 72 "$bg_1x" >/dev/null
sips -s dpiWidth 144 -s dpiHeight 144 "$bg_2x" >/dev/null

tiffutil -cathidpicheck "$bg_1x" "$bg_2x" -out "$output"
echo "Generated $output"
