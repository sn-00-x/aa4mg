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
PLATFORM="${PLATFORM:-$SDK/platforms/android-36/android.jar}"

[ -f "$PROPS" ] || { echo "error: $PROPS not found" >&2; exit 1; }
[ -f "$PLATFORM" ] || { echo "error: $PLATFORM not found (install platform 36)" >&2; exit 1; }
prop() { sed -n "s/^$1=//p" "$PROPS"; }

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
"$BUILD_TOOLS/aapt2" compile --dir "$SRC/res" -o "$TMP/res.zip"
"$BUILD_TOOLS/aapt2" link --manifest "$SRC/AndroidManifest.xml" -I "$PLATFORM" \
    --min-sdk-version 30 --target-sdk-version 36 -o "$TMP/unsigned.apk" "$TMP/res.zip"
"$BUILD_TOOLS/zipalign" -f -p 4 "$TMP/unsigned.apk" "$TMP/aligned.apk"
"$BUILD_TOOLS/apksigner" sign --ks "$(prop storeFile)" --ks-key-alias "$(prop keyAlias)" \
    --ks-pass "pass:$(prop storePassword)" --key-pass "pass:$(prop keyPassword)" \
    --out "$OUT" "$TMP/aligned.apk"
rm -f "$OUT.idsig"
echo "Wrote $OUT"
