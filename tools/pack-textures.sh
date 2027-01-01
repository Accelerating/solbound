#!/bin/sh
# Offline distribution encodes. Never use the already compressed output as
# input for the next build. Ordinary npm builds use the prebuilt files.
set -eu
cd "$(dirname "$0")"
source_dir="$PWD/texture-sources"
out="$PWD/../textures"
mkdir -p "$out/medium"
cd "$source_dir"

encode(){
  avifenc -j 4 -s 6 -q "$1" --creation-time 1 --modification-time 1 \
    --ignore-exif --ignore-xmp --ignore-icc "$2" "$3" >/dev/null
}
cwebp -quiet -m 5 -q 76 preview.jpg -o "$out/preview.webp"
for name in stars_milky_way mercury-mdis venus earth_daymap jupiter saturn uranus earth_nightmap clouds; do
  case "$name" in
    clouds) q=67 ;;
    earth_daymap|jupiter|mercury-mdis) q=60 ;;
    *) q=56 ;;
  esac
  encode "$q" "$name.jpg" "$out/$name.avif"
  cwebp -quiet -m 5 -q 81 "medium/$name.jpg" -o "$out/medium/$name.webp"
done

# The lower half encodes elevation, not colour. Both boundaries are
# JPEG block-aligned. Copy those coefficients without requantizing.
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
for name in mars moon; do
  jpegtran -perfect -optimize -crop 4096x2048+0+2048 "$name.jpg" > "$out/$name-dem.jpg"
  jpegtran -perfect -optimize -crop 4096x2048+0+0 "$name.jpg" > "$temp/albedo.jpg"
  encode 62 "$temp/albedo.jpg" "$out/$name.avif"
  cp "medium/$name.jpg" "$out/medium/$name.jpg"
done
for dir in '' 'medium/'; do
  cwebp -quiet -lossless -m 6 "${dir}mercury-dem.png" -o "$out/${dir}mercury-dem.webp"
done
wc -c "$out"/*.* "$out"/medium/*.*
