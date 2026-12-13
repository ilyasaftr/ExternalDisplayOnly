#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ExternalDisplayOnly"
DISPLAY_NAME="External Display Only"
CONFIGURATION="${CONFIGURATION:-release}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT/dist}"
APP="$OUTPUT_DIR/$DISPLAY_NAME.app"
if [[ -z "${ARCHS:-}" ]]; then
    ARCHS=(arm64 x86_64)
fi

cd "$ROOT"

# Clean
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Build for each architecture, combine with lipo
BINARIES=()
for ARCH in "${ARCHS[@]}"; do
    BUILD_FLAGS=()
    if [[ "$CONFIGURATION" == "release" ]]; then
        # Size-optimised code and dead-code stripping keep the
        # resident footprint of the menu bar agent as low as possible.
        BUILD_FLAGS=(-Xswiftc -Osize -Xlinker -dead_strip)
    fi
    swift build -c "$CONFIGURATION" --arch "$ARCH" ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"}
    BIN_DIR="$(swift build -c "$CONFIGURATION" --arch "$ARCH" --show-bin-path)"
    cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME-$ARCH"
    BINARIES+=("$APP/Contents/MacOS/$APP_NAME-$ARCH")
done

if [[ ${#ARCHS[@]} -gt 1 ]]; then
    lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/$APP_NAME"
    rm "${BINARIES[@]}"
else
    mv "${BINARIES[0]}" "$APP/Contents/MacOS/$APP_NAME"
fi

chmod 755 "$APP/Contents/MacOS/$APP_NAME"
if [[ "$CONFIGURATION" == "release" ]]; then
    strip -x "$APP/Contents/MacOS/$APP_NAME"
fi

# Bundle resources
cp "$ROOT/Config/Info.plist" "$APP/Contents/Info.plist"
if [[ -f "$ROOT/Config/AppIcon.icns" ]]; then
    cp "$ROOT/Config/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# Compile String Catalog into main-bundle .lproj/Localizable.strings so
# NSLocalizedString finds translations at runtime (macOS 10.15+).
XCSTRINGS="$ROOT/Sources/ExternalDisplayOnly/Resources/Localizable.xcstrings"
if [[ ! -f "$XCSTRINGS" ]]; then
    echo "error: missing string catalog at $XCSTRINGS" >&2
    exit 1
fi
xcrun xcstringstool compile "$XCSTRINGS" \
    --output-directory "$APP/Contents/Resources" \
    --format stringsAndStringsdict
LPROJ_COUNT="$(find "$APP/Contents/Resources" -maxdepth 1 -type d -name '*.lproj' | wc -l | tr -d ' ')"
if [[ "$LPROJ_COUNT" -lt 2 ]]; then
    echo "error: expected compiled .lproj localization folders, found $LPROJ_COUNT" >&2
    exit 1
fi
printf 'Localized with %s .lproj folders\n' "$LPROJ_COUNT"

# Sign
if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
    codesign --force --options runtime --timestamp --sign "$CODESIGN_IDENTITY" "$APP"
else
    codesign --force --sign - "$APP"
fi

plutil -lint "$APP/Contents/Info.plist"
codesign --verify --deep --strict "$APP"
printf 'Built %s (%s)\n' "$APP" "$(IFS=,; echo "${ARCHS[*]}")"
