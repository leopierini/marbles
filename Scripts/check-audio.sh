#!/bin/bash
# Render one hour per sound to memory, with no audio device or files.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -O -whole-module-optimization Sources/NoiseKit/{Mixer,SoundID}.swift Sources/NoiseKit/DSP/*.swift \
    Scripts/CheckAudio.swift -o build/check-audio
build/check-audio
