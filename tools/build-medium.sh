#!/bin/sh
set -eu
cd "$(dirname "$0")/texture-sources"
mkdir -p medium
for name in stars_milky_way mercury-mdis venus earth_daymap jupiter saturn uranus earth_nightmap clouds; do
  magick "$name.jpg" -resize 50% -sampling-factor 4:2:0 -quality 85 -strip "medium/$name.jpg"
done
# Single grayscale channel, with albedo above the elevation data.
magick moon.jpg -resize 50% -strip -quality 85 medium/moon.jpg
magick mars.jpg -resize 50% -strip -quality 87 medium/mars.jpg
# Keep the DEM lossless to avoid block artefacts in the surface normals.
magick mercury-dem.png -resize 50% -depth 8 -strip medium/mercury-dem.png
wc -c preview.jpg medium/*
