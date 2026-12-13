#!/bin/bash
# Builds the app and packages it for a GitHub release: build/Marbles-<version>.zip and its SHA-256.
# Usage: Scripts/release.sh [--allow-dirty]
# The app is ad hoc signed and not notarized; the README tells users how to open it the first time.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/Scripts/config.sh"
cd "$ROOT"

if [[ "${1:-}" != "--allow-dirty" && -n "$(git status --porcelain --untracked-files=no)" ]]; then
    echo "The working tree has uncommitted changes; commit them or pass --allow-dirty." >&2
    exit 1
fi

Scripts/build-app.sh
APP="build/$APP_NAME.app"
codesign --verify --strict "$APP"
echo "Architectures: $(lipo -archs "$APP/Contents/MacOS/$APP_NAME")"

ZIP="build/$APP_NAME-$VERSION.zip"
rm -f "$ZIP" "$ZIP.sha256"
# ditto keeps the bundle's signature intact, as Finder's Compress does.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
(cd build && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")

echo "Built $ZIP"
cat "$ZIP.sha256"
