#!/bin/bash
# Compiles the rooms' two functions out of AUVision.m and checks them (macOS).
set -euo pipefail
cd "$(dirname "$0")"
OUT="$(mktemp -d)"
SRC=../../tweak/Sources/Aura/Features/AUVision.m
for name in coverWithRooms depthAround; do
    awk -v n=" \\\\*?$name\\\\(" '/^static / && $0 ~ n {on=1} on {print} on && /^}/ {exit}' "$SRC"
done > "$OUT/rooms.inc"
clang -fobjc-arc -O2 -I"$OUT" main.m -o "$OUT/rooms" -framework Foundation -framework CoreGraphics -framework ImageIO -framework Accelerate
"$OUT/rooms"
