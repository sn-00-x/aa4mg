#!/system/bin/sh
# Install the "vanilla" Android Auto phenotype file (CoolWalk requirement) once
# Android Auto has a data folder. Runs at every boot, does nothing when the file
# is already present or when Android Auto is not installed yet.
MODDIR=${0%/*}

AA_PKG=com.google.android.projection.gearhead
AA_PATH=/data/data/$AA_PKG
PB_NAME=$AA_PKG.pb
PB_SRC="$MODDIR$AA_PATH/files/phenotype/shared/$PB_NAME"
PB_DIR="$AA_PATH/files/phenotype/shared"

until [ "$(getprop sys.boot_completed)" = "1" ] ; do
    sleep 5
done

[ -f "$PB_SRC" ] || exit 0
[ -d "$AA_PATH" ] || exit 0
[ -f "$PB_DIR/$PB_NAME" ] && exit 0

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
