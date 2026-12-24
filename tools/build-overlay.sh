#!/usr/bin/env bash
# Build system/product/overlay/AndroidAutoOverlay.apk from tools/overlay/.
#
# Usage: tools/build-overlay.sh [signing.properties]
#   signing.properties (default ~/.android/aaxlu-release.properties) holds
#   storeFile, storePassword, keyAlias, keyPassword.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC="$ROOT/tools/overlay"
OUT="$ROOT/system/product/overlay/AndroidAutoOverlay.apk"
PROPS="${1:-$HOME/.android/aaxlu-release.properties}"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
BUILD_TOOLS="${BUILD_TOOLS:-$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)}"
# Android 17+ warns about (and will refuse) system overlays targeting an older SDK:
# target the newest platform installed.
PLATFORM="${PLATFORM:-$(ls -d "$SDK"/platforms/android-* | sort -V | tail -1)/android.jar}"
TARGET_SDK="${TARGET_SDK:-37}"

[ -f "$PROPS" ] || { echo "error: $PROPS not found" >&2; exit 1; }
[ -f "$PLATFORM" ] || { echo "error: $PLATFORM not found (install the latest Android platform)" >&2; exit 1; }
prop() { sed -n "s/^$1=//p" "$PROPS"; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
"$BUILD_TOOLS/aapt2" compile --dir "$SRC/res" -o "$TMP/res.zip"
"$BUILD_TOOLS/aapt2" link --manifest "$SRC/AndroidManifest.xml" -I "$PLATFORM" \
    --min-sdk-version 30 --target-sdk-version "$TARGET_SDK" -o "$TMP/unsigned.apk" "$TMP/res.zip"
"$BUILD_TOOLS/zipalign" -f -p 4 "$TMP/unsigned.apk" "$TMP/aligned.apk"
"$BUILD_TOOLS/apksigner" sign --ks "$(prop storeFile)" --ks-key-alias "$(prop keyAlias)" \
    --ks-pass "pass:$(prop storePassword)" --key-pass "pass:$(prop keyPassword)" \
    --out "$OUT" "$TMP/aligned.apk"
rm -f "$OUT.idsig"
echo "Wrote $OUT"
