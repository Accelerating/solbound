#!/bin/sh
set -eu
cd "$(dirname "$0")/texture-sources"
# Match the texture slots and CSS thumbnails. Crop out both height layers,
# tinting the Viking grayscale mosaic for the non-shader map view.
magick \
  \( stars_milky_way.jpg mercury-mdis.jpg venus.jpg -resize 512x256 +append \) \
  \( earth_daymap.jpg \( mars.jpg -crop 4096x2048+0+0 +repage -colorspace sRGB -level 0%,60% +level-colors '#361c18','#f59c69' \) jupiter.jpg -resize 512x256 +append \) \
  \( saturn.jpg uranus.jpg earth_nightmap.jpg -resize 512x256 +append \) \
  \( \( moon.jpg -crop 4096x2048+0+0 +repage \) clouds.jpg mercury-dem.png -resize 512x256 +append \) \
  -append -sampling-factor 4:2:0 -strip -quality 83 preview.jpg
