#!/system/bin/sh
# Install the "vanilla" Android Auto phenotype file (CoolWalk requirement) once
# Android Auto has a data folder. Runs at every boot, does nothing when Android Auto
# is not installed yet or already has a real phenotype file.
#
# When Android Auto starts without this file (e.g. it was installed before the module),
# it writes its own almost empty snapshot (~70 bytes, microG serves no flags) and then
# keeps whatever file is there: that empty snapshot is replaced too. Bigger files
# (e.g. patched with AA-Tweaker) are left untouched.
MODDIR=${0%/*}

AA_PKG=com.google.android.projection.gearhead
AA_PATH=/data/data/$AA_PKG
PB_NAME=$AA_PKG.pb
PB_SRC="$MODDIR$AA_PATH/files/phenotype/shared/$PB_NAME"
PB_DIR="$AA_PATH/files/phenotype/shared"
EMPTY_MAX_SIZE=1024

# Wait for the end of the boot AND for the credential encrypted storage of user 0
# (/data/data) to be unlocked: with file based encryption it stays unreadable until the
# first screen unlock, long after sys.boot_completed.
until [ "$(getprop sys.boot_completed)" = "1" ] && [ "$(getprop sys.user.0.ce_available)" = "true" ] ; do
    sleep 5
done

[ -f "$PB_SRC" ] || exit 0
[ -d "$AA_PATH" ] || exit 0
if [ -f "$PB_DIR/$PB_NAME" ] ; then
    [ "$(stat -c '%s' "$PB_DIR/$PB_NAME")" -lt "$EMPTY_MAX_SIZE" ] || exit 0
    # Empty snapshot written by Android Auto: kill its processes so that they reload the file.
    # Not "am force-stop", which would put Android Auto in the stopped state (no implicit
    # broadcasts, e.g. no wireless/Bluetooth auto start, until it is opened by hand).
    for PROC in /proc/[0-9]* ; do
        CMD=$(tr '\0' '\n' < "$PROC/cmdline" 2>/dev/null | head -1)
        case "$CMD" in
            "$AA_PKG"|"$AA_PKG":*) kill "${PROC#/proc/}" 2>/dev/null ;;
        esac
    done
fi

AA_OWNER=$(stat -c '%u' "$AA_PATH")
AA_GROUP=$(stat -c '%g' "$AA_PATH")

# Create the missing folders one by one, owned by Android Auto, private (0700)
for DIR in "$AA_PATH/files" "$AA_PATH/files/phenotype" "$PB_DIR" ; do
    if [ ! -d "$DIR" ] ; then
        mkdir "$DIR"
        chown "$AA_OWNER:$AA_GROUP" "$DIR"
        chmod 0700 "$DIR"
    fi
done

cp "$PB_SRC" "$PB_DIR/$PB_NAME"
chown "$AA_OWNER:$AA_GROUP" "$PB_DIR/$PB_NAME"
chmod 0600 "$PB_DIR/$PB_NAME"
restorecon -R "$AA_PATH/files"
