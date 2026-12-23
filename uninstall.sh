#!/system/bin/sh
# Remove the Android Auto update installed on top of the stub, otherwise the device
# may fail to boot once the stub (system app) is gone.
pm uninstall-system-updates com.google.android.projection.gearhead
