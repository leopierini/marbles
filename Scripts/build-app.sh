#!/bin/bash
# Builds the release binary, assembles build/$APP_NAME.app and ad-hoc-signs it.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/Scripts/config.sh"
cd "$ROOT"

test -s Content/evidence.json || { echo "Missing or empty Content/evidence.json" >&2; exit 1; }

# One binary for Apple silicon and Intel.
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN_DIR="$(swift build -c release "${ARCHS[@]}" --show-bin-path)"

# Stage on the same volume. A failed build, signature or content check leaves the last good app intact.
mkdir -p build
STAGE="$(mktemp -d "build/.assemble.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/$APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"

cp Content/evidence.json "$APP/Contents/Resources/evidence.json"
# The icon twice: AppIcon.icns for macOS 15, and AppIcon.icon compiled into Assets.car for macOS 26 and later,
# which draw its light or dark version to match the system. Compiling needs Xcode 26; without it the app keeps
# the first one everywhere.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if ACTOOL="$(xcrun --find actool 2>/dev/null)"; then
    mkdir -p "$STAGE/icon"
    "$ACTOOL" Resources/AppIcon.icon --compile "$STAGE/icon" --app-icon AppIcon \
        --output-partial-info-plist "$STAGE/icon.plist" --platform macosx --minimum-deployment-target 15.0 \
        --target-device mac --output-format human-readable-text >"$STAGE/icon.log" || { cat "$STAGE/icon.log" >&2; exit 1; }
    cp "$STAGE/icon/Assets.car" "$APP/Contents/Resources/Assets.car"
else
    echo "actool not found: building without the light and dark icon" >&2
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>NSHumanReadableCopyright</key>
    <string>MIT License</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

"$APP/Contents/MacOS/$APP_NAME" --validate-content

DEST="build/$APP_NAME.app"
if [ -e "$DEST" ]; then
    mv "$DEST" "$STAGE/previous.app"
fi
if ! mv "$APP" "$DEST"; then
    if [ -e "$STAGE/previous.app" ]; then
        mv "$STAGE/previous.app" "$DEST" || { trap - EXIT; echo "Previous app saved in $STAGE" >&2; }
    fi
    exit 1
fi
echo "Built $DEST"
