#!/bin/bash
set -euo pipefail

# package-dmg.sh — Build the app and wrap it in a distributable DMG disk image.
#
# Usage:
#   bash Scripts/package-dmg.sh             # full build + DMG
#   bash Scripts/package-dmg.sh --skip-build  # reuse existing dist/*.app
#
# Output: dist/External Display Only-<version>.dmg

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SKIP_BUILD=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        --skip-build) SKIP_BUILD=true; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

# --- Build the app -----------------------------------------------------------
if ! $SKIP_BUILD; then
    echo "→ Building app…"
    bash "$ROOT/Scripts/build-app.sh"
fi

# --- Read metadata -----------------------------------------------------------
DISPLAY_NAME="External Display Only"
APP="$ROOT/dist/$DISPLAY_NAME.app"
test -d "$APP" || { echo "App bundle not found at $APP" >&2; exit 1; }

VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG_NAME="External Display Only-${VERSION}"
STAGING="$ROOT/dist/.dmg-staging"
DMG_PATH="$ROOT/dist/$DMG_NAME.dmg"

# Eject any stale mounts left over from a previous failed run.
hdiutil detach "/Volumes/$DISPLAY_NAME" 2>/dev/null || true

# --- Stage the DMG contents --------------------------------------------------
echo "→ Staging DMG contents…"
rm -rf "$STAGING"
mkdir -p "$STAGING"

cp -R "$APP" "$STAGING/"

# Symlink to /Applications so the user can drag the app there.
ln -s /Applications "$STAGING/Applications"

# --- Build the DMG -----------------------------------------------------------
echo "→ Creating $DMG_NAME.dmg…"
rm -f "$DMG_PATH"

# Create a temporary uncompressed DMG for layout configuration.
TMP_DMG="$ROOT/dist/.tmp.dmg"
rm -f "$TMP_DMG"

hdiutil create \
    -volname "$DISPLAY_NAME" \
    -size 100m \
    -fs HFS+ \
    -srcfolder "$STAGING" \
    -format UDRW \
    -quiet \
    "$TMP_DMG"

# Mount the temporary DMG read/write, set Finder window properties.
ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$TMP_DMG")"
DISK_DEV="$(echo "$ATTACH_OUT" | head -1 | awk '{print $1}')"
if [[ -z "$DISK_DEV" ]]; then
    echo "ERROR: Failed to mount DMG" >&2
    exit 1
fi

# Position icons: app on the left, Applications symlink on the right.
osascript - "$DISPLAY_NAME" <<'APPLESCRIPT'
on run argv
    set volumeName to item 1 of argv
    tell application "Finder"
        tell disk volumeName
            open
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set the bounds of container window to {400, 200, 900, 500}
            set viewOptions to the icon view options of container window
            set arrangement of viewOptions to not arranged
            set icon size of viewOptions to 72
            set text size of viewOptions to 12
            update without registering applications
            delay 0.5
            set position of item "External Display Only.app" to {110, 120}
            set position of item "Applications" to {390, 120}
            update without registering applications
            close
        end tell
    end tell
end run
APPLESCRIPT

hdiutil detach -quiet "$DISK_DEV"

# Convert the layout-configured DMG to compressed read-only.
echo "→ Compressing DMG…"
hdiutil convert "$TMP_DMG" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -o "$DMG_PATH" \
    -quiet

rm -f "$TMP_DMG"
rm -rf "$STAGING"

# --- Report ------------------------------------------------------------------
echo
echo "✅  DMG created: $DMG_PATH"
echo "    Version: $VERSION"
echo "    Size:    $(du -h "$DMG_PATH" | cut -f1)"
echo
echo "    To distribute: open the DMG, drag the app to /Applications, then eject."
ls -lh "$DMG_PATH"
