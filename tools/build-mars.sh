#!/bin/sh
set -eu
# Supply a directory with the eight Viking tiles and the MOLA grid.
input=${1:?Expected path to Mars source files}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for lat in n s; do
  for lon in 225 315 045 135; do
    magick "$input/mars45$lat$lon.png" -colorspace Gray -resize 1024x1024 -strip "$work/$lon.png"
  done
  magick "$work/225.png" "$work/315.png" "$work/045.png" "$work/135.png" +append "$work/$lat.png"
done
# MOLA starts at 0 E, Viking starts at 180 W. Match the prime meridians.
node tools/mars-data.mjs "$input/megt90n000eb.img" > "$work/elevation.raw"
magick "$work/n.png" "$work/s.png" \
  \( -size 5760x2880 -depth 16 -endian MSB "gray:$work/elevation.raw" -roll +2880+0 -resize 4096x2048 \) \
  -append -strip -depth 8 -quality 92 tools/texture-sources/mars.jpg
magick tools/texture-sources/mars.jpg -resize 50% -strip -quality 87 tools/texture-sources/medium/mars.jpg
