#!/bin/bash
# Records the README's clips and stills from the app's own views and encodes them into docs/media, and builds the
# app icon. Nothing shows on screen and no sound plays: see Tests/MarblesAppTests/MediaRecorderTests.swift.
# Needs ffmpeg and gifski (brew install ffmpeg gifski) and a graphical Mac session.
# Usage: Scripts/make-media.sh [--encode-only]   (--encode-only reuses the last recording in build/media)
set -euo pipefail

cd "$(dirname "$0")/.."
for tool in ffmpeg gifski; do
    command -v "$tool" >/dev/null || { echo "Needs $tool: brew install $tool" >&2; exit 1; }
done

RAW="build/media"
OUT="docs/media"
mkdir -p "$OUT" Resources/AppIcon.icon/Assets
if [[ "${1:-}" != "--encode-only" ]]; then
    rm -rf "$RAW"
    mkdir -p "$RAW"
    MARBLES_MEDIA_DIR="$PWD/$RAW" swift test --filter MediaRecorderTests
fi

# gifski gives each frame its own palette, so the marbles' gradients do not band.
WIDTH=552
FPS=25
for clip in demo clip-marbles clip-headphones; do
    for theme in light dark; do
        FRAMES="$RAW/frames"
        rm -rf "$FRAMES"
        mkdir -p "$FRAMES"
        ffmpeg -v error -i "$RAW/$clip-$theme.mov" -vf "fps=$FPS,scale=$WIDTH:-2:flags=lanczos" "$FRAMES/%05d.png"
        gifski --quiet --width "$WIDTH" --fps "$FPS" --quality 90 --output "$OUT/$clip-$theme.gif" "$FRAMES"/*.png
        rm -rf "$FRAMES"
    done
done

# The tour with its sound, as the app's mixer renders it. The gain only makes up for the app's low default volume.
ffmpeg -v error -y -i "$RAW/demo-dark.mov" -i "$RAW/demo-dark.wav" \
    -vf "fps=30,format=yuv420p" -c:v libx264 -preset slow -crf 18 \
    -af "volume=14dB" -c:a aac -b:a 192k -movflags +faststart -shortest "$OUT/demo.mp4"

cp "$RAW"/marble-*.png "$RAW"/cards-*.png "$OUT/"
for theme in light dark; do
    sips -Z 256 "$RAW/icon-$theme.png" --out "$OUT/icon-$theme.png" >/dev/null
done
if command -v pngquant >/dev/null; then
    pngquant --force --skip-if-larger --quality 85-98 --ext .png "$OUT"/cards-*.png "$OUT"/icon-*.png || true
fi

ICONSET="$RAW/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$RAW/icon-light.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" "$RAW/icon-light.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
# The artwork alone, for the icon macOS 26 and later draw in light and dark (Resources/AppIcon.icon).
for theme in light dark; do
    cp "$RAW/icon-artwork-$theme.png" "Resources/AppIcon.icon/Assets/artwork-$theme.png"
done

du -sh "$OUT"/* Resources/AppIcon.icns
