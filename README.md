# Android Auto 4 MicroG (for A16, A17)

> **v0.8.0** ships the Android Auto stubs of the Pixel 9a factory images for **Android 16** (CP1A.260505.005.A1)
> and **Android 17** (CP4A.261205.008.B2), the installer picks the one matching your device.
> For older Android versions use [v0.6.4](https://github.com/sn-00-x/aa4mg/releases/tag/v0.6.4),
> or add a stub from a Pixel factory image matching your Android version (see [tools/README.md](tools/README.md)).

This is a [Magisk](https://topjohnwu.github.io/Magisk/) module that provides an AA (Android Auto) stub as system app, optionally together with [XLauncher Unlocked](https://github.com/Rikj000/Android-Auto-XLauncher-Unlocked) and stubs for Google TTS, Google Maps & Google Search.
It is intended to be used on de-googled devices running MicroG!

If you instead prefer a non-root solution to be built into your own rom, please have a look at [Android Auto as user app with media apps support](https://github.com/sn-00-x/android-auto)

## Warning

**Before uninstalling `aa4mg`,**
Settings => Apps => See all apps => Android Auto => Triple dot icon *(top right corner)* => Uninstall updates

**Otherwise you may end up with an un-boot-able device.**
If the AA system app is missing *(by disabling `aa4mg` or booting without Magisk)*,
but the AA update installed is still present,
your device may fail to boot due to permission errors!

## Installation

1. Install de-googled ROM with microG (for example [LineageOS for MicroG](https://lineage.microg.org/))
2. Install [Magisk](https://topjohnwu.github.io/Magisk/install.html)
3. Install the [aa4mg](https://github.com/sn-00-x/aa4mg/releases) module through the Magisk Manager App => Reboot
    *(Select the desired dependency stubs with the volume keys during the installation process)*
4. Install [Android Auto](https://play.google.com/store/apps/details?id=com.google.android.projection.gearhead) through [Aurora Store](https://gitlab.com/AuroraOSS/AuroraStore),
    use `Root installer` or `Aurora Services` as installation method to "install as Google Play Store".
    *(You can also install through your Package Manager if Aurora doesn't work, not preferred as it does not "install as Google Play Store")*
5. **(Optional)** Settings => Apps => See all apps => Android Auto => Mobile data & Wi-Fi => UnCheck all - ***WARNING:*** **THIS WILL MAKE IT IMPOSSIBLE TO CONNECT WIRELESSLY**. If you want to use Android Auto wirelessly you should keep these options enabled (already enabled by default) and skip this step. This step only provides further privacy.
6. Settings => Notifications => Device & app notifications => Android Auto => Check `Allow Notification Access` => Allow
   ([A15] Settings => Notifications => Notification read, reply & control)
7. [A15 and LineageOS based]  Settings => Security & privacy => Privacy controls => Permissions manager => Check Android Auto is allowed in every permisssion, especcialy Call logs and Phone.
   (sometimes you can refuse permission by mistake when popup came prompt, here you cane change that)
8.Settings => Connected Devices => Connection Preferences => Android Auto
    - About => Tap `Version` a lot => Accept PopUp to become a developer
    - Triple dot icon *(top right corner)* => Developer Settings
        - Application Mode => Developer
        - Scroll down => Check `Unknown Sources`
    - Close app

## Updates

Once the installation is complete:
- [Android Auto](https://play.google.com/store/apps/details?id=com.google.android.projection.gearhead) can be updated through [Aurora Store](https://gitlab.com/AuroraOSS/AuroraStore).
- [aa4mg](https://github.com/sn-00-x/aa4mg) can be updated through Magisk Manager

## Uninstall

1. Settings => Apps => See all apps => Android Auto => Triple dot icon *(top right corner)* => Uninstall updates
2. Magisk => Modules => Remove "Android Auto 4 microG" => Reboot

## First steps

When first using your device in your car,
follow the usual flow on your head unit and device until you reach a page asking for location permissions for maps.
Double check maps has permissions and click "cancel".

If nothing happens, unplug and re-plug your device.
When asked for, grant all permissions.

In case you encounter an error "Communication error 17",
manually open Settings and grant all available permissions to the Android Auto app.
Then unplug and re-plug your device.

## 3rd party apps

#### Android Auto won't show apps not installed through Google Play Store.
To mitigate this, first un-install the app, then you can use following ways to "install as Google Play Store".

- **Play Store APKs**: Use [Aurora Store](https://gitlab.com/AuroraOSS/AuroraStore) + `Root installer` or `Aurora Services` as the installation method, works for single + split APKs.
- **Non Play Store APKs**: Use [King Installer](https://github.com/Rikj000/KingInstaller), works for single APK.
- Or use **direct Android Shell install**, works for single APK:   
    ```bash
    pm install -i "com.android.vending" <apk>
    ```
- **Split APKs**: Use [AppManager](https://github.com/MuntashirAkon/AppManager), in the settings in `Installer => Installer App` choose microG Companion or manually enter `com.android.vending` before installing the APK.

#### Android Auto still won't show some apps.
Some apps have additional restrictions applied on them by AA,
which leads to them still not showing up, even if "installed as Google Play Store".

To unlock these apps we'll use the Xposed module, included by [Android Auto - XLauncher Unlocked](https://github.com/Rikj000/Android-Auto-XLauncher-Unlocked)

1. Magisk => Settings => Magisk => Check `Zygisk`
2. Install [Vector](https://github.com/JingMatrix/Vector/releases) (successor of LSPosed, supports Android 8.1 to 17),
   with a Zygisk implementation (Magisk Zygisk or [NeoZygisk](https://github.com/JingMatrix/NeoZygisk))
3. Vector manager => Modules => Android Auto - XLauncher Unlocked
    - Check `Enable module`
    - Check `Android Auto`
4. Reboot

## Can not open Android Auto
If you can not directly open the AA app after installation,
then you can still access the AA settings through either of below ways:

- Settings => Connected Devices => Connection Preferences => Android Auto
- [Android Auto - XLauncher Unlocked](https://github.com/Rikj000/Android-Auto-XLauncher-Unlocked) => Click
    - Check `Set the next used launch option as default`
    - Click `Classic` or `Material3` *(Choose which you prefer)*

## How it works

- `variants/apiN/priv-app/AndroidAutoStubPrebuilt`: Google-signed Android Auto stub extracted from a Pixel image
  running Android API N. At flash time, `customize.sh` copies the highest variant <= device API to `system/product/`.
  Android Auto from the Play Store (Aurora) is installed as an **update** of this system app, which is why it
  can hold privileged permissions. An update only gets the privileged permissions **requested by the stub**,
  so the stub must come from an image matching your Android version.
- `variants/apiN/etc/permissions/com.google.android.projection.gearhead.xml`: privapp allowlist
  (every permission requested by the stub + Google's allowlist for Android Auto).
- `system/product/etc/default-permissions/default-permissions-gearhead.xml`: runtime permissions pre-granted
  to Android Auto. Android applies default grants on first boot and after a system update (fingerprint change),
  so you may still have to grant permissions manually right after installing the module.
- `system/product/overlay/AndroidAutoOverlay.apk`: framework overlay setting `config_systemAutomotiveProjection`,
  which gives Android Auto the `SYSTEM_AUTOMOTIVE_PROJECTION` role.
- `system/product/app|priv-app/{Maps,GoogleTTS,Velvet}`: optional empty apps faking Google Maps, Speech Services and Search.
  Android Auto only checks that they are installed with a recent enough version (TTS >= 210307100,
  Google app >= 301075400) during setup. It does not use the Android TTS API at all (voice goes through
  Google Assistant, which must be Google-signed), so replacing them with proxies to other engines would not help.
- `data/...`: pre-patched phenotype (feature flags) files, `service.sh` installs the CoolWalk one at boot.

## Update the stub for a new Android version

See [tools/README.md](tools/README.md): `tools/update-from-pixel.sh <pixel-factory.zip>`.

## Build

```bash
zip aa4mg.zip -9r * -x 'tools/*' '*.zip'
```

## Credits

- **Nikhil Menghani** for [NikGapps](https://nikgapps.com/)
- **[@braga2](https://github.com/braga2)** for his [tutorial on xda](https://forum.xda-developers.com/t/microg-android-auto-fully-working.4319159/page-6)
- **[@SolidHal](https://github.com/SolidHal)** for the initial [dependency stub APKs](https://github.com/SolidHal/android-auto-stub)
- **[@Rikj000](https://github.com/Rikj000)** for [Android Auto - XLauncher Unlocked](https://github.com/Rikj000/Android-Auto-XLauncher-Unlocked)
