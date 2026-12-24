#!/usr/bin/env bash
# Refresh the Android Auto stub, its privapp allowlist and its default
# permissions from an official Pixel factory image.
#
# Usage: [API_LEVEL=<sdk>] tools/update-from-pixel.sh <pixel-factory.zip | image-*.zip>
#
# The stub and its privapp allowlist are written to variants/api<sdk>/, <sdk> being
# read from the image (ro.product.build.version.sdk) unless API_LEVEL is set.
# customize.sh installs the variant matching the device at flash time.
#
# Requirements: unzip, python3, Android SDK build-tools (aapt2, apksigner),
# debugfs (e2fsprogs, for ext4 images) or fsck.erofs (erofs-utils).
set -euo pipefail

AA_PKG=com.google.android.projection.gearhead
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TOOLS="$ROOT/tools"
WORK="${WORK:-$TOOLS/out}"
PRODUCT_DST="$ROOT/system/product"
VARIANTS="$ROOT/variants"

die() { echo "error: $*" >&2; exit 1; }
log() { echo ">>> $*"; }

[ $# -eq 1 ] || die "usage: $0 <pixel-factory.zip | image-*.zip>"
SRC_ZIP=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
[ -f "$SRC_ZIP" ] || die "$1 not found"

# --- tools ------------------------------------------------------------------
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
if [ -z "${BUILD_TOOLS:-}" ]; then
    BUILD_TOOLS=$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1 || true)
fi
AAPT2="$BUILD_TOOLS/aapt2"
APKSIGNER="$BUILD_TOOLS/apksigner"
[ -x "$AAPT2" ] || die "aapt2 not found (set BUILD_TOOLS=<sdk>/build-tools/<ver>)"
DEBUGFS=$(command -v debugfs || ls /opt/homebrew/opt/e2fsprogs/sbin/debugfs /usr/local/opt/e2fsprogs/sbin/debugfs 2>/dev/null | head -1 || true)
FSCK_EROFS=$(command -v fsck.erofs || true)

mkdir -p "$WORK"

# --- 1. get product.img -----------------------------------------------------
IMAGE_ZIP="$SRC_ZIP"
INNER=$(unzip -Z1 "$SRC_ZIP" | grep -E '(^|/)image-[^/]*\.zip$' | head -1 || true)
if [ -n "$INNER" ]; then
    log "Factory image detected, extracting $INNER"
    unzip -o -q -j "$SRC_ZIP" "$INNER" -d "$WORK"
    IMAGE_ZIP="$WORK/$(basename "$INNER")"
fi
unzip -Z1 "$IMAGE_ZIP" | grep -qx product.img || die "no product.img in $IMAGE_ZIP"
log "Extracting product.img"
unzip -o -q "$IMAGE_ZIP" product.img -d "$WORK"
IMG="$WORK/product.img"

if python3 -I -c "import sys; sys.path.insert(0, sys.argv[1]); import simg2img; sys.exit(0 if simg2img.is_sparse(sys.argv[2]) else 1)" "$TOOLS" "$IMG"; then
    log "Sparse image, converting to raw"
    python3 -I "$TOOLS/simg2img.py" "$IMG" "$IMG.raw"
    mv "$IMG.raw" "$IMG"
fi

# --- 2. extract the files we need --------------------------------------------
EX="$WORK/product"
rm -rf "$EX"; mkdir -p "$EX/etc"
EXT4_MAGIC=$(xxd -s 1080 -l 2 -p "$IMG")
EROFS_MAGIC=$(xxd -s 1024 -l 4 -p "$IMG")
if [ "$EXT4_MAGIC" = "53ef" ]; then
    [ -n "$DEBUGFS" ] || die "ext4 image: install e2fsprogs (brew install e2fsprogs)"
    log "ext4 image, extracting with debugfs"
    "$DEBUGFS" -R "rdump /priv-app/AndroidAutoStubPrebuilt $EX" "$IMG" >/dev/null 2>&1
    for d in permissions default-permissions sysconfig; do
        "$DEBUGFS" -R "rdump /etc/$d $EX/etc" "$IMG" >/dev/null 2>&1 || true
    done
    "$DEBUGFS" -R "rdump /overlay $EX" "$IMG" >/dev/null 2>&1 || true
    "$DEBUGFS" -R "cat /etc/build.prop" "$IMG" > "$EX/build.prop" 2>/dev/null || true
elif [ "$EROFS_MAGIC" = "e2e1f5e0" ]; then
    [ -n "$FSCK_EROFS" ] || die "erofs image: install erofs-utils (brew install erofs-utils)"
    log "EROFS image, extracting with fsck.erofs"
    "$FSCK_EROFS" --extract="$WORK/product.full" --overwrite "$IMG" >/dev/null
    cp -R "$WORK/product.full/priv-app/AndroidAutoStubPrebuilt" "$EX/"
    for d in permissions default-permissions sysconfig; do
        [ -d "$WORK/product.full/etc/$d" ] && cp -R "$WORK/product.full/etc/$d" "$EX/etc/"
    done
    cp -R "$WORK/product.full/overlay" "$EX/" 2>/dev/null || true
    cp "$WORK/product.full/etc/build.prop" "$EX/build.prop" 2>/dev/null || true
else
    die "unknown filesystem in product.img"
fi

STUB="$EX/AndroidAutoStubPrebuilt/AndroidAutoStubPrebuilt.apk"
[ -f "$STUB" ] || die "AndroidAutoStubPrebuilt.apk not found in product image"

# --- Android version of the image ---------------------------------------------
SDK="${API_LEVEL:-$(sed -n 's/^ro.product.build.version.sdk=//p' "$EX/build.prop" 2>/dev/null | head -1)}"
case "$SDK" in ''|*[!0-9]*) die "could not read the SDK level of the image, set API_LEVEL=<sdk>" ;; esac
BUILD_ID=$(sed -n 's/^ro.product.build.id=//p' "$EX/build.prop" 2>/dev/null | head -1)
log "Image: Android SDK $SDK ${BUILD_ID:+($BUILD_ID)}"
VARIANT_DST="$VARIANTS/api$SDK"

# --- 3. inspect the stub ------------------------------------------------------
log "Stub:"
"$AAPT2" dump badging "$STUB" 2>/dev/null | grep -E "^package:|^targetSdkVersion" | sed 's/^/    /'
CERTS=$("$APKSIGNER" verify --print-certs "$STUB" 2>/dev/null | grep "certificate SHA-256" || true)
echo "$CERTS" | sed 's/^/    /'
echo "$CERTS" | grep -q fdb00c43dbde8b51cb312aa81d3b5fa17713adb94b28f598d77f8eb89daceedf \
    || echo "WARNING: the stub is not signed with the known Android Auto signing lineage!"

"$AAPT2" dump permissions "$STUB" \
    | sed -n "s/.*uses-permission[^:]*: name='\([^']*\)'.*/\1/p" | sort -u > "$WORK/stub-perms.txt"

GOOGLE_PRIV="$WORK/google-privapp.txt"
: > "$GOOGLE_PRIV"
for f in "$EX"/etc/permissions/*.xml; do
    awk -v pkg="$AA_PKG" '
        $0 ~ "privapp-permissions package=\"" pkg "\"" { f = 1 }
        f && /<permission / { match($0, /name="[^"]*"/); print substr($0, RSTART + 6, RLENGTH - 7) }
        f && /<\/privapp-permissions>/ { f = 0 }' "$f" >> "$GOOGLE_PRIV"
done
sort -u -o "$GOOGLE_PRIV" "$GOOGLE_PRIV"

# --- 4. install the stub ------------------------------------------------------
log "Installing stub into variants/api$SDK (stale oat/ removed)"
rm -rf "$VARIANT_DST/priv-app/AndroidAutoStubPrebuilt"
mkdir -p "$VARIANT_DST/priv-app/AndroidAutoStubPrebuilt"
cp "$STUB" "$VARIANT_DST/priv-app/AndroidAutoStubPrebuilt/"

# --- 5. privapp allowlist = stub requests + Google allowlist ------------------
PRIVAPP_XML="$VARIANT_DST/etc/permissions/$AA_PKG.xml"
mkdir -p "$(dirname "$PRIVAPP_XML")"
sort -u "$WORK/stub-perms.txt" "$GOOGLE_PRIV" > "$WORK/allowlist.txt"
{
    echo '<?xml version="1.0" encoding="utf-8"?>'
    echo "<!-- Generated by tools/update-from-pixel.sh from $(basename "$SRC_ZIP") -->"
    echo '<permissions>'
    echo "	<privapp-permissions package=\"$AA_PKG\">"
    while read -r p; do echo "		<permission name=\"$p\"/>"; done < "$WORK/allowlist.txt"
    echo '	</privapp-permissions>'
    echo '</permissions>'
} > "$PRIVAPP_XML"
log "Wrote $PRIVAPP_XML ($(wc -l < "$WORK/allowlist.txt" | tr -d ' ') permissions)"

MISSING=$(comm -23 "$WORK/stub-perms.txt" "$WORK/allowlist.txt")
[ -z "$MISSING" ] && echo "    stub vs allowlist: 0 missing" || { echo "    MISSING from allowlist:"; echo "$MISSING"; }
EXTRA=$(comm -13 "$WORK/stub-perms.txt" "$GOOGLE_PRIV")
[ -n "$EXTRA" ] && { echo "    allowlisted by Google but not requested by the stub (kept):"; echo "$EXTRA" | sed 's/^/        /'; }

# Compare with the closest older variant
PREV=$(ls -d "$VARIANTS"/api* 2>/dev/null | sed 's/.*api//' | sort -n | awk -v sdk="$SDK" '$1 < sdk' | tail -1 || true)
if [ -n "$PREV" ] && [ -f "$VARIANTS/api$PREV/etc/permissions/$AA_PKG.xml" ]; then
    sed -n 's/.*permission name="\([^"]*\)".*/\1/p' "$VARIANTS/api$PREV/etc/permissions/$AA_PKG.xml" | sort -u > "$WORK/prev-allowlist.txt"
    echo "    added since variants/api$PREV:"
    comm -13 "$WORK/prev-allowlist.txt" "$WORK/allowlist.txt" | sed 's/^/        /'
    REMOVED=$(comm -23 "$WORK/prev-allowlist.txt" "$WORK/allowlist.txt")
    [ -n "$REMOVED" ] && { echo "    removed since variants/api$PREV:"; echo "$REMOVED" | sed 's/^/        /'; }
fi

# --- 6. default permissions ---------------------------------------------------
DEFPERM_DST="$PRODUCT_DST/etc/default-permissions/default-permissions-gearhead.xml"
DEFPERM_XML="$WORK/default-permissions-gearhead.xml"
mkdir -p "$(dirname "$DEFPERM_DST")"
GOOGLE_DEFPERM=$(grep -l "package=\"$AA_PKG\"" "$EX"/etc/default-permissions/*.xml 2>/dev/null | head -1 || true)
if [ -n "$GOOGLE_DEFPERM" ]; then
    log "Google ships default permissions for AA in $(basename "$GOOGLE_DEFPERM"), reusing them"
    {
        echo '<?xml version="1.0" encoding="utf-8"?>'
        echo '<exceptions>'
        awk -v pkg="$AA_PKG" '
            $0 ~ "package=\"" pkg "\"" { f = 1; print prev }
            f { print } f && /<\/exception>/ { f = 0 } { prev = $0 }' "$GOOGLE_DEFPERM"
        echo '</exceptions>'
    } > "$DEFPERM_XML"
else
    log "No AA default permissions in this image, generating them from tools/default-permissions.list"
    {
        echo '<?xml version="1.0" encoding="utf-8"?>'
        echo "<!-- Generated by tools/update-from-pixel.sh. Runtime permissions pre-granted to Android Auto."
        echo "     One <exception> per certificate of the AA signing lineage. -->"
        echo '<exceptions>'
        for digest in \
            FD:B0:0C:43:DB:DE:8B:51:CB:31:2A:A8:1D:3B:5F:A1:77:13:AD:B9:4B:28:F5:98:D7:7F:8E:B8:9D:AC:EE:DF \
            1C:A8:DC:C0:BE:D3:CB:D8:72:D2:CB:79:12:00:C0:29:2C:A9:97:57:68:A8:2D:67:6B:8B:42:4F:B6:5B:52:95; do
            echo "    <exception package=\"$AA_PKG\" sha256-cert-digest=\"$digest\">"
            grep -vE '^[[:space:]]*(#|$)' "$TOOLS/default-permissions.list" | while read -r p; do
                echo "        <permission name=\"$p\" fixed=\"false\"/>"
            done
            echo '    </exception>'
        done
        echo '</exceptions>'
    } > "$DEFPERM_XML"
fi
if cmp -s "$DEFPERM_XML" "$DEFPERM_DST"; then
    log "Default permissions unchanged ($DEFPERM_DST)"
else
    cp "$DEFPERM_XML" "$DEFPERM_DST"
    log "Wrote $DEFPERM_DST"
fi

# --- 7. overlay check ---------------------------------------------------------
log "Overlays setting config_systemAutomotiveProjection in the image:"
for o in "$EX"/overlay/*.apk; do
    [ -f "$o" ] || continue
    if "$AAPT2" dump resources "$o" 2>/dev/null | grep -q "string/config_systemAutomotiveProjection"; then
        n=$("$AAPT2" dump resources "$o" 2>/dev/null | grep -c "resource 0x")
        echo "    $(basename "$o") ($n resources)"
    fi
done
echo "    -> the module ships its own minimal overlay, rebuild it with tools/build-overlay.sh if needed"

log "Done. Review with: git -C \"$ROOT\" status"
