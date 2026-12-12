#!/system/bin/sh
MODDIR=${0%/*}
. "$MODDIR/policy.sh"

# Apply the volatile vendor properties only on the tested firmware, before
# apps start. resetprop -n avoids firing init property triggers.
if supported_device && supported_firmware && [ "$(policy_hash "$POLICY")" = "$STOCK_SHA" ]; then
    resetprop -n ro.vendor.platform.is.aml_truehd_passthrough true
    resetprop -n ro.vendor.platform.is.forceddp false
fi
