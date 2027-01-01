#!/bin/sh
set -eu

# Stage only public assets, shared by Pages and the downloadable archives.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/src/gpu"
cp src/gpu/*.js src/gpu/title.wgsl src/gpu/lite.wgsl "$stage/src/gpu/"
cp src/*.js src/title.glsl src/lite.glsl "$stage/src/"
node tools/pack-shaders.mjs "$stage/src/scene-shaders.js" "$stage/src/gpu/sources.js"
cp style.css mark.svg "$stage/"
case "${1:-full}" in
  full|pages)
    name=solbound.zip
    cp index.html "$stage/"
    mkdir -p "$stage/textures/medium"
    cp textures/preview.webp "$stage/textures/"
    cp textures/medium/*.jpg textures/medium/*.webp "$stage/textures/medium/"
    sed -n '/^## 纹理署名/,$p' README.md > "$stage/credits.md"
    test -s "$stage/credits.md"
    ;;
  lite)
    name=solbound-lite.zip
    sed 's/<html /<html data-lite /' index.html > "$stage/index.html"
    grep -q '<html data-lite ' "$stage/index.html"
    ;;
  *) exit 1 ;;
esac

if [ "${1:-full}" = pages ]; then
  # Replace the generated tree so removed assets cannot survive a rebuild.
  chmod 755 "$stage"
  rm -rf ./dist
  mv "$stage" ./dist
  echo "Cloudflare Pages: dist/"
  exit 0
fi

(
  cd "$stage"
  zip -Xqr "$name" ./*
)
mv "$stage/$name" "./$name"
wc -c "$name"
