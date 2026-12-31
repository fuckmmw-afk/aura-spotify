#!/bin/bash
# Compiles the rooms' functions out of AUVision.m and checks them (macOS).
#   harness/rooms/run.sh [out dir]      with one, paints the rooms of a few covers with the model too (network)
set -euo pipefail
[ $# -lt 1 ] || { mkdir -p "$1"; set -- "$(cd "$1" && pwd)"; }
cd "$(dirname "$0")"
OUT="$(mktemp -d)"
SRC=../../tweak/Sources/Aura/Features/AUVision.m
grep '^enum { kRoomSide' "$SRC" > "$OUT/rooms.inc"
for name in coverWithRooms depthAround paintRows plainRows paintedRooms; do
    awk -v n=" \\\\*?$name\\\\(" '/^static / && $0 ~ n {on=1} on {print} on && /^}/ {exit}' "$SRC"
done >> "$OUT/rooms.inc"
clang -fobjc-arc -O2 -I"$OUT" main.m -o "$OUT/rooms" -framework Foundation -framework CoreGraphics -framework ImageIO -framework Accelerate -framework CoreML
"$OUT/rooms"
[ $# -ge 1 ] || exit 0
BASE=https://fuckmmw.space/aura/models/migan-512/MIGAN512.mlpackage
for file in Manifest.json Data/com.apple.CoreML/model.mlmodel Data/com.apple.CoreML/weights/weight.bin; do
    curl -fsS --retry 3 --create-dirs "$BASE/$file" -o "$OUT/MIGAN512.mlpackage/$file"
done
for term in "Ken Carson mewtwo" "Ken Carson A Great Chaos" "Frank Ocean Nikes" "Tyler the Creator Earfquake" "Lil Uzi Vert XO Tour"; do
    art="$(curl -fsSG https://itunes.apple.com/search -d limit=1 -d entity=song --data-urlencode "term=$term" |
        python3 -I -c 'import json, sys; print(json.load(sys.stdin)["results"][0]["artworkUrl100"].replace("100x100", "1024x1024"))')" || continue
    curl -fsS "$art" -o "$OUT/${term// /-}.jpg" || continue
done
"$OUT/rooms" "$OUT/MIGAN512.mlpackage" "$1" "$OUT"/*.jpg
