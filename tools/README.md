# Updating aa4mg for a new Android version

The Android Auto stub cannot be built: it must be **signed by Google**, otherwise Android Auto from
the Play Store cannot be installed as an update of it. It is extracted from an official Pixel image.

An updated system app only receives the privileged permissions that its system version (the stub)
requests. New Android releases and new Android Auto versions add privileged permissions, so refresh
the stub for each major Android version (or when `logcat | grep -i privapp` / `dumpsys package
com.google.android.projection.gearhead` shows privileged permissions with `granted=false`).

## Requirements (macOS / Linux)

- Android SDK build-tools (`aapt2`, `apksigner`, `zipalign`) and platform `android-36`
  (`ANDROID_HOME` or `~/Library/Android/sdk`, override with `BUILD_TOOLS=...`)
- `python3`, `unzip`, `xxd`
- `debugfs` (`brew install e2fsprogs`) for ext4 images (Pixel factory images up to at least A16),
  or `fsck.erofs` (`brew install erofs-utils`) for EROFS images

## 1. Stub, privapp allowlist, default permissions

1. Download a factory image of a recent Pixel running the target Android version:
   https://developers.google.com/android/images (e.g. `tegu-cp1a.260505.005.a1-factory-*.zip`)
2. Run it once per Android version you want to support:
   ```bash
   tools/update-from-pixel.sh ~/Downloads/<device>-<build>-factory-<hash>.zip
   ```
   (`WORK=/some/dir` to choose the work folder, default `tools/out/`, ~5 GB;
   `API_LEVEL=<sdk>` to force the variant if the SDK level cannot be read from the image)

The stub and its allowlist go to `variants/api<sdk>/` (`<sdk>` = `ro.product.build.version.sdk` of the image).
At flash time `customize.sh` installs the highest variant <= device API (or the lowest one on older devices)
and warns when there is no exact match. Delete a `variants/apiN` folder to drop support for that version.

The script:
- extracts `product.img` (sparse images are converted with `simg2img.py`), then
  `priv-app/AndroidAutoStubPrebuilt`, `etc/permissions`, `etc/default-permissions` and `overlay/`;
- checks the stub signing lineage (`fdb00c43…` = "gearhead" key, `1ca8dcc0…` = rotated key for API ≥ 33);
- replaces the stub in `variants/api<sdk>/priv-app/AndroidAutoStubPrebuilt/` (without stale `oat/`);
- writes `variants/api<sdk>/etc/permissions/com.google.android.projection.gearhead.xml`
  = permissions requested by the stub ∪ Google's privapp allowlist for Android Auto,
  prints any difference and the permissions added since the previous variant;
- writes `system/product/etc/default-permissions/default-permissions-gearhead.xml`, shared by all variants
  (Google's block if the image has one, otherwise from `default-permissions.list`), only when it changes;
- lists the overlays of the image setting `config_systemAutomotiveProjection`.

## 2. Overlay

`tools/overlay/` is a minimal static framework overlay that only sets
`config_systemAutomotiveProjection` (Pixels set it in `GoogleConfigOverlay`, which also changes
~100 other Google-specific values and cannot be reused). Rebuild it with:
```bash
tools/build-overlay.sh [~/.android/aaxlu-release.properties]
```
The properties file holds `storeFile`, `storePassword`, `keyAlias`, `keyPassword`
(same key as XLauncher Unlocked; any key works for a preinstalled overlay).

## 3. Check and release

```bash
BT=~/Library/Android/sdk/build-tools/36.0.0
for a in variants/api*/priv-app/AndroidAutoStubPrebuilt/AndroidAutoStubPrebuilt.apk; do
    $BT/aapt2 dump badging "$a" | head -2; $BT/apksigner verify --print-certs "$a"
done
xmllint --noout variants/api*/etc/permissions/*.xml system/product/etc/*/*.xml
```
Bump `version`/`versionCode` in `module.prop`, update `CHANGELOG`, then build the zip (see README).

## On the device

```sh
pm list packages -s | grep gearhead                         # stub installed as system app
dumpsys package com.google.android.projection.gearhead | grep -E "versionName|granted=false"
cmd role get-role-holders android.app.role.SYSTEM_AUTOMOTIVE_PROJECTION
logcat -d | grep -i privapp
```
