SKIPUNZIP=0

[ "${BOOTMODE:-false}" = true ] && [ "$(id -u)" = 0 ] ||
    abort "! Install on the running device with Magisk. Recovery installs are unsupported."

. "$MODPATH/policy.sh"
supported_device ||
    abort "! This module requires an onn 4K Pro (SNA) or onn 4K Streaming Box (YOC)."
supported_firmware ||
    abort "! The Android and vendor builds must match stock onn URO4.260304.092 (16202347)."
[ -s "$MODPATH/setparam.dex" ] || abort "! The ZIP is missing the HDMI bypass helper."

active_hash=$(policy_hash "$POLICY") || abort "! Could not read the stock audio policy."
case "$active_hash" in
    "$STOCK_SHA")
        patch_policy > "$MODPATH/audio_policy_configuration.xml" ||
            abort "! Could not prepare the audio policy."
        ;;
    "$PATCH_SHA")
        # An upgrade may already have one of our matching policy files mounted.
        active_inode=$(stat -c '%d:%i' "$POLICY") || abort "! Could not identify the active audio policy."
        owned_overlay=false
        for id in "$MODULE_ID" "$LEGACY_ID"; do
            [ -n "$id" ] || continue
            current=$MODULES_DIR/$id/audio_policy_configuration.xml
            if [ -f "$current" ] && [ "$(stat -c '%d:%i' "$current")" = "$active_inode" ]; then
                cp "$current" "$MODPATH/audio_policy_configuration.xml" ||
                    abort "! Could not copy the existing module policy."
                owned_overlay=true
                break
            fi
        done
        [ "$owned_overlay" = true ] ||
            abort "! An unrecognized policy overlay is active. Remove it and reboot before installing."
        ;;
    *)
        abort "! The installed audio policy differs from the tested stock ROM."
        ;;
esac
[ "$(policy_hash "$MODPATH/audio_policy_configuration.xml")" = "$PATCH_SHA" ] ||
    abort "! The generated audio policy differs from the tested policy for $DEVICE."

set_perm "$MODPATH/setparam.dex" 0 0 0644 || abort "! Could not set permissions for the bypass helper."
set_perm "$MODPATH/audio_policy_configuration.xml" 0 0 0644 u:object_r:vendor_configs_file:s0 ||
    abort "! Could not label the HDMI audio policy."

# Disable the older split companion so its late-start service cannot mount a
# second copy of the policy or restart audioserver independently.
if [ -n "$LEGACY_ID" ]; then
    for legacy in "$MODULES_DIR/$LEGACY_ID" "$MODULES_UPDATE_DIR/$LEGACY_ID"; do
        if [ -f "$legacy/module.prop" ] && grep -Fxq "id=$LEGACY_ID" "$legacy/module.prop"; then
            touch "$legacy/disable" || abort "! Disable the old DTS-HD companion and retry."
            ui_print "- Disabled the old DTS-HD companion"
        fi
    done
fi
ui_print "- TrueHD and the DTS-HD direct profile will apply after reboot"
